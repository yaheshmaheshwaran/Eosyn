"""Contact sheet of frames. sheet.py <folder> <out.png> [columns=3] [width=640] [frames a,b,c]"""
import glob, os, sys
from PIL import Image, ImageDraw
d, out = sys.argv[1:3]; o = dict(a.split('=', 1) for a in sys.argv[3:]); c, w = int(o.get('columns', 3)), int(o.get('width', 640))
fs = sorted(glob.glob(d + '/[0-9]*.*g')) if 'frames' not in o else [f'{d}/{int(k):04d}.png' for k in o['frames'].split(',')]
fs = [f for f in fs if os.path.exists(f)]; h = w * 9 // 16; s = Image.new('RGB', (c * w, -(-len(fs) // c) * h))
for i, f in enumerate(fs):
    s.paste(Image.open(f).convert('RGB').resize((w, h), Image.LANCZOS), (i % c * w, i // c * h)); k = int(os.path.basename(f)[:4]); ImageDraw.Draw(s).text((i % c * w + 6, i // c * h + 4), f'{k}  {k / 24:.1f}s', fill=(255, 90, 60))
s.save(out); print(s.size, len(fs))
