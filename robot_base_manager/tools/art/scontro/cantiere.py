"""cantiere.py - Il Cantiere del Progetto Finale (4 caselle × 2 piani) e le sei macchine, una per Tesi.
cantiere(t) è la stanza vuota, con le impalcature e il carroponte; macchina(tesi,stato,t) è solo la macchina,
in coordinate della stanza: stato 0..6 = quanti blocchi sono montati, 7 = anche il nucleo, 8 = accesa (t la anima).
  python3 cantiere.py                    anteprima della stanza con le sei macchine finite
  python3 cantiere.py 3                  tutti gli stati della macchina 3
  python3 cantiere.py esporta CARTELLA   scrive stanza e macchine in CARTELLA (assets/art) e le aggiunge ad art.json"""
import numpy as np, sys
import stanze as Z
from stanze import *
CX,CZ=112,20                     # dove sta la macchina
RIT=(44,8,136,90)                # x, y, larghezza, altezza del ritaglio nella stanza (pixel)
def cantiere(t):
    s=St(4,2); W,H=s.W,s.H; a=2*np.pi*t
    s.box(-4,-3,DEP,W+8,H+20,4,'muro',r=0.1,pat=pannelli(28,26,-0.16)); s.box(-4,-6,-1,W+8,6,DEP+1,'pav',r=0.1,pat=mattonelle(12)); s.box(-4,-6,-2.4,W+8,5.2,1.6,'scu',r=0.3)
    s.box(-4,0,DEP-2,W+8,3,2,'scu',r=0.4); s.box(-4,40,DEP-0.8,W+8,2.2,1,'ara',r=0.2)
    for x in(-2.4,W-0.6): s.box(x,-4,-3,3.0,H+4,DEP+3,'scu',r=0.4)
    s.box(-4,(s.top+0.4)/C14,-3,W+8,TRAVE+2,9,'trave',r=0.8); s.box(-4,(s.top+0.4)/C14-0.8,-2.4,W+8,1.3,8,'scu',r=0.3)
    # la nicchia dietro la macchina: scura, con le nervature e due file di luci
    s.box(62,2,37,100,88,3,'nero',r=1.2); [s.box(66+k*15.2,2,36,2.2,88,2,'scu',r=0.4) for k in range(7)]
    for x in(64,157.4): [s.box(x,8+k*9,35,2.4,4,1,'gC' if (k-int(t*8))%4==0 else 'scuV',r=0.3) for k in range(9)]
    # la piattaforma con il bordo a strisce, e i cavi grossi che le arrivano da destra
    s.box(70,0,6,84,2.8,28,'acc2',r=0.8); s.box(70,0.4,5,84,2.1,1.2,'oro',r=0.3,pat=hz(3)); s.cyl(CX,2.4,CZ,15,1.4,'scu',b=0.4); s.cyl(CX,3.0,CZ,12.5,1.2,'nero',b=0.3)
    for k,c in enumerate(('nero','ros','nero')): P=[(196,3.2+k*2.2,27+k*2),(176,1.8,24+k*2),(160,1.6,22+k*2),(144,3.6,20+k*2)]; [s.limb(P[i],P[i+1],1.3,1.3,c) for i in range(3)]
    # le impalcature: montanti, traverse, le passerelle del piano di sopra, le scalette
    for x in(40,58,163,181): s.box(x,0,22,2.2,86,2.2,'ara',r=0.5,pat=grooves([(1,k*8) for k in range(-6,7)],0.5,-0.35))
    for x0,x1 in((40,60),(163,183)):
        for y in(22,70): s.limb((x0+1,y-10,23),(x1-1,y+10,23),0.6,0.6,'acc'); s.limb((x0+1,y+10,23),(x1-1,y-10,23),0.6,0.6,'acc')
    yy=(CH-DEP*0.30*S14)/C14-3
    for x,w in((-2,64),(161,66)):
        s.box(x,yy,8,w,2.4,15,'acc',r=0.4,pat=grooves([(0,k*6) for k in range(-6,7)],0.5,-0.25)); s.box(x,yy+0.2,7,w,1.8,1.2,'oro',r=0.3,pat=hz(2.6)); s.box(x,yy+9,22.4,w,1,1,'acc'); [s.box(x+3+k*9,yy+2,22.4,0.9,8,0.9,'acc') for k in range(int(w/9))]
        [s.box(x+w*q-5,yy-2.0,12,10,1.6,4,'gW',r=0.4) for q in(0.3,0.75)]; [s.luce(x+w*q,yy-4,32,'#ffe0a8','') for q in(0.3,0.75)]
    for x in(50,170): [s.box(x,3+k*5.2,19,6.4,1.0,1.2,'acc',r=0.3) for k in range(9)]; s.box(x-0.6,0,19,1.2,52,1.4,'acc',r=0.3); s.box(x+5.8,0,19,1.2,52,1.4,'acc',r=0.3)
    # il carroponte in cima: il carrello va e viene, il gancio pende
    s.box(-2,84,16,W+4,3.0,4,'oro',r=0.5,pat=hz(4)); px=CX+36*np.sin(a); s.box(px-8,81,14,16,4,8,'acc2',r=1.0); s.box(px-5,79.6,13.4,3,2,2,'gR' if int(t*8)%2 else 'gO',r=0.4); s.limb((px,81,18),(px,74,18),0.5,0.5,'scu'); s.box(px-2.6,71.6,16,5.2,2.8,4,'oro',r=0.8); s.limb((px,71.6,18),(px+1.4,68.6,18),0.8,0.5,'acc')
    # a sinistra, a terra: il tavolo dei progetti e i comandi
    s.box(4,0,20,30,8.0,11,'acc2',r=0.9,pat=pannelli(10,8)); s.box(3,7.8,19,32,1.6,12,'scu',r=0.5); [s.box(6+i*4.6,9.2,20,2.4,0.9,2.2,('gR','gY','gG','gC')[(i+int(t*8))%4],r=0.2) for i in range(6)]
    schermo(s,5,11.4,29,13,9,'gC',onda(t)); schermo(s,20,11.4,29,13,9,'gG',testo(t)); s.luce(19,15,30,'#58e8f0','schermo')
    # lo schema della macchina, disegnato in bianco sul muro: un cerchio, gli assi, le quote
    def schema(x,y): q=np.hypot(x,y); return [('gW',(np.abs(q-6)<0.5)|(np.abs(q-2.6)<0.45)|((np.abs(x)<0.4)&(np.abs(y)<8))|((np.abs(y)<0.4)&(np.abs(x)<14)&(np.floor(x)%3>0))|((np.abs(np.abs(x)-12.5)<0.4)&(np.abs(y)<5)))]
    s.box(3,23,37,33,20,2,'leg',r=0.6); s.box(4.4,24.4,36.4,30.2,17.2,1,'blu',r=0.2,pat=dipinto(schema))
    # di sopra: a sinistra gli armadi, a destra i quadri elettrici
    y2=yy+2.4
    for k in range(3): x=4+k*9; s.box(x,y2,30,8.2,21,8,'blu',r=0.5); s.box(x+1.6,y2+16,29.4,5,0.8,1,'scu',r=0.1); s.box(x+1.6,y2+14,29.4,5,0.8,1,'scu',r=0.1); s.box(x+6,y2+9,29.2,0.9,2.6,0.8,'oro',r=0.2)
    s.box(188,y2,30,30,22,8,'acc',r=0.7,pat=pannelli(15,11)); [s.box(191+k*7.0,y2+13,29.2,4.4,5.4,1,('gG','gY','gG','gC')[(k+int(t*4))%4],r=0.4) for k in range(4)]; [s.box(191+k*7.0,y2+4,29,3.0,5,1.4,'ros' if k%2 else 'scu',r=0.5) for k in range(4)]; s.luce(203,y2+14,26,'#8cf07a','')
    # a destra, a terra: il trasformatore con gli isolatori e le casse dei pezzi
    s.box(192,0,24,28,15,12,'ver',r=1.2,pat=grooves([(0,k*3.4) for k in range(-3,4)],0.7,-0.4)); [ (s.cyl(197+k*8.6,15,30,2.0,6,'cre',pat=grooves([(1,j*1.8) for j in range(-1,2)],0.5,-0.4)),s.ell(197+k*8.6,21.6,30,1.4,1.4,1.4,'ram')) for k in range(3)]
    if int(t*8)%3==0: s.limb((197,22,29),(201,24.6,29),0.4,0.4,'gC'); s.limb((201,24.6,29),(205.6,22,29),0.4,0.4,'gC')
    s.luce(205,22,24,'#8adcff','scintille'); s.box(206,0,8,14,9,10,'leg',r=0.6,pat=pannelli(7,4.5)); s.box(209,9,10,9,6,7,'leg2',r=0.6,pat=pannelli(4.5,6)); s.box(184,0,7,8,4.4,8,'ros',r=0.8); s.box(185,4.4,9,6,0.8,3,'acc',r=0.3)
    for x in(92,132): s.box(x-8,(s.top)/C14-3.4,8,16,2.2,8,'gW',r=0.6); s.luce(x,s.top-4,48,'#fff0d0','lampada')
    return s
