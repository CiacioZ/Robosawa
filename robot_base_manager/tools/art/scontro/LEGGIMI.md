# Disegni del gioco: la base, la Sortita, l'Aggancio, lo scontro col Boss

Stanze, persone, Robot e mostri sono modelli 3D (solidi semplici) illuminati col sole della scena e ridotti a pixel
art con una tavolozza per materiale: si cambia una forma, una posa o un colore e si rigenera
tutto, animazioni comprese. Servono Python 3 con `numpy` e `Pillow` (e `pycairo` per il personale), e un compilatore C (`cc`).

    cd tools/art/scontro
    python3 backdrop.py     # sfondo a piani
    python3 effects.py      # esplosioni, raggi, barriera, pugno razzo, armi dell'Armeria (solo queste: effects.py armi)
    python3 icons.py        # icone di mosse, difese e colpi
    python3 export.py       # tutti i fotogrammi (mezz'ora); oppure solo alcuni: export.py karapax robot
    python3 installa.py     # copia in assets/art/combat e aggiorna art.json
    python3 paesaggi.py out/ && python3 paesaggi.py installa ../../../assets/art   # un paesaggio per regione (mezzo minuto)

Per la Sortita (un minuto in tutto):

    python3 space.py          # spazio, stelle, Terra, Luna, scudo, onda d'urto, missile
    python3 icons.py          # le icone sono le stesse dello scontro
    python3 export_navi.py    # navicelle, nave madre e tinte
    python3 installa_navi.py  # copia in assets/art/combat/sortita e aggiorna art.json
    python3 capsule.py ../../../assets/art/combat/sortita   # capsule e mine dello sparatutto
    python3 oltre.py installa ../../../assets/art   # assalto finale: il cielo e il mondo oltre il varco (scrive già al suo posto)
    python3 navi.py           # solo un'anteprima: anteprima_navi.png

Per l'Aggancio (un minuto in tutto):

    python3 aggancio.py           # busto e Pilder, navicelle da dietro, Modulare a pezzi, catapulta
    python3 luoghi.py             # vasca di lancio, mare di nuvole, base di notte
    python3 installa_aggancio.py  # copia in assets/art/combat/aggancio e aggiorna art.json

Per la base (tre minuti in tutto):

    python3 terreno.py        # sottosuolo e paesaggio dei cinque Biomi, scavi, porte, scale, ascensori
    python3 rete.py ../../../assets/art    # rampe e testate della rete, macerie e crolli (scrive già al suo posto)
    python3 impianto.py ../../../assets/art  # la scatola di derivazione (scrive già al suo posto)
    python3 intrusi.py ../../../assets/art  # incursioni: intrusi, trivella, porte blindate, torrette (scrive già al suo posto)
    python3 export_base.py    # stanze, personale, ritratti e segnali; oppure solo alcune cose:
                              # export_base.py BAR SERRA, export_base.py personale
    python3 installa_base.py  # copia in assets/art/base e aggiorna art.json
    python3 supporto.py ../../../assets/art  # navicella di supporto: Sortita, hangar, di fianco; spada gigante (scrive già al suo posto)
    python3 pozzi.py ../../../assets/art  # pozzi di lancio, portelli, navicelle ferme negli hangar (scrive già al suo posto)
    python3 antenna.py ../../../assets/art  # l'antenna della Sala trasmissioni: traliccio e parabola (scrive già al suo posto)
    python3 cantiere.py esporta ../../../assets/art  # il Cantiere e le sei macchine finali (scrive già al suo posto)
    python3 soldati.py esporta ../../../assets/art  # i soldati che difendono il Cantiere durante l'assedio (scrive già al suo posto)

* `stanze.py` — le 25 stanze: una funzione per stanza, che disegna i mobili nel tempo `t` (da 0 a 1,
  un giro dell'animazione) e dice dove sono le luci (`s.luce`). Il colore di pareti e trave è in
  `COL` e `TRV`. `python3 stanze.py BAR` fa solo un'anteprima. Quello che sta davanti alle persone (il tavolo della
  Mensa, `tavolata`) è in `DAVANTI`; il Magazzino si disegna con `ricambi` da 0 a 9 casse sullo scaffale, la Cella con
  `aperte` da 1 a 3 nicchie (una per livello), la Sala trasmissioni con `onda_` = 1 quando sta per andare in onda. Le scritte
  piccole (`parola`) si mettono pixel per pixel sopra il disegno finito (`s.scritte`).
