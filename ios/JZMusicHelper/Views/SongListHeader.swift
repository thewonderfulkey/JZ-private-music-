import SwiftUI

// MARK: - 本页搜索的两段式状态（2026-11-27 老板纠正后重做）
//
// 老板口径（原话大意）：**「zh」还没敲完、回车还没按，列表就被清空了**——不对。
// 正确行为是：输入过程中**只改文字、不过滤**；按键盘上的「搜索/回车」才把关键词应用到列表。
//
// 所以搜索词有两份：
//   · `typed`     —— 输入框里正在打的字（每敲一下就变，但**不影响列表**）
//   · `committed` —— 已经按过回车的关键词（列表只认这一份）
// 列表过滤、计数行、"没匹配"提示、播放范围，全部只看 `committed`。
//
// 「空结果不是死路」也靠这里保证：`clear()` 会同时清掉两份，
// 输入框（常驻在头部）里那行字也一并清空，列表立刻回到全量。

// MARK: - 歌曲集合页的头部（2026-11-27 老板：歌单/收藏/下载头部统一三件套）
//
// 老板原话：「凡是歌单列表的地方，头部统一三件套：播放全部 / 随机 / 搜索框；
// 缺哪个补哪个，已有的不要重复加；行为和现有实现完全一致（另造一套不行）。」
//
// 「播放全部 / 随机」用现成的 `PlayAllButtons`；搜索框是这一层新增，
// 吸顶靠页面的 `LazyVStack(pinnedViews: [.sectionHeaders])` + 这里的不透明纸底。

/// 列表内搜索框：胶囊 + 放大镜 + 清除 + 键盘「搜索」键
struct ListSearchField: View {

    @Binding var state: ListSearchState
    var placeholder: String = "搜索本页歌曲、歌手、专辑"

    var body: some View {
        HStack(spacing: Tokens.Spacing.xs) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
            TextField(placeholder, text: $state.typed)
                .font(.subheadline)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                // 实时过滤（老板第二次口径）：每敲一下就走；「搜索」键只是顺手收键盘
                .submitLabel(.search)
                .onSubmit { KeyboardDismiss.dismiss() }
                .accessibilityLabel(placeholder)
            if !state.typed.isEmpty || state.isFiltering {
                Button {
                    state.clear()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.tertiary)
                        .frame(width: 28, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityLabel("清除搜索")
            }
        }
        .padding(.leading, Tokens.Spacing.s)
        .padding(.trailing, Tokens.Spacing.xxs)
        .frame(minHeight: 38)
        .background(Capsule().fill(Tokens.Palette.paperElevated))
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
    }
}

/// 歌曲集合页的**全局模板**头部：信息块 → 「播放全部 / 随机」（永远靠左）→ 搜索框 →（仅筛选时）计数行
///
/// 老板 2026-12-10（第三轮）：「我的歌单中，播放全部按钮前还有信息，且按钮要重新靠左，
/// 你需要改的是**全局模板**，然后应用到全部，现在依然有部分不是全局生效的」。
///
/// 所以这一版把"按钮前面能不能放东西"直接钉死在模板里：
///   · `extra`   —— 页面自己的信息块（封面/标题/副行/期数说明），**永远渲染在按钮上方**；
///   · `leading` —— 与按钮**同一行**的前置控件（B站榜的期数胶囊），不参与截断；
///   · 按钮行只有「播放全部 / 随机」，靠左；`metaText` 靠右（"共 N 首"这类）；
///   · 页面不再自己拼按钮、不再自己决定按钮左右。
struct SongListHeader: View {

