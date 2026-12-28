import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 发现页详情/列表的尺寸与动效度量（唯一来源；颜色/字体不在这里，走 Palette/Typography）。
public enum DiscoverListMetrics {
    public static let minimumHitSide: CGFloat = 44
    public static let artworkSide: CGFloat = 44
    public static let artistAvatarSide: CGFloat = 88
    public static let playlistCoverSide: CGFloat = 112
    /// T54：滚动收缩后的紧凑封面/头像边长（与下载页紧凑头图 28 同一口径）与紧凑单行高度。
    public static let compactArtworkSide: CGFloat = 28
    public static let compactTextHeight: CGFloat = 26
    public static let skeletonRowCount = 6
    public static let skeletonGridCount = 9
    public static let skeletonSubtitleWidth: CGFloat = 120
    public static let skeletonBarHeight: CGFloat = 12
    public static let skeletonBarThinHeight: CGFloat = 8
    /// 骨架块填充透明度（与 Home 骨架 `Palette.secondaryText.opacity(0.16)` 同一观感；浅/深色都可见）。
    public static let skeletonFillOpacity: Double = 0.16
    public static let rankColumnWidth: CGFloat = 22
    public static let topRankCount = 3
    public static let badgeOpacity: Double = 0.78
}

/// 三列网格（歌单广场 / 歌手大全共用同一套列宽与间距）。
public enum DiscoverGridLayout {
    public static let columns: [GridItem] = Array(
        repeating: GridItem(.flexible(), spacing: Spacing.m),
        count: 3
    )
}

/// 固定 header 的标题 + 元信息（酷我热歌/网易热歌/B 站榜/最新单曲整页共用）。
/// T54：`collapse`（0...1，来自共享 `HeaderScrollCollapseState`）驱动标题块连续收缩：
/// 展开两行（标题 + 元信息）随进度缩小/淡出，紧凑单行（标题 · 元信息）交叉淡入；
/// 高度由实测展开高度连续插值到紧凑高度（不靠阈值跳变）。
public struct DiscoverListTitleHeader: View {
    private let title: String
    private let screenIdentifier: String
    private let meta: String
    private let collapse: CGFloat

    public init(title: String, screenIdentifier: String, meta: String, collapse: CGFloat = 0) {
        self.title = title
        self.screenIdentifier = screenIdentifier
        self.meta = meta
        self.collapse = min(max(collapse, 0), 1)
    }

    public var body: some View {
        HeaderCollapseTextBlock(
            collapse: collapse,
            compactHeight: DiscoverListTitleMetrics.compactHeight,
            estimatedExpandedHeight: DiscoverListTitleMetrics.expandedHeight,
            expanded: { expandedHeader },
            compact: { compactHeader }
        )
    }

    private var expandedHeader: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title)
                .font(Typography.title)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(1)
                .accessibilityIdentifier(collapse < 0.5 ? screenIdentifier
                                                          : "\(screenIdentifier).expanded")
            Text(meta)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var compactHeader: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            Text(title)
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
            Text(meta)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 标题块高度参数（展开态估计值；实际高度由 `HeaderCollapseTextBlock` 实测并连续插值）。
private enum DiscoverListTitleMetrics {
    static let compactHeight: CGFloat = 26
    static let expandedHeight: CGFloat = 60
}

/// 列表头部动作按钮：`播放全部` 是唯一实心强调（primary），`随机` / `定位` 为次按钮（secondary）。
public struct DiscoverActionButton: View {
    public enum Style {
        case primary
        case secondary
    }

    private let title: String
    private let symbol: String
    private let identifier: String
    private let style: Style
    private let isEnabled: Bool
    private let action: () -> Void

