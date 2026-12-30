"""Compares the colours of a new far render with an older one, place by place (em): tone.py <old> <new> ... Shows red green blue, and how warm (red / blue)."""
import sys, numpy as np
from PIL import Image
R = dict(wall_left=(-280, 60, -180, 160), wall_right=(300, 20, 440, 60), wood_all=(-120, 50, 230, 150), wood_mid=(-30, 105, 100, 135), wood_back=(-110, 50, -20, 62), drawer=(120, 205, 210, 300), leg=(-120, 200, -110, 320), floor=(-280, 210, -140, 380), paper=(-60, 120, -20, 125), mac=(5, 88, 25, 96), mug=(108, 60, 112, 66), note=(-26, 88, -14, 91))
P = [np.asarray(Image.open(p).convert('RGB')).astype(float) for p in sys.argv[1:]]
for n, (a, b, c, d) in R.items():
    o = [n.ljust(11)]
    for i in P:
        k = i.shape[1] / 760; v = np.median(i[round((b + 60) * k):round((d + 60) * k), round((a + 300) * k):round((c + 300) * k)].reshape(-1, 3), 0); o.append('%4d %4d %4d  %.2f' % (*v, v[0] / v[2]))
    print('  |  '.join(o))
