import Foundation
import JZCore
import JZDomain
import JZFeatures
import JZNetwork
import JZPlatform
import JZAudio

/// `AppContainer` 的 M7-S1 识曲装配（拆文件满足 G06；组合根仍唯一在 App 层）。
///
/// 两条路径只在这里分叉：
/// - 真实路径（Release 与 DEBUG 非 demo）：真实麦克风采集 + 酷狗/网易适配器 + 指纹桥 + 真实节拍；
/// - demo 路径（仅 DEBUG + `JZ_DEMO=1`）：`DemoRecognize*` 离线件（不碰真实麦克风/网络）；
///   但 `history`（真实 `LibraryStore`）、`settings`（真实 `SettingsStore`）、
///   `playback pauser`（真实 `PlaybackRecognizePauser`）两条路径共用，保证写读一致、设置同源、demo 也能暂停。
extension AppContainer {
    /// 构造识曲引擎与 Feature 侧唯一模型；AppContainer 只存结果并注入 `RootShellView`。
    @MainActor
    static func makeRecognizeServices(
        demo: Bool,
        settings: SettingsStore,
        library: LibraryStore,
        search: any SearchServing,
        network: any HTTPTransport,
        session: any RecognitionCaptureSessionPort,
        playback: PlaybackEngine,
        starter: QueueStarter,
        diagnostics: any DiagnosticsPort,
        factory: FeatureFactory,
        favorites: FavoriteModel
    ) -> (engine: any RecognizeControlling, model: RecognizeModel) {
        // T107：系统实时活动发布端口（ActivityKit 只在 App 适配器；两条路径共用同一适配器；
        // demo 也只在 App 非 active 时才真正请求，不影响 UI 用例的前台路径）。
        let activity = RecognizeActivityPublisherLive(diagnostics: diagnostics)
        #if DEBUG
        if demo {
            let scenario = DemoRecognizeScenario.resolve()
            // 可选：demo 启动清一次识曲历史（仍走同一个 LibraryStore；供历史用例确定性）。
            if ProcessInfo.processInfo.environment["JZ_RECOGNIZE_RESET_HISTORY"] == "1" {
                Task { await library.clearRecognizeHistory() }
            }
            let engine: any RecognizeControlling = RecognizeEngine(
                capture: DemoRecognizeCapture(scenario: scenario),
                kugou: DemoRecognizeKugou(scenario: scenario),
                netease: DemoRecognizeNetease(scenario: scenario),
                search: DemoRecognizeSearch(scenario: scenario),
                history: library,
                clock: DemoRecognizeTicker(),
                playback: PlaybackRecognizePauser(playback: playback),
                diagnostics: diagnostics
            )
            let model: RecognizeModel = factory.makeRecognizeModel(
                engine: engine, starter: starter, settings: settings,
                settingsOpener: DemoSettingsOpener(), activity: activity,
                favorites: favorites)
            return (engine: engine, model: model)
        }
        #endif
        let engine: any RecognizeControlling = RecognizeEngine(
            capture: RecognizeAudioCaptureLive(session: session, diagnostics: diagnostics),
            kugou: KugouRecognizeAdapter(transport: network, diagnostics: diagnostics),
            netease: NeteaseRecognizeAdapter(
                transport: network,
                fingerprint: NeteaseFingerprintLive(diagnostics: diagnostics),
                diagnostics: diagnostics
            ),
            search: search,
            history: library,
            clock: RecognizeTickerLive(),
            playback: PlaybackRecognizePauser(playback: playback),
            diagnostics: diagnostics
        )
        let model: RecognizeModel = factory.makeRecognizeModel(
            engine: engine, starter: starter, settings: settings,
            settingsOpener: SystemSettingsOpeningLive(diagnostics: diagnostics),
            activity: activity, favorites: favorites)
        return (engine: engine, model: model)
    }
}
