"""Finds sound that could be heard as crackle or buffering: how many sharp clicks there are in each second. crackle.py <wav> [wav ...]"""
import sys
import numpy as np
from scipy.io import wavfile
from scipy.ndimage import median_filter
from scipy.signal import butter, sosfilt
for p in sys.argv[1:]:
    sr, y = wavfile.read(p); y = y.astype(np.float64) / np.iinfo(y.dtype).max; y = y.mean(1) if y.ndim > 1 else y; h = sosfilt(butter(4, 3000, 'high', fs=sr, output='sos'), y)
    n = 48; e = np.sqrt((h[:len(h) // n * n].reshape(-1, n) ** 2).mean(1)); loud = np.sqrt(np.convolve((y[:len(e) * n].reshape(-1, n) ** 2).mean(1), np.ones(400) / 400, 'same')); bg = median_filter(e, 41)
    c = (e > 3.5 * bg + 1e-5) & (e > .02 * loud) & (e > 4e-4) & (e >= np.roll(e, 1)) & (e > np.roll(e, -1)); per = [int(c[i:i + 1000].sum()) for i in range(0, len(c), 1000)]; print(p.split('/')[-1], 'clicks', sum(per), '\n  each second:', per)
