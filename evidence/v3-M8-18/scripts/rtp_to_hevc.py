#!/usr/bin/env python3
"""把 `pymobiledevice3 ... display start-video-stream` 录下的 RTP 转成 Annex-B .h265 + 帧时间表。

用法：python evidence/v3-M8-18/scripts/rtp_to_hevc.py <in.rtp> <out.h265> [out_meta.json]
- 输入每条：4 字节大端长度 + RTP 包（start-video-stream 的落盘格式）；
- RTP/HEVC 解包复用 pymobiledevice3 的 `depacketize_hevc`（RFC 7798，含 AP/FU 与 DisplayService 尾去除）；
- 输出的 NAL 每个前面加 Annex-B 起始码；marker 位标记 access unit 结束，记 90kHz 时间戳供算帧间隔。
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

from pymobiledevice3.remote.core_device.rtp import rtp_payload
from pymobiledevice3.remote.core_device.screen_stream import depacketize_hevc


def main() -> int:
    src = Path(sys.argv[1])
    out = Path(sys.argv[2])
    meta_path = Path(sys.argv[3]) if len(sys.argv) > 3 else None
    data = src.read_bytes()
    pos = 0
    fu = bytearray()
    nals: list[bytes] = []
    aus: list[dict] = []
    cur_ts = None
    cur_nals = 0
    packets = 0
    video_packets = 0
    while pos + 4 <= len(data):
        n = int.from_bytes(data[pos:pos + 4], "big")
        pos += 4
        pkt = data[pos:pos + n]
        pos += n
        packets += 1
        if len(pkt) < 12:
            continue
        pt = pkt[1] & 0x7F
        if 64 <= pt <= 95:  # RTCP
            continue
        marker = bool(pkt[1] & 0x80)
        seq = int.from_bytes(pkt[2:4], "big")
        ts = int.from_bytes(pkt[4:8], "big")
        payload = rtp_payload(pkt)
        if not payload:
            continue
        video_packets += 1
        if cur_ts is None:
            cur_ts = ts
        before = len(nals)
        depacketize_hevc(payload, fu, nals)
        cur_nals += len(nals) - before
        if marker:
            aus.append({"ts": cur_ts, "packets": cur_nals, "seq_end": seq,
                        "nal_count": 0})
            cur_ts = None
            cur_nals = 0
    # write Annex-B
    with out.open("wb") as f:
        for nal in nals:
            if not nal:
                continue
            f.write(b"\x00\x00\x00\x01")
            f.write(nal)
    # note: per-AU nal count is not exact here (markers come with the last packet);
    # metadata keeps AU timestamps to derive frame cadence.
    for i, au in enumerate(aus):
        if i + 1 < len(aus):
            delta = (aus[i + 1]["ts"] - au["ts"]) & 0xFFFFFFFF
            au["next_delta_90k"] = delta
            au["duration_ms"] = round(delta / 90.0, 2)
    meta = {"packets": packets, "video_packets": video_packets, "nals": len(nals),
            "access_units": len(aus), "aus": aus}
    if meta_path:
        meta_path.write_text(json.dumps(meta, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"packets={packets} video={video_packets} nals={len(nals)} aus={len(aus)} payload={out.stat().st_size}B")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
