#!/usr/bin/env python3
"""G29 的考试：导出诊断约束（R1–R4）违规写法必须红；合规写法/注释/字符串/越界/逃逸必须绿；缺文件不静默绿。

红样本（逐条对应闸的四组规则）：
  R1 诊断读只点：marker 出现在 AboutScreen / App 其它文件；marker 写在读取调用上一行；marker 无用途词
      （裸 marker / 无意义理由）；marker 在块注释里；marker 在字符串里；Exporter 里多一行带 marker 的
      非读取行；非白名单文件带 marker + `gate-g29-ok` 仍红（R1 不吃 gate-g29-ok 逃逸）；
  R2 builder 纯：builder 追加 10 token（`FileManager`/`FileStore`/`URLSession`/`UserDefaults`/
      `DiagnosticsReading`/`recentEntries`/`Date()`/`Date.init`/`UUID()`/`try?`）一次计数 10；
      `DiagnosticsExportBuilder+Trim.swift` 也扫（`Date()`）；
  R3 上限/目录/前缀单一源：builder `5_000_000`；builder `5 * 1024 * 1024`；Models `5_000_000`；
      Exporter `"诊断"`+`"诊断/"`（2）；Exporter `"diagnostics-"`/`"diagnostics-\\(stamp).json"`/
      `"diagnostics-2026-01-01.json"`（3）；builder 缺 `ExportPolicies.maxDiagnosticsBytes`；
      exporter 缺 `ExportPolicies.directory` / 缺 `diagnosticsFileName`；ExportPolicies 缺
      `diagnosticsPrefix`；`favoritesPrefix == diagnosticsPrefix`；`diagnosticsPrefix` 写错；
      `favoritesPrefix` 写错；`directory` 写错；`maxDiagnosticsBytes` 写错；缺 `diagnosticsFileName(at:)`；
      `diagnosticsFileName` 不引用 `diagnosticsPrefix`；
  R4 入口/旧按钮/不混收藏/不冒充备份：`exportDiagnostics(` 调用出 SettingsScreen/App；声明出
      AboutScreen；`about.exportDiagnostics` 标识出 AboutScreen；AboutScreen 缺 `.result` 标识 /
      缺调用；SettingsModel 缺 exporter 调用 / 缺定义；Models/Exporter 缺协议/实现声明；
      `settings.exportFavorites` 出 SettingsSectionStorage；`settings.exportFavorites` /
      `settings.exportNote` 缺失；`FavoritesExporter` / `MigrationPaths.newFile(for: .favorites)` /
      `"favorites-"` / `"Data/Favorites.json"` 出现在 DiagnosticsExport*；`"诊断备份"` 出现在
      AboutCopy / App 文件。
逃逸样本：R2/R3/R4 同行带理由绿（Date()/5_000_000/favorites-/about 标识）；无效形态仍红（裸标记、
  上一行、块注释、字符串、其它闸、仅放行同一行、R1 不吃 gate-g29-ok、缺文件不可逃逸）。
绿样本：完整契约树（ExportPolicies 四常量 + fileName 用 prefix；纯 builder 引 maxBytes + 错误 token
  `diagnostics-too-large`/`diagnostics-encode` 放行 + `Date` 类型/`ISO8601DateFormatter`；
  Exporter 唯一读点同行 marker + 用途词 + `ExportPolicies.directory + "/" + diagnosticsFileName`；
  PlaybackDiagnosticsModel 展示 marker；AboutScreen 两个标识 + CTA 调用；SettingsModel 定义+调
  exporter；SettingsSectionStorage 保留 `settings.exportFavorites`/`settings.exportNote`；AboutCopy
  「不做备份同步」；AppContainer 注释里的 `diagnostics-read-ok`/`诊断/`/`favorites-` 不算；
  `GreenAltMarkerUsage`（另一组合法用途词）；`GreenNotBackupCopy`（「不是备份」不误伤）；
  `GreenOutOfScope`（UITests/Tests 里 marker/5_000_000/Date()/诊断备份/exportDiagnostics 调用不红）。
另验：缺 8 个锚点逐个红（每个 1 条、报在期望路径第 1 行）；ios-v3 存在但无 Swift 锚点 → exit 1（8 条）；
  空仓库/无 ios-v3 绿；根不存在 exit 2。

用法：python tools/gates/g29_diagnostics_export_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g29_diagnostics_export.py")

CORE = "ios-v3/Packages/JZCoreKit/Sources/JZCore"
CORE_POLICIES = f"{CORE}/Policies"
DOMAIN = "ios-v3/Packages/JZCoreKit/Sources/JZDomain"
DOMAIN_SETTINGS = f"{DOMAIN}/Settings"
FEATURES = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures"
FEATURES_SETTINGS = f"{FEATURES}/Settings"

MODELS_FILE = f"{DOMAIN_SETTINGS}/DiagnosticsExportModels.swift"
BUILDER_FILE = f"{DOMAIN_SETTINGS}/DiagnosticsExportBuilder.swift"
EXPORTER_FILE = f"{DOMAIN_SETTINGS}/DiagnosticsExporter.swift"
EXPORT_POLICIES_FILE = f"{CORE_POLICIES}/ExportPolicies.swift"
PLAYBACK_DIAG_FILE = f"{FEATURES_SETTINGS}/PlaybackDiagnosticsModel.swift"
ABOUT_SCREEN_FILE = f"{FEATURES_SETTINGS}/AboutScreen.swift"
SETTINGS_MODEL_FILE = f"{FEATURES_SETTINGS}/SettingsModel.swift"
SETTINGS_STORAGE_FILE = f"{FEATURES_SETTINGS}/SettingsSectionStorage.swift"
ABOUT_COPY_FILE = f"{CORE}/AboutCopy.swift"
APP_CONTAINER_FILE = "ios-v3/App/AppContainer.swift"
UITESTS = "ios-v3/UITests/SettingsExportUITests.swift"
TESTS = "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/DiagnosticsExportProbeTests.swift"

# ---------------------------------------------------------------------------
# 绿样本（真实契约形态）
# ---------------------------------------------------------------------------

GREEN_EXPORT_POLICIES = """import Foundation

public enum ExportPolicies {
    public static let directory = "诊断"
    public static let favoritesPrefix = "favorites-"
    public static let fileExtension = "json"

    public static let diagnosticsPrefix = "diagnostics-"
    public static let maxDiagnosticsBytes = 5_000_000
    public static let maxDiagnosticsLogEntries = DiagnosticsPolicy.bufferEntries
    public static let maxDiagnosticsFailures = 200
    public static let maxDiagnosticsEventCharacters = 2_000
    public static let diagnosticsSchemaVersion = 1
    public static let diagnosticsFormat = "jz-diagnostics"

    public static func favoritesFileName(at date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        let stamp = formatter.string(from: date).replacingOccurrences(of: ":", with: "-")
        return favoritesPrefix + stamp + "." + fileExtension
    }

