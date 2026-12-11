#!/usr/bin/env python3
"""UI 测试闸的考试：闸自己坏了要红。

跑法：python3 tools/ios/uitest_gate_test.py
退出码 0 = 全部样本符合预期；1 = 有样本判错。
"""

from __future__ import annotations

import sys

from uitest_gate import EXPECTED_TESTS, check

SUITE = "JZMusicHelperUITests.JZMusicHelperUITests"


def fake_log(results: dict[str, str], succeeded: bool = True) -> str:
    """按 xcodebuild 的真实格式拼一份日志。"""
    lines: list[str] = []
    for name, outcome in results.items():
        lines.append(f"Test Case '-[{SUITE} {name}]' started.")
        lines.append(f"Test Case '-[{SUITE} {name}]' {outcome} (12.345 seconds).")
    lines.append("** TEST SUCCEEDED **" if succeeded else "** TEST FAILED **")
    return "\n".join(lines) + "\n"


def all_pass() -> dict[str, str]:
    return {name: "passed" for name in EXPECTED_TESTS}


def expect(name: str, text: str, exit_code: str | None, should_pass: bool,
           must_mention: str | None = None) -> bool:
    problems = check(text, exit_code)
    ok = (not problems) if should_pass else bool(problems)
    if ok and must_mention is not None:
        ok = any(must_mention in problem for problem in problems)
    mark = "✓" if ok else "✗"
    detail = "通过" if not problems else f"{len(problems)} 条问题"
    print(f"  {mark} {name}（{detail}）")
    if not ok:
        for problem in problems:
            print(f"      - {problem}")
    return ok


def main() -> int:
    failures = 0

    print("UI 测试闸考试：")
    if not expect("10 条全过 → 放行", fake_log(all_pass()), "0", True):
        failures += 1

    broken = all_pass()
    broken["test04SearchPlayPauseNext"] = "failed"
    if not expect("一条失败 → 红，并点名 test04", fake_log(broken, succeeded=False), "0", False,
                  "test04SearchPlayPauseNext"):
        failures += 1

    skipped = all_pass()
    skipped["test04SearchPlayPauseNext"] = "skipped"
    if not expect("一条跳过 → 红（跳过 = 没验）", fake_log(skipped), "0", False,
                  "skipped"):
        failures += 1

    missing = all_pass()
    del missing["test05FavoriteRoundTrip"]
    if not expect("少一条用例 → 红（没跑到）", fake_log(missing), "0", False,
                  "test05FavoriteRoundTrip"):
        failures += 1

    extra = all_pass()
    extra["test99Surprise"] = "passed"
    if not expect("多一条未登记用例 → 红（清单没同步）", fake_log(extra), "0", False,
                  "test99Surprise"):
        failures += 1

    if not expect("每条都 passed 但 TEST FAILED（teardown 崩）→ 红", fake_log(all_pass(), succeeded=False),
                  "0", False, "TEST SUCCEEDED"):
        failures += 1

    if not expect("退出码非 0 → 红（哪怕日志写着全过）", fake_log(all_pass()), "65", False,
                  "UITEST_EXIT=65"):
        failures += 1

    if not expect("空日志 → 红且 10 条全点名", "", "0", False, "test01LaunchAndAllTabs"):
        failures += 1

    print()
    if failures:
        print(f"✘ {failures} 个样本判错：闸不可信")
        return 1
    print("✅ 8 个样本全部符合预期：全过=绿、失败/跳过/没跑/退出码非 0=红")
    return 0


if __name__ == "__main__":
    sys.exit(main())
