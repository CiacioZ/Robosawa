# test_docking.gd - Unit test dell'Aggancio tra Sortita e Boss (task.md §5.2-5.4)
# Fase DOCKING, moltiplicatori sulle statistiche del Robot, pezzi persi del Build-Up e
# i tre minigiochi: Docking del Pilder, Sincronia, Build-Up.
extends GutTest

var _bm: BaseManager
var _sm: StaffManager
var _cm: CombatManager


func _start(archetype: GameData.RobotArchetype) -> void:
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT, archetype, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_bm.build_room(RoomData.RoomType.HANGAR, Vector2i.ZERO)
	for i in range(3):
		_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO)
	_sm = StaffManager.new()
	add_child_autofree(_sm)
	for i in GameState.robot.get_required_pilots():
		var p := _sm.recruit("PILOTA")
		p.stats = { "attacco": 5, "difesa": 5, "tecnica": 5 }
		_sm.assign_to_robot(p)
	for i in GameState.robot.get_required_support():
		_sm.assign_to_room(_sm.recruit("TECNICO_HANGAR"), GameState.base_graph.nodes.keys()[0])
	_cm = CombatManager.new()
	add_child_autofree(_cm)
	assert_true(_cm.start_combat())


func _clear_sortie() -> void:
	for e in _cm.enemies:
		e["hp"] = 0
	_cm.enemies[0]["hp"] = 1
	_cm.fire_barrage(_cm.enemy_pos(_cm.enemies[0]))


# --- Fase di Aggancio ---

func test_without_docking_the_sortie_goes_straight_to_the_boss():
	_start(GameData.RobotArchetype.TITANO_SOLITARIO)
	_clear_sortie()
	assert_eq(_cm.current_phase, CombatManager.CombatPhase.ROBOT)
	assert_eq(_cm.docking["attacco"], 1.0, "Automatic result: unchanged stats")


func test_docking_phase_waits_for_the_result():
	_start(GameData.RobotArchetype.TITANO_SOLITARIO)
	_cm.docking_enabled = true
	watch_signals(_cm)
	_clear_sortie()
	assert_eq(_cm.current_phase, CombatManager.CombatPhase.DOCKING)
	assert_signal_emitted_with_parameters(_cm, "phase_changed", [CombatManager.CombatPhase.DOCKING])
	var attack := _cm.get_combat_stat("attacco")
	assert_true(_cm.finish_docking({ "attacco": 1.0, "difesa": 0.0, "velocita": 0.5 }))
	assert_eq(_cm.current_phase, CombatManager.CombatPhase.ROBOT)
	assert_almost_eq(_cm.get_combat_stat("attacco"), attack * (1.0 + CombatManager.DOCKING_SPAN), 0.01, "Perfect: +15%")
	assert_almost_eq(_cm.docking["difesa"], 1.0 - CombatManager.DOCKING_SPAN, 0.001, "Worst: -15%")
	assert_false(_cm.finish_docking({}), "Only once")


func test_docking_bonus_lasts_one_fight():
	_start(GameData.RobotArchetype.TITANO_SOLITARIO)
	_cm.docking_enabled = true
	_clear_sortie()
	_cm.finish_docking({ "attacco": 1.0 })
	_cm.current_phase = CombatManager.CombatPhase.NONE
	assert_true(_cm.start_combat())
	assert_true(_cm.docking.is_empty(), "A new fight starts clean")


func test_lost_pieces_cost_alloys():
	_start(GameData.RobotArchetype.MODULARE_MAGNETICO)
	_cm.docking_enabled = true
	_clear_sortie()
	var leghe: int = GameState.resources["leghe"]
	_cm.finish_docking({ "attacco": 0.0, "difesa": 1.0, "velocita": 1.0, "lost_pieces": 2 })
	assert_eq(GameState.resources["leghe"], leghe - 2 * _cm.piece_cost())
	assert_eq(_cm.piece_cost(), CombatManager.PIECE_ALLOYS_BASE + int(CombatManager.PIECE_ALLOYS_PER_LEVEL * _cm.encounter["level"]))
	assert_eq(_cm.docking["lost_pieces"], 2)


func test_automatic_modular_result_loses_half_the_pieces():
	_start(GameData.RobotArchetype.MODULARE_MAGNETICO)
	assert_eq(CombatManager.auto_docking_result()["lost_pieces"], 2)
	_start(GameData.RobotArchetype.SQUADRA_COMBINATA)
	assert_eq(CombatManager.auto_docking_result()["lost_pieces"], 0)


func _rng(s: int = 1) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	return rng


func _pilot(tecnica: int, stress: int) -> StaffData:
	var p := StaffData.new()
	p.name = "Kai"
	p.stats = { "attacco": 5, "difesa": 5, "tecnica": tecnica }
	p.stress = stress
	return p


# --- Docking del Pilder (Titano) ---

func test_docking_too_early_is_refused():
	var g := DockingGame.new()
	g.setup(_pilot(5, 0), false, _rng())
	g.step(1.0)
	assert_false(g.dock(), "Not in the docking zone yet")
	assert_false(g.finished)


