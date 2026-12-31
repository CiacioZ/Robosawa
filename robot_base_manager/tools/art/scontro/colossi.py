"""colossi.py - I cinque Colossi, grandi il doppio degli altri (2026-12-31). Nella scena si vede solo quello
che ci sta: in piedi le zampe, piegati il petto, crollati la testa. Ogni gigante si veste su uno scheletro
comune, di cui la posa dà bacino, mani e piedi; la Sfinge ne ha uno suo, a quattro zampe.
    python3 colossi.py      # anteprima delle tre posizioni"""
import numpy as np
from kit import *
import kaiju
from bestie import pal,ramp,gem,STEEL,SNOW,ICEFIRE,GREENFIRE,PINKFIRE,CYANFIRE,VIOLETFIRE
# bac: bacino (altezza, avanti, pendenza); bus: pendenza del busto; mani e piedi: (di lato, altezza, avanti)
POSE=dict(bac=(72,0,0),bus=4,testa=0,yaw=14,mL=(-42,64,12),mR=(43,61,2),pL=(-21,0,18),pR=(21,0,-19),jaw=6,glow=0,breath=0,tail=0,ginoc=0,dx=0)
def osso(A,B):
    """matrice in A con l'asse y verso B"""
    A,B=np.asarray(A,float),np.asarray(B,float); y=unit(B-A); t=V(0,0,1) if abs(y[2])<0.9 else V(0,1,0); x=unit(np.cross(y,t)); z=np.cross(x,y); M=np.eye(4); M[:3,0]=x; M[:3,1]=y; M[:3,2]=z; M[:3,3]=A; return M
class Ossa: pass
def scheletro(q,larg=30,torso=36,collo=26,br=(36,36),ga=(37,39)):
    o=Ossa(); D=V(0,0,q['dx']); y,z,p=q['bac']; o.B=tr(0,y,z+q['dx'])@rx(p); o.C=o.B@tr(0,torso,0)@rx(q['bus']-p); b=1+0.012*q['breath']; o.b=b
    o.T=o.C@tr(0,collo,6)@rx(-(q['bus'])*0.86-q['testa'])@ry(q['yaw']); o.S,o.E,o.M,o.A,o.G,o.P={}, {}, {}, {}, {}, {}
    for s,mn,pd in((-1,q['mL'],q['pL']),(1,q['mR'],q['pR'])):
        o.S[s]=at(o.C,s*larg,9,0); o.M[s]=V(*mn)+D; o.E[s]=ik(o.S[s],o.M[s],br[0],br[1],(s*0.9,-0.25,-0.7)); o.A[s]=at(o.B,s*15,-6,0); o.P[s]=V(pd[0],pd[1],pd[2])+D
        o.G[s]=ik(o.A[s],o.P[s]+V(0,9,0),ga[0],ga[1],(s*0.18,-0.4*q['ginoc']*(s>0),1)); o.G[s][1]=max(o.G[s][1],10)
    return o
def blocchi(m,A,B,r1,r2,n,mat,pat,k=0,sq=0.94,stagger=5,seed=0):
    """una fila di massi lungo un osso"""
    M=osso(A,B); h=np.linalg.norm(np.asarray(B,float)-np.asarray(A,float)); r=np.random.default_rng(seed)
    for i in range(n): t=(i+0.5)/n; R=r1+(r2-r1)*t; m.group().box(M@tr(0,h*t,0)@ry(r.uniform(-stagger,stagger)*3)@rz(r.uniform(-stagger,stagger)),R,h/n*0.56,R*sq,mat,r=R*0.26,tx=r.uniform(0.84,1.0),tz=r.uniform(0.84,1.0),pat=pat)
