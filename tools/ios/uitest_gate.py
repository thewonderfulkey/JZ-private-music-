#!/usr/bin/env python3
"""模拟器 UI 测试闸：xcodebuild 日志 → 这一轮走查算不算「真跑过」。

为什么要有这道闸（2026-12-11）：
  CI 里原来 UI 测试失败只打 `::warning::`，job 照样绿；而用例本身有 7/10 只断言
  「App 还在前台」。两件事叠在一起，「模拟器走查通过」可以什么都没验就成立。
  这道闸把口径固定成三条：
    1. 清单里的 10 条用例必须都出现在日志里（没跑到 = 不过）；
    2. 每条只能是 passed（failed / skipped 都不过；跳过 = 没验）；
    3. xcodebuild 必须打印 ** TEST SUCCEEDED **，且退出码为 0。

用法：
    python3 tools/ios/uitest_gate.py build/uitest.log [UITEST_EXIT]

退出码：0 = 过；1 = 不过（逐条打印哪条不过）；2 = 用法错误。
"""

from __future__ import annotations

import re
import sys

EXPECTED_TESTS = (
    "test01LaunchAndAllTabs",
    "test02ScrollEveryTab",
    "test03EmptySearch",
    "test04SearchPlayPauseNext",
    "test05FavoriteRoundTrip",
    "test06SettingsAppearance",
    "test07RapidTabSwitches",
    "test08BackgroundResume",
    "test09Sidebar",
    "test10MiniPlayer",
    "test11BiliRowIdentity",
    "test12SearchDoesNotPrefillResult",
    "test13LocalSearchKeepsFocus",
    "test14PlaylistShuffleWhileLoading",
)

CASE_RE = re.compile(
    r"Test Case '-\[JZMusicHelperUITests\.JZMusicHelperUITests (\w+)\]' (passed|failed|skipped)"
)


def outcomes_by_test(text: str) -> dict[str, list[str]]:
    """日志里每条用例出现过的结果（同一用例可能重跑，按出现顺序）。"""
    outcomes: dict[str, list[str]] = {}
    for match in CASE_RE.finditer(text):
        outcomes.setdefault(match.group(1), []).append(match.group(2))
    return outcomes


def check(text: str, exit_code: str | None = None,
          expected: tuple[str, ...] = EXPECTED_TESTS) -> list[str]:
    """返回问题列表；空列表 = 这道闸过了。"""
    problems: list[str] = []
    outcomes = outcomes_by_test(text)

    for name in expected:
        seen = outcomes.get(name, [])
        if not seen:
            problems.append(f"{name}: 没跑到（日志里没有 Test Case 行）")
        elif "failed" in seen:
            problems.append(f"{name}: failed")
        elif "skipped" in seen:
            problems.append(f"{name}: skipped（跳过 = 没验，按不过算）")
        elif seen[-1] != "passed":
            problems.append(f"{name}: {seen[-1]}")

    for name in sorted(set(outcomes) - set(expected)):
        problems.append(f"{name}: 不在清单里的用例（测试文件加了用例，清单没同步）")

    if "** TEST SUCCEEDED **" not in text:
        problems.append("xcodebuild 没有打印 ** TEST SUCCEEDED **")

    if exit_code is not None and str(exit_code).strip() != "0":
        problems.append(f"UITEST_EXIT={exit_code}")

    return problems


def table(text: str, expected: tuple[str, ...] = EXPECTED_TESTS) -> list[str]:
    outcomes = outcomes_by_test(text)
    rows = []
    for name in expected:
        seen = outcomes.get(name, [])
        if not seen:
            state = "未跑"
        elif "failed" in seen:
            state = "FAIL"
        elif "skipped" in seen:
            state = "SKIP"
        else:
            state = "PASS"
        rows.append(f"  {state:4}  {name}")
    return rows


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        print("用法: python3 tools/ios/uitest_gate.py <xcodebuild 日志> [UITEST_EXIT]")
        return 2
    path = argv[1]
    exit_code = argv[2] if len(argv) > 2 else None

    try:
        with open(path, encoding="utf-8", errors="replace") as handle:
            text = handle.read()
    except OSError as error:
        print(f"✘ 读不到 UI 测试日志 {path}: {error}")
        return 1

    rows = table(text)
    problems = check(text, exit_code)

    print("UI 测试用例：")
    print("\n".join(rows))

    if problems:
        print(f"\n✘ UI 测试闸不过（{len(problems)} 条）：")
        for problem in problems:
            print(f"  - {problem}")
        return 1

    print(f"\n✅ UI 测试闸通过：{len(EXPECTED_TESTS)}/{len(EXPECTED_TESTS)} 真跑，0 失败，0 跳过")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
