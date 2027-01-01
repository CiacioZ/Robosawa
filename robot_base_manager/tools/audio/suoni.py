#!/usr/bin/env python3
"""suoni.py - Gli effetti sonori di Robosawa, fatti di onde e rumore come nei telefilm di robot degli anni '70:
sintetizzatori che scivolano, eco a nastro, lamiere. Ci sono anche le voci inventate via radio.
   python3 suoni.py uscita/ [nomi...]"""
import os, sys
import numpy as np, numba
from scipy.signal import butter, sosfilt, fftconvolve
import soundfile as sf
SR = 44100; TAU = 2 * np.pi; F = {}
def fx(loud=-18.0, var=1, stereo=False):
    def d(f):
        for i in range(var): F[f.__name__ + (f"_{i + 1}" if var > 1 else "")] = (f, i, loud)
        return f
    return d
def T(s): return np.arange(int(s * SR)) / SR
def R(seed): return np.random.default_rng(seed)
def noise(s, seed=0): return R(seed).uniform(-1, 1, int(s * SR))
def bp(x, lo=None, hi=None, o=2):
    if lo: x = sosfilt(butter(o, lo, "hp", fs=SR, output="sos"), x)
    if hi: x = sosfilt(butter(o, min(hi, 21000), "lp", fs=SR, output="sos"), x)
    return x
def curve(s, *pts, log=True):
    """curva per punti (istante, valore)"""
    t = T(s); a = np.array(pts, float); return np.exp(np.interp(t, a[:, 0], np.log(a[:, 1]))) if log else np.interp(t, a[:, 0], a[:, 1])
def osc(f, kind="sin", pw=0.5):
    p = np.cumsum(f) / SR
    if kind == "sin": return np.sin(TAU * p)
    q = p % 1
    if kind == "saw": return 2 * q - 1
    if kind == "tri": return 4 * np.abs(q - 0.5) - 1
    return np.where(q < pw, 1.0, -1.0)
def env(s, a=0.005, d=0.2, k=1.0): t = T(s); return np.minimum(1, t / max(a, 1e-4)) * np.exp(-np.maximum(0, t - a) / d * k)
def fade(x, a=0.003, r=0.02): n, m = int(a * SR), int(r * SR); x = x.copy(); x[:n] *= np.linspace(0, 1, n); x[-m:] *= np.linspace(1, 0, m); return x
def mix(s, *parts):
    """somma di (istante, suono, volume)"""
    o = np.zeros(int(s * SR))
    for t, x, g in parts: i = int(t * SR); n = min(len(x), len(o) - i); o[i:i + n] += x[:n] * g if n > 0 else 0
    return o
@numba.njit(cache=True)
def _svf(x, f, q, mode):
    lo = bd = 0.0; o = np.empty_like(x)
    for i in range(len(x)):
        g = np.tan(np.pi * min(f[i], 18000.0) / 44100.0); k = 1.0 / q[i]; a1 = 1.0 / (1.0 + g * (g + k)); v3 = x[i] - lo; v1 = a1 * bd + g * a1 * v3; v2 = lo + g * v1; bd = 2 * v1 - bd; lo = 2 * v2 - lo; o[i] = v2 if mode == 0 else v1 if mode == 1 else x[i] - k * v1 - v2
    return o
def svf(x, f, q=2.0, mode="lp"): n = len(x); return _svf(x.astype(float), np.broadcast_to(np.asarray(f, float), n).copy(), np.broadcast_to(np.asarray(q, float), n).copy(), ("lp", "bp", "hp").index(mode))
def ir(sec, seed=1, lo=200, hi=7000): n = int(sec * SR); h = R(seed).normal(size=n) * np.exp(-np.arange(n) / SR * 6.9 / sec); h = bp(h, lo, hi); return h / np.sqrt((h ** 2).sum())
def room(x, sec=0.6, wet=0.25, tail=None): h = ir(sec); y = fftconvolve(np.concatenate([x, np.zeros(int((tail if tail is not None else sec * 0.7) * SR))]), h)[: len(x) + int((tail if tail is not None else sec * 0.7) * SR)]; y *= wet; y[:len(x)] += x; return y
def tape(x, dt=0.11, fb=0.35, n=4): o = np.concatenate([x, np.zeros(int(dt * n * SR))]); [o.__iadd__(np.concatenate([np.zeros(int(dt * k * SR)), bp(x, 200, 5000 / k) * fb ** k, np.zeros(len(o) - len(x) - int(dt * k * SR))])) for k in range(1, n + 1)]; return o
sat = lambda x, g=2.0: np.tanh(x * g) / np.tanh(g)
def metal(s, base, seed=0, d=0.35, bright=1.0, n=9):
    """lamiera percossa: parziali storte che si spengono"""
    r = R(seed); t = T(s); o = np.zeros(len(t)); ratios = [1, 1.51, 1.98, 2.44, 3.01, 3.86, 4.7, 5.77, 6.9, 8.2, 9.9]
    for i in range(n): f = base * ratios[i] * (1 + r.normal() * 0.012); o += np.sin(TAU * f * t + r.uniform(0, 6)) * np.exp(-t / (d / (1 + i * 0.35))) * bright ** i / (1 + i * 0.45)
    return o * np.minimum(1, t / 0.001) * 0.4
def thud(s, f0=120, f1=38, d=0.16): return osc(f1 + (f0 - f1) * np.exp(-T(s) / 0.035)) * env(s, 0.002, d)
def boom(s, seed=0, size=1.0):
    """esplosione: botto, fragore che si chiude, detriti"""
    n = noise(s, seed); k = size ** 0.5; body = svf(n, curve(s, (0, 7500 / k), (0.08, 3600 / k), (s * 0.45, 1000 / k), (s, 260)), 0.8) * env(s, 0.004, s * 0.26); body = body + 0.7 * svf(n, curve(s, (0, 1500 / k), (s, 380)), 1.2, "bp") * env(s, 0.004, s * 0.3); low = osc(curve(s, (0, 130 / size), (0.12, 52), (s, 30))) * env(s, 0.003, s * 0.2); r = R(seed + 9); deb = np.zeros(int(s * SR))
    for _ in range(int(16 * size)): t0 = r.uniform(0.06, s * 0.7); c = bp(noise(0.03, int(r.integers(1e6))), 1500, 7000) * env(0.03, 0.001, 0.008); i = int(t0 * SR); m = min(len(c), len(deb) - i); deb[i:i + m] += c[:m] * np.exp(-t0 * 3 / s) * r.uniform(0.2, 0.7)
    return sat(body * 1.7 + low * 0.85 + deb * 0.6, 1.9)
def rocket(s, seed=0, lo=300, hi=2400): n = noise(s, seed); return svf(n, curve(s, (0, lo), (s * 0.25, hi), (s, lo * 1.4)), 1.1) * (0.8 + 0.2 * np.sin(TAU * 31 * T(s))) + 0.35 * osc(curve(s, (0, 55), (s, 75)), "saw") * 0.5
def swish(s, f0, f1, f2, seed=0, q=2.5): return svf(noise(s, seed), curve(s, (0, f0), (s * 0.45, f1), (s, f2)), q, "bp") * np.sin(np.pi * np.linspace(0, 1, int(s * SR))) ** 1.4
def blip(f, s=0.08, kind="tri", d=0.04, cut=5000): return bp(osc(np.full(int(s * SR), f), kind), None, cut) * env(s, 0.003, d)

