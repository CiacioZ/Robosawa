# test_social_rooms.gd - Unit test delle stanze sociali: ognuna ha un bonus e un malus
# Bar (Stress / abuso), Biblioteca (abilità / stanchezza), Sala Giochi (Armonia /
# stanchezza e litigi), Giardino Zen (riposo completo / pochi posti).
extends GutTest

var _wm: WellbeingManager
var _bm: BaseManager
var _sm: StaffManager
var _hm: HarmonyManager


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_sm = StaffManager.new()
	add_child_autofree(_sm)
	_hm = HarmonyManager.new()
	add_child_autofree(_hm)
	_wm = WellbeingManager.new()
	_wm.setup(_hm)
	add_child_autofree(_wm)
	for i in range(4):
		_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO)


func _in(room_id: int, role: String = "PILOTA") -> StaffData:
	var s := _sm.recruit(role)
	assert_true(_sm.assign_to_room(s, room_id))
	s.stress = 50
	s.stanchezza = 50
	s.salute = 50
	return s


func _cycles(n: int, rolls: Array = []) -> Dictionary:
	var report := {}
	for i in range(n):
		report = _wm.on_cycle(true, rolls.duplicate())
	return report


func test_bar_relieves_stress_then_hurts_health():
	var bar := _bm.build_room(RoomData.RoomType.BAR, Vector2i.ZERO)
	var s := _in(bar)
	_cycles(WellbeingManager.BAR_SAFE_CYCLES)
	assert_eq(s.stress, 50 - 5 * WellbeingManager.BAR_SAFE_CYCLES)
	assert_eq(s.salute, 50, "No harm within 30 s")
	var report := _cycles(1)
	assert_eq(report["overindulging"], [s.name], "Warned when crossing the limit")
	assert_eq(s.salute, 50 - WellbeingManager.BAR_ABUSE_INJURY)
	report = _cycles(1)
	assert_true(report["overindulging"].is_empty(), "Warned only once")
	assert_eq(s.salute, 50 - 2 * WellbeingManager.BAR_ABUSE_INJURY)


func test_moving_resets_time_in_room():
	var bar := _bm.build_room(RoomData.RoomType.BAR, Vector2i.ZERO)
	var bar2 := _bm.build_room(RoomData.RoomType.BAR, Vector2i.ZERO)
	var s := _in(bar)
	_cycles(5)
	assert_eq(s.room_cycles, 5)
	_sm.assign_to_room(s, bar2)
	assert_eq(s.room_cycles, 0, "Alternating rooms resets the counter")


func test_library_teaches_lowest_stat_and_tires():
	var lib := _bm.build_room(RoomData.RoomType.BIBLIOTECA, Vector2i.ZERO)
	var s := _in(lib)
	s.stats = { "attacco": 7, "difesa": 3, "tecnica": 9 }
	var report := _cycles(WellbeingManager.LIBRARY_STUDY_CYCLES)
	assert_eq(s.stats["difesa"], 4, "The weakest stat improves")
	assert_string_contains(report["learned"][0], "difesa")
	assert_eq(s.stanchezza, 50 + WellbeingManager.LIBRARY_FATIGUE * WellbeingManager.LIBRARY_STUDY_CYCLES)


func test_library_stops_at_max():
	var lib := _bm.build_room(RoomData.RoomType.BIBLIOTECA, Vector2i.ZERO)
	var s := _in(lib)
	s.stats = { "attacco": 10, "difesa": 10, "tecnica": 10 }
	var report := _cycles(WellbeingManager.LIBRARY_STUDY_CYCLES)
	assert_true(report["learned"].is_empty())
	assert_eq(s.stats["attacco"], 10)


func test_game_room_builds_harmony_and_tires():
	var games := _bm.build_room(RoomData.RoomType.SALA_GIOCHI, Vector2i.ZERO)
	var a := _in(games)
	a.primary_trait = StaffData.Trait.COOPERATIVO
	a.secondary_trait = StaffData.Trait.ANALITICO
	GameState.armonia = 50
	_cycles(1)
	assert_eq(GameState.armonia, 50, "Alone: no team building")
	var b := _in(games)
	b.primary_trait = StaffData.Trait.COOPERATIVO
	b.secondary_trait = StaffData.Trait.PRUDENTE
	GameState.diverbi = []
	_cycles(1)
	assert_eq(GameState.armonia, 50 + WellbeingManager.GAME_ROOM_HARMONY)
	assert_eq(b.stress, 50 - WellbeingManager.GAME_ROOM_RELIEF)
	assert_eq(b.stanchezza, 50 + WellbeingManager.GAME_ROOM_FATIGUE)


func test_game_room_quarrels_between_incompatibles():
	var games := _bm.build_room(RoomData.RoomType.SALA_GIOCHI, Vector2i.ZERO)
	var a := _in(games)
	var b := _in(games)
	a.primary_trait = StaffData.Trait.AGGRESSIVO
	a.secondary_trait = StaffData.Trait.ANALITICO
	b.primary_trait = StaffData.Trait.PRUDENTE
	b.secondary_trait = StaffData.Trait.ANALITICO
	GameState.diverbi = []
	_cycles(1, [0.999])
	assert_eq(GameState.diverbi.size(), 0, "No quarrel with a high roll")
	_cycles(1, [0.0])
	assert_eq(GameState.diverbi.size(), 1, "Incompatible players quarrel")


func test_zen_garden_has_limited_seats():
	var zen := _bm.build_room(RoomData.RoomType.GIARDINO_ZEN, Vector2i.ZERO)
	var first := _in(zen)
	var second := _in(zen)
	var third := _in(zen)
	_cycles(1)
	assert_eq(first.stress, 50 - WellbeingManager.ZEN_RELIEF)
	assert_eq(first.stanchezza, 50 - WellbeingManager.ZEN_RELIEF)
	assert_eq(second.stress, 50 - WellbeingManager.ZEN_RELIEF)
	assert_eq(third.stress, 50, "Third person: no seat in the silence")
	GameState.base_graph.nodes[zen].level = 2
	_cycles(1)
	assert_eq(third.stress, 50 - WellbeingManager.ZEN_RELIEF, "Level 2: 4 seats")


func test_every_role_can_use_social_rooms():
	for type in [RoomData.RoomType.BIBLIOTECA, RoomData.RoomType.SALA_GIOCHI, RoomData.RoomType.GIARDINO_ZEN]:
		var room := _bm.build_room(type, Vector2i.ZERO)
		var tech := _sm.recruit("TECNICO_HANGAR")
		assert_true(_sm.assign_to_room(tech, room), "Room type %d open to everyone" % type)


func test_psicotronica_relax_counts_all_relax_rooms():
	GameState.energy_type = GameData.EnergyType.PSICOTRONICA
	_bm.build_room(RoomData.RoomType.SALA_GIOCHI, Vector2i.ZERO)
	_bm.build_room(RoomData.RoomType.GIARDINO_ZEN, Vector2i.ZERO)
	_bm.build_room(RoomData.RoomType.BIBLIOTECA, Vector2i.ZERO)
	assert_eq(PsychicManager.relax_capacity(), 2 * PsychicManager.RELAX_PER_LEVEL, "Library does not relax")
