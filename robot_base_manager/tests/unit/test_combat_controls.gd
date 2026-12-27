# test_combat_controls.gd - Comandi uniformi dei combattimenti (2026-12-26): Spazio è sempre
# l'azione principale, P la pausa, il suggerimento dice il tasto giusto al momento giusto,
# e la velocità si regola dalle Opzioni.
extends GutTest

var _cm: CombatManager


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources["leghe"] = 2000
	GameState.resources["energia"] = 1000
	var bm := BaseManager.new()
	add_child_autofree(bm)
	bm.build_room(RoomData.RoomType.HANGAR, Vector2i.ZERO)
	for i in 3:
		bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO)
	var sm := StaffManager.new()
	add_child_autofree(sm)
	for i in GameState.robot.get_required_pilots():
		sm.assign_to_robot(sm.recruit("PILOTA"))
	_cm = CombatManager.new()
	add_child_autofree(_cm)
	_cm.docking_enabled = true
	_cm.start_combat()


func after_each():
	UiSettings.combat_speed = "normale"
	GameState.attack = {}


func _key(view: Control, code: int) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	view._unhandled_key_input(e)


func _open(path: String) -> Control:
	var view: Control = load(path).instantiate()
	add_child_autofree(view)
	view.set_process(false)
	view.set_combat_manager(_cm)
	return view


func _sortie() -> Control:
	return _open("res://scenes/combat/combat_phase_shooter.tscn")


func _docking() -> Control:
	_cm.current_phase = CombatManager.CombatPhase.DOCKING
	return _open("res://scenes/combat/combat_phase_docking.tscn")


# --- Sortita ---

func test_sortie_p_pauses_and_keys_reach_the_ship():
	var view := _sortie()
	var game: SortieGame = view.play.game
	view._process(0.1)
	assert_eq(view.play.prompt.key(), "SPAZIO", "First things first: how to shoot and move")
	_key(view, KEY_P)
	assert_true(view.paused)
	var t := game.time
	view._process(0.5)
	assert_eq(game.time, t, "Paused: time stands still")
	_key(view, KEY_E)
	assert_eq(game.bombs, 1, "Paused: no shots")
	_key(view, KEY_P)
	_key(view, KEY_E)
	assert_eq(game.bombs, 0, "E fires the barrage")
	_key(view, KEY_SHIFT)
	assert_gt(game.ships[game.lead]["dash_cool"], 0.0, "Shift dashes")
	_key(view, KEY_TAB)
	assert_eq(game.lead, 1, "Tab takes the next ship")
	_key(view, KEY_3)
	assert_eq(game.lead, 2, "Numbers pick one")
	_key(view, KEY_Q)
	assert_true(game.cover)
	view._process(0.1)
	assert_true(view.play._cards[2].button_pressed, "The console shows whose ship it is")


func test_quick_sortie_needs_one_order():
	_cm.plan = FightPlan.new()
	_cm.plan.quick = true
	_cm.plan.docking = false
	var view := _sortie()
	assert_true(view.order_card.is_open())
	var t := _cm.sortie_time
	view._process(0.5)
	assert_eq(_cm.sortie_time, t, "Waits for the order")
	view.order_card.choose("prudenza")
	assert_null(view.play, "No ship to fly")
	var guard := 0
	while _cm.current_phase == CombatManager.CombatPhase.SHOOTER and guard < 3000:
		view._process(0.02)
		guard += 1
	assert_ne(_cm.current_phase, CombatManager.CombatPhase.SHOOTER, "Then it runs on its own")


func test_quick_sortie_can_be_played_in_full():
	_cm.plan = FightPlan.new()
	_cm.plan.quick = true
	var view := _sortie()
	view.order_card.full_requested.emit()
	assert_false(_cm.sortie_auto)
	assert_not_null(view.play, "The player takes the controls")
	assert_false(view.arena.visible)
	assert_true(_cm.plan.docking and _cm.plan.finisher, "The whole fight, not only the Sortie")


# --- Aggancio ---

func test_docking_space_and_prompt():
	var view := _docking()
	var sync: SyncGame = view.game
	sync.values[2] = 0.9
	view._refresh()
	assert_eq(view.prompt.key(), "SPAZIO")
	assert_string_contains(view.prompt.text(), sync.names[2])
	_key(view, KEY_SPACE)
	assert_lt(sync.velocities[2], 0.0, "Pushes the farthest ring")
	_key(view, KEY_P)
	assert_true(view.paused)
	var t := sync.time
	view._process(0.5)
	assert_eq(sync.time, t)


# --- Pezzi comuni ---

func test_order_card_keys_and_suggestion():
	var parent := Control.new()
	add_child_autofree(parent)
	var card := OrderCard.create(parent)
	watch_signals(card)
	card.ask("Prova", "Testo", OrderCard.suggestion(0.2), true)
	assert_eq(OrderCard.suggestion(0.2), "prudenza", "A battered Robot fights carefully")
	assert_eq(OrderCard.suggestion(1.0), "metodo")
	var e := InputEventKey.new()
	e.keycode = KEY_1
	e.pressed = true
	card._unhandled_key_input(e)
	assert_signal_emitted_with_parameters(card, "chosen", ["assalto"])
	assert_false(card.is_open())


func test_speed_and_options_are_saved():
	var saved: String = UiSettings.settings_path
	UiSettings.settings_path = "user://settings_test.cfg"
	UiSettings.set_combat_speed("lenta")
	assert_lt(UiSettings.combat_time_scale(), 1.0)
	var view := _sortie()
	var t := _cm.sortie_time
	view._process(0.2)
	assert_almost_eq(_cm.sortie_time - t, 0.2 * UiSettings.combat_time_scale(), 0.02, "Everything slows down")
	UiSettings.set_quick_fights(false)
	UiSettings.set_calibration(false)
	var cfg := ConfigFile.new()
	assert_eq(cfg.load(UiSettings.settings_path), OK)
	assert_eq(cfg.get_value("combat", "speed"), "lenta")
	assert_false(cfg.get_value("combat", "quick_fights"))
	assert_false(cfg.get_value("combat", "calibration"))
	UiSettings.quick_fights = true
	UiSettings.calibration = true
	UiSettings.settings_path = saved
	DirAccess.remove_absolute("user://settings_test.cfg")
