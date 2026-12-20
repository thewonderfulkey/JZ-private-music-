import SwiftUI
import JZCore

public struct JZTabBarItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let systemImage: String
    /// 选中态实心图标（旧版：未选中 linear / 选中 filled）；nil 时沿用 `systemImage`。
    public let selectedSystemImage: String?
    /// 无障碍完整名（旧版：收藏 →「我的收藏」）；nil 时沿用 `title`。
    public let accessibilityLabel: String?

    public init(id: String, title: String, systemImage: String,
                selectedSystemImage: String? = nil,
                accessibilityLabel: String? = nil) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.selectedSystemImage = selectedSystemImage
        self.accessibilityLabel = accessibilityLabel
    }
}

/// 自绘底栏（旧版 `JZTabBar` v2.4.234 对齐；C4）：
/// - 纸底 + 顶部 0.5pt 线（`Palette.background.ignoresSafeArea(edges: .bottom)` 铺到安全区）；
/// - 选中项：朱砂 `tabPillOpacity` 胶囊（`matchedGeometryEffect` 滑动）+ 图标换实心 + bounce + **仅选中出文字**；
/// - 未选中只图标；下载进行中角标（`badgeCount`，>99 显示 99+）；
/// - 真换 Tab 才 `Haptics.tabChanged()`；`tab.<id>` / label / value / isSelected 都挂在 Button 上；
/// - Reduce Motion：胶囊不滑动（直接淡）、不 bounce；Dynamic Type 上限 xxLarge；
/// - 按压 0.93 / 0.70（`PressTiming.tabPressScale/tabPressDim`，最短可见 0.16s 由 `JZPressButtonStyle` 负责）。
@MainActor
public struct JZTabBar: View {
    private let items: [JZTabBarItem]
    @Binding private var selection: String
    private let badgeCount: Int
    private let badgeItemID: String

    @Environment(\.uiTuning) private var tuning: UITuningStore?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var pillSpace

    public init(items: [JZTabBarItem], selection: Binding<String>,
                badgeCount: Int = 0, badgeItemID: String = "downloads") {
        self.items = items
        self._selection = selection
        self.badgeCount = max(0, badgeCount)
        self.badgeItemID = badgeItemID
    }

    public var body: some View {
        HStack(spacing: 0) {
            ForEach(items) { item in
                tabButton(item)
            }
        }
        .padding(.horizontal, JZTabBarMetrics.horizontalInset)
        .frame(height: CGFloat(chrome.tabBarHeight))
        .animation(tabAnimation, value: selection)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .background(alignment: .top) { topDivider }
        .background(Palette.background.ignoresSafeArea(edges: .bottom))
        .accessibilityElement(children: .contain)
    }

    // MARK: - 调参（缺省回落 `VisualTuningValues.default.chrome`）

    private var chrome: ChromeVisualTuning {
        tuning?.values.chrome ?? VisualTuningValues.default.chrome
    }

    private var tabAnimation: Animation {
        if reduceMotion {
            return .easeOut(duration: JZTabBarMetrics.reduceFade)
        }
        return .spring(response: MotionPolicies.tabSwitchResponse,
                       dampingFraction: MotionPolicies.tabSwitchDamping)
    }

    // MARK: - 单格

    private func tabButton(_ item: JZTabBarItem) -> some View {
        let selected = selection == item.id
        return Button {
            guard selection != item.id else { return }
            Haptics.tabChanged()
            selection = item.id
        } label: {
            HStack(spacing: JZTabBarMetrics.iconLabelSpacing) {
                tabIcon(item, selected: selected)
                if selected {
                    Text(item.title)
                        .font(TuningFont.font(family: .system,
                                              size: chrome.tabLabelSize,
                                              weight: .semibold,
                                              textStyle: .caption2))
                        .foregroundStyle(Palette.accent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, selected ? JZTabBarMetrics.selectedHorizontalPadding : 0)
            .frame(height: CGFloat(chrome.tabPillHeight))
            .background {
                if selected {
                    pill
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: CGFloat(chrome.tabBarHeight))
            .contentShape(Rectangle())
        }
        .buttonStyle(JZPressButtonStyle(scale: PressTiming.tabPressScale,
                                        dim: PressTiming.tabPressDim))
        .accessibilityIdentifier("tab.\(item.id)")
        .accessibilityLabel(item.accessibilityLabel ?? item.title)
        .accessibilityValue(accessibilityValue(for: item))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private var pill: some View {
        if reduceMotion {
            Capsule(style: .continuous)
                .fill(Palette.accent.opacity(chrome.tabPillOpacity))
                .transition(.opacity)
        } else {
            Capsule(style: .continuous)
                .fill(Palette.accent.opacity(chrome.tabPillOpacity))
                .matchedGeometryEffect(id: "tab.pill", in: pillSpace)
        }
    }

    private func tabIcon(_ item: JZTabBarItem, selected: Bool) -> some View {
        let name = selected ? (item.selectedSystemImage ?? item.systemImage) : item.systemImage
        return Image(systemName: name)
            .font(TuningFont.font(family: .system,
                                  size: chrome.tabIconSize,
                                  weight: selected ? .semibold : .regular,
                                  textStyle: .caption2))
            .foregroundStyle(selected ? Palette.accent : Palette.secondaryText)
            .frame(width: JZTabBarMetrics.iconFrameSide,
                   height: JZTabBarMetrics.iconFrameSide)
            .overlay(alignment: .topTrailing) {
                if item.id == badgeItemID, badgeCount > 0 {
                    badge
                }
            }
            .symbolEffect(.bounce, value: selected && !reduceMotion)
    }

    private var badge: some View {
        Text(badgeCount > JZTabBarMetrics.badgeCap ? "99+" : "\(badgeCount)")
            .font(Typography.micro.weight(.bold))
            .foregroundStyle(Palette.onAccent)
            .lineLimit(1)
            .padding(.horizontal, Spacing.xs)
            .frame(minWidth: JZTabBarMetrics.badgeMinSide,
                   minHeight: JZTabBarMetrics.badgeMinSide)
            .background(Capsule().fill(Palette.accent))
            .offset(x: JZTabBarMetrics.badgeOffsetX, y: JZTabBarMetrics.badgeOffsetY)
            .accessibilityHidden(true)
    }

    private var topDivider: some View {
        Rectangle()
            .fill(Palette.primaryText.opacity(JZTabBarMetrics.dividerOpacity))
            .frame(height: JZTabBarMetrics.dividerHeight)
            .accessibilityHidden(true)
    }

    private func accessibilityValue(for item: JZTabBarItem) -> String {
        guard item.id == badgeItemID, badgeCount > 0 else { return "" }
        return "\(badgeCount) 个下载"
    }
}

private enum JZTabBarMetrics {
    static let horizontalInset: CGFloat = 6
    static let iconLabelSpacing: CGFloat = 5
    static let selectedHorizontalPadding: CGFloat = 10
    static let iconFrameSide: CGFloat = 24
    static let dividerHeight: CGFloat = 0.5
    static let dividerOpacity: Double = 0.08
    static let badgeCap: Int = 99
    static let badgeMinSide: CGFloat = 16
    static let badgeOffsetX: CGFloat = 9
    static let badgeOffsetY: CGFloat = -6
    static let reduceFade: Double = 0.15
}
