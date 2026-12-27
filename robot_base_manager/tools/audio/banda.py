"""banda.py - L'orchestra: legge spartiti scritti a lettere, li fa suonare agli strumenti del soundfont
MuseScore_General (licenza MIT) e mescola il tutto. I brani stanno in musica.py.

Durate in sedicesimi: "d5.4 f5.2 r.2 | ..." (r = pausa, + = accordo, ' = staccato, ! = accento, _ = legata alla
successiva). Le stanghette | servono da controllo: ogni battuta deve fare 16.
"""
import os, re, ctypes
import numpy as np, fluidsynth, soundfile as sf
from scipy.signal import fftconvolve, butter, sosfilt
SR = 44100; FONT = "/usr/share/sounds/sf2/MuseScore_General_Full.sf2"
NOTE = dict(c=0, d=2, e=4, f=5, g=7, a=9, b=11)
def midi(n): m = re.fullmatch(r"([a-g])(#|b)?(\d)", n); return NOTE[m[1]] + {"#": 1, "b": -1, None: 0}[m[2]] + 12 * (int(m[3]) + 1)
def parse(s, bar=16, where=""):
    """[(inizio, durata, [note], velocità, staccato, legato)], lunghezza"""
    t, out, dur = 0, [], 4
    for tok in s.split():
        if tok == "|":
            if t % bar: raise ValueError(f"{where}: battuta {t // bar + 1} lunga {t % bar}: ...{s[:60]}")
            continue
        m = re.fullmatch(r"([a-g#b\d+r]+?)(?:\.(\d+))?(['!_]*)", tok)
        if not m: raise ValueError(f"{where}: non capisco {tok}")
        dur = int(m[2]) if m[2] else dur; fl = m[3]
        if m[1] != "r": out.append((t, dur, [midi(n) for n in m[1].split("+")], 1.0 + 0.18 * ("!" in fl), "'" in fl, "_" in fl))
        t += dur
    if t % bar: raise ValueError(f"{where}: finisce a {t % bar} sedicesimi")
    return out, t
QUAL = {"": (0, 4, 7), "m": (0, 3, 7), "7": (0, 4, 7, 10), "m7": (0, 3, 7, 10), "maj7": (0, 4, 7, 11), "9": (0, 4, 10, 14), "m9": (0, 3, 10, 14), "maj9": (0, 4, 11, 14), "13": (0, 4, 10, 21), "sus": (0, 5, 7), "7sus": (0, 5, 7, 10), "dim": (0, 3, 6), "dim7": (0, 3, 6, 9), "aug": (0, 4, 8),
        "m6": (0, 3, 7, 9), "6": (0, 4, 7, 9), "5": (0, 7, 12), "7b9": (0, 4, 10, 13), "add9": (0, 4, 7, 14), "madd9": (0, 3, 7, 14), "m7b5": (0, 3, 6, 10), "mmaj7": (0, 3, 7, 11)}
def chords(p):
    """'Dm Bb:8 C/E:8' -> [(inizio, durata, fondamentale, basso, [classi])]"""
    t, o = 0, []
    for c in p.replace("|", " ").split():
        c, _, d = c.partition(":"); d = int(d or 16); c, _, b = c.partition("/"); m = re.fullmatch(r"([A-G])(#|b)?(.*)", c); r = NOTE[m[1].lower()] + {"#": 1, "b": -1, None: 0}[m[2]]
        bass = r if not b else NOTE[b[0].lower()] + {"#": 1, "b": -1, "": 0}[b[1:]]; o.append((t, d, r % 12, bass % 12, [(r + q) % 12 for q in QUAL[m[3]]], c)); t += d
    return o, t
def at(ch, t): return next(c for c in ch if c[0] <= t < c[0] + c[1])
def voicing(pcs, lo, hi, n, prev):
    """la posizione dell'accordo più vicina alla precedente"""
    import itertools
    pool = [m for m in range(lo, hi + 1) if m % 12 in pcs]; best, bs = None, 1e9
    for v in itertools.combinations(pool, n):
        if len({m % 12 for m in v}) < min(n, len(set(pcs))) or any(b - a < 2 for a, b in zip(v, v[1:])): continue
        s = sum(abs(a - b) for a, b in zip(v, prev)) if prev else abs(sum(v) / n - (lo + hi) / 2) * n
        s += 0.3 * (v[-1] - v[0]) * (v[-1] - v[0] > 17)
        if s < bs: best, bs = v, s
    return list(best or pool[:n])
