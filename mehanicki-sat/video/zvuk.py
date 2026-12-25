"""Zvučna podloga filma, u cijelosti sintetizirana: python3 video/zvuk.py izlaz.wav
Otkucaji (5 u sekundi) prate rad mehanizma, šumovi kretanje dijelova, a udarci sjedanje posljednjih vijaka."""
import sys, wave
import numpy as np
SR, D = 48000, 41.0
n = int(SR * D); t = np.arange(n) / SR; L = np.zeros(n); R = np.zeros(n); rng = np.random.default_rng(5)
def dodaj(x, s, v=1.0, pan=0.0):
    i = int(s * SR); x = x[:max(0, n - i)]; L[i:i + len(x)] += x * v * np.sqrt((1 - pan) / 2); R[i:i + len(x)] += x * v * np.sqrt((1 + pan) / 2)
def filtar(x, a, b):  # pojasni filtar u frekvencijskoj domeni s blagim rubovima
    F = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR) + 1e-9
    return np.fft.irfft(F / (1 + (a / f) ** 4) / (1 + (f / b) ** 4), len(x))
def rampa(a, b): return np.clip((t - a) / (b - a), 0, 1) ** 2 * (3 - 2 * np.clip((t - a) / (b - a), 0, 1))
# ambijent: spori otvoreni akordi
for (a, b, tonovi) in [(0, 11.5, (55, 82.41, 110, 164.81, 246.94)), (9.5, 18.5, (65.41, 98, 130.81, 196, 293.66)), (16.5, 28.5, (43.65, 87.31, 130.81, 174.61, 261.63)), (26.5, 36.6, (49, 98, 146.83, 196, 246.94)), (35, 41, (55, 110, 164.81, 220, 329.63))]:
    env = rampa(a, a + 2.4) * (1 - rampa(b - 2.2, b)) if b < 41 else rampa(a, a + 1.2)
    for j, f in enumerate(tonovi):
        for d, p in ((-.13, 0), (.11, 1)):
            x = (np.sin(2 * np.pi * (f + d) * t + j) + .28 * np.sin(4 * np.pi * (f + d) * t + 1.3 * j) * (.6 + .4 * np.sin(t * .7 + j))) * env * .028 / (1 + j * .25)
            if p: R += x
            else: L += x
# otkucaji dok mehanizam radi; izmjenično tik i tak
def tik(f):
    m = int(.05 * SR); q = np.arange(m) / SR
    return (np.sin(2 * np.pi * f * q) * np.exp(-q * 190) + .6 * np.sin(2 * np.pi * f * 1.73 * q) * np.exp(-q * 260) + .5 * rng.standard_normal(m) * np.exp(-q * 420))
for (a, b) in [(10.5, 17.5), (35.9, 40.6)]:
    for k in range(int(a * 5), int(b * 5) + 1): dodaj(tik(3900 if k % 2 else 4500), k / 5, .15 * min(1, (k / 5 - a + .3) / .8, (b + .2 - k / 5) / .8), .12 if k % 2 else -.12)
# šumovi kretanja dijelova
def sum_(s, d, f0, f1, v, pan):
    m = int(d * SR); q = np.arange(m) / m; x = filtar(rng.standard_normal(m), f0, f1); dodaj(x / np.abs(x).max() * np.sin(np.pi * q) ** 2.2, s, v, pan)
for s0, smjer in [(1.8, -1), (17.5, 1), (27.6, -1)]:
    for i in range(9): sum_(s0 + i * .66, 1.25, 180 + 60 * i, 900 + 240 * i, .07, smjer * (.6 - i * .15))
# sjedanje dijelova i vijaka
def klik(s, f, v, pan=0):
    m = int(.16 * SR); q = np.arange(m) / SR; dodaj(sum(np.sin(2 * np.pi * f * r * q) * np.exp(-q * (50 + 22 * j)) for j, r in enumerate((1, 1.51, 2.76, 4.1))), s, v, pan)
for s0, s1, natrag in [(2.9, 8.7, 1), (28.7, 34.1, 1), (17.7, 22.4, 0)]:
    for i, s in enumerate(np.linspace(s0, s1, 13)): klik(s + rng.uniform(-.09, .09), rng.uniform(1300, 2900), .022 if natrag else .014, rng.uniform(-.5, .5))
for kraj in (10.4, 35.8):
    for i in range(6):
        for z in range(5): klik(kraj - 1.35 + i * .19 + z * .045, 3300 + 140 * z, .011, -.4 + i * .16)
    q = np.arange(int(2.6 * SR)) / SR  # dubok udarac i svjetlucavi rep uz bljesak
    dodaj(np.sin(2 * np.pi * (46 * q + 9 * (1 - np.exp(-q * 11)))) * np.exp(-q * 2.6) * np.minimum(1, q * 300), kraj, .34)
    for j, f in enumerate((880, 1318.5, 1760, 2637)): dodaj(np.sin(2 * np.pi * f * q + j) * np.exp(-q * (1.7 + j * .5)) * np.minimum(1, q * 60), kraj, .035 / (1 + j * .4), (-1) ** j * .5)
    m = int(1.5 * SR); u = filtar(rng.standard_normal(m), 400, 5000) * (np.arange(m) / m) ** 3; dodaj(u / np.abs(u).max(), kraj - 1.5, .06)
# odjek
ir = rng.standard_normal((2, int(2.2 * SR))) * np.exp(-np.arange(int(2.2 * SR)) / SR * 2.9); Z = 2 ** int(np.ceil(np.log2(n + ir.shape[1])))
suh = [L, R]; mix = []
for c in range(2):
    h = filtar(ir[c], 250, 6000); w = np.fft.irfft(np.fft.rfft(suh[c], Z) * np.fft.rfft(h / np.sqrt((h ** 2).sum()), Z), Z)[:n]; mix.append(suh[c] + .22 * w)
y = np.stack(mix, 1) * (rampa(0, .5) * (1 - rampa(D - 1.3, D - .05)))[:, None]; y = np.tanh(y / np.abs(y).max() * 1.15) * .82
with wave.open(sys.argv[1], 'wb') as w: w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes((y * 32767).astype('<i2').tobytes())
