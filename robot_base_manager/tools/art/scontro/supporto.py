"""supporto.py - La navicella di supporto: un cargo tozzo con due capsule ai fianchi, turchese e arancio. Tre fogli: dall'alto
per la Sortita, in piedi sulla rampa dell'hangar, di fianco per l'Aggancio e lo scontro col Boss (con la calamita sotto la pancia
che tiene i pezzi del Modulare). Si lancia dopo installa_navi.py, installa_aggancio.py e pozzi.py:
python3 supporto.py ../../../assets/art"""
import numpy as np, os; from PIL import Image
from kit import *; import navi
from robot import grooves
TINTE=navi.TER(('#06282e','#0a4a54','#127a84','#26aeb0','#6ae0d6','#d4fff4'),('#4a1a06','#8a3a08','#cc6a12','#f49a28','#ffc85e','#fff0b8'))
def cargo(a,wreck=False,flame=1.0,B=None,calamita=False):
    m=Model(); B=rz(5*np.sin(a))@rx(1.6*np.sin(a+1)) if B is None else B
    if wreck: B=rz(30)@ry(24)@rx(10)
    c=(lambda x:'burn' if wreck and x!='dark' else x)
    # la fusoliera: larga, col muso tondo e la cabina davanti
    m.group().box(B@tr(0,0.4,-1),6.4,4.4,12.4,c('body'),r=3.2); m.ell(B@tr(0,-0.2,11),6.0,4.0,6.4,c('body'),k=2.0)
    m.group().ell(B@tr(0,2.9,11.4),4.0,2.6,4.0,c('glass')); m.group().box(B@tr(0,4.7,-3),4.6,0.8,7.0,c('col'),r=0.6,pat=grooves([(2,-3.6),(2,0),(2,3.6)],0.5,-0.4))
    m.group().box(B@tr(0,5.7,-3),1.0,0.5,3.4,c('col2'),r=0.3); m.group().box(B@tr(0,5.7,-3),3.4,0.5,1.0,c('col2'),r=0.3)            # la croce del soccorso
    for s in(-1,1):
        if wreck and s>0: continue
        m.group().box(B@tr(s*8.4,-0.4,1),4.0,1.2,4.6,c('dark'),r=0.5)                                                              # il pilone e la capsula di carico
        m.group().limb(at(B,s*13.4,-0.6,8.6),at(B,s*13.4,-0.6,-7.6),4.3,4.3,c('col')); m.group().ell(B@tr(s*13.4,-0.6,10.8),3.4,3.4,3.6,c('body'))
        for z in(4.6,-3.6): m.group().cyl(B@tr(s*13.4,-0.6,z)@rx(90),4.7,0.9,c('col2'),b=0.3)
        m.group().fin(B@tr(s*4.2,3.4,-10)@rz(-s*20)@rx(-34),2.8,8.4,0.9,c('col'),t=0.5)
    ex=[(-3.4,0),(3.4,0),(-13.4,-0.6),(13.4,-0.6)]
    for x,y in ex[:3] if wreck else ex:
        r=2.6 if abs(x)<9 else 2.2; m.group().cyl(B@tr(x,y,-13.6)@rx(90),r,2.0,'dark',b=0.5)
        if not wreck and flame>0: L=(6+3*np.sin(a*3+x))*flame; m.group().limb(at(B,x,y,-15),at(B,x,y,-15-L),r*0.8,0.4,'fire')
    if calamita:
        m.group().cyl(B@tr(0,-6.6,3),1.6,2.4,'dark',b=0.3); m.group().box(B@tr(0,-9.4,3),2.4,1.4,8.6,c('col2'),r=0.6); [m.group().box(B@tr(0,-10.8,z),2.6,0.9,1.8,'glass',r=0.4) for z in(-4,10)]
    return m
