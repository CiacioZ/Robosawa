# story_manager.gd - Atti, Rivale, assalto finale e fine partita (GDD §6.4, §8)
# Atto I fino a ACT1_VICTORIES vittorie; Atto II con il Rivale e il suo Black Robot
# (a volte già sul posto all'allarme: lasciarlo fare o gareggiare; Gloria che a 100
# taglia il finanziamento) fino al duello; Atto III con il conto alla rovescia del varco,
# la macchina da costruire nel Cantiere (FinalProject), il Generale che ne ha il nucleo e
# l'assalto finale che decide il finale. Un assalto respinto costa Panico e si può
# ritentare finché il conto alla rovescia non finisce.
# Stato in GameState.story; statistiche della partita in GameState.stats.
class_name StoryManager
extends RefCounted

enum Fight { NORMAL, RACE, DUEL, FINAL, GENERAL }


static func new_story() -> Dictionary:
	var story := { "act": 1, "act2_combats": 0, "glory": 0, "rival": "none", "duel_pending": false,
		"countdown": 0,
		"reactor_built": false, "had_pilot": false, "intro_pending": false, "fight": Fight.NORMAL, "ending": "",
		"fight_weight": StoryData.FIGHT_WEIGHT }
	story.merge(NameMaker.rival())
	return story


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


# --- Nomi e testi ---

## Il Rivale di questa partita, col titolo: «Dr. Viktor Raske».
static func rival_name() -> String:
	return GameState.story.get("rival_name", StoryData.OLD_NAMES["rival_name"])


static func rival_surname() -> String:
	return GameState.story.get("rival_surname", StoryData.OLD_NAMES["rival_surname"])


static func black_robot() -> String:
	return GameState.story.get("black_robot", StoryData.OLD_NAMES["black_robot"])


## Un testo con i nomi e i numeri di questa partita: {rivale}, {robot_nero}, {il_progetto}… Dei modi
## tra parentesi quadre, [tuo|tua], resta il primo se il Rivale è un uomo e il secondo se è una donna.
static func tell(text: String) -> String:
	var woman: bool = GameState.story.get("rival_woman", false)
	while text.contains("[") and text.contains("]"):
		var start := text.find("[")
		var end := text.find("]", start)
		if end < 0:
			break
		text = text.substr(0, start) + text.substr(start + 1, end - start - 1).get_slice("|", 1 if woman else 0) + text.substr(end + 1)
	var left: int = GameState.story.get("countdown", 0)
	return text.format({ "rivale": rival_name(), "cognome": rival_surname(), "robot_nero": black_robot(),
		"progetto": project_name(), "il_progetto": the_project(), "del_progetto": the_project(1), "generale": FinalProject.general_name(),
		"kw": int(FinalProject.CHARGE_KW), "minuti": roundi(FinalProject.CHARGE * ResourceManager.BASE_PRODUCTION_INTERVAL / 60.0),
		"attacchi": "un attacco" if left == 1 else "%d attacchi" % left, "rischio": betrayal_risk(),
		"secondi": int(GameState.attack.get("countdown", 0) * ResourceManager.BASE_PRODUCTION_INTERVAL),
		"riprova": roundi(StoryData.FINAL_RETRY_CYCLES * ResourceManager.BASE_PRODUCTION_INTERVAL / 60.0),
		"soldati": ["zero", "un", "due", "tre", "quattro", "cinque"][StoryData.SOLDIERS] })


## Una scena della trama, pronta da mostrare: { title, text }.
static func scene(id: String) -> Dictionary:
	return { "title": tell(StoryData.SCENES[id]["title"]), "text": tell(StoryData.SCENES[id]["text"]) }


