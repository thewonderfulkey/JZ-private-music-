#!/usr/bin/env python3
"""G27 音频 owner / NowPlaying 第二源（FR-PLAY-014；FR-SLEEP-006/007；FR-REC-002；NFR-ARCH-001/002/005；v3-M7 S3；计划 §9.4 / S3-10）。

抓什么：音频会话与锁屏/远程命令链上「第二套 owner 仲裁、第二个 AudioSession 配置点、第二份
Now Playing 写入/远程命令安装、跨模块标志代替仲裁、SleepEngine/Feature 越权拿会话端口」——
旧版 2.4.110 根因（音乐/助眠各写锁屏、远程命令跟错 owner、两边抢 session、`isSleeping` /
`onWillStart` / `yieldToMusic(releaseSession` / `SleepAudioEngine.shared` 式补丁）：
  - 白名单外另起 `AudioOwnerArbitrating` 实现 / 第二处 `AudioSessionArbiter(` / 第二处
    `AudioSessionPort` conformance / 第二处 `AudioSessionLive(` 构造 / 其它层 `registerYielder(`；
  - `AVAudioSession` 在 `AudioSessionLive.swift`/`AudioSessionObserver.swift` 之外出现，或
    `setCategory`/`setActive` 在 AudioSessionLive 之外出现（SleepMixer/Feature/Domain 自己配 session）；
  - `NowPlayingCenter(` 在 App/`NowPlayingCenter.swift` 之外构造；`NowPlayingCenter` 类型出
    App/JZAudio；`MPNowPlayingInfoCenter`/`MPRemoteCommandCenter` 在 `NowPlayingSystem.swift` 之外；
    `NowPlayingPort` conformance 在 `NowPlayingCenter.swift`/`AudioSessionArbiter*` 之外；Features
    碰 `NowPlayingPort|NowPlayingCenter`；
  - `isSleeping` / `sleepPageVisible` / `onWillStart` / `yieldToMusic(releaseSession` /
    `SleepAudioEngine.shared` 反模式；
  - `AudioOwner` 类型出 Domain/Audio、Domain/Sleep、App、JZAudio（Features 禁）；`beginRecognitionCapture`/
    `endRecognitionCapture` 调用出 RecognizeAudioCaptureLive/arbiter/AudioSessionLive；SleepEngine/Features
    出现 `AudioSessionPort`。

为什么编译器管不了：`actor Foo: AudioOwnerArbitrating`、`AudioSessionArbiter(...)`、
`AudioSessionLive(...)`、`AVAudioSession.sharedInstance().setCategory(...)`、
`NowPlayingCenter(...)`、`struct X: NowPlayingPort`、`MPRemoteCommandCenter.shared()`、
`var isSleeping = false`、`sleepPageVisible`、`onWillStart = { ... }`、`yieldToMusic(releaseSession: true)`、
`SleepAudioEngine.shared` 全是合法 Swift，编译结果与正确写法一模一样；编译器不问「owner 仲裁有几套、
session 谁在配、锁屏谁在写、远程命令怎么路由、跨模块有没有用布尔标志代替仲裁、引擎有没有直接碰会话」。

结构解（M7-S3 计划 §9.1 / §9.4 G27；D3）：
  - 一套仲裁：`JZDomain/Audio/AudioSessionArbiter.swift`（可拆 `+NowPlaying`）是唯一
    `AudioSessionArbiter: AudioSessionPort, RecognitionCaptureSessionPort, AudioOwnerArbitrating,
    AudioOwnerRouting`；只由 App 组合根 `AppContainer+Sleep.swift`/`AppContainer.swift` 构造；yielder
    只在 App 的 `wireAudioOwners()` 注册；`AudioSessionLive` 只实现 `AudioSessionPort`（+ 继承
    `RecognitionCaptureSessionPort`），只在 App 构造；
  - 一套会话配置：`AVAudioSession` 只在 `JZAudio/AudioSessionLive.swift`（setCategory/setActive）与
    `JZAudio/AudioSessionObserver.swift`（只读通知/路由）；`SleepMixerLive`/Feature/Domain 不碰；
  - 一套 NowPlaying：`NowPlayingCenter`（实现 `NowPlayingPort`）只在 App 构造；系统面
    `MPNowPlayingInfoCenter`/`MPRemoteCommandCenter` 只在 `NowPlayingSystem.swift`；
    `AudioSessionArbiter` 用嵌套 `ScopedNowPlayingPort: NowPlayingPort` 按 owner 过滤 update/clear/
    commands；Features 只读快照、不碰 `NowPlayingPort`/`NowPlayingCenter`；
  - 一套 owner 语义：`AudioOwner` 只在 Domain/Audio（仲裁/枚举）、Domain/Sleep（引擎端口）、App（接线）、
    JZAudio（演示）出现；`beginRecognitionCapture`/`endRecognitionCapture` 只由 RecognizeAudioCaptureLive
    经 arbiter 调用、AudioSessionLive 实现、arbiter 转发；SleepEngine 只拿 `AudioOwnerArbitrating` +
    scoped `NowPlayingPort`，不拿 `AudioSessionPort`；禁止 `isSleeping`/`sleepPageVisible`/`onWillStart`/
    `yieldToMusic(releaseSession`/`SleepAudioEngine.shared` 式跨模块判断/补丁。

可执行口径（扫描 `ios-v3/Packages/*/Sources/**/*.swift` + `ios-v3/App/**/*.swift`；Tests/UITests 不扫；
除 R3 反模式判去注释去字符串代码外，其余规则按类型/构造/调用/字符串——注释与会里形文本不红）。
下列任一命中即红：
  R1 唯一仲裁：
     - `AudioOwnerArbitrating` conformance（actor/class/struct/enum/extension 的继承列表）只许
       `JZDomain/Audio/AudioSessionArbiter*.swift`；
     - `AudioSessionArbiter(`（含 `.init(`）只在 App 或 `AudioSessionArbiter*.swift`；
     - `AudioSessionPort` conformance 只许 `JZAudio/AudioSessionLive.swift` 或 `AudioSessionArbiter*.swift`；
     - `AudioSessionLive(`（含 `.init(`）只在 App 或 `AudioSessionLive.swift`；
     - `registerYielder(` 调用只在 App 或 `AudioSessionArbiter*.swift`（协议/函数声明不算调用）。
  R2 唯一会话配置：
     - `AVAudioSession` 只许 `JZAudio/AudioSessionLive.swift` 与 `JZAudio/AudioSessionObserver.swift`；
     - `setCategory` / `setActive` 只许 `JZAudio/AudioSessionLive.swift`；
     - SleepMixer/Feature/Domain 出现 `AVAudioSession` 由第一条覆盖（红）。
  R3 NowPlaying 唯一写/路由 + 反模式：
     - `NowPlayingCenter(` 只在 App 或 `NowPlayingCenter.swift`；`NowPlayingCenter` 类型只在 App/JZAudio
       （非 JZAudio 文件构造由本组报；JZAudio 内非 `NowPlayingCenter.swift` 构造也红）；
     - `MPNowPlayingInfoCenter` / `MPRemoteCommandCenter` 只在 `JZAudio/NowPlayingSystem.swift`；
     - `NowPlayingPort` conformance 只许 `NowPlayingCenter.swift` 或 `AudioSessionArbiter*.swift`；
     - `JZFeatures/**` 禁 `NowPlayingPort` / `NowPlayingCenter`；
     - 全产品源码 + App 禁 `isSleeping` / `sleepPageVisible` / `onWillStart` 整词、`yieldToMusic(releaseSession`、
       `SleepAudioEngine.shared`（去注释去字符串代码）。
  R4 owner 错误用点：
     - `AudioOwner` 类型只在 Domain/Audio、Domain/Sleep、App、JZAudio；Features 禁 `AudioOwner`；
     - `beginRecognitionCapture` / `endRecognitionCapture` 调用只许 `RecognizeAudioCaptureLive.swift`、
       `AudioSessionArbiter*.swift`、`AudioSessionLive.swift`（协议/函数声明不算调用）；
     - SleepEngine（`JZDomain/Sleep/**`）与 Features（`JZFeatures/**`）禁 `AudioSessionPort`。

允许（不红）：
  - 注释、块注释、多行字符串里的同形文本：类型/conformance/构造/调用规则判去注释去字符串的代码；
    注释里写 `// gate-g27-ok 理由` 不算逃逸；`AudioOwner.swift` 注释里的 `isSleeping` 不红；
  - `JZDomain/Audio/AudioSessionArbiter.swift`（可拆 `+NowPlaying.swift`）：`AudioOwnerArbitrating` /
    `AudioSessionPort` / `RecognitionCaptureSessionPort` / `AudioOwnerRouting` conformance、
    `ScopedNowPlayingPort: NowPlayingPort`、`AudioOwner`、`NowPlayingPort` 使用、`beginRecognitionCapture`/
    `endRecognitionCapture` 转发、`AudioSessionArbiter(`（自身）、`registerYielder(` 实现；
  - `JZDomain/Audio/AudioOwner.swift`：`AudioOwner` 枚举与 `AudioOwnerArbitrating`/`AudioOwnerRouting`
    协议声明（`func registerYielder(` 是声明不算调用）、`NowPlayingPort` 作为返回类型；
  - `JZDomain/Playback/PlaybackEngine.swift`：`session: any AudioSessionPort`、`nowPlaying: any NowPlayingPort`、
    `session.activateForPlayback()` / `session.deactivate()`（`AudioOwner` 不出现）；
  - `JZDomain/Sleep/**`：`AudioOwner`（端口/引擎）、`Any AudioOwnerArbitrating`、`NowPlayingPort` 参数、
    `SleepCopy` 引用；不出现 `AudioSessionPort`、不调用 `beginRecognitionCapture`/`endRecognitionCapture`；
  - `JZAudio/AudioSessionLive.swift`：`AVAudioSession.sharedInstance().setCategory/setActive`、
    `AudioSessionPort` + `RecognitionCaptureSessionPort` conformance、`beginRecognitionCapture`/
    `endRecognitionCapture` 实现；`JZAudio/AudioSessionObserver.swift`：读 `AVAudioSession` 通知/路由、
    `SleepSessionObserver`；不 `setCategory`/`setActive`；
  - `JZAudio/NowPlayingCenter.swift`：`NowPlayingCenter: NowPlayingPort`、`init` 自身；
    `JZAudio/NowPlayingSystem.swift`：`MPNowPlayingInfoCenter` / `MPRemoteCommandCenter` 唯一使用点；
    `JZAudio/Recognize/RecognizeAudioCaptureLive.swift`：`session: any RecognitionCaptureSessionPort` 与
    `beginRecognitionCapture`/`endRecognitionCapture` 调用；
  - `JZFeatures/Sleep/**`、`JZFeatures/Shell/SidebarOverlay.swift`：只读快照/`SleepCopy`，不出现
    `NowPlayingPort` / `NowPlayingCenter` / `AudioOwner` / `AudioSessionPort`；
  - `ios-v3/App/**`：`AppContainer.swift`/`AppContainer+Sleep.swift`/`AppContainerRecognize.swift` 构造
    `AudioSessionLive(`、`NowPlayingCenter(`、`AudioSessionArbiter(`、传 `arbiter.nowPlayingPort(for:)`、
    `wireAudioOwners()` 调 `registerYielder(`、出现 `AudioOwner`/`NowPlayingPort`/`AudioSessionPort` 类型；
    `DemoSleep.swift` 若有 `AudioOwner` 演示也合法；
  - `ios-v3/UITests/**`、`**/Tests/**` 不扫描（其中 fake `AudioSessionPort`/`NowPlayingPort` conformance、
    `AudioOwnerArbitrating` 测试替身、`AVAudioSession`、`isSleeping`、`NowPlayingCenter(` 均不红）。

逃逸：违规同一行写 `// gate-g27-ok`，标记后**必须写理由**（如 `// gate-g27-ok 验收探针，M7 收口删除`）；
必须与违规同一行（写上一行不算），只写标记不写理由不算，写在字符串/多行字符串/块注释里的同形文本不算
注释逃逸，其它闸的逃逸标记（`gate-g26-ok` / `gate-g25-ok` / `gate-g24-ok` / `gate-g22-ok` 等）不放行 G27。
conformance 违规报在协议 token 所在行；多行 conformance 列表把逃逸标记写在该行。

不查什么（已知限制）：
  - 文本级，不是语义：`typealias A = AudioSessionArbiter; A(...)`、`let f = AudioSessionArbiter.init`、
    `typealias NP = NowPlayingCenter; NP(...)`、动态拼接、用 `@_exported`/包装类型改名换壳等别名/绕过抓不到；
  - conformance 只认 `actor/class/struct/enum/extension` 声明头的继承列表：`protocol X: AudioOwnerArbitrating`
    （协议继承，不是实现）、`@retroactive` 等特殊写法如不在继承列表位置抓不到；非 `AudioOwnerArbitrating`
    的新仲裁协议/新 owner 枚举（如 `SoundOwner`）抓不到（结构解仍是 App 只注入 `AudioOwnerArbitrating`）；
  - `AVAudioSession` 只按整词判：`AVAudioSessionPort` 之类自定义名也会红（有意从严）；`setCategory`/`setActive`
    只认整词调用/声明名（`session.setCategory`、`setActive(`），`AVAudioSession.sharedInstance().setCategory`
    的 `sharedInstance()` 本身不单独禁；`overrideOutputAudioPort` 只在 AudioSessionLive 合法（未单独禁）；
  - NowPlaying 写入只照类型/构造/conformance 抓：`NowPlayingCenter` 子类化/协议包装、通过 `NowPlayingPort`
    变量在 Feature 调用（Features 禁 `NowPlayingPort` 已覆盖）/在其它 Domain 调用（未禁）；`NowPlayingSystem`
    的直接系统调用在 `NowPlayingSystem.swift` 之外才红，`MPNowPlayingInfoCenter` 的字符串/注释不算；
    `NowPlayingPort` 的 `update/clear/commands` 调用点不归本闸（由 `PlaybackEngine`/arbiter + 单测
    `NowPlayingRoutingTests` 钉住路由语义）；
  - R3 反模式按整词/固定形态判：`isSleepingFlag`、`sleepModeActive`、`onWillStart_handler` 抓不到；
    `yieldToMusic(releaseSession` 只认该形态（`yieldToMusic()` / `yieldToMusic(reason: .music)` 合法）；
    `SleepAudioEngine.shared` 只认该整串（`SleepAudioEngine.make()`、`SleepLibrary.shared` 由 G05/其它规则管）；
  - R4 的 `beginRecognitionCapture`/`endRecognitionCapture` 只认整词调用（排除 `func` 声明）：把方法赋给
    闭包/别名再调用抓不到；`AudioSessionPort` 只禁 SleepEngine/Features，其它 Domain（Playback/Recognize）
    合法；`AudioOwner` 整词（`AudioOwnerArbitrating`/`AudioOwnerRouting` 不命中），把 owner 类型另起名字
    抓不到；
  - raw string（`#"..."#`）与正则字面量不做完整 Swift 词法（同 `gate_util` 口径）；闸只认文本，不区分
    `#if DEBUG` / Release 分支（与 G22/G23/G24/G25/G26 同口径）。

用法：python tools/gates/g27_audio_owner.py --root <repo>
退出码 0 = 绿，1 = 红，2 = 闸无法执行（`--root` 不存在等）。
"""
from __future__ import annotations

