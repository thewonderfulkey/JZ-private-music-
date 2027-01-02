#!/usr/bin/env python3
"""G18 下载第二源（FR-DL-001 / FR-DL-008；v3-M5 S2；架构 §5.10 / §11.4）。

抓什么：下载出现第二份可写状态源或旁路 —— 旧版「下载页和播放页各算各的 / 记录格式两套 /
视图自己造引擎」的病根。
为什么编译器管不了：`DownloadEngine(...)`、`"Data/Downloads.json"`、`status: "completed"`、
`item.progress = ...` 全是合法 Swift，编译结果和正确写法一模一样；编译器不问
「下载记录到底有几个真值源、进度是谁算的」。

可执行口径（去注释后的代码；字符串字面量单独处理）：
  ① 记录路径只有一个来源：字符串字面量 `Data/Downloads.json` 与代码里的
     `DownloadPolicies.recordsPath` 只许出现在 `Sources/JZDomain/Download/`
     （下载记录唯一实现处）。允许两个唯一定义处：`Sources/JZCore/` 里声明
     `DownloadPolicies` 的文件（记录路径常量的定义处）与 `Sources/JZDomain/` 里声明
     `MigrationPaths` 的文件（迁移类别 → 历史路径的定义处，与 G17 同口径）。
     同名类型在别处声明（遮蔽）不算定义处，仍红。
  ② `JZFeatures/**` 不许现场造引擎或记录存储：出现 `DownloadEngine(` /
     `DownloadRecordStore(` → 红；视图只许拿 `DownloadServing` / `DownloadModel`。
  ③ `JZFeatures/**` 不许自造或手改进度：`DownloadProgress(` 构造、`.progress =` 赋值、
     对 `receivedBytes` / `expectedBytes` 做除法 → 红。进度只读
     `item.progress.fraction`，体积文案只调 `ByteText`。
  ④ 持久化只许经 `DownloadRecordCodec`：`Sources` / `App` 里字符串字面量恰为
     `completed` / `downloading`，且同一行出现写盘/映射入口 `status:` / `persisted:` → 红；
     `Sources/JZDomain/**` 是唯一允许处（状态编解码与迁移都在 Domain 内）。
     旧版记录的 `pending` 不在本闸关键词里：它由 `DownloadStatus(persisted:)` 统一映射。
     只读比较（`record.status == "completed"`）不算持久化入口，不抓（见 README 已知限制）。
  ⑤ T130 重复下载确认（只扫 `JZFeatures/**`）：视图/模型不得自己判「同一录音」或按歌名/歌手
     比较（`IdentityEngine.*`、`sameRecording*`、`identityKey(`、`titleSimilarity(`、
     `singerMatches(`、`.title == / != / .contains(`、`.artists == / != / .contains(`、
     `.artistLine == / != / .contains(`）→ 红；重复确认只走 `DownloadDuplicateRules`（唯一
     IdentityEngine 口径；旧版约定不得在 View 另写一套，也不得硬编码歌名）。
  ⑥ T130 重复下载确认锚点（真实仓库：`DownloadEngine.swift` 与 `DownloadModel.swift` 都存在时）：
     `DownloadDuplicate.swift` 必须存在且有 `enum DownloadDuplicateRules` / `IdentityEngine.sameRecordingExactTitle(` /
     `func prompt(` / `func plan(for choice:`，且不得出现 `titleSimilarity(` 或 `.contains(`（不得另写
     相似度/包含）；`DownloadEngine` 必须有查重/并存/覆盖入口（`DownloadEngine+Duplicate.swift` 的
     duplicateEntries / enqueueKeepingBoth / enqueueReplacingDuplicates + `DownloadDuplicateRules.matches(` +
     `FailureCopy.downloadDuplicateDeleteFailedCode` + `DownloadFileNaming.uniqueFileName(`；主文件走
     `enqueueNew(` 与 `uniqueTransferFileName(`）；`DownloadModel` 必须查重（`service.duplicateEntries(for:`）、
     用 `DownloadDuplicateRules.prompt(`、有 `case duplicate(DownloadDuplicatePrompt)` 与
     `resolveDuplicate(_ choice:)`，并路由到 `enqueueKeepingBoth` / `enqueueReplacingDuplicates`；
     `DownloadPanel` 必须有 `.duplicate(let prompt)` 分支并交给 `DownloadDuplicatePromptView(`；
     `DownloadDuplicateView.swift` 必须有 `TrackArtwork(`、词条各字段（title/artist/album/duration/quality/size）、
     三个 `resolveDuplicate(.keepBoth/.replace/.cancel)` 与 `sheet.download.duplicate.keepBoth/.replace/.cancel` 标识。

逃逸：违规同一行写 `// gate-g18-ok`（必须同一行；写上一行不算）。
用法：python tools/gates/g18_download_second_source.py --root <repo>
退出码 0 = 绿，1 = 红。
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

from gate_util import (
    ScanResult,
    Violation,
    iter_swift_files,
    line_of,
    main_gate,
    read_text,
    relative,
    strip_comments_and_strings,
)

GATE_ID = "G18"
TITLE = "下载第二源"
ESCAPE = re.compile(r"//\s*gate-g18-ok")

SCOPE_GLOBS = ("ios-v3/Packages/*/Sources", "ios-v3/App")

FEATURES_DIR_MARK = "/Sources/JZFeatures/"
DOWNLOAD_DIR_MARK = "/Sources/JZDomain/Download/"
JZDOMAIN_DIR_MARK = "/Sources/JZDomain/"
CORE_DIR_MARK = "/Sources/JZCore/"

# T130：重复下载确认锚点（真实仓库才强制；单文件考题不触发）。
DOWNLOAD_MODEL_REL = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadModel.swift"
DOWNLOAD_PANEL_REL = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadPanel.swift"
DOWNLOAD_ENGINE_REL = "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Download/DownloadEngine.swift"
DOWNLOAD_ENGINE_DUPLICATE_REL = ("ios-v3/Packages/JZCoreKit/Sources/JZDomain/Download/"
                                 "DownloadEngine+Duplicate.swift")
DOWNLOAD_DUPLICATE_REL = "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Download/DownloadDuplicate.swift"
DOWNLOAD_DUPLICATE_VIEW_REL = ("ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/"
                               "DownloadDuplicateView.swift")

# ① 记录路径：字面量 + DownloadPolicies.recordsPath 都只许 Download/ 里出现；
#    迁移类别目录（MigrationPaths 声明文件）可以写历史路径。
RECORD_PATH_LITERAL = "Data/Downloads.json"
_RECORD_PATH_REF = re.compile(r"\bDownloadPolicies\s*\.\s*recordsPath\b")
_DOWNLOAD_POLICIES_DECL = re.compile(r"\b(?:enum|struct|class)\s+DownloadPolicies\b")
_MIGRATION_PATHS_DECL = re.compile(r"\b(?:enum|struct|class)\s+MigrationPaths\b")

# ② 视图层旁路：现场造下载引擎 / 记录存储 = 第二套下载栈。
_SECOND_ENGINE = re.compile(r"\b(?:DownloadEngine|DownloadRecordStore)\s*\(")

# ③ 进度自算：构造/手改进度、拿原始字节自己做除法。
_PROGRESS_CONSTRUCTION = re.compile(r"\bDownloadProgress\s*\(")
_PROGRESS_ASSIGNMENT = re.compile(r"\.progress\s*=(?!=)")
_BYTE_DIVISION = re.compile(
    r"\b(?:receivedBytes|expectedBytes)\b[^/\n]*/|/[^/\n]*\b(?:receivedBytes|expectedBytes)\b")

# ④ 状态落盘：字面量恰为 completed / downloading，且同一行是写盘/映射入口
#    （`status:` / `persisted:`）；只读比较（`record.status == "completed"`）不抓。
STATUS_LITERALS = ("completed", "downloading")
_STATUS_CONTEXT = re.compile(r'(?i)\bstatus\b["\s]*:|\bpersisted\b["\s]*:')

# ⑤ T130：视图/模型自己判同一录音或按歌名/歌手比较（重复确认只走 DownloadDuplicateRules）。
_VIEW_IDENTITY = re.compile(
    r"\bIdentityEngine\s*\.|\b(?:sameRecordingExactTitle|sameRecording|identityKey|"
    r"titleSimilarity|singerMatches|verdict)\s*\(")
_VIEW_TITLE_HEURISTIC = re.compile(
    r"\.title\s*(?:==|!=|\.contains\s*\(|\.hasPrefix\s*\(|\.hasSuffix\s*\(|"
    r"\.localizedCaseInsensitiveContains\s*\()"
    r"|\.artists\s*(?:==|!=|\.contains\s*\()"
    r"|\.artistLine\s*(?:==|!=|\.contains\s*\()")

_T130_DUPLICATE_MESSAGE = (
    "JZFeatures 不得自己判同一录音或按歌名/歌手比较 —— 下载重复确认只走 "
    "DownloadDuplicateRules（唯一 IdentityEngine 口径；T130）")


def _report(violations: list[Violation], raw_lines: list[str], rel: str, code: str,
            index: int, message: str) -> None:
    line = line_of(code, index)
    raw_line = raw_lines[line - 1] if 0 <= line - 1 < len(raw_lines) else ""
    if ESCAPE.search(raw_line):
        return
    violations.append(Violation(path=rel, line=line, rule=GATE_ID, message=message))


def _string_literals(raw: str):
    """产出 (起始行号, 字面量内容)：跳过注释，支持 `\\` 转义与 `\"\"\"`。

    口径同 G17：只看字符串字面量本身；raw string（`#"..."#`）与 `\\(...)` 插值里的
    表达式不细分（路径字面量出现在插值里时仍按字面量内容判）。
    """
    index = 0
    length = len(raw)
    line = 1
    while index < length:
        char = raw[index]
        if char == "\n":
            line += 1
            index += 1
            continue
        if char == "/" and index + 1 < length and raw[index + 1] == "/":
            end = raw.find("\n", index)
            index = length if end < 0 else end
            continue
        if char == "/" and index + 1 < length and raw[index + 1] == "*":
            depth = 1
            index += 2
            while index < length and depth:
                if raw.startswith("/*", index):
                    depth += 1
                    index += 2
                elif raw.startswith("*/", index):
                    depth -= 1
                    index += 2
                else:
                    if raw[index] == "\n":
                        line += 1
                    index += 1
            continue
        if char == '"':
            triple = raw.startswith('"""', index)
            quote = '"""' if triple else '"'
            start_line = line
            cursor = index + len(quote)
            buffer: list[str] = []
            while cursor < length:
                if triple and raw.startswith('"""', cursor):
                    break
                if not triple and raw[cursor] == '"':
                    break
                if raw[cursor] == "\\" and cursor + 1 < length:
                    cursor += 2
                    continue
                if raw[cursor] == "\n":
                    line += 1
                buffer.append(raw[cursor])
                cursor += 1
            yield start_line, "".join(buffer)
            index = cursor + len(quote)
            continue
        index += 1


