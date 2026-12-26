# test_section_view.gd - Unit test della base in sezione (GDD §2)
# Posto delle stanze, scavo, porte tra stanze affiancate, corridoi, scale e ascensori,
# percorsi più rapidi per lo Scramble Time e salvataggio della geometria.
extends GutTest

var _bm: BaseManager
var _sm: StaffManager


func before_each():
	_new_game(GameData.BaseType.GEOFRONT)


func _new_game(base: GameData.BaseType) -> void:
	GameState.start_new_game("Test", GameData.EnergyType.XENOBIOLOGIA, base,
		GameData.RobotArchetype.TITANO_SOLITARIO, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	if _bm == null or not is_instance_valid(_bm):
		_bm = BaseManager.new()
		add_child_autofree(_bm)
		_sm = StaffManager.new()
		add_child_autofree(_sm)


func _room(id: int) -> RoomData:
	return GameState.base_graph.nodes[id]


func _walk_links(a: int, b: int) -> Array:
	return GameState.base_graph.edges.filter(func(e): return e["type"] == "corridoio" \
		and ((e["from"] == a and e["to"] == b) or (e["from"] == b and e["to"] == a)))


# --- Dimensioni e posto ---

func test_rooms_have_widths_from_one_to_four():
	for t in RoomData.RoomType.values():
		assert_between(RoomData.width_of(t), 1, 4)
	assert_eq(RoomData.height_of(RoomData.RoomType.HANGAR), 3, "Vertical Hangar")
	assert_eq(RoomData.footprint(RoomData.RoomType.LABORATORIO, Vector2i(2, 1)),
		[Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 1)] as Array[Vector2i])


func test_start_cavern_is_free_to_build():
	var leghe: int = GameState.resources["leghe"]
	var gen := _bm.place_room(RoomData.RoomType.GENERATORE, Vector2i(0, 0))
	assert_ne(gen, -1)
	assert_eq(GameState.resources["leghe"], leghe - RoomData.BASE_COSTS[RoomData.RoomType.GENERATORE], "No digging inside the cavern")
	assert_eq(_room(gen).position, Vector2i(0, 0))


func test_rooms_cannot_overlap_or_leave_the_grid():
	_bm.place_room(RoomData.RoomType.LABORATORIO, Vector2i(0, 0))
	assert_ne(BaseLayout.placement_error(RoomData.RoomType.ALLOGGI, Vector2i(2, 0)), "", "Overlaps the lab")
	assert_eq(_bm.place_room(RoomData.RoomType.ALLOGGI, Vector2i(2, 0)), -1)
	assert_ne(BaseLayout.placement_error(RoomData.RoomType.GIARDINO_ZEN, Vector2i(13, 0)), "", "Outside the grid")
	assert_ne(BaseLayout.placement_error(RoomData.RoomType.HANGAR, Vector2i(10, 6)), "", "Hangar too tall")
	assert_eq(BaseLayout.placement_error(RoomData.RoomType.ALLOGGI, Vector2i(3, 0)), "")


func test_digging_costs_little_sideways_and_a_lot_downwards():
	# Piano 0 già aperto: 2 caselle fuori dalla caverna a 2⚙️
	assert_eq(BaseLayout.placement_cost(RoomData.RoomType.ALLOGGI, Vector2i(8, 0)),
		RoomData.BASE_COSTS[RoomData.RoomType.ALLOGGI] + 2 * BaseLayout.DIG_HORIZONTAL)
	# Piano 3 nuovo: 8⚙️ per casella
	assert_eq(BaseLayout.placement_cost(RoomData.RoomType.ALLOGGI, Vector2i(0, 3)),
		RoomData.BASE_COSTS[RoomData.RoomType.ALLOGGI] + 2 * BaseLayout.DIG_VERTICAL)
	var leghe: int = GameState.resources["leghe"]
	var id := _bm.place_room(RoomData.RoomType.ALLOGGI, Vector2i(0, 3))
	assert_eq(GameState.resources["leghe"], leghe - RoomData.BASE_COSTS[RoomData.RoomType.ALLOGGI] - 2 * BaseLayout.DIG_VERTICAL)
	assert_true(BaseLayout.is_excavated(Vector2i(1, 3)))
	# Ora il piano 3 è aperto: allargarsi costa poco
	assert_eq(BaseLayout.placement_cost(RoomData.RoomType.ALLOGGI, Vector2i(2, 3)),
		RoomData.BASE_COSTS[RoomData.RoomType.ALLOGGI] + 2 * BaseLayout.DIG_HORIZONTAL)
	assert_ne(id, -1)