    /// 诊断文件名：`diagnostics-<UTC ISO8601，冒号换连字符>.json`（与收藏导出同格式、前缀不同）。
    public static func diagnosticsFileName(at date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        let stamp = formatter.string(from: date).replacingOccurrences(of: ":", with: "-")
        return diagnosticsPrefix + stamp + "." + fileExtension
    }
}
"""

GREEN_MODELS = """import Foundation
import JZCore

public struct DiagnosticsAppInfo: Codable, Equatable, Sendable {
    public let version: String
    public let build: String
}

public struct DiagnosticsExportInput: Sendable {
    public let generatedAt: Date
    public let app: DiagnosticsAppInfo
}

public struct DiagnosticsExportResult: Codable, Equatable, Sendable {
    public let fileName: String
    public let path: String
    public let bytes: Int
}

public protocol DiagnosticsExporting: Sendable {
    func exportDiagnostics() async throws(AppFailure) -> DiagnosticsExportResult
}
"""

GREEN_BUILDER = """import Foundation
import JZCore

/// 绿样本：纯 builder（无 IO/无 Date()/无 UUID()/无 try?）；时间由 input 注入。
/// 允许：`Date` 类型标注、ISO8601DateFormatter、JSONEncoder、try encoder.encode、错误 token。
public enum DiagnosticsExportBuilder {
    public static func build(_ input: DiagnosticsExportInput) throws(AppFailure) -> Data {
        let stamp = ExportTimestamp.iso8601(input.generatedAt)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data: Data
        do {
            data = try encoder.encode(["generatedAt": stamp, "app": input.app.version])
        } catch {
            throw AppFailure.unknown("diagnostics-encode")
        }
        guard data.count < ExportPolicies.maxDiagnosticsBytes else {
            throw AppFailure.unknown("diagnostics-too-large")
        }
        return data
    }
}

private enum ExportTimestamp {
    static func iso8601(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }
}
"""

GREEN_EXPORTER = """import Foundation
import JZCore

/// 绿样本：唯一诊断读点（本文件一行）+ 唯一写路径；不读收藏源/不写 Data/。
/// 注释里提 diagnostics-read-ok / 诊断/ / favorites- / Data/ 不算（只看真 marker 行与字符串）。
public struct DiagnosticsExporter: DiagnosticsExporting {
    private let files: any FileStore
    private let diagnostics: any DiagnosticsReading
    private let clock: @Sendable () -> Date

    public init(files: any FileStore,
                diagnostics: any DiagnosticsReading,
                clock: @escaping @Sendable () -> Date = { Date() }) {
        self.files = files
        self.diagnostics = diagnostics
        self.clock = clock
    }

    public func exportDiagnostics() async throws(AppFailure) -> DiagnosticsExportResult {
        let entries = await diagnostics.recentEntries(limit: ExportPolicies.maxDiagnosticsLogEntries) // diagnostics-read-ok 导出诊断只写入文件，不进任何业务分支
        let now = clock()
        let fileName = ExportPolicies.diagnosticsFileName(at: now)
        let path = ExportPolicies.directory + "/" + fileName
        let data = try DiagnosticsExportBuilder.build(
            DiagnosticsExportInput(generatedAt: now,
                                   app: DiagnosticsAppInfo(version: "2.5.0", build: "1")))
        do {
            try await files.writeAtomically(data, to: path)
            return DiagnosticsExportResult(fileName: fileName, path: path, bytes: data.count)
        } catch {
            throw AppFailure.unknown("diagnostics-export")
        }
    }
}
"""

GREEN_PLAYBACK_DIAG = """import Foundation
import JZCore
import JZDomain

/// 绿样本：播放诊断页只展示（合法读点 1；marker 同行有读调用与用途词）。
@MainActor
@Observable
public final class PlaybackDiagnosticsModel {
    public private(set) var entries: [DiagnosticEntry] = []
    private let reader: any DiagnosticsReading

    public init(reader: any DiagnosticsReading) {
        self.reader = reader
    }

    public func refresh() async {
        entries = await reader.recentEntries(limit: DiagnosticsPolicy.bufferEntries) // diagnostics-read-ok 播放诊断页只展示，不进任何业务分支
    }
}
"""

GREEN_ABOUT_SCREEN = """import SwiftUI
import JZCore
import JZDomain

/// 绿样本：关于页是诊断导出主入口（about.exportDiagnostics + result；调用 model.exportDiagnostics）。
@MainActor
public struct AboutScreen: View {
    private let model: SettingsModel
    private let diagnostics: PlaybackDiagnosticsModel

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading) {
                Text("诊断记录 \\(diagnostics.entryCount) 条")
                    .accessibilityIdentifier("about.diagnostics")
                Button {
                    Task { await model.exportDiagnostics() }
                } label: {
                    Text(AboutCopy.exportButtonTitle)
                }
                .accessibilityIdentifier("about.exportDiagnostics")
                Text(model.diagnosticsExportNote ?? "")
                    .accessibilityIdentifier("about.exportDiagnostics.result")
            }
        }
    }
}
"""

GREEN_SETTINGS_MODEL = """import Foundation
import JZCore
import JZDomain

/// 绿样本：模型只维护导出状态；真正导出经 DiagnosticsExporting 端口。
@MainActor
@Observable
public final class SettingsModel {
    public private(set) var diagnosticsExportNote: String?
    public private(set) var isExportingDiagnostics = false
    private let diagnosticsExporter: any DiagnosticsExporting

    public init(diagnosticsExporter: any DiagnosticsExporting) {
        self.diagnosticsExporter = diagnosticsExporter
    }

    public func exportFavorites() async {
        let result = try? await favoritesExporter.exportFavorites()
        _ = result
    }

    public func exportDiagnostics() async {
        guard !isExportingDiagnostics else { return }
        isExportingDiagnostics = true
        defer { isExportingDiagnostics = false }
        do {
            let result = try await diagnosticsExporter.exportDiagnostics()
            diagnosticsExportNote = FailureCopy.exportDiagnosticsDone(result.fileName)
        } catch {
            diagnosticsExportNote = FailureCopy.exportDiagnosticsFailed
        }
    }
}
"""

GREEN_SETTINGS_STORAGE = """import SwiftUI
import JZCore
import JZDomain

/// 绿样本：设置存储组旧按钮/旧提示保持原处（settings.exportFavorites / settings.exportNote）。
struct SettingsSectionStorage: View {
    let model: SettingsModel

    var body: some View {
        VStack {
            Button("导出收藏数据（排查用）") {
                Task { await model.exportFavorites() }
            }
            .accessibilityIdentifier("settings.exportFavorites")
            if let note = model.exportNote {
                Text(note)
                    .accessibilityIdentifier("settings.exportNote")
            }
        }
    }
}
"""

GREEN_ABOUT_COPY = """import Foundation

