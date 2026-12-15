import SwiftUI
import JZCore
import JZUI

/// 歌单详情固定 header 的头部（酷我/网易共用版式）：112 方头图 + 名称 + 来源/创建者/首数 meta +
/// 播放量（可选，0 不显示）+ 已载入说明（`总曲数 > 已载入` 时）。
///
/// M6-S2 参数化：文案与 identifier 由调用方传入（酷我保持 S1 逐字不变；网易用 `neteasePlaylist*`）：
/// - `metaText`：酷我 `DiscoverCopy.playlistMeta`；网易 `DiscoverCopy.neteasePlaylistMeta`；
/// - `playCountText`：nil 时整行不显示（网易 `playCount == 0` 不显示，不造「0 次播放」）；
/// - `screenIdentifier`：`screen.playlist` / `screen.neteasePlaylist`（挂在名称 Text）。
struct PlaylistDetailHero: View {
    let name: String
    let metaText: String
    let coverURL: String?
    let playCountText: String?
    let loadedNote: String?
    let screenIdentifier: String
    let playCountIdentifier: String
    let loadedIdentifier: String

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.m) {
            cover
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(name)
                    .font(Typography.title)
                    .foregroundStyle(Palette.primaryText)
                    .lineLimit(2)
                    .accessibilityIdentifier(screenIdentifier)
                Text(metaText)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(2)
                if let playCountText {
                    Text(playCountText)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .accessibilityIdentifier(playCountIdentifier)
                }
                if let loadedNote {
                    Text(loadedNote)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .accessibilityIdentifier(loadedIdentifier)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var cover: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Radius.row)
                .fill(Palette.surface)
            RemoteImage(urlString: coverURL, contentMode: .fill)
        }
        .frame(width: DiscoverListMetrics.playlistCoverSide,
               height: DiscoverListMetrics.playlistCoverSide)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
        .accessibilityHidden(true)
    }
}