SOPRA=dict(rim=0.5,ss=4,zoom=0.92,**navi.VIEWT); SZ,AN=navi.SZ,navi.AN
def alto(a,**k): return render(cargo(a,**k),TINTE,*SZ,AN,**SOPRA)
HZ,HA=(48,48),(24,25)
def rampa(f): return render(cargo(0.0 if f==0 else (0.5,1.3)[f-1],flame=0.0 if f==0 else 1.2),TINTE,*HZ,HA,**{**SOPRA,'zoom':0.86})
FZ,FA=(128,72),(66,34)
def fianco(a): return render(cargo(a,B=rz(1.4*np.sin(a)),calamita=True,flame=1.4),TINTE,*FZ,FA,view=90,pitch=-12,zoom=1.75,rim=0.6,ss=4,key=(-0.5,0.8,0.35),sun=(0.72,-0.55,0.10))
def spada():
    """l'Arma a Chiamata: la spada gigante, con la punta in giù"""
    import icons
    m=Model(); m.group().box(tr(0,-26,0),7.4,34,2.0,'steel',r=0.6,pat=grooves([(0,0)],1.0,-0.45)); m.group().limb((0,-56,0),(0,-74,0),7.0,0.6,'steel'); m.box(tr(0,-60,8),20,24,6.4,'steel',r=0.1,op=1); m.box(tr(0,-60,-8),20,24,6.4,'steel',r=0.1,op=1)
    m.group().box(tr(0,9,1),18,3.6,4.6,'gold',r=1.4); m.group().ell(tr(0,9,5.4),4.4,4.4,2.4,'core'); [m.group().limb((s*17,9,0),(s*21,15,0),2.6,0.6,'gold') for s in(-1,1)]
    m.group().box(tr(0,22,0),2.8,10,2.8,'red',r=1.0,pat=grooves([(1,k*4) for k in range(-2,3)],0.6,-0.4)); m.group().ell(tr(0,34,0),4.4,4.0,4.4,'gold')
    return render(m,icons.M,*WZ,(24,40),14,pitch=0,rim=0.7,ss=4)
WZ=(48,118)
def fila(l): return np.concatenate(l,1)
if __name__=='__main__':
    import sys,json
    T=[2*np.pi*i/8 for i in range(8)]
    if len(sys.argv)<2:
        z=lambda im,k:Image.fromarray(im).resize((im.shape[1]*k,im.shape[0]*k),0)
        o=Image.new('RGBA',(900,620),(24,30,52,255)); x=0
        for i,im in enumerate((alto(0.7),alto(2.4),alto(0,wreck=True),navi.render(navi.terran(0,0.7),navi.TEAM[0],*SZ,AN,zoom=0.94,**navi.SHIP,**navi.VIEWT))): o.alpha_composite(z(im,3),(i*200,4))
        for i in range(3): o.alpha_composite(z(rampa(i),3),(i*150,180))
        o.alpha_composite(z(fianco(0.5),4),(0,330)); o.alpha_composite(z(spada(),3),(620,220)); o.save('/tmp/sup.png'); sys.exit()
    from installa import put
    A=sys.argv[1].rstrip('/')+'/'; J=json.load(open(A+'art.json'))
    def metti(im,dove): Image.fromarray(np.asarray(im).astype(np.uint8)).save('/tmp/s.png'); put('/tmp/s.png',A+dove+'.png'); return dove+'.png'
    J['combat']['sortie']['supporto']=dict(image=metti(fila([alto(a) for a in T]+[alto(0,wreck=True)]),'combat/sortita/navicella_supporto'),size=list(SZ),frames=8,note='8 fotogrammi di volo, poi il relitto')
    J['combat']['boss']['supporto']=dict(image=metti(fila([fianco(a) for a in T[::2]]),'combat/navicella_supporto_fianco'),size=list(FZ),frames=4,anchor=list(FA),note='di fianco, verso destra: Aggancio del Modulare e carichi contro il Boss')
    J['combat']['boss']['effetti']['spadone']=dict(image=metti(spada(),'combat/effetti/spadone'),size=list(WZ),frames=1,note="l'Arma a Chiamata, con la punta in giù")
    J['terrain']['support_ship']=dict(image=metti(fila([rampa(f) for f in range(3)]),'base/terreno/navicella_supporto'),size=list(HZ),frames=3,note='ferma nel suo hangar, due fotogrammi di fiamma')
    json.dump(J,open(A+'art.json','w'),ensure_ascii=False,indent=1); print('Navicella di supporto installata')