## Il finale di questa partita: quello della Tesi, o quello di chi ha vinto senza la macchina.
static func ending() -> Dictionary:
	return StoryData.ENDINGS[GameState.energy_type] if FinalProject.is_ready() else StoryData.ENDING_ALONE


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
		Fight.GENERAL:
			FinalProject.on_general_fought(victory)
			return "core_won" if victory else "core_lost"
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
	story["risk"] = StoryData.RISK_START if recruit else 0
	if not recruit:
		story["glory"] = 0
		for id in GameState.regions:
			WorldManager.modify_panic(id, StoryData.ARREST_PANIC, "trama")
	story["act"] = 3
	story["countdown"] = StoryData.ACT3_ATTACKS


# --- Atto II: il Rivale ---

static func _modify_glory(delta: int) -> void:
	GameState.story["glory"] = clampi(GameState.story["glory"] + delta, 0, 100)


## Finanziamento ridotto se le nazioni preferiscono il Rivale, più alto se nell'Atto III l'hai arrestato.
static func funding_multiplier() -> float:
	if act() == 3 and GameState.story.get("rival", "") == "arrested":
		return StoryData.ARREST_FUNDING
	return StoryData.GLORY_FUNDING if GameState.story.get("glory", 0) >= 100 else 1.0


## All'inizio di un allarme: il Black Robot si presenta, scatta il duello o, nell'Atto
## III, avanza il conto alla rovescia e arriva il Generale, se ha lui il nucleo. roll per i test.
static func on_alarm(roll: float = randf()) -> void:
	var story: Dictionary = GameState.story
	match story.get("act", 1):
		2:
			if story["duel_pending"]:
				GameState.attack["duel"] = true
				_only_one(GameState.attack["targets"][0])      # lui ci aspetta in un posto solo
			elif story["rival"] == "active" and GameState.attack["targets"].size() == 1 and roll < StoryData.RIVAL_CHANCE:
				GameState.attack["rival"] = true
		3:
			story["countdown"] = maxi(story["countdown"] - 1, 0)
			if story["countdown"] == 0:
				# Il varco è aperto: l'Imperatore viene da noi, e non attacca nessun altro
				GameState.attack["final"] = true
				_only_one(GameState.home_region)
			elif FinalProject.waits_for_general():
				# Una città sola: col nucleo in gioco non c'è da scegliere
				GameState.attack["general"] = true
				_only_one(GameState.attack["targets"][0])
				EnemyManager.plan_next()


## Un attacco che riguarda la trama colpisce una città sola, con il suo mostro.
static func _only_one(region: String) -> void:
	GameState.attack["targets"] = [region]
	GameState.attack.erase("enemies")


## Il giocatore lascia la città al Black Robot: la città è salva, ma il merito è del Rivale.
static func rival_takes_attack() -> String:
	var region: String = GameState.attack["targets"][0]
	WorldManager.modify_panic(region, WorldManager.VICTORY_PANIC, "città lasciate al Rivale")
	_modify_glory(StoryData.GLORY_LET)
	GameState.attack = {}
	GameState.attack_timer = WorldManager.ATTACK_INTERVAL
	GameState.resources_changed.emit()
	return tell("[Il|La] {rivale} salva %s con {robot_nero}: la città è al sicuro, ma la Gloria è sua (%d).") % [
		WorldManager.region_name(region), GameState.story["glory"]]


# --- Atto III: il rivale ---

## Reclutato, e ancora dalla nostra parte.
static func has_ally() -> bool:
	return act() == 3 and GameState.story.get("rival", "") == "ally"


## Arrestato: le nazioni mandano soldati quando la base è assediata.
static func sends_soldiers() -> bool:
	return act() == 3 and GameState.story.get("rival", "") == "arrested"


## Il rischio, su 100, che il rivale reclutato tradisca all'assalto finale.
static func betrayal_risk() -> int:
	return int(GameState.story.get("risk", StoryData.RISK_START))


## Il rischio, in una frase.
static func risk_text() -> String:
	return tell("Rischio che {cognome} ti tradisca: {rischio}%" if betrayal_risk() > 0 else "{cognome} ormai è dalla tua parte")