/// 绿样本：留存三句含「不做备份同步」；「导出诊断文件」不是备份（不含「诊断备份」）。
public enum AboutCopy {
    public static let feedback = "需要反馈时：点下面「导出诊断文件」，把导出的文件发给发包的人；里面有版本、设备、最近日志和设置摘要，不含音频。"
    public static let exportButtonTitle = "导出诊断文件"
    public static let retentionLocal = "不做备份同步，数据只在本机。"
    public static let diagnosticsHint = "在「播放 → 播放诊断」里查看和复制最近记录。"
}
"""

GREEN_APP_CONTAINER = """import Foundation
import JZCore
import JZDomain

/// 绿样本：App 组合根只装配；注释里提 diagnostics-read-ok / 诊断/ / favorites- / Data/ / 5_000_000 不算。
@MainActor
final class AppContainer {
    let diagnosticsExporter: any DiagnosticsExporting

    init() {
        // 唯一诊断读点在 DiagnosticsExporter 内（同行 diagnostics-read-ok）；App 这里只装配。
        self.diagnosticsExporter = DiagnosticsExporter(files: FileStoreLive(),
                                                       diagnostics: DiagnosticsLive())
    }
}
"""

GREEN_COMMENTS = """import Foundation

/// 绿样本：注释/块注释里的同形文本不算（R1 只看 `// diagnostics-read-ok` 形态；R2/R3/R4 注释跳过）。
/// 唯一诊断读点在 DiagnosticsExporter 内（同行 diagnostics-read-ok）；App 这里只装配。
/*
 diagnostics-read-ok 只展示
 Date()
 5_000_000
 诊断备份
 favorites-
 Data/Favorites.json
 about.exportDiagnostics
 settings.exportFavorites
 exportDiagnostics()
 FavoritesExporter
 MigrationPaths.newFile(for: .favorites)
 */
public enum ProbeComments {
    public static let note = "普通说明：导出诊断文件发给开发者排查"
}
"""

GREEN_UITESTS = """import XCTest

/// 绿样本：UITests 不扫描（marker / 5_000_000 / Date() / 诊断备份 / exportDiagnostics 调用都不红）。
final class SettingsExportUITests: XCTestCase {
    func testExport() {
        _ = "about.exportDiagnostics"
        _ = "settings.exportFavorites"
        _ = "诊断备份"
        _ = 5_000_000
        _ = Date()
        _ = FavoritesExporter.self
        _ = MigrationPaths.newFile(for: .favorites)
        _ = exportDiagnostics()
        let x = reader.recentEntries(limit: 1) // diagnostics-read-ok 只展示
        _ = x
    }
}
"""

GREEN_TESTS = """import XCTest
@testable import JZCore
@testable import JZDomain

/// 绿样本：Tests 不扫描（Date()/5_000_000/诊断备份/DiagnosticsReading 假件/exportDiagnostics 调用都不红）。
final class DiagnosticsExportProbeTests: XCTestCase {
    func testBuilder() {
        let now = Date()
        let cap = 5_000_000
        _ = "诊断备份"
        _ = cap
        _ = now
        let exporter = DiagnosticsExporter(files: FakeFileStore(), diagnostics: FakeReading(), clock: { now })
        _ = exporter
    }
}
"""


def _green_files() -> dict[str, str]:
    return {
        MODELS_FILE: GREEN_MODELS,
        BUILDER_FILE: GREEN_BUILDER,
        EXPORTER_FILE: GREEN_EXPORTER,
        EXPORT_POLICIES_FILE: GREEN_EXPORT_POLICIES,
        PLAYBACK_DIAG_FILE: GREEN_PLAYBACK_DIAG,
        ABOUT_SCREEN_FILE: GREEN_ABOUT_SCREEN,
        SETTINGS_MODEL_FILE: GREEN_SETTINGS_MODEL,
        SETTINGS_STORAGE_FILE: GREEN_SETTINGS_STORAGE,
        ABOUT_COPY_FILE: GREEN_ABOUT_COPY,
        APP_CONTAINER_FILE: GREEN_APP_CONTAINER,
        f"{CORE}/ProbeComments.swift": GREEN_COMMENTS,
        UITESTS: GREEN_UITESTS,
        TESTS: GREEN_TESTS,
    }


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


def _line_of(text: str, needle: str, start: int = 0) -> int:
    return text.count("\n", 0, text.index(needle, start)) + 1


def _at(rel: str, sample: str, needle: str) -> str:
    """期望的 `path:line: [G29]` 位置串。"""
    return f"{rel}:{_line_of(sample, needle)}: [G29]"


def _at_after(rel: str, sample: str, anchor: str, needle: str) -> str:
    start = sample.index(anchor)
    return f"{rel}:{_line_of(sample, needle, start)}: [G29]"


def _replace_once(text: str, old: str, new: str) -> str:
    assert old in text, f"样本里找不到要替换的片段：{old!r}"
    return text.replace(old, new, 1)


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
            failures.append(f"{name} 没红：exit={code}\n{out[:900]}")
            return
        for needle in needles:
            if needle not in out:
                failures.append(f"{name} 抓错位置/消息，缺 {needle}\n{out[:900]}")
        for token in must_contain or []:
            if token not in out:
                failures.append(f"{name} 输出缺少 {token}\n{out[:900]}")
        if expect_count is not None:
            actual = out.count(": [G29]")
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
    _check_green_tree(failures, name, {rel: sample})


def _check_exit(failures: list[str], name: str, files: dict[str, str],
                expected: int, must_contain: list[str] | None = None,
                expect_count: int | None = None) -> None:
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        for rel, sample in files.items():
            _write(root, rel, sample)
        code, out = _run(root)
        if code != expected:
            failures.append(f"{name} 期望 exit {expected}，实际 {code}\n{out[:900]}")
            return
        for token in must_contain or []:
            if token not in out:
                failures.append(f"{name} 输出缺少 {token}\n{out[:900]}")
        if expect_count is not None:
            actual = out.count(": [G29]")
            if actual != expect_count:
                failures.append(f"{name} 违规条数不对：期望 {expect_count}，实际 {actual}\n{out[:900]}")


def _red_in_green(failures: list[str], name: str, rel: str, sample: str,
                  needles: list[str], expect_count: int | None = None,
                  must_contain: list[str] | None = None) -> None:
    files = _green_files()
    files[rel] = sample
    _check_red_tree(failures, name, files, needles, expect_count, must_contain)


def _green_plus(failures: list[str], name: str, extra: dict[str, str]) -> None:
    files = _green_files()
    files.update(extra)
    _check_green_tree(failures, name, files)


def main() -> int:
    _force_utf8()
    failures: list[str] = []

    # ================= R1：诊断读只点 =================
    sample = GREEN_ABOUT_SCREEN.rstrip() + (
        "\n\nextension AboutScreen {\n"
        "    func g29BadRead(_ reader: any DiagnosticsReading) async {\n"
        "        _ = await reader.recentEntries(limit: 1) // diagnostics-read-ok 播放诊断页只展示，不进任何业务分支\n"
        "    }\n"
        "}\n"
    )
    _red_in_green(
        failures, "R1MarkerInAboutScreen", ABOUT_SCREEN_FILE, sample,
        [_at(ABOUT_SCREEN_FILE, sample, "reader.recentEntries(limit: 1) // diagnostics-read-ok")],
        expect_count=1, must_contain=["只许出现在"],
    )

    diag_app = """import Foundation
