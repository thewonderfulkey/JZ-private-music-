#!/usr/bin/env python3
"""G18 的考试：下载第二源必须红；Domain 实现 / 常量定义处 / 迁移目录 / 注入视图必须绿。

红样本（逐条对应闸的四条规则）：
  ① JZFeatures / JZPlatform / App 里的 `"Data/Downloads.json"` 字面量；
     JZDomain/Library 里引用 `DownloadPolicies.recordsPath`；
     JZFeatures 里用同名类型遮蔽 `DownloadPolicies` / `MigrationPaths` 再写路径；
  ② JZFeatures 现场构造 `DownloadEngine(...)` / `DownloadRecordStore(...)`；
  ③ JZFeatures 构造 `DownloadProgress(...)` / 手改 `.progress =` /
     拿 `receivedBytes`、`expectedBytes` 自己做除法；
  ④ JZFeatures 的 `DownloadRecord(status: "completed")`、JZCore 的
     `DownloadStatus(persisted: "downloading")`、App 的 `["status": "completed"]`。
  ⑤ T130：JZFeatures 自己调 `IdentityEngine.sameRecording(...)` / `titleSimilarity(...)` /
     按 `.title == "晴天"`、`track.title.contains("Live")`、`track.artists.contains("周杰伦")` 判重 → 红；
  ⑥ T130 锚点（真实仓库骨架）：缺 `DownloadDuplicateRules` / 删 `DownloadDuplicateRules.prompt` /
     删面板标识 / 规则文件改用相似度 → 红。
绿样本：
  JZDomain/Download 的记录实现（路径常量 + `status: item.status.persistedValue`）；
  `DownloadPolicies` 声明文件（记录路径常量唯一定义处）；
  `MigrationPaths` 声明文件（历史路径唯一定义处）；
  注入 `any DownloadServing` 的视图（读 `progress.fraction` / `ByteText`，用 ProgressView）；
  JZDomain 里的状态映射（Domain 是允许区）；
  JZPlatform 里对旧记录的只读比较（不是持久化入口，不抓）；
  App 组合根构造 `DownloadEngine`（规则②只管 JZFeatures）；
  注释 / 块注释里的同样文本；Tests 目录；`status: .completed` 枚举写法；
  同行逃逸绿、上一行逃逸仍红；空仓库 / 没有 ios-v3 / 根不存在 的行为与既有闸一致。

用法：python tools/gates/g18_download_second_source_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g18_download_second_source.py")

FEATURES = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures"
SOURCES = "ios-v3/Packages/JZCoreKit/Sources"
ADAPTERS = "ios-v3/Packages/JZMusicAdapters/Sources"
APP = "ios-v3/App"
TESTS = "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests"

# ---------------------------------------------------------------------------
# 红样本
# ---------------------------------------------------------------------------

RED_PATH_FEATURES = """import Foundation

enum DownloadPaths {
    static let records = "Data/Downloads.json"
}
"""

RED_PATH_ADAPTER = """import Foundation
import JZCore

enum LegacyDownloadReader {
    static let suffix = "/Data/Downloads.json"
}
"""

RED_PATH_REF = """import Foundation
import JZCore

public enum LibraryDownloadPaths {
    public static let records = DownloadPolicies.recordsPath
}
"""

RED_PATH_APP = """import Foundation
import JZCore

enum AppDownloadPaths {
    static func records(in documents: URL) -> String {
        "\\(documents.path)/Data/Downloads.json"
    }
}
"""

RED_PATH_SHADOW_POLICIES = """import Foundation

enum DownloadPolicies {
    static let recordsPath = "Data/Downloads.json"
}
"""

RED_PATH_SHADOW_MIGRATION = """import Foundation
import JZCore

enum MigrationPaths {
    static func newFile(for category: DataCategory) -> String? {
        "Data/Downloads.json"
    }
}
"""

RED_ENGINE = """import Foundation
import JZDomain

@MainActor
final class DownloadBadgeModel {
    private let engine = DownloadEngine(streams: streams, transport: transport)
}
"""

RED_RECORD_STORE = """import Foundation
import JZDomain

