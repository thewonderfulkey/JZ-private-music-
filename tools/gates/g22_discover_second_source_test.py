#!/usr/bin/env python3
"""G22 的考试：发现第二源必须红；唯一来源 / 合法注入 / 注释 / 字符串 / App·UITests 必须绿。

红样本（逐条对应闸的五条规则）：
  R1 `JZFeatures` 里六个缓存 token（约定 5 个 + 实际落盘的 `DiscoverCacheCodec`）各出现一次
     （计数恰 6，证明整词匹配不重复命中）；
  R2 `JZNetwork` 里六个缓存 token 各出现一次；
  R3 `JZFeatures/Discover/Home` 里 5 个策略/状态类型 + `.hidden` / `.stale` / `.failed` / `isEmpty`
     逐个被抓（计数恰 9）；
  R4 三个 Discover 目录：`JZDomain/Discover` 四个旧版 token、前缀变体（`hotSeedWordsV2` /
     `DiscoverCatalogEntry` / `guessKeywordsFor` / `guessSignatureFor`）、`JZNetwork/Discover` 两个、
     `JZFeatures/Discover/Shared` 两个；
  R5 全部 7 个产品包（JZCore / JZDomain / JZNetwork / JZPlatform / JZAudio / JZUI / JZFeatures）
     各一个样本（含 `DemoDiscoverServing` / `LegacyDemoDiscoverView` 等前缀/子串变体）；
     `JZDomain/Discover` 里的环境变量字符串与 `DemoDiscoverServing` 各单独红；
     `JZFeatures/Discover/Home` 里的 `JZ_DISCOVER_SLOW` / `JZ_DEMO` 字符串也红；
  逃逸：裸标记（无理由，五规则各一条）仍红；标记写在上一行（带理由）仍红；字符串 /
     多行字符串 / 块注释里的 `// gate-g22-ok 理由` 不算注释逃逸；其它闸的逃逸标记
     （`gate-g02-ok`）不放行 G22。
绿样本：
  `JZDomain/Discover` 的缓存实现与解析器；`JZPlatform` 的 `DiscoverCacheLive` 实现；
  `JZNetwork` 普通 HTTP 适配器；`JZFeatures` 注入 repository 的模型；`JZFeatures/Discover/Home`
  正常 switch `DiscoverSectionDisplay`（`.skeleton` / `.content` / `.failure`，注意 `.failure` 不红）；
  `JZFeatures/Discover/Detail` 正常使用 `.hidden` / `.stale` / `.failed` / `isEmpty` 与策略表；
  `JZCore/Policies` 策略表；注释 / 块注释 / 字符串 / 多行字符串里的 R1–R4 同形词不误伤；
  `ios-v3/App`（`AppContainer.swift` / `DemoDiscover.swift`）、`ios-v3/UITests`、
  `JZAudio/DemoPorts.swift`、`**/Tests/**` 不扫（`JZ_DEMO` / `JZ_DISCOVER_FAIL` / `DemoDiscover` /
  `DemoLyrics` 均绿）；同行 `// gate-g22-ok` 写理由（Home 五规则 + Network + Domain 环境变量）。
另验：空仓库 / 没有 ios-v3 / 根不存在 的行为与既有闸一致（绿 / 绿 / exit 2）。

用法：python tools/gates/g22_discover_second_source_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g22_discover_second_source.py")

FEATURES = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures"
HOME = f"{FEATURES}/Discover/Home"
DETAIL = f"{FEATURES}/Discover/Detail"
SHARED = f"{FEATURES}/Discover/Shared"
JZUI = "ios-v3/Packages/JZMusicUI/Sources/JZUI"
JZCORE = "ios-v3/Packages/JZCoreKit/Sources/JZCore"
CORE_POLICIES = f"{JZCORE}/Policies"
JZDOMAIN = "ios-v3/Packages/JZCoreKit/Sources/JZDomain"
JZNETWORK = "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork"
JZPLATFORM = "ios-v3/Packages/JZMusicAdapters/Sources/JZPlatform"
JZAUDIO = "ios-v3/Packages/JZMusicAdapters/Sources/JZAudio"
APP = "ios-v3/App"
UITESTS = "ios-v3/UITests"
DOMAIN_TESTS = "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests"

# ---------------------------------------------------------------------------
# 红样本
# ---------------------------------------------------------------------------

RED_FEATURES_CACHE = """import Foundation
import JZDomain

final class DiscoverCacheLeak {
    private let cache = DiscoverCache()
    private let live = DiscoverCacheLive()
    private let backing: DiscoverCacheBacking? = nil
    private let envelope = DiscoverCacheEnvelope<Int>(schema: 1, day: "2026-12-15", savedAt: 0, payload: 1)
    private let key = DiscoverCacheKey(section: "kuwoHot")
    private let codec = DiscoverCacheCodec(backing: backing!, diagnostics: diagnostics)
}
"""

RED_NETWORK_CACHE = """import Foundation
import JZDomain

final class DiscoverCacheInNetwork {
    private let cache = DiscoverCache()
    private let live = DiscoverCacheLive()
    private let backing: DiscoverCacheBacking? = nil
    private let envelope = DiscoverCacheEnvelope<Int>(schema: 1, day: "2026-12-15", savedAt: 0, payload: 1)
    private let key = DiscoverCacheKey(section: "kuwoHot")
    private let codec = DiscoverCacheCodec(backing: backing!, diagnostics: diagnostics)
}
"""

RED_HOME_POLICY_LEAK = """import SwiftUI
import JZCore

