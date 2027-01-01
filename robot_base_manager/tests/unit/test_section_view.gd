# test_section_view.gd - Unit test della base in sezione (GDD §2)
# Posto delle stanze, scavo, porte tra stanze affiancate. La rete di corridoi, scale e
# ascensori è in test_network.gd.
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
	assert_ne(BaseLayout.placement_error(RoomData.RoomType.ALLOGGI, Vector2i(0, BaseLayout.FORTEZZA_GRID_SIZE.y)), "", "Nothing below the last floor")


## Una di ogni tipo, tre Generatori e qualche doppione: con un po' di ordine ci sta tutto, pozzi e antenna compresi.
func test_a_fortress_holds_one_of_everything():
	const Type := RoomData.RoomType
	_new_game(GameData.BaseType.FORTEZZA_ITINERANTE)
	GameState.resources = { "energia": 1000, "leghe": 9000, "fondi": 9000, "dati": 1000 }
	GameState.story["act"] = 3
	LaunchBays.required = true
	assert_eq(_bm.build_line(BaseGraph.SCALA, Vector2i(2, 0), Vector2i(2, 5)), "")
	var plan := [
		[Type.HANGAR_NAVICELLA, 0, 0], [Type.HANGAR_NAVICELLA, 3, 0], [Type.HANGAR_NAVICELLA, 5, 0], [Type.HANGAR_SUPPORTO, 7, 0], [Type.OFFICINA, 10, 0],
		[Type.GENERATORE, 0, 1], [Type.INFERMERIA, 3, 1], [Type.ALLOGGI, 5, 1], [Type.GUARDIOLA, 7, 1], [Type.SALA_TRASMISSIONI, 9, 1], [Type.ALLOGGI, 12, 1],
		[Type.GENERATORE, 0, 2], [Type.LABORATORIO, 3, 2], [Type.LABORATORIO, 6, 2], [Type.FONDERIA, 9, 2], [Type.BAR, 12, 2],
		[Type.GENERATORE, 0, 3], [Type.ARMERIA, 3, 3], [Type.ADDESTRAMENTO, 6, 3], [Type.FONDERIA, 9, 3], [Type.RADAR, 12, 3],
		[Type.MAGAZZINO, 0, 4], [Type.CANTIERE, 3, 4], [Type.MENSA, 7, 4], [Type.ALLOGGI, 10, 4], [Type.CELLA, 12, 4], [Type.DEPOSITO_SCORIE, 0, 5]]
	for room: Array in plan:
		assert_eq(BaseLayout.placement_error(room[0], Vector2i(room[1], room[2])), "", Type.keys()[room[0]])
		assert_ne(_bm.place_room(room[0], Vector2i(room[1], room[2])), -1)
	LaunchBays.required = false
	assert_lte(LaunchBays.counted_rooms(), GameData.FORTEZZA_MAX_ROOMS)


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
	assert_eq(graph.edges.filter(func(e): return e["type"] == "corridoio")[0]["kind"], BaseGraph.PORTA)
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
