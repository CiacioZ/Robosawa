# test_power_grid.gd - Unit test della rete energetica in kW (GDD §2.2)
# Capacità dei Generatori, carico delle stanze, blackout delle stanze periferiche,
# priorità all'Hangar, sovratensioni, fusibili, batterie UPS e Pannello di controllo.
extends GutTest

var _pm: PowerManager
var _bm: BaseManager
var _rm: ResourceManager


func before_each():
	# Tesi e Bioma neutri: un Generatore Lv1 fornisce esattamente 12 kW
	GameState.start_new_game("Test", GameData.EnergyType.XENOBIOLOGIA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_rm = ResourceManager.new()
	add_child_autofree(_rm)
	_pm = PowerManager.new()
	_pm.set_resource_manager(_rm)
	add_child_autofree(_pm)


## Catena via cavi: Generatore → stanze nell'ordine dato (ognuna collegata alla precedente).
## Ritorna gli ID nello stesso ordine, Generatore incluso.
func _chain(types: Array) -> Array[int]:
	var ids: Array[int] = [_bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)]
	for t in types:
		ids.append(_bm.build_room(t, Vector2i.ZERO, ids[-1]))
	return ids


func _room(id: int) -> RoomData:
	return GameState.base_graph.nodes[id]


func test_capacity_and_load():
	var ids := _chain([RoomData.RoomType.LABORATORIO, RoomData.RoomType.HANGAR])
	var report := _pm.update_grid()
	assert_almost_eq(report["capacity"], 12.0, 0.001)
	assert_almost_eq(report["load"], 3.0 + 5.0, 0.001)
	assert_true(report["blackout"].is_empty())
	for id in ids:
		assert_true(_room(id).powered, "Room %d powered" % id)


func test_overload_cuts_most_peripheral_room_first():
	# 3 + 5 + 4 = 12 kW: ancora nei limiti; con l'Officina Lv2 si arriva a 16
	var ids := _chain([RoomData.RoomType.LABORATORIO, RoomData.RoomType.HANGAR, RoomData.RoomType.OFFICINA])
	assert_true(_pm.update_grid()["blackout"].is_empty(), "12 kW fit exactly")
	_room(ids[3]).level = 2
	var report := _pm.update_grid()
	assert_eq(report["blackout"], [ids[3]], "Farthest room goes dark first")
	assert_false(_room(ids[3]).powered)
	assert_true(_room(ids[1]).powered and _room(ids[2]).powered)


func test_hangar_priority():
	# Hangar in fondo alla catena: senza priorità è il primo a saltare
	var ids := _chain([RoomData.RoomType.LABORATORIO, RoomData.RoomType.OFFICINA, RoomData.RoomType.HANGAR])
	_room(ids[2]).level = 2   # 3 + 8 + 5 = 16 kW su 12
	assert_eq(_pm.update_grid()["blackout"], [ids[3]], "Hangar cut without priority")
	GameState.hangar_priority = true
	var report := _pm.update_grid()
	assert_true(_room(ids[3]).powered, "Hangar kept with priority")
	assert_eq(report["blackout"], [ids[2]], "Next most peripheral room is cut instead")


func test_surge_damages_only_when_power_is_lost():
	var ids := _chain([RoomData.RoomType.LABORATORIO, RoomData.RoomType.HANGAR, RoomData.RoomType.OFFICINA])
	_pm.update_grid()
	_room(ids[3]).level = 2
	var report := _pm.update_grid()
	assert_eq(report["surged"], [ids[3]])
	assert_eq(_room(ids[3]).hp, 100 - PowerManager.SURGE_DAMAGE)
	_pm.update_grid()
	assert_eq(_room(ids[3]).hp, 100 - PowerManager.SURGE_DAMAGE, "No repeated surge while dark")
	# Torna la capacità: la stanza si riaccende da sola
	_room(ids[0]).level = 2
	_pm.update_grid()
	assert_true(_room(ids[3]).powered, "Unprotected room comes back by itself")


func test_new_room_is_not_damaged_by_overload():
	var ids := _chain([RoomData.RoomType.LABORATORIO, RoomData.RoomType.HANGAR, RoomData.RoomType.OFFICINA])
	_pm.update_grid()
	var extra := _bm.build_room(RoomData.RoomType.OFFICINA, Vector2i.ZERO, ids[3])
	var report := _pm.update_grid()
	assert_true(extra in report["blackout"], "New room over capacity stays dark")
	assert_eq(_room(extra).hp, 100, "But it never had power, so no surge")


