# test_prison.gd - Unit test della Cella di contenimento (2027-01-01)
# Prendere vivo un intruso, portarlo nella Cella, studiarlo, consegnarlo, chi viene a liberarlo e che cosa
# succede se la corrente se ne va.
extends GutTest

const Type := RoomData.RoomType

var _bm: BaseManager
var _rm: RaidManager
var _sm: StaffManager


func before_each():
	seed(11)
	GameState.start_new_game("Test", GameData.EnergyType.XENOBIOLOGIA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_sm = StaffManager.new()
	add_child_autofree(_sm)
	var damage := DamageManager.new()
	add_child_autofree(damage)
	damage.set_process(false)
	_rm = RaidManager.new()
	add_child_autofree(_rm)
	_rm.set_process(false)
	_rm.setup(damage, null)


func _room(type: Type, cell: Vector2i) -> RoomData:
	var id := _bm.place_room(type, cell)
	assert_ne(id, -1, "Room placed")
	return GameState.base_graph.nodes[id]


func _person(role: int, room: RoomData, id: int, stat := 6) -> StaffData:
	var s := StaffData.new()
	s.id = id
	s.name = "Persona %d" % id
	s.role = role
	for key: String in StaffData.ROLE_STATS[role]:
		s.stats[key] = stat
	GameState.staff.append(s)
	s.assigned_room_id = room.id
	s.post_room_id = room.id
	room.assigned_staff.append(s.id)
	return s


func _guard(room: RoomData, id := 90, stat := 6) -> StaffData:
	return _person(StaffData.Role.ADDETTO_SICUREZZA, room, id, stat)


## Laboratorio, corridoio, e la Cella in mezzo al piano di sotto, dove si scende con una scala.
func _base() -> Dictionary:
	var lab := _room(Type.LABORATORIO, Vector2i(0, 0))
	assert_eq(_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(3, 0), Vector2i(12, 0)), "")
	assert_eq(_bm.build_line(BaseGraph.SCALA, Vector2i(4, 0), Vector2i(4, 1)), "")
	var cell := _room(Type.CELLA, Vector2i(5, 1))
	return { "lab": lab, "cell": cell }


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


func _hold(kind := "incursore", level := 3) -> void:
	Prison.lock({ "kind": kind, "hp": 10.0, "max_hp": 10.0 }, level)


# --- La stanza ---

func test_one_cell_is_enough():
	var base := _base()
	assert_string_contains(BaseLayout.placement_error(Type.CELLA, Vector2i(8, 1)), "ne basta una")
	assert_eq([Prison.places(), Prison.hold_error()], [1, ""])
	_hold()
	assert_string_contains(Prison.hold_error(), "piena")
	base["cell"].level = 2
	assert_eq(Prison.hold_error(), "", "One more per level")
	assert_string_contains(Prison.hold_error(1), "piena", "One is already on the way")
	assert_ne(_bm.demolish_error(base["cell"].id), "", "Not with somebody inside")


func test_no_cell_no_prisoners():
	_room(Type.LABORATORIO, Vector2i(0, 0))
	assert_string_contains(Prison.hold_error(), "Serve una Cella")
	assert_false(Prison.is_held())


# --- Prenderlo vivo ---

func test_the_last_one_is_taken_alive():
	var base := _base()
	var guard := _guard(base["lab"])
	watch_signals(_rm)
	var raid := _raid(base["lab"].id, "furto", ["incursore"])
	_run(25.0)
	assert_signal_emitted(_rm, "captured")
	assert_signal_not_emitted(_rm, "unit_killed")
	_run(30.0)
	assert_signal_emitted(_rm, "jailed")
	assert_eq(Prison.held().size(), 1)
	assert_eq([Prison.held()[0]["kind"], Prison.held()[0]["level"]], ["incursore", 1])
	_run(40.0)
	assert_false(RaidManager.is_active(), "All back home")
	var report: Dictionary = get_signal_parameters(_rm, "finished")[0]
	assert_eq([report["killed"], report["escaped"], report["captured"]], [0, 0, 1])
	assert_eq(guard.assigned_room_id, base["lab"].id)
	assert_eq(raid["captured"], 1)


