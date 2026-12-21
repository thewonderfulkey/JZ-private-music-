import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 按 section 载荷分派到对应模块视图；模块顺序与是否出现只由 `model.sections` 决定，这里不定义顺序。
@MainActor
struct DiscoverHomeModuleView: View {
    let content: DiscoverSectionContent
    let player: PlayerModel
    let favorites: FavoriteModel
    let recent: any RecentPlayRecording
    let repository: DiscoverRepository
    /// M8-6 IMP：我的歌单模块/整页/详情共用的唯一视图模型（App 组合根注入）。
    let playlistImport: PlaylistImportModel
    let onRecentCleared: () -> Void

    var body: some View {
        module
    }

    @ViewBuilder
    private var module: some View {
        switch content {
        case .banner(let items):
            DiscoverHomeBannerSection(items: items, repository: repository,
                                      player: player, favorites: favorites)
        case .artists(let page):
            DiscoverHomeArtistsSection(page: page, repository: repository,
                                       player: player, favorites: favorites)
        case .recentPlays(let tracks):
            DiscoverHomeRecentSection(tracks: tracks, player: player, favorites: favorites, recent: recent,
                                      onCleared: onRecentCleared)
        case .myPlaylists(let summaries):
            // M8-6 IMP：仅非空出现（显隐由策略表决定）；点卡进详情、查看全部进我的歌单整页。
            DiscoverHomeMyPlaylistsSection(summaries: summaries,
                                           playlistImport: playlistImport,
                                           player: player,
                                           favorites: favorites)
        case .newReleases(let releases):
            DiscoverHomeNewReleasesSection(releases: releases, repository: repository,
                                           player: player, favorites: favorites)
        case .kuwoHot(let page):
            DiscoverHomeChartSection(
                title: DiscoverCopy.kuwoHotTitle,
                meta: DiscoverCopy.kuwoHotSource,
                viewAllIdentifier: "discover.viewAll.kuwoHot",
                rowIdentifier: "discover.kuwoHot.row",
                pagerIdentifier: "discover.kuwoHot.pager",
                songs: page.songs,
                limit: DiscoverLimits.kuwoHotModule,
                player: player
            ) {
                ChartSongsScreen(repository: repository, player: player, favorites: favorites)
            }
        case .neteaseHot(let page):
            DiscoverHomeChartSection(
                title: DiscoverCopy.neteaseHotTitle,
                meta: DiscoverCopy.neteaseHotSource,
                viewAllIdentifier: "discover.viewAll.neteaseHot",
                rowIdentifier: "discover.neteaseHot.row",
                pagerIdentifier: "discover.neteaseHot.pager",
                songs: page.songs,
                limit: DiscoverLimits.neteaseHotModule,
                player: player
            ) {
                ChartSongsScreen(repository: repository, source: .netease,
                                 player: player, favorites: favorites)
            }
        case .bilibiliChart(let page):
            DiscoverHomeBilibiliSection(page: page, repository: repository,
                                        player: player, favorites: favorites)
        case .playlistSquare(let page):
            DiscoverHomePlaylistSquareSection(page: page, repository: repository,
                                              player: player, favorites: favorites)
        }
    }
}

// MARK: - 歌手大全（FR-HOME-011）

/// 横滑圆头像：展示前 `DiscoverLimits.artistModule` 位；点卡进歌手页，查看全部进歌手大全。
@MainActor
struct DiscoverHomeArtistsSection: View {
    let page: ArtistPage
    let repository: DiscoverRepository
    let player: PlayerModel
    let favorites: FavoriteModel

    private var shown: [ArtistSummary] {
        Array(page.items.prefix(DiscoverLimits.artistModule))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            DiscoverHomeHeader(title: DiscoverCopy.artistsTitle,
                               meta: DiscoverCopy.artistCount(page.total),
                               viewAllIdentifier: "discover.viewAll.artists") {
                ArtistDirectoryScreen(repository: repository, player: player, favorites: favorites)
            }
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: Spacing.m) {
                    ForEach(shown) { artist in
                        NavigationLink {
                            ArtistDetailScreen(artist: artist, repository: repository,
                                               player: player, favorites: favorites)
                        } label: {
                            DiscoverHomeArtistCard(artist: artist)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("discover.artist.card")
                        .accessibilityLabel("\(artist.name)，\(DiscoverCopy.shortCount(artist.fans))粉丝")
                    }
                }
                .padding(.horizontal, Spacing.l)
            }
            .scrollIndicators(.never)
        }
    }
}

