"""volti.py - I 24 volti del personale, disegnati come nei cartoni di robot degli anni '70 e '80: occhi grandi con le
stelline, ciglia spesse, ciuffi a punta, ombre nette. Personaggi originali: nessuno è ripreso da una serie esistente.
Coordinate: ritratto di 80×80, viso di tre quarti che guarda a destra."""
import numpy as np, sys, math
from PIL import Image
from rodovetro import Tav, punti
from varianti import lch,rgb
def hexs(c): return '#%02x%02x%02x'%tuple(int(max(0,min(255,v))) for v in c)
def hx(h): return np.array([int(h[i:i+2],16) for i in(1,3,5)],np.uint8)
def tono(h,l,c=1.0,dh=0): L,C,H=lch(hx(h)); return hexs(rgb(min(L*l,0.985),C*c,H+dh))
INK='#1a1220'
# numeri di colore
N={k:i for i,k in enumerate('_ ink pe pe2 pe3 ca ca2 ca3 bian iri iri2 boc lab dent a1 a2 a3 b1 b2 b3 c1 c2 c3 oro oro2 lente lente2 rosa sop cic'.split())}
PELLE=dict(chiara=('#fbd3ae','#e09a78','#fff0d8'),media=('#eeb482','#c47c50','#ffdcb0'),scura=('#b87846','#84482a','#dca06c'),nera=('#80502f','#542e1c','#a8744a'))
CAP=dict(nero=('#2c2a40','#15131f','#6c78a8'),castano=('#7a4424','#4a2414','#b87a44'),biondo=('#eeb83c','#b87820','#fff0a0'),rosso=('#cc4a24','#842414','#ff9458'),grigio=('#a8aeb8','#6c7284','#e4e8f0'),bianco=('#e4e4ea','#a4a6b8','#ffffff'),verde=('#3c8c5c','#1c5040','#84d08c'),viola=('#7c4aa4','#48246c','#c08ce4'),rosa=('#ec86a8','#b04c78','#ffc8d8'),mogano=('#5c2a28','#34141c','#a05c4c'),argento=('#b8c4dc','#7480a8','#f4f8ff'),blu=('#3458a0','#1c2c60','#7ca8e4'))
VISO=dict(
 eroe="29.0,30 28.4,42 31.0,52! 37.5,60 45.5,65.2 49.6,64.6 54.4,58.5 57.4,50 56.6,44.5 58.2,38.5 57.4,30 50,20 38,20",
 dolce="29.6,30 29.0,42 31.4,50.5 37.6,58.2 46.6,64.2! 53.2,58.2 56.8,50.4 56.2,44.8 57.6,38.5 56.8,30 50,20 38,20",
 largo="27.4,30 26.8,42 28.0,54! 33.5,62 42.5,67 51.0,66.4 56.2,60 58.6,51 57.6,44.5 59.0,38.5 58.0,30 50,20 38,20",
 lungo="30.2,30 29.8,42 32.0,53! 38.6,61.6 46.8,67.4! 50.4,66 54.4,58.5 56.8,50 56.0,44.5 57.6,38.5 56.8,30 50,20 38,20")
# occhi: (alto delle ciglia, quanto è aperto, peso delle ciglia, ciglia lunghe, sopracciglia)
def occhi(T,v,espr):
    n,F=N,T.metti; g=v['occhi']; col=v.get('iride','castano'); d=v.get('dy',0); chiusi=espr in('chiusi','dorme','grida2')
    ap={'eroe':3.7,'dolce':4.9,'taglio':2.9,'tondo':4.4,'vecchio':2.5}[g]; donna=v.get('donna'); y0=43.0+d
    for lato,(cx,w,rx_) in(('vicino',(40.2,5.6,3.0)),('lontano',(53.2,3.9,2.15))):
        s=1 if lato=='vicino' else -1; L=cx-w; R=cx+w; e=ap
        if espr=='basso': e=ap*0.55
        if espr=='grida': e=ap*1.15
        if chiusi:
            F(T.linea([(L,y0+0.6),(cx,y0+2.6 if espr!='grida2' else y0-0.4),(R,y0+0.8)],1.5),n['ink'])
            if donna and lato=='vicino': F(T.linea([(L+0.6,y0+1.2,1),(L-1.6,y0+2.6,1)],1.0),n['ink'])
        else:
            out=L if lato=='vicino' else R; ins=R if lato=='vicino' else L; up=y0-e; dn=y0+e*0.92
            slant={'eroe':1.0,'taglio':1.4,'dolce':-0.1,'tondo':-0.2,'vecchio':-0.6}[g]
            yo,yi=y0-0.2*e-slant*0.3,y0-0.35*e+slant*0.6      # angolo esterno e interno
            F(T.forma([(out,yo,1),(cx-0.4*s,up),(ins,yi,1),(ins-0.4*s,y0+0.4*e),(cx+0.3*s,dn),(out+1.2*s,y0+0.55*e)]),n['bian'])
            ix=cx+0.75; ry=e*0.98; ir=T.ovale(ix,y0+0.1,rx_+0.45,ry+0.35)&T.forma([(out-1*s,up-3,1),(ins+1*s,up-3,1),(ins+1*s,dn+0.6,1),(out-1*s,dn+0.6,1)]); F(ir,n['ink']); inn=T.ovale(ix,y0+0.2,rx_-0.35,ry-0.45); F(inn,n['iri'])
            F(inn&T.forma([(ix-6,y0-9,1),(ix+6,y0-9,1),(ix+6,y0-0.1,1),(ix-6,y0-0.1,1)]),n['iri2']); F(T.ovale(ix,y0-0.1,rx_*0.42,ry*0.46),n['ink'])
            F(T.ovale(ix+rx_*0.42,y0-ry*0.42,rx_*0.40,min(1.35,ry*0.36)),n['bian'])
            if e>3: F(T.ovale(ix-rx_*0.42,y0+ry*0.48,rx_*0.24,0.75),n['bian'])
            # palpebra: la riga spessa, tipica
            th={'eroe':1.7,'dolce':1.5,'taglio':1.7,'tondo':1.3,'vecchio':1.1}[g]*(1.15 if donna else 1)
            F(T.forma([(out-1.5*s,yo+0.7,1),(out+0.8*s,up+0.6),(cx-0.2*s,up-0.7),(ins+0.3*s,yi-0.3,1),(ins-0.4*s,yi+0.5),(cx,up+th-0.5),(out+1.6*s,yo-0.1,1)]),n['ink'])
            F(T.linea([(out+1.9*s,dn-0.3,1),(cx+0.4*s,dn+0.55),(ins-1.5*s,dn-0.2,1)],0.65),n['ink'] if g!='dolce' else n['pe2'])
            if donna:
                for a,b in((1.6,2.0),(0.2,2.7)): F(T.forma([(out+a*s,up+1.4-a*0.1,1),(out-(b-a*0.7)*s,up-0.9+(1.6-a)*1.0,1),(out+(a-0.9)*s,yo-0.2,1)]),n['ink'])
        # sopracciglia
        st={'eroe':2.7,'dolce':0.9,'taglio':1.3,'tondo':1.7,'vecchio':1.9}[g]*v.get('ciglia',1.0); by=y0-ap-3.6+(0.8 if g in('eroe','taglio') else 0)-(0.8 if espr=='grida' else 0); tilt={'eroe':1.7,'taglio':1.6,'dolce':-0.3,'tondo':0.0,'vecchio':-0.9}[g]*(1.6 if espr=='grida' else 1); c=v.get('sopra','sop')
        if lato=='vicino': F(T.forma([(33.0,by+0.7-tilt*0.2,1),(37.5,by-1.4-tilt*0.2),(45.4,by+tilt,1),(45.2,by+tilt+st*0.8),(38.0,by-1.4-tilt*0.2+st)]),n[c])
        else: F(T.forma([(49.6,by+tilt,1),(53.2,by-1.0),(58.0,by+0.5-tilt*0.3,1),(53.4,by-1.0+st*0.9),(49.8,by+tilt+st*0.8)]),n[c])