import JZCore

enum ProbeDiag {
    static func show(_ reader: any DiagnosticsReading) async {
        _ = await reader.recentEntries(limit: 1) // diagnostics-read-ok 只展示，不进业务分支
    }
}
"""
    _red_in_green(
        failures, "R1MarkerInAppFile", "ios-v3/App/ProbeDiag.swift", diag_app,
        [_at("ios-v3/App/ProbeDiag.swift", diag_app, "reader.recentEntries(limit: 1) // diagnostics-read-ok")],
        expect_count=1, must_contain=["只许出现在"],
    )

    sample = _replace_once(
        GREEN_PLAYBACK_DIAG,
        "        entries = await reader.recentEntries(limit: DiagnosticsPolicy.bufferEntries) // diagnostics-read-ok 播放诊断页只展示，不进任何业务分支\n",
        "        // diagnostics-read-ok 播放诊断页只展示，不进任何业务分支\n"
        "        entries = await reader.recentEntries(limit: DiagnosticsPolicy.bufferEntries)\n",
    )
    _red_in_green(
        failures, "R1MarkerPrevLine", PLAYBACK_DIAG_FILE, sample,
        [_at(PLAYBACK_DIAG_FILE, sample, "// diagnostics-read-ok 播放诊断页只展示")],
        expect_count=1, must_contain=["必须与诊断读调用同一行"],
    )

    sample = _replace_once(
        GREEN_PLAYBACK_DIAG,
        "// diagnostics-read-ok 播放诊断页只展示，不进任何业务分支",
        "// diagnostics-read-ok",
    )
    _red_in_green(
        failures, "R1MarkerBareNoUsage", PLAYBACK_DIAG_FILE, sample,
        [_at(PLAYBACK_DIAG_FILE, sample, "reader.recentEntries(limit: DiagnosticsPolicy.bufferEntries) // diagnostics-read-ok")],
        expect_count=1, must_contain=["缺用途词"],
    )

    sample = _replace_once(
        GREEN_PLAYBACK_DIAG,
        "// diagnostics-read-ok 播放诊断页只展示，不进任何业务分支",
        "// diagnostics-read-ok 验收探针，M8 收口删除",
    )
    _red_in_green(
        failures, "R1MarkerMeaninglessReason", PLAYBACK_DIAG_FILE, sample,
        [_at(PLAYBACK_DIAG_FILE, sample, "// diagnostics-read-ok 验收探针")],
        expect_count=1, must_contain=["缺用途词"],
    )

    sample = _replace_once(
        GREEN_PLAYBACK_DIAG,
        "// diagnostics-read-ok 播放诊断页只展示，不进任何业务分支",
        "/* // diagnostics-read-ok 只展示，不进业务分支 */",
    )
    _red_in_green(
        failures, "R1MarkerInBlockComment", PLAYBACK_DIAG_FILE, sample,
        [_at(PLAYBACK_DIAG_FILE, sample, "/* // diagnostics-read-ok 只展示")],
        expect_count=1, must_contain=["必须写在同行 `//` 行注释"],
    )

    sample = _replace_once(
        GREEN_PLAYBACK_DIAG,
        "        entries = await reader.recentEntries(limit: DiagnosticsPolicy.bufferEntries) // diagnostics-read-ok 播放诊断页只展示，不进任何业务分支\n",
        "        entries = await reader.recentEntries(limit: DiagnosticsPolicy.bufferEntries); let note = \"// diagnostics-read-ok 只展示，不进业务分支\"\n"
        "        _ = note\n",
    )
    _red_in_green(
        failures, "R1MarkerInString", PLAYBACK_DIAG_FILE, sample,
        [_at(PLAYBACK_DIAG_FILE, sample, "let note = \"// diagnostics-read-ok")],
        expect_count=1, must_contain=["必须写在同行 `//` 行注释"],
    )

    sample = _replace_once(
        GREEN_EXPORTER,
        "        let now = clock()\n",
        "        let now = clock() // diagnostics-read-ok 只写文件，不进业务分支\n",
    )
    _red_in_green(
        failures, "R1ExtraMarkerLineInExporter", EXPORTER_FILE, sample,
        [_at(EXPORTER_FILE, sample, "let now = clock() // diagnostics-read-ok")],
        expect_count=1, must_contain=["必须与诊断读调用同一行"],
    )

    sample = GREEN_ABOUT_SCREEN.rstrip() + (
        "\n\nextension AboutScreen {\n"
        "    func g29BadRead2(_ reader: any DiagnosticsReading) async {\n"
        "        _ = await reader.recentEntries(limit: 1) // diagnostics-read-ok 只展示，不进业务分支 // gate-g29-ok 验收探针\n"
        "    }\n"
        "}\n"
    )
    _red_in_green(
        failures, "R1NotEscapableByG29Escape", ABOUT_SCREEN_FILE, sample,
        [_at(ABOUT_SCREEN_FILE, sample, "reader.recentEntries(limit: 1) // diagnostics-read-ok")],
        expect_count=1, must_contain=["只许出现在"],
    )

    # ================= R2：builder 纯 =================
    tokens = [
        ("FileManager", "_ = FileManager.default"),
        ("FileStore", "_ = FileStore.self"),
        ("URLSession", "_ = URLSession.shared"),
        ("UserDefaults", "_ = UserDefaults.standard"),
        ("DiagnosticsReading", "_ = DiagnosticsReading.self"),
        ("recentEntries", "_ = recentEntries"),
        ("Date()", "_ = Date()"),
        ("Date.init", "_ = Date.init"),
        ("UUID()", "_ = UUID()"),
        ("try?", "_ = try? JSONEncoder().encode(1)"),
    ]
    probe = "\n\n// 变异：builder 不再纯（IO/时间/随机/try?）\nprivate enum G29BuilderProbe {\n    static func touch() {\n"
    probe += "".join(f"        {line}\n" for _token, line in tokens)
    probe += "    }\n}\n"
    sample = GREEN_BUILDER.rstrip() + "\n" + probe
    _red_in_green(
        failures, "R2BuilderAllImpurityTokens", BUILDER_FILE, sample,
        [_at(BUILDER_FILE, sample, line) for _token, line in tokens],
        expect_count=len(tokens),
        must_contain=["必须纯", "FileManager", "recentEntries", "Date()", "UUID()", "try?"],
    )

    builder_variant = """import Foundation
