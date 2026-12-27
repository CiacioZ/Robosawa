"""engine.py - Dai modelli 3D (SDF) agli sprite in pixel art.
Ogni modello è una lista di solidi con un materiale; l'illuminazione si traduce in pochi toni
presi da una tavolozza dipinta a mano per ogni materiale, poi si puliscono i pixel isolati e
si tracciano i contorni. Si modella in pixel d'arte: 1 unità = 1 pixel."""
import ctypes, numpy as np, os
from numpy.ctypeslib import ndpointer

def _library():
    """compila sdf.c la prima volta (gcc o clang) nella cartella temporanea"""
    import subprocess, tempfile
    src = os.path.join(os.path.dirname(os.path.abspath(__file__)), "sdf.c")
    lib = os.path.join(tempfile.gettempdir(), "robosawa_sdf_%d.so" % int(os.path.getmtime(src)))
    if not os.path.exists(lib):
        base = ["cc", "-Ofast", "-march=native", "-shared", "-fPIC", src, "-o", lib, "-lm"]
        if subprocess.run(base + ["-fopenmp"], capture_output=True).returncode != 0:
            subprocess.run(base, check=True)     # senza OpenMP: un solo processore
    return ctypes.CDLL(lib)
_l = _library()
_f = ndpointer(np.float32, flags="C"); _i = ndpointer(np.int32, flags="C")
_l.render.argtypes = [_f, ctypes.c_int, _f] + [ctypes.c_float]*3 + [ctypes.c_int]*2 + [_f]*4 + [_i, _f, _f]

def rx(a): c,s=np.cos(np.radians(a)),np.sin(np.radians(a)); return np.array([[1,0,0,0],[0,c,-s,0],[0,s,c,0],[0,0,0,1]],float)
def ry(a): c,s=np.cos(np.radians(a)),np.sin(np.radians(a)); return np.array([[c,0,s,0],[0,1,0,0],[-s,0,c,0],[0,0,0,1]],float)
def rz(a): c,s=np.cos(np.radians(a)),np.sin(np.radians(a)); return np.array([[c,-s,0,0],[s,c,0,0],[0,0,1,0],[0,0,0,1]],float)
def tr(x=0,y=0,z=0): m=np.eye(4); m[:3,3]=(x,y,z); return m

class Model:
    """Solidi raggruppati: dentro un gruppo si fondono (k), tra gruppi c'è uno stacco netto."""
    def __init__(self): self.p=[]; self.g=0; self.sym=1.0
    def group(self): self.g+=1; return self
    def add(self, kind, M, a, mat, k=0.0, op=0, pat=None, bound=None):
        a=list(a)+[0]*(6-len(a))
        sc=float(np.linalg.norm(M[:3,0]))          # scala uniforme: passa alle misure
        if abs(sc-1)>1e-3:
            M=M.copy(); M[:3,:3]/=sc; n={0:3,1:4,2:3,3:3,4:2,5:4,6:3}[kind]; a=[v*sc if i<n else v for i,v in enumerate(a)]
        inv=np.linalg.inv(M)
        r=np.zeros(32,np.float32); r[0]=kind; r[1]=op; r[2]=k; r[4]=self.g; r[5:11]=a; r[12:24]=inv[:3].reshape(-1)
        c=M@np.array([0,0,0,1.0]); B=bound
        if kind==0: B=max(a[:3])
        elif kind==1: B=float(np.linalg.norm([a[0]*max(1,a[4]),a[1],a[2]*max(1,a[5])]))
        elif kind==2: B=a[2]/2+max(a[0],a[1]); c=M@np.array([0,a[2]/2,0,1.0])
        elif kind==3: B=float(np.hypot(a[0],a[1]))
        elif kind==4: B=a[0]+a[1]
        elif kind==5: B=float(np.hypot(max(a[0],a[1]),a[2]))+a[3]
        elif kind==6: B=float(np.hypot(a[0],a[1]/2))+a[2]; c=M@np.array([0,a[1]/2,0,1.0])
        r[24]=B; r[25:28]=c[:3]
        self.p.append((r,mat,pat)); return self
    def ell(self,M,rx_,ry_,rz_,mat,**k): return self.add(0,M,(rx_,ry_,rz_),mat,**k)
    def box(self,M,a,b,c,mat,r=1.0,tx=1.0,tz=1.0,**k): return self.add(1,M,(a,b,c,r,tx,tz),mat,**k)
    def cone(self,M,r1,r2,h,mat,**k): return self.add(2,M,(r1,r2,h),mat,**k)
    def cyl(self,M,r,h,mat,b=0.6,**k): return self.add(3,M,(r,h,b),mat,**k)
    def torus(self,M,R,r,mat,**k): return self.add(4,M,(R,r),mat,**k)
    def spike(self,M,r1,r2,h,mat,b=0.2,**k): return self.add(5,M@tr(0,h/2,0),(r1,r2,h/2,b),mat,**k)
    def fin(self,M,a,b,c,mat,t=0.3,**k): return self.add(6,M,(a,b,c,t),mat,**k)
    def limb(self,A,B,r1,r2,mat,**k):
        """cono tondo tra due punti"""
        A=np.asarray(A,float);B=np.asarray(B,float);d=B-A;h=np.linalg.norm(d);y=d/max(h,1e-6)
        t=np.array([0,0,1.0]) if abs(y[2])<0.9 else np.array([1.0,0,0]); x=np.cross(y,t); x/=np.linalg.norm(x); z=np.cross(x,y)
        M=np.eye(4); M[:3,0]=x;M[:3,1]=y;M[:3,2]=z;M[:3,3]=A; return self.cone(M,r1,r2,max(h,abs(r1-r2)+0.05),mat,**k)

