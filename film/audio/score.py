"""The whole soundtrack. The music is made from nothing; the paper is real, from public domain recordings (paper/SOURCES.md). Every cue comes from timing.json and the plan, so sound lands on its picture.
python score.py <plan.npz> <out folder>   writes mix.wav and the stems music, pages, effects (48 kHz stereo)."""
import json, os, sys
import numpy as np
import pyloudnorm as pyln
from pedalboard import Chorus, Compressor, HighpassFilter, HighShelfFilter, LowShelfFilter, Pedalboard, Reverb
from scipy.io import wavfile
from scipy.ndimage import gaussian_filter1d, minimum_filter1d
from scipy.signal import butter, resample_poly, sosfilt
T = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '../timing.json'))); C = T['cues']; FPS = T['fps']; Z = np.load(sys.argv[1]); OUT = sys.argv[2]; os.makedirs(OUT, exist_ok=True)
SR = 48000; DUR = T['frames'] / FPS; N = int(DUR * SR); rng = np.random.default_rng(5); s_ = lambda f: f / FPS; hz = lambda m: 440 * 2 ** ((m - 69) / 12); db = lambda g: 10 ** (g / 20); tv = lambda sec: np.arange(int(sec * SR)) / SR
filt = lambda x, f, kind, o=2: sosfilt(butter(o, f, kind, fs=SR, output='sos'), x); lp, hp, bp = (lambda x, f, o=2: filt(x, f, 'low', o)), (lambda x, f, o=2: filt(x, f, 'high', o)), (lambda x, a, b, o=2: filt(x, [a, b], 'band', o)); white = lambda n: rng.standard_normal(n)
def fade(x, a=.004, r=.03): n = len(x); i, j = min(int(a * SR), n), min(int(r * SR), n); x = x.copy(); x[:i] *= np.linspace(0, 1, i); x[n - j:] *= np.linspace(1, 0, j); return x
class Bus:
    def __init__(b): b.x = np.zeros((2, N + 6 * SR))
    def add(b, sec, y, g=0., pan=0.):
        if y.ndim == 1: a = (np.clip(pan, -1, 1) + 1) * np.pi / 4; y = np.vstack([y * np.cos(a), y * np.sin(a)]) * 1.414
        i = int(round(sec * SR))
        if i < 0: y, i = y[:, -i:], 0
        n = min(y.shape[1], b.x.shape[1] - i); b.x[:, i:i + n] += y[:, :n] * db(g)
music, pages, fx = Bus(), Bus(), Bus()

# ------------------------------------------------ instruments
def saw(f, t, p): q = (p + f * t) % 1; d = f / SR; y = 2 * q - 1; a = q < d; b = q > 1 - d; u = q[a] / d; y[a] -= 2 * u - u * u - 1; u = (q[b] - 1) / d; y[b] -= u * u + 2 * u + 1; return y
def pad(notes, sec, cut=1200, a=.7, r=1.8, open_=1.):
    """Warm strings: three slightly detuned voices for each note, one side a little different from the other."""
    t = tv(sec + r); out = np.zeros((2, len(t)))
    for k, m in enumerate(notes):
        for ch in (0, 1): out[ch] += sum(saw(hz(m) * 2 ** (c / 1200), t, rng.random()) for c in ((-9, 0, 6) if ch else (-6, 0, 9))) * (.34 if k else .5) + .3 * np.sin(2 * np.pi * hz(m) * t)
    e = np.minimum(np.clip(t / a, 0, 1), np.clip((sec + r - t) / r, 0, 1)) ** 1.3; dark, light = lp(out, cut), lp(out, min(cut * 3.2, 9000)); k = np.linspace(0, 1, len(t)) * (open_ - 1); return (dark * (1 - k) + light * k) * e / len(notes) * .8
