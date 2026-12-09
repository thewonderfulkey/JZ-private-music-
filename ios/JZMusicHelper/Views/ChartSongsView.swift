import SwiftUI

// MARK: - 榜单歌曲页（发现页「热门音乐 → 查看全部」的落地页）
//
// 与歌单广场 / 歌手页同一套骨架：**这里的每首歌都已经带着平台 id（酷我 rid）**，
// 点开不需要再四平台搜索，整榜可以直接进队列——所以顶部给「播放全部」，点行就是整榜为队列起播。
//
// 数据来自 `KuwoChart`：酷我官方榜、匿名接口、每日更新。榜单曲没有封面字段，
// 行内封面走 `CoverImageCache` → `CoverResolver` 的酷我 rid 分支（同平台按 rid 取图）。
struct ChartSongsView: View {

    @Environment(PlayerEngine.self) private var player
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router

    /// 默认就是编辑精选里挂的「酷我热歌榜」；以后要挂别的榜，只换这一个参数。
    var chart: KuwoChart.Chart = .hot

    @State private var page: KuwoChart.Page?
    /// 当前页面数据是哪一天的：App 挂着跨过 0 点再进榜单页时，必须按新的一天重取
    @State private var pageDay: Int = -1
    @State private var loading = false
    @State private var failed = false
    /// 第四十四轮：「定位到正在播放」的状态
    @State private var locator = SongLocator()
    /// 2026-11-27（老板）：本页搜索——只筛这一页的歌，不打网络；队列仍是整榜
    /// 2026-11-27（老板纠正）：搜索改成**提交式**——输入只改文字，回车/键盘「搜索」才过滤
    @State private var search = ListSearchState()

    /// 播放范围口径（老板 2026-11-27 确认）：**播放全部 / 随机 / 点行起播 都用这一份**——
    /// 有搜索词时 = 筛选结果；没有搜索词时它 == 整页，所以行为与加搜索之前一致。**不要改回整页。**
    /// 搜索过滤后的曲目（空查询 = 全部）
    private var visibleSongs: [Song] {
        SongListFilter.filter(page?.songs ?? [], query: search.committed)
    }

    /// 是否处于"搜了但没命中"（抽成小属性：避免超长表达式让编译器推断超时）
    private var isNoMatch: Bool {
        SongListRules.noMatch(totalCount: page?.songs.count ?? 0,
                                 shownCount: visibleSongs.count,
                                 query: search.committed)
    }

