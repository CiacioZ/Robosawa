# test_hangars.gd - Hangar e lanci: un hangar per navicella, i pozzi di lancio, i ritardi, chi resta
# a terra, l'Officina che ripara un elemento per volta, le partite salvate prima (LaunchBays).
extends GutTest

const T := RoomData.RoomType
const TITANO := GameData.RobotArchetype.TITANO_SOLITARIO
const SQUADRA := GameData.RobotArchetype.SQUADRA_COMBINATA
const MODULARE := GameData.RobotArchetype.MODULARE_MAGNETICO

var _bm: BaseManager
var _sm: StaffManager
var _dm: DamageManager
var _cm: CombatManager
var _rm: ResourceManager


func before_each():
	LaunchBays.required = true
	_start(SQUADRA)


func after_each():
	LaunchBays.required = false
	LaunchArt.stop()
	UiSettings.farewells_in_headless = false


func _start(archetype: int, base: int = GameData.BaseType.GEOFRONT, pilots := 0) -> void:
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, base, archetype, false, pilots)
	GameState.resources = { "energia": 5000, "leghe": 5000, "fondi": 5000, "dati": 5000 }
	GameState.next_enemy = {}
	_bm = _add(BaseManager.new())
	_sm = _add(StaffManager.new())
	_dm = _add(DamageManager.new())
	_cm = _add(CombatManager.new())
	_rm = _add(ResourceManager.new())
	_rm.set_process(false)
	_dm.set_process(false)


func _add(node: Node) -> Node:
	add_child_autofree(node)
	return node


func _room(id: int) -> RoomData:
	return GameState.base_graph.nodes[id]


## Tre hangar in superficie, uniti da una fila di stanze, e i loro Piloti.
func _squad() -> Array:
	var ids := []
	for x in [0, 2, 4]:
		ids.append(_bm.place_room(T.HANGAR_NAVICELLA, Vector2i(x, 0)))
	_bm.place_room(T.GENERATORE, Vector2i(6, 0))
	_bm.place_room(T.ALLOGGI, Vector2i(8, 0))
	for i in 3:
		var p := _sm.recruit("PILOTA")
		p.stats = { "attacco": 5, "difesa": 5, "tecnica": 5 }
		_sm.assign_to_robot(p)
	return ids


func _pilots() -> Array:
	return ScrambleTime.compute()["pilots"]


# --- Che cosa serve ---

func test_each_robot_wants_its_own_hangars():
	assert_eq(LaunchBays.needed_rooms(RobotData.create(TITANO)), [T.HANGAR, T.HANGAR_NAVICELLA])
	assert_eq(LaunchBays.needed_rooms(RobotData.create(SQUADRA, 5)).size(), 5, "One per ship, none for the Robot")
	assert_false(T.HANGAR in LaunchBays.needed_rooms(RobotData.create(SQUADRA)))
	assert_eq(LaunchBays.needed_rooms(RobotData.create(MODULARE)), [T.HANGAR_NAVICELLA])


func test_the_starting_alloys_pay_for_the_hangars():
	for arch: int in GameData.RobotArchetype.values():
		var robot := RobotData.create(arch, 5)
		var rooms := GameState.starting_rooms(robot, GameData.EnergyType.NUCLEARE)
		for type: int in LaunchBays.needed_rooms(robot):
			assert_true(type in rooms, "%d: %s" % [arch, RoomData.RoomType.keys()[type]])


func test_only_the_titan_hangar_needs_a_technician():
	var big := RoomData.new()
	big.type = T.HANGAR
	assert_true(StaffRules.needs_staff(big.type))
	assert_false(StaffRules.needs_staff(T.HANGAR_NAVICELLA))
	assert_eq(StaffRules.worker_role(T.HANGAR_NAVICELLA), StaffData.Role.TECNICO_HANGAR, "But one can work there")
	var id := _bm.place_room(T.HANGAR_NAVICELLA, Vector2i.ZERO)
	assert_true(_sm.assign_to_room(_sm.recruit("TECNICO_HANGAR"), id) if _sm.get_max_capacity() > 0 else true)
	StaffRules.enforced = true
	assert_false(StaffData.Role.TECNICO_HANGAR in StaffRules.base_crew(RobotData.create(SQUADRA), GameData.EnergyType.NUCLEARE))
	assert_true(StaffData.Role.TECNICO_HANGAR in StaffRules.base_crew(RobotData.create(TITANO), GameData.EnergyType.NUCLEARE))
	StaffRules.enforced = false