func test_docking_precision_sets_the_score():
	var g := DockingGame.new()
	g.setup(_pilot(5, 0), false, _rng())
	while not g.in_zone():
		g.step(0.05)
	g.pilder.x = g.port_x()
	assert_true(g.dock())
	assert_almost_eq(g.score, 1.0, 0.001, "Dead centre: full marks")
	assert_eq(g.result()["attacco"], g.score)
	var off := DockingGame.new()
	off.setup(_pilot(5, 0), false, _rng())
	while not off.in_zone():
		off.step(0.05)
	off.pilder.x = off.port_x() + 3 * off.tolerance
	off.dock()
	assert_eq(off.score, 0.0, "Far off: nothing")


func test_docking_late_is_forced_and_halved():
	var g := DockingGame.new()
	g.setup(_pilot(5, 0), false, _rng())
	for i in int(DockingGame.DESCENT_SECONDS / 0.1) + 2:
		g.step(0.1)
		g.pilder.x = g.port_x()
	assert_true(g.finished, "Docked anyway at the bottom")
	assert_almost_eq(g.score, DockingGame.LATE_PENALTY, 0.05)


func test_pilot_skill_and_stress_change_the_difficulty():
	var skilled := DockingGame.new()
	skilled.setup(_pilot(10, 0), false, _rng())
	var rookie := DockingGame.new()
	rookie.setup(_pilot(1, 0), false, _rng())
	assert_gt(skilled.tolerance, rookie.tolerance, "Technique widens the window")
	var stressed := DockingGame.new()
	stressed.setup(_pilot(5, 80), true, _rng())
	var calm := DockingGame.new()
	calm.setup(_pilot(5, 0), false, _rng())
	assert_gt(stressed.sway, calm.sway, "Stress and Red Zone make the port sway more")


# --- Sincronia (Squadra) ---

func _sync_pilots(n: int) -> Array:
	var list := []
	for i in n:
		var p := _pilot(5, 0)
		p.id = 100 + i
		p.name = "P%d" % i
		list.append(p)
	return list


func test_sync_rewards_keeping_bars_centred():
	var idle := SyncGame.new()
	idle.setup(_sync_pilots(3), _rng(5))
	var played := SyncGame.new()
	played.setup(_sync_pilots(3), _rng(5))
	while not played.finished:
		idle.step(0.05)
		for i in played.values.size():
			if not played.in_band(i) or absf(played.values[i]) > SyncGame.BAND * 0.6:
				played.push(i)
		played.step(0.05)
	assert_true(played.finished)
	assert_gt(played.score(), idle.score(), "Pushing the bars back keeps the crew in sync")
	assert_gt(played.score(), 0.7)
	assert_eq(played.result()["velocita"], played.score())


func test_sync_friends_move_together():
	var pilots := _sync_pilots(2)
	RelationsManager.modify(pilots[0].id, pilots[1].id, 40)   # 50 + 40: amici
	var g := SyncGame.new()
	g.setup(pilots, _rng(2))
	g.values = [0.8, -0.8]
	g.velocities = [0.0, 0.0]
	var gap := absf(g.values[0] - g.values[1])
	g.step(0.1)
	assert_lt(absf(g.values[0] - g.values[1]), gap, "Friends pull each other closer")


# --- Build-Up (Modulare) ---

func _flight(angle: float, power: float) -> BuildUpGame:
	var g := BuildUpGame.new()
	g.setup([], _rng(3))
	g.launch(angle, power)
	while g.piece == 0:
		g.step(0.01)
	return g


func test_buildup_aimed_piece_hits_and_wild_one_misses():
	var hit := false
	for a in range(20, 80, 2):
		for p in range(0, 21):
			var g := _flight(deg_to_rad(a), p / 20.0)
			if g.hits["braccio"] == 1:
				hit = true
				break
		if hit:
			break
	assert_true(hit, "Some angle and power reach the moving robot")
	var wild := _flight(deg_to_rad(5), 1.0)
	assert_eq(wild.missed, 1, "A flat throw flies past")
	assert_eq(wild.current_piece(), "braccio", "On to the second arm")


func test_buildup_result_and_timeout():
	var g := BuildUpGame.new()
	g.setup([], _rng(4))
	assert_false(g.launch(0.5, 0.5) and g.launch(0.5, 0.5), "One piece at a time")
	while not g.finished:
		g.step(0.1)
	assert_eq(g.missed, 4, "Pieces not hit or not launched in time are lost")
	var r := g.result()
	assert_eq(r["attacco"], 0.0)
	assert_eq(r["lost_pieces"], 4)


func test_technicians_lengthen_the_preview():
	var t := StaffData.new()
	t.stats = { "precisione": 10 }
	var good := BuildUpGame.new()
	good.setup([t], _rng())
	var t2 := StaffData.new()
	t2.stats = { "precisione": 1 }
	var bad := BuildUpGame.new()
	bad.setup([t2], _rng())
	assert_gt(good.preview(0.8, 0.6).size(), bad.preview(0.8, 0.6).size())


