"""varianti.py - Due livree in più per ogni mostro: si sostituiscono i colori della pelle (e di
qualche dettaglio), i disegni restano gli stessi. Il gioco lo fa con uno shader."""
import numpy as np, bestie, kaiju
def lin(c): c=np.asarray(c,float)/255; return np.where(c<=0.04045,c/12.92,((c+0.055)/1.055)**2.4)
def srgb(l): l=np.clip(l,0,1); return np.clip(np.round(255*np.where(l<=0.0031308,l*12.92,1.055*l**(1/2.4)-0.055)),0,255).astype(int)
M1=np.array([[.4122214708,.5363325363,.0514459929],[.2119034982,.6806995451,.1073969566],[.0883024619,.2817188376,.6299787005]]); M2=np.array([[.2104542553,.7936177850,-.0040720468],[1.9779984951,-2.4285922050,.4505937099],[.0259040371,.7827717662,-.8086757660]])
def lch(c): L,a,b=M2@np.cbrt(M1@lin(c)); return L,np.hypot(a,b),np.degrees(np.arctan2(b,a))
def rgb(L,C,h):
    for _ in range(12):
        v=np.linalg.inv(M1)@((np.linalg.inv(M2)@np.array([L,C*np.cos(np.radians(h)),C*np.sin(np.radians(h))]))**3)
        if v.min()>-0.004 and v.max()<1.004: break
        C*=0.9
    return srgb(v)
# (materiali, tinta in gradi, croma minima, croma ×, luce ×); la tinta può essere una rotazione ('+30')
S=('skin','skin2')
T=dict(
 rocciodonte=([(S+('plate',),45,.055,1,1.0)],[(S+('plate',),285,.035,1,.82),(('spine',),20,.12,1,.95)]),
 gelartiglio=([(S+('belly',),'+70',.05,1.1,.86),(('ice',),320,.14,1,1.0)],[(S,60,.02,.4,.62),(('ice',),200,.10,1,1)]),
 muskorr=([(S,50,.075,1,.95),(('moss','pine'),'-55',.1,1.1,1)],[(S+('belly',),250,.03,.6,1.18),(('moss','pine'),200,.05,.7,1.1)]),
 karapax=([(S+('spine',),240,.12,.9,1.0)],[(S,315,.10,.8,.84),(('belly',),90,.05,1,.95)]),
 squalarion=([(S,20,.10,1.1,.94)],[(S,130,.05,.8,.80)]),
 idrakon=([(S,25,.13,1.2,.95),(('spine',),95,.13,1,1.05)],[(S,295,.12,1.1,.90),(('spine',),190,.10,1,1.05)]),
 talpadon=([(S[:1],265,.035,.6,.9),(('crystal',),200,.12,1,1)],[(S[:1],90,.03,.5,1.25),(('crystal',),330,.17,1,.95)]),
 centurix=([(S,150,.08,1.1,.95),(('spine','belly'),20,.14,1,.92)],[(S,275,.09,1,.9),(('spine','belly'),195,.09,.9,1.0)]),
 micelion=([(('spine',),28,.17,1.1,.98),(('cap2',),90,.05,.6,1.08)],[(('spine',),245,.12,1.0,.95),(('cap2',),110,.15,1.1,1.05)]),
 cristallon=([(('crystal','fire'),150,.17,1,1.02),(S,40,.02,1,1)],[(('crystal','fire'),60,.16,1,1.02),(S,250,.045,1,.92)]),
 cometar=([(S,350,.12,1,.95),(('spine','star2'),85,.13,1,1.05)],[(S,165,.08,.9,.86),(('spine','star2'),330,.14,1,.98)]),
 nebulon=([(S+('spine',),150,.14,1,1.02)],[(S+('spine',),235,.13,1,.98)]),
 scorpiakon=([(S,300,.05,.5,.62),(('spine',),'+0',.05,1,1)],[(S,170,.07,.7,.86),(('spine',),60,.13,1,1.1)]),
 dunaraptor=([(S,150,.07,.8,.86),(('spine',),40,.17,1,1.02)],[(S,300,.03,.4,.82),(('spine',),95,.15,1,1.1)]),
 kaktoro=([(S+('belly',),200,.07,.8,.96),(('spine','petal'),95,.15,1,1.1)],[(S+('belly',),70,.09,.8,.88),(('spine','petal'),320,.15,1,1.0)]),
 divoratori=([(('skin','belly','spine'),45,.12,1.1,.96)],[(('skin','belly','spine'),195,.08,1,.92)]),
 spettri=([(('skin',),200,.09,.8,1.0),(('skin2','spine'),330,.13,1,1)],[(('skin',),110,.09,.8,1.02),(('skin2','spine'),160,.09,1,.92)]),
 sciame=([(('skin','spine'),25,.17,1.1,.92)],[(('skin','spine'),165,.13,1,.98)]),
 vampiri=([(S,150,.05,.7,.92),(('wing',),130,.11,.8,.9)],[(S,20,.05,.6,.95),(('wing',),285,.13,.9,.92)]),
 viaggiatori=([(S,0,.12,1,.95),(('iris',),95,.15,1,1.05)],[(S,170,.08,1,.92),(('iris',),320,.15,1,1)]),
 ferrofagi=([(('skin',),240,.09,.9,.95),(('skin2',),240,.03,.6,.95)],[(('skin',),95,.12,1,1.08),(('skin2',),280,.02,.5,.75)]),
)
def shift(col,h,cmin,cx,lx):
    L,C,H=lch(col); h2=H+float(h) if isinstance(h,str) else h; k=np.sin(np.pi*np.clip(L,0.05,0.98))**0.5; return rgb(min(L*lx,0.99),max(C*cx,cmin*k),h2)
def table(kind):
    out=[]
    for spec in T.get(kind,()):
        a,b=[],[]
        for mats,h,cm,cx,lx in spec:
            for m in mats:
                for c in bestie.PAL[kind][m].ramp:
                    f='#%02x%02x%02x'%tuple(int(v) for v in c)
                    if f not in a: a.append(f); b.append('#%02x%02x%02x'%tuple(int(v) for v in shift(c,h,cm,cx,lx)))
        out.append(dict(da=a,a=b))
    return out
def generale(kind):
    """la livrea dei Generali (Atto III), uguale per tutti: corazza cremisi scuro e dettagli d'oro"""
    pelle,oro=[],[]
    for spec in T[kind]:
        pelle+=[m for m in spec[0][0] if m not in pelle]
        for altri in spec[1:]: oro+=[m for m in altri[0] if m not in oro]
    pelle=[m for m in pelle if m not in oro]; a,b=[],[]
    for mats,h,cm,cx,lx in((oro,84,.14,1.1,1.06),(pelle,14,.10,.9,.60)):
        for m in mats:
            for c in bestie.PAL[kind][m].ramp:
                f='#%02x%02x%02x'%tuple(int(v) for v in c)
                if f not in a: a.append(f); b.append('#%02x%02x%02x'%tuple(int(v) for v in shift(c,h,cm,cx,lx)))
    return dict(da=a,a=b)
COMUNI=('rocciodonte','gelartiglio','muskorr','karapax','squalarion','idrakon','talpadon','centurix','micelion','cristallon','cometar','nebulon','scorpiakon','dunaraptor','kaktoro')
