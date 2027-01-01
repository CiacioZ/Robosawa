# Disegni di Robosawa

Il gioco legge queste immagini seguendo `art.json`: si possono ridisegnare (a mano, con Aseprite,
con un generatore…) **senza toccare il codice**, rispettando misure e ordine descritti sotto.
Quasi tutte escono dai modelli in `tools/art/scontro/` (vedi il suo `LEGGIMI.md`).

Unità: **pixel d'arte**. Nella base, allo zoom 100%, un pixel d'arte è grande un punto (2 pixel su
Retina); lo shader `pixel_netti.gdshader` li tiene netti e tutti uguali a ogni zoom.

## Base: stanze — `base/stanze/<tipo>.png` (sezione `rooms` di `art.json`)
* Una casella della mappa = `cell` = **56 × 52** pixel. Una stanza larga 2 caselle e alta 1 è
  112 × 52; l'Hangar (2 × 3) è 112 × 156.
* Le prime **10 righe sono la trave**, senza disegni: il gioco ci scrive nome e livello. Le ultime 3
  sono il bordo del pavimento, dove compare la barra degli HP se la stanza è danneggiata.
* Ogni riga dell'immagine è una **striscia di fotogrammi** (`frames`, riprodotti a `fps`) quando la
  stanza lavora; spenta, al buio o inagibile mostra solo il primo, scurito. Con più `varianti` c'è
  una riga per ognuna: il nucleo del Generatore per ogni Tesi, la carica dell'Accumulatore, le casse
  sullo scaffale del Magazzino (da 0 a 9 ricambi), le nicchie aperte della Cella (una per livello), la
  Sala trasmissioni che sta per andare in onda.
* `lights`: le luci di ogni variante, che il gioco somma al disegno solo quando la stanza lavora:
  `[x, y, raggio, colore, tipo]`; il colore può essere un elenco (uno per fotogramma), il tipo dice
  come brilla (`lampada`, `pulsa`, `fiamma`, `schermo`, `scintille` o niente).
* `spots`: i posti di lavoro, nell'ordine in cui si riempiono (prima gli addetti): colonna `x` e riga
  `y` dei piedi, `face` (1 guarda a destra, −1 a sinistra) e `pose`. Chi ha più posti a disposizione
  gira tra le macchine. `walk`: da dove a dove e su quale riga passeggia chi aspetta (`[x, x, y]`).
* `beds` (Alloggi, Infermeria): dove si sdraia chi dorme o si cura (il punto è la spalla).
* `front` (Mensa): un'immagine sola, grande quanto la stanza e trasparente, disegnata sopra le
  persone: il tavolo apparecchiato davanti a chi mangia.
* `robot` (Hangar): i tre tipi di Robot affiancati, disegnati sopra la stanza.
* `alcoves` (Cella): le nicchie dei prigionieri, `[x, y, larghezza, altezza]`: il gioco ci disegna dentro
  chi è stato preso vivo e davanti la barriera d'energia (`RaidArt.draw_prisoners`).

## Base: personale — `base/personale/` (sezione `sprite`)
* Lo stile è quello dei cartoni di robot degli anni '70 e '80, con personaggi originali.
* `corpi.png`: le divise, **tre righe per ruolo** (`roles`), una per corporatura (slanciato, donna,
  massiccio: `builds` dice quale ha ogni volto) e `frames` colonne per ogni posa di `poses`.
  Fotogrammi di `size`; `anchor` è il punto dei piedi. Le figure guardano a destra.
* `volti.png`: **una colonna per volto** (`names`: ogni nome del gioco ha il suo) e, per ogni ruolo,
  `head_variants` righe: normale, occhi chiusi, guarda in basso, beve, dorme, grida, sdraiato
  sveglio. Le righe dei Piloti sono a testa nuda, le altre col cappello del ruolo; le pose in `bare`
  si fanno sempre a testa nuda. `head_at` dice dov'è il collo (riga di `corpi.png` × fotogramma, rispetto ai
  piedi), `head_of` quale volto usa ogni fotogramma, `head_anchor` dov'è il collo nel volto.
* `ritratti.png`: i ritratti (80 × 80) del pannello Personale, una colonna per volto e una riga per ruolo.
* `fumetti.png` (sezione `icons`): z = dorme, cuore = si cura, nota = si rilassa, puntini = sotto
  shock, spirale = follia, attenzione = sciopera.

Pose: `attesa`, `cammina`, `guardia` (Addetti Sicurezza), `chiave`, `pc`, `martello`, `ampolla`,
`cartella` (lavori, letture, giochi), `rilassa` (seduto che beve), `brinda` (beve in piedi),
`sciopero`, `dorme` e `a_letto` (sdraiati), `seduto` (crollo, catatonia), `folle`, `medita`, `mira`
(una guardia che spara), `mangia`, `vassoio` (in Mensa), `afferra` (una guardia che tiene fermo un intruso).

## Base: segnali e terreno — `base/segnali.png` (`signs`) e `base/terreno/` (`terrain`)
* I segnali 15 × 15 si appendono sotto la trave quando qualcosa non va; cosa vogliono dire è in
  `SectionView.SIGN_NAMES`.
* Per ogni Bioma (`biomes`): `ground` il sottosuolo di tutta la griglia, `surface` il paesaggio
  sopra la base (`surface_height` righe), `dug` quattro versioni di una casella scavata e vuota. Ai
  lati e sotto il gioco continua il disegno specchiato (`deep`: quante righe usare, dal fondo).
