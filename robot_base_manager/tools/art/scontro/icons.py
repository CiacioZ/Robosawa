"""icons.py - Icone 24×24 delle mosse, delle difese e dei colpi del Boss, dagli stessi modelli."""
import numpy as np; from engine import *; from robot import MATS,rocket,grooves,scale; from kaiju import PAL,COMMON; from PIL import Image
M=dict(MATS); M.update(claw=COMMON['tooth'],fire=COMMON['fire'],
 cyan=Mat(['#0c2a44','#155070','#2284a8','#46b8d8','#8ce4f0','#e6ffff'],spec=2),shadow=Mat(['#1c0a1c','#38122c','#64203c','#96304a','#c84c50','#f08a68']),
 violet=Mat(['#1e0c3a','#3a1a68','#5e2e9c','#8a50cc','#bc88f0','#ecd8ff'],spec=2),green=Mat(['#0c2a1a','#17502c','#2a8040','#50b058','#92dc7c','#e0ffc0']))
def I(): return Model()
def fist():
    m=rocket(20); return m,60,0.62,(0,0)
def ray():
    m=I(); m.group().ell(tr(-6,0,0),5,5,5,'core'); m.group().cyl(tr(-6.2,0,-1)@rx(90),6.6,1.4,'gold')
    for a,l in((0,17),(24,13),(-24,13)): m.group().cone(tr(-6,0,1)@rz(a)@tr(5,0,0)@rz(-90),1.9 if a==0 else 1.4,0.5,l,'gem')
    return m,0,1,(0,0)
def shield(mat='navy',trim='gold',em='gem'):
    m=I(); m.group()
    m.box(tr(0,3,0),8.6,6.4,2.0,trim,r=1.6); m.limb((0,-2,0),(0,-9.4,0),8.2,1.6,trim,k=2); m.box(tr(0,0,-9),14,14,7,trim,r=0.2,op=1); m.box(tr(0,0,10.4),14,14,8.2,trim,r=0.2,op=1)
    m.group(); m.box(tr(0,3,1.2),6.8,4.8,2.0,mat,r=1.4); m.limb((0,-1.4,1.2),(0,-7.2,1.2),6.4,1.0,mat,k=2); m.box(tr(0,0,12.0),14,14,9,mat,r=0.2,op=1)
    if em: m.group().ell(tr(0,1.4,3.2),2.9,2.9,1.4,em)
    return m,-14,1.02,(0,0.6)
def dash():
    m=I()
    for i,c in enumerate(('navy','cyan','cream')):
        x=-6.5+i*6; m.group().limb((x-3,7.5,0),(x+3.2,0,0),1.9,1.9,c); m.limb((x+3.2,0,0),(x-3,-7.5,0),1.9,1.9,c)
    return m,0,1,(0,0)
def swords():
    m=I()
    for s in(-1,1):
        R=rz(s*42); m.group().box(R@tr(0,3.5,s*1.5),1.7,8.8,0.8,'steel',r=0.3,tx=0.55); m.group().box(R@tr(0,-6.0,s*1.5),4.0,1.0,1.4,'gold',r=0.4); m.group().box(R@tr(0,-9.4,s*1.5),1.1,2.8,1.1,'red',r=0.5)
    return m,0,1,(0,0)
def wrench():
    m=I(); R=rz(-42); m.group().box(R@tr(0,-3,0),1.9,8.4,1.5,'steel',r=0.8); m.ell(R@tr(0,7,0),5.0,5.0,2.2,'steel',k=1.2); m.box(R@tr(0,10.4,0),2.0,4.6,6,'steel',r=0.3,op=1); m.group().torus(R@tr(0,-9.8,0)@rx(90),2.4,1.3,'red'); return m,0,1,(0,0)
def sunny():
    m=I(); m.group().ell(tr(0,0,0),9.6,9.6,5,'gem'); 
    for y,h in((-1.4,0.5),(-4.4,0.8),(-7.6,1.1)): m.box(tr(0,y,0),14,h,9,'gem',r=0.1,op=1)
    m.group().limb((-3.2,3.4,5),(-10.5,9.5,5),1.6,0.4,'gold'); m.group().limb((3.2,3.4,5),(10.5,9.5,5),1.6,0.4,'gold'); return m,0,1,(0,0)