def pad(prog, lo=55, hi=74, n=3, vel=0.8, split=None):
    ch, L = chords(prog); o, prev = [], None
    for t, d, r, b, pcs, _ in ch: prev = voicing(pcs, lo, hi, n, prev); o.append((t, d, prev, vel, False, True))
    return o, L
def stabs(prog, rhythm, lo=55, hi=74, n=3, vel=1.0):
    """x = corto, X = accento, seguito da - = tenuto"""
    ch, L = chords(prog); rhythm = rhythm.replace(" ", ""); o, prev, last = [], None, None
    for t in range(L):
        c = rhythm[t % len(rhythm)]
        if c in "xX":
            k = at(ch, t)
            if k is not last: prev = voicing(k[4], lo, hi, n, prev); last = k
            d = 1; 
            while t + d < L and rhythm[(t + d) % len(rhythm)] == "-": d += 1
            o.append((t, d, prev, vel * (1.15 if c == "X" else 0.95), d == 1, False))
    return o, L
def bass(prog, pat, lo=28):
    """R fondamentale, o ottava, 5 quinta, 3 terza, 7 settima, a = semitono sotto la prossima, - tenuta, . pausa"""
    ch, L = chords(prog); pat = pat.replace(" ", ""); o = []
    base = lambda pc: lo + (pc - lo) % 12
    for t in range(L):
        c = pat[t % len(pat)]
        if c in ".-": continue
        k = at(ch, t); r = base(k[3]); pcs = [(p - k[3]) % 12 for p in k[4]]; third = min((p for p in pcs if p in (3, 4)), default=5); fifth = min((p for p in pcs if p in (6, 7, 8)), default=7); sev = min((p for p in pcs if p in (9, 10, 11)), default=10)
        nxt = at(ch, (k[0] + k[1]) % L); m = {"R": r, "o": r + 12, "5": r + fifth, "3": r + third, "7": r + sev, "a": base(nxt[3]) - 1, "b": base(nxt[3]) + 2}[c]; d = 1
        while t + d < L and pat[(t + d) % len(pat)] == "-": d += 1
        o.append((t, d, [m], 1.05 if t % 8 == 0 else 0.92, False, d > 1))
    return o, L