# ============================================================ le sei macchine
def acceso(m,k): return m if k else 'scu'
def testata(s,n,nuc,on,t):
    """Nucleare: un missile a segmenti, col nucleo nella finestra"""
    a=2*np.pi*t; p=0.5+0.5*np.sin(a); x=CX; z=CZ
    if n>0:
        s.cyl(x,4,z,13,8,'acc2',b=1.0); s.cyl(x,2.6,z,8,3,'nero'); [s.m.group().box(tr(x+q*14.5,9.6,-z)@rz(-q*16),2.2,6.4,5,'ros',r=0.8) for q in(-1,1)]; s.box(x-1.6,3.4,z-15,3.2,11,4,'ros',r=0.8)
        if on: s.ell(x,3.4,z-6,7+2*p,2.4,3,'gO')
    if n>1: s.cyl(x,12,z,14,13,'cre',b=1.2,pat=righe('ros',1,40,3.0,ph=-2)); [s.cyl(x+q*13.4,13,z-3,1.6,11,'acc') for q in(-1,1)]
    if n>2: s.cyl(x,25,z,14,4.4,'acc2',b=0.8); [s.box(x-13+k*5.0,26.4,z-13.4+abs(k-2.6)*1.2,2.0,1.4,1,'gY' if (k+int(t*8))%3 or not on else 'gR',r=0.3) for k in range(6)]
    if n>3:
        s.cyl(x,29.4,z,14,19,'cre',b=1.2); s.disc(x,39,z-12.6,8.6,4,'acc',b=0.8); s.disc(x,39,z-15,6.6,2,'nero',b=0.3)
    if nuc: s.ell(x,39,z-14.6,5.0+0.5*p*on,5.0+0.5*p*on,2.6,'gG'); [s.tor(x,39,z-15.4,6.2,0.6,'gW' if on else 'oro',rot=rx(90)@rz(t*180+k*60)@rx(62)) for k in range(2)]
    if n>4: s.cyl(x,48.4,z,14,4.0,'ros',b=0.8); s.m.group().limb((x,52,-z),(x,64,-z),13.4,9.2,'cre'); s.box(x-3,55,z-14,6,5,2,'oro',r=0.6)
    if n>5: s.m.group().limb((x,65,-z),(x,77,-z),9.0,2.6,'ros'); s.cyl(x,78,z,0.8,5,'acc'); s.ell(x,83,z,1.4,1.4,1.4,'gR' if on or int(t*4)%2 else 'gO')
