#!/usr/bin/env python3
"""musica.py - I brani di Robosawa, scritti apposta per il gioco nello stile delle sigle di robot degli anni '70.
   python3 musica.py uscita/ [nomi...]     (come si scrivono: vedi banda.py)"""
import sys, os
from banda import *
TROMBE, TROMBONI, TUBA, CORNI, OTTONI, ARCHI, ARCHI_LENTI, PIZZ, TIMPANI, CORO, JAZZ, PULITA, STOPPATA, DISTORTA, BASSO, PLETTRO, FRETLESS = 56, 57, 58, 60, 61, 48, 49, 45, 47, 52, 26, 27, 28, 30, 33, 34, 35
RHODES, CLAV, VIBRA, GLOCK, MARIMBA, CAMPANE, ORGANO, ORGANO_CHIESA, ARPA, FLAUTO, OBOE, CLARINETTO, SAX, CELLO, CBASSI, TREMOLO, SINT, OVER = 4, 7, 11, 9, 12, 14, 16, 19, 46, 73, 68, 71, 66, 42, 43, 44, 81, 29
KIT, KIT_POWER, KIT_SPAZZOLE, KIT_ORCH = -1, -17, -41, -49
S = {}
def song(f): S[f.__name__] = f; return f

# ---------------------------------------------------------------- il tema del Robot
A_CH = "Dm Bb C Dm Gm Dm/F Eb A7"
A1 = "d4.3! d4.1 f4.4 a4.6 g4.2 | f4.3 e4.1 f4.4 d4.8 | e4.3! e4.1 g4.4 c5.6 bb4.2 | a4.12 r.2 a4.2 | bb4.3! bb4.1 d5.4 g5.6 f5.2 | f5.3 e5.1 d5.4 a4.8 | bb4.4 g4.4 eb5.6 d5.2 | c#5.8 e5.4 a4.4"
A2 = "d4.3! d4.1 f4.4 a4.6 g4.2 | f4.3 e4.1 f4.4 bb4.8 | g4.3! g4.1 c5.4 e5.6 d5.2 | d5.12 r.2 a4.2 | bb4.3! bb4.1 d5.4 g5.6 f5.2 | f5.3 e5.1 d5.4 a5.8 | g5.4 eb5.4 bb5.6 g5.2 | e5.4 a4.2 b4.2 c#5.4 e5.4"
B_CH = "Dm C Bb F Gm Dm Bb:8 C:8 Dm"
B1 = "d5.2! c5.2 d5.4! a5.8! | g5.3 f5.1 e5.4 c5.8 | bb4.2! c5.2 d5.4 f5.8 | e5.3 d5.1 c5.4 a4.8 | g5.2! f5.2 g5.4! bb5.8! | a5.3 g5.1 f5.4 d5.8 | d5.3! d5.1 f5.4 g5.3! g5.1 e5.4 | d5.12 r.4"
B2 = "d5.2! c5.2 d5.4! a5.8! | g5.3 f5.1 e5.4 c5.8 | bb4.2! c5.2 d5.4 f5.8 | e5.3 d5.1 c5.4 a4.8 | g5.2! f5.2 g5.4! bb5.8! | a5.3 g5.1 f5.4 d5.8 | d5.3! d5.1 f5.4 g5.3! g5.1 e5.4 | d5.6 d5.2' d5.2' d5.2' r.4"
CORSE_A = "r.16 | r.16 | r.16 | r.4 d5.1 e5.1 f5.1 g5.1 a5.1 bb5.1 a5.1 g5.1 f5.1 e5.1 d5.1 c5.1 | r.16 | r.8 a5.1 g5.1 f5.1 e5.1 d5.1 e5.1 f5.1 d5.1 | r.16 | a4.1 b4.1 c#5.1 d5.1 e5.1 f5.1 g5.1 a5.1 bb5.1 a5.1 g5.1 f5.1 e5.1 d5.1 c#5.1 b4.1"
CONTRO_B = "a4.8 d5.8 | c5.8 g4.8 | d5.8 bb4.8 | c5.8 f4.8 | bb4.8 d5.8 | f5.8 a4.8 | bb4.8 c5.8 | a4.4 d5.4 f5.4 a5.4"
@song
def titolo():
    lint("A1", A1, A_CH); lint("A2", A2, A_CH); lint("B1", B1, B_CH); lint("contro", CONTRO_B, B_CH)
    I_CH, C_CH = "Dm Bb C A7", "Gm Bb Eb A7"
    I = "d5.2! d5.1' d5.1' a4.4 d5.4 f5.4 | f5.2! f5.1' f5.1' d5.4 f5.4 bb5.4 | g5.2! g5.1' g5.1' e5.4 g5.4 c6.4 | a5.12! r.4"
    C = "g4.2 a4.2 bb4.4 d5.8 | f5.2 eb5.2 d5.4 bb4.8 | eb5.2 f5.2 g5.4 bb5.8 | a5.8 c#5.2 e5.2 g5.2 a5.2"
    all_ = " ".join([I_CH, A_CH, A_CH, B_CH, B_CH, C_CH]); s = Song("titolo", 138, 40, loud=-16)
    s.add(TROMBE, join(I, rest(8), A2, B1, B2, C), -19, -0.25, 0.28, 180, tag="trombe"); s.add(CORNI, join(rest(4), A1, rest(8), transp(B1, -12), transp(B2, -12), rest(4)), -19.5, 0.25, 0.30, 120, tag="corni")
    s.add(TROMBONI, join(transp(I, -12), transp(A1, 0), transp(A2, -12), rest(16), transp(C, -12)), -22, 0.35, 0.25, 90, tag="tromboni")
    s.add(OTTONI, join(rest(20), stabs(B_CH + " " + B_CH, "..x...x...x...x.", 55, 72, 3), rest(4)), -25, 0.1, 0.2, 150, tag="risposte")
    s.add(ARCHI, join(pad(I_CH, 62, 81, 3), octaves(CORSE_A, 12), octaves(CORSE_A, 12), octaves(CONTRO_B, 12), octaves(CONTRO_B, 12), pad(C_CH, 62, 81, 3)), -22, -0.45, 0.35, 220, tag="archi")
    s.add(CORO, join(rest(20), pad(B_CH + " " + B_CH, 57, 74, 3), pad(C_CH, 57, 74, 3)), -26, 0, 0.5, 200, tag="coro")
    s.add(GLOCK, join(rest(20), transp(B1, 12), transp(B2, 12), rest(4)), -32, 0.4, 0.3, tag="campanelli")
    s.add(STOPPATA, stabs(all_, "x.xxx.xxx.xxx.xx", 50, 66, 3, 0.85), -26, 0.6, 0.08, 220, 5200, tag="chitarra"); s.add(OVER, join(rest(20), stabs(B_CH + " " + B_CH + " " + C_CH, "X---....X-----..", 40, 57, 2)), -27, -0.6, 0.1, 120, 4800, drive=1.0, tag="chitarrone")
    s.add(PLETTRO, bass(all_, "R-RR o-RR R-RR o-5a"), -19, 0, 0.03, 38, 3200, tag="basso"); s.add(TIMPANI, join("d2.2! d2.1 d2.1 d2.12 | bb2.4! r.12 | c3.4! r.12 | a2.2 a2.2 a2.2 a2.2 a2.1 a2.1 a2.1 a2.1 a2.1 a2.1 a2.1 a2.1", rest(32), "g2.4! r.12 | bb2.4! r.12 | eb3.4! r.12 | a2.2! a2.2 a2.2 a2.2 a2.1 a2.1 a2.1 a2.1 a2.1 a2.1 a2.1 a2.1"), -24, 0, 0.35, tag="timpani")
    fill = [3, 11, 19, 27, 35, 39]; norm = [b for b in range(40) if b not in fill]
    s.add(KIT, drums(40, ("k", "X..xx.x...x.x...", norm), ("s", "....X..o.o..X...", norm), ("h", "x.oxx.oxx.oxx.ox", norm), ("H", "..............x.", [1, 5, 7, 9, 13, 15, 17]), ("C", "X...............", [0, 4, 12, 20, 24, 28, 32, 36]), ("k", "X..xx...x...x...", fill), ("s", "....X.xx........", fill), ("t", "........xx......", fill), ("M", "..........xx....", fill), ("l", "............XxXx", fill), ("j", "x...x...x...x...", list(range(20, 36)))), -18, 0, 0.12, 35, air=9, tag="batteria"); return s

