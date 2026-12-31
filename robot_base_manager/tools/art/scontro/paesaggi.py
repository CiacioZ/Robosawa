"""paesaggi.py - Dove si combatte: un paesaggio per regione, ripreso dalla cartolina della mappa del mondo
(vedute.py). Stessi piani e stesse misure di backdrop.py, che resta lo sfondo della regione della base.
    python3 paesaggi.py out/ [giappone africa ...]     # → out/luogo_<regione>_<piano>.png e l'anteprima
    python3 paesaggi.py installa ../../../assets/art   # li copia nel gioco e aggiorna art.json
In gioco si vedono 200 righe (dalla 130 in giù) e, al centro, da 620 a 820 colonne: il Robot sta a CX-140,
il mostro a CX+140, quindi le cose da guardare vanno al centro e ai lati. Neve, petali, lucciole e luccichii
li muove il gioco (PlaceAir)."""
import sys,os,json,numpy as np
np.seterr(all='ignore')
from PIL import Image,ImageDraw
from backdrop import W,H,GY,CX,X,Y,hx,grad,bayer,fbm,rect,save
from oltre import poly,edge
PIANI=('cielo','sole','nuvole_a','nuvole_b','monti','citta_lontana','citta','luci','strada','primo_piano')
XS=np.arange(W); DITH=bayer(H,W)
def rgba(w=W,h=H): return np.zeros((h,w,4))
def mix(a,b,t): return hx(a)*(1-t)+hx(b)*t
def tohex(c): return '#%02x%02x%02x'%tuple(int(v) for v in np.clip(c,0,255))
def quant(t,n,d=0.6): return np.clip(np.round((np.clip(t,0,1)+DITH/n*d)*n)/n,0,1)
# ---- cielo
def sky(stops,sun=None,n=26,stars=0,edge_dark=0.08):
    """stops da 0 (in cima) a 1 (orizzonte); sun = (x, y, quanto è larga la luce, quanta)"""
    t=np.clip(Y/GY,0,1)
    if sun: x,y,s,g=sun; t=t+g*np.exp(-(np.hypot((X-x)/1.9,Y-y)/s)**2)
    t=t-edge_dark*np.clip(np.abs(X-CX)/CX,0,1)**1.4; q=quant(t,n)
    a=np.dstack([grad(stops,q),np.full((H,W),255.0)])
    if stars:
        r=np.random.default_rng(31); st=r.random((H,W)); m=(st>1-stars)&(Y<GY-52)&(t<0.62); big=(st>1-stars*0.10)&m; k=r.uniform(0.35,0.95,(H,W))
        a[m,:3]=(a[...,:3]*(1-k[...,None])+hx('#f4f4ff')*k[...,None])[m]
        for y,x in zip(*np.nonzero(big)):
            for dx,dy in((1,0),(-1,0),(0,1),(0,-1)):
                if 0<=x+dx<W: a[y+dy,x+dx,:3]=a[y+dy,x+dx,:3]*0.55+hx('#c8d8ff')*0.45
    return a
def disc(a,x,y,r,stops,n=10):
    d=np.hypot(X-x,Y-y); m=d<r-0.1; t=np.clip((Y-(y-r))/(2*r),0,1); a[m,:3]=grad(stops,quant(t,n))[m]; a[m,3]=255; return m
def halo(a,x,y,r,c,alpha=150,steps=5):
    d=np.hypot(X-x,Y-y); k=np.floor((np.clip(1-d/r,0,1)**1.6+DITH*0.12)*steps)/steps; m=(k>0)&(a[...,3]<k*alpha); a[m,:3]=hx(c); a[m,3]=(k*alpha)[m]
def cumulus(seed,y0,y1,scale,thr,lit,mid,dark,squash=2.4,light=(-0.7,-1.0),flat=0.0):
    """nuvole gonfie, illuminate da light; flat: quanto sono piatte sotto"""
    x=X/scale;y=Y/(scale/squash); w=fbm(x*0.7,y*0.7,seed+30,3)*1.2; band=np.clip(1-np.abs((Y-(y0+y1)/2)/((y1-y0)/2)),0,1)**0.55
    d=fbm(x+w,y,seed)*band-thr-flat*np.clip((Y-(y0+y1)/2)/(y1-y0),0,1); dl=fbm(x+w+light[0]*6/scale,y+light[1]*5/(scale/squash),seed)*band-thr
    a=rgba(); m=d>0; l=np.clip((d-dl)*10+0.55-d*1.4-(Y-(y0+y1)/2)/(y1-y0)*0.35,0,0.999); lq=np.floor((l+DITH*0.13)*5).clip(0,4)/4; a[...,:3]=grad([(0,dark),(0.5,mid),(1,lit)],lq); a[m,3]=255; return a
# ---- terra lontana
def haze(a,c,high,much,base=GY,steps=7):
    """foschia: il colore dell'aria sale dalla base"""
    k=a[...,3]>0; t=np.clip((Y-(base-high))/high,0,1); q=np.floor((t+DITH*0.17)*steps).clip(0,steps)/steps; a[k,:3]=(a[...,:3]*(1-much*q[...,None])+hx(c)*much*q[...,None])[k]; return a
def heights(base,amp,freq,seed,o=5): return base+amp*(fbm(XS/freq,np.zeros(W),seed,o)-0.5)*2
def fill(a,h,c,rim=None,light=-1,shade=None,sh=0.0,bottom=GY):
    """riempie sotto il profilo h (altezza sul terreno, per colonna); rim: il bordo in luce; shade: le pieghe in ombra"""
    top=np.clip(bottom-h,0,H).astype(int); m=(Y>=top[None,:])&(Y<bottom); a[m,:3]=hx(c); a[m,3]=255
    if shade is not None: n=fbm(X/9.0+Y*0.10*light,Y/16.0,int(sh*100)+7,4); s=m&(n+DITH*0.10>0.53); a[s,:3]=hx(shade)
    if rim is not None:
        up=np.roll(top,light)>=top; e=m&(Y==top[None,:]); a[e&up[None,:],:3]=hx(rim); e=m&(Y==top[None,:]+1)&(np.roll(top,light)>top)[None,:]; a[e,:3]=hx(rim)
    return top
def ridge(base,amp,freq,seed,c,rim=None,light=-1,shade=None,o=5): a=rgba(); fill(a,heights(base,amp,freq,seed,o),c,rim,light,shade,seed/100); return a
def crags(a,peaks,c,lit,dark,snow=None,snow_dark=None,line=0.42,light=-1,seed=3,rough=5.0,base=GY):
    """montagne a punta: peaks = [(x, altezza, metà larghezza)]; la faccia verso la luce è chiara, le creste scendono a zigzag"""
    r=np.random.default_rng(seed)
    for x0,h,w in peaks:
        n1=(fbm(XS/7.0,np.zeros(W),seed+int(x0)%50,4)-0.5)*rough*2; prof=h*(1-np.abs(XS-x0)/w)**1.0+n1*(1-np.abs(XS-x0)/w).clip(0,1)**0.5; prof=np.where(np.abs(XS-x0)<w,prof,0); top=(base-prof.clip(0)).astype(int)
        m=(Y>=top[None,:])&(Y<base)&(np.abs(X-x0)<w); zig=(fbm(Y/7.0,np.zeros((H,W)),seed+11,3)-0.5)*w*0.34+(fbm(Y/3.0,X*0,seed+17,2)-0.5)*w*0.10
        left=(X-x0-zig)*light>0; a[m,:3]=hx(dark); a[m,3]=255; a[m&left,:3]=hx(lit); mid=fbm(X/8.0+Y/14.0*light,Y/20.0,seed+5,4); a[m&(np.abs(mid-0.5)<0.055+DITH*0.03),:3]=hx(c); a[m&left&(mid>0.62),:3]=hx(c); a[m&~left&(mid<0.36),:3]=hx(c)
        if snow:
            depth=(Y-(base-h))/h; cut=line+(fbm(X/5.0,Y*0,seed+23,3)-0.5)*0.42+(np.abs(((X-x0)/w*7)%1-0.5)-0.25)*0.18; s=m&(depth<cut); a[s&left,:3]=hx(snow); a[s&~left,:3]=hx(snow_dark); a[s&~left&(mid>0.60),:3]=hx(snow)
    return a
def cone(a,x0,h,w,lit,mid,dark,snow,snow_dark,crater=9,line=0.42,light=-1,power=1.35,base=GY):
    """un vulcano dal profilo morbido, con la neve che cola"""
    u=np.abs(XS-x0)/w; prof=np.where(u<1,h*(1-u)**power,0); prof=np.minimum(prof,h*(1-crater/w)**power); prof=np.nan_to_num(prof)-np.where(np.abs(XS-x0)<crater,2.6*fbm(XS/5.0,XS*0,3,3),0); top=(base-prof).astype(int); m=(Y>=top[None,:])&(Y<base)&(np.abs(X-x0)<w)
    zig=(fbm(Y/11.0,X*0,5,3)-0.5)*w*0.10; s=np.clip(((X-x0-zig)*-light)/(Y-(base-h)+18)*0.55+0.5,0,1); a[m,:3]=grad([(0,lit),(0.45,mid),(1,dark)],np.floor((s+DITH*0.10)*5).clip(0,4)/4)[m]; a[m,3]=255
    th=(X-x0)/(Y-(base-h)+26); run=fbm(th*7.0,Y*0,9,3); depth=(Y-(base-h))/h; k=m&(depth<line*(0.45+1.25*run)+np.maximum(0,np.sin(th*19))*0.09); a[k,:3]=np.where(((X-x0-zig)*light>0)[k][:,None],hx(snow),hx(snow_dark)); return a
# ---- terreno
def floor(stops,seed,grain=(16.0,2.2),rough=0.35,glow=None,first=None,second=None):
    """il terreno in prospettiva; glow = (x, larghezza, colore, quanto): il riflesso della luce"""
    a=rgba(); h=H-GY; yy=Y-GY; m=yy>=0; n=fbm(X/grain[0],Y/grain[1],seed,4); lvl=np.floor(((n-0.5)*1.7+DITH*0.25)*3)/3; c=grad(stops,np.clip(yy/h,0,1))*(1+rough*lvl[...,None])
    if glow: x,w,col,g=glow; k=np.exp(-((X-x)/(w+yy*3.0))**2)*np.clip(0.75-yy/70,0,1); c=c+hx(col)*(np.floor((k+(n-0.5)*0.4+DITH*0.1)*6)/6).clip(0,1)[...,None]*g
    a[m,:3]=np.clip(c,0,255)[m]; a[m,3]=255
    if first: rect(a,0,GY,W,GY+1,first)
    if second: rect(a,0,GY+1,W,GY+2,second)
    return a
def shallows(stops,glint,foam,seed,glow=None):
    """acqua bassa: onde in prospettiva, più larghe verso chi guarda"""
    a=rgba(); h=H-GY; yy=Y-GY; m=yy>=0; z=1.0/(np.clip(yy,0,None)+5.0); u=X*z*2.2; v=np.log(np.clip(yy,0,None)+5)*6.0; n=fbm(u+v*0.3,v*1.7,seed,4); c=grad(stops,quant(yy/h+(n-0.5)*0.35,9))
    if glow: x,w,col,g=glow; k=np.exp(-((X-x)/(w+yy*2.4))**2); c=c+hx(col)*(np.floor((k*(0.4+n)+DITH*0.12)*5)/5).clip(0,1)[...,None]*g
    a[m,:3]=np.clip(c,0,255)[m]; a[m,3]=255; w=m&(np.abs(n-0.61)<0.009+0.010*(yy<8)); a[w,:3]=a[w,:3]*0.35+hx(glint)*0.65; w=m&(n>0.755); a[w,:3]=hx(foam); rect(a,0,GY,W,GY+1,foam); return a
# ---- piante e case
def pine(a,x,y,h,c,lit,snow=None,light=-1):
    for i in range(int(h)):
        t=i/h; tier=(t*4.0)%1.0; w=(0.6+(t*0.75+tier*0.45)*h*0.27); yy=y-h+i; rect(a,x-w,yy,x+w+1,yy+1,c); rect(a,(x-w) if light<0 else x+w,yy,(x-w+max(1,w*0.4)) if light<0 else x+w+1,yy+1,lit)
        if snow and tier<0.42 and i>1: rect(a,x-w*0.9,yy,x+w*(0.5 if light<0 else 0.9),yy+1,snow)
    rect(a,x,y-1,x+1,y+2,'#2a1c1c')
def palm(a,x,y,h,lean,trunk,leaf,lit,size=13,seed=0):
    r=np.random.default_rng(seed)
    for i in range(int(h)): t=i/h; xx=x+lean*t**1.6; rect(a,xx-1.3+t*0.4,y-i,xx+1.6-t*0.5,y-i+1,trunk if i%4 else tohex(hx(trunk)*0.72))
    tx,ty=x+lean,y-h
    for k in range(9):
        an=np.pi*(k/8.0)*1.25-np.pi*0.125+r.uniform(-0.1,0.1); L=size*r.uniform(0.85,1.15)
        for i in range(int(L*1.5)): t=i/(L*1.5); px=tx+np.cos(an)*L*t; py=ty-np.sin(an)*L*t*0.75+L*0.62*t*t; rect(a,px,py,px+1.4,py+1+(1.8*(1-t)),lit if k%3==1 else leaf); 
