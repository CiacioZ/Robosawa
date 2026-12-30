# test_wiring.gd - Unit test dell'impianto elettrico (GDD §2.2, 2026-12-28)
# Canaline e scatole di derivazione: chi è collegato, quanti kW passano, linee piene, incroci,
# interruttori, fusibili e priorità delle scatole, «Collega», danni, salvataggi vecchi e nuovi.
extends GutTest

const GEN := RoomData.RoomType.GENERATORE
const LAB := RoomData.RoomType.LABORATORIO
const OFF := RoomData.RoomType.OFFICINA
const BAR := RoomData.RoomType.BAR
const HAN := RoomData.RoomType.HANGAR

var _bm: BaseManager
var _pm: PowerManager


func before_each():
	Wiring.required = true
	# Tesi e Bioma neutri: un Generatore Lv1 fornisce esattamente 12 kW
	GameState.start_new_game("Test", GameData.EnergyType.XENOBIOLOGIA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_pm = PowerManager.new()
	add_child_autofree(_pm)


func after_each():
	Wiring.required = false


func _graph() -> BaseGraph:
	return GameState.base_graph


func _room(type: RoomData.RoomType, cell: Vector2i, level := 1) -> int:
	var id := _bm.place_room(type, cell)
	assert_ne(id, -1, "Room placed")
	_graph().nodes[id].level = level
	return id


## Scava tutto il piano.
func _dig(floor_y: int) -> void:
	for x in BaseLayout.grid_size().x:
		_graph().excavated[Vector2i(x, floor_y)] = true


func _on(id: int) -> bool:
	return _graph().nodes[id].powered


## Una linea che passa dalle caselle date (in mezzo va dritta).
func _line(corners: Array, kind := Wiring.CANALINA) -> String:
	var path: Array[Vector2i] = [corners[0]]
	for i in range(1, corners.size()):
		path.append_array(Wiring.steps(path.back(), corners[i]))
	return _bm.build_wire(kind, path)


# --- Chi riceve corrente ---

func test_only_rooms_beside_a_generator_need_no_wire():
	var gen := _room(GEN, Vector2i(0, 0))
	var beside := _room(BAR, Vector2i(2, 0))
	var next := _room(BAR, Vector2i(4, 0))
	var report := _pm.update_grid()
	assert_true(_on(beside), "Plugged into the Generator")
	assert_false(_on(next), "A room does not pass the power on")
	assert_eq(report["why"], { next: "staccata" })
	assert_false(_graph().is_connected_to_energy(next))
	_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(6, 0), Vector2i(7, 0))
	assert_eq(_graph().get_neighbors(gen, "cavo_energia"), [beside], "Corridors carry no power")


func test_a_room_between_two_generators_does_not_join_them():
	var a := _room(GEN, Vector2i(0, 0))
	var bar := _room(BAR, Vector2i(2, 0))
	var b := _room(GEN, Vector2i(4, 0))
	_pm.update_grid()
	assert_true(_on(bar))
	assert_true(AdvisorManager.generators_apart())
	assert_eq(_pm.plan_connection(b)["error"], "", "They still need a line")
	assert_eq(_connect(b)["cost"], 3 * Wiring.COST[Wiring.DORSALE])
	assert_false(AdvisorManager.generators_apart())
	assert_true(_graph().power_net().reach([_graph().power_net().room_node[a]]).has(_graph().power_net().room_node[b]))


func test_a_wire_feeds_every_room_it_crosses():
	_room(GEN, Vector2i(0, 0))
	var bar := _room(BAR, Vector2i(3, 0))
	var lab := _room(LAB, Vector2i(5, 0))
	assert_eq(_line([Vector2i(1, 0), Vector2i(5, 0)]), "")
	var report := _pm.update_grid()
	assert_true(_on(bar) and _on(lab))
	assert_eq(report["flows"][Vector3i(1, 0, 0)], 5.0, "All the load goes through the first stretch")
	assert_eq(report["flows"][Vector3i(4, 0, 0)], 3.0, "Only the Laboratory beyond the Bar")
	assert_eq(GameState.resources["leghe"], 1000 - 15 - RoomData.BASE_COSTS[BAR] - RoomData.BASE_COSTS[LAB] - 4 * Wiring.COST[Wiring.CANALINA])


