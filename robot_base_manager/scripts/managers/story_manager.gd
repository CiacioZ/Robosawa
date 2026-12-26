# story_manager.gd - Atti, Rivale, Progetto Finale e fine partita (GDD §6.4, §8)
# Atto I fino a ACT1_VICTORIES vittorie; Atto II con il Rivale e il suo Black Robot
# (a volte già sul posto all'allarme: lasciarlo fare o gareggiare; Gloria che a 100
# taglia il finanziamento) fino al duello; Atto III con il conto alla rovescia, il
# Progetto Finale della Tesi e l'assalto finale che decide il finale. Un assalto
# respinto costa Panico e si può ritentare finché il conto alla rovescia non finisce.
# Stato in GameState.story; statistiche della partita in GameState.stats.
class_name StoryManager
extends RefCounted

enum Fight { NORMAL, RACE, DUEL, FINAL }


static func new_story() -> Dictionary:
	return { "act": 1, "act2_combats": 0, "glory": 0, "rival": "none", "duel_pending": false,
		"countdown": 0, "project_stage": 0, "project_progress": 0.0, "project_active": false,
		"reactor_built": false, "had_pilot": false, "intro_pending": false, "fight": Fight.NORMAL, "ending": "",
		"fight_weight": StoryData.FIGHT_WEIGHT }


## Partite salvate quando gli scontri erano il doppio (fino al 2026-12-26): i contatori si
## dimezzano, così livello dei nemici e atti restano dov'erano.
static func convert_old_pace() -> void:
	var ratio := float(StoryData.FIGHT_WEIGHT)
	GameState.combat_count = ceili(GameState.combat_count / ratio)
	GameState.story["act2_combats"] = int(GameState.story["act2_combats"] / ratio)
	GameState.story["countdown"] = ceili(GameState.story["countdown"] / ratio)
	GameState.story["fight_weight"] = StoryData.FIGHT_WEIGHT


static func new_stats() -> Dictionary:
	return { "cycles": 0, "victories": 0, "defeats": 0, "regions_saved": 0, "staff_lost": 0 }


static func act() -> int:
	return GameState.story.get("act", 1)


static func fight() -> int:
	return GameState.story.get("fight", Fight.NORMAL)


# --- Atti ---

## Dopo uno scontro: avanza la trama. Ritorna la scena da mostrare ("" se nessuna).
static func on_combat_ended(victory: bool) -> String:
	var story: Dictionary = GameState.story
	var stats: Dictionary = GameState.stats
	stats["victories" if victory else "defeats"] += 1
	var kind := fight()
	story["fight"] = Fight.NORMAL
	match kind:
		Fight.RACE:
			_modify_glory(StoryData.GLORY_RACE_WIN if victory else StoryData.GLORY_RACE_LOSS)
		Fight.DUEL:
			if victory:
				story["duel_pending"] = false
				return "duel_won"
			_modify_glory(StoryData.GLORY_DUEL_LOSS)
		Fight.FINAL:
			if victory:
				story["ending"] = "victory"
				return "ending"
			# Assalto respinto: si ritenta finché il conto alla rovescia non è finito
			if story["countdown"] <= 0:
				story["ending"] = "invasione"
				return ""
			for id in GameState.regions:
				WorldManager.modify_panic(id, StoryData.FINAL_FAIL_PANIC, "assalto finale fallito")
			story["final_retry"] = StoryData.FINAL_RETRY_CYCLES
			return "final_failed"
	match story["act"]:
		1:
			if GameState.combat_count >= StoryData.ACT1_VICTORIES:
				story["act"] = 2
				story["rival"] = "active"
				return "act2"
		2:
			story["act2_combats"] += 1
			if story["act2_combats"] >= StoryData.ACT2_COMBATS and not story["duel_pending"] and story["rival"] == "active":
				story["duel_pending"] = true
				return "duel"
	return ""


## Scelta dopo il duello vinto: arrestare il Rivale o reclutarlo. Si passa all'Atto III.
static func resolve_duel(recruit: bool) -> void:
	var story: Dictionary = GameState.story
	story["rival"] = "ally" if recruit else "arrested"
	if not recruit:
		story["glory"] = 0
		for id in GameState.regions:
			WorldManager.modify_panic(id, StoryData.ARREST_PANIC, "trama")
	story["act"] = 3
	story["countdown"] = StoryData.ACT3_ATTACKS


# --- Atto II: il Rivale ---

static func _modify_glory(delta: int) -> void:
	GameState.story["glory"] = clampi(GameState.story["glory"] + delta, 0, 100)


## Finanziamento ridotto se le nazioni preferiscono il Rivale.
static func funding_multiplier() -> float:
	return StoryData.GLORY_FUNDING if GameState.story.get("glory", 0) >= 100 else 1.0


## All'inizio di un allarme: il Black Robot si presenta, scatta il duello o, nell'Atto
## III, avanza il conto alla rovescia. roll per i test.
static func on_alarm(roll: float = randf()) -> void:
	var story: Dictionary = GameState.story
	match story.get("act", 1):
		2:
			if story["duel_pending"]:
				GameState.attack["duel"] = true
			elif story["rival"] == "active" and GameState.attack["targets"].size() == 1 and roll < StoryData.RIVAL_CHANCE:
				GameState.attack["rival"] = true
		3:
			story["countdown"] = maxi(story["countdown"] - 1, 0)
			if story["countdown"] == 0:
				GameState.attack["final"] = true


