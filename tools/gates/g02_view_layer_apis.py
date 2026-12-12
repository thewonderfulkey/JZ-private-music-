#!/usr/bin/env python3
"""G02 视图层禁用 API（NFR-ARCH-005；架构 §2.1 / §7.5 / §8.8）。

抓什么：视图层（JZFeatures / JZUI）直接碰网络、文件、系统时间、存储或实现层 import。
为什么编译器管不了：这些都在同一个 target 里，目录边界没有编译期强制力（§11.4）。

扫描范围（只有这两处）：
  - ios-v3/Packages/JZMusicUI/Sources/JZFeatures/**
  - ios-v3/Packages/JZMusicUI/Sources/JZUI/**

可执行口径：去注释、去字符串后，出现下列任一 token 即红：
  import AVFoundation / import UIKit / import WebKit /
  import JZNetwork / import JZPlatform / import JZAudio
  URLSession / URL(string: / FileManager / UserDefaults / Timer
（按整词匹配，`PlaybackTimer` 这类自定义名字不算；字符串和注释里的不算。）
允许：import SwiftUI / JZCore / JZDomain / JZUI —— 视图只调 Domain 的协议与用例。

逃逸标记：违规同一行写 `// gate-g02-ok`（必须同一行）。

用法：python tools/gates/g02_view_layer_apis.py --root <repo>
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
    main_gate,
    read_text,
    relative,
    strip_comments_and_strings,
)

GATE_ID = "G02"
TITLE = "视图层禁用 API"
ESCAPE = re.compile(r"//\s*gate-g02-ok")

SCOPE_GLOBS = (
    "ios-v3/Packages/JZMusicUI/Sources/JZFeatures",
    "ios-v3/Packages/JZMusicUI/Sources/JZUI",
)

# token -> 为什么禁（消息里直接说清楚，下一个人不用翻文档）
FORBIDDEN: list[tuple[re.Pattern[str], str]] = [
    (
        re.compile(r"\bimport\s+AVFoundation\b"),
        "import AVFoundation：视图不做业务，音频只在 JZAudio 实现里碰",
    ),
    (
        re.compile(r"\bimport\s+UIKit\b"),
        "import UIKit：视图层只许 SwiftUI；需要 UIKit 行为就做成 JZUI 组件/修饰符",
    ),
    (
        re.compile(r"\bimport\s+WebKit\b"),
        "import WebKit：网页/识曲桥属于实现层（JZPlatform），视图看不到",
    ),
    (
        re.compile(r"\bimport\s+JZNetwork\b"),
        "import JZNetwork：视图看不到网络实现，只调 JZDomain 的协议/用例",
    ),
    (
        re.compile(r"\bimport\s+JZPlatform\b"),
        "import JZPlatform：视图看不到平台实现，只调 JZDomain 的协议/用例",
    ),
    (
        re.compile(r"\bimport\s+JZAudio\b"),
        "import JZAudio：视图看不到音频实现，只调 JZDomain 的协议/用例",
    ),
    (
        re.compile(r"\bURLSession\b"),
        "URLSession：视图不碰网络；取流/请求走 Domain 引擎",
    ),
    (
        re.compile(r"\bURL\s*\(\s*string\s*:"),
        "URL(string:：视图不拼 URL/查询串/流地址（旧版门禁失守的根源）",
    ),
    (
        re.compile(r"\bFileManager\b"),
        "FileManager：文件只有一个真值源（JZPlatform 的 FileStore），视图不直读",
    ),
    (
        re.compile(r"\bUserDefaults\b"),
        "UserDefaults：设置只走 SettingsStore，其余本地状态只走 LocalState",
    ),
    (
        re.compile(r"\bTimer\b"),
        "Timer：业务时序不用定时器；需要时间走 Domain 的 Deadline/TimeBudget",
    ),
]


def scan(root: Path, _opts) -> ScanResult:
    files = iter_swift_files(root, SCOPE_GLOBS)
    violations: list[Violation] = []

    for path in files:
        rel = relative(root, path)
        raw = read_text(path)
        if not raw:
            continue
        raw_lines = raw.splitlines()
        code_lines = strip_comments_and_strings(raw).splitlines()
        for index, code in enumerate(code_lines):
            raw_line = raw_lines[index] if index < len(raw_lines) else ""
            if ESCAPE.search(raw_line):
                continue
            reasons = [message for pattern, message in FORBIDDEN if pattern.search(code)]
            if not reasons:
                continue
            violations.append(
                Violation(
                    path=rel,
                    line=index + 1,
                    rule=GATE_ID,
                    message=(
                        "；".join(reasons)
                        + "。视图只读模型、只发命令；确需特例在同一行标 // gate-g02-ok"
                    ),
                )
            )
    return ScanResult(violations, f"扫描 {len(files)} 个 Swift 文件")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