def felt(m, sec=2., tone=1.):  # a soft piano, close to the microphone
    t = tv(sec); y = sum(np.sin(2 * np.pi * hz(m) * k * (1 + .0007 * k * k) * t + rng.random()) / k ** 1.75 * np.exp(-t * (1.7 + 1.5 * k / tone)) for k in range(1, 9)); return fade(y * (1 - np.exp(-t * 300)) * .5, .003, .15)
def bell(m, sec=2.8, ratio=3.01, ind=1.2, dec=1.1): t = tv(sec); w = 2 * np.pi * hz(m) * t; return fade((np.sin(w + ind * np.exp(-t / .2) * np.sin(w * ratio)) + .2 * np.sin(2.01 * w) * np.exp(-t / .4)) * np.exp(-t / dec) * (1 - np.exp(-t * 500)) * .45, .001, .2)
def kick(a=1.): t = tv(.5); return fade(np.tanh(np.sin(2 * np.pi * np.cumsum(47 + 75 * np.exp(-t / .024)) / SR) * np.exp(-t / .15) * 1.4) * .8 * a, .002, .05)
def boom(sec=3.4, f0=41.2): t = tv(sec); f = f0 * (1 + .7 * np.exp(-t / .045)); return fade(np.tanh((np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / .8) + .3 * np.sin(2 * np.pi * np.cumsum(f * 2.5) / SR) * np.exp(-t / .16)) * 1.4) * .8, .002, .4)
def swell(notes, sec, cut=900, end=.12):
    """Strings that grow out of nothing and stop: what a whoosh does, but made of notes. No noise is used in this film, because hiss that comes and goes sounds like buffering."""
    y = pad(notes, sec, cut, .05, end, 1.8); x = np.arange(y.shape[1]) / SR; return y * np.clip(x / sec, 0, 1) ** 2.2
def click(p=1., soft=1.): t = tv(.22); return fade((np.sin(2 * np.pi * 330 * p * t) * np.exp(-t * 34) * .5 + np.sin(2 * np.pi * 660 * p * t) * np.exp(-t * 60) * .22) * (1 - np.exp(-t * 420)) * soft, .002, .06)  # a warm wooden tap

# ------------------------------------------------ music: E major, 80 bpm. The theme is B, E, G sharp: a sunrise in three notes
BAR, BEAT = T['bar'] / FPS, T['beat'] / FPS
for sec, notes, ln, cut, g, a, op in ((0, (37, 44, 49), 6, 420, -11, 2.6, 1.3), (6, (37, 44, 49, 52), 3, 600, -5, .8, 1.5), (9, (33, 45, 49, 52), 3, 900, -5, .8, 1.6), (12, (42, 49, 54, 57), 2.92, 1500, -4, .8, 2.),
        (18.0, (33, 45, 52, 56, 59), 3, 800, -7, 1.8, 1.8), (21, (35, 47, 54, 57, 63), 1.42, 1200, -8, .5, 2.), (22.5, (40, 47, 52, 56, 59, 66), 4.4, 2100, -5, .02, 1.), (27, (37, 44, 52, 56, 59, 63), 3, 1500, -8, .5, 1.), (30, (33, 45, 52, 56, 61, 64), 3, 1600, -8, .5, 1.2),
        (33, (42, 49, 52, 57, 61), 3, 900, -10, .6, 1.8), (36, (35, 47, 52, 54, 59, 64), 3, 1400, -8, .5, 1.), (39, (37, 44, 52, 56, 59), 1.7, 1100, -9, .6, 1.2), (40.5, (33, 45, 52, 57, 61, 64), 2.2, 1200, -8, .7, 2.), (42.75, (28, 40, 47, 52, 56, 59, 66), 6.4, 1900, -4, .03, .7)):
    music.add(sec - min(a, .5) * .3, pad(notes, ln, cut, a, 1.9 if sec != 12 else .12, op), g)
