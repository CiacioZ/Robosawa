# test_network.gd - Unit test della rete di corridoi, scale e ascensori (2026-12-28)
# Caselle disegnate sulla mappa che si uniscono da sole: biforcazioni, pianerottoli, corrente,
# percorsi per lo Scramble Time, danni che si smorzano, crolli, macerie e salvataggio.
extends GutTest

var _bm: BaseManager
var _sm: StaffManager


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.TITANO_SOLITARIO, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_sm = StaffManager.new()
	add_child_autofree(_sm)


func _graph() -> BaseGraph:
	return GameState.base_graph


func _room(type: RoomData.RoomType, cell: Vector2i) -> int:
	return _bm.place_room(type, cell)


# --- Costruire ---

func test_corridor_joins_the_rooms_at_its_ends():
	var a := _room(RoomData.RoomType.ALLOGGI, Vector2i(0, 0))
	var b := _room(RoomData.RoomType.ALLOGGI, Vector2i(5, 0))
	# Trascinando da dentro una stanza a dentro l'altra contano solo le caselle in mezzo
	var plan := BaseLayout.plan_line(BaseGraph.CORRIDOIO, Vector2i(1, 0), Vector2i(5, 0))
	assert_eq(plan["error"], "")
	assert_eq(plan["cells"], [Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0)] as Array[Vector2i])
	assert_eq(plan["cost"], 3 * BaseLayout.PASSAGE_COST[BaseGraph.CORRIDOIO], "No digging inside the cavern")
	var leghe: int = GameState.resources["leghe"]
	assert_eq(_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(1, 0), Vector2i(5, 0)), "")
	assert_eq(GameState.resources["leghe"], leghe - plan["cost"])
	assert_eq(_graph().network_links(a), { b: 3 })
	assert_true(b in _graph().get_neighbors(a, "cavo_energia"), "The power runs in the corridor, for now")


func test_a_corridor_branches_with_stairs():
	# Un corridoio al piano 0; la scala sopra una sua casella scende a servire due stanze
	var top := _room(RoomData.RoomType.ALLOGGI, Vector2i(0, 0))
	var left := _room(RoomData.RoomType.ALLOGGI, Vector2i(2, 2))
	var right := _room(RoomData.RoomType.BAR, Vector2i(5, 1))
	assert_eq(_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(2, 0), Vector2i(6, 0)), "")
	assert_eq(_bm.build_line(BaseGraph.SCALA, Vector2i(4, 0), Vector2i(4, 2)), "")
	assert_eq(_graph().passages[Vector2i(4, 0)]["kind"], BaseGraph.SCALA, "The corridor cell becomes a landing")
	var links := _graph().network_links(top)
	assert_eq(links[right], 4, "Two cells of corridor and two landings")
	assert_eq(links[left], 5)
	assert_true(right in _graph().get_neighbors(left, "corridoio"), "Rooms on both sides of the same stairs")
	assert_eq(_graph().passage_neighbors(Vector2i(4, 0)).size(), 3, "Left, right and down: a junction")


func test_corridors_do_not_climb():
	var top := _room(RoomData.RoomType.ALLOGGI, Vector2i(0, 0))
	var low := _room(RoomData.RoomType.ALLOGGI, Vector2i(0, 1))
	_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(2, 0), Vector2i(3, 0))
	_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(2, 1), Vector2i(3, 1))
	assert_false(low in _graph().get_neighbors(top), "One above the other is not enough")
	GameState.techs.append(BaseLayout.ELEVATOR_TECH)
	_bm.build_line(BaseGraph.SCALA, Vector2i(4, 0), Vector2i(4, 0))
	_bm.build_line(BaseGraph.ASCENSORE, Vector2i(4, 1), Vector2i(4, 1))
	assert_false(low in _graph().get_neighbors(top), "Stairs do not lead into an elevator")
	_bm.build_line(BaseGraph.ASCENSORE, Vector2i(4, 0), Vector2i(4, 0))
	assert_true(low in _graph().get_neighbors(top), "Elevator over the stairs: now it works")


