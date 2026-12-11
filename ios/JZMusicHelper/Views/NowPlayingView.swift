import SwiftUI
import UIKit

























struct NowPlayingView: View {

    @Environment(PlayerEngine.self) private var player
    @Environment(LibraryStore.self) private var library
    @Environment(SettingsStore.self) private var settings
    @Environment(DownloadFlow.self) private var downloadFlow
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showSourceDetail = false
    @State private var showQueue = false
    @State private var showLyrics = false






    @State private var dragSeconds: Double?

    @State private var sheetOffset: CGFloat = 0








    @State private var coverImage: UIImage?




    @State private var artistTarget: KuwoArtist.Artist?
    @State private var openingArtist = false

    @State private var artistChoices: [ArtistChoice] = []
    @State private var showArtistChooser = false

    @State private var pendingArtistAfterChooser: KuwoArtist.Artist?

    @State private var pendingSearchAfterChooser: String?




    private static var screenWidth: Double {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let w = scenes.first?.screen.bounds.width, w > 0 { return Double(w) }
        return 393
    }

    private var shownFraction: Double {
        if let s = dragSeconds {
            guard player.duration > 0 else { return 0 }
            return min(max(s / player.duration, 0), 1)
        }
        return player.displayProgress
    }

    private var bufferedFraction: Double {
        guard player.duration > 0 else { return 0 }
        return min(max(player.bufferedTime / player.duration, 0), 1)
    }

    private var isFavorite: Bool {
        guard let song = player.currentSong else { return false }
        return library.isFavorite(song)
    }

    private var isDownloaded: Bool {
        guard let song = player.currentSong else { return false }
        return downloadFlow.isDownloaded(song)
    }