# --- Il pozzo ---

func test_a_hangar_at_the_surface_has_no_shaft_to_dig():
	var room := _room(_bm.place_room(T.HANGAR_NAVICELLA, Vector2i.ZERO))
	assert_eq(room.shaft["cells"], [] as Array[Vector2i])
	assert_eq(room.shaft["hp"], LaunchBays.SHAFT_HP, "But the hatch is there, and can be hit")


func test_the_shaft_climbs_over_the_pad_and_is_paid_and_dug():
	var cost := BaseLayout.placement_cost(T.HANGAR_NAVICELLA, Vector2i(9, 2))
	assert_eq(cost, RoomData.BASE_COSTS[T.HANGAR_NAVICELLA] + 4 * BaseLayout.DIG_HORIZONTAL, "Two cells of room, two of shaft")
	var before: float = GameState.resources["leghe"]
	var room := _room(_bm.place_room(T.HANGAR_NAVICELLA, Vector2i(9, 2)))
	assert_eq(before - GameState.resources["leghe"], float(cost))
	assert_eq(room.shaft["cells"], [Vector2i(9, 1), Vector2i(9, 0)] as Array[Vector2i])
	assert_eq(room.shaft["length"], 2)
	assert_true(BaseLayout.is_excavated(Vector2i(9, 0)))


func test_only_corridors_cross_a_shaft():
	_bm.place_room(T.HANGAR_NAVICELLA, Vector2i(3, 2))
	assert_string_contains(BaseLayout.placement_error(T.BAR, Vector2i(3, 0)), "pozzo di lancio")
	assert_string_contains(BaseLayout.plan_line(BaseGraph.SCALA, Vector2i(3, 0), Vector2i(3, 1))["error"], "pozzo di lancio")
	assert_eq(_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(1, 1), Vector2i(6, 1)), "")
	assert_true(GameState.base_graph.is_open(Vector2i(3, 1)), "The corridor goes through")
	assert_eq(BaseLayout.placement_error(T.BAR, Vector2i(4, 0)), "", "Next to the shaft there is room")


func test_a_hangar_under_a_room_or_a_staircase_is_refused():
	_bm.place_room(T.BAR, Vector2i(3, 0))
	assert_string_contains(BaseLayout.placement_error(T.HANGAR_NAVICELLA, Vector2i(3, 1)), "Bar")
	assert_eq(BaseLayout.placement_error(T.HANGAR_NAVICELLA, Vector2i(2, 1)), "", "Only the column over the pad counts")
	_bm.build_line(BaseGraph.SCALA, Vector2i(0, 0), Vector2i(0, 1))
	assert_string_contains(BaseLayout.placement_error(T.HANGAR_NAVICELLA, Vector2i(0, 2)), "scala")
	_bm.place_room(T.HANGAR_NAVICELLA, Vector2i(6, 1))
	assert_string_contains(BaseLayout.placement_error(T.HANGAR_NAVICELLA, Vector2i(6, 2)), "Hangar Navicella")


func test_the_titan_shaft_is_as_wide_as_its_hangar():
	_start(TITANO)
	var plan := LaunchBays.plan_shaft(T.HANGAR, Vector2i(4, 1))
	assert_eq(plan["cells"], [Vector2i(4, 0), Vector2i(5, 0)] as Array[Vector2i])
	assert_eq(plan["length"], 1)


func test_in_space_and_on_the_fortress_you_leave_from_the_side():
	for base in [GameData.BaseType.STAZIONE_SPAZIALE, GameData.BaseType.FORTEZZA_ITINERANTE]:
		_start(SQUADRA, base)
		var room := _room(_bm.place_room(T.HANGAR_NAVICELLA, Vector2i(0, 2)))
		assert_eq(room.shaft["dir"], Vector2i.LEFT, "Straight out of the left side")
		assert_eq(room.shaft["length"], 0)
		var right := BaseLayout.grid_size().x - 3
		assert_eq(LaunchBays.plan_shaft(T.HANGAR_NAVICELLA, Vector2i(right, 2))["cells"], [Vector2i(right + 2, 2)] as Array[Vector2i])
	_start(SQUADRA)
	assert_eq(LaunchBays.plan_shaft(T.HANGAR_NAVICELLA, Vector2i(0, 2))["dir"], Vector2i.UP, "Underground only up")