def naso_bocca(T,v,espr):
    n,F=N,T.metti; t=v.get('naso','dritto')
    if t=='dritto': F(T.linea("52.8,45.5 54.6,50.0 51.6,51.3!",0.9),n['ink']); F(T.forma("49.6,51.6! 53.4,51.4 51.6,53.0!"),n['pe2'])
    elif t=='piccolo': F(T.linea("53.6,49.2! 53.9,50.6 52.4,51.0!",0.85),n['ink'])
    elif t=='largo': F(T.linea("52.6,45.5 55.4,50.6 51.0,52.0!",1.1),n['ink']); F(T.linea("48.6,49.8 47.8,51.4 49.4,52.2!",0.8),n['ink'])
    elif t=='adunco': F(T.linea("52.0,43.0 55.8,49.0 54.8,52.0 51.6,51.6!",1.0),n['ink'])
    b=v.get('bocca','seria')
    if espr=='grida': F(T.forma("45.0,55.4! 49.4,54.8 53.0,55.4! 51.6,60.6 47.4,61.0"),n['ink']); F(T.forma("46.2,56.2! 49.4,55.7 52.0,56.2! 51.0,57.6 47.2,57.6"),n['dent']); F(T.forma("47.0,59.8 49.4,58.6 51.4,59.6 49.4,60.6"),n['boc']); return
    if espr in('dorme',): F(T.linea("47.4,57.0! 49.4,57.6 51.4,56.8!",0.9),n['ink']); return
    if b=='seria': F(T.linea("45.6,57.0! 49.2,57.3 52.6,56.4!",0.95),n['ink']); F(T.linea("47.8,59.8! 50.6,59.7!",0.6),n['pe2'])
    elif b=='sorriso': F(T.linea("44.6,55.6! 48.8,57.9 53.0,55.4!",0.95),n['ink']); F(T.linea("47.4,60.0! 50.4,59.8!",0.6),n['pe2'])
    elif b=='ghigno': F(T.forma("44.2,55.2! 49.0,56.4 53.6,54.4! 51.8,58.4 47.4,58.8"),n['ink']); F(T.forma("45.6,56.1! 49.0,57.0 52.6,55.5! 51.2,57.4 47.8,57.8"),n['dent'])
    elif b=='labbra': F(T.forma("45.8,56.6! 48.4,55.5 49.6,56.0 50.8,55.4 52.8,56.2! 49.8,59.0"),n['lab']); F(T.linea("46.0,56.8! 49.6,57.2 52.6,56.4!",0.7),n['ink'])
def ombra(T,m,dx=-2.0,dy=2.0): return m&~T.sposta(m,-dx,-dy)     # la fascia lontana dalla luce (che viene dall'alto a destra)
def ciocca(T,strato,p,lw=0.95,tono_='ca',sh=2.0,luce=True):
    """una ciocca: riempimento, ombra netta, riflesso a zig zag, china"""
    m=T.forma(p); n=N; T.metti(m,n[tono_]); T.metti(ombra(T,m,-sh,sh*0.9),n[tono_+'2'])
    if luce: T.metti(m&strato['riflesso']&~ombra(T,m,-1.2,1.0),n[tono_+'3'])
    T.metti(T.bordo(m,lw),n['ink']); strato['capelli']|=m
def riflesso(T,cx=42.5,cy=40,a=17.5,b=22.5,da=-128,al=-14,denti=9,sp=1.0):
    """l'anello di luce sui capelli, a denti di sega"""
    P=[];Q=[]
    for i,q in enumerate(np.linspace(da,al,denti*2+1)):
        r=math.radians(q); k=2.6*sp if i%2 else 0.3; P.append((cx+a*math.cos(r),cy+b*math.sin(r))); kk=1.4*sp if i%2 else 0.6; Q.append((cx+(a+kk)*math.cos(r),cy+(b+kk)*math.sin(r))); P[-1]=(cx+(a-k)*math.cos(r),cy+(b-k)*math.sin(r))
    return T.forma([(x,y,1) for x,y in P]+[(x,y,1) for x,y in Q[::-1]])
def ricci(cx,cy,a,b,da,al,n,prof=2.6):
    """un contorno a riccioli: n gobbe da un angolo all'altro (gradi, 0 = destra, -90 = in alto)"""
    P=[]
    for i in range(n*2+1):
        r=math.radians(da+(al-da)*i/(n*2)); k=prof if i%2 else 0.0; P.append((cx+(a+k)*math.cos(r),cy+(b+k)*math.sin(r),i%2==0))
    return P
def pt(s): return [(x,y,sh) for (x,y),sh in punti(s)]
# ---- le acconciature: ciocche dietro la testa e davanti al viso, nell'ordine in cui si disegnano
A={}
A['vento']=dict(dietro=["31,50! 26,50 22,54! 21.5,47 14,49! 18,41 12,39! 18,32 30,30 40,40"],
 davanti=["58.2,33! 53.5,27.2 46,25.2 38.5,27.6 33.6,33 32.6,42 32.0,51! 28.6,47 27.0,40.5 22.0,46! 21.6,38.6 13.6,39.4! 18.6,32 10.6,28.6! 18.4,24 14.6,16.4! 24,15.4 26.4,7.4! 33.6,9.8 41.6,4.4! 46.0,7.4 55.4,5.6! 55.6,10.8 62.4,14.4! 60.4,20 62.0,27.6",
  "42.6,24.6! 46.6,29 47.6,37.6! 43.0,33.6 39.6,27!","50.0,24.8! 53.6,29 53.4,35.4! 49.6,31.6 47.6,26!"],fili=["30,14! 25,24 28,36!","40,9! 33,17 31.5,28!","50,9! 42,14 38,24!"])
A['ricci']=dict(dietro=[ricci(41,34,20,22,120,-60,12,3.0)],davanti=[ricci(42,29.5,18.5,18.5,-215,28,14,3.2)+[(56,33,1),(52.5,30.5,1),(49,35.0,0),(45.5,31,1),(41.5,36.0,0),(38.0,31.6,1),(34.6,37.4,0),(32.4,36,1),(32.4,46,1)]],fili=["32,20 36,17 38,22!","44,14 48,17 45,21!","26,30 29,27 31,31!","52,20 55,23 52,26!","40,25 43,23 46,26!"])
A['nuvola']=dict(dietro=[ricci(40,37,27.5,28,140,-318,22,3.2)],davanti=[ricci(42,28,21,19.5,-200,16,14,3.0)+[(57.5,33.5,1),(53,31,1),(49.6,33.8,0),(45.6,30,1),(41,34.4,0),(37,31,1),(33.6,37.6,0),(31.4,36,1),(30.4,46,1),(26,44,1)]],fili=["28,24 33,20 35,26!","40,14 45,13 45,18!","51,18 55,19 54,24!","22,40 19,46 24,50!","60,36 63,42 60,48!","36,24 40,21 43,25!"])
A['lisci']=dict(dietro=["26,24 18,38 16.5,58 14.0,76! 20,82! 62,82! 66.5,74! 63.6,58 62.6,40 58,24"],
 davanti=["46.4,16! 38.4,21 32.8,31 31.4,44 32.2,58 30.0,74! 27.0,66 24.0,77! 21.0,62 19.4,44 21.8,26 31,12.4 46.6,8.8!","46.4,16! 52.6,20 57.0,28 58.6,39 58.0,50 60.0,62! 63.6,50 64.6,36 61.6,21 55.6,12 46.6,8.8!"],fili=["42,12! 30,22 26,40 26,60!","36,14! 25,28 23,44!","52,13! 60,24 61.4,42!"])
