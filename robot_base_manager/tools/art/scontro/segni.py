"""segni.py - Segnali appesi nelle stanze (15×15) e fumetti del personale (15×17)."""
import numpy as np
from PIL import Image
from backdrop import hx
COL={'w':'#fff6e0','r':'#ff5a40','R':'#a82818','y':'#ffd24a','o':'#ff9a30','b':'#6cc8ff','B':'#2a78c8','g':'#8cf06a','G':'#3c9440','v':'#c890ff','V':'#7440b8','k':'#141a24','s':'#9aaabb','S':'#5a6a7c','p':'#ff7ab0'}
SEGNI=dict(
spento=["....r....",".rr.r.rr.","rr..r..rr","r...r...r","r...r...r","r.......r","rr.....rr",".rr...rr.","...rrr..."],
fusibile=["s.......s","ss.....ss","sssyyysss","ss.y.o.ss","s...o...s","ss.o.y.ss","sssyyysss","ss.....ss","s.......s"],
senza_cavo=[".......yy","......y.y",".r..ryy..","..rr.....","..rr.....",".r..r....",".yy......","y.y......","yy......."],
buio=["....yy...","...yy....","..yyr..r.",".yyyrrr..","...yrr...","..yyrrr..","..yr..r..",".yy......",".y......."],
batteria=["...ss....",".ssssss..",".s....s..",".sgggggs."[:9],".s....s..",".sggggs..",".s....s..",".sggggs..",".ssssss.."],
polo_n=["rrrrrrrrr","rwwrrrwwr","rwwwrrwwr","rwwwwrwwr","rwwrwwwwr","rwwrrwwwr","rwwrrrwwr","rwwrrrwwr","rrrrrrrrr"],
polo_s=["BBBBBBBBB","BBwwwwwBB","BwwBBBwwB","BwwBBBBBB","BBwwwwwBB","BBBBBBwwB","BwwBBBwwB","BBwwwwwBB","BBBBBBBBB"],
interferenza=["v.......v",".v..v..v.","....v....","v..vvv..v",".vvvwvvv.","v..vvv..v","....v....",".v..v..v.","v.......v"],
parassiti=[".g..g..g.","..g.g.g..","..GgggG..","g.ggggg.g",".gGgGgGg.","..ggggg..","g.GgggG.g",".g.ggg.g.","g...g...g"],
acqua=["....b....","....b....","...bbb...","..bbbbb..","..bwbbb..",".bbwbbbb.",".bbbwbbb.","..bbbbB..","...bBB..."],
aria=["..www....",".....w...","wwwwww...","..........","wwwwwwww.","........w","...ww..w.",".....ww..","wwwww...."],
fame=["w.w..w...","w.w..ww..","w.w..www.","www..www.",".w...www.",".w...ww..",".w...w...",".w...w...",".w...w..."],
senza_personale=["...sss..r","..sssssr.","..ssssr..","...ssr...","....rs...","..srsss..",".rrsssss.",".rssssss.","r.ssssss."],
danno=["...oo....","...oo....","..o..o...","..o..o...",".o.oo.o..",".o.oo.o..","o..oo..o.","o......o.","oooooooo."],
fuori_turno=["...bbb...","..bbb..w.",".bbb.....",".bbb...w.",".bbb.w...",".bbbb....",".bbbbb..b","..bbbbbb.","...bbbb.."],
pozzo=["....w....","...www...","..wwwww..","....w...r","r...w..r.",".r..w.r..","..r...r..",".r.r.r.r.","r...r...r"])
FUM=dict(
z=["bbbbbbb..",".....bb..","....bb...","...bb....","..bb.....",".bb......","bbbbbbb..",".........","........."],
cuore=[".pp...pp.","prrp.prrp","prrrprrrp","prrrrrrrp",".prrrrrp.","..prrrp..","...prp...","....p....","........."],
nota=["...VVVVV.","...VVVVV.","...V...V.","...V...V.","...V...V.",".VVV.VVV.","VVVV.VVV.",".VV..VV..","........."],
puntini=[".........",".........",".........",".SS.SS.SS",".SS.SS.SS",".........",".........",".........","........."],
spirale=["..VVVVV..",".V.....V.","V..VVV..V","V.V...V.V","V.V.V.V.V","V.V..VV.V","V..V....V",".V......V","..VVVVVV."],
attenzione=["...RRR...","...RRR...","...RRR...","...RRR...","....R....",".........","...RRR...","...RRR...","........."])
def bitmap(a,rows,x0,y0,scale=1):
    for j,r in enumerate(rows):
        for i,c in enumerate(r[:9]):
            if c!='.': a[y0+j,x0+i]=[*hx(COL[c]),255]
def segno(n):
    a=np.zeros((15,15,4)); Y,X=np.mgrid[0:15,0:15]; m=(np.abs(X-7)<=7)&(np.abs(Y-7)<=7)&~((np.abs(X-7)==7)&(np.abs(Y-7)==7))
    a[m]=[*hx('#0c1420'),255]; k=(np.abs(X-7)<=6)&(np.abs(Y-7)<=6); a[k]=[*hx('#26344a'),255]; a[k&(Y==1)]=[*hx('#4a6080'),255]; k2=(np.abs(X-7)<=6)&(Y==13); a[k2]=[*hx('#182236'),255]; bitmap(a,SEGNI[n],3,3); return a.astype(np.uint8)
def fumetto(n):
    a=np.zeros((17,15,4)); Y,X=np.mgrid[0:17,0:15]; m=(np.abs(X-7)<=7)&(np.abs(Y-6)<=6)&~((np.abs(X-7)==7)&(np.abs(Y-6)==6)); a[m]=[*hx('#141a24'),255]; k=(np.abs(X-7)<=6)&(np.abs(Y-6)<=5); a[k]=[*hx('#fffaf0'),255]; a[k&(Y==11)]=[*hx('#d8ccb8'),255]
    for y,x0,x1 in((12,3,7),(13,3,6),(14,3,5),(15,3,4)): a[y,x0:x1+1]=[*hx('#141a24'),255]; (y<15) and a.__setitem__((y,slice(x0+1,x1)),[*hx('#fffaf0'),255])
    bitmap(a,FUM[n],3,2); return a.astype(np.uint8)
if __name__=='__main__':
    o=Image.new('RGBA',(17*len(SEGNI),40),(20,24,34,255))
    for i,n in enumerate(SEGNI): o.alpha_composite(Image.fromarray(segno(n)),(i*17,2))
    for i,n in enumerate(FUM): o.alpha_composite(Image.fromarray(fumetto(n)),(i*17,20))
    o.resize((o.width*4,o.height*4),0).save('/tmp/se.png')
