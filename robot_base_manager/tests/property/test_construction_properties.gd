# test_construction_properties.gd - Property tests per costruzione e potenziamento
# Feature: mecha-base-management, Properties 6, 9, 13
extends GutTest

const ITERATIONS := 100
const BaseManagerScript = preload("res://scripts/managers/base_manager.gd")

var _bm: Node


func before_each():
	GameState.base_graph = BaseGraph.new()
	GameState.staff = []
	GameState.relations = {}
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	GameState.armonia = 50
	GameState.robot = RobotData.new()
	GameState.robot.archetype = GameData.RobotArchetype.TITANO_SOLITARIO
	_bm = BaseManagerScript.new()
	add_child_autofree(_bm)


func _random_room_type() -> RoomData.RoomType:
	var types := [RoomData.RoomType.GENERATORE, RoomData.RoomType.LABORATORIO,
		RoomData.RoomType.HANGAR, RoomData.RoomType.ALLOGGI]
	return types[randi() % types.size()]


# =============================================================================
# Property 6: Costruzione stanze e archi con costi corretti
# **Validates: Requirements 2.1, 2.2, 2.4, 2.5**
# =============================================================================

func test_build_room_correct_cost_and_level():
	seed(60001)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }

		var room_type := _random_room_type()
		var expected_cost: int = RoomData.BASE_COSTS[room_type]
		var metal_before: int = GameState.resources["leghe"]

		var room_id: int = _bm.build_room(room_type, Vector2i(randi_range(0, 10), randi_range(0, 10)))

		assert_true(room_id >= 0, "Iter %d: build_room should succeed" % [i])
		assert_eq(metal_before - GameState.resources["leghe"], expected_cost,
			"Iter %d: cost should be %d" % [i, expected_cost])
		assert_true(GameState.base_graph.nodes.has(room_id),
			"Iter %d: room should be in graph" % [i])
		assert_eq(GameState.base_graph.nodes[room_id].level, 1,
			"Iter %d: room should be level 1" % [i])


func test_build_room_fails_insufficient_metal():
	seed(60002)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		var room_type := _random_room_type()
		var cost: int = RoomData.BASE_COSTS[room_type]
		GameState.resources = { "energia": 1000, "leghe": cost - 1, "dati": 1000 }

		var room_id: int = _bm.build_room(room_type, Vector2i(0, 0))
		assert_eq(room_id, -1, "Iter %d: should fail with insufficient metal" % [i])
		assert_eq(GameState.resources["leghe"], cost - 1,
			"Iter %d: metal should not change on failure" % [i])


func test_build_corridor_correct_cost():
	seed(60003)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }

		var id_a: int = _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i(0, 0))
		var id_b: int = _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i(1, 0))
		var metal_before: int = GameState.resources["leghe"]

		var result: bool = _bm.build_corridor(id_a, id_b)
		assert_true(result, "Iter %d: corridor should succeed" % [i])
		assert_eq(metal_before - GameState.resources["leghe"], 5,
			"Iter %d: corridor cost should be 5 metal" % [i])


func test_build_cable_correct_cost():
	seed(60004)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }

		var id_a: int = _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i(0, 0))
		var id_b: int = _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i(1, 0))
		var metal_before: int = GameState.resources["leghe"]
		var energy_before: int = GameState.resources["energia"]

		var result: bool = _bm.build_cable(id_a, id_b)
		assert_true(result, "Iter %d: cable should succeed" % [i])
		assert_eq(metal_before - GameState.resources["leghe"], 3,
			"Iter %d: cable cost should be 3 metal" % [i])
		assert_eq(energy_before - GameState.resources["energia"], 2,
			"Iter %d: cable cost should be 2 energy" % [i])


# =============================================================================
# Property 9: Potenziamento stanze con limiti
# **Validates: Requirements 2.11, 2.12, 2.13**
# =============================================================================