func test_a_horizontal_tunnel_is_crossed_by_stairs():
	_start(SQUADRA, GameData.BaseType.FORTEZZA_ITINERANTE)
	_bm.place_room(T.HANGAR_NAVICELLA, Vector2i(2, 3))
	assert_eq(_bm.build_line(BaseGraph.SCALA, Vector2i(1, 2), Vector2i(1, 4)), "")
	assert_string_contains(BaseLayout.plan_line(BaseGraph.CORRIDOIO, Vector2i(0, 3), Vector2i(1, 3))["error"], "tunnel di lancio")


# --- Chi parte da dove ---

func test_every_pilot_has_a_hangar_and_a_spare_one_helps():
	var ids := _squad()
	assert_eq(LaunchBays.berths().values(), ids)
	_room(ids[1]).shaft["hp"] = 0
	assert_eq(LaunchBays.berths().values(), ids, "No other hangar: he waits for the repair")
	var spare := _bm.place_room(T.HANGAR_NAVICELLA, Vector2i(12, 0))
	assert_eq(LaunchBays.berths().values(), [ids[0], spare, ids[2]], "He takes the spare one")


func test_pilots_on_duty_wait_by_their_own_ship():
	var ids := _squad()
	Schedule.enforced = true
	for s: StaffData in GameState.staff:
		s.on_break = ShiftManager.Break.NONE
		assert_eq(ShiftManager._work_place(s), ids[GameState.robot.assigned_pilots.find(s.id)])
	Schedule.enforced = false


func test_a_damaged_shaft_delays_that_ship_only():
	var ids := _squad()
	var before: float = ScrambleTime.compute()["seconds"]
	for p: Dictionary in _pilots():
		assert_eq(p["late"], 0.0)
	_dm.damage_shaft(_room(ids[2]), LaunchBays.SHAFT_HP / 2)
	var pilots := _pilots()
	assert_eq(pilots.map(func(p): return p["late"]), [0.0, 0.0, LaunchBays.DELAY_SECONDS / 2.0])
	assert_eq(ScrambleTime.compute()["seconds"], before, "The others do not wait")


func test_when_all_are_late_the_first_one_sets_the_time():
	var ids := _squad()
	var before: float = ScrambleTime.compute()["seconds"]
	for i in 3:
		_dm.damage_shaft(_room(ids[i]), 15 + 15 * i)
	var scramble := ScrambleTime.compute()
	assert_eq(scramble["seconds"], before + 5.0)
	assert_eq(scramble["pilots"].map(func(p): return p["late"]), [0.0, 5.0, 10.0])


func test_a_collapsed_shaft_or_a_dark_hangar_grounds_the_pilot():
	var ids := _squad()
	watch_signals(_dm)
	assert_true(_dm.damage_shaft(_room(ids[0]), 1000))
	assert_signal_emitted(_dm, "shaft_collapsed")
	_room(ids[1]).powered = false
	var pilots := _pilots()
	assert_string_contains(pilots[0]["grounded"], "crollato")
	assert_string_contains(pilots[1]["grounded"], "senza corrente")
	assert_eq(pilots[2]["grounded"], "")
	var handler: ErrorHandler = _add(ErrorHandler.new())
	assert_true(handler.check_ship_hangars(pilots), "One is enough to leave")
	_room(ids[2]).is_active = false
	assert_false(handler.check_ship_hangars(_pilots()))
	assert_eq(ScrambleTime.compute()["seconds"], ScrambleTime.UNREACHABLE)


func test_a_deep_hangar_and_a_technician_change_the_time():
	var ids := _squad()
	var pilot: StaffData = GameState.staff[0]
	_sm.assign_to_room(pilot, ids[0])
	var before: float = _pilots()[0]["seconds"]
	assert_eq(before, ScrambleTime.BOARDING_SECONDS)
	_room(ids[0]).shaft["length"] = 3
	assert_eq(_pilots()[0]["seconds"], before + 3 * LaunchBays.RISE_SECONDS)
	assert_true(_sm.assign_to_room(_sm.recruit("TECNICO_HANGAR"), ids[0]))
	assert_eq(_pilots()[0]["seconds"], before + 3 * LaunchBays.RISE_SECONDS - LaunchBays.CREW_SECONDS)


