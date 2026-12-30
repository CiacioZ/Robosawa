# test_siege.gd - Atto III: le incursioni alla macchina, l'assedio e i soldati (2026-12-30)
extends GutTest

const T := RoomData.RoomType

var _bm: BaseManager
var _dm: DamageManager
var _rm: RaidManager


func before_each():
	seed(33)
	_start()


func after_each():
	GameState.raid = {}


func _start(rival := "arrested"):
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 5000, "leghe": 5000, "fondi": 5000, "dati": 5000 }
	GameState.story["act"] = 3
	GameState.story["rival"] = rival
	GameState.story["countdown"] = 7
	GameState.attack_timer = WorldManager.ATTACK_INTERVAL
	_bm = add_child_autofree(BaseManager.new())
	_dm = add_child_autofree(DamageManager.new())
	_dm.set_process(false)
	_rm = add_child_autofree(RaidManager.new())
	_rm.set_process(false)
	_rm.setup(_dm, null)


func _room(type: int, cell: Vector2i) -> RoomData:
	var id := _bm.place_room(type, cell)
	assert_ne(id, -1, "Room placed")
	var room: RoomData = GameState.base_graph.nodes[id]
	room.powered = true
	return room


## Una scala al centro (colonna 2), un corridoio al piano 0 che finisce nella roccia e il Cantiere in
## fondo a un corridoio corto, due piani più sotto.
func _yard() -> RoomData:
	_room(T.HANGAR_NAVICELLA, Vector2i(0, 0))
	assert_eq(_bm.build_line(BaseGraph.SCALA, Vector2i(2, 0), Vector2i(2, 4)), "")
	assert_eq(_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(3, 0), Vector2i(12, 0)), "")
	assert_eq(_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(3, 4), Vector2i(4, 4)), "")
	return _room(T.CANTIERE, Vector2i(5, 3))


func _guard(room_id: int, id := 90) -> StaffData:
	var s := StaffData.new()
	s.id = id
	s.name = "Guardia %d" % id
	s.role = StaffData.Role.ADDETTO_SICUREZZA
	s.stats = { "vigilanza": 6, "reattivita": 6, "resistenza": 6 }
	s.assigned_room_id = room_id
	s.post_room_id = room_id
	GameState.staff.append(s)
	return s


## La carica in corso, abbastanza avanti da farsi vedere.
func _charging(charge := FinalProject.RAID_CHARGE) -> void:
	GameState.project.merge({ "blocks": FinalProject.BLOCKS, "core": FinalProject.FITTED, "charge": charge, "charging": true }, true)


func _run(seconds: float) -> void:
	for i in int(seconds / RaidManager.STEP):
		if not RaidManager.is_active():
			return
		_rm.step(RaidManager.STEP)


# --- Una per fase ---

func test_they_come_once_per_phase_when_work_is_well_under_way():
	_yard()
	watch_signals(_rm)
	GameState.project["blocks"] = 1
	_rm.on_cycle(false)
	assert_false(RaidManager.is_active(), "Too early")
	GameState.project["blocks"] = 3
	GameState.attack_timer = RaidManager.MACHINE_AT - 1
	_rm.on_cycle(false)
	assert_false(RaidManager.is_active(), "The next attack is too close")
	GameState.attack_timer = RaidManager.MACHINE_AT
	_rm.on_cycle(false)
	assert_true(RaidManager.coming())
	assert_signal_emitted(_rm, "announced")
	assert_eq(GameState.raid["goal"], "macchina")
	assert_eq(GameState.raid["target"], FinalProject.site().id)
	assert_true(GameState.raid["known"], "Everybody knows what they want, with or without a Radar")
	assert_false(RaidManager.is_siege())
	assert_eq(GameState.project["raids"], 1)
	GameState.raid = {}
	_rm.on_cycle(false)
	assert_false(RaidManager.is_active(), "Once per phase")


func test_with_the_site_they_want_nothing_else():
	_room(T.GENERATORE, Vector2i(8, 1))
	_room(T.BAR, Vector2i(10, 1))
	GameState.attack_timer = RaidManager.START_AT
	GameState.raid_in = 1
	_rm.on_cycle(false)
	assert_true(RaidManager.is_active(), "Without the site they come as always")
	assert_false(RaidManager.on_machine())
	GameState.raid = {}
	_yard()
	GameState.raid_in = 1
	_rm.on_cycle(false)
	assert_false(RaidManager.is_active(), "With the site ordinary raids stop")
	assert_eq(GameState.raid_in, 1)


