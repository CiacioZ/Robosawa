"""robot.py - Il Robot di Robosawa, come nel logo: elmo blu notte, corna gialle, mascherina crema,
gemma rossa. Posa = angoli delle articolazioni (gradi)."""
import numpy as np
from engine import *

MATS=dict(
 navy=Mat(['#0b1424','#12233c','#1a3657','#245079','#3a749c','#6fa8c4'],rim='#ffb067',spec=1.0),
 navy2=Mat(['#0a101e','#0f1b30','#152944','#1d3c5e','#2a567c','#4a7e9f'],rim='#f39a5a'),
 cream=Mat(['#3b2c37','#7a6262','#a98f7f','#d0b99c','#ecdcbd','#fff7e0'],rim='#ffd9a0',spec=1.0),
 red=Mat(['#3a0a1c','#6e1322','#a51d20','#d82e18','#f2552e','#ff9058'],rim='#ffc070',spec=1.2),
 gold=Mat(['#4a2410','#7e4412','#b46e12','#e39a14','#fcc53a','#ffeb96'],rim='#fff0b0',spec=1.2),
 steel=Mat(['#1a1a2a','#33364a','#525a70','#7d8a9c','#adbcc4','#e4eeee'],rim='#ffc890',spec=1.5),
 dark=Mat(['#07070d','#0e0f1a','#171a29','#232a3c','#343f53','#4e5c70'],rim='#b0705a'),
 eye=Mat(['#ffd84a','#ffd84a','#ffe470','#fff2a0','#fffbd8','#ffffff'],glow=True),
 gem=Mat(['#5a0818','#8e1020','#b81a1e','#dc2c1c','#f2482a','#ff8a5e'],rim='#ff9a5a',spec=2.0),
 core=Mat(['#ff7a2a','#ff9a3a','#ffc050','#ffe07a','#fff4c0','#ffffff'],glow=True),
)
BLACK=dict(MATS)
BLACK.update(
 navy=Mat(['#06060c','#0f0e1a','#1a1828','#2a2638','#423c56','#746c8c'],rim='#ff9a5c',spec=1.2),
 navy2=Mat(['#050509','#0b0a14','#141220','#1f1c2e','#302b44','#4d4664'],rim='#d9784c'),
 cream=Mat(['#1c1018','#3a1c2c','#5e2840','#863a58','#b05a78','#dc92a8'],rim='#ffb48a',spec=1.0),
 gold=Mat(['#280a10','#560e18','#8c1420','#c4202a','#ec4a40','#ffa088'],rim='#ffc09a',spec=1.2),
 red=Mat(['#1c0a2c','#341250','#521c7c','#7a2cac','#a85cd8','#dca8ff'],rim='#ffb48a',spec=1.2),
 steel=Mat(['#100e18','#211e2e','#383348','#574f68','#80768e','#b8aec0'],rim='#ffa880',spec=1.5),
 eye=Mat(['#ff2a3a','#ff2a3a','#ff4a4a','#ff8070','#ffc0b0','#ffffff'],glow=True),
 gem=Mat(['#2c0850','#5a14a0','#8c2ce0','#b860ff','#dca0ff','#f6e4ff'],spec=3.0),
 core=Mat(['#8a2cff','#a84cff','#c47cff','#dcacff','#f0d8ff','#ffffff'],glow=True),
)
# Le varianti: ogni tipo di Robot (archetipo) ha i suoi colori e i suoi pezzi
TITANO=dict(torso='navy',torso2='navy2',chest='cream',neck='red',pack='red',arm='navy',arm2='red',shoulder='navy',trim='gold',thigh='cream',leg='navy',knee='red',foot='red',head='navy',brow='cream',horn='gold',belt='cream')
SQUADRA=dict(TITANO,torso='red',torso2='dark',chest='cream',neck='cream',pack='steel',arm='blue',arm2='gold',shoulder='blue',trim='cream',thigh='cream',leg='gold',knee='blue',foot='gold',head='cream',brow='red',horn='red',belt='steel')
MODULARE=dict(TITANO,torso='white',torso2='graph',chest='graph',neck='orange',pack='graph',arm='white',arm2='orange',shoulder='white',trim='orange',thigh='graph',leg='white',knee='orange',foot='graph',head='white',brow='orange',horn='orange',belt='orange')
TIPI=dict(titano=TITANO,squadra=SQUADRA,modulare=MODULARE)
MATS.update(
 blue=Mat(['#0a1434','#122a62','#1c4a9c','#2e74d0','#64a8f0','#b8dcff'],rim='#ffc890',spec=1.2),
 white=Mat(['#2c3040','#586074','#8a94a4','#bcc6cc','#e2e8e6','#ffffff'],rim='#ffd0a0',spec=1.2),
 graph=Mat(['#0c1018','#1a212c','#2a3442','#3e4c5c','#5a6c7c','#8ca0ac'],rim='#d09a78',spec=1.0),
 orange=Mat(['#42160a','#7c2c0c','#bc4c10','#f07820','#ffa84c','#ffdc9c'],rim='#ffe0a8',spec=1.2),
 plasma=Mat(['#18b0d8','#30c8ec','#5ce0fa','#98f2ff','#d4fcff','#ffffff'],glow=True),
)
def scale(k): return np.diag([k,k,k,1.0])
def grooves(lines,w=0.32,d=-0.32):
    """incisioni: elenco di (asse, posizione)"""
    def f(p,n):
        out=np.zeros(len(p),np.float32)
        for ax,v in lines: out[np.abs(p[:,ax]-v)<w]=d
        return out
    return f