    var body: some View {
        ScrollViewReader { proxy in
            // 第 84 轮（2026-12-09）：`LazyVStack` → `List`。定位要跨几百行，
            // 懒加载栈只能靠"把中间每一行造出来"算坐标，真机就是 5–11 秒的整屏冻结；
            // `List` 是系统表格，只造屏幕上那几行，跳多远都 O(1)（下载页一直这么干）。
            List {
                // 2026-11-27（老板）：头部三件套吸顶（播放全部/随机原有 + 本页搜索新加）
                Section {
                    if let page {
                        if isNoMatch {
                            ListNoMatchRow(query: search.committed) { search.clear() }
                                .songListRow()
                        }
                        ForEach(Array(visibleSongs.enumerated()), id: \.element.id) { index, song in
                            chartRow(song, index: index)
                        }
                        // 迷你条是浮层：末尾让出高度（第五轮反馈 ⑨）
                        MiniPlayerSpacer()
                            .songListRow()
                    } else if loading {
                        SkeletonRows(count: 10)
                            .padding(.top, Tokens.Spacing.xs)
                            .songListRow()
                    } else if failed {
                        EmptyStateView(title: "榜单暂时取不到",
                                       systemImage: "chart.bar",
                                       description: "换个网络或稍后再试",
                                       actionTitle: "重试") {
                            Task { await load(force: true) }
                        }
                        .padding(.top, Tokens.Spacing.xl)
                        .songListRow()
                    }
                } header: {
                    if let page {
                        SongListHeader(songCount: page.songs.count,
                                       search: $search,
                                       showsPlayAll: false,
                                       shownCount: visibleSongs.count) {
                            header(page)
                        }
                        .songListRow()
                    }
                }
            }
            .songListSurface()
            .readableWidth()
            .scrollIndicators(.hidden)
            .locateToast(locator.toast)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    LocateNowPlayingButton {
                        // 传**这一页可见的行**（筛选后）：定位命中的就是会滚到的那一行；
                        // 传全量会让"这是第几行"和实际行号对不上（筛了搜索词时）。
                        locator.locate(current: player.currentSong,
                                       songs: visibleSongs,
                                       proxy: proxy)
                    }
                }
            }
        }
        .background(Tokens.Palette.paper.ignoresSafeArea())
        .onDisappear { search.clear() }
        .navigationTitle(chart.name)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            Haptics.prepare()
            await load(force: false)
        }
    }

    private func chartRow(_ song: Song, index: Int) -> some View {
        Button {
            RowTapFlash.shared.flash(song.id)
            play(visibleSongs, at: index)
        } label: {
            SongRow(song: song,
                    showsFavorite: true,
                    isFavorite: library.isFavorite(song),
                    onFavorite: {
                        Haptics.favorite()
                        withAnimation(Tokens.Motion.favorite) {
                            library.toggleFavorite(song)
                        }
                    },
                    leadingRank: index + 1)
                .padding(.horizontal, Tokens.Spacing.pageMargin)
        }
        .buttonStyle(.plain)
        .tapFlashRow(song.id)
        // 第 84 轮：`List` 行的 identity 就是 `ForEach` 的元素 id，不再多挂一层 `.id()`
        // （下载页第 42 轮的教训：每行每帧多算一次身份，真机上很贵）。
        .locatedFlash(active: locator.isHighlighted(song))
        .accessibilityLabel("第 \(index + 1) 名，\(song.name)，\(song.singer)")
        .accessibilityHint("点一下以整榜为队列播放")
        .songListRow()
    }

    // MARK: 头部

    private func header(_ page: KuwoChart.Page) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.xxs) {
            HStack(alignment: .center, spacing: Tokens.Spacing.s) {
                VStack(alignment: .leading, spacing: Tokens.Spacing.xxs) {
                    Text(page.name.isEmpty ? chart.name : page.name)
                        .font(FontRole.sectionTitle)
                        .lineLimit(1)
                    Text(meta(page))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)   // 副行可以省略，按钮文案不能（老板 2026-11-24）
                }
                Spacer(minLength: 0)
                PlayAllButtons(isEnabled: !(page.songs.isEmpty)) {
                    play(visibleSongs, at: 0)
                } onShuffle: {
                    // 抽一首直接起播，不弹播放页（停在榜单页看底部悬浮条）
                    player.replaceQueue(visibleSongs, shuffle: true)
                }
            }
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
        .padding(.bottom, Tokens.Spacing.s)
    }

    /// 副行写清楚**来源与更新时间**：这是酷我单平台的官方榜，不冒充四平台合并的结果。
    private func meta(_ page: KuwoChart.Page) -> String {
        var parts: [String] = ["\(page.count) 首"]
        if !page.publishedDate.isEmpty {
            parts.append("更新 \(page.publishedDate)")
        }
        parts.append("酷我官方榜")
        return parts.joined(separator: " · ")
    }

    // MARK: 播放

    /// 整榜为队列起播。这些歌已经带 rid，起播时不用再解析，所以点哪首都是立刻有声音；
    /// 取流仍由引擎按平台适配器走（酷我按歌名+歌手取流，失败再跨平台补位）。
    private func play(_ songs: [Song], at index: Int) {
        guard songs.indices.contains(index) else { return }
        // 第四十七轮：起播放回延后那一拍——它一执行就让整页重算，行里的按压高亮会被清掉，
        // 表现就是「一松手高亮就闪没了」。记最近仍然立刻做（它不改当前列表）。
        library.recordPlayed(songs[index])
        RowTap.afterHighlight {
            player.play(queue: songs, startAt: index)
            router.showPlayer = true
        }
    }

    // MARK: 取数

    private func load(force: Bool) async {
        if loading { return }
        if !force, page != nil, pageDay == KuwoChart.today { return }

        // ① 先铺缓存（不区分我们这边的日期）——用户进页面立刻有内容
        if !force, let cached = KuwoChart.cachedPageAnyDay(chart) {
            page = cached
            failed = false
            // ② 再按**服务端 pub 日期**核对：只有酷我换榜了才重取整页（rn=1 探测约 1.5 KB）
            if let latest = await KuwoChart.latestPublishedDate(chart),
               latest != cached.publishedDate {
                await reloadFull()
            } else {
                pageDay = KuwoChart.today
            }
            return
        }

        await reloadFull()
    }

    /// 真正拉整页（100 首）
    private func reloadFull() async {
        loading = true
        failed = false
        do {
            page = try await KuwoChart.fetchPage(chart)
            pageDay = KuwoChart.today
        } catch {
            // 已经有内容时不清空：刷新失败不把用户正在看的榜单抽走
            failed = page == nil
        }
        loading = false
    }
}
