"""Compares average colours, place by place: colour.py <far photo> <far render> <mid photo> <mid render> (all the size of the page photo)"""
import sys, numpy as np
from PIL import Image
F = dict(wall_top=(100, 60, 400, 160), wall_low=(60, 500, 400, 640), wall_right=(2200, 300, 2400, 600), wood_back=(620, 225, 1000, 290), wood_front=(1050, 460, 1450, 540), drawer=(1500, 700, 1850, 820), leg=(520, 700, 560, 1000), floor_left=(60, 900, 480, 1300), floor_mid=(700, 1350, 1700, 1470), floor_right=(2100, 900, 2400, 1300), floor_shade=(850, 900, 1250, 1150), paper=(660, 515, 750, 535))
M = dict(wall=(1850, 40, 2400, 200), wood=(20, 640, 480, 720), wood_low=(560, 1395, 1900, 1480), deck=(570, 1150, 900, 1290), deck_right=(1560, 1150, 1840, 1270), pad=(980, 1150, 1480, 1290), mug=(1935, 730, 1970, 860), keys=(960, 1070, 1360, 1090), note=(260, 1205, 440, 1235), note_white=(300, 1385, 500, 1410), paper=(0, 1010, 60, 1130))
for d, a, b in ((F, sys.argv[1], sys.argv[2]), (M, sys.argv[3], sys.argv[4])):
    a, b = (np.asarray(Image.open(q).convert('RGB')).astype(float) for q in (a, b)); k = a.shape[1] / 2464
    for n, r in d.items():
        x0, y0, x1, y1 = (round(v * k) for v in r); p, q = (i[y0:y1, x0:x1].mean((0, 1)) for i in (a, b)); print(f'{n:12s}', *(f'{v:4.0f}' for v in p), ' | ', *(f'{v:4.0f}' for v in q), ' | ', *(f'{v:+4.0f}' for v in q - p))
