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
	"colpo_finale", "aggancio_magnetico", "salto_temporale", "arma_a_chiamata", "salva_missili", "lama_stellare",
	"arpione", "lanciafiamme", "trivella", "raggio_gelante"]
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
const RADAR_FAMILY := 1            # famiglia (o nemesi) e livello del prossimo nemico, e che mostro è
const RADAR_DETAILS := 2           # abilità del nemico e adattamenti
const RADAR_WARNING := 3           # preavviso: più tempo per lanciare il Robot
const RADAR_EXTRA_COUNTDOWN := 6   # cicli (30 s) in più sul conto alla rovescia dell'allarme
const RADAR_HELP := "Radar Lv1: che mostro arriva e il suo livello · Lv2: abilità, punti deboli e adattamenti · Lv3: +30 s per lanciare il Robot"

## Crescita del livello nemico: 1 + LEVEL_GROWTH × √(vittorie × FIGHT_WEIGHT)
const LEVEL_GROWTH := 2.5


## Livello dei nemici dopo un certo numero di vittorie: cresce sempre più lentamente,
## così una partita lunga resta vincibile ma impegnativa con il Robot al massimo:
## ~10 a fine Atto I, ~16 a fine Atto II, ~21 a fine Atto III.
static func level_for(victories: int) -> int:
	return 1 + int(LEVEL_GROWTH * sqrt(float(victories * StoryData.FIGHT_WEIGHT)))


static func current_level() -> int:
	return level_for(GameState.combat_count)


## Pianifica il prossimo nemico, mai due volte di fila la nemesi o la stessa famiglia. roll: numeri
## casuali per i test (nemesi, famiglia). Che mostro sia lo decide poi la città attaccata (species).
static func plan_next(rolls: Array = []) -> Dictionary:
	# Atto III: chi arriva col prossimo attacco si sa già, è il Generale che ha il nucleo
	if FinalProject.waits_for_general():
		GameState.next_enemy = FinalProject.general_encounter()
		return GameState.next_enemy
	var level := current_level()
	var nemesis: Dictionary = EnemyData.NEMESES.get(GameState.energy_type, {})
	var encounter := {}
	var chance := 0.0 if GameState.next_enemy.get("nemesis", false) else EnemyData.NEMESIS_CHANCE
	if _roll(rolls) < chance and not nemesis.is_empty():
		encounter = { "family": nemesis["id"], "name": nemesis["name"], "nemesis": true,
			"ability": nemesis["ability"], "level": level }
	else:
		encounter = _ordinary(GameState.next_enemy.get("family", ""), level, _roll(rolls))
	GameState.next_enemy = encounter
	return encounter


## Un nemico comune di una famiglia diversa da quella indicata. Volanti, Covata e Colossi arrivano un
## po' alla volta, e la prima volta appena è il loro momento.
static func _ordinary(but: String, level: int, roll: float) -> Dictionary:
	var ids: Array = EnemyData.FAMILIES.keys().filter(func(f): return f != but and is_unlocked(f))
	var fresh: Array = ids.filter(func(f): return is_new(f))
	return of_family(fresh[0] if not fresh.is_empty() else _weighted(ids, roll), level)


static func of_family(family: String, level: int) -> Dictionary:
	return { "family": family, "name": EnemyData.FAMILIES[family]["name"], "nemesis": false, "ability": "", "level": level }


## Una famiglia a caso (roll 0-1): i Colossi si vedono di rado.
static func _weighted(ids: Array, roll: float) -> String:
	var weights: Array = ids.map(func(f): return EnemyData.FAMILIES[f].get("often", 1.0))
	var at: float = roll * weights.reduce(func(sum, w): return sum + w, 0.0)
	for i in ids.size():
		at -= weights[i]
		if at < 0.0:
			return ids[i]
	return ids[-1]


## È già il momento di questa famiglia? Quelle nuove aspettano un atto e qualche scontro.
static func is_unlocked(family: String) -> bool:
	var data: Dictionary = EnemyData.FAMILIES[family]
	var act := StoryManager.act()
	if not data.has("act") or act > data["act"]:
		return true
	var fought: int = FightPlan.fights_fought() if act == 1 else GameState.story.get("act2_combats", 0)
	return act == data["act"] and fought >= data["after"]


## Una delle famiglie con regole loro (EnemyData.SPECIAL), mai affrontata in questa partita.
static func is_new(family: String) -> bool:
	return family in EnemyData.SPECIAL \
		and not EnemyData.SPECIES.values().any(func(kinds): return GameState.bestiary.has(kinds[family][0]))


## Il mostro della seconda città, quando ne attaccano due: un altro tipo, e mai la nemesi.
static func another(encounter: Dictionary) -> Dictionary:
	return _ordinary(encounter.get("family", ""), encounter.get("level", current_level()), randf())


## Il nemico che sta attaccando una città (o il prossimo, se non è attaccata).
static func encounter_at(region: String) -> Dictionary:
	return GameState.attack.get("enemies", {}).get(region, GameState.next_enemy)


