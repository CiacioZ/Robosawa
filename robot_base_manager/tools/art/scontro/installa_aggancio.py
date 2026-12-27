"""installa_aggancio.py - Porta nel gioco i disegni dell'Aggancio (sezione combat.docking di art.json)."""
import json,os
from installa import put,D,o
J=json.load(open(D+'art.json')); os.makedirs(D+'combat/aggancio',exist_ok=True); P=json.load(open(o+'aggancio.json')); L=json.load(open(o+'luoghi.json'))
for k in list(P)+list(L): put(o+f'agg/{k}.png',D+f'combat/aggancio/{k}.png')
J['combat']['docking']=dict(pixel_height=215,pezzi=P,luoghi=L); json.dump(J,open(D+'art.json','w'),ensure_ascii=False,indent=1)
print('Aggancio installato')
