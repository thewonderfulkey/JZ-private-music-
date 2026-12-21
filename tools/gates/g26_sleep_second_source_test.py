#!/usr/bin/env python3
"""G26 的考试：助眠目录/源地址/混音调度/侧栏占位/组合路径/资产存储/音频资源/文案/demo 的违规写法必须红；
真实契约形态、注释/字符串边界、同行逃逸必须绿。

红样本（逐条对应闸的九组规则；含 R3/R5/R6 重叠双报与 R1 白名单）：
  R1 目录唯一（9 组）：Features 一次放 `SleepSound(`+`SleepPreset(`+`SleepCatalog`（计数 3）；Domain/Sleep
     非 Catalog 文件造 `SleepSound(`（1，`SleepCatalog` 在 Domain/Sleep 合法）；Network 造 `SleepPreset(`（1）；
     App 造 `SleepSound(`（1；App 读 `SleepCatalog` 合法，见绿样本）；Network 读 `SleepCatalog`（1）；
     Domain/Playback 读 `SleepCatalog`（1）；JZCore 读 `SleepCatalog`（1）；Features `SleepSound.init(`+
     `SleepPreset.init(`+`SleepCatalog`（3）；JZAudio/Sleep 造 `SleepPreset(`（1）；
  R2 源地址唯一（7 组）：Features `moodist.mvze.net`+`/sounds/`+`URL(string:`+`SleepSourceAdapter(`（4）；
     Domain/Sleep 三者（3）；另一 adapter 文件 host+`/sounds/`+`SleepSourceAdapter(`（3）；Catalog 里
     `URL(string:`（1，path 合法）；JZCore 字符串 `/sounds/`（1）；Catalog 字符串 host（1）；Features
     `URL(string:`（1）；
  R3 混音/调度落点（11 组）：Domain/Sleep 7 个禁表 token 一次计数 7；Features/Sleep `AVAudioPlayerNode(`+
     `AVAudioEngine(`+`AVAudioFile(`+`Task.sleep`+`Timer`+`ContinuousClock`（6）；Features/Sleep
     `UserDefaults`+`FileManager`+`URLSession`（R3 3 + R6 2 = 5）；Network/Sleep `Task.sleep`（1）；JZAudio/Sleep
     `ContinuousClock`（1）；JZCore/Sleep* `Timer`（1）；JZAudio/Sleep/SleepAssetFileLive `asyncAfter`（1）；
     JZPlatform/Sleep `AVAudioEngine()`（1）；Network/Sleep `AVAudioFile(`（1）；App `AVAudioEngine()`（1）；
     Domain/Sleep `import AVFoundation`+`AVAudioEngine()`+`AVAudioFile(`（3，禁表内 AVFoundation 1 + AVAudio 2，
     混音条不重复报）；
  R4 侧栏占位/入口（9 组）：Features 占位 3 词（最长重叠去重，计数 3）；非 Sleep Feature 占位（1）；
     第二 `sidebar.*.entry`（1）；有 Sleep UI 缺 `SidebarOverlay.swift`（1，文件级）；Sidebar 缺
     `sidebar.scrim`+`sidebar.sleep.entry`（2）；Sidebar 用 `sidebar.other.entry` 代替 sleep entry（2：错入口 +
     缺 sleep entry）；Sidebar 占位词（1）；多行字符串占位按实际行（1）；Sidebar 多出第二入口（1）；
  R5 组合/路径唯一（8 组）：Domain/Sleep 旧 key（1）；JZPlatform 旧 key（1）；`Data/SleepPresets.json` 字面量
     在 Domain/Sleep Store、App、JZCore/LegacyLayout 各 1（共 3）；`SleepPresetStore(` 在 Domain/Sleep
     Engine、Features 各 1（共 2）；Domain/Sleep `UserDefaults`（R5 + R3 = 2）；
  R6 资产存储唯一（10 组）：Domain/Sleep 四个音乐下载构造 token（4）；Domain/Sleep `FileManager`+
     `URLSession`（R6 2 + R3 2 = 4）；Features/Sleep 四构造 + `FileManager`（R6 5 + R3 1 = 6）；`SleepAssetStore(`
     在 Domain/Sleep、Features 各 1；`SleepAssetFileLive(` 在 Domain/Sleep、JZPlatform 各 1；音乐下载落点字符串
     在 Domain/Sleep、JZAudio/Sleep、Features/Sleep 各 2；
  R7 运行时不打包音频（2 组）：App Resources + 包级 Resources + Sources 内 Resources + 大写 `.FLAC` 共 4 个音频
     （非音频文件、Tests/Fixtures 音频、`.build` 下 Resources 不算）；仅 App Resources `.wav` 1 个；
  R8 文案唯一（8 组）：Domain/Sleep 15 关键词一次计数 15（`删除全部已下载` 按最长重叠只报 1 条）；Features 3 条；
     SidebarOverlay `助眠模式`（1）；Domain/Audio arbiter `助眠模式`+`正在播放`（2）；多行字符串实际行（1）；
     Domain/Sleep `定时关闭`（1）；SidebarOverlay `下载与存储`（1）；`删除全部已下载` 去重（1）；
  R9 Demo 隔离（5 组）：Domain/Sleep `DemoSleep`+`JZ_SLEEP_` 字符串（2）；JZAudio/Sleep `#if DEBUG` 内
     `DemoSleepStub`（1）；Network/Sleep 字符串 `JZ_SLEEP_SOURCE_FAIL`（1）；JZAudio/DemoPorts `DemoSleepProbe`（1）；
     Features/Sleep 字符串 `JZ_SLEEP_OFFLINE`（1）。
逃逸样本（8 组，R1/R2/R3/R4/R5/R6/R8/R9）：裸标记、上一行、块注释、其它闸标记、字符串内标记全部仍红。
绿样本（真实契约形态）：
  核心 3：`SleepCopy.swift`（15 关键词唯一源，JZCore 不在 R8 范围）、`SleepPolicies.swift`（
      `Data/SleepPresets.json` 唯一字面量）、`SleepRules.swift`（JZCore `SleepPreset(` 纯规则）；
  目录 2：`SleepCatalog.swift`+`SleepCatalog+NatureRain.swift`（`SleepSound(`/`SleepPreset(`/`/sounds/`/`SleepCatalog`）；
  域 6：`SleepEngine.swift`（`SleepCatalog`/`SleepCopy.*`/`SleepPreset(`/`yieldToMusic()` 无 `AudioSessionPort`）、
      `SleepPresetStore.swift`（`SleepPolicies.presetsPath`+`JSONFileStore`）、`SleepAssetStore.swift`
      （`SleepCatalog.sounds(in:)`+`HTTPTransport`+`Deadline`+路径策略，无 FileManager/URLSession）、
      `AudioSessionArbiter.swift`+`AudioSessionArbiter+NowPlaying.swift`（`SleepCopy.nowPlaying*` 引用）、
      `SleepPresetRules.swift`（Domain 内 `SleepPreset(`）；
  适配器 5：`SleepMixerLive.swift`（AVAudioEngine/AVAudioPlayerNode/AVAudioFile + SleepSessionObserver）、
      `SleepAssetFileLive.swift`（FileManager + Application Support/Caches + `SleepPolicies` 目录名，不写音乐目录）、
      `AudioSessionObserver.swift`（AVAudioSession 只读通知 + SleepSessionObserver）、`SleepSourceAdapter.swift`
      （host/URL(string:)/`/sounds/`/`SleepSourceAdapter(`）、`SleepSchedulerLive.swift`（ContinuousClock/
      Task.sleep 于 `JZPlatform/Sleep/**`）；
  Features 4：`SleepModel.swift`、`SleepScreen.swift`（只引 SleepCopy、无 SleepCatalog/URL/Timer）、
      `SidebarOverlay.swift`（三个 identifier + SleepCopy）、`RootShellView.swift`/`FeatureFactory.swift`/
      `DiscoverScreen.swift`（无占位/第二入口/`sidebar.*.entry`）；
  App 2：`AppContainer.swift`/`AppContainer+Sleep.swift`（组合根构造 `SleepPresetStore(`/`SleepAssetStore(`/
      `SleepAssetFileLive(`/`SleepSourceAdapter(`/`SleepEngine(` + `JZ_SLEEP_*`）、`DemoSleep.swift`
      （`SleepCatalog.sounds(in:)` 真实目录 + `DemoSleep*`/`JZ_SLEEP_*`；2026-12-18 lead 拍板 A）；
  越界 1：`Tests/SleepEngineTests.swift` 与 `UITests/SleepUITests.swift`（含全部禁词均不红）；
  注释/字符串 1：注释里放全部禁词 + 字符串里放仅代码判定的 token（`SleepCatalog`/`SleepSound(`/`URL(string:`/
      `AVAudioEngine()`/`FileManager`/`DownloadEngine(` 等）不红；
  范围边界 1：非 Sleep 的 `JZDomain/Download`/`JZAudio/DownloadFileWriter`/`JZAudio/AudioPortLive`/`JZDomain/
      Playback` 不归 R2/R3/R6；`JZFeatures/Discover/Home` 不在 R8 范围；
  整树 1；同行逃逸 9（R1/R2/R3/R4 占位+R4 侧栏 line1/R5/R6/R8/R9 带理由绿）。
另验：空仓库 / 没有 ios-v3 / 根不存在 的行为与既有闸一致（绿 / 绿 / exit 2）。

用法：python tools/gates/g26_sleep_second_source_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g26_sleep_second_source.py")

CORE = "ios-v3/Packages/JZCoreKit/Sources/JZCore"
CORE_POLICIES = f"{CORE}/Policies"
DOMAIN = "ios-v3/Packages/JZCoreKit/Sources/JZDomain"
DOMAIN_SLEEP = f"{DOMAIN}/Sleep"
DOMAIN_AUDIO = f"{DOMAIN}/Audio"
DOMAIN_PLAYBACK = f"{DOMAIN}/Playback"
DOMAIN_DOWNLOAD = f"{DOMAIN}/Download"
FEATURES = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures"
FEATURES_SLEEP = f"{FEATURES}/Sleep"
FEATURES_SHELL = f"{FEATURES}/Shell"
FEATURES_DISCOVER_HOME = f"{FEATURES}/Discover/Home"
AUDIO = "ios-v3/Packages/JZMusicAdapters/Sources/JZAudio"
AUDIO_SLEEP = f"{AUDIO}/Sleep"
NETWORK = "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork"
NETWORK_SLEEP = f"{NETWORK}/Sleep"
PLATFORM = "ios-v3/Packages/JZMusicAdapters/Sources/JZPlatform"
PLATFORM_SLEEP = f"{PLATFORM}/Sleep"
APP = "ios-v3/App"
UITESTS = "ios-v3/UITests"
TESTS = "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests"

# ---------------------------------------------------------------------------
# 绿样本源码（真实契约形态；逐条注释对应 G26 规则）
# ---------------------------------------------------------------------------

GREEN_SLEEP_COPY = r'''import Foundation

/// G26 绿样本：SleepCopy.swift —— 15 个关键文案唯一源（JZCore 不在 R8 范围）。
public enum SleepCopy {
    public static let pageTitle = "助眠"
    public static let sidebarEntryTitle = "助眠模式"
    public static let sidebarEntrySubtitle = "84 种环境音 · 定时淡出"
    public static let presetsTitle = "搭配组合"
    public static let presetSaveCard = "存下当前混音"
    public static let defaultPresetName = "我的组合"
    public static let footerHint = "点左边图标开一层，拖动卡里的滑杆单独调音量；点名字可调音量/下载。"
    public static let libraryMenuLabel = "下载与存储"
    public static let clearCacheTitle = "清理播放缓存"
    public static let removeAllDownloadsTitle = "删除全部已下载"
    public static let volumeDownloaded = "已下载到本地，飞行模式也能听"
    public static let volumeNotDownloaded = "还没下载，播放时会先缓存"
    public static let downloadedBadgeLabel = "已下载"
    public static let timerButton = "定时"
    public static let timerDialogTitle = "定时关闭"
    public static let timerMessage = "到点后先淡出 30 秒再停，明晚点一下就能原样回来。"
    public static let nowPlayingTitle = "助眠模式"
    public static let nowPlayingLoop = "整夜循环"
    public static let nowPlayingTimed = "定时中"

    public static func mixBarPlaying(_ count: Int) -> String { "正在播放（\(count)）" }
    public static func mixBarPaused(_ count: Int) -> String { "已暂停（\(count)）" }
    public static func mixBarRetained(_ count: Int) -> String { "已停止 · \(count) 层保留" }
}
'''

GREEN_SLEEP_POLICIES = r'''import Foundation

/// G26 绿样本：SleepPolicies.swift —— `Data/SleepPresets.json` 唯一字面量（R5）；目录名/上限/进度常量。
public enum SleepPolicies {
    public static let timerChoices: [Int] = [15, 30, 60, 90]
    public static let customTimerRange: ClosedRange<Int> = 1...720
    public static let fadeOutSeconds: TimeInterval = 30
    public static let tickSeconds: TimeInterval = 1.0 / 30.0
    public static let layerFadeStep: Float = 1.0 / 15.0
    public static let defaultLayerVolume: Float = 0.7
    public static let cacheMaxBytes: Int64 = 200 * 1024 * 1024
    public static let maxAssetBytes: Int64 = 200 * 1024 * 1024
    public static let downloadFolderName = "SleepSounds"
    public static let cacheFolderName = "SleepSounds"
    public static let presetsPath = "Data/SleepPresets.json"
    public static let playableExtensions: Set<String> = ["mp3", "wav"]
}
'''

GREEN_SLEEP_RULES = r'''import Foundation

/// G26 绿样本：JZCore/SleepRules.swift —— R1 允许 JZCore 规则构造 `SleepPreset(`；纯函数、无 I/O。
public enum SleepPresetRules {
    public static func upsert(_ presets: [SleepPreset], name: String,
                              mix: [SleepMixItem]) -> [SleepPreset]? {
        guard !mix.isEmpty else { return nil }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmed.isEmpty ? SleepCopy.defaultPresetName : trimmed
        let caption = SleepCopy.presetCaption(mix.map(\.soundID.rawValue), count: mix.count)
        let preset = SleepPreset(id: SleepPresetID(UUID().uuidString), name: finalName,
                                 caption: caption, mix: mix, isCustom: true)
        return [preset] + presets.filter { $0.name != finalName }
    }
}
'''

GREEN_CATALOG = r'''import Foundation

/// G26 绿样本：SleepCatalog.swift —— R1 合法位置（`SleepSound(`/`SleepPreset(`/`SleepCatalog`）；
/// R2 合法 `/sounds/` 相对 path（完整 URL 只由 SleepSourceAdapter 生成）。
public enum SleepCatalog {
    public static let all: [SleepSound] = natureRain + animalsThings + placesTransport + urbanNoise

    private static let lookup: [SleepSoundID: SleepSound] = Dictionary(
        uniqueKeysWithValues: all.map { ($0.id, $0) })

    public static let builtInPresets: [SleepPreset] = [
        SleepPreset(id: "rainy-night", name: "雨夜", caption: "大雨 + 远雷 + 窗上的雨",
                    mix: [SleepMixItem(soundID: "heavy-rain", volume: 0.7), SleepMixItem(soundID: "thunder", volume: 0.5)],
                    isCustom: false),
        SleepPreset(id: "deep-sleep", name: "深睡", caption: "棕噪铺底 + 帐篷雨",
                    mix: [SleepMixItem(soundID: "brown-noise", volume: 0.7)], isCustom: false),
    ]

    public static func find(_ id: SleepSoundID) -> SleepSound? { lookup[id] }
    public static func sounds(in category: SleepCategoryID) -> [SleepSound] {
        all.filter { $0.category == category }
    }
}
'''

GREEN_CATALOG_NATURE_RAIN = r'''import Foundation

/// G26 绿样本：SleepCatalog+NatureRain.swift —— Catalog 扩展；`SleepSound(` 与 `/sounds/` 合法。
extension SleepCatalog {
    static let natureRain: [SleepSound] = [
        SleepSound(id: "light-rain", name: "小雨", english: "Light Rain", category: .rain,
                   symbol: "cloud.drizzle.fill", path: "/sounds/rain/light-rain.mp3", fileExtension: "mp3"),
        SleepSound(id: "heavy-rain", name: "大雨", english: "Heavy Rain", category: .rain,
                   symbol: "cloud.heavyrain.fill", path: "/sounds/rain/heavy-rain.mp3", fileExtension: "mp3"),
    ]
}
'''

GREEN_DOMAIN_ENGINE = r'''import Foundation
import JZCore

/// G26 绿样本：SleepEngine.swift —— R1/R2/R3/R5/R6/R8 合规真实形态：
/// - 读 `SleepCatalog`（Domain/Sleep 合法）/引用 `SleepCopy.*`（不写文案字面量）；
/// - 定时/淡出走注入的 `SleepScheduling` 端口（无 Task.sleep/Timer/ContinuousClock）；
/// - 资产走 `SleepAssetStoring`（无 FileManager/URLSession/DownloadEngine）；
/// - 组合走 `SleepPresetStoring`（不构造 SleepPresetStore、不写路径字面量/UserDefaults）；
/// - 锁屏引用 `SleepCopy.nowPlaying*`。
actor SleepEngine: SleepServing {
    private let mixer: any SleepMixerPort
    private let assets: any SleepAssetStoring
    private let presets: any SleepPresetStoring
    private let scheduler: any SleepScheduling
    private let arbiter: any AudioOwnerArbitrating
    private let nowPlaying: any NowPlayingPort
    private let diagnostics: (any DiagnosticsPort)?
    private let clock: @Sendable () -> Date
    private var layers: [SleepLayerState] = []
    private var phase: SleepPhase = .idle
    private var timer: SleepTimerState = .none
    private var customPresets: [SleepPreset] = []

    init(mixer: any SleepMixerPort, assets: any SleepAssetStoring,
         presets: any SleepPresetStoring, scheduler: any SleepScheduling,
         arbiter: any AudioOwnerArbitrating, nowPlaying: any NowPlayingPort,
         diagnostics: (any DiagnosticsPort)? = nil,
         clock: @escaping @Sendable () -> Date = Date.init) {
        self.mixer = mixer
        self.assets = assets
        self.presets = presets
        self.scheduler = scheduler
        self.arbiter = arbiter
        self.nowPlaying = nowPlaying
        self.diagnostics = diagnostics
        self.clock = clock
    }

    func snapshot() async -> SleepSnapshot {
        SleepSnapshot(categories: SleepCatalog.categories, sounds: SleepCatalog.all,
                      builtInPresets: SleepCatalog.builtInPresets, customPresets: customPresets,
                      layers: layers, levels: [:], phase: phase, timer: timer,
                      assets: await assets.status(), notice: nil)
    }

    func updates() async -> AsyncStream<SleepSnapshot> { AsyncStream { _ in } }
    func start() async { customPresets = await presets.load() }

    func toggleLayer(_ id: SleepSoundID) async {
        guard let sound = SleepCatalog.find(id) else { return }
        await arbiter.acquire(.sleep)
        do {
            let url = try await assets.playableFile(for: sound)
            try await mixer.load(sound, from: url)
            let volume = SleepMixRule.effectiveVolume(level: SleepPolicies.defaultLayerVolume,
                                                      envelope: 1, master: 1, activeCount: layers.count + 1)
            try await mixer.play(id, volume: volume)
            layers.append(SleepLayerState(id: id, level: SleepPolicies.defaultLayerVolume, phase: .playing))
            await pushNowPlaying()
            diagnostics?.record("sleep.toggle:\(id.rawValue):on", level: .info)
        } catch {
            diagnostics?.record("sleep.prepare:failed:\(id.rawValue):\(error)", level: .warning)
        }
    }

    func setLevel(_ id: SleepSoundID, _ volume: Float) async {
        let clamped = SleepMixRule.clampLevel(volume)
        if let index = layers.firstIndex(where: { $0.id == id }) {
            layers[index] = SleepLayerState(id: id, level: clamped, phase: layers[index].phase)
        }
        await mixer.setVolume(id, volume: clamped)
    }

    func applyPreset(_ id: SleepPresetID) async {}
    func savePreset(name: String) async -> SleepPresetID? {
        guard let preset = SleepPresetRules.upsert(customPresets, name: name,
                                                   mix: layers.map { SleepMixItem(soundID: $0.id, volume: $0.level) })
        else { return nil }
        customPresets = preset
        do {
            try await presets.save(preset)
            return preset.first?.id
        } catch {
            diagnostics?.record("sleep.preset:save:failed", level: .warning)
            return nil
        }
    }
    func deletePreset(_ id: SleepPresetID) async {}
    func resetMix() async {}
    func play() async {}
    func pause() async {}
    func setTimer(minutes: Int?) async {
        guard let minutes else {
            timer = .none
            return
        }
        let clamped = SleepTimerRules.clampMinutes(minutes)
        timer = .scheduled(minutes: clamped, endsAt: clock().addingTimeInterval(Double(clamped) * 60))
    }
    func download(_ id: SleepSoundID) async {
        guard let sound = SleepCatalog.find(id) else { return }
        _ = await assets.download(sound)
    }
    func downloadCategory(_ category: SleepCategoryID) async {
        _ = await assets.downloadCategory(category)
    }
    func removeDownload(_ id: SleepSoundID) async { await assets.removeDownload(id) }
    func removeAllDownloads() async { await assets.removeAllDownloads() }
    func clearCache() async { await assets.clearCache() }
    func dismissNotice() async {}
    func reconcile() async {}

    /// 被音乐/识曲抢占：停声、取消定时/淡出、保留层/音量、清锁屏；不自行 release（由 arbiter 切 owner）。
    func yieldToMusic() async {
        await mixer.stopAll()
        timer = .none
        phase = .paused
        await nowPlaying.clear()
        diagnostics?.record("sleep.yield:music", level: .info)
    }

    private func pushNowPlaying() async {
        let names = layers.map { SleepCatalog.find($0.id)?.name ?? $0.id.rawValue }
        await nowPlaying.update(NowPlayingItem(title: SleepCopy.nowPlayingTitle,
                                               artist: names.isEmpty ? SleepCopy.nowPlayingEmpty
                                                                      : names.joined(separator: " + "),
                                               album: timer.isScheduled ? SleepCopy.nowPlayingTimed
                                                                        : SleepCopy.nowPlayingLoop,
                                               duration: 0, position: 0, isPlaying: true,
                                               artworkURL: nil))
    }
}
'''

GREEN_DOMAIN_PRESET_STORE = r'''import Foundation
import JZCore

/// G26 绿样本：SleepPresetStore.swift —— R5/R6 合规：路径引用 `SleepPolicies.presetsPath`（不复制字面量）、
/// 只存自定义；JSONFileStore 落盘；无 UserDefaults/FileManager/URLSession；不构造自身。
public actor SleepPresetStore: SleepPresetStoring {
    private let files: any FileStore
    private let path: String
    private let diagnostics: (any DiagnosticsPort)?

    public init(files: any FileStore,
                path: String = SleepPolicies.presetsPath,
                diagnostics: (any DiagnosticsPort)? = nil) {
        self.files = files
        self.path = path
        self.diagnostics = diagnostics
    }

    public func load() async -> [SleepPreset] {
        let store = JSONFileStore(files: files, diagnostics: diagnostics)
        switch await store.load([SleepPreset].self, from: path) {
        case .loaded(let presets), .recoveredFromBackup(let presets):
            return presets.filter(\.isCustom)
        case .empty, .unrecoverable:
            return []
        }
    }

    public func save(_ presets: [SleepPreset]) async throws(AppFailure) {
        let custom = presets.filter(\.isCustom)
        do {
            try await JSONFileStore(files: files, diagnostics: diagnostics)
                .save(custom, to: path)
            diagnostics?.record("sleep.preset:save", level: .info)
        } catch {
            diagnostics?.record("sleep.preset:save:failed", level: .warning)
            throw error
        }
    }
}
'''

GREEN_DOMAIN_PRESET_RULES = r'''import Foundation

/// G26 绿样本：Domain/Sleep/SleepPresetRules.swift（sleep-domain 落盘）—— R1 允许 Domain 构造 `SleepPreset(`；
/// 空名引用 `SleepCopy.defaultPresetName`，不写文案字面量。
public enum SleepPresetRules {
    public static func makePreset(name: String, mix: [SleepMixItem]) -> SleepPreset? {
        guard !mix.isEmpty else { return nil }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmed.isEmpty ? SleepCopy.defaultPresetName : trimmed
        return SleepPreset(id: SleepPresetID(UUID().uuidString), name: finalName,
                           caption: SleepCopy.presetCaption(mix.map(\.soundID.rawValue), count: mix.count),
                           mix: mix, isCustom: true)
    }
}
'''

GREEN_DOMAIN_ASSET_STORE = r'''import Foundation
import JZCore

/// G26 绿样本：SleepAssetStore.swift —— R1 允许 Domain/Sleep 读 `SleepCatalog`（整类下载/已知 ID）；
/// R6 合规：只经注入的 SleepAssetFilePort/HTTPTransport/NetworkStatusPort/SleepSourceAdapting；
/// 无 FileManager/URLSession/DownloadEngine/MediaCacheLive/DownloadFileWriter/DownloadRecordStore；
/// 无 URL(string:)；不写音乐下载目录；不构造 SleepAssetFileLive。
public actor SleepAssetStore: SleepAssetStoring {
    private let files: any SleepAssetFilePort
    private let transport: any HTTPTransport
    private let network: any NetworkStatusPort
    private let source: any SleepSourceAdapting
    private let diagnostics: (any DiagnosticsPort)?
    private var downloaded: Set<SleepSoundID> = []

    public init(files: any SleepAssetFilePort, transport: any HTTPTransport,
                network: any NetworkStatusPort, source: any SleepSourceAdapting,
                diagnostics: (any DiagnosticsPort)? = nil) {
        self.files = files
        self.transport = transport
        self.network = network
        self.source = source
        self.diagnostics = diagnostics
    }

    public func status() async -> SleepAssetStatus {
        let listed = await files.list(.downloads)
        let known = Set(SleepCatalog.all.map(\.id))
        let ids = Set(listed.compactMap { SleepAssetRules.soundID(fromFileName: $0.name) })
            .intersection(known)
        return SleepAssetStatus(downloaded: downloaded.union(ids), downloading: [],
                                downloadBytes: listed.reduce(0) { $0 + $1.bytes }, cacheBytes: 0)
    }

    public func refresh() async -> SleepAssetStatus { await status() }
    public func changes() async -> AsyncStream<SleepAssetStatus> { AsyncStream { _ in } }

    public func playableFile(for sound: SleepSound) async throws(AppFailure) -> URL {
        if downloaded.contains(sound.id), let url = await files.url(.downloads, name: sound.fileName) {
            return url
        }
        if let url = await files.url(.cache, name: sound.fileName) {
            await files.touch(.cache, name: sound.fileName)
            return url
        }
        let remote = try source.url(for: sound)
        let deadline = Deadline.after(TimeBudget.sleepAsset)
        let response: HTTPResponse = try await transport.get(remote, before: deadline)
        guard response.isSuccess else { throw AppFailure.httpStatus(response.status) }
        let data = response.body
        let name = SleepAssetRules.fileName(id: sound.id, ext: sound.fileExtension)
        do {
            try await files.writeAtomically(data, to: .cache, name: name)
        } catch {
            diagnostics?.record("sleep.asset:cache:write-failed", level: .warning)
            throw error
        }
        guard let url = await files.url(.cache, name: name) else { throw AppFailure.unknown("sleep-asset-url") }
        return url
    }

    public func download(_ sound: SleepSound) async -> Result<Void, AppFailure> {
        let name = SleepAssetRules.fileName(id: sound.id, ext: sound.fileExtension)
        do {
            let remote = try source.url(for: sound)
            let deadline = Deadline.after(TimeBudget.sleepAsset)
            let response: HTTPResponse = try await transport.get(remote, before: deadline)
            guard SleepAssetRules.validate(status: response.status, headers: response.headers,
                                           body: response.body).isAccepted else {
                throw AppFailure.decodeFailed
            }
            try await files.writeAtomically(response.body, to: .downloads, name: name)
            await files.remove(.cache, name: name)
            downloaded.insert(sound.id)
            return .success(())
        } catch {
            diagnostics?.record("sleep.asset:download:failed:\(sound.id.rawValue)", level: .warning)
            return .failure((error as? AppFailure) ?? .unknown("sleep-asset-download"))
        }
    }

    public func downloadCategory(_ category: SleepCategoryID) async -> [SleepSoundID: AppFailure] {
        var failures: [SleepSoundID: AppFailure] = [:]
        for sound in SleepCatalog.sounds(in: category) where !downloaded.contains(sound.id) {
            if case .failure(let failure) = await download(sound) {
                failures[sound.id] = failure
            }
        }
        return failures
    }

    public func removeDownload(_ id: SleepSoundID) async { downloaded.remove(id) }
    public func removeAllDownloads() async { downloaded.removeAll() }
    public func clearCache() async {}
}
'''

GREEN_DOMAIN_ARBITER = r'''import Foundation
import JZCore

/// G26 绿样本：AudioSessionArbiter.swift —— R8 范围内（Domain/Audio）：锁屏文案全部引用 `SleepCopy.*`
/// （不写「助眠模式」等字面量）；不出现 SleepCatalog/SleepSound(/SleepPreset(/路径/旧 key/Demo 词根。
actor AudioSessionArbiter: AudioSessionPort, RecognitionCaptureSessionPort,
                           AudioOwnerArbitrating, AudioOwnerRouting {
    private let session: any AudioSessionPort
    private let capture: any RecognitionCaptureSessionPort
    private let nowPlaying: any NowPlayingPort
    private let diagnostics: (any DiagnosticsPort)?
    private var owner: AudioOwner?

    init(session: any AudioSessionPort, capture: any RecognitionCaptureSessionPort,
         nowPlaying: any NowPlayingPort, diagnostics: (any DiagnosticsPort)? = nil) {
        self.session = session
        self.capture = capture
        self.nowPlaying = nowPlaying
        self.diagnostics = diagnostics
    }

    func acquire(_ owner: AudioOwner) async {
        self.owner = owner
        if owner == .music || owner == .sleep { await session.activateForPlayback() }
        diagnostics?.record("audio.owner:acquire:\(owner.rawValue)", level: .info)
    }

    func release(_ owner: AudioOwner) async {
        guard self.owner == owner else { return }
        self.owner = nil
        await nowPlaying.clear()
        await session.deactivate()
    }

    func currentOwner() async -> AudioOwner? { owner }
    func registerYielder(_ owner: AudioOwner,
                         _ handler: @escaping @Sendable () async -> Void) async {}
    func activateForPlayback() async { await acquire(.music) }
    func deactivate() async { await release(.music) }
    func allowMixing(_ allowed: Bool) async { await session.allowMixing(allowed) }
    func beginRecognitionCapture() async throws(AppFailure) { try await capture.beginRecognitionCapture() }
    func endRecognitionCapture() async { await capture.endRecognitionCapture() }
    func nowPlayingPort(for owner: AudioOwner) -> any NowPlayingPort { ScopedNowPlayingPort(owner: owner) }

    func sleepItem(activeNames: [String], timed: Bool) -> NowPlayingItem {
        NowPlayingItem(title: SleepCopy.nowPlayingTitle,
                       artist: activeNames.isEmpty ? SleepCopy.nowPlayingEmpty : activeNames.joined(separator: " + "),
                       album: timed ? SleepCopy.nowPlayingTimed : SleepCopy.nowPlayingLoop,
                       duration: 0, position: 0, isPlaying: true, artworkURL: nil)
    }
}

/// scoped 端口（R3 conformance 合法）；update/clear 只在 owner 匹配时转发。
struct ScopedNowPlayingPort: NowPlayingPort {
    let owner: AudioOwner
    func update(_ item: NowPlayingItem) async {}
    func clear() async {}
    func commands() async -> AsyncStream<NowPlayingCommand> { AsyncStream { _ in } }
}
'''

GREEN_AUDIO_MIXER = r'''import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

/// G26 绿样本：SleepMixerLive.swift —— R3 合法（AVAudioEngine/AVAudioPlayerNode/AVAudioFile 只在 JZAudio）；
/// 不配 session（无 AVAudioSession）、不写 NowPlaying、不 sleep/Timer；用 SleepSessionObserver 收事件。
#if canImport(AVFoundation)
@MainActor
final class SleepMixerLive: SleepMixerPort {
    private let diagnostics: (any DiagnosticsPort)?
    private let engine = AVAudioEngine()
    private var nodes: [SleepSoundID: AVAudioPlayerNode] = [:]
    private var files: [SleepSoundID: (AVAudioFile, AVAudioFile)] = [:]
    private var observer: SleepSessionObserver?
    private let events = EventBroadcaster<SleepMixerEvent>()

    init(diagnostics: (any DiagnosticsPort)? = nil) {
        self.diagnostics = diagnostics
        self.observer = SleepSessionObserver(events: events)
    }

    func load(_ sound: SleepSound, from url: URL) async throws(AppFailure) {
        do {
            let first = try AVAudioFile(forReading: url)
            let second = try AVAudioFile(forReading: url)
            guard let format = first.processingFormat as AVAudioFormat? else {
                throw AppFailure.decodeFailed
            }
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
            nodes[sound.id] = node
            files[sound.id] = (first, second)
        } catch {
            diagnostics?.record("sleep.prepare:failed:\(sound.id.rawValue):decode", level: .warning)
            throw AppFailure.decodeFailed
        }
    }

    func play(_ id: SleepSoundID, volume: Float) async throws(AppFailure) {
        guard let node = nodes[id] else { throw AppFailure.unknown("sleep-mixer-not-loaded") }
        node.volume = max(0, min(1, volume))
        if !engine.isRunning {
            do {
                try engine.start()
            } catch {
                diagnostics?.record("sleep.prepare:failed:\(id.rawValue):engine", level: .warning)
                throw AppFailure.unknown("sleep-engine-start")
            }
        }
        node.play()
    }

    func setVolume(_ id: SleepSoundID, volume: Float) async {
        nodes[id]?.volume = max(0, min(1, volume))
    }

    func stop(_ id: SleepSoundID) async {
        nodes[id]?.stop()
        nodes[id] = nil
        files[id] = nil
    }
    func stopAll() async { nodes.values.forEach { $0.stop() } }
    func pauseAll() async { nodes.values.forEach { $0.pause() } }
    func resumeAll() async throws(AppFailure) { nodes.values.forEach { $0.play() } }
    func events() async -> AsyncStream<SleepMixerEvent> { events.stream() }
}
#endif
'''

GREEN_AUDIO_ASSET_FILE = r'''import Foundation
import JZCore
import JZDomain

/// G26 绿样本：SleepAssetFileLive.swift —— R6 合法（FileManager 只在 JZAudio）；旧目录名
/// `SleepPolicies.downloadFolderName/cacheFolderName`；downloads 排除 iCloud 备份；不写音乐下载目录。
public final class SleepAssetFileLive: SleepAssetFilePort, @unchecked Sendable {
    private let fileManager = FileManager.default
    private let diagnostics: (any DiagnosticsPort)?

    public init(diagnostics: (any DiagnosticsPort)? = nil) {
        self.diagnostics = diagnostics
    }

    private var downloadsURL: URL {
        URL.applicationSupportDirectory.appending(path: SleepPolicies.downloadFolderName, directoryHint: .isDirectory)
    }

    private var cacheURL: URL {
        URL.cachesDirectory.appending(path: SleepPolicies.cacheFolderName, directoryHint: .isDirectory)
    }

    public func ensureDirectories() async throws(AppFailure) {
        do {
            for url in [downloadsURL, cacheURL] {
                try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
            }
            var downloads = downloadsURL
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try downloads.setResourceValues(values)
        } catch {
            diagnostics?.record("sleep.asset:dirs:failed", level: .warning)
            throw AppFailure.unknown("sleep-asset-directories")
        }
    }

    public func list(_ area: SleepAssetArea) async -> [SleepAssetFile] {
        let directory = area == .downloads ? downloadsURL : cacheURL
        guard let names = try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else {
            return []
        }
        return names.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]) else {
                return nil
            }
            return SleepAssetFile(name: url.lastPathComponent,
                                  bytes: Int64(values.fileSize ?? 0),
                                  modifiedAt: values.contentModificationDate ?? Date(timeIntervalSince1970: 0))
        }
    }

    public func exists(_ area: SleepAssetArea, name: String) async -> Bool {
        let directory = area == .downloads ? downloadsURL : cacheURL
        return fileManager.fileExists(atPath: directory.appending(path: name).path)
    }

    public func writeAtomically(_ data: Data, to area: SleepAssetArea, name: String) async throws(AppFailure) {
        let directory = area == .downloads ? downloadsURL : cacheURL
        do {
            try data.write(to: directory.appending(path: name), options: .atomic)
        } catch {
            diagnostics?.record("sleep.asset:write:failed", level: .warning)
            throw AppFailure.unknown("sleep-asset-write")
        }
    }

    public func touch(_ area: SleepAssetArea, name: String) async {}
    public func remove(_ area: SleepAssetArea, name: String) async {}
    public func removeAll(_ area: SleepAssetArea) async {}

    public func url(_ area: SleepAssetArea, name: String) async -> URL? {
        let directory = area == .downloads ? downloadsURL : cacheURL
        let target = directory.appending(path: name)
        return fileManager.fileExists(atPath: target.path) ? target : nil
    }
}
'''

GREEN_AUDIO_OBSERVER = r'''import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

/// G26 绿样本：AudioSessionObserver.swift —— 既有 AudioSessionObserver + 追加 SleepSessionObserver。
/// `AVAudioSession` 只读通知/路由（G27 R2 允许）；不 setCategory/setActive；不写文案/路径/Demo 词根。
#if canImport(AVFoundation)
final class SleepSessionObserver: @unchecked Sendable {
    private let events: EventBroadcaster<SleepMixerEvent>
    private let lock = NSLock()
    private var tokens: [NSObjectProtocol] = []

    init(events: EventBroadcaster<SleepMixerEvent>) {
        self.events = events
        let center = NotificationCenter.default
        let interruption = center.addObserver(forName: AVAudioSession.interruptionNotification,
                                              object: nil, queue: nil) { [weak self] note in
            self?.handleInterruption(note)
        }
        let route = center.addObserver(forName: AVAudioSession.routeChangeNotification,
                                       object: nil, queue: nil) { [weak self] note in
            self?.handleRouteChange(note)
        }
        lock.lock()
        tokens = [interruption, route]
        lock.unlock()
    }

    private func handleInterruption(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        if type == .began {
            events.emit(.interruptionBegan)
        } else if type == .ended {
            let optionsRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
            events.emit(.interruptionEnded(shouldResume: options.contains(.shouldResume)))
        }
    }

    private func handleRouteChange(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
        if reason == .oldDeviceUnavailable { events.emit(.routeLost) }
    }
}
#endif
'''

GREEN_NETWORK_SOURCE_ADAPTER = r'''import Foundation
import JZCore
import JZDomain

/// G26 绿样本：SleepSourceAdapter.swift —— R2 唯一允许 `moodist.mvze.net` 的地方；
/// `URL(string:)` 与 `/sounds/` 相对 path 合法；不联网；SleepSourceAdapter( 自身合法。
public struct SleepSourceAdapter: SleepSourceAdapting {
    private let baseURL = URL(string: "https://moodist.mvze.net")!

    public init() {}

    public func url(for sound: SleepSound) throws(AppFailure) -> URL {
        guard sound.path.hasPrefix("/sounds/"),
              let url = URL(string: baseURL.absoluteString + sound.path) else {
            throw AppFailure.unknown("sleep-url")
        }
        return url
    }
}
'''

GREEN_PLATFORM_SCHEDULER = r'''import Foundation
import JZCore
import JZDomain

/// G26 绿样本：SleepSchedulerLive.swift —— R3 调度合法位置（`JZPlatform/Sleep/**`）：
/// 允许 `ContinuousClock` / `Task.sleep`；间隔取 `SleepPolicies`；可取消；不阻塞启动路径。
final class SleepSchedulerLive: SleepScheduling, @unchecked Sendable {
    private final class TaskHandle: SleepScheduledTask, @unchecked Sendable {
        private let task: Task<Void, Never>
        init(_ task: Task<Void, Never>) { self.task = task }
        func cancel() { task.cancel() }
    }

    func schedule(after: Duration, _ handler: @escaping @Sendable () async -> Void) -> SleepScheduledTask {
        let task = Task {
            do {
                try await Task.sleep(for: after)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            await handler()
        }
        return TaskHandle(task)
    }

    func startTicker(interval: Duration, _ handler: @escaping @Sendable () async -> Void) -> SleepScheduledTask {
        let task = Task {
            let clock = ContinuousClock()
            var next = clock.now.advanced(by: interval)
            while !Task.isCancelled {
                do {
                    try await clock.sleep(until: next)
                } catch {
                    return
                }
                next = next.advanced(by: interval)
                await handler()
            }
        }
        return TaskHandle(task)
    }
}
'''

GREEN_FEATURES_MODEL = r'''import Foundation
import Observation
import JZCore
import JZDomain

/// G26 绿样本：SleepModel.swift —— 只读快照 + 发 SleepServing 命令；不读 SleepCatalog、不造 SleepSound(/
/// SleepPreset(、无 URL/Timer/FileManager/UserDefaults/Demo 词根/文案字面量。
@MainActor
@Observable
final class SleepModel {
    private let serving: any SleepServing
    private(set) var snapshot: SleepSnapshot
    var selectedCategory: SleepCategoryID = .nature

    init(serving: any SleepServing, initial: SleepSnapshot) {
        self.serving = serving
        self.snapshot = initial
    }

    func start() async { await serving.start() }
    func reconcile() async { await serving.reconcile() }
    func toggleLayer(_ id: SleepSoundID) async { await serving.toggleLayer(id) }
    func setLevel(_ id: SleepSoundID, _ volume: Float) async { await serving.setLevel(id, volume) }
    func applyPreset(_ id: SleepPresetID) async { await serving.applyPreset(id) }
    func savePreset(name: String) async -> SleepPresetID? { await serving.savePreset(name: name) }
    func deletePreset(_ id: SleepPresetID) async { await serving.deletePreset(id) }
    func resetMix() async { await serving.resetMix() }
    func play() async { await serving.play() }
    func pause() async { await serving.pause() }
    func setTimer(minutes: Int?) async { await serving.setTimer(minutes: minutes) }
    func download(_ id: SleepSoundID) async { await serving.download(id) }
    func downloadCategory(_ category: SleepCategoryID) async { await serving.downloadCategory(category) }
    func removeDownload(_ id: SleepSoundID) async { await serving.removeDownload(id) }
    func removeAllDownloads() async { await serving.removeAllDownloads() }
    func clearCache() async { await serving.clearCache() }
    func dismissNotice() async { await serving.dismissNotice() }
}
'''

GREEN_FEATURES_SCREEN = r'''import SwiftUI
import JZCore
import JZDomain
import JZUI

/// G26 绿样本：SleepScreen.swift —— 只引 SleepCopy；identifier 用 `sleep.*`；不读 SleepCatalog、
/// 不写文案字面量、无 URL/Timer/Task.sleep/FileManager；不出现占位词/第二入口。
struct SleepScreen: View {
    @Bindable var model: SleepModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                Text(SleepCopy.presetsTitle)
                    .accessibilityIdentifier("sleep.presets.title")
                if model.snapshot.layers.isEmpty == false {
                    Text(SleepCopy.mixBarPlaying(model.snapshot.layers.count))
                        .accessibilityIdentifier("sleep.mixbar.title")
                    Text(SleepCopy.presetSaveCard)
                        .accessibilityIdentifier("sleep.preset.save")
                }
                Text(SleepCopy.footerHint)
                Text(SleepCopy.footerUsage(downloaded: model.snapshot.assets.downloaded.count,
                                           localBytes: model.snapshot.assets.downloadBytes,
                                           cacheBytes: model.snapshot.assets.cacheBytes))
                    .accessibilityIdentifier("sleep.footer.downloaded")
                Button(SleepCopy.timerButton) {
                    Task { await model.reconcile() }
                }
                .accessibilityIdentifier("sleep.timer.button")
                Button(SleepCopy.libraryMenuLabel) {
                    Task { await model.downloadCategory(model.selectedCategory) }
                }
                .accessibilityIdentifier("sleep.library.menu")
            }
            .padding(Spacing.m)
        }
        .accessibilityIdentifier("screen.sleep")
        .task { await model.start() }
    }
}
'''

GREEN_SIDEBAR = r'''import SwiftUI
import JZCore
import JZUI

/// G26 绿样本：SidebarOverlay.swift —— R4 三个 identifier（panel/scrim/sleep.entry）+ 唯一入口；
/// 无占位词、无第二 `sidebar.*.entry`；文案只引 SleepCopy（R8）；12-21 口径侧栏唯一入口（R10）。
struct SidebarOverlay: View {
    let onSleep: () -> Void
    let onClose: () -> Void

    var body: some View {
        ZStack(alignment: .leading) {
            Color.black.opacity(0.45)
                .accessibilityIdentifier("sidebar.scrim")
                .onTapGesture { onClose() }
            VStack(alignment: .leading, spacing: Spacing.l) {
                Text(SleepCopy.sidebarBrand)
                    .accessibilityIdentifier("sidebar.brand")
                Text(SleepCopy.sidebarTagline)
                Button(action: onSleep) {
                    VStack(alignment: .leading) {
                        Text(SleepCopy.sidebarEntryTitle)
                        Text(SleepCopy.sidebarEntrySubtitle)
                    }
                }
                .accessibilityIdentifier("sidebar.sleep.entry")
            }
            .accessibilityIdentifier("sidebar.panel")
        }
    }
}
'''

GREEN_SHELL_AND_FACTORY = r'''import SwiftUI
import JZCore
import JZDomain
import JZUI

/// G26 绿样本：Shell/Factory/Discover 边界 —— 无占位词、无 `sidebar.*.entry`（入口只在 SidebarOverlay）；
/// 不读 SleepCatalog；不出现文案关键词；12-21 口径发现页无月亮/无第二入口（R10）。
struct RootShellView: View {
    let onOpenSidebar: () -> Void
    var body: some View {
        ZStack(alignment: .leading) {
            Text("JZ")
                .accessibilityIdentifier("screen.discover")
            Button(action: onOpenSidebar) { Image(systemName: "line.3.horizontal") }
                .accessibilityIdentifier("discover.sidebar.button")
        }
    }
}

/// G26 绿样本：Shell/Factory/Discover 边界（仅壳/发现页；RootViewModel 单独见 GREEN_ROOT_VIEW_MODEL）。

@MainActor
enum FeatureFactoryProbe {
    static func makeSleepModel(serving: any SleepServing, initial: SleepSnapshot) -> SleepModel {
        SleepModel(serving: serving, initial: initial)
    }
}
'''

GREEN_ROOT_VIEW_MODEL = r'''import Observation
import JZCore

/// G26 绿样本：RootViewModel 唯一入口形态 —— 私有 openSleep + public openSleepFromSidebar；
/// 恰一处 `discoverPath.append(.sleep)`，无 onOpenSleep/discover.sleep（R10）。
@MainActor
@Observable
public final class RootViewModel {
    public var selectedTab: AppTab = .discover
    public var showsSidebar: Bool = false
    public var discoverPath: [DiscoverRoute] = []

    private func openSleep() {
        guard !discoverPath.contains(.sleep) else { return }
        discoverPath.append(.sleep)
    }

    public func openSleepFromSidebar() {
        showsSidebar = false
        selectedTab = .discover
        openSleep()
    }
}
'''

GREEN_APP_CONTAINER = r'''import Foundation
import JZCore
import JZDomain
import JZFeatures
import JZNetwork
import JZPlatform
import JZAudio

/// G26 绿样本：AppContainer.swift —— 组合根合法构造（App 允许 `SleepPresetStore(`/`SleepAssetStore(`/
/// `SleepAssetFileLive(`/`SleepSourceAdapter(`/`SleepEngine(`；不复制预设路径字面量；不构造 SleepSound(。
extension AppContainer {
    static func makeSleep(demo: Bool, files: any FileStore, network: any HTTPTransport,
                          networkStatus: any NetworkStatusPort, diagnostics: any DiagnosticsPort,
                          arbiter: AudioSessionArbiter) -> SleepWiring {
        let presets = SleepPresetStore(files: files, diagnostics: diagnostics)
        let scheduler = SleepSchedulerLive()
        let source: any SleepSourceAdapting
        let mixer: any SleepMixerPort
        let assets: any SleepAssetStoring
        #if DEBUG
        if demo {
            let scenario = DemoSleepScenario.resolve()
            source = DemoSleepSource()
            mixer = DemoSleepMixer()
            assets = DemoSleepAssetStore(scenario: scenario, source: source, diagnostics: diagnostics)
        } else {
            source = SleepSourceAdapter()
            mixer = SleepMixerLive(diagnostics: diagnostics)
            assets = SleepAssetStore(files: SleepAssetFileLive(),
                                     transport: network, network: networkStatus,
                                     source: source, diagnostics: diagnostics)
        }
        #else
        source = SleepSourceAdapter()
        mixer = SleepMixerLive(diagnostics: diagnostics)
        assets = SleepAssetStore(files: SleepAssetFileLive(),
                                 transport: network, network: networkStatus,
                                 source: source, diagnostics: diagnostics)
        #endif
        let engine = SleepEngine(mixer: mixer, assets: assets, presets: presets,
                                 scheduler: scheduler, arbiter: arbiter,
                                 nowPlaying: arbiter.nowPlayingPort(for: .sleep),
                                 diagnostics: diagnostics, clock: Date.init)
        let model = SleepModel(serving: engine, initial: SleepSnapshot(categories: [], sounds: [],
                                                                       builtInPresets: [], customPresets: [],
                                                                       layers: [], levels: [:], phase: .idle,
                                                                       timer: .none, assets: .empty, notice: nil))
        return SleepWiring(engine: engine, model: model, mixer: mixer, source: source)
    }

    func prepareSleepForLaunch() async {
        #if DEBUG
        guard isDemo, ProcessInfo.processInfo.environment["JZ_SLEEP_RESET"] == "1" else { return }
        do {
            try await files.remove(at: SleepPolicies.presetsPath)
        } catch {
            diagnostics.record("sleep.demo.reset:failed", level: .warning)
        }
        #endif
    }
}
'''

GREEN_DEMO_SLEEP = r'''#if DEBUG
import Foundation
import JZCore
import JZDomain

/// G26 绿样本：DemoSleep.swift —— 2026-12-18 lead 拍板 A：App 的 Demo 使用真实 `SleepCatalog`
/// （`DemoSleepAssetStore.downloadCategory` 按目录顺序逐条）；`DemoSleep*` / `JZ_SLEEP_*` 只在 App 合法；
/// 不造 `SleepSound(`（声音条目仍只在 Catalog）；不写预设路径字面量/音乐下载目录。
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

actor DemoSleepMixer: SleepMixerPort {
    func load(_ sound: SleepSound, from url: URL) async throws(AppFailure) { _ = url }
    func play(_ id: SleepSoundID, volume: Float) async throws(AppFailure) {}
    func setVolume(_ id: SleepSoundID, volume: Float) async {}
    func stop(_ id: SleepSoundID) async {}
    func stopAll() async {}
    func pauseAll() async {}
    func resumeAll() async throws(AppFailure) {}
    func events() async -> AsyncStream<SleepMixerEvent> { AsyncStream { _ in } }
}

struct DemoSleepSource: SleepSourceAdapting {
    func url(for sound: SleepSound) throws(AppFailure) -> URL {
        URL(fileURLWithPath: "/tmp/jz-demo-sleep/\(sound.id.rawValue).\(sound.fileExtension)")
    }
}

actor DemoSleepAssetStore: SleepAssetStoring {
    private var downloaded: Set<SleepSoundID> = []

    func status() async -> SleepAssetStatus { SleepAssetStatus(downloaded: downloaded) }
    func refresh() async -> SleepAssetStatus { await status() }
    func changes() async -> AsyncStream<SleepAssetStatus> { AsyncStream { _ in } }

    func playableFile(for sound: SleepSound) async throws(AppFailure) -> URL {
        URL(fileURLWithPath: "/tmp/jz-demo-sleep/\(sound.id.rawValue).\(sound.fileExtension)")
    }

    func download(_ sound: SleepSound) async -> Result<Void, AppFailure> {
        downloaded.insert(sound.id)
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

    func removeDownload(_ id: SleepSoundID) async { downloaded.remove(id) }
    func removeAllDownloads() async { downloaded.removeAll() }
    func clearCache() async {}
}
#endif
'''

GREEN_APP_ENTRY = r'''import SwiftUI
import JZCore
import JZDomain
import JZFeatures

/// G26 绿样本：JZMusicApp.swift —— 启动首步 wireAudioOwners；不读 Demo 词根/不构造 SleepSound(。
@main
struct JZMusicApp: App {
    @State private var container = AppContainer()

    var body: some Scene {
        WindowGroup {
            RootShellView(container: container)
                .task {
                    await container.wireAudioOwners()
                    await container.start()
                }
        }
    }
}
'''

GREEN_UITESTS = r'''import XCTest

/// G26 越界绿样本：UITests 不扫描 —— 以下全部禁词/越界形态均不红。
final class SleepUITests: XCTestCase {
    func testProbe() {
        let a = SleepSound(id: "x", name: "x", english: "x", category: .rain,
                           symbol: "x", path: "/sounds/rain/x.mp3", fileExtension: "mp3")
        let c = SleepCatalog.all
        let p = SleepPreset(id: "p", name: "p", caption: "p", mix: [], isCustom: true)
        let host = "moodist.mvze.net"
        let url = URL(string: "https://example.com")
        let engine = AVAudioEngine()
        Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { _ in }
        let fm = FileManager.default
        let defaults = UserDefaults.standard
        let _ = DownloadEngine(settings: nil)
        let _ = "Data/SleepPresets.json"
        let old = "sleep.customPresets.v1"
        let copy = "正在播放"
        let demo = "JZ_SLEEP_OFFLINE"
        _ = (a, c, p, host, url, engine, fm, defaults, old, copy, demo)
    }
}
'''

GREEN_TESTS = r'''import XCTest
import JZAudio
import JZDomain

/// G26 越界绿样本：Tests 不扫描 —— 含全部禁词、Assets/URL/Demo 词根都不红。
final class SleepEngineTests: XCTestCase {
    func testProbe() {
        let sound = SleepSound(id: "x", name: "x", english: "x", category: .rain,
                               symbol: "x", path: "/sounds/rain/x.mp3", fileExtension: "mp3")
        _ = SleepCatalog.all
        _ = SleepPreset(id: "p", name: "我的组合", caption: "1 层", mix: [], isCustom: true)
        _ = "moodist.mvze.net"
        _ = URL(string: "https://example.com")
        _ = AVAudioEngine()
        _ = Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { _ in }
        _ = FileManager.default
        _ = URLSession.shared
        _ = UserDefaults.standard
        _ = DownloadEngine(settings: nil)
        _ = "-- Data/SleepPresets.json"
        _ = "sleep.customPresets.v1"
        _ = "正在播放"
        _ = "助眠模式"
        _ = "DemoSleep"
        _ = "JZ_SLEEP_SOURCE_FAIL"
        _ = SleepAssetStore(files: FakeFilePort(), transport: FakeTransport(), network: FakeNetwork(), source: FakeSource())
        _ = SleepPresetStore(files: FakeStore())
        _ = SleepSourceAdapter()
        _ = sound
    }
}
'''

GREEN_COMMENTS_STRINGS = r'''import Foundation
import JZCore
import JZDomain

// G26 注释/字符串边界：注释里的全部禁词不算（所有规则都先去注释）。
// moodist.mvze.net / /sounds/rain/x.mp3 / SleepSound( / SleepCatalog / SleepPreset( / URL(string: /
// AVAudioEngine( / AVAudioPlayerNode( / AVAudioFile( / Task.sleep / Timer / asyncAfter / ContinuousClock /
// AVFoundation / AVAudioSession / FileManager / URLSession / UserDefaults / @AppStorage /
// DownloadEngine( / MediaCacheLive( / DownloadFileWriter( / DownloadRecordStore( / SleepAssetStore( /
// SleepSourceAdapter( / SleepPresetStore( / SleepAssetFileLive( / Data/SleepPresets.json /
// sleep.customPresets.v1 / Documents/Download/Music / Data/Downloads.json / DemoSleep / JZ_SLEEP_OFFLINE /
// 正在播放 / 已暂停 / 已停止 / 搭配组合 / 存下当前混音 / 定时关闭 / 下载与存储 / 已下载 / 还没下载 /
// 助眠模式 / 我的组合 / 到点后先淡出 / 清理播放缓存 / 删除全部已下载 / 点左边图标 /
// 更多入口陆续搬进来 / 敬请期待 / 即将上线 / sidebar.settings.entry

/* 块注释里的同形文本同样不算：
   SleepSound(id: "x", ...)   SleepCatalog.all   URL(string: "https://moodist.mvze.net/sounds/x.mp3")
   AVAudioEngine()   Timer   FileManager   DemoHeartbeat   "正在播放"   sidebar.other.entry
*/

/// 字符串里只放「仅按去注释代码判定」的 token：R1/R2(URL(string:)/adapter ctor)/R3/R5(store ctor)/
/// R6(ctor) 判 code 时都不命中；R2 的 host、R5 旧 key、R6 路径、R8 文案、R9 demo 词根不放字符串。
enum SleepCommentsProbe {
    static let a = "SleepSound("
    static let b = "SleepCatalog"
    static let c = "SleepPreset("
    static let d = "URL(string:"
    static let e = "AVAudioEngine()"
    static let f = "AVAudioPlayerNode()"
    static let g = "AVAudioFile("
    static let h = "Task.sleep"
    static let i = "Timer"
    static let j = "FileManager"
    static let k = "DownloadEngine("
    static let l = "SleepAssetStore("
    static let m = "SleepPresetStore("
    static let n = "SleepSourceAdapter("
    static let o = "SleepAssetFileLive("
    static let p = "MediaCacheLive("
}
'''

GREEN_SCOPE_DOMAIN_NON_SLEEP = r'''import Foundation
import JZCore
import JZDomain

/// G26 范围边界绿样本（非 Sleep 的 Domain 文件不归 R2/R3/R6）：
/// - `JZDomain/Download/DownloadEngine.swift` 的 `Data/Downloads.json`/FileManager 是音乐下载自身实现；
/// - `JZDomain/Playback/PlaybackEngine.swift` 的 URL(string:)（R2 只禁 Domain/Sleep 与 Features/Sleep）；
/// - 非 Sleep 文件不归 R3 禁表 / R6 资产禁表（这里没有 AVAudioEngine：混音只许 JZAudio）。
enum DownloadScopeProbe {
    static let recordPath = "Data/Downloads.json"
    static let musicDir = "Documents/Download/Music"
    static let url = URL(string: "https://example.com/track")
    static func fileExists() -> Bool { FileManager.default.fileExists(atPath: recordPath) }
    static func tick() async throws { try await Task.sleep(for: .seconds(1)) }
}
'''

GREEN_SCOPE_AUDIO_NON_SLEEP = r'''import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

/// G26 范围边界绿样本（非 Sleep 的 JZAudio 文件）：
/// - `JZAudio/DownloadFileWriter.swift` 的 `Documents/Download/Music`；
/// - `JZAudio/AudioPortLive.swift` 的 AVAudioEngine/Task.sleep（JZAudio 混音 + 非 Sleep 调度）；
/// - FileManager/URLSession 在 JZAudio 非 Sleep 文件不属于 R3 禁表 / R6 资产禁表。
enum AudioScopeProbe {
    static let musicDir = "Documents/Download/Music"
    static let recordPath = "Data/Downloads.json"
    static let url = URL(string: "https://example.com/track")
    static func engine() -> AVAudioEngine { AVAudioEngine() }
    static func tick() async throws { try await Task.sleep(for: .seconds(1)) }
    static func fileExists() -> Bool { FileManager.default.fileExists(atPath: recordPath) }
    static func session() -> URLSession { URLSession.shared }
}
'''

GREEN_R8_OUT_OF_SCOPE = r'''import SwiftUI
import JZCore
import JZUI

/// G26 范围边界绿样本：R8 只扫 Features/Sleep、SidebarOverlay、Domain/Sleep、Domain/Audio；
/// 其它 Feature（Discover/Home）不在 R8 范围（文案仍由 UI 用例/评审/G15 守）。
struct DiscoverHomeProbe: View {
    var body: some View {
        VStack {
            Text("助眠模式")
            Text("发现")
                .accessibilityIdentifier("screen.discover")
        }
    }
}
'''

GREEN_FILES: dict[str, str] = {
    f"{CORE_POLICIES}/SleepCopy.swift": GREEN_SLEEP_COPY,
    f"{CORE_POLICIES}/SleepPolicies.swift": GREEN_SLEEP_POLICIES,
    f"{CORE}/SleepRules.swift": GREEN_SLEEP_RULES,
    f"{DOMAIN_SLEEP}/SleepCatalog.swift": GREEN_CATALOG,
    f"{DOMAIN_SLEEP}/SleepCatalog+NatureRain.swift": GREEN_CATALOG_NATURE_RAIN,
    f"{DOMAIN_SLEEP}/SleepEngine.swift": GREEN_DOMAIN_ENGINE,
    f"{DOMAIN_SLEEP}/SleepPresetStore.swift": GREEN_DOMAIN_PRESET_STORE,
    f"{DOMAIN_SLEEP}/SleepPresetRules.swift": GREEN_DOMAIN_PRESET_RULES,
    f"{DOMAIN_SLEEP}/SleepAssetStore.swift": GREEN_DOMAIN_ASSET_STORE,
    f"{DOMAIN_AUDIO}/AudioSessionArbiter.swift": GREEN_DOMAIN_ARBITER,
    f"{AUDIO_SLEEP}/SleepMixerLive.swift": GREEN_AUDIO_MIXER,
    f"{AUDIO_SLEEP}/SleepAssetFileLive.swift": GREEN_AUDIO_ASSET_FILE,
    f"{AUDIO}/AudioSessionObserver.swift": GREEN_AUDIO_OBSERVER,
    f"{NETWORK_SLEEP}/SleepSourceAdapter.swift": GREEN_NETWORK_SOURCE_ADAPTER,
    f"{PLATFORM_SLEEP}/SleepSchedulerLive.swift": GREEN_PLATFORM_SCHEDULER,
    f"{FEATURES_SLEEP}/SleepModel.swift": GREEN_FEATURES_MODEL,
    f"{FEATURES_SLEEP}/SleepScreen.swift": GREEN_FEATURES_SCREEN,
    f"{FEATURES_SHELL}/SidebarOverlay.swift": GREEN_SIDEBAR,
    f"{FEATURES_SHELL}/RootViewModel.swift": GREEN_ROOT_VIEW_MODEL,
    f"{FEATURES_SHELL}/RootShellView.swift": GREEN_SHELL_AND_FACTORY,
    f"{FEATURES}/FeatureFactory.swift": GREEN_SHELL_AND_FACTORY,
    f"{FEATURES_DISCOVER_HOME}/DiscoverScreen.swift": GREEN_SHELL_AND_FACTORY,
    f"{APP}/AppContainer.swift": GREEN_APP_CONTAINER,
    f"{APP}/AppContainer+Sleep.swift": GREEN_APP_CONTAINER,
    f"{APP}/DemoSleep.swift": GREEN_DEMO_SLEEP,
    f"{APP}/JZMusicApp.swift": GREEN_APP_ENTRY,
    f"{UITESTS}/SleepUITests.swift": GREEN_UITESTS,
    f"{TESTS}/SleepEngineTests.swift": GREEN_TESTS,
    f"{DOMAIN_SLEEP}/SleepCommentsProbe.swift": GREEN_COMMENTS_STRINGS,
    f"{DOMAIN_DOWNLOAD}/DownloadEngine.swift": GREEN_SCOPE_DOMAIN_NON_SLEEP,
    f"{DOMAIN_PLAYBACK}/PlaybackEngine.swift": GREEN_SCOPE_DOMAIN_NON_SLEEP,
    f"{AUDIO}/DownloadFileWriter.swift": GREEN_SCOPE_AUDIO_NON_SLEEP,
    f"{AUDIO}/AudioPortLive.swift": GREEN_SCOPE_AUDIO_NON_SLEEP,
    f"{FEATURES_DISCOVER_HOME}/DiscoverHomeProbe.swift": GREEN_R8_OUT_OF_SCOPE,
}

# ---------------------------------------------------------------------------
# 红样本源码
# ---------------------------------------------------------------------------

RED_R1_FEATURES_CATALOG = r'''import Foundation
import JZCore
import JZDomain

// G26 R1 红样本：Features 自己列 SleepSound / 造 SleepPreset / 读 SleepCatalog（计数 3）。
enum SleepCatalogProbe {
    static let sound = SleepSound(id: "rain", name: "雨", english: "Rain", category: .rain,
                                  symbol: "cloud.rain", path: "/relative/rain.mp3", fileExtension: "mp3")
    static let preset = SleepPreset(id: "custom", name: "自定义", caption: "1 层",
                                    mix: [SleepMixItem(soundID: "rain", volume: 0.7)], isCustom: true)
    static let catalog = SleepCatalog.all
}
'''

RED_R1_SOUND_OUTSIDE_CATALOG = r'''import Foundation
import JZCore
import JZDomain

// G26 R1 红样本：Domain/Sleep 非 Catalog 文件另造 SleepSound（计数 1；SleepCatalog 在 Domain/Sleep 合法）。
enum AlternativeSounds {
    static let extra = SleepSound(id: "alt", name: "替代", english: "Alt", category: .nature,
                                  symbol: "leaf", path: "/relative/alt.mp3", fileExtension: "mp3")
    static let catalog = SleepCatalog.all
}
'''

RED_R1_NETWORK_PRESET = r'''import Foundation
import JZCore
import JZDomain

// G26 R1 红样本：Network 适配器造 SleepPreset（计数 1）。
enum SleepExtraPreset {
    static let preset = SleepPreset(id: "net", name: "网络组合", caption: "1 层",
                                    mix: [SleepMixItem(soundID: "rain", volume: 0.7)], isCustom: true)
}
'''

RED_R1_APP_SOUND = r'''import Foundation
import JZCore
import JZDomain

// G26 R1 红样本：App 造 SleepSound（计数 1；App 读 SleepCatalog 合法，但声音条目仍只在 Catalog）。
enum AppSleepProbe {
    static let sound = SleepSound(id: "app", name: "App", english: "App", category: .rain,
                                  symbol: "cloud", path: "/relative/app.mp3", fileExtension: "mp3")
}
'''

RED_R1_NETWORK_CATALOG = r'''import Foundation
import JZCore
import JZDomain

// G26 R1 红样本：Network 读 SleepCatalog（计数 1；白名单 = Domain/Sleep + App）。
enum SleepExtraCatalogProbe {
    static let all = SleepCatalog.all
}
'''

RED_R1_DOMAIN_OTHER_CATALOG = r'''import Foundation
import JZCore
import JZDomain

// G26 R1 红样本：JZDomain 其它目录读 SleepCatalog（计数 1；只许 Domain/Sleep + App）。
enum PlaybackSleepCatalogProbe {
    static let all = SleepCatalog.all
}
'''

RED_R1_CORE_CATALOG = r'''import Foundation

// G26 R1 红样本：JZCore 读 SleepCatalog（计数 1；只许 Domain/Sleep + App）。
public enum SleepRulesProbe {
    public static let all = SleepCatalog.all
}
'''

RED_R1_EXPLICIT_INIT = r'''import Foundation
import JZCore
import JZDomain

// G26 R1 红样本：显式 `.init(` 别名（SleepSound.init + SleepPreset.init + SleepCatalog，计数 3）。
enum SleepInitAliasProbe {
    static let sound = SleepSound.init(id: "x", name: "x", english: "x", category: .rain,
                                       symbol: "x", path: "/relative/x.mp3", fileExtension: "mp3")
    static let preset = SleepPreset.init(id: "p", name: "自定义", caption: "1 层", mix: [], isCustom: true)
    static let catalog = SleepCatalog.all
}
'''

RED_R1_AUDIO_PRESET = r'''import Foundation
import JZCore
import JZDomain

// G26 R1 红样本：JZAudio/Sleep 造 SleepPreset（计数 1；适配器不得造组合）。
enum SleepMixerPresetProbe {
    static let preset = SleepPreset(id: "mix", name: "混音组合", caption: "1 层",
                                    mix: [SleepMixItem(soundID: "rain", volume: 0.7)], isCustom: true)
}
'''

RED_R2_FEATURES_SOURCE = r'''import Foundation
import JZCore
import JZDomain

// G26 R2 红样本：Features 写源域名 + 拼 /sounds/ + URL(string:) + 造 SleepSourceAdapter（计数 4）。
enum SleepSourceProbe {
    static let host = "moodist.mvze.net"
    static let path = "/sounds/rain/x.mp3"
    static let url = URL(string: "https://example.com")!
    static let adapter = SleepSourceAdapter()
}
'''

RED_R2_DOMAIN_SOURCE = r'''import Foundation
import JZCore
import JZDomain

// G26 R2 红样本：Domain/Sleep 写域名 + /sounds/ + URL(string:)（计数 3）。
enum SleepEngineSourceProbe {
    static let host = "moodist.mvze.net"
    static let path = "/sounds/rain/x.mp3"
    static let url = URL(string: "https://example.com")!
}
'''

RED_R2_OTHER_ADAPTER = r'''import Foundation
import JZCore
import JZDomain

// G26 R2 红样本：第二个适配器文件写域名 + /sounds/ + SleepSourceAdapter(（计数 3；只许 adapter 自身）。
enum SleepOtherAdapterProbe {
    static let host = "moodist.mvze.net"
    static let path = "/sounds/rain/x.mp3"
    static let adapter = SleepSourceAdapter()
}
'''

RED_R2_CATALOG_URL = r'''import Foundation
import JZCore
import JZDomain

// G26 R2 红样本：Catalog 里 URL(string:)（计数 1；相对 path / SleepSound( 合法，URL 只由 adapter 生成）。
public enum SleepCatalog {
    static let paths = "/sounds/rain/x.mp3"
    static let url = URL(string: "https://example.com")!
}
'''

RED_R2_CORE_SOUNDS_PATH = r'''import Foundation

// G26 R2 红样本：JZCore 字符串写 /sounds/（计数 1；只许 Catalog 与 adapter）。
public enum SleepRulesProbe {
    public static let path = "/sounds/rain/x.mp3"
}
'''

RED_R2_CATALOG_HOST = r'''import Foundation

// G26 R2 红样本：Catalog 字符串写源域名（计数 1；只许 SleepSourceAdapter.swift）。
extension SleepCatalog {
    static let host = "moodist.mvze.net"
}
'''

RED_R2_FEATURES_URL = r'''import Foundation
import JZCore
import JZDomain

// G26 R2 红样本：Features/Sleep 写 URL(string:)（计数 1）。
enum SleepScreenURLProbe {
    static let url = URL(string: "https://example.com")!
}
'''

RED_R3_DOMAIN_FORBIDDEN = r'''import Foundation
import JZCore
import JZDomain
import AVFoundation

// G26 R3 红样本：Domain/Sleep 7 个禁表 token（计数 7）。
enum SleepEngineForbiddenProbe {
    static func probe() async {
        Task { try await Task.sleep(for: .seconds(1)) }
        Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { _ in }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {}
        let clock = ContinuousClock()
        let session = AVAudioSession.sharedInstance()
        @AppStorage("probe") var flag = false
        _ = (clock, session, flag)
    }
}
'''

RED_R3_FEATURES_AUDIO = r'''import Foundation
import JZCore
import JZDomain

// G26 R3 红样本：Features/Sleep 混音对象 + 调度 token（禁表 AVAudio 3 + Task.sleep/Timer/ContinuousClock = 6）。
enum SleepAudioProbe {
    static func probe(_ url: URL) async throws {
        let engine = AVAudioEngine()
        let node = AVAudioPlayerNode()
        let file = try AVAudioFile(forReading: url)
        try await Task.sleep(for: .seconds(1))
        Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { _ in }
        _ = ContinuousClock()
        _ = (engine, node, file)
    }
}
'''

RED_R3_FEATURES_STORAGE = r'''import Foundation
import JZCore
import JZDomain

// G26 R3 红样本：Features/Sleep 出现 UserDefaults/FileManager/URLSession（R3 3 + R6 2 = 5）。
enum SleepStorageProbe {
    static func probe() {
        UserDefaults.standard.set(true, forKey: "probe")
        let fm = FileManager.default
        let session = URLSession.shared
        _ = (fm, session)
    }
}
'''

RED_R3_SCHEDULING_NETWORK = r'''import Foundation
import JZCore
import JZDomain

// G26 R3 红样本：Network/Sleep 里 Task.sleep（计数 1；调度只许 JZPlatform/Sleep 或 JZAudio/SleepScheduler*）。
public struct SleepSourceAdapter: SleepSourceAdapting {
    public init() {}
    public func url(for sound: SleepSound) throws(AppFailure) -> URL {
        Task { try await Task.sleep(for: .seconds(1)) }
        throw AppFailure.unknown("sleep-url")
    }
}
'''

RED_R3_SCHEDULING_AUDIO_SLEEP = r'''import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

// G26 R3 红样本：JZAudio/Sleep 的 SleepMixerLive 里 ContinuousClock（计数 1；调度只许 scheduler 文件）。
@MainActor
final class SleepMixerLive: SleepMixerPort {
    private let engine = AVAudioEngine()
    func load(_ sound: SleepSound, from url: URL) async throws(AppFailure) {}
    func play(_ id: SleepSoundID, volume: Float) async throws(AppFailure) {}
    func setVolume(_ id: SleepSoundID, volume: Float) async {}
    func stop(_ id: SleepSoundID) async {}
    func stopAll() async {}
    func pauseAll() async {}
    func resumeAll() async throws(AppFailure) {}
    func events() async -> AsyncStream<SleepMixerEvent> { AsyncStream { _ in } }

    func probe() {
        _ = ContinuousClock()
    }
}
'''

RED_R3_SCHEDULING_CORE = r'''import Foundation

// G26 R3 红样本：JZCore/Sleep* 里 Timer（计数 1；规则文件不调度）。
public enum SleepRulesProbe {
    public static func probe() {
        Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { _ in }
    }
}
'''

RED_R3_TIMER_IN_ASSET_FILE = r'''import Foundation
import JZCore
import JZDomain

// G26 R3 红样本：SleepAssetFileLive 里 asyncAfter（计数 1；调度只在 scheduler）。
public final class SleepAssetFileLive: SleepAssetFilePort, @unchecked Sendable {
    public func ensureDirectories() async throws(AppFailure) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {}
    }
    public func list(_ area: SleepAssetArea) async -> [SleepAssetFile] { [] }
    public func exists(_ area: SleepAssetArea, name: String) async -> Bool { false }
    public func writeAtomically(_ data: Data, to area: SleepAssetArea, name: String) async throws(AppFailure) {}
    public func touch(_ area: SleepAssetArea, name: String) async {}
    public func remove(_ area: SleepAssetArea, name: String) async {}
    public func removeAll(_ area: SleepAssetArea) async {}
    public func url(_ area: SleepAssetArea, name: String) async -> URL? { nil }
}
'''

RED_R3_AVAUDIO_PLATFORM = r'''import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

// G26 R3 红样本：JZPlatform/Sleep 里 AVAudioEngine（计数 1；混音只许 JZAudio）。
final class SleepSchedulerLive: SleepScheduling {
    private let engine = AVAudioEngine()
    func schedule(after: Duration, _ handler: @escaping @Sendable () async -> Void) -> SleepScheduledTask {
        fatalError()
    }
    func startTicker(interval: Duration, _ handler: @escaping @Sendable () async -> Void) -> SleepScheduledTask {
        fatalError()
    }
}
'''

RED_R3_AVAUDIO_NETWORK = r'''import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

// G26 R3 红样本：Network/Sleep 里 AVAudioFile（计数 1；混音只许 JZAudio）。
public struct SleepSourceAdapter: SleepSourceAdapting {
    public init() {}
    public func url(for sound: SleepSound) throws(AppFailure) -> URL {
        let file = try? AVAudioFile(forReading: URL(fileURLWithPath: "/tmp/x"))
        _ = file
        throw AppFailure.unknown("sleep-url")
    }
}
'''

RED_R3_APP_AUDIO = r'''#if DEBUG
import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

// G26 R3 红样本：App/DemoSleep 构造 AVAudioEngine（计数 1；混音只许 JZAudio）。
enum DemoSleepAudioProbe {
    static func make() -> AVAudioEngine { AVAudioEngine() }
}
#endif
'''

RED_R3_DOMAIN_AUDIO_ENGINE = r'''import Foundation
import JZCore
import JZDomain
import AVFoundation

// G26 R3 红样本：Domain/Sleep 里 AVAudioEngine + AVAudioFile（禁表 AVAudio 计数 2；import AVFoundation 再 1，共 3）。
enum SleepEngineAudioProbe {
    static func probe(_ url: URL) throws {
        let engine = AVAudioEngine()
        let file = try AVAudioFile(forReading: url)
        _ = (engine, file)
    }
}
'''

RED_R4_PLACEHOLDER_ALL = r'''import SwiftUI
import JZCore
import JZUI

// G26 R4 红样本：Features 占位三词（更多入口陆续搬进来按最长重叠只报 1 条；共 3）。
struct SleepPlaceholderProbe: View {
    var body: some View {
        VStack {
            Text("更多入口陆续搬进来")
            Text("敬请期待")
            Text("即将上线")
        }
    }
}
'''

RED_R4_PLACEHOLDER_OTHER_FEATURE = r'''import SwiftUI
import JZCore
import JZUI

// G26 R4 红样本：非 Sleep Feature 也不得写占位词（计数 1）。
struct HomePlaceholderProbe: View {
    var body: some View {
        Text("更多入口")
    }
}
'''

RED_R4_SECOND_ENTRY = r'''import SwiftUI
import JZCore
import JZUI

// G26 R4 红样本：第二入口标识 sidebar.settings.entry（计数 1）。
struct SleepExtraEntryProbe: View {
    var body: some View {
        Text("设置")
            .accessibilityIdentifier("sidebar.settings.entry")
    }
}
'''

RED_R4_SIDEBAR_MISSING_TOKENS = r'''import SwiftUI
import JZCore
import JZUI

// G26 R4 红样本：SidebarOverlay 只有 panel，缺 scrim/sleep.entry（计数 2，报第 1 行）。
struct SidebarOverlay: View {
    var body: some View {
        Text(SleepCopy.sidebarEntryTitle)
            .accessibilityIdentifier("sidebar.panel")
    }
}
'''

RED_R4_SIDEBAR_WRONG_ENTRY = r'''import SwiftUI
import JZCore
import JZUI

// G26 R4 红样本：SidebarOverlay 用 sidebar.other.entry 代替 sleep entry（错入口 1 + 缺 sleep entry 1 = 2）。
struct SidebarOverlay: View {
    var body: some View {
        VStack {
            Text(SleepCopy.sidebarEntryTitle)
                .accessibilityIdentifier("sidebar.other.entry")
            Text("x").accessibilityIdentifier("sidebar.panel")
            Text("y").accessibilityIdentifier("sidebar.scrim")
        }
    }
}
'''

RED_R4_SIDEBAR_PLACEHOLDER = r'''import SwiftUI
import JZCore
import JZUI

// G26 R4 红样本：SidebarOverlay 里写占位文案（计数 1）。
struct SidebarOverlay: View {
    var body: some View {
        VStack {
            Text("敬请期待")
                .accessibilityIdentifier("sidebar.panel")
            Text("y").accessibilityIdentifier("sidebar.scrim")
            Text(SleepCopy.sidebarEntryTitle).accessibilityIdentifier("sidebar.sleep.entry")
        }
    }
}
'''

RED_R4_PLACEHOLDER_MULTILINE = r'''import SwiftUI
import JZCore
import JZUI

// G26 R4 红样本：多行字符串占位按实际行报（占位在第 10 行，计数 1）。
struct SleepMultilinePlaceholderProbe: View {
    var body: some View {
        Text("""
        第一行
        敬请期待
        """)
    }
}
'''

RED_R4_SECOND_ENTRY_IN_OVERLAY = r'''import SwiftUI
import JZCore
import JZUI

// G26 R4 红样本：SidebarOverlay 里多出第二个入口（sidebar.settings.entry，计数 1）。
struct SidebarOverlay: View {
    var body: some View {
        VStack {
            Text("a").accessibilityIdentifier("sidebar.panel")
            Text("b").accessibilityIdentifier("sidebar.scrim")
            Text(SleepCopy.sidebarEntryTitle).accessibilityIdentifier("sidebar.sleep.entry")
            Text("设置").accessibilityIdentifier("sidebar.settings.entry")
        }
    }
}
'''

RED_R5_OLD_KEY_DOMAIN = r'''import Foundation
import JZCore
import JZDomain

// G26 R5 红样本：Domain/Sleep 旧 key sleep.customPresets.v1（计数 1）。
enum SleepPresetStoreProbe {
    static let legacyKey = "sleep.customPresets.v1"
}
'''

RED_R5_OLD_KEY_PLATFORM = r'''import Foundation
import JZCore
import JZDomain

// G26 R5 红样本：JZPlatform/Legacy 里出现旧 key（计数 1；产品源码完全禁止）。
enum LegacyMigrationProbe {
    static let legacyKey = "sleep.customPresets.v1"
}
'''

RED_R5_PATH_IN_STORE = r'''import Foundation
import JZCore
import JZDomain

// G26 R5 红样本：Store 复制预设路径字面量（计数 1；只许 SleepPolicies.swift）。
public actor SleepPresetStore: SleepPresetStoring {
    private let path = "Data/SleepPresets.json"
    public func load() async -> [SleepPreset] { [] }
    public func save(_ presets: [SleepPreset]) async throws(AppFailure) {}
}
'''

RED_R5_PATH_IN_APP = r'''import Foundation
import JZCore
import JZDomain

// G26 R5 红样本：App 复制预设路径字面量（计数 1；应引用 SleepPolicies.presetsPath）。
enum AppSleepPresetPathProbe {
    static let presetsPath = "Data/SleepPresets.json"
}
'''

RED_R5_PATH_IN_LEGACY_LAYOUT = r'''import Foundation

// G26 R5 红样本：JZCore/LegacyLayout.swift 复制路径字面量（计数 1；只许 SleepPolicies.swift）。
public enum LegacyLayoutProbe {
    public static let sleepPresets = "Data/SleepPresets.json"
}
'''

RED_R5_STORE_CTOR_DOMAIN = r'''import Foundation
import JZCore
import JZDomain

// G26 R5 红样本：Domain/Sleep Engine 自己构造 SleepPresetStore（计数 1；只许 App/Store 自身）。
enum SleepEnginePresetProbe {
    static func make() -> SleepPresetStore {
        SleepPresetStore(files: FakeFiles(), diagnostics: nil)
    }
}
'''

RED_R5_STORE_CTOR_FEATURES = r'''import Foundation
import JZCore
import JZDomain

// G26 R5 红样本：Features 构造 SleepPresetStore（计数 1）。
enum SleepFeaturePresetProbe {
    static func make() -> SleepPresetStore {
        SleepPresetStore(files: FakeFiles(), diagnostics: nil)
    }
}
'''

RED_R5_USERDEFAULTS_DOMAIN = r'''import Foundation
import JZCore
import JZDomain

// G26 R5 红样本：Domain/Sleep 用 UserDefaults（R5 1 + R3 1 = 2；旧版组合存储的病根）。
public actor SleepPresetStore: SleepPresetStoring {
    public func load() async -> [SleepPreset] {
        UserDefaults.standard.data(forKey: "probe").flatMap { _ in nil } ?? []
    }
    public func save(_ presets: [SleepPreset]) async throws(AppFailure) {}
}
'''

RED_R6_DOMAIN_DOWNLOAD_TOKENS = r'''import Foundation
import JZCore
import JZDomain

// G26 R6 红样本：Domain/Sleep 直连音乐下载/缓存类（4 个构造 token，计数 4）。
enum SleepAssetProbe {
    static func make() {
        let a = DownloadEngine(settings: nil)
        let b = MediaCacheLive(settings: nil, diagnostics: nil)
        let c = DownloadFileWriter(settings: nil, diagnostics: nil)
        let d = DownloadRecordStore(files: nil, diagnostics: nil)
        _ = (a, b, c, d)
    }
}
'''

RED_R6_DOMAIN_FILE_SESSION = r'''import Foundation
import JZCore
import JZDomain

// G26 R6 红样本：Domain/Sleep 出现 FileManager + URLSession（R6 2 + R3 2 = 4）。
enum SleepAssetFileProbe {
    static func probe() {
        let fm = FileManager.default
        let session = URLSession.shared
        _ = (fm, session)
    }
}
'''

RED_R6_FEATURES_DOWNLOAD = r'''import Foundation
import JZCore
import JZDomain

// G26 R6 红样本：Features/Sleep 直连下载/缓存 + FileManager（R6 5 + R3 1 = 6）。
enum SleepFeatureAssetProbe {
    static func probe() {
        let a = DownloadEngine(settings: nil)
        let b = MediaCacheLive(settings: nil, diagnostics: nil)
        let c = DownloadFileWriter(settings: nil, diagnostics: nil)
        let d = DownloadRecordStore(files: nil, diagnostics: nil)
        let fm = FileManager.default
        _ = (a, b, c, d, fm)
    }
}
'''

RED_R6_ASSET_STORE_CTOR_DOMAIN = r'''import Foundation
import JZCore
import JZDomain

// G26 R6 红样本：Domain/Sleep Engine 自己构造 SleepAssetStore（计数 1；只许 App/Store 自身）。
enum SleepEngineAssetProbe {
    static func make() -> SleepAssetStore {
        SleepAssetStore(files: FakeFilePort(), transport: FakeTransport(),
                        network: FakeNetwork(), source: FakeSource(), diagnostics: nil)
    }
}
'''

RED_R6_ASSET_STORE_CTOR_FEATURES = r'''import Foundation
import JZCore
import JZDomain

// G26 R6 红样本：Features 构造 SleepAssetStore（计数 1）。
enum SleepFeatureAssetStoreProbe {
    static func make() -> SleepAssetStore {
        SleepAssetStore(files: FakeFilePort(), transport: FakeTransport(),
                        network: FakeNetwork(), source: FakeSource(), diagnostics: nil)
    }
}
'''

RED_R6_ASSET_FILE_CTOR_DOMAIN = r'''import Foundation
import JZCore
import JZDomain

// G26 R6 红样本：Domain/Sleep 自己构造 SleepAssetFileLive（计数 1；只许 App/JZAudio）。
enum SleepAssetFileCtorProbe {
    static func make() -> SleepAssetFileLive { SleepAssetFileLive(diagnostics: nil) }
}
'''

RED_R6_ASSET_FILE_CTOR_PLATFORM = r'''import Foundation
import JZCore
import JZDomain

// G26 R6 红样本：JZPlatform/Sleep 构造 SleepAssetFileLive（计数 1；只许 App/JZAudio）。
enum SleepPlatformFileProbe {
    static func make() -> SleepAssetFileLive { SleepAssetFileLive(diagnostics: nil) }
}
'''

RED_R6_MUSIC_PATHS_DOMAIN = r'''import Foundation
import JZCore
import JZDomain

// G26 R6 红样本：Domain/Sleep 字符串写音乐下载落点（计数 2）。
enum SleepAssetPathProbe {
    static let musicDir = "Documents/Download/Music"
    static let downloadsRecord = "Data/Downloads.json"
}
'''

RED_R6_MUSIC_PATHS_AUDIO = r'''import Foundation
import JZCore
import JZDomain

// G26 R6 红样本：JZAudio/Sleep/SleepAssetFileLive 写音乐下载落点（计数 2）。
public final class SleepAssetFileLive: SleepAssetFilePort, @unchecked Sendable {
    private let musicDir = "Documents/Download/Music"
    private let downloadsRecord = "Data/Downloads.json"
    public func ensureDirectories() async throws(AppFailure) {}
    public func list(_ area: SleepAssetArea) async -> [SleepAssetFile] { [] }
    public func exists(_ area: SleepAssetArea, name: String) async -> Bool { false }
    public func writeAtomically(_ data: Data, to area: SleepAssetArea, name: String) async throws(AppFailure) {}
    public func touch(_ area: SleepAssetArea, name: String) async {}
    public func remove(_ area: SleepAssetArea, name: String) async {}
    public func removeAll(_ area: SleepAssetArea) async {}
    public func url(_ area: SleepAssetArea, name: String) async -> URL? { nil }
}
'''

RED_R6_MUSIC_PATHS_FEATURES = r'''import Foundation
import JZCore
import JZDomain

// G26 R6 红样本：Features/Sleep 字符串写音乐下载落点（计数 2）。
enum SleepFeaturePathProbe {
    static let musicDir = "Documents/Download/Music"
    static let downloadsRecord = "Data/Downloads.json"
}
'''

RED_R8_DOMAIN_ALL = r'''import Foundation
import JZCore
import JZDomain

// G26 R8 红样本：Domain/Sleep 写 15 个关键文案字面量（计数 15；删除全部已下载按最长重叠只报 1 条）。
enum SleepCopyProbe {
    static let a = "正在播放（3）"
    static let b = "已暂停"
    static let c = "已停止 · 3 层保留"
    static let d = "搭配组合"
    static let e = "存下当前混音"
    static let f = "定时关闭"
    static let g = "下载与存储"
    static let h = "已下载"
    static let i = "还没下载"
    static let j = "助眠模式"
    static let k = "我的组合"
    static let l = "到点后先淡出"
    static let m = "清理播放缓存"
    static let n = "删除全部已下载"
    static let o = "点左边图标"
}
'''

RED_R8_FEATURES_KEYWORDS = r'''import SwiftUI
import JZCore
import JZUI

// G26 R8 红样本：Features/Sleep 写 3 个文案字面量（计数 3）。
struct SleepCopyProbe: View {
    var body: some View {
        VStack {
            Text("正在播放（2）")
            Text("定时关闭")
            Text("删除全部已下载")
        }
    }
}
'''

RED_R8_SIDEBAR_KEYWORD = r'''import SwiftUI
import JZCore
import JZUI

// G26 R8 红样本：SidebarOverlay 写「助眠模式」字面量（计数 1；应引用 SleepCopy.sidebarEntryTitle）。
struct SidebarOverlay: View {
    var body: some View {
        VStack {
            Text("助眠模式").accessibilityIdentifier("sidebar.sleep.entry")
            Text("a").accessibilityIdentifier("sidebar.panel")
            Text("b").accessibilityIdentifier("sidebar.scrim")
        }
    }
}
'''

RED_R8_ARBITER_KEYWORDS = r'''import Foundation
import JZCore
import JZDomain

// G26 R8 红样本：Domain/Audio/arbiter 写「助眠模式」+「正在播放」（计数 2；应引用 SleepCopy）。
actor AudioSessionArbiter {
    static let title = "助眠模式"
    static let state = "正在播放"
}
'''

RED_R8_MULTILINE = r'''import Foundation
import JZCore
import JZDomain

// G26 R8 红样本：多行字符串里的关键词按实际行报（「正在播放」在第 9 行，计数 1）。
enum SleepMultilineCopyProbe {
    static let text = """
    第一行
    正在播放
    """
}
'''

RED_R8_DOMAIN_TIMED = r'''import Foundation
import JZCore
import JZDomain

// G26 R8 红样本：Domain/Sleep 写「定时关闭」字面量（计数 1）。
enum SleepTimerCopyProbe {
    static let title = "定时关闭"
}
'''

RED_R8_SIDEBAR_OVERLAY_STORAGE = r'''import SwiftUI
import JZCore
import JZUI

// G26 R8 红样本：SidebarOverlay 写「下载与存储」字面量（计数 1）。
struct SidebarOverlay: View {
    var body: some View {
        VStack {
            Text("下载与存储").accessibilityIdentifier("sidebar.sleep.entry")
            Text("a").accessibilityIdentifier("sidebar.panel")
            Text("b").accessibilityIdentifier("sidebar.scrim")
        }
    }
}
'''

RED_R8_OVERLAP_DEDUPE = r'''import Foundation
import JZCore
import JZDomain

// G26 R8 红样本：「删除全部已下载」含「已下载」，按最长重叠只报 1 条（计数 1）。
enum SleepRemoveAllCopyProbe {
    static let title = "删除全部已下载"
}
'''

RED_R9_DOMAIN_DEMO = r'''import Foundation
import JZCore
import JZDomain

// G26 R9 红样本：Domain/Sleep 混入 DemoSleep + JZ_SLEEP_ 字符串（计数 2）。
enum DemoSleepProbe {
    static let flag = "JZ_SLEEP_OFFLINE"
}
'''

RED_R9_AUDIO_IFDEBUG = r'''import Foundation
import JZCore
import JZDomain

// G26 R9 红样本：#if DEBUG 包着的 DemoSleep 仍红（计数 1）。
#if DEBUG
enum DemoSleepStub {
    static let name = "stub"
}
#endif
'''

RED_R9_NETWORK_STRING = r'''import Foundation
import JZCore
import JZDomain

// G26 R9 红样本：Network 适配器字符串写 JZ_SLEEP_（计数 1）。
public struct SleepSourceAdapter: SleepSourceAdapting {
    static let envName = "JZ_SLEEP_SOURCE_FAIL"
    public init() {}
    public func url(for sound: SleepSound) throws(AppFailure) -> URL {
        throw AppFailure.unknown("sleep-url")
    }
}
'''

RED_R9_AUDIO_DEMO_PORTS = r'''import Foundation
import JZCore
import JZDomain

// G26 R9 红样本：JZAudio/DemoPorts 混入 DemoSleep（计数 1；Demo 只在 App/UITests/Tests）。
enum DemoSleepProbe {
    static let name = "demo"
}
'''

RED_R9_FEATURES_DEMO = r'''import SwiftUI
import JZCore
import JZUI

// G26 R9 红样本：Features/Sleep 字符串写 JZ_SLEEP_（计数 1）。
struct SleepDemoProbe: View {
    var body: some View {
        Text("JZ_SLEEP_OFFLINE")
    }
}
'''

# ---- R10：发现页唯一入口（12-21 口径） ----

RED_R10_DISCOVER_MOON = r'''import SwiftUI

// G26 R10 红样本：发现页月亮入口（onOpenSleep ×2 + moon.zzz + discover.sleep.button = 4）。
struct DiscoverMoonProbe: View {
    let onOpenSleep: () -> Void
    var body: some View {
        Button(action: onOpenSleep) {
            Image(systemName: "moon.zzz.fill")
                .accessibilityIdentifier("discover.sleep.button")
        }
    }
}
'''

RED_R10_SLEEP_ENTRY_LABEL = r'''import Foundation

// G26 R10 红样本：SleepCopy 复活已退役的 sleepEntryLabel（计数 1）。
public enum SleepCopyProbe {
    public static let sleepEntryLabel = "助眠"
}
'''

RED_R10_SECOND_APPEND = r'''import Foundation

// G26 R10 红样本：发现页探针直接写路由 + public openSleep（计数 2）。
struct SleepEntryProbe {
    public func openSleep() {
        discoverPath.append(.sleep)
    }
}
'''

RED_R10_ROOTVM_DOUBLE_APPEND = r'''import Observation
import JZCore

// G26 R10 红样本：RootViewModel 里两次压入 .sleep（全局计数 != 1；计数 1，报第 1 行）。
@MainActor
@Observable
public final class RootViewModel {
    public var selectedTab: AppTab = .discover
    public var showsSidebar: Bool = false
    public var discoverPath: [DiscoverRoute] = []

    private func openSleep() { discoverPath.append(.sleep) }

    public func openSleepFromSidebar() {
        showsSidebar = false
        selectedTab = .discover
        discoverPath.append(.sleep)
    }
}
'''

# ---- 逃逸无效形态 ----

RED_ESC_R1 = r'''import Foundation
import JZCore
import JZDomain

// G26 R1 逃逸无效形态：裸标记/上一行/块注释/其它闸。
enum BadCatalogEscapes {
    static let a = SleepCatalog.all // gate-g26-ok
    // gate-g26-ok 上一行
    static let b = SleepCatalog.all
    static let c = SleepCatalog.all /* // gate-g26-ok 块注释 */
    static let d = SleepCatalog.all // gate-g25-ok 其它闸
}
'''

RED_ESC_R2 = r'''import Foundation
import JZCore
import JZDomain

// G26 R2 逃逸无效形态：字符串内标记/裸标记/上一行/块注释/其它闸。
enum BadSourceEscapes {
    static let a = "moodist.mvze.net // gate-g26-ok"
    static let b = "moodist.mvze.net // gate-g26-ok 理由"
    // gate-g26-ok 上一行
    static let c = "moodist.mvze.net"
    static let d = "moodist.mvze.net" /* // gate-g26-ok 块注释 */
    static let e = "moodist.mvze.net" // gate-g25-ok 其它闸
}
'''

RED_ESC_R3 = r'''import Foundation
import JZCore
import JZDomain

// G26 R3 逃逸无效形态：裸标记/上一行/块注释/其它闸。
enum BadTimerEscapes {
    static func a() {
        Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { _ in } // gate-g26-ok
    }
    static func b() {
        // gate-g26-ok 上一行
        Timer.scheduledTimer(withTimeInterval: 2, repeats: false) { _ in }
    }
    static func c() {
        Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { _ in } /* // gate-g26-ok 块注释 */
    }
    static func d() {
        Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { _ in } // gate-g25-ok 其它闸
    }
}
'''

RED_ESC_R4 = r'''import SwiftUI
import JZCore
import JZUI

// G26 R4 逃逸无效形态：字符串内标记/裸标记/上一行/块注释/其它闸。
struct BadPlaceholderEscapes: View {
    var body: some View {
        VStack {
            Text("敬请期待 // gate-g26-ok")
            Text("敬请期待 // gate-g26-ok 理由")
            // gate-g26-ok 上一行
            Text("敬请期待")
            Text("敬请期待") /* // gate-g26-ok 块注释 */
            Text("敬请期待") // gate-g25-ok 其它闸
        }
    }
}
'''

RED_ESC_R5 = r'''import Foundation
import JZCore
import JZDomain

// G26 R5 逃逸无效形态：字符串内标记/裸标记/上一行/块注释/其它闸。
enum BadOldKeyEscapes {
    static let a = "sleep.customPresets.v1 // gate-g26-ok"
    static let b = "sleep.customPresets.v1 // gate-g26-ok 理由"
    // gate-g26-ok 上一行
    static let c = "sleep.customPresets.v1"
    static let d = "sleep.customPresets.v1" /* // gate-g26-ok 块注释 */
    static let e = "sleep.customPresets.v1" // gate-g25-ok 其它闸
}
'''

RED_ESC_R6 = r'''import Foundation
import JZCore
import JZDomain

// G26 R6 逃逸无效形态：裸标记/上一行/块注释/其它闸。
enum BadDownloadEscapes {
    static func a() {
        _ = DownloadEngine(settings: nil) // gate-g26-ok
    }
    static func b() {
        // gate-g26-ok 上一行
        _ = DownloadEngine(settings: debugSettings)
    }
    static func c() {
        _ = DownloadEngine(settings: nil) /* // gate-g26-ok 块注释 */
    }
    static func d() {
        _ = DownloadEngine(settings: nil) // gate-g25-ok 其它闸
    }
}
'''

RED_ESC_R8 = r'''import Foundation
import JZCore
import JZDomain

// G26 R8 逃逸无效形态：裸标记/字符串内标记/上一行/块注释/其它闸。
enum BadCopyEscapes {
    static let a = "正在播放" // gate-g26-ok
    static let b = "正在播放 // gate-g26-ok 理由"
    // gate-g26-ok 上一行
    static let c = "正在播放"
    static let d = "正在播放" /* // gate-g26-ok 块注释 */
    static let e = "正在播放" // gate-g25-ok 其它闸
}
'''

RED_ESC_R9 = r'''import Foundation
import JZCore
import JZDomain

// G26 R9 逃逸无效形态：裸标记/上一行/块注释/其它闸/字符串内标记。
enum BadDemoEscapes {
    enum DemoSleepA {} // gate-g26-ok
    // gate-g26-ok 上一行
    enum DemoSleepB {}
    enum DemoSleepC {} /* // gate-g26-ok 块注释 */
    enum DemoSleepD {} // gate-g25-ok 其它闸
    static let s = "DemoSleep // gate-g26-ok 理由"
}
'''

# ---- 同行逃逸绿样本 ----

GREEN_ESC_R1 = r'''import Foundation
import JZCore
import JZDomain

// G26 同行逃逸绿样本：R1（SleepCatalog / SleepSound( / SleepPreset( 同行带理由）。
enum GoodCatalogProbe {
    static let a = SleepCatalog.all // gate-g26-ok 验收探针，M7 收口删除
    static let s = SleepSound(id: "x", name: "x", english: "x", category: .rain, // gate-g26-ok 验收探针，M7 收口删除
                              symbol: "x", path: "/relative/x.mp3", fileExtension: "mp3")
    static let p = SleepPreset(id: "p", name: "自定义", caption: "1 层", mix: [], isCustom: true) // gate-g26-ok 验收探针，M7 收口删除
}
'''

GREEN_ESC_R2 = r'''import Foundation
import JZCore
import JZDomain

// G26 同行逃逸绿样本：R2（host / /sounds/ / URL(string:) / SleepSourceAdapter( 同行带理由）。
enum GoodSourceProbe {
    static let host = "moodist.mvze.net" // gate-g26-ok 验收探针，M7 收口删除
    static let path = "/sounds/rain/x.mp3" // gate-g26-ok 验收探针，M7 收口删除
    static let url = URL(string: "https://example.com")! // gate-g26-ok 验收探针，M7 收口删除
    static let adapter = SleepSourceAdapter() // gate-g26-ok 验收探针，M7 收口删除
}
'''

GREEN_ESC_R3 = r'''import Foundation
import JZCore
import JZDomain
import AVFoundation // gate-g26-ok 验收探针，M7 收口删除

// G26 同行逃逸绿样本：R3（禁表 token + FileManager/UserDefaults 重叠规则同行带理由）。
enum GoodForbiddenProbe {
    static func probe() async {
        Task { try await Task.sleep(for: .seconds(1)) } // gate-g26-ok 验收探针，M7 收口删除
        Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { _ in } // gate-g26-ok 验收探针，M7 收口删除
        let fm = FileManager.default // gate-g26-ok 验收探针，M7 收口删除
        let defaults = UserDefaults.standard // gate-g26-ok 验收探针，M7 收口删除
        let engine = AVAudioEngine() // gate-g26-ok 验收探针，M7 收口删除
        @AppStorage("probe") var flag = false // gate-g26-ok 验收探针，M7 收口删除
        _ = (fm, defaults, engine, flag)
    }
}
'''

GREEN_ESC_R4_PLACEHOLDER = r'''import SwiftUI
import JZCore
import JZUI

// G26 同行逃逸绿样本：R4（占位词 + 第二入口同行带理由）。
struct GoodPlaceholderEscaped: View {
    var body: some View {
        VStack {
            Text("敬请期待") // gate-g26-ok 验收探针，M7 收口删除
            Text("设置")
                .accessibilityIdentifier("sidebar.settings.entry") // gate-g26-ok 验收探针，M7 收口删除
        }
    }
}
'''

GREEN_ESC_R4_SIDEBAR = r'''import SwiftUI // gate-g26-ok 验收探针，M7 收口删除
import JZCore
import JZUI

// G26 同行逃逸绿样本：R4 文件级缺 token 报在第 1 行，逃逸也写第 1 行（这里只放 panel/scrim，sleep.entry 被逃逸）。
struct SidebarOverlay: View {
    var body: some View {
        VStack {
            Text("a").accessibilityIdentifier("sidebar.panel")
            Text("b").accessibilityIdentifier("sidebar.scrim")
        }
    }
}
'''

GREEN_ESC_R5 = r'''import Foundation
import JZCore
import JZDomain

// G26 同行逃逸绿样本：R5（旧 key / 路径字面量 / Store 构造 / UserDefaults+R3 重叠同行带理由）。
enum GoodPresetEscapes {
    static let legacy = "sleep.customPresets.v1" // gate-g26-ok 验收探针，M7 收口删除
    static let path = "Data/SleepPresets.json" // gate-g26-ok 验收探针，M7 收口删除
    static let store = SleepPresetStore(files: FakeFiles(), diagnostics: nil) // gate-g26-ok 验收探针，M7 收口删除
    static let defaults = UserDefaults.standard // gate-g26-ok 验收探针，M7 收口删除
}
'''

GREEN_ESC_R6 = r'''import Foundation
import JZCore
import JZDomain

// G26 同行逃逸绿样本：R6（DownloadEngine / FileManager+R3 重叠 / 音乐落点字符串同行带理由）。
enum GoodAssetEscapes {
    static let musicDir = "Documents/Download/Music" // gate-g26-ok 验收探针，M7 收口删除
    static let downloadsRecord = "Data/Downloads.json" // gate-g26-ok 验收探针，M7 收口删除
    static let fm = FileManager.default // gate-g26-ok 验收探针，M7 收口删除
    static let engine = DownloadEngine(settings: nil) // gate-g26-ok 验收探针，M7 收口删除
}
'''

GREEN_ESC_R8 = r'''import Foundation
import JZCore
import JZDomain

// G26 同行逃逸绿样本：R8（单行字符串关键词同行带理由）。
// 注：多行字符串内容里的关键词无法用同行注释逃逸（注释在字符串内不算），属已知限制。
enum GoodCopyEscapes {
    static let a = "正在播放" // gate-g26-ok 验收探针，M7 收口删除
    static let b = "助眠模式" // gate-g26-ok 验收探针，M7 收口删除
}
'''

GREEN_ESC_R9 = r'''import Foundation
import JZCore
import JZDomain

// G26 同行逃逸绿样本：R9（DemoSleep / JZ_SLEEP_ 同行带理由）。
enum GoodDemoEscapes {
    enum DemoSleep {} // gate-g26-ok 验收探针，M7 收口删除
    static let flag = "JZ_SLEEP_OFFLINE" // gate-g26-ok 验收探针，M7 收口删除
}
'''

# ---------------------------------------------------------------------------
# 考试执行
# ---------------------------------------------------------------------------

def _force_utf8() -> None:
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding="utf-8", errors="replace")  # type: ignore[attr-defined]
        except Exception:
            pass


def _run(root: Path) -> tuple[int, str]:
    proc = subprocess.run(
        [sys.executable, str(GATE), "--root", str(root)],
        capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=120,
    )
    return proc.returncode, proc.stdout + proc.stderr


def _write(root: Path, rel: str, text: str) -> None:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def _line_of(text: str, needle: str) -> int:
    return text.count("\n", 0, text.index(needle)) + 1


def _at(rel: str, sample: str, needle: str) -> str:
    """期望的 `path:line: [G26]` 位置串。"""
    return f"{rel}:{_line_of(sample, needle)}: [G26]"


def _with_sidebar(files: dict[str, str]) -> dict[str, str]:
    """红样本树若含 Features/Sleep 且没自带 SidebarOverlay，就补一份合规侧栏（避免缺文件额外红）。"""
    if any(rel.startswith(f"{FEATURES_SLEEP}/") for rel in files):
        if not any(rel.rsplit("/", 1)[-1] == "SidebarOverlay.swift" for rel in files):
            merged = dict(files)
            merged[f"{FEATURES_SHELL}/SidebarOverlay.swift"] = GREEN_SIDEBAR
            return merged
    return files


STATS = {"red": 0, "green": 0}


def _check_red_tree(failures: list[str], name: str, files: dict[str, str],
                    needles: list[str], expect_count: int | None = None,
                    must_contain: list[str] | None = None,
                    auto_sidebar: bool = True) -> None:
    STATS["red"] += 1
    if auto_sidebar:
        files = _with_sidebar(files)
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        for rel, sample in files.items():
            _write(root, rel, sample)
        code, out = _run(root)
        if code != 1:
            failures.append(f"{name} 没红：exit={code}\n{out[:900]}")
            return
        for needle in needles:
            if needle not in out:
                failures.append(f"{name} 抓错位置/消息，缺 {needle}\n{out[:900]}")
        for token in must_contain or []:
            if token not in out:
                failures.append(f"{name} 输出缺少 {token}\n{out[:900]}")
        if expect_count is not None:
            actual = out.count(": [G26]")
            if actual != expect_count:
                failures.append(f"{name} 违规条数不对：期望 {expect_count}，实际 {actual}\n{out[:900]}")


def _check_red(failures: list[str], name: str, rel: str, sample: str, *needles: str,
               expect_count: int | None = None,
               must_contain: list[str] | None = None) -> None:
    _check_red_tree(failures, name, {rel: sample}, list(needles), expect_count, must_contain)


def _check_green_tree(failures: list[str], name: str, files: dict[str, str]) -> None:
    STATS["green"] += 1
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        for rel, sample in files.items():
            _write(root, rel, sample)
        code, out = _run(root)
        if code != 0:
            failures.append(f"{name} 误报：exit={code}\n{out[:900]}")


def _check_green(failures: list[str], name: str, rel: str, sample: str) -> None:
    files = {rel: sample}
    if rel.startswith(f"{FEATURES_SLEEP}/"):
        files[f"{FEATURES_SHELL}/SidebarOverlay.swift"] = GREEN_SIDEBAR
    _check_green_tree(failures, name, files)


def main() -> int:
    _force_utf8()
    failures: list[str] = []

    # ================= R1：目录唯一 =================
    rel = f"{FEATURES_SLEEP}/SleepCatalogProbe.swift"
    _check_red(
        failures, "R1FeaturesCatalogProbe", rel, RED_R1_FEATURES_CATALOG,
        _at(rel, RED_R1_FEATURES_CATALOG, "let sound = SleepSound("),
        _at(rel, RED_R1_FEATURES_CATALOG, "let preset = SleepPreset("),
        _at(rel, RED_R1_FEATURES_CATALOG, "let catalog = SleepCatalog.all"),
        "G26 R1", expect_count=3,
        must_contain=["SleepSound(", "SleepPreset(", "SleepCatalog"],
    )
    rel = f"{DOMAIN_SLEEP}/AlternativeSounds.swift"
    _check_red(
        failures, "R1SoundOutsideCatalog", rel, RED_R1_SOUND_OUTSIDE_CATALOG,
        _at(rel, RED_R1_SOUND_OUTSIDE_CATALOG, "let extra = SleepSound("),
        "G26 R1", expect_count=1,
    )
    rel = f"{NETWORK_SLEEP}/SleepExtraPreset.swift"
    _check_red(
        failures, "R1NetworkPresetCtor", rel, RED_R1_NETWORK_PRESET,
        _at(rel, RED_R1_NETWORK_PRESET, "let preset = SleepPreset("),
        "G26 R1", expect_count=1,
    )
    rel = f"{APP}/AppSleepProbe.swift"
    _check_red(
        failures, "R1AppSoundCtor", rel, RED_R1_APP_SOUND,
        _at(rel, RED_R1_APP_SOUND, "let sound = SleepSound("),
        "G26 R1", expect_count=1,
    )
    rel = f"{NETWORK_SLEEP}/SleepExtraCatalogProbe.swift"
    _check_red(
        failures, "R1NetworkCatalogRef", rel, RED_R1_NETWORK_CATALOG,
        _at(rel, RED_R1_NETWORK_CATALOG, "let all = SleepCatalog.all"),
        "G26 R1", expect_count=1,
    )
    rel = f"{DOMAIN_PLAYBACK}/PlaybackSleepCatalogProbe.swift"
    _check_red(
        failures, "R1DomainOtherCatalogRef", rel, RED_R1_DOMAIN_OTHER_CATALOG,
        _at(rel, RED_R1_DOMAIN_OTHER_CATALOG, "let all = SleepCatalog.all"),
        "G26 R1", expect_count=1,
    )
    rel = f"{CORE}/SleepRulesProbe.swift"
    _check_red(
        failures, "R1CoreCatalogRef", rel, RED_R1_CORE_CATALOG,
        _at(rel, RED_R1_CORE_CATALOG, "let all = SleepCatalog.all"),
        "G26 R1", expect_count=1,
    )
    rel = f"{FEATURES_SLEEP}/SleepInitAliasProbe.swift"
    _check_red(
        failures, "R1ExplicitInitAlias", rel, RED_R1_EXPLICIT_INIT,
        _at(rel, RED_R1_EXPLICIT_INIT, "SleepSound.init("),
        _at(rel, RED_R1_EXPLICIT_INIT, "SleepPreset.init("),
        _at(rel, RED_R1_EXPLICIT_INIT, "let catalog = SleepCatalog.all"),
        "G26 R1", expect_count=3,
    )
    rel = f"{AUDIO_SLEEP}/SleepMixerPresetProbe.swift"
    _check_red(
        failures, "R1AudioPresetCtor", rel, RED_R1_AUDIO_PRESET,
        _at(rel, RED_R1_AUDIO_PRESET, "let preset = SleepPreset("),
        "G26 R1", expect_count=1,
    )

    # ================= R2：源地址唯一 =================
    rel = f"{FEATURES_SLEEP}/SleepSourceProbe.swift"
    _check_red(
        failures, "R2FeaturesSourceProbe", rel, RED_R2_FEATURES_SOURCE,
        _at(rel, RED_R2_FEATURES_SOURCE, 'static let host = "moodist.mvze.net"'),
        _at(rel, RED_R2_FEATURES_SOURCE, 'static let path = "/sounds/rain/x.mp3"'),
        _at(rel, RED_R2_FEATURES_SOURCE, "static let url = URL(string:"),
        _at(rel, RED_R2_FEATURES_SOURCE, "static let adapter = SleepSourceAdapter()"),
        "G26 R2", expect_count=4,
    )
    rel = f"{DOMAIN_SLEEP}/SleepEngineSourceProbe.swift"
    _check_red(
        failures, "R2DomainSourceProbe", rel, RED_R2_DOMAIN_SOURCE,
        _at(rel, RED_R2_DOMAIN_SOURCE, 'static let host = "moodist.mvze.net"'),
        _at(rel, RED_R2_DOMAIN_SOURCE, 'static let path = "/sounds/rain/x.mp3"'),
        _at(rel, RED_R2_DOMAIN_SOURCE, "static let url = URL(string:"),
        "G26 R2", expect_count=3,
    )
    rel = f"{NETWORK_SLEEP}/SleepOtherAdapterProbe.swift"
    _check_red(
        failures, "R2OtherAdapterFile", rel, RED_R2_OTHER_ADAPTER,
        _at(rel, RED_R2_OTHER_ADAPTER, 'static let host = "moodist.mvze.net"'),
        _at(rel, RED_R2_OTHER_ADAPTER, 'static let path = "/sounds/rain/x.mp3"'),
        _at(rel, RED_R2_OTHER_ADAPTER, "SleepSourceAdapter()"),
        "G26 R2", expect_count=3,
    )
    rel = f"{DOMAIN_SLEEP}/SleepCatalog.swift"
    _check_red(
        failures, "R2CatalogURLString", rel, RED_R2_CATALOG_URL,
        _at(rel, RED_R2_CATALOG_URL, "static let url = URL(string:"),
        "G26 R2", expect_count=1,
        must_contain=["URL(string:"],
    )
    rel = f"{CORE}/SleepRulesProbe.swift"
    _check_red(
        failures, "R2CoreSoundsPath", rel, RED_R2_CORE_SOUNDS_PATH,
        _at(rel, RED_R2_CORE_SOUNDS_PATH, '"/sounds/rain/x.mp3"'),
        "G26 R2", expect_count=1,
    )
    rel = f"{DOMAIN_SLEEP}/SleepCatalog+HostProbe.swift"
    _check_red(
        failures, "R2CatalogHost", rel, RED_R2_CATALOG_HOST,
        _at(rel, RED_R2_CATALOG_HOST, 'static let host = "moodist.mvze.net"'),
        "G26 R2", expect_count=1,
    )
    rel = f"{FEATURES_SLEEP}/SleepScreenURLProbe.swift"
    _check_red(
        failures, "R2FeaturesURLString", rel, RED_R2_FEATURES_URL,
        _at(rel, RED_R2_FEATURES_URL, "static let url = URL(string:"),
        "G26 R2", expect_count=1,
    )

    # ================= R3：混音 / 调度落点 =================
    rel = f"{DOMAIN_SLEEP}/SleepEngineForbiddenProbe.swift"
    _check_red(
        failures, "R3DomainForbiddenAll", rel, RED_R3_DOMAIN_FORBIDDEN,
        _at(rel, RED_R3_DOMAIN_FORBIDDEN, "Task.sleep(for:"),
        _at(rel, RED_R3_DOMAIN_FORBIDDEN, "Timer.scheduledTimer("),
        _at(rel, RED_R3_DOMAIN_FORBIDDEN, "asyncAfter(deadline:"),
        _at(rel, RED_R3_DOMAIN_FORBIDDEN, "ContinuousClock()"),
        _at(rel, RED_R3_DOMAIN_FORBIDDEN, "import AVFoundation"),
        _at(rel, RED_R3_DOMAIN_FORBIDDEN, "AVAudioSession.sharedInstance()"),
        _at(rel, RED_R3_DOMAIN_FORBIDDEN, "@AppStorage("),
        "G26 R3", expect_count=7,
    )
    rel = f"{FEATURES_SLEEP}/SleepAudioProbe.swift"
    _check_red(
        failures, "R3FeaturesAudioAndTimers", rel, RED_R3_FEATURES_AUDIO,
        _at(rel, RED_R3_FEATURES_AUDIO, "AVAudioEngine()"),
        _at(rel, RED_R3_FEATURES_AUDIO, "AVAudioPlayerNode()"),
        _at(rel, RED_R3_FEATURES_AUDIO, "AVAudioFile(forReading: url)"),
        _at(rel, RED_R3_FEATURES_AUDIO, "Task.sleep(for:"),
        _at(rel, RED_R3_FEATURES_AUDIO, "Timer.scheduledTimer("),
        _at(rel, RED_R3_FEATURES_AUDIO, "ContinuousClock()"),
        "G26 R3", expect_count=6,
    )
    rel = f"{FEATURES_SLEEP}/SleepStorageProbe.swift"
    _check_red(
        failures, "R3FeaturesStorageOverlap", rel, RED_R3_FEATURES_STORAGE,
        _at(rel, RED_R3_FEATURES_STORAGE, 'UserDefaults.standard.set'),
        _at(rel, RED_R3_FEATURES_STORAGE, "let fm = FileManager.default"),
        _at(rel, RED_R3_FEATURES_STORAGE, "let session = URLSession.shared"),
        "G26 R3", "G26 R6", expect_count=5,
    )
    rel = f"{NETWORK_SLEEP}/SleepSourceAdapter.swift"
    _check_red(
        failures, "R3SchedulingInNetwork", rel, RED_R3_SCHEDULING_NETWORK,
        _at(rel, RED_R3_SCHEDULING_NETWORK, "Task.sleep(for:"),
        "G26 R3", expect_count=1,
        must_contain=["调度写法"],
    )
    rel = f"{AUDIO_SLEEP}/SleepMixerLive.swift"
    _check_red(
        failures, "R3SchedulingInAudioSleep", rel, RED_R3_SCHEDULING_AUDIO_SLEEP,
        _at(rel, RED_R3_SCHEDULING_AUDIO_SLEEP, "_ = ContinuousClock()"),
        "G26 R3", expect_count=1,
        must_contain=["调度写法"],
    )
    rel = f"{CORE}/SleepRulesProbe.swift"
    _check_red(
        failures, "R3SchedulingInCore", rel, RED_R3_SCHEDULING_CORE,
        _at(rel, RED_R3_SCHEDULING_CORE, "Timer.scheduledTimer("),
        "G26 R3", expect_count=1,
        must_contain=["调度写法"],
    )
    rel = f"{AUDIO_SLEEP}/SleepAssetFileLive.swift"
    _check_red(
        failures, "R3TimerInAssetFile", rel, RED_R3_TIMER_IN_ASSET_FILE,
        _at(rel, RED_R3_TIMER_IN_ASSET_FILE, "asyncAfter(deadline:"),
        "G26 R3", expect_count=1,
        must_contain=["调度写法"],
    )
    rel = f"{PLATFORM_SLEEP}/SleepSchedulerLive.swift"
    _check_red(
        failures, "R3AudioEngineInPlatform", rel, RED_R3_AVAUDIO_PLATFORM,
        _at(rel, RED_R3_AVAUDIO_PLATFORM, "AVAudioEngine()"),
        "G26 R3", expect_count=1,
    )
    rel = f"{NETWORK_SLEEP}/SleepSourceAdapter.swift"
    _check_red(
        failures, "R3AudioFileInNetwork", rel, RED_R3_AVAUDIO_NETWORK,
        _at(rel, RED_R3_AVAUDIO_NETWORK, "AVAudioFile(forReading:"),
        "G26 R3", expect_count=1,
    )
    rel = f"{APP}/DemoSleep.swift"
    _check_red(
        failures, "R3AudioEngineInApp", rel, RED_R3_APP_AUDIO,
        _at(rel, RED_R3_APP_AUDIO, "AVAudioEngine()"),
        "G26 R3", expect_count=1,
    )
    rel = f"{DOMAIN_SLEEP}/SleepEngineAudioProbe.swift"
    _check_red(
        failures, "R3DomainAudioEngine", rel, RED_R3_DOMAIN_AUDIO_ENGINE,
        _at(rel, RED_R3_DOMAIN_AUDIO_ENGINE, "import AVFoundation"),
        _at(rel, RED_R3_DOMAIN_AUDIO_ENGINE, "let engine = AVAudioEngine()"),
        _at(rel, RED_R3_DOMAIN_AUDIO_ENGINE, "let file = try AVAudioFile(forReading: url)"),
        "G26 R3", expect_count=3,
    )

    # ================= R4：侧栏占位 / 入口 =================
    rel = f"{FEATURES_SLEEP}/SleepPlaceholderProbe.swift"
    _check_red(
        failures, "R4PlaceholderAll", rel, RED_R4_PLACEHOLDER_ALL,
        _at(rel, RED_R4_PLACEHOLDER_ALL, 'Text("更多入口陆续搬进来")'),
        _at(rel, RED_R4_PLACEHOLDER_ALL, 'Text("敬请期待")'),
        _at(rel, RED_R4_PLACEHOLDER_ALL, 'Text("即将上线")'),
        "G26 R4", expect_count=3,
    )
    rel = f"{FEATURES_DISCOVER_HOME}/HomePlaceholderProbe.swift"
    _check_red(
        failures, "R4PlaceholderOtherFeature", rel, RED_R4_PLACEHOLDER_OTHER_FEATURE,
        _at(rel, RED_R4_PLACEHOLDER_OTHER_FEATURE, 'Text("更多入口")'),
        "G26 R4", expect_count=1,
    )
    rel = f"{FEATURES_SLEEP}/SleepExtraEntryProbe.swift"
    _check_red(
        failures, "R4SecondEntry", rel, RED_R4_SECOND_ENTRY,
        _at(rel, RED_R4_SECOND_ENTRY, '"sidebar.settings.entry"'),
        "G26 R4", expect_count=1,
        must_contain=["sidebar.settings.entry"],
    )
    _check_red_tree(
        failures, "R4MissingSidebarFile", {
            f"{FEATURES_SLEEP}/SleepScreen.swift": GREEN_FEATURES_SCREEN,
        },
        [f"{FEATURES_SHELL}/SidebarOverlay.swift:1: [G26]"],
        expect_count=1, must_contain=["SidebarOverlay.swift"], auto_sidebar=False,
    )
    rel = f"{FEATURES_SHELL}/SidebarOverlay.swift"
    _check_red_tree(
        failures, "R4SidebarMissingTokens", {
            rel: RED_R4_SIDEBAR_MISSING_TOKENS,
            f"{FEATURES_SLEEP}/SleepScreen.swift": GREEN_FEATURES_SCREEN,
        },
        [f"{rel}:1: [G26]"],
        expect_count=2, must_contain=["sidebar.scrim", "sidebar.sleep.entry"], auto_sidebar=False,
    )
    _check_red_tree(
        failures, "R4SidebarWrongEntry", {
            rel: RED_R4_SIDEBAR_WRONG_ENTRY,
            f"{FEATURES_SLEEP}/SleepScreen.swift": GREEN_FEATURES_SCREEN,
        },
        [_at(rel, RED_R4_SIDEBAR_WRONG_ENTRY, 'accessibilityIdentifier("sidebar.other.entry")'),
         f"{rel}:1: [G26]"],
        expect_count=2, must_contain=["sidebar.other.entry", "sidebar.sleep.entry"], auto_sidebar=False,
    )
    rel = f"{FEATURES_SHELL}/SidebarOverlay.swift"
    _check_red_tree(
        failures, "R4SidebarPlaceholder", {
            rel: RED_R4_SIDEBAR_PLACEHOLDER,
            f"{FEATURES_SLEEP}/SleepScreen.swift": GREEN_FEATURES_SCREEN,
        },
        [_at(rel, RED_R4_SIDEBAR_PLACEHOLDER, 'Text("敬请期待")')],
        expect_count=1, must_contain=["敬请期待"], auto_sidebar=False,
    )
    rel = f"{FEATURES_SLEEP}/SleepMultilinePlaceholderProbe.swift"
    _check_red(
        failures, "R4PlaceholderMultiline", rel, RED_R4_PLACEHOLDER_MULTILINE,
        _at(rel, RED_R4_PLACEHOLDER_MULTILINE, "敬请期待"),
        "G26 R4", expect_count=1,
    )
    rel = f"{FEATURES_SHELL}/SidebarOverlay.swift"
    _check_red_tree(
        failures, "R4SecondEntryInOverlay", {
            rel: RED_R4_SECOND_ENTRY_IN_OVERLAY,
            f"{FEATURES_SLEEP}/SleepScreen.swift": GREEN_FEATURES_SCREEN,
        },
        [_at(rel, RED_R4_SECOND_ENTRY_IN_OVERLAY, '"sidebar.settings.entry"')],
        expect_count=1, must_contain=["sidebar.settings.entry"], auto_sidebar=False,
    )

    # ================= R5：组合 / 路径唯一 =================
    rel = f"{DOMAIN_SLEEP}/SleepPresetStoreProbe.swift"
    _check_red(
        failures, "R5OldKeyDomain", rel, RED_R5_OLD_KEY_DOMAIN,
        _at(rel, RED_R5_OLD_KEY_DOMAIN, "let legacyKey"),
        "G26 R5", expect_count=1,
        must_contain=["sleep.customPresets.v1"],
    )
    rel = f"{PLATFORM}/Legacy/LegacyMigrationProbe.swift"
    _check_red(
        failures, "R5OldKeyPlatform", rel, RED_R5_OLD_KEY_PLATFORM,
        _at(rel, RED_R5_OLD_KEY_PLATFORM, "let legacyKey"),
        "G26 R5", expect_count=1,
    )
    rel = f"{DOMAIN_SLEEP}/SleepPresetStore.swift"
    _check_red(
        failures, "R5PresetsPathInStore", rel, RED_R5_PATH_IN_STORE,
        _at(rel, RED_R5_PATH_IN_STORE, 'private let path = "Data/SleepPresets.json"'),
        "G26 R5", expect_count=1,
        must_contain=["Data/SleepPresets.json"],
    )
    rel = f"{APP}/AppSleepPresetPathProbe.swift"
    _check_red(
        failures, "R5PresetsPathInApp", rel, RED_R5_PATH_IN_APP,
        _at(rel, RED_R5_PATH_IN_APP, "let presetsPath"),
        "G26 R5", expect_count=1,
    )
    rel = f"{CORE}/LegacyLayoutProbe.swift"
    _check_red(
        failures, "R5PresetsPathInLegacyLayout", rel, RED_R5_PATH_IN_LEGACY_LAYOUT,
        _at(rel, RED_R5_PATH_IN_LEGACY_LAYOUT, "let sleepPresets"),
        "G26 R5", expect_count=1,
    )
    rel = f"{DOMAIN_SLEEP}/SleepEnginePresetProbe.swift"
    _check_red(
        failures, "R5PresetStoreCtorDomain", rel, RED_R5_STORE_CTOR_DOMAIN,
        _at(rel, RED_R5_STORE_CTOR_DOMAIN, "SleepPresetStore(files:"),
        "G26 R5", expect_count=1,
    )
    rel = f"{FEATURES_SLEEP}/SleepFeaturePresetProbe.swift"
    _check_red(
        failures, "R5PresetStoreCtorFeatures", rel, RED_R5_STORE_CTOR_FEATURES,
        _at(rel, RED_R5_STORE_CTOR_FEATURES, "SleepPresetStore(files:"),
        "G26 R5", expect_count=1,
    )
    rel = f"{DOMAIN_SLEEP}/SleepPresetStore.swift"
    _check_red(
        failures, "R5UserDefaultsDomainOverlap", rel, RED_R5_USERDEFAULTS_DOMAIN,
        _at(rel, RED_R5_USERDEFAULTS_DOMAIN, "UserDefaults.standard.data"),
        "G26 R5", "G26 R3", expect_count=2,
    )

    # ================= R6：资产存储唯一 =================
    rel = f"{DOMAIN_SLEEP}/SleepAssetProbe.swift"
    _check_red(
        failures, "R6DomainDownloadTokens", rel, RED_R6_DOMAIN_DOWNLOAD_TOKENS,
        _at(rel, RED_R6_DOMAIN_DOWNLOAD_TOKENS, "DownloadEngine(settings:"),
        _at(rel, RED_R6_DOMAIN_DOWNLOAD_TOKENS, "MediaCacheLive(settings:"),
        _at(rel, RED_R6_DOMAIN_DOWNLOAD_TOKENS, "DownloadFileWriter(settings:"),
        _at(rel, RED_R6_DOMAIN_DOWNLOAD_TOKENS, "DownloadRecordStore(files:"),
        "G26 R6", expect_count=4,
    )
    rel = f"{DOMAIN_SLEEP}/SleepAssetFileProbe.swift"
    _check_red(
        failures, "R6DomainFileAndSessionOverlap", rel, RED_R6_DOMAIN_FILE_SESSION,
        _at(rel, RED_R6_DOMAIN_FILE_SESSION, "let fm = FileManager.default"),
        _at(rel, RED_R6_DOMAIN_FILE_SESSION, "let session = URLSession.shared"),
        "G26 R6", "G26 R3", expect_count=4,
    )
    rel = f"{FEATURES_SLEEP}/SleepFeatureAssetProbe.swift"
    _check_red(
        failures, "R6FeaturesDownloadOverlap", rel, RED_R6_FEATURES_DOWNLOAD,
        _at(rel, RED_R6_FEATURES_DOWNLOAD, "DownloadEngine(settings:"),
        _at(rel, RED_R6_FEATURES_DOWNLOAD, "MediaCacheLive(settings:"),
        _at(rel, RED_R6_FEATURES_DOWNLOAD, "DownloadFileWriter(settings:"),
        _at(rel, RED_R6_FEATURES_DOWNLOAD, "DownloadRecordStore(files:"),
        _at(rel, RED_R6_FEATURES_DOWNLOAD, "let fm = FileManager.default"),
        "G26 R6", "G26 R3", expect_count=6,
    )
    rel = f"{DOMAIN_SLEEP}/SleepEngineAssetProbe.swift"
    _check_red(
        failures, "R6AssetStoreCtorDomain", rel, RED_R6_ASSET_STORE_CTOR_DOMAIN,
        _at(rel, RED_R6_ASSET_STORE_CTOR_DOMAIN, "SleepAssetStore(files:"),
        "G26 R6", expect_count=1,
    )
    rel = f"{FEATURES_SLEEP}/SleepFeatureAssetStoreProbe.swift"
    _check_red(
        failures, "R6AssetStoreCtorFeatures", rel, RED_R6_ASSET_STORE_CTOR_FEATURES,
        _at(rel, RED_R6_ASSET_STORE_CTOR_FEATURES, "SleepAssetStore(files:"),
        "G26 R6", expect_count=1,
    )
    rel = f"{DOMAIN_SLEEP}/SleepAssetFileCtorProbe.swift"
    _check_red(
        failures, "R6AssetFileCtorDomain", rel, RED_R6_ASSET_FILE_CTOR_DOMAIN,
        _at(rel, RED_R6_ASSET_FILE_CTOR_DOMAIN, "SleepAssetFileLive(diagnostics:"),
        "G26 R6", expect_count=1,
    )
    rel = f"{PLATFORM_SLEEP}/SleepPlatformFileProbe.swift"
    _check_red(
        failures, "R6AssetFileCtorPlatform", rel, RED_R6_ASSET_FILE_CTOR_PLATFORM,
        _at(rel, RED_R6_ASSET_FILE_CTOR_PLATFORM, "SleepAssetFileLive(diagnostics:"),
        "G26 R6", expect_count=1,
    )
    rel = f"{DOMAIN_SLEEP}/SleepAssetPathProbe.swift"
    _check_red(
        failures, "R6MusicPathsDomain", rel, RED_R6_MUSIC_PATHS_DOMAIN,
        _at(rel, RED_R6_MUSIC_PATHS_DOMAIN, 'static let musicDir = "Documents/Download/Music"'),
        _at(rel, RED_R6_MUSIC_PATHS_DOMAIN, 'static let downloadsRecord = "Data/Downloads.json"'),
        "G26 R6", expect_count=2,
    )
    rel = f"{AUDIO_SLEEP}/SleepAssetFileLive.swift"
    _check_red(
        failures, "R6MusicPathsAudio", rel, RED_R6_MUSIC_PATHS_AUDIO,
        _at(rel, RED_R6_MUSIC_PATHS_AUDIO, 'private let musicDir = "Documents/Download/Music"'),
        _at(rel, RED_R6_MUSIC_PATHS_AUDIO, 'private let downloadsRecord = "Data/Downloads.json"'),
        "G26 R6", expect_count=2,
    )
    rel = f"{FEATURES_SLEEP}/SleepFeaturePathProbe.swift"
    _check_red(
        failures, "R6MusicPathsFeatures", rel, RED_R6_MUSIC_PATHS_FEATURES,
        _at(rel, RED_R6_MUSIC_PATHS_FEATURES, 'static let musicDir = "Documents/Download/Music"'),
        _at(rel, RED_R6_MUSIC_PATHS_FEATURES, 'static let downloadsRecord = "Data/Downloads.json"'),
        "G26 R6", expect_count=2,
    )

    # ================= R7：运行时不打包音频 =================
    r7_files = {
        "ios-v3/App/Resources/SleepSounds/rain.mp3": "fake audio",
        "ios-v3/App/Resources/Info.plist": "<plist/>",
        "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Resources/loop.wav": "fake audio",
        "ios-v3/Packages/JZMusicUI/Resources/sleep.m4a": "fake audio",
        "ios-v3/Packages/JZMusicAdapters/Sources/JZAudio/Resources/loop.FLAC": "fake audio",
        "ios-v3/Packages/JZMusicUI/Resources/notes.txt": "not audio",
        "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/Fixtures/rain.mp3": "test fixture, not Resources",
        "ios-v3/Packages/JZMusicUI/.build/checkouts/Fake/Resources/audio.mp3": "build cache, skipped",
    }
    _check_red_tree(
        failures, "R7AudioInResources", r7_files,
        [
            "ios-v3/App/Resources/SleepSounds/rain.mp3:1: [G26]",
            "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Resources/loop.wav:1: [G26]",
            "ios-v3/Packages/JZMusicUI/Resources/sleep.m4a:1: [G26]",
            "ios-v3/Packages/JZMusicAdapters/Sources/JZAudio/Resources/loop.FLAC:1: [G26]",
        ],
        expect_count=4, must_contain=["G26 R7"],
    )
    _check_red_tree(
        failures, "R7AppResourcesOnly", {
            "ios-v3/App/Resources/SleepSounds/a.wav": "fake audio",
        },
        ["ios-v3/App/Resources/SleepSounds/a.wav:1: [G26]"],
        expect_count=1,
    )

    # ================= R8：文案唯一 =================
    rel = f"{DOMAIN_SLEEP}/SleepCopyProbe.swift"
    _check_red(
        failures, "R8DomainAllKeywords", rel, RED_R8_DOMAIN_ALL,
        _at(rel, RED_R8_DOMAIN_ALL, 'static let a = "正在播放（3）"'),
        _at(rel, RED_R8_DOMAIN_ALL, 'static let n = "删除全部已下载"'),
        "G26 R8", expect_count=15,
    )
    rel = f"{FEATURES_SLEEP}/SleepCopyProbe.swift"
    _check_red(
        failures, "R8FeaturesKeywords", rel, RED_R8_FEATURES_KEYWORDS,
        _at(rel, RED_R8_FEATURES_KEYWORDS, 'Text("正在播放（2）")'),
        _at(rel, RED_R8_FEATURES_KEYWORDS, 'Text("定时关闭")'),
        _at(rel, RED_R8_FEATURES_KEYWORDS, 'Text("删除全部已下载")'),
        "G26 R8", expect_count=3,
    )
    rel = f"{FEATURES_SHELL}/SidebarOverlay.swift"
    _check_red_tree(
        failures, "R8SidebarKeyword", {
            rel: RED_R8_SIDEBAR_KEYWORD,
            f"{FEATURES_SLEEP}/SleepScreen.swift": GREEN_FEATURES_SCREEN,
        },
        [_at(rel, RED_R8_SIDEBAR_KEYWORD, 'Text("助眠模式")')],
        expect_count=1, must_contain=["助眠模式"], auto_sidebar=False,
    )
    rel = f"{DOMAIN_AUDIO}/AudioSessionArbiter.swift"
    _check_red(
        failures, "R8ArbiterKeywords", rel, RED_R8_ARBITER_KEYWORDS,
        _at(rel, RED_R8_ARBITER_KEYWORDS, 'static let title = "助眠模式"'),
        _at(rel, RED_R8_ARBITER_KEYWORDS, 'static let state = "正在播放"'),
        "G26 R8", expect_count=2,
    )
    rel = f"{DOMAIN_SLEEP}/SleepMultilineCopyProbe.swift"
    _check_red(
        failures, "R8MultilineActualLine", rel, RED_R8_MULTILINE,
        _at(rel, RED_R8_MULTILINE, "    正在播放\n"),
        "G26 R8", expect_count=1,
    )
    rel = f"{DOMAIN_SLEEP}/SleepTimerCopyProbe.swift"
    _check_red(
        failures, "R8DomainSleepKeyword", rel, RED_R8_DOMAIN_TIMED,
        _at(rel, RED_R8_DOMAIN_TIMED, 'static let title = "定时关闭"'),
        "G26 R8", expect_count=1,
    )
    rel = f"{FEATURES_SHELL}/SidebarOverlay.swift"
    _check_red_tree(
        failures, "R8SidebarOverlayKeyword", {
            rel: RED_R8_SIDEBAR_OVERLAY_STORAGE,
            f"{FEATURES_SLEEP}/SleepScreen.swift": GREEN_FEATURES_SCREEN,
        },
        [_at(rel, RED_R8_SIDEBAR_OVERLAY_STORAGE, 'Text("下载与存储")')],
        expect_count=1, must_contain=["下载与存储"], auto_sidebar=False,
    )
    rel = f"{DOMAIN_SLEEP}/SleepRemoveAllCopyProbe.swift"
    _check_red(
        failures, "R8OverlapDedupe", rel, RED_R8_OVERLAP_DEDUPE,
        _at(rel, RED_R8_OVERLAP_DEDUPE, 'static let title = "删除全部已下载"'),
        "G26 R8", expect_count=1,
    )

    # ================= R9：Demo 隔离 =================
    rel = f"{DOMAIN_SLEEP}/DemoSleepProbe.swift"
    _check_red(
        failures, "R9DomainDemoSleep", rel, RED_R9_DOMAIN_DEMO,
        _at(rel, RED_R9_DOMAIN_DEMO, "enum DemoSleepProbe"),
        _at(rel, RED_R9_DOMAIN_DEMO, 'static let flag = "JZ_SLEEP_OFFLINE"'),
        "G26 R9", expect_count=2,
    )
    rel = f"{AUDIO_SLEEP}/SleepMixerLive.swift"
    _check_red(
        failures, "R9AudioIfDebugStillRed", rel, RED_R9_AUDIO_IFDEBUG,
        _at(rel, RED_R9_AUDIO_IFDEBUG, "enum DemoSleepStub"),
        "G26 R9", expect_count=1,
    )
    rel = f"{NETWORK_SLEEP}/SleepSourceAdapter.swift"
    _check_red(
        failures, "R9NetworkString", rel, RED_R9_NETWORK_STRING,
        _at(rel, RED_R9_NETWORK_STRING, 'static let envName = "JZ_SLEEP_SOURCE_FAIL"'),
        "G26 R9", expect_count=1,
    )
    rel = f"{AUDIO}/DemoPorts.swift"
    _check_red(
        failures, "R9AudioDemoPorts", rel, RED_R9_AUDIO_DEMO_PORTS,
        _at(rel, RED_R9_AUDIO_DEMO_PORTS, "enum DemoSleepProbe"),
        "G26 R9", expect_count=1,
    )
    rel = f"{FEATURES_SLEEP}/SleepDemoProbe.swift"
    _check_red(
        failures, "R9FeaturesDemoString", rel, RED_R9_FEATURES_DEMO,
        _at(rel, RED_R9_FEATURES_DEMO, 'Text("JZ_SLEEP_OFFLINE")'),
        "G26 R9", expect_count=1,
    )

    # ================= R10：发现页唯一入口（12-21 老板口径） =================
    rel = f"{FEATURES_DISCOVER_HOME}/DiscoverMoonProbe.swift"
    _check_red(
        failures, "R10DiscoverMoonEntry", rel, RED_R10_DISCOVER_MOON,
        _at(rel, RED_R10_DISCOVER_MOON, "let onOpenSleep"),
        _at(rel, RED_R10_DISCOVER_MOON, "Button(action: onOpenSleep)"),
        _at(rel, RED_R10_DISCOVER_MOON, 'Image(systemName: "moon.zzz.fill")'),
        _at(rel, RED_R10_DISCOVER_MOON, '"discover.sleep.button"'),
        "G26 R10", expect_count=4,
    )
    rel = f"{CORE_POLICIES}/SleepCopy.swift"
    _check_red(
        failures, "R10SleepEntryLabel", rel, RED_R10_SLEEP_ENTRY_LABEL,
        _at(rel, RED_R10_SLEEP_ENTRY_LABEL, "public static let sleepEntryLabel"),
        "G26 R10", expect_count=1,
    )
    rel = f"{FEATURES_DISCOVER_HOME}/SleepEntryProbe.swift"
    _check_red(
        failures, "R10SecondEntryAppend", rel, RED_R10_SECOND_APPEND,
        _at(rel, RED_R10_SECOND_APPEND, "public func openSleep()"),
        _at(rel, RED_R10_SECOND_APPEND, "discoverPath.append(.sleep)"),
        "G26 R10", expect_count=2,
    )
    rel = f"{FEATURES_SHELL}/RootViewModel.swift"
    _check_red(
        failures, "R10RootViewModelDoubleAppend", rel, RED_R10_ROOTVM_DOUBLE_APPEND,
        f"{rel}:1: [G26]", "G26 R10", expect_count=1,
    )

    # ================= 逃逸：无效形态 =================
    rel = f"{FEATURES_SLEEP}/BadCatalogEscapes.swift"
    _check_red(
        failures, "EscapeR1InvalidForms", rel, RED_ESC_R1,
        _at(rel, RED_ESC_R1, "static let a = SleepCatalog.all // gate-g26-ok"),
        _at(rel, RED_ESC_R1, "static let b = SleepCatalog.all"),
        _at(rel, RED_ESC_R1, "static let c = SleepCatalog.all /*"),
        _at(rel, RED_ESC_R1, "static let d = SleepCatalog.all //"),
        "G26 R1", expect_count=4,
    )
    rel = f"{DOMAIN_SLEEP}/BadSourceEscapes.swift"
    _check_red(
        failures, "EscapeR2InvalidForms", rel, RED_ESC_R2,
        _at(rel, RED_ESC_R2, "static let a ="),
        _at(rel, RED_ESC_R2, "static let b ="),
        _at(rel, RED_ESC_R2, "static let c ="),
        _at(rel, RED_ESC_R2, "static let d ="),
        _at(rel, RED_ESC_R2, "static let e ="),
        "G26 R2", expect_count=5,
    )
    rel = f"{DOMAIN_SLEEP}/BadTimerEscapes.swift"
    _check_red(
        failures, "EscapeR3InvalidForms", rel, RED_ESC_R3,
        _at(rel, RED_ESC_R3, "Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { _ in } // gate-g26-ok"),
        _at(rel, RED_ESC_R3, "withTimeInterval: 2"),
        _at(rel, RED_ESC_R3, "Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { _ in } /*"),
        _at(rel, RED_ESC_R3, "Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { _ in } // gate-g25-ok"),
        "G26 R3", expect_count=4,
    )
    rel = f"{FEATURES_SLEEP}/BadPlaceholderEscapes.swift"
    _check_red(
        failures, "EscapeR4InvalidForms", rel, RED_ESC_R4,
        _at(rel, RED_ESC_R4, 'Text("敬请期待 // gate-g26-ok")'),
        _at(rel, RED_ESC_R4, 'Text("敬请期待 // gate-g26-ok 理由")'),
        _at(rel, RED_ESC_R4, 'Text("敬请期待") /*'),
        _at(rel, RED_ESC_R4, 'Text("敬请期待") // gate-g25-ok'),
        "G26 R4", expect_count=5,
    )
    rel = f"{DOMAIN_SLEEP}/BadOldKeyEscapes.swift"
    _check_red(
        failures, "EscapeR5InvalidForms", rel, RED_ESC_R5,
        _at(rel, RED_ESC_R5, "static let a ="),
        _at(rel, RED_ESC_R5, "static let b ="),
        _at(rel, RED_ESC_R5, "static let c ="),
        _at(rel, RED_ESC_R5, "static let d ="),
        _at(rel, RED_ESC_R5, "static let e ="),
        "G26 R5", expect_count=5,
    )
    rel = f"{DOMAIN_SLEEP}/BadDownloadEscapes.swift"
    _check_red(
        failures, "EscapeR6InvalidForms", rel, RED_ESC_R6,
        _at(rel, RED_ESC_R6, "DownloadEngine(settings: nil) // gate-g26-ok"),
        _at(rel, RED_ESC_R6, "DownloadEngine(settings: debugSettings)"),
        _at(rel, RED_ESC_R6, "DownloadEngine(settings: nil) /*"),
        _at(rel, RED_ESC_R6, "DownloadEngine(settings: nil) // gate-g25-ok"),
        "G26 R6", expect_count=4,
    )
    rel = f"{DOMAIN_SLEEP}/BadCopyEscapes.swift"
    _check_red(
        failures, "EscapeR8InvalidForms", rel, RED_ESC_R8,
        _at(rel, RED_ESC_R8, "static let a ="),
        _at(rel, RED_ESC_R8, "static let b ="),
        _at(rel, RED_ESC_R8, "static let c ="),
        _at(rel, RED_ESC_R8, "static let d ="),
        _at(rel, RED_ESC_R8, "static let e ="),
        "G26 R8", expect_count=5,
    )
    rel = f"{DOMAIN_SLEEP}/BadDemoEscapes.swift"
    _check_red(
        failures, "EscapeR9InvalidForms", rel, RED_ESC_R9,
        _at(rel, RED_ESC_R9, "enum DemoSleepA"),
        _at(rel, RED_ESC_R9, "enum DemoSleepB"),
        _at(rel, RED_ESC_R9, "enum DemoSleepC"),
        _at(rel, RED_ESC_R9, "enum DemoSleepD"),
        _at(rel, RED_ESC_R9, 'static let s = "DemoSleep'),
        "G26 R9", expect_count=5,
    )

    # ================= 绿样本：合规写法不误伤 =================
    _check_green(failures, "GreenCoreSleepCopy", f"{CORE_POLICIES}/SleepCopy.swift", GREEN_SLEEP_COPY)
    _check_green(failures, "GreenCoreSleepPolicies",
                 f"{CORE_POLICIES}/SleepPolicies.swift", GREEN_SLEEP_POLICIES)
    _check_green(failures, "GreenCoreSleepRules", f"{CORE}/SleepRules.swift", GREEN_SLEEP_RULES)
    _check_green_tree(failures, "GreenCatalog", {
        f"{DOMAIN_SLEEP}/SleepCatalog.swift": GREEN_CATALOG,
        f"{DOMAIN_SLEEP}/SleepCatalog+NatureRain.swift": GREEN_CATALOG_NATURE_RAIN,
    })
    _check_green(failures, "GreenDomainEngine", f"{DOMAIN_SLEEP}/SleepEngine.swift", GREEN_DOMAIN_ENGINE)
    _check_green(failures, "GreenDomainPresetStore",
                 f"{DOMAIN_SLEEP}/SleepPresetStore.swift", GREEN_DOMAIN_PRESET_STORE)
    _check_green(failures, "GreenDomainPresetRules",
                 f"{DOMAIN_SLEEP}/SleepPresetRules.swift", GREEN_DOMAIN_PRESET_RULES)
    _check_green(failures, "GreenDomainAssetStore",
                 f"{DOMAIN_SLEEP}/SleepAssetStore.swift", GREEN_DOMAIN_ASSET_STORE)
    _check_green_tree(failures, "GreenDomainArbiter", {
        f"{DOMAIN_AUDIO}/AudioSessionArbiter.swift": GREEN_DOMAIN_ARBITER,
        f"{DOMAIN_AUDIO}/AudioSessionArbiter+NowPlaying.swift": GREEN_DOMAIN_ARBITER,
    })
    _check_green(failures, "GreenAudioMixer", f"{AUDIO_SLEEP}/SleepMixerLive.swift", GREEN_AUDIO_MIXER)
    _check_green(failures, "GreenAudioAssetFile",
                 f"{AUDIO_SLEEP}/SleepAssetFileLive.swift", GREEN_AUDIO_ASSET_FILE)
    _check_green(failures, "GreenAudioObserver",
                 f"{AUDIO}/AudioSessionObserver.swift", GREEN_AUDIO_OBSERVER)
    _check_green(failures, "GreenNetworkSourceAdapter",
                 f"{NETWORK_SLEEP}/SleepSourceAdapter.swift", GREEN_NETWORK_SOURCE_ADAPTER)
    _check_green(failures, "GreenPlatformScheduler",
                 f"{PLATFORM_SLEEP}/SleepSchedulerLive.swift", GREEN_PLATFORM_SCHEDULER)
    _check_green(failures, "GreenFeaturesModel",
                 f"{FEATURES_SLEEP}/SleepModel.swift", GREEN_FEATURES_MODEL)
    _check_green(failures, "GreenFeaturesScreen",
                 f"{FEATURES_SLEEP}/SleepScreen.swift", GREEN_FEATURES_SCREEN)
    _check_green(failures, "GreenFeaturesSidebar",
                 f"{FEATURES_SHELL}/SidebarOverlay.swift", GREEN_SIDEBAR)
    _check_green(failures, "GreenR10RootViewModel",
                 f"{FEATURES_SHELL}/RootViewModel.swift", GREEN_ROOT_VIEW_MODEL)
    _check_green_tree(failures, "GreenFeaturesShellAndScope", {
        f"{FEATURES_SHELL}/RootShellView.swift": GREEN_SHELL_AND_FACTORY,
        f"{FEATURES}/FeatureFactory.swift": GREEN_SHELL_AND_FACTORY,
        f"{FEATURES_DISCOVER_HOME}/DiscoverScreen.swift": GREEN_SHELL_AND_FACTORY,
        f"{FEATURES_DISCOVER_HOME}/DiscoverHomeProbe.swift": GREEN_R8_OUT_OF_SCOPE,
    })
    _check_green_tree(failures, "GreenAppComposition", {
        f"{APP}/AppContainer.swift": GREEN_APP_CONTAINER,
        f"{APP}/AppContainer+Sleep.swift": GREEN_APP_CONTAINER,
        f"{APP}/DemoSleep.swift": GREEN_DEMO_SLEEP,
        f"{APP}/JZMusicApp.swift": GREEN_APP_ENTRY,
    })
    _check_green_tree(failures, "GreenOutOfScopeUITestsAndTests", {
        f"{UITESTS}/SleepUITests.swift": GREEN_UITESTS,
        f"{TESTS}/SleepEngineTests.swift": GREEN_TESTS,
    })
    _check_green(failures, "GreenCommentsAndStrings",
                 f"{DOMAIN_SLEEP}/SleepCommentsProbe.swift", GREEN_COMMENTS_STRINGS)
    _check_green_tree(failures, "GreenNonSleepScopeBoundaries", {
        f"{DOMAIN_DOWNLOAD}/DownloadEngine.swift": GREEN_SCOPE_DOMAIN_NON_SLEEP,
        f"{DOMAIN_PLAYBACK}/PlaybackEngine.swift": GREEN_SCOPE_DOMAIN_NON_SLEEP,
        f"{AUDIO}/DownloadFileWriter.swift": GREEN_SCOPE_AUDIO_NON_SLEEP,
        f"{AUDIO}/AudioPortLive.swift": GREEN_SCOPE_AUDIO_NON_SLEEP,
    })
    _check_green_tree(failures, "GreenFullTree", GREEN_FILES)

    # ================= 绿样本：同行逃逸（带理由） =================
    _check_green(failures, "EscapeOkR1", f"{FEATURES_SLEEP}/GoodCatalogProbe.swift", GREEN_ESC_R1)
    _check_green(failures, "EscapeOkR2", f"{FEATURES_SLEEP}/GoodSourceProbe.swift", GREEN_ESC_R2)
    _check_green(failures, "EscapeOkR3", f"{DOMAIN_SLEEP}/GoodForbiddenProbe.swift", GREEN_ESC_R3)
    _check_green(failures, "EscapeOkR4Placeholder",
                 f"{FEATURES_SLEEP}/GoodPlaceholderEscaped.swift", GREEN_ESC_R4_PLACEHOLDER)
    _check_green_tree(failures, "EscapeOkR4SidebarLine1", {
        f"{FEATURES_SHELL}/SidebarOverlay.swift": GREEN_ESC_R4_SIDEBAR,
        f"{FEATURES_SLEEP}/SleepScreen.swift": GREEN_FEATURES_SCREEN,
    })
    _check_green(failures, "EscapeOkR5", f"{DOMAIN_SLEEP}/GoodPresetEscapes.swift", GREEN_ESC_R5)
    _check_green(failures, "EscapeOkR6", f"{DOMAIN_SLEEP}/GoodAssetEscapes.swift", GREEN_ESC_R6)
    _check_green(failures, "EscapeOkR8", f"{DOMAIN_SLEEP}/GoodCopyEscapes.swift", GREEN_ESC_R8)
    _check_green(failures, "EscapeOkR9", f"{DOMAIN_SLEEP}/GoodDemoEscapes.swift", GREEN_ESC_R9)

    # ================= 空仓库 / 目录不存在：与既有闸一致 =================
    with tempfile.TemporaryDirectory() as raw_root:
        code, out = _run(Path(raw_root))
        if code != 0:
            failures.append(f"空仓库应绿：exit={code}\n{out[:600]}")
        elif "扫描 0 个 Swift 文件" not in out:
            failures.append(f"空仓库输出异常：\n{out[:600]}")
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "README.md", "# 没有 ios-v3 的仓\n")
        code, out = _run(root)
        if code != 0:
            failures.append(f"没有 ios-v3 的目标目录应绿：exit={code}\n{out[:600]}")
    with tempfile.TemporaryDirectory() as raw_root:
        code, out = _run(Path(raw_root) / "missing")
        if code != 2:
            failures.append(f"仓库根不存在应 exit 2：exit={code}\n{out[:600]}")

    if failures:
        print("❌ G26 的考试没过：")
        for failure in failures:
            print("   · " + failure.splitlines()[0])
            for line in failure.splitlines()[1:]:
                print("     " + line)
        return 1

    print(f"✅ G26 考试全过（{STATS['red']} 组红样本 + {STATS['green']} 组绿样本 + 3 条环境断言；"
          "R1 目录唯一（Catalog 白名单 Domain/Sleep+App）；R2 源地址唯一；R3 混音/调度落点；"
          "R4 侧栏占位/入口；R5 组合/路径唯一；R6 资产存储唯一；R7 运行时不打包音频；"
          "R8 文案唯一；R9 Demo 隔离；R10 发现页唯一入口；逃逸：同行带理由绿、裸标记/上一行/块注释/字符串内/其它闸仍红；"
          "空仓库/缺 ios-v3/根不存在 与既有闸一致）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