func test_halfway_down_the_stairs_too():
	var base := _base()
	_guard(base["lab"])
	_guard(base["lab"], 91)
	for t: float in [0.2, 0.5, 0.9]:
		GameState.prison = Prison.blank()
		var raid := _raid(base["lab"].id, "furto", ["ragno"])
		_run(0.3)
		raid["units"][0].merge({ "cell": Vector2i(4, 0), "next": Vector2i(4, 1), "t": t }, true)      # si ferma a sparare lì…
		for guard: Dictionary in raid["guards"].values():
			guard.merge({ "cell": Vector2i(4, 0), "next": Vector2i(4, 0), "t": 0.0, "state": "corre" }, true)      # …a chi gli è addosso
		_run(6.0)
		assert_eq(Prison.held().size() + RaidManager.escorts(), 1, "Taken on the stairs at %.1f" % t)
		RaidManager.call_off()


func test_they_can_be_told_to_shoot():
	var base := _base()
	_guard(base["lab"])
	GameState.prison["auto"] = false
	watch_signals(_rm)
	_raid(base["lab"].id, "furto", ["incursore"])
	_run(40.0)
	assert_signal_emitted(_rm, "unit_killed")
	assert_eq(Prison.held().size(), 0)


func test_an_order_picks_one_and_spares_it():
	var base := _base()
	_guard(base["lab"])
	assert_eq(_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(3, 0), Vector2i(12, 0)) != "", true)
	_bm.build_defense(Defenses.TURRET, Vector2i(6, 0))
	var raid := _raid(base["lab"].id, "furto", ["incursore", "incursore"])
	_run(2.0)
	var first: Dictionary = raid["units"][0]
	RaidManager.order_capture(first["id"])
	assert_eq(RaidManager.wanted_alive(), first)
	_run(25.0)
	assert_eq(raid["killed"], 1, "The other one is shot")
	assert_eq(Prison.held().size() + RaidManager.escorts(), 1, "He is not")
	RaidManager.call_off()


func test_an_order_can_be_taken_back():
	var base := _base()
	_guard(base["lab"])
	var raid := _raid(base["lab"].id, "furto", ["incursore"])
	_run(1.0)
	assert_eq(raid["capture"], raid["units"][0]["id"], "The last one, by habit")
	RaidManager.order_capture(raid["units"][0]["id"])
	_run(2.0)
	assert_eq(raid["capture"], -1, "They do not insist")


func test_big_ones_take_two():
	var base := _base()
	var ram := { "id": 1, "kind": "ariete", "hp": 90.0, "max_hp": 90.0 }
	_guard(base["lab"])
	GameState.raid = { "phase": "dentro", "target": base["lab"].id, "guards": {}, "units": [ram] }
	assert_string_contains(RaidManager.capture_error(ram), "2 Addetti")
	_guard(base["lab"], 91)
	assert_eq(RaidManager.capture_error(ram), "")
	ram["kind"] = "ragno"
	_hold()
	assert_string_contains(RaidManager.capture_error(ram), "piena")
	RaidManager.call_off()


func test_a_wounded_one_gives_up_sooner():
	var times := []
	for share: float in [1.0, 0.2]:
		var unit := { "id": 1, "kind": "incursore", "hp": 30.0 * share, "max_hp": 30.0, "cell": Vector2i(5, 0), "next": Vector2i(5, 0), "t": 0.0, "loot": 0 }
		var base := _base() if GameState.base_graph.nodes.is_empty() else { "lab": GameState.base_graph.nodes[0] }
		if GameState.staff.is_empty():
			_guard(base["lab"])
		GameState.raid = { "phase": "dentro", "target": 0, "units": [unit], "capture": 1, "res": "", "stolen": 0,
			"guards": { 90: { "cell": Vector2i(5, 0), "next": Vector2i(5, 0), "t": 0.0, "state": "corre", "doing": "afferra" } } }
		var time := 0.0
		while not GameState.raid["units"].is_empty() and time < 60.0:
			_rm._struggle(0.1)
			time += 0.1
		times.append(time)
	assert_between(times[0], 3.0, 5.0)
	assert_lt(times[1], times[0] * 0.6)
	RaidManager.call_off()