// MARK: - 最近播放（FR-HOME-013）

/// 横滑卡展示前 `DiscoverLimits.recentModuleCards` 首；点卡用整份最近内容起播（不是只播 8 张）。
@MainActor
struct DiscoverHomeRecentSection: View {
    let tracks: [DisplayedTrack]
    let player: PlayerModel
    let favorites: FavoriteModel
    let recent: any RecentPlayRecording
    let onCleared: () -> Void

    private var shown: [DisplayedTrack] {
        Array(tracks.prefix(DiscoverLimits.recentModuleCards))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            DiscoverHomeHeader(title: DiscoverCopy.recentTitle,
                               meta: DiscoverCopy.recentCount(tracks.count),
                               viewAllIdentifier: "recent.entry") {
                RecentPlaysScreen(store: recent, favorites: favorites, onCleared: onCleared) { visible, tapped in
                    Task { await player.play(from: visible, tapped: tapped, origin: .recent) }
                }
            }
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: Spacing.m) {
                    ForEach(shown) { track in
                        Button {
                            Task { await player.play(from: tracks, tapped: track.id, origin: .recent) }
                        } label: {
                            DiscoverHomeRecentCard(track: track)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("discover.recent.card")
                        .accessibilityLabel("\(track.title)，\(track.artistLine)")
                    }
                }
                .padding(.horizontal, Spacing.l)
            }
            .scrollIndicators(.never)
        }
    }
}

// MARK: - 最新单曲（FR-HOME-008）

/// 横滑宽卡展示前 `DiscoverLimits.latestModule` 首；点卡队列 = 这一排（12 首，`origin: .discover`）。
@MainActor
struct DiscoverHomeNewReleasesSection: View {
    let releases: [DiscoverRelease]
    let repository: DiscoverRepository
    let player: PlayerModel
    let favorites: FavoriteModel

    private var shown: [DiscoverRelease] {
        Array(releases.prefix(DiscoverLimits.latestModule))
    }

    private var shownTracks: [DisplayedTrack] {
        shown.map(\.track)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            // 旧版：标题前 3 个 22pt 叠放圆头像 + 标题 + 同行「每日更新」+ 查看全部。
            DiscoverHomeAvatarHeader(title: DiscoverCopy.newReleasesTitle,
                                     meta: "每日更新",
                                     coverTracks: shownTracks,
                                     viewAllIdentifier: "discover.viewAll.newReleases") {
                NewSongsScreen(repository: repository, player: player, favorites: favorites)
            }
            ScrollView(.horizontal) {
                // M8-6 T6 交接：`testLatestSongsShowDateDescendingOrder` 断言 12 张 `discover.new.card`
                // 全部在树里；`LazyHStack` 会只实例化可见卡 → 保持 `HStack`（T1 约定）。
                HStack(alignment: .top, spacing: Spacing.s) {
                    ForEach(shown) { release in
                        Button {
                            Task {
                                await player.play(from: shownTracks,
                                                  tapped: release.track.id,
                                                  origin: .discover)
                            }
                        } label: {
                            DiscoverHomeNewReleaseCard(release: release)
                        }
                        .buttonStyle(.jzPressSubtle)
                        .accessibilityIdentifier("discover.new.card")
                        .accessibilityLabel(
                            "\(DiscoverCopy.newBadge)，\(release.track.title)，\(release.track.artistLine)"
                        )
                    }
                }
                .padding(.horizontal, Spacing.l)
                .padding(.vertical, 2)
            }
            .scrollIndicators(.never)
        }
    }
}

// MARK: - 榜单模块（酷我热歌 / 网易热歌共用一套组件，FR-HOME-006）