# ------------------------------------------------------------------ montagna
def granitor(q):
    m=Model(); o=scheletro(q); rk=rock(4.6,0.30); g=q['glow']; hot='fire'; r=np.random.default_rng(3); j=q['jaw']
    m.group().ell(o.B@tr(0,2,0),17,13,14,hot); m.group().ell(o.C@tr(0,2,0),24,18,16,hot)       # la lava che si vede tra i massi
    for x,y,z,a,b,c,sd in((-10,2,3,11,11,14,1),(11,1,2,11,12,14,2),(0,-8,6,9,8,11,3),(0,10,-4,15,7,12,4)): rr=np.random.default_rng(sd); m.group().box(o.B@tr(x,y,z)@rz(rr.uniform(-8,8))@ry(rr.uniform(-12,12)),a,b,c,'skin',r=4,tx=0.92,pat=rk)
    for x,y,z,a,b,c,sd in((-13,9,6,14.5,11,14,5),(14,9,5,14,11.5,14,6),(-9,-9,6,11,9,13,7),(10,-9,6,11,9,13,8),(0,18,-3,22,8,14,9),(-24,1,-4,9,13,12,10),(24,1,-4,9,13,12,11),(0,-20,3,13,6,11,12)): rr=np.random.default_rng(sd); m.group().box(o.C@tr(x,y,z)@rz(rr.uniform(-7,7))@ry(rr.uniform(-10,10)),a*o.b,b,c*o.b,'skin',r=4.4,tx=rr.uniform(0.86,1),tz=rr.uniform(0.86,1),pat=snowcap(rk,lim=0.80) if y>8 else rk)
    X=o.C@tr(0,0,20); m.group().ell(X,6.5+3*g,7.5+3*g,5,hot); [m.group().limb(at(X,0,0,0),at(X,10*np.cos(a),10*np.sin(a),-1),1.7,0.5,hot) for a in np.radians((20,95,160,215,290))]      # il cuore
    for s in(-1,1):
        m.group(); chain(m,[o.S[s],o.E[s],o.M[s]],[9,8,8],hot); m.group(); chain(m,[o.A[s],o.G[s],o.P[s]+V(0,8,0)],[11,10,10],hot)
        X=tr(*o.S[s])@rz(-s*12); m.group().box(X@tr(s*3,3,0),14,12,14,'plate',r=5,tx=0.84,tz=0.84,pat=snowcap(rk,lim=0.5))
        for i,(x,z,h) in enumerate(((-5,-3,15),(4,2,20),(1,-9,12))): P=X@tr(s*3+x,14,z); m.group().cyl(P@tr(0,2,0),1.4,3,'wood'); [m.group().spike(P@tr(0,3+k*h*0.24,0),h*0.29*(1-k*0.24),0.3,h*0.42,'pine',b=0.5) for k in range(3)]
        blocchi(m,o.S[s],o.E[s],11.5,11,2,'skin',rk,seed=20+s); m.group().box(tr(*o.E[s]),11.5,10,11.5,'plate',r=4,pat=rk); blocchi(m,o.E[s],o.M[s],12,14.5,2,'skin',rk,seed=30+s)
        H=osso(o.M[s],o.M[s]*2-o.E[s]); m.group().box(H@tr(0,3,0),15,11,14,'skin',r=5,tx=0.9,pat=rk); [m.group().box(H@tr((i-1.5)*7,14,6),3.4,6,5.4,'skin2',r=2.2,pat=rk) for i in range(4)]
        blocchi(m,o.A[s],o.G[s],14.5,14,2,'skin',rk,seed=40+s); m.group().box(tr(*o.G[s])@tr(0,0,4),13,11,12,'plate',r=4.4,tx=0.82,pat=rk); blocchi(m,o.G[s],o.P[s]+V(0,10,0),14,16,2,'skin',rk,seed=50+s)
        F=tr(*o.P[s]); m.group().box(F@tr(0,8,5),17,8,20,'skin',r=5,tx=0.86,tz=0.9,pat=snowcap(rk,lim=0.86)); [m.group().box(F@tr((i-1)*10.5,5,24),5,5,6,'skin2',r=2.4,pat=rk) for i in range(3)]
    Hd=o.T@scale(1.0); m.group().box(Hd,15,13,14,'skin',r=4.6,tx=0.9,pat=rk); m.group().box(Hd@tr(0,8,9)@rx(12),16,4.6,8,'plate',r=2.6,tx=0.9,pat=snowcap(rk,lim=0.7)); m.group().box(Hd@tr(0,14,-2),12,5,11,'plate',r=3,tx=0.7,tz=0.7,pat=snowcap(rk,lim=0.4))
    J=Hd@tr(0,-9,2)@rx(j*0.7); m.group().ell(Hd@tr(0,-8-j*0.10,9),10,2+j*0.16,6,hot); m.group().box(J@tr(0,-5,7),13,5.4,10,'skin2',r=3,tx=1.04,pat=rk); [m.group().box(J@tr((i-1.5)*5.6,1.6,14.6),1.9,3.0,1.8,'plate',r=0.7) for i in range(4)]
    for s in(-1,1): m.group().ell(Hd@tr(s*6.6,2.4,13.6)@rz(-s*14),4.0,2.0,2.2,'eye'); m.group().box(Hd@tr(s*17,2,-2)@rz(-s*18),4,9,7,'plate',r=2,tx=0.6,pat=rk)
    m.mouth=at(Hd,0,-9,14); m.parti=dict(zampa_a=o.P[-1]*0.42+o.G[-1]*0.58+V(0,0,12),zampa_b=o.P[1]*0.42+o.G[1]*0.58+V(0,0,12),corpo=at(o.C,0,2,18),braccia=o.M[-1]*0.4+o.E[-1]*0.6,testa=at(Hd,0,1,12)); return m
