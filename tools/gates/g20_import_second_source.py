#!/usr/bin/env python3
"""G20 导入第二源（FR-LIB-001 / FR-LIB-005 / FR-LIB-006 / FR-LIB-008；v3-M5 S3；架构 §4.12 / §11.4）。

抓什么：导入与标签写回长出第二套实现 / 第二份本地列表 —— 旧版「导入自己拷文件、
视图自己拼写回参数、同一首用包含判重、另建一份列表文件」的病根。
为什么编译器管不了：`ImportEngine(...)`、`LocalLibrary(...)`、`TagFieldSet(...)`、
`title.contains(other.title)`、`"Data/LocalLibrary.json"` 全是合法 Swift，编译结果和正确
写法一模一样；编译器不问「本地列表有几个真值源、写回参数是谁拼的、去重用的是哪套口径」。

可执行口径（去注释后的代码；字符串字面量单独处理）：
  ① 列表第二源：
     字符串字面量里出现 `LocalLibrary.json` / `Import(s).json` / `LocalTracks.json` /
     `LocalMusic.json`（带不带 `Data/` 前缀都算）→ 红。本地文件列表唯一真值源是
     `Data/Downloads.json`（下载记录，S2），导入不另建列表文件。
     `JZFeatures/**` 里用 `@State` / `@Published` / `@AppStorage` 等自持
     `[DownloadItem]` / `[ImportedRecord…]`，或非 `private(set)` 的 `var` 存储属性 → 红；
     视图只读 `DownloadModel` / `LocalLibraryServing` 的投影（`private(set)`、
     计算属性、只读 `let` 投影放行）。
  ② 导入第二套：`JZFeatures/**` 里构造 `…ImportEngine(` / `…LocalLibrary…(`、自己
     `copyItem(` → 红；视图只许拿 `LocalLibraryServing`。
     `UIDocumentPickerViewController` 只许出现在 `Sources/JZPlatform/`
     （`LocalImportSourceing` 的实现处），在别处出现 → 红。
  ③ 写回入口唯一：`TagWritingPort` 的实现（conformance / protocol / typealias 声明）与
     `TagContainerEditor` 的声明只许在 `Sources/JZDomain/LocalLibrary/` 与
     `Sources/JZPlatform/`；`JZFeatures/**` 里出现 `.rewrite(` 或构造 `TagFieldSet(` → 红
     （UI 只许调 `LocalLibraryServing.writeback`，写回参数由 Domain 侧组装）。
     UI 读 `LocalFileFacts` / `AlignmentReport` 的字段只算只读展示，不抓。
  ④ 同一首第二套判定：`Sources/JZDomain/LocalLibrary/**` 里自造相似度 / 包含判断来判
     「同一首」——`similarity` / `levenshtein` / `…distance(` / 名字以 title·artist·album·
     name·song·track·fileName·lyrics 收尾的字段 `.contains(` → 红；同一行出现
     `IdentityEngine` 时放行（FR-LIB-008 必须复用身份引擎）。普通集合包含
     （`rows.contains { … }`、`trackIDs.contains(id)`）不抓。

逃逸：违规同一行写 `// gate-g20-ok`（必须同一行；写上一行不算）。规则 ④ 另有同一行
出现 `IdentityEngine` 的放行（见上）。逃逸只放行同一行的那一处。

不查什么（已知限制）：
  - 多行书写抓不到：`@State` 与 `var …: [DownloadItem]` 分行、`.rewrite(` 换行等；
  - 别名绕过：先把方法/类型赋给别的名字再调用（`let f = editor.rewrite; f(...)`）；
  - 第二列表只认上面四个文件名；`Data/LocalList.json` 这类没列出的名字抓不到；
  - 规则 ④ 只管 `JZDomain/LocalLibrary/`（G09 管全局 `lowercased() + contains`；
    本闸不跨目录判，避免把 `Set.contains` 之类的正常包含写法全打成红）。

用法：python tools/gates/g20_import_second_source.py --root <repo>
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

GATE_ID = "G20"
TITLE = "导入第二源"
ESCAPE = re.compile(r"//\s*gate-g20-ok")

SCOPE_GLOBS = ("ios-v3/Packages/*/Sources", "ios-v3/App")

FEATURES_DIR_MARK = "/Sources/JZFeatures/"
LOCAL_LIBRARY_DIR_MARK = "/Sources/JZDomain/LocalLibrary/"
PLATFORM_DIR_MARK = "/Sources/JZPlatform/"

# ① 第二份本地列表落盘：带不带 `Data/` 前缀都算（相对路径同样是一份落盘文件）。
SECOND_LIST_FILE = re.compile(r"(?:LocalLibrary|Imports?|LocalTracks|LocalMusic)\.json")

# ①b JZFeatures 自持列表集合：@State 等包装器，或非 private(set) 的可写存储 var。
_LIST_TYPE = (r"(?:\[(?:DownloadItem|ImportedRecord[A-Za-z0-9_]*)\]"
              r"|Array<(?:DownloadItem|ImportedRecord[A-Za-z0-9_]*)>)")
_STATE_WRAPPER = re.compile(
    r"@(?:State|StateObject|Published|AppStorage|SceneStorage|"
    r"ObservedObject|EnvironmentObject)\b")
_STORED_LIST_VAR = re.compile(rf"\bvar\s+([A-Za-z_][A-Za-z0-9_]*)\s*:\s*{_LIST_TYPE}")

# ② JZFeatures 现场造导入引擎 / 自己拷文件。
_IMPORT_ENGINE = re.compile(r"\b[A-Za-z0-9_]*ImportEngine\s*\(")
_LOCAL_LIBRARY_CTOR = re.compile(r"\bLocalLibrary[A-Za-z0-9_]*\s*\(")
_COPY_ITEM = re.compile(r"\bcopyItem\s*\(")
# ② 文件选择器只许在 JZPlatform（LocalImportSourceing 的实现处）。
_DOCUMENT_PICKER = re.compile(r"\bUIDocumentPickerViewController\b")

# ③ 标签写入口唯一：实现只许 JZDomain/LocalLibrary 与 JZPlatform。
_REWRITE_CALL = re.compile(r"\.rewrite\s*\(")
_TAG_FIELD_SET_CTOR = re.compile(r"\bTagFieldSet\s*\(")
_TAG_WRITING_PORT_CONFORMANCE = re.compile(
    r"\b(?:struct|final\s+class|class|actor|enum|extension)\s+"
    r"[A-Za-z_][A-Za-z0-9_]*[^{}]*?:\s*[^{}]*?\bTagWritingPort\b")
_TAG_WRITING_PORT_DECL = re.compile(
    r"\b(?:protocol|typealias|enum|struct|class|actor)\s+TagWritingPort\b")
_TAG_CONTAINER_EDITOR_DECL = re.compile(
    r"\b(?:protocol|typealias|enum|struct|class|actor)\s+TagContainerEditor\b")

# ④ LocalLibrary 目录内的第二套「同一首」判定。
_IDENTITY_ALLOW = re.compile(r"\bIdentityEngine\b")
_SIMILARITY_WORD = re.compile(r"[A-Za-z0-9_]*(?:similarity|levenshtein)[A-Za-z0-9_]*",
                              re.IGNORECASE)
_DISTANCE_CALL = re.compile(r"\b[A-Za-z0-9_]*distance\s*\(", re.IGNORECASE)
_CONTAINS_ON_FIELD = re.compile(
    r"(?i)\b\w*(?:title|artist|album|name|song|track|filename|lyrics)"
    r"\s*\.\s*contains\s*\(")


def _raw_line(raw_lines: list[str], line: int) -> str:
    return raw_lines[line - 1] if 0 <= line - 1 < len(raw_lines) else ""


def _code_line(code: str, line: int) -> str:
    lines = code.splitlines()
    return lines[line - 1] if 0 <= line - 1 < len(lines) else ""


def _report(violations: list[Violation], raw_lines: list[str], rel: str, code: str,
            index: int, message: str, allow_identity: bool = False) -> None:
    line = line_of(code, index)
    if ESCAPE.search(_raw_line(raw_lines, line)):
        return
    if allow_identity and _IDENTITY_ALLOW.search(_code_line(code, line)):
        return
    violations.append(Violation(path=rel, line=line, rule=GATE_ID, message=message))


def _string_literals(raw: str):
    """产出 (起始行号, 字面量内容)：跳过注释，支持 `\\` 转义与 `\"\"\"`。

    口径同 G17/G18：只看字符串字面量本身；raw string（`#"..."#`）与 `\\(...)` 插值里的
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


