#!/usr/bin/env python3
"""G20 的考试：导入第二源必须红；合法实现 / 只读展示 / 端口注入必须绿。

红样本（逐条对应闸的四条规则）：
  ① JZFeatures / JZDomain / App 里的第二份列表路径字面量（`Data/LocalLibrary.json` /
     `Data/Imports.json` / `Data/LocalTracks.json`，以及不带 `Data/` 前缀的
     `LocalMusic.json`）；JZFeatures 里 `@State` 自持 `[DownloadItem]` /
     `[ImportedRecordDraft]`、非 `private(set)` 的 `var …: [ImportedRecord]`；
  ② JZFeatures 现场造 `ImportEngine(...)` / `LocalLibrary(...)`、自己
     `FileManager.default.copyItem(...)`；JZDomain 里出现
     `UIDocumentPickerViewController`；
  ③ JZFeatures 直接调 `.rewrite(...)`、构造 `TagFieldSet(...)`；JZDomain/Download 里
     对 `TagWritingPort` 的实现、`TagContainerEditor` 的声明、Features 里遮蔽
     `TagWritingPort` 协议；
  ④ JZDomain/LocalLibrary 里的 `titleSimilarity` / `titleLevenshtein` / `nameDistance(` /
     字段 `.contains(` 判同一首。
绿样本：
  ① JZDomain/LocalLibrary 的导入实现（只调端口、`Set.contains` 正常包含）；
  ② JZPlatform 的 `TagWritingPort` 实现、`UIDocumentPickerViewController`、平台自己
     `copyItem`（实现处放行）；
  ③ JZFeatures 注入 `any LocalLibraryServing` + `.fileImporter`、只读
     `LocalFileFacts` / `AlignmentReport`、`private(set)` 与计算属性/只读 `let` 投影；
  ④ LocalLibrary 里复用 `IdentityEngine` 的去重；同一行 `IdentityEngine` 的放行；
  注释 / 块注释里的同样文本；Tests 目录；同行逃逸；空仓库 / 没有 ios-v3 / 根不存在。

用法：python tools/gates/g20_import_second_source_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g20_import_second_source.py")

FEATURES = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures"
SOURCES = "ios-v3/Packages/JZCoreKit/Sources"
LOCAL_LIBRARY = f"{SOURCES}/JZDomain/LocalLibrary"
DOMAIN_DOWNLOAD = f"{SOURCES}/JZDomain/Download"
PLATFORM = "ios-v3/Packages/JZMusicAdapters/Sources/JZPlatform"
APP = "ios-v3/App"
TESTS = "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests"

# ---------------------------------------------------------------------------
# 红样本
# ---------------------------------------------------------------------------

RED_LIST_PATH_FEATURES = """import Foundation

enum ImportedListPaths {
    static let sidecar = "Data/LocalLibrary.json"
}
"""

RED_LIST_PATH_DOMAIN = """import Foundation

public enum LocalIndexPaths {
    public static let cache = "Data/Imports.json"
}
"""

RED_LIST_PATH_APP = """import Foundation

enum AppLocalPaths {
    static let list = "Data/LocalTracks.json"
}
"""

RED_LIST_PATH_RELATIVE = """import Foundation

enum ImportSheetPaths {
    static let list = "LocalMusic.json"
}
"""

RED_STATE_TRACK_ARRAY = """import SwiftUI
import JZDomain

struct ImportSheet: View {
    @State private var rows: [DownloadItem] = []
    var body: some View { Text("x") }
}
"""

RED_STATE_IMPORTED_DRAFT = """import SwiftUI
import JZDomain

struct ImportSheet: View {
    @State private var drafts = [ImportedRecordDraft]()
    var body: some View { Text("x") }
}
"""

RED_STORED_VAR_IMPORTED = """import Foundation
import JZDomain

struct WritebackRows {
    var records: [ImportedRecord] = []
}
"""

RED_IMPORT_ENGINE = """import Foundation
import JZDomain

@MainActor
final class ImportSheetModel {
    private let engine = ImportEngine(writer: writer, source: source)
}
"""

RED_LOCAL_LIBRARY_CTOR = """import Foundation
import JZDomain