func test_the_titan_waits_for_his_robot():
	_start(TITANO)
	var big := _bm.place_room(T.HANGAR, Vector2i.ZERO)
	var small := _bm.place_room(T.HANGAR_NAVICELLA, Vector2i(2, 0))
	_bm.place_room(T.ALLOGGI, Vector2i(4, 0))
	var pilot := _sm.recruit("PILOTA")
	_sm.assign_to_robot(pilot)
	assert_eq(LaunchBays.berths(), { pilot.id: small }, "He leaves from the small one")
	var before: float = ScrambleTime.compute()["seconds"]
	_dm.damage_shaft(_room(big), 30)
	assert_eq(ScrambleTime.compute()["seconds"], before + 10.0)
	assert_eq(_pilots()[0]["late"], 0.0)
	_dm.damage_shaft(_room(big), 1000)
	assert_eq(ScrambleTime.launch_hangar(), -1)
	var handler: ErrorHandler = _add(ErrorHandler.new())
	var said := [""]
	handler.error_message.connect(func(m): said[0] = m)
	assert_false(handler.check_hangar_power(GameState.base_graph))
	assert_string_contains(said[0], "crollato")


# --- In combattimento ---

func test_a_grounded_pilot_is_missing_and_the_robot_is_weaker():
	var ids := _squad()
	_dm.damage_shaft(_room(ids[1]), 1000)
	assert_true(_cm.start_combat(-1, _pilots()))
	assert_eq(_cm.navicelle.map(func(n): return n["pilot"].id), [GameState.robot.assigned_pilots[0], GameState.robot.assigned_pilots[2]])
	assert_almost_eq(_cm._survival_ratio(), 2.0 / 3.0, 0.001, "One piece of the Robot is missing")


func test_nobody_leaves_no_fight():
	var ids := _squad()
	for id: int in ids:
		_dm.damage_shaft(_room(id), 1000)
	assert_false(_cm.start_combat(-1, _pilots()))
	assert_eq(_cm.current_phase, CombatManager.CombatPhase.NONE)


func test_in_a_quick_fight_the_late_ship_joins_later():
	var ids := _squad()
	_dm.damage_shaft(_room(ids[0]), 30)
	_cm.start_combat(-1, _pilots())
	assert_eq(_cm.navicelle[0]["late"], 10.0)
	assert_false(_cm._in_field(_cm.navicelle[0]))
	_cm._volley()
	assert_true(_cm.last_volley["shots"].all(func(s): return s["nav"] != 0), "It is not there yet: it does not shoot")
	assert_true(_cm.last_volley["hits"].all(func(h): return h["nav"] != 0), "And nobody shoots at it")
	_cm.sortie_time = 10.0
	assert_true(_cm._in_field(_cm.navicelle[0]))


func test_in_the_sortie_the_late_ship_flies_in():
	var ids := _squad()
	_dm.damage_shaft(_room(ids[0]), 15)
	_cm.start_combat(-1, _pilots())
	var game := SortieGame.create(_cm.sortie_forces(), SortieGame.FIELD, 7)
	assert_eq(game.alive_ships(), [1, 2])
	assert_eq(game.lead, 1, "You lead one that is already there")
	assert_false(game.switch_ship(0), "Not yet")
	game.auto = true
	for i in 60:
		game.step(0.1)
	assert_true(game.is_flying(0))
	assert_true(game.events.any(func(e): return e[0] == "arrivo" and e[2] == 0))
	assert_true(game.switch_ship(0))


# --- Danni e riparazioni ---

func test_a_hit_reaches_the_shaft_of_the_hangar_and_the_ones_nearby():
	_bm.place_room(T.HANGAR_NAVICELLA, Vector2i(3, 2))
	var deep: RoomData = _room(0)
	var near := _bm.place_room(T.BAR, Vector2i(4, 0))
	var far := _bm.place_room(T.BAR, Vector2i(6, 1))
	_dm.apply_damage_to_room(far, 20)
	assert_eq(deep.shaft["hp"], deep.shaft["max_hp"], "Two columns away: nothing")
	_dm.apply_damage_to_room(near, 20)
	assert_eq(deep.shaft["hp"], deep.shaft["max_hp"] - int(20 * LaunchBays.NEAR_SHARE), "It passes right by it")
	_dm.apply_damage_to_room(0, 20)
	assert_eq(deep.shaft["hp"], deep.shaft["max_hp"] - int(20 * LaunchBays.NEAR_SHARE) - int(20 * LaunchBays.HIT_SHARE))


