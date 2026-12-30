# enemy_manager.gd - Prossimo nemico, nemesi ed evoluzione darwiniana (GDD §6.1)
# Pianifica il prossimo scontro (famiglia o nemesi della Tesi, livello, adattamenti),
# così il rapporto d'intelligence può mostrarlo prima del lancio. Dopo ogni scontro
# registra i comandi usati: negli ultimi HISTORY_SIZE scontri, una tattica usata più di
# ADAPT_SHARE delle volte fa sviluppare al nemico la contromisura; smettendo di usarla,
# la contromisura sparisce. Stato in GameState: next_enemy, tactics_history, adaptations.
# Il rapporto d'intelligence dipende dal Radar (GDD §2.3, Lv1-3 "per previsione nemici"):
# conta il Radar acceso e alimentato di livello più alto.
class_name EnemyManager
extends RefCounted

const HISTORY_SIZE := 3
const ADAPT_SHARE := 0.5

const ROBOT_COMMANDS := ["maglio_perforante", "scudo_energetico", "attacco_combinato", "manovra_evasiva",
	"colpo_finale", "aggancio_magnetico", "salto_temporale", "arma_a_chiamata", "salva_missili", "lama_stellare"]
const DEFENSIVE := ["scudo_energetico", "manovra_evasiva", "difendi", "copri", "ritirata"]
const SHOOTER_COMMANDS := ["attacca", "concentra_fuoco", "difendi", "copri", "ritirata", "sbarramento"]

## Per ogni adattamento: quali comandi lo provocano e su quale insieme si calcola la quota
const ADAPTATION_TRIGGERS := {
	"corazza_ablativa": { "commands": ["maglio_perforante"], "among": ROBOT_COMMANDS },
	"disturbatori": { "commands": ["attacco_combinato"], "among": ROBOT_COMMANDS },
	"perforanti": { "commands": DEFENSIVE, "among": [] },   # [] = tutti i comandi
	"formazioni_disperse": { "commands": ["concentra_fuoco", "sbarramento"], "among": SHOOTER_COMMANDS },
}


# Radar: cosa rivela ogni livello
const RADAR_FAMILY := 1            # famiglia (o nemesi) e livello del prossimo nemico
const RADAR_DETAILS := 2           # abilità del nemico e adattamenti
const RADAR_WARNING := 3           # preavviso: più tempo per lanciare il Robot
const RADAR_EXTRA_COUNTDOWN := 6   # cicli (30 s) in più sul conto alla rovescia dell'allarme
const RADAR_HELP := "Radar Lv1: famiglia e livello del nemico · Lv2: abilità e adattamenti · Lv3: +30 s per lanciare il Robot"

## Crescita del livello nemico: 1 + LEVEL_GROWTH × √(vittorie × FIGHT_WEIGHT)
const LEVEL_GROWTH := 2.5


## Livello dei nemici dopo un certo numero di vittorie: cresce sempre più lentamente,
## così una partita lunga resta vincibile ma impegnativa con il Robot al massimo:
## ~10 a fine Atto I, ~16 a fine Atto II, ~21 a fine Atto III.
static func level_for(victories: int) -> int:
	return 1 + int(LEVEL_GROWTH * sqrt(float(victories * StoryData.FIGHT_WEIGHT)))


static func current_level() -> int:
	return level_for(GameState.combat_count)


## Pianifica il prossimo nemico. roll: numeri casuali per i test (nemesi, famiglia).
static func plan_next(rolls: Array = []) -> Dictionary:
	# Atto III: chi arriva col prossimo attacco si sa già, è il Generale che ha il nucleo
	if FinalProject.waits_for_general():
		GameState.next_enemy = FinalProject.general_encounter()
		return GameState.next_enemy
	var level := current_level()
	var nemesis: Dictionary = EnemyData.NEMESES.get(GameState.energy_type, {})
	var encounter := {}
	if not nemesis.is_empty() and _roll(rolls) < EnemyData.NEMESIS_CHANCE:
		encounter = { "family": nemesis["id"], "name": nemesis["name"], "nemesis": true,
			"ability": nemesis["ability"], "level": level }
	else:
		var ids: Array = EnemyData.FAMILIES.keys()
		var family: String = ids[int(_roll(rolls) * ids.size()) % ids.size()]
		encounter = { "family": family, "name": EnemyData.FAMILIES[family]["name"], "nemesis": false,
			"ability": "", "level": level }
	GameState.next_enemy = encounter
	return encounter


## Che mostro è il Boss di uno scontro: [disegno, nome]. Le famiglie dipendono dal Bioma
## della base, le nemesi dalla Tesi; un Generale viene da un altro Bioma e lo sa già.
static func species(encounter: Dictionary) -> Array:
	if encounter.get("general", false):
		return encounter["species"]
	var ability: String = encounter.get("ability", "")
	if EnemyData.NEMESIS_SPECIES.has(ability):
		return EnemyData.NEMESIS_SPECIES[ability]
	return EnemyData.SPECIES.get(GameState.base_type, {}).get(encounter.get("family", ""), EnemyData.UNKNOWN_SPECIES)


## Il nome da mostrare: «Karapax (Corazzati)», o solo la famiglia se la specie non c'è.
static func title(encounter: Dictionary) -> String:
	var family: String = encounter.get("name", "Nemici")
	if encounter.get("general", false):
		return "Generale %s (%s)" % [encounter["species"][1], family]
	var beast: String = encounter["species"][1] if encounter.has("species") else species(encounter)[1]
	return family if beast == "" or beast == family else "%s (%s)" % [beast, family]