sub = lambda sec, m, ln, g: music.add(sec, (lambda t: np.sin(2 * np.pi * hz(m) * t) * np.minimum(np.clip(t / .05, 0, 1), np.clip((ln - t) / .3, 0, 1)))(tv(ln)) * .35, g)
for x in ((22.5, 40, 4.4, -3), (27, 37, 2.9, -4), (30, 33, 2.9, -3), (36, 35, 2.9, -5), (40.5, 33, 2.2, -5), (42.75, 28, 7.4, -1)): sub(*x)
for b, m, g in ((.75, 64, -15), (1.5, 68, -14), (2.25, 71, -13), (3.75, 68, -14), (4.5, 61, -11), (5.25, 64, -13)): music.add(b, felt(m, 3.2, .9), g, -.2 + .1 * (b % 1)); music.add(b, bell(m + 12, 2.6, 2., .3, 1.2), g - 13, .3)
# the opening pulse, like a printing press far away; it doubles as the pages pile up
for i, b in enumerate(np.arange(0, 6, BEAT * 2)): music.add(b, kick(.6), -11 + min(i, 3) * .7); music.add(b, lp(felt(37, 2.2), 700), -9)
for b in np.arange(6, 14.95, BEAT): music.add(b, kick(.8), -13 + (b - 6) * .35)
for i, b in enumerate(np.arange(6, 14.98, BEAT / 2)): k = (b - 6) / 9; m = ((49, 56, 52, 56), (45, 52, 49, 56), (54, 57, 61, 57))[min(int(k * 3), 2)][i % 4]; music.add(b, lp(felt(m, .9, .7), 900 + 3500 * k), -13 + 7 * k, .1 * (-1) ** i)
for i, b in enumerate(np.arange(12, 14.98, BEAT / 4)): music.add(b, felt((66, 69, 73, 69)[i % 4], .6, 1.4), -16 + 6 * (b - 12) / 3, -.12 * (-1) ** i)
# first light: everything stops; one note is left hanging in the room
t = tv(4.2); hold = (np.sin(2 * np.pi * hz(83) * t + .3 * np.sin(2 * np.pi * 4.6 * t)) * .5 + np.sin(2 * np.pi * hz(71) * t) * .6) * np.minimum(np.clip(t / .5, 0, 1), np.clip((4.2 - t) / 2.6, 0, 1)) ** 1.4; music.add(15.02, hold * .5, -27); music.add(15.02, bell(83, 4, 2., .5, 1.9), -25); music.add(15.02, felt(47, 4., .6), -22)
# the theme and its accompaniment
THEME = [(24, 71), (24.75, 76), (25.5, 80), (26.25, 78), (27, 75), (28.125, 76), (28.875, 71), (30, 73), (30.75, 76), (31.5, 80), (32.25, 83), (36, 71), (39, 68), (39.75, 71), (40.5, 73), (41.25, 76)]
for b, m in THEME: music.add(b, felt(m, 2.6, 1.3), -8, .08); music.add(b, bell(m + 12, 2, 2., .5, .8), -25, -.2)
ARP = {24: (52, 59, 64, 66), 27: (49, 56, 63, 64), 30: (45, 52, 61, 64), 36: (47, 54, 59, 64)}
for b0, q in ARP.items():
    for i in range(8): music.add(b0 + i * BEAT / 2 + rng.uniform(-.004, .004), felt(q[(0, 2, 1, 3, 2, 1, 3, 2)[i]] + 12, 1.1, .9) * (.95 if i % 2 == 0 else .7), -15, -.45 + .3 * (i % 4))
for b in np.r_[np.arange(24, 33, BEAT * 2), np.arange(36, 39, BEAT * 2)]: music.add(b, kick(.8), -9)

