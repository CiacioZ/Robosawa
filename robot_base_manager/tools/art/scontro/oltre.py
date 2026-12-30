"""oltre.py - Il mondo oltre il varco, dove si combatte l'assalto finale: un sole nero, il trono
dell'Imperatore, e in alto a sinistra il varco da cui si è entrati, con la Terra dall'altra parte. Stessi
piani e stesse misure di backdrop.py (il gioco li muove uno rispetto all'altro). E il cielo della seconda
metà della Sortita: nebulosa, sole nero e il mondo dell'Imperatore visto dall'alto (misure di space.py).
    python3 oltre.py out/       # → out/oltre_*.png e out/oltre_anteprima.png
    python3 oltre.py installa ../../../assets/art      # li copia nel gioco e aggiorna art.json"""
import sys,os,json,numpy as np
from PIL import Image,ImageDraw
from backdrop import W,H,GY,CX,X,Y,hx,grad,bayer,fbm,clouds,rgba,rect,save
PIANI=('cielo','sole','nuvole_a','nuvole_b','monti','citta_lontana','citta','luci','strada','primo_piano')
def poly(a,pts,c):
    """poligono pieno, coi bordi netti"""
    im=Image.new('L',(W,H),0); ImageDraw.Draw(im).polygon([(float(x),float(y)) for x,y in pts],fill=255); m=np.array(im)>0; a[m,:3]=hx(c); a[m,3]=255; return m
def edge(a,m,c,dx=0,dy=-1):
    """accende il bordo di una sagoma dalla parte (dx, dy)"""
    s=np.roll(np.roll(m,-dy,0),-dx,1); e=m&~s; a[e,:3]=hx(c)

SKY=[(0,'#05040c'),(0.20,'#0a0a20'),(0.40,'#111a3e'),(0.58,'#153560'),(0.73,'#1b5c74'),(0.86,'#37928a'),(0.95,'#7accA4'),(1.0,'#c8f4c4')]
def sky():
    t=Y/GY; r=np.hypot((X-CX)/2.2,(Y-(GY-60))); t=t*0.94+0.16*np.exp(-(r/80)**2)-0.12*np.clip(np.abs(X-CX)/CX,0,1)**1.3
    au=0                                                   # l'aurora: tende di luce verde
    for k,(y0,amp,sd) in enumerate(((120,26,3),(160,20,9),(92,18,15))):
        yy=y0+amp*(fbm(X/150.0+k*7,X*0,sd,3)-0.5)*2.4; d=(Y-yy); au=au+np.where(d<0,np.exp(d/22.0),np.exp(-d/3.5))*(0.35+0.65*fbm(X/7.0,Y*0,sd+4,2))*0.15
    n=28; tq=np.round((np.clip(t+au,0,1)+bayer(H,W)/n*0.7)*n)/n; a=np.dstack([grad(SKY,np.clip(tq,0,1)),np.full((H,W),255.0)])
    st=np.random.default_rng(11).random((H,W)); m=(st>0.9975)&(Y<170)&(t<0.55); a[m,:3]=a[m,:3]*0.3+hx('#dffcf0')*0.7; return a
