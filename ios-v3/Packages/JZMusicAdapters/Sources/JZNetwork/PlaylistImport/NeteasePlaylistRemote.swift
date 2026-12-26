import Foundation
import JZCore
import JZDomain

/// 网易歌单详情共享取数结果（已按 `trackIds` 合并、≤maxSongs）。
struct NeteasePlaylistFetch: Sendable {
    let page: NeteasePlaylistPage
    let songs: [Track]
    let truncated: Bool
}

/// 网易歌单详情共享取数器（歌单导入与发现页歌单详情唯一取数口径）：
/// - 主腿 `api/v6/playlist/detail?id&n=1000&s=8`；失败时回退 `api/v3/playlist/detail?id&n=1000`
///   （取消/离线/超时/限流立即停，不换腿再打一次）；
/// - `tracks` 被截断（如公开「我喜欢的音乐」只回 6 首、v3 详情只回 10 首）时按 `trackIds` 缺的 id
///   每 200 个一批补 `api/song/detail`；**任何一批失败整次失败**（不静默部分成功）；
/// - 解析/合并口径在 `NeteasePlaylistParser`（JZDomain）；本文件只做取数/回退/进度，不另写解析。
enum NeteasePlaylistRemote {
    static func fetch(id: String,
                      maxSongs: Int = ImportPolicies.maxSongs,
                      headers: [String: String],
                      transport: any HTTPTransport,
                      before deadline: Deadline,
                      onTracksProgress: @escaping @Sendable (_ loaded: Int, _ expected: Int?) async -> Void)
        async -> Result<NeteasePlaylistFetch, AppFailure> {
        guard !Task.isCancelled else { return .failure(.cancelled) }
        let cap = min(max(maxSongs, 1), ImportPolicies.maxSongs)

        let page: NeteasePlaylistPage
        let primary = await fetchPage(PlaylistImportEndpoints.neteaseDetailV6(id: id),
                                      requestedID: id, headers: headers,
                                      transport: transport, before: deadline)
        switch primary {
        case .success(let value):
            page = value
        case .failure(let failure):
            // 取消/离线/超时/限流：立即停（403/429 不换 v3 再打一次）。
            if failure == .offline || failure == .cancelled || failure == .timeout
                || failure == .unknown(ImportFailureCode.rateLimited) {
                return .failure(failure)
            }
            let fallback = await fetchPage(PlaylistImportEndpoints.neteaseDetailV3(id: id),
                                           requestedID: id, headers: headers,
                                           transport: transport, before: deadline)
            switch fallback {
            case .success(let value):
                page = value
            case .failure(let fallbackFailure):
                if fallbackFailure == .cancelled { return .failure(.cancelled) }
                if PlaylistImportAdapterSupport.isSoft(failure),
                   !PlaylistImportAdapterSupport.isSoft(fallbackFailure) {
                    return .failure(fallbackFailure)
                }
                return .failure(failure)
            }
        }

        // 只处理前 cap 首；`trackIDCount` 保留原始总数供截断判断。
        let trackIDs = Array(page.trackIDs.prefix(cap))
        let primarySongs = page.songs.prefix(cap)

        await onTracksProgress(min(primarySongs.count, cap), page.reportedTotal)

        let known = Set(primarySongs.map(\.platformID))
        let missing = trackIDs.filter { !known.contains($0) }
        var fetched: [Track] = []
        if !missing.isEmpty {
            for chunk in PlaylistImportAdapterSupport.chunks(
                missing, size: ImportPolicies.neteaseSongBatch) {
                guard !Task.isCancelled else { return .failure(.cancelled) }
                guard let url = PlaylistImportEndpoints.neteaseSongDetail(ids: chunk) else {
                    return .failure(.decodeFailed)
                }
                let step = PlaylistImportAdapterSupport.stepDeadline(
                    TimeBudget.playlistSongBatch, cappedBy: deadline)
                switch await PlaylistImportAdapterSupport.fetch(
                    url, headers: headers, before: step, transport: transport) {
                case .failure(let failure):
                    return .failure(failure)
                case .success(let response):
                    switch NeteasePlaylistParser.parseSongDetail(response.body) {
                    case .failure(let failure):
                        return .failure(failure)
                    case .success(let tracks):
                        fetched.append(contentsOf: tracks)
                        await onTracksProgress(
                            min(primarySongs.count + fetched.count, cap),
                            page.reportedTotal)
                    }
                }
            }
        }

        let merged = Array(NeteasePlaylistParser.merge(page: page, fetched: fetched).prefix(cap))
        guard !merged.isEmpty else { return .failure(.unknown(ImportFailureCode.empty)) }
        let reported = page.reportedTotal
        let truncated = page.trackIDCount > cap || (reported ?? 0) > cap
        return .success(NeteasePlaylistFetch(page: page, songs: merged, truncated: truncated))
    }

    private static func fetchPage(_ url: URL?, requestedID: String, headers: [String: String],
                                  transport: any HTTPTransport, before deadline: Deadline) async
        -> Result<NeteasePlaylistPage, AppFailure> {
        let step = PlaylistImportAdapterSupport.stepDeadline(TimeBudget.playlistMetadata,
                                                             cappedBy: deadline)
        switch await PlaylistImportAdapterSupport.fetch(url, headers: headers, before: step,
                                                        transport: transport) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let response):
            return NeteasePlaylistParser.parseDetail(response.body, requestedID: requestedID)
        }
    }
}
