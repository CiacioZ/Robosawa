# test_finisher.gd - Unit test del Finisher (task.md §6.5): sicure, pressione sincrona per
# archetipo, colpo annullato e moltiplicatore del Colpo Finale nello scontro col Boss.
extends GutTest


func _rng(s: int = 1) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	return rng


func _pilot(name: String, tecnica: int = 5) -> StaffData:
	var p := StaffData.new()
	p.name = name
	p.stats = { "attacco": 5, "difesa": 5, "tecnica": tecnica }
	return p


func _game(archetype: int, pilots: Array, technicians: Array = [], affinity := 50.0) -> FinisherGame:
	var g := FinisherGame.new()
	g.setup(archetype, pilots, technicians, affinity, _rng())
	return g


func _unlock(g: FinisherGame) -> void:
	for key in g.code:
		g.press_safety(key)


## Avanza fino alla chiusura dell'anello e lo preme lì.
func _press_on_time(g: FinisherGame, ring: Dictionary) -> void:
	while g._sync_time + 0.01 < ring["close"]:
		g.step(0.01)
	g.press_ring(ring["key"])


# --- Sicure ---

func test_safety_code_unlocks_in_order():
	var g := _game(GameData.RobotArchetype.TITANO_SOLITARIO, [_pilot("Kai")])
	assert_eq(g.code.size(), FinisherGame.CODE_LENGTH)
	var wrong: String = FinisherGame.SAFETY_KEYS.filter(func(k): return k != g.code[0])[0]
	var t := g.safety_time
	g.press_safety(wrong)
	assert_eq(g.safety_time, t - FinisherGame.WRONG_KEY_PENALTY, "A wrong key costs time")
	_unlock(g)
	assert_eq(g.stage, FinisherGame.Stage.SYNC)


func test_safety_timeout_aborts():
	var g := _game(GameData.RobotArchetype.TITANO_SOLITARIO, [_pilot("Kai")])
	while g.stage == FinisherGame.Stage.SAFETY:
		g.step(0.1)
	assert_true(g.aborted)
	assert_eq(g.score(), 0.0)


func test_technique_gives_more_time():
	var skilled := _game(GameData.RobotArchetype.TITANO_SOLITARIO, [_pilot("Kai", 10)])
	var rookie := _game(GameData.RobotArchetype.TITANO_SOLITARIO, [_pilot("Kai", 1)])
	assert_gt(skilled.safety_time, rookie.safety_time)


# --- Pressione sincrona ---

func test_titan_perfect_press_gives_the_maximum():
	var g := _game(GameData.RobotArchetype.TITANO_SOLITARIO, [_pilot("Kai")])
	assert_eq(g.rings.size(), 1)
	_unlock(g)
	_press_on_time(g, g.rings[0])
	assert_eq(g.stage, FinisherGame.Stage.DONE)
	assert_almost_eq(g.multiplier(), FinisherGame.MAX_MULT, 0.1)


func test_missed_rings_give_the_minimum():
	var g := _game(GameData.RobotArchetype.TITANO_SOLITARIO, [_pilot("Kai")])
	_unlock(g)
	while g.stage != FinisherGame.Stage.DONE:
		g.step(0.05)
	assert_eq(g.multiplier(), FinisherGame.MIN_MULT)


func test_squad_has_one_ring_per_pilot():
	var g := _game(GameData.RobotArchetype.SQUADRA_COMBINATA, [_pilot("A"), _pilot("B"), _pilot("C")])
	assert_eq(g.rings.size(), 3)
	assert_eq(g.rings.map(func(r): return r["key"]), ["1", "2", "3"])
	var closes := g.rings.map(func(r): return r["close"])
	closes.sort()
	assert_gt(closes[2] - closes[0], 0.3, "Close at different moments")
	var friends := _game(GameData.RobotArchetype.SQUADRA_COMBINATA, [_pilot("A"), _pilot("B")], [], 90.0)
	var strangers := _game(GameData.RobotArchetype.SQUADRA_COMBINATA, [_pilot("A"), _pilot("B")], [], 20.0)
	assert_gt(friends.rings[0]["window"], strangers.rings[0]["window"], "A close crew syncs more easily")


