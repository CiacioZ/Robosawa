# Robosawa

Gestionale in cui dirigi la base segreta di un robot gigante: costruisci le stanze in sezione,
gestisci personale, energia e fondi, e quando suona l'allarme lanci il Robot contro gli invasori.
Fatto con **Godot 4.8** in GDScript.

## Contenuto

| Percorso | Cosa contiene |
|---|---|
| `robot_base_manager/` | Il progetto Godot: apri `project.godot` con l'editor |
| `GDD.md` | Il documento di design |
| `task.md` | Stato dei lavori e registro delle decisioni |

## Test

```sh
Godot --headless --path robot_base_manager --import
Godot --headless --path robot_base_manager -s addons/gut/gut_cmdln.gd
```

## Simulazioni di bilanciamento

`robot_base_manager/tools/` contiene un giocatore automatico che gioca partite intere:

```sh
Godot --headless --path robot_base_manager -s tools/balance_sim.gd -- energy=NUCLEARE runs=1
```

La grafica è in `robot_base_manager/assets/art/` (formato nel README della cartella) e si rigenera con gli script di `robot_base_manager/tools/art/scontro/`.
Musica, effetti e voci sono in `robot_base_manager/assets/audio/` e si rigenerano con gli script di `robot_base_manager/tools/audio/` (lì anche le licenze).