func test_what_cannot_be_drawn():
	_room(RoomData.RoomType.ALLOGGI, Vector2i(0, 0))
	_room(RoomData.RoomType.ALLOGGI, Vector2i(3, 0))
	assert_string_contains(_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(2, 0), Vector2i(6, 0)), "stanza")
	assert_string_contains(_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(0, 0), Vector2i(1, 0)), "stanza")
	assert_string_contains(_bm.build_line(BaseGraph.SCALA, Vector2i(3, 0), Vector2i(3, 2)), "accanto")
	assert_string_contains(_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(5, 6), Vector2i(7, 6)), "non ancora scavato")
	assert_string_contains(_bm.build_line(BaseGraph.ASCENSORE, Vector2i(6, 0), Vector2i(6, 1)), "tecnologia")
	assert_eq(_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(5, 0), Vector2i(6, 0)), "")
	assert_string_contains(_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(5, 0), Vector2i(6, 0)), "già")
	GameState.resources["leghe"] = 1
	assert_string_contains(_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(5, 1), Vector2i(6, 1)), "Servono")


func test_digging_down_with_the_stairs():
	assert_eq(_bm.build_line(BaseGraph.SCALA, Vector2i(3, 2), Vector2i(3, 5)), "")
	for y in range(3, 6):
		assert_true(BaseLayout.is_excavated(Vector2i(3, y)))
	assert_eq(BaseLayout.placement_error(RoomData.RoomType.LABORATORIO, Vector2i(4, 5)), "", "A new floor to build on")


# --- Togliere ---

func test_a_corridor_is_cheap_to_remove_a_room_is_not():
	_room(RoomData.RoomType.GENERATORE, Vector2i(0, 0))
	_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(2, 0), Vector2i(5, 0))
	var leghe: int = GameState.resources["leghe"]
	var fondi: int = GameState.resources["fondi"]
	assert_eq(_bm.remove_line(Vector2i(2, 0), Vector2i(5, 0)), 6, "Three quarters back")
	assert_eq(GameState.resources["leghe"], leghe + 6)
	assert_eq(GameState.resources["fondi"], fondi, "And no work to pay")
	assert_eq(_bm.remove_line(Vector2i(2, 0), Vector2i(5, 0)), -1, "Nothing left")
	assert_true(BaseLayout.is_excavated(Vector2i(3, 0)), "The digging stays")
	assert_true(_graph().rubble.is_empty(), "Free at once")


func test_a_room_takes_the_place_of_a_corridor():
	var gen := _room(RoomData.RoomType.GENERATORE, Vector2i(0, 0))
	var far := _room(RoomData.RoomType.ALLOGGI, Vector2i(6, 0))
	_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(2, 0), Vector2i(5, 0))
	var refund := BaseLayout.passage_refund([Vector2i(2, 0), Vector2i(3, 0)] as Array[Vector2i])
	assert_eq(BaseLayout.placement_cost(RoomData.RoomType.BAR, Vector2i(2, 0)), RoomData.BASE_COSTS[RoomData.RoomType.BAR] - refund)
	var bar := _room(RoomData.RoomType.BAR, Vector2i(2, 0))
	assert_ne(bar, -1)
	assert_eq(_graph().passages.size(), 2)
	assert_true(gen in _graph().get_neighbors(bar) and far in _graph().get_neighbors(bar), "Still all connected")
	_bm.build_line(BaseGraph.SCALA, Vector2i(5, 0), Vector2i(5, 1))
	assert_string_contains(BaseLayout.placement_error(RoomData.RoomType.ACCUMULATORE, Vector2i(5, 0)), "scala")


