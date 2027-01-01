# test_shifts.gd - Chi va dove, ora per ora (ShiftManager)
# Lavoratori e Piloti seguono il loro orario (Schedule): al posto di lavoro, a svagarsi, in
# Addestramento, a dormire. Chi è ferito, sfinito o serve all'Hangar durante un allarme fa eccezione.
extends GutTest

const Type := RoomData.RoomType
const Break := ShiftManager.Break

var _bm: BaseManager
var _sm: StaffManager
var _shifts: ShiftManager
var _gen: int
var _quarters: int


func before_each():
	StaffRules.enforced = true
	Schedule.enforced = true
	GameState.start_new_game("Test", GameData.EnergyType.MAGNETICA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 5000, "fondi": 5000, "dati": 1000 }
	GameState.attack = {}
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_sm = StaffManager.new()
	add_child_autofree(_sm)
	_shifts = ShiftManager.new()
	add_child_autofree(_shifts)
	_gen = _bm.build_room(Type.GENERATORE, Vector2i.ZERO)
	_quarters = _bm.build_room(Type.ALLOGGI, Vector2i.ZERO, _gen)
	for i in 5:
		_bm.build_room(Type.ALLOGGI, Vector2i(10, 5))


func after_each():
	StaffRules.enforced = false
	Schedule.enforced = false


func _room(id: int) -> RoomData:
	return GameState.base_graph.nodes[id]


func _build(type: int) -> RoomData:
	return _room(_bm.build_room(type, Vector2i.ZERO, _gen))


## Passa a un'altra ora (0 = l'alba) e fa girare i turni.
func _at(hour: int) -> void:
	GameState.day_cycle = hour
	_shifts.on_cycle()


func _worker(room_id: int = _gen, role: String = "MANUTENTORE_BASE") -> StaffData:
	var s := _sm.recruit(role)
	assert_true(_sm.assign_to_room(s, room_id))
	return s


# --- La giornata ---

func test_a_day_in_the_life_of_a_worker():
	var bar := _build(Type.BAR)
	var gym := _build(Type.ADDESTRAMENTO)
	var w := _worker()
	assert_false(w.night_shift, "Hired in the morning, he starts at once")
	for hour in 12:
		_at(hour)
		assert_eq(w.assigned_room_id, _gen, "Working at %s" % Schedule.clock(hour))
	_at(12)
	assert_eq(w.on_break, Break.PASTO)
	assert_eq(_room(w.assigned_room_id).type, Type.ALLOGGI, "No Canteen: he eats in his room")
	assert_eq(ShiftManager.describe(w), "mangia, poi torna a Generatore")
	_at(14)
	assert_eq(w.assigned_room_id, bar.id)
	assert_eq(w.on_break, Break.RELAX)
	assert_eq(w.post_room_id, _gen, "The post is still his")
	assert_eq(ShiftManager.describe(w), "si svaga, poi torna a Generatore")
	_at(16)
	assert_eq(w.assigned_room_id, gym.id)
	assert_eq(w.on_break, Break.STUDIO)
	for hour in range(18, 24):
		_at(hour)
		assert_eq(_room(w.assigned_room_id).type, Type.ALLOGGI)
	assert_eq(w.on_break, Break.RIPOSO)
	_at(24)
	assert_eq(w.assigned_room_id, _gen, "A new day")
	assert_eq(w.on_break, Break.NONE)


func test_two_workers_never_leave_the_room_empty():
	var a := _worker()
	var b := _worker()
	assert_ne(a.night_shift, b.night_shift, "One by day, one by night")
	for hour in 24:
		_at(hour)
		assert_eq(StaffRules.worker_count(_room(_gen)), 1, "Someone at %s" % Schedule.clock(hour))
	assert_eq(StaffRules.posted_count(_room(_gen)), 2)