def _scan_record_path_literals(violations: list[Violation], raw_lines: list[str],
                               rel: str, raw: str) -> None:
    """规则 ①（字面量）：`Data/Downloads.json` 只许 Download/ 或 MigrationPaths 声明处。"""
    for start_line, text in _string_literals(raw):
        start = 0
        while True:
            index = text.find(RECORD_PATH_LITERAL, start)
            if index < 0:
                break
            line = start_line + text.count("\n", 0, index)
            raw_line = raw_lines[line - 1] if 0 <= line - 1 < len(raw_lines) else ""
            if not ESCAPE.search(raw_line):
                violations.append(Violation(
                    path=rel, line=line, rule=GATE_ID,
                    message=f"字符串字面量「{RECORD_PATH_LITERAL}」硬编码下载记录路径 —— "
                            "记录路径只许来自 DownloadPolicies.recordsPath，"
                            "且只许在 JZDomain/Download 使用（S2 / FR-DL-008）"))
            start = index + 1


def _scan_record_path_references(violations: list[Violation], raw_lines: list[str],
                                 rel: str, code: str) -> None:
    """规则 ①（引用）：`DownloadPolicies.recordsPath` 只许 Download/ 里出现。"""
    for match in _RECORD_PATH_REF.finditer(code):
        _report(violations, raw_lines, rel, code, match.start(),
                "`DownloadPolicies.recordsPath` 在下载记录实现处之外被引用 —— "
                "记录存储只有 DownloadRecordStore 一处（S2 / FR-DL-008）")