# ---------------------------------------------------------------- interfaccia
@fx(-27)
def tocco(i): return fade(mix(0.06, (0, osc(curve(0.05, (0, 1500), (0.05, 850))) * env(0.05, 0.001, 0.012), 0.8), (0, bp(noise(0.02, 1), 2500) * env(0.02, 0.0005, 0.004), 0.25)))
@fx(-26)
def scatto(i): return mix(0.12, (0, metal(0.05, 900, 3, 0.02), 0.6), (0.05, metal(0.06, 1300, 4, 0.02), 0.8))
@fx(-26)
def apri(i): return room(mix(0.26, (0, swish(0.22, 500, 2600, 3800, 2), 0.7), (0.02, blip(587), 0.35), (0.09, blip(880, 0.12, d=0.05), 0.4)), 0.3, 0.15)
@fx(-27)
def chiudi(i): return room(mix(0.24, (0, swish(0.2, 3200, 1500, 400, 3), 0.7), (0.02, blip(784), 0.3), (0.08, blip(523, 0.1), 0.35)), 0.3, 0.15)
@fx(-24)
def conferma(i): return tape(mix(0.34, (0, blip(659, 0.12, "sq", 0.06, 3200), 0.5), (0.09, blip(988, 0.24, "sq", 0.11, 3600), 0.6)), 0.09, 0.25, 3)
@fx(-23)
def errore(i): b = lambda: svf(osc(np.full(int(0.11 * SR), 138.0), "sq") + osc(np.full(int(0.11 * SR), 146.0), "sq"), 900, 1.2) * env(0.11, 0.004, 0.2); return fade(mix(0.32, (0, b(), 0.6), (0.15, b(), 0.6)))
@fx(-26)
def seleziona(i): return room(mix(0.2, (0, blip(740, 0.07), 0.5), (0.045, blip(1109, 0.13, d=0.05), 0.55)), 0.25, 0.12)
# ---------------------------------------------------------------- base
@fx(-20)
def costruisci(i):
    p = [(t, metal(0.4, 420 + 30 * k, k, 0.11, 0.9), 0.7) for k, t in enumerate((0.0, 0.24, 0.48))] + [(t, thud(0.2, 160, 60, 0.06), 0.7) for t in (0.0, 0.24, 0.48)]; dr = svf(osc(curve(0.42, (0, 90), (0.1, 210), (0.42, 180)), "saw") * 0.7 + noise(0.42, 4) * 0.4, 2600, 1.4) * np.minimum(1, np.minimum(T(0.42) / 0.05, (0.42 - T(0.42)) / 0.05))
    return room(mix(1.7, *p, (0.7, dr, 0.42), (1.14, metal(0.5, 210, 9, 0.2), 1.0), (1.14, thud(0.4, 130, 45, 0.12), 1.0)), 0.7, 0.22)
@fx(-20)
def demolisci(i): return room(mix(1.9, (0, boom(1.7, 21, 1.5), 1.0), (0.1, metal(0.7, 180, 5, 0.25), 0.4), (0.45, metal(0.5, 260, 6, 0.2), 0.3), (0.8, boom(0.9, 23, 0.9), 0.4)), 0.8, 0.2)
@fx(-23)
def assegna(i): st = lambda k: bp(noise(0.06, k), 300, 2600) * env(0.06, 0.002, 0.014) + thud(0.06, 150, 90, 0.02); return room(mix(0.55, (0, st(1), 0.6), (0.17, st(2), 0.6), (0.33, blip(784, 0.08), 0.4), (0.40, blip(1047, 0.14), 0.45)), 0.35, 0.18)
@fx(-19)
def corrente_giu(i): s = 1.5; f = curve(s, (0, 240), (0.25, 200), (s, 22)); return fade(room(mix(s + 0.1, (0, svf(osc(f, "saw") + osc(f * 2.01, "sq") * 0.4, curve(s, (0, 2600), (s, 90)), 1.5) * np.linspace(1, 0.1, len(f)), 0.8), (0, metal(0.3, 150, 7, 0.08), 0.8), (0.05, bp(noise(0.2, 3), 2500) * env(0.2, 0.001, 0.03), 0.6)), 0.6, 0.2))
@fx(-21)
def corrente_su(i): s = 1.1; f = curve(s, (0, 45), (0.7, 200), (s, 220)); return fade(room(mix(s + 0.1, (0, metal(0.2, 260, 8, 0.05), 0.7), (0.12, metal(0.2, 320, 9, 0.05), 0.7), (0, svf(osc(f, "saw") + osc(f * 1.005, "saw") * 0.6, curve(s, (0, 120), (0.8, 2400), (s, 1500)), 1.6) * np.minimum(1, T(s) / 0.3) * np.minimum(1, (s - T(s)) / 0.35), 0.6), (0.75, blip(880, 0.25, d=0.1), 0.25)), 0.5, 0.2), r=0.2)
@fx(-18)
def danno(i): return room(mix(1.5, (0, boom(1.3, 31, 1.2), 1.0), (0.02, metal(0.8, 130, 11, 0.3), 0.6), (0.3, bp(noise(0.5, 8), 3000) * env(0.5, 0.001, 0.08) * (R(3).random(int(0.5 * SR)) > 0.6), 0.35)), 0.7, 0.2)
@fx(-15.5)
def sirena(i):
    s = 1.9; f = curve(s, (0, 340), (0.55, 760), (1.35, 760), (s, 330)); x = osc(f, "saw") * 0.6 + osc(f * 1.503, "sq", 0.4) * 0.35 + osc(f * 0.5, "sq") * 0.3; x = svf(sat(x, 1.8), 2700, 1.0) * np.minimum(1, np.minimum(T(s) / 0.06, (s - T(s)) / 0.12)); return room(tape(np.concatenate([x, x]), 0.17, 0.22, 2), 1.1, 0.3)
@fx(-21)
def conto(i): return room(mix(0.25, (0, blip(988, 0.13, "sq", 0.09, 3000), 0.7), (0, blip(1976, 0.09, d=0.05), 0.25)), 0.4, 0.2)
@fx(-15)
def lancio(i):
    s = 4.2; hy = svf(noise(0.9, 5), curve(0.9, (0, 900), (0.9, 3000)), 2.0, "bp") * np.sin(np.pi * np.linspace(0, 1, int(0.9 * SR))); up = osc(curve(2.4, (0, 90), (2.4, 900)), "saw"); up = svf(up, curve(2.4, (0, 300), (2.4, 3200)), 2.0) * np.linspace(0.2, 1, len(up)) ** 1.5
    r = rocket(3.0, 6, 260, 3600) * np.minimum(1, (3.0 - T(3.0)) / 1.7) ** 1.3; return room(mix(s, (0, metal(0.8, 110, 3, 0.35), 0.9), (0.05, hy, 0.5), (0.45, metal(0.6, 160, 4, 0.25), 0.7), (0.35, up * np.minimum(1, (2.4 - T(2.4)) / 0.5), 0.22), (1.0, boom(1.4, 41, 1.6), 0.9), (1.05, r, 1.0)), 1.2, 0.25)
