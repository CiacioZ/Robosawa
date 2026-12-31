# test_sortie_game.gd - La Sortita pilotata dal giocatore: movimento, armi, nemici, capsule,
# nave madre, e gli effetti di Tesi, lancio e adattamenti (SortieGame, sortie_forces)
extends GutTest

const DT := 1.0 / 60.0

var _cm: CombatManager


func before_each():
	_start(GameData.EnergyType.NUCLEARE)


func _start(energy: int, archetype: int = GameData.RobotArchetype.SQUADRA_COMBINATA, zone := -1) -> void:
	GameState.start_new_game("Test", energy, GameData.BaseType.GEOFRONT, archetype, false, 3)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	var bm := BaseManager.new()
	add_child_autofree(bm)
	bm.build_room(RoomData.RoomType.HANGAR, Vector2i.ZERO)
	for i in 3:
		bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO)
	GameState.resources["fondi"] = 1000
	var sm := StaffManager.new()
	add_child_autofree(sm)
	for i in GameState.robot.get_required_pilots():
		var p := sm.recruit("PILOTA")
		p.stats = { "attacco": 5, "difesa": 5, "tecnica": 5 }
		p.lealta = 100
		sm.assign_to_robot(p)
	for i in GameState.robot.get_required_support():
		sm.assign_to_room(sm.recruit("TECNICO_HANGAR"), 0)
	GameState.combat_count = 4
	GameState.stats["victories"] = 4
	GameState.next_enemy = { "family": "veloci", "name": "Veloci", "nemesis": false, "ability": "", "level": 5 }
	_cm = CombatManager.new()
	add_child_autofree(_cm)
	_cm.plan = FightPlan.decide(false)
	_cm.start_combat(zone)


func _game(changes := {}) -> SortieGame:
	var forces := _cm.sortie_forces()
	forces.merge(changes, true)
	var g := SortieGame.create(forces, SortieGame.FIELD, 7)
	g.on_hit = _cm.sortie_hit
	return g


## Un campo vuoto con un solo alieno fermo davanti alla navicella.
func _duel(kind := "invasori", changes := {}) -> SortieGame:
	var g := _game(changes)
	g.waves = [[[kind, 1]]]
	g.wave = 1
	g._next_wave = -1.0
	var a := g._make_alien(kind, Vector2(0.5, 0.3), 0)
	a["pos"] = Vector2(310, 80)
	a["mode"] = "fermo"
	a["fire_at"] = 999.0
	g.aliens = [a]
	g.ships[0]["pos"] = Vector2(310, 210)
	for i in range(1, g.ships.size()):
		g.ships[i]["pos"] = Vector2(40 + i * 10, 220)
		g.ships[i]["cool"] = 999.0
	return g


func _run(g: SortieGame, seconds: float) -> void:
	for i in roundi(seconds / DT):
		g.step(DT)


# --- La navicella ---

func test_the_player_moves_and_stays_in_the_field():
	var g := _duel()
	g.move = Vector2.LEFT
	_run(g, 0.5)
	assert_lt(g.ships[0]["pos"].x, 260.0, "Moves with the keys")
	_run(g, 5.0)
	assert_eq(g.ships[0]["pos"].x, 18.0, "Never out of the field")
	g.move = Vector2.ZERO
	g.pointer = Vector2(200, 180)
	_run(g, 3.0)
	assert_almost_eq(g.ships[0]["pos"].x, 200.0, 4.0, "Follows the mouse")


func test_shooting_takes_a_trigger_and_hits_what_is_ahead():
	var g := _duel()
	var hp: float = g.aliens[0]["hp"]
	_run(g, 0.6)
	assert_eq(g.aliens[0]["hp"], hp, "No trigger, no shots")
	g.firing = true
	_run(g, 1.0)
	assert_true(g.aliens.is_empty() or g.aliens[0]["hp"] < hp, "Shots land")
	assert_gt(g.count["centri"], 0)


