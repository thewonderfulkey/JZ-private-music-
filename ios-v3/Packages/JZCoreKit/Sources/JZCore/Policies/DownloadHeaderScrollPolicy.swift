import Foundation

/// 下载页头部随列表滚动逐帧收缩的策略（T50/T52，2026-12-28 老板反馈）。
///
/// T50：滚动内容偏移直接映射为 0...1 连续进度（0 = 展开头图卡片，1 = 单行摘要条），UI 按进度逐帧插值；
/// T52：收缩行程 120 → 240pt（约 2 倍），并在偏移→进度之间加 ease-out（起点跟手、终点柔和），
/// 避免一次普通下滑 0.2–0.3 秒就缩到底、看起来“一下就没了”。仍无阈值开关、无 withAnimation 跳变。
public enum DownloadHeaderScrollPolicy {
    /// 从完全展开到完全收起所需的列表内容偏移（pt）。T52：120 → 240（约 2 倍行程）。
    public static let collapseDistance: Double = 240

    /// 列表内容偏移 → 0...1 连续收缩进度（负偏移/超出范围夹紧；非有限值按 0 处理）。
    /// 先做线性截断 `t = clamp(offset / collapseDistance, 0, 1)`，再走 ease-out：`t * (2 - t)`。
    public static func progress(offset: Double) -> Double {
        guard offset.isFinite else { return 0 }
        return easeOut(clamp(offset / collapseDistance, 0, 1))
    }

    /// 滚动收缩只跟真实滚动行程（T96，2026-12-31）：把橡皮筋/回弹的越界偏移夹回
    /// `[0, 可滚动行程]`。`offset` 已加 top inset；可滚动行程 = max(0, 内容高 + 上下 inset − 容器高)。
    /// 内容装得下（可滚动行程 0）时永远返回 0 —— 头部不跟着回弹收缩，短列表不再「位移↔头部高度」反复抖。
    public static func clampedOffset(_ offset: Double, contentHeight: Double, containerHeight: Double,
                                     topInset: Double, bottomInset: Double) -> Double {
        guard offset.isFinite else { return 0 }
        let content = contentHeight.isFinite ? contentHeight : 0
        let container = containerHeight.isFinite ? containerHeight : 0
        let top = topInset.isFinite ? topInset : 0
        let bottom = bottomInset.isFinite ? bottomInset : 0
        let scrollable = max(0, content + top + bottom - container)
        return min(max(offset, 0), scrollable)
    }

    /// ease-out 二次曲线：两端 0/1；起点斜率 2（开头跟手），终点斜率 0（收拢柔和）。
    public static func easeOut(_ linear: Double) -> Double {
        let t = clamp(linear, 0, 1)
        return t * (2 - t)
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