def _scan_second_list_literals(violations: list[Violation], raw_lines: list[str],
                               rel: str, raw: str) -> None:
    """规则 ①（字面量）：第二份本地列表文件名出现在任何字符串里都红（无白名单）。"""
    for start_line, text in _string_literals(raw):
        for match in SECOND_LIST_FILE.finditer(text):
            line = start_line + text.count("\n", 0, match.start())
            if ESCAPE.search(_raw_line(raw_lines, line)):
                continue
            token = match.group(0)
            violations.append(Violation(
                path=rel, line=line, rule=GATE_ID,
                message=(f"字符串字面量「{token}」硬编码第二份本地列表文件 —— "
                         "本地文件列表只有 Data/Downloads.json 一个真值源，导入不另建列表"
                         "文件（FR-LIB-001 / S3）")))


def _scan_features_list_state(violations: list[Violation], raw_lines: list[str],
                              rel: str, code: str) -> None:
    """规则 ①b：JZFeatures 自持 [DownloadItem] / [ImportedRecord…] 集合。"""
    for offset, code_line in enumerate(code.splitlines()):
        if not code_line.strip():
            continue
        line = offset + 1
        if ESCAPE.search(_raw_line(raw_lines, line)):
            continue
        wrapper = _STATE_WRAPPER.search(code_line)
        if wrapper is not None and re.search(_LIST_TYPE, code_line) is not None:
            violations.append(Violation(
                path=rel, line=line, rule=GATE_ID,
                message=(f"`{wrapper.group(0)}` 自持本地列表集合 —— 视图只读 "
                         "DownloadModel / LocalLibraryServing 的投影，不许自存第二份"
                         "列表（FR-LIB-001 / S3）")))
            continue
        decl = _STORED_LIST_VAR.search(code_line)
        if decl is None:
            continue
        prefix = code_line[:decl.start()]
        suffix = code_line[decl.end():]
        # private(set) 是只读投影；计算属性（类型后面直接 `{`）是派生视图，都不是第二份源。
        if "private(set)" in prefix:
            continue
        if re.match(r"\s*\{", suffix) is not None:
            continue
        violations.append(Violation(
            path=rel, line=line, rule=GATE_ID,
            message=(f"JZFeatures 自存本地列表集合 `{decl.group(1)}` —— 列表只有下载记录"
                     "一个真值源，视图只读投影（FR-LIB-001 / S3）")))


