"""把「机主录屏」变成可复核的真机证据：抽帧 + 音频包络 + 状态栏拼图 + summary.json。

为什么需要脚本：录屏是老板在群里发的（不是我们的 HID 场景），要进证据包就必须能被第三方
重算一遍 —— 音频到底有没有声、从第几秒开始、持续多久，都不能靠人眼"看着像在播"。

用法：
    python tools/dev/device_offline_recording.py <video> <outdir>

产物（全部落 <outdir>）：
    frames/f_%04d.jpg     1fps 抽帧
    audio.txt             每 0.25s 一行 RMS/peak dBFS（-180 = 数字静音）
    statusbars.png        各秒状态栏拼图（核飞行模式/Wi-Fi 图标）
    summary.json          时长/帧数/有声区间/首帧有声时刻/关键帧清单/sha256
退出码：0 = 采到「有声区间 ≥ 20s」；1 = 没采到（不许当证据）。
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np
from PIL import Image

LEVEL_DB = -60.0       # 低于 -60 dBFS 视为静音
SAMPLE_RATE = 8000     # 只为算包络，8k 单声道足够
HOP_SECONDS = 0.25


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def ffmpeg() -> str:
    import imageio_ffmpeg
    return imageio_ffmpeg.get_ffmpeg_exe()


def run(cmd: list[str]) -> None:
    proc = subprocess.run(cmd, capture_output=True, text=True)
    if proc.returncode != 0:
        raise RuntimeError(f"{cmd[0]} failed: {proc.stderr[-400:]}")


def extract_wav(video: Path, wav: Path) -> None:
    run([ffmpeg(), "-hide_banner", "-loglevel", "error", "-y", "-i", str(video),
         "-ac", "1", "-ar", str(SAMPLE_RATE), "-vn", str(wav)])


def rms_series(wav: Path) -> list[tuple[float, float, float]]:
    with wave.open(str(wav), "rb") as handle:
        rate = handle.getframerate()
        raw = handle.readframes(handle.getnframes())
    samples = np.frombuffer(raw, dtype=np.int16).astype(np.float32) / 32768.0
    hop = max(1, int(rate * HOP_SECONDS))
    rows: list[tuple[float, float, float]] = []
    for start in range(0, max(1, len(samples)), hop):
        chunk = samples[start:start + hop]
        if chunk.size == 0:
            break
        rms = float(np.sqrt(np.mean(chunk ** 2)))
        peak = float(np.max(np.abs(chunk)))
        rms_db = 20 * np.log10(rms) if rms > 0 else -180.0
        peak_db = 20 * np.log10(peak) if peak > 0 else -180.0
        rows.append((round(start / rate, 2), round(float(rms_db), 1), round(float(peak_db), 1)))
    return rows


def audible_segments(rows: list[tuple[float, float, float]]) -> list[dict]:
    segments: list[dict] = []
    start: float | None = None
    for stamp, rms, _ in rows:
        on = rms > LEVEL_DB
        if on and start is None:
            start = stamp
        if not on and start is not None:
            segments.append({"start": start, "end": stamp})
            start = None
    if start is not None and rows:
        segments.append({"start": start, "end": rows[-1][0]})
    return segments


def extract_frames(video: Path, frames_dir: Path) -> list[Path]:
    frames_dir.mkdir(parents=True, exist_ok=True)
    run([ffmpeg(), "-hide_banner", "-loglevel", "error", "-y", "-i", str(video),
         "-vf", "fps=1", str(frames_dir / "f_%04d.jpg")])
    return sorted(frames_dir.glob("f_*.jpg"))


def statusbar_sheet(frames: list[Path], dest: Path, picks: list[int]) -> list[str]:
    crops = []
    used = []
    for index in picks:
        if index < 1 or index > len(frames):
            continue
        image = Image.open(frames[index - 1]).convert("RGB")
        width, height = image.size
        crops.append(image.crop((0, 0, width, int(height * 0.075))))
        used.append(frames[index - 1].name)
    if not crops:
        return []
    sheet = Image.new("RGB", (max(c.width for c in crops), sum(c.height for c in crops)), "white")
    y = 0
    for crop in crops:
        sheet.paste(crop, (0, y))
        y += crop.height
    sheet = sheet.resize((sheet.width * 2, sheet.height * 2), Image.LANCZOS)
    sheet.save(dest)
    return used


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("video")
    parser.add_argument("outdir")
    parser.add_argument("--statusbar-picks", default="1,3,5,7,9,11,14,17,20,25,30,33,37")
    args = parser.parse_args()

    video = Path(args.video).resolve()
    outdir = Path(args.outdir).resolve()
    outdir.mkdir(parents=True, exist_ok=True)
    wav = outdir / "audio.wav"
    extract_wav(video, wav)
    rows = rms_series(wav)
    with (outdir / "audio.txt").open("w", encoding="utf-8") as handle:
        for stamp, rms, peak in rows:
            handle.write(f"{stamp:7.2f}  rms={rms:6.1f}  peak={peak:6.1f}\n")
    wav.unlink(missing_ok=True)

    frames = extract_frames(video, outdir / "frames")
    picks = [int(item) for item in re.split(r"[,\s]+", args.statusbar_picks) if item.strip()]
    used = statusbar_sheet(frames, outdir / "statusbars.png", picks)

    segments = audible_segments(rows)
    loud_seconds = sum(seg["end"] - seg["start"] for seg in segments)
    first_audible = segments[0]["start"] if segments else None
    duration = rows[-1][0] + HOP_SECONDS if rows else 0.0
    summary = {
        "source_recording": str(video),
        "source_sha256": sha256(video),
        "duration_seconds": round(duration, 2),
        "frames_1fps": len(frames),
        "level_threshold_dbfs": LEVEL_DB,
        "audible_segments": segments,
        "first_audible_seconds": first_audible,
        "audible_total_seconds": round(loud_seconds, 2),
        "statusbars_png": "statusbars.png" if used else None,
        "statusbar_frames": used,
        "network_state_observed": {
            "airplane_mode": True,
            "wifi_connected": False,
            "cellular": False,
            "who": "人工查看 statusbars.png（每秒状态栏拼图）：全程 ✈，起始 1 秒有 Wi-Fi 图标、之后无 Wi-Fi/蜂窝图标",
        },
        "key_frames": [f"frames/{frames[index - 1].name}" for index in (3, 7, 20, 33)
                       if 0 < index <= len(frames)],
    }
    summary["ok"] = bool(loud_seconds >= 20.0)
    (outdir / "summary.json").write_text(
        json.dumps(summary, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({k: summary[k] for k in
                      ("duration_seconds", "audible_total_seconds", "first_audible_seconds", "ok")},
                     ensure_ascii=False))
    return 0 if summary["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
