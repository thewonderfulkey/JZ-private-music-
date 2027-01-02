import Foundation

/// 下载页列表的「首屏窗口」（M8-26 T123；迁移旧版 `DownloadListPaging` 口径，唯一分页真值源）。
///
/// 只决定**渲染哪些行**：完整筛选结果与组序仍由 `DownloadListQuery.sortedAll(_:)` / `.groups(_:)` 给出，
/// 播放/全选/定位/统计一律用完整结果，不因窗口缩水。
/// 进行中组始终全部显示（不占窗口预算）；已完成 → 失败按完整顺序取前 `limit` 条。
///
/// 口径（旧版 v2.4.53 真机 perf 实测后定稿，2026-11-21）：
/// 首屏 `firstFrame` 行 → 每拍 +`fillChunk` 补到 `fillTarget` → 滑到底/点「继续加载」每次 +`pageStep`。
public enum DownloadListPaging {
    public static let firstFrame = 8
    public static let fillTarget = 80
    public static let fillChunk = 4
    public static let pageStep = 24

    /// 窗口内的行：参数必须是 `DownloadListQuery.displayOrdered` 的展示顺序（active → completed → failed）。
    /// 进行中全部保留；其余（已完成 → 失败）取前 `limit` 条。
    public static func page(_ ordered: [DownloadItem], limit: Int) -> [DownloadItem] {
        let active = ordered.filter { $0.group == .active }
        let rest = ordered.filter { $0.group != .active }
        return active + rest.prefix(max(0, limit))
    }

    /// 是否还有未渲染的非进行中行（按完整筛选结果计）。
    public static func hasMore(_ sorted: [DownloadItem], limit: Int) -> Bool {
        let restCount = sorted.filter { $0.group != .active }.count
        return max(0, limit) < restCount
    }

    /// 滑到底 / 点「继续加载」：窗口 +`pageStep`，不超过可加载总数。
    public static func nextLimit(_ current: Int, restCount: Int) -> Int {
        min(max(0, restCount), max(0, current) + pageStep)
    }

    /// 首屏分块补行：每拍 +`chunk`，不超过 `target`。
    public static func nextFillLimit(_ current: Int, target: Int, chunk: Int = fillChunk) -> Int {
        guard target > 0, chunk > 0 else { return max(0, current) }
        return min(target, max(0, current) + chunk)
    }

    /// 当前窗口的「非进行中」额度（首屏补行的目标上限）：总行数去掉进行中行。
    public static func restCount(_ sorted: [DownloadItem]) -> Int {
        sorted.filter { $0.group != .active }.count
    }

    /// 不排序的「非进行中可展示」条数（与 `restCount(displayOrdered(items))` 同口径）：
    /// `listed` 之外的状态（排队/解析/待确认/取消）不展示、不计数。T126：首屏补行 18 拍都要拿这个上限，
    /// 不能为了一个数每拍重排 683 首下载记录。
    public static func restCount(visible items: [DownloadItem]) -> Int {
        items.reduce(0) { count, item in
            guard let group = DownloadGroup.group(for: item.status) else { return count }
            return count + (group == .active ? 0 : 1)
        }
    }

    /// 当前窗口已渲染的行数（含进行中）。
    public static func shownCount(_ sorted: [DownloadItem], limit: Int) -> Int {
        page(sorted, limit: limit).count
    }

    /// 定位：目标在完整排序结果里的索引 → 至少需要多大的窗口才能把该行渲染出来；
    /// 目标在进行中组时窗口不用扩（返回 0）。
    public static func limitRevealing(index: Int, in sorted: [DownloadItem]) -> Int {
        guard sorted.indices.contains(index) else { return 0 }
        let activeCount = sorted.filter { $0.group == .active }.count
        if index < activeCount { return 0 }
        return index - activeCount + 1
    }
}