import re
import sys
from dataclasses import dataclass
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
    strip_comments_and_strings,
)

GATE_ID = "G27"
TITLE = "音频 owner / NowPlaying 第二源"
# 逃逸标记必须与违规同一行，且标记后要写理由（空理由不算逃逸）。
ESCAPE = re.compile(r"//\s*gate-g27-ok(?![A-Za-z0-9_-])(.*)$")

SCOPE_GLOBS = ("ios-v3/Packages/*/Sources", "ios-v3/App")

PACKAGES_SOURCES_PREFIX = "ios-v3/Packages/"
APP_PREFIX = "ios-v3/App/"
JZ_DOMAIN_MARK = "/Sources/JZDomain/"
JZ_AUDIO_MARK = "/Sources/JZAudio/"
JZ_FEATURES_MARK = "/Sources/JZFeatures/"

# ── 类型声明 conformance 解析 ────────────────────────────────────────────────
_DECL_RE = re.compile(r"\b(actor|class|struct|enum|extension)\s+([A-Za-z_][A-Za-z0-9_]*)")
# `class func` / `class var` 等不是类型声明；Swift 类型名也可能小写，但控制关键字必须排除。
_DECL_SKIP_NAMES = {"func", "var", "let", "subscript", "init", "deinit", "typealias", "associatedtype"}