func test_wires_can_run_through_the_rock():
	_room(GEN, Vector2i(6, 2))
	# Il piano 3 non è scavato: la canalina ci passa, ma costa di più
	var path: Array[Vector2i] = [Vector2i(6, 2)]
	path.append_array(Wiring.steps(Vector2i(6, 2), Vector2i(6, 4)))
	assert_eq(Wiring.plan_wire(Wiring.CANALINA, path)["cost"], 2 * (Wiring.COST[Wiring.CANALINA] + Wiring.ROCK_COST))
	assert_eq(_bm.build_wire(Wiring.CANALINA, path), "")
	assert_false(BaseLayout.is_excavated(Vector2i(6, 3)), "And digs nothing")


# --- Quanto regge ---

func test_a_full_wire_leaves_the_last_room_in_the_dark():
	var gen := _room(GEN, Vector2i(0, 0), 5)      # 60 kW
	var near := _room(LAB, Vector2i(3, 0), 3)     # 9 kW
	var far := _room(OFF, Vector2i(6, 0), 2)      # 8 kW: con il Laboratorio fa 17, la canalina ne regge 15
	_line([Vector2i(1, 0), Vector2i(6, 0)])
	var report := _pm.update_grid()
	assert_true(_on(near))
	assert_false(_on(far))
	assert_eq(report["why"][far], "linea")
	assert_true(report["tight"].has(Vector3i(1, 0, 0)), "And we know which stretch is too small")
	assert_lt(report["load"], report["capacity"], "The Generator would have enough")
	# Con la dorsale nel primo tratto ci passa tutto
	assert_eq(_line([Vector2i(1, 0), Vector2i(6, 0)], Wiring.DORSALE), "")
	report = _pm.update_grid()
	assert_true(_on(near) and _on(far))
	assert_eq(report["flows"][Vector3i(1, 0, 0)], 17.0)
	assert_eq(_line([Vector2i(1, 0), Vector2i(6, 0)]), "Qui c'è già", "A main line does not go back to a small one")
	assert_true(_graph().nodes.has(gen))


func test_a_second_wire_shares_the_load():
	_room(GEN, Vector2i(0, 0), 5)
	var a := _room(LAB, Vector2i(3, 0), 5)        # 15 kW
	var b := _room(OFF, Vector2i(6, 0), 3)        # 12 kW
	_line([Vector2i(1, 0), Vector2i(6, 0)])
	_line([Vector2i(1, 0), Vector2i(1, 1), Vector2i(7, 1), Vector2i(7, 0)])
	var report := _pm.update_grid()
	assert_true(_on(a) and _on(b), "Two ways of 15 kW for 27")
	assert_almost_eq(absf(report["flows"][Vector3i(1, 0, 0)]) + absf(report["flows"][Vector3i(1, 0, 1)]), 27.0, 0.01)


func test_power_moves_over_to_make_room():
	# L'Hangar può prendere dalle due linee, l'Officina solo da quella di sopra: la corrente dell'Hangar si sposta
	_room(GEN, Vector2i(0, 0), 5)
	_room(GEN, Vector2i(0, 1), 5)
	var both := _room(HAN, Vector2i(3, 0), 3)     # 15 kW, su tre piani
	var top := _room(OFF, Vector2i(6, 0), 3)      # 12 kW
	_line([Vector2i(1, 0), Vector2i(6, 0)])
	_line([Vector2i(1, 1), Vector2i(3, 1)])
	_pm.update_grid()
	assert_true(_on(both) and _on(top))


# --- Incroci e scatole ---