@MainActor
final class ImportSheetModel {
    private let library = LocalLibrary(records: records)
}
"""

RED_COPY_ITEM = """import Foundation

struct ImportFileCopier {
    func copy(from url: URL, to target: URL) throws {
        try FileManager.default.copyItem(at: url, to: target)
    }
}
"""

RED_PICKER_OUTSIDE_PLATFORM = """import UIKit

enum PickerFactory {
    static func make() -> UIViewController {
        UIDocumentPickerViewController(forOpeningContentTypes: [.audio])
    }
}
"""

RED_REWRITE_IN_FEATURES = """import Foundation
import JZDomain

@MainActor
final class WritebackSheetModel {
    func save() {
        editor.rewrite(pending)
    }
}
"""

RED_TAGFIELDSET_IN_FEATURES = """import Foundation
import JZDomain

struct MetadataEditorDraft {
    func fields() -> TagFieldSet {
        TagFieldSet(title: "x", artist: "y", album: "z", container: .mp3)
    }
}
"""

RED_TAGWRITINGPORT_OUTSIDE = """import Foundation
import JZDomain

struct LegacyTagWriter: TagWritingPort {
    func write(_ fields: TagFieldSet, toPath path: String) async -> WritebackOutcome {
        .failed(.unknown)
    }
}
"""

RED_TAGWRITINGPORT_SHADOW = """import Foundation
import JZDomain

protocol TagWritingPort {
    func write(_ fields: TagFieldSet, toPath path: String) async -> WritebackOutcome
}
"""

RED_TAGCONTAINEREDITOR_OUTSIDE = """import Foundation

enum TagContainerEditor {
    static func rewrite(_ action: Action) {}
}
"""

RED_SIMILARITY = """import Foundation

public struct LocalDedupe {
    public func score(_ a: LocalFileFacts, _ b: LocalFileFacts) -> Double {
        titleSimilarity(a.title ?? "", b.title ?? "")
    }
}
"""

RED_LEVENSHTEIN = """import Foundation

func titleLevenshtein(_ a: String, _ b: String) -> Int {
    0
}
"""

RED_DISTANCE = """import Foundation

func nameDistance(_ a: String, _ b: String) -> Int {
    0
}
"""

RED_CONTAINS_FIELD = """import Foundation
import JZDomain

public func looksSame(_ lhs: DisplayedTrack, _ rhs: DisplayedTrack) -> Bool {
    lhs.title.contains(rhs.title) && lhs.artist.contains(rhs.artist)
}
"""

RED_ESCAPE_PREV_LINE = """import Foundation

struct ImportPaths {
    // gate-g20-ok 写在上一行不算逃逸
    let list = "Data/LocalLibrary.json"
}
"""

RED_ESCAPE_PREV_LINE_REWRITE = """import Foundation
import JZDomain

@MainActor
final class WritebackSheetModel {
    // gate-g20-ok 写在上一行不算逃逸
    func save() {
        editor.rewrite(pending)
    }
}
"""

RED_ESCAPE_PREV_LINE_IDENTITY = """import Foundation

public func looksSame(_ lhs: LocalFileFacts, _ rhs: LocalFileFacts) -> Bool {
    // gate-g20-ok 写在上一行不算逃逸
    lhs.title.contains(rhs.title ?? "")
}
"""

# ---------------------------------------------------------------------------
# 绿样本
# ---------------------------------------------------------------------------

GREEN_LOCAL_LIBRARY_IMPL = """import Foundation
import JZCore
import JZDomain

/// 导入唯一实现（JZDomain/LocalLibrary）：只调端口，不自己拷文件、不碰视图。
public actor ImportEngine {
    private let source: any LocalImportSourceing
    private let records: any LocalRecordWriting

    public init(source: any LocalImportSourceing, records: any LocalRecordWriting) {
        self.source = source
        self.records = records
    }

    public func importFiles(_ urls: [URL]) async -> ImportReport {
        var report = ImportReport()
        for url in urls {
            let ok = LocalLibraryPolicies.Import.isSupported(fileName: url.lastPathComponent)
            _ = ok
        }
        return report
    }

    public func canWriteInPlace(_ container: AudioContainer) -> Bool {
        LocalLibraryPolicies.Writeback.inPlaceContainers.contains(container)
    }
}
"""

GREEN_PLATFORM_IMPL = """import Foundation
import UIKit
import JZCore
import JZDomain

