#!/usr/bin/env python3
"""G31 调参隔离门（P14「调参包先行」；C10；测试包 vs 正式包）。

抓什么：`JZ_UI_TUNING` 这个「测试包调参」开关必须只有一个入口（`JZMusicUI/Package.swift` 的
JZUI/JZFeatures 两个 target），且入口/读写盘/面板全部在 `#if JZ_UI_TUNING` 里；正式包前
删掉两个 `.define` 即自动关闭（不读 `ui-tuning.json`、不显示入口/面板）。

可执行口径：
  ① `ios-v3/Packages/JZMusicUI/Package.swift` 中 `.define("JZ_UI_TUNING")` 只能 0 个（正式态）
     或 2 个（测试包态），且 2 个分别落在 JZUI / JZFeatures 两个 target 的 swiftSettings；
  ② 其它 Package.swift / *.xcconfig / project.pbxproj / App 源码不得出现 `JZ_UI_TUNING`
     （开关不能扩散到 App target 或其它包）；
  ③ `PlayerTopBar.swift` 的 `player.tuning` 入口、`PlayerScreen.swift` 的 `PlayerTuningOverlay`
     面板必须在 `#if JZ_UI_TUNING` 块内；
  ④ `TuningStore.swift`：`isEnabled` 未定义时返回 false；`scheduleSave`/`saveNow`/`loadIfNeeded`
     的实现必须包在 `#if JZ_UI_TUNING` 里（正式态不读写盘）。
逃逸：违规同一行写 `// gate-g31-ok`（仅限确有必要的特例；当前不需要）。

用法：python tools/gates/g31_tuning_isolation.py --root <repo>
退出码 0 = 绿，1 = 红。
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

from gate_util import ScanResult, Violation, main_gate, read_text, relative

GATE_ID = "G31"
TITLE = "调参隔离门（JZ_UI_TUNING）"
FLAG = "JZ_UI_TUNING"
ESCAPE = re.compile(r"//\s*gate-g31-ok")

PKG = "ios-v3/Packages/JZMusicUI/Package.swift"
TOPBAR = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Player/PlayerTopBar.swift"
PLAYER = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Player/PlayerScreen.swift"
STORE = "ios-v3/Packages/JZMusicUI/Sources/JZUI/TuningStore.swift"
PBXPROJ = "ios-v3/JZMusicHelper.xcodeproj/project.pbxproj"
VERSION = "ios-v3/App/Version.xcconfig"
APP_DIR = "ios-v3/App"


def _strip_comments(text: str) -> str:
    """去掉 // 与 /* */ 注释，保留字符串字面量（标识符就是字符串）。"""
    return re.sub(r"//[^\n]*|/\*.*?\*/", "", text, flags=re.S)


def _flag_spans(text: str, flag: str = FLAG) -> list[tuple[int, int]]:
    """返回 `#if <flag>` 覆盖的行区间（含 #if 到 #else/#endif 之前；嵌套安全）。"""
    lines = text.splitlines()
    stack: list[dict] = []
    spans: list[tuple[int, int]] = []
    for i, line in enumerate(lines):
        s = line.strip()
        if s.startswith("#if "):
            stack.append({"cond": s[4:].strip(), "start": i, "else": None})
        elif s.startswith("#else"):
            if stack:
                stack[-1]["else"] = i
        elif s.startswith("#endif"):
            if stack:
                top = stack.pop()
                if top["cond"] == flag:
                    end = top["else"] if top["else"] is not None else i
                    spans.append((top["start"], end))
    return spans


def _inside_spans(text: str, token: str, spans: list[tuple[int, int]]) -> tuple[int, int]:
    lines = text.splitlines()
    inside = 0
    total = 0
    for i, line in enumerate(lines):
        count = line.count(token)
        if count == 0:
            continue
        total += count
        if any(start <= i < end for start, end in spans):
            inside += count
    return inside, total


def _bad(v: list[Violation], path: str, message: str, line: int = 1) -> None:
    v.append(Violation(path=path, line=line, rule=GATE_ID, message=message))


def _function_body(text: str, name: str) -> str | None:
    """按花括号配对取函数体（支持体内嵌套闭包/guard）；找不到返回 None。"""
    m = re.search(r"func\s+" + re.escape(name) + r"\s*\([^)]*\)[^{]*\{", text)
    if not m:
        return None
    i = m.end()
    depth = 1
    while i < len(text) and depth > 0:
        ch = text[i]
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
        i += 1
    if depth != 0:
        return None
    return text[m.end():i - 1]