A['professore']=dict(dietro=["28,52! 21.5,49 18.6,40 20,28 30,20 40,40"],davanti=["58.6,29! 54.0,24.4 46,22.6 38.4,24.4 33.8,30 32.8,39 32.0,49! 27.4,48.6 24.0,53! 22.6,46 17.0,46! 19.2,38 16.0,33.4! 19.6,27 18.8,20.4! 25.4,16.4 30.6,10.6! 38,10.4 46,8.4! 53,10.8 59.4,16.2! 60.0,22.6"],fili=["34,14! 26,22 25,36!","42,12! 33,18 30,28!","50,13! 42,16 38,22!"])
A['spazzola']=dict(dietro=[],davanti=["32.6,47! 29.8,45.4 26.0,41 24.2,31 24.4,20 24.0,12.4! 28,13.4 30,9.4! 34,11.6 37,7.8! 41,10.4 45,7.0! 48.6,10 53.4,8.0! 55,11.8 59.6,12.4! 60.4,21 60.2,31.6! 56.6,26.8 47,27.4 38.4,28.6 34.4,32.6 33.6,39"],fili=["31,16! 30,24!","38,14! 37.5,22!","46,13! 46.5,21!","53,14! 54,21!"])
A['scodella']=dict(dietro=["25,46 21,36 24,18 42,10 58,16 62,32 60,44 40,40"],davanti=["32.6,48.6! 27.4,48.0 22.4,46.4! 20.6,34 23.4,18 33,9.6 45,8.4 56.4,12.8 62.4,24 62.8,36 61.4,43.6! 58.8,41.6 58.6,36.6! 54.0,37.4 52.4,35.4! 48.6,37.6 45.6,35.6! 41.6,38.2 38.6,36.4! 35.6,38.8 33.4,38.2!"],fili=["42,10! 34,20 33,34!","47,11! 46,22 46,33!","53,13! 57,23 58,34!","34,13! 26,24 26,40!"])
A['chioma']=dict(dietro=["26,22 16,34 13,48 8.0,58! 13.6,59 9.6,70! 16,69.4 14.6,80! 24,76 30,82! 40,70 56,80! 60,72 68.4,74! 65,64 70.0,56! 64.4,48 62,30"],
 davanti=["50.6,14! 42.6,22 36.4,33 34.0,46 35.0,58! 31.0,54 29.0,62! 25.6,54 21.0,58! 21.6,46 15.6,46! 20.4,34 17.4,26! 24,18 31.6,9.8 42,6.2 52.0,7.4!","50.6,14! 52.0,24 50.0,34 45.6,41.6! 43.8,34 45.0,24!","50.6,14! 57.4,24 58.8,36 56.6,46.4! 61.6,40 65.6,42! 63.6,31 66.0,24! 60.0,13.4 52.0,7.4!"],fili=["44,10! 32,20 28,38!","38,11! 26,24 24,38!","56,14! 61,24 62,34!"])
A['capo']=dict(dietro=["30,50! 23,51 18,46! 19.4,41 13.8,37! 18.6,31 17.0,24! 25,22 34,30"],davanti=["32.8,50! 27.6,49 22.6,52! 22.0,45 15.6,44! 18.6,37 14.4,31.4! 19.8,27.6 19.8,20.6! 25.8,20 28.8,15.6! 32.4,18.6 32.6,25 34.4,31 33.6,40"],fili=["28,22! 25,30 27,40!"])
A['chignon2']=dict(dietro=["26,44 22,34 26,18 42,11 58,17 61,32 58,42 40,40"],davanti=[ "27.4,17.6 20.0,19.4 14.4,14.0 16.4,6.4 23.6,3.2 30.4,7.0 31.4,13.4","53.6,11.4 53.4,5.0 59.0,0.6 65.8,3.4 67.4,10.4 62.0,15.4 57.0,15.0",
  "32.4,56.6! 29.0,51 26.4,44 21.8,38 22.4,25 30.4,13.6 43,10.0 55,13.4 61.6,24 62.0,36 60.4,50.6! 58.4,43 58.2,34.4! 55.4,36.0 53.6,33.6! 50.4,37.4 46.8,34.8! 43.6,38.6 39.6,36.0! 36.8,40.2 33.4,39.4! 32.6,46"],fili=["43,11! 38,20 38,32!","47,11! 49,21 48,32!","25,8 20,8 18,12!","59,4 63,6 63,10!"])
A['soffici']=dict(dietro=["27,52! 20,54! 21.6,47 14.4,46! 18,38 20,24 42,10 60,22 63,36 66.6,42! 61,44 60.6,50! 40,40"],davanti=["32.4,53.6! 29.4,48.6 24.0,51.4! 24.4,44 17.0,41.4! 20.4,34 17.4,25.6! 23.6,22 25.0,13.6! 32,12.8 38.4,6.8! 44,9.6 53.0,7.0! 55.4,12 62.6,16.0! 61.0,22.8 65.6,29.6! 61.4,33 62.0,41! 58.4,36.0 57.0,29.6! 54.6,34.6 50.0,38.8! 50.0,33.6 47.4,29.6! 45.0,35.2 39.6,38.6! 40.4,33.2 38.4,30.0! 36.8,35.6 33.4,39.4! 33.4,46"],fili=["40,12! 34,20 33,30!","48,11! 47,18 48,26!","30,18! 25,27 26,36!","56,16! 58,22 58,28!"])
A['ciuffone']=dict(dietro=["48,14! 67,14! 66,27! 60,31! 50,31!","30,50! 23,52! 22,44 16,42! 19,34 22,24 40,20"],davanti=["32.8,54! 28.4,51 26.4,44 20.4,46.4! 20.8,38 14.4,35.0! 19.0,28.6 16.6,21.6! 24,17 30,20 40,26 34.6,33 33.6,42","36.0,30.6! 28.6,27.0 23.4,18.6 26.0,9.4 36.0,2.8 50,1.8 62.6,5.4 69.6,13.6 69.8,23.0 63.0,28.8 54.6,28.6! 58.6,24.6 58.0,20.0! 51.6,25.8 43.0,26.2"],fili=["30,12! 40,7 54,8 64,17!","28,18! 38,12 50,12.6 59,20!","34,24! 42,18.6 50,18.8!","24,30! 25,36!"],rif=dict(cx=47,cy=30,a=19,b=20,da=-140,al=-20))
A['cleopatra']=dict(dietro=["24,30 20,44 18.6,60.6! 30,61.6! 58,60! 64.4,57.6! 63.4,42 60,28"],davanti=["32.8,60.8! 25.0,62.6 17.8,61.4! 18.6,46 19.4,32 24.4,17.4 34.4,9.8 46,8.8 57,13.6 62.6,25 63.8,42 64.6,57.0! 60.8,58.0! 59.2,48 58.8,36.4! 52.0,36.0 46,36.4 39.6,37.2 34.0,38.6! 33.2,50"],fili=["45,9! 40,20 40,34!","49,10! 51,20 51.6,33!","35,12! 27,26 25.6,44 25,58!","30,17! 23.4,30 22,46!"])
A['codalta']=dict(dietro=["22,18 12,16 5.6,26 4.4,40 1.0,54! 7.6,51 7.0,62! 14.4,53 17.0,58! 18.4,44 17.4,32 24,27","26,46 21,36 24,20 42,10 58,18 61,34 40,40"],davanti=["32.4,51.6! 28.6,47 25.4,41 21.6,34 22.8,22 31.6,12.6 43.6,9.4 55.0,12.4 61.0,21 62.0,32 60.4,44.4! 58.4,38 57.8,30.4! 54.4,33.8 49.4,35.6! 50.4,31 49.0,27.4! 45.4,33.6 39.0,37.4! 40.0,32.4 38.8,29.4! 36.8,35 33.4,40.0! 33.2,46"],fili=["44,11! 34,17 26,20!","50,13! 40,18 30,24!","12,24! 9,36 8,48!","16,28! 13,38 13,48!"])
A['raccolti']=dict(dietro=["19.4,26 12.0,25.4 8.4,18.0 12.4,10.4 20.8,8.6 27.0,13.0 27.0,20"],davanti=["32.6,45.6! 28.8,43.4 24.2,39 21.2,30 23.2,19.6 31.4,12.0 43.6,9.0 54.4,11.8 60.4,19.6 61.0,29.8! 57.6,25.6 52.4,20.8 48.6,19.0! 44.6,25.6 38.4,30.0 34.4,34.6 33.6,40"],fili=["48,12! 37,17 28,24!","42,11! 31,16 24,24!","49,19! 41,24 32,30!","14,14 20,13 22,18!","56,14! 52,16!"])
A['trecce']=dict(dietro=[ [(26-i*2.2+x,36+i*3+y,sh) for x,y,sh in pt("0,0 -3,10 -2,22! 2,24 4,12 5,0")] for i in range(3)]+[ [(58+i*1.6+x,34+i*3+y,sh) for x,y,sh in pt("0,0 1,12 0,24! 4,22 5,10 4,0")] for i in range(2)],
 davanti=["33.4,44! 29,41 24,36 22.0,26 26,15.4 35,9.4 46,8.4 56,12.4 61.4,21 61.6,32! 57,28 48,26.4 39,28.0 34.4,33"]+[ [(30.5-i*4.2+x,34+i*1.0+y,sh) for x,y,sh in pt("0,-6 -2.4,6 -1.6,26! 2.0,28 3.0,8 3.4,-4")] for i in range(3)],fili=["34,12! 28,20 27,30!","42,10! 36,18 35,26!","50,10! 49,18 50,25!"])
