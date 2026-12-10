#!/usr/bin/env python3
"""把 `Views/SplashMarkPath.swift` 里的耳机轮廓画成启动图（LaunchScreen 用）。

为什么需要这一步（2026-12-10 老板："点击到显示 app 图标有空隙，网易云没有"）：
点图标 → 系统先显示 **LaunchScreen**（由 Info.plist 的 `UILaunchScreen` 描述）→
App 第一帧画出来之后才换成我们的 SwiftUI 开屏。原来的 LaunchScreen 只有一句
`UIColorName = Paper`，也就是**一张没有耳机的空纸**；于是"图标出现"到"耳机出现"
之间就有一段空白。网易云没有这段，是因为它的启动页本身就是完整的品牌画面。

现在：LaunchScreen 直接放一枚和开屏**同一位置、同一大小、同一颜色**的耳机标，
接缝就没有了。颜色必须是两份资产（浅色=黑、深色=白），因为 `UILaunchScreen`
的图片不支持动态 tint —— 用 Asset Catalog 的 luminosity 变体解决。

用法：
    python tools/ios/gen_launch_mark.py --write   # 写进 Assets.xcassets
    python tools/ios/gen_launch_mark.py           # 只画到 .build/ 看效果
"""

import argparse
import json
import os
import re
import sys

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SOURCE = os.path.join(ROOT, "ios", "JZMusicHelper", "Views", "SplashMarkPath.swift")
ASSETS = os.path.join(ROOT, "ios", "JZMusicHelper", "Assets.xcassets")
BUILD = os.path.join(ROOT, ".build")

# 开屏里 `markSize` 是 150pt；@3x = 450px。LaunchScreen 也按 3x 出图。
DESIGN_UNIT = 240.0
POINT_SIZE = 150.0
SCALE = 3
PIXELS = int(POINT_SIZE * SCALE)

# 4 倍超采样再缩小，边缘才没有锯齿（PIL 的 polygon 不抗锯齿）
SUPERSAMPLE = 4


def load_points(source_text, name):
    m = re.search(
        r"static let %s:\s*\[CGFloat\]\s*=\s*\[(.*?)\]" % re.escape(name),
        source_text,
        re.S,
    )
    if not m:
        raise SystemExit("找不到 SplashMarkPath.%s" % name)
    nums = [float(x) for x in re.findall(r"-?\d+(?:\.\d+)?", m.group(1))]
    if len(nums) % 2 != 0:
        raise SystemExit("%s 的坐标不是 x,y 成对（%d 个数）" % (name, len(nums)))
    return list(zip(nums[0::2], nums[1::2]))


def render(band, cup, flank, fill, pixels=PIXELS):
    """按 SplashMarkPath.path 的口径画：闭合多边形，右侧用 `240 - x` 镜像。"""
    big = pixels * SUPERSAMPLE
    k = big / DESIGN_UNIT
    im = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    def poly(points, mirror):
        xy = [((DESIGN_UNIT - x if mirror else x) * k, y * k) for x, y in points]
        d.polygon(xy, fill=fill)

    poly(band, False)
    poly(cup, False)
    poly(flank, False)
    poly(cup, True)
    poly(flank, True)
    return im.resize((pixels, pixels), Image.LANCZOS)


CONTENTS = {
    "images": [
        # 三档 scale 都给：`UILaunchScreen` 的 UIImageName 在没有完整 scale 的
        # image set 上不一定能取到图（实测只给 3x 时，启动屏仍然是"一张空纸"，
        # 也就是老板说的"硬空隙"）。这里补齐 1x/2x/3x，各配一份深色变体。
        {"filename": "LaunchMark-light.png", "idiom": "universal", "scale": "1x"},
        {"filename": "LaunchMark-light@2x.png", "idiom": "universal", "scale": "2x"},
        {"filename": "LaunchMark-light@3x.png", "idiom": "universal", "scale": "3x"},
        {
            "appearances": [{"appearance": "luminosity", "value": "dark"}],
            "filename": "LaunchMark-dark.png",
            "idiom": "universal",
            "scale": "1x",
        },
        {
            "appearances": [{"appearance": "luminosity", "value": "dark"}],
            "filename": "LaunchMark-dark@2x.png",
            "idiom": "universal",
            "scale": "2x",
        },
        {
            "appearances": [{"appearance": "luminosity", "value": "dark"}],
            "filename": "LaunchMark-dark@3x.png",
            "idiom": "universal",
            "scale": "3x",
        },
    ],
    "info": {"author": "xcode", "version": 1},
}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--write", action="store_true", help="写进 Assets.xcassets")
    args = ap.parse_args()

    text = open(SOURCE, encoding="utf-8").read()
    band, cup, flank = (load_points(text, n) for n in ("band", "cup", "flank"))

    # 与 SplashView 的 `ink` = Color(uiColor: .label) 对齐：浅色模式黑、深色模式白
    light = render(band, cup, flank, (0, 0, 0, 255))
    dark = render(band, cup, flank, (255, 255, 255, 255))

    os.makedirs(BUILD, exist_ok=True)
    for name, im in (("light", light), ("dark", dark)):
        preview_dir = os.path.join(BUILD, "launch_mark_preview")
        os.makedirs(preview_dir, exist_ok=True)
        im.save(os.path.join(preview_dir, "LaunchMark-%s.png" % name))

    # 墨量自检：别把形状画丢了（和 SplashMarkPath 生成脚本同一套口径）
    for name, im in (("light", light), ("dark", dark)):
        alpha = im.getchannel("A")
        ink = sum(1 for v in alpha.getdata() if v > 128) / float(PIXELS * PIXELS)
        if ink < 0.20:
            raise SystemExit("耳机墨量只有 %.1f%%，形状画丢了" % (ink * 100))
        print("  %s: 墨量 %.1f%%" % (name, ink * 100))

    if args.write:
        dst = os.path.join(ASSETS, "LaunchMark.imageset")
        os.makedirs(dst, exist_ok=True)
        for scale, name in ((1, ""), (2, "@2x"), (3, "@3x")):
            px = int(POINT_SIZE * scale)
            render(band, cup, flank, (0, 0, 0, 255), pixels=px).save(
                os.path.join(dst, "LaunchMark-light%s.png" % name))
            render(band, cup, flank, (255, 255, 255, 255), pixels=px).save(
                os.path.join(dst, "LaunchMark-dark%s.png" % name))
        with open(os.path.join(dst, "Contents.json"), "w", encoding="utf-8") as f:
            f.write(json.dumps(CONTENTS, ensure_ascii=False, indent=2))
            f.write("\n")
        print("写入 %s（1x/2x/3x × light/dark）" % dst)
    else:
        print("预览在 %s（加 --write 才会进资产目录）" % os.path.join(BUILD, "launch_mark_preview"))


if __name__ == "__main__":
    main()