func test_rubble_lets_only_corridors_through():
	_room(RoomData.RoomType.GENERATORE, Vector2i(0, 0))
	var bar := _room(RoomData.RoomType.BAR, Vector2i(2, 0))
	_bm.demolish_room(bar)
	assert_eq(_graph().rubble.size(), 2)
	assert_eq(_room(RoomData.RoomType.ALLOGGI, Vector2i(2, 0)), -1)
	var plan := BaseLayout.plan_line(BaseGraph.CORRIDOIO, Vector2i(2, 0), Vector2i(2, 0))
	assert_eq(plan["cost"], BaseLayout.PASSAGE_COST[BaseGraph.CORRIDOIO] + BaseLayout.RUBBLE_PASSAGE_COST)
	assert_eq(_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(2, 0), Vector2i(2, 0)), "")
	assert_eq(_graph().rubble.size(), 1)
	for i in RoomData.RUBBLE_CYCLES:
		_graph().clear_rubble()
	assert_true(_graph().rubble.is_empty())
	assert_ne(_room(RoomData.RoomType.ALLOGGI, Vector2i(2, 0)), -1)


# --- Percorsi ---

func test_travel_times_along_the_network():
	var hangar := _room(RoomData.RoomType.HANGAR, Vector2i(0, 0))
	_bm.build_line(BaseGraph.SCALA, Vector2i(2, 3), Vector2i(2, 4))
	var quarters := _room(RoomData.RoomType.ALLOGGI, Vector2i(3, 4))
	_graph().nodes[quarters].powered = true
	assert_eq(ScrambleTime.travel_time(quarters, hangar), ScrambleTime.UNREACHABLE, "The stairs do not reach the Hangar yet")
	_bm.build_line(BaseGraph.SCALA, Vector2i(2, 2), Vector2i(2, 2))
	# Mezza stanza e mezza casella (3), due piani di scala (16), mezza casella e mezzo Hangar (3), cabina
	assert_eq(ScrambleTime.travel_time(quarters, hangar), 3.0 + 16.0 + 3.0 + ScrambleTime.BOARDING_SECONDS)
	var way := ScrambleTime.route(quarters, hangar)
	assert_eq(way["cells"], [Vector2i(2, 4), Vector2i(2, 3), Vector2i(2, 2)])
	assert_eq(way["rooms"], [quarters, hangar])
	# L'ascensore si aspetta una volta sola: 4 s + 2 piani × 2 s
	GameState.techs.append(BaseLayout.ELEVATOR_TECH)
	_bm.build_line(BaseGraph.ASCENSORE, Vector2i(2, 2), Vector2i(2, 4))
	assert_eq(ScrambleTime.travel_time(quarters, hangar), 3.0 + 4.0 + 4.0 + 3.0 + ScrambleTime.BOARDING_SECONDS)
	_graph().passages[Vector2i(2, 4)]["hp"] -= 1
	assert_eq(ScrambleTime.travel_time(quarters, hangar), 14.0 + ScrambleTime.WRECK_SECONDS + ScrambleTime.BOARDING_SECONDS, "Debris on the way")


func test_the_faster_way_around():
	var hangar := _room(RoomData.RoomType.HANGAR, Vector2i(0, 0))
	var quarters := _room(RoomData.RoomType.ALLOGGI, Vector2i(6, 0))
	_graph().nodes[quarters].powered = true
	_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(2, 0), Vector2i(5, 0))
	assert_eq(ScrambleTime.travel_time(quarters, hangar), 4.0 + 8.0 + ScrambleTime.BOARDING_SECONDS)
	# Un secondo giro più lungo non cambia niente, finché il primo tiene
	_bm.build_line(BaseGraph.SCALA, Vector2i(2, 0), Vector2i(2, 1))
	_bm.build_line(BaseGraph.SCALA, Vector2i(5, 0), Vector2i(5, 1))
	_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(3, 1), Vector2i(4, 1))
	assert_eq(ScrambleTime.travel_time(quarters, hangar), 4.0 + 8.0 + ScrambleTime.BOARDING_SECONDS)
	_graph().passages[Vector2i(3, 0)]["hp"] = 0
	assert_eq(ScrambleTime.travel_time(quarters, hangar), 4.0 + 8.0 + 8.0 + ScrambleTime.BOARDING_SECONDS, "Downstairs, and into the Hangar from the floor below")