# ── R1：唯一仲裁 ─────────────────────────────────────────────────────────────
_R1_ARBITER_CTOR = re.compile(r"\bAudioSessionArbiter\s*(?:\.\s*init\s*)?\(")
_R1_SESSION_LIVE_CTOR = re.compile(r"\bAudioSessionLive\s*(?:\.\s*init\s*)?\(")
_R1_YIELDER = re.compile(r"\bregisterYielder\s*\(")
_R1_ARBITER_TARGET = "AudioOwnerArbitrating"
_R1_SESSION_PORT_TARGET = "AudioSessionPort"

# ── R2：唯一会话配置 ─────────────────────────────────────────────────────────
_R2_AVAUDIOSESSION = re.compile(r"\bAVAudioSession\b")
_R2_SESSION_CONFIG = re.compile(r"\bsetCategory\b|\bsetActive\b")
_AUDIO_SESSION_SCOPE_FILES = {"AudioSessionLive.swift", "AudioSessionObserver.swift"}

# ── R3：NowPlaying 唯一写/路由 + 反模式 ─────────────────────────────────────
_R3_NOWPLAYING_CTOR = re.compile(r"\bNowPlayingCenter\s*(?:\.\s*init\s*)?\(")
_R3_NOWPLAYING_TYPE = re.compile(r"\bNowPlayingCenter\b")
_R3_FEATURES_NOWPLAYING = re.compile(r"\bNowPlayingPort\b|\bNowPlayingCenter\b")
_R3_MP_SYSTEM = re.compile(r"\bMPNowPlayingInfoCenter\b|\bMPRemoteCommandCenter\b")
_R3_NOWPLAYING_PORT_TARGET = "NowPlayingPort"
_R3_ANTIPATTERN = re.compile(
    r"\b(?:isSleeping|sleepPageVisible|onWillStart)\b"
    r"|yieldToMusic\s*\(\s*releaseSession"
    r"|SleepAudioEngine\s*\.\s*shared")