func test_wires_cross_without_touching():
	_room(GEN, Vector2i(0, 1))
	var right := _room(BAR, Vector2i(5, 1))
	_line([Vector2i(1, 1), Vector2i(5, 1)])
	var plan := Wiring.plan_wire(Wiring.CANALINA, [Vector2i(3, 0), Vector2i(3, 1), Vector2i(3, 2)] as Array[Vector2i])
	assert_eq(plan["boxes"], [] as Array[Vector2i], "A straight crossing needs no box")
	_line([Vector2i(3, 0), Vector2i(3, 2)])
	var low := _room(BAR, Vector2i(3, 2))
	_pm.update_grid()
	assert_true(_on(right))
	assert_false(_on(low), "The other line is not connected")
	assert_eq(_bm.build_box(Vector2i(3, 1)), "")
	_pm.update_grid()
	assert_true(_on(low), "The junction box joins them")


func test_a_branch_brings_its_box():
	_room(GEN, Vector2i(0, 0))
	_line([Vector2i(1, 0), Vector2i(6, 0)])
	var branch: Array[Vector2i] = [Vector2i(4, 2), Vector2i(4, 1), Vector2i(4, 0)]
	var plan := Wiring.plan_wire(Wiring.CANALINA, branch)
	assert_eq(plan["boxes"], [Vector2i(4, 0)] as Array[Vector2i])
	assert_eq(plan["cost"], 2 * Wiring.COST[Wiring.CANALINA] + Wiring.BOX_COST)
	assert_eq(_bm.build_wire(Wiring.CANALINA, branch), "")
	var low := _room(BAR, Vector2i(4, 2))
	_pm.update_grid()
	assert_true(_on(low))
	# Allungare una linea dal fondo, o partire dal Generatore, non vuole scatole
	assert_eq(Wiring.plan_wire(Wiring.CANALINA, [Vector2i(6, 0), Vector2i(7, 0)] as Array[Vector2i])["boxes"].size(), 0)
	assert_eq(Wiring.plan_wire(Wiring.CANALINA, [Vector2i(1, 0), Vector2i(1, 1)] as Array[Vector2i])["boxes"].size(), 0)


func test_a_box_switches_off_a_whole_wing():
	_room(GEN, Vector2i(0, 0))
	var before := _room(BAR, Vector2i(3, 0))
	var after := _room(BAR, Vector2i(6, 0))
	_line([Vector2i(1, 0), Vector2i(6, 0)])
	assert_string_contains(_bm.build_box(Vector2i(0, 0)), "canalina")
	assert_string_contains(_bm.build_box(Vector2i(1, 0)), "Generatore")
	assert_eq(_bm.build_box(Vector2i(5, 0)), "")
	assert_eq(_graph().power_net().beyond(Vector2i(5, 0)), { after: true })
	_pm.update_grid()
	_bm.set_box(Vector2i(5, 0), "on", false)
	var report := _pm.update_grid()
	assert_true(_on(before))
	assert_false(_on(after))
	assert_eq(_graph().nodes[after].hp, 100, "Switching off is not a surge")
	assert_eq(report["load"], 2.0, "And takes its load off")


func test_priority_decides_who_stays_on():
	_room(GEN, Vector2i(0, 0))                     # 12 kW
	var near := _room(OFF, Vector2i(3, 0), 2)      # 8 kW
	var far := _room(LAB, Vector2i(7, 0), 2)       # 6 kW
	_line([Vector2i(1, 0), Vector2i(7, 0)])
	_bm.build_box(Vector2i(6, 0))
	_pm.update_grid()
	assert_true(_on(near) and not _on(far), "The nearest first")
	_bm.set_box(Vector2i(6, 0), "priority", Wiring.Priority.ALTA)
	_pm.update_grid()
	assert_true(_on(far) and not _on(near), "Beyond a high priority box first")


