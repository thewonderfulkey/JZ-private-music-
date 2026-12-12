import SwiftUI
import UIKit
















struct MyPlaylistCard: View {

    let playlist: ImportedPlaylist

    @ScaledMetric(relativeTo: .body) private var cardHeight: CGFloat = 100

    @State private var cover: UIImage?

    private var cardWidth: CGFloat { max(cardHeight * 3, 1) }
    private var panelWidth: CGFloat { max(cardWidth - cardHeight, 1) }

    var body: some View {
        HStack(spacing: 0) {
            artwork
            panel
        }
        .frame(width: cardWidth, height: cardHeight)
        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous))
        .task(id: playlist.id) {
            let loaded = await loadCover()
            guard !Task.isCancelled else { return }
            cover = loaded
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(playlist.name)，\(playlist.songs.count) 首，\(playlist.platform.displayName)")
        .accessibilityHint("打开歌单")
    }

    private var artwork: some View {
        Group {
            if let cover {
                Image(uiImage: cover)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {

                    Color.black.opacity(0.55)
                    Image(systemName: "music.note.list")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.65))
                }
            }
        }
        .frame(width: cardHeight, height: cardHeight)
        .clipped()
    }

    private var panel: some View {
        ZStack(alignment: .bottomTrailing) {
            background
            VStack(alignment: .leading, spacing: 2) {
                Text(playlist.platform.shortName)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(.white.opacity(0.22))
                    )
                Spacer(minLength: 2)
                Text(playlist.name)
                    .font(FontRole.songTitle.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(creatorLine)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)
                Text("\(playlist.songs.count) 首 · \(playlist.platform.displayName)")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
            }
            .padding(.leading, Tokens.Spacing.s)

            .padding(.trailing, Tokens.Spacing.xxl)
            .padding(.vertical, Tokens.Spacing.xs)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
                .padding(Tokens.Spacing.s)
        }
        .frame(width: panelWidth, height: cardHeight)
        .clipped()
    }





    @ViewBuilder
    private var background: some View {
        if let cover {
            Image(uiImage: cover)
                .resizable()
                .scaledToFill()
                .frame(width: panelWidth, height: cardHeight)
                .scaleEffect(1.2)
                .blur(radius: 16)
                .overlay(Color.black.opacity(0.42))
        } else {
            Color.black.opacity(0.55)
        }
    }

    private var creatorLine: String {
        playlist.creator.isEmpty ? "\(playlist.songs.count) 首" : playlist.creator
    }


    private func loadCover() async -> UIImage? {
        if !playlist.cover.isEmpty, let url = URL(string: playlist.cover),
           let image = await CoverImageCache.shared.image(for: url) {
            return image
        }
        if let first = playlist.songs.first {
            return await CoverImageCache.shared.image(for: first)
        }
        return nil
    }
}



struct MyPlaylistsView: View {

    @Environment(MyPlaylistStore.self) private var store

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if store.playlists.isEmpty {
                    EmptyStateView(title: "还没有导入歌单",
                                   systemImage: "music.note.list",
                                   description: "在「设置 → 导入歌单」里粘贴分享链接")
                        .padding(.top, Tokens.Spacing.xl)
                } else {
                    ForEach(store.playlists) { playlist in
                        NavigationLink {
                            MyPlaylistDetailView(playlistID: playlist.id)
                        } label: {
                            MyPlaylistRow(playlist: playlist)
                        }

                        .buttonStyle(.plain)
                        .tapFlashRow(playlist.id)
                        .simultaneousGesture(TapGesture().onEnded {
                            RowTapFlash.shared.flash(playlist.id)
                        })
                        .accessibilityHint("打开歌单")
                    }
                    MiniPlayerSpacer()
                }
            }
            .padding(.top, Tokens.Spacing.xs)
            .readableWidth()
        }
        .scrollIndicators(.hidden)
        .background(Tokens.Palette.paper.ignoresSafeArea())
        .navigationTitle("我的歌单")
        .navigationBarTitleDisplayMode(.inline)
    }
}


