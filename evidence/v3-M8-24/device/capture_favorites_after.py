"""T96 真机验证：收藏页（内容装得下）上划/下划是否还会回弹抖动。

用法：python .tmp_t96/capture_favorites_after.py <outdir> <prefix>
流程：kill/launch → 点收藏 tab → 截图 → 9s 屏幕流 → 慢速上划×2（含）→ 下划×1 → 解码逐帧量
「搜索框」「第一行」的 y 位移范围（模板匹配）。
"""
from __future__ import annotations

import json
import shutil
import subprocess
import sys
import time
from pathlib import Path

import cv2
import numpy as np
import imageio_ffmpeg

ROOT = Path(r"D:\Projects\Private_music")
BUNDLE = "com.jz.musichelper"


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


def tap(x: float, y: float) -> None:
    r = pmd("hid", "tap", str(x), str(y))
    if r.returncode != 0:
        raise SystemExit(f"tap failed: {r.stderr[-300:]}")


def measure(frames: list[Path]) -> dict:
    ref = cv2.imread(str(frames[0]), cv2.IMREAD_GRAYSCALE)
    if ref is None:
        raise SystemExit("no reference frame")
    h, w = ref.shape
    # 搜索框 / 第一行模板（收藏页固定 header 底部 + 列表首行），按屏幕比例取
    t_search = ref[int(0.285 * h):int(0.320 * h), int(0.02 * w):int(0.40 * w)]
    t_row1 = ref[int(0.330 * h):int(0.400 * h), int(0.02 * w):int(0.30 * w)]
    rows = []
    band = int(0.12 * h)
    for i, f in enumerate(frames):
        g = cv2.imread(str(f), cv2.IMREAD_GRAYSCALE)
        if g is None:
            continue
        item = {"frame": i}
        for name, t in (("search", t_search), ("row1", t_row1)):
            y0 = int(0.27 * h) if name == "search" else int(0.30 * h)
            y1 = min(h, y0 + band)
            region = g[y0:y1, :]
            if region.shape[0] < t.shape[0] or region.shape[1] < t.shape[1]:
                continue
            m = cv2.matchTemplate(region, t, cv2.TM_CCOEFF_NORMED)
            _, mx, _, loc = cv2.minMaxLoc(m)
            item[name] = {"y": y0 + loc[1], "score": round(float(mx), 3)}
        rows.append(item)
    def rng(key):
        vals = [r[key]["y"] for r in rows if key in r and r[key]["score"] > 0.8]
        return {"min": min(vals), "max": max(vals), "range": max(vals) - min(vals),
                "samples": len(vals)} if vals else None
    return {"frames": len(rows), "search": rng("search"), "row1": rng("row1"),
            "rows": rows}


def main() -> int:
    out = Path(sys.argv[1]).resolve()
    prefix = sys.argv[2] if len(sys.argv) > 2 else "r43"
    out.mkdir(parents=True, exist_ok=True)
    rtp = out / f"{prefix}-favorites.rtp"
    h265 = out / f"{prefix}-favorites.hevc"
    frames_dir = out / "frames"
    if frames_dir.exists():
        shutil.rmtree(frames_dir)
    frames_dir.mkdir(parents=True)

    # 准备：重启 App → 收藏 tab
    print(pmd("launch-application", BUNDLE).stdout[-120:])
    time.sleep(5)
    tap(0.313, 0.935)
    time.sleep(2)
    shot(out / f"{prefix}-favorites-before.png")

    duration = 9.0
    stream = subprocess.Popen(
        [sys.executable, "-m", "pymobiledevice3", "developer", "core-device", "display",
         "start-video-stream", str(rtp), "--duration", str(duration)],
        cwd=str(ROOT), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    time.sleep(1.0)
    # 上划 ×2（底部方向），再下划 ×1
    drag(0.5, 0.74, 0.5, 0.56, 1.0, 50)
    time.sleep(0.5)
    drag(0.5, 0.74, 0.5, 0.56, 0.8, 40)
    time.sleep(0.8)
    drag(0.5, 0.56, 0.5, 0.76, 0.8, 40)
    time.sleep(0.6)
    drag(0.5, 0.74, 0.5, 0.56, 1.0, 50)
    time.sleep(0.6)
    try:
        stream_out, _ = stream.communicate(timeout=40)
    except subprocess.TimeoutExpired:
        stream.kill()
        stream_out, _ = stream.communicate()
    print("stream:", (stream_out or "").splitlines()[-2:])
    shot(out / f"{prefix}-favorites-after.png")

    dep = subprocess.run([sys.executable, str(ROOT / "evidence/v3-M8-18/scripts/rtp_to_hevc.py"),
                          str(rtp), str(h265), str(out / f"{prefix}-favorites-meta.json")],
                         capture_output=True, text=True)
    print("rtp:", dep.stdout.strip()[-200:], dep.stderr[-200:])
    ff = imageio_ffmpeg.get_ffmpeg_exe()
    dec = subprocess.run([ff, "-hide_banner", "-loglevel", "error", "-i", str(h265),
                          "-fps_mode", "passthrough", str(frames_dir / "f_%05d.png")],
                         capture_output=True, text=True)
    if dec.returncode != 0:
        print("decode failed:", dec.stderr[-400:])
    frames = sorted(frames_dir.glob("*.png"))
    result = measure(frames)
    (out / "measurements.json").write_text(json.dumps(result, ensure_ascii=False, indent=1) + "\n",
                                           encoding="utf-8")
    print("summary:", {k: result[k] for k in ("frames", "search", "row1")})
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
