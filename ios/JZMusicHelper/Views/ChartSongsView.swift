import SwiftUI








struct ChartSongsView: View {

    @Environment(PlayerEngine.self) private var player
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router


    var chart: KuwoChart.Chart = .hot

    @State private var page: KuwoChart.Page?

    @State private var pageDay: Int = -1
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
                    if let page {
                        if isNoMatch {
                            ListNoMatchRow(query: search.committed) { search.clear() }
                                .songListRow()
                        }
                        ForEach(Array(visibleSongs.enumerated()), id: \.element.id) { index, song in
                            chartRow(song, index: index)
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
                    if let page {
                        SongHeaderStack {



                            HStack(alignment: .center, spacing: Tokens.Spacing.m) {
                                ChartPlatformMark(brand: .kuwo)
                                VStack(alignment: .leading, spacing: Tokens.Spacing.xxs) {


                                    Text(cardTitle)
                                        .font(FontRole.sectionTitle)
                                        .lineLimit(1)
                                    SongHeaderCaption(text: meta(page))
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


        .locatedFlash(active: locator.isHighlighted(song))
        .accessibilityLabel("第 \(index + 1) 名，\(song.name)，\(song.singer)")
        .accessibilityHint("点一下以整榜为队列播放")
        .songListRow()
    }




    private var cardTitle: String {
        let t = chart.name.replacingOccurrences(of: "酷我", with: "")
        return t.isEmpty ? chart.name : t
    }





    private func meta(_ page: KuwoChart.Page) -> String {
        "共 \(page.songs.count) 首 · 酷我官方榜 · 每日更新"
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
        if !force, page != nil, pageDay == KuwoChart.today { return }


        if !force, let cached = KuwoChart.cachedPageAnyDay(chart) {
            page = cached
            failed = false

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


    private func reloadFull() async {
        loading = true
        failed = false
        do {
            page = try await KuwoChart.fetchPage(chart)
            pageDay = KuwoChart.today
        } catch {

            failed = page == nil
        }
        loading = false
    }
}
