import cv2
import numpy as np

cap = cv2.VideoCapture(r".tmp_t96/lark/12-31_100257_4033224402.mov.mov")
fps = cap.get(cv2.CAP_PROP_FPS)
frames = []
while True:
    ok, fr = cap.read()
    if not ok:
        break
    frames.append(cv2.cvtColor(fr, cv2.COLOR_BGR2GRAY))
ref = frames[int(15.0 * fps)]
t_row = ref[395:455, 20:150]
t_search = ref[345:375, 20:200]
for fi in range(int(13.4 * fps), min(len(frames), int(19.2 * fps))):
    out = {}
    for name, t in (("row1", t_row), ("search", t_search)):
        m = cv2.matchTemplate(frames[fi], t, cv2.TM_CCOEFF_NORMED)
        _, mx, _, loc = cv2.minMaxLoc(m)
        out[name] = (loc[1], mx)
    if fi % 1 == 0:
        print(f"{fi / fps:5.2f}s row1={out['row1'][0]:4d}({out['row1'][1]:.2f}) search={out['search'][0]:4d}({out['search'][1]:.2f})")