# ------------------------------------------------ pages
eye, pos, show, land = Z['eye'], Z['pos'], Z['show'], Z['land']; n = pos.shape[1]
pan = lambda k, i: float(np.clip((pos[k, i, 0] - eye[k, 0]) / 170, -.7, .7)); near = lambda k, i: np.linalg.norm(pos[k, i] - eye[k])
k0 = s_(C['first_page']); music.add(k0, boom(1.6, 55) * .5, -9); [music.add(k0, felt(m, 3.2, .8), g, p) for m, g, p in ((37, -5, 0), (49, -9, -.2), (56, -11, .2))]  # the first page lands: one low, warm chord
REC = {f[:-4]: wavfile.read(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'paper', f))[1] / 32768 for f in os.listdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'paper')) if f.endswith('.wav')}
REC = {k: v / np.sqrt(np.convolve(v ** 2, np.ones(1440) / 1440, 'same').max()) * .16 for k, v in REC.items()}; QUAT = Z['quat']
def shape(name, y):
    """In the air a sheet swishes and does not snap; on the desk it lands at once and is quiet a moment later."""
    e = np.sqrt(np.convolve(y ** 2, np.ones(1440) / 1440, 'same')) + 1e-6; x = (np.arange(len(y)) - e.argmax()) / SR
    if name[:3] == 'air': a = np.abs(y) / e; return y * np.where(a > 1.6, (1.6 + 1.2 * np.tanh((a - 1.6) / 1.2)) / np.maximum(a, 1e-9), 1)
    if name[:4] == 'slap': return y * np.clip((x + .045) / .03, 0, 1) ** 2 * np.exp(-np.maximum(x - .03, 0) / .11)
    return y * np.exp(-np.maximum(x, 0) / .22)
REC = {k: shape(k, v) for k, v in REC.items()}
def fall(i, n_, level=0., air=0.):
    """One newspaper page, heard the way it is seen: one swish that follows its own speed and turning on the way down, then it slaps the desk, slides a little and settles. Near pages are louder and clearer."""
    k = int(land[i]); f0 = max(k - 26, 1); fr = np.arange(f0, k + 3); v = np.linalg.norm(np.diff(pos[f0 - 1:k + 3, i], axis=0), axis=1); w = 2 * np.arccos(np.clip(np.abs((QUAT[f0:k + 3, i] * QUAT[f0 - 1:k + 2, i]).sum(1)), 0, 1)); d = np.array([near(q, i) for q in fr])
    e = (v / 3.6 * .35 + w / .11 * .65) * 75 / np.maximum(d, 45); e[fr >= k] = 0; e = gaussian_filter1d(e, 2.); e /= e.max()  # how strongly it moves the air, frame by frame
    y = REC[f'air{n_ % 5 + 1}']; at = np.sqrt(np.convolve(y ** 2, np.ones(1440) / 1440, 'same')).argmax() / SR; t0 = s_(f0 + min(int(e.argmax()), k - f0 - 5)) - at; y = y * (.35 + .65 * np.interp((t0 + np.arange(len(y)) / SR) * FPS, fr, e, left=0, right=0))
    D_ = near(k, i); clear = float(np.interp(D_, [40, 260], [15000, 6000])); p = pan(k, i); vol = level - 20 * np.log10(np.clip(D_, 55, 400) / 75) * .55
    pages.add(t0, lp(y, clear, 1), vol + air, p); q = REC[f'slap{n_ % 5 + 1}']; at = np.sqrt(np.convolve(q ** 2, np.ones(960) / 960, 'same')).argmax() / SR; pages.add(s_(k) - at, lp(q, clear, 1), vol, p); pages.add(s_(k) + .07, lp(REC[f'settle{n_ % 3 + 1}'], clear, 1), vol - 9, p)
    t = tv(.35); pages.add(s_(k), fade((np.sin(2 * np.pi * np.cumsum(105 + 60 * np.exp(-t / .02)) / SR) * np.exp(-t / .045)) * (1 - np.exp(-t * 500)) * .3, .002, .1), vol - (0 if n_ == 0 else 6), p)  # the weight of the paper on the desk
