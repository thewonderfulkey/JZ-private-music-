#!/usr/bin/env python3
"""G21 设置第二源（FR-SET-013；NFR-ARCH-013 / NFR-ARCH-001；v3-M5 S4；架构 §5.13 / §11.4）。

抓什么：设置长出第二份真值源 —— 旧版「两份 SettingsStore 导致开关看起来没生效」、
播放页字号用 UserDefaults 自存（`player.lyricFont`）、设置键/设置文件路径在别处硬编码的病根。
为什么编译器管不了：`UserDefaults.standard`、`@AppStorage`、`SettingsStore(...)`、
`"Data/Settings.json"`、`"play_mode"` 全是合法 Swift，编译结果和正确写法一模一样；
编译器不问「这份设置到底有几个真值源、键字面量从哪来」。结构解是 `SettingsStore` 唯一实例
（只在 AppContainer 组合根构造一次）+ 类型化 `SettingKey` / `SettingsPolicies`（v3-M5 S4，§5.13），
本闸兜文本级残余（§11.4）。

可执行口径（规则 ①② 判去注释、去字符串后的代码；规则 ③④ 判字符串字面量本身）：
  ① `JZFeatures/**` 出现 `UserDefaults` 或 `@AppStorage` → 红：设置只许经 SettingsStore /
     SettingKey；`// gate-g02-ok` 不放行 G21，G21 只认自己的 `// gate-g21-ok`。
  ② `JZFeatures/**` 构造 `SettingsStore(`（含 `SettingsStore.init(`）→ 红：唯一实例只在
     AppContainer 组合根构造一次，Feature 层只经模型读写。
  ③ 字符串字面量恰为 `Data/Settings.json`，且所在文件没有声明 `enum MigrationPaths` → 红：
     设置文件路径只许来自 `MigrationPaths.settings`；定义处按「文件里声明
     `enum MigrationPaths`」识别（不写死路径白名单）。
  ④ 字符串字面量恰为旧版/私设设置键（17 个，见 SETTING_KEY_LITERALS）→ 红：键只许来自
     `SettingKey` / `SettingsPolicies.legacyKey(for:)`。允许集合只有两处（理由见 README）：
       - `JZCore/Policies/SettingsPolicies.swift` 的 `legacyKey(for:)` 函数体，只放行 16 个
         旧版 key 的映射；`player.lyricFont` 是 v3 私设键，任何位置（含 legacyKey）都红；
       - `JZNetwork/**` 里的 `quality`：上游 HTTP 请求体 JSON 字段名（协议字段，不是设置键；
         当前出现在 `Stream/StreamEndpoints.swift`）；`quality` 在其它目录仍红。
     其余 16 个旧版键在 legacyKey 之外（JZDomain / JZPlatform / App / JZFeatures）出现都红。

逃逸：违规同一行写 `// gate-g21-ok`，标记后**必须写理由**（如 `// gate-g21-ok 迁移期临时兼容，S4 收口删除`）；
必须与违规同一行（写上一行不算），只写标记不写理由不算，写在字符串里的同形文本不算注释逃逸。

不查什么（已知限制）：
  - 多行/拼接/插值绕过：`"Data/" + "Settings.json"`、`"\\(base)/Data/Settings.json"`、
    `"appear" + "ance"`、`UserDefaults` 与 `.standard` 分行等抓不到（字面量按恰等判）；
  - 只在 `JZFeatures/**` 判 `UserDefaults` / `@AppStorage` 与构造 `SettingsStore`：JZDomain /
    JZPlatform / App 若另建 `SettingsStore` 不归本闸（单例归 G05，其余靠评审）；
  - 别处重新声明同名 `enum MigrationPaths` 并写路径字面量会被当作定义处放行（与 G17/G18 同口径）；
  - 键字面量只认 17 个已知旧版/私设 key；新造键名（如 `"foo_bar"`）与自定义属性包装器抓不到；
  - raw string（`#"..."#`）与正则字面量不做完整 Swift 词法（同 gate_util 扫描器口径）。

用法：python tools/gates/g21_settings_second_source.py --root <repo>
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

GATE_ID = "G21"
TITLE = "设置第二源"
# 逃逸标记必须与违规同一行，且标记后要写理由（空理由不算逃逸）。
ESCAPE = re.compile(r"//\s*gate-g21-ok(?![A-Za-z0-9_-])(.*)$")

SCOPE_GLOBS = ("ios-v3/Packages/*/Sources", "ios-v3/App")

FEATURES_DIR_MARK = "/Sources/JZFeatures/"

# 允许集合（只认这三处定义/协议字段，别扩；理由见 README「G21 允许集合」）：
# 1) SettingsPolicies.swift 的 legacyKey(for:) 函数体（旧版 key → SettingKey 的唯一映射表）；
# 2) JZNetwork/** 里的 "quality"（上游 HTTP 请求体 JSON 字段名，不是设置键）。
SETTINGS_POLICIES_PATH = (
    "ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/SettingsPolicies.swift"
)
QUALITY_ALLOW_DIR = "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/"

# 字符串字面量恰为 Data/Settings.json → 只许出现在声明 enum MigrationPaths 的文件里。
SETTINGS_FILE_LITERAL = "Data/Settings.json"
MIGRATION_PATHS_DECL = re.compile(r"\benum\s+MigrationPaths\b")

# 旧版/私设设置键字面量：键只许来自 SettingKey / SettingsPolicies.legacyKey(for:)。
SETTING_KEY_LITERALS = (
    "appearance",
    "lyrics_font",
    "rec_seconds",
    "wifi_only",
    "bg_download",
    "icloud_backup",
    "lyrics_cache_limit",
    "playback_cache_limit",
    "car_auto_play",
    "heartbeat_old_share",
    "lyric_offset_by_song",
    "lyric_offset_ms",
    "play_mode",
    "quality",
    "download_folder_name",
    "download_folder_bookmark",
    "player.lyricFont",
)
# legacyKey 映射表只映射旧版 key；v3 私设键 player.lyricFont 不在其中，任何位置都红。
LEGACY_KEY_ALLOW = frozenset(SETTING_KEY_LITERALS) - {"player.lyricFont"}

# ① JZFeatures 直接碰偏好：设置只能走 SettingsStore。
_USE_USER_DEFAULTS = re.compile(r"\bUserDefaults\b")
_USE_APP_STORAGE = re.compile(r"@\s*AppStorage\b")

# ② JZFeatures 现场构造 SettingsStore（含 SettingsStore.init(）。
_SECOND_SETTINGS_STORE = re.compile(r"\bSettingsStore\s*(?:\.\s*init\s*)?\(")

# legacyKey(for:) 函数体定位：用花括号配平取函数体行范围。
_LEGACY_KEY_FUNC = re.compile(r"\bfunc\s+legacyKey\s*\(")


def _raw_line(raw_lines: list[str], line: int) -> str:
    return raw_lines[line - 1] if 0 <= line - 1 < len(raw_lines) else ""


def _comment_tail(raw_line: str) -> str:
    """取行内字符串之外的 `//` 注释尾巴：字符串里的 `// gate-g21-ok …` 不算逃逸。"""
    index = 0
    in_string = False
    length = len(raw_line)
    while index < length:
        char = raw_line[index]
        if in_string:
            if char == "\\" and index + 1 < length:
                index += 2
                continue
            if char == '"':
                in_string = False
            index += 1
            continue
        if char == '"':
            in_string = True
            index += 1
            continue
        if char == "/" and index + 1 < length and raw_line[index + 1] == "/":
            return raw_line[index:]
        index += 1
    return ""


def _escaped(raw_lines: list[str], line: int) -> bool:
    """同行 `// gate-g21-ok` 且后面有理由才算逃逸；只写标记不写理由、字符串里的同形文本都不算。"""
    match = ESCAPE.search(_comment_tail(_raw_line(raw_lines, line)))
    return match is not None and bool(match.group(1).strip())


def _report(violations: list[Violation], raw_lines: list[str], rel: str, code: str,
            index: int, message: str) -> None:
    line = line_of(code, index)
    if _escaped(raw_lines, line):
        return
    violations.append(Violation(path=rel, line=line, rule=GATE_ID, message=message))


def _string_literals(raw: str):
    """产出 (起始行号, 字面量内容)：跳过注释，支持 `\\` 转义与 `\"\"\"`。

    口径同 G17/G18/G20：只看字符串字面量本身；raw string（`#"..."#`）与 `\\(...)` 插值里的
    表达式不细分（字面量出现在插值里时仍按字面量内容判）。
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