/// 平台层：文件选择器、暂存拷贝与标签写入口（唯一实现处，规则 ②③ 放行）。
final class TagWriterLive: TagWritingPort {
    func write(_ fields: TagFieldSet, toPath path: String) async -> WritebackOutcome {
        .failed(.unknown)
    }

    func readBack(atPath path: String) async -> LocalFileFacts? {
        nil
    }
}

final class LocalImportSourceLive: NSObject, LocalImportSourceing {
    func appFolderAudioFiles() async -> [LocalImportCandidate] { [] }

    func stage(_ url: URL) async throws(AppFailure) -> StagedImport {
        let target = URL(fileURLWithPath: "Cache/ImportStaging")
            .appendingPathComponent(url.lastPathComponent)
        try? FileManager.default.copyItem(at: url, to: target)
        throw .unknown
    }

    func discardStaged(_ staged: StagedImport) async {}
    func clearStagingArea() async {}
}

final class PickerHost: NSObject, UIDocumentPickerDelegate {
    private let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.audio])
}
"""

GREEN_FEATURES_INJECTED = """import SwiftUI
import JZCore
import JZDomain

struct ImportSheet: View {
    private let library: any LocalLibraryServing
    @State private var isPicking = false
    @State private var picked: [LocalImportCandidate] = []

    var body: some View {
        Button("导入文件") { isPicking = true }
            .fileImporter(isPresented: $isPicking,
                          allowedContentTypes: [.audio],
                          allowsMultipleSelection: true) { result in
                guard case .success(let urls) = result else { return }
                Task { _ = await library.importFiles(urls) }
            }
    }
}
"""

GREEN_FEATURES_READ_FACTS = """import SwiftUI
import JZCore
import JZDomain

struct AlignmentList: View {
    let report: AlignmentReport
    let facts: LocalFileFacts
    private let library: any LocalLibraryServing

    var body: some View {
        VStack {
            Text(facts.title ?? "未写歌名")
            ForEach(report.rows) { row in
                Text(row.state.displayName)
            }
            if report.hasDifference {
                Button("以文件为准") {
                    Task { _ = await library.adoptFileTruth(for: report.trackID) }
                }
            }
        }
    }
}
"""

GREEN_FEATURES_MODEL_PROJECTION = """import SwiftUI
import Observation
import JZCore
import JZDomain

public struct DownloadListSection: Identifiable, Equatable {
    public let group: String
    public let items: [DownloadItem]
    public var id: String { group }
}

@MainActor
@Observable
public final class DownloadModel {
    public private(set) var items: [DownloadItem] = []
    private let service: any DownloadServing

    public init(service: any DownloadServing) {
        self.service = service
    }

    public var visibleItems: [DownloadItem] {
        items
    }
}
"""

GREEN_DOMAIN_DEDUPE_IDENTITY = """import Foundation
import JZCore
import JZDomain

/// 去重复用 IdentityEngine（规则 ④ 的放行口径）：普通集合包含不是第二套判定。
public struct LocalDedupe {
    public func importedIDs(of drafts: [ImportedRecordDraft],
                            in records: [DownloadItem]) -> [DownloadID] {
        let known = Set(records.map(\\.id))
        let trackIDs = Set(drafts.map(\\.track.id))
        let fileNames = Set(drafts.map(\\.fileName))
        return drafts.compactMap { draft in
            let verdict = IdentityEngine.verdict(lhs: draft.track, rhs: draft.track)
            _ = verdict
            if trackIDs.contains(draft.track.id) { return nil }
            if fileNames.contains(draft.fileName) { return nil }
            return known.contains(draft.track.id) ? nil : nil
        }
    }
}
"""

GREEN_IDENTITY_SAME_LINE_ESCAPE = """import Foundation
import JZCore

