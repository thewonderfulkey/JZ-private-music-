import Observation
import SwiftUI
import UIKit

// MARK: - 列表页「定位到正在播放」
//
// 老板 2026-11-20（第四十四轮）：歌单/列表越存越多，当前播的那首在哪一行要靠自己滑很久。
// 每个歌曲列表页的导航栏右侧加一个「定位」：点一下 → 滚到当前播放那一行 → 闪一下；
// 没在播放、或者当前这首不在这张列表里 → 浮一条轻提示（`ToastView`），不改播放、不弹窗。
//
// 三件事分开写，页面只管接线：
//   · `SongLocator`     —— 状态与动作（滚动 / 高亮 / 提示 / VoiceOver 播报）
//   · `LocateNowPlayingButton` —— 导航栏按钮
//   · `.locatedFlash(active:)` —— 行高亮（朱砂底色 + 左侧竖条，1.6s 后淡出）
//
// ── 第八十四轮（2026-12-09 老板录屏：定位卡死 11.6 秒 + 到位后又冻 6.2 秒）──
//
// 老写法在一个 `LazyVStack` 上直接 `scrollTo(目标)`：懒加载栈为了让目标有坐标，
// 只能把中间**每一行都先造出来** —— 跨 200 行就是几秒的主线程停顿，画面停在旧内容上，
// 看起来就是"卡死"。所以这一轮把「容器」也一起换了：**全 App 歌曲列表统一用 `List`**
// （底层是系统表格，只造屏幕上那几行，跳 700 行也是 O(1)，下载页一直就是这么干的）。
//
// 光换容器不够 —— 真让系统把 200 行动画滑过去，等于把那 200 行重新造一遍。
// 所以定位统一拆成两拍（`LocateGlide`，纯逻辑、SelfTest 钉着）：
//   ① 无动画瞬移到「目标上方 7 行」：任何距离都不卡；
//   ② 下一拍用软弹簧把最后这 7 行滑进正中：看到的是一段真实的位移，不是"闪过去"。
// 距离本来就近时，第①拍落点就在目标上方一点，观感是"轻轻上抬再落定"，不会跳。
//
// 为什么不再"贴 4 次"（0/60/160/340ms）：那是给 `LazyVStack` 的落点不准打的补丁；
// `List` 一次就准，多贴几次反而会打断第②拍的动画。

@Observable
final class SongLocator {

    /// 需要高亮的歌（按 `Song.id` 记；定位成功 1.6 秒后自动淡出）
    private(set) var highlightedSongID: String?
    /// 轻提示文案（没有在播放 / 不在此列表），1.8 秒自动消失
    private(set) var toast: String?

    private var highlightTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var glideTask: Task<Void, Never>?

    func isHighlighted(_ song: Song) -> Bool {
        highlightedSongID == song.id
    }

    /// 只弹一句提示（不滚动、不动高亮）——
    /// 给"定位前就判定这一步没必要做"的调用方用（例如下载页筛着别的歌手、而这首根本不在下载里）。
    @MainActor
    func notice(_ text: String) {
        flashToast(text)
    }

    /// 定位一次（列表行用 `Song.id` 作为 ScrollView 的 `.id()`）。
    /// - Parameters:
    ///   - current: `player.currentSong`
    ///   - songs: 列表里按显示顺序排的歌
    ///   - proxy: 该列表的 `ScrollViewProxy`
    @MainActor
    func locate(current: Song?, songs: [Song], proxy: ScrollViewProxy) {
        locate(current: current,
               songs: songs,
               rowIDs: nil,
               scroll: { id in proxy.scrollTo(id, anchor: .center) })
    }

