# test_graph_properties.gd - Property tests per il grafo della base
# Feature: mecha-base-management, Property 7: Coerenza del grafo dopo costruzione
# Valida: Requisiti 2.6, 2.7, 9.2
extends GutTest

const ITERATIONS := 100
const EDGE_TYPES := ["corridoio", "cavo_energia"]


func _create_room(room_type: RoomData.RoomType = RoomData.RoomType.GENERATORE) -> RoomData:
	var room := RoomData.new()
	room.type = room_type
	room.level = 1
	return room


func _random_room_type() -> RoomData.RoomType:
	var types := [
		RoomData.RoomType.GENERATORE,
		RoomData.RoomType.LABORATORIO,
		RoomData.RoomType.HANGAR,
		RoomData.RoomType.ALLOGGI
	]
	return types[randi() % types.size()]


func _random_edge_type() -> String:
	return EDGE_TYPES[randi() % EDGE_TYPES.size()]


# Property 7.1: After adding an edge between two rooms, the graph must contain that edge
func test_edge_exists_after_construction():
	seed(12345)
	for i in range(ITERATIONS):
		var graph := BaseGraph.new()
		var room_a := _create_room(_random_room_type())
		var room_b := _create_room(_random_room_type())
		var id_a := graph.add_room(room_a)
		var id_b := graph.add_room(room_b)
		var edge_type := _random_edge_type()

		graph.add_edge(id_a, id_b, edge_type)

		var edges_a := graph.get_edges_for_node(id_a)
		var found := false
		for edge in edges_a:
			if edge["type"] == edge_type:
				if (edge["from"] == id_a and edge["to"] == id_b) or \
				   (edge["from"] == id_b and edge["to"] == id_a):
					found = true
					break
		assert_true(found,
			"Iteration %d: edge '%s' between %d and %d not found after construction" % [i, edge_type, id_a, id_b])


# Property 7.2: After adding an edge, both rooms must be neighbors of each other
func test_neighbors_after_edge_construction():
	seed(23456)
	for i in range(ITERATIONS):
		var graph := BaseGraph.new()
		var room_a := _create_room(_random_room_type())
		var room_b := _create_room(_random_room_type())
		var id_a := graph.add_room(room_a)
		var id_b := graph.add_room(room_b)
		var edge_type := _random_edge_type()

		graph.add_edge(id_a, id_b, edge_type)

		var neighbors_a := graph.get_neighbors(id_a)
		var neighbors_b := graph.get_neighbors(id_b)
		assert_true(id_b in neighbors_a,
			"Iteration %d: room %d not in neighbors of %d after adding '%s' edge" % [i, id_b, id_a, edge_type])
		assert_true(id_a in neighbors_b,
			"Iteration %d: room %d not in neighbors of %d after adding '%s' edge" % [i, id_a, id_b, edge_type])


# Property 7.3: After removing a room, no edges should reference that room (no orphan edges)
func test_no_orphan_edges_after_room_removal():
	seed(34567)
	for i in range(ITERATIONS):
		var graph := BaseGraph.new()
		# Create 2-5 rooms
		var num_rooms := randi_range(2, 5)
		var room_ids: Array[int] = []
		for _j in range(num_rooms):
			var room := _create_room(_random_room_type())
			room_ids.append(graph.add_room(room))

		# Add random edges between rooms
		var num_edges := randi_range(1, num_rooms * 2)
		for _j in range(num_edges):
			var from_idx := randi() % room_ids.size()
			var to_idx := randi() % room_ids.size()
			if from_idx != to_idx:
				graph.add_edge(room_ids[from_idx], room_ids[to_idx], _random_edge_type())

		# Remove a random room
		var remove_idx := randi() % room_ids.size()
		var removed_id: int = room_ids[remove_idx]
		graph.remove_room(removed_id)

		# Verify no edges reference the removed room
		for edge in graph.edges:
			assert_true(edge["from"] != removed_id,
				"Iteration %d: orphan edge 'from' references removed room %d" % [i, removed_id])
			assert_true(edge["to"] != removed_id,
				"Iteration %d: orphan edge 'to' references removed room %d" % [i, removed_id])