func test_every_ship_has_its_own_weapon():
	var seen := {}
	for i in SortieGame.WEAPONS.size():
		var g := _duel("invasori", { "toughness": 50.0 })
		g.ships[0]["weapon"] = i
		g.firing = true
		_run(g, 2.0)
		var dealt: float = g.aliens[0]["max_hp"] - g.aliens[0]["hp"]
		assert_gt(dealt, 0.0, "%s hurts" % SortieGame.WEAPONS[i]["name"])
		seen[SortieGame.WEAPONS[i]["id"]] = true
	assert_eq(seen.size(), 5)
	# La lancia attraversa: due nemici in fila, un colpo solo
	var g := _duel("invasori", { "toughness": 50.0 })
	var second: Dictionary = g.aliens[0].duplicate(true)
	second["id"] = 99
	second["pos"] = Vector2(310, 40)
	g.aliens.append(second)
	g.ships[0]["weapon"] = 2
	g._fire(0, g.ships[0], 1.0)
	_run(g, 1.0)
	assert_lt(g.aliens[0]["hp"], g.aliens[0]["max_hp"])
	assert_lt(g.aliens[1]["hp"], g.aliens[1]["max_hp"], "Straight through")


func test_dash_goes_through_the_bullets():
	var g := _duel()
	g._bullet(g.ships[0]["pos"] + Vector2(0, -12), Vector2.DOWN, 1.0, "colpo")
	_run(g, 0.3)
	var after_hit: int = g.ships[0]["nav"]["hp"]
	assert_lt(after_hit, g.ships[0]["nav"]["max_hp"], "A bullet hurts")
	g.ships[0]["grace"] = 0.0
	g.move = Vector2.RIGHT
	assert_true(g.dash())
	g._bullet(g.ships[0]["pos"] + Vector2(4, -4), Vector2.DOWN, 1.0, "colpo")
	_run(g, 0.1)
	assert_eq(g.ships[0]["nav"]["hp"], after_hit, "Not while dashing")
	assert_false(g.dash(), "It takes a moment to recharge")


func test_barrage_clears_bullets_and_hits_everyone_near():
	var g := _duel("invasori", { "toughness": 50.0 })
	g.ships[0]["pos"] = Vector2(310, 180)
	for i in 8:
		g._bullet(Vector2(290 + i * 6, 120), Vector2.DOWN, 0.5, "colpo")
	assert_true(g.bomb())
	assert_eq(g.bullets.size(), 0)
	assert_lt(g.aliens[0]["hp"], g.aliens[0]["max_hp"])
	assert_false(g.bomb(), "One charge, one barrage")


func test_losing_a_ship_puts_you_on_the_next():
	var g := _duel()
	g.ships[0]["nav"]["hp"] = 1
	g._hurt(0, "colpo")
	assert_eq(g.lead, 1, "The player takes a wingman's controls")
	assert_eq(g.result, "")
	for i in [1, 2]:
		g.ships[i]["nav"]["hp"] = 0
	_run(g, 0.1)
	assert_eq(g.result, "sconfitta", "No ships left")


# --- I nemici ---

func test_every_alien_flies_and_fires_in_its_own_way():
	var fires := {}
	for kind in SortieGame.ALIENS:
		var g := _duel(kind, { "toughness": 500.0, "calm": 0.3 })
		g.aliens[0]["mode"] = "arrivo"
		g.aliens[0]["since"] = g.time
		g.aliens[0]["fire_at"] = 0.0
		for s in g.ships:
			s["nav"]["hp"] = 100000
			s["nav"]["max_hp"] = 100000
		var path := []
		var shot := false
		for i in 900:
			g.step(DT)
			if i % 60 == 0 and not g.aliens.is_empty():
				path.append(g.aliens[0]["pos"])
			shot = shot or not g.bullets.is_empty() or not g.beams.is_empty() or g.aliens.any(func(a): return a["kind"] == "uovo" and kind == "covata")
		assert_gt(path.map(func(p): return Vector2i(p / 12.0)).reduce(func(d, p): d[p] = true; return d, {}).size(), 2, "%s moves" % kind)
		if SortieGame.ALIENS[kind]["fire"] != "":
			assert_true(shot, "%s shoots" % kind)
		fires[SortieGame.ALIENS[kind]["move"] + SortieGame.ALIENS[kind]["fire"]] = true
	assert_gt(fires.size(), 8, "Not the same enemy with a new coat")


func test_ghosts_cannot_be_hit_while_they_fade():
	var g := _duel("spettri")
	g.aliens[0]["ghost"] = true
	assert_eq(g._nearest(Vector2(310, 200)).x, -99.0, "Not even by homing missiles")