@fx(-23)
def telescrivente(i): r = R(12); return room(mix(1.25, *[(t, bp(noise(0.025, k), 900, 5000) * env(0.025, 0.001, 0.006) + metal(0.025, 1500, k, 0.008) * 0.5, r.uniform(0.4, 0.7)) for k, t in enumerate(np.cumsum(r.choice([0.045, 0.06, 0.06, 0.11], 14)))], (0.98, metal(0.27, 1568, 3, 0.2, 0.5, 4), 0.7)), 0.4, 0.15)
@fx(-17)
def trivella(i):
    s = 3.0; g = curve(s, (0, 34), (0.7, 58), (2.3, 62), (s, 30)); x = osc(g, "saw") * 0.7 + osc(g * 2.03, "sq", 0.4) * 0.35; gr = svf(noise(s, 71), curve(s, (0, 300), (0.8, 1300), (2.2, 1500), (s, 260)), 1.6, "bp") * (0.55 + 0.45 * np.sign(np.sin(TAU * np.cumsum(g) / SR * 0.5)))
    e = np.minimum(1, np.minimum(T(s) / 0.5, (s - T(s)) / 0.7)); return room(mix(s + 0.1, (0, svf(sat(x, 1.6), 900, 1.0) * e, 0.8), (0, gr * e, 0.8), (0, metal(2.8, 95, 13, 1.4) * e[: int(2.8 * SR)], 0.3)), 0.9, 0.25)
@fx(-21, 2)
def pistola(i): s = 0.22; f = curve(s, (0, 1500 + 220 * i), (0.03, 620), (s, 130)); return room(mix(0.26, (0, osc(f, "tri") * env(s, 0.001, 0.045), 0.6), (0, bp(noise(0.12, 80 + i), 900, 6500) * env(0.12, 0.0005, 0.018), 0.9), (0, thud(0.14, 190, 70, 0.04), 0.7)), 0.35, 0.18)
@fx(-19)
def porta_blindata(i): s = 0.5; hy = svf(noise(s, 9), curve(s, (0, 2600), (s, 700)), 1.4, "bp") * np.minimum(1, (s - T(s)) / 0.1); return room(mix(1.2, (0, hy, 0.45), (0.42, thud(0.5, 120, 42, 0.16), 1.0), (0.42, metal(0.7, 105, 15, 0.28), 0.7), (0.62, metal(0.25, 420, 16, 0.05), 0.35)), 0.7, 0.22)
@fx(-22)
def scava(i): return room(mix(0.7, *[(0.1 * k + 0.02 * (k % 2), svf(noise(0.12, k), 1300, 1.2) * env(0.12, 0.002, 0.035) + thud(0.12, 110, 60, 0.03), 0.8) for k in range(5)]), 0.5, 0.18)
# ---------------------------------------------------------------- l'assalto finale: il varco e la macchina
@fx(-17)
def macchina_carica(i): s = 1.45; t = T(s); f = curve(s, (0, 48), (s, 620)); hum = svf(osc(f, "saw") + osc(f * 1.007, "saw"), curve(s, (0, 260), (s, 4200)), 3.0) * np.minimum(1, t / 0.2) * (0.7 + 0.3 * np.sin(np.cumsum(curve(s, (0, 7), (s, 34))) / SR * TAU)); return fade(room(mix(s + 0.1, (0, hum, 0.6), (0, clang(61, 0.8), 0.8), (0.32, metal(0.4, 210, 62, 0.1), 0.6), (0.56, metal(0.4, 260, 63, 0.1), 0.6), (0.5, bp(noise(0.95, 7), 2500, 9000) * np.linspace(0, 1, int(0.95 * SR)) ** 2, 0.5)), 0.6, 0.2), 0.002, 0.03)
@fx(-15)
def macchina_spara(i): return room(mix(2.0, (0, thud(1.2, 190, 28, 0.34), 1.3), (0, boom(1.6, 91, 1.4), 0.8), (0.02, metal(1.2, 120, 64, 0.36), 0.5), (0.05, swish(1.4, 260, 3800, 900, 65, 1.6), 1.1), (0.05, osc(curve(1.3, (0, 160), (1.3, 1250))) * env(1.3, 0.05, 0.6), 0.3)), 1.1, 0.28)
@fx(-13)
def macchina_testata(i): return room(mix(4.4, (0, bp(noise(0.12, 5), 1200, 11000) * env(0.12, 0.0004, 0.02), 1.0), (0.02, boom(4.2, 101, 3.4), 1.2), (0.2, boom(3.0, 102, 2.2), 0.7), (0.62, boom(2.6, 103, 2.0), 0.55), (0, thud(3.2, 86, 21, 1.0), 1.3), (0.4, bp(noise(3.6, 104), 30, 180) * env(3.6, 0.5, 1.3), 1.4)), 2.2, 0.32)
@fx(-17)
def macchina_mente(i):
    s = 3.0; t = T(s); o = np.zeros(len(t))
    for k, (f, g) in enumerate(((220, 1), (277.2, 0.8), (329.6, 0.8), (415.3, 0.7), (554.4, 0.45), (831, 0.25))): w = 1 + 0.018 * np.sin(TAU * (4.1 + 0.37 * k) * t + k); o += osc(f * w * np.exp(np.interp(t, [0, 0.5, s], [-0.5, 0, 0.06])) * (1 + 0.004 * k), "tri") * g
    a = np.minimum(1, t / 0.35) * np.exp(-np.maximum(0, t - 1.2) / 0.7); return room(tape(mix(s, (0, svf(o * a, curve(s, (0, 700), (0.6, 3000), (s, 900)), 1.6), 0.4), (0, thud(0.8, 120, 40, 0.2), 0.7), *[(0.3 + 0.13 * k, blip(f, 0.5, "sin", 0.22, 9000), 0.35) for k, f in enumerate((1661, 1975, 2489, 1864, 2217))]), 0.19, 0.4, 3), 1.6, 0.35)
@fx(-17)
def macchina_radici(i):
    r = R(33); s = 2.7; crk = np.zeros(int(s * SR))
    for k in range(26): t0 = r.uniform(0, 1.5); d = r.uniform(0.05, 0.16); c = svf(osc(curve(d, (0, r.uniform(90, 260)), (d, r.uniform(60, 420))), "saw"), r.uniform(500, 1500), 3.0) * env(d, 0.004, d * 0.4); j = int(t0 * SR); crk[j:j + len(c)] += c * r.uniform(0.3, 0.9)
    bub = [(0.1 + 0.09 * k, osc(curve(0.09, (0, 220 + 40 * (k % 5)), (0.09, 640 + 90 * (k % 7)))) * env(0.09, 0.01, 0.03), 0.4) for k in range(14)]
    return room(mix(s, (0, thud(0.8, 130, 36, 0.22), 1.0), (0, crk, 0.6), *bub, *[(0.55 + 0.12 * k, osc(np.full(int(1.1 * SR), f), "tri") * env(1.1, 0.03, 0.34), 0.3) for k, f in enumerate((293.7, 370, 440, 587.3, 740, 880))]), 1.1, 0.28)
