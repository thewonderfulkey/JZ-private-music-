import Foundation
import JZCore
import JZDomain
import JZFeatures
import JZNetwork
import JZPlatform
import JZAudio

/// `AppContainer` 的 M7-S3 助眠装配（拆文件满足 G06；组合根仍唯一在 App 层）。
///
/// 两条路径只在这里分叉（计划 §9.1/§9.2）：
/// - 真实路径：`SleepSourceAdapter` + `SleepMixerLive` + `SleepAssetFileLive` + `SleepAssetStore`
///   + 真实 `SleepSchedulerLive` + 真实 `SleepEngine`/`SleepPresetStore`；
/// - demo 路径（仅 DEBUG + `JZ_DEMO=1`）：`DemoSleepSource` / `DemoSleepMixer` / `DemoSleepAssetStore`
///   只替换外部端口；引擎、目录、规则、组合存储（真实文件）、会话仲裁、播放链不换。
/// `JZ_SLEEP_*` 只在此与 `DemoSleep.swift` 读；`JZ_SLEEP_RESET` 只清 demo 自定义组合。
struct SleepServices {
    let engine: SleepEngine
    let model: SleepModel
    let assets: any SleepAssetStoring
    let presets: SleepPresetStore
    let mixer: any SleepMixerPort
    let source: any SleepSourceAdapting
}

/// T80：精选歌单取数口 → 唯一 `PlaylistImportEngine.fetchPublicDraft`（不写用户导入库）。
struct PlaylistImportPianoFetcher: SleepPianoPlaylistFetching {
    let serving: any PlaylistImportServing

    func fetch(_ source: SleepPianoSource) async -> Result<[Track], AppFailure> {
        switch await serving.fetchPublicDraft(source.link) {
        case .success(let draft):
            return .success(draft.songs)
        case .failure(let failure):
            return .failure(failure)
        }
    }
}

#if DEBUG
/// demo/UI 用例用：不联网、不读盘的钢琴端口（钢琴真机/真网由非 demo 路径验证）。
struct DemoSleepPianoCatalog: SleepPianoCatalogProviding {
    func load() async -> SleepPianoSnapshot { .empty }
    func refreshIfNeeded(now: Date) async -> SleepPianoSnapshot { .empty }
}

/// demo/UI 用例用：无音频输出（引擎状态机仍可被 UI 驱动；不联网/不读盘）。
actor DemoSleepPianoPlayer: SleepPianoPlayerPort {
    func play(url: URL, headers: [String: String], volume: Float) async throws(AppFailure) {
        _ = (url, headers, volume)
    }

    func setVolume(_ volume: Float) async {}
    func pause() async {}
    func resume() async throws(AppFailure) {}
    func stop() async {}
    func events() async -> AsyncStream<SleepPianoPlayerEvent> {
        let (stream, _) = AsyncStream<SleepPianoPlayerEvent>.makeStream()
        return stream
    }
}
#endif

extension AppContainer {
    /// 构造助眠唯一引擎 + 唯一视图模型；`AppContainer` 只存结果并注入 `RootShellView`。
    @MainActor
    static func makeSleepServices(
        demo: Bool,
        files: any FileStore,
        network: any HTTPTransport,
        networkStatus: any NetworkStatusPort,
        arbiter: AudioSessionArbiter,
        diagnostics: any DiagnosticsPort,
        factory: FeatureFactory,
        streams: any StreamServing,
        playlistImport: any PlaylistImportServing
    ) -> SleepServices {
        let presets = SleepPresetStore(files: files, diagnostics: diagnostics)
        let scheduler = SleepSchedulerLive()
        let source: any SleepSourceAdapting
        let mixer: any SleepMixerPort
        let assets: any SleepAssetStoring
        #if DEBUG
        if demo {
            let scenario = DemoSleepScenario.resolve()
            let demoSource = DemoSleepSource()
            source = demoSource
            mixer = DemoSleepMixer()
            let demoSleepAssets = DemoSleepAssetStore(scenario: scenario, source: demoSource,
                                                      diagnostics: diagnostics)
            assets = DemoSleepPrefetchHook(base: demoSleepAssets)
        } else {
            let realSource = SleepSourceAdapter()
            source = realSource
            mixer = SleepMixerLive(diagnostics: diagnostics)
            assets = SleepAssetStore(files: SleepAssetFileLive(),
                                     transport: network,
                                     network: networkStatus,
                                     source: realSource,
                                     diagnostics: diagnostics)
        }
        #else
        let realSource = SleepSourceAdapter()
        source = realSource
        mixer = SleepMixerLive(diagnostics: diagnostics)
        assets = SleepAssetStore(files: SleepAssetFileLive(),
                                 transport: network,
                                 network: networkStatus,
                                 source: realSource,
                                 diagnostics: diagnostics)
        #endif
        // T80：钢琴歌单快照仓库（唯一 PlaylistImportEngine 只读取数）+ 钢琴播放器。
        let pianoCatalog: any SleepPianoCatalogProviding
        let pianoPlayer: any SleepPianoPlayerPort
        #if DEBUG
        if demo {
            pianoCatalog = DemoSleepPianoCatalog()
            pianoPlayer = DemoSleepPianoPlayer()
        } else {
            pianoCatalog = SleepPianoCatalogStore(
                files: files,
                fetcher: PlaylistImportPianoFetcher(serving: playlistImport),
                diagnostics: diagnostics)
            pianoPlayer = SleepPianoPlayerLive(diagnostics: diagnostics)
        }
        #else
        pianoCatalog = SleepPianoCatalogStore(
            files: files,
            fetcher: PlaylistImportPianoFetcher(serving: playlistImport),
            diagnostics: diagnostics)
        pianoPlayer = SleepPianoPlayerLive(diagnostics: diagnostics)
        #endif
        let engine = SleepEngine(mixer: mixer, assets: assets, presets: presets,
                                 scheduler: scheduler, arbiter: arbiter,
                                 nowPlaying: arbiter.nowPlayingPort(for: .sleep),
                                 diagnostics: diagnostics, clock: Date.init,
                                 pianoCatalog: pianoCatalog,
                                 pianoStreams: streams,
                                 pianoPlayer: pianoPlayer)
        let model = factory.makeSleepModel(serving: engine)
        return SleepServices(engine: engine, model: model, assets: assets,
                             presets: presets, mixer: mixer, source: source)
    }