func test_in_the_second_phase_they_follow_the_core():
	var site := _yard()
	var lab := _room(T.LABORATORIO, Vector2i(3, 1))
	GameState.project.merge({ "blocks": FinalProject.BLOCKS, "core": FinalProject.WON, "raids": 1 }, true)
	assert_eq(FinalProject.raid_due(), 0, "The study has just begun")
	GameState.project["study"] = int(FinalProject.STUDY * FinalProject.RAID_STUDY)
	_rm.on_cycle(false)
	assert_eq(GameState.raid["goal"], "nucleo")
	assert_eq(GameState.raid["target"], lab.id)
	assert_string_contains(RaidManager.aim(), "nucleo nel Laboratorio")
	GameState.project["core"] = FinalProject.STUDIED
	_run(RaidManager.WARNING + 2.0)
	assert_true(RaidManager.inside())
	assert_eq(GameState.raid["target"], site.id, "The core has moved, and so do they")
	assert_eq(GameState.raid["goal"], "macchina")


func test_what_they_break():
	_yard()
	GameState.project.merge({ "blocks": 3, "stock": 1, "mount": 20 }, true)
	assert_eq(FinalProject.stake(), "2 blocchi")
	assert_string_contains(FinalProject.sabotage(), "2 blocchi")
	assert_eq([GameState.project["blocks"], GameState.project["stock"]], [2, 0], "Loose blocks go first")
	GameState.project.merge({ "blocks": FinalProject.BLOCKS, "core": FinalProject.WON, "study": 1000 }, true)
	assert_eq(FinalProject.stake(), "metà dello studio")
	FinalProject.sabotage()
	assert_eq(GameState.project["study"], 500)
	assert_eq(GameState.project["blocks"], FinalProject.BLOCKS, "A finished phase is safe")
	GameState.project.merge({ "core": FinalProject.STUDIED, "mount": 30 }, true)
	FinalProject.sabotage()
	assert_eq([GameState.project["core"], GameState.project["mount"]], [FinalProject.STUDIED, 0])
	_charging(40)
	FinalProject.sabotage()
	assert_eq(GameState.project["charge"], 20)
	assert_eq(GameState.project["core"], FinalProject.FITTED)
	GameState.project["charge"] = FinalProject.CHARGE
	assert_eq(FinalProject.raid_due(), 0)
	FinalProject.sabotage()
	assert_eq(GameState.project["charge"], FinalProject.CHARGE, "A finished machine holds")


func test_an_undefended_machine_is_damaged():
	var site := _yard()
	GameState.project["blocks"] = 3
	watch_signals(_rm)
	assert_true(_rm.start(1, "macchina"))
	GameState.raid["queue"] = ["incursore", "incursore"]
	GameState.raid["left"] = 0.05
	_run(90.0)
	assert_signal_emitted(_rm, "job_done")
	assert_eq(GameState.project["blocks"], 1)
	assert_lt(site.hp, site.max_hp)
	assert_gt(site.hp, 0)


func test_an_isolated_site_is_reached_from_its_own_wall():
	_room(T.HANGAR_NAVICELLA, Vector2i(0, 0))
	var site := _room(T.CANTIERE, Vector2i(6, 1))
	GameState.project["blocks"] = 3
	assert_true(FinalProject.is_cut_off(), "No way in from the hangars")
	assert_true(_rm.start(1, "macchina"), "Hiding it does not help")
	assert_has(site.cells(), GameState.raid["entry"])
	var guard := _guard(0)
	assert_false(RaidManager.can_reach(guard))
	assert_string_contains(RaidPanel.text(GameState.raid), "non ha una strada")
	assert_eq(_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(5, 2), Vector2i(2, 2)), "")
	assert_eq(_bm.build_line(BaseGraph.SCALA, Vector2i(2, 0), Vector2i(2, 2)), "")
	assert_true(RaidManager.can_reach(guard))
	assert_false(FinalProject.is_cut_off())


# --- L'assedio ---

func test_the_charge_brings_a_siege():
	_yard()
	_charging()
	GameState.attack_timer = 5
	_rm.on_cycle(false)
	assert_true(RaidManager.is_siege(), "It does not wait for a quiet moment")
	assert_eq(GameState.attack_timer, RaidManager.SIEGE_HOLD, "The next attack does")
	var gates := RaidManager.gates()
	assert_eq(gates.size(), 2)
	var apart := RaidMap.new(GameState.base_graph).field([gates[0]["entry"]])
	assert_gte(apart[gates[1]["entry"]], RaidManager.SIEGE_APART)
	assert_eq(_rm.routes().size(), 2)
	for way: Array in _rm.routes():
		assert_eq(RaidMap.new(GameState.base_graph).room_at(way[-1]), FinalProject.site().id, "Both lead to the machine")
	assert_eq(GameState.raid["from"].size(), GameState.raid["queue"].size())
	assert_eq(GameState.raid["from"].slice(0, 4), [0, 1, 0, 1], "One from each side")