def sun():
    """l'eclissi e il varco da cui si è entrati"""
    a=rgba(); cy=GY-108; R=45; d=np.hypot(X-CX,Y-cy); an=np.arctan2(Y-cy,X-CX)
    ray=0.55+0.45*fbm(an*9.0+40,d/34.0,8,3)+0.22*np.maximum(np.cos(an*5+0.6),0)**6; k=np.exp(-(d-R)/(19.0*ray))*(d>=R); q=np.floor((k+bayer(H,W)*0.13)*8)/8; m=(d>=R)&(q>0.06)
    a[m,:3]=grad([(0,'#1f7a86'),(0.3,'#5cc8b4'),(0.6,'#c8f8d8'),(1,'#ffffff')],np.clip(q,0,1))[m]; a[m,3]=np.clip(q*300,0,255)[m]
    m=d<R; a[m,:3]=hx('#04030a'); a[m,3]=255; m=(d<R)&(d>R-2.2)&(np.cos(an-2.2)>0.1); a[m,:3]=hx('#0f3040')
    gx,gy=CX-126,GY-134; u=np.hypot((X-gx)/1.0,(Y-gy)/0.86); th=np.arctan2(Y-gy,X-gx); sw=fbm(th*3+u*0.28,u/5.0,5,3)
    m=(u<30)&(u>=17); k=np.clip(1-np.abs(u-19)/11,0,1)*(0.5+0.8*sw); q=np.floor((k+bayer(H,W)*0.2)*6)/6; mm=m&(q>0.08); a[mm,:3]=grad([(0,'#3a1a6a'),(0.4,'#7a3ad0'),(0.7,'#c08aff'),(1,'#ffffff')],np.clip(q,0,1))[mm]; a[mm,3]=np.clip(q*330,60,255)[mm]
    m=u<17; a[m,:3]=hx('#070b20'); a[m,3]=255; e=np.hypot(X-gx+1,Y-gy-1); m=e<12; l=np.clip(0.95-np.hypot(X-gx+5,Y-gy+4)/17,0,1); land=fbm(X/6.0,Y/5.0,77,3)>0.53; cl=fbm(X/8.0+3,Y/2.6,31,3)>0.60
    c=np.where(land[...,None],grad([(0,'#123a2a'),(0.5,'#3a9a4a'),(1,'#a8e07a')],l),grad([(0,'#0a1c50'),(0.5,'#2466c0'),(1,'#7accf4')],l)); c=np.where(cl[...,None],grad([(0,'#4a5a8a'),(1,'#ffffff')],l),c); c=np.floor(c/20)*20; a[m,:3]=c[m]
    return a
def spires(base,r,n,hmin,hmax,wmin,wmax,col,rim,haze,hz):
    """guglie di cristallo: triangoli sottili, storti"""
    a=rgba()
    for _ in range(n):
        x=r.uniform(-20,W+20); far=min(abs(x-CX)/300,1); h=r.uniform(hmin,hmax)*(0.55+0.45*far); w=r.uniform(wmin,wmax); lean=r.uniform(-0.16,0.16)*h
        m=poly(a,[(x-w,base),(x-w*0.45,base-h*0.55),(x+lean,base-h),(x+w*0.35,base-h*0.6),(x+w,base)],col); lit=1 if x<CX else -1; s=poly(rgba(),[(x+lit*w*0.1,base),(x+lean*0.5,base-h*0.5),(x+lean,base-h),(x+lit*w*0.4,base-h*0.6),(x+lit*w,base)],col); a[s&m,:3]=(hx(col)*0.55+hx(rim)*0.45); edge(a,m,rim,lit,0)
    k=a[...,3]>0; t=np.clip((Y-(GY-70))/70,0,1); q=np.floor((t+bayer(H,W)*0.16)*7)/7; a[k,:3]=(a[...,:3]*(1-hz*q[...,None])+hx(haze)*hz*q[...,None])[k]; return a