def _scan_engine_bypass(violations: list[Violation], raw_lines: list[str], rel: str,
                        code: str) -> None:
    """规则 ②：JZFeatures 现场造下载引擎 / 记录存储。"""
    for match in _SECOND_ENGINE.finditer(code):
        name = match.group(0).split("(", 1)[0].strip()
        _report(violations, raw_lines, rel, code, match.start(),
                f"JZFeatures 现场构造 `{name}(` —— 视图只许拿 `DownloadServing` / "
                "`DownloadModel`，下载引擎与记录存储只有一个实现（S2 / FR-DL-001）")


def _scan_progress_bypass(violations: list[Violation], raw_lines: list[str], rel: str,
                          code: str) -> None:
    """规则 ③：JZFeatures 自造 / 手改 / 自算进度。"""
    for match in _PROGRESS_CONSTRUCTION.finditer(code):
        _report(violations, raw_lines, rel, code, match.start(),
                "JZFeatures 构造 `DownloadProgress(` —— 进度由引擎产生，视图只读 "
                "`item.progress.fraction`（S2 / FR-DL-012）")
    for match in _PROGRESS_ASSIGNMENT.finditer(code):
        _report(violations, raw_lines, rel, code, match.start(),
                "JZFeatures 手改 `.progress =` —— 进度只有一个产生方（DownloadMachine），"
                "视图不许写（S2 / FR-DL-012）")
    for match in _BYTE_DIVISION.finditer(code):
        _report(violations, raw_lines, rel, code, match.start(),
                "JZFeatures 拿 `receivedBytes` / `expectedBytes` 自己做除法 —— "
                "进度只读 `item.progress.fraction`，体积文案只调 `ByteText`"
                "（S2 / FR-DL-012）")


