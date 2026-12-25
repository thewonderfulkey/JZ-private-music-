from PIL import Image
import glob, statistics
files = sorted(glob.glob(".tmp_v2511/final_chart_row2-frames/f_*.png"))
print("frames", len(files))
for i, f in enumerate(files):
    if i % 2: continue
    im = Image.open(f).convert("L"); w,h=im.size
    def m(x0,x1,y0,y1):
        return round(statistics.mean(im.crop((int(w*x0), int(h*y0), int(w*x1), int(h*y1))).getdata()),1)
    print(f"{i+1:03d} | left {m(0.02,0.04,0.10,0.16):6.1f} | center {m(0.45,0.55,0.10,0.16):6.1f} | right {m(0.96,0.985,0.10,0.16):6.1f}")