def amplificatore(s,n,nuc,on,t):
    """Psicotronica: un diapason con gli anelli che risuonano attorno a un cristallo pensante"""
    a=2*np.pi*t; p=0.5+0.5*np.sin(a); x=CX; z=CZ
    if n>0: s.cyl(x,3,z,17,5,'scu',b=1.2); s.cyl(x,7.4,z,12,4,'vio',b=1.0); [s.box(x-11+k*5,5,z-16.4+abs(k-2)*1.0,2.6,1.4,1,'gM' if on and (k+int(t*8))%2 else 'vio',r=0.3) for k in range(5)]
    if n>1: s.cyl(x,11,z,5.4,12,'acc2',b=0.8,pat=grooves([(1,k*2.6) for k in range(-2,3)],0.6,-0.35)); s.ell(x,24.4,z,9,4.2,8,'acc')
    for k,q in enumerate((-1,1)):
        if n>2+k: P=[(x+q*7,25,z),(x+q*17,31,z),(x+q*20,43,z),(x+q*17,56,z)]; [s.m.p and s.limb(P[i],P[i+1],4.4-i*0.5,3.9-i*0.5,'vio' if i%2 else 'acc') for i in range(3)]
        if n>4+k: s.limb((x+q*17,56,z),(x+q*10.5,71,z),3.0,1.4,'acc'); s.ell(x+q*9.4,74.4,z,3.4,3.4,3.4,'gM' if on else 'rosa'); s.tor(x+q*17,54,z,4.6,1.0,'oro',rot=rx(20))
    if nuc:
        s.ell(x,43,z,9+0.6*p*on,10.4+0.6*p*on,8,'gM',pat=lambda q,nn:np.where(np.sin(q[:,0]*1.3+2*np.sin(q[:,1]*0.9))>0.25,0.0,-0.5).astype(np.float32)); s.limb((x,28,z),(x,34,z),2.4,1.6,'rosa')
        for k in range(2+on): s.tor(x,43,z,13+k*1.6,0.7,'gV' if on else 'oro',rot=rx(90)@rz(t*180*(1 if k%2 else -1)+k*50)@rx(66))