func test_a_free_maintenance_worker_clears_the_shaft():
	_bm.place_room(T.HANGAR_NAVICELLA, Vector2i(0, 0))
	var gen := _bm.place_room(T.GENERATORE, Vector2i(2, 0))
	_bm.place_room(T.ALLOGGI, Vector2i(4, 0))
	var worker := _sm.recruit("MANUTENTORE_BASE")
	_sm.assign_to_room(worker, gen)
	watch_signals(_dm)
	_dm.damage_shaft(_room(0), 20)
	_dm._tick_repairs()
	assert_gt(_room(0).shaft["hp"], _room(0).shaft["max_hp"] - 20, "A damaged one gets better at once")
	_dm.damage_shaft(_room(0), 1000)
	_dm._tick_repairs()
	assert_true(LaunchBays.is_broken(_room(0)), "A collapsed one must be cleared first")
	assert_gt(_room(0).shaft["mend"], 0)
	for i in 60:
		_dm._tick_repairs()
	assert_signal_emitted(_dm, "shaft_reopened")
	assert_eq(_room(0).shaft["hp"], _room(0).shaft["max_hp"])


func test_the_vanguard_hits_a_hatch_but_never_blocks_the_launch():
	var ids := _squad()
	assert_null(LaunchBays.vanguard(_dm, [LaunchBays.VANGUARD_CHANCE, 1.0]), "Not every time")
	var bay := LaunchBays.vanguard(_dm, [0.0, 1.0])
	assert_true(LaunchBays.is_broken(bay), "A level 1 shaft does not stand the heaviest hit")
	assert_true(bay.id in ids)
	for i in 6:
		LaunchBays.vanguard(_dm, [0.0, 1.0])
	assert_eq(_pilots().filter(func(p): return p["grounded"] == "").size(), 1, "The last one can always leave")
	_start(MODULARE)
	_bm.place_room(T.HANGAR_NAVICELLA, Vector2i(0, 0))
	_bm.place_room(T.GENERATORE, Vector2i(2, 0))
	_bm.place_room(T.ALLOGGI, Vector2i(4, 0))
	_sm.assign_to_robot(_sm.recruit("PILOTA"))
	LaunchBays.vanguard(_dm, [0.0, 1.0])
	assert_eq(_room(0).shaft["hp"], LaunchBays.SHAFT_HP / 4, "Late, but he leaves")


func test_an_attack_at_home_may_start_with_a_strike():
	_squad()
	var view := _view()
	GameState.combat_count = 5
	GameState.stats["victories"] = 5
	WorldManager.start_attack([GameState.home_region])
	var report := { "attack_started": true, "funding_cut": false, "final_missed": false, "undefended": "", "mission": "", "arrived": "" }
	for i in 30:
		view._on_world_cycle(report)
	assert_true(GameState.event_log.any(func(e): return "avanguardia" in e["text"]))
	assert_true(LaunchBays.ship_hangars().any(func(r): return r.shaft["hp"] < r.shaft["max_hp"]))
	GameState.event_log.clear()
	GameState.attack = { "targets": [GameState.regions.keys().filter(func(r): return r != GameState.home_region)[0]], "countdown": 18, "defending": "" }
	for i in 30:
		view._on_world_cycle(report)
	assert_false(GameState.event_log.any(func(e): return "avanguardia" in e["text"]), "Only when they come for the base")


# --- Livelli e potenziamenti ---

func test_the_ship_hangars_raise_the_robot_together():
	var ids := _squad()
	assert_eq(LaunchBays.robot_level(), 1.0)
	assert_eq(_room(ids[0]).get_upgrade_metal_cost(), roundi(RoomData.BASE_COSTS[T.HANGAR] / 3.0), "Three upgrades cost like one of the big one")
	assert_true(_bm.upgrade_room(ids[0]))
	assert_eq(GameState.robot.get_max_stat(LaunchBays.robot_level()), 6, "Each one lifts the limit a little")
	assert_eq(_room(ids[0]).shaft["max_hp"], LaunchBays.SHAFT_HP + LaunchBays.SHAFT_HP_PER_LEVEL)
	_bm.upgrade_room(ids[1])
	_bm.upgrade_room(ids[2])
	assert_eq(GameState.robot.get_max_stat(LaunchBays.robot_level()), 10)
	_bm.place_room(T.HANGAR_NAVICELLA, Vector2i(12, 0))
	assert_eq(LaunchBays.robot_level(), 2.0, "A spare one does not lower it")


