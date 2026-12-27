"""anims.py - Le animazioni: pose chiave e quanti fotogrammi mettere per arrivarci."""
import numpy as np, robot, kaiju
def mix(a,b,t,base):
    out={}
    for k in base:
        x=a.get(k,base[k]);y=b.get(k,base[k])
        if k in('nofist',): out[k]=y if t>0.5 else x
        elif isinstance(base[k],tuple): out[k]=tuple(u+(v-u)*t for u,v in zip(x,y))
        else: out[k]=x+(y-x)*t
    return out
def frames(keys,base):
    """keys = [posa, (n, posa, curva), ...]"""
    out=[mix(keys[0],keys[0],0,base)]; cur=keys[0]
    for n,p,e in keys[1:]:
        for i in range(1,n+1):
            t=i/n; t={'lin':t,'out':1-(1-t)**2,'in':t*t,'io':t*t*(3-2*t)}[e]; out.append(mix(cur,p,t,base))
        cur=p
    return out
def loop(f,n): return [f(2*np.pi*i/n) for i in range(n)]
B=robot.POSE
def idle(a):
    s=np.sin(a); c=np.sin(a-0.7)
    return dict(lift=0,armL=(-6+2*c,20+1.5*s,34+3*c,20),armR=(14+2*c,20+1.5*s,40+3*c,0),lean=1.5*s,head=(-22,2-2*c),legL=(-10-0.8*s,13,6+2.4*s),legR=(16+1.0*s,12,14+2.4*s))
WIND=dict(twist=-34,lean=6,armL=(-44,26,96,0),armR=(58,16,72,0),legL=(-22,14,12),legR=(28,12,34),head=(8,0))
PUNCH=dict(twist=34,lean=12,armL=(88,4,2,0),armR=(-30,30,80,0),legL=(-30,14,10),legR=(36,12,40),head=(-44,2))
CHG=dict(lean=-6,armL=(-28,44,64,0),armR=(-20,44,64,0),legL=(-12,17,12),legR=(18,16,22),head=(-20,-4),glow=0.6)
BEAM=dict(lean=8,armL=(-46,52,40,0),armR=(-38,52,40,0),legL=(-24,17,12),legR=(28,16,34),head=(-20,4),glow=1.0)
GUARD=dict(lean=8,armL=(44,-20,98,0),armR=(58,-14,92,0),legL=(-18,15,20),legR=(22,14,34),head=(-20,-6),twist=6)
DODGE=dict(lean=-24,armL=(-20,48,40,0),armR=(36,44,50,0),legL=(26,12,58),legR=(-2,12,34),head=(-20,14),lift=18,roll=0)
HIT=dict(lean=-26,armL=(36,46,30,0),armR=(44,40,24,0),legL=(-26,12,6),legR=(6,12,16),head=(-34,18),twist=-14,lift=1)
RISE=dict(lean=-8,armL=(150,24,18,0),armR=(150,24,18,0),legL=(-10,16,6),legR=(14,14,12),head=(-20,14),glow=0.8)
WIN=dict(lean=-4,armL=(-10,28,60,0),armR=(158,14,10,0),legL=(-10,14,4),legR=(14,13,10),head=(-24,14))
KNEE=dict(lean=26,armL=(30,14,20,0),armR=(20,20,40,0),legL=(10,12,96),legR=(78,10,92),head=(-18,-24))
ROBOT={ # nome: (fotogrammi, fps, ciclo)
 'idle':(loop(idle,8),7,1),
 'maglio_carica':(frames([idle(0),(4,WIND,'out')],B),14,0),
 'maglio':(frames([WIND,(3,PUNCH,'in'),(1,dict(PUNCH,nofist=1),'lin'),(2,dict(PUNCH,nofist=1,lean=8,lift=0.5),'out')],B),16,0),
 'raggio_carica':(frames([idle(0),(4,CHG,'out')],B),12,0),
 'raggio':(frames([CHG,(3,BEAM,'out')],B),16,0),
 'scudo':(frames([idle(0),(3,GUARD,'out')],B),16,0),
 'evasione':(frames([idle(0),(2,dict(GUARD,armL=(10,24,40,0),armR=(20,24,40,0),legL=(10,13,60),legR=(40,12,66)),'out'),(3,DODGE,'out')],B),16,0),
 'colpito':(frames([idle(0),(2,HIT,'out'),(2,dict(HIT,lean=-18,lift=0),'io')],B),14,0),
 'finale':(frames([idle(0),(4,RISE,'out')],B),10,0),
 'vittoria':(frames([idle(0),(4,WIN,'out')],B),12,0),
 'ko':(frames([HIT,(4,KNEE,'in')],B),10,0),
}
K=kaiju.POSE
def kidle(a):
    s=np.sin(a);c=np.sin(a-0.8)
    return dict(breath=s,crouch=0.8+0.8*s,lean=1.5*s,head=2*c,jaw=9+4*c,armL=(26+4*c,20,62+4*s),armR=(34+4*s,20,70+4*c),tail=10*np.sin(a),wing=8*s)
KROAR=dict(lean=-12,head=16,jaw=40,armL=(118,34,60),armR=(126,34,52),legL=(12,2),legR=(-16,2),tail=-14,wing=26,crouch=2)
KCLAW=dict(lean=30,head=-8,jaw=34,armL=(62,-8,14),armR=(86,-6,20),legL=(34,3),legR=(-34,2),tail=16,wing=-20,crouch=7,dx=6)
KINH=dict(lean=-14,head=22,jaw=14,armL=(6,38,80),armR=(6,38,80),legL=(8,3),legR=(-14,2),tail=-10,wing=16,crouch=3,glow=0.7,breath=2.5)
KFIRE=dict(lean=16,head=-2,jaw=44,armL=(-10,46,60),armR=(-6,46,60),legL=(20,4),legR=(-22,3),tail=14,wing=30,crouch=5,glow=1.0)
KGUARD=dict(lean=14,head=-12,jaw=4,armL=(74,-16,96),armR=(82,-12,92),legL=(14,5),legR=(-14,5),tail=20,wing=-34,crouch=9)
KHIT=dict(lean=-24,head=26,jaw=36,armL=(60,44,30),armR=(50,48,34),legL=(18,2),legR=(-20,2),tail=-20,wing=20,crouch=2)
KDEAD=dict(lean=44,head=-30,jaw=30,armL=(40,16,10),armR=(48,18,16),legL=(16,8),legR=(-10,8),tail=8,wing=-40,crouch=20)
def kacc(a):
    d=dict(KINH); s=np.sin(a); d.update(glow=0.75+0.25*s,breath=2.5+s,jaw=12+5*s,lean=-13+1.5*s); return d
BOSS={
 'idle':(loop(kidle,8),6,1),
 'carica_carica':(frames([kidle(0),(4,KROAR,'out')],K),10,0),
 'carica':(frames([KROAR,(4,KCLAW,'in'),(1,dict(KCLAW,lean=34,jaw=26),'out')],K),16,0),
 'raffica_carica':(frames([kidle(0),(4,KINH,'out')],K),10,0),
 'raffica':(frames([KINH,(3,KFIRE,'out')],K),16,0),
 'accumulo':(loop(kacc,4),7,1),
 'guardia':(frames([kidle(0),(3,KGUARD,'out')],K),12,0),
 'colpito':(frames([kidle(0),(2,KHIT,'out'),(1,dict(KHIT,lean=-18),'io')],K),14,0),
 'sconfitto':(frames([KHIT,(5,KDEAD,'in')],K),9,0),
}