func test_new_floors_open_next_to_the_excavation():
	assert_ne(BaseLayout.placement_error(RoomData.RoomType.ALLOGGI, Vector2i(0, 5)), "", "Two floors below the cavern")
	assert_eq(BaseLayout.placement_error(RoomData.RoomType.ALLOGGI, Vector2i(10, 0)), "",
		"Anywhere on an open floor, a corridor will reach it")


func test_mountain_digs_cheap_sideways_and_expensive_downwards():
	_new_game(GameData.BaseType.MONTAGNA)
	assert_eq(BaseLayout.dig_cost(RoomData.footprint(RoomData.RoomType.ALLOGGI, Vector2i(8, 0))), 2)
	assert_eq(BaseLayout.dig_cost(RoomData.footprint(RoomData.RoomType.ALLOGGI, Vector2i(0, 3))), 32)


func test_fortress_has_a_small_ready_grid():
	_new_game(GameData.BaseType.FORTEZZA_ITINERANTE)
	assert_eq(BaseLayout.grid_size(), BaseLayout.FORTEZZA_GRID_SIZE)
	assert_eq(BaseLayout.placement_cost(RoomData.RoomType.ALLOGGI, Vector2i(10, 3)),
		RoomData.BASE_COSTS[RoomData.RoomType.ALLOGGI], "Nothing to dig")
	assert_ne(BaseLayout.placement_error(RoomData.RoomType.ALLOGGI, Vector2i(0, 4)), "", "Only four floors")


func test_suggested_cell_is_next_to_the_room():
	var lab := _bm.place_room(RoomData.RoomType.LABORATORIO, Vector2i(2, 1))
	var cell := BaseLayout.suggest_cell(RoomData.RoomType.ALLOGGI, lab)
	var id := _bm.place_room(RoomData.RoomType.ALLOGGI, cell)
	assert_true(BaseLayout.are_adjacent(_room(lab), _room(id)))


# --- Porte tra stanze affiancate ---

func test_side_by_side_rooms_connect_by_themselves():
	var gen := _bm.place_room(RoomData.RoomType.GENERATORE, Vector2i(0, 0))
	var lab := _bm.place_room(RoomData.RoomType.LABORATORIO, Vector2i(2, 0))
	var far := _bm.place_room(RoomData.RoomType.ALLOGGI, Vector2i(6, 0))   # una casella di distanza
	var graph := GameState.base_graph
	assert_true(lab in graph.get_neighbors(gen, "corridoio"))
	assert_true(lab in graph.get_neighbors(gen, "cavo_energia"), "Energy flows by adjacency")
	assert_eq(_walk_links(gen, lab)[0]["kind"], BaseGraph.PORTA)
	assert_false(far in graph.get_neighbors(lab, "corridoio"), "A gap means no door")
	var below := _bm.place_room(RoomData.RoomType.ALLOGGI, Vector2i(0, 1))
	assert_false(below in graph.get_neighbors(gen, "corridoio"), "No door through the floor")


func test_hangar_connects_rooms_on_each_of_its_floors():
	var hangar := _bm.place_room(RoomData.RoomType.HANGAR, Vector2i(0, 0))
	var top := _bm.place_room(RoomData.RoomType.GENERATORE, Vector2i(2, 0))
	var bottom := _bm.place_room(RoomData.RoomType.ALLOGGI, Vector2i(2, 2))
	var graph := GameState.base_graph
	assert_true(top in graph.get_neighbors(hangar, "corridoio"))
	assert_true(bottom in graph.get_neighbors(hangar, "corridoio"))
	assert_true(bottom in graph.get_energy_network(), "Power reaches the lower floor through the Hangar")