func test_he_slips_away_if_the_guard_falls():
	var base := _base()
	var guard := _guard(base["lab"])
	watch_signals(_rm)
	var raid := _raid(base["lab"].id, "furto", ["incursore"])
	while RaidManager.escorts() == 0 and raid["time"] < 60.0:
		_rm.step(0.1)
	assert_eq(RaidManager.escorts(), 1)
	guard.salute = RaidManager.GUARD_RETREAT
	_rm._hurt_guard(guard.id, 50.0)
	assert_signal_emitted(_rm, "slipped")
	assert_eq([raid["units"].size(), raid["units"][0]["state"]], [1, "torna"])
	assert_eq(RaidManager.escorts(), 0)


func test_the_loot_comes_back_with_him():
	var base := _base()
	_guard(base["lab"])
	var raid := _raid(base["lab"].id, "furto", ["incursore"])
	_run(0.3)
	var before: int = GameState.resources["dati"]
	raid["units"][0]["loot"] = 5
	raid["stolen"] = 5
	raid["res"] = "dati"
	_rm._seize(raid["units"][0], [90] if raid["guards"].has(90) else _call_them(raid))
	assert_eq(GameState.resources["dati"], before + 5)
	assert_eq(raid["stolen"], 0)


func _call_them(raid: Dictionary) -> Array:
	_rm._call_guards()
	return raid["guards"].keys()


# --- Che cosa farne ---

func test_the_un_pays_for_him():
	_base()
	_hold("incursore", 4)
	var before: int = GameState.resources["fondi"]
	var funds := Prison.price(Prison.held()[0])
	assert_eq(funds, Prison.PRICE + 4 * Prison.PRICE_PER_LEVEL)
	var done := Prison.deliver()
	assert_eq([done["funds"], done["mission"]], [funds, ""])
	assert_eq(GameState.resources["fondi"], before + funds)
	assert_false(Prison.is_held())
	assert_eq(Prison.deliver(), {}, "Nobody left")
	assert_gt(Prison.price({ "kind": "ariete", "level": 4 }), funds)
	assert_lt(Prison.price({ "kind": "ragno", "level": 4 }), funds)


func test_a_delivery_fulfils_the_mission():
	_base()
	_hold()
	WorldManager.start_mission(WorldManager.MissionType.CATTURA)
	var before: int = GameState.resources["dati"]
	assert_string_contains(Prison.deliver()["mission"], "compiuta")
	assert_eq(GameState.resources["dati"], before + WorldManager.MISSION_REWARD["dati"])
	assert_eq(GameState.mission, {})
	_hold()
	WorldManager.start_mission(WorldManager.MissionType.VINCI)
	assert_eq(Prison.deliver()["mission"], "", "Another mission is not touched")
	assert_ne(GameState.mission, {})


func test_a_day_of_study():
	var base := _base()
	var tech := _person(StaffData.Role.TECNICO_LABORATORIO, base["lab"], 50, 5)
	assert_ne(Prison.study_error("veloci"), "", "Nobody to study")
	_hold()
	assert_eq(Prison.edge("veloci"), 1.0)
	assert_true(Prison.study("veloci"))
	assert_eq(Prison.scholar(), tech)
	var shifts := ShiftManager.new()
	add_child_autofree(shifts)
	assert_eq(Prison.on_cycle(), "", "Still at his desk")
	shifts.on_cycle()
	assert_eq(tech.assigned_room_id, base["cell"].id, "He goes to the Cell")
	assert_eq(tech.post_room_id, base["lab"].id, "And keeps his post")
	for i in int(Prison.STUDY_HOURS) - 1:
		assert_eq(Prison.on_cycle(), "")
	assert_eq(Prison.on_cycle(), "veloci")
	assert_almost_eq(Prison.edge("veloci"), 1.0 + Prison.STUDY_BONUS, 0.001)
	assert_eq([Prison.edge("corazzati"), Prison.edge("vampiri")], [1.0, 1.0])
	assert_does_not_have(Prison.to_study(), "veloci", "Once per family")
	shifts.on_cycle()
	assert_eq(tech.assigned_room_id, base["lab"].id, "Back to work")


