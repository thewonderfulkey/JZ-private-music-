# -*- coding: utf-8 -*-
"""播放中同刻取证：开系统音频采集，在指定时刻截屏并记录墙钟（都在同一条流时间轴上）。

用法：
    python ui_content_probe.py --outdir .tmp_t78/ui_sparse --name sparse --seconds 6 \
        --shots 1.5 4.5
输出：<name>.rtp + <name>-shot0.png/-shot1.png + <name>.meta.json（shot 的 capture 时间）。
"""
from __future__ import annotations

import argparse
import asyncio
import json
from pathlib import Path

from pymobiledevice3.remote import userspace_tunnel
from pymobiledevice3.remote.core_device.display_service import DisplayService
from pymobiledevice3.remote.core_device.hid_service import IndigoHIDService
from pymobiledevice3.remote.core_device.screen_capture_service import ScreenCaptureService
from pymobiledevice3.remote.core_device.screen_stream import open_media_receiver

SERIAL = "00008120-0014286E36C2601E"


async def main_async(args) -> int:
    outdir = Path(args.outdir)
    outdir.mkdir(parents=True, exist_ok=True)
    rtp = outdir / f"{args.name}.rtp"
    meta_path = outdir / f"{args.name}.meta.json"
    rsd = await userspace_tunnel.establish_userspace_rsd(serial=SERIAL)
    sender_ip = rsd.service.address[0]
    packet_times = []
    shots = []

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
            t0 = loop.time()

            async def collect():
                with rtp.open("wb") as fp:
                    deadline = t0 + args.seconds
                    while loop.time() < deadline:
                        remaining = deadline - loop.time()
                        try:
                            data = await asyncio.wait_for(transport.recv(), timeout=remaining)
                        except asyncio.TimeoutError:
                            break
                        fp.write(len(data).to_bytes(4, "big") + data)
                        packet_times.append(loop.time() - t0)

            task = asyncio.create_task(collect())

            async def shot_at(t, index):
                await asyncio.sleep(max(0.0, t - (loop.time() - t0)))
                async with ScreenCaptureService(rsd) as cap:
                    display_id = await cap.active_display_unique_id()
                    response = await cap.capture_screenshot(display_unique_id=display_id)
                path = outdir / f"{args.name}-shot{index}.png"
                path.write_bytes(response["image"])
                shots.append({"path": str(path), "capture_time": loop.time() - t0,
                              "target_time": t})

            async def tap_at(t, x, y):
                await asyncio.sleep(max(0.0, t - (loop.time() - t0)))
                async with IndigoHIDService(rsd) as hid:
                    await hid.tap(x, y, hold=0.06)
                shots.append({"tap": [x, y], "capture_time": loop.time() - t0})

            tasks = [asyncio.create_task(shot_at(t, i))
                     for i, t in enumerate(args.shots)]
            for tap in args.taps:
                t, x, y = tap
                tasks.append(asyncio.create_task(tap_at(t, x, y)))
            await asyncio.gather(task, *tasks)
            await service.stop_media_stream(stop_all=True)
        finally:
            transport.close()
    meta = {"seconds": args.seconds, "packets": len(packet_times),
            "first_packet": packet_times[0] if packet_times else None,
            "last_packet": packet_times[-1] if packet_times else None,
            "shots": shots}
    meta_path.write_text(json.dumps(meta, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps(meta, ensure_ascii=False))
    return 0


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--outdir", required=True)
    p.add_argument("--name", required=True)
    p.add_argument("--seconds", type=float, default=6.0)
    p.add_argument("--shots", nargs="*", type=float, default=[1.5, 4.5])
    p.add_argument("--taps", nargs="*", type=float, default=[],
                   help="成组三元组：tap_time x y（可多组）")
    args = p.parse_args()
    args.taps = [tuple(args.taps[i:i + 3]) for i in range(0, len(args.taps) - 2, 3)]
    raise SystemExit(asyncio.run(main_async(args)))


if __name__ == "__main__":
    main()