PAPER = -8  # how loud the paper is against the finished music (dB)
LEVEL = (1., 0., 0., 2., 2., 3., 4., 4.)  # each page in turn: a little more as the music grows
# The pages the eye follows: the closest ones, one at a time
seen = []; look_ = (Z['tgt'] - eye) / np.linalg.norm(Z['tgt'] - eye, axis=1)[:, None]
for i in range(30, n):
    k = int(land[i])
    if 0 < k < C['sunrise'] - 14 and pos[k, i, 2] > -20 and (pos[k, i] - eye[k]) @ look_[k] / near(k, i) > .80: seen.append((near(k, i), k, i))
chosen = []
for d, k, i in sorted(seen):
    if all(abs(k - q[0]) >= 30 for q in chosen): chosen.append((k, i))
for n_, (k, i) in enumerate(sorted(chosen)): fall(i, n_, LEVEL[min(n_, len(LEVEL) - 1)], -8)
print('pages heard at', [round(k / FPS, 1) for k, i in sorted(chosen)])
# the light lifts the pages off the desk: two sheets sweep past, left and right
def sweep(name, sec, ln, g, p0, p1): y = REC[name][:int(ln * SR)]; q = np.linspace(0, 1, len(y)); y = y * np.sin(np.pi * q ** .8) ** 1.6; a = (p0 + (p1 - p0) * q + 1) * np.pi / 4; pages.add(sec, np.vstack([y * np.cos(a), y * np.sin(a)]) * 1.414, g)
sweep('air3', 17.95, 1.25, -6, .1, -.8); sweep('air4', 18.6, 1.3, -6, 0, .8); sweep('air5', 8.45, 1.2, -3, .5, -.9)  # and one that rushes past on the left at 9.1 s
SCALE = [52, 56, 59, 64, 66, 68, 71, 73, 76, 78, 80, 83, 85]; a, b = s_(C['first_in']), s_(C['last_in']) - .1  # thirty pages, one clear run of notes on the beat
for j, q in enumerate(np.arange(np.ceil(a / (BEAT / 4)) * BEAT / 4, b, BEAT / 4)): music.add(q, felt(SCALE[min(j, 12)], 1.8, 1.3), -13 + .45 * j, -.4 + .07 * j)