# ── R4：owner 错误用点 ───────────────────────────────────────────────────────
_R4_OWNER_TYPE = re.compile(r"\bAudioOwner\b")
_R4_CAPTURE_CALL = re.compile(r"\b(?:beginRecognitionCapture|endRecognitionCapture)\b")
_R4_SESSION_PORT = re.compile(r"\bAudioSessionPort\b")


@dataclass
class _Source:
    """一个被扫描的 Swift 文件及其分层归类。"""

    rel: str
    posix: str
    base: str
    raw: str
    tails: list[str]
    code: str
    in_app: bool
    in_packages: bool
    in_domain: bool
    in_audio: bool
    in_features: bool
    in_domain_audio: bool
    in_domain_sleep: bool
    is_arbiter: bool
    is_audio_session_live: bool
    is_audio_observer: bool
    is_nowplaying_center: bool
    is_nowplaying_system: bool
    is_recognize_capture_live: bool


# ---------------------------------------------------------------------------
# 公共：逃逸、类型声明解析
# ---------------------------------------------------------------------------

def _escaped(tails: list[str], line: int) -> bool:
    """同行 `// gate-g27-ok` 且后面有理由才算逃逸；裸标记、上一行、字符串里的同形文本都不算。"""
    tail = tails[line - 1] if 0 <= line - 1 < len(tails) else ""
    match = ESCAPE.search(tail)
    return match is not None and bool(match.group(1).strip())


