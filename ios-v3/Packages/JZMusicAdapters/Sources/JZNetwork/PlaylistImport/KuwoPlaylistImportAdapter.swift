import Foundation
import JZCore
import JZDomain

/// 酷我歌单导入适配器：复用发现页 `DiscoverEndpoints.kuwoPlaylist` + `KuwoPlaylistParser`（零重复解析）。
///
/// `pn` 0-based、每页 100；`total` 自报；按 `total`/`lastReceived < pageSize`/1000 上限/最多 10 页停。
/// 任一必要页失败 → 整次失败（不返回部分草稿；引擎不落盘、不覆盖旧快照）。
public struct KuwoPlaylistImportAdapter: PlaylistImportAdapting {
    public let platform: MusicPlatform = .kuwo
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    public func fetch(_ link: PlaylistLink, before deadline: Deadline,
                      progress: @escaping @Sendable (PlaylistImportProgress) async -> Void)
        async -> Result<PlaylistImportDraft, AppFailure> {
        let maxSongs = ImportPolicies.maxSongs
        let pageSize = ImportPolicies.pageSize
        let maxPages = ImportPolicies.maxPages
        let headers = PlaylistImportHTTP.jsonHeaders(referer: "https://www.kuwo.cn/")

        await progress(PlaylistImportProgress(stage: .fetchingMetadata, platform: .kuwo))
        var collected: [Track] = []
        var name = ""
        var creator = ""
        var cover: String?
        var total: Int?
        var pagesFetched = 0
        var lastReceived = 0
        var truncated = false
        var endedByEmptyPage = false

        for page in 0..<maxPages {
            guard !Task.isCancelled else { return .failure(.cancelled) }
            if collected.count >= maxSongs { truncated = true; break }
            guard let url = DiscoverEndpoints.kuwoPlaylist(pid: link.sourceID, pn: page, rn: pageSize) else {
                return .failure(.unknown(ImportFailureCode.unavailable))
            }
            let step = PlaylistImportAdapterSupport.stepDeadline(TimeBudget.playlistPage, cappedBy: deadline)
            switch await PlaylistImportAdapterSupport.fetch(url, headers: headers, before: step,
                                                            transport: transport) {
            case .failure(let failure):
                return .failure(failure)
            case .success(let response):
                switch KuwoPlaylistParser.parseDetail(response.body, requestedID: link.sourceID) {
                case .failure(let failure):
                    // 复用 parser 把空 musicList 当 failure：第 0 页空 → 歌单空；后续页空 → 正常结束。
                    if failure == .unknown("kuwo-detail-empty") {
                        if page == 0 { return .failure(.unknown(ImportFailureCode.empty)) }
                        endedByEmptyPage = true
                    } else {
                        return .failure(failure)
                    }
                case .success(let detail):
                    pagesFetched += 1
                    lastReceived = detail.songs.count
                    if page == 0 {
                        name = detail.name
                        creator = detail.creator
                        cover = detail.coverURL
                    }
                    total = detail.totalSongCount
                    collected.append(contentsOf: detail.songs.map(ImportRules.track(from:)))
                    collected = ImportRules.dedupeTracks(collected)
                    await progress(PlaylistImportProgress(
                        stage: .fetchingTracks, platform: .kuwo,
                        loaded: min(collected.count, maxSongs), expected: total))
                }
            }
            if endedByEmptyPage { break }
            if collected.count >= maxSongs {
                // 恰好 1000 首不算截断（>1000 才报）；总数未知时保守标截断。
                if let total, total <= maxSongs { break }
                truncated = true
                break
            }
            if let total, total > 0, collected.count >= total { break }
            if lastReceived < pageSize { break }
        }

        let deduped = ImportRules.dedupeTracks(collected)
        let capped = Array(deduped.prefix(maxSongs))
        guard !capped.isEmpty else { return .failure(.unknown(ImportFailureCode.empty)) }
        if deduped.count > capped.count { truncated = true }
        if let total, total > maxSongs { truncated = true }
        if pagesFetched >= maxPages, lastReceived >= pageSize,
           (total.map { $0 > capped.count } ?? true) {
            truncated = true
        }
        if capped.count >= maxSongs, total != capped.count { truncated = true }

        return .success(PlaylistImportDraft(
            platform: .kuwo,
            sourceID: link.sourceID,
            name: name,
            creator: creator,
            coverURL: cover,
            songs: capped,
            reportedTotal: total,
            truncated: truncated))
    }
}