func test_restore_links_rebuilds_destroyed_doors_and_cables():
	var gen := _bm.place_room(RoomData.RoomType.GENERATORE, Vector2i(0, 0))
	var lab := _bm.place_room(RoomData.RoomType.LABORATORIO, Vector2i(2, 0))
	var graph := GameState.base_graph
	graph.remove_edge(gen, lab, "corridoio")
	graph.remove_edge(gen, lab, "cavo_energia")
	assert_eq(_bm.missing_links(lab), { "corridors": 1, "cables": 1 })
	assert_eq(_bm.restore_links(lab), 2)
	assert_true(lab in graph.get_neighbors(gen, "corridoio"))
	assert_true(lab in graph.get_neighbors(gen, "cavo_energia"))
	assert_eq(_bm.missing_links(lab), { "corridors": 0, "cables": 0 })


func test_destroyed_room_frees_its_cells():
	var lab := _bm.place_room(RoomData.RoomType.LABORATORIO, Vector2i(0, 0))
	GameState.base_graph.remove_room(lab)
	assert_eq(BaseLayout.placement_error(RoomData.RoomType.LABORATORIO, Vector2i(0, 0)), "")


# --- Corridoi, scale e ascensori ---

func test_corridor_joins_rooms_on_the_same_floor():
	var a := _bm.place_room(RoomData.RoomType.ALLOGGI, Vector2i(0, 0))
	var b := _bm.place_room(RoomData.RoomType.ALLOGGI, Vector2i(5, 0))   # caselle 2, 3, 4 in mezzo
	var plan := BaseLayout.plan_passage(a, b, BaseGraph.CORRIDOIO)
	assert_eq(plan["cost"], BaseLayout.CORRIDOR_BASE_COST + 3 * BaseLayout.CORRIDOR_CELL_COST)
	var leghe: int = GameState.resources["leghe"]
	assert_eq(_bm.build_passage(a, b, BaseGraph.CORRIDOIO), "")
	assert_eq(GameState.resources["leghe"], leghe - plan["cost"])
	var link: Dictionary = _walk_links(a, b)[0]
	assert_eq(link["kind"], BaseGraph.CORRIDOIO)
	assert_eq(link["length"], 3)
	assert_true(b in GameState.base_graph.get_neighbors(a, "cavo_energia"), "The cable runs in the corridor")
	assert_ne(BaseLayout.placement_error(RoomData.RoomType.ACCUMULATORE, Vector2i(3, 0)), "", "The corridor takes the cells")


func test_corridor_rules():
	var a := _bm.place_room(RoomData.RoomType.ALLOGGI, Vector2i(0, 0))
	var b := _bm.place_room(RoomData.RoomType.ALLOGGI, Vector2i(2, 0))
	var c := _bm.place_room(RoomData.RoomType.ALLOGGI, Vector2i(5, 0))
	var d := _bm.place_room(RoomData.RoomType.ALLOGGI, Vector2i(0, 1))
	assert_ne(_bm.build_passage(a, b, BaseGraph.CORRIDOIO), "", "Already side by side")
	assert_ne(_bm.build_passage(a, c, BaseGraph.CORRIDOIO), "", "A room is in the way")
	assert_ne(_bm.build_passage(a, d, BaseGraph.CORRIDOIO), "", "Different floors")
	assert_eq(_bm.build_passage(b, c, BaseGraph.CORRIDOIO), "")


func test_stairs_climb_a_shared_column_and_stop_on_the_way():
	var top := _bm.place_room(RoomData.RoomType.LABORATORIO, Vector2i(0, 0))
	var middle := _bm.place_room(RoomData.RoomType.ALLOGGI, Vector2i(2, 1))
	var bottom := _bm.place_room(RoomData.RoomType.OFFICINA, Vector2i(1, 3))
	assert_eq(BaseLayout.plan_passage(top, bottom, BaseGraph.SCALA)["cost"],
		BaseLayout.STAIRS_FLOOR_COST * 3 + BaseLayout.dig_cost([Vector2i(1, 2)] as Array[Vector2i]))
	assert_eq(_bm.build_passage(top, bottom, BaseGraph.SCALA), "")
	# Colonna 1: tra il Laboratorio e l'Officina non ci sono stanze (gli Alloggi partono da 2)
	assert_eq(_walk_links(top, bottom)[0]["length"], 3)
	var far := _bm.place_room(RoomData.RoomType.ALLOGGI, Vector2i(6, 3))
	assert_ne(_bm.build_passage(top, far, BaseGraph.SCALA), "", "No shared column")
	assert_true(middle in GameState.base_graph.nodes)


