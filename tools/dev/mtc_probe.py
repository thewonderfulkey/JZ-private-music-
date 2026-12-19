"""MTC 截图判读：机器判据的“眼睛”。

为什么需要它：固定比例坐标会随列表滚动位置漂移（同一页搜索框 y 在 0.37/0.42/0.44
都出现过），点空会误触歌单行/红心——2026-12-12 已因此误改过老板的收藏。
本模块只做三件事，全部基于**当前这一帧截图**：

1. `keyboard_visible()`：键盘在不在（按底部 45% 区域“键帽灰”像素占比，实测
   键盘在 0.31、不在 0.008–0.023，阈值 0.12）。
2. `find_text()`：OCR 找一段文字（占位符/计数行/歌名），返回框中心比例坐标，
   给 runner 用“先认控件再点”。
3. `find_key()`：在键盘截图里找某个字母键的中心（按行段数+首段中心判行），
   给“点 x / 点 y”这类用例用。

CLI：
    python tools/dev/mtc_probe.py keyboard --shot X.png
    python tools/dev/mtc_probe.py find --shot X.png --text "搜索本页歌曲"
    python tools/dev/mtc_probe.py ocr --shot X.png
    python tools/dev/mtc_probe.py key --shot X.png --letter x
"""
from __future__ import annotations

import argparse
import json
import sys
import unicodedata
from pathlib import Path

from PIL import Image

KEYBOARD_THRESHOLD = 0.12          # 见模块注释的实测值
KEY_CAP_MIN, KEY_CAP_MAX = 55, 85  # 键帽灰的亮度范围
SAMPLE_STEP = 4                    # 抽样步长（像素）


def _rgb(path: str | Path) -> Image.Image:
    return Image.open(path).convert("RGB")


