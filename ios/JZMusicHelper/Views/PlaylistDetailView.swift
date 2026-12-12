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

    /// 数据还在路上时用户已经点了「播放全部/随机」：把意图排队，等数据到了再执行。
    /// 之前按钮在加载窗口里是 disabled，自定义样式看不出禁用，点击被静默吞掉（2026-12-12 报障）。
    private enum PendingAction { case playAll, shuffle }
    @State private var pendingAction: PendingAction?
    @State private var loadHint: String?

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

            PlayAllButtons(isEnabled: !songs.isEmpty || summary.songCount > 0) {
                guard !visibleReleases.isEmpty else {
                    queuePending(.playAll)
                    return
                }
                play(visibleReleases.map(\.song), at: 0)
            } onShuffle: {
                guard !visibleReleases.isEmpty else {
                    queuePending(.shuffle)
                    return
                }
                player.replaceQueue(visibleReleases.map(\.song), shuffle: true)
            }

            if let loadHint {
                Text(loadHint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("playlist-load-hint")
                    .transition(.opacity)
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

    /// 记下用户这一下点击，给一句可见的话，并在需要时补一次加载。
    private func queuePending(_ action: PendingAction) {
        pendingAction = action
        withAnimation(.easeOut(duration: 0.15)) {
            loadHint = action == .shuffle
                ? "歌单载入中，马上开始随机播放…"
                : "歌单载入中，马上开始播放…"
        }
        if !loading {
            Task { await load() }
        }
    }

    /// 数据到了：把排队的那一下真正执行掉。
    private func settlePending(with releases: [KuwoPlaylist.Release]) {
        guard let action = pendingAction else { return }
        pendingAction = nil
        let list = releases.map(\.song)
        guard !list.isEmpty else {
            loadHint = "这个歌单没有可播放的歌"
            return
        }
        loadHint = nil
        switch action {
        case .playAll:
            play(list, at: 0)
        case .shuffle:
            player.replaceQueue(list, shuffle: true)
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
            settlePending(with: hit.releases)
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
            settlePending(with: fresh.releases)
        } catch {
            failed = detail == nil
            if detail == nil {
                pendingAction = nil
                loadHint = "歌单没载入成功，稍后再点随机"
            }
        }
        loading = false
    }
}