# ------------------------------------------------------------------ mare
def balenorr(q):
    m=Model(); o=scheletro(q,larg=32,torso=34,collo=30,br=(34,34)); g=q['glow']; j=q['jaw']; sk=spots(11,0.66); sk2=spots(8,0.72); ph=q['tail']*0.1; solchi=ribs(0,4.4,-0.26)
    m.group().ell(o.B@tr(0,2,-2),26,19,22,'skin',pat=sk); m.ell(o.C@tr(0,-4,-4),32*o.b,29,27*o.b,'skin',k=12,pat=sk); m.group().ell(o.B@tr(0,2,6),21,19,18,'belly',pat=solchi); m.ell(o.C@tr(0,-5,7),26*o.b,29,20*o.b,'belly',k=8,pat=solchi)
    def denti(M,x,y,z,r,a=0): m.group().spike(M@tr(x,y,z)@rz(a),r*1.35,r*0.75,r*1.3,'barn',b=0.5); m.group().ell(M@tr(x,y,z)@rz(a)@tr(0,r*1.25,0),r*0.52,r*0.3,r*0.52,'mouth')
    for s in(-1,1):
        m.group(); chain(m,[o.S[s],o.E[s],o.M[s]],[16,13,11],'skin',k=5,pat=sk2); H=osso(o.M[s],o.M[s]*2-o.E[s]); X=H@tr(0,14,0)@ry(80); m.group().ell(X,13,21,5.4,'skin2',pat=ribs(1,7,-0.14)); m.ell(X@tr(5,15,0)@rz(-24),8,15,4.2,'skin2',k=5)      # la pinna al posto della mano
        [m.group().ell(X@tr(9-i*2,-6+i*10,4.4),2.6,2.6,1.6,'barn') for i in range(3)]
        m.group(); chain(m,[o.A[s],o.G[s],o.P[s]+V(0,9,0)],[20,17.5,18],'skin',k=5,pat=sk2); m.group().ell(tr(*(o.P[s]+V(0,7,4))),22,9.5,23,'skin2',pat=sk2); [m.group().ell(tr(*(o.P[s]+V((i-1)*13,4.6,25-abs(i-1)*3))),6.4,5,6,'barn') for i in range(3)]
        X=osso(o.G[s],o.P[s]); denti(X,-12,10,8,4.4,60); denti(X,8,18,12,3.4,-30); denti(X,-4,-4,15,3.0,10); denti(osso(o.S[s],o.E[s]),s*9,12,8,3.6,-s*50)
        for i in range(3): m.group().torus(osso(o.G[s],o.P[s])@tr(0,14+i*6,0),17.6,1.2,'skin2')
    Hd=o.T@tr(0,2,2); m.group().ell(Hd@tr(0,6,-2),25,20,27,'skin',pat=sk); m.box(Hd@tr(0,7,20)@rx(6),19,11,17,'skin',r=9,tx=0.86,k=9,pat=sk)       # il capo della balena
    J=Hd@tr(0,-6,-4)@rx(j*0.42); m.group().ell(Hd@tr(0,-6-j*0.08,18),20,3+j*0.14,17,'mouth'); 
    if g>0.05: m.group().ell(Hd@tr(0,-7-j*0.08,20),16,2.4+j*0.12,15,'fire')
    m.group().ell(J@tr(0,-7,18),21.5,11,23,'belly',pat=solchi)
    for i in range(13): a=(i-6)*12.5; x,z=19*np.sin(np.radians(a)),20+17*np.cos(np.radians(a)); m.group().limb(at(Hd,x,0.6,z),at(Hd,x*0.98,-7.6-j*0.05,z+0.5),1.5,0.7,'fanoni')
    for s in(-1,1): m.group().ell(Hd@tr(s*21.6,-0.5,12)@ry(s*62),4.4,3.4,2.6,'skin2'); m.group().ell(Hd@tr(s*22.8,-0.5,13)@ry(s*62),2.7,2.0,2.0,'eye'); m.group().fin(Hd@tr(s*18,-8,2)@rz(s*118)@rx(-18),6,17,2.2,'skin2',t=0.3)
    denti(Hd,-9,17,22,4.6,8); denti(Hd,7,21,14,3.6,-6); denti(Hd,13,16,25,3.2,-20); denti(Hd,-15,16,10,3.4,24)
    S=Hd@tr(0,26,0); m.group().cyl(S,4.6,1.4,'skin2'); [m.group().limb(at(S,0,1,0),at(S,(i-2)*5.5,(15-abs(i-2)*3)*(0.7+0.3*np.sin(ph*2+i)),-1),2.3,1.2,'schiuma') for i in range(5)]      # lo sfiatatoio
    m.mouth=at(Hd,0,-7,34); m.parti=dict(zampa_a=o.P[-1]*0.45+o.G[-1]*0.55+V(0,0,15),zampa_b=o.P[1]*0.45+o.G[1]*0.55+V(0,0,15),corpo=at(o.C,0,-4,24),braccia=o.M[-1]*0.4+o.E[-1]*0.6,testa=at(Hd,0,4,30)); return m
