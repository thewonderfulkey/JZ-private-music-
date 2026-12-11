import SwiftUI









struct NeteaseChartSongsView: View {

    @Environment(PlayerEngine.self) private var player
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router

    @State private var page: NeteaseTrackPage?
    @State private var loading = false
    @State private var failed = false

    private var songs: [Song] { page?.songs ?? [] }






    @State private var locator = SongLocator()
    @State private var search = ListSearchState()
    private var visibleSongs: [Song] {
        SongListFilter.filter(songs, query: search.committed)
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



                            HStack(alignment: .center, spacing: Tokens.Spacing.m) {
                                ChartPlatformMark(brand: .netease)
                                VStack(alignment: .leading, spacing: Tokens.Spacing.xxs) {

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


        .navigationTitle("网易热歌榜")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load(force: false) }
    }




    private var cardTitle: String {
        let n = (page?.name ?? "").replacingOccurrences(of: "网易", with: "")
        return n.isEmpty ? "热歌榜" : n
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
        if let result = await NeteaseDiscover.playlistDetail(id: DiscoverSourceIDs.neteaseHotChartID),
           !result.songs.isEmpty {
            page = result
        } else {

            failed = page == nil
        }
        loading = false
    }
}
