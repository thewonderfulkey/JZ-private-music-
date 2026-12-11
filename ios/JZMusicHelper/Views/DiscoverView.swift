import SwiftUI
import UIKit















struct DiscoverView: View {

    @Environment(LibraryStore.self) private var library
    @Environment(PlayerEngine.self) private var player
    @Environment(DiscoverFeed.self) private var feed
    @Environment(SquareFeed.self) private var squareFeed
    @Environment(ArtistFeed.self) private var artistFeed

    @Environment(BiliChartFeed.self) private var biliFeed

    @Environment(MyPlaylistStore.self) private var myPlaylists
    @Environment(AppRouter.self) private var router

    @Environment(\.scenePhase) private var scenePhase

    @State private var showSearch = false

    @State private var showSleep = false

    @State private var hideNeteaseRow = false

    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Tokens.Spacing.l) {
                searchEntry

                if feed.showsBanner {
                    DiscoverBannerCarousel(banners: feed.banners)
                }
                artistSection
                recentSection
                myPlaylistsSection
                newSongsSection
                hotSection

                neteaseHotSection


                if biliFeed.isVisible {
                    biliSection
                }

                squareSection

                MiniPlayerSpacer()
            }
            .padding(.top, Tokens.Spacing.xs)
            .readableWidth()
        }
        .scrollIndicators(.hidden)
        .overlay(alignment: .bottom) {
            if let toast {
                ToastView(text: toast)
            }
        }
        .navigationTitle("发现")

        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                SidebarMenuButton { router.showSidebar = true }
            }
        }

        .navigationDestination(isPresented: $showSleep) { SleepView() }
        .onChange(of: router.pendingSleep) { _, want in
            guard want else { return }
            router.pendingSleep = false


            showSleep = true
        }
        .navigationDestination(isPresented: $showSearch) {
            SearchView()
        }
        .refreshable {
            await refreshEverything()
        }
        .task {









            await LaunchGate.shared.waitForSplash()
            await loadEverythingStaged()
            openSearchIfIntentAsked()

            Task { await squareFeed.probeNewestIfNeeded() }
        }



        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task {
                await loadEverythingStaged()
                await squareFeed.probeNewestIfNeeded()
            }
        }
        .onChange(of: router.pendingSearch) { _, _ in openSearchIfIntentAsked() }
    }






    private func loadEverythingStaged() async {
        LaunchBreadcrumbs.mark("discover-load-banner")
        await feed.loadBannersIfNeeded()
        LaunchBreadcrumbs.mark("discover-load-artists")
        await artistFeed.loadIfNeeded()
        LaunchBreadcrumbs.mark("discover-load-newsongs")
        await feed.loadNewSongsIfNeeded()
        await feed.loadNeteaseNewIfNeeded()
        LaunchBreadcrumbs.mark("discover-load-hot")
        await feed.loadHotIfNeeded()
        await feed.loadNeteaseHotIfNeeded()
        LaunchBreadcrumbs.mark("discover-load-bili")
        await biliFeed.loadIfNeeded()
        LaunchBreadcrumbs.mark("discover-load-square")
        await squareFeed.loadIfNeeded()
        await feed.loadNeteasePlaylistsIfNeeded()
        LaunchBreadcrumbs.mark("discover-load-done")
    }


    private func refreshEverything() async {
        async let daily: Void = feed.refreshAll(recent: library.recentSongs)
        async let square: Void = squareFeed.refreshAll()
        async let artists: Void = artistFeed.refresh()
        async let bili: Void = biliFeed.reload()
        _ = await (daily, square, artists, bili)
    }


    private func openSearchIfIntentAsked() {
        guard router.pendingSearch != nil else { return }



        guard router.searchPageDepth == 0 else { return }
        showSearch = true
    }


    private func flash(_ text: String) {
        Haptics.success()
        withAnimation(Tokens.Motion.stateChange) { toast = text }
        toastTask?.cancel()
        toastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { toast = nil }
        }
    }








    private var searchEntry: some View {
        NavigationLink {
            SearchView()
        } label: {
            HStack(spacing: Tokens.Spacing.xs) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.secondary)
                Text("搜索歌曲、歌手、专辑")
                    .font(.subheadline)
                    .foregroundStyle(.tertiary)
                Spacer(minLength: 0)
                Text("四家一起找")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, Tokens.Spacing.s)
            .frame(minHeight: 42)


            .background(Capsule().fill(Tokens.Palette.paperElevated))
            .contentShape(Capsule())
        }
        .buttonStyle(.press)
        .padding(.horizontal, Tokens.Spacing.pageMargin)
        .accessibilityLabel("搜索歌曲、歌手、专辑")
        .accessibilityHint("打开搜索页")
    }



    private var squareSection: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.xs) {
                Text("歌单广场")
                    .font(FontRole.sectionTitle)
                Text(squareFeed.hotTotal > 0 ? "\(squareFeed.hotTotal) 张" : "每日更新")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                Spacer()
                if !squareFeed.hot.isEmpty {
                    NavigationLink("查看全部") { PlaylistSquareView() }
                        .font(.footnote)
                        .foregroundStyle(Tokens.Palette.vermilion)
                }
            }
            .padding(.horizontal, Tokens.Spacing.pageMargin)

            Group {
                switch squareFeed.hotState {
                case .idle, .loading:
                    SquareSkeletonRow()
                case .failed:
                    retryBlock("歌单广场暂时取不到，稍后再试") {
                        Task { await squareFeed.refresh(.hot) }
                    }
                case .loaded:
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(alignment: .top, spacing: Tokens.Spacing.s) {
                            ForEach(squareFeed.hot.prefix(8)) { summary in
                                NavigationLink {
                                    PlaylistDetailView(summary: summary)
                                } label: {
                                    PlaylistCoverCard(summary: summary)
                                }
                                .buttonStyle(.pressSubtle)
                            }
                        }
                        .padding(.horizontal, Tokens.Spacing.pageMargin)
                        .padding(.vertical, 2)
                    }
                }
            }



            if !hideNeteaseRow {
                neteasePlaylistRow
            }
        }
    }


    private var neteaseFailedRow: some View {
        HStack(spacing: Tokens.Spacing.s) {
            Image(systemName: "exclamationmark.triangle")
                .font(.footnote)
                .foregroundStyle(Tokens.Palette.vermilion)
            VStack(alignment: .leading, spacing: 2) {
                Text("网易歌单暂时取不到")
                    .font(.footnote.weight(.medium))
                Text(feed.neteasePlaylistFailure ?? "稍后重试，或先看上面的酷我歌单")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
            Button("重试") { Task { await feed.retryNeteasePlaylists() } }
                .font(.footnote.weight(.semibold))
                .buttonStyle(.press)
            Button {
                hideNeteaseRow = true
            } label: {
                Image(systemName: "xmark")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.press)
            .accessibilityLabel("关闭这一行")
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
        .padding(.vertical, Tokens.Spacing.xs)
        .background(Tokens.Palette.paperElevated)
        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous))
        .padding(.horizontal, Tokens.Spacing.pageMargin)
    }


    @ViewBuilder
    private var neteasePlaylistRow: some View {
        switch feed.neteasePlaylistState {
        case .idle, .loading:
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: Tokens.Spacing.s) {
                    ForEach(0..<3, id: \.self) { _ in NeteasePlaylistCardSkeleton() }
                }
                .padding(.horizontal, Tokens.Spacing.pageMargin)
            }
        case .failed:

            neteaseFailedRow
        case .loaded:
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: Tokens.Spacing.s) {
                    ForEach(feed.neteasePlaylists.prefix(8), id: \.id) { brief in
                        NavigationLink {
                            NeteasePlaylistView(playlistID: brief.id, fallbackTitle: brief.name)
                        } label: {
                            NeteasePlaylistCard(brief: brief)
                        }
                        .buttonStyle(.pressSubtle)
                    }
                }
                .padding(.horizontal, Tokens.Spacing.pageMargin)
                .padding(.vertical, 2)
            }
        }
    }



    private var artistSection: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.xs) {
                Text("歌手大全")
                    .font(FontRole.sectionTitle)
                Text(artistFeed.total > 0 ? "\(artistFeed.total) 位" : "热门歌手")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                Spacer()
                if !artistFeed.items.isEmpty {
                    NavigationLink("查看全部") { ArtistDirectoryView() }
                        .font(.footnote)
                        .foregroundStyle(Tokens.Palette.vermilion)
                }
            }
            .padding(.horizontal, Tokens.Spacing.pageMargin)

            Group {
                switch artistFeed.state {
                case .idle, .loading:
                    ArtistSkeletonRow()
                case .failed:
                    retryBlock("歌手列表暂时取不到，稍后再试") {
                        Task { await artistFeed.refresh() }
                    }
                case .loaded:
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: Tokens.Spacing.xs) {

                            ForEach(artistFeed.items.prefix(12)) { artist in
                                NavigationLink {
                                    ArtistDetailView(artist: artist)
                                } label: {
                                    ArtistCircleCell(artist: artist)
                                }
                                .buttonStyle(.pressSubtle)
                            }
                        }
                        .padding(.horizontal, Tokens.Spacing.pageMargin)
                        .padding(.vertical, 2)
                    }
                }
            }
        }
    }



    @ViewBuilder
    private var recentSection: some View {
        if !library.recentSongs.isEmpty {
            VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {



                HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.xs) {
                    Text("最近播放")
                        .font(FontRole.sectionTitle)
                    Text("\(library.recentSongs.count) 首")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Spacer(minLength: Tokens.Spacing.xxs)
                    NavigationLink("查看全部") { RecentPlaysView() }
                        .font(.footnote)
                        .foregroundStyle(Tokens.Palette.vermilion)
                }
                .padding(.horizontal, Tokens.Spacing.pageMargin)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Tokens.Spacing.s) {


                        ForEach(Array(library.recentSongs.prefix(8).enumerated()),
                                id: \.element.id) { index, song in
                            MediaCard(title: song.name,
                                      subtitle: song.singer,
                                      artwork: AnyView(SongArtwork(song: song, size: 104,
                                                                   radius: Tokens.Radius.artworkSmall)),
                                      size: 104,
                                      onTap: {
                                          play(library.recentSongs, at: index)
                                      })
                        }
                    }
                    .padding(.horizontal, Tokens.Spacing.pageMargin)
                }
            }
        }
    }






    @ViewBuilder
    private var myPlaylistsSection: some View {
        if !myPlaylists.playlists.isEmpty {
            VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
                HStack(spacing: Tokens.Spacing.xs) {
                    Text("我的歌单")
                        .font(FontRole.sectionTitle)
                    Text("\(myPlaylists.playlists.count) 个")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Spacer(minLength: Tokens.Spacing.xxs)
                    NavigationLink("查看全部") { MyPlaylistsView() }
                        .font(.footnote)
                        .foregroundStyle(Tokens.Palette.vermilion)
                }
                .padding(.horizontal, Tokens.Spacing.pageMargin)

                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: Tokens.Spacing.s) {

                        ForEach(myPlaylists.playlists) { playlist in
                            NavigationLink {
                                MyPlaylistDetailView(playlistID: playlist.id)
                            } label: {
                                MyPlaylistCard(playlist: playlist)
                            }
                            .buttonStyle(.pressSubtle)
                        }
                    }
                    .padding(.horizontal, Tokens.Spacing.pageMargin)
                    .padding(.vertical, 2)
                }
            }
        }
    }










    private var newSongsSection: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
            HStack(spacing: Tokens.Spacing.xs) {
                newSongsAvatars
                Text("最新单曲")
                    .font(FontRole.sectionTitle)
                Text("每日更新")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                Spacer(minLength: Tokens.Spacing.xxs)
                if feed.newState == .loaded, !feed.newReleases.isEmpty {
                    NavigationLink("查看全部") { NewSongsView() }
                        .font(.footnote)
                        .foregroundStyle(Tokens.Palette.vermilion)
                }
            }
            .padding(.horizontal, Tokens.Spacing.pageMargin)

            Group {
                switch feed.newState {
                case .idle, .loading:
                    NewReleaseCardSkeleton()
                case .failed:
                    retryBlock("新歌暂时取不到，稍后再试") {
                        Task { await feed.refreshNewSongs() }
                    }
                case .loaded:
                    newSongsRow
                }
            }
        }
    }


    private var newSongsAvatars: some View {
        HStack(spacing: -8) {
            ForEach(newSongs.prefix(3)) { release in
                SongArtwork(song: release.song, size: 22, radius: 11)
                    .overlay(Circle().strokeBorder(Tokens.Palette.paper, lineWidth: 1.5))
            }
        }
        .accessibilityHidden(true)
    }

    private var newSongsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: Tokens.Spacing.s) {
                ForEach(Array(newSongs.enumerated()), id: \.element.id) { index, release in
                    NewReleaseCard(release: release) {

                        play(newSongs.map(\.song), at: index)
                    }
                }
            }
            .padding(.horizontal, Tokens.Spacing.pageMargin)
            .padding(.vertical, 2)
        }
    }





    private var newSongs: [KuwoPlaylist.Release] {
        Array(feed.latestReleases.prefix(KuwoPlaylist.moduleCards))
    }






    private var hotSection: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.xs) {


                Text("酷我热歌榜")
                    .font(FontRole.sectionTitle)
                Spacer()
                if !feed.hotSongs.isEmpty {
                    NavigationLink("查看全部") { ChartSongsView(chart: .hot) }
                        .font(.footnote)
                        .foregroundStyle(Tokens.Palette.vermilion)
                }
            }
            .padding(.horizontal, Tokens.Spacing.pageMargin)

            Group {
                switch feed.hotState {
                case .idle, .loading:
                    SkeletonRows(count: 3)
                case .failed:
                    retryBlock("榜单暂时取不到，稍后再试") {
                        Task { await feed.refreshHot() }
                    }
                case .loaded:
                    songListCard(count: min(feed.hotSongs.count, 21)) { index in
                        let song = feed.hotSongs[index]
                        Button {
                            play(Array(feed.hotSongs.prefix(21)), at: index)
                        } label: {
                            DiscoverSongRow(song: song,
                                            reason: song.singer,
                                            showReason: false,
                                            rank: index + 1)
                        }
                        .buttonStyle(.press)
                    }
                }
            }
        }
    }






    private var neteaseHotSection: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.xs) {
                Text("网易热歌榜")
                    .font(FontRole.sectionTitle)


                Spacer()
                if !feed.neteaseHot.isEmpty {
                    NavigationLink("查看全部") { NeteaseChartSongsView() }
                        .font(.footnote)
                        .foregroundStyle(Tokens.Palette.vermilion)
                }
            }
            .padding(.horizontal, Tokens.Spacing.pageMargin)

            Group {
                switch feed.neteaseHotState {
                case .idle, .loading:
                    SkeletonRows(count: 3)
                case .failed:
                    retryBlock("网易热歌榜暂时取不到，稍后再试") {
                        Task { await feed.refreshNeteaseHot() }
                    }
                case .loaded:
                    songListCard(count: min(feed.neteaseHot.count, DiscoverSourceIDs.hotRowLimit)) { index in
                        let song = feed.neteaseHot[index]
                        Button {
                            play(Array(feed.neteaseHot.prefix(DiscoverSourceIDs.hotRowLimit)), at: index)
                        } label: {
                            DiscoverSongRow(song: song,
                                            reason: song.singer,
                                            showReason: false,
                                            rank: index + 1)
                        }
                        .buttonStyle(.press)
                    }
                }
            }
        }
    }






    private var biliSection: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.xs) {
                Text("Bilibili全站音乐榜")
                    .font(FontRole.sectionTitle)
                if let period = biliFeed.period {
                    Text("第\(period.period)期")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                }
                Spacer()
                NavigationLink("查看全部") { BiliChartHomeView() }
                    .font(.footnote)
                    .foregroundStyle(Tokens.Palette.vermilion)
            }
            .padding(.horizontal, Tokens.Spacing.pageMargin)

            songListCard(count: min(biliFeed.items.count, 21)) { index in


                Button {
                    playBili(at: index)
                } label: {
                    BiliChartMiniRow(item: biliFeed.items[index])
                }
                .buttonStyle(.press)
            }
        }
    }









    private func songListCard<Row: View>(count: Int,
                                         @ViewBuilder row: @escaping (Int) -> Row) -> some View {
        PagedRows(count: count, perPage: 3, content: row)
            .padding(.vertical, Tokens.Spacing.xxs)
            .padding(.horizontal, Tokens.Spacing.pageMargin)
    }

    private func retryBlock(_ message: String, retry: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
            StatusLine(kind: .error(message))
            Button("重试", action: retry)
                .font(.footnote)
                .foregroundStyle(Tokens.Palette.vermilion)
                .buttonStyle(.press)
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
    }





    private func playBili(at index: Int) {
        BiliChartPlayback.play(items: biliFeed.items,
                               startAt: index,
                               shuffle: false,
                               player: player,
                               router: router) { message in
            Haptics.refresh()
            flash(message)
        }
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



struct DiscoverSectionHeader: View {
    let title: String
    var meta: String?
    var actionTitle: String?
    var action: (() -> Void)?


    init(title: String, meta: String? = nil, actionTitle: String? = nil,
         action: (() -> Void)? = nil) {
        self.title = title
        self.meta = meta
        self.actionTitle = actionTitle
        self.action = action
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.xs) {
            Text(title)
                .font(FontRole.sectionTitle)
            if let meta {
                Text(meta)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.footnote)
                    .foregroundStyle(Tokens.Palette.vermilion)
                    .buttonStyle(.press)
            }
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
    }
}