## Il giocatore lascia la città al Black Robot: la città è salva, ma il merito è di Raske.
static func rival_takes_attack() -> String:
	var region: String = GameState.attack["targets"][0]
	WorldManager.modify_panic(region, WorldManager.VICTORY_PANIC, "città lasciate al Rivale")
	_modify_glory(StoryData.GLORY_LET)
	GameState.attack = {}
	GameState.attack_timer = WorldManager.ATTACK_INTERVAL
	GameState.resources_changed.emit()
	return "%s salva %s con %s: la città è al sicuro, ma la Gloria è sua (%d)." % [
		StoryData.RIVAL, WorldManager.region_name(region), StoryData.BLACK_ROBOT, GameState.story["glory"]]


# --- Atto III: Progetto Finale e assalto ---

static func project_name() -> String:
	return StoryData.PROJECTS.get(GameState.energy_type, "Progetto Finale")


static func stage_cost(stage: int) -> Dictionary:
	var cost := {}
	for res in StoryData.PROJECT_COST:
		cost[res] = StoryData.PROJECT_COST[res] * stage
	return cost


static func project_complete() -> bool:
	return GameState.story.get("project_stage", 0) >= StoryData.PROJECT_STAGES


## Perché la prossima fase non si può avviare ("" se si può).
static func stage_blocker() -> String:
	var story: Dictionary = GameState.story
	if story.get("act", 1) != 3:
		return "Disponibile nell'Atto III"
	if project_complete():
		return "Progetto completato"
	if story["project_active"]:
		return "Fase in corso"
	var cost := stage_cost(story["project_stage"] + 1)
	for res in cost:
		if GameState.resources.get(res, 0) < cost[res]:
			return "Servono %d %s" % [cost[res], res.capitalize()]
	if _project_speed() <= 0.0:
		return "Serve un Laboratorio libero e alimentato"
	return ""


static func start_stage() -> bool:
	if stage_blocker() != "":
		return false
	var cost := stage_cost(GameState.story["project_stage"] + 1)
	for res in cost:
		GameState.resources[res] -= cost[res]
	GameState.story["project_active"] = true
	GameState.story["project_progress"] = 0.0
	GameState.resources_changed.emit()
	return true


## Lavorano al progetto i Laboratori liberi dalla ricerca.
static func _project_speed() -> float:
	var speed := 0.0
	for lab_id in ResearchManager.free_labs():
		speed += ResearchManager.lab_speed(lab_id)
	return speed


## Un ciclo: avanza la fase in corso. Ritorna true se una fase si è appena conclusa.
static func on_cycle() -> bool:
	var story: Dictionary = GameState.story
	GameState.stats["cycles"] += 1
	if story.get("final_retry", 0) > 0:
		story["final_retry"] -= 1
	if not story.get("project_active", false):
		return false
	story["project_progress"] += _project_speed()
	if story["project_progress"] >= StoryData.PROJECT_CYCLES:
		story["project_active"] = false
		story["project_stage"] += 1
		return true
	return false


## L'assalto finale si può lanciare quando il progetto è pronto (o è imposto dal conto
## alla rovescia); dopo un assalto respinto serve qualche minuto per riorganizzarsi.
static func can_launch_final() -> bool:
	if GameState.attack.get("final", false):
		return act() == 3
	return act() == 3 and project_complete() and GameState.story.get("final_retry", 0) <= 0


## Forza dell'assalto finale: fasi mancanti e tradimento del Rivale lo rendono più duro.
static func final_strength(betrayed: bool) -> float:
	var missing: int = StoryData.PROJECT_STAGES - GameState.story.get("project_stage", 0)
	return (1.0 + StoryData.MISSING_STAGE_STRENGTH * missing) * (StoryData.BETRAYAL_STRENGTH if betrayed else 1.0)


# --- Morti e game over ---

## Chi arriva a 0 di Salute muore. Ritorna i nomi dei morti.
static func check_deaths() -> Array:
	var dead := []
	for s in GameState.staff.duplicate():
		if s.salute <= 0:
			dead.append(s.name)
			bury(s)
	return dead


## Toglie una persona dalla base: stanza, Robot, relazioni; i colleghi ne risentono.
## La Sanità persa (BiomeManager.DEATH_SANITY) la applica chi chiama, con il SanityManager.
static func bury(s: StaffData) -> void:
	GameState.staff.erase(s)
	if GameState.base_graph.nodes.has(s.assigned_room_id):
		GameState.base_graph.nodes[s.assigned_room_id].assigned_staff.erase(s.id)
	if GameState.robot != null:
		GameState.robot.assigned_pilots.erase(s.id)
	RelationsManager.forget(s.id)
	LoyaltyManager.on_death()
	TraumaManager.on_death_witnessed()
	GameState.stats["staff_lost"] += 1
	GameState.staff_changed.emit()


## Motivo di game over legato alla base ("" se nessuno): reattore distrutto, nessun pilota.
static func game_over_reason() -> String:
	var generators := GameState.base_graph.nodes.values().filter(func(r): return r.type == RoomData.RoomType.GENERATORE)
	if not generators.is_empty():
		GameState.story["reactor_built"] = true
	elif GameState.story.get("reactor_built", false):
		return "reattore"
	var pilots := GameState.staff.filter(func(s): return s.role == StaffData.Role.PILOTA)
	if not pilots.is_empty():
		GameState.story["had_pilot"] = true
	elif GameState.story.get("had_pilot", false) \
			and GameState.resources.get("fondi", 0) < StaffData.RECRUIT_COSTS[StaffData.Role.PILOTA]:
		return "piloti"
	return ""
