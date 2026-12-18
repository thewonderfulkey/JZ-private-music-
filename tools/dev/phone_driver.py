"""真机脚本驱动：一次 RSD 连接里按脚本连续 tap/swipe/截图/录屏。

和 phone_tool.py 的分工：phone_tool 是"一条命令一个动作"（每次重开隧道，约 1s）；
这里要的是**同一连接里连点**（0.3s 内的操作、逐帧反馈），并能在动作期间录屏。

用法：

    python tools/dev/phone_driver.py --outdir .tmp_shots --steps steps.json
    python tools/dev/phone_driver.py --outdir .tmp_shots --steps-json '[
        {"t":"tap","x":0.5,"y":0.43},
        {"t":"sleep","ms":600},
        {"t":"tap","x":0.29,"y":0.83},
        {"t":"shot","name":"after_x"}
    ]'

步骤类型（坐标一律 0..1 屏幕比例，竖屏原生方向）：
    tap      x y [hold]              单击
    swipe    x1 y1 x2 y2 [ms]        拖动（默认 350ms）
    sleep    ms
    shot     name                    截图到 <outdir>/<name>.png
    rec_start name [max_seconds]     后台开始录屏（RTP -> mp4），默认最长 180s
    rec_stop                         停止录屏并转封装
    button   name                    硬件键（home / lock / volume-up ...），走 CLI
    launch   bundle                  启动 App（走 CLI，冷启动取证用）
    type     text                    文本注入，走 CLI（会占一条新隧道）

退出码：0 = 全部步骤执行完；2 = 有步骤失败（其余步骤继续，失败原因打到 stderr）。
"""
from __future__ import annotations

import argparse
import asyncio
import json
import os
import subprocess
import sys
import time
from pathlib import Path

from pymobiledevice3.remote import userspace_tunnel
from pymobiledevice3.remote.core_device.hid_service import (
    DIGITIZER_EDGE_NONE,
    IndigoHIDService,
)
from pymobiledevice3.remote.core_device.screen_capture_service import ScreenCaptureService
from pymobiledevice3.remote.core_device.screen_stream import capture_rtp_to_file

from phone_lease import PhoneLease

SERIAL = "00008120-0014286E36C2601E"
ROOT = Path(__file__).resolve().parents[2]


def _ffmpeg() -> str:
    try:
        import imageio_ffmpeg

        return imageio_ffmpeg.get_ffmpeg_exe()
    except Exception:  # noqa: BLE001
        return "ffmpeg"


def convert(dump: Path, output: Path) -> None:
    """把 [4字节长度][RTP包] 的 dump 解成 Annex-B HEVC，再封装成 mp4（同 phone_tool）。"""
    sys.path.insert(0, str(ROOT / "tools" / "dev"))
    from phone_tool import convert as _convert  # 复用同一份实现，别抄第二套

    _convert(dump, output)