## Il Robot nero è con noi in questo scontro: sempre, tranne quando difende un'altra città.
static func ally_beside_us() -> bool:
	return has_ally() and GameState.attack.get("ally", "") == ""


## Gli si può affidare una città: c'è un allarme, lui non ne difende già una, e non è il Generale né
## l'assalto finale.
static func ally_can_go() -> bool:
	return has_ally() and WorldManager.is_alarm() and GameState.attack.get("ally", "") == "" \
		and not GameState.attack.get("general", false) and not GameState.attack.get("final", false)


## Affida al Robot nero una delle città attaccate. Se era l'unica l'attacco finisce qui: il nostro
## Robot non parte, e non c'è ricompensa. Se ce n'è un'altra tocca a noi, e com'è andata a lui si sa
## alla fine (WorldManager.resolve_attack). Ritorna il testo per il giocatore.
static func send_ally(region: String, roll := randf()) -> String:
	if WorldManager.is_dilemma():
		GameState.attack["ally"] = region
		GameState.resources_changed.emit()
		return tell("{robot_nero} parte per difendere %s.") % WorldManager.region_name(region)
	var text := ally_defends(region, roll)
	GameState.attack = {}
	GameState.attack_timer = WorldManager.ATTACK_INTERVAL
	GameState.resources_changed.emit()
	return text


## Com'è andata a lui. Che la salvi o no, il rivale si fida un po' di più di noi.
static func ally_defends(region: String, roll := randf()) -> String:
	var saved := roll < StoryData.ALLY_SAVES
	WorldManager.modify_panic(region, StoryData.ALLY_PANIC if saved else WorldManager.DEFEAT_PANIC, "città affidate al Rivale")
	GameState.story["risk"] = maxi(betrayal_risk() - StoryData.RISK_PER_CITY, 0)
	GameState.stats["ally_cities"] = int(GameState.stats.get("ally_cities", 0)) + 1
	return "%s %s: Panico %s%d. %s." % [black_robot(), ("salva %s" if saved else "non riesce a salvare %s") % WorldManager.region_name(region),
		"−" if saved else "+", absi(StoryData.ALLY_PANIC if saved else WorldManager.DEFEAT_PANIC), risk_text()]


## Il rivale reclutato tradisce all'assalto finale? Se resta leale non ci ripensa più. roll per i test.
static func betrays(roll := randf()) -> bool:
	if not has_ally():
		return false
	if roll * 100.0 < betrayal_risk():
		GameState.story["rival"] = "betrayed"
		return true
	GameState.story["risk"] = 0
	return false


# --- Atto III: l'assalto finale ---

## «Testata planetaria»: la macchina di questa Tesi (la si costruisce con FinalProject).
static func project_name() -> String:
	return StoryData.PROJECTS.get(GameState.energy_type, "Progetto Finale")


## «la Testata planetaria», o con of = 1 «della Testata planetaria».
static func the_project(of := 0) -> String:
	return StoryData.PROJECT_ARTICLES.get(GameState.energy_type, ["il ", "del "])[of] + project_name()


## Un ciclo: il tempo di gioco e quello per riorganizzarsi dopo un assalto respinto.
static func on_cycle() -> void:
	var story: Dictionary = GameState.story
	GameState.stats["cycles"] += 1
	if story.get("final_retry", 0) > 0:
		story["final_retry"] -= 1


## L'assalto finale si può lanciare quando la macchina è pronta (o è imposto dal conto
## alla rovescia); dopo un assalto respinto serve qualche minuto per riorganizzarsi.
static func can_launch_final() -> bool:
	if GameState.attack.get("final", false):
		return act() == 3
	return act() == 3 and FinalProject.is_ready() and GameState.story.get("final_retry", 0) <= 0


## Forza dell'assalto finale: fasi mancanti e tradimento del Rivale lo rendono più duro.
static func final_strength(betrayed: bool) -> float:
	var missing := FinalProject.PHASES - FinalProject.phases_done()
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
