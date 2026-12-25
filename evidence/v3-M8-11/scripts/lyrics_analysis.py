from PIL import Image
import glob, statistics
files = sorted(glob.glob(".tmp_v2511/final_lyrics_manual-frames/f_*.png"))
print("frames", len(files))
print("idx | plate-band(x=.10-.16,y=.49-.52) | same-x(y=.44-.47) | same-x(y=.56-.59)")
for i, f in enumerate(files):
    im = Image.open(f).convert("L"); w,h = im.size
    def m(x0,x1,y0,y1):
        return round(statistics.mean(im.crop((int(w*x0), int(h*y0), int(w*x1), int(h*y1))).getdata()), 1)
    print(f"{i+1:03d} | {m(0.10,0.16,0.49,0.52):6.1f} | {m(0.10,0.16,0.44,0.47):6.1f} | {m(0.10,0.16,0.56,0.59):6.1f}")
sel = [files[i] for i in [0,3,6,9,12,15,18,21] if i < len(files)]
thumbs = [Image.open(f).convert("RGB").resize((236, 512)) for f in sel]
sheet = Image.new("RGB", (236*4, 512*2), "black")
for i,t in enumerate(thumbs):
    sheet.paste(t, ((i%4)*236, (i//4)*512))
sheet.save(".tmp_v2511/final_lyrics_contact.png")
print("contact sheet saved")
