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
import re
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

import cv2
import numpy as np
from pymobiledevice3.exceptions import ConnectionTerminatedError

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
        self._marks: dict[str, set[str]] = {}
        self._vars: dict[str, str] = {}
        self._scan_state: dict[str, dict] = {}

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
                    if step.get("id"):
                        print(f"[PASS] {step['id']}: tap ({float(step['x']):.3f},{float(step['y']):.3f})", flush=True)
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
                elif kind == "ensure_root":
                    await self.ensure_root(hid, step)
                elif kind == "mark_region":
                    await self.mark_region(step)
                elif kind == "expect_new_rows":
                    await self.expect_new_rows(step)
                elif kind == "tap_longest":
                    await self.tap_longest(hid, step)
                elif kind == "tap_row":
                    await self.tap_row(hid, step)
                elif kind == "expect_var":
                    await self.expect_var(step)
                elif kind == "remember_var":
                    await self.remember_var(step)
                elif kind == "tap_var":
                    await self.tap_var(hid, step)
                elif kind == "scan_rows":
                    await self.scan_rows(hid, step)
                elif kind == "scan_issues":
                    await self.scan_issues(hid, step)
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
        needle = text.replace(" ", "").lower()
        while time.monotonic() < deadline:
            path = await self.capture()
            # 指定 region 时按区域放大 OCR：小字（搜索按钮、计数行）整屏 OCR 容易漏认。
            if region:
                items = [it for it in mtc_probe.ocr_region(path, region)
                         if needle in mtc_probe._norm(it["text"]).lower()]
            else:
                items = [it for it in mtc_probe.ocr_items(path)
                         if needle in mtc_probe._norm(it["text"]).lower()]
            items = [it for it in items if self._in_region(it, region)]
            if items and step.get("near"):
                # 同名控件很多时（「查看全部」），只认同一条横线上的那个：
                # 邻段的「查看全部」在 y 上差一大截，不能拿“最近的”凑数。
                anchors = [it for it in mtc_probe.ocr_items(path) if step["near"] in mtc_probe._norm(it["text"])]
                if not anchors:
                    await asyncio.sleep(0.4)
                    continue
                anchor_y = anchors[0]["center"][1]
                tol = float(step.get("near_tol", 0.06))
                items = [it for it in items if abs(it["center"][1] - anchor_y) <= tol]
                items.sort(key=lambda it: abs(it["center"][1] - anchor_y))
            elif items:
                items.sort(key=lambda it: len(it["text"]))
            if items:
                it = items[0]
                x, y = it["center"]
                # offset：点文字旁边的控件（如「锁定歌名」右侧的开关；文字本身不可点）。
                dx, dy = step.get("offset", [0, 0])
                x += float(dx)
                y += float(dy)
                # hold：长按唤出行的 contextMenu（默认是普通轻点）。
                await hid.tap(x, y, hold=float(step.get("hold", 0.08)))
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
        target_y = step.get("target_y")
        tol = float(step.get("tol", 0.05))
        for i in range(tries):
            path = await self.capture()
            hits = [
                it for it in mtc_probe.ocr_items(path)
                if text in mtc_probe._norm(it["text"])
            ]
            if target_y is not None:
                # 精确定位模式：把目标文字滚到 target_y（±tol）。慢速短拖，避免动量甩过头。
                if hits:
                    hit = min(hits, key=lambda it: abs(it["center"][1] - target_y))
                    y = hit["center"][1]
                    if abs(y - target_y) <= tol:
                        self.record({"id": step.get("id") or f"scroll_to:{text}"}, True,
                                    f"第 {i} 屏找到「{text}」@y={y:.2f}（目标 {target_y:.2f}±{tol:.2f}）")
                        return
                    delta = y - target_y
                    if delta > 0:
                        dist = min(max(delta * 0.9, 0.05), 0.28)
                        await hid.drag(0.5, 0.62, 0.5, 0.62 - dist, steps=24, duration=0.65,
                                       edge=DIGITIZER_EDGE_NONE)
                    else:
                        dist = min(max(-delta * 0.9, 0.05), 0.28)
                        await hid.drag(0.5, 0.42, 0.5, 0.42 + dist, steps=24, duration=0.65,
                                       edge=DIGITIZER_EDGE_NONE)
                    await asyncio.sleep(0.8)
                    continue
                await hid.drag(0.5, 0.72, 0.5, 0.38, steps=24, duration=0.65, edge=DIGITIZER_EDGE_NONE)
                await asyncio.sleep(0.8)
                continue
            centered = [it for it in hits if 0.18 <= it["center"][1] <= 0.80]
            if centered:
                self.record({"id": step.get("id") or f"scroll_to:{text}"}, True,
                            f"第 {i} 屏找到「{text}」@y={centered[0]['center'][1]:.2f}")
                return
            if hits:
                # 找到了但贴边（标题被导航栏切掉）：把它拉到屏幕中间，
                # 否则后面按 near 找「查看全部」会挑到邻段那个。
                if hits[0]["center"][1] < 0.18:
                    await hid.drag(0.5, 0.32, 0.5, 0.52, steps=14, duration=0.3, edge=DIGITIZER_EDGE_NONE)
                else:
                    await hid.drag(0.5, 0.72, 0.5, 0.52, steps=14, duration=0.3, edge=DIGITIZER_EDGE_NONE)
                await asyncio.sleep(0.7)
                continue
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

    async def ensure_root(self, hid, step: dict) -> None:
        """把 App 拉回列表根：播放页（全屏 cover）开着时点左上收起。

        只认播放页独有的「双击封面看歌词」——迷你条上的「正在播放」在列表页也有，
        拿它当判据会在列表页误点导航区。
        """
        for _ in range(3):
            path = await self.capture()
            texts = [mtc_probe._norm(it["text"]) for it in mtc_probe.ocr_items(path)]
            if any("双击封面看歌词" in t for t in texts):
                await hid.tap(0.052, 0.098, hold=0.08)
                await asyncio.sleep(0.9)
            else:
                break
        self.record({"id": step.get("id") or "ensure_root"}, True, "已回到列表根（或本来就在）")

    async def mark_region(self, step: dict) -> None:
        path = await self.capture()
        region = step["region"]
        rows = {
            mtc_probe._norm(it["text"])
            for it in mtc_probe.ocr_region(path, region)
            if len(mtc_probe._norm(it["text"])) >= 2
        }
        self._marks[step["id"]] = rows
        self.record(step, True, f"基线 {len(rows)} 行：{' / '.join(sorted(rows)[:6])}")

    async def expect_new_rows(self, step: dict) -> None:
        """区域内出现 ≥ min_delta 条基线里没有的文本行（联想面板/空态判据）。"""
        base = self._marks.get(step["against"], set())
        region = step["region"]
        min_delta = int(step.get("min_delta", 2))
        path = await self.capture()
        rows = {
            mtc_probe._norm(it["text"])
            for it in mtc_probe.ocr_region(path, region)
            if len(mtc_probe._norm(it["text"])) >= 2
        }
        new = sorted(rows - base)
        self.record(step, len(new) >= min_delta, f"新增 {len(new)} 行（需 ≥{min_delta}）：{' / '.join(new[:8])}")

    def _rows_in(self, path: Path, region: list[float], min_len: int = 2, tol: float = 0.018) -> list[list[dict]]:
        """把区域内 OCR 结果按 y 聚成“行”，每行按 x 从左到右。"""
        items = [
            it for it in mtc_probe.ocr_region(path, region)
            if len(mtc_probe._norm(it["text"])) >= min_len
        ]
        items.sort(key=lambda it: it["center"][1])
        rows: list[list[dict]] = []
        for it in items:
            if rows and abs(it["center"][1] - rows[-1][-1]["center"][1]) < tol:
                rows[-1].append(it)
            else:
                rows.append([it])
        for row in rows:
            row.sort(key=lambda it: it["center"][0])
        return rows

    async def tap_row(self, hid, step: dict) -> None:
        """点区域内第 index 行（0 起）的标题，并把标题记进变量，供播放页核对。"""
        region = step["region"]
        index = int(step.get("index", 0))
        path = await self.capture()
        rows = self._rows_in(path, region, int(step.get("min_len", 2)))
        skip = [mtc_probe._norm(x) for x in step.get("skip", []) if x]
        if skip:
            rows = [r for r in rows if not any(s in mtc_probe._norm(it["text"]) for it in r for s in skip)]
        if index >= len(rows):
            self.record(step, False, f"区域里只有 {len(rows)} 行，取第 {index + 1} 行失败")
            return
        row = rows[index]
        inside = [it for it in row if 0.26 <= it["center"][0] <= 0.72]
        cands = inside or [it for it in row if it["center"][0] > 0.12] or row
        if step.get("pick") == "title":
            title_item = min(cands, key=lambda it: (it["center"][1], it["center"][0]))
        else:
            title_item = max(cands, key=lambda it: len(it["text"]))
        title = title_item["text"]
        var = step.get("var", "row")
        self._vars[var] = title
        self._vars[var + "_all"] = " ".join(it["text"] for it in row)
        x, y = title_item["center"]
        await hid.tap(x, y, hold=0.08)
        self.record(step, True, f"第 {index + 1} 行「{title}」@({x:.3f},{y:.3f})")
    async def tap_longest(self, hid, step: dict) -> None:
        """点区域内最长的一段文字（榜单/B 站这类行名不可预知的页面）。"""
        region = step["region"]
        exclude = [mtc_probe._norm(x) for x in step.get("exclude", [])]
        path = await self.capture()
        items = [
            it for it in mtc_probe.ocr_region(path, region)
            if len(mtc_probe._norm(it["text"])) >= int(step.get("min_len", 2))
            and not any(x and x in mtc_probe._norm(it["text"]) for x in exclude)
        ]
        if not items:
            self.record(step, False, "区域里没有可点的文字")
            return
        pick = max(items, key=lambda it: len(mtc_probe._norm(it["text"])))
        var = step.get("var", "row")
        self._vars[var] = pick["text"]
        x, y = pick["center"]
        await hid.tap(x, y, hold=0.08)
        self.record(step, True, f"最长行「{pick['text']}」@({x:.3f},{y:.3f})")

    async def remember_var(self, step: dict) -> None:
        path = await self.capture()
        rows = self._rows_in(path, step["region"], int(step.get("min_len", 2)))
        index = int(step.get("index", 0))
        if index >= len(rows):
            self.record(step, False, f"区域里只有 {len(rows)} 行")
            return
        self._vars[step["var"]] = rows[index][0]["text"]
        self.record(step, True, f"{step['var']} = {rows[index][0]['text']}")

    async def tap_var(self, hid, step: dict) -> None:
        """点屏幕上与已记住变量同名的文字（如历史行）；按 y 从上到下取 index。"""
        name = step.get("var", "")
        value = self._vars.get(name)
        if not value:
            self.record(step, False, f"变量 {name} 没有值")
            return
        want = mtc_probe._norm(value)
        if not step.get("keep_suffix"):
            for cut in ("…", "...", "（", "("):
                want = want.split(cut)[0]
        region = step.get("region")
        path = await self.capture()
        items = mtc_probe.ocr_region(path, region) if region else mtc_probe.ocr_items(path)
        hits = []
        for it in items:
            text = mtc_probe._norm(it["text"])
            if not self._in_region(it, region):
                continue
            if (text == want) if step.get("exact", True) else (want in text):
                hits.append(it)
        skip = [mtc_probe._norm(x) for x in step.get("skip", []) if x]
        if skip:
            hits = [it for it in hits if not any(s in mtc_probe._norm(it["text"]) for s in skip)]
        hits.sort(key=lambda it: it["center"][1])
        index = int(step.get("index", 0))
        if index >= len(hits):
            self.record(step, False, f"屏幕上与「{value}」相同的文字有 {len(hits)} 处，取第 {index + 1} 处失败")
            return
        it = hits[index]
        x, y = it["center"]
        await hid.tap(x, y, hold=0.08)
        self.record(step, True, f"点「{it['text']}」@({x:.3f},{y:.3f})")

    async def expect_var(self, step: dict) -> None:
        var = self._vars.get(step["var"])
        if not var:
            self.record(step, False, f"变量 {step['var']} 没有值")
            return
        clean = mtc_probe._norm(var)
        if not step.get("keep_suffix"):
            for cut in ("…", "...", "（", "("):
                clean = clean.split(cut)[0]
        want = clean[: int(step.get("prefix", 6))]
        path = await self.capture()
        items = mtc_probe.ocr_items(path)
        if step.get("region"):
            items = items + mtc_probe.ocr_region(path, step["region"])
        hit = [it["text"] for it in items if want and want in mtc_probe._norm(it["text"])]
        self.record(step, bool(hit), f"期望「{var}」→ 比「{want}」，{'命中 ' + hit[0] if hit else '本屏没找到'}")

    @staticmethod
    def _cover_bbox(shot, roi: tuple[int, int, int, int]):
        """在 ROI 里找封面：封面是画面里唯一“锐利”的大块，背景是模糊/纯色。"""
        g = cv2.cvtColor(shot, cv2.COLOR_BGR2GRAY)
        g = cv2.GaussianBlur(g, (3, 3), 0)
        mag = np.abs(cv2.Laplacian(g, cv2.CV_32F, ksize=3))
        mag = cv2.blur(mag, (9, 9))
        mask = (mag > 18).astype(np.uint8) * 255
        mask = cv2.morphologyEx(mask, cv2.MORPH_CLOSE, np.ones((15, 15), np.uint8))
        x1, y1, x2, y2 = roi
        sub = np.zeros_like(mask)
        sub[y1:y2, x1:x2] = mask[y1:y2, x1:x2]
        cnts, _ = cv2.findContours(sub, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
        if not cnts:
            return None
        x, y, w, h = cv2.boundingRect(max(cnts, key=cv2.contourArea))
        side = min(w, h)
        if side < 20:
            return None
        return x + (w - side) // 2, y + (h - side) // 2, side, side

    @staticmethod
    def _cover_score(row_cover, player_shot) -> float | None:
        """行缩略图 vs 播放页封面：多尺度模板匹配，取最高相关。同图 >0.75，异图 <0.6。"""
        if row_cover is None or player_shot is None:
            return None
        best = 0.0
        h, w = player_shot.shape[:2]
        top = int(h * 0.05)
        for frac in (0.45, 0.5, 0.55, 0.6, 0.65, 0.7, 0.75, 0.8, 0.85, 0.9, 0.95):
            size = int(w * frac)
            if size > h - top - 1:
                continue
            tpl = cv2.resize(row_cover, (size, size))
            res = cv2.matchTemplate(player_shot[top:h, :, :], tpl, cv2.TM_CCOEFF_NORMED)
            best = max(best, float(res.max()))
        return round(best, 3) if best else None

    @staticmethod
    def _on_player_page(path: Path) -> bool:
        # 真机播放页：顶部有播放模式（列表循环/单曲循环…）且底部有「播放列表」；列表页只有 MiniPlayer。
        top = [mtc_probe._norm(it["text"])
               for it in mtc_probe.ocr_region(path, [0.34, 0.075, 0.66, 0.14])]
        if any(any(k in t for k in ("列表循环", "单曲循环", "随机播放", "顺序播放")) for t in top):
            return True
        bottom = [mtc_probe._norm(it["text"])
                  for it in mtc_probe.ocr_region(path, [0.20, 0.88, 0.62, 0.97])]
        return any("播放列表" in t for t in bottom)

    async def _back_to_list(self, hid, tag: str, done: int) -> Path:
        """确认当前在列表页；若停在播放页（返回按钮偶尔丢点）就先收起再重截。"""
        for _ in range(3):
            path = await self.capture(f"{tag}_list_{done:02d}")
            if not self._on_player_page(path):
                return path
            await hid.tap(0.107, 0.104, hold=0.08)
            await asyncio.sleep(1.0)
        return await self.capture(f"{tag}_list_{done:02d}")

    async def _list_to_top(self, hid) -> None:
        """把当前列表滚回顶部（返回列表后系统可能停在别的行，逐行扫描要确定顺序）。"""
        for _ in range(2):
            await hid.drag(0.5, 0.38, 0.5, 0.72, steps=16, duration=0.3, edge=DIGITIZER_EDGE_NONE)
            await asyncio.sleep(0.35)

    async def scan_rows(self, hid, step: dict) -> None:
        """逐行扫描：每首点开播放页，比对标题/歌手/封面，回列表继续下一首。

        2026-12-12 老板指出：封面类 bug 只在个别歌上出现（B 站二创榜《雨爱》《恋人》），
        只点第一行等于没测。这个步骤就是为了把“抽一行”变成“整列逐首”。

        封面判分按 `cover_series` 秒数连拍多次：解析完成后封面可能被二次覆盖，
        只看打开后 2.8s 那一张会漏掉“先对后错”。
        """
        region = step["region"]
        tag = step.get("tag", "scan")
        skip = [mtc_probe._norm(x) for x in step.get("skip", []) if x]
        max_rows = int(step.get("max_rows", 20))
        threshold = float(step.get("cover_threshold", 0.75))
        series = sorted(float(x) for x in step.get("cover_series", []) or [])
        state = self._scan_state.setdefault(tag, {"consumed": set(), "done": 0})
        consumed: set[str] = state["consumed"]
        done: int = state["done"]
        dry = 0
        # 断线重连后步骤会从头跑一遍：先把可能开着的播放页收起，回到列表。
        await self._back_to_list(hid, tag, done)
        row_tol = float(step.get("row_tol", 0.032))
        while done < max_rows and dry < 3:
            list_path = await self._back_to_list(hid, tag, done)
            await self._list_to_top(hid)
            list_path = await self._back_to_list(hid, tag, done)
            shot = cv2.imread(str(list_path))
            if shot is None:
                self.record({"id": f"{tag}.abort"}, False, "读不到列表截图")
                return
            rows = self._rows_in(list_path, region, tol=row_tol)
            if skip:
                rows = [r for r in rows if not any(s in mtc_probe._norm(it["text"]) for it in r for s in skip)]
            pick = None
            for row in rows:
                lines = [it for it in row
                         if 0.24 <= it["center"][0] <= 0.78
                         and not re.search(r"\d+(?:\.\d+)?万?热$", mtc_probe._norm(it["text"]))]
                if not lines:
                    continue
                lines.sort(key=lambda it: it["center"][1])
                title_item = lines[0]
                singer = lines[1]["text"] if len(lines) > 1 else ""
                key = mtc_probe._norm(title_item["text"]) + "|" + mtc_probe._norm(singer)
                if key not in consumed:
                    pick = (title_item, singer, key)
                    break
            if pick is None:
                await hid.drag(0.5, 0.75, 0.5, 0.45, steps=18, duration=0.35, edge=DIGITIZER_EDGE_NONE)
                await asyncio.sleep(0.8)
                dry += 1
                continue

            title_item, singer, key = pick
            title = title_item["text"]
            # OCR 需要 2–3 秒；页面在出现后可能自动滚到“正在播放”那首。
            # 先让页面静下来，再用刚截到的坐标点，避免点到别的行。
            await asyncio.sleep(float(step.get("settle", 2000)) / 1000)
            height, width = shot.shape[:2]
            yc = int(title_item["center"][1] * height)
            roi = (0, max(0, yc - int(height * 0.05)), int(width * 0.36), min(height, yc + int(height * 0.07)))
            bb = self._cover_bbox(shot, roi)
            row_cover = None
            if bb:
                x, y, w, h = bb
                row_cover = shot[y:y+h, x:x+w]
                cv2.imwrite(str(self.outdir / f"{tag}_r{done:02d}_row.png"), row_cover)

            opened = False
            texts: list[str] = []
            samples: list[tuple[float, Path]] = []
            tx = float(title_item["center"][0])
            ty = float(title_item["center"][1])
            timeline = series or [float(step.get("open_wait", 2800)) / 1000]
            for attempt in range(2):
                samples = []
                async with IndigoHIDService(self.rsd) as tap_hid:
                    await tap_hid.tap(tx, ty, hold=0.06)
                await asyncio.sleep(1.2)
                probe = await self.capture(f"{tag}_r{done:02d}_aftertap_{attempt}")
                if not self._on_player_page(probe):
                    # 点行只起播并显示 MiniPlayer（与 UI 用例一致）；点 MiniPlayer 才打开播放页。
                    async with IndigoHIDService(self.rsd) as tap_hid:
                        await tap_hid.tap(0.30, 0.84, hold=0.06)
                    await asyncio.sleep(1.6)
                    probe = await self.capture(f"{tag}_r{done:02d}_aftermini_{attempt}")
                if self._on_player_page(probe):
                    opened = True
                    t_open = time.monotonic()
                    for t in timeline:
                        wait = t - (time.monotonic() - t_open)
                        if wait > 0:
                            await asyncio.sleep(wait)
                        p = await self.capture(f"{tag}_r{done:02d}_player_{t:g}s")
                        samples.append((t, p))
                    # 标题/歌手以首个封面拍为准（播放页可能稍后完成标题渲染）。
                    if samples:
                        texts = [mtc_probe._norm(it["text"])
                                 for it in mtc_probe.ocr_region(samples[0][1], [0.0, 0.42, 1.0, 0.70])]
                    break
                await asyncio.sleep(0.8)
            clean = mtc_probe._norm(title)
            for cut in ("…", "（", "("):
                clean = clean.split(cut)[0]
            want_title = clean[:6]
            title_ok = bool(want_title) and any(want_title in t for t in texts)
            want_singer = mtc_probe._norm(singer).split("·")[0].split(",")[0][:4]
            singer_ok = (not want_singer) or any(want_singer in t for t in texts)
            scores: list[tuple[float, float]] = []
            if opened and row_cover is not None:
                for t, p in sorted(samples, key=lambda x: x[0]):
                    img = cv2.imread(str(p))
                    s = self._cover_score(row_cover, img) if img is not None else None
                    if s is not None:
                        scores.append((t, s))
            score_txt = "/".join(f"{s:.3f}@{t:g}s" for t, s in scores) if scores else "None"
            cover_ok = (not scores) or all(s >= threshold for _, s in scores)
            flip = len(scores) >= 2 and scores[0][1] >= threshold and any(s < threshold for _, s in scores[1:])
            scores_txt = (" 先对后错!" if flip else "")
            ok = opened and title_ok and singer_ok and cover_ok
            self.record(
                {"id": f"{tag}.{done + 1}"},
                ok,
                f"『{title}』/『{singer}』 点({tx:.3f},{ty:.3f}) 打开={opened} 标题={title_ok} 歌手={singer_ok} 封面={score_txt}{scores_txt}",
            )
            consumed.add(key)
            done += 1
            state["done"] = done
            dry = 0
            if opened:
                await hid.tap(0.107, 0.104, hold=0.08)
                await asyncio.sleep(1.2)
        await self._back_to_list(hid, tag, done)
        await self._list_to_top(hid)
        self.record({"id": f"{tag}.done"}, done > 0, f"共扫 {done} 行")

    async def scan_issues(self, hid, step: dict) -> None:
        """在往期选择器里逐期查找某段文字（B 站二创榜《恋人》只在旧期出现）。

        每期先在列表里滚 max_scroll 屏 OCR，命中即记 PASS；没命中记 FAIL 并说明扫了几屏。
        """
        opener = step.get("opener", "期")
        text = mtc_probe._norm(step["text"])
        max_scroll = int(step.get("max_scroll", 4))
        for label in step["labels"]:
            for _ in range(4):  # 回到列表顶部，往期入口只在顶部
                await hid.drag(0.5, 0.32, 0.5, 0.78, steps=18, duration=0.3, edge=DIGITIZER_EDGE_NONE)
                await asyncio.sleep(0.35)
            path = await self.capture()
            entries = [it for it in mtc_probe.ocr_items(path) if opener in mtc_probe._norm(it["text"])]
            if not entries:
                self.record({"id": f"{step.get('tag', 'issue')}.{label}"}, False, f"找不到往期入口「{opener}」")
                continue
            x, y = entries[0]["center"]
            await hid.tap(x, y, hold=0.08)
            await asyncio.sleep(1.0)
            path = await self.capture()
            targets = [it for it in mtc_probe.ocr_items(path) if mtc_probe._norm(label) in mtc_probe._norm(it["text"])]
            if not targets:
                self.record({"id": f"{step.get('tag', 'issue')}.{label}"}, False, f"往期面板里没有「{label}」")
                continue
            x, y = targets[0]["center"]
            await hid.tap(x, y, hold=0.08)
            await asyncio.sleep(float(step.get("load_wait", 2600)) / 1000)
            found = False
            for screen in range(max_scroll):
                path = await self.capture()
                if any(text in mtc_probe._norm(it["text"]) for it in mtc_probe.ocr_items(path)):
                    found = True
                    break
                await hid.drag(0.5, 0.76, 0.5, 0.44, steps=18, duration=0.35, edge=DIGITIZER_EDGE_NONE)
                await asyncio.sleep(0.7)
            self.record(
                {"id": f"{step.get('tag', 'issue')}.{label}"},
                found,
                f"{label}：{'找到' if found else '没找到'}{text}（扫 {screen + 1} 屏）",
            )

    async def expect_text(self, step: dict, want: bool) -> None:
        text = step["text"]
        region = step.get("region")
        needle = text.replace(" ", "").lower()
        path = await self.capture()
        all_items = mtc_probe.ocr_region(path, region) if region else mtc_probe.ocr_items(path)
        items = [it for it in all_items if needle in mtc_probe._norm(it["text"]).lower()]
        if not region:
            items = [it for it in items if self._in_region(it, region)]
        hit = bool(items)
        detail = f"屏幕上{'有' if hit else '没有'}「{text}」"
        if hit:
            detail += f"（{items[0]['text']} @{items[0]['center']}）"
        else:
            # 诊断页长事件会按行宽折行（如 `22:01:56 [info] recognize.early.kugou:skip-` / `silent`）：
            # 单条 OCR 命中不到时，按屏上阅读顺序拼接后再找一次（跨行匹配），不把折行误判成缺失。
            joined = "".join(mtc_probe._norm(it["text"]).lower() for it in all_items)
            if needle in joined:
                hit = True
                detail = f"屏幕上有「{text}」（跨行匹配）"
            else:
                seen = " / ".join(it["text"] for it in all_items[:6])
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
            for attempt in range(3):
                try:
                    await runner.run(steps)
                    break
                except ConnectionTerminatedError:
                    print(f"USB 连接断开，第 {attempt + 1} 次重连后从步骤头继续 ...", file=sys.stderr)
                    await asyncio.sleep(2)
                    rsd = await userspace_tunnel.establish_userspace_rsd(serial=SERIAL)
                    runner.rsd = rsd
                    runner.driver.rsd = rsd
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