import JZCore

public enum DiagnosticsExportBuilderTrim {
    public static func trim(_ input: DiagnosticsExportInput) -> Data {
        let now = Date()
        _ = now
        return Data()
    }
}
"""
    _red_in_green(
        failures, "R2BuilderVariantFileScanned", f"{DOMAIN_SETTINGS}/DiagnosticsExportBuilder+Trim.swift",
        builder_variant,
        [_at(f"{DOMAIN_SETTINGS}/DiagnosticsExportBuilder+Trim.swift", builder_variant, "let now = Date()")],
        expect_count=1, must_contain=["`DiagnosticsExportBuilder` 不得 `Date()`/`Date.init`"],
    )

    # ================= R3：上限/目录/前缀单一源 =================
    sample = GREEN_BUILDER.rstrip() + "\n\nprivate let g29Cap = 5_000_000\n"
    _red_in_green(
        failures, "R3BuilderHardcoded5M", BUILDER_FILE, sample,
        [_at(BUILDER_FILE, sample, "private let g29Cap = 5_000_000")],
        expect_count=1, must_contain=["不得写死 `5_000_000`"],
    )

    sample = GREEN_BUILDER.rstrip() + "\n\nprivate let g29CapExpr = 5 * 1024 * 1024\n"
    _red_in_green(
        failures, "R3BuilderHardcoded5MExpr", BUILDER_FILE, sample,
        [_at(BUILDER_FILE, sample, "private let g29CapExpr = 5 * 1024 * 1024")],
        expect_count=1, must_contain=["5 * 1024 * 1024"],
    )

    sample = GREEN_MODELS.rstrip() + "\n\nprivate let g29ModelsCap = 5_000_000\n"
    _red_in_green(
        failures, "R3ModelsHardcoded5M", MODELS_FILE, sample,
        [_at(MODELS_FILE, sample, "private let g29ModelsCap = 5_000_000")],
        expect_count=1, must_contain=["`DiagnosticsExport*` 不得写死 `5_000_000`"],
    )

    sample = GREEN_EXPORTER.rstrip() + (
        "\n\nprivate let g29DirA = \"诊断\"\n"
        "private let g29DirB = \"诊断/\"\n"
    )
    _red_in_green(
        failures, "R3ExporterDirLiterals", EXPORTER_FILE, sample,
        [_at(EXPORTER_FILE, sample, "private let g29DirA = \"诊断\""),
         _at(EXPORTER_FILE, sample, "private let g29DirB = \"诊断/\"")],
        expect_count=2, must_contain=["不得写死诊断目录"],
    )

    sample = GREEN_EXPORTER.rstrip() + (
        "\n\nprivate let g29PrefixA = \"diagnostics-\"\n"
        "private let g29PrefixB = \"diagnostics-\\(stamp).json\"\n"
        "private let g29PrefixC = \"diagnostics-2026-01-01.json\"\n"
    )
    _red_in_green(
        failures, "R3ExporterPrefixLiterals", EXPORTER_FILE, sample,
        [_at(EXPORTER_FILE, sample, "private let g29PrefixA"),
         _at(EXPORTER_FILE, sample, "private let g29PrefixB"),
         _at(EXPORTER_FILE, sample, "private let g29PrefixC")],
        expect_count=3, must_contain=["不得写死 `diagnostics-` 文件名前缀"],
    )

    minimal_builder = """import Foundation
import JZCore

public enum DiagnosticsExportBuilder {
    public static func build(_ input: DiagnosticsExportInput) throws(AppFailure) -> Data {
        Data()
    }
}
"""
    _red_in_green(
        failures, "R3BuilderMissingMaxBytesRef", BUILDER_FILE, minimal_builder,
        [f"{BUILDER_FILE}:1: [G29]"],
        expect_count=1, must_contain=["未引用 `ExportPolicies.maxDiagnosticsBytes`"],
    )

    sample = _replace_once(
        GREEN_EXPORTER,
        "        let path = ExportPolicies.directory + \"/\" + fileName\n",
        "        let path = \"tmp\" + \"/\" + fileName\n",
    )
    _red_in_green(
        failures, "R3ExporterMissingDirectoryRef", EXPORTER_FILE, sample,
        [f"{EXPORTER_FILE}:1: [G29]"],
        expect_count=1, must_contain=["未引用 `ExportPolicies.directory`"],
    )

    sample = _replace_once(
        GREEN_EXPORTER,
        "        let fileName = ExportPolicies.diagnosticsFileName(at: now)\n",
        "        let fileName = \"out.json\"\n",
    )
    _red_in_green(
        failures, "R3ExporterMissingFilenameRef", EXPORTER_FILE, sample,
        [f"{EXPORTER_FILE}:1: [G29]"],
        expect_count=1, must_contain=["未引用 `ExportPolicies.diagnosticsFileName`"],
    )

    sample = _replace_once(
        GREEN_EXPORT_POLICIES,
        "    public static let diagnosticsPrefix = \"diagnostics-\"\n",
        "    public static let diagnosticsPrefixLegacy = \"diagnostics-\"\n",
    )
    _red_in_green(
        failures, "R3PoliciesMissingDiagnosticsPrefix", EXPORT_POLICIES_FILE, sample,
        [f"{EXPORT_POLICIES_FILE}:1: [G29]"],
        expect_count=1, must_contain=["缺 `diagnosticsPrefix`"],
    )

    sample = _replace_once(
        GREEN_EXPORT_POLICIES,
        "    public static let favoritesPrefix = \"favorites-\"\n",
        "    public static let favoritesPrefix = \"diagnostics-\"\n",
    )
    _red_in_green(
        failures, "R3PoliciesSamePrefix", EXPORT_POLICIES_FILE, sample,
        [_at(EXPORT_POLICIES_FILE, sample, "public static let diagnosticsPrefix = \"diagnostics-\"")],
        expect_count=1, must_contain=["`favoritesPrefix` 与 `diagnosticsPrefix` 相同"],
    )

    sample = _replace_once(
        GREEN_EXPORT_POLICIES,
        "    public static let diagnosticsPrefix = \"diagnostics-\"\n",
        "    public static let diagnosticsPrefix = \"diag-\"\n",
    )
    _red_in_green(
        failures, "R3PoliciesWrongDiagnosticsPrefix", EXPORT_POLICIES_FILE, sample,
        [_at(EXPORT_POLICIES_FILE, sample, "public static let diagnosticsPrefix = \"diag-\"")],
        expect_count=1, must_contain=["必须 `\"diagnostics-\"`"],
    )

    sample = _replace_once(
        GREEN_EXPORT_POLICIES,
        "    public static let favoritesPrefix = \"favorites-\"\n",
        "    public static let favoritesPrefix = \"fav-\"\n",
    )
    _red_in_green(
        failures, "R3PoliciesWrongFavoritesPrefix", EXPORT_POLICIES_FILE, sample,
        [_at(EXPORT_POLICIES_FILE, sample, "public static let favoritesPrefix = \"fav-\"")],
        expect_count=1, must_contain=["必须保持 `\"favorites-\"`"],
    )

    sample = _replace_once(
        GREEN_EXPORT_POLICIES,
        "    public static let directory = \"诊断\"\n",
        "    public static let directory = \"Documents\"\n",
    )
    _red_in_green(
        failures, "R3PoliciesWrongDirectory", EXPORT_POLICIES_FILE, sample,
        [_at(EXPORT_POLICIES_FILE, sample, "public static let directory = \"Documents\"")],
        expect_count=1, must_contain=["必须 `\"诊断\"`"],
    )

    sample = _replace_once(
        GREEN_EXPORT_POLICIES,
        "    public static let maxDiagnosticsBytes = 5_000_000\n",
        "    public static let maxDiagnosticsBytes = 4_000_000\n",
    )
    _red_in_green(
        failures, "R3PoliciesWrongMaxBytes", EXPORT_POLICIES_FILE, sample,
        [_at(EXPORT_POLICIES_FILE, sample, "maxDiagnosticsBytes = 4_000_000")],
        expect_count=1, must_contain=["必须 `5_000_000`"],
    )

    sample = _replace_once(
        GREEN_EXPORT_POLICIES,
        "    /// 诊断文件名：`diagnostics-<UTC ISO8601，冒号换连字符>.json`（与收藏导出同格式、前缀不同）。\n"
        "    public static func diagnosticsFileName(at date: Date) -> String {\n"
        "        let formatter = ISO8601DateFormatter()\n"
        "        formatter.formatOptions = [.withInternetDateTime]\n"
        "        let stamp = formatter.string(from: date).replacingOccurrences(of: \":\", with: \"-\")\n"
        "        return diagnosticsPrefix + stamp + \".\" + fileExtension\n"
        "    }\n",
        "",
    )
    _red_in_green(
        failures, "R3PoliciesMissingFileNameFunc", EXPORT_POLICIES_FILE, sample,
        [f"{EXPORT_POLICIES_FILE}:1: [G29]"],
        expect_count=1, must_contain=["缺 `diagnosticsFileName(at:)`"],
    )

    sample = _replace_once(
        GREEN_EXPORT_POLICIES,
        "        return diagnosticsPrefix + stamp + \".\" + fileExtension\n",
        "        return \"diagnostics-\" + stamp + \".\" + fileExtension\n",
    )
    _red_in_green(
        failures, "R3PoliciesFileNameNotUsingPrefix", EXPORT_POLICIES_FILE, sample,
        [_at(EXPORT_POLICIES_FILE, sample, "public static func diagnosticsFileName")],
        expect_count=1, must_contain=["未引用 `diagnosticsPrefix`"],
    )

    # ================= R4：入口/旧按钮/不混收藏/不冒充备份 =================
    settings_screen = """import SwiftUI