def ponte(s,n,nuc,on,t):
    """Xenobiologia: un arco vivo di osso e carne, con un cuore appeso in mezzo"""
    a=2*np.pi*t; p=0.5+0.5*np.sin(a); x=CX; z=CZ
    for k,q in enumerate((-1,1)):
        if n>k:
            s.ell(x+q*24,5,z,11,5.4,10,'skinA'); s.ell(x+q*24,8,z-3,7,5,7,'fog'); [s.limb((x+q*24,5,z-4),(x+q*(24+d),3.4,z-9),2.2,0.8,'fog2') for d in(-10,-3,5,10)]; s.limb((x+q*24,8,z),(x+q*27,24,z),7.2,5.4,'skinA'); [s.ell(x+q*(25+j*0.7),12+j*4.4,z-6.4+j*0.4,2.2,1.4,1.4,'cre') for j in range(3)]
        if n>2+k: P=[(x+q*27,24,z),(x+q*25,40,z),(x+q*17,54,z)]; [s.limb(P[i],P[i+1],5.4-i,4.6-i,'skinA') for i in range(2)]; [s.limb((x+q*(27-j*2.6),28+j*8.4,z-3),(x+q*(15-j*1.0),31+j*7.0,z-5),1.5,0.7,'cre') for j in range(3)]; [s.ell(x+q*(27.4-j*1.6),30+j*9,z-5,1.5,1.5,1.0,'gT' if on else 'ver') for j in range(2)]
    if n>4: P=[(x-17,54,z),(x-9,64,z),(x,67.4,z),(x+9,64,z),(x+17,54,z)]; [s.limb(P[i],P[i+1],3.8,3.8,'skinA') for i in range(4)]; s.ell(x,69,z-1,7,4.6,6,'cre'); [s.ell(x+d,70,z-6.4,1.4,1.8,1,'nero') for d in(-2.6,2.6)]
    if n>5: [s.limb((x+d*0.5,64,z),(x+d,51+abs(d)*0.35,z-1),1.0,0.6,'rosa') for d in(-9,-4,4,9)]; s.ell(x,60,z,4.2,3.4,4,'ros')
    if nuc: k=1+0.09*p*(1+on); s.ell(x,42,z-2,9.4*k,11.4*k,8,'ros'); s.ell(x-3.4,47,z-4,5.0*k,5.4*k,5,'rosa'); s.limb((x,52,z),(x,59,z),2.6,1.8,'ros'); [s.limb((x+6*q,45,z-5),(x+17*q,40,z-1),1.2,0.7,'gT' if on else 'fog2') for q in(-1,1)]; s.ell(x+1.4,41,z-9.0,3.4*k,4.4*k,1.6,'gT' if on else 'gO')