def _report(violations: list[Violation], tails: list[str], rel: str, code: str,
            index: int, message: str) -> None:
    line = line_of(code, index)
    if _escaped(tails, line):
        return
    violations.append(Violation(path=rel, line=line, rule=GATE_ID, message=message))


def _type_conformances(code: str) -> list[tuple[str, str, int, int, str]]:
    """列出类型声明（actor/class/struct/enum/extension）的继承列表。

    返回 (声明关键字, 类型名, 声明起始 offset, 继承列表起始 offset, 继承列表文本)。
    只认带 `:` 的声明头（协议声明 `protocol X: ...` 不算 conformance）；泛型 `<...>` 与
    `where` 子句不算继承项；`class func`/`class var` 等控制关键字不当类型声明。
    """
    results: list[tuple[str, str, int, int, str]] = []
    for match in _DECL_RE.finditer(code):
        kind, name = match.group(1), match.group(2)
        if name in _DECL_SKIP_NAMES:
            continue
        index = match.end()
        paren = 0
        colon = -1
        end = -1
        while index < len(code):
            char = code[index]
            if char == "(":
                paren += 1
            elif char == ")":
                paren = max(0, paren - 1)
            elif paren == 0:
                if char == "<":
                    depth = 1
                    index += 1
                    while index < len(code) and depth:
                        if code[index] == "<":
                            depth += 1
                        elif code[index] == ">" and code[index - 1] != "-":
                            depth -= 1
                        index += 1
                    continue
                if char == ":" and colon < 0:
                    colon = index
                elif char == "{":
                    end = index
                    break
                elif char in "};":
                    break
            index += 1
        if end < 0 or colon < 0:
            continue
        conformances = code[colon + 1:end]
        where = re.search(r"\bwhere\b", conformances)
        if where:
            conformances = conformances[:where.start()]
        results.append((kind, name, match.start(), colon + 1, conformances))
    return results


def _is_func_declaration(code: str, start: int) -> bool:
    """`func name(` 是声明不是调用（协议要求/实现）；`func` 与名字之间可换行。"""
    prefix = code[max(0, start - 48):start]
    return re.search(r"\bfunc\s+$", prefix) is not None


def _scan_conformance(src: _Source, violations: list[Violation],
                      conformances: list[tuple[str, str, int, int, str]],
                      target: str, allowed: bool, message: str) -> None:
    for _kind, _name, _decl_start, conf_start, conf in conformances:
        for match in re.finditer(rf"\b{re.escape(target)}\b", conf):
            if allowed:
                continue
            _report(violations, src.tails, src.rel, src.code, conf_start + match.start(), message)


# ---------------------------------------------------------------------------
# 各规则扫描
# ---------------------------------------------------------------------------

