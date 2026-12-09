import SwiftUI

// MARK: - B站「全站音乐榜」详情页
//
// 老板 2026-12-09 / 12-10 三轮反馈，这一版全部对齐酷我、网易两个榜单页：
//   ① 行太挤 → 改用 `SongRow` 的**同一套尺寸**：封面 52（`Tokens.Size.songRowArtwork`）、
//      行高 72（`Tokens.Size.songRowHeight`）、上下各 4pt、字号走 `FontRole.songTitle/songSubtitle`
//   ② 点行没有全局点击特效 → 补 `RowTapFlash.shared.flash` + `.tapFlashRow(id)`（与酷我榜一致）
//   ③ 「往期」太隐蔽 → 胶囊按钮 `第N期 · 日期 ▾`
//   ④ 两个大按钮顶边 → `TextSegmentedTabs`（歌单广场同款）
//   ⑤ 缺酷我/网易有的细节 → 补「本页搜索 + N 首计数 + 搜不到提示」（`SongListHeader` 三件套）
//
// 不能补的（客观限制）：收藏爱心 / 平台胶囊 / 时长 —— 这些要等"榜单条目先解析成 Song"，
// 而 B 站接口只给曲目身份、不给音频，解析在点播那一刻才发生。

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

    @State private var resolvingAll = false
    @State private var progressText = ""
    @State private var resolvingID: String?
    @State private var alertText: String?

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

                periodPill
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
                    ForEach(visibleItems) { item in
                        row(item)
                    }
                    MiniPlayerSpacer()
                        .songListRow()
                }
            } header: {
                if !loading && !failed {
                    SongListHeader(songCount: visibleItems.count,
                                   search: $search,
                                   shownCount: visibleItems.count,
                                   onPlayAll: { Task { await playAll(shuffle: false) } },
                                   onShuffle: { Task { await playAll(shuffle: true) } }) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("共 \(items.count) 首")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                            if resolvingAll {
                                Text(progressText)
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                                    .monospacedDigit()
                            }
                        }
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
        .onChange(of: kind) { _, newValue in
            selected = nil
            search.clear()
            Task { await load(kind: newValue) }
        }
        .sheet(isPresented: $showPeriods) { periodSheet }
        .alert("提示", isPresented: alertBinding) {
            Button("好", role: .cancel) { alertText = nil }
        } message: {
            Text(alertText ?? "")
        }
    }

    // MARK: 期数（胶囊按钮）

    private var periodPill: some View {
        HStack(spacing: Tokens.Spacing.s) {
            Button {
                showPeriods = true
            } label: {
                HStack(spacing: 6) {
                    Text(periodTitle)
                        .font(.footnote.weight(.medium))
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .foregroundStyle(Color.primary)
                .padding(.horizontal, Tokens.Spacing.s)
                .frame(minHeight: 32)
                .background(Capsule().fill(Tokens.Palette.paperElevated))
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
            }
            .buttonStyle(.press)
            .disabled(periods.isEmpty)
            .accessibilityLabel("切换往期，当前\(periodTitle)")

            Spacer(minLength: 0)
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
    }

    private var periodTitle: String {
        guard let p = selected else { return "选择期数" }
        return "第\(p.period)期 · \(Self.dateText(p.publishedAt))"
    }

    // MARK: 行（与 SongRow 同一套尺寸 + 全局点击特效）

    private func row(_ item: BiliChartItem) -> some View {
        Button {
            RowTapFlash.shared.flash(item.id)
            Task { await playOne(item) }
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
                    Text(Self.subtitle(item))
                        .font(FontRole.songSubtitle)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: Tokens.Spacing.xs)

                if resolvingID == item.id {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "play.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            // 与 SongRow 完全同口径：行高 72（minHeight，随 Dynamic Type 长高）+ 上下 4pt + 左右 4pt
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
        } catch {
            failed = true
            loading = false
        }
    }

    // MARK: 播放

    private func playOne(_ item: BiliChartItem) async {
        guard resolvingID == nil, !resolvingAll else { return }
        resolvingID = item.id
        defer { resolvingID = nil }

        if let song = await BiliSongResolver.song(for: item) {
            player.play(queue: [song], startAt: 0)
            router.showPlayer = true
        } else {
            alertText = "没搜到《\(item.title)》的原曲，先跳过这首。"
        }
    }

    /// 播放全部 / 随机：范围与酷我/网易榜单页一致——**有搜索词时只播筛选结果**
    private func playAll(shuffle: Bool) async {
        let targets = visibleItems
        guard !resolvingAll, !targets.isEmpty else { return }
        resolvingAll = true
        progressText = "匹配 0/\(targets.count)"
        defer {
            resolvingAll = false
            progressText = ""
        }

        var resolved: [Song] = []
        let batchSize = 3
        var index = 0
        while index < targets.count {
            let end = min(index + batchSize, targets.count)
            let slice = Array(targets[index..<end])
            let found = await withTaskGroup(of: (Int, Song?).self) { group -> [(Int, Song?)] in
                for (offset, item) in slice.enumerated() {
                    group.addTask { (offset, await BiliSongResolver.song(for: item)) }
                }
                var acc: [(Int, Song?)] = []
                for await pair in group { acc.append(pair) }
                return acc.sorted { $0.0 < $1.0 }
            }
            for (_, song) in found {
                if let song { resolved.append(song) }
            }
            index = end
            progressText = "匹配 \(index)/\(targets.count)"
        }

        guard !resolved.isEmpty else {
            alertText = "这一期一首原曲都没匹配到，稍后再试。"
            return
        }

        player.play(queue: shuffle ? resolved.shuffled() : resolved, startAt: 0)
        router.showPlayer = true

        if resolved.count < targets.count {
            alertText = "\(targets.count - resolved.count) 首没搜到原曲，已跳过。"
        }
    }

    // MARK: 小工具

    private var alertBinding: Binding<Bool> {
        Binding(get: { alertText != nil },
                set: { if !$0 { alertText = nil } })
    }

    private static func subtitle(_ item: BiliChartItem) -> String {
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
//   · **不加** horizontal padding：外层 `songListCard` 已统一给 `pageMargin`
//
// `resolving` 为真时右侧换成菊花：发现页点行是**直接播放**（和另两块一致），
// 解析期间要有反馈，不能像点了没反应。

struct BiliChartMiniRow: View {

    let item: BiliChartItem
    var resolving: Bool = false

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

            if resolving {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: "play.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }
}
