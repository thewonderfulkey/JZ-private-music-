from pathlib import Path
from PIL import Image
import statistics
files = sorted(Path('.tmp-m812/frames-dl').glob('*.png'))
vals=[]
for f in files:
    im=Image.open(f).convert('L')
    w,h=im.size
    # region of first download row, avoiding text: left gap and right gap; use strip above title? use mean over whole row band
    box=(int(w*0.04), int(h*0.565), int(w*0.96), int(h*0.625))
    crop=im.crop(box)
    hist=crop.histogram(); total=sum(hist); mean=sum(i*c for i,c in enumerate(hist))/total
    vals.append((f.stem, round(mean,2)))
print(len(vals))
print(vals)