func test_a_room_with_nobody_on_duty_is_idle_not_unstaffed():
	var lab := _build(Type.LABORATORIO)
	_worker(lab.id, "TECNICO_LABORATORIO")
	_at(3)
	assert_true(StaffRules.is_manned(lab))
	_at(13)
	assert_true(StaffRules.is_staffed(lab), "It does have a technician")
	assert_false(StaffRules.is_manned(lab))
	assert_true(StaffRules.is_idle(lab))
	assert_eq(StaffRules.shift_yield(lab), 0.0)
	_at(24)
	_worker()
	_at(24 + 13)
	assert_false(StaffRules.is_idle(_room(_gen)), "A Generator goes on by itself")
	assert_almost_eq(StaffRules.shift_yield(_room(_gen)), Schedule.PLANTS[Type.GENERATORE][1], 0.001)


func test_no_seat_no_fun_to_bed():
	var bar := _build(Type.BAR)
	var w := _worker()
	bar.is_active = false
	_at(14)
	assert_eq(w.on_break, Break.RIPOSO, "The Bar is closed: he goes to sleep")
	bar.is_active = true
	_at(15)
	assert_eq(w.assigned_room_id, bar.id, "It opens again")


func test_sleeping_goes_where_nobody_clashes():
	var a := _worker()
	var rival := _sm.recruit("PILOTA")
	_clashing(a, rival)
	_sm.assign_to_room(rival, _quarters)
	_at(20)
	assert_eq(a.on_break, Break.RIPOSO)
	assert_ne(a.assigned_room_id, _quarters)


func test_the_place_of_who_is_asleep_is_not_free():
	for i in StaffRules.MAX_WORKERS:
		_worker()
	_at(3)
	assert_eq(StaffRules.worker_count(_room(_gen)), 2)
	assert_eq(StaffRules.posted_count(_room(_gen)), 4)
	var extra := _sm.recruit("MANUTENTORE_BASE")
	assert_false(_sm.assign_to_room(extra, _gen))
	assert_string_contains(StaffRules.describe(_room(_gen)), "di turno adesso 2")
	assert_string_contains(StaffRules.describe(_room(_gen)), "Coperta 24 ore su 24")


# --- Quando l'orario non conta ---

func test_exhausted_worker_goes_to_bed_even_on_duty():
	var w := _worker()
	w.stanchezza = ShiftManager.EXHAUSTED
	_at(2)
	assert_eq(w.on_break, Break.RIPOSO)
	w.stanchezza = ShiftManager.BETTER
	_at(3)
	assert_eq(w.on_break, Break.RIPOSO, "Not yet")
	w.stanchezza = ShiftManager.BETTER - 1
	_at(4)
	assert_eq(w.assigned_room_id, _gen)


func test_close_to_a_breakdown_he_walks_out():
	var w := _worker()
	w.stress = 100
	_at(2)
	assert_eq(w.on_break, Break.NONE, "Nowhere to go")
	var bar := _build(Type.BAR)
	_at(3)
	assert_eq(w.assigned_room_id, bar.id)
	w.stress = ShiftManager.CALMER + 10
	_at(4)
	assert_eq(w.assigned_room_id, bar.id, "Not yet")
	w.stress = ShiftManager.CALMER - 1
	_at(5)
	assert_eq(w.assigned_room_id, _gen)


func test_stressed_people_cannot_sleep():
	var bar := _build(Type.BAR)
	var w := _worker()
	w.stress = ShiftManager.RELAX_AT
	_at(20)
	assert_eq(w.assigned_room_id, bar.id, "Bedtime, but he would not sleep")
	w.stanchezza = ShiftManager.NOT_TIRED
	_at(21)
	assert_eq(w.on_break, Break.RIPOSO, "Until he is tired enough")


func test_injured_worker_goes_to_the_infirmary_only_with_a_medic():
	var infirmary := _build(Type.INFERMERIA)
	var w := _worker()
	w.salute = ShiftManager.CURE_AT - 1
	_at(1)
	assert_eq(w.on_break, Break.NONE, "No Medico, no point in going")
	var medic := _worker(infirmary.id, "MEDICO")
	_at(2)
	assert_eq(w.on_break, Break.CURE)
	assert_eq(w.assigned_room_id, infirmary.id)
	_at(18)
	assert_eq(medic.on_break, Break.RIPOSO, "The Medico sleeps too")
	assert_eq(w.assigned_room_id, infirmary.id, "The patient stays in bed")
	w.salute = ShiftManager.CURE_UNTIL
	_at(24)
	assert_eq(w.assigned_room_id, _gen)
	assert_eq(medic.assigned_room_id, infirmary.id)


