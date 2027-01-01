"""stanze.py - Le stanze della base: modelli 3D visti di fronte e un po' dall'alto, ridotti a pixel
art. Una casella della mappa = 56 × 52 pixel. In alto c'è la trave (10 pixel) dove il gioco scrive il
nome; in basso il bordo del pavimento (3 pixel). Ogni stanza è una funzione del tempo t (0..1)."""
import numpy as np, sys, json, os
from engine import *
from varianti import lch,rgb
from robot import grooves,vents
CW,CH=56,52; TRAVE=10; FONDO=3; DEP=40; PIT=-14
S14,C14=np.sin(np.radians(14)),np.cos(np.radians(14)); PAV=DEP*S14           # quanti pixel di pavimento si vedono
def hexs(c): return '#%02x%02x%02x'%tuple(int(v) for v in c)
def T(h,spec=0.6,cr=1.0,rim=None,lo=0.30,hi=1.30):
    """una rampa di sei toni da un colore: ombre più fredde, luci più calde"""
    L,C,H=lch(hexrgb(h)); out=[]
    for k in np.linspace(0,1,6):
        l=L*(lo+(hi-lo)*k**0.92); dh=(-22*(1-k)**1.5 if 60<H<300 else 18*(1-k)**1.5) ; out.append(hexs(rgb(min(l,0.985),C*cr*(0.80+0.35*np.sin(np.pi*min(k+0.12,1))),H+dh)))
    return Mat(out,rim=rim or out[-1],spec=spec)
def G(h):
    """un materiale che fa luce"""
    L,C,H=lch(hexrgb(h)); return Mat([hexs(rgb(min(L*k,0.99),C*c,H)) for k,c in((0.72,1.1),(0.85,1.1),(1.0,1.0),(1.10,0.75),(1.2,0.45),(1.3,0.15))],glow=True)
COM=dict(acc=T('#8496a4',1.4),acc2=T('#5a6a78',1.0),scu=T('#2c3642',0.8),nero=T('#171d26',0.8,lo=0.45),cre=T('#e6d8b8',0.8),bia=T('#e8eeee',0.8,lo=0.42,hi=1.1),ros=T('#d0341e',1.0),ara=T('#e8862a',1.0),oro=T('#e6ae2c',1.2),ver=T('#4a9c4a',0.6),fog=T('#5aa83c',0.3),fog2=T('#2f7a40',0.3),blu=T('#2e68b4',1.0),azz=T('#5cb4d8',1.2),vio=T('#8456b8',0.8),rosa=T('#d86a94',0.8),leg=T('#a06a3a',0.5),leg2=T('#6e4426',0.4),pie=T('#8a8a88',0.3),sab=T('#dcc896',0.2,lo=0.55,hi=1.15),ram=T('#c47a46',1.3),
 ve=Mat(['#0d2a3a','#134054','#1f6074','#3c93a0','#7cc8c8','#d8fff4'],rim='#ffffff',spec=2.5),gG=G('#6cf04a'),gC=G('#3cd8f0'),gY=G('#ffcf4a'),gR=G('#ff4a30'),gO=G('#ff9a30'),gM=G('#ff5ac0'),gV=G('#a868ff'),gW=G('#fff2d0'),gB=G('#4a8cff'),gT=G('#30e8b0'),pel=T('#e8b48c',0.3),skinA=T('#6cc05a',1.0))
KEY=(-0.30,0.80,0.52); SUN=(0.7,0.5,-0.1)
class St:
    def __init__(s,w,h=1): s.m=Model(); s.W=w*CW; s.H=h*CH; s.top=s.H-FONDO-TRAVE; s.luci=[]
    def g(s): s.m.group(); return s.m
    def box(s,x,y,z,w,h,d,mat,r=0.5,**k):
        """scatola: x,y = angolo in basso a sinistra del davanti; z = profondità (0 davanti, 40 in fondo)"""
        s.m.group().box(tr(x+w/2,y+h/2,-(z+d/2)),w/2,h/2,d/2,mat,r=min(r,w/2,h/2,d/2)*0.9,**k); return s
    def add(s,x,y,z,w,h,d,mat,r=0.3,**k): s.m.box(tr(x+w/2,y+h/2,-(z+d/2)),w/2,h/2,d/2,mat,r=min(r,w/2,h/2,d/2)*0.9,**k); return s
    def cyl(s,x,y,z,r,h,mat,b=0.4,**k): s.m.group().cyl(tr(x,y+h/2,-z),r,h/2,mat,b=min(b,h/2.2,r/2),**k); return s      # verticale: base in (x,y)
    def hcyl(s,x,y,z,r,l,mat,b=0.4,**k): s.m.group().cyl(tr(x+l/2,y,-z)@rz(90),r,l/2,mat,b=b,**k); return s                  # orizzontale
    def disc(s,x,y,z,r,d,mat,b=0.3,**k): s.m.group().cyl(tr(x,y,-z)@rx(90),r,d/2,mat,b=min(b,d/2.2),**k); return s
    def ell(s,x,y,z,a,b,c,mat,**k): s.m.group().ell(tr(x,y,-z),a,b,c,mat,**k); return s
    def limb(s,a,b,r1,r2,mat,**k): s.m.group().limb((a[0],a[1],-a[2]),(b[0],b[1],-b[2]),r1,r2,mat,**k); return s
    def tor(s,x,y,z,R,r,mat,rot=None,**k): s.m.group().torus(tr(x,y,-z)@(rot if rot is not None else rx(90)),R,r,mat,**k); return s
    def luce(s,x,y,r,c,modo=''): s.luci.append([round(x),round(s.H-FONDO-y),r,c,modo]); return s     # y dal pavimento
def pannelli(sx,sy,k=-0.13,off=0.5,var=0.06):
    def f(p,n):
        row=np.floor((p[:,1]+200)/sy); x=(p[:,0]+400+row%2*off*sx)%sx; y=(p[:,1]+200)%sy; return (np.where((x<1.0)|(y<1.0),k,0)+var*np.sin(row*7.1+np.floor((p[:,0]+400+row%2*off*sx)/sx)*3.7)).astype(np.float32)
    return f
def doghe(s,k=-0.13):
    def f(p,n): return (np.where((p[:,0]+400)%s<1.0,k,0)+0.05*np.sin(np.floor((p[:,0]+400)/s)*5.3)).astype(np.float32)
    return f
def mattonelle(s,k=0.10):
    def f(p,n): return (k*(((np.floor((p[:,0]+400)/s)+np.floor((p[:,2]+400)/s))%2)*2-1)).astype(np.float32)
    return f
def righe(mat,ax,passo,w,ph=0.0,lo=-99,hi=99,bx=1):
    """righe di un altro materiale"""
    def f(p,n): return np.zeros(len(p),np.float32),[(mat,(((p[:,ax]+400+ph)%passo)<w)&(p[:,bx]>lo)&(p[:,bx]<hi))]
    return f
def dipinto(fn):
    """fn(x,y) → elenco di (materiale, maschera), in pixel dal centro del pezzo"""
    def f(p,n): return np.zeros(len(p),np.float32),fn(p[:,0],p[:,1])
    return f
def hz(s=3.0): return lambda p,n:(np.zeros(len(p),np.float32),[('nero',((p[:,0]+p[:,1]+400)%(2*s))<s)])
def guscio(s,muro,pav,trave,wp=None,fp=None,zocc='scu',lampade=(),fascia=None):
    """parete, pavimento, trave col nome, montanti"""
    W,H=s.W,s.H; top=s.top+TRAVE
    s.box(-4,-3,DEP,W+8,H+20,4,muro,r=0.1,pat=wp or pannelli(22,15)); s.box(-4,-6,-1.0,W+8,6,DEP+1,pav,r=0.1,pat=fp or mattonelle(9))
    s.box(-4,-6,-2.4,W+8,5.2,1.6,'scu',r=0.3); s.box(-4,0,DEP-2,W+8,3,2,zocc,r=0.4)
    if fascia: s.box(-4,fascia[0],DEP-0.8,W+8,fascia[1],1,fascia[2],r=0.2)
    for x in(-2.4,W-0.6): s.box(x,-4,-3,3.0,H+4,DEP+3,'scu',r=0.4)
    s.box(-4,(s.top+0.4)/C14,-3,W+8,TRAVE+2,9,trave,r=0.8); s.box(-4,(s.top+0.4)/C14-0.8,-2.4,W+8,1.3,8,'scu',r=0.3)
    for x in lampade: s.box(x-6,(s.top)/C14-3.2,6,12,2.0,7,'gW',r=0.6); s.luce(x,s.top-4,34,'#ffe2b0','lampada')
def schermo(s,x,y,z,w,h,mat='gC',fn=None,bordo='nero',d=2.4): s.box(x,y,z,w,h,d,bordo,r=0.7); s.box(x+1.2,y+1.2,z-0.5,w-2.4,h-2.4,1,mat,r=0.2,pat=dipinto(fn) if fn else None); return s
def onda(t,mat='nero',a=2.0,f=0.9): return lambda x,y:[(mat,np.abs(y-a*np.sin(x*f+t*2*np.pi))>0.9)]
def testo(t,mat='nero',seed=1):
    def f(x,y): r=np.floor((y+50+t*8)/2.0); w=np.sin(r*12.9+seed)*4; return [(mat,((y+50+t*8)%2.0<0.9)|(x>w))]
    return f
def ecg(t):
    def f(x,y):
        d=np.round(x-(-7+14*(t%1))); h=np.select([np.abs(d)<0.5,d==1,d==-1],[4.0,-2.6,1.2],0.0); lo,hi=np.minimum(h,0)-0.6,np.maximum(h,0)+0.6; return [('nero',~((y>lo)&(y<hi)))]
    return f
def console(s,x,z,w,mat='acc2',sch='gC',t=0.0,h=9.0):
    s.box(x,0,z,w,h,8,mat,r=0.8,pat=pannelli(8,6,-0.12)); s.box(x+0.5,h-0.4,z-0.6,w-1,1.6,8,'scu',r=0.5)
    n=max(int(w/4),1)
    for i in range(n): s.box(x+1.6+i*(w-3)/n,h+0.9,z+1.0,1.7,0.8,1.6,('gR','gY','gG','gC')[(i+int(t*4))%4],r=0.2)
    schermo(s,x+w*0.12,h+2.6,z+5,w*0.76,8.4,sch,onda(t))
# ============================================================ le diciotto stanze
def generatore(t,tesi=0):
    s=St(2); guscio(s,'muro','pav','trave',lampade=(20,)); c=('gG','gM','gT','gY','gV','gR')[tesi]; a=2*np.pi*t; pul=0.5+0.5*np.sin(a)
    for y in(28,33): s.hcyl(0,y,36,1.7,62,'ram' if y<30 else 'acc'); 
    s.cyl(8,0,34,2.2,34,'acc2'); s.disc(24,23,38,5.6,2,'cre'); s.disc(24,23,36.6,4.2,1,'nero'); s.limb((24,23,35),(24+3.4*np.cos(2.4-pul*1.3),23+3.4*np.sin(2.4-pul*1.3),35),0.7,0.4,'gR')
    console(s,4,16,22,'acc2',c,t)
    # il reattore: due basamenti e la camera col nucleo della Tesi
    s.box(58,0,14,48,4,22,'scu',r=1.2); s.box(60,3.4,16,44,2.2,19,'oro',r=0.6,pat=hz(3.4)); s.cyl(82,5,26,14,3.4,'acc',b=0.8); s.cyl(82,28,26,14,5,'acc',b=0.8); s.cyl(82,32,26,8,7,'acc2')
    for x in(63,101): s.cyl(x,5,24,3.2,28,'acc2',b=0.6,pat=righe('oro',1,7,2.0)); s.ell(x,34,24,3.6,2.6,3.6,'ros')
    s.cyl(82,8,37,11.0,21,'nero',b=0.4)
    if tesi==0:                                             # barre nell'acqua azzurro-verde
        for i in range(5): s.cyl(73.6+i*4.2,9,20-abs(i-2)*-1.0,1.5,8+6*(0.5+0.5*np.sin(a+i*1.3)),'gG' if i%2 else 'gC')
    elif tesi==1:                                           # un cervello di cristallo
        s.ell(82,19+pul,20,8.4,6.4,6,'gM',pat=lambda p,n:np.where(np.sin(p[:,0]*1.5+2*np.sin(p[:,1]*1.1))>0.25,0.0,-0.5).astype(np.float32)); s.ell(82,12+pul,20,2,3.4,2,'rosa'); s.tor(82,19,18,10,0.6,'gV',rot=rx(90)@rz(t*180)@rx(20))
    elif tesi==2:                                           # un cuore alieno che batte
        k=1+0.10*pul; s.ell(82,18,20,7*k,8.4*k,6,'skinA'); [s.limb((82,18,16),(82+9.6*np.cos(q),18+9*np.sin(q),17),1.6,0.6,'fog2') for q in(0.6,1.7,2.7,3.9,5.4)]; s.ell(82,18,13.6,3.4*k,4.2*k,1.6,'gT')
    elif tesi==3:                                           # un prisma di luce
        for i in range(3): s.m.group().spike(tr(82,18.4,-20)@ry(t*120+i*60)@rx(180*(i%2)),5.4,0.6,9.4,'gY' if i%2 else 'gW')
    elif tesi==4:                                           # un cubo dentro un cubo
        for r,mt in((7.2,'vio'),(4.2,'gV')): s.m.group().box(tr(82,18,-20+(-6 if r<5 else 0))@ry(45+90*t)@rx(35),r,r,r,mt,r=0.4,pat=None if r<5 else (lambda p,n:(np.zeros(len(p),np.float32),[('gV',(np.sort(np.abs(p),1)[:,1]>6.0))])))
    else:                                                   # due poli e l'arco che li unisce
        s.ell(75,18,20,3.6,8,4,'gR'); s.ell(89,18,20,3.6,8,4,'gB')
        for k in range(3): P=[(78+i*2.0,18+(k-1)*5+2.0*np.sin(i*2.1+a*2+k),16) for i in range(5)]; [s.limb(P[i],P[i+1],0.7,0.7,'gW') for i in range(4)]
    for x in(70.6,93.4): s.box(x-0.8,8,13.4,1.6,21,2,'acc',r=0.4)
    for y in(12.6,24.4): s.m.group().torus(tr(82,y,-26),13.0,0.7,'acc')
    s.luce(82,18,40,{0:'#5cff70',1:'#ff64c8',2:'#30f0b8',3:'#ffd860',4:'#a868ff',5:'#ff5a48'}[tesi],'pulsa'); return s
