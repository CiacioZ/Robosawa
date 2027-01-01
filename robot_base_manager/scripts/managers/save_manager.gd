# save_manager.gd - Serializzazione e deserializzazione dello stato di gioco
class_name SaveManager
extends Node

## Salvataggio automatico, una partita per file (2026-11-21): ogni partita nuova ha il suo
## file in SAVES_DIR (GameState.save_slot) e la vista lo riscrive da sola mentre si gioca.
## Il menu principale li elenca (list_saves) per caricarli o eliminarli.
const SAVES_DIR := "user://saves"
## Il vecchio slot unico: se esiste entra nell'elenco come una partita qualsiasi
const SAVE_PATH := "user://savegame.json"
## Cartelle in uso (i test ne usano di loro, per non toccare le partite vere)
static var saves_dir := SAVES_DIR
static var old_save_path := SAVE_PATH
## Versione del formato: la 2 usa Tesi, Biomi, Archetipi e risorse del GDD, la 3 la
## vista in sezione (posizione delle stanze, scavi, corridoi, scale e ascensori).
## I salvataggi precedenti non sono convertibili e vengono rifiutati.
const SAVE_VERSION := 3
## Quanto costavano fusibile e UPS di stanza, tolti il 2026-12-28
const OLD_FUSE_COST := 10
const OLD_UPS_METAL := 25
const OLD_UPS_DATA := 10
const OLD_VERSION_MESSAGE := "Il salvataggio è di una versione precedente del gioco e non può essere caricato"


## Vero se c'è almeno una partita salvata da poter continuare.
static func has_save() -> bool:
	return not list_saves().is_empty()


## Percorso del file per una partita nuova (non ancora scritto).
static func new_slot_path() -> String:
	DirAccess.make_dir_recursive_absolute(saves_dir)
	var stamp := int(Time.get_unix_time_from_system())
	var path := "%s/partita_%d.json" % [saves_dir, stamp]
	var n := 2
	while FileAccess.file_exists(path):
		path = "%s/partita_%d_%d.json" % [saves_dir, stamp, n]
		n += 1
	return path


## Le partite salvate, dalla più recente: { path, professor, energy, base, archetype,
## act, minutes, saved_at, ok } (ok = false se il file è danneggiato o troppo vecchio).
static func list_saves() -> Array[Dictionary]:
	_adopt_old_save()
	var result: Array[Dictionary] = []
	var dir := DirAccess.open(saves_dir)
	if dir == null:
		return result
	for file_name in dir.get_files():
		if file_name.get_extension() == "json":
			result.append(read_summary("%s/%s" % [saves_dir, file_name]))
	result.sort_custom(func(a, b): return a["saved_at"] > b["saved_at"])
	return result


## Il riassunto di un salvataggio per l'elenco del menu.
static func read_summary(path: String) -> Dictionary:
	var summary := { "path": path, "professor": "", "energy": -1, "base": -1, "archetype": -1,
		"act": 1, "minutes": 0, "saved_at": FileAccess.get_modified_time(path), "ok": false }
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return summary
	var data = json.data
	if not data is Dictionary or int(data.get("version", 1)) < SAVE_VERSION:
		return summary
	var meta: Dictionary = data.get("meta", {})
	summary["professor"] = str(data.get("professor_name", ""))
	summary["energy"] = int(data.get("energy_type", -1))
	summary["base"] = int(data.get("base_type", -1))
	summary["archetype"] = int(data.get("robot_archetype", -1))
	summary["act"] = int(data.get("story", {}).get("act", 1))
	summary["minutes"] = int(int(data.get("stats", {}).get("cycles", 0)) * ResourceManager.BASE_PRODUCTION_INTERVAL / 60.0)
	summary["saved_at"] = int(meta.get("saved_at", summary["saved_at"]))
	summary["ok"] = true
	return summary


