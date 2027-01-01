"""antenna.py - L'antenna della Sala trasmissioni: le caselle del condotto col traliccio, e la parabola in superficie.
Si lancia dopo installa_base.py: python3 antenna.py ../../../assets/art"""
import numpy as np, os; from PIL import Image
from stanze import *
from kit import *
def condotto(verso):
    """una casella: verso 'v' (sale) o 'o' (in orizzontale). Il traliccio è lo stesso che si vede nella stanza"""
    s=St(1); W,H=s.W,s.H; M=dict(COM); M['f']=T('#262c44',0.2,0.8,lo=0.34,hi=1.15); M['par']=T('#4c5678',0.7)
    s.box(-6,-8,30,W+12,H+24,3,'f',r=0.1,pat=pannelli(28,13,-0.2) if verso=='v' else pannelli(14,26,-0.2))
    if verso=='v':
        for x in(0,W-9): s.box(x,-8,4,9,H+20,26,'par',r=0.7,pat=grooves([(1,k*13+2) for k in range(-4,5)],0.7,-0.35)); s.box(x+(9 if x==0 else -2),-8,22,2,H+20,4,'acc2',r=0.4)
        for x in(20.4,34.4): s.box(x,-8,20,1.8,H+20,1.8,'acc',r=0.4)
        for k in range(-1,7): y=k*10.4; s.limb((21.6,y,21),(35,y+9.4,21),0.6,0.6,'acc'); s.limb((35,y,21.6),(21.6,y+9.4,21.6),0.6,0.6,'acc2'); s.box(20.4,y-0.6,19.8,15.8,1.2,2,'acc2',r=0.3)
        s.box(27.2,-8,22,2.2,H+20,1.4,'ram',r=0.4)
    else:
        for y in(-3.4,H-FONDO-8): s.box(-6,y,4,W+12,8.6,26,'par',r=0.7,pat=grooves([(0,k*14) for k in range(-3,4)],0.7,-0.35))
        c=23.0                                                  # all'altezza dell'asse del condotto
        for y in(c-7,c+7): s.box(-6,y-0.9,20,W+12,1.8,1.8,'acc',r=0.4)
        for k in range(-1,7): x=k*9.34; s.limb((x,c-7,21),(x+8.4,c+7,21),0.6,0.6,'acc'); s.limb((x,c+7,21.6),(x+8.4,c-7,21.6),0.6,0.6,'acc2'); s.box(x-0.6,c-7,19.8,1.2,14,2,'acc2',r=0.3)
        s.box(-6,c-1,22,W+12,2.0,1.4,'ram',r=0.4)
    im=render(s.m,M,W,H,(0,H-FONDO if verso=='o' else H),0,pitch=0,ss=4,rim=0.7,key=KEY,outline=False); im[...,3]=255; return im
TOP=(64,48); ATT=(32,46)
def parabola():
    """la parabola sul suo piede, rivolta in alto a destra"""
    m=Model(); M=dict(COM); M['pia']=T('#dfe4ea',0.6,lo=0.40,hi=1.1); M['den']=T('#98a4b8',0.5); M['piede']=T('#5a6688',0.8)
    m.group().box(tr(0,2.2,0),12,2.4,9,'piede',r=1.0,pat=hz(3.2)); m.group().box(tr(0,6.0,0),7.6,2.0,7,'acc2',r=0.8)
    for x in(-4.6,4.6): m.group().limb((x,7,0),(x*0.5,18,0),0.9,0.8,'acc')
    for k in range(3): y=8+k*3.4; m.group().limb((-4.4+k*0.7,y,0.4),(3.6-k*0.6,y+3.0,0.4),0.5,0.5,'acc')
    m.group().ell(tr(0,19,0),3.2,3.2,3.2,'piede')
    D_=tr(1.5,26,1)@rz(-38)@rx(38)                              # il piatto: un disco bombato, il bordo, il fondo più scuro
    m.group().ell(D_@tr(0,-1.6,0),14.6,4.6,14.6,'den'); m.group().cyl(D_@tr(0,1.0,0),14.8,1.2,'pia',b=0.5); m.group().cyl(D_@tr(0,2.0,0),12.6,0.5,'den',b=0.2,pat=lambda p,n:np.where((np.hypot(p[:,0],p[:,2])%4.2)<0.9,-0.28,0.0).astype(np.float32)); m.group().cyl(D_@tr(0,2.5,0),6.0,0.4,'pia',b=0.2)
    f=(D_@np.array([0,13.0,0,1]))[:3]
    for q in(0.3,2.4,4.5): p=(D_@np.array([11.4*np.cos(q),2.2,11.4*np.sin(q),1]))[:3]; m.group().limb(tuple(p),tuple(f),0.5,0.4,'acc')
    m.group().ell(tr(*f),2.0,2.0,2.0,'ros')
    return render(m,M,*TOP,ATT,0,pitch=-10,ss=4,rim=0.7,key=KEY,sun=SUN)
def pezzi():
    return dict(antenna=('antenna',np.concatenate([condotto('v'),condotto('o')],1),dict(size=[CW,CH],frames=2,note='il condotto col traliccio: in verticale, in orizzontale')),
        antenna_top=('antenna_parabola',parabola(),dict(size=list(TOP),anchor=list(ATT),note="in superficie; di fianco si gira verso l'esterno")))
if __name__=='__main__':
    import sys,json
    if len(sys.argv)<2: sys.exit('uso: python3 antenna.py CARTELLA_ART')
    from installa import put
    A=sys.argv[1].rstrip('/')+'/'; J=json.load(open(A+'art.json'))
    for k,(n,im,info) in pezzi().items():
        Image.fromarray(np.asarray(im).astype(np.uint8)).save('/tmp/'+n+'.png'); put('/tmp/'+n+'.png',A+f'base/terreno/{n}.png'); J['terrain'][k]=dict(image=f'base/terreno/{n}.png',**info)
    json.dump(J,open(A+'art.json','w'),ensure_ascii=False,indent=1); print('Antenna installata')