    var body: some View {
        page
            .offset(y: max(0, sheetOffset))
            .opacity(sheetOffset > 0 ? Double(max(0.35, 1 - sheetOffset / 700)) : 1)
            .sheet(isPresented: $showSourceDetail) {
                SourceDetailView().environment(player)
            }
            .sheet(isPresented: $showQueue) {
                PlayerQueueSheet().environment(player)
            }

            .sheet(isPresented: Binding(get: { downloadFlow.isPresented },
                                        set: { downloadFlow.isPresented = $0 }),
                   onDismiss: { downloadFlow.dismiss() }) {
                DownloadSheet()
                    .environment(downloadFlow)
                    .environment(settings)
                    .environment(player)
                    .environment(router)
            }

            .sheet(item: $artistTarget) { artist in
                NavigationStack {
                    ArtistDetailView(artist: artist)
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) {
                                Button("关闭") { artistTarget = nil }
                            }
                        }
                }
                .environment(player)
                .environment(library)
                .environment(settings)
                .environment(downloadFlow)
                .environment(router)
            }






            .sheet(isPresented: $showArtistChooser, onDismiss: openPendingArtist) {
                ZStack(alignment: .bottom) {
                    Color.clear
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture { showArtistChooser = false }
                    artistChooserCard
                }
                .presentationBackground(.clear)
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
            }
            .task {
                Haptics.prepare()
                if player.lyrics.isEmpty && !player.isLoadingLyrics {
                    player.reloadLyrics()
                }
            }

            .task(id: player.currentSong?.id) { await loadCover() }


            .onChange(of: player.currentSong?.id) { _, _ in
                dragSeconds = nil
            }
            .buttonStyle(.press)
    }


    private func loadCover() async {
        guard let song = player.currentSong else {
            coverImage = nil
            return
        }


        coverImage = nil
        let image = await CoverImageCache.shared.image(for: song)
        guard !Task.isCancelled else { return }
        guard player.currentSong?.id == song.id else { return }
        withAnimation(.easeOut(duration: 0.24)) { coverImage = image }
    }







    private var page: some View {
        canvas.simultaneousGesture(dismissDrag, including: showLyrics ? .none : .all)
    }

    private var canvas: some View {
        ZStack {


            backdrop.ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    if showLyrics { backToCover() }
                }

            GeometryReader { geo in

                let w = CGFloat(LayoutRules.playerWidth(available: Double(geo.size.width),
                                                        screen: Self.screenWidth))
                playerBody(width: w, height: geo.size.height)

                    .frame(width: w)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
    }

    private func playerBody(width w: CGFloat, height h: CGFloat) -> some View {


        let gap = CGFloat(LayoutRules.playerGap(availableHeight: Double(h)))
        let coverSide = CGFloat(LayoutRules.playerCoverSide(width: Double(w), height: Double(h)))

        return VStack(spacing: 0) {
            topBar(width: w)

            if showLyrics {

                lyricsStage(width: w)
                    .frame(maxHeight: .infinity)
                    .transition(.opacity)

                progressRow(width: w)
                    .padding(.top, Tokens.Spacing.xs)

                transportRow(width: w)
                    .padding(.top, Tokens.Spacing.xxs)
                    .padding(.bottom, Tokens.Spacing.xs)
            } else {
                Group {
                    Spacer(minLength: gap)
                    coverStage(width: w, side: coverSide)
                    Spacer(minLength: gap)
                    titleStage(width: w)
                    heartbeatStrip(width: w)
                        .padding(.top, Tokens.Spacing.xxs)
                    Spacer(minLength: gap)
                    quickRow(width: w)
                    Spacer(minLength: gap)
                    progressRow(width: w)
                    transportRow(width: w)
                        .padding(.top, Tokens.Spacing.xs)



                    if let error = player.errorText {
                        errorLine(width: w, text: error)
                            .padding(.top, Tokens.Spacing.xs)
                    }

                    Spacer(minLength: gap)
                }
                .transition(.opacity)
            }
        }
        .frame(width: w, height: h, alignment: .top)
    }





    private var dismissDrag: some Gesture {
        DragGesture(minimumDistance: CGFloat(PlayerDismissRules.minDragDistance))
            .onChanged { value in
                guard value.translation.height > 0 else { return }
                if abs(value.translation.height) > abs(value.translation.width) {
                    sheetOffset = value.translation.height
                }
            }
            .onEnded { value in
                let closing = PlayerDismissRules.shouldDismiss(
                    translation: Double(value.translation.height),
                    predicted: Double(value.predictedEndTranslation.height))
                if closing {
                    dismiss()
                } else {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                        sheetOffset = 0
                    }
                }
            }
    }



    private var backdrop: some View {
        ZStack {
            Color.black

            if let coverImage {
                Image(uiImage: coverImage)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 46)
                    .opacity(0.85)
            }
            LinearGradient(
                colors: [Color.black.opacity(0.30), Color.black.opacity(0.10), Color.black.opacity(0.82)],
                startPoint: .top, endPoint: .bottom)
        }
        .clipped()
    }



    private func topBar(width: CGFloat) -> some View {

        ZStack {
            Text(showLyrics ? "歌词" : "正在播放")
                .font(.footnote.weight(.medium))
                .tracking(2)
                .foregroundStyle(.white.opacity(0.65))
                .lineLimit(1)

            HStack(spacing: 0) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: Tokens.Spacing.minTapTarget, height: Tokens.Spacing.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityLabel("收起播放页")

                Spacer(minLength: 0)


                if showLyrics {
                    Button {
                        withAnimation(Tokens.Motion.panelSwap) { showLyrics = false }
                    } label: {
                        Text("封面")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.white.opacity(0.8))
                            .frame(width: Tokens.Spacing.minTapTarget, height: Tokens.Spacing.minTapTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                    .accessibilityLabel("回到封面")
                }

                moreMenu
                    .frame(width: Tokens.Spacing.minTapTarget, height: Tokens.Spacing.minTapTarget)
            }
        }
        .frame(width: width)
        .frame(minHeight: Tokens.Spacing.minTapTarget)
        .padding(.top, Tokens.Spacing.xxs)
    }

    private var moreMenu: some View {
        Menu {
            if showLyrics {
                Button {
                    withAnimation(Tokens.Motion.panelSwap) { showLyrics = false }
                } label: {
                    Label("回到封面", systemImage: "rectangle.portrait")
                }
                Divider()
            }
            Section("播放模式") {
                ForEach(PlayMode.allCases, id: \.self) { mode in
                    Button {
                        player.setMode(mode)
                    } label: {
                        Label(mode.displayName, systemImage: mode.symbolName)
                    }
                }
            }
            if player.mode == .heartbeat, player.currentSong != nil {
                Button(role: .destructive) {
                    player.dislikeCurrentSong()
                } label: {
                    Label("不感兴趣", systemImage: "hand.thumbsdown")
                }
            }
            Button {
                showSourceDetail = true
            } label: {
                Label("音源详情", systemImage: "antenna.radiowaves.left.and.right")
            }
            Button {
                showQueue = true
            } label: {
                Label("播放列表", systemImage: "list.bullet")
            }
            if let song = player.currentSong {
                Button {
                    downloadFlow.start(song: song, want: player.quality)
                } label: {
                    Label("下载…", systemImage: "arrow.down.circle")
                }
                ShareLink(item: SongShare.text(song: song, source: player.source)) {
                    Label("分享", systemImage: "square.and.arrow.up")
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: Tokens.Spacing.minTapTarget, height: Tokens.Spacing.minTapTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("更多")
    }



    private func coverStage(width: CGFloat, side: CGFloat) -> some View {
        VStack(spacing: Tokens.Spacing.xs) {
            Group {
                if let coverImage {
                    Image(uiImage: coverImage).resizable().scaledToFill()
                } else {
                    coverPlaceholder
                }
            }
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
            )
            .shadow(color: .black.opacity(0.45), radius: 26, y: 12)
            .contentShape(Rectangle())
            .onTapGesture(count: 2) {
                withAnimation(Tokens.Motion.panelSwap) { showLyrics = true }
            }
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel("专辑封面")
            .accessibilityHint("双击看全屏歌词")
            .accessibilityAction {
                withAnimation(Tokens.Motion.panelSwap) { showLyrics = true }
            }

            Text("双击封面看歌词")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.35))
        }
        .frame(width: width)
    }

    private var coverPlaceholder: some View {
        ZStack {
            LinearGradient(colors: [Color.white.opacity(0.14), Color.white.opacity(0.05)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: "music.note")
                .font(.largeTitle.weight(.light))
                .foregroundStyle(.white.opacity(0.6))
        }
    }














    private func openCurrentArtist() {
        guard let raw = player.currentSong?.singer,
              !raw.isEmpty, !openingArtist else { return }
        openingArtist = true
        let names = ArtistSearchRules.uniqueTapNames(raw)
        let songCover = player.currentSong?.picURL ?? ""
        Task { @MainActor in
            defer { openingArtist = false }
            guard !names.isEmpty else { return }

            if names.count == 1 {
                let row = await resolveArtist(name: names[0], index: 0, songCover: songCover)
                if row.artist.id.isEmpty {
                    searchForArtistName(ArtistSearchRules.simplifiedName(names[0]))
                } else {
                    artistTarget = row.artist
                }
                return
            }


            artistChoices = names.enumerated().map { index, name in
                ArtistChoice(id: "row-\(index)",
                             title: name,
                             artist: placeholderArtist(name),
                             pending: true)
            }
            showArtistChooser = true

            for (index, name) in names.enumerated() {
                guard showArtistChooser else { return }
                let row = await resolveArtist(name: name, index: index, songCover: songCover)
                guard showArtistChooser else { return }
                if let slot = artistChoices.firstIndex(where: { $0.id == row.id }) {
                    artistChoices[slot] = row
                }
            }




            let duplicates = ArtistSearchRules.duplicateArtistIndices(artistChoices.map { $0.artist.id })
            if !duplicates.isEmpty {
                artistChoices = artistChoices.enumerated()
                    .filter { !duplicates.contains($0.offset) }
                    .map { $0.element }
            }
        }
    }



    private func resolveArtist(name: String, index: Int, songCover: String) async -> ArtistChoice {
        let keyword = ArtistSearchRules.simplifiedName(name)
        if let found = try? await KuwoArtist.fetchArtistProfiles(keyword: keyword, limit: 10),
           let best = ArtistSearchRules.bestMatch(found, for: name) {

            var pic = best.picURL
            if pic.isEmpty { pic = await KuwoArtist.fetchArtistCoverURL(artistID: best.id) ?? "" }
            if pic.isEmpty { pic = songCover }
            let shown = KuwoArtist.Artist(
                id: best.id, name: best.name, alias: best.alias, picURL: pic,
                fans: best.fans, songCount: best.songCount, albumCount: best.albumCount)
            return ArtistChoice(id: "row-\(index)", title: best.name, artist: shown)
        }


        var pic = await KuwoArtist.fetchArtistSongCover(name: name) ?? ""
        if pic.isEmpty { pic = songCover }
        let shown = KuwoArtist.Artist(id: "", name: name, alias: "", picURL: pic,
                                      fans: 0, songCount: 0, albumCount: 0)
        return ArtistChoice(id: "row-\(index)", title: name, artist: shown)
    }

    private func placeholderArtist(_ name: String) -> KuwoArtist.Artist {
        KuwoArtist.Artist(id: "", name: name, alias: "", picURL: "",
                          fans: 0, songCount: 0, albumCount: 0)
    }






    private func searchForArtistName(_ keyword: String, scope: SearchScope = .artist) {
        artistTarget = nil
        router.suppressSearchFocus = true
        router.showPlayer = false
        router.tab = .discover


        router.lastArtistJump = AppRouter.ArtistJump(keyword: keyword, scope: scope, at: Date())
        router.pendingSearchScope = scope
        router.pendingSearch = keyword
    }






    private var artistChooserCard: some View {
        let rowHeight = CGFloat(ArtistChooserLayout.rowHeight)
        let rows = VStack(spacing: 0) {
            ForEach(artistChoices) { choice in
                Button {
                    chooseArtist(choice)
                } label: {
                    HStack(spacing: 14) {
                        artistAvatar(choice.artist, size: 52)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(choice.title)
                                .font(.body.weight(.medium))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text(chooserSubtitle(choice))
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.5))
                        }
                        Spacer(minLength: 8)
                        if choice.pending {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(.white.opacity(0.5))
                        } else {
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.3))
                        }
                    }
                    .padding(.horizontal, 18)
                    .frame(height: rowHeight)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressSubtle)
            }
        }


        let listHeight = CGFloat(ArtistChooserLayout.contentHeight(rows: artistChoices.count))
            - CGFloat(ArtistChooserLayout.verticalPadding)
        return Group {
            if ArtistChooserLayout.scrolls(rows: artistChoices.count) {
                ScrollView { rows }
                    .frame(height: listHeight)
                    .scrollIndicators(.hidden)
            } else {
                rows
            }
        }
        .padding(.vertical, 8)
        .background {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(white: 0.12))
                .overlay {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5)
                }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 24)
    }


    private func chooserSubtitle(_ choice: ArtistChoice) -> String {
        if choice.pending { return "…" }
        if choice.artist.id.isEmpty { return "未收录" }
        return choice.artist.songCount > 0 ? "\(choice.artist.songCount) 首" : "歌手"
    }





    private func artistAvatar(_ artist: KuwoArtist.Artist, size: CGFloat) -> some View {
        Group {
            if artist.picURL.isEmpty {
                ZStack {
                    Circle().fill(Color.white.opacity(0.10))
                    Text(artist.initial)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.9))
                }
                .frame(width: size, height: size)
            } else {
                RemoteArtwork(url: artist.picURL, size: size, circular: true)
            }
        }
    }


    private func chooseArtist(_ choice: ArtistChoice) {
        if choice.artist.id.isEmpty {
            pendingArtistAfterChooser = nil
            pendingSearchAfterChooser = ArtistSearchRules.simplifiedName(choice.title)
        } else {
            pendingArtistAfterChooser = choice.artist
            pendingSearchAfterChooser = nil
        }
        showArtistChooser = false
    }


    private func openPendingArtist() {
        if let artist = pendingArtistAfterChooser {
            pendingArtistAfterChooser = nil
            artistTarget = artist
            return
        }
        if let keyword = pendingSearchAfterChooser {
            pendingSearchAfterChooser = nil
            searchForArtistName(keyword)
        }
    }





    private func titleStage(width: CGFloat) -> some View {
        VStack(spacing: 5) {
            Text(player.currentSong?.name ?? "未在播放")
                .font(FontRole.playerTitle)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .accessibilityIdentifier("player-title")

            Button {
                openCurrentArtist()
            } label: {
                Text(player.currentSong?.singer ?? "")
                    .font(FontRole.playerArtist)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                    .opacity(openingArtist ? 0.55 : 1)
            }
            .buttonStyle(.press)
            .disabled((player.currentSong?.singer ?? "").isEmpty || openingArtist)
            .accessibilityIdentifier("player-artist")
            .accessibilityHint("查看这位歌手的歌曲")

            chipsRow(width: width)
                .padding(.top, 2)








        }
        .frame(width: width - Tokens.Spacing.xl * 2)
        .padding(.top, Tokens.Spacing.m)
    }











    @ViewBuilder
    private func heartbeatStrip(width: CGFloat) -> some View {
        if player.mode == .heartbeat {
            HStack(spacing: Tokens.Spacing.xxs + 2) {
                Image(systemName: "sparkles")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Tokens.Palette.vermilion)
                Text(player.heartbeatNotice
                     ?? (player.heartbeatReason.isEmpty ? "心动模式" : player.heartbeatReason))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)
                    .truncationMode(.tail)
                if player.isHeartbeatPlanning {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(.white.opacity(0.55))
                        .accessibilityLabel("正在选下一首")
                }
                Spacer(minLength: Tokens.Spacing.xxs)
                Button {
                    Haptics.trackChange()
                    player.dislikeCurrentSong()
                } label: {
                    Text("不感兴趣")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.white.opacity(0.62))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.white.opacity(0.10)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.press)
                .accessibilityLabel("不感兴趣")
                .accessibilityHint("减少这首歌和这位歌手的推荐，并跳到下一首")
            }
            .frame(width: width - Tokens.Spacing.xl * 2)
        }
    }






    private func chipsRow(width: CGFloat) -> some View {
        let contentWidth = max(80, width - Tokens.Spacing.xl * 2)
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Tokens.Spacing.xxs + 2) {
                ForEach(Array(factChips.enumerated()), id: \.offset) { _, chip in
                    Text(chip)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.white.opacity(0.78))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.white.opacity(0.10)))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5))
                        .lineLimit(1)
                }
            }
            .frame(minWidth: contentWidth)
            .frame(minHeight: 24)
        }
        .frame(width: contentWidth)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("音质 \(factChips.joined(separator: "，"))")
    }

    private var factChips: [String] {
        var out: [String] = []
        if let source = player.source {
            if !source.format.isEmpty { out.append(source.format.uppercased()) }
            if source.kbps > 0 { out.append("\(source.kbps) kbps") }


            if let tag = PlaybackQualityRules.originTag(source) {
                out.append(tag)
            } else if source.platform != .local {
                out.append(source.platform.shortName)
            }
        }



        let playingLocalFile = player.source.map {
            $0.backendName == "本地文件" || $0.backendName == "心动缓存"
        } ?? false
        if playingLocalFile {
            out.append("本地播放")
        } else {



            let actual = player.source?.kbps ?? 0
            if actual >= 296 {
                out.append("320k 档")
            } else if actual > 0 {
                out.append("实测 \(actual)k（目标 320k）")
            } else {
                out.append("音质待测")
            }
        }
        if isDownloaded { out.append("已下载") }
        return out
    }



    private func quickRow(width: CGFloat) -> some View {
        let margin = Tokens.Spacing.m
        let itemWidth = max(56, (width - margin * 2) / 4)
        return HStack(spacing: 0) {
            quickButton(icon: isFavorite ? "heart.fill" : "heart",
                        label: isFavorite ? "已收藏" : "收藏",
                        tint: isFavorite ? Tokens.Palette.vermilion : Color.white.opacity(0.82)) {
                guard let song = player.currentSong else { return }
                Haptics.favorite()
                withAnimation(Tokens.Motion.favorite) { library.toggleFavorite(song) }
            }
            .frame(width: itemWidth, height: 52)
            .accessibilityLabel(isFavorite ? "取消收藏" : "收藏")
            .accessibilityIdentifier("player-favorite")

            quickButton(icon: isDownloaded ? "arrow.down.circle.fill" : "arrow.down.circle",
                        label: isDownloaded ? "已下载" : "下载",
                        tint: .white.opacity(0.82)) {
                guard let song = player.currentSong else { return }
                downloadFlow.start(song: song, want: player.quality)
            }
            .frame(width: itemWidth, height: 52)
            .disabled(player.currentSong == nil)
            .opacity(player.currentSong == nil ? 0.35 : 1)
            .accessibilityLabel(isDownloaded ? "已下载，可重新下载" : "下载")

            quickButton(icon: showLyrics ? "text.alignleft" : "quote.bubble",
                        label: showLyrics ? "封面" : "歌词",
                        tint: .white.opacity(0.82)) {
                withAnimation(Tokens.Motion.panelSwap) { showLyrics.toggle() }
            }
            .frame(width: itemWidth, height: 52)
            .accessibilityLabel(showLyrics ? "回到封面" : "看歌词")

            quickButton(icon: "antenna.radiowaves.left.and.right",
                        label: "音源",
                        tint: .white.opacity(0.82)) {
                showSourceDetail = true
            }
            .frame(width: itemWidth, height: 52)
            .disabled(player.currentSong == nil)
            .opacity(player.currentSong == nil ? 0.35 : 1)
            .accessibilityLabel("音源详情")
        }
        .frame(width: width)
    }

    private func quickButton(icon: String, label: String, tint: Color,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(tint)


                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: icon)
                Text(label)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.58))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, minHeight: Tokens.Spacing.minTapTarget)
            .contentShape(Rectangle())
            .animation(.snappy, value: icon)
        }
        .buttonStyle(.press)
    }



    private func progressRow(width: CGFloat) -> some View {
        let barWidth = max(80, width - Tokens.Spacing.l * 2)
        return VStack(spacing: 2) {
            progressBar(width: barWidth)

            HStack(spacing: 0) {
                Text(Self.timeText(currentShownTime))
                Spacer(minLength: 0)
                Text(player.hasVerifiedDuration
                     ? "-" + Self.timeText(remainingShownTime)
                     : "--:--")
            }
            .font(.caption)
            .monospacedDigit()
            .foregroundStyle(.white.opacity(0.55))
            .frame(width: barWidth)
        }
        .frame(width: width)
        .accessibilityElement()
        .accessibilityLabel("播放进度")
        .accessibilityValue("\(Self.timeText(player.displayTime)) / \(Self.timeText(player.duration))")
        .accessibilityAdjustableAction { direction in
            guard player.duration > 0 else { return }
            let step = 5.0
            let target = direction == .increment ? player.displayTime + step : player.displayTime - step
            player.seek(toSeconds: target)
        }
    }

    private var currentShownTime: Double {
        if let s = dragSeconds { return s }
        return player.displayTime
    }

    private var remainingShownTime: Double {

        guard player.hasVerifiedDuration else { return 0 }
        return max(0, player.duration - currentShownTime)
    }

    private func progressBar(width: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            Capsule()
                .fill(Color.white.opacity(0.20))
                .frame(width: width, height: 4)
            Capsule()
                .fill(Color.white.opacity(0.34))
                .frame(width: max(0, width * bufferedFraction), height: 4)
            Capsule()
                .fill(Color.white)
                .frame(width: max(0, width * shownFraction), height: 4)
            Circle()
                .fill(Color.white)
                .frame(width: 12, height: 12)
                .offset(x: max(0, min(width - 12, width * shownFraction - 6)))
        }
        .frame(width: width, height: 22, alignment: .leading)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in

                    guard player.duration > 0 else { return }
                    let f = min(max(value.location.x / max(width, 1), 0), 1)
                    dragSeconds = f * player.duration
                }
                .onEnded { value in



                    guard player.duration > 0 else { dragSeconds = nil; return }
                    let f = min(max(value.location.x / max(width, 1), 0), 1)
                    player.seek(toSeconds: f * player.duration)
                    dragSeconds = nil
                }
        )
    }



    private func transportRow(width: CGFloat) -> some View {
        let margin = Tokens.Spacing.s
        let sideWidth = max(52, (width - margin * 2 - 64) / 4)
        return HStack(spacing: 0) {
            modeButton
                .frame(width: sideWidth, height: 56)

            transportButton(icon: "backward.fill", label: "上一首") {
                player.previousTrack()
                Haptics.trackChange()
            }
            .accessibilityIdentifier("player-prev")
            .frame(width: sideWidth, height: 56)

            playButton
                .frame(width: 64, height: 64)

            transportButton(icon: "forward.fill", label: "下一首") {
                // 变异对照（只在本分支，不进 main）：让「下一首」点了不换歌，
                // 用来证明模拟器走查真的能抓住「按钮失效」这类用户可见 bug。
                Haptics.trackChange()
            }
            .accessibilityIdentifier("player-next")
            .frame(width: sideWidth, height: 56)

            queueButton
                .frame(width: sideWidth, height: 56)
        }
        .frame(width: width)
    }

    private var modeButton: some View {
        Button {
            player.cycleMode()
            Haptics.trackChange()
        } label: {
            VStack(spacing: 3) {
                Image(systemName: player.mode.symbolName)
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.85))
                    .contentTransition(.symbolEffect(.replace))
                Text(player.mode.displayName)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.58))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: Tokens.Spacing.minTapTarget)
            .contentShape(Rectangle())
            .animation(.snappy, value: player.mode)
        }
        .buttonStyle(.press)
        .accessibilityLabel("播放模式，当前\(player.mode.displayName)")
        .accessibilityHint("轻点切换")
    }

    private var queueButton: some View {
        Button {
            showQueue = true
        } label: {
            VStack(spacing: 3) {
                Image(systemName: "list.bullet")
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.85))
                Text("播放列表")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.58))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: Tokens.Spacing.minTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel("播放列表")
    }

    private func transportButton(icon: String, label: String,
                                 action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.title2.weight(.medium))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: Tokens.Spacing.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(label)
    }

    private var playButton: some View {
        Button {
            player.toggle()
            Haptics.playbackToggle()
        } label: {
            ZStack {
                Circle().fill(Color.white)
                if player.isResolving {
                    ProgressView().tint(.black)
                } else {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.black)
                        .contentTransition(.symbolEffect(.replace))
                }
            }
            .frame(width: 64, height: 64)
            .contentShape(Circle())
            .animation(.snappy, value: player.isPlaying)
        }
        .buttonStyle(.press)
        .accessibilityLabel(player.isPlaying ? "暂停" : "播放")
        .accessibilityIdentifier("player-playpause")
        .disabled(player.isResolving)
    }






    private func errorLine(width: CGFloat, text: String) -> some View {
        HStack(spacing: Tokens.Spacing.xxs + 2) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.caption2)
            Text(text)
                .font(.caption2)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 0)
        }
        .foregroundStyle(Color.orange)
        .frame(width: max(80, width - Tokens.Spacing.l * 2))
        .accessibilityElement(children: .combine)
    }



    private func lyricsStage(width: CGFloat) -> some View {
        VStack(spacing: 0) {
            lyricsHeader(width: width)
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { backToCover() }

            offsetRow(width: width)
                .padding(.top, Tokens.Spacing.xxs)

            if player.lyrics.isEmpty {
                lyricsEmpty(width: width)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { backToCover() }
            } else {
                LyricsPane(width: width, onDoubleTap: { backToCover() })
                    .padding(.top, Tokens.Spacing.xs)
            }
        }
        .frame(width: width)
        .padding(.top, Tokens.Spacing.xxs)
    }


    private func backToCover() {
        withAnimation(Tokens.Motion.panelSwap) { showLyrics = false }
    }


    private func lyricsHeader(width: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.xs) {
            Text(player.currentSong?.name ?? "歌词")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(1)

            Text(lyricsMeta)
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.45))
                .lineLimit(1)

            Spacer(minLength: 0)

            if !player.lyrics.isEmpty {
                Text(offsetLabel)
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
            }
        }
        .frame(width: max(80, width - Tokens.Spacing.m * 2))
    }






    private func offsetRow(width: CGFloat) -> some View {
        let songID = player.currentSong?.id
        return HStack(spacing: Tokens.Spacing.xs) {
            offsetPill(title: "慢一点") {
                settings.adjustOffset(byMs: -LyricOffsetRules.stepMs, forSong: songID)
            }
            offsetPill(title: "归零") {
                settings.resetOffset(forSong: songID)
            }
            offsetPill(title: "快一点") {
                settings.adjustOffset(byMs: LyricOffsetRules.stepMs, forSong: songID)
            }
        }
        .frame(width: max(80, width - Tokens.Spacing.m * 2))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("歌词时间微调（只作用当前这首歌）")
    }

    private func offsetPill(title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.82))
                .frame(maxWidth: .infinity, minHeight: 30)
                .background(Capsule().fill(Color.white.opacity(0.10)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5))
        }
        .buttonStyle(.press)
    }

    private var offsetLabel: String {
        let v = player.lyricOffsetMs
        if v == 0 { return "对齐" }
        let seconds = Double(abs(v)) / 1000
        return (v > 0 ? "+" : "−") + String(format: "%.1fs", seconds)
    }

    private var lyricsMeta: String {
        if player.isLoadingLyrics { return "正在取歌词…" }
        guard !player.lyrics.isEmpty else { return "还没取到歌词" }
        let word = player.lyrics.first?.hasWordTiming == true ? " · 逐字" : ""
        return "\(player.lyrics.count) 行 · \(player.lyricsSource)\(word)"
    }



    private func lyricsEmpty(width: CGFloat) -> some View {
        VStack(spacing: Tokens.Spacing.xs) {
            if player.isLoadingLyrics {
                ProgressView().tint(.white)
                Text("正在取歌词…")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.6))
            } else {
                Image(systemName: "quote.bubble")
                    .font(.title3.weight(.light))
                    .foregroundStyle(.white.opacity(0.5))
                Text("这首歌还没取到歌词")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
                if !player.lyricsFailure.isEmpty {
                    Text(player.lyricsFailure)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.45))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, Tokens.Spacing.l)
                }
                Button("重试") { player.reloadLyrics() }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .buttonStyle(.press)
            }
        }
        .frame(width: max(80, width - Tokens.Spacing.m * 2))
        .frame(maxHeight: .infinity)
    }



    static func timeText(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0:00" }
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}










