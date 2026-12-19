#!/usr/bin/env python3
"""G29 导出诊断约束（FR-MULTI-004 / FR-DATA-007 / FR-MULTI-002；NFR-ARCH-001/005；v3-M8 S1；计划 §4）。

抓什么：一键导出诊断（`diagnostics-<UTC>.json`）这条链上「诊断读数出圈、builder 不纯、
上限/目录/前缀第二套、与收藏导出混写、入口/旧按钮乱位、把诊断冒充备份」：
  - R1 `// diagnostics-read-ok` 只许出现在 `JZFeatures/Settings/PlaybackDiagnosticsModel.swift`
    （播放诊断页只展示）与 `JZDomain/Settings/DiagnosticsExporter.swift`（导出诊断只写入文件），
    必须是同行 `//` 行注释**开头**、必须与读取调用同一行、同行注释里必须写用途词（「只写入文件 /
    只展示 / 不进业务分支 / 不参与判断」类）；其它文件出现 marker、写在上一行、无用途词都红；
    藏在块注释/字符串/注释中段里的 `// diagnostics-read-ok` 若同行有读取调用也红（G10 的 raw
    正则会把它们误当 escape）；只在纯文档注释/字符串里「提及」marker 且同行没有读取调用不算读点；
  - R2 `DiagnosticsExportBuilder*.swift` 纯：不得出现 `FileManager|FileStore|URLSession|UserDefaults|
    DiagnosticsReading|recentEntries|Date()|Date.init|UUID()|try?`（去注释/字符串后判）；允许
    `Foundation`/`JSONEncoder`/`ISO8601DateFormatter` 与 `Date` 类型标注；
  - R3 上限/目录/前缀单一源：`DiagnosticsExport*`（Models/Builder/Exporter）不得写死
    `5_000_000`、`5 * 1024 * 1024`、`"诊断"` / `"诊断/"`、`"diagnostics-"` 文件名前缀/文件名
    （`favorites-` 与 `Data/` 归 R4）；
    Builder 必须引 `ExportPolicies.maxDiagnosticsBytes`，Exporter 必须引 `ExportPolicies.directory`
    与 `ExportPolicies.diagnosticsFileName`（或 `diagnosticsPrefix`）；`ExportPolicies.swift` 必须定义
    `directory == "诊断"`、`diagnosticsPrefix == "diagnostics-"`、`favoritesPrefix == "favorites-"`、
    `favoritesPrefix != diagnosticsPrefix`、`maxDiagnosticsBytes == 5_000_000`，且
    `diagnosticsFileName(at:)` 引用 `diagnosticsPrefix`；
  - R4 导出入口/旧按钮/不混收藏：`exportDiagnostics(` 声明只许 `DiagnosticsExportModels.swift`
    （协议）/`DiagnosticsExporter.swift`（实现）/`SettingsModel.swift`（定义），调用只许
    `SettingsModel.swift`/`AboutScreen.swift`；`about.exportDiagnostics` 标识只在 `AboutScreen.swift`
    （且 `about.exportDiagnostics` 与 `about.exportDiagnostics.result` 两个标识都在）；
    `settings.exportFavorites` 与 `settings.exportNote` 保持存在 `SettingsSectionStorage.swift`
    且不在别处；`DiagnosticsExport*` 不得出现 `favorites-`/`FavoritesExporter`/
    `MigrationPaths.newFile(for: .favorites)` 或 `"Data/..."` 写入路径、不得 `"诊断备份"` 误导文案
    （「不做备份同步」是允许的留存句，不误伤）。

为什么编译器管不了：`reader.recentEntries(limit:)` 放哪一行、builder 里 `Date()`/`FileManager`、
`"diagnostics-" + stamp` 手拼文件名、`DiagnosticsExporter` 顺手读收藏文件、AboutScreen 再写一个
导出按钮、文案写「诊断备份」——全是合法 Swift，编译结果和正确写法一模一样；编译器不问「谁在读诊断、
builder 纯不纯、上限/目录/前缀有几份、导出与收藏有没有混、用户看到的到底是不是备份」。

结构解（M8-S1 计划 §0.1 K9–K11、§2.2、§4 G29）：
  - 唯一诊断读点 = `DiagnosticsExporter` 一行（`recentEntries(limit: ExportPolicies.maxDiagnosticsLogEntries)`）
    + 既有的 `PlaybackDiagnosticsModel` 展示行；G10 要 marker，G29 把 marker 钉在这两个文件、
    同行、有用途词；
  - 纯 builder（`JZDomain/Settings/DiagnosticsExportBuilder.swift`）：只映射 + `JSONEncoder`，
    时间由 exporter 注入，超限裁剪到 `< ExportPolicies.maxDiagnosticsBytes`，无 IO/无 `Date()`/无 `try?`；
  - 上限/目录/前缀只在 `JZCore/Policies/ExportPolicies.swift`（`maxDiagnosticsBytes=5_000_000`、
    `directory="诊断"`、`diagnosticsPrefix="diagnostics-"`、`favoritesPrefix="favorites-"` 且互异、
    `diagnosticsFileName(at:)` 用 `diagnosticsPrefix`）；
  - 写路径 `ExportPolicies.directory + "/" + ExportPolicies.diagnosticsFileName(at:)`（只允许 `"/"`）；
    收藏摘要由注入的 `favorites` 闭包提供，exporter 不读收藏源/不写 `Data/`、不用 `favorites-`；
  - 关于页是诊断导出主入口（`about.exportDiagnostics` + `.result`），设置存储组旧按钮
    `settings.exportFavorites`/`settings.exportNote` 保持原处（K10）；文案「不做备份同步」≠「诊断备份」。

可执行口径：扫描 `ios-v3/Packages/*/Sources/**/*.swift`、`ios-v3/App/**/*.swift`；Tests/UITests 不扫。
R1 用真实 `//` 注释尾（`comment_tails`）判 marker；R2/R3(数字/引用)/R4(`exportDiagnostics(` 声明/调用、
`FavoritesExporter`、`MigrationPaths.newFile`) 判去注释去字符串代码；R3(字符串前缀/目录)、R4(标识/
`favorites-`/`Data/`/误导文案) 读字符串字面量（注释跳过）；R1 的「是否与读取调用同一行」看同行代码。
下列任一命中即红：

  R1（诊断读只点）：
     - `// diagnostics-read-ok` 作为行注释开头出现在两个允许文件之外 → 红；非允许文件里把
       `// diagnostics-read-ok` 藏在块注释/字符串/注释中段且同行有读调用 → 红（G10 可能误认）；
     - 允许文件里：marker 不在同行 `//` 行注释开头（块注释/字符串/注释中段）且同行有读调用 → 红；
       marker 行代码没有诊断读调用（`.recent(`/`.recentEntries(`/`.export(`/`.read(`/`.entries(`）→ 红
       （写上一行不算）；marker 后同行注释缺用途词 → 红；
  R2（builder 纯）：
     - `DiagnosticsExportBuilder*.swift` 出现 `FileManager|FileStore|URLSession|UserDefaults|
       DiagnosticsReading|recentEntries`、`Date()`/`Date.init`、`UUID()`/`UUID.init()`、`try?` → 红；
  R3（上限/目录/前缀单一源）：
     - `DiagnosticsExport*` 代码出现 `5_000_000` 或 `5 * 1024 * 1024` → 红；字符串出现 `"诊断"`/
       含 `诊断/` 的路径、`diagnostics-` 文件名前缀/文件名（`"diagnostics-"`、`"diagnostics-\\(…)"`、
       `"diagnostics-<数字>…"`、`"diagnostics-…json"`；`"diagnostics-too-large"`/`"diagnostics-export"`
       这类错误 token 不算）→ 红；
     - `DiagnosticsExportBuilder.swift` 缺 `ExportPolicies.maxDiagnosticsBytes` → 红；
       `DiagnosticsExporter.swift` 缺 `ExportPolicies.directory` 或缺
       `ExportPolicies.diagnosticsFileName`/`diagnosticsPrefix` → 红；
     - `ExportPolicies.swift` 缺/写错 `directory`、`diagnosticsPrefix`、`favoritesPrefix`、
       `maxDiagnosticsBytes`，或 `favoritesPrefix == diagnosticsPrefix`，或缺
       `diagnosticsFileName(at:)`/其未引用 `diagnosticsPrefix` → 红；
  R4（入口/旧按钮/不混收藏/不冒充备份）：
     - `exportDiagnostics(` 声明出 Models/Exporter/SettingsModel、或调用出 SettingsModel/AboutScreen → 红；
       Models/Exporter/SettingsModel 缺声明、AboutScreen 缺调用、SettingsModel 缺对 exporter 的调用 → 红；
     - `about.exportDiagnostics` 标识出 AboutScreen → 红；AboutScreen 缺
       `about.exportDiagnostics` / `about.exportDiagnostics.result` → 红；
     - `settings.exportFavorites` / `settings.exportNote` 出 `SettingsSectionStorage.swift` → 红；
       `SettingsSectionStorage.swift` 缺任一 → 红；
     - `DiagnosticsExport*` 出现 `FavoritesExporter`、`MigrationPaths.newFile(for: .favorites)`、
       含 `favorites-` 的字符串、含 `Data/` 的字符串 → 红；
     - 被扫字符串出现 `诊断备份` / `备份诊断` → 红（`不做备份同步` 保留句不命中）。

允许（不红）：
  - 注释、块注释、多行字符串里的同形文本不红（`AppContainer.swift` 注释里提 `diagnostics-read-ok`、
    `DiagnosticsExporter.swift` 注释里写「`diagnostics-read-ok`」「`诊断/`」「不读收藏源文件」都不红；
    R1 只看真 `//` 行注释里以 marker 开头的行；R3/R4 只读字符串/代码）；
  - `JZFeatures/Settings/PlaybackDiagnosticsModel.swift` 的
    `// diagnostics-read-ok 播放诊断页只展示，不进任何业务分支`；`JZDomain/Settings/DiagnosticsExporter.swift`
    的 `// diagnostics-read-ok 导出诊断只写入文件，不进任何业务分支`；
  - `DiagnosticsExportModels.swift`：`Date` 只作类型/字段（`generatedAt: Date`）；`DiagnosticsExporting`
    协议声明 `func exportDiagnostics()`；`DiagnosticsExporter.swift` 实现 `func exportDiagnostics()`、
    `clock: () -> Date = { Date() }`、`diagnostics.recentEntries(...)`、`ExportPolicies.directory + "/" +`、
    `ExportPolicies.diagnosticsFileName(at:)`；`DiagnosticsExportBuilder*.swift` 的 `Date` 类型标注、
    `ISO8601DateFormatter()`、`JSONEncoder()`、`try encoder.encode(...)`、`"diagnostics-too-large"`/
    `"diagnostics-encode"` 失败 token；
  - `ExportPolicies.swift`：`directory = "诊断"`、`maxDiagnosticsBytes = 5_000_000`、
    `diagnosticsPrefix = "diagnostics-"`、`favoritesPrefix = "favorites-"`、`diagnosticsFileName(at:)`；
  - `SettingsModel.swift`：`func exportDiagnostics()` 与 `diagnosticsExporter.exportDiagnostics()`；
    `AboutScreen.swift`：`model.exportDiagnostics()`、`"about.exportDiagnostics"`、
    `"about.exportDiagnostics.result"`；`SettingsSectionStorage.swift`：`"settings.exportFavorites"`、
    `"settings.exportNote"`；`AboutCopy`/`FailureCopy` 的「不做备份同步」「导出诊断」文案（不含
    「诊断备份」）；`AboutScreen.swift` 的 `"诊断记录 \\(diagnostics.entryCount) 条"`；
  - `ios-v3/UITests/**`、`**/Tests/**` 不扫描（`about.exportDiagnostics` 断言、`IntentInbox()`、
    `DiagnosticsExportBuilderTests` 的 `Date()`/`5_000_000`/`DiagnosticsReading` 假件均不红）。

逃逸：R2/R3/R4 的违规同一行写 `// gate-g29-ok`（必须同一行；标记后**必须写理由**，如
`// gate-g29-ok 验收探针，M8 收口删除`）；写上一行不算、裸标记不算、字符串/块注释里的同形文本不算、
其它闸的逃逸标记（`gate-g28-ok`/`gate-g27-ok` 等）不放行 G29。R1 是 marker 白名单本身，**不用
`gate-g29-ok` 放行**：新增合法诊断读点必须改本闸白名单 + 考试 + G10 文档（三处同改，防「加一行
escape 就多一个读点」）；文件级缺失/缺内容（锚点、缺声明/调用/引用/标识）报在期望文件第 1 行，
文件存在时可按行 1 逃逸（R1 除外），缺失文件不可逃逸。

不查什么（已知限制）：
  - 文本级，不是语义：`typealias B = DiagnosticsExportBuilder`、把 IO 塞进 builder 调的 helper
    （helper 文件名不是 `DiagnosticsExportBuilder*`）、动态拼 `"diagnos" + "tics-"`、把
    `"诊断"` 拆成 `"诊" + "断"`、用 `URL(fileURLWithPath:)` 绕 `ExportPolicies.directory` 抓不到；
  - R1 合法 marker 只认「真 `//` 行注释以 `// diagnostics-read-ok` 开头」（与 G10 的 ESCAPE 同源）；
    `/// diagnostics-read-ok`（G10 不认）与 `/* // diagnostics-read-ok ... */` 在**无读取调用**的行上
    只算文档提及（不红），但若同行有读调用（G10 raw 正则会误认）就红；`// note: // diagnostics-read-ok`
    中段写法在带读调用时同样红（G29 要求 marker 在注释开头）；「同行有读调用」只认
    `recent/recentEntries/export/read/entries(` 五种名字，调用包在别的方法名里（`loadDiagnostics()`）
    抓不到（该文件仍须有 marker 用途词）；
  - R2 只认 8 组 token 形态：`Date.now`/`Date(timeIntervalSince1970:)`/`UUID().uuidString` 之外的
    时间/随机来源（`DispatchTime.now()`、`ProcessInfo`、`Int.random`）抓不到；`try!` 不在此条
    （G03 管 `try?`/空 catch）；builder 调 `DiagnosticsExporter` 静态方法抓不到（靠类型/评审）；
  - R3 只认 `5_000_000` 与 `5 * 1024 * 1024` 两种写法（`5000000` 不带下划线抓不到，但 Builder 必须
    引 `ExportPolicies.maxDiagnosticsBytes` 兜底）；`"诊断"` 只禁精确串与含 `诊断/` 的串，写成
    `"诊" + "断"` 或拼接抓不到；`"diagnostics-"` 靠「前缀+文件名形态」判，错误 token
    （`diagnostics-too-large`/`diagnostics-export`）放行，若有人把错误 token 起成
    `diagnostics-foo.json` 会误红（有意从严，改 token 名）；`ExportPolicies.swift` 的值按字面解析，
    表达式/常量引用（`maxDiagnosticsBytes = 5 * 1000 * 1000`）会报缺定义（有意：单一源写清字面量）；
  - R4 只认 `exportDiagnostics(` 的声明/调用形态与 `about.exportDiagnostics` 标识字面量：
    `about.exportDiagnostics.result` 的 `.result` 只作为必需标识检查，不限制结果提示的实现方式；
    `settings.exportFavorites`/`settings.exportNote` 只禁在 `SettingsSectionStorage.swift` 之外
    出现（测试不扫）；`DiagnosticsExport*` 读收藏的其它路径（`library.favorites` 直接读存储、
    `FileStore.read` 收藏文件）抓不到（注入闭包是结构解，单测 `DiagnosticsExporterTests` 钉）；
    「诊断备份」只认两个连续词形（`诊断备份`/`备份诊断`），「诊断导出不是备份」不误伤；
  - `ios-v3` 存在但缺 8 个 Anchor 文件（Models/Builder/Exporter/ExportPolicies/PlaybackDiagnosticsModel/
    AboutScreen/SettingsModel/SettingsSectionStorage）时红（报在期望路径第 1 行，不静默绿）；
    完全没有 `ios-v3/` 的空仓返回绿（「扫描 0 个 Swift 文件」），`--root` 不存在 exit 2；
  - raw string（`#"..."#`）与正则字面量不做完整 Swift 词法（同 `gate_util` 口径）；闸只认文本，不区分
    `#if DEBUG` / Release 分支（与既有闸同口径）。

用法：python tools/gates/g29_diagnostics_export.py --root <repo>
退出码 0 = 绿，1 = 红，2 = 闸无法执行（根不存在等）。
"""
from __future__ import annotations

