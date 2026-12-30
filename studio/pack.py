"""Turns the renders into the pictures the page uses. pack.py [name ...]
Keeps the Mac sharp in the close views, blanks the screen (the page puts a live one there) and fades the edges."""
import sys, os, math, numpy as np
from PIL import Image, ImageDraw, ImageFilter
O = os.environ.get('OUT') or os.path.expanduser('~/Library/Caches/eosyn-studio/out/'); A = os.environ.get('ASSETS') or os.path.join(os.path.dirname(os.path.abspath(__file__)), '../site/assets/'); LIDH = 64.225
def rot(axis, a):
    c, s = math.cos(math.radians(a)), math.sin(math.radians(a)); return np.array({'x': [[1, 0, 0], [0, c, -s], [0, s, c]], 'y': [[c, 0, s], [0, 1, 0], [-s, 0, c]], 'z': [[c, -s, 0], [s, c, 0], [0, 0, 1]]}[axis])
def screen(turn, lid):  # the outline of the screen in the picture, corners rounded
    o = np.array([50, LIDH, 0.]); R = rot('z', turn * .24) @ rot('x', -28) @ rot('y', turn) @ rot('x', lid); pts = []
    for cx, cy, r, a in ((3.2, 3.2, 1.7, 180), (96.8, 3.2, 1.7, 270), (98.1, 61.725, .4, 0), (1.9, 61.725, .4, 90)):
        for i in range(9):
            t = math.radians(a + 90 * i / 8); q = o + R @ (np.array([cx + r * math.cos(t), cy + r * math.sin(t), 0]) - o); k = 900 / (900 - q[2]); pts.append((50 + (q[0] - 50) * k, 49 + (q[1] - 49) * k))
    return pts
def blank(im, box, turn, lid=26):
    s = im.width / box[2]; m = Image.new('L', im.size); ImageDraw.Draw(m).polygon([((x - box[0]) * s, (y - box[1]) * s) for x, y in screen(turn, lid)], fill=255)
    im.paste((9, 9, 11), mask=m); return im
def fade(im, box, l=0, t=0, r=0, b=0):  # soft edges, in em
    w, h = im.size; k = w / box[2]; g = lambda n, a, z: np.minimum(np.clip(np.arange(n) / a / k, 0, 1) if a else 1, np.clip((n - 1 - np.arange(n)) / z / k, 0, 1) if z else 1) * np.ones(n)
    f = lambda v: v * v * (3 - 2 * v); im = im.convert('RGB'); im.putalpha(Image.fromarray((f(g(h, t, b))[:, None] * f(g(w, l, r))[None] * 255).round().astype('uint8'))); return im
def grade(im):  # like a print: a little more depth in the darks, highlights that roll off
    v = np.arange(256) / 255; c = v + .035 * np.sin(2 * math.pi * (v - .5)) * (v < .5) + .012 * np.sin(2 * math.pi * (v - .5)) * (v >= .5); return im.point([round(max(0, min(1, x)) * 255) for x in c] * 3)
WALL = {}
def wall(turn):  # the light on the bare wall, as gains towards the page's own colour
    if turn not in WALL:
        n, box, want = (('room_wide', FAR, (227, 231, 232)), ('room_phone', PHONE, (213, 217, 220)))[turn == 0]; im = grade(load(n)); k = im.width / box[2]; pad = round(40 * k)
        a = np.pad(np.asarray(im).astype('float32'), ((pad, pad), (pad, pad), (0, 0)), 'edge'); g = np.exp(-np.arange(-round(9 * k), round(9 * k) + 1) ** 2 / 2 / (3 * k) ** 2); g /= g.sum()
        for ax in (0, 1): a = np.apply_along_axis(lambda v: np.convolve(v, g, 'same'), ax, a)
        WALL[turn] = (box, k, np.array(want, 'float32') / a[pad:-pad, pad:-pad])
    return WALL[turn]
def lift(im, box, turn=5):  # towards the top the light on the wall evens out to the page's own background, the same way in every picture
    y = box[1] + (np.arange(im.height) + .5) * box[3] / im.height; x = box[0] + (np.arange(im.width) + .5) * box[2] / im.width; t = np.clip((56 - y) / 64, 0, 1); t = (t * t * (3 - 2 * t)).astype('float32')[:, None, None]
    b, k, g = wall(turn); at = lambda v, lo, n: np.clip((v - lo) * k - .5, 0, n - 1.001); py, px = at(y, b[1], g.shape[0]), at(x, b[0], g.shape[1]); j, i = py.astype(int), px.astype(int); fy, fx = (py - j)[:, None, None].astype('float32'), (px - i)[None, :, None].astype('float32')
    g = (g[j][:, i] * (1 - fx) + g[j][:, i + 1] * fx) * (1 - fy) + (g[j + 1][:, i] * (1 - fx) + g[j + 1][:, i + 1] * fx) * fy
    a = np.asarray(im).astype('float32') * (1 + (g - 1) * t); a += np.random.default_rng(1).normal(0, .8, a.shape[:2] + (1,)).astype('float32')
    return Image.fromarray((np.clip(a, 0, 255) + .5).astype('uint8'))  # and a trace of film grain, so smooth walls don't show bands
