import SwiftUI
import JZUI

/// 首页榜单分页规格（U25；对齐旧版 `DiscoverView.PagedRows`）：3 行/页 + 圆点，三个榜单共用这一份。
enum DiscoverPagerMetrics {
    /// 每页行数（旧版 `PagedRows(perPage: 3)`）：酷我/网易 21 首 → 7 页；B 站 20 首 → 7 页（末页 2 行、第三位空）。
    static let rowsPerPage = 3
    /// 圆点：当前页 14×4 胶囊，其它页 5×4（旧版 `PagedRows`）。
    static let dotCurrentWidth: CGFloat = 14
    static let dotWidth: CGFloat = 5
    static let dotHeight: CGFloat = 4
    static let dotSpacing: CGFloat = 5
    /// 圆点前景（`Palette.primaryText`）透明度：当前页 0.55 / 其它页 0.15。
    static let dotCurrentOpacity: Double = 0.55
    static let dotOpacity: Double = 0.15
    /// 圆点切换动画时长；Reduce Motion 时不加动画。
    static let dotFade: Double = 0.2
}

/// 首页榜单公共分页容器（U25）：`TabView(.page)` + 固定高度 `rowHeight × rowsPerPage`，下方圆点。
///
/// - 纯前端切片：`content(index)` 收到整列的 0 基下标；rank / 展示身份 / 点行队列仍由调用方按整列决定。
/// - 参考旧版 `PagedRows`：固定高度 + `.tabViewStyle(.page(indexDisplayMode: .never))`，在竖向
///   `ScrollView` 里可横向翻页，且行内 Button 仍可点击（不吞点行）。
/// - 不足 `rowsPerPage` 的末页用等高空槽占位（B 站末页第三位空）。
/// - 分页容器先声明 `.accessibilityElement(children: .contain)` 再挂 `pagerIdentifier`：否则 SwiftUI 会把
///   容器 id 继承给行按钮，盖掉行自己的 `discover.*.row` 标识。
@MainActor
struct DiscoverPagedRows<Content: View>: View {
    let count: Int
    let rowHeight: CGFloat
    let pagerIdentifier: String
    private let content: (Int) -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page = 0

    init(count: Int,
         rowHeight: CGFloat,
         pagerIdentifier: String,
         @ViewBuilder content: @escaping (Int) -> Content) {
        self.count = count
        self.rowHeight = rowHeight
        self.pagerIdentifier = pagerIdentifier
        self.content = content
    }

    private var pageCount: Int {
        max(1, (count + DiscoverPagerMetrics.rowsPerPage - 1) / DiscoverPagerMetrics.rowsPerPage)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            TabView(selection: $page) {
                ForEach(0..<pageCount, id: \.self) { pageIndex in
                    pageView(pageIndex)
                        .tag(pageIndex)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: rowHeight * CGFloat(DiscoverPagerMetrics.rowsPerPage))

            if pageCount > 1 {
                pageDots
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(pagerIdentifier)
        .onChange(of: pageCount) { _, newCount in
            if page >= newCount {
                page = newCount - 1
            }
        }
    }

    /// 一页 = `rowsPerPage` 个等高槽位；超出 `count` 的槽位放空（B 站末页第 3 位空）。
    private func pageView(_ pageIndex: Int) -> some View {
        VStack(spacing: 0) {
            ForEach(0..<DiscoverPagerMetrics.rowsPerPage, id: \.self) { slot in
                let index = pageIndex * DiscoverPagerMetrics.rowsPerPage + slot
                if index < count {
                    content(index)
                        .frame(maxWidth: .infinity)
                        .frame(height: rowHeight)
                } else {
                    Color.clear
                        .frame(maxWidth: .infinity)
                        .frame(height: rowHeight)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// 页码点：当前页 14×4 胶囊、其它 5×4；primary 0.55 / 0.15；Reduce Motion 不加动画；对读屏隐藏。
    private var pageDots: some View {
        HStack(spacing: DiscoverPagerMetrics.dotSpacing) {
            ForEach(0..<pageCount, id: \.self) { index in
                Capsule()
                    .fill(Palette.primaryText.opacity(index == page
                        ? DiscoverPagerMetrics.dotCurrentOpacity
                        : DiscoverPagerMetrics.dotOpacity))
                    .frame(width: index == page
                           ? DiscoverPagerMetrics.dotCurrentWidth
                           : DiscoverPagerMetrics.dotWidth,
                           height: DiscoverPagerMetrics.dotHeight)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, Spacing.l)
        .padding(.bottom, Spacing.xs)
        .animation(reduceMotion ? nil : .easeInOut(duration: DiscoverPagerMetrics.dotFade), value: page)
        .accessibilityHidden(true)
    }
}