# ------------------------------------------------------------------ sottosuolo
def idolith(q):
    m=Model(); o=scheletro(q,larg=33,torso=33,collo=27,br=(35,36)); g=q['glow']; j=q['jaw']; ph=q['tail']*0.1
    def greca(step=7.0):       # incisioni a scalini, con la luce dentro
        def f(p,n):
            u=np.where(np.abs(n[:,2])>0.6,p[:,0],p[:,2]); v=p[:,1]; a=((u+(np.floor(v/3.0)%2)*2.4)%step)<1.0; b=(v%6.0)<0.9; q_=a&(((v+1.0)%6.0)>1.6)|b&(((u)%step)<step*0.62); return np.where(q_,-0.32,0).astype(np.float32),[('glifi',a&(((v+1.0)%6.0)>1.6)&(np.floor(u/step)%3==0)&(np.abs(n[:,2])>0.6))]
        return f
    gr=greca(); st=rock(6.5,0.18)
    for i,(w,h,d) in enumerate(((23,7,19),(27,7,22),(31,7,25),(35,6.4,28))): m.group().box(o.C@tr(0,-26+i*13.2,0),w*o.b,h,d*o.b,'skin',r=1.4,pat=gr if i%2 else st)          # la piramide rovesciata a gradoni
    m.group().box(o.C@tr(0,22,-1),30,5,22,'plate',r=1.2,pat=st); m.group().box(o.B@tr(0,-1,0),21,11,18,'skin',r=1.6,pat=st); m.group().box(o.B@tr(0,-4,16),9,10,4,'gold',r=1.2,pat=grooves([(1,0),(1,5)],0.6))
    X=o.C@tr(0,1,26*o.b); m.group().cyl(X@rx(90),12,5,'gold',b=1.0); m.group().ell(X@tr(0,0,3),7.6+2*g,7.6+2*g,4,'fire' if g>0.05 else 'eye'); [m.group().spike(X@rz(a)@tr(0,12,1),2.6,0.5,6.5,'gold') for a in range(0,360,45)]       # il sole sul petto
    for s in(-1,1):
        m.group().box(tr(*o.S[s])@rz(-s*6)@tr(s*3,2,0),15,13,16,'plate',r=1.6,tx=0.88,tz=0.88,pat=gr); m.group().box(tr(*o.S[s])@rz(-s*6)@tr(s*3,16,0),11,2.6,12,'gold',r=0.8)
        for A,B,r1,r2 in((o.S[s],o.E[s],10.5,11),(o.E[s],o.M[s],12,13.5)): M=osso(A,B); h=np.linalg.norm(B-A); m.group().box(M@tr(0,h*0.55,0),(r1+r2)/2,h*0.42,(r1+r2)/2,'skin',r=1.4,tx=r2/r1*0.96,tz=r2/r1*0.96,pat=gr)
        m.group().ell(tr(*o.E[s]),11,11,11,'gold',pat=ribs(1,4,-0.25)); H=osso(o.M[s],o.M[s]*2-o.E[s]); m.group().cyl(H@tr(0,-5,0),14.4,2.6,'gold',b=0.6); m.group().box(H@tr(0,7,0),14,9,13,'plate',r=1.8,pat=st); [m.group().box(H@tr((i-1.5)*7,18,5),3.1,6.4,4.6,'skin',r=1.0) for i in range(4)]
        for A,B,r1,r2 in((o.A[s],o.G[s],14.5,14),(o.G[s],o.P[s]+V(0,8,0),15,17.5)): M=osso(A,B); h=np.linalg.norm(B-A); m.group().box(M@tr(0,h*0.54,0),(r1+r2)/2,h*0.43,(r1+r2)/2,'skin',r=1.6,tx=r2/r1*0.98,tz=r2/r1*0.98,pat=gr)
        m.group().ell(tr(*o.G[s])@tr(0,0,3),14,13,13,'gold',pat=ribs(1,4.4,-0.25)); F=tr(*o.P[s]); m.group().box(F@tr(0,6,4),19,6.4,22,'plate',r=1.4,tx=0.9,tz=0.9,pat=st); m.group().box(F@tr(0,13.6,0),16.4,2.4,17,'gold',r=0.8); [m.group().box(F@tr((i-1)*12,4.4,25),4.8,4,4.6,'skin',r=1.0) for i in range(3)]
        r=np.random.default_rng(6+s); [m.group().ell(tr(*(o.G[s]*t+o.P[s]*(1-t)))@tr(r.uniform(-12,12),r.uniform(-4,4),13),r.uniform(4,7),r.uniform(3,5),3.4,'moss',pat=rock(3,0.3)) for t in(0.25,0.62)]
    Hd=o.T; m.group().box(Hd@tr(0,2,0),17,17,12,'skin',r=2.6,tx=0.94,pat=st); M=Hd@tr(0,1,11)          # la maschera
    m.group().box(M@tr(0,1,1),14.5,15,4,'plate',r=3.0,tx=0.92); m.group().box(M@tr(0,9.4,5.4)@rx(8),14,2.4,3.2,'gold',r=0.8); m.group().box(M@tr(0,1.6,6),2.8,6.6,3.0,'gold',r=0.9,tx=0.5)
    for s in(-1,1): m.group().box(M@tr(s*7.4,4.6,4.6),4.4,2.8,1.6,'mouth',r=0.6); m.group().box(M@tr(s*7.4,4.4,5.6),3.4,1.5,1.2,'eye',r=0.5); m.group().cyl(Hd@tr(s*19,0,3)@rz(90),6.4,4,'gold',b=1.0); m.group().ell(Hd@tr(s*22.6,0,3),2.4,3.4,3.4,'glifi')
    m.group().box(M@tr(0,-9-j*0.06,4.4),9.4,2.6+j*0.09,2.6,'mouth',r=0.8); 
    if g>0.05: m.group().box(M@tr(0,-9-j*0.06,5.4),8,2+j*0.08,2,'fire',r=0.6)
    for u in(-1,1): [m.group().box(M@tr((i-2)*3.9,-9-j*0.06+u*(1.8+j*0.08),6.4),1.5,1.5,1.2,'tooth',r=0.3) for i in range(5)]
    for i in range(7): a=(i-3)*17; m.group().box(Hd@tr(0,12,-3)@rz(-a)@tr(0,16-abs(i-3)*1.2,0),4.0,13-abs(i-3)*1.2,2.4,('glifi2','gold','plate')[i%3],r=1.0,tx=1.5)         # il copricapo di piume di pietra
    m.mouth=at(M,0,-9,6); m.parti=dict(zampa_a=o.P[-1]*0.45+o.G[-1]*0.55+V(0,0,14),zampa_b=o.P[1]*0.45+o.G[1]*0.55+V(0,0,14),corpo=at(o.C,0,1,26),braccia=o.M[-1]*0.4+o.E[-1]*0.6,testa=at(M,0,2,5)); return m