import re
import sys
from dataclasses import dataclass, field
from pathlib import Path

from gate_util import (
    ScanResult,
    Violation,
    comment_tails,
    iter_swift_files,
    line_of,
    main_gate,
    read_text,
    relative,
    string_literals,
    strip_comments_and_strings,
    strip_comments_only,
)

GATE_ID = "G29"
TITLE = "导出诊断约束"
ESCAPE = re.compile(r"//\s*gate-g29-ok(?![A-Za-z0-9_-])(.*)$")

SWIFT_GLOBS = ("ios-v3/Packages/*/Sources", "ios-v3/App")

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

# 必需锚点：缺文件 → 期望路径第 1 行红（不静默绿；不误报成空仓）。
REQUIRED_FILES = (
    (MODELS_FILE, "G29 R3/R4：缺少 DiagnosticsExportModels.swift（协议/模型）"),
    (BUILDER_FILE, "G29 R2/R3：缺少 DiagnosticsExportBuilder.swift（纯 builder）"),
    (EXPORTER_FILE, "G29 R3/R4：缺少 DiagnosticsExporter.swift（唯一导出/诊断读点）"),
    (EXPORT_POLICIES_FILE, "G29 R3：缺少 ExportPolicies.swift（上限/目录/前缀唯一源）"),
    (PLAYBACK_DIAG_FILE, "G29 R1：缺少 PlaybackDiagnosticsModel.swift（合法诊断读点 1）"),
    (ABOUT_SCREEN_FILE, "G29 R4：缺少 AboutScreen.swift（导出 CTA / about.exportDiagnostics）"),
    (SETTINGS_MODEL_FILE, "G29 R4：缺少 SettingsModel.swift（exportDiagnostics 定义）"),
    (SETTINGS_STORAGE_FILE, "G29 R4：缺少 SettingsSectionStorage.swift（旧按钮 exportFavorites/exportNote）"),
)