# --- Danni ---

func _damage() -> DamageManager:
	var dm := DamageManager.new()
	add_child_autofree(dm)
	return dm


func test_a_corridor_softens_the_blow():
	var hit := _room(RoomData.RoomType.ALLOGGI, Vector2i(2, 0))
	var beside := _room(RoomData.RoomType.ALLOGGI, Vector2i(0, 0))
	var near := _room(RoomData.RoomType.ALLOGGI, Vector2i(5, 0))
	_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(4, 0), Vector2i(4, 0))
	_bm.build_line(BaseGraph.SCALA, Vector2i(4, 0), Vector2i(4, 2))
	var far := _room(RoomData.RoomType.ALLOGGI, Vector2i(5, 2))
	_damage().apply_damage_to_room(hit, 40)
	var lost := func(id: int) -> int: return 100 - _graph().nodes[id].hp
	assert_gte(lost.call(beside), lost.call(near) * 2, "The room next door takes much more")
	assert_gt(lost.call(near), lost.call(far), "The longer the way, the less arrives")
	assert_lt(_graph().passages[Vector2i(4, 0)]["hp"], BaseGraph.PASSAGE_HP, "The corridor takes its share")


func test_a_collapsed_cell_cuts_the_wing_off():
	var gen := _room(RoomData.RoomType.GENERATORE, Vector2i(0, 0))
	var bar := _room(RoomData.RoomType.BAR, Vector2i(5, 0))
	_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(2, 0), Vector2i(4, 0))
	assert_true(_graph().is_connected_to_energy(bar))
	var dm := _damage()
	watch_signals(dm)
	assert_true(dm.damage_passage(Vector2i(3, 0), 100))
	assert_signal_emitted(dm, "passage_collapsed")
	assert_false(_graph().is_connected_to_energy(bar), "In the dark")
	assert_false(bar in _graph().get_neighbors(gen))
	# Un secondo percorso tiene accesa la stanza
	_bm.build_line(BaseGraph.SCALA, Vector2i(2, 0), Vector2i(2, 1))
	_bm.build_line(BaseGraph.SCALA, Vector2i(4, 0), Vector2i(4, 1))
	_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(3, 1), Vector2i(3, 1))
	assert_true(_graph().is_connected_to_energy(bar), "Worth having two ways")
	# Il Manutentore del Generatore la riapre da solo
	_room(RoomData.RoomType.ALLOGGI, Vector2i(0, 1))
	var worker := _sm.recruit("MANUTENTORE_BASE")
	assert_true(_sm.assign_to_room(worker, gen))
	worker.stats["riparazione"] = 5
	for i in 5:
		dm._tick_repairs()
	assert_false(_graph().is_open(Vector2i(3, 0)), "Clearing it takes a while")
	for i in 5:
		dm._tick_repairs()
	assert_true(_graph().is_open(Vector2i(3, 0)))
	assert_signal_emitted(dm, "passage_reopened")
	assert_eq(_graph().passages[Vector2i(3, 0)]["hp"], BaseGraph.PASSAGE_HP)


func test_the_hasty_way_to_reopen_a_collapse():
	_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(2, 0), Vector2i(4, 0))
	_graph().passages[Vector2i(3, 0)]["hp"] = 0
	assert_string_contains(BaseLayout.placement_error(RoomData.RoomType.BAR, Vector2i(3, 0)), "crollato")
	assert_eq(_bm.remove_line(Vector2i(3, 0), Vector2i(3, 0)), 0, "Nothing to recover")
	assert_true(_graph().rubble.has(Vector2i(3, 0)))
	var leghe: int = GameState.resources["leghe"]
	assert_eq(_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(2, 0), Vector2i(4, 0)), "")
	assert_eq(leghe - GameState.resources["leghe"], BaseLayout.PASSAGE_COST[BaseGraph.CORRIDOIO] + BaseLayout.RUBBLE_PASSAGE_COST)
	assert_true(_graph().is_open(Vector2i(3, 0)))


