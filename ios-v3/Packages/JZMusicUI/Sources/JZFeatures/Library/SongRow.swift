import Foundation
import SwiftUI
import JZCore
import JZUI

/// 列表唯一行组件（M5 计划 §2：收藏页 / 最近播放 / 搜索结果共用，不再各写一套；M6 发现页详情行复用并扩展）。
///
/// 布局约束：左侧「序号(可选) + 封面 + 标题 + 副标题 + 平台胶囊 + 时长」是**一个** Button，右侧心形是它的**兄弟** Button，
/// 两者并列、绝不嵌套 —— 点心形不会顺带触发整行播放（M5 反馈）。
/// `rank` / `artworkURL` 是 M6 新增的可选参数（默认 nil）：既有搜索/收藏/最近/下载/导入调用点行为不变。
///
/// 旧版对齐（C9）：
/// - 封面默认取 `artworkURL ?? track.coverURL`（调用方无需改）：`rowArtworkSide`（52）× `rowArtworkRadius`（8）；
/// - 行最小高 `rowMinHeight`（72）；标题 `rowTitleSize`（17）/ 副行 `rowSubtitleSize`（15）/ 元信息 `rowMetaSize`（13）
///   走 `TuningFont`（系统字体 + 常规；动态字体刷新靠读 `dynamicTypeSize`）；
/// - 副行 = `歌手 · 专辑`（不再拼平台）；平台改为尾部胶囊（`ShareText.displayName`，11pt，5% 底 + 10% 描边），放在时长前；
/// - 主按钮走 `JZRowButton`：松手后亮带 52%→100% + 0.30s 动作延迟（旧版 `RowTap`），标识/朗读标签仍挂在 Button 上；
/// - `rank` 名次逻辑、`trailingText` 热度逻辑、`rowAccessibilityLabel` 口径原样保留。
@MainActor
public struct SongRow: View {
    private let track: DisplayedTrack
    private let identifier: String
    private let isFavorite: Bool
    private let favoriteIdentifier: String?
    private let onToggleFavorite: (() -> Void)?
    private let onTap: () -> Void
    private let rank: Int?
    private let artworkURL: String?
    private let trailingText: String?
    private let accessibilityLabelOverride: String?

    @Environment(\.uiTuning) private var tuning: UITuningStore?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// 说明：`trailingText` / `accessibilityLabel` 是 M6-S2 新增的可选参数（默认 nil）：
    /// - `trailingText`：行尾附加文本（B 站整页热度 `215.6万热`），提供时替代时长显示；
    /// - `accessibilityLabel`：行朗读覆盖（B 站整页含热度），nil 时沿用原有「第 N 名 标题 歌手 / 标题 歌手」口径。
    /// 既有收藏/搜索/最近/下载/其他发现列表调用点省略这两个参数 → 行为逐字不变。
    public init(track: DisplayedTrack,
                identifier: String,
                isFavorite: Bool = false,
                favoriteIdentifier: String? = nil,
                onToggleFavorite: (() -> Void)? = nil,
                onTap: @escaping () -> Void,
                rank: Int? = nil,
                artworkURL: String? = nil,
                trailingText: String? = nil,
                accessibilityLabel: String? = nil) {
        self.track = track
        self.identifier = identifier
        self.isFavorite = isFavorite
        self.favoriteIdentifier = favoriteIdentifier
        self.onToggleFavorite = onToggleFavorite
        self.onTap = onTap
        self.rank = rank
        self.artworkURL = artworkURL
        self.trailingText = trailingText
        self.accessibilityLabelOverride = accessibilityLabel
    }

    // MARK: - 调参（缺省 = 旧版实际参数）

    private var chrome: ChromeVisualTuning {
        let _ = dynamicTypeSize
        return tuning?.values.chrome ?? VisualTuningValues.default.chrome
    }

    public var body: some View {
        HStack(spacing: Spacing.s) {
            JZRowButton(identifier: identifier,
                        accessibilityLabel: rowAccessibilityLabel,
                        action: onTap) {
                rowContent
            }
            // 心形只有拿到「回调 + identifier」时才出现：缺 identifier 无法被用例定位，不显示。
            if let onToggleFavorite, let favoriteIdentifier {
                FavoriteButton(isFavorite: isFavorite,
                               identifier: favoriteIdentifier,
                               action: onToggleFavorite)
            }
        }
    }

    // MARK: - 行主体（一个 Button 的内容）

    private var rowContent: some View {
        HStack(spacing: Spacing.m) {
            if let rank {
                rankLabel(rank)
            }
            artwork
            titles
            Spacer(minLength: Spacing.s)
            trailing
        }
        .padding(.vertical, Spacing.xs)
        .frame(minHeight: CGFloat(chrome.rowMinHeight))
        .contentShape(Rectangle())
    }