def throne():
    """il trono vuoto, alto come una montagna, tra guglie e archi"""
    r=np.random.default_rng(4); a=spires(GY,r,46,30,86,6,15,'#152848','#3f9c98','#8fe0b4',0.55); em=rgba(); C='#10172f'; L='#2f7c84'; D='#0a0f22'; b=a.copy(); a[...]=0
    # disegnato grande e poi rimpicciolito: così il sole nero gli spunta dietro la corona
    for i,(w,h) in enumerate(((112,8),(96,16),(82,25))): m=poly(a,[(CX-w,GY),(CX-w,GY-h),(CX+w,GY-h),(CX+w,GY)],C); edge(a,m,L)
    for s in(-1,1):
        m=poly(a,[(CX+s*70,GY-25),(CX+s*70,GY-58),(CX+s*40,GY-62),(CX+s*40,GY-25)],C); edge(a,m,L); m=poly(a,[(CX+s*74,GY-56),(CX+s*78,GY-66),(CX+s*36,GY-66),(CX+s*36,GY-58)],D); edge(a,m,'#48b0a4')
        m=poly(a,[(CX+s*70,GY-66),(CX+s*66,GY-84),(CX+s*62,GY-66)],C); edge(a,m,L)
    m=poly(a,[(CX-42,GY-24),(CX-46,GY-118),(CX-30,GY-128),(CX+30,GY-128),(CX+46,GY-118),(CX+42,GY-24)],D); edge(a,m,L); edge(a,m,'#1f5a68',1,0); edge(a,m,'#1f5a68',-1,0)
    for x,h in((-40,20),(-21,30),(0,44),(21,30),(40,20)): m=poly(a,[(CX+x-6,GY-120),(CX+x,GY-124-h),(CX+x+6,GY-120)],D); edge(a,m,'#48b0a4',1 if x<0 else -1,0)
    m=poly(a,[(CX-26,GY-36),(CX-28,GY-108),(CX,GY-118),(CX+28,GY-108),(CX+26,GY-36)],'#070a18')
    for y in range(GY-104,GY-40,9):                                 # rune rosse sullo schienale
        for x in(-12,0,12):
            if r.random()<0.85: rect(a,CX+x-2,y,CX+x+3,y+1,'#c02a34'); rect(em,CX+x-2,y,CX+x+3,y+1,'#ff4a4a'); q=int(r.integers(-2,3)); rect(a,CX+x+q,y,CX+x+q+1,y+5,'#c02a34'); rect(em,CX+x+q,y,CX+x+q+1,y+5,'#ff4a4a')
    xs=np.clip(np.round((np.arange(W)-CX)/0.86+CX),0,W-1).astype(int); ys=np.clip(np.round((np.arange(H)-GY)/0.78+GY),0,H-1).astype(int)
    a=a[ys][:,xs]; em=em[ys][:,xs]; k=a[...,3]>0; b[k]=a[k]; return b,em
def ruins():
    """colonne spezzate, archi e catene ai lati: al centro resta il posto per combattere"""
    a=rgba(); em=rgba(); r=np.random.default_rng(9); C='#0d1226'; L='#256a78'; K='#070a18'
    def column(x,w,h,broken):
        t=GY-h; top=[(x-w,t+(r.uniform(0,9) if broken else 0)),(x-w*0.3,t-(r.uniform(2,8) if broken else 0)),(x+w*0.3,t+(r.uniform(0,7) if broken else 0)),(x+w,t+(r.uniform(-4,9) if broken else 0))]
        m=poly(a,[(x-w,GY)]+top+[(x+w,GY)],C); lit=1 if x<CX else -1; edge(a,m,L); edge(a,m,'#3aa09a',lit,0); [rect(a,x+q*w*0.5,t+10,x+q*w*0.5+1,GY,K) for q in(-1,0,1)]
        rect(a,x-w-3,GY-6,x+w+3,GY,C); rect(a,x-w-3,GY-6,x+w+3,GY-5,L)
        if not broken: rect(a,x-w-4,t-5,x+w+4,t+1,C); rect(a,x-w-4,t-5,x+w+4,t-4,'#3aa09a')
        rect(a,x-w,GY-h*0.55,x+w,GY-h*0.55+2,'#8a5c1c'); rect(a,x-w,GY-h*0.55,x+w,GY-h*0.55+1,'#d89a34')
        for k in range(3): yy=int(GY-h*0.45+k*7); rect(a,x-1,yy,x+2,yy+4,'#b0222e'); rect(em,x-1,yy,x+2,yy+4,'#ff4040')
    xs=[(-560,13,150,0),(-498,10,92,1),(-430,12,128,0),(-352,9,60,1),(-268,8,42,1),(262,8,48,1),(340,10,70,1),(424,12,132,0),(492,10,84,1),(566,13,156,0)]
    for x,w,h,b in xs: column(CX+x,w,h,b)
    for x0,x1,y in((CX-560,CX-430,-148),(CX+424,CX+566,-150)):         # architravi e catene
        m=poly(a,[(x0-18,GY+y-6),(x0-18,GY+y-14),(x1+18,GY+y+(8 if x0<CX else 2)),(x1+18,GY+y+(16 if x0<CX else 10))],C); edge(a,m,'#3aa09a')
        for j in range(26): t=j/25; cx=x0+(x1-x0)*t; cy=GY+y+18+34*np.sin(np.pi*t); rect(a,cx,cy,cx+3,cy+2,K if j%2 else L)
    for x in range(W):
        n=int(2+7*fbm(np.array(x/13.0),np.array(0.0),41,3)*min(abs(x-CX)/260+0.2,1)); rect(a,x,GY-n,x+1,GY,K)
    return a,em