def _legacy_key_body_lines(rel: str, code: str) -> set[int]:
    """`SettingsPolicies.swift` 里 `func legacyKey(for:)` 函数体的行号集合（空集 = 无允许处）。"""
    if rel != SETTINGS_POLICIES_PATH:
        return set()
    match = _LEGACY_KEY_FUNC.search(code)
    if match is None:
        return set()
    open_brace = code.find("{", match.end())
    if open_brace < 0:
        return set()
    depth = 0
    for index in range(open_brace, len(code)):
        char = code[index]
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return set(range(line_of(code, open_brace), line_of(code, index) + 1))
    return set()


def _key_allowed(rel: str, token: str, line: int, legacy_lines: set[int]) -> bool:
    """键字面量的两处合法出现：JZNetwork 的协议字段 quality；legacyKey 表里的 16 个旧版键。"""
    if token == "quality" and rel.startswith(QUALITY_ALLOW_DIR):
        return True
    if token in LEGACY_KEY_ALLOW and rel == SETTINGS_POLICIES_PATH and line in legacy_lines:
        return True
    return False


def _scan_features(violations: list[Violation], raw_lines: list[str], rel: str,
                   code: str) -> None:
    """规则 ①②：JZFeatures 自持偏好 / 现场构造 SettingsStore。"""
    for match in _USE_USER_DEFAULTS.finditer(code):
        _report(violations, raw_lines, rel, code, match.start(),
                "JZFeatures 直接使用 `UserDefaults` —— 设置只许经 SettingsStore / SettingKey，"
                "Feature 层不得自存第二份偏好（FR-SET-013 / NFR-ARCH-013）；gate-g02-ok 不放行"
                "本闸，确需特例请在同一行标 // gate-g21-ok 并写理由")
    for match in _USE_APP_STORAGE.finditer(code):
        _report(violations, raw_lines, rel, code, match.start(),
                "JZFeatures 使用 `@AppStorage` 自持偏好 —— 设置只许经 SettingsStore / "
                "SettingKey，Feature 层不得自存第二份偏好（FR-SET-013 / NFR-ARCH-013）；"
                "gate-g02-ok 不放行本闸，确需特例请在同一行标 // gate-g21-ok 并写理由")
    for match in _SECOND_SETTINGS_STORE.finditer(code):
        ctor = "SettingsStore.init(" if re.search(r"\.\s*init", match.group(0)) else "SettingsStore("
        _report(violations, raw_lines, rel, code, match.start(),
                f"JZFeatures 现场构造 `{ctor}` —— 设置唯一实例只在 AppContainer 组合根构造"
                "一次，Feature 层只经 SettingsStore 模型读写（FR-SET-013 / NFR-ARCH-013）")


