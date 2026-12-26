from pathlib import Path
from PIL import Image, ImageDraw
files = sorted(Path('.tmp-m812/frames-dl').glob('*.png'))[8:34]
thumbs=[]
for i,f in enumerate(files):
    im=Image.open(f).convert('RGB'); im.thumbnail((300, 650))
    d=ImageDraw.Draw(im); d.text((5,5), str(i+9), fill=(255,80,80))
    thumbs.append(im)
cols=6; rows=(len(thumbs)+cols-1)//cols; w,h=thumbs[0].size
sheet=Image.new('RGB',(cols*w, rows*h),(30,30,30))
for i,im in enumerate(thumbs): sheet.paste(im,((i%cols)*w,(i//cols)*h))
sheet.save('.tmp-m812/dl-tap-sheet2.png'); print(sheet.size)
