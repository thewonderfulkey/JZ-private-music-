#!/usr/bin/env python3
"""G22 发现第二源（FR-HOME-003 / FR-HOME-005 / FR-HOME-014；NFR-ARCH-001 / NFR-ARCH-005；v3-M6 S1；架构 §4.3 / §4.5 / §11.4）。

抓什么：发现页长出第二份真值源 / 第二套判定 / 假数据兜底 —— 旧版「视图自持发现缓存、
网络适配器顺手读写缓存、Home 自写显隐/空/失败判定、酷我热歌失败用种子词兜底、猜你喜欢 /
DiscoverCatalog 写死、demo 夹具与环境变量渗进产品层」的病根。
为什么编译器管不了：`DiscoverCache(...)`、`DiscoverPolicies.rule(for:)`、`display == .hidden`、
`items.isEmpty`、`hotSeedWords`、`ProcessInfo.processInfo.environment["JZ_DISCOVER_FAIL"]` 全是
合法 Swift，编译结果和正确写法一模一样；编译器不问「发现缓存有几个读写口、显隐/空/失败由谁判、
失败时会不会偷偷造内容、demo 开关会不会进 Release」。结构解是缓存只在 JZDomain 引擎经注入端口
（`DiscoverCacheBacking`）读写、JZPlatform 是唯一 live 实现、显隐策略唯一在 `DiscoverPolicies` /
`DiscoverDisplayPolicy`（JZCore）、失败走失败行/隐藏而不造假（v3-M6 S1，§2.1/§2.3/§2.8），
本闸兜文本级残余（§11.4）。

可执行口径（规则 R1–R4 判去注释、去字符串后的代码；R5 判去注释后的代码 + 字符串字面量）：
  R1 `JZFeatures/**` 出现 `DiscoverCache` / `DiscoverCacheLive` / `DiscoverCacheBacking` /
     `DiscoverCacheEnvelope` / `DiscoverCacheKey` / `DiscoverCacheCodec`（整词）→ 红：发现缓存
     只许 Domain 引擎经注入端口读写，Feature 只读模型（`DiscoverFeedEngine` / repository 投影）。
     `DiscoverCacheCodec` 是实际落盘的缓存编解码入口（`JZDomain/Discover/DiscoverCache.swift`）：
     约定的 5 个 token 不含它，但 Feature/Network 一旦引用就能绕过读写端口，故一并纳入；
     `DiscoverCacheLocation` 只是路径常量（不读写缓存），不纳入。
  R2 `JZNetwork/**` 出现同一组 6 个 token（整词）→ 红：网络适配器只取数，不读写发现缓存。
  R3 `JZFeatures/Discover/Home/**` 出现 `DiscoverDisplayPolicy` / `DiscoverPolicies` /
     `DiscoverSectionRule` / `DiscoverSectionRuntime` / `DiscoverSectionState`（整词）或
     `.hidden` / `.stale` / `.failed` / `isEmpty` → 红：Home 只渲染 `DiscoverSectionDisplay`
     （`.skeleton` / `.content` / `.failure`；隐藏块已由引擎 `visibleSections` 过滤），显隐/空/
     失败判定唯一在 JZCore 策略表（FR-HOME-002 / FR-HOME-014）。
  R4 `JZDomain/Discover/**`、`JZNetwork/Discover/**`、`JZFeatures/Discover/**` 出现
     `hotSeedWords` / `DiscoverCatalog` / `guessKeywords` / `guessSignature`（按词根前缀/子串，
     `DiscoverCatalogEntry`、`hotSeedWordsV2` 等变体也红）→ 红：不继承酷我热歌种子词兜底 /
     猜你喜欢 / 内置目录；失败就失败行+重试，绝不拿假列表冒充（FR-HOME-003）。
  R5 `ios-v3/Packages/*/Sources/**`（全部产品包：JZCore/JZDomain/JZNetwork/JZPlatform/JZAudio/
     JZUI/JZFeatures）出现 `DemoDiscover*`、`JZ_DISCOVER_*`、`JZ_DEMO*` → 红：测试夹具 / 调试
     环境变量只许放 `ios-v3/App` 与 `ios-v3/UITests`（Release 不认，`#if DEBUG` 也不放行产品层）。
     `JZ_DEMO` 只查 Packages Sources，不查 App（既有 `App/AppContainer.swift`、`App/DemoDiscover.swift`
     与 UITests 合法；`DemoPorts` / `DemoLyrics` 等既有 JZAudio 标识符不命中）。R5 同时判代码
     标识符与字符串字面量（环境变量名在 Swift 里就是字符串，如 `environment["JZ_DISCOVER_FAIL"]`）；
     `DemoDiscover` / `JZ_DISCOVER_` / `JZ_DEMO` 按词根前缀/子串判（覆盖 `DemoDiscoverServing`、
     `LegacyDemoDiscover` 等夹具类型）。

允许（不红）：
  - `JZDomain/Discover/**` 的缓存实现（`DiscoverCache` / `DiscoverCacheEnvelope` /
    `DiscoverCacheKey` / `DiscoverCacheCodec` / `DiscoverCacheBacking`）与
    `JZPlatform/DiscoverCacheLive.swift`（唯一 live 实现）；`App` 组合根构造缓存；
  - `JZCore/Policies/DiscoverPolicies.swift` 的策略表（`DiscoverPolicies` /
    `DiscoverDisplayPolicy` / `DiscoverSectionRule` / `DiscoverSectionRuntime` /
    `DiscoverSectionState` / `.hidden` / `.stale` / `.failed` / `isEmpty`）；
  - `JZFeatures/Discover/Detail/**`、`JZFeatures/Discover/Shared/**` 与 JZUI 里的
    `.hidden` / `.stale` / `.failed` / `isEmpty` 与策略表使用；Home 里的 `.skeleton` /
    `.content` / `.failure` 与 `DiscoverSectionDisplay`；
  - `ios-v3/App/**`（`AppContainer.swift`、`DemoDiscover.swift`）、`ios-v3/UITests/**`、
    `**/Tests/**` 的 `DemoDiscover*` / `JZ_DISCOVER_*` / `JZ_DEMO*`；
  - R1–R4 的注释与字符串里的同形词不红；R5 注释里的同形词不红，字符串按 R5 专判（红）。

逃逸：违规同一行写 `// gate-g22-ok`，标记后**必须写理由**（如 `// gate-g22-ok 验收探针，S2 收口删除`）；
必须与违规同一行（写上一行不算），只写标记不写理由不算，写在字符串 / 多行字符串 / 块注释里的
同形文本不算注释逃逸，其它闸的逃逸标记（`gate-g02-ok` 等）不放行 G22。

不查什么（已知限制）：
  - 多行/别名绕过：把类型或策略表先赋给别名再调用、字符串拼接出的环境变量名
    （`"JZ_DISCOVER_" + "FAIL"`）、`let x = DiscoverCache` 之后另行使用等抓不到；
  - R1/R2 只认列出的 6 个整词：新造名字（`DiscoverCacheStore`、`DiscoverCacheReader`、
    `MyDiscoverCache`）不在此列，抓不到；`DiscoverCacheLocation` 是路径常量、不在规则内
    （结构解仍是缓存只在 Domain/Platform 存在）；
  - R3 只扫 `JZFeatures/Discover/Home/**`：`JZFeatures/Discover/Detail/**`、`JZFeatures/Discover/Shared/**`
    与 JZUI 可正常使用 `.hidden` / `.stale` / `.failed` / `isEmpty` 与策略表类型；Home 里
    SwiftUI 视图修饰器 `.hidden()` 也会被 `.hidden` 规则命中（发现 Home 不需要它；确需时同行
    逃逸并写理由）；`DiscoverSectionDisplay` 本身与 `.skeleton` / `.content` / `.failure` 不抓；
  - R4 只扫三个 Discover 目录；JZCore 的策略表（`DiscoverPolicies` 等）不受限制；R4 按词根
    前缀/子串判（`DiscoverCatalogEntry` 等变体也红），但把 `DiscoverCatalog` 改成不含该子串的
    新名字（如 `BakedPickList`）抓不到；
  - R5 只扫 `ios-v3/Packages/*/Sources/**`：`ios-v3/App`（含 `AppContainer.swift`、
    `DemoDiscover.swift`）与 `ios-v3/UITests`、`**/Tests/**` 不扫；只认 `DemoDiscover` 前缀，
    不误伤 `DemoPorts` / `DemoLyrics` / `DemoDownload` 等既有 Demo 命名；
  - R1–R4 判去注释、去字符串后的代码：注释与字符串里写同样词不误伤；`\\(...)` 插值里的
    表达式会被 `gate_util` 扫描器按字符串内容去掉，R1–R4 抓不到（R5 的字符串规则能看到插值
    文本）；raw string（`#"..."#`）与正则字面量不做完整 Swift 词法（同 gate_util 口径）；
  - 闸只认文本，不区分 `#if DEBUG` / Release 分支（R5 因此专门禁产品层出现 demo 夹具，
    即使包在 `#if DEBUG` 里也红，需同行逃逸并写理由）。

用法：python tools/gates/g22_discover_second_source.py --root <repo>
退出码 0 = 绿，1 = 红，2 = 闸无法执行（`--root` 不存在等）。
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

GATE_ID = "G22"
TITLE = "发现第二源"
# 逃逸标记必须与违规同一行，且标记后要写理由（空理由不算逃逸）。
ESCAPE = re.compile(r"//\s*gate-g22-ok(?![A-Za-z0-9_-])(.*)$")

SCOPE_GLOBS = ("ios-v3/Packages/*/Sources", "ios-v3/App")

FEATURES_DIR_MARK = "/Sources/JZFeatures/"
NETWORK_DIR_MARK = "/Sources/JZNetwork/"
DISCOVER_HOME_DIR_MARK = "/Sources/JZFeatures/Discover/Home/"
DISCOVER_DIR_MARKS = (
    "/Sources/JZDomain/Discover/",
    "/Sources/JZNetwork/Discover/",
    "/Sources/JZFeatures/Discover/",
)
PACKAGES_SOURCES_PREFIX = "ios-v3/Packages/"

# R1/R2 发现缓存 token：整词匹配（`DiscoverCache` 不会命中 `DiscoverCacheKey` 内部）。
# 约定 5 个 + 实际落盘的编解码入口 `DiscoverCacheCodec`（见 docstring 说明）。
CACHE_TOKENS = (
    "DiscoverCacheLive",
    "DiscoverCacheBacking",
    "DiscoverCacheEnvelope",
    "DiscoverCacheKey",
    "DiscoverCacheCodec",
    "DiscoverCache",
)
_USE_DISCOVER_CACHE = re.compile(r"\b(?:" + "|".join(CACHE_TOKENS) + r")\b")

# R3 Home 层禁用的策略/判定 token。
HOME_POLICY_TOKENS = (
    "DiscoverDisplayPolicy",
    "DiscoverPolicies",
    "DiscoverSectionRule",
    "DiscoverSectionRuntime",
    "DiscoverSectionState",
)
_HOME_POLICY_TOKEN = re.compile(r"\b(?:" + "|".join(HOME_POLICY_TOKENS) + r")\b")
_HOME_STATE_CASE = re.compile(r"\.(?:hidden|stale|failed)\b")
_HOME_IS_EMPTY = re.compile(r"\bisEmpty\b")

# R4 禁继承的旧版发现兜底/猜你喜欢/内置目录：按前缀/子串判（`DiscoverCatalogEntry`、
# `hotSeedWordsV2`、`LegacyDiscoverCatalog` 等变体也红；`Discover` 目录里不该出现这些词根）。
LEGACY_DISCOVER_TOKENS = (
    "hotSeedWords",
    "DiscoverCatalog",
    "guessKeywords",
    "guessSignature",
)
_LEGACY_DISCOVER_TOKEN = re.compile(
    r"(?:" + "|".join(LEGACY_DISCOVER_TOKENS) + r")[A-Za-z0-9_]*")

# R5 产品层禁止出现的 demo 夹具/环境变量：按前缀/子串判（`DemoDiscoverServing`、
# `LegacyDemoDiscover`、`JZ_DISCOVER_FAIL_ONCE`、`JZ_DEMO` 都命中；`DemoPorts` / `DemoLyrics`
# 不命中，因为词根是 `DemoDiscover`）。
_DEMO_TOKEN = re.compile(
    r"(?:DemoDiscover|JZ_DISCOVER_|JZ_DEMO)[A-Za-z0-9_]*")


def _comment_tails(raw: str) -> list[str]:
    """逐行提取真正的 `//` 注释尾巴（字符串、多行字符串与块注释里的同形文本都不算）。

    比 G21 的逐行 `_comment_tail` 多看一层跨行状态：`\"\"\"...\"\"\"` 多行字符串与
    `/* ... */` 块注释里的 `// gate-g22-ok 理由` 不算注释逃逸。
    """
    tails = [""] * len(raw.splitlines())
    length = len(raw)
    index = 0
    line = 1
    state = "code"  # code / block / string / multiline
    depth = 0
    while index < length:
        char = raw[index]
        if state == "code":
            if char == "/" and index + 1 < length and raw[index + 1] == "/":
                end = raw.find("\n", index)
                end = length if end < 0 else end
                if 1 <= line <= len(tails):
                    tails[line - 1] = raw[index:end]
                index = end
                continue
            if char == "/" and index + 1 < length and raw[index + 1] == "*":
                state, depth = "block", 1
                index += 2
                continue
            if char == '"':
                if raw.startswith('"""', index):
                    state = "multiline"
                    index += 3
                    continue
                state = "string"
                index += 1
                continue
            if char == "\n":
                line += 1
            index += 1
            continue
        if state == "block":
            if char == "/" and index + 1 < length and raw[index + 1] == "*":
                depth += 1
                index += 2
                continue
            if char == "*" and index + 1 < length and raw[index + 1] == "/":
                depth -= 1
                index += 2
                if depth == 0:
                    state = "code"
                continue
            if char == "\n":
                line += 1
            index += 1
            continue
        if state == "multiline":
            if char == "\\" and index + 1 < length:
                if raw[index + 1] == "\n":
                    line += 1
                index += 2
                continue
            if raw.startswith('"""', index):
                state = "code"
                index += 3
                continue
            if char == "\n":
                line += 1
            index += 1
            continue
        # state == "string"
        if char == "\\" and index + 1 < length:
            if raw[index + 1] == "\n":
                line += 1
            index += 2
            continue
        if char == '"':
            state = "code"
            index += 1
            continue
        if char == "\n":
            # 未闭合的单行字符串：别吞掉后面所有行（同 strip_comments_and_strings 口径）
            state = "code"
            line += 1
            index += 1
            continue
        index += 1
    return tails