func test_upgrade_room_correct_cost_and_level():
	seed(90001)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.resources = { "energia": 10000, "leghe": 10000, "fondi": 10000, "dati": 10000 }

		var room_type := _random_room_type()
		var room_id: int = _bm.build_room(room_type, Vector2i(0, 0))
		var room: RoomData = GameState.base_graph.nodes[room_id]

		# Upgrade to a random target level (2-5)
		var target_level := randi_range(2, 5)
		for _lv in range(target_level - 1):
			var metal_before: int = GameState.resources["leghe"]
			var research_before: int = GameState.resources["dati"]
			var current_level: int = room.level
			var expected_metal: int = RoomData.BASE_COSTS[room_type] * current_level
			var expected_research: int = 20 * current_level

			var result: bool = _bm.upgrade_room(room_id)
			assert_true(result, "Iter %d: upgrade to level %d should succeed" % [i, current_level + 1])
			assert_eq(metal_before - GameState.resources["leghe"], expected_metal,
				"Iter %d: metal cost at level %d" % [i, current_level])
			assert_eq(research_before - GameState.resources["dati"], expected_research,
				"Iter %d: research cost at level %d" % [i, current_level])
			assert_eq(room.level, current_level + 1,
				"Iter %d: level should increment" % [i])


func test_upgrade_room_blocked_at_max_level():
	seed(90002)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.resources = { "energia": 100000, "leghe": 100000, "fondi": 100000, "dati": 100000 }

		var room_type := _random_room_type()
		var room_id: int = _bm.build_room(room_type, Vector2i(0, 0))

		# Upgrade to max (level 5)
		for _lv in range(4):
			_bm.upgrade_room(room_id)

		var room: RoomData = GameState.base_graph.nodes[room_id]
		assert_eq(room.level, 5, "Iter %d: should be at max level 5" % [i])

		# Next upgrade should fail
		var result: bool = _bm.upgrade_room(room_id)
		assert_false(result, "Iter %d: upgrade beyond level 5 should fail" % [i])
		assert_eq(room.level, 5, "Iter %d: level should remain 5" % [i])


# =============================================================================
# Property 13: Potenziamento Robot con limiti
# **Validates: Requirements 4.2, 4.3, 4.4**
# =============================================================================

func test_upgrade_robot_stat_correct_cost():
	seed(130001)
	var stat_names := ["attacco", "difesa", "velocita"]
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.resources = { "energia": 100000, "leghe": 100000, "fondi": 100000, "dati": 100000 }
		GameState.robot = RobotData.new()
		GameState.robot.archetype = GameData.RobotArchetype.TITANO_SOLITARIO
		GameState.robot.attacco = 5
		GameState.robot.difesa = 5
		GameState.robot.velocita = 5

		# Add Hangar at level 5 → max stat = 25
		var hangar := RoomData.new()
		hangar.type = RoomData.RoomType.HANGAR
		hangar.level = 5
		GameState.base_graph.add_room(hangar)

		var stat_name: String = stat_names[randi() % stat_names.size()]
		var current_level: int
		match stat_name:
			"attacco": current_level = GameState.robot.attacco
			"difesa": current_level = GameState.robot.difesa
			"velocita": current_level = GameState.robot.velocita

		var metal_before: int = GameState.resources["leghe"]
		var research_before: int = GameState.resources["dati"]
		var expected_metal: int = RobotData.UPGRADE_METAL * current_level
		var expected_research: int = RobotData.UPGRADE_DATA * current_level
		var funds_before: int = GameState.resources["fondi"]

		var result: bool = _bm.upgrade_robot_stat(stat_name)
		assert_true(result, "Iter %d: upgrade %s should succeed" % [i, stat_name])
		assert_eq(metal_before - GameState.resources["leghe"], expected_metal,
			"Iter %d: metal cost for %s at level %d" % [i, stat_name, current_level])
		assert_eq(research_before - GameState.resources["dati"], expected_research,
			"Iter %d: research cost for %s at level %d" % [i, stat_name, current_level])
		assert_eq(funds_before - GameState.resources["fondi"], RobotData.UPGRADE_FUNDS * current_level,
			"Iter %d: funds cost for %s at level %d" % [i, stat_name, current_level])


func test_upgrade_robot_stat_blocked_at_max():
	seed(130002)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.resources = { "energia": 100000, "leghe": 100000, "fondi": 100000, "dati": 100000 }

		var hangar_level := randi_range(1, 3)
		var hangar := RoomData.new()
		hangar.type = RoomData.RoomType.HANGAR
		hangar.level = hangar_level
		GameState.base_graph.add_room(hangar)

		var max_stat: int = hangar_level * 5
		GameState.robot = RobotData.new()
		GameState.robot.archetype = GameData.RobotArchetype.TITANO_SOLITARIO
		GameState.robot.attacco = max_stat

		var result: bool = _bm.upgrade_robot_stat("attacco")
		assert_false(result,
			"Iter %d: upgrade attacco at max %d should fail (hangar lv%d)" % [i, max_stat, hangar_level])
