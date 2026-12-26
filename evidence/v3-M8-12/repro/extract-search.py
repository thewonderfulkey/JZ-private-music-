import subprocess
from pathlib import Path
try:
    import imageio_ffmpeg
    ff = imageio_ffmpeg.get_ffmpeg_exe()
except Exception:
    ff = 'ffmpeg'
p = Path('.tmp-m812/search-tap.mp4')
out = Path('.tmp-m812/frames-search'); out.mkdir(exist_ok=True)
for f in out.glob('*.png'): f.unlink()
subprocess.run([ff, '-i', str(p), '-vf', 'fps=30', str(out/'f%03d.png'), '-y'], check=True, capture_output=True)
files = sorted(out.glob('*.png'))
print('frames', len(files))
from PIL import Image, ImageDraw
sel = files[10:90:2]
thumbs=[]
for f in sel:
    im=Image.open(f).convert('RGB'); im.thumbnail((220, 480))
    d=ImageDraw.Draw(im); d.text((5,5), f.stem[1:], fill=(255,80,80))
    thumbs.append(im)
cols=8; rows=(len(thumbs)+cols-1)//cols; w,h=thumbs[0].size
sheet=Image.new('RGB',(cols*w, rows*h),(30,30,30))
for i,im in enumerate(thumbs): sheet.paste(im,((i%cols)*w,(i//cols)*h))
sheet.save('.tmp-m812/search-tap-sheet.png'); print(sheet.size)
