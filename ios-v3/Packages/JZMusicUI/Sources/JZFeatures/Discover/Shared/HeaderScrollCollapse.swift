import SwiftUI
import Observation
import JZCore

/// 列表滚动驱动的头部收缩（T52/T54）：唯一状态与观察器；进度真源仍是 JZCore 的
/// `DownloadHeaderScrollPolicy`（240pt 行程 + ease-out，无阈值、无 withAnimation）。
///
/// 约定：状态对象由页面持有，只有读取 `collapse` 的头部子视图才会随滚动重算；
/// 页面 body 与列表本身不读 `collapse`，避免每帧重算整页。
@MainActor
@Observable
final class HeaderScrollCollapseState {
    private(set) var collapse: CGFloat = 0

    func update(offset: CGFloat) {
        let next = CGFloat(DownloadHeaderScrollPolicy.progress(offset: Double(offset)))
        if next != collapse {
            collapse = next
        }
    }
}

/// List/ScrollView 滚动偏移观察（iOS 18+ `onScrollGeometryChange`；iOS 17 无该 API 时保持展开态）。
struct HeaderScrollCollapseObserver: ViewModifier {
    let onOffset: (CGFloat) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollGeometryChange(for: CGFloat.self) { geometry in
                // T96：回弹/橡皮筋位移不算滚动行程（短内容装得下 → 0），避免头部随回弹反复收缩。
                let distance = geometry.contentOffset.y + geometry.contentInsets.top
                return CGFloat(DownloadHeaderScrollPolicy.clampedOffset(
                    Double(distance),
                    contentHeight: Double(geometry.contentSize.height),
                    containerHeight: Double(geometry.containerSize.height),
                    topInset: Double(geometry.contentInsets.top),
                    bottomInset: Double(geometry.contentInsets.bottom)))
            } action: { _, offset in
                onOffset(offset)
            }
        } else {
            content
        }
    }
}

/// 可连续收缩的「展开 + 紧凑」文字块（T54）：
/// - 展开内容叠放并随 collapse 等比缩小/淡出，紧凑单行交叉淡入；
/// - 布局高度由展开内容实测的自然高度连续插值到紧凑高度（展开态先按估计高度占位，测量后修正）；
/// - 每帧只重算这个头部子视图（状态对象由外层页面持有，列表 body 不读 collapse）。
/// - 可访问性：两套文字同时渲染，非激活那份一律 `accessibilityHidden`；标识由使用方按
///   `collapse < 0.5` 只给激活层（T50 下载页同口径，避免 AX 出现两个同名元素）。
struct HeaderCollapseTextBlock<Expanded: View, Compact: View>: View {
    let collapse: CGFloat
    let compactHeight: CGFloat
    let estimatedExpandedHeight: CGFloat
    private let expanded: Expanded
    private let compact: Compact
    @State private var expandedHeight: CGFloat = 0

    init(collapse: CGFloat,
         compactHeight: CGFloat,
         estimatedExpandedHeight: CGFloat,
         @ViewBuilder expanded: () -> Expanded,
         @ViewBuilder compact: () -> Compact) {
        self.collapse = min(max(collapse, 0), 1)
        self.compactHeight = compactHeight
        self.estimatedExpandedHeight = estimatedExpandedHeight
        self.expanded = expanded()
        self.compact = compact()
    }

    private var expandedBlockHeight: CGFloat {
        expandedHeight > 0 ? expandedHeight : max(compactHeight, estimatedExpandedHeight)
    }

    private var blockHeight: CGFloat {
        let from = max(expandedBlockHeight, compactHeight)
        return CGFloat(DownloadHeaderScrollPolicy.lerp(Double(from), Double(compactHeight), Double(collapse)))
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            expanded
                .fixedSize(horizontal: false, vertical: true)
                .scaleEffect(1 - 0.06 * collapse, anchor: .topLeading)
                .opacity(1 - expandedFade)
                .accessibilityHidden(collapse >= 0.5)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { height in
                    if height > 0 && height != expandedHeight {
                        expandedHeight = height
                    }
                }
            compact
                .frame(height: compactHeight, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .opacity(compactFade)
                .accessibilityHidden(collapse < 0.5)
        }
        .frame(height: blockHeight, alignment: .topLeading)
        .clipped()
    }

    /// 展开层先随滚动缩小，后段（0.35→0.85）淡出；紧凑单行（0.5→0.95）淡入。
    private var expandedFade: CGFloat {
        CGFloat(DownloadHeaderScrollPolicy.smoothstep(Double(collapse), from: 0.35, to: 0.85))
    }

    private var compactFade: CGFloat {
        CGFloat(DownloadHeaderScrollPolicy.smoothstep(Double(collapse), from: 0.5, to: 0.95))
    }
}
