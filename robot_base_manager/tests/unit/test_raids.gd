# test_raids.gd - Unit test delle incursioni e delle difese dei corridoi (2026-12-28)
# Porte blindate e torrette (dove si mettono, cosa fermano), quando arriva una trivella, da dove
# entra, la strada, sabotaggio e furto, Addetti Sicurezza, salvataggi.
extends GutTest

const GEN := RoomData.RoomType.GENERATORE
const LAB := RoomData.RoomType.LABORATORIO
const FON := RoomData.RoomType.FONDERIA
const BAR := RoomData.RoomType.BAR

var _bm: BaseManager
var _dm: DamageManager
var _rm: RaidManager
var _shots := []


func before_each():
	seed(7)
	GameState.start_new_game("Test", GameData.EnergyType.XENOBIOLOGIA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_dm = DamageManager.new()
	add_child_autofree(_dm)
	_dm.set_process(false)
	_rm = RaidManager.new()
	add_child_autofree(_rm)
	_rm.set_process(false)
	_rm.setup(_dm, null)
	_shots = []
	_rm.fired.connect(func(who, _a, _b): _shots.append(who))


func _graph() -> BaseGraph:
	return GameState.base_graph


func _room(type: RoomData.RoomType, cell: Vector2i) -> int:
	var id := _bm.place_room(type, cell)
	assert_ne(id, -1, "Room placed")
	return id


func _corridor(from: Vector2i, to: Vector2i) -> void:
	assert_eq(_bm.build_line(BaseGraph.CORRIDOIO, from, to), "")


func _guard(room_id: int, id := 90, stat := 6) -> StaffData:
	var s := StaffData.new()
	s.id = id
	s.name = "Guardia %d" % id
	s.role = StaffData.Role.ADDETTO_SICUREZZA
	s.stats = { "vigilanza": stat, "reattivita": stat, "resistenza": stat }
	s.assigned_room_id = room_id
	s.post_room_id = room_id
	GameState.staff.append(s)
	return s


## Laboratorio a sinistra, corridoio lungo che finisce nella roccia a destra.
func _long_base() -> int:
	var lab := _room(LAB, Vector2i(0, 0))
	_corridor(Vector2i(RoomData.width_of(LAB), 0), Vector2i(12, 0))
	return lab


## Fa entrare subito una squadra decisa dal test.
func _raid(target: int, goal: String, kinds: Array) -> Dictionary:
	assert_true(_rm.start(1, goal, target))
	GameState.raid["queue"] = kinds.duplicate()
	GameState.raid["left"] = 0.05
	_rm.step(0.1)
	return GameState.raid


func _run(seconds: float) -> void:
	for i in int(seconds / RaidManager.STEP):
		if not RaidManager.is_active():
			return
		_rm.step(RaidManager.STEP)


# --- Porte blindate e torrette ---

func test_defenses_need_a_corridor():
	_long_base()
	_bm.build_line(BaseGraph.SCALA, Vector2i(6, 0), Vector2i(6, 1))
	assert_ne(_bm.build_defense(Defenses.DOOR, Vector2i(0, 0)), "", "Not in a room")
	assert_ne(_bm.build_defense(Defenses.DOOR, Vector2i(6, 0)), "", "Not on the stairs")
	assert_ne(_bm.build_defense(Defenses.TURRET, Vector2i(5, 3)), "", "Not in the rock")
	var before: Dictionary = GameState.resources.duplicate()
	assert_eq(_bm.build_defense(Defenses.TURRET, Vector2i(5, 0)), "")
	assert_eq(before["leghe"] - GameState.resources["leghe"], Defenses.COST[Defenses.TURRET])
	assert_eq(before["dati"] - GameState.resources["dati"], Defenses.DATA_COST[Defenses.TURRET])
	assert_ne(_bm.build_defense(Defenses.DOOR, Vector2i(5, 0)), "", "One per cell")


func test_removing_takes_the_defense_first():
	_long_base()
	_bm.build_defense(Defenses.DOOR, Vector2i(5, 0))
	assert_eq(_bm.remove_line(Vector2i(5, 0), Vector2i(5, 0)), int(Defenses.COST[Defenses.DOOR] * Defenses.REFUND))
	assert_true(_graph().is_open(Vector2i(5, 0)), "The corridor stays")
	_bm.remove_line(Vector2i(5, 0), Vector2i(5, 0))
	assert_false(_graph().passages.has(Vector2i(5, 0)))


func test_a_blast_door_stops_the_damage():
	var a := _room(LAB, Vector2i(0, 0))
	var x := RoomData.width_of(LAB)
	_corridor(Vector2i(x, 0), Vector2i(x, 0))
	var b := _room(BAR, Vector2i(x + 1, 0))
	_dm.apply_damage_to_room(a, 40, "prova")
	assert_lt(_graph().nodes[b].hp, 100, "Without a door the blow goes on")
	_graph().nodes[a].hp = 100
	_graph().nodes[b].hp = 100
	assert_eq(_bm.build_defense(Defenses.DOOR, Vector2i(x, 0)), "")
	_dm.apply_damage_to_room(a, 40, "prova")
	assert_eq(_graph().nodes[b].hp, 100, "The door takes it")
	assert_lt(_graph().defenses[Vector2i(x, 0)]["hp"], Defenses.HP[Defenses.DOOR])
	assert_eq(_graph().spread_factor(a, b), 0.0, "Water and pests stop too")
	assert_true(b in _graph().get_neighbors(a, "corridoio"), "People still pass")
	_dm.damage_defense(Vector2i(x, 0), 1000)
	assert_gt(_graph().spread_factor(a, b), 0.0, "A broken door stops nothing")


func test_maintainers_mend_defenses():
	_long_base()
	_bm.build_defense(Defenses.DOOR, Vector2i(5, 0))
	_dm.damage_defense(Vector2i(5, 0), 1000)
	assert_false(_graph().is_sealed(Vector2i(5, 0)))
	_dm._repair_network(30)
	assert_true(_graph().is_sealed(Vector2i(5, 0)), "It works again at once, like a wire")


# --- Da dove e per dove ---

func test_they_enter_where_the_network_touches_the_rock():
	var lab := _long_base()
	var gates := RaidManager.entry_points(RaidMap.new(_graph()))
	assert_eq(gates.map(func(g): return g["cell"]), [Vector2i(12, 0)])
	assert_eq(gates[0]["side"], Vector2i.RIGHT)
	assert_true(_rm.start(1, "furto", lab))
	assert_eq(GameState.raid["entry"], Vector2i(12, 0))
	var way := _rm.route()
	assert_eq(way[0], Vector2i(12, 0))
	assert_eq(way[-1], Vector2i(RoomData.width_of(LAB) - 1, 0))


func test_without_a_network_they_break_a_room_wall():
	var gen := _room(GEN, Vector2i(0, 0))
	_room(BAR, Vector2i(2, 0))
	assert_true(_rm.start(1, "sabotaggio", gen))
	assert_eq(RaidMap.new(_graph()).room_at(GameState.raid["entry"]), 1, "Not from the target itself")


func test_they_go_round_a_door_if_the_way_is_short():
	var lab := _long_base()
	# Un giro: giù per la scala in 10, lungo il piano 1, su per la scala in 5
	for x: int in [5, 10]:
		_bm.build_line(BaseGraph.SCALA, Vector2i(x, 0), Vector2i(x, 1))
	_corridor(Vector2i(6, 1), Vector2i(9, 1))
	_rm.start(1, "furto", lab)
	GameState.raid["entry"] = Vector2i(12, 0)   # il giro ha altri due ingressi possibili: qui conta la strada
	assert_false(_rm.route().any(func(c): return c.y == 1), "Straight on")
	_bm.build_defense(Defenses.DOOR, Vector2i(7, 0))
	assert_true(_rm.route().any(func(c): return c.y == 1), "Around the door")
	_bm.build_defense(Defenses.DOOR, Vector2i(7, 1))
	assert_false(_rm.route().any(func(c): return c.y == 1), "Two doors: straight on again")


func test_when_they_come():
	_long_base()
	watch_signals(_rm)
	GameState.attack_timer = RaidManager.START_AT
	for i in RaidManager.FIRST_AFTER - 1:
		_rm.on_cycle(false)
		assert_false(RaidManager.is_active())
	_rm.on_cycle(true)
	assert_false(RaidManager.is_active(), "Not during a fight")
	_rm.on_cycle(false)
	assert_true(RaidManager.coming())
	assert_signal_emitted(_rm, "announced")
	assert_between(GameState.raid_in, 2, 3)
	_run(RaidManager.WARNING - 1.0)
	assert_true(RaidManager.coming())
	_run(1.5)
	assert_true(RaidManager.inside())


func test_squads_grow():
	var early := 0.0
	var late := 0.0
	for i in 40:
		for k in RaidManager.squad(1):
			assert_ne(k, "ariete")
			early += RaidManager.KINDS[k]["points"]
		for k in RaidManager.squad(16):
			late += RaidManager.KINDS[k]["points"]
	assert_gt(late, early * 1.8)


# --- Che cosa fanno ---

func test_sabotage_and_flight():
	var gen := _room(GEN, Vector2i(0, 0))
	_corridor(Vector2i(2, 0), Vector2i(8, 0))
	watch_signals(_rm)
	_raid(gen, "sabotaggio", ["incursore"])
	_run(20.0)
	assert_true(_graph().nodes[gen].invaded, "They are in")
	assert_eq(_graph().nodes[gen].hp, 100, "Not done yet")
	_run(RaidManager.JOB_TIME)
	assert_eq(_graph().nodes[gen].hp, 100 - RaidManager.SABOTAGE - RaidManager.SABOTAGE_PER_LEVEL)
	assert_eq(_graph().nodes[gen].last_cause, "sabotaggio alieno")
	_run(40.0)
	assert_signal_emitted(_rm, "finished")
	var report: Dictionary = get_signal_parameters(_rm, "finished")[0]
	assert_eq([report["killed"], report["escaped"], report["done"]], [0, 1, true])
	assert_false(_graph().nodes[gen].invaded)
	assert_false(RaidManager.is_active())


func test_sabotage_never_destroys_the_room():
	var gen := _room(GEN, Vector2i(0, 0))
	_corridor(Vector2i(2, 0), Vector2i(4, 0))
	_graph().nodes[gen].hp = 12
	_raid(gen, "sabotaggio", ["incursore"])
	_run(80.0)
	assert_true(_graph().nodes.has(gen))
	assert_eq(_graph().nodes[gen].hp, 5)


func test_thieves_go_for_the_spare_parts_first():
	var lab := _long_base()
	var store := _room(RoomData.RoomType.MAGAZZINO, Vector2i(13, 0))
	_rm._map = RaidMap.new(_graph())
	for i in 10:
		assert_eq(_rm._plan("furto", -1)["target"], lab, "Empty shelves are no use to them")
	GameState.parts["count"] = 3
	for i in 10:
		var plan := _rm._plan("furto", -1)
		assert_eq([plan["target"], plan["res"]], [store, RaidManager.PARTS])
	var raid := _raid(store, "furto", ["incursore", "incursore"])
	while not raid["done"]:
		_rm.step(0.1)
	assert_eq([raid["stolen"], SpareParts.stock()], [2, 1], "Half of them")
	for unit: Dictionary in raid["units"].duplicate():
		_rm.hurt_unit(unit, 999)
	assert_eq(SpareParts.stock(), 3, "Nobody got out: all back on the shelves")


func test_thieves_lose_the_loot_if_they_fall():
	var fon := _room(FON, Vector2i(0, 0))
	_corridor(Vector2i(RoomData.width_of(FON), 0), Vector2i(12, 0))
	var before: int = GameState.resources["leghe"]
	var raid := _raid(fon, "furto", ["incursore", "incursore"])
	while not raid["done"]:
		_rm.step(0.1)
	var stolen: int = raid["stolen"]
	assert_gt(stolen, 0)
	assert_eq(GameState.resources["leghe"], before - stolen)
	_rm.hurt_unit(raid["units"][0], 999)
	assert_eq(GameState.resources["leghe"], before - raid["stolen"] + RaidManager.KILL_METAL)
	assert_between(raid["stolen"], stolen / 2 - 1, stolen / 2 + 1)
	_run(60.0)
	assert_false(RaidManager.is_active())
	assert_eq(GameState.resources["leghe"], before - stolen / 2 + RaidManager.KILL_METAL)


func test_bystanders_are_hurt_but_hide():
	var gen := _room(GEN, Vector2i(0, 0))
	_corridor(Vector2i(2, 0), Vector2i(4, 0))
	var worker := _guard(gen, 91)
	worker.role = StaffData.Role.MANUTENTORE_BASE
	_raid(gen, "sabotaggio", ["incursore"])
	_run(10.0)
	assert_true(_graph().nodes[gen].invaded)
	_rm.on_cycle(false)
	assert_eq([worker.salute, worker.stress], [100 - RaidManager.HARM, RaidManager.FRIGHT])
	for i in 40:
		_rm.on_cycle(false)
	assert_eq(worker.salute, RaidManager.HIDE_AT)


func test_no_works_while_they_are_inside():
	var lab := _long_base()
	_raid(lab, "furto", ["ragno"])
	assert_eq(_bm.build_defense(Defenses.DOOR, Vector2i(5, 0)), RaidManager.NO_WORKS)
	assert_eq(_bm.remove_line(Vector2i(5, 0), Vector2i(5, 0)), -1)
	assert_eq(_bm.demolish_room(lab), -1)
	assert_ne(_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(13, 0), Vector2i(13, 0)), "")


