import Foundation
import Observation
import JZCore
import JZDomain

/// B 站榜整页模型（S2；FR-HOME-006/009/007/005）：
///
/// - 默认热歌榜（`kind = .hot`，旧线上口径）；可切二创榜（`.creation`）；可选往期（`selectedPeriod`）；
/// - **展示与选中永远同源**：`kind` / `selectedPeriod` / `periods` / `page` / `tracks` 只在一次成功结果后
///   一起提交（commit-on-success）；已有内容时切换/选期/刷新**不清空、不闪空屏**，失败保留旧内容 +
///   `FailureCopy.discoverStaleNotice`，tab/pill 仍与展示内容一致；无内容时失败 → `.failed` + 重试；
/// - 首次加载/切榜/选期只调一次 `loadBiliChartPage`（仓库内部管 `all_period` + `music_list`，`force` 时
///   各 1 次请求）；成功后用 `loadBiliPeriods(force: false)` 读回刚写的今日缓存（0 网络）补全往期列表；
///   失败时不读回（避免 periods 阶段失败时再发一次必败请求）；
/// - 下拉刷新 `force=true`：当前跟随最新期 → 重查期数并切到新最新期；当前在往期 → 保持该期（若该期已不在
///   新期数中仓库回 `bili-period-missing` → 旧内容 + notice）；
/// - 用 `generation` 丢弃过期响应（快速切榜/切期/刷新的旧结果不覆盖新选择）；
/// - 行身份只经 `BiliRowRules.track(from:)`（唯一映射），rank 取官方 `item.rank`、热度取 `item.heat`。
@MainActor
@Observable
public final class BiliChartModel {
    /// 当前展示的榜（成功提交；与行内容同源）。
    public private(set) var kind: BiliChartKind = .hot
    public private(set) var periods: [BiliPeriod] = []
    public private(set) var selectedPeriod: BiliPeriod?
    public private(set) var page: BiliChartPage?
    public private(set) var phase: DiscoverListPhase = .loading
    public private(set) var notice: String?
    public private(set) var tracks: [DisplayedTrack] = []
    public private(set) var ranks: [TrackID: Int] = [:]
    public private(set) var heatByTrack: [TrackID: Int] = [:]
    /// 正在加载新榜/新期/刷新（UI 可禁用 tabs/往期避免并发点击；旧内容保持可见到成功提交）。
    public private(set) var isSwitching = false

    private let repository: any DiscoverRepositoryProtocol

    @ObservationIgnored private var started = false
    @ObservationIgnored private var generation = 0
    /// true = 跟随最新期（切榜/初始/选最新期）；false = 用户手动选了往期（刷新不跳回最新）。
    @ObservationIgnored private var followsLatest = true

    public init(repository: any DiscoverRepositoryProtocol) {
        self.repository = repository
    }

    // MARK: - 展示投影

    public var total: Int { tracks.count }

    /// 加载/失败写真实来源；有内容写「共 N 首 · Bilibili全站音乐榜」。
    public var metaText: String {
        tracks.isEmpty ? DiscoverCopy.bilibiliChartSource : DiscoverCopy.biliChartMeta(total)
    }

    /// 期数 pill：`第N期 · M月D日更新`（`BiliPeriodRules.dateText` 固定东八区）；未知时占位「选择期数」。
    public var periodPillText: String {
        if let period = selectedPeriod ?? page?.periodValue {
            return DiscoverCopy.biliPeriodPill(period: period.period,
                                               dateText: BiliPeriodRules.dateText(period.publishedAt))
        }
        return DiscoverCopy.biliPeriodPlaceholder
    }

    /// 往期按年分组（年降序、组内期降序；B 线 `BiliPeriodRules.sections`）。
    public var periodSections: [BiliPeriodSection] {
        BiliPeriodRules.sections(periods)
    }

    public var currentListID: Int? {
        selectedPeriod?.listID ?? page?.listID
    }

    // MARK: - 入口动作

    public func start() async {
        guard !started else { return }
        started = true
        await reload(targetKind: kind, targetListID: nil, force: false, keepContent: false)
    }