## Elimina una partita salvata.
static func delete_save(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


## Il vecchio slot unico (prima del salvataggio automatico) passa nella cartella.
static func _adopt_old_save() -> void:
	if not FileAccess.file_exists(old_save_path):
		return
	DirAccess.make_dir_recursive_absolute(saves_dir)
	var target := "%s/partita_%d.json" % [saves_dir, FileAccess.get_modified_time(old_save_path)]
	if not FileAccess.file_exists(target):
		DirAccess.rename_absolute(old_save_path, target)


## Salva lo stato di gioco su file JSON (Req 7.1). Scrive prima un file temporaneo e poi
## lo mette al posto del vecchio: se il gioco si chiude a metà, il salvataggio resta intero.
func save_game(path: String) -> Error:
	var data := serialize_state()
	var json_string := JSON.stringify(data, "\t")
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()

	file.store_string(json_string)
	file.close()
	return DirAccess.rename_absolute(temp, path)


## Carica lo stato di gioco da file JSON (Req 7.2).
func load_game(path: String) -> Error:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return FileAccess.get_open_error()

	var json_string := file.get_as_text()
	file.close()

	var json := JSON.new()
	var parse_result := json.parse(json_string)
	if parse_result != OK:
		return ERR_PARSE_ERROR  # File corrotto (Req 7.3)

	var data = json.data
	if not data is Dictionary:
		return ERR_PARSE_ERROR

	if int(data.get("version", 1)) < SAVE_VERSION:
		return ERR_FILE_UNRECOGNIZED

	if not deserialize_state(data):
		return ERR_INVALID_DATA

	return OK


## Serializza l'intero stato di gioco in un Dictionary (Req 7.1).
func serialize_state() -> Dictionary:
	var data := {}
	data["version"] = SAVE_VERSION
	data["meta"] = { "saved_at": int(Time.get_unix_time_from_system()) }

	# Configurazione
	data["professor_name"] = GameState.professor_name
	data["energy_type"] = GameState.energy_type
	data["base_type"] = GameState.base_type
	data["robot_archetype"] = GameState.robot_archetype
	data["tutorial_completed"] = GameState.tutorial_completed

	# Risorse
	data["resources"] = GameState.resources.duplicate()

	# Armonia e combattimento
	data["armonia"] = GameState.armonia
	data["sanita"] = GameState.sanita
	data["combat_count"] = GameState.combat_count
	data["hangar_priority"] = GameState.hangar_priority
	data["schedules"] = {}
	for role: int in GameState.schedules:
		data["schedules"][str(role)] = GameState.schedules[role].duplicate()
	data["day_cycle"] = GameState.day_cycle
	data["relations"] = GameState.relations.duplicate()
	data["techs"] = GameState.techs.duplicate()
	data["scraps"] = GameState.scraps.duplicate(true)
	data["research"] = GameState.research.duplicate(true)
	data["next_enemy"] = GameState.next_enemy.duplicate()
	data["tactics_history"] = GameState.tactics_history.duplicate(true)
	data["adaptations"] = GameState.adaptations.duplicate()
	data["story"] = GameState.story.duplicate()
	data["stats"] = GameState.stats.duplicate()
	data["event_log"] = GameState.event_log.duplicate(true)
	data["advice_seen"] = GameState.advice_seen.duplicate()
	data["bestiary"] = GameState.bestiary.duplicate(true)
	data["world"] = {
		"regions": GameState.regions.duplicate(true), "home_region": GameState.home_region,
		"attack": GameState.attack.duplicate(true), "attack_timer": GameState.attack_timer,
		"mission": GameState.mission.duplicate(), "mission_timer": GameState.mission_timer,
		"base_travel": GameState.base_travel.duplicate()
	}
	# Caselle e posizioni: in JSON si perderebbero i tipi
	data["raid"] = var_to_str(GameState.raid)
	data["raid_in"] = GameState.raid_in
	data["scorie"] = GameState.scorie
	data["storm_countdown"] = GameState.storm_countdown
	data["biomassa"] = GameState.biomassa
	data["gravity_cycles"] = GameState.gravity_cycles

	# Diverbi
	data["diverbi"] = []
	for d in GameState.diverbi:
		data["diverbi"].append(d.duplicate())

	# Personale
	data["staff"] = []
	for s in GameState.staff:
		data["staff"].append(_serialize_staff(s))

	data["support"] = GameState.support.duplicate(true)
	data["arms"] = GameState.arms.duplicate(true)
	data["parts"] = GameState.parts.duplicate(true)
	data["prison"] = GameState.prison.duplicate(true)
	data["tv"] = GameState.tv.duplicate(true)
	data["project"] = GameState.project.duplicate(true)

	# Robot
	if GameState.robot != null:
		data["robot"] = _serialize_robot(GameState.robot)
	else:
		data["robot"] = null

	# Grafo base
	if GameState.base_graph != null:
		data["base_graph"] = _serialize_graph(GameState.base_graph)
	else:
		data["base_graph"] = null

	return data


## Deserializza lo stato di gioco da un Dictionary (Req 7.2).
func deserialize_state(data: Dictionary) -> bool:
	if not data.has("resources") or not data.has("staff"):
		return false

	# Configurazione
	GameState.professor_name = data.get("professor_name", "")
	GameState.energy_type = data.get("energy_type", 0) as GameData.EnergyType
	GameState.base_type = data.get("base_type", 0) as GameData.BaseType
	GameState.robot_archetype = data.get("robot_archetype", 0) as GameData.RobotArchetype
	GameState.tutorial_completed = data.get("tutorial_completed", false)

	# Risorse
	var res_data = data.get("resources", {})
	GameState.resources = {}
	for key in res_data:
		# La produzione accumula frazioni (es. 2.5 Energia): restano decimali
		var amount := float(res_data[key])
		GameState.resources[key] = int(amount) if amount == floorf(amount) else amount

	# Armonia e combattimento
	GameState.armonia = int(data.get("armonia", 50))
	GameState.sanita = int(data.get("sanita", GameState.STARTING_SANITA))
	GameState.combat_count = int(data.get("combat_count", 0))
	GameState.hangar_priority = data.get("hangar_priority", false)
	GameState.schedules = Schedule.new_schedules()
	var schedules: Dictionary = data.get("schedules", {})
	for role: String in schedules:
		GameState.schedules[int(role)] = _read_schedule(schedules[role])
	GameState.day_cycle = int(data.get("day_cycle", 0))
	GameState.relations = {}
	var relations_data: Dictionary = data.get("relations", {})
	for key in relations_data:
		GameState.relations[key] = int(relations_data[key])
	GameState.techs = []
	for t in data.get("techs", []):
		GameState.techs.append(str(t))
	GameState.scraps = []
	for scrap in data.get("scraps", []):
		GameState.scraps.append({ "type": int(scrap["type"]), "level": int(scrap["level"]) })
	GameState.next_enemy = _read_enemy(data.get("next_enemy", {}))
	GameState.tactics_history = []
	for combat in data.get("tactics_history", []):
		var log := {}
		for cmd in combat:
			log[cmd] = int(combat[cmd])
		GameState.tactics_history.append(log)
	GameState.adaptations = []
	for a in data.get("adaptations", []):
		GameState.adaptations.append(str(a))
	_deserialize_world(data.get("world", {}))
	var raid: Variant = str_to_var(str(data.get("raid", "{}")))
	GameState.raid = raid if raid is Dictionary else {}
	GameState.patrols = {}
	GameState.raid_in = int(data.get("raid_in", RaidManager.EVERY[0]))
	# Trama e statistiche: i numeri tornano interi, i flag booleani
	GameState.story = StoryManager.new_story()
	var story: Dictionary = data.get("story", {})
	for key in story:
		var value = story[key]
		GameState.story[key] = int(value) if value is float else value
	# Fino al 2026-12-30 il Rivale e il suo Robot si chiamavano sempre allo stesso modo
	if not story.has("rival_name"):
		GameState.story.merge(StoryData.OLD_NAMES, true)
	if not story.is_empty() and not story.has("fight_weight"):
		StoryManager.convert_old_pace()
	GameState.stats = StoryManager.new_stats()
	var stats: Dictionary = data.get("stats", {})
	for key in stats:
		GameState.stats[key] = int(stats[key])
	# Registro degli eventi (assente nei salvataggi più vecchi)
	GameState.event_log = []
	GameState.advice_seen = data.get("advice_seen", [])
	GameState.bestiary = data.get("bestiary", {})
	for entry in data.get("event_log", []):
		if entry is Dictionary:
			GameState.event_log.append({ "cycle": int(entry.get("cycle", 0)), "text": str(entry.get("text", "")) })
	# In JSON le chiavi sono stringhe: gli ID dei Laboratori tornano interi
	GameState.research = {}
	var research_data: Dictionary = data.get("research", {})
	for lab_id in research_data:
		var entry: Dictionary = research_data[lab_id]
		GameState.research[int(lab_id)] = { "tech": str(entry["tech"]), "progress": float(entry["progress"]),
			"scrap": { "type": int(entry["scrap"]["type"]), "level": int(entry["scrap"]["level"]) } }
	GameState.scorie = int(data.get("scorie", 0))
	GameState.storm_countdown = int(data.get("storm_countdown", -1))
	GameState.biomassa = int(data.get("biomassa", 0))
	GameState.gravity_cycles = int(data.get("gravity_cycles", 0))

	# Diverbi
	GameState.diverbi = []
	var diverbi_data = data.get("diverbi", [])
	for d in diverbi_data:
		var diverbio := {}
		for key in d:
			# JSON legge ogni numero come float: ID e contatori tornano interi
			var value = d[key]
			diverbio[key] = int(value) if value is float else value
		GameState.diverbi.append(diverbio)

	# Personale
	GameState.staff = []
	var staff_data = data.get("staff", [])
	for s_data in staff_data:
		var staff := _deserialize_staff(s_data)
		if staff != null:
			GameState.staff.append(staff)

	# Robot
	var robot_data = data.get("robot", null)
	if robot_data != null and robot_data is Dictionary:
		GameState.robot = _deserialize_robot(robot_data)
	else:
		GameState.robot = null

	_deserialize_support(data.get("support", {}))
	GameState.arms = Armory.from_save(data.get("arms", {}))
	GameState.parts = SpareParts.from_save(data.get("parts", {}))
	GameState.prison = Prison.from_save(data.get("prison", {}))
	GameState.tv = LiveShow.from_save(data.get("tv", {}))

	# Grafo base
	var graph_data = data.get("base_graph", null)
	if graph_data != null and graph_data is Dictionary:
		GameState.base_graph = _deserialize_graph(graph_data)
		# La Fortezza è tutta scavata: vale anche per le caselle aggiunte dopo il salvataggio
		if GameState.base_type == GameData.BaseType.FORTEZZA_ITINERANTE:
			GameState.base_graph.excavated.merge(BaseLayout.initial_excavation(GameState.base_type))
		# Prima dell'impianto elettrico la corrente passava da porte e corridoi
		if Wiring.required and not graph_data.has("wires"):
			Wiring.convert_old_base()
		_refund_room_protections(graph_data)
		# Prima dei pozzi di lancio c'era un Hangar solo per tutti
		if LaunchBays.required:
			var added := LaunchBays.convert_old_base()
			if added > 0:
				GameState.log_event("Ogni navicella ora ha il suo hangar, con un pozzo di lancio che sale in superficie. %s gratis: %s." % [
					"Costruito" if added == 1 else "Costruiti", "1 hangar" if added == 1 else "%d hangar" % added])
			# L'Arma a Chiamata ora la porta la navicella di supporto
			if not data.has("support") and SupportShip.convert_old_base():
				GameState.log_event("🚀 L'Arma a Chiamata ora la porta la navicella di supporto. Il suo hangar è costruito, gratis: affidale un Pilota in più dal pannello del Robot.")
	else:
		GameState.base_graph = BaseGraph.new()
	_deserialize_project(data.get("project", {}))
	# Prima degli orari lavoravano tutti insieme
	if not data.has("schedules"):
		Schedule.deal_shifts()

	return true


## Fusibili e UPS stavano nelle stanze: ora il fusibile si mette sulla scatola e protegge un ramo
## intero, al posto degli UPS ci sono gli Accumulatori. Quelli già comprati si rimborsano.
func _refund_room_protections(graph_data: Dictionary) -> void:
	var leghe := 0
	var dati := 0
	for room: Dictionary in graph_data.get("nodes", {}).values():
		if room.get("has_fuse", false):
			leghe += OLD_FUSE_COST
		if room.get("has_ups", false):
			leghe += OLD_UPS_METAL
			dati += OLD_UPS_DATA
	if leghe == 0:
		return
	GameState.resources["leghe"] += leghe
	GameState.resources["dati"] += dati
	GameState.log_event("I fusibili ora si mettono sulle scatole dell'impianto (E), e gli UPS non servono più: ci sono gli Accumulatori. Quelli delle stanze sono rimborsati, +%d⚙️%s" % [
		leghe, " +%d💾" % dati if dati > 0 else ""])


## Navicella di supporto: in JSON i numeri tornano float.
func _deserialize_support(data: Dictionary) -> void:
	GameState.support = SupportShip.blank()
	if data.is_empty():
		return
	GameState.support["pilot"] = int(data.get("pilot", -1))
	for key: String in ["first", "fly"]:
		GameState.support[key] = bool(data.get(key, GameState.support[key]))
	GameState.support["launcher"] = str(data.get("launcher", ""))
	var hold: Array = data.get("hold", [])
	for i in mini(hold.size(), SupportShip.MAX_HOLD):
		GameState.support["hold"][i] = str(hold[i]) if SupportShip.LOADS.has(str(hold[i])) else ""
	for key: String in ["stock", "work"]:
		for id: String in data.get(key, {}):
			if SupportShip.LOADS.has(id):
				GameState.support[key][id] = int(data[key][id])


## Il Progetto Finale: in JSON i numeri tornano float. Prima del 2026-12-30 le fasi stavano nella trama.
func _deserialize_project(data: Dictionary) -> void:
	GameState.project = FinalProject.blank()
	if data.is_empty():
		FinalProject.convert_old_story(GameState.story)
	for key: String in FinalProject.blank():
		match typeof(GameState.project[key]):
			TYPE_INT:
				GameState.project[key] = int(data.get(key, GameState.project[key]))
			TYPE_BOOL:
				GameState.project[key] = bool(data.get(key, GameState.project[key]))
			TYPE_STRING:
				GameState.project[key] = str(data.get(key, GameState.project[key]))
	if not data.get("general", {}).is_empty():
		GameState.project["general"] = { "family": str(data["general"]["family"]), "species": data["general"]["species"].map(func(t): return str(t)) }
	for key: String in ["project_stage", "project_progress", "project_active"]:
		GameState.story.erase(key)
	# Il prossimo nemico è il Generale, tranne quando l'attacco in corso era cominciato prima di lui
	if FinalProject.waits_for_general() and (not WorldManager.is_alarm() or GameState.attack.get("general", false)):
		EnemyManager.plan_next()
	FinalProject.set_load()


## Un nemico pianificato ({} se non c'è): in JSON il livello torna float.
func _read_enemy(enemy: Dictionary) -> Dictionary:
	return {} if enemy.is_empty() else { "family": str(enemy["family"]), "name": str(enemy["name"]),
		"nemesis": bool(enemy["nemesis"]), "ability": str(enemy["ability"]), "level": int(enemy["level"]) }


## Mappa del mondo: in JSON i numeri tornano float, le liste vanno ricostruite.
func _deserialize_world(world: Dictionary) -> void:
	GameState.regions = {}
	var regions: Dictionary = world.get("regions", {})
	for id in regions:
		GameState.regions[id] = { "panic": int(regions[id]["panic"]), "withdrawn": bool(regions[id]["withdrawn"]) }
	GameState.home_region = str(world.get("home_region", ""))
	GameState.attack = {}
	var attack: Dictionary = world.get("attack", {})
	if not attack.is_empty():
		GameState.attack = { "targets": attack["targets"].map(func(t): return str(t)),
			"countdown": int(attack["countdown"]), "defending": str(attack["defending"]) }
		# Flag della trama sull'allarme (Black Robot presente, duello, assalto finale)
		for flag in ["rival", "duel", "final", "general", "live"]:
			if attack.has(flag):
				GameState.attack[flag] = bool(attack[flag])
		if attack.has("ally"):
			GameState.attack["ally"] = str(attack["ally"])
		if attack.has("arms"):      # le armi montate quando è suonato l'allarme (Armory.delay)
			GameState.attack["arms"] = attack["arms"]
		# Due città, due mostri (dal 2026-12-31: prima era lo stesso dappertutto)
		var enemies: Dictionary = attack.get("enemies", {})
		if not enemies.is_empty():
			GameState.attack["enemies"] = {}
			for region: String in enemies:
				GameState.attack["enemies"][region] = _read_enemy(enemies[region])
	GameState.attack_timer = int(world.get("attack_timer", WorldManager.ATTACK_INTERVAL))
	GameState.mission = {}
	var mission: Dictionary = world.get("mission", {})
	if not mission.is_empty():
		GameState.mission = { "type": int(mission["type"]), "cycles_left": int(mission["cycles_left"]),
			"progress": int(mission["progress"]), "text": str(mission["text"]) }
		if mission.has("region"):
			GameState.mission["region"] = str(mission["region"])
	GameState.mission_timer = int(world.get("mission_timer", WorldManager.MISSION_INTERVAL))
	GameState.base_travel = {}
	var travel: Dictionary = world.get("base_travel", {})
	if not travel.is_empty():
		GameState.base_travel = { "to": str(travel["to"]), "cycles_left": int(travel["cycles_left"]) }


## Un orario letto da un salvataggio: ore intere, mai più di quelle libere.
static func _read_schedule(data: Dictionary) -> Dictionary:
	var hours := {}
	for task: String in [Schedule.SLEEP, Schedule.PLAY, Schedule.STUDY]:
		hours[task] = clampi(int(data.get(task, Schedule.DEFAULT[task])), 0, Schedule.FREE_HOURS)
	return Schedule.fitted(hours)


## Serializza un membro del personale.
func _serialize_staff(staff: StaffData) -> Dictionary:
	return {
		"id": staff.id,
		"name": staff.name,
		"face": staff.face,
		"role": staff.role,
		"stats": staff.stats.duplicate(),
		"primary_trait": staff.primary_trait,
		"secondary_trait": staff.secondary_trait,
		"primary_trait_discovered": staff.primary_trait_discovered,
		"secondary_trait_discovered": staff.secondary_trait_discovered,
		"work_cycles": staff.work_cycles,
		"assigned_room_id": staff.assigned_room_id,
		"post_room_id": staff.post_room_id,
		"on_break": staff.on_break,
		"by_hand": staff.by_hand,
		"collapsed": staff.collapsed,
		"night_shift": staff.night_shift,
		"schedule": staff.schedule.duplicate(),
		"focus": staff.focus,
		"training": staff.training.duplicate(),
		"assigned_to_robot": staff.assigned_to_robot,
		"salute": staff.salute,
		"stanchezza": staff.stanchezza,
		"stress": staff.stress,
		"mad": staff.mad,
		"room_cycles": staff.room_cycles,
		"lealta": staff.lealta,
		"salary_bonus": staff.salary_bonus,
		"raise_promises": staff.raise_promises,
		"raise_cooldown": staff.raise_cooldown,
		"trauma": staff.trauma,
		"catatonic_cycles": staff.catatonic_cycles,
		"experience": staff.experience,
		"promotions": staff.promotions
	}


## Deserializza un membro del personale.
func _deserialize_staff(data: Dictionary) -> StaffData:
	var s := StaffData.new()
	s.id = int(data.get("id", 0))
	s.name = str(data.get("name", ""))
	s.face = int(data.get("face", -1))
	s.role = int(data.get("role", 0)) as StaffData.Role
	var stats_data = data.get("stats", {})
	s.stats = {}
	for key in stats_data:
		s.stats[key] = int(stats_data[key])
	s.primary_trait = int(data.get("primary_trait", 0)) as StaffData.Trait
	s.secondary_trait = int(data.get("secondary_trait", 1)) as StaffData.Trait
	s.primary_trait_discovered = data.get("primary_trait_discovered", false)
	s.secondary_trait_discovered = data.get("secondary_trait_discovered", false)
	s.work_cycles = int(data.get("work_cycles", 0))
	s.assigned_room_id = int(data.get("assigned_room_id", -1))
	# Salvataggi precedenti ai turni: il posto è la stanza in cui si trovava
	s.post_room_id = int(data.get("post_room_id", s.assigned_room_id))
	s.on_break = int(data.get("on_break", 0))
	s.by_hand = data.get("by_hand", false)
	s.collapsed = data.get("collapsed", false)
	s.night_shift = data.get("night_shift", false)
	var schedule: Dictionary = data.get("schedule", {})
	if not schedule.is_empty():
		s.schedule = _read_schedule(schedule)
	s.focus = str(data.get("focus", ""))
	var training: Dictionary = data.get("training", {})
	for stat: String in training:
		s.training[stat] = int(training[stat])
	s.assigned_to_robot = data.get("assigned_to_robot", false)
	s.salute = int(data.get("salute", 100))
	s.stanchezza = int(data.get("stanchezza", 0))
	s.stress = int(data.get("stress", 0))
	s.mad = data.get("mad", false)
	s.room_cycles = int(data.get("room_cycles", 0))
	s.lealta = int(data.get("lealta", 50))
	s.salary_bonus = int(data.get("salary_bonus", 0))
	s.raise_promises = int(data.get("raise_promises", 0))
	s.raise_cooldown = int(data.get("raise_cooldown", 0))
	s.trauma = int(data.get("trauma", 0))
	s.experience = int(data.get("experience", 0))
	s.promotions = int(data.get("promotions", 0))
	s.catatonic_cycles = int(data.get("catatonic_cycles", 0))
	return s


## Serializza il Robot.
func _serialize_robot(robot: RobotData) -> Dictionary:
	return {
		"archetype": robot.archetype,
		"attacco": robot.attacco,
		"difesa": robot.difesa,
		"velocita": robot.velocita,
		"hp": robot.hp,
		"max_hp": robot.max_hp,
		"assigned_pilots": robot.assigned_pilots.duplicate(),
		"pilot_slots": robot.pilot_slots,
		"parts": robot.elements().duplicate(true)
	}


## Deserializza il Robot.
func _deserialize_robot(data: Dictionary) -> RobotData:
	var r := RobotData.new()
	r.archetype = int(data.get("archetype", 0)) as GameData.RobotArchetype
	r.attacco = int(data.get("attacco", 5))
	r.difesa = int(data.get("difesa", 5))
	r.velocita = int(data.get("velocita", 5))
	r.hp = int(data.get("hp", 100))
	r.max_hp = int(data.get("max_hp", 100))
	r.pilot_slots = int(data.get("pilot_slots", 0))
	for p: Dictionary in data.get("parts", []):
		r.parts.append({ "name": str(p["name"]), "hp": int(p["hp"]), "max_hp": int(p["max_hp"]) })
	var pilots_data = data.get("assigned_pilots", [])
	r.assigned_pilots = []
	for p in pilots_data:
		r.assigned_pilots.append(int(p))
	return r


## Serializza il grafo della base.
func _serialize_graph(graph: BaseGraph) -> Dictionary:
	var nodes_data := {}
	for id in graph.nodes:
		var room: RoomData = graph.nodes[id]
		nodes_data[str(id)] = {
			"id": room.id,
			"type": room.type,
			"level": room.level,
			"max_level": room.max_level,
			"hp": room.hp,
			"max_hp": room.max_hp,
			"position_x": room.position.x,
			"position_y": room.position.y,
			"assigned_staff": room.assigned_staff.duplicate(),
			"is_active": room.is_active,
			"damage_by": room.damage_by.duplicate(),
			"battery_charge": room.battery_charge,
			"polarity": room.polarity,
			"polarity_cooldown": room.polarity_cooldown,
			"infested": room.infested,
			"flooded": room.flooded,
			"breached": room.breached
		}
		if not room.shaft.is_empty():
			nodes_data[str(id)]["shaft"] = { "cells": room.shaft["cells"].map(func(c): return [c.x, c.y]),
				"dir": [room.shaft["dir"].x, room.shaft["dir"].y], "length": room.shaft["length"], "hp": room.shaft["hp"], "max_hp": room.shaft["max_hp"], "among": room.shaft["among"], "mend": room.shaft.get("mend", 0) }

	var edges_data := []
	for edge in graph.edges:
		edges_data.append({
			"from": edge["from"],
			"to": edge["to"],
			"type": edge["type"],
			"hp": edge["hp"],
			"max_hp": edge["max_hp"],
			"kind": edge.get("kind", BaseGraph.PORTA),
			"length": edge.get("length", 0),
			"cells": edge.get("cells", []).map(func(c): return [c.x, c.y]),
			"column": edge.get("column", -1)
		})

	var excavated_data := []
	for c in graph.excavated:
		excavated_data.append([c.x, c.y])

	var passages_data := []
	for c: Vector2i in graph.passages:
		var p: Dictionary = graph.passages[c]
		passages_data.append([c.x, c.y, p["kind"], p["hp"], p["max_hp"], p.get("mend", 0)])
	var rubble_data := []
	for c: Vector2i in graph.rubble:
		rubble_data.append([c.x, c.y, graph.rubble[c]])

	var wires_data := []
	for w: Vector3i in graph.wires:
		var wire: Dictionary = graph.wires[w]
		wires_data.append([w.x, w.y, w.z, wire["kind"], wire["hp"], wire["max_hp"]])
	var boxes_data := []
	for c: Vector2i in graph.boxes:
		var box: Dictionary = graph.boxes[c]
		boxes_data.append([c.x, c.y, box["on"], box["fuse"], box["blown"], box["priority"]])
	var defenses_data := []
	for c: Vector2i in graph.defenses:
		defenses_data.append([c.x, c.y, graph.defenses[c]["kind"], graph.defenses[c]["hp"]])

	return {
		"nodes": nodes_data,
		"edges": edges_data,
		"next_id": graph.next_id,
		"excavated": excavated_data,
		"passages": passages_data,
		"rubble": rubble_data,
		"wires": wires_data,
		"boxes": boxes_data,
		"defenses": defenses_data
	}


## Deserializza il grafo della base.
func _deserialize_graph(data: Dictionary) -> BaseGraph:
	var graph := BaseGraph.new()

	var nodes_data = data.get("nodes", {})
	for id_str in nodes_data:
		var room_data = nodes_data[id_str]
		var room := RoomData.new()
		room.id = int(room_data.get("id", 0))
		room.type = int(room_data.get("type", 0)) as RoomData.RoomType
		room.level = int(room_data.get("level", 1))
		room.max_level = int(room_data.get("max_level", 5))
		room.hp = int(room_data.get("hp", 100))
		room.max_hp = int(room_data.get("max_hp", 100))
		room.position = Vector2i(
			int(room_data.get("position_x", 0)),
			int(room_data.get("position_y", 0))
		)
		var staff_arr = room_data.get("assigned_staff", [])
		room.assigned_staff = []
		for s in staff_arr:
			room.assigned_staff.append(int(s))
		room.is_active = room_data.get("is_active", true)
		for cause: String in room_data.get("damage_by", {}):
			room.damage_by[cause] = int(room_data["damage_by"][cause])
		room.battery_charge = float(room_data.get("battery_charge", 0.0))
		room.polarity = int(room_data.get("polarity", 0))
		room.polarity_cooldown = int(room_data.get("polarity_cooldown", 0))
		room.infested = room_data.get("infested", false)
		room.flooded = room_data.get("flooded", false)
		room.breached = room_data.get("breached", false)
		var shaft: Dictionary = room_data.get("shaft", {})
		if not shaft.is_empty():
			var path: Array[Vector2i] = []
			for c: Array in shaft["cells"]:
				path.append(Vector2i(int(c[0]), int(c[1])))
			room.shaft = { "cells": path, "dir": Vector2i(int(shaft["dir"][0]), int(shaft["dir"][1])),
				"length": int(shaft["length"]), "hp": int(shaft["hp"]), "max_hp": int(shaft["max_hp"]), "among": int(shaft["among"]) }
			if int(shaft.get("mend", 0)) > 0:
				room.shaft["mend"] = int(shaft["mend"])
		graph.nodes[int(id_str)] = room

	var edges_data = data.get("edges", [])
	for edge_data in edges_data:
		var cells: Array[Vector2i] = []
		for c in edge_data.get("cells", []):
			cells.append(Vector2i(int(c[0]), int(c[1])))
		var edge := {
			"from": int(edge_data.get("from", 0)),
			"to": int(edge_data.get("to", 0)),
			"type": str(edge_data.get("type", "corridoio")),
			"hp": int(edge_data.get("hp", 30)),
			"max_hp": int(edge_data.get("max_hp", 30)),
			"kind": str(edge_data.get("kind", BaseGraph.PORTA)),
			"length": int(edge_data.get("length", 0)),
			"cells": cells,
			"column": int(edge_data.get("column", -1))
		}
		# Prima della rete (2026-12-28) un corridoio era un arco tra due stanze: ora sono caselle
		if edge["kind"] == BaseGraph.CORRIDOIO:
			for c in cells:
				graph.passages[c] = { "kind": BaseGraph.CORRIDOIO, "hp": edge["hp"], "max_hp": edge["max_hp"] }
			continue
		graph.edges.append(edge)
	for p in data.get("passages", []):
		var cell := Vector2i(int(p[0]), int(p[1]))
		graph.passages[cell] = { "kind": str(p[2]), "hp": int(p[3]), "max_hp": int(p[4]) }
		if int(p[5]) > 0:
			graph.passages[cell]["mend"] = int(p[5])
	for c in data.get("rubble", []):
		graph.rubble[Vector2i(int(c[0]), int(c[1]))] = int(c[2])
	for w in data.get("wires", []):
		graph.wires[Vector3i(int(w[0]), int(w[1]), int(w[2]))] = { "kind": str(w[3]), "hp": int(w[4]), "max_hp": int(w[5]) }
	for b in data.get("boxes", []):
		graph.boxes[Vector2i(int(b[0]), int(b[1]))] = { "on": bool(b[2]), "fuse": bool(b[3]), "blown": bool(b[4]), "priority": int(b[5]) }

	for d in data.get("defenses", []):
		var cell := Vector2i(int(d[0]), int(d[1]))
		graph.defenses[cell] = Defenses.create(str(d[2]))
		graph.defenses[cell]["hp"] = int(d[3])

	for c in data.get("excavated", []):
		graph.excavated[Vector2i(int(c[0]), int(c[1]))] = true

	graph.next_id = int(data.get("next_id", 0))
	return graph