    /// 定位一次（行的 `.id()` 不是 `Song.id` 时走这个：下载页按 `DownloadItem.id` 认，
    /// 同一首歌可以有两档音质，用 `song.id` 会撞 id）。
    /// - Parameter rowIDs: 与 `songs` 一一对应的行 id（缺省/长度不够时回落到 `song.id`）
    @MainActor
    func locate(current: Song?,
                songs: [Song],
                rowIDs: [String]?,
                scroll: @escaping (String) -> Void) {
        locateCore(current: current, songs: songs) { index, song in
            if let rowIDs, rowIDs.indices.contains(index) {
                scroll(rowIDs[index])
            } else {
                scroll(song.id)
            }
        }
    }

    /// 同上，但行 id 是 **`DownloadItem.id`（UUID）**。
    /// 第 42 轮：下载页去掉了 `.id(uuidString)`，行的 identity 直接是元素自己的 `UUID`，
    /// 这样 `ForEach` 不用每帧再算一层 String 身份。
    @MainActor
    func locate(current: Song?,
                songs: [Song],
                rowIDs: [UUID],
                scroll: @escaping (UUID) -> Void) {
        locateCore(current: current, songs: songs) { index, _ in
            guard rowIDs.indices.contains(index) else { return }
            scroll(rowIDs[index])
        }
    }

    /// 两个重载共用的一段：守卫、提示、高亮、读屏播报、两拍滑行
    @MainActor
    private func locateCore(current: Song?,
                            songs: [Song],
                            scrollTo: @escaping (Int, Song) -> Void) {
        guard let current else {
            flashToast("还没有在播放的歌")
            return
        }
        guard !songs.isEmpty else {
            // 还在加载 / 这张列表本来就是空的：别报"不在此列表"，那句话在这里是假的
            flashToast("列表还是空的")
            return
        }
        guard let index = ListLocate.index(of: current, in: songs) else {
            flashToast("《\(current.name)》不在这个列表里")
            return
        }

        let song = songs[index]

        highlightTask?.cancel()
        highlightedSongID = song.id
        highlightTask = Task { @MainActor in
            // 闪一下：1.6s 足够眼睛从按钮移过去，又不至于长时间占着一块颜色
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.45)) {
                self.highlightedSongID = nil
            }
        }

        // VoiceOver：光滚动不播报，读屏用户不知道停在哪
        if UIAccessibility.isVoiceOverRunning {
            UIAccessibility.post(notification: .announcement,
                                 argument: "已定位到第 \(index + 1) 首：\(song.name)")
        }

        glide(target: index, songs: songs, scrollTo: scrollTo)
    }

    /// 两拍滑行（见文件头）：先瞬移到目标上方，再软弹簧滑进正中。
    @MainActor
    private func glide(target index: Int,
                       songs: [Song],
                       scrollTo: @escaping (Int, Song) -> Void) {
        glideTask?.cancel()
        let plan = LocateGlide.plan(target: index, count: songs.count)

        // ① 无动画：落到「目标上方 7 行」。`List` 上是 O(1)，跨多少行都不卡。
        if let jump = plan.jump {
            scrollTo(jump, songs[jump])
        }
        guard plan.animated else { return }

        // ② 下一拍再滑：等第①拍真的画出来，否则两次 `scrollTo` 挤进同一帧，
        //    系统会按**原来的**位置起算，动画就变成"从几百行外一路飞过来"。
        glideTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(LocateGlide.prepMilliseconds) * 1_000_000)
            guard !Task.isCancelled else { return }
            let animation: Animation? = UIAccessibility.isReduceMotionEnabled
                ? nil
                : Tokens.Motion.listLocate
            withAnimation(animation) {
                scrollTo(index, songs[index])
            }
        }
    }

    @MainActor
    private func flashToast(_ text: String) {
        withAnimation(Tokens.Motion.stateChange) { toast = text }
        toastTask?.cancel()
        toastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { self.toast = nil }
        }
    }
}

// MARK: - 一次定位的滑行计划（纯逻辑在 `Services/LocateGlide.swift`，CI 钉着）
//
// 两拍：① 无动画瞬移到目标上方 `LocateGlide.settleRows` 行；② 软弹簧把最后这段滑进正中。
// 数值与边界理由写在那个文件里，改之前先看 CI 的「定位滑行计划」断言。

