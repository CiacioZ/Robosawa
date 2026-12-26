# test_serialization_properties.gd - Property tests per serializzazione/deserializzazione
# Feature: mecha-base-management, Property 19
extends GutTest

const ITERATIONS := 100
const SaveManagerScript = preload("res://scripts/managers/save_manager.gd")

var _sm: Node


func before_each():
	GameState.base_graph = BaseGraph.new()
	GameState.staff = []
	GameState.relations = {}
	GameState.resources = { "energia": 100, "leghe": 50, "fondi": 50, "dati": 0 }
	GameState.armonia = 50
	GameState.combat_count = 0
	GameState.diverbi = []
	GameState.robot = RobotData.new()
	GameState.professor_name = ""
	GameState.tutorial_completed = false
	_sm = SaveManagerScript.new()
	add_child_autofree(_sm)


func _random_staff(id: int) -> StaffData:
	var s := StaffData.new()
	s.id = id
	s.name = "Staff_%d" % id
	var roles = StaffData.Role.values()
	s.role = roles[randi() % roles.size()]
	s.generate_random_stats()
	s.generate_random_traits()
	s.work_cycles = randi_range(0, 20)
	s.primary_trait_discovered = s.work_cycles >= 3
	s.secondary_trait_discovered = s.work_cycles >= 6
	s.assigned_room_id = -1
	s.assigned_to_robot = false
	return s


# =============================================================================
# Property 19: Round-trip serializzazione/deserializzazione
# **Validates: Requirements 7.1, 7.2, 7.4, 7.5**
# =============================================================================

func test_roundtrip_resources():
	seed(190001)
	for i in range(ITERATIONS):
		GameState.resources = {
			"energia": randi_range(0, 9999),
			"leghe": randi_range(0, 9999),
			"dati": randi_range(0, 9999)
		}
		var original := GameState.resources.duplicate()

		var data: Dictionary = _sm.serialize_state()
		_sm.deserialize_state(data)

		assert_eq(GameState.resources["energia"], original["energia"],
			"Iter %d: energia should survive roundtrip" % [i])
		assert_eq(GameState.resources["leghe"], original["leghe"],
			"Iter %d: leghe should survive roundtrip" % [i])
		assert_eq(GameState.resources["dati"], original["dati"],
			"Iter %d: dati should survive roundtrip" % [i])


func test_roundtrip_staff():
	seed(190002)
	for i in range(ITERATIONS):
		GameState.staff = []
		var num_staff := randi_range(1, 5)
		for j in range(num_staff):
			GameState.staff.append(_random_staff(j))

		var original_count := GameState.staff.size()
		var original_roles: Array[int] = []
		var original_traits: Array[int] = []
		for s in GameState.staff:
			original_roles.append(s.role)
			original_traits.append(s.primary_trait)

		var data: Dictionary = _sm.serialize_state()
		_sm.deserialize_state(data)

		assert_eq(GameState.staff.size(), original_count,
			"Iter %d: staff count should survive roundtrip" % [i])
		for j in range(mini(GameState.staff.size(), original_count)):
			assert_eq(GameState.staff[j].role, original_roles[j],
				"Iter %d: staff role should survive roundtrip" % [i])
			assert_eq(GameState.staff[j].primary_trait, original_traits[j],
				"Iter %d: staff trait should survive roundtrip" % [i])


func test_roundtrip_graph():
	seed(190003)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		var graph: BaseGraph = GameState.base_graph

		var num_rooms := randi_range(2, 6)
		var room_types = RoomData.RoomType.values()
		for j in range(num_rooms):
			var room := RoomData.new()
			room.type = room_types[randi() % room_types.size()]
			room.level = randi_range(1, 5)
			room.hp = randi_range(10, 100)
			room.max_hp = 100
			room.position = Vector2i(randi_range(0, 10), randi_range(0, 10))
			graph.add_room(room)

		# Add some edges
		var num_edges := randi_range(1, num_rooms)
		for _j in range(num_edges):
			var from_id := randi_range(0, num_rooms - 1)
			var to_id := randi_range(0, num_rooms - 1)
			if from_id != to_id:
				var edge_type := "corridoio" if randi() % 2 == 0 else "cavo_energia"
				graph.add_edge(from_id, to_id, edge_type)

		var original_node_count := graph.nodes.size()
		var original_edge_count := graph.edges.size()
		var original_next_id := graph.next_id

		var data: Dictionary = _sm.serialize_state()
		_sm.deserialize_state(data)

		assert_eq(GameState.base_graph.nodes.size(), original_node_count,
			"Iter %d: node count should survive roundtrip" % [i])
		assert_eq(GameState.base_graph.edges.size(), original_edge_count,
			"Iter %d: edge count should survive roundtrip" % [i])
		assert_eq(GameState.base_graph.next_id, original_next_id,
			"Iter %d: next_id should survive roundtrip" % [i])


func test_roundtrip_robot():
	seed(190004)
	for i in range(ITERATIONS):
		var robot := RobotData.new()
		var archetypes = GameData.RobotArchetype.values()
		robot.archetype = archetypes[randi() % archetypes.size()]
		robot.attacco = randi_range(1, 30)
		robot.difesa = randi_range(1, 30)
		robot.velocita = randi_range(1, 30)
		robot.hp = randi_range(10, 200)
		robot.max_hp = 200
		robot.assigned_pilots = []
		var num_pilots := randi_range(0, 3)
		for j in range(num_pilots):
			robot.assigned_pilots.append(j)
		GameState.robot = robot

		var data: Dictionary = _sm.serialize_state()
		_sm.deserialize_state(data)

		assert_eq(GameState.robot.archetype, robot.archetype,
			"Iter %d: archetype should survive roundtrip" % [i])
		assert_eq(GameState.robot.attacco, robot.attacco,
			"Iter %d: attacco should survive roundtrip" % [i])
		assert_eq(GameState.robot.difesa, robot.difesa,
			"Iter %d: difesa should survive roundtrip" % [i])
		assert_eq(GameState.robot.velocita, robot.velocita,
			"Iter %d: velocita should survive roundtrip" % [i])
		assert_eq(GameState.robot.assigned_pilots.size(), num_pilots,
			"Iter %d: pilot count should survive roundtrip" % [i])


func test_roundtrip_armonia_diverbi():
	seed(190005)
	for i in range(ITERATIONS):
		GameState.armonia = randi_range(0, 100)
		GameState.combat_count = randi_range(0, 50)
		GameState.diverbi = []
		var num_diverbi := randi_range(0, 3)
		for _j in range(num_diverbi):
			GameState.diverbi.append({
				"staff_a_id": randi_range(0, 10),
				"staff_b_id": randi_range(0, 10),
				"cause": "test",
				"remaining_cycles": randi_range(1, 3)
			})

		var orig_armonia := GameState.armonia
		var orig_combat := GameState.combat_count
		var orig_diverbi_count := GameState.diverbi.size()

		var data: Dictionary = _sm.serialize_state()
		_sm.deserialize_state(data)

		assert_eq(GameState.armonia, orig_armonia,
			"Iter %d: armonia should survive roundtrip" % [i])
		assert_eq(GameState.combat_count, orig_combat,
			"Iter %d: combat_count should survive roundtrip" % [i])
		assert_eq(GameState.diverbi.size(), orig_diverbi_count,
			"Iter %d: diverbi count should survive roundtrip" % [i])
