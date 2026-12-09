import SwiftUI

// MARK: - B站「全站音乐榜」详情页
//
// 老板 2026-12-09 两轮反馈：
//   ① 发现页模块的数字要和酷我/网易一致（朱砂色两位数名次）→ 见 `BiliChartMiniRow`
//   ② 详情页「每首歌非常拥挤，参考网易云榜单和酷我榜单」→ 行改为与 `DiscoverSongRow` 同款：
//      26pt 名次位 + 46pt 封面 + 名/副行 + 右侧播放图标，行高 ≥56，左右留 `pageMargin`
//   ③ 「往期」太隐蔽、样式难看 → 改成一颗**胶囊按钮**（第N期 · 日期 ▾），放在 tabs 下面
//   ④ 两个大按钮顶到屏幕边 → 换成 App 里已有的 `TextSegmentedTabs`（歌单广场「酷我|网易」同款）
//
// 版式口径全部复用现有组件，不另造一套：
//   · 切换：`TextSegmentedTabs`
//   · 播放全部 / 随机：`PlayAllButtons`（文字不省略，宽度按内容固定）
//   · 行：与酷我/网易榜单行同一套间距与字号
//   · 列表容器：`songListSurface()` + 每行自带 `pageMargin`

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
                TextSegmentedTabs(options: BiliChartKind.allCases,
                                  title: { $0.title },
                                  selection: $kind)
                    .padding(.horizontal, Tokens.Spacing.pageMargin)
                    .songListRow()

                periodPill
                    .songListRow()

                actionBar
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
                    ForEach(items) { item in
                        row(item)
                    }
                    MiniPlayerSpacer()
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
            Task { await load(kind: newValue) }
        }
        .sheet(isPresented: $showPeriods) { periodSheet }
        .alert("提示", isPresented: alertBinding) {
            Button("好", role: .cancel) { alertText = nil }
        } message: {
            Text(alertText ?? "")
        }
    }

    // MARK: 期数（可见的胶囊按钮，不再是一行小字）

    private var periodPill: some View {
        HStack(spacing: Tokens.Spacing.s) {
            Button {
                // 第三十三轮口径：普通点击不给触觉，反馈统一走 `.press` 的视觉高亮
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

    // MARK: 播放全部 / 随机

    private var actionBar: some View {
        HStack(spacing: Tokens.Spacing.s) {
            PlayAllButtons(isEnabled: !items.isEmpty && !resolvingAll) {
                Task { await playAll(shuffle: false) }
            } onShuffle: {
                Task { await playAll(shuffle: true) }
            }

            if resolvingAll {
                Text(progressText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
    }

    // MARK: 行（与酷我/网易榜单行同款：名次 + 46 封面 + 名/副行 + 播放图标）

    private func row(_ item: BiliChartItem) -> some View {
        Button {
            Task { await playOne(item) }
        } label: {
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
                    Text(Self.subtitle(item))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: Tokens.Spacing.xxs)

                if resolvingID == item.id {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "play.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(minHeight: 56)
            .padding(.horizontal, Tokens.Spacing.pageMargin)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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

    /// 播放全部 / 随机：先把整期匹配成可播队列（3 路并发），再起播
    private func playAll(shuffle: Bool) async {
        guard !resolvingAll, !items.isEmpty else { return }
        resolvingAll = true
        progressText = "匹配 0/\(items.count)"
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
            progressText = "匹配 \(index)/\(all.count)"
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
// 与 `DiscoverSongRow` **逐项对齐**（老板 2026-12-09：「数字颜色和酷我以及网易的不一样，想要保持一致」）：
//   · 名次：`%02d` + `.caption.weight(.semibold).monospacedDigit()`，前三名朱砂色，其余次级色
//   · 封面 46、标题 `.body.weight(.medium)`、副行 `.caption`
//   · 行高 ≥56，右侧播放图标
// 这里**不加** horizontal padding：外层 `songListCard` 已经统一给 `pageMargin`（与另两块一致）。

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