def _escaped(comment_tails: list[str], line: int) -> bool:
    """同行 `// gate-g22-ok` 且后面有理由才算逃逸；只写标记不写理由、字符串里的同形文本都不算。"""
    tail = comment_tails[line - 1] if 0 <= line - 1 < len(comment_tails) else ""
    match = ESCAPE.search(tail)
    return match is not None and bool(match.group(1).strip())


def _report(violations: list[Violation], comment_tails: list[str], rel: str, code: str,
            index: int, message: str) -> None:
    line = line_of(code, index)
    if _escaped(comment_tails, line):
        return
    violations.append(Violation(path=rel, line=line, rule=GATE_ID, message=message))


def _string_literals(raw: str):
    """产出 (起始行号, 字面量内容)：跳过注释，支持 `\\` 转义与 `\"\"\"`。

    口径同 G17/G18/G20/G21：只看字符串字面量本身；raw string（`#"..."#`）与 `\\(...)`
    插值里的表达式不细分（R5 的 token 出现在插值文本里时仍按字符串内容判）。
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


def _scan_cache_tokens(violations: list[Violation], comment_tails: list[str], rel: str,
                       code: str, where: str) -> None:
    """规则 R1/R2：JZFeatures 或 JZNetwork 碰发现缓存类型。"""
    for match in _USE_DISCOVER_CACHE.finditer(code):
        token = match.group(0)
        if where == "features":
            message = (
                f"JZFeatures 出现 `{token}` —— 发现缓存只许 JZDomain 引擎经注入端口读写，"
                "Feature 只读模型（`DiscoverFeedEngine` / repository 投影），不得自持缓存类型"
                "（FR-HOME-005 / FR-HOME-014 / NFR-ARCH-001）；确需特例请在同一行标 "
                "// gate-g22-ok 并写理由")
        else:
            message = (
                f"JZNetwork 出现 `{token}` —— 网络适配器只取数，不读写发现缓存"
                "（FR-HOME-005 / NFR-ARCH-001）；确需特例请在同一行标 // gate-g22-ok 并写理由")
        _report(violations, comment_tails, rel, code, match.start(), message)


def _scan_home_policy(violations: list[Violation], comment_tails: list[str], rel: str,
                      code: str) -> None:
    """规则 R3：Home 层自写显隐/空/失败判定或调用策略表。"""
    for match in _HOME_POLICY_TOKEN.finditer(code):
        token = match.group(0)
        _report(violations, comment_tails, rel, code, match.start(),
                (f"Home 层出现 `{token}` —— 显隐/空/失败判定唯一在 JZCore 策略表"
                 "（DiscoverDisplayPolicy / DiscoverPolicies），Home 只渲染 "
                 "DiscoverSectionDisplay（.skeleton/.content/.failure），不得自判"
                 "（FR-HOME-002 / FR-HOME-014）；确需特例请在同一行标 // gate-g22-ok 并写理由"))
    for match in _HOME_STATE_CASE.finditer(code):
        token = match.group(0)
        _report(violations, comment_tails, rel, code, match.start(),
                (f"Home 层出现 `{token}` 判定 —— 隐藏/旧内容/失败由 JZCore 策略表统一映射为 "
                 "DiscoverSectionDisplay（Home 用 visibleSections，只渲染 .skeleton/.content/"
                 ".failure），不得自判（FR-HOME-002 / FR-HOME-014）；确需特例请在同一行标 "
                 "// gate-g22-ok 并写理由"))
    for match in _HOME_IS_EMPTY.finditer(code):
        _report(violations, comment_tails, rel, code, match.start(),
                ("Home 层出现 `isEmpty` 判定 —— 空/失败由 JZCore 策略表（DiscoverDisplayPolicy）"
                 "统一决定，Home 只渲染 DiscoverSectionDisplay（FR-HOME-002 / FR-HOME-014）；"
                 "确需特例请在同一行标 // gate-g22-ok 并写理由"))


def _scan_legacy_discover(violations: list[Violation], comment_tails: list[str], rel: str,
                          code: str) -> None:
    """规则 R4：发现代码继承旧版种子词兜底 / 猜你喜欢 / 内置目录。"""
    for match in _LEGACY_DISCOVER_TOKEN.finditer(code):
        token = match.group(0)
        _report(violations, comment_tails, rel, code, match.start(),
                (f"发现代码出现 `{token}` —— 不继承旧版种子词兜底/猜你喜欢/内置目录"
                 "（DiscoverCatalog），失败走失败行+重试、绝不造内容（FR-HOME-003）；"
                 "确需特例请在同一行标 // gate-g22-ok 并写理由"))


def _demo_message(token: str) -> str:
    return (f"Packages 产品层出现 `{token}` —— 测试夹具 / 调试环境变量只许放 ios-v3/App 与 "
            "ios-v3/UITests（Release 不认，`#if DEBUG` 也不放行产品层），不得进入 "
            "JZCore/JZDomain/JZNetwork/JZPlatform/JZAudio/JZUI/JZFeatures（FR-HOME-003 / "
            "NFR-ARCH-001）；确需特例请在同一行标 // gate-g22-ok 并写理由")


def _scan_demo_tokens(violations: list[Violation], comment_tails: list[str], rel: str,
                      raw: str, code: str) -> None:
    """规则 R5：全部产品包 Sources 里的 demo 夹具 / 环境变量（代码 + 字符串字面量）。"""
    for match in _DEMO_TOKEN.finditer(code):
        _report(violations, comment_tails, rel, code, match.start(),
                _demo_message(match.group(0)))
    for start_line, text in _string_literals(raw):
        for match in _DEMO_TOKEN.finditer(text):
            line = start_line + text.count("\n", 0, match.start())
            if _escaped(comment_tails, line):
                continue
            violations.append(Violation(
                path=rel, line=line, rule=GATE_ID,
                message=_demo_message(match.group(0))))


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
        in_network = NETWORK_DIR_MARK in posix
        in_home = DISCOVER_HOME_DIR_MARK in posix
        in_discover = any(mark in posix for mark in DISCOVER_DIR_MARKS)
        in_packages = rel.startswith(PACKAGES_SOURCES_PREFIX)
        comment_tails = _comment_tails(raw)
        code = strip_comments_and_strings(raw)

        if in_features:
            _scan_cache_tokens(violations, comment_tails, rel, code, "features")
        if in_network:
            _scan_cache_tokens(violations, comment_tails, rel, code, "network")
        if in_home:
            _scan_home_policy(violations, comment_tails, rel, code)
        if in_discover:
            _scan_legacy_discover(violations, comment_tails, rel, code)
        if in_packages:
            _scan_demo_tokens(violations, comment_tails, rel, raw, code)

    violations.sort(key=lambda item: (item.path, item.line))
    return ScanResult(violations, f"扫描 {len(files)} 个 Swift 文件")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