    public init(title: String,
                symbol: String,
                identifier: String,
                style: Style,
                isEnabled: Bool = true,
                action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.identifier = identifier
        self.style = style
        self.isEnabled = isEnabled
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.xs) {
                Image(systemName: symbol)
                Text(title)
            }
            .font(Typography.caption)
            .foregroundStyle(style == .primary ? Palette.onAccent : Palette.primaryText)
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.s)
            .background(style == .primary ? Palette.accentFill : Palette.surface)
            .clipShape(Capsule())
            .frame(minHeight: DiscoverListMetrics.minimumHitSide)
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : 0.45)
        }
        .buttonStyle(.jzPress)
        .disabled(!isEnabled)
        .accessibilityIdentifier(identifier)
    }
}

/// 歌单广场的来源文字分段 tab 与排序 pill 尺寸（旧版 `TextSegmentedTabs` / `FilterPill` 同款）。
public enum DiscoverSquareMetrics {
    public static let segmentDividerWidth: CGFloat = 0.5
    public static let segmentDividerHeight: CGFloat = 13
    public static let segmentDividerSpacing: CGFloat = 14
    public static let segmentDividerOpacity: Double = 0.16
    public static let segmentUnderlineWidth: CGFloat = 18
    public static let segmentUnderlineHeight: CGFloat = 2
    public static let segmentTextSpacing: CGFloat = 5
    public static let segmentVerticalPadding: CGFloat = 3
    public static let segmentUnselectedOpacity: Double = 0.72
    public static let segmentMinScale: CGFloat = 0.85
    public static let filterPillMinHeight: CGFloat = 32
    /// M8-10 T2：歌单广场排序分段控件（热门/最新）尺寸与动效参数。
    public static let sortSegmentHeight: CGFloat = 40
    public static let sortSegmentPadding: CGFloat = 4
    public static let sortSegmentSpacing: CGFloat = 4
    public static let sortSegmentIconSize: CGFloat = 13
}

/// 歌单广场排序分段控件（M8-10 T2）：全宽等分两段（热门/最新），浮纸底 + 细描边，
/// 选中段用朱砂实底 + 白色图标/字，matchedGeometry 高亮滑动；保留旧标识 `discover.square.sort.<raw>`。
struct DiscoverSortSegmentedControl: View {
    let selection: PlaylistSquareSort
    let identifier: (PlaylistSquareSort) -> String
    let onSelect: (PlaylistSquareSort) -> Void

    @Namespace private var selectionNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: DiscoverSquareMetrics.sortSegmentSpacing) {
            ForEach(PlaylistSquareSort.allCases, id: \.rawValue) { sort in
                segment(sort)
            }
        }
        .padding(DiscoverSquareMetrics.sortSegmentPadding)
        .background {
            RoundedRectangle(cornerRadius: Radius.panel, style: .continuous)
                .fill(Palette.surface)
        }
        .overlay {
            RoundedRectangle(cornerRadius: Radius.panel, style: .continuous)
                .strokeBorder(Palette.primaryText.opacity(0.08), lineWidth: 0.5)
        }
        .animation(reduceMotion ? nil : .spring(response: MotionPolicies.chipSelectResponse,
                                                 dampingFraction: MotionPolicies.chipSelectDamping),
                   value: selection)
        .accessibilityElement(children: .contain)
    }

    private func segment(_ sort: PlaylistSquareSort) -> some View {
        let selected = sort == selection
        return Button {
            guard !selected else { return }
            Haptics.tabChanged()
            onSelect(sort)
        } label: {
            HStack(spacing: Spacing.xs) {
                Image(systemName: sort == .hot ? "flame.fill" : "sparkles")
                    .font(Typography.caption.weight(.semibold))
                    .accessibilityHidden(true)
                Text(sort.title)
                    .font(Typography.subtitle.weight(selected ? .semibold : .regular))
                    .lineLimit(1)
            }
            .foregroundStyle(selected ? Palette.onAccent : Palette.secondaryText)
            .frame(maxWidth: .infinity, minHeight: DiscoverSquareMetrics.sortSegmentHeight)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: Radius.row, style: .continuous)
                        .fill(Palette.accentFill)
                        .matchedGeometryEffect(id: "discover.square.sort.selection",
                                               in: selectionNamespace)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: Radius.row, style: .continuous))
        }
        .buttonStyle(.jzPress)
        .accessibilityIdentifier(identifier(sort))
        .accessibilityLabel(sort.title)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