def magnet():
    m=I(); R=rz(-35); m.group().torus(R@tr(0,2.4,0)@rx(90),6.0,2.5,'red'); m.box(R@tr(0,-6.0,0),14,8.4,6,'red',r=0.1,op=1); 
    for s in(-1,1): m.group().cyl(R@tr(s*6,-0.8,0),2.5,3.0,'red',b=0.3); m.group().cyl(R@tr(s*6,-5.6,0),2.6,1.9,'steel',b=0.3)
    return m,0,1,(0,0)
def glass():
    m=I()
    for s in(-1,1): m.group().cyl(tr(0,s*9.4,0),6.8,1.2,'gold',b=0.4); m.group().spike(tr(0,s*8.2,0)@(rx(180) if s>0 else rx(0)),5.4,0.9,8.2,'cyan')
    m.group().spike(tr(0,-8.0,2.2),4.2,0.6,4.6,'core'); return m,0,1,(0,0)
def sat():
    m=I(); R=rz(-30); m.group().cyl(R@rx(0),3.0,4.6,'cream',b=0.8)
    for s in(-1,1): m.group().box(R@tr(s*8.4,0,0)@ry(s*16),4.6,3.0,0.5,'navy',r=0.2,pat=grooves([(0,-1.5),(0,1.5),(1,0)],0.3))
    m.group().spike(R@tr(0,-4.6,0)@rx(180),1.4,3.6,3.4,'steel'); m.group().ell(R@tr(0,-8.8,0),2.0,2.0,2.0,'core'); return m,-10,1,(0,0)
def bolt():
    m=I(); m.group()
    m.limb((3.6,9.5,0),(-3.4,0.4,0),1.0,2.5,'core',k=0.2); m.limb((-3.4,0.4,0),(3.4,1.0,0),1.8,1.8,'core',k=0.4); m.limb((3.4,1.0,0),(-2.6,-9.8,0),2.4,0.4,'core',k=0.4); return m,0,1,(0,0)
def claw():
    m=I()
    for i in range(3): x=-6+i*6; m.group().limb((x+3.6,9.5-abs(i-1)*1.4,0),(x+1.4,0,1),0.6,2.1,'claw'); m.limb((x+1.4,0,1),(x-3.4,-9.4+abs(i-1)*1.4,0),2.1,0.4,'claw',k=0.6)
    return m,0,1,(0,0)
def shots():
    m=I()
    for x,y,r in((-5,5.4,3.6),(2.4,-0.4,3.6),(-4.6,-6.2,3.6)): m.group().ell(tr(x,y,0),r,r,r,'fire'); m.group().limb((x+2,y,-2),(x+9.4,y+0.6,-2),2.9,0.4,'gem')
    return m,0,1,(0,0)
def swirl():
    m=I(); m.group().ell(tr(0,0,0),3.8,3.8,3.8,'core')
    for k in range(3):
        pr=None
        for i in range(8):
            a=k*2*np.pi/3+i*0.30; r=5.2+i*0.85; c=(r*np.cos(a),r*np.sin(a),0)
            if pr is not None: 
                if i==1: m.group()
                m.limb(pr,c,2.0-i*0.2,1.8-i*0.2,'gem',k=0.4)
            pr=c
    return m,0,1,(0,0)
def skull():
    m=I(); m.group().ell(tr(0,2.4,0),8.4,7.4,6.4,'claw'); m.box(tr(0,-5.6,1.4),4.8,3.6,3.8,'claw',r=1.2,k=2)
    for s in(-1,1): m.ell(tr(s*3.6,0.6,6.4),2.6,2.6,3.6,'dark',op=1)
    for s in(-1,1): m.group().ell(tr(s*3.6,0.4,4.0),1.6,1.6,1.2,'gem'); m.group().limb((s*6,6,-1),(s*11,10.6,-1),2.2,0.4,'red')
    for i in(-1,0,1): m.group().box(tr(i*2.6,-8.4,4.8),0.35,1.9,1.0,'dark',r=0.1)
    return m,0,0.98,(0,-0.4)
def ask():
    m=I(); m.group().torus(tr(0,4.6,0)@rx(90),4.0,1.7,'cyan'); m.box(tr(-5,1.0,0),5,4.2,5,'cyan',r=0.1,op=1); m.group().limb((0.4,0.8,0),(0,-3.4,0),1.8,1.6,'cyan'); m.group().ell(tr(0,-8.4,0),2,2,2,'cyan'); return m,0,1,(0,0)
