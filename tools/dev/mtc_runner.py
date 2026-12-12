"""MTC 真机用例执行器：先认控件，再点；所有机器判据落 manifest。

为什么要另起一个 runner，而不是继续用 phone_driver 的固定坐标：
2026-12-12 实测同一页搜索框的 y 会随列表滚动状态在 0.37/0.42/0.44 之间变，
固定坐标点空过一次红心（误改老板收藏）。这里每一步都**先截图、再认**：

- `tap_text`  ：OCR 找文字 → 点它的框中心（可限定屏幕区域，避开同名文字）
- `tap_key`   ：从键盘截图里找字母键中心
- `expect_keyboard` / `expect_text` / `expect_no_text`：机器判据，写进结果

步骤格式（JSON 数组）：

    {"t": "tap_text", "text": "收藏", "region": [0, 0.9, 1, 1]}
    {"t": "tap_key", "letter": "x"}
    {"t": "expect_keyboard", "value": true, "id": "S02.2"}
    {"t": "expect_text", "text": "共 2 首", "id": "S02.2b"}
    {"t": "shot", "name": "s2_x"}
    {"t": "sleep", "ms": 700}
    {"t": "tap", "x": 0.5, "y": 0.5}
    {"t": "swipe", "x1": 0.5, "y1": 0.6, "x2": 0.5, "y2": 0.3}
    {"t": "type", "text": "abc"}
    {"t": "launch", "bundle": "com.jz.musichelper"}
    {"t": "button", "name": "home"}
    {"t": "rec_start", "name": "clip", "max_seconds": 60}
    {"t": "rec_stop"}

用法：

    python tools/dev/mtc_runner.py --outdir .tmp_shots/mtc/S02 `
      --case S02 --lease lead-mtc --steps tools/dev/scenarios/mtc/S02.json

退出码：0 = 所有判据通过；2 = 有判据失败；1 = 执行错误。
"""
from __future__ import annotations

import argparse
import asyncio
import json
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from pymobiledevice3.remote import userspace_tunnel
from pymobiledevice3.remote.core_device.hid_service import (
    DIGITIZER_EDGE_NONE,
    IndigoHIDService,
)
from pymobiledevice3.remote.core_device.screen_capture_service import ScreenCaptureService

import mtc_probe
from phone_driver import Driver, SERIAL
from phone_lease import PhoneLease

ROOT = Path(__file__).resolve().parents[2]