* `door` (integra, danneggiata, distrutta), `corridor`, `ladder`, `hatch`, `lift_door`,
  `lift_shaft`, `lift_cabin`, `cracks` (lievi, gravi), `flood`, `pests`, `breach`.
* `launch_shaft`, `launch_door`: i pozzi di lancio e i portelli. `antenna` (in verticale, in orizzontale) e
  `antenna_top` (la parabola, col piede in `anchor`) sono la stessa cosa per la Sala trasmissioni (`LaunchArt`).

Il codice: `scripts/ui/section_art.gd` (cosa si disegna), `scripts/ui/section_people.gd` (dove sta
ognuno), `scripts/ui/staff_visuals.gd` (volti, pose, fumetti), `scenes/ui/section_view.gd` (la mappa).

## Interfaccia — `assets/fonts/` e `assets/theme/`
* `robosawa-icone.ttf`: le icone, un carattere a colori che prende il posto delle emoji (vedi
  `tools/art/scontro/icone.py`). `robosawa_testo/forte/titoli.tres` sono Barlow e Chakra Petch con le
  icone in coda.
* Pannelli, pulsanti e barre non sono immagini: li disegna `scripts/ui/pixel_style.gd` a quadretti,
  netti a ogni scala. Colori e forme in `scripts/ui/robosawa_theme.gd` e `ui_palette.gd`; dopo averli
  cambiati va rilanciato `tools/build_theme.gd`.
* `scripts/ui/ui_bits.gd`: ritratti in cornice, sguardi dentro le stanze, indicatori.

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
  d'urto, missile), `sfondo` (piani larghi 1200), `terre` (la Terra che si vede in basso, una per
  regione attaccata: 1200 × 150). `colosso` (dal 2026-12-31) è la nave enorme dei Colossi, 132 × 84, e `cannoni` i suoi
  quattro cannoni, intero e distrutto: vanno nei punti di `SortieGame.GUNS`. La regia è in `scenes/combat/sortie_stage.gd`.
* **Scontro col Boss** (`boss`), generato da `tools/art/scontro/` (vedi il suo `LEGGIMI.md`):
  `lottatori` (il Robot, `robot_nero` per Kurogane, i 37 mostri di `EnemyData.SPECIES`,
  `NEMESIS_SPECIES` e `FINAL_SPECIES`, `invasori` di riserva), ognuno con `image` (griglia di
  fotogrammi, `cols` per riga), `size`, `anchor` (i piedi), `anims` (`start`, `count`, `fps`,
  `loop` e i `punti` da cui partono i colpi), `misure` in pixel dai piedi (`alto`, `centro`,
  `bersaglio` = dove lo si colpisce, `ombra`, `slancio`) e `tinte`: le livree, con i colori da
  sostituire (`da`) e quelli nuovi (`a`). Il Robot guarda a destra, i mostri a sinistra.
  `effetti` (strisce di fotogrammi), `sfondo` (piani 1200 × 330, col terreno alla riga 280),
  `icone` (48 × 48: 24 pixel d'arte raddoppiati). La regia è in `scenes/combat/boss_stage.gd`.
  Le famiglie nuove (dal 2026-12-31) hanno anche `parti` (dove si colpisce, in pixel dai piedi). I Volanti hanno le
  animazioni `…_terra` e `misure_terra`, per quando sono stati tirati giù; i Colossi le stesse con `_1` (piegato) e
  `_2` (crollato), più `si_piega` e `crolla`. `piccoli` e `nidi`: quelli di ogni mostro della Covata.
  `luoghi` (dal 2026-12-31): un paesaggio per regione, `combat/luoghi/<regione>/`. In `piani` gli stessi
  piani di `sfondo`, più `angoli` (480 × 150: la metà di sinistra va nell'angolo in alto a sinistra della
  scena, l'altra a destra); `alone` (colonna, riga, raggio, colore e forza del sole o della luna), `luci`
  (quanto si vedono le finestre, di quanto pulsano, quanto in fretta), `tinta` (la luce su chi combatte),
  `ombra` (colore e forza), `acqua` (se si combatte nell'acqua bassa: il colore dei cerchi intorno ai piedi)
  e `aria` (che cosa si muove: i nomi li conosce `scenes/combat/landscape.gd`). La regione della base usa
  `sfondo`, l'assalto finale `sfondo_oltre`.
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
Si rigenera con `mondo.py`, `segnalini.py` e `vedute.py` (vedi `tools/art/scontro/LEGGIMI.md`).
* `mondo.png` (480 × 217, 0,75° per pixel, proiezione di Miller, da 170° ovest verso est, dal 77°N al
  56°S): le terre e il mare così come si vedono di giorno e con tutto calmo.
* `regioni.png` (stessa misura): non si guarda, la legge il gioco. Rosso = numero della regione nell'ordine
  di `names` (0 = mare), verde = segni (1 confine, 2 costa, 4 luci di città), blu = distanza dalla costa.
* `mappa.gdshader`: mette insieme le due e aggiunge il colore del Panico, la regione scelta, le onde, la
  notte che gira con le città illuminate e le nuvole (`nuvole.png`).
* `anchors`: il punto di ogni regione dove vanno targhetta, base e nemici. `towns`: le città.
* `figures`: `stemma` (la base), `bandiera` (missione ONU, 6 fotogrammi), `citta` (giorno, notte, quattro
  d'incendio, abbandonata). Il nemico in arrivo è quello di `sortie.nemici`.
* `vedute.png` (`views`): una cartolina 112 × 48 per regione, nell'ordine di `names`.
