import SwiftUI

// MARK: - B站「全站音乐榜」详情页
//
// 老板 2026-12-09 / 12-10 四轮反馈，这一版对齐酷我、网易两个榜单页：
//   ① 行太挤 → 与 `SongRow` 同一套尺寸：封面 52、行高 72、上下各 4pt、`FontRole.songTitle/songSubtitle`
//   ② 点行没有全局点击特效 → `RowTapFlash` + `.tapFlashRow(id)`
//   ③ 「往期」太隐蔽 → 胶囊按钮 `第N期 · 日期 ▾`
//   ④ 期数 + 播放全部/随机 被挤成两行 → **一行**：期数胶囊 + 紧凑版 `PlayAllButtons`（文字仍完整）
//   ⑤ 点歌出现菊花 → 去掉：点下去播放页直接弹出，菊花没有意义
//   ⑥ 播放列表只有一首 → 统一走 `BiliChartPlayback`：先播点中那首，其余后台解析后补进队列

struct BiliChartHomeView: View {

    @Environment(PlayerEngine.self) private var player
    @Environment(AppRouter.self) private var router
    @Environment(LibraryStore.self) private var library
    /// 老板 2026-12-10（16:20 录屏）：「切换不够丝滑，是闪的」——动了势就要留一条关闭大动效的路
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var kind: BiliChartKind = .hot
    /// 屏幕上**正在显示**的是哪一期（比 `kind` 晚一拍换）。
    /// 它是内容块的 `.id`：id 一变，`.transition` 才会被触发 —— 和歌单广场同一个机制。
    @State private var shownKind: BiliChartKind = .hot
    @State private var periods: [BiliPeriod] = []
    @State private var selected: BiliPeriod?
    @State private var items: [BiliChartItem] = []
    @State private var loading = true
    @State private var failed = false
    /// 切期/切 tab 正在进行（旧内容仍然留在屏幕上，避免整屏骨架闪一下）
    @State private var switching = false
    /// 切 tab 的"第几次请求"：连点时只认最后一次回来的结果
    @State private var switchToken = 0
    @State private var showPeriods = false

    /// 本页搜索（与酷我/网易榜单页同一套：只筛这一页，不改队列口径）
    @State private var search = ListSearchState()

    /// 轻提示（**不挡路、不拦操作、不关播放页**）
    ///
    /// 老板 2026-12-10 新包录屏：「明明取流取到了歌曲……为什么要给我自动弹出跳过，关闭了播放页」。
    /// 原来这里挂的是 `.alert(...)`：模态弹窗会打断操作，还会把刚弹出来的播放页顶掉。
    /// 现在改成和发现页同一个 `ToastView`（1.4 秒自己消失，不吃点击），
    /// 而且只在"你点的那一首真的没搜到"时用——其它情况一律不打扰。
    /// 「定位到正在播放」（2026-12-10 老板：定位是全局功能，有榜单就该有）
    @State private var locator = SongLocator()
    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?

    /// 整期预解析结果：条目 id → Song（界面据此拼整期队列）
    @State private var resolved: [String: Song] = [:]

    /// 一期的完整数据（期数列表 + 选中的期 + 条目）
    private struct ChartPayload {
        let periods: [BiliPeriod]
        let selected: BiliPeriod
        let items: [BiliChartItem]
        let fetchedAt: Date
    }

    /// 两个 tab 的榜单数据。进页面拿完一期就顺手把另一期也拉下来 —— **切 tab 时 0 等待**。
    ///
    /// 2026-12-10（老板 20:19：「切换不流畅且会卡一下子」）：录屏逐帧量到
    /// `12.47–13.40s` 画面 **0.93 秒完全不动**（diff 全是 0），之后才开始淡变 ——
    /// 那 0.93 秒就是在等 `periods` + `chart` 两个网络请求。切 tab 本身不该碰网络。
    @State private var cache: [BiliChartKind: ChartPayload] = [:]
    @State private var prepareTask: Task<Void, Never>?