def specchio(s,n,nuc,on,t):
    """Fotonica: un fiore di petali d'argento su un piede girevole, con la lente al centro"""
    a=2*np.pi*t; p=0.5+0.5*np.sin(a); x=CX; z=CZ; cy=48
    if n>0: s.cyl(x,3,z,16,4.4,'scu',b=1.0); s.cyl(x,7,z,8,6,'acc2',b=0.8); s.limb((x,12,z),(x,44,z+8),4.6,3.4,'acc'); [s.limb((x+q*9,7,z),(x+q*2,28,z+3),1.6,1.2,'oro') for q in(-1,1)]; s.disc(x,cy,z+3,10.5,6,'acc2',b=1.0)
    for k in range(5):
        if n>1+k:
            g=90+72*(k*2%5); c,sn=np.cos(np.radians(g)),np.sin(np.radians(g)); M=tr(x+c*17.5,cy+sn*17.5,-z)@rz(g)@ry(-16)
            s.m.group().ell(M,16.4,8.8,1.9,'oro'); s.m.group().ell(M@tr(0.4,0,1.5),14.6,7.2,1.5,'gY' if on else 'bia',pat=lambda q,nn,k=k:np.where(np.abs(q[:,1])<0.5,-0.35,np.where(np.abs((q[:,0]+30)%6)<0.6,-0.2,0.0)).astype(np.float32))
    if n>5: s.tor(x,cy,z-3.4,9.6,1.3,'oro')
    if nuc: s.disc(x,cy,z-3,8.4,3,'nero',b=0.4); s.ell(x,cy,z-5,6.6+0.5*p*on,6.6+0.5*p*on,3.0,'gC' if not on else 'gW'); s.ell(x-2,cy+2.2,z-7.6,1.6,1.4,0.8,'gW'); on and [s.limb((x,cy,z-8),(x+22*np.cos(a+q),cy+22*np.sin(a+q),z-9),0.9,0.3,'gW') for q in(0.3,2.4,4.5)]