func test_the_box_fuse_saves_the_branch():
	_room(GEN, Vector2i(0, 0))
	var near := _room(OFF, Vector2i(3, 0))         # 4 kW
	var a := _room(LAB, Vector2i(6, 0), 2)         # 6 kW
	var b := _room(BAR, Vector2i(9, 0))            # 2 kW
	_line([Vector2i(1, 0), Vector2i(9, 0)])
	_bm.build_box(Vector2i(5, 0))
	assert_true(_bm.fix_box_fuse(Vector2i(5, 0)))
	assert_false(_bm.fix_box_fuse(Vector2i(5, 0)), "Already there")
	assert_true(_pm.update_grid()["blackout"].is_empty())
	_graph().nodes[near].level = 2                 # 8 + 6 + 2 = 16 su 12
	var report := _pm.update_grid()
	assert_eq(report["boxes_blown"], [Vector2i(5, 0)])
	assert_true(report["surged"].is_empty(), "No room gets hurt")
	assert_true(_on(near) and not _on(a) and not _on(b), "But the whole branch is dark")
	_graph().nodes[near].level = 1
	_pm.update_grid()
	assert_false(_on(a), "Until the fuse is reset")
	assert_true(_bm.fix_box_fuse(Vector2i(5, 0)))
	_pm.update_grid()
	assert_true(_on(a) and _on(b))


func test_a_blown_fuse_says_which_box_to_open():
	_room(GEN, Vector2i(0, 0))
	var lab := _room(LAB, Vector2i(6, 0))
	_line([Vector2i(1, 0), Vector2i(6, 0)])
	_bm.build_box(Vector2i(5, 0))
	_bm.fix_box_fuse(Vector2i(5, 0))
	_graph().boxes[Vector2i(5, 0)]["blown"] = true
	var report := _pm.update_grid()
	assert_eq(report["why"][lab], "fusibile")
	assert_eq(report["open_box"][lab], Vector2i(5, 0))
	_bm.fix_box_fuse(Vector2i(5, 0))
	_bm.set_box(Vector2i(5, 0), "on", false)
	assert_eq(_pm.update_grid()["why"][lab], "interruttore")


## Al posto degli UPS: un Accumulatore tiene accesa la sua ala se la linea a monte si rompe.
func test_an_accumulator_holds_a_wing_cut_off():
	_room(GEN, Vector2i(0, 0))
	var bar := _room(BAR, Vector2i(3, 0))
	var store := _room(RoomData.RoomType.ACCUMULATORE, Vector2i(6, 0))
	var lab := _room(LAB, Vector2i(9, 0))
	_line([Vector2i(1, 0), Vector2i(9, 0)])
	_graph().nodes[store].battery_charge = 9.0
	_pm.update_grid(true)
	assert_false(_graph().nodes[lab].on_battery, "The Generator is still there")
	_graph().nodes[store].battery_charge = 10.0
	_graph().wires[Vector3i(5, 0, 0)]["hp"] = 0
	var report := _pm.update_grid(true)
	assert_true(_on(bar) and not _graph().nodes[bar].on_battery)
	assert_true(_on(lab) and _graph().nodes[lab].on_battery)
	assert_eq(report["given"], { store: 3.0 })
	assert_true(lab in _graph().get_energy_network(), "It really works, not only the lights")
	var plan := _pm.plan_connection(lab)
	assert_eq(plan["error"], "", "«Collega» goes back to the Generator, not to the Accumulator it already has")
	assert_gt(plan["cost"], 0)
	_pm.update_grid(true)
	_pm.update_grid(true)
	report = _pm.update_grid(true)
	assert_false(_on(lab), "Until it runs out")
	assert_eq(report["why"][lab], "staccata")
	assert_eq(_graph().nodes[lab].hp, 100, "Cut off is not a surge")


func test_removing_wires_and_boxes():
	_room(GEN, Vector2i(0, 0))
	_line([Vector2i(1, 0), Vector2i(5, 0)])
	_bm.build_box(Vector2i(3, 0))
	assert_eq(_bm.remove_wire([Vector2i(3, 0)] as Array[Vector2i]), 3, "A click takes the box away")
	assert_eq(_graph().wires.size(), 4)
	assert_eq(_bm.remove_wire([Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0), Vector2i(5, 0)] as Array[Vector2i]), 6)
	assert_true(_graph().wires.is_empty())
	assert_eq(_bm.remove_wire([Vector2i(3, 0)] as Array[Vector2i]), -1)


# --- «Collega» ---

func _connect(id: int) -> Dictionary:
	_pm.update_grid()
	var plan := _pm.plan_connection(id)
	if plan["error"] == "":
		assert_eq(_bm.build_wire(plan["kind"], plan["path"]), "")
	_pm.update_grid()
	return plan