# ------------------------------------------------ effects
ld, le = s_(C['lid_start']), s_(C['lid_end']); fx.add(le - .05, click(.55, .8), -14)
music.add(12, swell((66, 69, 73, 78), 2.93, 1500), -4); music.add(17.95, swell((45, 52, 57, 64), 2.1, 900, .5), -7); music.add(18.75, felt(57, 3., .9), -12, -.1); music.add(19.5, felt(64, 3., .9), -11, .1)  # the storm rises into the silence
hit = s_(C['last_in']); music.add(hit - 1.5, swell((59, 63, 66, 71), 1.47, 1500), -8); fx.add(hit, boom(), -7); [fx.add(hit + .03 * i, bell(m, 3.4, 2., .5, 1.5), -19, (-.5, 0, .5, .2)[i]) for i, m in enumerate((76, 80, 83, 88))]
for k, m, p in zip(C['switch'], (76, 80, 83), (-.25, -.2, -.15)): fx.add(s_(k), click(1.05), -7, p); fx.add(s_(k), bell(m, 1.7, 2., .35, .6), -16, p)
fx.add(s_(C['more']), click(.95), -6, .1); fx.add(s_(C['more']), bell(71, 2., 2., .35, .8), -18, .1)
a, b = map(s_, C['sweep']); 
for i, m in enumerate((68, 71, 73, 76)): music.add(33 + i * BEAT / 2, felt(m, 2., 1.), -14 + i, -.3 + .2 * i)  # the hours go by, as four calm notes
fx.add(s_(C['refresh']), bell(80, 2., 2., .35, .8), -19, .2); [music.add(s_(C['fresh_in']) + i * BEAT / 4, felt(m, 2.2, 1.3), -10, -.2 + .2 * i) for i, m in enumerate((73, 76, 80))]
fx.add(s_(C['close']), click(.8), -12, -.4)
for k, m, p in zip(C['widgets'], (71, 76, 78, 83), (-.4, -.1, .45, -.3)): fx.add(s_(k), bell(m, 2.4, 2., .5, .9), -11, p); music.add(s_(k), felt(m - 12, 2.2), -11, p)
a, b = map(s_, C['shadow']); rv = Pedalboard([Reverb(room_size=.95, wet_level=.9, dry_level=.1)])(np.vstack([sum(np.pad(felt(m, 2.4), (0, SR)) for m in (64, 68, 71, 76))] * 2).astype('f'), SR)[:, ::-1][:, -int(2.6 * SR):]; q = np.linspace(0, 1, rv.shape[1]); fx.add(b - 2.6, rv * q ** 2 * np.clip((1 - q) / .02, 0, 1), -13)
lg = s_(C['logo_sound']); 
fx.add(lg, boom(3.6, 41.2), -10); [(music.add(lg + i * BEAT / 2, felt(m, 3.6, 1.6), -3, (-.15, 0, .15)[i]), fx.add(lg + i * BEAT / 2, bell(m + 12, 3.4, 2., .5, 1.6), -16, (-.3, 0, .3)[i])) for i, m in enumerate((71, 76, 80))]
fx.add(s_(C['line2']), bell(83, 3, 2., .35, 1.4), -21, .1); fx.add(s_(C['line2']), click(.8, .7), -15); [music.add(s_(C['line2']) + i * .12, felt(m, 3., 1.2), -10, -.1 + .1 * i) for i, m in enumerate((64, 71))]
[music.add(b, felt(m, 3.4, 1.2), g, p) for b, m, g, p in ((45.75, 68, -12, -.2), (46.5, 71, -12, 0), (47.25, 76, -11, .15), (48.75, 64, -15, 0))]

# ------------------------------------------------ mix and master
cut = lambda b: b.x[:, :N]; board = lambda x, *p: Pedalboard(list(p))(x.astype('f'), SR).astype(float); x = np.arange(N) / SR
def split(b):
    """What sounds before first light, and what sounds after it: the storm's echo must not spill into the silence."""
    q = cut(b); k = np.clip((x - 14.93) / .09, 0, 1); k = k * k * (3 - 2 * k); return q * (1 - k), q * k
