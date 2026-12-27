# Disegni di Robosawa (bozza in pixel art)

Queste immagini sono una **bozza**: il gioco le legge da qui seguendo `art.json`, quindi
si possono ridisegnare (a mano, con Aseprite, con un generatore…) **senza toccare il codice**,
rispettando misure e ordine descritti sotto. La bozza si rigenera con
`python3 tools/art/pixel_draft.py` (serve Pillow).

Unità: **pixel d'arte**. Allo zoom 100% un pixel d'arte è grande 2 punti (4 pixel su Retina);
lo zoom della mappa va a scatti (50–150%) perché i pixel restino netti.

## Stanze — `rooms/<tipo>.png`
* Una casella della mappa = `cell` = **28 × 26** pixel. Una stanza larga 2 caselle e alta 1
  è 56 × 26; l'Hangar (2 × 3) è 56 × 78.
* L'immagine è una **striscia di fotogrammi** affiancati (`frames`), riprodotti a `fps`
  quando la stanza è accesa e alimentata; spenta mostra solo il primo, scurito.
* Il disegno occupa tutta la stanza: parete, arredi e pavimento (le ultime 3 righe).
  Il gioco ci aggiunge sopra bordo, scritte, barra degli HP, porte e persone.
* `overlay` (facoltativo): immagine disegnata sopra la stanza (il Robot nell'Hangar).
* `floor`: riga su cui poggiano i piedi di chi sta in piedi.
* `spots`: posti per le persone, nell'ordine in cui si riempiono (prima gli addetti).
  `x` = colonna dei piedi, `face` = 1 guarda a destra / −1 a sinistra, `pose` = cosa fa chi
  usa quel posto (per esempio `chiave` nel Generatore, `rilassa` al Bar), `y` = riga dei piedi
  se diversa da `floor` (passerelle dell'Hangar; con `seat` vale solo per la posa del posto,
  come gli sgabelli del Bar). Chi non trova posto è contato in un «+N».
* `beds` (Alloggi, Infermeria): dove si sdraia chi dorme o si cura.

## Personale — `staff/`
Ogni figura è fatta di **tre strati** con gli stessi fotogrammi, sovrapposti in quest'ordine:
1. `skin.png` — la pelle, in bianco e grigio: il gioco la **colora** col tono di pelle della persona;
2. `body.png` — divisa, pantaloni, scarpe, occhi e attrezzi, già colorati: **una riga per ruolo**
   (ordine in `roles`);
3. `hair.png` — i capelli in bianco e grigio (colorati col colore dei capelli) **più il contorno
   scuro di tutta la figura**: una riga per pettinatura (`hair_styles`).

* Ogni fotogramma è un riquadro **24 × 24**; `anchor` (12, 22) è il punto che va sulla posizione
  della persona (i piedi; per chi è sdraiato, il centro del letto).
* Colonne: per ogni posa in `poses`, `frames` fotogrammi di fila (2 = 26 colonne).
  Le figure guardano a destra; il gioco le specchia.
* `icon_offset`: dove va il fumetto rispetto all'`anchor`, per posa.
* `icons.png`: fumetti 9 × 9 nell'ordine di `icons.names`
  (z = dorme, cuore = si cura, nota = si rilassa, puntini = sotto shock, spirale = follia).

Pose: `attesa` (aspetta o fa la guardia), `chiave`, `pc`, `martello`, `ampolla`, `cartella`
(lavori, letture, giochi), `rilassa` (seduto che beve), `sciopero`, `dorme` e `a_letto`
(sdraiati), `seduto` (crollo, catatonia), `folle`, `medita`.

## Combattimenti — `combat/` (sezione `combat` di `art.json`)
Ogni voce ha `image`, `size` (un
fotogramma) e, se serve, `frames`, `rows` o `names` (l'ordine di righe o colonne).
Il gioco sceglie da solo la grandezza dei pixel in base allo spazio (sempre un numero intero
di pixel dello schermo su Retina): `pixel_height` è quanti pixel d'arte devono stare in altezza.

* **Sortita** (`sortie`), generata da `tools/art/scontro/` (vedi il suo `LEGGIMI.md`): `navicelle`
  (le terrestri, 64 × 56: una riga per posto; colonne: 8 fotogrammi di volo e il relitto), `aliene`
  (una riga per famiglia o nemesi, come in `rows`; 8 fotogrammi, rivolte verso il basso), `nemici`
  (le stesse in piccolo, per la mappa del mondo), `nave_madre` (`image`, `luci` a parte, e dov'è la
  `capsula` col Boss), `tinte` (per ogni specie di Boss una tavolozza per livrea: colori da
  sostituire `da` e nuovi `a`, li cambia lo shader), `effetti` (strisce: esplosione, scudo, onda
  d'urto, missile), `sfondo` (piani larghi 1200). La regia è in `scenes/combat/sortie_stage.gd`.
* **Scontro col Boss** (`boss`), generato da `tools/art/scontro/` (vedi il suo `LEGGIMI.md`):
  `lottatori` (il Robot, `robot_nero` per Kurogane, i 22 mostri di `EnemyData.SPECIES`,
  `NEMESIS_SPECIES` e `FINAL_SPECIES`, `invasori` di riserva), ognuno con `image` (griglia di
  fotogrammi, `cols` per riga), `size`, `anchor` (i piedi), `anims` (`start`, `count`, `fps`,
  `loop` e i `punti` da cui partono i colpi), `misure` in pixel dai piedi (`alto`, `centro`,
  `bersaglio` = dove lo si colpisce, `ombra`, `slancio`) e `tinte`: le livree, con i colori da
  sostituire (`da`) e quelli nuovi (`a`). Il Robot guarda a destra, i mostri a sinistra.
  `effetti` (strisce di fotogrammi), `sfondo` (piani 1200 × 330, col terreno alla riga 280),
  `icone` (48 × 48: 24 pixel d'arte raddoppiati). La regia è in `scenes/combat/boss_stage.gd`.
* **Aggancio** (`docking`), generato da `tools/art/scontro/`: `pezzi` (griglie di fotogrammi) e
  `luoghi` (sfondi e strisce; `verticale` se i fotogrammi sono uno sotto l'altro). Titano: `busto`
  (8 fotogrammi, da spento ad acceso), `pilder` (le ali si ripiegano; l'ultimo coi motori spenti),
  `vasca`, `cascata`, `acqua`, `schiuma`. Squadra: `squadra` (una riga per navicella, muso da in giù
  a in su, due fiamme ciascuna), `giorno`, `nuvole`. Modulare: `modulare` (i pezzi montati, nella
  stessa cella: si sovrappongono nell'ordine di `names`), `pezzi` (in volo, 16 rotazioni),
  `catapulta` (alzo da 0 a 90 gradi), `notte`, `aurora_a`, `aurora_b`, `base`, `hangar`. La regia è in
  `scenes/combat/titan_dock_stage.gd`, `squad_dock_stage.gd` e `modular_dock_stage.gd`.
* Il Robot finito è quello dello scontro col Boss: `robot` (Titano), `robot_squadra`,
  `robot_modulare` tra i `lottatori`, coi loro pugni `pugno`, `pugno_squadra`, `pugno_modulare`.

## Mappa del mondo — `world/` (sezione `world` di `art.json`)
Bozza generata da `python3 tools/art/world_draft.py` (servono Pillow e `global-land-mask`).
* `mondo.png` (192 × 74, 1,875° per pixel, dal Polo a 80°N fino a 58°S): ogni pixel di terra è
  dipinto col **colore chiave** della sua regione (elencati in `regions`), il mare è trasparente.
  Il gioco riconosce i colori chiave e ci mette il colore del Panico, le coste, i confini e il mare
  con le onde: per ridisegnare la mappa basta ridipingerla usando gli stessi colori chiave.
* `anchors`: il punto di ogni regione (in pixel) dove vanno nome, base, nemici e bandiera ONU.
* `icone.png`: icone 11 × 11 nell'ordine di `icons.names` (base, ONU, allarme).
