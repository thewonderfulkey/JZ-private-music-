#!/usr/bin/env python3
"""真机滚动录屏 + 逐帧量测（M8-18 / T52 证据）。

流程：screen stream（RTP）→ 慢速 HID 上滑 → 再上滑到底 → 下滑回顶 → 解包 HEVC → 逐帧量
「我的下载」头图宽度与列表滚动位移 → 输出 measurements.json + summary。

用法：
  python evidence/v3-M8-18/scripts/scroll_capture.py --outdir evidence/v3-M8-18/device/scroll-r29 --prefix r29
（只读设备操作；不写 App 数据。）
"""
from __future__ import annotations

import argparse
import json
import shutil
import subprocess
import sys
import time
from pathlib import Path

import cv2
import numpy as np
import imageio_ffmpeg

ROOT = Path(__file__).resolve().parents[3]


def pmd(*args: str, timeout: int = 180) -> subprocess.CompletedProcess:
    return subprocess.run([sys.executable, "-m", "pymobiledevice3", "developer", "core-device", *args],
                          capture_output=True, text=True, timeout=timeout, cwd=str(ROOT))


def drag(x1: float, y1: float, x2: float, y2: float, dur: float, steps: int = 60) -> None:
    r = pmd("hid", "drag", f"{x1:.4f}", f"{y1:.4f}", f"{x2:.4f}", f"{y2:.4f}",
            "--duration", str(dur), "--steps", str(steps))
    if r.returncode != 0:
        raise SystemExit(f"drag failed: {r.stderr[-300:]}")