private struct LyricsPane: View {

    @Environment(PlayerEngine.self) private var player
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let width: CGFloat

    var onDoubleTap: () -> Void = {}


    @State private var browsing = false

    @State private var lastInteraction = Date.distantPast

    @State private var lastScrollEnd = Date.distantPast

    @State private var resumeTask: Task<Void, Never>?

    @State private var lastCenteredIndex = -1

    @State private var settleTask: Task<Void, Never>?

    var body: some View {
        ScrollViewReader { proxy in
            ZStack(alignment: .bottom) {
                scrollView(proxy: proxy)

                if browsing {
                    returnButton(proxy: proxy)
                        .padding(.bottom, Tokens.Spacing.s)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .animation(.easeInOut(duration: 0.2), value: browsing)
        }
        .onDisappear {
            resumeTask?.cancel()
            resumeTask = nil
            settleTask?.cancel()
            settleTask = nil
        }
        .onChange(of: player.currentSong?.id) { _, _ in
            browsing = false
            lastInteraction = Date.distantPast
            lastScrollEnd = Date.distantPast
            resumeTask?.cancel()
            resumeTask = nil
            settleTask?.cancel()
            settleTask = nil
            lastCenteredIndex = -1
        }
    }



    private func scrollView(proxy: ScrollViewProxy) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(spacing: Tokens.Spacing.m) {
                ForEach(Array(player.lyrics.enumerated()), id: \.offset) { index, line in
                    LyricLineRow(index: index,
                                 line: line,
                                 isCurrent: index == player.lyricIndex,
                                 onTap: { tapLine(index) })
                        .id(index)
                }
            }
            .frame(width: max(80, width - Tokens.Spacing.l * 2))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 160)


            .background(
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { onDoubleTap() }
            )
        }
        .frame(width: width)
        .mask(lyricsFade)
        .simultaneousGesture(browseGesture(proxy: proxy))