# ------------------------------------------------------------------ spazio
def saturnox(q):
    m=Model(); o=scheletro(q,larg=36,torso=30,collo=36,br=(34,36)); g=q['glow']; j=q['jaw']; ph=q['tail']*0.1; W=o.C@tr(0,-3,0)@rz(12)
    def fasce(p,n):      # le fasce del pianeta, mosse dal vento
        v=p[:,1]+1.6*np.sin(p[:,0]*0.16+p[:,2]*0.12+ph*0.5); k=np.floor(v/5.2)%4; return np.zeros(len(p),np.float32),[('fascia1',k==1),('fascia2',k==3),('macchia',((p[:,0]+13)/9)**2+((p[:,1]+9)/4.6)**2<1)]
    m.group().ell(W,34*o.b,33*o.b,34*o.b,'skin',pat=fasce)
    Rg=W@rx(-13+2*np.sin(ph))@rz(4)      # l'anello
    for R,r_,mt in((47,2.4,'anello'),(53,3.0,'anello2'),(59.5,2.2,'anello')): 
        for i in range(30): a0,a1=np.radians(i*12),np.radians(i*12+12.6); m.group() if i==0 else None; m.limb(at(Rg,R*np.sin(a0),0,R*np.cos(a0)),at(Rg,R*np.sin(a1),0,R*np.cos(a1)),r_,r_,mt,k=0.8)
    for i in range(7): a=np.radians(i*51+q['tail']*1.4); m.group().ell(tr(*at(Rg,56*np.sin(a),2.6*np.sin(i*2.0),56*np.cos(a)))@ry(i*40),3.6+(i%3),3.0+(i%2),3.4,'luna',pat=rock(2.6,0.3))
    cr=lambda sz: (lambda p,n:(rock(sz,0.24)(p,n)))
    def lune(A,B,r1,r2,n,seed):
        r=np.random.default_rng(seed)
        for i in range(n): t=(i+0.5)/n; P=np.asarray(A)*(1-t)+np.asarray(B)*t; R=r1+(r2-r1)*t; m.group().ell(tr(*P)@ry(r.uniform(0,90)),R,R*0.96,R,'luna',pat=cr(4.2)); 
    for s in(-1,1):
        m.group(); chain(m,[o.S[s],o.E[s],o.M[s]],[6,6,6],'fire'); m.group(); chain(m,[o.A[s],o.G[s],o.P[s]+V(0,8,0)],[8,8,8],'fire')       # l'energia che tiene insieme le lune
        m.group().ell(tr(*o.S[s]),15,14.5,15,'plate',pat=ribs(1,5,-0.24)); lune(o.S[s]*0.72+o.E[s]*0.28,o.E[s],10.5,11,2,3+s); lune(o.E[s],o.M[s],12,14,2,7+s); H=osso(o.M[s],o.M[s]*2-o.E[s]); m.group().cyl(H@tr(0,-3,0),14,3,'plate',b=0.8); m.group().ell(H@tr(0,8,0),14,12.5,13,'luna',pat=cr(4.2)); [m.group().ell(H@tr((i-1.5)*7,19,5),3.8,6.0,4.4,'skin2') for i in range(4)]
        lune(o.A[s],o.G[s],15,15.5,2,13+s); m.group().torus(osso(o.G[s],o.P[s]),16,3.4,'plate'); lune(o.G[s]*0.8+o.P[s]*0.2,o.P[s]+V(0,13,0),16,17.5,2,17+s); m.group().ell(tr(*(o.P[s]+V(0,7,4))),20,9.6,22,'plate',pat=ribs(2,6,-0.22)); [m.group().ell(tr(*(o.P[s]+V((i-1)*12,5,24-abs(i-1)*3))),5.6,5,5.4,'skin2') for i in range(3)]
        for (x,yy,z,rr) in((-9,-2,12,4.0),(5,4,14,3.2),(1,-9,14,2.6)): X=tr(*(o.G[s]*0.45+o.P[s]*0.55+V(x,yy+4,z))); m.group().torus(X@rx(78),rr,1.1,'cratere'); m.group().ell(X@tr(0,0,-0.6),rr*0.8,rr*0.8,1.4,'cratere')
    Hd=o.T; m.group().ell(Hd,17,16.5,16.5,'luna',pat=cr(5)); [ (m.group().torus(Hd@tr(x,y,z)@ry(np.degrees(np.arctan2(x,z)))@rx(78),r_,1.1,'cratere')) for x,y,z,r_ in((-9,8,12,3.6),(10,9,9,3.0),(-12,-4,11,2.6),(6,13,8,2.2))]
    m.group().box(Hd@tr(0,3.6,13.6)@rx(6),13,2.4,4,'plate',r=1.4,tx=0.9); K=Hd@tr(0,-8-j*0.05,12.6); m.group().box(K,8.0,1.4+j*0.10,3.6,'buio',r=1.0); [m.group().spike(K@tr((i-2)*3.0,u*(1.2+j*0.09),2.6)@rz(180 if u>0 else 0),1.1,0.2,2.6,'tooth') for i in range(5) for u in(-1,1)]
    if g>0.05: m.group().ell(K@tr(0,0,1.4),7,1.4+j*0.11,4.4,'fire')
    for s in(-1,1): m.group().ell(Hd@tr(s*6.4,0.0,14.6)@rz(-s*12),4.0,2.2,2.2,'eye'); m.group(); chain(m,[at(Hd,*v) for v in bez((s*13,8,0),(s*30,14,2),(s*24,36,8),6)],lambda t:5.4*(1-t)+0.6,'plate',k=1.4)          # corna a falce di luna
    for i in range(5): m.group().spike(Hd@tr((i-2)*4.6,15-abs(i-2)*1.6,2)@rz(-(i-2)*14),2.6,0.4,9-abs(i-2)*1.6,'anello')
    m.mouth=at(K,0,0,5); m.parti=dict(zampa_a=o.P[-1]*0.45+o.G[-1]*0.55+V(0,0,14),zampa_b=o.P[1]*0.45+o.G[1]*0.55+V(0,0,14),corpo=at(W,0,3,32),braccia=o.M[-1]*0.4+o.E[-1]*0.6,testa=at(Hd,0,0,14)); return m
