"""posti.py - Dove stanno le persone in ogni stanza: x e riga dei piedi in pixel, da che parte guardano, posa.
letti = la testa sul cuscino; passeggio = da x a x, sulla riga r, quando non hanno niente da fare."""
def P(*l): return [dict(x=a[0],y=a[1],face=a[2],pose=a[3],**({'seat':True} if len(a)>4 else {})) for a in l]
POSTI=dict(
 CANTIERE=dict(spots=P((78,101,1,'martello'),(147,101,-1,'chiave'),(20,100,1,'pc'),(188,101,-1,'chiave'),(206,49,1,'pc'),(34,49,-1,'cartella'),(62,101,1,'cartella')),walk=[10,213,101]),
 MENSA=dict(spots=P(*[(x,46,f,'mangia',1) for x,f in((78,-1),(104,1),(65,1),(117,-1),(91,1),(130,-1),(52,1),(143,-1))],*[(x,48,f,'vassoio') for x,f in((24,-1),(12,1),(38,1),(158,-1))]),walk=[10,157,49]),
 MAGAZZINO=dict(spots=P((40,48,-1,'cartella'),(78,48,1,'chiave'),(16,48,1,'cartella')),walk=[10,101,49]),
 ARMERIA=dict(spots=P((104,47,-1,'martello'),(122,47,1,'chiave'),(30,48,-1,'cartella'),(62,48,1,'pc'),(146,48,-1,'chiave')),walk=[10,157,48]),
 HANGAR_SUPPORTO=dict(spots=P((67,47,1,'pc'),(80,48,1,'cartella'),(98,48,-1,'cartella'),(60,48,-1,'chiave'),(90,48,1,'chiave')),walk=[58,106,48]),
 HANGAR_NAVICELLA=dict(spots=P((74,47,1,'pc'),(60,48,-1,'chiave'),(98,48,1,'cartella'),(84,48,1,'chiave'),(106,48,-1,'cartella')),walk=[58,102,48]),
 ADDESTRAMENTO=dict(spots=P((29,47,1,'pc'),(78,48,1,'mira'),(122,47,1,'chiave'),(134,48,-1,'cartella'),(143,48,1,'guardia'),(56,48,1,'cartella'),(100,48,-1,'cartella'))),
 GUARDIOLA=dict(spots=P((42,47,-1,'pc'),(66,47,1,'pc'),(12,48,1,'chiave'),(84,48,-1,'guardia'),(54,48,1,'cartella'),(26,48,1,'guardia')),walk=[10,101,48]),
 GENERATORE=dict(spots=P((35,47,-1,'pc'),(52,47,1,'chiave'),(101,48,-1,'martello'))),
 LABORATORIO=dict(spots=P((70,47,-1,'ampolla'),(137,47,1,'pc'),(98,47,1,'cartella'),(24,48,1,'pc'),(116,48,-1,'ampolla'))),
 HANGAR=dict(spots=P((17,101,1,'chiave'),(103,49,-1,'chiave'),(17,49,1,'pc'),(103,101,-1,'chiave'),(34,150,1,'martello'),(82,151,-1,'cartella')),walk=[10,102,151]),
 ALLOGGI=dict(spots=P((34,47,1,'attesa'),(20,48,1,'attesa')),beds=[dict(x=53,y=37),dict(x=89,y=37),dict(x=53,y=21),dict(x=89,y=21)]),
 OFFICINA=dict(spots=P((30,47,1,'martello'),(84,47,1,'chiave'),(128,47,1,'pc'),(60,48,-1,'chiave'))),
 BAR=dict(spots=P((18,47,1,'rilassa',1),(58,47,-1,'rilassa',1),(38,47,1,'rilassa',1),(78,48,1,'brinda'),(101,48,-1,'brinda'),(9,48,1,'brinda'))),
 INFERMERIA=dict(spots=P((30,48,1,'cartella'),(68,48,1,'ampolla'),(100,48,-1,'cartella')),beds=[dict(x=44,y=37),dict(x=82,y=37)]),
 ACCUMULATORE=dict(spots=P((28,48,1,'chiave'),(9,48,1,'cartella'),(46,48,-1,'chiave'))),
 DEPOSITO_SCORIE=dict(spots=P((50,47,-1,'chiave'),(70,48,1,'cartella'),(26,48,1,'chiave'))),
 SERRA=dict(spots=P((60,47,-1,'ampolla'),(118,47,1,'ampolla'),(30,48,1,'cartella'),(154,48,-1,'chiave'))),
 STABILIZZATORE=dict(spots=P((9,48,1,'pc'),(47,48,-1,'cartella'))),
 BIBLIOTECA=dict(spots=P((40,47,1,'cartella'),(74,47,-1,'cartella'),(90,48,1,'cartella'),(20,48,1,'cartella'))),
 SALA_GIOCHI=dict(spots=P((14,47,1,'pc'),(50,47,1,'pc'),(94,47,1,'pc'),(130,47,1,'pc'),(68,48,-1,'brinda'))),
 GIARDINO_ZEN=dict(spots=P((52,48,1,'medita'),(112,48,-1,'medita'),(84,48,1,'medita'),(196,48,-1,'medita'),(14,48,1,'medita'),(212,48,-1,'medita'))),
 RADAR=dict(spots=P((36,47,1,'pc'),(88,47,1,'pc'),(60,48,-1,'cartella'))),
 FONDERIA=dict(spots=P((62,47,1,'martello'),(110,47,1,'chiave'),(30,48,1,'martello'),(90,48,-1,'chiave'))))
