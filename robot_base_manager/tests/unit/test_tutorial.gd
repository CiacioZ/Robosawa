# test_tutorial.gd - Unit test per la guida dei primi passi
# Si gioca con la Xeno-Biologia, che ha una stanza indispensabile (la Serra): il passo
# BUILD_THESIS_ROOM è coperto qui in modo generico, i dettagli nei test di ogni Tesi.
# Il tutorial guida il giocatore ad approntare base e Robot; non modifica lo stato
# di gioco, e una partita senza tutorial parte identica.
extends GutTest

const TutorialManagerScript = preload("res://scripts/managers/tutorial_manager.gd")
const BaseManagerScript = preload("res://scripts/managers/base_manager.gd")
const StaffManagerScript = preload("res://scripts/managers/staff_manager.gd")

var _tm: Node
var _bm: Node
var _sm: Node


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.XENOBIOLOGIA, GameData.BaseType.MONTAGNA,
		GameData.RobotArchetype.SQUADRA_COMBINATA)
	_bm = BaseManagerScript.new()
	add_child_autofree(_bm)
	_sm = StaffManagerScript.new()
	add_child_autofree(_sm)
	_tm = TutorialManagerScript.new()
	_tm.set_staff_manager(_sm)
	add_child_autofree(_tm)


# --- Azioni del giocatore, come dai pulsanti dell'interfaccia ---

func _build_required_rooms() -> int:
	var gen_id: int = _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i(1, 0))
	_bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i(0, 0), gen_id)
	_bm.build_room(RoomData.RoomType.FONDERIA, Vector2i(3, 1), gen_id)
	_bm.build_room(RoomData.RoomType.HANGAR, Vector2i(0, 1), gen_id)
	_bm.build_room(RoomData.RoomType.GENERATORE, Vector2i(4, 0), gen_id)
	return gen_id


## Le lezioni che spiegano soltanto si chiudono con «Ho capito».
func _read_lessons() -> int:
	var read := 0
	while _tm.is_info():
		assert_gt(_tm.get_explanation().length(), 60, "A lesson explains something")
		_tm.acknowledge()
		read += 1
	return read


func _build_quarters(connect_to: int) -> void:
	for i in range(ceili(float(GameState.robot.get_crew_size()) / StaffManager.BEDS_PER_LEVEL)):
		_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i(i, 2), connect_to)


## Stanza indispensabile della Tesi corrente (se ce l'ha). Ritorna 1 se costruita, 0 altrimenti.
func _build_thesis_room(connect_to: int) -> int:
	if not GameData.THESIS_ROOMS.has(GameState.energy_type):
		return 0
	_bm.build_room(GameData.THESIS_ROOMS[GameState.energy_type], Vector2i(3, 0), connect_to)
	return 1


func _recruit_pilots() -> Array[StaffData]:
	var pilots: Array[StaffData] = []
	for i in range(GameState.robot.get_required_pilots()):
		pilots.append(_sm.recruit("PILOTA"))
	return pilots


## Modulare Magnetico: recluta i Tecnici Hangar di lancio e li assegna all'Hangar.
func _assign_launch_crew() -> void:
	var hangar_id := -1
	for id in GameState.base_graph.nodes:
		if GameState.base_graph.nodes[id].type == RoomData.RoomType.HANGAR:
			hangar_id = id
	for i in range(GameState.robot.get_required_support()):
		_sm.assign_to_room(_sm.recruit("TECNICO_HANGAR"), hangar_id)


func _snapshot() -> Dictionary:
	return {
		"resources": GameState.resources.duplicate(),
		"rooms": GameState.base_graph.nodes.size(),
		"staff": GameState.staff.size(),
		"pilots": GameState.robot.assigned_pilots.size(),
	}


# --- Partenza ---

func test_new_game_starts_from_zero_with_or_without_tutorial():
	for with_tutorial in [true, false]:
		GameState.start_new_game("Test", GameData.EnergyType.XENOBIOLOGIA, GameData.BaseType.MONTAGNA,
			GameData.RobotArchetype.SQUADRA_COMBINATA, with_tutorial)
		assert_eq(GameState.base_graph.nodes.size(), 0, "Base should start empty")
		assert_eq(GameState.staff.size(), 0, "Staff should start empty")
		assert_not_null(GameState.robot, "Robot of the chosen archetype should exist")
		assert_eq(GameState.robot.assigned_pilots.size(), 0, "Robot should start without pilots")
		assert_eq(GameState.resources["leghe"], GameState.starting_metal(GameState.robot, GameState.energy_type),
			"Starting metal must not depend on the tutorial")
		assert_eq(GameState.resources["fondi"], GameState.starting_funds(GameState.robot, GameState.energy_type),
			"Starting funds must not depend on the tutorial")
		assert_eq(GameState.sanita, GameState.STARTING_SANITA)
		assert_eq(GameState.tutorial_completed, not with_tutorial)


