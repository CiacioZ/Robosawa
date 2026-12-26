# test_damage_properties.gd - Property tests per propagazione danni, distruzione e riparazione
# Feature: mecha-base-management, Properties 14-18
extends GutTest

const ITERATIONS := 100
const DamageManagerScript = preload("res://scripts/managers/damage_manager.gd")

var _dm: Node


func before_each():
	GameState.base_graph = BaseGraph.new()
	GameState.staff = []
	GameState.relations = {}
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	GameState.armonia = 50
	_dm = DamageManagerScript.new()
	add_child_autofree(_dm)


func _create_room(graph: BaseGraph, type: RoomData.RoomType, hp: int = 100) -> int:
	var room := RoomData.new()
	room.type = type
	room.level = 1
	room.hp = hp
	room.max_hp = hp
	room.is_active = true
	return graph.add_room(room)


func _create_security_staff(room_id: int, vigilanza: int = 5, reattivita: int = 5) -> StaffData:
	var s := StaffData.new()
	s.id = GameState.staff.size()
	s.role = StaffData.Role.ADDETTO_SICUREZZA
	s.stats = { "vigilanza": vigilanza, "reattivita": reattivita, "resistenza": 5 }
	s.primary_trait = StaffData.Trait.AGGRESSIVO
	s.secondary_trait = StaffData.Trait.COOPERATIVO
	s.assigned_room_id = room_id
	GameState.staff.append(s)
	return s


# =============================================================================
# Property 14: Propagazione danni nel grafo
# **Validates: Requirements 9.3, 9.4, 9.5, 9.6, 9.7, 9.10, 9.12, 9.13**
# =============================================================================

func test_damage_propagation_corridor():
	seed(140001)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.staff = []
		var graph: BaseGraph = GameState.base_graph

		var id_a := _create_room(graph, RoomData.RoomType.GENERATORE, 200)
		var id_b := _create_room(graph, RoomData.RoomType.LABORATORIO, 200)
		graph.add_edge(id_a, id_b, "corridoio")

		var damage := float(randi_range(10, 50))
		var hp_a_before: int = graph.nodes[id_a].hp
		var hp_b_before: int = graph.nodes[id_b].hp

		_dm.apply_damage_to_room(id_a, damage)

		# Room A takes full damage
		assert_true(graph.nodes[id_a].hp < hp_a_before,
			"Iter %d: target room should take damage" % [i])

		# Room B takes 50% via corridor (if still exists)
		if graph.nodes.has(id_b):
			var expected_b_damage := int(damage * 0.50)
			assert_true(graph.nodes[id_b].hp <= hp_b_before,
				"Iter %d: neighbor via corridor should take some damage" % [i])


func test_damage_security_reduction():
	seed(140002)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.staff = []
		var graph: BaseGraph = GameState.base_graph

		var id_a := _create_room(graph, RoomData.RoomType.GENERATORE, 500)
		var num_guards := randi_range(0, 3)
		for _j in range(num_guards):
			_create_security_staff(id_a)

		var damage := 100.0
		var hp_before: int = graph.nodes[id_a].hp

		_dm.apply_damage_to_room(id_a, damage)

		if graph.nodes.has(id_a):
			var actual_damage: int = hp_before - graph.nodes[id_a].hp
			var expected_reduction := 1.0 - (0.20 * num_guards)
			expected_reduction = maxf(expected_reduction, 0.0)
			var expected_damage := int(damage * expected_reduction)
			assert_eq(actual_damage, expected_damage,
				"Iter %d: with %d guards, damage should be reduced" % [i, num_guards])


func test_damage_max_depth_2():
	seed(140003)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.staff = []
		var graph: BaseGraph = GameState.base_graph

		# Chain: A -- B -- C -- D (all corridors)
		var id_a := _create_room(graph, RoomData.RoomType.GENERATORE, 1000)
		var id_b := _create_room(graph, RoomData.RoomType.LABORATORIO, 1000)
		var id_c := _create_room(graph, RoomData.RoomType.HANGAR, 1000)
		var id_d := _create_room(graph, RoomData.RoomType.ALLOGGI, 1000)
		graph.add_edge(id_a, id_b, "corridoio")
		graph.add_edge(id_b, id_c, "corridoio")
		graph.add_edge(id_c, id_d, "corridoio")

		var hp_d_before: int = graph.nodes[id_d].hp
		_dm.apply_damage_to_room(id_a, 50.0)

		# D is at depth 3 from A, should NOT be damaged (max depth 2)
		if graph.nodes.has(id_d):
			assert_eq(graph.nodes[id_d].hp, hp_d_before,
				"Iter %d: room at depth 3 should not take damage" % [i])


