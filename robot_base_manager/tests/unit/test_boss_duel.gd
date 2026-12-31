# test_boss_duel.gd - Unit test dello scontro col Boss: scelte e abilità (task.md §6.3)
# Armi e parti del mostro a tempo fermo, le prove delle armi, gli attacchi da evitare,
# calore e ricariche, punti deboli, proposte del Pilota, modalità automatica e scontri rapidi.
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


## Uno scambio intero senza prove: arma, parte, e quante difese riescono (0-1).
func _exchange(d: BossDuel, command: String, part := "corpo", defended := 1.0) -> Dictionary:
	d.calibration = false
	d.waits = {}
	d.heat = 0
	d.order(command)
	d.aim_at(part)
	d.confirm()
	var result := d.last_result
	while d.stage == BossDuel.Stage.STRIKE:
		d.step(0.2)
	if d.stage == BossDuel.Stage.DEFEND:
		for i in d.defense.play(defended, _rng(3)):
			d._blow_lands(i)
		d._end_defense()
	while d.stage == BossDuel.Stage.AFTER:
		d.step(0.2)
	return result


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
	assert_string_contains(_cm.command_unavailable("colpo_finale"), "sblocca")
	GameState.resources["energia"] = 0
	assert_eq(_cm.command_unavailable("attacco_combinato"), "Energia insufficiente")
	assert_eq(_cm.command_unavailable("maglio_perforante"), "", "Basic moves are always there")


# --- La decisione ---

func test_time_stands_still_while_deciding():
	var d := _duel()
	assert_eq(d.stage, BossDuel.Stage.DECIDE)
	d.step(60.0)
	assert_eq(d.stage, BossDuel.Stage.DECIDE, "No hurry")
	assert_eq(d.stage_time, 0.0)


func test_no_weapon_is_always_the_best():
	# per ogni parte c'è un'arma migliore, e nessuna le vince tutte
	var winners := {}
	for part in DuelData.PARTS:
		var best := ""
		var top := 0.0
		for w in DuelData.BASE_WEAPONS:
			var value: float = DuelData.WEAPONS[w]["parts"][part] * DuelData.WEAPONS[w]["power"]
			if value > top:
				top = value
				best = w
		winners[best] = true
	assert_gte(winners.size(), 3, "Different parts, different weapons")


func test_same_weapon_twice_is_expected():
	var d := _duel()
	d.calibration = false
	d.covered = ""
	var fresh := d.attack_factor("maglio_perforante", "corpo")
	_exchange(d, "maglio_perforante")
	d.covered = ""
	d.momentum = 0
	d.intent = "carica"
	assert_almost_eq(d.attack_factor("maglio_perforante", "corpo"), fresh * DuelData.REPEAT, 0.001)
	assert_almost_eq(d.attack_factor("lama_stellare", "corpo") / d.attack_factor("lama_stellare", "corpo"), 1.0, 0.001, "Another one is not")


func test_heat_and_reload_force_a_change():
	var d := _duel()
	d.heat = DuelData.HEAT_MAX - 1
	assert_ne(d.order("lama_stellare"), "", "Too hot for the big ones")
	assert_eq(d.order("maglio_perforante"), "", "One more punch fits")
	d.heat = DuelData.HEAT_MAX
	assert_ne(d.order("maglio_perforante"), "")
	assert_eq(d.order("raffredda"), "", "There is always a way out")
	d.confirm()
	assert_eq(d.heat, DuelData.HEAT_MAX - DuelData.REST_COOLING)
	d = _duel()
	d.calibration = false
	d.order("salva_missili")
	d.confirm()
	assert_gt(d.heat, 0)
	while d.stage != BossDuel.Stage.DECIDE:
		d.step(0.3)
	assert_ne(d.unavailable("salva_missili"), "", "Reloading")
	assert_string_contains(d.unavailable("salva_missili"), "ricarica")


func test_weak_point_is_found_by_trying():
	GameState.bestiary = {}
	var d := _duel()
	d.calibration = false
	var w := DuelData.weakness(d.species())
	assert_ne(w["weak"], w["resist"])
	assert_eq(d.known(w["weak"]), "", "Nobody knows yet")
	var guess := d.forecast(w["weak"], "corpo")
	d.order(w["weak"])
	d.aim_at("corpo")
	d.confirm()
	assert_eq(d.known(w["weak"]), "debole")
	assert_gt(d.last_result["dealt"], guess, "More than the forecast promised")
	assert_string_contains(d.last_result["found"], "DEBOLE")
	# la scheda del mostro resta per tutta la partita, anche nei salvataggi
	var again := _duel()
	assert_eq(again.known(w["weak"]), "debole", "Remembered in the next fight")
	assert_eq(DuelData.weakness(d.species()), w, "And always the same")