def vents(ax,step,lo,hi,face=None):
    def f(p,n):
        q=(p[:,ax]>lo)&(p[:,ax]<hi)&(((p[:,ax]-lo)%step)<step*0.45)
        out=np.zeros(len(p),np.float32); out[q]=-0.4; return out
    return f

POSE=dict(lift=0,lean=0,twist=0,roll=0,head=(-22,2),armL=(-6,20,34,20),armR=(14,20,40,0),legL=(-10,13,6),legR=(16,12,14),dx=0,glow=0,fistspin=0,nofist=0,eyes=1)
# armX = (avanti, fuori, gomito, giro); legX = (avanti, fuori, ginocchio); L = lato vicino, R = lato lontano

def wing(m,T,s,tipo,c):
    if tipo=='squadra':            # le ali delle navicelle, aperte sulla schiena
        m.group().fin(T@tr(s*9,4,-14)@rz(s*-62)@rx(-20),7.4,33,1.0,'blue',t=0.30,pat=grooves([(1,15.0)],0.5,-0.4)); m.group().fin(T@tr(s*8,-2,-14.5)@rz(s*-104)@rx(-16),5.4,22,0.9,'red',t=0.34)
    elif tipo=='modulare': m.group().box(T@tr(s*10.5,7,-13)@rz(s*-24),2.6,9.5,3.0,'graph',r=0.8,tx=0.7); m.group().box(T@tr(s*13.6,15,-13)@rz(s*-24),1.6,2.2,2.0,'plasma',r=0.6)
    else: m.group().fin(T@tr(s*12.2,8,-13)@rz(s*-38)@rx(-14),3.4,17,0.8,'navy',t=0.25)
def horns(m,Hd,s,tipo,c):
    B=Hd@tr(s*6.2,3.0,2.0); at=lambda x,y,z:(B@[s*x,y,z,1])[:3]
    if tipo=='squadra':            # una V sulla fronte e due pinne ai lati
        m.group().limb((Hd@[s*0.8,6.2,6.6,1])[:3],(Hd@[s*9.6,15.8,3.4,1])[:3],1.5,0.3,'gold'); m.group().fin(Hd@tr(s*8.6,0.4,-1.6)@rz(s*-16)@rx(-22),3.0,10.5,0.8,c['horn'],t=0.3)
    elif tipo=='modulare':         # due antenne con la punta accesa
        m.group().cyl(Hd@tr(s*8.4,3.4,-0.6),1.9,3.4,c['horn'],b=0.4); m.group().limb((Hd@[s*8.4,6.4,-0.6,1])[:3],(Hd@[s*10.6,17.0,-2.0,1])[:3],1.0,0.6,'steel'); m.group().ell(Hd@tr(s*10.7,17.6,-2.1),1.3,1.3,1.3,'plasma')
    else:
        m.group().limb((B@[0,0,0,1])[:3],at(2.6,1.2,0.4),2.5,2.3,'cream'); m.group().limb(at(2.0,1.0,0.3),at(11.5,6.4,0.6),2.3,1.5,'gold'); m.limb(at(11.5,6.4,0.6),at(20.5,16.5,0.0),1.5,0.35,'gold',k=0.6)