# --- Scena dell'Aggancio ---

func _docking_view() -> Control:
	_cm.docking_enabled = true
	_clear_sortie()
	assert_eq(_cm.current_phase, CombatManager.CombatPhase.DOCKING)
	var view: Control = load("res://scenes/combat/combat_phase_docking.tscn").instantiate()
	add_child_autofree(view)
	view.set_process(false)
	view.set_combat_manager(_cm)
	return view


func test_scene_picks_the_archetype_minigame():
	_start(GameData.RobotArchetype.TITANO_SOLITARIO)
	assert_true(_docking_view().game is DockingGame)
	_start(GameData.RobotArchetype.SQUADRA_COMBINATA)
	var sync: SyncGame = _docking_view().game
	assert_eq(sync.values.size(), GameState.robot.get_required_pilots(), "One bar per pilot")
	_start(GameData.RobotArchetype.MODULARE_MAGNETICO)
	assert_true(_docking_view().game is BuildUpGame)


func test_titan_docks_and_goes_to_the_boss():
	_start(GameData.RobotArchetype.TITANO_SOLITARIO)
	var view := _docking_view()
	var g: DockingGame = view.game
	while not g.in_zone():
		view._process(0.1)
	g.pilder.x = g.port_x()
	view._on_arena_clicked(Vector2(0.5, 0.5))
	assert_true(g.finished)
	assert_true(view.continue_button.visible, "Shows the result and waits")
	assert_eq(view.gauges["attacco"].text(), "+15%")
	assert_eq(view.gauges["velocita"].text(), "±0%")
	view._finish()
	assert_eq(_cm.current_phase, CombatManager.CombatPhase.ROBOT)
	assert_almost_eq(_cm.docking["attacco"], 1.15, 0.001)


func test_automatic_button_gives_the_average():
	_start(GameData.RobotArchetype.SQUADRA_COMBINATA)
	var view := _docking_view()
	view._auto()
	assert_eq(_cm.current_phase, CombatManager.CombatPhase.ROBOT)
	assert_eq(_cm.docking["attacco"], 1.0)
	assert_true(_cm.docking["auto"])
	assert_string_contains(_cm.docking_text(), "automatico")


func test_modular_launch_from_the_scene():
	_start(GameData.RobotArchetype.MODULARE_MAGNETICO)
	var view := _docking_view()
	var g: BuildUpGame = view.game
	view._on_arena_clicked(Vector2(0.5, 0.3))
	assert_false(g.projectile.is_empty(), "The click launches the current piece")


## Ogni tipo di Robot ha la sua scena, che segue il minigioco fino a completare il Robot.
func test_every_robot_has_its_own_scene():
	var seen := {}
	for archetype in GameData.RobotArchetype.values():
		_start(archetype)
		var view := _docking_view()
		var stage: DockingStage = view.arena.stage
		stage.set_process(false)
		view.arena.set_process(false)
		seen[stage.get_script()] = true
		stage._fit(215.0, DockingStage.BACK_WIDTH)
		var guard := 0
		while not view.game.finished and guard < 2000:
			if view.game is BuildUpGame and view.game.projectile.is_empty():
				view.game.launch(0.9, 0.8)
			view._process(0.05)
			stage._clock += 0.05
			stage._direct(0.05)
			guard += 1
		assert_true(view.game.finished)
		stage._done = stage._clock
		assert_true(stage.is_over())
		for i in 60:
			stage._clock += 0.05
			stage._direct(0.05)
		assert_gt(stage.texts.size(), 0, "It says how it went")
		assert_eq(view.prompt.key(), "SPAZIO")
		assert_true(view.gauges["attacco"].sure)
	assert_eq(seen.size(), 3, "Three different scenes")


func test_modular_pieces_find_their_place():
	_start(GameData.RobotArchetype.MODULARE_MAGNETICO)
	var view := _docking_view()
	var stage: ModularDockStage = view.arena.stage
	stage.set_process(false)
	var g: BuildUpGame = view.game
	assert_false(stage.attached(0), "Only the torso at first")
	g.projectile = { "pos": g.robot_pos(), "vel": Vector2.ZERO }
	g.step(0.01)
	assert_eq(g.message, "Braccio agganciato!")
	stage._direct(0.01)
	assert_false(stage.attached(0), "Still snapping into place")
	stage._clock += ModularDockStage.SNAP_SECONDS + 0.01
	assert_true(stage.attached(0))
	g.piece = 2
	g.projectile = { "pos": Vector2(0.5, 2.0), "vel": Vector2.ZERO }
	g.step(0.01)
	assert_eq(g.message, "Gamba mancata: andrà ricostruita")


func test_gauges_show_the_result_so_far():
	_start(GameData.RobotArchetype.MODULARE_MAGNETICO)
	var view := _docking_view()
	assert_eq(view.gauges["attacco"].text(), "−15%", "No arms yet")
	view.game.hits["braccio"] = 2
	view._refresh()
	assert_eq(view.gauges["attacco"].text(), "+15%")
	assert_false(view.gauges["attacco"].sure, "Not over yet")
