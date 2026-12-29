# -*- coding: utf-8 -*-
"""受控采集：先起系统音频 RTP 采集，再跑一段 phone_driver 动作（例如点播放）。

用法：
    python seek_audio_capture.py --outdir .tmp_t78/run --name sparse --seconds 8 \
        --steps .tmp_t78/play_steps.json --delay 1.5
"""
from __future__ import annotations

import argparse
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--outdir", required=True)
    parser.add_argument("--name", required=True)
    parser.add_argument("--seconds", type=float, default=8.0)
    parser.add_argument("--steps", required=True)
    parser.add_argument("--delay", type=float, default=1.5)
    args = parser.parse_args()
    outdir = Path(args.outdir)
    outdir.mkdir(parents=True, exist_ok=True)
    rtp = outdir / f"{args.name}.rtp"
    log = outdir / f"{args.name}-capture.log"
    cap = subprocess.Popen(
        [sys.executable, "-m", "pymobiledevice3", "developer", "core-device", "display",
         "start-audio-stream", str(rtp), "--duration", str(args.seconds)],
        stdout=open(log, "w", encoding="utf-8"), stderr=subprocess.STDOUT,
    )
    time.sleep(args.delay)
    drv = subprocess.run(
        [sys.executable, str(ROOT / "tools" / "dev" / "phone_driver.py"),
         "--outdir", str(outdir), "--steps", args.steps],
        capture_output=True, text=True, encoding="utf-8", errors="replace",
    )
    print(drv.stdout.strip())
    if drv.returncode != 0:
        print(drv.stderr.strip(), file=sys.stderr)
    cap.wait(timeout=args.seconds + 30)
    print("capture exit", cap.returncode, "rtp", rtp, rtp.stat().st_size if rtp.exists() else 0)
    return 0 if drv.returncode == 0 and cap.returncode == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