func test_armor_halves_plain_shots_not_the_lance():
	var g := _duel("corazzati", { "toughness": 50.0 })
	var a: Dictionary = g.aliens[0]
	g._hit_alien(a, 2.0)
	var plain: float = a["max_hp"] - a["hp"]
	g._hit_alien(a, 2.0, true)
	assert_almost_eq(a["max_hp"] - a["hp"] - plain, plain * 2.0, 0.001)


func test_plan_changes_with_the_enemy():
	assert_eq(_game()._plan_waves().size(), 4)
	assert_eq(_game({ "intro": true })._plan_waves().size(), 3, "The first fight is short")
	assert_eq(_game({ "kind": "sciame" })._plan_waves()[0][0][1], _game()._plan_waves()[0][0][1] * 2, "Swarms come in numbers")
	assert_lt(_game({ "kind": "corazzati" })._plan_waves()[0][0][1], _game()._plan_waves()[0][0][1], "Armoured ships are fewer: each one takes long")
	assert_gt(_game({ "dispersed": true })._plan_waves()[0][0][1], _game()._plan_waves()[0][0][1], "Adaptation: more ships")
	var kinds := {}
	for wave in _game({ "kind": "imperatore" }).waves:
		for group in wave:
			kinds[group[0]] = true
	assert_gt(kinds.size(), 2, "The final assault sends everyone")


# --- Capsule ---

func test_capsules_help():
	var g := _duel()
	g.ships[0]["nav"]["hp"] = 10
	for kind in SortieGame.DROPS:
		g._take(0, { "pos": Vector2.ZERO, "kind": kind, "value": 3 })
	assert_eq(g.power, 2)
	assert_eq(g.bombs, 2)
	assert_eq(g.ships[0]["bubble"], 1)
	assert_eq(g.ships[0]["nav"]["hp"], 10 + SortieGame.REPAIR)
	assert_eq(g.scraps, 3)
	g._hurt(0, "colpo")
	assert_eq(g.ships[0]["nav"]["hp"], 10 + SortieGame.REPAIR, "The shield takes it")
	assert_eq(g.ships[0]["bubble"], 0)


func test_every_wave_leaves_something_useful():
	var g := _game()
	g.wave = 1
	g._drop({ "pos": Vector2(100, 100) })
	assert_eq(g.drops[0]["kind"], "potenza")


# --- La nave madre ---

func test_mother_ship_opens_after_the_turrets():
	var g := _game()
	g.wave = g.waves.size()
	g._next_wave = -1.0
	_run(g, 0.1)
	assert_eq(g.stage, SortieGame.Stage.MOTHER, "Last wave down: here she comes")
	for s in g.ships:
		s["nav"]["hp"] = 100000
	_run(g, 3.0)
	assert_eq(g.mother["state"], "torrette")
	var core: Dictionary = g.mother["parts"][-1]
	g._hit_part(core, 1000.0)
	assert_gt(core["hp"], 0.0, "The core is shielded")
	for p in g.mother["parts"]:
		if not p["core"]:
			g._hit_part(p, 1000.0)
	_run(g, 0.1)
	assert_eq(g.mother["state"], "nucleo")
	g._hit_part(core, 1000.0)
	assert_true(g.core_broken)
	assert_eq(g.result, "vittoria")
	_cm.finish_sortie(g)
	assert_true(_cm.boss_wounded)
	assert_lt(_cm.boss["hp"], _cm.boss["max_hp"], "The monster lands wounded")


func test_the_monster_drops_anyway_if_you_take_too_long():
	var g := _game()
	g.wave = g.waves.size()
	g._next_wave = -1.0
	for s in g.ships:
		s["nav"]["hp"] = 100000
		s["cool"] = 999.0
	_run(g, 0.1)
	_run(g, SortieGame.MOTHER_SECONDS + 1.0)
	assert_eq(g.result, "vittoria")
	assert_false(g.core_broken)
	_cm.finish_sortie(g)
	assert_eq(_cm.boss["hp"], _cm.boss["max_hp"], "In full health")


# --- Tesi, lancio, compagni ---