def _scan_status_literals(violations: list[Violation], raw_lines: list[str], rel: str,
                          raw: str) -> None:
    """规则 ④：Domain 之外把状态字符串当落盘 / 映射用。"""
    for start_line, text in _string_literals(raw):
        if text.strip() not in STATUS_LITERALS:
            continue
        if "\n" in text:
            continue
        raw_line = raw_lines[start_line - 1] if 0 <= start_line - 1 < len(raw_lines) else ""
        if ESCAPE.search(raw_line) or _STATUS_CONTEXT.search(raw_line) is None:
            continue
        violations.append(Violation(
            path=rel, line=start_line, rule=GATE_ID,
            message=f"字符串字面量「{text.strip()}」与 status/persisted 同一行出现 —— "
                    "下载状态落盘只许经 DownloadRecordCodec（JZDomain），"
                    "别处不许第二套状态映射（S2 / FR-DL-008）"))


def _scan_duplicate_view_bypass(violations: list[Violation], raw_lines: list[str], rel: str,
                               code: str) -> None:
    """规则 ⑤：T130 重复下载确认不得在视图层另写判断/硬编码歌名歌手。"""
    for match in _VIEW_IDENTITY.finditer(code):
        _report(violations, raw_lines, rel, code, match.start(), _T130_DUPLICATE_MESSAGE)
    for match in _VIEW_TITLE_HEURISTIC.finditer(code):
        _report(violations, raw_lines, rel, code, match.start(), _T130_DUPLICATE_MESSAGE)