def ground():
    a=rgba(); h=H-GY; yy=Y-GY; m=yy>=0; z=1.0/(np.clip(yy,0,None)+7.0); u=(X-CX)*z*7.0
    base=grad([(0,'#3f9a90'),(0.06,'#1f5a68'),(0.22,'#132c48'),(0.6,'#0c142c'),(1,'#070914')],np.clip(yy/h,0,1)); refl=np.exp(-((X-CX)/(60+yy*3.4))**2)*np.clip(0.75-yy/60,0,1); n=fbm(X/20.0,Y/2.0,52,4)
    c=base*(1+0.30*np.floor(((n-0.5)*1.6+bayer(H,W)*0.25)*3)[...,None]/3)+hx('#9af0d0')*(np.floor((refl+(n-0.5)*0.4+bayer(H,W)*0.1)*6)/6).clip(0,1)[...,None]*0.55
    tile=(np.abs((u/8.0)%1.0-0.5)>0.478)|(np.abs((np.log(np.clip(yy,0.5,None)+7)*5.2)%1.0-0.5)>0.462); c=np.where(tile[...,None],c*0.45,c)
    e=np.hypot((X-CX)/3.4,(yy-22)*1.25); ring=(np.abs(e-30)<1.0)|(np.abs(e-23)<0.7); c=np.where(ring[...,None],hx('#8a6424')*(0.7+0.5*(n[...,None]>0.5)),c)     # il sigillo d'oro sul pavimento
    a[m,:3]=c[m]; a[m,3]=255; rect(a,0,GY,W,GY+1,'#9af0c8'); rect(a,0,GY+1,W,GY+2,'#2f7c80'); return a
def foreground():
    a=rgba(); r=np.random.default_rng(6)
    for cx,wd,ht in((CX-548,120,34),(CX-268,70,17),(CX+246,80,19),(CX+562,140,38),(CX+30,44,8)):
        for i in range(int(wd*0.42)):
            x=cx+r.normal(0,wd/3.2); t=np.exp(-((x-cx)/(wd/2.4))**2); hh=(6+r.random()*ht)*t; w=r.uniform(2,6); c=['#05060e','#080b18','#0c1122'][r.integers(0,3)]
            m=poly(a,[(x-w,H),(x+r.uniform(-4,4),H-hh),(x+w,H)],c); edge(a,m,'#1f5a68' if r.random()<0.6 else '#143a48',1 if x<CX else -1,0)
    return a
# ---- la Sortita, di là dal varco
SW,SH=1200,420
def deep():
    y,x=np.mgrid[0:SH,0:SW].astype(float); by=bayer(SH,SW); wx=fbm(x/160,y/160,43,4)*2.6; wy=fbm(x/160+9,y/160+4,47,4)*2.6
    a=fbm(x/230+wx,y/130+wy,51,6); b=fbm(x/280+wy+5,y/170+wx,63,5); n=9; q=lambda t:np.floor(np.clip(t+by*0.085,0,0.999)*n)/(n-1)
    v=q(np.clip((a-0.45)*2.9,0,1)*np.clip(1.2-np.abs(y-120)/250,0.15,1)); c=q(np.clip((b-0.50)*3.0,0,1))
    o=grad([(0,'#04060f'),(0.5,'#060d1a'),(1,'#0a1a2a')],y/SH); t=grad([(0,'#081622'),(0.4,'#0f3544'),(0.75,'#1c6468'),(1,'#4aa890')],v); w=grad([(0,'#0a0c20'),(0.5,'#1a1a44'),(1,'#3a3478')],c)
    k=(v*0.95)[...,None]; o=o*(1-k)+t*k; k=(c*0.7*(1-v*0.8))[...,None]; o=o*(1-k)+w*k; return np.dstack([o,np.full((SH,SW),255.0)])
