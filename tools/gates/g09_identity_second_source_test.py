#!/usr/bin/env python3
"""G09 的考试：白名单之外另写身份原语必须红；调用 IdentityEngine / 普通 contains 必须绿。

用法：python tools/gates/g09_identity_second_source_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g09_identity_second_source.py")

RED_FUNC = """import Foundation

enum WeirdMatch {
    static func normTitle(_ raw: String) -> String { raw.lowercased() }
}
"""

RED_TYPE = """import Foundation

enum IdentityVerdict {
    case same
    case different
}
"""

RED_CONTAINS = """import Foundation

func looksSame(title: String, other: String) -> Bool { title.lowercased().contains(other) }
"""

RED_SIMILARITY = """import Foundation

enum Ranking {
    static func titleSimilarity(_ a: String, _ b: String) -> Double { 0 }
}
"""

GREEN_CALL = """import Foundation
import JZCore

func matchesRecording(_ a: RecordingRef, _ b: RecordingRef) -> Bool {
    IdentityEngine.verdict(a, b).isSame
}

func twoTitlesShare(_ left: String, _ right: String) -> Bool {
    left.contains(right)
}
"""

GREEN_WHITELIST = """import Foundation

public enum IdentityEngine {
    public static func normTitle(_ raw: String) -> String { raw }
}
"""

GREEN_ESCAPE = """import Foundation

func normalizedKey(_ raw: String) -> String { raw } // gate-g09-ok 迁移期例外
"""


def _force_utf8() -> None:
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding="utf-8", errors="replace")  # type: ignore[attr-defined]
        except Exception:
            pass


def _run(root: Path) -> tuple[int, str]:
    proc = subprocess.run(
        [sys.executable, str(GATE), "--root", str(root)],
        capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=120,
    )
    return proc.returncode, proc.stdout + proc.stderr


def _write(root: Path, rel: str, text: str) -> None:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def _check_red(failures: list[str], name: str, rel: str, sample: str, needle: str) -> None:
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, rel, sample)
        code, out = _run(root)
        if code != 1:
            failures.append(f"{name} 没红：exit={code}\n{out[:600]}")
        elif needle not in out:
            failures.append(f"{name} 抓错位置，缺 {needle}\n{out[:600]}")


def _check_green(failures: list[str], name: str, rel: str, sample: str) -> None:
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, rel, sample)
        code, out = _run(root)
        if code != 0:
            failures.append(f"{name} 误报：exit={code}\n{out[:600]}")


def main() -> int:
    _force_utf8()
    failures: list[str] = []

    base = "ios-v3/Packages/JZCoreKit/Sources"
    _check_red(failures, "FeaturesNormTitle", f"{base}/JZDomain/WeirdMatch.swift",
               RED_FUNC, "[G09]")
    _check_red(failures, "SecondVerdictType", f"{base}/JZDomain/SecondVerdict.swift",
               RED_TYPE, "[G09]")
    _check_red(failures, "ContainsIdentity", f"{base}/JZDomain/Matches.swift",
               RED_CONTAINS, "lowercased()")
    _check_red(failures, "SecondSimilarity", f"{base}/JZDomain/Ranking.swift",
               RED_SIMILARITY, "[G09]")
    _check_green(failures, "CallIdentityEngine", f"{base}/JZDomain/Calls.swift", GREEN_CALL)
    _check_green(failures, "WhitelistedIdentity",
                 f"{base}/JZCore/Identity.swift", GREEN_WHITELIST)
    _check_green(failures, "EscapedNormalized", f"{base}/JZDomain/Escaped.swift", GREEN_ESCAPE)

    if failures:
        print("❌ G09 的考试没过：")
        for failure in failures:
            print("   · " + failure.splitlines()[0])
            for line in failure.splitlines()[1:]:
                print("     " + line)
        return 1

    print("✅ G09 考试全过（白名单外定义 normTitle/IdentityVerdict/titleSimilarity/"
          "lowercased+contains 红；调用 IdentityEngine·白名单文件·同行逃逸 绿）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