func test_fuse_blows_instead_of_damage_and_needs_reset():
	var ids := _chain([RoomData.RoomType.LABORATORIO, RoomData.RoomType.HANGAR, RoomData.RoomType.OFFICINA])
	var leghe: int = GameState.resources["leghe"]
	assert_true(_bm.install_fuse(ids[3]))
	assert_eq(GameState.resources["leghe"], leghe - RoomData.FUSE_COST)
	_pm.update_grid()
	_room(ids[3]).level = 2
	var report := _pm.update_grid()
	assert_eq(report["fuses_blown"], [ids[3]])
	assert_eq(_room(ids[3]).hp, 100, "Fuse protects the room")
	assert_true(_room(ids[3]).fuse_blown)

	# Anche con capacità sufficiente resta spenta finché il fusibile non è ripristinato
	_room(ids[0]).level = 2
	_pm.update_grid()
	assert_false(_room(ids[3]).powered, "Blown fuse keeps the room off")
	assert_true(_bm.reset_fuse(ids[3]))
	_pm.update_grid()
	assert_true(_room(ids[3]).powered, "Power back after reset")
	assert_true(_room(ids[3]).has_fuse and not _room(ids[3]).fuse_blown, "Fuse stays installed")


func test_ups_keeps_room_on_and_recharges():
	var ids := _chain([RoomData.RoomType.LABORATORIO, RoomData.RoomType.HANGAR, RoomData.RoomType.OFFICINA])
	assert_true(_bm.install_ups(ids[3]))
	assert_eq(_room(ids[3]).ups_charge, PowerManager.UPS_MAX_CHARGE, "UPS starts charged")
	_room(ids[3]).level = 2
	var report := _pm.update_grid(true)
	assert_eq(report["on_ups"], [ids[3]])
	assert_true(_room(ids[3]).powered, "Room on battery")
	assert_eq(_room(ids[3]).ups_charge, PowerManager.UPS_MAX_CHARGE - 1, "Battery drains each cycle")

	_room(ids[3]).ups_charge = 1
	_pm.update_grid(true)
	report = _pm.update_grid(true)
	assert_eq(report["blackout"], [ids[3]], "Empty battery: blackout")

	_room(ids[0]).level = 2
	_pm.update_grid(true)
	assert_eq(_room(ids[3]).ups_charge, 1, "Recharges when the grid is back")


func test_switched_off_rooms_and_generators():
	var ids := _chain([RoomData.RoomType.LABORATORIO, RoomData.RoomType.HANGAR, RoomData.RoomType.OFFICINA])
	_room(ids[3]).level = 2
	assert_false(_pm.update_grid()["blackout"].is_empty())
	# Il giocatore spegne l'Hangar dal pannello: 3 + 8 = 11 kW, il carico rientra
	_bm.set_room_active(ids[2], false)
	var report := _pm.update_grid()
	assert_true(report["blackout"].is_empty(), "Switching off frees capacity")
	assert_almost_eq(report["load"], 3.0 + 8.0, 0.001)
	assert_false(_room(ids[2]).powered, "Switched-off room has no power")
	assert_true(_room(ids[3]).powered, "The workshop is back on")
	# Generatore spento: niente capacità
	_bm.set_room_active(ids[0], false)
	report = _pm.update_grid()
	assert_almost_eq(report["capacity"], 0.0, 0.001)
	assert_false(_room(ids[1]).powered)


func test_dark_rooms_do_not_produce():
	var ids := _chain([RoomData.RoomType.LABORATORIO])
	_pm.update_grid()
	var dati: float = GameState.resources["dati"]
	_rm._produce_all_rooms()
	assert_gt(GameState.resources["dati"], dati, "Powered lab produces")
	_room(ids[1]).powered = false
	dati = GameState.resources["dati"]
	_rm._produce_all_rooms()
	assert_eq(GameState.resources["dati"], dati, "Dark lab produces nothing")


func test_dark_quarters_reported():
	var ids := _chain([RoomData.RoomType.HANGAR, RoomData.RoomType.OFFICINA, RoomData.RoomType.ALLOGGI])
	_room(ids[2]).level = 2   # 5 + 8 + 1 = 14 kW su 12: saltano gli Alloggi
	assert_eq(_pm.update_grid()["dark_quarters"], 1)


func test_thesis_changes_capacity():
	var ids := _chain([])
	GameState.energy_type = GameData.EnergyType.NUCLEARE
	assert_almost_eq(_pm.get_generator_capacity(_room(ids[0])), 15.0, 0.001)
	GameState.energy_type = GameData.EnergyType.QUANTISTICA
	_rm.quantum_factor = 0.5
	assert_almost_eq(_pm.get_generator_capacity(_room(ids[0])), 6.0, 0.001)
