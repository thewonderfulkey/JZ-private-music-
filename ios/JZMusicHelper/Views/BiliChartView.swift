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
    @State private var periods: [BiliPeriod] = []
    @State private var selected: BiliPeriod?
    @State private var items: [BiliChartItem] = []
    @State private var loading = true
    @State private var failed = false
    /// 切期/切 tab 正在进行（旧内容仍然留在屏幕上，避免整屏骨架闪一下）
    @State private var switching = false
    /// 切 tab 的"第几次请求"：连点时只认最后一次回来的结果
    @State private var switchToken = 0
    /// 这一次切页的方向：true = 新的从右边进（往后切），false = 从左边进（往回切）

    // MARK: 切页动画的运行时状态（2026-12-10 18:30 老板："完全按照歌单广场做，整体换"）
    //
    // 为什么不再是 `.id` + `.transition`：上一版就是那么写的，但这里的内容在
    // `List` 的 Section 里（不是广场那种 `ScrollView` 里的一整块），
    // 懒加载的 Section 内容换身份时不一定走转场 —— 老板看到的仍然是"没换"。
    // 现在自己叠两层，把两件事在**同一个 withAnimation** 里推：
    //   · 旧层（快照）从中间滑向一侧并淡出
    //   · 新层从另一侧滑进来并淡入
    // 和广场的 `.transition(.move + .opacity)` 是同一个视觉，但不依赖容器对 transition 的支持。
    /// 切页期间留在屏幕上的旧内容快照；动画结束就置 nil
    @State private var outgoing: OutgoingChart?
    @State private var outX: CGFloat = 0
    @State private var outOpacity: Double = 1
    @State private var inX: CGFloat = 0
    @State private var inOpacity: Double = 1

    /// 切页时旧内容的快照（行 + 已经解析出来的歌），保证它滑出去时画面和切换前一致
    private struct OutgoingChart {
        let items: [BiliChartItem]
        let resolved: [String: Song]
    }

    private static let slideDistance: CGFloat = 480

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
        // 统一列表骨架（2026-12-10：老板要求 9 个列表页合并成一套）
        // —— 容器 / 吸顶 / 纸底 / 「定位」按钮 / 离开清搜索 都由它负责
        SongCollectionScaffold(search: $search,
                               locator: locator,
                               locateSongs: locateSongsForLocator,
                               current: player.currentSong) {
            listContent
        }
        .background(Tokens.Palette.paper.ignoresSafeArea())
        .navigationTitle("Bilibili全站音乐榜")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load(kind: kind) }
        .onDisappear { prepareTask?.cancel() }
        .onChange(of: kind) { _, newValue in
            // 2026-12-10（老板）：切 tab 不再把旧内容清空，改走 `switchKind` 的"留着旧的、新的到了再淡入"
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

    /// 定位用的歌（显式类型：直接写 `visibleSongs` 会让编译器在泛型参数上类型检查超时）
    private var locateSongsForLocator: [Song] { visibleSongs }

    /// 这一行是不是定位命中的那一行（抽成函数：行内联 `.map { }` 会让类型推断炸掉）
    private func isLocated(_ item: BiliChartItem) -> Bool {
        guard let song = resolved[item.id] else { return false }
        return locator.isHighlighted(song)
    }

    /// 列表内容（抽出来单独算：直接写在 body 里会让编译器类型检查超时）
    /// 列表内容（拆成两段：整段写在一起会让编译器类型推断失败）
    @ViewBuilder
    private var listContent: some View {
        chartTopSection
        chartRowsSection
    }

    @ViewBuilder
    private var chartTopSection: some View {
        Section {
            TextSegmentedTabs(options: BiliChartKind.allCases,
                              title: { $0.title },
                              selection: $kind)
                .padding(.horizontal, Tokens.Spacing.pageMargin)
                .songListRow()

            // 期数胶囊 + 「播放全部 / 随机」在下面 `chartRowsSection` 的吸顶头部里，
            // 与搜索框一起常驻（2026-12-10 老板：胶囊要完整、且与两个键同一行）。
        }
    }

    @ViewBuilder
    private var chartRowsSection: some View {
        Section {
            // 只有"第一次进来、还没有任何内容"才铺骨架；切期/切 tab 时旧内容留着（见 switchKind）
            if items.isEmpty && (loading || switching) {
                SkeletonRows(count: 10)
                    .padding(.horizontal, Tokens.Spacing.pageMargin)
                    .padding(.top, Tokens.Spacing.xs)
                    .songListRow()
            } else if items.isEmpty && failed {
                EmptyStateView(title: "B站榜单暂时取不到",
                               systemImage: "chart.bar",
                               description: "接口可能变了或网络不通，换个网络再试",
                               actionTitle: "重试") {
                    Task { await load(kind: kind) }
                }
                .padding(.horizontal, Tokens.Spacing.pageMargin)
                .padding(.top, Tokens.Spacing.xl)
                .songListRow()
            } else {
                // 整块双层：旧层滑出的同时新层滑入（老板 2026-12-10："完全按照歌单广场"）。
                ZStack(alignment: .top) {
                    if let out = outgoing {
                        rowsColumn(out.items, lookup: out.resolved, interactive: false, identified: false)
                            .offset(x: outX)
                            .opacity(outOpacity)
                    }
                    rowsColumn(visibleItems, lookup: resolved, interactive: true, identified: true)
                        .offset(x: inX)
                        .opacity(inOpacity)
                }
                // 迷你条的占位**不进切页块**：它只是底部留白，跟着滑会让底边来回抽
                MiniPlayerSpacer()
                    .songListRow()
            }
        } header: {
            // 切期 / 切 tab 时**头部一直留着**：以前 `!loading` 一挡，胶囊会瞬间消失再出现，
            // 这就是"闪"的一半来源。
            if !items.isEmpty {
                SongHeaderStack {
                    // 老板 2026-12-10（16:20）：「不同期切换按钮放在第一行，播放全部和随机按钮放在第二行」。
                    // 期数单独一行（左边），两个键另起一行靠左；B站不加平台标。
                    HStack(spacing: Tokens.Spacing.s) {
                        periodPill
                        // 2026-12-10（老板 17:44）：「B站切换并不需要菊花加载」。
                        // 这里原来挂了一个 `ProgressView`：切 tab 只是换一份已经在内存里的榜单，
                        // 转圈既不表示进度、又会在头部闪一下。去掉，切换本身由整列滑动表达。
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
                .songListRow()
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

    /// 一列行。
    ///
    /// - `lookup`：这一列该用哪份"解析结果"（旧层用自己的快照，才不会在滑出时把标题换掉）
    /// - `identified`：要不要挂 `.id(Song.id)`（定位按它滚）；旧层不挂，避免两层 id 打架
    /// - `interactive`：旧层在滑出期间不许点
    @ViewBuilder
    private func rowsColumn(_ list: [BiliChartItem],
                            lookup: [String: Song],
                            interactive: Bool,
                            identified: Bool) -> some View {
        VStack(spacing: 0) {
            if identified && list.isEmpty && !search.committed.isEmpty {
                ListNoMatchRow(query: search.committed) { search.clear() }
                    .songListRow()
            }
            ForEach(Array(list.enumerated()), id: \.element.id) { index, item in
                if identified {
                    row(item, index: index, lookup: lookup)
                        // 定位命中这一行时闪一下；行 id 用解析出来的 Song.id（定位按它滚）
                        .locatedFlash(active: isLocated(item))
                        .id(lookup[item.id]?.id ?? item.id)
                } else {
                    row(item, index: index, lookup: lookup)
                }
            }
        }
        .allowsHitTesting(interactive)
    }

    private func row(_ item: BiliChartItem, index: Int, lookup: [String: Song]) -> some View {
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

                RemoteArtwork(url: displayCover(item, lookup: lookup), size: Tokens.Size.songRowArtwork)
                    .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.artworkSmall,
                                                style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(displayTitle(item, lookup: lookup))
                        .font(FontRole.songTitle)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Text(displaySubtitle(item, lookup: lookup))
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
            prepareChart()
        } catch {
            failed = true
            loading = false
        }
    }

    /// 切「热歌榜 / 二创榜」：**和歌单广场完全同一套**动作（老板 2026-12-10 18:30：
    /// "把 Bilibili 的切换动画完全按照歌单广场的切换动画去做，整体换"）。
    ///
    /// 广场那边是一整块 `LazyVGrid` 挂 `.id` + `.transition(.move + .opacity)`，旧的滑出与新的滑入
    /// 在同一个动画里发生。这里的难点是内容在 `List` 的 Section 里 —— 上一版照抄成
    /// `.id(shownKind)` + `.transition` 之后，懒加载的 Section 内容换身份时不一定走转场，
    /// 所以看到的还是"没换"。现在改成**自己叠两层**，把两件事放进同一个 `withAnimation`：
    ///   · 旧层（切换前的快照）从 0 滑到 `-dir*480`（或相反）并淡出
    ///   · 新层从 `dir*480` 滑回 0 并淡入
    /// 视觉与广场一致，但不依赖容器对 transition 的支持。
    ///
    /// 连点用自增 token 兜住，只认最后一次。
    private func switchKind(to newKind: BiliChartKind) async {
        switchToken += 1
        let token = switchToken
        switching = true
        defer { if token == switchToken { switching = false } }

        // 往后切 = 新的从右边进
        let oldIndex = BiliChartKind.allCases.firstIndex(of: kind) ?? 0
        let newIndex = BiliChartKind.allCases.firstIndex(of: newKind) ?? 0
        let forward = newIndex >= oldIndex
        let dir: CGFloat = forward ? 1 : -1
        let distance = Self.slideDistance

        do {
            let list = try await BiliChartService.shared.periods(newKind)
            guard token == switchToken else { return }
            guard let target = list.first else {
                flash("这一期暂时取不到")
                return
            }
            let newItems = try await BiliChartService.shared.chart(listID: target.id)
            guard token == switchToken else { return }

            // 旧层就位：屏幕上是它（x=0、不透明）；新层先躲到来的那一侧外面、透明。
            // 快照用 `visibleItems`（屏幕上真正显示的那一列），不是 `items`——
            // 本页可能有搜索词，存全量会让旧层在滑出时多出几行。
            outgoing = OutgoingChart(items: visibleItems, resolved: resolved)
            outX = 0
            outOpacity = 1
            inX = dir * distance
            inOpacity = 0

            // 下一拍再一起动 —— 这一拍让旧层先以静止状态挂上去
            DispatchQueue.main.async {
                guard token == self.switchToken else { return }
                let animate = {
                    // 旧层滑走 + 淡出
                    self.outX = -dir * distance
                    self.outOpacity = 0
                    // 新层滑入 + 淡入
                    self.inX = 0
                    self.inOpacity = 1
                    // 数据在同一时刻换上：新层的内容从第一帧起就是新的一期
                    self.periods = list
                    self.selected = target
                    self.items = newItems
                }
                if reduceMotion {
                    animate()
                } else {
                    withAnimation(Tokens.Motion.pageSwap) { animate() }
                }
                // 旧层用完就摘（0.26s 动画 + 一点余量）
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
                    guard token == self.switchToken else { return }
                    self.outgoing = nil
                    self.outX = 0
                    self.outOpacity = 1
                }
                // 解析和滑入并行跑：缓存命中时它会在画面停稳前就落定
                prepareChart()
            }
        } catch {
            guard token == switchToken else { return }
            flash("这一期暂时取不到，稍后再试")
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

    /// 行显示的三件套：**解析出来就用解析结果（看到的 = 听到的），没解析出来先显示榜单信息**。
    /// `lookup` 由调用方给：当前层用 `resolved`，切页时正在滑走的旧层用它自己的快照。
    private func displayTitle(_ item: BiliChartItem, lookup: [String: Song]) -> String {
        lookup[item.id]?.name ?? item.title
    }

    private func displayCover(_ item: BiliChartItem, lookup: [String: Song]) -> String {
        lookup[item.id]?.picURL ?? item.cover
    }

    private func displaySubtitle(_ item: BiliChartItem, lookup: [String: Song]) -> String {
        guard let song = lookup[item.id] else { return subtitle(item) }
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