def missiles():
    m=I()
    for k,(x,y) in enumerate(((-5.4,-3.4),(1.0,1.6),(6.2,-4.6))):
        m.group().limb((x,y-3,0),(x,y+4,0),2.0,2.0,'cream'); m.group().limb((x,y+4,0),(x,y+8.4,0),2.0,0.3,'red'); m.group().limb((x,y-4.6,-1),(x,y-8.4,-1),1.7,0.3,'fire'); m.group().box(tr(x,y-3,0),3.2,1.2,0.6,'navy',r=0.3)
    return m,0,0.98,(0,0)
def cross():
    m=I(); m.group().torus(rx(90),7.6,1.3,'red')
    for a in range(4): m.group().limb(rz(a*90)[:3,:3]@np.array([0,11,1]),rz(a*90)[:3,:3]@np.array([0,4.6,1]),1.1,1.1,'cream')
    m.group().ell(tr(0,0,1),1.9,1.9,1.9,'core'); return m,0,1,(0,0)
def back():
    m=I(); m.group(); P=[(8,-7.6),(8.6,0),(4.6,4.6),(-3,4.8)]
    for a,b in zip(P[:-1],P[1:]): m.limb((*a,0),(*b,0),2.1,2.1,'cyan',k=0.6)
    m.limb((-3,4.8,0),(-7.6,4.8,0),2.1,2.1,'cyan',k=0.3); m.limb((-8.4,4.8,0),(-3.4,9.8,0),1.9,1.9,'cyan',k=0.3); m.limb((-8.4,4.8,0),(-3.4,-0.2,0),1.9,1.9,'cyan',k=0.3); return m,0,1,(0,0)
def spadone():
    m=I(); R=rz(-40); m.group().box(R@tr(0,4.2,0),2.9,8.6,1.0,'steel',r=0.3,tx=0.72,pat=grooves([(0,0)],0.5,-0.4)); m.group().box(R@tr(0,-5.2,0.4),6.0,1.5,1.9,'gold',r=0.6); m.group().ell(R@tr(0,-5.2,2.2),1.5,1.5,1.0,'core'); m.group().box(R@tr(0,-8.8,0),1.3,3.0,1.3,'red',r=0.5); m.group().ell(R@tr(0,-12.0,0),1.8,1.6,1.8,'gold')
    return m,0,1,(0,0)
def freddo():
    m=I(); m.group().cyl(tr(0,-1.6,0),6.4,7.2,'cyan',b=1.8); m.group().cyl(tr(0,-8.6,0),6.9,1.3,'steel',b=0.4); m.group().cyl(tr(0,5.4,0),6.9,1.0,'steel',b=0.4); m.group().cyl(tr(0,8.6,0),2.5,2.2,'steel',b=0.5); m.group().limb((-3.6,10.6,0),(3.6,10.6,0),1.1,1.1,'red')
    for a in(0,60,120): m.group().limb(np.array([4.1*np.sin(np.radians(a)),-1.8+4.1*np.cos(np.radians(a)),6.6]),np.array([-4.1*np.sin(np.radians(a)),-1.8-4.1*np.cos(np.radians(a)),6.6]),0.85,0.85,'cream')
    return m,0,0.98,(0,0)
def piastre():
    m=I()
    for k,(x,y,c) in enumerate(((3.4,5.0,'navy'),(0.2,0.6,'steel'),(-3.0,-4.2,'cream'))): m.group().box(tr(x,y,k*3.0),7.6,5.0,0.9,c,r=1.0); [m.group().ell(tr(x+sx*5.6,y+sy*3.2,k*3.0+1.2),0.9,0.9,0.6,'gold') for sx in(-1,1) for sy in(-1,1)]
    m.group().box(tr(-3.0,-4.2,7.4),1.1,2.9,0.5,'red',r=0.2); m.group().box(tr(-3.0,-4.2,7.4),2.9,1.1,0.5,'red',r=0.2); return m,0,0.96,(0,0)
def caricatore():
    m=I(); m.group().box(tr(0,-4.4,0),9.2,5.4,4,'navy',r=1.0,pat=grooves([(0,-4.6),(0,4.6)],0.5,-0.3)); m.group().box(tr(0,-4.4,3.6),3.0,2.4,1.0,'gold',r=0.5)
    for x in(-6.2,-2.1,2.1,6.2): m.group().cyl(tr(x,3.0,0),1.75,3.4,'gold',b=0.3); m.group().limb((x,6.0,0),(x,9.8,0),1.75,0.4,'red')
    return m,0,0.98,(0,0)
