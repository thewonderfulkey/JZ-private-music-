import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 播放页（C7/C8 · P2-A/P7-A/P8-A/P10-A/P12-A）：固定深色沉浸（不跟随外观）。
/// 结构：深色背景（封面模糊 + 三档压暗）→ 顶栏 → [心动理由条] → 封面态 / 歌词态（切面板 `panelSwap`）→ 进度行 + 传输行。
/// 手势：封面态整页下滑收起（≥56 或预测 ≥170），歌词态不启用；封面双击进歌词（不响应单击）；顶栏 chevron 可关。
/// 弹层：队列/音源/更多/下载面板沿用既有 sheet（`sheet.queue*` / `sheet.source*` / `sheet.more.*`）。
@MainActor
struct PlayerScreen: View {
    private let model: PlayerModel
    private let favorites: FavoriteModel
    private let downloads: DownloadModel
    private let genre: GenreModel
    private let discoverRepository: (any DiscoverRepositoryProtocol)?
    private let sheetColorScheme: ColorScheme
    private let onOpenArtist: (String) -> Void

    @Environment(\.uiTuning) private var tuning: UITuningStore?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsLyrics = false
    @State private var showsQueue = false
    @State private var showsSource = false
    @State private var showsGenre = false
    @State private var showsMore = false
    @State private var pending: PendingPanel?
    @State private var dragOffset: CGFloat = 0
    /// M8-10 T4 / M8-11：多歌手旧式 chooser 弹层 + 完整歌手详情弹层；单歌手静默解析后直接弹详情。
    @State private var artistPrompt: PlayerArtistPrompt?
    @State private var pendingArtistSearch: String?
    @State private var pendingArtistDetail: ArtistSummary?
    @State private var artistDetail: ArtistSummary?
    /// 单歌手静默解析期间防重入（旧版 `openingArtist` 口径）。
    @State private var isResolvingArtist = false

    init(model: PlayerModel, favorites: FavoriteModel, downloads: DownloadModel,
         genre: GenreModel,
         discoverRepository: (any DiscoverRepositoryProtocol)? = nil,
         sheetColorScheme: ColorScheme = .light,
         onOpenArtist: @escaping (String) -> Void = { _ in }) {
        self.model = model
        self.favorites = favorites
        self.downloads = downloads
        self.genre = genre
        self.discoverRepository = discoverRepository
        self.sheetColorScheme = sheetColorScheme
        self.onOpenArtist = onOpenArtist
    }

    private var p: PlayerVisualTuning { tuning?.values.player ?? PlayerVisualTuning() }
    private var l: LyricVisualTuning { tuning?.values.lyrics ?? LyricVisualTuning() }

    /// 测试包调参模式：面板盖在真实播放页上；调参期间底层页面不响应触摸（避免误触下滑/双击导致面板状态不同步）。
    private var isTuning: Bool { tuning?.isTuning == true }

    var body: some View {
        root
            .overlay(alignment: .bottom) { tuningOverlay }
            .sheet(isPresented: $showsQueue) {
                // U47/U68：队列弹层形态按旧版（`NowPlayingView.PlayerQueueSheet`）：medium/large + 拖动条 + 纸底。
                QueueSheet(model: model)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                    .presentationBackground(Palette.background)
            }
            .sheet(isPresented: $showsSource) {
                // U47/U68：音源详情按旧版设计（medium/large）+ 拖动条 + 纸底；技术事实与曲风在此查看/编辑。
                SourceSheet(model: model, downloads: downloads, genre: genre)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                    .presentationBackground(Palette.background)
            }
            .sheet(isPresented: $showsGenre) {
                GenreSheet(model: model, genre: genre)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                    .presentationBackground(Palette.background)
            }
            .sheet(isPresented: $showsMore, onDismiss: runPending) {
                // U47/U68：保留自绘更多菜单与 onDismiss→runPending 转场；medium/large + 拖动条 + 纸底（近似旧版小弹层）。
                MoreMenu(model: model,
                         onArtist: { keyword in queue(.artist(keyword)) },
                         onRetryResolve: retryResolve,
                         onDownload: { queue(.download) },
                         onSource: { queue(.source) },
                         onDislike: { Task { await model.dislikeCurrent() } })
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                    .presentationBackground(Palette.background)
            }
            .sheet(item: $artistPrompt, onDismiss: finishArtistSheet) { prompt in
                if let discoverRepository {
                    PlayerArtistSheet(names: prompt.names,
                                      repository: discoverRepository,
                                      onFound: { artist in pendingArtistDetail = artist },
                                      onFallbackSearch: { name in pendingArtistSearch = name })
                        .presentationDetents([.large])
                        .presentationDragIndicator(.hidden)
                        .presentationBackground(.clear)
                }
            }
            .sheet(item: $artistDetail) { artist in
                if let discoverRepository {
                    PlayerArtistDetailSheet(artist: artist,
                                            repository: discoverRepository,
                                            player: model,
                                            favorites: favorites)
                        .preferredColorScheme(sheetColorScheme)
                        .presentationDetents([.large])
                        .presentationDragIndicator(.visible)
                        .presentationBackground(Palette.background)
                }
            }
            .downloadPanelOverlay(model: downloads)
            .preferredColorScheme(.dark)
            .onChange(of: model.isPresented) { _, presented in
                if !presented { dragOffset = 0 }
            }
            .onDisappear { dragOffset = 0 }
            .task { Haptics.prepare() }
            .task(id: genreTaskID) {
                // T87：播放解析/装载期间只读本地/缓存标签，进入 playing/paused 再做外部补全，
                // 避免标签请求和取流在同一条网络预算里抢资源导致“暂无音源”。
                let phase = model.state.phase
                let allowExternal: Bool
                switch phase {
                case .playing, .paused: allowExternal = true
                default: allowExternal = false
                }
                await genre.load(for: model.current, allowExternal: allowExternal)
            }
    }