        .onChange(of: player.lyricScrollIndex) { _, idx in
            guard idx >= 0, !browsing else { return }
            scroll(proxy: proxy, to: idx, animated: true)
        }








        .onChange(of: player.seekNonce) { _, _ in
            browsing = false
            resumeTask?.cancel()
            resumeTask = nil
            lastInteraction = Date()
            let idx = player.lyricScrollIndex >= 0 ? player.lyricScrollIndex : player.lyricIndex
            guard idx >= 0 else { return }
            pinLine(proxy: proxy, to: idx)
        }
        .onAppear {
            let idx = player.lyricScrollIndex >= 0 ? player.lyricScrollIndex : player.lyricIndex
            guard idx >= 0 else { return }

            DispatchQueue.main.async {
                proxy.scrollTo(idx, anchor: .center)
            }
        }
    }


    private var lyricsFade: some View {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0),
                .init(color: .black, location: 0.10),
                .init(color: .black, location: 0.90),
                .init(color: .clear, location: 1),
            ],
            startPoint: .top, endPoint: .bottom)
    }




    private func browseGesture(proxy: ScrollViewProxy) -> some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { _ in
                lastInteraction = Date()
                if !browsing { browsing = true }
                resumeTask?.cancel()
                resumeTask = nil
            }
            .onEnded { _ in
                lastInteraction = Date()
                lastScrollEnd = Date()
                scheduleResume(proxy: proxy)
            }
    }


    private func scheduleResume(proxy: ScrollViewProxy) {
        resumeTask?.cancel()
        resumeTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(LyricsUXRules.dwellSeconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            let idle = Date().timeIntervalSince(lastInteraction)
            guard LyricsUXRules.shouldResumeFollowing(secondsSinceInteraction: idle) else {
                scheduleResume(proxy: proxy)
                return
            }
            browsing = false
            if player.lyricIndex >= 0 {
                scroll(proxy: proxy, to: player.lyricIndex, animated: true)
            }
        }
    }


    private func tapLine(_ index: Int) {

        let sinceScroll = Date().timeIntervalSince(lastScrollEnd)
        guard !LyricsUXRules.isTapCoolingDown(secondsSinceScrollEnd: sinceScroll) else { return }
        guard player.duration > 0 else { return }
        Haptics.lyricSeek()
        resumeTask?.cancel()
        resumeTask = nil
        browsing = false
        lastInteraction = Date()
        lastScrollEnd = Date.distantPast
        player.seek(toLyricLine: index)
    }

    private func returnButton(proxy: ScrollViewProxy) -> some View {
        Button {
            resumeTask?.cancel()
            resumeTask = nil
            browsing = false
            if player.lyricIndex >= 0 {
                scroll(proxy: proxy, to: player.lyricIndex, animated: true)
            }
        } label: {
            Label("回到当前", systemImage: "arrow.down.to.line.compact")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, Tokens.Spacing.s)
                .padding(.vertical, Tokens.Spacing.xxs + 2)
                .background(Capsule().fill(Color.black.opacity(0.55)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5))
        }
        .buttonStyle(.press)
        .accessibilityLabel("回到正在唱的一句")
    }







    private func scroll(proxy: ScrollViewProxy, to index: Int, animated: Bool,
                        force: Bool = false) {
        let far = force || abs(index - lastCenteredIndex) > 3
        if far {
            pinLine(proxy: proxy, to: index)
            return
        }
        lastCenteredIndex = index
        if animated && !reduceMotion {
            withAnimation(Tokens.Motion.lyricAdvance) {
                proxy.scrollTo(index, anchor: .center)
            }
        } else {
            proxy.scrollTo(index, anchor: .center)
        }
    }








    private func pinLine(proxy: ScrollViewProxy, to index: Int) {
        lastCenteredIndex = index
        settleTask?.cancel()
        settleTask = Task { @MainActor in
            for delayMs in [0, 40, 140, 320] {
                if delayMs > 0 {
                    try? await Task.sleep(nanoseconds: UInt64(delayMs) * 1_000_000)
                }
                if Task.isCancelled || browsing { return }
                proxy.scrollTo(index, anchor: .center)
            }
        }
    }
}





