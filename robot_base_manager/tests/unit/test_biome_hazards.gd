# test_biome_hazards.gd - Unit test dei pericoli dei Biomi (GDD §1.2)
# Terremoti (Geo-Front), allagamenti (Sottomarino), decompressione (Stazione Spaziale).
extends GutTest

var _bio: BiomeManager
var _bm: BaseManager
var _sm: StaffManager
var _dm: DamageManager
var _wm: WellbeingManager
var _sanity: SanityManager

## Estrazioni che non provocano terremoti né diffusione dell'acqua.
const CALM := [0.999, 0.999, 0.999, 0.999, 0.999, 0.999]


func _start(base: GameData.BaseType) -> void:
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, base,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }


func before_each():
	_start(GameData.BaseType.GEOFRONT)
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_sm = StaffManager.new()
	add_child_autofree(_sm)
	_dm = DamageManager.new()
	add_child_autofree(_dm)
	_wm = WellbeingManager.new()
	add_child_autofree(_wm)
	_sanity = SanityManager.new()
	add_child_autofree(_sanity)
	_bio = BiomeManager.new()
	_bio.setup(_dm, _wm, _sanity)
	add_child_autofree(_bio)


func _room(id: int) -> RoomData:
	return GameState.base_graph.nodes[id]


## Alloggi per reclutare e una stanza di lavoro collegata. Ritorna l'ID della stanza.
func _base_with(type: RoomData.RoomType) -> int:
	var quarters := _bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO)
	_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO, quarters)
	return _bm.build_room(type, Vector2i.ZERO, quarters)


# --- Geo-Front: terremoti ---

func test_earthquake_damages_a_room_and_injures_occupants():
	var lab := _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO)
	_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO)
	GameState.base_graph.remove_room(1)
	var s := StaffData.new()
	s.assigned_room_id = lab
	GameState.staff.append(s)
	var report := _bio.on_cycle([0.0])
	assert_string_contains(report["earthquake"], "Laboratorio")
	assert_eq(_room(lab).hp, 100 - BiomeManager.EARTHQUAKE_DAMAGE)
	assert_eq(s.salute, 100 - WellbeingManager.ROOM_HIT_INJURY)


func test_no_earthquake_elsewhere():
	_start(GameData.BaseType.MONTAGNA)
	var lab := _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO)
	assert_eq(_bio.on_cycle([0.0])["earthquake"], "")
	assert_eq(_room(lab).hp, 100)


# --- Sottomarino: allagamenti ---

func test_damaged_room_floods_and_stops():
	_start(GameData.BaseType.SOTTOMARINO)
	var lab := _base_with(RoomData.RoomType.LABORATORIO)
	_room(lab).hp = 60
	assert_true(_bio.check_structure()["flooded"].is_empty(), "Above half HP: dry")
	_room(lab).hp = 40
	var report := _bio.check_structure()
	assert_eq(report["flooded"].size(), 1)
	assert_true(_room(lab).flooded)

	var tech := _sm.recruit("TECNICO_LABORATORIO")
	_sm.assign_to_room(tech, lab)
	_bio.on_cycle(CALM.duplicate())
	assert_eq(tech.salute, 100 - BiomeManager.FLOOD_INJURY)
	assert_eq(tech.stress, BiomeManager.FLOOD_STRESS)


func test_flood_spreads_and_maintainer_drains():
	_start(GameData.BaseType.SOTTOMARINO)
	var a := _base_with(RoomData.RoomType.LABORATORIO)
	var b := _bm.build_room(RoomData.RoomType.OFFICINA, Vector2i.ZERO, a)
	_room(a).flooded = true
	var report := _bio.on_cycle([0.0, 0.999, 0.999, 0.999])
	assert_true(_room(b).flooded or report["flooded"].size() > 0, "Water spreads along corridors")

	# Il Manutentore può entrare anche in una stanza allagata ma integra, e la svuota
	var m := _sm.recruit("MANUTENTORE_BASE")
	_room(b).flooded = true
	assert_true(_sm.assign_to_room(m, b), "Maintainer goes to pump the water")
	report = _bio.on_cycle(CALM.duplicate())
	assert_false(_room(b).flooded)
	assert_true(report["drained"].size() > 0)