func test_connect_lays_the_cheapest_line():
	_room(GEN, Vector2i(0, 0))
	var bar := _room(BAR, Vector2i(4, 0))
	var plan := _connect(bar)
	assert_eq(plan["cost"], 3 * Wiring.COST[Wiring.CANALINA])
	assert_true(_on(bar))
	# La stanza dopo si attacca alla linea appena posata, dal fondo: niente scatola
	var next := _room(BAR, Vector2i(7, 0))
	assert_eq(_connect(next)["cost"], 3 * Wiring.COST[Wiring.CANALINA])
	assert_true(_on(next))
	# Il piano sotto si attacca in mezzo: una canalina e la sua scatola, meno che dal Generatore
	var low := _room(BAR, Vector2i(5, 1))
	plan = _connect(low)
	assert_true(_on(low))
	assert_lte(plan["cost"], Wiring.COST[Wiring.CANALINA] + Wiring.BOX_COST)


func test_connect_avoids_a_full_line():
	_room(GEN, Vector2i(0, 0), 5)
	var a := _room(LAB, Vector2i(3, 0), 5)
	_line([Vector2i(1, 0), Vector2i(5, 0)])
	var b := _room(OFF, Vector2i(6, 0), 3)
	_connect(b)                                    # 15 + 12 non ci stanno su una canalina sola
	assert_true(_on(a) and _on(b), "A line of its own")
	# Una stanza che da sola vuole più di 15 kW parte con una dorsale
	var big := _room(HAN, Vector2i(9, 0), 5)
	assert_eq(_pm.plan_connection(big)["kind"], Wiring.DORSALE)


## I kW ci sono, ma le linee piene attorno alla stanza non lasciano passare una canalina: fino al
## 2026-12-30 «Seconda linea» diceva che mancavano i kW.
func test_connect_reinforces_the_lines_when_there_is_no_way_out():
	for y in BaseLayout.grid_size().y:
		_dig(y)
	var gen := _room(GEN, Vector2i(4, 5), 5)
	var lab := _room(LAB, Vector2i(0, 6), 5)
	var bar := _room(BAR, Vector2i(0, 7))
	_line([Vector2i(4, 5), Vector2i(3, 5)])
	_line([Vector2i(3, 5), Vector2i(3, 6)])
	_line([Vector2i(3, 6), Vector2i(0, 6)])
	_line([Vector2i(0, 6), Vector2i(0, 7)])
	_line([Vector2i(2, 6), Vector2i(2, 7)])
	_bm.build_box(Vector2i(1, 6))
	assert_eq(_pm.update_grid()["why"], { bar: "linea" })
	assert_gt(_pm.free_kw(), 20.0)
	assert_string_contains(Wiring.plan_connection(bar, _graph().power_net(), _pm._spare)["error"], "kW liberi")
	var plan := _connect(bar)
	assert_eq(plan["error"], "")
	assert_eq(plan["kind"], Wiring.DORSALE)
	assert_true(_on(bar) and _on(lab) and _on(gen))


func test_connect_says_when_it_is_useless():
	var bar := _room(BAR, Vector2i(4, 0))
	assert_string_contains(_pm.plan_connection(bar)["error"], "Generatore")
	var gen := _room(GEN, Vector2i(0, 0))
	assert_string_contains(_pm.plan_connection(gen)["error"], "unico")
	_connect(bar)
	var lab := _room(OFF, Vector2i(6, 0), 5)       # 20 kW su un Generatore da 12
	var plan := _connect(lab)
	assert_true(plan["weak"], "Connected, but there is not enough power")
	assert_string_contains(_pm.plan_connection(lab)["error"], "kW liberi")


func test_generators_join_with_a_main_line():
	_room(GEN, Vector2i(0, 0))
	var far := _room(GEN, Vector2i(6, 0))
	var plan := _connect(far)
	assert_eq(plan["kind"], Wiring.DORSALE)
	var big := _room(OFF, Vector2i(0, 1), 5)       # 20 kW: servono tutti e due
	_connect(big)
	assert_true(_on(big), "Their power adds up")