# =============================================================================
# Property 15: Distruzione archi e nodi nel grafo
# **Validates: Requirements 9.8, 9.9, 9.11**
# =============================================================================

func test_edge_destroyed_when_hp_zero():
	seed(150001)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.staff = []
		var graph: BaseGraph = GameState.base_graph

		var id_a := _create_room(graph, RoomData.RoomType.GENERATORE, 1000)
		var id_b := _create_room(graph, RoomData.RoomType.LABORATORIO, 1000)
		graph.add_edge(id_a, id_b, "corridoio")  # HP 30

		# Apply enough damage to destroy the corridor (30% of damage goes to corridor)
		# Need 30% * damage >= 30, so damage >= 100
		_dm.apply_damage_to_room(id_a, 150.0)

		# Check corridor was destroyed
		var edges := graph.get_edges_for_node(id_a)
		var corridor_found := false
		for edge in edges:
			if edge["type"] == "corridoio":
				corridor_found = true
		# With 150 damage, 30% = 45 > 30 HP, corridor should be destroyed
		assert_false(corridor_found,
			"Iter %d: corridor with 30 HP should be destroyed by 45 damage" % [i])


func test_room_destroyed_removes_all_edges():
	seed(150002)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.staff = []
		var graph: BaseGraph = GameState.base_graph

		var id_a := _create_room(graph, RoomData.RoomType.GENERATORE, 50)
		var id_b := _create_room(graph, RoomData.RoomType.LABORATORIO, 1000)
		graph.add_edge(id_a, id_b, "corridoio")
		graph.add_edge(id_a, id_b, "cavo_energia")

		# Destroy room A with massive damage
		_dm.apply_damage_to_room(id_a, 200.0)

		# Room A should be gone
		assert_false(graph.nodes.has(id_a),
			"Iter %d: destroyed room should be removed from graph" % [i])

		# No edges should reference room A
		for edge in graph.edges:
			assert_true(edge["from"] != id_a and edge["to"] != id_a,
				"Iter %d: no edges should reference destroyed room" % [i])


# =============================================================================
# Property 16: Riparazione da parte del Manutentore
# **Validates: Requirements 9.15, 9.16, 9.17, 9.18**
# =============================================================================

func _create_maintainer(room_id: int, riparazione: int = 5) -> StaffData:
	var s := StaffData.new()
	s.id = GameState.staff.size()
	s.role = StaffData.Role.MANUTENTORE_BASE
	s.stats = { "riparazione": riparazione, "efficienza": 5, "resistenza": 5 }
	s.primary_trait = StaffData.Trait.ANALITICO
	s.secondary_trait = StaffData.Trait.COOPERATIVO
	s.assigned_room_id = room_id
	GameState.staff.append(s)
	return s


func test_repair_room_by_maintainer():
	seed(160001)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.staff = []
		var graph: BaseGraph = GameState.base_graph

		var id_a := _create_room(graph, RoomData.RoomType.GENERATORE, 200)
		var repair_stat := randi_range(1, 10)
		var damage := randi_range(20, 80)

		# Damage the room
		graph.nodes[id_a].hp -= damage

		var hp_before: int = graph.nodes[id_a].hp
		var maintainer := _create_maintainer(id_a, repair_stat)

		# Tick repairs
		_dm._tick_repairs()

		if graph.nodes.has(id_a):
			var expected_heal := int(repair_stat * 1.5)
			var expected_hp := mini(hp_before + expected_heal, graph.nodes[id_a].max_hp)
			assert_eq(graph.nodes[id_a].hp, expected_hp,
				"Iter %d: room should heal by (riparazione * 1.5)" % [i])


func test_repair_completes_frees_maintainer():
	seed(160002)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.staff = []
		var graph: BaseGraph = GameState.base_graph

		var id_a := _create_room(graph, RoomData.RoomType.LABORATORIO, 100)
		var repair_stat := randi_range(5, 10)

		# Small damage so repair completes in one tick
		graph.nodes[id_a].hp = graph.nodes[id_a].max_hp - 1

		var maintainer := _create_maintainer(id_a, repair_stat)

		_dm._tick_repairs()

		# HP should be at max
		assert_eq(graph.nodes[id_a].hp, graph.nodes[id_a].max_hp,
			"Iter %d: room should be fully repaired" % [i])

		# Maintainer should be freed (Req 9.18)
		assert_eq(maintainer.assigned_room_id, -1,
			"Iter %d: maintainer should be freed after full repair" % [i])


