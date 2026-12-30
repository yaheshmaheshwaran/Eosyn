"""Lays a render over a photo of the page, so any shift shows. over.py <page photo> <view> <render> <box> <out> [half|edge]"""
import sys, numpy as np
from PIL import Image
ref, view, ren, box, out = sys.argv[1:6]; mode = sys.argv[6] if len(sys.argv) > 6 else 'half'
a = Image.open(ref).convert('RGB'); W, H = a.size; m = H / 114  # pixels per em of --m0
bx = tuple(map(float, box.split(','))); wide = {188: (-55, -72.5, .275, 1.45), 146: (-50, -72.5, .29, 1.45), 112: (-50, -64.4, .245, 3.8)}[round(W / m) if round(W / m) in (188, 146, 112) else 188]
x0, y0, k = {'far': (W / 2 + m * -50 * wide[2], m * 3, wide[2]), 'mid': (W / 2 + m * wide[0], 0, 1), 'near': (W / 2 + m * wide[1], 0, wide[3])}[view]
b = Image.open(ren).convert('RGB'); s = m * k; w, h = round(bx[2] * s), round(bx[3] * s); b = b.resize((w, h), Image.LANCZOS); c = Image.new('RGB', a.size, (128, 128, 128)); c.paste(b, (round(x0 + bx[0] * s), round(y0 + bx[1] * s)))
if mode == 'half': r = Image.blend(a, c, .5)
elif mode == 'plain': r = c
else:  # today's outlines in red on the new picture
    g = np.asarray(a.convert('L')).astype(float); e = np.hypot(*np.gradient(g)); r = np.asarray(c).copy(); r[e > 26] = (255, 0, 0); r = Image.fromarray(r)
r.save(out)
