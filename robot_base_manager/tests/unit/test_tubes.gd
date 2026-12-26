# test_tubes.gd - Unit test dei Tubi Pneumatici (GDD §2.3: "viaggio istantaneo")
# Un tubo unisce due stanze qualsiasi, porta solo persone (niente corrente), una alla
# volta, e ogni stanza ha una sola bocca. Accorcia lo Scramble Time.
# Si sbloccano con la tecnologia Tubi pneumatici (ramo Infrastruttura, grado 2).
extends GutTest

var _bm: BaseManager
var _sm: StaffManager


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_sm = StaffManager.new()
	add_child_autofree(_sm)
	ResearchManager.apply_unlock(BaseLayout.TUBE_TECH)


## Hangar a sinistra, poi una fila di stanze affiancate sul piano 0: l'ultima sono gli Alloggi.
func _row() -> Array[int]:
	var ids: Array[int] = []
	var x := 0
	for t in [RoomData.RoomType.HANGAR, RoomData.RoomType.LABORATORIO, RoomData.RoomType.OFFICINA,
			RoomData.RoomType.ALLOGGI]:
		ids.append(_bm.build_room(t, Vector2i(x, 0)))
		x += RoomData.width_of(t)
	return ids


func _pilot(room_id: int) -> StaffData:
	var p := _sm.recruit("PILOTA")
	_sm.assign_to_robot(p)
	_sm.assign_to_room(p, room_id)
	return p


func _tubes() -> Array:
	return GameState.base_graph.edges.filter(func(e): return e["kind"] == BaseGraph.TUBO)


func test_tube_links_any_two_rooms_without_cable_or_digging():
	var ids := _row()
	var far := _bm.build_room(RoomData.RoomType.BAR, Vector2i(12, 5))
	var dug := GameState.base_graph.excavated.size()
	var plan := BaseLayout.plan_passage(ids[0], far, BaseGraph.TUBO)
	assert_eq(plan["error"], "")
	# Hangar: colonne 0-1, piani 0-2; Bar: colonna 12, piano 5 → 10 colonne + 3 piani
	assert_eq(plan["links"][0]["length"], 13)
	assert_eq(plan["cost"], BaseLayout.TUBE_BASE_COST + BaseLayout.TUBE_CELL_COST * 13)
	var before: int = GameState.resources["leghe"]
	assert_eq(_bm.build_passage(ids[0], far, BaseGraph.TUBO), "")
	assert_eq(GameState.resources["leghe"], before - plan["cost"])
	assert_eq(_tubes().size(), 1)
	assert_eq(_tubes()[0]["type"], "corridoio", "People travel through it")
	assert_false(far in GameState.base_graph.get_neighbors(ids[0], "cavo_energia"), "No power through a tube")
	assert_eq(GameState.base_graph.excavated.size(), dug, "It runs in the rock: nothing to dig")
	assert_true(BaseLayout.passage_cells().is_empty(), "It takes no cells")


func test_tubes_need_their_technology():
	var ids := _row()
	GameState.techs.erase(BaseLayout.TUBE_TECH)
	assert_string_contains(_bm.build_passage(ids[0], ids[3], BaseGraph.TUBO), "tecnologia Tubi pneumatici")
	assert_true(_tubes().is_empty())
	var tech: Dictionary = TechData.TECHS[BaseLayout.TUBE_TECH]
	assert_eq(tech["branch"], TechData.Branch.INFRASTRUTTURA)
	assert_eq(tech["tier"], 2)
	assert_eq(tech["requires"], ["cavi_schermati"], "Same step as the elevators")


func test_one_mouth_per_room():
	var ids := _row()
	assert_eq(_bm.build_passage(ids[0], ids[3], BaseGraph.TUBO), "")
	assert_true(BaseLayout.has_tube(ids[0]))
	assert_false(BaseLayout.has_tube(ids[1]))
	assert_string_contains(_bm.build_passage(ids[0], ids[2], BaseGraph.TUBO), "una sola bocca")
	assert_string_contains(_bm.build_passage(ids[1], ids[3], BaseGraph.TUBO), "una sola bocca")
	assert_eq(_bm.build_passage(ids[1], ids[2], BaseGraph.TUBO), "", "Adjacent rooms can have one too")
	assert_eq(_tubes().size(), 2)


