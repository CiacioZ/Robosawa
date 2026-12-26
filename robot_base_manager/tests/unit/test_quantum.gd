# test_quantum.gd - Unit test della Tesi Quantistica (GDD §1.1)
# Anomalie (stanze che si scambiano di posto, gravità invertita), Stabilizzatori,
# oscillazione dell'energia e Salto temporale in combattimento.
extends GutTest

var _qm: QuantumManager
var _bm: BaseManager
var _sm: StaffManager

## Estrazione che non provoca anomalie.
const CALM := [0.999]


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.QUANTISTICA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_sm = StaffManager.new()
	add_child_autofree(_sm)
	_qm = QuantumManager.new()
	add_child_autofree(_qm)


func _room(id: int) -> RoomData:
	return GameState.base_graph.nodes[id]


# --- Stabilizzatori ---

func test_stabilizers_reduce_anomalies_and_spread():
	assert_almost_eq(QuantumManager.anomaly_chance(), QuantumManager.ANOMALY_CHANCE, 0.001)
	assert_almost_eq(QuantumManager.energy_spread(), QuantumManager.BASE_SPREAD, 0.001)
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	var stab := _bm.build_room(RoomData.RoomType.STABILIZZATORE, Vector2i.ZERO, gen)
	assert_almost_eq(QuantumManager.anomaly_chance(), 0.04, 0.001)
	assert_almost_eq(QuantumManager.energy_spread(), 0.4, 0.001)
	_room(stab).level = 5
	assert_almost_eq(QuantumManager.anomaly_chance(), QuantumManager.MIN_ANOMALY_CHANCE, 0.001, "Never zero")
	assert_almost_eq(QuantumManager.energy_spread(), QuantumManager.MIN_SPREAD, 0.001)
	_room(stab).powered = false
	assert_almost_eq(QuantumManager.anomaly_chance(), QuantumManager.ANOMALY_CHANCE, 0.001, "Dark stabilizer does nothing")


func test_energy_factor_stays_in_stabilized_range():
	var rm := ResourceManager.new()
	add_child_autofree(rm)
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	_bm.build_room(RoomData.RoomType.STABILIZZATORE, Vector2i.ZERO, gen)
	seed(3)
	for i in range(50):
		rm._process(ResourceManager.BASE_PRODUCTION_INTERVAL)
		assert_between(rm.quantum_factor, 0.6, 1.4)


# --- Anomalie ---

func test_no_anomaly_with_high_roll():
	_bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	assert_eq(_qm.on_cycle(CALM.duplicate())["anomaly"], -1)


func test_teleport_swaps_rooms_with_their_staff():
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i(0, 0))
	var lab := _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i(1, 0), gen)
	var quarters := _bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i(2, 0), lab)
	var tech := _sm.recruit("TECNICO_LABORATORIO")
	_sm.assign_to_room(tech, lab)
	var lab_room := _room(lab)
	var quarters_room := _room(quarters)

	QuantumManager.swap_rooms(lab, quarters)
	assert_eq(_room(quarters), lab_room, "The lab now sits where the quarters were")
	assert_eq(lab_room.id, quarters)
	assert_eq(lab_room.position, Vector2i(2, 0))
	assert_eq(tech.assigned_room_id, quarters, "Staff follows its room")
	assert_true(tech.id in lab_room.assigned_staff)
	# I collegamenti restano al posto: ora è gli Alloggi a stare accanto al Generatore
	assert_true(lab in GameState.base_graph.get_neighbors(gen, "corridoio"))
	assert_eq(_room(lab), quarters_room)


func test_anomaly_rolls_pick_the_kind():
	_bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO, 0)
	var report := _qm.on_cycle([0.0, 0.0])
	assert_eq(report["anomaly"], QuantumManager.Anomaly.TELETRASPORTO)
	assert_string_contains(report["text"], "scambiati di posto")
	report = _qm.on_cycle([0.0, 0.9])
	assert_eq(report["anomaly"], QuantumManager.Anomaly.GRAVITA)
	assert_eq(GameState.gravity_cycles, QuantumManager.GRAVITY_CYCLES)


