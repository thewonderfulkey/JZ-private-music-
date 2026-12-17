#!/usr/bin/env python3
"""G25 的考试：心动第二源/文案/存储/取流/纯逻辑/队列/demo 的违规写法必须红；合规写法/注释/字符串/逃逸必须绿。

红样本（逐条对应闸的八组规则，56 组）：
  R1 第二引擎/第二存储（5 组）：白名单之外的 JZDomain/Playback 一次放 9 个 token（`HeartbeatEngine(` /
     `HeartbeatSignalStore(` / `HeartbeatSignalCollector(` / `HeartbeatPlayRecorder(` /
     `HeartbeatStreamResolver(` / `HeartbeatProfileRules.buildProfile(` / `HeartbeatRanker.` /
     `HeartbeatMix.` / `HeartbeatColdStart.`，一次计数 9）；`JZDomain/Stream/Other.swift` 造桥（桥白名单只认
     `HeartbeatStreamResolver.swift` 精确文件）；`JZCore/PlaybackReducer.swift` 调 `HeartbeatMix.`（JZCore 只许
     `Heartbeat*` 文件）；`JZFeatures/Search/SearchModel.swift` 造 `HeartbeatEngine(`（非 Player/Settings 也归 R1）；
     `HeartbeatEngine.init(` / `HeartbeatSignalStore.init(` 显式 init 别名也红（计数 2）；
  R2 Feature 不读信号/不自算（9 组）：Player 内部端口 7 个（信号/歌单/热榜/存储/设置/取流/下一首）、内部模型
     6 个（`HeartbeatProfile`/`HeartbeatSignals`/`HeartbeatScored`/`HeartbeatRankContext`/`HeartbeatHotEntry`/
     `HeartbeatSearchHint`）、信号源 5 个（`SearchServing`/`SearchEngine`/`DiscoverRepository`/`DownloadServing`/
     `LibraryStore`）、`HeartbeatProfileRules.decay(`（R2 全成员，区别于 R1 只抓 `.buildProfile(`）；Player 里放
     全部 9 个 R1 形态 → R1+R2 各一条，共 18；Settings 里 `HeartbeatSignalStore(` → R1+R2 共 2；Settings 信号源
     5 个；Settings 内部端口 2 个；Player 只做类型标注 `let engine: HeartbeatEngine` / `let store:
     HeartbeatSignalStore`（无括号）也红（R2 整词、计数 2；R1 只抓构造）；
  R3 文案字面量只在 JZCore（5 组）：Player 一次放 18 个关键词（逐行，一次计数 18；`和《`/`同风格` 分行避免
     串行重复计数）；Settings `恢复被减少` + `向左更多没听过`；心动 Domain 3 条降级提示；Stream 桥 2 条；
     Features 多行字符串按关键词实际行报；
  R4 无第二存储/缓存（6 组）：Domain 6 个 token（`UserDefaults` / `heartbeat_disliked` / `heartbeat_events` /
     `Caches/Heartbeat` / `"hb_cache"` / `hb_events`，一次计数 6）；Player `@AppStorage("heartbeat_disliked")`
     计数 2；Settings `UserDefaults` + `heartbeat_disliked`；`Data/HeartbeatState.json` 出现在 LibraryStore
     （R4b 只许策略表 + SignalStore）、App 组合根、心动 Domain 引擎各红；
  R5 取流/落盘/升档（4 组）：Domain 9 个 token（`URLSession` / `FileManager` / `MediaCache` / `cache.store` /
     `QualityStreamServing` / `DownloadEngine` / `DownloadResolver` / `AVAudio` / `StreamEngine`，一次计数 9）；
     桥 `QualityStreamServing` + `resolve(target, quality: .high, ...)` 计数 2；Positional
     `resolve(quality, ...)` 红；桥 `URLSession`/`MediaCache` 计数 2；
  R6 纯逻辑/不睡（5 组）：`JZCore/HeartbeatRankRules.swift` 一次 7 个 token（`Date()` / `Date.now` /
     `Date.init()` / `Task.sleep` / `URLSession` / `FileManager` / `JSONFileStore`）；默认参数 `now: Date = Date()`
     红；Domain `try?`；Domain 单行 `catch {}` + 多行空 catch 计数 2；Domain `Task.sleep`；
  R7 队列入口（5 组）：Domain 4 个 token（`.startQueue(` / `QueueFactory.` / `PlayQueue(` / `QueueStarter`
     一次计数 4）；Player `send(.heartbeatAdvance`；`send(PlaybackEvent.heartbeatAdvance`；先赋给变量再
     `send(event)`（整词抓）；Settings 直接 send；
  R8 Demo 隔离（6 组）：Domain `DemoHeartbeat`；JZCore 策略表字符串 `JZ_HEARTBEAT_FAST`；Player 字符串
     `"DemoHeartbeat"`；JZAudio 字符串 `JZ_HEARTBEAT_PLAN`；JZNetwork 字符串 `JZ_HEARTBEAT_SIGNALS`；
     `#if DEBUG` 包着的 `DemoHeartbeatStub` 仍红（产品包不放行 DEBUG）。
逃逸样本（11 组，每组同时验证裸标记/上一行/块注释/其它闸标记/字符串内标记中多种形态）：
  R1/R2/R3/R4a/R4b/R5/R6a/R6b/R7a/R7b/R8 各一组；裸标记（`// gate-g25-ok` 无理由）仍红；上一行标记仍红；
  块注释里的标记不算；字符串内的标记不算；其它闸标记（`gate-g24-ok` / `gate-g22-ok` / `gate-g21-ok` /
  `gate-g03-ok` / `gate-g16-ok` / `gate-g01-ok`）不放行。
  R3 样本的字符串内标记写在同一字符串里（`"暂无新歌 // gate-g25-ok ..."`）；R4b/R8 字符串内标记同类。
绿样本（29 组）：
  核心 5：`Heartbeat.swift`（Date 类型/now 入参，不构造 Date()）、`HeartbeatProfileRules.swift`（buildProfile/
     decay 纯函数 + 带参 `Date(timeIntervalSince1970:)` 允许，只禁无参 Date()/Date.now/Date.init()）、
     `HeartbeatRankRules.swift`（HeartbeatRanker/Mix/ColdStart；JZCore/Heartbeat* 允许
     `HeartbeatMix.`）、`Policies/HeartbeatPolicies.swift`（`Data/HeartbeatState.json` 唯一源 + 注释里的
     `JZ_HEARTBEAT_FAST`/`UserDefaults` 不算）、`Policies/HeartbeatCopy.swift`（全部 18 关键词只在 JZCore）；
  域 6：`HeartbeatPorts.swift`（`extension DiscoverRepository: HeartbeatHotChartReading` 合法；桥/域端口）、
     `HeartbeatSignalStore.swift`（`JSONFileStore`+状态路径字面量属主文件；非空 catch）、
     `HeartbeatSignalCollector.swift`（`DownloadServing`/`JSONFileStore`/`ImportedPlaylistSnapshotReader` 合法）、
     `HeartbeatPlayRecorder.swift`（`PlaybackControlling`+`Task {}` 合法，不是 `Task.sleep`）、
     `HeartbeatEngine.swift`（`PlaybackControlling`/`JSONFileStore` 端口、`SearchServing`、`HeartbeatCopy`、
     `PlaybackEvent.heartbeatAdvance` 经 `PlaybackControlling.send`、`ContinuousClock().sleep(until:)`、非空
     catch）、`Stream/HeartbeatStreamResolver.swift`（`PlaybackTarget(` 唯一桥、`StreamServing.resolve` 带
     `intent: .heartbeat`、无 quality）；
  Features 5：PlayerModel（只 `HeartbeatServing`/`HeartbeatSnapshot`/`HeartbeatPick`/`HeartbeatCopy`/
     `SettingsStore`）、HeartbeatStrip（文案全走 `HeartbeatCopy`，identifier 不含 `hb_`/`heartbeat_disliked`）、
     QueueSheet/MoreMenu/Settings 心动组（`HeartbeatPick`/`HeartbeatCopy`）、SettingsModel（只
     `HeartbeatAdmin`/`SettingsStore`/`LibraryDataAdmin`）、FeatureFactory+Search/Discover/Download（`SearchServing`/
     `DiscoverRepository`/`DownloadServing` 在非 Player/Settings 的 Feature 合法——R2 只扫 Player/Settings）；
  App 1：`AppContainer+Heartbeat.swift`/`DemoHeartbeat.swift`/`JZMusicApp.swift`（组合根合法构造全部引擎/
     存储/采集/记录器/桥 + `DemoHeartbeat`/`JZ_HEARTBEAT_*`；不复制状态路径字面量）；
  越界不扫 2：`UITests/HeartbeatUITests.swift` 与 `Tests/HeartbeatEngineTests.swift`（含
     `JZ_HEARTBEAT_*`/`DemoHeartbeat`/`try?`/`Date()`/`UserDefaults`/`"Data/HeartbeatState.json"` 均不红）；
  注释/字符串/非 HB 边界 1 树：Player/Domain/Core 注释里的 R1–R8 同形词、字符串里的代码规则 token
     （`"URLSession"`/`"try?"`/`"Date()"`/`"HeartbeatEngine("` 等）不红；`JZCore/PlaybackRules.swift` 的
     `Date()`（R6a 只扫 Heartbeat*）、`JZDomain/Download/DownloadEngine.swift` 的
     `resolve(..., quality:)`/`MediaCache`/`AVAudioSession`、`JZDomain/Stream/StreamEngine.swift` 的
     `QualityStreamServing`/`cache.store`、`JZDomain/Library/LibraryStore.swift` 的普通历史路径不红；
  整树 1：以上全部合规文件拼在一起仍绿；
  同行逃逸 9：R1/R2/R3/R4a/R4b/R5（URLSession + QualityStreamServing + resolve quality）/R6（Date() + try? +
     空 catch）/R7（Domain startQueue + Feature heartbeatAdvance）/R8（JZ_HEARTBEAT_ + DemoHeartbeat）同行
     `// gate-g25-ok 理由` 全部绿。
另验：空仓库 / 没有 ios-v3 / 根不存在 的行为与既有闸一致（绿 / 绿 / exit 2）。

用法：python tools/gates/g25_heartbeat_second_source_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g25_heartbeat_second_source.py")

CORE = "ios-v3/Packages/JZCoreKit/Sources/JZCore"
CORE_POLICIES = f"{CORE}/Policies"
DOMAIN = "ios-v3/Packages/JZCoreKit/Sources/JZDomain"
DOMAIN_HEARTBEAT = f"{DOMAIN}/Heartbeat"
DOMAIN_PLAYBACK = f"{DOMAIN}/Playback"
DOMAIN_STREAM = f"{DOMAIN}/Stream"
DOMAIN_DOWNLOAD = f"{DOMAIN}/Download"
DOMAIN_LIBRARY = f"{DOMAIN}/Library"
FEATURES = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures"
FEATURES_PLAYER = f"{FEATURES}/Player"
FEATURES_SETTINGS = f"{FEATURES}/Settings"
FEATURES_SEARCH = f"{FEATURES}/Search"
FEATURES_DISCOVER_HOME = f"{FEATURES}/Discover/Home"
FEATURES_DOWNLOAD = f"{FEATURES}/Download"
AUDIO = "ios-v3/Packages/JZMusicAdapters/Sources/JZAudio"
NETWORK = "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork"
APP = "ios-v3/App"
UITESTS = "ios-v3/UITests"
TESTS = "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests"

# ---------------------------------------------------------------------------
# 绿样本源码（逐条注释对应 G25 规则；完整合规文件形态参考计划 §8.1/§8.3 与冻结契约）
# ---------------------------------------------------------------------------

GREEN_CORE_HEARTBEAT = r'''import Foundation

// G25 绿样本：JZCore 心动纯值类型。
// R6a 纯逻辑：只声明 Date 类型/now 入参，不构造 Date()/Date.now；无 sleep/I/O。
public struct HeartbeatPlayEvent: Codable, Equatable, Sendable {
    public let track: DisplayedTrack
    public let startedAt: Date
    public let listenedSeconds: TimeInterval
    public let completed: Bool
}

public struct HeartbeatSignals: Equatable, Sendable {
    public var downloads: [DatedTrack]
    public var favorites: [DatedTrack]
    public var plays: [HeartbeatPlayEvent]
    public var now: Date
}

public struct HeartbeatPick: Equatable, Sendable {
    public let track: DisplayedTrack
    public let reason: RecommendationReason
    public let detail: String
    public var reasonText: String { HeartbeatCopy.reasonText(reason, detail: detail) }
}
'''

GREEN_CORE_PROFILE = r'''import Foundation

// G25 绿样本：JZCore 画像纯规则。
// R1 合法位置：JZCore/Heartbeat*（buildProfile 只在这里与 JZDomain/Heartbeat 引擎）。
// R6a 纯逻辑：now 来自 HeartbeatSignals.now；只用 Date 入参/差值，不构造 Date()，无 sleep/I/O。
public enum HeartbeatProfileRules {
    public static func decay(ageDays: Double, halfLifeDays: Double) -> Double {
        guard halfLifeDays > 0 else { return 1 }
        return pow(0.5, max(0, ageDays) / halfLifeDays)
    }

    public static func buildProfile(_ signals: HeartbeatSignals) -> HeartbeatProfile {
        let now = signals.now
        let ages = signals.downloads.map {
            now.timeIntervalSince($0.at) / HeartbeatPolicies.secondsPerDay
        }
        let weight = zip(signals.downloads, ages).reduce(0.0) { partial, item in
            partial + HeartbeatPolicies.wDownload
                * decay(ageDays: item.1, halfLifeDays: HeartbeatPolicies.halfLifeDownloadDays)
        }
        return HeartbeatProfile(vec: ["download": weight], artist: [:], tag: [:])
    }

    public static func playQuality(listened: TimeInterval, duration: TimeInterval,
                                   completed: Bool) -> Double {
        guard duration > HeartbeatPolicies.playQualityShortTrackSeconds else {
            return completed ? HeartbeatPolicies.playQualityShortCompleted
                : HeartbeatPolicies.playQualityShortIncomplete
        }
        let ratio = listened / duration
        return min(HeartbeatPolicies.playQualityMax,
                   max(HeartbeatPolicies.playQualityFloor, ratio))
    }

    public static func primarySinger(_ track: DisplayedTrack) -> String {
        let first = track.artists.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return first.isEmpty ? (track.artists.first ?? "") : first
    }

    /// R6a 允许带参 Date 构造（只禁无参 Date()/Date.now/Date.init()）：epoch 基准不读当前时钟。
    public static func referenceDate() -> Date {
        Date(timeIntervalSince1970: 0)
    }
}
'''

GREEN_CORE_RANK = r'''import Foundation

// G25 绿样本：JZCore 打分/惩罚/MMR/理由/冷启动。
// R1 合法位置：JZCore/Heartbeat*（HeartbeatRanker/Mix/ColdStart 在此定义与互相调用）。
// R6a 纯逻辑：无 Date()/sleep/I/O；时间与上下文由入参传入。
public enum HeartbeatRanker {
    public static func score(track: DisplayedTrack, profile: HeartbeatProfile, seed: DisplayedTrack?,
                             downloaded: Bool, favorited: Bool, playlistName: String?,
                             priorIndex: Int, chartRank: Int? = nil) -> HeartbeatScored {
        let singer = HeartbeatProfileRules.primarySinger(track)
        let base = profile.artist[singer] ?? 0
        let detail = singer
        return HeartbeatScored(track: track, score: base, reason: .artist, detail: detail)
    }

    public static func penalty(track: DisplayedTrack, context: HeartbeatRankContext) -> Double {
        if context.sessionPlayed.contains(track.id) { return 0 }
        if context.dislikedSongs.contains(track.id) { return 0 }
        if context.dislikedArtists.contains(HeartbeatProfileRules.primarySinger(track)) {
            return HeartbeatPolicies.dislikedArtistFactor
        }
        return 1
    }

    public static func diversify(_ scored: [HeartbeatScored], limit: Int,
                                 recent: [DisplayedTrack]) -> [HeartbeatScored] {
        Array(scored.sorted { $0.score > $1.score }.prefix(max(0, limit)))
    }

    public static func poolFilter(_ pool: [DisplayedTrack], limit: Int) -> [DisplayedTrack] {
        Array(pool.prefix(max(0, limit)))
    }

    public static func hotPool(_ chart: [DisplayedTrack]) -> [HeartbeatHotEntry] {
        chart.prefix(HeartbeatPolicies.hotSourceSize).enumerated().map {
            HeartbeatHotEntry(track: $1, rank: $0 + 1)
        }
    }
}

public enum HeartbeatMix {
    public static func clampOldShare(_ value: Double) -> Double {
        min(1, max(0, value))
    }

    public static func wantsOld(position: Int, oldShare: Double) -> Bool {
        let old = clampOldShare(oldShare) * Double(position + 1)
        return old >= Double(position) + 1
    }
}

public enum HeartbeatColdStart {
    public static func isColdStart(_ signals: HeartbeatSignals) -> Bool {
        signals.downloads.isEmpty && signals.favorites.isEmpty
            && signals.plays.count < HeartbeatPolicies.coldStartPlayThreshold
    }
}
'''

GREEN_CORE_POLICY = r'''import Foundation

// G25 绿样本：心动参数唯一表 + 状态路径唯一源。
// R4b 合法：Data/HeartbeatState.json 只在策略表与 HeartbeatSignalStore 出现。
// 注释里的 JZ_HEARTBEAT_FAST / UserDefaults / hb_ 不算（R4a/R8 判去注释代码+字符串）。
public enum HeartbeatPolicies {
    public static let stateFilePath = "Data/HeartbeatState.json"
    public static let maxPlayEvents = 600
    public static let coldStartPlayThreshold = 3
    public static let secondsPerDay = 86_400.0
    public static let playQualityFloor = 0.3
    public static let playQualityMax = 1.0
    public static let playQualityShortTrackSeconds = 1.0
    public static let playQualityShortCompleted = 1.0
    public static let candidateMaxSeconds = 1200.0
    public static let playQualityShortIncomplete = 0.6
    public static let wDownload = 1.0
    public static let halfLifeDownloadDays = 60.0
    public static let recallPoolLimit = 40
    public static let shortlistLimit = 3
}

public struct HeartbeatTiming: Equatable, Sendable {
    public let planDelay: Duration
    public let fallbackWait: Duration
    /// 仅 DEBUG + `JZ_DEMO=1` + `JZ_HEARTBEAT_FAST=1` 使用；注释不算 R8。
    public static let demo = HeartbeatTiming(planDelay: .milliseconds(60), fallbackWait: .seconds(1))
    public static let standard = HeartbeatTiming(planDelay: .seconds(2), fallbackWait: .seconds(10))
}
'''

GREEN_CORE_COPY = r'''import Foundation

// G25 绿样本：理由/降级/设置/队列文案唯一表。
// R3 只扫 Player/Settings/Domain/桥；JZCore 允许全部文案字面量。
public enum HeartbeatCopy {
    public static func reasonText(_ reason: RecommendationReason, detail: String) -> String {
        switch reason {
        case .download: return detail.isEmpty ? "你下载过的歌" : "你下载过 \(detail) 的歌"
        case .favorite: return detail.isEmpty ? "你收藏过的歌" : "你收藏过 \(detail)"
        case .playlist: return detail.isEmpty ? "来自你导入的歌单" : "来自你导入的《\(detail)》"
        case .search: return "搜过「\(detail)」"
        case .artist: return detail.isEmpty ? "你常听的歌手" : "因为你常听 \(detail)"
        case .seed: return detail.isEmpty ? "和刚才那首同风格" : "和《\(detail)》同风格"
        case .explore: return "为你探索"
        case .hot: return detail.isEmpty ? "大家都在听" : "热歌榜第 \(detail) 名"
        }
    }
    public static let planning = "正在按你的口味选歌…"
    public static let stripDefault = "心动模式"
    public static let dislike = "不感兴趣"
    public static let moreMenuDislike = "不感兴趣"
    public static let dislikeNoticePrefix = "已减少《"
    public static let dislikeNoticeSuffix = "》这类推荐"
    public static let fallbackListOrder = "暂无新歌，先按列表继续"
    public static let fallbackReplayCurrent = "暂无新歌，先重播这首"
    public static let fallbackAtEnd = "暂时没有新歌了，已停在最后一首"
    public static let fallbackNoSource = "心动模式暂时选不出下一首，点播放再试一次。"
    public static let queueUpcomingHeader = "即将播放 · 心动模式"
    public static let queuePlayNow = "播放"
    public static let settingsGroupTitle = "心动模式"
    public static let settingsDislikedLabel = "不感兴趣"
    public static let settingsRestoreButton = "恢复被减少推荐的歌"
    public static func settingsDislikedCount(_ count: Int) -> String { "\(count) 首" }
    public static let settingsNote = "向左更多没听过的新歌，向右更多收藏/下载过的歌；也会参考你导入的歌单、搜索与播放记录。播放页切到心动模式后生效。"
}
'''

GREEN_DOMAIN_PORTS = r'''import Foundation
import JZCore

// G25 绿样本：心动窄端口。
// R2：Feature 只经这些协议；R5：Heartbeat 域经端口注入，不直接取流/落盘。
// 合法：JZDomain/Heartbeat 允许 extension DiscoverRepository: HeartbeatHotChartReading（热榜唯一读取口）。
public protocol HeartbeatSignalReading: Sendable {
    func signals(now: Date) async -> HeartbeatSignals
}

public protocol HeartbeatHotChartReading: Sendable {
    func loadChartSongs(force: Bool) async -> Result<[DisplayedTrack], AppFailure>
}

extension DiscoverRepository: HeartbeatHotChartReading {}

public protocol HeartbeatStreamResolving: Sendable {
    func resolve(_ track: DisplayedTrack, before deadline: Deadline) async -> StreamResolution
}

public protocol HeartbeatNextProviding: Sendable {
    func nextTrackForPlayback(reason: HeartbeatNextReason) async -> DisplayedTrack?
}

public protocol HeartbeatServing: Sendable {
    func snapshot() async -> HeartbeatSnapshot
    func updates() async -> AsyncStream<HeartbeatSnapshot>
    func dislikeCurrent() async
    func playNowUpcoming(_ id: TrackID) async
}

public protocol HeartbeatAdmin: Sendable {
    func dislikedCount() async -> Int
    func restoreNotInterested() async
}
'''

GREEN_DOMAIN_STORE = r'''import Foundation
import JZCore

// G25 绿样本：心动状态唯一写者。
// R4b 合法：Data/HeartbeatState.json 在本文件（属主）与策略表出现。
// R5 合法：只经 JSONFileStore；不 URLSession/FileManager/MediaCache/cache.store/QualityStreamServing。
// R6b：try await 合法、catch 有语句（不 try?、不空 catch）；R7a：不造队列；R8：无 demo 词根。
public actor HeartbeatSignalStore: HeartbeatSignalStoring {
    private let store: JSONFileStore
    private let path: String
    private let diagnostics: (any DiagnosticsPort)?
    private var events: [HeartbeatPlayEvent] = []
    private var loaded = false

    public init(files: any FileStore,
                path: String = "Data/HeartbeatState.json",
                diagnostics: (any DiagnosticsPort)? = nil) {
        self.store = JSONFileStore(files: files)
        self.path = path
        self.diagnostics = diagnostics
    }

    public func events() async -> [HeartbeatPlayEvent] {
        await ensureLoaded()
        return events
    }

    public func append(_ event: HeartbeatPlayEvent) async {
        await ensureLoaded()
        events.append(event)
        let overflow = events.count - HeartbeatPolicies.maxPlayEvents
        if overflow > 0 { events.removeFirst(overflow) }
        await persist()
    }

    private func ensureLoaded() async {
        guard !loaded else { return }
        switch await store.load([HeartbeatPlayEvent].self, from: path) {
        case .loaded(let stored):
            events = stored
        case .empty:
            events = []
        case .unrecoverable(let failure):
            events = []
            diagnostics?.record("heartbeat-state-unreadable:\(failure)", level: .warning)
        }
        loaded = true
    }

    private func persist() async {
        do {
            try await store.save(events, to: path)
        } catch let failure {
            diagnostics?.record("heartbeat-state-save-failed:\(failure)", level: .error)
        }
    }
}
'''

GREEN_DOMAIN_COLLECTOR = r'''import Foundation
import JZCore

// G25 绿样本：五路信号采集（只读既有端口，不写盘、不联网、不造第二份时间/身份）。
// R5 合法：只读 DownloadServing / LibraryStore 端口 + JSONFileStore；不 URLSession/FileManager/DownloadEngine。
// R6b：不 try?/不空 catch/Task.sleep；R4a：不写 UserDefaults/第二存储；R8：无 demo 词根。
public struct HeartbeatSignalCollector: HeartbeatSignalReading, Sendable {
    private let favorites: any FavoriteReading
    private let downloads: any DownloadServing
    private let search: any SearchHistoryEntryReading
    private let playlists: any HeartbeatPlaylistReading
    private let plays: any HeartbeatSignalStoring
    private let clock: @Sendable () -> Date

    public init(favorites: any FavoriteReading,
                downloads: any DownloadServing,
                search: any SearchHistoryEntryReading,
                playlists: any HeartbeatPlaylistReading,
                plays: any HeartbeatSignalStoring,
                clock: @escaping @Sendable () -> Date = Date.init) {
        self.favorites = favorites
        self.downloads = downloads
        self.search = search
        self.playlists = playlists
        self.plays = plays
        self.clock = clock
    }

    public func signals(now: Date) async -> HeartbeatSignals {
        let favoriteRead = await favorites.favorites()
        let downloadRead = await downloads.items()
        let searchRead = await search.searchHistoryEntries()
        let importRead = await playlists.importedSignals()
        let playRead = await plays.events()
        let downloadSignals = downloadRead
            .filter { $0.status == .completed }
            .map { DatedTrack(track: $0.track, at: $0.createdAt) }
        return HeartbeatSignals(
            downloads: downloadSignals,
            favorites: favoriteRead.map { DatedTrack(track: $0.track, at: $0.addedAt) },
            imports: importRead,
            searches: searchRead.map { DatedKeyword(keyword: $0.keyword, at: $0.recordedAt) },
            plays: playRead,
            now: now
        )
    }
}

public struct ImportedPlaylistSnapshotReader: HeartbeatPlaylistReading, Sendable {
    private let store: JSONFileStore
    private let path: String
    private let diagnostics: (any DiagnosticsPort)?

    public init(files: any FileStore,
                path: String = MigrationPaths.newFile(for: .importedPlaylists) ?? "Data/ImportedPlaylists.json",
                diagnostics: (any DiagnosticsPort)? = nil) {
        self.store = JSONFileStore(files: files)
        self.path = path
        self.diagnostics = diagnostics
    }

    public func importedSignals() async -> [HeartbeatImportSignal] {
        switch await store.load([PlaylistSnapshot].self, from: path) {
        case .loaded(let snapshots), .recoveredFromBackup(let snapshots):
            return snapshots.map { snapshot in
                let at = Date(timeIntervalSince1970: snapshot.importedAt)
                return HeartbeatImportSignal(track: DownloadRecordCodec.displayTrack(from: snapshot.songs[0]),
                                             playlistName: snapshot.name, at: at)
            }
        case .empty:
            return []
        case .unrecoverable(let failure):
            diagnostics?.record("heartbeat-imports-unreadable:\(failure)", level: .warning)
            return []
        }
    }
}
'''

GREEN_DOMAIN_RECORDER = r'''import Foundation
import JZCore

// G25 绿样本：播放事件近似记录器（不改播放核心）。
// R5 合法：只订阅 PlaybackControlling（不取流/不落盘/不 MediaCache）；R6b：Task {} 不是 Task.sleep，
// 无 try?/空 catch；R7a：不碰队列入口；R4a：不写 UserDefaults/第二存储；R8：无 demo 词根。
public actor HeartbeatPlayRecorder {
    private let playback: any PlaybackControlling
    private let store: any HeartbeatSignalStoring
    private let clock: @Sendable () -> Date
    private var subscription: Task<Void, Never>?

    public init(playback: any PlaybackControlling,
                store: any HeartbeatSignalStoring,
                clock: @escaping @Sendable () -> Date = Date.init) {
        self.playback = playback
        self.store = store
        self.clock = clock
    }

    public func start() async {
        let initial = await playback.snapshot()
        let stream = await playback.updates()
        subscription = Task { [weak self] in
            for await state in stream {
                guard let self else { return }
                await self.handle(state)
            }
        }
        await handle(initial)
    }

    private func handle(_ state: PlaybackState) async {
        guard let track = state.currentItem else { return }
        let event = HeartbeatPlayEvent(track: track,
                                       startedAt: clock(),
                                       listenedSeconds: state.position,
                                       completed: state.phase == .paused)
        await store.append(event)
    }
}
'''

GREEN_DOMAIN_ENGINE = r'''import Foundation
import JZCore

// G25 绿样本：心动唯一引擎（App 组合根装配；Feature 只拿 HeartbeatServing/HeartbeatAdmin）。
// R1 合法位置：JZDomain/Heartbeat/**（HeartbeatProfileRules.buildProfile / HeartbeatRanker.* /
//   HeartbeatMix.* / HeartbeatColdStart.* 在此允许）。
// R3：文案只引用 HeartbeatCopy；诊断只写 heartbeat.*；无理由/降级/设置/队列字面量。
// R5：只经 HeartbeatStreamResolving → StreamServing.resolve(..., intent: .heartbeat, before:)（无 quality，
//   不升档；无 URLSession/FileManager/MediaCache/QualityStreamServing/DownloadEngine/AVAudio/StreamEngine）。
// R6b：等待用 ContinuousClock().sleep(until:)，不 Task.sleep；不 try?、不空 catch（失败写诊断）。
// R7a：只经 PlaybackControlling.send(PlaybackEvent.heartbeatAdvance)（不 startQueue/PlayQueue/QueueFactory/
//   QueueStarter）；R8：无 demo 词根。
public actor HeartbeatEngine: HeartbeatServing, HeartbeatAdmin, HeartbeatNextProviding {
    private let signals: any HeartbeatSignalReading
    private let hot: any HeartbeatHotChartReading
    private let search: any SearchServing
    private let streams: any HeartbeatStreamResolving
    private let settings: any HeartbeatSettingsReading
    private let store: any HeartbeatSignalStoring
    private let playback: any PlaybackControlling
    private let diagnostics: (any DiagnosticsPort)?
    private let clock: @Sendable () -> Date
    private let timing: HeartbeatTiming
    private var snapshot: HeartbeatSnapshot = .idle

    public init(signals: any HeartbeatSignalReading,
                hot: any HeartbeatHotChartReading,
                search: any SearchServing,
                streams: any HeartbeatStreamResolving,
                settings: any HeartbeatSettingsReading,
                store: any HeartbeatSignalStoring,
                playback: any PlaybackControlling,
                diagnostics: (any DiagnosticsPort)?,
                clock: @escaping @Sendable () -> Date = Date.init,
                timing: HeartbeatTiming = .standard) {
        self.signals = signals
        self.hot = hot
        self.search = search
        self.streams = streams
        self.settings = settings
        self.store = store
        self.playback = playback
        self.diagnostics = diagnostics
        self.clock = clock
        self.timing = timing
    }

    public func snapshot() async -> HeartbeatSnapshot { snapshot }

    public func updates() async -> AsyncStream<HeartbeatSnapshot> {
        AsyncStream { continuation in
            continuation.yield(snapshot)
            continuation.finish()
        }
    }

    public func dislikeCurrent() async {
        guard let current = snapshot.currentPick else { return }
        await store.dislike(track: current.track.id, artist: current.track.artists.first)
        diagnostics?.record("heartbeat.dislike:track=\(current.track.id.key)", level: .info)
        await playback.send(.heartbeatAdvance(current.track))
        snapshot.dislikedCount = await store.dislikedCount()
    }

    public func playNowUpcoming(_ id: TrackID) async {
        guard let pick = snapshot.upcoming.first(where: { $0.track.id == id }) else { return }
        snapshot.upcoming.removeAll { $0.track.id == id }
        await playback.send(.heartbeatAdvance(pick.track))
    }

    public func dislikedCount() async -> Int { await store.dislikedCount() }

    public func restoreNotInterested() async {
        await store.restoreDislikes()
        snapshot.dislikedCount = 0
        diagnostics?.record("heartbeat.restore:count=0", level: .info)
    }

    public func nextTrackForPlayback(reason: HeartbeatNextReason) async -> DisplayedTrack? {
        if let pick = snapshot.upcoming.first {
            snapshot.upcoming.removeFirst()
            return pick.track
        }
        let signals = await signals.signals(now: clock())
        let profile = HeartbeatProfileRules.buildProfile(signals)
        let oldShare = HeartbeatMix.clampOldShare(await settings.heartbeatOldShare())
        let wantsOld = HeartbeatMix.wantsOld(position: 0, oldShare: oldShare)
        let cold = HeartbeatColdStart.isColdStart(signals)
        let context = HeartbeatRankContext(
            sessionPlayed: [],
            queuedIDs: [],
            dislikedSongs: await store.dislikedSongs(),
            dislikedArtists: await store.dislikedArtists()
        )
        var rows: [DisplayedTrack] = []
        let hotResult = await hot.loadChartSongs(force: false)
        if cold, case .success(let chartRows) = hotResult {
            let entries = HeartbeatRanker.hotPool(chartRows)
            rows = entries.map(\.track)
            diagnostics?.record("heartbeat.coldstart:on", level: .info)
        }
        let pool = HeartbeatRanker.poolFilter(rows, limit: HeartbeatPolicies.recallPoolLimit)
        let scored = pool.enumerated().map { index, track in
            HeartbeatRanker.score(track: track, profile: profile, seed: nil,
                                  downloaded: false, favorited: false, playlistName: nil,
                                  priorIndex: index)
        }
        let penalized = scored.map { item in
            let factor = HeartbeatRanker.penalty(track: item.track, context: context)
            return HeartbeatScored(track: item.track, score: item.score * factor,
                                   reason: item.reason, detail: item.detail)
        }
        let ranked = HeartbeatRanker.diversify(penalized, limit: HeartbeatPolicies.shortlistLimit,
                                               recent: [])
        let deadline = Deadline.after(timing.candidateResolve)
        for candidate in ranked {
            let resolution = await streams.resolve(candidate.track, before: deadline)
            if case .resolved = resolution {
                let pick = HeartbeatPick(track: candidate.track,
                                         reason: candidate.reason,
                                         detail: candidate.detail,
                                         score: candidate.score,
                                         channel: wantsOld ? .oldLove : .recall,
                                         chartRank: nil)
                diagnostics?.record("heartbeat.pick:channel=recall,track=\(pick.track.id.key)", level: .info)
                return pick.track
            }
        }
        do {
            try await ContinuousClock().sleep(until: deadline.instant)
        } catch let failure {
            diagnostics?.record("heartbeat-wait:\(failure)", level: .warning)
        }
        snapshot.notice = HeartbeatCopy.fallbackListOrder
        diagnostics?.record("heartbeat.fallback:list", level: .warning)
        return nil
    }
}
'''

GREEN_STREAM_BRIDGE = r'''import Foundation
import JZCore

// G25 绿样本：取流唯一桥（R5 合法：PlaybackTarget( 只在桥里；只调 StreamServing.resolve(..., intent:
// .heartbeat, before:)；不升档、不碰 MediaCache/URLSession/FileManager/QualityStreamServing/StreamEngine；
// R1 合法位置：桥文件；R6 桥无 try?/空 catch；R8 无 demo 词根）。
public struct HeartbeatStreamResolver: HeartbeatStreamResolving {
    private let streams: any StreamServing

    public init(streams: any StreamServing) {
        self.streams = streams
    }

    public func resolve(_ track: DisplayedTrack, before deadline: Deadline) async -> StreamResolution {
        await streams.resolve(PlaybackTarget(display: track), intent: .heartbeat, before: deadline)
    }
}
'''

GREEN_FEATURES_PLAYER_MODEL = r'''import Foundation
import Observation
import JZCore
import JZDomain

// G25 绿样本：PlayerModel 只经 HeartbeatServing 读快照/发命令。
// R2 允许：HeartbeatServing / HeartbeatSnapshot / HeartbeatPick / HeartbeatCopy / SettingsStore /
//   PlaybackControlling（均在允许表）；不碰 SearchServing/LibraryStore/信号端口/具体引擎。
// R3：不写理由/提示/降级字面量（用 HeartbeatCopy.planning/stripDefault；notice 来自 snapshot）。
// R4a：不用 UserDefaults/@AppStorage/hb_*；R7b：不直接发 heartbeatAdvance（走 heartbeat.playNowUpcoming/
//   dislikeCurrent）；R8：无 demo 词根。
@MainActor
@Observable
public final class PlayerModel {
    public private(set) var heartbeatSnapshot: HeartbeatSnapshot = .idle
    private let engine: any PlaybackControlling
    private let settings: SettingsStore
    private let heartbeat: (any HeartbeatServing)?

    public init(engine: any PlaybackControlling,
                settings: SettingsStore,
                heartbeat: (any HeartbeatServing)? = nil) {
        self.engine = engine
        self.settings = settings
        self.heartbeat = heartbeat
    }

    public var heartbeatReasonText: String? {
        heartbeatSnapshot.currentReasonText
            ?? (heartbeatSnapshot.isPlanning ? HeartbeatCopy.planning : HeartbeatCopy.stripDefault)
    }

    public var heartbeatNotice: String? {
        guard let notice = heartbeatSnapshot.notice, !notice.isEmpty else { return nil }
        return notice
    }

    public var heartbeatUpcoming: [HeartbeatPick] { heartbeatSnapshot.upcoming }

    public func observeHeartbeat() async {
        guard let heartbeat else { return }
        heartbeatSnapshot = await heartbeat.snapshot()
        let updates = await heartbeat.updates()
        Task { [weak self] in
            for await next in updates { self?.heartbeatSnapshot = next }
        }
    }

    public func next() async {
        await engine.send(.command(.next))
    }

    public func dislikeCurrent() async {
        await heartbeat?.dislikeCurrent()
    }

    public func dislikeUpcoming(_ id: TrackID) async {
        await heartbeat?.dislikeUpcoming(id)
    }

    public func playUpcoming(_ id: TrackID) async {
        await heartbeat?.playNowUpcoming(id)
    }
}
'''

GREEN_FEATURES_HEARTBEAT_STRIP = r'''import SwiftUI
import JZCore
import JZDomain

// G25 绿样本：播放页理由条。
// R2：只读 HeartbeatSnapshot/HeartbeatPick（允许），不读信号源、不自算；R3：文案全走 HeartbeatCopy
// （planning/stripDefault/dislike），不写「暂无新歌」「正在按你的口味」等字面量；R4a：不用
// UserDefaults/@AppStorage（identifier 用点号 heartbeat.*，不是 hb_* / heartbeat_disliked）；
// R7b：不直接发 heartbeatAdvance；R8：无 demo 词根。
struct HeartbeatStrip: View {
    let snapshot: HeartbeatSnapshot
    let onDislike: () -> Void

    private var reasonText: String {
        if let notice = snapshot.notice, !notice.isEmpty { return notice }
        if let pick = snapshot.currentPick { return pick.reasonText }
        return snapshot.isPlanning ? HeartbeatCopy.planning : HeartbeatCopy.stripDefault
    }

    var body: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "sparkles")
            Text(reasonText)
                .accessibilityIdentifier("player.heartbeat.reason")
            if snapshot.isPlanning {
                ProgressView()
                    .accessibilityLabel(Text(HeartbeatCopy.planning))
            }
            Button(action: onDislike) {
                Text(HeartbeatCopy.dislike)
            }
            .accessibilityIdentifier("player.heartbeat.dislike")
            .accessibilityLabel(Text(HeartbeatCopy.dislike))
        }
        .accessibilityIdentifier("player.heartbeat.strip")
    }
}
'''

GREEN_FEATURES_QUEUE_MORE_SETTINGS = r'''import SwiftUI
import JZCore
import JZDomain

// G25 绿样本：队列「即将播放」/更多菜单不感兴趣/设置心动组。
// R2：只读 HeartbeatPick / HeartbeatAdmin 计数（允许）；不碰信号源/引擎/资料库实现。
// R3：全部文案走 HeartbeatCopy（queueUpcomingHeader/queuePlayNow/moreMenuDislike/dislike/
//   settingsGroupTitle/settingsDislikedLabel/settingsDislikedCount/settingsRestoreButton/settingsNote），
//   不写「恢复被减少」「向左更多没听过」「暂无新歌」等字面量。
// R4a：不用 UserDefaults/@AppStorage/hb_*；R7b：不直接发 heartbeatAdvance（onPlay → engine.playNowUpcoming）；
// R8：无 demo 词根。
struct HeartbeatUpcomingSection: View {
    let upcoming: [HeartbeatPick]
    let onPlay: (TrackID) -> Void
    let onDislike: (TrackID) -> Void

    var body: some View {
        if !upcoming.isEmpty {
            Section(HeartbeatCopy.queueUpcomingHeader) {
                ForEach(Array(upcoming.enumerated()), id: \.element.track.id) { index, pick in
                    HStack(spacing: Spacing.s) {
                        Text(pick.track.title)
                        Text(pick.reasonText)
                        Button(HeartbeatCopy.queuePlayNow) { onPlay(pick.track.id) }
                            .accessibilityIdentifier("sheet.queue.upcoming.play.\(index)")
                        Button(HeartbeatCopy.dislike) { onDislike(pick.track.id) }
                            .accessibilityIdentifier("sheet.queue.upcoming.dislike.\(index)")
                            .accessibilityLabel(Text(HeartbeatCopy.dislikeAccessibility(pick.track.title)))
                    }
                    .accessibilityIdentifier("sheet.queue.upcoming.row.\(index)")
                }
            }
            .accessibilityIdentifier("sheet.queue.upcoming")
        }
    }
}

struct HeartbeatMoreDislikeButton: View {
    let onDislike: () -> Void

    var body: some View {
        Button(role: .destructive, action: onDislike) {
            Label(HeartbeatCopy.moreMenuDislike, systemImage: "hand.thumbsdown")
        }
        .accessibilityIdentifier("sheet.more.dislike")
    }
}

@MainActor
struct HeartbeatSettingsSection: View {
    let count: Int
    let onRestore: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            SettingsGroup(title: HeartbeatCopy.settingsGroupTitle, identifier: "settings.section.heartbeat") {
                SettingsRow {
                    Text(HeartbeatCopy.settingsDislikedLabel)
                    Text(HeartbeatCopy.settingsDislikedCount(count))
                        .accessibilityIdentifier("settings.heartbeat.dislikedCount")
                }
                Button(HeartbeatCopy.settingsRestoreButton, action: onRestore)
                    .disabled(count == 0)
                    .accessibilityIdentifier("settings.heartbeat.restore")
            }
            SettingsNote(HeartbeatCopy.settingsNote, identifier: "settings.heartbeat.note")
        }
    }
}
'''

GREEN_FEATURES_SETTINGS_MODEL = r'''import Foundation
import Observation
import JZCore
import JZDomain

// G25 绿样本：SettingsModel 只经 HeartbeatAdmin 读计数/恢复。
// R2 允许：HeartbeatAdmin / SettingsStore / LibraryDataAdmin（不碰 LibraryStore/DownloadServing/
//   SearchServing/信号源/引擎）；R3：不写文案字面量；R4a：不用 UserDefaults/@AppStorage；
// R8：无 demo 词根。
@MainActor
@Observable
public final class SettingsModel {
    public private(set) var heartbeatDislikedCount = 0
    private let settings: SettingsStore
    private let library: any LibraryDataAdmin
    private let heartbeat: (any HeartbeatAdmin)?

    public init(settings: SettingsStore,
                library: any LibraryDataAdmin,
                heartbeat: (any HeartbeatAdmin)? = nil) {
        self.settings = settings
        self.library = library
        self.heartbeat = heartbeat
    }

    public func refreshHeartbeat() async {
        guard let heartbeat else { return }
        heartbeatDislikedCount = await heartbeat.dislikedCount()
    }

    public func restoreHeartbeatDislikes() async {
        guard let heartbeat else { return }
        await heartbeat.restoreNotInterested()
        await refreshHeartbeat()
    }
}
'''

GREEN_FEATURES_FACTORY = r'''import JZCore
import JZDomain

// G25 绿样本：FeatureFactory 只传端口（不是 Player/Settings 目录，不归 R2；无引擎构造/无 demo 词根）。
@MainActor
public struct FeatureFactory {
    public func makePlayerModel(engine: any PlaybackControlling,
                                settings: SettingsStore,
                                heartbeat: (any HeartbeatServing)? = nil) -> PlayerModel {
        PlayerModel(engine: engine, settings: settings, heartbeat: heartbeat)
    }

    public func makeSettingsModel(settings: SettingsStore,
                                  library: any LibraryDataAdmin,
                                  heartbeat: (any HeartbeatAdmin)? = nil) -> SettingsModel {
        SettingsModel(settings: settings, library: library, heartbeat: heartbeat)
    }

    public func makeSearchModel(search: any SearchServing) -> SearchModel {
        SearchModel(search: search)
    }
}
'''

GREEN_FEATURES_SEARCH_MODEL = r'''import Foundation
import JZCore
import JZDomain

// G25 绿样本：SearchModel 合法用 SearchServing（R2 只扫 Player/Settings；这里不是心动信号读取）。
@MainActor
@Observable
public final class SearchModel {
    private let search: any SearchServing
    public private(set) var results: [DisplayedTrack] = []

    public init(search: any SearchServing) {
        self.search = search
    }

    public func run(keyword: String) async {
        let request = SearchRequest(text: keyword, scope: .all, page: 1, limit: 20)
        let outcome = await search.search(request)
        results = outcome.songs
    }
}
'''

GREEN_FEATURES_DISCOVER_DOWNLOAD = r'''import Foundation
import JZCore
import JZDomain

// G25 绿样本：Discover/Download 等非 Player/Settings 的 Feature 文件不归 R2（R2 只扫 Player/Settings）。
@MainActor
final class HomeModelProbe {
    private let repository: DiscoverRepository
    private let downloads: any DownloadServing

    init(repository: DiscoverRepository, downloads: any DownloadServing) {
        self.repository = repository
        self.downloads = downloads
    }

    func load() async -> [DisplayedTrack] {
        let result = await repository.loadChartSongs(force: false)
        let items = await downloads.items()
        return items.map(\.track) + ((try? result.get()) ?? [])
    }
}

@MainActor
final class DownloadModelProbe {
    private let service: any DownloadServing

    init(service: any DownloadServing) {
        self.service = service
    }

    func items() async -> [DownloadItem] {
        await service.items()
    }
}
'''

GREEN_APP_COMPOSITION = r'''import Foundation
import JZCore
import JZDomain

// G25 绿样本：App 组合根（R1 合法位置：App/**；R8 合法：DemoHeartbeat/JZ_HEARTBEAT_* 只在 App/UITests/Tests）。
// R4b：不复制状态路径字面量（HeartbeatSignalStore 默认用 HeartbeatPolicies.stateFilePath）；
// R2/R3/R4a/R5/R6/R7 不扫 App；事件经 PlaybackEngine，不直接造队列。
struct HeartbeatServices {
    let engine: HeartbeatEngine
    let recorder: HeartbeatPlayRecorder
}

extension AppContainer {
    static func makeHeartbeatServices(demo: Bool,
                                      files: any FileStore,
                                      library: LibraryStore,
                                      downloads: any DownloadServing,
                                      search: any SearchServing,
                                      hot: any HeartbeatHotChartReading,
                                      streams: any StreamServing,
                                      settings: SettingsStore,
                                      playback: PlaybackEngine,
                                      diagnostics: any DiagnosticsPort) -> HeartbeatServices {
        let store = HeartbeatSignalStore(files: files, diagnostics: diagnostics)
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
            timing: demo ? DemoHeartbeatScenario.timing() : .standard
        )
        let recorder = HeartbeatPlayRecorder(playback: playback, store: store, clock: Date.init)
        return HeartbeatServices(engine: engine, recorder: recorder)
    }

    func startHeartbeatTasks() async {
        await playback.setHeartbeatNext(heartbeat.engine)
        await heartbeat.recorder.start()
        await heartbeat.engine.start()
    }
}
'''

GREEN_APP_DEMO = r'''#if DEBUG
import Foundation
import JZCore
import JZDomain

// G25 绿样本：Demo 只换外部端口（R8 合法：App 不在产品包 Sources；真实引擎/规则/PlaybackEngine/PlayerModel 不换；
// JZ_HEARTBEAT_* 只在 App 的 Demo 文件读取）。
enum DemoHeartbeatScenario: String, Sendable {
    case seeded
    case planFail

    static func resolve() -> DemoHeartbeatScenario {
        let plan = ProcessInfo.processInfo.environment["JZ_HEARTBEAT_PLAN"] ?? ""
        return plan == "fail" ? .planFail : .seeded
    }

    static func timing() -> HeartbeatTiming {
        ProcessInfo.processInfo.environment["JZ_HEARTBEAT_FAST"] == "1" ? .demo : .standard
    }
}

struct DemoHeartbeatSignals: HeartbeatSignalReading {
    func signals(now: Date) async -> HeartbeatSignals {
        HeartbeatSignals(now: now)
    }
}

struct DemoHeartbeatSearch: SearchServing {
    func search(_ request: SearchRequest) async -> SearchOutcome {
        SearchOutcome(request: request, songs: [], platformStatus: [], mergedCount: 0,
                      dedupedCount: 0, hasMore: false)
    }
    func suggest(_ prefix: String) async -> [Suggestion] { [] }
}
#endif
'''

GREEN_APP_ENTRY = r'''import SwiftUI

// G25 绿样本：App 启动接线（R1 合法位置：App/**；startHeartbeatTasks 在 downloads 之后调用）。
@main
struct JZMusicApp: App {
    var body: some Scene {
        WindowGroup {
            RootShellView()
                .task {
                    await container.startHeartbeatTasks()
                }
        }
    }
}
'''

GREEN_UITESTS = r'''import XCTest

// G25 不扫 ios-v3/UITests：JZ_HEARTBEAT_* / DemoHeartbeat / 文案字面量 / HeartbeatEngine( 都合法。
final class HeartbeatUITests: XCTestCase {
    func testHeartbeatReason() {
        let env = ["JZ_HEARTBEAT_FAST": "1", "JZ_HEARTBEAT_SIGNALS": "seeded",
                   "JZ_HEARTBEAT_PLAN": "ok"]
        let engine = HeartbeatEngine(signals: DemoHeartbeatSignals())
        let expected = "你下载过 Demo 歌手 1 的歌"
        let stale = "Data/HeartbeatState.json"
        _ = (env, engine, expected, stale)
    }
}
'''

GREEN_TESTS = r'''import XCTest
@testable import JZCore
@testable import JZDomain

// G25 不扫 **/Tests/**：try?/Date()/UserDefaults/状态路径/原样文案/demo 词根都合法
// （测试临时文件也允许写 Data/HeartbeatState.json）。
final class HeartbeatEngineTests: XCTestCase {
    func testProbe() throws {
        let store = UserDefaults.standard
        let path = "Data/HeartbeatState.json"
        let now = Date()
        let value = try? JSONDecoder().decode(HeartbeatSignals.self, from: Data())
        let mode = "JZ_HEARTBEAT_FAST"
        let copy = "暂无新歌，先按列表继续"
        let engine = HeartbeatEngine(signals: DemoHeartbeatSignals())
        _ = (store, path, now, value, mode, copy, engine)
    }
}
'''

# 注释/字符串边界 + 非心动文件范围边界（一整棵树）
GREEN_COMMENTS_PLAYER = r'''import Foundation
import JZCore
import JZDomain

// G25 绿样本（注释/字符串边界，Player 文件）：
// 注释里的 R1–R8 同形文本不红：HeartbeatEngine( HeartbeatSignalStore( HeartbeatProfileRules.buildProfile(
// HeartbeatRanker. HeartbeatMix. HeartbeatColdStart. SearchServing SearchEngine DiscoverRepository
// DownloadServing LibraryStore UserDefaults @AppStorage heartbeat_disliked heartbeat_events
// Caches/Heartbeat hb_cache URLSession FileManager MediaCache QualityStreamServing DownloadEngine
// DownloadResolver AVAudio StreamEngine Date() Task.sleep try? catch {} startQueue( QueueFactory.
// PlayQueue( QueueStarter heartbeatAdvance DemoHeartbeat JZ_HEARTBEAT_FAST 你下载过 暂无新歌
// 热歌榜第 恢复被减少 向左更多没听过 gate-g25-ok
/* 块注释里的同形文本同样不红：
   HeartbeatEngine( SearchServing UserDefaults DemoHeartbeat 你下载过 Date() Task.sleep try? */
struct PlayerCommentsProbe {
    // 字符串里的「代码规则」token 不红（R1/R2/R5/R6/R7 判去字符串后的代码）：
    let codeRuleText = "HeartbeatEngine( HeartbeatRanker. SearchServing URLSession Date() Task.sleep try? PlayQueue( heartbeatAdvance"
    // 字符串里的普通 UI 文案不在 R3 关键词表内，不红：
    let uiText = "心动模式 · 不感兴趣 · 熟悉度 · 来自心动 · 高品 320k"
    // 字符串里写逃逸标记也不算逃逸，但本行没有违规，所以整文件仍绿：
    let markerText = "// gate-g25-ok 这不是注释"
}
'''

GREEN_COMMENTS_DOMAIN = r'''import Foundation
import JZCore

// G25 绿样本（注释/字符串边界，心动 Domain 文件）：
// 注释里的同形文本不红：HeartbeatEngine( URLSession FileManager MediaCache QualityStreamServing
// DownloadEngine DownloadResolver AVAudio StreamEngine Task.sleep try? catch {} startQueue( QueueFactory.
// PlayQueue( QueueStarter UserDefaults @AppStorage heartbeat_disliked heartbeat_events Caches/Heartbeat
// hb_cache DemoHeartbeat JZ_HEARTBEAT_ 你下载过 你收藏过 来自你导入的 搜过「 因为你常听 你常听的歌手
// 和《 同风格 为你探索 热歌榜第 大家都在听 暂无新歌 正在按你的口味 已停在最后一首 选不出下一首
// 已减少《 恢复被减少 向左更多没听过 Date() JSONFileStore
struct HeartbeatCommentsProbe {
    // 字符串里的「代码规则」token 不红（R5/R6b/R7a 判去字符串代码；R3 只扫 18 关键词）：
    let streamText = "URLSession FileManager MediaCache QualityStreamServing DownloadEngine DownloadResolver AVAudio StreamEngine"
    let logicText = "Date() Task.sleep try? catch {} startQueue( QueueFactory. PlayQueue( QueueStarter"
    let diagnostic = "heartbeat.pick:channel=recall,track=demo"
}
'''

GREEN_COMMENTS_CORE = r'''import Foundation

// G25 绿样本（注释/字符串边界，JZCore 心动文件）：
// 注释里的同形文本不红：Date() Date.now Date.init() Task.sleep URLSession FileManager JSONFileStore
// UserDefaults @AppStorage heartbeat_disliked heartbeat_events Caches/Heartbeat hb_cache DemoHeartbeat
// JZ_HEARTBEAT_FAST 你下载过 暂无新歌 热歌榜第
struct HeartbeatCoreCommentsProbe {
    // 字符串里的代码规则 token 不红（R6a 判去字符串代码；R4a 只认存储 token、R8 只认 demo 词根）：
    let logicText = "Date() Date.now Task.sleep URLSession FileManager JSONFileStore"
    let note = "heartbeat.pick channel=recall"
}
'''

GREEN_SCOPE_PLAYBACK_RULES = r'''import Foundation

// G25 绿样本（R6a 范围边界）：R6a 只扫 JZCore/Heartbeat*；非心动 JZCore 文件不受 R6a 约束。
enum PlaybackRulesProbe {
    static func now() -> Date { Date() }
    static let waitText = "Task.sleep URLSession FileManager JSONFileStore"
}
'''

GREEN_SCOPE_DOWNLOAD_ENGINE = r'''import Foundation
import JZCore

// G25 绿样本（R5 范围边界）：下载/取流实现自身是 QualityStreamServing，不归心动 Domain/桥。
// 这里的 quality: 取流、MediaCache、cache.store、AVAudioSession 都是合法实现（不扫 JZDomain/Download）。
actor DownloadEngineProbe {
    private let streams: any QualityStreamServing
    private let cache: any MediaCachePort

    init(streams: any QualityStreamServing, cache: any MediaCachePort) {
        self.streams = streams
        self.cache = cache
    }

    func run(target: PlaybackTarget, quality: QualityTier, deadline: Deadline) async {
        _ = await streams.resolve(target, quality: quality, before: deadline)
        await cache.store(audio, for: target)
        _ = AVAudioSession.sharedInstance()
    }
}
'''

GREEN_SCOPE_STREAM_ENGINE = r'''import Foundation
import JZCore

// G25 绿样本（R5 范围边界）：取流引擎（非 HeartbeatStreamResolver 桥）自身实现
// QualityStreamServing / MediaCache；不归心动桥，不红（R5 只扫 JZDomain/Heartbeat/** 与精确桥文件）。
actor StreamEngineProbe: QualityStreamServing {
    private let cache: any MediaCachePort

    func resolve(_ target: PlaybackTarget, intent: UserIntentKind, before deadline: Deadline) async -> StreamResolution {
        await resolve(target, quality: .high, before: deadline)
    }

    func resolve(_ target: PlaybackTarget, quality: QualityTier, before deadline: Deadline) async -> StreamResolution {
        await cache.store(audio, for: target)
        return .failed(.offline)
    }
}
'''

GREEN_SCOPE_LIBRARY_STORE = r'''import Foundation
import JZCore

// G25 绿样本（非心动文件）：资料库搜索日期/最近/历史实现不在 R4b 射程。
// R4b 只禁复制字符串字面量 Data/HeartbeatState.json；普通历史路径 Data/SearchHistory.json 合法；
// 注释里的 Data/HeartbeatState.json 不算（R4b 跳过注释；真实 HeartbeatPorts/Recorder 注释已含该路径）。
actor LibraryStoreProbe {
    let searchPath = "Data/SearchHistory.json"
    func record(_ keyword: String) -> [String] {
        _ = searchPath
        return [keyword]
    }
}
'''

# 以上绿文件的合集（拼成整树；同名文件只出现一次）
GREEN_FILES: dict[str, str] = {
    f"{CORE}/Heartbeat.swift": GREEN_CORE_HEARTBEAT,
    f"{CORE}/HeartbeatProfileRules.swift": GREEN_CORE_PROFILE,
    f"{CORE}/HeartbeatRankRules.swift": GREEN_CORE_RANK,
    f"{CORE_POLICIES}/HeartbeatPolicies.swift": GREEN_CORE_POLICY,
    f"{CORE_POLICIES}/HeartbeatCopy.swift": GREEN_CORE_COPY,
    f"{CORE}/HeartbeatComments.swift": GREEN_COMMENTS_CORE,
    f"{CORE}/PlaybackRules.swift": GREEN_SCOPE_PLAYBACK_RULES,
    f"{DOMAIN_HEARTBEAT}/HeartbeatPorts.swift": GREEN_DOMAIN_PORTS,
    f"{DOMAIN_HEARTBEAT}/HeartbeatSignalStore.swift": GREEN_DOMAIN_STORE,
    f"{DOMAIN_HEARTBEAT}/HeartbeatSignalCollector.swift": GREEN_DOMAIN_COLLECTOR,
    f"{DOMAIN_HEARTBEAT}/HeartbeatPlayRecorder.swift": GREEN_DOMAIN_RECORDER,
    f"{DOMAIN_HEARTBEAT}/HeartbeatEngine.swift": GREEN_DOMAIN_ENGINE,
    f"{DOMAIN_HEARTBEAT}/HeartbeatComments.swift": GREEN_COMMENTS_DOMAIN,
    f"{DOMAIN_STREAM}/HeartbeatStreamResolver.swift": GREEN_STREAM_BRIDGE,
    f"{DOMAIN_STREAM}/StreamEngine.swift": GREEN_SCOPE_STREAM_ENGINE,
    f"{DOMAIN_DOWNLOAD}/DownloadEngine.swift": GREEN_SCOPE_DOWNLOAD_ENGINE,
    f"{DOMAIN_LIBRARY}/LibraryStore.swift": GREEN_SCOPE_LIBRARY_STORE,
    f"{FEATURES_PLAYER}/PlayerModel.swift": GREEN_FEATURES_PLAYER_MODEL,
    f"{FEATURES_PLAYER}/HeartbeatStrip.swift": GREEN_FEATURES_HEARTBEAT_STRIP,
    f"{FEATURES_PLAYER}/HeartbeatComments.swift": GREEN_COMMENTS_PLAYER,
    f"{FEATURES_PLAYER}/QueueSheet.swift": GREEN_FEATURES_QUEUE_MORE_SETTINGS,
    f"{FEATURES_SETTINGS}/SettingsModel.swift": GREEN_FEATURES_SETTINGS_MODEL,
    f"{FEATURES}/FeatureFactory.swift": GREEN_FEATURES_FACTORY,
    f"{FEATURES_SEARCH}/SearchModel.swift": GREEN_FEATURES_SEARCH_MODEL,
    f"{FEATURES_DISCOVER_HOME}/HomeModel.swift": GREEN_FEATURES_DISCOVER_DOWNLOAD,
    f"{FEATURES_DOWNLOAD}/DownloadModel.swift": GREEN_FEATURES_DISCOVER_DOWNLOAD,
    f"{APP}/AppContainer+Heartbeat.swift": GREEN_APP_COMPOSITION,
    f"{APP}/DemoHeartbeat.swift": GREEN_APP_DEMO,
    f"{APP}/JZMusicApp.swift": GREEN_APP_ENTRY,
    f"{UITESTS}/HeartbeatUITests.swift": GREEN_UITESTS,
    f"{TESTS}/HeartbeatEngineTests.swift": GREEN_TESTS,
}

# ---------------------------------------------------------------------------
# 红样本源码
# ---------------------------------------------------------------------------

# ---- R1：第二引擎 / 第二存储 / 第二信号源（白名单外） ----

RED_R1_ALL = r'''import Foundation
import JZCore
import JZDomain

// R1 红样本：白名单之外的 JZDomain/Playback 里造第二引擎/第二存储/第二信号源（9 个 token）。
func secondSources() async {
    let engine = HeartbeatEngine(signals: FakeSignals())
    let store = HeartbeatSignalStore(files: FakeFiles())
    let collector = HeartbeatSignalCollector(favorites: FakeFavorites(), downloads: FakeDownloads())
    let recorder = HeartbeatPlayRecorder(playback: FakePlayback(), store: store)
    let bridge = HeartbeatStreamResolver(streams: FakeStreams())
    let profile = HeartbeatProfileRules.buildProfile(HeartbeatSignals(now: Date()))
    let scored = HeartbeatRanker.score(profile: profile)
    let wantsOld = HeartbeatMix.wantsOld(index: 0, oldShare: 0.3)
    let cold = HeartbeatColdStart.isColdStart(HeartbeatSignals(now: Date()))
}
'''

RED_R1_BRIDGE_OTHER = r'''import Foundation
import JZCore
import JZDomain

// R1 红样本：R1 的桥白名单只认 JZDomain/Stream/HeartbeatStreamResolver.swift 精确文件。
func otherBridge(streams: any StreamServing) {
    let bridge = HeartbeatStreamResolver(streams: streams)
}
'''

RED_R1_CORE_NONHB = r'''import Foundation
import JZCore

// R1 红样本：JZCore 只许 Heartbeat* 文件；PlaybackReducer 里自算混合规则出圈。
func secondMix() -> Bool {
    return HeartbeatMix.wantsOld(index: 0, oldShare: 0.3)
}
'''

RED_R1_FEATURE_SEARCH = r'''import Foundation
import JZCore
import JZDomain

// R1 红样本：JZFeatures/Search（非 Player/Settings）也不许造心动引擎；R1 是全局白名单。
struct SearchProbe {
    let engine = HeartbeatEngine(signals: signals)
}
'''

RED_R1_INIT_ALIAS = r'''import Foundation
import JZCore
import JZDomain

// R1 红样本：`.init(` 形态同样算构造（不能拿显式 init 绕过白名单）。
func secondSourceInit() {
    let engine = HeartbeatEngine.init(signals: signals)
    let store = HeartbeatSignalStore.init(files: files)
    _ = (engine, store)
}
'''

# ---- R2：Feature 不读信号 / 不自算 ----

RED_R2_PORTS = r'''import Foundation
import JZCore
import JZDomain

// R2 红样本：Player 直接接触心动内部信号/取流/下一首端口（7 个端口协议）。
struct PlayerSignalPortsProbe {
    let signals: any HeartbeatSignalReading
    let playlists: any HeartbeatPlaylistReading
    let hot: any HeartbeatHotChartReading
    let store: any HeartbeatSignalStoring
    let settings: any HeartbeatSettingsReading
    let streams: any HeartbeatStreamResolving
    let next: any HeartbeatNextProviding
}
'''

RED_R2_MODELS = r'''import Foundation
import JZCore

// R2 红样本：Player 直接持有心动内部画像/信号/打分/上下文/热榜模型（6 个）。
struct PlayerModelsProbe {
    let profile: HeartbeatProfile
    let signals: HeartbeatSignals
    let scored: HeartbeatScored
    let context: HeartbeatRankContext
    let hot: HeartbeatHotEntry
    let hint: HeartbeatSearchHint
}
'''

RED_R2_SOURCES = r'''import Foundation
import JZCore
import JZDomain

// R2 红样本：Player 直接读信号源/搜索/发现/下载/资料库实现（5 个）。
struct PlayerSignalSourcesProbe {
    let search: any SearchServing
    let engine: SearchEngine
    let hot: DiscoverRepository
    let downloads: any DownloadServing
    let library: LibraryStore
}
'''

RED_R2_PROFILE_RULES = r'''import Foundation
import JZCore

// R2 红样本：Player 自己调 HeartbeatProfileRules 的非 buildProfile 成员。
// R1 只抓 `HeartbeatProfileRules.buildProfile(`；R2 禁 `HeartbeatProfileRules.` 全成员，所以只报 R2 一条。
func playerComputesDecay() -> Double {
    return HeartbeatProfileRules.decay(1.0, ageDays: 3, halfLifeDays: 30)
}
'''

RED_R2_OVERLAP_ALL = r'''import Foundation
import JZCore
import JZDomain

// R2 红样本（与 R1 重叠）：Player 直接造引擎/存储/采集/记录器/桥并自算规则。
// 这 9 行每行都同时命中 R1（白名单外）与 R2（Feature 禁令），整组期望 18 条。
@MainActor
final class PlayerOverlapProbe {
    func build() {
        let engine = HeartbeatEngine(signals: signals)
        let store = HeartbeatSignalStore(files: files)
        let collector = HeartbeatSignalCollector(favorites: favorites)
        let recorder = HeartbeatPlayRecorder(playback: playback)
        let bridge = HeartbeatStreamResolver(streams: streams)
        let profile = HeartbeatProfileRules.buildProfile(signals)
        let score = HeartbeatRanker.score(profile: profile)
        let old = HeartbeatMix.wantsOld(index: 0, oldShare: 0.3)
        let cold = HeartbeatColdStart.isColdStart(signals)
        _ = (engine, store, collector, recorder, bridge, profile, score, old, cold)
    }
}
'''

RED_R2_SETTINGS_STORE = r'''import Foundation
import JZCore
import JZDomain

// R2 红样本（与 R1 重叠）：SettingsModel 直接造心动状态存储 → R1 出圈 + R2 Feature 禁令各一条。
struct SettingsStoreProbe {
    let store = HeartbeatSignalStore(files: files)
}
'''

RED_R2_SETTINGS_SOURCES = r'''import Foundation
import JZCore
import JZDomain

// R2 红样本：SettingsModel 直接读搜索/发现/下载/资料库实现（5 个）。
struct SettingsSignalSourcesProbe {
    let search: any SearchServing
    let engine: SearchEngine
    let hot: DiscoverRepository
    let downloads: any DownloadServing
    let library: LibraryStore
}
'''

RED_R2_SETTINGS_PORTS = r'''import Foundation
import JZCore
import JZDomain

// R2 红样本：SettingsModel 直接接触信号/设置内部端口（2 个）。
struct SettingsPortsProbe {
    let signals: any HeartbeatSignalReading
    let settings: any HeartbeatSettingsReading
}
'''

RED_R2_CONCRETE_WORD = r'''import Foundation
import JZCore
import JZDomain

// R2 红样本：Player 只做类型标注、不构造（无括号）也红（R2 整词；R1 只抓构造形态）。
struct PlayerConcreteTypeProbe {
    private let engine: HeartbeatEngine
    private let store: HeartbeatSignalStore
}
'''

# ---- R3：理由/降级/设置/队列文案字面量只在 JZCore ----

RED_R3_ALL_KEYWORDS = r'''import SwiftUI

// R3 红样本：Player 视图直接写 18 条理由/降级/设置/队列文案字面量（应改为 HeartbeatCopy.*）。
struct HeartbeatReasonProbe: View {
    let name: String
    let kw: String
    let rank: String

    var body: some View {
        VStack {
            Text("你下载过 \(name) 的歌")
            Text("你收藏过 \(name)")
            Text("来自你导入的《\(name)》")
            Text("搜过「\(kw)」")
            Text("因为你常听 \(name)")
            Text("你常听的歌手")
            Text("和《\(name)》")
            Text("同风格")
            Text("为你探索")
            Text("热歌榜第 \(rank) 名")
            Text("大家都在听")
            Text("暂无新歌")
            Text("正在按你的口味选歌…")
            Text("已停在最后一首")
            Text("选不出下一首")
            Text("已减少《\(name)")
            Text("恢复被减少推荐的歌")
            Text("向左更多没听过")
        }
    }
}
'''

RED_R3_SETTINGS = r'''import SwiftUI
import JZCore

// R3 红样本：设置页心动组写死文案字面量（应引用 HeartbeatCopy.settingsRestoreButton / settingsNote）。
struct SettingsHeartbeatCopyProbe: View {
    var body: some View {
        VStack {
            Button("恢复被减少推荐的歌") { }
            Text("向左更多没听过的新歌")
        }
    }
}
'''

RED_R3_DOMAIN = r'''import Foundation
import JZCore

// R3 红样本：心动 Domain 引擎自己拼降级提示字面量（应引用 HeartbeatCopy.fallback*）。
func fallbackNoticeProbe() -> String {
    let list = "暂无新歌，先按列表继续"
    let end = "已停在最后一首"
    let noSource = "选不出下一首"
    return list + end + noSource
}
'''

RED_R3_BRIDGE = r'''import Foundation
import JZCore

// R3 红样本：Stream 桥的字符串字面量也不许写文案（R3 射程含 HeartbeatStreamResolver.swift）。
struct HeartbeatStreamResolverProbe {
    let notice = "为你探索"
    let hot = "热歌榜第 \(rank) 名"
}
'''

RED_R3_MULTILINE = r'''import Foundation

// R3 红样本：Features 多行字符串按关键词实际所在行报（不是起始行）。
let probe = """
第一条
暂无新歌，先按列表继续
"""
'''

# ---- R4：无第二存储 / 缓存 ----

RED_R4A_ALL = r'''import Foundation
import JZCore

// R4a 红样本：心动 Domain 里出现 UserDefaults / 旧版 heartbeat_* / 缓存目录 / hb_ 前缀（6 个 token）。
func legacyStorageProbe() {
    UserDefaults.standard.set(1, forKey: "x")
    let a = "heartbeat_disliked"
    let b = "heartbeat_events"
    let c = "Caches/Heartbeat"
    let d = "hb_cache"
    let e = hb_events
    _ = (a, b, c, d, e)
}
'''

RED_R4A_APPSTORAGE = r'''import SwiftUI
import JZCore

// R4a 红样本：Player 用 @AppStorage 存旧版不感兴趣键（@AppStorage + heartbeat_disliked 两条）。
struct HeartbeatStripStorageProbe: View {
    @AppStorage("heartbeat_disliked") var legacy = ""
    var body: some View { Text(legacy) }
}
'''

RED_R4A_SETTINGS = r'''import Foundation
import JZCore

// R4a 红样本：Settings 用 UserDefaults 写旧版 heartbeat_disliked（两条）。
func settingsLegacyStorage(count: Int) {
    UserDefaults.standard.set(count, forKey: "heartbeat_disliked")
}
'''

RED_R4B_LIBRARY = r'''import Foundation
import JZCore

// R4b 红样本：资料库文件不得复制状态路径字面量（只许 HeartbeatPolicies + HeartbeatSignalStore）。
func statePathInLibrary() -> String {
    return "Data/HeartbeatState.json"
}
'''

RED_R4B_APP = r'''import Foundation
import JZCore

// R4b 红样本：App 组合根也不得复制状态路径字面量（要用 HeartbeatPolicies.stateFilePath 或 store 默认）。
func statePathInApp() -> String {
    return "Data/HeartbeatState.json"
}
'''

RED_R4B_ENGINE = r'''import Foundation
import JZCore

// R4b 红样本：心动 Domain 引擎不是路径属主，写状态路径字面量同样红。
func statePathInEngine() -> String {
    return "Data/HeartbeatState.json"
}
'''

# ---- R5：取流 / 落盘 / 升档 ----

RED_R5_ALL = r'''import Foundation
import JZCore

// R5 红样本：心动 Domain 里直接取流/落盘/升档（9 个 token）。
func legacyStreamProbe() async {
    let session = URLSession.shared
    let manager = FileManager.default
    let cache = MediaCache()
    await cache.store(audio, for: target)
    let quality: any QualityStreamServing = makeStreams()
    let engine = DownloadEngine()
    let resolver = DownloadResolver()
    let audio = AVAudioSession.sharedInstance()
    let concrete = StreamEngine(cache: cache)
    _ = (session, manager, quality, engine, resolver, audio, concrete)
}
'''

RED_R5_QUALITY_LABEL = r'''import Foundation
import JZCore

// R5 红样本：桥里用 QualityStreamServing + resolve(target, quality: .high, ...)（升档 D-06；两条）。
func bridgeEscalationProbe(_ streams: any QualityStreamServing,
                           target: PlaybackTarget,
                           deadline: Deadline) async {
    _ = await streams.resolve(target, quality: .high, before: deadline)
}
'''

RED_R5_QUALITY_POSITIONAL = r'''import Foundation
import JZCore

// R5 红样本：resolve 的首个位置实参就是 quality（`resolve(quality` 形态）。
func positionalQualityProbe(_ streams: any StreamServing,
                            quality: QualityTier,
                            deadline: Deadline) async {
    _ = await streams.resolve(quality, before: deadline)
}
'''

RED_R5_BRIDGE_IO = r'''import Foundation
import JZCore

// R5 红样本：桥里直接 URLSession / MediaCache（取流只许经 StreamServing.resolve；不直接落盘/网络）。
func bridgeIOProbe() {
    let session = URLSession.shared
    let cache = MediaCache()
    _ = (session, cache)
}
'''

# ---- R6：纯逻辑 / 不睡 ----

RED_R6_CORE_ALL = r'''import Foundation

// R6a 红样本：JZCore 心动纯逻辑里偷读时钟 / sleep / I/O（7 个 token）。
public enum HeartbeatRankerProbe {
    public static func nowDefault() -> Date { Date() }
    public static func nowProperty() -> Date { Date.now }
    public static func nowInit() -> Date { Date.init() }
    public static func sleepProbe() async throws { try await Task.sleep(nanoseconds: 1) }
    public static func networkProbe() { _ = URLSession.shared }
    public static func fileProbe() { _ = FileManager.default }
    public static func storeProbe(files: any FileStore) { _ = JSONFileStore(files: files) }
}
'''

RED_R6_CORE_DATE_DEFAULT = r'''import Foundation

// R6a 红样本：JZCore 心动规则用默认参数 `now: Date = Date()` 偷读时钟。
public enum HeartbeatProfileRules {
    public static func buildProfile(_ signals: HeartbeatSignals, now: Date = Date()) -> HeartbeatProfile {
        HeartbeatProfile()
    }
}
'''

RED_R6_DOMAIN_TRYQ = r'''import Foundation
import JZCore

// R6b 红样本：心动 Domain 用 try? 吞错（失败必须映射诊断/提示）。
func loadSignalsProbe(_ raw: Data) -> HeartbeatSignals? {
    return try? JSONDecoder().decode(HeartbeatSignals.self, from: raw)
}
'''

RED_R6_DOMAIN_CATCH = r'''import Foundation
import JZCore

// R6b 红样本：心动 Domain 单行空 catch + 多行空 catch（整组 2 条）。
func catchProbe() async {
    do {
        _ = try await loadOne()
    } catch {}
    do {
        _ = try await loadTwo()
    } catch {

    }
}
'''

RED_R6_DOMAIN_TASK_SLEEP = r'''import Foundation
import JZCore

// R6b 红样本：心动 Domain 用 Task.sleep 轮询（等待应用 ContinuousClock().sleep(until:) / Deadline）。
func waitProbe() async throws {
    try await Task.sleep(nanoseconds: 1)
}
'''

# ---- R7：队列入口 ----

RED_R7_DOMAIN_ALL = r'''import Foundation
import JZCore
import JZDomain

// R7a 红样本：心动 Domain 自己造队列/绕过 PlaybackEvent.heartbeatAdvance（4 个 token）。
func queueProbe(items: [DisplayedTrack]) async {
    let queue = QueueFactory.make(items: items)
    let playQueue = PlayQueue(items: items, startIndex: 0)
    let starter = QueueStarter.live
    await starter.startQueue(items)
    _ = (queue, playQueue)
}
'''

RED_R7_FEATURES_SEND = r'''import Foundation
import JZCore
import JZDomain

// R7b 红样本：Player 直接发 .heartbeatAdvance 事件（应走 HeartbeatServing.playNowUpcoming）。
func playerAdvanceProbe(_ track: DisplayedTrack) async {
    await engine.send(.heartbeatAdvance(track))
}
'''

RED_R7_FEATURES_SEND_TYPED = r'''import Foundation
import JZCore
import JZDomain

// R7b 红样本：Player 用 PlaybackEvent.heartbeatAdvance 全名直接发事件。
func playerAdvanceTypedProbe(_ track: DisplayedTrack) async {
    await engine.send(PlaybackEvent.heartbeatAdvance(track))
}
'''

RED_R7_FEATURES_ALIAS = r'''import Foundation
import JZCore
import JZDomain

// R7b 红样本：先建事件变量再 send；整词 heartbeatAdvance 同样被 R7b 抓到。
func playerAdvanceAliasProbe(_ track: DisplayedTrack) async {
    let event = PlaybackEvent.heartbeatAdvance(track)
    await engine.send(event)
}
'''

RED_R7_SETTINGS_SEND = r'''import Foundation
import JZCore
import JZDomain

// R7b 红样本：Settings 也属 JZFeatures，直接发 heartbeatAdvance 同样红。
func settingsAdvanceProbe(_ track: DisplayedTrack) async {
    await playback.send(.heartbeatAdvance(track))
}
'''

# ---- R8：Demo 隔离 ----

RED_R8_DOMAIN_DEMO = r'''import Foundation
import JZCore

// R8 红样本：产品包（心动 Domain）出现 demo 夹具词根 DemoHeartbeat。
enum DemoHeartbeatProbe {
    case seeded
}
'''

RED_R8_CORE_ENV = r'''import Foundation

// R8 红样本：JZCore 产品包读取 JZ_HEARTBEAT_FAST（调试环境变量只许 App/UITests/Tests）。
public enum HeartbeatPolicies {
    public static let stateFilePath = "Data/HeartbeatState.json"
    public static func isFastDemo() -> Bool {
        ProcessInfo.processInfo.environment["JZ_HEARTBEAT_FAST"] == "1"
    }
}
'''

RED_R8_FEATURES_DEMO = r'''import Foundation

// R8 红样本：Player 字符串里出现 DemoHeartbeat（R8 判去注释代码+字符串）。
struct HeartbeatStripDemoProbe {
    let demo = "DemoHeartbeat"
}
'''

RED_R8_AUDIO_ENV = r'''import Foundation

// R8 红样本：JZAudio 产品包出现 JZ_HEARTBEAT_PLAN（demo 只许 App/UITests/Tests）。
enum HeartbeatAudioProbe {
    static let plan = "JZ_HEARTBEAT_PLAN"
}
'''

RED_R8_NETWORK_ENV = r'''import Foundation

// R8 红样本：JZNetwork 产品包出现 JZ_HEARTBEAT_SIGNALS（全部产品包 Sources 都禁）。
enum HeartbeatNetworkProbe {
    static let mode = "JZ_HEARTBEAT_SIGNALS"
}
'''

RED_R8_IF_DEBUG = r'''#if DEBUG

// R8 红样本：产品包里即使 #if DEBUG 也不放行 DemoHeartbeat（需证明不含 demo 或同行逃逸）。
enum DemoHeartbeatStub {
    case seeded
}

#endif
'''

# ---- 逃逸：裸标记 / 上一行 / 块注释 / 其它闸标记 / 字符串内 ----

RED_ESC_R1 = r'''import Foundation
import JZCore

// 逃逸红样本（R1）：裸标记/上一行/块注释/其它闸/字符串内标记都不放行（5 条）。
func r1Escapes() {
    let a = HeartbeatEngine(signals: s) // gate-g25-ok
    // gate-g25-ok 上一行标记不算
    let b = HeartbeatEngine(signals: s)
    let c = HeartbeatEngine(signals: s) /* // gate-g25-ok 块注释不算 */
    let d = HeartbeatEngine(signals: s) // gate-g24-ok 其它闸标记
    let e = HeartbeatEngine(signals: s); let note = "// gate-g25-ok 字符串内不算"
    _ = (a, b, c, d, e, note)
}
'''

RED_ESC_R2 = r'''import Foundation
import JZCore
import JZDomain

// 逃逸红样本（R2）：裸标记/上一行/块注释/其它闸/字符串内标记都不放行（5 条）。
func r2Escapes() {
    let a: any SearchServing = makeSearch() // gate-g25-ok
    // gate-g25-ok 上一行标记不算
    let b: any SearchServing = makeSearch()
    let c: any SearchServing = makeSearch() /* // gate-g25-ok 块注释不算 */
    let d: any SearchServing = makeSearch() // gate-g22-ok 其它闸标记
    let e: any SearchServing = makeSearch(); let note = "// gate-g25-ok 字符串内不算"
    _ = (a, b, c, d, e, note)
}
'''

RED_ESC_R3 = r'''import SwiftUI

// 逃逸红样本（R3）：裸标记/上一行/块注释/其它闸/字符串内标记都不放行（5 条）。
struct R3EscapeProbe: View {
    var body: some View {
        VStack {
            Text("暂无新歌") // gate-g25-ok
            // gate-g25-ok 上一行标记不算
            Text("暂无新歌").tag(2)
            Text("暂无新歌").tag(3) /* // gate-g25-ok 块注释不算 */
            Text("暂无新歌").tag(4) // gate-g24-ok 其它闸标记
            Text("暂无新歌 // gate-g25-ok 字符串内不算").tag(5)
        }
    }
}
'''

RED_ESC_R4A = r'''import Foundation
import JZCore

// 逃逸红样本（R4a）：裸标记/上一行/块注释/其它闸/字符串内标记都不放行（5 条）。
func r4aEscapes() {
    UserDefaults.standard.set(1, forKey: "a") // gate-g25-ok
    // gate-g25-ok 上一行标记不算
    UserDefaults.standard.set(2, forKey: "b")
    UserDefaults.standard.set(3, forKey: "c") /* // gate-g25-ok 块注释不算 */
    UserDefaults.standard.set(4, forKey: "d") // gate-g21-ok 其它闸标记
    UserDefaults.standard.set(5, forKey: "e"); let note = "// gate-g25-ok 字符串内不算"
    _ = (note)
}
'''

RED_ESC_R4B = r'''import Foundation
import JZCore

// 逃逸红样本（R4b）：裸标记/上一行/其它闸/块注释/字符串内标记都不放行（5 条）。
func r4bEscapes() {
    let a = "Data/HeartbeatState.json" // gate-g25-ok
    // gate-g25-ok 上一行标记不算
    let b = "Data/HeartbeatState.json"
    let c = "Data/HeartbeatState.json" // gate-g21-ok 其它闸标记
    let d = "Data/HeartbeatState.json" /* // gate-g25-ok 块注释不算 */
    let e = "Data/HeartbeatState.json // gate-g25-ok 字符串内不算"
    _ = (a, b, c, d, e)
}
'''

RED_ESC_R5 = r'''import Foundation
import JZCore

// 逃逸红样本（R5）：裸标记/上一行/块注释/其它闸/字符串内标记都不放行（5 条）。
func r5Escapes() {
    let a = URLSession.shared // gate-g25-ok
    // gate-g25-ok 上一行标记不算
    let b = URLSession.shared
    let c = URLSession.shared /* // gate-g25-ok 块注释不算 */
    let d = URLSession.shared // gate-g24-ok 其它闸标记
    let e = URLSession.shared; let note = "// gate-g25-ok 字符串内不算"
    _ = (a, b, c, d, e, note)
}
'''

RED_ESC_R6A = r'''import Foundation

// 逃逸红样本（R6a）：裸标记/上一行/块注释/其它闸/字符串内标记都不放行（5 条）。
enum R6EscapeProbe {
    static func a() -> Date { Date() } // gate-g25-ok
    // gate-g25-ok 上一行标记不算
    static func b() -> Date { Date() }
    static func c() -> Date { Date() } /* // gate-g25-ok 块注释不算 */
    static func d() -> Date { Date() } // gate-g01-ok 其它闸标记
    static func e() -> Date { let now = Date(); let note = "// gate-g25-ok 字符串内不算"; _ = note; return now }
}
'''

RED_ESC_R6B = r'''import Foundation
import JZCore

// 逃逸红样本（R6b）：裸标记/上一行/其它闸/字符串内标记都不放行（4 条）。
func r6bEscapes() {
    let a = try? load() // gate-g25-ok
    // gate-g25-ok 上一行标记不算
    let b = try? load()
    let c = try? load() // gate-g03-ok 其它闸标记
    let d = try? load(); let note = "// gate-g25-ok 字符串内不算"
    _ = (a, b, c, d, note)
}
'''

RED_ESC_R7A = r'''import Foundation
import JZCore
import JZDomain

// 逃逸红样本（R7a）：裸标记/上一行/块注释/其它闸/字符串内标记都不放行（5 条）。
func r7aEscapes(_ starter: any QueueStarting, items: [DisplayedTrack]) async {
    await starter.startQueue(items) // gate-g25-ok
    // gate-g25-ok 上一行标记不算
    await starter.startQueue(items)
    await starter.startQueue(items) /* // gate-g25-ok 块注释不算 */
    await starter.startQueue(items) // gate-g16-ok 其它闸标记
    await starter.startQueue(items); let note = "// gate-g25-ok 字符串内不算"
    _ = (note)
}
'''

RED_ESC_R7B = r'''import Foundation
import JZCore
import JZDomain

// 逃逸红样本（R7b）：裸标记/上一行/块注释/其它闸/字符串内标记都不放行（5 条）。
func r7bEscapes(_ track: DisplayedTrack) async {
    await engine.send(.heartbeatAdvance(track)) // gate-g25-ok
    // gate-g25-ok 上一行标记不算
    await engine.send(.heartbeatAdvance(track))
    await engine.send(.heartbeatAdvance(track)) /* // gate-g25-ok 块注释不算 */
    await engine.send(.heartbeatAdvance(track)) // gate-g16-ok 其它闸标记
    await engine.send(.heartbeatAdvance(track)); let note = "// gate-g25-ok 字符串内不算"
    _ = (note)
}
'''

RED_ESC_R8 = r'''import Foundation
import JZCore

// 逃逸红样本（R8）：裸标记/上一行/块注释/其它闸/字符串内标记都不放行（5 条）。
func r8Escapes() {
    let a = "JZ_HEARTBEAT_FAST" // gate-g25-ok
    // gate-g25-ok 上一行标记不算
    let b = "JZ_HEARTBEAT_FAST"
    let c = "JZ_HEARTBEAT_FAST" /* // gate-g25-ok 块注释不算 */
    let d = "JZ_HEARTBEAT_FAST" // gate-g22-ok 其它闸标记
    let e = "DemoHeartbeat // gate-g25-ok 字符串内不算"
    _ = (a, b, c, d, e)
}
'''

# ---- 同行逃逸（合法，带非空理由；每条都确实命中对应规则，只是被同行逃逸放行） ----

GREEN_ESC_R1 = r'''import Foundation
import JZCore
import JZDomain

// 同行逃逸（R1）：白名单外构造引擎，但同行 `// gate-g25-ok` 带理由 → 绿。
func r1EscapeOk() {
    let engine = HeartbeatEngine(signals: signals) // gate-g25-ok R1 验收探针，M7 收口删除
    _ = engine
}
'''

GREEN_ESC_R2 = r'''import Foundation
import JZCore
import JZDomain

// 同行逃逸（R2）：Player 读 SearchServing，但同行 `// gate-g25-ok` 带理由 → 绿。
func r2EscapeOk() {
    let search: any SearchServing = makeSearch() // gate-g25-ok R2 验收探针，M7 收口删除
    _ = search
}
'''

GREEN_ESC_R3 = r'''import SwiftUI

// 同行逃逸（R3）：Player 写文案字面量，但同行 `// gate-g25-ok` 带理由 → 绿。
struct R3EscapeOkProbe: View {
    var body: some View {
        Text("暂无新歌") // gate-g25-ok R3 验收探针，M7 收口删除
    }
}
'''

GREEN_ESC_R4A = r'''import Foundation
import JZCore

// 同行逃逸（R4a）：心动 Domain 写 UserDefaults，但同行 `// gate-g25-ok` 带理由 → 绿。
func r4aEscapeOk() {
    UserDefaults.standard.set(1, forKey: "x") // gate-g25-ok R4a 验收探针，M7 收口删除
}
'''

GREEN_ESC_R4B = r'''import Foundation
import JZCore

// 同行逃逸（R4b）：非属主文件复制状态路径，但同行 `// gate-g25-ok` 带理由 → 绿。
func r4bEscapeOk() -> String {
    return "Data/HeartbeatState.json" // gate-g25-ok R4b 验收探针，M7 收口删除
}
'''

GREEN_ESC_R5 = r'''import Foundation
import JZCore

// 同行逃逸（R5）：Domain 直接 URLSession + 桥里 QualityStreamServing/resolve(quality:)，
// 三行各自同行 `// gate-g25-ok` 带理由 → 绿。
func r5EscapeOk() async {
    let session = URLSession.shared // gate-g25-ok R5 验收探针，M7 收口删除
    _ = session
}
'''

GREEN_ESC_R5_BRIDGE = r'''import Foundation
import JZCore

// 同行逃逸（R5，桥）：QualityStreamServing 类型与带 quality 的 resolve 各自同行带理由 → 绿。
func r5BridgeEscapeOk(_ streams: any QualityStreamServing, target: PlaybackTarget, deadline: Deadline) async { // gate-g25-ok R5 验收探针，M7 收口删除
    _ = await streams.resolve(target, quality: .high, before: deadline) // gate-g25-ok R5 验收探针，M7 收口删除
}
'''

GREEN_ESC_R6_CORE = r'''import Foundation

// 同行逃逸（R6a）：JZCore 心动纯逻辑构造 Date()，但同行 `// gate-g25-ok` 带理由 → 绿。
enum R6EscapeOkProbe {
    static func now() -> Date { Date() } // gate-g25-ok R6a 验收探针，M7 收口删除
}
'''

GREEN_ESC_R6_DOMAIN = r'''import Foundation
import JZCore

// 同行逃逸（R6b）：Domain 用 try? 与空 catch，但两行各自同行 `// gate-g25-ok` 带理由 → 绿。
func r6bEscapeOk() {
    let value = try? load() // gate-g25-ok R6b 验收探针，M7 收口删除
    do {
        _ = try await loadOne()
    } catch {} // gate-g25-ok R6b 验收探针，M7 收口删除
    _ = value
}
'''

GREEN_ESC_R7_DOMAIN = r'''import Foundation
import JZCore
import JZDomain

// 同行逃逸（R7a）：Domain 调 .startQueue(，但同行 `// gate-g25-ok` 带理由 → 绿。
func r7aEscapeOk(_ starter: any QueueStarting, items: [DisplayedTrack]) async {
    await starter.startQueue(items) // gate-g25-ok R7a 验收探针，M7 收口删除
}
'''

GREEN_ESC_R7_FEATURES = r'''import Foundation
import JZCore
import JZDomain

// 同行逃逸（R7b）：Feature 直接发 heartbeatAdvance，但同行 `// gate-g25-ok` 带理由 → 绿。
func r7bEscapeOk(_ track: DisplayedTrack) async {
    await engine.send(.heartbeatAdvance(track)) // gate-g25-ok R7b 验收探针，M7 收口删除
}
'''

GREEN_ESC_R8 = r'''import Foundation
import JZCore

// 同行逃逸（R8）：产品包字符串写 JZ_HEARTBEAT_ / DemoHeartbeat，但两行各自同行带理由 → 绿。
func r8EscapeOk() {
    let mode = "JZ_HEARTBEAT_FAST" // gate-g25-ok R8 验收探针，M7 收口删除
    let demo = "DemoHeartbeat" // gate-g25-ok R8 验收探针，M7 收口删除
    _ = (mode, demo)
}
'''

# ---------------------------------------------------------------------------
# 运行器（口径同 G24：临时目录造样本，不写仓库内文件）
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
    """期望的 `path:line: [G25]` 位置串。"""
    return f"{rel}:{_line_of(sample, needle)}: [G25]"


STATS = {"red": 0, "green": 0}


def _check_red_tree(failures: list[str], name: str, files: dict[str, str],
                    needles: list[str], expect_count: int | None = None,
                    must_contain: list[str] | None = None) -> None:
    STATS["red"] += 1
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        for rel, sample in files.items():
            _write(root, rel, sample)
        code, out = _run(root)
        if code != 1:
            failures.append(f"{name} 没红：exit={code}\n{out[:800]}")
            return
        for needle in needles:
            if needle not in out:
                failures.append(f"{name} 抓错位置/消息，缺 {needle}\n{out[:800]}")
        for token in must_contain or []:
            if token not in out:
                failures.append(f"{name} 输出缺少 {token}\n{out[:800]}")
        if expect_count is not None:
            actual = out.count(": [G25]")
            if actual != expect_count:
                failures.append(f"{name} 违规条数不对：期望 {expect_count}，实际 {actual}\n{out[:800]}")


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
            failures.append(f"{name} 误报：exit={code}\n{out[:800]}")


def _check_green(failures: list[str], name: str, rel: str, sample: str) -> None:
    _check_green_tree(failures, name, {rel: sample})


def main() -> int:
    _force_utf8()
    failures: list[str] = []

    # ================= R1：第二引擎 / 第二存储 / 第二信号源 =================
    rel = f"{DOMAIN_PLAYBACK}/HeartbeatSecondSource.swift"
    _check_red(
        failures, "R1AllTokensInPlayback", rel, RED_R1_ALL,
        _at(rel, RED_R1_ALL, "let engine = HeartbeatEngine("),
        _at(rel, RED_R1_ALL, "let store = HeartbeatSignalStore("),
        _at(rel, RED_R1_ALL, "let collector = HeartbeatSignalCollector("),
        _at(rel, RED_R1_ALL, "let recorder = HeartbeatPlayRecorder("),
        _at(rel, RED_R1_ALL, "let bridge = HeartbeatStreamResolver("),
        _at(rel, RED_R1_ALL, "HeartbeatProfileRules.buildProfile("),
        _at(rel, RED_R1_ALL, "HeartbeatRanker.score("),
        _at(rel, RED_R1_ALL, "HeartbeatMix.wantsOld("),
        _at(rel, RED_R1_ALL, "HeartbeatColdStart.isColdStart("),
        "第二引擎", "FR-HB-001", "G25 R1", expect_count=9,
        must_contain=["G25 R1"],
    )
    rel = f"{DOMAIN_STREAM}/OtherStream.swift"
    _check_red(
        failures, "R1BridgeOnlyFile", rel, RED_R1_BRIDGE_OTHER,
        _at(rel, RED_R1_BRIDGE_OTHER, "let bridge = HeartbeatStreamResolver("),
        "HeartbeatStreamResolver.swift", "G25 R1", expect_count=1,
    )
    rel = f"{CORE}/PlaybackReducer.swift"
    _check_red(
        failures, "R1CoreNonHeartbeat", rel, RED_R1_CORE_NONHB,
        _at(rel, RED_R1_CORE_NONHB, "return HeartbeatMix.wantsOld("),
        "JZCore/Heartbeat", "G25 R1", expect_count=1,
    )
    rel = f"{FEATURES_SEARCH}/SearchModel.swift"
    _check_red(
        failures, "R1FeatureSearch", rel, RED_R1_FEATURE_SEARCH,
        _at(rel, RED_R1_FEATURE_SEARCH, "let engine = HeartbeatEngine("),
        "G25 R1", expect_count=1,
    )
    rel = f"{DOMAIN_PLAYBACK}/PlaybackEngine.swift"
    _check_red(
        failures, "R1ExplicitInitAlias", rel, RED_R1_INIT_ALIAS,
        _at(rel, RED_R1_INIT_ALIAS, "let engine = HeartbeatEngine.init("),
        _at(rel, RED_R1_INIT_ALIAS, "let store = HeartbeatSignalStore.init("),
        "G25 R1", expect_count=2,
    )

    # ================= R2：Feature 不读信号 / 不自算 =================
    rel = f"{FEATURES_PLAYER}/PlayerModel.swift"
    _check_red(
        failures, "R2PlayerInternalPorts", rel, RED_R2_PORTS,
        _at(rel, RED_R2_PORTS, "let signals: any HeartbeatSignalReading"),
        _at(rel, RED_R2_PORTS, "let playlists: any HeartbeatPlaylistReading"),
        _at(rel, RED_R2_PORTS, "let hot: any HeartbeatHotChartReading"),
        _at(rel, RED_R2_PORTS, "let store: any HeartbeatSignalStoring"),
        _at(rel, RED_R2_PORTS, "let settings: any HeartbeatSettingsReading"),
        _at(rel, RED_R2_PORTS, "let streams: any HeartbeatStreamResolving"),
        _at(rel, RED_R2_PORTS, "let next: any HeartbeatNextProviding"),
        "Feature", "G25 R2", expect_count=7,
        must_contain=["G25 R2"],
    )
    _check_red(
        failures, "R2PlayerInternalModels", rel, RED_R2_MODELS,
        _at(rel, RED_R2_MODELS, "let profile: HeartbeatProfile"),
        _at(rel, RED_R2_MODELS, "let signals: HeartbeatSignals"),
        _at(rel, RED_R2_MODELS, "let scored: HeartbeatScored"),
        _at(rel, RED_R2_MODELS, "let context: HeartbeatRankContext"),
        _at(rel, RED_R2_MODELS, "let hot: HeartbeatHotEntry"),
        _at(rel, RED_R2_MODELS, "let hint: HeartbeatSearchHint"),
        "G25 R2", expect_count=6,
    )
    _check_red(
        failures, "R2PlayerSignalSources", rel, RED_R2_SOURCES,
        _at(rel, RED_R2_SOURCES, "let search: any SearchServing"),
        _at(rel, RED_R2_SOURCES, "let engine: SearchEngine"),
        _at(rel, RED_R2_SOURCES, "let hot: DiscoverRepository"),
        _at(rel, RED_R2_SOURCES, "let downloads: any DownloadServing"),
        _at(rel, RED_R2_SOURCES, "let library: LibraryStore"),
        "信号源", "G25 R2", expect_count=5,
    )
    _check_red(
        failures, "R2PlayerProfileRulesNonBuild", rel, RED_R2_PROFILE_RULES,
        _at(rel, RED_R2_PROFILE_RULES, "HeartbeatProfileRules.decay("),
        "HeartbeatProfileRules", "G25 R2", expect_count=1,
        must_contain=["G25 R2"],
    )
    _check_red(
        failures, "R2OverlapAllWithR1", rel, RED_R2_OVERLAP_ALL,
        _at(rel, RED_R2_OVERLAP_ALL, "let engine = HeartbeatEngine("),
        _at(rel, RED_R2_OVERLAP_ALL, "let store = HeartbeatSignalStore("),
        _at(rel, RED_R2_OVERLAP_ALL, "let collector = HeartbeatSignalCollector("),
        _at(rel, RED_R2_OVERLAP_ALL, "let recorder = HeartbeatPlayRecorder("),
        _at(rel, RED_R2_OVERLAP_ALL, "let bridge = HeartbeatStreamResolver("),
        _at(rel, RED_R2_OVERLAP_ALL, "HeartbeatProfileRules.buildProfile("),
        _at(rel, RED_R2_OVERLAP_ALL, "HeartbeatRanker.score("),
        _at(rel, RED_R2_OVERLAP_ALL, "HeartbeatMix.wantsOld("),
        _at(rel, RED_R2_OVERLAP_ALL, "HeartbeatColdStart.isColdStart("),
        "G25 R1", "G25 R2", expect_count=18,
    )
    rel = f"{FEATURES_SETTINGS}/SettingsModel.swift"
    _check_red(
        failures, "R2SettingsStore", rel, RED_R2_SETTINGS_STORE,
        _at(rel, RED_R2_SETTINGS_STORE, "let store = HeartbeatSignalStore("),
        "G25 R1", "G25 R2", expect_count=2,
    )
    _check_red(
        failures, "R2SettingsSignalSources", rel, RED_R2_SETTINGS_SOURCES,
        _at(rel, RED_R2_SETTINGS_SOURCES, "let search: any SearchServing"),
        _at(rel, RED_R2_SETTINGS_SOURCES, "let engine: SearchEngine"),
        _at(rel, RED_R2_SETTINGS_SOURCES, "let hot: DiscoverRepository"),
        _at(rel, RED_R2_SETTINGS_SOURCES, "let downloads: any DownloadServing"),
        _at(rel, RED_R2_SETTINGS_SOURCES, "let library: LibraryStore"),
        "G25 R2", expect_count=5,
    )
    _check_red(
        failures, "R2SettingsPorts", rel, RED_R2_SETTINGS_PORTS,
        _at(rel, RED_R2_SETTINGS_PORTS, "let signals: any HeartbeatSignalReading"),
        _at(rel, RED_R2_SETTINGS_PORTS, "let settings: any HeartbeatSettingsReading"),
        "G25 R2", expect_count=2,
    )
    rel = f"{FEATURES_PLAYER}/PlayerModel.swift"
    _check_red(
        failures, "R2ConcreteTypeWordInPlayer", rel, RED_R2_CONCRETE_WORD,
        _at(rel, RED_R2_CONCRETE_WORD, "private let engine: HeartbeatEngine"),
        _at(rel, RED_R2_CONCRETE_WORD, "private let store: HeartbeatSignalStore"),
        "G25 R2", expect_count=2,
        must_contain=["G25 R2"],
    )

    # ================= R3：文案字面量只在 JZCore =================
    rel = f"{FEATURES_PLAYER}/HeartbeatReasonView.swift"
    _check_red(
        failures, "R3AllKeywordsInPlayer", rel, RED_R3_ALL_KEYWORDS,
        _at(rel, RED_R3_ALL_KEYWORDS, 'Text("你下载过'),
        _at(rel, RED_R3_ALL_KEYWORDS, 'Text("你收藏过'),
        _at(rel, RED_R3_ALL_KEYWORDS, 'Text("来自你导入的'),
        _at(rel, RED_R3_ALL_KEYWORDS, 'Text("搜过「'),
        _at(rel, RED_R3_ALL_KEYWORDS, 'Text("因为你常听'),
        _at(rel, RED_R3_ALL_KEYWORDS, 'Text("你常听的歌手")'),
        _at(rel, RED_R3_ALL_KEYWORDS, 'Text("和《'),
        _at(rel, RED_R3_ALL_KEYWORDS, 'Text("同风格")'),
        _at(rel, RED_R3_ALL_KEYWORDS, 'Text("为你探索")'),
        _at(rel, RED_R3_ALL_KEYWORDS, 'Text("热歌榜第'),
        _at(rel, RED_R3_ALL_KEYWORDS, 'Text("大家都在听")'),
        _at(rel, RED_R3_ALL_KEYWORDS, 'Text("暂无新歌")'),
        _at(rel, RED_R3_ALL_KEYWORDS, 'Text("正在按你的口味'),
        _at(rel, RED_R3_ALL_KEYWORDS, 'Text("已停在最后一首")'),
        _at(rel, RED_R3_ALL_KEYWORDS, 'Text("选不出下一首")'),
        _at(rel, RED_R3_ALL_KEYWORDS, 'Text("已减少《'),
        _at(rel, RED_R3_ALL_KEYWORDS, 'Text("恢复被减少'),
        _at(rel, RED_R3_ALL_KEYWORDS, 'Text("向左更多没听过")'),
        "HeartbeatCopy", "FR-HB-003", "G25 R3", expect_count=18,
        must_contain=["G25 R3"],
    )
    rel = f"{FEATURES_SETTINGS}/SettingsSectionPlayback.swift"
    _check_red(
        failures, "R3SettingsCopy", rel, RED_R3_SETTINGS,
        _at(rel, RED_R3_SETTINGS, 'Button("恢复被减少推荐的歌")'),
        _at(rel, RED_R3_SETTINGS, 'Text("向左更多没听过的新歌")'),
        "HeartbeatCopy", "FR-SET-008", "G25 R3", expect_count=2,
    )
    rel = f"{DOMAIN_HEARTBEAT}/HeartbeatEngine.swift"
    _check_red(
        failures, "R3DomainFallbackCopy", rel, RED_R3_DOMAIN,
        _at(rel, RED_R3_DOMAIN, '"暂无新歌，先按列表继续"'),
        _at(rel, RED_R3_DOMAIN, '"已停在最后一首"'),
        _at(rel, RED_R3_DOMAIN, '"选不出下一首"'),
        "HeartbeatCopy", "G25 R3", expect_count=3,
    )
    rel = f"{DOMAIN_STREAM}/HeartbeatStreamResolver.swift"
    _check_red(
        failures, "R3BridgeCopy", rel, RED_R3_BRIDGE,
        _at(rel, RED_R3_BRIDGE, '"为你探索"'),
        _at(rel, RED_R3_BRIDGE, '"热歌榜第'),
        "HeartbeatCopy", "G25 R3", expect_count=2,
    )
    rel = f"{FEATURES_PLAYER}/HeartbeatReasonView.swift"
    _check_red(
        failures, "R3MultilineActualLine", rel, RED_R3_MULTILINE,
        _at(rel, RED_R3_MULTILINE, "暂无新歌，先按列表继续"),
        "G25 R3", expect_count=1,
    )

    # ================= R4：无第二存储 / 缓存 =================
    rel = f"{DOMAIN_HEARTBEAT}/HeartbeatEngine.swift"
    _check_red(
        failures, "R4aAllStorageTokens", rel, RED_R4A_ALL,
        _at(rel, RED_R4A_ALL, "UserDefaults.standard"),
        _at(rel, RED_R4A_ALL, '"heartbeat_disliked"'),
        _at(rel, RED_R4A_ALL, '"heartbeat_events"'),
        _at(rel, RED_R4A_ALL, '"Caches/Heartbeat"'),
        _at(rel, RED_R4A_ALL, '"hb_cache"'),
        _at(rel, RED_R4A_ALL, "let e = hb_events"),
        "JSONFileStore", "G25 R4", expect_count=6,
        must_contain=["G25 R4"],
    )
    rel = f"{FEATURES_PLAYER}/HeartbeatStrip.swift"
    _check_red(
        failures, "R4aAppStorageInPlayer", rel, RED_R4A_APPSTORAGE,
        _at(rel, RED_R4A_APPSTORAGE, '@AppStorage("heartbeat_disliked")'),
        "UserDefaults", "G25 R4", expect_count=2,
    )
    rel = f"{FEATURES_SETTINGS}/SettingsModel.swift"
    _check_red(
        failures, "R4aUserDefaultsInSettings", rel, RED_R4A_SETTINGS,
        _at(rel, RED_R4A_SETTINGS, "UserDefaults.standard.set"),
        "G25 R4", expect_count=2,
    )
    rel = f"{DOMAIN_LIBRARY}/LibraryStore.swift"
    _check_red(
        failures, "R4bStatePathInLibrary", rel, RED_R4B_LIBRARY,
        _at(rel, RED_R4B_LIBRARY, '"Data/HeartbeatState.json"'),
        "HeartbeatSignalStore", "G25 R4", expect_count=1,
    )
    rel = f"{APP}/AppContainer+Heartbeat.swift"
    _check_red(
        failures, "R4bStatePathInApp", rel, RED_R4B_APP,
        _at(rel, RED_R4B_APP, '"Data/HeartbeatState.json"'),
        "HeartbeatPolicies.stateFilePath", "G25 R4", expect_count=1,
    )
    rel = f"{DOMAIN_HEARTBEAT}/HeartbeatEngine.swift"
    _check_red(
        failures, "R4bStatePathInEngine", rel, RED_R4B_ENGINE,
        _at(rel, RED_R4B_ENGINE, '"Data/HeartbeatState.json"'),
        "G25 R4", expect_count=1,
    )

    # ================= R5：取流 / 落盘 / 升档 =================
    rel = f"{DOMAIN_HEARTBEAT}/HeartbeatEngine.swift"
    _check_red(
        failures, "R5AllTokensInDomain", rel, RED_R5_ALL,
        _at(rel, RED_R5_ALL, "URLSession.shared"),
        _at(rel, RED_R5_ALL, "FileManager.default"),
        _at(rel, RED_R5_ALL, "MediaCache()"),
        _at(rel, RED_R5_ALL, "cache.store(audio"),
        _at(rel, RED_R5_ALL, "QualityStreamServing"),
        _at(rel, RED_R5_ALL, "DownloadEngine()"),
        _at(rel, RED_R5_ALL, "DownloadResolver()"),
        _at(rel, RED_R5_ALL, "AVAudioSession.sharedInstance()"),
        _at(rel, RED_R5_ALL, "StreamEngine(cache: cache)"),
        "StreamServing.resolve", "D-06", "G25 R5", expect_count=9,
        must_contain=["G25 R5"],
    )
    rel = f"{DOMAIN_STREAM}/HeartbeatStreamResolver.swift"
    _check_red(
        failures, "R5QualityLabel", rel, RED_R5_QUALITY_LABEL,
        _at(rel, RED_R5_QUALITY_LABEL, "any QualityStreamServing"),
        _at(rel, RED_R5_QUALITY_LABEL, "streams.resolve(target, quality: .high"),
        "带 `quality`", "D-06", "G25 R5", expect_count=2,
        must_contain=["G25 R5"],
    )
    rel = f"{DOMAIN_HEARTBEAT}/HeartbeatEngine.swift"
    _check_red(
        failures, "R5QualityPositional", rel, RED_R5_QUALITY_POSITIONAL,
        _at(rel, RED_R5_QUALITY_POSITIONAL, "streams.resolve(quality,"),
        "带 `quality`", "G25 R5", expect_count=1,
    )
    rel = f"{DOMAIN_STREAM}/HeartbeatStreamResolver.swift"
    _check_red(
        failures, "R5BridgeIO", rel, RED_R5_BRIDGE_IO,
        _at(rel, RED_R5_BRIDGE_IO, "URLSession.shared"),
        _at(rel, RED_R5_BRIDGE_IO, "MediaCache()"),
        "G25 R5", expect_count=2,
    )

    # ================= R6：纯逻辑 / 不睡 =================
    rel = f"{CORE}/HeartbeatRankRules.swift"
    _check_red(
        failures, "R6CoreAllTokens", rel, RED_R6_CORE_ALL,
        _at(rel, RED_R6_CORE_ALL, "Date()"),
        _at(rel, RED_R6_CORE_ALL, "Date.now"),
        _at(rel, RED_R6_CORE_ALL, "Date.init()"),
        _at(rel, RED_R6_CORE_ALL, "Task.sleep("),
        _at(rel, RED_R6_CORE_ALL, "URLSession.shared"),
        _at(rel, RED_R6_CORE_ALL, "FileManager.default"),
        _at(rel, RED_R6_CORE_ALL, "JSONFileStore(files:"),
        "纯函数", "G25 R6", expect_count=7,
        must_contain=["G25 R6"],
    )
    rel = f"{CORE}/HeartbeatProfileRules.swift"
    _check_red(
        failures, "R6CoreDateDefaultParam", rel, RED_R6_CORE_DATE_DEFAULT,
        _at(rel, RED_R6_CORE_DATE_DEFAULT,
            "buildProfile(_ signals: HeartbeatSignals, now: Date = Date())"),
        "G25 R6", expect_count=1,
    )
    rel = f"{DOMAIN_HEARTBEAT}/HeartbeatEngine.swift"
    _check_red(
        failures, "R6DomainTryQ", rel, RED_R6_DOMAIN_TRYQ,
        _at(rel, RED_R6_DOMAIN_TRYQ, "return try? JSONDecoder()"),
        "吞错", "G25 R6", expect_count=1,
    )
    _check_red(
        failures, "R6DomainEmptyCatch", rel, RED_R6_DOMAIN_CATCH,
        _at(rel, RED_R6_DOMAIN_CATCH, "} catch {}"),
        _at(rel, RED_R6_DOMAIN_CATCH, "} catch {\n\n    }"),
        "G25 R6", expect_count=2,
    )
    _check_red(
        failures, "R6DomainTaskSleep", rel, RED_R6_DOMAIN_TASK_SLEEP,
        _at(rel, RED_R6_DOMAIN_TASK_SLEEP, "Task.sleep("),
        "ContinuousClock", "G25 R6", expect_count=1,
    )

    # ================= R7：队列入口 =================
    rel = f"{DOMAIN_HEARTBEAT}/HeartbeatEngine.swift"
    _check_red(
        failures, "R7DomainQueueTokens", rel, RED_R7_DOMAIN_ALL,
        _at(rel, RED_R7_DOMAIN_ALL, "QueueFactory.make("),
        _at(rel, RED_R7_DOMAIN_ALL, "PlayQueue(items:"),
        _at(rel, RED_R7_DOMAIN_ALL, "QueueStarter.live"),
        _at(rel, RED_R7_DOMAIN_ALL, "starter.startQueue("),
        "heartbeatAdvance", "G25 R7", expect_count=4,
        must_contain=["G25 R7"],
    )
    rel = f"{FEATURES_PLAYER}/PlayerModel.swift"
    _check_red(
        failures, "R7FeaturesSend", rel, RED_R7_FEATURES_SEND,
        _at(rel, RED_R7_FEATURES_SEND, "engine.send(.heartbeatAdvance(track))"),
        "HeartbeatServing", "T11", "G25 R7", expect_count=1,
        must_contain=["G25 R7"],
    )
    _check_red(
        failures, "R7FeaturesSendTyped", rel, RED_R7_FEATURES_SEND_TYPED,
        _at(rel, RED_R7_FEATURES_SEND_TYPED, "PlaybackEvent.heartbeatAdvance(track)"),
        "G25 R7", expect_count=1,
    )
    _check_red(
        failures, "R7FeaturesAlias", rel, RED_R7_FEATURES_ALIAS,
        _at(rel, RED_R7_FEATURES_ALIAS, "let event = PlaybackEvent.heartbeatAdvance(track)"),
        "G25 R7", expect_count=1,
    )
    rel = f"{FEATURES_SETTINGS}/SettingsModel.swift"
    _check_red(
        failures, "R7SettingsSend", rel, RED_R7_SETTINGS_SEND,
        _at(rel, RED_R7_SETTINGS_SEND, "playback.send(.heartbeatAdvance(track))"),
        "G25 R7", expect_count=1,
    )

    # ================= R8：Demo 隔离 =================
    rel = f"{DOMAIN_HEARTBEAT}/HeartbeatEngine.swift"
    _check_red(
        failures, "R8DemoInDomain", rel, RED_R8_DOMAIN_DEMO,
        _at(rel, RED_R8_DOMAIN_DEMO, "enum DemoHeartbeatProbe"),
        "DemoHeartbeat", "ios-v3/App", "G25 R8", expect_count=1,
        must_contain=["G25 R8"],
    )
    rel = f"{CORE_POLICIES}/HeartbeatPolicies.swift"
    _check_red(
        failures, "R8EnvInCorePolicy", rel, RED_R8_CORE_ENV,
        _at(rel, RED_R8_CORE_ENV, '"JZ_HEARTBEAT_FAST"'),
        "JZ_HEARTBEAT_", "G25 R8", expect_count=1,
    )
    rel = f"{FEATURES_PLAYER}/HeartbeatStrip.swift"
    _check_red(
        failures, "R8DemoStringInFeatures", rel, RED_R8_FEATURES_DEMO,
        _at(rel, RED_R8_FEATURES_DEMO, 'let demo = "DemoHeartbeat"'),
        "G25 R8", expect_count=1,
    )
    rel = f"{AUDIO}/DemoPorts.swift"
    _check_red(
        failures, "R8EnvInAudio", rel, RED_R8_AUDIO_ENV,
        _at(rel, RED_R8_AUDIO_ENV, '"JZ_HEARTBEAT_PLAN"'),
        "G25 R8", expect_count=1,
    )
    rel = f"{NETWORK}/Search/HeartbeatNetworkProbe.swift"
    _check_red(
        failures, "R8EnvInNetwork", rel, RED_R8_NETWORK_ENV,
        _at(rel, RED_R8_NETWORK_ENV, '"JZ_HEARTBEAT_SIGNALS"'),
        "G25 R8", expect_count=1,
    )
    rel = f"{FEATURES_PLAYER}/DemoHeartbeatStub.swift"
    _check_red(
        failures, "R8IfDebugStillRed", rel, RED_R8_IF_DEBUG,
        _at(rel, RED_R8_IF_DEBUG, "enum DemoHeartbeatStub"),
        "#if DEBUG", "G25 R8", expect_count=1,
    )

    # ================= 逃逸：裸标记 / 上一行 / 块注释 / 其它闸 / 字符串内 =================
    rel = f"{DOMAIN_PLAYBACK}/PlaybackEngine.swift"
    _check_red(
        failures, "EscapeR1InvalidForms", rel, RED_ESC_R1,
        _at(rel, RED_ESC_R1, "let a = HeartbeatEngine("),
        _at(rel, RED_ESC_R1, "let b = HeartbeatEngine("),
        _at(rel, RED_ESC_R1, "let c = HeartbeatEngine("),
        _at(rel, RED_ESC_R1, "let d = HeartbeatEngine("),
        _at(rel, RED_ESC_R1, "let e = HeartbeatEngine("),
        "G25 R1", expect_count=5,
    )
    rel = f"{FEATURES_PLAYER}/PlayerModel.swift"
    _check_red(
        failures, "EscapeR2InvalidForms", rel, RED_ESC_R2,
        _at(rel, RED_ESC_R2, "let a: any SearchServing"),
        _at(rel, RED_ESC_R2, "let b: any SearchServing"),
        _at(rel, RED_ESC_R2, "let c: any SearchServing"),
        _at(rel, RED_ESC_R2, "let d: any SearchServing"),
        _at(rel, RED_ESC_R2, "let e: any SearchServing"),
        "G25 R2", expect_count=5,
    )
    rel = f"{FEATURES_PLAYER}/HeartbeatReasonView.swift"
    _check_red(
        failures, "EscapeR3InvalidForms", rel, RED_ESC_R3,
        _at(rel, RED_ESC_R3, 'Text("暂无新歌") // gate-g25-ok'),
        _at(rel, RED_ESC_R3, 'Text("暂无新歌").tag(2)'),
        _at(rel, RED_ESC_R3, 'Text("暂无新歌").tag(3)'),
        _at(rel, RED_ESC_R3, 'Text("暂无新歌").tag(4)'),
        _at(rel, RED_ESC_R3, 'Text("暂无新歌 // gate-g25-ok'),
        "G25 R3", expect_count=5,
    )
    rel = f"{DOMAIN_HEARTBEAT}/HeartbeatEngine.swift"
    _check_red(
        failures, "EscapeR4aInvalidForms", rel, RED_ESC_R4A,
        _at(rel, RED_ESC_R4A, 'UserDefaults.standard.set(1, forKey: "a")'),
        _at(rel, RED_ESC_R4A, 'UserDefaults.standard.set(2, forKey: "b")'),
        _at(rel, RED_ESC_R4A, 'UserDefaults.standard.set(3, forKey: "c")'),
        _at(rel, RED_ESC_R4A, 'UserDefaults.standard.set(4, forKey: "d")'),
        _at(rel, RED_ESC_R4A, 'UserDefaults.standard.set(5, forKey: "e")'),
        "G25 R4", expect_count=5,
    )
    rel = f"{DOMAIN_LIBRARY}/LibraryStore.swift"
    _check_red(
        failures, "EscapeR4bInvalidForms", rel, RED_ESC_R4B,
        _at(rel, RED_ESC_R4B, 'let a = "Data/HeartbeatState.json"'),
        _at(rel, RED_ESC_R4B, 'let b = "Data/HeartbeatState.json"'),
        _at(rel, RED_ESC_R4B, 'let c = "Data/HeartbeatState.json"'),
        _at(rel, RED_ESC_R4B, 'let d = "Data/HeartbeatState.json"'),
        _at(rel, RED_ESC_R4B, 'let e = "Data/HeartbeatState.json'),
        "G25 R4", expect_count=5,
    )
    rel = f"{DOMAIN_HEARTBEAT}/HeartbeatEngine.swift"
    _check_red(
        failures, "EscapeR5InvalidForms", rel, RED_ESC_R5,
        _at(rel, RED_ESC_R5, "let a = URLSession.shared"),
        _at(rel, RED_ESC_R5, "let b = URLSession.shared"),
        _at(rel, RED_ESC_R5, "let c = URLSession.shared"),
        _at(rel, RED_ESC_R5, "let d = URLSession.shared"),
        _at(rel, RED_ESC_R5, "let e = URLSession.shared"),
        "G25 R5", expect_count=5,
    )
    rel = f"{CORE}/HeartbeatRankRules.swift"
    _check_red(
        failures, "EscapeR6aInvalidForms", rel, RED_ESC_R6A,
        _at(rel, RED_ESC_R6A, "static func a() -> Date { Date() }"),
        _at(rel, RED_ESC_R6A, "static func b() -> Date { Date() }"),
        _at(rel, RED_ESC_R6A, "static func c() -> Date { Date() }"),
        _at(rel, RED_ESC_R6A, "static func d() -> Date { Date() }"),
        _at(rel, RED_ESC_R6A, "static func e() -> Date { let now = Date()"),
        "G25 R6", expect_count=5,
    )
    rel = f"{DOMAIN_HEARTBEAT}/HeartbeatEngine.swift"
    _check_red(
        failures, "EscapeR6bInvalidForms", rel, RED_ESC_R6B,
        _at(rel, RED_ESC_R6B, "let a = try? load()"),
        _at(rel, RED_ESC_R6B, "let b = try? load()"),
        _at(rel, RED_ESC_R6B, "let c = try? load()"),
        _at(rel, RED_ESC_R6B, "let d = try? load()"),
        "G25 R6", expect_count=4,
    )
    rel = f"{DOMAIN_HEARTBEAT}/HeartbeatEngine.swift"
    _check_red(
        failures, "EscapeR7aInvalidForms", rel, RED_ESC_R7A,
        _at(rel, RED_ESC_R7A, "await starter.startQueue(items) // gate-g25-ok"),
        _at(rel, RED_ESC_R7A, "await starter.startQueue(items)\n"),
        _at(rel, RED_ESC_R7A, "await starter.startQueue(items) /*"),
        _at(rel, RED_ESC_R7A, "await starter.startQueue(items) // gate-g16-ok"),
        _at(rel, RED_ESC_R7A, "await starter.startQueue(items); let note"),
        "G25 R7", expect_count=5,
    )
    rel = f"{FEATURES_PLAYER}/PlayerModel.swift"
    _check_red(
        failures, "EscapeR7bInvalidForms", rel, RED_ESC_R7B,
        _at(rel, RED_ESC_R7B, "await engine.send(.heartbeatAdvance(track)) // gate-g25-ok"),
        _at(rel, RED_ESC_R7B, "await engine.send(.heartbeatAdvance(track))\n"),
        _at(rel, RED_ESC_R7B, "await engine.send(.heartbeatAdvance(track)) /*"),
        _at(rel, RED_ESC_R7B, "await engine.send(.heartbeatAdvance(track)) // gate-g16-ok"),
        _at(rel, RED_ESC_R7B, "await engine.send(.heartbeatAdvance(track)); let note"),
        "G25 R7", expect_count=5,
    )
    rel = f"{DOMAIN_HEARTBEAT}/HeartbeatEngine.swift"
    _check_red(
        failures, "EscapeR8InvalidForms", rel, RED_ESC_R8,
        _at(rel, RED_ESC_R8, 'let a = "JZ_HEARTBEAT_FAST"'),
        _at(rel, RED_ESC_R8, 'let b = "JZ_HEARTBEAT_FAST"'),
        _at(rel, RED_ESC_R8, 'let c = "JZ_HEARTBEAT_FAST"'),
        _at(rel, RED_ESC_R8, 'let d = "JZ_HEARTBEAT_FAST"'),
        _at(rel, RED_ESC_R8, 'let e = "DemoHeartbeat'),
        "G25 R8", expect_count=5,
    )

    # ================= 绿样本：合规写法不误伤 =================
    _check_green(failures, "GreenCoreHeartbeat", f"{CORE}/Heartbeat.swift", GREEN_CORE_HEARTBEAT)
    _check_green(failures, "GreenCoreProfileRules", f"{CORE}/HeartbeatProfileRules.swift", GREEN_CORE_PROFILE)
    _check_green(failures, "GreenCoreRankRules", f"{CORE}/HeartbeatRankRules.swift", GREEN_CORE_RANK)
    _check_green(failures, "GreenCorePolicies", f"{CORE_POLICIES}/HeartbeatPolicies.swift", GREEN_CORE_POLICY)
    _check_green(failures, "GreenCoreCopy", f"{CORE_POLICIES}/HeartbeatCopy.swift", GREEN_CORE_COPY)
    _check_green(failures, "GreenDomainPorts", f"{DOMAIN_HEARTBEAT}/HeartbeatPorts.swift", GREEN_DOMAIN_PORTS)
    _check_green(failures, "GreenDomainStore", f"{DOMAIN_HEARTBEAT}/HeartbeatSignalStore.swift", GREEN_DOMAIN_STORE)
    _check_green(failures, "GreenDomainCollector",
                 f"{DOMAIN_HEARTBEAT}/HeartbeatSignalCollector.swift", GREEN_DOMAIN_COLLECTOR)
    _check_green(failures, "GreenDomainRecorder",
                 f"{DOMAIN_HEARTBEAT}/HeartbeatPlayRecorder.swift", GREEN_DOMAIN_RECORDER)
    _check_green(failures, "GreenDomainEngine", f"{DOMAIN_HEARTBEAT}/HeartbeatEngine.swift", GREEN_DOMAIN_ENGINE)
    _check_green(failures, "GreenStreamBridge",
                 f"{DOMAIN_STREAM}/HeartbeatStreamResolver.swift", GREEN_STREAM_BRIDGE)
    _check_green(failures, "GreenFeaturesPlayerModel",
                 f"{FEATURES_PLAYER}/PlayerModel.swift", GREEN_FEATURES_PLAYER_MODEL)
    _check_green(failures, "GreenFeaturesHeartbeatStrip",
                 f"{FEATURES_PLAYER}/HeartbeatStrip.swift", GREEN_FEATURES_HEARTBEAT_STRIP)
    _check_green(failures, "GreenFeaturesQueueMoreSettings",
                 f"{FEATURES_PLAYER}/QueueSheet.swift", GREEN_FEATURES_QUEUE_MORE_SETTINGS)
    _check_green(failures, "GreenFeaturesSettingsModel",
                 f"{FEATURES_SETTINGS}/SettingsModel.swift", GREEN_FEATURES_SETTINGS_MODEL)
    _check_green_tree(failures, "GreenFeaturesFactoryAndNonPlayerScope", {
        f"{FEATURES}/FeatureFactory.swift": GREEN_FEATURES_FACTORY,
        f"{FEATURES_SEARCH}/SearchModel.swift": GREEN_FEATURES_SEARCH_MODEL,
        f"{FEATURES_DISCOVER_HOME}/HomeModel.swift": GREEN_FEATURES_DISCOVER_DOWNLOAD,
        f"{FEATURES_DOWNLOAD}/DownloadModel.swift": GREEN_FEATURES_DISCOVER_DOWNLOAD,
    })
    _check_green_tree(failures, "GreenAppComposition", {
        f"{APP}/AppContainer+Heartbeat.swift": GREEN_APP_COMPOSITION,
        f"{APP}/DemoHeartbeat.swift": GREEN_APP_DEMO,
        f"{APP}/JZMusicApp.swift": GREEN_APP_ENTRY,
    })
    _check_green_tree(failures, "GreenOutOfScopeUITestsAndTests", {
        f"{UITESTS}/HeartbeatUITests.swift": GREEN_UITESTS,
        f"{TESTS}/HeartbeatEngineTests.swift": GREEN_TESTS,
    })
    _check_green_tree(failures, "GreenCommentsStringsAndScopeBoundaries", {
        f"{FEATURES_PLAYER}/HeartbeatComments.swift": GREEN_COMMENTS_PLAYER,
        f"{DOMAIN_HEARTBEAT}/HeartbeatComments.swift": GREEN_COMMENTS_DOMAIN,
        f"{CORE}/HeartbeatComments.swift": GREEN_COMMENTS_CORE,
        f"{CORE}/PlaybackRules.swift": GREEN_SCOPE_PLAYBACK_RULES,
        f"{DOMAIN_DOWNLOAD}/DownloadEngine.swift": GREEN_SCOPE_DOWNLOAD_ENGINE,
        f"{DOMAIN_STREAM}/StreamEngine.swift": GREEN_SCOPE_STREAM_ENGINE,
        f"{DOMAIN_LIBRARY}/LibraryStore.swift": GREEN_SCOPE_LIBRARY_STORE,
    })
    _check_green_tree(failures, "GreenFullTree", GREEN_FILES)

    # ================= 绿样本：同行逃逸（带理由） =================
    _check_green(failures, "EscapeOkR1", f"{DOMAIN_PLAYBACK}/PlaybackEngine.swift", GREEN_ESC_R1)
    _check_green(failures, "EscapeOkR2", f"{FEATURES_PLAYER}/PlayerModel.swift", GREEN_ESC_R2)
    _check_green(failures, "EscapeOkR3", f"{FEATURES_PLAYER}/HeartbeatStrip.swift", GREEN_ESC_R3)
    _check_green(failures, "EscapeOkR4a", f"{DOMAIN_HEARTBEAT}/HeartbeatEngine.swift", GREEN_ESC_R4A)
    _check_green(failures, "EscapeOkR4b", f"{DOMAIN_LIBRARY}/LibraryStore.swift", GREEN_ESC_R4B)
    _check_green_tree(failures, "EscapeOkR5", {
        f"{DOMAIN_HEARTBEAT}/HeartbeatEngine.swift": GREEN_ESC_R5,
        f"{DOMAIN_STREAM}/HeartbeatStreamResolver.swift": GREEN_ESC_R5_BRIDGE,
    })
    _check_green_tree(failures, "EscapeOkR6", {
        f"{CORE}/HeartbeatRankRules.swift": GREEN_ESC_R6_CORE,
        f"{DOMAIN_HEARTBEAT}/HeartbeatEngine.swift": GREEN_ESC_R6_DOMAIN,
    })
    _check_green_tree(failures, "EscapeOkR7", {
        f"{DOMAIN_HEARTBEAT}/HeartbeatEngine.swift": GREEN_ESC_R7_DOMAIN,
        f"{FEATURES_PLAYER}/PlayerModel.swift": GREEN_ESC_R7_FEATURES,
    })
    _check_green(failures, "EscapeOkR8", f"{DOMAIN_HEARTBEAT}/HeartbeatEngine.swift", GREEN_ESC_R8)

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
        print("❌ G25 的考试没过：")
        for failure in failures:
            print("   · " + failure.splitlines()[0])
            for line in failure.splitlines()[1:]:
                print("     " + line)
        return 1

    print(f"✅ G25 考试全过（{STATS['red']} 组红样本 + {STATS['green']} 组绿样本 + 3 条环境断言；"
          "R1 第二引擎/第二存储；R2 Feature 不读信号/不自算；R3 文案字面量只在 JZCore；"
          "R4 无第二存储/缓存 + 状态路径只在策略表+SignalStore；R5 取流/落盘/升档；"
          "R6 JZCore 纯逻辑 + 心动 Domain 不睡不吞错；R7 队列入口；R8 Demo 隔离；"
          "逃逸：同行带理由绿、裸标记/上一行/块注释/字符串内/其它闸标记仍红；"
          "空仓库/缺 ios-v3/根不存在 与既有闸一致）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