def portale(s,n,nuc,on,t):
    """Quantistica: un anello di sei archi in piedi, con un cubo impossibile che galleggia in mezzo"""
    a=2*np.pi*t; p=0.5+0.5*np.sin(a); x=CX; z=CZ; cy=43; R=33
    s_=s
    if n>0: s.box(x-20,2.6,z-10,40,5,20,'scu',r=1.2); [s.box(x+q*15-4,6,z-7,8,7,14,'acc2',r=1.2) for q in(-1,1)]
    for k in range(6):
        if n>k:
            g0=-120+60*(0,1,5,2,4,3)[k]
            for j in range(4):
                g=np.radians(g0+7.5+j*15); g2=np.radians(g0+7.5+j*15+15); A=(x+R*np.cos(g-0.13),cy+R*np.sin(g-0.13),z); B=(x+R*np.cos(g2-0.13),cy+R*np.sin(g2-0.13),z); s.limb(A,B,4.6,4.6,'vio' if j%3 else 'acc')
            g=np.radians(g0+30); s.m.group().box(tr(x+R*np.cos(g),cy+R*np.sin(g),-(z-4))@rz(np.degrees(g)),6.0,4.6,3.2,'acc2',r=1.0); s.ell(x+R*np.cos(g),cy+R*np.sin(g),z-7.8,2.2,2.2,1.0,'gV' if on or nuc else 'scu')
    if nuc:
        if on:
            for k in range(3): s.tor(x,cy,z+4+k*2,26-k*7,1.1,('gV','gM','gC')[(k+int(t*8))%3])
        for r,mt in((9.4,'vio'),(5.4,'gV')): s.m.group().box(tr(x,cy,-z+(-6 if r<6 else 0))@ry(45+90*t)@rx(35),r,r,r,mt,r=0.4,pat=None if r<6 else (lambda q,nn:(np.zeros(len(q),np.float32),[('gV',(np.sort(np.abs(q),1)[:,1]>8.0))])))
def scudo(s,n,nuc,on,t):
    """Magnetica: una torre di bobine tra due poli, col magnete che ci galleggia dentro"""
    a=2*np.pi*t; p=0.5+0.5*np.sin(a); x=CX; z=CZ
    if n>0: s.cyl(x,3,z,18,5,'scu',b=1.2); s.cyl(x,7.6,z,14,4,'acc2',b=1.0,pat=hz(4)); [s.box(x+q*17-3,3,z-5,6,8,10,'blu',r=1.0) for q in(-1,1)]
    def bob(y,r): s.cyl(x,y,z,r-2.6,8.4,'acc2',b=0.6); [s.tor(x,y+1.4+j*2.7,z,r,1.5,'ram',rot=rz(0)) for j in range(3)]
    if n>1: bob(12,13.4)
    if n>2: s.cyl(x,21,z,15,2.4,'blu',b=0.6); [s.limb((x+q*13,22,z),(x+q*18,33,z),1.9,1.5,'acc') for q in(-1,1)]
    if n>3: [s.limb((x+q*18,33,z),(x+q*18,49,z),1.6,1.6,'acc') for q in(-1,1)]; [s.ell(x+q*18,41,z,3.6,5.4,3.6,'ros' if q<0 else 'blu') for q in(-1,1)]; [s.limb((x+q*18,49,z),(x+q*13,59,z),1.5,1.9,'acc') for q in(-1,1)]
    if n>4: s.cyl(x,58,z,15,2.4,'ros',b=0.6); bob(60.6,12.4)
    if n>5: s.cyl(x,69.6,z,9.5,3.4,'acc2',b=0.8); s.limb((x,73,z),(x,81,z),3.4,1.6,'acc'); s.ell(x,83,z,3.2,3.2,3.2,'gB' if on else 'azz')
    if nuc:
        s.ell(x,41+1.2*np.sin(a),z,8.6,8.6,8.6,'ros',pat=lambda q,nn:(np.zeros(len(q),np.float32),[('blu',q[:,1]<0),('oro',np.abs(q[:,1])<0.9)]))
        if on: [s.tor(x,41,z,12.6+k*1.2,0.7,'gB' if k else 'gR',rot=rx(90)@rz((t*180+k*90))@rx(58)) for k in range(2)]; [[s.limb((x-6+i*4,31+20*q+1.6*np.sin(i*2.1+a*2),z-9),(x-2+i*4,31+20*q+1.6*np.sin(i*2.1+2.1+a*2),z-9),0.6,0.6,'gW') for i in range(3)] for q in(0,1)]
MACCHINE=(testata,amplificatore,ponte,specchio,portale,scudo)
LUCI=('#6cff80','#ff70cc','#40f0b8','#ffe890','#b478ff','#6aa8ff')
def macchina(tesi,stato,t=0.0):
    s=St(4,2); MACCHINE[tesi](s,min(stato,6),stato>=7,int(stato>=8),t); return s
