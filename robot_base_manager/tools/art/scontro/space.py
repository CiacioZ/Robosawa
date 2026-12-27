"""space.py - Lo sfondo della Sortita: nebulosa, stelle su tre piani, la Terra in basso, la Luna."""
import numpy as np
from backdrop import fbm,noise,hx,grad,save
W,H=1200,420
rng=np.random.default_rng(4); BAY=np.array([[0,8,2,10],[12,4,14,6],[3,11,1,9],[15,7,13,5]])/16-0.47
def bay(h,w): return np.tile(BAY,(h//4+1,w//4+1))[:h,:w]
Y,X=np.mgrid[0:H,0:W].astype(float)
def nebula():
    wx=fbm(X/170,Y/170,3,4)*2.4; wy=fbm(X/170+9,Y/170+4,7,4)*2.4
    a=fbm(X/210+wx,Y/150+wy,11,6); b=fbm(X/260+wy+5,Y/190+wx,23,5); lane=fbm(X/90+wx*1.4,Y/60+wy,31,5)
    v=np.clip((a-0.44)*3.2,0,1)*np.clip(1.25-np.abs(Y-150)/260,0.2,1); c=np.clip((b-0.47)*3.4,0,1); dark=np.clip((lane-0.52)*3.6,0,1)
    n=9; q=lambda t:np.floor(np.clip(t+bay(H,W)*0.085,0,0.999)*n)/(n-1)
    base=grad([(0,'#070818'),(0.5,'#0a0c20'),(1,'#0d1228')],Y/H); mag=grad([(0,'#0d0c24'),(0.35,'#241746'),(0.62,'#4a2468'),(0.84,'#8a3a7c'),(1,'#d4708a')],q(v)); teal=grad([(0,'#0a0c20'),(0.4,'#10244a'),(0.75,'#1c4c74'),(1,'#3c8ca0')],q(c))
    k=np.clip(q(v)*1.15,0,1)[...,None]; o=base*(1-k)+mag*k; k2=(np.clip(q(c)*0.8,0,1)*(1-q(v)*0.7))[...,None]; o=o*(1-k2)+teal*k2; o=o*(1-0.55*(np.floor(dark*5)/5)[...,None]*np.clip(v*1.4,0,1)[...,None])
    return np.dstack([o,np.full((H,W),255.0)])
def starfield(n,big,cols,seed):
    r=np.random.default_rng(seed); a=np.zeros((H,W,4))
    for _ in range(n):
        x,y=r.integers(2,W-2),r.integers(2,H-2); c=hx(cols[r.integers(0,len(cols))]); a[y,x]=[*c,255]
        if big and r.random()<0.34:
            for dx,dy in((1,0),(-1,0),(0,1),(0,-1)): a[y+dy,x+dx]=[*(c*0.62),190]
    return a
def earth():
    hh=150; R=1500.0; cx,cy=W/2,R+40; y,x=np.mgrid[0:hh,0:W].astype(float); dx,dy=(x-cx)/R,(y-cy)/R; r2=dx*dx+dy*dy; inside=r2<1; z=np.sqrt(np.clip(1-r2,0,1)); depth=np.clip((np.sqrt((x-cx)**2+(y-cy)**2)-R)*-1,-60,400)
    # coordinate sulla superficie, schiacciate verso il bordo
    u=(x-cx)/7.0; v=np.sqrt(np.clip(depth,0,None))*7.6; land=fbm(u/16+40,v/11+3,5,6); lit=np.clip(0.95-(x/W)*0.75+0.0*v,0,1); cl=fbm(u/9+2*fbm(u/20,v/12,3,3),v/5.4+8,17,6)
    sea=grad([(0,'#0a1a3c'),(0.35,'#113a6e'),(0.7,'#2068a4'),(1,'#48a0cc')],np.floor(np.clip(lit*0.9+bay(hh,W)*0.10,0,0.99)*8)/7); lnd=grad([(0,'#10201e'),(0.4,'#24462e'),(0.75,'#5a7a3c'),(1,'#b8a868')],np.floor(np.clip(lit*0.75+(land-0.52)*1.4+bay(hh,W)*0.12,0,0.99)*7)/6); cld=grad([(0,'#2a3458'),(0.5,'#8aa4c8'),(1,'#f8f4ee')],np.floor(np.clip(lit*0.95+0.05+(cl-0.6)*1.2+bay(hh,W)*0.10,0,0.99)*7)/6)
    o=np.where((land>0.53)[...,None],lnd,sea); o=np.where((cl>0.55)[...,None],cld,o)
    night=(lit<0.46)&(land>0.54)&(cl<0.55)&(rng.random((hh,W))<0.10*(0.5-lit)*2+0.02); o[night]=hx('#ffcf7a')
    at=np.clip(1-depth/26,0,1); at=np.floor((at+bay(hh,W)*0.10)*7).clip(0,7)/7; o=o*(1-0.72*at[...,None])+hx('#8fe0ff')*(0.72*at*(0.35+0.65*lit))[...,None]
    a=np.zeros((hh,W,4)); a[...,:3]=o; a[inside,3]=255; g=np.clip(1+depth/38,0,1)**2.2*(~inside); g=np.floor((g+bay(hh,W)*0.07)*9).clip(0,9)/9; a[~inside,:3]=hx('#5ab4ff'); a[~inside,3]=(g*210*(0.4+0.6*lit))[~inside]; return a
def moon():
    S=112; y,x=np.mgrid[0:S,0:S]-S/2+0.5; R=50.0; r=np.hypot(x,y); z=np.sqrt(np.clip(R*R-r*r,0,None)); nx,ny,nz=x/R,y/R,z/R; hgt=np.zeros((S,S)); q=np.random.default_rng(9)
    for i in range(46):
        a=q.normal(size=3); a/=np.linalg.norm(a); a[2]=abs(a[2]); rad=q.choice([0.06,0.09,0.13,0.2],p=[.5,.28,.15,.07]); d=np.sqrt((nx-a[0])**2+(ny-a[1])**2+(nz-a[2])**2); hgt+=np.where(d<rad,-0.8*(1-(d/rad)**2),0)*rad*3+np.exp(-((d-rad)/0.016)**2)*0.10
    gy,gx=np.gradient(hgt*9); lx,ly,lz=-0.72,-0.52,0.46; L=np.clip((nx-gx)*lx+(ny-gy)*ly+nz*lz,0,1); mare=fbm(x/22+3,y/22+7,6,4); v=np.clip(L*1.05+0.05-np.clip(mare-0.5,0,1)*0.55,0,0.99); a=np.zeros((S,S,4)); a[...,:3]=grad([(0,'#1a1c34'),(0.2,'#33365a'),(0.45,'#6e6e88'),(0.72,'#b4aca8'),(1,'#f6ecd8')],np.floor((v+bay(S,S)*0.10).clip(0,0.99)*7)/6); a[r<R,3]=255; return a
def bubble(N):
    out=[]; S=72; y,x=np.mgrid[0:S,0:S]-S/2+0.5; R=32.0; r=np.hypot(x,y*1.0); nz=np.sqrt(np.clip(1-(r/R)**2,0,1)); f=1/(0.35+0.65*nz); u=x*f/7.0; v=y*f/7.0
    qy=v/0.866; row=np.floor(qy); ox=(u+0.5*(row%2))%1-0.5; oy=qy%1-0.5; hexd=np.maximum(np.abs(ox),np.abs(oy)*0.9+np.abs(ox)*0.45); line=hexd>0.42
    for i in range(N):
        sweep=np.exp(-((((x+y)/(2*R)+0.5-i/N)%1-0.5)/0.12)**2); a=np.zeros((S,S,4)); ins=r<R; a[...,:3]=hx('#5ad0ff'); a[ins,3]=(26+110*(r/R)**4+50*sweep)[ins]; q=ins&line; a[q,:3]=hx('#b4f0ff'); a[q,3]=np.clip(40+90*(r/R)**2+130*sweep,0,255)[q]; e=np.abs(r-R+0.6)<0.9; a[e,:3]=hx('#f0feff'); a[e,3]=235; hl=(np.hypot(x+13,y+15)<5)&ins; a[hl,:3]=255; a[hl,3]=np.maximum(a[hl,3],120); out.append(a)
    return out
def wave(N):
    """onda d'urto dello sbarramento: ellisse larga quanto l'area colpita"""
    out=[]; Wd,Hh=232,100; y,x=np.mgrid[0:Hh,0:Wd].astype(float); x=(x-Wd/2+0.5)/104; y=(y-Hh/2+0.5)/42; r=np.hypot(x,y); n=fbm(np.arctan2(y,x)*3+9,r*2,3,3)
    for i in range(N):
        t=(i+0.5)/N; R=0.18+0.86*(1-(1-t)**2.2); th=0.20*(1-t)+0.02; a=np.zeros((Hh,Wd,4)); d=np.abs(r-R*(0.94+0.12*n)); 
        for k,c,o in((1.0,'#c8401e',150),(0.6,'#ff9a3a',220),(0.28,'#fff0b0',255)): m=d<th*k; a[m,:3]=hx(c); a[m,3]=o*(1-t*0.55)
        out.append(a)
    return out
if __name__=='__main__':
    import json,os; os.makedirs('out',exist_ok=True); from effects import ex,strip; from engine import render; from kit import *; import navi
    save(nebula(),'out/spazio.png'); save(starfield(420,False,['#38426a','#4a5684','#5c4a78'],1),'out/stelle_a.png'); save(starfield(170,True,['#8ea4cc','#b8c4e0','#d8a8c0'],2),'out/stelle_b.png'); save(starfield(46,True,['#ffffff','#fff0d0','#c8f0ff'],3),'out/stelle_c.png'); save(earth(),'out/terra.png'); save(moon(),'out/luna.png')
    J={}; 
    def put(n,fr): s,c=strip(fr,n); J[n]=dict(image=f'combat/sortita/{n}.png',size=s,frames=c)
    put('esplosione',ex(56,10,5)); put('scudo',bubble(6)); put('onda',wave(9))
    m=Model(); m.group().limb((0,0,-6),(0,0,4),2.6,2.6,'body'); m.group().limb((0,0,4),(0,0,9),2.6,0.4,'col'); [m.group().fin(ry(0)@tr(0,0,-5)@rz(90*k)@rx(-60),2.2,6,0.7,'col',t=0.4) for k in range(4)]; put('missile',[render(m,navi.TEAM[0],20,28,(10,14),180,pitch=-70,zoom=1.0,key=navi.KEY,sun=(0.7,-0.5,0.1)).astype(float)]); json.dump(J,open('out/effetti_sortita.json','w'))