func test_modular_adds_the_technicians_ring():
	var g := _game(GameData.RobotArchetype.MODULARE_MAGNETICO, [_pilot("Kai")], [])
	assert_eq(g.rings.map(func(r): return r["key"]), ["SPAZIO", "SPAZIO"], "Space presses both, one after the other")
	_unlock(g)
	_press_on_time(g, g.rings[0])
	while g.stage != FinisherGame.Stage.DONE:
		g.step(0.05)
	assert_almost_eq(g.score(), 0.5, 0.1, "One ring perfect, the other missed")


# --- Nello scontro col Boss ---

var _cm: CombatManager


func _boss_fight() -> BossDuel:
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.TITANO_SOLITARIO, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	var bm := BaseManager.new()
	add_child_autofree(bm)
	bm.build_room(RoomData.RoomType.HANGAR, Vector2i.ZERO)
	bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO)
	var sm := StaffManager.new()
	add_child_autofree(sm)
	var p := sm.recruit("PILOTA")
	p.lealta = 100
	sm.assign_to_robot(p)
	GameState.next_enemy = {}
	_cm = CombatManager.new()
	add_child_autofree(_cm)
	_cm.start_combat()
	for e in _cm.enemies:
		e["hp"] = 0
	_cm.enemies[0]["hp"] = 1
	_cm.fire_barrage(_cm.enemy_pos(_cm.enemies[0]))
	_cm.boss["max_hp"] = 100000
	_cm.boss["hp"] = 20000   # sotto la soglia: il Pilota chiama il Colpo Finale
	var d := BossDuel.new()
	d.setup(_cm, _rng())
	d.crisis_at = -1
	return d


func test_finisher_replaces_the_calibration():
	var d := _boss_fight()
	assert_eq(d.command, "colpo_finale")
	d.intent = "carica"
	d.choose_stance("scudo")
	var hp: int = _cm.boss["hp"]
	d.confirm()
	assert_eq(d.stage, BossDuel.Stage.FINISHER)
	for key in d.finisher.code:
		d.finisher_key(key)
	var ring: Dictionary = d.finisher.rings[0]
	while d.finisher._sync_time + 0.01 < ring["close"]:
		d.step(0.01)
	d.finisher_key("SPAZIO")
	assert_eq(d.stage, BossDuel.Stage.AFTER)
	assert_gt(d.aim, 1.3, "A perfect finisher hits much harder")
	assert_lt(_cm.boss["hp"], hp)
	assert_eq(_cm.last_command, "colpo_finale")


func test_aborted_finisher_costs_half_the_energy():
	var d := _boss_fight()
	d.confirm()
	var energy: float = GameState.resources["energia"]
	var hp: int = _cm.boss["hp"]
	while d.stage == BossDuel.Stage.FINISHER:
		d.step(0.1)
	assert_eq(d.command, "colpo_annullato")
	assert_eq(GameState.resources["energia"], energy - CombatManager.COMMAND_ENERGY["colpo_finale"] / 2.0)
	assert_eq(_cm.boss["hp"], hp, "No damage to the Boss")
	d.step(BossDuel.AFTER_SECONDS)
	assert_eq(d.command, "colpo_finale", "The pilot tries again")


func test_autopilot_skips_the_finisher():
	var d := _boss_fight()
	d.auto = true
	d.step(BossDuel.AUTO_SECONDS)
	assert_ne(d.stage, BossDuel.Stage.FINISHER)
	assert_eq(_cm.last_command, "colpo_finale")


func test_finisher_waits_for_its_introduction():
	var d := _boss_fight()
	d.finisher_enabled = false
	d.confirm()
	assert_eq(d.stage, BossDuel.Stage.AFTER, "Resolved at normal power in the first fights")
	assert_eq(_cm.last_command, "colpo_finale")


func test_space_follows_the_rings_in_order():
	var g := _game(GameData.RobotArchetype.SQUADRA_COMBINATA, [_pilot("A"), _pilot("B"), _pilot("C")])
	_unlock(g)
	while g.stage != FinisherGame.Stage.DONE:
		var ring := g.next_ring()
		if g._sync_time >= ring["close"]:
			g.press_ring("SPAZIO")
		else:
			g.step(0.02)
	assert_gt(g.score(), 0.9, "One key is enough for the whole Squad")