# ---------------------------------------------------------------- la base
@song
def base_calma():
    """il laboratorio al lavoro: piano elettrico, vibrafono, flauto, basso senza tasti"""
    A = "Fmaj7 Dm9 Gm9 C13 Am7 Dm9 Gm9 C7sus"; B = "Bbmaj7 Am7 Gm9 Fmaj7 Bbmaj7 Am7 Dm9 G9"; C = "Ebmaj7 Dm9 Gm9 C13"; ch = " ".join([A, A, B, A, C])
    v1 = "c5.6 a4.2 r.4 g4.4 | f4.6 e4.2 d4.8 | r.4 bb4.4 a4.2 g4.2 bb4.4 | d5.6 c5.2 a4.8 | r.4 c5.2 d5.2 e5.4 c5.4 | a4.6 f4.2 d4.8 | bb4.4 d5.4 f5.6 d5.2 | c5.12 r.4"
    v2 = "a5.6 g5.2 e5.4 c5.4 | f5.6 e5.2 d5.8 | r.4 d5.4 bb4.2 a4.2 g4.4 | a4.6 d5.2 c5.8 | r.4 g4.2 a4.2 c5.4 e5.4 | f5.6 e5.2 a4.8 | g4.4 bb4.4 d5.6 f5.2 | g5.12 r.4"
    fl = "d5.6 f5.2 a5.8 | g5.6 e5.2 c5.8 | bb4.4 d5.4 g5.6 f5.2 | e5.12 r.4 | f5.6 d5.2 bb5.8 | a5.4 g5.4 e5.8 | f5.4 e5.4 d5.4 a4.4 | b4.12 r.4"
    c = "g5.8 bb5.4 g5.4 | f5.12 e5.4 | d5.8 bb4.4 d5.4 | e5.8 c5.8"
    for n, m, p in (("v1", v1, A), ("v2", v2, A), ("fl", fl, B), ("c", c, C)): lint(n, m, p)
    s = Song("base_calma", 92, 36, swing=0.32, loud=-21, warm=9000)
    s.add(VIBRA, join(v1, v2, rest(8), v1, c), -22, 0.25, 0.4, 150, vel=78, tag="vibrafono"); s.add(FLAUTO, join(rest(16), fl, rest(8), transp(c, 0)), -23.5, -0.25, 0.45, 250, vel=80, tag="flauto")
    s.add(RHODES, stabs(ch, "x-----..x--...x-", 53, 72, 4, 0.8), -22.5, -0.1, 0.25, 120, vel=74, tag="rhodes"); s.add(FRETLESS, bass(ch, "R-----.R 5---o-a-".replace(" ", "")), -20.5, 0, 0.05, 40, 2600, vel=84, tag="basso")
    s.add(ARCHI_LENTI, join(rest(16), pad(B, 57, 76, 3), pad(A, 57, 76, 3), pad(C, 60, 79, 3)), -28, 0.4, 0.5, 200, 6000, tag="archi"); s.add(JAZZ, join(rest(8), stabs(" ".join([A, B, A, C]), "....x.......x.x.", 55, 70, 3, 0.75)), -28, 0.55, 0.2, 200, tag="chitarra")
    s.add(KIT_SPAZZOLE, drums(36, ("d", "x...x.x.x...x.x."), ("p", "....x.......x..."), ("k", "x.......o.x....."), ("s", "....o..o....o..."), ("v", "..o...o...o...o.")), -27, 0, 0.18, 60, air=6, tag="spazzole"); return s
@song
def base_officina():
    """turno di giorno: funk con chitarra col wah, clavinet e fiati"""
    A = "Dm7 G7 Dm7 G7"; B = "Bb6 C7 Dm7 Dm7 Bb6 C7 F6 A7"; ch = " ".join([A, A, A, B, A, A])
    r1 = "d4.2 r.1 d4.1 f4.2 g4.1 a4.1 r.4 c5.2 a4.2 | b4.3 a4.1 g4.4 r.8 | d4.2 r.1 d4.1 f4.2 g4.1 a4.1 r.4 d5.2 c5.2 | b4.3 g4.1 b4.4 d5.8"
    r2 = "a4.6 c5.2 d5.4 f5.4 | d5.3 b4.1 g4.4 r.8 | a4.6 c5.2 d5.4 a5.4 | g5.3 f5.1 d5.4 b4.8"; m = "d5.4 f5.4 g5.6 f5.2 | e5.4 c5.4 e5.8 | f5.6 e5.2 d5.4 a4.4 | d5.12 r.4 | d5.4 f5.4 g5.6 bb5.2 | c6.4 bb5.4 g5.8 | a5.6 f5.2 c5.8 | e5.8 c#5.4 a4.4"
    for n, q, p in (("r1", r1, A), ("r2", r2, A), ("m", m, B)): lint(n, q, p)
    s = Song("base_officina", 104, 28, swing=0.12, loud=-20.5, warm=9500)
    s.add(SAX, join(rest(4), r1, rest(4), rest(8), r2, rest(4)), -22, 0.2, 0.25, 140, vel=84, tag="sax"); s.add(TROMBE, join(rest(12), m, rest(8)), -23, -0.2, 0.3, 200, vel=78, tag="tromba"); s.add(ORGANO, join(rest(8), pad(A + " " + B, 57, 74, 3), pad(A + " " + A, 57, 74, 3)), -28, 0.45, 0.25, 180, 5000, tag="organo")
    s.add(CLAV, stabs(ch, "x..x.x..x.xx..x.", 50, 67, 3), -25, -0.5, 0.1, 160, tag="clavinet"); s.add(STOPPATA, stabs(ch, "..xx..x...xx..xx", 57, 72, 2, 0.9), -27, 0.6, 0.12, 300, 6000, tag="wah")
    s.add(OTTONI, join(rest(8), stabs(A, "......X-......x.", 58, 74, 3), rest(8), stabs(A, "..x.......X-..x.", 58, 74, 3), rest(4)), -26, 0.1, 0.25, 180, tag="fiati"); s.add(BASSO, bass(ch, "R-.R..7oR-.R5.7a"), -19.5, 0, 0.03, 40, 3000, tag="basso"); s.add(VIBRA, join(rest(24), r1), -26, 0.3, 0.35, tag="vibrafono")
    s.add(KIT, drums(28, ("k", "X..x..x...x..x.."), ("s", "....x..o.o..x..o"), ("h", "x.x.x.x.x.x.x.x."), ("H", "..............x.", list(range(3, 28, 4))), ("b", "..x....x..x....."), ("G", "x...x..x....x...")), -23, 0, 0.12, 40, air=9, tag="batteria"); return s