A['capitano']=dict(dietro=["30,52! 22,53! 22.6,46 17,44! 20,36 26,24 40,40"],davanti=["58.6,34! 55.4,28.2 50.0,24.0! 46.6,29.6 39.0,32.4 34.4,36.4 33.4,44 32.6,52! 28.2,49.4 23.0,51.4! 23.4,44 17.4,41.6! 20.4,34 18.4,26.4! 24.4,20 30.6,13.4 40.4,9.4 51.4,10.4 59.4,16.4 61.6,26"],fili=["49,13! 38,18 30,28!","43,12! 32,18 25,28!","55,15! 53,20!"])
A['allinsu']=dict(dietro=["24,30 20,44 15,52 9.6,51.0! 14.4,58.4 24,60 40,54 58,56 66.4,54.4 70.4,46.4! 64.6,48 62,36"],davanti=["46.8,14.6! 38.8,21 34.0,31 33.4,42 33.0,51 29.6,58.0! 23.0,58.6 14.6,55.6! 9.0,49.0 9.6,43.6! 13.6,48.4 18.0,46.4 19.4,38 21.4,24 30.4,12.6 47.0,8.4!","46.8,14.6! 53.0,19.0 57.4,27 58.8,38 59.4,49.0! 64.6,53.4 70.4,49.0! 71.6,43.6! 67.6,45.6 65.0,41 64.4,30 60.6,18 54.4,11.0 47.0,8.4!","46.8,14.6! 47.8,22 44.4,30.4 38.6,36.4! 38.4,28 41.6,20!"],fili=["42,11! 30,21 26,38!","36,13.5! 25,26 23,42 17,51!","53,13! 61,25 62,40!"])
A['punte']=dict(dietro=["30,48! 22,53! 22,45 13,46! 18,38 9.6,34! 18,29 30,24"],davanti=["32.6,50! 29.0,46 27.0,40.6 19.0,46.0! 20.4,38 9.0,37.0! 17.6,30.4 6.6,22.6! 18.4,21.4 11.4,9.4! 24.0,13.4 23.6,0.6! 33.6,9.0 39.0,-3.0! 43.6,7.6 55.0,-0.6! 54.4,10.0 67.0,7.6! 60.6,17.0 69.6,22.6! 61.6,25.6 62.6,35.6! 58.0,31.4 55.6,26.0! 54.6,33.0 50.6,40.0! 49.6,33.4 47.0,28.4! 44.0,35.0 38.0,41.0! 39.0,33.6 38.0,29.4! 35.6,34.6 33.4,38"],fili=["24,13! 28,20 30,28!","39,6! 38,14 38,22!","54,8! 50,14 49,22!","18,24! 24,28 27,34!"],rif=dict(cy=39,a=17,b=21))
A['onde']=dict(dietro=["27,20 16,30 13.6,44 9.4,54 12.0,66 8.4,78! 20,82! 62,82! 68,76! 64.4,64 67.4,52 62.6,38 59,22"],
 davanti=["52.6,15.4! 44.6,20.6 40.4,30 40.6,42 44.4,52 41.4,64! 36.4,60 33.6,72! 29.6,62 25.0,74! 21.4,62 17.0,52 19.4,40 19.4,28 28.4,13.6 41,7.4 53.4,8.4!","52.6,15.4! 57.4,22 59.4,34 58.4,45 62.4,55! 66.4,46 65.4,32 61.4,17 53.4,8.4!"],fili=["47,11! 34,19 30,36 33,50 31,62!","40,11! 27,22 24,40 27,54 25,66!","56,13! 62,26 63,40!"])
