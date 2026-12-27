"""capsule.py - Le capsule e la mina della Sortita pilotata: due strisce per assets/art/combat/sortita.
Uso: python3 capsule.py <cartella di uscita>. Le capsule stanno in quest'ordine: potenza, scudo, riparo, missili, rottame."""
import sys, math, numpy as np
from PIL import Image
from icone import Ic, NUM, ingranaggio, stella
def base(i,c): i.o(c,8,8,6.6,6.6,1.0,0.9); i.o('I',8,8,4.9,o=0)
def potenza(i): base(i,'Y'); i.p('Y',"8,3.8 11.6,8.0 9.4,8.0 9.4,11.8 6.6,11.8 6.6,8.0 4.4,8.0",0)
def scudo(i): base(i,'B'); i.p('B',"4.6,4.8 8,3.8 11.4,4.8 11.2,8.6~ 8,12.2~ 4.8,8.6~",0,0.8); i.l('w',"6.2,5.8 6.2,8",0.9)
def riparo(i): base(i,'G'); i.r('w',6.9,4.2,9.1,11.8,0); i.r('w',4.2,6.9,11.8,9.1,0)
def missili(i): base(i,'R'); i.p('w',"8,3.4 9.8,6.2~ 9.8,10.4 6.2,10.4 6.2,6.2~",0); i.p('R',"8,3.4 9.6,6.0~ 6.4,6.0~",0); i.p('R',"6.2,8.6 4.6,11.8 6.6,10.6",0); i.p('R',"9.8,8.6 11.4,11.8 9.4,10.6",0)
def rottame(i): ingranaggio(i,'S'); i.p('O',"10.4,9.6 14.4,11.0 12.4,14.4 9.2,13.4",0.8)
def mina(k):
    i=Ic(16); a=k*math.pi/16
    i.p('K',stella(8,7.4,4.0,8,8,math.degrees(a)),0.8); i.o('D',8,8,4.6,4.6,1.0,0.8); i.o('R' if k%2 else 'Y',8,8,2.0,2.0,0); return i.fine()
def striscia(fs,dove):
    o=Image.new('RGBA',(16*len(fs),16)); [o.alpha_composite(Image.fromarray(f),(q*16,0)) for q,f in enumerate(fs)]; o.save(dove); print(dove,o.size)
if __name__=='__main__':
    d=sys.argv[1]; fs=[]
    for f in(potenza,scudo,riparo,missili,rottame): i=Ic(16); f(i); fs.append(i.fine())
    striscia(fs,d+'/capsule.png'); striscia([mina(k) for k in range(4)],d+'/mina.png')