def keyboard_visible(path: str | Path) -> tuple[bool, float]:
    """键盘在不在：底部“键帽灰”占比 > 0.12 **且** 能找到至少一行键盘键位。

    只看亮度会在播放页误判（封面/大按钮也亮）；加一条键位行判据，两种页面都稳。
    """
    im = _rgb(path)
    w, h = im.size
    top = int(h * 0.55)
    region = im.crop((0, top, w, h))
    region = region.resize((max(1, w // SAMPLE_STEP), max(1, region.height // SAMPLE_STEP)))
    px = region.load()
    hit = total = 0
    for y in range(region.height):
        for x in range(region.width):
            r, g, b = px[x, y]
            total += 1
            if KEY_CAP_MIN <= (r + g + b) / 3 <= KEY_CAP_MAX:
                hit += 1
    ratio = hit / total if total else 0.0
    if ratio < KEYBOARD_THRESHOLD:
        return False, round(ratio, 4)
    return bool(_key_rows(im)), round(ratio, 4)


def _segments(im: Image.Image, y: int, threshold: int = 50) -> list[tuple[int, int]]:
    """一行像素里连续的“亮块”（键帽/卡片）区间。"""
    w = im.width
    px = im.load()
    out: list[tuple[int, int]] = []
    start = None
    for x in range(w):
        r, g, b = px[x, y]
        on = (r + g + b) / 3 > threshold
        if on and start is None:
            start = x
        elif not on and start is not None:
            if x - start > 30:
                out.append((start, x - 1))
            start = None
    if start is not None and w - start > 30:
        out.append((start, w - 1))
    return out


ROW1 = "qwertyuiop"
ROW2 = "asdfghjkl"
ROW3 = "zxcvbnm"          # 前面还有 shift、后面有 delete


def _key_rows(im: Image.Image) -> list[dict]:
    """在底部区域找键盘行：返回 [{y_ratio, letters, centers}]。

    行判定不用固定 y：按“段数 + 首段中心”认行，键盘上下移动也能找到。
    """
    w, h = im.size
    rows: list[dict] = []
    y = int(h * 0.60)
    while y < h:
        segs = _segments(im, y)
        centers = [((a + b) / 2) / w for a, b in segs]
        letters = None
        if len(segs) == 10:
            letters = ROW1
        elif len(segs) == 9 and centers and 0.09 < centers[0] < 0.12:
            letters = ROW2
        elif len(segs) == 9 and centers and 0.06 < centers[0] < 0.09:
            letters = " " + ROW3 + " "   # 占位对齐 shift / delete
        if letters:
            rows.append({"y_ratio": y / h, "letters": letters, "centers": centers})
        y += 6
    # 同一行会连续命中很多 y，按首段中心聚类成一行，取中位 y
    clustered: list[dict] = []
    for row in rows:
        for c in clustered:
            if abs(c["centers"][0] - row["centers"][0]) < 0.02 and len(c["centers"]) == len(row["centers"]):
                c["ys"].append(row["y_ratio"])
                break
        else:
            clustered.append({"letters": row["letters"], "centers": row["centers"], "ys": [row["y_ratio"]]})
    return [
        {"letters": c["letters"], "centers": c["centers"], "y_ratio": sum(c["ys"]) / len(c["ys"])}
        for c in clustered
    ]


def find_key(path: str | Path, letter: str) -> dict | None:
    """返回 {"x": 比例, "y": 比例}；找不到返回 None。"""
    im = _rgb(path)
    letter = letter.lower()
    for row in _key_rows(im):
        idx = row["letters"].find(letter)
        if idx >= 0 and idx < len(row["centers"]):
            return {"x": round(row["centers"][idx], 4), "y": round(row["y_ratio"], 4)}
    return None


_engine = None


def _ocr_engine():
    global _engine
    if _engine is None:
        from rapidocr_onnxruntime import RapidOCR

        _engine = RapidOCR()
    return _engine


def ocr_items(path: str | Path) -> list[dict]:
    """整屏 OCR：返回 [{text, score, box:[x1,y1,x2,y2], center:[x_ratio,y_ratio]}]。"""
    im = _rgb(path)
    import numpy as np

    result, _ = _ocr_engine()(np.array(im))
    items: list[dict] = []
    for box, text, score in result or []:
        xs = [p[0] for p in box]
        ys = [p[1] for p in box]
        x1, y1, x2, y2 = min(xs), min(ys), max(xs), max(ys)
        items.append(
            {
                "text": text,
                "score": float(score),
                "box": [round(x1, 1), round(y1, 1), round(x2, 1), round(y2, 1)],
                "center": [round((x1 + x2) / 2 / im.width, 4), round((y1 + y2) / 2 / im.height, 4)],
            }
        )
    return items


def ocr_region(path: str | Path, region: list[float]) -> list[dict]:
    """只 OCR 指定区域并放大 3 倍：低对比度的小字（计数行、搜索框内容）整屏 OCR 容易漏。

    region 用整图比例 [x1,y1,x2,y2]；返回的 center 仍换算回整图比例。
    """
    import numpy as np

    im = _rgb(path)
    w, h = im.size
    x1, y1, x2, y2 = region
    crop = im.crop((int(w * x1), int(h * y1), int(w * x2), int(h * y2)))
    if crop.width < 10 or crop.height < 10:
        return []
    # 放大只对“小区域”有意义；整列列表/播放页标题区放 3 倍会变成几千万像素，OCR 慢 5–10 倍。
    scale = 3 if crop.width * crop.height <= 400_000 else 1
    if scale > 1:
        crop = crop.resize((crop.width * scale, crop.height * scale), Image.LANCZOS)
    result, _ = _ocr_engine()(np.array(crop))
    items: list[dict] = []
    for box, text, score in result or []:
        xs = [p[0] for p in box]
        ys = [p[1] for p in box]
        cx = (min(xs) + max(xs)) / 2 / crop.width * (x2 - x1) + x1
        cy = (min(ys) + max(ys)) / 2 / crop.height * (y2 - y1) + y1
        items.append({"text": text, "score": float(score), "center": [round(cx, 4), round(cy, 4)]})
    return items


def _norm(text: str) -> str:
    # NFKC 折叠全角标点：OCR 把 UI 的 ASCII `+` 常读成全角 `＋`（D-S02 混音摘要实测），
    # 只去空格不够，会把「大雨＋雷声＋雨打窗」误判成缺失。只在这里做一次。
    folded = unicodedata.normalize("NFKC", "".join(text.split()))
    return (folded
            .replace("，", ",").replace("。", ".")
            .replace("（", "(").replace("）", ")"))


def find_text(path: str | Path, needle: str) -> dict | None:
    """按包含匹配（去空格）；返回命中最短的那条（最像目标控件）。"""
    target = _norm(needle)
    hits = [it for it in ocr_items(path) if target and target in _norm(it["text"])]
    if not hits:
        return None
    hits.sort(key=lambda it: len(it["text"]))
    it = hits[0]
    return {"text": it["text"], "score": it["score"], "center": it["center"], "box": it["box"]}


def dhash(path: str | Path, box: list[float] | None = None, size: int = 8) -> str:
    """封面同源判据：裁剪区 dHash（64 bit 十六进制）。box 为像素坐标 [x1,y1,x2,y2]。"""
    im = _rgb(path)
    if box:
        im = im.crop(tuple(int(v) for v in box))
    im = im.convert("L").resize((size + 1, size))
    px = im.load()
    bits = 0
    for y in range(size):
        for x in range(size):
            bits = (bits << 1) | (1 if px[x, y] > px[x + 1, y] else 0)
    return f"{bits:016x}"


def hamming(a: str, b: str) -> int:
    return bin(int(a, 16) ^ int(b, 16)).count("1")


def main() -> None:
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest="cmd", required=True)
    p_kb = sub.add_parser("keyboard")
    p_kb.add_argument("--shot", required=True)
    p_find = sub.add_parser("find")
    p_find.add_argument("--shot", required=True)
    p_find.add_argument("--text", required=True)
    p_ocr = sub.add_parser("ocr")
    p_ocr.add_argument("--shot", required=True)
    p_key = sub.add_parser("key")
    p_key.add_argument("--shot", required=True)
    p_key.add_argument("--letter", required=True)
    args = parser.parse_args()

    if args.cmd == "keyboard":
        ok, ratio = keyboard_visible(args.shot)
        print(json.dumps({"keyboard": ok, "ratio": ratio}, ensure_ascii=False))
    elif args.cmd == "find":
        print(json.dumps(find_text(args.shot, args.text), ensure_ascii=False))
    elif args.cmd == "ocr":
        print(json.dumps(ocr_items(args.shot), ensure_ascii=False, indent=1))
    elif args.cmd == "key":
        print(json.dumps(find_key(args.shot, args.letter), ensure_ascii=False))


if __name__ == "__main__":
    sys.exit(main())
