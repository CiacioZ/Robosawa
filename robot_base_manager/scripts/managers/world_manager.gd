# world_manager.gd - Mappa del mondo, Panico, attacchi, dilemmi e Consiglio ONU (GDD §6.3)
# Le regioni finanziano la base in base al loro Panico; a 100 si ritirano (tornano
# sotto RETURN_PANIC) e se si ritirano tutte è Game Over (Taglio Fondi Totale).
# Ogni ATTACK_INTERVAL cicli il nemico attacca una città (a volte due: il dilemma del
# tram) e scatta l'allarme: il Robot parte solo durante un allarme. Il Consiglio ONU
# assegna missioni a tempo. Con la Fortezza Itinerante la base può spostarsi.
# Stato in GameState: regions, home_region, attack, attack_timer, mission,
# mission_timer, base_travel.
class_name WorldManager
extends Node

const START_PANIC := 10
const WITHDRAW_PANIC := 100
const RETURN_PANIC := 50
const CALM_PERIOD := 12            # cicli (1 minuto) per −1 Panico in tutte le regioni
const ATTACK_INTERVAL := 60        # cicli (5 minuti) tra un attacco e il successivo
const ATTACK_COUNTDOWN := 18       # cicli (90 s) per lanciare il Robot (+30 s con il Radar Lv3)
const DILEMMA_CHANCE := 0.25
const VICTORY_PANIC := -15
const DEFEAT_PANIC := 15
const UNDEFENDED_PANIC := 25
const DILEMMA_BONUS := 2           # bonus moltiplicato per la regione salvata nel dilemma
const HOME_SCRAMBLE := 0.8         # attacco nella regione della base: si arriva prima
const LATE_PANIC := 5              # Zona Gialla fuori casa: la città subisce danni nel frattempo
# Consiglio ONU
const MISSION_INTERVAL := 60       # cicli (5 minuti)
const MISSION_DEADLINE := 36       # cicli (3 minuti)
const MISSION_REWARD := { "fondi": 40, "dati": 30 }
const MISSION_PENALTY := 15        # Panico nella regione della missione
const CALM_TARGET := 40
const PROTECT_TARGET := 30
# Fortezza Itinerante
const TRAVEL_CYCLES := 12          # 1 minuto
const TRAVEL_ENERGY := 20

enum MissionType { PROTEGGI, VINCI, CATTURA, CALMA }

var _calm_cycles := 0


# --- Stato del mondo ---

## Mondo iniziale: tutte le regioni a START_PANIC, base in una regione a caso.
static func init_world() -> void:
	GameState.regions = {}
	GameState.panic_log = {}
	for id in WorldData.REGIONS:
		GameState.regions[id] = { "panic": START_PANIC, "withdrawn": false }
	var ids: Array = WorldData.REGIONS.keys()
	GameState.home_region = ids[randi() % ids.size()]
	GameState.attack = {}
	GameState.attack_timer = ATTACK_INTERVAL
	GameState.mission = {}
	GameState.mission_timer = MISSION_INTERVAL
	GameState.base_travel = {}


static func is_active() -> bool:
	return not GameState.regions.is_empty()


## Finanziamento a ciclo: somma delle regioni non ritirate, ridotto dal loro Panico.
static func funding() -> int:
	var total := 0.0
	for id in GameState.regions:
		var region: Dictionary = GameState.regions[id]
		if not region["withdrawn"]:
			total += WorldData.REGIONS[id]["funding"] * (1.0 - region["panic"] / 100.0)
	# Atto II: se il Rivale ha conquistato le nazioni, parte dei fondi va a lui
	return int(round(total * trust() * StoryManager.funding_multiplier()))


## La fiducia del mondo: all'inizio le regioni pagano poco, e ogni vittoria le convince a
## dare di più (2026-12-27: prima il finanziamento era fisso, e nei primi minuti, con poco
## personale da pagare, i Fondi si accumulavano senza servire a niente).
const TRUST_START := 0.9
const TRUST_PER_VICTORY := 0.035
const TRUST_MAX := 1.6


static func trust() -> float:
	return minf(TRUST_START + TRUST_PER_VICTORY * GameState.stats.get("victories", 0), TRUST_MAX)


static func modify_panic(region_id: String, delta: int, cause := "altro") -> void:
	var region: Dictionary = GameState.regions[region_id]
	var before: int = region["panic"]
	region["panic"] = clampi(region["panic"] + delta, 0, 100)
	if region["panic"] != before:
		GameState.panic_log[cause] = GameState.panic_log.get(cause, 0) + region["panic"] - before
	if region["panic"] >= WITHDRAW_PANIC:
		region["withdrawn"] = true
	elif region["withdrawn"] and region["panic"] < RETURN_PANIC:
		region["withdrawn"] = false


