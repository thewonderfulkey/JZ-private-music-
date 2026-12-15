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
    let onRecentCleared: () -> Void

    var body: some View {
        module
    }

    @ViewBuilder
    private var module: some View {
        switch content {
        case .artists(let page):
            DiscoverHomeArtistsSection(page: page, repository: repository,
                                       player: player, favorites: favorites)
        case .recentPlays(let tracks):
            DiscoverHomeRecentSection(tracks: tracks, player: player, recent: recent,
                                      onCleared: onRecentCleared)
        case .newReleases(let releases):
            DiscoverHomeNewReleasesSection(releases: releases, repository: repository,
                                           player: player, favorites: favorites)
        case .kuwoHot(let page):
            DiscoverHomeKuwoHotSection(page: page, repository: repository,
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
                RecentPlaysScreen(store: recent, onCleared: onCleared) { visible, tapped in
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
        VStack(alignment: .leading, spacing: Spacing.s) {
            DiscoverHomeHeader(title: DiscoverCopy.newReleasesTitle,
                               meta: DiscoverCopy.newReleasesSource,
                               viewAllIdentifier: "discover.viewAll.newReleases") {
                NewSongsScreen(repository: repository, player: player, favorites: favorites)
            }
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: Spacing.m) {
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
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("discover.new.card")
                        .accessibilityLabel(
                            "\(DiscoverCopy.newBadge)，\(release.track.title)，\(release.track.artistLine)"
                        )
                    }
                }
                .padding(.horizontal, Spacing.l)
            }
            .scrollIndicators(.never)
        }
    }
}

// MARK: - 酷我热歌榜（FR-HOME-006）

/// 21 行 = 接口原序前 `DiscoverLimits.kuwoHotModule` 首，官方 rank 原样；点行队列 = 这 21 首。
@MainActor
struct DiscoverHomeKuwoHotSection: View {
    let page: KuwoChartPage
    let repository: DiscoverRepository
    let player: PlayerModel
    let favorites: FavoriteModel

    private var shown: [DisplayedTrack] {
        Array(page.songs.prefix(DiscoverLimits.kuwoHotModule))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            DiscoverHomeHeader(title: DiscoverCopy.kuwoHotTitle,
                               meta: DiscoverCopy.kuwoHotSource,
                               viewAllIdentifier: "discover.viewAll.kuwoHot") {
                ChartSongsScreen(repository: repository, player: player, favorites: favorites)
            }
            VStack(spacing: 0) {
                ForEach(Array(shown.enumerated()), id: \.offset) { index, track in
                    Button {
                        Task { await player.play(from: shown, tapped: track.id, origin: .chart) }
                    } label: {
                        DiscoverHomeChartRow(rank: index + 1, track: track)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("discover.kuwoHot.row")
                    .accessibilityLabel(DiscoverCopy.chartRowLabel(rank: index + 1,
                                                                   title: track.title,
                                                                   artist: track.artistLine))
                    .padding(.horizontal, Spacing.l)
                    if index < shown.count - 1 {
                        Divider()
                            .overlay(Palette.secondaryText.opacity(0.18))
                            .padding(.horizontal, Spacing.l)
                    }
                }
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