func test_pumped_room_stays_dry_until_hit_again():
	_start(GameData.BaseType.SOTTOMARINO)
	var lab := _base_with(RoomData.RoomType.LABORATORIO)
	_bio.check_structure()
	_room(lab).hp = 40
	_bio.check_structure()
	assert_true(_room(lab).flooded)
	assert_true(_bio.pump(lab))
	_bio.check_structure()
	assert_false(_room(lab).flooded, "Still damaged, but the water is gone")
	_room(lab).hp = 60
	_bio.check_structure()
	_room(lab).hp = 45
	_bio.check_structure()
	assert_true(_room(lab).flooded, "A new hit below half HP floods it again")


func test_damaged_room_after_load_does_not_flood_by_itself():
	_start(GameData.BaseType.SOTTOMARINO)
	var lab := _base_with(RoomData.RoomType.LABORATORIO)
	_room(lab).hp = 30
	var fresh := BiomeManager.new()
	add_child_autofree(fresh)
	fresh.check_structure()
	assert_false(_room(lab).flooded)


func test_pumps_cost_funds():
	_start(GameData.BaseType.SOTTOMARINO)
	var lab := _base_with(RoomData.RoomType.LABORATORIO)
	assert_false(_bio.pump(lab), "Nothing to pump")
	_room(lab).flooded = true
	GameState.resources["fondi"] = 1000
	assert_true(_bio.pump(lab))
	assert_false(_room(lab).flooded)
	assert_eq(GameState.resources["fondi"], 1000 - BiomeManager.PUMP_COST)


# --- Stazione Spaziale: decompressione ---

func test_breach_kills_occupants():
	_start(GameData.BaseType.STAZIONE_SPAZIALE)
	var lab := _base_with(RoomData.RoomType.LABORATORIO)
	var pilot := _sm.recruit("PILOTA")
	_sm.assign_to_robot(pilot)
	_sm.assign_to_room(pilot, lab)
	var safe := _sm.recruit("PILOTA")
	GameState.sanita = 60

	_room(lab).hp = 40
	var report := _bio.check_structure()
	assert_eq(report["at_risk"].size(), 1, "Warning below half HP")
	assert_true(pilot in GameState.staff, "Still alive")

	_room(lab).hp = 20
	report = _bio.check_structure()
	assert_eq(report["dead"], [pilot.name])
	assert_false(pilot in GameState.staff)
	assert_false(pilot.id in GameState.robot.assigned_pilots, "Robot seat freed")
	assert_true(safe in GameState.staff)
	assert_eq(GameState.sanita, 60 - BiomeManager.DEATH_SANITY)
	assert_true(_room(lab).breached)


func test_breached_room_only_for_maintainers_until_sealed():
	_start(GameData.BaseType.STAZIONE_SPAZIALE)
	var lab := _base_with(RoomData.RoomType.LABORATORIO)
	_room(lab).hp = 20
	_bio.check_structure()
	var tech := _sm.recruit("TECNICO_LABORATORIO")
	assert_false(_sm.assign_to_room(tech, lab), "Nobody enters a breached room")
	var m := _sm.recruit("MANUTENTORE_BASE")
	assert_true(_sm.assign_to_room(m, lab), "Except maintainers in suits")
	_room(lab).hp = 60
	var report := _bio.check_structure()
	assert_eq(report["sealed"].size(), 1)
	assert_false(_room(lab).breached)
	assert_true(_sm.assign_to_room(tech, lab))


func test_no_decompression_elsewhere():
	_start(GameData.BaseType.GEOFRONT)
	var lab := _base_with(RoomData.RoomType.LABORATORIO)
	var s := _sm.recruit("TECNICO_LABORATORIO")
	_sm.assign_to_room(s, lab)
	_room(lab).hp = 5
	_bio.check_structure()
	assert_true(s in GameState.staff)
	assert_false(_room(lab).breached)
	assert_false(_room(lab).flooded)


func test_flooded_or_breached_rooms_do_not_produce():
	_start(GameData.BaseType.SOTTOMARINO)
	var rm := ResourceManager.new()
	add_child_autofree(rm)
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	var lab := _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO, gen)
	_room(lab).flooded = true
	var dati: float = GameState.resources["dati"]
	rm._produce_all_rooms()
	assert_eq(GameState.resources["dati"], dati)
	var pm := PowerManager.new()
	add_child_autofree(pm)
	_room(gen).breached = true
	assert_eq(pm.get_generator_capacity(_room(gen)), 0.0)