struct DownloadBadgeModel {
    let records = DownloadRecordStore(files: files)
}
"""

RED_PROGRESS_CTOR = """import SwiftUI
import JZCore

struct DownloadBadge: View {
    let bytes: Int64
    let total: Int64
    var body: some View {
        Text("x")
            .onAppear { _ = DownloadProgress(receivedBytes: bytes, expectedBytes: total) }
    }
}
"""

RED_PROGRESS_ASSIGN = """import Foundation
import JZCore

struct DownloadBadgeModel {
    func pin(_ item: inout DownloadItem) {
        item.progress = .zero
    }
}
"""

RED_BYTE_DIVISION = """import Foundation

struct DownloadPercent {
    let receivedBytes: Double
    let expectedBytes: Double

    var fraction: Double {
        Double(receivedBytes) / Double(expectedBytes)
    }
}
"""

RED_STATUS_RECORD = """import Foundation
import JZDomain

func persistedRecord() -> DownloadRecord {
    DownloadRecord(status: "completed")
}
"""

RED_STATUS_PERSISTED = """import Foundation
import JZCore

func decodeLegacyStatus() -> DownloadStatus? {
    DownloadStatus(persisted: "downloading")
}
"""

RED_STATUS_DICT = """import Foundation

let payload: [String: String] = ["status": "completed"]
"""

RED_ESCAPE_PREV_LINE = """import Foundation

struct DownloadPaths {
    // gate-g18-ok 写在上一行不算逃逸
    let path = "Data/Downloads.json"
}
"""

# ---------------------------------------------------------------------------
# T130（重复下载确认）红/绿样本
# ---------------------------------------------------------------------------

T130_ENGINE_REL = f"{SOURCES}/JZDomain/Download/DownloadEngine.swift"
T130_ENGINE_DUPLICATE_REL = f"{SOURCES}/JZDomain/Download/DownloadEngine+Duplicate.swift"
T130_MODEL_REL = f"{FEATURES}/Download/DownloadModel.swift"
T130_PANEL_REL = f"{FEATURES}/Download/DownloadPanel.swift"
T130_VIEW_REL = f"{FEATURES}/Download/DownloadDuplicateView.swift"
T130_RULES_REL = f"{SOURCES}/JZDomain/Download/DownloadDuplicate.swift"

RED_DUPLICATE_VIEW_IDENTITY = """import SwiftUI
import JZCore

struct DownloadDuplicateBadge: View {
    let a: RecordingRef
    let b: RecordingRef
    var body: some View {
        Text(IdentityEngine.sameRecording(a, b) ? "同" : "异")
    }
}
"""

RED_DUPLICATE_VIEW_SIMILARITY = """import SwiftUI
import JZCore

struct DownloadDuplicateBadge: View {
    let track: DisplayedTrack
    var body: some View {
        if IdentityEngine.titleSimilarity("a", track.title) > 0.9 { Text("同") }
    }
}
"""

RED_DUPLICATE_VIEW_TITLE_CONTAINS = """import SwiftUI

struct DownloadDuplicateBadge: View {
    let track: DisplayedTrack
    var body: some View {
        if track.title.contains("Live") { Text("换一首") }
    }
}
"""

RED_DUPLICATE_VIEW_HARDCODED_TITLE = """import SwiftUI

struct DownloadDuplicateBadge: View {
    let track: DisplayedTrack
    var body: some View {
        if track.title == "晴天" { Text("已存在") }
    }
}
"""

RED_DUPLICATE_VIEW_ARTIST = """import SwiftUI

struct DownloadDuplicateBadge: View {
    let track: DisplayedTrack
    var body: some View {
        if track.artists.contains("周杰伦") { Text("同歌手") }
    }
}
"""

T130_ENGINE_GREEN = """import Foundation
import JZCore