struct DiscoverHomePolicyLeak {
    let items: [String]
    let ruleType: DiscoverSectionRule? = nil
    let rule = DiscoverPolicies.rule(for: .kuwoHot)
    let runtime = DiscoverSectionRuntime.loading
    let display = DiscoverDisplayPolicy.display(runtime: runtime, rule: rule)
    let state = DiscoverSectionState.loading
    var emptyBody: Bool { items.isEmpty }
    var hiddenBody: Bool { display == .hidden }
    var staleBody: Bool { if case .stale = state { return true }; return false }
    var failedBody: Bool { if case .failed = state { return true }; return false }
}
"""

RED_LEGACY_DOMAIN = """import Foundation

enum LegacyDiscoverRules {
    static let seeds = hotSeedWords
    static let catalog = DiscoverCatalog.shared
    static let guessed = guessKeywords(for: "晴天")
    static let signature = guessSignature("晴天")
}
"""

RED_LEGACY_NETWORK = """import Foundation

enum DiscoverSeedFallback {
    static let seeds = hotSeedWords
    static let guessed = guessSignature("x")
}
"""

RED_LEGACY_FEATURES = """import Foundation
import JZCore

struct DiscoverLegacyBridge {
    static let catalog = DiscoverCatalog.shared
    static let guessed = guessKeywords(for: "周杰伦")
}
"""

# R4 前缀/子串变体：换成 `DiscoverCatalogEntry` / `hotSeedWordsV2` 等也红。
RED_LEGACY_PREFIX_VARIANTS = """import Foundation

enum LegacyDiscoverVariants {
    static let seeds = hotSeedWordsV2
    static let catalog = DiscoverCatalogEntry.shared
    static let keywords = guessKeywordsFor("晴天")
    static let signature = guessSignatureForTrack("晴天")
}
"""

# R5：全部 7 个产品包各一个样本（覆盖 JZCore / JZDomain / JZNetwork / JZPlatform /
# JZAudio / JZUI / JZFeatures；代码标识符与字符串字面量两种形态都出现）。
RED_R5_CORE = """import Foundation

enum DiscoverCoreProbe {
    static let demo = "JZ_DEMO"
}
"""

RED_R5_DOMAIN = """import Foundation

enum DiscoverDomainProbe {
    static let fixture = DemoDiscoverServing()
}
"""

RED_R5_NETWORK = """import Foundation

enum DiscoverNetworkProbe {
    static let fail = ProcessInfo.processInfo.environment["JZ_DISCOVER_FAIL"]
}
"""

RED_R5_PLATFORM = """import Foundation

enum DiscoverPlatformProbe {
    static let fixture = DemoDiscover()
}
"""

RED_R5_AUDIO = """import Foundation

enum DiscoverAudioProbe {
    static let demo = "JZ_DEMO"
}
"""

RED_R5_UI = """import Foundation

enum DiscoverUIProbe {
    static let fixture = LegacyDemoDiscoverView()
}
"""

RED_R5_FEATURES = """import Foundation

enum DiscoverFeatureProbe {
    static let slow = "JZ_DISCOVER_SLOW"
}
"""

RED_R5_DOMAIN_ENV = """import Foundation

enum DiscoverRepositoryProbe {
    static var failedSection: String? {
        ProcessInfo.processInfo.environment["JZ_DISCOVER_FAIL"]
    }
}
"""

RED_R5_FEATURES_ENV = """import Foundation

enum DiscoverHomeProbe {
    static var demoEnabled: Bool {
        ProcessInfo.processInfo.environment["JZ_DEMO"] == "1"
    }
    static var slowEnabled: Bool {
        ProcessInfo.processInfo.environment["JZ_DISCOVER_SLOW"] == "1"
    }
}
"""

# 逃逸：裸标记（无理由）
RED_ESCAPE_NO_REASON_HOME = """import Foundation
import JZCore

enum BareEscapeHome {
    static let cache = DiscoverCache() // gate-g22-ok
    static let policy = DiscoverPolicies.rule(for: .kuwoHot) // gate-g22-ok
    static let legacy = hotSeedWords // gate-g22-ok
    static let hidden = DiscoverSectionDisplay.hidden // gate-g22-ok
    static let empty = rows.isEmpty // gate-g22-ok
    static let env = ProcessInfo.processInfo.environment["JZ_DISCOVER_FAIL"] // gate-g22-ok
}
"""

RED_ESCAPE_NO_REASON_NETWORK = """import Foundation
import JZDomain

enum BareEscapeNetwork {
    static let cache = DiscoverCache() // gate-g22-ok
}
"""

# 逃逸：标记写在上一行（带理由也不算）
RED_ESCAPE_PREV_LINE_HOME = """import Foundation
import JZCore

enum SneakyEscapeHome {
    // gate-g22-ok 上一行写标记（带理由）不算逃逸
    static let cache = DiscoverCache()
    static let policy = DiscoverPolicies.rule(for: .kuwoHot)
    static let legacy = hotSeedWords
    static let hidden = DiscoverSectionDisplay.hidden
    static let env = ProcessInfo.processInfo.environment["JZ_DISCOVER_FAIL"]
}
"""

RED_ESCAPE_PREV_LINE_NETWORK = """import Foundation
import JZDomain