func test_batteries_help_at_night_and_do_not_queue_up():
	GameState.energy_type = GameData.EnergyType.FOTONICA
	_room(GEN, Vector2i(0, 0), 3)
	var first := _room(RoomData.RoomType.ACCUMULATORE, Vector2i(4, 0), 5)
	var bar := _room(BAR, Vector2i(0, 2))
	_connect(first)
	_connect(bar)
	var second := _room(RoomData.RoomType.ACCUMULATORE, Vector2i(6, 0), 5)
	var plan := _connect(second)
	assert_ne(plan["path"].back(), Vector2i(4, 0), "On the line or on the Generator, not behind the other battery")
	for id: int in [first, second]:
		_graph().nodes[id].battery_charge = 200.0
	GameState.day_cycle = GameData.DAY_CYCLES + 1
	var report := _pm.update_grid(true)
	assert_true(_on(bar), "The stored power runs back along the lines")
	assert_almost_eq(report["battery_flow"], -2.0, 0.01)
	# Di notte «Collega» conta anche quello che hanno in serbo
	var late := _room(BAR, Vector2i(9, 0))
	assert_eq(_connect(late)["weak"], false)
	assert_true(_on(late))


# --- Danni ---

func test_damage_burns_the_wires_and_a_technician_mends_them():
	_room(GEN, Vector2i(0, 0))
	var bar := _room(BAR, Vector2i(3, 0))
	var next := _room(BAR, Vector2i(6, 0))
	_line([Vector2i(1, 0), Vector2i(6, 0)])
	var dm := DamageManager.new()
	add_child_autofree(dm)
	watch_signals(dm)
	dm.apply_damage_to_room(bar, 50)
	assert_signal_emitted(dm, "wire_burned")
	_pm.update_grid()
	assert_false(_on(next), "The line is cut where the blow landed")
	for i in 40:
		dm._repair_network(10)
	_pm.update_grid()
	assert_true(_on(next))


func test_a_collapse_cuts_the_wire_too():
	_room(GEN, Vector2i(0, 0))
	var bar := _room(BAR, Vector2i(5, 0))
	_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(2, 0), Vector2i(4, 0))
	_line([Vector2i(1, 0), Vector2i(5, 0)])
	var dm := DamageManager.new()
	add_child_autofree(dm)
	dm.damage_passage(Vector2i(3, 0), 100)
	_pm.update_grid()
	assert_false(_on(bar))
	# Rifare la canalina subito costa come nuova
	assert_eq(_line([Vector2i(1, 0), Vector2i(5, 0)]), "")
	_pm.update_grid()
	assert_true(_on(bar))


# --- Tesi Magnetica ---

func test_magnetic_pairs_need_a_direct_line():
	GameState.energy_type = GameData.EnergyType.MAGNETICA
	var a := _room(GEN, Vector2i(0, 0))
	var b := _room(GEN, Vector2i(5, 0))
	_graph().nodes[b].polarity = MagneticManager.Pole.SUD
	assert_eq(MagneticManager.generator_pairs(a)["opposite"], 0)
	_line([Vector2i(1, 0), Vector2i(5, 0)])
	assert_eq(MagneticManager.generator_pairs(a)["opposite"], 1)
	_bm.build_box(Vector2i(3, 0))
	assert_eq(MagneticManager.generator_pairs(a)["opposite"], 0, "A box in between shields them")


# --- Salvataggi ---

func _reload(data: Dictionary) -> void:
	var saver := SaveManager.new()
	add_child_autofree(saver)
	assert_true(saver.deserialize_state(JSON.parse_string(JSON.stringify(data))))


func _saved() -> Dictionary:
	var saver := SaveManager.new()
	add_child_autofree(saver)
	return saver.serialize_state()