public actor DownloadEngine {
    public func enqueue(_ track: DisplayedTrack, quality: QualityTier) async -> DownloadEnqueueResult {
        return await enqueueNew(track, quality: quality)
    }

    private func startTransfer(_ id: DownloadID) async {
        let fileName = uniqueTransferFileName(for: item, id: id, container: container)
        _ = fileName
    }
}
"""

T130_ENGINE_DUPLICATE_GREEN = """import Foundation
import JZCore

extension DownloadEngine {
    func enqueueNew(_ track: DisplayedTrack, quality: QualityTier) async -> DownloadEnqueueResult {
        .queued(DownloadID())
    }

    public func duplicateEntries(for track: DisplayedTrack) async -> [DownloadItem] {
        await start()
        return DownloadDuplicateRules.matches(items: itemsInternal(), track: track)
    }

    public func enqueueKeepingBoth(_ track: DisplayedTrack, quality: QualityTier) async -> DownloadEnqueueResult {
        if await blockedByNetwork() { return .rejected(.cellularBlocked) }
        return await enqueueNew(track, quality: quality)
    }

    public func enqueueReplacingDuplicates(_ track: DisplayedTrack, quality: QualityTier,
                                           deleteIDs: [DownloadID]) async -> DownloadEnqueueResult {
        if await blockedByNetwork() { return .rejected(.cellularBlocked) }
        for id in deleteIDs {
            guard await delete(id) else {
                return .rejected(.unknown(FailureCopy.downloadDuplicateDeleteFailedCode))
            }
        }
        return await enqueueNew(track, quality: quality)
    }

    func uniqueTransferFileName(for item: DownloadItem, id: DownloadID,
                                container: AudioContainer) -> String {
        DownloadFileNaming.uniqueFileName("a.mp3", taken: [])
    }
}
"""

T130_MODEL_GREEN = """import Observation
import JZCore
import JZDomain

public enum DownloadPanelPhase: Equatable {
    case choosingTier
    case duplicate(DownloadDuplicatePrompt)
}

@MainActor
final class DownloadModel {
    private let service: any DownloadServing
    private(set) var duplicatePrompt: DownloadDuplicatePrompt?

    init(service: any DownloadServing) { self.service = service }

    func request(track: DisplayedTrack, quality: QualityTier) async {
        await start()
        let existing = await service.duplicateEntries(for: track)
        if let prompt = DownloadDuplicateRules.prompt(items: existing, track: track, quality: quality) {
            duplicatePrompt = prompt
            return
        }
        _ = await service.enqueue(track, quality: quality)
    }

    func resolveDuplicate(_ choice: DownloadDuplicateChoice) async {
        guard let prompt = duplicatePrompt else { return }
        duplicatePrompt = nil
        guard let plan = prompt.plan(for: choice) else { return }
        switch choice {
        case .cancel:
            return
        case .keepBoth:
            _ = await service.enqueueKeepingBoth(plan.track, quality: plan.quality)
        case .replace:
            _ = await service.enqueueReplacingDuplicates(plan.track, quality: plan.quality,
                                                         deleteIDs: plan.deleteIDs)
        }
    }
}
"""

T130_PANEL_GREEN = """import SwiftUI
import JZCore
import JZDomain
import JZUI

struct DownloadPanel: View {
    let model: DownloadModel

    var body: some View {
        switch model.panelPhase {
        case .choosingTier:
            Text("选择音质")
        case .duplicate(let prompt):
            DownloadDuplicatePromptView(prompt: prompt, model: model)
        default:
            EmptyView()
        }
    }
}
"""

T130_VIEW_GREEN = """import SwiftUI
import JZCore
import JZDomain
import JZUI

@MainActor
struct DownloadDuplicatePromptView: View {
    let prompt: DownloadDuplicatePrompt
    let model: DownloadModel