    /// 切榜（热歌/二创）：已显示旧内容时不清空，成功才提交新榜；失败保留旧榜 + notice（tab/pill 仍同源）。
    public func selectKind(_ newKind: BiliChartKind) async {
        guard newKind != kind, !isSwitching else { return }
        if tracks.isEmpty {
            kind = newKind
            followsLatest = true
            selectedPeriod = nil
            notice = nil
            phase = .loading
            await reload(targetKind: newKind, targetListID: nil, force: false, keepContent: false)
        } else {
            await reload(targetKind: newKind, targetListID: nil, force: false, keepContent: true)
        }
    }

    /// 选往期：已显示旧内容时不清空，成功才提交新期；失败保留旧期 + notice（pill 仍与行同源）。
    /// 当前处于失败态（无内容）时先切到目标期并显示骨架，失败则停在目标期可重试。
    public func selectPeriod(_ period: BiliPeriod) async {
        guard !isSwitching else { return }
        if !tracks.isEmpty, selectedPeriod?.listID == period.listID { return }
        if tracks.isEmpty {
            selectedPeriod = period
            followsLatest = period.listID == periods.first?.listID
            notice = nil
            phase = .loading
            await reload(targetKind: kind, targetListID: period.listID, force: false, keepContent: false)
        } else {
            await reload(targetKind: kind, targetListID: period.listID, force: false, keepContent: true)
        }
    }

    /// 下拉刷新：强制绕过缓存；跟随最新期 → 发现新期并切到最新；在往期 → 保持该期强制重取。
    /// 已有内容时保留旧内容，失败 → 旧内容 + `discoverStaleNotice`（不闪骨架/不清空）。
    public func refresh() async {
        guard !isSwitching else { return }
        let target = followsLatest ? nil : selectedPeriod?.listID
        await reload(targetKind: kind, targetListID: target, force: true, keepContent: true)
    }

    /// 失败态 / notice 重试：按当前 kind + 目标期强制重取；已有内容（notice）时保留旧内容，失败保留 notice。
    public func retry() async {
        guard !isSwitching else { return }
        let target = followsLatest ? nil : selectedPeriod?.listID
        await reload(targetKind: kind, targetListID: target, force: true, keepContent: !tracks.isEmpty)
    }

    // MARK: - 加载（commit-on-success）

    private func reload(targetKind: BiliChartKind,
                        targetListID: Int?,
                        force: Bool,
                        keepContent: Bool) async {
        generation += 1
        let token = generation
        isSwitching = true
        defer {
            if token == generation {
                isSwitching = false
            }
        }
        if !keepContent {
            phase = .loading
        }
        // 仓库内部：periods（force 时绕缓存）→ 选期（nil=最新）→ chart（按 listID / force 绕缓存）。
        let outcome = await repository.loadBiliChartPage(kind: targetKind,
                                                         listID: targetListID,
                                                         force: force)
        guard token == generation else { return }
        switch outcome {
        case .success(let newPage):
            var newPeriods = periods
            let periodsOutcome = await repository.loadBiliPeriods(kind: targetKind, force: false)
            guard token == generation else { return }
            if case .success(let list) = periodsOutcome {
                newPeriods = list
            }
            apply(newPage, periods: newPeriods)
        case .failure(let failure):
            if keepContent, !tracks.isEmpty {
                notice = FailureCopy.discoverStaleNotice
            } else {
                // 无内容可保留：进入失败态（重试按 kind + selectedPeriod 再取）。
                kind = targetKind
                if targetListID == nil {
                    followsLatest = true
                    selectedPeriod = nil
                }
                notice = nil
                phase = .failed(failure)
            }
        }
    }

    /// 一次成功结果原子提交：kind / periods / selected / page / tracks / ranks / heat 全部同源。
    private func apply(_ newPage: BiliChartPage, periods newPeriods: [BiliPeriod]) {
        let mappedTracks = newPage.items.map { BiliRowRules.track(from: $0) }
        var nextRanks: [TrackID: Int] = [:]
        var nextHeat: [TrackID: Int] = [:]
        for (item, track) in zip(newPage.items, mappedTracks) {
            nextRanks[track.id] = item.rank
            nextHeat[track.id] = item.heat
        }
        kind = newPage.kind
        periods = newPeriods
        selectedPeriod = newPage.periodValue
        page = newPage
        tracks = mappedTracks
        ranks = nextRanks
        heatByTrack = nextHeat
        notice = nil
        if let latest = newPeriods.first {
            followsLatest = newPage.listID == latest.listID
        }
        phase = newPage.items.isEmpty ? .empty : .ready
    }
}
