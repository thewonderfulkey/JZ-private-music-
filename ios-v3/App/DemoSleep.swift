#if DEBUG
import Foundation
import JZCore
import JZDomain

/// M7-S3 助眠 Demo 场景（仅 DEBUG + `JZ_DEMO=1`；`JZ_SLEEP_*` 只在此与 `AppContainer+Sleep.swift` 读）。
///
/// 只替换外部端口（混音/资产/源），**目录/规则/引擎/仲裁/播放播放链仍为真实实现**：
/// - `JZ_SLEEP_OFFLINE=1`：离线；预置 `rain-on-window` 已下载；未下载播放抛 `.offline` 且零请求；
/// - `JZ_SLEEP_SOURCE_FAIL=1`：未下载取流失败 `.decodeFailed`；
/// - `JZ_SLEEP_DOWNLOAD_FAIL=1`：下载失败 `.decodeFailed`；
/// - `JZ_SLEEP_RESET=1`：启动清 `Data/SleepPresets.json`（只清 demo 自定义组合），见 `AppContainer+Sleep`。
enum DemoSleepScenario: Equatable, Sendable {
    case normal
    case offline
    case sourceFail
    case downloadFail

    static func resolve(environment: [String: String] = ProcessInfo.processInfo.environment) -> DemoSleepScenario {
        if environment["JZ_SLEEP_OFFLINE"] == "1" { return .offline }
        if environment["JZ_SLEEP_SOURCE_FAIL"] == "1" { return .sourceFail }
        if environment["JZ_SLEEP_DOWNLOAD_FAIL"] == "1" { return .downloadFail }
        return .normal
    }
}

/// Demo 源：只拼一个本地假 URL（不联网、不出现真实域名）。
struct DemoSleepSource: SleepSourceAdapting {
    func url(for sound: SleepSound) throws(AppFailure) -> URL {
        URL(fileURLWithPath: "/tmp/jz-demo-sleep/\(sound.id.rawValue).\(sound.fileExtension)")
    }
}

/// Demo 混音：记录状态、立即成功、不碰 AVAudioEngine/AVAudioSession。
actor DemoSleepMixer: SleepMixerPort {
    private var loaded: Set<SleepSoundID> = []
    private var playing: Set<SleepSoundID> = []
    private var paused = false
    private var volumes: [SleepSoundID: Float] = [:]
    private(set) var loadCount = 0
    private(set) var playCount = 0
    private(set) var stopAllCount = 0

    func load(_ sound: SleepSound, from url: URL) async throws(AppFailure) {
        _ = url
        loaded.insert(sound.id)
        loadCount += 1
    }

    func play(_ id: SleepSoundID, volume: Float) async throws(AppFailure) {
        guard loaded.contains(id) else { throw AppFailure.unknown("sleep-demo-not-loaded") }
        playing.insert(id)
        paused = false
        volumes[id] = volume
        playCount += 1
    }

    func setVolume(_ id: SleepSoundID, volume: Float) async {
        volumes[id] = volume
    }

    func stop(_ id: SleepSoundID) async {
        playing.remove(id)
        loaded.remove(id)
        volumes[id] = nil
    }

    func stopAll() async {
        playing.removeAll()
        paused = false
        stopAllCount += 1
    }

    func pauseAll() async {
        paused = true
    }

    func resumeAll() async throws(AppFailure) {
        guard !loaded.isEmpty else { throw AppFailure.unknown("sleep-demo-empty") }
        paused = false
        playing = loaded
    }

    func events() async -> AsyncStream<SleepMixerEvent> {
        AsyncStream { _ in }
    }
}

