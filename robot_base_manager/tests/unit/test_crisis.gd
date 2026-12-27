# test_crisis.gd - Unit test dei guasti della console e degli imprevisti delle Tesi
# (task.md §6.3-6.4), a scambi e non a tempo: conseguenze, «Ripara il guasto», frasi alla
# radio, bonus di chi risolve subito.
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
	d.crisis_at = -1
	d.calibration = false
	d.crisis = _crisis(kind)
	return d


func _next(d: BossDuel) -> void:
	GameState.robot.hp = GameState.robot.max_hp
	d.confirm()
	while d.stage != BossDuel.Stage.DECIDE:
		if d.stage == BossDuel.Stage.DEFEND:
			for b in d.defense.blows:
				b["result"] = "bene"
			d.defense.done = true
		d.step(0.2)


# --- Guasti ---

func test_cable_takes_a_defence_offline_until_repaired():
	var d := _duel_with(ConsoleCrisis.Kind.CAVO)
	d.crisis.system = "scudo"
	d.intent = "carica"
	d._boss_turn()
	assert_eq(d.defense.offline, "para", "No parrying")
	d.stage = BossDuel.Stage.DECIDE
	assert_true("ripara" in d.moves())
	assert_eq(d.order("ripara"), "")
	_next(d)
	assert_true(d.crisis.resolved)
	assert_false("ripara" in d.moves())
	d.intent = "carica"
	d.staggered = false
	d.last_result = {}
	d._boss_turn()
	assert_eq(d.defense.offline, "", "Back online")


func test_cable_on_calibration_skips_it():
	var d := _duel_with(ConsoleCrisis.Kind.CAVO)
	d.calibration = true
	d.crisis.system = "calibrazione"
	d.order("maglio_perforante")
	assert_false(d.can_test())
	d.crisis.repair()
	assert_true(d.can_test())


func test_reactor_weakens_then_burns():
	var c := _crisis(ConsoleCrisis.Kind.REATTORE)
	assert_eq(c.attack_factor(), ConsoleCrisis.HEAT_ATTACK, "Hot reactor: weaker attacks")
	assert_eq(c.on_exchange(100), 0, "One exchange of grace")
	assert_eq(c.on_exchange(100), int(100 * ConsoleCrisis.OVERHEAT_DAMAGE), "Then it hurts the Robot")
	assert_true(c.repair())
	assert_eq(c.attack_factor(), 1.0)
	assert_false(c.fast, "Too slow for the bonus")


func test_repair_gives_up_the_attack():
	var d := _duel_with(ConsoleCrisis.Kind.REATTORE)
	var hp: int = _cm.boss["hp"]
	d.order("ripara")
	d.confirm()
	assert_eq(_cm.boss["hp"], hp, "Nobody is shooting")
	assert_true(d.crisis.resolved)


func test_panic_is_calmed_by_the_right_phrase():
	var c := _crisis(ConsoleCrisis.Kind.PANICO)
	assert_true(c.ignores_orders())
	assert_false(c.can_repair(), "People are not repaired")
	assert_true(c.right_phrase() in c.phrases)
	var stress := _pilot.stress
	var wrong := c.phrases.find(c.phrases.filter(func(p): return p != c.right_phrase())[0])
	assert_false(c.say(wrong))
	assert_eq(_pilot.stress, stress + ConsoleCrisis.PANIC_STRESS)
	assert_false(c.say(c.phrases.find(c.right_phrase())), "One phrase per exchange")
	c.on_exchange(100)
	assert_true(c.say(c.phrases.find(c.right_phrase())))
	assert_true(c.resolved)
	assert_eq(c.right_phrase(), ConsoleCrisis.PHRASES[StaffData.Trait.PRUDENTE], "Prudent pilot")


func test_panicking_pilot_ignores_orders():
	var d := _duel_with(ConsoleCrisis.Kind.PANICO)
	d.command = "maglio_perforante"
	assert_ne(d.order("attacco_combinato"), "")
	assert_false(d.ordered)


# --- Imprevisti delle Tesi ---

func test_steam_bursts_after_three_exchanges():
	var c := _crisis(ConsoleCrisis.Kind.VAPORE)
	var damage := 0
	for i in ConsoleCrisis.BURST_AFTER:
		assert_false(c.resolved)
		damage += c.on_exchange(100)
	assert_eq(damage, int(100 * ConsoleCrisis.BURST_DAMAGE), "Burst")
	assert_true(c.resolved)
	var saved := _crisis(ConsoleCrisis.Kind.VAPORE)
	saved.on_exchange(100)
	assert_true(saved.repair())
	assert_eq(saved.on_exchange(100), 0)


