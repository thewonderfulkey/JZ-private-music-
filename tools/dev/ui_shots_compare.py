#!/usr/bin/env python3
"""把旧版真机截图与本次 CI 模拟器截图拼成「旧 | 新」对照图（证据用）。

用法：
  python tools/dev/ui_shots_compare.py [--round v3-UI-S1]

输入：
  evidence/<round>/old/*.jpg                       旧版 2.4.229 真机（已压缩 720px 宽）
  evidence/<round>/simulator/**/player-cover.png   本次 CI evidence-v3-shots（可选）
输出：
  evidence/<round>/compare-stage1/*.png            高 720、左旧右新（缺新图时只放旧图并标注）

只读输入；只写 evidence/<round>/compare-stage1/。新截图没抓到时打印「缺新图」但 exit 0。
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FONT_CANDIDATES = (
    r"C:\Windows\Fonts\msyh.ttc",
    r"C:\Windows\Fonts\simhei.ttf",
    "/System/Library/Fonts/PingFang.ttc",
    "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc",
)
TARGET_H = 720
LABEL_H = 44
GAP = 16
BG = (245, 243, 238)
INK = (36, 34, 30)


def _font(size: int):
    from PIL import ImageFont
    for cand in FONT_CANDIDATES:
        if Path(cand).is_file():
            try:
                return ImageFont.truetype(cand, size)
            except OSError:
                continue
    return ImageFont.load_default()


def _load(path: Path):
    from PIL import Image
    im = Image.open(path).convert("RGB")
    w, h = im.size
    return im.resize((max(1, round(w * TARGET_H / h)), TARGET_H))


def _find_new(sim_root: Path, names: list[str]) -> Path | None:
    if not sim_root.is_dir():
        return None
    candidates: list[Path] = []
    for name in names:
        candidates.extend(sorted(sim_root.rglob(name)))
    return candidates[0] if candidates else None


def _pair(out: Path, title: str, old: Path | None, new: Path | None, font, small) -> bool:
    from PIL import Image, ImageDraw
    tiles = []
    labels = []
    if old and old.is_file():
        tiles.append(_load(old))
        labels.append("旧版 2.4.229")
    if new and new.is_file():
        tiles.append(_load(new))
        labels.append("v3 阶段1（模拟器）")
    if not tiles:
        return False
    width = sum(t.width for t in tiles) + GAP * (len(tiles) - 1)
    canvas = Image.new("RGB", (width, TARGET_H + LABEL_H), BG)
    draw = ImageDraw.Draw(canvas)
    x = 0
    for tile, label in zip(tiles, labels):
        canvas.paste(tile, (x, LABEL_H))
        draw.text((x + 8, 10), label, fill=INK, font=small)
        x += tile.width + GAP
    draw.text((width - 8, 10), title, fill=INK, font=small, anchor="ra")
    dst = out / f"{title}.png"
    canvas.save(dst)
    print(f"✔ {dst.relative_to(ROOT)}  ({' + '.join(labels)})")
    return True


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--round", default="v3-UI-S1")
    args = ap.parse_args()
    ev = ROOT / "evidence" / args.round
    old = ev / "old"
    sim = ev / "simulator"
    out = ev / "compare-stage1"
    out.mkdir(parents=True, exist_ok=True)
    if not old.is_dir():
        print(f"✘ 缺旧版截图目录：{old}")
        return 1
    font = _font(22)
    small = _font(16)

    pairs = [
        ("01-播放页封面", old / "player-cover.jpg", ["player-cover.png"]),
        ("02-播放页歌词", old / "player-lyrics.jpg", ["player-lyrics.png", "player-lyrics-*.png"]),
        ("03-开屏", old / "launch.jpg", ["splash.png"]),
        ("04-发现页（旧暗-新暗）", old / "discover.jpg", ["dark-s2.png"]),
    ]
    made = 0
    for title, old_path, new_names in pairs:
        new_path = _find_new(sim, new_names)
        if new_path is None:
            print(f"… {title}：缺新图（{new_names}），只放旧版；等 simulator artifact 抓取后重跑")
        if _pair(out, title, old_path, new_path, font, small):
            made += 1
    # 调参三态（新功能，无旧版对照）
    for title, names in (("06-UI调参-封面", ["tuning/cover.png"]),
                         ("07-UI调参-歌词", ["tuning/lyrics.png"]),
                         ("08-UI调参-全局", ["tuning/chrome.png"])):
        new_path = _find_new(sim, names)
        if new_path and _pair(out, title, None, new_path, font, small):
            made += 1
        else:
            print(f"… {title}：缺新图（{names}）")
    print(f"完成：{made} 张对照 → {out.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
