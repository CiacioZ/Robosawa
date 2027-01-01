"""terreno.py - Tutto quello che sta attorno alle stanze: superficie e sottosuolo dei cinque Biomi, zone
scavate, corridoi, porte, scale, ascensori, crepe, acqua, parassiti, squarci."""
import numpy as np, sys, json, os
from PIL import Image
from backdrop import fbm,hx,grad,save
from engine import *
from stanze import T,G,COM,CW,CH,TRAVE,FONDO,hz,St,pannelli,mattonelle
from robot import grooves,vents
BAY=np.array([[0,8,2,10],[12,4,14,6],[3,11,1,9],[15,7,13,5]])/16-0.47
def bay(h,w): return np.tile(BAY,(h//4+1,w//4+1))[:h,:w]
SUPH=48; BIO=['montagna','sottomarino','geofront','stazione','fortezza']; DIM=[(16,8)]*4+[(14,6)]
def cellule(w,h,passo,seed,sx=1.0):
    """massi: per ogni pixel, il centro più vicino e quanto manca al bordo"""
    r=np.random.default_rng(seed); gx,gy=int(w/passo)+3,int(h/passo*sx)+3; px=(np.arange(gx)[None,:]-1+r.random((gy,gx)))*passo; py=(np.arange(gy)[:,None]-1+r.random((gy,gx)))*passo/sx; Y,X=np.mgrid[0:h,0:w]
    P=np.stack([px.ravel(),py.ravel()],1); d=((X[...,None]-P[:,0])**2+((Y[...,None]-P[:,1])*sx)**2)**0.5 if w*h*len(P)<3e8 else None
    if d is None:
        out=np.zeros((h,w,3)); 
        for y0 in range(0,h,52): out[y0:y0+52]=_c(X[y0:y0+52],Y[y0:y0+52],P,sx)
        return out[...,0].astype(int),out[...,1],out[...,2],P
    o=np.sort(d,-1); return d.argmin(-1),o[...,1]-o[...,0],o[...,0],P
def _c(X,Y,P,sx): d=((X[...,None]-P[:,0])**2+((Y[...,None]-P[:,1])*sx)**2)**0.5; i=np.argpartition(d,1,-1)[...,:2]; a=np.take_along_axis(d,i,-1); a.sort(-1); return np.stack([d.argmin(-1),a[...,1]-a[...,0],a[...,0]],-1)
def massi(w,h,passo,seed,ramp,cont=0.0,sx=1.5):
    """parete di roccia: massi sfaccettati con luce da sopra"""
    i,e,d0,P=cellule(w,h,passo,seed,sx); Y,X=np.mgrid[0:h,0:w].astype(float); r=np.random.default_rng(seed+1); b=r.random(len(P)); nx,ny=(X-P[i,0]),(Y-P[i,1]); l=0.42-0.030*ny*1.4/ (passo/22)-0.010*nx/(passo/22)+0.22*(b[i]-0.5)+0.20*(fbm(X/9,Y/7,seed,4)-0.5)+cont; l=np.where(e<1.2,l-0.26,l); l=np.where((e>=1.2)&(e<2.4)&(ny<0),l+0.12,l); return np.floor((l+bay(h,w)*0.05).clip(0,0.99)*len(ramp)).astype(int)
def colora(t,ramp): return np.dstack([np.array([hx(c) for c in ramp])[t],np.full(t.shape,255.0)])
def scurisci(a,k): a[...,:3]*=k[...,None]; return a
def sotto(b):
    W,H=DIM[b][0]*CW,DIM[b][1]*CH; Y,X=np.mgrid[0:H,0:W].astype(float); r=np.random.default_rng(40+b)
    if b==0:
        R=['#14161c','#1e2129','#2a2e37','#383d47','#494f5a','#5d646f','#767e88']; a=colora(massi(W,H,34,3,R),R); q=np.sin(Y/19.0+2.2*fbm(X/90,Y/60,5,3)); s=(np.abs(q-0.2)<0.05); a[s,:3]=a[s,:3]*0.7+hx('#8a94a4')*0.3
        for _ in range(26): cr(a,r.integers(20,W-20),r.integers(30,H-20),r,('#3a7c9c','#6cc4dc','#c8f4ff'))
        a=scurisci(a,1.0-0.38*Y/H)
    elif b==1:
        t=np.floor((Y/H+bay(H,W)*0.05).clip(0,0.99)*14)/13; a=np.dstack([grad([(0,'#1f7ea8'),(0.3,'#14587f'),(0.65,'#0c3558'),(1,'#081c36')],t),np.full((H,W),255.0)]); ray=np.clip(np.sin((X+Y*0.55)/46.0)+0.5*np.sin((X+Y*0.55)/17.0+1)-0.75,0,1)*np.clip(1-Y/(H*0.7),0,1); ray=np.floor((ray+bay(H,W)*0.12).clip(0,1)*5)/5; a[...,:3]+=hx('#5cc8e0')*(ray*0.30)[...,None]
        top=H-26-22*fbm(np.arange(W)/60.0,np.zeros(W),3,4); R=['#0a1a2c','#102840','#183a54','#245068','#356a7c']; m=massi(W,H,20,8,R); k=Y>top[None,:]; a[k]=colora(m,R)[k]
        for _ in range(60):
            x=r.integers(4,W-4); y0=int(top[x]); c=[('#1c5c4c','#2f8a64'),('#7c2c54','#c4507c'),('#a8582c','#e8904c')][r.integers(0,3)]; hh=r.integers(8,30)
            for j in range(hh): xx=int(x+2.2*np.sin(j*0.35+x)); a[max(y0-j,0),xx%W,:3]=hx(c[j%5>2]); a[max(y0-j,0),(xx+1)%W,:3]=hx(c[0])
        for _ in range(26):          # pesci in branco
            x,y=r.integers(20,W-20),r.integers(20,int(H*0.8)); c=hx(['#e8b04c','#8cd8e8','#e87c5c'][r.integers(0,3)])
            for j in range(r.integers(2,6)): xx,yy=x+r.integers(-14,14),y+r.integers(-7,7); a[yy%H,(xx)%W,:3]=c; a[yy%H,(xx+1)%W,:3]=c; a[yy%H,(xx+2)%W,:3]=c*0.8; a[(yy-1)%H,(xx+3)%W,:3]=c*0.6; a[(yy+1)%H,(xx+3)%W,:3]=c*0.6
        for _ in range(90): x,y=r.integers(2,W-2),r.integers(2,H-2); a[y,x,:3]=a[y,x,:3]*0.4+hx('#a8ecf8')*0.6
    elif b==2:
        w=Y+16*fbm(X/110,Y/70,4,4)+4*np.sin(X/23.0); band=np.floor(w/38.0).astype(int); PAL=[['#1c120e','#2a1b14','#3a271b','#4d3524','#62472f','#7c5c3c'],['#1a100e','#291813','#3b231a','#523123','#6c422d','#88583a'],['#18130f','#261e17','#382c20','#4c3d2b','#645138','#7e6948'],['#170f12','#25171a','#372326','#4e3233','#684442','#845a52']]; a=np.zeros((H,W,4)); a[...,3]=255
        for k in range(4): R=PAL[k]; m=massi(W,H,(24,32,20,28)[k],11+k,R,sx=(1.4,1.1,1.8,1.3)[k]); q=band%4==k; a[q,:3]=colora(m,R)[q,:3]
        e=(w%38.0)<1.4; a[e,:3]*=0.62
        for _ in range(9): fossile(a,r.integers(40,W-60),r.integers(60,H-40),r)
        for _ in range(22): cr(a,r.integers(20,W-20),r.integers(H//3,H-16),r,('#7c3c9c','#b86ce0','#f0c8ff') if r.random()<0.5 else ('#a86c1c','#e8b440','#fff0a8'))
        g=np.clip((Y-(H-70))/70,0,1); vena=np.abs(fbm(X/64,Y/30,21,3)-0.5)<0.011*(0.25+g*1.7); v=vena&(Y>H-88); a[v,:3]=hx('#ff8a30'); a[...,:3]=a[...,:3]*(1-0.30*Y/H)[...,None]+hx('#ff5a20')*(np.floor((g+bay(H,W)*0.1).clip(0,1)*6)/6*0.20)[...,None]; a[v,:3]=hx('#ffb050')
    elif b==3:
        a=np.zeros((H,W,4)); a[...,3]=255; n=fbm(X/150+fbm(X/90,Y/90,4,3),Y/110,9,5); v=np.floor(((n-0.44)*2.6+bay(H,W)*0.07).clip(0,0.99)*7)/6; a[...,:3]=grad([(0,'#05060f'),(0.4,'#0d0f26'),(0.7,'#241844'),(1,'#4c2a60')],v)
        for _ in range(700): x,y=r.integers(1,W-1),r.integers(1,H-1); c=hx(['#8ea4cc','#ffffff','#ffe0b8','#a8d8ff'][r.integers(0,4)])*(0.45+0.55*r.random()); a[y,x,:3]=c; (r.random()<0.06) and a.__setitem__((slice(y-1,y+2),x,slice(0,3)),c*0.7)
        # il traliccio dove si montano i moduli
        for gx in range(0,W,CW): a[:,max(gx-1,0):gx+1,:3]=hx('#3a4458'); a[:,min(gx+1,W-1),:3]=hx('#1c2232')
        for gy in range(0,H,CH): a[max(gy-1,0):gy+1,:,:3]=hx('#3a4458'); a[min(gy+1,H-1),:,:3]=hx('#1c2232')
        for gx in range(0,W,CW):
            for gy in range(0,H,CH):
                if (gx//CW+gy//CH)%2==0:
                    for j in range(CH): a[gy+j,min(gx+int(j*CW/CH),W-1),:3]=hx('#28304a')
                a[max(gy-2,0):gy+3,max(gx-2,0):gx+3,:3]=hx('#56627c'); a[gy:gy+1,gx:gx+1,:3]=hx('#e85a3c') if (gx//CW*3+gy//CH)%5==0 else hx('#8a98b0')
    else:
        s=Model(); 
        for i in range(DIM[4][0]):
            for j in range(DIM[4][1]): pass
        a=colora(np.full((H,W),2),['#10161e','#1a222c','#242e3a','#32404e']); y=(Y%CH); x=(X%CW); a[(x<1)|(y<1),:3]=hx('#141b24'); a[(x==1)|(y==1),:3]=hx('#3a4858'); n=fbm(X/14,Y/14,4,3)>0.62; a[n,:3]*=0.86
        for gx in range(0,W,CW*2):
            for gy in range(0,H,CH): ing(a,gx+30+(gy//CH%2)*52,gy+26,r)
    return a
def cr(a,x,y,r,c):
    H,W=a.shape[:2]
    for _ in range(r.integers(2,5)):
        h=r.integers(5,12); w=r.integers(2,4); dx=r.integers(-6,7); s=r.uniform(-0.4,0.4)
        for j in range(h):
            ww=max(1,int(w*(1-j/h)+0.6)); xx=int(x+dx+s*j)
            for i in range(-ww,ww+1):
                if 0<=y-j<H and 0<=xx+i<W: a[y-j,xx+i,:3]=hx(c[0] if i==ww else (c[2] if i==-ww+1 and j%3 else c[1]))
def fossile(a,x,y,r):
    k=r.integers(0,3); c,d=hx('#d8c8a0'),hx('#9c8860'); H,W=a.shape[:2]; P=lambda X,Y,q=c: a.__setitem__((int(Y)%H,int(X)%W,slice(0,3)),q)
    if k==0:
        for t in np.linspace(0,5.2*np.pi,150): R=1.0+t*0.62; P(x+R*np.cos(t),y+R*np.sin(t)); P(x+R*np.cos(t)+0.8,y+R*np.sin(t)+0.8,d)
    elif k==1:
        for t in range(34): P(x+t,y+3*np.sin(t/9)); P(x+t,y+1+3*np.sin(t/9),d); [(P(x+t-j*0.4,y+3*np.sin(t/9)+j),P(x+t-j*0.4,y+3*np.sin(t/9)-j)) for j in range(1,int(7*np.sin(np.pi*(t+4)/40))) if t%4==0]
    else:
        for yy in range(-6,6):
            for xx in range(-8,12):
                e=(xx/ (11 if xx>0 else 8))**2+(yy/(3.6 if xx>3 else 6))**2
                if e<1 and not((xx+1)**2+(yy+1)**2<5) and not (yy>0 and xx>3 and xx%2): P(x+xx,y+yy,c if e<0.72 else d)
def ing(a,cx,cy,r):
    H,W=a.shape[:2]; R=r.integers(11,17); Y,X=np.mgrid[0:H,0:W]; d=np.hypot(X-cx,Y-cy); an=np.arctan2(Y-cy,X-cx); n=int(R*0.9); m=(d<R+1.6*(np.sin(an*n)>0))&(d>R*0.28); a[m,:3]=hx('#32404e'); a[m&(d>R-2)&(Y<cy),:3]=hx('#4a5c6c'); a[m&(np.abs(d-R*0.62)<1.4),:3]=hx('#1a222c')
def rampa(*c): return list(c)
def superficie(b):
    """quello che si vede sopra la base: 48 pixel di paesaggio"""
    W,H=DIM[b][0]*CW,SUPH; Y,X=np.mgrid[0:H,0:W].astype(float); a=np.zeros((H,W,4)); a[...,3]=255; r=np.random.default_rng(70+b); q=lambda s,n=12: grad(s,np.floor((Y/H+bay(H,W)*0.10).clip(0,0.99)*n)/(n-1)); put=lambda x0,y0,x1,y1,c: a.__setitem__((slice(max(int(y0),0),max(int(y1),0)),slice(max(int(x0),0),max(int(x1),0)),slice(0,3)),hx(c)); xs=np.arange(W)
    def crinale(seed,span,base,amp):
        z=np.random.default_rng(seed); h=np.interp(xs,np.arange(0,W+span,span),z.uniform(0.2,1,len(np.arange(0,W+span,span)))); 
        for k in range(1,4): sp=max(span//2**k,3); g=np.arange(0,W+sp,sp); h+=np.interp(xs,g,z.uniform(-1,1,len(g)))*0.26/1.8**k
        return H-(base+amp*h)
    if b==0:
        a[...,:3]=q([(0,'#3a6cb0'),(0.5,'#7cb0dc'),(1,'#e0ecf0')])
        for seed,span,ba,am,c in((3,90,8,34,('#5a78a4','#e8f2fa')),(8,60,2,24,('#3a4c68','#c4d8ea'))):
            top=crinale(seed,span,ba,am); k=Y>=top[None,:]; dp=Y-top[None,:]; sl=np.gradient(top)[None,:]; sn=k&(dp<10+5*np.sin(X*0.9)); a[k,:3]=hx(c[0]); a[sn,:3]=hx(c[1]); om=k&(sl+0.0*Y>0.1); a[om,:3]*=0.80
        top=H-5-3*fbm(xs/30.0,np.zeros(W),2,3); k=Y>=top[None,:]; a[k,:3]=hx('#eef4f8'); a[k&(Y>=top[None,:]+2),:3]=hx('#a4b8cc')
        for x in range(8,W,13):
            if r.random()<0.6 and not 330<x<470:
                hh=r.integers(9,17); yb=int(top[x])
                for j in range(hh): ww=1+int((j%5)*0.7+j*0.22); put(x-ww,yb-hh+j,x+ww+1,yb-hh+j+1,'#1e4034' if j%5>1 else '#dceaf0')
        put(352,18,448,44,'#2c3644'); put(352,18,448,20,'#8496a4'); put(372,24,428,44,'#141b24'); [put(374+i*9,26,381+i*9,44,'#5a6a78') for i in range(6)]; [put(372+i*8,22,376+i*8,24,'#f0b428') for i in range(7)]; put(460,8,462,44,'#8496a4'); [put(452+j,2+j//2,470-j,4+j//2,'#c8d4dc') for j in range(0,8,2)]; put(460,0,462,3,'#ff4a30')
    elif b==1:
        a[...,:3]=q([(0,'#4a90cc'),(0.45,'#a8d8ec'),(0.6,'#e8f4f0'),(1,'#e8f4f0')]); sea=26+1.6*np.sin(xs/13.0)+1.0*np.sin(xs/5.0+1); k=Y>=sea[None,:]; t=np.clip((Y-26)/22,0,1); c=grad([(0,'#58c0d8'),(0.4,'#2c90b4'),(1,'#1f7ea8')],np.floor((t+bay(H,W)*0.12).clip(0,0.99)*6)/5); a[k,:3]=c[k]; a[k&(Y<sea[None,:]+1.5),:3]=hx('#f0fcff')
        for x,y,w in((90,8,50),(300,12,64),(620,7,58),(790,13,40)): 
            for j in range(6): put(x+j*2-(j>3)*4,y+j-(6 if j<2 else 0)*0,x+w-j*2,y+j+1,'#ffffff' if j<4 else '#d4e8f0')
        put(380,14,500,40,'#2a3644'); put(380,14,500,16,'#6c8090'); put(410,2,460,15,'#384858'); put(410,2,460,4,'#8496a4'); [put(416+i*9,7,421+i*9,10,'#ffd27a') for i in range(5)]; put(436,-6,438,3,'#8496a4'); put(438,-1,446,3,'#d43624'); [put(388+i*16,20,392+i*16,24,'#f0b428') for i in range(7)]
    elif b==2:
        a[...,:3]=q([(0,'#3c3a7c'),(0.4,'#a45a84'),(0.75,'#f09a6c'),(1,'#ffd49a')])
        for dist,c,l in((0,'#6a4070','#b87080'),(1,'#33284e','#ffc870')):
            x=0
            while x<W:
                w=r.integers(12,30); h=r.integers(12,28)-(0 if dist else -8)
                if not(dist and 360<x+w and x<520): put(x,H-6-h,x+w,H-6,c); put(x,H-6-h,x+w,H-5-h,'#f0a080'); [put(xx,yy,xx+2,yy+2,l) for xx in range(x+3,x+w-3,5) for yy in range(H-3-h,H-9,5) if r.random()<0.5]
                x+=w+r.integers(0,4)
        put(0,H-6,W,H,'#2a1f1a'); put(0,H-6,W,H-5,'#7c8a4c'); put(0,H-5,W,H-4,'#4c5c34'); put(366,H-26,514,H-6,'#3a4452'); put(366,H-26,514,H-24,'#98a8b4'); put(392,H-20,488,H-6,'#10161e'); [put(394+i*12,H-19,404+i*12,H-6,'#6a7a88') for i in range(8)]; [put(392+i*10,H-22,397+i*10,H-20,'#f0b428') for i in range(10)]; put(376,H-40,378,H-26,'#8496a4'); put(375,H-42,379,H-39,'#ff4a30')
    elif b==3:
        a[...,:3]=q([(0,'#04050d'),(1,'#0a0c1e')]); [a.__setitem__((r.integers(0,H),r.integers(0,W),slice(0,3)),hx('#ffffff')*r.uniform(0.3,1)) for _ in range(160)]; d=np.hypot(X-700,(Y-330)); k=d<306; t=np.clip((306-d)/40,0,1); n=fbm(X/34,Y/12,5,5); c=np.where((n>0.55)[...,None],hx('#f0f6fa'),np.where((n<0.42)[...,None],hx('#4c8a54'),hx('#2a70b8'))); a[k,:3]=(c*(0.45+0.55*(1-np.abs(X-640)/420).clip(0,1))[...,None])[k]; rim=(d>=306)&(d<312); a[rim,:3]=a[rim,:3]*0.4+hx('#6cc4ff')*0.6*((312-d)/6)[rim][:,None]
        for x in(120,470): put(x,24,x+190,27,'#56627c'); [((put(x+4+i*24,10,x+25+i*24,23,'#1c3c7c')),put(x+4+i*24,10,x+25+i*24,11,'#6c9ce0'),[put(x+4+i*24+j*7,10,x+5+i*24+j*7,23,'#4c78c0') for j in range(3)],put(x+4+i*24,16,x+25+i*24,17,'#4c78c0')) for i in range(8)]
        put(330,26,460,48,'#8a98a8'); put(330,26,460,28,'#e0e8ec'); put(350,14,440,27,'#a8b4c0'); put(350,14,440,16,'#f0f4f6'); [put(358+i*13,19,365+i*13,23,'#ffd27a') for i in range(6)]; put(394,2,396,14,'#a8b4c0'); put(388,2,402,4,'#e8542c')
    else:
        a[...,:3]=q([(0,'#5a7c9c'),(0.55,'#d8b48c'),(1,'#f0d4a0')]); top=crinale(5,70,10,16); k=Y>=top[None,:]; a[k,:3]=hx('#b8845c'); a[k&(Y<top[None,:]+1),:3]=hx('#f0c890'); top=crinale(9,50,3,9); k=Y>=top[None,:]; a[k,:3]=hx('#8c5c40')
        put(40,30,W-40,H,'#3a4654'); put(40,30,W-40,32,'#98a8b4'); [put(x,36,x+16,44,'#28323e') for x in range(52,W-60,26)]; [put(x+2,38,x+14,40,'#ffd27a') for x in range(52,W-60,78)]; m=W//2-90; put(m,8,m+180,31,'#4a5868'); put(m,8,m+180,10,'#b0c0cc'); [put(m+12+i*20,14,m+26+i*20,20,'#8fe0f0') for i in range(8)]; put(m+80,-2,m+84,9,'#98a8b4'); put(m+76,0,m+88,2,'#ff4a30')
        for x,d in((110,-1),(W-110,1)): put(x-18,16,x+18,31,'#56687a'); put(x-18,16,x+18,18,'#b0c0cc'); put(min(x,x+d*70),20,max(x,x+d*70),25,'#6c8090'); put(min(x+d*64,x+d*74),18,max(x+d*64,x+d*74),27,'#3a4654')
    return a
def scavo(b,v):
    """una casella scavata e vuota"""
    s=St(1); W,H=s.W,s.H; m=s.m; c={0:'#4a505a',1:'#3c5464',2:'#5c4634',3:'#4a5264',4:'#44505c'}[b]; M=dict(COM); M['r']=T(c,0.2,0.7,lo=0.22,hi=0.95); M['p']=T({0:'#565c66',1:'#4c6474',2:'#6a5240',3:'#566072',4:'#505c68'}[b],0.2,0.7,lo=0.24,hi=1.0); r=np.random.default_rng(v+b*9)
    s.box(-4,-3,40,W+8,H+20,4,'r',r=0.1,pat=pannelli(19,13) if b in(1,3,4) else (lambda p,n:(0.20*(fbm(p[:,0]/7.0+v*9,p[:,1]/6.0,b+3,3)-0.5)*2).astype(np.float32))); s.box(-4,-6,-1,W+8,6,41,'p',r=0.1,pat=(lambda p,n:(0.16*(fbm(p[:,0]/5.0+v*7,p[:,2]/5.0,b,3)-0.5)*2).astype(np.float32)))
    s.box(-4,-6,-2.4,W+8,4.8,1.6,'scu',r=0.3); mt='leg2' if b in(0,2) else 'acc2'; s.box(-4,46.5,-2,W+8,8,10,mt,r=0.6,pat=grooves([(0,k*14) for k in range(-2,3)],0.6,-0.3))
    if v%2==0: s.box(4,-1,6,4.4,52,4.4,mt,r=0.6); s.limb((6,38,8),(16,47,8),1.5,1.5,mt)
    if v==1: s.box(18,0,20,12,8,10,'leg',r=0.6,pat=grooves([(1,0),(0,0)],0.5)); s.box(31,0,24,9,6,8,'leg',r=0.6,pat=grooves([(1,0)],0.5)); s.box(21,8,22,8,6,8,'leg2',r=0.6)
    if v==2: [s.ell(16+i*8,2,18+(i%2)*6,4.4,3.4,4,'pie') for i in range(4)]; s.limb((38,0,14),(44,15,18),0.7,0.7,'leg'); s.box(41,14,16.6,5,2,2,'acc')
    if v==3: s.limb((30,46,14),(30,37,14),0.4,0.4,'nero'); s.m.group().spike(tr(30,33.6,-14),2.6,0.9,3.4,'ros'); s.ell(30,33.4,14,1.4,1.2,1.4,'gW')
    im=render(m,M,W,H,(0,H-FONDO),0,pitch=-14,ss=4,rim=0.9,key=(-0.3,0.8,0.52),outline=False); im[...,3]=255; f=np.ones((H,W)); f=0.62 if v!=3 else 0.80; im[...,:3]=(im[...,:3]*f).astype(np.uint8); return im
def corridoio(t):
    s=St(1); W,H=s.W,s.H; M=dict(COM); M['r']=T('#6e7c8a',0.3,0.8,lo=0.42,hi=1.2); M['p']=T('#7c868e',0.3,0.8,lo=0.36,hi=1.25)
    s.box(-4,-3,26,W+8,40,4,'r',r=0.1,pat=pannelli(14,40,-0.2)); s.box(-4,-6,-1,W+8,6,27,'p',r=0.1,pat=pannelli(8,99)); s.box(-4,-6,-2.4,W+8,5.2,1.6,'scu',r=0.3); s.box(-4,10,25,W+8,1.6,1,'oro',r=0.3,pat=hz(3)); s.hcyl(-4,30,22,1.4,W+8,'ram'); s.hcyl(-4,26.6,23,1.0,W+8,'azz')
    s.box(-4,35,-3,W+8,30,40,'scu',r=1.0,pat=pannelli(28,10)); s.box(20,33.6,8,16,1.4,7,'gW',r=0.5); im=render(s.m,M,W,H,(0,H-FONDO),0,pitch=-14,ss=4,rim=0.9,key=(-0.3,0.8,0.52),outline=False); im[...,3]=255; return im
def porta(st):
    """st 0 integra, 1 danneggiata, 2 distrutta. A cavallo del muro tra due stanze"""
    s=St(1); lu=('gG','gO','gR')[st]; M=dict(COM); M['an']=T('#d8c9a0',0.8) if st==0 else T('#a88a5c',0.6)
    s.box(3,0,-4,14,33,8,'scu',r=1.4); s.box(5,0,-5,10,30.4,8,'nero',r=0.8)
    if st<2: s.box(5.4,0,-6,4.3,29.6,3,'an',r=0.7,pat=grooves([(1,-6),(1,6)],0.6,-0.3)); s.box(10.3,0 if st==0 else 0,-6,4.3,29.6 if st==0 else 24,3,'an',r=0.7,pat=grooves([(1,-6),(1,6)],0.6,-0.3))
    else: s.limb((6,1,-7),(12.6,22,-7),1.6,1.6,'an'); s.limb((14,0,-7),(8,12,-7),1.4,1.4,'an'); [s.ell(5+i*3.4,1,-8,1.6,1.2,1.4,'pie') for i in range(4)]
    s.box(7,30.6,-6,6,2.0,2,lu,r=0.4); return render(s.m,M,20,40,(0,37),0,pitch=-14,ss=4,rim=0.7,key=(-0.3,0.8,0.52))
def scala():
    s=St(1); M=dict(COM); [s.box(x,-4,0,1.8,70,1.8,'oro',r=0.5) for x in(4,14)]; [s.box(4,-2+k*5.2,0.3,11,1.3,1.4,'cre',r=0.4) for k in range(14)]; return render(s.m,M,20,52,(0,52),0,pitch=0,ss=4,rim=0.7,key=(-0.3,0.8,0.52))
def botola():
    s=St(1); s.box(1,-2,-6,22,3.4,8,'scu',r=0.8); s.box(1,1.0,-7,22,1.2,8,'oro',r=0.4,pat=hz(2.6)); return render(s.m,dict(COM),24,8,(0,5),0,pitch=-14,ss=4,rim=0.7,key=(-0.3,0.8,0.52))
def ascensore(k):
    """0 = portale nella stanza (24×38), 1 = pozzo (24×52), 2 = cabina (18×28)"""
    s=St(1); M=dict(COM)
    if k==0: s.box(1,0,-3,22,35,6,'acc2',r=1.2); s.box(3.6,0,-4,16.8,31.4,6,'nero',r=0.8); s.box(8,32,-4,8,2.2,2,'gC',r=0.4); s.box(20.8,14,-4.4,1.6,4,1,'gY',r=0.3); return render(s.m,M,24,38,(0,36),0,pitch=-10,ss=4,rim=0.7,key=(-0.3,0.8,0.52))
    if k==1: s.box(0,-4,8,24,64,2,'nero',r=0.1); [s.box(x,-4,0,2.4,64,4,'acc2',r=0.5) for x in(1,20.6)]; s.box(11.6,-4,6,0.8,64,0.8,'acc',r=0.1); [s.box(1,4+i*13,1,22,1.2,3,'scu',r=0.3) for i in range(4)]; return render(s.m,M,24,52,(0,52),0,pitch=0,ss=4,rim=0.7,key=(-0.3,0.8,0.52),outline=False)
    s.box(0.6,0,0,16.8,27,10,'acc',r=1.2); s.box(2.4,2,-1,13.2,22,3,'gW',r=0.6,pat=lambda p,n:(np.zeros(len(p),np.float32),[('cre',p[:,1]<-3),('acc2',np.abs(p[:,0])<0.6)])); s.box(2,25,-1,14,1.4,3,'oro',r=0.3); return render(s.m,M,18,28,(0,28),0,pitch=0,ss=4,rim=0.7,key=(-0.3,0.8,0.52))
def crepe(k):
    a=np.zeros((CH,CW,4)); r=np.random.default_rng(5+k)
    for _ in range((3,7)[k]):
        x,y,an=r.uniform(4,CW-4),r.uniform(12,CH-8),r.uniform(0,2*np.pi)
        for j in range(r.integers(8,(16,26)[k])):
            an+=r.uniform(-0.8,0.8); x+=np.cos(an); y+=np.sin(an)*0.8; i,jv=int(x),int(y)
            if 1<=i<CW-1 and TRAVE<=jv<CH-3: a[jv,i]=[10,10,16,235]; a[jv+1,i]=np.where(a[jv+1,i,3]>200,a[jv+1,i],[230,220,200,70])
            if r.random()<0.10: an+=1.6*np.sign(r.uniform(-1,1))
    if k: 
        for _ in range(5): x=r.integers(4,CW-10); q=r.integers(2,5); a[CH-4-q:CH-3,x:x+q+2]=[70,66,62,255]; a[CH-4-q,x:x+q+2]=[130,124,114,255]
    return a
def allagata(N=8):
    out=[]; h=26; Y,X=np.mgrid[0:h,0:CW].astype(float)
    for i in range(N):
        t=2*np.pi*i/N; su=2.0+1.2*np.sin(X*2*np.pi/CW*2+t)+0.6*np.sin(X*2*np.pi/CW*3-t); a=np.zeros((h,CW,4)); k=Y>=su; v=0.5+0.25*np.sin(X*2*np.pi/CW*2+Y*0.5-t)+0.2*np.sin(X*2*np.pi/CW*3+Y*0.9+t); a[...,:3]=grad([(0,'#0e3c6c'),(0.6,'#2478ac'),(1,'#64c4dc')],np.floor((v+bay(h,CW)*0.2).clip(0,0.99)*5)/4); a[k,3]=168; q=k&(Y<su+1.2); a[q]=[*hx('#e8fcff'),235]; out.append(a)
    return out
def parassiti(N=4):
    out=[]
    for i in range(N):
        s=St(1); t=2*np.pi*i/N; r=np.random.default_rng(4); M=dict(COM); M['ca']=T('#7c2c5c',1.4); M['ca2']=T('#4c1c44',1.0)
        for k in range(5): x=r.uniform(4,52); s.limb((x,40,6),(x+r.uniform(-8,8)+1.0*np.sin(t+k),24-r.uniform(0,10),4),2.6,0.9,'ca2')
        for x,y,q in((8,2,6),(20,1,4),(46,2,6.4),(34,1,3.6),(52,38,6),(5,37,5)): s.ell(x,y,4,q,q*0.8*(1+0.08*np.sin(t+x)),4,'ca')
        for x,y in((9,5),(47,6),(51,36)): s.ell(x,y,-0.6,1.8,1.8+0.5*np.sin(t+x),1,'gG')
        out.append(render(s.m,M,CW,CH,(0,CH-FONDO),0,pitch=-14,ss=4,rim=0.7,key=(-0.3,0.8,0.52)).astype(float))
    return out
def squarcio():
    a=np.zeros((CH,CW,4)); Y,X=np.mgrid[0:CH,0:CW].astype(float); an=np.arctan2(Y-28,X-28); R=15+4.5*np.sin(an*3+1)+3.0*np.sin(an*7)+1.6*np.sin(an*13); d=np.hypot((X-28)*0.86,Y-28); k=d<R; a[k]=[6,7,18,255]; r=np.random.default_rng(3); [a.__setitem__((int(28+r.uniform(-12,12)),int(28+r.uniform(-14,14)),slice(0,3)),hx('#ffffff')*r.uniform(0.5,1)) for _ in range(26)]; a[~k&(a[...,3]==0)]=0; b=(d>=R)&(d<R+2.2); a[b]=[*hx('#c8e8f4'),255]; b=(d>=R+2.2)&(d<R+3.4); a[b]=[*hx('#5a6a78'),230]; g=(d>=R+3.4)&(d<R+7)&(fbm(X/3,Y/3,5,2)>0.5); a[g]=[*hx('#e8f8ff'),150]; return a
if __name__=='__main__':
    os.makedirs('out/base',exist_ok=True); import time; t0=time.time(); o='out/base/'
    for b,n in enumerate(BIO): save(sotto(b),o+f'sotto_{n}.png'); save(superficie(b),o+f'sopra_{n}.png'); save(np.concatenate([scavo(b,v) for v in range(4)],1),o+f'scavo_{n}.png')
    print(time.time()-t0); save(corridoio(0),o+'corridoio.png'); save(np.concatenate([porta(k) for k in range(3)],1),o+'porta.png'); save(scala(),o+'scala.png'); save(botola(),o+'botola.png'); [save(ascensore(k),o+n+'.png') for k,n in enumerate(('ascensore_porta','ascensore_pozzo','ascensore_cabina'))]
    save(np.concatenate([crepe(k) for k in range(2)],1),o+'crepe.png'); save(np.concatenate(allagata(),1),o+'allagata.png'); save(np.concatenate(parassiti(),1),o+'parassiti.png'); save(squarcio(),o+'squarcio.png'); print(time.time()-t0)
    s=Image.new('RGBA',(900,1010),(30,30,40,255))
    for b,n in enumerate(BIO): i=Image.open(o+f'sopra_{n}.png').convert('RGBA'); s.paste(i.crop((0,0,450,48)) if b!=4 else i.crop((100,0,550,48)),((b%2)*452,(b//2)*300)); j=Image.open(o+f'sotto_{n}.png').convert('RGBA').crop((0,0,450,200)); s.paste(j,((b%2)*452,(b//2)*300+48)); s.paste(Image.open(o+f'scavo_{n}.png'),((b%2)*452,(b//2)*300+248-10))
    x=460; [s.alpha_composite(Image.open(o+n+'.png').convert('RGBA'),(x+dx,620+dy)) for n,dx,dy in(('corridoio',0,0),('porta',62,0),('scala',130,0),('botola',154,0),('ascensore_porta',184,0),('ascensore_pozzo',212,0),('ascensore_cabina',240,0),('crepe',264,0),('squarcio',380,0),('allagata',0,60),('parassiti',0,100))]
    s.crop((0,0,900,900)).resize((1800,1800),0).save('anteprima_terreno.png')