# Property 7.4: After any sequence of add/remove operations, all edges must reference existing nodes
func test_all_edges_reference_existing_nodes():
	seed(45678)
	for i in range(ITERATIONS):
		var graph := BaseGraph.new()
		var room_ids: Array[int] = []

		# Random sequence of operations
		var num_ops := randi_range(5, 15)
		for _j in range(num_ops):
			var op := randi() % 3  # 0=add_room, 1=add_edge, 2=remove_room
			match op:
				0:  # Add room
					var room := _create_room(_random_room_type())
					room_ids.append(graph.add_room(room))
				1:  # Add edge (only if at least 2 rooms exist)
					if room_ids.size() >= 2:
						var from_idx := randi() % room_ids.size()
						var to_idx := randi() % room_ids.size()
						if from_idx != to_idx:
							var from_id: int = room_ids[from_idx]
							var to_id: int = room_ids[to_idx]
							# Only add edge if both rooms still exist in graph
							if graph.nodes.has(from_id) and graph.nodes.has(to_id):
								graph.add_edge(from_id, to_id, _random_edge_type())
				2:  # Remove room (only if rooms exist)
					if room_ids.size() > 0:
						var idx := randi() % room_ids.size()
						var rid: int = room_ids[idx]
						if graph.nodes.has(rid):
							graph.remove_room(rid)

		# After all operations, verify graph coherence: all edges reference existing nodes
		for edge in graph.edges:
			assert_true(graph.nodes.has(edge["from"]),
				"Iteration %d: edge references non-existing 'from' node %d" % [i, edge["from"]])
			assert_true(graph.nodes.has(edge["to"]),
				"Iteration %d: edge references non-existing 'to' node %d" % [i, edge["to"]])


# --- Property 8: Rete energetica come raggiungibilità da generatori ---
# Valida: Requisiti 2.8, 2.9, 2.10

# Helper: BFS indipendente per calcolare la rete energetica attesa
func _bfs_energy_network(graph: BaseGraph) -> Array[int]:
	var expected: Array[int] = []
	var queue: Array[int] = []
	# Parti da tutti i generatori attivi
	for id in graph.nodes:
		var room: RoomData = graph.nodes[id]
		if room.type == RoomData.RoomType.GENERATORE and room.is_active:
			if id not in expected:
				expected.append(id)
				queue.append(id)
	# BFS solo via cavo_energia
	while queue.size() > 0:
		var current: int = queue.pop_front()
		for edge in graph.edges:
			var neighbor := -1
			if edge["from"] == current and edge["type"] == "cavo_energia":
				neighbor = edge["to"]
			elif edge["to"] == current and edge["type"] == "cavo_energia":
				neighbor = edge["from"]
			if neighbor != -1 and neighbor not in expected:
				expected.append(neighbor)
				queue.append(neighbor)
	return expected


# Property 8.1: Energy network must be exactly the set of rooms reachable from active generators via cavo_energia
# **Validates: Requirements 2.8**
func test_energy_network_reachability_from_generators():
	seed(55555)
	for i in range(ITERATIONS):
		var graph := BaseGraph.new()
		var room_ids: Array[int] = []
		# Create 3-8 rooms with random types
		var num_rooms := randi_range(3, 8)
		for _j in range(num_rooms):
			var room := _create_room(_random_room_type())
			room_ids.append(graph.add_room(room))

		# Add random edges (mix of corridoio and cavo_energia)
		var num_edges := randi_range(2, num_rooms * 2)
		for _j in range(num_edges):
			var from_idx := randi() % room_ids.size()
			var to_idx := randi() % room_ids.size()
			if from_idx != to_idx:
				graph.add_edge(room_ids[from_idx], room_ids[to_idx], _random_edge_type())

		# Compute expected via independent BFS
		var expected := _bfs_energy_network(graph)
		var actual := graph.get_energy_network()

		# Sort both for comparison
		expected.sort()
		actual.sort()

		assert_eq(actual, expected,
			"Iteration %d: energy network mismatch. Expected %s, got %s" % [i, expected, actual])