func test_forces_follow_the_thesis_and_the_launch():
	assert_eq(_cm.sortie_forces()["phase"], 0.0)
	_start(GameData.EnergyType.QUANTISTICA)
	assert_eq(_cm.sortie_forces()["phase"], CombatManager.QUANTISTICA_PHASE_CHANCE)
	_start(GameData.EnergyType.MAGNETICA)
	assert_almost_eq(_cm.sortie_forces()["deflect"], 1.0 - CombatManager.MAGNETICA_DEFLECTION, 0.001)
	_start(GameData.EnergyType.FOTONICA)
	assert_eq(_cm.sortie_forces()["ships"][0]["bubble"], 1, "Photonic ships start with a shield")
	_start(GameData.EnergyType.NUCLEARE, GameData.RobotArchetype.SQUADRA_COMBINATA, ScrambleTime.Zone.ROSSA)
	var cold := _cm.sortie_forces()
	assert_gt(cold["cold_until"], 0.0, "Red Zone: cold weapons")
	assert_eq(_cm.sortie_forces()["cold_until"], 0.0, "Only once")


func test_a_lone_pilot_changes_weapon_instead_of_ship():
	_start(GameData.EnergyType.NUCLEARE, GameData.RobotArchetype.TITANO_SOLITARIO)
	var g := _game()
	assert_eq(g.ships.size(), 1)
	var first: int = g.ships[0]["weapon"]
	assert_true(g.switch_ship())
	assert_ne(g.ships[0]["weapon"], first)


## In formazione: mai una navicella sopra un'altra, neanche quando il giocatore gira per il
## campo, sta in un angolo o cambia navicella.
func test_wingmen_keep_formation():
	for pilots in [3, 5]:
		var g := SortieGame.new()
		g.rng.seed = 7
		g.forces = { "ships": [] }
		for i in pilots:
			g.forces["ships"].append({ "nav": { "hp": 5000, "max_hp": 5000 }, "power": 1.0, "armor": 1.0, "skill": 0.6, "speed": 170.0 })
		for i in pilots:
			g.ships.append(g._make_ship(i, g.forces["ships"][i]))
		g.waves = [[["invasori", 5]]]
		var touching := 0
		var ticks := 0
		for target in [Vector2(310, 200), Vector2(30, 215), Vector2(590, 160), Vector2(310, 215), Vector2(20, 120), Vector2(600, 224)]:
			for n in 150:
				if n == 75:
					g.toggle_cover()
				g.move = (target - g.ships[g.lead]["pos"]).limit_length(10.0) / 10.0
				g._tick(SortieGame.STEP)
				ticks += 1
				for i in pilots:
					for k in range(i + 1, pilots):
						if g.ships[i]["pos"].distance_to(g.ships[k]["pos"]) < 36.0:
							touching += 1
			g.switch_ship()
		assert_lt(touching / float(ticks), 0.03, "%d ships: they almost never touch" % pilots)
		g.cover = false
		g.move = Vector2.ZERO
		for n in 240:
			g._tick(SortieGame.STEP)
		var head: Vector2 = g.ships[g.lead]["pos"]
		for i in g._slots:
			assert_lt(absf(g.ships[i]["pos"].x - g._slots[i][0]), g._slots[i][1] + SortieGame.DODGE_REACH + 8.0, "In its own lane")
			assert_gte(g.ships[i]["pos"].y, minf(head.y, g.field.y * 0.62) - 8.0, "Behind the leader")


func test_wingmen_fight_and_cover():
	var g := _duel("invasori", { "toughness": 50.0 })
	g.ships[1]["cool"] = 0.0
	g.ships[1]["pos"] = Vector2(300, 220)
	_run(g, 3.0)
	assert_lt(g.aliens[0]["hp"], g.aliens[0]["max_hp"], "They shoot on their own")
	g.toggle_cover()
	_run(g, 3.0)
	assert_lt(g.ships[1]["pos"].distance_to(g.ships[0]["pos"]), 90.0, "And stay close when asked")


func test_autopilot_plays_a_whole_sortie():
	seed(5)
	var g := _game()
	var outcome := g.play_auto()
	assert_true(outcome in ["vittoria", "sconfitta"])
	assert_between(g.time, 25.0, 130.0, "About a minute")
	var before: int = GameState.resources["leghe"]
	g.scraps = 9
	g.result = "sconfitta"
	_cm.finish_sortie(g)
	assert_eq(_cm.current_phase, CombatManager.CombatPhase.NONE)
	assert_gte(GameState.resources["leghe"], before + 9, "What you caught is yours, win or lose")


