import Foundation
import JZCore
import JZDomain

/// `AppContainer` 的 M7-S2 心动装配（拆文件满足 G06；组合根仍唯一在 App 层）。
///
/// 两条路径只在这里分叉（计划 §8.3 / §4.10）：
/// - 真实路径：`HeartbeatSignalCollector`（收藏/下载/搜索日期/导入快照/播放事件）+ 真实 `SearchEngine`
///   + 发现页热榜（`DiscoverRepository.loadChartSongs(force: false)` 复用当日缓存）；
/// - demo 路径（仅 DEBUG + `JZ_DEMO=1`）：`DemoHeartbeatSignals` / `DemoHeartbeatSearch` / 失败热榜口，
///   取流/音频/热榜/队列仍复用现有 demo 件；**引擎 / 规则 / `PlaybackEngine` / `PlayerModel` 不换**。
/// `JZ_HEARTBEAT_FAST=1` 只选择 `HeartbeatTiming.demo`；产品稳态恒为 `.standard`。
/// UI 用例另有 `JZ_HEARTBEAT_RESET=1`（仅 DEBUG + demo）：启动时经真实端口清空不感兴趣并把
/// 播放模式复位为列表循环，避免跨用例残留；产品/真机不认。
struct HeartbeatServices {
    let engine: HeartbeatEngine
    let recorder: HeartbeatPlayRecorder
    let store: HeartbeatSignalStore
}

extension AppContainer {
    /// 构造心动唯一引擎 + 播放事件记录器；`AppContainer` 只存结果并注入 `PlayerModel` / `SettingsModel`。
    @MainActor
    static func makeHeartbeatServices(
        demo: Bool,
        files: any FileStore,
        library: LibraryStore,
        downloads: any DownloadServing,
        search: any SearchServing,
        hot: any HeartbeatHotChartReading,
        streams: any StreamServing,
        settings: SettingsStore,
        playback: PlaybackEngine,
        diagnostics: any DiagnosticsPort
    ) -> HeartbeatServices {
        let store = HeartbeatSignalStore(files: files, diagnostics: diagnostics)
        #if DEBUG
        if demo {
            return makeDemoHeartbeatServices(hot: hot, streams: streams,
                                             settings: settings, playback: playback,
                                             diagnostics: diagnostics, store: store)
        }
        #endif
        let signals = HeartbeatSignalCollector(
            favorites: library,
            downloads: downloads,
            search: library,
            playlists: ImportedPlaylistSnapshotReader(files: files, diagnostics: diagnostics),
            plays: store,
            clock: Date.init
        )
        let engine = HeartbeatEngine(
            signals: signals,
            hot: hot,
            search: search,
            streams: HeartbeatStreamResolver(streams: streams),
            settings: settings,
            store: store,
            playback: playback,
            diagnostics: diagnostics,
            clock: Date.init,
            timing: .standard
        )
        let recorder = HeartbeatPlayRecorder(playback: playback, store: store, clock: Date.init)
        return HeartbeatServices(engine: engine, recorder: recorder, store: store)
    }

    /// 启动顺序（T11）：先注入下一首 provider，再起事件记录，最后启动引擎。
    /// `playback.start()` 之后、`seedDemoQueueIfNeeded()` 之前调用（见 `JZMusicApp`）。
    /// UI 用例（`JZ_HEARTBEAT_RESET=1`，仅 DEBUG + demo）在此先经真实端口复位演示状态。
    func startHeartbeatTasks() async {
        #if DEBUG
        if isDemo, ProcessInfo.processInfo.environment["JZ_HEARTBEAT_RESET"] == "1" {
            await heartbeat.store.restoreDislikes()
            await playback.send(.command(.setMode(.repeatAll)))
        }
        #endif
        await playback.setHeartbeatNext(heartbeat.engine)
        await heartbeat.recorder.start()
        await heartbeat.engine.start()
    }

    #if DEBUG
    /// demo 只替换外部端口（信号 / 候选搜索 / 失败热榜口），引擎与规则仍为真实实现。
    @MainActor
    private static func makeDemoHeartbeatServices(
        hot: any HeartbeatHotChartReading,
        streams: any StreamServing,
        settings: SettingsStore,
        playback: PlaybackEngine,
        diagnostics: any DiagnosticsPort,
        store: HeartbeatSignalStore
    ) -> HeartbeatServices {
        let scenario = DemoHeartbeatScenario.resolve()
        let chart: any HeartbeatHotChartReading = scenario == .planFail
            ? DemoHeartbeatHotFailure()
            : hot
        let engine = HeartbeatEngine(
            signals: DemoHeartbeatSignals(scenario: scenario),
            hot: chart,
            search: DemoHeartbeatSearch(scenario: scenario),
            streams: HeartbeatStreamResolver(streams: streams),
            settings: settings,
            store: store,
            playback: playback,
            diagnostics: diagnostics,
            clock: Date.init,
            timing: DemoHeartbeatScenario.timing()
        )
        let recorder = HeartbeatPlayRecorder(playback: playback, store: store, clock: Date.init)
        return HeartbeatServices(engine: engine, recorder: recorder, store: store)
    }
    #endif
}
