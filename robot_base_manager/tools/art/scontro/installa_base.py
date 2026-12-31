"""installa_base.py - Porta nel gioco i disegni della base (sezioni sprite, icons, signs, rooms e terrain di art.json)."""
import json,os
from PIL import Image
from installa import put,D
from terreno import BIO,SUPH
O='out/base/'; B=json.load(open('out/base.json')); J=json.load(open(D+'art.json')); N=['MONTAGNA','SOTTOMARINO','GEOFRONT','STAZIONE_SPAZIALE','FORTEZZA_ITINERANTE']
for d in('stanze','personale','terreno'): os.makedirs(D+'base/'+d,exist_ok=True)
for d in('stanze','personale'):
    for f in sorted(os.listdir(O+d)): put(O+d+'/'+f,D+f'base/{d}/{f}')
put(O+'segnali.png',D+'base/segnali.png'); T=dict(surface_height=SUPH,biomes={})
def pezzo(n,**k): put(O+n+'.png',D+f'base/terreno/{n}.png'); i=Image.open(O+n+'.png'); f=k.get('frames',1); return dict(image=f'base/terreno/{n}.png',size=[i.width//f,i.height],**k)
for n,b in zip(N,BIO): T['biomes'][n]={k:pezzo(f'{p}_{b}',**o)  for k,p,o in(('ground','sotto',{}),('surface','sopra',{}),('dug','scavo',dict(frames=4)))}
T.update(corridor=pezzo('corridoio'),door=pezzo('porta',frames=3,anchor=[10,37]),ladder=pezzo('scala'),hatch=pezzo('botola',anchor=[12,5]),lift_door=pezzo('ascensore_porta',anchor=[12,36]),lift_shaft=pezzo('ascensore_pozzo'),lift_cabin=pezzo('ascensore_cabina',anchor=[9,28]),cracks=pezzo('crepe',frames=2),flood=pezzo('allagata',frames=8),pests=pezzo('parassiti',frames=4),breach=pezzo('squarcio'))
T['biomes']['SOTTOMARINO']['ground']['deep']=22      # più in basso continua solo la roccia del fondale
stanze={**J.get('rooms',{}),**B['rooms']}; B['rooms']={k:stanze[k] for k in sorted(stanze)}; J['cell']=[56,52]      # il Cantiere lo mette cantiere.py
for k in('sprite','icons','signs','rooms'): J[k]=B[k]
J['terrain']=T
ordine=['cell','terrain','rooms','signs','sprite','icons']; J={**{k:J[k] for k in ordine},**{k:v for k,v in J.items() if k not in ordine}}
json.dump(J,open(D+'art.json','w'),ensure_ascii=False,indent=1); print('Base installata',os.path.getsize(D+'art.json'))
