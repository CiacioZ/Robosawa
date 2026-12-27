# test_radar.gd - Unit test del Radar (GDD §2.3: Radar Lv1-3 per la previsione dei nemici)
# Il rapporto d'intelligence dipende dal livello del Radar migliore in funzione;
# al livello 3 l'allarme lascia più tempo per lanciare il Robot.
extends GutTest

var _bm: BaseManager


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	GameState.adaptations = ["corazza_ablativa"]
	GameState.next_enemy = { "family": "veloci", "name": "Veloci", "nemesis": false, "ability": "", "level": 4 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)


func _radar(level: int = 1) -> RoomData:
	var room: RoomData = GameState.base_graph.nodes[_bm.build_room(RoomData.RoomType.RADAR, Vector2i.ZERO)]
	room.level = level
	return room


func test_radar_room_has_three_levels():
	var radar := _radar()
	assert_eq(radar.max_level, 3)
	assert_eq(GameState.resources["leghe"], 1000 - RoomData.BASE_COSTS[RoomData.RoomType.RADAR])
	assert_gt(radar.get_load_kw(), 0.0, "It draws power")
	assert_true(_bm.upgrade_room(radar.id))
	assert_true(_bm.upgrade_room(radar.id))
	assert_false(_bm.upgrade_room(radar.id), "Level 3 is the maximum")
	assert_eq(radar.level, 3)
	var other: RoomData = GameState.base_graph.nodes[_bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO)]
	assert_eq(other.max_level, 5, "Other rooms keep five levels")


func test_without_radar_the_enemy_is_unknown():
	assert_eq(EnemyManager.radar_level(), 0)
	var report := EnemyManager.intelligence_report()
	assert_string_contains(report, "sconosciuto")
	assert_string_contains(report, "serve un Radar")
	assert_eq(report.find("Veloci"), -1)
	assert_eq(EnemyManager.intelligence_details().find("schivano"), -1)
	assert_string_contains(EnemyManager.intelligence_details(), "Radar Lv1")


func test_level_one_shows_family_and_level_only():
	_radar(1)
	var report := EnemyManager.intelligence_report()
	assert_string_contains(report, "(Veloci) Lv4")
	assert_eq(report.find("Corazza ablativa"), -1, "Adaptations need level 2")
	assert_eq(EnemyManager.intelligence_details().find("schivano"), -1, "Abilities need level 2")


func test_level_two_shows_abilities_and_adaptations():
	_radar(2)
	assert_string_contains(EnemyManager.intelligence_report(), "adattati: Corazza ablativa")
	var details := EnemyManager.intelligence_details()
	assert_string_contains(details, "schivano")
	assert_string_contains(details, "Maglio Perforante")
	assert_string_contains(details, "Lv3", "Still says what level 3 would add")


func test_level_three_gives_more_time_to_launch():
	WorldManager.start_attack([WorldData.REGIONS.keys()[0]])
	assert_eq(GameState.attack["countdown"], WorldManager.ATTACK_COUNTDOWN, "No Radar, normal countdown")
	_radar(2)
	WorldManager.start_attack([WorldData.REGIONS.keys()[0]])
	assert_eq(GameState.attack["countdown"], WorldManager.ATTACK_COUNTDOWN)
	_radar(3)
	WorldManager.start_attack([WorldData.REGIONS.keys()[0]])
	assert_eq(GameState.attack["countdown"], WorldManager.ATTACK_COUNTDOWN + EnemyManager.RADAR_EXTRA_COUNTDOWN)
	assert_eq(EnemyManager.intelligence_details().find("Radar Lv1"), -1, "Nothing left to unlock")


func test_radar_must_be_on_powered_and_usable():
	var radar := _radar(3)
	assert_eq(EnemyManager.radar_level(), 3)
	radar.is_active = false
	assert_eq(EnemyManager.radar_level(), 0, "Switched off")
	assert_string_contains(EnemyManager.intelligence_report(), "Radar fuori uso")
	radar.is_active = true
	radar.powered = false
	assert_eq(EnemyManager.radar_level(), 0, "Blackout")
	radar.powered = true
	radar.flooded = true
	assert_eq(EnemyManager.radar_level(), 0, "Flooded")
	radar.flooded = false
	_radar(1)
	assert_eq(EnemyManager.radar_level(), 3, "The best working Radar counts")


func test_radar_survives_save_and_load():
	var radar := _radar(2)
	var sm := SaveManager.new()
	add_child_autofree(sm)
	var path := "user://test_radar_save.json"
	assert_eq(sm.save_game(path), OK)
	GameState.start_new_game("Altro", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	assert_eq(sm.load_game(path), OK)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var loaded: RoomData = GameState.base_graph.nodes[radar.id]
	assert_eq(loaded.type, RoomData.RoomType.RADAR)
	assert_eq(loaded.max_level, 3)
	assert_eq(EnemyManager.radar_level(), 2)