# ── R1：诊断读只点 ────────────────────────────────────────────────────────────
ALLOWED_MARKER_FILES = {PLAYBACK_DIAG_FILE, EXPORTER_FILE}
# 合法 marker = 真 `//` 行注释以 `// diagnostics-read-ok` 开头（与 G10 的 ESCAPE 同源）。
MARKER_AT_START = re.compile(r"^\s*//\s*diagnostics-read-ok(?![A-Za-z0-9_-])(.*)$")
# raw 里任何 `// diagnostics-read-ok` 形态：用于抓藏在注释中段/块注释/字符串里、可能被 G10 误认的写法。
MARKER_RAW = re.compile(r"//\s*diagnostics-read-ok(?![A-Za-z0-9_-])")
READ_CALL = re.compile(r"\b(?:recentEntries|recent|export|read|entries)\s*\(")
USAGE_KEYWORDS = (
    "只写入文件", "只写文件", "只展示", "仅展示", "只读展示", "只用于展示", "仅用于展示", "只供展示",
    "不进任何业务分支", "不进业务分支", "不进业务", "不参与业务", "不参与判断", "不参与任何判断",
)

# ── R2：builder 纯 ────────────────────────────────────────────────────────────
PURITY_TOKENS = re.compile(
    r"\b(?:FileManager|FileStore|URLSession|UserDefaults|DiagnosticsReading|recentEntries)\b"
)
DATE_CTOR = re.compile(r"\bDate\s*\(\s*\)|\bDate\s*\.\s*init\b")
UUID_CTOR = re.compile(r"\bUUID\s*(?:\.\s*init\s*)?\(\s*\)")
TRY_OPTIONAL = re.compile(r"\btry\s*\?")

