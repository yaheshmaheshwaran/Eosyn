"""The choreography: camera, focus, sun, lid and every page, for all frames. plan.py <out.npz>"""
import json, os, sys
import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.ndimage import gaussian_filter1d
from scipy.spatial.transform import Rotation as Rot, Slerp
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); from geo import *
T = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '../timing.json'))); C = T['cues']; N = T['frames']; FPS = T['fps']
f = np.arange(N); t = f / FPS; rng = np.random.default_rng(11)
sm = lambda x, a=0, b=1: (lambda q: q * q * (3 - 2 * q))(np.clip((np.asarray(x, float) - a) / (b - a), 0, 1))
sm5 = lambda x, a=0, b=1: (lambda q: q ** 3 * (q * (6 * q - 15) + 10))(np.clip((np.asarray(x, float) - a) / (b - a), 0, 1))
def curve(keys, soft=9):
    k = np.array([[a, *np.ravel(b)] for a, b in keys], float); x = np.concatenate([[k[0, 0] - 2], k[:, 0], [k[-1, 0] + 2]]); y = np.vstack([k[0, 1:], k[:, 1:], k[-1, 1:]])
    pad = np.arange(-48, N + 48) / FPS; return gaussian_filter1d(PchipInterpolator(x, y, extrapolate=True)(np.clip(pad, x[0], x[-1])), soft, axis=0)[48:-48]

# ------------------------------------------------ camera: one move, from inside the ink to the whole room
n26 = normal(); side = lambda yaw, d: d * np.array([np.sin(rad(yaw)), np.cos(rad(yaw)) * n26[1], np.cos(rad(yaw)) * n26[2]])  # d em in front of the glass, seen from `yaw` degrees to the right
g = lambda px, py: glass(px, py)
SHOTS = [  # seconds, eye, target, lens, focus point, aperture (em)
    (0.0, paper(96, 512, 3.3), paper(150, 400, -.3), 30, paper(128, 452, .2), .42),
    (2.2, paper(140, 470, 3.0), paper(196, 340, .1), 30, paper(168, 405, .3), .42),
    (4.3, paper(186, 442, 3.6), paper(262, 215, .7), 29, paper(228, 318, .4), .50),
    (6.0, paper(205, 470, 10), paper(330, 120, 0), 28, paper(300, 200, 1), .9),
    (8.0, (-62, 118, 44), (-10, 10, 3), 28, (-40, 30, 4), 1.2),
    (11.0, (-22, 206, 104), (38, 2, 20), 28, (30, 20, 5), 1.2),
    (15.0, (58, 262, 126), (54, -10, 34), 28, (50, 40, 20), 1.2),
    (18.0, (74, 232, 98), (52, -12, 30), 31, (50, 20, 20), 1.2),
    (20.5, (52, 190, 84), (42, -14, 30), 38, g(720, 450), 1.2),
    (22.5, g(340, 440) + side(-3, 188), g(340, 440), 45, g(720, 450), 1.2),
    (24.0, g(190, 370) + side(-7, 122), g(190, 370), 48, g(420, 400), 1.2),
    (25.3, g(140, 315) + side(-9, 86), g(140, 315), 50, g(300, 310), 1.1),
    (26.8, g(185, 340) + side(-5, 81), g(185, 340), 50, g(330, 330), 1.1),
    (28.6, g(530, 585) + side(9, 70), g(530, 585), 50, g(600, 600), 1.0),
    (31.2, g(548, 622) + side(14, 66), g(548, 622), 50, g(620, 640), 1.0),
    (32.7, g(790, 590) + side(24, 66), g(790, 590), 50, g(760, 620), 1.0),
    (33.6, (110, 76, 41), (105, -5, 16), 50, (115, 9, 8), 1.6),
    (34.8, (87, 109, 60), (78, -12, 30), 47, (115, 6, 9), 1.4),
    (35.9, (85, 113, 63), (75.5, -12.5, 31), 46, g(1000, 420), 1.3),
    (37.6, g(720, 450) + side(6, 138), g(720, 450), 46, g(720, 450), 1.2),
    (39.0, g(720, 450) + side(4, 146), g(720, 445), 46, g(720, 450), 1.2),
    (42.2, (47, 268, 98), (44, -60, 62), 37, (50, -20, 40), 1.2),
    (45.0, (44, 318, 104), (40, -80, 70), 35, (30, -80, 60), 1.0),
    (48.0, (43, 330, 105), (39, -82, 71), 35, (20, -100, 90), .9),
    (51.0, (42.4, 337, 106), (38.6, -82, 71.6), 35, (20, -100, 90), .9)]