/// 榜单模块共用组件：标题 + 真实来源 meta + 「查看全部」目标 + 3 行/页分页（旧版节奏）+ 圆点；
/// 官方 rank 仍按整列原序（rank=index+1），点行仍是整列队列（`origin: .chart`，不是当前页 3 首）。
/// 酷我/网易只换 title/meta/identifier/destination，不复制两套。
@MainActor
struct DiscoverHomeChartSection<Destination: View>: View {
    let title: String
    let meta: String
    let viewAllIdentifier: String
    let rowIdentifier: String
    let pagerIdentifier: String
    let songs: [DisplayedTrack]
    let limit: Int
    let player: PlayerModel
    private let destination: () -> Destination

    init(title: String,
         meta: String,
         viewAllIdentifier: String,
         rowIdentifier: String,
         pagerIdentifier: String,
         songs: [DisplayedTrack],
         limit: Int,
         player: PlayerModel,
         @ViewBuilder destination: @escaping () -> Destination) {
        self.title = title
        self.meta = meta
        self.viewAllIdentifier = viewAllIdentifier
        self.rowIdentifier = rowIdentifier
        self.pagerIdentifier = pagerIdentifier
        self.songs = songs
        self.limit = limit
        self.player = player
        self.destination = destination
    }

    private var shown: [DisplayedTrack] {
        Array(songs.prefix(limit))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            DiscoverHomeHeader(title: title, meta: meta,
                               viewAllIdentifier: viewAllIdentifier) {
                destination()
            }
            DiscoverPagedRows(count: shown.count,
                              rowHeight: DiscoverHomeMetrics.chartRowHeight,
                              pagerIdentifier: pagerIdentifier) { index in
                row(index)
            }
        }
    }

    /// 单行：队列 = 整列 `shown`（21 首），当前项 = 点中的那一首；rank 仍按整列下标（官方原名次）。
    private func row(_ index: Int) -> some View {
        let track = shown[index]
        return Button {
            Task { await player.play(from: shown, tapped: track.id, origin: .chart) }
        } label: {
            DiscoverHomeChartRow(rank: index + 1, track: track)
        }
        // 旧版模块行是整行 `.press`（0.95/0.78）；新版本无反馈（M8-6 T1 恢复）。
        .buttonStyle(.jzPress)
        .accessibilityIdentifier(rowIdentifier)
        .accessibilityLabel(DiscoverCopy.chartRowLabel(rank: index + 1,
                                                       title: track.title,
                                                       artist: track.artistLine))
        .padding(.horizontal, Spacing.l)
        .overlay(alignment: .bottom) {
            if index < shown.count - 1 {
                Divider()
                    .overlay(Palette.secondaryText.opacity(0.18))
                    .padding(.horizontal, Spacing.l)
                    .allowsHitTesting(false)
            }
        }
    }
}

// MARK: - 歌单广场（FR-HOME-010）

/// 横滑封面卡展示前 `DiscoverLimits.squareModuleCards` 张；点卡进歌单详情，查看全部进广场整页。
@MainActor
struct DiscoverHomePlaylistSquareSection: View {
    let page: PlaylistSquarePage
    let repository: DiscoverRepository
    let player: PlayerModel
    let favorites: FavoriteModel

    private var shown: [PlaylistSummary] {
        Array(page.items.prefix(DiscoverLimits.squareModuleCards))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            DiscoverHomeHeader(title: DiscoverCopy.playlistSquareTitle,
                               meta: DiscoverCopy.squareCount(page.total),
                               viewAllIdentifier: "discover.viewAll.playlistSquare") {
                PlaylistSquareScreen(repository: repository, player: player, favorites: favorites)
            }
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: Spacing.m) {
                    ForEach(shown) { summary in
                        NavigationLink {
                            PlaylistDetailScreen(summary: summary, repository: repository,
                                                 player: player, favorites: favorites)
                        } label: {
                            DiscoverHomeSquareCard(summary: summary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("discover.square.card")
                        .accessibilityLabel(
                            "\(summary.name)，\(summary.songCount) 首，\(DiscoverCopy.shortCount(summary.playCount))播放"
                        )
                    }
                }
                .padding(.horizontal, Spacing.l)
            }
            .scrollIndicators(.never)
        }
    }
}