@song
def base_ombre():
    """gli ultimi mesi: archi bassi, arpa, un corno lontano"""
    A = "Cm Abmaj7 Fm G7sus:8 G7:8"; B = "Ab Bb Cm Eb/Bb Ab Fm Dm7b5 G7"; ch = " ".join([A, A, B, A]); h = "g4.8 c5.4 d5.4 | eb5.12 c5.4 | ab4.8 f4.4 ab4.4 | g4.8 b4.8"; o = "c5.6 eb5.2 ab5.8 | f5.6 d5.2 bb4.8 | g5.6 eb5.2 c5.8 | bb4.4 g4.4 eb5.8 | ab5.6 g5.2 eb5.8 | f5.4 ab5.4 c5.8 | d5.4 f5.4 ab4.8 | b4.8 g4.8"
    lint("h", h, A); lint("o", o, B); s = Song("base_ombre", 78, 20, loud=-21.5, warm=8000)
    s.add(CORNI, join(rest(4), h, rest(8), transp(h, 0)), -22, 0.2, 0.6, 110, vel=72, tag="corno"); s.add(OBOE, join(rest(8), o, rest(4)), -23, -0.25, 0.5, 220, vel=76, tag="oboe"); s.add(ARPA, arp(ch, "0 1 2 3 4 3 2 1", 2, 55, 74, 4, 0.8, 4), -25, 0.35, 0.5, 100, tag="arpa")
    s.add(CELLO, bass(ch, "R---..R-5---..R-", 36), -23, -0.2, 0.35, 50, tag="celli"); s.add(ARCHI_LENTI, pad(ch, 55, 75, 4), -25, 0, 0.55, 160, 6500, tag="archi"); s.add(RHODES, join(rest(8), stabs(B + " " + A, "x-------........", 55, 72, 4, 0.7)), -27, 0.1, 0.4, tag="rhodes"); s.add(FRETLESS, bass(ch, "R-----------5---"), -23, 0, 0.1, 38, 1800, tag="basso")
    s.add(KIT_ORCH, drums(20, ("k", "x..........o....")), -32, 0, 0.5, tag="cassa"); return s

# ---------------------------------------------------------------- allarme e battaglia
@song
def allarme():
    ch = "Em Em C B7 Em Em Am B7 " * 2; ch += "C D Em Em C D B7 B7"; ost = "e3.2' e3.1' e3.1' g3.2' e3.2' bb3.2' a3.2' g3.2' e3.2' | "
    lead = "r.16 | r.16 | r.16 | r.16 | e5.6! d5.2 b4.8 | g4.6 a4.2 b4.8 | c5.6 b4.2 a4.4 e5.4 | d#5.8 f#5.8 | " + "e5.6! d5.2 b4.8 | g5.6 f#5.2 e5.8 | e5.4 d5.2 c5.2 g4.8 | f#5.8 d#5.4 b4.4 | e5.6! d5.2 b4.8 | g4.6 a4.2 b4.8 | c5.6 b4.2 a4.4 e5.4 | d#5.8 f#5.8 | c5.3! c5.1 e5.4 g5.8 | d5.3! d5.1 f#5.4 a5.8 | b5.12 g5.4 | e5.16 | c5.3! c5.1 e5.4 g5.8 | d5.3! d5.1 f#5.4 a5.8 | b5.8! a5.4 f#5.4 | d#5.2! d#5.2 f#5.2 f#5.2 a5.2 a5.2 b5.4"
    lint("allarme", lead, ch); s = Song("allarme", 148, 24, loud=-16.5)
    s.add(ARCHI, octaves(bass(ch, "R.RR3.R.5.5R3.R.", 52), 12), -21, -0.4, 0.2, 160, tag="archi"); s.add(CELLO, bass(ch, "R.RR3.R.5.5R3.R.", 40), -21.5, 0.3, 0.15, 60, tag="celli")
    s.add(TROMBE, lead, -19.5, -0.2, 0.3, 180, tag="trombe"); s.add(CORNI, join(rest(8), transp("|".join(lead.split("|")[8:]), -12)), -21, 0.25, 0.3, 110, tag="corni"); s.add(OTTONI, stabs(ch, "X--.......x.x...", 52, 69, 3), -22, 0.15, 0.25, 120, tag="colpi"); s.add(TROMBONI, bass(ch, "R-------R---5---", 40), -23, 0.35, 0.25, 70, tag="tromboni")
    s.add(PLETTRO, bass(ch, "R.RRo.R.R.RRo.5a"), -20, 0, 0.03, 38, 3000, tag="basso"); s.add(STOPPATA, stabs(ch, "x.xxx.x.x.xxx.x.", 52, 67, 2, 0.9), -27, 0.6, 0.08, 250, 5200, tag="chitarra"); s.add(TREMOLO, join(rest(16), pad("C D Em Em C D B7 B7", 64, 81, 3)), -25, -0.3, 0.4, 250, tag="tremolo")
    f = [7, 15, 23]; n = [b for b in range(24) if b not in f]; s.add(KIT, drums(24, ("k", "X...x.x.X...x.x.", n), ("s", "..xo..xoX.xo..xx", n), ("h", "x.x.x.x.x.x.x.x.", n), ("C", "X...............", [0, 4, 8, 12, 16, 20]), ("s", "XoxoXoxoXxxxXXXX", f), ("k", "X...X...X...X...", f)), -19, 0, 0.12, 40, air=9, tag="batteria"); s.add(TIMPANI, bass(ch, "R-..............", 40), -25, 0, 0.35, tag="timpani"); return s
