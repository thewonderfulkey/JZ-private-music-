import SwiftUI

// MARK: - B站「全站音乐榜」详情页
//
// 老板 2026-12-09 定的版式：
//   · 上面**两个按钮**：热歌榜 / 二创榜，文字必须完整显示、不许出现省略号
//   · 两榜都有**不同期**可选（数据来自 all_period，0 额外请求）
//   · 都要有「播放全部」和「随机」
//   · 只放原曲：点行 / 播放全部都先走四平台搜索匹配，匹配不上就提示，**不凑数**
//
// 期数换了才拉曲目；同一期走 `BiliChartService` 的缓存，不重复请求。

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

    @State private var resolvingAll = false
    @State private var progressText = ""
    @State private var resolvingID: String?
    @State private var alertText: String?

    var body: some View {
        List {
            Section {
                kindPicker
                    .songListRow()
                periodBar
                    .songListRow()
                actionBar
                    .songListRow()
            }

            Section {
                if loading {
                    SkeletonRows(count: 10)
                        .padding(.top, Tokens.Spacing.xs)
                        .songListRow()
                } else if failed {
                    EmptyStateView(title: "B站榜单暂时取不到",
                                   systemImage: "chart.bar",
                                   description: "接口可能变了或网络不通，换个网络再试",
                                   actionTitle: "重试") {
                        Task { await load(kind: kind) }
                    }
                    .padding(.top, Tokens.Spacing.xl)
                    .songListRow()
                } else {
                    ForEach(items) { item in
                        row(item)
                    }
                    MiniPlayerSpacer()
                        .songListRow()
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Bilibili全站音乐榜")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load(kind: kind) }
        .onChange(of: kind) { _, newValue in
            selected = nil
            Task { await load(kind: newValue) }
        }
        .sheet(isPresented: $showPeriods) { periodSheet }
        .alert("提示", isPresented: alertBinding) {
            Button("好", role: .cancel) { alertText = nil }
        } message: {
            Text(alertText ?? "")
        }
    }

    // MARK: 两个按钮（文字完整，不省略）

    private var kindPicker: some View {
        HStack(spacing: Tokens.Spacing.s) {
            ForEach(BiliChartKind.allCases) { option in
                Button {
                    guard kind != option else { return }
                    kind = option
                } label: {
                    Text(option.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
                                .fill(kind == option
                                      ? Tokens.Palette.vermilion.opacity(0.14)
                                      : Color.primary.opacity(0.06))
                        )
                        .foregroundStyle(kind == option ? Tokens.Palette.vermilion : Color.primary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, Tokens.Spacing.xxs)
    }

    // MARK: 期数

    private var periodBar: some View {
        HStack(spacing: Tokens.Spacing.xs) {
            if let p = selected {
                Text("第\(p.period)期 · \(Self.dateText(p.publishedAt))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            } else {
                Text("—")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            Spacer()
            Button("往期") { showPeriods = true }
                .font(.footnote)
                .foregroundStyle(Tokens.Palette.vermilion)
                .disabled(periods.isEmpty)
        }
    }

    // MARK: 播放全部 / 随机

    private var actionBar: some View {
        HStack(spacing: Tokens.Spacing.m) {
            Button {
                Task { await playAll(shuffle: false) }
            } label: {
                Label("播放全部", systemImage: "play.fill")
                    .font(.footnote.weight(.medium))
            }
            .buttonStyle(.plain)
            .foregroundStyle(Tokens.Palette.vermilion)
            .opacity(resolvingAll || items.isEmpty ? 0.4 : 1)
            .disabled(resolvingAll || items.isEmpty)

            Button {
                Task { await playAll(shuffle: true) }
            } label: {
                Label("随机", systemImage: "shuffle")
                    .font(.footnote.weight(.medium))
            }
            .buttonStyle(.plain)
            .foregroundStyle(Tokens.Palette.vermilion)
            .opacity(resolvingAll || items.isEmpty ? 0.4 : 1)
            .disabled(resolvingAll || items.isEmpty)

            Spacer()

            if resolvingAll {
                Text(progressText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    // MARK: 行

    private func row(_ item: BiliChartItem) -> some View {
        Button {
            Task { await playOne(item) }
        } label: {
            HStack(spacing: Tokens.Spacing.s) {
                Text("\(item.rank)")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.tertiary)
                    .frame(width: 24, alignment: .trailing)

                RemoteArtwork(url: item.cover, size: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                    Text(Self.subtitle(item))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: Tokens.Spacing.xs)

                if resolvingID == item.id {
                    ProgressView().controlSize(.mini)
                } else {
                    Text("\(CountFormat.short(item.heat))热")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .songListRow()
    }

    // MARK: 往期

    private var periodSheet: some View {
        NavigationStack {
            List(periods) { p in
                Button {
                    showPeriods = false
                    Task { await select(p) }
                } label: {
                    HStack {
                        Text("第\(p.period)期")
                            .font(.subheadline)
                        Spacer()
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

    /// 播放全部 / 随机：先把整期匹配成可播队列（3 路并发），再起播。
    private func playAll(shuffle: Bool) async {
        guard !resolvingAll, !items.isEmpty else { return }
        resolvingAll = true
        progressText = "正在匹配 0/\(items.count)"
        defer {
            resolvingAll = false
            progressText = ""
        }

        var resolved: [Song] = []
        let all = items
        let batchSize = 3
        var index = 0
        while index < all.count {
            let end = min(index + batchSize, all.count)
            let slice = Array(all[index..<end])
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
            progressText = "正在匹配 \(index)/\(all.count)"
        }

        guard !resolved.isEmpty else {
            alertText = "这一期一首原曲都没匹配到，稍后再试。"
            return
        }

        player.play(queue: shuffle ? resolved.shuffled() : resolved, startAt: 0)
        router.showPlayer = true

        if resolved.count < all.count {
            alertText = "\(all.count - resolved.count) 首没搜到原曲，已跳过。"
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
// 模块只展示前 21 首；点行直接进详情页（匹配取流在详情页里做，避免发现页里出现转圈行）。

struct BiliChartMiniRow: View {

    let item: BiliChartItem

    var body: some View {
        HStack(spacing: Tokens.Spacing.s) {
            Text("\(item.rank)")
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.tertiary)
                .frame(width: 24, alignment: .trailing)

            RemoteArtwork(url: item.cover, size: 44)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Text([item.singer, item.album].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: Tokens.Spacing.xs)

            Text("\(CountFormat.short(item.heat))热")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .monospacedDigit()
        }
        .contentShape(Rectangle())
    }
}