/// 来源文字分段 tab（旧版 `TextSegmentedTabs`）：居中文字、选中加粗主色、微小胶囊下划线、
/// 选项间细分隔线；最小命中 44，点击给 `Haptics.tabChanged`。
struct DiscoverTextSegmentedTabs<Option: Hashable>: View {
    let options: [Option]
    let title: (Option) -> String
    let identifier: (Option) -> String
    @Binding var selection: Option

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                if index > 0 {
                    Rectangle()
                        .fill(Palette.primaryText.opacity(DiscoverSquareMetrics.segmentDividerOpacity))
                        .frame(width: DiscoverSquareMetrics.segmentDividerWidth,
                               height: DiscoverSquareMetrics.segmentDividerHeight)
                        .padding(.horizontal, DiscoverSquareMetrics.segmentDividerSpacing)
                        .accessibilityHidden(true)
                }
                tab(option)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .accessibilityElement(children: .contain)
    }

    private func tab(_ option: Option) -> some View {
        let selected = option == selection
        return Button {
            guard !selected else { return }
            Haptics.tabChanged()
            selection = option
        } label: {
            VStack(spacing: DiscoverSquareMetrics.segmentTextSpacing) {
                Text(title(option))
                    .font(Typography.subtitle.weight(selected ? .semibold : .regular))
                    .foregroundStyle(selected
                                     ? Palette.primaryText
                                     : Palette.secondaryText.opacity(
                                        DiscoverSquareMetrics.segmentUnselectedOpacity))
                    .lineLimit(1)
                    .minimumScaleFactor(DiscoverSquareMetrics.segmentMinScale)
                Capsule(style: .continuous)
                    .fill(selected ? Palette.accent : Color.clear)
                    .frame(width: DiscoverSquareMetrics.segmentUnderlineWidth,
                           height: DiscoverSquareMetrics.segmentUnderlineHeight)
            }
            .padding(.vertical, DiscoverSquareMetrics.segmentVerticalPadding)
            .frame(minHeight: DiscoverListMetrics.minimumHitSide)
            .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .accessibilityIdentifier(identifier(option))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// 排序筛选 pill（旧版 `FilterPill`）：选中实心强调、未选中浮纸底；仍走全局轻按反馈。
struct DiscoverFilterPill: View {
    let title: String
    let identifier: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Typography.subtitle.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? Palette.onAccent : Palette.secondaryText)
                .lineLimit(1)
                .padding(.horizontal, Spacing.s)
                .frame(minHeight: DiscoverSquareMetrics.filterPillMinHeight)
                .background(Capsule().fill(isSelected ? Palette.accentFill : Palette.surface))
                // 视觉 32 不变，外层补到 44pt 命中（与旧版 FilterPill/选中 chip 同一可点口径）。
                .frame(minHeight: DiscoverListMetrics.minimumHitSide)
                .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// 可选中 chip：歌手大全「7 分类 + 热门/A–Z」使用；歌单广场已改文字分段 tab + FilterPill。
public struct DiscoverSelectableChip: View {
    private let title: String
    private let identifier: String
    private let isSelected: Bool
    private let action: () -> Void

    public init(title: String,
                identifier: String,
                isSelected: Bool,
                action: @escaping () -> Void) {
        self.title = title
        self.identifier = identifier
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Text(title)
                .font(Typography.caption)
                .fontWeight(isSelected ? .semibold : .regular)
                .foregroundStyle(isSelected ? Palette.onAccent : Palette.secondaryText)
                .lineLimit(1)
                .padding(.horizontal, Spacing.m)
                .padding(.vertical, Spacing.s)
                .background(isSelected ? Palette.accentFill : Palette.surface)
                .clipShape(Capsule())
                .frame(minWidth: DiscoverListMetrics.minimumHitSide,
                       minHeight: DiscoverListMetrics.minimumHitSide)
                .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
