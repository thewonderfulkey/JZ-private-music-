import Foundation
import JZCore
import JZDomain

/// 网易歌单导入适配器：
/// - 主腿 `api/v6/playlist/detail?id&n=1000&s=8`（旧版导入实测）；失败时回退 `api/v3/playlist/detail?id&n=1000`
///   （v3 发现页主腿在 12-16 真机验证；`n=1000` 属未验推断，真机复测；两腿共用同一总 deadline）；
/// - `tracks` 被截断（如公开「我喜欢的音乐」只回 6 首）时按 `trackIds` 缺的 id 每 200 个一批补
///   `api/song/detail`；**任何一批失败整次失败**（不静默部分成功；不落盘、不覆盖旧快照）；
/// - 解析/合并口径在 `NeteasePlaylistParser`（JZDomain）。
public struct NeteasePlaylistImportAdapter: PlaylistImportAdapting {
    public let platform: MusicPlatform = .netease
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    public func fetch(_ link: PlaylistLink, before deadline: Deadline,
                      progress: @escaping @Sendable (PlaylistImportProgress) async -> Void)
        async -> Result<PlaylistImportDraft, AppFailure> {
        let headers = PlaylistImportHTTP.jsonHeaders(referer: "https://music.163.com/")
        await progress(PlaylistImportProgress(stage: .fetchingMetadata, platform: .netease))

        let primaryURL = PlaylistImportEndpoints.neteaseDetailV6(id: link.sourceID)
        let primary = await fetchPage(primaryURL, requestedID: link.sourceID,
                                      headers: headers, before: deadline)
        let page: NeteasePlaylistPage
        switch primary {
        case .success(let value):
            page = value
        case .failure(let failure):
            // 取消/离线/超时/限流：立即停（403/429 不换 v3 再打一次）。
            if failure == .offline || failure == .cancelled || failure == .timeout
                || failure == .unknown(ImportFailureCode.rateLimited) {
                return .failure(failure)
            }
            let fallback = await fetchPage(PlaylistImportEndpoints.neteaseDetailV3(id: link.sourceID),
                                           requestedID: link.sourceID, headers: headers,
                                           before: deadline)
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

        await progress(PlaylistImportProgress(
            stage: .fetchingTracks, platform: .netease,
            loaded: min(page.songs.count, ImportPolicies.maxSongs),
            expected: page.reportedTotal))

        let known = Set(page.songs.map(\.platformID))
        let missing = page.trackIDs.filter { !known.contains($0) }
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
                        await progress(PlaylistImportProgress(
                            stage: .fetchingTracks, platform: .netease,
                            loaded: min(page.songs.count + fetched.count, ImportPolicies.maxSongs),
                            expected: page.reportedTotal))
                    }
                }
            }
        }

        let merged = NeteasePlaylistParser.merge(page: page, fetched: fetched)
        guard !merged.isEmpty else { return .failure(.unknown(ImportFailureCode.empty)) }
        let reported = page.reportedTotal
        let truncated = page.trackIDCount > ImportPolicies.maxSongs
            || (reported ?? 0) > ImportPolicies.maxSongs
        await progress(PlaylistImportProgress(
            stage: .fetchingTracks, platform: .netease,
            loaded: merged.count, expected: reported))
        return .success(PlaylistImportDraft(
            platform: .netease,
            sourceID: link.sourceID,
            name: page.name,
            creator: page.creator,
            coverURL: page.coverURL,
            songs: merged,
            reportedTotal: reported,
            truncated: truncated))
    }

    private func fetchPage(_ url: URL?, requestedID: String, headers: [String: String],
                           before deadline: Deadline) async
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