A['fiamma']=dict(dietro=["31,48! 24,52! 24,44 17,44! 21,34 28,26 40,30"],davanti=["32.8,50.6! 29.0,46 26.6,40 20.4,42.0! 21.4,34.4 14.0,30.4! 20.4,25.4 14.4,14.4! 24.4,17.0 21.6,3.6! 31.6,11.6 33.6,-3.4! 41.0,8.0 47.6,-5.0! 50.0,8.4 61.0,-0.4! 58.4,11.0 68.6,10.4! 61.4,19.0 63.4,28.0! 58.6,25.0 50,23.8 40,24.6 34.4,29.0 33.6,38"],fili=["26,14! 30,20 32,26!","35,6! 37,14 39,21!","47,4! 47,12 47,20!","57,8! 54,14 53,20!"],rif=dict(cy=36,a=16,b=20))
A['baffi']=dict(dietro=[],davanti=[])
A['pelato']=dict(dietro=[],davanti=[])
CRANIO="25.6,42 24.0,30 28.4,18.6 40,12.4 51.6,14.4 58.0,23 58.4,34 50,40"
VOLTI=dict(
 Koji=dict(cap='vento',col='sabbia',pelle='media',viso='eroe',occhi='eroe',iride='azzurro',bocca='sorriso'),
 Tetsuya=dict(cap='ricci',col='rosso',pelle='chiara',viso='dolce',occhi='tondo',iride='verde',bocca='sorriso',tratti=('lentiggini',)),
 Sayaka=dict(cap='nuvola',col='mogano',pelle='nera',viso='dolce',occhi='dolce',iride='ambra',donna=1,naso='piccolo',bocca='labbra',tratti=('cerchi',)),
 Jun=dict(cap='lisci',col='biondo',pelle='chiara',viso='dolce',occhi='dolce',iride='azzurro',donna=1,naso='piccolo',bocca='labbra'),
 Shiro=dict(cap='professore',col='bianco',pelle='media',viso='lungo',occhi='vecchio',iride='castano',naso='adunco',tratti=('baffoni','rughe'),ciglia=1.3,sopra='ca'),
 Ryoma=dict(cap='pelato',col='nero',pelle='nera',viso='largo',occhi='eroe',iride='castano',naso='largo',tratti=('pizzo',),ciglia=1.35,corpo=2),
 Hayato=dict(cap='spazzola',col='castano',pelle='media',viso='largo',occhi='taglio',iride='castano',tratti=('cicatrice',),ciglia=1.3,corpo=2),
 Musashi=dict(cap='scodella',col='nero',pelle='chiara',viso='dolce',occhi='tondo',iride='castano',naso='piccolo',tratti=('tondi',)),
 Akira=dict(cap='chioma',col='verde',pelle='chiara',viso='lungo',occhi='taglio',iride='viola',bocca='seria'),
 Daijiro=dict(cap='capo',col='grigio',pelle='media',viso='largo',occhi='vecchio',iride='azzurro',naso='largo',tratti=('barbone','rughe'),ciglia=1.4,sopra='ca',corpo=2),
 Michi=dict(cap='chignon2',col='nero',pelle='media',viso='dolce',occhi='dolce',iride='castano',donna=1,naso='piccolo',bocca='sorriso'),
 Hikaru=dict(cap='soffici',col='rosa',pelle='chiara',viso='dolce',occhi='dolce',iride='verde',donna=1,naso='piccolo',bocca='sorriso'),
 Shinji=dict(cap='ciuffone',col='biondo',pelle='scura',viso='eroe',occhi='eroe',iride='verde',bocca='ghigno'),
 Asuka=dict(cap='cleopatra',col='nero',pelle='scura',viso='dolce',occhi='dolce',iride='ambra',donna=1,naso='piccolo',bocca='labbra',tratti=('cerchi',)),
 Rei=dict(cap='codalta',col='castano',pelle='media',viso='dolce',occhi='dolce',iride='verde',donna=1,naso='piccolo',bocca='sorriso',tratti=('lentiggini','fiocco')),
 Misato=dict(cap='raccolti',col='argento',pelle='chiara',viso='dolce',occhi='taglio',iride='azzurro',donna=1,naso='piccolo',bocca='labbra',tratti=('gatto',)),
 Amuro=dict(cap='trecce',col='nero',pelle='nera',viso='eroe',occhi='tondo',iride='castano',naso='largo',bocca='sorriso',tratti=('fascia',)),
 Char=dict(cap='capitano',col='castano',pelle='media',viso='largo',occhi='eroe',iride='azzurro',naso='adunco',tratti=('barba',),corpo=2),
 Kamille=dict(cap='allinsu',col='rosso',pelle='chiara',viso='dolce',occhi='dolce',iride='azzurro',donna=1,naso='piccolo',bocca='labbra',tratti=('lentiggini',)),
 Judau=dict(cap='afro',col='nero',pelle='scura',viso='eroe',occhi='eroe',iride='castano',naso='largo',bocca='ghigno',tratti=('goccia',)),
 Uso=dict(cap='punte',col='blu',pelle='media',viso='eroe',occhi='eroe',iride='ambra',bocca='sorriso',tratti=('cerotto',)),
 Loran=dict(cap='pelato',col='nero',pelle='chiara',viso='lungo',occhi='vecchio',iride='castano',naso='adunco',tratti=('manubrio','rughe'),ciglia=1.2),
 Kira=dict(cap='onde',col='viola',pelle='chiara',viso='lungo',occhi='taglio',iride='viola',bocca='seria'),
 Athrun=dict(cap='fiamma',col='arancio',pelle='scura',viso='eroe',occhi='eroe',iride='ambra',bocca='ghigno',tratti=('fascia',),ciglia=1.2))
A['afro']=dict(dietro=[ricci(41,31,29,28.5,150,-330,24,2.4)],davanti=[ricci(42.5,27,24,22,-196,14,16,2.2)+[(58.6,33.6,1),(54,27.6,0),(46,25.4,0),(38,27.4,0),(34,33,0),(33,44,1),(26,42,1)]],fili=["26,16 31,13 33,18!","40,8 45,8 45,13!","54,14 58,17 55,21!","18,30 17,36 22,38!","36,20 40,17 43,21!","62,28 66,31 63,35!","48,19 51,17 53,21!"],rif=dict(cx=42,cy=33,a=24,b=24,da=-130,al=-10))
CAP.update(sabbia=('#cc9448','#84542a','#f8d48c'),arancio=('#e87428','#9c3418','#ffb858'))
IRIDE=dict(castano=('#8a4c24','#4a2414'),azzurro=('#3c94dc','#1c4a90'),verde=('#38a468','#186044'),ambra=('#dc9430','#8c4c18'),viola=('#8c54c8','#482878'))
VESTI=dict(PILOTA=('#f4f4f0','#a4b0cc','#ffffff','#dc3424','#8c1828','#ff7c50'),TECNICO_HANGAR=('#ee8428','#a84818','#ffb860','#28406c','#141f44','#5078ac'),MANUTENTORE_BASE=('#6c9c48','#3c6434','#a4cc6c','#ecc038','#a87820','#fff088'),ADDETTO_SICUREZZA=('#34508c','#1c2850','#6484c0','#c82c34','#701428','#f06c5c'),TECNICO_LABORATORIO=('#f6f6f2','#a8b4cc','#ffffff','#38a4b4','#1c5c78','#7cdce0'),MEDICO=('#6cc8b0','#348078','#b0f0d8','#f8f8f4','#a8bccc','#ffffff'))
def tavolozza(v,ruolo):
    p=PELLE[v['pelle']]; c=CAP[v['col']]; i=IRIDE[v.get('iride','castano')]; a=VESTI[ruolo]
    d=dict(ink=INK,pe=p[0],pe2=p[1],pe3=p[2],ca=c[0],ca2=c[1],ca3=c[2],bian='#ffffff',iri=i[0],iri2=i[1],boc='#c83c3c',lab='#d8485c' if v['pelle'] in('chiara','media') else '#b03848',dent='#ffffff',a1=a[0],a2=a[1],a3=a[2],b1=a[3],b2=a[4],b3=a[5],c1='#f6f6f0',c2='#a8b4cc',c3='#ffffff',oro='#f4c43c',oro2='#a86c1c',lente='#a8e4f0',lente2='#d87c30',rosa='#f08c80',sop=INK if not v.get('donna') else (tono(c[1],0.8) if v['col'] not in('nero','mogano') else INK),cic='#c46c58' if v['pelle']!='nera' else '#a86850'); d['_']='#000000'; return {N[k]:h for k,h in d.items()}
