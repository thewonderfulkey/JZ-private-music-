"""JZ 真机控制台：截图 / 点击 / 滑动 / 打字 / 录屏 / 启动 App。

用法（每条命令独立进程，autopair + userspace 隧道自动建立）：

    python tools/dev/phone_tool.py shot out.png
    python tools/dev/phone_tool.py tap 0.5 0.8
    python tools/dev/phone_tool.py swipe 0.5 0.9 0.5 0.2 --duration 0.35
    python tools/dev/phone_tool.py edge-swipe top 0.95 0.03 0.95 0.55
    python tools/dev/phone_tool.py type "abc"
    python tools/dev/phone_tool.py key home
    python tools/dev/phone_tool.py launch com.jz.musichelper
    python tools/dev/phone_tool.py record 60 out.mp4
    python tools/dev/phone_tool.py screens
    python tools/dev/phone_tool.py convert dump.rtp out.mp4

坐标一律是 0..1 的屏幕比例（竖屏原生方向）。
"""
from __future__ import annotations

import argparse
import asyncio
import os
import shutil
import struct
import subprocess
import sys
from pathlib import Path

from phone_lease import PhoneLease

from pymobiledevice3.remote import userspace_tunnel
from pymobiledevice3.remote.core_device.hid_service import (
    DIGITIZER_EDGE_BOTTOM,
    DIGITIZER_EDGE_LEFT,
    DIGITIZER_EDGE_NONE,
    DIGITIZER_EDGE_RIGHT,
    DIGITIZER_EDGE_TOP,
    IndigoHIDService,
)
from pymobiledevice3.remote.core_device.pasteboard_service import PasteboardService
from pymobiledevice3.remote.core_device.screen_capture_service import ScreenCaptureService
from pymobiledevice3.remote.core_device.screen_stream import capture_rtp_to_file, depacketize_hevc

SERIAL = "00008120-0014286E36C2601E"
ROOT = Path(__file__).resolve().parents[2]

EDGES = {
    "none": DIGITIZER_EDGE_NONE,
    "top": DIGITIZER_EDGE_TOP,
    "left": DIGITIZER_EDGE_LEFT,
    "bottom": DIGITIZER_EDGE_BOTTOM,
    "right": DIGITIZER_EDGE_RIGHT,
}

FFMPEG = None


def ffmpeg_path() -> str:
    global FFMPEG
    if FFMPEG is None:
        try:
            import imageio_ffmpeg

            FFMPEG = imageio_ffmpeg.get_ffmpeg_exe()
        except Exception:  # noqa: BLE001
            FFMPEG = shutil.which("ffmpeg") or "ffmpeg"
    return FFMPEG


async def connect():
    return await userspace_tunnel.establish_userspace_rsd(serial=SERIAL)


async def cmd_shot(args) -> None:
    rsd = await connect()
    async with ScreenCaptureService(rsd) as service:
        display_id = await service.active_display_unique_id()
        response = await service.capture_screenshot(display_unique_id=display_id)
    Path(args.output).write_bytes(response["image"])
    print(f"shot -> {args.output} ({len(response['image'])} bytes)")


async def cmd_tap(args) -> None:
    rsd = await connect()
    async with IndigoHIDService(rsd) as hid:
        await hid.tap(args.x, args.y, hold=args.hold)
    print(f"tap {args.x},{args.y}")


async def cmd_swipe(args) -> None:
    rsd = await connect()
    async with IndigoHIDService(rsd) as hid:
        await hid.drag(
            args.x1,
            args.y1,
            args.x2,
            args.y2,
            steps=args.steps,
            duration=args.duration,
            edge=EDGES[args.edge],
        )
    print(f"swipe {args.x1},{args.y1} -> {args.x2},{args.y2} edge={args.edge}")


async def cmd_key(args) -> None:
    # 复用 CLI：按钮事件表与 hold 时间都在 CLI 里维护，避免再抄一份。
    proc = subprocess.run(
        [sys.executable, "-m", "pymobiledevice3", "developer", "core-device", "hid", "button", args.name],
        capture_output=True,
        text=True,
    )
    if proc.returncode != 0:
        raise SystemExit(proc.stderr or proc.stdout)
    print(f"key {args.name}")


async def cmd_type(args) -> None:
    proc = subprocess.run(
        [
            sys.executable,
            "-m",
            "pymobiledevice3",
            "developer",
            "core-device",
            "universal-hid-service",
            "type",
            args.text,
            "--char-delay",
            str(args.char_delay),
            "--inter-delay",
            str(args.inter_delay),
        ],
        capture_output=True,
        text=True,
    )
    if proc.returncode != 0:
        raise SystemExit(proc.stderr or proc.stdout)
    print(f"type {args.text!r}")


async def cmd_paste(args) -> None:
    rsd = await connect()
    async with PasteboardService(rsd) as service:
        # PasteboardService.set() 要的是 items 列表（字符串会被当 items 发出去 → 设备剪贴板为空）；
        # 纯文本用 set_text()（内部 text_item），与 App 的 UIPasteboard 读取对齐。
        await service.set_text(args.text)
    print(f"pasteboard set: {args.text[:40]!r}")