func test_starting_resources_cover_minimal_setup_for_every_archetype():
	# Ogni archetipo, e la Squadra Combinata con 3, 4 e 5 piloti
	var setups := [
		[GameData.RobotArchetype.TITANO_SOLITARIO, 0],
		[GameData.RobotArchetype.MODULARE_MAGNETICO, 0],
	]
	for n in range(GameData.SQUADRA_PILOTS_MIN, GameData.SQUADRA_PILOTS_MAX + 1):
		setups.append([GameData.RobotArchetype.SQUADRA_COMBINATA, n])
	for setup in setups:
		var label := "Arch %d/%d" % setup
		GameState.start_new_game("Test", GameData.EnergyType.XENOBIOLOGIA, GameData.BaseType.MONTAGNA,
			setup[0], true, setup[1])
		var gen_id := _build_required_rooms()
		_build_quarters(gen_id)
		for pilot in _recruit_pilots():
			assert_not_null(pilot, "%s: recruiting pilots should be affordable" % label)
			_sm.assign_to_robot(pilot)
		_assign_launch_crew()
		var thesis_rooms := _build_thesis_room(gen_id)
		assert_eq(GameState.base_graph.nodes.size(), 5 + ceili(float(GameState.robot.get_crew_size()) / StaffManager.BEDS_PER_LEVEL) + thesis_rooms,
			"%s: all minimal rooms should be affordable" % label)
		assert_eq(GameState.robot.assigned_pilots.size(), GameState.robot.get_required_pilots(),
			"%s: robot should be fully crewed" % label)
		assert_eq(CombatManager.count_launch_technicians(), GameState.robot.get_required_support(),
			"%s: launch crew in place" % label)
		if setup[0] == GameData.RobotArchetype.SQUADRA_COMBINATA:
			assert_eq(GameState.robot.get_required_pilots(), setup[1], "%s: chosen team size" % label)


# --- Guida ---

func test_tutorial_starts_from_the_resources():
	_tm.start()
	assert_eq(_tm.current_step, TutorialManager.TutorialStep.WELCOME)
	for resource in ["Energia", "Leghe", "Fondi", "Dati"]:
		assert_string_contains(_tm.get_explanation(), resource)
	_tm.acknowledge()
	assert_eq(_tm.current_step, TutorialManager.TutorialStep.BUILD_POWER)
	_tm.acknowledge()
	assert_eq(_tm.current_step, TutorialManager.TutorialStep.BUILD_POWER, "A step with something to do is not skipped by reading")
	assert_false(_tm.is_complete())


## Ogni passo dice che cosa fare, perché, e a quale pagina del manuale andare.
func test_every_step_explains_why():
	for step in TutorialManager.TutorialStep.values():
		if step == TutorialManager.TutorialStep.COMPLETE:
			continue
		var steps := TutorialManager.TutorialStep.keys()
		assert_true(TutorialManager.TITLES.has(step), "%s has a title" % steps[step])
		assert_gt(TutorialManager.explain(step).length(), 60, "%s says why" % steps[step])
		assert_false(ManualPages.page(TutorialManager.PAGES[step]).is_empty(), "%s has its page" % steps[step])
	# Le meccaniche che il primo tutorial taceva
	var all := ""
	for step in TutorialManager.TutorialStep.values():
		all += TutorialManager.explain(step)
	for word in ["Fonderia", "kW", "blackout", "stipendio", "Panico", "%d secondi" % (WorldManager.ATTACK_COUNTDOWN * 5), "Officina", "mercato"]:
		assert_string_contains(all, word)


func test_manual_has_a_page_for_every_thesis_and_place():
	for energy in GameData.EnergyType.values():
		GameState.energy_type = energy
		for base in GameData.BaseType.values():
			GameState.base_type = base
			var ids := ManualPages.all().map(func(p): return p["id"])
			assert_has(ids, "tesi", "Thesis %d" % energy)
			assert_has(ids, "luogo", "Base %d" % base)
	for page in ManualPages.all():
		assert_gt(page["text"].length(), 80, page["title"])
	assert_eq(ManualPages.signed(3.4), "+3")
	assert_eq(ManualPages.signed(-2.6), "−3")
	assert_eq(ManualPages.signed(0.2), "0")