# ── R3：上限/目录/前缀单一源 ──────────────────────────────────────────────────
NUM_5M = re.compile(r"\b5_000_000\b")
NUM_5M_EXPR = re.compile(r"\b5\s*\*\s*1024\s*\*\s*1024\b")
MAX_BYTES_REF = re.compile(r"\bExportPolicies\s*\.\s*maxDiagnosticsBytes\b")
DIRECTORY_REF = re.compile(r"\bExportPolicies\s*\.\s*directory\b")
FILENAME_REF = re.compile(
    r"\bExportPolicies\s*\.\s*(?:diagnosticsFileName|diagnosticsPrefix)\b"
)
EXPORT_POLICY_STR = {
    "directory": re.compile(r"\bdirectory\s*(?::\s*String\s*)?=\s*\"([^\"]*)\""),
    "favoritesPrefix": re.compile(r"\bfavoritesPrefix\s*(?::\s*String\s*)?=\s*\"([^\"]*)\""),
    "diagnosticsPrefix": re.compile(r"\bdiagnosticsPrefix\s*(?::\s*String\s*)?=\s*\"([^\"]*)\""),
}
MAX_BYTES_DEF = re.compile(r"\bmaxDiagnosticsBytes\s*(?::\s*Int\s*)?=\s*([0-9_]+)")
FILENAME_FUNC = re.compile(r"\bfunc\s+diagnosticsFileName\s*\(")

# ── R4：入口/旧按钮/不混收藏/不冒充备份 ──────────────────────────────────────
EXPORT_DIAG_CALL = re.compile(r"\bexportDiagnostics\s*\(")
DECL_BEFORE = re.compile(r"\bfunc\s+$")
EXPORT_DECL_FILES = {MODELS_FILE, EXPORTER_FILE, SETTINGS_MODEL_FILE}
EXPORT_CALL_FILES = {SETTINGS_MODEL_FILE, ABOUT_SCREEN_FILE}
ABOUT_EXPORT_ID = re.compile(r"about\.exportDiagnostics")
OLD_EXPORT_ID = re.compile(r"settings\.(?:exportFavorites|exportNote)")
FAVORITES_EXPORTER = re.compile(r"\bFavoritesExporter\b")
MIGRATION_FAVORITES = re.compile(
    r"\bMigrationPaths\s*\.\s*newFile\s*\(\s*for\s*:\s*\.favorites\s*\)"
)
MISLEADING_COPY = ("诊断备份", "备份诊断")