func test_the_titan_grows_with_his_own_hangar():
	_start(TITANO)
	_bm.place_room(T.HANGAR, Vector2i.ZERO)
	var small := _bm.place_room(T.HANGAR_NAVICELLA, Vector2i(2, 0))
	assert_eq(_room(small).get_upgrade_metal_cost(), RoomData.BASE_COSTS[T.HANGAR_NAVICELLA])
	_bm.upgrade_room(small)
	assert_eq(LaunchBays.robot_level(), 1.0)
	_bm.upgrade_room(0)
	assert_eq(LaunchBays.robot_level(), 2.0)


# --- Officina: un elemento per volta ---

func test_the_elements_always_add_up_to_the_robot():
	for arch: int in GameData.RobotArchetype.values():
		var robot := RobotData.create(arch, 5)
		for hp in [robot.max_hp, 77, 12, 60, 0, robot.max_hp]:
			robot.hp = hp
			var parts := robot.elements()
			assert_eq(parts.reduce(func(a, p): return a + p["hp"], 0), hp)
			assert_eq(parts.reduce(func(a, p): return a + p["max_hp"], 0), robot.max_hp)
			assert_true(parts.all(func(p): return p["hp"] >= 0 and p["hp"] <= p["max_hp"]))
	assert_eq(RobotData.create(TITANO).elements().size(), 2)
	assert_eq(RobotData.create(MODULARE).elements().size(), 5)


func test_each_technician_repairs_one_element():
	var shop := _bm.place_room(T.OFFICINA, Vector2i(0, 0))
	_bm.place_room(T.GENERATORE, Vector2i(3, 0))
	_bm.place_room(T.ALLOGGI, Vector2i(5, 0))
	GameState.robot.hp = 60
	var techs := []
	for i in 2:
		techs.append(_sm.recruit("TECNICO_HANGAR"))
		techs[i].stats["meccanica"] = 5
		_sm.assign_to_room(techs[i], shop)
	var jobs := _rm.repair_jobs()
	assert_eq(jobs.size(), 2)
	assert_ne(jobs[0]["element"]["name"], jobs[1]["element"]["name"], "Never two on the same one")
	var both := _rm.repair_rate(shop)
	# Un solo elemento rovinato: il secondo Tecnico non ha niente da fare
	GameState.robot.elements()
	for part: Dictionary in GameState.robot.parts:
		part["hp"] = part["max_hp"]
	GameState.robot.parts[0]["hp"] = 1
	GameState.robot.hp = GameState.robot.parts.reduce(func(a, p): return a + p["hp"], 0)
	assert_eq(_rm.repair_jobs().size(), 1)
	assert_almost_eq(_rm.repair_rate(shop), both / 2.0, 0.01)


func test_the_worst_element_comes_first_and_the_leftover_goes_on():
	var robot: RobotData = GameState.robot
	robot.elements()
	robot.hp = robot.max_hp - 21
	robot.parts[0]["hp"] -= 1
	robot.parts[1]["hp"] -= 20
	assert_eq(robot.damaged_elements()[0]["name"], "Navicella 2")
	var shop := _bm.place_room(T.OFFICINA, Vector2i(0, 0))
	_bm.place_room(T.GENERATORE, Vector2i(3, 0))
	_room(shop).level = 5
	for i in 60:
		_rm._repair_robot()
	assert_eq(robot.hp, robot.max_hp)
	assert_true(robot.damaged_elements().is_empty())


# --- Salvataggi ---

func _save_and_load(edit := Callable()) -> void:
	var sm: SaveManager = _add(SaveManager.new())
	var path := "user://test_hangars.json"
	assert_eq(sm.save_game(path), OK)
	if edit.is_valid():
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		edit.call(data)
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(data))
		file.close()
	assert_eq(sm.load_game(path), OK)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _forget_shafts(data: Dictionary) -> void:
	for room: Dictionary in data["base_graph"]["nodes"].values():
		room.erase("shaft")
	data["robot"].erase("parts")