* `posti.py` — dove stanno le persone in ogni stanza, i letti e dove passeggia chi aspetta.
* `cantiere.py` — la stanza dell'Atto III (4 caselle × 2 piani) e le sei macchine, una per Tesi: `macchina(tesi, stato, t)`,
  stato 0-6 = blocchi montati, 7 = anche il nucleo, 8 = accesa. `python3 cantiere.py 3` fa l'anteprima di tutti gli stati
  della macchina 3. Quello che manca (l'ologramma azzurro) lo disegna il gioco, dalla macchina finita.
* `volti.py`, `rodovetro.py` — i 24 volti; chi li porta ha un nome a caso dello stesso genere (`NameMaker`). Disegnati in 2D
  come nei cartoni di robot degli anni '70 e '80 (serve anche `pycairo`). `A` sono le acconciature (ciocche:
  una lista di punti, `!` = punta), `VOLTI` dice per ogni nome acconciatura, colori, forma del viso, occhi e
  tratti (i nomi sono quelli che avevano i primi 24: ora servono solo a distinguerli); `busto` e `cappello` sono le divise. Gli stessi disegni fanno i ritratti (80 × 80) e le teste sulla
  mappa. Un volto nuovo: una riga in `VOLTI`, poi `export_base.py personale` e `installa_base.py`.
* `persone.py` — i corpi sulla mappa: `VEST` le divise, tre corporature (slanciato, donna, massiccio), `posa`
  le 20 pose (`afferra` è la guardia che tiene fermo un intruso). `rtesta` rimpicciolisce il volto e rifà a mano occhi e bocca.
* `segni.py` — fumetti e segnali appesi nelle stanze (disegnati a quadretti).
* `terreno.py` — tutto quello che sta attorno alle stanze.
* `robot.py` — il Robot (forme, colori `MATS`, colori del Black Robot `BLACK`) e le sue varianti
  `TIPI`: Titano (quello del logo), Squadra, Modulare. Cambiano colori, corna, ali e giunti; pose e
  animazioni sono le stesse. `parts` disegna un pezzo solo, per l'Aggancio.
* `aggancio.py`, `luoghi.py`, `nubi.c` — i pezzi e i tre ambienti dell'Aggancio (`nubi.c` fa il volo
  sopra le nuvole, si compila da solo).
* `bestie.py` — i primi 22 mostri: una funzione per ognuno, i colori in `PAL`, angolo e grandezza in
  `VIEW`, `ZOOM` e `SHIFT`. Quale mostro esce lo decide il gioco (`EnemyData.SPECIES`): sei per ogni posto
  da cui vengono, uno per famiglia (la regione attaccata dice quale), uno per Tesi, l'Imperatore nell'assalto finale.
* `nuove.py` — i Volanti, la Covata e Astromante. Stesse pose degli altri, più `terra` = 1 per un Volante tirato giù
  (animazioni `…_terra`); `ALI` dice dove colpire le ali. `nido` è il nido, intero e rotto; i piccoli sono la madre al
  40%. Li fa tutti `export.py` insieme al mostro.
* `colossi.py` — i cinque Colossi, grandi il doppio: tre posizioni, in piedi, piegato (`_1`) e crollato (`_2`), e si
  vede solo quello che ci sta. `parti` dice dove sono zampe, petto, braccia e testa. `python3 colossi.py` fa l'anteprima.
* `seconda.py` — la seconda forma dell'Imperatore, a corazza chiusa e aperta (`imperatore_2`, `imperatore_2a`): stesse
  pose degli altri mostri. Si rigenera con `export.py imperatore_2 imperatore_2a`.
* `oltre.py` — dove si combatte l'assalto finale: i piani dello sfondo dello scontro (gli stessi di `backdrop.py`) e
  il cielo della seconda metà della Sortita.