class MtcRunner:
    def __init__(self, rsd, outdir: Path, case: str) -> None:
        self.rsd = rsd
        self.outdir = outdir
        self.case = case
        self.driver = Driver(rsd, outdir)
        self.results: list[dict] = []
        self.files: list[Path] = []
        self._probe_no = 0
        self._keyboard = None  # 最近一次键盘判据，供日志

    async def capture(self, name: str | None = None) -> Path:
        async with ScreenCaptureService(self.rsd) as service:
            display_id = await service.active_display_unique_id()
            response = await service.capture_screenshot(display_unique_id=display_id)
        if name is None:
            self._probe_no += 1
            name = f"{self.case}_probe_{self._probe_no:02d}"
        path = self.outdir / f"{name}.png"
        path.write_bytes(response["image"])
        if name not in [f.stem for f in self.files]:
            self.files.append(path)
        return path

    async def shot(self, name: str) -> None:
        path = await self.capture(name)
        print(f"shot -> {path}")

    def record(self, step: dict, ok: bool, detail: str) -> None:
        row = {
            "id": step.get("id") or step.get("t"),
            "step": step,
            "ok": ok,
            "detail": detail,
        }
        self.results.append(row)
        mark = "PASS" if ok else "FAIL"
        print(f"[{mark}] {row['id']}: {detail}")

    async def run(self, steps: list[dict]) -> None:
        async with IndigoHIDService(self.rsd) as hid:
            for step in steps:
                kind = step.get("t")
                if kind == "tap":
                    await hid.tap(float(step["x"]), float(step["y"]), hold=float(step.get("hold", 0.06)))
                elif kind == "swipe":
                    await hid.drag(
                        float(step["x1"]), float(step["y1"]), float(step["x2"]), float(step["y2"]),
                        steps=int(step.get("steps", 18)),
                        duration=float(step.get("ms", 350)) / 1000,
                        edge=DIGITIZER_EDGE_NONE,
                    )
                elif kind == "sleep":
                    await asyncio.sleep(float(step.get("ms", 300)) / 1000)
                elif kind == "shot":
                    await self.shot(step["name"])
                elif kind == "rec_start":
                    await self.driver.rec_start(step.get("name", "clip"), float(step.get("max_seconds", 60)))
                elif kind == "rec_stop":
                    await self.driver.rec_stop()
                elif kind in ("type", "launch", "button"):
                    self.driver._cli_action(step)
                elif kind == "tap_text":
                    await self.tap_text(hid, step)
                elif kind == "tap_text_optional":
                    await self.tap_text(hid, {**step, "optional": True})
                elif kind == "scroll_to":
                    await self.scroll_to(hid, step)
                elif kind == "tap_key":
                    await self.tap_key(hid, step)
                elif kind == "expect_keyboard":
                    await self.expect_keyboard(step)
                elif kind == "expect_text":
                    await self.expect_text(step, want=True)
                elif kind == "expect_no_text":
                    await self.expect_text(step, want=False)
                else:
                    raise ValueError(f"未知步骤 {kind!r}")

    def _in_region(self, item: dict, region: list[float] | None) -> bool:
        if not region:
            return True
        x, y = item["center"]
        x1, y1, x2, y2 = region
        return x1 <= x <= x2 and y1 <= y <= y2

    async def tap_text(self, hid, step: dict) -> None:
        text = step["text"]
        region = step.get("region")
        deadline = time.monotonic() + float(step.get("timeout", 8))
        while time.monotonic() < deadline:
            path = await self.capture()
            items = [it for it in mtc_probe.ocr_items(path) if text in mtc_probe._norm(it["text"])]
            items = [it for it in items if self._in_region(it, region)]
            if items and step.get("near"):
                # 同名控件很多时（「查看全部」），选离锚点文字最近的那个
                anchors = [it for it in mtc_probe.ocr_items(path) if step["near"] in mtc_probe._norm(it["text"])]
                if not anchors:
                    await asyncio.sleep(0.4)
                    continue
                anchor_y = anchors[0]["center"][1]
                items.sort(key=lambda it: abs(it["center"][1] - anchor_y))
            elif items:
                items.sort(key=lambda it: len(it["text"]))
            if items:
                it = items[0]
                x, y = it["center"]
                await hid.tap(x, y, hold=0.08)
                self.record(
                    {"id": step.get("id") or f"tap_text:{text}"},
                    True,
                    f"OCR「{it['text']}」@({x:.3f},{y:.3f})",
                )
                return
            await asyncio.sleep(0.4)
        if step.get("optional"):
            self.record({"id": step.get("id") or f"tap_text:{text}"}, True, f"「{text}」未出现（可忽略）")
        else:
            self.record({"id": step.get("id") or f"tap_text:{text}"}, False, f"找不到文字「{text}」")

    async def scroll_to(self, hid, step: dict) -> None:
        text = step["text"]
        tries = int(step.get("max", 6))
        for i in range(tries):
            path = await self.capture()
            if any(text in mtc_probe._norm(it["text"]) for it in mtc_probe.ocr_items(path)):
                self.record({"id": step.get("id") or f"scroll_to:{text}"}, True, f"第 {i} 屏找到「{text}」")
                return
            await hid.drag(0.5, 0.75, 0.5, 0.35, steps=18, duration=0.35, edge=DIGITIZER_EDGE_NONE)
            await asyncio.sleep(0.7)
        self.record({"id": step.get("id") or f"scroll_to:{text}"}, False, f"滚 {tries} 屏仍没找到「{text}」")

    async def tap_key(self, hid, step: dict) -> None:
        letter = step["letter"]
        path = await self.capture()
        key = mtc_probe.find_key(path, letter)
        if not key:
            self.record({"id": step.get("id") or f"tap_key:{letter}"}, False, f"键盘上找不到键 {letter}")
            return
        await hid.tap(key["x"], key["y"], hold=0.06)
        self.record(
            {"id": step.get("id") or f"tap_key:{letter}"},
            True,
            f"键 {letter} @({key['x']:.3f},{key['y']:.3f})",
        )

    async def expect_keyboard(self, step: dict) -> None:
        want = bool(step.get("value", True))
        path = await self.capture()
        ok, ratio = mtc_probe.keyboard_visible(path)
        self._keyboard = ok
        self.record(step, ok == want, f"键盘={'在' if ok else '不在'}（键帽占比 {ratio}），期望={'在' if want else '不在'}")

    async def expect_text(self, step: dict, want: bool) -> None:
        text = step["text"]
        region = step.get("region")
        path = await self.capture()
        if region:
            items = [it for it in mtc_probe.ocr_region(path, region) if text.replace(" ", "") in mtc_probe._norm(it["text"])]
        else:
            items = [it for it in mtc_probe.ocr_items(path) if text in mtc_probe._norm(it["text"])]
            items = [it for it in items if self._in_region(it, region)]
        hit = bool(items)
        detail = f"屏幕上{'有' if hit else '没有'}「{text}」"
        if hit:
            detail += f"（{items[0]['text']} @{items[0]['center']}）"
        else:
            seen = " / ".join(it["text"] for it in (mtc_probe.ocr_region(path, region) if region else mtc_probe.ocr_items(path))[:6])
            detail += f"；本屏 OCR: {seen}"
        self.record(step, hit == want, detail)