@song
def sortita():
    A = "Am G F E7 Am C Dm:8 E7:8 Am"; B = "F G C Am F G Am E7"; intro = "Am Am F E7"
    m1 = "a4.3! a4.1 c5.2 e5.2 d5.4 c5.4 | b4.3 b4.1 d5.4 g5.8 | f5.3 e5.1 c5.4 a4.4 c5.4 | b4.8 g#4.4 e4.4 | a4.3! a4.1 c5.2 e5.2 a5.6 g5.2 | e5.3 d5.1 c5.4 g4.8 | f5.4 d5.4 e5.4 g#4.4 | a4.12 r.4"
    m2 = "a5.3! g5.1 e5.4 c5.4 e5.4 | d5.3 e5.1 g5.4 b4.8 | c5.3 d5.1 f5.4 a5.4 c6.4 | b5.8 g#5.4 e5.4 | a5.3! g5.1 e5.4 c5.4 e5.4 | g5.3 e5.1 c5.4 g5.8 | f5.4 a5.4 g#5.4 b5.4 | a5.12 r.4"
    b1 = "c5.4! f5.4 a5.6 g5.2 | b4.4 d5.4 g5.8 | e5.4! g5.4 c6.6 b5.2 | a5.12 e5.4 | f5.4! a5.4 c6.6 a5.2 | b5.4 g5.4 d5.8 | c5.3 d5.1 e5.4 a5.8 | g#5.8 b5.8"
    for n, q, p in (("m1", m1, A), ("m2", m2, A), ("b1", b1, B)): lint(n, q, p)
    ch = " ".join([intro, A, A, B, B]); s = Song("sortita", 158, 36, loud=-15.5); i = "e5.2! e5.1' e5.1' a5.4 r.8 | e5.2! e5.1' e5.1' c6.4 r.8 | f5.2! f5.1' f5.1' a5.4 c6.4 r.4 | b5.4! g#5.4 e5.8"
    run = "a4.1 b4.1 c5.1 d5.1 e5.1 d5.1 c5.1 b4.1 a4.1 b4.1 c5.1 d5.1 e5.1 g5.1 a5.1 g5.1 | g4.1 a4.1 b4.1 c5.1 d5.1 c5.1 b4.1 a4.1 g4.1 a4.1 b4.1 d5.1 g5.1 f5.1 e5.1 d5.1 | f4.1 g4.1 a4.1 c5.1 f5.1 e5.1 d5.1 c5.1 a4.1 c5.1 d5.1 f5.1 a5.1 g5.1 f5.1 e5.1 | e5.1 d5.1 b4.1 g#4.1 e4.1 g#4.1 b4.1 d5.1 e5.1 f5.1 e5.1 d5.1 b4.1 d5.1 e5.1 g#5.1"
    run = run + " | " + "a4.1 b4.1 c5.1 d5.1 e5.1 d5.1 c5.1 b4.1 a4.1 b4.1 c5.1 d5.1 e5.1 g5.1 a5.1 g5.1 | g4.1 a4.1 c5.1 d5.1 e5.1 d5.1 c5.1 a4.1 g4.1 a4.1 c5.1 e5.1 g5.1 e5.1 d5.1 c5.1 | d5.1 e5.1 f5.1 a5.1 d5.1 f5.1 a5.1 f5.1 e5.1 f5.1 g#5.1 b5.1 g#5.1 e5.1 d5.1 b4.1 | a4.4! a5.4! r.8"
    s.add(TROMBE, join(i, m1, rest(8), b1, b1), -18.5, -0.2, 0.25, 180, tag="trombe"); s.add(CORNI, join(rest(12), transp(m2, -12), transp(b1, -12), transp(b1, -12)), -20.5, 0.25, 0.3, 110, tag="corni"); s.add(ARCHI, join(rest(4), run, m2, pad(B, 65, 84, 3), b1), -21, -0.45, 0.3, 220, tag="archi")
    s.add(OTTONI, stabs(ch, "X...x..x....x...", 53, 70, 3), -23, 0.15, 0.2, 140, tag="colpi"); s.add(STOPPATA, stabs(ch, "x.xxx.xxx.xxx.xx", 52, 69, 3, 0.9), -25, 0.6, 0.08, 250, 5500, tag="wah"); s.add(OVER, join(rest(20), stabs(B + " " + B, "X-----X---X-----", 41, 57, 2)), -25, -0.6, 0.1, 110, 5000, drive=1.0, tag="chitarra")
    s.add(PLETTRO, bass(ch, "R-Ro-oR-Ro-oR-5a"), -19, 0, 0.03, 38, 3200, tag="basso"); s.add(SINT, join(rest(28), arp(B, "0 1 2 3 2 1 2 3", 1, 72, 90, 4, 0.8)), -29, 0.4, 0.25, 400, 7000, tag="sintetizzatore")
    f = [3, 11, 19, 27, 35]; n = [b for b in range(36) if b not in f]; s.add(KIT, drums(36, ("k", "X.x...x.X.x..x..", n), ("s", "....X..o....X.o.", n), ("h", "x.x.x.x.x.x.x.x.", n[:17]), ("d", "x.x.x.x.x.x.x.x.", n[17:]), ("D", "....x.......x...", n[17:]), ("C", "X...............", [0, 4, 12, 20, 28]), ("k", "X...X...X...X...", f), ("s", "X.xxX.xx........", f), ("t", "........Xx......", f), ("l", "..........XxXxXx", f)), -18, 0, 0.1, 38, air=9, tag="batteria"); return s
@song
def aggancio():
    """i pezzi si cercano: la stessa chiamata sale di tono fino a unirsi"""
    ch = "Cm Cm Ab Bb  Dm Dm Bb C  Em Em C D  F# F# E F#7sus  Bm G A F#7  Bm G Ab G7"; call = lambda k: transp("r.16 | c5.2! bb4.2 c5.4! g5.8! | r.4 eb5.4 c5.4 ab4.4 | d5.4 f5.4 bb5.8", k)
    fin = "f#5.2! e5.2 f#5.4! c#6.8! | a#5.12 f#5.4 | g#5.3 f#5.1 e5.4 b5.8 | c#6.8 f#5.8 | b5.2! a5.2 b5.4 f#5.8 | d5.4 g5.4 b5.8 | c#6.3 b5.1 a5.4 e5.8 | f#5.4 a#5.4 c#6.8 | b5.2! a5.2 b5.4 f#5.8 | d5.4 g5.4 b5.8 | c6.4! ab5.4 eb5.8 | d5.4 g5.4 b4.8"
    lint("aggancio", fin, " ".join(ch.split()[12:])); s = Song("aggancio", 138, 24, loud=-16)
    s.add(TROMBE, join(call(0), call(2), call(4), fin), -19, -0.2, 0.3, 180, tag="trombe"); s.add(CORNI, join(rest(12), transp(fin, -12)), -20, 0.25, 0.3, 110, tag="corni"); s.add(ARCHI, arp(ch, "0 1 2 3 2 1 2 3", 1, 60, 79, 4, 0.9), -22, -0.4, 0.25, 220, tag="archi"); s.add(CORO, join(rest(12), pad(" ".join(ch.split()[12:]), 58, 76, 3)), -24, 0, 0.5, 200, tag="coro")
    s.add(TROMBONI, bass(ch, "R-----R-R-----5-", 40), -22, 0.3, 0.25, 70, tag="tromboni"); s.add(PLETTRO, bass(ch, "R.R.R.R.R.R.R.RR"), -20, 0, 0.03, 38, 2800, tag="basso"); s.add(TIMPANI, bass(ch, "R-R.R-..R-..RRRR", 40), -24, 0, 0.35, tag="timpani"); s.add(SINT, arp(ch, "3 2 1 0", 2, 67, 84, 4, 0.8), -29, 0.5, 0.25, 350, 6500, tag="sintetizzatore")
    s.add(CAMPANE, join(rest(12), "f#4.16! | r.16 | r.16 | f#4.16 | b4.16! | r.16 | r.16 | r.16 | b4.16! | r.16 | r.16 | g4.16"), -28, 0.1, 0.5, tag="campane")
    s.add(KIT, drums(24, ("k", "X.......X.......", list(range(0, 4))), ("s", "x.xxx.xxx.xxx.xx", list(range(0, 4))), ("k", "X...X...X...X...", list(range(4, 12))), ("s", "xoxxxoxxxoxxxxxx", list(range(4, 11))), ("s", "xxxxxxxxXXXXXXXX", [11]), ("k", "X..xx.x...x.x...", list(range(12, 23))), ("s", "....X..o.o..X.o.", list(range(12, 23))), ("h", "x.x.x.x.x.x.x.x.", list(range(12, 23))), ("C", "X...............", [0, 4, 8, 12, 16, 20]), ("s", "X.xxX.xxXxxxXXXX", [23]), ("k", "X...X...X...X...", [23])), -19, 0, 0.12, 40, air=9, tag="batteria"); return s