def laboratorio(t):
    s=St(3); guscio(s,'muro','pav','trave',lampade=(34,104),fascia=(16,1.4,'azz')); a=2*np.pi*t
    # bancone con schermi e microscopio
    s.box(6,0,18,58,8.4,12,'bia',r=0.8,pat=pannelli(14.5,9)); s.box(5,8,17,60,1.5,14,'acc',r=0.5)
    schermo(s,9,17,33,24,14,'gC',lambda x,y:[('nero',(np.hypot(x-6*np.sin(a),y)>4.4)&(np.abs(y)>0.6)&(np.abs(x+7)>0.8))]); schermo(s,35,18,33,15,12,'gT',testo(t))
    schermo(s,12,10.4,24,13,7.4,'gC',onda(t)); s.box(30,9.4,22,5,1.4,5,'scu'); s.limb((31,10,24),(34.4,16,24),0.9,0.9,'acc'); s.limb((34.4,16,24),(31.6,17.4,24),1.4,1.0,'nero')
    for i,(x,c,h) in enumerate(((42,'gM',5),(47,'gG',6.4),(52,'gC',4.4),(57,'gY',5.6))): s.m.group().spike(tr(x,9.6,-23),2.2,0.8,h,'ve'); s.m.group().spike(tr(x,9.8,-22.2),1.9,1.2,h*0.5,c)
    # il tubo col campione
    s.cyl(82,0,24,9.4,4,'acc2',b=0.8); s.cyl(82,31,24,9.4,6,'acc2',b=0.8); s.cyl(82,3.6,27,8.0,28,'ve',b=0.2,pat=righe('gT',1,9,1.0,ph=-t*9)); b=1.6*np.sin(a); s.ell(82,16+b,18,4.6,5.4,3.4,'skinA'); s.ell(82,21.4+b,17,3.6,3.2,3,'skinA')
    for d in(-1.5,1.5): s.ell(82+d,21.4+b,13.8,0.9,1.3,0.7,'gY')
    for k in range(5): s.limb((82+(k-2)*1.7,12+b,17),(82+(k-2)*2.3+1.6*np.sin(a+k),6.4+b,17),1.0,0.4,'fog2')
    for x in(74.4,89.6): s.box(x-0.6,4,15.6,1.2,28,1.6,'acc',r=0.3)
    s.luce(82,18,34,'#40ffc0','pulsa')
    # scaffali di campioni, lavagna luminosa con l'elica
    s.box(100,0,30,34,34,8,'acc2',r=0.8); 
    for k in range(3):
        s.box(102,3+k*10.4,29,30,8.6,2,'nero',r=0.4)
        for i in range(5): s.cyl(105+i*6,3.4+k*10.4,28,1.7,4.4+((i*7+k*3)%3),('gG','gM','gO','gC','gV')[(i+k*2)%5] if (i+k)%2 else 've',b=0.3)
    s.box(140,2,30,22,33,2,'scu',r=0.8)
    for k in range(9):
        y=6+k*3.2; q=k*0.75+a; s.limb((151+7*np.cos(q),y,28),(151-7*np.cos(q),y,28),0.5,0.5,'azz'); s.ell(151+7*np.cos(q),y,27.4-2*np.sin(q),1.3,1.3,1,'gC'); s.ell(151-7*np.cos(q),y,27.4+2*np.sin(q),1.3,1.3,1,'gM')
    s.luce(151,18,26,'#50d8ff','pulsa'); return s
def alloggi(t):
    s=St(2); guscio(s,'muro','pav','trave',wp=doghe(9),lampade=(20,)); a=2*np.pi*t
    s.box(4,0,30,11,27,9,'acc',r=0.8,pat=grooves([(0,0)],0.6,-0.4)); s.box(6,20,29.4,3,1,1,'scu'); s.box(11,20,29.4,3,1,1,'scu'); s.box(4,27,30,11,3,9,'leg',r=0.5)
    s.box(19,17,38,17,13,1.6,'nero',r=0.6); s.box(20.4,18.4,37.4,14.2,10.2,1,'gB',pat=dipinto(lambda x,y:[('gY',np.hypot(x-2,y+1)<2.8),('nero',(y<-2.6-1.2*np.sin(x*0.8))),('gW',(np.abs(x+4.5)<0.6)&(np.abs(y-3)<0.6))]))       # poster
    s.ell(27,0.4,16,13,0.6,8,'ros'); s.cyl(22,0,28,3.6,6,'leg'); s.cyl(22,6,28,0.8,5,'acc'); s.m.group().spike(tr(22,10,-28),3.2,1.8,3.6,'gO'); s.luce(22,12,18,'#ffb060','')
    # due letti a castello
    for x in(42,78):
        for q in(0,29): s.box(x+q,0,14,1.7,34,1.7,'acc',r=0.4); s.box(x+q,0,33,1.7,34,1.7,'acc',r=0.4)
        for k,c in((4,'blu'),(20,'ros')):
            s.box(x,k,14,31,2.2,20,'acc2',r=0.5); s.box(x+1.4,k+2,15,28,2.8,18,'cre',r=1.0); s.box(x+10,k+2.4,14.2,19,3.0,19,c if x<60 else ('ver' if k<9 else 'vio'),r=1.0); s.ell(x+5.2,k+5.4,23,3.6,1.7,6,'bia')
        for k in range(6): s.box(x+24,2+k*4.6,12.6,5.4,0.9,1,'acc',r=0.3)
    return s
def bar(t):
    s=St(2); guscio(s,'muro','pav','trave',fp=mattonelle(7,0.16),lampade=(),zocc='leg2'); a=2*np.pi*t; on=int(t*4)
    # scaffale delle bottiglie, retroilluminato
    s.box(12,14,32,58,20,6,'leg2',r=0.8)
    for k in range(2):
        s.box(14,16+k*9,31.4,54,7.6,1.4,'gO',r=0.3,pat=lambda p,n:np.where(np.abs(p[:,0])>22,-0.3,0.0).astype(np.float32))
        for i in range(11): h=4.0+((i*5+k*3)%4)*0.6; c=('ver','ros','oro','azz','vio','cre')[(i*2+k)%6]; s.cyl(17+i*4.9,16.4+k*9,30,1.4,h*0.65,c,b=0.4); s.cyl(17+i*4.9,16.4+k*9+h*0.6,30,0.6,h*0.5,c,b=0.2)
    s.luce(41,24,40,'#ff9a50','')
    s.box(8,0,17,60,10.4,9,'leg',r=0.8,pat=doghe(6,-0.2)); s.box(6,10,15,64,1.8,12,'leg2',r=0.8); s.box(8,1.6,16.4,60,0.9,1,'oro',r=0.3)
    s.cyl(56,11.6,20,2.2,3.0,'acc'); s.cyl(56,14.4,20,0.7,4,'oro'); s.box(53.6,17,19,3,1.2,1.4,'oro'); s.cyl(26,11.6,20,1.3,2.6,'gY'); s.cyl(44,11.6,19,1.3,2.6,'gR')
    for x in(18,38,58): s.cyl(x,0,9,2.6,0.8,'acc'); s.cyl(x,0.6,9,0.7,6.4,'acc'); s.cyl(x,6.6,9,3.2,1.8,'ros',b=0.7)
    # juke-box e insegna al neon
    s.box(82,0,22,17,19,12,'leg',r=2.0); s.m.group().cyl(tr(90.5,19,-28)@rx(90),8.5,6,'leg2',b=0.8); s.m.group().cyl(tr(90.5,19,-21.4)@rx(90),6.6,0.8,('gM','gC','gY','gG')[on],b=0.2); s.disc(90.5,19,20.6,3.6,0.8,'nero'); s.disc(90.5,19,20,1.2,0.6,'gW')
    for i in range(4): s.box(84.4+i*3.3,3,21.2,2,7+2.4*np.sin(a+i*1.7),1,('gR','gO','gY','gC')[(i+on)%4],r=0.3)
    s.luce(90,16,26,('#ff5ac0','#40d8ff','#ffd050','#70ff60')[on],'')
    n='gM' if on%2 else 'gC'; [s.limb((a_[0],a_[1],36),(b_[0],b_[1],36),0.6,0.6,m_) for a_,b_,m_ in(((72.4,30),(79.6,30),n),((72.4,30),(76,25.6),n),((79.6,30),(76,25.6),n),((76,25.6),(76,21),n),((73.6,21),(78.4,21),n),((76,28),(79,33),'gY'))]; s.luce(76,27,14,'#ff70d0' if on%2 else '#50d8ff',''); return s
def infermeria(t):
    s=St(2); guscio(s,'muro','pav','trave',wp=mattonelle(6.5,0.03),lampade=(34,84),fascia=(12,1.4,'gT')); a=2*np.pi*t
    s.box(4,0,30,17,30,8,'bia',r=1.0,pat=grooves([(0,0)],0.6,-0.4)); s.box(9.4,18,29,6,2,1,'ros',r=0.2); s.box(11.4,16,29,2,6,1,'ros',r=0.2)
    for i in range(3): s.cyl(7+i*4,30,33,1.3,3.2,('gC','ros','ver')[i])
    for x,c in((32,'azz'),(70,'ver')):
        s.box(x,3,14,34,2.4,18,'acc',r=0.6); [s.cyl(x+q,0,16,1.2,3.4,'scu') for q in(3,31)]; s.box(x+1,5.2,15,32,2.8,16,'bia',r=1.0); s.box(x+12,5.6,14.4,21,2.8,17,c,r=1.0); s.ell(x+6,8.4,23,4,1.8,6,'bia'); s.box(x-0.4,3,14,1.6,12,18,'acc',r=0.6)
        schermo(s,x+16,19,34,15,11,'gG' if x<60 else 'gC',ecg(t+x*0.013))
        s.cyl(x+4,8,33,0.7,24,'acc'); s.ell(x+6,27,31.6,1.8,3.2,1.2,'gC' if x<60 else 'gR'); s.limb((x+6,24,31),(x+8,12,28),0.4,0.4,'cre'); s.luce(x+23,24,18,'#60ff90' if x<60 else '#50d0ff','')
    return s
def officina(t):
    s=St(3); guscio(s,'muro','pav','trave',lampade=(44,128),fascia=(28,2.4,'oro')); a=2*np.pi*t
    # pannello degli attrezzi e banco
    s.box(6,14,37,40,18,2,'leg2',r=0.6)
    for i in range(6):
        x=10+i*6.4; s.box(x,17,35.6,1.4,11-(i%3)*2,1.4,'acc',r=0.4); s.box(x-1,26-(i%3)*2,35.4,3.4,2.4,1.6,('acc','ros','acc','oro','acc','blu')[i],r=0.6)
    s.box(4,0,18,46,8,13,'acc2',r=0.8,pat=pannelli(11.5,8,-0.2)); s.box(3,7.6,16.6,48,1.8,15,'leg',r=0.6); s.box(33,9.2,20,9,3.4,5,'blu',r=0.7); s.box(37,12,20.6,1.8,3.6,3.4,'acc'); s.box(41,12,20.6,1.8,3.6,3.4,'acc')
    s.box(9,9.2,22,8,4.4,5,'ros',r=0.6); s.box(11.4,13.2,23.4,3.2,1.2,2,'nero')
    # il braccio del Robot appeso alla gru
    s.box(54,33,20,62,2.6,3,'oro',r=0.5,pat=hz(3)); s.box(78+4*np.sin(a),30,18.6,9,4,6,'acc2',r=0.8); cx=82.5+4*np.sin(a); s.limb((cx,30,21),(cx,24.4,21),0.7,0.7,'acc')
    s.box(cx-7,14,15,14,11,12,'na',r=2.4); s.box(cx-8,11.6,14,16,3.0,14,'cre',r=0.8); s.box(cx-5,3.8,15.6,10,8.4,11,'acc',r=2.0,pat=grooves([(0,-2.2),(0,0.6),(0,3.2)],0.5,-0.3)); s.box(cx-4.4,16,14,8.8,6,1.4,'ros',r=0.8)
    s.box(64,0,12,37,2.6,20,'scu',r=0.8,pat=hz(3))
    for k in range(6): q=k*1.05+a*1.0; s.ell(cx-8-2.6*((k*0.37+t)%1)*3,8+4*((k*0.37+t)%1)*np.sin(q),12,0.8,0.8,0.6,'gY')
    s.ell(cx-7,8.6,12.4,1.8,1.8,1,'gW'); s.luce(cx-7,8.6,26,'#a8e0ff','scintille')
    # tornio e trapano
    s.box(110,0,17,50,7,14,'ver',r=1.0,pat=pannelli(16.6,8,-0.18)); s.box(112,7,20,12,11,9,'ver',r=1.2); s.disc(126,13,23,4.6,3,'acc',pat=lambda p,n:np.where(np.abs(((np.arctan2(p[:,2],p[:,0])+a*2)%(2*np.pi/3))-1)<0.25,-0.35,0.0).astype(np.float32)); s.hcyl(127,13,24,1.9,18,'ram'); s.box(145,7,20,8,9,8,'acc2',r=0.8)
    s.box(117,11,19.4,3,2,1,'gG'); s.box(121,11,19.4,2,2,1,'gR'); s.box(154,0,30,10,30,8,'acc2',r=0.8); s.box(152,19,22,12,9,9,'ara',r=1.0); s.cyl(158,12,26,1.0,7,'acc'); return s