async def main_async(args) -> int:
    outdir = Path(args.outdir)
    outdir.mkdir(parents=True, exist_ok=True)
    steps = json.loads(Path(args.steps).read_text(encoding="utf-8")) if args.steps else json.loads(args.steps_json)

    lease = PhoneLease(args.lease, ROOT / ".tmp_phone_lease.json") if args.lease else None
    if lease:
        lease.acquire(args.lease_wait)
        print(f"lease {args.lease}: 拿到手机")
    try:
        rsd = await userspace_tunnel.establish_userspace_rsd(serial=SERIAL)
        runner = MtcRunner(rsd, outdir, args.case or "MTC")
        try:
            await runner.run(steps)
        finally:
            if runner.driver._rec is not None:
                try:
                    await runner.driver.rec_stop()
                except Exception as exc:  # noqa: BLE001
                    print(f"收尾停止录屏失败: {exc}", file=sys.stderr)
    finally:
        if lease:
            lease.release()

    failed = [r for r in runner.results if not r["ok"]]
    manifest = {
        "case": args.case,
        "captured_at": time.strftime("%Y-%m-%dT%H:%M:%S%z"),
        "device": SERIAL,
        "verdict": "PASS" if not failed else "FAIL",
        "results": runner.results,
        "files": [str(p) for p in runner.files],
    }
    (outdir / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"verdict: {manifest['verdict']}  ({len(runner.results) - len(failed)}/{len(runner.results)} passed)")
    return 0 if not failed else 2


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--outdir", default=".tmp_shots/mtc/run")
    parser.add_argument("--case", default="MTC")
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--steps")
    group.add_argument("--steps-json")
    parser.add_argument("--lease", default=None)
    parser.add_argument("--lease-wait", type=float, default=900)
    args = parser.parse_args()
    raise SystemExit(asyncio.run(main_async(args)))


if __name__ == "__main__":
    main()
