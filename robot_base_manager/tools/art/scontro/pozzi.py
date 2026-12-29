"""pozzi.py - I pozzi di lancio degli hangar: le caselle del pozzo, il portello in superficie, le navicelle
in piedi sulla rampa. Si lancia dopo installa_base.py: python3 pozzi.py ../../../assets/art"""
import numpy as np, os; from PIL import Image
from stanze import *; import navi
from kit import *
def pozzo(verso,primo,ultimo):
    """una casella: verso 'v' (sale) o 'o' (in orizzontale); primo/ultimo = ha la parete da quel lato"""
    s=St(1); W,H=s.W,s.H; M=dict(COM); M['f']=T('#36424f',0.2,0.7,lo=0.34,hi=1.15); M['par']=T('#66788a',0.8)
    s.box(-6,-8,30,W+12,H+24,3,'f',r=0.1,pat=pannelli(28,13,-0.2) if verso=='v' else pannelli(14,26,-0.2))
    if verso=='v':
        for x,on in((0,primo),(W-6,ultimo)):
            if not on: continue
            s.box(x,-8,0,6,H+20,30,'par',r=0.7,pat=grooves([(1,k*13+2) for k in range(-4,5)],0.7,-0.35)); q=5.2 if x==0 else -1.4
            s.box(x+(6 if x==0 else -3),-8,20,3,H+20,4,'acc2',r=0.4,pat=grooves([(1,k*6.5) for k in range(-6,7)],0.5,-0.3))
            for y in(8,34): s.box(x+(6.4 if x==0 else -2.4),y,18,2,5,2,'gO',r=0.4)
        for y in(0.5,26.5): s.box(-4,y,27,W+8,2.2,2.6,'acc2',r=0.4)
        if primo and ultimo: s.box(W/2-1.4,-8,28,2.8,H+20,2,'scu',r=0.3)
    else:
        for y,on in((-3.4,ultimo),(H-FONDO-5.4,primo)):
            if not on: continue
            s.box(-6,y,0,W+12,6,30,'par',r=0.7,pat=grooves([(0,k*14) for k in range(-3,4)],0.7,-0.35))
            s.box(-6,y+(6 if y<0 else -3),20,W+12,3,4,'acc2',r=0.4,pat=grooves([(0,k*7) for k in range(-5,6)],0.5,-0.3))
            for x in(9,37): s.box(x,y+(6.6 if y<0 else -2.6),18,5,2,2,'gO',r=0.4)
        for x in(1,29): s.box(x,-8,27,2.2,H+20,2.6,'acc2',r=0.4)
    im=render(s.m,M,W,H,(0,H-FONDO if verso=='o' else H),0,pitch=0,ss=4,rim=0.7,key=KEY,outline=False); im[...,3]=255; return im
def anta():
    """mezza anta del portello, 28×12: quella di sinistra (l'altra è specchiata)"""
    s=St(1); M=dict(COM); M['an']=T('#8a9aa8',1.0)
    s.box(0,0,0,28,8.6,12,'an',r=0.9,pat=grooves([(0,-7),(0,0),(0,7)],0.7,-0.35)); s.box(0,6.6,-1,28,2.2,8,'oro',r=0.4,pat=hz(3)); s.box(25.4,0,-1.2,2.6,8.8,8,'scu',r=0.4)
    return render(s.m,M,28,12,(0,11),0,pitch=-10,ss=4,rim=0.7,key=KEY)
SZ=(48,48); AN=(24,26)
def nave(i,f): return render(navi.terran(i,0.0 if f==0 else (0.5,1.3)[f-1],flame=0.0 if f==0 else 1.3),navi.TEAM[i],*SZ,AN,zoom=0.94,**navi.SHIP,**navi.VIEWT)
def pezzi():
    """i tre fogli, con le misure per art.json"""
    # il pozzo, in verticale: da solo, metà sinistra, metà destra; in orizzontale: da solo, alto, in mezzo, basso
    P=[pozzo('v',1,1),pozzo('v',1,0),pozzo('v',0,1),pozzo('o',1,1),pozzo('o',1,0),pozzo('o',0,0),pozzo('o',0,1)]
    return dict(
        launch_shaft=('pozzo',np.concatenate(P,1),dict(size=[CW,CH],frames=7,note='in verticale: da solo, metà sinistra, metà destra; in orizzontale: da solo, alto, in mezzo, basso')),
        launch_door=('portello',anta(),dict(size=[28,12],note="l'anta di sinistra: l'altra è specchiata")),
        hangar_ships=('navicelle_hangar',np.concatenate([np.concatenate([nave(i,f) for f in range(3)],1) for i in range(5)],0),dict(size=list(SZ),frames=3,note='righe: una navicella per posto (come nella Sortita); colonne: ferma, due fotogrammi di fiamma')))
if __name__=='__main__':
    import sys,json
    if len(sys.argv)<2: sys.exit('uso: python3 pozzi.py CARTELLA_ART')
    from installa import put
    A=sys.argv[1].rstrip('/')+'/'; J=json.load(open(A+'art.json'))
    for k,(n,im,info) in pezzi().items():
        Image.fromarray(np.asarray(im).astype(np.uint8)).save('/tmp/'+n+'.png'); put('/tmp/'+n+'.png',A+f'base/terreno/{n}.png'); J['terrain'][k]=dict(image=f'base/terreno/{n}.png',**info)
    json.dump(J,open(A+'art.json','w'),ensure_ascii=False,indent=1); print('Pozzi di lancio installati')
