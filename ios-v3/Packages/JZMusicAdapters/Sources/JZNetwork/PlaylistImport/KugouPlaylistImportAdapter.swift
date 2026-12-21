import Foundation
import JZCore
import JZDomain

/// 酷狗歌单导入适配器：
/// - `gcid_...`：先拉 `m.kugou.com/songlist/<gcid>/` H5，抠数字 `specialid`，并将 `sourceID` **归一为数字**；
/// - `special/info`：可选元信息（失败不致命；取消/离线/超时/限流立即停）；失败保留 H5/兜底名；
/// - `special/song`：1-based、每页 100、`total` 自报；按 `lastReceived < pageSize`/`total`/1000/10 页停；
/// - 任一必要页失败 → 整次失败（不返回部分草稿；引擎不落盘、不覆盖旧快照）。
public struct KugouPlaylistImportAdapter: PlaylistImportAdapting {
    public let platform: MusicPlatform = .kugou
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
        let jsonHeaders = PlaylistImportHTTP.jsonHeaders(referer: "https://m.kugou.com/")
        let htmlHeaders = PlaylistImportHTTP.htmlHeaders(referer: "https://m.kugou.com/")

        await progress(PlaylistImportProgress(stage: .fetchingMetadata, platform: .kugou))

        // 1) gcid → 数字 specialid（新导入统一 canonical sourceID；同歌单数字链接可替换）。
        var sourceID = link.sourceID
        var name = ""
        var creator = ""
        var cover: String?
        if link.sourceID.hasPrefix(ImportPolicies.kugouGcidPrefix) {
            guard let url = PlaylistImportEndpoints.kugouGcidPage(sourceID: link.sourceID) else {
                return .failure(.unknown(ImportFailureCode.gcidUnresolved))
            }
            let step = PlaylistImportAdapterSupport.stepDeadline(TimeBudget.playlistMetadata,
                                                                 cappedBy: deadline)
            switch await PlaylistImportAdapterSupport.fetch(url, headers: htmlHeaders, before: step,
                                                            transport: transport) {
            case .failure(let failure):
                return .failure(failure)
            case .success(let response):
                guard let html = PlaylistImportAdapterSupport.htmlString(response.body),
                      let info = KugouPlaylistParser.parseGcid(html) else {
                    return .failure(.unknown(ImportFailureCode.gcidUnresolved))
                }
                sourceID = info.specialID
                name = info.name ?? ""
                cover = info.coverURL
            }
        }

        // 2) 可选 info（失败不致命，但不能吞掉取消/离线/超时/限流）。
        if let url = PlaylistImportEndpoints.kugouInfo(specialID: sourceID) {
            let step = PlaylistImportAdapterSupport.stepDeadline(TimeBudget.playlistMetadata,
                                                                 cappedBy: deadline)
            switch await PlaylistImportAdapterSupport.fetch(url, headers: jsonHeaders, before: step,
                                                            transport: transport) {
            case .failure(let failure):
                if PlaylistImportAdapterSupport.mustStopOptional(failure) {
                    return .failure(failure)
                }
                // httpStatus/decodeFailed：保留 gcid 内联名/兜底，继续取曲目。
            case .success(let response):
                switch KugouPlaylistParser.parseInfo(response.body) {
                case .success(let info):
                    if !info.name.isEmpty { name = info.name }
                    if !info.creator.isEmpty { creator = info.creator }
                    if let infoCover = info.coverURL { cover = infoCover }
                case .failure:
                    break
                }
            }
        }

        // 3) 曲目分页（1-based）。
        var collected: [Track] = []
        var total: Int?
        var pagesFetched = 0
        var lastReceived = 0
        var truncated = false

        for page in 1...maxPages {
            guard !Task.isCancelled else { return .failure(.cancelled) }
            if collected.count >= maxSongs {
                // 恰好 1000 首不算截断（>1000 才报）；总数未知时保守标截断。
                if let total, total <= maxSongs { break }
                truncated = true
                break
            }
            guard let url = PlaylistImportEndpoints.kugouSongs(specialID: sourceID, page: page) else {
                return .failure(.unknown(ImportFailureCode.unavailable))
            }
            let step = PlaylistImportAdapterSupport.stepDeadline(TimeBudget.playlistPage,
                                                                 cappedBy: deadline)
            switch await PlaylistImportAdapterSupport.fetch(url, headers: jsonHeaders, before: step,
                                                            transport: transport) {
            case .failure(let failure):
                return .failure(failure)
            case .success(let response):
                switch KugouPlaylistParser.parseSongs(response.body, specialID: sourceID) {
                case .failure(let failure):
                    return .failure(failure)
                case .success(let songsPage):
                    pagesFetched += 1
                    lastReceived = songsPage.receivedCount
                    if total == nil { total = songsPage.total }
                    collected.append(contentsOf: songsPage.songs)
                    collected = ImportRules.dedupeTracks(collected)
                    await progress(PlaylistImportProgress(
                        stage: .fetchingTracks, platform: .kugou,
                        loaded: min(collected.count, maxSongs), expected: total))
                }
            }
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
            platform: .kugou,
            sourceID: sourceID,
            name: name,
            creator: creator,
            coverURL: cover,
            songs: capped,
            reportedTotal: total,
            truncated: truncated))
    }
}