def save(im, name, q, width=None):
    if width and width < im.width: im = im.resize((width, round(im.height * width / im.width)), Image.LANCZOS)
    im.save(A + name, quality=q, method=6, alpha_quality=100); print(f'{name:24s} {im.size} {os.path.getsize(A + name) // 1024} KB')
load = lambda n: Image.open(O + n + '.png').convert('RGB')
def sharp_mac(n):  # the Mac from the sharp picture, everything else from the soft one
    a, b, m = load(n + '_sharp'), load(n + '_soft'), load(n + '_mask').convert('L'); return Image.composite(a, b, m)
FAR = (-560, -60, 1230, 470); ONE = (-300, -60, 760, 470); MID = (-95, -24, 287, 156); NEAR = (-22, -14, 190, 96); PHONE = (-184, -50, 468, 506); PMID = (-14, -14, 132, 132)
LID = (-14, -14, 344, 130)  # everything the opening lid's shadow can reach
done = lambda im, box, turn=5: lift(grade(blank(im, box, turn)), box, turn)
def far():
    im = done(load('far'), ONE); save(fade(im, ONE, t=52), 'desk-far.webp', 90); save(fade(done(load('far_wide'), FAR), FAR, t=52), 'desk-far-wide.webp', 90)
    # the blurred first glimpse shows the Mac still closed, as the page does
    k = im.width / ONE[2]; b, a = behind('', 5); c = shadows('', 5)[0]; at = (round((LID[0] - ONE[0]) * k), round((LID[1] - ONE[1]) * k)); size = (round(LID[2] * k), round(LID[3] * k)); im.paste(b.resize(size), at, a.resize(size)); c = c.resize(size); im.paste(c.convert('RGB'), at, c.getchannel('A'))
    ImageDraw.Draw(im).polygon([((x - ONE[0]) * k, (y - ONE[1]) * k) for x, y in screen(5, -38)], fill=(47, 88, 134))
    t = fade(im, ONE, t=52).resize((190, 118), Image.LANCZOS).filter(ImageFilter.GaussianBlur(2.2)).resize((95, 59), Image.LANCZOS); t.save(O + 'tiny.webp', quality=82, method=6, alpha_quality=60); print('tiny', os.path.getsize(O + 'tiny.webp'))
def mid(): save(fade(done(sharp_mac('mid'), MID), MID, 8, 16, 8, 8), 'desk-mid.webp', 87)
def near(): save(fade(done(sharp_mac('near'), NEAR), NEAR, 3, 12, 3, 3), 'desk-near.webp', 87)
def phone(): save(fade(done(load('phone_far'), PHONE, 0), PHONE, t=43), 'desk-far-phone.webp', 88); save(fade(done(load('phone_mid'), PMID, 0), PMID, 5, 10, 5, 5), 'desk-mid-phone.webp', 87)
def back():  # for the camera move: the empty room, and the desk without its things
    for n in ('room', 'bare'): save(lift(grade(load(n)), ONE), f'desk-{n}.webp', 78); save(lift(grade(load(n + '_phone')), PHONE, 0), f'desk-{n}-phone.webp', 78)
def outline(turn, name, k, size, grow=0.):  # one of the page's flat surfaces (planes.json) as a soft mask
    import json; m = Image.new('L', size); d = ImageDraw.Draw(m)
    for rings in next(p[2] for p in json.load(open(A + 'planes.json'))[str(turn)] if p[0] == name): d.polygon([((x - LID[0]) * k, (y - LID[1]) * k) for x, y in zip(rings[0][::2], rings[0][1::2])], fill=255)
    if grow: r = round(abs(grow) * k) * 2 + 1; m = m.filter((ImageFilter.MaxFilter if grow > 0 else ImageFilter.MinFilter)(r))
    return np.asarray(m.filter(ImageFilter.GaussianBlur(.25 * k))).astype('float32') / 255
