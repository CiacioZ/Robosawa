"""installa_navi.py - Porta nel gioco i disegni della Sortita (sezione combat.sortie di art.json)."""
import json,os
from installa import put,D,o
J=json.load(open(D+'art.json')); os.makedirs(D+'combat/sortita',exist_ok=True); N=json.load(open(o+'navi.json')); E=json.load(open(o+'effetti_sortita.json'))
def cp(n): put(o+n+'.png',D+f'combat/sortita/{n}.png'); return f'combat/sortita/{n}.png'
for k in E: cp(k)
S=dict(pixel_height=270,navicelle=dict(image=cp('navi_terrestri'),size=N['nave'],frames=8,note='righe: una navicella per posto; colonne: 8 fotogrammi di volo, poi il relitto'),
 aliene=dict(image=cp('navi_aliene'),size=N['nave'],frames=8,rows=N['aliene'],note='una riga per famiglia o nemesi; i colori li cambia lo shader con le tinte del Boss in arrivo'),
 colosso=dict(image=cp('nave_colosso'),size=[132,84],anchor=[66,40],frames=8,note='la nave dei Colossi, grande: i cannoni sono disegnati a parte, nei punti di SortieGame.GUNS'),
 cannoni=dict(image=cp('nave_cannoni'),size=[26,30],anchor=[13,12],frames=4,note='quattro fotogrammi interi, poi il cannone distrutto'),
 regioni=dict(image=cp('navi_regioni'),size=N['piccola'],frames=8,rows=N['regioni'],note='le navi mandate dalle regioni nell assalto finale; colonne come le navicelle'),
 nemici=dict(image=cp('nemici_mini'),size=N['mini'],frames=2,rows=N['aliene'],note='le stesse, piccole: segni sulla mappa del mondo'),
 nave_madre=dict(image=cp('nave_madre'),luci=cp('nave_madre_luci'),size=[440,210],capsula=N['capsula']),
 tinte=N['tinte'],effetti=E,sfondo={k:cp(k) for k in('spazio','stelle_a','stelle_b','stelle_c','luna','terra')})
V=J['combat'].get('sortie',{}); S['effetti']={**V.get('effetti',{}),**E}; J['combat']['sortie']={**V,**S};      # quello che scrivono gli altri programmi resta
put(o+'icone_scontro.png',D+'combat/icone_scontro.png'); J['combat']['boss']['icone']['names']=json.load(open(o+'icone.json'))
json.dump(J,open(D+'art.json','w'),ensure_ascii=False,indent=1)
print('Sortita installata')