def wet(b, *p): a, z = split(b); return board(a, *p) * np.interp(x, [15.0, 15.45], [1, 0]) + board(z, *p)
mus = wet(music, HighpassFilter(30), Chorus(rate_hz=.3, depth=.12, centre_delay_ms=9, feedback=0., mix=.22), Reverb(room_size=.8, damping=.5, wet_level=.28, dry_level=.8, width=1.)); pag = wet(pages, HighpassFilter(45), Reverb(room_size=.45, damping=.6, wet_level=.16, dry_level=.92)); eff = wet(fx, HighpassFilter(28), Reverb(room_size=.72, damping=.5, wet_level=.2, dry_level=.88))
key = np.abs(eff).max(0); w = 480; e = np.repeat(key[:N // w * w].reshape(-1, w).max(1), w); e = np.pad(e, (0, N - len(e)), 'edge'); e = np.maximum(gaussian_filter1d(e, 2400), 0); mus *= 1 - .32 * np.clip(e / (np.percentile(e, 92) + 1e-9), 0, 1)
end = np.clip((DUR - x) / 1.3, 0, 1) ** 1.2 * np.clip(x / .25, 0, 1)
def soft(y, c):  # rounds the sharpest peaks, and leaves the rest alone
    a = np.abs(resample_poly(y, 1, 1, axis=1)); return np.where(a < c * .5, y, np.sign(y) * (c * .5 + c * .5 * np.tanh((a - c * .5) / (c * .5))))
stems = [y * end for y in (mus * db(-7), soft(eff * db(-7), .5))]; mix = sum(stems); lift_ = np.interp(x, [0, 4.4, 6, 9, 12, 14.9, 15.0, 18.0, 20.5, 48], [2, 1.5, 3, 4, 3, 1.5, 0, 2, 0, 0]); stems = [y * db(lift_) for y in stems]; mix = sum(stems)
mix = board(mix, LowShelfFilter(90, -2.5), HighShelfFilter(5000, 2.5), Compressor(threshold_db=-19, ratio=1.8, attack_ms=25, release_ms=220))
def limit(y, c=db(-2.6)):
    """Turns loud moments down early and slowly, along a smooth curve, so the change itself is never heard."""
    pk = np.abs(resample_poly(y, 4, 1, axis=1)).max(0).reshape(-1, 4).max(1)[:y.shape[1]]; m = 48; k = -(-len(pk) // m); q = np.pad(pk, (0, k * m - len(pk))).reshape(k, m).max(1); g = np.minimum(1, c / (q + 1e-12))
    g = gaussian_filter1d(minimum_filter1d(g, 2 * 150 + 1, mode='nearest'), 48, mode='nearest', truncate=3.); return y * np.interp(np.arange(y.shape[1]) / m - .5, np.arange(k), g)
meter = pyln.Meter(SR)
before = mix.copy()
for _ in range(5): mix = limit(mix * db(-14 - meter.integrated_loudness(mix.T)))
g_ = np.sqrt((mix[:, :N // 480 * 480].reshape(2, -1, 480) ** 2).mean((0, 2)) + 1e-12) / np.sqrt((before[:, :N // 480 * 480].reshape(2, -1, 480) ** 2).mean((0, 2)) + 1e-12); g_ = 20 * np.log10(g_[60:-160]); print(f'limiter: turns down {np.median(g_) - g_.min():.1f} dB at most (at {(g_.argmin() + 60) / 100:.1f} s), moves more than 1 dB within 50 ms {int((np.abs(g_[5:] - g_[:-5]) > 1).sum())} times')
# The paper goes on top of the finished music, so a page that lands never pushes the music down
paper = pag * end * db(lift_ + PAPER); room = db(-2.8) - np.abs(resample_poly(mix, 4, 1, axis=1)).reshape(2, N, 4).max((0, 2)); room = np.maximum(gaussian_filter1d(minimum_filter1d(room, 481), 120), .02)
paper = np.where(np.abs(paper) < room * .5, paper, np.sign(paper) * room * (.5 + .5 * np.tanh((np.abs(paper) / room - .5) / .5))); print(f'paper peaks rounded for {(np.abs(pag * end * db(lift_ + PAPER)) > room).any(0).sum() / SR * 1000:.0f} ms in all'); music_only = mix; mix = mix + paper; stems = [music_only, paper, stems[1]]
tp = 20 * np.log10(np.abs(resample_poly(mix, 4, 1, axis=1)).max()); print(f'{meter.integrated_loudness(mix.T):.2f} LUFS, true peak {tp:.2f} dBTP, {mix.shape[1] / SR:.3f} s')
for name, y in zip(('mix', 'music', 'pages', 'effects'), [mix] + stems): wavfile.write(f'{OUT}/{name}.wav', SR, (np.clip(y, -1, 1).T * (2 ** 31 - 1)).astype(np.int32))
rms = lambda y, a, b: 20 * np.log10(np.sqrt((y[:, int(a * SR):int(b * SR)] ** 2).mean()) + 1e-9)
print('loudness of each part (dB): ' + ', '.join(f'{a}-{b}s {rms(mix, a, b):.0f}' for a, b in ((0, 4), (4, 6), (6, 9), (9, 12), (12, 15), (15.5, 18), (18, 20), (20, 22.5), (22.5, 24), (24, 27), (27, 33), (33, 36), (36, 39), (39, 42.7), (42.7, 45), (45, 48))))
