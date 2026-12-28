# test_damage_causes.gd - Unit test dei danni alle stanze: la causa resta scritta finché la stanza
# non è riparata, e sulla mappa il colpo si vede (2026-12-28)
extends GutTest

var _bm: BaseManager
var _dm: DamageManager


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.XENOBIOLOGIA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_dm = DamageManager.new()
	add_child_autofree(_dm)


func _room(cell: Vector2i) -> RoomData:
	return GameState.base_graph.nodes[_bm.place_room(RoomData.RoomType.BAR, cell)]


func test_a_room_remembers_what_hit_it():
	var room := _room(Vector2i(0, 0))
	var beside := _room(Vector2i(2, 0))
	_dm.apply_damage_to_room(room.id, 20, "terremoto")
	assert_eq(room.last_cause, "terremoto")
	assert_eq(beside.last_cause, "terremoto (di riflesso)")
	assert_gt(int(beside.damage_by["terremoto (di riflesso)"]), 0)
	room.take_damage(50, "sovratensione")
	assert_string_starts_with(room.damage_text(), "sovratensione −50, terremoto", "The worst first")
	room.repair(10)
	assert_false(room.damage_by.is_empty(), "Until it is as good as new")
	room.repair(1000)
	assert_eq(room.hp, room.max_hp)
	assert_true(room.damage_by.is_empty())


func test_idle_technicians_mend_the_base_slowly():
	var home := _room(Vector2i(0, 0))
	var hurt := _room(Vector2i(4, 0))
	var staff := StaffManager.new()
	add_child_autofree(staff)
	_bm.place_room(RoomData.RoomType.ALLOGGI, Vector2i(8, 0))
	var worker := StaffData.new()
	worker.role = StaffData.Role.MANUTENTORE_BASE
	worker.stats = { "riparazione": 8 }
	worker.id = 900
	worker.assigned_room_id = home.id
	GameState.staff.append(worker)
	hurt.take_damage(10, "terremoto")
	_dm._tick_repairs()
	assert_eq(hurt.hp, 92, "A little at a time, from where he is")
	worker.assigned_room_id = hurt.id
	_dm._tick_repairs()
	assert_eq(hurt.hp, 100, "On the spot it is much faster")
	hurt.take_damage(10, "terremoto")
	hurt.flooded = true
	worker.assigned_room_id = home.id
	_dm._tick_repairs()
	assert_eq(hurt.hp, 90, "A flooded room needs someone inside")


func test_a_destroyed_room_is_announced():
	var room := _room(Vector2i(0, 0))
	watch_signals(_dm)
	_dm.apply_damage_to_room(room.id, 500, "attacco nemico")
	assert_signal_emitted_with_parameters(_dm, "room_destroyed", [room])
	assert_eq(room.last_cause, "attacco nemico")


func test_the_map_shows_the_hit_once_it_can_be_seen():
	var room := _room(Vector2i(0, 0))
	var map := SectionView.new()
	add_child_autofree(map)
	map.size = Vector2(800, 600)
	map.refresh()
	map._watch_damage()
	assert_eq(map._hits.size(), 0)
	_dm.apply_damage_to_room(room.id, 20, "terremoto")
	map._watch_damage()
	assert_eq(map._hits.size(), 1)
	assert_eq(map._hits[0]["amount"], 20)
	assert_eq(map._hits[0]["cause"], "terremoto")
	assert_lt(map.seconds_since_hit(room.id), 1.0)
	map._watch_damage()
	assert_eq(map._hits.size(), 1, "Only new damage")
	assert_string_contains(map._room_tooltip(room), "terremoto −20")
	# Coperta dallo scontro: il colpo aspetta che si torni alla mappa
	map.is_covered = func(): return true
	_dm.apply_damage_to_room(room.id, 10, "attacco nemico")
	map._process(0.2)
	assert_eq(map._hits.size(), 1)
	map.is_covered = func(): return false
	map._process(0.2)
	assert_eq(map._hits.size(), 2)
	map._process(SectionView.HIT_SECONDS + 0.1)
	map._process(0.2)
	assert_eq(map._hits.size(), 0, "Then it goes away")
