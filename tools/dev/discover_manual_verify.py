#!/usr/bin/env python3
"""M6-S1 手动录屏核对（飞行模式断 USB 的离线轮：D1/D3B/D4B/D5 离线）。

机主在飞行模式下自己操作+录屏；本脚本把录屏抽帧、逐帧 OCR，核对：
- `--expect` 的文本至少在一帧出现（正向）；
- `--forbid` 的文本任何一帧都不出现（反向；如无假数据/无未实现模块）；
- 输出帧 PNG（进证据包）、OCR 全文与 report.json。

用法：
    py -3.14 tools/dev/discover_manual_verify.py \
        --video evidence/v3-M6/device/discover/manual/D1.mp4 \
        --outdir evidence/v3-M6/device/discover/d1 \
        --report-json evidence/v3-M6/device/discover/d1/manual-report.json \
        --expect 发现 --expect 网络不可用 --expect 重试 \
        --forbid 酷我热歌榜 --forbid 最新单曲 --forbid 歌手大全 --forbid 猜你喜欢
"""
from __future__ import annotations

import argparse
import json
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

import cv2

sys.path.insert(0, str(Path(__file__).resolve().parent))
import mtc_probe  # noqa: E402


def iso_now() -> str:
    return datetime.now(tz=timezone.utc).isoformat(timespec="seconds")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--video", required=True)
    parser.add_argument("--outdir", required=True)
    parser.add_argument("--report-json", default="")
    parser.add_argument("--manifest-json", default="",
                        help="写 mtc_runner 同结构的 manifest.json（默认 <outdir>/manifest.json）")
    parser.add_argument("--case", default="MANUAL", help="写进 manifest 的 case 名")
    parser.add_argument("--expect", action="append", default=[])
    parser.add_argument("--forbid", action="append", default=[])
    parser.add_argument("--step", type=float, default=1.5)
    parser.add_argument("--max-frames", type=int, default=40)
    args = parser.parse_args()

    video = Path(args.video)
    outdir = Path(args.outdir)
    frames_dir = outdir / "frames"
    frames_dir.mkdir(parents=True, exist_ok=True)

    cap = cv2.VideoCapture(str(video))
    if not cap.isOpened():
        print(f"✘ 打不开录屏：{video}")
        return 2
    fps = cap.get(cv2.CAP_PROP_FPS) or 30.0
    total = int(cap.get(cv2.CAP_PROP_FRAME_COUNT) or 0)
    duration = total / fps if fps else 0.0
    step = max(1, int(round(fps * args.step)))
    index = 0
    saved = 0
    frames: list[dict] = []
    expect_hits: dict[str, list[str]] = {text: [] for text in args.expect}
    forbid_hits: dict[str, list[str]] = {text: [] for text in args.forbid}
    started = time.time()
    while True:
        ok, frame = cap.read()
        if not ok:
            break
        if index % step == 0 and saved < args.max_frames:
            second = round(index / fps, 1)
            name = f"t{int(round(second * 10)):04d}.png"
            dest = frames_dir / name
            # 保留原比例（不裁切），供人看与 OCR
            cv2.imwrite(str(dest), frame)
            items = mtc_probe.ocr_items(dest)
            texts = [mtc_probe._norm(item["text"]) for item in items]
            joined = " ".join(texts)
            for needle in args.expect:
                if mtc_probe._norm(needle) in joined:
                    expect_hits[needle].append(name)
            for needle in args.forbid:
                if mtc_probe._norm(needle) in joined:
                    forbid_hits[needle].append(name)
            frames.append({"frame": name, "second": second, "texts": texts})
            saved += 1
        index += 1
    cap.release()

    expect_ok = all(bool(hits) for hits in expect_hits.values())
    forbid_ok = all(not hits for hits in forbid_hits.values())
    report = {
        "ok": expect_ok and forbid_ok and saved > 0,
        "captured_at": iso_now(),
        "video": str(video),
        "video_bytes": video.stat().st_size,
        "duration_sec": round(duration, 1),
        "fps": round(fps, 2),
        "frames": saved,
        "step_sec": args.step,
        "expect": expect_hits,
        "expect_ok": expect_ok,
        "forbid": forbid_hits,
        "forbid_ok": forbid_ok,
        "ocr": frames,
        "elapsed_sec": round(time.time() - started, 1),
    }
    if args.report_json:
        target = Path(args.report_json)
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n",
                          encoding="utf-8")
    # 手动轮也产出与 mtc_runner 同结构的 manifest.json：判据 = 录像/每条 expect/每条 forbid，
    # 证据检查器（evidence_v3）对手动轮与本机自动轮一视同仁（verdict + results 条数）。
    results = [{
        "id": "manual.video",
        "ok": saved > 0 and duration > 0,
        "detail": f"{saved} 帧 / {duration:.1f}s",
    }]
    for needle, hits in expect_hits.items():
        results.append({"id": f"manual.expect:{needle}", "ok": bool(hits),
                        "detail": f"{len(hits)} 帧命中：{'/'.join(hits[:3])}"})
    for needle, hits in forbid_hits.items():
        results.append({"id": f"manual.forbid:{needle}", "ok": not hits,
                        "detail": "0 帧命中" if not hits else f"命中 {len(hits)} 帧：{'/'.join(hits[:3])}"})
    manifest = {
        "case": args.case,
        "captured_at": report["captured_at"],
        "device": "",
        "verdict": "PASS" if report["ok"] else "FAIL",
        "results": results,
        "files": [str(video)],
    }
    manifest_path = Path(args.manifest_json) if args.manifest_json else outdir / "manifest.json"
    manifest_path.parent.mkdir(parents=True, exist_ok=True)
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
                             encoding="utf-8")
    print(f"frames={saved} duration={duration:.1f}s expect_ok={expect_ok} forbid_ok={forbid_ok}")
    for needle, hits in expect_hits.items():
        print(f"  expect 「{needle}」 -> {len(hits)} 帧{'  ✘ 未命中' if not hits else ''}")
    for needle, hits in forbid_hits.items():
        if hits:
            print(f"  forbid 「{needle}」 -> ✘ 命中 {hits[:4]}")
    print("OK" if report["ok"] else "FAIL")
    return 0 if report["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