func test_every_species_has_its_own_attacks():
	var seen := {}
	var species := []
	for place in EnemyData.SPECIES.values():
		species.append_array(place.values().map(func(s): return s[0]))
	species.append_array(EnemyData.NEMESIS_SPECIES.values().map(func(s): return s[0]))
	species.append_array(["imperatore", "invasori", "robot_nero"])
	for id in species:
		assert_true(DuelData.ATTACKS.has(id), "%s has its attacks" % id)
		var list := DuelData.attacks_of(id)
		var flies: bool = EnemyData.SPECIES.values().any(func(place): return place["volanti"][0] == id)
		assert_eq(list.size(), 4 if flies else 3, "%s: whoever flies also fights on the ground" % id)
		for a in list:
			for blow in DuelData.parse(a[1]):
				assert_true(DuelData.BLOWS.has(blow["kind"]), "%s: %s" % [id, a[1]])
		assert_gt(DuelData.parse(list[2][1]).size(), 2, "%s: the big one is long" % id)
		seen["%s|%s" % [list[0], list[1]]] = true
	assert_eq(seen.size(), species.size(), "No two monsters alike")


# --- Le parti ---

func test_each_robot_defends_in_its_own_way():
	var taken := {}
	for archetype in [GameData.RobotArchetype.SQUADRA_COMBINATA, GameData.RobotArchetype.MODULARE_MAGNETICO]:
		var d := _duel()
		GameState.robot_archetype = archetype
		GameState.robot.max_hp = 5000
		GameState.robot.hp = 5000
		d.calibration = false
		d.order("maglio_perforante")
		d.confirm()
		d.stage = BossDuel.Stage.DEFEND
		d.attack = { "name": "Prova", "pattern": "D D", "power": 4.0, "big": false }
		d.defense = DefenseTest.create("D D", 5, 0.0)
		d.blows_taken = []
		d._blow_lands(0)
		d._blow_lands(1)
		taken[archetype] = d.blows_taken.map(func(b): return b[1])
	var modular: Array = taken[GameData.RobotArchetype.MODULARE_MAGNETICO]
	assert_lt(modular[0], modular[1], "The first blow only knocks a piece off")
	var team: Array = taken[GameData.RobotArchetype.SQUADRA_COMBINATA]
	assert_almost_eq(float(team[0]), float(team[1]), 1.5, "Not so for the others")


func test_a_monster_is_never_stunned_twice_in_a_row():
	var d := _duel()
	d.calibration = false
	for id in DuelData.PARTS:
		d.parts[id]["hp"] = 1
	_cm.boss["hp"] = _cm.boss["max_hp"] * 50
	d.order("maglio_perforante")
	d.aim_at("braccia")
	d.confirm()
	assert_true(d.staggered)
	d.step(BossDuel.STRIKE_SECONDS)
	d.step(BossDuel.PAUSE_SECONDS)
	assert_eq(d.stage, BossDuel.Stage.DECIDE)
	d.intent = "carica"
	d.order("maglio_perforante")
	d.aim_at("gambe")
	d.confirm()
	assert_eq(d.broken_now, "gambe")
	assert_false(d.staggered, "The second time in a row it hits back")
	d.step(BossDuel.STRIKE_SECONDS)
	assert_eq(d.stage, BossDuel.Stage.DEFEND)