def accumulatore(t,carica=2):
    s=St(1); guscio(s,'muro','pav','trave')
    for i,x in enumerate((15,41)):
        s.cyl(x,0,22,10.6,3.4,'scu',b=0.8); s.cyl(x,3,22,9.2,25,'nero',b=0.5); s.cyl(x,27.6,22,10,3,'acc',b=0.7); s.cyl(x,30,22,3.6,3.6,'ram'); s.ell(x,34,22,2.6,2.2,2.6,'gC' if carica else 'acc')
        for k in range(4): s.m.group().torus(tr(x,6.6+k*5.6,-22),9.0,1.5,('gY' if (k<carica and not(k==carica-1 and t>0.6)) else 'scu')); 
        for d in(-9.6,9.6): s.box(x+d-0.9,3,20,1.8,25,2.4,'oro' if i==0 else 'ros',r=0.5)
    s.limb((15,34,22),(41,34,22),0.8,0.8,'nero'); s.box(24.6,10,30,7,11,3,'acc2',r=0.6); s.box(26,14,29,4.2,5,1,'gY' if carica>1 else 'gR',pat=dipinto(lambda x,y:[('nero',np.abs(x+y*0.55*np.sign(0.2-y))>0.9)])); s.luce(28,16,30,'#ffd860','pulsa' if carica else ''); return s
def deposito(t):
    s=St(2); guscio(s,'muro','pav','trave',lampade=(26,),fascia=(27,3,'oro')); a=2*np.pi*t
    # vasca di raffreddamento
    s.box(4,0,12,46,12,22,'acc2',r=1.2,pat=righe('oro',0,99,0)); s.box(4,9.6,11.4,46,2.6,23,'oro',r=0.6,pat=hz(3)); s.box(7,11.4,14,40,1.2,18,'gG',r=0.2,pat=lambda p,n:(0.0*p[:,0]-0.25*(np.sin(p[:,0]*0.7+a)+np.sin(p[:,2]*0.8-a)>0.6)).astype(np.float32))
    for i in range(4): s.cyl(13+i*9.4,8,24,2.0,7+1.0*np.sin(a+i),'acc',b=0.5); s.cyl(13+i*9.4,14.6+1.0*np.sin(a+i),24,2.0,1.2,'gG')
    for k in range(4): q=(t+k*0.25)%1; s.ell(12+k*10,12.6+q*5,14,1.0*(1-q)+0.3,1.0*(1-q)+0.3,0.6,'gG')
    s.luce(27,14,38,'#70ff40','pulsa')
    # bidoni col trifoglio
    trif=dipinto(lambda x,y:[('nero',(np.hypot(x,y)<1.0)|((np.hypot(x,y)>1.7)&(np.hypot(x,y)<4.0)&(((np.arctan2(y,x)+np.pi/2+np.pi/6)%(2*np.pi/3))<np.pi/3)))])
    for x,y,z in((62,0,20),(76,0,22),(90,0,20),(103,0,23),(69,13,22),(83,13,22),(97,13,23)): s.cyl(x,y,z,6.2,12.4,'oro',b=0.7,pat=righe('scu',1,99,0)); s.m.group().torus(tr(x,y+4,-z),6.2,0.5,'scu'); s.m.group().torus(tr(x,y+8.6,-z),6.2,0.5,'scu')
    for x,y,z in((76,6.2,15.4),(69,19.2,15.4),(97,19.2,16.4)): s.m.group().box(tr(x,y,-z),4.2,4.2,0.4,'oro',r=0.2,pat=trif)
    s.box(56,31,24,52,2.4,3,'acc',r=0.5); s.limb((84,31,25),(84,28.6,25),1.4,1.0,'ros'); return s
def serra(t):
    s=St(3); guscio(s,'muro','pav','trave',lampade=(),zocc='ver'); a=2*np.pi*t; r=np.random.default_rng(3)
    def pianta(x,y,z,h,tipo,k):
        w=0.6*np.sin(a+k)
        if tipo==0: 
            for q in range(5): an=(q-2)*0.5; s.limb((x,y,z),(x+h*0.8*np.sin(an)+w,y+h*np.cos(an),z-1),0.9,0.5,'fog' if q%2 else 'fog2')
            s.ell(x+w,y+h+0.6,z-2,1.3,1.3,1,('ros','oro','rosa')[k%3])
        elif tipo==1: s.limb((x,y,z),(x+w*0.5,y+h*0.7,z),0.7,0.5,'fog2'); [s.ell(x+w*0.6+dx,y+h*0.6+dy,z-1,2.2,1.7,1.6,'fog' if dx else 'fog2') for dx,dy in((-2,0),(2,0.6),(0,2.6))]; s.ell(x+1+w,y+h*0.5,z-3.4,1.2,1.3,1,'ros')
        else: [s.ell(x+dx*1.2,y+1.6,z-abs(dx)*0.2,2.4,2.0,2.0,('fog','fog2','ver')[(k+i)%3]) for i,dx in enumerate((-2,0,2))]
    for x0 in(6,66):                                         # scaffali idroponici con luci viola
        for q in(0,46): s.box(x0+q,0,26,2,35,10,'bia',r=0.4)
        for k in range(2):
            y=1.4+k*17; s.box(x0,y,24,48,3.4,12,'bia',r=0.8); s.box(x0+2,y+2.8,25,44,1,10,'leg2',r=0.2); s.box(x0+3,y+15.2,27,42,1.2,6,'gV' if k else 'gM',r=0.3)
            for i in range(5): pianta(x0+7+i*8.6,y+3.4,28,7.0+r.random()*2.0,(k+int(x0>30)*2+(i%2 if k else 0))%3,i+k*3)
            s.luce(x0+24,y+10,28,'#c060ff' if k else '#ff60c0','')
    # l'albero nella vasca, con la pioggia di gocce
    s.cyl(143,0,22,16,7,'acc2',b=1.2); s.cyl(143,6.4,22,14.4,1,'leg2'); s.limb((143,7,22),(141,17,22),2.4,1.7,'leg2'); s.limb((141,17,22),(148,23,21),1.5,0.8,'leg2'); s.limb((141,17,22),(134,22,22),1.4,0.7,'leg2')
    for x,y,z,q in((133,24,22,6),(149,25,20,6.4),(141,28,24,7.4),(141,24,15,5.4),(126,20,24,3.6),(156,21,24,3.6)): s.ell(x+0.5*np.sin(a+x),y,z,q,q*0.72,q*0.8,'fog' if z<22 else 'fog2',pat=lambda p,n:(0.22*np.sin(p[:,0]*2.3)*np.sin(p[:,1]*2.6+1)).astype(np.float32))
    for x,y in((131,21),(147,22),(140,26),(152,25)): s.ell(x,y,13.4,1.5,1.6,1.2,'ara')
    for k in range(6): q=(t+k*0.17)%1; s.ell(124+k*7.4,33-q*24,17,0.5,1.3,0.5,'gC')
    s.hcyl(120,34,20,1.0,46,'azz'); s.luce(142,24,36,'#b0ffb0',''); return s
def stabilizzatore(t):
    s=St(1); guscio(s,'muro','pav','trave'); a=360*t
    s.cyl(28,0,22,15,3,'scu',b=0.8); s.cyl(28,2.8,22,12,2.4,'acc',b=0.6,pat=None); s.cyl(28,33,22,12,4,'acc2',b=0.8)
    for x in(8,48): s.m.group().spike(tr(x,0,-24),3.2,1.6,20,'acc2'); s.ell(x,21,24,2.4,2.4,2.4,'gV')
    s.ell(28,19,22,4.4,4.4,4.4,'gV'); s.ell(28,19,17.4,2.2,2.2,1,'gW')
    for R,r_,an,ax in((12.6,1.2,a,20),(9.6,1.1,-a+40,70),(7.0,0.9,a+90,115)): s.m.group().torus(tr(28,19,-22)@rz(ax)@rx(an if R!=9.6 else an)@rx(70),R,r_,'bia' if R>12 else ('oro' if R>9 else 'azz'))
    for k in range(4): q=2*np.pi*(t+k/4); s.ell(28+15*np.cos(q),19+9*np.sin(q*1.0),22+8*np.sin(q),0.9,0.9,0.9,'gC')
    s.luce(28,19,36,'#a060ff','pulsa'); return s
def biblioteca(t):
    s=St(2); guscio(s,'muro','pav','trave',wp=doghe(8),fp=doghe(7,-0.12),zocc='leg2'); a=2*np.pi*t; r=np.random.default_rng(8)
    for x0,w in((3,38),(72,36)):
        s.box(x0,0,29,w,35,9,'leg2',r=0.8)
        for k in range(4):
            y=2+k*8.2; s.box(x0+1.6,y,28.4,w-3.2,7.2,2,'nero',r=0.3); x=x0+2.4
            while x<x0+w-4.4: q=r.choice([1.6,2.0,2.4,2.8]); h=r.uniform(4.6,6.6); s.box(x,y,27.4,q,h,3,('ros','blu','ver','cre','ara','vio','oro','leg')[r.integers(0,8)],r=0.3,pat=righe('oro',1,99,0)); x+=q+0.15
    s.ell(56,0.4,16,17,0.6,9,'ros'); s.box(46.6,14,37.6,20,16,1.6,'oro',r=0.6); s.box(48.2,15.6,36.8,16.8,12.8,1,'gB',pat=dipinto(lambda x,y:[('fog2',(y<-1.5+2*np.sin(x*0.6))),('gW',(np.hypot(x-4,y-3)<1.7)),('bia',(y<3.4-np.abs(x+3)*1.1)&(y>0.4))]))
    # poltrone e lampada
    for x,d in((38,1),(66,-1)):
        s.box(x-5,0.6,17,10,6,9,'ver',r=1.8); s.box(x-5 if d>0 else x+2,4,18,3.4,10,9,'ver',r=1.5); s.box(x-5,5,15.6,10,2.8,2.6,'ver',r=1.1)
    s.cyl(52,0,26,3.4,1,'oro'); s.cyl(52,1,26,0.7,19,'oro'); s.m.group().spike(tr(52,18.4,-26),4.6,2.2,5.6,'gO'); s.luce(52,19,36,'#ffc070',''); s.cyl(52,0,14,4.4,5.4,'leg',b=0.6); s.box(49.6,5.6,12.6,5,1.2,3.6,'blu',r=0.3)
    s.cyl(101,0,18,3.2,2,'leg2'); s.cyl(101,1.6,18,0.8,4,'oro'); s.ell(101,10.6,18,5.2,5.2,5.2,'blu',pat=lambda p,n:(np.zeros(len(p),np.float32),[('fog',np.sin(np.arctan2(p[:,0],p[:,2])*3+a+1.4*np.sin(p[:,1]*0.7))>0.35)])); s.tor(101,10.6,18,6.2,0.5,'oro',rot=rx(90)@rz(0)); return s
def giochi(t):
    s=St(3); guscio(s,'muro','pav','trave',fp=mattonelle(7,0.22),lampade=()); a=2*np.pi*t; on=int(t*4)
    for i,(x,c,g) in enumerate(((5,'ros','gC'),(27,'blu','gY'),(49,'vio','gG'))):       # cabinati
        s.box(x,0,24,18,30,13,c,r=1.2); s.box(x+1,29,22,16,5.2,4,'nero',r=0.8); s.box(x+2.2,30.2,21.4,13.6,2.8,1,('gM','gC','gO')[(i+on)%3],r=0.4)
        s.box(x+1.6,14.6,23,14.8,13,2,'nero',r=0.6)
        fn=[lambda X,Y:[('nero',~((np.abs(X-4*np.sin(a))<1.6)&(Y<-3.4)|((Y>0)&((X+20+2*np.sin(a))%4<2.2)&((Y+20)%3<1.6))|((np.abs(X-1)<0.6)&(np.abs(Y-(-3+6*t))<1.0))))],lambda X,Y:[('nero',~((np.abs(np.hypot(X-3*np.cos(a),Y-2*np.sin(a)))<2.2)|(Y<-4.4)))],lambda X,Y:[('nero',~(((np.floor((X+20)/2.4)*7+np.floor((Y+20)/2.4)*3)%5<2)&(Y<-1.5+0*X)|((np.abs(X)<2.4)&(np.abs(Y-(4-6*t))<1.2))))]][i]
        s.box(x+2.8,15.8,22,12.4,10.6,1,g,r=0.2,pat=dipinto(fn)); s.box(x,10.6,18,18,2.6,7,c,r=0.8); s.cyl(x+5,13,20,0.6,2.6,'acc'); s.ell(x+5,15.6,20,1.4,1.4,1.4,'gR'); s.box(x+10,13,19.4,1.8,0.9,1.8,'gY'); s.box(x+13,13,19.4,1.8,0.9,1.8,'gC'); s.luce(x+9,20,20,('#50e0ff','#ffd850','#70ff60')[i],'schermo')
    # biliardo
    s.box(78,7.4,9,44,3.6,21,'leg2',r=1.0); s.box(80.4,10.6,11,39.2,1.0,17,'fog2',r=0.3); [s.cyl(x,0,z,1.6,8,'leg2') for x in(81,119) for z in(11,27)]
    for x,z,c in((90,18,'bia'),(104,15,'ros'),(108,20,'oro'),(111,16,'blu'),(99,23,'nero')): s.ell(x,12.2,z,1.3,1.3,1.3,c)
    s.box(84,28,20,32,2.0,6,'ver',r=0.7); s.box(85,27.2,20.6,30,1,4.8,'gW',r=0.3); s.luce(100,18,34,'#fff0c0','')
    # schermo gigante e divano
    schermo(s,126,14,36,37,20,'gB',lambda X,Y:[('gO',np.hypot(X+6,Y+1)<4.4),('gR',(np.abs(X-7-1.5*np.sin(a))<2.8)&(Y>-7)&(Y<4)),('gY',(np.abs(X-7-1.5*np.sin(a))<1.6)&(np.abs(Y-5.4)<1.4)),('nero',Y<-6.6),('gW',(np.abs(Y-(X+6)*0.12)<0.7)&(X>-5)&(X<4))]); s.luce(144,22,36,'#70a0ff','schermo')
    s.box(128,0.6,12,34,5.4,9,'ros',r=1.8); s.box(128,4,18,34,8,4,'ros',r=1.6,pat=doghe(11,-0.3)); s.box(126.4,1,11.4,4,8,11,'ros',r=1.4); s.box(159.6,1,11.4,4,8,11,'ros',r=1.4); return s