struct NewReleaseCard: View {

    let release: KuwoPlaylist.Release
    let onPlay: () -> Void

    @ScaledMetric(relativeTo: .body) private var cardHeight: CGFloat = 100

    @State private var cover: UIImage?

    private var cardWidth: CGFloat { max(cardHeight * 3, 1) }
    private var panelWidth: CGFloat { max(cardWidth - cardHeight, 1) }

    var body: some View {
        Button(action: onPlay) {
            HStack(spacing: 0) {
                artwork
                panel
            }
            .frame(width: cardWidth, height: cardHeight)
            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous))
        }
        .buttonStyle(.pressSubtle)
        .task(id: release.id) {
            let loaded = await CoverImageCache.shared.image(for: release.song)
            guard !Task.isCancelled else { return }
            cover = loaded
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint("轻点播放，后面一排新歌会接着播")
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
                    Image(systemName: "music.note")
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
                Text("新单曲")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(.white.opacity(0.22))
                    )
                Spacer(minLength: 2)
                Text(release.song.name)
                    .font(FontRole.songTitle.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(release.song.singer.isEmpty ? "未知歌手" : release.song.singer)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)
                if !release.albumLine.isEmpty {
                    Text(release.albumLine)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                }
            }
            .padding(.leading, Tokens.Spacing.s)

            .padding(.trailing, Tokens.Spacing.xxl)
            .padding(.vertical, Tokens.Spacing.xs)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            Image(systemName: "play.fill")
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
            Color.black.opacity(0.72)
        }
    }

    private var accessibilityText: String {
        var parts = ["新单曲", release.song.name]
        if !release.song.singer.isEmpty { parts.append(release.song.singer) }
        if !release.albumLine.isEmpty { parts.append(release.albumLine) }
        if !release.releaseDate.isEmpty { parts.append(release.releaseDate) }
        return parts.joined(separator: "，")
    }
}


