import Foundation
import JZCore

/// 车机/蓝牙路由事件源（`CarAudioRouteMonitorLive` 实现；只发「新设备接入」事件）。
public protocol CarRouteObserving: Sendable {
    func routes() -> AsyncStream<AudioRoute>
}

/// 热门兜底的数据来源（`DiscoverRepository.loadChartSongs(force:)` 已满足）。
public protocol CarChartSongsLoading: Sendable {
    func loadChartSongs(force: Bool) async -> Result<[DisplayedTrack], AppFailure>
}

/// 「车机自动播放」开关读取口（`SettingsStore` 适配，读 `.carAutoPlay`；即改即生效）。
public protocol CarAutoPlayReading: Sendable {
    func carAutoPlayEnabled() async -> Bool
}

/// 车机自动播放协调器（K6/K7；FR-SYS-005 / FR-SET-009）：
/// 监听车机/蓝牙「新设备接入」→ 读开关/播放状态/当前曲记忆 → `CarAudioRules` 决策 →
/// 续当前曲（暂停续播/失败重试） / 恢复记忆并续播 / 无历史时热门整列兜底。
///
/// 约束：不改播放核心、不新增恢复门槛（记忆规则只在 `PlaybackMemoryRules` / `CarAudioRules`）、
/// 热门只走 `QueueStarter.playAll`（整列，绝不播单曲）、失败/空只记诊断不造假。
public actor CarAudioCoordinator {
    private let playback: any PlaybackControlling
    private let starter: any QueueStarting
    private let snapshots: any PlaybackSnapshotStoring
    private let charts: any CarChartSongsLoading
    private let settings: any CarAutoPlayReading
    private let routes: any CarRouteObserving
    private let diagnostics: any DiagnosticsPort

    private var routeTask: Task<Void, Never>?
    private var isHandling = false

    public init(playback: any PlaybackControlling,
                starter: any QueueStarting,
                snapshots: any PlaybackSnapshotStoring,
                charts: any CarChartSongsLoading,
                settings: any CarAutoPlayReading,
                routes: any CarRouteObserving,
                diagnostics: any DiagnosticsPort) {
        self.playback = playback
        self.starter = starter
        self.snapshots = snapshots
        self.charts = charts
        self.settings = settings
        self.routes = routes
        self.diagnostics = diagnostics
    }

    /// 开始监听路由；幂等（重复调用只订阅一次）。
    public func start() async {
        guard routeTask == nil else { return }
        let routes = self.routes
        routeTask = Task { [weak self] in
            for await route in routes.routes() {
                await self?.handle(route: route)
            }
        }
    }

    /// 处理一次路由事件（测试可直接调用）。
    /// actor 重入时后到的事件直接忽略并记诊断，避免同一连接事件重复起播。
    public func handle(route: AudioRoute) async {
        guard !isHandling else {
            diagnostics.record("car.autoplay:ignored:busy", level: .info)
            return
        }
        isHandling = true
        defer { isHandling = false }

        let enabled = await settings.carAutoPlayEnabled()
        guard enabled else {
            diagnostics.record("car.autoplay:ignored:disabled", level: .info)
            return
        }
        let state = await playback.snapshot()
        let hasCurrentTrack = state.currentItem != nil
        // 只有「车机/蓝牙 + 当前没有曲 + 当前不活跃」才需要读断点快照（其它情况规则直接给 .none）。
        let snapshot: PlaybackSnapshot?
        if !hasCurrentTrack, route.isCarLike, !state.phase.isActive {
            snapshot = await snapshots.load()
        } else {
            snapshot = nil
        }
        let action = CarAudioRules.action(enabled: enabled, phase: state.phase,
                                          hasCurrentTrack: hasCurrentTrack,
                                          route: route, snapshot: snapshot)
        switch action {
        case .none:
            let reason = !route.isCarLike ? "not-car" : (state.phase.isActive ? "active" : "no-action")
            diagnostics.record("car.autoplay:ignored:\(reason)", level: .info)
        case .playCurrent:
            await playback.send(.command(.play))
            diagnostics.record("car.autoplay:resume", level: .info)
        case .restore(let snapshot):
            await playback.send(.restore(snapshot))
            await playback.send(.command(.play))
            diagnostics.record("car.autoplay:restore", level: .info)
        case .playHot:
            await playHot()
        }
    }

    /// 热门兜底：整列热门交给 `QueueStarter.playAll`（origin = `.chart`）；空/失败只记诊断。
    private func playHot() async {
        switch await charts.loadChartSongs(force: false) {
        case .success(let tracks) where !tracks.isEmpty:
            await starter.playAll(tracks, origin: .chart)
            diagnostics.record("car.autoplay:hot", level: .info)
        case .success:
            diagnostics.record("car.autoplay:hot-failed:empty", level: .warning)
        case .failure(let failure):
            diagnostics.record("car.autoplay:hot-failed:\(AppFailureCode.encode(failure))",
                               level: .warning)
        }
    }
}

// MARK: - 既有类型适配（不新增第二套实现）

extension DiscoverRepository: CarChartSongsLoading {}

extension SettingsStore: CarAutoPlayReading {
    public func carAutoPlayEnabled() async -> Bool { bool(.carAutoPlay) }
}