enum SneakyEscapeNetwork {
    // gate-g22-ok 上一行写标记（带理由）不算逃逸
    static let cache = DiscoverCache()
}
"""

# 逃逸：字符串里的同形文本不算注释逃逸（R1 + R5 同一行各一条）
RED_ESCAPE_IN_STRING = """import Foundation
import JZCore

enum FakeEscapeHome {
    static let note = "// gate-g22-ok 理由写在字符串里不算逃逸"; static let cache = DiscoverCache()
    static let envNote = "// gate-g22-ok 理由写在字符串里不算逃逸"; static let env = ProcessInfo.processInfo.environment["JZ_DISCOVER_FAIL"]
}
"""

# 逃逸：多行字符串里的同形文本不算注释逃逸（R5 字符串规则命中，标记在多行字符串内无效）
RED_ESCAPE_IN_MULTILINE_STRING = '''import Foundation
import JZCore

enum MultilineFakeEscape {
    static let note = """
    JZ_DEMO // gate-g22-ok 理由写在多行字符串里不算逃逸
    """
}
'''

# 逃逸：块注释里的 `// gate-g22-ok 理由` 不算注释逃逸
RED_ESCAPE_IN_BLOCK_COMMENT = """import Foundation
import JZCore

enum BlockCommentEscape {
    /* // gate-g22-ok 理由写在块注释里不算注释逃逸 */ static let cache = DiscoverCache()
}
"""

# 其它闸的逃逸标记不放行 G22
RED_ESCAPE_OTHER_GATE = """import Foundation
import JZCore

enum OtherGateEscape {
    static let cache = DiscoverCache() // gate-g02-ok 其它闸的逃逸不放行 G22
}
"""

# ---------------------------------------------------------------------------
# 绿样本
# ---------------------------------------------------------------------------

GREEN_DOMAIN_CACHE = """import Foundation
import JZCore

public final class DiscoverCache {
    private let backing: any DiscoverCacheBacking
    private let key: DiscoverCacheKey

    public init(backing: any DiscoverCacheBacking, key: DiscoverCacheKey) {
        self.backing = backing
        self.key = key
    }

    public func read() throws -> DiscoverCacheEnvelope<Data>? {
        guard let data = backing.readSync(fileName: key.fileName) else { return nil }
        let codec = DiscoverCacheCodec(backing: backing, diagnostics: diagnostics)
        return try codec.read(DiscoverCacheEnvelope<Data>.self, key: key)
    }
}
"""

GREEN_PLATFORM_CACHE_LIVE = """import Foundation
import JZCore
import JZDomain

public actor DiscoverCacheLive: DiscoverCacheBacking {
    private let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    public func readSync(fileName: String) -> Data? {
        nil
    }
}
"""

GREEN_NETWORK_HTTP = """import Foundation
import JZCore
import JZDomain

public struct DiscoverAdapters: DiscoverRemoteSourcing {
    private let client: any HTTPClient
    private let endpoints: DiscoverEndpoints

    public init(client: any HTTPClient, endpoints: DiscoverEndpoints = DiscoverEndpoints()) {
        self.client = client
        self.endpoints = endpoints
    }

    public func kuwoHotChart(limit: Int) async -> Result<KuwoChartPage, AppFailure> {
        let request = endpoints.kuwoHotRequest(limit: limit)
        do {
            let data = try await client.send(request)
            return DiscoverParsing.kuwoChart(data: data)
        } catch {
            return .failure(.network("kuwo-hot-chart"))
        }
    }
}
"""

GREEN_FEATURES_ENGINE_USE = """import Foundation
import JZCore
import JZDomain

@MainActor
final class DiscoverModel {
    private let repository: any DiscoverRepositoryProtocol
    private var snapshot: DiscoverFeedSnapshot

    init(repository: any DiscoverRepositoryProtocol, initial: DiscoverFeedSnapshot) {
        self.repository = repository
        self.snapshot = initial
    }

    var sections: [DiscoverSectionSnapshot] { snapshot.visibleSections }
}
"""

GREEN_HOME_RENDERS_DISPLAY = """import SwiftUI
import JZCore

struct DiscoverSectionBody: View {
    let display: DiscoverSectionDisplay

    var body: some View {
        switch display {
        case .skeleton:
            DiscoverSkeleton()
        case .content(let notice):
            DiscoverContent(notice: notice)
        case .failure(let reason):
            DiscoverFailureRow(reason: reason)
        default:
            EmptyView()
        }
    }
}
"""

GREEN_DETAIL_DISPLAY = """import SwiftUI
import JZCore

struct ChartSongsScreen: View {
    let state: DiscoverSectionState
    let display: DiscoverSectionDisplay
    let rows: [String]

    var policy: DiscoverSectionRule { DiscoverPolicies.rule(for: .kuwoHot) }