    /// 曲风标签加载任务键：曲目 + 是否已进入可外部补全的播放态（T87）。
    private var genreTaskID: String {
        let track = model.current?.id.key ?? "-"
        switch model.state.phase {
        case .playing: return track + "|playing"
        case .paused: return track + "|paused"
        default: return track + "|pending"
        }
    }

    /// 调参面板（仅测试包 `JZ_UI_TUNING` 编译；正式包这里没有入口、没有面板）。
    @ViewBuilder
    private var tuningOverlay: some View {
        #if JZ_UI_TUNING
        if isTuning {
            PlayerTuningOverlay(showsLyrics: $showsLyrics, model: model, favorites: favorites)
        }
        #else
        EmptyView()
        #endif
    }

    // MARK: - 根：黑底 + 跟手位移/淡出

    private var root: some View {
        // 背景必须整屏（铺到状态栏/Home Indicator）且**不参与页面宽度布局**：
        // - 只挂 `page.background` → 只铺安全区，状态栏/底部露黑底（r103 真机问题）；
        // - 放根层 ZStack 兄弟 → 会把 GeometryReader 宽度撑大，顶栏 chevron/更多、快捷行收藏/音源被挤出屏幕
        //   （r105 真机回访 21:00 发现，页面中心对齐故标题/封面/播放键看似正常）；
        // - 挂在根层 `.background(PlayerBackdrop(...).ignoresSafeArea())` → 整屏铺满且不撑布局（本版）。
        GeometryReader { geo in
            // 调参期间只禁底层页面触摸（面板在 overlay 里，不受影响），避免误触下滑/双击让面板状态不同步。
            page(width: geo.size.width, height: geo.size.height)
                .allowsHitTesting(!isTuning)
        }
        .background(
            PlayerBackdrop(coverURL: model.current?.coverURL, tuning: p)
                .ignoresSafeArea()
                // P7：双击歌词态的黑底空白 = 回封面（旧版 NowPlayingView.canvas/backdrop 同款）。
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    if showsLyrics { hideLyrics() }
                }
        )
        .offset(y: dragOffset)
        .opacity(dragOpacity)
        .background(Color.black.ignoresSafeArea())
    }

    private var dragOpacity: Double {
        guard dragOffset > 0 else { return 1 }
        let ratio = Double(dragOffset / PlayerLayout.dragFadeDistance)
        return max(PlayerLayout.dragMinOpacity, 1 - ratio)
    }

    /// 封面态里已被固定行占用的高度（失败重试行 / 心动理由条）；只在算封面边长时扣掉。
    private var coverReservedHeight: CGFloat {
        var reserve: CGFloat = 0
        if case .failed = model.state.phase { reserve += PlayerLayout.failureReserve }
        if model.mode == .heartbeat { reserve += PlayerLayout.heartbeatReserve }
        return reserve
    }

    // MARK: - 整页（GeometryReader 给封面边长；内容自适应安全区高度）

    private func page(width: CGFloat, height: CGFloat) -> some View {
        let coverSide = PlayerLayout.coverSide(width: width,
                                               height: height - coverReservedHeight,
                                               maxSide: p.coverMaxSide)
        return ZStack {
            VStack(spacing: 0) {
                PlayerTopBar(showsLyrics: showsLyrics,
                             titleSize: showsLyrics ? l.topBarTitleSize : p.topBarTitleSize,
                             iconSize: p.topBarIconSize,
                             onClose: { model.closePlayer() },
                             onReturnToCover: hideLyrics,
                             onMore: { showsMore = true })
                if model.mode == .heartbeat {
                    HeartbeatStrip(model: model)
                        .padding(.horizontal, Spacing.l)
                        .padding(.top, Spacing.xs)
                        .padding(.bottom, Spacing.s)
                }
                ZStack {
                    if showsLyrics {
                        LyricsPane(model: model, onReturnToCover: hideLyrics)
                            .transition(.opacity)
                    } else {
                        CoverPane(model: model,
                                  favorites: favorites,
                                  downloads: downloads,
                                  genre: genre,
                                  coverSide: coverSide,
                                  contentWidth: width,
                                  onArtist: openArtist,
                                  onShowLyrics: showLyrics,
                                  onToggleLyrics: toggleLyrics,
                                  onSource: { showsSource = true },
                                  onGenre: { showsGenre = true })
                            .transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(panelSwap, value: showsLyrics)
                bottomBar
            }
        }
        .simultaneousGesture(dismissGesture, including: (showsLyrics || isTuning) ? .none : .all)
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            ProgressPane(model: model)
            ControlPane(model: model, onShowQueue: { showsQueue = true })
                .padding(.top, CGFloat(p.controlTopGap))
                .padding(.bottom, CGFloat(p.bottomPadding))
        }
    }

    // MARK: - 封面 ↔ 歌词（panelSwap）

    /// 封面↔歌词：Reduce Motion 下不做 spring（直接切换）。
    private var panelSwap: Animation? {
        reduceMotion ? nil : .spring(response: MotionPolicies.panelSwapResponse,
                                     dampingFraction: MotionPolicies.panelSwapDamping)
    }

    private func showLyrics() {
        withAnimation(panelSwap) { showsLyrics = true }
    }

    private func hideLyrics() {
        withAnimation(panelSwap) { showsLyrics = false }
    }

    private func toggleLyrics() {
        withAnimation(panelSwap) { showsLyrics.toggle() }
    }

    // MARK: - 下滑关闭（仅封面态；歌词态不启用）

    private var dismissGesture: some Gesture {
        DragGesture(minimumDistance: CGFloat(MotionPolicies.playerDismissMinDistance))
            .onChanged { value in
                guard value.translation.height > 0,
                      abs(value.translation.height) > abs(value.translation.width) else { return }
                dragOffset = value.translation.height
            }
            .onEnded { value in
                let shouldClose = value.translation.height > CGFloat(MotionPolicies.playerDismissDistance)
                    || value.predictedEndTranslation.height > CGFloat(MotionPolicies.playerDismissPredicted)
                if shouldClose {
                    model.closePlayer()
                } else if reduceMotion {
                    dragOffset = 0
                } else {
                    withAnimation(.spring(response: MotionPolicies.playerDismissSpringResponse,
                                          dampingFraction: MotionPolicies.playerDismissSpringDamping)) {
                        dragOffset = 0
                    }
                }
            }
    }

    // MARK: - 更多菜单转场 / 歌手跳转 / 重试

    private func queue(_ panel: PendingPanel) {
        pending = panel
        showsMore = false
    }

    private func runPending() {
        guard let panel = pending else { return }
        pending = nil
        switch panel {
        case .download:
            if let track = model.current {
                downloads.open(track: track)
            }
        case .source:
            showsSource = true
        case .artist(let keyword):
            openArtist(keyword)
        }
    }

    /// M8-10 T4 / M8-11：点播放页歌手（含更多菜单「查看歌手」）→ 完整歌手页；查不到才走旧搜索兜底。
    private func openArtist(_ keyword: String) {
        // 防止双击/弹层过渡期重复触发（旧版 openCurrentArtist 有 openingArtist 防重入）。
        guard artistPrompt == nil, pendingArtistSearch == nil, artistDetail == nil,
              !isResolvingArtist else { return }
        let names = ArtistSearchRules.uniqueNames(model.current?.artists ?? [])
        let fallback = names.isEmpty
            ? ArtistSearchRules.uniqueNames([keyword])
            : names
        guard let first = fallback.first else { return }
        guard let repository = discoverRepository else {
            model.closePlayer()
            onOpenArtist(first)
            return
        }
        guard fallback.count > 1 else {
            // 单歌手：旧版口径——先静默解析（不弹中间透明弹层），
            // 解析完直接弹完整歌手页；查不到则关播放页回搜索兜底。
            isResolvingArtist = true
            Task {
                defer { isResolvingArtist = false }
                let match = await PlayerArtistResolver.resolve(name: first, repository: repository)
                guard !Task.isCancelled else { return }
                if let match {
                    artistDetail = match
                } else {
                    model.closePlayer()
                    onOpenArtist(first)
                }
            }
            return
        }
        artistPrompt = PlayerArtistPrompt(names: fallback)
    }

    /// 解析弹层关掉后再打开下一步（避免在弹层还在时被 dismiss 动画抢走导航）：
    /// 优先打开完整歌手详情；否则走搜索兜底。
    private func finishArtistSheet() {
        if let detail = pendingArtistDetail {
            pendingArtistDetail = nil
            artistDetail = detail
            return
        }
        guard let name = pendingArtistSearch else { return }
        pendingArtistSearch = nil
        model.closePlayer()
        onOpenArtist(name)
    }

    private func retryResolve() {
        Task {
            await model.retryLyrics()
            await model.seek(to: model.state.position)
        }
    }
}

private enum PendingPanel {
    case download
    case source
    case artist(String)
}