struct SettingsScreen: View {
    let model: SettingsModel

    var body: some View {
        Button("导出") {
            Task { await model.exportDiagnostics() }
        }
    }
}
"""
    _red_in_green(
        failures, "R4CallOutsideSettingsModelAndAbout", f"{FEATURES_SETTINGS}/SettingsScreen.swift",
        settings_screen,
        [_at(f"{FEATURES_SETTINGS}/SettingsScreen.swift", settings_screen, "model.exportDiagnostics()")],
        expect_count=1, must_contain=["调用只许在"],
    )

    app_export = """import Foundation
import JZCore

enum ProbeExport {
    static func run(_ exporter: any DiagnosticsExporting) async {
        _ = try? await exporter.exportDiagnostics()
    }
}
"""
    _red_in_green(
        failures, "R4CallInApp", "ios-v3/App/ProbeExport.swift", app_export,
        [_at("ios-v3/App/ProbeExport.swift", app_export, "exporter.exportDiagnostics()")],
        expect_count=1, must_contain=["调用只许在"],
    )

    sample = GREEN_ABOUT_SCREEN.rstrip() + (
        "\n\nextension AboutScreen {\n"
        "    func exportDiagnostics() async {}\n"
        "}\n"
    )
    _red_in_green(
        failures, "R4DeclInAboutScreen", ABOUT_SCREEN_FILE, sample,
        [_at_after(ABOUT_SCREEN_FILE, sample, "extension AboutScreen", "func exportDiagnostics()")],
        expect_count=1, must_contain=["声明只许在"],
    )

    sample = GREEN_SETTINGS_MODEL.rstrip() + (
        "\n\nextension SettingsModel {\n"
        "    static let g29AboutID = \"about.exportDiagnostics\"\n"
        "}\n"
    )
    _red_in_green(
        failures, "R4AboutIdentifierOutside", SETTINGS_MODEL_FILE, sample,
        [_at(SETTINGS_MODEL_FILE, sample, "static let g29AboutID = \"about.exportDiagnostics\"")],
        expect_count=1, must_contain=["`about.exportDiagnostics` 标识只许在"],
    )

    sample = _replace_once(
        GREEN_ABOUT_SCREEN,
        "\"about.exportDiagnostics.result\"",
        "\"about.export.result\"",
    )
    _red_in_green(
        failures, "R4AboutMissingResultIdentifier", ABOUT_SCREEN_FILE, sample,
        [f"{ABOUT_SCREEN_FILE}:1: [G29]"],
        expect_count=1, must_contain=["缺 `about.exportDiagnostics.result`"],
    )

    sample = _replace_once(
        GREEN_ABOUT_SCREEN,
        "                    Task { await model.exportDiagnostics() }\n",
        "",
    )
    _red_in_green(
        failures, "R4AboutMissingCall", ABOUT_SCREEN_FILE, sample,
        [f"{ABOUT_SCREEN_FILE}:1: [G29]"],
        expect_count=1, must_contain=["缺 `exportDiagnostics()` 调用"],
    )

    sample = _replace_once(
        GREEN_SETTINGS_MODEL,
        "            let result = try await diagnosticsExporter.exportDiagnostics()\n",
        "            let result = DiagnosticsExportResult(fileName: \"x\", path: \"y\", bytes: 0)\n",
    )
    _red_in_green(
        failures, "R4SettingsModelMissingExporterCall", SETTINGS_MODEL_FILE, sample,
        [f"{SETTINGS_MODEL_FILE}:1: [G29]"],
        expect_count=1, must_contain=["缺 `diagnosticsExporter.exportDiagnostics()` 调用"],
    )

    sample = _replace_once(
        GREEN_SETTINGS_MODEL,
        "    public func exportDiagnostics() async {\n",
        "    public func exportSettingsDiagnostics() async {\n",
    )
    _red_in_green(
        failures, "R4SettingsModelMissingDecl", SETTINGS_MODEL_FILE, sample,
        [f"{SETTINGS_MODEL_FILE}:1: [G29]"],
        expect_count=1, must_contain=["缺 `func exportDiagnostics(` 声明"],
    )

    sample = _replace_once(
        GREEN_MODELS,
        "    func exportDiagnostics() async throws(AppFailure) -> DiagnosticsExportResult\n",
        "    func exportReport() async throws(AppFailure) -> DiagnosticsExportResult\n",
    )
    _red_in_green(
        failures, "R4ModelsMissingDecl", MODELS_FILE, sample,
        [f"{MODELS_FILE}:1: [G29]"],
        expect_count=1, must_contain=["缺 `func exportDiagnostics(` 声明"],
    )

    sample = _replace_once(
        GREEN_EXPORTER,
        "    public func exportDiagnostics() async throws(AppFailure) -> DiagnosticsExportResult {\n",
        "    public func exportEverything() async throws(AppFailure) -> DiagnosticsExportResult {\n",
    )
    _red_in_green(
        failures, "R4ExporterMissingDecl", EXPORTER_FILE, sample,
        [f"{EXPORTER_FILE}:1: [G29]"],
        expect_count=1, must_contain=["缺 `func exportDiagnostics(` 声明"],
    )

    sample = GREEN_ABOUT_SCREEN.rstrip() + (
        "\n\nextension AboutScreen {\n"
        "    static let g29OldID = \"settings.exportFavorites\"\n"
        "}\n"
    )
    _red_in_green(
        failures, "R4OldIdentifierOutside", ABOUT_SCREEN_FILE, sample,
        [_at(ABOUT_SCREEN_FILE, sample, "static let g29OldID = \"settings.exportFavorites\"")],
        expect_count=1, must_contain=["只许在 `SettingsSectionStorage.swift`"],
    )

    sample = _replace_once(GREEN_SETTINGS_STORAGE, "\"settings.exportFavorites\"", "\"settings.exportFav\"")
    _red_in_green(
        failures, "R4StorageMissingOldFavoritesID", SETTINGS_STORAGE_FILE, sample,
        [f"{SETTINGS_STORAGE_FILE}:1: [G29]"],
        expect_count=1, must_contain=["缺 `settings.exportFavorites`"],
    )

    sample = _replace_once(GREEN_SETTINGS_STORAGE, "\"settings.exportNote\"", "\"settings.exportHint\"")
    _red_in_green(
        failures, "R4StorageMissingOldNoteID", SETTINGS_STORAGE_FILE, sample,
        [f"{SETTINGS_STORAGE_FILE}:1: [G29]"],
        expect_count=1, must_contain=["缺 `settings.exportNote`"],
    )

    sample = GREEN_EXPORTER.rstrip() + (
        "\n\nprivate enum G29FavProbe {\n"
        "    static let bad = FavoritesExporter.self\n"
        "}\n"
    )
    _red_in_green(
        failures, "R4ExporterReferencesFavoritesExporter", EXPORTER_FILE, sample,
        [_at(EXPORTER_FILE, sample, "static let bad = FavoritesExporter.self")],
        expect_count=1, must_contain=["不得引用 `FavoritesExporter`"],
    )

    sample = GREEN_EXPORTER.rstrip() + (
        "\n\nprivate func g29FavPath() -> URL {\n"
        "    MigrationPaths.newFile(for: .favorites)\n"
        "}\n"
    )
    _red_in_green(
        failures, "R4ExporterReadsFavoritesFile", EXPORTER_FILE, sample,
        [_at(EXPORTER_FILE, sample, "MigrationPaths.newFile(for: .favorites)")],
        expect_count=1, must_contain=["不得 `MigrationPaths.newFile(for: .favorites)`"],
    )

    sample = GREEN_EXPORTER.rstrip() + "\n\nprivate let g29FavPrefix = \"favorites-\"\n"
    _red_in_green(
        failures, "R4ExporterFavoritesPrefix", EXPORTER_FILE, sample,
        [_at(EXPORTER_FILE, sample, "private let g29FavPrefix = \"favorites-\"")],
        expect_count=1, must_contain=["收藏导出前缀"],
    )

    sample = GREEN_EXPORTER.rstrip() + "\n\nprivate let g29DataPath = \"Data/Favorites.json\"\n"
    _red_in_green(
        failures, "R4ExporterDataPath", EXPORTER_FILE, sample,
        [_at(EXPORTER_FILE, sample, "private let g29DataPath = \"Data/Favorites.json\"")],
        expect_count=1, must_contain=["`Data/` 写入路径"],
    )

    sample = GREEN_ABOUT_COPY.rstrip() + "\n\npublic extension AboutCopy {\n    static let g29Bad = \"导出诊断备份\"\n}\n"
    _red_in_green(
        failures, "R4MisleadingBackupCopyAboutCopy", ABOUT_COPY_FILE, sample,
        [_at(ABOUT_COPY_FILE, sample, "static let g29Bad = \"导出诊断备份\"")],
        expect_count=1, must_contain=["含「诊断备份」", "导出诊断不是备份"],
    )

    copy_app = """import Foundation