def zen(t):
    s=St(4); guscio(s,'muro','pav','trave',wp=doghe(28,-0.22),fp=lambda p,n:(0.10*np.sin((p[:,2]*1.0+2.2*np.sin(p[:,0]*0.06))*2.1)).astype(np.float32),zocc='leg2'); a=2*np.pi*t
    # pareti di carta illuminate e luna dipinta
    for i in range(8): s.box(3+i*27.6,4,38.6,24.6,29,1.2,'carta',r=0.3,pat=lambda p,n:np.where((np.abs((p[:,0]+40)%8.2)<0.9)|(np.abs((p[:,1]+40)%9.7)<0.9),-0.30,0.0).astype(np.float32))
    s.disc(71.4,24,37,8.4,0.8,'gW'); s.luce(71,24,46,'#ffe8b0','')
    # laghetto col ponte e il torii
    s.ell(150,0.3,14,32,0.7,11,'pie'); s.ell(150,0.8,14,29,0.6,9,'gB',pat=lambda p,n:(np.where(np.sin(p[:,0]*0.5+a)+np.sin(p[:,2]*1.4-a)>1.1,0.4,-0.35)).astype(np.float32))
    for k in range(2): q=a+k*np.pi; s.ell(150+16*np.cos(q),1.6,14+4*np.sin(q),2.6,0.6,1.1,'gO' if k else 'gR')
    P=[(128+i*5.5,2+7*np.sin(np.pi*i/8),18) for i in range(9)]; [s.limb(P[i],P[i+1],1.6,1.6,'ros') for i in range(8)]; [s.limb((p[0],p[1]+1,16),(p[0],p[1]+6,16),0.7,0.7,'ros') for p in P[::2]]; Q=[(p[0],p[1]+6,16) for p in P]; [s.limb(Q[i],Q[i+1],0.8,0.8,'ros') for i in range(8)]
    for x in(188,208): s.cyl(x,0,26,1.8,27,'ros')
    s.box(181,26,24.4,34,3,4,'ros',r=0.8,pat=None); s.box(179,29,24,38,2,5,'nero',r=0.7); s.box(185,21,25,26,2,2.4,'ros',r=0.5)
    # ciliegio, rocce, lanterna, bambù
    s.limb((30,0,24),(27,11,24),2.8,2.0,'leg2'); s.limb((27,11,24),(36,20,22),1.8,0.9,'leg2'); s.limb((27,11,24),(18,19,24),1.6,0.8,'leg2')
    for x,y,z,q in((16,22,24,7),(28,26,25,8.4),(39,23,21,7),(27,20,16,5),(44,18,24,4),(9,17,25,4)): s.ell(x+0.5*np.sin(a+x),y,z,q,q*0.68,q*0.8,'rosa',pat=lambda p,n:(0.24*np.sin(p[:,0]*2.1)*np.sin(p[:,1]*2.5+1)).astype(np.float32))
    for k in range(6): q=(t+k*0.17)%1; s.ell(12+k*7+4*np.sin(q*5+k),18-q*17,13,0.9,0.7,0.6,'rosa')
    for x,z,q in((64,18,5),(71,14,3.4),(59,12,2.4),(112,20,4.6),(118,15,3)): s.ell(x,q*0.45,z,q,q*0.8,q*0.8,'pie')
    s.cyl(92,0,22,3.2,2,'pie'); s.cyl(92,2,22,1.4,9,'pie'); s.box(88.4,10.6,18.6,7.2,5.6,7,'pie',r=0.6); s.box(89.8,11.8,18,4.4,3.4,1,'gO',r=0.3); s.m.group().spike(tr(92,16,-22),6.2,0.8,4,'pie'); s.luce(92,13,26,'#ffb050','fiamma')
    for i,x in enumerate((168,173,177,219)): s.cyl(x,0,32,1.1,34,'fog2',b=0.3,pat=lambda p,n:np.where(((p[:,1]+60)%7)<0.9,-0.4,0.0).astype(np.float32)); [s.limb((x,y,31),(x+d*5+0.5*np.sin(a+y),y+1.6,30),0.9,0.3,'fog') for y,d in((16+i*2,1),(23+i,-1),(29,1))]
    return s
def radar(t):
    s=St(2); guscio(s,'muro','pav','trave',lampade=()); a=-2*np.pi*t
    def sw(x,y):
        q=np.hypot(x,y); an=(np.arctan2(y,x)-a)%(2*np.pi); b=(np.hypot(x-5,y-4)<1.3)|(np.hypot(x+6,y-2)<1.1)|(np.hypot(x-1,y+7)<1.1)
        return [('scuV',an>0.9),('gT',(an<0.28)|(np.abs(q-5)<0.45)|(np.abs(q-10)<0.45)|(np.abs(x)<0.4)|(np.abs(y)<0.4)),('gR',b)]
    s.disc(60,20,37,15.6,2.4,'acc',b=0.8); s.m.group().box(tr(60,20,-35.4),13.4,13.4,0.4,'gG',r=0.1,pat=dipinto(lambda x,y:[('acc',np.hypot(x,y)>13.2)]+[(m_,k&(np.hypot(x,y)<=13.2)) for m_,k in sw(x,y)])); s.luce(60,20,40,'#40ffb0','pulsa')
    schermo(s,5,16,35,24,14,'gB',lambda x,y:[('fog',(np.sin(x*0.8+1)+np.sin(y*1.1+x*0.3)>0.5)),('gR',(np.hypot(x-3,y-1)<1.2+0.8*np.sin(-a)))]); schermo(s,84,18,35,22,12,'gT',onda(t,a=3.0))
    for x,c in((6,'gC'),(88,'gO')): console(s,x,14,18,'acc2',c,t)
    s.box(34,0,16,44,6.4,8,'acc2',r=1.0,pat=pannelli(11,8)); s.box(34,6,15,44,1.6,10,'scu',r=0.5); [s.box(37+i*5.2,7.4,17,2.6,0.8,2,('gR','gY','gC','gG')[(i+int(t*8))%4],r=0.2) for i in range(8)]; return s
def fonderia(t):
    s=St(3); guscio(s,'muro','pav','trave',wp=pannelli(14,7,-0.2),lampade=(96,)); a=2*np.pi*t
    # l'altoforno
    s.box(108,0,12,52,8,25,'scu',r=1.5); s.box(112,6,14,44,27,22,'mat',r=2.0,pat=pannelli(9,5,-0.3)); s.box(122,32,18,24,6,14,'acc2',r=1.0); s.box(121,9,12.6,26,14,3,'scu',r=1.4); s.box(123,10.6,11.8,22,11,1.4,'gO',r=0.6,pat=lambda p,n:(np.zeros(len(p),np.float32),[('gW',p[:,1]<-1.5+2.4*np.sin(p[:,0]*0.7+a)+1.2*np.sin(p[:,0]*1.6-a*2)),('gR',p[:,1]>2.6+1.4*np.sin(p[:,0]*0.6-a))]))
    [s.box(121+i*6.2,9,11,1.6,14,1.4,'nero',r=0.4) for i in range(5)]; s.luce(134,15,52,'#ff8030','fiamma')
    # crogiolo che cola nello stampo
    s.box(36,33,20,66,2.6,3,'oro',r=0.5,pat=hz(3)); s.limb((66,33,21),(66,28,21),0.8,0.8,'acc'); M_=tr(66,22,-21)@rz(-16); s.m.group().cyl(M_,7.6,6.4,'acc2',b=1.0); s.m.group().torus(M_@tr(0,6,0),7.4,1.0,'scu'); s.m.group().cyl(M_@tr(0,6.2,0),6.4,0.5,'gO',b=0.1)
    s.limb((74.6,25,20),(76.4,21,20),1.2,1.1,'gY'); s.limb((76.4,21,20),(77,7,20),1.1,1.0+0.4*np.sin(a),'gO'); s.box(66,0,13,26,6,15,'scu',r=1.0); s.box(68.4,5.6,15,21,0.9,11,'gO',r=0.2,pat=lambda p,n:(np.zeros(len(p),np.float32),[('gW',np.hypot(p[:,0],p[:,2])<3+np.sin(a)),('gR',np.abs(p[:,0])>8.4)])); s.luce(77,10,34,'#ff9a40','fiamma')
    for k in range(5): q=(t+k*0.2)%1; s.ell(77+(k-2)*5*q,7+13*q*(1-q)*2.2,12,0.8,0.8,0.6,'gY')
    # incudine e lingotti
    s.box(16,0,18,9,5,9,'leg2',r=0.8); s.box(13,5,18.6,15,4,7,'acc2',r=0.9); s.m.group().spike(tr(13,7,-22)@rz(90),1.9,0.6,5,'acc2'); s.box(17,8.8,20,8,1.2,4,'gO',r=0.3); s.luce(20,9,16,'#ff8030','')
    for i,(x,y) in enumerate(((34,0),(44,0),(54,0),(39,4.2),(49,4.2),(44,8.4))): s.box(x,y,26,9,3.8,8,'acc' if i%2 else 'ram',r=0.6,tx=0.86)
    s.cyl(6,0,30,4.4,15,'azz',b=1.6); s.cyl(6,15,30,1.4,2.4,'oro'); return s
def hangar(t,tipo='titano',robot=False):
    s=St(2,3); W,H=s.W,s.H; a=2*np.pi*t
    s.box(-4,-3,DEP,W+8,H+20,4,'muro',r=0.1,pat=pannelli(28,26,-0.16)); s.box(-4,-6,-1,W+8,6,DEP+1,'pav',r=0.1,pat=hz(6) and mattonelle(12)); s.box(-4,-6,-2.4,W+8,5.2,1.6,'scu',r=0.3)
    s.box(30,-0.6,4,56,1.4,34,'scu',r=0.4); s.box(28,-0.4,2.4,60,1.6,3,'oro',r=0.4,pat=hz(3))
    for x in(-2.4,W-0.6): s.box(x,-4,-3,3.0,H+4,DEP+3,'scu',r=0.4)
    s.box(-4,(s.top+0.4)/C14,-3,W+8,TRAVE+2,9,'trave',r=0.8); s.box(-4,(s.top+0.4)/C14-0.8,-2.4,W+8,1.3,8,'scu',r=0.3)
    # montanti e bracci che reggono il Robot
    for x in(22,90): s.box(x,0,30,5,H-12,6,'acc2',r=0.6,pat=grooves([(1,k*10) for k in range(-8,9)],0.9,-0.4)); [s.box(x+1.4,14+k*24,29.2,2.2,3.4,1,('gR','gO')[(k+int(t*4))%2],r=0.4) for k in range(5)]
    for y in(46,98): s.box(24,y,28,20,4,5,'oro',r=0.8,pat=hz(3)); s.box(72,y,28,20,4,5,'oro',r=0.8,pat=hz(3))
    # passerelle a sinistra e a destra, all'altezza dei piani
    for y in(CH,2*CH):
        yy=(y-DEP*0.30*S14)/C14-3; s.box(-2,yy,8,27,2.4,14,'acc',r=0.4,pat=grooves([(0,k*5) for k in range(-3,4)],0.5,-0.25)); s.box(-2,yy+0.2,7,27,1.6,1.2,'oro',r=0.3,pat=hz(2.6)); [s.box(x,yy+2,20.6,0.9,8,0.9,'acc') for x in(3,11,19)]; s.box(-2,yy+9,20.6,25,1,1,'acc'); s.box(3,yy-2.0,12,8,1.6,4,'gW',r=0.4); s.luce(7,yy-4,30,'#ffe0a8','')
        s.box(96,yy,14,20,2.4,14,'acc',r=0.4); s.box(96,yy+0.2,13,20,1.6,1.2,'oro',r=0.3,pat=hz(2.6))
    [s.box(94,4+k*5.4,20,1.2 if k%1 else 8,1.0,1.2,'acc',r=0.3) for k in range(18)]; s.box(93.4,0,20,1.4,104,1.4,'acc',r=0.3); s.box(102,0,20,1.4,104,1.4,'acc',r=0.3)
    s.box(98,0,10,14,8,9,'ros',r=1.0); s.box(99,8,11,12,4,7,'ros',r=1.0); s.box(4,0,24,14,10,9,'acc2',r=1.0,pat=pannelli(7,5)); schermo(s,5,11,28,12,8,'gC',onda(t))
    for x in(38,74): s.box(x-7,(s.top)/C14-3.4,8,14,2.2,8,'gW',r=0.6); s.luce(x,s.top-4,44,'#fff0d0','lampada')
    return s