def tower_block(a,em,x,y,w,base,lit,dark,win=None,dens=0.4,r=None,step=(3,4),light=-1):
    rect(a,x,y,x+w,base,dark); sw=max(2,int(w*0.34)); rect(a,x if light<0 else x+w-sw,y,x+sw if light<0 else x+w,base,lit); rect(a,x,y,x+w,y+1,tohex(hx(lit)*1.15))
    if win:
        for wy in range(int(y)+3,int(base)-3,step[1]):
            for wx in range(int(x)+2,int(x+w)-2,step[0]):
                if r.random()<dens: rect(a,wx,wy,wx+1,wy+2,win); (rect(em,wx,wy,wx+1,wy+2,win) if em is not None else None)
def mound(a,cx,wd,ht,cols,rim,seed,bottom=H):
    """sassi o cespugli in primo piano, sul bordo basso"""
    r=np.random.default_rng(seed)
    for i in range(int(wd*0.55)):
        x=cx+r.normal(0,wd/3.3); t=np.exp(-((x-cx)/(wd/2.5))**2); hh=(4+r.random()*ht)*t; w=r.uniform(3,8); m=poly(a,[(x-w,bottom),(x-w*0.8,bottom-hh*0.6),(x-w*0.2,bottom-hh),(x+w*0.5,bottom-hh*0.85),(x+w,bottom)],cols[int(r.integers(0,len(cols)))]); edge(a,m,rim)
# ---- Giappone: alba, il sole rosso dietro il torii, il vulcano
def giappone():
    r=np.random.default_rng(1); S=[(0,'#23408e'),(0.24,'#3f62b8'),(0.44,'#7d8ad6'),(0.60,'#bf9cd2'),(0.74,'#eeb2c2'),(0.87,'#ffd3b6'),(1,'#fff0d2')]; L={}
    L['cielo']=sky(S,(CX-40,GY-70,120,0.10)); a=rgba(); halo(a,CX-44,GY-96,70,'#ffb090',120); disc(a,CX-44,GY-96,31,[(0,'#ff6a4a'),(0.5,'#ee3a2c'),(1,'#cf2030')]); L['sole']=a
    L['nuvole_a']=cumulus(5,GY-178,GY-96,150,0.47,'#ffe9e4','#f2bccb','#b893c8',4.4); L['nuvole_b']=cumulus(19,GY-86,GY-34,120,0.49,'#fff2e6','#fbcfc6','#d9a6c4',6.0)
    m=ridge(26,16,120,3,'#8c8fca','#b9b0e0'); cone(m,CX+44,124,250,'#aeb0ec','#7a84cc','#4f5aa6','#ffffff','#c9cff4',10); haze(m,'#f2c0cc',60,0.72); L['monti']=m
    f=rgba(); em=rgba(); fill(f,heights(11,7,60,8),'#6d72b4','#a9a6dc')                          # l'altra riva: città e pagoda
    for x in list(range(CX-430,CX-190,11))+list(range(CX+178,CX+440,12)):
        w=int(r.integers(7,12)); h=int(r.integers(16,44)); tower_block(f,em,x,GY-h,w,GY,'#c7a8d6','#7a78b8','#ffe9a0',0.22,r)
    def pagoda(a,x,y,n,w,h,c,roof,lit):
        for i in range(n):
            t=i/n; ww=w*(1-0.42*t); yy=y-i*h; rect(a,x-ww*0.52,yy-h+3,x+ww*0.52,yy,c); rect(a,x-ww*0.52,yy-h+3,x-ww*0.30,yy,lit); rect(a,x-2,yy-h+6,x+2,yy-1,'#ffd98a')
            m=poly(a,[(x-ww,yy-h+4),(x-ww*0.84,yy-h),(x-ww*0.45,yy-h-4),(x+ww*0.45,yy-h-4),(x+ww*0.84,yy-h),(x+ww,yy-h+4)],roof); edge(a,m,'#8f9ad8')
        rect(a,x,y-n*h-16,x+1,y-n*h-3,'#e8b84a'); [rect(a,x-2,y-n*h-14+k*3,x+3,y-n*h-13+k*3,'#e8b84a') for k in range(3)]
    haze(f,'#f6c6c6',34,0.55); pagoda(f,CX+262,GY-6,5,19,15,'#b03a44','#34407e','#d8605a'); L['citta_lontana']=f
    c=rgba()                                                                                     # il torii nell'acqua e gli scogli coi pini
    def torii(x,y,h,w):
        R,RD,K='#e8402a','#a82434','#2a2448'
        for s in(-1,1):
            for i in range(int(h)): xx=x+s*(w*0.40+(i/h)*3.5); rect(c,xx-2.6,y-h+i,xx+2.8,y-h+i+1,RD); rect(c,xx-2.6,y-h+i,xx-0.6,y-h+i+1,R)
            xx=x+s*(w*0.40+3.5); rect(c,xx-4,y-7,xx+4,y,K); rect(c,xx-4,y-7,xx+4,y-6,'#5a4a80')
        rect(c,x-w*0.47,y-h+11,x+w*0.47,y-h+15,R); rect(c,x-w*0.47,y-h+14,x+w*0.47,y-h+15,RD); rect(c,x-3,y-h+3,x+3,y-h+11,'#ffd23a'); rect(c,x-2,y-h+4,x+2,y-h+10,'#8a5a1a')
        for i in range(int(w*0.68)): t=i/(w*0.68); d=t**3*6; [rect(c,x+s*i,y-h-1-d,x+s*i+1,y-h+4-d,R) or rect(c,x+s*i,y-h-4-d,x+s*i+1,y-h-1-d,K) or rect(c,x+s*i,y-h-4-d,x+s*i+1,y-h-3-d,'#6a5a98') for s in(-1,1)]
    torii(CX-44,GY+3,72,78)
    for x,w,h in((CX-268,46,17),(CX+292,52,20),(CX-396,40,15),(CX+402,44,16)):
        m=poly(c,[(x-w,GY+1),(x-w*0.8,GY-h*0.6),(x-w*0.3,GY-h),(x+w*0.35,GY-h*0.8),(x+w*0.8,GY-h*0.3),(x+w,GY+1)],'#3b3f78'); edge(c,m,'#9a8fd0'); edge(c,m,'#7a78bc',-1,0)
        for k in range(3): xx=x+(k-1)*w*0.42; hh=26+8*((k*7)%3); rect(c,xx,GY-h*0.7-hh*0.55,xx+2,GY-h*0.5,'#3a2a3c'); [poly(c,[(xx-q,yy+4),(xx-q*0.5,yy),(xx+q*0.6,yy-1),(xx+q,yy+3)],'#2f6a62') is None or rect(c,xx-q*0.5,yy,xx+q*0.4,yy+1,'#6fb08a') for q,yy in((13,GY-h*0.7-hh*0.42),(10,GY-h*0.7-hh*0.66),(6,GY-h*0.7-hh*0.88))]
    L['citta']=c; L['luci']=em
    L['strada']=shallows([(0,'#f7c3c0'),(0.14,'#b9a2d8'),(0.40,'#6f86cc'),(0.75,'#3c5fae'),(1,'#274488')],'#ffe6dc','#ffffff',61,(CX-44,34,'#ff7a5a',0.55))
    p=rgba()
    for cx,wd,ht,sd in((CX-380,110,24,3),(CX+392,120,27,4),(CX-150,46,8,5),(CX+190,60,9,6)): mound(p,cx,wd,ht,['#1f2550','#262e60','#30386e'],'#6a70b4',sd)
    L['primo_piano']=p; return L
