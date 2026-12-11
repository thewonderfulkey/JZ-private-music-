import SwiftUI














struct JZTabBar: View {

    @Binding var selection: AppRouter.Tab
    var downloadBadge: Int = 0

    @Namespace private var pillSpace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppRouter.Tab.allCases, id: \.self) { tab in
                tabButton(tab)
            }
        }
        .padding(.horizontal, 6)
        .frame(height: JZTabBarMetrics.height)




        .animation(reduceMotion ? .easeOut(duration: 0.15) : Tokens.Motion.tabSwitch, value: selection)


        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .background(alignment: .top) { topDivider }
        .background(Tokens.Palette.paper.ignoresSafeArea(edges: .bottom))
        .accessibilityElement(children: .contain)
    }



    private func tabButton(_ tab: AppRouter.Tab) -> some View {
        let selected = selection == tab
        return Button {
            guard selection != tab else { return }
            Haptics.tabChanged()
            PerfProbe.tabTapped(tab.rawValue)



            selection = tab
        } label: {
            HStack(spacing: 5) {
                tabIcon(tab, selected: selected)
                if selected {
                    Text(tab.barTitle)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Tokens.Palette.vermilion)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, selected ? 10 : 0)
            .frame(height: JZTabBarMetrics.pillHeight)
            .background {
                if selected {
                    pill
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: JZTabBarMetrics.height)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressFeedbackButtonStyle(scale: 0.93, dim: 0.70))
        .accessibilityIdentifier("tab-\(tab.rawValue)")
        .accessibilityLabel(tab.accessibilityTitle)
        .accessibilityValue(tab == .downloads && downloadBadge > 0 ? "\(downloadBadge) 个下载" : "")
        .accessibilityAddTraits(selected ? AccessibilityTraits.isSelected : [])
    }



    @ViewBuilder
    private var pill: some View {
        if reduceMotion {
            Capsule(style: .continuous)
                .fill(Tokens.Palette.vermilion.opacity(0.10))
        } else {
            Capsule(style: .continuous)
                .fill(Tokens.Palette.vermilion.opacity(0.10))
                .matchedGeometryEffect(id: "tab.pill", in: pillSpace)
        }
    }

    private func tabIcon(_ tab: AppRouter.Tab, selected: Bool) -> some View {
        Image(systemName: selected ? tab.filledSymbol : tab.symbol)
            .font(.system(size: JZTabBarMetrics.iconSize,
                          weight: selected ? .semibold : .regular))
            .foregroundStyle(selected ? Tokens.Palette.vermilion : Color.secondary)
            .frame(width: 24, height: 24)
            .overlay(alignment: .topTrailing) {
                if tab == .downloads, downloadBadge > 0 {
                    badge
                }
            }
            .symbolEffect(.bounce, value: selected && !reduceMotion)
    }

    private var badge: some View {
        Text(downloadBadge > 99 ? "99+" : "\(downloadBadge)")
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, 4)
            .frame(minWidth: 16, minHeight: 16)
            .background(Capsule().fill(Tokens.Palette.vermilion))
            .offset(x: 9, y: -6)
            .accessibilityHidden(true)
    }

    private var topDivider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.08))
            .frame(height: 0.5)
            .accessibilityHidden(true)
    }
}



enum JZTabBarMetrics {

    static let height: CGFloat = 58

    static let pillHeight: CGFloat = 34

    static let iconSize: CGFloat = 19
}
