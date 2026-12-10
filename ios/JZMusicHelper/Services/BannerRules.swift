import Foundation

// MARK: - BANNER 轮播规则（2026-11-27，发现页 2.0 Task 5）
//
// 老板口径：BANNER 要能滑、能关，**只跳站内**（点外链等于把用户扔出 App）。
// 这里只放纯逻辑，UI 与网络都不进来，方便 CI 断言（本机无 Xcode，视图层只能靠真机验收）。

enum BannerRules {

    /// 自动轮播间隔（秒）
    static let autoAdvanceSec: Double = 4

    /// BANNER 图的解码尺寸（最长边，像素）。
    ///
    /// 2026-12-10（老板：「BANNER 的图片为什么也这么模糊」）：
    /// 全 App 的图都走 `CoverImageCache`，而它默认按 **300px** 解码 —— 那是"列表里 52pt 封面"
    /// 的尺寸（52pt × @3x = 156px，300 有富余）。可 BANNER 是**通栏**：
    /// 393pt 宽 × @3x ≈ **1179px**，用 300px 的图去铺，等于放大近 4 倍，字和封面全糊。
    /// 现在 BANNER 单独用这个尺寸解码（缓存键带 `#px` 后缀，不和封面共用一份降采样结果）。
    static let maxPixel: Int = 1400

    /// 0 条就整块不渲染（不留空壳）；1 条也不渲染轮播——一张图自动切来切去看着像闪屏
    static func shouldShow(count: Int) -> Bool { count > 0 }

    /// 只有 1 条时原地不动：不启定时器，省电也避免"同一张图自己闪"
    static func shouldAutoAdvance(count: Int) -> Bool { count > 1 }

    /// 循环下一张（右滑到末尾回到第一张；传负数也回绕，左滑用得上）
    static func nextIndex(current: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        let i = current % count
        return i < 0 ? i + count : i
    }

    /// 自动轮播的下一个下标：最后一张之后回到 0（不反向、不夹在末尾）
    static func advanced(from current: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return nextIndex(current: current + 1, count: count)
    }

    /// 只留**站内可跳**的 banner：`playlistID` 为空的是演出/外链（网易 targetType 3000），
    /// 点了会把用户扔出 App，所以直接不进轮播。
    static func usable(_ items: [NeteaseBannerItem]) -> [NeteaseBannerItem] {
        items.filter { !$0.image.isEmpty && $0.playlistID != nil }
    }

    /// 图上要不要压一行文案。
    ///
    /// 实测（2026-11-27）网易 banner 的 `typeTitle` 只有「歌单」「演出」「独家策划」这种**类别词**，
    /// 不是这条 banner 的名字；直接压在图下面，八张图里四张写着"歌单"，看着像没做完。
    /// 图自己带文案，所以类别词一律不显示；只有真给了像样标题时才压。
    static func caption(_ raw: String) -> String? {
        let title = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        let generic: Set<String> = ["歌单", "演出", "独家策划", "新歌", "数字专辑", "专题", "活动"]
        if generic.contains(title) { return nil }
        // 太短又不像人名的也当类别词（"MV"/"Live" 这类）
        if title.count <= 2 { return nil }
        return title
    }
}
