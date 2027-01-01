# test_schedule.gd - Gli orari (Schedule), quanto stancano (WellbeingManager), l'Addestramento, la
# resa delle stanze per turno e il pannello degli orari
extends GutTest

const Type := RoomData.RoomType
const Break := ShiftManager.Break
const Role := StaffData.Role

var _bm: BaseManager
var _sm: StaffManager
var _shifts: ShiftManager
var _wm: WellbeingManager
var _gen: int


func before_each():
	StaffRules.enforced = true
	Schedule.enforced = true
	GameState.start_new_game("Test", GameData.EnergyType.MAGNETICA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 5000, "fondi": 5000, "dati": 1000 }
	GameState.attack = {}
	_bm = BaseManager.new()
	_sm = StaffManager.new()
	_shifts = ShiftManager.new()
	_wm = WellbeingManager.new()
	for m in [_bm, _sm, _shifts, _wm]:
		add_child_autofree(m)
	_gen = _bm.build_room(Type.GENERATORE, Vector2i.ZERO)
	for i in 3:
		_bm.build_room(Type.ALLOGGI, Vector2i(10, 5))


func after_each():
	StaffRules.enforced = false
	Schedule.enforced = false


func _build(type: int) -> RoomData:
	return GameState.base_graph.nodes[_bm.build_room(type, Vector2i.ZERO, _gen)]


func _worker(room_id: int = _gen, role: String = "MANUTENTORE_BASE") -> StaffData:
	var s := _sm.recruit(role)
	for stat: String in s.stats:
		s.stats[stat] = 5
	assert_true(_sm.assign_to_room(s, room_id))
	return s


## Fa passare delle ore come nel gioco: prima gli spostamenti, poi gli effetti.
func _hours(n: int) -> void:
	for i in n:
		GameState.day_cycle += 1
		_shifts.on_cycle()
		_wm.on_cycle(true)


func _day(s: StaffData) -> Array:
	return range(24).map(func(h): return Schedule.task_at(s, h))


# --- Le ore ---

func test_the_clock_starts_at_dawn():
	assert_eq(Schedule.clock(0), "06:00")
	assert_eq(Schedule.clock(12), "18:00")
	assert_eq(Schedule.clock(20), "02:00")
	GameState.day_cycle = 24 * 3 + 5
	assert_eq(Schedule.clock(), "11:00")


func test_the_day_is_split_in_order():
	_build(Type.BAR)
	_build(Type.ADDESTRAMENTO)
	var w := _worker()
	var day := _day(w)
	assert_eq(day.slice(0, 12).filter(func(t): return t != ""), [], "Twelve hours of work")
	assert_eq(day.slice(12, 14), [Schedule.EAT, Schedule.EAT], "First of all, a meal")
	assert_eq(day.slice(14, 16), [Schedule.PLAY, Schedule.PLAY])
	assert_eq(day.slice(16, 18), [Schedule.STUDY, Schedule.STUDY])
	assert_eq(day.slice(18).filter(func(t): return t != Schedule.SLEEP), [], "Then he sleeps till dawn")
	w.night_shift = true
	assert_eq(_day(w), day.slice(12) + day.slice(0, 12), "The night shift is the same, twelve hours later")
	assert_eq(Schedule.overtime(w), 0)


func test_missing_rooms_lock_the_hours_into_sleep():
	var w := _worker()
	assert_false(Schedule.has_room_for(Schedule.PLAY))
	assert_eq(Schedule.actual(w), { Schedule.SLEEP: Schedule.SPLIT_HOURS, Schedule.PLAY: 0, Schedule.STUDY: 0 })
	assert_eq(Schedule.work_hours(w), 12, "Never extra work")
	_build(Type.BIBLIOTECA)
	assert_eq(Schedule.actual(w)[Schedule.PLAY], 2, "The Library is a place to relax now")
	var gym := _build(Type.ADDESTRAMENTO)
	assert_eq(Schedule.actual(w)[Schedule.STUDY], 2)
	for stat in w.stats:
		w.stats[stat] = Schedule.cap_of(gym.level)
	assert_eq(Schedule.actual(w)[Schedule.STUDY], 0, "Nothing left to learn: he sleeps")