## Che mostro è il Boss di uno scontro: [disegno, nome]. Le famiglie comuni dipendono dalla regione
## attaccata (WorldManager.habitat), le nemesi dalla Tesi; un Generale lo sa già.
static func species(encounter: Dictionary, region := WorldManager.defending()) -> Array:
	if encounter.get("general", false):
		return encounter["species"]
	var ability: String = encounter.get("ability", "")
	if EnemyData.NEMESIS_SPECIES.has(ability):
		return EnemyData.NEMESIS_SPECIES[ability]
	return EnemyData.SPECIES.get(WorldManager.habitat(region), {}).get(encounter.get("family", ""), EnemyData.UNKNOWN_SPECIES)


## Il nome da mostrare: «Karapax (Corazzati)», o solo la famiglia finché non si sa quale città attacca.
static func title(encounter: Dictionary, region := "") -> String:
	var family: String = encounter.get("name", "Nemici")
	if encounter.get("general", false):
		return "Generale %s (%s)" % [encounter["species"][1], family]
	var beast := ""
	if encounter.has("species"):
		beast = encounter["species"][1]
	elif region != "" or encounter.get("nemesis", false):
		beast = species(encounter, region)[1]
	return family if beast == "" or beast == family else "%s (%s)" % [beast, family]


## Chi sta attaccando una città, in due parole: il nome del mostro se il Radar lo riconosce, se no che
## bestie ci sono di solito da quelle parti. Chi si è annunciato da solo si sa sempre.
static func who_comes(region: String) -> String:
	if GameState.attack.get("duel", false):
		return StoryManager.black_robot()
	if GameState.attack.get("final", false):
		return "L'Imperatore"
	var enemy := encounter_at(region)
	if enemy.get("general", false):
		return "Generale %s" % enemy["species"][1]
	return title(enemy, region) if radar_level() >= RADAR_FAMILY and not enemy.is_empty() else "di solito " + WorldManager.wildlife(region)


## «Karapax (Corazzati) Lv5», per i rapporti.
static func describe(encounter: Dictionary, region := "") -> String:
	return "%s Lv%d%s" % [title(encounter, region), encounter["level"], " (NEMESI)" if encounter["nemesis"] else ""]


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


## Testo del rapporto d'intelligence sul prossimo nemico: quanto dice dipende dal Radar. Con l'allarme si
## sa anche quale città attacca, e quindi che mostro è; se le città sono due, una riga per ognuna.
static func intelligence_report() -> String:
	var e: Dictionary = GameState.next_enemy
	if e.is_empty():
		return ""
	# Chi si è annunciato da solo si sa anche senza Radar
	if GameState.attack.get("duel", false):
		return "Nemico in arrivo: %s, per il duello" % StoryManager.black_robot()
	if GameState.attack.get("final", false):
		return "Nemico in arrivo: l'Imperatore"
	var radar := radar_level()
	if radar < RADAR_FAMILY and not e.get("general", false):
		return "Prossimo nemico: sconosciuto (%s)" % ("Radar fuori uso" if has_radar() else "serve un Radar")
	var text := "Prossimo nemico: %s" % describe(e)
	var targets: Array = WorldManager.our_targets() if WorldManager.defending() == "" else [WorldManager.defending()]
	if targets.size() == 1:
		text = "Nemico in arrivo: %s" % describe(encounter_at(targets[0]), targets[0])
	elif targets.size() > 1:
		text = "\n".join(targets.map(func(id): return "%s: %s" % [WorldManager.region_name(id), describe(encounter_at(id), id)]))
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
		for other: Dictionary in [e] + GameState.attack.get("enemies", {}).values():
			lines.append("%s: %s" % [other["name"], abilities(other)])
		for id in GameState.adaptations:
			lines.append("%s: %s" % [EnemyData.ADAPTATIONS[id]["name"], EnemyData.ADAPTATIONS[id]["desc"]])
		lines.append("Il nemico si adatta alle tattiche usate in più della metà dei casi negli ultimi %d scontri: varia per neutralizzarlo." % HISTORY_SIZE)
	if radar < RADAR_WARNING:
		lines.append(RADAR_HELP)
	return "\n".join(lines)


## L'arma che fa più male a un mostro, "" se non si sa: lo dice un Radar di livello 2, o averla provata.
static func weak_spot(beast: String) -> String:
	var weak: String = DuelData.weakness(beast)["weak"]
	return weak if radar_level() >= RADAR_DETAILS or weak in GameState.bestiary.get(beast, {}).get("armi", []) else ""


## Che cosa sa fare un nemico, in una frase.
static func abilities(encounter: Dictionary) -> String:
	return EnemyData.NEMESES[GameState.energy_type]["desc"] if encounter["nemesis"] else EnemyData.FAMILIES[encounter["family"]]["desc"]


static func _roll(rolls: Array) -> float:
	return rolls.pop_front() if not rolls.is_empty() else randf()