L = os.path.expanduser('~/Library/Caches/eosyn-studio/lid/'); STEPS = 34; light = lambda n, turn: np.asarray(lift(grade(Image.open(L + n + '.png').convert('RGB')), LID, turn)).astype('float32')
blur = lambda a, r: np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).round().astype('uint8')).filter(ImageFilter.GaussianBlur(r))).astype('float32') / 255
_seen = {}
def shadows(pre, turn):  # the lid's shadow on its own, every two degrees, as a see-through picture
    if pre in _seen: return _seen[pre]
    base = np.maximum(light(pre + 'low', turn), 6); h, w = base.shape[:2]; k = w / LID[2]; away = 1 - outline(turn, 'mac', k, (w, h), .3); out = []
    for i in range(STEPS):
        r = np.clip(light(f'{pre}s_{i:02d}', turn) / base, 0, 1); a = 1 - r.min(2); a = blur(np.clip((a - .045) / .955, 0, 1), .5) * away
        tint = np.clip((r - r.min(2, keepdims=True)) * base, 0, 255); tint = np.stack([np.asarray(Image.fromarray(tint[..., c].astype('uint8')).filter(ImageFilter.GaussianBlur(3))) for c in range(3)], 2) / np.maximum(1 - r.min(2, keepdims=True), .2)
        out.append((a, np.clip(tint, 0, 90)))
    reach = Image.fromarray(((np.max([a for a, _ in out], 0) > .02) * 255).astype('uint8')).filter(ImageFilter.MinFilter(7)).filter(ImageFilter.MaxFilter(15)); keep = blur(np.asarray(reach) / 255, 1.5)  # specks are only noise
    for i, (a, tint) in enumerate(out):
        x = np.zeros((h, w, 4), 'uint8'); x[..., :3] = tint; x[..., 3] = (a * keep * 255).round(); x[[0, -1]] = 0; x[:, [0, -1]] = 0; out[i] = Image.fromarray(x, 'RGBA')
    _seen[pre] = out; return out
def behind(pre, turn):  # what is behind the lid, only where the lid or its shadow ever is
    im = lift(grade(Image.open(L + pre + 'plate.png').convert('RGB')), LID, turn); k = im.width / LID[2]; dim = np.clip(light(f'{pre}s_32', turn) / np.maximum(light(pre + 'low', turn), 6), .955, 1).mean(2)  # the open Mac also takes a little light from the wall
    dim = np.asarray(Image.fromarray((dim * 65535 / 257).round().astype('uint8')).filter(ImageFilter.GaussianBlur(4)).resize(im.size, Image.BICUBIC)).astype('float32') / 255; im = Image.fromarray(np.clip(np.asarray(im) * dim[..., None], 0, 255).round().astype('uint8')); reach = np.max([np.asarray(s.getchannel('A')) for s in shadows(pre, turn)], 0)
    r = Image.fromarray(((reach > 5) * 255).astype('uint8')).filter(ImageFilter.MaxFilter(5)).resize(im.size, Image.BILINEAR).filter(ImageFilter.GaussianBlur(1.0 * k)); a = np.clip(np.asarray(r).astype('float32') / 255 * 2, 0, 1)
    a = np.maximum(a, outline(turn, 'lid', k, im.size, 1.2)) * (1 - outline(turn, 'mac', k, im.size, -.15)); return im, Image.fromarray((a * 255).round().astype('uint8'))
def opening():
    for pre, turn, tail in (('', 5, ''), ('phone_', 0, '-phone')):
        im, a = behind(pre, turn); im.putalpha(a); save(im, f'desk-behind{tail}.webp', 88); f = shadows(pre, turn); w, h = f[0].size; s = Image.new('RGBA', (w * 6, h * 6))
        for i, c in enumerate(f): s.paste(c, (i % 6 * w, i // 6 * h))
        s.save(A + f'desk-shadow{tail}.webp', quality=60, method=6, alpha_quality=80); print(f'desk-shadow{tail}.webp', s.size, os.path.getsize(A + f'desk-shadow{tail}.webp') // 1024, 'KB')
def tile():  # exactly the average colour the background has always had
    a = np.asarray(grade(load('tile'))).astype('float64'); x = np.linspace(-1, 1, a.shape[1]); c = a.mean(0)
    a *= (np.array((204, 175, 147)) / np.stack([np.polyval(np.polyfit(x, c[:, i], 1), x) for i in range(3)], 1))[None]  # and evenly lit, so it repeats without a step
    save(Image.fromarray(np.clip(a, 0, 255).astype('uint8')), 'desk.webp', 62)
for n in sys.argv[1:] or ('far', 'mid', 'near', 'phone', 'back', 'opening', 'tile'): globals()[n]()
