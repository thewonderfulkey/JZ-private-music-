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
///
/// 可选能力（均为默认不启用，保证收藏 / 搜索 / 发现等既有调用点视觉与反馈不变）：
/// - `footer`：行壳内的尾注（如下载状态条），仍在主 Button 之外，亮带与主行一起罩住；`footerTriggersAction`
///   控制点尾注是否触发行动作（尾注里自带按钮时传 false）；
/// - `delaysAction`：点歌/开页的 0.30s 延迟（编辑选中、失败重试、进行中行传 false 立即执行）；
/// - `selection`：非 nil 时显示行首 44pt 勾选圈（nil = 不显示），并由 `JZRowShell` 标出选中态；
///   勾选圈是行 Button 的一部分（不嵌套 Button），点整行触发选择；此态下隐藏心形；
/// - `titleBadge`：标题旁的可选徽标（默认 nil）；`titleBadgeIdentifier` 供需要独立无障碍标识的调用点使用；
/// - `accessibilityValue`：可选无障碍值（如下载行的状态 / 音质·体积），默认不设。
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
    private let titleBadge: String?
    private let titleBadgeIdentifier: String?
    private let footer: AnyView?
    private let footerTriggersAction: Bool
    private let delaysAction: Bool
    private let selection: Bool?
    private let accessibilityValueOverride: String?

    @Environment(\.uiTuning) private var tuning: UITuningStore?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// 说明：`trailingText` / `accessibilityLabel` 是 M6-S2 新增的可选参数（默认 nil）：
    /// - `trailingText`：行尾附加文本（B 站整页热度 `215.6万热`），提供时替代时长显示；
    /// - `accessibilityLabel`：行朗读覆盖（B 站整页含热度），nil 时沿用原有「第 N 名 标题 歌手 / 标题 歌手」口径；
    /// - `showsPlatformChip`：默认 true；B 站整页传 false（保留 v3 心形+热度，去掉「B站」平台胶囊）。
    /// - 2026-12-24 老板拍板：新增 `titleBadge` / `footer` / `delaysAction` / `selection` / `accessibilityValue`
    ///   等可选能力（见类型注释），全部默认不启用，不改既有调用点默认视觉。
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
                showsPlatformChip: Bool = true,
                titleBadge: String? = nil,
                titleBadgeIdentifier: String? = nil,
                footer: AnyView? = nil,
                footerTriggersAction: Bool = true,
                delaysAction: Bool = true,
                selection: Bool? = nil,
                accessibilityValue: String? = nil) {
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
        self.titleBadge = titleBadge
        self.titleBadgeIdentifier = titleBadgeIdentifier
        self.footer = footer
        self.footerTriggersAction = footerTriggersAction
        self.delaysAction = delaysAction
        self.selection = selection
        self.accessibilityValueOverride = accessibilityValue
    }

    // MARK: - 调参（缺省 = 旧版实际参数）

    private var chrome: ChromeVisualTuning {
        let _ = dynamicTypeSize
        return tuning?.values.chrome ?? VisualTuningValues.default.chrome
    }

    /// 编辑/选择态隐藏心形；其它行维持原口径（回调 + identifier 同时存在才显示）。
    private var hasFavorite: Bool {
        selection == nil && onToggleFavorite != nil && favoriteIdentifier != nil
    }

    private var displayedTitleBadge: String? {
        guard let titleBadge, !titleBadge.isEmpty else { return nil }
        return titleBadge
    }

    public var body: some View {
        if let badge = displayedTitleBadge {
            // 徽标是独立无障碍元素（保留如 `recognize.other.badge.N` 的标识），但不参与点击：
            // 行内只放同尺寸隐藏占位负责布局，可见徽标叠在行壳外层并落到占位位置；
            // 点徽标区域仍落到底层整行 Button（与旧版整行可点一致，不嵌套 Button）。
            rowShell
                .coordinateSpace(name: SongRowBadgeSpace.name)
                .overlayPreferenceValue(SongRowTitleBadgeFrameKey.self) { rect in
                    GeometryReader { _ in
                        if let rect {
                            titleBadgeOverlay(badge)
                                .offset(x: rect.minX, y: rect.minY)
                        }
                    }
                    .allowsHitTesting(false)
                }
        } else {
            rowShell
        }
    }

    private var rowShell: some View {
        JZRowShell(identifier: identifier,
                   accessibilityLabel: rowAccessibilityLabel,
                   accessibilityValue: accessibilityValueOverride,
                   isSelected: selection ?? false,
                   delaysAction: delaysAction,
                   feedback: .diffuse,
                   footer: footer,
                   footerTriggersAction: footerTriggersAction,
                   action: onTap) {
            rowContent
        } accessory: {
            // 心形只有拿到「回调 + identifier」时才出现：缺 identifier 无法被用例定位，不显示。
            if hasFavorite, let onToggleFavorite, let favoriteIdentifier {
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
            if let selection {
                selectionAccessory(selection)
            }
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

    /// 行首选择勾选（编辑态）：44pt 命中视觉，属于整行 Button 的 label，点它/点整行都触发同一个行动作。
    /// 标识沿用 `\(identifier).select`（下载页即 `downloads.row.select`）；不额外造 Button。
    private func selectionAccessory(_ selected: Bool) -> some View {
        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
            .font(Typography.body)
            .foregroundStyle(selected ? Palette.accent : Palette.secondaryText)
            .frame(width: SongRowMetrics.selectionHitSide,
                   height: SongRowMetrics.selectionHitSide)
            .contentShape(Rectangle())
            .accessibilityLabel(selected ? "已选中" : "未选中")
            .accessibilityIdentifier("\(identifier).select")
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
            if let badge = displayedTitleBadge {
                HStack(spacing: Spacing.xs) {
                    titleText
                        .layoutPriority(1)
                    titleBadgePlaceholder(badge)
                }
            } else {
                titleText
            }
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

    private var titleText: some View {
        Text(track.title)
            .font(TuningFont.font(family: .system,
                                  size: chrome.rowTitleSize,
                                  weight: .regular,
                                  textStyle: .body))
            .foregroundStyle(Palette.primaryText)
            .lineLimit(1)
            .minimumScaleFactor(SongRowMetrics.titleMinScale)
    }

    /// 标题旁的徽标：占位副本只负责撑开布局并上报位置；可见徽标由 `body` 叠在行壳外层（独立无障碍元素）。
    private func titleBadgePlaceholder(_ badge: String) -> some View {
        titleBadgeView(badge)
            .opacity(0)
            .accessibilityHidden(true)
            .background(
                GeometryReader { proxy in
                    Color.clear.preference(
                        key: SongRowTitleBadgeFrameKey.self,
                        value: proxy.frame(in: .named(SongRowBadgeSpace.name))
                    )
                }
                .allowsHitTesting(false)
            )
    }

    @ViewBuilder
    private func titleBadgeOverlay(_ badge: String) -> some View {
        if let titleBadgeIdentifier {
            titleBadgeView(badge)
                .accessibilityIdentifier(titleBadgeIdentifier)
                .allowsHitTesting(false)
        } else {
            titleBadgeView(badge)
                .allowsHitTesting(false)
        }
    }

    private func titleBadgeView(_ badge: String) -> some View {
        Text(badge)
            .font(Typography.badge)
            .foregroundStyle(Palette.accent)
            .fixedSize()
            .padding(.horizontal, Spacing.s)
            .padding(.vertical, Spacing.xs)
            .overlay(
                Capsule().strokeBorder(Palette.accent.opacity(SongRowMetrics.badgeStrokeOpacity),
                                       lineWidth: SongRowMetrics.badgeStrokeWidth)
            )
            .fixedSize()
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
        guard track.duration.isFinite, track.duration > 0 else { return "--:--" }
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
    static let badgeStrokeOpacity: Double = 0.5
    static let badgeStrokeWidth: CGFloat = 0.5
    static let selectionHitSide: CGFloat = 44
}

/// 标题徽标独立无障碍元素的位置回报（行内隐藏占位 → 行壳外层可见徽标）。
private enum SongRowBadgeSpace {
    static let name = "songRow.titleBadge"
}

private struct SongRowTitleBadgeFrameKey: PreferenceKey {
    static var defaultValue: CGRect? { nil }

    static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) {
        if let next = nextValue() { value = next }
    }
}