Z.COL['CANTIERE']='#56606c'; Z.TRV['CANTIERE']='#c0392e'; Z.PV['CANTIERE']='#666e78'; Z.FUN['CANTIERE']=cantiere
def sprite(tesi,stato,t=0.0,ss=4):
    """la macchina da sola, sfondo trasparente, ritagliata"""
    x,y,w,h=RIT; 
    if stato==0: return np.zeros((h,w,4),np.uint8)
    s=macchina(tesi,stato,t); im=render(s.m,mats('CANTIERE'),s.W,s.H,(0,s.H-FONDO),0,pitch=PIT,ss=ss,rim=0.62,key=KEY,sun=SUN,outline=True); return im[y:y+h,x:x+w]
STATI,ACCESI=8,4                  # le colonne del foglio: da 0 blocchi al nucleo montato, poi la macchina accesa che si muove
def _foto(q): return sprite(*q)
def _fotogramma(i): im,s=disegna('CANTIERE',i/8); return im,s.luci
def esporta(dove):
    import json; from multiprocessing import Pool; from PIL import Image; from posti import POSTI
    with Pool(2) as p:
        r=p.map(_fotogramma,range(8),1); m=p.map(_foto,[(te,min(k,8),0.2 if k<8 else (k-8)/ACCESI) for te in range(6) for k in range(STATI+ACCESI)],2)
    W,H=r[0][0].shape[1],r[0][0].shape[0]; o=Image.new('RGB',(W*8,H)); [o.paste(Image.fromarray(im).convert('RGB'),(i*W,0)) for i,(im,_) in enumerate(r)]; o.save(dove+'/base/stanze/cantiere.png')
    w,h=RIT[2:]; o=Image.new('RGBA',(w*(STATI+ACCESI),h*6)); [o.paste(Image.fromarray(im),((i%(STATI+ACCESI))*w,(i//(STATI+ACCESI))*h)) for i,im in enumerate(m)]; o.save(dove+'/base/stanze/cantiere_macchine.png')
    luci=[]
    for n in range(len(r[0][1])): v=[l[n] for _,l in r]; luci.append(v[0] if all(x==v[0] for x in v) else [v[0][0],v[0][1],v[0][2],[x[3] for x in v],v[0][4]])
    q=POSTI['CANTIERE']; J=json.load(open(dove+'/art.json'))
    J['rooms']['CANTIERE']=dict(frames=8,fps=8,image='base/stanze/cantiere.png',varianti=1,lights=[luci],spots=q['spots'],walk=q['walk'],
        machine=dict(image='base/stanze/cantiere_macchine.png',size=[w,h],at=list(RIT[:2]),built=STATI,running=ACCESI,core=[CX,61],glow=list(LUCI)))
    json.dump(J,open(dove+'/art.json','w'),ensure_ascii=False,indent=1)
if __name__=='__main__' and sys.argv[1:2]==['esporta']: esporta(sys.argv[2])
elif __name__=='__main__':
    from PIL import Image
    im,_=disegna('CANTIERE',0.3); base=Image.fromarray(im); solo=sys.argv[1:]
    fatti=[(int(solo[0]),k,0.2) for k in range(1,9)] if solo and solo[0].isdigit() else [(k,8,0.2) for k in range(6)]
    if solo==['stanza']: fatti=[(0,0,0)]
    W,H=base.size; col=2; o=Image.new('RGBA',(col*(W+4),((len(fatti)+1)//col)*(H+4)),(20,24,34,255))
    for i,(te,st,t) in enumerate(fatti): b=base.copy(); b.alpha_composite(Image.fromarray(sprite(te,st,t)),RIT[:2]); o.paste(b,((i%col)*(W+4),(i//col)*(H+4)))
    o.resize((o.width*3,o.height*3),0).save('anteprima_cantiere.png')