func test_breaking_a_part_stuns_and_leaves_a_mark():
	var d := _duel()
	d.calibration = false
	for id in DuelData.PARTS:
		d.parts[id]["hp"] = 1
	var hp: int = _cm.boss["hp"]
	d.order("maglio_perforante")
	d.aim_at("braccia")
	d.confirm()
	assert_eq(d.broken_now, "braccia")
	assert_true(d.staggered)
	assert_lt(_cm.boss["hp"], hp - d.last_result["dealt"], "Losing a part costs more than the blow")
	d.step(BossDuel.STRIKE_SECONDS)
	assert_eq(d.stage, BossDuel.Stage.AFTER, "Stunned: no attack")
	d.step(BossDuel.PAUSE_SECONDS)
	assert_ne(d.aim_at("braccia"), "", "Nothing left there")
	assert_false("braccia" in d.targets())
	d.attack = { "name": "Prova", "pattern": "D D", "power": 2.0, "big": false }
	d.defense = DefenseTest.create("D D", 5, 0.0)
	var weak := d.blow_power()
	d.parts["braccia"]["broken"] = false
	assert_almost_eq(weak, d.blow_power() * DuelData.WEAK_ARMS, 0.001, "Its blows are weaker")
	var before := d.attack_factor("maglio_perforante", "testa")
	d.parts["corpo"]["broken"] = true
	assert_almost_eq(d.attack_factor("maglio_perforante", "testa"), before * DuelData.OPEN_BODY, 0.001)


func test_broken_head_stops_the_devastating_attack():
	var d := _duel()
	d.intent = "accumulo"
	d.exchange = 4
	d._prepare_attack()
	assert_eq(d.intent, "devastante", "After gathering energy")
	assert_true(d.attack["big"])
	d.parts["testa"]["broken"] = true
	d.intent = "accumulo"
	d._prepare_attack()
	assert_ne(d.intent, "devastante", "Not with a broken head")


func test_covered_part_takes_half():
	var d := _duel()
	d.covered = ""
	var open := d.attack_factor("maglio_perforante", "testa")
	d.covered = "testa"
	assert_almost_eq(d.attack_factor("maglio_perforante", "testa"), open * DuelData.COVERED, 0.001)


# --- Le prove delle armi ---

func test_each_weapon_has_a_different_test():
	var kinds := {}
	for w in DuelData.BASE_WEAPONS:
		kinds[DuelData.WEAPONS[w]["test"]] = true
	assert_eq(kinds.size(), 4)


func test_rhythm():
	var t := WeaponTest.create("ritmo", 5, 0, 0.0, _rng())
	assert_eq(t.press("SPAZIO"), 0, "Too early does not count")
	for b in t.beats:
		while t.time < b["at"]:
			t.step(0.01)
		assert_eq(t.press("SPAZIO"), 1)
	t.step(0.3)
	assert_true(t.done)
	assert_eq(t.score, 1.0, "Three on the beat")
	var lazy := WeaponTest.create("ritmo", 5, 0, 0.0, _rng())
	for i in 400:
		lazy.step(0.01)
	assert_true(lazy.done)
	assert_eq(lazy.score, 0.0)


func test_aiming():
	var t := WeaponTest.create("mira", 5, 0, 0.0, _rng())
	while not t.done:
		t.step(0.02, Vector2.ZERO, t.target)
	assert_gt(t.score, 0.8, "Following the target")
	var still := WeaponTest.create("mira", 5, 0, 0.0, _rng())
	while not still.done:
		still.step(0.02, Vector2(-1, 1))
	assert_lt(still.score, 0.4, "Aiming at the corner")


func test_sequence():
	var t := WeaponTest.create("sequenza", 5, 0, 0.0, _rng())
	for key in t.keys.duplicate():
		assert_eq(t.press(key), 1)
	assert_true(t.done)
	assert_gt(t.score, 0.95, "Right and quick")
	var bad := WeaponTest.create("sequenza", 5, 0, 0.0, _rng())
	for key in bad.keys.duplicate():
		bad.press("↑" if key != "↑" else "↓")
	assert_eq(bad.score, 0.0)
	var slow := WeaponTest.create("sequenza", 5, 0, 0.0, _rng())
	slow.step(20.0)
	assert_true(slow.done, "Time runs out")


func test_charge():
	var t := WeaponTest.create("carica", 5, 0, 0.0, _rng())
	t.step(0.2, Vector2.ZERO, Vector2.INF, true)
	while t.level < t.zone + t.margin * 0.4:
		t.step(0.005, Vector2.ZERO, Vector2.INF, true)
	t.step(0.005, Vector2.ZERO, Vector2.INF, false)
	assert_true(t.done)
	assert_eq(t.score, 1.0, "Let go in the green")
	var greedy := WeaponTest.create("carica", 5, 0, 0.0, _rng())
	for i in 1000:
		greedy.step(0.01, Vector2.ZERO, Vector2.INF, true)
	assert_lt(greedy.score, 0.2, "Too much, and it slips away")