    var body: some View {
        VStack {
            TrackArtwork(track: prompt.existing.track, side: 64, cornerRadius: 8)
            Text(prompt.details.title)
            Text(prompt.details.artistLine)
            if let album = prompt.details.album { Text(album) }
            Text(prompt.details.duration ?? "")
            Text(prompt.details.quality ?? "")
            Text(prompt.details.size ?? "")
            Button("仍然下载（两份并存）") { Task { await model.resolveDuplicate(.keepBoth) } }
                .accessibilityIdentifier("sheet.download.duplicate.keepBoth")
            Button("覆盖本地（删旧再下）") { Task { await model.resolveDuplicate(.replace) } }
                .accessibilityIdentifier("sheet.download.duplicate.replace")
            Button("取消") { Task { await model.resolveDuplicate(.cancel) } }
                .accessibilityIdentifier("sheet.download.duplicate.cancel")
        }
    }
}
"""

GREEN_DUPLICATE_VIEW = """import SwiftUI
import JZCore
import JZDomain

struct DownloadDuplicateBadge: View {
    let prompt: DownloadDuplicatePrompt
    var body: some View {
        Text(prompt.details.title)
        Text(prompt.details.artistLine)
    }
}
"""

T130_RULES_GREEN = """import Foundation
import JZCore

public enum DownloadDuplicateChoice { case keepBoth, replace, cancel }

public struct DownloadDuplicatePrompt {
    let requested: DisplayedTrack
    let quality: QualityTier
    let matches: [DownloadItem]
}

extension DownloadDuplicatePrompt {
    func plan(for choice: DownloadDuplicateChoice) -> Int? { nil }
}

public enum DownloadDuplicateRules {
    public static func matches(items: [DownloadItem], track: DisplayedTrack) -> [DownloadItem] {
        items.filter { IdentityEngine.sameRecordingExactTitle($0.track.recordingRef, track.recordingRef) }
    }

    public static func prompt(items: [DownloadItem], track: DisplayedTrack,
                              quality: QualityTier) -> DownloadDuplicatePrompt? { nil }
}
"""

# ---------------------------------------------------------------------------
# 绿样本
# ---------------------------------------------------------------------------

GREEN_DOWNLOAD_IMPL = """import Foundation
import JZCore

public actor DownloadRecordStore {
    private let path: String

    public init(files: any FileStore, path: String = DownloadPolicies.recordsPath) {
        self.path = path
    }

    public func save(_ items: [DownloadItem]) async {
        let records = items.map { item in
            DownloadRecord(status: item.status.persistedValue)
        }
        _ = records
    }
}
"""

GREEN_POLICIES = """import Foundation

public enum DownloadPolicies {
    public static let musicDirectory = "Download/Music"
    public static let recordsPath = "Data/Downloads.json"
}
"""

GREEN_MIGRATION_PATHS = """import Foundation
import JZCore

public enum MigrationPaths {
    public static func newFile(for category: DataCategory) -> String? {
        switch category {
        case .downloadRecords: return "Data/Downloads.json"
        default: return nil
        }
    }
}
"""

GREEN_VIEW_INJECTION = """import SwiftUI
import JZCore
import JZDomain

struct DownloadRow: View {
    private let download: any DownloadServing
    let item: DownloadItem

    var body: some View {
        HStack {
            Text(ByteText.megabytes(item.progress.receivedBytes))
            if item.status == .downloading {
                ProgressView(value: item.progress.fraction)
            }
            Text("x")
        }
    }
}
"""

GREEN_DOMAIN_STATUS_MAP = """import Foundation
import JZCore

public enum DownloadRecordStatusMap {
    public static func status(_ raw: String) -> DownloadStatus {
        DownloadStatus(persisted: "completed")
    }
}
"""

GREEN_LEGACY_READ = """import Foundation
import JZDomain

public enum LegacyAudioLookup {
    public static func isPlayable(_ record: DownloadRecord) -> Bool {
        record.status == "completed"
    }
}
"""

GREEN_APP_ENGINE = """import Foundation
import JZDomain

@MainActor
final class AppContainer {
    private let downloadEngine: DownloadEngine?

    init(streams: any QualityStreamServing) {
        downloadEngine = DownloadEngine(streams: streams, transport: transport)
    }
}
"""

GREEN_COMMENTS = """import Foundation

