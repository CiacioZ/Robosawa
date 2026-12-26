# test_crisis.gd - Unit test dei guasti della console e degli imprevisti delle Tesi
# (task.md §6.3-6.4): riparazioni, penalità, bonus della riparazione rapida e loro
# effetto sugli scambi col Boss.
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
	_pilot.primary_trait = StaffData.Trait.PRUDENTE
	_pilot.secondary_trait = StaffData.Trait.ANALITICO
	sm.assign_to_robot(_pilot)
	GameState.next_enemy = {}
	_cm = CombatManager.new()
	add_child_autofree(_cm)
	assert_true(_cm.start_combat())
	for e in _cm.enemies:
		e["hp"] = 0
	_cm.enemies[0]["hp"] = 1
	_cm.fire_barrage(_cm.enemy_pos(_cm.enemies[0]))
	_cm.boss["hp"] = 100000
	_cm.boss["max_hp"] = 100000


func _rng(s: int = 1) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	return rng


func _crisis(kind: ConsoleCrisis.Kind) -> ConsoleCrisis:
	var c := ConsoleCrisis.new()
	c.setup(kind, _pilot, _rng())
	return c


## Duello con una crisi già in corso, al primo scambio.
func _duel_with(kind: ConsoleCrisis.Kind) -> BossDuel:
	var d := BossDuel.new()
	d.setup(_cm, _rng())
	d.crisis = _crisis(kind)
	return d


func _until(d: BossDuel, stage: BossDuel.Stage) -> void:
	var guard := 0
	while d.stage != stage and guard < 300:
		d.step(0.05)
		guard += 1


# --- Guasti ---

func test_cable_reconnect_by_colour():
	var c := _crisis(ConsoleCrisis.Kind.CAVO)
	assert_true(c.system in ConsoleCrisis.CABLE_SYSTEMS)
	var wrong := (c.sockets.find("rosso") + 1) % 3
	c.select_plug("rosso")
	assert_false(c.plug_into(wrong), "Wrong socket")
	for color in ConsoleCrisis.CABLE_COLORS:
		c.select_plug(color)
		assert_true(c.plug_into(c.sockets.find(color)))
	assert_true(c.resolved)
	assert_true(c.fast, "Fixed within the fast window")


func test_cable_takes_a_system_offline():
	var d := _duel_with(ConsoleCrisis.Kind.CAVO)
	d.crisis.system = "scudo"
	_until(d, BossDuel.Stage.DEFEND)
	d.blow = "carica"
	d.defend("scudo")
	assert_eq(d.guard, BossDuel.GUARD_WRONG, "Shield offline: no protection")


func test_reactor_cools_down_or_overheats():
	var c := _crisis(ConsoleCrisis.Kind.REATTORE)
	assert_eq(c.attack_factor(), ConsoleCrisis.HEAT_ATTACK, "Hot reactor: weaker attacks")
	var damage := 0
	for i in 40:
		damage += c.step(0.1, 100)
	assert_gt(damage, 0, "Left alone, it overheats and hurts the Robot")
	c.set_cooling(true)
	while not c.resolved:
		c.step(0.1, 100)
	assert_eq(c.attack_factor(), 1.0)
	assert_false(c.fast, "Too slow for the bonus")


func test_panic_is_calmed_by_the_right_phrase():
	var c := _crisis(ConsoleCrisis.Kind.PANICO)
	assert_true(c.ignores_orders())
	assert_true(c.right_phrase() in c.phrases)
	var stress := _pilot.stress
	var wrong := c.phrases.find(c.phrases.filter(func(p): return p != c.right_phrase())[0])
	assert_false(c.say(wrong))
	assert_eq(_pilot.stress, stress + ConsoleCrisis.PANIC_STRESS)
	assert_false(c.say(c.phrases.find(c.right_phrase())), "Wait after a wrong phrase")
	c.step(ConsoleCrisis.PANIC_COOLDOWN, 100)
	assert_true(c.say(c.phrases.find(c.right_phrase())))
	assert_true(c.resolved)
	assert_eq(c.right_phrase(), ConsoleCrisis.PHRASES[StaffData.Trait.PRUDENTE], "Prudent pilot")


func test_panicking_pilot_ignores_orders():
	var d := _duel_with(ConsoleCrisis.Kind.PANICO)
	assert_ne(d.order("scudo_energetico"), "")
	assert_false(d.ordered)


# --- Imprevisti delle Tesi ---

func test_steam_vent_timing():
	var early := _crisis(ConsoleCrisis.Kind.VAPORE)
	early.vent()
	assert_true(early.vented_early, "Too early: power loss")
	var good := _crisis(ConsoleCrisis.Kind.VAPORE)
	while good.level < ConsoleCrisis.VENT_FROM:
		good.step(0.1, 100)
	good.vent()
	assert_false(good.vented_early)
	var late := _crisis(ConsoleCrisis.Kind.VAPORE)
	var damage := 0
	while not late.resolved:
		damage += late.step(0.1, 100)
	assert_eq(damage, int(100 * ConsoleCrisis.BURST_DAMAGE), "Burst")


func test_quantum_inversion_swaps_defence_for_two_exchanges():
	var d := _duel_with(ConsoleCrisis.Kind.INVERSIONE)
	_until(d, BossDuel.Stage.DEFEND)
	d.blow = "carica"
	d.defend("evasione")
	assert_eq(d.guard, BossDuel.GUARD_RIGHT, "Inverted: E means Shield")
	var c := _crisis(ConsoleCrisis.Kind.INVERSIONE)
	c.on_exchange(100)
	c.on_exchange(100)
	assert_true(c.resolved, "Passes on its own")