# ------------------------------------------------------------------ deserto: la sfinge, a quattro zampe
def sfingor(q):
    """bac: groppa (altezza, avanti, pendenza); mL/mR: zampe davanti; pL/pR: zampe dietro"""
    m=Model(); D=V(0,0,q['dx']); y,z,p=q['bac']; g=q['glow']; j=q['jaw']; ph=q['tail']*0.1; b=1+0.012*q['breath']; G=tr(0,y,z+q['dx'])@rx(p); C=G@tr(0,3,58); ar=rock(8,0.12); str_=stripes(9,0.46,'blu',1,0.0)
    m.group().ell(G,24,23,27,'skin',pat=ar); m.ell(G@tr(0,1,28),23,21*b,30,'skin',k=12,pat=ar); m.ell(C,26*b,27*b,24,'skin',k=12,pat=ar); m.group().ell(G@tr(0,-9,28),17,14,34,'belly',pat=ribs(2,7,-0.2))
    for i in range(6): m.group().box(G@tr(0,22+2*np.sin(i),-14+i*13)@rx(-10),7.5-abs(i-3)*0.8,3,5,'gold',r=1.2,tx=0.7)
    X=C@tr(0,-1,19); [m.group().torus(X@tr(0,13-i*2,2-i*1.0)@rx(58),17+i*4.4,2.5,('gold','blu','rosso','gold')[i]) for i in range(4)]; m.group().ell(X@tr(0,-13,9),6.0+2*g,6.0+2*g,4,'fire' if g>0.05 else 'eye')     # il pettorale
    for s,mn,pd in((-1,q['mL'],q['pL']),(1,q['mR'],q['pR'])):
        A=at(C,s*17,-9,2); P=V(*mn)+D; K=ik(A,P+V(0,8,0),30,33,(s*0.12,-0.2,-1 if q['ginoc']<0.5 else 1)); K[1]=max(K[1],10); m.group().limb(A,K,17.5,13,'skin',pat=ar); m.limb(K,P+V(0,8,0),13,12.5,'skin',k=4,pat=ar); M=osso(K,P); m.group().cyl(M@tr(0,18,0),14.4,3.4,'gold',b=0.8); m.group().cyl(M@tr(0,23.4,0),14.0,1.8,'blu',b=0.6)
        m.group().ell(tr(*(P+V(0,7,5))),15.5,8.6,19,'skin2',pat=ar); [m.group().ell(tr(*(P+V((i-1.5)*8,5.4,19-abs(i-1.5)*2))),5.0,5.2,7.4,'skin2') for i in range(4)]; [m.group().spike(tr(*(P+V((i-1.5)*8,3.4,25-abs(i-1.5)*2)))@rx(100),1.9,0.3,6,'claw') for i in range(4)]
        A=at(G,s*16,-6,-6); P=V(*pd)+D; H=P+V(0,20,-13); K=ik(A,H,32,24,(s*0.2,0.1,1)); K[1]=max(K[1],12); m.group().ell(tr(*(A*0.6+K*0.4)),14,22,20,'skin',pat=ar); m.limb(A,K,17,13,'skin',k=5,pat=ar); m.limb(K,H,12.5,9,'skin',k=4,pat=ar); m.limb(H,P+V(0,8,0),9,9.4,'skin',k=3,pat=ar); m.group().cyl(osso(H,P)@tr(0,6,0),11,3,'gold',b=0.7)
        m.group().ell(tr(*(P+V(0,6.6,6))),14.4,8,18,'skin2',pat=ar); [m.group().ell(tr(*(P+V((i-1.5)*7.4,5,19-abs(i-1.5)*2))),4.6,4.8,6.6,'skin2') for i in range(4)]
    T0=at(G,0,8,-24); pts=bez(T0,T0+V(0,-6,-34),T0+V(6*np.sin(ph),34+4*np.sin(ph),-46),8); m.group(); chain(m,pts,lambda t:6.4-2.4*t,'skin',k=2,pat=ar); m.group().ell(tr(*pts[-1]),8,10,8,'blu',pat=fur(0.3,1.6))
    N=C@tr(0,20,12)@rx(-p*0.9-q['testa']); m.group().limb(at(C,0,12,8),at(N,0,10,4),19,15,'skin',pat=ar); Hd=N@tr(0,24,6)@ry(q['yaw']); fas=stripes(6.4,0.5,'blu',1,0.0)
    m.group().ell(Hd,15,17,15,'viso'); m.ell(Hd@tr(0,-9,5),11,8.4,10,'viso',k=5)
    m.group().ell(Hd@tr(0,7,-5),20,16.5,18,'gold',pat=fas); m.box(Hd@tr(0,-8,18),40,14.6,13,'gold',r=0.5,op=1)       # il copricapo a righe
    for s in(-1,1): X=Hd@tr(s*17.5,-9,1)@rz(s*10); m.group().box(X,6.8,18,7.4,'gold',r=2.6,tx=0.72,pat=fas); m.group().ell(Hd@tr(s*6.2,1.8,13.4)@rz(-s*8),4.4,2.5,2.0,'mouth'); m.group().ell(Hd@tr(s*6.0,1.8,14.6)@rz(-s*8),3.0,1.7,1.4,'eye'); m.group().limb(at(Hd,s*9.8,1.6,12.4),at(Hd,s*14,-2.4,7),0.9,0.5,'mouth')
    m.group().box(Hd@tr(0,13,10)@rx(10),17,2.4,5,'gold',r=1.0); m.group(); chain(m,[at(Hd,0,14,15),at(Hd,0,22,19),at(Hd,0,28,14)],[3.2,2.8,2.2],'blu',k=1); m.group().ell(Hd@tr(0,28,17),3.6,3.0,4.4,'gold')         # il serpente sulla fronte
    m.group().fin(Hd@tr(0,-2.6,14.4)@rx(12),2.2,6.4,3.2,'viso',t=0.4); K=Hd@tr(0,-9.4-j*0.05,12.4); m.group().ell(K,6.4,1.1+j*0.12,3.6,'mouth'); [m.group().limb(at(K,s*4.2,1.0+j*0.1,2.4),at(K,s*4.2,-3.4+j*0.06,3.2),1.2,0.3,'tooth') for s in(-1,1)]
    if g>0.05: m.group().ell(K@tr(0,0,1),5,1+j*0.1,3,'fire')
    m.group().spike(Hd@tr(0,-15.5-j*0.10,11)@rx(172),3.4,2.6,15,'blu',b=0.8,pat=ribs(1,3.4,-0.3))          # la barba
    m.mouth=at(K,0,0,4); L_=V(*q['mL'])+D; R_=V(*q['pL'])+D; m.parti=dict(zampa_a=L_+V(0,26,8),zampa_b=R_+V(0,30,2),corpo=at(C,0,-8,26),braccia=at(G,-24,0,30),testa=at(Hd,0,1,14)); return m