func test_what_is_left_becomes_overtime():
	_build(Type.BAR)
	var w := _worker()
	w.schedule = Schedule.PRESETS["Straordinari"].duplicate()
	assert_eq(Schedule.work_hours(w), 16)
	assert_eq(Schedule.overtime(w), 4)
	assert_false(Schedule.is_overtime(w, 11))
	assert_true(Schedule.is_overtime(w, 12))
	assert_eq(Schedule.task_at(w, 16), Schedule.EAT, "He eats later than the others")
	assert_false(Schedule.is_overtime(w, 16), "Now he rests")
	assert_eq(Schedule.covered_hours(GameState.base_graph.nodes[_gen]), 16)
	assert_string_contains(Schedule.describe(w), "06:00-22:00")
	assert_string_contains(Schedule.describe(w), "mensa 2 h")
	assert_string_contains(Schedule.describe(w), "4 h di straordinari")


func test_role_hours_and_personal_hours():
	var a := _worker()
	var b := _worker()
	GameState.schedules[Role.MANUTENTORE_BASE][Schedule.SLEEP] = 5
	assert_eq(Schedule.chosen(a)[Schedule.SLEEP], 5)
	b.schedule = Schedule.DEFAULT.duplicate()
	assert_eq(Schedule.chosen(b)[Schedule.SLEEP], 6, "His own hours win")
	assert_eq(Schedule.DEFAULT[Schedule.SLEEP], 6, "The usual hours never change")
	assert_eq(Schedule.most(GameState.schedules[Role.MANUTENTORE_BASE], Schedule.PLAY), 3, "Never more than ten in all")
	for preset: String in Schedule.PRESETS:
		assert_lte(Schedule.total(Schedule.PRESETS[preset]), Schedule.SPLIT_HOURS, preset)
	assert_eq(Schedule.total(Schedule.DEFAULT), Schedule.SPLIT_HOURS, "No overtime unless you ask for it")


func test_new_workers_take_the_empty_shift():
	var lab := _build(Type.LABORATORIO)
	GameState.day_cycle = 14
	var first := _worker(lab.id, "TECNICO_LABORATORIO")
	assert_true(first.night_shift, "Hired at night, he starts at once")
	var second := _worker(lab.id, "TECNICO_LABORATORIO")
	assert_false(second.night_shift, "The other one covers the day")


func test_solar_generators_only_work_by_day():
	GameState.energy_type = GameData.EnergyType.FOTONICA
	GameState.day_cycle = 14
	assert_false(_worker().night_shift)
	assert_false(_worker().night_shift, "At night there is nothing to do")


# --- La fatica ---

func test_the_usual_hours_hold_forever():
	_build(Type.BAR)
	_build(Type.ADDESTRAMENTO)
	var crew := [_worker(), _worker()]
	var pilot := _sm.recruit("PILOTA")
	_sm.assign_to_robot(pilot)
	_build(Type.HANGAR)
	_hours(24 * 12)
	for s: StaffData in crew + [pilot]:
		assert_lt(s.stanchezza, 40, "%s is not worn out after twelve days" % s.name)
		assert_lt(s.stress, 30, "Nor stressed")


func test_without_a_bar_nobody_breaks_down():
	var w := _worker()
	_hours(24 * 12)
	assert_lt(w.stanchezza, 40)
	assert_lt(w.stress, 60, "Sleeping more is almost enough")


func test_overtime_wears_people_out():
	_build(Type.BAR)
	var w := _worker()
	var calm := _worker()
	w.schedule = Schedule.PRESETS["Straordinari"].duplicate()
	_hours(24 * 4)
	assert_gt(w.stanchezza + w.stress, calm.stanchezza + calm.stress + 15, "After four days it shows")
	assert_lt(w.stanchezza, ShiftManager.EXHAUSTED, "A few days are fine")
	w.schedule = { Schedule.SLEEP: 2, Schedule.PLAY: 0, Schedule.STUDY: 0 }
	var slept_on_duty := false
	for i in 24 * 6:
		_hours(1)
		slept_on_duty = slept_on_duty or (w.on_break == Break.RIPOSO and Schedule.task_at(w) == "")
	assert_true(slept_on_duty, "With two hours of sleep he collapses at work")


func test_tough_people_tire_less():
	var weak := _worker()
	var tough := _worker()
	tough.night_shift = false
	weak.stats["resistenza"] = 1
	tough.stats["resistenza"] = 10
	_hours(11)
	assert_lt(tough.stanchezza, weak.stanchezza)


# --- L'Addestramento ---