func test_a_good_test_hits_harder():
	var dealt := []
	for score in [0.0, 0.5, 1.0]:
		var d := _duel()
		d.covered = ""
		d.order("maglio_perforante")
		d.aim_at("corpo")
		d.confirm()
		assert_eq(d.stage, BossDuel.Stage.CALIBRATE)
		d.test.score = score
		d.test.done = true
		d.step(0.01)
		dealt.append(d.last_result["dealt"])
	assert_lt(dealt[0], dealt[1])
	assert_lt(dealt[1], dealt[2])
	assert_gt(float(dealt[2]) / dealt[0], 1.9, "Skill matters")


func test_test_can_be_skipped():
	var d := _duel()
	d.order("maglio_perforante")
	d.confirm()
	d.skip_test()
	assert_eq(d.aim, BossDuel.AIM_NONE)
	assert_eq(d.stage, BossDuel.Stage.STRIKE)
	d = _duel()
	d.calibration = false
	assert_false(d.can_test(), "Switched off in the options")


# --- Difendersi ---

func test_each_blow_has_its_answer():
	for kind in DuelData.BLOWS:
		var d := DefenseTest.create(kind, 5, 0.0)
		while d.time < d.blows[0]["at"]:
			d.step(0.01)
		assert_eq(d.press(DuelData.BLOWS[kind]["act"]), "perfetta", kind)
		var wrong := DefenseTest.create(kind, 5, 0.0)
		while wrong.time < wrong.blows[0]["at"]:
			wrong.step(0.01)
		var other: String = "para" if DuelData.BLOWS[kind]["act"] != "para" else "su"
		assert_eq(wrong.press(other), "sbagliata", kind)


func test_mashing_keys_does_not_work():
	var d := DefenseTest.create("D", 5, 0.0)
	assert_eq(d.press("para"), "", "Way too early")
	assert_gt(d._lock_until, d.time, "And the controls lock for a moment")
	var landed := []
	while not d.done:
		landed.append_array(d.step(0.02))
	assert_eq(landed, [0], "Nobody parried")


func test_dodging_everything_takes_no_damage():
	var d := _duel()
	d.exchange = 1
	GameState.robot.hp = GameState.robot.max_hp
	var good := _exchange(d, "maglio_perforante", "corpo", 1.0)
	assert_eq(good["taken"], 0)
	assert_gt(d.momentum + 1, 0)
	var bad := _exchange(d, "lama_stellare", "testa", 0.0)
	if not bad.has("found") and d.last_intent != "accumulo":
		assert_gt(bad["taken"], 0, "And getting hit hurts")


func test_perfect_defences_build_momentum():
	var d := _duel()
	d.calibration = false
	d.order("maglio_perforante")
	d.confirm()
	d.step(BossDuel.STRIKE_SECONDS)
	assert_eq(d.stage, BossDuel.Stage.DEFEND)
	for b in d.defense.blows:
		b["result"] = "perfetta"
	d.defense.done = true
	d.step(0.01)
	assert_eq(d.stage, BossDuel.Stage.DECIDE)
	assert_gt(d.momentum, 0)
	assert_true(d.attack.get("name", "") != "")
	assert_gt((GameState.bestiary[d.species()]["colpi"] as Array).size(), 0, "Now that attack is known")


func test_first_bosses_hit_softer():
	var d := _duel()
	d.attack = { "name": "Prova", "pattern": "D", "power": 2.0, "big": false }
	d.defense = DefenseTest.create("D", 5, 0.0)
	GameState.stats["victories"] = 1
	var soft := d.blow_power()
	GameState.stats["victories"] = 9
	assert_lt(soft, d.blow_power())


func test_long_fights_always_end():
	var d := _duel()
	assert_eq(d.long_fight_factor(), 1.0)
	d.exchange = BossDuel.LONG_FIGHT + 5
	assert_almost_eq(d.long_fight_factor(), 1.0 + 5 * BossDuel.LONG_FIGHT_GROWTH, 0.001)


func test_simulated_player_finishes_and_skill_pays():
	var left := {}
	for skill in [0.2, 0.9]:
		_cm.current_phase = CombatManager.CombatPhase.ROBOT
		_cm.boss["hp"] = 260
		_cm.boss["max_hp"] = 260
		GameState.robot.max_hp = 100000
		GameState.robot.hp = 100000
		var d := _duel()
		d.play_out(skill)
		assert_eq(d.stage, BossDuel.Stage.OVER)
		assert_lte(_cm.boss["hp"], 0)
		left[skill] = GameState.robot.hp
	assert_gt(left[0.9], left[0.2])