static func average_panic() -> float:
	var total := 0
	for id in GameState.regions:
		total += GameState.regions[id]["panic"]
	return float(total) / maxi(GameState.regions.size(), 1)


static func all_withdrawn() -> bool:
	return is_active() and GameState.regions.values().all(func(r): return r["withdrawn"])


static func region_name(id: String) -> String:
	return WorldData.REGIONS[id]["name"]


## Da dove vengono i mostri che attaccano una regione (la chiave di EnemyData.SPECIES): ogni regione ha
## i suoi, ma in quella della base arrivano quelli del suo Bioma, che la base si è tirata dietro.
static func habitat(region: String) -> int:
	if region == "" or region == GameState.home_region:
		return GameState.base_type
	return WorldData.REGIONS[region]["habitat"]


## Lo sfondo dello scontro col Boss (art.json, combat.boss.luoghi): ogni regione ha il suo, quella della
## base la città al tramonto ("").
static func landscape(region: String) -> String:
	return "" if region == GameState.home_region else region


## «mostri marini»: che cosa ci si può aspettare in una regione.
static func wildlife(region: String) -> String:
	return EnemyData.HABITATS[habitat(region)]["kind"]


# --- Attacchi ---

static func is_alarm() -> bool:
	return not GameState.attack.is_empty()


static func is_dilemma() -> bool:
	return GameState.attack.get("targets", []).size() > 1


## Le città attaccate che toccano a noi: tutte, tranne quella affidata al Robot nero.
static func our_targets() -> Array:
	return GameState.attack.get("targets", []).filter(func(t): return t != GameState.attack.get("ally", ""))


## Quanto spesso il nemico attacca due città insieme.
static func dilemma_chance() -> float:
	return StoryData.ACT3_DILEMMA if StoryManager.act() == 3 else DILEMMA_CHANCE


## Fa scattare un attacco sulle regioni indicate (o a caso; due nel dilemma).
static func start_attack(targets: Array = [], roll: float = randf()) -> void:
	if targets.is_empty():
		var ids: Array = GameState.regions.keys().filter(func(id): return not GameState.regions[id]["withdrawn"])
		if ids.is_empty():
			ids = GameState.regions.keys()
		ids.shuffle()
		# Mai due volte di fila la stessa città: si cambia posto, e quindi mostro
		ids.sort_custom(func(a, b): return a != b and b == GameState.story.get("last_city", ""))
		targets = ids.slice(0, 2 if roll < dilemma_chance() and ids.size() > 1 else 1)
	if targets.is_empty():
		return
	GameState.story["last_city"] = targets[0]
	GameState.attack = { "targets": targets, "countdown": ATTACK_COUNTDOWN + EnemyManager.extra_countdown(), "defending": "" }
	# Due città: ognuna ha il suo mostro, e si sceglie anche quale affrontare
	if targets.size() > 1:
		GameState.attack["enemies"] = { targets[1]: EnemyManager.another(GameState.next_enemy) }
	GameState.resources_changed.emit()   # l'allarme compare subito nell'interfaccia


## L'assalto finale scelto dal giocatore non parte più: l'allarme finisce lì.
static func call_off() -> void:
	GameState.attack = {}
	GameState.story["fight"] = StoryManager.Fight.NORMAL
	GameState.resources_changed.emit()


## Il Robot parte per difendere una delle regioni attaccate: il prossimo nemico è quello che sta lì.
static func set_defending(region_id: String) -> void:
	var enemies: Dictionary = GameState.attack.get("enemies", {})
	if enemies.has(region_id):
		for other: String in GameState.attack["targets"]:
			if not enemies.has(other):
				enemies[other] = GameState.next_enemy
		GameState.next_enemy = enemies[region_id]
		enemies.erase(region_id)
	GameState.attack["defending"] = region_id


static func defending() -> String:
	return GameState.attack.get("defending", "")


## Vero se lo scontro è nella regione della base: solo allora la base rischia danni.
## Senza una città difesa (scontro avviato fuori dalla mappa) conta come in casa; l'assalto finale
## che abbiamo scelto noi no: si combatte di là dal varco.
static func is_home_attack() -> bool:
	return not is_active() or (not FinalAssault.is_ours() and (defending() == "" or defending() == GameState.home_region))