BOSS_CH = "Cm Cm Db Cm Cm Ab Fm G7 Cm Cm Db Cm Ab Bb G7 Cm Fm Fm Cm Cm Db Db G7 G7 Ab Bb Cm Eb Fm Ab G7 G7"
@song
def boss():
    m = "c4.6! c4.2 eb4.4 g4.4 | f4.4 eb4.4 c4.8 | db4.6! f4.2 ab4.8 | g4.8 eb4.4 c4.4 | c4.6! c4.2 eb4.4 g4.4 | ab4.6 g4.2 eb4.8 | f4.4 ab4.4 c5.8 | b4.8 g4.8 | c5.6! c5.2 eb5.4 g5.4 | f5.4 eb5.4 c5.8 | db5.6! f5.2 ab5.8 | g5.8 eb5.4 c5.4 | c5.4 eb5.4 ab5.8 | d5.4 f5.4 bb5.8 | b5.6 g5.2 d5.8 | c5.12 r.4"
    l = "f5.6! eb5.2 c5.4 ab4.4 | c5.12 f4.4 | eb5.6! d5.2 c5.4 g4.4 | c5.12 r.4 | f5.6! eb5.2 db5.4 ab4.4 | f5.8 ab5.8 | g5.6 f5.2 d5.4 b4.4 | d5.8 g5.8 | c5.3! c5.1 eb5.4 ab5.8 | d5.3! d5.1 f5.4 bb5.8 | g5.3! g5.1 c6.4 eb5.8 | bb5.8 g5.8 | ab5.6 g5.2 f5.8 | eb5.4 c5.4 ab4.8 | b4.4 d5.4 g5.8 | f5.2 f5.2 d5.2 d5.2 b4.2 b4.2 g4.4"
    lint("boss", m + " | " + l, BOSS_CH); s = Song("boss", 150, 32, loud=-15)
    s.add(TROMBONI, join(m, transp(l, -12)), -18.5, 0.2, 0.25, 70, tag="tromboni"); s.add(CORNI, join(m, transp(l, -12)), -21, -0.25, 0.3, 90, tag="corni"); s.add(TROMBE, join(rest(8), "|".join(m.split("|")[8:]), l), -20, -0.15, 0.3, 180, tag="trombe")
    s.add(DISTORTA, bass(BOSS_CH, "R-..R.R-..R-..Ra", 36), -22, -0.55, 0.06, 90, 4800, tag="chitarra sx"); s.add(DISTORTA, stabs(BOSS_CH, "X-..x.X-..X-....", 43, 58, 2), -23, 0.55, 0.06, 110, 4800, tag="chitarra dx")
    s.add(ARCHI, bass(BOSS_CH, "R.RR5.R.3.RR5.3.", 60), -23, -0.3, 0.2, 200, tag="archi"); s.add(CELLO, bass(BOSS_CH, "R.RR5.R.3.RR5.3.", 36), -23, 0.3, 0.12, 55, tag="celli"); s.add(PLETTRO, bass(BOSS_CH, "R-RRR.R-RRR-R.Ra"), -19, 0, 0.03, 36, 2800, tag="basso"); s.add(TIMPANI, bass(BOSS_CH, "R-......R-..R-R-", 40), -24, 0, 0.35, tag="timpani")
    f = [7, 15, 23, 31]; n = [b for b in range(32) if b not in f]; s.add(KIT_POWER, drums(32, ("k", "X.xX..x.X.x...x.", n), ("s", "....X.......X..o", n), ("h", "x.x.x.x.x.x.x.x.", n[:14]), ("d", "x.x.x.x.x.x.x.x.", n[14:]), ("C", "X...............", [0, 4, 8, 12, 16, 20, 24, 28]), ("k", "X..xX..xX..xX.X.", f), ("s", "..xx..xx........", f), ("t", "........XxXx....", f), ("l", "............XXXX", f)), -18, 0, 0.12, 36, air=9, tag="batteria"); return s
@song
def boss_furia():
    """da suonare SOPRA boss (stessa lunghezza) quando il Colpo Finale è pronto: tema del Robot in do minore, coro, doppia cassa"""
    c = "c5.2! bb4.2 c5.4! g5.8! | eb5.3 d5.1 c5.4 g4.8 | f5.2! eb5.2 f5.4 ab5.8 | g5.12 r.4 | c5.2! bb4.2 c5.4! g5.8! | ab5.3 g5.1 eb5.4 c5.8 | f5.2! g5.2 ab5.4 c6.8 | b5.12 r.4 | c6.2! bb5.2 c6.4! g5.8! | eb5.3 d5.1 c5.4 g5.8 | ab5.2! f5.2 db5.4 f5.8 | g5.12 r.4 | c5.2! d5.2 eb5.4 ab5.8 | bb5.3 ab5.1 f5.4 d5.8 | b5.4 g5.4 d5.4 f5.4 | c5.12 r.4"
    d = "ab5.2! g5.2 ab5.4! c6.8! | f5.12 r.4 | g5.2! f5.2 g5.4! c6.8! | eb5.12 r.4 | ab5.2! g5.2 ab5.4! db6.8! | f5.12 r.4 | g5.3 a5.1 b5.4 d6.8 | b5.12 r.4 | c6.3! bb5.1 ab5.4 eb5.8 | d5.3! f5.1 bb5.4 d6.8 | c6.3! bb5.1 g5.4 eb5.8 | bb5.3 g5.1 eb5.4 g5.8 | ab5.3! g5.1 f5.4 c6.8 | ab5.4 c6.4 eb6.8 | d6.8! b5.8 | g5.2 g5.2 b5.2 b5.2 d6.2 d6.2 g5.4"
    lint("furia", c + " | " + d, BOSS_CH); s = Song("boss_furia", 150, 32, loud=-18.5)
    s.add(TROMBE, join(c, d), -19, 0.2, 0.35, 220, tag="trombe"); s.add(CORO, pad(BOSS_CH, 60, 79, 4), -20, 0, 0.55, 220, tag="coro"); s.add(ARCHI, arp(BOSS_CH, "3 2 1 0 1 2 3 2", 1, 67, 86, 4, 0.95), -22, -0.4, 0.3, 300, tag="archi"); s.add(GLOCK, transp(join(c, d), 12), -31, 0.4, 0.3, tag="campanelli"); s.add(ORGANO, pad(BOSS_CH, 57, 74, 3), -27, -0.2, 0.3, 200, 5000, tag="organo")
    s.add(KIT_POWER, drums(32, ("k", "x.x.x.x.x.x.x.x."), ("j", "x.x.x.x.x.x.x.x."), ("s", "......o.......xx")), -24, 0, 0.12, 60, air=9, tag="percussioni"); return s
