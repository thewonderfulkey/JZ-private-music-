import Foundation
import JZCore
import JZDomain

/// 网易歌单导入适配器：
/// - 取数统一走 `NeteasePlaylistRemote.fetch`（v6 主腿 → v3 软失败回退 → `trackIds` 缺 id 每 200
///   批补 `api/song/detail`；任一补歌批次失败整次失败）；
/// - 解析/合并口径在 `NeteasePlaylistParser`（JZDomain）；
/// - 适配器只负责进度阶段与草稿组装。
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

        let transport = transport
        let outcome = await NeteasePlaylistRemote.fetch(
            id: link.sourceID,
            maxSongs: ImportPolicies.maxSongs,
            headers: headers,
            transport: transport,
            before: deadline,
            onTracksProgress: { loaded, expected in
                await progress(PlaylistImportProgress(
                    stage: .fetchingTracks, platform: .netease,
                    loaded: loaded, expected: expected))
            })
        switch outcome {
        case .failure(let failure):
            return .failure(failure)
        case .success(let fetched):
            let page = fetched.page
            await progress(PlaylistImportProgress(
                stage: .fetchingTracks, platform: .netease,
                loaded: fetched.songs.count, expected: page.reportedTotal))
            return .success(PlaylistImportDraft(
                platform: .netease,
                sourceID: link.sourceID,
                name: page.name,
                creator: page.creator,
                coverURL: page.coverURL,
                songs: fetched.songs,
                reportedTotal: page.reportedTotal,
                truncated: fetched.truncated))
        }
    }
}