def _scan_r1(src: _Source, violations: list[Violation],
             conformances: list[tuple[str, str, int, int, str]]) -> None:
    arbiter_allowed = src.in_domain_audio and src.base.startswith("AudioSessionArbiter")
    _scan_conformance(
        src, violations, conformances, _R1_ARBITER_TARGET, arbiter_allowed,
        "`AudioOwnerArbitrating` conformance 只许 `JZDomain/Audio/AudioSessionArbiter*.swift` —— "
        "音频 owner 仲裁只有一套（`AudioSessionArbiter`）；不得另起第二套 owner 状态/仲裁器"
        "（FR-PLAY-014 / FR-SLEEP-006 / NFR-ARCH-001 / G27 R1）；确需特例请在同一行标 // gate-g27-ok 并写理由")
    for match in _R1_ARBITER_CTOR.finditer(src.code):
        if src.in_app or arbiter_allowed:
            continue
        _report(violations, src.tails, src.rel, src.code, match.start(),
                "`AudioSessionArbiter(` 只在 App 组合根或 `AudioSessionArbiter*.swift` 自身 —— 唯一仲裁器"
                "只由 App 构造并注入 SleepEngine/PlaybackEngine/Recognize（FR-PLAY-014 / FR-SLEEP-006 / "
                "NFR-ARCH-001 / G27 R1）；确需特例请在同一行标 // gate-g27-ok 并写理由")
    session_port_allowed = (src.is_audio_session_live
                            or (src.in_domain_audio and src.base.startswith("AudioSessionArbiter")))
    _scan_conformance(
        src, violations, conformances, _R1_SESSION_PORT_TARGET, session_port_allowed,
        "`AudioSessionPort` conformance 只许 `JZAudio/AudioSessionLive.swift` 或 "
        "`AudioSessionArbiter*.swift` —— 会话端口只由 `AudioSessionLive`（真配置）与仲裁器实现；"
        "不得在 SleepMixer/Feature/Domain/App 另造第二套 session 实现（FR-PLAY-014 / FR-SLEEP-006 / "
        "NFR-ARCH-001 / G27 R1）；确需特例请在同一行标 // gate-g27-ok 并写理由")
    for match in _R1_SESSION_LIVE_CTOR.finditer(src.code):
        if src.in_app or src.is_audio_session_live:
            continue
        _report(violations, src.tails, src.rel, src.code, match.start(),
                "`AudioSessionLive(` 只在 App 组合根或 `AudioSessionLive.swift` 自身 —— 会话配置实现只由 "
                "App 构造一次并包给 `AudioSessionArbiter`（FR-PLAY-014 / NFR-ARCH-001 / G27 R1）；"
                "确需特例请在同一行标 // gate-g27-ok 并写理由")
    for match in _R1_YIELDER.finditer(src.code):
        if _is_func_declaration(src.code, match.start()):
            continue
        if src.in_app or arbiter_allowed:
            continue
        _report(violations, src.tails, src.rel, src.code, match.start(),
                "`registerYielder(` 只在 App 组合根或 `AudioSessionArbiter*.swift` 调用 —— owner 让位回调"
                "只在 `wireAudioOwners()` 注册一次（music→pause、sleep→yieldToMusic、recognize→cancel）；"
                "其它层不得自行注册/篡改让位链（FR-PLAY-014 / FR-SLEEP-006 / G27 R1）；"
                "确需特例请在同一行标 // gate-g27-ok 并写理由")


def _scan_r2(src: _Source, violations: list[Violation]) -> None:
    session_allowed = src.in_audio and src.base in _AUDIO_SESSION_SCOPE_FILES
    for match in _R2_AVAUDIOSESSION.finditer(src.code):
        if session_allowed:
            continue
        _report(violations, src.tails, src.rel, src.code, match.start(),
                "`AVAudioSession` 只许出现在 `JZAudio/AudioSessionLive.swift`（唯一配置点）与 "
                "`JZAudio/AudioSessionObserver.swift`（只读通知/路由）—— SleepMixer/Feature/Domain/其它"
                "适配器不得碰系统会话（旧版 sleep 自己配 session 的历史债；FR-PLAY-014 / FR-SLEEP-006 / "
                "G27 R2）；确需特例请在同一行标 // gate-g27-ok 并写理由")
    config_allowed = src.is_audio_session_live
    for match in _R2_SESSION_CONFIG.finditer(src.code):
        if config_allowed:
            continue
        _report(violations, src.tails, src.rel, src.code, match.start(),
                f"`{match.group(0)}` 只许在 `JZAudio/AudioSessionLive.swift` —— 会话分类/激活唯一配置点；"
                "SleepMixer/Feature/Domain/Observer/App 都不配 session（`SleepMixerLive` 只发事件、"
                "不 setCategory/setActive；FR-PLAY-014 / FR-SLEEP-006 / G27 R2）；"
                "确需特例请在同一行标 // gate-g27-ok 并写理由")


