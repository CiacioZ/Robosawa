# test_walks.gd - Chi cambia stanza ci va a piedi (WalkManager): la strada, i tempi, chi non può
extends GutTest

const Type := RoomData.RoomType
const CELL := SectionArt.CELL

var _bm: BaseManager
var _sm: StaffManager
var _walks: WalkManager


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.MAGNETICA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 5000, "fondi": 5000, "dati": 1000 }
	GameState.techs.append("ascensori")
	GameState.attack = {}
	_bm = BaseManager.new()
	_sm = StaffManager.new()
	_walks = WalkManager.new()
	for m in [_bm, _sm, _walks]:
		add_child_autofree(m)
	_walks.set_process(false)


func _staff(room_id: int, role := "PILOTA") -> StaffData:
	var s := StaffData.new()
	s.id = GameState.staff.size() + 1
	s.name = "P%d" % s.id
	s.role = StaffData.Role[role]
	GameState.staff.append(s)
	s.assigned_room_id = room_id
	_walks.sync()
	return s


func _move(s: StaffData, room_id: int) -> Dictionary:
	ShiftManager.move(s, room_id)
	_walks.sync()
	return GameState.walks.get(s.id, {})


func _legs(walk: Dictionary) -> Array:
	return walk["way"].map(func(leg): return leg["by"])


## Fa passare il tempo finché arriva; ritorna i secondi.
func _until_there(s: StaffData) -> float:
	var t := 0.0
	while GameState.walks.has(s.id) and t < 60.0:
		_walks.step(0.1)
		t += 0.1
	return t


## Due stanze sullo stesso corridoio, e una al piano di sotto oltre la scala.
func _base(kind := BaseGraph.SCALA) -> Dictionary:
	var rooms := {}
	rooms["a"] = _bm.place_room(Type.GENERATORE, Vector2i(3, 0))
	_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(3, 1), Vector2i(11, 1))
	_bm.build_line(kind, Vector2i(2, 0), Vector2i(2, 2))
	rooms["b"] = _bm.place_room(Type.ALLOGGI, Vector2i(12, 1))
	rooms["c"] = _bm.place_room(Type.BAR, Vector2i(3, 2))
	return rooms


func test_people_walk_to_their_new_room():
	var rooms := _base()
	var s := _staff(rooms["a"])
	assert_eq(GameState.walks, {}, "Already there when the game starts")
	var walk := _move(s, rooms["c"])
	assert_false(walk.is_empty())
	assert_eq(s.assigned_room_id, rooms["c"], "For the rules he is already there")
	assert_eq(WalkManager.cell_of(walk["at"]).y, 0, "But he is still upstairs")
	assert_eq(_legs(walk), ["piedi", "scala", "piedi", "scala", "piedi"], "Two flights, turning on the landing")
	var last: Vector2 = walk["way"].back()["to"]
	assert_eq(RaidMap.new(GameState.base_graph).room_at(WalkManager.cell_of(last)), rooms["c"])
	var seconds := _until_there(s)
	assert_between(seconds, 1.0, 6.0, "Less than an hour of the game, more or less")


func test_far_away_means_faster_not_later():
	var rooms := _base()
	var s := _staff(rooms["a"])
	var near: float = _move(s, rooms["c"])["speed"]
	_until_there(s)
	var far: float = _move(s, rooms["b"])["speed"]
	assert_gt(far, near)
	assert_lte(far, WalkManager.FAST)


func test_stairs_go_up_to_the_right():
	var rooms := _base()
	var s := _staff(rooms["c"])
	var walk := _move(s, rooms["a"])
	var up: Array = walk["way"].filter(func(leg): return leg["by"] == "scala")
	assert_eq(up.size(), 2)
	var start: Vector2 = walk["way"][0]["to"]
	assert_eq(up[0]["to"] - start, Vector2(2.0 * WalkManager.RAMP, -CELL.y))


func test_the_lift_carries_people():
	var rooms := _base(BaseGraph.ASCENSORE)
	var s := _staff(rooms["a"])
	var walk := _move(s, rooms["c"])
	assert_eq(_legs(walk), ["piedi", "ascensore", "piedi"], "One ride, without getting off at every floor")
	while WalkManager.moving_by(walk) != "ascensore":
		_walks.step(0.05)
	assert_eq(WalkManager.riders(), [walk["at"]])
	_until_there(s)
	assert_eq(WalkManager.riders(), [])


func test_the_hangar_has_its_ladder():
	var hangar := _bm.place_room(Type.HANGAR, Vector2i(0, 0))
	_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(2, 0), Vector2i(4, 0))
	var lab := _bm.place_room(Type.LABORATORIO, Vector2i(5, 0))
	var s := _staff(lab)
	var walk := _move(s, hangar)
	assert_has(_legs(walk), "pioli")
	var ladder: Dictionary = walk["way"].filter(func(leg): return leg["by"] == "pioli")[0]
	assert_eq(ladder["to"], Vector2(WalkManager.HANGAR_LADDER, WalkManager.floor_of(2)), "Straight down to the ground")