def hexrgb(h): h=h.lstrip('#'); return np.array([int(h[i:i+2],16) for i in (0,2,4)],np.uint8)
class Mat:
    """ramp: dal più scuro (linea) al più chiaro; rim = luce del sole di taglio; glow = si illumina da sé"""
    def __init__(self,ramp,rim='#ffb45a',glow=False,spec=0.0,gain=1.0,bias=0.0):
        self.ramp=np.array([hexrgb(c) for c in ramp]); self.rim=hexrgb(rim); self.glow=glow; self.spec=spec; self.gain=gain; self.bias=bias

INK=hexrgb('#0d0b16')
def render(model,mats,W,H,anchor,view,key=(0.30,0.85,0.42),sun=(0.95,0.25,-0.15),ss=4,pitch=-6.0,rim=0.55,ink=INK,outline=True,ret_buf=False,zoom=1.0):
    """W×H pixel; anchor = (colonna, riga) del punto (0,0,0) (i piedi); view = gradi attorno all'asse verticale."""
    P=np.stack([p[0] for p in model.p]).astype(np.float32); P=np.ascontiguousarray(P)
    C=(rx(-pitch)@ry(view))[:3,:3]; cam=np.ascontiguousarray(C.reshape(-1).astype(np.float32))
    k=np.array(key,float);k/=np.linalg.norm(k); s=np.array(sun,float); s/=np.linalg.norm(s)
    w,h=W*ss,H*ss; nor=np.zeros((h,w,3),np.float32);dep=np.zeros((h,w),np.float32);lp=np.zeros((h,w,3),np.float32);pid=np.zeros((h,w),np.int32);ao=np.zeros((h,w),np.float32);sh=np.zeros((h,w),np.float32)
    _l.render(P,len(P),cam,-anchor[0]/zoom,-(H-anchor[1])/zoom,1.0/ss/zoom,w,h,np.array(k,np.float32),nor,dep,lp,pid,ao,sh)
    hit=pid>=0; names=sorted({p[1] for p in model.p}); mi={n:i for i,n in enumerate(names)}
    pm=np.array([mi[p[1]] for p in model.p]); pg=np.array([int(p[0][4]) for p in model.p])
    mat=np.where(hit,pm[np.where(hit,pid,0)],-1); grp=np.where(hit,pg[np.where(hit,pid,0)],-1)
    dk=nor@k.astype(np.float32); light=np.clip(dk*0.5+0.5,0,1)**1.35
    lit=light**1.25*(0.42+0.58*sh)*(0.35+0.65*ao)
    # disegni sulla superficie: linee dei pannelli, squame, placche
    for idx,(r,m,pat) in enumerate(model.p):
        if pat is None: continue
        sel=pid==idx
        if sel.any():
            out=pat(lp[sel],nor[sel]); 
            if isinstance(out,tuple):
                d,newm=out; mm=mat[sel]; 
                for nm,msk in newm: 
                    if nm not in mi: mi[nm]=len(names); names.append(nm)
                    mm[msk]=mi[nm]
                mat[sel]=mm
            else: d=out
            lit[sel]=np.clip(lit[sel]+d,0,1)
    M=[mats[n] for n in names]
    hv=k+np.array([0,0,1.0]); hv/=np.linalg.norm(hv); spec=np.clip(nor@hv.astype(np.float32),0,1)
    rimv=np.clip(nor@s.astype(np.float32),0,1)*np.clip(1-np.abs(nor[...,2]),0,1)**0.8*(0.35+0.65*ao)
    # riduzione a pixel d'arte
    def blk(a): return a.reshape(H,ss,W,ss,*a.shape[2:]).swapaxes(1,2).reshape(H,W,ss*ss,*a.shape[2:])
    bh=blk(hit);cov=bh.mean(-1);on=cov>=0.45
    bm=blk(mat);bl=blk(lit);bs=blk(spec);br=blk(rimv);bd=blk(dep);bg=blk(grp)
    n=len(names);cnt=np.stack([(bm==i).sum(-1) for i in range(n)],-1); dom=cnt.argmax(-1)
    sel=(bm==dom[...,None]); den=np.maximum(sel.sum(-1),1)
    L=(bl*sel).sum(-1)/den; S=(bs*sel).max(-1); R=(br*sel).sum(-1)/den; D=np.where(sel,bd,1e9).min(-1); D=np.where(on,D,1e9)
    gsel=np.where(sel,bg,-1).max(-1)
    img=np.zeros((H,W,4),np.uint8); tone=np.zeros((H,W),int)
    for i,m in enumerate(M):
        q=on&(dom==i); nt=len(m.ramp)-1
        t=np.clip((L*m.gain+m.bias)*nt*1.02+0.1,0,nt-0.01).astype(int)+1
        tone[q]=t[q]
    # via i pixel isolati: un tono diverso da tutti i vicini dello stesso materiale
    for _ in range(2):
        t=np.pad(tone,1); dm=np.pad(np.where(on,dom,-1),1,constant_values=-1); nb=[]
        for dy,dx in ((-1,0),(1,0),(0,-1),(0,1)): nb.append((t[1+dy:H+1+dy,1+dx:W+1+dx],dm[1+dy:H+1+dy,1+dx:W+1+dx]))
        same=np.stack([b==dom for _,b in nb]);tt=np.stack([a for a,_ in nb]); eq=(same&(tt==tone)).sum(0); have=same.sum(0)
        iso=on&(eq==0)&(have>=2); avg=np.where(have>0,np.round((tt*same).sum(0)/np.maximum(have,1)),tone).astype(int); tone=np.where(iso,avg,tone)
    line=np.zeros((H,W),bool); soft=np.zeros((H,W),bool)
    Dp=np.pad(D,1,constant_values=1e9);Gp=np.pad(np.where(on,gsel,-1),1,constant_values=-1)
    for dy,dx in ((-1,0),(1,0),(0,-1),(0,1)):
        dn=Dp[1+dy:H+1+dy,1+dx:W+1+dx];gn=Gp[1+dy:H+1+dy,1+dx:W+1+dx]
        line|=on&(gn>=0)&(gn!=gsel)&(D-dn>1.6); soft|=on&(gn>=0)&(gn==gsel)&(D-dn>4.5)
    for i,m in enumerate(M):
        q=on&(dom==i)
        if not q.any(): continue
        t=np.where(line|soft,0 if not m.glow else tone,tone); img[q,:3]=m.ramp[np.clip(t[q],0,len(m.ramp)-1)]
        if not m.glow:
            rr=q&(R>rim)&~line; img[rr,:3]=m.rim
            if m.spec>0: ss_=q&(S>1-0.02*m.spec)&~line&(L>0.35); img[ss_,:3]=m.ramp[-1]//2+np.array([255,255,250],np.uint8)//2
    img[on,3]=255
    if outline:
        a=np.pad(on,1); e=(a[:-2,1:-1]|a[2:,1:-1]|a[1:-1,:-2]|a[1:-1,2:])&~on; img[e]=(*ink,255)
    if ret_buf: return img,dict(on=on,dom=dom,names=names,depth=D)
    return img