eye, tgt, foc = (curve([(s[0], s[i]) for s in SHOTS]) for i in (1, 2, 4)); lens = np.exp(curve([(s[0], np.log(s[3])) for s in SHOTS]))[:, 0]; ap = curve([(s[0], s[5]) for s in SHOTS])[:, 0]
# focus pulls are quicker than the camera
def pull(a, b, p0, p1): global foc; k = sm5(t, a, b)[:, None]; return p0 * (1 - k) + p1 * k
m = (t > 32.4) & (t < 37); mug = np.array([115., 11., 7.]); k1, k2 = sm5(t, 32.5, 33.3)[:, None], sm5(t, 33.7, 34.5)[:, None]
foc = np.where(m[:, None], (foc * (1 - k1) + mug * k1) * (1 - k2) + glass(1030, 380) * k2, foc)
d0 = np.linalg.norm(eye - tgt, axis=1)
breath = gaussian_filter1d(np.concatenate([rng.normal(size=(1352, 6)), np.random.default_rng(12).normal(size=(N - 1152, 6))]), 26, axis=0)[100:-100]; breath /= breath[:1152].std(0)  # a longer film keeps the same storm
eye = eye + breath[:, :3] * (d0 * .0011)[:, None]; tgt = tgt + breath[:, 3:] * (d0 * .0009)[:, None]
hit = lambda c, a, w=9.: np.where(f >= c, a * np.exp(-(f - c) / 4.5) * np.sin((f - c) / w * 2 * np.pi), 0)  # the desk trembles when a page lands
tgt[:, 2] += hit(C['first_page'], .32); eye[:, 2] += hit(C['first_page'], .05) + hit(C['last_in'], .12)
roll = rad(gaussian_filter1d(np.interp(t, [0, 3, 6, 11, 15, 20, 24, 48], [-2.2, -1.2, 1.6, 1.2, -.6, 0, 0, 0]), 14))

# the glass is seen from an angle, so its lines would lean: the camera tilts its head to keep them level enough to read
def lean(r): A = look(eye, tgt, r); d = np.array([1., 0, 0]); c = -((eye - tgt) * A[2]).sum(1); q = tgt + d * 2 - eye; p = tgt - d * 2 - eye; X = lambda v, a: (v * A[a]).sum(1) / -(v * A[2]).sum(1); return np.degrees(np.arctan2(X(q, 1) - X(p, 1), X(q, 0) - X(p, 0)))
l0, l1 = lean(roll), lean(roll + .01); fix = -l0 / ((l1 - l0) / .01); roll = roll + gaussian_filter1d(fix * .85 * sm(t, 21.8, 24) * (1 - sm(t, 32.2, 33.6)), 8); print('lean of the glass (deg) at 25, 27, 29, 31, 32 s: before', l0[[600, 648, 696, 744, 768]].round(1), 'after', lean(roll)[[600, 648, 696, 744, 768]].round(1))
# ------------------------------------------------ lid
lid = -90 + (LID + 90) * sm5(f, C['lid_start'], C['lid_end']); lid += 1.1 * np.exp(-np.clip(f - C['lid_end'] + 6, 0, None) / 6) * np.sin(np.clip(f - C['lid_end'] + 6, 0, None) / 5.) * (f > C['lid_end'] - 6)

# ------------------------------------------------ light: 0 night, 1 day
day = curve([(0, 0), (14.9, 0), (16.5, .16), (18, .25), (21, .45), (24, .62), (33, .74), (35.6, .92), (40, 1), (48, 1)], 6)[:, 0]
elev = curve([(0, 5), (15, 5.5), (18, 9), (24, 14), (33, 18), (35.4, 29), (38, 31.5), (41, 32), (48, 32)], 6)[:, 0]
azim = curve([(0, -7), (15, -7), (18, -5), (24, 3), (33, 6), (35.4, -9), (38, -3), (41, 0), (48, 0)], 6)[:, 0]  # degrees from the resting direction
sun = sm(t, 14.9, 16.2) * np.interp(t, [15, 18, 24, 33, 40], [.5, .62, .75, .85, 1.])
roof = 1 - sm(t, 14.9, 17.4)  # the roof across the street: its shadow slides down the room as the sun climbs

