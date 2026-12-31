"""Finishes frames: puts the interface on the glass, then grades, sets the type and adds a little grain.
python comp.py in=<exr folder> out=<file.mp4 | folder> [frames=0-1223 step=1 w=3840 crf=14 jobs=3]"""
import os, subprocess, sys
from concurrent.futures import ProcessPoolExecutor
import multiprocessing as mp
import cv2
import numpy as np
import OpenEXR
import screen as SC
from geo import glass, look, project, LIDH, PT, W as GLASS
cv2.setNumThreads(2); F, C, T, Z = SC.F, SC.C, SC.T, dict(SC.Z); AX = look(Z['eye'], Z['tgt'], Z['roll'])
o = dict(out='', frames=f"0-{SC.T['frames'] - 1}", step='1', w='3840', crf='14', jobs='3', text='1'); o.update(a.split('=', 1) for a in sys.argv[1:] if '=' in a); W = int(o['w']); H = W * 9 // 16; K = W / 3840
lin = lambda c: np.where(c <= .04045, c / 12.92, ((np.maximum(c, 0) + .055) / 1.055) ** 2.4).astype(np.float32)
def srgb(c): c = np.clip(c, 0, 1); return np.where(c <= .0031308, c * 12.92, 1.055 * np.power(c, 1 / 2.4) - .055).astype(np.float32)
LUT = lin(np.arange(4096) / 4095.)
sm = SC.sm
def read(path):
    ch = {k: v for p in OpenEXR.File(path, separate_channels=True).parts for k, v in p.channels.items()}; f = lambda e: np.asarray(next(v for k, v in ch.items() if k.endswith(e)).pixels, np.float32); return np.dstack([f('Combined.' + c) for c in 'BGR']), f('screen.X')
def cam(k):  # the camera between frames, for motion blur
    i = min(max(int(np.floor(k)), 0), T['frames'] - 2); a = k - i; g = lambda q: q[i] * (1 - a) + q[i + 1] * a; return g(Z['eye']), [g(x) for x in AX], float(g(Z['lens'])), float(g(Z['lid']))
def corners(k, w, h): e, ax, l, lid = cam(k); return project(glass(np.array([0, 1440, 1440, 0]), np.array([0, 0, 900, 900]), lid), e, ax, l, w, h)
def disc(r): n = int(np.ceil(r)); y, x = np.mgrid[-n:n + 1, -n:n + 1]; d = np.clip(r + .5 - np.hypot(x, y), 0, 1).astype(np.float32); return d / d.sum()
def defocus(im, r):
    if r < .6: return im
    if r > 9: g = 4 if r > 22 else 2; s = cv2.resize(im, None, fx=1 / g, fy=1 / g, interpolation=cv2.INTER_AREA); return cv2.resize(cv2.filter2D(s, -1, disc(r / g)), (im.shape[1], im.shape[0]), interpolation=cv2.INTER_LINEAR)
    return cv2.filter2D(im, -1, disc(r))