func test_he_stays_and_can_teach_more():
	var base := _base()
	var tech := _person(StaffData.Role.TECNICO_LABORATORIO, base["lab"], 50, 5)
	_hold("incursore", 4)
	var price := Prison.price(Prison.held()[0])
	for family: String in ["veloci", "corazzati"]:
		assert_true(Prison.study(family))
		tech.assigned_room_id = base["cell"].id
		var days: int = 1 + GameState.prison["known"].size()
		assert_eq(Prison.hours_needed(), days * Prison.STUDY_HOURS, "One more day each time")
		GameState.prison["hours"] = days * Prison.STUDY_HOURS - 1.5
		assert_eq(Prison.on_cycle(), "", "Not yet")
		assert_eq(Prison.on_cycle(), family)
		assert_eq([Prison.held().size(), Prison.is_studying()], [1, false], "Still there, and it is up to you")
		assert_eq(Prison.price(Prison.held()[0]), roundi(price * Prison.STUDIED), "Half price, however many times")
	assert_eq(GameState.prison["known"], ["veloci", "corazzati"])
	_hold("incursore", 4)
	assert_eq(Prison.price(Prison.held()[1]), price, "The others are still worth the full price")
	_rm.break_out()
	assert_eq(GameState.raid["units"].map(func(u): return u["studied"]), [2, 0], "He has little left to tell, even if he runs")
	RaidManager.call_off()


func test_notes_are_kept():
	var base := _base()
	var tech := _person(StaffData.Role.TECNICO_LABORATORIO, base["lab"], 50, 5)
	_hold()
	Prison.study("veloci")
	tech.assigned_room_id = base["cell"].id
	for i in 5:
		Prison.on_cycle()
	assert_almost_eq(GameState.prison["hours"], 5.0, 0.001)
	Prison.let_out()
	assert_eq(Prison.on_cycle(), "", "Nobody to look at")
	_hold()
	Prison.study("veloci")
	assert_almost_eq(GameState.prison["hours"], 5.0, 0.001, "Same family: on from there")
	Prison.study("corazzati")
	assert_eq(GameState.prison["hours"], 0.0, "Another one: from the start")


func test_who_goes():
	var base := _base()
	var radar := _room(Type.RADAR, Vector2i(8, 1))
	_hold()
	assert_string_contains(Prison.study_error("veloci"), "Tecnico")
	var watcher := _person(StaffData.Role.TECNICO_LABORATORIO, radar, 50, 10)
	Prison.study("veloci")
	assert_eq(Prison.scholar(), watcher, "Anyone is better than nobody")
	var tech := _person(StaffData.Role.TECNICO_LABORATORIO, base["lab"], 51, 3)
	Prison.study("veloci")
	assert_eq(Prison.scholar(), tech, "Better from a Laboratory")
	GameState.staff.erase(tech)
	Prison.on_cycle()
	assert_eq(Prison.scholar(), watcher, "Someone takes his place")
	assert_gt(Prison.speed(watcher), Prison.speed(tech))
	assert_ne(_sm.assign_error(watcher, base["cell"].id), "", "No need to send him by hand")


func test_only_families_already_seen():
	_base()
	assert_has(Prison.to_study(), "corazzati")
	assert_does_not_have(Prison.to_study(), "covata", "Never met: not in the list")
	GameState.bestiary["tarantessa"] = { "armi": [], "colpi": [] }
	assert_has(Prison.to_study(), "covata")