# ------------------------------------------------ pages
n = 104; PW, PH = 60., 82.7
warp = np.cumsum(np.interp(t, [0, 14.5, 15.3, 18.0, 18.6, 48], [1, 1, .055, .05, .12, .12])) / FPS  # time itself slows down when the light comes
arrive = np.round(C['first_in'] + (C['last_in'] - 9 - C['first_in']) * (np.arange(30) / 28.) ** .82).astype(int); arrive[29] = C['last_in']
pos = np.zeros((N, n, 3)); quat = np.zeros((N, n, 4)); size = np.ones((N, n)); bend = np.zeros((N, n, 4)); show = np.ones((N, n), bool)
flat = Rot.identity()
def pose(tilt_axis, tilt, yaw): return Rot.from_euler('z', np.asarray(yaw)[:, None]) * Rot.from_rotvec(np.outer(tilt, [np.cos(tilt_axis), np.sin(tilt_axis), 0]))
# page i of 0..29 is still in the air at dawn; page 30+i has landed. Each pair carries the same story, and meets on the way: shown only once.
spots = [(-78, 34), (58, 52), (-30, 60), (150, 40), (10, 96), (96, 92), (-112, 78), (48, 20), (188, 74), (-56, 104), (125, 20), (20, 40)]
land = np.concatenate([np.full(30, np.nan), [C['first_page'] / FPS], 5.6 + 9.0 * (np.arange(1, 30) / 29) ** .62, 7.0 + 10.4 * (np.arange(44) / 43) ** .74])  # the last 44 are swept away by the light
def clear(pick, yaw):
    """A landing place that leaves the coffee standing free."""
    for _ in range(400):
        x, v = pick(); a, b = 115.2 - x, -(4.6 - v); c, s = np.cos(yaw), np.sin(yaw)
        if abs(a * c + b * s) > 41 or abs(-a * s + b * c) > 52: return x, v
    return -70, 70
base = np.zeros((n, 3)); yaw1 = np.zeros(n); piled = []
for i in range(n):
    if i == 30: q = paper(330, 60); base[i] = (q[0], q[1], -.05); yaw1[i] = rad(7)
    elif i >= 60:
        k = i - 60; yaw1[i] = rad(rng.normal(0, 40)); x, v = clear(lambda: (rng.uniform(-125, 225), rng.uniform(-8, 112)), yaw1[i]); base[i] = (x, v, 5.6 + .13 * k)
    elif i > 30:
        k = i - 31
        yaw1[i] = rad(rng.normal(0, 24))
        if k < 26: s = spots[k % 12]; x, v = clear(lambda: (s[0] + rng.normal(0, 14), s[1] + rng.normal(0, 11)), yaw1[i]); over = (-32 < x < 132) and (-42 < v < 112); base[i] = (x, v, (1.5 if over else -1.0) + .16 * k)
        else: x, v = rng.uniform(-60, 200), rng.uniform(-100, -62); base[i] = (x, v, -230.4 + .2 * k)
fall = rng.uniform(62, 92, n); omega = rng.uniform(3.0, 4.6, n); swing = rng.uniform(13, 24, n); lean = rng.uniform(.5, .95, n); head = rng.uniform(0, 2 * np.pi, n); phase = rng.uniform(0, 2 * np.pi, n); spin = rng.normal(0, .5, n); drift = rng.normal(0, 9, (n, 2))
now = warp[C['sunrise']]
for i in range(30):  # spread through the air, clear of the lens
    for _ in range(200):
        x, v, h = rng.uniform(-150, 260), rng.uniform(-70, 215), rng.uniform(26, 205)
        e = eye[C['sunrise']]; far = np.linalg.norm(np.array([x, v, h]) - e); gap = min([np.linalg.norm(np.array([x, v, h]) - b) for b in base[:i]] or [99])
        if far > 78 and gap > 46: break
    base[i] = (x, v, h); yaw1[i] = rng.uniform(-np.pi, np.pi)