@dataclass
class _Source:
    rel: str
    base: str
    raw: str
    tails: list[str]
    code: str
    commentless: str
    code_lines: list[str] = field(default_factory=list)


# ---------------------------------------------------------------------------
# 公共：逃逸、行号
# ---------------------------------------------------------------------------

def _escaped(tails: list[str], line: int) -> bool:
    """同行 `// gate-g29-ok` 且后面有理由才算逃逸；裸标记、上一行、字符串里的同形文本都不算。"""
    tail = tails[line - 1] if 0 <= line - 1 < len(tails) else ""
    match = ESCAPE.search(tail)
    return match is not None and bool(match.group(1).strip())


def _report(violations: list[Violation], tails: list[str], rel: str, code: str,
            index: int, message: str) -> None:
    line = line_of(code, index)
    if _escaped(tails, line):
        return
    violations.append(Violation(path=rel, line=line, rule=GATE_ID, message=message))


def _report_line(violations: list[Violation], tails: list[str], rel: str, line: int,
                 message: str) -> None:
    if _escaped(tails, line):
        return
    violations.append(Violation(path=rel, line=line, rule=GATE_ID, message=message))


def _file_hit(violations: list[Violation], rel: str, line: int, message: str) -> None:
    """文件级/锚点规则：文件不存在时不可逃逸。"""
    violations.append(Violation(path=rel, line=line, rule=GATE_ID, message=message))


def _line_at(text: str, index: int) -> int:
    return text.count("\n", 0, index) + 1


def _is_misleading(content: str) -> str | None:
    for word in MISLEADING_COPY:
        if word in content:
            return word
    return None


def _is_stray_diagnostics_prefix(content: str) -> bool:
    """`diagnostics-` 文件名前缀/文件名误写；错误 token（diagnostics-too-large 等）不算。"""
    if content == "diagnostics-":
        return True
    if not content.startswith("diagnostics-"):
        return False
    if ".json" in content or "\\(" in content or content.endswith("-"):
        return True
    rest = content[len("diagnostics-"):]
    return bool(rest) and rest[0].isdigit()


# ---------------------------------------------------------------------------
# R1：诊断读只点
# ---------------------------------------------------------------------------

def _scan_r1(sources: list[_Source], violations: list[Violation]) -> None:
    for src in sources:
        raw_lines = src.raw.splitlines()
        for index, raw_line in enumerate(raw_lines):
            line = index + 1
            tail = src.tails[index] if 0 <= index < len(src.tails) else ""
            code_line = src.code_lines[index] if 0 <= index < len(src.code_lines) else ""
            has_read = READ_CALL.search(code_line) is not None
            tail_match = MARKER_AT_START.match(tail)
            raw_markers = list(MARKER_RAW.finditer(raw_line))
            if tail_match is None and not raw_markers:
                continue

            if src.rel not in ALLOWED_MARKER_FILES:
                # 白名单外：行注释开头的 marker 一定红；藏在块注释/字符串/注释中段的 `// diagnostics-read-ok`
                # 若同行有诊断读调用也红（G10 的 raw 正则可能把它误当 escape）。
                if tail_match is not None or (raw_markers and has_read):
                    violations.append(Violation(
                        path=src.rel, line=line, rule=GATE_ID,
                        message=(
                            "`// diagnostics-read-ok` 只许出现在 `JZFeatures/Settings/PlaybackDiagnosticsModel.swift`"
                            "（播放诊断页只展示）与 `JZDomain/Settings/DiagnosticsExporter.swift`（导出诊断只写入文件）"
                            " —— 其它文件不得读诊断/不得用 marker 绕过 G10（G29 R1 / NFR-ARCH-005）"
                        ),
                    ))
                continue

            if tail_match is None:
                # 允许文件里但不在 `//` 注释开头：若同行有读取调用，G10 可能误认 → 红；否则只是文档提及。
                if raw_markers and has_read:
                    violations.append(Violation(
                        path=src.rel, line=line, rule=GATE_ID,
                        message=(
                            "`diagnostics-read-ok` 必须写在同行 `//` 行注释**开头** —— 块注释/字符串/注释中段里"
                            "的同形 `// diagnostics-read-ok` 不算合法读点（G10 可能误认；G29 R1）"
                        ),
                    ))
                continue

            if not has_read:
                violations.append(Violation(
                    path=src.rel, line=line, rule=GATE_ID,
                    message=(
                        "`// diagnostics-read-ok` 必须与诊断读调用同一行（`.recentEntries(` 等；写上一行不算）"
                        " —— 读点只有白名单里这一行（G29 R1 / K9）"
                    ),
                ))
                continue

            reason = tail_match.group(1)
            if not any(word in reason for word in USAGE_KEYWORDS):
                violations.append(Violation(
                    path=src.rel, line=line, rule=GATE_ID,
                    message=(
                        "`// diagnostics-read-ok` 同行注释缺用途词 —— 必须写清「只写入文件 / 只展示 / "
                        "不进业务分支 / 不参与判断」类用途（如「导出诊断只写入文件，不进任何业务分支」；"
                        "G29 R1）"
                    ),
                ))


# ---------------------------------------------------------------------------
# R2：builder 纯
# ---------------------------------------------------------------------------

