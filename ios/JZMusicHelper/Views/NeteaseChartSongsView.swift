import SwiftUI

// MARK: - 网易热歌榜整页（2026-11-27，发现页 2.0 Task 7）
//
// 与 `ChartSongsView`（酷我榜）同一个骨架：这里的每首歌都带着**网易 song id**，
// 点开不需要再四平台搜索，整榜可以直接进队列。
//
// 数据来自 `NeteaseDiscover.playlistDetail`（v3 端点，带真实时长）。
// 为什么不在同一个页面里做"来源切换"：两条榜的数据形状、页数、刷新节奏都不一样，
// 合成一页要写一层适配；两页各自简单、互不影响，入口就写在各自模块标题右边。
struct NeteaseChartSongsView: View {

    @Environment(PlayerEngine.self) private var player
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router

    @State private var page: NeteaseTrackPage?
    @State private var loading = false
    @State private var failed = false

    private var songs: [Song] { page?.songs ?? [] }

    /// 播放范围口径（老板 2026-11-27 确认）：**播放全部 / 随机 / 点行起播 都用这一份**——
    /// 有搜索词时 = 筛选结果；没有搜索词时它 == 整页，所以行为与加搜索之前一致。**不要改回整页。**
    /// 2026-11-27（老板）：本页搜索——只筛这一页，队列仍是整榜
    /// 2026-11-27（老板纠正）：搜索改成**提交式**——输入只改文字，回车/键盘「搜索」才过滤
    /// 「定位到正在播放」（2026-12-10 老板：定位是全局功能，有榜单就该有）
    @State private var locator = SongLocator()
    @State private var search = ListSearchState()
    private var visibleSongs: [Song] {
        SongListFilter.filter(songs, query: search.committed)
    }

    /// 是否处于"搜了但没命中"（抽成小属性：避免超长表达式让编译器推断超时）
    private var isNoMatch: Bool {
        SongListRules.noMatch(totalCount: page?.songs.count ?? 0,
                                 shownCount: visibleSongs.count,
                                 query: search.committed)
    }

    var body: some View {
        // 统一列表骨架（2026-12-10）：容器 / 吸顶 / 纸底 / 「定位」/ 离开清搜索 都在里面
        SongCollectionScaffold(search: $search,
                               locator: locator,
                               locateSongs: visibleSongs,
                               current: player.currentSong) {
                // 2026-11-27（老板）：头部三件套吸顶（播放全部/随机原有 + 本页搜索新加）
                Section {
                if let page, !page.songs.isEmpty {
                    if isNoMatch {
                        ListNoMatchRow(query: search.committed) { search.clear() }
                            .songListRow()
                    }
                    ForEach(Array(visibleSongs.enumerated()), id: \.element.id) { index, song in
                        Button {
                            // 队列 = 当前可见（筛选后）列表；空查询时就是整榜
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
                        .locatedFlash(active: locator.isHighlighted(song))
                        .accessibilityLabel("第 \(index + 1) 名，\(song.name)，\(song.singer)")
                        .songListRow()
                    }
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
                    if let page, !page.songs.isEmpty {
                        SongHeaderStack {
                            // 老板 2026-12-10（15:46 截图）：这一页和「酷我热歌榜」做成
                            // **同一张脸**，排版照收藏页（96pt 标 + 标题/副行 + 按钮下一行），
                            // 只换平台标与文案里的平台名。
                            HStack(alignment: .center, spacing: Tokens.Spacing.m) {
                                ChartPlatformMark(brand: .netease)
                                VStack(alignment: .leading, spacing: Tokens.Spacing.xxs) {
                                    // 同酷我页：平台名交给导航栏和左边的标，卡片里只写「热歌榜」
                                    Text(cardTitle)
                                        .font(FontRole.sectionTitle)
                                        .lineLimit(1)
                                    SongHeaderCaption(text: "共 \(page.songs.count) 首 · 网易官方榜 · 每日更新")
                                }
                                Spacer(minLength: 0)
                            }
                            SongActionRow(isEnabled: !page.songs.isEmpty,
                                          onPlayAll: { play(visibleSongs, at: 0) },
                                          onShuffle: { player.replaceQueue(visibleSongs, shuffle: true) })
                            SongHeaderSearch(search: $search,
                                             shownCount: visibleSongs.count,
                                             totalCount: page.songs.count)
                        }
                        .songListRow()
                    }
                }
        }
        // 老板 2026-12-10：导航标题固定写全名。以前取接口的榜名（"热歌榜"），
        // 进页面先显示「网易热歌榜」、加载完变成「热歌榜」，会跳一下。
        .navigationTitle("网易热歌榜")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load(force: false) }
    }

    // MARK: 头部

    /// 卡片里的榜名：去掉平台前缀（平台由左边的标说明），避免和导航栏标题一字不差地重复
    private var cardTitle: String {
        let n = (page?.name ?? "").replacingOccurrences(of: "网易", with: "")
        return n.isEmpty ? "热歌榜" : n
    }

    // MARK: 播放

    private func play(_ songs: [Song], at index: Int) {
        guard songs.indices.contains(index) else { return }
        library.recordPlayed(songs[index])
        RowTap.afterHighlight {
            player.play(queue: songs, startAt: index)
            router.showPlayer = true
        }
    }

    private func load(force: Bool) async {
        if loading { return }
        if !force, page != nil { return }
        loading = true
        failed = false
        if let result = await NeteaseDiscover.playlistDetail(id: DiscoverSourceIDs.neteaseHotChartID),
           !result.songs.isEmpty {
            page = result
        } else {
            // 已经有内容时不清空：刷新失败不把用户正在看的榜单抽走
            failed = page == nil
        }
        loading = false
    }
}