// MARK: - 列表容器（第 84 轮：全部歌曲列表统一成 `List`）

extension View {

    /// 歌曲行在 `List` 里的标准写法：去掉系统内边距 / 分隔线 / 行底色。
    ///
    /// 三件缺一件就会露出系统样式：行变窄、行间出现细线、或行底多一层灰。
    /// 行自己带 `.padding(.horizontal, Tokens.Spacing.pageMargin)`，所以内边距必须清零。
    func songListRow() -> some View {
        listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }

    /// 歌曲列表容器（`List`）的统一外观：平铺样式（表头吸顶）+ 不画系统底色。
    /// 「吸顶」是老板 2026-11-27 的要求（搜索框滚动时常驻），`.plain` 天然吸顶。
    func songListSurface() -> some View {
        listStyle(.plain)
            .scrollContentBackground(.hidden)
            .listSectionSeparator(.hidden)
    }
}

// MARK: - 导航栏按钮

/// 所有列表页右上角同一颗按钮：准星 + 「定位」，一枚浅朱砂胶囊。
///
/// 为什么不用纯图标：图标在这个 App 里没有唯一含义，列表页的标题栏又是空的、放得下两个字
/// ——写清楚比让人猜更省事。
///
/// 为什么图标从 `arrow.down.to.line.compact` 换成 `scope`（2026-11-20 老板反馈"有点像下载"）：
/// 那个符号是"箭头落到一条基准线上"，在 iOS 里本来就是**下载 / 存到文件**的意思，
/// 而且本 App 的下载家族已经占了 `arrow.down.circle`（`LibraryView` / `NowPlayingView` /
/// `SearchTabView` 里的「下载…」，以及下载 Tab 的 `arrow.down.circle.fill`）——
/// 定位按钮跟下载按钮长得像一家人，是符号选错了，不是位置的问题。
/// 换成准星：语义就是"对准 / 定位"，且与下载家族、搜索（`magnifyingglass`）、
/// 收藏（`heart`）、心动（`sparkles`）都不重样。
struct LocateNowPlayingButton: View {

    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "scope")
                    .font(.caption.weight(.semibold))
                Text("定位")
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)   // 两个字也得完整显示
            .foregroundStyle(Tokens.Palette.vermilion)
            .padding(.horizontal, Tokens.Spacing.xs)
            .frame(minHeight: 30)
            .background(Capsule().fill(Tokens.Palette.vermilion.opacity(0.10)))
            // 视觉仍是 30pt 的胶囊，但点击区补到 44pt（HIG 的最小触摸目标）：
            // 胶囊本身偏小，手指在导航栏上容易点到旁边而没反应。
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel("定位到正在播放")
        .accessibilityHint("滚到当前播放的那首歌并闪一下；不在本列表会提示")
    }
}

// MARK: - 行高亮

extension View {

    /// 定位命中的那一行：朱砂淡底 + 左侧竖条，`active` 变回 false 时淡出。
    ///
    /// 不放进 `SongRow` 里：列表行在页面里还套着横向边距，套在**最外层**才能整条铺满，
    /// 看起来是"这一行亮了"而不是"这块内容亮了"。
    func locatedFlash(active: Bool) -> some View {
        modifier(LocatedFlash(active: active))
    }

    /// 定位失败的轻提示（浮在迷你条上方，不吃点击）
    func locateToast(_ text: String?) -> some View {
        overlay(alignment: .bottom) {
            if let text {
                ToastView(text: text)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
    }
}

private struct LocatedFlash: ViewModifier {

    let active: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
                    .fill(Tokens.Palette.vermilion.opacity(active ? 0.14 : 0))
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(Tokens.Palette.vermilion.opacity(active ? 0.95 : 0))
                            .frame(width: 3)
                            .padding(.vertical, Tokens.Spacing.s)
                    }
            }
            .animation(reduceMotion ? .easeOut(duration: 0.15) : Tokens.Motion.stateChange,
                       value: active)
    }
}
