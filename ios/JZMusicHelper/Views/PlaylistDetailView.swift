import SwiftUI

// MARK: - 歌单详情（广场点进来的落地页）
//
// 与旧「编辑精选歌单页」最大的差别：这里的每首歌**自带 rid + 封面**，进页面就是歌，
// 不需要逐首四平台搜索（旧页那套"占位行 → 正式行"的替换过程在这里不存在）。
//
// 加载：`KuwoPlaylist.fetchDetail` 一次拿元信息 + 第一页 100 首；失败保留头图与"重试"。
struct PlaylistDetailView: View {

    let summary: KuwoPlaylist.Summary

    @Environment(PlayerEngine.self) private var player
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router

    @State private var detail: KuwoPlaylist.Detail?
    @State private var loading = false
    @State private var failed = false
    /// 这份详情是什么时候拿到的（缓存命中就写缓存里的时间）
    @State private var updatedAt: Date?
    /// 第四十四轮：「定位到正在播放」的状态
    @State private var locator = SongLocator()
    /// 2026-11-27（老板）：本页搜索——只筛"这一页的歌"，不打网络
    /// 2026-11-27（老板纠正）：搜索改成**提交式**——输入只改文字，回车/键盘「搜索」才过滤
    @State private var search = ListSearchState()

    private var songs: [Song] {
        detail?.releases.map(\.song) ?? []
    }

    /// 播放范围口径（老板 2026-11-27 确认）：**播放全部 / 随机 / 点行起播 都用这一份**——
    /// 有搜索词时 = 筛选结果；没有搜索词时它 == 整页，所以行为与加搜索之前一致。**不要改回整页。**
    /// 搜索过滤后的行（空查询 = 全部；队列仍是整张歌单，搜索只改显示）
    private var visibleReleases: [KuwoPlaylist.Release] {
        SongListFilter.filterItems(detail?.releases ?? [], query: search.committed) { $0.song }
    }

    /// 是否处于"搜了但没命中"（抽成小属性：避免超长表达式让编译器推断超时）
    private var isNoMatch: Bool {
        SongListRules.noMatch(totalCount: detail?.releases.count ?? 0,
                                 shownCount: visibleReleases.count,
                                 query: search.committed)
    }

    var body: some View {
        ScrollViewReader { proxy in
            // 第 84 轮（2026-12-09）：`LazyVStack` → `List`。这张歌单 733 首，
            // 老容器上点一次「定位」要把中间几百行全造出来（真机冻 11.6 秒），
            // `List` 是系统表格，跳多远都 O(1)。详见 `NowPlayingLocate.swift` 文件头。
            List {
                // 2026-11-27（老板）：头部三件套——播放全部/随机（原有）+ 搜索（新加），整块吸顶
                Section {
                    if let detail {
                        if isNoMatch {
                            ListNoMatchRow(query: search.committed) { search.clear() }
                                .songListRow()
                        }
                        ForEach(Array(visibleReleases.enumerated()), id: \.element.id) { index, release in
                            playlistRow(release, index: index)
                        }
                    } else if loading {
                        SkeletonRows(count: 8)
                            .padding(.top, Tokens.Spacing.s)
                            .songListRow()
                    } else if failed {
                        EmptyStateView(title: "歌单暂时打不开",
                                       systemImage: "music.note.list",
                                       description: "换个网络或稍后再试",
                                       actionTitle: "重试") {
                            Task { await load() }
                        }
                        .padding(.top, Tokens.Spacing.xl)
                        .songListRow()
                    }
                    MiniPlayerSpacer()
                        .songListRow()
                } header: {
                    SongListHeader(songCount: detail?.releases.count ?? 0,
                                   search: $search,
                                   showsPlayAll: false,
                                   shownCount: visibleReleases.count) {
                        header
                    }
                    .songListRow()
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
        .navigationTitle("歌单")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        // 老板 2026-11-20（第二批）：**回前台不自动刷新**，只有下拉才手动更新
        .refreshable { await load(force: true) }
    }

    // MARK: 头部

    private var header: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s) {
            HStack(alignment: .top, spacing: Tokens.Spacing.m) {
                RemoteArtwork(url: summary.cover, size: 112)
                VStack(alignment: .leading, spacing: Tokens.Spacing.xxs) {
                    Text(detail?.summary.name.isEmpty == false ? detail!.summary.name : summary.name)
                        .font(FontRole.sectionTitle)
                        .lineLimit(2)
                    if !creator.isEmpty {
                        Text(creator)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Text(meta)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                Spacer(minLength: 0)
            }

            PlayAllButtons(isEnabled: !(songs.isEmpty)) {
                play(visibleReleases.map(\.song), at: 0)
            } onShuffle: {
                // 抽一首直接起播，不弹播放页（停在歌单页看底部悬浮条）
                player.replaceQueue(visibleReleases.map(\.song), shuffle: true)
            }
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
        .padding(.bottom, Tokens.Spacing.s)
    }

    private var creator: String {
        detail?.summary.creator.isEmpty == false ? detail!.summary.creator : summary.creator
    }

    /// 副行：首数 + 播放量（接口给的两个数都写实话）+ 上次更新时间（缓存命中时就是缓存时间）
    private var meta: String {
        var parts = ["\(detail?.summary.songCount ?? summary.songCount) 首"]
        let plays = detail?.summary.playCount ?? summary.playCount
        if plays > 0 { parts.append("\(CountFormat.short(plays))播放") }
        if !updatedText.isEmpty { parts.append(updatedText) }
        return parts.joined(separator: " · ")
    }

    private var updatedText: String {
        guard let updatedAt else { return "" }
        let minutes = Int(Date().timeIntervalSince(updatedAt) / 60)
        if minutes < 1 { return "刚刚更新" }
        if minutes < 60 { return "\(minutes) 分钟前更新" }
        let hours = minutes / 60
        if hours < 24 { return "\(hours) 小时前更新" }
        return "\(hours / 24) 天前更新"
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

    private func playlistRow(_ release: KuwoPlaylist.Release, index: Int) -> some View {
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
        // 第 84 轮：行 identity 就是 `ForEach` 的 id，不再多挂 `.id()`（下载页第 42 轮）
        .locatedFlash(active: locator.isHighlighted(release.song))
        .accessibilityHint("点一下以整张歌单为队列播放")
        .songListRow()
    }

    // MARK: 取数

    /// 读详情：内存 → 磁盘（24h）→ 网络。
    ///
    /// 老板 2026-11-20（第二批）：命中缓存时**一个请求都不发**；回前台不自动刷新；
    /// 只有下拉刷新（`force: true`）才重新拉一次。"上次更新时间"写在页头副行里。
    private func load(force: Bool = false) async {
        guard !loading else { return }
        if !force, let hit = KuwoPlaylist.cachedDetail(pid: summary.id) {
            detail = hit
            updatedAt = KuwoPlaylist.detailSavedAt(pid: summary.id)
            return
        }
        // 页面上已经有内容、缓存也没到期：不重取（Tab 保活反复进出时不该再打一次接口）
        guard force || detail == nil else { return }
        loading = detail == nil
        failed = false
        do {
            let fresh = try await KuwoPlaylist.fetchDetail(pid: summary.id)
            detail = fresh
            KuwoPlaylist.saveDetail(fresh, pid: summary.id)
            updatedAt = Date()
        } catch {
            failed = detail == nil
        }
        loading = false
    }
}
