# test_scramble_time.gd - Unit test dello Scramble Time (GDD §2.2)
# Posizione dei Piloti all'allarme, tempo lungo il percorso più rapido fino all'Hangar,
# ostacoli, zone Verde/Gialla/Rossa e loro effetti sul combattimento.
# Scale, ascensori e corridoi nella sezione sono in test_section_view.gd.
extends GutTest

var _bm: BaseManager
var _sm: StaffManager
var _cm: CombatManager


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.XENOBIOLOGIA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_sm = StaffManager.new()
	add_child_autofree(_sm)
	_cm = CombatManager.new()
	add_child_autofree(_cm)


## Catena di stanze collegate da corridoio e cavo: ognuna alla precedente.
func _chain(types: Array) -> Array[int]:
	var ids: Array[int] = []
	for t in types:
		ids.append(_bm.build_room(t, Vector2i.ZERO, ids[-1] if not ids.is_empty() else -1))
	return ids


func _pilot_on_robot(room_id: int = -1) -> StaffData:
	var p := _sm.recruit("PILOTA")
	_sm.assign_to_robot(p)
	if room_id != -1:
		_sm.assign_to_room(p, room_id)
	return p


# --- Assegnazioni ---

func test_robot_pilot_can_also_stay_in_a_room():
	var ids := _chain([RoomData.RoomType.ALLOGGI, RoomData.RoomType.LABORATORIO])
	var p := _pilot_on_robot()
	assert_true(_sm.assign_to_room(p, ids[1]))
	assert_true(p.assigned_to_robot, "Assigning a room keeps the pilot in the crew")
	assert_eq(p.assigned_room_id, ids[1])
	assert_true(p.id in GameState.robot.assigned_pilots)

	var q := _sm.recruit("PILOTA")
	_sm.assign_to_room(q, ids[1])
	_sm.assign_to_robot(q)
	assert_eq(q.assigned_room_id, ids[1], "Joining the crew keeps the room")

	_sm.unassign(p)
	assert_false(p.assigned_to_robot)
	assert_eq(p.assigned_room_id, -1)
	assert_false(p.id in GameState.base_graph.nodes[ids[1]].assigned_staff)


# --- Tempo ---

func test_travel_time_walks_through_the_rooms():
	# Alloggi (2 caselle) — Laboratorio (3) — Generatore (2) — Hangar (2), collegati da porte
	var ids := _chain([RoomData.RoomType.ALLOGGI, RoomData.RoomType.LABORATORIO,
		RoomData.RoomType.GENERATORE, RoomData.RoomType.HANGAR])
	var hangar := ids[3]
	assert_eq(ScrambleTime.travel_time(hangar, hangar), ScrambleTime.BOARDING_SECONDS, "Already in the Hangar")
	# Da centro a centro: 1 + 1 caselle, 2 s ciascuna, più 10 s per salire in cabina
	assert_eq(ScrambleTime.travel_time(ids[2], hangar), 14.0)
	# 2.5 + 2.5 + 2 caselle in più
	assert_eq(ScrambleTime.travel_time(ids[0], hangar), 24.0)


func test_pilot_without_room_starts_from_nearest_quarters():
	var ids := _chain([RoomData.RoomType.ALLOGGI, RoomData.RoomType.LABORATORIO, RoomData.RoomType.HANGAR,
		RoomData.RoomType.ALLOGGI])
	var p := _pilot_on_robot()
	assert_eq(ScrambleTime.start_room(p, ids[2]), ids[3], "Closest quarters to the Hangar")
	_sm.assign_to_room(p, ids[1])
	assert_eq(ScrambleTime.start_room(p, ids[2]), ids[1], "Assigned room wins")


func test_obstacles_slow_down():
	var ids := _chain([RoomData.RoomType.ALLOGGI, RoomData.RoomType.LABORATORIO, RoomData.RoomType.HANGAR])
	var base_time := ScrambleTime.travel_time(ids[0], ids[2])
	# Corridoio danneggiato
	for edge in GameState.base_graph.edges:
		if edge["type"] == "corridoio" and edge["from"] == ids[0]:
			edge["hp"] -= 5
	assert_eq(ScrambleTime.travel_time(ids[0], ids[2]), base_time + ScrambleTime.OBSTACLE_SECONDS)
	# Stanza attraversata al buio
	GameState.base_graph.nodes[ids[1]].powered = false
	assert_eq(ScrambleTime.travel_time(ids[0], ids[2]), base_time + 2 * ScrambleTime.OBSTACLE_SECONDS)


