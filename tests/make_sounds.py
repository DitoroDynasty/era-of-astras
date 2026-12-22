"""Synthesises every sound effect. Run: python3 tests/make_sounds.py (needs numpy)."""
import numpy as np, wave, os
SR = 32000
rng = np.random.default_rng(5)
out = os.path.join(os.path.dirname(__file__), '..', 'audio')
t = lambda d: np.arange(int(SR * d)) / SR
noise = lambda d: rng.uniform(-1, 1, int(SR * d))
def lp(x, fc):
    fc = np.broadcast_to(fc, x.shape); a = 1 - np.exp(-2 * np.pi * fc / SR); y = np.empty_like(x); s = 0.0
    for i in range(len(x)): s += a[i] * (x[i] - s); y[i] = s
    return y
hp = lambda x, fc: x - lp(x, fc)
def sweep(d, f0, f1, k=3.0, shape='sin'):
    f = f1 + (f0 - f1) * np.exp(-k * t(d) / d); p = 2 * np.pi * np.cumsum(f) / SR
    return np.sin(p) if shape == 'sin' else np.sign(np.sin(p)) * 0.6 if shape == 'sq' else 2 * ((p / (2 * np.pi)) % 1) - 1
env = lambda d, k: np.exp(-k * t(d))
def fade(x, a=0.004, r=0.02):
    n, m = int(SR * a), int(SR * r); x = x.copy(); x[:n] *= np.linspace(0, 1, n); x[-m:] *= np.linspace(1, 0, m); return x