## Fine dello scontro: Panico e bonus nella regione difesa, conseguenze per quella
## abbandonata nel dilemma. Ritorna il testo per il giocatore.
static func resolve_attack(victory: bool) -> String:
	if not is_alarm():
		return ""
	var defended := defending()
	var helper: String = GameState.attack.get("ally", "")      # la città affidata al Robot nero
	var texts: Array[String] = []
	if FinalAssault.is_ours():
		GameState.attack["targets"] = []      # di là dal varco: nessuna città da salvare o da perdere
	elif defended != "":
		if victory:
			modify_panic(defended, VICTORY_PANIC, "vittorie")
			GameState.stats["regions_saved"] = GameState.stats.get("regions_saved", 0) + 1
			var mult := DILEMMA_BONUS if is_dilemma() and helper == "" else 1
			# Atto II: battere sul tempo il Black Robot vale il doppio
			if StoryManager.fight() == StoryManager.Fight.RACE:
				mult *= StoryData.RACE_BONUS
			var bonus: Dictionary = WorldData.REGIONS[defended]["bonus"]
			for res in bonus:
				GameState.resources[res] = GameState.resources.get(res, 0) + bonus[res] * mult
			texts.append("%s è salva: Panico −%d, %s%s." % [region_name(defended), -VICTORY_PANIC,
				WorldData.bonus_text(defended), " ×2" if mult > 1 else ""])
		else:
			modify_panic(defended, DEFEAT_PANIC, "sconfitte")
			texts.append("%s non è stata difesa: Panico +%d." % [region_name(defended), DEFEAT_PANIC])
	for target in GameState.attack["targets"]:
		if target == helper:
			texts.append(StoryManager.ally_defends(target))
		elif target != defended:
			modify_panic(target, UNDEFENDED_PANIC, "dilemmi" if defended != "" else "allarmi senza lancio")
			texts.append("%s è stata abbandonata: Panico +%d." % [region_name(target), UNDEFENDED_PANIC])
	GameState.attack = {}
	GameState.attack_timer = ATTACK_INTERVAL
	GameState.resources_changed.emit()
	return " ".join(texts)


# --- Consiglio ONU ---

static func start_mission(type: int = -1, roll_region: int = -1) -> void:
	if type < 0:
		type = randi() % MissionType.size()
	# Ogni missione è legata a una regione: è lì che pesa il fallimento
	var mission := { "type": type, "cycles_left": MISSION_DEADLINE, "progress": 0, "region": GameState.home_region }
	match type:
		MissionType.PROTEGGI:
			var ids: Array = GameState.regions.keys()
			mission["region"] = ids[roll_region if roll_region >= 0 else randi() % ids.size()]
			mission["text"] = "Proteggi %s: Panico sotto %d alla scadenza" % [region_name(mission["region"]), PROTECT_TARGET]
		MissionType.VINCI:
			mission["text"] = "Vinci il prossimo scontro"
		MissionType.CATTURA:
			mission["text"] = "Cattura un alieno vivo: vinci il prossimo scontro senza usare il Colpo Finale" + (", o consegna un prigioniero" if Prison.room() != null else "")
		MissionType.CALMA:
			mission["text"] = "Mantieni il Panico medio sotto %d fino alla scadenza" % CALM_TARGET
	GameState.mission = mission


## Missioni che si decidono al prossimo scontro, senza scadenza a tempo.
static func decided_by_fight(type: int) -> bool:
	return type in [MissionType.VINCI, MissionType.CATTURA]


## Uno scontro concluso: chiude le missioni che dipendono dagli scontri.
## Ritorna il testo dell'esito se la missione si è conclusa.
static func on_combat_for_mission(victory: bool, command_log: Dictionary) -> String:
	var mission: Dictionary = GameState.mission
	if mission.is_empty():
		return ""
	match mission["type"]:
		MissionType.VINCI:
			return _complete_mission(victory)
		MissionType.CATTURA:
			return _complete_mission(victory and not command_log.has("colpo_finale"))
	return ""


## Un alieno vivo consegnato all'ONU: se era quello che aveva chiesto la missione è compiuta. Ritorna il testo.
static func deliver_alien() -> String:
	return _complete_mission(true) if GameState.mission.get("type", -1) == MissionType.CATTURA else ""