def _t130_contracts(root: Path, violations: list[Violation]) -> None:
    """规则 ⑥：T130 下载重复确认锚点（只对真实仓库目录树强制，单文件考题不触发）。"""
    if not ((root / DOWNLOAD_MODEL_REL).is_file() and (root / DOWNLOAD_ENGINE_REL).is_file()):
        return

    def read(rel: str) -> str:
        path = root / rel
        return read_text(path) if path.is_file() else ""

    def need(rel: str, patterns: tuple[str, ...], message: str) -> None:
        raw = read(rel)
        if not raw:
            violations.append(Violation(path=rel, line=1, rule=GATE_ID,
                                        message=f"T130：缺少契约文件（{message}）"))
            return
        code = strip_comments_and_strings(raw)
        for pattern in patterns:
            if re.search(pattern, code, re.S) is None:
                violations.append(Violation(path=rel, line=1, rule=GATE_ID,
                                            message=f"T130：缺少契约 `{pattern}`（{message}）"))

    rules = DOWNLOAD_DUPLICATE_REL
    if not (root / rules).is_file():
        violations.append(Violation(
            path=rules, line=1, rule=GATE_ID,
            message="T130：缺少下载重复确认唯一规则 DownloadDuplicate.swift（同录音只走 IdentityEngine）"))
    else:
        need(rules, (
            r"\benum\s+DownloadDuplicateRules\b",
            r"IdentityEngine\s*\.\s*sameRecordingExactTitle\s*\(",
            r"func\s+prompt\s*\(",
            r"func\s+plan\s*\(\s*for\s+choice\s*:",
        ), "重复确认只走唯一 IdentityEngine 口径")
        code = strip_comments_and_strings(read(rules))
        for pattern in (r"titleSimilarity\s*\(", r"\.contains\s*\("):
            match = re.search(pattern, code, re.S)
            if match is not None:
                violations.append(Violation(
                    path=rules, line=line_of(code, match.start()), rule=GATE_ID,
                    message="T130：重复下载匹配不得另写相似度/包含判断，只许委托 "
                            "IdentityEngine.sameRecordingExactTitle"))

    need(DOWNLOAD_ENGINE_REL, (
        r"func\s+enqueue\s*\(\s*_\s+track\s*:\s*DisplayedTrack",
        r"enqueueNew\s*\(",
        r"uniqueTransferFileName\s*\(",
    ), "下载引擎主文件必须走唯一建项路径与并存文件名去重")
    need(DOWNLOAD_ENGINE_DUPLICATE_REL, (
        r"func\s+duplicateEntries\s*\(\s*for\s+track\s*:",
        r"func\s+enqueueKeepingBoth\s*\(",
        r"func\s+enqueueReplacingDuplicates\s*\(",
        r"DownloadDuplicateRules\s*\.\s*matches\s*\(",
        r"FailureCopy\s*\.\s*downloadDuplicateDeleteFailedCode",
        r"DownloadFileNaming\s*\.\s*uniqueFileName\s*\(",
    ), "下载引擎必须提供查重/强制并存/覆盖删旧再下的唯一入口")

    need(DOWNLOAD_MODEL_REL, (
        r"case\s+duplicate\s*\(\s*DownloadDuplicatePrompt\s*\)",
        r"service\s*\.\s*duplicateEntries\s*\(\s*for\s*:",
        r"DownloadDuplicateRules\s*\.\s*prompt\s*\(",
        r"func\s+resolveDuplicate\s*\(\s*_\s+choice\s*:\s*DownloadDuplicateChoice\s*\)",
        r"service\s*\.\s*enqueueKeepingBoth\s*\(",
        r"service\s*\.\s*enqueueReplacingDuplicates\s*\(",
    ), "下载模型必须先查重再请求，并把三选一路由到引擎（规则不得写进 View）")

    need(DOWNLOAD_PANEL_REL, (
        r"case\s+\.\s*duplicate\s*\(\s*let\s+prompt\s*\)",
        r"DownloadDuplicatePromptView\s*\(",
    ), "下载面板必须有已存在词条分支（词条视图在 DownloadDuplicateView）")
    need(DOWNLOAD_DUPLICATE_VIEW_REL, (
        r"TrackArtwork\s*\(",
        r"prompt\s*\.\s*details\s*\.\s*title",
        r"prompt\s*\.\s*details\s*\.\s*artistLine",
        r"details\s*\.\s*album",
        r"details\s*\.\s*duration",
        r"details\s*\.\s*quality",
        r"details\s*\.\s*size",
        r"resolveDuplicate\s*\(\s*\.keepBoth\s*\)",
        r"resolveDuplicate\s*\(\s*\.replace\s*\)",
        r"resolveDuplicate\s*\(\s*\.cancel\s*\)",
    ), "已存在词条必须展示完整词条（封面/歌名/歌手/专辑/时长/音质格式/大小）与三动作")
    view_raw = read(DOWNLOAD_DUPLICATE_VIEW_REL)
    for identifier in ("sheet.download.duplicate.keepBoth",
                       "sheet.download.duplicate.replace",
                       "sheet.download.duplicate.cancel"):
        if identifier not in view_raw:
            violations.append(Violation(
                path=DOWNLOAD_DUPLICATE_VIEW_REL, line=1, rule=GATE_ID,
                message=f"T130：已存在词条缺可测标识 `{identifier}`（UI 测试与回归用）"))


def scan(root: Path, _opts) -> ScanResult:
    files = iter_swift_files(root, SCOPE_GLOBS)
    violations: list[Violation] = []
    for path in files:
        raw = read_text(path)
        if not raw:
            continue
        rel = relative(root, path)
        posix = "/" + rel
        in_features = FEATURES_DIR_MARK in posix
        in_download = DOWNLOAD_DIR_MARK in posix
        in_domain = JZDOMAIN_DIR_MARK in posix
        raw_lines = raw.splitlines()
        code = strip_comments_and_strings(raw)

        if not in_download:
            # 唯一定义处：JZCore 的策略表（路径常量）与 JZDomain 的迁移类别目录（历史路径）。
            # 同名类型在别处声明（遮蔽）不算定义处，仍进入字面量扫描。
            defines_path_constant = (
                (_DOWNLOAD_POLICIES_DECL.search(code) is not None and CORE_DIR_MARK in posix)
                or (_MIGRATION_PATHS_DECL.search(code) is not None and in_domain)
            )
            if not defines_path_constant:
                _scan_record_path_literals(violations, raw_lines, rel, raw)
            _scan_record_path_references(violations, raw_lines, rel, code)

        if in_features:
            _scan_engine_bypass(violations, raw_lines, rel, code)
            _scan_progress_bypass(violations, raw_lines, rel, code)
            _scan_duplicate_view_bypass(violations, raw_lines, rel, code)

        if not in_domain:
            _scan_status_literals(violations, raw_lines, rel, raw)

    _t130_contracts(root, violations)
    violations.sort(key=lambda item: (item.path, item.line))
    return ScanResult(violations, f"扫描 {len(files)} 个 Swift 文件")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