    /// owner 让位回调注册（必须在任何 acquire 之前；`JZMusicApp.task` 首步调用；纯内存无 I/O）。
    /// - music 被抢：暂停播放（不自动恢复；保留队列/断点）；
    /// - sleep 被抢：`yieldToMusic()` 停声、取消定时/淡出、保留层/音量，不自行 release；
    /// - recognize 被抢：取消进行中的采集/辨认（`RecognizeModel.cancel()` → engine.cancel）。
    func wireAudioOwners() async {
        let playback = self.playback
        let sleepEngine = sleep.engine
        let recognizeModel = self.recognizeModel
        await audioOwners.registerYielder(.music) { [weak playback] in
            await playback?.send(.command(.pause))
        }
        await audioOwners.registerYielder(.sleep) { [weak sleepEngine] in
            await sleepEngine?.yieldToMusic()
        }
        await audioOwners.registerYielder(.recognize) { [weak recognizeModel] in
            await recognizeModel?.cancel()
        }
    }

    /// 启动前准备（仅 demo 测试钩子）：`JZ_SLEEP_RESET=1` 清 `Data/SleepPresets.json` 及其 `.bak`。
    // 实际实现见文件末尾 `#if DEBUG` 的 `DemoSleepPrefetchHook`（预热/延迟测试开关）。
    /// 必须连 `.bak` 一起清：`JSONFileStore` 在主文件缺失时会从备份恢复，只删主文件会把已删组合「复活」。
    /// 产品/真机不认；不碰其它数据/资产/设置。
    func prepareSleepForLaunch() async {
        #if DEBUG
        guard isDemo, ProcessInfo.processInfo.environment["JZ_SLEEP_RESET"] == "1" else { return }
        let backupPath = JSONFileStore.backupPath(for: SleepPolicies.presetsPath)
        for path in [SleepPolicies.presetsPath, backupPath] {
            do {
                try await files.remove(at: path)
                diagnostics.record("sleep.demo.reset:\(path == SleepPolicies.presetsPath ? "presets" : "presets-backup")",
                                   level: .info)
            } catch AppFailure.fileMissing {
                continue
            } catch {
                diagnostics.record("sleep.demo.reset:failed", level: .warning)
            }
        }
        #endif
    }
}

#if DEBUG
/// 仅 demo 测试夹具（App 层，不进产品包；`DemoSleepAssetStore` 仍是唯一假资产实现）：
/// - 默认 `prefetch` no-op：既有 UI 用例的缓存/下载断言不受影响；
/// - `JZ_SLEEP_PREFETCH=1`：把预热映射到 Demo `playableFile`（写 cache、不写 downloads、不亮徽标），
///   供 UI 验“进页/切分类预热命中且不标下载”；
/// - `JZ_SLEEP_DELAY_MS=<n>`：延迟 Demo 点播取流，供 UI 验 preparing 加载文案/a11y（默认 0）。
actor DemoSleepPrefetchHook: SleepAssetStoring {
    private let base: DemoSleepAssetStore
    private let prefetchEnabled: Bool
    private let fetchDelayMs: Int

    init(base: DemoSleepAssetStore,
         environment: [String: String] = ProcessInfo.processInfo.environment) {
        self.base = base
        self.prefetchEnabled = environment["JZ_SLEEP_PREFETCH"] == "1"
        self.fetchDelayMs = Int(environment["JZ_SLEEP_DELAY_MS"] ?? "") ?? 0
    }

    func status() async -> SleepAssetStatus { await base.status() }
    func refresh() async -> SleepAssetStatus { await base.refresh() }
    func changes() async -> AsyncStream<SleepAssetStatus> { await base.changes() }

    func playableFile(for sound: SleepSound) async throws(AppFailure) -> URL {
        if fetchDelayMs > 0 {
            do {
                try await Task.sleep(for: .milliseconds(fetchDelayMs))
            } catch {
                throw AppFailure.cancelled
            }
        }
        return try await base.playableFile(for: sound)
    }

    func prefetch(_ sounds: [SleepSound]) async -> [SleepSoundID: AppFailure] {
        guard prefetchEnabled else { return [:] }
        var failures: [SleepSoundID: AppFailure] = [:]
        for sound in sounds {
            do {
                _ = try await base.playableFile(for: sound)
            } catch let failure as AppFailure {
                failures[sound.id] = failure
            } catch {
                failures[sound.id] = .unknown("demo-prefetch")
            }
        }
        return failures
    }

    func download(_ sound: SleepSound) async -> Result<Void, AppFailure> { await base.download(sound) }
    func downloadCategory(_ category: SleepCategoryID) async -> [SleepSoundID: AppFailure] {
        await base.downloadCategory(category)
    }
    func removeDownload(_ id: SleepSoundID) async { await base.removeDownload(id) }
    func removeAllDownloads() async { await base.removeAllDownloads() }
    func clearCache() async { await base.clearCache() }
}
#endif