func test_traumatized_staff_goes_to_the_infirmary():
	var infirmary := _build(Type.INFERMERIA)
	_worker(infirmary.id, "MEDICO")
	var hangar := _build(Type.HANGAR)
	var pilot := _sm.recruit("PILOTA")
	_sm.assign_to_robot(pilot)
	_sm.assign_to_room(pilot, hangar.id)
	pilot.trauma = StaffData.TRAUMATIZED
	_at(1)
	assert_eq(pilot.on_break, Break.CURE, "A traumatized pilot breaks down in combat: therapy first")
	pilot.trauma = StaffData.SHAKEN
	_at(2)
	assert_eq(pilot.on_break, Break.CURE, "Until he is calm again")
	pilot.trauma = StaffData.SHAKEN - 1
	_at(3)
	assert_eq(pilot.assigned_room_id, hangar.id)


func test_mad_staff_goes_to_calm_down():
	var bar := _build(Type.BAR)
	var w := _worker()
	w.stress = 95
	w.mad = true
	_at(1)
	assert_eq(w.assigned_room_id, bar.id, "A mad worker does not work anyway: to the Bar")
	assert_eq(w.on_break, Break.RELAX)
	w.mad = false
	w.stress = 40
	_at(2)
	assert_eq(w.assigned_room_id, _gen, "Calm again: back to work")


func test_catatonic_staff_is_left_alone():
	var w := _worker()
	w.catatonic_cycles = 3
	_at(20)
	assert_eq(w.assigned_room_id, _gen)


# --- Piloti e allarme ---

func test_pilots_on_duty_wait_in_the_hangar():
	var hangar := _build(Type.HANGAR)
	var pilot := _sm.recruit("PILOTA")
	_sm.assign_to_robot(pilot)
	_at(1)
	assert_eq(pilot.assigned_room_id, hangar.id, "On duty next to the Robot")
	assert_eq(pilot.post_room_id, -1)
	_at(20)
	assert_eq(pilot.on_break, Break.RIPOSO)
	assert_true(pilot.assigned_to_robot, "Still in the crew")


func test_the_alarm_wakes_the_hangar_crew():
	var hangar := _build(Type.HANGAR)
	var tech := _worker(hangar.id, "TECNICO_HANGAR")
	var other := _worker()
	_at(20)
	assert_eq(tech.on_break, Break.RIPOSO)
	assert_true(StaffRules.can_launch(hangar), "Asleep, but he will come")
	assert_eq(ScrambleTime.launch_hangar(), hangar.id)
	WorldManager.start_attack([WorldData.REGIONS.keys()[0]])
	_at(21)
	assert_eq(tech.assigned_room_id, hangar.id, "The Robot must launch")
	assert_eq(other.on_break, Break.RIPOSO, "The others go on sleeping")
	GameState.attack = {}
	_at(22)
	assert_eq(tech.on_break, Break.RIPOSO, "Back to bed")
	_shifts.recall_hangar_crew()
	assert_eq(tech.assigned_room_id, hangar.id, "Also when we decide to launch")
	tech.on_break = Break.CURE
	assert_false(StaffRules.can_launch(hangar), "Not from the infirmary")


# --- Mandati a mano ---

func test_people_placed_by_hand_in_care_rooms_stay_there():
	var guest := _sm.recruit("ADDETTO_SICUREZZA")
	_sm.assign_to_room(guest, _quarters)
	guest.stress = 100
	_build(Type.BAR)
	for hour in [2, 13, 20]:
		_at(hour)
		assert_eq(guest.assigned_room_id, _quarters)
		assert_eq(guest.on_break, Break.NONE)


func test_sent_to_rest_by_hand_he_comes_back_by_himself():
	var w := _worker()
	w.stanchezza = 60
	assert_true(_sm.assign_to_room(w, _quarters))
	assert_eq(w.on_break, Break.RIPOSO)
	assert_eq(w.post_room_id, _gen)
	_at(3)
	assert_eq(w.on_break, Break.RIPOSO, "It is his shift, but he was sent to rest")
	w.stanchezza = ShiftManager.REST_UNTIL
	_at(4)
	assert_eq(w.assigned_room_id, _gen)