    let songCount: Int
    @Binding var search: ListSearchState
    var showsPlayAll: Bool = true
    var searchPlaceholder: String = "搜索本页歌曲、歌手、专辑"
    /// 过滤后还剩几首（只在已提交关键词时显示计数行）
    var shownCount: Int? = nil
    /// 按钮行右侧的元信息（"共 20 首" / "100 首 · 网易官方榜"）
    var metaText: String? = nil
    var onPlayAll: () -> Void = {}
    var onShuffle: () -> Void = {}
    /// 页面自己的信息块（渲染在按钮行**上方**）
    var extra: AnyView? = nil
    /// 与按钮**同一行**的前置控件（B站榜的期数胶囊）
    var leading: AnyView? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s) {
            if let extra {
                extra
            }

            HStack(alignment: .center, spacing: Tokens.Spacing.s) {
                if let leading {
                    leading.fixedSize(horizontal: true, vertical: false)
                }
                if showsPlayAll {
                    PlayAllButtons(isEnabled: songCount > 0) {
                        onPlayAll()
                    } onShuffle: {
                        onShuffle()
                    }
                }
                Spacer(minLength: Tokens.Spacing.xs)
                if let metaText {
                    Text(metaText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .monospacedDigit()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            ListSearchField(state: $search, placeholder: searchPlaceholder)

            // 没搜索词时不显示计数行（页面标题块里已有「N 首」），只有筛选时才出现
            if let shownCount,
               let text = SongListFilter.filteredMetaText(shown: shownCount,
                                                           total: songCount,
                                                           query: search.committed) {
                Text(text)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
        .padding(.bottom, Tokens.Spacing.xs)
        // 吸顶时要盖住下面滚过去的行：必须是不透明底色
        .background(Tokens.Palette.paper)
    }
}

extension View {
    /// 让 `LazyVStack` 的 section header 吸顶时有一个干净的纸底（不带阴影，避免页内出现横条）
    func stickySectionBackground() -> some View {
        background(Tokens.Palette.paper)
    }

    /// 列表页的「定位到正在播放」：**一条修饰符接上**（导航栏按钮 + 失败轻提示）。
    ///
    /// 老板 2026-12-10：「定位这个功能也是一个全局功能，只要有榜单这个东西就应该有定位」。
    /// 以前只有 6 个页面各自手接（`SongLocator` + `LocateNowPlayingButton` + `.locateToast` 三行），
    /// 网易榜/网易歌单/B站榜漏了就一直没有。现在统一成这一条：调用方只需要
    ///   ① `@State private var locator = SongLocator()`
    ///   ② 列表挂 `.nowPlayingLocator(locator, current: player.currentSong, songs: visibleSongs, proxy: proxy)`
    ///   ③ 行上挂 `.locatedFlash(active: locator.isHighlighted(song))`
    func nowPlayingLocator(_ locator: SongLocator,
                           current: Song?,
                           songs: [Song],
                           proxy: ScrollViewProxy) -> some View {
        self
            .locateToast(locator.toast)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    LocateNowPlayingButton {
                        locator.locate(current: current, songs: songs, proxy: proxy)
                    }
                }
            }
    }
}

// MARK: - 歌曲列表页骨架（2026-12-10：老板要求把 9 页各自拼的部分合并成一套）
//
// 老板原话：「把刚才全局公用的 9 处你建议的合并，共同出一个包」。
//
// 合并之前，9 个页面各自重复写同一段壳：
//   `ScrollViewReader { List { Section { 行 } header: { SongListHeader(...) } } }`
//   + `.songListSurface()` + `.readableWidth()` + `.scrollIndicators(.hidden)`
//   + 右侧「定位」按钮 + 定位失败的轻提示 + 离开时清掉本页搜索词。
// 每一处漏一行，那个页面就少一个能力（这一轮网易榜/B站榜就是漏了「定位」）。
//
// 现在壳只在这里有一份：页面只提供「头部内容」和「行内容」，
// 容器、吸顶、纸底、定位、清搜索全部自动一致。

struct SongCollectionScaffold<Content: View>: View {

    @Binding var search: ListSearchState
    let locator: SongLocator
    /// 定位要用的歌（按**屏幕上这一列**的顺序：筛选后就是筛选结果，和实际行号对得上）
    let locateSongs: [Song]
    /// 正在播放的那首（`player.currentSong`）
    let current: Song?
    /// 离开页面时清掉本页搜索词（与原来 7 个页面的 `.onDisappear { search.clear() }` 一致）
    var clearsSearchOnDisappear: Bool = true

    /// `List { ... }` 里面的内容（Section 由页面自己写——各页的段结构不同）
    @ViewBuilder var list: () -> Content

    var body: some View {
        ScrollViewReader { proxy in
            List {
                list()
            }
            .songListSurface()
            .readableWidth()
            .scrollIndicators(.hidden)
            // 页面底色统一在这里上（2026-12-10：老板发现有的榜单页整页变纯黑、有的还是纸色，
            // 原因是各页自己挂 .background，迁移时漏掉哪个就黑一页）
            .background(Tokens.Palette.paper.ignoresSafeArea())
            .nowPlayingLocator(locator, current: current, songs: locateSongs, proxy: proxy)
        }
        .onDisappear {
            if clearsSearchOnDisappear { search.clear() }
        }
    }
}


/// 列表区里的"搜了但没命中"行（2026-11-27 真机 bug 的修法）
///
/// 只占列表区域，**不动头部**——搜索框常驻，用户可以改词，也可以点「清除搜索」回到全量。
struct ListNoMatchRow: View {

    let query: String
    let onClear: () -> Void

    var body: some View {
        VStack(spacing: Tokens.Spacing.s) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(.tertiary)
            Text("没有匹配「\(query.trimmingCharacters(in: .whitespacesAndNewlines))」的歌")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                Haptics.trackChange()
                onClear()
            } label: {
                Text("清除搜索")
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, Tokens.Spacing.m)
                    .frame(minHeight: 34)
                    .background(Capsule().fill(Tokens.Palette.vermilion.opacity(0.12)))
                    .foregroundStyle(Tokens.Palette.vermilion)
            }
            .buttonStyle(.press)
            .accessibilityHint("清空搜索词，恢复整页列表")
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Tokens.Spacing.pageMargin)
        .padding(.vertical, Tokens.Spacing.xl)
        .accessibilityElement(children: .contain)
    }
}