struct MyPlaylistRow: View {

    let playlist: ImportedPlaylist

    private var coverURL: String {
        if !playlist.cover.isEmpty { return playlist.cover }
        return playlist.songs.first?.picURL ?? ""
    }

    var body: some View {
        HStack(spacing: Tokens.Spacing.s) {
            RemoteArtwork(url: coverURL, size: Tokens.Size.songRowArtwork)
            VStack(alignment: .leading, spacing: 3) {
                Text(playlist.name)
                    .font(FontRole.songTitle)
                    .lineLimit(1)
                Text(playlist.metaLine)
                    .font(FontRole.songSubtitle)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: Tokens.Spacing.xs)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.tertiary)
        }
        .frame(minHeight: Tokens.Size.songRowHeight)
        .padding(.vertical, Tokens.Spacing.xxs)
        .padding(.horizontal, Tokens.Spacing.pageMargin)
        .contentShape(Rectangle())
    }
}






struct MyPlaylistDetailView: View {

    let playlistID: String

    @Environment(MyPlaylistStore.self) private var store
    @Environment(PlayerEngine.self) private var player
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss


    @State private var locator = SongLocator()

    @State private var confirmingDelete = false


    @State private var search = ListSearchState()

    private var playlist: ImportedPlaylist? { store.playlist(id: playlistID) }




    private var visibleSongs: [Song] {
        SongListFilter.filter(playlist?.songs ?? [], query: search.committed)
    }


    private var isNoMatch: Bool {
        SongListRules.noMatch(totalCount: playlist?.songs.count ?? 0,
                             shownCount: visibleSongs.count,
                             query: search.committed)
    }

