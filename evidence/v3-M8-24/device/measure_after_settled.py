import glob
import json
from pathlib import Path

import cv2

files = sorted(glob.glob(r"evidence/v3-M8-24/device/r44-favorites/frames/f_*.png"))
ref = cv2.imread(files[200], cv2.IMREAD_GRAYSCALE)
h, w = ref.shape
# 稳定后（frame 200）的模板：搜索框 + 列表第二行文字区
t_search = ref[int(0.275 * h):int(0.305 * h), int(0.02 * w):int(0.40 * w)]
t_row2 = ref[int(0.390 * h):int(0.435 * h), int(0.02 * w):int(0.30 * w)]
rows = []
for i in range(150, len(files)):
    g = cv2.imread(files[i], cv2.IMREAD_GRAYSCALE)
    item = {"frame": i}
    for name, t, y0, y1 in (("search", t_search, int(0.26 * h), int(0.33 * h)),
                            ("row2", t_row2, int(0.36 * h), int(0.50 * h))):
        region = g[y0:y1, :]
        m = cv2.matchTemplate(region, t, cv2.TM_CCOEFF_NORMED)
        _, mx, _, loc = cv2.minMaxLoc(m)
        item[name] = {"y": y0 + loc[1], "score": round(float(mx), 3)}
    rows.append(item)
def rng(key):
    vals = [r[key]["y"] for r in rows if r[key]["score"] > 0.9]
    return {"min": min(vals), "max": max(vals), "range": max(vals) - min(vals),
            "samples": len(vals), "n": len(rows)} if vals else None
print(json.dumps({"search_after150": rng("search"), "row2_after150": rng("row2")}, ensure_ascii=False))