func test_tutorial_follows_player_actions():
	_tm.start()

	var gen_id := _build_required_rooms()
	assert_eq(_tm.current_step, TutorialManager.TutorialStep.BUILD_QUARTERS)

	_build_quarters(gen_id)
	assert_eq(_tm.current_step, TutorialManager.TutorialStep.RECRUIT_PILOTS)

	var pilots := _recruit_pilots()
	assert_eq(_tm.current_step, TutorialManager.TutorialStep.ASSIGN_PILOTS)

	for pilot in pilots:
		_sm.assign_to_robot(pilot)
	assert_eq(_tm.current_step, TutorialManager.TutorialStep.BUILD_THESIS_ROOM)
	assert_string_contains(_tm.get_current_instruction(), "Serra", "Instruction for the chosen thesis")

	_build_thesis_room(gen_id)
	assert_eq(_tm.current_step, TutorialManager.TutorialStep.ECONOMY)
	assert_eq(_read_lessons(), 3, "Economy, defence, what next")
	assert_true(_tm.is_complete(), "Tutorial should complete when the robot is crewed and the thesis room built")
	assert_true(GameState.tutorial_completed)


func test_tutorial_waits_until_step_is_done():
	_tm.start()
	var gen_id: int = _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i(1, 0))
	_bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i(0, 0), gen_id)

	assert_eq(_tm.current_step, TutorialManager.TutorialStep.BUILD_ROOMS)
	assert_eq(_tm.get_missing_rooms(), [RoomData.RoomType.FONDERIA, RoomData.RoomType.HANGAR])
	assert_string_contains(_tm.get_current_instruction(), "Hangar")


func test_tutorial_does_not_change_game_state():
	var before := _snapshot()
	_tm.start()
	assert_eq(_snapshot(), before, "Starting the tutorial must not change the game")

	_tm.skip()
	assert_eq(_snapshot(), before, "Skipping the tutorial must not change the game")
	assert_true(_tm.is_complete())
	assert_true(GameState.tutorial_completed)


func test_skipped_tutorial_stays_silent():
	GameState.tutorial_completed = true
	watch_signals(_tm)
	_tm.start()
	_build_required_rooms()
	assert_true(_tm.is_complete())
	assert_signal_not_emitted(_tm, "step_changed")
	assert_signal_not_emitted(_tm, "tutorial_completed")


func test_tutorial_instruction_not_empty():
	_tm.start()
	var gen_id := -1
	var guard := 0
	while not _tm.is_complete():
		guard += 1
		if guard > 20:
			fail_test("Tutorial stuck at step %d" % _tm.current_step)
			return
		assert_true(_tm.get_current_instruction().length() > 0, "Instruction should not be empty")
		if _tm.is_info():
			_read_lessons()
			continue
		match _tm.current_step:
			TutorialManager.TutorialStep.BUILD_POWER:
				gen_id = _build_required_rooms()
			TutorialManager.TutorialStep.BUILD_QUARTERS:
				_build_quarters(gen_id)
			TutorialManager.TutorialStep.RECRUIT_PILOTS:
				_recruit_pilots()
			TutorialManager.TutorialStep.ASSIGN_PILOTS:
				for s in GameState.staff:
					_sm.assign_to_robot(s)
			TutorialManager.TutorialStep.BUILD_THESIS_ROOM:
				_build_thesis_room(gen_id)
	assert_true(_tm.get_current_instruction().length() > 0)


func test_modulare_tutorial_asks_for_launch_crew():
	GameState.start_new_game("Test", GameData.EnergyType.XENOBIOLOGIA, GameData.BaseType.MONTAGNA,
		GameData.RobotArchetype.MODULARE_MAGNETICO)
	_tm.start()
	var gen_id := _build_required_rooms()
	_build_quarters(gen_id)
	for pilot in _recruit_pilots():
		_sm.assign_to_robot(pilot)
	assert_eq(_tm.current_step, TutorialManager.TutorialStep.ASSIGN_LAUNCH_CREW,
		"Modulare needs launch technicians before the robot is ready")
	assert_string_contains(_tm.get_current_instruction(), "Tecnici Hangar")
	_assign_launch_crew()
	_build_thesis_room(gen_id)
	_read_lessons()
	assert_true(_tm.is_complete())