def shot(path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    r = pmd("screen-capture", "screenshot", str(path))
    if r.returncode != 0 or not path.exists():
        raise SystemExit(f"screenshot failed: {r.stderr[-300:]}")


def artwork_box(img: np.ndarray):
    hsv = cv2.cvtColor(img, cv2.COLOR_BGR2HSV)
    m1 = cv2.inRange(hsv, (0, 60, 70), (12, 255, 255))
    m2 = cv2.inRange(hsv, (165, 60, 70), (180, 255, 255))
    m = cv2.bitwise_or(m1, m2)
    h, w = img.shape[:2]
    m[: int(0.05 * h), :] = 0
    m[int(0.50 * h):, :] = 0
    m[:, int(0.32 * w):] = 0
    n, _lab, stats, _cent = cv2.connectedComponentsWithStats(m, 8)
    best = None
    for k in range(1, n):
        x, y, ww, hh, area = stats[k]
        if area < 300:
            continue
        ratio = hh / max(ww, 1)
        if 0.6 < ratio < 1.5:
            if best is None or area > best[4]:
                best = (int(x), int(y), int(ww), int(hh), int(area))
    return best


def measure(frames_dir: Path) -> list[dict]:
    files = sorted(frames_dir.glob("*.png"))
    rows: list[dict] = []
    prev = None
    for i, f in enumerate(files):
        img = cv2.imread(str(f))
        if img is None:
            continue
        b = artwork_box(img)
        rows.append({
            "frame": i,
            "file": f.name,
            "art_w": b[2] if b else 0,
            "art_h": b[3] if b else 0,
            "art_x": b[0] if b else 0,
            "art_y": b[1] if b else 0,
        })
    # 列表位移：相邻帧相位相关（列表区域），正值 = 内容上移（向下滚动）
    grays = []
    for f in files:
        g = cv2.imread(str(f), cv2.IMREAD_GRAYSCALE).astype(np.float32)
        grays.append(cv2.GaussianBlur(g, (5, 5), 0))
    offset = 0.0
    for i in range(1, len(rows)):
        a, b = grays[i - 1], grays[i]
        h, w = a.shape
        y0, y1 = int(0.62 * h), int(0.86 * h)
        x0, x1 = int(0.08 * w), int(0.92 * w)
        (dx, dy), resp = cv2.phaseCorrelate(a[y0:y1, x0:x1], b[y0:y1, x0:x1])
        if resp < 0.05 or abs(dy) > 160:
            dy = 0.0
        offset += -dy
        rows[i]["scroll_px"] = round(offset, 2)
        rows[i]["scroll_pt"] = round(offset * 393.0 / 1184.0, 2)
        rows[i]["flow_resp"] = round(float(resp), 3)
    if rows:
        rows[0].setdefault("scroll_px", 0.0)
        rows[0].setdefault("scroll_pt", 0.0)
    return rows


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--outdir", required=True)
    ap.add_argument("--prefix", required=True)
    ap.add_argument("--duration", type=float, default=7.5)
    args = ap.parse_args()
    out = Path(args.outdir)
    out.mkdir(parents=True, exist_ok=True)
    rtp = out / f"{args.prefix}-scroll.rtp"
    h265 = out / f"{args.prefix}-scroll.hevc"
    frames = out / "frames"
    if frames.exists():
        shutil.rmtree(frames)
    frames.mkdir(parents=True)

    shot(out / f"{args.prefix}-scroll-00-before.png")
    stream = subprocess.Popen(
        [sys.executable, "-m", "pymobiledevice3", "developer", "core-device", "display",
         "start-video-stream", str(rtp), "--duration", str(args.duration)],
        cwd=str(ROOT), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    time.sleep(0.8)
    # 慢速上滑 1：170pt 手感滑（1.6s，60 步）→ 看逐帧中间态
    drag(0.5, 0.80, 0.5, 0.60, 1.6, 60)
    time.sleep(0.5)
    # 慢速上滑 2：滑到底（行程 240pt 可完整覆盖）
    drag(0.5, 0.78, 0.5, 0.56, 1.2, 48)
    time.sleep(0.5)
    # 回顶：向下滑 2 次
    drag(0.5, 0.55, 0.5, 0.82, 0.5, 30)
    time.sleep(0.35)
    drag(0.5, 0.55, 0.5, 0.82, 0.5, 30)
    time.sleep(0.35)
    drag(0.5, 0.55, 0.5, 0.82, 0.6, 30)
    time.sleep(0.6)
    try:
        stream_out, _ = stream.communicate(timeout=max(30, args.duration + 15))
    except subprocess.TimeoutExpired:
        stream.kill()
        stream_out, _ = stream.communicate()
    print("stream done:", (stream_out or "").splitlines()[-2:])
    shot(out / f"{args.prefix}-scroll-99-after.png")

    # 解包 + 解码
    dep = subprocess.run([sys.executable, str(ROOT / "evidence/v3-M8-18/scripts/rtp_to_hevc.py"),
                          str(rtp), str(h265), str(out / f"{args.prefix}-scroll-meta.json")],
                         capture_output=True, text=True)
    print(dep.stdout.strip(), dep.stderr[-300:])
    ff = imageio_ffmpeg.get_ffmpeg_exe()
    dec = subprocess.run([ff, "-hide_banner", "-loglevel", "error", "-i", str(h265),
                          "-fps_mode", "passthrough", str(frames / "f_%05d.png")],
                         capture_output=True, text=True)
    if dec.returncode != 0:
        print("ffmpeg decode failed:", dec.stderr[-500:])
    rows = measure(frames)
    (out / "measurements.json").write_text(json.dumps(rows, ensure_ascii=False, indent=1) + "\n",
                                           encoding="utf-8")
    # summary
    widths = [r["art_w"] for r in rows if r["art_w"] > 0]
    changes = [i for i in range(1, len(rows)) if rows[i]["art_w"] != rows[i - 1]["art_w"]]
    distinct = sorted(set(widths))
    first = min(changes) if changes else -1
    last = max(changes) if changes else -1
    summary = {
        "frames": len(rows),
        "frame_with_artwork": len(widths),
        "width_min": min(widths) if widths else None,
        "width_max": max(widths) if widths else None,
        "distinct_widths": distinct,
        "frames_with_width_change": len(changes),
        "first_change_frame": first,
        "last_change_frame": last,
    }
    if changes:
        summary["change_span_frames"] = last - first
        summary["scroll_pt_at_first_change"] = rows[first].get("scroll_pt")
        summary["scroll_pt_at_last_change"] = rows[last].get("scroll_pt")
    (out / "summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=1) + "\n",
                                      encoding="utf-8")
    print(json.dumps(summary, ensure_ascii=False, indent=1))
    # 打印发生宽度变化的帧（时间线）
    print("changes (frame, art_w, scroll_pt):")
    for i in changes[:80]:
        print(f"  {i:3d}  w={rows[i]['art_w']:3d}  scroll_pt={rows[i].get('scroll_pt')}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
