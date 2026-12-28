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
///
/// T54：`collapse`（来自共享 `HeaderScrollCollapseState`）驱动封面 112→28、圆角连续收缩；
/// 文字两态交叉淡变（展开：名称/元信息/播放量/已载入；紧凑：名称 · 元信息单行），
/// 两态标识只在激活层暴露正式 id（另一半带 `.expanded`/`.compact` 后缀，避免 AX 重复）。
struct PlaylistDetailHero: View {
    let name: String
    let metaText: String
    let coverURL: String?
    let playCountText: String?
    let loadedNote: String?
    let screenIdentifier: String
    let playCountIdentifier: String
    let loadedIdentifier: String
    let collapse: CGFloat

    init(name: String,
         metaText: String,
         coverURL: String?,
         playCountText: String?,
         loadedNote: String?,
         screenIdentifier: String,
         playCountIdentifier: String,
         loadedIdentifier: String,
         collapse: CGFloat = 0) {
        self.name = name
        self.metaText = metaText
        self.coverURL = coverURL
        self.playCountText = playCountText
        self.loadedNote = loadedNote
        self.screenIdentifier = screenIdentifier
        self.playCountIdentifier = playCountIdentifier
        self.loadedIdentifier = loadedIdentifier
        self.collapse = min(max(collapse, 0), 1)
    }

    private func lerp(_ from: CGFloat, _ to: CGFloat) -> CGFloat {
        CGFloat(DownloadHeaderScrollPolicy.lerp(Double(from), Double(to), Double(collapse)))
    }

    private var coverSide: CGFloat {
        lerp(DiscoverListMetrics.playlistCoverSide, DiscoverListMetrics.compactArtworkSide)
    }

    private var coverRadius: CGFloat {
        lerp(Radius.row, Radius.artwork)
    }

    var body: some View {
        HStack(alignment: .top, spacing: lerp(Spacing.m, Spacing.s)) {
            cover
            HeaderCollapseTextBlock(
                collapse: collapse,
                compactHeight: DiscoverListMetrics.compactTextHeight,
                estimatedExpandedHeight: DiscoverListMetrics.playlistCoverSide,
                expanded: { expandedText },
                compact: { compactLine }
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var cover: some View {
        ZStack {
            RoundedRectangle(cornerRadius: coverRadius)
                .fill(Palette.surface)
            RemoteImage(urlString: coverURL, contentMode: .fill)
        }
        .frame(width: coverSide, height: coverSide)
        .clipShape(RoundedRectangle(cornerRadius: coverRadius))
        .accessibilityHidden(true)
    }

    private var expandedText: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(name)
                .font(Typography.title)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(2)
                .accessibilityIdentifier(collapse < 0.5 ? screenIdentifier
                                                          : "\(screenIdentifier).expanded")
            Text(metaText)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(2)
            if let playCountText {
                Text(playCountText)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
                    .accessibilityIdentifier(playCountIdentifier)
            }
            if let loadedNote {
                Text(loadedNote)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(2)
                    .accessibilityIdentifier(loadedIdentifier)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var compactLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            Text(name)
                .font(Typography.subtitle.weight(.semibold))
                .foregroundStyle(Palette.primaryText)
                .lineLimit(1)
                .layoutPriority(1)
                .accessibilityIdentifier(collapse >= 0.5 ? screenIdentifier
                                                           : "\(screenIdentifier).compact")
            Text("·")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            Text(metaText)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