private struct LyricLineRow: View {

    @Environment(PlayerEngine.self) private var player
    @Environment(SettingsStore.self) private var settings

    let index: Int
    let line: LyricLine
    let isCurrent: Bool
    let onTap: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)



            Button {

                RowTapFlash.shared.flash("lyric-\(index)")
                onTap()
            } label: {
                textContent
                    .multilineTextAlignment(.center)
            }
            .buttonStyle(.plain)
            .tapFlashRow("lyric-\(index)")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(line.text)
            .accessibilityValue(isCurrent ? "第 \(index + 1) 行，共 \(player.lyrics.count) 行" : "")
            .accessibilityHint("跳到这一句")
            Spacer(minLength: 0)
        }
        .padding(.vertical, Tokens.Spacing.xxs)
    }

    @ViewBuilder
    private var textContent: some View {
        if isCurrent {



            if line.hasWordTiming {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !player.isPlaying)) { _ in
                    Text(currentLineString())
                        .font(currentLineFont)
                        .lineSpacing(3)
                }
            } else {
                Text(line.text)
                    .font(currentLineFont)
                    .lineSpacing(3)
                    .foregroundStyle(.white)
            }
        } else {
            Text(line.text)
                .font(FontRole.lyricOther)
                .lineSpacing(3)
                .foregroundStyle(Color.white.opacity(0.45))
        }
    }

    private var currentLineFont: Font {
        switch settings.lyricFontScale {
        case .system: return FontRole.lyricCurrent
        case .large: return .title.weight(.bold)
        case .extraLarge: return .largeTitle.weight(.bold)
        }
    }


    private func currentLineString() -> AttributedString {
        guard line.hasWordTiming else {
            var whole = AttributedString(line.text)
            whole.foregroundColor = .white
            return whole
        }

        let nowMs = player.lyricPositionMs
        let unsung = Color.white.opacity(0.45)
        var result = AttributedString()
        for word in line.words {
            let progress = min(max(Double(nowMs - word.startMs) / 140.0, 0), 1)
            var piece = AttributedString(word.text)
            piece.foregroundColor = mixColor(unsung, .white, progress)
            result.append(piece)
        }
        return result
    }
}


