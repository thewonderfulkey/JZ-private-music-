import SwiftUI





struct ArtistDetailView: View {

    let artist: KuwoArtist.Artist

    @Environment(PlayerEngine.self) private var player
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router

    @State private var releases: [KuwoPlaylist.Release] = []
    @State private var loading = false
    @State private var failed = false

    @State private var totalSongs = 0

    @State private var loadedPage = 1

    @State private var loadingMore = false

    @State private var moreFailed = false

    @State private var locator = SongLocator()


    @State private var search = ListSearchState()



    private var visibleReleases: [KuwoPlaylist.Release] {
        SongListFilter.filterItems(releases, query: search.committed) { $0.song }
    }

    private var songs: [Song] { releases.map(\.song) }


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
                        if loading {
                            SkeletonRows(count: 8)
                                .padding(.top, Tokens.Spacing.s)
                                .songListRow()
                        } else if failed {
                            EmptyStateView(title: "歌手的歌暂时取不到",
                                           systemImage: "person.crop.circle",
                                           description: "换个网络或稍后再试",
                                           actionTitle: "重试") {
                                Task { await load() }
                            }
                            .padding(.top, Tokens.Spacing.xl)
                            .songListRow()
                        }
                    } else {
                        Text("热门歌曲")
                            .font(FontRole.sectionTitle)
                            .padding(.horizontal, Tokens.Spacing.pageMargin)
                            .padding(.top, Tokens.Spacing.s)
                            .padding(.bottom, Tokens.Spacing.xs)
                            .songListRow()
                        if isNoMatch {
                            ListNoMatchRow(query: search.committed) { search.clear() }
                                .songListRow()
                        }
                        ForEach(Array(visibleReleases.enumerated()), id: \.element.id) { index, release in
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
                            .accessibilityHint("点一下以这位歌手的歌为队列播放")
                            .songListRow()
                        }

                        moreFooter
                            .songListRow()
                    }
                    MiniPlayerSpacer()
                        .songListRow()
                } header: {
                    if !releases.isEmpty {
                        VStack(spacing: Tokens.Spacing.xs) {
                            header
                            ListSearchField(state: $search)
                                .padding(.horizontal, Tokens.Spacing.pageMargin)
                        }
                        .padding(.bottom, Tokens.Spacing.xs)
                        .background(Tokens.Palette.paper)
                        .songListRow()
                    }
                }
            }
        .navigationTitle(artist.name)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }



    private var header: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s) {
            HStack(alignment: .center, spacing: Tokens.Spacing.m) {
                avatar
                VStack(alignment: .leading, spacing: Tokens.Spacing.xxs) {
                    Text(artist.name)
                        .font(FontRole.sectionTitle)
                        .lineLimit(2)
                    if !artist.alias.isEmpty {
                        Text(artist.alias)
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                    if !meta.isEmpty {
                        Text(meta)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }

            PlayAllButtons(isEnabled: !(songs.isEmpty)) {
                play(visibleReleases.map(\.song), at: 0)
            } onShuffle: {

                player.replaceQueue(visibleReleases.map(\.song), shuffle: true)
            }
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
        .padding(.bottom, Tokens.Spacing.xs)
    }

    @ViewBuilder
    private var avatar: some View {
        if artist.picURL.isEmpty {
            ZStack {
                Circle().fill(Tokens.Palette.paperElevated)
                Text(artist.initial)
                    .font(.title.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .frame(width: 88, height: 88)
        } else {
            RemoteArtwork(url: artist.picURL, size: 88, circular: true)
        }
    }

    private var meta: String {
        var parts: [String] = []

        if artist.fans > 0 { parts.append("\(CountFormat.short(artist.fans))粉丝") }
        if artist.songCount > 0 { parts.append("\(artist.songCount) 首") }
        if artist.albumCount > 0 { parts.append("\(artist.albumCount) 张专辑") }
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




    @ViewBuilder
    private var moreFooter: some View {
        let shown = releases.count
        if ArtistPaging.hasMore(shown: shown, total: totalSongs) {
            VStack(spacing: Tokens.Spacing.xs) {
                Button {
                    Haptics.trackChange()
                    Task { await loadMore() }
                } label: {
                    HStack(spacing: Tokens.Spacing.xs) {
                        if loadingMore {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: moreFailed ? "arrow.clockwise" : "chevron.down")
                                .font(.footnote.weight(.semibold))
                        }
                        Text(moreFailed ? "重试" : "显示更多")
                            .font(.subheadline.weight(.medium))
                    }
                    .frame(maxWidth: .infinity, minHeight: Tokens.Spacing.minTapTarget)
                    .foregroundStyle(Tokens.Palette.vermilion)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(loadingMore)

                Text(moreFailed
                     ? "\(ArtistPaging.progressText(shown: shown, total: totalSongs)) · 刚才没取到，点重试"
                     : ArtistPaging.progressText(shown: shown, total: totalSongs))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, Tokens.Spacing.pageMargin)
            .padding(.top, Tokens.Spacing.s)
            .padding(.bottom, Tokens.Spacing.m)
        } else {
            Text("已全部加载 · \(shown) 首")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Tokens.Spacing.m)
        }
    }



    private func load() async {
        guard releases.isEmpty, !loading else { return }
        loading = true
        failed = false
        do {
            let page = try await KuwoArtist.fetchSongsPage(artistID: artist.id, page: 1)
            releases = page.items
            totalSongs = page.total
            loadedPage = 1
        } catch {
            failed = releases.isEmpty
        }
        loading = false
    }


    private func loadMore() async {
        guard !loadingMore, !releases.isEmpty else { return }
        loadingMore = true
        moreFailed = false
        let next = loadedPage + 1
        do {
            let page = try await KuwoArtist.fetchSongsPage(artistID: artist.id, page: next)
            let merged = ArtistPaging.appendUnique(releases, adding: page.items)

            if ArtistPaging.addedNothing(releases, adding: page.items) {
                moreFailed = false
                totalSongs = merged.count
            } else {
                releases = merged
                if page.total > 0 { totalSongs = page.total }
            }
            loadedPage = next
        } catch {
            moreFailed = true
        }
        loadingMore = false
    }
}
