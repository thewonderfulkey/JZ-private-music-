"""在 Python 里复算 PressWashShape 的路径，渲染几张"进度快照"验证形状。

和 Swift 里同一套公式（半宽参数化 + 两端圆弧 + 行外裁掉），
用来在没有真机的情况下先看一眼：起手 33%、满宽四角齐不齐、弧是不是一个大弧。

用法：
  python tools/probes/render_press_shape.py <out.png>
"""
from __future__ import annotations

import sys

import numpy as np
from PIL import Image, ImageDraw

W, H = 540, 111          # 行的像素尺寸（和录屏一致：540 宽、111 高）
SCALE = 1.44             # 1pt = 1.44px
ARC_RADIUS_PT = 85
ANCHOR = 0.41
START_HALF = 0.165
END_HALF = max(ANCHOR, 1 - ANCHOR) + 0.03
BASE_ALPHA = 0.18
FILL_ALPHA = 0.1585


def rounded_band(draw, x0, x1, alpha, arc_px):
    """画一条"两端是弧"的带子（超出行的部分后面被裁掉）。"""
    half_h = H / 2
    r = arc_px
    inset = r - (np.sqrt(r * r - half_h * half_h) if r > half_h else 0)
    v = int(14 + (255 - 14) * alpha)
    fill = (v, v, v)
    # 主体矩形（中间那段）
    draw.rectangle([x0 + inset, 0, x1 - inset, H], fill=fill)
    # 两端按解析式补弧
    steps = 40
    for i in range(steps + 1):
        dy = -half_h + 2 * half_h * i / steps
        bulge = r - np.sqrt(max(0.0, r * r - dy * dy))
        y = half_h + dy
        draw.line([x1 - bulge, y, x1, y], fill=fill, width=1)      # 右端
        draw.line([x0, y, x0 + bulge, y], fill=fill, width=1)      # 左端


def frame(progress: float, show_fill: bool) -> Image.Image:
    img = Image.new("RGB", (W, H), (14, 14, 14))
    d = ImageDraw.Draw(img)
    half = W * (0.26 + (0.5 - 0.26) * progress)
    cx = W * 0.5
    rounded_band(d, cx - half, cx + half, BASE_ALPHA, 0)  # 底色：直角

    if show_fill:
        half = W * (START_HALF + (END_HALF - START_HALF) * progress)
        cx = W * ANCHOR
        rounded_band(d, cx - half, cx + half, FILL_ALPHA, ARC_RADIUS_PT * SCALE)
    # 裁到行内
    return img.crop((0, 0, W, H))


def main() -> int:
    out = sys.argv[1] if len(sys.argv) > 1 else "press_shape.png"
    shots = [(0.0, False), (0.15, True), (0.35, True), (0.6, True),
             (0.85, True), (1.0, True)]
    pad = 10
    canvas = Image.new("RGB", (W, (H + pad) * len(shots)), (0, 0, 0))
    for i, (p, fill) in enumerate(shots):
        canvas.paste(frame(p, fill), (0, i * (H + pad)))
    canvas = canvas.resize((W * 2, canvas.height * 2), Image.NEAREST)
    canvas.save(out)
    print("ok", out, canvas.size)
    return 0


if __name__ == "__main__":
    sys.exit(main())
