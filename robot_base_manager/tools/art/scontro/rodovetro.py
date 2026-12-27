"""rodovetro.py - Disegno a mano libera stile rodovetro anni '70-'80: forme piatte chiuse da una linea di
china, ombra netta senza sfumature, ciocche di capelli una per una. Si disegna in vettoriale e poi si riduce a
pixel scegliendo per ogni pixel il colore che lo riempie di più (la china ha la precedenza)."""
import numpy as np, cairo, math
class Tav:
    """una tavola di W×H pixel d'arte, disegnata S volte più fitta. Ogni forma ha un numero di colore."""
    def __init__(s,W,H,S=8,scala=1.0,ox=0.0,oy=0.0,rot=0.0,perno=(0,0)):
        s.W,s.H,s.S=W,H,S; s.L=np.zeros((H*S,W*S),np.uint8); s.M=(scala,ox,oy,rot,perno); s.lw=1.0; s.scala=scala
    def _ctx(s):
        sf=cairo.ImageSurface(cairo.FORMAT_A8,s.W*s.S,s.H*s.S); c=cairo.Context(sf); c.set_antialias(cairo.ANTIALIAS_NONE); k,ox,oy,rot,p=s.M
        c.scale(s.S,s.S); c.translate(ox,oy); c.scale(k,k); c.translate(*p); c.rotate(rot); c.translate(-p[0],-p[1]); return sf,c
    def _mask(s,sf): sf.flush(); return np.frombuffer(sf.get_data(),np.uint8).reshape(sf.get_height(),sf.get_stride())[:,:s.W*s.S]>127
    def traccia(s,c,pts,chiusa=True,t=0.5):
        """pts: 'x,y x,y! …' oppure lista; ! = punta. Le altre sono curve morbide."""
        P=punti(pts); n=len(P); c.new_path(); c.move_to(*P[0][0])
        def tan(i):
            if P[i][1] or (not chiusa and i in(0,n-1)): return (0,0)
            a,b=P[(i-1)%n][0],P[(i+1)%n][0]; return ((b[0]-a[0])*t,(b[1]-a[1])*t)
        for i in range(n if chiusa else n-1):
            a,b=P[i][0],P[(i+1)%n][0]; L=math.dist(a,b); ta,tb=tan(i),tan((i+1)%n)
            def lim(v): m=math.hypot(*v); k=min(1,1.1*L/m) if m>1e-6 else 0; return (v[0]*k/3,v[1]*k/3)
            ta,tb=lim(ta),lim(tb); c.curve_to(a[0]+ta[0],a[1]+ta[1],b[0]-tb[0],b[1]-tb[1],*b)
        if chiusa: c.close_path()
    def forma(s,pts,chiusa=True):
        sf,c=s._ctx(); s.traccia(c,pts,chiusa); c.set_source_rgba(1,1,1,1); c.fill(); return s._mask(sf)
    def linea(s,pts,w=1.0,chiusa=False):
        sf,c=s._ctx(); s.traccia(c,pts,chiusa); c.set_line_width(w); c.set_line_cap(cairo.LINE_CAP_ROUND); c.set_line_join(cairo.LINE_JOIN_ROUND); c.stroke(); return s._mask(sf)
    def ovale(s,x,y,a,b,rot=0): 
        sf,c=s._ctx(); c.save(); c.translate(x,y); c.rotate(math.radians(rot)); c.scale(a,b); c.arc(0,0,1,0,2*math.pi); c.restore(); c.fill(); return s._mask(sf)
    def sposta(s,m,dx,dy):
        k=s.scala*s.S; dx,dy=int(round(dx*k)),int(round(dy*k)); o=np.zeros_like(m); H,W=m.shape
        o[max(dy,0):H+min(dy,0),max(dx,0):W+min(dx,0)]=m[max(-dy,0):H-max(dy,0),max(-dx,0):W-max(dx,0)]; return o
    def metti(s,m,col): s.L[m]=col; return s
    def bordo(s,m,w):
        """il contorno di una forma, largo w pixel d'arte a cavallo del bordo"""
        if getattr(s,'piccolo',False): return np.zeros_like(m)      # in piccolo niente china: il contorno si fa dopo
        r=max(1,int(round(w*s.S/2))); out=m.copy(); inn=m.copy()
        for _ in range(r):
            a=out; out=a.copy(); out[1:]|=a[:-1]; out[:-1]|=a[1:]; out[:,1:]|=a[:,:-1]; out[:,:-1]|=a[:,1:]
            a=inn; inn=a.copy(); inn[1:]&=a[:-1]; inn[:-1]&=a[1:]; inn[:,1:]&=a[:,:-1]; inn[:,:-1]&=a[:,1:]
        return out&~inn
    def pixel(s,pal,china=1,soglia=0.42,vuoto=0.5):
        """riduce: colore più presente in ogni pixel; la china vince se copre almeno soglia"""
        S=s.S; B=s.L.reshape(s.H,S,s.W,S).transpose(0,2,1,3).reshape(s.H,s.W,-1); n=int(max(pal))+1; cnt=np.stack([(B==k).sum(-1) for k in range(n)],-1).astype(float)/(S*S)
        ink=cnt[...,china].copy(); c2=cnt.copy(); c2[...,china]*=0.6; best=c2.argmax(-1); best[ink>=soglia]=china; best[(cnt[...,0]>=vuoto)]=0
        out=np.zeros((s.H,s.W,4),np.uint8)
        for k,h in pal.items():
            if k: out[best==k]=[*(int(h[i:i+2],16) for i in(1,3,5)),255]
        return out,best
def punti(p):
    if not isinstance(p,str): return [(tuple(q[:2]),len(q)>2 and q[2]) for q in p]
    o=[]
    for w in p.split(): sh=w.endswith('!'); a,b=w.rstrip('!').split(','); o.append(((float(a),float(b)),sh))
    return o
