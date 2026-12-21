import Foundation
import SwiftUI
import JZCore
import JZUI

/// 列表唯一标准歌曲行组件（M5 计划 §2：收藏 / 最近 / 搜索 / 详情共用；M8-6 T1 统一行契约）。
///
/// 结构（M8-6 T1，老板拍板 2026-12-21）：
/// - `JZRowShell` 的整行 Button 铺满**整行**（含最右心形槽位），亮带是它的背景 → 点行体时亮带覆盖
///   整行宽 × 80pt 高（含心形下方）；心形是叠在上层的独立 Button，点心形不触发整行/不播行；
/// - 行总高 80 = 内容最小高 72（`rowMinHeight`）+ 上下各 4；内容 inset 20（页面 16 + 行内 4）；
/// - 封面 52×52 圆角 8（`TrackArtwork` 统一槽位/本地旁车/兜底，T7）；无图也占位；
/// - 标题 17 / 副行 15（`歌手 · 专辑` 单行；专辑为空只显示歌手）；平台短名（`PlatformText`）；
///   时长 13 等宽、minWidth 36；rank 26 右对齐 `%02d`；心形列表 16pt / 命中 44×44；
/// - List 页由行自己 `.listRowInsets(EdgeInsets())` 清零并隐藏分隔线 → 列表不再出现 72/94 两套行距。
/// - `showsPlatformChip == false`（B 站整页）：保留热度与心形，不显示平台胶囊。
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
    private let showsPlatformChip: Bool

    @Environment(\.uiTuning) private var tuning: UITuningStore?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// 说明：`trailingText` / `accessibilityLabel` 是 M6-S2 新增的可选参数（默认 nil）：
    /// - `trailingText`：行尾附加文本（B 站整页热度 `215.6万热`），提供时替代时长显示；
    /// - `accessibilityLabel`：行朗读覆盖（B 站整页含热度），nil 时沿用原有「第 N 名 标题 歌手 / 标题 歌手」口径；
    /// - `showsPlatformChip`：默认 true；B 站整页传 false（保留 v3 心形+热度，去掉「B站」平台胶囊）。
    public init(track: DisplayedTrack,
                identifier: String,
                isFavorite: Bool = false,
                favoriteIdentifier: String? = nil,
                onToggleFavorite: (() -> Void)? = nil,
                onTap: @escaping () -> Void,
                rank: Int? = nil,
                artworkURL: String? = nil,
                trailingText: String? = nil,
                accessibilityLabel: String? = nil,
                showsPlatformChip: Bool = true) {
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
        self.showsPlatformChip = showsPlatformChip
    }

    // MARK: - 调参（缺省 = 旧版实际参数）

    private var chrome: ChromeVisualTuning {
        let _ = dynamicTypeSize
        return tuning?.values.chrome ?? VisualTuningValues.default.chrome
    }

    private var hasFavorite: Bool {
        onToggleFavorite != nil && favoriteIdentifier != nil
    }

    public var body: some View {
        JZRowShell(identifier: identifier,
                   accessibilityLabel: rowAccessibilityLabel,
                   action: onTap) {
            rowContent
        } accessory: {
            // 心形只有拿到「回调 + identifier」时才出现：缺 identifier 无法被用例定位，不显示。
            if let onToggleFavorite, let favoriteIdentifier {
                FavoriteButton(isFavorite: isFavorite,
                               identifier: favoriteIdentifier,
                               style: .list,
                               action: onToggleFavorite)
                    .padding(.trailing, CGFloat(RowLayoutPolicy.contentHorizontalInset))
            }
        }
        .frame(maxWidth: .infinity)
        // 行自己拥有整行契约：List 行 inset 清零 + 隐藏分隔线（ScrollView 下是 no-op）。
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    // MARK: - 行主体（整行 Button 的 label；亮带铺满它）

    private var rowContent: some View {
        HStack(spacing: Spacing.s) {
            if let rank {
                rankLabel(rank)
            }
            artwork
            titles
            Spacer(minLength: Spacing.s)
            trailingGroup
        }
        .frame(minHeight: CGFloat(chrome.rowMinHeight))
        .padding(.vertical, CGFloat(RowLayoutPolicy.verticalInset))
        .padding(.horizontal, CGFloat(RowLayoutPolicy.contentHorizontalInset))
        .contentShape(Rectangle())
    }

    /// 官方名次（榜单行）：前 3 用强调色，其余次色；`%02d`、宽 26 右对齐、等宽半粗；朗读并入整行 label。
    private func rankLabel(_ rank: Int) -> some View {
        Text(String(format: "%02d", rank))
            .font(Typography.caption.weight(.semibold).monospacedDigit())
            .foregroundStyle(rank <= DiscoverListMetrics.topRankCount
                             ? Palette.accent
                             : Palette.secondaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(width: CGFloat(RowLayoutPolicy.rankWidth), alignment: .trailing)
            .accessibilityHidden(true)
    }

    /// 行封面：固定 52×52 槽（无图/失败由 `TrackArtwork` 占位；本地旁车/兜底统一在 T7 引擎）。
    private var artwork: some View {
        TrackArtwork(track: track,
                     side: CGFloat(chrome.rowArtworkSide),
                     cornerRadius: CGFloat(chrome.rowArtworkRadius),
                     fallbackURL: artworkURL)
            .accessibilityHidden(true)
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
        // 旧版标题 `layoutPriority(1)`：与尾部同为 1，避免 Spacer/尾部把标题先挤掉。
        .layoutPriority(1)
    }

    /// 行尾：可选平台短名胶囊 + 时长/热度 + 心形槽位（槽位让整行 Button 的命中/亮带延伸到心形下方）。
    private var trailingGroup: some View {
        HStack(spacing: CGFloat(RowLayoutPolicy.trailingSpacing)) {
            if showsPlatformChip {
                platformChip
            }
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
                    .frame(minWidth: CGFloat(RowLayoutPolicy.metaColumnMinWidth),
                           alignment: .trailing)
            }
            if hasFavorite {
                // 心形由 overlay 绘制；这里只留 44pt 槽位，让整行 Button 的命中区/亮带覆盖到行尾。
                Color.clear
                    .frame(width: CGFloat(RowLayoutPolicy.heartHitSide))
                    .accessibilityHidden(true)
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
    /// 短名唯一源 = `PlatformText.shortName(for:)`（B 站榜行「B站」，其余 QQ/网易/酷我/酷狗/本地）。
    private var platformChip: some View {
        Text(PlatformText.shortName(for: track))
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

    /// 行朗读 label：B 站整页用调用方传入的 `accessibilityLabel`（含热度）；否则榜单行
    /// 「第 N 名 标题 歌手」（`DiscoverCopy.chartRowLabel`），其余「标题 歌手」。
    private var rowAccessibilityLabel: String {
        if let accessibilityLabelOverride {
            return accessibilityLabelOverride
        }
        if let rank {
            return DiscoverCopy.chartRowLabel(rank: rank, title: track.title, artist: track.artistLine)
        }
        return "\(track.title) \(track.artistLine)"
    }

    /// 副行 = 歌手 · 专辑（单行；专辑为空/空白时只显示歌手）。
    private var subtitle: String {
        var parts = [track.artistLine]
        let album = track.album.trimmingCharacters(in: .whitespacesAndNewlines)
        if !album.isEmpty {
            parts.append(album)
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
