# test_boss_duel.gd - Unit test dello scontro col Boss a decisioni (task.md §6.3)
# Il Boss mostra che cosa prepara e il tempo si ferma: mosse, difese, previsione dei danni,
# calibrazione facoltativa, proposte del Pilota, modalità automatica e scontri rapidi.
extends GutTest

var _cm: CombatManager
var _pilot: StaffData


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.TITANO_SOLITARIO, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	var bm := BaseManager.new()
	add_child_autofree(bm)
	bm.build_room(RoomData.RoomType.HANGAR, Vector2i.ZERO)
	bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO)
	var sm := StaffManager.new()
	add_child_autofree(sm)
	_pilot = sm.recruit("PILOTA")
	_pilot.stats = { "attacco": 5, "difesa": 5, "tecnica": 5 }
	_pilot.lealta = 100
	_pilot.stress = 0
	_pilot.primary_trait = StaffData.Trait.AGGRESSIVO
	_pilot.secondary_trait = StaffData.Trait.IMPULSIVO
	sm.assign_to_robot(_pilot)
	GameState.next_enemy = {}
	_cm = CombatManager.new()
	add_child_autofree(_cm)
	assert_true(_cm.start_combat())
	for e in _cm.enemies:
		e["hp"] = 0
	_cm.enemies[0]["hp"] = 1
	_cm.fire_barrage(_cm.enemy_pos(_cm.enemies[0]))
	assert_eq(_cm.current_phase, CombatManager.CombatPhase.ROBOT)
	_cm.boss["hp"] = 100000
	_cm.boss["max_hp"] = 100000


func _rng(s: int = 1) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	return rng


func _duel(auto := false) -> BossDuel:
	var d := BossDuel.new()
	d.auto = auto
	d.setup(_cm, _rng())
	d.crisis_at = -1
	return d


## Imposta il colpo del Boss e una difesa, senza calibrazione.
func _exchange(d: BossDuel, intent: String, stance: String, command := "maglio_perforante") -> Dictionary:
	d.calibration = false
	d.intent = intent
	d.order(command)
	d.choose_stance(stance)
	GameState.robot.hp = GameState.robot.max_hp
	d.confirm()
	return d.last_result


# --- Moltiplicatori ---

func test_aim_and_guard_scale_the_turn():
	seed(1)
	var base := _cm.resolve_robot_turn("maglio_perforante")
	GameState.robot.hp = GameState.robot.max_hp
	seed(1)
	var sharp := _cm.resolve_robot_turn("maglio_perforante", 1.25, 0.5)
	assert_gt(sharp["dealt"], base["dealt"], "A critical hits harder")
	assert_lt(sharp["taken"], base["taken"], "The right defence halves the blow")


# --- Il Pilota chiama la mossa ---

func test_pilot_choice_follows_the_character():
	assert_eq(_cm.pilot_choice(), "maglio_perforante", "Aggressive: the hammer")
	_pilot.primary_trait = StaffData.Trait.PRUDENTE
	GameState.robot.hp = int(GameState.robot.max_hp * 0.2)
	assert_eq(_cm.pilot_choice(), "scudo_energetico", "Prudent and battered: shield")
	_cm.boss["hp"] = int(_cm.boss["max_hp"] * 0.1)
	assert_eq(_cm.pilot_choice(), "colpo_finale", "Anyone calls the finisher when it is ready")


func test_unavailable_commands_explain_why():
	assert_string_contains(_cm.command_unavailable("colpo_finale"), "bloccato")
	GameState.resources["energia"] = 0
	assert_eq(_cm.command_unavailable("attacco_combinato"), "Energia insufficiente")
	assert_eq(_cm.command_unavailable("maglio_perforante"), "", "Basic moves are always there")


# --- La decisione ---