public func sameSongFallback(_ lhs: LocalFileFacts, _ rhs: LocalFileFacts) -> Bool {
    let accepts = titleSimilarity(lhs.title ?? "", rhs.title ?? "") > 0.9 && IdentityEngine.verdict(lhs: lhs, rhs: rhs) == .same
    return accepts
}
"""

GREEN_DOMAIN_WRITEBACK = """import Foundation
import JZCore
import JZDomain

/// 写回纯逻辑（JZDomain/LocalLibrary）：TagFieldSet 组装与 TagContainerEditor 实现都在域内。
public enum TagWriteback {
    public static func fields(title: String, artist: String, album: String,
                              container: AudioContainer) -> TagFieldSet {
        TagFieldSet(title: title, artist: artist, album: album, container: container)
    }

    public static func apply(_ fields: TagFieldSet, toPath path: String) async -> WritebackOutcome {
        await TagContainerEditor.rewrite(fields, toPath: path)
    }
}

enum TagContainerEditor {
    static func rewrite(_ fields: TagFieldSet, toPath path: String) async -> WritebackOutcome {
        .failed(.unknown)
    }
}
"""

GREEN_APP_COMPOSITION_ROOT = """import Foundation
import JZDomain

@MainActor
final class AppContainer {
    private let importEngine: ImportEngine?
    private let library: LocalLibraryService?

    init(source: any LocalImportSourceing, records: any LocalRecordWriting) {
        importEngine = ImportEngine(source: source, records: records)
        library = LocalLibraryService(engine: importEngine)
    }
}
"""

GREEN_COMMENTS = """import Foundation

// 视图不许写：let path = "Data/LocalLibrary.json"、ImportEngine(...)、TagFieldSet(...)。
// 也不许 editor.rewrite(...)、UIDocumentPickerViewController、title.contains(...)。
/*
  @State private var rows: [DownloadItem] = [] 出现在块注释里不算。
  let engine = ImportEngine(source: source) / FileManager.default.copyItem(...)
*/
struct ImportSheetDocs {
    let title = "导入"
}
"""

GREEN_TESTS = """import Foundation
import JZDomain

final class ImportEngineTests {
    let path = "Data/LocalLibrary.json"
    let engine = ImportEngine(source: source, records: records)
    let fields = TagFieldSet(title: "x", artist: "y", album: "z", container: .mp3)
    let similarity = 0
}
"""

GREEN_ESCAPE_SAME_LINE = """import SwiftUI
import JZDomain

struct ImportSheet: View {
    @State private var rows: [DownloadItem] = [] // gate-g20-ok 迁移期只读快照，S3 收口前删除
    var body: some View { Text("x") }
}
"""

GREEN_ESCAPE_SAME_LINE_LITERAL = """import Foundation

enum ImportSheetPaths {
    static let legacy = "Data/LocalLibrary.json" // gate-g20-ok 迁移期只读旧路径，收口后删除
}
"""

GREEN_CONTAINS_ON_COLLECTION = """import Foundation

public struct AlignmentReport: Equatable, Sendable {
    public let rows: [AlignmentRow]
    public let facts: LocalFileFacts

    public var hasDifference: Bool {
        rows.contains { $0.state != .equal }
    }

    public var missingTitle: [MetadataField] {
        facts.missingFields.contains(.title) ? [.title] : []
    }

