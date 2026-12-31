"""effects.py - Esplosioni, impatti, raggi, barriera, fumo: rumore e soglie su poche tinte."""
import numpy as np
from PIL import Image
from backdrop import fbm,hx,save
FIRE=['#2a1024','#5a1c30','#a8322c','#ec5a26','#ffa234','#ffe07a','#fffbe6']
def tones(v,ramp): return np.array([hx(c) for c in ramp])[np.clip(v,0,len(ramp)-1).astype(int)]
def strip(fr,name): 
    a=np.concatenate(fr,1); save(a,'out/'+name+'.png'); return [fr[0].shape[1],fr[0].shape[0]],len(fr)
def ex(S,N,seed):
    out=[];y,x=np.mgrid[0:S,0:S]-S/2+0.5;r=np.hypot(x,y)/(S/2);an=np.arctan2(y,x)
    for i in range(N):
        t=(i+0.5)/N; R=0.30+0.62*(1-(1-t)**2.4); n=fbm(x/11+40+seed,y/11+9+t*2.4,seed,4); n2=fbm(x/6+seed,y/6-t*3,seed+9,3)
        body=R*(0.72+0.62*n)-r; hole=np.clip((t-0.32)/0.68,0,1)*1.12*(0.55+0.9*n2)
        m=(body>0)&(r>hole*R*0.9-0.05)&(n2>np.clip((t-0.55)*1.35,0,1)*0.95)
        heat=body/R*4.6+(1-t)*3.4-1.2+(n-0.5)*3
        a=np.zeros((S,S,4)); a[...,:3]=tones(np.floor(heat),FIRE); a[m,3]=255
        if t<0.24: q=r<0.42*(1-t*1.6); a[q,:3]=hx('#fffbe6'); a[q,3]=255
        out.append(a)
    return out
def impact(S,N):
    out=[];y,x=np.mgrid[0:S,0:S]-S/2+0.5;r=np.hypot(x,y)/(S/2);an=np.arctan2(y,x)
    for i in range(N):
        t=(i+0.3)/N; sp=np.zeros((S,S))
        for k in range(11):
            a0=k*2*np.pi/11+0.25*np.sin(k*5.1); L=0.62+0.36*((k*37)%10)/10; d=np.abs((an-a0+np.pi)%(2*np.pi)-np.pi)*r; hd=t*L*1.1; tl=max(0,t*1.7-0.62)*L
            w=0.055*(1-t)+0.012; sp=np.maximum(sp,((d<w*(1-(r-tl)/(max(hd-tl,1e-3))*0.75))&(r<hd+0.18*(1-t))&(r>tl))*1.0)
        st=0.55+0.45*np.abs(np.cos(an*4+0.4))**3; core=r<0.62*(1-t)**0.8*st; a=np.zeros((S,S,4)); ring=np.abs(r-(0.25+0.66*t))<0.045*(1-t)
        for m,c in((ring,'#ff8a3c'),(sp>0,'#ffd86a'),(r<0.80*(1-t)*st,'#ffb040'),(core,'#fffbe6')): a[m,:3]=hx(c);a[m,3]=255
        out.append(a)
    return out
def beam(Wd,Hh,N,ramp,seed):
    """tassello di raggio, ripetibile in orizzontale"""
    out=[];y,x=np.mgrid[0:Hh,0:Wd].astype(float);v=np.abs(y-Hh/2+0.5)/(Hh/2)
    for i in range(N):
        ph=i/N*2*np.pi; w=0.80+0.07*np.sin(x/Wd*2*np.pi*3-ph)+0.05*np.sin(x/Wd*2*np.pi*7+2*ph)+ (0.04*np.sin(x/Wd*2*np.pi*13-3*ph))
        h=(1-v/w); streak=0.16*np.sin(x/Wd*2*np.pi*2-ph+np.floor(y/2)*2.3)
        t=np.floor((np.clip(h,0,1)**0.62+streak*(h<0.75))*len(ramp)); a=np.zeros((Hh,Wd,4)); a[...,:3]=tones(t,ramp); a[h>0,3]=255; out.append(a)
    return out