# --- Chi li ferma ---

func test_doors_hold_them_and_turrets_shoot():
	var lab := _long_base()
	_bm.build_defense(Defenses.DOOR, Vector2i(6, 0))
	_raid(lab, "furto", ["incursore"])
	_run(20.0)
	assert_eq(GameState.raid["units"][0]["cell"], Vector2i(7, 0), "Stuck behind the door")
	assert_lt(_graph().defenses[Vector2i(6, 0)]["hp"], Defenses.HP[Defenses.DOOR])
	assert_true(_graph().is_sealed(Vector2i(6, 0)))
	RaidManager.call_off()
	# Una torretta dall'altra parte della porta spara dalle feritoie
	_graph().nodes[lab].powered = true
	_bm.build_defense(Defenses.TURRET, Vector2i(5, 0))
	_raid(lab, "furto", ["incursore"])
	_run(30.0)
	assert_has(_shots, "torretta")
	assert_false(RaidManager.is_active(), "One raider does not get past a door and a turret")


func test_a_turret_in_the_dark_is_silent():
	var lab := _long_base()
	_bm.build_defense(Defenses.TURRET, Vector2i(5, 0))
	_graph().nodes[lab].powered = false
	_raid(lab, "furto", ["ragno"])
	_run(10.0)
	assert_does_not_have(_shots, "torretta")