@song
def boss_finale():
    """l'Imperatore e il Robot nero: organo, coro e il tema rovesciato"""
    A = "Dm Eb Dm A7 Dm Bb Gm A7"; B = "Bb C Dm F Gm Bb Eb A7"; C = "Dm Dm Eb Eb Gm Gm A7 A7"; ch = " ".join([A, A, B, C]); m = "a5.2! bb5.2 a5.4 d5.8 | g5.3 f5.1 eb5.4 bb4.8 | a4.2! d5.2 f5.4 a5.8 | g5.8 e5.4 c#5.4 | a5.2! bb5.2 a5.4 d5.8 | f5.3 eb5.1 d5.4 bb4.8 | g4.2 bb4.2 d5.4 g5.8 | e5.8 c#5.4 a4.4"
    lint("fin m", m, A); b = "d5.2! c5.2 d5.4! bb5.8! | g5.3 f5.1 e5.4 c5.8 | a5.2! g5.2 a5.4 d6.8 | c6.3 bb5.1 a5.4 f5.8 | bb5.2! a5.2 bb5.4 g5.8 | f5.3 eb5.1 d5.4 f5.8 | g5.4 bb5.4 eb6.8 | e5.4 a5.4 c#6.8"; lint("fin b2", b, B)
    s = Song("boss_finale", 154, 32, loud=-14.5); s.add(ORGANO_CHIESA, join(pad(A, 50, 72, 4), pad(A + " " + B, 50, 72, 4), pad(C, 50, 72, 4)), -22, 0, 0.45, 60, tag="organo"); s.add(CORO, join(rest(8), pad(A + " " + B + " " + C, 57, 77, 4)), -21, 0, 0.55, 200, tag="coro")
    s.add(TROMBE, join(rest(8), m, b, rest(8)), -19, -0.2, 0.3, 180, tag="trombe"); s.add(TROMBONI, join(transp(m, -12), transp(m, -12), transp(b, -12), bass(C, "R---5---o---5---", 40)), -19.5, 0.25, 0.25, 70, tag="tromboni"); s.add(CORNI, join(rest(16), transp(b, -12), "a4.2! bb4.2 a4.4 d4.8 | r.16 | bb4.2! c5.2 bb4.4 eb4.8 | r.16 | d5.2! eb5.2 d5.4 g4.8 | r.16 | e5.2! f5.2 e5.4 a4.8 | c#5.4 e5.4 g5.8"), -20.5, -0.3, 0.35, 100, tag="corni")
    s.add(ARCHI, arp(ch, "0 1 2 3 4 3 2 1", 1, 60, 79, 4, 0.95), -22, -0.4, 0.25, 220, tag="archi"); s.add(DISTORTA, stabs(ch, "X-x.X-x.X-x.X-xx", 38, 55, 2), -22, 0.55, 0.06, 90, 4800, tag="chitarra"); s.add(DISTORTA, bass(ch, "R.RRR.RRR.RRR.Ra", 38), -23, -0.55, 0.06, 90, 4500, tag="chitarra sx"); s.add(PLETTRO, bass(ch, "R.RRR.RRR.RRR.Ra"), -19.5, 0, 0.03, 36, 2800, tag="basso"); s.add(TIMPANI, bass(ch, "R-..R-..R-R-R-R-", 40), -23.5, 0, 0.35, tag="timpani"); s.add(CAMPANE, join("d4.16! | r.16 | r.16 | a3.16 | d4.16! | r.16 | r.16 | a3.16", rest(16), "d4.16! | r.16 | eb4.16! | r.16 | g4.16! | r.16 | a4.16! | r.16"), -27, 0.1, 0.55, tag="campane")
    f = [7, 15, 23, 31]; n = [k for k in range(32) if k not in f]; s.add(KIT_POWER, drums(32, ("k", "X.xxX.xxX.xxX.xx", n), ("s", "....X.......X...", n), ("d", "x...x...x...x...", n), ("C", "X...............", list(range(0, 32, 4))), ("k", "X.X.X.X.X.X.X.X.", f), ("s", "xxxxxxxx....XXXX", f), ("t", "........Xx......", f), ("l", "..........Xx....", f)), -18, 0, 0.12, 36, air=9, tag="batteria"); return s

@song
def imperatore():
    """la seconda forma dell'Imperatore: sopra il suo organo torna, a piena voce, il tema del Robot"""
    C = "Dm Dm Eb Eb Gm Gm A7 A7"; E = "Dm C Bb A7 Dm C Eb A7"; ch = " ".join([C, A_CH, B_CH, E]); low = "d4.2! eb4.2 d4.4 a3.8 | r.16 | eb4.2! f4.2 eb4.4 bb3.8 | r.16 | g4.2! a4.2 g4.4 d4.8 | r.16 | a4.2! bb4.2 a4.4 e4.8 | c#4.4 e4.4 g4.8"
    e = "a5.6! g5.2 f5.4 d5.4 | e5.6 f5.2 g5.8 | f5.6! eb5.2 d5.4 bb4.4 | c#5.8 e5.8 | a5.6! bb5.2 a5.4 f5.4 | g5.6 a5.2 c6.8 | bb5.6! g5.2 eb5.8 | a5.4 g5.4 e5.4 c#5.4"; lint("imp e", e, E); s = Song("imperatore", 162, 32, loud=-14.5)
    s.add(ORGANO_CHIESA, join(pad(C, 50, 74, 4), pad(A_CH, 50, 69, 3), pad(B_CH, 50, 69, 3), pad(E, 50, 74, 4)), -22, 0, 0.45, 60, tag="organo"); s.add(CORO, join(pad(C, 57, 77, 4), rest(8), pad(B_CH, 60, 77, 4), pad(E, 60, 79, 4)), -21, 0, 0.55, 200, tag="coro")
    s.add(TROMBE, join(rest(8), A1, B1, e), -18.5, -0.2, 0.3, 180, tag="trombe"); s.add(TROMBONI, join(low, transp(A1, -12), transp(B1, -12), bass(E, "R---5---o---5---", 40)), -19.5, 0.25, 0.25, 70, tag="tromboni"); s.add(CORNI, join(transp(low, 12), CORSE_A, CONTRO_B, transp(e, -12)), -21, -0.3, 0.35, 100, tag="corni"); s.add(GLOCK, join(rest(8), transp(A1, 12), transp(B1, 12), rest(8)), -31, 0.4, 0.35, tag="campanelli")
    s.add(ARCHI, arp(ch, "0 1 2 3 4 3 2 1", 1, 62, 82, 4, 0.95), -22, -0.4, 0.25, 220, tag="archi"); s.add(DISTORTA, stabs(ch, "X-x.X-x.X-x.X-xx", 38, 55, 2), -22, 0.55, 0.06, 90, 4800, tag="chitarra"); s.add(DISTORTA, bass(ch, "R.RRR.RRR.RRR.Ra", 38), -23, -0.55, 0.06, 90, 4500, tag="chitarra sx"); s.add(PLETTRO, bass(ch, "R.RRR.RRR.RRR.Ra"), -19.5, 0, 0.03, 36, 2800, tag="basso"); s.add(TIMPANI, bass(ch, "R-..R-..R-R-R-R-", 40), -23.5, 0, 0.35, tag="timpani"); s.add(CAMPANE, join("d4.16! | r.16 | eb4.16! | r.16 | g4.16! | r.16 | a4.16! | r.16", rest(16), "d4.16! | r.16 | bb3.16 | a3.16 | d4.16! | r.16 | eb4.16! | a3.16"), -26, 0.1, 0.55, tag="campane")
    f = [7, 15, 23, 31]; n = [k for k in range(32) if k not in f]; s.add(KIT_POWER, drums(32, ("k", "X.xxX.xxX.xxX.xx", n), ("s", "....X.......X...", n), ("d", "x...x...x...x...", n), ("C", "X...............", list(range(0, 32, 4))), ("k", "X.X.X.X.X.X.X.X.", f), ("s", "xxxxxxxx....XXXX", f), ("t", "........Xx......", f), ("l", "..........Xx....", f)), -18, 0, 0.12, 36, air=9, tag="batteria"); return s

