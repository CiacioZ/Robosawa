"""varco.py - Il varco dell'Atto III sulla mappa del mondo, e lo stemma del Robot nero.
Dieci stadi (una riga l'uno): prima uno strappo sull'oceano, poi un occhio che si apre, alla fine un vortice con dentro
l'Imperatore. Otto fotogrammi che girano senza salti. Tutto a quadretti: tavolozza corta e retino, niente sfumature.
  python3 varco.py                    anteprima_varco.png
  python3 varco.py esporta CARTELLA   scrive varco.png e stemma_nero.png in CARTELLA/world (assets/art) e aggiorna art.json"""
import numpy as np, json, os, sys
from PIL import Image
W,H=100,88; CX,CY=W/2,H/2; STADI,NF=10,8; BR=3          # bracci della spirale
hx=lambda h:tuple(int(h[i:i+2],16) for i in(1,3,5))
VUOTO=[hx(c) for c in('#07030f','#120726','#1f0d40')]
ANELLO=[hx(c) for c in('#2b1158','#4c1f8e','#7a34c8','#b45cf0','#eaa4ff','#fff4ff')]
NUBI=[hx(c) for c in('#0a1a34','#16233f','#2a2350')]
FUOCO=[hx(c) for c in('#7a1c10','#d8481c','#ff9a34','#ffe08a')]
TINTE={k:hx(c) for k,c in dict(k='#0a0712',d='#2c2a3c',m='#55506c',y='#f4c030',Y='#ffe88a',o='#a86a14',r='#ff3420',R='#ffc070',w='#f0e8d8').items()}
CAPO="""
..........y..........
.........kyk.........
.....y...kYk...y.....
.....yk..kYk..ky.....
..y..kYk.kYk.kYk..y..
..yk.kYk.kYk.kYk.ky..
..kYkkYkkoYokkYkkYk..
...kYooYooYooYooYk...
...kkoooooooooookk...
....kdddddddddddk....
...kdmmmdddddmmmdk...
...kdkRrkdddkrRkdk...
...kddkrkdddkrkddk...
....kddddmmmddddk....
....kdddmmmmmdddk....
.....kddkmmmkddk.....
.....kdwkwkwkwdk.....
......kkwkwkwkk......
.......kdddddk.......
........kkkkk........""".strip('\n').split('\n')
BAY=(np.array([[0,8,2,10],[12,4,14,6],[3,11,1,9],[15,7,13,5]])+0.5)/16
def rumore(a,b,seme):
    """onde sommate: basta per nuvole e filamenti, e gira senza cuciture"""
    r=np.random.default_rng(seme); s=np.zeros_like(a)
    for k in range(5): n,m,f=r.integers(1,4)*BR,r.uniform(3,11),r.uniform(0,6.28); s+=np.sin(n*a+m*b+f)/(1+k*0.35)
    return s/3.0