SOTTO=dict(TECNICO_HANGAR="-20,29 21,29! 24,24 34,21.5 50,20.5 60,23! 64,30 110,30 110,120 -20,120",MANUTENTORE_BASE="-20,29 20,29! 24,26 36,23.5 52,23.5 62,27! 66,31 110,31 110,120 -20,120",ADDETTO_SICUREZZA="-20,27 20,27! 24,24 34,22 46,20 58,17! 66,24 110,26 110,120 -20,120")
def tratti_viso(T,v,strato):
    n,F=N,T.metti; c=v.get('tratti',()); pel=v['pelle']
    if 'lentiggini' in c: [F(T.ovale(x,y,0.55,0.55),n['cic']) for x,y in((35.4,51.4),(37.6,53.0),(39.8,51.8),(53.6,53.0),(55.4,51.6))]
    if 'cicatrice' in c: F(T.linea("35.6,48.8! 41.6,55.4!",1.2),n['cic']); F(T.linea("36.6,53.0! 40.0,50.4!",0.9),n['cic'])
    if 'cicatrice2' in c: F(T.linea("42.4,33.4! 39.8,40.0 37.4,52.6!",1.3),n['cic'])
    if 'cerotto' in c: m=T.forma('34.6,50.6! 41.4,53.4! 40.6,56.0! 33.8,53.2!'); F(m,n['c1']); F(T.bordo(m,0.8),n['ink'])
    if 'rughe' in c: F(T.linea("35.0,48.8! 38.6,50.6 43.2,50.2!",0.7),n['pe2']); F(T.linea("45.6,51.8! 44.0,55.6!",0.8),n['pe2']); F(T.linea("40.0,30.2! 46.0,29.4 53.0,30.4!",0.7),n['pe2']); F(T.linea("33.4,42.4! 31.2,41.0!",0.7),n['pe2'])
    def pelo(p,lw=0.9,sh=1.6): ciocca(T,strato,p,lw=lw,sh=sh,luce=False)
    if 'pizzo' in c: pelo("44.6,59.6! 49.0,58.8 53.0,59.0! 52.4,64.4 49.4,69.6! 45.4,66.0"); F(T.linea("45.8,57.0! 49.2,57.3 52.6,56.4!",0.95),n['ink'])
    if 'baffoni' in c: pelo("49.6,52.4! 44.0,52.0 37.4,56.6 33.0,62.6! 39.6,62.0 45.0,59.6 49.8,57.0! 53.0,58.2 56.0,60.6! 56.6,56.4 53.6,52.6")
    if 'manubrio' in c: pelo("49.8,52.8! 44.6,53.0 39.4,57.0 33.0,53.4! 32.6,58.4 39.0,61.0 46.0,58.6 50.0,56.4! 53.6,58.6 58.4,57.4 61.0,52.4! 56.8,54.6 53.6,52.8")
    if 'barba' in c:
        pelo("30.4,47.0! 32.6,52 37.4,55.0 43.0,53.4 48.0,52.6 53.6,52.8 57.0,49.6! 57.6,56 55.8,62 52.6,68.6! 48.4,69.6 46.0,72.4! 42.0,69.0 36.6,68.4! 32.6,61 29.4,55"); F(T.forma("44.8,56.4! 49.2,55.6 53.0,56.0! 50.6,58.6 47.0,58.8"),n['pe']); F(T.linea("45.2,57.0! 49.2,57.4 52.8,56.6!",0.9),n['ink']); F(T.linea("36,60! 38.6,65.6!",0.7),n['ink']); F(T.linea("47,62! 47.6,67.4!",0.7),n['ink'])
    if 'barbone' in c:
        pelo("28.4,46.0! 30.6,51 36.0,55.4 42.6,53.8 48.0,52.8 53.8,53.0 57.6,49.0! 60.4,56 60.0,64 62.6,70.0! 56.0,70 54.0,76.6! 48.6,73.0 44.6,79.4! 40.6,73.0 33.0,75.6! 32.6,68 26.0,66.6! 29.0,59 26.6,52.6!"); pelo("49.6,52.0! 43.6,51.8 37.6,55.8 34.8,61.4! 41.6,60.8 49.8,57.0! 54.0,58.8 57.8,59.4! 57.4,55 53.6,52.0"); F(T.linea("47.0,60.4! 50,61.0 52.4,60.2!",1.0),n['ink']); [F(T.linea(q,0.7),n['ink']) for q in("36,62! 37.6,69!","44,64! 45,72!","53,64! 53,71!")]
def cerchi_occhi(T,v):
    n,F=N,T.metti; c=v.get('tratti',())
    if 'tondi' in c:
        for x,a in((40.0,7.0),(53.8,4.9)): F(T.bordo(T.ovale(x,43.4,a,6.9),1.25),n['ink']); F(T.linea([(x-a*0.5,41.2,1),(x-a*0.1,38.4,1)],1.0),n['bian'])
        F(T.linea("46.8,42.4! 49.2,42.2!",1.1),n['ink']); F(T.linea("33.2,42.8! 28.4,42.0!",1.1),n['ink'])
    if 'gatto' in c:
        for p in("32.4,37.4! 40,39.0 47.0,40.0! 46.4,46.6 41.0,49.0 35.0,46.6","49.8,40.0! 54.4,38.8 60.2,37.4! 58.4,46.0 54.6,48.4 50.4,46.0"): F(T.bordo(T.forma(p),1.2),n['b1'] if 0 else n['ink'])
        F(T.linea("46.8,41.4! 50,41.4!",1.0),n['ink']); F(T.linea("33.4,40! 28.6,42.0!",1.0),n['ink'])
    if 'goccia' in c:
        for p in("33.4,38.6! 40,38.0 47.0,39.4! 46.6,46.6 41.4,50.6 35.0,47.6","49.4,39.4! 54.0,38.2 58.8,38.8! 58.4,46.0 54.8,49.6 50.4,46.0"): m=T.forma(p); a=T.L.copy(); F(m,n['lente2']); F(m&T.forma("20,30! 70,30! 70,42! 20,43.4!"),n['boc'] if 0 else n['ink']); F(m&T.forma("36,49! 44,37! 47,37! 40,52!"),n['bian']) if 0 else None; F(m&((a==n['ink'])&T.forma("20,42! 70,42! 70,60! 20,60!")),n['ink']); F(m&T.linea("36.4,46.4! 39.6,42.6!" if p[0]=='3' else "52.0,45.4! 54.0,42.6!",1.2),n['bian']); F(T.bordo(m,1.2),n['ink'])
        F(T.linea("46.8,40.4! 49.8,40.4!",1.2),n['ink']); F(T.linea("33.8,40! 28.6,41.4!",1.2),n['ink'])