def _scan_r3(src: _Source, violations: list[Violation],
             conformances: list[tuple[str, str, int, int, str]]) -> None:
    # Features：禁 NowPlayingPort / NowPlayingCenter（覆盖类型/构造）。
    if src.in_features:
        for match in _R3_FEATURES_NOWPLAYING.finditer(src.code):
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    f"JZFeatures 出现 `{match.group(0)}` —— Feature 只读 `SleepSnapshot`/`SleepModel`、"
                    "经 `SleepServing` 发命令，不碰 `NowPlayingPort`/`NowPlayingCenter`（锁屏由 arbiter "
                    "按 owner 路由；FR-SLEEP-006 / NFR-ARCH-005 / G27 R3）；"
                    "确需特例请在同一行标 // gate-g27-ok 并写理由")
    else:
        for match in _R3_NOWPLAYING_TYPE.finditer(src.code):
            if src.in_app or src.in_audio:
                continue
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    "`NowPlayingCenter` 类型只许在 App 组合根或 `JZAudio/**` —— 锁屏唯一写入者是 "
                    "`NowPlayingCenter`，Sleep/Playback/Recognize 只拿按 owner 过滤的 `NowPlayingPort`"
                    "（旧 2.4.110：音乐/助眠各写锁屏；FR-SLEEP-006 / FR-PLAY-009 / G27 R3）；"
                    "确需特例请在同一行标 // gate-g27-ok 并写理由")
    # JZAudio 内非 NowPlayingCenter.swift 文件不得构造 NowPlayingCenter（App/JZAudio 之外的构造由
    # 上面的类型规则或 Features 规则覆盖；避免同一 token 三重报）。
    if src.in_audio and not src.is_nowplaying_center:
        for match in _R3_NOWPLAYING_CTOR.finditer(src.code):
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    "`NowPlayingCenter(` 只在 App 组合根或 `NowPlayingCenter.swift` 自身构造 —— 不得在 "
                    "SleepMixer/SleepAsset/其它 JZAudio 适配器里另造一个锁屏写入器（旧 2.4.110；"
                    "FR-SLEEP-006 / FR-PLAY-009 / G27 R3）；确需特例请在同一行标 // gate-g27-ok 并写理由")
    mp_allowed = src.is_nowplaying_system
    for match in _R3_MP_SYSTEM.finditer(src.code):
        if mp_allowed:
            continue
        _report(violations, src.tails, src.rel, src.code, match.start(),
                f"`{match.group(0)}` 只在 `JZAudio/NowPlayingSystem.swift` —— MediaPlayer 系统面薄适配"
                "唯一落点；其它文件不得直接写 MPNowPlayingInfoCenter/装 MPRemoteCommandCenter 处理器"
                "（远程命令必须经 `NowPlayingCenter` → `AudioSessionArbiter` 按 owner 路由；FR-SLEEP-006 / "
                "G27 R3）；确需特例请在同一行标 // gate-g27-ok 并写理由")
    nowplaying_port_allowed = (src.is_nowplaying_center
                               or (src.in_domain_audio and src.base.startswith("AudioSessionArbiter")))
    _scan_conformance(
        src, violations, conformances, _R3_NOWPLAYING_PORT_TARGET, nowplaying_port_allowed,
        "`NowPlayingPort` conformance 只许 `NowPlayingCenter.swift` 或 `AudioSessionArbiter*.swift` —— "
        "锁屏端口只由 `NowPlayingCenter`（系统写入）与仲裁器的 scoped 端口（按 owner 过滤）实现；"
        "不得在 Sleep/Feature/Domain/App 另造第二份 `NowPlayingPort`（FR-SLEEP-006 / FR-PLAY-009 / "
        "NFR-ARCH-001 / G27 R3）；确需特例请在同一行标 // gate-g27-ok 并写理由")
    for match in _R3_ANTIPATTERN.finditer(src.code):
        _report(violations, src.tails, src.rel, src.code, match.start(),
                f"产品源码出现音频 owner 反模式 `{match.group(0).strip()}` —— owner 只由 "
                "`AudioSessionArbiter` 裁决；不得用 `isSleeping`/`sleepPageVisible` 跨模块标志、"
                "`onWillStart` 式回调、`yieldToMusic(releaseSession`（会让刚激活的会话被撤掉）或旧单例 "
                "`SleepAudioEngine.shared` 绕过仲裁（D3 / FR-SLEEP-006 / FR-PLAY-014 / 2.4.110/2.4.111 教训 / "
                "G27 R3）；确需特例请在同一行标 // gate-g27-ok 并写理由")