func test_water_and_pests_slow_down_in_a_corridor():
	var a := _room(RoomData.RoomType.ALLOGGI, Vector2i(0, 0))
	var door := _room(RoomData.RoomType.ALLOGGI, Vector2i(2, 0))
	var far := _room(RoomData.RoomType.ALLOGGI, Vector2i(6, 0))
	_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(4, 0), Vector2i(5, 0))
	assert_eq(_graph().spread_factor(a, door), 1.0)
	assert_eq(_graph().spread_factor(door, far), 0.25, "Half for every cell")
	assert_eq(_graph().spread_factor(a, far), 0.0, "There is a room in between")


# --- Salvataggio ---

func _reload(data: Dictionary) -> void:
	var saver := SaveManager.new()
	add_child_autofree(saver)
	assert_true(saver.deserialize_state(JSON.parse_string(JSON.stringify(data))))


func _saved() -> Dictionary:
	var saver := SaveManager.new()
	add_child_autofree(saver)
	return saver.serialize_state()


func test_the_network_survives_save_and_load():
	var a := _room(RoomData.RoomType.ALLOGGI, Vector2i(0, 0))
	var b := _room(RoomData.RoomType.ALLOGGI, Vector2i(5, 1))
	_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(2, 0), Vector2i(4, 0))
	_bm.build_line(BaseGraph.SCALA, Vector2i(4, 0), Vector2i(4, 1))
	_graph().passages[Vector2i(2, 0)]["hp"] = 12
	_graph().rubble[Vector2i(7, 2)] = 9
	_reload(_saved())
	assert_eq(_graph().passages.size(), 4)
	assert_eq(_graph().passages[Vector2i(4, 1)]["kind"], BaseGraph.SCALA)
	assert_eq(_graph().passages[Vector2i(2, 0)]["hp"], 12)
	assert_eq(_graph().rubble, { Vector2i(7, 2): 9 })
	assert_true(b in _graph().get_neighbors(a))


## Prima della rete i corridoi e le scale erano archi tra due stanze.
func test_old_saves_keep_their_links():
	var a := _room(RoomData.RoomType.ALLOGGI, Vector2i(0, 0))
	var b := _room(RoomData.RoomType.ALLOGGI, Vector2i(5, 0))
	var low := _room(RoomData.RoomType.ALLOGGI, Vector2i(0, 1))
	var cells: Array[Vector2i] = [Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0)]
	_graph().add_edge(a, b, "corridoio", BaseGraph.CORRIDOIO, 3, cells)
	_graph().add_edge(a, b, "cavo_energia", BaseGraph.CORRIDOIO, 3)
	_graph().add_edge(a, low, "corridoio", BaseGraph.SCALA, 1, [], 0)
	_graph().add_edge(a, low, "cavo_energia", BaseGraph.SCALA, 1, [], 0)
	var data := _saved()
	data["base_graph"].erase("passages")
	data["base_graph"].erase("rubble")
	_reload(data)
	assert_eq(_graph().passages.size(), 3, "The corridor is now three cells of the network")
	assert_true(b in _graph().get_neighbors(a, "cavo_energia"))
	assert_true(low in _graph().get_neighbors(a, "corridoio"), "The old stairs still work")
	assert_eq(_graph().edges.size(), 2, "Only the old stairs stay as a direct link")
	assert_eq(ScrambleTime._steps(_graph(), a, b, {}).size(), 2, "Down the stairs or into the corridor")
