#!/usr/bin/env python3
"""G16 的考试：绕过 QueueFactory / 只播一首的入口必须红；整列入口必须绿。

用法：python tools/gates/g16_queue_entry_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g16_queue_entry.py")

RED_CTOR = """import Foundation
import JZCore

func buildSingle(_ track: DisplayedTrack) -> PlayQueue {
    PlayQueue(items: [track], origin: .search)
}
"""

RED_HELPER = """import Foundation
import JZCore

func playSingle(_ track: DisplayedTrack) async {}
"""

RED_ENTRY = """import Foundation
import JZCore

func play(song: DisplayedTrack) async {}
"""

RED_UNDERSCORE_ENTRY = """import Foundation
import JZCore

func play(_ track: Track) async {}
"""

GREEN_FACTORY = """import Foundation
import JZCore

func start(_ visible: [DisplayedTrack], tapped: TrackID) async -> PlayQueue? {
    QueueFactory.make(visible: visible, tapped: tapped, origin: .search)
}
"""

GREEN_LIST_ENTRY = """import Foundation
import JZCore

func playAll(_ visible: [DisplayedTrack], origin: QueueOrigin) async {}
"""

GREEN_WHITELIST = """import Foundation

public struct PlayQueue {
    fileprivate init(items: [DisplayedTrack], origin: QueueOrigin) {}
}

public enum QueueFactory {
    public static func make(visible: [DisplayedTrack], tapped: TrackID,
                            origin: QueueOrigin) -> PlayQueue? { nil }
}
"""

GREEN_ESCAPE = """import Foundation
import JZCore

func playSingleLegacy(_ track: DisplayedTrack) async {} // gate-g16-ok 迁移期例外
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

    _check_red(failures, "ManualQueue", f"{base}/JZDomain/Single.swift",
               RED_CTOR, "[G16]")
    _check_red(failures, "PlaySingleHelper", f"{base}/JZDomain/Helper.swift",
               RED_HELPER, "playSingle")
    _check_red(failures, "SingleSongEntry", f"{base}/JZDomain/Entry.swift",
               RED_ENTRY, "[G16]")
    _check_red(failures, "UnderscoreSingleEntry", f"{base}/JZDomain/Entry2.swift",
               RED_UNDERSCORE_ENTRY, "[G16]")

    _check_green(failures, "QueueFactoryCall", f"{base}/JZDomain/Call.swift", GREEN_FACTORY)
    _check_green(failures, "WholeColumnEntry", f"{base}/JZDomain/All.swift", GREEN_LIST_ENTRY)
    _check_green(failures, "WhitelistedPlayback",
                 f"{base}/JZCore/Playback.swift", GREEN_WHITELIST)
    _check_green(failures, "EscapedHelper", f"{base}/JZDomain/Escape.swift", GREEN_ESCAPE)

    if failures:
        print("❌ G16 的考试没过：")
        for failure in failures:
            print("   · " + failure.splitlines()[0])
            for line in failure.splitlines()[1:]:
                print("     " + line)
        return 1

    print("✅ G16 考试全过（手工造 PlayQueue / playSingle / 只收一首的入口 红；"
          "QueueFactory·整列入口·白名单·同行逃逸 绿）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