    private var visibleItems: [BiliChartItem] {
        let q = search.committed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return items }
        return items.filter {
            $0.title.localizedStandardContains(q)
                || $0.singer.localizedStandardContains(q)
                || $0.album.localizedStandardContains(q)
        }
    }

    var body: some View {
        // 2026-12-10（老板：「完全按照歌单广场的切换动画去做，整体换」）：
        // 这一页不再用共用的 `SongCollectionScaffold`（它里面是 `List`），
        // 而是照广场的结构自己搭：**固定头部 + ScrollView 里一整块内容**。
        //
        // 为什么非要换结构：广场的切页靠的就是"`ScrollView` 顶层一整块挂 `.id` + `.transition`"。
        // 在 `List` 的 Section 里这招不生效（上一版写在 Section 里，老板看到的是"没换"），
        // 而"自己叠两层"又会把行叠在一起（再上一版，24s 那帧 03/05 行只剩编号、04 行两首歌重叠）。
        // 现在结构和广场一致，`.transition` 就是广场那一条。
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                header

                ScrollView {
                    LazyVStack(spacing: 0) {
                        // 2026-12-10（老板：「Bilibili 切换动画好丑……直接找一个适配的动画得了，切换也不齐」）：
                        // 这一页不再复刻歌单广场的横向滑动。滑动是"整块位移"，而这一页的行高不齐
                        // （有的两行副标题、有的没副标题），位移过程中新块和旧块高度不一样，
                        // 看起来就是"不齐"。现在改用**纯交叉淡变**：没有位移，所有行在同一个
                        // opacity 动画里同步出现/消失，怎么都不会参差。
                        rowsBlock
                            .id(shownKind)
                            .transition(.opacity)

                        MiniPlayerSpacer()
                    }
                }
                .scrollIndicators(.hidden)
            }
            .background(Tokens.Palette.paper.ignoresSafeArea())
            .readableWidth()
            .nowPlayingLocator(locator, current: player.currentSong,
                               songs: locateSongsForLocator, proxy: proxy)
            .navigationTitle("Bilibili全站音乐榜")
            .navigationBarTitleDisplayMode(.inline)
            .task { await load(kind: kind) }
            .onDisappear {
                prepareTask?.cancel()
                search.clear()
            }
            .onChange(of: kind) { _, newValue in
                // 切 tab 时先清本页搜索词（切过去是另一期，留着上一次的筛选没有意义）
                search.clear()
                Task { await switchKind(to: newValue) }
            }
            .sheet(isPresented: $showPeriods) { periodSheet }
            .overlay(alignment: .bottom) {
                if let toast {
                    ToastView(text: toast)
                }
            }
        }
    }

    /// 定位用的歌（显式类型：直接写 `visibleSongs` 会让编译器在泛型参数上类型检查超时）
    private var locateSongsForLocator: [Song] { visibleSongs }

    /// 这一行是不是定位命中的那一行（抽成函数：行内联 `.map { }` 会让类型推断炸掉）
    private func isLocated(_ item: BiliChartItem) -> Bool {
        guard let song = resolved[item.id] else { return false }
        return locator.isHighlighted(song)
    }

    // MARK: 头部（常驻）

    /// 顶部那一块：tab + 期数 + 播放全部/随机 + 搜索。
    ///
    /// 以前它是 `List` 的 Section header（吸顶）。换成 `ScrollView` 之后干脆让它**常驻**——
    /// 吸顶后本来就是"一直停在顶部"，视觉一样，但结构简单得多（不需要 Section，`.transition` 才能生效）。
    private var header: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s) {
            TextSegmentedTabs(options: BiliChartKind.allCases,
                              title: { $0.title },
                              selection: $kind)
                .padding(.horizontal, Tokens.Spacing.pageMargin)

            if !items.isEmpty {
                SongHeaderStack {
                    // 老板 2026-12-10（16:20）：「不同期切换按钮放在第一行，播放全部和随机按钮放在第二行」。
                    HStack(spacing: Tokens.Spacing.s) {
                        periodPill
                        // 老板 2026-12-10（17:44）：「B站切换并不需要菊花加载」。
                        Spacer(minLength: 0)
                    }
                    SongActionRow(isEnabled: !visibleItems.isEmpty,
                                  onPlayAll: { playAllAction() },
                                  onShuffle: { shuffleAction() })
                    SongHeaderCaption(text: "共 \(items.count) 首")
                    SongHeaderSearch(search: $search,
                                     shownCount: visibleItems.count,
                                     totalCount: items.count)
                }
            }
        }
        .padding(.top, Tokens.Spacing.xs)
        .padding(.bottom, Tokens.Spacing.xs)
        // 头部常驻，必须自带纸底：不然滚动时下面的行会从字中间穿过去
        .background(Tokens.Palette.paper)
    }

    // MARK: 内容（一整块，切页时整块换）

    @ViewBuilder
    private var rowsBlock: some View {
        if items.isEmpty && (loading || switching) {
            SkeletonRows(count: 10)
                .padding(.horizontal, Tokens.Spacing.pageMargin)
                .padding(.top, Tokens.Spacing.xs)
        } else if items.isEmpty && failed {
            EmptyStateView(title: "B站榜单暂时取不到",
                           systemImage: "chart.bar",
                           description: "接口可能变了或网络不通，换个网络再试",
                           actionTitle: "重试") {
                Task { await load(kind: kind) }
            }
            .padding(.horizontal, Tokens.Spacing.pageMargin)
            .padding(.top, Tokens.Spacing.xl)
        } else {
            VStack(spacing: 0) {
                if visibleItems.isEmpty && !search.committed.isEmpty {
                    ListNoMatchRow(query: search.committed) { search.clear() }
                }
                ForEach(Array(visibleItems.enumerated()), id: \.element.id) { index, item in
                    row(item, index: index)
                        // 定位命中这一行时闪一下；行 id 用解析出来的 Song.id（定位按它滚）
                        .locatedFlash(active: isLocated(item))
                        .id(resolved[item.id]?.id ?? item.id)
                }
            }
        }
    }

    // MARK: 期数（胶囊按钮）

    private var periodPill: some View {
        Button {
            showPeriods = true
        } label: {
            HStack(spacing: 6) {
                Text(periodTitle)
                    .font(.footnote.weight(.medium))
                    .lineLimit(1)
                    // 2026-12-10（老板）：「第N期 · 日期」必须完整显示。
                    // 两个键是 fixedSize（不许压缩），所以空间不够时由胶囊**等比缩小**，
                    // 而不是截成「第5期 · 12月…」。
                    .minimumScaleFactor(0.85)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .foregroundStyle(Color.primary)
            .padding(.horizontal, 10)
            .frame(minHeight: 30)
            .background(Capsule().fill(Tokens.Palette.paperElevated))
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
        }
        .buttonStyle(.press)
        .disabled(periods.isEmpty)
        .accessibilityLabel("切换往期，当前\(periodTitle)")
    }

    private var periodTitle: String {
        guard let p = selected else { return "选择期数" }
        return "第\(p.period)期 · \(Self.dateText(p.publishedAt))"
    }

    // MARK: 行（与 SongRow 同一套尺寸 + 全局点击特效；**不显示加载菊花**）

    private func row(_ item: BiliChartItem, index: Int) -> some View {
        Button {
            RowTapFlash.shared.flash(item.id)
            playRow(item, index: index)
        } label: {
            HStack(spacing: Tokens.Spacing.s) {
                Text(String(format: "%02d", item.rank))
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(item.rank <= 3 ? Tokens.Palette.vermilion : Color.secondary)
                    .frame(width: 26, alignment: .trailing)

                RemoteArtwork(url: displayCover(item), size: Tokens.Size.songRowArtwork)
                    .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.artworkSmall,
                                                style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(displayTitle(item))
                        .font(FontRole.songTitle)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Text(displaySubtitle(item))
                        .font(FontRole.songSubtitle)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: Tokens.Spacing.xs)

                Image(systemName: "play.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .frame(minHeight: Tokens.Size.songRowHeight)
            .padding(.vertical, Tokens.Spacing.xxs)
            .padding(.horizontal, Tokens.Spacing.xxs)
            .padding(.horizontal, Tokens.Spacing.pageMargin)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .tapFlashRow(item.id)
        .songListRow()
        .accessibilityLabel("第 \(item.rank) 名，\(item.title)，\(item.singer)")
        .accessibilityHint("点一下播放原曲")
    }

    // MARK: 往期

    private var periodSheet: some View {
        NavigationStack {
            List(periods) { p in
                Button {
                    showPeriods = false
                    Task { await select(p) }
                } label: {
                    HStack(spacing: Tokens.Spacing.s) {
                        Text("第\(p.period)期")
                            .font(.subheadline)
                        Spacer(minLength: 0)
                        Text(Self.dateText(p.publishedAt))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                        if p.id == selected?.id {
                            Image(systemName: "checkmark")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Tokens.Palette.vermilion)
                        }
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .listStyle(.plain)
            .navigationTitle("往期")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { showPeriods = false }
                }
            }
        }
    }

    // MARK: 数据

    private func load(kind: BiliChartKind) async {
        loading = true
        failed = false
        items = []
        do {
            let list = try await BiliChartService.shared.periods(kind)
            periods = list
            guard let target = list.first else {
                failed = true
                loading = false
                return
            }
            let newItems = try await BiliChartService.shared.chart(listID: target.id)
            withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .easeInOut(duration: 0.26)) {
                selected = target
                items = newItems
            }
            loading = false
            cache[kind] = ChartPayload(periods: list, selected: target,
                                       items: newItems, fetchedAt: Date())
            // 另一期现在就拉好：之后切 tab 是纯内存操作
            prefetchTheOther(than: kind)
            prepareChart()
        } catch {
            failed = true
            loading = false
        }
    }

    /// 切「热歌榜 / 二创榜」：**整块交叉淡变**（老板 2026-12-10 19:28：「直接找一个适配的动画得了」）。
    ///
    /// 这条口径是踩了三版换来的：
    /// - 每行各自 `offset + opacity` → 几十行各自动，参差；
    /// - 照抄广场的 `.move` 整块滑 → 这一页行高不齐（有的两行副标题），滑动中新旧块高度不同，看着更乱；
    /// - 自叠两层 → 行直接叠在一起（24s 那帧 03/05 行只剩编号）。
    ///
    /// 现在只换 `shownKind`，转场是 `.opacity`：**没有任何位移**，所有行在同一个动画里同步淡出淡入，
    /// 结构上就不可能不齐。
    ///
    /// 顺序仍然是"下一拍再换内容"：这一拍先把 body 重算提交出去（避免和数据更新挤在同一个事务里），
    /// 下一拍在 `withAnimation` 里换 `shownKind` + 数据 —— 旧块淡出、新块淡入同时发生。
    ///
    /// 连点用自增 token 兜住，只认最后一次。
    private func switchKind(to newKind: BiliChartKind) async {
        switchToken += 1
        let token = switchToken
        switching = true
        defer { if token == switchToken { switching = false } }

        // ① 有缓存就直接换 —— 不碰网络，淡变立刻开始（这是"卡一下"的修法）
        if let hit = cache[newKind], Date().timeIntervalSince(hit.fetchedAt) < Self.cacheTTL {
            apply(hit, kind: newKind)
            prefetchTheOther(than: newKind)
            return
        }

        // ② 没有缓存才走网络
        do {
            let list = try await BiliChartService.shared.periods(newKind)
            guard token == switchToken else { return }
            guard let target = list.first else {
                flash("这一期暂时取不到")
                return
            }
            let newItems = try await BiliChartService.shared.chart(listID: target.id)
            guard token == switchToken else { return }

            let payload = ChartPayload(periods: list, selected: target,
                                       items: newItems, fetchedAt: Date())
            cache[newKind] = payload
            DispatchQueue.main.async {
                guard token == self.switchToken else { return }
                self.apply(payload, kind: newKind)
            }
        } catch {
            guard token == switchToken else { return }
            flash("这一期暂时取不到，稍后再试")
        }
    }

    /// 缓存有效期：期数是按天更新的，5 分钟内不可能变
    private static let cacheTTL: TimeInterval = 300

    /// 把一期数据换到屏幕上（整块淡变）
    private func apply(_ payload: ChartPayload, kind newKind: BiliChartKind) {
        let swap = {
            self.shownKind = newKind
            self.periods = payload.periods
            self.selected = payload.selected
            self.items = payload.items
        }
        if reduceMotion {
            swap()
        } else {
            withAnimation(Tokens.Motion.pageSwap) { swap() }
        }
        prepareChart()
    }

    /// 后台把"另一个 tab"的数据也拿好（拿过且没过期就跳过）
    private func prefetchTheOther(than kind: BiliChartKind) {
        for other in BiliChartKind.allCases where other != kind {
            if let hit = cache[other], Date().timeIntervalSince(hit.fetchedAt) < Self.cacheTTL {
                continue
            }
            Task { @MainActor in
                guard let list = try? await BiliChartService.shared.periods(other),
                      let target = list.first,
                      let items = try? await BiliChartService.shared.chart(listID: target.id)
                else { return }
                // 拿回来的还是不是"当前不需要的那一期"就无所谓：缓存按 kind 存
                self.cache[other] = ChartPayload(periods: list, selected: target,
                                                 items: items, fetchedAt: Date())
            }
        }
    }

    /// 换期：同一套"留着旧的、新的淡入"，不再先清空
    private func select(_ p: BiliPeriod) async {
        guard p.id != selected?.id else { return }
        failed = false
        do {
            let newItems = try await BiliChartService.shared.chart(listID: p.id)
            withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .easeInOut(duration: 0.28)) {
                selected = p
                items = newItems
            }
            prepareChart()
        } catch {
            flash("这一期暂时取不到，稍后再试")
        }
    }

    // MARK: 播放（逐行对齐酷我 `ChartSongsView` / 网易 `NeteaseChartSongsView`）

    /// 已解析出来的整期队列（按榜单顺序）
    private var songs: [Song] {
        items.compactMap { resolved[$0.id] }
    }

    /// 本页搜索筛过之后的队列（空查询 = 整榜，与两榜同一口径）
    private var visibleSongs: [Song] {
        let q = search.committed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return songs }
        return songs.filter {
            $0.name.localizedStandardContains(q)
                || $0.singer.localizedStandardContains(q)
                || $0.album.localizedStandardContains(q)
        }
    }

    /// **播放全部 / 点行**：记一次播放 → 起播 → 打开播放页（与两榜逐字一致）
    private func play(_ list: [Song], at index: Int) {
        guard list.indices.contains(index) else { return }
        library.recordPlayed(list[index])
        RowTap.afterHighlight {
            player.play(queue: list, startAt: index)
            router.showPlayer = true
        }
    }

    /// 点行：已经预解析好就直接按整榜播；还没解析出来（刚进页面）就单独解析这一首，
    /// 失败才给一条轻提示（老板：点了歌就放歌，不弹别的东西）。
    private func playRow(_ item: BiliChartItem, index: Int) {
        if let song = resolved[item.id],
           let idx = visibleSongs.firstIndex(where: { $0.id == song.id }) {
            play(visibleSongs, at: idx)
            return
        }
        Task { @MainActor in
            guard let song = await BiliSongResolver.song(for: item) else {
                flash("没搜到《\(item.title)》的原曲")
                return
            }
            resolved[item.id] = song
            if let idx = visibleSongs.firstIndex(where: { $0.id == song.id }) {
                play(visibleSongs, at: idx)
            } else {
                play([song], at: 0)
            }
        }
    }

    /// 随机：`replaceQueue(shuffle:)`，**不打开播放页**（停在榜单页看底部悬浮条）——
    /// 这是酷我/网易两榜的既有口径，B站榜照抄，不再自己实现一遍。
    private func shufflePlay() {
        guard !visibleSongs.isEmpty else { return }
        player.replaceQueue(visibleSongs, shuffle: true)
    }

    /// 「播放全部」按钮：预解析还没出第一批时走"先解析再起播"的兜底（同样会打开播放页）
    private func playAllAction() {
        if visibleSongs.isEmpty {
            BiliChartPlayback.play(items: visibleItems,
                                   startAt: 0,
                                   shuffle: false,
                                   player: player,
                                   router: router) { flash($0) }
        } else {
            play(visibleSongs, at: 0)
        }
    }

    /// 「随机」按钮：**任何情况下都不打开播放页**（预解析没出结果时踢一下解析，等下一拍）
    private func shuffleAction() {
        if visibleSongs.isEmpty {
            prepareChart()
            return
        }
        shufflePlay()
    }

    /// 进页面就把整期后台解析好，这样点播放时队列已经是完整的
    /// （以前是"先播一首、其余慢慢补"，那一瞬间播放列表只有一首——
    ///  老板看到的"读完 30 首却没有歌 / 随机和播放全部一样"就是这个）。
    ///
    /// 2026-12-10（老板 17:44 录屏：「出现的词条会闪」）：
    /// 解析是**每 3 首回调一次**的，原来每次都直接把 `resolved` 换掉 ——
    /// 于是切完 tab 之后，屏幕上的歌名/封面会一批一批跳（榜单原名 → 搜到的原名），
    /// 看起来就是"词条在闪"。现在只在**整期都问过一遍**之后一次性换上：
    /// 中途不跳，落定只跳一次（且是在画面已经静止的时候）。
    private func prepareChart() {
        let snapshot = items
        resolved = [:]
        prepareTask?.cancel()
        prepareTask = Task { @MainActor in
            await BiliChartPlayback.prepare(items: snapshot) { map, failed in
                // 只认当前这一期，切期后不串台
                guard self.items.map(\.id) == snapshot.map(\.id) else { return }
                // 问过一遍 = 找到的 + 没找到的 覆盖整期；没到就先不换，避免逐批跳
                guard map.count + failed.count >= snapshot.count else { return }
                self.resolved = map
            }
        }
    }

    // MARK: 轻提示

    /// 与发现页同一套：1.4 秒自动消失，连点会重置计时；不挡操作、不弹窗、不关播放页
    private func flash(_ text: String) {
        Haptics.refresh()
        withAnimation(Tokens.Motion.stateChange) { toast = text }
        toastTask?.cancel()
        toastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) { toast = nil }
        }
    }

    // MARK: 小工具

    /// 行显示的三件套：**解析出来就用解析结果（看到的 = 听到的），没解析出来先显示榜单信息**
    private func displayTitle(_ item: BiliChartItem) -> String {
        resolved[item.id]?.name ?? item.title
    }

    private func displayCover(_ item: BiliChartItem) -> String {
        resolved[item.id]?.picURL ?? item.cover
    }

    private func displaySubtitle(_ item: BiliChartItem) -> String {
        guard let song = resolved[item.id] else { return subtitle(item) }
        let text = [song.singer, song.album].filter { !$0.isEmpty }.joined(separator: " · ")
        return text.isEmpty ? "未知歌手" : text
    }

    /// 榜单原始的副行（解析完成前用）
    private func subtitle(_ item: BiliChartItem) -> String {
        [item.singer, item.album]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日"
        return f
    }()

    static func dateText(_ date: Date) -> String {
        dateFormatter.string(from: date)
    }
}

// MARK: - 发现页模块用的小行
//
// 与 `DiscoverSongRow`（酷我/网易两块共用）**逐项对齐**：
//   · 名次 `%02d` + `.caption.weight(.semibold).monospacedDigit()`，前三名朱砂、其余次级色
//   · 封面 46、标题 `.body.weight(.medium)`、副行 `.caption`、行高 ≥56、右侧播放图标
//   · 不加 horizontal padding：外层 `songListCard` 已统一给 `pageMargin`
//
// 老板 2026-12-10：**点下去不显示菊花**——播放页会直接弹出，菊花纯属多余。

struct BiliChartMiniRow: View {

    let item: BiliChartItem

    var body: some View {
        HStack(spacing: Tokens.Spacing.s) {
            Text(String(format: "%02d", item.rank))
                .font(.caption.weight(.semibold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(item.rank <= 3 ? Tokens.Palette.vermilion : Color.secondary)
                .frame(width: 26, alignment: .trailing)

            RemoteArtwork(url: item.cover, size: 46)
                .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.artworkSmall,
                                            style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                Text([item.singer, item.album].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: Tokens.Spacing.xxs)

            Image(systemName: "play.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.tertiary)
        }
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }
}
