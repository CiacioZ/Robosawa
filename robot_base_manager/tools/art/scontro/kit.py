"""kit.py - Pezzi comuni per costruire mostri di forme diverse: catene, zampe, teste, ali, motivi."""
import numpy as np
from engine import *
from robot import grooves, scale
from kaiju import scales, ribs, ramp, COMMON

V=lambda *a: np.array(a,float)
def at(M,*p): return (M@np.array([*p,1.0]))[:3]
def unit(v): v=np.asarray(v,float); return v/max(np.linalg.norm(v),1e-6)
def bez(P0,P1,P2,n):
    P0,P1,P2=map(np.asarray,(P0,P1,P2)); return [(1-t)**2*P0+2*t*(1-t)*P1+t*t*P2 for t in np.linspace(0,1,n+1)]
def chain(m,pts,r,mat,k=2.0,pat=None):
    """tubo che segue i punti; r = raggi (uno per punto) o funzione di t"""
    n=len(pts)-1; R=[r(i/n) for i in range(n+1)] if callable(r) else r
    for i in range(n): m.limb(pts[i],pts[i+1],R[i],R[i+1],mat,k=k,pat=pat)
def ik(a,b,l1,l2,bend):
    a,b=np.asarray(a,float),np.asarray(b,float); d=b-a; D=np.clip(np.linalg.norm(d),0.1,l1+l2-0.05); u=unit(d); x=(l1*l1-l2*l2+D*D)/(2*D); h=np.sqrt(max(l1*l1-x*x,0)); p=np.asarray(bend,float)-u*np.dot(bend,u); return a+u*x+unit(p)*h
def leg(m,hip,foot,l1,l2,bend,r,mat,mat2=None,claw=None,toes=3,toe=5.0,k=2.5,pat=None,pat2=None,spread=3.0,flat=True):
    """zampa: coscia, stinco, piede con gli artigli. r = (anca, ginocchio, caviglia)"""
    mat2=mat2 or mat; kn=ik(hip,foot,l1,l2,bend); kn[1]=max(kn[1],r[1]+0.4); m.group().limb(hip,kn,r[0],r[1],mat,pat=pat); m.limb(kn,foot,r[1]*0.96,r[2],mat2 if flat is None else mat,k=k,pat=pat)
    if toes:
        for i in range(toes):
            t=(i-(toes-1)/2); A=np.asarray(foot)+[t*spread,-r[2]*0.35,toe*0.7]; m.limb(np.asarray(foot)+[t*spread*0.4,0,0],A,r[2]*0.8,r[2]*0.62,mat2,k=1.5)
            if claw: m.group().limb(A+[0,0.2,1],A+[t*0.5,-r[2]*0.3,toe*0.95],r[2]*0.42,0.35,claw)
    return kn
def horn(m,M,P0,P1,P2,r,mat,tip=0.3,n=4,k=0.8):
    p=[at(M,*x) for x in bez(P0,P1,P2,n)]; m.group(); chain(m,p,lambda t:r*(1-t)+tip,mat,k=k)
def head(m,Hd,q,W=6.2,H=4.0,L=8.6,skull=8.4,teeth=5,tooth=1.0,eye=(6.0,4.9,6.4),es=1.0,brow=True,nose=True,sk=None,under='skin2',flat=1.0,taper=0.74):
    """testa con muso, mandibola, denti e occhi. L = mezza lunghezza del muso"""
    j=q['jaw']; m.group()
    m.ell(Hd@tr(0,3.0,-1.5),skull,skull*0.9*flat,skull*1.12,'skin',pat=sk); m.box(Hd@tr(0,1.6,1+L)@rx(4),W,H*flat,L,'skin',r=min(W,H)*0.66,tx=taper,k=4.5,pat=sk)
    if brow:
        for s in(-1,1): m.ell(Hd@tr(s*(eye[0]-0.6),eye[1]+2.5*es,eye[2]-1.8)@rz(s*-16)@rx(6),3.4*es,1.9*es,5.2*es,'skin2',k=1.6)
    J=Hd@tr(0,-1.4,1.0)@rx(j); m.group().box(Hd@tr(0,-2.2,L*0.9)@rx(j*0.45),W*0.86,1.7+j*0.06,L*0.94,'mouth',r=1.0)
    if q['glow']>0.05: m.group().ell(Hd@tr(0,-2.6-j*0.04,L*1.05),W*0.74,1.5+j*0.07,L*0.85,'fire')
    m.group().box(J@tr(0,-3.8,L*0.86),W*0.9,H*0.56,L,under,r=1.8,tx=1.05,pat=sk); m.ell(J@tr(0,-2.2,-1.0),skull*0.86,H*1.1,5.4,under,k=3,pat=sk)
    for s in(-1,1):
        m.group().ell(Hd@tr(s*eye[0],eye[1],eye[2])@ry(s*24)@rz(s*-20),2.5*es,1.25*es,2.5*es,'eye')
        for i in range(teeth):
            z=2.6+i*(2*L-3.4)/max(teeth-1,1)*0.86+0.6; x=W*(0.86-0.05*i); m.group().limb(at(Hd,s*x,-1.4,z),at(Hd,s*x*0.98,-1.4-3.0*tooth*(1.5 if i==teeth-1 else 1),z+0.5),1.2*tooth**0.5,0.3,'tooth')
            if i<teeth-1: m.group().limb(at(J,s*x*0.94,-1.9,z+1.4),at(J,s*x*0.94,0.6+tooth,z+1.5),1.05*tooth**0.5,0.3,'tooth')
        if nose: m.group().ell(Hd@tr(s*W*0.36,H*0.9+1.4,2*L-0.4),0.9,0.7,0.8,'mouth')
    return J
