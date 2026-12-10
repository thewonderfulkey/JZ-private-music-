import SwiftUI
import UIKit

// MARK: - 播放页（第五轮：间距 / 标签居中 / 全屏歌词 / 歌词手感）
//
// 第三轮的惨痛教训（老板第四轮录屏）：
//   **整页横向溢出**——`GeometryReader` 里的宽度被撑到比屏幕还宽，于是所有"靠 Spacer 顶到两头"的
//   元素都被推到屏幕外面：左右上角的收起/更多按钮、歌名歌手、进度条两端的时间、
//   播放模式（顺序播放）与下载、底部状态行，全都看不见。所以这一版**每一行都显式钉宽度**
//   （`LayoutRules.playerWidth`），不再有任何"让 Spacer 自己顶"的写法。
//
// 第五轮老板截屏（对照 APK 播放页）暴露的四个问题，都在这一个文件里：
//   ① 封面和播放栏中间一大段空白 + 歌名下面的音质标签没居中
//      → 空白不是封面太小，是标题与功能键之间那个**没有上限的 `Spacer()`** 把富余高度全吞了；
//        现在换成 `LayoutRules.playerGap(availableHeight:)` 给出的有上限留白（~50-64pt），
//        多出来的高度落到状态行下面（与参考截屏一致）。
//        标签行原来是 `ScrollView` 里的 `HStack`，天然靠左；现在给内容一个 `minWidth` 把它居中。
//   ④ 双击封面只弹一个"小框歌词" → 歌词改成**整页层**：去掉卡片底/描边/左右边距，
//      直接铺满顶栏下方到进度条之间（歌词模式下连功能键行与状态行都收起来）。
//   ⑤ 滑歌词后"还没来得及点就弹回当前行" → `LyricsPane` 记一次滑动/点击的时间，
//      停够 `LyricsUXRules.dwellSeconds`（4 秒）才回当前行；期间底部给一个「回到当前」。
//   ⑥ 没点歌词也算点了、判定范围太宽 → 命中区只认**字本身**（不再整行铺满），
//      并且滑动结束后 0.35 秒内的触摸只当"刹车"，不跳歌。
//   ⑦ 在歌词页上下滑会被当成"下拽收起播放页" → 整页下拽手势只在**封面模式**挂上。
//
// 版式（封面模式）：顶栏 → 居中大封面 → 歌名/歌手/音质标签 → 有上限留白 →
//   四个功能键 → 进度条+两端时间 → 五个播放键 → 底部状态行。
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
    /// 拖动中的**绝对秒数**（2026-11-24）。
    ///
    /// 老板：「用绝对秒数去跳，不要用什么百分比相乘」。
    /// 以前存的是百分比，松手时再乘一次总长 —— 如果这中间总长被换掉（歌单时长 → 文件时长），
    /// 同一根手指就被两把尺子算了两遍，落点和屏幕差几十秒。现在拖动算出来的秒数**既用于显示、
    /// 也用于跳转**，只算一次。
    @State private var dragSeconds: Double?
    /// 收起播放页的下拽距离
    @State private var sheetOffset: CGFloat = 0

    /// 当前封面图（封面卡与背景模糊共用同一张）。
    ///
    /// r65 反馈 ①：列表里明明有封面，播放页却是空占位——因为以前播放页只读 `song.picURL`，
    /// 而网易/酷我大量歌曲这个字段是空的，列表是靠 `CoverResolver` 兜底才有图。
    /// 现在播放页也走 `CoverImageCache.image(for:)` 同一条链。
    /// r65 反馈 ④（切封面/歌词黑一下）：图存在**页面级状态**里，两个模式的切换不会重建加载，
    /// 所以不会再闪回黑色。
    @State private var coverImage: UIImage?

    /// 2026-12-05（老板）：点播放页的歌手 → 打开"歌手大全"里这位歌手的页。
    /// 播放页是盖在根视图上的全屏模态，没法往发现页的导航栈里 push，
    /// 所以用 sheet 挂同一个 `ArtistDetailView`（内容与"发现 → 歌手 → 点进去"一致）。
    @State private var artistTarget: KuwoArtist.Artist?
    @State private var openingArtist = false
    /// 合唱（≥2 位歌手）时让用户选"到底找谁"，不默认取第一个
    @State private var artistChoices: [ArtistChoice] = []
    @State private var showArtistChooser = false
    /// 选完先记下来，等选人 sheet 关掉再打开歌手页（两个 sheet 不能同时弹）
    @State private var pendingArtistAfterChooser: KuwoArtist.Artist?
    /// 选的是"酷我没收录"的那位：关掉卡片后拿这个名字去搜索（不进歌手大全）
    @State private var pendingSearchAfterChooser: String?

    // MARK: 尺寸

    /// 屏幕宽（只用来给"外层给到多宽"做上限，不参与任何布局计算）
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

    // MARK: 主体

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
            // 音质选择必须挂在播放页自己身上：播放页是盖在根视图上的模态，根视图弹不出 sheet
            .sheet(isPresented: Binding(get: { downloadFlow.isPresented },
                                        set: { downloadFlow.isPresented = $0 }),
                   onDismiss: { downloadFlow.dismiss() }) {
                DownloadSheet()
                    .environment(downloadFlow)
                    .environment(settings)
                    .environment(player)
                    .environment(router)
            }
            // 2026-12-05（老板）：点歌手 → 歌手页（复用"歌手大全"的 ArtistDetailView）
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
            // 合唱选人：全屏透明 sheet + 底部卡片。点卡外面 / 下滑都能关，布局仍由系统管。
            //
            // 2026-12-05 第二次（老板）：上一版在这层铺了 `Color.black.opacity(0.45)`，
            // 它跟 sheet 一样大（几乎全屏），所以看着像"一扇非常大、还很透的窗"。
            // 现在这层只负责"点外面关"（完全透明），压暗交给系统自带那层——
            // 于是屏幕上只剩底部那张小卡，那块"大窗"的边界也就不存在了。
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
            // 封面：换歌才重新取（同一个 song.id 不重跑，切封面/歌词也不会重取 → 不闪黑）
            .task(id: player.currentSong?.id) { await loadCover() }
            // 切歌时只清掉拖动中的进度；歌词模式**保留**——
            // 列表循环自动播下一首时，老板正看着歌词，不该被弹回封面。
            .onChange(of: player.currentSong?.id) { _, _ in
                dragSeconds = nil
            }
            .buttonStyle(.press)
    }

    /// 取封面（本地已下载的图 → picURL / CoverResolver 兜底 → 加载失败再兜底一次）
    private func loadCover() async {
        guard let song = player.currentSong else {
            coverImage = nil
            return
        }
        // 2026-12-10（老板录屏）：切歌后封面还挂着**上一首**的图，被当成"没换封面"。
        // 换歌的当下先清掉，宁可短暂占位，也不显示错的封面。
        coverImage = nil
        let image = await CoverImageCache.shared.image(for: song)
        guard !Task.isCancelled else { return }
        guard player.currentSong?.id == song.id else { return }
        withAnimation(.easeOut(duration: 0.24)) { coverImage = image }
    }

    /// 歌词模式下**不挂**整页下拽手势（老板反馈 ⑦：在歌词页上下滑只是想快进/后退，
    /// 结果播放页被收起来了）。收起播放页仍然有左上角 chevron。
    ///
    /// r65：这里不再用 `if/else` 分两个分支——两个分支会让 SwiftUI 把整棵 `canvas` 重建，
    /// 背景那张封面图跟着重加载，于是切封面/歌词时先黑一下（老板反馈 ④）。
    /// 现在永远只有一棵 `canvas`，用手势掩码关掉歌词模式下的下拽。
    private var page: some View {
        canvas.simultaneousGesture(dismissDrag, including: showLyrics ? .none : .all)
    }

    private var canvas: some View {
        ZStack {
            // 背景兼"回封面"的落点：r65 反馈 ⑤——双击**非歌词区域**（背景 / 空白处）也要能回封面。
            // 放在最底层，歌词行与各个按钮在上面，点到它们时不会穿透到这里。
            backdrop.ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    if showLyrics { backToCover() }
                }

            GeometryReader { geo in
                // 先把宽度钉到屏幕上（外层给多宽都不认），后面每一行都按这个 w 排
                let w = CGFloat(LayoutRules.playerWidth(available: Double(geo.size.width),
                                                        screen: Self.screenWidth))
                playerBody(width: w, height: geo.size.height)
                    // 关键：整块内容先钉到 w 宽，再居中。外层就算给到 1200pt 也穿不出去。
                    .frame(width: w)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
    }

    private func playerBody(width w: CGFloat, height h: CGFloat) -> some View {
        // r63「封面撑满型」：整列**铺满屏高**，富余高度由等权 Spacer 均分。
        // 上一版是"顶端对齐 + 一段有上限的留白"，富余高度全堆在播放键下面（老板：进度条下方一大段空的）。
        let gap = CGFloat(LayoutRules.playerGap(availableHeight: Double(h)))
        let coverSide = CGFloat(LayoutRules.playerCoverSide(width: Double(w), height: Double(h)))

        return VStack(spacing: 0) {
            topBar(width: w)

            if showLyrics {
                // 全屏歌词：顶栏下面一路铺到进度条，中间不再有卡片、不再有功能键行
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

                    // 状态行只在出错时出现（老板 r63：暂停键下面那行小字不要了，
                    // 但"无源/换源失败"必须让人看见，否则点歌没反应像卡死）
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

    // MARK: 收起手势

    /// 下拽收起（r65 反馈 ⑥：原来太不灵敏了，要划掉四分之一屏才关得掉）。
    /// 阈值全部收进 `PlayerDismissRules`（纯函数、CI 有断言），这里只管"是不是在往下拽"。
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

    // MARK: 背景（模糊封面 + 压暗）

    private var backdrop: some View {
        ZStack {
            Color.black
            // 图已经取好在 `coverImage` 里：切封面/歌词不会重载，也就不会先黑一下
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

    // MARK: 顶栏（钉宽度：收起在左、更多在右，永远在屏幕里）

    private func topBar(width: CGFloat) -> some View {
        // 标题绝对居中（ZStack），左右各是按钮——加一个「封面」返回键时标题也不会被挤歪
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

                // 歌词页收起了功能键行，这里必须有「回封面」的出口（不然只能关掉整个播放页）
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

    // MARK: 封面（双击进歌词）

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

    // MARK: 点歌手 → 歌手页（2026-12-05）

    /// 点播放页的歌手：先看这位在"歌手大全"里有没有档案 → 有就打开他的页；
    /// 没有（或接口失败）就退回**现有搜索模块**，拿歌手名去搜。
    ///
    /// 合唱（"周杰伦、袁咏琳"）**歌里有几位就列几行**：
    ///   · 只有 1 位 → 查到直接进，查不到直接用名字去搜；
    ///   · ≥2 位 → **先把名字全部摆出来**（一行不少），再逐个补档案。
    ///
    /// 2026-12-05 第二次（老板录屏「3 位只出 2 位」）：以前的写法是"查到才加一行"，
    /// 查不到的歌手整行消失——`Aqu3ra/月見ヤチヨ (cv.早見沙織)/超かぐや姫！` 这种歌里，
    /// 第 3 位是企划名、酷我没收录，于是列表只剩两行。现在查不到也占一行：
    /// 标「未收录」，头像用他自己作品那张图（见 `fetchArtistSongCover`），点它走搜索。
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

            // 多位：先把名字摆出来（用户马上能看到"一共几位"），档案到了再逐行填
            artistChoices = names.enumerated().map { index, name in
                ArtistChoice(id: "row-\(index)",
                             title: name,
                             artist: placeholderArtist(name),
                             pending: true)
            }
            showArtistChooser = true

            for (index, name) in names.enumerated() {
                guard showArtistChooser else { return }   // 用户已经关掉 / 选走了，别再白跑
                let row = await resolveArtist(name: name, index: index, songCover: songCover)
                guard showArtistChooser else { return }
                if let slot = artistChoices.firstIndex(where: { $0.id == row.id }) {
                    artistChoices[slot] = row
                }
            }

            // 2026-12-05（老板截屏）：名字段数 ≠ 人数。
            // `R!N/Gemie` 是双人组合的名字（名字里带 `/`），拆出来的两段会解析到同一位歌手；
            // 以前会出两行同名同头像。按**解析出来的歌手 id** 去重，同一个 id 只留第一行。
            let duplicates = ArtistSearchRules.duplicateArtistIndices(artistChoices.map { $0.artist.id })
            if !duplicates.isEmpty {
                artistChoices = artistChoices.enumerated()
                    .filter { !duplicates.contains($0.offset) }
                    .map { $0.element }
            }
        }
    }

    /// 一位歌手 → 一行。查到档案就用酷我那一份（真名/真头像/真曲目数）；
    /// 查不到就留一个"未收录"的占位（id 为空 = 点它时走搜索）。
    private func resolveArtist(name: String, index: Int, songCover: String) async -> ArtistChoice {
        let keyword = ArtistSearchRules.simplifiedName(name)
        if let found = try? await KuwoArtist.fetchArtistProfiles(keyword: keyword, limit: 10),
           let best = ArtistSearchRules.bestMatch(found, for: name) {
            // 头像三级兜底：① 歌手头像 → ② 该歌手第一首歌的封面 → ③ 当前播放歌曲的封面
            var pic = best.picURL
            if pic.isEmpty { pic = await KuwoArtist.fetchArtistCoverURL(artistID: best.id) ?? "" }
            if pic.isEmpty { pic = songCover }
            let shown = KuwoArtist.Artist(
                id: best.id, name: best.name, alias: best.alias, picURL: pic,
                fans: best.fans, songCount: best.songCount, albumCount: best.albumCount)
            return ArtistChoice(id: "row-\(index)", title: best.name, artist: shown)
        }

        // 酷我没收录：头像用"他自己作品那张图"，一张都没有就退当前播放这首歌的封面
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

    /// 退回搜索：收起播放页 → 切到发现 → 用 AppRouter 现成的 pendingSearch 让发现页把搜索页推出来。
    /// `suppressSearchFocus` 保证**不自动弹键盘**（老板 2026-12-05）。
    ///
    /// 2026-12-05 第二次（老板）：**默认落到「歌手」档**——点歌手是为了找这个人，
    /// 落回综合档会被同名的别人淹没（waka 这种名字）。
    private func searchForArtistName(_ keyword: String, scope: SearchScope = .artist) {
        artistTarget = nil
        router.suppressSearchFocus = true
        router.showPlayer = false
        router.tab = .discover
        // 记下这次跳转：万一发现页又开了一个新搜索页（新实例 @State 全空），
        // 它能凭这条在几秒内把关键词和范围还原出来，而不是停在搜索首页。
        router.lastArtistJump = AppRouter.ArtistJump(keyword: keyword, scope: scope, at: Date())
        router.pendingSearchScope = scope
        router.pendingSearch = keyword
    }

    // MARK: 合唱选人（播放页底部小弹窗）

    /// 歌里有 ≥2 位歌手时从底部弹一张小卡；点卡外面或下滑收起。
    /// **歌里有几位就几行**（查不到档案的标「未收录」），卡片只露
    /// `ArtistChooserLayout.maxVisibleRows` 行，多的在窗内滑。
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

        // 歌手再多也只露 4 行，多的在窗内滑（老板：不要大窗，超了就滑）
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

    /// 行副标题：档案里有几首就"N 首"；查不到的是「未收录」；还在查的留一个省略号。
    private func chooserSubtitle(_ choice: ArtistChoice) -> String {
        if choice.pending { return "…" }
        if choice.artist.id.isEmpty { return "未收录" }
        return choice.artist.songCount > 0 ? "\(choice.artist.songCount) 首" : "歌手"
    }

    /// 头像：三级兜底在 `resolveArtist` 里已经填好 URL，
    /// 这里统一走歌手大全同一条链（`RemoteArtwork` → CoverImageCache）。
    /// 连 URL 都没有（未收录且搜不到他的作品）就落到**名字首字**——
    /// 和「歌手大全」里没头像的格子同一个样子，不留一个没有信息的音符。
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

    /// 选了某一行：有档案 → 开歌手页；「未收录」→ 用这个名字去搜索（不进歌手大全）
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

    /// sheet 关掉之后再动作：两个 sheet 不能同时弹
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

    // MARK: 歌名 / 歌手 / 音质标签（居中）

    /// r65 反馈 ②：唱歌名和歌手"太小了，想放大一些"——标题 title2(22) → title(28)，
    /// 歌手 subheadline(15) → title3(20)，两个字都靠 `FontRole` 统一改（别的页面不受影响）。
    private func titleStage(width: CGFloat) -> some View {
        VStack(spacing: 5) {
            Text(player.currentSong?.name ?? "未在播放")
                .font(FontRole.playerTitle)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)

            Button {
                openCurrentArtist()
            } label: {
                Text(player.currentSong?.singer ?? "")
                    .font(FontRole.playerArtist)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    // 解析歌手期间轻微变暗，给一个"正在办"的提示（不挡布局）
                    .opacity(openingArtist ? 0.55 : 1)
            }
            .buttonStyle(.press)
            .disabled((player.currentSong?.singer ?? "").isEmpty || openingArtist)
            .accessibilityHint("查看这位歌手的歌曲")

            chipsRow(width: width)
                .padding(.top, 2)

            // 2026-11-26：**那行红字撤掉了**（老板拍板）。
            //
            // 以前这里会显示「⚠️ 文件 4:20 · 曲目 3:27（差 53 秒，可能不是这首歌）」。
            // 老板 11-26 的判断是：歌曲本身是对的，**是文件头的时间写错了**——
            // 这行字既没有阻止播放，又天天在播放页吓人，属于"把内部矛盾摊给用户看"。
            // 现在这类矛盾只记进「设置 → 播放诊断」（`时长头偏长` / `item ready`），
            // 播放页只负责放歌。
        }
        .frame(width: width - Tokens.Spacing.xl * 2)
        .padding(.top, Tokens.Spacing.m)
    }

    // 2026-11-26 删除：`durationMismatchNote`（播放页那行红字）。
    // 老板口径：文件是对的、头是错的 → 这行字只该进「播放诊断」，不该挂在播放页。
    // 判定与打点见 `AudioPlayer.wire(item:)` 的 `时长头偏长` 分支。

    // MARK: 心动模式（推荐理由 + 不感兴趣）

    /// 只在心动模式出现：一句"为什么是这首"，右边一个「不感兴趣」。
    ///
    /// 为什么值得占一行：算法推的歌如果不说理由，用户只会觉得"怎么放了首没听过的"；
    /// 说清"你下载过 X 的歌"，同一首歌的观感就完全不同（网易云心动模式的核心也是这个）。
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

    /// 音质事实（参考截屏那一排小胶囊）：容器 / 码率 / 平台 / 是否已下载
    ///
    /// 老板反馈 ①"文字下的标签也没有居中"：这一排原来放在横向 `ScrollView` 里，
    /// 内容天然靠左。现在给内容一个 `minWidth = 行宽`——装得下时被 `frame` 居中，
    /// 装不下时（小屏 + 5 个胶囊）Spacer 收成 0，仍然可以横向滑。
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
            // 2026-11-25：来源要说实话。缓存/预取分支的 `platform` 抄的是**歌曲自己的平台**，
            // 写成「网易」会让人以为是网易直连下来的字节——《众》播成《侧脸》时就是这样被掩盖的。
            if let tag = PlaybackQualityRules.originTag(source) {
                out.append(tag)
            } else if source.platform != .local {
                out.append(source.platform.shortName)
            }
        }
        // A7（老板 2026-11-20）：在线播放固定 ≤320k、无损只用于下载——这一排必须说实话，
        // 不能再把「无损 FLAC」挂在在线播放上。本机文件（含下载下来的 FLAC）是例外：
        // 那就是设备上的无损，写"本地播放"即可。
        let playingLocalFile = player.source.map {
            $0.backendName == "本地文件" || $0.backendName == "心动缓存"
        } ?? false
        if playingLocalFile {
            out.append("本地播放")
        } else {
            // 2026-11-26（老板 11-25 录屏 ⑥）：以前这里挂的是静态标签「高品 320k（无损仅下载）」，
            // 于是屏幕上是「96 kbps」和「高品 320k」并排放——字面没错，读起来像在骗人。
            // 现在只说一件事：**这一档拿到了没有**。拿到了就写 320k，没拿到就如实写"实测多少、目标多少"。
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

    // MARK: 一行四个功能键（收藏 / 下载 / 歌词 / 音源）——图标 + 文字缺一不可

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
                    // 第三十二轮：图标换形（心 → 实心、下载 → 已下载）走系统 replace，
                    // 不再"旧图标消失、新图标出现"硬切；配一下 bounce 当按下的回声。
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

    // MARK: 进度（宽度直接传进来，不用嵌套 GeometryReader）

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
        // 没有可信总长就别报一个可能是错的"还剩多少"（2026-11-26 老板：条走完了还在唱）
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
                    // 把手指位置**当场**换算成绝对秒数，之后显示和跳转都用这一个数
                    guard player.duration > 0 else { return }
                    let f = min(max(value.location.x / max(width, 1), 0), 1)
                    dragSeconds = f * player.duration
                }
                .onEnded { value in
                    // 松手这一刻的位置，**当场**换算成秒数去跳（2026-11-24）。
                    // 不再去读 `dragSeconds`（界面状态是异步刷新的，读到的可能是拖动前段的旧值，
                    // 实测因此差了 32 秒）。这里用的就是手指抬起时的那个点。
                    guard player.duration > 0 else { dragSeconds = nil; return }
                    let f = min(max(value.location.x / max(width, 1), 0), 1)
                    player.seek(toSeconds: f * player.duration)
                    dragSeconds = nil
                }
        )
    }

    // MARK: 一行五个播放键（模式带文字：老板两次说"顺序播放没了"）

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
            .frame(width: sideWidth, height: 56)

            playButton
                .frame(width: 64, height: 64)

            transportButton(icon: "forward.fill", label: "下一首") {
                player.nextTrack()
                Haptics.trackChange()
            }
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
        .disabled(player.isResolving)
    }

    // MARK: 底部错误行（r63：正常状态整行不显示）

    /// 老板 r63："暂停键下方的小字不用再显示了，毕竟已经在音源里了。"
    /// 但"解析失败/无源/换源"这类错误必须让人看见——所以这行现在只在 `player.errorText` 有值时出现，
    /// 高度也不预留（正常状态下一点空隙都不占）。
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

    // MARK: 全屏歌词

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

    /// 歌词页 → 封面（双击空白处、点右上角「封面」、⋯ 菜单都走这里）
    private func backToCover() {
        withAnimation(Tokens.Motion.panelSwap) { showLyrics = false }
    }

    /// 歌词页顶部的歌名 / 行数来源 / 当前偏移（一行放完，不吃歌词的高度）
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

    /// 歌词快慢：三个胶囊横向排死，永远不会被挤掉（上一版被 Spacer 顶出屏幕，老板调不了）
    ///
    /// r71：这三个键只调**当前这一首**（`SettingsStore.adjustOffset(byMs:forSong:)`）。
    /// 以前改的是全局一个数，为了对齐某首歌调出来的偏移会把其它所有歌一起推走——
    /// 老板报的"其他歌曲的歌词滚动原来还是准的、现在又不准了"就是这条。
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

    /// 歌词空状态（r63：**去掉那个圆角卡片**——老板说"不要显示一个框，很丑，直接把边缘去掉"）；
    /// 顺便把失败原因写清楚，下一轮一眼能看出是哪条链断了。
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

    // MARK: 工具

    static func timeText(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0:00" }
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

// MARK: - 歌词面板（全屏 + 浏览手感）

/// 老板反馈 ④⑤⑥：双击封面后是**整页歌词**，不是一个小框。
///
/// 手感规则（全部来自 `LyricsUXRules`，CI 有断言）：
///   · 用户滑动歌词 → `browsing = true`，此时**不再**跟着唱到哪滚到哪；
///   · 停手 4 秒没有新操作 → 自动回到当前行；期间底部有「回到当前」可以立刻回去；
///   · 点某一句 → 跳到那句；但滑动刚结束的 0.35 秒内触摸只当"刹车"，不跳歌；
///   · 命中区只认字本身（不是整行），手指扫过空白不会再误跳。
private struct LyricsPane: View {

    @Environment(PlayerEngine.self) private var player
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let width: CGFloat
    /// 双击**非歌词区域**（行与行之间、左右留白）→ 回封面（r65 反馈 ⑤）
    var onDoubleTap: () -> Void = {}

    /// 用户正停在自己滑到的位置（true 时不再自动跟随）
    @State private var browsing = false
    /// 最后一次滑动 / 点击的时刻（停留计时的起点）
    @State private var lastInteraction = Date.distantPast
    /// 最后一次滑动结束的时刻（"刹车触摸"冷却用）
    @State private var lastScrollEnd = Date.distantPast
    /// 停留计时任务
    @State private var resumeTask: Task<Void, Never>?
    /// 上一次滚到中间的行号（用来判断"远跳"→ 需要两段式 scrollTo）
    @State private var lastCenteredIndex = -1
    /// r77：远跳之后连贴几次的收尾任务（换目标/换歌时取消）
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

    // MARK: 歌词滚动区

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
            // 行与行之间、左右留白这些"非歌词区域"双击 = 回封面（老板 r65 反馈 ⑤）。
            // 贴在歌词栈的**背景**上：点到字本身仍然只是跳到那一句，不会被这里抢走。
            .background(
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { onDoubleTap() }
            )
        }
        .frame(width: width)
        .mask(lyricsFade)
        .simultaneousGesture(browseGesture(proxy: proxy))
        // 滚动跟着**提前量**走（`lyricScrollIndex` 比高亮那一行早 220ms），
        // 这样新的一句在开唱的那一刻就已经滑到中间，不会"唱完了才滚过来"（r65 反馈 ③）
        .onChange(of: player.lyricScrollIndex) { _, idx in
            guard idx >= 0, !browsing else { return }
            scroll(proxy: proxy, to: idx, animated: true)
        }
        // r68（老板反馈 ②）：快进/快退之后强制重排一次。
        // 远距离跳转时 `LazyVStack` 的第一次 `scrollTo` 常常只把目标行实例化、并不居中，
        // 于是"跳完之后滚动不准"。这里在每次跳转后补一次，并解除浏览态。
        //
        // r77（老板 r76："一跳就不准，而且不会自己好"）：只补"下一拍再贴一次"仍然太早——
        // 真机上目标行常常还没进布局，落点偏了，而 `lastCenteredIndex` 已经记成目标行，
        // 后面每句单行滚动都按这个错位走。改成**连续贴几次**（立即 / +40ms / +140ms / +320ms），
        // 任一次贴中画面就稳定在中间，也不必再赌"哪一拍刚好布局完"。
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
            // 首帧行还没布局完，等一拍再滚
            DispatchQueue.main.async {
                proxy.scrollTo(idx, anchor: .center)
            }
        }
    }

    /// 上下淡出（用渐变 stop，而不是两条固定高度的渐变条——AX5 下也不会截断文字）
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

    // MARK: 手势

    /// 用户滑歌词：记一次交互并暂停自动跟随；松手后开始停留计时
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

    /// 停 `dwellSeconds` 秒没有新操作就回当前行；期间又动过就再等一轮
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

    /// 点某一句 → 跳过去
    private func tapLine(_ index: Int) {
        // 滑动刚结束的那一下是"刹车"，不是点击（老板反馈 ⑥：没点歌词也算点了）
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

    /// 把某一行滚到中间。
    ///
    /// r68：`LazyVStack` 有个老毛病——跳到离当前位置很远的行时，第一次 `scrollTo` 只会
    /// 把那一行实例化，落点常常不居中（表现为"快进/快退之后高亮那一句不在中间"）。
    ///
    /// r77：远跳（含每次 seek）交给 `pinLine` 连贴几次；单行推进仍然只滚一次（带动画）。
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

    /// 远跳之后把目标行**多次**贴到中间（r77）。
    ///
    /// 为什么要连贴：`LazyVStack` 的目标行在远跳那一刻常常还没进布局，`scrollTo` 会静默
    /// 落到一个不准的位置；而调用方已经把 `lastCenteredIndex` 记成目标行了，于是后面的
    /// 单行滚动都按这个错位走（老板："一跳就不准，而且不会自己好"）。
    /// 这里在 0 / 40 / 140 / 320ms 各贴一次（都是无动画，视觉上就是"跳过去就已经在中间"），
    /// 用户中途自己滑了（`browsing`）就立刻放弃，不跟手指抢。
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

// MARK: - 一行歌词

/// 命中区只落在**文字本身**上：以前整行 `.contentShape(Rectangle())` + `frame(maxWidth:)`，
/// 手指从空白处扫过也算点击（老板反馈 ⑥）。现在文字两侧用 Spacer 撑开，点击范围就是字的包围盒。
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
            // 第三十六轮：歌词行也走 Button + `.rowPress`。
            // 之前用 onTapGesture + 自定义手势驱动高亮，短按会丢事件、长按松手收不回来；
            // 交给 ButtonStyle 的 isPressed 才可靠，落点扩散仍然保留。
            Button {
                // 第六十四轮：短按反馈改由动作触发（滚动歌词不会误闪）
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
            // 第四十轮：逐字动画不再是设置开关——**词里有毫秒级逐字时间就逐字染色，
            // 只有行级时间就整行白字**（老板："拿到了 lrc 是带有毫秒级的就用，没有那就不用也行"）。
            // 判据就是 `line.hasWordTiming`（KRC/QRC 解析出来的行带 words，普通 LRC 没有）。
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

    /// 当前行的富文本：逐字推进用 `lyricPositionMs`（已含用户偏移），与切行判定同源。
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

/// 两个颜色按进度混合（逐字染色用）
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

// MARK: - 播放列表（队列）

/// 播放页「播放列表」。
///
/// r68（老板截屏：「播放列表太丑了，需要重新设计一版」）——上一版是系统 `List` 原样：
/// 序号小字 + 大标题 + 细灰副行 + 一条条分隔线，顶上一个导航栏加红字「关闭」，
/// 像设置页而不是播放器。这一版：
///   · 头部说清三件事：多少首 / 什么播放模式 / 总共多长，右侧一个圆形关闭键；
///   · 每行有封面（`SongArtwork`，和全 App 同一条取图链），当前项朱砂 + 「正在播放」胶囊；
///   · 去掉导航栏与全部分隔线，靠行距区分；按压有整行高亮（`.rowPress`）。
struct PlayerQueueSheet: View {

    @Environment(PlayerEngine.self) private var player
    @Environment(\.dismiss) private var dismiss
    /// 是否已经落到"正在播放"那一行；落位前列表不显示，避免先看到顶部再跳
    @State private var positioned = false

    var body: some View {
        VStack(spacing: 0) {
            header

            // 心动模式：先给"即将播放"——黑盒连播会让人不信任，看到下一首才敢放着不管
            if player.mode == .heartbeat, !player.heartbeatUpcoming.isEmpty {
                upcomingSection
            }

            if player.queue.isEmpty {
                emptyState
            } else {
                // 老板 2026-12-10（16:44 录屏）：点开播放列表时，**直接停在正在播放那一首**，
                // 不要让人自己划着找。这一版连"滚动动画"都不要了（上一版会先滑一小段），
                // 做法：先瞬间落位，落位完成再显示列表（`positioned`），眼睛看到的第一帧就是居中的。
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

    // MARK: 头部

    /// 进来先**瞬间**落到"正在播放"那一行（居中），然后才把列表显示出来。
    /// 不带动画：老板 16:44 明确说"略微滑了一小段"不行，要"点开就是"。
    private func position(_ proxy: ScrollViewProxy) {
        guard player.queue.indices.contains(player.index) else {
            positioned = true
            return
        }
        let target = player.index
        DispatchQueue.main.async {
            proxy.scrollTo(target, anchor: .center)
            // 落位后再显示；用一点淡入遮掉"落位那一帧"，但不产生位移动画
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

    /// 「12 首 · 列表循环 · 约 48 分钟」
    private var subtitle: String {
        var parts: [String] = ["\(player.queue.count) 首"]
        parts.append(player.mode.displayName)
        let total = player.queue.reduce(0.0) { $0 + max($1.duration, 0) }
        if total > 0 {
            parts.append("约 \(Int((total / 60).rounded())) 分钟")
        }
        return parts.joined(separator: " · ")
    }

    // MARK: 即将播放（心动模式）

    /// 心动模式算好的下一两首：点播放键=现在切过去，点 ✕=不感兴趣（会立刻重排）。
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

    // MARK: 行

    private func row(index: Int, song: Song) -> some View {
        let isCurrent = index == player.index
        return Button {
            RowTapFlash.shared.flash(song.id)
            player.jump(to: index)
            dismiss()
        } label: {
            HStack(spacing: Tokens.Spacing.s) {
                // 序号列：当前项换成**会动的声纹**（暂停时是暂停图标，语义与播放页一致）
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

    // MARK: 空态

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

/// 播放列表里「正在播放」那三根会呼吸的小柱子（老板 2026-12-10：声纹要动的，不是静态图标）。
///
/// 为什么不用 `.symbolEffect(.variableColor)`：那套是整行图标整体变色，看着像"闪"；
/// 这里要的是老唱片机那种三根柱子各自起伏。三根用不同时长 + 不同延迟，才不会齐刷刷地跳。
/// 开「减弱动态效果」时**只保留静止的满高柱子**（有人会对持续动画头晕）。
private struct QueuePlayingBars: View {

    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animate = false

    /// 三根柱子的静态高度（2.5pt 宽，最高 13pt，和 `caption2` 序号列同高）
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

/// 合唱选人用（最多几条，没必要单独建模）
private struct ArtistChoice: Identifiable {
    let id: String
    let title: String
    let artist: KuwoArtist.Artist
    /// 还在查档案（卡片先出、行后填）
    var pending: Bool = false
}
