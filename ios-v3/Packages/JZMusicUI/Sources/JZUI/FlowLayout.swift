import SwiftUI

/// 紧凑流式布局（旧版 `SearchTabView.FlowLayout` 同款；全仓唯一实现，放 JZUI 供搜索历史等复用）。
///
/// 行为：
/// - 子项从左到右排，放不下就换行；列间距与行间距同为 `spacing`（旧版搜索历史 = 8）；
/// - 长词（单行宽超过容器）按容器宽重新测量，让文字自行换行，不横向溢出；
/// - 整行按 `alignment` 对齐（默认 `.leading` 保持旧行为；播放页曲风胶囊用 `.center` 居中）；
/// - 其它页面若需流式胶囊，直接复用本布局，不另写第二份。
public struct FlowLayout: Layout {
    /// 每一行在容器内的水平对齐方式。
    public enum RowAlignment: Sendable {
        case leading
        case center
        case trailing
    }

    public var spacing: CGFloat
    public var alignment: RowAlignment

    public init(spacing: CGFloat = 8, alignment: RowAlignment = .leading) {
        self.spacing = spacing
        self.alignment = alignment
    }

    private struct Row {
        var indices: [Int]
        var sizes: [CGSize]
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews,
                             cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let rows = layoutRows(subviews, maxWidth: maxWidth)
        let height = rows.reduce(0) { $0 + $1.height }
            + spacing * CGFloat(max(0, rows.count - 1))
        let width = proposal.width ?? (rows.map(\.width).max() ?? 0)
        return CGSize(width: width, height: height)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize,
                              subviews: Subviews, cache: inout ()) {
        let maxWidth = bounds.width > 0 ? bounds.width : .infinity
        let rows = layoutRows(subviews, maxWidth: maxWidth)
        // 居中/右对齐只影响行在容器内的起点；行内子项顺序与换行阈值不变。
        var y = bounds.minY
        for row in rows {
            let slack = max(0, bounds.width - row.width)
            let rowOrigin: CGFloat
            switch alignment {
            case .leading: rowOrigin = bounds.minX
            case .center: rowOrigin = bounds.minX + slack / 2
            case .trailing: rowOrigin = bounds.minX + slack
            }
            var x = rowOrigin
            for (offset, index) in row.indices.enumerated() {
                let size = row.sizes[offset]
                subviews[index].place(at: CGPoint(x: x, y: y),
                                      proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    /// 统一测量/分行逻辑：`sizeThatFits` 与 `placeSubviews` 共用，保证两次计算一致。
    private func layoutRows(_ subviews: Subviews, maxWidth: CGFloat) -> [Row] {
        var rows: [Row] = []
        var current = Row(indices: [], sizes: [])
        for index in subviews.indices {
            let subview = subviews[index]
            var size = subview.sizeThatFits(.unspecified)
            if maxWidth.isFinite, size.width > maxWidth, maxWidth > 0 {
                let fitted = subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
                size = CGSize(width: min(max(fitted.width, 0), maxWidth),
                              height: max(fitted.height, 0))
            }
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if !current.indices.isEmpty, needed > maxWidth {
                rows.append(current)
                current = Row(indices: [], sizes: [])
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(index)
            current.sizes.append(size)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}
