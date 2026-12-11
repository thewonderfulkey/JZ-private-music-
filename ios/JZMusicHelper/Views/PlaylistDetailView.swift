import SwiftUI







struct PlaylistDetailView: View {

    let summary: KuwoPlaylist.Summary

    @Environment(PlayerEngine.self) private var player
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router

    @State private var detail: KuwoPlaylist.Detail?
    @State private var loading = false
    @State private var failed = false

    @State private var updatedAt: Date?

    @State private var locator = SongLocator()


    @State private var search = ListSearchState()

    private var songs: [Song] {
        detail?.releases.map(\.song) ?? []
    }




    private var visibleReleases: [KuwoPlaylist.Release] {
        SongListFilter.filterItems(detail?.releases ?? [], query: search.committed) { $0.song }
    }


    private var isNoMatch: Bool {
        SongListRules.noMatch(totalCount: detail?.releases.count ?? 0,
                                 shownCount: visibleReleases.count,
                                 query: search.committed)
    }

    var body: some View {

        SongCollectionScaffold(search: $search,
                               locator: locator,
                               locateSongs: visibleReleases.map(\.song),
                               current: player.currentSong) {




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
                    SongHeaderStack {
                        header
                        SongHeaderSearch(search: $search,
                                         shownCount: visibleReleases.count,
                                         totalCount: detail?.releases.count ?? 0)
                    }
                    .songListRow()
                }
            }
        .navigationTitle("歌单")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }

        .refreshable { await load(force: true) }
    }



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

                player.replaceQueue(visibleReleases.map(\.song), shuffle: true)
            }
        }

        .padding(.bottom, Tokens.Spacing.s)
    }

    private var creator: String {
        detail?.summary.creator.isEmpty == false ? detail!.summary.creator : summary.creator
    }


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



    private func play(_ songs: [Song], at index: Int) {
        guard songs.indices.contains(index) else { return }


        library.recordPlayed(songs[index])
        RowTap.afterHighlight {
            guard SongListPlay.play(songs, tapped: songs[index], on: player) else { return }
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

        .locatedFlash(active: locator.isHighlighted(release.song))
        .accessibilityHint("点一下以整张歌单为队列播放")
        .songListRow()
    }







    private func load(force: Bool = false) async {
        guard !loading else { return }
        if !force, let hit = KuwoPlaylist.cachedDetail(pid: summary.id) {
            detail = hit
            updatedAt = KuwoPlaylist.detailSavedAt(pid: summary.id)
            return
        }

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
