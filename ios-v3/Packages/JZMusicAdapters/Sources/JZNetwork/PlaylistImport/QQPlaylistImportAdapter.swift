import Foundation
import JZCore
import JZDomain

/// QQ 歌单导入适配器：旧版匿名 `fcg_ucc_getcdinfo_byids_cp.fcg`（单包，无分页）；
/// 必须 `Referer: https://y.qq.com/`；解析在 `QQPlaylistParser`（JZDomain）。
public struct QQPlaylistImportAdapter: PlaylistImportAdapting {
    public let platform: MusicPlatform = .qq
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    public func fetch(_ link: PlaylistLink, before deadline: Deadline,
                      progress: @escaping @Sendable (PlaylistImportProgress) async -> Void)
        async -> Result<PlaylistImportDraft, AppFailure> {
        guard let url = PlaylistImportEndpoints.qq(disstid: link.sourceID) else {
            return .failure(.unknown(ImportFailureCode.unavailable))
        }
        await progress(PlaylistImportProgress(stage: .fetchingMetadata, platform: .qq))
        let headers = PlaylistImportHTTP.jsonHeaders(referer: "https://y.qq.com/")
        let step = PlaylistImportAdapterSupport.stepDeadline(TimeBudget.playlistMetadata, cappedBy: deadline)
        switch await PlaylistImportAdapterSupport.fetch(url, headers: headers, before: step,
                                                        transport: transport) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let response):
            let parsed = QQPlaylistParser.parse(response.body, sourceID: link.sourceID)
            switch parsed {
            case .failure(let failure):
                return .failure(failure)
            case .success(let draft):
                await progress(PlaylistImportProgress(stage: .fetchingTracks, platform: .qq,
                                                      loaded: draft.songs.count,
                                                      expected: draft.reportedTotal))
                return .success(draft)
            }
        }
    }
}
