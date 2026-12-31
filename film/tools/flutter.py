"""How choppy does each sound layer feel? Wind and paper noise that swells and drops 3 to 25 times a second is heard as buffering, even with no clicks in it. flutter.py <seconds> <wav ...>"""
import sys
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfiltfilt
L = int(sys.argv[1])
for p in sys.argv[2:]:
    sr, y = wavfile.read(p); y = (y / np.iinfo(y.dtype).max).mean(1); out = []
    for a in range(0, L, 2):
        q = y[a * sr:(a + 2) * sr]; e = np.sqrt((q[:len(q) // 240 * 240].reshape(-1, 240) ** 2).mean(1)); lvl = 20 * np.log10(e.mean() + 1e-9); m = sosfiltfilt(butter(2, [3, 25], 'band', fs=200, output='sos'), e); S = np.abs(np.fft.rfft(q * np.hanning(len(q)))) ** 2 + 1e-15; f = np.fft.rfftfreq(len(q), 1 / sr); k = (f > 150) & (f < 6000); b = [S[k][(f[k] >= c) & (f[k] < c * 1.12)] for c in 150 * 1.12 ** np.arange(32)]
        noisy = np.mean([np.exp(np.log(v).mean()) / v.mean() for v in b if len(v) > 3]); out.append(f'{a:>2}s {lvl:4.0f}dB chop {100 * m.std() / (e.mean() + 1e-9):3.0f}% hiss {100 * noisy / .56:3.0f}%')
    print(p.split('/')[-1]); print('   ' + '\n   '.join(' | '.join(out[i:i + 5]) for i in range(0, len(out), 5)))