def _scan_r4(src: _Source, violations: list[Violation]) -> None:
    owner_allowed = (src.in_domain_audio or src.in_domain_sleep or src.in_app or src.in_audio)
    for match in _R4_OWNER_TYPE.finditer(src.code):
        if owner_allowed:
            continue
        if src.in_features:
            message = ("JZFeatures 出现 `AudioOwner` —— Feature 不禁/不读/不传 owner；只读 `SleepSnapshot` "
                       "并经 `SleepServing` 发命令，owner 由 `SleepEngine`/`AudioSessionArbiter` 管"
                       "（FR-SLEEP-006 / NFR-ARCH-005 / G27 R4）；"
                       "确需特例请在同一行标 // gate-g27-ok 并写理由")
        else:
            message = ("`AudioOwner` 类型只许在 `JZDomain/Audio/**`（枚举/仲裁）、`JZDomain/Sleep/**`"
                       "（引擎端口）、App 组合根、`JZAudio/**`（仲裁/演示）—— 其它层不得引用/自造 owner "
                       "类型（FR-SLEEP-006 / NFR-ARCH-002 / G27 R4）；"
                       "确需特例请在同一行标 // gate-g27-ok 并写理由")
        _report(violations, src.tails, src.rel, src.code, match.start(), message)
    capture_allowed = (
        (src.in_audio and src.base in {"RecognizeAudioCaptureLive.swift", "AudioSessionLive.swift"})
        or (src.in_domain_audio and src.base.startswith("AudioSessionArbiter")))
    for match in _R4_CAPTURE_CALL.finditer(src.code):
        if _is_func_declaration(src.code, match.start()):
            continue
        if capture_allowed:
            continue
        _report(violations, src.tails, src.rel, src.code, match.start(),
                f"`{match.group(0)}` 调用只许在 `RecognizeAudioCaptureLive.swift`、"
                "`AudioSessionArbiter*.swift`、`AudioSessionLive.swift` —— 识曲采集会话必须经 "
                "`RecognizeAudioCaptureLive` → `AudioSessionArbiter`（owner `.recognize`）转发；"
                "SleepEngine/Features/App 不得直接开始/结束采集会话（FR-REC-002 / FR-SLEEP-006 / "
                "G27 R4）；确需特例请在同一行标 // gate-g27-ok 并写理由")
    if src.in_domain_sleep or src.in_features:
        for match in _R4_SESSION_PORT.finditer(src.code):
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    "SleepEngine / Features 出现 `AudioSessionPort` —— SleepEngine 只拿 "
                    "`AudioOwnerArbitrating`（acquire/release/currentOwner/registerYielder）+ 注入的 "
                    "mixer/scheduler；会话激活/释放由 arbiter 统一裁决，引擎不直接持 session 端口"
                    "（FR-SLEEP-006 / NFR-ARCH-005 / G27 R4）；"
                    "确需特例请在同一行标 // gate-g27-ok 并写理由")


# ---------------------------------------------------------------------------
# 扫描入口
# ---------------------------------------------------------------------------

def _classify(rel: str, raw: str, tails: list[str], code: str) -> _Source:
    posix = "/" + rel
    base = rel.rsplit("/", 1)[-1]
    in_app = rel.startswith(APP_PREFIX)
    in_packages = rel.startswith(PACKAGES_SOURCES_PREFIX)
    in_domain = JZ_DOMAIN_MARK in posix
    in_audio = JZ_AUDIO_MARK in posix
    in_features = JZ_FEATURES_MARK in posix
    in_domain_audio = in_domain and "/Audio/" in posix
    in_domain_sleep = in_domain and "/Sleep/" in posix
    return _Source(
        rel=rel, posix=posix, base=base, raw=raw, tails=tails, code=code,
        in_app=in_app, in_packages=in_packages, in_domain=in_domain,
        in_audio=in_audio, in_features=in_features,
        in_domain_audio=in_domain_audio, in_domain_sleep=in_domain_sleep,
        is_arbiter=in_domain_audio and base.startswith("AudioSessionArbiter"),
        is_audio_session_live=in_audio and base == "AudioSessionLive.swift",
        is_audio_observer=in_audio and base == "AudioSessionObserver.swift",
        is_nowplaying_center=in_audio and base == "NowPlayingCenter.swift",
        is_nowplaying_system=in_audio and base == "NowPlayingSystem.swift",
        is_recognize_capture_live=in_audio and base == "RecognizeAudioCaptureLive.swift",
    )


def scan(root: Path, _opts) -> ScanResult:
    files = iter_swift_files(root, SCOPE_GLOBS)
    violations: list[Violation] = []

    for path in files:
        raw = read_text(path)
        if not raw:
            continue
        rel = relative(root, path)
        tails = comment_tails(raw)
        code = strip_comments_and_strings(raw)
        src = _classify(rel, raw, tails, code)
        conformances = _type_conformances(code)

        _scan_r1(src, violations, conformances)
        _scan_r2(src, violations)
        _scan_r3(src, violations, conformances)
        _scan_r4(src, violations)

    violations.sort(key=lambda item: (item.path, item.line))
    return ScanResult(violations, f"扫描 {len(files)} 个 Swift 文件")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