def busto(T,v,ruolo):
    n,F=N,T.metti; g=1 if v.get('corpo')==2 else 0; d=1 if v.get('donna') else 0; w=(3 if g else 0)-(3 if d else 0)
    def pezzo(p,c,lw=1.0,sh=2.4): m=T.forma(p); F(m,n[c+'1']); F(ombra(T,m,-sh,sh*0.7),n[c+'2']); F(T.bordo(m,lw),n['ink']); return m
    col="35.0,54 34.6,64 31.6,72! 52.6,74! 51.6,65 51.4,58" if not d else "36.8,54 36.8,64 34.4,72! 50.4,74! 49.6,65 49.4,58"
    if g: col="32.6,54 31.0,64 28.0,72! 55.0,74! 54.0,65 53.4,58"
    spalle=f"{-3-w},84! {3-w},75 {17-w},69.4 33,66.6! 42,72 52,67! {66+w},70 {78+w},76 {84+w},84!"
    if ruolo=='PILOTA':
        pezzo(spalle,'a'); m=T.forma(f"{8-w},73.4! 24,68.0! 43,81.6! 60,68.0! {75+w},74.0! {80+w},78! 60,74! 43.5,88! 26,74! {4-w},78!"); F(m,n['oro']); F(ombra(T,m,-1.4,1.0),n['oro2']); F(T.bordo(m,0.9),n['ink'])
        collo(T,col); pezzo("35.0,61.6! 29.4,64.6 19.4,74.4! 30.4,78.8 42.6,84! 40.6,74",'b'); pezzo("51.4,63.4! 58.0,66.8 66.8,73.8! 57.6,78.8 45.6,84! 47.0,74",'b'); F(T.linea("34.6,64.6! 30.6,69.0 26.0,74.4!",0.7),n['b3'])
    elif ruolo=='TECNICO_HANGAR':
        pezzo(spalle,'a'); collo(T,col); m=T.forma("36,66! 43,72 51,67! 48,84! 40,84!"); F(m,n['c1']); F(ombra(T,m,-1.4,1),n['c2']); F(T.bordo(m,0.8),n['ink'])
        pezzo("34.6,61.8! 27.8,65.6 21.6,72.0! 30.6,75.0 35.6,82! 38.0,73.4",'b'); pezzo("51.8,63.6! 58.6,67.0 64.0,72.0! 57.0,75.4 51.6,82! 48.8,73.6",'b')
        m=T.forma(f"{10-w},72.6! {15-w},70.6! {19-w},84! {13-w},84!"); F(m,n['b1']); F(T.bordo(m,0.8),n['ink']); m=T.forma("61,74.6! 71,75.4! 70.4,81.6! 60.8,81!"); F(m,n['a3']); F(T.bordo(m,0.8),n['ink'])
    elif ruolo=='MANUTENTORE_BASE':
        pezzo(spalle,'c'); 
        pezzo(f"{12-w},84! {15-w},70.8! 27,68.0! 32,76 40,79.0! 48,79.0! 55,75.6 59,68.4! {70+w},71.6! {73+w},84!",'a'); pezzo("33.4,61.4! 32.0,68.6 34.0,72.0 43,75.0 52.6,72.4 53.6,68.0 52.4,62.6! 43,68.0",'c')
        for x in(24.6,62.6): m=T.ovale(x,76.0,2.2,2.2); F(m,n['b1']); F(T.bordo(m,0.8),n['ink'])
    elif ruolo=='ADDETTO_SICUREZZA':
        pezzo(spalle,'a'); m=T.forma(f"{22},69! 28,67.4! 62,84! 52,84!"); F(m,n['c1']); F(ombra(T,m,-0.6,1.2),n['c2']); F(T.bordo(m,0.8),n['ink'])
        collo(T,col); pezzo("33.0,59.8! 31.6,66.4 32.6,71.4! 43,76.0! 53.8,72.0! 54.2,66 52.6,61.4! 43.0,67.4",'b'); m=T.forma("41.2,70.0! 45.4,70.0! 45.4,76! 41.2,76!"); F(m,n['a1']); F(T.bordo(m,0.7),n['ink'])
        for x0,x1 in((2-w,18-w),(65+w,81+w)):
            m=T.forma(f"{x0},76.4! {x0+3},71.6 {x1-3},{70.4} {x1},72.6! {x1-0.6},76.0 {x0+1},79.4!"); F(m,n['oro']); F(ombra(T,m,-1.2,1.6),n['oro2']); F(T.bordo(m,0.9),n['ink'])
    elif ruolo=='TECNICO_LABORATORIO':
        pezzo(spalle,'a'); pezzo("33.6,60.8! 32.6,69.0 36.6,84! 50.0,84! 53.0,69.6 52.2,62.0! 43,68.0",'b'); F(T.linea("33.6,68.6! 43,73.4 52.6,69.4!",0.8),n['ink'])
        pezzo("33.6,59.6! 25.0,63.6 19.0,72.0! 25.6,74.0 25.0,77.6! 32.0,80.6 39.6,86! 35.6,72.0",'a'); pezzo("52.6,61.4! 60.6,65.6 67.0,72.6! 61.0,74.4 62.0,78.0! 55.0,80.6 48.4,86! 51.0,73.0",'a')
    else:
        pezzo(spalle,'a'); collo(T,col); pezzo("34.6,60.8! 32.0,66.0 31.6,71.0! 38.6,74.6 44.0,79.0! 43.0,70.6",'b'); pezzo("51.6,62.4! 54.6,66.6 55.0,71.6! 49.6,74.6 44.6,79.0! 45.0,70.6",'b')
        m=T.ovale(65.6,78.6,5.6,5.6); F(m,n['c1']); F(T.bordo(m,0.8),n['ink']); F(T.forma("64.4,75! 66.8,75! 66.8,77.4! 69.2,77.4! 69.2,79.8! 66.8,79.8! 66.8,82.2! 64.4,82.2! 64.4,79.8! 62,79.8! 62,77.4! 64.4,77.4!"),n['boc']); F(T.linea("44.4,78.6! 44.8,86!",0.8),n['ink'])
def collo(T,p):
    n=N; m=T.forma(p); T.metti(m,n['pe']); T.metti(m&T.forma("20,50! 60,50! 53.0,62.0! 47.6,67.0! 44.0,80! 20,80!"),n['pe2']); T.metti(T.bordo(m,0.95),n['ink'])
def cappello(T,ruolo,solo=False):
    n,F=N,T.metti
    def pezzo(p,c,lw=1.0,sh=2.4,luce=None): m=T.forma(p); F(m,n[c+'1']); F(ombra(T,m,-sh,sh*0.7),n[c+'2']); luce and F(m&T.forma(luce),n[c+'3']); F(T.bordo(m,lw),n['ink']); return m
    if ruolo=='TECNICO_HANGAR':
        pezzo("20.6,28.6! 20.4,17.0 29.6,7.4 43.0,5.0 55.4,9.0 61.4,18.0 61.4,24.6! 50.0,20.6 34.0,22.6",'b',luce="46,8! 55,11.4 58.4,17.6! 53.0,15.0"); F(T.linea("42.4,5.4! 40.0,12 39.6,21.6!",0.8),n['ink']); pezzo("33.6,22.8! 50.0,20.2 62.4,23.2 74.0,29.6! 60.4,30.2 47.0,26.6",'a',sh=1.6); m=T.ovale(52.4,14.8,3.6,3.6); F(m,n['oro']); F(T.bordo(m,0.8),n['ink'])
    elif ruolo=='MANUTENTORE_BASE':
        pezzo("20.8,27.4! 20.2,13.6 31.0,3.2 44.6,1.2 57.4,6.2 63.8,17.0 64.0,26.4! 42.0,21.4",'b',luce="48,4.2! 56.4,8.6 60.6,16.0! 53.4,11.6"); pezzo("36.0,2.0! 41.4,1.2 47.6,1.8! 51.0,11.0 51.4,22.2! 44.0,21.4 38.6,22.4! 39.6,10.0",'b',sh=1.4); pezzo("16.6,28.6! 28.0,22.6 44.0,20.4 60.0,23.0 71.0,29.6! 57.4,28.2 42.0,26.0 27.0,28.4",'b',sh=1.4); m=T.ovale(54.4,15.6,3.4,3.9); F(m,n['c1']); F(T.bordo(m,1.0),n['ink'])
    elif ruolo=='ADDETTO_SICUREZZA':
        pezzo("21.6,28.0! 24.0,19.0 40.0,15.6 57.6,13.6! 62.0,18.6 61.0,22.4! 46.0,21.6 32.0,24.2",'a',sh=1.4); pezzo("23.0,23.4! 13.6,21.0 11.0,12.6 20.0,4.6 38.0,1.0 54.0,3.0 62.6,9.4 62.6,17.6! 46.0,17.0 32.0,19.4",'b',luce="34,4.4! 50,5.0 56.4,9.0! 44,7.4"); m=T.forma("50.0,11.0! 54.0,8.4! 58.0,10.6! 57.4,16.0 54.4,18.6! 51.0,16.4"); F(m,n['oro']); F(T.bordo(m,0.9),n['ink'])
    elif ruolo=='MEDICO':
        pezzo("23.0,28.0! 25.6,21.4 38.0,16.6 52.0,16.0 61.0,20.6! 61.8,26.0! 50.0,21.6 37.0,22.6",'b',sh=1.2); F(T.forma("49.6,16.4! 51.6,16.4! 51.6,18.0! 53.4,18.2! 53.4,20.0! 51.6,20.0! 51.4,21.6! 49.6,21.4! 49.6,19.8! 47.8,19.8! 47.8,18.0! 49.6,18.0!"),n['boc'])
