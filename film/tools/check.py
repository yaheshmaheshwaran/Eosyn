"""Automatic checks on a film: length, size, black, frozen and flickering frames, sudden jumps, and loudness. check.py <file.mp4>"""
import re, subprocess, sys
import numpy as np
import imageio_ffmpeg as fm
FF = fm.get_ffmpeg_exe(); p = sys.argv[1]; info = subprocess.run([FF, '-hide_banner', '-i', p], capture_output=True, text=True).stderr
print('\n'.join(l.strip()[:170] for l in info.splitlines() if re.search('Duration|Video:|Audio:', l))); fps = float(re.search(r'([\d.]+) fps', info)[1])
q = subprocess.run([FF, '-v', 'error', '-i', p, '-vf', 'scale=320:180:flags=area,format=gray', '-f', 'rawvideo', '-'], capture_output=True).stdout; g = np.frombuffer(q, np.uint8).reshape(-1, 180, 320).astype(np.float32); n = len(g); d = np.abs(np.diff(g, axis=0)).mean((1, 2)); at = lambda i: f'{i / fps:.2f}s'
print(n, 'frames; darkest average', round(float(g.mean((1, 2)).min()), 1), 'at', at(g.mean((1, 2)).argmin()))
print('black:', [at(i) for i in np.where(g.mean((1, 2)) < 5)[0]] or 'none', '| frozen:', [at(i) for i in np.where(d < .02)[0]] or 'none', '| smallest change', round(float(d.min()), 3), at(d.argmin()))
m = np.array([np.median(d[max(0, i - 6):i + 7]) for i in range(len(d))]); j = np.where(d > np.maximum(m * 2.6, 3))[0]; print('sudden jumps:', [(at(i), round(float(d[i] / m[i]), 1)) for i in j] or 'none')
b = g.reshape(n, 9, 20, 16, 20).mean((2, 4)); w = b[1:-1] - (b[:-2] + b[2:]) / 2; s = np.sign(w); alt = (s[1:-1] == -s[:-2]) & (s[1:-1] == -s[2:]); f = np.where(alt, np.minimum(np.abs(w[1:-1]), np.minimum(np.abs(w[:-2]), np.abs(w[2:]))), 0); fl = f.max((1, 2))
print('flicker (blocks that go up, down, up; levels of 255): worst', round(float(fl.max()), 2), 'at', at(fl.argmax() + 2), '| frames above 1.5:', int((fl > 1.5).sum()))
if 'Audio:' in info: e = subprocess.run([FF, '-hide_banner', '-nostats', '-i', p, '-vn', '-af', 'ebur128=peak=true', '-f', 'null', '-'], capture_output=True, text=True).stderr; print('loudness', re.findall(r'I:\s+(-?[\d.]+) LUFS', e)[-1], 'LUFS, true peak', re.findall(r'Peak:\s+(-?[\d.]+) dBFS', e)[-1], 'dBTP')
