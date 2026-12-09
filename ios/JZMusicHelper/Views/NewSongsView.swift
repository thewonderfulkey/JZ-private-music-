import SwiftUI

// MARK: - 最新单曲整页（发现页「最新单曲 → 查看全部」的落地页）
//
// 与 `ChartSongsView` 同一套骨架（页头 + 播放全部 + 统一 `SongRow`），差别的只有数据来源：
// 这里是酷我官方歌单「每日最新单曲推荐」（`KuwoPlaylist`，1082685104），一页 100 首、按发行日倒序。
//
// 这些歌都带 rid + 封面，点开不用再四平台搜索，所以整页直接进队列；
// 取流仍由播放引擎按平台适配器走（酷我），失败再跨平台补位。
struct NewSongsView: View {

    @Environment(PlayerEngine.self) private var player
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router
    @Environment(DiscoverFeed.self) private var feed

    private var releases: [KuwoPlaylist.Release] { feed.newReleases }

    /// 第四十四轮：「定位到正在播放」的状态
    @State private var locator = SongLocator()
    /// 2026-11-27（老板）：本页搜索——只筛这一页，队列仍是整页
    /// 2026-11-27（老板纠正）：搜索改成**提交式**——输入只改文字，回车/键盘「搜索」才过滤
    @State private var search = ListSearchState()
    /// 播放范围口径（老板 2026-11-27 确认）：**播放全部 / 随机 / 点行起播 都用这一份**——
    /// 有搜索词时 = 筛选结果；没有搜索词时它 == 整页，所以行为与加搜索之前一致。**不要改回整页。**
    private var visibleReleases: [KuwoPlaylist.Release] {
        SongListFilter.filterItems(releases, query: search.committed) { $0.song }
    }

    /// 是否处于"搜了但没命中"（抽成小属性：避免超长表达式让编译器推断超时）
    private var isNoMatch: Bool {
        SongListRules.noMatch(totalCount: releases.count,
                                 shownCount: visibleReleases.count,
                                 query: search.committed)
    }

    var body: some View {
        ScrollViewReader { proxy in
            // 第 84 轮（2026-12-09）：`LazyVStack` → `List`，与下载页/歌单页同一套容器（见 `NowPlayingLocate.swift` 文件头）。
            List {
                // 2026-11-27（老板）：头部三件套吸顶（播放全部/随机原有 + 本页搜索新加）
                Section {
                    if releases.isEmpty {
                        if feed.newState == .loading || feed.newState == .idle {
                            SkeletonRows(count: 10)
                                .padding(.top, Tokens.Spacing.xs)
                                .songListRow()
                        } else {
                            EmptyStateView(title: "最新单曲暂时取不到",
                                           systemImage: "music.note.list",
                                           description: "换个网络或稍后再试",
                                           actionTitle: "重试") {
                                Task { await feed.refreshNewSongs() }
                            }
                            .padding(.top, Tokens.Spacing.xl)
                            .songListRow()
                        }
                    } else {
                        if isNoMatch {
                            ListNoMatchRow(query: search.committed) { search.clear() }
                                .songListRow()
                        }
                        ForEach(Array(visibleReleases.enumerated()), id: \.element.id) { index, release in
                            newSongRow(release, index: index)
                        }
                        // 迷你条是浮层：末尾让出高度
                        MiniPlayerSpacer()
                            .songListRow()
                    }
                } header: {
                    if !releases.isEmpty {
                        SongListHeader(songCount: releases.count,
                                       search: $search,
                                       showsPlayAll: false,
                                       shownCount: visibleReleases.count) {
                            header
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
                        // 传**可见的行**（筛选后）：命中行号 = 实际会滚到的行号
                        locator.locate(current: player.currentSong,
                                       songs: visibleReleases.map(\.song),
                                       proxy: proxy)
                    }
                }
            }
        }
        .background(Tokens.Palette.paper.ignoresSafeArea())
        .onDisappear { search.clear() }
        .navigationTitle("最新单曲")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            // 模块已经拉过就当天的数据；这里再核一次只是防"挂着跨过 0 点再点进来"
            await feed.loadNewSongsIfNeeded()
        }
    }

    // MARK: 头部

    private var header: some View {
        HStack(alignment: .center, spacing: Tokens.Spacing.s) {
            VStack(alignment: .leading, spacing: Tokens.Spacing.xxs) {
                Text("每日最新单曲推荐")
                    .font(FontRole.sectionTitle)
                    .lineLimit(1)
                Text(meta)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)   // 副行可以省略，按钮文案不能（老板 2026-11-24）
            }
            Spacer(minLength: 0)
            PlayAllButtons(isEnabled: !(releases.isEmpty)) {
                play(visibleReleases.map(\.song), at: 0)
            } onShuffle: {
                // 抽一首直接起播，不弹播放页（停在每日新歌页看底部悬浮条）
                player.replaceQueue(visibleReleases.map(\.song), shuffle: true)
            }
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
        .padding(.bottom, Tokens.Spacing.s)
    }

    private func newSongRow(_ release: KuwoPlaylist.Release, index: Int) -> some View {
        Button {
            RowTapFlash.shared.flash(release.song.id)
            play(visibleReleases.map(\.song), at: index)
        } label: {
            SongRow(song: release.song,
                    showsFavorite: true,
                    isFavorite: library.isFavorite(release.song),
                    onFavorite: {
                        Haptics.favorite()
                        withAnimation(Tokens.Motion.favorite) {
                            library.toggleFavorite(release.song)
                        }
                    })
                .padding(.horizontal, Tokens.Spacing.pageMargin)
        }
        .buttonStyle(.plain)
        .tapFlashRow(release.song.id)
        // 第 84 轮：行 identity 用 `ForEach` 的 id，不再多挂 `.id()`
        .locatedFlash(active: locator.isHighlighted(release.song))
        .accessibilityHint("点一下以这页新歌为队列播放")
        .songListRow()
    }

    /// 副行写清楚来源：这是酷我单平台的官方歌单，不冒充"四平台合并"；
    /// 日期取这一页里最新的一条（歌单每天加歌，但页内也夹着旧歌，报"最新"比报"更新于今天"准确）。
    private var meta: String {
        var parts = ["\(releases.count) 首"]
        if let latest = releases.first?.shortDate, !latest.isEmpty {
            parts.append("最新 \(latest)")
        }
        parts.append("酷我每日新歌")
        return parts.joined(separator: " · ")
    }

    // MARK: 播放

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
}