def interface(k):
    """The desktop, seen through this frame's lens, in light values."""
    c = corners(k, W, H)
    if k < C['lid_start'] + 6 or (c[:, 2] < 1).any(): return None
    side = max(np.linalg.norm(c[1, :2] - c[0, :2]), np.linalg.norm(c[2, :2] - c[3, :2])) / 1440; s = next((q for q in (1, 1.5, 2, 3) if side <= q * 1.05), 4); im = SC.desktop(k, s); im = LUT[(im.clip(0, 1) * 4095).astype(np.uint16)] * .93
    small = next((q for q in (.45, .56, .7, .86) if side * 1.18 <= q), 1)  # far away, the screen is made smaller first, so tiny text stays calm
    if s == 1 and small < 1: im = cv2.resize(im, (int(1440 * small), int(900 * small)), interpolation=cv2.INTER_AREA)
    h, w = im.shape[:2]; src = np.float32([(0, 0), (w, 0), (w, h), (0, h)]); a, b = corners(k - .25, W, H), corners(k + .25, W, H); mv = np.abs(a - b)[:, :2].max(); n = int(np.clip(mv / 1.6, 1, 9)); out = 0
    for q in ([k] if n == 1 else np.linspace(k - .25, k + .25, n)): out = out + cv2.warpPerspective(im, cv2.getPerspectiveTransform(src, np.float32(corners(q, W, H)[:, :2])), (W, H), flags=cv2.INTER_CUBIC, borderMode=cv2.BORDER_REPLICATE)
    out = np.maximum(out / n, 0)
    # The lens: sharp at the focus distance, softer in front of it and behind it
    e, ax, l, lid = cam(k); g = 60; X, Y = np.meshgrid(np.linspace(0, W, W // g + 1), np.linspace(0, H, H // g + 1)); kk = l / 36 * W; ray = ((X - W / 2) / kk)[..., None] * ax[0] - ((Y - H / 2) / kk)[..., None] * ax[1] - ax[2]
    a_ = np.radians(lid); nn = np.array([0, np.cos(a_), np.sin(a_)]); p0 = glass(720, 450, lid); dep = np.clip(((p0 - e) @ nn) / (ray @ nn), 5, 2000); fd = float((e - Z['foc'][k]) @ ax[2]); r = float(Z['ap'][k]) * np.abs(dep - fd) / dep * kk / fd / 2; r = cv2.resize(r.astype(np.float32), (W, H), interpolation=cv2.INTER_LINEAR)
    top = float(r.max())
    if top < .6 * K: return out
    R = [0.] + [q for q in (1.5 * K, 3.5 * K, 7 * K, 13 * K, 24 * K, 42 * K) if q < top * 1.6]; st = [defocus(out, q) for q in R]; res = st[0] * np.clip(1 - r / R[1], 0, 1)[..., None] if len(R) > 1 else st[0]
    for i in range(1, len(R)): lo = np.clip((r - R[i - 1]) / (R[i] - R[i - 1]), 0, 1); hi = np.clip((R[i + 1] - r) / (R[i + 1] - R[i]), 0, 1) if i + 1 < len(R) else 1.; res += st[i] * (np.minimum(lo, hi) if i + 1 < len(R) else lo)[..., None]
    return res
def neutral(c):
    """Khronos PBR Neutral: colours stay true, only the brightest light is rolled off."""
    x = c.min(-1, keepdims=True); c = c - np.where(x < .08, x - 6.25 * x * x, .04); p = c.max(-1, keepdims=True); d = 1 - .76; q = 1 - d * d / np.maximum(p + d - .76, 1e-3); g = 1 - 1 / (.15 * np.maximum(p - q, 0) + 1); return np.where(p < .76, c, (c * (q / np.maximum(p, 1e-6))) * (1 - g) + q * g)
yy, xx = np.mgrid[0:H, 0:W].astype(np.float32); VIG = 1 - .20 * np.clip((((xx / W - .5) / .5) ** 2 * .62 + ((yy / H - .5) / .5) ** 2 * .38), 0, 1.2) ** 1.5; VIG = VIG[..., None]
P_ = 15 * K; a_, b_ = (xx + yy) * .7071, (xx - yy) * .7071; HALF = np.hypot((a_ + P_ / 2) % P_ - P_ / 2, (b_ + P_ / 2) % P_ - P_ / 2) / P_  # distance to the nearest halftone dot
TYPE = {}
def words(name):
    if name not in TYPE: m = cv2.imread(f'{F}/type/{name}.png', 0).astype(np.float32) / 255; TYPE[name] = m if W == 3840 else cv2.resize(m, (W, H), interpolation=cv2.INTER_AREA)
    return TYPE[name]
def printed(img, name, k, t0, t1, colour, dur=15):
    """Type arrives the way ink does: as halftone dots that grow until they are solid."""
    if not t0 <= k < t1 + 12: return img
    m = words(name); xs = np.where(m.max(0) > .1)[0]; x0, x1 = xs[0], xs[-1]; sw = (xx - x0) / max(x1 - x0, 1)
    g = np.clip(((k - t0) / dur - sw * .55) / .45, 0, 1); g = g * g * (3 - 2 * g)
    if k >= t1: q = np.clip(((k - t1) / 11 - sw * .4) / .6, 0, 1); g = g * (1 - q * q * (3 - 2 * q))
    a = m * np.where(g > .995, 1, np.clip((g * .80 - HALF) * P_ / 1.6 + .5, 0, 1) * (g > .003)); return img * (1 - a[..., None]) + np.float32(colour) * a[..., None]
def finish(k):
    rgb, m = read(f"{o['in']}/{k:04d}.exr"); rgb = np.nan_to_num(rgb, posinf=50).clip(0, 50); same = rgb.shape[1] == W
    if not same: up = lambda a: cv2.resize(a, (W, H), interpolation=cv2.INTER_LANCZOS4); lg = np.log1p(rgb * 8); rgb = np.expm1(up(lg)) / 8; rgb = rgb.clip(0); m = up(m)
    m = m.clip(0, 1)
    if m.max() > .01:
        ui = interface(k)
        if ui is not None: rgb = rgb + ui * m[..., None]
    if not same: rgb = np.maximum(rgb + (rgb - cv2.GaussianBlur(rgb, (0, 0), 1.5 * K)) * .38 * (1 - m[..., None]), 0)  # the 3D picture is enlarged: a touch of definition, never on the interface
    d = float(Z['day'][k]); g = cv2.resize(rgb, (W // 8, H // 8), interpolation=cv2.INTER_AREA); hot = np.maximum(g - .75, 0); b = cv2.GaussianBlur(hot, (0, 0), 5 * K * 480 / 480) * .10 + cv2.GaussianBlur(hot, (0, 0), 22 * K) * .07 + cv2.GaussianBlur(g, (0, 0), 30 * K) * .035 * (1 - .4 * d)
    rgb = rgb * (1 - .035 * (1 - .4 * d)) + cv2.resize(b, (W, H), interpolation=cv2.INTER_LINEAR)
    ev = float(np.interp(k / 24, EV_T, EV)); rgb = neutral(rgb * 2 ** ev * VIG); img = srgb(rgb)
    # the grade: cool, slightly lifted shadows; a gentle curve; warmth is left to the sun
    y = img @ np.float32([.114, .587, .299]); s = (1 - np.clip(y / .45, 0, 1))[..., None] ** 2; img = img + s * np.float32([.016, .008, .002]); img = img + (img - .5) * .10 * (1 - np.abs(img * 2 - 1)) * (img * (1 - img) * 4)
    if o['text'] == '1':
        for i, q in enumerate(T['captions']): img = printed(img, f'cap_{i}', k, q['in'], q['out'], np.float32([.945, .95, .95]) if q.get('ink') != 1 else np.float32([.075, .068, .067]))
        for i, t in enumerate((C['mark'], C['tagline'], C['line2'], C['web'], C['credit'])): img = printed(img, f'end_{i}', k, t, 5000, np.float32([.075, .068, .067]), 18)
    r = np.random.default_rng(k); n = r.standard_normal((H // 2 + 1, W // 2 + 1), np.float32) if W > 2000 else r.standard_normal((H, W), np.float32); n = cv2.resize(n, (W, H), interpolation=cv2.INTER_CUBIC) if W > 2000 else n
    y = img @ np.float32([.114, .587, .299]); img = img + (n * (.0125 * (1 - .55 * y)))[..., None]; return (img.clip(0, 1) * 255 + r.random((H, W, 1), np.float32)).clip(0, 255).astype(np.uint8)
EV_T, EV = [0, 6, 14.6, 16.5, 18, 24, 33, 40, 48], [0, .05, .30, .12, .1, .05, .05, 0, 0]
if __name__ == '__main__':
    a, b = (o['frames'].split('-') + [None])[:2]; ks = [k for k in (range(int(a), int(b) + 1, int(o['step'])) if b else [int(q) for q in a.split(',')]) if os.path.exists(f"{o['in']}/{k:04d}.exr")]; mp.set_start_method('fork'); vid = o['out'].endswith(('.mp4', '.mov')); pipe = None
    if vid:
        import imageio_ffmpeg as fm
        pipe = subprocess.Popen([fm.get_ffmpeg_exe(), '-y', '-v', 'error', '-f', 'rawvideo', '-pix_fmt', 'bgr24', '-s', f'{W}x{H}', '-r', str(24 / int(o['step'])), '-i', '-', '-c:v', 'libx264', '-crf', o['crf'], '-preset', 'medium', '-pix_fmt', 'yuv420p', '-vf', 'scale=out_color_matrix=bt709:out_range=tv', '-colorspace', 'bt709', '-color_primaries', 'bt709', '-color_trc', 'bt709', o['out']], stdin=subprocess.PIPE)
    else: os.makedirs(o['out'], exist_ok=True)
    with ProcessPoolExecutor(int(o['jobs'])) as p:
        for i in range(0, len(ks), 12):
            for k, im in zip(ks[i:i + 12], p.map(finish, ks[i:i + 12])):
                if vid: pipe.stdin.write(im.tobytes())
                else: cv2.imwrite(f"{o['out']}/{k:04d}.png", im)
    if vid: pipe.stdin.close(); pipe.wait()
    print(len(ks), 'frames finished')