# Property 8.2: Rooms NOT in the energy network must have production disabled (is_connected_to_energy returns false)
# **Validates: Requirements 2.9**
func test_disconnected_rooms_not_in_energy_network():
	seed(66666)
	for i in range(ITERATIONS):
		var graph := BaseGraph.new()
		var room_ids: Array[int] = []
		# Create 3-8 rooms
		var num_rooms := randi_range(3, 8)
		for _j in range(num_rooms):
			var room := _create_room(_random_room_type())
			room_ids.append(graph.add_room(room))

		# Add some cavo_energia edges (not all rooms will be connected)
		var num_cables := randi_range(0, num_rooms - 1)
		for _j in range(num_cables):
			var from_idx := randi() % room_ids.size()
			var to_idx := randi() % room_ids.size()
			if from_idx != to_idx:
				graph.add_edge(room_ids[from_idx], room_ids[to_idx], "cavo_energia")

		# Also add some corridoio edges (should NOT affect energy network)
		var num_corridors := randi_range(0, num_rooms - 1)
		for _j in range(num_corridors):
			var from_idx := randi() % room_ids.size()
			var to_idx := randi() % room_ids.size()
			if from_idx != to_idx:
				graph.add_edge(room_ids[from_idx], room_ids[to_idx], "corridoio")

		var network := graph.get_energy_network()

		# Every room NOT in the network must return false for is_connected_to_energy
		for rid in room_ids:
			if rid not in network:
				assert_false(graph.is_connected_to_energy(rid),
					"Iteration %d: room %d not in network but is_connected_to_energy returned true" % [i, rid])
			else:
				assert_true(graph.is_connected_to_energy(rid),
					"Iteration %d: room %d in network but is_connected_to_energy returned false" % [i, rid])


# Property 8.3: After removing a cavo_energia, the energy network must be recalculated correctly
# **Validates: Requirements 2.10**
func test_energy_network_recalculated_after_cable_removal():
	seed(77777)
	for i in range(ITERATIONS):
		var graph := BaseGraph.new()
		var room_ids: Array[int] = []
		# Create 3-6 rooms, ensure at least one generator
		var gen_room := _create_room(RoomData.RoomType.GENERATORE)
		room_ids.append(graph.add_room(gen_room))
		var num_extra := randi_range(2, 5)
		for _j in range(num_extra):
			var room := _create_room(_random_room_type())
			room_ids.append(graph.add_room(room))

		# Add several cavo_energia edges to form a connected energy network
		var cable_edges: Array[Dictionary] = []
		var num_cables := randi_range(2, room_ids.size() * 2)
		for _j in range(num_cables):
			var from_idx := randi() % room_ids.size()
			var to_idx := randi() % room_ids.size()
			if from_idx != to_idx:
				graph.add_edge(room_ids[from_idx], room_ids[to_idx], "cavo_energia")
				cable_edges.append({"from": room_ids[from_idx], "to": room_ids[to_idx]})

		# Skip if no cables were added
		if cable_edges.size() == 0:
			continue

		# Pick a random cable to remove
		var remove_idx := randi() % cable_edges.size()
		var cable_to_remove: Dictionary = cable_edges[remove_idx]
		graph.remove_edge(cable_to_remove["from"], cable_to_remove["to"], "cavo_energia")

		# After removal, verify the network matches independent BFS
		var expected := _bfs_energy_network(graph)
		var actual := graph.get_energy_network()

		expected.sort()
		actual.sort()

		assert_eq(actual, expected,
			"Iteration %d: energy network after cable removal mismatch. Expected %s, got %s" % [i, expected, actual])