## Modificatori della famiglia (le nemesi hanno statistiche normali, conta l'abilità).
static func family_mods(encounter: Dictionary) -> Dictionary:
	return EnemyData.FAMILIES.get(encounter.get("family", ""),
		{ "hp": 1.0, "defense": 1.0, "dodge": 1.0, "regen": 0.0 })


static func has_adaptation(id: String) -> bool:
	return id in GameState.adaptations


## Registra i comandi di uno scontro e ricalcola gli adattamenti.
static func record_combat(command_log: Dictionary) -> void:
	GameState.tactics_history.append(command_log.duplicate())
	while GameState.tactics_history.size() > HISTORY_SIZE:
		GameState.tactics_history.pop_front()
	var totals := {}
	for combat in GameState.tactics_history:
		for cmd in combat:
			totals[cmd] = totals.get(cmd, 0) + int(combat[cmd])
	var adaptations: Array[String] = []
	for id in ADAPTATION_TRIGGERS:
		var trigger: Dictionary = ADAPTATION_TRIGGERS[id]
		var among: Array = trigger["among"]
		var used := 0
		var total := 0
		for cmd in totals:
			if among.is_empty() or cmd in among:
				total += totals[cmd]
				if cmd in trigger["commands"]:
					used += totals[cmd]
		if total > 0 and float(used) / total > ADAPT_SHARE:
			adaptations.append(id)
	GameState.adaptations = adaptations


## Rottami lasciati dal Boss: uno del tipo della famiglia o della nemesi (che vale un
## livello in più; i Ferrofagi ne lasciano due) e uno di tipo casuale.
static func scraps_for(encounter: Dictionary) -> Array:
	var level: int = encounter.get("level", 1)
	var branch: int
	if encounter.get("nemesis", false):
		branch = EnemyData.NEMESES[GameState.energy_type]["scrap"]
		level += 1
	else:
		branch = EnemyData.FAMILIES.get(encounter.get("family", ""), { "scrap": -1 })["scrap"]
	var scraps := [ResearchManager.add_scrap(level, branch)]
	if encounter.get("ability", "") == "ferrofagi":
		scraps.append(ResearchManager.add_scrap(level, branch))
	for i in StoryData.FIGHT_WEIGHT - 1:
		scraps.append(ResearchManager.add_scrap(level))
	return scraps


## Livello del Radar migliore in funzione (0 senza Radar): acceso, alimentato e agibile.
static func radar_level() -> int:
	var best := 0
	if GameState.base_graph == null:
		return best
	for room in GameState.base_graph.nodes.values():
		if room.type == RoomData.RoomType.RADAR and room.is_active and room.powered \
				and not (room.flooded or room.breached or room.infested or room.invaded) and StaffRules.is_staffed(room):
			best = maxi(best, room.level)
	return best


static func has_radar() -> bool:
	if GameState.base_graph == null:
		return false
	return GameState.base_graph.nodes.values().any(func(r): return r.type == RoomData.RoomType.RADAR)


## Cicli in più per lanciare il Robot grazie al preavviso del Radar.
static func extra_countdown() -> int:
	return RADAR_EXTRA_COUNTDOWN if radar_level() >= RADAR_WARNING else 0


## Testo del rapporto d'intelligence sul prossimo nemico: quanto dice dipende dal Radar.
static func intelligence_report() -> String:
	var e: Dictionary = GameState.next_enemy
	if e.is_empty():
		return ""
	var radar := radar_level()
	# Il Generale si è annunciato da solo: chi è si sa anche senza Radar
	if radar < RADAR_FAMILY and not e.get("general", false):
		return "Prossimo nemico: sconosciuto (%s)" % ("Radar fuori uso" if has_radar() else "serve un Radar")
	var text := "Prossimo nemico: %s Lv%d%s" % [title(e), e["level"], " (NEMESI)" if e["nemesis"] else ""]
	if radar >= RADAR_DETAILS and not GameState.adaptations.is_empty():
		var names: Array = GameState.adaptations.map(func(id): return EnemyData.ADAPTATIONS[id]["name"])
		text += " — adattati: " + ", ".join(names)
	return text


## Dettagli per il tooltip: abilità della famiglia o nemesi e contromisure (Radar Lv2),
## altrimenti cosa rivelerebbe un Radar migliore.
static func intelligence_details() -> String:
	var e: Dictionary = GameState.next_enemy
	if e.is_empty():
		return ""
	var radar := radar_level()
	var lines: Array[String] = []
	if radar >= RADAR_DETAILS:
		if e["nemesis"]:
			lines.append("%s: %s" % [e["name"], EnemyData.NEMESES[GameState.energy_type]["desc"]])
		else:
			lines.append("%s: %s" % [e["name"], EnemyData.FAMILIES[e["family"]]["desc"]])
		for id in GameState.adaptations:
			lines.append("%s: %s" % [EnemyData.ADAPTATIONS[id]["name"], EnemyData.ADAPTATIONS[id]["desc"]])
		lines.append("Il nemico si adatta alle tattiche usate in più della metà dei casi negli ultimi %d scontri: varia per neutralizzarlo." % HISTORY_SIZE)
	if radar < RADAR_WARNING:
		lines.append(RADAR_HELP)
	return "\n".join(lines)


static func _roll(rolls: Array) -> float:
	return rolls.pop_front() if not rolls.is_empty() else randf()
