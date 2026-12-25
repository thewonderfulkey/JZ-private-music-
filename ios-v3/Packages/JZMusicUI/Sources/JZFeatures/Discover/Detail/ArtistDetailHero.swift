import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 歌手页固定 header 的头部：88 圆头像 + 名称（`screen.artist`）+ 别名（非空才显示）+ `DiscoverCopy.artistMeta`（>0 才显示）。
struct ArtistDetailHero: View {
    let artist: ArtistSummary
    let meta: String
    /// 歌手名标识（发现页默认 `screen.artist`；播放页歌手弹层用 `player.artist.title` 保持旧口径）。
    var titleIdentifier: String = "screen.artist"

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.m) {
            avatar
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(artist.name)
                    .font(Typography.title)
                    .foregroundStyle(Palette.primaryText)
                    .lineLimit(2)
                    .accessibilityIdentifier(titleIdentifier)
                if let alias = artist.alias, !alias.isEmpty {
                    Text(alias)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(2)
                }
                if !meta.isEmpty {
                    Text(meta)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var avatar: some View {
        ZStack {
            Circle()
                .fill(Palette.surface)
            RemoteImage(urlString: artist.avatarURL, contentMode: .fill)
        }
        .frame(width: DiscoverListMetrics.artistAvatarSide,
               height: DiscoverListMetrics.artistAvatarSide)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}
