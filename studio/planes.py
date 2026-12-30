"""Turns the desk's simple shapes (scene.py part=model) into a few flat surfaces with outlines, for the page's camera move.
When the camera's eye moves by (a, b), every point (x, y) of a flat surface moves in the picture by (a, b) * (k + m*x + n*y).
python planes.py studio/shapes site/assets/planes.json [-v]"""
import json, struct, sys, math
import numpy as np
from shapely.geometry import Polygon, box
from shapely.ops import unary_union
src, out = sys.argv[1:3]; E = np.array([50., 49, 900]); PIV = np.array([50, 64.225, 0]); BOX = {5: (-560, -60, 1230, 470), 0: (-184, -50, 468, 506)}
ORDER = ['wall', 'floor', 'back', 'inner', 'case', 'right', 'apron', 'drawers', 'legs', 'edge', 'top', 'papers', 'mac', 'mug', 'lid']

def load(turn):
    b = open(f'{src}/desk-{turn}.bin', 'rb').read(); n, *frm = struct.unpack('<5H', b[:10]); v = np.frombuffer(b, '<i2', n * 3, 10).reshape(-1, 3) / 20.; i = np.frombuffer(b, '<u2', offset=10 + n * 6).astype(int).reshape(-1, 3)
    z, x, y = (math.radians(a) for a in (turn * .24, -28, turn)); c, s = math.cos, math.sin
    R = np.array([[c(z), -s(z), 0], [s(z), c(z), 0], [0, 0, 1]]) @ np.array([[1, 0, 0], [0, c(x), -s(x)], [0, s(x), c(x)]]) @ np.array([[c(y), 0, s(y)], [0, 1, 0], [-s(y), 0, c(y)]])
    return v, (v - PIV) @ R.T + PIV, i, [f // 3 for f in frm]

def parts(v, tri):  # which triangles hang together
    key = {}; ids = np.array([key.setdefault(tuple(p), len(key)) for p in v]); up = list(range(len(key)))
    def top(a):
        while up[a] != a: up[a] = up[up[a]]; a = up[a]
        return a
    for a, b, c in ids[tri]: up[top(a)] = top(b); up[top(b)] = top(c)
    return np.array([top(a) for a in ids[tri[:, 0]]])

def name(v, tri, frm):
    p = v[tri]; n = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]); L = np.linalg.norm(n, axis=1); n = n / np.maximum(L, 1e-9)[:, None]; mid = p.mean(1); part = parts(v, tri); names = []
    lo = {k: p[part == k].min((0, 1)) for k in set(part)}; hi = {k: p[part == k].max((0, 1)) for k in set(part)}
    for t in range(len(tri)):
        ax = np.abs(n[t]).argmax(); x, y, z = mid[t]
        if L[t] < 1e-6: names.append(None)
        elif t < frm[1]: names.append('floor' if ax == 1 and y > 295 else 'wall')
        elif t < frm[2]: names.append('top' if ax == 1 and y < 67 else None if ax == 1 else ('edge' if z > 143 else 'legs' if z > 138 else 'drawers' if z > 126 else 'apron' if z > 110 else 'back' if y > 75 else None) if ax == 2 else 'case' if 100 < x < 108 else 'right' if 216 < x < 222 else 'inner' if -125 < x < -110 else 'left')
        else:
            a, b = lo[part[t]], hi[part[t]]
            names.append('lid' if b[1] - a[1] > 30 and b[2] < 5 else 'mug' if a[0] > 100 and a[2] < 40 and b[2] < 40 else 'mac' if a[0] > -2 and b[0] < 102 and b[2] < 80 and a[1] > 40 else 'papers')
    return np.array(names, object), L / 2

res = {}
for turn in (5, 0):
    v, q, tri, frm = load(turn); names, area = name(v, tri, frm); at = E[:2] + (q[:, :2] - E[:2]) * (900 / (900 - q[:, 2]))[:, None]; frame = box(*BOX[turn][:2], BOX[turn][0] + BOX[turn][2], BOX[turn][1] + BOX[turn][3]); rows = []
    for g in ORDER + ['left']:
        t = tri[names == g]
        if not len(t): continue
        p = q[t]; n = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]); see = np.abs(np.einsum('ij,ij->i', n, E - p[:, 0])) > 1e-6
        if g == 'mug': N = np.array([0, 0, 1.]); D = float(np.median(q[t.ravel()][:, 2]))
        else:
            ref = n[np.linalg.norm(n, axis=1).argmax()]; m = n * np.sign(n @ ref)[:, None]; keep = (m @ ref) / np.maximum(np.linalg.norm(m, axis=1) * np.linalg.norm(ref), 1e-9) > .95; N = m[keep].sum(0); N /= np.linalg.norm(N); w = np.linalg.norm(m[keep], axis=1)
            seen = ((E - p[keep].mean(1)) @ N) ; d = (p[keep].mean(1) @ N); D = float(np.average(d, weights=w)) if g != 'mac' else float(np.average(d, weights=w * (d > np.average(d, weights=w) - 1e-6)))
        near = D - N @ E  # 1/t = N.(P - E) / (D - N.E)
        k, m_, n_ = (N @ np.array([0, 0, 0.]) - N @ E) / near, N[0] / near, N[1] / near
        shape = unary_union([Polygon(at[a]).buffer(.02) for a, s in zip(t, see) if s and Polygon(at[a]).area > 1e-4]).intersection(frame).buffer(.2).simplify(.08)
        if g == 'floor':  # everything below the line where it meets the wall
            c = v[np.unique(t)]; c = at[np.unique(t)[np.argsort(c[:, 2])]]; e = c[v[np.unique(t)][np.argsort(v[np.unique(t)][:, 2])][:, 2] < 0]; a, b = e[e[:, 0].argmin()], e[e[:, 0].argmax()]; lift = lambda x: a[1] + (b[1] - a[1]) * (x - a[0]) / (b[0] - a[0]); shape = Polygon([(-2000, lift(-2000)), (2000, lift(2000)), (2000, 2000), (-2000, 2000)]).intersection(frame)
        if g == 'wall': shape = frame
        polys = [s for s in (shape.geoms if hasattr(shape, 'geoms') else [shape]) if s.area > .5]
        if '-v' in sys.argv: print(turn, g, 'triangles', len(t), 'depth', round(D, 1), 'normal', N.round(2), 'outlines', len(polys), 'points', sum(len(s.exterior.coords) for s in polys), 'holes', sum(len(s.interiors) for s in polys), 'box', [round(x) for x in shape.bounds])
        if g == 'left' or not polys: continue
        rows.append([g, [round(1 - k, 5), round(-m_, 7), round(-n_, 7)], [[[round(c, 1) for c in xy] for r in (s.exterior, *s.interiors) for xy in [[c for pt in r.coords[:-1] for c in pt]]] for s in polys]])
    res[turn] = rows
open(out, 'w').write(json.dumps(res, separators=(',', ':'))); print(out, len(open(out).read()), 'bytes')