P0 = np.zeros((N, n, 3)); R0 = []; B0 = np.zeros((N, n, 4))
for i in range(n):
    age = (land[i] - warp) if i >= 30 else (now + .55 - warp) + 1.2  # seconds left before it lands
    a = np.clip(age, 0, None); calm = sm(a, 0, 1.0) if i >= 30 else np.ones(N); th = omega[i] * a + phase[i]
    drop = fall[i] * (a + .16 * np.sin(2 * th) / omega[i] - .16 * np.sin(2 * phase[i]) / omega[i])
    if i < 30: drop = drop - fall[i] * 1.75
    if i >= 30: drop = drop * sm(a, -.15, .55)
    hd = np.array([np.cos(head[i]), np.sin(head[i])]); s = swing[i] * (np.sin(th) * calm)
    P0[:, i, :2] = base[i, :2] + s[:, None] * hd + drift[i] * a[:, None]; P0[:, i, 2] = base[i, 2] + drop
    R0.append(pose(head[i] + np.pi / 2, lean[i] * np.cos(th) * calm, yaw1[i] + spin[i] * a)); air = np.clip(np.gradient(warp) * FPS, 0, 1) * .5 + .5
    B0[:, i] = np.stack([3.2 * np.cos(th) * calm * air + .5, 2.2 * np.sin(th * .7 + 1) * calm * air, 4.5 * np.sin(th * .5) * calm * air, 1.6 * np.cos(th * 1.3) * calm * air], 1)
# their places on the glass: the lead story, and the rows beside it (window points)
rows = [(792 + 148, 128), (792 + 148, 285), (792 + 148, 424), (792 + 148, 562), (792 + 148, 690)]; seat = [rows[j % 5] for j in range(30)]; seat[29] = (520, 222)
for j in range(30):
    a = arrive[j]
    for i, off in ((j, 0),):  # exactly thirty pages fly into the app
        late = i >= 30; go = max(C['lift'] - 4, a - 40) if not late else C['lift'] - 8 + (j % 8); go = min(go, a - 34); L = a - go; k = np.clip((f - go) / L, 0, 1)
        end = glass(WIN[0] + seat[j][0], WIN[1] + seat[j][1], LID, .12 + (.05 if late else 0)); start = P0[go, i]; v0 = (P0[go + 1, i] - P0[go - 1, i]) / 2 * L
        sd_ = 1. if start[0] > 50 + 30 * np.sin(j * 2.4) else -1.; lift = np.array([sd_ * (70 + 26 * np.sin(j * 1.9)), 26 + 16 * np.cos(j * 1.7), 58 + 26 * np.sin(j * 1.1)]); c1 = start + v0 / 3 + lift * np.array([.5, .2, .8]); c2 = end + n26 * 58 + np.array([sd_ * (46 + 14 * np.sin(j * 2.4)), 0, 24 + 16 * np.cos(j * 3.1)])
        if late:  # joins its twin before the glass
            pass
        e = k ** 1.55 * (1 - k) + k * k; e = sm(e) * .45 + e * .55; e = e[:, None]
        q = (1 - e) ** 3 * start + 3 * (1 - e) ** 2 * e * c1 + 3 * (1 - e) * e * e * c2 + e ** 3 * end; on = f >= go; pos[:, i] = np.where(on[:, None], q, P0[:, i])
        # x, v, h is left-handed: rotations are kept in Blender's x, y, z, where y = -v
        up = Rot.from_euler('x', 90 - LID, degrees=True); mid = Rot.from_euler('zyx', [25 * np.sin(j * 2.1), 38 * np.cos(j * 1.3), 70 + 22 * np.sin(j)], degrees=True)
        sl = Slerp([0, .5, 1], Rot.concatenate([R0[i][go], mid, up])); r = sl(np.clip(sm(k) * .5 + k * .5, 0, 1)); quat[:, i] = np.where(on[:, None], r.as_quat(), R0[i].as_quat())
        w1 = (400 if j < 29 else 480) * PT * (.74 if j < 29 else 1); size[:, i] = 1 + (w1 / PW - 1) * sm(k, .28, .97)
        swirl = np.sin(np.pi * k); b = np.stack([7 * swirl * np.sin(9 * k + j), 5 * swirl * np.cos(7 * k + j), 6 * swirl * np.sin(5 * k + j * 2), 3.4 * swirl * np.sin(12 * k)], 1); bend[:, i] = np.where(on[:, None], b + B0[go, i] * (1 - sm(k, 0, .4))[:, None], B0[:, i])
        show[:, i] = f <= a