* `paesaggi.py` — gli otto paesaggi delle regioni, ripresi dalle cartoline della mappa (`vedute.py`): una funzione per
  regione che riempie i piani di `backdrop.py`; `ANGOLI` sono i rami e le foglie attaccati agli angoli in alto, `LUCE` il
  sole, le ombre e l'aria di ogni posto, `TERRE` la Terra vista dalla Sortita. Neve, petali, sabbia, lucciole, gabbiani e
  stelle cadenti non sono disegni: li muove il gioco (`scenes/combat/landscape.gd`). `python3 paesaggi.py out/ africa` fa
  solo un posto, con `luogo_africa_anteprima.png` (come si vede in gioco) e `luogo_africa_intero.png`.
* `varianti.py` — le livree: due in più per ogni mostro, solo cambi di colore; più `generale`, cremisi e oro, per i
  Generali dell'Atto III.
* `navi.py` — le navicelle: una funzione per ogni nave aliena (`ALIENS`: sei famiglie, sei nemesi,
  i droni di Kurogane, il disco generico, la guardia dell'Imperatore, le uova della Covata e i loro piccoli), la nave dei
  Colossi coi suoi cannoni (`colosso`, `cannone`: i punti sono quelli di `SortieGame.GUNS`), le cinque terrestri (`SHAPES`, colori in
  `TEAM`), quelle che mandano le regioni (`REGIONI`: una sagoma sola, otto livree) e la nave madre. Le aliene si disegnano una volta sola: `dye` ricava le loro tinte dai colori del Boss
  (scafo dalla pelle, dettagli dalle corna, luci dal fuoco), una per livrea.
* `kit.py` — pezzi comuni: catene, zampe, teste, ali, squame, pelo, roccia.
* `kaiju.py` — il lucertolone classico (nemico generico e corpo dell'Imperatore).
* `anims.py` — pose chiave e animazioni: ogni mostro interpreta la stessa posa col suo corpo.
* `engine.py`, `sdf.c` — il disegno: luce, toni, contorni.

Un mostro nuovo: una funzione in `bestie.py`, una voce in `MODELS`, `PAL`, `VIEW`, `ZOOM` (e
`varianti.T`), poi `export.py nome`, `installa.py` e una riga in `EnemyData`.

## Icone dell'interfaccia

Serve `fonttools`.

    python3 icone.py ../../../assets/fonts/robosawa-icone.ttf    # senza argomenti: anteprima_icone.png

* `icone.py` — un carattere a colori con lo stesso codice delle emoji: nei testi del gioco si scrive ⚡ o ⚙️ e
  compare il disegno. Ogni icona è una funzione con sopra la sua emoji (`@ic('⚡')`) che la disegna su una
  griglia 16 × 16. Per un'emoji nuova basta aggiungerne una; il test `test_interface.gd` avvisa se ne manca una.

## Mappa del mondo

Serve `pycairo`, più due archivi di dati geografici di pubblico dominio (Natural Earth, NOAA ETOPO1, NASA
Blue Marble) da scaricare una volta sola in una cartella a parte: i comandi sono in cima a `mondo.py`.

    python3 mondo.py geo out/        # terre, mare, regioni, città
    python3 segnalini.py out/        # stemma della base, bandiera ONU, città, nuvole
    python3 vedute.py out/           # le cartoline delle regioni
    python3 installa_mondo.py out/   # copia in assets/art/world e aggiorna art.json
    python3 varco.py esporta ../../../assets/art  # il varco dell'Atto III e lo stemma del Robot nero (scrive già al suo posto)

* `mondo.py` — da quei dati prende coste, confini, altezze e vegetazione, il disegno è rifatto con i nostri
  toni (`PAL`) e le nostre figurine: monti, conifere, chiome, dune. `A3` dice a quale regione del gioco
  appartiene ogni nazione, `CITIES` le città, `ANCHORS` dove vanno i nomi. Il Giappone è ingrandito una volta e
  mezza (`JAPAN`): alla scala vera non si riusciva a cliccarlo.
* `segnalini.py`, `vedute.py` — figurine e cartoline, disegnate a quadretti.
* `varco.py` — il varco sull'oceano in dieci stadi (`STADI`), da uno strappo al vortice con l'Imperatore, otto
  fotogrammi l'uno; il punto della mappa è `at` in `art.json`. Lo stemma del Robot nero è quello della base coi
  colori cambiati (`stemma`).
