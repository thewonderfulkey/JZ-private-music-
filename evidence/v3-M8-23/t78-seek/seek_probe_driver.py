# -*- coding: utf-8 -*-
"""同一条 RSD 连接里：先开系统音频 RTP 采集，延迟后点「播放」，记录墙钟对齐。

用法：
    python seek_probe_driver.py --outdir .tmp_t78/probe_dense --name dense --seconds 9 \
        --delay 2.0 --tap 0.5 0.905

meta.json 里给出 stream_start / tap 的 monotonic 差（delay_actual），
配合 RTP 解码后的首个有声时刻（onset），可算出点击播放时音频真实落点：
    landing = content_at_onset - onset + delay_actual
"""
from __future__ import annotations

import argparse
import asyncio
import json
import time
from pathlib import Path

from pymobiledevice3.remote import userspace_tunnel
from pymobiledevice3.remote.core_device.display_service import DisplayService
from pymobiledevice3.remote.core_device.hid_service import IndigoHIDService
from pymobiledevice3.remote.core_device.screen_stream import open_media_receiver

SERIAL = "00008120-0014286E36C2601E"


async def collect_audio(transport, path: Path, duration: float, start_mono: float):
    times = []
    count = 0
    with path.open("wb") as fp:
        deadline = start_mono + duration
        loop = asyncio.get_running_loop()
        while loop.time() < deadline:
            remaining = deadline - loop.time()
            try:
                data = await asyncio.wait_for(transport.recv(), timeout=remaining)
            except asyncio.TimeoutError:
                break
            fp.write(len(data).to_bytes(4, "big") + data)
            times.append(loop.time() - start_mono)
            count += 1
    return count, times


async def main_async(args) -> int:
    outdir = Path(args.outdir)
    outdir.mkdir(parents=True, exist_ok=True)
    rtp = outdir / f"{args.name}.rtp"
    meta_path = outdir / f"{args.name}.meta.json"
    rsd = await userspace_tunnel.establish_userspace_rsd(serial=SERIAL)
    sender_ip = rsd.service.address[0]
    t_start = None
    t_tap = None
    count = 0
    packet_times = []
    try:
        async with IndigoHIDService(rsd) as hid:
            async with DisplayService(rsd) as service:
                transport, receiver_ip = open_media_receiver(
                    service, (4 * 1024 * 1024, 1 * 1024 * 1024), bind_port=0
                )
                try:
                    await service.start_audio_stream(
                        receiver_ip=receiver_ip,
                        receiver_port=transport.port,
                        sender_ip=sender_ip,
                    )
                    loop = asyncio.get_running_loop()
                    t_start = loop.time()
                    task = asyncio.create_task(
                        collect_audio(transport, rtp, args.seconds, t_start)
                    )
                    await asyncio.sleep(args.delay)
                    t_tap = loop.time()
                    await hid.tap(float(args.tap[0]), float(args.tap[1]), hold=0.06)
                    count, packet_times = await task
                    await service.stop_media_stream(stop_all=True)
                finally:
                    transport.close()
    finally:
        meta = {
            "serial": SERIAL,
            "seconds": args.seconds,
            "delay_requested": args.delay,
            "delay_actual": (t_tap - t_start) if t_tap and t_start else None,
            "packets": count,
            "first_packet_after_stream_start": packet_times[0] if packet_times else None,
            "last_packet_after_stream_start": packet_times[-1] if packet_times else None,
            "tap": args.tap,
        }
        meta_path.write_text(json.dumps(meta, ensure_ascii=False, indent=2), encoding="utf-8")
        print(json.dumps(meta, ensure_ascii=False))
    return 0


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--outdir", required=True)
    parser.add_argument("--name", required=True)
    parser.add_argument("--seconds", type=float, default=9.0)
    parser.add_argument("--delay", type=float, default=2.0)
    parser.add_argument("--tap", nargs=2, default=["0.5", "0.905"])
    args = parser.parse_args()
    raise SystemExit(asyncio.run(main_async(args)))


if __name__ == "__main__":
    main()