def guardiola(t):
    """i monitor che guardano i corridoi, la rastrelliera, gli armadietti coi baschi e lo scudo"""
    s=St(2); guscio(s,'muro','pav','trave',wp=pannelli(16,11),lampade=(96,),fascia=(3.4,1.2,'oro')); a=2*np.pi*t
    # la parete dei monitor: sei corridoi, in uno passa una ronda
    s.box(28,8.4,33,52,22.6,4,'scu',r=1.0); k=0
    for y in(20.2,10.0):
        for x in(29.6,46.4,63.2):
            q=k; d=((t+q*0.17)%1)*18-9
            def vista(px,py,q=q,d=d): return [('gT' if q%2 else 'gC',(np.abs(py+3.2)<0.5)|(np.abs(py-2.8)<0.4)|((np.abs(px-5)<0.4)&(py>-3))),('gW',(q in(1,3))&(np.abs(px-d)<0.9)&(py<0.6)&(py>-3.0)),('gR',(q==4)&(np.hypot(px+5.4,py-2.2)<0.9)&(np.sin(a)>0))]
            schermo(s,x,y,31.4,15.2,9.4,'scuV',vista,d=1.8); k+=1
    s.luce(54,24,40,'#58e8d0','pulsa')
    # la scrivania con i comandi e la radio
    s.box(29,0,17,50,7.4,10,'acc2',r=1.0,pat=pannelli(12.5,8)); s.box(28,7.2,16,52,1.7,12,'scu',r=0.5); [s.box(33+i*4.4,8.6,18,2.4,0.9,2.2,('gR','gY','gC','gG','gY')[(i+int(t*8))%5],r=0.2) for i in range(5)]
    s.box(62,8.8,19,9,4.6,5,'nero',r=0.8); s.box(63.4,10,18.4,4.2,1.8,1,'gO',r=0.2); s.limb((70,13,21),(71.6,18,21),0.4,0.3,'acc')
    # la rastrelliera
    s.box(4,9,36,20,22,2,'leg2',r=0.6); s.box(4,12,34.4,20,1.8,2,'acc2',r=0.4); s.box(4,24,34.4,20,1.8,2,'acc2',r=0.4)
    for i in range(4): x=6.6+i*4.8; s.box(x-0.8,10.4,33.6,1.9,7.0,1.8,'leg',r=0.6); s.box(x-0.5,17.0,33.6,1.3,11.6,1.5,'nero',r=0.4); s.box(x-0.9,17.8,33.2,2.1,2.8,1.8,'acc',r=0.4)
    s.box(3,0,24,20,8.6,11,'ver',r=0.6,pat=pannelli(10,9)); s.box(10,4,23.4,6,1.2,1,'oro',r=0.3)
    # gli armadietti, coi baschi sopra, e lo scudo appoggiato
    for i in range(3): x=84+i*8.6; s.box(x,0,29,8,23,10,'blu',r=0.5); s.box(x+1.6,18,28.4,4.8,0.8,1,'scu',r=0.1); s.box(x+1.6,16,28.4,4.8,0.8,1,'scu',r=0.1); s.box(x+5.6,10,28.2,0.9,2.6,0.8,'oro',r=0.2); s.ell(x+4,24.4,32,3.6,1.7,3.0,'ros'); s.ell(x+5.8,24.6,29.2,0.9,0.9,0.5,'oro')
    s.box(97,0.4,19,11,19,2.2,'bia',r=2.4,pat=dipinto(lambda x,y:[('blu',(np.abs(y-3.5)<1.6)|(np.abs(x)<1.1)&(y<2.0)),('ve',(np.abs(y-6.6)<1.2)&(np.abs(x)<3.2))]))
    return s
def addestramento(t):
    """il simulatore di pilotaggio, il poligono col bersaglio, il banco di prova con la lavagna e il sacco"""
    s=St(3); guscio(s,'muro','pav','trave',wp=pannelli(24,13),fp=mattonelle(8,0.16),lampade=(74,),fascia=(3.4,1.2,'ara')); a=2*np.pi*t; r=0.16*np.sin(a)
    # il simulatore: una cabina tonda su tre pistoni, con l'orizzonte che si inclina
    s.box(6,0,10,46,3.0,24,'scu',r=0.9,pat=hz(3)); [s.limb((x,2.4,z),(29+(x-29)*0.55,9+1.2*np.sin(a+k*2),z+1),1.5,1.1,'acc') for k,(x,z) in enumerate(((12,14),(46,14),(29,28)))]
    s.ell(29,22,27,21,15.4,11,'na'); s.box(9.4,12.6,24,39.2,2.2,3,'ara',r=0.8)
    def volo(x,y):
        h=y+1.0-x*r-2.2*np.sin(a); q=np.hypot(x-5*np.cos(a),y-3-1.4*np.sin(2*a)); return [('gB',h>0),('gT',(h<=0)&((np.abs(h)%2.4<0.7)|(np.abs((x*6/(1.6-np.minimum(h,0)))%4)<0.5))),('scuV',(h<=0)&~((np.abs(h)%2.4<0.7)|(np.abs((x*6/(1.6-np.minimum(h,0)))%4)<0.5))),('gR',(np.abs(q-2.6)<0.6)),('gY',(np.abs(x)<0.4)&(np.abs(y)<2)|(np.abs(y)<0.4)&(np.abs(x)<2))]
    s.box(12.6,14.6,15.4,32.8,15,3,'nero',r=3.0); s.box(14.4,16,14.8,29.2,12.2,1,'gB',r=1.6,pat=dipinto(volo)); s.luce(29,22,34,'#70a8ff','schermo')
    s.box(20,3,9,18,6.4,6,'acc2',r=1.2); s.box(19,9,8.4,20,1.6,6,'scu',r=0.5); [s.box(21+i*4.2,10.2,9.4,2.2,0.9,2,('gR','gY','gG','gC')[(i+int(t*4))%4],r=0.2) for i in range(4)]
    # il poligono: la corsia in fondo con i bersagli che scorrono, il banco, e il bersaglio grande
    s.box(58,10,37,46,20,2,'nero',r=0.8); s.box(59.4,11.4,36.4,43.2,17.2,1,'scu',r=0.3,pat=righe('scuV',0,7.2,0.7))
    for k in range(3):
        x=64+((k*0.333+t)%1)*34; c=('ros','bia','ara')[k]; s.limb((x,28,35),(x,24,35),0.4,0.4,'acc'); s.disc(x,20,35,4.4,1,'bia'); s.disc(x,20,34.2,3.0,1,'ros'); s.disc(x,20,33.4,1.4,1,'bia')
    s.box(57,29.4,34,48,1.8,3,'ara',r=0.4,pat=hz(3)); s.box(62,0,31,34,7.6,6,'acc2',r=0.7,pat=pannelli(11.3,8)); s.box(61,7.4,30,36,1.4,8,'scu',r=0.4); s.box(67,8.6,31,6,1.2,3,'nero',r=0.4); s.box(84,8.6,31,5,2.6,3,'ver',r=0.4)
    s.cyl(105,0,18,3.2,1.4,'scu'); s.limb((105,1,18),(105,12,18),0.8,0.8,'acc'); colpo=np.exp(-((t%0.5)*8)); s.disc(105,18+0.6*colpo,18,6.6,1.6,'bia',b=0.5); s.disc(105,18+0.6*colpo,16.8,4.6,1.2,'ros'); s.disc(105,18+0.6*colpo,15.8,2.6,1.2,'bia'); s.disc(105,18+0.6*colpo,14.8,1.1,1.2,'gY')
    # la lavagna con lo schema, il banco di prova col motore smontato, il sacco
    def schema(x,y): q=np.hypot(x+8,y); return [('gW',(np.abs(q-3.8)<0.45)|(np.abs(q-1.4)<0.4)|(np.abs(y)<0.4)&(x>-4)&(x<2)|(np.abs(np.abs(x-6)-3.6)<0.4)&(np.abs(y)<3.6)|(np.abs(np.abs(y)-3.4)<0.4)&(np.abs(x-6)<3.8)),('gY',(np.abs(y-0.8*np.sin(x*1.6+a*2))<0.5)&(np.abs(x-6)<2.8))]
    s.box(114,16,36,30,15,2,'leg',r=0.6); s.box(115.4,17.4,35.4,27.2,12.2,1,'fog2',r=0.2,pat=dipinto(schema)); s.box(116,15,34.6,26,1,2,'leg2',r=0.3); s.box(120,15.8,34.6,3,0.8,1,'bia',r=0.2)
    s.box(112,0,22,32,7.4,10,'leg2',r=0.7,pat=pannelli(10.6,8)); s.box(111,7.2,21,34,1.6,12,'leg',r=0.5); s.box(116,8.8,24,12,5.6,6,'acc',r=1.2,pat=grooves([(0,-1.4),(0,0.6)],0.4,-0.3)); s.hcyl(128,11.4,27,1.9,6,'ram'); s.disc(122,11.6,23.4,2.2,1,'oro',pat=lambda p,n:np.where(np.abs(((np.arctan2(p[:,2],p[:,0])+a)%(2*np.pi/3))-1)<0.3,-0.4,0.0).astype(np.float32)); s.box(136,8.8,24,6,3.6,5,'ros',r=0.6)
    dx=2.4*np.sin(a); s.limb((154,38,20),(154+dx*0.4,30,20),0.4,0.4,'acc'); s.limb((154+dx*0.45,27,20),(154+dx,13,20),4.6,4.9,'ros'); s.limb((154+dx*0.62,21.6,20),(154+dx*0.72,19.4,20),4.95,4.95,'nero')
    [s.disc(x,1.9+0.1*k,30-k*4,1.9,2,'scu') or s.hcyl(x,1.9,31-k*4,0.6,6,'acc') or s.disc(x+6,1.9,30-k*4,1.9,2,'scu') for k,x in enumerate((148,152))]
    return s
def armeria(t):
    """la rastrelliera con le quattro armi del Robot, la pressa che batte il pezzo rovente, il banco con la trivella che gira"""
    s=St(3); guscio(s,'muro','pav','trave',wp=pannelli(28,13),fp=mattonelle(9,0.14),lampade=(58,122),fascia=(3.4,1.2,'ros')); a=2*np.pi*t
    # la rastrelliera: arpione, lanciafiamme, raggio gelante, ognuno nel suo riquadro illuminato
    s.box(4,3,36.6,52,33,2.4,'scu',r=0.8); s.box(5.6,4.6,35.6,48.8,29.8,1,'nero',r=0.4,pat=righe('scuV',1,8.6,0.6)); [s.box(4.6,y,33,50.8,1.2,3.4,'acc2',r=0.3) for y in(2.4,10.8,19.4)]
    s.hcyl(8,24.4,33,1.4,30,'acc'); s.m.group().spike(tr(38,24.4,-33)@rz(-90),3.0,0.2,12,'cre'); [s.limb((40,24.4,33),(36,24.4+d*3.2,33),0.9,0.3,'acc') for d in(-1,1)]; s.hcyl(8,24.4,32.4,2.1,6,'ros'); s.tor(12,24.0,31,2.6,0.7,'oro')
    s.hcyl(8,15.6,33,2.9,13,'ros'); s.hcyl(20,15.6,33,1.9,14,'acc'); s.hcyl(33,15.6,33,2.6,5,'nero'); s.limb((14,13.4,32),(18,11.8,32),1.0,0.8,'nero'); s.ell(40.4,15.8+0.3*np.sin(a*2),32.6,2.4+0.4*np.sin(a*3),1.4,1.4,'gO'); s.ell(42.4,16.0,32.6,1.3,0.8,0.9,'gY')
    s.hcyl(8,7.0,33,2.8,16,'na'); [s.tor(26+k*3.4,7.0,33,2.4-k*0.3,0.8,'azz',rot=ry(90)) for k in range(4)]; s.ell(41,7.0,32.6,2.0,2.0,2.0,'gC'); s.luce(41,7,18,'#5ae0ff','luce'); s.luce(41,16,18,'#ff9a3c','luce')
    # la pressa: il maglio scende due volte per giro e fa scintille
    q=(t*2)%1; giu=(1-abs(q-0.5)*2)**3; s.box(63,0,14,38,4.6,20,'acc2',r=0.9,pat=hz(3)); [s.cyl(x,4.6,24,2.6,30,'acc') for x in(68,96)]; s.box(63,33,17,38,5,14,'ros',r=1.0); s.box(77,24-0*giu,20,10,10,8,'acc2',r=0.7); y=17.4-8.0*giu; s.box(79,y+5,21,6,20-y,6,'cre',r=0.8); s.box(73,y,17,18,5.4,14,'scu',r=0.9,pat=grooves([(1,0)],0.6))
    s.box(72,4.6,16,20,2.6,14,'scu',r=0.6); s.box(75,7.0,17.4,14,2.6,8,'gO',r=0.9); s.box(77.4,8.2,16.8,9,1.6,8,'gY',r=0.5); s.luce(82,8,30,'#ff9a3c','fuoco')
    if giu>0.5:
        for k in range(9): an=np.radians(20+k*17.5); d=4+7*((k*0.37+t*3)%1); s.ell(82+d*1.5*np.cos(an),8.4+d*np.sin(an),14.6,0.8,0.8,0.5,'gY')
    # il banco: la trivella sul tornio, le casse di munizioni, lo schema appeso
    def schema(x,y): return [('gT',((np.abs(y)-(7-x)*0.30<0.45)&(np.abs(y)-(7-x)*0.30>-0.45)&(x>-6)&(x<7))|((np.abs(x+6)<0.4)&(np.abs(y)<4.2))|((np.abs(x+9)<3)&(np.abs(np.abs(y)-2.6)<0.4))|((np.abs(x+12)<0.4)&(np.abs(y)<2.8))),('gW',(np.abs(y-0.0)<0.3)&(np.floor(x/1.6)%2==0))]
    s.box(112,17,36.4,34,16,2,'acc2',r=0.6); s.box(113.4,18.4,35.6,31.2,13.2,1,'scuV',r=0.2,pat=dipinto(schema)); s.luce(129,25,24,'#3ce0b0','schermo')
    s.box(108,0,17,42,7.6,14,'leg2',r=0.8,pat=pannelli(14,8,-0.2)); s.box(107,7.2,16,44,1.8,16,'acc2',r=0.5); s.box(110,9,20,7,8,9,'ver',r=1.0); s.hcyl(117,13,24.4,3.8,5,'ros'); s.hcyl(122,13,24.4,4.4,1.6,'oro')
    s.m.group().spike(tr(123.6,13,-24.4)@rz(-90)@ry(t*360*2),4.0,0.3,15,'acc',pat=lambda p,n:np.where((((p[:,1]/4.4)+np.arctan2(p[:,2],p[:,0])/(2*np.pi))%1)<0.34,-0.42,0).astype(np.float32)); s.box(139,9,22,7,5.6,6,'blu',r=0.7); s.box(141,14.4,24,3,1.4,3,'acc',r=0.3)
    [(s.box(153,k*8.2,24-k*0.6,12,7.4,11,('ver','na','ver')[k],r=0.7,pat=grooves([(0,-3),(0,3)],0.5,-0.3)),s.box(156.4,2.4+k*8.2,23-k*0.6,5,2.6,0.8,('oro','bia','ros')[k],r=0.3)) for k in range(3)]; [s.cyl(155.4+k*3.6,24.6,27,1.3,4.6,'oro') or s.ell(155.4+k*3.6,29.4,27,1.3,2.2,1.3,'ros') for k in range(3)]
    return s