func test_tube_needs_alloys():
	var ids := _row()
	GameState.resources["leghe"] = BaseLayout.TUBE_BASE_COST - 1
	assert_string_contains(_bm.build_passage(ids[0], ids[3], BaseGraph.TUBO), "Servono")
	assert_true(_tubes().is_empty())


func test_tube_shortens_the_scramble():
	var ids := _row()
	_pilot(ids[3])
	var on_foot: float = ScrambleTime.compute()["seconds"]
	# A piedi: Alloggi→Officina 5 s, Officina→Laboratorio 6 s, Laboratorio→Hangar 5 s, cabina 10 s
	assert_eq(on_foot, 26.0)
	_bm.build_passage(ids[0], ids[3], BaseGraph.TUBO)
	assert_eq(ScrambleTime.compute()["seconds"], ScrambleTime.TUBE_SECONDS + ScrambleTime.BOARDING_SECONDS)


func test_tube_carries_one_person_at_a_time():
	var ids := _row()
	_bm.build_passage(ids[0], ids[3], BaseGraph.TUBO)
	_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i(12, 5))   # posti letto per il terzo Pilota
	for i in 3:
		_pilot(ids[3])
	var scramble := ScrambleTime.compute()
	var times: Array = scramble["pilots"].map(func(p): return p["seconds"])
	assert_eq(times, [11.0, 15.0, 19.0], "Each one waits for the capsule to come back")
	assert_eq(scramble["seconds"], 19.0, "The last one aboard counts")


func test_damaged_tube_is_slower_and_broken_tube_is_gone():
	var ids := _row()
	_pilot(ids[3])
	_bm.build_passage(ids[0], ids[3], BaseGraph.TUBO)
	var tube: Dictionary = _tubes()[0]
	tube["hp"] -= 1
	assert_eq(ScrambleTime.compute()["seconds"], 11.0 + ScrambleTime.OBSTACLE_SECONDS)
	GameState.base_graph.erase_edge(tube)
	assert_eq(ScrambleTime.compute()["seconds"], 26.0, "Back on foot")
	assert_false(BaseLayout.has_tube(ids[0]), "The mouth is free again")


func test_restoring_links_adds_no_cable_along_a_tube():
	var ids := _row()
	var far := _bm.build_room(RoomData.RoomType.BAR, Vector2i(12, 5))
	_bm.build_passage(ids[0], far, BaseGraph.TUBO)
	assert_eq(_bm.missing_links(far), { "corridors": 0, "cables": 0 })
	assert_eq(_bm.restore_links(far), 0)
	assert_false(ids[0] in GameState.base_graph.get_neighbors(far, "cavo_energia"))


func test_parasites_and_water_do_not_use_tubes():
	var ids := _row()
	var far := _bm.build_room(RoomData.RoomType.BAR, Vector2i(12, 5))
	_bm.build_passage(ids[0], far, BaseGraph.TUBO)
	assert_true(far in GameState.base_graph.get_neighbors(ids[0], "corridoio"))
	assert_false(far in GameState.base_graph.get_neighbors(ids[0], "corridoio", BaseGraph.TUBO))
	assert_true(ids[1] in GameState.base_graph.get_neighbors(ids[0], "corridoio", BaseGraph.TUBO), "Doors still count")


func test_tube_survives_save_and_load():
	var ids := _row()
	_bm.build_passage(ids[0], ids[3], BaseGraph.TUBO)
	var sm := SaveManager.new()
	add_child_autofree(sm)
	var path := "user://test_tube_save.json"
	assert_eq(sm.save_game(path), OK)
	GameState.start_new_game("Altro", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	assert_eq(sm.load_game(path), OK)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	assert_eq(_tubes().size(), 1)
	assert_true(BaseLayout.has_tube(ids[3]))