def barrier(N):
    Wd,Hh=52,150; out=[]; y,x=np.mgrid[0:Hh,0:Wd].astype(float); cy=(y-Hh/2)/(Hh/2)
    for i in range(N):
        arc=Wd-8-26*cy**2; d=arc-x; inside=(d>0)&(d<22*(1-0.3*np.abs(cy)))&(np.abs(cy)<0.985); edge=(np.abs(d)<1.6)&(np.abs(cy)<0.985)
        # celle esagonali
        s=9.0; qx=(x+cy*cy*26)/s; qy=y/(s*0.866); row=np.floor(qy); ox=(qx+0.5*(row%2))%1-0.5; oy=qy%1-0.5; hexd=np.maximum(np.abs(ox)*1.0+0,np.abs(oy)*0.9+np.abs(ox)*0.45)
        lines=hexd>0.43; sweep=np.exp(-(((y/Hh-(i/N))%1-0.5)/0.13)**2); f=np.clip(1-d/24,0,1)
        a=np.zeros((Hh,Wd,4)); a[...,:3]=hx('#58c8f0'); a[inside,3]=(40+70*f+80*sweep*f)[inside]; q=inside&lines; a[q,:3]=hx('#a8ecff'); a[q,3]=np.clip(90*f+150*sweep*f+30,0,255)[q]; a[edge,:3]=hx('#f0feff'); a[edge,3]=255
        out.append(a)
    return out
def plasma(N):
    S=26;W2=44;out=[];y,x=np.mgrid[0:S,0:W2].astype(float);y=y-S/2+0.5
    for i in range(N):
        xx=x-12; r=np.hypot(xx,y); tail=np.clip(xx/30,0,1); n=fbm(x/5-i*1.3,y/4+3+i*0.7,5,3); wd=9.5*(1-tail)**0.8*(0.75+0.5*n)
        d=np.where(xx<0,r-9.6,np.abs(y)-wd); m=(d<0)&(xx<30); h=np.where(xx<0,1-r/9.6,(1-np.abs(y)/np.maximum(wd,0.1))*(1-tail*0.9)); a=np.zeros((S,W2,4)); a[...,:3]=tones(np.floor(np.clip(h,0,1)**0.6*6.6+0.6),FIRE); a[m,3]=255; out.append(a)
    return out
def smoke(S,N):
    out=[];y,x=np.mgrid[0:S,0:S]-S/2+0.5;r=np.hypot(x,y)/(S/2)
    for i in range(N):
        t=(i+0.5)/N;n=fbm(x/7+3,y/7+t*2,8,4);R=0.4+0.55*t;b=R*(0.6+0.8*n)-r;m=(b>0)&(n>t*0.62); a=np.zeros((S,S,4)); a[...,:3]=tones(np.floor(b/R*4+(-x-y)/S*2.2+0.8),['#2a1a30','#432a42','#6a4252','#9c6460','#cc9078']); a[m,3]=np.where(t>0.7,150,220); out.append(a)
    return out
ICE=['#123a6a','#2478c0','#4cb0ee','#94dcff','#d8f6ff','#ffffff']
def flame(W,H,N):
    """una fiammella che brucia sul posto"""
    out=[];y,x=np.mgrid[0:H,0:W].astype(float); u=(x-W/2+0.5)/(W/2); v=1-y/H
    for i in range(N):
        n=fbm(x/5+3,y/6+i/N*6,4,3); n2=fbm(x/3.4+9,y/4+i/N*8,6,2); w=0.86*(1-v)**0.62*(0.62+0.7*n); s=0.22*np.sin(i/N*2*np.pi+v*4)*v
        h=1-np.abs(u-s)/np.maximum(w,0.02); m=(h>0)&(v<0.98)&(n2+0.30>v*0.85); a=np.zeros((H,W,4)); a[...,:3]=tones(np.floor(np.clip(h,0,1)**0.7*4.6+(1-v)*2.0+0.4),FIRE[1:]); a[m,3]=255; out.append(a)
    return out
