"""misura.py - Controlli a numeri: equilibrio fra i registri, chiarezza della melodia, giunta del giro."""
import sys; from musica import *
band = Sampler(); LEAD = dict(titolo=("trombe", "corni", "tromboni"), base_calma=("vibrafono", "flauto"), base_officina=("sax", "tromba"), base_ombre=("corno", "oboe"), allarme=("trombe", "corni"), sortita=("trombe", "corni"), aggancio=("trombe", "corni"), boss=("tromboni", "corni", "trombe"), boss_furia=("trombe",), boss_finale=("trombe", "tromboni", "corni"), storia=("oboe", "flauto"), finale=("trombe", "corni", "flauto"), vittoria=("trombe", "corni"), sconfitta=("corni", "oboe"))
db = lambda e: 10 * np.log10(e + 1e-12)
def bands(x): f = np.abs(np.fft.rfft(x.mean(1))) ** 2; w = np.fft.rfftfreq(len(x), 1 / SR); t = f.sum(); return [db(f[(w >= a) & (w < b)].sum() / t) for a, b in ((30, 120), (120, 400), (400, 2000), (2000, 6000), (6000, 16000))]
for n in sys.argv[1:] or list(S):
    s = S[n](); x = s.render(band); lead = s.render(band, only=LEAD[n], gain=s.gain); rest_ = s.render(band, only=[p["tag"] for p in s.parts if p["tag"] not in LEAD[n]], gain=s.gain)
    a, b = bandpass(lead, 300, 4000), bandpass(rest_, 300, 4000); w = SR // 4; k = len(a) // w; ea, eb = [(y[: k * w] ** 2).sum(1).reshape(k, w).mean(1) for y in (a, b)]; on = ea > ea.max() * 0.03
    j = np.abs(x[0] - x[-1]).max(); typ = np.percentile(np.abs(np.diff(x, axis=0)), 99.5); e = np.array([(x[i * SR * 2:(i + 1) * SR * 2] ** 2).mean() for i in range(len(x) // SR // 2)])
    print(f"{n:14s} bande {' '.join('%6.1f' % v for v in bands(x))} | melodia sul resto {np.median(db(ea[on] / (eb[on] + 1e-9))):5.1f} dB, attiva {on.mean() * 100:3.0f}% | giunta {j / typ:4.2f} | dinamica {db(np.percentile(e, 10)):5.1f}..{db(np.percentile(e, 95)):5.1f} | cresta {20 * np.log10(np.abs(x).max() / np.sqrt((x ** 2).mean())):4.1f}", flush=True)