    var body: some View {
        ScrollViewReader { proxy in



            ScrollView {
                LazyVStack(spacing: 0) {
                    if let playlist {
                        SongHeaderStack {




                            HStack(alignment: .top, spacing: Tokens.Spacing.m) {
                                RemoteArtwork(url: coverURL(playlist), size: 96)
                                VStack(alignment: .leading, spacing: Tokens.Spacing.xxs) {
                                    Text(playlist.name)
                                        .font(FontRole.sectionTitle)
                                        .lineLimit(2)
                                        .fixedSize(horizontal: false, vertical: true)

                                    Text(meta(playlist))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                            }

                            SongActionRow(isEnabled: !playlist.songs.isEmpty,
                                          onPlayAll: { play(visibleSongs, at: 0) },
                                          onShuffle: { player.replaceQueue(visibleSongs, shuffle: true) })

                            SongHeaderSearch(search: $search,
                                             shownCount: visibleSongs.count,
                                             totalCount: playlist.songs.count)
                        }
                        .songListRow()
                    }

                    if let playlist {
                        if isNoMatch {
                            ListNoMatchRow(query: search.committed) { search.clear() }
                                .songListRow()
                        }
                        ForEach(Array(visibleSongs.enumerated()), id: \.element.id) { index, song in
                            importedRow(song, index: index)
                        }
                        MiniPlayerSpacer()
                            .songListRow()
                    } else {

                        EmptyStateView(title: "这个歌单已经不在了",
                                       systemImage: "music.note.list",
                                       description: "回设置里重新导入一次")
                            .padding(.top, Tokens.Spacing.xl)
                            .songListRow()
                    }
                }
            }
            .readableWidth()
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(Tokens.Palette.paper.ignoresSafeArea())
            .locateToast(locator.toast)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if let playlist {
                        Button(role: .destructive) {
                            confirmingDelete = true
                        } label: {
                            Image(systemName: "trash")
                        }
                        .accessibilityLabel("删除歌单「\(playlist.name)」")
                    }
                    LocateNowPlayingButton {

                        locator.locate(current: player.currentSong,
                                       songs: visibleSongs,
                                       proxy: proxy)
                    }
                }
            }
            .confirmationDialog("删除「\(playlist?.name ?? "这个歌单")」？",
                                isPresented: $confirmingDelete,
                                titleVisibility: .visible) {
                Button("删除歌单", role: .destructive) {
                    guard let id = playlist?.id else { return }
                    store.remove(id)
                    dismiss()
                }
                Button("取消", role: .cancel) {}
            }
        }
        .background(Tokens.Palette.paper.ignoresSafeArea())
        .onDisappear { search.clear() }
        .navigationTitle(playlist?.name ?? "歌单")
        .navigationBarTitleDisplayMode(.inline)
    }




    private func coverURL(_ playlist: ImportedPlaylist) -> String {
        if !playlist.cover.isEmpty { return playlist.cover }
        return playlist.songs.first?.picURL ?? ""
    }


    private func meta(_ playlist: ImportedPlaylist) -> String {
        var parts = ["\(playlist.songs.count) 首", playlist.platform.displayName]
        if !playlist.creator.isEmpty { parts.append(playlist.creator) }
        return parts.joined(separator: " · ")
    }

    private func importedRow(_ song: Song, index: Int) -> some View {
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
        .accessibilityHint("点一下以整张歌单为队列播放")
        .songListRow()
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



struct ImportPlaylistView: View {

    @Environment(MyPlaylistStore.self) private var store

    @State private var link = ""
    @State private var importing = false
    @State private var errorText: String?
    @State private var successText: String?
    @State private var showClearConfirm = false

    var body: some View {
        Form {
            Section("歌单链接") {
                TextField("粘贴歌单分享链接", text: $link, axis: .vertical)
                    .lineLimit(3...6)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                HStack(spacing: Tokens.Spacing.s) {
                    Button("从剪贴板粘贴") {
                        if let text = UIPasteboard.general.string { link = text }
                    }
                    Spacer(minLength: 0)
                    Button {
                        Task { await runImport() }
                    } label: {
                        if importing {
                            ProgressView().scaleEffect(0.8)
                        } else {
                            Text("导入")
                        }
                    }
                    .disabled(trimmedLink.isEmpty || importing)
                }
                if importing {

                    StatusLine(kind: .progress("正在读取歌单…大歌单要十几秒"))
                }
                if let errorText {
                    StatusLine(kind: .error(errorText))
                }
                if let successText {
                    StatusLine(kind: .info(successText))
                }
            }

            Section("支持哪些链接") {
                Text("QQ 音乐、网易云音乐、酷我音乐、酷狗音乐的公开歌单分享链接。整段分享文案粘进来就行，链接前后的文字会自动忽略。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("导入后歌单会整份存到本机：之后打开不再联网、也不会变。私密歌单和「我喜欢的音乐」读不到（需要登录，App 不做登录）。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("已导入（\(store.playlists.count) 个）") {
                if store.playlists.isEmpty {
                    Text("还没有导入过歌单")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.playlists) { playlist in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(playlist.name)
                                .lineLimit(1)
                            Text(playlist.metaLine)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .onDelete { indexSet in

                        let ids = indexSet.map { store.playlists[$0].id }
                        ids.forEach(store.remove)
                    }
                    Button("清空已导入歌单（\(store.playlists.count) 个）", role: .destructive) {
                        showClearConfirm = true
                    }
                }
            }
        }
        .navigationTitle("导入歌单")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("清空 \(store.playlists.count) 个已导入歌单？",
                            isPresented: $showClearConfirm,
                            titleVisibility: .visible) {
            Button("清空", role: .destructive) {
                store.removeAll()
                successText = nil
                errorText = nil
            }
            Button("取消", role: .cancel) {}
        }
    }

    private var trimmedLink: String {
        link.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    @MainActor
    private func runImport() async {
        guard !importing, !trimmedLink.isEmpty else { return }
        importing = true
        errorText = nil
        successText = nil
        Haptics.prepare()
        do {
            let playlist = try await store.importLink(trimmedLink)
            link = ""
            successText = "已导入《\(playlist.name)》\(playlist.songs.count) 首"
            Haptics.success()
        } catch {
            errorText = error.localizedDescription
        }
        importing = false
    }
}
