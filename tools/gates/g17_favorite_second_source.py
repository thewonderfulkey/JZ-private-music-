#!/usr/bin/env python3
"""G17 收藏第二源（FR-FAV-001；v3-M5 S1-1；架构 §5.5 / §11.4）。

抓什么：收藏出现第二份可写状态源 —— 旧版「心形四处不同步、收藏页与播放页对不上」的病根。
为什么编译器管不了：`@State private var favorites`、`var favorites: [Track]`、
`"Data/Favorites.json"` 直写、另建一个 `FavoriteStore` 都是合法 Swift，编译结果一模一样；
编译器不问「这份收藏到底有几个真值源」。

可执行口径（去注释后的代码；字符串字面量单独处理）：
  ① `JZFeatures/**` 里用 `var` / `let` 声明名为收藏集合的属性，且不是 `private(set)` → 红：
     名字表 `favorites` / `favoriteIDs` / `favoriteIds` / `favoriteKeys` /
     `favoriteSet` / `favoriteEntries`。`private(set)` 是只读投影，放行。
     另放行「对唯一状态源的引用」：显式类型是 `FavoriteModel` / `FavoriteReading` /
     `any FavoriteReading` 的注入属性（视图拿同一份模型，不是第二份集合）；
     但 `= FavoriteModel(...)` 自建第二份仍是红。
  ② `JZFeatures/**` 里 `@State` / `@Published` 修饰上述名字 → 红（视图自持第二份收藏）。
  ③ `Sources` / `App` 里出现字符串字面量 `Data/Favorites.json` /
     `Data/RecentPlays.json` / `Data/RecognizeHistory.json` → 红；路径只许来自
     `MigrationPaths.newFile(for:)`。允许：`Sources/JZDomain/Library/`（唯一实现处）
     与声明 `MigrationPaths` 类型本身的文件（路径字面量的唯一定义处）。
  ④ `Sources` / `App` 里声明类型名命中 `FavoriteStore` / `FavoritesStore` /
     `FavoriteRepository` / `FavoritesManager` / `FavoriteCache` / `FavoritePersist`
     → 红；只许出现在 `Sources/JZDomain/Library/`（`LibraryStore` 是唯一可写收藏）。

逃逸：违规同一行写 `// gate-g17-ok`（必须同一行；写上一行不算）。
用法：python tools/gates/g17_favorite_second_source.py --root <repo>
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

GATE_ID = "G17"
TITLE = "收藏第二源"
ESCAPE = re.compile(r"//\s*gate-g17-ok")

SCOPE_GLOBS = ("ios-v3/Packages/*/Sources", "ios-v3/App")

FEATURES_DIR_MARK = "/Sources/JZFeatures/"
LIBRARY_DIR_MARK = "/Sources/JZDomain/Library/"

FAVORITE_COLLECTION_NAMES = (
    "favorites",
    "favoriteIDs",
    "favoriteIds",
    "favoriteKeys",
    "favoriteSet",
    "favoriteEntries",
)
_NAME_ALT = "|".join(re.escape(name) for name in FAVORITE_COLLECTION_NAMES)

# `var favorites` / `let favoriteIDs` —— 名字按整词判（favoritesLabel / favoriteButton 不算）。
_STORAGE_DECL = re.compile(rf"\b(?:var|let)\s+({_NAME_ALT})\b")
_STATE_WRAPPER = re.compile(r"@(State|Published)\b")

# 唯一状态源的引用（视图注入 FavoriteModel / 只读协议）不是第二份收藏，放行。
_READ_ONLY_REF_TYPE = re.compile(
    r"^(?:FavoriteModel|any\s+FavoriteReading|FavoriteReading)\b")
_MODEL_CONSTRUCTION = re.compile(r"=\s*FavoriteModel\s*\(")

# 收藏存储类型只许在 JZDomain/Library 里有一份；名字按包含判（FavoriteStoreStub 也算第二份）。
_SECOND_TYPE_NAME = re.compile(
    r"FavoriteStore|FavoritesStore|FavoriteRepository|FavoritesManager|"
    r"FavoriteCache|FavoritePersist"
)
_TYPE_DECL = re.compile(
    r"\b(?:enum|struct|class|actor|protocol|typealias)\s+([A-Za-z_][A-Za-z0-9_]*)"
)
_MIGRATION_PATHS_DECL = re.compile(r"\b(?:enum|struct|class)\s+MigrationPaths\b")

# 收藏/最近/识曲历史的落盘路径：只许 MigrationPaths 定义。
PATH_TOKENS = (
    "Data/Favorites.json",
    "Data/RecentPlays.json",
    "Data/RecognizeHistory.json",
)


def _report(violations: list[Violation], raw_lines: list[str], rel: str, code: str,
            index: int, message: str) -> None:
    line = line_of(code, index)
    raw_line = raw_lines[line - 1] if 0 <= line - 1 < len(raw_lines) else ""
    if ESCAPE.search(raw_line):
        return
    violations.append(Violation(path=rel, line=line, rule=GATE_ID, message=message))


def _string_literals(raw: str):
    """产出 (起始行号, 字面量内容)：跳过注释，支持 `\\` 转义与 `\"\"\"`。

    口径同 G15：只看字符串字面量本身；raw string（`#"..."#`）与 `\\(...)` 插值里的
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


