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
    /// 切 tab 时整列行的水平偏移（滑出/滑入）
    @State private var slideX: CGFloat = 0
    /// 切 tab 时整列行的透明度。
    /// 2026-12-10（老板 17:44 录屏）：这里原来靠"整列滑出 460pt + 空白 + 滑入"，
    /// 实测 `List` 会把滑出去的几十行当"离开可视区"回收，屏幕先空 0.15s（那一帧整片黑），
    /// 观感就是"闪"。现在位移只走 `SlideSwitchMetrics.rowShift`，换内容的缝隙用淡变盖掉。
    @State private var rowsOpacity: Double = 1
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
                if visibleItems.isEmpty && !search.committed.isEmpty {
                    ListNoMatchRow(query: search.committed) { search.clear() }
                        .songListRow()
                }
                ForEach(Array(visibleItems.enumerated()), id: \.element.id) { index, item in
                    row(item, index: index)
                        // 定位命中这一行时闪一下；行 id 用解析出来的 Song.id（定位按它滚）
                        .locatedFlash(active: isLocated(item))
                        .id(resolved[item.id]?.id ?? item.id)
                        // 切 tab 时整列一起平移 + 淡变（滑动切换，见 `switchKind`）
                        .offset(x: slideX)
                        .opacity(rowsOpacity)
                }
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
            prepareChart()
        } catch {
            failed = true
            loading = false
        }
    }

    /// 切「热歌榜 / 二创榜」：旧内容**滑出去**、新内容**滑进来**（老板 16:44：要滑动，不要渐变）。
    ///
    /// 为什么不是整页 `TabView` 横滑：这几百行在 `List` 里，换容器会连吸顶头、定位一起重做。
    ///
    /// ── 2026-12-10 17:44 录屏后的三处修正 ─────────────────────────────────────
    /// ① **方向反了**：`dir` 的定义是"往后切 = 新内容从右边进"，滑出就该是 `-dir`。
    ///    原来写的是 `+dir`，于是热歌榜→二创榜时旧的往**右**退、新的从**左**边追进来
    ///    （老板："切换时方向也不对"）。现在向右切（二创→热歌）才从右进，反向自动镜像。
    /// ② **不能滑满一屏**：`List` 会把滑出可视区的行当"离开可视区"回收，实测 460pt 时
    ///    滑到一半整片行就没了，屏幕空 0.15s（录屏 25.43s 那一帧全黑）——这就是"闪"。
    ///    现在只走 `SlideSwitchMetrics.rowShift`，换内容的缝隙由 `rowsOpacity` 盖住。
    /// ③ **不再显示菊花**（老板："B站切换并不需要菊花加载"），见头部那条注释。
    ///
    /// 连点用自增 token 兜住，只认最后一次。
    private func switchKind(to newKind: BiliChartKind) async {
        switchToken += 1
        let token = switchToken
        switching = true
        defer { if token == switchToken { switching = false } }

        // 往左还是往右：按 tab 顺序决定方向（往后切 = 旧的左移，新的从右边进）
        let oldIndex = BiliChartKind.allCases.firstIndex(of: kind) ?? 0
        let newIndex = BiliChartKind.allCases.firstIndex(of: newKind) ?? 0
        let dir: CGFloat = newIndex >= oldIndex ? 1 : -1

        do {
            let list = try await BiliChartService.shared.periods(newKind)
            guard token == switchToken else { return }
            guard let target = list.first else {
                flash("这一期暂时取不到")
                return
            }
            let newItems = try await BiliChartService.shared.chart(listID: target.id)
            guard token == switchToken else { return }

            // ① 旧内容往"进化的反方向"退走并淡出（小位移，不触发行回收）
            withAnimation(reduceMotion ? .easeOut(duration: 0.12) : Tokens.Motion.pageOut) {
                slideX = -dir * SlideSwitchMetrics.rowShift
                rowsOpacity = 0
            }
            if !reduceMotion {
                try? await Task.sleep(nanoseconds: UInt64(SlideSwitchMetrics.holdSeconds * 1_000_000_000))
            }
            guard token == switchToken else { return }

            // ② 换数据，把新的放到反侧（此刻旧内容已经透明，屏幕上看不到这次瞬移）
            slideX = dir * SlideSwitchMetrics.rowShift
            rowsOpacity = 0
            periods = list
            selected = target
            items = newItems
            // 解析**现在**就开始，和下面 0.26s 的滑入并行跑：
            // 缓存命中时它会在画面停稳前就落定，用户看不到"标题换了一次"
            prepareChart()

            // ③ 新内容从反侧滑入
            withAnimation(reduceMotion ? .easeOut(duration: 0.12) : Tokens.Motion.pageIn) {
                slideX = 0
                rowsOpacity = 1
            }
        } catch {
            guard token == switchToken else { return }
            withAnimation(.easeOut(duration: 0.2)) {
                slideX = 0
                rowsOpacity = 1
            }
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
