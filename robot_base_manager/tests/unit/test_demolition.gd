# test_demolition.gd - Demolizione delle stanze: rimborso, blocchi, personale e spazio
extends GutTest

var _bm: BaseManager


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.QUANTISTICA, GameData.BaseType.FORTEZZA_ITINERANTE,
		GameData.RobotArchetype.TITANO_SOLITARIO, false)
	GameState.resources["leghe"] = 5000
	_bm = BaseManager.new()
	add_child_autofree(_bm)


func after_each():
	GameState.attack = {}


func _place(type: RoomData.RoomType, cell: Vector2i) -> int:
	return _bm.place_room(type, cell)


func test_refund_is_a_part_of_what_was_spent():
	var id := _place(RoomData.RoomType.LABORATORIO, Vector2i(0, 0))
	var room: RoomData = GameState.base_graph.nodes[id]
	assert_eq(room.demolition_refund(), int(RoomData.BASE_COSTS[room.type] * RoomData.DEMOLITION_REFUND))
	var spent: int = RoomData.BASE_COSTS[room.type]
	for i in 2:
		spent += room.get_upgrade_metal_cost()
		room.level += 1
	assert_eq(room.invested_metal(), spent, "Build plus upgrades")
	assert_eq(room.demolition_refund(), int(spent * RoomData.DEMOLITION_REFUND))
	room.hp = 50
	assert_eq(room.demolition_refund(), int(spent * RoomData.DEMOLITION_REFUND / 2.0), "A damaged room gives back less")


func test_demolition_frees_cells_links_and_staff():
	_place(RoomData.RoomType.GENERATORE, Vector2i(0, 0))
	var lab := _place(RoomData.RoomType.LABORATORIO, Vector2i(2, 0))
	assert_false(GameState.base_graph.get_edges_for_node(lab).is_empty(), "Linked to the neighbour")
	var worker := StaffData.new()
	worker.id = 500
	worker.assigned_room_id = lab
	worker.post_room_id = lab
	GameState.staff.append(worker)
	var before: float = GameState.resources["leghe"]
	var refund := int(RoomData.BASE_COSTS[RoomData.RoomType.LABORATORIO] * RoomData.DEMOLITION_REFUND)
	var funds: int = GameState.resources["fondi"]
	assert_eq(_bm.demolish_room(lab), refund)
	assert_eq(GameState.resources["leghe"], before + refund)
	assert_eq(GameState.resources["fondi"], funds - roundi(RoomData.FUNDS_COSTS[RoomData.RoomType.LABORATORIO] * RoomData.DEMOLITION_FUNDS), "Who takes it apart is paid")
	assert_false(GameState.base_graph.nodes.has(lab))
	assert_true(GameState.base_graph.get_edges_for_node(lab).is_empty(), "Doors and cables gone")
	GameState.base_graph.rubble.clear()
	assert_eq(BaseLayout.placement_error(RoomData.RoomType.LABORATORIO, Vector2i(2, 0)), "", "Space free again, once the rubble is gone")
	assert_eq([worker.assigned_room_id, worker.post_room_id], [-1, -1], "Staff without a post")


func test_last_generator_and_hangar_during_an_attack_stay():
	var first := _place(RoomData.RoomType.GENERATORE, Vector2i(2, 0))
	var hangar := _place(RoomData.RoomType.HANGAR, Vector2i(0, 0))
	assert_eq(_bm.demolish_room(first), -1, "Last Generator")
	assert_true(GameState.base_graph.nodes.has(first))
	var second := _place(RoomData.RoomType.GENERATORE, Vector2i(4, 0))
	assert_ne(_bm.demolish_room(second), -1, "With two, one can go")
	WorldManager.start_attack([GameState.home_region])
	assert_eq(_bm.demolish_room(hangar), -1, "Not during an attack")
	GameState.attack = {}
	assert_ne(_bm.demolish_room(hangar), -1)
	assert_eq(_bm.demolish_room(999), -1, "Unknown room")


func test_full_fortress_can_rebuild_a_lost_hangar():
	var hangar := _place(RoomData.RoomType.HANGAR, Vector2i(0, 0))
	_place(RoomData.RoomType.GENERATORE, Vector2i(2, 0))
	GameState.base_graph.remove_room(hangar)
	# Il posto dell'Hangar viene occupato e la griglia si riempie: prima era un vicolo cieco
	var taken := _place(RoomData.RoomType.ALLOGGI, Vector2i(0, 1))
	for x in range(2, BaseLayout.FORTEZZA_GRID_SIZE.x, 2):
		for y in [1, 3]:
			_place(RoomData.RoomType.ALLOGGI, Vector2i(x, y))
	_place(RoomData.RoomType.ALLOGGI, Vector2i(0, 3))
	assert_eq(BaseLayout.suggest_cell(RoomData.RoomType.HANGAR), BaseLayout.NO_CELL, "No space left")
	_bm.demolish_room(taken)
	assert_eq(BaseLayout.suggest_cell(RoomData.RoomType.HANGAR), BaseLayout.NO_CELL, "Rubble in the way")
	assert_string_contains(BaseLayout.placement_error(RoomData.RoomType.HANGAR, Vector2i(0, 0)), "Macerie")
	for i in RoomData.RUBBLE_CYCLES:
		GameState.base_graph.clear_rubble()
	assert_eq(BaseLayout.suggest_cell(RoomData.RoomType.HANGAR), Vector2i(0, 0), "Space for the Hangar again")


func test_no_funds_no_demolition():
	_place(RoomData.RoomType.GENERATORE, Vector2i(0, 0))
	var bar := _place(RoomData.RoomType.BAR, Vector2i(2, 0))
	GameState.resources["fondi"] = 0
	assert_string_contains(_bm.demolish_error(bar), "💰")
	assert_eq(_bm.demolish_room(bar), -1)