func test_unreachable_is_red():
	var ids := _chain([RoomData.RoomType.ALLOGGI, RoomData.RoomType.HANGAR])
	GameState.base_graph.remove_edge(ids[0], ids[1], "corridoio")
	assert_eq(ScrambleTime.travel_time(ids[0], ids[1]), ScrambleTime.UNREACHABLE)
	assert_eq(ScrambleTime.zone_for(ScrambleTime.UNREACHABLE), ScrambleTime.Zone.ROSSA)


func test_zone_thresholds():
	assert_eq(ScrambleTime.zone_for(29.0), ScrambleTime.Zone.VERDE)
	assert_eq(ScrambleTime.zone_for(30.0), ScrambleTime.Zone.GIALLA)
	assert_eq(ScrambleTime.zone_for(60.0), ScrambleTime.Zone.GIALLA)
	assert_eq(ScrambleTime.zone_for(61.0), ScrambleTime.Zone.ROSSA)


func test_slowest_pilot_counts():
	var ids := _chain([RoomData.RoomType.ALLOGGI, RoomData.RoomType.LABORATORIO,
		RoomData.RoomType.GENERATORE, RoomData.RoomType.HANGAR])
	_pilot_on_robot(ids[3])   # già nell'Hangar: 10 s
	_pilot_on_robot(ids[0])   # dagli Alloggi: 24 s
	var scramble := ScrambleTime.compute()
	assert_eq(scramble["seconds"], 24.0)
	assert_eq(scramble["zone"], ScrambleTime.Zone.VERDE)
	assert_eq(scramble["pilots"].size(), 2)


# --- Effetti sul combattimento ---

func _start_combat_with(zone: int) -> void:
	var ids := _chain([RoomData.RoomType.HANGAR, RoomData.RoomType.ALLOGGI, RoomData.RoomType.ALLOGGI])
	for i in range(3):
		var p := _pilot_on_robot(ids[0])
		p.stats = { "attacco": 5, "difesa": 5, "tecnica": 5 }
	# Nemico generico: i Veloci tolgono l'iniziativa e la famiglia è estratta a caso
	GameState.next_enemy = {}
	assert_true(_cm.start_combat(zone))


func test_green_zone_gives_initiative():
	_start_combat_with(ScrambleTime.Zone.VERDE)
	# Nemici resistenti: il primo turno non deve chiudere la Sortita (risultato non casuale)
	for enemy in _cm.enemies:
		enemy["hp"] = 1000
	var first := _cm.resolve_shooter_turn("attacca")
	assert_true(first["initiative"])
	assert_eq(first["taken"], 0, "No enemy response on the first turn")
	var second := _cm.resolve_shooter_turn("attacca")
	assert_false(second["initiative"])
	assert_gt(second["taken"], 0, "Enemies fire from the second turn")


func test_red_zone_starts_cold():
	_start_combat_with(ScrambleTime.Zone.ROSSA)
	for nav in _cm.navicelle:
		assert_eq(nav["hp"], int(nav["max_hp"] * CombatManager.COLD_SHIELDS), "Shields at 50%")
	var turn := _cm.resolve_shooter_turn("attacca")
	assert_true(turn["cold"])


func test_red_zone_fires_weaker_than_neutral():
	seed(5)
	_start_combat_with(-1)
	var neutral: int = _cm.resolve_shooter_turn("attacca")["dealt"]
	_cm.current_phase = CombatManager.CombatPhase.NONE
	seed(5)
	assert_true(_cm.start_combat(ScrambleTime.Zone.ROSSA))
	var cold: int = _cm.resolve_shooter_turn("attacca")["dealt"]
	assert_lt(cold, neutral, "Weapons not charged")