for i in range(30, n): show[:, i] &= (land[i] - warp < 6.) & (f < C['lift'] + 40)
for i in range(30, n):  # a breath of air takes them out of the picture, left and right
    go = C['lift'] - 10 + (i * 7) % 13; k = np.clip((f - go) / 30, 0, None); s = 1. if P0[go, i, 0] > 50 else -1.; g_ = (k ** 2 * (1 + .25 * k))[:, None]; on = f >= go
    pos[:, i] = np.where(on[:, None], P0[go, i] + g_ * np.array([s * (330 + 60 * np.sin(i)), 34 * np.cos(i * 1.7), 150 + 60 * np.sin(i * 2.3)]), P0[:, i])
    tw = Rot.from_rotvec(np.outer(np.clip(k, 0, 2) ** 1.6, [1.1 * np.sin(i), -s * 1.9, .9 * np.cos(i)])); quat[:, i] = np.where(on[:, None], (tw * R0[i][go]).as_quat(), R0[i].as_quat()); kk = np.clip(k, 0, 1); bend[:, i] = np.where(on[:, None], B0[go, i] + np.stack([6 * kk, -4 * kk * np.cos(i), 5 * kk * np.sin(i), 2.5 * kk * np.sin(5 * k)], 1), B0[:, i])
for i in range(31, 60): show[:, i] &= (land[i] - warp) < 6.
for i in range(30): show[:, i] &= P0[:, i, 2] < 640
show[:, 30] &= t > C['first_page'] / FPS - 1.6
for i in range(n):  # pages part around the lens, like leaves around a walker
    away = pos[:, i] - eye; ax_ = look(eye, tgt); dep = -(away * ax_[2]).sum(1); d = np.linalg.norm(away, axis=1); flat_ = away + ax_[2] * dep[:, None]; flat_ /= np.linalg.norm(flat_, axis=1, keepdims=True) + 1e-6
    r_ = np.linalg.norm(away + ax_[2] * dep[:, None], axis=1); need = 30 + 66 * (1 - sm(dep, 60, 150)) * size[:, i]; need = need * (1 - sm(dep, 118, 168)) * sm(dep, -60, -10); q_ = dep / np.linalg.norm(eye - glass(720, 450), axis=1); fun = (.66 * np.clip(dep, 0, 400) + 16) * size[:, i] * (1 - sm(q_, .50, .97)) * sm(dep, -60, -10); w_ = sm(f, 428, 446); need = need * (1 - w_) + fun * w_; gap = np.log1p(np.exp(np.clip((need - r_) / 7, -30, 30))) * 7
    flat_[:, 2] = np.where(flat_[:, 2] < -.2, flat_[:, 2] * .5, flat_[:, 2]); pos[:, i] += gaussian_filter1d(flat_ * (gap * (.45 + .55 * sm(f, 425, 455)) * (1 - sm(f, 530, 541) * (i % 30 == 29)) * sm(f, 170, 250))[:, None], 4, axis=0)
for i in range(n):  # no sudden turns of the numbers
    flip = np.cumprod(np.concatenate([[1], np.where((quat[1:, i] * quat[:-1, i]).sum(1) < 0, -1, 1)])); quat[:, i] *= flip[:, None]
np.savez_compressed(sys.argv[1], eye=eye, tgt=tgt, foc=foc, lens=lens, ap=ap, roll=roll, lid=lid, day=day, elev=elev, azim=azim, sun=sun, roof=roof, pos=pos, quat=quat, size=size, bend=bend, show=show, arrive=arrive, land=np.round(np.nan_to_num(land, nan=-1) * FPS).astype(int), seat=np.array(seat), paper=np.array([PW, PH]))
# ------------------------------------------------ checks
ax = look(eye, tgt, roll); sp = np.linalg.norm(np.diff(eye, axis=0), axis=1); acc = np.abs(np.diff(sp)); turn = np.degrees(np.arccos(np.clip((ax[2][1:] * ax[2][:-1]).sum(1), -1, 1)))
near = np.array([min([np.linalg.norm(pos[k, i] - eye[k]) for i in range(n) if show[k, i]] or [999]) for k in range(N)])
print('camera speed max %.2f em/frame at %.1fs, min %.3f; jerk max %.3f at %.1fs; turn max %.2f deg/frame at %.1fs' % (sp.max(), sp.argmax() / 24, sp.min(), acc.max(), acc.argmax() / 24, turn.max(), turn.argmax() / 24))
print('closest page %.0f em at %.1fs; arrivals' % (near.min(), near.argmin() / 24), arrive.tolist()); print('page step max', np.abs(np.diff(pos, axis=0))[show[1:]].max().round(1))
q_ = [sum(bool(show[k, i] and pos[k, i, 2] > 12 and (lambda p: 0 < p[0] < 1600 and 0 < p[1] < 900 and p[2] > 0)(project(pos[k, i], eye[k], [a[k] for a in ax], lens[k], 1600, 900))) for i in range(n)) for k in range(0, 560, 24)]; print('pages in the air and in the picture, each second:', q_)
