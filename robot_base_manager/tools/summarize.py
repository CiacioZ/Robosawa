#!/usr/bin/env python3
"""summarize.py - Riepilogo dei CSV di balance_sim.gd per Tesi e per Archetipo.
Uso: python3 tools/summarize.py risultati/all.csv
"""
import csv
import sys
from collections import Counter, defaultdict


def pct(w, f):
    return f"{100 * w / f:4.0f}%" if f else "   - "


def main(path):
    rows = list(csv.DictReader(open(path)))
    for key in ("energy", "archetype", "base"):
        groups = defaultdict(list)
        for r in rows:
            groups[r[key]].append(r)
        if len(groups) < 2 and key == "base":
            continue
        print(f"\n== per {key} ==")
        print(f"{'':20} {'finali':>7} {'min':>5} {'atto I':>7} {'II':>6} {'III':>6} {'duelli':>7}  esiti")
        for g, lst in groups.items():
            won = sum(r["outcome"] == "Vittoria!" for r in lst)
            agg = {a: [sum(int(r[f"{a}_w"]) for r in lst), sum(int(r[f"{a}_f"]) for r in lst)] for a in ("act1", "act2", "act3")}
            duels = [sum(int(r["duel_w"]) for r in lst), sum(int(r["duels"]) for r in lst)]
            full = [float(r["minutes"]) for r in lst if r["outcome"] == "Vittoria!"]
            minutes = sum(full) / len(full) if full else 0
            outcomes = Counter(r["ending"] if r["outcome"] == "Vittoria!" else r["reason"] for r in lst)
            print(f"{g:20} {won:3}/{len(lst):<3} {minutes:5.0f} {pct(*agg['act1']):>7} {pct(*agg['act2']):>6} "
                  f"{pct(*agg['act3']):>6} {duels[0]:3}/{duels[1]:<3}  {dict(outcomes)}")
    print("\nRisorse a fine partita (mediana):")
    for res in ("energia", "leghe", "fondi", "dati"):
        vals = sorted(int(float(r[res])) for r in rows)
        print(f"  {res:8} {vals[len(vals) // 2]:>8}  (max {vals[-1]})")


if __name__ == "__main__":
    main(sys.argv[1])