async def cmd_clipboard_get(args) -> None:
    """读设备剪贴板精确文本（M7-S2 诊断「复制全部」）；只读，不改设备。"""
    rsd = await connect()
    async with PasteboardService(rsd) as service:
        text = await service.get_text()
    if text is None:
        raise SystemExit("设备剪贴板为空（或不是文本）——先在 App 里点「复制全部」")
    if args.output:
        Path(args.output).write_text(text, encoding="utf-8")
        print(f"clipboard -> {args.output} ({len(text)} chars)")
    else:
        sys.stdout.write(text)


async def cmd_launch(args) -> None:
    proc = subprocess.run(
        [
            sys.executable,
            "-m",
            "pymobiledevice3",
            "developer",
            "core-device",
            "launch-application",
            args.bundle,
        ],
        capture_output=True,
        text=True,
    )
    if proc.returncode != 0:
        raise SystemExit(proc.stderr or proc.stdout)
    print(proc.stdout.strip()[:400])


async def cmd_screens(args) -> None:
    from pymobiledevice3.remote.core_device.device_info import DeviceInfoService

    rsd = await connect()
    async with DeviceInfoService(rsd) as info:
        print(await info.get_display_info())


async def cmd_record(args) -> None:
    rsd = await connect()
    dump = Path(args.output).with_suffix(".rtp")
    count = await capture_rtp_to_file(rsd, dump, duration=args.seconds)
    print(f"captured {count} RTP packets -> {dump}")
    convert(dump, Path(args.output))


async def cmd_convert(args) -> None:
    convert(Path(args.input), Path(args.output))


def convert(dump: Path, output: Path) -> None:
    """把 [4字节长度][RTP包] 的 dump 解成 Annex-B HEVC，再封装成 mp4。"""
    raw = dump.read_bytes()
    offset = 0
    fu_buffer = bytearray()
    nals: list[bytes] = []
    packets = 0
    while offset + 4 <= len(raw):
        size = struct.unpack(">I", raw[offset : offset + 4])[0]
        offset += 4
        packet = raw[offset : offset + size]
        offset += size
        packets += 1
        if len(packet) < 12:
            continue
        header_len = 12 + (packet[0] & 0x0F) * 4
        if packet[0] & 0x10:
            ext_len = int.from_bytes(packet[header_len + 2 : header_len + 4], "big")
            header_len += 4 + ext_len * 4
        payload = packet[header_len:]
        depacketize_hevc(payload, fu_buffer, nals)
    h265 = dump.with_suffix(".h265")
    with open(h265, "wb") as fp:
        for nal in nals:
            fp.write(b"\x00\x00\x00\x01")
            fp.write(nal)
    print(f"{packets} packets, {len(nals)} NALs -> {h265}")
    proc = subprocess.run(
        [ffmpeg_path(), "-y", "-hide_banner", "-loglevel", "error", "-f", "hevc", "-i", str(h265),
         "-c", "copy", "-tag:v", "hvc1", str(output)],
        capture_output=True,
        text=True,
    )
    if proc.returncode != 0:
        raise SystemExit(proc.stderr[-2000:])
    print(f"video -> {output}")


def main() -> None:
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest="cmd", required=True)

    p = sub.add_parser("shot")
    p.add_argument("output")
    p.set_defaults(func=cmd_shot)

    p = sub.add_parser("tap")
    p.add_argument("x", type=float)
    p.add_argument("y", type=float)
    p.add_argument("--hold", type=float, default=0.06)
    p.set_defaults(func=cmd_tap)

    p = sub.add_parser("swipe")
    p.add_argument("x1", type=float)
    p.add_argument("y1", type=float)
    p.add_argument("x2", type=float)
    p.add_argument("y2", type=float)
    p.add_argument("--duration", type=float, default=0.35)
    p.add_argument("--steps", type=int, default=18)
    p.add_argument("--edge", choices=sorted(EDGES), default="none")
    p.set_defaults(func=cmd_swipe)

    p = sub.add_parser("key")
    p.add_argument("name")
    p.set_defaults(func=cmd_key)

    p = sub.add_parser("type")
    p.add_argument("text")
    p.add_argument("--char-delay", type=float, default=0.04)
    p.add_argument("--inter-delay", type=float, default=0.02)
    p.set_defaults(func=cmd_type)

    p = sub.add_parser("paste")
    p.add_argument("text")
    p.set_defaults(func=cmd_paste)

    p = sub.add_parser("clipboard-get")
    p.add_argument("--output", default=None)
    p.set_defaults(func=cmd_clipboard_get)

    p = sub.add_parser("launch")
    p.add_argument("bundle")
    p.set_defaults(func=cmd_launch)

    p = sub.add_parser("screens")
    p.set_defaults(func=cmd_screens)

    p = sub.add_parser("record")
    p.add_argument("seconds", type=float)
    p.add_argument("output")
    p.set_defaults(func=cmd_record)

    p = sub.add_parser("convert")
    p.add_argument("input")
    p.add_argument("output")
    p.set_defaults(func=cmd_convert)

    parser.add_argument("--lease-wait", type=float, default=600, help="等手机锁最长秒数")
    args = parser.parse_args()

    # 单动作也排队：一台手机同时只允许一个驱动者（多 Agent 分工时不加锁会互相踩页面）。
    owner = "phone_tool:" + (os.environ.get("USERNAME") or "agent")
    lease = PhoneLease(owner, ROOT / ".tmp_phone_lease.json")
    lease.acquire(args.lease_wait)
    try:
        asyncio.run(args.func(args))
    finally:
        lease.release()


if __name__ == "__main__":
    main()