func test_no_way_on_foot_he_is_just_there():
	var rooms := _base()
	var far := _bm.place_room(Type.BAR, Vector2i(12, 5))
	var s := _staff(rooms["a"])
	if far == -1:
		far = _bm.build_room(Type.BAR, Vector2i(10, 5))
	assert_eq(_move(s, far), {}, "An island: nobody can walk there")
	var t := _staff(-1)
	assert_eq(_move(t, rooms["a"]), {}, "From nowhere")
	assert_eq(_move(t, -1), {}, "To nowhere")


func test_changing_his_mind_on_the_way():
	var rooms := _base()
	var s := _staff(rooms["a"])
	var walk := _move(s, rooms["b"])
	for i in 20:
		_walks.step(0.1)
	var here: Vector2 = walk["at"]
	var again := _move(s, rooms["c"])
	assert_eq(again["at"], here, "He turns around where he is")
	_until_there(s)
	assert_false(GameState.walks.has(s.id))


func test_who_leaves_the_base_stops_walking():
	var rooms := _base()
	var s := _staff(rooms["a"])
	_move(s, rooms["b"])
	GameState.staff.erase(s)
	_walks.sync()
	assert_eq(GameState.walks, {})


func test_sleepers_keep_their_bed():
	var quarters := _bm.place_room(Type.ALLOGGI, Vector2i(3, 0))
	var bar := _bm.place_room(Type.BAR, Vector2i(5, 0))
	var room: RoomData = GameState.base_graph.nodes[quarters]
	var people := [_staff(quarters), _staff(quarters), _staff(quarters)]
	var bed_of := func(s: StaffData) -> Vector2:
		var here: Array = GameState.staff.filter(func(o): return o.assigned_room_id == quarters)
		return _walks.places(room, here, 1.0)["people"].filter(func(p): return p["staff"] == s)[0]["pos"]
	var before: Vector2 = bed_of.call(people[2])
	_move(people[0], bar)
	assert_eq(bed_of.call(people[2]), before, "Someone got up: the others do not change bed")
	var newcomer := _staff(quarters)
	assert_ne(bed_of.call(newcomer), before)
	assert_eq(bed_of.call(people[2]), before)


func test_a_jump_inside_the_room_is_walked():
	var rooms := _base()
	var s := _staff(rooms["a"])
	var at := Vector2(3 * CELL.x + 20, 48)
	assert_false(_walks.saw(s, at))
	assert_false(_walks.saw(s, at + Vector2(3, 0)), "Just strolling")
	assert_true(_walks.saw(s, at + Vector2(60, 0)), "Another place: he goes there")
	assert_eq(_legs(GameState.walks[s.id]), ["piedi"])
	_until_there(s)
	assert_false(_walks.saw(s, at + Vector2(62, 0)))
	assert_false(_walks.saw(s, at, true), "Who lies down is not moved")


func test_guards_start_from_where_they_are():
	StaffRules.enforced = true
	var rooms := _base()
	var house := _bm.place_room(Type.GUARDIOLA, Vector2i(14, 1))
	var s := _staff(rooms["a"], "ADDETTO_SICUREZZA")
	_move(s, house)
	for i in 20:
		_walks.step(0.1)
	var cell := WalkManager.cell_of_walker(s.id)
	assert_ne(cell, BaseLayout.NO_CELL)
	var patrols := PatrolManager.new()
	add_child_autofree(patrols)
	patrols.set_process(false)
	patrols.step(0.1)
	StaffRules.enforced = false
	assert_true(GameState.patrols.has(s.id))
	assert_eq(GameState.patrols[s.id]["cell"], cell, "The patrol begins there")
	_walks.sync()
	_walks.step(0.1)
	assert_false(GameState.walks.has(s.id), "Now the patrol moves him")
	GameState.patrols = {}


func test_view_shows_the_walkers():
	var rooms := _base()
	var view: Control = load("res://scenes/base_view.tscn").instantiate()
	add_child_autofree(view)
	view.resource_manager.set_process(false)
	assert_not_null(view.section_view.walks)
	var walks: WalkManager = view.walk_manager
	var s := StaffData.new()
	s.id = 77
	s.name = "Koji"
	s.role = StaffData.Role.PILOTA
	s.assigned_room_id = rooms["a"]
	GameState.staff.append(s)
	await wait_seconds(0.3)
	walks.set_process(false)
	ShiftManager.move(s, rooms["b"])
	await wait_seconds(0.3)
	assert_true(GameState.walks.has(77), "The drawing itself notices")
	assert_true(view.section_view._people_hits.any(func(hit): return "va in Alloggi" in hit[1]))
	view.set_time_paused(true)
	assert_false(walks.is_processing(), "Nobody moves while the time is stopped")
	view.set_time_paused(false)
	assert_true(walks.is_processing())
