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

// MARK: - 歌曲集合页的头部：**零件**，不是模板（2026-12-10 老板改口径）
//
// 老板原话（2026-12-10 15:07）：「放弃 session-7518a168… 里完全全局的改动，改用
// 部分全局部分定制的方式，这样主题大概一样但是每个页面又有特色区分」。
//
// 上一版把 9 个页面全塞进一个 `SongListHeader`（`extra` / `leading` / `metaText` /
// `showsPlayAll` 四个开关），结果「谁在按钮左边、谁在按钮上面」由模板替每页决定，
// 改一页就动九页。这一版把它拆成零件：
//
//   · `PlayAllButtons`   —— 播放全部 / 随机（**行为与外观一字未动**）
//   · `SongActionRow`    —— 只负责这一行的排布：[前置件] 播放全部 随机，永远靠左
//   · `SongHeaderCaption`—— 按钮行下面那行小字（共 N 首 / 来源）
//   · `SongHeaderSearch` —— 本页搜索框 + 筛选计数
//   · `SongHeaderStack`  —— 把上面几块竖着摞起来，只管间距与纸底
//
// 每个页面自己决定第一块放什么（平台标 / 期数胶囊 / 封面卡 / 头像 / 什么都不放），
// 也自己决定信息块与按钮行谁上谁下。**布局是页面的事，零件只管一致的那部分。**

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

// MARK: - 零件：按钮行（[前置件] 播放全部 随机）

/// 页头里「播放全部 / 随机」那一行。**只排这一行**，不决定页面结构。
///
/// 老板 2026-12-10：「播放全部和随机设置为靠左」，并且要能在这两个键**前面**放东西：
/// 酷我/网易榜放平台小标、B站榜放期数胶囊。所以前置件是一个插槽，页面给什么放什么。
///
/// 口径（与 `PlayAllButtons` 一致，一个字没改）：
///   · 整行靠左；两个键按内容取宽、任何情况下不压缩（压缩只发生在左边那行文案上）
///   · 可点区域 44pt；`compact` 只缩内边距与高度，**字号与文字不动**
struct SongActionRow<Leading: View>: View {

    var isEnabled: Bool = true
    var compact: Bool = false
    var onPlayAll: () -> Void
    var onShuffle: () -> Void
    /// 与按钮同排、在它们左边的件（平台标 / 期数胶囊）
    @ViewBuilder var leading: () -> Leading

    var body: some View {
        HStack(alignment: .center, spacing: Tokens.Spacing.s) {
            leading()
            PlayAllButtons(isEnabled: isEnabled, compact: compact) {
                onPlayAll()
            } onShuffle: {
                onShuffle()
            }
            Spacer(minLength: Tokens.Spacing.xs)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension SongActionRow where Leading == EmptyView {

    /// 前面什么都不放（收藏 / 我的歌单 / 其余列表页）
    init(isEnabled: Bool = true,
         compact: Bool = false,
         onPlayAll: @escaping () -> Void,
         onShuffle: @escaping () -> Void) {
        self.init(isEnabled: isEnabled,
                  compact: compact,
                  onPlayAll: onPlayAll,
                  onShuffle: onShuffle,
                  leading: { EmptyView() })
    }
}

// MARK: - 零件：按钮行下面那行小字

/// 「共 100 首 · 酷我官方榜 · 每日更新」这类副行。
/// 放按钮下面而不是挤在按钮右边：右边一旦同时有长文案和期数胶囊，两边互相压。
struct SongHeaderCaption: View {

    let text: String

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - 零件：本页搜索框 + 筛选计数

/// 本页搜索框（+ 只有筛选时才出现的计数行）。所有列表页共用这一份。
struct SongHeaderSearch: View {

    @Binding var search: ListSearchState
    var placeholder: String = "搜索本页歌曲、歌手、专辑"
    /// 过滤后还剩几首
    var shownCount: Int? = nil
    /// 整页多少首
    var totalCount: Int? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
            ListSearchField(state: $search, placeholder: placeholder)

            // 没搜索词时不显示计数行（标题块里已有「N 首」），只有筛选时才出现
            if let shownCount, let totalCount,
               let text = SongListFilter.filteredMetaText(shown: shownCount,
                                                           total: totalCount,
                                                           query: search.committed) {
                Text(text)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }
}

// MARK: - 零件：头部竖向容器（只管间距与纸底）

/// 页面把头部件竖着摞进来即可：间距、左右边距、吸顶用的不透明纸底都在这里，
/// **顺序和内容由页面决定**（这就是「部分定制」）。
struct SongHeaderStack<Content: View>: View {

    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s) {
            content()
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
        .padding(.bottom, Tokens.Spacing.xs)
        // 吸顶时要盖住下面滚过去的行：必须是不透明底色
        .background(Tokens.Palette.paper)
    }
}

// MARK: - 零件：榜单页的平台小标

/// 榜单页头部那块方形小标（2026-12-10 老板：像下载页 / 我的收藏页那块 logo 的缩小版，
/// 放在「播放全部」**前面**，正好填掉 v2.4.208 里按钮左边那块空）。
///
/// 为什么自绘而不是塞官方图：仓库里没有酷我/网易的 logo 素材，官方图是别人的商标图、
/// 还要处理透明边和深色底；自绘一个「品牌色方块 + 白色符号」在深浅两种底色下都清楚，
/// 且零素材、零体积。
struct ChartPlatformMark: View {

    enum Brand: String {
        case kuwo
        case netease

        /// 品牌色（从亮到暗做一层渐变，和收藏/下载那块 96pt 卡同一手法）
        var gradient: [Color] {
            switch self {
            case .kuwo:
                return [Color(red: 0.22, green: 0.63, blue: 1.00),
                        Color(red: 0.04, green: 0.38, blue: 0.88)]
            case .netease:
                return [Color(red: 0.95, green: 0.27, blue: 0.25),
                        Color(red: 0.66, green: 0.04, blue: 0.07)]
            }
        }
    }

    let brand: Brand
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
                .fill(LinearGradient(colors: brand.gradient,
                                     startPoint: .topLeading,
                                     endPoint: .bottomTrailing))
            switch brand {
            case .kuwo:
                // 文字标必须用相对字号（跟随 Dynamic Type），再用 minimumScaleFactor
                // 收进 44pt 方块里——最大字号档下不会把方块撑破。
                Text("K")
                    .font(.system(.title2, design: .rounded).weight(.heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .foregroundStyle(.white)
            case .netease:
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.44, weight: .bold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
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
//
// 注意：这个壳是**不可见的管线**（容器/底色/定位/清搜索），不是头部模板——
// 头部长什么样由页面自己用上面的零件拼（见文件顶部 2026-12-10 的说明）。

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