def scacchi(p,mat): return lambda q,n:(np.zeros(len(q),np.float32),[(mat,((np.floor((q[:,0]+400)/p)+np.floor((q[:,2]+400)/p))%2)<1)])
def vapore(s,x,y,z,t,k=3,h=9.0,r=1.5):
    """sbuffi che salgono e si allargano, uno dietro l'altro"""
    for i in range(k): q=(t+i/k)%1; s.ell(x+1.6*np.sin(q*5+i*2),y+q*h,z,r*(0.55+0.6*q)*(1-q**4),r*(0.5+0.5*q)*(1-q**4),0.8,'bia')
POSTI_A_TAVOLA=[52+i*13 for i in range(8)]
def mensa(t):
    """la cucina con le pentole che fumano, il banco dei piatti sotto la tenda rossa, gli sgabelli, le lampade e il distributore; il tavolo è a parte (tavolata), perché sta davanti a chi mangia"""
    s=St(3); guscio(s,'muro','pav','trave',wp=lambda p,n:np.where(np.abs((p[:,1]-14.4))<0.5,-0.2,0.0).astype(np.float32),fp=scacchi(8,'ros'),zocc='leg2'); a=2*np.pi*t
    # la boiserie, la cucina in fondo: piastrelle, cappa, fornelli e due pentole
    s.box(44,2,38.6,130,12,1.2,'leg',r=0.2,pat=doghe(6.5,-0.18)); s.box(44,13.6,38,130,1.4,2,'leg2',r=0.4)
    s.box(3,12,38,41,24,1.6,'bia',r=0.2,pat=pannelli(5,4,-0.10)); s.box(4,0,26,40,14,12,'acc2',r=0.6)
    s.cyl(14,14,31,5.6,7.6,'acc',b=0.6); s.cyl(14,21.2,31,5.9,1.0,'acc2'); s.disc(14,18,25.2,1.5,0.8,'oro'); s.cyl(29,14,31,4.3,5.2,'ros',b=0.6); s.cyl(29,19,31,4.6,0.9,'scu'); [s.ell(x,14.5,25.2,1.0+0.25*np.sin(a*3+x),0.9,0.6,'gB') for x in(11,14,17,27,31)]
    vapore(s,14,23,30,t,3,8); vapore(s,29,20.6,30,t+0.4,2,8,1.2)
    [s.cyl(38.4+k*0.01,14+k*1.1,31,2.8,0.8,'bia') for k in range(6)]
    # il banco: cinque vasche col mangiare, la mensolina con le lampade calde, i vassoi
    s.box(3,0,12,40,10.6,9,'cre',r=0.8,pat=righe('ros',1,40,1.8,ph=-3.0-400%40+400)); s.box(2,10.2,11,42,1.6,11,'leg',r=0.6); [s.box(5+k*7.3,11.4,14,6.4,1.6,6,'acc',r=0.4) for k in range(5)]; [s.ell(8.2+k*7.3,12.8,17,2.7,1.3,2.4,c) for k,c in enumerate(('bia','ara','fog','rosa','oro'))]
    s.luce(22,19,28,'#ffb060','luce')
    # la tenda rossa coi segni bianchi, appesa davanti alla cucina: ondeggia piano
    s.hcyl(1.6,37.2,10,0.7,43,'leg2')
    def segno(x,y): return [('bia',(np.hypot(x,y-0.4)<2.6)&(y<0.4)&~((np.hypot(x,y-0.4)<1.5)&(y<-0.2))|(np.abs(y-0.8)<0.5)&(np.abs(x)<3.3))]
    for k in range(4): dx=0.5*np.sin(a+k*0.9); s.box(3.0+k*10.2+dx,29.6+0.3*np.sin(a+k),9.4,9.6,7.4,0.9,'ros',r=0.3,pat=dipinto(segno))
    # il menu sulla lavagna, l'orologio, il manifesto, le lampade sul tavolo
    s.box(47.4,18,37.4,20,16,1.6,'leg2',r=0.5); s.box(48.8,19.4,36.8,17.2,13.2,1,'fog2',r=0.2,pat=dipinto(lambda x,y:[('gW',(np.abs((y+20)%3.0-1.2)<0.45)&(x>-6.6)&(x<1.5+2.6*np.sin(np.floor((y+20)/3.0)*2.3))&(y<3.6)),('gY',(np.abs((y+20)%3.0-1.2)<0.45)&(x>5.0)&(x<7.2)&(y<3.6)),('gR',(np.abs(y-5.0)<0.6)&(np.abs(x)<4.4))])); s.box(52.4,17.4,36.6,8,0.9,1.4,'leg',r=0.3)
    s.disc(89,27,37.4,4.2,1.2,'leg2'); s.disc(89,27,36.6,3.4,0.8,'bia'); s.limb((89,27,36),(89,29.4,36),0.35,0.35,'nero'); s.limb((89,27,36),(90.8,26.2,36),0.35,0.35,'nero')
    s.box(109,18,37.4,13,16,1.2,'nero',r=0.4); s.box(110,19,36.8,11,14,1,'gB',r=0.2,pat=dipinto(lambda x,y:[('gO',np.hypot(x,y-1)<4.4),('gR',np.hypot(x,y-1)<3.2),('nero',(np.abs(x)<1.6)&(y<0.6)|(np.abs(x)<0.9)&(y<3.0)&(y>0)|(np.abs(np.abs(x)-1.9)<0.45)&(y>1.6)&(y<4.2)|(np.abs(np.abs(x)-2.6)<0.9)&(y<-0.4)&(y>-2.2)|(y<-5.0))]))
    for x in(77,101,134): s.limb((x,42,12),(x,33.4,12),0.4,0.4,'nero'); s.m.group().spike(tr(x,32.0,-12),5.0,1.4,3.0,'ros'); s.ell(x,30.0,12,2.0,1.2,2.0,'gW'); s.luce(x,28,34,'#ffdca0','lampada')
    # gli sgabelli e il distributore delle bibite
    for x in POSTI_A_TAVOLA: s.cyl(x,0,17,0.7,6.6,'acc'); s.cyl(x,6.4,17,3.2,1.6,'ros',b=0.6)
    s.box(151,0,22,15,29,13,'ros',r=1.0); s.box(152.4,11,21.2,9.4,15.6,1,'gC',r=0.3,pat=dipinto(lambda x,y:[(m,(np.abs((x+20)%3.1-1.5)<0.95)&(np.abs((y+20)%5.0-2.4)<1.6)&(np.floor((x+20)/3.1+np.floor((y+20)/5.0)*2)%3==k)) for k,m in enumerate(('ros','oro','ver'))]+[('nero',np.abs((y+20)%5.0-0.3)<0.4)])); s.box(162.6,17,21.2,2.2,3,1,'gG' if int(t*4)%2 else 'gY',r=0.3); s.box(153,3.4,21.2,10,4,1,'nero',r=0.4); s.box(152,26.8,21,13,1.6,1,'bia',r=0.3); s.luce(157,18,22,'#7ce8ff','luce')
    return s
def tavolata():
    """il tavolo lungo della Mensa, apparecchiato: il gioco lo disegna sopra le persone"""
    s=St(3); [s.box(x,0,z,2.2,10,2.2,'acc',r=0.5) for x in(50,95,141) for z in(4,13)]; s.box(50,3.4,8,93,1.2,1.2,'acc',r=0.4)
    s.box(46,9.6,3,101,1.9,13,'leg',r=0.7,pat=doghe(25,-0.2)); s.box(46,9.4,2.6,101,1.2,1,'leg2',r=0.4)
    for i,x in enumerate(POSTI_A_TAVOLA):
        s.box(x-1.5,11.3,6,7.0,0.6,5,('ver','oro','azz')[i%3],r=0.2); s.cyl(x+3.6,11.8,8.6,1.7,1.7,('bia','ros','bia','blu')[i%4],b=0.5); s.ell(x+3.6,13.4,8.6,1.3,0.7,1.2,('bia','oro','fog','ara')[(i*3)%4]); s.cyl(x+0.2,11.8,8.0,0.8,2.0,('azz','oro')[i%2],b=0.3)
    for x in(71.6,110.6): s.cyl(x,11.5,12,1.1,3.0,'leg2',b=0.3); s.cyl(x,14.3,12,0.7,1.0,'ros',b=0.3); s.box(x+2.2,11.5,11,2.4,2.0,2,'ros',r=0.3); [s.limb((x+2.9+k*0.8,13.4,12),(x+2.6+k*1.1,16.0,12.4),0.3,0.3,'cre') for k in range(2)]
    return s