def _scan_import_bypass(violations: list[Violation], raw_lines: list[str], rel: str,
                        code: str) -> None:
    """规则 ②：JZFeatures 现场造导入引擎 / 构造实现 / 自己拷文件。"""
    for match in _IMPORT_ENGINE.finditer(code):
        name = match.group(0).rstrip("( ").strip()
        _report(violations, raw_lines, rel, code, match.start(),
                f"JZFeatures 现场构造 `{name}(` —— 导入只有 LocalLibraryServing 一个入口，"
                "导入引擎在 JZDomain/LocalLibrary（FR-LIB-001 / S3）")
    for match in _LOCAL_LIBRARY_CTOR.finditer(code):
        name = match.group(0).rstrip("( ").strip()
        _report(violations, raw_lines, rel, code, match.start(),
                f"JZFeatures 现场构造 `{name}(` —— 视图只许拿 `any LocalLibraryServing`，"
                "实现只许在 JZDomain/LocalLibrary（FR-LIB-001 / S3）")
    for match in _COPY_ITEM.finditer(code):
        _report(violations, raw_lines, rel, code, match.start(),
                "JZFeatures 自己 `copyItem(` 拷文件 —— 文件只许经 LocalImportSourceing."
                "stage 进暂存，视图不碰文件系统（FR-LIB-001 / S3）")


def _scan_picker_outside_platform(violations: list[Violation], raw_lines: list[str],
                                  rel: str, code: str) -> None:
    """规则 ②（选择器）：UIDocumentPickerViewController 只许在 JZPlatform。"""
    for match in _DOCUMENT_PICKER.finditer(code):
        _report(violations, raw_lines, rel, code, match.start(),
                "在 LocalImportSourceing 实现处（JZPlatform）之外使用 "
                "`UIDocumentPickerViewController` —— 文件选择器只有一套，别处只许拿 "
                "LocalLibraryServing（FR-LIB-001 / S3）")


