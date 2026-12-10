#!/usr/bin/env python3
"""按 Feature Map 在真机上走一遍用户路径，每步截图。

⚠️ 会占用手机屏幕（HID 点击是真的点在当前前台）。只在用户明确说"现在可以占用手机"时跑。

用法：
    python tools/dev/device-walk.py --path all-tabs --round 2.4.223
    python tools/dev/device-walk.py --path open-settings --round 2.4.223 --launch

产出：evidence/<round>/walk/<step>.png + walk.json（每步的时间、坐标、截图 sha256）

依赖：pip install pymobiledevice3（已装）
"""
from __future__ import annotations

import argparse
import hashlib
import json
import subprocess
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BUNDLE = "com.jz.musichelper"


def pmd(*args: str, timeout: int = 120) -> subprocess.CompletedProcess:
    return subprocess.run(
        [sys.executable, "-m", "pymobiledevice3", "developer", "core-device", *args],
        capture_output=True, text=True, timeout=timeout,
    )


def tap(x: float, y: float) -> None:
    r = pmd("hid", "tap", f"{x:.4f}", f"{y:.4f}")
    if r.returncode != 0:
        raise SystemExit(f"tap 失败：{r.stdout[-400:]}\n{r.stderr[-400:]}")


def screenshot(path: Path) -> dict:
    path.parent.mkdir(parents=True, exist_ok=True)
    r = pmd("screen-capture", "screenshot", str(path))
    if r.returncode != 0 or not path.exists():
        raise SystemExit(f"截图失败：{r.stdout[-400:]}\n{r.stderr[-400:]}")
    data = path.read_bytes()
    return {
        "path": path.relative_to(ROOT).as_posix(),
        "bytes": len(data),
        "sha256": hashlib.sha256(data).hexdigest(),
        "at": datetime.now().astimezone().isoformat(timespec="seconds"),
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--map", default="tools/dev/feature-map.json")
    ap.add_argument("--path", required=True, help="feature-map.json 里的 paths[].id")
    ap.add_argument("--round", required=True)
    ap.add_argument("--launch", action="store_true", help="先启动 app")
    ap.add_argument("--wait", type=float, default=1.5, help="每步之间等多久（秒）")
    args = ap.parse_args()

    fm = json.loads((ROOT / args.map).read_text(encoding="utf-8"))
    path = next((p for p in fm["paths"] if p["id"] == args.path), None)
    if not path:
        raise SystemExit(f"没有这条路径：{args.path}（可选：{[p['id'] for p in fm['paths']]}）")

    out_dir = ROOT / "evidence" / args.round / "walk"
    tabs = {t["id"]: t for t in fm["tabs"]}
    elements = {f"{s['id']}/{e['id']}": e for s in fm["screens"] for e in s["elements"]}

    if args.launch:
        r = pmd("launch-application", BUNDLE)
        print(f"启动 {BUNDLE}: exit={r.returncode}")
        time.sleep(3)

    record = {"schema": "walk/1", "path": args.path, "round": args.round, "steps": []}
    for i, step in enumerate(path["steps"], 1):
        if step.startswith("tab:"):
            target = tabs[step[4:]]
        elif step.startswith("element:"):
            target = elements[step[8:]]
        else:
            raise SystemExit(f"看不懂的步骤：{step}")
        x, y = target["tap"]
        print(f"[{i}/{len(path['steps'])}] {step} → tap({x}, {y})")
        tap(x, y)
        time.sleep(args.wait)
        shot = screenshot(out_dir / f"{i:02d}-{step.replace(':', '-')}.png")
        record["steps"].append({"step": step, "tap": [x, y], "screenshot": shot})
        print(f"    截图 {shot['path']} ({shot['bytes']} B)")

    (out_dir / "walk.json").write_text(json.dumps(record, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"\n✅ {len(record['steps'])} 步完成：{(out_dir / 'walk.json').relative_to(ROOT).as_posix()}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
