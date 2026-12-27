# Disegni dei combattimenti: Sortita, Aggancio, scontro col Boss

I lottatori sono modelli 3D (solidi semplici) illuminati col sole della scena e ridotti a pixel
art con una tavolozza per materiale: si cambia una forma, una posa o un colore e si rigenera
tutto, animazioni comprese. Servono Python 3 con `numpy` e `Pillow`, e un compilatore C (`cc`).

    cd tools/art/scontro
    python3 backdrop.py     # sfondo a piani
    python3 effects.py      # esplosioni, raggi, barriera, pugno razzo
    python3 icons.py        # icone di mosse, difese e colpi
    python3 export.py       # tutti i fotogrammi (mezz'ora); oppure solo alcuni: export.py karapax robot
    python3 installa.py     # copia in assets/art/combat e aggiorna art.json

Per la Sortita (un minuto in tutto):

    python3 space.py          # spazio, stelle, Terra, Luna, scudo, onda d'urto, missile
    python3 icons.py          # le icone sono le stesse dello scontro
    python3 export_navi.py    # navicelle, nave madre e tinte
    python3 installa_navi.py  # copia in assets/art/combat/sortita e aggiorna art.json
    python3 navi.py           # solo un'anteprima: anteprima_navi.png

Per l'Aggancio (un minuto in tutto):

    python3 aggancio.py           # busto e Pilder, navicelle da dietro, Modulare a pezzi, catapulta
    python3 luoghi.py             # vasca di lancio, mare di nuvole, base di notte
    python3 installa_aggancio.py  # copia in assets/art/combat/aggancio e aggiorna art.json

* `robot.py` — il Robot (forme, colori `MATS`, colori del Black Robot `BLACK`) e le sue varianti
  `TIPI`: Titano (quello del logo), Squadra, Modulare. Cambiano colori, corna, ali e giunti; pose e
  animazioni sono le stesse. `parts` disegna un pezzo solo, per l'Aggancio.
* `aggancio.py`, `luoghi.py`, `nubi.c` — i pezzi e i tre ambienti dell'Aggancio (`nubi.c` fa il volo
  sopra le nuvole, si compila da solo).
* `bestie.py` — i 22 mostri: una funzione per ognuno, i colori in `PAL`, angolo e grandezza in
  `VIEW`, `ZOOM` e `SHIFT`. Quale mostro esce lo decide il gioco (`EnemyData.SPECIES`): tre per
  Bioma, uno per Tesi, l'Imperatore nell'assalto finale.
* `varianti.py` — le livree: due in più per ogni mostro, solo cambi di colore.
* `navi.py` — le navicelle: una funzione per ogni nave aliena (`ALIENS`: tre famiglie, sei nemesi,
  i droni di Kurogane, il disco generico), le cinque terrestri (`SHAPES`, colori in `TEAM`) e la
  nave madre. Le aliene si disegnano una volta sola: `dye` ricava le loro tinte dai colori del Boss
  (scafo dalla pelle, dettagli dalle corna, luci dal fuoco), una per livrea.
* `kit.py` — pezzi comuni: catene, zampe, teste, ali, squame, pelo, roccia.
* `kaiju.py` — il lucertolone classico (nemico generico e corpo dell'Imperatore).
* `anims.py` — pose chiave e animazioni: ogni mostro interpreta la stessa posa col suo corpo.
* `engine.py`, `sdf.c` — il disegno: luce, toni, contorni.

Un mostro nuovo: una funzione in `bestie.py`, una voce in `MODELS`, `PAL`, `VIEW`, `ZOOM` (e
`varianti.T`), poi `export.py nome`, `installa.py` e una riga in `EnemyData`.