func test_shafts_and_elements_are_saved():
	var id := _bm.place_room(T.HANGAR_NAVICELLA, Vector2i(3, 2))
	_dm.damage_shaft(_room(id), 23)
	GameState.robot.hp = 61
	GameState.robot.elements()
	var shaft := _room(id).shaft.duplicate(true)
	var parts := GameState.robot.parts.duplicate(true)
	_save_and_load()
	assert_eq(_room(id).shaft, shaft)
	assert_eq(GameState.robot.elements(), parts)


func test_a_new_game_without_hangars_gets_none_for_free():
	_bm.place_room(T.HANGAR_NAVICELLA, Vector2i(3, 0))
	_save_and_load()
	assert_eq(LaunchBays.ship_hangars().size(), 1, "The player builds the others")


func _old_base(archetype: int, base: int = GameData.BaseType.GEOFRONT) -> void:
	_start(archetype, base)
	Wiring.required = true
	LaunchBays.required = false
	_bm.place_room(T.HANGAR, Vector2i(0, 0))
	_bm.build_line(BaseGraph.SCALA, Vector2i(2, 0), Vector2i(2, 2))
	_bm.place_room(T.GENERATORE, Vector2i(3, 0))
	_bm.place_room(T.LABORATORIO, Vector2i(5, 0))
	_bm.place_room(T.FONDERIA, Vector2i(3, 1))
	_bm.place_room(T.ALLOGGI, Vector2i(3, 2))
	_room(0).level = 3
	for id: int in GameState.base_graph.nodes:
		Wiring.plug_in(id)
	for i in GameState.robot.get_required_pilots():
		_sm.assign_to_robot(_sm.recruit("PILOTA"))
	LaunchBays.required = true


func test_old_games_get_the_missing_hangars_for_free():
	for base in [GameData.BaseType.GEOFRONT, GameData.BaseType.FORTEZZA_ITINERANTE, GameData.BaseType.STAZIONE_SPAZIALE]:
		for arch: int in GameData.RobotArchetype.values():
			_old_base(arch, base)
			var metal: float = GameState.resources["leghe"]
			var rooms := GameState.base_graph.nodes.size()
			_save_and_load(_forget_shafts)
			var added := { TITANO: 1, SQUADRA: 2, MODULARE: 0 }
			var what := "%s, %d" % [GameData.RobotArchetype.keys()[arch], base]
			assert_eq(GameState.base_graph.nodes.size() - rooms, added[arch], what)
			assert_eq(float(GameState.resources["leghe"]), metal, "Free")
			assert_eq(LaunchBays.robot_level(), 3.0, "The Robot can grow as much as before")
			for p: Dictionary in _pilots():
				assert_eq(p["grounded"], "", what)
				assert_ne(p["seconds"], ScrambleTime.UNREACHABLE, "He can get there")
			for room: RoomData in GameState.base_graph.nodes.values():
				if LaunchBays.is_hangar(room):
					assert_false(room.shaft.is_empty())
					assert_true(room.id in GameState.base_graph.get_energy_network(), "%s: wired" % what)
			assert_eq(GameState.event_log.any(func(e): return "pozzo di lancio" in e["text"]), added[arch] > 0)
			Wiring.required = false


func test_an_old_hangar_under_other_rooms_keeps_working():
	_start(MODULARE)
	LaunchBays.required = false
	_bm.place_room(T.HANGAR, Vector2i(0, 1))
	_bm.build_room(T.BAR, Vector2i(0, 0))
	LaunchBays.required = true
	_save_and_load(_forget_shafts)
	var room: RoomData = _room(0)
	assert_eq(room.shaft["cells"], [] as Array[Vector2i], "The shaft runs behind the room above")
	assert_eq(room.shaft["length"], 1)
	assert_eq(LaunchBays.hangar_error(room), "")


# --- La vista ---

func _view() -> Control:
	var view: Control = load("res://scenes/base_view.tscn").instantiate()
	add_child_autofree(view)
	view.resource_manager.set_process(false)
	view.damage_manager.set_process(false)
	return view


func test_the_build_panel_offers_only_the_hangars_you_need():
	var view := _view()
	assert_false(view.get_node("%BuildPanel/Grid/BuildHangar").visible, "The Squad has no use for the big one")
	assert_true(view.get_node("%BuildPanel/Grid/BuildShipHangar").visible)
	_start(TITANO)
	assert_true(_view().get_node("%BuildPanel/Grid/BuildHangar").visible)


