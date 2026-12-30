# test_patrols.gd - Unit test della Guardiola e delle ronde (2026-12-28)
# Quante guardie ci stanno, chi gira e chi resta, il cambio, gli appostamenti, l'equipaggiamento.
extends GutTest

const HOUSE := RoomData.RoomType.GUARDIOLA
const LAB := RoomData.RoomType.LABORATORIO

var _bm: BaseManager
var _pm: PatrolManager
var _rm: RaidManager


func before_each():
	seed(3)
	GameState.start_new_game("Test", GameData.EnergyType.XENOBIOLOGIA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_pm = PatrolManager.new()
	add_child_autofree(_pm)
	_pm.set_process(false)
	var dm := DamageManager.new()
	add_child_autofree(dm)
	dm.set_process(false)
	_rm = RaidManager.new()
	add_child_autofree(_rm)
	_rm.set_process(false)
	_rm.setup(dm, null)


func _graph() -> BaseGraph:
	return GameState.base_graph


func _guard(room_id: int, id: int) -> StaffData:
	var s := StaffData.new()
	s.id = id
	s.name = "Guardia %d" % id
	s.role = StaffData.Role.ADDETTO_SICUREZZA
	s.stats = { "vigilanza": 6, "reattivita": 6, "resistenza": 5 }
	s.assigned_room_id = room_id
	s.post_room_id = room_id
	GameState.staff.append(s)
	return s


## Guardiola in (0, 0) e un corridoio fino a (12, 0); Laboratorio al piano sotto, con una scala.
func _base() -> int:
	var house := _bm.place_room(HOUSE, Vector2i(0, 0))
	assert_eq(_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(2, 0), Vector2i(12, 0)), "")
	assert_eq(_bm.build_line(BaseGraph.SCALA, Vector2i(3, 0), Vector2i(3, 1)), "")
	_bm.place_room(LAB, Vector2i(4, 1))
	return house


func _run(seconds: float) -> void:
	for i in int(seconds / PatrolManager.STEP):
		_pm.step(PatrolManager.STEP)


func test_the_guardhouse_takes_two_guards_per_level():
	StaffRules.enforced = true
	var house := _base()
	var room: RoomData = _graph().nodes[house]
	var sm := StaffManager.new()
	add_child_autofree(sm)
	for i in 2:
		assert_true(sm.assign_to_room(_guard(-1, 10 + i), house))
	var third := _guard(-1, 20)
	assert_string_contains(sm.assign_error(third, house), "potenziata")
	room.level = 2
	assert_true(sm.assign_to_room(third, house))
	assert_eq(StaffRules.max_workers(room), 4)
	assert_eq(room.max_level, 3)
	StaffRules.enforced = false


func test_half_of_them_walk_the_corridors_in_turn():
	var house := _base()
	for i in 3:
		_guard(house, 10 + i)
	_run(2.0)
	assert_eq(GameState.patrols.size(), 2, "Half, rounded up")
	var first: Array = GameState.patrols.keys()
	var seen := {}
	var went := {}
	for i in 160:
		_run(0.5)
		for id in GameState.patrols:
			seen[GameState.patrols[id]["cell"]] = true
			went[id] = true
	assert_gt(seen.size(), 5, "They really go around")
	assert_true(seen.keys().any(func(c): return _graph().passages.has(c)))
	assert_eq(first.size(), 2)
	assert_eq(went.size(), 3, "Then somebody else goes")


func test_nobody_patrols_in_the_dark_or_without_corridors():
	var house := _base()
	_guard(house, 10)
	_graph().nodes[house].powered = false
	_run(3.0)
	assert_true(GameState.patrols.is_empty())
	_graph().nodes[house].powered = true
	_run(3.0)
	assert_eq(GameState.patrols.size(), 1)
	_graph().nodes[house].powered = false
	_run(60.0)
	assert_true(GameState.patrols.is_empty(), "The light goes out: back home")
	_graph().nodes[house].powered = true
	_graph().passages.clear()
	_run(20.0)
	assert_true(GameState.patrols.is_empty(), "Nowhere to go")