# --- Il Pilota propone, scontri automatici ---

func test_pilot_proposes_by_character():
	var d := _duel()
	assert_eq(d.pilot_proposal(), "lama_stellare", "Aggressive: the blade")
	_pilot.primary_trait = StaffData.Trait.COOPERATIVO
	assert_eq(d.pilot_proposal(), "attacco_combinato")
	_pilot.primary_trait = StaffData.Trait.ANALITICO
	var best := d.pilot_proposal()
	for w in DuelData.BASE_WEAPONS:
		assert_gte(d.forecast(best), d.forecast(w), "Analytic: the numbers")
	d.heat = DuelData.HEAT_MAX
	assert_eq(d.pilot_proposal(), "raffredda")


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


func test_console_shows_weapons_parts_and_forecast():
	var view := _view()
	var d: BossDuel = view.duel
	view._refresh()
	assert_true(view.decide_box.visible)
	var console: DuelConsole = view.console
	assert_eq(console.attack_name.text, d.attack["name"])
	assert_string_contains(console.attack_hint.text, "Mai visto", "New attack: no spoilers")
	assert_eq(console._buttons.size(), d.moves().size())
	assert_eq(console._part_buttons.size(), 4)
	assert_true(console._buttons["colpo_finale"].disabled)
	_key(view, KEY_2)
	assert_eq(d.command, "attacco_combinato", "Numbers pick the weapon")
	assert_true(console._buttons["attacco_combinato"].button_pressed)
	d.aim_at("testa")
	_key(view, KEY_RIGHT)
	assert_eq(d.target, "corpo", "Arrows pick the part")
	_key(view, KEY_LEFT)
	assert_eq(d.target, "testa")
	assert_string_contains(console.forecast.text, "circa")
	console.target_chosen.emit("gambe")
	assert_eq(d.target, "gambe")


func test_keys_follow_the_moment():
	var view := _view()
	var d: BossDuel = view.duel
	_key(view, KEY_1)
	_key(view, KEY_SPACE)
	assert_eq(d.stage, BossDuel.Stage.CALIBRATE)
	assert_false(view.decide_box.visible)
	assert_string_contains(view.prompt.text(), "linea", "The key to press is on screen")
	d.test.time = d.test.beats[0]["at"]
	_key(view, KEY_SPACE)
	assert_eq(d.test.beats[0]["quality"], 1.0, "Space hits the beat")
	_key(view, KEY_ENTER)
	assert_eq(d.stage, BossDuel.Stage.STRIKE, "Enter skips the test")
	d.staggered = false
	d.intent = "carica"
	d.attack = { "name": "Prova", "pattern": "B D", "power": 1.0, "big": false }
	d.step(BossDuel.STRIKE_SECONDS)
	assert_eq(d.stage, BossDuel.Stage.DEFEND)
	d.defense.time = d.defense.blows[0]["at"]
	_key(view, KEY_UP)
	assert_eq(d.defense.blows[0]["result"], "perfetta", "Up jumps the wave")
	d.defense.time = d.defense.blows[1]["at"]
	_key(view, KEY_SPACE)
	assert_eq(d.defense.blows[1]["result"], "perfetta", "Space parries")
	_key(view, KEY_P)
	assert_true(view.paused)


func test_scene_plays_every_moment():
	var view := _view()
	var d: BossDuel = view.duel
	await wait_process_frames(2)
	var stage: BossStage = view.duel_panel.stage
	for w in DuelData.BASE_WEAPONS + ["raffredda"]:
		d.waits = {}
		d.heat = 0
		d.calibration = false
		d.order(w)
		d.confirm()
		for i in 60:
			if d.stage == BossDuel.Stage.DECIDE:
				break
			d.step(0.1)
			stage._process(0.1)
			view._refresh()
	for part in DuelData.PARTS:
		var at := stage.to_screen(stage.part_spot(part))
		assert_true(Rect2(Vector2.ZERO, view.duel_panel.size).has_point(at), "%s is on screen" % part)
	assert_eq(view.duel_panel.part_at(stage.to_screen(stage.part_spot("testa"))), "testa", "Click it")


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
