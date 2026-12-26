# test_wellbeing.gd - Unit test di Salute, Stanchezza e Stress del personale (GDD §4.1)
# Effetto delle stanze (Alloggi, Bar, Infermeria, lavoro), eventi che stressano e
# feriscono, e conseguenze su produzione, combattimento e Sanità Mentale.
extends GutTest

var _wm: WellbeingManager
var _bm: BaseManager
var _sm: StaffManager


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.XENOBIOLOGIA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_wm = WellbeingManager.new()
	add_child_autofree(_wm)
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_sm = StaffManager.new()
	add_child_autofree(_sm)
	# Capienza per reclutare
	for i in range(3):
		_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO)


func _staff_in(room_type: RoomData.RoomType, role: String = "PILOTA") -> StaffData:
	var room_id := _bm.build_room(room_type, Vector2i.ZERO)
	var s := _sm.recruit(role)
	assert_true(_sm.assign_to_room(s, room_id), "Assign %s to %d" % [role, room_type])
	s.salute = 50
	s.stanchezza = 50
	s.stress = 50
	return s


# --- Effetto delle stanze ---

func test_rooms_change_states():
	var rest := _staff_in(RoomData.RoomType.ALLOGGI)
	var bar := _staff_in(RoomData.RoomType.BAR)
	var infirmary := _staff_in(RoomData.RoomType.INFERMERIA)
	var worker := _staff_in(RoomData.RoomType.LABORATORIO)
	var idle := _sm.recruit("PILOTA")
	idle.stanchezza = 50
	GameState.armonia = 50
	_wm.on_cycle(true)
	assert_eq(rest.stanchezza, 50 - WellbeingManager.REST_QUARTERS, "Alloggi: rest")
	assert_eq(rest.salute, 50 + WellbeingManager.REST_HEALING, "Alloggi: slow healing")
	assert_eq(idle.salute, 100, "Already healthy")
	assert_eq(worker.salute, 50, "Working does not heal")
	assert_eq(bar.stress, 50 - WellbeingManager.BAR_RELIEF, "Bar: less stress")
	assert_eq(infirmary.salute, 50 + WellbeingManager.INFIRMARY_HEALING, "Infermeria: healing")
	assert_eq(worker.stanchezza, 50 + WellbeingManager.WORK_FATIGUE, "Work: fatigue")
	assert_eq(idle.stanchezza, 50 - WellbeingManager.REST_IDLE, "No room: light rest")


func test_care_rooms_need_power():
	var s := _staff_in(RoomData.RoomType.INFERMERIA)
	GameState.base_graph.nodes[s.assigned_room_id].powered = false
	_wm.on_cycle(true)
	assert_eq(s.salute, 50, "Dark infirmary does not heal")


func test_every_role_can_use_care_rooms():
	for role in ["TECNICO_HANGAR", "TECNICO_LABORATORIO", "MANUTENTORE_BASE"]:
		var s := _staff_in(RoomData.RoomType.BAR, role)
		assert_eq(GameState.base_graph.nodes[s.assigned_room_id].type, RoomData.RoomType.BAR)


func test_low_harmony_and_unpaid_salaries_stress():
	var s := _staff_in(RoomData.RoomType.LABORATORIO)
	GameState.armonia = 10
	GameState.unpaid_staff = [s.id]
	_wm.on_cycle(false)
	assert_eq(s.stress, 50 + WellbeingManager.LOW_HARMONY_STRESS + WellbeingManager.UNPAID_STRESS)


func test_states_are_clamped():
	var s := _staff_in(RoomData.RoomType.INFERMERIA)
	s.salute = 99
	_wm.on_cycle(true)
	assert_eq(s.salute, 100)


# --- Eventi ---

func test_combat_injures_and_stresses_pilots():
	var a := _sm.recruit("PILOTA")
	var b := _sm.recruit("PILOTA")
	var navicelle := [
		{ "pilot": a, "hp": 0, "max_hp": 50 },    # navicella distrutta
		{ "pilot": b, "hp": 50, "max_hp": 50 },   # intatta
	]
	_wm.on_combat_ended(true, navicelle)
	assert_eq(a.salute, 100 - WellbeingManager.COMBAT_INJURY)
	assert_eq(b.salute, 100, "Undamaged ship, no injury")
	assert_eq(a.stress, WellbeingManager.VICTORY_STRESS)
	_wm.on_combat_ended(false, navicelle)
	assert_eq(b.salute, 100 - WellbeingManager.DEFEAT_INJURY, "Defeat hurts everyone")
	assert_eq(b.stress, WellbeingManager.VICTORY_STRESS + WellbeingManager.DEFEAT_STRESS)