def _scan_tag_writer_impl(violations: list[Violation], raw_lines: list[str], rel: str,
                          code: str) -> None:
    """规则 ③（实现侧）：TagWritingPort / TagContainerEditor 只许两个实现处。"""
    for match in _TAG_WRITING_PORT_CONFORMANCE.finditer(code):
        _report(violations, raw_lines, rel, code, match.start(),
                "在 JZDomain/LocalLibrary 与 JZPlatform 之外声明对 `TagWritingPort` 的"
                "实现 —— 标签写入口只能有一套（FR-LIB-005 / FR-LIB-006）")
    for match in _TAG_WRITING_PORT_DECL.finditer(code):
        _report(violations, raw_lines, rel, code, match.start(),
                "在 JZDomain/LocalLibrary 与 JZPlatform 之外声明 `TagWritingPort` 类型 —— "
                "标签写口只有一个（FR-LIB-005）")
    for match in _TAG_CONTAINER_EDITOR_DECL.finditer(code):
        _report(violations, raw_lines, rel, code, match.start(),
                "在 JZDomain/LocalLibrary 与 JZPlatform 之外声明 `TagContainerEditor` —— "
                "写回唯一实现（FR-LIB-005 / FR-LIB-006）")


def _scan_writeback_bypass(violations: list[Violation], raw_lines: list[str], rel: str,
                           code: str) -> None:
    """规则 ③（视图侧）：JZFeatures 直接调 rewrite / 自己拼 TagFieldSet。"""
    for match in _REWRITE_CALL.finditer(code):
        _report(violations, raw_lines, rel, code, match.start(),
                "JZFeatures 直接调 `.rewrite(` —— 写回只许经 "
                "`LocalLibraryServing.writeback`，UI 不碰标签写入口（FR-LIB-005）")
    for match in _TAG_FIELD_SET_CTOR.finditer(code):
        _report(violations, raw_lines, rel, code, match.start(),
                "JZFeatures 构造 `TagFieldSet(` —— 写回参数只许由 Domain 侧从列表值组装，"
                "UI 不许自己拼（FR-LIB-005）")


def _scan_identity_second_source(violations: list[Violation], raw_lines: list[str],
                                 rel: str, code: str) -> None:
    """规则 ④：LocalLibrary 目录内自造相似度 / 包含判断判「同一首」。"""
    for match in _SIMILARITY_WORD.finditer(code):
        _report(violations, raw_lines, rel, code, match.start(),
                f"LocalLibrary 内自造相似度判断 `{match.group(0)}` —— 同一首判定必须复用 "
                "IdentityEngine（FR-LIB-008）", allow_identity=True)
    for match in _DISTANCE_CALL.finditer(code):
        _report(violations, raw_lines, rel, code, match.start(),
                f"LocalLibrary 内自造距离判断 `{match.group(0)}` —— 同一首判定必须复用 "
                "IdentityEngine（FR-LIB-008）", allow_identity=True)
    for match in _CONTAINS_ON_FIELD.finditer(code):
        _report(violations, raw_lines, rel, code, match.start(),
                f"LocalLibrary 内用字段包含判同一首 `{match.group(0)}` —— 同一首判定必须"
                "复用 IdentityEngine（FR-LIB-008）", allow_identity=True)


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
        in_local_library = LOCAL_LIBRARY_DIR_MARK in posix
        in_platform = PLATFORM_DIR_MARK in posix
        tag_writer_impl_allowed = in_local_library or in_platform
        raw_lines = raw.splitlines()
        code = strip_comments_and_strings(raw)

        # ① 列表第二源（全 Sources / App 范围，无白名单）。
        _scan_second_list_literals(violations, raw_lines, rel, raw)

        # ② 导入第二套。
        if in_features:
            _scan_features_list_state(violations, raw_lines, rel, code)
            _scan_import_bypass(violations, raw_lines, rel, code)
        if not in_platform:
            _scan_picker_outside_platform(violations, raw_lines, rel, code)

        # ③ 写回入口唯一。
        if not tag_writer_impl_allowed:
            _scan_tag_writer_impl(violations, raw_lines, rel, code)
        if in_features:
            _scan_writeback_bypass(violations, raw_lines, rel, code)

        # ④ 同一首第二套判定（只限 LocalLibrary 目录）。
        if in_local_library:
            _scan_identity_second_source(violations, raw_lines, rel, code)

    violations.sort(key=lambda item: (item.path, item.line))
    return ScanResult(violations, f"扫描 {len(files)} 个 Swift 文件")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