class Driver:
    def __init__(self, rsd, outdir: Path) -> None:
        self.rsd = rsd
        self.outdir = outdir
        self.shots = 0
        self.lease = None
        self._rec: asyncio.Task | None = None
        self._rec_dump: Path | None = None
        self._rec_out: Path | None = None

    async def shot(self, name: str) -> None:
        async with ScreenCaptureService(self.rsd) as service:
            display_id = await service.active_display_unique_id()
            response = await service.capture_screenshot(display_unique_id=display_id)
        path = self.outdir / f"{name}.png"
        path.write_bytes(response["image"])
        self.shots += 1
        print(f"shot -> {path}")

    async def rec_start(self, name: str, max_seconds: float) -> None:
        if self._rec is not None:
            raise RuntimeError("录屏已经在跑")
        self._rec_dump = self.outdir / f"{name}.rtp"
        self._rec_out = self.outdir / f"{name}.mp4"
        dump = self._rec_dump
        self._rec = asyncio.create_task(
            capture_rtp_to_file(self.rsd, dump, duration=max_seconds)
        )
        print(f"rec start -> {self._rec_out} (max {max_seconds:.0f}s)")

    async def rec_stop(self) -> None:
        if self._rec is None:
            raise RuntimeError("没有在录屏")
        task, dump, out = self._rec, self._rec_dump, self._rec_out
        task.cancel()
        try:
            await task
        except asyncio.CancelledError:
            pass
        except Exception as exc:  # noqa: BLE001
            print(f"rec task ended: {exc}", file=sys.stderr)
        self._rec = None
        if dump is None or out is None or not dump.exists() or dump.stat().st_size == 0:
            raise RuntimeError("录屏没有拿到数据")
        convert(dump, out)
        print(f"rec -> {out} ({out.stat().st_size} bytes)")

    async def run(self, steps: list[dict]) -> int:
        failures = 0
        async with IndigoHIDService(self.rsd) as hid:
            for index, step in enumerate(steps, 1):
                kind = step.get("t")
                if self.lease is not None:
                    self.lease.touch()  # 每一步续期：活得久也不许被别人当过期抢走
                try:
                    if kind == "tap":
                        await hid.tap(
                            float(step["x"]), float(step["y"]), hold=float(step.get("hold", 0.06))
                        )
                    elif kind == "swipe":
                        duration = float(step.get("ms", 350)) / 1000
                        await hid.drag(
                            float(step["x1"]),
                            float(step["y1"]),
                            float(step["x2"]),
                            float(step["y2"]),
                            steps=int(step.get("steps", 18)),
                            duration=duration,
                            edge=DIGITIZER_EDGE_NONE,
                        )
                    elif kind == "sleep":
                        await asyncio.sleep(float(step.get("ms", 300)) / 1000)
                    elif kind == "shot":
                        await self.shot(step["name"])
                    elif kind == "rec_start":
                        await self.rec_start(
                            step.get("name", f"clip{index}"), float(step.get("max_seconds", 180))
                        )
                    elif kind == "rec_stop":
                        await self.rec_stop()
                    elif kind in ("button", "type", "launch"):
                        self._cli_action(step)
                    else:
                        raise ValueError(f"未知步骤类型 {kind!r}")
                except Exception as exc:  # noqa: BLE001
                    failures += 1
                    print(f"step {index} {kind} 失败: {exc}", file=sys.stderr)
        return failures

    def _cli_action(self, step: dict) -> None:
        """硬件键 / 文本注入：CLI 里维护了事件表，复用而不是再抄一份。"""
        if step["t"] == "button":
            args = ["developer", "core-device", "hid", "button", step["name"]]
        elif step["t"] == "launch":
            args = ["developer", "core-device", "launch-application", step["bundle"]]
            # launch-application 默认 --kill-existing：会把还在跑的 App 杀掉重开。
            # 需要「只回前台、保留进程内状态（如内存诊断环）」的步骤显式 keep_existing。
            if step.get("keep_existing"):
                args.append("--no-kill-existing")
        else:
            args = [
                "developer",
                "core-device",
                "universal-hid-service",
                "type",
                step["text"],
                "--char-delay",
                str(step.get("char_delay", 0.04)),
            ]
        proc = subprocess.run(
            [sys.executable, "-m", "pymobiledevice3", *args],
            capture_output=True,
            text=True,
        )
        if proc.returncode != 0:
            raise RuntimeError((proc.stderr or proc.stdout).strip()[:400])


async def main_async(args) -> int:
    outdir = Path(args.outdir)
    outdir.mkdir(parents=True, exist_ok=True)
    if args.steps:
        steps = json.loads(Path(args.steps).read_text(encoding="utf-8"))
    else:
        steps = json.loads(args.steps_json)
    lease = PhoneLease(args.lease, ROOT / ".tmp_phone_lease.json") if args.lease else None
    if lease:
        lease.acquire(args.lease_wait)
        print(f"lease {args.lease}: 拿到手机")
    try:
        rsd = await userspace_tunnel.establish_userspace_rsd(serial=SERIAL)
        driver = Driver(rsd, outdir)
        driver.lease = lease
        try:
            failures = await driver.run(steps)
        finally:
            if driver._rec is not None:  # 脚本忘了 rec_stop 也别丢录像
                try:
                    await driver.rec_stop()
                except Exception as exc:  # noqa: BLE001
                    print(f"收尾停止录屏失败: {exc}", file=sys.stderr)
    finally:
        if lease:
            lease.release()
    print(f"done: {driver.shots} shots, {failures} failures")
    return 0 if failures == 0 else 2


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--outdir", default=".tmp_shots")
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--steps", help="步骤 JSON 文件")
    group.add_argument("--steps-json", help="步骤 JSON 字符串")
    parser.add_argument("--lease", help="抢手机锁的持有者名字（多 Agent 分工时必填）")
    parser.add_argument("--lease-wait", type=float, default=900, help="等锁最长秒数")
    args = parser.parse_args()
    raise SystemExit(asyncio.run(main_async(args)))


if __name__ == "__main__":
    main()