func test_the_robot_hits_harder():
	GameState.robot.attacco = 20
	var cm := CombatManager.new()
	add_child_autofree(cm)
	cm.encounter = { "family": "veloci", "ability": "" }
	cm.boss = { "hp": 1000, "max_hp": 1000, "attack": 10, "defense": 10 }
	cm.navicelle.assign([{ "hp": 10, "pilot": StaffData.new() }, { "hp": 10, "pilot": StaffData.new() }, { "hp": 10, "pilot": StaffData.new() }])
	var before: int = cm.forecast_robot_turn("maglio_perforante")["dealt"]
	GameState.prison["known"] = ["veloci"]
	assert_almost_eq(float(cm.forecast_robot_turn("maglio_perforante")["dealt"]) / before, 1.0 + Prison.STUDY_BONUS, 0.02)


# --- Chi viene a liberarlo ---

func test_the_next_squad_comes_for_him():
	var base := _base()
	GameState.attack_timer = RaidManager.START_AT
	GameState.raid_in = 3
	_rm.on_cycle(false)
	assert_false(RaidManager.is_active(), "Not yet")
	_hold()
	_rm.on_cycle(false)
	assert_true(RaidManager.coming(), "They do not wait for their turn")
	assert_eq([GameState.raid["goal"], GameState.raid["target"], GameState.raid["known"]], ["liberazione", base["cell"].id, true])
	assert_eq(RaidManager.aim(), "liberare chi tieni nella Cella")


func test_they_set_him_free():
	var base := _base()
	_hold("ragno")
	watch_signals(_rm)
	var raid := _raid(base["cell"].id, "liberazione", ["incursore"])
	while not raid["done"] and raid["time"] < 120.0:
		_rm.step(0.1)
	assert_signal_emitted(_rm, "job_done")
	assert_false(Prison.is_held())
	assert_eq([raid["units"].size(), raid["freed"]], [2, 1], "He runs with them")
	assert_eq(base["cell"].hp, 100, "The room is not damaged")
	_run(60.0)
	var report: Dictionary = get_signal_parameters(_rm, "finished")[0]
	assert_eq([report["escaped"], report["freed"]], [2, 1])


func test_they_change_their_mind_if_he_is_gone():
	var base := _base()
	_hold()
	assert_true(_rm.start(1))
	assert_eq(GameState.raid["goal"], "liberazione")
	Prison.deliver()
	GameState.raid["left"] = 0.05
	_rm.step(0.1)
	assert_ne(GameState.raid["goal"], "liberazione", "Before they come in they choose something else")
	RaidManager.call_off()
	_hold()
	_raid(base["cell"].id, "liberazione", ["incursore"])
	Prison.let_out()
	_run(1.0)
	assert_eq([GameState.raid["goal"], GameState.raid["target"]], ["sabotaggio", base["cell"].id], "Inside, they take it out on the Cell")


# --- La corrente ---

func test_in_the_dark_the_cell_opens():
	var base := _base()
	_guard(base["lab"])
	_hold()
	watch_signals(_rm)
	_rm.on_cycle(false)
	assert_signal_not_emitted(_rm, "cell_dark")
	base["cell"].powered = false
	_rm.on_cycle(false)
	assert_signal_emitted(_rm, "cell_dark")
	assert_true(Prison.is_held(), "The lock holds for a while")
	base["cell"].powered = true
	_rm.on_cycle(false)
	base["cell"].powered = false
	_rm.on_cycle(false)
	assert_true(Prison.is_held(), "The count starts again")
	_rm.on_cycle(false)
	assert_signal_emitted(_rm, "broke_out")
	assert_false(Prison.is_held())
	assert_true(RaidManager.inside())
	var raid: Dictionary = GameState.raid
	assert_eq([raid["goal"], raid["units"].size(), raid["units"][0]["state"]], ["fuga", 1, "torna"])
	_run(60.0)
	assert_false(RaidManager.is_active())
	var report: Dictionary = get_signal_parameters(_rm, "finished")[0]
	assert_eq(report["scrap"], {}, "No drill, no scrap")
	assert_eq(report["killed"] + report["escaped"], 1)


func test_he_can_be_caught_again():
	var base := _base()
	_guard(base["lab"])
	_hold("incursore", 7)
	base["cell"].powered = false
	_rm.break_out()
	base["cell"].powered = true
	_run(60.0)
	assert_eq(Prison.held().size(), 1, "Back inside")
	assert_eq(Prison.held()[0]["level"], 7)