def _declared_type(code_line: str, after_name: int) -> str:
    """取 `name: Type` 里 Type 的文本（截到 `=` / `{` 前）；没有显式类型注解返回空串。"""
    rest = code_line[after_name:]
    colon = rest.find(":")
    if colon < 0:
        return ""
    tail = rest[colon + 1:]
    for stop in ("=", "{"):
        cut = tail.find(stop)
        if cut >= 0:
            tail = tail[:cut]
    return tail.strip()


def _scan_features(violations: list[Violation], raw_lines: list[str], rel: str,
                   code: str) -> None:
    """规则 ①②：JZFeatures 里的收藏集合属性 / @State·@Published 自持。"""
    for offset, code_line in enumerate(code.splitlines()):
        if not code_line.strip():
            continue
        decl = _STORAGE_DECL.search(code_line)
        if decl is None:
            continue
        line = offset + 1
        raw_line = raw_lines[offset] if offset < len(raw_lines) else ""
        if ESCAPE.search(raw_line):
            continue
        name = decl.group(1)
        prefix = code_line[:decl.start()]
        rest = code_line[decl.end():]
        wrapper = _STATE_WRAPPER.search(prefix)
        if wrapper is not None:
            violations.append(Violation(
                path=rel, line=line, rule=GATE_ID,
                message=f"`@{wrapper.group(1)}` 持有收藏集合 `{name}` —— "
                        "视图自持第二份收藏；只读 FavoriteModel 的投影（FR-FAV-001）"))
            continue
        if "private(set)" in prefix:
            # private(set) 是只读投影：能读不能写，同一个真值源。
            continue
        # 注入 `favorites: FavoriteModel` / `any FavoriteReading` 是拿同一份模型，不是集合；
        # 但 `= FavoriteModel(...)` 现场造第二份模型仍是红。
        if (_READ_ONLY_REF_TYPE.search(_declared_type(code_line, decl.end())) is not None
                and _MODEL_CONSTRUCTION.search(rest) is None):
            continue
        violations.append(Violation(
            path=rel, line=line, rule=GATE_ID,
            message=f"JZFeatures 自持收藏集合 `{name}` —— 收藏只有一个真值源"
                    "（LibraryStore / FavoriteState），视图只读；只读投影用 private(set)"
                    "（FR-FAV-001）"))


def _scan_path_literals(violations: list[Violation], raw_lines: list[str], rel: str,
                        raw: str) -> None:
    """规则 ③：收藏/最近/识曲历史路径的字符串字面量只许在 MigrationPaths 定义处出现。"""
    for start_line, text in _string_literals(raw):
        for token in PATH_TOKENS:
            start = 0
            while True:
                index = text.find(token, start)
                if index < 0:
                    break
                line = start_line + text.count("\n", 0, index)
                raw_line = raw_lines[line - 1] if 0 <= line - 1 < len(raw_lines) else ""
                if not ESCAPE.search(raw_line):
                    violations.append(Violation(
                        path=rel, line=line, rule=GATE_ID,
                        message=f"字符串字面量「{token}」硬编码库数据文件路径 —— "
                                "路径只许来自 MigrationPaths.newFile(for:)（S1-1）"))
                start = index + 1


def _scan_second_types(violations: list[Violation], raw_lines: list[str], rel: str,
                       code: str) -> None:
    """规则 ④：JZDomain/Library 之外声明收藏存储类型。"""
    for match in _TYPE_DECL.finditer(code):
        name = match.group(1)
        if _SECOND_TYPE_NAME.search(name) is None:
            continue
        _report(violations, raw_lines, rel, code, match.start(),
                f"声明收藏存储类型 `{name}` —— 收藏只许由 JZDomain/Library 的 LibraryStore "
                "持有，别处只许读（S1-1 / FR-FAV-001）")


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
        in_library = LIBRARY_DIR_MARK in posix
        raw_lines = raw.splitlines()
        code = strip_comments_and_strings(raw)

        if in_features:
            _scan_features(violations, raw_lines, rel, code)

        if not in_library:
            # 路径字面量的唯一定义处（MigrationPaths 本身）必须能写这些字符串。
            if _MIGRATION_PATHS_DECL.search(code) is None:
                _scan_path_literals(violations, raw_lines, rel, raw)
            _scan_second_types(violations, raw_lines, rel, code)

    return ScanResult(violations, f"扫描 {len(files)} 个 Swift 文件")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
