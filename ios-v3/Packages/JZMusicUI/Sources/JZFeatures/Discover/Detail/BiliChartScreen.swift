import SwiftUI
import JZCore
import JZDomain
import JZUI

/// B 站榜整页（S2；FR-HOME-006/009/007/005；BILI 设计）：
/// - 顶部：标题「Bilibili全站音乐榜」（`screen.biliChart`）+ 热歌榜/二创榜两等宽按钮
///   （`discover.bili.kind.hot/creation`，默认热歌榜）+ 期数 pill（`discover.bili.period.pill`）+
///   往期按钮（`discover.bili.periods`）→ 往期 sheet；
/// - 共享列表模板（`DiscoverListScaffold`，`identifierPrefix: "discover.bili"`）：播放全部/随机/定位/
///   本页搜索/计数/失败+重试/下拉刷新/无匹配；行 rank/封面/歌名/歌手/专辑/热度 + 心形；
/// - 点行/播放全部/随机 = 当前可见整列（`origin: .chart`）；展示身份 = 榜单行（`BiliRowRules.track(from:)`）；
/// - 切换/选期/刷新失败且已有内容 → 保留旧内容 + `discoverStaleNotice`（tab/pill 仍与行同源）；
///   无内容失败 → 失败态+重试；空 chart → 失败态（`bili-chart-empty`，不造假列表）。
@MainActor
public struct BiliChartScreen: View {
    @State private var model: BiliChartModel
    @State private var showsPeriods = false
    private let player: PlayerModel
    private let favorites: FavoriteModel

    public init(repository: any DiscoverRepositoryProtocol,
                player: PlayerModel,
                favorites: FavoriteModel) {
        _model = State(initialValue: BiliChartModel(repository: repository))
        self.player = player
        self.favorites = favorites
    }

    public var body: some View {
        DiscoverListScaffold(
            hero: hero,
            phase: model.phase,
            tracks: model.tracks,
            ranks: model.ranks,
            notice: model.notice,
            rowIdentifier: "discover.bili.row",
            favoriteIdentifier: "discover.bili.row.favorite",
            favorites: favorites,
            player: player,
            origin: .chart,
            identifierPrefix: "discover.bili",
            // M8-6 T1：B 站整页保留 v3 心形+热度，但去平台胶囊（标题可用宽不再被挤到 ~104pt）。
            showsPlatformChip: false,
            rowTrailingText: { track in
                model.heatByTrack[track.id].map(DiscoverCopy.biliHeatText)
            },
            rowAccessibilityLabel: { track, rank in
                guard let rank, let heat = model.heatByTrack[track.id] else { return nil }
                return DiscoverCopy.biliRowLabel(rank: rank,
                                                 title: track.title,
                                                 artist: track.artistLine,
                                                 heat: heat)
            },
            onRetry: { Task { await model.retry() } },
            onRefresh: { await model.refresh() }
        )
        // 切榜成功后重置本页搜索/定位提示（旧版切榜清搜索；切期不清）。
        .id(model.kind.rawValue)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.start() }
        .sheet(isPresented: $showsPeriods) {
            BiliPeriodSheet(periods: model.periods,
                            selectedListID: model.currentListID,
                            onSelect: { period in
                                showsPeriods = false
                                Task { await model.selectPeriod(period) }
                            },
                            onClose: { showsPeriods = false })
        }
    }

    // MARK: - 固定 hero（标题 + 两等宽榜 tabs + 期数 pill / 往期）

    private var hero: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            DiscoverListTitleHeader(title: DiscoverCopy.bilibiliTitle,
                                    screenIdentifier: "screen.biliChart",
                                    meta: model.metaText)
            kindTabs
            periodRow
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var kindTabs: some View {
        HStack(spacing: Spacing.s) {
            ForEach(BiliChartKind.allCases) { item in
                kindTab(item)
            }
        }
    }

    private func kindTab(_ item: BiliChartKind) -> some View {
        let isSelected = model.kind == item
        let identifier = item == .hot ? "discover.bili.kind.hot" : "discover.bili.kind.creation"
        return Button {
            Task { await model.selectKind(item) }
        } label: {
            Text(item.title)
                .font(Typography.subtitle)
                .fontWeight(isSelected ? .semibold : .regular)
                .foregroundStyle(isSelected ? Palette.onAccent : Palette.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.9)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(isSelected ? Palette.accentFill : Palette.surface)
                .clipShape(RoundedRectangle(cornerRadius: Radius.row))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(model.isSwitching)
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var periodRow: some View {
        HStack(spacing: Spacing.s) {
            Button {
                showsPeriods = true
            } label: {
                HStack(spacing: Spacing.xs) {
                    Text(model.periodPillText)
                        .font(Typography.subtitle)
                        .foregroundStyle(Palette.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Image(systemName: "chevron.down")
                        .font(Typography.micro)
                        .foregroundStyle(Palette.secondaryText)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, Spacing.m)
                .frame(minHeight: 44)
                .background(Palette.surface)
                .clipShape(Capsule())
                .contentShape(Capsule())
                .opacity(model.periods.isEmpty ? 0.45 : 1)
            }
            .buttonStyle(.plain)
            .disabled(model.periods.isEmpty || model.isSwitching)
            .accessibilityLabel(model.periodPillText)
            .accessibilityIdentifier("discover.bili.period.pill")
            Spacer(minLength: Spacing.s)
            Button {
                showsPeriods = true
            } label: {
                Text(DiscoverCopy.biliPeriods)
                    .font(Typography.subtitle)
                    .foregroundStyle(Palette.accent)
                    .frame(minHeight: 44)
                    .padding(.horizontal, Spacing.s)
                    .contentShape(Rectangle())
                    .opacity(model.periods.isEmpty ? 0.45 : 1)
            }
            .buttonStyle(.plain)
            .disabled(model.periods.isEmpty || model.isSwitching)
            .accessibilityIdentifier("discover.bili.periods")
        }
    }
}
