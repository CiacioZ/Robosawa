# research_manager.gd - Reverse engineering e albero tecnologico (GDD §6.2)
# Sconfiggi Mostro → Raccogli Rottame → Analisi in Laboratorio → Sblocco Tecnologia.
# Ogni vittoria lascia un rottame (tipo casuale, livello del nemico). Ogni Laboratorio
# analizza un rottame alla volta per sbloccare una tecnologia del suo ramo: serve un
# rottame del tipo giusto e di livello sufficiente, i Dati e i prerequisiti. La durata
# dipende dal grado e dai Tecnici di Laboratorio presenti (statistica "analisi").
# Stato in GameState: techs (sbloccate), scraps (inventario), research (lab → analisi).
class_name ResearchManager
extends Node

## Avanzamento extra per ciclo: analisi totale dei Tecnici nel Laboratorio / ANALYSIS_DIVISOR
const ANALYSIS_DIVISOR := 10.0

signal tech_completed(tech_id: String)


static func has(tech_id: String) -> bool:
	return tech_id in GameState.techs


## Rottame lasciato dal Boss sconfitto: tipo casuale, livello del nemico.
static func add_scrap(level: int, branch: int = -1) -> Dictionary:
	if branch < 0:
		branch = randi() % TechData.Branch.size()
	var scrap := { "type": branch, "level": level }
	GameState.scraps.append(scrap)
	return scrap


static func scrap_name(scrap: Dictionary) -> String:
	return "rottame %s Lv%d" % [TechData.SCRAP_NAMES[scrap["type"]], scrap["level"]]


## Il rottame meno prezioso che basta per la tecnologia (indice in GameState.scraps, -1 se nessuno).
static func _best_scrap(tech_id: String) -> int:
	var tech: Dictionary = TechData.TECHS[tech_id]
	var best := -1
	for i in range(GameState.scraps.size()):
		var scrap: Dictionary = GameState.scraps[i]
		if scrap["type"] != tech["branch"] or scrap["level"] < TechData.get_scrap_level(tech_id):
			continue
		if best == -1 or scrap["level"] < GameState.scraps[best]["level"]:
			best = i
	return best


static func is_in_progress(tech_id: String) -> bool:
	for lab_id in GameState.research:
		if GameState.research[lab_id]["tech"] == tech_id:
			return true
	return false


## Laboratori accesi, alimentati e liberi.
static func free_labs() -> Array:
	var labs := []
	for room in GameState.base_graph.nodes.values():
		if room.type == RoomData.RoomType.LABORATORIO and room.is_active and room.powered \
				and StaffRules.is_staffed(room) and not GameState.research.has(room.id):
			labs.append(room.id)
	return labs


## Perché una tecnologia non si può avviare ("" se si può).
static func blocker(tech_id: String) -> String:
	var tech: Dictionary = TechData.TECHS[tech_id]
	if not TechData.is_available(tech_id):
		return "Solo con la Tesi %s" % GameData.ENERGY_NAMES[TechData.thesis_of(tech_id)]
	if has(tech_id):
		return "Già sbloccata"
	if is_in_progress(tech_id):
		return "In analisi"
	for req in tech["requires"]:
		if not has(req):
			return "Richiede %s" % TechData.TECHS[req]["name"]
	if _best_scrap(tech_id) == -1:
		return "Serve un %s" % scrap_name({ "type": tech["branch"], "level": TechData.get_scrap_level(tech_id) }) \
			+ ("" if TechData.get_scrap_level(tech_id) == 1 else " o superiore")
	if GameState.resources.get("dati", 0) < TechData.get_dati_cost(tech_id):
		return "Servono %d💾" % TechData.get_dati_cost(tech_id)
	if free_labs().is_empty():
		return "Nessun Laboratorio libero, alimentato e con un Tecnico di Laboratorio"
	return ""


## Avvia l'analisi nel primo Laboratorio libero (o in lab_id): consuma rottame e Dati.
static func start(tech_id: String, lab_id: int = -1) -> bool:
	if blocker(tech_id) != "":
		return false
	var labs := free_labs()
	if lab_id == -1:
		lab_id = labs[0]
	elif lab_id not in labs:
		return false
	var scrap: Dictionary = GameState.scraps[_best_scrap(tech_id)]
	GameState.scraps.erase(scrap)
	GameState.resources["dati"] -= TechData.get_dati_cost(tech_id)
	GameState.research[lab_id] = { "tech": tech_id, "progress": 0.0, "scrap": scrap }
	GameState.resources_changed.emit()
	return true


## Avanzamento per ciclo in un Laboratorio: 1 + analisi dei Tecnici presenti / 10.
static func lab_speed(lab_id: int) -> float:
	var speed := 1.0
	for s in GameState.staff:
		if s.assigned_room_id == lab_id and s.role == StaffData.Role.TECNICO_LABORATORIO:
			speed += s.stats.get("analisi", 0) / ANALYSIS_DIVISOR * s.get_work_efficiency()
	# Con gli orari il Laboratorio lavora meno ore, ma più in fretta
	return speed * (Schedule.SHIFT_YIELD if Schedule.enforced else 1.0)


## Frazione completata di un'analisi (0-1).
static func progress_ratio(lab_id: int) -> float:
	var entry: Dictionary = GameState.research[lab_id]
	return minf(entry["progress"] / TechData.get_cycles(entry["tech"]), 1.0)


## Un ciclo: avanzano le analisi nei Laboratori che lavorano. Se un Laboratorio non
## esiste più, l'analisi si annulla e il rottame torna in inventario.
## Ritorna le tecnologie completate in questo ciclo.
func on_cycle() -> Array:
	var completed := []
	for lab_id in GameState.research.keys():
		var entry: Dictionary = GameState.research[lab_id]
		var lab: RoomData = GameState.base_graph.nodes.get(lab_id)
		if lab == null or lab.type != RoomData.RoomType.LABORATORIO:
			GameState.scraps.append(entry["scrap"])
			GameState.research.erase(lab_id)
			continue
		if not lab.is_active or not lab.powered or lab.infested or lab.flooded or lab.breached or lab.invaded \
				or not StaffRules.is_manned(lab):
			continue
		entry["progress"] += lab_speed(lab_id)
		if entry["progress"] >= TechData.get_cycles(entry["tech"]):
			GameState.research.erase(lab_id)
			unlock(entry["tech"])
			completed.append(entry["tech"])
	return completed


## Sblocca una tecnologia e applica gli effetti immediati.
func unlock(tech_id: String) -> void:
	if has(tech_id):
		return
	apply_unlock(tech_id)
	tech_completed.emit(tech_id)
	GameState.staff_changed.emit()
	GameState.room_changed.emit()


## Aggiunge la tecnologia e i suoi effetti immediati (anche per la Nuova partita+).
## Le tecnologie di un'altra Tesi non passano (Nuova partita+ con una Tesi diversa).
static func apply_unlock(tech_id: String) -> void:
	if has(tech_id) or not TechData.is_available(tech_id):
		return
	GameState.techs.append(tech_id)
	var robot: RobotData = GameState.robot
	match tech_id:
		"corazza":
			if robot != null:
				robot.max_hp += 25
				robot.hp = robot.max_hp
		"telaio":
			if robot != null:
				robot.attacco += 2
				robot.difesa += 2
				robot.velocita += 2
		"cavi_schermati":
			for edge in GameState.base_graph.edges:
				var bonus := int(edge["max_hp"] * 0.5)
				edge["max_hp"] += bonus
				edge["hp"] += bonus