func test_quantum_inversion_swaps_defences_for_two_exchanges():
	var d := _duel_with(ConsoleCrisis.Kind.INVERSIONE)
	d.intent = "carica"
	d._boss_turn()
	assert_eq(d.defense.answer("B"), "giu", "Inverted: down jumps")
	assert_eq(d.defense.answer("D"), "para", "Parrying is still Space")
	d.stage = BossDuel.Stage.DECIDE
	_next(d)
	assert_false(d.crisis.resolved)
	_next(d)
	assert_true(d.crisis.resolved, "Passes on its own")


func test_polarity_blocks_the_finisher():
	var d := _duel_with(ConsoleCrisis.Kind.POLARITA)
	_cm.boss["hp"] = 100
	assert_ne(d.order("colpo_finale"), "")
	d.crisis.repair()
	assert_eq(d.order("colpo_finale"), "")


func test_blackout_hides_the_boss_until_the_light_is_back():
	var d := _duel_with(ConsoleCrisis.Kind.BLACKOUT)
	assert_true(d.intent_hidden())
	var c := d.crisis
	assert_false(c.divert_batteries(), "No batteries yet")
	var bm := BaseManager.new()
	add_child_autofree(bm)
	var acc := bm.build_room(RoomData.RoomType.ACCUMULATORE, Vector2i.ZERO)
	GameState.base_graph.nodes[acc].battery_charge = 50.0
	assert_true(c.divert_batteries())
	assert_eq(GameState.base_graph.nodes[acc].battery_charge, 50.0 - ConsoleCrisis.BLACKOUT_CHARGE)
	assert_false(d.intent_hidden())


func test_infection_drains_until_repaired():
	var c := _crisis(ConsoleCrisis.Kind.INFEZIONE)
	assert_eq(c.on_exchange(100), int(100 * ConsoleCrisis.INFECTION_DRAIN))
	c.repair()
	assert_eq(c.on_exchange(100), 0)


func test_psychic_resonance_needs_two_phrases():
	var c := _crisis(ConsoleCrisis.Kind.RISONANZA)
	assert_true(c.say(c.phrases.find(c.right_phrase())))
	assert_false(c.resolved, "One more")
	c.on_exchange(100)
	assert_true(c.say(c.phrases.find(c.right_phrase())))
	assert_true(c.resolved)


# --- Bonus e frequenza ---

func test_fixing_at_once_boosts_the_next_exchanges():
	var d := _duel_with(ConsoleCrisis.Kind.REATTORE)
	d.order("ripara")
	_next(d)
	assert_true(d.crisis.fast)
	assert_eq(d.boost, BossDuel.BOOST_EXCHANGES)
	d.covered = ""
	d.momentum = 0
	d.intent = "carica"
	var boosted := d.attack_factor("maglio_perforante", "corpo")
	d.boost = 0
	assert_almost_eq(boosted, d.attack_factor("maglio_perforante", "corpo") * ConsoleCrisis.BOOST_AIM, 0.001)
	d.boost = BossDuel.BOOST_EXCHANGES
	_next(d)
	_next(d)
	assert_eq(d.boost, 0, "Only two exchanges")


func test_crises_never_kill_the_robot_by_themselves():
	var d := _duel_with(ConsoleCrisis.Kind.INFEZIONE)
	GameState.robot.hp = 1
	d._damage_robot(50)
	assert_eq(GameState.robot.hp, 1)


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

func _view(kind: ConsoleCrisis.Kind) -> Control:
	var view: Control = load("res://scenes/combat/combat_phase_robot.tscn").instantiate()
	add_child_autofree(view)
	view.set_process(false)
	view.set_combat_manager(_cm)
	view.duel.crisis_at = -1
	view.duel.crisis = null
	view._refresh()
	assert_false(view.crisis_box.visible, "No crisis, no panel")
	view.duel.crisis = _crisis(kind)
	view._refresh()
	return view


func test_console_shows_the_radio_phrases():
	var view := _view(ConsoleCrisis.Kind.PANICO)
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


func test_console_offers_the_repair():
	var view := _view(ConsoleCrisis.Kind.REATTORE)
	assert_true(view.console._buttons.has("ripara"))
	view.console.move_chosen.emit("ripara")
	assert_eq(view.duel.command, "ripara")