func test_polarity_blocks_the_finisher():
	var d := _duel_with(ConsoleCrisis.Kind.POLARITA)
	_cm.boss["hp"] = 100
	assert_ne(d.order("colpo_finale"), "")
	d.crisis.flip_polarity()
	assert_eq(d.order("colpo_finale"), "")


func test_blackout_uses_battery_charge():
	var c := _crisis(ConsoleCrisis.Kind.BLACKOUT)
	assert_false(c.zone_visible(0.6), "The zone only flashes")
	assert_false(c.divert_batteries(), "No batteries yet")
	var bm := BaseManager.new()
	add_child_autofree(bm)
	var acc := bm.build_room(RoomData.RoomType.ACCUMULATORE, Vector2i.ZERO)
	GameState.base_graph.nodes[acc].battery_charge = 50.0
	assert_true(c.divert_batteries())
	assert_eq(GameState.base_graph.nodes[acc].battery_charge, 50.0 - ConsoleCrisis.BLACKOUT_CHARGE)
	assert_true(c.zone_visible(0.6))


func test_infection_drains_until_cleaned():
	var c := _crisis(ConsoleCrisis.Kind.INFEZIONE)
	assert_eq(c.on_exchange(100), int(100 * ConsoleCrisis.INFECTION_DRAIN * ConsoleCrisis.INFECTION_SPOTS))
	for i in ConsoleCrisis.INFECTION_SPOTS:
		c.clean(0)
	assert_true(c.resolved)
	assert_eq(c.on_exchange(100), 0)


func test_psychic_resonance_needs_two_phrases():
	var c := _crisis(ConsoleCrisis.Kind.RISONANZA)
	assert_true(c.say(c.phrases.find(c.right_phrase())))
	assert_false(c.resolved, "One more")
	assert_true(c.say(c.phrases.find(c.right_phrase())))
	assert_true(c.resolved)


# --- Bonus e frequenza ---

func test_fast_fix_boosts_the_next_exchanges():
	var d := _duel_with(ConsoleCrisis.Kind.POLARITA)
	d.crisis.flip_polarity()
	d.step(0.05)
	assert_gt(d.boost, 0, "Fast repair: boosted systems")
	_until(d, BossDuel.Stage.CALIBRATE)
	d.needle = d.zone_center
	d.calibrate()
	var boosted := BossDuel.AIM_CRITICAL * ConsoleCrisis.BOOST_AIM
	assert_almost_eq(d.aim * ConsoleCrisis.BOOST_AIM, boosted, 0.001)


func test_crises_never_kill_the_robot_by_themselves():
	var d := _duel_with(ConsoleCrisis.Kind.INFEZIONE)
	GameState.robot.hp = 1
	_until(d, BossDuel.Stage.AFTER)
	_until(d, BossDuel.Stage.ANNOUNCE)
	assert_gte(GameState.robot.hp, 0)


func test_auto_duel_has_no_crisis():
	for s in 20:
		var d := BossDuel.new()
		d.auto = true
		d.setup(_cm, _rng(s))
		assert_eq(d.crisis_at, -1, "Autopilot: crises cancel out on average")


func test_crises_are_rare():
	var count := 0
	for s in 400:
		var d := BossDuel.new()
		d.setup(_cm, _rng(s))
		if d.crisis_at != -1:
			count += 1
	assert_between(count, 80, 220, "Roughly one fight in three")


# --- Console ---

func test_console_shows_the_crisis_controls():
	var view: Control = load("res://scenes/combat/combat_phase_robot.tscn").instantiate()
	add_child_autofree(view)
	view.set_process(false)
	view.set_combat_manager(_cm)
	# Il duello della vista estrae a caso se e quando c'è un guasto: qui si parte senza
	view.duel.crisis_at = -1
	view.duel.crisis = null
	view._refresh()
	assert_false(view.crisis_box.visible, "No crisis, no panel")
	view.duel.crisis = _crisis(ConsoleCrisis.Kind.PANICO)
	view._refresh()
	assert_true(view.crisis_box.visible)
	assert_string_contains(view.crisis_label.text, "in panico")
	# I comandi di un guasto precedente restano in coda di eliminazione fino a fine frame
	var buttons: Array = view.crisis_controls.get_children().filter(
		func(c): return c is Button and not c.is_queued_for_deletion())
	assert_eq(buttons.size(), 3, "Three radio phrases")
	var right: Button = buttons.filter(func(b): return b.text.contains(view.duel.crisis.right_phrase()))[0]
	right.pressed.emit()
	assert_true(view.duel.crisis.resolved)
	assert_string_contains(view.crisis_label.text, "✅")


func test_console_reactor_key_cools():
	var view: Control = load("res://scenes/combat/combat_phase_robot.tscn").instantiate()
	add_child_autofree(view)
	view.set_process(false)
	view.set_combat_manager(_cm)
	view.duel.crisis = _crisis(ConsoleCrisis.Kind.REATTORE)
	var press := InputEventKey.new()
	press.keycode = KEY_R
	press.pressed = true
	view._unhandled_key_input(press)
	assert_true(view.duel.crisis.cooling, "Holding R cools")
	var release := InputEventKey.new()
	release.keycode = KEY_R
	release.pressed = false
	view._unhandled_key_input(release)
	assert_false(view.duel.crisis.cooling)