func test_training_raises_the_chosen_skill():
	var gym := _build(Type.ADDESTRAMENTO)
	var w := _worker()
	w.focus = "efficienza"
	w.stats["riparazione"] = 1
	_sm.assign_to_room(w, gym.id)
	assert_eq(w.on_break, Break.STUDIO, "Sent by hand")
	var hours := Schedule.hours_needed(5)
	for i in hours - 1:
		assert_eq(_wm.on_cycle(true)["learned"], [])
	assert_eq(w.training, { "efficienza": hours - 1 })
	var learned: Array = _wm.on_cycle(true)["learned"]
	assert_eq(learned.size(), 1)
	assert_string_contains(learned[0], "efficienza (6)")
	assert_eq(w.stats["efficienza"], 6)
	assert_eq(Schedule.training(w), "riparazione", "At the cap of the room he goes on with the lowest")


func test_the_level_of_the_room_is_the_limit():
	assert_eq([1, 2, 3, 4, 5].map(Schedule.cap_of), [6, 7, 8, 9, 10])
	assert_eq(Schedule.skill_cap(), 0, "No room, no training")
	var gym := _build(Type.ADDESTRAMENTO)
	assert_eq(Schedule.skill_cap(), 6)
	gym.level = 3
	assert_eq(Schedule.skill_cap(), 8)
	assert_eq(StaffRules.seats(gym), 9)
	var w := _worker()
	w.stats = { "riparazione": 8, "efficienza": 9, "resistenza": 10 }
	assert_true(Schedule.nothing_to_learn(w))
	assert_gt(Schedule.hours_needed(9), Schedule.hours_needed(2), "The better you are, the longer it takes")


func test_the_library_no_longer_teaches():
	var library := _build(Type.BIBLIOTECA)
	var w := _worker()
	w.stress = 50
	_sm.assign_to_room(w, library.id)
	assert_eq(w.on_break, Break.RELAX)
	for i in 12:
		assert_eq(_wm.on_cycle(true)["learned"], [])
	assert_eq(w.stats["efficienza"], 5)
	assert_lt(w.stress, 20)


# --- Le stanze ---

func test_one_worker_makes_about_what_he_used_to():
	var foundry := _build(Type.FONDERIA)
	var rm := ResourceManager.new()
	add_child_autofree(rm)
	rm.set_process(false)
	var one := _worker(foundry.id)
	one.primary_trait = StaffData.Trait.SOLITARIO
	one.secondary_trait = StaffData.Trait.PRUDENTE
	Schedule.enforced = false
	var before: float = rm.calculate_room_production(foundry.id)["leghe"]
	Schedule.enforced = true
	var day: float = rm.calculate_room_production(foundry.id)["leghe"] * Schedule.work_hours(one)
	assert_between(day / (before * 24.0), 0.7, 1.0, "Twelve hours a day, but faster")
	GameState.day_cycle = 13
	_shifts.on_cycle()
	assert_eq(rm.calculate_room_production(foundry.id)["leghe"], 0.0, "At night it stops")


func test_skill_changes_the_output():
	var foundry := _build(Type.FONDERIA)
	var w := _worker(foundry.id)
	assert_almost_eq(StaffRules.skill_factor(foundry), 1.0, 0.001)
	w.stats["efficienza"] = 10
	assert_almost_eq(StaffRules.skill_factor(foundry), 1.2, 0.001)
	w.stats["efficienza"] = 1
	assert_lt(StaffRules.skill_factor(foundry), 0.9)
	for role: int in StaffData.ROLE_STATS:
		for stat: String in StaffData.ROLE_STATS[role]:
			assert_ne(StaffData.STAT_USES.get(stat, ""), "", "%s is good for something" % stat)


func test_generators_never_leave_the_base_in_the_dark():
	_worker()
	var pm := PowerManager.new()
	add_child_autofree(pm)
	var room: RoomData = GameState.base_graph.nodes[_gen]
	var by_day := pm.get_generator_capacity(room)
	assert_gt(by_day, 0.0)
	var energy := StaffRules.shift_yield(room)
	GameState.day_cycle = 14
	_shifts.on_cycle()
	assert_eq(pm.get_generator_capacity(room), by_day, "Same kW with nobody around")
	assert_between(StaffRules.shift_yield(room) / energy, 0.3, 0.65, "But less Energy")


