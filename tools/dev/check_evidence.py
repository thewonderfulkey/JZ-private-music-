#!/usr/bin/env python3
"""判据第 3 条：截图对得上（证据包）。

本机没有 Xcode，截图只能在真机上出，所以这条**不做像素对比**，只回答一个问题：
"这一轮改完之后，到底有没有留下截图/录屏证据？"

- 找仓库里最近的截图/录屏（.png/.jpg/.mp4），包括 .build/、work/、根目录；
- 和 HEAD 的提交时间比：证据比代码旧 → 提示"本轮还没截图"（WARN）；
- 永远退出 0（不阻塞）。真机截图对不对，由人在出包闸上签（"人只签判据"）。

用法：python3 tools/dev/check_evidence.py
"""
from __future__ import annotations

import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
EXTS = {".png", ".jpg", ".jpeg", ".mp4", ".mov"}
SKIP_DIRS = {".git", "node_modules", "build", "DerivedData", "Pods", "services", "archive", "releases"}


def head_time() -> float:
    try:
        out = subprocess.run(
            ["git", "-C", str(ROOT), "log", "-1", "--format=%ct"],
            capture_output=True, text=True, check=True,
        ).stdout.strip()
        return float(out)
    except Exception:
        return 0.0


def newest_evidence() -> tuple[Path | None, float]:
    best: Path | None = None
    best_t = 0.0
    for p in ROOT.rglob("*"):
        if p.suffix.lower() not in EXTS:
            continue
        if any(part in SKIP_DIRS for part in p.parts):
            continue
        try:
            t = p.stat().st_mtime
        except OSError:
            continue
        if t > best_t:
            best, best_t = p, t
    return best, best_t


def main() -> int:
    commit_t = head_time()
    path, shot_t = newest_evidence()

    if path is None:
        print("WARN  仓库里没有任何截图/录屏 —— 本轮证据包为空（本机无 Xcode，需真机补）")
        return 0

    age_h = (time.time() - shot_t) / 3600
    rel = path.relative_to(ROOT).as_posix()
    print(f"最新证据：{rel}（{age_h:.1f} 小时前）")

    if commit_t and shot_t < commit_t:
        print("WARN  最新证据比 HEAD 提交还旧 —— 这轮改完还没截图，出包前要补")
    else:
        print("OK    证据不旧于 HEAD")

    print("NOTE  像素是否对得上由人在真机出包闸上签（本机不判）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