func test_stairs_through_a_room_stop_there():
	var top := _bm.place_room(RoomData.RoomType.ALLOGGI, Vector2i(0, 0))
	var middle := _bm.place_room(RoomData.RoomType.ALLOGGI, Vector2i(0, 1))
	var bottom := _bm.place_room(RoomData.RoomType.ALLOGGI, Vector2i(0, 2))
	assert_eq(_bm.build_passage(top, bottom, BaseGraph.SCALA), "")
	assert_eq(_walk_links(top, middle)[0]["kind"], BaseGraph.SCALA)
	assert_eq(_walk_links(middle, bottom)[0]["kind"], BaseGraph.SCALA)
	assert_eq(_walk_links(top, bottom), [], "Two flights, one per floor")


func test_shortcuts_make_the_scramble_faster():
	# Hangar nelle colonne 0-1 (piani 0-2), Laboratorio affiancato al piano 2,
	# Alloggi due piani più sotto
	var hangar := _bm.place_room(RoomData.RoomType.HANGAR, Vector2i(0, 0))
	var lab := _bm.place_room(RoomData.RoomType.LABORATORIO, Vector2i(2, 2))
	_bm.place_room(RoomData.RoomType.ALLOGGI, Vector2i(2, 3))
	var quarters := _bm.place_room(RoomData.RoomType.ALLOGGI, Vector2i(2, 4))
	assert_eq(ScrambleTime.travel_time(quarters, hangar), ScrambleTime.UNREACHABLE, "No way up yet")
	# Scala nella colonna 2, con fermata negli Alloggi del piano 3:
	# 4 + 8 (Alloggi → Alloggi) + 5 + 8 (→ Laboratorio) + 5 (→ Hangar) + 10 in cabina
	assert_eq(_bm.build_passage(lab, quarters, BaseGraph.SCALA), "")
	var by_stairs := ScrambleTime.travel_time(quarters, hangar)
	assert_eq(by_stairs, 40.0)
	# Ascensore nella colonna 1, dall'Hangar a un Accumulatore accanto agli Alloggi:
	# 3 (→ Accumulatore) + 3 + 4 + 2×2 (ascensore) + 10 in cabina
	GameState.techs.append(BaseLayout.ELEVATOR_TECH)
	var stop := _bm.place_room(RoomData.RoomType.ACCUMULATORE, Vector2i(1, 4))
	assert_eq(_bm.build_passage(hangar, stop, BaseGraph.ASCENSORE), "")
	assert_eq(ScrambleTime.travel_time(quarters, hangar), 24.0, "The elevator is the faster route")


func test_elevator_needs_the_tech():
	var top := _bm.place_room(RoomData.RoomType.ALLOGGI, Vector2i(0, 0))
	var bottom := _bm.place_room(RoomData.RoomType.ALLOGGI, Vector2i(0, 2))
	assert_ne(_bm.build_passage(top, bottom, BaseGraph.ASCENSORE), "")
	GameState.techs.append(BaseLayout.ELEVATOR_TECH)
	assert_eq(_bm.build_passage(top, bottom, BaseGraph.ASCENSORE), "")
	assert_eq(_bm.build_passage(top, bottom, BaseGraph.SCALA), "", "Stairs next to the elevator, another column")
	assert_ne(_bm.build_passage(top, bottom, BaseGraph.SCALA), "", "Both columns taken")


# --- Salvataggio ---

func test_layout_survives_save_and_load():
	var a := _bm.place_room(RoomData.RoomType.ALLOGGI, Vector2i(0, 0))
	var b := _bm.place_room(RoomData.RoomType.ALLOGGI, Vector2i(5, 0))
	_bm.place_room(RoomData.RoomType.ALLOGGI, Vector2i(0, 3))
	_bm.build_passage(a, b, BaseGraph.CORRIDOIO)
	var sm := SaveManager.new()
	add_child_autofree(sm)
	var data := sm.serialize_state()
	assert_eq(int(data["version"]), 3)
	var json = JSON.parse_string(JSON.stringify(data))
	assert_true(sm.deserialize_state(json))
	var link: Dictionary = _walk_links(a, b)[0]
	assert_eq(link["kind"], BaseGraph.CORRIDOIO)
	assert_eq(link["cells"], [Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0)] as Array[Vector2i])
	assert_true(BaseLayout.is_excavated(Vector2i(1, 3)))
	assert_eq(_room(b).position, Vector2i(5, 0))