func test_guards_run_and_fight():
	var lab := _long_base()
	var bar := _room(BAR, Vector2i(3 - RoomData.width_of(BAR), 1))
	_bm.build_line(BaseGraph.SCALA, Vector2i(3, 0), Vector2i(3, 1))
	var guard := _guard(bar)
	var raid := _raid(lab, "furto", ["incursore"])
	_run(1.0)
	assert_has(raid["guards"], guard.id)
	_run(25.0)
	assert_has(_shots, "guardia")
	assert_eq(raid["killed"], 1)
	assert_lt(guard.salute, 100, "They shoot back")
	_run(30.0)
	assert_false(RaidManager.is_active(), "Back home")
	assert_gt(guard.stanchezza, 0)
	assert_eq(guard.assigned_room_id, bar)


func test_guards_shoot_from_behind_a_door():
	var lab := _long_base()
	_bm.build_defense(Defenses.DOOR, Vector2i(6, 0))
	var guard := _guard(lab)
	_raid(lab, "furto", ["incursore"])
	_run(22.0)
	assert_has(_shots, "guardia")
	assert_does_not_have(_shots, "alieno", "He cannot shoot back through the door")
	assert_eq(guard.salute, 100)
	assert_false(RaidManager.inside())


func test_a_wounded_guard_goes_back():
	var lab := _long_base()
	var guard := _guard(lab, 90, 1)
	guard.salute = 45
	watch_signals(_rm)
	_raid(lab, "furto", ["incursore", "incursore", "incursore"])
	_run(25.0)
	assert_signal_emitted(_rm, "guard_down")
	assert_between(guard.salute, 1, RaidManager.GUARD_RETREAT)
	assert_eq(GameState.raid["guards"][guard.id]["state"], "torna")