MODELS=dict(granitor=granitor,balenorr=balenorr,idolith=idolith,saturnox=saturnox,sfingor=sfingor)
# --- le tre posizioni
PIEDI=dict(POSE)
GINOCCHIO=dict(POSE,bac=(28,-20,16),bus=24,testa=-4,ginoc=1,mL=(-44,9,50),mR=(42,32,30),pL=(-25,0,24),pR=(21,2,-62),jaw=14)
TERRA=dict(POSE,bac=(25,-46,66),bus=64,testa=26,ginoc=1,yaw=10,mL=(-48,8,44),mR=(50,8,26),pL=(-24,3,-118),pR=(24,3,-112),jaw=16)
S_PIEDI=dict(POSE,bac=(78,-30,0),testa=0,mL=(-19,0,42),mR=(19,0,20),pL=(-18,0,-36),pR=(18,0,-58),jaw=4,yaw=16)
S_GINOCCHIO=dict(S_PIEDI,bac=(54,-30,17),testa=0,mL=(-25,2,64),mR=(25,2,40),ginoc=0,jaw=12)
S_TERRA=dict(S_PIEDI,bac=(27,-34,4),testa=-12,mL=(-24,0,74),mR=(24,0,66),pL=(-28,0,-22),pR=(28,0,-26),jaw=16)
def pose(kind): return (S_PIEDI,S_GINOCCHIO,S_TERRA) if kind=='sfingor' else (PIEDI,GINOCCHIO,TERRA)
GOLD=('#4a2408','#8a4a0c','#cc7e14','#f4b430','#ffde72','#fffac8')
PAL=dict(
 granitor=pal(('#1c1a22','#34323c','#54525c','#7c7a80','#a8a6a4','#dad6cc'),('#141219','#26242c','#403e47','#605e66','#86848a','#b2b0ae'),('#1c1a22','#34323c','#54525c','#7c7a80','#a8a6a4','#dad6cc'),('#2a2018','#524030','#86684a','#b8946a','#dcbf94','#f6e6c8'),eye='#ffd23a',snow=SNOW,plate=('#23262e','#3e444e','#626a72','#8c949a','#b6bcbc','#e2e4de'),wood=('#1e120e','#3c241a','#624028','#8c6240','#b88c60','#dcb88c'),pine=('#0a1e1c','#12382e','#1e5a40','#348252','#62ac68','#a4d48c')),
 balenorr=pal(('#0c1a30','#183454','#2a567e','#467fa4','#74aac2','#b6dae0'),('#0a1426','#122642','#204264','#346688','#548ea8','#88bac8'),('#4a5670','#7e8ca2','#b2bec8','#dce4e4','#f6f8f2','#ffffff'),('#2c1a2c','#5a3650','#926074','#c49090','#e8c0ac','#ffe8cc'),eye='#ffe23a',fire=CYANFIRE,barn=('#3a4438','#5e6c56','#8c9a78','#b8c49c','#dce4c0','#f8fae4'),fanoni=('#3a2a1c','#6a5032','#a08250','#d0b47c','#f0dcac','#fff8dc'),schiuma=('#4a8ab0','#7cbcd8','#aee2ee','#d6f6f8','#f2ffff','#ffffff')),
 idolith=pal(('#22261c','#3e4632','#646c4e','#8e9470','#bab896','#e6e2c4'),('#1a1d16','#2e3426','#4c533c','#6e7456','#98987a','#c4c2a2'),('#22261c','#3e4632','#646c4e','#8e9470','#bab896','#e6e2c4'),GOLD,eye='#3affc0',fire=GREENFIRE,plate=('#2a2a2c','#48484a','#6c6c68','#969488','#c0bcaa','#e8e4d2'),gold=GOLD,moss=('#10261a','#1c4426','#306a2c','#589434','#90c048','#cce67c'),glifi=ramp('#1ae0a0','#2af0b0','#5affc8','#8affda','#c8ffee','#ffffff',glow=True),glifi2=('#0c4a54','#127a80','#20aaa4','#52d4c0','#a0f4dc','#e8fff4')),
 saturnox=pal(('#4a2430','#7e4640','#b87850','#e4ac70','#f8d8a0','#fff6dc'),('#1a1630','#302a50','#4e4676','#766ea0','#a8a0c8','#dcd6f0'),('#4a2430','#7e4640','#b87850','#e4ac70','#f8d8a0','#fff6dc'),('#2a1a4a','#4a2e80','#7450b8','#a07ee0','#ceb2f8','#f4e8ff'),eye='#5af0ff',fire=VIOLETFIRE,fascia1=('#3a1a34','#6a3050','#a05268','#d0807e','#f0b49c','#ffe4cc'),fascia2=('#5a3a2c','#94683c','#cc9c54','#f2cc80','#ffeeb8','#ffffe8'),macchia=('#4a0e24','#8a1e34','#c83a44','#f06a5a','#ffa688','#ffdcc4'),
   anello=('#3a3060','#5e529a','#8e80cc','#bcaeec','#e4daff','#ffffff'),anello2=('#2a4a6a','#3e7a9e','#62aecc','#98d8ea','#d2f6fc','#ffffff'),buio=('#0a0616','#120a24','#1c1036','#2a184a','#3c2464','#523480'),luna=('#1e1c30','#38364e','#5a5872','#84829a','#b0aec0','#e0dee6'),cratere=('#141222','#282640','#44425e','#66647e','#8e8ca2','#b8b6c6'),plate=('#1c1238','#362260','#5a3a94','#8660c4','#b694e8','#e8d4ff')),
 sfingor=pal(('#4a3018','#7e5628','#b48644','#dcb46c','#f4d89c','#fff4d4'),('#3a2412','#66431e','#966c34','#c09656','#e0bc80','#f6e0b4'),('#5a4024','#8e6c40','#c09c66','#e4c890','#f8e6bc','#fffaea'),GOLD,eye='#4affe8',fire=CYANFIRE,gold=GOLD,blu=('#0c1c4a','#163a84','#245cc0','#4688ec','#86baff','#d0e8ff'),rosso=('#4a0a12','#861220','#c2222a','#ec4640','#ff8468','#ffc8a8'),viso=('#4a2c1c','#805030','#b67e4c','#dcae78','#f4d6a8','#fff4dc')),
)
VIEW=dict(granitor=-46,balenorr=-44,idolith=-40,saturnox=-40,sfingor=-56)
ZOOM=dict(granitor=2.05,balenorr=2.05,idolith=2.05,saturnox=2.0,sfingor=2.0)
LUCE=dict(granitor=0.62,idolith=0.66)      # sulle facce piatte il sole di taglio colorerebbe tutto: soglia più alta
# --- le animazioni: per ogni posizione le stesse, col suffisso _1 (piegato) e _2 (crollato)
def mescola(a,b,t):
    return {k:(tuple(u+(v-u)*t for u,v in zip(a[k],b[k])) if isinstance(a[k],tuple) else a[k]+(b[k]-a[k])*t) for k in a}