static func _complete_mission(success: bool) -> String:
	var text: String = GameState.mission["text"]
	var region: String = GameState.mission.get("region", GameState.home_region)
	var key := "mission_%s_%s" % [MissionType.keys()[GameState.mission["type"]].to_lower(), "ok" if success else "ko"]
	GameState.stats[key] = GameState.stats.get(key, 0) + 1
	GameState.mission = {}
	GameState.mission_timer = MISSION_INTERVAL
	if success:
		for res in MISSION_REWARD:
			GameState.resources[res] += MISSION_REWARD[res]
		var scrap := ResearchManager.add_scrap(EnemyManager.current_level())
		GameState.resources_changed.emit()
		return "🇺🇳 Missione ONU compiuta (%s): +%d💰, +%d💾, %s." % [text, MISSION_REWARD["fondi"],
			MISSION_REWARD["dati"], ResearchManager.scrap_name(scrap)]
	modify_panic(region, MISSION_PENALTY, "missioni fallite")
	return "🇺🇳 Missione ONU fallita (%s): Panico +%d in %s." % [text, MISSION_PENALTY, region_name(region)]


# --- Fortezza Itinerante ---

static func can_travel() -> bool:
	return GameState.base_type == GameData.BaseType.FORTEZZA_ITINERANTE and GameState.base_travel.is_empty()


static func is_travelling() -> bool:
	return not GameState.base_travel.is_empty()


## La Fortezza parte verso un'altra regione: costa Energia e per un minuto non si lancia.
static func move_base(region_id: String) -> bool:
	if not can_travel() or region_id == GameState.home_region or not GameState.regions.has(region_id):
		return false
	if GameState.resources["energia"] < TRAVEL_ENERGY:
		return false
	GameState.resources["energia"] -= TRAVEL_ENERGY
	GameState.base_travel = { "to": region_id, "cycles_left": TRAVEL_CYCLES }
	GameState.resources_changed.emit()
	return true


# --- Ciclo ---

## Un ciclo di produzione. in_combat: durante uno scontro il conto alla rovescia si ferma.
## Ritorna { attack_started, undefended: testo, mission: testo, arrived: nome, funding_cut }.
func on_cycle(in_combat: bool, roll: float = randf()) -> Dictionary:
	var report := { "attack_started": false, "undefended": "", "mission": "", "arrived": "", "funding_cut": false,
		"final_missed": false }
	if not is_active():
		return report

	# Il tempo calma lentamente il Panico
	_calm_cycles += 1
	if _calm_cycles >= CALM_PERIOD:
		_calm_cycles = 0
		for id in GameState.regions:
			modify_panic(id, -1, "calma")

	# Attacchi: allarme e conto alla rovescia
	if is_alarm():
		if not in_combat:
			GameState.attack["countdown"] -= 1
			if GameState.attack["countdown"] <= 0 and FinalAssault.is_ours():
				call_off()       # un assalto finale scelto da noi e mai partito: nessuna conseguenza
			elif GameState.attack["countdown"] <= 0:
				# Atto III: l'assalto finale non lanciato in tempo significa invasione
				report["final_missed"] = GameState.attack.get("final", false)
				GameState.attack["defending"] = ""
				report["undefended"] = resolve_attack(false)
				# Allarme lasciato scadere: lo scontro da vincere è perso
				if decided_by_fight(GameState.mission.get("type", -1)):
					report["mission"] = _complete_mission(false)
	else:
		GameState.attack_timer -= 1
		if GameState.attack_timer <= 0:
			start_attack([], roll)
			StoryManager.on_alarm()
			report["attack_started"] = true

	# Consiglio ONU
	if GameState.mission.is_empty():
		GameState.mission_timer -= 1
		if GameState.mission_timer <= 0:
			start_mission()
			report["mission"] = "🇺🇳 Nuova missione del Consiglio ONU: %s (%s)." % [GameState.mission["text"],
				"al prossimo scontro" if decided_by_fight(GameState.mission["type"])
				else "%d s" % (MISSION_DEADLINE * ResourceManager.BASE_PRODUCTION_INTERVAL)]
	elif not decided_by_fight(GameState.mission["type"]):
		GameState.mission["cycles_left"] -= 1
		if GameState.mission["cycles_left"] <= 0:
			report["mission"] = _complete_mission(_mission_met_at_deadline())

	# Fortezza in viaggio
	if is_travelling():
		GameState.base_travel["cycles_left"] -= 1
		if GameState.base_travel["cycles_left"] <= 0:
			GameState.home_region = GameState.base_travel["to"]
			GameState.base_travel = {}
			report["arrived"] = region_name(GameState.home_region)

	report["funding_cut"] = all_withdrawn()
	return report


## Missioni che si valutano alla scadenza (le altre falliscono se non già compiute).
func _mission_met_at_deadline() -> bool:
	match GameState.mission["type"]:
		MissionType.PROTEGGI:
			return GameState.regions[GameState.mission["region"]]["panic"] < PROTECT_TARGET
		MissionType.CALMA:
			return average_panic() < CALM_TARGET
	return false