enum ProbeCopy {
    static let s = "诊断备份"
}
"""
    _red_in_green(
        failures, "R4MisleadingBackupCopyApp", "ios-v3/App/ProbeCopy.swift", copy_app,
        [_at("ios-v3/App/ProbeCopy.swift", copy_app, "static let s = \"诊断备份\"")],
        expect_count=1, must_contain=["含「诊断备份」", "导出诊断不是备份"],
    )

    # ================= 逃逸：无效形态仍红 =================
    sample = GREEN_BUILDER.rstrip() + "\n\nprivate let g29Bare = Date() // gate-g29-ok\n"
    _red_in_green(
        failures, "EscapeBareMarker", BUILDER_FILE, sample,
        [_at(BUILDER_FILE, sample, "private let g29Bare = Date() // gate-g29-ok")],
        expect_count=1, must_contain=["Date()"],
    )

    sample = GREEN_BUILDER.rstrip() + (
        "\n\n// gate-g29-ok 验收探针，M8 收口删除\n"
        "private let g29Prev = Date()\n"
    )
    _red_in_green(
        failures, "EscapePrevLine", BUILDER_FILE, sample,
        [_at(BUILDER_FILE, sample, "private let g29Prev = Date()")],
        expect_count=1, must_contain=["Date()"],
    )

    sample = GREEN_BUILDER.rstrip() + (
        "\n\nprivate let g29Block = Date() /* gate-g29-ok 验收探针，M8 收口删除 */\n"
    )
    _red_in_green(
        failures, "EscapeBlockComment", BUILDER_FILE, sample,
        [_at(BUILDER_FILE, sample, "private let g29Block = Date()")],
        expect_count=1, must_contain=["Date()"],
    )

    sample = GREEN_BUILDER.rstrip() + (
        "\n\nprivate let g29Str = Date(); let g29Note = \"// gate-g29-ok 验收探针，M8 收口删除\"\n"
    )
    _red_in_green(
        failures, "EscapeInsideString", BUILDER_FILE, sample,
        [_at(BUILDER_FILE, sample, "private let g29Str = Date()")],
        expect_count=1, must_contain=["Date()"],
    )

    sample = GREEN_BUILDER.rstrip() + (
        "\n\nprivate let g29OtherGate = Date() // gate-g28-ok 验收探针，M8 收口删除\n"
    )
    _red_in_green(
        failures, "EscapeOtherGateMarker", BUILDER_FILE, sample,
        [_at(BUILDER_FILE, sample, "private let g29OtherGate = Date()")],
        expect_count=1, must_contain=["Date()"],
    )

    sample = GREEN_BUILDER.rstrip() + (
        "\n\nprivate let g29EscA = 5_000_000 // gate-g29-ok 验收探针，M8 收口删除\n"
        "private let g29EscB = 5_000_000\n"
    )
    _red_in_green(
        failures, "EscapeOnlySameLine", BUILDER_FILE, sample,
        [_at(BUILDER_FILE, sample, "private let g29EscB = 5_000_000")],
        expect_count=1, must_contain=["不得写死 `5_000_000`"],
    )

    # ================= 绿样本：同行逃逸（带理由） =================
    for name, rel, extra in (
        ("EscapeOkR2BuilderDate", BUILDER_FILE,
         "\n\nprivate let g29DateEsc = Date() // gate-g29-ok 验收探针，M8 收口删除\n"),
        ("EscapeOkR3Exporter5M", EXPORTER_FILE,
         "\n\nprivate let g29CapEsc = 5_000_000 // gate-g29-ok 验收探针，M8 收口删除\n"),
        ("EscapeOkR4ExporterFavoritesPrefix", EXPORTER_FILE,
         "\n\nprivate let g29FavEsc = \"favorites-\" // gate-g29-ok 验收探针，M8 收口删除\n"),
        ("EscapeOkR4AboutIdentifier", SETTINGS_MODEL_FILE,
         "\n\nextension SettingsModel {\n    static let g29EscID = \"about.exportDiagnostics\" // gate-g29-ok 验收探针，M8 收口删除\n}\n"),
    ):
        files = _green_files()
        files[rel] = files[rel].rstrip() + extra
        _check_green_tree(failures, name, files)

    # ================= 绿样本：合规写法不误伤 =================
    _check_green_tree(failures, "GreenFullContractTree", _green_files())

    # 另一组合法用途词 / 短理由（只展示）不算缺用途词。
    alt_pd = _replace_once(
        GREEN_PLAYBACK_DIAG,
        "// diagnostics-read-ok 播放诊断页只展示，不进任何业务分支",
        "// diagnostics-read-ok 只展示",
    )
    alt_exp = _replace_once(
        GREEN_EXPORTER,
        "// diagnostics-read-ok 导出诊断只写入文件，不进任何业务分支",
        "// diagnostics-read-ok 导出诊断只写入文件，不参与任何业务判断",
    )
    files = _green_files()
    files[PLAYBACK_DIAG_FILE] = alt_pd
    files[EXPORTER_FILE] = alt_exp
    _check_green_tree(failures, "GreenAltMarkerUsageWords", files)

    # 「导出诊断不是备份」/「不做备份同步」不误伤（只禁连续词「诊断备份」/「备份诊断」）。
    sample = _replace_once(
        GREEN_ABOUT_COPY,
        "    public static let diagnosticsHint =",
        "    public static let notBackup = \"导出诊断文件不是备份，只用于排查。\"\n"
        "    public static let diagnosticsHint =",
    )
    files = _green_files()
    files[ABOUT_COPY_FILE] = sample
    _check_green_tree(failures, "GreenNotBackupCopy", files)

    out_scope = {
        "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/DiagnosticsExportBuilder.swift":
            "import Foundation\n\nenum TestOnlyBuilder {\n    static let cap = 5_000_000\n    static let now = Date()\n    static let d = Date()\n}\n",
        "ios-v3/UITests/ProbeSettingsTests.swift": GREEN_UITESTS,
    }
    _green_plus(failures, "GreenOutOfScopeUITestsTests", out_scope)

    # ================= 锚点缺失：逐个红在期望路径第 1 行 =================
    for rel in (
        MODELS_FILE, BUILDER_FILE, EXPORTER_FILE, EXPORT_POLICIES_FILE,
        PLAYBACK_DIAG_FILE, ABOUT_SCREEN_FILE, SETTINGS_MODEL_FILE, SETTINGS_STORAGE_FILE,
    ):
        files = _green_files()
        del files[rel]
        _check_red_tree(
            failures, f"AnchorMissing:{rel.rsplit('/', 1)[-1]}", files,
            [f"{rel}:1: [G29]"], expect_count=1,
            must_contain=["G29 R"],
        )

    # ================= 环境：空仓绿 / 根不存在 exit 2 / 有 ios-v3 无锚点不静默绿 =================
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        code, out = _run(root)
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

    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "ios-v3/README.md", "# 有 ios-v3 但没有导出诊断契约文件\n")
        code, out = _run(root)
        if code != 1:
            failures.append(f"有 ios-v3 但缺锚点应 exit 1：exit={code}\n{out[:600]}")
        elif out.count(": [G29]") != 8:
            failures.append(f"有 ios-v3 但缺锚点应报 8 条（8 个锚点）：实际 {out.count(': [G29]')}\n{out[:600]}")
        for needle in (f"{MODELS_FILE}:1: [G29]", f"{BUILDER_FILE}:1: [G29]",
                       f"{EXPORTER_FILE}:1: [G29]", f"{EXPORT_POLICIES_FILE}:1: [G29]"):
            if needle not in out:
                failures.append(f"有 ios-v3 但缺锚点输出缺 {needle}\n{out[:600]}")

    if failures:
        print("❌ G29 的考试没过：")
        for failure in failures:
            print("   · " + failure.splitlines()[0])
            for line in failure.splitlines()[1:]:
                print("     " + line)
        return 1

    print(f"✅ G29 考试全过（{STATS['red']} 组红样本 + {STATS['green']} 组绿样本 + 环境断言；"
          "R1 诊断读只点；R2 builder 纯；R3 上限/目录/前缀单一源；R4 入口/旧按钮/不混收藏/不冒充备份；"
          "逃逸：同行带理由绿、裸标记/上一行/块注释/字符串/其它闸/仅放行同一行/R1 不吃 escape/配置类仍红；"
          "缺锚点/有 ios-v3 无锚点/空仓/根不存在 按口径红/红/绿/exit 2）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