@fx(-15)
def macchina_luce(i): s = 2.8; t = T(s); f = curve(s, (0, 320), (0.16, 1320), (s, 1240)); x = osc(f * (1 + 0.02 * np.sin(TAU * 43 * t)), "saw") * 0.5 + osc(f * 1.5, "saw") * 0.3 + noise(s, 66) * 0.25; e = np.minimum(1, t / 0.02) * np.exp(-np.maximum(0, t - 0.7) / 0.55); return room(mix(3.2, (0, svf(x * e, curve(s, (0, 1500), (0.2, 8200), (s, 1800)), 1.3), 0.8), (0, boom(1.6, 111, 1.5), 0.6), (0, thud(1.0, 160, 34, 0.3), 0.8), *[(0.08 * k, osc(np.full(int(2.0 * SR), g)) * env(2.0, 0.05, 0.7), 0.22) for k, g in enumerate((1174.7, 1480, 1760, 2349.3))]), 1.5, 0.3)
@fx(-16)
def macchina_portale(i): s = 2.2; t = T(s); f = curve(s, (0, 1500), (0.5, 180), (1.1, 760), (s, 420)); x = osc(f) * np.sin(TAU * np.cumsum(curve(s, (0, 90), (s, 23))) / SR) + 0.5 * osc(f * 2.01, "tri"); return room(tape(mix(s, (0, x * env(s, 0.03, 0.8), 0.7), (0, swish(1.5, 4200, 700, 5200, 67, 3.0), 0.9), (0.1, thud(0.9, 110, 34, 0.3), 0.9), (0.55, metal(1.2, 820, 68, 0.5, 0.9), 0.3)), 0.13, 0.45, 5), 1.2, 0.32)
@fx(-16)
def macchina_scudo(i): s = 2.2; t = T(s); f = curve(s, (0, 70), (0.5, 330), (s, 300)); x = svf(osc(f, "saw") + osc(f * 1.5, "saw") * 0.6 + osc(f * 0.5, "sq") * 0.4, curve(s, (0, 300), (0.55, 3400), (s, 900)), 3.2) * np.minimum(1, t / 0.12) * np.exp(-np.maximum(0, t - 0.9) / 0.6) * (0.8 + 0.2 * np.sin(TAU * 13 * t)); return room(mix(2.6, (0, x, 0.6), (0, thud(1.0, 150, 36, 0.3), 1.0), (0.48, clang(69, 1.2), 0.6), (0.5, metal(1.8, 660, 70, 0.8, 0.95), 0.25)), 1.3, 0.3)
@fx(-15)
def varco(i): s = 4.6; t = T(s); f = curve(s, (0, 40), (2.2, 210), (2.35, 900), (s, 70)); x = svf(osc(f, "saw") + osc(f * 1.01, "saw") + noise(s, 71) * 1.4, curve(s, (0, 180), (2.2, 5200), (3.0, 1600), (s, 200)), 1.8) * np.interp(t, [0, 2.1, 2.35, s], [0.05, 1, 0.9, 0]); return room(mix(5.0, (0, x, 0.7), (2.2, boom(2.2, 121, 2.2), 0.9), (2.2, thud(2.0, 110, 24, 0.7), 1.2), (2.35, tape(swish(1.0, 6000, 1800, 300, 72, 2.0), 0.17, 0.5, 4), 0.7)), 1.8, 0.35)
# ---------------------------------------------------------------- Sortita
@fx(-23, 3)
def laser(i): s = 0.17; f = curve(s, (0, 2300 + 260 * i), (0.05, 1050), (s, 210)); return fade(tape((osc(f, "sq", 0.35) * 0.5 + osc(f * 1.5, "saw") * 0.25) * env(s, 0.001, 0.07), 0.055, 0.28, 2))
@fx(-24, 2)
def laser_nemico(i): s = 0.26; t = T(s); f = curve(s, (0, 420), (0.1, 980 + 180 * i), (s, 260)) * (1 + 0.16 * np.sin(TAU * 48 * t)); return fade(svf(osc(f, "sq", 0.5), 3200, 1.8) * env(s, 0.004, 0.11))
@fx(-22, 3)
def esplosione(i): return room(boom(0.75 + 0.12 * i, 50 + i, 0.75 + 0.1 * i), 0.5, 0.18)
@fx(-15)
def esplosione_grande(i): return room(mix(2.6, (0, boom(2.4, 61, 1.9), 1.0), (0.13, boom(1.4, 62, 1.1), 0.6), (0.34, boom(1.7, 63, 1.4), 0.6)), 1.2, 0.28)
@fx(-20)
def sbarramento(i): return room(mix(1.35, *[(0.075 * k, swish(0.5, 500, 2600 + 200 * k, 700, 70 + k, 1.6) + thud(0.5, 200, 70, 0.05) * 0.7, 0.55) for k in range(7)]), 0.6, 0.2)
@fx(-20)
def scudo_su(i): s = 0.85; t = T(s); f = curve(s, (0, 180), (0.3, 720), (s, 660)); return room((svf(osc(f, "saw") + osc(f * 1.007, "saw") + osc(f * 1.5, "tri"), curve(s, (0, 500), (0.35, 4200), (s, 900)), 3.0)) * env(s, 0.06, 0.4) * (0.75 + 0.25 * np.sin(TAU * 13 * t)), 0.8, 0.3)
@fx(-22, 2)
def scudo_colpo(i): s = 0.35; return room(svf(osc(curve(s, (0, 1500 + 300 * i), (s, 480)), "tri") * 0.7 + noise(s, i) * 0.3, curve(s, (0, 5000), (s, 900)), 4.0) * env(s, 0.001, 0.09), 0.6, 0.3)
@fx(-18)
def abbattuta(i): s = 1.5; w = osc(curve(s, (0, 1250), (s, 190)) * (1 + 0.05 * np.sin(TAU * 9 * T(s))), "saw"); return room(mix(2.5, (0, svf(w, 2200, 1.4) * np.minimum(1, (s - T(s)) / 0.2) * 0.8, 0.45), (0, rocket(s, 8, 300, 1500), 0.3), (1.35, boom(1.1, 66, 1.2), 1.0)), 0.8, 0.22)
@fx(-22)
def assetto(i): return room(mix(0.4, (0, scatto(0), 0.8), (0.07, swish(0.28, 400, 1700, 2600, 9, 2), 0.5), (0.1, blip(392, 0.2, "sq", 0.08, 2200), 0.3)), 0.4, 0.18)
@fx(-17)
def arrivo_alieno(i): s = 2.4; t = T(s); f = curve(s, (0, 62), (1.2, 88), (s, 58)); x = osc(f * (1 + 0.02 * np.sin(TAU * 5.5 * t)), "saw") + osc(f * 1.414, "saw") * 0.7 + osc(f * 4.03 * (1 + 0.05 * np.sin(TAU * 7 * t)), "tri") * 0.35; return room(sat(svf(x, curve(s, (0, 200), (1.1, 1500), (s, 220)), 3.0), 1.2) * np.sin(np.pi * np.linspace(0, 1, len(t))) ** 0.7, 1.4, 0.35)
# ---------------------------------------------------------------- Aggancio
def clang(k, big=1.0): return mix(1.3 * big, (0, metal(1.2 * big, 150 / big, k, 0.34 * big), 1.0), (0, thud(0.6, 170, 42, 0.14 * big), 1.0), (0, bp(noise(0.05, k), 1800) * env(0.05, 0.0005, 0.01), 0.5), (0.09, metal(0.4, 420, k + 1, 0.08), 0.45))
@fx(-18, 2)
def aggancio_ok(i): return room(clang(20 + i, 0.9 + 0.1 * i), 0.8, 0.25)
@fx(-17)
def aggancio_perfetto(i): return room(mix(1.7, (0, clang(24, 1.1), 1.0), *[(0.06 + 0.055 * k, metal(0.9, f, k, 0.28, 0.45, 4), 0.28) for k, f in enumerate((1047, 1319, 1568, 2093, 2637))]), 1.0, 0.3)
@fx(-19)
def aggancio_errore(i): return room(mix(1.0, (0, metal(0.5, 95, 31, 0.12), 0.9), (0, svf(osc(np.full(int(0.4 * SR), 98.0), "sq") + osc(np.full(int(0.4 * SR), 104.0), "saw"), 1000, 1.5) * env(0.4, 0.004, 0.18), 0.6), (0.05, bp(noise(0.45, 5), 2800) * env(0.45, 0.001, 0.09) * (R(8).random(int(0.45 * SR)) > 0.5), 0.45)), 0.5, 0.18)
@fx(-21)
def pezzo_in_volo(i): return room(mix(1.2, (0, swish(1.1, 250, 1900, 380, 12, 1.5), 1.0), (0, rocket(1.1, 13, 200, 1100) * np.sin(np.pi * np.linspace(0, 1, int(1.1 * SR))), 0.5)), 0.7, 0.2)
@fx(-14.5)
def unione(i): return room(mix(3.2, (0, clang(40, 1.7), 1.0), (0.32, clang(41, 1.4), 0.8), (0.32, boom(2.0, 77, 1.5), 0.5), *[(0.5 + 0.07 * k, metal(1.6, f, k, 0.55, 0.5, 4), 0.25) for k, f in enumerate((587, 880, 1175, 1760, 2349))]), 1.6, 0.35)
# ---------------------------------------------------------------- Boss
@fx(-19, 2)
def passo_gigante(i): return room(mix(0.9, (0, thud(0.8, 95 - 8 * i, 30, 0.2), 1.2), (0, boom(0.7, 80 + i, 1.6), 0.45), (0.03, metal(0.5, 105, i, 0.14), 0.25)), 0.8, 0.25)
@fx(-16, 3)
def pugno(i): return room(mix(1.2, (0, thud(0.7, 210, 40, 0.15), 1.1), (0, metal(1.0, 135 + 25 * i, 84 + i, 0.28), 1.0), (0, svf(noise(0.25, i), curve(0.25, (0, 2600), (0.25, 500)), 1.2) * env(0.25, 0.001, 0.05), 0.9), (0, boom(0.8, 87 + i, 1.1), 0.9)), 0.7, 0.22)
@fx(-17)
def pugno_razzo(i): return room(mix(1.7, (0, metal(0.4, 240, 2, 0.1), 0.8), (0.05, thud(0.4, 230, 60, 0.1), 1.0), (0.05, rocket(1.5, 91, 500, 4200) * np.exp(-T(1.5) * 1.5), 1.2), (0.05, osc(curve(1.4, (0, 900), (1.4, 260)), "saw") * np.exp(-T(1.4) * 2.4) * 0.5, 0.3)), 0.8, 0.22)
@fx(-17)
def raggio(i): s = 1.5; t = T(s); f = curve(s, (0, 260), (0.12, 780), (s, 640)); x = osc(f * (1 + 0.03 * np.sin(TAU * 37 * t)), "saw") + osc(f * 2.02, "sq") * 0.5 + osc(f * 0.5, "saw") * 0.8; return room(tape(svf(sat(x, 1.4), curve(s, (0, 700), (0.15, 5200), (s, 1300)), 2.2) * np.minimum(1, np.minimum(t / 0.03, (s - t) / 0.4)), 0.08, 0.25, 2), 0.9, 0.25)
@fx(-20)
def carica(i): s = 1.5; t = T(s); f = curve(s, (0, 70), (s, 520)); trem = 0.6 + 0.4 * np.sin(np.cumsum(curve(s, (0, 6), (s, 34))) / SR * TAU); return fade(room(svf(osc(f, "saw") + osc(f * 1.01, "saw") + noise(s, 5) * 0.25, curve(s, (0, 250), (s, 5200)), 2.6) * trem * np.linspace(0.15, 1, len(t)) ** 1.2, 0.7, 0.22), r=0.15)
@fx(-21)
def schivata(i): return room(mix(0.65, (0, swish(0.5, 350, 2400, 600, 14, 1.8), 1.0), (0.1, swish(0.45, 700, 3400, 900, 15, 2.5), 0.5)), 0.5, 0.18)
@fx(-17.5)
def parata(i): return room(mix(1.4, (0, metal(1.3, 310, 95, 0.4, 0.85), 1.0), (0, thud(0.4, 180, 60, 0.1), 0.8), (0, bp(noise(0.08, 2), 3000) * env(0.08, 0.0005, 0.015), 0.5), (0.02, svf(osc(curve(0.7, (0, 1300), (0.7, 420)), "tri"), 3000, 3) * env(0.7, 0.002, 0.2), 0.4)), 0.9, 0.28)
@fx(-20)
def guasto(i): r = R(16); return room(mix(1.2, *[(t, bp(noise(0.09, k), 1800, 9000) * env(0.09, 0.0008, 0.02) + osc(curve(0.09, (0, 2200), (0.09, 300)), "sq") * env(0.09, 0.001, 0.02) * 0.4, r.uniform(0.4, 1)) for k, t in enumerate(np.sort(r.uniform(0, 0.9, 9)))], (0, svf(osc(np.full(int(1.0 * SR), 60.0), "saw"), 800, 2) * (R(4).random(int(1.0 * SR) // 900 + 1).repeat(900)[:int(1.0 * SR)] > 0.45), 0.35)), 0.5, 0.15)
@fx(-21)
def ripara(i): return room(mix(1.2, *[(0.07 * k, metal(0.06, 1100 + 60 * k, k, 0.015), 0.6) for k in range(7)], (0.55, metal(0.4, 480, 5, 0.1), 0.8), (0.72, metal(0.4, 520, 6, 0.1), 0.8), (0.85, blip(1047, 0.25, d=0.1), 0.35)), 0.5, 0.18)
@fx(-22)
def mira_ok(i): return room(mix(0.4, (0, blip(1319, 0.08, "sq", 0.05, 4500), 0.6), (0.06, blip(1976, 0.26, "sq", 0.1, 5000), 0.6)), 0.4, 0.2)
@fx(-23)
def mira_no(i): return fade(svf(osc(curve(0.28, (0, 300), (0.28, 170)), "sq"), 1100, 1.4) * env(0.28, 0.004, 0.14))
@fx(-15)
def lama(i): return room(mix(1.9, (0, swish(0.5, 600, 5200, 7500, 18, 3.0), 0.8), (0.28, metal(1.6, 1650, 3, 0.6, 0.8), 0.7), (0.28, metal(1.6, 2470, 4, 0.5, 0.8), 0.4), (0.2, carica(0)[:int(1.2 * SR)], 0.6)), 1.2, 0.3)
@fx(-13)
def colpo_finale(i): return room(mix(4.2, (0, swish(0.35, 900, 6500, 1200, 19, 2), 0.9), (0.18, metal(1.4, 900, 7, 0.5), 0.5), (0.55, boom(3.2, 101, 2.4), 1.2), (0.75, boom(2.2, 102, 1.6), 0.7), (1.15, boom(2.4, 103, 1.9), 0.7), (1.8, boom(2.0, 104, 1.5), 0.5), (0.55, osc(curve(3.0, (0, 95), (3.0, 24))) * env(3.0, 0.004, 1.0), 1.1)), 1.8, 0.35)
def growl(s, f, seed, form, rough=1.0):
    r = R(seed); t = T(s); fm = f * (1 + 0.05 * np.interp(t, np.linspace(0, s, 24), r.normal(size=24)) + 0.10 * rough * np.sin(TAU * r.uniform(23, 34) * t)); x = osc(fm, "saw") + 0.8 * osc(fm * 0.5, "saw") + noise(s, seed) * 0.8 * rough
    o = sum(svf(x, np.interp(t, np.linspace(0, s, len(a)), a), 5.0, "bp") * g for a, g in form); return sat(o * 1.2 + svf(x, 260, 0.9) * 0.45, 2.2)
@fx(-15.5, 5)
def ruggito(i):
    base = [(1.7, [(0, 95), (0.4, 150), (1.7, 58)]), (1.5, [(0, 240), (0.25, 420), (0.7, 330), (1.5, 130)]), (2.0, [(0, 60), (0.7, 84), (2.0, 42)]), (1.3, [(0, 520), (0.2, 900), (0.6, 640), (1.3, 300)]), (1.8, [(0, 120), (0.3, 88), (0.6, 170), (0.9, 100), (1.8, 60)])][i]; s, p = base; t = T(s)
    form = [[([420, 760, 500], 1.0), ([900, 1300, 850], 0.7), ([2300, 2700, 2100], 0.35)], [([700, 1150, 700], 1.0), ([1700, 2300, 1500], 0.8), ([3200, 3600, 2900], 0.5)], [([260, 420, 280], 1.0), ([620, 880, 560], 0.7), ([1500, 1900, 1300], 0.25)], [([1200, 2000, 1200], 1.0), ([2600, 3600, 2400], 0.8)], [([350, 900, 400], 1.0), ([1000, 1700, 900], 0.7), ([2500, 2500, 2100], 0.4)]][i]
    return room(growl(s, curve(s, *p), 110 + i, form, [1, 0.8, 1.2, 0.7, 1.3][i]) * np.minimum(1, t / 0.07) * np.minimum(1, (s - t) / 0.5), 1.3, 0.3)
@fx(-15)
def morte_mostro(i): s = 2.8; t = T(s); return room(mix(3.4, (0, growl(s, curve(s, (0, 190), (0.4, 230), (s, 34)), 131, [([700, 900, 260], 1.0), ([1500, 1300, 600], 0.7), ([2700, 2000, 1200], 0.3)], 1.3) * np.minimum(1, t / 0.05) * np.minimum(1, (s - t) / 1.2), 1.0), (1.7, boom(1.6, 133, 1.8), 0.7)), 1.6, 0.32)
# ---------------------------------------------------------------- ambienti (girano senza stacco)
def looped(f, s=18.0, x=2.5): a = f(s + x); n, m = int(s * SR), int(x * SR); w = np.sqrt(np.linspace(0, 1, m)); o = a[:n].copy(); o[:m] = o[:m] * w + a[n:n + m] * w[::-1]; return o
def slow(s, seed, step=2.0, lo=0.0, hi=1.0): n = int(s / step) + 3; r = R(seed).uniform(lo, hi, n); t = T(s) / step; k = t.astype(int); u = t - k; u = u * u * (3 - 2 * u); return r[k] * (1 - u) + r[k + 1] * u
def hum(s, f, seed=0): t = T(s); return sum(np.sin(TAU * f * h * t + h) * g for h, g in ((1, 1), (2, 0.6), (3, 0.25), (4, 0.18), (6, 0.08))) * (0.9 + 0.1 * slow(s, seed))
def vents(s, seed): return bp(noise(s, seed), 120, 700) * 0.35
@fx(-34)
def ambiente_montagna(i):
    def f(s): w = svf(noise(s, 201), 260 + 620 * slow(s, 202, 2.6), 3.5, "bp") * (0.25 + 0.75 * slow(s, 203, 2.2)); return w * 1.6 + hum(s, 50, 1) * 0.07 + vents(s, 4)
    return looped(f)
@fx(-33)
def ambiente_sottomarino(i):
    def f(s):
        r = R(210); o = svf(noise(s, 211), 170 + 130 * slow(s, 212, 3), 1.5) * 1.3 + hum(s, 41, 2) * 0.10
        for _ in range(int(s * 2.6)): t0 = r.uniform(0, s - 0.5); d = r.uniform(0.05, 0.14); fr = r.uniform(280, 900); b = osc(curve(d, (0, fr), (d, fr * r.uniform(1.5, 2.3)))) * np.sin(np.pi * np.linspace(0, 1, int(d * SR))); k = int(t0 * SR); o[k:k + len(b)] += b * r.uniform(0.03, 0.12)
        for t0 in (3.0, 12.0): p = room(blip(1180, 0.7, "sin", 0.22) * 0.16, 2.2, 0.8, 2.0); k = int(t0 * SR); m = min(len(p), len(o) - k); o[k:k + m] += p[:m]
        return o
    return looped(f)
@fx(-34)
def ambiente_geofront(i):
    def f(s):
        r = R(220); o = bp(noise(s, 221), 40, 190) * 1.6 + hum(s, 47, 3) * 0.10 + vents(s, 222) * 0.8
        for _ in range(int(s * 0.55)): t0 = r.uniform(0, s - 2.2); fr = r.uniform(900, 2100); b = room(osc(curve(0.05, (0, fr), (0.05, fr * 1.5))) * env(0.05, 0.001, 0.014) * r.uniform(0.15, 0.35), 1.8, 0.7, 1.8); k = int(t0 * SR); m = min(len(b), len(o) - k); o[k:k + m] += b[:m]
        return o
    return looped(f)
@fx(-35)
def ambiente_stazione(i):
    def f(s):
        r = R(230); o = hum(s, 60, 4) * 0.12 + bp(noise(s, 231), 300, 1600) * 0.22 + osc(np.full(int(s * SR), 121.0) * (1 + 0.004 * slow(s, 5))) * 0.05
        for _ in range(int(s * 0.5)): t0 = r.uniform(0, s - 1.0); b = room(np.concatenate([blip(fr, 0.07, "sin", 0.05) for fr in r.choice([1047, 1319, 1568, 2093], r.integers(1, 4))]) * 0.09, 0.9, 0.5, 0.6); k = int(t0 * SR); m = min(len(b), len(o) - k); o[k:k + m] += b[:m]
        return o
    return looped(f)
@fx(-32)
def ambiente_fortezza(i):
    def f(s):
        t = T(s); e = svf(osc(27 + 2 * slow(s, 241), "saw") + osc(40.6 + 2 * slow(s, 242), "saw") * 0.6, 240, 1.2) * 0.5; o = e + svf(noise(s, 243), 420, 0.8) * 0.3 * (0.7 + 0.3 * np.sin(TAU * 1.5 * t)); n = int(s / 1.5)
        for k in range(n): b = thud(0.5, 70, 34, 0.12) * 0.35 + metal(0.5, 120 + 12 * (k % 3), k % 3, 0.1) * 0.08; j = int((k * 1.5 + 0.2) * SR); m = min(len(b), len(o) - j); o[j:j + m] += b[:m]
        return o
    return looped(f, 18.0, 1.5)
# ---------------------------------------------------------------- voci inventate, via radio
VOC = dict(a=(800, 1200, 2600), e=(480, 1900, 2600), i=(300, 2300, 3000), o=(480, 850, 2500), u=(330, 900, 2300)); SYL = "ka ro ta bo ni su ra de go mi zo ha shi re ko ma to ne ga ri".split()
# ---------------------------------------------------------------- le armi dell'Armeria e la Covata (2026-12-31)
@fx(-17)
def fiamme(i):
    s = 1.25; t = T(s); n = noise(s, 201); body = svf(n, curve(s, (0, 500), (0.1, 3400), (0.8, 2300), (s, 420)), 0.9); lick = 0.72 + 0.28 * np.interp(t, np.linspace(0, s, 48), R(202).uniform(-1, 1, 48)); low = osc(curve(s, (0, 95), (0.15, 62), (s, 48)), "saw") * 0.35
    return room(fade(sat((body * 1.5 * lick + bp(low, None, 420)) * np.minimum(1, np.minimum(t / 0.05, (s - t) / 0.45)), 1.5), 0.002, 0.05), 0.5, 0.18)
@fx(-20)
def gelo(i):
    r = R(211); o = [(0.0, swish(0.7, 5200, 2600, 900, 212, 2.0), 0.5)]
    for k in range(26): f = float(r.uniform(1900, 5200)); o.append((float(r.uniform(0.02, 0.62)), osc(curve(0.16, (0, f), (0.16, f * 0.985))) * env(0.16, 0.001, 0.035), float(r.uniform(0.12, 0.4))))
    return room(mix(1.0, *o, (0.3, metal(0.6, 1750, 214, 0.16, 0.9), 0.35)), 0.9, 0.3)
@fx(-20)
def morsi(i):
    r = R(221); o = []
    for k in range(7): a = 0.04 + k * 0.085 + float(r.uniform(-0.015, 0.015)); o += [(a, bp(noise(0.05, 230 + k), 900, 4200) * env(0.05, 0.001, 0.012), 0.9), (a, thud(0.09, 260, 110, 0.03), 0.5), (a - 0.03, osc(curve(0.10, (0, 620 + 90 * (k % 3)), (0.10, 1050)), "saw") * env(0.10, 0.01, 0.04), 0.16)]
    return room(sat(mix(0.85, *o), 1.6), 0.35, 0.18)
@fx(-18)
def cavo(i):
    s = 0.9; f = curve(s, (0, 210), (0.05, 330), (s, 300)); tw = osc(f * (1 + 0.012 * np.sin(TAU * 19 * T(s))), "saw") * env(s, 0.002, 0.22)
    return room(mix(s, (0, thud(0.3, 170, 60, 0.06), 1.0), (0, swish(0.4, 900, 4200, 1500, 241, 1.8), 0.9), (0.26, bp(tw, 180, 3600), 0.55), (0.26, metal(0.5, 420, 243, 0.12), 0.5)), 0.6, 0.2)

def voice(f0, scale, contour, syl, rate, seed, radio=True, breath=0.05, strain=0.0):
    """sorgente a impulsi, tre risonanze che seguono le vocali, consonanti di rumore"""
    r = R(seed); segs = []; t0 = 0.0
    for k, q in enumerate(syl):
        v = q[-1]; c = q[:-1]; L = rate * (1.7 if k == len(syl) - 1 else r.uniform(0.85, 1.15)); segs.append((t0, L, c, v)); t0 += L
    s = t0 + 0.08; t = T(s); pit = f0 * np.exp(np.interp(t / s, np.linspace(0, 1, len(contour)), np.log(contour))) * (1 + 0.012 * np.sin(TAU * 5.6 * t) * np.minimum(1, t / 0.2)) * (1 + 0.006 * np.interp(t, np.linspace(0, s, int(s * 60) + 2), r.normal(size=int(s * 60) + 2)))
    p = (np.cumsum(pit) / SR) % 1; g = np.where(p < 0.55, np.sin(np.pi * p / 0.55) ** 2, 0.0); src = np.diff(g, prepend=0) * SR / pit.mean() * 0.28 + noise(s, seed) * breath; src = sat(src, 1 + strain * 4) if strain else src
    F_ = np.zeros((3, len(t))); amp = np.zeros(len(t)); cons = np.zeros(len(t)); keyt, keyf, ka, kv = [], [], [], []
    for a, L, c, v in segs:
        cl = 0.055 if c else 0.0; keyt += [a + cl + 0.02, a + L * 0.8]; keyf += [VOC[v], VOC[v]]; soft = c in ("m", "n", "r", "g", "b", "d", "z"); ka += [a, a + cl * 0.8, a + cl + 0.025, a + L * 0.75, a + L]; kv += [0.35 if soft else 0.0, 0.35 if soft else 0.0, 1.0, 0.85, 0.3 if a + L < s - 0.1 else 0.0]
        if c in ("k", "t", "s", "sh", "h", "z", "g", "d", "b"):
            d = dict(s=0.075, sh=0.085, h=0.06, z=0.06).get(c, 0.022); lo, hi = dict(k=(1400, 3200), t=(3000, 7000), s=(4500, 9500), sh=(2400, 6500), h=(700, 3000), z=(3500, 8000), g=(1100, 2400), d=(2200, 5000), b=(300, 1200))[c]; n = bp(R(seed + int(a * 1000)).uniform(-1, 1, int(d * SR)), lo, hi) * np.sin(np.pi * np.linspace(0.1, 1, int(d * SR))); j = int(max(0, a + cl - d * 0.8) * SR); m = min(len(n), len(cons) - j); cons[j:j + m] += n[:m] * (0.5 if c in ("k", "t", "s", "sh", "h") else 0.25)
    kf = np.array(keyf, float) * scale
    for j in range(3): F_[j] = np.interp(t, keyt, kf[:, j])
    amp = np.interp(t, ka, kv); o = svf(src, F_[0], 7, "bp") + 0.65 * svf(src, F_[1], 9, "bp") + 0.35 * svf(src, F_[2], 9, "bp") + 0.15 * svf(src, 3500 * scale, 6, "bp"); o = o / (np.abs(o).max() + 1e-9) * amp + cons * 0.55
    if not radio: return fade(o)
    o = sat(bp(o, 380, 3300, 2), 2.6); n = bp(noise(s + 0.16, seed + 3), 600, 3600) * 0.045; k = int(0.05 * SR); n[k:k + len(o)] += o; click = bp(noise(0.03, seed + 4), 1200, 4000) * env(0.03, 0.001, 0.008) * 0.5; n[:len(click)] += click; n[-len(click):] += click[::-1] * 0.8; return fade(n)
TIPI = dict(uomo=(108, 0.94), ragazzo=(158, 1.04), donna=(228, 1.17)); MODI = dict(pronto=((1.0, 1.12, 0.92), 2, 0.13, 0.0), urlo=((1.05, 1.55, 1.75, 1.2), 3, 0.15, 0.5), allarme=((1.3, 1.2, 1.4, 1.05), 5, 0.10, 0.3), triste=((0.95, 0.9, 0.74), 3, 0.2, 0.0))
def _voci():
    for a, (tn, (f0, sc)) in enumerate(TIPI.items()):
        for b, (mn, (co, n, rate, st)) in enumerate(MODI.items()):
            for v in range(3):
                seed = 1000 + a * 100 + b * 10 + v; r = R(seed); syl = list(r.choice(SYL, n)); F[f"voce_{tn}_{mn}_{v + 1}"] = ((lambda i, f0=f0, sc=sc, co=co, syl=syl, rate=rate, st=st, seed=seed: voice(f0 * R(seed + 1).uniform(0.94, 1.06), sc, co, syl, rate, seed, True, 0.04, st)), 0, -20.0)
_voci()

def level(x, target):
    """volume percepito dei suoni corti: energia del tratto più forte (finestre di 120 ms), pesata come l'orecchio"""
    y = bp(x, 120); y = y + 0.8 * bp(y, 1800); w = int(0.12 * SR); e = np.convolve(np.concatenate([y, np.zeros(w)]) ** 2, np.ones(w) / w, "valid").max(); g = 10 ** (target / 20) / np.sqrt(e); x = x * g; k = np.abs(x).max(); return np.tanh(x / 0.9) * 0.9 if k > 0.9 else x
@fx(-20)
def catena(i):
    """la guardia gli chiude i ceppi: anelli che scorrono e la serratura"""
    r = R(41); return room(mix(1.0, *[(t, metal(0.10, 2100 + 900 * r.random(), k, 0.022, 0.9, 5), r.uniform(0.35, 0.8)) for k, t in enumerate(np.sort(r.uniform(0.0, 0.42, 11)))], (0.50, metal(0.35, 540, 45, 0.06), 0.9), (0.50, thud(0.14, 230, 90, 0.03), 0.7), (0.60, metal(0.3, 760, 46, 0.05), 0.7)), 0.45, 0.16)
@fx(-19)
def in_onda(i):
    """la sigla della diretta: tre campanelle che salgono, e la spia che si accende"""
    return room(mix(1.5, *[(0.13 * k, metal(1.0, f, 47 + k, 0.34, 0.5, 4) * 0.6 + blip(f, 1.0, "tri", 0.18, 6000) * 0.5, 0.7) for k, f in enumerate((783.99, 1046.5, 1318.5))], (0.44, metal(1.0, 1568, 50, 0.42, 0.5, 4) + blip(784, 1.0, "sq", 0.2, 2600) * 0.3, 0.8)), 0.9, 0.25)
def folla(s, seme, n, alte, forma, curva):
    """un coro di n voci che gridano la stessa vocale, ognuna con la sua altezza e un po' in ritardo"""
    r = R(seme); o = np.zeros(int((s + 0.35) * SR))
    for k in range(n):
        f = r.uniform(*alte) * curva * (1 + 0.012 * np.sin(TAU * r.uniform(4, 7) * T(s) + k)); x = osc(f, "saw") + noise(s, seme + k) * 0.25
        v = sum(svf(x, g * r.uniform(0.94, 1.07), 6.0, "bp") * a for g, a in forma) * np.sin(np.pi * np.linspace(0, 1, len(f)) ** r.uniform(0.55, 0.8)) ** 0.8; d = int(r.uniform(0, 0.3) * SR); o[d:d + len(v)] += v * r.uniform(0.5, 1.0)
    return o
@fx(-19)
def applauso(i):
    """il pubblico in delirio: mani che battono e qualche urlo"""
    s = 1.9; r = R(51); mani = np.zeros(int((s + 0.1) * SR))
    for k in range(260):
        t = s * r.beta(1.5, 2.1); c = bp(noise(0.03, 300 + k), 700 + 900 * r.random(), 3000 + 2600 * r.random()) * env(0.03, 0.0006, 0.006); a = int(t * SR); m = min(len(c), len(mani) - a); mani[a:a + m] += c[:m] * r.uniform(0.3, 1.0)
    return fade(room(mix(2.1, (0, mani, 0.9), (0.02, folla(1.3, 61, 9, (230, 420), ((620, 1.0), (1180, 0.8), (2600, 0.3)), curve(1.3, (0, 0.8), (0.35, 1.18), (1.3, 0.95))), 0.10)), 0.9, 0.22), 0.002, 0.25)
@fx(-20)
def delusione(i):
    """«oooh»: il pubblico ci resta male"""
    return fade(room(folla(1.15, 71, 12, (120, 250), ((430, 1.0), (790, 0.8), (2400, 0.12)), curve(1.15, (0, 1.12), (0.25, 1.06), (1.15, 0.72))), 0.9, 0.25), 0.02, 0.2)
if __name__ == "__main__":
    out = sys.argv[1]; os.makedirs(out, exist_ok=True); tot = 0
    for n in sys.argv[2:] or F:
        f, i, loud = F[n]; x = f(i); x = level(x - x.mean(), loud); x = x if n.startswith("ambiente") else fade(x, 0.001, 0.02); p = os.path.join(out, n); sf.write(p + ".wav", x, SR, subtype="PCM_24"); os.system(f'ffmpeg -v error -y -i "{p}.wav" -c:a libvorbis -q:a {2 if n.startswith("ambiente") else 5} "{p}.ogg"'); os.remove(p + ".wav"); tot += os.path.getsize(p + ".ogg"); print(f"{n:22s} {len(x) / SR:5.2f} s  picco {20 * np.log10(np.abs(x).max() + 1e-9):6.1f} dB")
    print(len(F), "suoni", tot // 1024, "KB")