def _check_flag_scope(root: Path, v: list[Violation]) -> bool:
    """检查开关只在 JZMusicUI 的两个 target；返回是否为测试包态（2 个 define）。"""
    pkg_path = root / PKG
    if not pkg_path.is_file():
        _bad(v, PKG, "缺少 JZMusicUI/Package.swift")
        return False
    pkg = _strip_comments(read_text(pkg_path) or "")
    defines = re.findall(r'\.define\("' + FLAG + r'"\)', pkg)
    if len(defines) not in (0, 2):
        _bad(v, PKG, f'.define("{FLAG}") 只能 0（正式）或 2（测试包：JZUI/JZFeatures），实际 {len(defines)} 个')
    if len(defines) == 2:
        for target in ("JZUI", "JZFeatures"):
            pat = re.compile(r'target\(name:\s*"' + target + r'"[^\n]*?(?:\n[^\n]*?){0,12}?'
                             r'\.define\("' + FLAG + r'"\)', re.S)
            if not pat.search(pkg):
                _bad(v, PKG, f'{target} target 缺 `.define("{FLAG}")`（测试包必须显式开在两个 UI target）')

    # 开关不得扩散到其它清单/配置/App 源码
    for path in sorted((root / "ios-v3/Packages").glob("*/Package.swift")):
        rel = relative(root, path)
        if rel == PKG:
            continue
        if FLAG in _strip_comments(read_text(path) or ""):
            _bad(v, rel, f"其它 Swift 包不得定义/引用 {FLAG}（只允许 JZMusicUI 两个 UI target）")
    for path in sorted((root / "ios-v3").rglob("*.xcconfig")):
        rel = relative(root, path)
        if FLAG in (read_text(path) or ""):
            _bad(v, rel, f"xcconfig 不得设置 {FLAG}（开关只由 Package.swift 的测试包 define 控制）")
    pbx_path = root / PBXPROJ
    if pbx_path.is_file() and FLAG in (read_text(pbx_path) or ""):
        _bad(v, PBXPROJ, f"pbxproj 不得设置 {FLAG}（App target 不应感知调参开关）")
    app_dir = root / APP_DIR
    if app_dir.is_dir():
        for path in sorted(app_dir.rglob("*.swift")):
            if FLAG in _strip_comments(read_text(path) or ""):
                _bad(v, relative(root, path), f"App 源码不得引用 {FLAG}（正式包不编译调参）")
    return len(defines) == 2


def _check_guarded_entry(root: Path, v: list[Violation], rel: str, token: str, what: str) -> None:
    path = root / rel
    if not path.is_file():
        _bad(v, rel, f"缺少文件（{what}）")
        return
    text = _strip_comments(read_text(path) or "")
    spans = _flag_spans(text)
    if not spans:
        _bad(v, rel, f"{what} 必须包在 `#if {FLAG}` 里")
        return
    inside, total = _inside_spans(text, token, spans)
    if total == 0:
        _bad(v, rel, f"找不到 {token}（{what} 的入口/面板）")
    elif inside != total:
        _bad(v, rel, f"{token} 有 {total - inside} 处在 `#if {FLAG}` 之外（正式包会漏出 {what}）")


def _check_store(root: Path, v: list[Violation]) -> None:
    path = root / STORE
    if not path.is_file():
        _bad(v, STORE, "缺少 TuningStore.swift")
        return
    text = _strip_comments(read_text(path) or "")
    spans = _flag_spans(text)
    if len(spans) < 4:
        _bad(v, STORE, f"`#if {FLAG}` 块不足 4 处（isEnabled/scheduleSave/saveNow/loadIfNeeded 都要隔离），实际 {len(spans)}")
    # isEnabled 未定义时必须 false
    pat = re.compile(r"static\s+var\s+isEnabled\s*:\s*Bool\s*\{(?P<body>.*?)\n\s*\}", re.S)
    m = pat.search(text)
    if not m:
        _bad(v, STORE, "找不到 `static var isEnabled: Bool`（正式态判定入口）")
    else:
        body = m.group("body")
        if not re.search(r"#if\s+" + FLAG + r"\b", body) or not re.search(r"#else\b", body) \
                or not re.search(r"return\s+false\b", body) or not re.search(r"return\s+true\b", body):
            _bad(v, STORE, f"isEnabled 必须是 `#if {FLAG} return true #else return false #endif`（正式态恒关）")
    # 读写盘函数必须整体包在 flag 里（函数体开头就是 #if）
    for fn, need in (("scheduleSave", "Task"), ("saveNow", "persistence"), ("loadIfNeeded", "loadTuningData")):
        body = _function_body(text, fn)
        if body is None:
            _bad(v, STORE, f"找不到 {fn}()（调参读写盘）")
            continue
        if not re.search(r"#if\s+" + FLAG + r"\b", body):
            _bad(v, STORE, f"{fn}() 的实现必须整体包在 `#if {FLAG}` 里（正式包不读写盘）")
        if need not in body:
            _bad(v, STORE, f"{fn}() 里找不到 {need}（实现变了？请核对隔离门）")


def scan(root: Path, _opts) -> ScanResult:
    violations: list[Violation] = []
    test_build = _check_flag_scope(root, violations)
    _check_guarded_entry(root, violations, TOPBAR, "player.tuning", "调参入口")
    _check_guarded_entry(root, violations, PLAYER, "PlayerTuningOverlay", "调参面板")
    _check_store(root, violations)
    state = "测试包态（2 处 define；正式包前移除）" if test_build else "正式态（0 处 define）"
    return ScanResult(violations, f"调参开关：{state}")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