func test_focus_changes_the_prey():
	var lab := _long_base()
	_guard(lab)
	var raid := _raid(lab, "furto", ["ragno", "incursore"])
	_run(3.0)
	raid["focus"] = 2
	_rm._fields.erase("caccia")
	assert_eq(_rm._map.path(raid["units"][1]["cell"], _rm._field("caccia")), [] as Array[Vector2i], "The field leads to the chosen one")


func test_a_raid_survives_a_save():
	var lab := _long_base()
	_bm.build_defense(Defenses.DOOR, Vector2i(6, 0))
	_guard(lab)
	_raid(lab, "furto", ["ragno", "incursore"])
	_run(3.0)
	var saver := SaveManager.new()
	add_child_autofree(saver)
	var before: Dictionary = GameState.raid.duplicate(true)
	var data: Dictionary = JSON.parse_string(JSON.stringify(saver.serialize_state()))
	GameState.raid = {}
	assert_true(saver.deserialize_state(data))
	assert_eq(var_to_str(GameState.raid), var_to_str(before))
	assert_true(GameState.base_graph.is_sealed(Vector2i(6, 0)))
	_run(120.0)
	assert_false(RaidManager.is_active(), "And goes on to the end")


func test_old_shafts_can_be_walked():
	var gen := _room(GEN, Vector2i(0, 0))
	var bar := _room(BAR, Vector2i(5, 2))
	var cells: Array[Vector2i] = [Vector2i(3, 1)]
	_graph().add_edge(gen, bar, "corridoio", BaseGraph.SCALA, 2, cells, 3)
	var map := RaidMap.new(_graph())
	assert_gt(map.path(Vector2i(0, 0), map.field([Vector2i(5, 2)])).size(), 2)
