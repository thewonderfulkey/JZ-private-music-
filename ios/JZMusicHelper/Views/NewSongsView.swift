import SwiftUI








struct NewSongsView: View {

    @Environment(PlayerEngine.self) private var player
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router
    @Environment(DiscoverFeed.self) private var feed

    private var releases: [KuwoPlaylist.Release] { feed.newReleases }


    @State private var locator = SongLocator()


    @State private var search = ListSearchState()


    private var visibleReleases: [KuwoPlaylist.Release] {
        SongListFilter.filterItems(releases, query: search.committed) { $0.song }
    }


    private var isNoMatch: Bool {
        SongListRules.noMatch(totalCount: releases.count,
                                 shownCount: visibleReleases.count,
                                 query: search.committed)
    }

    var body: some View {

        SongCollectionScaffold(search: $search,
                               locator: locator,
                               locateSongs: visibleReleases.map(\.song),
                               current: player.currentSong) {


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

                        MiniPlayerSpacer()
                            .songListRow()
                    }
                } header: {
                    if !releases.isEmpty {
                        SongHeaderStack {




                            VStack(alignment: .leading, spacing: Tokens.Spacing.xxs) {
                                Text("每日最新单曲推荐")
                                    .font(FontRole.sectionTitle)
                                    .lineLimit(1)
                                SongHeaderCaption(text: meta)
                            }
                            SongActionRow(isEnabled: !releases.isEmpty,
                                          onPlayAll: { play(visibleReleases.map(\.song), at: 0) },
                                          onShuffle: { player.replaceQueue(visibleReleases.map(\.song), shuffle: true) })
                            SongHeaderSearch(search: $search,
                                             shownCount: visibleReleases.count,
                                             totalCount: releases.count)
                        }
                        .songListRow()
                    }
                }
            }
        .navigationTitle("最新单曲")
        .navigationBarTitleDisplayMode(.inline)
        .task {

            await feed.loadNewSongsIfNeeded()
        }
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

        .locatedFlash(active: locator.isHighlighted(release.song))
        .accessibilityHint("点一下以这页新歌为队列播放")
        .songListRow()
    }



    private var meta: String {
        var parts = ["\(releases.count) 首"]
        if let latest = releases.first?.shortDate, !latest.isEmpty {
            parts.append("最新 \(latest)")
        }
        parts.append("酷我每日新歌")
        return parts.joined(separator: " · ")
    }



    private func play(_ songs: [Song], at index: Int) {
        guard songs.indices.contains(index) else { return }


        library.recordPlayed(songs[index])
        RowTap.afterHighlight {
            guard SongListPlay.play(songs, tapped: songs[index], on: player) else { return }
            router.showPlayer = true
        }
    }
}
