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
Bozza generata da `python3 tools/art/combat_draft.py`. Ogni voce ha `image`, `size` (un
fotogramma) e, se serve, `frames`, `rows` o `names` (l'ordine di righe o colonne).
Il gioco sceglie da solo la grandezza dei pixel in base allo spazio (sempre un numero intero
di pixel dello schermo su Retina): `pixel_height` è quanti pixel d'arte devono stare in altezza.

* **Sortita** (`sortie`): `navicelle` (una riga per navicella, colonne: 2 fotogrammi di volo e
  il relitto), `nemici` (una riga per famiglia o nemesi, come in `rows`; 2 fotogrammi; rivolti
  verso il basso), `esplosione` e `sbarramento` (6 fotogrammi), `scudo` (2), `colpi`
  (laser, plasma, missile, colpo sfasato), `mirino` (pronto, in ricarica), `luna`.
* **Scontro col Boss** (`boss`): `robot` (una colonna per posa in `names`, rivolto a destra,
  `anchor` = punto dei piedi), `boss` (righe = famiglie, nemesi e `robot_nero` per Kurogane;
  colonne = pose; rivolto a sinistra), `impatto` (4), `barriera` (2). Sfondo, raggi e
  scritte dei danni sono disegnati dal gioco.
* **Aggancio** (`docking`): `pilder` (2), `testa` (la testa del Robot con l'aggancio in cima),
  `nuvole` (3 varianti), `nucleo` (il Modulare senza braccia e gambe), `pezzi`
  (righe braccio/gamba, colonne ruotate di 0/90/180/270°), `lanciatore`.
  Nella Sincronia i piloti sono le figure del personale.

## Mappa del mondo — `world/` (sezione `world` di `art.json`)
Bozza generata da `python3 tools/art/world_draft.py` (servono Pillow e `global-land-mask`).
* `mondo.png` (192 × 74, 1,875° per pixel, dal Polo a 80°N fino a 58°S): ogni pixel di terra è
  dipinto col **colore chiave** della sua regione (elencati in `regions`), il mare è trasparente.
  Il gioco riconosce i colori chiave e ci mette il colore del Panico, le coste, i confini e il mare
  con le onde: per ridisegnare la mappa basta ridipingerla usando gli stessi colori chiave.
* `anchors`: il punto di ogni regione (in pixel) dove vanno nome, base, nemici e bandiera ONU.
* `icone.png`: icone 11 × 11 nell'ordine di `icons.names` (base, ONU, allarme).