func test_scene_follows_the_game():
	var view: Control = load("res://scenes/combat/combat_phase_shooter.tscn").instantiate()
	add_child_autofree(view)
	view.set_process(false)
	_cm.sortie_auto = true
	view.set_combat_manager(_cm)
	var stage: ShooterStage = view.play.stage
	await wait_process_frames(2)
	for i in 40:
		view.play.advance(0.1)
		stage._process(0.1)
	assert_gt(view.play.game.time, 3.0)
	assert_true(view.play.game.events.is_empty(), "The scene plays what happened")
	assert_eq(view.play.game.field, Vector2(stage.view.size), "One pixel, one unit")
	assert_true(stage.has_boss())
	for kind in ["colpita", "abbattuta", "torretta", "nucleo_rotto", "presa", "sbarramento"]:
		stage._play(kind, Vector2(100, 100), { "colpita": [0, 5], "abbattuta": 1, "presa": "potenza" }.get(kind))
	assert_gt(stage._booms.size(), 5)


# --- Volanti, Covata e Colossi (varietà, passo 2) ---

func test_flocks_cross_the_field_from_the_sides():
	var g := _game({ "kind": "volanti" })
	g.waves = [[["volanti", 6]]]
	g.wave = 0
	g._next_wave = 0.0
	var sides := {}
	var seen := {}
	for i in int(6.0 / DT):
		g.step(DT)
		for a in g.aliens:
			if a["kind"] == "volanti" and not seen.has(a["id"]):
				seen[a["id"]] = true
				sides[a["pos"].x < g.field.x / 2.0] = true
				assert_true(a["pos"].x < 40.0 or a["pos"].x > g.field.x - 40.0, "They come in from the edges")
	assert_eq(sides.size(), 2, "From both sides")
	for a in g.aliens:
		assert_ne(a["mode"], "arrivo", "Nobody waits in line")


func test_a_flock_comes_back_on_another_line():
	var g := _duel("volanti")
	var a: Dictionary = g.aliens[0]
	g._set_mode(a, "stormo")
	var before: int = a["pass"]
	_run(g, (g.field.x + 200.0) / SortieGame.FLOCK_SPEED + 0.5)
	assert_ne(a["pass"], before, "It turned round")
	assert_ne(SortieGame.FLOCK_LANES[a["pass"] % SortieGame.FLOCK_LANES.size()], SortieGame.FLOCK_LANES[before % SortieGame.FLOCK_LANES.size()])


func test_brood_ships_drop_eggs_that_hatch():
	var g := _duel("covata")
	var ship: Dictionary = g.aliens[0]
	ship["fire_at"] = 0.0
	g.ships[0]["pos"] = Vector2(60, 230)
	_run(g, SortieGame.CHARGE_TIME + 0.2)
	var eggs := g.aliens.filter(func(a): return a["kind"] == "uovo")
	assert_eq(eggs.size(), 1, "One egg at a time")
	ship["fire_at"] = 999.0
	ship["charge"] = -1.0
	var heard := []
	for i in int((SortieGame.HATCH_SECONDS + 0.3) / DT):
		g.step(DT)
		heard.append_array(g.events.map(func(e): return e[0]))
		g.events.clear()
	assert_has(heard, "schiude")
	assert_eq(g.aliens.filter(func(a): return a["kind"] == "piccolo").size(), SortieGame.HATCHLINGS)
	assert_eq(g.aliens.filter(func(a): return a["kind"] == "uovo").size(), 0)


func test_an_egg_shot_in_time_never_hatches():
	var g := _duel("uovo")
	g._hit_alien(g.aliens[0], 50.0)
	_run(g, SortieGame.HATCH_SECONDS + 1.0)
	assert_eq(g.aliens.filter(func(a): return a["kind"] == "piccolo").size(), 0)