func test_without_a_job_he_trains_full_time():
	var gym := _build(Type.ADDESTRAMENTO)
	var s := _sm.recruit("PILOTA")
	s.stats = { "attacco": 2, "difesa": 2, "tecnica": 2 }
	assert_true(_sm.assign_to_room(s, gym.id))
	assert_eq(s.post_room_id, gym.id)
	_at(5)
	assert_eq(s.assigned_room_id, gym.id)
	_at(20)
	assert_eq(s.on_break, Break.RIPOSO, "But he sleeps like everybody else")


func test_unassigning_clears_the_post():
	var w := _worker()
	_at(20)
	assert_eq(w.on_break, Break.RIPOSO)
	_sm.unassign(w)
	assert_eq(w.post_room_id, -1)
	assert_eq(w.on_break, Break.NONE)
	_at(24)
	assert_eq(w.assigned_room_id, -1, "Nothing to go back to")


# --- Stanze che cambiano ---

func test_destroyed_post_frees_the_worker():
	var w := _worker()
	_at(20)
	var dm := DamageManager.new()
	add_child_autofree(dm)
	dm.set_process(false)
	dm._destroy_room(_gen)
	_at(24)
	assert_eq(w.post_room_id, -1)
	assert_false(GameState.base_graph.nodes.has(w.assigned_room_id) and _room(w.assigned_room_id).type == Type.GENERATORE)


func test_repairer_leaves_when_done_but_the_worker_stays():
	var lab := _build(Type.LABORATORIO)
	var dm := DamageManager.new()
	add_child_autofree(dm)
	dm.set_process(false)
	var worker := _worker()
	var repairer := _sm.recruit("MANUTENTORE_BASE")
	_room(_gen).hp = 99
	lab.hp = 99
	assert_true(_sm.assign_to_room(repairer, lab.id))
	dm._tick_repairs()
	assert_eq(repairer.assigned_room_id, -1, "Repair done: free again")
	assert_eq(repairer.post_room_id, -1)
	assert_eq(worker.assigned_room_id, _gen, "He works here: he stays")
	assert_eq(_room(_gen).hp, 100)


func test_nobody_repairs_in_his_sleep():
	var dm := DamageManager.new()
	add_child_autofree(dm)
	dm.set_process(false)
	var w := _worker()
	w.stats["riparazione"] = 10
	_at(20)
	_room(_quarters).hp = 50
	_room(_gen).hp = 50
	dm._tick_repairs()
	assert_eq(_room(_quarters).hp + _room(_gen).hp, 100)
	_at(24)
	dm._tick_repairs()
	assert_gt(_room(_gen).hp, 50, "On duty he does")


func test_who_is_sent_to_repair_stays_until_it_is_done():
	var lab := _build(Type.LABORATORIO)
	lab.hp = 30
	var w := _sm.recruit("MANUTENTORE_BASE")
	assert_true(_sm.assign_to_room(w, lab.id))
	for hour in [5, 13, 20]:
		_at(hour)
		assert_eq(w.assigned_room_id, lab.id, "Still at it at %s" % Schedule.clock(hour))
	w.stanchezza = 100
	_at(21)
	assert_eq(w.on_break, Break.RIPOSO, "Unless he collapses")


# --- Salvataggio e interfaccia ---

