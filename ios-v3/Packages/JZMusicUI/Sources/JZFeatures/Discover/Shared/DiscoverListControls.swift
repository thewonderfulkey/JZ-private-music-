import SwiftUI
import JZCore
import JZUI

/// 发现页详情/列表的尺寸与动效度量（唯一来源；颜色/字体不在这里，走 Palette/Typography）。
public enum DiscoverListMetrics {
    public static let minimumHitSide: CGFloat = 44
    public static let artworkSide: CGFloat = 44
    public static let artistAvatarSide: CGFloat = 88
    public static let playlistCoverSide: CGFloat = 112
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

/// 固定 header 的标题 + 元信息（酷我热歌整页 / 最新单曲整页共用）。
public struct DiscoverListTitleHeader: View {
    private let title: String
    private let screenIdentifier: String
    private let meta: String

    public init(title: String, screenIdentifier: String, meta: String) {
        self.title = title
        self.screenIdentifier = screenIdentifier
        self.meta = meta
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title)
                .font(Typography.title)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(1)
                .accessibilityIdentifier(screenIdentifier)
            Text(meta)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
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
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityIdentifier(identifier)
    }
}

/// 可选中 chip：歌单广场「热门/最新」、歌手大全「7 分类 + 热门/A–Z」共用同一外观。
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
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
