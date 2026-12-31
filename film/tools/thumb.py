"""The video's thumbnail: one new shot in the film's own room. The film itself is not touched.
python thumb.py plan <out.npz>                      where the camera, the light and the pages are
python thumb.py finish <exr folder> <plan.npz> <out.png> [width]   the interface, the grade and the words"""
import os, subprocess, sys
import numpy as np
H = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [H + '/..', H + '/../scene']; F = os.path.expanduser('~/Library/Caches/eosyn-film'); K = 560
from geo import look
def plan(out):
    from scipy.spatial.transform import Rotation as Rot
    Z = dict(np.load(F + '/plan.npz')); one = lambda n, v: Z[n].__setitem__(slice(None), v)
    eye, tgt, lens = np.array([2., 236., 74.]), np.array([16., -14., 32.]), 44.
    for n, v in dict(eye=eye, tgt=tgt, lens=lens, foc=(50, -14, 30), ap=1.5, roll=0, lid=26, day=.07, elev=7.5, azim=-6, sun=.80, roof=.30).items(): one(n, v)
    r, u, b = look(eye, tgt); face = Rot.from_matrix(np.stack([q * (1, -1, 1) for q in (r, u, b)], 1))
    # page: which story, where in the picture (0-1), how far from the lens (em), its size, tilt (x, y, z degrees), curl
    PAGES = [(1, 1.0, .20, 150, .46, (-20, -38, -20), 5), (4, .845, .06, 205, .46, (-42, 22, 14), 6), (7, .70, .085, 255, .46, (-34, -26, -18), 5),
             (9, .565, .055, 290, .44, (-46, 30, 22), 6), (2, 1.0, .93, 125, .44, (-26, -30, 20), 6), (6, .44, .075, 310, .38, (-50, 16, -14), 6), (8, .965, .50, 215, .32, (-10, 40, -26), 6)]
    Z['show'][:] = False
    for i, x, y, d, z, a, c in PAGES:
        p = eye - b * d + r * ((x - .5) * d * 36 / lens) - u * ((y - .5) * d * 36 / lens * 9 / 16); Z['pos'][:, i] = p; Z['quat'][:, i] = (face * Rot.from_euler('xyz', a, degrees=True)).as_quat(); Z['size'][:, i] = z; Z['show'][:, i] = True
        Z['bend'][:, i] = (c * np.cos(i), c * .8 * np.sin(i * 2 + 1), c * .9 * np.cos(i * 3), c * .4)
    np.savez_compressed(out, **Z)
def finish(folder, plan_, out, width='1920'):
    import cv2
    sys.argv = ['comp.py', 'in=' + folder, 'w=' + str(int(width) * 2), 'text=0']; import screen as SC; SC.Z = dict(np.load(plan_)); import comp
    im = cv2.resize(comp.finish(K), None, fx=.5, fy=.5, interpolation=cv2.INTER_AREA).astype(np.float32) / 255; h, w = im.shape[:2]
    # The sun has not reached the left side of the room yet: it stays in the blue of the night
    x, y = np.meshgrid(np.arange(w) / w, np.arange(h) / h); q = np.clip((.47 - x) / .20, 0, 1); q = (q * q * (3 - 2 * q))[..., None]; lum = (im @ np.float32([.114, .587, .299]))[..., None]
    im = im * (1 - q) + (im * .25 + lum * .75) * np.float32([.60, .37, .23]) * q
    if os.path.exists(F + '/thumb/words.png'):
        m = cv2.resize(cv2.imread(F + '/thumb/words.png').astype(np.float32) / 255, (w, h), interpolation=cv2.INTER_AREA); a = cv2.resize(cv2.imread(F + '/thumb/words_mask.png', 0).astype(np.float32) / 255, (w, h), interpolation=cv2.INTER_AREA)[..., None]; im = im * (1 - a) + m
    cv2.imwrite(out, (im.clip(0, 1) * 255 + .5).astype(np.uint8))
{'plan': plan, 'finish': finish}[sys.argv[1]](*sys.argv[2:])