private func mixColor(_ from: Color, _ to: Color, _ t: Double) -> Color {
    var fr: CGFloat = 0, fg: CGFloat = 0, fb: CGFloat = 0, fa: CGFloat = 0
    var tr: CGFloat = 0, tg: CGFloat = 0, tb: CGFloat = 0, ta: CGFloat = 0
    guard UIColor(from).getRed(&fr, green: &fg, blue: &fb, alpha: &fa),
          UIColor(to).getRed(&tr, green: &tg, blue: &tb, alpha: &ta) else {
        return to
    }
    let k = CGFloat(min(max(t, 0), 1))
    return Color(uiColor: UIColor(
        red: fr + (tr - fr) * k,
        green: fg + (tg - fg) * k,
        blue: fb + (tb - fb) * k,
        alpha: fa + (ta - fa) * k
    ))
}











struct PlayerQueueSheet: View {

    @Environment(PlayerEngine.self) private var player
    @Environment(\.dismiss) private var dismiss

    @State private var positioned = false

    var body: some View {
        VStack(spacing: 0) {
            header


            if player.mode == .heartbeat, !player.heartbeatUpcoming.isEmpty {
                upcomingSection
            }

            if player.queue.isEmpty {
                emptyState
            } else {



                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: Tokens.Spacing.xxs) {
                            ForEach(Array(player.queue.enumerated()), id: \.offset) { index, song in
                                row(index: index, song: song)
                                    .id(index)
                            }
                            Color.clear.frame(height: Tokens.Spacing.m)
                        }
                        .padding(.horizontal, Tokens.Spacing.xs)
                    }
                    .scrollIndicators(.hidden)
                    .opacity(positioned ? 1 : 0)
                    .onAppear { position(proxy) }
                }
            }
        }
        .background(Tokens.Palette.paper)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Tokens.Palette.paper)
    }





    private func position(_ proxy: ScrollViewProxy) {
        guard player.queue.indices.contains(player.index) else {
            positioned = true
            return
        }
        let target = player.index
        DispatchQueue.main.async {
            proxy.scrollTo(target, anchor: .center)

            withAnimation(.easeOut(duration: 0.12)) { positioned = true }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: Tokens.Spacing.s) {
            VStack(alignment: .leading, spacing: 3) {
                Text("播放列表")
                    .font(.title3.weight(.bold))
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.primary.opacity(0.08)))
                    .contentShape(Circle())
            }
            .buttonStyle(.press)
            .accessibilityLabel("关闭播放列表")
        }
        .padding(.horizontal, Tokens.Spacing.m)
        .padding(.top, Tokens.Spacing.xs)
        .padding(.bottom, Tokens.Spacing.s)
    }


    private var subtitle: String {
        var parts: [String] = ["\(player.queue.count) 首"]
        parts.append(player.mode.displayName)
        let total = player.queue.reduce(0.0) { $0 + max($1.duration, 0) }
        if total > 0 {
            parts.append("约 \(Int((total / 60).rounded())) 分钟")
        }
        return parts.joined(separator: " · ")
    }




    private var upcomingSection: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.xxs) {
            Text("即将播放 · 心动模式")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, Tokens.Spacing.m)

            ForEach(player.heartbeatUpcoming, id: \.song.id) { pick in
                HStack(spacing: Tokens.Spacing.s) {
                    SongArtwork(song: pick.song, size: 36, radius: Tokens.Radius.artworkSmall)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(pick.song.name)
                            .font(.subheadline)
                            .lineLimit(1)
                        Text(pick.reason)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: Tokens.Spacing.xs)

                    Button {
                        player.playUpcoming(id: pick.song.id)
                        dismiss()
                    } label: {
                        Image(systemName: "play.fill")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Tokens.Palette.vermilion)
                            .frame(width: Tokens.Spacing.minTapTarget,
                                   height: Tokens.Spacing.minTapTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                    .accessibilityLabel("现在播放 \(pick.song.name)")

                    Button {
                        Haptics.trackChange()
                        player.heartbeat.dislike(pick.song)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: Tokens.Spacing.minTapTarget,
                                   height: Tokens.Spacing.minTapTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                    .accessibilityLabel("不感兴趣：\(pick.song.name)")
                }
                .padding(.horizontal, Tokens.Spacing.m)
                .padding(.vertical, 2)
            }
        }
        .padding(.bottom, Tokens.Spacing.xs)
    }



    private func row(index: Int, song: Song) -> some View {
        let isCurrent = index == player.index
        return Button {
            RowTapFlash.shared.flash(song.id)
            player.jump(to: index)
            dismiss()
        } label: {
            HStack(spacing: Tokens.Spacing.s) {

                Group {
                    if isCurrent {
                        if player.isPlaying {
                            QueuePlayingBars(color: Tokens.Palette.vermilion)
                        } else {
                            Image(systemName: "pause.fill")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Tokens.Palette.vermilion)
                        }
                    } else {
                        Text("\(index + 1)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.tertiary)
                    }
                }
                .frame(width: 20)

                SongArtwork(song: song, size: 44, radius: Tokens.Radius.artworkSmall)

                VStack(alignment: .leading, spacing: 3) {
                    Text(song.name)
                        .font(.subheadline.weight(isCurrent ? .semibold : .regular))
                        .foregroundStyle(isCurrent ? Tokens.Palette.vermilion : Color.primary)
                        .lineLimit(1)
                    Text(song.singer.isEmpty ? "未知歌手" : song.singer)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: Tokens.Spacing.xs)

                if isCurrent {
                    Text(player.isPlaying ? "正在播放" : "已暂停")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Tokens.Palette.vermilion)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Tokens.Palette.vermilion.opacity(0.14)))
                } else {
                    Text(song.durationText)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, Tokens.Spacing.xs)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .tapFlashRow(song.id)
        .accessibilityLabel("\(index + 1) \(song.name)，\(song.singer)")
        .accessibilityHint(isCurrent ? "正在播放" : "轻点跳到这里")
    }



    private var emptyState: some View {
        VStack(spacing: Tokens.Spacing.xs) {
            Image(systemName: "music.note.list")
                .font(.title2.weight(.light))
                .foregroundStyle(.tertiary)
            Text("播放列表是空的")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}






private struct QueuePlayingBars: View {

    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animate = false


    private let heights: [CGFloat] = [7, 13, 9]

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<3, id: \.self) { i in
                Capsule()
                    .fill(color)
                    .frame(width: 2.5, height: heights[i])
                    .scaleEffect(y: reduceMotion ? 1 : (animate ? 1 : 0.45), anchor: .bottom)
                    .animation(reduceMotion ? nil
                               : .easeInOut(duration: 0.42 + Double(i) * 0.08)
                                   .repeatForever(autoreverses: true)
                                   .delay(Double(i) * 0.1),
                               value: animate)
            }
        }
        .frame(width: 16, height: 14, alignment: .bottom)
        .onAppear { animate = true }
        .accessibilityHidden(true)
    }
}


private struct ArtistChoice: Identifiable {
    let id: String
    let title: String
    let artist: KuwoArtist.Artist

    var pending: Bool = false
}