def arp(prog, pat, step=1, lo=60, hi=84, n=4, vel=0.85, hold=1):
    ch, L = chords(prog); o, prev, last = [], None, None; pat = pat.split()
    for i, t in enumerate(range(0, L, step)):
        k = at(ch, t)
        if k is not last: prev = voicing(k[4], lo, hi, min(n, max(3, len(set(k[4])))), prev); last = k
        c = pat[i % len(pat)]
        if c != ".": j = int(c); o.append((t, hold, [prev[j % len(prev)] + 12 * (j // len(prev))], vel * (1.1 if t % 4 == 0 else 0.92), False, False))
    return o, L
DR = dict(k=36, s=38, S=40, r=37, h=42, H=46, p=44, c=49, C=57, q=55, d=51, D=53, l=41, m=45, M=47, t=50, T=48, w=43, n=56, j=54, a=39, b=60, B=61, g=62, G=63, x=52, v=70)
def drums(bars, *pats):
    """ogni voce: (lettera, 'x...x...') ripetuta; x normale, X forte, o piano; con (lettera, pattern, elenco di battute) solo lì"""
    o = []
    for p in pats:
        k, s = p[0], p[1].replace(" ", ""); only = p[2] if len(p) > 2 else None; nb = len(s) // 16; assert len(s) % 16 == 0, p
        for b in range(bars):
            if only is not None and b not in only: continue
            for i in range(16):
                c = s[(((b if only is None else only.index(b) if nb > 1 else 0) % nb) * 16) + i]
                if c != ".": o.append((b * 16 + i, 1, [DR[k]], {"x": 0.9, "X": 1.15, "o": 0.5, "-": 0.3}[c], True, False))
    return sorted(o, key=lambda e: e[0]), bars * 16
def shift(part, by, L=None): return [(t + by, *r) for t, *r in part[0]], (L or part[1])
def join(*parts):
    o, L = [], 0
    for p in parts: p = parse(p) if isinstance(p, str) else p; o += [(t + L, *r) for t, *r in p[0]]; L += p[1]
    return o, L
def rest(bars): return [], bars * 16
def transp(part, k): part = parse(part) if isinstance(part, str) else part; return [(t, d, [n + k for n in ns], *r) for t, d, ns, *r in part[0]], part[1]
def octaves(part, k=-12): part = parse(part) if isinstance(part, str) else part; return [(t, d, ns + [n + k for n in ns], *r) for t, d, ns, *r in part[0]], part[1]

class Sampler:
    def __init__(s):
        s.fs = fluidsynth.Synth(gain=0.5, samplerate=float(SR)); 
        for k, v in (("synth.reverb.active", 0), ("synth.chorus.active", 0), ("synth.polyphony", 256)): s.fs.setting(k, v)
        s.id = s.fs.sfload(FONT)
    def play(s, ev, prog, total, bpm, swing=0.0, seed=0, vel=92, turn=0):
        """una parte da sola: matrice (campioni, 2). turn = campioni di un giro, se il brano si ripete: ogni giro è
        uguale al precedente fino all'ultimo campione, così la giunta non si sente"""
        fs = s.fs; ch = 9 if prog < 0 else 0; fs.system_reset()
        fs.program_select(ch, s.id, 128 if prog < 0 else 0, -prog - 1 if prog < 0 else prog); u = 60.0 / bpm / 4; act = []; rng = np.random.default_rng(seed)
        when = lambda t: (t + (swing if t % 2 == 1 else 0.0)) * u
        for t, d, ns, v, st, lg in ev:
            on = max(0.0, when(t) + rng.normal() * 0.003); ln = d * u * (0.45 if st and prog >= 0 else 1.02 if lg else 0.90)
            for k in range(total // turn if turn else 1):
                a, z = int(on * SR) + k * turn, int((on + ln) * SR) + k * turn
                for q, n in enumerate(ns): act += [(a + q * 64, 1, n, int(np.clip(vel * v * (1 + 0.035 * np.sin(n * 7.1 + t)), 1, 127))), (z + q * 64, 0, n, 0)]
        act.sort(key=lambda a: (a[0], a[1])); pos, out = 0, []
        for tm, on, n, v in act + [(total, -1, 0, 0)]:
            k = min(tm, total) // 64 * 64 - pos if on >= 0 else total - pos          # il sintetizzatore lavora a blocchi di 64
            if k > 0: out.append(np.array(fs.get_samples(k), np.float32).reshape(-1, 2)); pos += k
            if on == 1: fs.noteon(ch, n, v)
            elif on == 0: fs.noteoff(ch, n)
        return np.concatenate(out) / 32768.0

def bandpass(x, lo=None, hi=None, order=2):
    if lo: x = sosfilt(butter(order, lo, "hp", fs=SR, output="sos"), x, axis=0)
    if hi: x = sosfilt(butter(order, hi, "lp", fs=SR, output="sos"), x, axis=0)
    return x
def plate(sec=1.5, seed=1, lo=220, hi=6500):
    n = int(sec * SR); r = np.random.default_rng(seed); t = np.arange(n) / SR; ir = r.normal(size=(n, 2)) * np.exp(-t * 6.9 / sec)[:, None]; ir[: int(0.012 * SR)] *= 0.15; ir = bandpass(ir, lo, hi); return ir / np.sqrt((ir ** 2).sum(0))
PLATE = plate(1.6)
def rms_active(x):
    m = x.mean(1); w = 2205; k = len(m) // w; e = np.sqrt((m[: k * w].reshape(k, w) ** 2).mean(1)); e = e[e > e.max() * 0.08] if e.max() > 0 else e; return np.sqrt((e ** 2).mean()) if len(e) else 0
def compress(x, thr=-18.0, ratio=2.5, att=0.008, rel=0.16):
    m = np.abs(x).max(1); k = 64; n = len(m) // k + 1; e = np.array([m[i * k:(i + 1) * k].max() if i * k < len(m) else 0 for i in range(n)]); g = np.zeros(n); y = 0.0; a, r = np.exp(-k / SR / att), np.exp(-k / SR / rel)
    for i in range(n): v = e[i]; y = (a if v > y else r) * y + (1 - (a if v > y else r)) * v; db = 20 * np.log10(y + 1e-9); g[i] = min(0.0, (thr - db) * (1 - 1 / ratio))
    return x * (10 ** (np.interp(np.arange(len(m)), np.arange(n) * k, g) / 20))[:, None]
def lufs(x): import pyloudnorm; return pyloudnorm.Meter(SR).integrated_loudness(x)
def limiter(x, top=0.89):
    m = np.abs(x).max(1); w = 441; k = int(np.ceil(len(m) / w)); p = np.array([m[i * w:(i + 1) * w].max() for i in range(k)]); g = np.minimum(1.0, top / np.maximum(p, 1e-9)); g = np.minimum(g, np.minimum(np.roll(g, 1), np.roll(g, -1))); return x * np.interp(np.arange(len(m)), (np.arange(k) + 0.5) * w, g)[:, None]

class Song:
    """Un brano: parti con strumento, livello (dB), posizione, riverbero."""
    def __init__(s, name, bpm, bars, swing=0.0, loop=True, loud=-17.0, tail=0.0, warm=13500, seed=0): s.name, s.bpm, s.bars, s.swing, s.loop, s.loud, s.tail, s.warm, s.parts, s.seed, s.sub = name, bpm, bars, swing, loop, loud, tail, warm, [], seed, 60.0 / bpm / 4
    def add(s, prog, part, db=-20, pan=0.0, rev=0.2, lo=None, hi=None, vel=92, drive=0.0, air=0.0, tag=""):
        part = parse(part, where=f"{s.name}/{tag or prog}") if isinstance(part, str) else part; L = s.bars * 16
        if part[1] < L and L % part[1] == 0: part = join(*[part] * (L // part[1]))
        assert part[1] == L, f"{s.name}/{tag or prog}: {part[1] / 16} battute invece di {s.bars}"; s.parts.append(dict(prog=prog, ev=part[0], db=db, pan=pan, rev=rev, lo=lo, hi=hi, vel=vel, drive=drive, air=air, tag=tag or str(prog))); return s
    def render(s, band, only=None, gain=None):
        u = 60.0 / s.bpm / 4; n = int(round(s.bars * 16 * u * SR / 64)) * 64; total = n * 3 if s.loop else n + int(s.tail * SR); dry = np.zeros((total, 2)); wet = np.zeros((total, 2))
        for i, p in enumerate(s.parts):
            if only and p["tag"] not in only: continue
            x = band.play(p["ev"], p["prog"], total, s.bpm, s.swing, s.seed * 100 + i, p["vel"], n if s.loop else 0).astype(float); q = rms_active(x)
            if q <= 0: print("   muta:", s.name, p["tag"]); continue
            x = bandpass(x, p["lo"], p["hi"]); x = x + bandpass(x, 5500) * (10 ** (p["air"] / 20) - 1) if p["air"] else x; x *= 10 ** (p["db"] / 20) / rms_active(x)
            if p["drive"]: x = np.tanh(x * p["drive"] * 6) / 6 / p["drive"] ** 0.5
            x = x * np.array([np.cos((p["pan"] + 1) * np.pi / 4), np.sin((p["pan"] + 1) * np.pi / 4)]) * 1.4142; dry += x; wet += x * p["rev"]
        y = dry + np.stack([fftconvolve(wet[:, c], PLATE[:, c])[:total] for c in (0, 1)], 1) * 0.9
        y = bandpass(y, 32, s.warm); y = compress(y, -15, 2.2); y = np.tanh(y * 1.15) / 1.15; g = gain if gain is not None else 10 ** ((s.loud - lufs(y[n:2 * n] if s.loop else y)) / 20); y = limiter(y * g)
        s.gain = g; return y[n:2 * n] if s.loop else y
def lint(name, melody, prog):
    """note lunghe che stridono con l'accordo (mezzo tono sopra o sotto una sua nota)"""
    ch, L = chords(prog); ev = parse(melody, where=name)[0] if isinstance(melody, str) else melody[0]; bad = []
    for t, d, ns, *_ in ev:
        c = at(ch, t % L)
        for n in ns:
            if n % 12 not in c[4] and d >= 4 and t % 4 == 0 and any((n - p) % 12 in (1, 11) for p in c[4]): bad.append((t // 16 + 1, t % 16, n, c[5]))
    if bad: print("   stona?", name, bad)
def ogg(x, path, q=4): sf.write(path + ".wav", x, SR, subtype="PCM_24"); os.system(f'ffmpeg -v error -y -i "{path}.wav" -c:a libvorbis -q:a {q} "{path}.ogg"'); os.remove(path + ".wav")