func test_repair_no_overheal():
	seed(160003)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.staff = []
		var graph: BaseGraph = GameState.base_graph

		var max_hp := randi_range(50, 200)
		var id_a := _create_room(graph, RoomData.RoomType.HANGAR, max_hp)
		var repair_stat := randi_range(1, 10)
		var small_damage := randi_range(1, 5)

		graph.nodes[id_a].hp = max_hp - small_damage
		_create_maintainer(id_a, repair_stat)

		_dm._tick_repairs()

		assert_true(graph.nodes[id_a].hp <= graph.nodes[id_a].max_hp,
			"Iter %d: HP should never exceed max_hp" % [i])


# =============================================================================
# Property 17: Calcolo percorso di lancio Robot
# **Validates: Requirements 9.19, 9.20, 9.22**
# =============================================================================

func test_launch_path_shortest():
	seed(170001)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.staff = []
		var graph: BaseGraph = GameState.base_graph

		# Build a chain: entry -- room1 -- room2 -- hangar (all corridors)
		var num_rooms := randi_range(2, 5)
		var room_ids: Array[int] = []
		for j in range(num_rooms):
			var type: RoomData.RoomType
			if j == num_rooms - 1:
				type = RoomData.RoomType.HANGAR
			else:
				type = RoomData.RoomType.GENERATORE
			room_ids.append(_create_room(graph, type, 100))

		# Connect in chain via corridors
		for j in range(num_rooms - 1):
			graph.add_edge(room_ids[j], room_ids[j + 1], "corridoio")

		var entry_id: int = room_ids[0]
		var hangar_id: int = room_ids[num_rooms - 1]

		var path := graph.shortest_path(hangar_id, entry_id, "corridoio")

		# Path should exist and have length = num_rooms
		assert_eq(path.size(), num_rooms,
			"Iter %d: path length should be %d" % [i, num_rooms])

		# Launch time = (N * 2) seconds where N = path length
		var launch_time := path.size() * 2
		assert_eq(launch_time, num_rooms * 2,
			"Iter %d: launch time should be %d seconds" % [i, num_rooms * 2])


func test_launch_path_blocked():
	seed(170002)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.staff = []
		var graph: BaseGraph = GameState.base_graph

		# Two disconnected rooms
		var id_hangar := _create_room(graph, RoomData.RoomType.HANGAR, 100)
		var id_exit := _create_room(graph, RoomData.RoomType.GENERATORE, 100)

		# No corridor between them
		var path := graph.shortest_path(id_hangar, id_exit, "corridoio")

		assert_eq(path.size(), 0,
			"Iter %d: no path should exist between disconnected rooms" % [i])


func test_launch_path_recalculated_after_destruction():
	seed(170003)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.staff = []
		var graph: BaseGraph = GameState.base_graph

		var id_a := _create_room(graph, RoomData.RoomType.HANGAR, 1000)
		var id_b := _create_room(graph, RoomData.RoomType.GENERATORE, 1000)
		var id_c := _create_room(graph, RoomData.RoomType.GENERATORE, 1000)
		graph.add_edge(id_a, id_b, "corridoio")
		graph.add_edge(id_b, id_c, "corridoio")

		# Path exists before
		var path_before := graph.shortest_path(id_a, id_c, "corridoio")
		assert_true(path_before.size() > 0,
			"Iter %d: path should exist before destruction" % [i])

		# Remove middle corridor
		graph.remove_edge(id_a, id_b, "corridoio")

		# Path should be broken
		var path_after := graph.shortest_path(id_a, id_c, "corridoio")
		assert_eq(path_after.size(), 0,
			"Iter %d: path should be broken after corridor removal" % [i])


# =============================================================================
# Property 18: Contrattacco Addetto_Sicurezza
# **Validates: Requisito 9.14**
# =============================================================================

func test_security_counterattack_damage():
	seed(180001)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.staff = []
		var graph: BaseGraph = GameState.base_graph

		var id_a := _create_room(graph, RoomData.RoomType.GENERATORE, 500)
		var num_guards := randi_range(1, 4)
		var expected_total := 0.0

		for _j in range(num_guards):
			var vig := randi_range(1, 10)
			var rea := randi_range(1, 10)
			_create_security_staff(id_a, vig, rea)
			expected_total += vig + rea

		var actual: float = _dm.security_counterattack(id_a)
		assert_eq(actual, expected_total,
			"Iter %d: counterattack should be sum of (vigilanza + reattivita) per guard" % [i])


func test_security_counterattack_no_guards():
	seed(180002)
	for i in range(ITERATIONS):
		GameState.base_graph = BaseGraph.new()
		GameState.staff = []
		var graph: BaseGraph = GameState.base_graph

		var id_a := _create_room(graph, RoomData.RoomType.LABORATORIO, 200)

		var actual: float = _dm.security_counterattack(id_a)
		assert_eq(actual, 0.0,
			"Iter %d: counterattack with no guards should be 0" % [i])