def membrane(m,R0,s,root,elbow,fing,mat='wing',bone='skin',sag=0.24,thick=1.0,arm=3.0,dens=4.5):
    """ala di pelle: braccio, dita e membrana tesa tra le dita. Punti nel riferimento R0"""
    P=lambda v:at(R0,*v); m.group().limb(P(root),P(elbow),arm,arm*0.7,bone)
    for v in fing: m.group().limb(P(elbow),P(v),arm*0.55,0.5,bone)
    m.group(); el=np.asarray(elbow,float)
    for a0,a1 in zip(fing[:-1],fing[1:]):
        a0,a1=np.asarray(a0,float),np.asarray(a1,float); n=max(6,int(np.linalg.norm(a1-a0)/dens))
        for u in np.linspace(0,1,n):
            v=a0*(1-u)+a1*u; v=el+(v-el)*(1-sag*np.sin(np.pi*u)); m.limb(P(el),P(v),thick,thick*0.8,mat,k=1.6)
# --- motivi della pelle
def spots(sz=6.0,th=0.62,mat='skin2',seed=0):
    def f(p,n):
        u=p[:,0]*0.8+p[:,2]*0.9; v=p[:,1]+0.2*p[:,2]; a=np.sin(u/sz*2.1+seed)+np.sin(v/sz*2.4+1.7*seed)+np.sin((u+v)/sz*1.5+seed*0.6)+0.6*np.sin((u-v)/sz*3.1)
        return np.zeros(len(p),np.float32),[(mat,a>th*2)]
    return f
def stripes(step=9.0,w=0.42,mat='skin2',ax=1,wave=0.4,ph=0.0):
    def f(p,n):
        o=[p[:,1],p[:,2]][ax==1] ; q=((p[:,ax]+wave*np.abs(p[:,0])+1.2*np.sin(o*0.5)+ph)%step)<step*w; return np.zeros(len(p),np.float32),[(mat,q)]
    return f
def fur(d=0.22,sz=1.6):
    def f(p,n):
        u=p[:,0]*1.0+p[:,2]*0.9; v=p[:,1]; c=np.floor(u/sz+0.6*np.sin(v*0.22)); h=np.sin(c*91.7+np.floor((v+c*3.1)/6.5)*47.3)*4375.5; h-=np.floor(h); return ((h-0.5)*2*d).astype(np.float32)
    return f
def rock(sz=5.0,d=0.26):
    base=scales(sz,d)
    def f(p,n): return base(p,n)+np.where(n[:,1]>0.6,0.10,0).astype(np.float32)
    return f
def stars(mat='star',dens=0.035,sz=2.0):
    def f(p,n):
        a=np.floor((p[:,0]+p[:,2]*0.7)/sz)*127.1+np.floor(p[:,1]/sz)*311.7+np.floor(p[:,2]/sz)*74.7; h=np.sin(a)*43758.5; h-=np.floor(h); return np.zeros(len(p),np.float32),[(mat,h<dens)]
    return f
def spiral(step=5.0,turn=1.0,d=-0.4,w=0.36):
    def f(p,n): a=np.arctan2(p[:,2],p[:,0])/(2*np.pi); return np.where(((p[:,1]/step+a*turn)%1)<w,d,0).astype(np.float32)
    return f
def folds(sz=4.6,d=-0.42):
    def f(p,n):
        u=p[:,0]+2.0*np.sin(p[:,1]*0.45+p[:,2]*0.2);v=p[:,2]+2.2*np.sin(p[:,0]*0.5); q=np.abs(np.sin(u/sz*np.pi)+0.9*np.sin(v/sz*np.pi+1.3*np.sin(u*0.4)))<0.24; q|=np.abs(p[:,0])<0.55; return np.where(q,d,0).astype(np.float32)
    return f
def snowcap(base=None,mat='snow',lim=0.55):
    def f(p,n):
        d=np.zeros(len(p),np.float32) if base is None else base(p,n); new=[]
        if isinstance(d,tuple): d,new=d
        return d,new+[(mat,n[:,1]+0.12*np.sin(p[:,0]*1.3+p[:,2])>lim)]
    return f
