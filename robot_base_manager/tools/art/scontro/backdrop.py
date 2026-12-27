"""backdrop.py - Lo sfondo dello scontro: tramonto sulla città, a piani separati (il gioco li
muove uno rispetto all'altro). Larghezza W, terreno alla riga GY."""
import numpy as np
from PIL import Image
W,H,GY=1200,330,280
CX=W//2
rng=np.random.default_rng(7)
def hx(h): h=h.lstrip('#'); return np.array([int(h[i:i+2],16) for i in(0,2,4)],float)
BAYER=np.array([[0,8,2,10],[12,4,14,6],[3,11,1,9],[15,7,13,5]])/16-0.47
def bayer(h,w): return np.tile(BAYER,(h//4+1,w//4+1))[:h,:w]
def grad(stops,t):
    ks=np.array([s[0] for s in stops]);cs=np.array([hx(s[1]) for s in stops]); return np.stack([np.interp(t,ks,cs[:,i]) for i in range(3)],-1)
def noise(x,y,seed):
    xi,yi=np.floor(x).astype(int),np.floor(y).astype(int);xf,yf=x-xi,y-yi;u=xf*xf*(3-2*xf);v=yf*yf*(3-2*yf)
    def h(a,b): n=np.sin(a*127.1+b*311.7+seed*74.7)*43758.5453; return n-np.floor(n)
    return (h(xi,yi)*(1-u)+h(xi+1,yi)*u)*(1-v)+(h(xi,yi+1)*(1-u)+h(xi+1,yi+1)*u)*v
def fbm(x,y,seed,o=5):
    s=0;a=0.5;t=0
    for i in range(o): s=s+a*noise(x*2**i,y*2**i,seed+i);t+=a;a*=0.5
    return s/t
Y,X=np.mgrid[0:H,0:W].astype(float)
def save(a,n): Image.fromarray(np.clip(a,0,255).astype(np.uint8)).save(n)
def rgba(): return np.zeros((H,W,4))

SKY=[(0,'#141030'),(0.18,'#231845'),(0.34,'#40235c'),(0.48,'#6b2d68'),(0.60,'#a03c65'),(0.71,'#d25757'),(0.80,'#f07f4e'),(0.89,'#fcae5c'),(1.0,'#ffdc92')]
def sky():
    t=Y/GY; r=np.hypot((X-CX)/1.9,(Y-(GY-74))); t=t+0.20*np.exp(-(r/95)**2)-0.10*np.clip(np.abs(X-CX)/CX,0,1)**1.4
    n=26; tq=np.round((np.clip(t,0,1)+bayer(H,W)/n*0.62)*n)/n
    a=np.dstack([grad(SKY,np.clip(tq,0,1)),np.full((H,W),255.0)])
    st=rng.random((H,W)); m=(st>0.9986)&(Y<120)&(t<0.45); a[m,:3]=a[m,:3]*0.4+hx('#ffe9d0')*0.6
    return a
def sun():
    a=rgba(); cy=GY-86; R=60; d=np.hypot(X-CX,Y-cy); m=d<=R
    t=(Y-(cy-R))/(2*R); c=grad([(0,'#fff3b8'),(0.28,'#ffd25e'),(0.5,'#ff8f3c'),(0.72,'#f24c2a'),(1,'#c4212a')],np.round((t+bayer(H,W)/14)*14)/14)
    a[m,:3]=c[m]; a[m,3]=255
    for y0,g in ((cy-4,1),(cy+7,2),(cy+17,3),(cy+28,4),(cy+40,5)): a[y0:y0+g,:,3]=0   # le strisce del logo
    return a
def clouds(seed,scale,thr,y0,y1,lit,mid,dark,squash=5.0):
    x=X/scale;y=Y/(scale/squash)
    warp=fbm(x*0.6,y*0.6,seed+30,3)*1.6
    d=fbm(x+warp,y,seed); band=np.clip(1-np.abs((Y-(y0+y1)/2)/((y1-y0)/2)),0,1)**0.6*(1-0.30*np.exp(-((X-CX)/150)**2)); d=d*band-thr
    sx=np.sign(CX-X)*np.clip(np.abs(CX-X)/300,0,1); e=np.zeros_like(d); 
    dl=fbm(x+warp+sx*7/scale*1.4,y+5/(scale/squash),seed)*band-thr
    a=rgba(); m=d>0; l=np.clip((d-dl)*9+0.36-d*2.2+(Y-y0)/(y1-y0)*0.25,0,0.999); n=5
    lq=np.floor((l+bayer(H,W)*0.12)*n)/(n-1); pal=[(0,dark),(0.45,mid),(1,lit)]
    glow=np.exp(-(np.abs(X-CX)/330)**2); a[...,:3]=grad(pal,np.clip(lq*(0.55+0.6*glow),0,1)); a[m,3]=255; return a
def mountains():
    a=rgba(); xs=np.arange(W)
    for (base,amp,sd,col,rim) in ((58,40,3,'#8a3a62','#d8695a'),(40,30,9,'#6b2f5c','#b9525a')):
        h=base*0.5+amp*(fbm(xs/110.0,np.zeros(W),sd,5)); 
        if sd==3:   # il vulcano
            v=92-np.abs(xs-(CX-265))*0.50-6*np.exp(-((xs-(CX-265))/7.0)**2); h=np.maximum(h,np.where(v>60,60+(v-60)*0.9,v*0.98))
        top=(GY-h).astype(int)
        for x in xs:
            a[top[x]:GY,x,:3]=hx(col); a[top[x]:GY,x,3]=255
            s=np.sign(CX-x); 
            if 0<x<W-1 and (top[x+1 if s<0 else x-1]>top[x] or top[x]<=min(top[x-1],top[x+1])): a[top[x]:top[x]+1,x,:3]=hx(rim)
            if sd==3 and h[x]>66: 
                sn=int((h[x]-66)*0.8+2*np.sin(x*0.9)); a[top[x]:top[x]+max(sn,0),x,:3]=hx('#f0a07e') if s*(x-(CX-265))>0 else hx('#b85f74')
        # foschia alla base
        t=np.clip((Y-(GY-46))/46,0,1); q=np.floor((t+bayer(H,W)*0.18)*6)/6; k=(a[...,3]>0); mixc=hx('#ee8a5a'); a[k,:3]=(a[...,:3]*(1-0.55*q[...,None])+mixc*0.55*q[...,None])[k]
    return a
def rect(a,x0,y0,x1,y1,c): 
    x0,x1=max(int(x0),0),min(int(x1),W);y0,y1=max(int(y0),0),min(int(y1),H)
    if x1>x0 and y1>y0: a[y0:y1,x0:x1,:3]=hx(c) if isinstance(c,str) else c; a[y0:y1,x0:x1,3]=255
def city_far():
    a=rgba(); r=np.random.default_rng(21)
    for depth,(col,rim,win,hmin,hmax,wmin,wmax,hz) in enumerate((('#7a3358','#e87a56','#ffc070',18,50,8,18,0.62),('#4f2450','#dd6a50','#ffcf7a',14,62,10,24,0.42))):
        x=-6
        while x<W:
            w=int(r.integers(wmin,wmax)); h=int(r.integers(hmin,hmax)*(1.0-0.32*np.exp(-((x-CX)/120)**2))); y=GY-h
            rect(a,x,y,x+w,GY,col)
            kind=r.integers(0,6)
            if kind==0: rect(a,x+w//2,y-9,x+w//2+1,y,col)
            if kind==1: rect(a,x+2,y-4,x+w-2,y,col); y2=y-4; rect(a,x+2,y2,x+w-2,y2+1,rim)
            if kind==2 and w>12: 
                for i in range(w//2): rect(a,x+i,y-i//2,x+w-i,y-i//2+1,col)
            side=x if x+w/2>CX else x+w-1
            rect(a,x,y,x+w,y+1,rim); rect(a,side,y,side+1,GY-6,rim)
            for wy in range(y+3,GY-3,3):
                for wx in range(x+2,x+w-2,2):
                    if r.random()<(0.10 if depth==0 else 0.17): a[wy,min(max(wx,0),W-1),:3]=hx(win) if r.random()<0.8 else hx('#8fd8e8')
            x+=w+int(r.integers(0,3))
        if depth==0:   # la torre della radio
            tx=CX+212; 
            for i in range(96):
                hw=1.0+(i/96)**2.2*13; y=GY-96+i
                for s in(-1,1): rect(a,tx+s*hw,y,tx+s*hw+1.6,y+1,'#c4404a' if (i//12)%2==0 else '#f0b08a')
                if i%7==0: rect(a,tx-hw,y,tx+hw+1,y+1,'#a83a4c')
                if i in(34,62): rect(a,tx-hw-2,y-2,tx+hw+3,y+2,'#d86a58')
            rect(a,tx,GY-112,tx+1,GY-94,'#f0b08a')
        k=a[...,3]>0; t=np.clip((Y-(GY-70))/70,0,1); q=np.floor((t+bayer(H,W)*0.16)*7)/7
        a[k,:3]=(a[...,:3]*(1-hz*q[...,None])+hx('#f08a56')*hz*q[...,None])[k]
    return a
def city_near():
    a=rgba(); em=rgba(); r=np.random.default_rng(5); x=-10
    walls=[('#2b1a3a','#38234a','#1d1129'),('#33203c','#44294a','#23142c'),('#262042','#332b56','#181430'),('#3a2338','#4c2f46','#271628')]
    while x<W+10:
        w=int(r.integers(26,52)); d=abs(x+w/2-CX)/CX; h=int(r.integers(18,44)+(26+22*d)*(r.random()**2.2)+12*d); y=GY-h; base,li,dk=walls[r.integers(0,4)]
        left=x+w/2<CX; sw=int(r.integers(5,10))
        rect(a,x,y,x+w,GY,base)
        sx0,sx1=(x+w-sw,x+w) if left else (x,x+sw)     # il fianco che guarda il sole
        rect(a,sx0,y,sx1,GY,'#7c3648'); 
        t=np.linspace(0,1,GY-y)[:,None]; cc=(hx('#e8704a')*(1-t)+hx('#9a4048')*t)
        xa,xb=max(sx0,0),min(sx1,W)
        if xb>xa: a[y:GY,xa:xb,:3]=cc[:,None,:]
        rect(a,x,y,x+w,y+1,'#ff9a5e'); rect(a,x,y+1,x+w,y+3,li); rect(a,x,y+3,x+w,y+4,dk)
        # piani e finestre
        fl=int(r.integers(6,8)); style=r.integers(0,4); fx0,fx1=(x+2,sx0-1) if left else (sx1+1,x+w-2)
        for fy in range(y+7,GY-6,fl):
            if style==3: rect(a,fx0,fy,fx1,fy+3,dk)
            for wx in range(fx0+1,fx1-2,5 if style!=1 else 4):
                on=r.random()<0.42; c=['#ffd884','#ffbf5c','#ffe9b0','#9be4ee'][int(r.choice(4,p=[.45,.3,.15,.1]))] if on else dk
                ww=3 if style!=1 else 2; hh=3 if style!=2 else 4; rect(a,wx,fy,wx+ww,fy+hh,c)
                if on: rect(em,wx,fy,wx+ww,fy+hh,c); rect(a,wx,fy+hh-1,wx+ww,fy+hh,'#d8863c' if c!='#9be4ee' else '#5aa8c0')
                elif r.random()<0.3: rect(a,wx,fy,wx+ww,fy+1,li)
            rect(a,fx0,fy+fl-2,fx1,fy+fl-1,dk if style!=0 else li)
            for wx in range(sx0+1,sx1-1,3): rect(a,wx,fy,wx+1,fy+3,'#6a2c44')
        # tetto: serbatoi, antenne, insegne
        k=r.integers(0,6)
        if k in(0,3): 
            tx=x+int(r.integers(4,max(5,w-14))); rect(a,tx,y-7,tx+8,y-1,dk); rect(a,tx,y-7,tx+8,y-6,'#e8704a'); rect(a,tx+(7 if left else 0),y-7,tx+(8 if left else 1),y-1,'#ff9a5e'); rect(a,tx+1,y-1,tx+2,y,dk); rect(a,tx+6,y-1,tx+7,y,dk)
        if k in(1,3,4):
            tx=x+int(r.integers(4,w-4)); hh=int(r.integers(9,18)); rect(a,tx,y-hh,tx+1,y,'#1d1129'); rect(a,tx-2,y-hh+3,tx+3,y-hh+4,'#1d1129'); rect(em,tx,y-hh-1,tx+1,y-hh,'#ff4a3a'); rect(a,tx,y-hh-1,tx+1,y-hh,'#ff4a3a')
        if k==2 and w>34: # insegna luminosa verticale
            tx=fx0+2; c=['#ff4a5a','#3ad6d0','#ffcf3a'][r.integers(0,3)]; rect(a,tx-1,y+8,tx+7,min(y+34,GY-8),'#120a1c'); 
            for j in range(4):
                yy=y+10+j*6
                if yy+4<GY-9: 
                    pat=r.random((4,5))>0.42
                    for py in range(4):
                        for pxx in range(5):
                            if pat[py,pxx]: rect(a,tx+pxx,yy+py,tx+pxx+1,yy+py+1,c); rect(em,tx+pxx,yy+py,tx+pxx+1,yy+py+1,c)
        if k==5:
            for tx in range(x+3,x+w-6,7): rect(a,tx,y-3,tx+5,y,dk); rect(a,tx,y-3,tx+5,y-2,'#b8543f')
        x+=w+int(r.integers(1,5))
    # base: alberi e marciapiede in ombra
    for x in range(0,W,1):
        n=int(3+5*fbm(np.array(x/9.0),np.array(0.0),40,3)+ (3 if (x//23)%3==0 else 0)); rect(a,x,GY-n,x+1,GY,'#1a1026')
        if n>7: rect(a,x,GY-n,x+1,GY-n+1,'#7a3444')
    return a,em
def ground():
    a=rgba(); h=H-GY; yy=Y-GY; m=yy>=0
    d=np.abs(X-CX)/(90+yy*3.0); refl=np.exp(-d**2)
    base=grad([(0,'#5e2c42'),(0.10,'#3a2036'),(0.35,'#241729'),(1,'#120c18')],np.clip(yy/h,0,1))
    n=fbm(X/16.0,Y/2.2,50,4); lvl=np.floor(((n-0.5)*1.6+bayer(H,W)*0.25)*3)/3
    c=base*(1+0.35*lvl[...,None])+hx('#ff8a4a')*(np.floor((refl*np.clip(0.62-yy/70,0,1)+ (n-0.5)*0.35+bayer(H,W)*0.1)*6)/6).clip(0,1)[...,None]*0.75
    a[m,:3]=c[m]; a[m,3]=255
    rect(a,0,GY,W,GY+1,'#f08a58'); rect(a,0,GY+1,W,GY+2,'#8a3c4a')
    # corsie in prospettiva, strisce e crepe
    for y,l,g,t in((GY+9,14,16,1),(GY+27,30,34,2)):
        off=0
        for x in range(-20,W,l+g): 
            rect(a,x,y,x+l,y+t,'#d8a05a' if abs(x-CX)<330 else '#8a6048')
    r=np.random.default_rng(3)
    for _ in range(26):
        x=r.integers(0,W);y=GY+int(r.integers(4,h-4)); 
        for i in range(int(r.integers(8,30))): 
            x+=int(r.choice([1,1,2]));y+=int(r.choice([-1,0,0,0,1])); 
            if GY+2<y<H and x<W: a[y,x,:3]*=0.45
    return a
def foreground():
    """macerie e mezzi minuscoli in primo piano: servono a far capire quanto sono grandi i due"""
    a=rgba(); em=rgba(); r=np.random.default_rng(12)
    def tank(x,y,s):
        body='#2a3a2c';li='#566a40';dk='#121a14'
        rect(a,x,y-4,x+17,y-1,body);rect(a,x+1,y-4,x+16,y-3,li);rect(a,x+1,y-1,x+16,y+1,dk)
        for i in range(2,16,3): rect(a,x+i,y-1,x+i+1,y,'#4a5448')
        rect(a,x+5,y-8,x+13,y-4,body);rect(a,x+5,y-8,x+13,y-7,li); 
        rect(a,*( (x+13,y-7,x+22,y-6) if s>0 else (x-4,y-7,x+5,y-6)),li); rect(em,x+(16 if s>0 else 0),y-3,x+(17 if s>0 else 1),y-2,'#ffe9a0'); rect(a,x+(16 if s>0 else 0),y-3,x+(17 if s>0 else 1),y-2,'#ffe9a0')
    def car(x,y,c,s):
        rect(a,x,y-3,x+10,y,c);rect(a,x+2,y-5,x+8,y-3,'#1a1626');rect(a,x+2,y-6,x+8,y-5,c);rect(a,x+1,y,x+3,y+1,'#0a0810');rect(a,x+7,y,x+9,y+1,'#0a0810')
        fx=x+9 if s>0 else x; bx=x if s>0 else x+9; rect(a,fx,y-2,fx+1,y-1,'#fff0b0');rect(em,fx,y-2,fx+1,y-1,'#fff0b0');rect(a,bx,y-2,bx+1,y-1,'#ff4030');rect(em,bx,y-2,bx+1,y-1,'#ff4030')
    for x in(CX-392,CX-350,CX-470): tank(x,GY+40,1)
    tank(CX+352,GY+40,-1); tank(CX+452,GY+40,-1)
    for x,c in((CX-96,'#b8372c'),(CX-60,'#d8c8a8'),(CX+44,'#3a5a7a'),(CX+92,'#c89a30'),(CX-560,'#8a8a92'),(CX+530,'#b8372c')): car(x,GY+int(r.integers(17,21)),c,1 if x<CX else -1)
    for cx,wd,ht in((CX-540,120,20),(CX-250,60,10),(CX+230,80,13),(CX+560,150,24),(CX+20,40,6)):
        for i in range(int(wd*0.9)):
            x=cx+int(r.normal(0,wd/3.4)); t=np.exp(-((x-cx)/(wd/2.6))**2); y=H-int(r.random()*ht*t); s=int(r.integers(2,8)); c=['#0d0813','#150d1c','#1e1326','#2a1a30'][r.integers(0,4)]
            rect(a,x,y-s,x+s+int(r.integers(0,5)),H,c); rect(a,x,y-s,x+s,y-s+1,'#8a4048' if r.random()<0.5 else '#4a2838')
        for i in range(3): x=cx+int(r.integers(-wd//4,wd//4)); hh=int(r.integers(6,14)); [rect(a,x+j//3,H-ht//2-j,x+j//3+1,H-ht//2-j+1,'#5a3040') for j in range(hh)]
    return a,em
if __name__=='__main__':
    import os; o='out/'; os.makedirs(o,exist_ok=True)
    L={}
    L['cielo']=sky(); L['sole']=sun(); L['nuvole_a']=clouds(4,150,0.44,20,150,'#f58a62','#a84668','#5a2a5e'); L['nuvole_b']=clouds(17,95,0.475,120,226,'#ffc478','#ee7a58','#a5405f',7.0)
    L['monti']=mountains(); L['citta_lontana']=city_far(); L['citta'],L['luci']=city_near(); L['strada']=ground(); L['primo_piano'],_=foreground()
    for k,v in L.items(): save(v,o+k+'.png')
    c=Image.new('RGBA',(W,H))
    for k in('cielo','sole','nuvole_a','nuvole_b','monti','citta_lontana','citta','strada','primo_piano'): c.alpha_composite(Image.open(o+k+'.png'))
    c.save(o+'anteprima_sfondo.png')