func test_a_guard_elsewhere_stays_there():
	_base()
	_guard(1, 10)
	_run(5.0)
	assert_true(GameState.patrols.is_empty())
	assert_eq(PatrolManager.gear(GameState.staff[0]), 0)


func test_a_reassigned_guard_walks_to_the_new_room():
	var house := _base()
	var s := _guard(house, 10)
	_run(12.0)
	assert_true(GameState.patrols.has(10))
	s.assigned_room_id = 1
	s.post_room_id = 1
	_run(1.1)
	assert_eq(GameState.patrols[10]["state"], "rientra")
	_run(60.0)
	assert_false(GameState.patrols.has(10))


func test_the_gear_grows_with_the_level():
	var house := _base()
	var s := _guard(house, 10)
	var bare := RaidManager.guard_dps(_guard(1, 11))
	assert_almost_eq(RaidManager.guard_dps(s), bare * (1.0 + PatrolManager.DAMAGE_PER_LEVEL), 0.001)
	_graph().nodes[house].level = 3
	assert_almost_eq(RaidManager.guard_dps(s), bare * (1.0 + 3 * PatrolManager.DAMAGE_PER_LEVEL), 0.001)
	_graph().nodes[house].powered = false
	assert_almost_eq(RaidManager.guard_dps(s), bare, 0.001, "In the dark the armoury is locked")


# --- Contro gli intrusi ---

func test_they_take_position_while_the_drill_is_coming():
	var house := _base()
	_guard(house, 10)
	_guard(1, 11)
	_run(8.0)
	var from: Vector2i = GameState.patrols[10]["cell"]
	assert_true(_rm.start(1, "furto", 1))
	assert_eq(GameState.raid["entry"], Vector2i(12, 0))
	_rm.step(0.1)
	assert_true(GameState.patrols.is_empty(), "Now the raid moves them")
	assert_eq(GameState.raid["guards"].keys(), [10], "The one in the lab waits")
	assert_almost_eq(Vector2(GameState.raid["guards"][10]["cell"]).distance_to(from), 0.0, 1.0, "From where he was")
	for i in 200:
		_rm.step(0.1)
	assert_true(RaidManager.coming())
	assert_eq(GameState.raid["guards"][10]["cell"], Vector2i(9, 0), "Three cells from the breach")


func test_a_blast_door_is_better_cover():
	var house := _base()
	_guard(house, 10)
	_bm.build_defense(Defenses.DOOR, Vector2i(8, 0))
	_rm.start(1, "furto", 1)
	for i in 200:
		_rm.step(0.1)
	assert_eq(GameState.raid["guards"][10]["cell"], Vector2i(7, 0))
	_bm.build_defense(Defenses.DOOR, Vector2i(10, 0))
	for i in 60:
		_rm.step(0.1)
	assert_eq(GameState.raid["guards"][10]["cell"], Vector2i(9, 0), "A nearer door: they move up")


func test_they_hold_and_then_come_home():
	var house := _base()
	var guards := [_guard(house, 10), _guard(house, 11)]
	_bm.build_defense(Defenses.DOOR, Vector2i(8, 0))
	var shots := []
	_rm.fired.connect(func(who, _a, _b): shots.append(who))
	_rm.start(1, "furto", 1)
	GameState.raid["queue"] = ["incursore", "incursore"]
	for i in 1200:
		if RaidManager.is_active():
			_rm.step(0.1)
	assert_has(shots, "guardia")
	assert_does_not_have(shots, "alieno", "They never left the cover of the door")
	assert_eq(guards.map(func(s): return s.salute), [100, 100])
	assert_false(RaidManager.is_active())
	_run(15.0)
	assert_eq(GameState.patrols.size(), 1, "The rounds start again")


func test_they_leave_their_post_if_the_raiders_go_elsewhere():
	var house := _base()
	_guard(house, 10)
	_rm.start(1, "furto", 1)
	GameState.raid["queue"] = ["incursore"]
	GameState.raid["posts"] = { 0: [Vector2i(2, 0)] }      # un posto da cui non passeranno
	GameState.raid["left"] = 0.0
	for i in 10:
		_rm.step(0.1)
	assert_eq(GameState.raid["guards"][10]["state"], "corre")