func test_time_stands_still_while_deciding():
	var d := _duel()
	assert_eq(d.stage, BossDuel.Stage.DECIDE)
	assert_eq(d.command, "maglio_perforante", "The pilot proposes a move")
	assert_false(d.ordered)
	for i in 100:
		d.step(1.0)
	assert_eq(d.stage, BossDuel.Stage.DECIDE, "No hurry: nothing happens until the player says so")


func test_first_exchanges_teach_both_defences():
	var d := _duel()
	var seen := [d.intent]
	d.calibration = false
	d.confirm()
	d.step(BossDuel.AFTER_SECONDS)
	seen.append(d.intent)
	seen.sort()
	assert_eq(seen, ["carica", "raffica"])


func test_right_defence_halves_the_blow():
	var d := _duel()
	var right: int = _exchange(d, "carica", "scudo")["taken"]
	assert_true(d.last_right)
	d.step(BossDuel.AFTER_SECONDS)
	var wrong: int = _exchange(d, "carica", "evasione")["taken"]
	assert_almost_eq(float(right), wrong / 2.0, 1.0)
	d.step(BossDuel.AFTER_SECONDS)
	var fast: int = _exchange(d, "raffica", "evasione")["taken"]
	d.step(BossDuel.AFTER_SECONDS)
	assert_lt(fast, _exchange(d, "raffica", "scudo")["taken"], "Evasion beats the shield against a volley")


func test_all_out_attack_trades_defence_for_damage():
	var d := _duel()
	var safe := _exchange(d, "carica", "scudo")
	d.step(BossDuel.AFTER_SECONDS)
	var bold := _exchange(d, "carica", "affondo")
	assert_gt(bold["dealt"], safe["dealt"])
	assert_gt(bold["taken"], safe["taken"])


func test_boss_gathering_energy_does_not_hit_then_strikes_hard():
	var d := _duel()
	d.exchange = 3
	assert_eq(_exchange(d, "accumulo", "affondo")["taken"], 0, "No blow this time")
	d.step(BossDuel.AFTER_SECONDS)
	assert_eq(d.intent, "devastante", "The next one is devastating")
	assert_eq(d.guard_factor("evasione"), BossDuel.INTENTS["devastante"]["power"])
	assert_eq(d.guard_factor("scudo"), d.guard_factor("evasione") / 2.0, "The shield halves it")


func test_closed_guard_softens_both_sides():
	var d := _duel()
	var open := _exchange(d, "carica", "scudo")
	d.step(BossDuel.AFTER_SECONDS)
	var closed := _exchange(d, "guardia", "scudo")
	assert_lt(closed["dealt"], open["dealt"])


func test_forecast_matches_the_result():
	GameState.energy_type = GameData.EnergyType.MAGNETICA   # niente critici casuali
	var d := _duel()
	d.calibration = false
	for intent in BossDuel.INTENTS:
		for stance in ["scudo", "evasione", "affondo"]:
			d.intent = intent
			d.choose_stance(stance)
			var expected := d.forecast()
			GameState.robot.hp = GameState.robot.max_hp
			d.confirm()
			assert_eq(d.last_result["dealt"], expected["dealt"], "%s / %s" % [intent, stance])
			assert_eq(d.last_result["taken"], expected["taken"], "%s / %s" % [intent, stance])
			d.step(BossDuel.AFTER_SECONDS)


func test_long_fights_always_end():
	var d := _duel()
	d.intent = "carica"
	var normal := d.guard_factor("scudo")
	d.exchange = BossDuel.LONG_FIGHT + 10
	assert_almost_eq(d.guard_factor("scudo"), normal * 2.0, 0.001, "Everybody is exhausted: blows hurt more")
	assert_almost_eq(d.attack_factor("scudo"), 2.0, 0.001)


