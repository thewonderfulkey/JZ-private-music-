import SwiftUI
import JZCore
import JZDomain
import JZUI

/// B 站往期期数 sheet（S2；`BiliChartScreen` 的 `.sheet`）：
/// 按年份分组（`BiliPeriodRules.sections`：年降序 2026 / 2025…，组内期降序），每行「第N期 · M月D日」，
/// 当前期打勾（`isSelected` + value「当前」），点选切期；关闭按钮只关闭 sheet。
///
/// 文案：行 `DiscoverCopy.biliPeriodRow`（日期 `BiliPeriodRules.dateText`，固定东八区）；
/// 标题 `DiscoverCopy.biliPeriodsTitle`；关闭 `DiscoverCopy.biliClose`。
@MainActor
struct BiliPeriodSheet: View {
    let periods: [BiliPeriod]
    let selectedListID: Int?
    let onSelect: (BiliPeriod) -> Void
    let onClose: () -> Void

    private var sections: [BiliPeriodSection] {
        BiliPeriodRules.sections(periods)
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(sections) { section in
                    Section {
                        ForEach(section.periods) { period in
                            row(period)
                        }
                    } header: {
                        Text("\(section.year) 年")
                            .font(Typography.caption)
                            .foregroundStyle(Palette.secondaryText)
                            .accessibilityIdentifier("discover.bili.periods.year.\(section.year)")
                    }
                }
            }
            .listStyle(.plain)
            .jzListBackground()
            .accessibilityIdentifier("discover.bili.periods.sheet")
            .navigationTitle(DiscoverCopy.biliPeriodsTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(DiscoverCopy.biliClose) {
                        onClose()
                    }
                    .accessibilityIdentifier("discover.bili.periods.close")
                }
            }
        }
    }

    private func row(_ period: BiliPeriod) -> some View {
        let isSelected = period.listID == selectedListID
        let title = DiscoverCopy.biliPeriodRow(period: period.period,
                                               dateText: BiliPeriodRules.dateText(period.publishedAt))
        return Button {
            onSelect(period)
        } label: {
            HStack(spacing: Spacing.s) {
                Text(title)
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                Spacer(minLength: Spacing.s)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.accent)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("discover.bili.periods.row")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityValue(isSelected ? "当前" : "")
    }
}