def armi(put):
    """le armi dell'Armeria: punta dell'arpione, trivella che gira, raggio di ghiaccio, cristalli e fiamme"""
    from engine import render,Model,Mat,tr,rx,ry,rz; from kit import spiral,ribs; from bestie import STEEL,gem; from robot import grooves
    L=dict(pitch=3,sun=(0.95,0.25,-0.15),key=(0.3,0.85,0.42)); GOLD=Mat(['#4a2408','#8a4a0c','#cc7e14','#f4b430','#ffde72','#fffac8']); RED=Mat(['#4a0a12','#861220','#c2222a','#ec4640','#ff8468','#ffc8a8']); mats=dict(steel=STEEL,gold=GOLD,red=RED,ice=gem('#1a4a86','#2c7cc0','#58b0e4','#98daf6','#d6f6fe','#ffffff'))
    def arpione():
        m=Model(); X=rz(-90); m.group().cyl(X@tr(0,-10,0),2.2,8,'steel',b=0.5); m.group().cyl(X@tr(0,-3,0),3.4,2.2,'red',b=0.6); m.group().spike(X@tr(0,-1,0),4.6,0.2,17,'steel')
        for s in(-1,1): m.group().limb(np.array([3,s*2.4,0]),np.array([-5,s*8.6,0]),1.9,0.4,'steel')
        return m
    def trivella(a):
        m=Model(); X=rz(-90); m.group().cyl(X@tr(0,-15,0),10.4,4.4,'red',b=1.0,pat=grooves([(1,0)],0.7)); m.group().cyl(X@tr(0,-9,0),11.6,1.8,'gold',b=0.5); m.group().spike(X@tr(0,-7.4,0)@ry(a),10.4,0.3,33,'steel',pat=spiral(7.0,1.0)); return m
    def ghiaccio():
        m=Model(); r=np.random.default_rng(4)
        for i in range(15): x=-34+i*4.9+r.uniform(-1.5,1.5); h=(9+15*(1-(x/38)**2))*r.uniform(0.6,1.1); m.group().spike(tr(x,0,r.uniform(-5,6))@rz(-x*0.7+r.uniform(-8,8)),3.4+1.6*r.random(),0.3,h,'ice',b=0.3)
        return m
    put('arpione',[render(arpione(),mats,48,24,(22,12),0,**L).astype(float)]); put('trivella',[render(trivella(i*90),mats,64,40,(26,20),0,**L).astype(float) for i in range(4)]); put('ghiaccio',[render(ghiaccio(),mats,90,40,(45,34),0,**L).astype(float)])
    put('raggio_gelo',beam(64,26,4,ICE,5)); put('fiammella',flame(20,28,6)); put('vampa',ex(44,9,21))
if __name__=='__main__':
    import json,sys; J=json.load(open('out/effetti.json')) if sys.argv[1:]==['armi'] else {}
    def put(n,fr): s,c=strip(fr,n); J[n]=dict(image=f'combat/{n}.png',size=s,frames=c)
    armi(put)
    if sys.argv[1:]==['armi']: json.dump(J,open('out/effetti.json','w')); sys.exit()
    put('esplosione_grande',ex(96,12,3)); put('impatto',impact(80,7)); put('raggio',beam(64,26,4,['#b8321e','#ff6a26','#ffa234','#ffe07a','#fffbe6','#ffffff'],1)); put('raggio_finale',beam(96,78,4,['#8a1a3a','#d8302a','#ff6a26','#ffa234','#ffd25e','#fff0b0','#ffffff','#ffffff'],2))
    
    from robot import rocket,MATS; from engine import render
    [put('pugno'+n,[render(rocket(a,tipo=t),MATS,56,40,(26,20),66,pitch=3,zoom=1.12,sun=(0.95,0.25,-0.15),key=(0.3,0.85,0.42)).astype(float) for a in(0,30,60)]) for n,t in(('','titano'),('_squadra','squadra'),('_modulare','modulare'))]; put('barriera',barrier(6)); put('plasma',plasma(4)); put('fumo',smoke(40,8)); json.dump(J,open('out/effetti.json','w'))