# ---------------------------------------------------------------- racconto, vittoria, sconfitta
@song
def storia():
    A = "Am F Dm E7sus:8 E7:8"; B = "F G Am C/G F Dm E7sus E7"; ch = " ".join([A, A, B]); m = "e5.8 c5.4 a4.4 | a4.6 c5.2 f5.8 | d5.6 f5.2 a5.8 | a4.8 g#4.8"; m2 = "a5.8 e5.4 c5.4 | f5.6 a5.2 c6.8 | a5.6 f5.2 d5.8 | e5.8 b4.8"; b = "a4.4 c5.4 f5.8 | b4.4 d5.4 g5.8 | c6.6 b5.2 a5.8 | g5.8 e5.8 | f5.4 a5.4 c5.8 | d5.4 f5.4 a4.8 | b4.8 a4.8 | g#4.16"
    lint("st", m, A); lint("st2", m2, A); lint("stb", b, B); s = Song("storia", 72, 16, loud=-20.5, warm=9000); s.add(OBOE, join(m, rest(4), b), -21, -0.15, 0.55, 220, vel=78, tag="oboe"); s.add(FLAUTO, join(rest(4), m2, b), -23, 0.25, 0.55, 250, vel=78, tag="flauto"); s.add(ARPA, arp(ch, "0 1 2 3 4 5 4 3", 1, 50, 69, 4, 0.75, 6), -24, 0.35, 0.5, 90, tag="arpa"); s.add(ARCHI_LENTI, pad(ch, 55, 76, 4), -24, 0, 0.55, 160, 7000, tag="archi"); s.add(CELLO, bass(ch, "R-----------5---", 36), -23, -0.2, 0.4, 50, tag="celli"); s.add(CORNI, join(rest(8), pad(B, 50, 65, 2, 0.7)), -27, 0.2, 0.6, 100, tag="corni"); return s
@song
def vittoria():
    ch = "D G A D"; m = "d5.2! c#5.2 d5.4! a5.8! | b5.3! b5.1 g5.4 d5.4 g5.4 | a5.3! a5.1 b5.4 c#6.8 | d6.4! d6.2' d6.2' d6.8!"; lint("vit", m, ch); s = Song("vittoria", 138, 4, loop=False, loud=-15, tail=2.6)
    s.add(TROMBE, m, -18, -0.2, 0.35, 180, tag="trombe"); s.add(CORNI, transp(m, -12), -20, 0.25, 0.35, 110, tag="corni"); s.add(OTTONI, stabs(ch, "X---x.x.X-------", 55, 74, 3), -22, 0.1, 0.3, 140, tag="fiati"); s.add(ARCHI, "d5.1 e5.1 f#5.1 g5.1 a5.1 b5.1 c#6.1 d6.1 a5.8 | g5.1 a5.1 b5.1 c6.1 d6.1 c6.1 b5.1 a5.1 g5.8 | a5.1 b5.1 c#6.1 d6.1 e6.1 d6.1 c#6.1 b5.1 a5.1 b5.1 c#6.1 d6.1 e6.4 | d6+a5+f#5.16!", -21, -0.4, 0.4, 220, tag="archi"); s.add(GLOCK, transp(m, 12), -29, 0.4, 0.4, tag="campanelli"); s.add(PLETTRO, join(bass("D G A", "R-RRo-RRR-RRo-5a"), "d2.4! d2.2 d2.2 d2.8"), -19, 0, 0.03, 38, 3000, tag="basso"); s.add(TIMPANI, "d2.4! r.4 a2.4 r.4 | g2.4! r.4 d2.4 r.4 | a2.2 a2.2 a2.2 a2.2 a2.1 a2.1 a2.1 a2.1 a2.1 a2.1 a2.1 a2.1 | d2.4! d2.2 d2.2 d2.8!", -22, 0, 0.4, tag="timpani"); s.add(CORO, pad(ch, 57, 76, 3), -25, 0, 0.55, 200, tag="coro")
    s.add(KIT, drums(4, ("k", "X..xx.x...x.x...", [0, 1]), ("s", "....X..o.o..X.xx", [0, 1]), ("s", "XoxoXoxoXxxxXXXX", [2]), ("k", "X...X...X...X...", [2]), ("k", "X...x.x.X.......", [3]), ("s", "X...x.x.X.......", [3]), ("C", "X.......X.......", [3]), ("C", "X...............", [0])), -18, 0, 0.15, 38, air=9, tag="batteria"); return s
@song
def sconfitta():
    ch = "Dm Bb Gm:8 A7:8 Dm"; m = "d5.4! c5.4 a4.8 | f4.4 g4.4 bb4.8 | g4.4 bb4.4 a4.4 c#4.4 | d4.16"; lint("sco", m, ch); s = Song("sconfitta", 80, 4, loop=False, loud=-17.5, tail=3.0, warm=8000); s.add(CORNI, m, -19, 0.2, 0.55, 90, tag="corni"); s.add(TROMBONI, bass(ch, "R-------5-------", 36), -20, -0.2, 0.45, 60, tag="tromboni"); s.add(ARCHI_LENTI, pad(ch, 55, 74, 4), -21, 0, 0.55, 140, 7000, tag="archi"); s.add(CELLO, bass(ch, "R---------------", 36), -21, 0.2, 0.4, 45, tag="celli"); s.add(TIMPANI, "d2.4! r.12 | bb2.4 r.12 | g2.4 r.4 a2.1 a2.1 a2.1 a2.1 a2.1 a2.1 a2.1 a2.1 | d2.16!", -22, 0, 0.5, tag="timpani"); s.add(OBOE, "r.16 | r.8 d5.8 | r.8 e5.8 | f5.8 d5.8", -25, 0.3, 0.55, 220, tag="oboe"); return s
