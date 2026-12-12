import SwiftUI








struct FavoritesView: View {

    @Environment(LibraryStore.self) private var library
    @Environment(PlayerEngine.self) private var player
    @Environment(DownloadFlow.self) private var downloadFlow
    @Environment(AppRouter.self) private var router


    @State private var locator = SongLocator()




    @State private var scrollTarget: String?
    @SceneStorage("favorites.scroll.anchor") private var savedAnchor: String = ""

    @State private var didRestore = false

    @State private var showDuplicates = false


    @State private var search = ListSearchState()




    private var filteredFavorites: [Song] {
        let q = search.committed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return library.favorites }
        return library.favorites.enumerated()
            .compactMap { index, song -> (Int, Song, Int)? in
                let rank = LibrarySearch.rank(song: song, fileName: nil, query: q)
                return rank > 0 ? (index, song, rank) : nil
            }
            .sorted { a, b in a.2 == b.2 ? a.0 < b.0 : a.2 > b.2 }
            .map(\.1)
    }


    private var isNoMatch: Bool {
        SongListRules.noMatch(totalCount: library.favorites.count,
                                 shownCount: filteredFavorites.count,
                                 query: search.committed)
    }

    var body: some View {
        Group {



            if SongListRules.trulyEmpty(totalCount: library.favorites.count) {
                emptyState
            } else {
                ScrollViewReader { proxy in



                    List {

                        // 页头 + 本页搜索单独占一个 Section：歌曲行增删只刷新下面那个 Section，
                        // 段头不会被重建，TextField 才不会在输入后丢第一响应者（S02，2026-12-12）。
                        Section {
                            Color.clear
                                .frame(height: 0)
                                .songListRow()
                        } header: {
                            stickyListHeader
                                .songListRow()
                        }

                        Section {
                            if isNoMatch {

                                ListNoMatchRow(query: search.committed) { search.clear() }
                                    .songListRow()
                            } else {
                                ForEach(Array(filteredFavorites.enumerated()), id: \.element.id) { _, song in
                                    Button {



                                        RowTapFlash.shared.flash(song.id)
                                        library.recordPlayed(song)


                                        noteAnchor(song.id)
                                        RowTap.afterHighlight {
                                            guard SongListPlay.play(filteredFavorites,
                                                                    tapped: song,
                                                                    on: player) else { return }
                                            router.showPlayer = true
                                        }
                                    } label: {
                                        SongRow(song: song,
                                                showsFavorite: true,
                                                isFavorite: true,
                                                onFavorite: {
                                                    Haptics.favorite()
                                                    withAnimation(Tokens.Motion.favorite) {
                                                        library.toggleFavorite(song)
                                                    }
                                                })
                                            .padding(.horizontal, Tokens.Spacing.pageMargin)
                                    }
                                    .buttonStyle(.plain)
                                    .tapFlashRow(song.id)

                                    .locatedFlash(active: locator.isHighlighted(song))
                                    .songListRow()
                                }
                            }

                            MiniPlayerSpacer()
                                .songListRow()
                        }
                    }
                    .listSectionSpacing(0)
                    .songListSurface()
                    .readableWidth()
                    .scrollPosition(id: $scrollTarget)
                    .onAppear {



                        guard !didRestore else { return }
                        didRestore = true
                        let anchor = savedAnchor
                        guard !anchor.isEmpty else { return }
                        DispatchQueue.main.async {
                            proxy.scrollTo(anchor, anchor: .top)
                        }
                    }
                    .onChange(of: scrollTarget) { _, new in
                        if let new, !new.isEmpty { savedAnchor = new }
                    }
                    .scrollIndicators(.hidden)
                    .locateToast(locator.toast)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            LocateNowPlayingButton {

                                locator.locate(current: player.currentSong,
                                               songs: filteredFavorites,
                                               proxy: proxy)
                            }
                        }
                    }
                }
            }
        }
        .onDisappear { search.clear() }
        .navigationTitle("我的收藏")
        .onAppear { library.refreshDuplicateGroups() }
        .sheet(isPresented: $showDuplicates) { DuplicateReviewSheet() }

    }





    private func noteAnchor(_ songID: String) {
        guard savedAnchor != songID else { return }
        savedAnchor = songID
    }








    private var stickyListHeader: some View {
        SongHeaderStack {
            header
            SongHeaderSearch(search: $search,
                             placeholder: "搜歌名 / 歌手 / 专辑",
                             shownCount: filteredFavorites.count,
                             totalCount: library.favorites.count)
        }
    }


    private var header: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s) {
            HStack(spacing: Tokens.Spacing.m) {
                ZStack {
                    RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
                        .fill(
                            LinearGradient(colors: [Tokens.Palette.vermilion.opacity(0.85),
                                                    Tokens.Palette.vermilion.opacity(0.45)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                    Image(systemName: "heart.fill")
                        .font(.system(size: 34, weight: .regular))
                        .foregroundStyle(.white)
                }
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text("我喜欢的音乐")
                        .font(.title3.weight(.bold))
                    Text("\(library.favorites.count) 首 · 收藏即得")
                        .font(.footnote)
                        .foregroundStyle(.secondary)



                    if !library.duplicateGroups.isEmpty {
                        Button {
                            showDuplicates = true
                        } label: {
                            Label("疑似重复 \(library.duplicateGroups.reduce(0) { $0 + $1.count }) 首",
                                  systemImage: "rectangle.stack.badge.minus")
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 10)
                                .frame(minHeight: 28)
                                .background(Capsule().fill(Tokens.Palette.vermilion.opacity(0.10)))
                                .overlay(Capsule().strokeBorder(
                                    Tokens.Palette.vermilion.opacity(0.25), lineWidth: 0.5))
                        }
                        .buttonStyle(.press)
                        .padding(.top, 2)
                    }
                }
                Spacer(minLength: 0)
            }



            PlayAllButtons(isEnabled: !library.favorites.isEmpty) {
                guard SongListPlay.playAll(filteredFavorites, on: player) else { return }
                if let first = filteredFavorites.first { library.recordPlayed(first) }
                router.showPlayer = true
            } onShuffle: {
                player.replaceQueue(filteredFavorites, shuffle: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }


        .padding(.vertical, Tokens.Spacing.m)
    }



    private var emptyState: some View {
        VStack(spacing: Tokens.Spacing.s) {
            Image(systemName: "heart")
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(Tokens.Palette.vermilion.opacity(0.7))
            Text("还没有收藏的歌")
                .font(.headline)
            Text("在播放页点 ❤，或在搜索结果里左滑收藏")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(Tokens.Spacing.l)
    }
}









private struct DuplicateReviewSheet: View {

    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if library.duplicateGroups.isEmpty {
                    ContentUnavailableView("没有疑似重复", systemImage: "checkmark.circle",
                                           description: Text("收藏里暂时没有需要人工判断的重复"))
                } else {
                    List {
                        ForEach(Array(library.duplicateGroups.enumerated()), id: \.offset) { _, group in
                            Section {
                                ForEach(group) { song in
                                    HStack(spacing: Tokens.Spacing.s) {
                                        SongArtwork(song: song, size: 44)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(song.name)
                                                .font(.subheadline.weight(.medium))
                                                .lineLimit(1)
                                            Text(song.singer)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                            Text(factsText(song))
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer(minLength: 0)
                                        Text(song.platform.displayName)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                HStack(spacing: Tokens.Spacing.s) {
                                    Button {
                                        library.mergeGroup(group)
                                    } label: {
                                        Label("合并（留音质好的）", systemImage: "arrow.triangle.merge")
                                    }
                                    .buttonStyle(.borderedProminent)
                                    Button("不是同一首") {
                                        library.dismissAsDifferent(group[0], group[1])
                                    }
                                    .buttonStyle(.bordered)
                                }
                                .font(.footnote)
                            }
                        }
                    }
                }
            }
            .navigationTitle("整理重复")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if library.canUndoMerge {
                    Button {
                        library.undoLastMerge()
                    } label: {
                        Label("撤销上一次合并", systemImage: "arrow.uturn.backward")
                            .font(.footnote.weight(.medium))
                            .frame(maxWidth: .infinity, minHeight: 40)
                    }
                    .buttonStyle(.bordered)
                    .padding(.horizontal, Tokens.Spacing.pageMargin)
                    .padding(.bottom, Tokens.Spacing.s)
                }
            }
        }
    }


    private func factsText(_ song: Song) -> String {
        var parts: [String] = []
        if let fp = library.fingerprints[song.id] {
            parts.append("\(fp.kbps) kbps")
            parts.append(String(format: "%.1f MB", Double(fp.bytes) / 1_048_576))
        } else {
            parts.append("码率未测得")
        }
        parts.append(song.durationText)
        return parts.joined(separator: " · ")
    }
}
