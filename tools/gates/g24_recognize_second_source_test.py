#!/usr/bin/env python3
"""G24 的考试：识曲第二源/隐私的违规写法必须红；合规写法/注释/字符串/逃逸必须绿。

红样本（逐条对应闸的七组规则）：
  R1 免打分/官方序：`RecognizeRules.swift` 一次放 12 个打分/重排 token（memberScore / RecognizeScore /
     fuseCandidates / fuse / candidateScore / scoreWeight / rankingScore / reRank / rerank / rescore /
     score / scores，一次计数 12；`fuseCandidates` 不被 `fuse` 重复命中）；Domain 引擎 `score` 也红；
     绿样本证明 `rank`（官方序字段）不误伤；
  R2 主结果同源/不重搜/整列队列：
     Features 禁表：`SearchEngine(` / `RecognizeEngine(` / `SearchServing` / `SearchRequest` /
       `RecognizeRules.` / `IdentityEngine` / `RecognizeAudioCaptureLive(` / `NeteaseFingerprintLive(` /
       `QueueFactory` + `PlayQueue(`；
     Domain：`SearchEngine`（具体实现）/ 旧 `RecognizeRules.pick` / `IdentityEngine.singerMatches` /
       `IdentityEngine.verdict` / `DisplayedTrack(` / `PlayQueue(` / `QueueFactory.`；
     `SearchRequest(` 必须显式 `recordHistory: false`：缺省（默认 true）/ `true` / 变量 `flag` 各红；
     单元素数组起播：Features `play(from: [main], ...)` 与 Domain `play(from: [main])` 红；
     R2e 规则文件：缺 `IdentityEngine` / 缺 `DurationTolerance.recognizePrimary`（无别名）/ 规则文件不存在 /
       别名 `RecognizePolicies.durationTolerance` 未绑定 `recognizePrimary` 各红；
  R3 使用点唯一：`AVAudioApplication` 在 Features、`AVAudioEngine(` 在 Domain、`import WebKit`+`WKWebView(`
     在 JZNetwork、`openSettingsURLString`+`UIApplication.shared.open` 在 Features 各红；
  R4 只内存/唯一历史：`AVAudioFile(` 在 capture、`FileManager`/`FileStore` 在 Domain、`Data/RecognizeHistory.json`
     字符串在 Feature、`UserDefaults`/`@AppStorage` 在 Feature、`Data(contentsOf:)` 在 Platform、
     `.write(to:)` 在 Audio 各红；
  R5 禁延时/禁吞错：Features 一次 `Task.sleep`+`asyncAfter`+`Timer`+`ContinuousClock`（4 条）；Domain `try?` /
     `catch {}` / 多行空 catch；Platform Recognize 空 catch；Audio Recognize `try?` 各红；
  R6 原唱字面量：Features `"原唱"`、Domain `"翻唱 · 原唱：\\(name)"`、Network adapter `"原唱"`、
     Features 多行字符串 `原唱`（报在实际行）各红；
  R7 demo 隔离：`DemoRecognize` 在 Domain/Features、`JZ_RECOGNIZE_` 在 JZCore（字符串）/Audio（字符串）各红；
  逃逸：裸标记（R2/R6/R7）、上一行标记带理由（R2/R6）、字符串里的标记（R2/R6）、块注释里的标记（R2）、
     其它闸标记 `gate-g22-ok`（R2/R6）仍红。
绿样本：
  合规 JZCore 规则（含 `IdentityEngine` + `DurationTolerance.recognizePrimary` 直写；或策略别名
    `RecognizePolicies.durationTolerance` + `RecognizePolicies.swift` 绑定 recognizePrimary）、`RecognizeCopy`
    的 `"原唱"`/`"原唱(Live)"`、`RecognizeModels` 的 `rank`；拆文件 `RecognizeOrdering.swift` 含
    `func resolve`/`fallbackOriginal`；合规 Domain 引擎（注入 `SearchServing` + `SearchRequest(...recordHistory:
    false)` + `RecognizeRules.orderedCandidates/resolve/fallbackOriginal` + `IdentityEngine.baseTitle` +
    非空 catch、不造 DisplayedTrack/PlayQueue）；合规 Features（只调 `RecognizeControlling`/`QueueStarting`/
    `SettingsStore`/`SystemSettingsOpening`，`play(from: [main] + others, ...)`、`play(from: others.map(\\.track), ...)`、
    `play(from: history, ...)`、`play(from: [first, second], ...)` 均不红）；合规采集（`AVAudioApplication.
    requestRecordPermission`/`AVAudioEngine()`/`installTap(`/内存 `Data()`）；合规指纹桥（`import WebKit`/
    `WKWebView(`/`WKUserContentController`/`Task.sleep`/非空 catch）与开设置（`openSettingsURLString`/
    `UIApplication.shared.open`）；App 的 `DemoRecognize`/`JZ_RECOGNIZE_` 与组合根构造；UITests/Tests 不扫；
    完整合规树（上面全部拼在一起）；注释/字符串/多行字符串里的 R1–R5 同形词 + 注释里的「原唱」/`DemoRecognize`
    不红；同行 `// gate-g24-ok 理由` 五类规则逃逸绿。
另验：空仓库 / 没有 ios-v3 / 根不存在 的行为与既有闸一致（绿 / 绿 / exit 2）。

用法：python tools/gates/g24_recognize_second_source_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g24_recognize_second_source.py")

CORE = "ios-v3/Packages/JZCoreKit/Sources/JZCore"
CORE_POLICIES = f"{CORE}/Policies"
DOMAIN = "ios-v3/Packages/JZCoreKit/Sources/JZDomain"
DOMAIN_RECOGNIZE = f"{DOMAIN}/Recognize"
NETWORK = "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork"
NET_RECOGNIZE = f"{NETWORK}/Recognize"
PLATFORM = "ios-v3/Packages/JZMusicAdapters/Sources/JZPlatform"
PLATFORM_RECOGNIZE = f"{PLATFORM}/Recognize"
AUDIO = "ios-v3/Packages/JZMusicAdapters/Sources/JZAudio"
AUDIO_RECOGNIZE = f"{AUDIO}/Recognize"
FEATURES = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures"
FEATURES_RECOGNIZE = f"{FEATURES}/Recognize"
APP = "ios-v3/App"
UITESTS = "ios-v3/UITests"
TESTS = "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests"

CORE_RULES_REL = f"{CORE}/RecognizeRules.swift"
CORE_POLICY_REL = f"{CORE_POLICIES}/RecognizePolicies.swift"

# ---------------------------------------------------------------------------
# 绿样本源码
# ---------------------------------------------------------------------------

GREEN_CORE_RULES = r'''import Foundation

public enum RecognizeRules {
    public static func orderedCandidates(kugou: [RecognizeCandidate],
                                         netease: [RecognizeCandidate]) -> [RecognizeCandidate] {
        let usable = kugou.filter { !$0.title.isEmpty }
        return usable.isEmpty ? netease : usable
    }

    public static func resolve(candidate: RecognizeCandidate,
                               songs: [DisplayedTrack]) -> DisplayedTrack? {
        let rank = candidate.rank
        _ = rank
        for song in songs {
            let verdict = IdentityEngine.verdict(candidate.recordingRef, song.recordingRef,
                                                 tolerance: RecognizePolicies.durationTolerance)
            if verdict.isSame, IdentityEngine.singerMatches(candidate.artists, song.artists) {
                return song
            }
        }
        return nil
    }

    public static func fallbackOriginal(candidates: [RecognizeCandidate],
                                        resolved: [TrackID: DisplayedTrack])
        -> (candidate: RecognizeCandidate, track: DisplayedTrack)? {
        for candidate in candidates where candidate.originalMark == .original {
            let key = IdentityEngine.identityKey(title: IdentityEngine.baseTitle(candidate.title))
            for track in resolved.values where
                IdentityEngine.identityKey(title: IdentityEngine.baseTitle(track.title)) == key {
                return (candidate, track)
            }
        }
        return nil
    }

    public static func mainBadge(heard: RecognizeCandidate, main: DisplayedTrack?) -> String? {
        guard main != nil else { return nil }
        return heard.originalMark == .original ? RecognizeCopy.badgeOriginal : nil
    }
}
'''

GREEN_CORE_RULES_LITERAL = r'''import Foundation

public enum RecognizeRules {
    public static func resolve(candidate: RecognizeCandidate,
                               songs: [DisplayedTrack]) -> DisplayedTrack? {
        for song in songs {
            let verdict = IdentityEngine.verdict(candidate.recordingRef, song.recordingRef,
                                                 tolerance: DurationTolerance.recognizePrimary)
            if verdict.isSame { return song }
        }
        return nil
    }

    public static func fallbackOriginal(candidates: [RecognizeCandidate],
                                        resolved: [TrackID: DisplayedTrack])
        -> (candidate: RecognizeCandidate, track: DisplayedTrack)? {
        guard let first = resolved.values.first else { return nil }
        return candidates.first.map { ($0, first) }
    }
}
'''

GREEN_SPLIT_RULES = r'''import Foundation

public enum RecognizeOrdering {
    public static func resolve(candidate: RecognizeCandidate,
                               songs: [DisplayedTrack]) -> DisplayedTrack? {
        for song in songs where
            IdentityEngine.verdict(candidate.recordingRef, song.recordingRef,
                                   tolerance: DurationTolerance.recognizePrimary).isSame {
            return song
        }
        return nil
    }

    public static func fallbackOriginal(candidates: [RecognizeCandidate],
                                        resolved: [TrackID: DisplayedTrack])
        -> (candidate: RecognizeCandidate, track: DisplayedTrack)? {
        guard let first = resolved.values.first else { return nil }
        return candidates.first.map { ($0, first) }
    }
}
'''

GREEN_POLICY = r'''import Foundation

public enum RecognizePolicies {
    public static let durationTolerance = DurationTolerance.recognizePrimary
    public static let otherVersionsLimit = 10
    public static let clipAbsoluteSeconds: TimeInterval = 90
    public static let clipVsReferenceSeconds: TimeInterval = 40
    public static let recordingBucketSeconds = 5
}
'''

GREEN_RECOGNIZE_COPY = r'''import Foundation

public enum RecognizeCopy {
    public static let badgeOriginal = "原唱"
    public static let badgeOriginalLive = "原唱(Live)"
    public static let badgeCover = "翻唱"
    public static let badgeClip = "片段"
    public static let badgeVariant = "版本"
    public static let evidencePrefix = "识别依据："
}
'''

GREEN_RECOGNIZE_MODELS = r'''import Foundation

public enum RecognizeChannel: String, Codable, Sendable, CaseIterable, Equatable {
    case kugou
    case netease
}

public struct RecognizeCandidate: Equatable, Hashable, Sendable {
    public let title: String
    public let artists: [String]
    public let album: String
    public let duration: TimeInterval
    public let channel: RecognizeChannel
    public let rank: Int
    public let originalMark: Int
}
'''

GREEN_DOMAIN_ENGINE = r'''import Foundation
import JZCore

public actor RecognizeEngine: RecognizeControlling {
    private let search: any SearchServing
    private let capture: any RecognizeAudioCapturePort
    private let diagnostics: (any DiagnosticsPort)?
    private var state: RecognizeState = .idle

    public init(search: any SearchServing,
                capture: any RecognizeAudioCapturePort,
                diagnostics: (any DiagnosticsPort)? = nil) {
        self.search = search
        self.capture = capture
        self.diagnostics = diagnostics
    }

    public func state() async -> RecognizeState { state }

    public func start(seconds: Int) async {
        do {
            try await capture.startCapture()
        } catch {
            diagnostics?.record("recognize.capture.failed", level: .error)
        }
        let candidates: [RecognizeCandidate] = []
        let ordered = RecognizeRules.orderedCandidates(kugou: candidates, netease: [])
        for candidate in ordered {
            let query = IdentityEngine.baseTitle(candidate.title)
            let request = SearchRequest(
                text: query,
                scope: .all,
                page: 1,
                limit: 20,
                recordHistory: false
            )
            let outcome = await search.search(request)
            if let matched = RecognizeRules.resolve(candidate: candidate, songs: outcome.songs) {
                _ = matched
            }
            let pool = Dictionary(uniqueKeysWithValues: outcome.songs.map { ($0.id, $0) })
            if let fallback = RecognizeRules.fallbackOriginal(candidates: ordered, resolved: pool) {
                _ = fallback.track
            }
        }
    }

    public func history() async -> [DisplayedTrack] { [] }
}
'''

GREEN_DOMAIN_PORTS = r'''import Foundation
import JZCore

public protocol RecognizeHistoryProbe: Sendable {
    func history() async -> [DisplayedTrack]
}
'''

GREEN_AUDIO_CAPTURE = r'''import Foundation
#if canImport(AVFoundation)
import AVFoundation
#endif

#if canImport(AVFoundation)
public final class RecognizeAudioCaptureLive: RecognizeAudioCapturePort, @unchecked Sendable {
    private let session: AudioSessionLive
    private let lock = NSLock()
    private var engine: AVAudioEngine?
    private var pcm = Data()
    private var peak: Float = 0

    public func requestPermission() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }

    public func startCapture() async throws(AppFailure) {
        try await session.beginRecognitionCapture()
        let engine = AVAudioEngine()
        let input = engine.inputNode
        input.installTap(onBus: 0, bufferSize: 4096, format: nil) { [weak self] buffer, _ in
            self?.consume(buffer)
        }
        do {
            try engine.start()
        } catch {
            throw AppFailure.unknown("recognize-engine")
        }
    }

    private func consume(_ buffer: AVAudioPCMBuffer) {
        let chunk = Data(bytes: buffer.audioBufferList, count: 16)
        lock.lock()
        pcm.append(chunk)
        peak = max(peak, 0)
        lock.unlock()
    }
}
#endif
'''

GREEN_PLATFORM_FINGERPRINT = r'''import Foundation
import WebKit
import JZCore

public final class NeteaseFingerprintLive: NSObject, RecognizeFingerprintEncoding, WKScriptMessageHandler {
    private let diagnostics: (any DiagnosticsPort)?
    private var web: WKWebView?

    public func prepare() async {
        let controller = WKUserContentController()
        controller.add(self, name: "AndroidBridge")
        let configuration = WKWebViewConfiguration()
        configuration.userContentController = controller
        let view = WKWebView(frame: .zero, configuration: configuration)
        web = view
    }

    private func waitForSignal() async throws {
        try await Task.sleep(for: .milliseconds(50))
    }

    public func userContentController(_ userContentController: WKUserContentController,
                                      didReceive message: WKScriptMessage) {
        diagnostics?.record("recognize.fingerprint.message", level: .debug)
    }

    private func encode() async -> Result<String, AppFailure> {
        do {
            try await waitForSignal()
            return .success("fp")
        } catch is CancellationError {
            return .failure(.unknown("recognize-fingerprint-cancelled"))
        } catch {
            diagnostics?.record("recognize.fingerprint.failed", level: .error)
            return .failure(.unknown("recognize-fingerprint"))
        }
    }
}
'''

GREEN_PLATFORM_SETTINGS = r'''import Foundation
import UIKit

public final class SystemSettingsOpeningLive: SystemSettingsOpening, @unchecked Sendable {
    @MainActor
    public func openAppSettings() async {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        _ = await UIApplication.shared.open(url, options: [:])
    }
}
'''

GREEN_PLATFORM_TICKER = r'''import Foundation

public final class RecognizeTickerLive: RecognizeTicking, @unchecked Sendable {
    public func tick() async throws {
        do {
            try await Task.sleep(for: .seconds(1))
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw AppFailure.unknown("recognize-ticker")
        }
    }
}
'''

GREEN_FEATURES_MODEL = r'''import Foundation
import Observation
import JZCore
import JZDomain

@MainActor
@Observable
public final class RecognizeModel {
    public private(set) var state: RecognizeState = .idle
    public private(set) var history: [DisplayedTrack] = []
    private let engine: any RecognizeControlling
    private let starter: any QueueStarting
    private let settings: SettingsStore
    private let settingsOpener: any SystemSettingsOpening

    public init(engine: any RecognizeControlling,
                starter: any QueueStarting,
                settings: SettingsStore,
                settingsOpener: any SystemSettingsOpening) {
        self.engine = engine
        self.starter = starter
        self.settings = settings
        self.settingsOpener = settingsOpener
    }

    public func playMain() async {
        guard case .result(let result) = state, let main = result.main else { return }
        let others = result.others.map { $0.track }
        _ = await starter.play(from: [main] + others, tapped: main.id, origin: .recognize)
    }

    public func playMainDirect() async {
        guard case .result(let result) = state, let main = result.main else { return }
        _ = await starter.play(from: [main] + result.others.map { $0.track },
                               tapped: main.id, origin: .recognize)
    }

    public func playOther(_ id: TrackID) async {
        guard case .result(let result) = state else { return }
        _ = await starter.play(from: result.others.map { $0.track }, tapped: id, origin: .recognize)
    }

    public func playHistory(_ id: TrackID) async {
        _ = await starter.play(from: history, tapped: id, origin: .recognize)
    }

    public func playTwo(_ first: DisplayedTrack, _ second: DisplayedTrack) async {
        _ = await starter.play(from: [first, second], tapped: first.id, origin: .recognize)
    }

    public func playOthersColumn(_ id: TrackID) async {
        guard case .result(let result) = state else { return }
        _ = await starter.play(from: result.others.map(\.track), tapped: id, origin: .recognize)
    }

    public func badge() -> String? {
        RecognizeCopy.badgeOriginal
    }

    public func copy(_ failure: RecognizeFailure) -> String {
        FailureCopy.recognizeNoMatchTitle
    }

    public func openSettings() async {
        await settingsOpener.openAppSettings()
    }

    public func leave() async {
        await engine.cancel()
    }
}
'''

GREEN_APP_DEMO = r'''#if DEBUG
import Foundation
import JZCore
import JZDomain

enum DemoRecognize {
    static var singleChannel: Bool {
        ProcessInfo.processInfo.environment["JZ_RECOGNIZE_SINGLE_CHANNEL"] == "1"
    }

    static var fastTicker: Bool {
        ProcessInfo.processInfo.environment["JZ_RECOGNIZE_FAST"] == "1"
    }

    static func makeEngine(search: SearchEngine,
                           session: AudioSessionLive) -> RecognizeEngine {
        let capture = RecognizeAudioCaptureLive(session: session)
        let fingerprint = NeteaseFingerprintLive()
        _ = fingerprint
        return RecognizeEngine(search: search, capture: capture)
    }
}
#endif
'''

GREEN_APP_CONTAINER = r'''import Foundation
import JZCore
import JZDomain

@MainActor
enum AppContainerRecognize {
    static func makeEngine(search: SearchEngine, session: AudioSessionLive) -> RecognizeEngine {
        let capture = RecognizeAudioCaptureLive(session: session)
        let fingerprint = NeteaseFingerprintLive()
        _ = fingerprint
        return RecognizeEngine(search: search, capture: capture)
    }
}
'''

GREEN_UITESTS = r'''import XCTest

final class RecognizeUITests: XCTestCase {
    func testRecognizeDemo() throws {
        let value = try? JSONSerialization.data(withJSONObject: [])
        let label = "原唱"
        let demo = "JZ_RECOGNIZE_SINGLE_CHANNEL"
        let engine = SearchEngine(adapters: [])
        _ = (value, label, demo, engine)
    }
}
'''

GREEN_TESTS = r'''import XCTest
@testable import JZCore

final class RecognizeEngineTests: XCTestCase {
    func testDemo() {
        let value = try? Data(contentsOf: URL(fileURLWithPath: "/tmp/x"))
        let badge = "原唱"
        let demo = "DemoRecognize"
        let row = DisplayedTrack(id: TrackID(platform: "kuwo", raw: "1"), title: "晴天",
                                 artists: ["周杰伦"], album: "叶惠美", duration: 269,
                                 coverURL: nil, platform: .kuwo)
        _ = (value, badge, demo, row)
    }
}
'''

GREEN_COMMENTS_FEATURES = r'''import Foundation

// 旧实现：SearchEngine / IdentityEngine.verdict / RecognizeRules.pick / PlayQueue(items:) / DisplayedTrack(
// AVAudioEngine() / AVAudioApplication / WKWebView() / openSettingsURLString / Task.sleep / Timer / try?
// 原唱 / DemoRecognize 只在 App
/* 块注释：FileManager / UserDefaults / Data(contentsOf:) / play(from: [main]) / score / memberScore */
let note = "SearchEngine SearchRequest IdentityEngine try? AVAudioEngine= AVAudioApplication FileManager UserDefaults"
let codeTokens = "score memberScore fuse play(from: [main]) Task.sleep"
let multi = """
SearchEngine() PlayQueue(items:) DisplayedTrack( try? AVAudioFile(
"""
'''

GREEN_COMMENTS_DOMAIN = r'''import Foundation

// IdentityEngine.verdict / IdentityEngine.singerMatches 只许在 RecognizeRules；SearchEngine 只在 App 组合根
let note = "IdentityEngine.verdict IdentityEngine.singerMatches RecognizeRules.pick SearchEngine try? catch {}"
'''

GREEN_PACKAGE_COMMENT = r'''import Foundation

// DemoRecognize / JZ_RECOGNIZE_ 只在 App / UITests / Tests
public enum StreamCommentProbe {}
'''

GREEN_ESCAPE_FEATURES = r'''import Foundation

enum RecognizeModelProbe {
    static func probe() async throws {
        let engine = SearchEngine(adapters: []) // gate-g24-ok 验收探针，M7 收口删除
        let ok = AVAudioApplication.requestRecordPermission // gate-g24-ok 验收探针，M7 收口删除
        try await Task.sleep(for: .seconds(1)) // gate-g24-ok 验收探针，M7 收口删除
        let demo = "DemoRecognize" // gate-g24-ok 验收探针，M7 收口删除
        _ = await starter.play(from: [main], tapped: main.id, origin: .recognize) // gate-g24-ok 验收探针，M7 收口删除
        _ = (engine, ok, demo)
    }
}
'''

GREEN_ESCAPE_DOMAIN = r'''import Foundation

actor RecognizeEngineProbe {
    func probe() async {
        let score = 0 // gate-g24-ok 验收探针，M7 收口删除
        let badge = "原唱" // gate-g24-ok 验收探针，M7 收口删除
        let fm = FileManager.default // gate-g24-ok 验收探针，M7 收口删除
        let ok = IdentityEngine.singerMatches([], []) // gate-g24-ok 验收探针，M7 收口删除
        let req = SearchRequest(text: "x") // gate-g24-ok 验收探针，M7 收口删除
        _ = (badge, fm, ok, req)
    }
}
'''

GREEN_ESCAPE_AUDIO = r'''import Foundation

func escapeProbe(_ url: URL) {
    let file = AVAudioFile(forWriting: url, settings: [:]) // gate-g24-ok 验收探针，M7 收口删除
    _ = file
}
'''

# ---------------------------------------------------------------------------
# R1 红样本
# ---------------------------------------------------------------------------

RED_R1_ALL = r'''import Foundation

public enum RecognizeRules {
    public static let memberScore = 1
    public static let RecognizeScore = 2
    public static let fuseCandidates = 3
    public static let fuse = 4
    public static let candidateScore = 5
    public static let scoreWeight = 6
    public static let rankingScore = 7
    public static let reRank = 8
    public static let rerank = 9
    public static let rescore = 10
    public static let score = 11
    public static let scores = 12

    public static func resolve(candidate: RecognizeCandidate,
                               songs: [DisplayedTrack]) -> DisplayedTrack? {
        let verdict = IdentityEngine.verdict(candidate.recordingRef, candidate.recordingRef,
                                             tolerance: DurationTolerance.recognizePrimary)
        _ = verdict
        return songs.first
    }
}
'''

RED_R1_DOMAIN = r'''import Foundation

actor RecognizeEngineProbe {
    func pick(kugou: [RecognizeCandidate]) -> [RecognizeCandidate] {
        let score = kugou.first?.rank ?? 0
        return kugou
    }
}
'''

# ---------------------------------------------------------------------------
# R2 红样本
# ---------------------------------------------------------------------------

RED_R2_FEATURES_SEARCH_ENGINE = r'''import Foundation
import JZDomain

func resolveByHand() {
    let engine = SearchEngine(adapters: [], history: nil)
    _ = engine
}
'''

RED_R2_FEATURES_RECOGNIZE_ENGINE = r'''import Foundation
import JZDomain

func makeEngine() {
    let engine = RecognizeEngine(search: search)
    _ = engine
}
'''

RED_R2_FEATURES_SEARCH_SERVING = r'''import Foundation
import JZDomain

func wire(_ search: any SearchServing) {
    _ = search
}
'''

RED_R2_FEATURES_SEARCH_REQUEST = r'''import Foundation
import JZDomain

func request() {
    let request = SearchRequest(text: "晴天")
    _ = request
}
'''

RED_R2_FEATURES_RULES = r'''import Foundation
import JZCore

func order() {
    let ordered = RecognizeRules.orderedCandidates(kugou: [], netease: [])
    _ = ordered
}
'''

RED_R2_FEATURES_IDENTITY = r'''import Foundation
import JZCore

func same(_ a: [String], _ b: [String]) -> Bool {
    IdentityEngine.singerMatches(a, b)
}
'''

RED_R2_FEATURES_ADAPTERS = r'''import Foundation
import JZDomain

func adapters(session: AudioSessionLive) {
    let capture = RecognizeAudioCaptureLive(session: session)
    let fingerprint = NeteaseFingerprintLive()
    _ = (capture, fingerprint)
}
'''

RED_R2_FEATURES_QUEUE = r'''import Foundation
import JZCore

func queues(_ tracks: [DisplayedTrack], _ id: TrackID) {
    let queue = QueueFactory.make(visible: tracks, tapped: id, origin: .recognize)
    let direct = PlayQueue(items: tracks, origin: .recognize)
    _ = (queue, direct)
}
'''

RED_R2_SINGLE_PLAY_FEATURES = r'''import Foundation
import JZCore

@MainActor
func playSingle(_ main: DisplayedTrack, _ starter: any QueueStarting) async {
    _ = await starter.play(from: [main], tapped: main.id, origin: .recognize)
}
'''

RED_R2_SINGLE_PLAY_DOMAIN = r'''import Foundation
import JZCore

func playSingle(_ main: DisplayedTrack) async {
    _ = await starter.play(from: [main])
}
'''

RED_R2_DOMAIN_PLAYQUEUE = r'''import Foundation
import JZCore

func makeQueue(_ tracks: [DisplayedTrack]) {
    let queue = PlayQueue(items: tracks, origin: .recognize)
    _ = queue
}
'''

RED_R2_DOMAIN_QUEUEFACTORY = r'''import Foundation
import JZCore

func makeQueue(_ tracks: [DisplayedTrack], _ id: TrackID) {
    let queue = QueueFactory.make(visible: tracks, tapped: id, origin: .recognize)
    _ = queue
}
'''

RED_R2_DOMAIN_DISPLAYED = r'''import Foundation
import JZCore

func makeRow(_ id: TrackID) -> DisplayedTrack {
    DisplayedTrack(id: id, title: "晴天", artists: ["周杰伦"], album: "叶惠美",
                   duration: 269, coverURL: nil, platform: .kuwo)
}
'''

RED_R2_DOMAIN_SEARCH_ENGINE = r'''import Foundation
import JZDomain

func makeSearch() {
    let engine = SearchEngine(adapters: [], history: nil)
    _ = engine
}
'''

RED_R2_DOMAIN_OLD_PICK = r'''import Foundation
import JZCore

func pick(_ candidate: RecognizeCandidate, _ songs: [DisplayedTrack]) -> DisplayedTrack? {
    RecognizeRules.pick(candidate: candidate, songs: songs)
}
'''

RED_R2_DOMAIN_IDENTITY_SINGER = r'''import Foundation
import JZCore

func same(_ candidate: RecognizeCandidate, _ song: DisplayedTrack) -> Bool {
    IdentityEngine.singerMatches(candidate.artists, song.artists)
}
'''

RED_R2_DOMAIN_IDENTITY_VERDICT = r'''import Foundation
import JZCore

func verdict(_ candidate: RecognizeCandidate, _ song: DisplayedTrack) -> Bool {
    IdentityEngine.verdict(candidate.recordingRef, song.recordingRef,
                           tolerance: DurationTolerance.recognizePrimary).isSame
}
'''

RED_R2_DOMAIN_SEARCH_REQUEST_DEFAULT = r'''import Foundation
import JZDomain

func request() {
    let request = SearchRequest(text: "晴天")
    _ = request
}
'''

RED_R2_DOMAIN_SEARCH_REQUEST_TRUE = r'''import Foundation
import JZDomain

func request() {
    let request = SearchRequest(text: "晴天", scope: .all, page: 1, limit: 20, recordHistory: true)
    _ = request
}
'''

RED_R2_DOMAIN_SEARCH_REQUEST_VAR = r'''import Foundation
import JZDomain

func request(flag: Bool) {
    let request = SearchRequest(
        text: "晴天",
        recordHistory: flag
    )
    _ = request
}
'''

RED_R2_RESOLVER_NO_IDENTITY = r'''import Foundation

public enum RecognizeRules {
    public static let tolerance = DurationTolerance.recognizePrimary

    public static func resolve(candidate: RecognizeCandidate,
                               songs: [DisplayedTrack]) -> DisplayedTrack? {
        songs.first
    }
}
'''

RED_R2_RESOLVER_NO_TOLERANCE = r'''import Foundation

public enum RecognizeRules {
    public static func resolve(candidate: RecognizeCandidate,
                               songs: [DisplayedTrack]) -> DisplayedTrack? {
        for song in songs {
            let verdict = IdentityEngine.verdict(candidate.recordingRef, song.recordingRef)
            if verdict.isSame { return song }
        }
        return nil
    }

    public static func fallbackOriginal(candidates: [RecognizeCandidate],
                                        resolved: [TrackID: DisplayedTrack])
        -> (candidate: RecognizeCandidate, track: DisplayedTrack)? {
        nil
    }
}
'''

RED_R2_RESOLVER_MISSING_MODELS = r'''import Foundation

public struct RecognizeCandidate: Equatable, Sendable {
    public let title: String
}
'''

RED_R2_RESOLVER_ALIAS_UNBOUND = r'''import Foundation

public enum RecognizeRules {
    public static func resolve(candidate: RecognizeCandidate,
                               songs: [DisplayedTrack]) -> DisplayedTrack? {
        for song in songs {
            let verdict = IdentityEngine.verdict(candidate.recordingRef, song.recordingRef,
                                                 tolerance: RecognizePolicies.durationTolerance)
            if verdict.isSame { return song }
        }
        return nil
    }
}
'''

RED_POLICY_UNBOUND = r'''import Foundation

public enum RecognizePolicies {
    public static let durationTolerance = DurationTolerance.sameRecording
}
'''

# ---------------------------------------------------------------------------
# R3 红样本
# ---------------------------------------------------------------------------

RED_R3_AUDIO_IN_FEATURES = r'''import Foundation

func requestMic() async -> Bool {
    await withCheckedContinuation { continuation in
        AVAudioApplication.requestRecordPermission { granted in
            continuation.resume(returning: granted)
        }
    }
}
'''

RED_R3_AVENGINE_IN_DOMAIN = r'''import Foundation

func mic() {
    let engine = AVAudioEngine()
    _ = engine
}
'''

RED_R3_WEBKIT_IN_NETWORK = r'''import Foundation
import WebKit

final class KugouRecognizeAdapterProbe {
    func makeWeb() -> WKWebView {
        WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
    }
}
'''

RED_R3_SETTINGS_IN_FEATURES = r'''import Foundation
import UIKit

func openSettings() {
    if let url = URL(string: UIApplication.openSettingsURLString) {
        UIApplication.shared.open(url)
    }
}
'''

# ---------------------------------------------------------------------------
# R4 红样本
# ---------------------------------------------------------------------------

RED_R4_AVAFILE_CAPTURE = r'''import Foundation
import AVFoundation

func writeRecording(_ url: URL) throws {
    let file = try AVAudioFile(forWriting: url, settings: [:])
    _ = file
}
'''

RED_R4_FILEMANAGER_DOMAIN = r'''import Foundation

func storePath() -> URL {
    FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
}
'''

RED_R4_HISTORY_PATH_FEATURE = r'''import Foundation

enum RecognizeHistoryPath {
    static let history = "Data/RecognizeHistory.json"
}
'''

RED_R4_USERDEFAULTS_FEATURE = r'''import Foundation

func remember() {
    UserDefaults.standard.set(true, forKey: "recognize.onboarded")
}
'''

RED_R4_DATA_CONTENTS_PLATFORM = r'''import Foundation

func loadAsset(_ url: URL) -> Data? {
    Data(contentsOf: url)
}
'''

RED_R4_WRITE_TO_AUDIO = r'''import Foundation

func persist(_ data: Data, _ url: URL) throws {
    try data.write(to: url)
}
'''

RED_R4_FILESTORE_DOMAIN = r'''import Foundation

func readHistory(_ store: FileStore) {
    _ = store
}
'''

RED_R4_APPSTORAGE_FEATURE = r'''import SwiftUI

struct RecognizeOnboardingProbe {
    @AppStorage("recognize.onboarded") var onboarded = false
}
'''

# ---------------------------------------------------------------------------
# R5 红样本
# ---------------------------------------------------------------------------

RED_R5_FEATURES_DELAY = r'''import Foundation

func listen() async throws {
    try await Task.sleep(for: .seconds(1))
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) {}
    _ = Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { _ in }
    _ = ContinuousClock()
}
'''

RED_R5_DOMAIN_TRYQ = r'''import Foundation

func decode(_ data: Data) -> [String]? {
    try? JSONDecoder().decode([String].self, from: data)
}
'''

RED_R5_DOMAIN_EMPTY_CATCH = r'''import Foundation

func load() {
    do {
        try something()
    } catch {}
}
'''

RED_R5_DOMAIN_MULTILINE_CATCH = r'''import Foundation

func load() {
    do {
        try something()
    } catch {
    }
}
'''

RED_R5_PLATFORM_EMPTY_CATCH = r'''import Foundation

func tick() async {
    do {
        try await Task.sleep(for: .seconds(1))
    } catch {}
}
'''

RED_R5_AUDIO_TRYQ = r'''import Foundation

func snapshot(_ data: Data) -> Data? {
    try? data
}
'''

# ---------------------------------------------------------------------------
# R6 红样本
# ---------------------------------------------------------------------------

RED_R6_FEATURE_ORIGINAL = r'''import Foundation

func badge() -> String {
    "原唱"
}
'''

RED_R6_DOMAIN_ORIGINAL = r'''import Foundation

func evidence(for name: String) -> String {
    "翻唱 · 原唱：\(name)"
}
'''

RED_R6_ADAPTER_ORIGINAL = r'''import Foundation

enum KugouRecognizeAdapterProbe {
    static let label = "原唱"
}
'''

RED_R6_MULTILINE = r'''import Foundation

let banner = """
这是说明：
原唱
"""
'''

# ---------------------------------------------------------------------------
# R7 红样本
# ---------------------------------------------------------------------------

RED_R7_DEMO_IN_DOMAIN = r'''import Foundation

enum DemoRecognize {
    static let enabled = true
}
'''

RED_R7_ENV_IN_CORE = r'''import Foundation

enum RecognizeCopyProbe {
    static let demo = ProcessInfo.processInfo.environment["JZ_RECOGNIZE_SINGLE_CHANNEL"]
}
'''

RED_R7_DEMO_IN_FEATURES = r'''import Foundation

let demo = "DemoRecognize"
'''

RED_R7_ENV_IN_AUDIO = r'''import Foundation

let mode = "JZ_RECOGNIZE_FAST"
'''

# ---------------------------------------------------------------------------
# 逃逸红样本
# ---------------------------------------------------------------------------

RED_ESC_BARE_R2 = r'''import Foundation

let engine = SearchEngine(adapters: []) // gate-g24-ok
'''

RED_ESC_PREV_LINE_R2 = r'''import Foundation

// gate-g24-ok 上一行写标记（带理由）不算逃逸
let engine = SearchEngine(adapters: [])
'''

RED_ESC_IN_STRING_R2 = r'''import Foundation

let note = "// gate-g24-ok 理由写在字符串里不算逃逸"; let engine = SearchEngine(adapters: [])
'''

RED_ESC_IN_BLOCK_COMMENT_R2 = r'''import Foundation

/* // gate-g24-ok 理由写在块注释里不算逃逸 */ let engine = SearchEngine(adapters: [])
'''

RED_ESC_OTHER_GATE_R2 = r'''import Foundation

let engine = SearchEngine(adapters: []) // gate-g22-ok 其它闸的逃逸不放行 G24
'''

RED_ESC_BARE_R6 = r'''import Foundation

let badge = "原唱" // gate-g24-ok
'''

RED_ESC_PREV_LINE_R6 = r'''import Foundation

// gate-g24-ok 上一行写标记（带理由）不算逃逸
let badge = "原唱"
'''

RED_ESC_IN_STRING_R6 = r'''import Foundation

let note = "// gate-g24-ok 理由"; let badge = "原唱"
'''

RED_ESC_OTHER_GATE_R6 = r'''import Foundation

let badge = "原唱" // gate-g22-ok 其它闸的逃逸不放行 G24
'''

RED_ESC_BARE_R7 = r'''import Foundation

let demo = DemoRecognize.self // gate-g24-ok
'''

# ---------------------------------------------------------------------------
# 运行器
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
    """期望的 `path:line: [G24]` 位置串。"""
    return f"{rel}:{_line_of(sample, needle)}: [G24]"


STATS = {"red": 0, "green": 0}


def _check_red_tree(failures: list[str], name: str, files: dict[str, str],
                    needles: list[str], expect_count: int | None = None) -> None:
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
        if expect_count is not None:
            actual = out.count(": [G24]")
            if actual != expect_count:
                failures.append(f"{name} 违规条数不对：期望 {expect_count}，实际 {actual}\n{out[:800]}")


def _check_red(failures: list[str], name: str, rel: str, sample: str, *needles: str,
               expect_count: int | None = None) -> None:
    _check_red_tree(failures, name, {rel: sample}, list(needles), expect_count)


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

    # ================= R1：免打分 / 官方序 =================
    rel = CORE_RULES_REL
    _check_red(
        failures, "R1AllTokens", rel, RED_R1_ALL,
        _at(rel, RED_R1_ALL, "let memberScore"),
        _at(rel, RED_R1_ALL, "let RecognizeScore"),
        _at(rel, RED_R1_ALL, "let fuseCandidates"),
        _at(rel, RED_R1_ALL, "let fuse ="),
        _at(rel, RED_R1_ALL, "let candidateScore"),
        _at(rel, RED_R1_ALL, "let scoreWeight"),
        _at(rel, RED_R1_ALL, "let rankingScore"),
        _at(rel, RED_R1_ALL, "let reRank"),
        _at(rel, RED_R1_ALL, "let rerank"),
        _at(rel, RED_R1_ALL, "let rescore"),
        _at(rel, RED_R1_ALL, "let score ="),
        _at(rel, RED_R1_ALL, "let scores ="),
        "打分/重排", "FR-REC-003", "gate-g24-ok", expect_count=12,
    )
    rel = f"{DOMAIN_RECOGNIZE}/RecognizeEngine.swift"
    _check_red(
        failures, "R1DomainScore", rel, RED_R1_DOMAIN,
        _at(rel, RED_R1_DOMAIN, "let score ="), "打分/重排", "gate-g24-ok", expect_count=1,
    )

    # ================= R2：主结果同源 / 不重搜 / 整列队列 =================
    rel = f"{FEATURES_RECOGNIZE}/RecognizeModel.swift"
    _check_red(
        failures, "R2FeaturesSearchEngine", rel, RED_R2_FEATURES_SEARCH_ENGINE,
        _at(rel, RED_R2_FEATURES_SEARCH_ENGINE, "SearchEngine("), "JZFeatures", "gate-g24-ok",
        expect_count=1,
    )
    _check_red(
        failures, "R2FeaturesRecognizeEngine", rel, RED_R2_FEATURES_RECOGNIZE_ENGINE,
        _at(rel, RED_R2_FEATURES_RECOGNIZE_ENGINE, "RecognizeEngine("), "JZFeatures", "FR-REC-006",
        expect_count=1,
    )
    _check_red(
        failures, "R2FeaturesSearchServing", rel, RED_R2_FEATURES_SEARCH_SERVING,
        _at(rel, RED_R2_FEATURES_SEARCH_SERVING, "any SearchServing"), "JZFeatures",
        expect_count=1,
    )
    _check_red(
        failures, "R2FeaturesSearchRequest", rel, RED_R2_FEATURES_SEARCH_REQUEST,
        _at(rel, RED_R2_FEATURES_SEARCH_REQUEST, "SearchRequest("), "JZFeatures",
        expect_count=1,
    )
    _check_red(
        failures, "R2FeaturesRules", rel, RED_R2_FEATURES_RULES,
        _at(rel, RED_R2_FEATURES_RULES, "RecognizeRules.orderedCandidates"), "JZFeatures",
        expect_count=1,
    )
    _check_red(
        failures, "R2FeaturesIdentity", rel, RED_R2_FEATURES_IDENTITY,
        _at(rel, RED_R2_FEATURES_IDENTITY, "IdentityEngine.singerMatches"), "JZFeatures",
        expect_count=1,
    )
    _check_red(
        failures, "R2FeaturesAdapters", rel, RED_R2_FEATURES_ADAPTERS,
        _at(rel, RED_R2_FEATURES_ADAPTERS, "RecognizeAudioCaptureLive("),
        _at(rel, RED_R2_FEATURES_ADAPTERS, "NeteaseFingerprintLive()"),
        "JZFeatures", expect_count=2,
    )
    _check_red(
        failures, "R2FeaturesQueue", rel, RED_R2_FEATURES_QUEUE,
        _at(rel, RED_R2_FEATURES_QUEUE, "QueueFactory.make"),
        _at(rel, RED_R2_FEATURES_QUEUE, "PlayQueue(items:"),
        "JZFeatures", "G16", expect_count=2,
    )
    _check_red(
        failures, "R2SinglePlayFeatures", rel, RED_R2_SINGLE_PLAY_FEATURES,
        _at(rel, RED_R2_SINGLE_PLAY_FEATURES, "starter.play(from: [main],"),
        "单元素数组起播", "FR-REC-011", "G16", expect_count=1,
    )

    rel = f"{DOMAIN_RECOGNIZE}/RecognizeEngine.swift"
    _check_red(
        failures, "R2SinglePlayDomain", rel, RED_R2_SINGLE_PLAY_DOMAIN,
        _at(rel, RED_R2_SINGLE_PLAY_DOMAIN, "starter.play(from: [main])"),
        "单元素数组起播", expect_count=1,
    )
    _check_red(
        failures, "R2DomainPlayQueue", rel, RED_R2_DOMAIN_PLAYQUEUE,
        _at(rel, RED_R2_DOMAIN_PLAYQUEUE, "PlayQueue(items:"), "Domain 识曲层", "FR-REC-011",
        expect_count=1,
    )
    _check_red(
        failures, "R2DomainQueueFactory", rel, RED_R2_DOMAIN_QUEUEFACTORY,
        _at(rel, RED_R2_DOMAIN_QUEUEFACTORY, "QueueFactory.make"), "Domain 识曲层", "G16",
        expect_count=1,
    )
    _check_red(
        failures, "R2DomainDisplayedTrack", rel, RED_R2_DOMAIN_DISPLAYED,
        _at(rel, RED_R2_DOMAIN_DISPLAYED, "DisplayedTrack(id:"), "DisplayedTrack", "FR-REC-006",
        expect_count=1,
    )
    _check_red(
        failures, "R2DomainSearchEngine", rel, RED_R2_DOMAIN_SEARCH_ENGINE,
        _at(rel, RED_R2_DOMAIN_SEARCH_ENGINE, "SearchEngine(adapters:"), "SearchEngine", "SearchServing",
        expect_count=1,
    )
    _check_red(
        failures, "R2DomainOldPick", rel, RED_R2_DOMAIN_OLD_PICK,
        _at(rel, RED_R2_DOMAIN_OLD_PICK, "RecognizeRules.pick"), "RecognizeRules.pick",
        "RecognizeRules.resolve", expect_count=1,
    )
    _check_red(
        failures, "R2DomainIdentitySinger", rel, RED_R2_DOMAIN_IDENTITY_SINGER,
        _at(rel, RED_R2_DOMAIN_IDENTITY_SINGER, "IdentityEngine.singerMatches"),
        "IdentityEngine.baseTitle", "RecognizeRules.resolve", expect_count=1,
    )
    _check_red(
        failures, "R2DomainIdentityVerdict", rel, RED_R2_DOMAIN_IDENTITY_VERDICT,
        _at(rel, RED_R2_DOMAIN_IDENTITY_VERDICT, "IdentityEngine.verdict"),
        "IdentityEngine.baseTitle", expect_count=1,
    )
    _check_red(
        failures, "R2DomainSearchRequestDefault", rel, RED_R2_DOMAIN_SEARCH_REQUEST_DEFAULT,
        _at(rel, RED_R2_DOMAIN_SEARCH_REQUEST_DEFAULT, "SearchRequest(text:"),
        "recordHistory: false", "E7", expect_count=1,
    )
    _check_red(
        failures, "R2DomainSearchRequestTrue", rel, RED_R2_DOMAIN_SEARCH_REQUEST_TRUE,
        _at(rel, RED_R2_DOMAIN_SEARCH_REQUEST_TRUE, "recordHistory: true"),
        "recordHistory", expect_count=1,
    )
    _check_red(
        failures, "R2DomainSearchRequestVar", rel, RED_R2_DOMAIN_SEARCH_REQUEST_VAR,
        _at(rel, RED_R2_DOMAIN_SEARCH_REQUEST_VAR, "recordHistory: flag"),
        "字面量 `false`", "recordHistory", expect_count=1,
    )

    rel = CORE_RULES_REL
    _check_red(
        failures, "R2ResolverNoIdentity", rel, RED_R2_RESOLVER_NO_IDENTITY,
        f"{rel}:1: [G24]", "IdentityEngine", "R2e", expect_count=1,
    )
    _check_red(
        failures, "R2ResolverNoTolerance", rel, RED_R2_RESOLVER_NO_TOLERANCE,
        f"{rel}:1: [G24]", "DurationTolerance.recognizePrimary", "R2e", expect_count=1,
    )
    _check_red_tree(
        failures, "R2ResolverMissing", {f"{CORE}/RecognizeModels.swift": RED_R2_RESOLVER_MISSING_MODELS},
        [f"{CORE_RULES_REL}:1: [G24]", "找不到识曲规则文件", "G24 R2"],
        expect_count=1,
    )
    _check_red_tree(
        failures, "R2ResolverAliasUnbound", {
            CORE_RULES_REL: RED_R2_RESOLVER_ALIAS_UNBOUND,
            CORE_POLICY_REL: RED_POLICY_UNBOUND,
        },
        [f"{CORE_RULES_REL}:1: [G24]", "5s 时长闸", "RecognizePolicies.durationTolerance",
         "R2e"],
        expect_count=1,
    )

    # ================= R3：采集 / 指纹 / 开设置使用点唯一 =================
    rel = f"{FEATURES_RECOGNIZE}/RecognizeModel.swift"
    _check_red(
        failures, "R3AudioInFeatures", rel, RED_R3_AUDIO_IN_FEATURES,
        _at(rel, RED_R3_AUDIO_IN_FEATURES, "AVAudioApplication.requestRecordPermission"),
        "JZAudio", "FR-REC-002", "G24 R3", expect_count=1,
    )
    rel = f"{DOMAIN_RECOGNIZE}/RecognizeEngine.swift"
    _check_red(
        failures, "R3AudioEngineInDomain", rel, RED_R3_AVENGINE_IN_DOMAIN,
        _at(rel, RED_R3_AVENGINE_IN_DOMAIN, "AVAudioEngine()"), "JZAudio", "G24 R3",
        expect_count=1,
    )
    rel = f"{NET_RECOGNIZE}/KugouRecognizeAdapter.swift"
    _check_red(
        failures, "R3WebKitInNetwork", rel, RED_R3_WEBKIT_IN_NETWORK,
        _at(rel, RED_R3_WEBKIT_IN_NETWORK, "import WebKit"),
        _at(rel, RED_R3_WEBKIT_IN_NETWORK, "WKWebView(frame:"),
        "JZPlatform", "WebKit", "G24 R3", expect_count=2,
    )
    rel = f"{FEATURES_RECOGNIZE}/RecognizeModel.swift"
    _check_red(
        failures, "R3SettingsInFeatures", rel, RED_R3_SETTINGS_IN_FEATURES,
        _at(rel, RED_R3_SETTINGS_IN_FEATURES, "UIApplication.openSettingsURLString"),
        _at(rel, RED_R3_SETTINGS_IN_FEATURES, "UIApplication.shared.open"),
        "JZPlatform", "SystemSettingsOpening", "G24 R3", expect_count=2,
    )

    # ================= R4：录音只内存 / 唯一历史 =================
    rel = f"{AUDIO_RECOGNIZE}/RecognizeAudioCaptureLive.swift"
    _check_red(
        failures, "R4AVAudioFileCapture", rel, RED_R4_AVAFILE_CAPTURE,
        _at(rel, RED_R4_AVAFILE_CAPTURE, "AVAudioFile(forWriting:"), "内存", "NFR-PRIV-002",
        "G24 R4", expect_count=1,
    )
    rel = f"{DOMAIN_RECOGNIZE}/RecognizeEngine.swift"
    _check_red(
        failures, "R4FileManagerDomain", rel, RED_R4_FILEMANAGER_DOMAIN,
        _at(rel, RED_R4_FILEMANAGER_DOMAIN, "FileManager.default"), "G24 R4", expect_count=1,
    )
    _check_red(
        failures, "R4FileStoreDomain", rel, RED_R4_FILESTORE_DOMAIN,
        _at(rel, RED_R4_FILESTORE_DOMAIN, "FileStore"), "G24 R4", expect_count=1,
    )
    rel = f"{FEATURES_RECOGNIZE}/RecognizeModel.swift"
    _check_red(
        failures, "R4HistoryPathFeature", rel, RED_R4_HISTORY_PATH_FEATURE,
        _at(rel, RED_R4_HISTORY_PATH_FEATURE, "Data/RecognizeHistory.json"),
        "LibraryStore", "G24 R4", expect_count=1,
    )
    _check_red(
        failures, "R4UserDefaultsFeature", rel, RED_R4_USERDEFAULTS_FEATURE,
        _at(rel, RED_R4_USERDEFAULTS_FEATURE, "UserDefaults.standard"), "G24 R4", expect_count=1,
    )
    _check_red(
        failures, "R4AppStorageFeature", rel, RED_R4_APPSTORAGE_FEATURE,
        _at(rel, RED_R4_APPSTORAGE_FEATURE, "@AppStorage"), "G24 R4", expect_count=1,
    )
    rel = f"{PLATFORM_RECOGNIZE}/NeteaseFingerprintLive.swift"
    _check_red(
        failures, "R4DataContentsPlatform", rel, RED_R4_DATA_CONTENTS_PLATFORM,
        _at(rel, RED_R4_DATA_CONTENTS_PLATFORM, "Data(contentsOf:"), "G24 R4", expect_count=1,
    )
    rel = f"{AUDIO_RECOGNIZE}/RecognizeAudioCaptureLive.swift"
    _check_red(
        failures, "R4WriteToAudio", rel, RED_R4_WRITE_TO_AUDIO,
        _at(rel, RED_R4_WRITE_TO_AUDIO, "data.write(to:"), "G24 R4", expect_count=1,
    )

    # ================= R5：禁延时 / 禁吞错（识曲范围） =================
    rel = f"{FEATURES_RECOGNIZE}/RecognizeModel.swift"
    _check_red(
        failures, "R5FeaturesDelay", rel, RED_R5_FEATURES_DELAY,
        _at(rel, RED_R5_FEATURES_DELAY, "Task.sleep(for:"),
        _at(rel, RED_R5_FEATURES_DELAY, "asyncAfter"),
        _at(rel, RED_R5_FEATURES_DELAY, "Timer.scheduledTimer"),
        _at(rel, RED_R5_FEATURES_DELAY, "ContinuousClock"),
        "延时", "RecognizeTicking", "G24 R5", expect_count=4,
    )
    rel = f"{DOMAIN_RECOGNIZE}/RecognizeEngine.swift"
    _check_red(
        failures, "R5DomainTryQ", rel, RED_R5_DOMAIN_TRYQ,
        _at(rel, RED_R5_DOMAIN_TRYQ, "try? JSONDecoder"), "吞错", "G24 R5", expect_count=1,
    )
    _check_red(
        failures, "R5DomainEmptyCatch", rel, RED_R5_DOMAIN_EMPTY_CATCH,
        _at(rel, RED_R5_DOMAIN_EMPTY_CATCH, "catch {}"), "吞错", expect_count=1,
    )
    _check_red(
        failures, "R5DomainMultilineCatch", rel, RED_R5_DOMAIN_MULTILINE_CATCH,
        _at(rel, RED_R5_DOMAIN_MULTILINE_CATCH, "catch {"), "吞错", expect_count=1,
    )
    rel = f"{PLATFORM_RECOGNIZE}/RecognizeTickerLive.swift"
    _check_red(
        failures, "R5PlatformEmptyCatch", rel, RED_R5_PLATFORM_EMPTY_CATCH,
        _at(rel, RED_R5_PLATFORM_EMPTY_CATCH, "catch {}"), "吞错", "G24 R5", expect_count=1,
    )
    rel = f"{AUDIO_RECOGNIZE}/RecognizeAudioCaptureLive.swift"
    _check_red(
        failures, "R5AudioTryQ", rel, RED_R5_AUDIO_TRYQ,
        _at(rel, RED_R5_AUDIO_TRYQ, "try? data"), "吞错", expect_count=1,
    )

    # ================= R6：原唱字面量只在 JZCore =================
    rel = f"{FEATURES_RECOGNIZE}/RecognizeResultCard.swift"
    _check_red(
        failures, "R6FeatureOriginal", rel, RED_R6_FEATURE_ORIGINAL,
        _at(rel, RED_R6_FEATURE_ORIGINAL, '"原唱"'), "RecognizeCopy", "FR-REC-007", "G24 R6",
        expect_count=1,
    )
    rel = f"{DOMAIN_RECOGNIZE}/RecognizeEngine.swift"
    _check_red(
        failures, "R6DomainOriginal", rel, RED_R6_DOMAIN_ORIGINAL,
        _at(rel, RED_R6_DOMAIN_ORIGINAL, "原唱："), "RecognizeCopy", expect_count=1,
    )
    rel = f"{NET_RECOGNIZE}/KugouRecognizeAdapter.swift"
    _check_red(
        failures, "R6AdapterOriginal", rel, RED_R6_ADAPTER_ORIGINAL,
        _at(rel, RED_R6_ADAPTER_ORIGINAL, 'static let label = "原唱"'), "RecognizeCopy",
        expect_count=1,
    )
    rel = f"{FEATURES_RECOGNIZE}/RecognizeResultCard.swift"
    _check_red(
        failures, "R6MultilineOriginal", rel, RED_R6_MULTILINE,
        _at(rel, RED_R6_MULTILINE, "原唱"), "RecognizeCopy", expect_count=1,
    )

    # ================= R7：demo 隔离 =================
    rel = f"{DOMAIN_RECOGNIZE}/RecognizeEngine.swift"
    _check_red(
        failures, "R7DemoInDomain", rel, RED_R7_DEMO_IN_DOMAIN,
        _at(rel, RED_R7_DEMO_IN_DOMAIN, "enum DemoRecognize"), "DemoRecognize",
        "ios-v3/App", "G24 R7", expect_count=1,
    )
    _check_red_tree(
        failures, "R7EnvInCore", {
            f"{CORE}/RecognizeCopy.swift": RED_R7_ENV_IN_CORE,
            CORE_RULES_REL: GREEN_CORE_RULES,
            CORE_POLICY_REL: GREEN_POLICY,
        },
        [f"{CORE}/RecognizeCopy.swift:4: [G24]", "JZ_RECOGNIZE_", "G24 R7"],
        expect_count=1,
    )
    rel = f"{FEATURES_RECOGNIZE}/RecognizeModel.swift"
    _check_red(
        failures, "R7DemoInFeatures", rel, RED_R7_DEMO_IN_FEATURES,
        _at(rel, RED_R7_DEMO_IN_FEATURES, '"DemoRecognize"'), "DemoRecognize", "G24 R7",
        expect_count=1,
    )
    rel = f"{AUDIO_RECOGNIZE}/RecognizeAudioCaptureLive.swift"
    _check_red(
        failures, "R7EnvInAudio", rel, RED_R7_ENV_IN_AUDIO,
        _at(rel, RED_R7_ENV_IN_AUDIO, '"JZ_RECOGNIZE_FAST"'), "JZ_RECOGNIZE_", expect_count=1,
    )

    # ================= 逃逸：裸标记 / 上一行 / 字符串 / 块注释 / 其它闸 =================
    rel = f"{FEATURES_RECOGNIZE}/RecognizeModel.swift"
    _check_red(
        failures, "EscapeBareR2", rel, RED_ESC_BARE_R2,
        _at(rel, RED_ESC_BARE_R2, "SearchEngine(adapters:"), "JZFeatures", expect_count=1,
    )
    _check_red(
        failures, "EscapePrevLineR2", rel, RED_ESC_PREV_LINE_R2,
        _at(rel, RED_ESC_PREV_LINE_R2, "SearchEngine(adapters:"), "JZFeatures",
        expect_count=1,
    )
    _check_red(
        failures, "EscapeInStringR2", rel, RED_ESC_IN_STRING_R2,
        _at(rel, RED_ESC_IN_STRING_R2, "SearchEngine(adapters:"), "JZFeatures",
        expect_count=1,
    )
    _check_red(
        failures, "EscapeInBlockCommentR2", rel, RED_ESC_IN_BLOCK_COMMENT_R2,
        _at(rel, RED_ESC_IN_BLOCK_COMMENT_R2, "SearchEngine(adapters:"), "JZFeatures",
        expect_count=1,
    )
    _check_red(
        failures, "EscapeOtherGateR2", rel, RED_ESC_OTHER_GATE_R2,
        _at(rel, RED_ESC_OTHER_GATE_R2, "SearchEngine(adapters:"), "JZFeatures",
        expect_count=1,
    )
    _check_red(
        failures, "EscapeBareR6", rel, RED_ESC_BARE_R6,
        _at(rel, RED_ESC_BARE_R6, '"原唱"'), "RecognizeCopy", expect_count=1,
    )
    _check_red(
        failures, "EscapePrevLineR6", rel, RED_ESC_PREV_LINE_R6,
        _at(rel, RED_ESC_PREV_LINE_R6, '"原唱"'), "RecognizeCopy", expect_count=1,
    )
    _check_red(
        failures, "EscapeInStringR6", rel, RED_ESC_IN_STRING_R6,
        _at(rel, RED_ESC_IN_STRING_R6, '"原唱"'), "RecognizeCopy", expect_count=1,
    )
    _check_red(
        failures, "EscapeOtherGateR6", rel, RED_ESC_OTHER_GATE_R6,
        _at(rel, RED_ESC_OTHER_GATE_R6, '"原唱"'), "RecognizeCopy", expect_count=1,
    )
    _check_red(
        failures, "EscapeBareR7", rel, RED_ESC_BARE_R7,
        _at(rel, RED_ESC_BARE_R7, "DemoRecognize.self"), "DemoRecognize", expect_count=1,
    )

    # ================= 绿样本：合规写法不误伤 =================
    _check_green_tree(failures, "GreenCoreRulesAliasPolicy", {
        CORE_RULES_REL: GREEN_CORE_RULES,
        CORE_POLICY_REL: GREEN_POLICY,
        f"{CORE}/RecognizeCopy.swift": GREEN_RECOGNIZE_COPY,
        f"{CORE}/RecognizeModels.swift": GREEN_RECOGNIZE_MODELS,
    })
    _check_green(failures, "GreenCoreRulesLiteral", CORE_RULES_REL, GREEN_CORE_RULES_LITERAL)
    _check_green_tree(failures, "GreenSplitRulesFile", {
        f"{CORE}/RecognizeOrdering.swift": GREEN_SPLIT_RULES,
        f"{CORE}/RecognizeModels.swift": GREEN_RECOGNIZE_MODELS,
        CORE_POLICY_REL: GREEN_POLICY,
    })
    _check_green_tree(failures, "GreenDomainEngine", {
        f"{DOMAIN_RECOGNIZE}/RecognizeEngine.swift": GREEN_DOMAIN_ENGINE,
        f"{DOMAIN_RECOGNIZE}/RecognizePorts.swift": GREEN_DOMAIN_PORTS,
    })
    _check_green(failures, "GreenFeaturesModel",
                 f"{FEATURES_RECOGNIZE}/RecognizeModel.swift", GREEN_FEATURES_MODEL)
    _check_green(failures, "GreenAudioCapture",
                 f"{AUDIO_RECOGNIZE}/RecognizeAudioCaptureLive.swift", GREEN_AUDIO_CAPTURE)
    _check_green_tree(failures, "GreenPlatformFingerprintAndSettings", {
        f"{PLATFORM_RECOGNIZE}/NeteaseFingerprintLive.swift": GREEN_PLATFORM_FINGERPRINT,
        f"{PLATFORM_RECOGNIZE}/SystemSettingsOpeningLive.swift": GREEN_PLATFORM_SETTINGS,
        f"{PLATFORM_RECOGNIZE}/RecognizeTickerLive.swift": GREEN_PLATFORM_TICKER,
    })
    _check_green_tree(failures, "GreenAppDemoAndCompositionRoot", {
        f"{APP}/DemoRecognize.swift": GREEN_APP_DEMO,
        f"{APP}/AppContainerRecognize.swift": GREEN_APP_CONTAINER,
    })
    _check_green_tree(failures, "GreenOutOfScopeUITestsAndTests", {
        f"{UITESTS}/RecognizeUITests.swift": GREEN_UITESTS,
        f"{TESTS}/RecognizeEngineTests.swift": GREEN_TESTS,
    })
    _check_green_tree(failures, "GreenCommentsAndStrings", {
        f"{FEATURES_RECOGNIZE}/RecognizeComments.swift": GREEN_COMMENTS_FEATURES,
        f"{DOMAIN_RECOGNIZE}/RecognizeComments.swift": GREEN_COMMENTS_DOMAIN,
        f"{CORE}/Stream.swift": GREEN_PACKAGE_COMMENT,
    })
    _check_green_tree(failures, "GreenSameLineEscapes", {
        f"{FEATURES_RECOGNIZE}/RecognizeModel.swift": GREEN_ESCAPE_FEATURES,
        f"{DOMAIN_RECOGNIZE}/RecognizeEngine.swift": GREEN_ESCAPE_DOMAIN,
        f"{AUDIO_RECOGNIZE}/RecognizeAudioCaptureLive.swift": GREEN_ESCAPE_AUDIO,
    })
    _check_green_tree(failures, "GreenFullTree", {
        CORE_RULES_REL: GREEN_CORE_RULES,
        CORE_POLICY_REL: GREEN_POLICY,
        f"{CORE}/RecognizeCopy.swift": GREEN_RECOGNIZE_COPY,
        f"{CORE}/RecognizeModels.swift": GREEN_RECOGNIZE_MODELS,
        f"{DOMAIN_RECOGNIZE}/RecognizeEngine.swift": GREEN_DOMAIN_ENGINE,
        f"{DOMAIN_RECOGNIZE}/RecognizePorts.swift": GREEN_DOMAIN_PORTS,
        f"{AUDIO_RECOGNIZE}/RecognizeAudioCaptureLive.swift": GREEN_AUDIO_CAPTURE,
        f"{PLATFORM_RECOGNIZE}/NeteaseFingerprintLive.swift": GREEN_PLATFORM_FINGERPRINT,
        f"{PLATFORM_RECOGNIZE}/SystemSettingsOpeningLive.swift": GREEN_PLATFORM_SETTINGS,
        f"{PLATFORM_RECOGNIZE}/RecognizeTickerLive.swift": GREEN_PLATFORM_TICKER,
        f"{FEATURES_RECOGNIZE}/RecognizeModel.swift": GREEN_FEATURES_MODEL,
        f"{APP}/DemoRecognize.swift": GREEN_APP_DEMO,
        f"{APP}/AppContainerRecognize.swift": GREEN_APP_CONTAINER,
        f"{UITESTS}/RecognizeUITests.swift": GREEN_UITESTS,
        f"{TESTS}/RecognizeEngineTests.swift": GREEN_TESTS,
    })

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
        print("❌ G24 的考试没过：")
        for failure in failures:
            print("   · " + failure.splitlines()[0])
            for line in failure.splitlines()[1:]:
                print("     " + line)
        return 1

    print(f"✅ G24 考试全过（{STATS['red']} 组红样本 + {STATS['green']} 组绿样本 + 3 条环境断言；"
          "R1 免打分/官方序；R2 主结果同源/不重搜/History:false/单元素起播/Resolver 双闸；"
          "R3 采集/WebKit/去设置使用点唯一；R4 只内存/唯一历史；R5 Features 禁延时 + 识曲 Domain/Adapter 禁吞错；"
          "R6 原唱字面量只在 JZCore；R7 DemoRecognize/JZ_RECOGNIZE_ 不渗进产品包；"
          "逃逸：同行带理由绿、裸标记/上一行/字符串/块注释/其它闸标记仍红；"
          "空仓库/缺 ios-v3/根不存在 与既有闸一致）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