def stadio(k,i):
    f=k/(STADI-1); g=i/NF; rx=9+23*f; ry=rx*(0.26+0.62*min(1,f*1.25)); Y,X=np.mgrid[0:H,0:W].astype(float); x,y=X+0.5-CX,Y+0.5-CY
    d=np.hypot(x/rx,y/ry); an=np.arctan2(y/ry,x/rx); giro=2*np.pi/BR*g; T=np.tile(BAY,(H//4+1,W//4+1))[:H,:W]; o=np.zeros((H,W,4),np.uint8)
    def metti(m,c): o[m]=(*c,255)
    # le nubi scure tirate dentro dal vortice, sempre più larghe
    sp=an*1.0+np.log(np.maximum(d,0.05))*2.1-giro; n=rumore(sp,np.zeros_like(d),7)+0.5*rumore(sp,d*1.4,11); largo=1.42+0.10*f
    nub=np.clip((largo+0.16*n-d)/0.42,0,1)*(0.55+0.45*np.sin(BR*sp+0.8)); 
    for c,s in((0,0.18),(1,0.44),(2,0.70)): metti((nub>s*0.75+T*0.30)&(d>0.8),NUBI[c])
    # l'anello: filamenti che girano, chiari verso l'interno
    r0,r1=0.60,1.05; q=(d-r0)/(r1-r0); fil=0.5+0.5*np.sin(BR*(an-giro)+np.log(np.maximum(d,0.05))*7.5); br=np.clip(1.15-np.abs(q-0.22)*1.35,0,1)*(0.55+0.55*fil)+0.10*rumore(an-giro,d*2,3)
    m=(q>-0.10)&(q<1.0); L=np.clip(br*6.2-0.6+(T-0.5)*0.9,0,5).astype(int)
    for c in range(6): metti(m&(L==c)&((q<0.72)|(T<1.55-q*1.25)),ANELLO[c])
    # dentro: il buio, e più in là un mondo che non è il nostro
    dentro=d<0.60; metti(dentro,VUOTO[0]); alone=np.clip((d-0.30)/0.30,0,1)*(0.6+0.4*np.sin(BR*(an-giro*1.0)+d*9)); metti(dentro&(alone>0.35+T*0.4),VUOTO[1]); metti(dentro&(alone>0.72+T*0.35),VUOTO[2])
    r=np.random.default_rng(5)
    for _ in range(int(3+16*f)):
        a,b=r.uniform(0,6.28),r.uniform(0.05,0.5); a2=a+giro*0.0; px,py=int(CX+np.cos(a2)*b*rx),int(CY+np.sin(a2)*b*ry); t=r.integers(0,NF)
        if dentro[py,px] and (i+t)%NF>1: metti((X==px)&(Y==py),ANELLO[3] if (i+t)%NF%3 else ANELLO[5])
    if k>=5:                              # il mondo alieno: una falce arancio che sale dal fondo
        e=(k-5)/4; pr=0.42*rx; py=CY+ry*(0.52-0.16*min(1,e*2)); pd=np.hypot(X+0.5-CX,(Y+0.5-py)*1.02)/pr; p=dentro&(pd<1); lum=np.clip(1.25-np.hypot(X+0.5-CX+pr*0.42,Y+0.5-py+pr*0.5)/pr,0,1); 
        metti(p,FUOCO[0]); metti(p&(lum>0.30+T*0.25),FUOCO[1]); metti(p&(lum>0.62+T*0.25),FUOCO[2])
    if k>=8:                              # e davanti, corona d'oro e occhi rossi, chi sta per uscire
        x0,y0=int(CX)-10,int(CY)-11; vivo=k==9
        for j,riga in enumerate(CAPO):
            for l,ch in enumerate(riga):
                if ch=='.': continue
                c=TINTE[ch] if vivo else TINTE[ch] if ch in 'rR' else tuple(int(v*0.42+w*0.58) for v,w in zip(TINTE[ch],VUOTO[1]))
                if ch in 'rR' and i%NF==5: c=tuple(v//3 for v in c)
                o[y0+j,x0+l]=(*c,255)
    # i fulmini: dall'anello verso fuori, un attimo l'uno
    r=np.random.default_rng(100+i//2+k*9)
    for _ in range((1 if k<3 else 2 if k<7 else 3) if i%4<2 else 0):
        a=r.uniform(0,6.28); p=0.95; q_=a
        while p<1.42:
            p2,q2=p+0.12,q_+r.uniform(-0.20,0.20); n=8
            for t in np.linspace(0,1,n): b,c=p+(p2-p)*t,q_+(q2-q_)*t; px,py=int(CX+np.cos(c)*b*rx),int(CY+np.sin(c)*b*ry); (0<=px<W and 0<=py<H) and metti((X==px)&(Y==py),ANELLO[5] if p<1.2 else ANELLO[4])
            p,q_=p2,q2
    return Image.fromarray(o)
def foglio():
    o=Image.new('RGBA',(W*NF,H*STADI))
    for k in range(STADI):
        for i in range(NF): o.paste(stadio(k,i),(i*W,k*H))
    return o
def tavolozza(im):
    """pochi colori: a tavolozza pesa un quarto"""
    C=[c for _,c in im.getcolors(256)]; at={c:i for i,c in enumerate(C)}; p=Image.new('P',im.size); p.putdata([at[c] for c in im.getdata()]); p.putpalette([v for c in C for v in c[:3]]+[0]*(768-3*len(C)),'RGB'); return p,bytes(c[3] for c in C)
def stemma(src):
    """lo stemma della base coi colori del Robot nero: acciaio scuro, corna rosse, colletto viola, occhi di brace"""
    M={(255,215,91):'#ff7a48',(236,170,17):'#d8342c',(160,106,16):'#7c1820',(216,46,24):'#7a3cc8',(255,106,72):'#e0a0ff',(47,93,142):'#4a4c60',(29,58,92):'#2a2a3a',(44,52,64):'#3a3a4a',(247,236,217):'#a8acc0',(185,178,166):'#6c7088',(255,255,255):'#d8dcec'}
    a=np.array(Image.open(src).convert('RGBA')); b=a.copy()
    for k,v in M.items(): b[(a[...,:3]==k).all(-1)&(a[...,3]>0)]=(*hx(v),255)
    H_,W_=b.shape[:2]          # gli occhi: erano gialli, sotto l'elmo
    for y in range(8,12):
        for x in range(W_):
            if tuple(a[y,x,:3])==(255,215,91) and 5<=x<=13: b[y,x]=(255,176,64,255)
    return Image.fromarray(b)
if __name__=='__main__':
    if len(sys.argv)>2 and sys.argv[1]=='esporta':
        D=sys.argv[2]; w=os.path.join(D,'world'); f,t=tavolozza(foglio()); f.save(os.path.join(w,'varco.png'),transparency=t,optimize=True); stemma(os.path.join(w,'stemma.png')).save(os.path.join(w,'stemma_nero.png'))
        p=os.path.join(D,'art.json'); J=json.load(open(p)); g=J['world']['figures']; g['stemma_nero']=dict(image='world/stemma_nero.png',size=[19,19],frames=1)
        J['world']['gate']=dict(image='world/varco.png',size=[W,H],frames=NF,stages=STADI,at=[206,172]); json.dump(J,open(p,'w'),indent=1,ensure_ascii=False); print('varco',os.path.getsize(os.path.join(w,'varco.png')))
    else:
        base=os.path.join(os.path.dirname(os.path.abspath(__file__)),'mondo_out'); o=Image.new('RGBA',(W*5*3,H*2*3),(20,50,96,255))
        for k in range(STADI): s=stadio(k,int(k*3)%NF).resize((W*3,H*3),0); o.alpha_composite(s,((k%5)*W*3,(k//5)*H*3))
        o.save('anteprima_varco.png')