def _scan_r2(sources: list[_Source], violations: list[Violation]) -> None:
    builder_srcs = [
        src for src in sources
        if src.base.startswith("DiagnosticsExportBuilder") and src.base.endswith(".swift")
    ]
    for src in builder_srcs:
        for match in PURITY_TOKENS.finditer(src.code):
            token = match.group(0)
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    f"`DiagnosticsExportBuilder` 必须纯，不得出现 `{token}` —— builder 只做映射/确定性 JSON "
                    "编码，IO/诊断读取由 exporter 注入（G29 R2 / K9）")
        for match in DATE_CTOR.finditer(src.code):
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    "`DiagnosticsExportBuilder` 不得 `Date()`/`Date.init` —— 时间由 exporter 注入 "
                    "`generatedAt`（同输入同字节；G29 R2 / K9）")
        for match in UUID_CTOR.finditer(src.code):
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    "`DiagnosticsExportBuilder` 不得 `UUID()` —— 输出必须确定性，不得每次生成随机 ID"
                    "（G29 R2 / K9）")
        for match in TRY_OPTIONAL.finditer(src.code):
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    "`DiagnosticsExportBuilder` 不得 `try?` —— 失败必须映射成 `AppFailure` 上抛，"
                    "不吞错（G29 R2 / NFR-REL-001）")


# ---------------------------------------------------------------------------
# R3：上限/目录/前缀单一源
# ---------------------------------------------------------------------------

def _scan_r3(sources: list[_Source], by_rel: dict[str, _Source],
             violations: list[Violation]) -> None:
    export_srcs = [
        src for src in sources
        if src.base.startswith("DiagnosticsExport") and src.base.endswith(".swift")
    ]

    for src in export_srcs:
        for match in NUM_5M.finditer(src.code):
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    "`DiagnosticsExport*` 不得写死 `5_000_000` —— 上限唯一源是 "
                    "`ExportPolicies.maxDiagnosticsBytes`（G29 R3 / K9）")
        for match in NUM_5M_EXPR.finditer(src.code):
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    "`DiagnosticsExport*` 不得写死 `5 * 1024 * 1024` —— 上限唯一源是 "
                    "`ExportPolicies.maxDiagnosticsBytes`（G29 R3 / K9）")
        for line, content in string_literals(src.raw):
            if content == "诊断" or "诊断/" in content:
                _report_line(violations, src.tails, src.rel, line,
                             f"`DiagnosticsExport*` 不得写死诊断目录「{content}」 —— 写路径只许 "
                             "`ExportPolicies.directory + \"/\" + ExportPolicies.diagnosticsFileName(at:)`"
                             "（G29 R3 / K9）")
                continue
            if _is_stray_diagnostics_prefix(content):
                _report_line(violations, src.tails, src.rel, line,
                             f"`DiagnosticsExport*` 不得写死 `diagnostics-` 文件名前缀/文件名「{content}」—— "
                             "只许 `ExportPolicies.diagnosticsPrefix` / `ExportPolicies.diagnosticsFileName(at:)`"
                             "（G29 R3 / K9）")

    builder_src = by_rel.get(BUILDER_FILE)
    if builder_src is not None and not MAX_BYTES_REF.search(builder_src.code):
        _report_line(violations, builder_src.tails, BUILDER_FILE, 1,
                     "`DiagnosticsExportBuilder.swift` 未引用 `ExportPolicies.maxDiagnosticsBytes` —— "
                     "超限裁剪上限必须来自 ExportPolicies（G29 R3 / K9）")

    exporter_src = by_rel.get(EXPORTER_FILE)
    if exporter_src is not None:
        if not DIRECTORY_REF.search(exporter_src.code):
            _report_line(violations, exporter_src.tails, EXPORTER_FILE, 1,
                         "`DiagnosticsExporter.swift` 未引用 `ExportPolicies.directory` —— 诊断目录只许来自 "
                         "ExportPolicies（G29 R3 / K9）")
        if not FILENAME_REF.search(exporter_src.code):
            _report_line(violations, exporter_src.tails, EXPORTER_FILE, 1,
                         "`DiagnosticsExporter.swift` 未引用 `ExportPolicies.diagnosticsFileName`/"
                         "`diagnosticsPrefix` —— 文件名只许来自 ExportPolicies（G29 R3 / K9）")

    policies_src = by_rel.get(EXPORT_POLICIES_FILE)
    if policies_src is not None:
        _scan_export_policies(policies_src, violations)


