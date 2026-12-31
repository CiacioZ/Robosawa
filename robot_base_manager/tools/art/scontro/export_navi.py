"""export_navi.py - I fogli delle navicelle e della nave madre (vedi navi.py)."""
import json,varianti,nuove,colossi as colossi_mostri,numpy as np; from navi import *; from PIL import Image
def sheet(rows,name): a=np.concatenate([np.concatenate(r,1) for r in rows],0); Image.fromarray(a).save('out/'+name+'.png'); return rows[0][0].shape[1],rows[0][0].shape[0]
N=8; T=[2*np.pi*i/N for i in range(N)]
sheet([[render(f(a),ALIEN,*SZ,AN,zoom=AZ[k],**SHIP,**VIEWA) for a in T] for k,f in ALIENS.items()],'navi_aliene')
sheet([[render(terran(i,a),TEAM[i],*SZ,AN,zoom=0.94,**SHIP,**VIEWT) for a in T]+[render(terran(i,0,True),TEAM[i],*SZ,AN,zoom=0.94,**SHIP,**VIEWT)] for i in range(5)],'navi_terrestri')
PICCOLA=(44,40); sheet([[render(regione(a),REGIONI[k],*PICCOLA,(22,19),zoom=0.72,**SHIP,**VIEWT) for a in T]+[render(regione(0,True),REGIONI[k],*PICCOLA,(22,19),zoom=0.72,**SHIP,**VIEWT)] for k in REGIONI],'navi_regioni')
sheet([[render(colossi(a),ALIEN,132,84,(66,40),zoom=0.98,**SHIP,**VIEWA) for a in T]],'nave_colosso')
sheet([[render(cannone(a),ALIEN,26,30,(13,12),zoom=0.92,**SHIP,**VIEWA) for a in T[::2]]+[render(cannone(0,True),ALIEN,26,30,(13,12),zoom=0.92,**SHIP,**VIEWA)]],'nave_cannoni')
MINI=(26,22); sheet([[render(f(a),ALIEN,*MINI,(13,11),zoom=AZ[k]*0.42,rim=0.7,ss=5,**VIEWA) for a in(0.4,2.4)] for k,f in ALIENS.items()],'nemici_mini')
M=render(mothership(),ALIEN,440,210,(220,84),rim=0.45,ss=3,zoom=1.26,view=0,pitch=-46,sun=(0.72,-0.55,0.10),key=KEY); Image.fromarray(M).save('out/nave_madre.png')
L=M.copy(); g={int(c[1:],16) for c in GLOW}; k=(M[...,0].astype(int)<<16)|(M[...,1].astype(int)<<8)|M[...,2]; L[~np.isin(k,list(g))]=0; Image.fromarray(L).save('out/nave_madre_luci.png')       # le luci a parte: brillano anche nella foschia
json.dump(dict(capsula=[220,132],aliene=list(ALIENS),mini=MINI,nave=SZ,regioni=list(REGIONI),piccola=PICCOLA,tinte={k:[dye(k,c) for c in(range(3) if k in varianti.T else range(1))] for k in list(bestie.MODELS)+list(nuove.MODELS)+list(colossi_mostri.MODELS)+['invasori','robot_nero']}),open('out/navi.json','w')); print('fatto')