struct NewReleaseCardSkeleton: View {

    @ScaledMetric(relativeTo: .body) private var cardHeight: CGFloat = 100

    var body: some View {
        RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
            .fill(Color.primary.opacity(0.06))
            .frame(width: cardHeight * 3, height: cardHeight)
            .padding(.horizontal, Tokens.Spacing.pageMargin)
            .accessibilityHidden(true)
    }
}



struct DiscoverSongRow: View {
    let song: Song
    var reason: String

    var showReason: Bool

    var rank: Int?

    init(song: Song, reason: String, showReason: Bool, rank: Int? = nil) {
        self.song = song
        self.reason = reason
        self.showReason = showReason
        self.rank = rank
    }

    var body: some View {
        HStack(spacing: Tokens.Spacing.s) {
            if let rank {
                Text(String(format: "%02d", rank))
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(rank <= 3 ? Tokens.Palette.vermilion : Color.secondary)
                    .frame(width: 26, alignment: .trailing)
            }

            SongArtwork(song: song, size: 46, radius: Tokens.Radius.artworkSmall)

            VStack(alignment: .leading, spacing: 3) {
                Text(song.name)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    if showReason {
                        Text(reason)
                            .font(.caption)
                            .foregroundStyle(Tokens.Palette.vermilion)
                            .lineLimit(1)
                    }
                    Text(song.singer.isEmpty ? "未知歌手" : song.singer)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: Tokens.Spacing.xxs)

            Image(systemName: "play.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.tertiary)
        }
        .frame(minHeight: 56)


        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint("轻点播放")
    }

    private var accessibilityText: String {
        let prefix = rank.map { "第 \($0) 名，" } ?? ""
        let lead = showReason ? "\(reason)，" : ""
        return "\(prefix)\(song.name)，\(lead)\(song.singer)"
    }
}





struct PagedRows<Content: View>: View {