    /// 官方名次（榜单行）：前 3 用强调色，其余次色；等宽数字对齐；朗读并入整行 label。
    private func rankLabel(_ rank: Int) -> some View {
        Text("\(rank)")
            .font(Typography.caption.monospacedDigit())
            .foregroundStyle(rank <= DiscoverListMetrics.topRankCount
                             ? Palette.accent
                             : Palette.secondaryText)
            .frame(minWidth: DiscoverListMetrics.rankColumnWidth, alignment: .leading)
            .accessibilityHidden(true)
    }

    /// 行封面：调用方传了 `artworkURL` 用它，否则默认取曲目自身 `track.coverURL`（C9）；
    /// 无 URL / 加载失败时由 `RemoteImage` 显示纸面占位（保持 52×52 槽位，行对齐不跳）。
    private var artwork: some View {
        let side = CGFloat(chrome.rowArtworkSide)
        let radius = CGFloat(chrome.rowArtworkRadius)
        return ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(Palette.surface)
            RemoteImage(urlString: coverURL, contentMode: .fill)
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .accessibilityHidden(true)
    }

    private var coverURL: String? {
        artworkURL ?? track.coverURL
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(track.title)
                .font(TuningFont.font(family: .system,
                                      size: chrome.rowTitleSize,
                                      weight: .regular,
                                      textStyle: .body))
                .foregroundStyle(Palette.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(SongRowMetrics.titleMinScale)
            Text(subtitle)
                .font(TuningFont.font(family: .system,
                                      size: chrome.rowSubtitleSize,
                                      weight: .regular,
                                      textStyle: .subheadline))
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
        }
    }

    /// 行尾：平台胶囊 + 时长（有 `trailingText` 如 B 站热度时替代时长）。
    private var trailing: some View {
        HStack(spacing: Spacing.xs) {
            platformChip
            if let trailingText {
                Text(trailingText)
                    .font(metaFont)
                    .foregroundStyle(Palette.secondaryText)
                    .monospacedDigit()
                    .lineLimit(1)
            } else {
                Text(durationText)
                    .font(metaFont)
                    .foregroundStyle(Palette.secondaryText)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
        .layoutPriority(1)
    }

    private var metaFont: Font {
        TuningFont.font(family: .system,
                        size: chrome.rowMetaSize,
                        weight: .regular,
                        textStyle: .footnote)
    }

    /// 平台胶囊（旧版 `PlatformChip`：11pt 半粗、5% 主色底 + 10% 描边、次色字）。
    /// 平台名统一走 `ShareText.displayName`（单一来源）；B 站榜行写「B站」，不显示被复用的 `.local` 占位。
    private var platformChip: some View {
        Text(platformLabel)
            .font(Typography.micro.weight(.semibold))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, SongRowMetrics.chipHorizontalPadding)
            .padding(.vertical, SongRowMetrics.chipVerticalPadding)
            .background(Capsule().fill(Palette.primaryText.opacity(SongRowMetrics.chipFillOpacity)))
            .overlay(Capsule().strokeBorder(Palette.primaryText.opacity(SongRowMetrics.chipStrokeOpacity),
                                            lineWidth: SongRowMetrics.chipStrokeWidth))
            .foregroundStyle(Palette.secondaryText)
            .accessibilityHidden(true)
    }

    private var platformLabel: String {
        track.isBilibiliChartRow
            ? DiscoverCopy.biliSourceShort
            : ShareText.displayName(track.platform)
    }

    /// 行朗读 label：B 站整页用调用方传入的 `accessibilityLabel`（含热度）；否则榜单行
    /// 「第 N 名 标题 歌手」（`DiscoverCopy.chartRowLabel`），其余「标题 歌手」。
    /// 显式合并后，UI 用例可按 identifier + label CONTAINS 定位（既有收藏/最近/下载行的 label 仍含标题）。
    private var rowAccessibilityLabel: String {
        if let accessibilityLabelOverride {
            return accessibilityLabelOverride
        }
        if let rank {
            return DiscoverCopy.chartRowLabel(rank: rank, title: track.title, artist: track.artistLine)
        }
        return "\(track.title) \(track.artistLine)"
    }

    /// 副行 = 歌手 · 专辑（不再拼平台；平台改尾部胶囊）。
    private var subtitle: String {
        var parts = [track.artistLine]
        if !track.album.isEmpty {
            parts.append(track.album)
        }
        return parts.joined(separator: " · ")
    }

    private var durationText: String {
        guard track.duration > 0 else { return "--:--" }
        let total = Int(track.duration.rounded())
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

private enum SongRowMetrics {
    static let titleMinScale: CGFloat = 0.85
    static let chipHorizontalPadding: CGFloat = 7
    static let chipVerticalPadding: CGFloat = 2
    static let chipFillOpacity: Double = 0.05
    static let chipStrokeOpacity: Double = 0.10
    static let chipStrokeWidth: CGFloat = 0.5
}