func test_order_and_unavailable_moves():
	var d := _duel()
	var defence := d.moves()[2]
	assert_eq(d.order(defence), "")
	assert_eq(d.command, defence)
	assert_true(d.ordered)
	assert_ne(d.order("colpo_finale"), "", "Finisher still locked")
	assert_eq(d.command, defence, "A refused order changes nothing")
	assert_false("ripara" in d.stances(), "Nothing to repair")
	assert_ne(d.choose_stance("ripara"), "")
	d.confirm()
	assert_eq(d.stage, BossDuel.Stage.AFTER, "A full defence needs no calibration")
	assert_ne(d.order("maglio_perforante"), "", "Too late: the exchange has started")


func test_pilot_proposes_a_defence_by_character():
	var d := _duel()
	d.intent = "raffica"
	assert_eq(d.pilot_stance(), "affondo", "Aggressive: all-out attack")
	_pilot.primary_trait = StaffData.Trait.ANALITICO
	assert_eq(d.pilot_stance(), "evasione", "Analytical: the right one")
	_pilot.primary_trait = StaffData.Trait.COOPERATIVO
	assert_eq(d.pilot_stance(), "scudo")


# --- Calibrazione facoltativa ---

func test_calibration_rewards_the_green_zone():
	var d := _duel()
	d.confirm()
	assert_eq(d.stage, BossDuel.Stage.CALIBRATE)
	d.needle = d.zone_center
	d.calibrate()
	assert_eq(d.aim, BossDuel.AIM_CRITICAL, "Dead centre: critical")
	assert_eq(d.stage, BossDuel.Stage.AFTER, "Then both hits are resolved")
	d.step(BossDuel.AFTER_SECONDS)
	assert_eq(d.aim, BossDuel.AIM_NONE, "A new exchange starts clean")
	d.confirm()
	d.needle = clampf(d.zone_center + d.zone_half * 2.0, 0.0, 1.0)
	d.calibrate()
	assert_eq(d.aim, BossDuel.AIM_MISS)


func test_calibration_can_be_skipped():
	var d := _duel()
	d.confirm()
	d.skip_calibration()
	assert_eq(d.aim, BossDuel.AIM_NONE, "A normal hit, no penalty")
	d.step(BossDuel.AFTER_SECONDS)
	d.confirm()
	for i in int(BossDuel.CALIBRATE_SECONDS / 0.05) + 2:
		d.step(0.05)
	assert_eq(d.aim, BossDuel.AIM_NONE, "Waiting too long is not punished either")
	d.step(BossDuel.AFTER_SECONDS)
	d.calibration = false
	d.confirm()
	assert_eq(d.stage, BossDuel.Stage.AFTER, "Switched off in the options")


func test_green_zone_is_reachable():
	var d := _duel()
	# Tempo dell'ago nella zona verde con un Pilota medio: prima era 0,17 s, il critico 0,06 s
	var green := 2.0 * d.zone_half / d._needle_speed
	assert_gt(green, 0.5, "Half a second to react")
	assert_gt(green / 3.0, 0.18, "The critical centre is a real target")
	var narrow := d.zone_half
	_pilot.stats["tecnica"] = 10
	d.skip_calibration()
	d._start_exchange()
	assert_gt(d.zone_half, narrow, "Skill widens the green zone")


# --- Automatico e scontri rapidi ---

func test_auto_duel_is_neutral_and_finishes():
	_cm.boss["hp"] = 300
	_cm.boss["max_hp"] = 300
	var d := _duel(true)
	var guard := 0
	while d.stage != BossDuel.Stage.OVER and guard < 5000:
		d.step(0.05)
		guard += 1
	assert_eq(d.stage, BossDuel.Stage.OVER, "The fight ends on its own")
	assert_ne(_cm.current_phase, CombatManager.CombatPhase.ROBOT)


func test_quick_fight_orders_change_the_damage():
	var results := {}
	for id in FightPlan.ORDERS:
		var d := _duel(true)
		d.order_id = id
		d.command = "maglio_perforante"
		GameState.robot.hp = GameState.robot.max_hp
		d.confirm()
		results[id] = d.last_result
	assert_gt(results["assalto"]["dealt"], results["metodo"]["dealt"])
	assert_gt(results["assalto"]["taken"], results["metodo"]["taken"])
	assert_lt(results["prudenza"]["taken"], results["metodo"]["taken"])


