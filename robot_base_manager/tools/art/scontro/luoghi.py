"""luoghi.py - I tre ambienti dell'Aggancio: la vasca di lancio sotto la base (Titano), il mare di
nuvole (Squadra), la base di notte con l'aurora (Modulare)."""
import numpy as np, sys
from PIL import Image
from backdrop import fbm,hx,grad,save
from engine import *; from robot import MATS,grooves,vents
BAY=np.array([[0,8,2,10],[12,4,14,6],[3,11,1,9],[15,7,13,5]])/16-0.47
def bay(h,w): return np.tile(BAY,(h//4+1,w//4+1))[:h,:w]
# ================= la vasca di lancio
VW,VH=1100,330; WATER=262          # riga dell'acqua
WALL=dict(wall=Mat(['#0a141c','#12222c','#1b323e','#274552','#375c68','#4c7680'],rim='#5a8a90'),wall2=Mat(['#081018','#0e1a24','#152832','#1f3844','#2c4c58','#3e646e'],rim='#4a7a84'),beam=Mat(['#0e141a','#1c2830','#2e404a','#466069','#64828a','#8cacb0'],rim='#c0d8d4',spec=0.8),
 hz=Mat(['#4a2c08','#8a5a0c','#c88a14','#f0b428','#ffd65a','#fff2b0'],rim='#ffe9a0'),black=Mat(['#05070a','#0a0e12','#10161c','#181f27','#222b34','#303b46']),lamp=Mat(['#ffb84a','#ffc860','#ffdc84','#ffecb0','#fff8dc','#ffffff'],glow=True),
 red=Mat(['#5a0c10','#8a1614','#c4281c','#f04a2c','#ff8060','#ffc8a8'],glow=False),alarm=Mat(['#ff3a24','#ff4a30','#ff6a48','#ff9a78','#ffd0b8','#ffffff'],glow=True),win=Mat(['#1a7a98','#249ab8','#3cc0d8','#74e0ee','#b8f6fa','#ffffff'],glow=True),pipe=Mat(['#1a1410','#33261e','#58402e','#806042','#a8845c','#d0b088'],rim='#ffe0b0',spec=1.0),man=Mat(['#0a0e14','#0a0e14','#101820','#101820','#182430','#182430']))
def hazard(step=7.0,ax=0):
    def f(p,n): q=((p[:,ax]+p[:,1 if ax==0 else 0])%(2*step))<step; return np.zeros(len(p),np.float32),[('black',q)]
    return f
def panels(sx,sy,off=0.5):
    def f(p,n):
        row=np.floor(p[:,1]/sy); x=(p[:,0]+row%2*off*sx)%sx; y=p[:,1]%sy; d=np.where((x<0.9)|(y<0.9),-0.24,0)+0.08*np.sin(row*7.1+np.floor((p[:,0]+row%2*off*sx)/sx)*3.7); riv=(np.abs(x-4)<0.8)&(np.abs(y-4)<0.8); return (d+riv*0.16).astype(np.float32)
    return f
def hangar():
    m=Model(); r=np.random.default_rng(8); C=VW/2; Y=lambda y: VH-y            # y = riga sullo schermo
    m.group().box(tr(C,VH/2,-40),VW/2+20,VH/2+20,6,'wall2',r=0.1,pat=panels(46,34))
    # la nicchia al centro, dove sale il Robot
    for s in(-1,1):
        m.group().box(tr(C+s*212,VH/2,-26),13,VH/2+20,16,'wall',r=2,pat=panels(40,28,0)); m.group().box(tr(C+s*196,VH/2,-20),4.5,VH/2+20,10,'beam',r=1,pat=grooves([(1,k*22) for k in range(-9,10)],0.8))
        for k in range(5): m.group().box(tr(C+s*196,Y(40+k*48),-9),3.4,5,2,'lamp' if k%2==0 else 'black',r=0.8)
        m.group().box(tr(C+s*212,Y(WATER-14),-8),15,9,6,'hz',r=0.6,pat=hazard(6))
        for x in(300,430): m.group().box(tr(C+s*x,VH/2,-22),9,VH/2+20,14,'wall',r=2,pat=panels(30,40,0))
        # passerelle con la ringhiera, luci e qualche persona
        for y,x0,x1 in((104,228,560),(178,228,560)):
            xm,w=(x0+x1)/2,(x1-x0)/2; m.group().box(tr(C+s*xm,Y(y),-4),w,2.6,12,'beam',r=0.5,pat=grooves([(0,k*18) for k in range(-10,11)],0.6)); m.group().box(tr(C+s*xm,Y(y)-0.6,8.6),w,1.7,0.8,'hz',r=0.2,pat=hazard(5)); m.group().box(tr(C+s*xm,Y(y-17),7),w,0.8,0.8,'beam',r=0.3); m.group().box(tr(C+s*xm,Y(y-10),7),w,0.5,0.5,'beam',r=0.2)
            for k in range(int((x1-x0)/22)): m.group().box(tr(C+s*(x0+8+k*22),Y(y-8.5),7),0.8,8.5,0.8,'beam',r=0.2)
            for k in range(4): m.group().box(tr(C+s*(x0+36+k*74),Y(y+5),0),7,1.4,4,'lamp',r=0.6)
            for k in range(3): x=C+s*(x0+r.uniform(20,250)); m.group().box(tr(x,Y(y-7),3),1.7,4.4,1.2,'man',r=0.8); m.group().ell(tr(x,Y(y-13.4),3),1.7,1.9,1.7,'man')
        # sala di controllo
        m.group().box(tr(C+s*364,Y(58),-10),46,19,14,'beam',r=2,pat=grooves([(1,-12),(1,12)],0.7)); m.group().box(tr(C+s*364,Y(56),4),40,10,2,'win',r=1,pat=lambda p,n:(np.zeros(len(p),np.float32),[('beam',np.abs((p[:,0]+80)%20-10)<1.0)]))
        for k in(-1,0,1): m.group().ell(tr(C+s*364+k*22+4,Y(60),7.4),2.6,3.0,1.2,'man'); m.group().box(tr(C+s*364+k*22+4,Y(66),7.4),3.8,3.6,1.2,'man',r=1)
        # tubi e bocche delle cascate
        for x,rr in((254,5.5),(268,3.2),(520,6)): m.group().cyl(tr(C+s*x,VH/2,-14),rr,VH/2+20,'pipe',b=0.4); [m.group().cyl(tr(C+s*x,Y(30+k*62),-14),rr+1.6,2.2,'beam',b=0.4) for k in range(5)]
        for x in(140,): m.group().box(tr(C+s*x,Y(150),-22),42,15,14,'beam',r=2); m.group().box(tr(C+s*x,Y(152),-8),35,9,4,'black',r=1); m.group().box(tr(C+s*x,Y(133),-6),42,2.2,3,'hz',r=0.4,pat=hazard(5))
        m.group().ell(tr(C+s*230,Y(30),0),5,5,5,'alarm'); m.group().box(tr(C+s*230,Y(36),0),6,2,6,'black',r=0.6)
    # il portello in alto, aperto sul tramonto
    m.group().box(tr(C,Y(6),-14),196,9,16,'wall',r=2,pat=panels(40,28)); m.group().box(tr(C,Y(16),0),196,2.6,4,'hz',r=0.4,pat=hazard(8))
    # il numero del Robot sulla parete
    for x,seg in((C-30,'abcdef'),(C+26,'bc')):
        for q in seg: X,Yy,w,h={'a':(0,34,13,4),'b':(13,17,4,17),'c':(13,-17,4,17),'d':(0,-34,13,4),'e':(-13,-17,4,17),'f':(-13,17,4,17)}[q]; m.group().box(tr(x+X,Y(96)+Yy*0.9,-33),w,h*0.9,1.2,'wall',r=0.4)
    im=render(m,WALL,VW,VH,(0,VH),0,pitch=0,ss=2,rim=0.35,key=(-0.35,0.80,0.55),sun=(0.4,0.8,0.2),outline=False).astype(float)
    # penombra: più scuro in alto ai lati e verso l'acqua, un po' di foschia
    y,x=np.mgrid[0:VH,0:VW].astype(float); k=np.clip(0.60+0.40*np.exp(-((x-C)/330)**2)-0.22*np.clip((y-150)/130,0,1),0,1); k=np.floor((k+bay(VH,VW)*0.05)*14)/14; glow=(im[...,:3].max(-1)>225); f=np.where(glow,1.0,k)[...,None]; im[...,:3]=im[...,:3]*f+hx('#16404a')*(1-f)*0.35; im[...,3]=255; return im
def loopn(x,y,P,seed):
    """rumore periodico in y (periodo P): due strati che si danno il cambio"""
    k=y/P; return fbm(x,y,seed,3)*(1-k)+fbm(x,y-P+50,seed,3)*k if False else fbm(x,y+P*0,seed,3)*np.clip(1-np.abs(k-0.5)*2,0,1)+fbm(x,((y+P/2)%P)+70,seed+40,3)*np.clip(np.abs(k-0.5)*2,0,1)
def falls(N=6,w=78,h=130):
    """una cascata: strisce che scendono e schiuma in fondo"""
    out=[]; y,x=np.mgrid[0:h,0:w].astype(float); edge=np.abs(x-w/2+0.5)/(w/2)
    for i in range(N):
        t=i/N; a=np.zeros((h,w,4)); n=0.6*loopn(x/3.2,(y/26.0-t*5)%5,5,3)+0.4*loopn(x/7.0+9,(y/39.0-t*3.333333*1.0)%3.3333333,3.3333333,5); wob=0.90+0.10*np.sin(y/9.0-t*2*np.pi); on=edge<wob*(0.92+0.08*y/h); v=np.clip((n-0.30)*2.4+0.18*(1-edge),0,0.99); v=np.floor((v+bay(h,w)*0.10).clip(0,0.99)*6)/5
        a[...,:3]=grad([(0,'#1c5664'),(0.35,'#3a8c98'),(0.7,'#8cd0d0'),(1,'#f0fffa')],v); a[...,3]=np.where(on,150+100*v,0); m=np.clip((y-(h-20))/20,0,1); foam=(fbm(x/5+t*7,y/4-t*5,11,3)+m*0.75)>0.98; a[foam]=[*hx('#f4fffb'),255]; out.append(a)
    return out
def water(N=8,h=78):
    """l'acqua della vasca: riflessi delle luci e creste"""
    out=[]; y,x=np.mgrid[0:h,0:VW].astype(float); d=y/h
    for i in range(N):
        t=2*np.pi*i/N; s=3+d*13; w=np.sin(x/(7+d*18)+3*np.sin(x/61+np.cos(t))+t)+np.sin(x/(4+d*9)-t+y/3.0)+1.5*np.sin(y/(1.2+d*3.4)+np.sin(x/33+t)*2.0); a=np.zeros((h,VW,4)); v=np.clip(0.30+w*0.11+0.22*np.exp(-((x-VW/2)/230)**2)-0.10*d,0,0.99); q=np.floor((v+bay(h,VW)*0.12).clip(0,0.99)*7)/6
        a[...,:3]=grad([(0,'#06181f'),(0.3,'#0d333e'),(0.55,'#1a5a68'),(0.8,'#4aa0a8'),(1,'#d4fff4')],q); refl=(np.abs(((x-VW/2)%74)-37+w*2.5)<2.5+3*(1-d))&(np.abs(x-VW/2)>190)&(w>-0.4)&(d<0.8); a[refl,:3]=a[refl,:3]*0.35+hx('#ffd48a')*0.65; a[...,3]=236; a[:1,:,:3]=hx('#a8ece4'); out.append(a)
    return out
def foam(N=6,w=236,h=30):
    """la schiuma attorno al petto del Robot"""
    out=[]; y,x=np.mgrid[0:h,0:w].astype(float); r=np.hypot((x-w/2)/(w/2),(y-h*0.45)/(h*0.5))
    for i in range(N):
        t=i/N; a=np.zeros((h,w,4)); n=fbm(x/8+np.cos(2*np.pi*t)*0.7,y/3.4+np.sin(2*np.pi*t)*0.7,7,3); m=(np.abs(r-0.80)<0.05+n*0.30)&(r<1)&(n>0.42); a[m,:3]=hx('#e8fffa'); a[m,3]=255; m2=(np.abs(r-0.80)<0.30*n+0.10)&(r<1)&~m&(n>0.36); a[m2,:3]=hx('#7cc8c8'); a[m2,3]=190; out.append(a)
    return out
# ================= il mare di nuvole
NW,NH=900,330; HOR=140
def day():
    y,x=np.mgrid[0:NH,0:NW].astype(float); t=np.clip(y/HOR,0,1); r=np.hypot((x-NW/2)/2.2,(y-HOR+10)); t=np.clip(t+0.25*np.exp(-(r/90)**2),0,1.0); n=22; q=np.floor((t+bay(NH,NW)/n*0.9)*n)/n
    a=np.dstack([grad([(0,'#1450a8'),(0.3,'#2a7ad0'),(0.6,'#5cace8'),(0.82,'#a4dcf4'),(1,'#fff0cc')],q.clip(0,1)),np.full((NH,NW),255.0)])
    d=np.hypot(x-NW/2,(y-HOR+34)); a[d<25,:3]=hx('#fffbe4'); ring=(d>=25)&(d<29); a[ring,:3]=hx('#fff0b4')
    c=fbm(x/150+fbm(x/90,y/30,4,3)*1.2,y/13,9,5); band=np.clip(1-np.abs(y-54)/52,0,1); v=(c-0.50)*band*3.2; k=np.floor((v+bay(NH,NW)*0.08).clip(0,0.99)*4)/3; a[...,:3]=a[...,:3]*(1-0.62*k[...,None].clip(0,1))+hx('#fff8f0')*0.62*k[...,None].clip(0,1); return a
def _lib():
    import ctypes,os,subprocess
    d=os.path.dirname(os.path.abspath(__file__)); so=os.path.join(d,'nubi.so')
    if not os.path.exists(so) or os.path.getmtime(so)<os.path.getmtime(os.path.join(d,'nubi.c')): subprocess.check_call(['cc','-O3','-march=native','-ffast-math','-shared','-fPIC','-o',so,os.path.join(d,'nubi.c'),'-lm'])
    l=ctypes.CDLL(so); F=np.ctypeslib.ndpointer(np.float32,flags='C'); f,i=ctypes.c_float,ctypes.c_int; l.fly.argtypes=[F,F,i,f,f,f,f,i,i,F,F]; l.fly.restype=None; return l
def puffs(S,cell,seed,rmin,rmax,flat=1.0,dens=1.0):
    """cupole sparse (che si ripetono ai bordi): cumuli visti dall'alto"""
    r=np.random.default_rng(seed); n=S//cell; H=np.zeros((S,S),np.float32); g=np.arange(S)
    for a in range(n):
        for b in range(n):
            if r.random()>dens: continue
            cx,cy=(a+r.random())*cell,(b+r.random())*cell; R=r.uniform(rmin,rmax)*cell; dx=(g-cx+S/2)%S-S/2; dy=(g-cy+S/2)%S-S/2; ix=np.nonzero(np.abs(dx)<R)[0]; iy=np.nonzero(np.abs(dy)<R)[0]; d2=dx[ix][None,:]**2+dy[iy][:,None]**2; q=np.sqrt(np.clip(R*R-d2,0,None))*flat; H[np.ix_(iy,ix)]=np.maximum(H[np.ix_(iy,ix)],q)
    return H
def cloudsea(N=28):
    """volo sopra i cumuli: rilievo a cupole, luce del sole basso davanti, valli azzurre"""
    S=1024; big=puffs(S,128,3,0.50,0.95,0.62,0.80); mid=puffs(S,56,5,0.45,0.85,0.60,0.9); sm=puffs(S,22,7,0.5,0.9,0.55); H=np.maximum(big+mid*0.55+sm*0.42,8+mid*0.9+sm*0.42); H=np.minimum(H,150)
    from numpy.fft import fft2,ifft2,fftfreq
    k=np.hypot(*np.meshgrid(fftfreq(S),fftfreq(S))); blur=lambda A,s:np.real(ifft2(fft2(A)*np.exp(-2*(np.pi*k*s)**2)))
    Hs=blur(H,1.2); gx=(np.roll(Hs,-1,1)-np.roll(Hs,1,1))/2; gy=(np.roll(Hs,-1,0)-np.roll(Hs,1,0))/2; n=np.stack([-gx,np.ones_like(gx),-gy],-1); n/=np.linalg.norm(n,axis=-1,keepdims=True)
    sun=np.array([-0.42,0.66,0.10]); sun/=np.linalg.norm(sun); d=np.clip(n@sun*0.62+0.42,0,1); sh=np.ones_like(H)
    for t in range(3,60,3): sh=np.minimum(sh,np.clip(1-(np.roll(np.roll(Hs,int(t*0.8),1),-int(t*0.2),0)-Hs-t*1.0)/9,0,1))
    ao=np.clip(0.55+(Hs-blur(Hs,20))/46,0.12,1.0); L=(d*(0.45+0.55*sh)*(0.45+0.62*ao)).astype(np.float32); l=_lib(); h=NH-HOR; out=[]; lit=np.zeros((h,NW),np.float32); dep=np.zeros((h,NW),np.float32); Hf=np.ascontiguousarray(H.astype(np.float32)); L=np.ascontiguousarray(L)
    for i in range(N):
        l.fly(Hf,L,S,float(H.max()),235.0,330.0,i*S/N,NW,h,lit,dep); q=np.floor((lit*0.93+bay(h,NW)*0.07).clip(0,0.99)*8)/7; c=grad([(0,'#3c6cae'),(0.2,'#5f92ca'),(0.42,'#94bce0'),(0.64,'#c4daec'),(0.84,'#f2e6de'),(1,'#fffaf0')],q); far=np.clip((dep-700)/3000,0,1)**0.7; far=np.floor((far+bay(h,NW)*0.05).clip(0,1)*12)/12; c=c*(1-far*0.80)[...,None]+hx('#ffeccc')*(far*0.80)[...,None]; out.append(np.dstack([c,np.full((h,NW),255.0)]))
    return out
# ================= la base di notte
MW,MH=1100,330; GND=286
def night():
    y,x=np.mgrid[0:MH,0:MW].astype(float); t=np.clip(y/GND,0,1); n=20; q=np.floor((t+bay(MH,MW)/n*0.9)*n)/n; a=np.dstack([grad([(0,'#070a24'),(0.35,'#10163e'),(0.65,'#1c2a5c'),(0.88,'#2f4a7c'),(1,'#4a6e94')],q.clip(0,1)),np.full((MH,MW),255.0)]); r=np.random.default_rng(6)
    for _ in range(330):
        sx,sy=r.integers(2,MW-2),r.integers(2,200); c=hx(['#8ea4cc','#ffffff','#ffe8c8'][r.integers(0,3)]); a[sy,sx,:3]=c
        if r.random()<0.10: a[sy,[sx-1,sx+1],:3]=c*0.55+20; a[[sy-1,sy+1],sx,:3]=c*0.55+20
    return a
def aurora(seed,cols):
    y,x=np.mgrid[0:MH,0:MW].astype(float); a=np.zeros((MH,MW,4)); xs=np.arange(MW)/MW
    for k in range(3):
        base=70+k*26+34*np.sin(xs*2*np.pi*(1.1+k*0.3)+seed+k*1.7)+18*np.sin(xs*2*np.pi*2.7+seed*2+k); ray=0.45+0.55*fbm(np.arange(MW)/9.0+k*31,np.zeros(MW),seed+k,3); up=(base[None,:]-y); v=np.where(up>=0,np.exp(-up/(34+26*ray[None,:])),np.exp(up/5.0))*ray[None,:]; v=np.floor((v+bay(MH,MW)*0.10).clip(0,0.99)*7)/7; c=grad(cols,np.clip(up/90,0,1)); a[...,:3]=np.maximum(a[...,:3],c*v[...,None]); 
    a[...,3]=a[...,:3].max(-1); m=a[...,3]>0; a[m,:3]=a[m,:3]/a[m,3:4]*255; return a
def ground():
    r=np.random.default_rng(12); a=np.zeros((MH,MW,4)); xs=np.arange(MW); put=lambda x0,y0,x1,y1,c: a.__setitem__((slice(int(y0),int(y1)),slice(int(x0),int(x1))),[*hx(c),255])
    def ridge(seed,span):
        """profilo di montagne: segmenti spezzati, sempre più piccoli"""
        q=np.random.default_rng(seed); h=np.interp(xs,np.arange(0,MW+span,span),q.uniform(0.35,1.0,MW//span+1+(MW%span>0)))
        for k in range(1,5): sp=max(span//2**k,4); h+=np.interp(xs,np.arange(0,MW+sp,sp),q.uniform(-1,1,len(np.arange(0,MW+sp,sp))))*0.30/1.9**k
        return h
    yy=np.arange(MH)[:,None]
    for seed,span,base,amp,cols in((4,120,26,104,('#1b2a52','#2a3f70','#5c7eae','#bcd8ec')),(11,84,10,66,('#111c3c','#1a2a54','#38568a','#7ea2c8'))):
        h=base+amp*ridge(seed,span); top=GND-h; sl=np.gradient(np.convolve(np.pad(top,3,mode='edge'),np.ones(7)/7,'valid')); q=np.random.default_rng(seed+1); face=np.zeros((MH,MW)); on=yy>=top[None,:]
        n=fbm(np.tile(xs/15.0,(MH,1))+yy/21.0,np.tile(yy/12.0,(1,MW)),seed,4); deep=(yy-top[None,:]); shear=np.clip(xs[None,:]+(deep*0.55).astype(int)*np.where(sl>0,-1,1)[None,:],0,MW-1).astype(int); light=(np.where(sl[shear]>0,0,1)+(n-0.5)*3.2)>0.5; snowline=(6+h*0.34)[None,:]*(0.55+0.95*n); snow=deep<snowline
        c=np.where(snow[...,None],np.where(light[...,None],hx(cols[3]),hx(cols[2])),np.where(light[...,None],hx(cols[1]),hx(cols[0]))); a[on,:3]=c[on]; a[on,3]=255
        fog=np.clip((yy-(GND-34))/34,0,1); f=np.floor((fog+bay(MH,MW)*0.16)*6).clip(0,6)/6*0.45; a[on,:3]=(a[...,:3]*(1-f[...,None])+hx('#35507e')*f[...,None])[on]
    # la base: hangar, torri radio, cupola del radar, finestre
    def block(x,w,h,c='#0e1730',win=0.3):
        put(x,GND-h,x+w,GND,c); put(x,GND-h,x+w,GND-h+1,'#3e5c88'); put(x,GND-h,x+1,GND,'#2a4068')
        for yy in range(int(GND-h+5),GND-4,6):
            for xx in range(x+4,x+w-4,5):
                if r.random()<win: put(xx,yy,xx+2,yy+3,['#ffd27a','#ffb45a','#8fe0f0'][r.integers(0,3)] if r.random()<0.8 else '#fff2c8')
    for x,w,h in((388,60,24),(452,34,40),(490,70,20),(566,44,34),(700,90,18),(800,40,46),(844,66,26),(960,80,22)): block(x,w,h)
    for x,h in((474,96),(822,118),(1010,84)):
        for k in range(h):
            w=1+int(k*0.05); yy=GND-h+k; put(x-w,yy,x-w+1,yy+1,'#46628c'); put(x+w,yy,x+w+1,yy+1,'#2c4268'); 
            if k%7==0: put(x-w,yy,x+w+1,yy+1,'#35507a')
        put(x-1,GND-h-3,x+2,GND-h,'#ff4a3a')
    yy,xx=np.mgrid[0:MH,0:MW]; d=np.hypot(xx-640,(yy-(GND-20))*1.0); m=(d<26)&(yy<GND); a[m]=[*hx('#1c2c50'),255]; m=(d<26)&(d>23.6)&(yy<GND-20); a[m]=[*hx('#7fa6cc'),255]; put(612,GND-20,668,GND,'#141f3e')
    # il piazzale: cemento, strisce, luci di posizione
    for k in range(MH-GND): t=k/(MH-GND); a[GND+k,:]=[*(hx('#2a3f62')*(1-t)+hx('#0c1428')*t),255]
    put(0,GND,MW,GND+1,'#6f92b8'); put(0,GND+1,MW,GND+2,'#1c2a48')
    for x in range(0,MW,46): put(x,GND+10,x+22,GND+12,'#c89a2c'); put(x+30,GND+4,x+33,GND+6,'#ffd27a'); put(x+31,GND+3,x+32,GND+4,'#fff6d0')
    return a
def shed():
    """l'hangar da cui escono i pezzi: sta sempre al bordo sinistro dello schermo"""
    a=np.zeros((MH,MW,4)); put=lambda x0,y0,x1,y1,c: a.__setitem__((slice(int(y0),int(y1)),slice(int(x0),int(x1))),[*hx(c),255])
    # l'hangar da cui escono i pezzi, a sinistra
    put(0,GND-86,150,GND,'#16223e'); 
    for x in range(150): h=int(10*np.sqrt(max(0,1-((x-60)/92.0)**2))); put(x,GND-86-h,x+1,GND-86,'#1d2c4e'); put(x,GND-87-h,x+1,GND-86-h,'#7fa6cc')
    put(148,GND-86,150,GND,'#3e5c88'); put(14,GND-58,128,GND,'#ffb45a'); put(18,GND-54,124,GND,'#6e3c1e')
    for k in range(54): t=k/54; put(18,GND-54+k,124,GND-53+k,'#%02x%02x%02x'%tuple(int(v) for v in hx('#40241c')*(1-t)+hx('#c8763a')*t))
    for x in(30,56,84,110): put(x,GND-54,x+2,GND,'#2a1814'); put(x-3,GND-50,x+5,GND-48,'#fff2c8')
    for x in range(14,128,8): put(x,GND-62,x+4,GND-58,'#f0b428'); put(x+4,GND-62,x+8,GND-58,'#10161c')
    return a[GND-100:GND,0:150]
if __name__=='__main__':
    import os,json,time; from effects import strip; os.makedirs('out/agg',exist_ok=True); J={}; which=sys.argv[1:]; import effects
    def put(n,fr): 
        s=np.concatenate(fr,1); save(s,f'out/agg/{n}.png'); J[n]=dict(image=f'combat/aggancio/{n}.png',size=[fr[0].shape[1],fr[0].shape[0]],frames=len(fr))
    def stack(n,fr): s=np.concatenate(fr,0); save(s,f'out/agg/{n}.png'); J[n]=dict(image=f'combat/aggancio/{n}.png',size=[fr[0].shape[1],fr[0].shape[0]],frames=len(fr),verticale=True)
    t=time.time()
    if not which or 'vasca' in which: put('vasca',[hangar()]); print(time.time()-t); put('cascata',falls()); stack('acqua',water()); put('schiuma',foam())
    print(time.time()-t)
    if not which or 'cielo' in which: put('giorno',[day()]); stack('nuvole',cloudsea()); print(time.time()-t)
    if not which or 'notte' in which: put('notte',[night()]); put('aurora_a',[aurora(2.0,[(0,'#40ffb0'),(0.4,'#30c8c0'),(1,'#6040d0')])]); put('aurora_b',[aurora(5.0,[(0,'#60e8ff'),(0.4,'#8060f0'),(1,'#c040b0')])]); put('base',[ground()]); put('hangar',[shed()])
    old=json.load(open('out/luoghi.json')) if os.path.exists('out/luoghi.json') else {}; old.update(J); json.dump(old,open('out/luoghi.json','w')); print(time.time()-t)