func test_giants_open_only_when_their_guns_are_gone():
	var g := _duel("colossi")
	var a: Dictionary = g.aliens[0]
	assert_eq(g.guns_of(a).size(), 4)
	var hull: float = a["hp"]
	g._hit_alien(a, 1.0, false, { "pos": a["pos"] + Vector2(SortieGame.GUNS[0].x, 30), "power": 1.0 })
	assert_eq(a["hp"], hull, "The hull feels nothing")
	assert_lt(a["guns"][0]["hp"], a["guns"][1]["hp"], "The nearest gun takes the hit")
	for i in 4:
		g._hit_alien(a, 99.0, false, { "pos": a["pos"] + Vector2(SortieGame.GUNS[i].x, 30), "power": 1.0 })
	assert_eq(g.guns_of(a).size(), 0)
	g._hit_alien(a, 1.0, false, { "pos": a["pos"], "power": 1.0 })
	assert_lt(a["hp"], hull, "Now it does")


func test_a_barrage_hits_every_gun_at_once():
	var g := _duel("colossi")
	var a: Dictionary = g.aliens[0]
	g._hit_alien(a, 1.0, true)
	for gun in a["guns"]:
		assert_lt(gun["hp"], SortieGame.GUN_HP * g.forces.get("toughness", 1.0))


func test_fewer_guns_fire_fewer_shots():
	var shots := []
	for broken in [0, 3]:
		var g := _duel("colossi")
		var a: Dictionary = g.aliens[0]
		for i in broken:
			a["guns"][i]["hp"] = 0.0
		g.bullets = []
		g._shoot(a, "cannoni")
		shots.append(g.bullets.size())
	assert_eq(shots, [4, 1])


func test_the_autopilot_beats_every_new_family():
	for kind in EnemyData.SPECIAL:
		var won := 0
		for s in 4:
			_start(GameData.EnergyType.NUCLEARE)      # navicelle nuove ogni volta
			var g := _game({ "kind": kind })
			g.rng.seed = s + 1
			won += int(g.play_auto() == "vittoria")
		assert_gte(won, 3, kind)


func test_the_emperors_fleet_has_no_loose_eggs():
	for s in 6:
		var forces := _cm.sortie_forces()
		forces["kind"] = "imperatore"
		var g := SortieGame.create(forces, SortieGame.FIELD, s)
		for wave in g.waves:
			for squad in wave:
				assert_false(squad[0] in ["uovo", "piccolo"], "Eggs only come from their ships")


func test_every_wave_is_announced():
	for kind in SortieGame.ALIENS:
		if kind not in ["uovo", "piccolo"]:
			assert_true(SortiePlay.ALIEN_HINTS.has(kind), "%s: how to fight it, in one line" % kind)


func test_everyone_can_be_reached_on_any_screen():
	for wide in [390.0, 512.0, 620.0, 1000.0]:
		for kind in EnemyData.SPECIAL:
			var forces := _cm.sortie_forces()
			forces.merge({ "kind": kind, "level": 18, "dispersed": true }, true)      # il caso peggiore: più navi del solito
			var g := SortieGame.create(forces, Vector2(wide, 230), 3)
			for s in g.ships:
				s["nav"]["hp"] = 100000
			var seen := {}
			var reached := {}
			for i in int(26.0 / DT):
				g.step(DT)
				g.bullets.clear()
				for a in g.aliens:
					if a["kind"] == kind:
						seen[a["id"]] = true
						var half: float = SortieGame.GUNS[-1].x if kind == "colossi" else 0.0      # tutti i suoi cannoni
						if a["pos"].y > 4.0 and a["pos"].x - half > 12.0 and a["pos"].x + half < wide - 12.0:
							reached[a["id"]] = true
			assert_gt(seen.size(), 0)
			assert_eq(reached.size(), seen.size(), "%s, %d wide: nobody stays out of reach" % [kind, wide])


func test_a_wave_waits_until_the_giants_are_nearly_gone():
	var g := _duel("colossi")
	g.wave = 1
	g.waves = [[["colossi", 2]], [["veloci", 3]]]
	g.wave_started = g.time - SortieGame.WAVE_SECONDS - 1.0
	g._next_wave = -1.0
	g.aliens.append(g._make_alien("colossi", Vector2(0.6, 0.17), 1, 2))
	g._run_waves()
	assert_eq(g._next_wave, -1.0, "Two giants still up: nobody else comes")
	g.aliens.pop_back()
	g._run_waves()
	assert_true(g._next_wave >= 0.0 or g.wave == 2, "One left: the next wave comes")