    var body: some View {
        let resolved = DiscoverDisplayPolicy.display(runtime: .loading, rule: policy)
        if rows.isEmpty {
            EmptyView()
        } else if display == .hidden || resolved == .hidden {
            EmptyView()
        } else {
            switch state {
            case .loading:
                ProgressView()
            case .loaded:
                ChartRows(rows: rows)
            case .stale:
                ChartRows(rows: rows)
            case .failed(let failure):
                DiscoverFailureRow(reason: FailureCopy.message(for: failure))
            }
        }
    }
}
"""

GREEN_CORE_POLICIES = """import Foundation

public enum DiscoverPolicies {
    public static func rule(for id: DiscoverSectionID) -> DiscoverSectionRule {
        switch id {
        case .kuwoHot:
            return DiscoverSectionRule(loading: .skeleton, empty: .failureRow,
                                       failure: .failureRow, cachesDaily: true)
        default:
            return DiscoverSectionRule(loading: .hidden, empty: .hidden,
                                       failure: .hidden, cachesDaily: false)
        }
    }
}

public enum DiscoverDisplayPolicy {
    public static func display(runtime: DiscoverSectionRuntime,
                               rule: DiscoverSectionRule) -> DiscoverSectionDisplay {
        switch runtime {
        case .loading:
            return .skeleton
        case .loaded(let isEmpty):
            return isEmpty ? .failure(reason: FailureCopy.discoverEmpty) : .content(notice: nil)
        case .stale(let isEmpty):
            return isEmpty ? .hidden : .content(notice: FailureCopy.discoverStaleNotice)
        case .failed:
            return .failure(reason: FailureCopy.discoverFailed)
        }
    }
}
"""

GREEN_DOMAIN_PARSER = """import Foundation
import JZCore

enum DiscoverChartParser {
    static func parseKuwoChart(_ data: Data) -> Result<KuwoChartPage, AppFailure> {
        guard !data.isEmpty else { return .failure(.parsing("kuwo-hot-empty")) }
        return .failure(.parsing("kuwo-hot-unsupported"))
    }
}
"""

# R1–R4 的词只出现在注释与字符串里：不误伤；R5 的 demo 词只出现在注释里：不误伤。
GREEN_COMMENTS_AND_STRINGS = """import Foundation
import JZCore

// 注释里出现这些词不误伤：DiscoverCache / DiscoverPolicies / .hidden / isEmpty / hotSeedWords / guessKeywords。
/*
  DiscoverDisplayPolicy、.stale、.failed、DemoDiscover、JZ_DISCOVER_FAIL、JZ_DEMO 也只写在注释里。
*/
enum DiscoverCopyNote {
    static let tags = [
        "DiscoverCache",
        "DiscoverCacheKey",
        "DiscoverPolicies",
        "DiscoverSectionRule",
        ".hidden",
        ".stale",
        ".failed",
        "isEmpty",
        "hotSeedWords",
        "DiscoverCatalog",
        "guessKeywords",
        "guessSignature"
    ]
    static let multiline = \"\"\"
    DiscoverCache / DiscoverDisplayPolicy / hotSeedWords / guessSignature / .hidden / isEmpty
    \"\"\"
    static let copy = "发现页正常文案"
}
"""

# 同行 `// gate-g22-ok` + 理由：五规则各一条（R1/R3×2/R4/R5）+ R2 单独 + R5 单独。
GREEN_ESCAPE_HOME = """import Foundation
import JZCore

enum DiscoverHomeProbe {
    static let cache = DiscoverCache() // gate-g22-ok 验收探针，M6 收口删除
    static let policy = DiscoverPolicies.rule(for: .kuwoHot) // gate-g22-ok 验收探针，M6 收口删除
    static let legacy = hotSeedWords // gate-g22-ok 验收探针，M6 收口删除
    static let hidden = DiscoverSectionDisplay.hidden // gate-g22-ok 验收探针，M6 收口删除
    static let env = ProcessInfo.processInfo.environment["JZ_DISCOVER_FAIL"] // gate-g22-ok 验收探针，M6 收口删除
}
"""

GREEN_ESCAPE_NETWORK = """import Foundation
import JZDomain

enum DiscoverAdapterProbe {
    static let cache = DiscoverCache() // gate-g22-ok 适配器只读探针，S2 删除
}
"""

GREEN_ESCAPE_DOMAIN_ENV = """import Foundation

enum DiscoverRepositoryProbe {
    static var failingSection: String? {
        ProcessInfo.processInfo.environment["JZ_DISCOVER_FAIL"] // gate-g22-ok 仅验收探针，M6 收口删除
    }
}
"""

# R5 绿：App / UITests / JZAudio/DemoPorts / Tests 都不扫；Domain 只在注释里提 demo 词。
GREEN_APP_CONTAINER_DEMO = """import Foundation
import JZDomain

@MainActor
final class AppContainer {
    private var isDemo: Bool {
        ProcessInfo.processInfo.environment["JZ_DEMO"] == "1"
    }

    private var discoverSource: (any DiscoverRemoteSourcing)? {
        isDemo ? DemoDiscoverServing() : nil
    }
}
"""

GREEN_APP_DEMO_DISCOVER = """#if DEBUG
import Foundation
import JZDomain

struct DemoDiscoverServing: DiscoverRemoteSourcing {
    static let fail = ProcessInfo.processInfo.environment["JZ_DISCOVER_FAIL"]
    static let cached = ProcessInfo.processInfo.environment["JZ_DISCOVER_CACHED"] == "1"
}
#endif
"""

GREEN_UITESTS = """import XCTest

