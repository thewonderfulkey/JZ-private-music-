import SwiftUI









struct NeteasePlaylistView: View {

    @Environment(PlayerEngine.self) private var player
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router

    let playlistID: String

    var fallbackTitle: String = ""

    @State private var page: NeteaseTrackPage?
    @State private var loading = false
    @State private var failed = false



    @State private var locator = SongLocator()
    @State private var search = ListSearchState()




    private var visibleSongs: [Song] {
        SongListFilter.filter(page?.songs ?? [], query: search.committed)
    }


    private var isNoMatch: Bool {
        SongListRules.noMatch(totalCount: page?.songs.count ?? 0,
                                 shownCount: visibleSongs.count,
                                 query: search.committed)
    }

    var body: some View {

        SongCollectionScaffold(search: $search,
                               locator: locator,
                               locateSongs: visibleSongs,
                               current: player.currentSong) {
            Section {
                sectionContent
            } header: {
                stickyHeader
                    .songListRow()
            }
        }
        .navigationTitle(navTitle)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load(force: false) }
    }



    @ViewBuilder
    private var sectionContent: some View {
        if let page, !page.songs.isEmpty {
            if isNoMatch {
                ListNoMatchRow(query: search.committed) { search.clear() }
                    .songListRow()
            }
            ForEach(Array(visibleSongs.enumerated()), id: \.element.id) { index, song in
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
                .accessibilityLabel("第 \(index + 1) 首，\(song.name)，\(song.singer)")
                    .locatedFlash(active: locator.isHighlighted(song))
                    .songListRow()
            }
            MiniPlayerSpacer()
                .songListRow()
        } else if loading {
            SkeletonRows(count: 10)
                .songListRow()
                .padding(.top, Tokens.Spacing.xs)
        } else if failed {
            EmptyStateView(title: "这个歌单暂时取不到",
                           systemImage: "music.note.list",
                           description: "换个网络或稍后再试",
                           actionTitle: "重试") {
                Task { await load(force: true) }
            }
            .padding(.top, Tokens.Spacing.xl)
        }
    }

    @ViewBuilder
    private var stickyHeader: some View {
        if let page, !page.songs.isEmpty {
            SongHeaderStack {



                VStack(alignment: .leading, spacing: Tokens.Spacing.xxs) {
                    Text(page.name.isEmpty ? navTitle : page.name)
                        .font(FontRole.sectionTitle)
                        .lineLimit(2)
                    SongHeaderCaption(text: "\(page.songs.count) 首 · 网易歌单")
                }
                SongActionRow(isEnabled: !page.songs.isEmpty,
                              onPlayAll: { play(visibleSongs, at: 0) },
                              onShuffle: { player.replaceQueue(visibleSongs, shuffle: true) })
                SongHeaderSearch(search: $search,
                                 shownCount: visibleSongs.count,
                                 totalCount: page.songs.count)
            }
        }
    }

    private var navTitle: String {
        if let name = page?.name, !name.isEmpty { return name }
        return fallbackTitle.isEmpty ? "歌单" : fallbackTitle
    }



    private func play(_ songs: [Song], at index: Int) {
        guard songs.indices.contains(index) else { return }

        library.recordPlayed(songs[index])
        RowTap.afterHighlight {
            guard SongListPlay.play(songs, tapped: songs[index], on: player) else { return }
            router.showPlayer = true
        }
    }



    private func load(force: Bool) async {
        if loading { return }
        if !force, page != nil { return }
        loading = true
        failed = false
        let result = await NeteaseDiscover.playlistDetail(id: playlistID)
        if let result, !result.songs.isEmpty {
            page = result
        } else {

            failed = page == nil
        }
        loading = false
    }
}