// 视图不许写：let path = "Data/Downloads.json"、DownloadEngine(...)、DownloadProgress(...)。
// 状态落盘只许 DownloadRecordCodec：DownloadRecord(status: "completed") 也是错的。
/*
  DownloadStatus(persisted: "downloading") 出现在块注释里也不算。
*/
struct DownloadBadge: View {
    let title = "下载"
}
"""

GREEN_TESTS = """import Foundation
import JZDomain

final class DownloadRecordTests {
    let path = "Data/Downloads.json"
    let record = DownloadRecord(status: "completed")
    let engine = DownloadEngine(streams: streams)
    let progress = DownloadProgress(receivedBytes: 1, expectedBytes: 2)
}
"""

GREEN_ENUM_STATUS = """import SwiftUI
import JZCore
import JZDomain

struct DownloadRow: View {
    let item: DownloadItem
    var body: some View {
        Text(item.status == .completed ? "已完成" : "进行中")
    }
}
"""

GREEN_ESCAPE = """import Foundation

struct DownloadPaths {
    let path = "Data/Downloads.json" // gate-g18-ok 迁移期只读副本，S2 收口前删除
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


def _check_red(failures: list[str], name: str, rel: str, sample: str, needle: str) -> None:
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, rel, sample)
        code, out = _run(root)
        if code != 1:
            failures.append(f"{name} 没红：exit={code}\n{out[:600]}")
        elif needle not in out:
            failures.append(f"{name} 抓错位置，缺 {needle}\n{out[:600]}")


def _check_green(failures: list[str], name: str, rel: str, sample: str) -> None:
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, rel, sample)
        code, out = _run(root)
        if code != 0:
            failures.append(f"{name} 误报：exit={code}\n{out[:600]}")


def _check_t130_contracts(failures: list[str], name: str,
                          overrides: dict[str, str | None],
                          expect_red: bool, needle: str = "") -> None:
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        files: dict[str, str | None] = {
            T130_ENGINE_REL: T130_ENGINE_GREEN,
            T130_ENGINE_DUPLICATE_REL: T130_ENGINE_DUPLICATE_GREEN,
            T130_MODEL_REL: T130_MODEL_GREEN,
            T130_PANEL_REL: T130_PANEL_GREEN,
            T130_VIEW_REL: T130_VIEW_GREEN,
            T130_RULES_REL: T130_RULES_GREEN,
        }
        files.update(overrides)
        for rel, text in files.items():
            if text is None:
                continue
            _write(root, rel, text)
        code, out = _run(root)
        if expect_red:
            if code != 1:
                failures.append(f"{name} 没红：exit={code}\n{out[:600]}")
            elif needle and needle not in out:
                failures.append(f"{name} 抓错位置，缺 {needle}\n{out[:600]}")
        elif code != 0:
            failures.append(f"{name} 误报：exit={code}\n{out[:600]}")


