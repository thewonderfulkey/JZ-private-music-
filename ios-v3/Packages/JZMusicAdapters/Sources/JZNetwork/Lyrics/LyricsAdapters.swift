import Foundation
import JZCore
import JZDomain

/// 适配器共用：发请求 → 非 2xx 记成 unavailable → 交给解析器。
enum LyricsAdapterRunner {
    static func fetch(_ url: URL, headers: [String: String], transport: any HTTPTransport,
                      before deadline: Deadline) async -> Result<Data, AppFailure> {
        let request = HTTPRequest(method: .get, url: url, headers: headers)
        do {
            let response = try await transport.send(request, before: deadline)
            guard response.isSuccess else { return .failure(.httpStatus(response.status)) }
            return .success(response.body)
        } catch let failure as AppFailure {
            return .failure(failure)
        } catch {
            return .failure(.unknown("lyrics-transport"))
        }
    }

    static func run(_ url: URL, headers: [String: String], transport: any HTTPTransport,
                    before deadline: Deadline,
                    parse: (Data) -> LyricsFetchResult) async -> LyricsFetchResult {
        switch await fetch(url, headers: headers, transport: transport, before: deadline) {
        case .success(let data): return parse(data)
        case .failure(let failure): return .unavailable(failure)
        }
    }
}

public struct KuwoLyricsAdapter: LyricsAdapting {
    public let source: LyricsSourceID = .kuwo
    public let role: LyricsSourceRole = .official
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) { self.transport = transport }

    public func candidates(for song: DisplayedTrack,
                           before deadline: Deadline) async -> LyricsFetchResult {
        guard song.platform == .kuwo, let url = LyricsEndpoints.kuwo(song.id) else {
            return .candidates([])
        }
        return await LyricsAdapterRunner.run(
            url, headers: LyricsEndpoints.headers(for: .kuwo), transport: transport,
            before: deadline
        ) { data in
            KuwoLyricsParser.parse(data, song: song)
        }
    }
}

public struct NeteaseLyricsAdapter: LyricsAdapting {
    public let source: LyricsSourceID = .netease
    public let role: LyricsSourceRole = .official
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) { self.transport = transport }

    public func candidates(for song: DisplayedTrack,
                           before deadline: Deadline) async -> LyricsFetchResult {
        guard song.platform == .netease, let url = LyricsEndpoints.netease(song.id) else {
            return .candidates([])
        }
        return await LyricsAdapterRunner.run(
            url, headers: LyricsEndpoints.headers(for: .netease), transport: transport,
            before: deadline
        ) { data in
            NeteaseLyricsParser.parse(data, song: song)
        }
    }
}

public struct QQLyricsAdapter: LyricsAdapting {
    public let source: LyricsSourceID = .qq
    public let role: LyricsSourceRole = .official
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) { self.transport = transport }

    public func candidates(for song: DisplayedTrack,
                           before deadline: Deadline) async -> LyricsFetchResult {
        guard song.platform == .qq, let url = LyricsEndpoints.qq(song.id) else {
            return .candidates([])
        }
        return await LyricsAdapterRunner.run(
            url, headers: LyricsEndpoints.headers(for: .qq), transport: transport,
            before: deadline
        ) { data in
            QQLyricsParser.parse(data, song: song)
        }
    }
}

public struct LrclibLyricsAdapter: LyricsAdapting {
    public let source: LyricsSourceID = .lrclib
    public let role: LyricsSourceRole = .community
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) { self.transport = transport }

    public func candidates(for song: DisplayedTrack,
                           before deadline: Deadline) async -> LyricsFetchResult {
        let headers = LyricsEndpoints.lrclibHeaders()
        if let url = LyricsEndpoints.lrclibGet(song) {
            let hit = await LyricsAdapterRunner.run(
                url, headers: headers, transport: transport, before: deadline
            ) { data in
                LrclibLyricsParser.parseGet(data, song: song)
            }
            if !hit.candidates.isEmpty {
                return hit
            }
        }
        guard let searchURL = LyricsEndpoints.lrclibSearch(song) else { return .candidates([]) }
        return await LyricsAdapterRunner.run(
            searchURL, headers: headers, transport: transport, before: deadline
        ) { data in
            LrclibLyricsParser.parseSearch(data, song: song)
        }
    }
}

public struct KugouLyricsAdapter: LyricsAdapting {
    public let source: LyricsSourceID = .kugou
    public let role: LyricsSourceRole = .nameSearch
    private let transport: any HTTPTransport
    private let now: @Sendable () -> Date

    public init(transport: any HTTPTransport,
                now: @escaping @Sendable () -> Date = { Date() }) {
        self.transport = transport
        self.now = now
    }

    public func candidates(for song: DisplayedTrack,
                           before deadline: Deadline) async -> LyricsFetchResult {
        guard song.platform == .kugou else { return .candidates([]) }
        let clientTime = Int(now().timeIntervalSince1970)
        let mid = LyricsEndpoints.kugouMid(clientTime: clientTime)
        let headers = LyricsEndpoints.headers(for: .kugou).merging(["mid": mid]) { _, new in new }

        var firstFailure: AppFailure?
        if let url = LyricsEndpoints.kugouV1Search(song, mid: mid, clientTime: clientTime) {
            switch await LyricsAdapterRunner.fetch(url, headers: headers,
                                                  transport: transport, before: deadline) {
            case .success(let data):
                if let best = KugouLyricsSearchParser.best(
                    KugouLyricsSearchParser.candidates(data), song: song
                ) {
                    let downloadURL = LyricsEndpoints.kugouV1Download(best, mid: mid,
                                                                      clientTime: clientTime)
                    return await parseDownload(best, song: song, url: downloadURL,
                                               headers: headers, before: deadline)
                }
            case .failure(let failure):
                firstFailure = failure
                if failure == .offline { return .unavailable(.offline) }
            }
        }

        guard let krcsURL = LyricsEndpoints.kugouKrcsSearch(song) else {
            if let firstFailure { return .unavailable(firstFailure) }
            return .candidates([])
        }
        switch await LyricsAdapterRunner.fetch(krcsURL, headers: headers,
                                              transport: transport, before: deadline) {
        case .success(let data):
            guard let best = KugouLyricsSearchParser.best(
                KugouLyricsSearchParser.candidates(data), song: song
            ), let downloadURL = LyricsEndpoints.kugouKrcsDownload(best) else {
                return .candidates([])
            }
            return await parseDownload(best, song: song, url: downloadURL,
                                       headers: headers, before: deadline)
        case .failure(let failure):
            return .unavailable(firstFailure ?? failure)
        }
    }

    private func parseDownload(_ candidate: KugouLyricsCandidate, song: DisplayedTrack,
                               url: URL?, headers: [String: String],
                               before deadline: Deadline) async -> LyricsFetchResult {
        guard let url else { return .candidates([]) }
        return await LyricsAdapterRunner.run(
            url, headers: headers, transport: transport, before: deadline
        ) { data in
            KugouLyricsDownloadParser.parse(data, candidate: candidate, song: song)
        }
    }
}

public struct LyricsAdapterRegistry: Sendable {
    public let all: [any LyricsAdapting]
    public static let order: [LyricsSourceID] = [.netease, .kuwo, .qq, .kugou, .lrclib]

    public init(transport: any HTTPTransport) {
        all = [
            NeteaseLyricsAdapter(transport: transport),
            KuwoLyricsAdapter(transport: transport),
            QQLyricsAdapter(transport: transport),
            KugouLyricsAdapter(transport: transport),
            LrclibLyricsAdapter(transport: transport),
        ]
    }
}