func test_the_schedule_survives_save_and_load():
	var w := _worker()
	w.night_shift = true
	w.schedule = Schedule.PRESETS["Straordinari"].duplicate()
	w.focus = "efficienza"
	w.training = { "efficienza": 3 }
	GameState.schedules[StaffData.Role.PILOTA] = Schedule.PRESETS["Studio"].duplicate()
	_at(12 + 20 - 24)
	assert_eq(w.on_break, Break.RIPOSO)
	var saver := SaveManager.new()
	add_child_autofree(saver)
	var path := "user://test_shift_save.json"
	assert_eq(saver.save_game(path), OK)
	GameState.start_new_game("Altro", GameData.EnergyType.MAGNETICA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	assert_eq(GameState.schedules[StaffData.Role.PILOTA], Schedule.DEFAULT, "A new game starts from the usual hours")
	assert_eq(saver.load_game(path), OK)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var loaded: StaffData = GameState.staff.filter(func(s): return s.id == w.id)[0]
	assert_eq(loaded.on_break, Break.RIPOSO)
	assert_eq(loaded.post_room_id, _gen)
	assert_true(loaded.night_shift)
	assert_eq(loaded.schedule, Schedule.PRESETS["Straordinari"])
	assert_eq(loaded.focus, "efficienza")
	assert_eq(loaded.training, { "efficienza": 3 })
	assert_eq(GameState.schedules[StaffData.Role.PILOTA], Schedule.PRESETS["Studio"])


func test_old_saves_get_two_shifts():
	var a := _worker()
	var b := _worker()
	a.night_shift = false
	b.night_shift = false
	var saver := SaveManager.new()
	add_child_autofree(saver)
	var data := saver.serialize_state()
	data.erase("schedules")
	data["forced_shifts"] = true
	assert_true(saver.deserialize_state(data))
	var nights: int = GameState.staff.filter(func(s): return s.night_shift).size()
	assert_eq(nights, 1, "One of the two moves to the night")
	assert_eq(GameState.schedules[StaffData.Role.MANUTENTORE_BASE], Schedule.DEFAULT)


# --- Litigi solo tra chi sta stabilmente nella stanza ---

func _clashing(a: StaffData, b: StaffData) -> void:
	a.primary_trait = StaffData.Trait.AGGRESSIVO
	a.secondary_trait = StaffData.Trait.IMPULSIVO
	b.primary_trait = StaffData.Trait.PRUDENTE
	b.secondary_trait = StaffData.Trait.ANALITICO
	assert_false(a.is_compatible_with(b), "Test setup: incompatible pair")


func test_repairer_does_not_quarrel_with_the_workers():
	var lab := _build(Type.LABORATORIO)
	var tech := _worker(lab.id, "TECNICO_LABORATORIO")
	var repairer := _sm.recruit("MANUTENTORE_BASE")
	_clashing(repairer, tech)
	watch_signals(_sm)
	lab.hp = 50
	assert_true(_sm.assign_to_room(repairer, lab.id))
	assert_signal_not_emitted(_sm, "diverbio_generated", "Passing through to repair")
	var night := _sm.recruit("TECNICO_LABORATORIO")
	_clashing(night, tech)
	assert_true(_sm.assign_to_room(night, lab.id))
	assert_signal_not_emitted(_sm, "diverbio_generated", "They work different shifts: they never meet")
	var colleague := _sm.recruit("TECNICO_LABORATORIO")
	_clashing(colleague, tech)
	assert_true(_sm.assign_to_room(colleague, lab.id))
	assert_signal_emitted(_sm, "diverbio_generated", "Two colleagues at the same post still clash")
	assert_signal_emit_count(_sm, "diverbio_generated", 1, "Not with the repairer")


func test_a_break_does_not_start_a_quarrel():
	var bar := _build(Type.BAR)
	var regular := _sm.recruit("ADDETTO_SICUREZZA")
	assert_true(_sm.assign_to_room(regular, bar.id))
	var w := _worker()
	_clashing(w, regular)
	watch_signals(_sm)
	assert_true(_sm.assign_to_room(w, bar.id), "Sent to the Bar by hand while posted at the Generator")
	assert_eq(w.on_break, Break.RELAX)
	assert_signal_not_emitted(_sm, "diverbio_generated")


func test_resident_rule():
	var lab := _build(Type.LABORATORIO)
	var tech := _worker(lab.id, "TECNICO_LABORATORIO")
	assert_true(StaffManager.is_resident(tech, _room(lab.id)))
	tech.on_break = Break.RIPOSO
	assert_false(StaffManager.is_resident(tech, _room(lab.id)), "Away on a break")
	var maint := _worker()
	assert_true(StaffManager.is_resident(maint, _room(_gen)), "A Manutentore at his Generator lives there")

