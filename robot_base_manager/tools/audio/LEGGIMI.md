# Musica, effetti e voci

Tutto l'audio del gioco nasce da qui: niente registrazioni e niente brani di altri. I file pronti stanno in
`assets/audio/`; per cambiarli si modifica lo script e si rilancia.

    apt install fluidsynth musescore-general-soundfont-lossless ffmpeg
    pip install numpy scipy numba soundfile pyloudnorm pyfluidsynth

    python3 musica.py out/                # tutti i brani, o solo i nomi indicati: musica.py out/ boss titolo
    python3 suoni.py out/                 # effetti, ambienti, voci
    python3 misura.py                     # equilibrio, chiarezza della melodia e giunta dei brani, a numeri

I brani vanno in `assets/audio/musica/`, gli `squillo_*` e tutto quello che fa `suoni.py` in
`assets/audio/effetti/`.

* `musica.py` — gli spartiti: una funzione per brano. Si scrive a lettere, con le durate in sedicesimi
  (`d5.4 f5.2 r.2 | …`), gli accordi per nome (`Dm Bb C`) e i ritmi a crocette. Se una nota lunga stride con
  l'accordo lo script lo dice.
* `banda.py` — l'orchestra: suona ogni parte con MuseScore_General, la mescola e chiude il giro senza stacco.
* `suoni.py` — gli effetti: una funzione per suono, con sopra il volume percepito (`@fx(-18)`) e quante versioni
  farne. Le voci sono sillabe a caso passate da una radio: `TIPI` i timbri, `MODI` gli stati d'animo.
* `catena` è chi viene preso vivo; `in_onda`, `applauso` e `delusione` sono la diretta TV (`folla` fa il coro).
* `cavo`, `fiamme`, `gelo` sono le armi dell'Armeria (la Trivella usa `trivella`), `morsi` i piccoli della Covata.
* `imperatore` è la musica della sua seconda forma, e in tutto il gioco si sente solo lì; i `macchina_*` sono i sei
  colpi della macchina finale.
* `boss_furia` si suona sopra `boss`: devono restare lunghi uguali (lo controlla `test_audio.gd`).

Nel gioco: `Audio.play("nome")`, `Audio.say(persona, "urlo")`; quale musica si sente lo decide
`scripts/audio/sound_director.gd`.

## Licenze

I brani sono suonati con il soundfont **MuseScore_General** di S. Christian Collins (licenza MIT), ricavato da
**Fluid R3** di Frank Wen (MIT). Il soundfont non è nel repository né nel gioco: ci sono solo le registrazioni.