    public var mismatched: [MetadataField] {
        rows.filter { $0.state == .different || $0.state == .missing }.map(\\.field)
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


def main() -> int:
    _force_utf8()
    failures: list[str] = []

    # ① 列表第二源：第二份列表路径字面量 + Features 自持列表集合
    _check_red(failures, "SecondListPathInFeatures", f"{FEATURES}/Imports/ImportedListPaths.swift",
               RED_LIST_PATH_FEATURES, "LocalLibrary.json")
    _check_red(failures, "SecondListPathInDomain", f"{LOCAL_LIBRARY}/LocalIndex.swift",
               RED_LIST_PATH_DOMAIN, "Imports.json")
    _check_red(failures, "SecondListPathInApp", f"{APP}/AppLocalPaths.swift",
               RED_LIST_PATH_APP, "LocalTracks.json")
    _check_red(failures, "SecondListPathWithoutDataPrefix",
               f"{FEATURES}/Imports/ImportSheetPaths.swift",
               RED_LIST_PATH_RELATIVE, "LocalMusic.json")
    _check_red(failures, "StateHeldDownloadItem", f"{FEATURES}/Imports/ImportSheet.swift",
               RED_STATE_TRACK_ARRAY, "自持本地列表集合")
    _check_red(failures, "StateHeldImportedDraft", f"{FEATURES}/Imports/ImportSheet.swift",
               RED_STATE_IMPORTED_DRAFT, "自持本地列表集合")
    _check_red(failures, "StoredVarImportedRecord", f"{FEATURES}/Imports/WritebackSheet.swift",
               RED_STORED_VAR_IMPORTED, "自存本地列表集合")

    # ② 导入第二套：Features 造引擎/实现/拷文件；选择器只许 JZPlatform
    _check_red(failures, "ImportEngineInFeatures", f"{FEATURES}/Imports/ImportSheetModel.swift",
               RED_IMPORT_ENGINE, "ImportEngine")
    _check_red(failures, "LocalLibraryCtorInFeatures",
               f"{FEATURES}/Imports/ImportSheetModel.swift",
               RED_LOCAL_LIBRARY_CTOR, "LocalLibrary")
    _check_red(failures, "CopyItemInFeatures", f"{FEATURES}/Imports/ImportFileCopier.swift",
               RED_COPY_ITEM, "copyItem")
    _check_red(failures, "PickerOutsidePlatform", f"{LOCAL_LIBRARY}/PickerFactory.swift",
               RED_PICKER_OUTSIDE_PLATFORM, "UIDocumentPickerViewController")

    # ③ 写回入口唯一：Features 直接 rewrite/拼 TagFieldSet；实现处之外声明
    _check_red(failures, "RewriteInFeatures", f"{FEATURES}/Imports/WritebackSheet.swift",
               RED_REWRITE_IN_FEATURES, ".rewrite")
    _check_red(failures, "TagFieldSetInFeatures", f"{FEATURES}/Imports/MetadataEditorScreen.swift",
               RED_TAGFIELDSET_IN_FEATURES, "TagFieldSet")
    _check_red(failures, "TagWritingPortOutsideAllowed", f"{DOMAIN_DOWNLOAD}/LegacyTagWriter.swift",
               RED_TAGWRITINGPORT_OUTSIDE, "TagWritingPort")
    _check_red(failures, "TagWritingPortShadowInFeatures",
               f"{FEATURES}/Imports/TagWriterProtocol.swift",
               RED_TAGWRITINGPORT_SHADOW, "TagWritingPort")
    _check_red(failures, "TagContainerEditorOutsideAllowed",
               f"{DOMAIN_DOWNLOAD}/TagEditor.swift",
               RED_TAGCONTAINEREDITOR_OUTSIDE, "TagContainerEditor")

    # ④ 同一首第二套判定（只限 LocalLibrary 目录）
    _check_red(failures, "SimilarityInLocalLibrary", f"{LOCAL_LIBRARY}/LocalDedupe.swift",
               RED_SIMILARITY, "titleSimilarity")
    _check_red(failures, "LevenshteinInLocalLibrary", f"{LOCAL_LIBRARY}/LocalDedupe.swift",
               RED_LEVENSHTEIN, "titleLevenshtein")
    _check_red(failures, "DistanceInLocalLibrary", f"{LOCAL_LIBRARY}/LocalDedupe.swift",
               RED_DISTANCE, "nameDistance")
    _check_red(failures, "FieldContainsInLocalLibrary", f"{LOCAL_LIBRARY}/LocalDedupe.swift",
               RED_CONTAINS_FIELD, "title.contains(")

    # 逃逸：上一行不算（三条规则各验一条）
    _check_red(failures, "EscapeOnPreviousLine", f"{FEATURES}/Imports/ImportPaths.swift",
               RED_ESCAPE_PREV_LINE, ":5: [G20]")
    _check_red(failures, "EscapeOnPreviousLineRewrite",
               f"{FEATURES}/Imports/WritebackSheet.swift",
               RED_ESCAPE_PREV_LINE_REWRITE, ":8: [G20]")
    _check_red(failures, "EscapeOnPreviousLineIdentity",
               f"{LOCAL_LIBRARY}/LocalDedupe.swift",
               RED_ESCAPE_PREV_LINE_IDENTITY, ":5: [G20]")

    # 绿样本
    _check_green(failures, "LocalLibraryImportImplementation",
                 f"{LOCAL_LIBRARY}/ImportEngine.swift", GREEN_LOCAL_LIBRARY_IMPL)
    _check_green(failures, "PlatformImplementationAllowed",
                 f"{PLATFORM}/TagWriterLive.swift", GREEN_PLATFORM_IMPL)
    _check_green(failures, "FeaturesInjectedServing", f"{FEATURES}/Imports/ImportSheet.swift",
                 GREEN_FEATURES_INJECTED)
    _check_green(failures, "FeaturesReadsFactsAndReport",
                 f"{FEATURES}/Imports/AlignmentList.swift", GREEN_FEATURES_READ_FACTS)
    _check_green(failures, "FeaturesPrivateSetAndComputedProjection",
                 f"{FEATURES}/Download/DownloadModel.swift", GREEN_FEATURES_MODEL_PROJECTION)
    _check_green(failures, "LocalDedupeReusesIdentityEngine",
                 f"{LOCAL_LIBRARY}/LocalDedupe.swift", GREEN_DOMAIN_DEDUPE_IDENTITY)
    _check_green(failures, "DomainWritebackAssemblyAllowed",
                 f"{LOCAL_LIBRARY}/TagWriteback.swift", GREEN_DOMAIN_WRITEBACK)
    _check_green(failures, "AppCompositionRootConstructsImplementation",
                 f"{APP}/AppContainer.swift", GREEN_APP_COMPOSITION_ROOT)
    _check_green(failures, "IdentityEngineSameLineEscape",
                 f"{LOCAL_LIBRARY}/LocalDedupe.swift", GREEN_IDENTITY_SAME_LINE_ESCAPE)
    _check_green(failures, "CommentsIgnored", f"{FEATURES}/Imports/ImportSheet.swift",
                 GREEN_COMMENTS)
    _check_green(failures, "TestsIgnored", f"{TESTS}/ImportEngineTests.swift", GREEN_TESTS)
    _check_green(failures, "EscapeOnSameLine", f"{FEATURES}/Imports/ImportSheet.swift",
                 GREEN_ESCAPE_SAME_LINE)
    _check_green(failures, "EscapeOnSameLineLiteral",
                 f"{FEATURES}/Imports/ImportSheetPaths.swift", GREEN_ESCAPE_SAME_LINE_LITERAL)
    _check_green(failures, "CollectionContainsNotIdentity",
                 f"{LOCAL_LIBRARY}/LocalLibraryModels.swift", GREEN_CONTAINS_ON_COLLECTION)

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
        print("❌ G20 的考试没过：")
        for failure in failures:
            print("   · " + failure.splitlines()[0])
            for line in failure.splitlines()[1:]:
                print("     " + line)
        return 1

    print("✅ G20 考试全过（第二份列表路径字面量 / Features 自持 [DownloadItem]·"
          "[ImportedRecord…] / Features 造 ImportEngine·LocalLibrary·copyItem / 选择器出 "
          "JZPlatform / Features 调 .rewrite·构造 TagFieldSet / TagWritingPort 实现与"
          "TagContainerEditor 出允许目录 / LocalLibrary 自造相似度·距离·字段包含 红；"
          "LocalLibrary 导入实现·JZPlatform 实现·注入 LocalLibraryServing·只读 facts/report·"
          "private(set)+计算属性投影·IdentityEngine 去重·注释·Tests·同行逃逸·"
          "集合 contains 绿；上一行逃逸仍红；空仓库/缺目录/根不存在与既有闸一致）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