def disegna(T,nome,ruolo,espr='',corpo=True,capp=True):
    """la figura intera in un'unica tavola di colori"""
    v=VOLTI[nome]; a=A[v['cap']]; n,F=N,T.metti; H,W=T.L.shape; strato=dict(capelli=np.zeros((H,W),bool),riflesso=riflesso(T,**a.get('rif',{}))); lib=None
    if capp and ruolo in SOTTO: lib=T.forma(SOTTO[ruolo])
    def ciocche(L,**k):
        for p in L:
            prima=T.L.copy() if lib is not None else None; ciocca(T,strato,p,**k)
            if lib is not None: T.L[~lib]=prima[~lib]; strato['capelli']&=lib
    ciocche(a['dietro'],luce=False)
    for p in a['dietro']:       # dietro la testa i capelli sono in ombra
        m=T.forma(p); m=m if lib is None else m&lib; F(m&(T.L==n['ca'])&T.forma("24,20! 64,20! 62,70! 26,70!"),n['ca2'])
    if corpo: busto(T,v,ruolo)
    else: F(T.forma("32.0,56! 56.0,56! 62.0,72! 64.0,130! 24.0,130! 26.0,72!"),0)       # sulla mappa i capelli lunghi stanno dietro le spalle
    if v['cap'] in('pelato',): m=T.forma(CRANIO); F(m,n['pe']); F(ombra(T,m,-3.2,0.8),n['pe2']); F(m&T.forma("44,15.4! 52.6,18.4 55.4,25.0! 50.0,20.4"),n['pe3']); F(T.bordo(m,1.0),n['ink'])
    # orecchio e viso
    m=T.ovale(28.0,45.4,3.2,5.0,-8); F(m,n['pe']); F(T.bordo(m,1.0),n['ink']); F(T.linea("27.6,43.4! 29.2,45.4 28.0,47.4!",0.8),n['pe2'])
    viso=T.forma(VISO[v['viso']]+(" 40,24" if v['cap']=='pelato' else "")); F(viso,n['pe']); b=T.bordo(viso,1.0)&T.forma("10,40! 70,37! 70,90! 10,90!" if v['cap']!='pelato' else "10,46! 58,37! 70,30! 70,90! 10,90!")
    fr=np.zeros((H,W),bool); 
    for p in a['davanti']: fr|=T.forma(p)
    if capp and ruolo in SOTTO: fr|=~lib&T.forma("0,0! 80,0! 80,40! 0,40!")
    F(viso&T.forma("27.0,40! 32.0,46! 34.2,53.6! 40.0,59.4! 47.0,63.2! 49,70! 20,70! 20,40!"),n['pe2']); F(viso&T.sposta(fr,-1.6,3.4),n['pe2'])
    F(viso&T.forma("47.6,46.0! 50.4,45.4! 50.0,50.6! 48.6,50.4!"),n['pe2']) if 0 else None
    if v.get('donna'): F(T.ovale(36.6,51.8,2.2,1.1)&(T.L==n['pe']),n['rosa']) if v['pelle'] in('chiara','media') else None
    F(b,n['ink']); occhi(T,v,espr); naso_bocca(T,v,espr); tratti_viso(T,v,strato)
    if 'fascia' in v.get('tratti',()) and not(capp and (ruolo in SOTTO or ruolo=='MEDICO')):
        m=T.forma("25.0,32.4! 34.0,27.6 48.0,26.0 58.8,28.4! 58.6,33.4! 48.0,31.0 35.0,32.8 26.0,37.6!"); F(m,n['c1'] if v['col']=='arancio' else n['b1']); F(ombra(T,m,-0.8,1.2),n['c2'] if v['col']=='arancio' else n['b2']); F(T.bordo(m,0.95),n['ink'])
        for p in("26.6,34.0! 18.0,36.0 10.6,44.0! 16.0,43.6 14.0,49.6! 21.6,43.0 27.0,37.4!",): m=T.forma(p); F(m,n['c1'] if v['col']=='arancio' else n['b1']); F(ombra(T,m,-1.0,1.4),n['c2'] if v['col']=='arancio' else n['b2']); F(T.bordo(m,0.95),n['ink'])
    ciocche(a['davanti'])
    for f in a.get('fili',()):
        m=T.linea(f,0.75); m=m if lib is None else m&lib; F(m&strato['capelli'],n['ink'] if v['col'] not in('nero','mogano') else n['ca3'])
    cerchi_occhi(T,v); c=v.get('tratti',())
    if 'cerchi' in c: m=T.ovale(27.4,55.0,3.2,3.6); F(T.bordo(m,2.2),n['ink']); F(T.bordo(m,1.0),n['oro'])
    if 'fiocco' in c and not(capp and ruolo in SOTTO): 
        for p in("23.0,22.0! 15.0,13.4 21.4,12.4! 25.6,19.4","22.6,23.0! 13.4,27.6 17.6,31.4! 24.4,25.4"): m=T.forma(p); F(m,n['oro']); F(ombra(T,m,-1,1),n['oro2']); F(T.bordo(m,0.9),n['ink'])
    if capp: cappello(T,ruolo)
    return T
SF=dict(PILOTA=('#5c1424','#b03030','#e8683c'),TECNICO_HANGAR=('#5a2c18','#a85c28','#e89c44'),MANUTENTORE_BASE=('#1c3c30','#3c7448','#84b45c'),ADDETTO_SICUREZZA=('#1c2048','#38508c','#6c90c8'),TECNICO_LABORATORIO=('#143c5c','#2c78a0','#64bcd0'),MEDICO=('#14443c','#348470','#74ccac'))
BAY=np.array([[0,8,2,10],[12,4,14,6],[3,11,1,9],[15,7,13,5]])/16-0.47
def sfondo(ruolo,n=80):
    """toni retinati e raggi, come nei fermi immagine"""
    Y,X=np.mgrid[0:n,0:n].astype(float); an=np.degrees(np.arctan2(Y-66,X-46)); k=np.floor((an+360)/11.25).astype(int)%2; d=np.hypot(X-46,Y-66)/80; v=(1.05-d*0.85+0.20*k)*1.0+np.tile(BAY,(n//4,n//4))*0.30; i=np.clip(np.floor(v*2.2),0,2).astype(int); P=np.array([hx(c) for c in SF[ruolo]]); o=np.zeros((n,n,4),np.uint8); o[...,:3]=P[i]; o[...,3]=255; return o
def ritratto(nome,ruolo,espr='',S=8):
    T=Tav(80,80,S,scala=1.0,ox=0.5,oy=3.5); disegna(T,nome,ruolo,espr); im,_=T.pixel(tavolozza(VOLTI[nome],ruolo)); o=Image.fromarray(sfondo(ruolo)); o.alpha_composite(Image.fromarray(im)); return o
RUOLI=['PILOTA','TECNICO_HANGAR','MANUTENTORE_BASE','ADDETTO_SICUREZZA','TECNICO_LABORATORIO','MEDICO']
if __name__=='__main__':
    q=sys.argv[1:]; L=list(VOLTI); o=Image.new('RGBA',(8*82,3*82),(16,18,28,255)); r0=0 if not q else int(q[0])
    for i,nm in enumerate(L): o.paste(ritratto(nm,'PILOTA' if q and q[0]=='9' else RUOLI[(i+r0)%6]),((i%8)*82,(i//8)*82))
    o.resize((o.width*3,o.height*3),0).save('anteprima_volti.png')