def magnet(m,P,s):
    """la calamita a ferro di cavallo sulla spalla"""
    M=P@tr(s*3.0,8.4,0)@rz(s*-18); m.group().torus(M@tr(0,0.6,0)@rx(90),4.6,1.9,'red'); m.box(M@tr(0,8.0,0),9,5.6,5,'red',r=0.1,op=1)
    for k in(-1,1): m.group().cyl(M@tr(k*4.6,2.6,0),1.9,1.7,'red',b=0.2); m.group().cyl(M@tr(k*4.6,5.8,0),2.0,1.5,'steel',b=0.3)

def build(pose,black=False,tipo='titano',parts=None):
    """parts: quali pezzi disegnare tra busto, braccioL, braccioR, gambaL, gambaR (None = tutto il Robot)"""
    q=dict(POSE); q.update(pose); m=Model(); c=TIPI[tipo]; mag=tipo=='modulare'; want=lambda n: parts is None or n in parts
    legs={}
    hipy=46.0
    # altezza del bacino: quella che tiene a terra il piede più basso
    def leg_mats(s,root,ang):
        f,o,k=ang
        H=root@tr(s*8.2,-3,0)@rz(s*o)@rx(-f); K=H@tr(0,-19,0)@rx(k); A=K@tr(0,-21,0)
        return H,K,A
    def foot_low(root):
        lo=1e9
        for s,a in ((-1,q['legL']),(1,q['legR'])):
            H,K,A=leg_mats(s,root,a); lo=min(lo,A[1,3])
        return lo
    base=tr(q['dx'],0,0); root=base@tr(0,hipy,0)@ry(q['twist']*0.35)
    root=tr(0,-foot_low(root)+3.2+q['lift'],0)@root
    # --- gambe
    for s,a in ((-1,q['legL']),(1,q['legR'])):
        if not want('gambaL' if s<0 else 'gambaR'): continue
        H,K,A=leg_mats(s,root,a)
        m.group().ell(H,6.4,6.4,6.6,'plasma' if mag else 'dark')
        m.group().box(H@tr(0,-9.5,0),5.6,9.2 if not mag else 7.6,6.0,c['thigh'],r=2.2,tx=1.12,tz=1.12,pat=grooves([(1,-4.5),(1,5.0)]))
        m.group().cyl(K@rz(90),4.2,6.0,'plasma' if mag else 'dark')
        m.group().box(K@tr(0,-11.5,-0.6),8.0,10.2,8.2,c['leg'],r=2.6,tx=0.74,tz=0.80,pat=grooves([(1,-6.2),(0,0)],0.3))
        m.group().box(K@tr(0,1.2,5.2)@rx(8),4.6,4.8,2.6,c['knee'],r=1.4,tx=0.7,tz=0.8)
        m.group().box(K@tr(0,-3.6,5.6),3.4,1.0,2.2,c['trim'],r=0.5)
        m.group().box(K@tr(0,-19.6,-0.4),8.6,1.7,8.8,c['belt'] if mag else 'cream',r=0.8)
        F=A@rx(-(a[2]-a[0]))@rz(-s*a[1])
        m.group().box(F@tr(0,-0.4,3.0),6.6,3.0,10.2,c['foot'],r=1.6,tx=0.84,tz=0.72,pat=grooves([(2,3.0)],0.35))
        m.box(F@tr(0,-2.6,3.0),7.2,0.9,10.8,'dark',r=0.4)
        # razzi del polpaccio
        m.group().box(K@tr(0,-12,-8.4),4.0,5.0,2.4,'steel',r=0.8,pat=vents(1,2.6,-4,4))
    torso=m; 
    if not want('busto'): torso=Model()
    keep,m=m,torso
    # --- bacino
    m.group().box(root@tr(0,-1.5,0),9.6,4.6,7.2,c['torso2'],r=1.8,tx=1.12)
    m.group().box(root@tr(0,-4.4,5.6),4.0,5.2,3.2,'white' if mag else 'cream',r=1.2,tx=1.5)
    m.group().box(root@tr(0,3.4,0),11.6,2.1,8.6,c['belt'],r=0.9)
    m.group().box(root@tr(0,3.4,8.4),4.2,2.8,1.4,c['trim'],r=0.7)
    for s in (-1,1): m.group().box(root@tr(s*10.6,-3.2,0)@rz(s*10),1.8,5.4,6.2,c['torso'],r=0.9,pat=grooves([(1,-2.5)]))
    # --- busto
    W=root@tr(0,5,0)@ry(q['twist']*0.65)@rx(q['lean'])@rz(q['roll'])
    m.group().box(W@tr(0,4.2,0),8.0,5.2,6.2,'steel',r=2.0,pat=grooves([(1,-2.6),(1,0.2),(1,3.0)],0.38,-0.38))
    T=W@tr(0,20,0)
    m.group().box(T@tr(0,-0.5,0),12.2,11.6,8.8,c['torso'],r=3.0,tx=1.42,tz=1.12,pat=grooves([(1,-7.0)],0.3))
    # petto: piastra crema a V con il sole rosso
    m.group().box(T@tr(0,3.4,8.2)@rx(-7),11.2,6.2,2.6,c['chest'],r=1.6,tx=1.28,pat=grooves([(1,-2.4)],0.3))
    m.group().cyl(T@tr(0,2.4,11.0)@rx(83),5.7,1.4,c['trim'],b=0.5)
    m.group().ell(T@tr(0,2.4,11.6)@rx(-7),4.5,4.5,2.2+q['glow']*1.2,('plasma' if mag else 'core') if q['glow']>0.05 or mag else 'gem')
    for s in (-1,1):
        m.group().box(T@tr(s*9.4,-6.4,8.2)@rz(s*-16),3.4,1.9,1.6,'dark',r=0.6,pat=vents(1,1.5,-1.6,1.6))
        m.group().box(T@tr(s*8.6,11.2,1.5)@rz(s*8),6.4,1.5,7.6,c['neck'],r=0.8)          # spalline del collo
        # reattori sulla schiena
        m.group().cyl(T@tr(s*7.8,6,-12)@rz(s*-10)@rx(12),4.4,10.5,c['pack'],b=1.4,pat=grooves([(1,6.0),(1,-5.5)],0.4))
        m.group().cyl(T@tr(s*8.8,-5.6,-14.2)@rz(s*-10)@rx(12),3.4,2.6,'steel',b=0.5)
        wing(m,T,s,tipo,c)
    m.group().box(T@tr(0,3,-9.6),8.6,8.6,3.4,c['torso2'],r=1.2,pat=grooves([(0,0)]))
    # --- testa (il logo)
    N=T@tr(0,12.4,0); m.group().cyl(N@tr(0,0.8,0),4.2,2.4,'dark')
    Hd=N@tr(0,9.6,0.8)@ry(q['head'][0])@rx(-q['head'][1])@scale(1.12)
    m.group().box(Hd@tr(0,-0.6,-0.4),7.0,6.4,7.4,c['head'],r=3.2,tx=0.96); m.ell(Hd@tr(0,3.4,-0.6),7.1,6.2,7.7,c['head'],k=1.6)
    m.box(Hd@tr(0,-0.6,8.4),5.6,2.6,2.4,'dark',r=0.4,op=1)
    m.group().box(Hd@tr(0,-0.6,5.8),6.0,2.6,0.8,'dark',r=0.3)
    if mag: m.group().box(Hd@tr(0,-0.4,7.0),5.4,1.3,1.1,'eye' if q['eyes'] else 'dark',r=0.6)            # una visiera sola
    for s in (-1,1):
        if not mag: m.group().box(Hd@tr(s*3.1,-0.5,7.3)@rz(s*14)@ry(s*8),2.5,1.25,0.7,'eye' if q['eyes'] else 'dark',r=0.4)
        m.group().box(Hd@tr(s*4.0,2.9,6.4)@rz(s*15)@ry(s*20),4.4,1.15,2.0,c['brow'],r=0.5)      # sopracciglia
        m.group().cyl(Hd@tr(s*7.6,-1.2,-0.6)@rz(90),3.7,1.5,c['brow'],b=0.5)
        m.group().cyl(Hd@tr(s*9.0,-1.2,-0.6)@rz(90),2.6,0.9,c['neck'],b=0.4)
        horns(m,Hd,s,tipo,c)
    m.group().box(Hd@tr(0,-5.0,5.4)@rx(-8),3.7,2.9,3.2,'cream',r=0.9,tx=1.28,tz=1.05,pat=grooves([(0,0.0)],0.28,-0.3))
    for s in (-1,1): m.group().box(Hd@tr(s*5.4,-4.6,3.2)@ry(s*30),1.6,3.4,2.4,c['torso2'],r=0.7)
    m.group().cyl(Hd@tr(0,5.6,5.6)@rx(58),2.7,1.0,c['brow'],b=0.4)
    m.group().ell(Hd@tr(0,5.8,6.4)@rx(-32),2.1,2.1,1.3,'gem')
    m.group().box(Hd@tr(0,8.6,-1.6)@rx(-8),1.1,1.7 if tipo!='squadra' else 3.4,5.6,c['torso2'] if tipo!='squadra' else 'red',r=0.6)
    m=keep
    # --- braccia
    fists={}
    for s,a in ((-1,q['armL']),(1,q['armR'])):
        f,o,e,g=a; show=want('braccioL' if s<0 else 'braccioR'); mm=m; m=m if show else Model()
        S=T@tr(s*18.6,6.6,0)@rx(-f)@rz(s*o)@ry(-s*g)
        P=T@tr(s*19.6,8.0,0)@rx(-np.clip(f*0.3,-14,24))@rz(s*(o*0.45+4))
        m.group().box(P@tr(s*1.2,0.4,0),7.2,6.4,8.0,c['shoulder'],r=2.8,tx=0.86,tz=0.9,pat=grooves([(1,-3.4)],0.3))
        m.group().box(P@tr(s*1.6,-5.4,0),7.0,1.3,8.2,c['trim'],r=0.6)
        m.group().cyl(P@tr(s*8.4,0.6,0)@rz(90),3.6,0.9,c['brow'],b=0.4); m.group().cyl(P@tr(s*9.2,0.6,0)@rz(90),2.5,0.7,c['neck'],b=0.4)
        if mag: magnet(m,P,s)
        m.group().cyl(S@tr(0,-9.0,0),4.3,6.4,'steel',b=1.2,pat=grooves([(1,-2.5),(1,1.0)],0.35))
        E=S@tr(0,-16.0,0)@rx(-e)
        m.group().ell(E,4.9,4.9,4.9,'plasma' if mag else 'dark')
        if q['nofist'] and s<0:      # il pugno è partito
            m.group().cyl(E@tr(0,-4,0),3.4,1.6,'steel',b=0.5); m.group().ell(E@tr(0,-5.6,0),2.4,1.6,2.4,'core'); fists[s]=E[:3,3]; m=mm; continue
        m.group().box(E@tr(0,-9.4,0),6.4,8.4,6.8,c['arm'],r=2.4,tx=0.78,tz=0.78,pat=grooves([(1,-4.0),(1,4.6)],0.3))
        m.group().box(E@tr(s*5.2,-9.4,0),1.8,6.4,4.0,c['arm2'],r=0.8,tx=0.8,tz=0.7)
        m.group().box(E@tr(0,-17.4,0),7.0,1.5,7.4,c['belt'] if mag else 'cream',r=0.7)
        Fi=E@tr(0,-22.2,0)@ry(q['fistspin'])
        m.group().box(Fi,4.7,4.6,5.6,'steel',r=1.3,pat=grooves([(2,-2.6),(2,0),(2,2.6)],0.3,-0.3)); m.box(Fi@tr(-s*4.6,0.8,1.6),1.7,3.2,2.0,'steel',r=0.9,k=0.6)
        fists[s]=(Fi@[0,-4,0,1])[:3]; m=mm
    m.fists=fists; m.core=(T@[0,2.4,13,1])[:3]
    return m

def rocket(spin=0,black=False,tipo='titano'):
    """il pugno razzo in volo, verso destra (davanti = +z)"""
    m=Model(); c=TIPI[tipo]; mag=tipo=='modulare'
    E=rx(-90)@ry(spin)
    m.group().box(E@tr(0,9,0),6.4,8.4,6.8,c['arm'],r=2.4,tx=1.0,pat=grooves([(1,-4.0),(1,4.6)],0.3))
    for i in range(4): m.group().box(E@ry(i*90+45)@tr(7.4,11,0)@rz(-14),2.6,5.4,0.9,c['arm2'] if i%2 else c['trim'],r=0.4,tx=0.5)
    m.group().box(E@tr(0,0.6,0),7.0,1.5,7.4,'cream',r=0.7)
    m.group().box(E@tr(0,-4.4,0),4.9,4.8,5.6,'steel',r=1.3,pat=grooves([(2,-2.6),(2,0),(2,2.6)],0.3,-0.3))
    m.group().cyl(E@tr(0,17.6,0),4.2,1.4,'dark',b=0.4); m.group().ell(E@tr(0,18.6,0),3.0,1.8,3.0,'plasma' if mag else 'core')
    return m