final class DiscoverUITests: XCTestCase {
    func testOfflineFailureRows() {
        let app = XCUIApplication()
        app.launchEnvironment["JZ_DEMO"] = "1"
        app.launchEnvironment["JZ_DISCOVER_FAIL"] = "kuwoHot"
        app.launch()
    }
}
"""

GREEN_AUDIO_DEMO_PORTS = """#if DEBUG
import Foundation

public struct DemoLyrics {
    public let text = "demo"
}

public final class AudioPortDemo {
    public init() {}
}
#endif
"""

GREEN_DOMAIN_DEMO_COMMENT = """import Foundation

// 测试夹具与环境变量只许放 App/UITests：DemoDiscover / JZ_DISCOVER_FAIL / JZ_DEMO 不进产品层。
/*
  DemoDiscoverServing、JZ_DEMO、JZ_DISCOVER_CACHED 只在 App/DemoDiscover.swift。
*/
enum DiscoverNote {
    static let text = "正常文案"
}
"""

GREEN_TESTS_ALL_TOKENS = """import XCTest
import JZCore
import JZDomain

final class DiscoverProbeTests: XCTestCase {
    func testTokensAreIgnoredInTests() {
        let cache = DiscoverCache()
        let policy = DiscoverPolicies.rule(for: .kuwoHot)
        let seed = hotSeedWords
        let demo = DemoDiscoverServing()
        let env = ProcessInfo.processInfo.environment["JZ_DEMO"]
        let fail = ProcessInfo.processInfo.environment["JZ_DISCOVER_FAIL"]
        XCTAssertNotNil(cache)
        XCTAssertNotNil(policy)
        XCTAssertNotNil(seed)
        XCTAssertNotNil(demo)
        XCTAssertNotNil(env)
        XCTAssertNotNil(fail)
    }
}
"""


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
    """期望的 `path:line: [G22]` 位置串。"""
    return f"{rel}:{_line_of(sample, needle)}: [G22]"


def _check_red_tree(failures: list[str], name: str, files: dict[str, str],
                    needles: list[str], expect_count: int | None = None) -> None:
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        for rel, sample in files.items():
            _write(root, rel, sample)
        code, out = _run(root)
        if code != 1:
            failures.append(f"{name} 没红：exit={code}\n{out[:600]}")
            return
        for needle in needles:
            if needle not in out:
                failures.append(f"{name} 抓错位置/消息，缺 {needle}\n{out[:600]}")
        if expect_count is not None:
            actual = out.count(": [G22]")
            if actual != expect_count:
                failures.append(f"{name} 违规条数不对：期望 {expect_count}，实际 {actual}\n{out[:600]}")


def _check_red(failures: list[str], name: str, rel: str, sample: str, *needles: str,
               expect_count: int | None = None) -> None:
    _check_red_tree(failures, name, {rel: sample}, list(needles), expect_count)


def _check_green_tree(failures: list[str], name: str, files: dict[str, str]) -> None:
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        for rel, sample in files.items():
            _write(root, rel, sample)
        code, out = _run(root)
        if code != 0:
            failures.append(f"{name} 误报：exit={code}\n{out[:600]}")


def _check_green(failures: list[str], name: str, rel: str, sample: str) -> None:
    _check_green_tree(failures, name, {rel: sample})


def main() -> int:
    _force_utf8()
    failures: list[str] = []

    # ---------------- R1：JZFeatures 碰发现缓存 ----------------
    rel = f"{HOME}/DiscoverCacheLeak.swift"
    _check_red(
        failures, "R1FeaturesAllCacheTokens", rel, RED_FEATURES_CACHE,
        _at(rel, RED_FEATURES_CACHE, "DiscoverCache()"),
        _at(rel, RED_FEATURES_CACHE, "DiscoverCacheLive()"),
        _at(rel, RED_FEATURES_CACHE, "DiscoverCacheBacking?"),
        _at(rel, RED_FEATURES_CACHE, "DiscoverCacheEnvelope<Int>"),
        _at(rel, RED_FEATURES_CACHE, "DiscoverCacheKey(section:"),
        _at(rel, RED_FEATURES_CACHE, "DiscoverCacheCodec(backing:"),
        "JZFeatures", "FR-HOME-005", "gate-g22-ok",
        expect_count=6,
    )
    _check_green(failures, "R1DomainCacheImplementation",
                 f"{JZDOMAIN}/Discover/DiscoverCache.swift", GREEN_DOMAIN_CACHE)
    _check_green(failures, "R1FeaturesUsesRepositoryModel",
                 f"{HOME}/DiscoverModel.swift", GREEN_FEATURES_ENGINE_USE)

    # ---------------- R2：JZNetwork 碰发现缓存 ----------------
    rel = f"{JZNETWORK}/Discover/DiscoverAdapters.swift"
    _check_red(
        failures, "R2NetworkAllCacheTokens", rel, RED_NETWORK_CACHE,
        _at(rel, RED_NETWORK_CACHE, "DiscoverCache()"),
        _at(rel, RED_NETWORK_CACHE, "DiscoverCacheLive()"),
        _at(rel, RED_NETWORK_CACHE, "DiscoverCacheBacking?"),
        _at(rel, RED_NETWORK_CACHE, "DiscoverCacheEnvelope<Int>"),
        _at(rel, RED_NETWORK_CACHE, "DiscoverCacheKey(section:"),
        _at(rel, RED_NETWORK_CACHE, "DiscoverCacheCodec(backing:"),
        "JZNetwork", "FR-HOME-005", "gate-g22-ok",
        expect_count=6,
    )
    _check_green(failures, "R2NetworkPlainHTTP", rel, GREEN_NETWORK_HTTP)
    _check_green(failures, "R2PlatformCacheLiveAllowed",
                 f"{JZPLATFORM}/DiscoverCacheLive.swift", GREEN_PLATFORM_CACHE_LIVE)

    # ---------------- R3：Home 自写显隐/空/失败判定 ----------------
    rel = f"{HOME}/DiscoverHomePolicyLeak.swift"
    _check_red(
        failures, "R3HomeAllPolicyAndStateTokens", rel, RED_HOME_POLICY_LEAK,
        _at(rel, RED_HOME_POLICY_LEAK, "DiscoverSectionRule?"),
        _at(rel, RED_HOME_POLICY_LEAK, "DiscoverPolicies.rule"),
        _at(rel, RED_HOME_POLICY_LEAK, "DiscoverSectionRuntime.loading"),
        _at(rel, RED_HOME_POLICY_LEAK, "DiscoverDisplayPolicy.display"),
        _at(rel, RED_HOME_POLICY_LEAK, "DiscoverSectionState.loading"),
        _at(rel, RED_HOME_POLICY_LEAK, "items.isEmpty"),
        _at(rel, RED_HOME_POLICY_LEAK, "display == .hidden"),
        _at(rel, RED_HOME_POLICY_LEAK, ".stale = state"),
        _at(rel, RED_HOME_POLICY_LEAK, ".failed = state"),
        "Home", "FR-HOME-014", "DiscoverSectionRule", "DiscoverPolicies",
        "DiscoverSectionRuntime", "DiscoverDisplayPolicy", "DiscoverSectionState",
        "isEmpty", ".hidden", ".stale", ".failed",
        expect_count=9,
    )
    _check_green(failures, "R3HomeRendersDisplayOnly",
                 f"{HOME}/DiscoverSectionViews.swift", GREEN_HOME_RENDERS_DISPLAY)
    _check_green(failures, "R3DetailMayUsePolicyAndStateTokens",
                 f"{DETAIL}/ChartSongsScreen.swift", GREEN_DETAIL_DISPLAY)
    _check_green(failures, "R3CorePolicyTableAllowed",
                 f"{CORE_POLICIES}/DiscoverPolicies.swift", GREEN_CORE_POLICIES)

    # ---------------- R4：继承旧版种子词/猜你喜欢/内置目录 ----------------
    rel = f"{JZDOMAIN}/Discover/DiscoverRules.swift"
    _check_red(
        failures, "R4DomainAllLegacyTokens", rel, RED_LEGACY_DOMAIN,
        _at(rel, RED_LEGACY_DOMAIN, "hotSeedWords"),
        _at(rel, RED_LEGACY_DOMAIN, "DiscoverCatalog.shared"),
        _at(rel, RED_LEGACY_DOMAIN, "guessKeywords(for:"),
        _at(rel, RED_LEGACY_DOMAIN, 'guessSignature("'),
        "FR-HOME-003", "gate-g22-ok",
        expect_count=4,
    )
    rel = f"{JZNETWORK}/Discover/DiscoverAdapters.swift"
    _check_red(
        failures, "R4NetworkLegacyTokens", rel, RED_LEGACY_NETWORK,
        _at(rel, RED_LEGACY_NETWORK, "hotSeedWords"),
        _at(rel, RED_LEGACY_NETWORK, 'guessSignature("'),
        expect_count=2,
    )
    rel = f"{SHARED}/DiscoverLegacyBridge.swift"
    _check_red(
        failures, "R4FeaturesDiscoverLegacyTokens", rel, RED_LEGACY_FEATURES,
        _at(rel, RED_LEGACY_FEATURES, "DiscoverCatalog.shared"),
        _at(rel, RED_LEGACY_FEATURES, "guessKeywords(for:"),
        expect_count=2,
    )
    rel = f"{JZDOMAIN}/Discover/DiscoverLegacyVariants.swift"
    _check_red(
        failures, "R4PrefixVariants", rel, RED_LEGACY_PREFIX_VARIANTS,
        _at(rel, RED_LEGACY_PREFIX_VARIANTS, "hotSeedWordsV2"),
        _at(rel, RED_LEGACY_PREFIX_VARIANTS, "DiscoverCatalogEntry.shared"),
        _at(rel, RED_LEGACY_PREFIX_VARIANTS, "guessKeywordsFor("),
        _at(rel, RED_LEGACY_PREFIX_VARIANTS, "guessSignatureForTrack("),
        "`hotSeedWordsV2`", "`DiscoverCatalogEntry`", "`guessKeywordsFor`",
        "`guessSignatureForTrack`",
        expect_count=4,
    )
    _check_green(failures, "R4DomainParserNoFallback",
                 f"{JZDOMAIN}/Discover/Parsing/DiscoverChartParser.swift", GREEN_DOMAIN_PARSER)

    # ---------------- R5：demo 夹具/环境变量进产品层 ----------------
    r5_files = {
        f"{JZCORE}/DiscoverProbe.swift": RED_R5_CORE,
        f"{JZDOMAIN}/Discover/DiscoverProbe.swift": RED_R5_DOMAIN,
        f"{JZNETWORK}/Discover/DiscoverProbe.swift": RED_R5_NETWORK,
        f"{JZPLATFORM}/DiscoverProbe.swift": RED_R5_PLATFORM,
        f"{JZAUDIO}/DiscoverProbe.swift": RED_R5_AUDIO,
        f"{JZUI}/DiscoverProbe.swift": RED_R5_UI,
        f"{HOME}/DiscoverProbe.swift": RED_R5_FEATURES,
    }
    r5_needles = [
        _at(f"{JZCORE}/DiscoverProbe.swift", RED_R5_CORE, "JZ_DEMO"),
        _at(f"{JZDOMAIN}/Discover/DiscoverProbe.swift", RED_R5_DOMAIN, "DemoDiscoverServing"),
        _at(f"{JZNETWORK}/Discover/DiscoverProbe.swift", RED_R5_NETWORK, "JZ_DISCOVER_FAIL"),
        _at(f"{JZPLATFORM}/DiscoverProbe.swift", RED_R5_PLATFORM, "DemoDiscover()"),
        _at(f"{JZAUDIO}/DiscoverProbe.swift", RED_R5_AUDIO, "JZ_DEMO"),
        _at(f"{JZUI}/DiscoverProbe.swift", RED_R5_UI, "LegacyDemoDiscoverView"),
        _at(f"{HOME}/DiscoverProbe.swift", RED_R5_FEATURES, "JZ_DISCOVER_SLOW"),
        "`JZ_DEMO`", "`DemoDiscoverServing`", "`JZ_DISCOVER_FAIL`", "`DemoDiscover`",
        "`DemoDiscoverView`", "`JZ_DISCOVER_SLOW`", "JZCore", "JZAudio", "JZUI",
    ]
    _check_red_tree(failures, "R5AllSevenPackages", r5_files, r5_needles, expect_count=7)

    rel = f"{JZDOMAIN}/Discover/DiscoverRepository.swift"
    _check_red(
        failures, "R5DomainEnvString", rel, RED_R5_DOMAIN_ENV,
        _at(rel, RED_R5_DOMAIN_ENV, "JZ_DISCOVER_FAIL"),
        "`JZ_DISCOVER_FAIL`", "App", "UITests",
        expect_count=1,
    )
    rel = f"{HOME}/DiscoverProbe.swift"
    _check_red(
        failures, "R5FeaturesEnvStrings", rel, RED_R5_FEATURES_ENV,
        _at(rel, RED_R5_FEATURES_ENV, "JZ_DEMO"),
        _at(rel, RED_R5_FEATURES_ENV, "JZ_DISCOVER_SLOW"),
        "`JZ_DEMO`", "`JZ_DISCOVER_SLOW`",
        expect_count=2,
    )
    r5_green_files = {
        f"{APP}/AppContainer.swift": GREEN_APP_CONTAINER_DEMO,
        f"{APP}/DemoDiscover.swift": GREEN_APP_DEMO_DISCOVER,
        f"{UITESTS}/DiscoverUITests.swift": GREEN_UITESTS,
        f"{JZAUDIO}/DemoPorts.swift": GREEN_AUDIO_DEMO_PORTS,
        f"{JZDOMAIN}/Discover/DiscoverNote.swift": GREEN_DOMAIN_DEMO_COMMENT,
        f"{DOMAIN_TESTS}/DiscoverProbeTests.swift": GREEN_TESTS_ALL_TOKENS,
    }
    _check_green_tree(failures, "R5AppUITestsTestsDemoPortsAndCommentsAllowed", r5_green_files)

    # ---------------- 注释 / 字符串不误伤 ----------------
    _check_green(failures, "R1R4CommentsAndStringsIgnored",
                 f"{HOME}/DiscoverCopyNote.swift", GREEN_COMMENTS_AND_STRINGS)

    # ---------------- 逃逸：同行 + 理由 ----------------
    _check_green(failures, "EscapeSameLineHome",
                 f"{HOME}/DiscoverProbe.swift", GREEN_ESCAPE_HOME)
    _check_green(failures, "EscapeSameLineNetwork",
                 f"{JZNETWORK}/Discover/DiscoverAdapters.swift", GREEN_ESCAPE_NETWORK)
    _check_green(failures, "EscapeSameLineDomainEnv",
                 f"{JZDOMAIN}/Discover/DiscoverRepository.swift", GREEN_ESCAPE_DOMAIN_ENV)

    # ---------------- 逃逸：裸标记 / 上一行 / 字符串里 / 别的闸 ----------------
    rel = f"{HOME}/BareEscape.swift"
    _check_red(
        failures, "EscapeWithoutReasonHome", rel, RED_ESCAPE_NO_REASON_HOME,
        _at(rel, RED_ESCAPE_NO_REASON_HOME, "DiscoverCache()"),
        _at(rel, RED_ESCAPE_NO_REASON_HOME, "DiscoverPolicies.rule"),
        _at(rel, RED_ESCAPE_NO_REASON_HOME, "hotSeedWords"),
        _at(rel, RED_ESCAPE_NO_REASON_HOME, "DiscoverSectionDisplay.hidden"),
        _at(rel, RED_ESCAPE_NO_REASON_HOME, "rows.isEmpty"),
        _at(rel, RED_ESCAPE_NO_REASON_HOME, "JZ_DISCOVER_FAIL"),
        "`DiscoverCache`", "`DiscoverPolicies`", "`hotSeedWords`", "`.hidden`",
        "`isEmpty`", "`JZ_DISCOVER_FAIL`",
        expect_count=6,
    )
    rel = f"{JZNETWORK}/Discover/BareEscapeNetwork.swift"
    _check_red(
        failures, "EscapeWithoutReasonNetwork", rel, RED_ESCAPE_NO_REASON_NETWORK,
        _at(rel, RED_ESCAPE_NO_REASON_NETWORK, "DiscoverCache()"),
        "JZNetwork", "`DiscoverCache`",
        expect_count=1,
    )
    rel = f"{HOME}/SneakyEscapeHome.swift"
    _check_red(
        failures, "EscapeOnPreviousLineHome", rel, RED_ESCAPE_PREV_LINE_HOME,
        _at(rel, RED_ESCAPE_PREV_LINE_HOME, "DiscoverCache()"),
        _at(rel, RED_ESCAPE_PREV_LINE_HOME, "DiscoverPolicies.rule"),
        _at(rel, RED_ESCAPE_PREV_LINE_HOME, "hotSeedWords"),
        _at(rel, RED_ESCAPE_PREV_LINE_HOME, "DiscoverSectionDisplay.hidden"),
        _at(rel, RED_ESCAPE_PREV_LINE_HOME, "JZ_DISCOVER_FAIL"),
        expect_count=5,
    )
    rel = f"{JZNETWORK}/Discover/SneakyEscapeNetwork.swift"
    _check_red(
        failures, "EscapeOnPreviousLineNetwork", rel, RED_ESCAPE_PREV_LINE_NETWORK,
        _at(rel, RED_ESCAPE_PREV_LINE_NETWORK, "DiscoverCache()"),
        expect_count=1,
    )
    rel = f"{HOME}/FakeEscapeHome.swift"
    _check_red(
        failures, "EscapeMarkerInsideString", rel, RED_ESCAPE_IN_STRING,
        _at(rel, RED_ESCAPE_IN_STRING, "DiscoverCache()"),
        _at(rel, RED_ESCAPE_IN_STRING, "JZ_DISCOVER_FAIL"),
        "`DiscoverCache`", "`JZ_DISCOVER_FAIL`",
        expect_count=2,
    )
    rel = f"{HOME}/MultilineFakeEscape.swift"
    _check_red(
        failures, "EscapeMarkerInsideMultilineString", rel, RED_ESCAPE_IN_MULTILINE_STRING,
        _at(rel, RED_ESCAPE_IN_MULTILINE_STRING, "JZ_DEMO // gate-g22-ok"),
        "`JZ_DEMO`",
        expect_count=1,
    )
    rel = f"{HOME}/BlockCommentEscape.swift"
    _check_red(
        failures, "EscapeMarkerInsideBlockComment", rel, RED_ESCAPE_IN_BLOCK_COMMENT,
        _at(rel, RED_ESCAPE_IN_BLOCK_COMMENT, "static let cache = DiscoverCache()"),
        "`DiscoverCache`",
        expect_count=1,
    )
    rel = f"{HOME}/OtherGateEscape.swift"
    _check_red(
        failures, "OtherGateMarkerDoesNotEscape", rel, RED_ESCAPE_OTHER_GATE,
        _at(rel, RED_ESCAPE_OTHER_GATE, "DiscoverCache()"),
        "`DiscoverCache`",
        expect_count=1,
    )

    # ---------------- 空仓库 / 目录不存在：与既有闸一致 ----------------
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
        print("❌ G22 的考试没过：")
        for failure in failures:
            print("   · " + failure.splitlines()[0])
            for line in failure.splitlines()[1:]:
                print("     " + line)
        return 1

    print("✅ G22 考试全过（R1 JZFeatures 六个缓存 token（整词，计数 6）/ R2 JZNetwork 六个缓存 "
          "token / R3 Home 5 个策略状态类型 + .hidden·.stale·.failed·isEmpty（计数 9）/ "
          "R4 三个 Discover 目录的 hotSeedWords·DiscoverCatalog·guessKeywords·guessSignature / "
          "R5 全部 7 个产品包的 DemoDiscover·JZ_DISCOVER_·JZ_DEMO（代码 + 字符串）红；"
          "JZDomain 缓存实现与解析器·JZPlatform DiscoverCacheLive·JZNetwork 普通 HTTP·"
          "JZFeatures 注入模型·Home 正常渲染 .skeleton/.content/.failure·Detail 用 .hidden/.stale/"
          ".failed/isEmpty 与策略表·JZCore 策略表·注释/字符串/多行字符串·App·UITests·Tests·"
          "DemoPorts·同行逃逸（Home 五规则 + Network + Domain 环境变量）绿；"
          "裸标记/上一行/字符串里的逃逸/其它闸标记仍红；空仓库/缺目录/根不存在与既有闸一致）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
