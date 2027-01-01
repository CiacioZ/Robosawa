# test_staffing.gd - Personale minimo e massimo delle stanze (StaffRules)
# Le stanze di lavoro funzionano solo con almeno un addetto del ruolo giusto e ne
# accolgono al massimo tre; l'Infermeria cura solo con un Medico; le stanze di cura
# hanno un numero massimo di posti. Qui le regole sono accese (il resto della suite
# le spegne, vedi tests/pre_run_hook.gd).
extends GutTest

const Type := RoomData.RoomType
const Role := StaffData.Role

var _bm: BaseManager
var _sm: StaffManager
var _rm: ResourceManager
var _gen: int


func before_each():
	StaffRules.enforced = true
	_start(GameData.EnergyType.NUCLEARE)


func after_each():
	StaffRules.enforced = false


func _start(thesis: int, archetype: int = GameData.RobotArchetype.SQUADRA_COMBINATA) -> void:
	GameState.start_new_game("Test", thesis, GameData.BaseType.GEOFRONT, archetype, false)
	GameState.resources = { "energia": 1000, "leghe": 5000, "fondi": 5000, "dati": 1000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_sm = StaffManager.new()
	add_child_autofree(_sm)
	_rm = ResourceManager.new()
	add_child_autofree(_rm)
	_rm.set_process(false)
	_gen = _bm.build_room(Type.GENERATORE, Vector2i.ZERO)
	for i in 8:
		_bm.build_room(Type.ALLOGGI, Vector2i.ZERO, _gen)


func _room(id: int) -> RoomData:
	return GameState.base_graph.nodes[id]


func _build(type: int) -> RoomData:
	return _room(_bm.build_room(type, Vector2i.ZERO, _gen))


func _hire(role: String, room: RoomData = null) -> StaffData:
	var s := _sm.recruit(role)
	if room != null:
		assert_true(_sm.assign_to_room(s, room.id), "%s assigned to %s" % [role, StaffRules.room_name(room.type)])
	return s


# --- Regole ---

func test_work_rooms_and_their_roles():
	var expected := {
		Type.GENERATORE: Role.MANUTENTORE_BASE, Type.FONDERIA: Role.MANUTENTORE_BASE,
		Type.DEPOSITO_SCORIE: Role.MANUTENTORE_BASE, Type.LABORATORIO: Role.TECNICO_LABORATORIO,
		Type.SERRA: Role.TECNICO_LABORATORIO, Type.STABILIZZATORE: Role.TECNICO_LABORATORIO,
		Type.RADAR: Role.TECNICO_LABORATORIO, Type.HANGAR: Role.TECNICO_HANGAR,
		Type.OFFICINA: Role.TECNICO_HANGAR, Type.INFERMERIA: Role.MEDICO,
		Type.GUARDIOLA: Role.ADDETTO_SICUREZZA, Type.CANTIERE: Role.MANUTENTORE_BASE,
		Type.ARMERIA: Role.TECNICO_HANGAR, Type.SALA_TRASMISSIONI: Role.TECNICO_LABORATORIO,
	}
	assert_eq(StaffRules.WORKERS, expected)
	for type in [Type.ALLOGGI, Type.BAR, Type.BIBLIOTECA, Type.SALA_GIOCHI, Type.GIARDINO_ZEN, Type.ADDESTRAMENTO, Type.ACCUMULATORE, Type.CELLA]:
		assert_false(StaffRules.needs_staff(type), "%s works on its own" % StaffRules.room_name(type))
	assert_eq(StaffRules.MIN_WORKERS, 1)
	assert_eq(StaffRules.MAX_WORKERS, 4, "Two for each shift")


func test_room_without_staff_does_not_work():
	var gen := _room(_gen)
	assert_false(StaffRules.is_staffed(gen))
	var energy: float = GameState.resources["energia"]
	_rm._produce_all_rooms()
	assert_lte(float(GameState.resources["energia"]), energy, "No Manutentore, no Energy (only the rooms' upkeep)")
	_hire("MANUTENTORE_BASE", gen)
	assert_true(StaffRules.is_staffed(gen))
	energy = GameState.resources["energia"]
	_rm._produce_all_rooms()
	assert_gt(float(GameState.resources["energia"]), energy)


func test_only_the_right_role_counts():
	var gen := _room(_gen)
	_hire("PILOTA", gen)
	_hire("ADDETTO_SICUREZZA", gen)
	assert_eq(StaffRules.worker_count(gen), 0)
	assert_false(StaffRules.is_staffed(gen), "Pilots and guards can stay, but they do not run the room")


func test_at_most_four_workers():
	var gen := _room(_gen)
	for i in 4:
		_hire("MANUTENTORE_BASE", gen)
	var fifth := _sm.recruit("MANUTENTORE_BASE")
	assert_false(_sm.assign_to_room(fifth, _gen))
	assert_string_contains(_sm.assign_error(fifth, _gen), "al massimo 4 addetti")
	assert_eq(StaffRules.worker_count(gen), 4)
	var pilot := _sm.recruit("PILOTA")
	assert_true(_sm.assign_to_room(pilot, _gen), "People who do not work there are not limited")
	assert_eq(_sm.assign_error(GameState.staff[0], _gen), "", "Already there")


func test_extra_workers_raise_the_output():
	var gen := _room(_gen)
	_hire("MANUTENTORE_BASE", gen)
	var one: float = _rm.calculate_room_production(_gen)["energia"]
	_hire("MANUTENTORE_BASE", gen)
	_hire("MANUTENTORE_BASE", gen)
	assert_almost_eq(StaffRules.crew_multiplier(gen), 1.5, 0.001)
	assert_gt(_rm._apply_staff_bonus(10.0, _gen), 14.99, "Two extra workers: +50% before the other modifiers")
	assert_gt(_rm.calculate_room_production(_gen)["energia"], one)


func test_who_can_work_where():
	var lab := _build(Type.LABORATORIO)
	var radar := _build(Type.RADAR)
	var foundry := _build(Type.FONDERIA)
	var workshop := _build(Type.OFFICINA)
	var tech_lab := _sm.recruit("TECNICO_LABORATORIO")
	assert_true(_sm.assign_to_room(tech_lab, radar.id))
	assert_true(_sm.assign_to_room(tech_lab, lab.id))
	assert_false(_sm.assign_to_room(tech_lab, foundry.id))
	var maint := _sm.recruit("MANUTENTORE_BASE")
	assert_true(_sm.assign_to_room(maint, foundry.id), "Healthy rooms too, if they are his")
	assert_false(_sm.assign_to_room(maint, lab.id), "Elsewhere only to repair")
	lab.hp = 50
	assert_true(_sm.assign_to_room(maint, lab.id))
	assert_false(StaffRules.is_worker(maint, lab))
	var medic := _sm.recruit("MEDICO")
	assert_false(_sm.assign_to_room(medic, workshop.id))
	assert_true(_sm.assign_to_room(medic, _build(Type.INFERMERIA).id))


# --- Effetti sui sistemi ---

func test_generator_without_staff_gives_no_power():
	var pm := PowerManager.new()
	add_child_autofree(pm)
	assert_eq(pm.get_generator_capacity(_room(_gen)), 0.0)
	_hire("MANUTENTORE_BASE", _room(_gen))
	assert_gt(pm.get_generator_capacity(_room(_gen)), 0.0)


func test_lab_needs_a_technician_to_research():
	var lab := _build(Type.LABORATORIO)
	ResearchManager.add_scrap(1, TechData.Branch.ROBOTICA)
	assert_string_contains(ResearchManager.blocker("corazza"), "Tecnico di Laboratorio")
	_hire("TECNICO_LABORATORIO", lab)
	assert_eq(ResearchManager.blocker("corazza"), "")


func test_radar_needs_a_technician():
	var radar := _build(Type.RADAR)
	assert_eq(EnemyManager.radar_level(), 0)
	_hire("TECNICO_LABORATORIO", radar)
	assert_eq(EnemyManager.radar_level(), 1)


func test_hangar_needs_a_technician_to_launch():
	var hangar := _build(Type.HANGAR)
	assert_eq(ScrambleTime.launch_hangar(), -1)
	var handler := ErrorHandler.new()
	add_child_autofree(handler)
	watch_signals(handler)
	assert_false(handler.check_hangar_power(GameState.base_graph))
	assert_signal_emitted_with_parameters(handler, "error_message",
		["L'Hangar è senza personale: assegna un Tecnico Hangar per lanciare il Robot"])
	_hire("TECNICO_HANGAR", hangar)
	assert_eq(ScrambleTime.launch_hangar(), hangar.id)
	assert_true(handler.check_hangar_power(GameState.base_graph))


func test_workshop_needs_a_technician_to_repair():
	var workshop := _build(Type.OFFICINA)
	_hire("MANUTENTORE_BASE", _room(_gen))
	GameState.robot.hp = 50
	_rm._produce_all_rooms()
	assert_eq(GameState.robot.hp, 50)
	assert_true(_rm.repair_workshops().is_empty())
	_hire("TECNICO_HANGAR", workshop)
	for hour in 3:
		_rm._produce_all_rooms()
	assert_gt(GameState.robot.hp, 50)


func test_waste_depot_and_greenhouse_need_staff():
	var nm := NuclearManager.new()
	add_child_autofree(nm)
	var depot := _build(Type.DEPOSITO_SCORIE)
	assert_eq(nm.get_disposal(), 0)
	assert_eq(nm.get_production(), 0, "An unstaffed Generator makes no waste either")
	_hire("MANUTENTORE_BASE", depot)
	_hire("MANUTENTORE_BASE", _room(_gen))
	assert_eq(nm.get_disposal(), NuclearManager.DISPOSAL_PER_LEVEL)
	assert_eq(nm.get_production(), NuclearManager.SCORIE_PER_LEVEL)
	_start(GameData.EnergyType.XENOBIOLOGIA)
	var greenhouse := _build(Type.SERRA)
	assert_eq(XenoManager.get_production(), 0)
	_hire("TECNICO_LABORATORIO", greenhouse)
	assert_eq(XenoManager.get_production(), XenoManager.GREENHOUSE_PER_LEVEL)


func test_stabilizer_needs_staff():
	_start(GameData.EnergyType.QUANTISTICA)
	var stab := _build(Type.STABILIZZATORE)
	assert_eq(QuantumManager.stabilizer_levels(), 0)
	_hire("TECNICO_LABORATORIO", stab)
	assert_eq(QuantumManager.stabilizer_levels(), 1)


# --- Infermeria e Medico ---

func test_infirmary_heals_only_with_a_medic():
	var wm := WellbeingManager.new()
	add_child_autofree(wm)
	var infirmary := _build(Type.INFERMERIA)
	var patient := _hire("PILOTA", infirmary)
	patient.salute = 40
	wm.on_cycle(true)
	assert_eq(patient.salute, 40 + WellbeingManager.REST_HEALING, "No Medico: he only rests in bed")
	patient.salute = 40
	var medic := _hire("MEDICO", infirmary)
	medic.stats["medicina"] = 5
	wm.on_cycle(true)
	assert_eq(patient.salute, 40 + WellbeingManager.INFIRMARY_HEALING)
	medic.stats["medicina"] = 10
	assert_almost_eq(StaffRules.medic_factor(infirmary), 1.5, 0.001)
	patient.salute = 40
	wm.on_cycle(true)
	assert_eq(patient.salute, 40 + roundi(WellbeingManager.INFIRMARY_HEALING * 1.5), "A better doctor heals more")


func test_medic_is_a_role_like_the_others():
	var medic := _sm.recruit("MEDICO")
	assert_not_null(medic)
	assert_eq(medic.role, Role.MEDICO)
	assert_true(medic.stats.has("medicina"))
	assert_eq(StaffRules.ROLE_NAMES[Role.MEDICO], "Medico")


# --- Posti nelle stanze di cura ---

func test_care_rooms_have_seats():
	var bar := _build(Type.BAR)
	assert_eq(StaffRules.seats(bar), 4)
	for i in 4:
		_hire("PILOTA", bar)
	var fifth := _sm.recruit("PILOTA")
	assert_false(_sm.assign_to_room(fifth, bar.id))
	assert_string_contains(_sm.assign_error(fifth, bar.id), "4 posti")
	bar.level = 2
	assert_true(_sm.assign_to_room(fifth, bar.id), "A bigger Bar has more seats")
	assert_true(StaffRules.is_staffed(bar), "It needs no workers")


func test_medics_do_not_take_patient_seats():
	var infirmary := _build(Type.INFERMERIA)
	for i in 4:
		_hire("MEDICO", infirmary)
	for i in 4:
		_hire("PILOTA", infirmary)
	assert_eq(StaffRules.occupants(infirmary), 4)
	assert_eq(StaffRules.worker_count(infirmary), 4)
	assert_false(_sm.assign_to_room(_sm.recruit("PILOTA"), infirmary.id), "No bed left")
	assert_false(_sm.assign_to_room(_sm.recruit("MEDICO"), infirmary.id), "No room for a fifth doctor")
	assert_eq(StaffRules.describe(infirmary), "Addetti: 4/4 Medico (minimo 1) · pazienti 4/4")


# --- Partita iniziale ---

func test_starting_resources_cover_the_minimum_staff():
	for archetype in GameData.RobotArchetype.values():
		_start(GameData.EnergyType.NUCLEARE, archetype)
		var robot: RobotData = GameState.robot
		var crew: Array = StaffRules.base_crew(robot, GameData.EnergyType.NUCLEARE)
		# Due Generatori, Fonderia, Laboratorio, Deposito Scorie, e l'Hangar se non ha già i Tecnici di lancio
		var expected := 5 + (1 if robot.get_required_support() == 0 else 0)
		assert_eq(crew.size(), expected, "Archetype %d" % archetype)
		var funds := GameState.starting_funds(robot, GameData.EnergyType.NUCLEARE)
		var hires: int = StaffData.RECRUIT_COSTS[Role.PILOTA] * robot.get_required_pilots() \
			+ 15 * (robot.get_required_support() + crew.size())
		var rooms: int = GameState.starting_rooms(robot, GameData.EnergyType.NUCLEARE).reduce(
			func(sum, type): return sum + RoomData.FUNDS_COSTS[type], 0)
		assert_eq(funds, hires + rooms + GameState.STARTING_FUNDS_MARGIN)
		assert_eq(GameState.starting_staff(robot, GameData.EnergyType.NUCLEARE), robot.get_crew_size() + crew.size())


func test_rules_can_be_switched_off_for_old_tests():
	StaffRules.enforced = false
	assert_true(StaffRules.is_staffed(_room(_gen)))
	assert_true(StaffRules.base_crew(GameState.robot, GameData.EnergyType.NUCLEARE).is_empty())
	assert_eq(StaffRules.capacity_error(_sm.recruit("PILOTA"), _room(_gen)), "")


# --- Interfaccia e tutorial ---

func test_view_marks_rooms_without_staff():
	var view: Control = load("res://scenes/base_view.tscn").instantiate()
	add_child_autofree(view)
	view.resource_manager.set_process(false)
	view._on_room_selected(_gen)
	assert_string_contains(view.info_label.text, "SENZA PERSONALE")
	assert_string_contains(view.info_label.text, "Addetti: 0/4 Manutentore (minimo 1)")
	assert_has(view._room_signs(_gen), "senza_personale")
	var maint := _sm.recruit("MANUTENTORE_BASE")
	view._on_assign_room(maint)
	assert_eq(maint.assigned_room_id, _gen)
	assert_eq(view.info_label.text.find("SENZA PERSONALE"), -1)
	assert_string_contains(view.info_label.text, "Addetti: 1/4")
	# Tutto in ordine: nessun segnale copre chi lavora nella stanza
	assert_eq(view._room_signs(_gen), [] as Array[String], "No signs when nothing to report")
	_room(_gen).hp -= 90
	assert_has(view._room_signs(_gen), "danno", "About to collapse")
	assert_string_contains(view.section_view._room_tooltip(_room(_gen)), "HP 10/100")
	_room(_gen).hp += 90
	# Al completo: il motivo arriva al giocatore
	for i in 3:
		view._on_assign_room(_sm.recruit("MANUTENTORE_BASE"))
	view._on_assign_room(_sm.recruit("MANUTENTORE_BASE"))
	assert_string_contains(view.error_label.text, "al massimo 4 addetti")


func test_tutorial_asks_to_staff_the_rooms():
	GameState.start_new_game("Test", GameData.EnergyType.MAGNETICA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.TITANO_SOLITARIO, true)
	GameState.resources = { "energia": 1000, "leghe": 5000, "fondi": 5000, "dati": 0 }
	var bm := BaseManager.new()
	add_child_autofree(bm)
	var sm := StaffManager.new()
	add_child_autofree(sm)
	var tm := TutorialManager.new()
	add_child_autofree(tm)
	tm.set_staff_manager(sm)
	tm.start()
	var gen := bm.build_room(Type.GENERATORE, Vector2i.ZERO)
	var lab := bm.build_room(Type.LABORATORIO, Vector2i.ZERO, gen)
	var hangar := bm.build_room(Type.HANGAR, Vector2i.ZERO, gen)
	var foundry := bm.build_room(Type.FONDERIA, Vector2i.ZERO, gen)
	assert_eq(tm.current_step, TutorialManager.TutorialStep.GRID)
	var second := bm.build_room(Type.GENERATORE, Vector2i.ZERO, gen)
	assert_eq(tm.current_step, TutorialManager.TutorialStep.BUILD_QUARTERS)
	assert_string_contains(tm.get_current_instruction(), "0 su 6", "One pilot and five workers to house")
	for i in 2:
		bm.build_room(Type.ALLOGGI, Vector2i.ZERO, gen)
	sm.assign_to_robot(sm.recruit("PILOTA"))
	assert_eq(tm.current_step, TutorialManager.TutorialStep.STAFF_ROOMS)
	var text := tm.get_current_instruction()
	assert_string_contains(text, "Generatore → Manutentore")
	assert_string_contains(text, "Laboratorio → Tecnico di Laboratorio")
	assert_string_contains(text, "Hangar → Tecnico Hangar")
	for id in [gen, second, foundry]:
		sm.assign_to_room(sm.recruit("MANUTENTORE_BASE"), id)
	sm.assign_to_room(sm.recruit("TECNICO_LABORATORIO"), lab)
	assert_false(tm.is_complete())
	sm.assign_to_room(sm.recruit("TECNICO_HANGAR"), hangar)
	assert_eq(tm.current_step, TutorialManager.TutorialStep.ECONOMY, "Base staffed: only the explanations are left")