# ---- Africa: oro, la montagna bianca, le acacie
def africa():
    r=np.random.default_rng(2); L={}; S=[(0,'#9c3226'),(0.18,'#c44c28'),(0.38,'#e87a2c'),(0.58,'#fba63c'),(0.77,'#ffce62'),(0.9,'#ffe590'),(1,'#fff4c0')]
    L['cielo']=sky(S,(CX+34,GY-60,130,0.14)); a=rgba(); halo(a,CX+30,GY-84,86,'#fff0a8',130); disc(a,CX+30,GY-84,36,[(0,'#ffffff'),(0.5,'#fffbe0'),(1,'#ffe48a')]); L['sole']=a
    L['nuvole_a']=cumulus(7,GY-170,GY-104,190,0.50,'#ffdc8a','#f29a4c','#b85a3a',6.0); L['nuvole_b']=cumulus(23,GY-92,GY-50,150,0.53,'#fff0b4','#ffc468','#e08a48',8.0)
    m=ridge(16,8,150,5,'#c9803e','#f2b85e'); cone(m,CX-70,112,300,'#b87a86','#8f5a74','#643e62','#fff8ea','#d9b8bc',34,0.34,1,1.6); haze(m,'#ffcf74',58,0.75); L['monti']=m
    f=rgba(); fill(f,heights(15,6,170,8),'#d8943e','#ffd070'); fill(f,heights(8,4,90,12),'#b06f2e','#eab050')
    def acacia(a,x,y,h,w,trunk,dk,leaf,lit,sd):
        q=np.random.default_rng(sd); D=ImageDraw.Draw(im:=Image.new('L',(W,H),0))
        for dx,yy in((-w*0.62,h*0.92),(-w*0.22,h*1.0),(w*0.24,h*0.97),(w*0.60,h*0.90)): D.line([(x,y),(x+dx*0.10,y-h*0.42),(x+dx,y-yy)],fill=255,width=max(1,int(h/26)))
        k=np.array(im)>0; a[k,:3]=hx(trunk); a[k,3]=255
        for i in range(int(w*2.4)): 
            t=q.uniform(-1,1); ww=q.uniform(4,10)*w/40; yy=y-h-(1-t*t)*h*0.13+q.normal(0,h*0.035); rect(a,x+t*w-ww,yy,x+t*w+ww,yy+max(2,h*0.055),dk if yy>y-h*1.0 else leaf); 
            if yy<y-h*1.05: rect(a,x+t*w-ww*0.7,yy,x+t*w+ww*0.7,yy+1,lit)
    for i,x in enumerate((CX-430,CX-352,CX-214,CX-20,CX+76,CX+196,CX+336,CX+440)): acacia(f,x,GY-10-(i*5)%4,17+(i*7)%6,13+(i*5)%5,'#6a4028','#6a7a34','#8a9a40','#c8c45a',i)
    haze(f,'#ffd880',26,0.35)
    def giraffe(a,x,y,s,c): [rect(a,x+s*k,y-7,x+s*k+1,y,c) for k in(0,2,7,9)]; rect(a,min(x,x+s*10),y-12,max(x,x+s*10),y-7,c); [rect(a,x+s*(10+i//4),y-12-i,x+s*(10+i//4)+2,y-11-i,c) for i in range(13)]; rect(a,min(x+s*13,x+s*18),y-26,max(x+s*13,x+s*18),y-23,c); rect(a,x+s*13,y-28,x+s*13+1,y-26,c)
    def elephant(a,x,y,s,c): [rect(a,x+s*k,y-6,x+s*k+3,y,c) for k in(0,4,11,15)]; m=poly(a,[(x-s*1,y-6),(x,y-14),(x+s*5,y-17),(x+s*14,y-16),(x+s*19,y-12),(x+s*18,y-5)],c); m=poly(a,[(x+s*15,y-17),(x+s*22,y-16),(x+s*24,y-11),(x+s*24,y-2),(x+s*22,y-2),(x+s*21,y-9),(x+s*15,y-9)],c); rect(a,x+s*22,y-9,x+s*22+s*4 if s>0 else x+s*22,y-8,'#fff0d0')
    [giraffe(f,CX-34+i*24,GY-4+i%2,1,'#6e3c24') for i in range(3)]; [elephant(f,CX+232+i*30,GY-1,1,'#6a4a44') for i in range(3)]; [giraffe(f,CX-262-i*26,GY-2,-1,'#6e3c24') for i in range(2)]; L['citta_lontana']=f
    c=rgba(); acacia(c,CX-272,GY+4,92,66,'#4a2a1e','#38502a','#567034','#a8b048',21); acacia(c,CX+300,GY+4,78,58,'#4a2a1e','#38502a','#567034','#a8b048',22); acacia(c,CX+444,GY+3,98,66,'#4a2a1e','#38502a','#567034','#a8b048',23); acacia(c,CX-440,GY+3,70,50,'#4a2a1e','#38502a','#567034','#a8b048',24)
    for x,h,w in((CX-206,20,9),(CX+214,26,11),(CX-340,30,12),(CX+372,18,8)): k=poly(c,[(x-w,GY+2),(x-w*0.7,GY-h*0.5),(x-w*0.2,GY-h),(x+w*0.25,GY-h*0.9),(x+w*0.6,GY-h*0.45),(x+w,GY+2)],'#a4562c'); edge(c,k,'#f0a850'); edge(c,k,'#e09040',1,0)      # termitai
    for x in range(0,W,2):
        n=int(2+6*fbm(np.array(x/16.0),np.array(0.0),40,3)*r.random()); rect(c,x,GY-n,x+1,GY+1,['#c88a34','#e8b04a','#9a6428'][int(r.integers(0,3))])
    L['citta']=c; L['luci']=None
    g=floor([(0,'#f0b450'),(0.12,'#d88c3c'),(0.40,'#b0602e'),(0.75,'#7e3e24'),(1,'#56281c')],51,(22.0,2.0),0.30,(CX+30,70,'#ffe080',0.40),'#ffe08a','#e8a84a')
    for _ in range(420):
        x=r.integers(0,W); y=GY+int(3+r.random()**0.8*44); q=1+int((y-GY)/14); col=['#f2c460','#c88a34','#8a5226'][int(r.integers(0,3))]; [rect(g,x+k,y-q-(k%2),x+k+1,y,col) for k in range(-1,2)]
    L['strada']=g; p=rgba()
    for x in range(0,W,1):
        d=abs(x-CX)/W; n=(6+20*fbm(np.array(x/40.0),np.array(0.0),44,3))*np.clip(d*3.4-0.25,0.12,1)*r.uniform(0.4,1.0); rect(p,x,H-n,x+1,H,['#3a1c16','#5a2c1a','#7a401e'][int(r.integers(0,3))])
    L['primo_piano']=p; return L
# ---- Medio Oriente: notte chiara, cupole turchesi, dune
def medio_oriente():
    r=np.random.default_rng(3); L={}; S=[(0,'#060c2c'),(0.22,'#0b1a4c'),(0.42,'#163476'),(0.60,'#2a5792'),(0.75,'#5a859c'),(0.88,'#b9a78e'),(1,'#f4c58c')]; em=rgba()
    L['cielo']=sky(S,None,26,0.0045); a=rgba(); x,y,R=CX+52,GY-124,20; halo(a,x,y,66,'#9ac0ff',90); m=(np.hypot(X-x,Y-y)<=R)&(np.hypot(X-x-9,Y-y+4)>R*0.90); a[m,:3]=grad([(0,'#ffffff'),(1,'#ffe6a4')],quant((Y-y+R)/(2*R),6))[m]; a[m,3]=255; L['sole']=a
    L['nuvole_a']=cumulus(9,GY-172,GY-118,190,0.56,'#6a8ac0','#34508c','#1c3066',7.0); L['nuvole_b']=cumulus(27,GY-84,GY-46,160,0.55,'#e0c0a4','#9a8c98','#5a6488',9.0)
    m=ridge(30,18,130,6,'#34507e','#7a90b0',1); fill(m,heights(17,9,90,11),'#5a5f80','#b8a08c',1); haze(m,'#d6b08c',44,0.62); L['monti']=m
    f=rgba(); fill(f,heights(9,5,200,4),'#9a7a68','#e8bc84',1); WL,WM,WD='#f0cfa0','#c99a76','#7a5a62'
    def dome(x,y,w,h,c=('#7fe8d8','#2fae a8'.replace(' ',''),'#14606e')):
        yy=np.arange(H); t=(y-yy)/h; prof=np.where((t>=0)&(t<=1),w*np.sqrt(np.clip(1-t**2.2,0,1))*(1+0.13*np.sin(np.clip(t,0,1)*np.pi)),0); m=(np.abs(X-x)<=prof[:,None])&(Y<=y)&(Y>=y-h); k=np.floor(((X-x+prof[:,None]*0.9)/(prof[:,None]*2+0.1)+DITH*0.13)*4).clip(0,3)/3; f[m,:3]=grad([(0,c[0]),(0.4,c[1]),(1,c[2])],k)[m]; f[m,3]=255
        rect(f,x,y-h-8,x+1,y-h+1,'#ffd76a'); rect(f,x-1,y-h-5,x+2,y-h-3,'#ffd76a')
    def wall(x0,y0,x1,y1): rect(f,x0,y0,x1,y1,WM); rect(f,x0,y0,x0+(x1-x0)*0.34,y1,WL); rect(f,x0,y0,x1,y0+1,'#ffe8c0'); rect(f,x1-max(1,(x1-x0)*0.18),y0,x1,y1,WD)
    def arch(x,y,w,h,lit=True): m=(np.abs(X-x)<w)&(Y<y)&(Y>y-h+(np.abs(X-x)/w)**2*w*0.9); f[m,:3]=hx('#ffc766' if lit else '#3a2c48'); f[m,3]=255; (em.__setitem__((m,slice(0,3)),hx('#ffb040')),em.__setitem__((m,3),255)) if lit else None
    def minaret(x,h): wall(x-3,GY-h,x+4,GY); rect(f,x-6,GY-h*0.66,x+7,GY-h*0.66+3,WL); rect(f,x-6,GY-h*0.66+2,x+7,GY-h*0.66+3,WD); rect(f,x-5,GY-h-1,x+6,GY-h+2,WL); wall(x-2,GY-h-9,x+3,GY-h-1); dome(x,GY-h-9,4,8); arch(x+0.5,GY-h*0.66-3,1.6,6)
    for x,h in((CX-118,92),(CX+118,92),(CX-70,74),(CX+70,74)): minaret(x,h)
    wall(CX-92,GY-32,CX+93,GY); rect(f,CX-98,GY-4,CX+99,GY,WL); rect(f,CX-98,GY-2,CX+99,GY,WD); wall(CX-44,GY-50,CX+45,GY-30); dome(CX,GY-50,40,44); [dome(CX+s*62,GY-32,17,19) for s in(-1,1)]; [arch(CX+k*17,GY-6,5.0,17) for k in range(-5,6) if k]; arch(CX,GY-5,10,34); [arch(CX+k*14,GY-34,2.6,9) for k in(-2,-1,1,2)]
    for x0 in(CX-430,CX+196): 
        for i in range(9): x=x0+i*27+int(r.integers(-4,5)); w=int(r.integers(14,25)); h=int(r.integers(13,31)); wall(x,GY-h,x+w,GY-3); [rect(f,x+3+k*5,GY-h+5,x+5+k*5,GY-h+9,'#ffc766' if r.random()<0.45 else '#4a3850') for k in range(int((w-4)/5))]; (dome(x+w/2,GY-h,w*0.34,w*0.36) if i%4==1 else None)
    k=(f[...,3]>0)&(np.abs(f[...,0]-255)<2)&(np.abs(f[...,1]-199)<2); em[k,:3]=hx('#ffb040'); em[k,3]=255; haze(f,'#d8a884',22,0.40); L['citta_lontana']=f; L['luci']=em
    c=rgba()
    for x,w,h,sd in((CX-352,170,34,1),(CX+360,180,38,2)):
        prof=h*np.clip(1-np.abs(XS-x)/w,0,1)**1.3*(1+0.1*np.sin(XS/19.0+sd)); top=(GY+2-prof).astype(int); m=(Y>=top[None,:])&(Y<GY+2)&(prof[None,:]>0.5); ls=(X-x+18*np.sin(Y/6.0+sd))>0; c[m,:3]=np.where(ls[m][:,None],hx('#7a5a5e'),hx('#dba878')); c[m,3]=255; e=m&(Y==top[None,:]); c[e,:3]=hx('#ffdca4')
    for x,h,l,sd in((CX-292,70,-14,3),(CX-264,54,12,4),(CX+280,62,-10,5),(CX+306,78,16,6),(CX-430,66,10,7),(CX+440,60,-12,8)): palm(c,x,GY+2,h,l,'#8a5e4a','#1d5a4e','#4aa07a',17,sd)
    def camel(x,y,s,q): [rect(c,x+s*k,y-7,x+s*k+1,y,q) for k in(0,2,9,11)]; m=poly(c,[(x-s,y-7),(x,y-12),(x+s*3,y-13),(x+s*5,y-17),(x+s*8,y-13),(x+s*12,y-12),(x+s*13,y-7)],q); poly(c,[(x+s*12,y-9),(x+s*15,y-9),(x+s*18,y-19),(x+s*21,y-19),(x+s*21,y-21),(x+s*16,y-21)],q)
    [camel(CX+212+i*27,GY-2-i*2,1,'#3a2a44') for i in range(4)]
    for x,cl in((CX-222,'#c84a3a'),(CX-196,'#3a8a9a')): m=poly(c,[(x-15,GY+2),(x-12,GY-9),(x,GY-19),(x+12,GY-9),(x+15,GY+2)],cl); edge(c,m,'#ffd8a0'); [rect(c,x+q,GY-9,x+q+2,GY+2,tohex(hx(cl)*0.6)) for q in(-9,-3,3,9)]; poly(c,[(x-3,GY+2),(x,GY-9),(x+3,GY+2)],'#ffc766'); poly(em,[(x-3,GY+2),(x,GY-9),(x+3,GY+2)],'#ffb040')
    L['citta']=c; g=floor([(0,'#f3c48c'),(0.10,'#cf9a72'),(0.36,'#94696a'),(0.70,'#5c4660'),(1,'#33294c')],54,(40.0,2.0),0.16,(CX+52,60,'#bcd0ff',0.28),'#ffe2b0','#dcae80'); yy=np.clip(Y-GY,0,None)
    rp=np.sin(np.log(yy+6)*17+(X-CX)/(yy+9)*1.3+fbm(X/46.0,Y/9.0,12,3)*7); k=(Y>=GY+3); g[k&(rp>0.80),:3]=np.clip(g[k&(rp>0.80),:3]*1.22+10,0,255); g[k&(rp<-0.86),:3]*=0.80; L['strada']=g
    p=rgba(); [mound(p,CX+x,wd,ht,['#1c1838','#282044','#362a50'],'#7a6484',sd) for x,wd,ht,sd in((-392,120,24,3),(404,130,28,4),(-168,40,7,5),(214,56,9,6))]; L['primo_piano']=p; return L
# ---- Europa: neve sulle Alpi, il castello, gli abeti
def europa():
    r=np.random.default_rng(4); L={}; S=[(0,'#2f58ac'),(0.25,'#5e8ad4'),(0.48,'#9abfea'),(0.68,'#cfe0f4'),(0.84,'#f3e2e6'),(1,'#ffeedd')]; em=rgba()
    L['cielo']=sky(S,(CX+10,GY-90,120,0.08)); a=rgba(); halo(a,CX-78,GY-134,60,'#fff4dc',150); disc(a,CX-78,GY-134,14,[(0,'#ffffff'),(1,'#fff2cc')]); L['sole']=a
    L['nuvole_a']=cumulus(11,GY-176,GY-110,150,0.50,'#ffffff','#d6e2f4','#9ab4dc',4.6); L['nuvole_b']=cumulus(29,GY-92,GY-52,130,0.54,'#ffffff','#e4e6f4','#b8c8e6',7.0)
    m=rgba(); crags(m,[(CX-400,92,110),(CX-236,118,130),(CX-118,86,90),(CX+190,104,120),(CX+330,126,140),(CX+440,90,110)],'#8a9ac4','#b4c4e4','#7084b8','#ffffff','#bccfee',0.62,-1,3,7); haze(m,'#dce6f6',86,0.62)
    k=rgba(); crags(k,[(CX+34,140,104)],'#6c7cac','#a4b4da','#5468a2','#ffffff','#a9c0ea',0.66,-1,9,6); haze(k,'#dce6f6',60,0.70); z=k[...,3]>0; m[z]=k[z]; L['monti']=m
    f=rgba(); fill(f,heights(20,8,120,8),'#9db4d8','#ffffff')
    for x in range(CX-440,CX+440,7):
        if r.random()<0.8: pine(f,x+int(r.integers(-2,3)),GY-10-int(9*fbm(np.array(x/60.0),np.array(0.0),8,2)),int(r.integers(9,17)),'#4a6a94','#7a98c0','#e8f0fc')
    haze(f,'#dfe8f6',34,0.45)
    def spire(x,y,w,h,rh,c='#e4d8cc',l='#fff8ec',d='#a498ac',roof='#38548e',rl='#7c9ad4'):
        rect(f,x-w,y-h,x+w+1,y,c); rect(f,x-w,y-h,x-w+max(1,w*0.7),y,l); rect(f,x+w-max(1,w*0.4)+1,y-h,x+w+1,y,d); m=poly(f,[(x-w-1.6,y-h),(x+0.5,y-h-rh),(x+w+2.6,y-h)],roof); edge(f,m,rl,-1,0); rect(f,x,y-h-rh-3,x+1,y-h-rh+1,'#e8c050'); [rect(f,x-0.5,q,x+1.5,q+3,'#ffd070') or rect(em,x-0.5,q,x+1.5,q+3,'#ffc050') for q in range(int(y-h+4),int(y-4),9)]
    cx,cy=CX-24,GY-26; u=np.clip(np.abs(XS-cx)/92.0,0,1); hp=np.where(np.abs(XS-cx)<48,24,24*np.clip(1-(np.abs(XS-cx)-48)/44.0,0,1)**0.8)+3*(fbm(XS/7.0,XS*0,3,4)-0.5)*(u<1); hp=np.where(u<1,np.clip(hp,0,None),-9); fill(f,hp,'#8ea6d2','#ffffff',-1,'#6a80b4',0.3); z=(np.abs(X-cx)<92)&(Y>cy+3)&(Y<GY)&(f[...,3]>0)&(fbm(X/9.0,Y/2.6,21,3)>0.55)&(Y>=(GY-hp)[None,:]); f[z,:3]=hx('#ffffff')
    rect(f,cx-36,cy-18,cx+36,cy+3,'#e4d8cc'); rect(f,cx-36,cy-18,cx-8,cy+3,'#fff8ec'); m=poly(f,[(cx-38,cy-18),(cx-32,cy-27),(cx+32,cy-27),(cx+38,cy-18)],'#38548e'); edge(f,m,'#ffffff'); [rect(f,cx+q,cy-13,cx+q+2,cy-8,'#ffd070') or rect(em,cx+q,cy-13,cx+q+2,cy-8,'#ffc050') for q in range(-28,32,8)]; rect(f,cx-4,cy-9,cx+5,cy+3,'#5a4a5c')
    [spire(cx+x,cy+3,w,h,rh) for x,w,h,rh in((-38,4,34,17),(38,4,30,15),(-17,3,42,20),(14,5,52,25),(25,2,40,14),(-28,2,30,12))]; L['citta_lontana']=f
    def house(a,x,y,w,h,c='#c8b09c',l='#f0dcc4',wood='#7a5240'):
        rect(a,x,y-h,x+w,y,c); rect(a,x,y-h,x+w*0.4,y,l); rect(a,x,y-h*0.55,x+w,y-h*0.55+1,wood); m=poly(a,[(x-3,y-h+1),(x+w/2,y-h-w*0.46),(x+w+3,y-h+1)],'#f4f8ff'); poly(a,[(x+w/2,y-h-w*0.46+3),(x+w+3,y-h+1),(x+w/2,y-h+1)],'#b8cae8'); rect(a,x+w*0.72,y-h-w*0.36,x+w*0.72+3,y-h-w*0.1,'#8a6a6a')
        for q in range(int(w//7)): rect(a,x+3+q*7,y-h*0.42,x+6+q*7,y-h*0.42+3,'#ffd070'); rect(em,x+3+q*7,y-h*0.42,x+6+q*7,y-h*0.42+3,'#ffc050')
    c=rgba(); [house(c,CX+x,GY+2,w,h) for x,w,h in((-318,30,17),(-284,24,14),(-236,26,15),(232,28,16),(300,32,18),(266,24,13),(-430,30,18),(-392,24,14),(404,30,17),(440,24,14))]
    x=CX-262; rect(c,x,GY-46,x+13,GY+2,'#c8b09c'); rect(c,x,GY-46,x+5,GY+2,'#f0dcc4'); m=poly(c,[(x-3,GY-45),(x+6.5,GY-82),(x+16,GY-45)],'#5a4a72'); edge(c,m,'#ffffff',-1,0); rect(c,x+6,GY-89,x+7,GY-81,'#e8c050'); rect(c,x+4,GY-87,x+9,GY-86,'#e8c050'); rect(c,x+4,GY-38,x+9,GY-31,'#fff4d0'); rect(c,x+6,GY-37,x+7,GY-34,'#3a3048')
    for x,h in((-350,58),(-205,40),(-188,30),(196,34),(212,46),(334,62),(352,48),(-366,44),(380,56),(-446,52)): pine(c,CX+x,GY+3,h,'#24425e','#3f6a84','#f4f9ff')
    L['citta']=c; L['luci']=em; g=floor([(0,'#ffffff'),(0.12,'#eaf2fd'),(0.38,'#c4d8f2'),(0.72,'#96b4de'),(1,'#6c8cc4')],56,(34.0,2.6),0.10,(CX-78,80,'#fff4dc',0.12),'#ffffff','#dce8f8')
    n=fbm(X/50.0,Y/5.0,15,4); k=(Y>GY+3)&(np.abs(n-0.5)<0.012); g[k,:3]=hx('#88a6d6'); k=(Y>GY+3)&(n>0.66); g[k,:3]=hx('#ffffff')
    L['strada']=g; p=rgba(); [mound(p,CX+x,wd,ht,['#33486e','#425a86','#50699a'],'#ffffff',sd) for x,wd,ht,sd in((-396,120,22,3),(400,130,25,4),(-160,44,7,5),(206,56,9,6))]
    for x,h in((-430,70),(-372,52),(384,58),(436,74)): pine(p,CX+x,H+2,h,'#182c48','#2c4a68','#e8f1ff')
    L['primo_piano']=p; return L
# ---- Asia: monti nella nebbia, la muraglia, la pagoda
def asia():
    r=np.random.default_rng(5); L={}; S=[(0,'#2f7f92'),(0.25,'#5ea9ae'),(0.48,'#9bcdb8'),(0.68,'#d3e4b6'),(0.85,'#f7e8b2'),(1,'#fff2cc')]; em=rgba()
    L['cielo']=sky(S,(CX-4,GY-100,130,0.10)); a=rgba(); halo(a,CX-52,GY-122,64,'#fff8d0',140); disc(a,CX-52,GY-122,19,[(0,'#fffdf0'),(1,'#ffeeb0')]); L['sole']=a
    L['nuvole_a']=cumulus(13,GY-176,GY-112,170,0.51,'#fffbe4','#d4e6cc','#9ac4b8',5.0); L['nuvole_b']=cumulus(33,GY-78,GY-22,190,0.47,'#fffdf0','#eaf0d2','#c4dcc4',9.0)
    def karst(a,peaks,c,rim,shade,sd,fog,high,much):
        prof=np.zeros(W)
        for x,h,w in peaks: u=np.abs(XS-x)/w; prof=np.maximum(prof,np.where(u<1,h*(1-u**2.6)**0.8,0))
        prof=prof+(fbm(XS/6.0,XS*0,sd,4)-0.5)*7; b=rgba(); fill(b,np.clip(prof,3,None),c,rim,-1,shade,sd/100); 
        for x,h,w in peaks:                             # alberelli aggrappati in cima
            for i in range(5): q=x+r.uniform(-w*0.6,w*0.6); t=GY-prof[int(np.clip(q,0,W-1))]; rect(b,q-2,t-3,q+3,t,shade); rect(b,q-1,t-4,q+2,t-3,rim)
        haze(b,fog,high,much); k=b[...,3]>0; a[k]=b[k]
    m=rgba(); karst(m,[(CX-380,96,40),(CX-312,126,34),(CX-240,84,38),(CX-150,112,30),(CX-20,92,32),(CX+40,128,30),(CX+110,88,36),(CX+214,118,34),(CX+300,92,40),(CX+372,132,36),(CX+440,90,40)],'#8abfae','#c8e4c0','#74ac9e',4,'#eef0d0',110,0.72)
    karst(m,[(CX-420,64,44),(CX-280,72,40),(CX-196,58,36),(CX-84,66,34),(CX+4,44,40),(CX+160,72,38),(CX+262,60,42),(CX+410,70,44)],'#5c9c86','#a8d0a0','#4a8676',9,'#eef0d0',58,0.66); L['monti']=m
    f=rgba(); hh=22+17*np.sin((XS-CX)/62.0+0.7)+9*np.sin((XS-CX)/27.0+2)+5*(fbm(XS/30.0,XS*0,3,3)-0.5); hh=np.clip(hh,6,None); fill(f,hh,'#4a8a5e','#8ac47e',-1,'#3c7652',0.12); top=GY-hh                    # la muraglia segue la cresta
    for x in range(W): t=int(top[x]); rect(f,x,t-7,x+1,t+2,'#e4cfa4' if x%9 else '#c0a47e'); rect(f,x,t-2,x+1,t+2,'#b0906e'); (rect(f,x,t-9,x+1,t-7,'#e4cfa4') if x%4<2 else None); rect(f,x,t-7,x+1,t-6,'#fff0cc')
    for x in(CX-398,CX-292,CX-188,CX-86,CX+12,CX+112,CX+214,CX+312,CX+412):
        t=top[int(x)]; rect(f,x-9,t-21,x+10,t+3,'#c8ae88'); rect(f,x-9,t-21,x-3,t+3,'#f0dcb4'); rect(f,x+6,t-21,x+10,t+3,'#8e7460'); rect(f,x-11,t-23,x+12,t-20,'#f0dcb4'); [rect(f,x-11+k*5,t-26,x-8+k*5,t-23,'#e4cfa4') for k in range(5)]; [rect(f,x-5+k*5,t-15,x-3+k*5,t-11,'#4a3a40') for k in range(3)]
    haze(f,'#eaf0cc',20,0.42); L['citta_lontana']=f; c=rgba()
    def pagoda(x,y,n,w,h):
        for i in range(n):
            ww=w*(1-0.09*i); yy=y-i*h; rect(c,x-ww*0.55,yy-h+4,x+ww*0.55,yy,'#b8382e'); rect(c,x-ww*0.55,yy-h+4,x-ww*0.30,yy,'#e8604a'); rect(c,x+ww*0.30,yy-h+4,x+ww*0.55,yy,'#7a2430'); [rect(c,x+q*ww*0.22-1,yy-h+7,x+q*ww*0.22+2,yy-2,'#ffd070') or rect(em,x+q*ww*0.22-1,yy-h+7,x+q*ww*0.22+2,yy-2,'#ffb040') for q in(-1,0,1)]
            m=poly(c,[(x-ww-2,yy-h+2),(x-ww*0.8,yy-h+4),(x+ww*0.8,yy-h+4),(x+ww+2,yy-h+2),(x+ww*0.62,yy-h-3),(x+ww*0.5,yy-h-4),(x-ww*0.5,yy-h-4),(x-ww*0.62,yy-h-3)],'#2c5a5c'); edge(c,m,'#8ad0b0'); rect(c,x-ww*0.6,yy-1,x+ww*0.6,yy,'#f0d8a0')
        rect(c,x,y-n*h-20,x+2,y-n*h-3,'#ffd23a'); [rect(c,x-3+k,y-n*h-8-k*4,x+5-k,y-n*h-6-k*4,'#ffd23a') for k in range(3)]
    for x,w,h in((CX+284,64,14),(CX-300,58,12)): m=poly(c,[(x-w,GY+2),(x-w*0.7,GY-h),(x+w*0.7,GY-h),(x+w,GY+2)],'#4a7a4e'); edge(c,m,'#a0d080')
    pagoda(CX+284,GY-12,6,21,16)
    def bamboo(x,y,h,lean,sd):
        q=np.random.default_rng(sd)
        for i in range(int(h)): xx=x+lean*(i/h)**1.7; rect(c,xx,y-i,xx+2,y-i+1,'#6aa04a' if i%11 else '#2e5a34'); rect(c,xx,y-i,xx+1,y-i+1,'#a4cc6a' if i%11 else '#2e5a34')
        for k in range(int(h/3.2)):
            i=q.uniform(h*0.35,h); xx=x+lean*(i/h)**1.7; s=1 if q.random()<0.5 else -1; [rect(c,xx+s*j,y-i+j*0.55,xx+s*j+1.5,y-i+j*0.55+1.5,'#3c7a40' if k%2 else '#7ab456') for j in range(int(q.integers(4,9)))]
    for i,x in enumerate((-352,-338,-322,-306,-290,-274,-262,-246,346,360,374,390,-402,-420,424,440)): bamboo(CX+x,GY+3,58+(i*23)%44,(-7,6,10,-4)[i%4],i)
    for x in(CX-214,CX+218):                              # leoni di pietra
        rect(c,x-9,GY-7,x+10,GY+3,'#9aa48c'); rect(c,x-9,GY-7,x+10,GY-6,'#d0d8b4'); m=poly(c,[(x-7,GY-7),(x-7,GY-15),(x-4,GY-21),(x+3,GY-22),(x+6,GY-17),(x+7,GY-7)],'#8a957e'); edge(c,m,'#d8e0bc'); edge(c,m,'#c0ca a4'.replace(' ',''),-1,0); rect(c,x-3,GY-18,x-1,GY-16,'#3a4438'); rect(c,x+1,GY-18,x+3,GY-16,'#3a4438')
    L['citta']=c; L['luci']=em; g=floor([(0,'#d4dc96'),(0.10,'#a0bc72'),(0.36,'#6c945a'),(0.72,'#416a4a'),(1,'#284a3a')],58,(18.0,2.2),0.22,(CX-20,70,'#fff4b0',0.25),'#f0f4c0','#c8d890'); yy=np.clip(Y-GY,0,None); u=(X-CX)/(yy+9)
    way=(np.abs(u)<9)&(Y>=GY+1); st=fbm(X/14.0,Y/2.0,64,4); base=grad([(0,'#e8d8ac'),(0.3,'#c0ac8a'),(0.7,'#8a8070'),(1,'#5a5a58')],np.clip(yy/50,0,1))*(1+0.18*np.floor((st-0.5)*5+DITH*0.4)[...,None]/2); joint=(np.abs((np.log(yy+8)*5.0)%1-0.5)>0.455)|(np.abs((u/2.2+np.floor(np.log(yy+8)*5.0)*0.5)%1-0.5)>0.472); base=np.where(joint[...,None],base*0.62,base); g[way,:3]=np.clip(base,0,255)[way]; L['strada']=g        # il sentiero lastricato
    p=rgba()
    for x in range(W):
        d=abs(x-CX)/W; n=(5+17*fbm(np.array(x/34.0),np.array(0.0),44,3))*np.clip(d*3.4-0.35,0.05,1)*r.uniform(0.45,1.0); rect(p,x,H-n,x+1,H,['#122e28','#1c4434','#2a5a3c'][int(r.integers(0,3))])
    [mound(p,CX+x,wd,ht,['#1c3a34','#28503e','#34644a'],'#7ab078',sd) for x,wd,ht,sd in((-398,110,22,3),(404,120,25,4))]; L['primo_piano']=p; return L
# ---- Oceania: pieno giorno, la laguna, il teatro con le vele e il ponte ad arco
def oceania():
    r=np.random.default_rng(6); L={}; S=[(0,'#0f63c4'),(0.26,'#1f8ae0'),(0.52,'#4cb8f2'),(0.75,'#93dff8'),(0.9,'#cdf4f6'),(1,'#f0fde8')]
    L['cielo']=sky(S,(CX+60,GY-150,120,0.08)); a=rgba(); halo(a,CX+66,GY-138,54,'#fffbe0',170); disc(a,CX+66,GY-138,15,[(0,'#ffffff'),(1,'#fff6c0')]); L['sole']=a
    L['nuvole_a']=cumulus(17,GY-178,GY-96,120,0.45,'#ffffff','#d6effc','#8cc8ee',2.6,flat=0.10); L['nuvole_b']=cumulus(41,GY-84,GY-26,110,0.44,'#ffffff','#e2f4fc','#a4d6f2',2.8,flat=0.14)
    m=ridge(16,10,110,6,'#5aa6c4','#a8dce2',1); 
    for x,h,w in((CX-372,64,86),(CX-300,44,60),(CX+330,72,96),(CX+418,52,70)): u=np.abs(XS-x)/w; prof=np.where(u<1,h*(1-u**1.7)+5*(fbm(XS/7.0,XS*0,int(x)%40,4)-0.5)*(1-u),0); fill(m,np.where(u<1,prof,-9),'#3f9aa8','#9ae0c8',1,'#2f808e',0.3)
    haze(m,'#c4f0f4',54,0.60); L['monti']=m
    f=rgba(); em=None                                                                            # la città, il ponte, il teatro
    for x in list(range(CX-250,CX-96,12))+list(range(CX+118,CX+250,13)):
        w=int(r.integers(8,13)); h=int(r.integers(18,58)); tower_block(f,None,x,GY-h,w,GY-3,'#e8f6fa','#7ab4d4','#5a98c4',0.55,r,(3,3),1)
    rect(f,CX-168,GY-76,CX-166,GY-54,'#d8ecf4'); rect(f,CX-172,GY-64,CX-162,GY-58,'#f4c84a'); rect(f,CX-169,GY-56,CX-165,GY-3,'#c4dce8')          # la torre con l'anello
    haze(f,'#d8f6f8',30,0.40)
    bx0,bx1,by=CX+20,CX+204,GY-20; mid=(bx0+bx1)/2; half=(bx1-bx0)/2                              # ponte ad arco
    for x in range(int(bx0),int(bx1)):
        t=(x-mid)/half; y1=by-44*(1-t*t)+6*t*t*0; y2=by-34*(1-t*t)+8*(1-abs(t))*0; rect(f,x,y1-2,x+1,y1+1,'#54708e'); rect(f,x,y1-2,x+1,y1-1,'#a8c4d8'); rect(f,x,y2,x+1,y2+2,'#3f5a7a')
        if x%6==0: rect(f,x,y1,x+1,by,'#6a88a4')
        if x%6<3: k=(x%6)/6; yy=y1+(y2-y1)*k*2; rect(f,x,yy,x+1,yy+1,'#6a88a4')
    rect(f,bx0-26,by,bx1+26,by+4,'#54708e'); rect(f,bx0-26,by,bx1+26,by+1,'#c4dcea')
    for x in(bx0-8,bx1+1): rect(f,x,by-26,x+8,GY,'#d8c8a4'); rect(f,x+5,by-26,x+8,GY,'#f4e8c8'); rect(f,x-1,by-28,x+9,by-25,'#f4e8c8')
    L['citta_lontana']=f; c=rgba()
    def shell(x,y,w,h,s,k=1.0):                                                                  # una vela: dorso curvo, bocca in ombra, spigolo in luce
        n=14; back=[(x-s*w*(np.cos(t*np.pi/2)**0.9),y-h*np.sin(t*np.pi/2)**1.15) for t in np.linspace(0,1,n)]; tip=(x+s*w*0.42,y-h*1.10); mouth=[(tip[0]-s*w*(0.42-0.30*t)*t*1.05,y-h*1.10*(1-t)) for t in np.linspace(0,1,n)]
        a=poly(c,back+[tip]+mouth[1:]+[(x-s*w,y)],'#eef6fb'); z=a&((X-x)*s<-w*0.42+(Y-y)*-0.10); c[z,:3]=hx('#ffffff' if s>0 else '#cfe2ef'); z=a&((X-x)*s>-w*0.10+(y-Y)*0.05); c[z,:3]=hx('#cfe2ef' if s>0 else '#ffffff')
        for t in np.linspace(0,1,int(h*1.3)): q=tip[0]-s*w*(0.42-0.30*t)*t*1.05; yy=y-h*1.10*(1-t); rect(c,q-0.6,yy,q+0.9,yy+1,'#6f9cc0'); (rect(c,min(q,q+s*3.0*(t)),yy,max(q,q+s*3.0*t)+0.5,yy+1,'#3f6a92') if t>0.25 else None)
        for u in(0.36,0.68): [rect(c,x-s*w*np.cos(t*np.pi/2)**0.9*u+tip[0]*0+s*w*0.30*(1-u)*t,y-h*np.sin(t*np.pi/2)*(1-0.16*(1-u)),x-s*w*np.cos(t*np.pi/2)**0.9*u+s*w*0.30*(1-u)*t+1,y-h*np.sin(t*np.pi/2)*(1-0.16*(1-u))+1,'#b4d0e4') for t in np.linspace(0,0.93,int(h*1.2)) if a[int(np.clip(y-h*np.sin(t*np.pi/2)*(1-0.16*(1-u)),0,H-1)),int(np.clip(x-s*w*np.cos(t*np.pi/2)**0.9*u+s*w*0.30*(1-u)*t,0,W-1))]]
    ox=CX-62; m=poly(c,[(ox-66,GY+2),(ox-60,GY-9),(ox+62,GY-9),(ox+70,GY+2)],'#d8b48c'); edge(c,m,'#fff0d0'); rect(c,ox-60,GY-5,ox+62,GY-4,'#a47c5c')
    [shell(ox+x,GY-9,w,h,sg) for x,w,h,sg in((-6,24,44,1),(-26,20,33,1),(-43,14,22,1),(30,22,36,-1),(48,14,22,-1))]
    def boat(x,y,h,cl): poly(c,[(x-7,y-3),(x+8,y-3),(x+5,y),(x-5,y)],'#f4fbff'); rect(c,x,y-h,x+1,y-3,'#4a6a88'); poly(c,[(x+2,y-h+2),(x+2+h*0.45,y-5),(x+2,y-5)],cl); poly(c,[(x-1,y-h+4),(x-1-h*0.32,y-5),(x-1,y-5)],'#ffffff')
    boat(CX+96,GY+3,24,'#ff7a5a'); boat(CX+150,GY+2,17,'#ffd23a'); boat(CX-196,GY+3,22,'#3ad0b0'); boat(CX+44,GY+2,14,'#ffffff')
    for x,w in((CX-300,74),(CX+312,82),(CX-430,50)): m=poly(c,[(x-w,GY+3),(x-w*0.7,GY-4),(x,GY-8),(x+w*0.7,GY-4),(x+w,GY+3)],'#f0dca0'); edge(c,m,'#fff8d8')
    for x,h,l,sd in((-326,74,16,2),(-300,56,-12,3),(-276,66,18,4),(290,70,-18,5),(318,84,-12,6),(344,58,14,7),(-436,70,12,8),(430,64,-12,9)): palm(c,CX+x,GY-4,h,l,'#a4784e','#1f8a5a','#6ad070',18,sd)
    L['citta']=c; L['luci']=None
    g=shallows([(0,'#c8fbea'),(0.10,'#7cecd8'),(0.32,'#30cccc'),(0.66,'#12a0c4'),(1,'#0c74ae')],'#f0fff8','#ffffff',63,(CX+60,40,'#ffffff',0.22)); n=fbm(X/34.0,Y/6.0,71,4); k=(Y>GY+4)&(n>0.60); g[k,:3]=g[k,:3]*0.80+hx('#0f7f9a')*0.20; L['strada']=g
    p=rgba(); [mound(p,CX+x,wd,ht,['#c8605a','#e88a6a','#a8486a'],'#ffd0a4',sd) for x,wd,ht,sd in((-400,96,18,3),(402,110,20,4))]; [mound(p,CX+x,wd,ht,['#2a6a7a','#347e8a','#205a6c'],'#8ae0d0',sd) for x,wd,ht,sd in((-330,70,12,5),(330,80,13,6),(-170,40,7,7),(204,50,8,8))]
    L['primo_piano']=p; return L
# ---- Sud America: la giungla, la piramide a gradoni, le crepe che brillano
def sud_america():
    r=np.random.default_rng(7); L={}; S=[(0,'#083a44'),(0.24,'#0f6462'),(0.46,'#26967a'),(0.66,'#6cc684'),(0.84,'#c6e68e'),(1,'#f8f6b4')]; em=rgba()
    L['cielo']=sky(S,(CX+8,GY-76,110,0.12)); a=rgba(); halo(a,CX+14,GY-92,80,'#f4ffb0',120); disc(a,CX+14,GY-92,24,[(0,'#ffffe8'),(1,'#f4f090')]); L['sole']=a
    L['nuvole_a']=cumulus(21,GY-174,GY-108,160,0.50,'#c8f0b0','#5ab08a','#2c7a70',4.6); L['nuvole_b']=cumulus(45,GY-74,GY-24,180,0.46,'#f4fcd0','#b4e0a4','#7ac09a',8.0)
    m=rgba()
    def tepui(x,h,w,c,lit,dk,sd):                                                               # montagne piatte in cima, con le cascate
        n=(fbm(XS/8.0,XS*0,sd,4)-0.5); u=np.abs(XS-x-n*8)/w; prof=np.where(u<0.78,h+n*8,h*np.clip((1-u)/0.22,0,1)**0.7); k=np.abs(XS-x)<w*1.1; prof=np.where(k,prof,-9); b=rgba(); fill(b,prof,c,lit,1,dk,0.4+sd/100); z=(b[...,3]>0)&(fbm(X/3.5,Y/30.0,sd+4,3)>0.60)&(Y>GY-h+6); b[z,:3]=hx(dk); t=b[...,3]>0; m[t]=b[t]
    tepui(CX-330,104,104,'#3f9480','#a4e094','#2c7a70',5); tepui(CX+300,116,120,'#3f9480','#a4e094','#2c7a70',9); tepui(CX-160,70,70,'#58a88a','#b8e89c','#429480',12); tepui(CX+142,62,66,'#58a88a','#b8e89c','#429480',15)
    for x,h in((CX-352,98),(CX+322,110),(CX-150,64)): [rect(m,x+q,GY-h+4,x+q+1,GY-6,['#ffffff','#d4f8e8','#ffffff','#a8e4d4'][(q+int(x))%4]) for q in range(4)]; [rect(m,x-5+k*2,GY-14-(k*5)%6,x-2+k*2,GY-8,'#d8f8e4') for k in range(6)]
    haze(m,'#d8f0a8',66,0.66); L['monti']=m
    f=rgba(); top=fill(f,heights(20,9,46,14),'#2f8a5a','#8ad070',1,'#247048',0.22)
    for x in range(CX-440,CX+440,6):
        if abs(x-CX)<96 and r.random()<0.8: continue
        t=top[int(x)]; q=r.uniform(4,9); m2=(np.hypot((X-x)/1.25,Y-t)<q); f[m2,:3]=hx(['#2f8a5a','#3a9a60','#247048'][int(r.integers(0,3))]); f[m2,3]=255; e=m2&~np.roll(m2,1,0); f[e,:3]=hx('#a0dc78')
    haze(f,'#c8ec9c',30,0.45)
    ST,SL,SD='#a09a7c','#e4dca8','#5e6458'                                                       # la piramide
    px,n,sh=CX,7,10
    for i in range(n): w=92-i*11; y=GY-i*sh; rect(f,px-w,y-sh,px+w,y,ST); rect(f,px+w*0.30,y-sh,px+w,y,SL); rect(f,px-w,y-sh,px-w*0.45,y,SD); rect(f,px-w,y-sh,px+w,y-sh+2,'#f4ecc0'); [rect(f,px-w+k*9+(i%2)*4,y-sh+4,px-w+k*9+(i%2)*4+1,y,SD) for k in range(int(w*2/9))]
    ty=GY-n*sh; rect(f,px-17,ty-19,px+18,ty,ST); rect(f,px+4,ty-19,px+18,ty,SL); rect(f,px-21,ty-22,px+22,ty-18,'#f4ecc0'); rect(f,px-13,ty-29,px+14,ty-22,ST); rect(f,px-13,ty-29,px+14,ty-27,'#f4ecc0'); [rect(f,px-10+k*6,ty-34,px-7+k*6,ty-28,SL) for k in range(4)]
    rect(f,px-5,ty-14,px+6,ty,'#12302e'); rect(f,px-3,ty-12,px+4,ty,'#5affb0'); rect(em,px-3,ty-12,px+4,ty,'#7affc0')
    for y in range(int(ty),GY): w=8+(y-ty)*0.06; rect(f,px-w,y,px+w+1,y+1,'#f4ecc0' if y%3 else SD); rect(f,px-w-2,y,px-w,y+1,SD); rect(f,px+w+1,y,px+w+3,y+1,SL)
    for i in range(80): i2=int(r.integers(0,n)); w=92-i2*11; x=px+r.uniform(-w,w); y=GY-i2*sh-sh; h=r.uniform(2,8); (rect(f,x,y,x+2,y+h,'#4aa458') if abs(x-px)>12 else None)          # muschio e liane
    for x in(px-52,px+46): rect(f,x,GY-33,x+7,GY-20,'#12302e'); rect(f,x+1,GY-31,x+6,GY-20,'#5affb0'); rect(em,x+1,GY-31,x+6,GY-20,'#7affc0')
    L['citta_lontana']=f; c=rgba()
    def shroom(a,x,y,h,w,cap,lit): rect(a,x-1,y-h,x+2,y,'#c8f0d8'); k=(np.hypot((X-x)/w,(Y-(y-h+1))/(w*0.72))<1)&(Y<=y-h+1); a[k,:3]=hx(cap); a[k,3]=255; e=k&~np.roll(k,1,0); a[e,:3]=hx(lit); [rect(a,x+q*w*0.5-0.5,y-h-w*0.36,x+q*w*0.5+1,y-h-w*0.36+1.5,lit) for q in(-1,0.1,1)]; em[k,:3]=hx(cap); em[k,3]=200
    def tree(x,h,w,sd):
        q=np.random.default_rng(sd); poly(c,[(x-6,GY+4),(x-3,GY-h*0.4),(x-3,GY-h),(x+4,GY-h),(x+4,GY-h*0.4),(x+8,GY+4)],'#2a4038'); rect(c,x+(3 if x<CX else -3),GY-h,x+(4 if x<CX else -2),GY-14,'#7aa468'); [rect(c,x-1+k%2,GY-h+k*7,x+k%2,GY-h+k*7+5,'#1e3230') for k in range(int(h/7)-2)]; [poly(c,[(x+s*4,GY-16),(x+s*13,GY+4),(x+s*6,GY+4)],'#2a4038') for s in(-1,1)]
        for i in range(26):
            u=q.uniform(-1,1); xx=x+u*w; yy=GY-h-(1-u*u)*h*0.20+q.normal(0,5); rr=q.uniform(7,13)*w/50; k=np.hypot((X-xx)/1.5,Y-yy)<rr; c[k,:3]=hx(['#145244','#1c6a4c','#238058'][i%3]); c[k,3]=255; e=k&~np.roll(k,1,0); c[e,:3]=hx('#74cc68')
        for i in range(7): xx=x+q.uniform(-w,w); l=q.uniform(18,52); [rect(c,xx+2*np.sin(j/7.0+i),GY-h+j,xx+2*np.sin(j/7.0+i)+1,GY-h+j+1,'#1c6a4c' if j%6 else '#74cc68') for j in range(int(l))]
    for x,h,w,sd in((-286,104,60,3),(296,112,64,4),(-420,96,56,5),(430,100,58,6)): tree(CX+x,h,w,sd)
    for x,h,w,cl,lt in((-238,20,9,'#38e0a8','#d8fff0'),(-222,12,6,'#38e0a8','#d8fff0'),(-340,26,11,'#ffb03a','#fff0b0'),(236,24,10,'#ffb03a','#fff0b0'),(254,14,7,'#ffb03a','#fff0b0'),(218,11,5,'#38e0a8','#d8fff0'),(356,20,9,'#38e0a8','#d8fff0'),(-128,9,5,'#ffb03a','#fff0b0'),(132,10,5,'#38e0a8','#d8fff0')): shroom(c,CX+x,GY+2,h,w,cl,lt)
    for i in range(150): x=CX+r.uniform(-440,440); (rect(c,x,GY-r.uniform(2,8),x+1.4,GY+2,['#1c6a4c','#3a9a60','#145244'][i%3]) if abs(x-CX)>70 else None)
    L['citta']=c; L['luci']=em
    g=floor([(0,'#b8dc7c'),(0.10,'#6cae62'),(0.34,'#3a7a54'),(0.70,'#215248'),(1,'#12343a')],65,(18.0,2.4),0.30,(CX+10,64,'#f4ffb0',0.28),'#e8f8b0','#9ad074'); yy=np.clip(Y-GY,0,None); z=yy+7.0; u=(X-CX)/z*3.0; v=np.log(z)*7.5
    slab=((np.abs(v%1.0-0.5)>0.44)|(np.abs((u*0.55+np.floor(v)*0.5)%1-0.5)>0.468))&(np.abs(u)<9)&(yy>3)&(fbm(X/22.0,Y/4.0,14,3)<0.56); g[slab,:3]*=0.72       # vecchie lastre sotto il muschio
    q=np.random.default_rng(4); glow=np.zeros((H,W)); core=np.zeros((H,W),bool)
    def crack(x,z,dx,dz,n,wide):                                                                 # le crepe: spezzate disegnate a terra, più larghe verso chi guarda
        side=1
        for k in range(n):
            side=-side; pz=0.35+z/26.0; x1=x+dx*q.uniform(0.5,1.3)*pz*9; z1=z+dz*q.uniform(0.3,1.2)*pz*3+side*q.uniform(0.6,2.0)*pz
            if not 2.5<z1<48 or abs(x1)>430: break
            m2=max(abs(x1-x),abs(z1-z)); thin=wide*(1-k/n*0.75)
            for t in np.linspace(0,1,int(m2*2)+2): xx=CX+x+(x1-x)*t; yy2=GY+z+(z1-z)*t; w=thin*(0.25+z/34.0); core[int(yy2):int(yy2+max(1,w)),int(np.clip(xx-w,0,W-1)):int(np.clip(xx+w+1,1,W))]=True
            if k>1 and q.random()<0.42: crack(x1,z1,dx*q.uniform(0.2,0.9),(1 if side>0 else -1)*q.uniform(0.7,1.6),max(2,n//3),thin*0.7)
            x,z=x1,z1
    for wx,wz,dx,dz,n,wide in((-150,13,-1,0.28,12,1.5),(-140,14,1,0.32,8,1.3),(150,12,1,0.30,12,1.5),(140,14,-1,0.36,8,1.3),(-10,6,-1,0.12,7,1.0),(24,5,1,0.10,7,1.0),(-20,32,1,0.10,6,1.4),(-330,8,-1,0.2,7,1.2),(330,8,1,0.2,7,1.2)): crack(float(wx),float(wz),dx,dz,n,wide)
    from scipy.ndimage import gaussian_filter,binary_dilation
    glow=gaussian_filter(core.astype(float),(2.2,5.0)); k=(yy>1); q2=(np.floor((np.clip(glow*2.6,0,1)+DITH*0.14)*4)/4).clip(0,1); g[...,:3]=np.where(k[...,None],g[...,:3]*(1-0.62*q2[...,None])+hx('#1fae88')*0.62*q2[...,None],g[...,:3])
    ring=binary_dilation(core,np.ones((3,3),bool))&~core&k; g[ring,:3]=hx('#0c3430'); g[core&k,:3]=hx('#5affc0'); hot=core&np.roll(core,1,0)&np.roll(core,-1,0)&k; g[hot,:3]=hx('#eafff4'); em[core&k,:3]=hx('#5affc0'); em[core&k,3]=170; L['luci']=em
    for _ in range(420): x=q.integers(0,W); y2=GY+int(3+q.random()**0.8*44); h2=1+int((y2-GY)/12); col=['#8ad074','#3a8a58','#c8ec8c'][int(q.integers(0,3))]; ([rect(g,x+k2,y2-h2-(k2%2),x+k2+1,y2,col) for k2 in range(-1,2)] if not core[y2,x] else None)
    L['strada']=g
    p=rgba()
    for x,s,q in((-436,1,1.0),(436,-1,1.0)):                                                    # fogliame davanti, sugli angoli
        for k in range(7):
            an=0.25+0.20*k; Lg=int(96*q-6*k)
            for i in range(Lg): t=i/Lg; bx=CX+x+s*np.cos(an)*Lg*t; by=H+4-np.sin(an)*Lg*t*0.92+30*t*t; w=6.5*np.sin(np.pi*min(1,t*1.06))+0.6; rect(p,bx-1,by-w*0.6,bx+2,by+w*0.6,['#08282c','#0c3632','#10443a'][k%3]); rect(p,bx-1,by-0.6,bx+2,by+0.4,'#2a7a58')
    [mound(p,CX+x,wd,ht,['#08282c','#0c3632','#10443a'],'#3a9a68',sd) for x,wd,ht,sd in((-380,100,16,3),(384,110,18,4),(-166,40,7,5),(210,50,8,6))]; L['primo_piano']=p; return L
# ---- Nord America: notte, grattacieli accesi, il ponte sospeso, il cratere del meteorite
def nord_america():
    r=np.random.default_rng(8); L={}; S=[(0,'#0a0828'),(0.22,'#161048'),(0.44,'#2c1c70'),(0.62,'#543092'),(0.78,'#9048a2'),(0.90,'#d8689a'),(1,'#ff9c8a')]; em=rgba()
    L['cielo']=sky(S,(CX,GY-20,120,0.06),26,0.006); a=rgba(); x,y,R=CX-58,GY-128,15; halo(a,x,y,58,'#c8b8ff',110); disc(a,x,y,R,[(0,'#fffdf0'),(1,'#e8dcf8')]); [rect(a,x+q,y+w2,x+q+s2,y+w2+s2-1,'#cfc2e4') for q,w2,s2 in((-7,-4,4),(3,3,5),(-3,6,3),(5,-7,3))]; L['sole']=a
    neb=fbm(X/120.0+Y/90.0,Y/60.0,77,5); k=(neb>0.56)&(Y<GY-60); L['cielo'][k,:3]=(L['cielo'][...,:3]*0.86+hx('#8a5ae0')*0.14)[k]; k=(neb>0.63)&(Y<GY-60); L['cielo'][k,:3]=(L['cielo'][...,:3]*0.88+hx('#e08ae0')*0.12)[k]
    L['nuvole_a']=cumulus(37,GY-168,GY-118,200,0.57,'#8a64c4','#54389a','#30206c',8.0); L['nuvole_b']=cumulus(49,GY-76,GY-36,170,0.53,'#ffa8a8','#b45aa4','#6a3a92',9.0)
    m=ridge(20,10,130,7,'#4a2c80','#a85aa8',1); fill(m,heights(12,6,70,18),'#3a2470','#7a489c',1); haze(m,'#e87a9c',40,0.45); L['monti']=m
    f=rgba(); B=[('#7a62b8','#3a2a72'),('#6a5ab0','#32266a'),('#8a6ab4','#44307a')]               # i grattacieli lontani
    for x in range(0,W,13):
        d=abs(x-CX-10)/260.0; h=int((22+70*np.exp(-d*d*2.2))*r.uniform(0.55,1.0)); c1,c2=B[int(r.integers(0,3))]; tower_block(f,em,x,GY-h,int(r.integers(10,16)),GY,c1,c2,'#ffcf7a' if r.random()<0.75 else '#8ae8ff',0.42,r)
    haze(f,'#e0709c',30,0.42)
    def tower(a,x,w,h,c1,c2,steps,win,sd):
        q=np.random.default_rng(sd); y=GY; hh=h
        for i,(fw,fh) in enumerate(steps): ww=w*fw; t=h*fh; tower_block(a,em,x-ww/2,y-t,ww,y+(0 if i==0 else 1),c1,c2,win,0.50,q); y-=t
        return y
    y=tower(f,CX+22,34,138,'#8a7ad0','#33286e',((1,0.62),(0.74,0.17),(0.46,0.10),(0.24,0.05)),'#ffd88a',3); rect(f,CX+21,y-24,CX+23,y,'#c8b8f0'); rect(f,CX+21,y-27,CX+23,y-24,'#ff5a6a'); rect(em,CX+21,y-27,CX+23,y-24,'#ff5a6a')
    y=tower(f,CX-22,26,104,'#6f8ad8','#28306e',((1,0.80),(0.7,0.20)),'#8ae8ff',4); rect(f,CX-22,y-10,CX-21,y,'#c8b8f0')
    y=tower(f,CX+62,24,116,'#a87ac8','#4a2c78',((1,0.70),(0.72,0.20)),'#ffd88a',5); poly(f,[(CX+53,y+1),(CX+62,y-19),(CX+71,y+1)],'#8ad8e8'); rect(f,CX+61,y-26,CX+63,y-17,'#d8f8ff')
    tower(f,CX-62,28,84,'#8a6ab4','#3c2a74',((1,0.86),(0.5,0.14)),'#ffcf7a',6); tower(f,CX+98,26,78,'#6f6ac8','#2c2468',((1,1.0),),'#ffd88a',7); L['citta_lontana']=f
    c=rgba(); by=GY-22                                                                          # il ponte sospeso, da una parte
    for x0,x1,s in((-40,CX-128,1),):
        for tx in(CX-338,x1-70): rect(c,tx-5,GY-88,tx-1,GY+1,'#c8587a'); rect(c,tx+3,GY-88,tx+7,GY+1,'#8a3468'); [rect(c,tx-5,GY-86+k*17,tx+7,GY-83+k*17,'#e87a8a') for k in range(5)]; rect(c,tx-6,GY-91,tx+8,GY-87,'#ff9a9a'); rect(c,tx,GY-95,tx+2,GY-91,'#ff5a6a'); rect(em,tx,GY-95,tx+2,GY-91,'#ff5a6a')
        t0,t1=CX-337,x1-69
        for x in range(int(x0),int(x1)):
            if x<t0: u=(t0-x)/92.0; yy=GY-86+62*u**1.3
            elif x<=t1: u=(x-(t0+t1)/2)/((t1-t0)/2); yy=by-6-58*u*u
            else: u=(x-t1)/(x1-t1); yy=GY-86+62*u**1.3
            yy=min(yy,by); rect(c,x,yy,x+1,yy+2,'#e87a8a'); (rect(c,x,yy,x+1,by,'#a84a78') if x%8==0 else None); (rect(c,x,yy-1,x+1,yy+1,'#ffe8a0') or rect(em,x,yy-1,x+1,yy+1,'#ffe8a0') if x%16==0 else None)
        rect(c,x0,by,x1,by+5,'#8a3468'); rect(c,x0,by,x1,by+1,'#ff9a9a'); [rect(c,x,by-2,x+2,by,'#ffe8a0') or rect(em,x,by-2,x+2,by,'#ffe8a0') for x in range(int(x0),int(x1),22)]
    kx,kw=CX+286,120                                                                            # il cratere col meteorite che brilla
    prof=np.where(np.abs(XS-kx)<kw,30*np.sin(np.clip(1-np.abs(XS-kx)/kw,0,1)*np.pi/2)**0.8+5*(fbm(XS/6.0,XS*0,9,4)-0.5),-9); prof=np.where(np.abs(XS-kx)<kw*0.46,np.minimum(prof,16+12*(np.abs(XS-kx)/(kw*0.46))**3),prof); fill(c,prof,'#4a2f6e','#c878b0',-1,'#38225c',0.5)
    k=np.hypot((X-kx)/1.5,Y-(GY-20))<13; k&=(Y<GY-13); c[k,:3]=hx('#5ad8ff'); c[k,3]=255; e=k&~np.roll(k,1,0); c[e,:3]=hx('#e8fcff'); em[k,:3]=hx('#7ae8ff'); em[k,3]=255; n=fbm(X/5.0,Y/4.0,7,3); z=k&(n>0.55); c[z,:3]=hx('#3a4a8a'); [poly(c,[(kx+q,GY-24),(kx+q+3,GY-24-h),(kx+q+7,GY-23)],'#a8f4ff') is None or poly(em,[(kx+q,GY-24),(kx+q+3,GY-24-h),(kx+q+7,GY-23)],'#7ae8ff') for q,h in((-15,12),(-6,20),(4,15),(11,9))]
    fill(c,np.where(np.abs(XS-kx)<kw*0.62,11+4*(fbm(XS/7.0,XS*0,33,4)-0.5)*2,-9),'#6a4488','#e898c0',-1,'#4a2f6e',0.7)
    for x in list(range(CX-250,CX-120,26))+list(range(CX+120,CX+190,26)): h=int(r.integers(12,24)); tower_block(c,em,x,GY+2-h,22,GY+2,'#7a5aa8','#33225e','#ffcf7a',0.55,r)
    for x in range(CX-548,CX+560,62): (rect(c,x,GY-24,x+2,GY+3,'#2a1c50') or rect(c,x-3,GY-26,x+5,GY-24,'#2a1c50') or rect(c,x-2,GY-24,x+4,GY-22,'#fff0b0') or rect(em,x-2,GY-24,x+4,GY-22,'#fff0b0')) if not kx-kw<x<kx+kw else None
    L['citta']=c; L['luci']=em
    g=floor([(0,'#a85a94'),(0.10,'#6c4088'),(0.36,'#46306e'),(0.70,'#2e2254'),(1,'#1c163c')],69,(20.0,2.2),0.16,(CX+10,60,'#ff9ab0',0.20),'#ffb0b8','#8a5494'); yy=np.clip(Y-GY,0,None); u=(X-CX)/(yy+12)
    for lane in(-7.5,-2.5,2.5,7.5): k=(np.abs(u-lane)<0.13)&(yy>3)&((np.log(yy+8)*4.2)%1<0.60); g[k,:3]=hx('#e8c8a0')
    k=(np.abs(np.abs(u)-12.5)<0.22)&(yy>1); g[k,:3]=hx('#c8a0c0'); n=fbm(X/30.0,Y/4.0,23,3)
    for x,cl in((CX+22,'#ffd88a'),(CX-22,'#8ae8ff'),(CX+62,'#ffd88a'),(CX+286,'#5ad8ff'),(CX-300,'#ff8a9a')): k=(yy>2)&(np.abs(X-x+(n-0.5)*16)<3+yy*0.10)&((Y+int(x))%3!=0); g[k,:3]=g[k,:3]*0.72+hx(cl)*0.28
    L['strada']=g; p=rgba(); [mound(p,CX+x,wd,ht,['#120e30','#1a143e','#241a4e'],'#6a4a92',sd) for x,wd,ht,sd in((-396,116,22,3),(402,126,24,4),(-164,42,7,5),(210,54,9,6))]; L['primo_piano']=p; return L
# ---- gli angoli in alto: rami e foglie più vicini di tutto, che il gioco attacca ai bordi della scena
CW,CH=240,150
def line(a,pts,c,w,rim=None):
    im=Image.new('L',(a.shape[1],a.shape[0]),0); ImageDraw.Draw(im).line([(int(x),int(y)) for x,y in pts],fill=255,width=w); m=np.array(im)>0; a[m,:3]=hx(c); a[m,3]=255
    if rim: e=m&~np.roll(m,1,0); a[e,:3]=hx(rim)
def corner_cherry(s,r):
    a=rgba(CW,CH); fx=lambda x:x if s>0 else CW-1-x; P0=[(-4,4),(46,14),(98,16),(150,31),(196,28)]; P1=[(-4,30),(30,42),(66,60),(92,66)]; pts=lambda P:[(fx(x),y) for x,y in P]
    line(a,pts(P0),'#3a2238',5,'#7a4a5e'); line(a,pts(P1),'#3a2238',4,'#7a4a5e'); [line(a,pts(q),'#4a2c44',2) for q in([(70,15),(96,38),(120,44)],[(130,26),(158,52)],[(40,46),(56,78)],[(100,16),(140,8)])]
    for P,n in((P0,330),(P1,170),([(70,15),(96,38),(120,44)],90),([(130,26),(158,52)],70),([(40,46),(56,78)],60),([(100,16),(140,8)],50)):
        for _ in range(n):
            t=r.random()*(len(P)-1); i=int(min(t,len(P)-2)); f=t-i; x=P[i][0]*(1-f)+P[i+1][0]*f+r.normal(0,7); y=P[i][1]*(1-f)+P[i+1][1]*f+r.normal(0,5.5); q=int(r.integers(2,5)); c=['#e8729c','#ff9cc0','#ffb8d2','#ffe0ec'][int(np.clip(1.6-(y-(P[i][1]*(1-f)+P[i+1][1]*f))/7+r.normal(0,0.7),0,3.9))]; rect(a,fx(x)-q/2,y,fx(x)+q/2,y+q-1,c)
    return a
def corner_palm(s,r):
    a=rgba(CW,CH); fx=lambda x:x if s>0 else CW-1-x
    for k in range(6):
        an=-0.10-0.27*k; L=172-17*k; c1,c2,c3=(('#0b4a42','#127052','#58c070') if k%2 else ('#0f5a4a','#1a8a5c','#7ad87a'))
        for i in range(L*2):
            t=i/(L*2); px=-14+np.cos(an)*L*t; py=-14-np.sin(an)*L*0.74*t+34*t*t; rect(a,fx(px),py,fx(px)+2,py+2.4*(1-t)+1,c1)
            if i%5==0:
                w=int(24*np.sin(np.pi*min(1,t*0.94+0.06))+3)
                for j in range(w): u=j/w; [rect(a,fx(px+j*q*0.42+j*0.30),py+j*0.86*(1 if q>0 else 0.5),fx(px+j*q*0.42+j*0.30)+(2 if u<0.7 else 1),py+j*0.86*(1 if q>0 else 0.5)+1,c3 if (j<2 or (i//5)%4==0) else c2) for q in(1,-1)]
    return a
def corner_vines(s,r):
    a=rgba(CW,CH); fx=lambda x:x if s>0 else CW-1-x
    for k in range(46):
        x=r.uniform(-8,150)*r.uniform(0.3,1); y=r.uniform(-14,6)+18*np.exp(-x/50); R=r.uniform(8,17); m=np.hypot((X[:CH,:CW]-fx(x))/1.5,Y[:CH,:CW]-y)<R; a[m,:3]=hx(['#08302e','#0c3e38','#114c40'][k%3]); a[m,3]=255; e=m&~np.roll(m,-1,0); a[e,:3]=hx('#2a8a60')
    for k in range(13):
        x=4+k*12+r.uniform(-4,4); L=int(r.uniform(24,96)*np.exp(-x/190))
        for j in range(L): xx=x+3*np.sin(j/11.0+k); rect(a,fx(xx),8+j,fx(xx)+2,9+j,'#0f4a3e'); ((rect(a,fx(xx)-3 if j%14<7 else fx(xx)+1,8+j,fx(xx)+1 if j%14<7 else fx(xx)+5,10+j,'#1c7a56'),rect(a,fx(xx)-3 if j%14<7 else fx(xx)+2,8+j,fx(xx) if j%14<7 else fx(xx)+5,9+j,'#58c07c')) if j%7==0 else None)
        rect(a,fx(x)-1,8+L,fx(x)+3,11+L,'#ff8a5a' if k%4==1 else '#58c07c')
    return a
def corner_bamboo(s,r):
    a=rgba(CW,CH); fx=lambda x:x if s>0 else CW-1-x
    for P in([(-4,10),(60,20),(120,40),(168,66)],[(-4,52),(30,66),(62,92)],[(40,-4),(96,10),(150,16),(206,30)]):
        line(a,[(fx(x),y) for x,y in P],'#4a7a3a',2,'#9ac860')
        for i in range(44):
            t=r.uniform(0.12,1)*(len(P)-1); q=int(min(t,len(P)-2)); f=t-q; x=P[q][0]*(1-f)+P[q+1][0]*f; y=P[q][1]*(1-f)+P[q+1][1]*f; an=r.uniform(0.15,1.25); L=r.uniform(12,24); c,l=[('#1f5a34','#4a8a40'),('#2c7040','#7ab850'),('#3a8648','#b4dc70')][i%3]
            for j in range(int(L)): u=j/L; w=2.6*np.sin(np.pi*min(1,u*0.9+0.12)); px=x+np.cos(an)*j; py=y+np.sin(an)*j; rect(a,fx(px),py-w/2,fx(px)+1.5,py+w/2+0.5,c); rect(a,fx(px),py-w/2,fx(px)+1.5,py-w/2+1,l)
    return a
def corner_fir(s,r):
    a=rgba(CW,CH); fx=lambda x:x if s>0 else CW-1-x
    for P in([(30,-8),(84,0),(140,10)],[(-4,2),(44,12),(92,28),(128,46)],[(-4,34),(26,46),(52,64)]):
        line(a,[(fx(x),y) for x,y in P],'#2a2230',3); n=int(sum(np.hypot(P[i+1][0]-P[i][0],P[i+1][1]-P[i][1]) for i in range(len(P)-1))/3.0); at=[]
        for i in range(n): t=i/n*(len(P)-1); q=int(min(t,len(P)-2)); f=t-q; at.append((P[q][0]*(1-f)+P[q+1][0]*f,P[q][1]*(1-f)+P[q+1][1]*f,(17-10*i/n)*r.uniform(0.75,1.15)))
        for i,(x,y,L) in enumerate(at): line(a,[(fx(x),y),(fx(x+L*0.75),y+L)],['#122840','#2a5276','#1c3c58','#3a6a8c'][i%4],1); line(a,[(fx(x+1),y),(fx(x+1+L*0.35),y+L*0.9)],['#1c3c58','#122840'][i%2],1); line(a,[(fx(x),y),(fx(x+L*0.8),y-L*0.38)],['#2a5276','#1c3c58'][i%2],1)
        for i,(x,y,L) in enumerate(at):
            h=1+4.0*max(0,fbm(np.array(i/4.0),np.array(0.0),int(P[1][0]),3)-0.36); (rect(a,fx(x)-2,y-h-1,fx(x)+3,y+1,'#ffffff'),rect(a,fx(x)-2,y+1,fx(x)+3,y+2,'#a8c4ea')) if i%7<5 else None
    return a
ANGOLI=dict(giappone=corner_cherry,oceania=corner_palm,sud_america=corner_vines,asia=corner_bamboo,europa=corner_fir)
def corners(n):
    """i due angoli in un disegno solo: la metà di sinistra e quella di destra"""
    a=np.zeros((CH,CW*2,4)); a[:,:CW]=ANGOLI[n](1,np.random.default_rng(11)); a[:,CW:]=ANGOLI[n](-1,np.random.default_rng(12)); return a
# ---- la luce e l'aria di ogni posto, per BossStage e PlaceAir
# alone: [colonna, riga, raggio, colore, forza]; luci: [quanto, di quanto pulsano, quanto in fretta];
# tinta: la luce del posto sui lottatori; ombra: colore e forza; acqua: colore dei cerchi intorno ai piedi
LUCE=dict(
 giappone=dict(alone=[CX-44,GY-96,190,'#ff7a5a',0.24],luci=[0.20,0.05,1.7],tinta='#fff4f6',ombra=['#1a2a6a',0.45],acqua='#ffe6f0',aria=['luccichii','petali']),
 africa=dict(alone=[CX+30,GY-84,215,'#ffb040',0.24],tinta='#fff6e6',ombra=['#3a140a',0.62],aria=['uccelli','polvere']),
 medio_oriente=dict(alone=[CX+52,GY-124,130,'#7aa8ff',0.20],luci=[0.30,0.06,2.3],tinta='#e4e8ff',ombra=['#1a1238',0.62],aria=['stelle','sabbia']),
 europa=dict(alone=[CX-78,GY-134,150,'#fff0d0',0.14],luci=[0.28,0.05,1.3],tinta='#f2f8ff',ombra=['#3a5a9a',0.55],aria=['neve']),
 asia=dict(alone=[CX-52,GY-122,170,'#fff0a8',0.16],luci=[0.22,0.05,1.7],tinta='#f8fff0',ombra=['#16301e',0.58],aria=['nebbia','foglie']),
 oceania=dict(alone=[CX+66,GY-138,150,'#fffbe0',0.14],ombra=['#0a4a78',0.42],acqua='#f0fff8',aria=['gabbiani','luccichii']),
 sud_america=dict(alone=[CX+14,GY-92,190,'#dcff90',0.16],luci=[0.42,0.26,1.9],tinta='#f0fff0',ombra=['#06201c',0.62],aria=['lucciole']),
 nord_america=dict(alone=[CX+10,GY-12,210,'#ff5a90',0.20],luci=[0.40,0.10,1.5],tinta='#ece4ff',ombra=['#0e0a26',0.64],aria=['stelle','stelle_cadenti']))
LUOGHI=dict(giappone=giappone,africa=africa,medio_oriente=medio_oriente,europa=europa,asia=asia,oceania=oceania,sud_america=sud_america,nord_america=nord_america)
# ---- la Sortita: la Terra vista da lassù, sopra la regione attaccata (stessa misura di space.earth)
TERRE=dict(                                                                                   # terra: soglia (più è alta e meno terra c'è) e colori; mare; nuvole: soglia; luce: quanta; aria
 giappone=dict(soglia=0.585,terra=['#142a26','#2c5a3c','#5c8a4a','#b8c078'],mare=['#0a1a44','#123f7e','#2470b4','#5cb0dc'],nuvole=0.54,luce=0.95,aria='#ffb8c8',isole=7.0),
 oceania=dict(soglia=0.600,terra=['#2a4a30','#4a8a4a','#a8b058','#f0dca0'],mare=['#08305c','#0c6aa4','#1ca4c8','#7ce8dc'],nuvole=0.57,luce=1.12,aria='#a0f0ff',isole=6.0,bassi=True),
 africa=dict(soglia=0.405,terra=['#5a2e1a','#a05a2a','#d89a48','#f8dc90'],mare=['#0a1a3c','#113a6e','#2068a4','#48a0cc'],nuvole=0.64,luce=1.05,aria='#ffd890',verde=True),
 medio_oriente=dict(soglia=0.440,terra=['#2a1c34','#5a3a48','#94685a','#d8a878'],mare=['#070f2c','#0c2450','#14447c','#2a6ca0'],nuvole=0.66,luce=0.62,aria='#8ab0ff',citta=0.05),
 europa=dict(soglia=0.470,terra=['#1c2e38','#3e5e58','#7a9484','#dce8f0'],mare=['#0c1e44','#1a4478','#3474b0','#78b4dc'],nuvole=0.535,luce=1.05,aria='#d8f0ff',creste='#ffffff'),
 asia=dict(soglia=0.430,terra=['#1a2e22','#3a5e38','#7a9450','#d0c888'],mare=['#0a1e40','#124878','#2478a4','#58b0c4'],nuvole=0.545,luce=1.0,aria='#d8f0b8',creste='#e8e4d0'),
 sud_america=dict(soglia=0.420,terra=['#06201c','#0e4030','#1e6a3e','#58a850'],mare=['#081c3c','#0e4068','#1a7090','#4cb0b0'],nuvole=0.56,luce=0.98,aria='#a8ffb0',fiumi='#8ad8c0'),
 nord_america=dict(soglia=0.455,terra=['#0c0a22','#161436','#241f50','#3c3270'],mare=['#060618','#0a0c2a','#10183e','#1c2a5c'],nuvole=0.64,luce=0.42,aria='#b080ff',citta=0.16))
def terra(p,sd=0):
    w,hh=1200,150; R=1500.0; cx,cy=w/2,R+40; y,x=np.mgrid[0:hh,0:w].astype(float); by=bayer(hh,w); rr=np.sqrt((x-cx)**2+(y-cy)**2); ins=rr<R; depth=np.clip(R-rr,-60,400); u=(x-cx)/7.0; v=np.sqrt(np.clip(depth,0,None))*7.6
    f=p.get('isole',16.0); land=fbm(u/f+40+sd*13,v/(f*0.69)+3+sd*7,5+sd,6); lit=np.clip((0.95-(x/w)*0.55)*p['luce'],0,1); cl=fbm(u/9+2*fbm(u/20,v/12,3+sd,3),v/5.4+8,17+sd,6); q=lambda t,n:np.floor(np.clip(t,0,0.99)*n)/(n-1); st=lambda c:[(i/(len(c)-1),k) for i,k in enumerate(c)]; T=p['soglia']
    o=grad(st(p['mare']),q(lit*0.9+by*0.10,8)); 
    if p.get('bassi'): o=np.where((land>T-0.045)[...,None],grad([(0,'#1484a8'),(1,'#9cf8e0')],q(lit*0.8+by*0.2,5)),o)
    L=grad(st(p['terra']),q(lit*0.72+(land-T)*1.7+by*0.12,7))
    if p.get('verde'): g=fbm(u/14+3,v/8.0,61,5)-np.abs(v-52)/70; k=g>0.40; L=np.where(k[...,None],grad([(0,'#3a4a20'),(1,'#a0a048')],q(lit*0.6+(g-0.40)*3+by*0.12,5)),L)
    if p.get('creste'): r=1-np.abs(fbm(u/7+11,v/5.0,75+sd,5)-0.5)*2; k=r>0.93; L=np.where(k[...,None],hx(p['creste'])*(0.55+0.45*lit[...,None]),L); k=(r>0.88)&(r<=0.93); L=np.where(k[...,None],L*0.72,L)
    if p.get('fiumi'): r=1-np.abs(fbm(u/12+5,v/7.0,81,5)-0.5)*2; k=r>0.985; L=np.where(k[...,None],hx(p['fiumi'])*(0.6+0.4*lit[...,None]),L)
    o=np.where((land>T)[...,None],L,o); rng=np.random.default_rng(9+sd)
    if p.get('citta'):                                                                            # di notte le città si accendono, e le strade fra loro
        n=fbm(u/5.0+2,v/3.6,91,4); road=1-np.abs(fbm(u/6.0+9,v/4.4,95,4)-0.5)*2; d=rng.random((hh,w)); on=(land>T)&(cl<p['nuvole'])&(((n>0.56)&(d<p['citta']*3.2))|((road>0.965)&(d<p['citta']*3.0))|(d<p['citta']*0.12)); o[on]=hx('#ffcf7a'); hot=on&(d<p['citta']*0.7); o[hot]=hx('#fff4c8')
    cld=grad([(0,'#2a3458'),(0.5,'#8aa4c8'),(1,'#f8f4ee')],q(lit*0.95+0.05+(cl-0.6)*1.2+by*0.10,7)); o=np.where((cl>p['nuvole'])[...,None],cld if not p.get('citta') else cld*0.8+hx(p['aria'])*0.06,o)
    at=np.clip(1-depth/26,0,1); at=np.floor((at+by*0.10)*7).clip(0,7)/7; o=o*(1-0.72*at[...,None])+hx(p['aria'])*(0.72*at*(0.35+0.65*np.maximum(lit,0.4)))[...,None]
    a=np.zeros((hh,w,4)); a[...,:3]=o; a[ins,3]=255; g=np.clip(1+depth/38,0,1)**2.2*(~ins); g=np.floor((g+by*0.07)*9).clip(0,9)/9; a[~ins,:3]=hx(p['aria']); a[~ins,3]=(g*210*(0.4+0.6*np.maximum(lit,0.4)))[~ins]; return a
def composito(L,n='',x0=0,x1=W,y0=0):
    c=Image.new('RGBA',(W,H))
    for k in PIANI:
        if k!='luci' and L.get(k) is not None: c.alpha_composite(Image.fromarray(np.clip(L[k],0,255).astype(np.uint8)))
    c=c.crop((x0,y0,x1,H))
    if n in ANGOLI: a=Image.fromarray(np.clip(corners(n),0,255).astype(np.uint8)); c.alpha_composite(a.crop((0,0,CW,CH)),(0,0)); c.alpha_composite(a.crop((CW,0,CW*2,CH)),(x1-x0-CW,0))
    return c
def draw(o,which):
    for n in which:
        L=LUOGHI[n]()
        for k in PIANI:
            if L.get(k) is not None and L[k][...,3].max()>0: save(L[k],o+f'luogo_{n}_{k}.png')
        if n in ANGOLI: save(corners(n),o+f'luogo_{n}_angoli.png')
        save(terra(TERRE[n],list(LUOGHI).index(n)),o+f'terra_{n}.png')
        composito(L,n,CX-310,CX+310,H-204).resize((1240,408),0).save(o+f'luogo_{n}_anteprima.png'); composito(L,n).save(o+f'luogo_{n}_intero.png')
def installa(D):
    """i piani nel gioco (assets/art/combat/luoghi/<regione>/) e in art.json: combat.boss.luoghi e combat.sortie.terre"""
    from installa import put
    J=json.load(open(D+'art.json')); J['combat']['boss']['luoghi']={}
    for n in LUOGHI:
        os.makedirs(D+f'combat/luoghi/{n}',exist_ok=True); P={}
        for k in PIANI+('angoli',):
            f=f'out/luogo_{n}_{k}.png'
            if os.path.exists(f): put(f,D+f'combat/luoghi/{n}/{k}.png'); P[k]=f'combat/luoghi/{n}/{k}.png'
        J['combat']['boss']['luoghi'][n]=dict(piani=P)|LUCE[n]
    for n in LUOGHI: put(f'out/terra_{n}.png',D+f'combat/luoghi/{n}/terra.png')
    J['combat']['sortie']['terre']={n:f'combat/luoghi/{n}/terra.png' for n in LUOGHI}
    json.dump(J,open(D+'art.json','w'),ensure_ascii=False,indent=1)
if __name__=='__main__':
    if sys.argv[1:2]==['installa']: installa(sys.argv[2].rstrip('/')+'/')
    else: o=(sys.argv[1] if len(sys.argv)>1 else 'out/').rstrip('/')+'/'; os.makedirs(o,exist_ok=True); draw(o,sys.argv[2:] or list(LUOGHI))