func test_capture_mission_keeps_the_finisher_away():
	_cm.boss["hp"] = 100
	assert_eq(_cm.pilot_choice(), "colpo_finale")
	GameState.mission = { "type": WorldManager.MissionType.CATTURA }
	assert_ne(_cm.pilot_choice(), "colpo_finale", "The alien is wanted alive")
	GameState.mission = {}


# --- Console ---

func _view() -> Control:
	var view: Control = load("res://scenes/combat/combat_phase_robot.tscn").instantiate()
	add_child_autofree(view)
	view.set_process(false)
	view.set_combat_manager(_cm)
	# Il duello della vista estrae a caso un guasto: qui niente
	view.duel.crisis_at = -1
	view.duel.crisis = null
	return view


func _key(view: Control, code: int) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	view._unhandled_key_input(e)


func test_console_shows_intent_choices_and_forecast():
	var view := _view()
	var d: BossDuel = view.duel
	d.intent = "raffica"
	view._refresh()
	assert_true(view.decide_box.visible)
	assert_eq(view.intent_name.text, "RAFFICA RAPIDA")
	assert_string_contains(view.intent_hint.text, "Evasione", "Says what to do")
	assert_eq(view._move_buttons.size(), d.moves().size())
	assert_string_contains(view._move_buttons["maglio_perforante"].text, "Infligge circa")
	assert_true(view._move_buttons["colpo_finale"].disabled)
	_key(view, KEY_E)
	assert_eq(d.stance, "evasione")
	assert_true(view._stance_buttons["evasione"].button_pressed)
	assert_string_contains(view.forecast_label.text, "Evasione")
	_key(view, KEY_3)
	assert_eq(d.command, d.moves()[2], "Numbers pick the move")
	_key(view, KEY_1)
	assert_eq(d.command, "maglio_perforante")


func test_space_is_always_the_main_action():
	var view := _view()
	var d: BossDuel = view.duel
	_key(view, KEY_1)
	_key(view, KEY_SPACE)
	assert_eq(d.stage, BossDuel.Stage.CALIBRATE)
	assert_false(view.decide_box.visible)
	assert_string_contains(view.prompt.text(), "zona verde", "The key to press is on screen")
	d.needle = d.zone_center
	_key(view, KEY_SPACE)
	assert_eq(d.aim, BossDuel.AIM_CRITICAL)
	assert_string_contains(view.live_label.text, "CRITICO")
	_key(view, KEY_SPACE)
	view._process(0.01)
	assert_eq(d.stage, BossDuel.Stage.DECIDE, "Space also skips the outcome")
	_key(view, KEY_P)
	assert_true(view.paused)
	_key(view, KEY_SPACE)
	assert_eq(d.stage, BossDuel.Stage.DECIDE, "Paused")


func test_quick_fight_asks_one_order_and_runs():
	_cm.plan = FightPlan.new()
	_cm.plan.quick = true
	_cm.boss["hp"] = 300
	var view := _view()
	assert_true(view.order_card.is_open())
	var t: float = view.duel.stage_time
	view._process(1.0)
	assert_eq(view.duel.stage_time, t, "Waits for the order")
	view.order_card.choose("assalto")
	assert_eq(view.duel.order_id, "assalto")
	var guard := 0
	while _cm.current_phase == CombatManager.CombatPhase.ROBOT and guard < 500:
		view._process(0.1)
		guard += 1
	assert_eq(_cm.current_phase, CombatManager.CombatPhase.NONE, "Fought to the end on its own")


func test_quick_fight_can_be_played_in_full():
	_cm.plan = FightPlan.new()
	_cm.plan.quick = true
	var view := _view()
	view.order_card.full_requested.emit()
	assert_false(_cm.plan.quick)
	assert_false(view.duel.auto)
	assert_true(view.decide_box.visible, "The player decides")
