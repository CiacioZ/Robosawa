# test_boss_duel.gd - Unit test dello scontro col Boss in tempo reale (task.md §6.3)
# Moltiplicatori di calibrazione e difesa, mossa chiamata dal Pilota secondo il carattere,
# ordini del giocatore, scambi a tempo e modalità automatica.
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
	return d


func _until(d: BossDuel, stage: BossDuel.Stage) -> void:
	var guard := 0
	while d.stage != stage and guard < 200:
		d.step(0.05)
		guard += 1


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


# --- Scambi ---

func test_exchange_runs_announce_calibrate_defend():
	var d := _duel()
	assert_eq(d.stage, BossDuel.Stage.ANNOUNCE)
	assert_eq(d.command, "maglio_perforante")
	assert_false(d.ordered)
	_until(d, BossDuel.Stage.CALIBRATE)
	d.needle = d.zone_center
	d.calibrate()
	assert_eq(d.aim, BossDuel.AIM_CRITICAL, "Dead centre: critical")
	assert_eq(d.stage, BossDuel.Stage.DEFEND)
	d.defend(BossDuel.BLOWS[d.blow]["answer"])
	assert_eq(d.guard, BossDuel.GUARD_RIGHT)
	assert_eq(d.stage, BossDuel.Stage.AFTER, "Both hits resolved")
	assert_gt(d.last_result["dealt"], 0)
	_until(d, BossDuel.Stage.ANNOUNCE)
	assert_eq(d.aim, 1.0, "A new exchange starts clean")


func test_missed_windows_are_penalised():
	var d := _duel()
	_until(d, BossDuel.Stage.DEFEND)
	assert_eq(d.aim, BossDuel.AIM_MISS, "No click: weak hit")
	_until(d, BossDuel.Stage.AFTER)
	assert_eq(d.guard, BossDuel.GUARD_WRONG, "No answer: full blow and more")


func test_wrong_defence():
	var d := _duel()
	_until(d, BossDuel.Stage.DEFEND)
	d.defend("evasione" if BossDuel.BLOWS[d.blow]["answer"] == "scudo" else "scudo")
	assert_eq(d.guard, BossDuel.GUARD_WRONG)


func test_skill_widens_the_green_zone():
	var d := _duel()
	var narrow := d.zone_half
	_pilot.stats["tecnica"] = 10
	_until(d, BossDuel.Stage.AFTER)
	_until(d, BossDuel.Stage.ANNOUNCE)
	assert_gt(d.zone_half, narrow)


# --- Ordini ---

func test_order_replaces_the_pilot_call():
	var d := _duel()
	assert_eq(d.order("scudo_energetico"), "")
	assert_eq(d.command, "scudo_energetico")
	assert_true(d.ordered)
	d.step(BossDuel.ANNOUNCE_SECONDS)
	assert_eq(d.stage, BossDuel.Stage.DEFEND, "A shield needs no calibration")


func test_late_order_waits_for_the_next_exchange():
	var d := _duel()
	_until(d, BossDuel.Stage.CALIBRATE)
	d.order("attacco_combinato")
	assert_eq(d.command, "maglio_perforante")
	_until(d, BossDuel.Stage.AFTER)
	_until(d, BossDuel.Stage.ANNOUNCE)
	assert_eq(d.command, "attacco_combinato")
	assert_true(d.ordered)


func test_refused_order_keeps_the_pilot_call():
	var d := _duel()
	assert_ne(d.order("colpo_finale"), "", "Finisher still locked")
	assert_eq(d.command, "maglio_perforante")


# --- Automatico ---

func test_auto_duel_is_neutral_and_finishes():
	_cm.boss["hp"] = 300
	_cm.boss["max_hp"] = 300
	var d := _duel(true)
	var guard := 0
	while d.stage != BossDuel.Stage.OVER and guard < 5000:
		d.step(0.05)
		if d.stage == BossDuel.Stage.AFTER:
			assert_eq(d.last_result.get("command", "") != "" , true)
		guard += 1
	assert_eq(d.stage, BossDuel.Stage.OVER, "The fight ends on its own")
	assert_ne(_cm.current_phase, CombatManager.CombatPhase.ROBOT)


# --- Console ---

func test_console_runs_the_duel():
	var view: Control = load("res://scenes/combat/combat_phase_robot.tscn").instantiate()
	add_child_autofree(view)
	view.set_process(false)
	view.set_combat_manager(_cm)
	var d: BossDuel = view.duel
	# Il duello della vista estrae a caso un guasto (che può spegnere la calibrazione): qui niente
	d.crisis_at = -1
	d.crisis = null
	assert_string_contains(view.call_label.text, "Maglio Perforante", "The pilot's call is shown")
	view._on_command_pressed("scudo_energetico")
	assert_string_contains(view.call_label.text, "Ordine")
	view._on_command_pressed("maglio_perforante")
	view._process(BossDuel.ANNOUNCE_SECONDS)
	assert_eq(d.stage, BossDuel.Stage.CALIBRATE)
	d.needle = d.zone_center
	view._calibrate()
	assert_eq(d.aim, BossDuel.AIM_CRITICAL)
	assert_true(view.defense_box.visible, "Alarm: shield and evasion buttons")
	view._defend(BossDuel.BLOWS[d.blow]["answer"])
	assert_false(view.defense_box.visible)
	assert_string_contains(view.log_label.text, "CRITICO")
	view._toggle_pause()
	var t := d.stage_time
	view._process(1.0)
	assert_eq(d.stage_time, t, "Paused")
