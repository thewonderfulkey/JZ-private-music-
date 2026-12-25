import Foundation

/// 歌词白底归属策略（M8-11 老板口径，2026-12-25）：
/// - 自动跟随播放时，白底挂在当前播放行（行内高亮）；
/// - 用户开始手动滑动/浏览后，行内白底全部撤掉，改由歌词区中央一块固定白底常显，
///   滚动过程中不随最近行切换、不消失再出现；离开手动浏览后恢复当前行高亮。
public enum LyricsHighlightPolicy {
    /// 行内白底应该落在哪一行；手动浏览时为 nil（改用中央固定白底）。
    public static func rowHighlightIndex(manual: Bool, current: Int?) -> Int? {
        manual ? nil : current
    }

    /// 是否显示屏幕中央固定白底（只在手动浏览时）。
    public static func showsCenterPlate(manual: Bool) -> Bool {
        manual
    }
}