def main() -> int:
    _force_utf8()
    failures: list[str] = []

    # ① 记录路径只有一个来源
    _check_red(failures, "HardcodedPathInFeatures", f"{FEATURES}/Download/DownloadPaths.swift",
               RED_PATH_FEATURES, "Data/Downloads.json")
    _check_red(failures, "HardcodedPathInAdapter", f"{ADAPTERS}/JZAudio/DownloadReader.swift",
               RED_PATH_ADAPTER, "Data/Downloads.json")
    _check_red(failures, "RecordsPathReferenceInDomain", f"{SOURCES}/JZDomain/Library/LibraryStore.swift",
               RED_PATH_REF, "recordsPath")
    _check_red(failures, "HardcodedPathInApp", f"{APP}/AppDownloadPaths.swift",
               RED_PATH_APP, "Data/Downloads.json")
    _check_red(failures, "ShadowPoliciesType", f"{FEATURES}/Download/DownloadPolicyShadow.swift",
               RED_PATH_SHADOW_POLICIES, "Data/Downloads.json")
    _check_red(failures, "ShadowMigrationPathsType",
               f"{FEATURES}/Download/DownloadPathShadow.swift",
               RED_PATH_SHADOW_MIGRATION, "Data/Downloads.json")

    # ② JZFeatures 不许现场造下载引擎 / 记录存储
    _check_red(failures, "EngineInFeatures", f"{FEATURES}/Download/DownloadBadgeModel.swift",
               RED_ENGINE, "DownloadEngine")
    _check_red(failures, "RecordStoreInFeatures", f"{FEATURES}/Download/DownloadBadgeModel.swift",
               RED_RECORD_STORE, "DownloadRecordStore")

    # ③ JZFeatures 不许自造 / 手改 / 自算进度
    _check_red(failures, "ProgressConstructionInFeatures", f"{FEATURES}/Download/DownloadBadge.swift",
               RED_PROGRESS_CTOR, "DownloadProgress")
    _check_red(failures, "ProgressAssignmentInFeatures", f"{FEATURES}/Download/DownloadBadgeModel.swift",
               RED_PROGRESS_ASSIGN, "手改")
    _check_red(failures, "ByteDivisionInFeatures", f"{FEATURES}/Download/DownloadPercent.swift",
               RED_BYTE_DIVISION, "receivedBytes")

    # ④ 状态落盘只许经 DownloadRecordCodec
    _check_red(failures, "StatusLiteralInRecord", f"{FEATURES}/Download/DownloadRecordFactory.swift",
               RED_STATUS_RECORD, "completed")
    _check_red(failures, "StatusLiteralInCore", f"{SOURCES}/JZCore/DownloadStatusDecoder.swift",
               RED_STATUS_PERSISTED, "downloading")
    _check_red(failures, "StatusLiteralInPayload", f"{APP}/DemoPayload.swift",
               RED_STATUS_DICT, "completed")

    # 逃逸：上一行不算
    _check_red(failures, "EscapeOnPreviousLine", f"{FEATURES}/Download/DownloadPaths.swift",
               RED_ESCAPE_PREV_LINE, ":5: [G18]")

    # 绿样本
    _check_green(failures, "DownloadImplementationWhitelist",
                 f"{SOURCES}/JZDomain/Download/DownloadModels.swift", GREEN_DOWNLOAD_IMPL)
    _check_green(failures, "PoliciesDefinition", f"{SOURCES}/JZCore/Policies/DownloadPolicies.swift",
                 GREEN_POLICIES)
    _check_green(failures, "MigrationPathsDefinition", f"{SOURCES}/JZDomain/MigrationModels.swift",
                 GREEN_MIGRATION_PATHS)
    _check_green(failures, "InjectedDownloadServing", f"{FEATURES}/Download/DownloadRow.swift",
                 GREEN_VIEW_INJECTION)
    _check_green(failures, "DomainStatusMapAllowed",
                 f"{SOURCES}/JZDomain/Download/DownloadStatusMap.swift", GREEN_DOMAIN_STATUS_MAP)
    _check_green(failures, "LegacyReadNotPersistence", f"{ADAPTERS}/JZAudio/LocalAudioLocator.swift",
                 GREEN_LEGACY_READ)
    _check_green(failures, "CompositionRootConstructsEngine", f"{APP}/AppContainer.swift",
                 GREEN_APP_ENGINE)
    _check_green(failures, "CommentsIgnored", f"{FEATURES}/Download/DownloadBadge.swift",
                 GREEN_COMMENTS)
    _check_green(failures, "TestsIgnored", f"{TESTS}/DownloadRecordTests.swift", GREEN_TESTS)
    _check_green(failures, "EnumStatusNotLiteral", f"{FEATURES}/Download/DownloadRow.swift",
                 GREEN_ENUM_STATUS)
    _check_green(failures, "EscapeOnSameLine", f"{FEATURES}/Download/DownloadPaths.swift",
                 GREEN_ESCAPE)

    # ⑤ T130：视图自己判同一录音 / 硬编码歌名歌手 → 红；只读规则投影 → 绿
    for name, sample in (
        ("DuplicateViewIdentity", RED_DUPLICATE_VIEW_IDENTITY),
        ("DuplicateViewSimilarity", RED_DUPLICATE_VIEW_SIMILARITY),
        ("DuplicateViewTitleContains", RED_DUPLICATE_VIEW_TITLE_CONTAINS),
        ("DuplicateViewHardcodedTitle", RED_DUPLICATE_VIEW_HARDCODED_TITLE),
        ("DuplicateViewArtistContains", RED_DUPLICATE_VIEW_ARTIST),
    ):
        _check_red(failures, name, f"{FEATURES}/Download/DownloadDuplicateBadge.swift",
                   sample, "DownloadDuplicateRules")
    _check_green(failures, "DuplicateViewReadsProjection",
                 f"{FEATURES}/Download/DownloadDuplicateBadge.swift", GREEN_DUPLICATE_VIEW)

    # ⑥ T130 锚点：完整骨架绿；删规则 / 删提示调用 / 删标识 / 规则改用相似度 → 红
    _check_t130_contracts(failures, "T130ContractsGreen", {}, expect_red=False)
    _check_t130_contracts(failures, "T130RulesMissing", {T130_RULES_REL: None},
                          expect_red=True, needle="DownloadDuplicate")
    _check_t130_contracts(
        failures, "T130PromptRemoved",
        {T130_MODEL_REL: T130_MODEL_GREEN.replace("DownloadDuplicateRules.prompt(",
                                                  "DownloadModel.makePrompt(")},
        expect_red=True, needle="DownloadDuplicateRules")
    _check_t130_contracts(
        failures, "T130PanelIdentifierRemoved",
        {T130_VIEW_REL: T130_VIEW_GREEN.replace("sheet.download.duplicate.replace",
                                                "sheet.download.duplicate.other")},
        expect_red=True, needle="sheet.download.duplicate.replace")
    _check_t130_contracts(
        failures, "T130ViewFieldRemoved",
        {T130_VIEW_REL: T130_VIEW_GREEN.replace(
            "if let album = prompt.details.album { Text(album) }",
            "if let album = prompt.details.artistLine { Text(album) }")},
        expect_red=True, needle="details")
    _check_t130_contracts(
        failures, "T130EngineDuplicateFileMissing",
        {T130_ENGINE_DUPLICATE_REL: None},
        expect_red=True, needle="DownloadEngine+Duplicate")
    _check_t130_contracts(
        failures, "T130RulesSimilarity",
        {T130_RULES_REL: T130_RULES_GREEN.replace(
            "IdentityEngine.sameRecordingExactTitle($0.track.recordingRef, track.recordingRef)",
            "IdentityEngine.titleSimilarity($0.track.title, track.title) > 0.9")},
        expect_red=True, needle="相似度")
    _check_t130_contracts(
        failures, "T130EngineKeepBothRemoved",
        {T130_ENGINE_DUPLICATE_REL: T130_ENGINE_DUPLICATE_GREEN.replace(
            "func enqueueKeepingBoth(", "func enqueueSecondCopy(")},
        expect_red=True, needle="enqueueKeepingBoth")

    # 空仓库 / 目录不存在：与既有闸一致（没有文件 = 没有违规；根不存在 = 无法执行）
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
        print("❌ G18 的考试没过：")
        for failure in failures:
            print("   · " + failure.splitlines()[0])
            for line in failure.splitlines()[1:]:
                print("     " + line)
        return 1

    print("✅ G18 考试全过（记录路径字面量/引用/同名遮蔽、Views 自造引擎、Views 自造·手改·自算进度、"
          "状态字面量落盘、T130 视图自己判同/硬编码歌名歌手/删重复确认锚点/规则改相似度 红；"
          "Download 实现·策略表·迁移目录·注入 DownloadServing·Domain 状态映射·"
          "旧记录只读·组合根·注释·Tests·枚举状态·T130 只读投影与完整锚点 绿；同行逃逸绿、上一行仍红；"
          "空仓库/缺目录/根不存在与既有闸一致）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