def _scan_export_policies(src: _Source, violations: list[Violation]) -> None:
    values: dict[str, tuple[str, int]] = {}
    for key, pattern in EXPORT_POLICY_STR.items():
        match = pattern.search(src.commentless)
        if match is None:
            _report_line(violations, src.tails, EXPORT_POLICIES_FILE, 1,
                         f"`ExportPolicies.swift` 缺 `{key}` 字符串常量 —— 上限/目录/前缀唯一源在 "
                         "ExportPolicies（G29 R3 / K9 / K10）")
        else:
            values[key] = (match.group(1), _line_at(src.commentless, match.start()))

    if "diagnosticsPrefix" in values and "favoritesPrefix" in values:
        diag, diag_line = values["diagnosticsPrefix"]
        fav, fav_line = values["favoritesPrefix"]
        if diag == fav:
            _report_line(violations, src.tails, EXPORT_POLICIES_FILE, diag_line,
                         f"`favoritesPrefix` 与 `diagnosticsPrefix` 相同（都 `{diag}`）—— 诊断文件必须与"
                         "收藏导出 `favorites-*.json` 分开、不混写（K10 / G29 R3）")
        else:
            if diag != "diagnostics-":
                _report_line(violations, src.tails, EXPORT_POLICIES_FILE, diag_line,
                             f"`diagnosticsPrefix` 为 `{diag}`，必须 `\"diagnostics-\"` —— 文件名 "
                             "`diagnostics-<UTC>.json` 是 K9 契约（改前缀须改 G29/考试/证据）")
            if fav != "favorites-":
                _report_line(violations, src.tails, EXPORT_POLICIES_FILE, fav_line,
                             f"`favoritesPrefix` 为 `{fav}`，必须保持 `\"favorites-\"` —— M5 已验的收藏导出"
                             "`诊断/favorites-*.json` 与 SettingsUITests 依赖（K10）")

    directory = values.get("directory")
    if directory is not None and directory[0] != "诊断":
        _report_line(violations, src.tails, EXPORT_POLICIES_FILE, directory[1],
                     f"`ExportPolicies.directory` 为 `{directory[0]}`，必须 `\"诊断\"` —— "
                     "Files App 可见目录是 K9 契约（G29 R3 / FR-DATA-007）")

    max_match = MAX_BYTES_DEF.search(src.commentless)
    if max_match is None:
        _report_line(violations, src.tails, EXPORT_POLICIES_FILE, 1,
                     "`ExportPolicies.swift` 缺 `maxDiagnosticsBytes` 定义（必须 `5_000_000`；"
                     "G29 R3 / K9）")
    else:
        raw_value = max_match.group(1).replace("_", "")
        if raw_value != "5000000":
            _report_line(violations, src.tails, EXPORT_POLICIES_FILE,
                         _line_at(src.commentless, max_match.start()),
                         f"`maxDiagnosticsBytes` 为 `{max_match.group(1)}`，必须 `5_000_000` —— 单份 "
                         "< 5,000,000 字节是 K9 契约（G29 R3）")

    func_match = FILENAME_FUNC.search(src.commentless)
    if func_match is None:
        _report_line(violations, src.tails, EXPORT_POLICIES_FILE, 1,
                     "`ExportPolicies.swift` 缺 `diagnosticsFileName(at:)` —— 诊断文件名构造只许在此一处"
                     "（G29 R3 / K9）")
    else:
        brace = src.commentless.find("{", func_match.end())
        if brace >= 0:
            depth = 0
            end = brace
            for index in range(brace, len(src.commentless)):
                if src.commentless[index] == "{":
                    depth += 1
                elif src.commentless[index] == "}":
                    depth -= 1
                    if depth == 0:
                        end = index
                        break
            if "diagnosticsPrefix" not in src.code[brace:end + 1]:
                _report_line(violations, src.tails, EXPORT_POLICIES_FILE,
                             _line_at(src.commentless, func_match.start()),
                             "`diagnosticsFileName(at:)` 未引用 `diagnosticsPrefix` —— 文件名前缀只许来自 "
                             "const，不得在函数里再写字面量（G29 R3 / K9）")


# ---------------------------------------------------------------------------
# R4：入口/旧按钮/不混收藏/不冒充备份
# ---------------------------------------------------------------------------

