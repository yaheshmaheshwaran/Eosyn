"""What the Mac shows on every frame: desktop(k, s) gives a picture of the 1440 x 900 desktop, s pixels to a point.
python screen.py glow   writes small copies, which light the desk in the 3D render."""
import glob, json, os, sys
from functools import lru_cache
import cv2
import numpy as np
F = os.path.expanduser('~/Library/Caches/eosyn-film'); HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE + '/scene'); from geo import WIN
T = json.load(open(HERE + '/timing.json')); C = T['cues']; ui = json.load(open(sorted(glob.glob(F + '/ui/hi/index_*.json'))[0])) if glob.glob(F + '/ui/hi/index_*.json') else None
Z = np.load(F + '/plan.npz'); ARR, SEAT = Z['arrive'], Z['seat']
sm = lambda x, a=0., b=1.: (lambda q: q * q * (3 - 2 * q))(float(np.clip((x - a) / (b - a), 0, 1)))
def spring(x, d=11.): return 1 - np.exp(-x / d * 4.2) * np.cos(x / d * 2.4) if x > 0 else 0.  # a small overshoot, then rest
def scaled(im, s):
    k = s / 4; return im if k == 1 else cv2.resize(im, None, fx=k, fy=k, interpolation=cv2.INTER_AREA)
@lru_cache(40)
def pic(name, s):  # BGRA, premultiplied, 0-1
    im = cv2.imread(f'{F}/{name}.png', cv2.IMREAD_UNCHANGED).astype(np.float32) / 255
    if im.shape[2] == 3: im = np.dstack([im, np.ones(im.shape[:2], np.float32)])
    else: im[..., :3] *= im[..., 3:]
    return scaled(im, s)
def rounded(w, h, r, s, soft=0):
    W, H, q = int(w * s), int(h * s), r * s; y, x = np.mgrid[0:H, 0:W].astype(np.float32); dx, dy = np.abs(x + .5 - W / 2) - W / 2 + q, np.abs(y + .5 - H / 2) - H / 2 + q
    d = np.hypot(np.maximum(dx, 0), np.maximum(dy, 0)) + np.minimum(np.maximum(dx, dy), 0) - q; return np.clip(.5 - d, 0, 1)
def over(bg, im, x, y, a=1.):
    """Lays a premultiplied picture on the desktop, cut at the edges."""
    x, y = int(round(x)), int(round(y)); H, W = bg.shape[:2]; h, w = im.shape[:2]; x0, y0, x1, y1 = max(x, 0), max(y, 0), min(x + w, W), min(y + h, H)
    if x1 <= x0 or y1 <= y0: return
    p = im[y0 - y:y1 - y, x0 - x:x1 - x]; bg[y0:y1, x0:x1] = bg[y0:y1, x0:x1] * (1 - p[..., 3:] * a) + p[..., :3] * a
@lru_cache(4)
def shadow(w, h, r, blur, s):
    g = max(1, int(s * blur / 8)); m = rounded(w, h, r, s / g); p = int(blur * 2.4 * s / g); return cv2.GaussianBlur(np.pad(m, p), (0, 0), blur * s / g), g, p
def drop(bg, x, y, w, h, r, blur, a, dy, s):
    m, g, p = shadow(w, h, r, blur, s); m = cv2.resize(m, None, fx=g, fy=g, interpolation=cv2.INTER_LINEAR); im = np.zeros((*m.shape, 4), np.float32); im[..., 3] = m; over(bg, im, (x) * s - p * g, (y + dy) * s - p * g, a)
@lru_cache(3)
def glass_side(s):  # the sidebar is see-through: a little of the blurred wallpaper shows
    w = pic('desk/wall', s)[..., :3]; b = cv2.GaussianBlur(cv2.resize(w, None, fx=.1, fy=.1, interpolation=cv2.INTER_AREA), (0, 0), 4 * s); b = cv2.resize(b, (w.shape[1], w.shape[0])); x, y, ww, h = (int(v * s) for v in WIN); return b[y:y + h, x:x + ww] * .08 + np.float32([244, 242, 242]) / 255 * .92
@lru_cache(6)
def app(k, s):
    """The app window's picture: its own loading page until stories land, then the real thing."""
    fr = ui['frames']; full = pic('ui/hi/' + fr[str(min(max(k, C['last_in']), 868))], s)
    if k >= C['last_in'] + 8: im = full
    else:
        im = pic('ui/hi/' + fr['loading'], s).copy(); H, W = im.shape[:2]
        for r, (y0, y1) in enumerate([(84, 230), (230, 369), (369, 507), (507, 646), (646, 760)]):  # each row fills when the first page of its kind arrives
            a = sm(k, ARR[r] - 1, ARR[r] + 5); im[int(y0 * s):int(y1 * s), int(778 * s):] = im[int(y0 * s):int(y1 * s), int(778 * s):] * (1 - a) + full[int(y0 * s):int(y1 * s), int(778 * s):] * a
        a = sm(k, C['last_in'] - 1, C['last_in'] + 6); m = np.zeros((H, W, 1), np.float32) + a; m[int(84 * s):, int(778 * s):] = 0; im = im * (1 - m) + full * m
        for j in range(30):  # a soft ring of light where a page went in
            t = k - ARR[j]
            if 0 <= t < 9:
                x, y = SEAT[j]; hw, hh = (150, 62) if j < 29 else (246, 140); g = np.exp(-t / 3.) * .10; x0, x1, y0, y1 = int((x - hw) * s), int((x + hw) * s), int(max(y - hh, 0) * s), int((y + hh) * s); im[y0:y1, x0:x1, :3] = im[y0:y1, x0:x1, :3] * (1 - g) + np.float32([.90, .80, .72]) * g * im[y0:y1, x0:x1, 3:]
    side = glass_side(s); h, w = min(im.shape[0], side.shape[0]), min(im.shape[1], side.shape[1]); im = im[:h, :w, :3] + side[:h, :w] * (1 - im[:h, :w, 3:]); m = rounded(WIN[2], WIN[3], 16, s)[:h, :w, None]
    for n, c in enumerate(((87, 95, 255), (46, 188, 254), (64, 200, 40))): cv2.circle(im, (int((22 + n * 21) * s * 16), int(22 * s * 16)), int(6.2 * s * 16), tuple(v / 255 for v in c), -1, cv2.LINE_AA, 4)
    return np.dstack([im * m, m])