func test_the_room_box_says_who_leaves_from_here():
	var ids := _squad()
	var view := _view()
	view._on_room_selected(ids[1])
	assert_string_contains(view.info_label.text, "Navicella di %s" % GameState.staff[1].name)
	_dm.damage_shaft(_room(ids[1]), 30)
	view._refresh_ui()
	assert_string_contains(view.info_label.text, "10 s di ritardo")
	view.damage_manager.damage_shaft(_room(ids[1]), 1000)
	view._refresh_ui()
	assert_string_contains(view.info_label.text, "CROLLATO")
	assert_true("pozzo" in view._room_signs(ids[1]))
	assert_true(GameState.event_log.any(func(e): return GameState.staff[1].name in e["text"]))
	assert_string_contains(view.robot_panel.pilots_label.text, "resta a terra")


func test_leaving_without_everybody_asks_first():
	var ids := _squad()
	var view := _view()
	WorldManager.start_attack([GameState.home_region])
	view.damage_manager.damage_shaft(_room(ids[0]), 1000)
	view._on_launch()
	assert_null(view._combat_view)
	assert_true(view.trauma_confirm.visible)
	assert_string_contains(view.trauma_confirm.dialog_text, "2 navicelle su 3")
	view.trauma_confirm.hide()
	view._on_trauma_launch_confirmed()
	assert_not_null(view._combat_view)
	assert_eq(view.combat_manager.navicelle.size(), 2)


func test_the_launch_is_shown_and_can_be_skipped():
	_squad()
	var view := _view()
	UiSettings.farewells_in_headless = true
	WorldManager.start_attack([GameState.home_region])
	view._on_launch()
	assert_true(view._launching)
	assert_null(view._combat_view, "First the ships leave the base")
	assert_eq(LaunchArt.launch["late"].size(), 3)
	assert_true(LaunchArt.is_aboard(GameState.staff[0].id))
	assert_between(LaunchArt.seconds(GameState.base_graph), 1.0, 5.0)
	view._on_launch()
	assert_null(view._combat_view, "A second click changes nothing")
	await wait_seconds(0.3)
	view._launch_skipped.emit()
	await wait_physics_frames(2)
	assert_false(view._launching)
	assert_not_null(view._combat_view)
	assert_true(LaunchArt.launch.is_empty())
	assert_false(view.time_paused)


func test_every_robot_and_every_exit_can_be_drawn():
	for base in [GameData.BaseType.GEOFRONT, GameData.BaseType.STAZIONE_SPAZIALE, GameData.BaseType.FORTEZZA_ITINERANTE]:
		for arch: int in GameData.RobotArchetype.values():
			_start(arch, base)
			if arch == TITANO:
				_bm.place_room(T.HANGAR, Vector2i(0, 0))
			var bay := _bm.place_room(T.HANGAR_NAVICELLA, Vector2i(3, 2))
			_dm.damage_shaft(_room(bay), 45)
			_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(2, 1), Vector2i(5, 1))
			var view := _view()
			var bays := {}
			for id: int in GameState.base_graph.nodes:
				bays[id] = 0.0
			view.section_view.play_launch(bays)
			await wait_seconds(0.4)
			assert_gt(LaunchArt.seconds(GameState.base_graph), 1.0)
			LaunchArt.stop()
			view.free()


func test_the_tutorial_asks_for_the_right_hangars():
	for arch: int in GameData.RobotArchetype.values():
		_start(arch)
		GameState.tutorial_completed = false
		var tm: TutorialManager = _add(TutorialManager.new())
		tm.set_staff_manager(_sm)
		_bm.place_room(T.GENERATORE, Vector2i(5, 0))
		_bm.place_room(T.LABORATORIO, Vector2i(5, 1))
		_bm.place_room(T.FONDERIA, Vector2i(5, 2))
		tm.start()
		assert_eq(tm.current_step, TutorialManager.TutorialStep.BUILD_HANGARS)
		assert_eq(tm.get_missing_hangars(), LaunchBays.needed_rooms(GameState.robot))
		if arch == SQUADRA:
			assert_string_contains(tm.get_current_instruction(), "3 Hangar Navicella")
		assert_string_contains(tm.get_explanation(), "pozzo di lancio")
		var x := 0
		for type: int in tm.get_missing_hangars():
			_bm.build_room(type, Vector2i(x, 0))
			x += 2
		assert_ne(tm.current_step, TutorialManager.TutorialStep.BUILD_HANGARS)
