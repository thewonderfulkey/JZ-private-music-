import Foundation

/// 下载页头部随列表滚动逐帧收缩的策略（T50，2026-12-28 老板反馈）。
///
/// 原先“滚动超过 36pt 瞬间切到紧凑条”是阈值开关，观感生硬；现在滚动内容偏移直接映射为
/// 0...1 连续进度（0 = 展开头图卡片，1 = 单行摘要条），UI 按进度逐帧插值尺寸/字号/间距/透明度，
/// 不再出现跳变。回滚时同一函数反向逐帧放大恢复。
public enum DownloadHeaderScrollPolicy {
    /// 从完全展开到完全收起所需的列表内容偏移（pt）。
    public static let collapseDistance: Double = 120

    /// 列表内容偏移 → 0...1 连续收缩进度（负偏移/超出范围夹紧；非有限值按 0 处理）。
    public static func progress(offset: Double) -> Double {
        guard offset.isFinite else { return 0 }
        return clamp(offset / collapseDistance, 0, 1)
    }

    /// 按进度线性插值（UI 逐帧调用尺寸/字号/间距）。
    public static func lerp(_ from: Double, _ to: Double, _ progress: Double) -> Double {
        from + (to - from) * clamp(progress, 0, 1)
    }

    /// 子区间平滑过渡（smoothstep，两端导数为 0）：用于图标/文字交叉淡入淡出，
    /// 以及卡片背景/圆角在末段自然溶解。
    public static func smoothstep(_ progress: Double, from: Double, to: Double) -> Double {
        guard to > from else { return progress >= to ? 1 : 0 }
        let t = clamp((progress - from) / (to - from), 0, 1)
        return t * t * (3 - 2 * t)
    }

    private static func clamp(_ value: Double, _ lower: Double, _ upper: Double) -> Double {
        min(max(value, lower), upper)
    }
}