func test_flow_is_the_mean_of_a_day():
	var foundry := _build(Type.FONDERIA)
	_worker(foundry.id)
	var rm := ResourceManager.new()
	add_child_autofree(rm)
	rm.set_process(false)
	for i in 24:
		_shifts.on_cycle()
		rm._process(ResourceManager.BASE_PRODUCTION_INTERVAL)
	var mean := rm.per_minute("leghe")
	assert_gt(mean, 0.0)
	_shifts.on_cycle()
	rm._process(ResourceManager.BASE_PRODUCTION_INTERVAL)
	assert_almost_eq(rm.per_minute("leghe"), mean, absf(mean) * 0.1, "It does not swing between day and night")


# --- Il pannello ---

func _panel() -> SchedulePanel:
	var panel := SchedulePanel.new()
	add_child_autofree(panel)
	return panel


func _sliders(panel: SchedulePanel, task: String) -> Array:
	return panel.find_children(task.capitalize(), "HSlider", true, false)


func test_panel_has_a_row_for_every_role():
	_build(Type.BAR)
	_worker()
	var panel := _panel()
	panel.open()
	assert_eq(_sliders(panel, Schedule.SLEEP).size(), Role.size())
	assert_true(_sliders(panel, Schedule.PLAY)[0].editable)
	assert_false(_sliders(panel, Schedule.STUDY)[0].editable, "No training room yet")
	var row: int = StaffRules.ROLE_NAMES.keys().find(Role.MANUTENTORE_BASE)
	_sliders(panel, Schedule.SLEEP)[row].value = 5
	assert_eq(GameState.schedules[Role.MANUTENTORE_BASE][Schedule.SLEEP], 5)
	assert_eq(GameState.schedules[Role.PILOTA][Schedule.SLEEP], 6, "Only that role")
	_sliders(panel, Schedule.PLAY)[row].value = Schedule.SPLIT_HOURS
	assert_eq(GameState.schedules[Role.MANUTENTORE_BASE][Schedule.PLAY], 3, "The sum stops at ten")
	assert_eq(int(_sliders(panel, Schedule.PLAY)[row].value), 3, "And the bar goes back")


func test_panel_for_one_person():
	_build(Type.BAR)
	var w := _worker()
	var panel := _panel()
	panel.open(w)
	assert_eq(_sliders(panel, Schedule.SLEEP).size(), 0, "He follows his role")
	panel.find_child("ComeIlRuolo", true, false).button_pressed = false
	await wait_process_frames(2)
	assert_eq(w.schedule, Schedule.DEFAULT)
	_sliders(panel, Schedule.SLEEP)[0].value = 4
	assert_eq(w.schedule[Schedule.SLEEP], 4)
	assert_eq(GameState.schedules[Role.MANUTENTORE_BASE][Schedule.SLEEP], 6)
	panel.find_child("Notte", true, false).pressed.emit()
	assert_true(w.night_shift)


func test_view_opens_the_schedule_and_stops_the_clock():
	var view: Control = load("res://scenes/base_view.tscn").instantiate()
	add_child_autofree(view)
	view.resource_manager.set_process(false)
	var w := _worker()
	view.staff_panel.schedule_button.pressed.emit()
	assert_true(view.schedule_panel.visible)
	assert_true(view.time_paused)
	view.schedule_panel.closed.emit()
	assert_false(view.schedule_panel.visible)
	assert_false(view.time_paused)
	view.open_schedule(w)
	assert_eq(view.schedule_panel.person, w)
	view._close_schedule()
	GameState.day_cycle = 20
	view._on_payroll(true)
	assert_eq(w.on_break, Break.RIPOSO, "The view runs the shifts")
	GameState.resources_changed.emit()
	assert_string_contains(view.hud.clock_label.text, "02:00")
	view.show_staff_panel(true)
	assert_true(view.staff_panel.staff_list.get_children().any(func(entry): return not entry.is_queued_for_deletion() \
		and entry.get_children().any(func(c): return c is Label and "dorme, poi torna a Generatore" in c.text)))


# --- Quello che si vede sulla mappa ---