def save(name, x, peak=0.8):
    x = np.tanh(x * 1.4); x = fade(x / (np.abs(x).max() + 1e-9) * peak)
    with wave.open(os.path.join(out, name + '.wav'), 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((x * 32767).astype('<i2').tobytes())
def metal(d, fs, k):
    return sum(np.sin(2 * np.pi * f * t(d) + i) * env(d, k * (1 + i * .35)) / (1 + i * .5) for i, f in enumerate(fs))
save('gun', lp(noise(.22), 2600) * env(.22, 26) * 1.5 + sweep(.22, 210, 50) * env(.22, 20), .6)
save('rail', hp(noise(.9), 900) * env(.9, 9) + sweep(.9, 1700, 45, 9) * env(.9, 5) * 1.2 + metal(.9, [1830, 2710], 9) * .3)
save('plasma', sweep(.5, 900, 110, 4, 'saw') * env(.5, 7) * .5 + lp(noise(.5), 1800) * env(.5, 9))
save('missile', lp(noise(.7), 900 + 2600 * env(.7, 3)) * env(.7, 5) + hp(noise(.7), 3000) * env(.7, 10) * .3, .6)
save('mortar', sweep(.6, 150, 38) * env(.6, 7) * 1.4 + lp(noise(.6), 900) * env(.6, 14) * 1.5)
save('charge', (sweep(.95, 130, 900, -2.2, 'saw') * .4 + np.sin(2 * np.pi * np.cumsum(260 + 1500 * (t(.95) / .95) ** 2) / SR)) * np.linspace(.15, 1, int(SR * .95)), .45)
save('reload', np.concatenate([metal(.13, [620, 1490, 2310], 40), np.zeros(int(SR * .1)), metal(.25, [410, 980, 1730], 24) + lp(noise(.25), 1500) * env(.25, 40)]), .55)
save('dash', lp(noise(.55), 500 + 4200 * env(.55, 6)) * env(.55, 6) * 1.5 + sweep(.55, 130, 45) * env(.55, 8))
save('vent', hp(noise(1.5), 1800) * np.minimum(1, t(1.5) * 14) * env(1.5, 2.4), .5)
save('shutdown', sweep(1.3, 520, 36, 3, 'saw') * env(1.3, 1.8) * .7 + np.sin(2 * np.pi * 52 * t(1.3)) * env(1.3, 2))
save('restart', np.sin(2 * np.pi * np.cumsum(70 + 330 * (t(.9) / .9) ** 2) / SR) * np.minimum(1, t(.9) * 4) * env(.9, 1.2) + .3 * np.pad(metal(.3, [880, 1320], 9), (int(SR * .6), 0)), .55)
save('land', sweep(.55, 95, 30) * env(.55, 8) * 1.5 + lp(noise(.55), 700) * env(.55, 13) + metal(.55, [310, 470], 14) * .3)
save('step', sweep(.32, 88, 32) * env(.32, 13) * 1.4 + lp(noise(.32), 500) * env(.32, 20) + metal(.32, [240, 530], 28) * .2, .7)
save('fall', lp(noise(1.1), 800) * env(1.1, 5) * 1.3 + sweep(1.1, 90, 25) * env(1.1, 4) * 1.5 + metal(1.1, [190, 303, 477], 6) * .4)
save('swing', lp(noise(.42), 300 + 3800 * np.exp(-((t(.42) - .17) / .07) ** 2)) * np.exp(-((t(.42) - .18) / .1) ** 2), .6)
save('clang', metal(.8, [387, 731, 1163, 1877, 2741], 8) + hp(noise(.8), 2000) * env(.8, 30))
save('hit', metal(.18, [910, 1570, 2390], 30) * .7 + lp(noise(.18), 3000) * env(.18, 45), .5)
save('break', lp(noise(1.0), 1700) * env(1.0, 6) * 1.2 + metal(1.0, [223, 419, 887, 1310], 7) + sweep(1.0, 120, 30) * env(1.0, 7))
save('boom', lp(noise(2.0), 120 + 1500 * env(2.0, 3.5)) * env(2.0, 2.3) * 2.2 + sweep(2.0, 70, 22) * env(2.0, 2.4) * 1.5, .9)
save('burst', lp(noise(.9), 200 + 2000 * env(.9, 6)) * env(.9, 5) * 1.8 + sweep(.9, 95, 28) * env(.9, 6))
r = t(1.7); f0 = 78 + 40 * np.sin(np.pi * r / 1.7) + 5 * np.sin(2 * np.pi * 9 * r)
save('roar', lp((2 * ((np.cumsum(f0) / SR) % 1) - 1) + .5 * (2 * ((np.cumsum(f0 * 1.507) / SR) % 1) - 1) + noise(1.7) * .3, 500 + 1500 * np.sin(np.pi * r / 1.7)) * np.sin(np.pi * r / 1.7) ** .7, .8)
save('sever', sweep(1.2, 1900, 70, 5) * env(1.2, 2.5) * .7 + metal(1.2, [523, 784, 1047], 2.6) * .8 + lp(noise(1.2), 1200) * env(1.2, 10))
save('click', metal(.07, [1250, 2100], 60), .3)
save('equip', metal(.3, [340, 810, 1420], 18) + lp(noise(.3), 900) * env(.3, 30), .5)
save('deny', sweep(.22, 190, 130, 3, 'sq') * env(.22, 9), .35)
save('lock', np.concatenate([metal(.07, [1760], 20), np.zeros(int(SR * .04)), metal(.12, [2350], 16)]), .3)
save('alarm', np.concatenate([np.sin(2 * np.pi * 740 * t(.11)), np.zeros(int(SR * .05)), np.sin(2 * np.pi * 740 * t(.11))]) , .3)
save('win', sum(np.pad(metal(1.6 - i * .16, [f, f * 2, f * 3], 2.2), (int(SR * i * .16), 0)) for i, f in enumerate([262, 330, 392, 523])), .55)
save('lose', sum(np.pad(metal(1.6 - i * .25, [f, f * 1.5], 2.2), (int(SR * i * .25), 0)) for i, f in enumerate([220, 185, 147])), .5)
d = 12.0; x = lp(noise(d), 260 + 160 * np.sin(2 * np.pi * t(d) / d)) * 3 + .10 * np.sin(2 * np.pi * 55 * t(d)) + .07 * np.sin(2 * np.pi * 82.5 * t(d)) * (1 + np.sin(2 * np.pi * t(d) / 4))
n = int(SR * 1.5); x[:n] = x[:n] * np.linspace(0, 1, n) + x[-n:] * np.linspace(1, 0, n); x = x[:-n]
x = x / np.abs(x).max() * .5
with wave.open(os.path.join(out, 'wind.wav'), 'wb') as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((x * 32767).astype('<i2').tobytes())