def passi(keys):
    """[posa, (n, posa, curva), …] → fotogrammi"""
    out=[]; cur=keys[0]
    for n,p,e in keys[1:]:
        for i in range(1,n+1): t=i/n; out.append(mescola(cur,p,{'lin':t,'out':1-(1-t)**2,'in':t*t,'io':t*t*(3-2*t)}[e]))
        cur=p
    return out
def respiro(b,n=4,**k):
    out=[]
    for i in range(n):
        a=2*np.pi*i/n; s=np.sin(a); c=np.sin(a-0.9); q=dict(b); q.update(breath=s,tail=10*s,bac=(b['bac'][0]+1.0*s,b['bac'][1],b['bac'][2]),testa=b['testa']+1.5*c,jaw=b['jaw']+2*c)
        for m_ in('mL','mR'):
            if b[m_][1]>12: q[m_]=(b[m_][0],b[m_][1]+1.6*c,b[m_][2]+1.0*s)
        for kk,v in k.items(): q[kk]=v(s) if callable(v) else v
        out.append(q)
    return out
def anims(kind):
    A={}; P=pose(kind); sf=kind=='sfingor'
    # colpo con la mano: indietro, poi giù addosso al Robot; pestone: solo in piedi
    SU=[dict(bac=(76,-34,-4),mR=(20,46,46),jaw=26,testa=-6),dict(bac=(54,-36,12),mR=(25,40,62),jaw=30),dict(mR=(26,34,74),jaw=30,testa=-20)] if sf else [dict(bus=-8,mR=(52,104,-26),jaw=26,testa=-8),dict(bus=10,mR=(52,86,-14),jaw=30),dict(bus=54,testa=20,mR=(56,46,40),jaw=34)]
    GIU=[dict(bac=(72,-22,5),mR=(8,4,86),jaw=36,testa=10),dict(bac=(50,-24,20),mR=(12,2,98),jaw=36,testa=6),dict(mR=(12,2,104),jaw=36,testa=2)] if sf else [dict(bac=(66,8,10),bus=40,mR=(16,18,80),jaw=36,testa=4),dict(bac=(28,-14,20),bus=42,mR=(14,10,88),jaw=38),dict(bus=70,testa=28,mR=(18,8,86),jaw=40)]
    HIT=[dict(bac=(77,-40,-3),testa=-14,jaw=30),dict(bac=(56,-40,12),testa=-14,jaw=32),dict(bac=(29,-40,2),testa=-22,jaw=34)] if sf else [dict(bac=(74,-8,-4),bus=-8,testa=-12,jaw=30),dict(bac=(30,-28,8),bus=8,testa=-14,jaw=32),dict(bac=(27,-54,58),bus=50,testa=12,jaw=36)]
    CAR=[dict(glow=0.6,jaw=16),dict(glow=0.6,jaw=18,testa=-6 if sf else -8),dict(glow=0.6,jaw=20)] if sf else [dict(glow=0.6,bus=-6,mL=(-52,92,6),mR=(54,90,0),jaw=16),dict(glow=0.6,bus=12,mL=(-52,66,20),mR=(52,64,16),jaw=20,testa=-8),dict(glow=0.6,bus=56,testa=18,jaw=24)]
    for i,suf in enumerate(('','_1','_2')):
        b=P[i]; su,giu,hit,car=(dict(b,**d[i]) for d in(SU,GIU,HIT,CAR))
        if i>0: A[('si_piega','crolla')[i-1]]=(passi([P[i-1],(3,dict(b,jaw=40,bac=(b['bac'][0]-3,b['bac'][1],b['bac'][2])),'in'),(1,b,'out')]),9,0)
        A['idle'+suf]=(respiro(b),4,1); A['carica_carica'+suf]=(passi([b,(3,su,'out')]),9,0); A['carica'+suf]=(passi([su,(2,giu,'in'),(1,dict(giu,jaw=20),'out')]),14,0)
        A['accumulo'+suf]=(respiro(car,3,glow=lambda s:0.75+0.25*s),5,1); A['colpito'+suf]=(passi([b,(1,hit,'out'),(1,mescola(b,hit,0.6),'io')]),12,0)
    b=P[0]; al,gi=((dict(mL=(-19,34,62),jaw=20),dict(mL=(-19,0,66),bac=(74,-26,4),jaw=30)) if sf else (dict(pL=(-22,34,30),bus=-4,jaw=20),dict(pL=(-22,0,40),bac=(68,4,6),bus=14,jaw=30)))
    A['pestone_carica']=(passi([b,(2,dict(b,**al),'out')]),9,0); A['pestone']=(passi([dict(b,**al),(1,dict(b,**gi),'in'),(1,dict(b,**dict(gi,jaw=12)),'out')]),12,0)
    f=P[2]; giu_=dict(f,bac=(18,-30,2),testa=16,jaw=30,mL=(-34,0,60),mR=(34,0,56),glow=0) if sf else dict(f,bac=(16,-52,72),bus=78,testa=34,jaw=34,mL=(-52,6,34),mR=(54,6,18),glow=0)
    A['sconfitto']=(passi([dict(f,**HIT[2]),(4,giu_,'in')]),7,0); return A
def build(kind,p={}): return MODELS[kind](dict(POSE,**p))
if __name__=='__main__':
    from PIL import Image; from engine import render; import sys
    for k in sys.argv[1:] or MODELS:
        S=Image.new('RGBA',(1080,240),(96,108,140,255)); [S.alpha_composite(Image.fromarray(render(build(k,p),PAL[k],360,240,(210,214),VIEW[k],pitch=3,zoom=ZOOM[k]*0.7,rim=LUCE.get(k,0.42),sun=(-0.95,0.25,-0.15),key=(-0.25,0.85,0.45),ss=2)),(i*360,0)) for i,p in enumerate(pose(k))]; S.save(f'out/{k}_prova.png')
