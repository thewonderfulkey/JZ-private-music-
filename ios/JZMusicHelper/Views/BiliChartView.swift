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

    @State private var kind: BiliChartKind = .hot
    @State private var periods: [BiliPeriod] = []
    @State private var selected: BiliPeriod?
    @State private var items: [BiliChartItem] = []
    @State private var loading = true
    @State private var failed = false
    @State private var showPeriods = false

    /// 本页搜索（与酷我/网易榜单页同一套：只筛这一页，不改队列口径）
    @State private var search = ListSearchState()

    /// 轻提示（**不挡路、不拦操作、不关播放页**）
    ///
    /// 老板 2026-12-10 新包录屏：「明明取流取到了歌曲……为什么要给我自动弹出跳过，关闭了播放页」。
    /// 原来这里挂的是 `.alert(...)`：模态弹窗会打断操作，还会把刚弹出来的播放页顶掉。
    /// 现在改成和发现页同一个 `ToastView`（1.4 秒自己消失，不吃点击），而且只在
    /// "点的那首真的没搜到"时用——解析失败的其它条目改成行上标注（`failedIDs`）。
    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?

    /// 整期预解析里"没找到原曲"的条目 id（行上标注，不弹窗）
    @State private var failedIDs: Set<String> = []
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
        List {
            Section {
                TextSegmentedTabs(options: BiliChartKind.allCases,
                                  title: { $0.title },
                                  selection: $kind)
                    .padding(.horizontal, Tokens.Spacing.pageMargin)
                    .songListRow()

                // 老板 2026-12-10：期数筛选和「播放全部 / 随机」必须在**同一行**；
                // 按钮用紧凑版（只缩内边距与高度，文字完整），左边期数胶囊按需截断。
                HStack(spacing: Tokens.Spacing.s) {
                    periodPill
                    Spacer(minLength: Tokens.Spacing.xs)
                    PlayAllButtons(isEnabled: !visibleItems.isEmpty,
                                   compact: true) {
                        playAll(shuffle: false)
                    } onShuffle: {
                        playAll(shuffle: true)
                    }
                }
                .padding(.horizontal, Tokens.Spacing.pageMargin)
                .songListRow()
            }

            Section {
                if loading {
                    SkeletonRows(count: 10)
                        .padding(.horizontal, Tokens.Spacing.pageMargin)
                        .padding(.top, Tokens.Spacing.xs)
                        .songListRow()
                } else if failed {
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
                    }
                    MiniPlayerSpacer()
                        .songListRow()
                }
            } header: {
                if !loading && !failed {
                    SongListHeader(songCount: visibleItems.count,
                                   search: $search,
                                   showsPlayAll: false,
                                   shownCount: visibleItems.count) {
                        Text("共 \(items.count) 首")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    .songListRow()
                }
            }
        }
        .songListSurface()
        .readableWidth()
        .scrollIndicators(.hidden)
        .background(Tokens.Palette.paper.ignoresSafeArea())
        .navigationTitle("Bilibili全站音乐榜")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load(kind: kind) }
        .onDisappear { prepareTask?.cancel() }
        .onChange(of: kind) { _, newValue in
            selected = nil
            search.clear()
            Task { await load(kind: newValue) }
        }
        .sheet(isPresented: $showPeriods) { periodSheet }
        .overlay(alignment: .bottom) {
            if let toast {
                ToastView(text: toast)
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
                    .minimumScaleFactor(0.9)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .foregroundStyle(Color.primary)
            .padding(.horizontal, Tokens.Spacing.s)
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
            play(at: index)
        } label: {
            HStack(spacing: Tokens.Spacing.s) {
                Text(String(format: "%02d", item.rank))
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(item.rank <= 3 ? Tokens.Palette.vermilion : Color.secondary)
                    .frame(width: 26, alignment: .trailing)

                RemoteArtwork(url: item.cover, size: Tokens.Size.songRowArtwork)
                    .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.artworkSmall,
                                                style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title)
                        .font(FontRole.songTitle)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Text(subtitle(item))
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
            selected = target
            items = try await BiliChartService.shared.chart(listID: target.id)
            loading = false
            prepareChart()
        } catch {
            failed = true
            loading = false
        }
    }

    private func select(_ p: BiliPeriod) async {
        guard p.id != selected?.id else { return }
        selected = p
        loading = true
        failed = false
        items = []
        do {
            items = try await BiliChartService.shared.chart(listID: p.id)
            loading = false
            prepareChart()
        } catch {
            failed = true
            loading = false
        }
    }

    // MARK: 播放

    /// 点行：**点了就放，不弹任何东西**（老板 2026-12-10）。
    /// 队列由 `BiliChartPlayback` 用"已经预解析好的整期"一次组好。
    private func play(at index: Int) {
        BiliChartPlayback.play(items: visibleItems,
                               startAt: index,
                               shuffle: false,
                               player: player,
                               router: router) { message in
            flash(message)
        }
    }

    /// 播放全部 / 随机。
    ///
    /// 老板 2026-12-10：「酷我和网易榜单都是对的，但是这个 Bilibili 新模块随机还是和播放全部一样」。
    /// 以前这里两个按钮都传 `startAt: 0`，随机永远从第 1 名开始——现在 `shuffle` 会在整期里
    /// 随机挑起点（与全局 `replaceQueue(shuffle:)` 同一语义），起播后再切到随机模式。
    private func playAll(shuffle: Bool) {
        BiliChartPlayback.play(items: visibleItems,
                               startAt: 0,
                               shuffle: shuffle,
                               player: player,
                               router: router) { message in
            flash(message)
        }
    }

    /// 进页面就把整期后台解析好（有缓存），并把"没找到原曲"的行标出来。
    ///
    /// 为什么要在进页面时就做：以前是"点了播放全部才开始解析，先播一首、其余 29 首慢慢补"，
    /// 那一瞬间播放列表里只有一首——老板看到的就是"读完 30 首却没有歌 / 随机和播放全部一样"。
    private func prepareChart() {
        let snapshot = items
        failedIDs = []
        prepareTask?.cancel()
        prepareTask = Task { @MainActor in
            await BiliChartPlayback.prepare(items: snapshot) { failed in
                // 只标当前这一期还在显示的条目，切期后不串台
                guard self.items.map(\.id) == snapshot.map(\.id) else { return }
                self.failedIDs = failed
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

    /// 副行：歌手 · 专辑；**解析失败的行在这里直接标「没找到原曲」（看得见、不弹窗）**
    private func subtitle(_ item: BiliChartItem) -> String {
        let base = [item.singer, item.album]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        guard failedIDs.contains(item.id) else { return base }
        return base.isEmpty ? "没找到原曲" : base + " · 没找到原曲"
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