func test_teleport_swaps_only_rooms_of_the_same_width():
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)   # 2 caselle
	_bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO, gen)        # 3
	_bm.build_room(RoomData.RoomType.HANGAR, Vector2i.ZERO, gen)             # 2, ma alto 3 piani
	assert_eq(QuantumManager.swappable_pairs(), [], "Nothing fits in another room's place")
	var report := _qm.on_cycle([0.0, 0.0])
	assert_eq(report["anomaly"], QuantumManager.Anomaly.GRAVITA, "No teleport without a pair")
	var quarters := _bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO, gen)
	assert_eq(QuantumManager.swappable_pairs(), [[gen, quarters]])


func test_gravity_tires_staff_and_slows_scramble():
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	var quarters := _bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO, gen)
	_bm.build_room(RoomData.RoomType.HANGAR, Vector2i.ZERO, quarters)
	var pilot := _sm.recruit("PILOTA")
	_sm.assign_to_robot(pilot)
	var normal: float = ScrambleTime.compute()["seconds"]
	GameState.gravity_cycles = QuantumManager.GRAVITY_CYCLES
	assert_almost_eq(ScrambleTime.compute()["seconds"], normal * QuantumManager.GRAVITY_SCRAMBLE, 0.001)
	_qm.on_cycle(CALM.duplicate())
	assert_eq(pilot.stanchezza, QuantumManager.GRAVITY_FATIGUE)
	assert_eq(GameState.gravity_cycles, QuantumManager.GRAVITY_CYCLES - 1)
	GameState.energy_type = GameData.EnergyType.NUCLEARE
	assert_false(QuantumManager.is_gravity_inverted(), "Only with Quantistica")


func test_other_theses_have_no_anomalies():
	_bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	GameState.energy_type = GameData.EnergyType.FOTONICA
	assert_eq(_qm.on_cycle([0.0, 0.0])["anomaly"], -1)


# --- Salto temporale ---

func test_time_jump_restores_last_hit_once():
	var cm := CombatManager.new()
	add_child_autofree(cm)
	_bm.build_room(RoomData.RoomType.HANGAR, Vector2i.ZERO)
	for i in range(2):
		_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO)
	for i in range(3):
		var p := _sm.recruit("PILOTA")
		p.stats = { "attacco": 5, "difesa": 5, "tecnica": 5 }
		_sm.assign_to_robot(p)
	assert_true(cm.start_combat())
	cm._transition_to_robot()
	cm.boss["hp"] = 100000
	var hit := cm.resolve_robot_turn("maglio_perforante")
	var hp_after_hit := GameState.robot.hp
	var jump := cm.resolve_robot_turn("salto_temporale")
	assert_eq(jump["restored"], hit["taken"])
	assert_eq(GameState.robot.hp, hp_after_hit + hit["taken"], "Damage undone, no counterattack")
	assert_eq(cm.resolve_robot_turn("salto_temporale")["outcome"], "time_jump_unavailable", "Once per combat")


func test_stabilizer_is_the_thesis_room():
	assert_eq(GameData.THESIS_ROOMS[GameData.EnergyType.QUANTISTICA], RoomData.RoomType.STABILIZZATORE)


# --- Sfasamento nella Sortita ---

func test_phasing_lets_enemy_shots_through():
	_bm.build_room(RoomData.RoomType.HANGAR, Vector2i.ZERO)
	for i in range(2):
		_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO)
	for i in range(3):
		var p := _sm.recruit("PILOTA")
		p.stats = { "attacco": 1, "difesa": 5, "tecnica": 1 }
		_sm.assign_to_robot(p)
	var cm := CombatManager.new()
	add_child_autofree(cm)
	seed(4)
	assert_true(cm.start_combat())
	var phased := 0
	var shots := 0
	for turn in 8:
		for enemy in cm.enemies:
			enemy["hp"] = 100000   # nessuno muore: sparano sempre in tre
		for nav in cm.navicelle:
			nav["hp"] = 100000
		var result := cm.resolve_shooter_turn("difendi")
		phased += result["phased"]
		shots += CombatManager.WAVE_SIZE if not result["initiative"] else 0
	assert_gt(phased, 0, "Some enemy shots phase through")
	assert_lt(phased, shots, "Not all of them")
	GameState.energy_type = GameData.EnergyType.NUCLEARE
	assert_eq(cm.resolve_shooter_turn("difendi")["phased"], 0, "Only Quantistica phases")