func test_everyone_trains_with_his_own_program():
	var gym := _build(Type.ADDESTRAMENTO)
	gym.level = 2
	var crew: Array = ["ADDETTO_SICUREZZA", "PILOTA", "TECNICO_HANGAR", "MEDICO"].map(func(role): return _worker(gym.id, role))
	var there: Array = SectionPeople.places(gym, crew, 1.0)["people"]
	var spots: Array = PixelArt.room_info(Type.ADDESTRAMENTO)["spots"]
	assert_eq(there.size(), 4)
	for p: Dictionary in there:
		var liked: Dictionary = spots[StaffVisuals.TRAINING_SPOTS[p["staff"].role][0]]
		assert_eq(p["pose"], liked["pose"], StaffRules.ROLE_NAMES[p["staff"].role])
		assert_eq(p["pos"], Vector2(liked["x"], liked["y"]))
	assert_eq(StaffVisuals.describe(crew[1], gym), "si allena al simulatore")
	assert_eq(StaffVisuals.describe(crew[0], gym), "si allena al poligono")


func test_a_room_at_rest_shows_it():
	var view: Control = load("res://scenes/base_view.tscn").instantiate()
	add_child_autofree(view)
	view.resource_manager.set_process(false)
	var foundry := _build(Type.FONDERIA)
	_worker(foundry.id)
	assert_does_not_have(view._room_signs(foundry.id), "fuori_turno")
	GameState.day_cycle = 15
	_shifts.on_cycle()
	assert_has(view._room_signs(foundry.id), "fuori_turno")
	assert_does_not_have(view._room_signs(foundry.id), "senza_personale")
	view._on_room_selected(foundry.id)
	assert_string_contains(view.info_label.text, "nessuno di turno")
	assert_string_contains(view.info_label.text, "Coperta 12 ore su 24")
	for key in ["senza_personale", "fuori_turno"]:
		assert_true(SectionView.SIGN_NAMES.has(key))
		assert_has(PixelArt.spec()["signs"]["names"], key)
	assert_eq(SectionArt.frame_of(foundry, 3.0), 0, "The machines are still")


func test_an_alarm_at_night_still_launches():
	var hangar := _build(Type.HANGAR)
	_worker(hangar.id, "TECNICO_HANGAR")
	for room: RoomData in GameState.base_graph.nodes.values():
		room.is_active = room.type != Type.ALLOGGI
	_build(Type.ALLOGGI)
	var pilot := _sm.recruit("PILOTA")
	_sm.assign_to_robot(pilot)
	GameState.day_cycle = 5
	_shifts.on_cycle()
	var awake := ScrambleTime.travel_time(ScrambleTime.start_room(pilot, hangar.id), hangar.id)
	GameState.day_cycle = 20
	_shifts.on_cycle()
	assert_eq(ScrambleTime.launch_hangar(), hangar.id)
	var asleep := ScrambleTime.travel_time(ScrambleTime.start_room(pilot, hangar.id), hangar.id)
	assert_gt(asleep, awake, "From his bed it takes longer")


func test_the_advisor_explains_the_night():
	var rm := ResourceManager.new()
	add_child_autofree(rm)
	rm.set_process(false)
	var advisor := AdvisorManager.new()
	add_child_autofree(advisor)
	advisor.resources = rm
	var foundry := _build(Type.FONDERIA)
	_worker(foundry.id)
	assert_null(advisor._idle_room())
	GameState.day_cycle = 15
	_shifts.on_cycle()
	assert_eq(advisor._idle_room(), foundry)
	var advice: Dictionary = advisor._advice().filter(func(a): return a["id"] == "di_notte")[0]
	assert_string_contains(advice["text"], "Fonderia")
	assert_ne(ManualPages.page(advice["page"]), {})
	assert_string_contains(ManualPages.live("orari", rm, {}), "Fonderia")
	var second := _worker(foundry.id)
	assert_true(second.night_shift, "The second one takes the night")
	_shifts.on_cycle()
	assert_null(advisor._idle_room())


func test_a_raid_wakes_the_guards():
	var house := _build(Type.GUARDIOLA)
	var guard := _worker(house.id, "ADDETTO_SICUREZZA")
	GameState.day_cycle = 20
	_shifts.on_cycle()
	assert_eq(guard.on_break, Break.RIPOSO)
	assert_eq(StaffRules.workers(house), [], "No patrols while he sleeps")
	assert_eq(RaidManager.ready_guards(), [guard], "But he comes when they break in")
	for room: RoomData in GameState.base_graph.nodes.values():
		room.powered = room.type != Type.ALLOGGI
	_shifts.on_cycle()
	assert_eq(guard.assigned_room_id, -1, "The quarters are dark: he sleeps where he can")
	assert_eq(RaidManager.home_of(guard), house.id)
	assert_eq(RaidManager.ready_guards(), [guard])