@song
def finale():
    """i titoli di coda: il tema in maggiore, lento e largo"""
    A = "D G A D Bm F#m G A7"; B = "D A Bm F#m G D G:8 A:8 D"; ch = " ".join([A, B, B]); a = "d4.3 d4.1 f#4.4 a4.6 g4.2 | g4.3 f#4.1 g4.4 b4.8 | a4.3 a4.1 c#5.4 e5.6 d5.2 | d5.12 r.2 a4.2 | b4.3 b4.1 d5.4 f#5.6 e5.2 | c#5.3 b4.1 a4.4 c#5.8 | b4.4 d5.4 g5.6 f#5.2 | e5.8 c#5.4 a4.4"
    b = "d5.2! c#5.2 d5.4! a5.8! | e5.3 d5.1 c#5.4 a4.8 | b4.2! c#5.2 d5.4 f#5.8 | c#5.3 b4.1 a4.4 f#4.8 | g5.2! f#5.2 g5.4! b5.8! | a5.3 g5.1 f#5.4 d5.8 | d5.3! d5.1 g5.4 a5.3! a5.1 e5.4 | d5.12 r.4"; b2 = b.rsplit("|", 1)[0] + "| d6.16!"; lint("fin a", a, A); lint("fin b", b, B)
    s = Song("finale", 96, 24, loop=False, loud=-16, tail=3.5); s.add(CORNI, join(a, transp(b, -12), transp(b2, -12)), -19, 0.2, 0.45, 100, tag="corni"); s.add(FLAUTO, join(transp(a, 12), rest(16)), -24, -0.3, 0.45, 250, tag="flauto"); s.add(TROMBE, join(rest(8), b, b2), -19.5, -0.15, 0.4, 180, tag="trombe"); s.add(ARCHI, join(pad(A, 60, 79, 3), octaves(pad(B, 60, 76, 3), 12), octaves(pad(B, 60, 76, 3), 12)), -20.5, -0.35, 0.45, 200, tag="archi"); s.add(ARPA, arp(ch, "0 1 2 3 4 5 6 7 7 6 5 4 3 2 1 0", 1, 50, 67, 4, 0.8, 4), -25, 0.4, 0.45, 90, tag="arpa"); s.add(CORO, join(rest(16), pad(B, 60, 79, 4)), -21.5, 0, 0.6, 200, tag="coro"); s.add(CELLO, bass(ch, "R-------5---R---", 36), -21, 0.25, 0.35, 45, tag="celli"); s.add(FRETLESS, bass(ch, "R-----R-5---R-a-"), -21, 0, 0.05, 38, 2200, tag="basso"); s.add(GLOCK, join(rest(16), transp(b2, 12)), -29, 0.4, 0.45, tag="campanelli"); s.add(TIMPANI, join(rest(7), "r.8 a2.1 a2.1 a2.1 a2.1 a2.1 a2.1 a2.1 a2.1", bass(B + " " + B, "R-..........5-R-", 40)), -24, 0, 0.45, tag="timpani")
    s.add(KIT, drums(24, ("k", "x.......x.x.....", list(range(8, 23))), ("s", "....x.......x...", list(range(8, 23))), ("h", "x.x.x.x.x.x.x.x.", list(range(8, 23))), ("C", "X...............", [8, 16, 23]), ("k", "X...............", [23]), ("s", "xxxxxxxxXXXXXXXX", [7])), -21, 0, 0.2, 38, air=9, tag="batteria"); return s

# ---------------------------------------------------------------- squilli: pochi secondi, vanno fra gli effetti
def squillo(name, bpm, bars, loud, tail, *parts, warm=13000):
    s = Song(name, bpm, bars, loop=False, loud=loud, tail=tail, warm=warm); [s.add(*p[:2], **p[2]) for p in parts]; return s
@song
def squillo_potenzia(): return squillo("squillo_potenzia", 150, 1, -21, 0.9, (RHODES, "d4.1 f#4.1 a4.1 d5.1 f#5.1 a5.1 d6.10", dict(db=-20, rev=0.3)), (GLOCK, "r.4 f#5.1 a5.1 d6.10", dict(db=-26, rev=0.4)), (OTTONI, "r.6 d4+a4+f#5.10", dict(db=-23, rev=0.3)), (BASSO, "d2.2 r.4 d2.10", dict(db=-22)))
@song
def squillo_ricerca(): return squillo("squillo_ricerca", 132, 2, -20, 1.2, (VIBRA, "bb4.2 d5.2 f5.2 a5.2 c6.8 | r.4 d6.12", dict(db=-20, rev=0.45)), (ARCHI, "bb4+d5+f5.8 c5+e5+g5.8 | d5+f#5+a5.16", dict(db=-22, rev=0.45)), (GLOCK, "r.8 g5.2 c6.2 e6.2 g6.2 | a6.16", dict(db=-28, rev=0.4)), (CORNI, "bb3+f4.8 c4+g4.8 | d4+a4.16", dict(db=-23, rev=0.4)), (FRETLESS, "bb2.8 c3.8 | d3.16", dict(db=-22)))
@song
def squillo_recluta(): return squillo("squillo_recluta", 126, 1, -22, 0.8, (FLAUTO, "a4.2 c5.2 f5.4 a5.8", dict(db=-21, rev=0.35)), (RHODES, "f4+a4+c5.4 r.4 f4+a4+e5.8", dict(db=-22, rev=0.3)), (BASSO, "f2.4 c3.4 f2.8", dict(db=-23)))
@song
def squillo_evento(): return squillo("squillo_evento", 116, 1, -19, 1.3, (OTTONI, "c4+f#4+b4.2! r.2 c4+f#4+b4+eb5.12!", dict(db=-19, rev=0.35)), (TIMPANI, "c2.2! r.2 c2.1 c2.1 c2.1 c2.1 c2.8!", dict(db=-21, rev=0.4)), (TREMOLO, "r.4 b5+c6.12", dict(db=-25, rev=0.4)), (CBASSI, "c2.2 r.2 c2.12", dict(db=-22, rev=0.2)))
@song
def squillo_missione(): return squillo("squillo_missione", 132, 2, -18.5, 1.0, (TROMBE, "g4.2! g4.1' g4.1' c5.4 e5.4 g5.4! | c6.12! r.4", dict(db=-19, rev=0.35)), (CORNI, "e4.4 g4.4 c5.8 | e5.12 r.4", dict(db=-21, rev=0.35)), (TROMBONI, "c3.8 g3.8 | c3+g3.12 r.4", dict(db=-23, rev=0.3)), (KIT_ORCH, "d2.1 d2.1 d2.1 d2.1 d2.2 d2.2 d2.1 d2.1 d2.1 d2.1 d2.1 d2.1 d2.1 d2.1 | c#3.12! r.4", dict(db=-24, rev=0.3)))
@song
def squillo_fallita(): return squillo("squillo_fallita", 96, 1, -19, 1.3, (TROMBONI, "eb4.3 d4.3 c4.2 ab3.8", dict(db=-19, rev=0.35)), (TUBA, "c3.8 f2.8", dict(db=-21, rev=0.3)), (TIMPANI, "c2.4 r.4 f2.8!", dict(db=-22, rev=0.4)))
@song
def squillo_dramma(): return squillo("squillo_dramma", 80, 1, -18.5, 2.6, (ARCHI_LENTI, "a2+e3+a3+c4+g#4.16!", dict(db=-20, rev=0.5)), (TIMPANI, "a2.1! a2.1 a2.1 a2.1 a2.12!", dict(db=-20, rev=0.45)), (CORO, "a3+e4+g#4.16", dict(db=-22, rev=0.6)), (KIT_ORCH, "e3.16!", dict(db=-23, rev=0.5)), (CAMPANE, "a3.16!", dict(db=-24, rev=0.5)))

if __name__ == "__main__":
    out = sys.argv[1]; os.makedirs(out, exist_ok=True); names = sys.argv[2:] or list(S); band = Sampler()
    for n in names:
        s = S[n](); x = s.render(band); x = x * min(1.0, 0.95 / np.abs(x).max()); q = {"base_calma": 3, "base_officina": 3, "base_ombre": 3, "storia": 3}.get(n, 4); ogg(x, os.path.join(out, n), q); print(f"{n:14s} {len(x) / SR:6.1f} s  {lufs(x):6.1f} LUFS  picco {20 * np.log10(np.abs(x).max()):5.1f} dB  {os.path.getsize(os.path.join(out, n + '.ogg')) // 1024} KB", flush=True)