def magazzino(t,ricambi=5):
    """lo scaffale dei ricambi (tre piani da tre casse, piene dal basso) e il carrello elevatore col lampeggiante"""
    s=St(2); guscio(s,'muro','pav','trave',wp=pannelli(28,13),fp=lambda p,n:(mattonelle(10,0.10)(p,n),[('oro',np.abs(-p[:,2]-9.0)<0.9)]),lampade=(92,),fascia=(3.4,1.2,'oro')); a=2*np.pi*t
    # lo scaffale: quattro montanti, tre ripiani, l'ombra dietro
    s.box(4,1,37,71,35,1.2,'nero',r=0.4,pat=righe('scu',0,23.4,0.8,ph=-4)); [s.box(4,1.2+k*10.4,22,71,1.5,15,'arO',r=0.4) for k in range(3)]; [s.box(x,0,21.4,1.9,36.4,2,'blu',r=0.4,pat=grooves([(1,k*4.0) for k in range(-4,5)],0.4,-0.35)) for x in(3,26.4,49.8,73.2)]
    for i in range(min(ricambi,9)):
        x=6.0+(i%3)*23.4; y=2.7+(i//3)*10.4; k=(i*2+i//3)%3
        if k==0:                                    # una cassa chiusa col segno dell'ingranaggio
            s.box(x,y,23.4,19,7.6,11,'ver',r=0.7,pat=dipinto(lambda q,w:[('cre',(np.abs(np.hypot(q,w)-2.0)<0.75)|((np.hypot(q,w)<3.6)&(np.hypot(q,w)>2.2)&(np.cos(np.arctan2(w,q)*6)>0.45)))])); s.box(x-0.3,y+6.6,23,19.6,1.0,11.6,'acc2',r=0.3); [s.box(x+q,y,22.9,1.2,7.6,0.8,'acc2',r=0.2) for q in(1.6,16.2)]
        elif k==1:                                  # una cassa aperta: un pistone e due ruote dentate
            s.box(x,y,23.4,19,4.4,11,'leg',r=0.5,pat=righe('leg2',1,2.2,0.5)); s.hcyl(x+1.6,y+5.4,26,1.8,8,'acc'); s.hcyl(x+9.4,y+5.4,26,1.0,4,'bia'); s.disc(x+15.2,y+5.0,25.0,2.8,1.4,'oro',pat=lambda p,n:np.where(np.hypot(p[:,0],p[:,2])<1.0,-0.5,0.0).astype(np.float32))
        else:                                       # un avambraccio col pugno, sdraiato sulla sua culla
            s.box(x,y,23.4,19,1.4,11,'acc2',r=0.4); [s.box(x+q,y+1.0,24,1.6,2.4,8,'scu',r=0.3) for q in(3.0,8.4)]; s.hcyl(x+0.8,y+4.6,28,2.9,9.4,'na'); s.hcyl(x+9.8,y+4.6,28,3.3,2.0,'cre'); s.box(x+12.0,y+1.7,25,6.4,5.8,6,'acc',r=1.3,pat=grooves([(1,-1.2),(1,1.2)],0.45,-0.4))
    s.luce(38,20,30,'#ffe0a8','luce')
    # il carrello elevatore: montante e forche a sinistra, cabina con la griglia, il lampeggiante che gira
    s.box(83.2,2.0,17,1.7,25,2,'acc2',r=0.4); s.box(83.2,2.0,25,1.7,25,2,'acc2',r=0.4); s.box(83,20+1.6*np.sin(a),17.4,2.2,2.4,9,'scu',r=0.4); q=6.0+1.6*np.sin(a); s.box(81.4,q-0.6,17,2.4,6.4,10,'scu',r=0.5); [s.box(76.6,q-0.8,z,6.4,1.1,2.0,'acc',r=0.3) for z in(17.6,24)]
    s.box(85.4,3.2,14.6,19,7.8,14,'oro',r=1.8); s.box(97.6,8,15.4,7.4,7.4,12.6,'oro',r=1.8); s.box(86,4.0,13.9,11.4,1.8,1,'nero',r=0.3,pat=hz(2)); s.box(91.6,10.6,17,5.0,3.0,8,'nero',r=0.8); s.box(95.2,12.4,17,1.8,6.0,8,'nero',r=0.7); s.limb((88.6,10.8,20),(90.2,15.0,20),0.4,0.4,'nero'); s.tor(90.4,15.2,20,1.5,0.4,'nero',rot=rx(20))
    [s.limb((x0,10.6,z),(x1,27.6,z),0.7,0.7,'nero') for x0,x1 in((86.2,87.8),(103.6,99.6)) for z in(16,27)]; s.box(86.6,27.2,15,14.4,1.3,13,'nero',r=0.4)
    for x,r in((89.2,3.4),(101,3.0)): s.disc(x,r-0.2,13.6,r,2.6,'nero',b=0.6); s.disc(x,r-0.2,12,r*0.45,1,'cre',b=0.2)
    on=int(t*8)%4; s.cyl(94,28.4,21,1.4,2.0,'gO' if on<2 else 'gR'); s.luce(94,30,(22,22,14,14)[on],'#ff9a30','')
    # la lista dell'inventario appesa al muro
    s.box(104.6,17,37.4,6.4,9.4,1,'leg2',r=0.3); s.box(105.3,17.6,36.8,5.0,7.8,0.8,'bia',r=0.2,pat=dipinto(lambda x,y:[('nero',(np.abs((y+20)%1.9-0.8)<0.3)&(np.abs(x)<1.7))])); s.box(106.6,25.6,36.6,2.4,1.2,1,'acc',r=0.2)
    return s
def cella(t,aperte=3):
    """tre nicchie imbottite per i prigionieri, una per livello: quelle che mancano hanno la serranda. A sinistra i comandi, col battito dell'ospite"""
    s=St(2); guscio(s,'muro','pav','trave',wp=pannelli(13,12),fp=lambda p,n:(mattonelle(10,0.10)(p,n),[('oro',np.abs(-p[:,2]-7.0)<1.0)]),lampade=(13,),fascia=(3.4,1.2,'oro')); a=2*np.pi*t
    imb=lambda p,n:(np.where((((p[:,0]+400)%6.0)<1.0)|(((p[:,1]+400)%6.0)<1.0),-0.20,0.0)+np.where((((p[:,0]+400)%6.0)>4.2)&(((p[:,1]+400)%6.0)>4.2),0.14,0.0)).astype(np.float32)      # imbottita a quadri
    for k in range(3):
        x=27+k*28.2; on=k<aperte
        s.box(x+1.6,1,37,25,35,1.4,'imb',r=0.3,pat=imb); s.box(x+1.6,0.2,15,25,1.0,22,'scu',r=0.2,pat=grooves([(0,q*3.0) for q in range(-4,5)],0.5,-0.3))
        for q in(x,x+24.6): s.box(q,0,13,2.6,37,25,'acc2',r=0.6,pat=grooves([(1,j*9) for j in range(-2,3)],0.5,-0.3))
        for q in(x+2.5,x+24.1): s.box(q,2.6,12.4,0.9,30,1.6,'gC' if on else 'nero',r=0.2)          # gli emettitori della barriera
        s.box(x,33.2,12,27.2,5.2,26,'acc2',r=0.8); s.box(x+2.6,32.6,12.2,22,1.1,2,'gC' if on else 'nero',r=0.2); s.box(x+2,0,12,23.2,2.0,2.4,'oro',r=0.4,pat=hz(2.6))
        s.box(x+10.4,34.8,11.4,6.4,2.4,1,('gG' if on else 'gR') if on or int(t*2)%2==0 else 'ros',r=0.4)
        if not on:                                              # la serranda, col lucchetto
            s.box(x+2.4,1.6,14.6,22.4,31.6,2.2,'acc',r=0.4,pat=grooves([(1,j*3.9) for j in range(-4,5)],0.9,-0.34)); s.box(x+2.4,13.4,14.0,22.4,4.2,1,'oro',r=0.2,pat=hz(2.6)); s.box(x+11,10.6,13.2,5.2,5.0,1.4,'scu',r=0.8); s.tor(x+13.6,16.2,14,1.9,0.6,'acc')
        else: s.luce(x+13.6,18,22,'#40e0ff','pulsa')
    # i comandi: il monitor col battito, la leva della serratura, le manette appese
    schermo(s,3.4,17,33,19,13,'gT',ecg(t)); s.luce(13,23,20,'#30e8b0','schermo'); s.box(3,0,19,20,8.6,10,'acc2',r=0.9,pat=pannelli(10,8)); s.box(2.2,8.4,18,21.6,1.6,11,'scu',r=0.5)
    [s.box(5+i*3.4,9.8,19.6,2.0,0.9,2,('gR','gY','gC')[(i+int(t*8))%3],r=0.2) for i in range(3)]; s.box(17,9.6,20,4.4,1.4,4,'nero',r=0.4); s.limb((19.2,10.4,21),(20.4,15.2,21),0.6,0.6,'acc'); s.ell(20.5,15.8,21,1.4,1.4,1.4,'ros')
    for q in(0,1): s.tor(5.6+q*4.4,13.6,36.4,1.6,0.45,'acc')
    return s
LETT=dict(I='111010010010111',N='101111111111101',O='111101101101111',D='110101101101110',A='010101111101101',S='111100111001111',P='111101111100100',E='111100110100111',T='111010010010010')
def parola(txt,x,y):
    """i pixel di una scritta di 3 × 5, da mettere sopra il disegno finito"""
    P=[]
    for ch in txt:
        if ch!=' ': P+=[(x+i%3,y+i//3) for i,b in enumerate(LETT[ch]) if b=='1']
        x+=4 if ch!=' ' else 2
    return P
def trasmissioni(t,onda_=0):
    """il trasmettitore col traliccio che sale all'antenna, la regia coi monitor, lo studio con la telecamera. In onda tutto si accende"""
    s=St(3); guscio(s,'muro','pav','trave',wp=pannelli(18,13),fp=mattonelle(9,0.14),lampade=(),fascia=(3.4,1.2,'ros')); a=2*np.pi*t; on=bool(onda_); f=int(t*8)
    # il traliccio: due montanti e le croci, con l'impulso che sale
    s.box(13,0,24,30,11,13,'acc2',r=1.0,pat=pannelli(10,5.5)); s.box(12,10.6,23,32,1.8,15,'scu',r=0.5); [s.box(15+i*4.6,4+(i%2)*3,23.4,2.6,1.4,1,('gR' if on else 'gO') if (i+f)%3==0 else 'nero',r=0.3) for i in range(6)]
    for x in(20.4,34.4): s.box(x,12,28,1.8,36,1.8,'acc',r=0.4)
    for k in range(4): y=13+k*7.2; s.limb((21.6,y,29),(35,y+6.6,29),0.6,0.6,'acc'); s.limb((35,y,29.6),(21.6,y+6.6,29.6),0.6,0.6,'acc2'); s.box(20.4,y-0.6,27.8,15.8,1.2,2,'acc2',r=0.3)
    s.box(27.2,12,30,2.2,36,1.4,'ram',r=0.4)
    for k in range(3):
        y=14+((k/3+t)%1)*26
        if on: s.ell(28.3,y,28.6,1.7,2.6,1.2,'gR'); 
    s.luce(28,26,30 if on else 16,'#ff5038' if on else '#c87830','pulsa')
    s.cyl(6.4,0,26,3.8,13,'azz',b=1.0); s.cyl(6.4,13,26,2.0,1.6,'oro'); s.limb((10,6,27),(14,5,27),0.9,0.9,'nero'); s.limb((43,4,28),(51,1.2,27),0.9,0.9,'scu'); s.limb((51,1.2,27),(60,2,27),0.9,0.9,'scu')
    # la regia: un monitor grande e quattro piccoli, il banco coi cursori
    def barre(x,y): q=np.floor((x+12)/3.45).astype(int)%7; return [(c,q==i) for i,c in enumerate(('gW','gY','gC','gG','gM','gR','gB'))]+[('nero',(y<-4.4)&(np.floor((x+12)/3.45)%2==0))]
    def duello(x,y):                                            # il Robot contro il mostro
        d=1.0*np.sin(a); col=abs(((t*2)%1)-0.5)<0.16
        R=(np.abs(x+5.4-d)<2.0)&(y>-4.6)&(y<1.4)|(np.hypot(x+5.4-d,y-3.0)<1.5)|(np.abs(y-0.2)<0.8)&(x>-5+d)&(x<0.4+d); M_=(np.hypot((x-6.0+d)/1.1,y+0.6)<3.6)|(np.hypot(x-5.0+d,y-3.8)<1.9)|(np.abs(y+4)<0.9)&(np.abs(x-6+d)<4.2)
        return [('gB',y>-5),('gV',(np.sin(x*0.9)+np.sin(x*0.37+2)>0.5)&(y<-1.4)),('nero',y<=-5),('gW',R),('vio',M_),('gR',(np.hypot(x-4.0+d,y-4.0)<0.7)),('gY',col&((np.hypot(x-0.8,y-0.4)<2.6)|(np.abs(x-0.8)<0.5)&(np.abs(y-0.4)<4.4)|(np.abs(y-0.4)<0.5)&(np.abs(x-0.8)<4.4)))]
    def nebbia(x,y): return [('nero',np.sin(np.round(x)*12.9+np.round(y)*78.2+f*3.1)*43758.5%1>0.5)]
    s.box(56,9.6,34,61,20.2,3,'scu',r=1.0); schermo(s,58,11.4,32.4,27.4,16.8,'gB',duello if on else barre,d=1.8)
    for i,x in enumerate((87.2,101.6)): schermo(s,x,11.4,32.4,13.8,9.0,('gC','gO')[i] if on or i==0 else 'acc2',(onda(t,a=1.8,f=1.1) if i==0 else (lambda u,v:[('nero',np.abs(u-3*np.sin(a))+np.abs(v)*1.2>3.4)]) if on else nebbia),d=1.8)
    s.luce(72,22,40 if on else 26,'#70a8ff','schermo')
    s.box(58,0,18,58,7.6,10,'acc2',r=1.0,pat=pannelli(14.5,8)); s.box(57,7.4,17,60,1.7,12,'scu',r=0.5); [s.box(61+i*3.6,8.9,18.4,1.0,0.8,5,'nero',r=0.2) for i in range(9)]; [s.box(60.5+i*3.6,9.2,18.6+2.6*(0.5+0.5*np.sin(i*2.1+(a if on else 0))),2.0,1.0,1.2,('gR','gY','gC')[i%3] if on else 'bia',r=0.2) for i in range(9)]; [s.box(97+i*4.4,8.9,19,2.8,1.0,2.6,('gR','gY','gG','gC')[(i+(f if on else 0))%4],r=0.2) for i in range(4)]
    # lo studio: fondale col pugno del Robot, il banco, i fari, la telecamera
    s.box(124,8,37,43,27.5,1.4,'fond',r=0.5,pat=dipinto(lambda x,y:[('gY' if on else 'oro',((np.floor((np.arctan2(y+2,x-4)+8)/(np.pi/9))%2)<1)&(np.hypot(x-4,y+2)>8.0)),('cre',np.hypot(x-4,y+2)<8.0),('ros',(np.abs(x-4)<3.8)&(np.abs(y+2)<3.2)|(np.abs(x-4)<2.0)&(y<-4)&(y>-9)),('nero',((np.abs(x-4+1.3)<0.35)|(np.abs(x-4-1.3)<0.35))&(y<1.4)&(y>-2.4))]))
    s.box(146,0,24,20,9.6,8,'leg',r=1.0,pat=righe('ros',1,5,1.6)); s.box(145,9.4,23,22,1.5,10,'cre',r=0.5); s.limb((151,10.6,26),(150.4,14.6,25),0.4,0.4,'acc'); s.ell(150.3,15.3,24.8,1.1,1.3,1.1,'nero')
    for x,c in((129,-1),(160,1)): s.limb((x,39,26),(x,35.6,26),0.5,0.5,'nero'); s.m.group().spike(tr(x-c*0.8,33.4,-25)@rz(c*24),2.9,1.7,4.2,'nero'); s.ell(x-c*1.7,31.3,24.4,2.2,1.0,1.8,'gW' if on else 'cre'); on and s.luce(x-c*3,28,26,'#fff0c8','')
    for d in(-4.6,0.4,5.0): s.limb((131,13.4,16),(131+d,0,15-abs(d)*0.6),0.7,0.55,'nero')
    dx=0.5*np.sin(a); s.box(125.4+dx,13.2,12,11.6,7.4,7,'acc2',r=1.2); s.hcyl(136.4+dx,17.0,15.4,2.4,4.0,'nero'); s.ell(140.4+dx,17.0,15.4,0.7,1.8,1.8,'ve'); [s.disc(128.6+dx+q*5.4,22.4,14,2.5,2,'nero',pat=lambda p,n:np.where(np.abs(((np.arctan2(p[:,2],p[:,0])+a)%(2*np.pi/3))-1)<0.35,0.5,0.0).astype(np.float32)) for q in(0,1)]; s.box(126.6+dx,15.2,11.4,1.8,1.8,1,'gR' if on and f%4<3 else 'ros',r=0.4)
    # il cartello
    s.scritte=[(parola('IN ONDA',89,14),'#fff4d8' if on else '#a87468',(88,13,116,20),'#e02818' if on else '#4a1c22')]; on and s.luce(101,35,26,'#ff3828','pulsa')
    return s
def rampa(s,t):
    """la metà sinistra degli hangar piccoli: la nicchia del pozzo, la piattaforma, il braccio dei tubi"""
    a=2*np.pi*t
    # il fondo della rampa: una nicchia scura con due file di luci che salgono, e il binario
    s.box(5,3,36,46,46,3,'nero',r=1.0); [s.box(x,3,34,2.6,44,3,'acc2',r=0.5,pat=grooves([(1,k*7) for k in range(-4,5)],0.6,-0.3)) for x in(4,49.4)]
    [s.box(x,7+k*7.4,33,1.6,3.0,1,'gC' if (k-int(t*8))%4==0 else 'scuV',r=0.3) for k in range(5) for x in(8.4,46)]
    s.box(26.6,3,34.6,2.8,44,1.4,'scu',r=0.3,pat=grooves([(1,k*5) for k in range(-5,6)],0.5,-0.3))
    # la piattaforma, col deflettore sotto e il bordo a strisce
    s.box(6,0,9,44,2.6,25,'acc2',r=0.7); s.box(6,0.4,8,44,1.9,1.2,'oro',r=0.3,pat=hz(3)); s.box(17,2.4,14,22,1.2,14,'nero',r=0.5,pat=grooves([(0,k*3.6) for k in range(-3,4)],0.7,-0.4)); [s.box(x,2.0,18,4,3.4,8,'scu',r=0.6) for x in(11,41)]
    # il braccio dei tubi, che si stacca al lancio
    s.box(53,0,26,4.4,33,6,'acc',r=0.7,pat=grooves([(1,k*8) for k in range(-2,3)],0.6,-0.3)); s.box(43,24,26,13,3,4,'ara',r=0.7,pat=hz(3)); [s.limb((44,24,25),(40+1.2*np.sin(a+k),12+k*3,24),0.8,0.8,c) for k,c in enumerate(('ros','azz'))]; s.box(54,33,25,2.4,2.0,2,'gR' if int(t*4)%2 else 'gO',r=0.5)
def hangar_navicella(t):
    """la rampa con lo scarico delle fiamme, il braccio dei tubi, il banco dei comandi, i serbatoi e il casco del Pilota"""
    s=St(2); guscio(s,'muro','pav','trave',wp=pannelli(20,12),fp=mattonelle(10,0.12),lampade=(88,),fascia=(3.4,1.2,'oro')); a=2*np.pi*t
    rampa(s,t)
    # il banco dei comandi, con la traiettoria sullo schermo
    def rotta(x,y): return [('gT',np.abs(y+5-0.10*(x+9)**1.7*(x>-9))<0.5) if 0 else ('gC',(np.abs(x-(-6+0.30*(y+5)**1.35*(y>-5)))<0.7)&(y>-5)),('gW',np.hypot(x-(-6+0.30*(5+5*np.sin(a)+0.01)**1.35),y-5*np.sin(a))<1.2),('gT',(np.abs((x+20)%6)<0.4)|(np.abs((y+20)%5)<0.4))][::-1]
    s.box(62,0,20,24,8.2,9,'acc2',r=0.9,pat=pannelli(12,8)); s.box(61,8.0,19,26,1.6,10,'scu',r=0.5); schermo(s,64,11,30,20,12.4,'scuV',rotta); [s.box(64+i*4.2,9.4,20.4,2.2,0.9,2,('gR','gY','gG','gC','gY')[(i+int(t*8))%5],r=0.2) for i in range(5)]
    # i serbatoi, l'attrezzeria e il casco appeso accanto alla tuta
    [(s.cyl(x,0,30,5.2,20,'cre' if k else 'ara'),s.ell(x,20,30,5.2,2.6,5.2,'cre' if k else 'ara'),s.cyl(x,9,30,5.5,1.8,'nero')) for k,x in enumerate((94,105))]; s.limb((94,22.4,29),(105,22.4,29),0.8,0.8,'acc'); s.disc(99.6,24,28,1.8,1,'gW')
    s.ell(87,11.8,22,2.9,2.8,2.9,'bia'); s.box(85.2,10.9,18.6,3.6,1.8,1,'ve',r=0.6); s.box(84,9.2,20,6,0.9,5,'scu',r=0.3)
    return s
def hangar_supporto(t):
    """la rampa della navicella di supporto, lo scaffale dei carichi (freddo, piastre, munizioni), il paranco e l'arma gigante"""
    s=St(2); guscio(s,'muro','pav','trave',wp=pannelli(20,12),fp=mattonelle(10,0.12),lampade=(84,),fascia=(3.4,1.2,'ara')); a=2*np.pi*t
    rampa(s,t)
    # lo scaffale: in basso le bombole del freddo, in mezzo le casse di munizioni, in cima le piastre
    [s.box(x,0,30,1.8,31,8,'acc2',r=0.4,pat=grooves([(1,k*6) for k in range(-3,4)],0.4,-0.3)) for x in(62,90)]; [s.box(61,y,29,32,1.4,10,'scu',r=0.3) for y in(2.6,12.4,22.2)]
    for k in range(4): x=67+k*6.4; s.cyl(x,4.0,28,2.5,5.8,'azz'); s.cyl(x,9.8,28,2.7,0.8,'acc'); s.cyl(x,10.4,28,1.0,1.2,'ros'); s.box(x-1.0,5.6,25.0,2.0,1.6,0.6,'gC' if (k+int(t*8))%4 else 'gW',r=0.2)
    for k in range(3): x=64.4+k*9.0; s.box(x,13.8,28,7.6,4.8,6,'na',r=0.6); s.box(x+2.6,15.2,27.4,2.4,1.8,0.8,'oro',r=0.3); [s.cyl(x+1.6+j*2.2,18.6,30,0.8,2.2,'oro') for j in range(3)]
    for k in range(4): s.box(65+k*6.6,23.6,30-k*0.6,5.6,7.4-0.5*(k%2),1.6,('cre','acc','bia','acc')[k],r=0.6); s.disc(67.8+k*6.6,27.2,29-k*0.6,0.7,1,'oro')
    # il paranco sul binario, che va e viene con una cassa
    s.box(58,35.4,18,52,1.4,3,'oro',r=0.3,pat=hz(3)); px=84+13*np.sin(a); s.box(px-3,33.4,17,6,2.2,5,'acc2',r=0.6); s.limb((px,33.4,19),(px,25,19),0.4,0.4,'scu'); s.box(px-4,18.4,15,8,6.4,8,'ara',r=0.7,pat=grooves([(0,-2),(0,2)],0.5,-0.3)); s.box(px-1.4,20.4,14.4,2.8,2.4,1,'bia',r=0.3)
    # l'arma gigante appoggiata alla parete, e il carrello con lo schermo delle bolle di carico
    s.limb((103,4,26),(100,31,33),1.9,1.2,'bia'); s.limb((103,4,25.4),(100.2,29,32.4),0.6,0.4,'acc'); s.limb((99.6,9.4,24),(107.4,10.2,24),1.1,1.1,'oro'); s.limb((103.8,0.6,24.6),(103.2,7,25),0.9,0.9,'ros')
    s.box(60,0,10,15,2.0,9,'scu',r=0.6); [s.cyl(x,0,12,1.2,1.2,'nero') for x in(62.4,72.6)]; s.box(62,2.0,11,11,7.2,7,'acc2',r=0.7,pat=pannelli(11,7.2)); schermo(s,62.6,8.6,11,10,7.4,'scuV',lambda x,y:[('gT',(np.abs((y+20)%2.4)<0.6)&(x<2.6*np.sin(np.floor((y+20)/2.4)*2.1+a)))])
    s.luce(67,13,20,'#3ce0c0','schermo')
    return s
COL=dict(CELLA='#4c5264',SALA_TRASMISSIONI='#3c4a78',MENSA='#d8c08a',MAGAZZINO='#6c6a50',ARMERIA='#4c5a62',HANGAR_SUPPORTO='#3e6468',HANGAR_NAVICELLA='#4c5c72',ADDESTRAMENTO='#5e6a4e',GUARDIOLA='#46536e',GENERATORE='#8a6a2c',LABORATORIO='#3a6494',HANGAR='#586474',ALLOGGI='#6a527e',OFFICINA='#86583a',BAR='#743a4c',INFERMERIA='#5c9a92',ACCUMULATORE='#7c7230',DEPOSITO_SCORIE='#586c34',SERRA='#4c7044',STABILIZZATORE='#57427c',BIBLIOTECA='#74553a',SALA_GIOCHI='#4c3c78',GIARDINO_ZEN='#8c7a58',RADAR='#2c5a68',FONDERIA='#6e4034')
TRV=dict(CELLA='#7d3c66',SALA_TRASMISSIONI='#4552c4',MENSA='#d8a04c',MAGAZZINO='#a08c3c',ARMERIA='#b23a34',HANGAR_SUPPORTO='#2f9a98',HANGAR_NAVICELLA='#5c7ca0',ADDESTRAMENTO='#d08a28',GUARDIOLA='#4a6690',GENERATORE='#c8942a',LABORATORIO='#3a7cc4',HANGAR='#7c8898',ALLOGGI='#8a62b4',OFFICINA='#b86a34',BAR='#c44a70',INFERMERIA='#3ea292',ACCUMULATORE='#c4b434',DEPOSITO_SCORIE='#74a02c',SERRA='#46903e',STABILIZZATORE='#7a4cc8',BIBLIOTECA='#8a6038',SALA_GIOCHI='#d07a34',GIARDINO_ZEN='#5ea268',RADAR='#2e9ab6',FONDERIA='#cc5024')
PV=dict(MENSA='#e4d2a4',ALLOGGI='#5a4a5c',BAR='#6a3440',INFERMERIA='#a8c4c0',LABORATORIO='#8aa2b4',BIBLIOTECA='#7c5232',SALA_GIOCHI='#5a3f7c',GIARDINO_ZEN='#d6c492',SERRA='#64785c')
def mats(k):
    M=dict(COM); M['muro']=T(COL[k],0.0,0.85,lo=0.34,hi=1.18); M['pav']=T(PV.get(k,'#5c646c'),0.2,0.8,lo=0.34,hi=1.2); M['trave']=T(TRV[k],0.8); M['na']=T('#245079',1.0); M['mat']=T('#8c4a34',0.3); M['arO']=T('#e07c26',0.15); M['imb']=T('#d4ccb8',0.1,0.8,lo=0.46,hi=1.05); M['fond']=T('#c8402c',0.2); M['scuV']=Mat(['#06281e','#083226','#0b4030','#0e4a38','#125a44','#186a50'],glow=True); M['carta']=Mat(['#6a5638','#a08a5c','#d8c08a','#f2dfae','#fbeec8','#fff8e0'],glow=False,spec=0); return M
FUN=dict(CELLA=cella,SALA_TRASMISSIONI=trasmissioni,MENSA=mensa,MAGAZZINO=magazzino,ARMERIA=armeria,HANGAR_SUPPORTO=hangar_supporto,HANGAR_NAVICELLA=hangar_navicella,ADDESTRAMENTO=addestramento,GUARDIOLA=guardiola,GENERATORE=generatore,LABORATORIO=laboratorio,HANGAR=hangar,ALLOGGI=alloggi,OFFICINA=officina,BAR=bar,INFERMERIA=infermeria,ACCUMULATORE=accumulatore,DEPOSITO_SCORIE=deposito,SERRA=serra,STABILIZZATORE=stabilizzatore,BIBLIOTECA=biblioteca,SALA_GIOCHI=giochi,GIARDINO_ZEN=zen,RADAR=radar,FONDERIA=fonderia)
def disegna(k,t,ss=4,**o):
    s=FUN[k](t,**o); im=render(s.m,mats(k),s.W,s.H,(0,s.H-FONDO),0,pitch=PIT,ss=ss,rim=0.62,key=KEY,sun=SUN,outline=False); R=mats(k)['trave'].ramp; W=s.W
    im[:TRAVE,:,:3]=R[2]; im[0,:,:3]=R[4]; im[1,:,:3]=R[3]; im[TRAVE-2,:,:3]=R[1]; im[TRAVE-1,:,:3]=R[0]; im[:TRAVE,0,:3]=R[1]; im[:TRAVE,W-1,:3]=R[1]; im[...,3]=255
    for x in(3,W-5): im[4:6,x:x+2,:3]=R[4]; im[6,x:x+2,:3]=R[0]
    for P,c,(x0,y0,x1,y1),f in getattr(s,'scritte',()):      # un cartello con la sua scritta, netto
        im[y0-1:y1+1,x0-1:x1+1,:3]=hexrgb('#141a28'); im[y0:y1,x0:x1,:3]=hexrgb(f)
        for x,y in P: im[y,x,:3]=hexrgb(c)
    return im,s
DAVANTI=dict(MENSA=tavolata)          # quello che il gioco disegna sopra le persone
def disegna_davanti(k,ss=4): s=DAVANTI[k](); return render(s.m,mats(k),s.W,s.H,(0,s.H-FONDO),0,pitch=PIT,ss=ss,rim=0.62,key=KEY,sun=SUN,outline=False)
if __name__=='__main__':
    from PIL import Image; import time
    t0=time.time(); ims=[(k,disegna(k,0.3)[0]) for k in (sys.argv[1:] or FUN)]; print(time.time()-t0); X=Y=0; o=Image.new('RGBA',(460,440 if len(ims)>6 else 230),(20,24,34,255)); rh=0
    for k,im in ims:
        h,w=im.shape[:2]
        if X+w>460: X=0; Y+=rh+4; rh=0
        o.paste(Image.fromarray(im),(X,Y)); X+=w+4; rh=max(rh,h)
    o.crop((0,0,460,Y+rh)).resize((1840,(Y+rh)*4),0).save('anteprima_stanze.png')