ARROW = np.float32([(0, 0), (0, 16.2), (3.7, 12.8), (6.1, 18.4), (8.6, 17.3), (6.2, 11.9), (11.3, 11.6)]) * 1.25
def pointer(bg, k, s):
    p = ui['pointer'].get(str(k))
    if not p or k > 800 or k < 566: return
    a = sm(k, 566, 574) * (1 - sm(k, 742, 756)); q = .88 if p[2] else 1.; o = np.float32([(WIN[0] + p[0]) * s, (WIN[1] + p[1]) * s]); pts = ARROW * s * q; x0, y0 = int(o[0] - 6 * s), int(o[1] - 6 * s); n = int(36 * s); L = np.zeros((n, n), np.float32); e = L.copy(); f = lambda z, d=0.: ((pts + o - (x0, y0) + d) * 16).astype(np.int32)
    cv2.fillPoly(L, [f(0)], 1., cv2.LINE_AA, 4); cv2.polylines(e, [f(0)], True, 1., max(1, int(1.7 * s)), cv2.LINE_AA, 4); e = np.maximum(e, L); sh = cv2.GaussianBlur(np.roll(e, int(1.6 * s), 0), (0, 0), 1.6 * s) * .4
    im = np.zeros((n, n, 4), np.float32); im[..., 3] = np.maximum(e, sh); im[..., :3] = (e - L).clip(0, 1)[..., None]; over(bg, im, x0, y0, a)
W_ = {'m': (0, 0, 344, 164), 's': (360, 0, 164, 164), 'l': (720, 0, 344, 344), 'x': (0, 180, 704, 344)}
def desktop(k, s=4):
    bg = pic('desk/wall', s)[..., :3].copy(); c = 0 if k < C['sweep'][0] else min(12, int(12 * sm(k, *C['sweep']) + .001)); over(bg, pic(f'desk/bar_{c:02d}', s), 0, 0)
    for n, w in enumerate('msxl'):
        t = k - C['widgets'][n]
        if t <= 0: continue
        x, y, ww, h = W_[w]; x, y = 96 + x * 1.173, 122 + y * 1.173; z = 1.10 - .10 * spring(t); a = sm(t, 0, 6); im = pic('desk/w_' + w, s)
        if w == 'x' and k > 922: q = sm(k, 922, 930); im = im * (1 - q) + pic('desk/w_x2', s) * q
        im = im if abs(z - 1) < .001 else cv2.resize(im, None, fx=z, fy=z, interpolation=cv2.INTER_LINEAR); lift = 1 + (z - 1) * 14; drop(bg, x, y, ww * 1.173, h * 1.173, 27, 14, .30 * a, 7 * lift, s); over(bg, im, (x + ww * 1.173 * (1 - z) / 2) * s, (y + h * 1.173 * (1 - z) / 2) * s, a)
    t = k - C['close']
    if t < 13:
        z = 1 - .10 * sm(t, 0, 12) ** 1.4; a = 1 - sm(t, 2, 11); im = app(k, s); drop(bg, WIN[0], WIN[1], WIN[2], WIN[3], 16, 26, .42 * a, 16, s)
        if z < .999: im = cv2.resize(im, None, fx=z, fy=z, interpolation=cv2.INTER_AREA)
        over(bg, im, (WIN[0] + WIN[2] * (1 - z) / 2) * s, (WIN[1] + WIN[3] * (1 - z) / 2) * s, a)
    pointer(bg, k, s); n = np.zeros((int(23 * s), int(134 * s), 4), np.float32); n[..., 3] = rounded(134, 34, 11, s)[-n.shape[0]:, :n.shape[1]]; n[..., :3] = n[..., 3:] * .02; over(bg, n, 653 * s, 0)
    return bg * sm(k, C['lid_start'] + 6, C['lid_start'] + 22)
def gkey(k): return k
if __name__ == '__main__' and sys.argv[1] == 'glow':
    from concurrent.futures import ProcessPoolExecutor
    os.makedirs(F + '/glow', exist_ok=True); cv2.imwrite(F + '/glow/0000.png', np.zeros((100, 160, 3), np.uint8))
    def one(k): cv2.imwrite(f'{F}/glow/{k:04d}.png', (cv2.resize(desktop(k, .5), (160, 100), interpolation=cv2.INTER_AREA).clip(0, 1) * 255).astype(np.uint8)); return 1
    import multiprocessing as mp; mp.set_start_method('fork')
    with ProcessPoolExecutor(4) as p: print(sum(p.map(one, range(440, T['frames']), chunksize=20)), 'glow pictures')
elif __name__ == '__main__': cv2.imwrite(sys.argv[2], (desktop(int(sys.argv[1]), float(sys.argv[3]) if len(sys.argv) > 3 else 1.).clip(0, 1) * 255).astype(np.uint8))