func test_room_hit_injures_occupants():
	var inside := _staff_in(RoomData.RoomType.LABORATORIO)
	var outside := _staff_in(RoomData.RoomType.BAR)
	var hurt := _wm.on_room_hit(inside.assigned_room_id)
	assert_eq(hurt, [inside])
	assert_eq(inside.salute, 50 - WellbeingManager.ROOM_HIT_INJURY)
	assert_eq(outside.salute, 50)


# --- Conseguenze ---

func test_efficiency_and_injury():
	var s := StaffData.new()
	assert_almost_eq(s.get_efficiency(), 1.0, 0.001)
	s.stanchezza = 100
	s.stress = 100
	assert_almost_eq(s.get_efficiency(), 0.4, 0.001)
	s.salute = StaffData.INJURED_HEALTH
	assert_false(s.is_injured())
	s.salute = StaffData.INJURED_HEALTH - 1
	assert_true(s.is_injured())


func test_tired_staff_produce_less():
	var rm := ResourceManager.new()
	add_child_autofree(rm)
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	var lab := _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO, gen)
	var s := _sm.recruit("TECNICO_LABORATORIO")
	_sm.assign_to_room(s, lab)
	var fresh: float = rm.calculate_room_production(lab)["dati"]
	s.stanchezza = 100
	var tired: float = rm.calculate_room_production(lab)["dati"]
	assert_almost_eq(tired, fresh * 0.7, 0.001, "Exhausted staff: -30%")


func test_tired_pilot_commands_are_weaker():
	var cm := CombatManager.new()
	add_child_autofree(cm)
	var p := _sm.recruit("PILOTA")
	p.primary_trait = StaffData.Trait.COOPERATIVO
	p.secondary_trait = StaffData.Trait.SOLITARIO
	var fresh: float = cm.issue_tactical_command(p, "attacca")["effectiveness"]
	p.stress = 100
	assert_almost_eq(cm.issue_tactical_command(p, "attacca")["effectiveness"], fresh - 0.3, 0.001)


func test_injured_pilot_cannot_launch():
	var cm := CombatManager.new()
	add_child_autofree(cm)
	var p := _sm.recruit("PILOTA")
	GameState.robot = RobotData.create(GameData.RobotArchetype.TITANO_SOLITARIO)
	_sm.assign_to_robot(p)
	p.salute = 10
	assert_eq(_wm.injured_pilots(), [p])
	assert_false(cm.start_combat(), "Injured pilot blocks the launch")
	p.salute = 80
	assert_true(cm.start_combat())


func test_high_average_stress_costs_sanity():
	var sanity := SanityManager.new()
	add_child_autofree(sanity)
	GameState.sanita = 50
	sanity.on_staff_stress(WellbeingManager.STRESS_SANITY_THRESHOLD)
	assert_eq(GameState.sanita, 50, "At the threshold nothing happens")
	sanity.on_staff_stress(WellbeingManager.STRESS_SANITY_THRESHOLD + 1)
	assert_eq(GameState.sanita, 50 - SanityManager.STAFF_STRESS_LOSS)


# --- Esperienza dei Piloti ---

func test_pilots_improve_with_battles():
	var p := StaffData.new()
	p.name = "Kai"
	p.role = StaffData.Role.PILOTA
	p.stats = { "attacco": 7, "difesa": 2, "tecnica": 5 }
	assert_eq(p.gain_experience(true), "")
	assert_eq(p.gain_experience(false), "")
	assert_eq(p.experience, StaffData.XP_VICTORY + StaffData.XP_DEFEAT)
	var text := ""
	while text == "":
		text = p.gain_experience(true)
	assert_eq(p.stats["difesa"], 3, "The weakest stat improves")
	assert_string_contains(text, "difesa")
	assert_eq(p.promotions, 1)
	assert_eq(p.rank(), "Recluta")
	assert_eq(p.xp_needed(), 2 * StaffData.XP_PER_STAT, "Each improvement costs more")
	p.promotions = 4
	assert_eq(p.rank(), "Veterano")


func test_experience_stops_at_max_stats():
	var p := StaffData.new()
	p.stats = { "attacco": StaffData.MAX_STAT, "difesa": StaffData.MAX_STAT }
	for i in 10:
		assert_eq(p.gain_experience(true), "", "Nothing left to improve")
	assert_eq(p.stats["attacco"], StaffData.MAX_STAT)
