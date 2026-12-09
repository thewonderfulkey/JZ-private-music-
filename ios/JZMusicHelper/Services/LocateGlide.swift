import Foundation

// MARK: - 「定位到正在播放」的滑行计划（纯逻辑，无 SwiftUI）
//
// 第 84 轮（2026-12-09 老板录屏）：在「我的歌单」（733 首）里点「定位」，
// 画面整屏不动 5.3 秒（还停在旧的第 39–44 行），然后**瞬间跳**到目标，再冻 6.2 秒；
// 另一次是冻 4.1 秒 + 到位后冻 4.4 秒。老板的原话："会卡死，必须等待"。
//
// 真因不是网慢、不是封面下载，是**滚动容器**：`LazyVStack` 为了让 `scrollTo(目标)`
// 知道目标行在哪，必须把中间每一行都先造出来 —— 跨 200 行就是几秒的主线程停顿。
// 所以这一轮把歌曲列表统一换成 `List`（系统表格，只造屏幕上那几行，跳 700 行也是 O(1)）。
//
// 光换容器还不够：**动画**本身也会把那几百行重新造一遍（系统真的会把它们滑过去）。
// 所以一次定位拆两拍：
//   ① 无动画瞬移到「目标上方 `settleRows` 行」—— 任何距离都不卡；
//   ② 下一拍用软弹簧把最后这 7 行滑进正中 —— 看到的是真实位移，不是"闪过去"。
//
// 拆完的观感：远距离 = "一下子到附近 → 滑进正中"；本来就近 = "轻轻上抬 → 落定"。
// 两个数都可调，动之前先看 CI 里那几条「定位滑行计划」断言。
enum LocateGlide {

    /// 最后滑进来的行数：约半屏多一点。够看出是"滑过去"，又不让人等。
    static let settleRows = 7

    /// 第①拍落地 → 第②拍开滑之间留的帧（毫秒）。
    /// 留少了两次 `scrollTo` 会挤进同一帧：系统按**原来的**位置起算，动画就变成
    /// "从几百行外一路飞过来"（正是我们要消灭的那件事）。60fps 一帧 ≈ 16.7ms。
    static let prepMilliseconds = 24

    /// 滑行时长（秒）。再长显得拖沓，再短就看不出是在滑。
    static let durationSeconds: Double = 0.38

    /// 一次定位的动作计划。
    ///
    /// - Parameters:
    ///   - target: 命中行下标（由 `ListLocate.index(of:in:)` 给出）
    ///   - count: **这次列表**的行数（`songs.count`，不是全库、不是下载总数）
    /// - Returns: `jump` = 第①拍落点行号（nil = 不用第①拍，直接滑即可）；
    ///            `animated` = 第②拍要不要滑
    ///
    /// 边界：目标在最前面几行时第①拍落在 0（从顶上滑下来，比远跳自然）；
    /// 目标正好是第 0 行时两拍合一（什么都不用做，只闪一下）。
    static func plan(target: Int, count: Int) -> (jump: Int?, animated: Bool) {
        guard count > 0 else { return (nil, false) }
        let clamped = min(max(target, 0), count - 1)
        let jump = max(0, clamped - settleRows)
        guard jump != clamped else { return (nil, false) }
        return (jump, true)
    }
}