func test_the_plant_survives_save_and_load():
	_room(GEN, Vector2i(0, 0))
	var bar := _room(BAR, Vector2i(5, 0))
	_line([Vector2i(1, 0), Vector2i(5, 0)], Wiring.DORSALE)
	_bm.build_box(Vector2i(3, 0))
	_bm.fix_box_fuse(Vector2i(3, 0))
	_bm.set_box(Vector2i(3, 0), "priority", Wiring.Priority.BASSA)
	_graph().wires[Vector3i(1, 0, 0)]["hp"] = 7
	var wires := _graph().wires.duplicate(true)
	var boxes := _graph().boxes.duplicate(true)
	_reload(_saved())
	assert_eq_deep(_graph().wires, wires)
	assert_eq_deep(_graph().boxes, boxes)
	_pm.update_grid()
	assert_true(_on(bar))


func test_old_room_fuses_and_batteries_are_refunded():
	var bar := _room(BAR, Vector2i(5, 0))
	var data := _saved()
	var room: Dictionary = data["base_graph"]["nodes"][str(bar)]
	room.erase("damage_by")
	room["has_fuse"] = true
	room["fuse_blown"] = true
	room["has_ups"] = true
	room["ups_charge"] = 7
	var leghe: int = GameState.resources["leghe"]
	var dati: int = GameState.resources["dati"]
	_reload(data)
	assert_eq(int(GameState.resources["leghe"]), leghe + 35)
	assert_eq(int(GameState.resources["dati"]), dati + 10)
	assert_string_contains(GameState.event_log[-1]["text"], "rimborsati")
	_reload(_saved())
	assert_eq(int(GameState.resources["leghe"]), leghe + 35, "Only once")


func test_old_saves_get_their_wires():
	# Una base di prima: stanze in fila, un corridoio, un secondo Generatore in fondo e una scala
	Wiring.required = false
	var ids := [_room(GEN, Vector2i(0, 0), 3), _room(LAB, Vector2i(2, 0), 3), _room(OFF, Vector2i(5, 0), 2),
		_room(HAN, Vector2i(9, 0), 4), _room(GEN, Vector2i(12, 0), 3), _room(BAR, Vector2i(0, 1)), _room(BAR, Vector2i(3, 1))]
	_bm.build_line(BaseGraph.CORRIDOIO, Vector2i(8, 0), Vector2i(8, 0))
	var alone := _room(BAR, Vector2i(5, 2))
	_pm.update_grid()
	var before := ids.filter(_on)
	assert_false(ids[5] in before, "It was isolated even before")
	var data := _saved()
	data["base_graph"].erase("wires")
	data["base_graph"].erase("boxes")
	Wiring.required = true
	_reload(data)
	_pm.update_grid()
	for id: int in before:
		assert_true(_on(id), "Room %d still has power" % id)
	assert_false(_on(alone), "Who had no power still has none")
	assert_false(_graph().wires.is_empty())
	for edge in _graph().edges:
		assert_true(edge["type"] == "corridoio" or GEN in [_graph().nodes[edge["from"]].type, _graph().nodes[edge["to"]].type],
			"Only the plugs beside a Generator are left")


# --- Tutorial e consigli ---

func test_the_tutorial_teaches_to_connect():
	GameState.start_new_game("Test", GameData.EnergyType.MAGNETICA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.TITANO_SOLITARIO, true)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	var staff := StaffManager.new()
	add_child_autofree(staff)
	var guide := TutorialManager.new()
	add_child_autofree(guide)
	guide.set_staff_manager(staff)
	guide.start()
	_room(GEN, Vector2i(0, 0))
	_room(LAB, Vector2i(2, 0))
	_room(RoomData.RoomType.FONDERIA, Vector2i(5, 0))
	var hangar := _room(HAN, Vector2i(8, 0))
	assert_eq(guide.current_step, TutorialManager.TutorialStep.WIRING)
	assert_true(AdvisorManager.someone_unplugged())
	_connect(hangar)
	assert_eq(guide.current_step, TutorialManager.TutorialStep.GRID, "One line crossed them all")
	var second := _room(GEN, Vector2i(10, 0))
	assert_eq(guide.current_step, TutorialManager.TutorialStep.GRID, "Two Generators, each on its own")
	assert_true(AdvisorManager.generators_apart())
	_connect(second)
	assert_eq(guide.current_step, TutorialManager.TutorialStep.BUILD_QUARTERS)