def _scan_r4(sources: list[_Source], by_rel: dict[str, _Source],
             violations: list[Violation]) -> None:
    export_srcs = [
        src for src in sources
        if src.base.startswith("DiagnosticsExport") and src.base.endswith(".swift")
    ]
    decl_found: dict[str, bool] = {rel: False for rel in EXPORT_DECL_FILES}
    call_found: dict[str, int] = {rel: 0 for rel in EXPORT_CALL_FILES}

    for src in sources:
        # exportDiagnostics( 声明/调用位置。
        for match in EXPORT_DIAG_CALL.finditer(src.code):
            is_decl = DECL_BEFORE.search(src.code[:match.start()]) is not None
            if is_decl:
                if src.rel in EXPORT_DECL_FILES:
                    decl_found[src.rel] = True
                else:
                    _report(violations, src.tails, src.rel, src.code, match.start(),
                            "`exportDiagnostics(` 声明只许在 `DiagnosticsExportModels.swift`（协议）、"
                            "`DiagnosticsExporter.swift`（实现）、`SettingsModel.swift`（定义）—— "
                            "不得另起第二套导出入口（G29 R4 / K9）")
            else:
                if src.rel in EXPORT_CALL_FILES:
                    call_found[src.rel] += 1
                else:
                    _report(violations, src.tails, src.rel, src.code, match.start(),
                            "`exportDiagnostics(` 调用只许在 `SettingsModel.swift` 与 `AboutScreen.swift`"
                            "（关于页导出 CTA）—— 导出入口只此一处（G29 R4 / K10）")

        # about.exportDiagnostics 标识只在 AboutScreen。
        for match in ABOUT_EXPORT_ID.finditer(src.commentless):
            if src.rel == ABOUT_SCREEN_FILE:
                continue
            _report_line(violations, src.tails, src.rel,
                         _line_at(src.commentless, match.start()),
                         "`about.exportDiagnostics` 标识只许在 `JZFeatures/Settings/AboutScreen.swift` —— "
                         "关于页是诊断导出主入口（K10 / G29 R4）")

        # settings.exportFavorites / settings.exportNote 只在 SettingsSectionStorage。
        for match in OLD_EXPORT_ID.finditer(src.commentless):
            if src.rel == SETTINGS_STORAGE_FILE:
                continue
            _report_line(violations, src.tails, src.rel,
                         _line_at(src.commentless, match.start()),
                         f"`{match.group(0)}` 只许在 `SettingsSectionStorage.swift` —— 设置存储组旧按钮/"
                         "旧提示保持原处，不与 about.exportDiagnostics 合并（K10 / G29 R4）")

        # 误导文案：诊断备份。
        for line, content in string_literals(src.raw):
            word = _is_misleading(content)
            if word is not None:
                _report_line(violations, src.tails, src.rel, line,
                             f"文案「{content}」含「{word}」—— 导出诊断不是备份；数据保留只写"
                             "「不做备份同步，数据只在本机」（K9 / K11 / G29 R4）")

    # 声明/调用必须真的存在。
    for rel, present in decl_found.items():
        src = by_rel.get(rel)
        if src is not None and not present:
            _report_line(violations, src.tails, rel, 1,
                         f"`{rel.rsplit('/', 1)[-1]}` 缺 `func exportDiagnostics(` 声明 —— 导出诊断"
                         "协议/实现/模型定义缺一不可（G29 R4 / K9）")
    about_src = by_rel.get(ABOUT_SCREEN_FILE)
    if about_src is not None and call_found.get(ABOUT_SCREEN_FILE, 0) == 0:
        _report_line(violations, about_src.tails, ABOUT_SCREEN_FILE, 1,
                     "`AboutScreen.swift` 缺 `exportDiagnostics()` 调用 —— 关于页必须有导出诊断 CTA"
                     "（`about.exportDiagnostics` → `model.exportDiagnostics()`；K10 / G29 R4）")
    settings_src = by_rel.get(SETTINGS_MODEL_FILE)
    if settings_src is not None and call_found.get(SETTINGS_MODEL_FILE, 0) == 0:
        # SettingsModel 里「定义」记 decl、真正调 exporter 记 call；至少要一次调用。
        _report_line(violations, settings_src.tails, SETTINGS_MODEL_FILE, 1,
                     "`SettingsModel.swift` 缺 `diagnosticsExporter.exportDiagnostics()` 调用 —— "
                     "定义只维护状态，真正导出必须经 `DiagnosticsExporting` 端口（G29 R4 / K9）")

    # AboutScreen 必须带两个标识。
    if about_src is not None:
        literals = {content for _line, content in string_literals(about_src.raw)}
        for expected in ("about.exportDiagnostics", "about.exportDiagnostics.result"):
            if expected not in literals:
                _report_line(violations, about_src.tails, ABOUT_SCREEN_FILE, 1,
                             f"`AboutScreen.swift` 缺 `{expected}` 标识 —— 导出按钮与结果提示的 "
                             "accessibilityIdentifier 是 K11/SettingsUITests 契约（G29 R4）")

    # SettingsSectionStorage 必须保留旧标识。
    storage_src = by_rel.get(SETTINGS_STORAGE_FILE)
    if storage_src is not None:
        literals = {content for _line, content in string_literals(storage_src.raw)}
        for expected in ("settings.exportFavorites", "settings.exportNote"):
            if expected not in literals:
                _report_line(violations, storage_src.tails, SETTINGS_STORAGE_FILE, 1,
                             f"`SettingsSectionStorage.swift` 缺 `{expected}` —— 设置存储组旧入口/旧提示"
                             "保持原样（K10 / M5 已验 / G29 R4）")

    # DiagnosticsExport* 不得读收藏源 / 写 Data/。
    for src in export_srcs:
        for match in FAVORITES_EXPORTER.finditer(src.code):
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    "`DiagnosticsExport*` 不得引用 `FavoritesExporter` —— 收藏摘要由注入闭包提供，"
                    "诊断导出不读收藏源/不混收藏导出（K9 / G29 R4）")
        for match in MIGRATION_FAVORITES.finditer(src.code):
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    "`DiagnosticsExport*` 不得 `MigrationPaths.newFile(for: .favorites)` —— "
                    "诊断导出不读收藏文件，只写 `ExportPolicies.directory`（K9 / G29 R4）")
        for line, content in string_literals(src.raw):
            if "favorites-" in content:
                _report_line(violations, src.tails, src.rel, line,
                             f"`DiagnosticsExport*` 出现收藏导出前缀「{content}」—— 诊断文件必须与 "
                             "`favorites-*.json` 分开（K10 / G29 R4）")
            if "Data/" in content:
                _report_line(violations, src.tails, src.rel, line,
                             f"`DiagnosticsExport*` 出现 `Data/` 写入路径「{content}」—— 只写 "
                             "`ExportPolicies.directory`（诊断/），不写数据目录（K9 / G29 R4）")


# ---------------------------------------------------------------------------
# 扫描入口
# ---------------------------------------------------------------------------

def _load_sources(root: Path) -> list[_Source]:
    sources: list[_Source] = []
    for path in iter_swift_files(root, SWIFT_GLOBS):
        raw = read_text(path)
        if not raw:
            continue
        rel = relative(root, path)
        code = strip_comments_and_strings(raw)
        sources.append(_Source(
            rel=rel,
            base=rel.rsplit("/", 1)[-1],
            raw=raw,
            tails=comment_tails(raw),
            code=code,
            commentless=strip_comments_only(raw),
            code_lines=code.splitlines(),
        ))
    return sources


def scan(root: Path, _opts) -> ScanResult:
    if not (root / "ios-v3").is_dir():
        return ScanResult([], "扫描 0 个 Swift 文件（未发现 ios-v3，空仓跳过）")

    sources = _load_sources(root)
    by_rel = {src.rel: src for src in sources}
    violations: list[Violation] = []

    for rel, message in REQUIRED_FILES:
        if rel not in by_rel:
            _file_hit(violations, rel, 1, message)

    _scan_r1(sources, violations)
    _scan_r2(sources, violations)
    _scan_r3(sources, by_rel, violations)
    _scan_r4(sources, by_rel, violations)

    violations.sort(key=lambda item: (item.path, item.line))
    return ScanResult(violations, f"扫描 {len(sources)} 个 Swift 文件")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