def harpoon():
    m=I(); R=rz(-45); m.group().cyl(R@tr(0,-5.4,0),1.5,5.6,'steel',b=0.4); m.group().spike(R@tr(0,0.6,0),3.6,0.2,11.5,'cream'); [m.group().limb((R@np.array([s*2.4,2.6,0,1]))[:3],(R@np.array([s*6.6,-3.4,0,1]))[:3],1.5,0.4,'steel') for s in(-1,1)]; m.group().cyl(R@tr(0,-0.6,0),2.5,1.4,'red',b=0.4); m.group().torus(R@tr(0,-12.4,0)@rx(90),2.0,0.9,'gold'); return m,0,1,(0,0)
def flamer():
    m=I(); m.group().ell(tr(0,-4.6,0),7.4,6.4,4,'red'); m.limb((0.6,-2.0,0),(-1.4,11.4,0),6.0,0.3,'red',k=1.2); m.limb((4.6,-3.0,0),(8.2,5.4,0),3.0,0.2,'red',k=0.6); m.limb((-4.6,-3.0,0),(-8.4,3.4,0),2.8,0.2,'red',k=0.6)
    m.group().ell(tr(0,-5.4,3),4.9,4.4,3,'fire'); m.limb((0,-4.0,3),(-0.6,5.4,3),4.0,0.2,'fire',k=1); m.group().ell(tr(0,-6.4,6),2.6,2.6,2,'cream'); m.limb((0,-6.0,6),(0,-0.6,6),2.0,0.2,'cream',k=0.6); return m,0,0.98,(0,0)
def drill():
    from kit import spiral
    m=I(); R=rz(-45); m.group().spike(R@tr(0,-3.4,0),6.6,0.3,15.5,'steel',pat=spiral(4.4,1.0)); m.group().cyl(R@tr(0,-4.4,0),7.4,1.3,'gold',b=0.4); m.group().cyl(R@tr(0,-8.0,0),5.4,2.4,'red',b=0.8); return m,0,1,(-0.6,-0.6)
def frost():
    m=I()
    for a in range(0,180,60):
        u=np.array([np.sin(np.radians(a)),np.cos(np.radians(a)),0]); m.group().limb(u*10.2,-u*10.2,1.25,1.25,'cyan')
        for s in(-1,1):
            for t in(-1,1): w=np.array([np.sin(np.radians(a+t*42)),np.cos(np.radians(a+t*42)),0]); m.group().limb(u*s*5.6,u*s*5.6+w*s*3.8,1.0,0.8,'cyan')
    m.group().ell(tr(0,0,2),2.6,2.6,1.6,'cream'); return m,0,0.98,(0,0)
SET=[('maglio_perforante',fist),('attacco_combinato',ray),('difesa_totale',lambda:shield('cream','navy','gem')),('colpo_finale',sunny),('aggancio_magnetico',magnet),('salto_temporale',glass),('arma_a_chiamata',spadone),
 ('scudo',shield),('evasione',dash),('affondo',swords),('ripara',wrench),('energia',bolt),('carica',claw),('raffica',shots),('guardia',lambda:shield('shadow','claw',None)),('accumulo',swirl),('devastante',skull),('ignoto',ask),('sbarramento',missiles),('concentra_fuoco',cross),('ritirata',back),('refrigerante',freddo),('piastre',piastre),('caricatore',caricatore),('arpione',harpoon),('lanciafiamme',flamer),('trivella',drill),('raggio_gelante',frost)]
if __name__=='__main__':
    import json; S=24; s=Image.new('RGBA',(S*len(SET),S))
    for i,(n,f) in enumerate(SET):
        m,v,z,o=f(); s.paste(Image.fromarray(render(m,M,S,S,(12+o[0],12-o[1]),v,zoom=z*0.94,pitch=0,rim=0.7)),(i*S,0))
    s.resize((s.width*2,S*2),0).save('out/icone_scontro.png'); json.dump([n for n,_ in SET],open('out/icone.json','w'))
    b=Image.new('RGBA',s.size,(26,51,71,255)); b.alpha_composite(s); b.resize((b.width*4,b.height*4),0).save('/tmp/ic.png')