func test_each_squad_uses_its_own_hole():
	_yard()
	_charging()
	assert_true(_rm.start_siege(1))
	GameState.raid["queue"] = ["ragno", "ragno"]
	GameState.raid["from"] = [0, 1]
	GameState.raid["guards"] = {}
	GameState.raid["soldiers"] = {}
	GameState.raid["left"] = 0.05
	_run(3.0)
	var gates := RaidManager.gates()
	assert_eq(RaidManager.alive().map(func(u): return u["gate"]), [0, 1])
	for unit: Dictionary in RaidManager.alive():
		unit["state"] = "torna"
	var last := {}
	for i in 600:
		for unit: Dictionary in RaidManager.alive():
			last[unit["gate"]] = unit["next"]
		if RaidManager.alive().is_empty():
			break
		_rm.step(0.1)
	assert_eq(last, { 0: gates[0]["entry"], 1: gates[1]["entry"] })


func test_the_ally_stops_half_a_squad():
	var sizes := {}
	for rival: String in ["arrested", "ally"]:
		var total := 0
		for i in 12:
			_start(rival)
			_yard()
			_charging()
			_rm.start_siege(15)
			total += GameState.raid["queue"].size()
			assert_eq(GameState.raid.has("soldiers"), rival == "arrested")
		sizes[rival] = total
	assert_lt(sizes["ally"], sizes["arrested"])


func test_soldiers_hold_the_site():
	var site := _yard()
	_charging()
	var staff := GameState.staff.size()
	_rm.start_siege(1)
	assert_eq(RaidManager.soldiers_ready(), StoryData.SOLDIERS)
	assert_eq(GameState.staff.size(), staff, "They are not staff")
	assert_string_contains(RaidPanel.text(GameState.raid), "%d soldati" % StoryData.SOLDIERS)
	assert_string_contains(RaidPanel.title(GameState.raid), "ASSEDIO")
	_run(RaidManager.WARNING - 1.0)
	var map := RaidMap.new(GameState.base_graph)
	var posts := {}
	for id: int in GameState.raid["soldiers"]:
		var guard: Dictionary = GameState.raid["guards"][id]
		assert_eq(map.room_at(guard["cell"]), site.id, "They have come down from the hangar")
		posts[guard["cell"]] = true
	assert_eq(posts.size(), StoryData.SOLDIERS, "Each at his post")
	GameState.raid["queue"] = ["ragno"]
	GameState.raid["from"] = [0]
	_run(200.0)
	assert_eq(GameState.stats["raids_stopped"], 1)
	assert_false(RaidManager.is_active(), "They leave when it is over")


func test_a_wounded_soldier_is_out_and_the_siege_survives_a_save():
	_yard()
	_charging()
	_rm.start_siege(1)
	_rm._hurt_guard(-1, 500.0)
	assert_eq(GameState.raid["soldiers"][-1]["salute"], 0)
	assert_eq(GameState.raid["guards"][-1]["state"], "torna")
	assert_eq(RaidManager.soldiers_ready(), StoryData.SOLDIERS - 1)
	var saver: SaveManager = add_child_autofree(SaveManager.new())
	var before: Dictionary = GameState.raid.duplicate(true)
	var data: Dictionary = JSON.parse_string(JSON.stringify(saver.serialize_state()))
	GameState.raid = {}
	assert_true(saver.deserialize_state(data))
	assert_eq(var_to_str(GameState.raid), var_to_str(before))
	_run(400.0)
	assert_false(RaidManager.is_active(), "And goes on to the end")


func test_guards_split_between_the_two_sides():
	_yard()
	var house := _room(T.GUARDIOLA, Vector2i(3, 1))
	for i in 4:
		_guard(house.id, 90 + i)
	_charging()
	_rm.start_siege(1)
	_run(1.0)
	var sides := [0, 0]
	for id: int in GameState.raid["guards"]:
		if id >= 0:
			sides[GameState.raid["guards"][id]["gate"]] += 1
	assert_eq(sides, [2, 2])
	assert_ne(_rm._muster(0), _rm._muster(1))


func test_a_raid_saved_before_the_siege_still_ends():
	_yard()
	_rm.start(1, "macchina")
	for key: String in ["from", "second"]:
		GameState.raid.erase(key)
	GameState.raid["muster"] = [Vector2i(3, 0)]
	_run(400.0)
	assert_false(RaidManager.is_active())