def _scan_string_literals(violations: list[Violation], raw_lines: list[str], rel: str,
                          raw: str, legacy_lines: set[int],
                          has_migration_paths: bool) -> None:
    """规则 ③④：设置文件路径字面量与设置键字面量只许来自唯一来源。"""
    for start_line, text in _string_literals(raw):
        if text == SETTINGS_FILE_LITERAL:
            if has_migration_paths or _escaped(raw_lines, start_line):
                continue
            violations.append(Violation(
                path=rel, line=start_line, rule=GATE_ID,
                message=("字符串字面量「Data/Settings.json」硬编码设置文件路径 —— 设置文件"
                         "路径只许来自 MigrationPaths.settings（声明 enum MigrationPaths 的"
                         "定义处，当前 MigrationModels.swift）（FR-SET-013 / NFR-ARCH-001）")))
            continue
        if text not in SETTING_KEY_LITERALS:
            continue
        if _key_allowed(rel, text, start_line, legacy_lines):
            continue
        if _escaped(raw_lines, start_line):
            continue
        hint = ""
        if text == "quality":
            hint = "；`quality` 只允许作为 JZNetwork 上游协议字段"
        elif text == "player.lyricFont":
            hint = "；这是 v3 私设键，legacyKey 表里也不许出现"
        violations.append(Violation(
            path=rel, line=start_line, rule=GATE_ID,
            message=(f"字符串字面量「{text}」硬编码设置键 —— 设置键只许来自 SettingKey / "
                     f"SettingsPolicies.legacyKey(for:) 映射表（legacyKey 之外不得出现旧版/"
                     f"私设键字面量）{hint}（FR-SET-013 / NFR-ARCH-013）")))


def scan(root: Path, _opts) -> ScanResult:
    files = iter_swift_files(root, SCOPE_GLOBS)
    violations: list[Violation] = []
    for path in files:
        raw = read_text(path)
        if not raw:
            continue
        rel = relative(root, path)
        in_features = FEATURES_DIR_MARK in ("/" + rel)
        raw_lines = raw.splitlines()
        code = strip_comments_and_strings(raw)

        if in_features:
            _scan_features(violations, raw_lines, rel, code)

        legacy_lines = _legacy_key_body_lines(rel, code)
        has_migration_paths = MIGRATION_PATHS_DECL.search(code) is not None
        _scan_string_literals(violations, raw_lines, rel, raw, legacy_lines,
                              has_migration_paths)

    violations.sort(key=lambda item: (item.path, item.line))
    return ScanResult(violations, f"扫描 {len(files)} 个 Swift 文件")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