func test_no_way_out_no_chase():
	_room(Type.CELLA, Vector2i(5, 1))
	_hold()
	watch_signals(_rm)
	_rm.break_out()
	assert_signal_emitted_with_parameters(_rm, "broke_out", [1])
	assert_false(RaidManager.is_active())
	assert_false(Prison.is_held())


func test_he_joins_the_others():
	var base := _base()
	var raid := _raid(base["lab"].id, "furto", ["ragno"])
	_run(0.3)
	_hold()
	_rm.break_out()
	assert_eq(raid["units"].size(), 2)
	assert_eq(raid["units"][1]["state"], "torna")


func test_a_destroyed_cell_holds_nobody():
	var base := _base()
	_hold()
	watch_signals(_rm._damage)
	_rm._damage.apply_damage_to_room(base["cell"].id, 500, "prova")
	assert_eq(GameState.prison["held"], [])
	assert_signal_emitted_with_parameters(_rm._damage, "prisoners_lost", [1])


# --- Quello che si vede ---

func test_the_room_shows_how_many_places_it_has():
	var base := _base()
	var art := PixelArt.room_info(Type.CELLA)
	assert_eq(art["alcoves"].size(), RoomData.max_level_of(Type.CELLA))
	for level in [1, 2, 3]:
		base["cell"].level = level
		assert_eq(SectionArt.variant(base["cell"]), level - 1)


func test_the_raid_panel_offers_the_order():
	var base := _base()
	_guard(base["lab"])
	GameState.prison["auto"] = false
	var raid := _raid(base["lab"].id, "furto", ["ariete"])
	_run(0.5)
	var panel := RaidPanel.new()
	add_child_autofree(panel)
	panel.refresh()
	assert_false(panel.capture.visible, "First one is chosen")
	raid["focus"] = raid["units"][0]["id"]
	panel.refresh()
	assert_true(panel.capture.visible)
	assert_true(panel.capture.disabled, "A big one")
	assert_string_contains(panel.capture.tooltip_text, "2 Addetti")
	_guard(base["lab"], 91)
	panel.refresh()
	panel.capture.pressed.emit()
	assert_eq(raid["capture"], raid["units"][0]["id"])
	assert_eq(raid["focus"], -1, "Nobody shoots at him")
	assert_string_contains(panel._text.text, "Ariete va preso vivo")
	panel.capture.pressed.emit()
	assert_eq(raid["capture"], -1)
	RaidManager.call_off()


# --- Salvataggi ---

func test_save_and_load():
	var base := _base()
	_person(StaffData.Role.TECNICO_LABORATORIO, base["lab"], 50)
	base["cell"].level = 2
	_hold("ariete", 6)
	_hold("ragno", 2)
	Prison.study("rigeneranti")
	GameState.prison.merge({ "hours": 3.5, "known": ["veloci"], "auto": false }, true)
	var saver := SaveManager.new()
	add_child_autofree(saver)
	var before: Dictionary = GameState.prison.duplicate(true)
	var data: Dictionary = JSON.parse_string(JSON.stringify(saver.serialize_state()))
	GameState.prison = Prison.blank()
	assert_true(saver.deserialize_state(data))
	assert_eq_deep(GameState.prison, before)
	assert_eq(Prison.held().size(), 2)
	data.erase("prison")
	assert_true(saver.deserialize_state(data), "Games saved before the Cell")
	assert_eq_deep(GameState.prison, Prison.blank())


func test_an_escort_survives_a_save():
	var base := _base()
	_guard(base["lab"])
	var raid := _raid(base["lab"].id, "furto", ["incursore"])
	while RaidManager.escorts() == 0 and raid["time"] < 60.0:
		_rm.step(0.1)
	var saver := SaveManager.new()
	add_child_autofree(saver)
	var data: Dictionary = JSON.parse_string(JSON.stringify(saver.serialize_state()))
	GameState.raid = {}
	assert_true(saver.deserialize_state(data))
	assert_eq(RaidManager.escorts(), 1)
	_run(60.0)
	assert_eq(Prison.held().size(), 1)