/// Demo 资产：内存双层，下载/取流立即完成；数据固定 1 MiB/条（UI 断言用稳定串）。
actor DemoSleepAssetStore: SleepAssetStoring {
    private let scenario: DemoSleepScenario
    private let bytesPerSound: Int64 = 1_048_576 // gate-g01-ok 演示数据
    private let source: any SleepSourceAdapting
    private let diagnostics: (any DiagnosticsPort)?
    private var downloaded: Set<SleepSoundID> = []
    private var downloading: Set<SleepSoundID> = []
    private var cache: Set<SleepSoundID> = []
    private var continuations: [UUID: AsyncStream<SleepAssetStatus>.Continuation] = [:]

    init(scenario: DemoSleepScenario, source: any SleepSourceAdapting,
         diagnostics: (any DiagnosticsPort)? = nil) {
        self.scenario = scenario
        self.source = source
        self.diagnostics = diagnostics
        if scenario == .offline {
            // 离线场景预置一首已下载：雨打窗（UI 离线用例：已下载可播、未下载有提示）。
            downloaded = ["rain-on-window"]
        }
    }

    func status() async -> SleepAssetStatus {
        currentStatus()
    }

    func refresh() async -> SleepAssetStatus {
        let status = currentStatus()
        emit(status)
        return status
    }

    func changes() async -> AsyncStream<SleepAssetStatus> {
        AsyncStream { continuation in
            let id = UUID()
            continuations[id] = continuation
            continuation.yield(currentStatus())
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removeContinuation(id) }
            }
        }
    }

    func playableFile(for sound: SleepSound) async throws(AppFailure) -> URL {
        if downloaded.contains(sound.id) || cache.contains(sound.id) {
            diagnostics?.record("sleep.asset:playable:\(downloaded.contains(sound.id) ? "download" : "cache")",
                                level: .info)
            return try source.url(for: sound)
        }
        if scenario == .offline {
            diagnostics?.record("sleep.asset:playable:offline", level: .info)
            throw AppFailure.offline
        }
        if scenario == .sourceFail {
            diagnostics?.record("sleep.asset:playable:failed:\(sound.id.rawValue)", level: .warning)
            throw AppFailure.decodeFailed
        }
        cache.insert(sound.id)
        diagnostics?.record("sleep.asset:playable:remote", level: .info)
        emit(currentStatus())
        return try source.url(for: sound)
    }

    func download(_ sound: SleepSound) async -> Result<Void, AppFailure> {
        if downloaded.contains(sound.id) { return .success(()) }
        if downloading.contains(sound.id) { return .success(()) }
        if scenario == .offline {
            diagnostics?.record("sleep.asset:download:failed:\(sound.id.rawValue):offline", level: .warning)
            return .failure(.offline)
        }
        if scenario == .downloadFail {
            diagnostics?.record("sleep.asset:download:failed:\(sound.id.rawValue):decode", level: .warning)
            return .failure(.decodeFailed)
        }
        downloading.insert(sound.id)
        emit(currentStatus())
        downloaded.insert(sound.id)
        cache.remove(sound.id)
        downloading.remove(sound.id)
        diagnostics?.record("sleep.asset:download:ok:\(sound.id.rawValue)", level: .info)
        emit(currentStatus())
        return .success(())
    }

    func downloadCategory(_ category: SleepCategoryID) async -> [SleepSoundID: AppFailure] {
        var failures: [SleepSoundID: AppFailure] = [:]
        for sound in SleepCatalog.sounds(in: category) where !downloaded.contains(sound.id) {
            if case .failure(let failure) = await download(sound) {
                failures[sound.id] = failure
            }
        }
        return failures
    }

    func removeDownload(_ id: SleepSoundID) async {
        downloaded.remove(id)
        emit(currentStatus())
    }

    func removeAllDownloads() async {
        downloaded.removeAll()
        emit(currentStatus())
    }

    func clearCache() async {
        cache.removeAll()
        emit(currentStatus())
    }

    private func currentStatus() -> SleepAssetStatus {
        let downloadBytes = Int64(downloaded.count) * bytesPerSound
        let cacheBytes = Int64(cache.count) * bytesPerSound
        return SleepAssetStatus(downloaded: downloaded, downloading: downloading,
                                downloadBytes: downloadBytes, cacheBytes: cacheBytes)
    }

    private func emit(_ status: SleepAssetStatus) {
        for continuation in continuations.values {
            continuation.yield(status)
        }
    }

    private func removeContinuation(_ id: UUID) {
        continuations[id] = nil
    }
}
#endif