    let count: Int
    let perPage: Int
    let content: (Int) -> Content

    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = 60
    @State private var page = 0



    init(count: Int, perPage: Int, @ViewBuilder content: @escaping (Int) -> Content) {
        self.count = count
        self.perPage = perPage
        self.content = content
    }

    private var pageCount: Int { max(1, (count + perPage - 1) / perPage) }

    var body: some View {
        VStack(spacing: Tokens.Spacing.xxs) {
            TabView(selection: $page) {
                ForEach(0..<pageCount, id: \.self) { p in
                    VStack(spacing: 0) {
                        ForEach(0..<perPage, id: \.self) { i in
                            let index = p * perPage + i
                            Group {
                                if index < count {
                                    content(index)
                                } else {
                                    Color.clear
                                }
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        }
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                    .tag(p)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: rowHeight * CGFloat(perPage))

            if pageCount > 1 {
                pageDots
            }
        }
    }

    private var pageDots: some View {
        HStack(spacing: 5) {
            ForEach(0..<pageCount, id: \.self) { i in
                Capsule()
                    .fill(i == page ? Color.primary.opacity(0.55) : Color.primary.opacity(0.15))
                    .frame(width: i == page ? 14 : 5, height: 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, Tokens.Spacing.s)
        .padding(.bottom, 2)
        .animation(.easeInOut(duration: 0.2), value: page)
        .accessibilityHidden(true)
    }
}






struct RecentPlaysView: View {

    @Environment(LibraryStore.self) private var library
    @Environment(PlayerEngine.self) private var player
    @Environment(AppRouter.self) private var router

    @State private var locator = SongLocator()

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(Array(library.recentSongs.enumerated()), id: \.element.id) { _, song in
                    Button {
                        RowTapFlash.shared.flash(song.id)



                        let queue = library.recentSongs
                        RowTap.afterHighlight {
                            guard SongListPlay.play(queue, tapped: song, on: player) else { return }
                            router.showPlayer = true
                        }
                    } label: {
                        SongRow(song: song,
                                showsFavorite: true,
                                isFavorite: library.isFavorite(song),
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
                    .id(song.id)
                    .locatedFlash(active: locator.isHighlighted(song))
                }
                MiniPlayerSpacer()
            }
            .padding(.top, Tokens.Spacing.xs)
            .readableWidth()
        }
        .scrollIndicators(.hidden)
        .background(Tokens.Palette.paper.ignoresSafeArea())
        .navigationTitle("最近播放")
        .navigationBarTitleDisplayMode(.inline)
    }
}



extension Color {


    init(hex: UInt32) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
}
