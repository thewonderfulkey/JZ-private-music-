import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 歌手页固定 header 的头部：88 圆头像 + 名称（`screen.artist`）+ 别名（非空才显示）+ `DiscoverCopy.artistMeta`（>0 才显示）。
///
/// T54：`collapse`（来自共享 `HeaderScrollCollapseState`）驱动头像 88→28 连续缩小、
/// 文字交叉淡变为紧凑单行（名称 · 元信息）；标识只在激活层暴露正式 id。
struct ArtistDetailHero: View {
    let artist: ArtistSummary
    let meta: String
    /// 歌手名标识（发现页默认 `screen.artist`；播放页歌手弹层用 `player.artist.title` 保持旧口径）。
    var titleIdentifier: String = "screen.artist"
    let collapse: CGFloat

    init(artist: ArtistSummary,
         meta: String,
         titleIdentifier: String = "screen.artist",
         collapse: CGFloat = 0) {
        self.artist = artist
        self.meta = meta
        self.titleIdentifier = titleIdentifier
        self.collapse = min(max(collapse, 0), 1)
    }

    private func lerp(_ from: CGFloat, _ to: CGFloat) -> CGFloat {
        CGFloat(DownloadHeaderScrollPolicy.lerp(Double(from), Double(to), Double(collapse)))
    }

    private var avatarSide: CGFloat {
        lerp(DiscoverListMetrics.artistAvatarSide, DiscoverListMetrics.compactArtworkSide)
    }

    /// 紧凑行用：有 meta 用 meta，否则有别名用别名，都没有则只显示名称。
    private var compactMeta: String {
        let trimmedMeta = meta.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedMeta.isEmpty { return trimmedMeta }
        return (artist.alias ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        HStack(alignment: .top, spacing: lerp(Spacing.m, Spacing.s)) {
            avatar
            HeaderCollapseTextBlock(
                collapse: collapse,
                compactHeight: DiscoverListMetrics.compactTextHeight,
                estimatedExpandedHeight: DiscoverListMetrics.artistAvatarSide,
                expanded: { expandedText },
                compact: { compactLine }
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var avatar: some View {
        ZStack {
            Circle()
                .fill(Palette.surface)
            RemoteImage(urlString: artist.avatarURL, contentMode: .fill)
        }
        .frame(width: avatarSide, height: avatarSide)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }

    private var expandedText: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(artist.name)
                .font(Typography.title)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(2)
                .accessibilityIdentifier(collapse < 0.5 ? titleIdentifier
                                                          : "\(titleIdentifier).expanded")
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
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var compactLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            Text(artist.name)
                .font(Typography.subtitle.weight(.semibold))
                .foregroundStyle(Palette.primaryText)
                .lineLimit(1)
                .layoutPriority(1)
                .accessibilityIdentifier(collapse >= 0.5 ? titleIdentifier
                                                           : "\(titleIdentifier).compact")
            if !compactMeta.isEmpty {
                Text("·")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityHidden(true)
                Text(compactMeta)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