def world():
    hh=150; R=1500.0; cx,cy=SW/2,R+40; y,x=np.mgrid[0:hh,0:SW].astype(float); by=bayer(hh,SW); d=np.hypot(x-cx,y-cy)-R; ins=d<0; dep=np.clip(-d,0,400); u=(x-cx)/7.0; v=np.sqrt(dep)*7.6
    n=fbm(u/14+4,v/9+3,71,6); ridge=1-np.abs(fbm(u/7+11,v/6,75,5)-0.5)*2; lit=np.clip(0.35+x/SW*0.5,0,1); o=grad([(0,'#060a16'),(0.4,'#0e1c30'),(0.75,'#1a3a4c'),(1,'#3a7a7c')],np.floor(np.clip(lit*0.5+(n-0.5)*1.5+0.16+by*0.12,0,0.99)*7)/6)
    cr=(ridge>0.955)&(dep>5); o[cr]=hx('#c8323a'); cr=(ridge>0.982)&(dep>5); o[cr]=hx('#ff8a5a'); at=np.floor((np.clip(1-dep/24,0,1)+by*0.10)*7).clip(0,7)/7; o=o*(1-0.75*at[...,None])+hx('#7af0c0')*(0.75*at*(0.4+0.6*lit))[...,None]
    a=np.zeros((hh,SW,4)); a[...,:3]=o; a[ins,3]=255; g=np.floor((np.clip(1-d/40,0,1)**2.0+by*0.07)*9).clip(0,9)/9; a[~ins,:3]=hx('#4ae0b0'); a[~ins,3]=(g*200*(0.4+0.6*lit))[~ins]; return a
def black_sun():
    S=112; y,x=np.mgrid[0:S,0:S]-S/2+0.5; d=np.hypot(x,y); an=np.arctan2(y,x); by=bayer(S,S); R=30; k=np.exp(-(d-R)/(9.0*(0.6+0.5*fbm(an*7+40,d/20.0,8,3))))*(d>=R)*np.clip((56-d)/10,0,1); q=np.floor((k+by*0.13)*8)/8
    a=np.zeros((S,S,4)); m=(d>=R)&(q>0.06); a[m,:3]=grad([(0,'#1f7a86'),(0.3,'#5cc8b4'),(0.6,'#c8f8d8'),(1,'#ffffff')],np.clip(q,0,1))[m]; a[m,3]=np.clip(q*300,0,255)[m]; m=d<R; a[m,:3]=hx('#04030a'); a[m,3]=255; return a
CIELO=dict(spazio=deep,terra=world,luna=black_sun)
def draw(o):
    for k,f in CIELO.items(): save(f(),o+'oltre_'+k+'.png')
    L=dict(cielo=sky(),sole=sun(),nuvole_a=clouds(24,170,0.50,60,170,'#4aa8a4','#25506e','#141c3c'),nuvole_b=clouds(37,110,0.52,150,236,'#a8ecc8','#3f8f90','#1c4460',8.0),monti=spires(GY,np.random.default_rng(2),40,50,132,14,34,'#12305a','#357f94','#6cc8ac',0.62))
    L['citta_lontana'],e1=throne(); L['citta'],e2=ruins(); k=e2[...,3]>0; e1[k]=e2[k]; L['luci']=e1; L['strada']=ground(); L['primo_piano']=foreground()
    for k in PIANI: save(L[k],o+'oltre_'+k+'.png')
    c=Image.new('RGBA',(W,H)); [c.alpha_composite(Image.open(o+'oltre_'+k+'.png')) for k in PIANI if k!='luci']; c.save(o+'oltre_anteprima.png')
if __name__=='__main__':
    if sys.argv[1:2]==['installa']:
        from installa import put
        D=sys.argv[2].rstrip('/')+'/'; J=json.load(open(D+'art.json')); os.makedirs(D+'combat/sfondo_oltre',exist_ok=True)
        for k in PIANI: put('out/oltre_'+k+'.png',D+f'combat/sfondo_oltre/{k}.png')
        for k in CIELO: put('out/oltre_'+k+'.png',D+f'combat/sortita/oltre_{k}.png')
        J['combat']['sortie']['sfondo_oltre']={k:f'combat/sortita/oltre_{k}.png' for k in CIELO}
        J['combat']['boss']['sfondo_oltre']={k:f'combat/sfondo_oltre/{k}.png' for k in PIANI}; json.dump(J,open(D+'art.json','w'),ensure_ascii=False,indent=1)
    else: o=(sys.argv[1] if len(sys.argv)>1 else 'out/').rstrip('/')+'/'; os.makedirs(o,exist_ok=True); draw(o)
