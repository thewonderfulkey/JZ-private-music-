import Foundation

/// 歌词白底归属策略（M8-11 老板口径，2026-12-25，含当日追加）：
/// - 自动跟随播放时歌词不带任何白底（不挂行、也不显示中央块）；
/// - 只有用户手动滑动/浏览歌词时，才在歌词区屏幕中央显示一块固定白底常显，
///   滚动过程中不随最近行切换、不消失再出现；离开手动浏览后白底消失。
public enum LyricsHighlightPolicy {
    /// 是否显示屏幕中央固定白底（只在手动浏览时）。
    public static func showsCenterPlate(manual: Bool) -> Bool { manual }
}
