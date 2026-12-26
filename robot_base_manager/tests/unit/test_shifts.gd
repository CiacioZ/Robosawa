# test_shifts.gd - Turni automatici (ShiftManager)
# Lavoratori e Piloti vanno in pausa da soli (Alloggi se stanchi, stanza relax se
# stressati, Infermeria se feriti) e tornano al loro posto quando si sono ripresi.
# Con i turni forzati nessuno va in pausa.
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


func _room(id: int) -> RoomData:
	return GameState.base_graph.nodes[id]


func _build(type: int) -> RoomData:
	return _room(_bm.build_room(type, Vector2i.ZERO, _gen))


func _worker(room_id: int = _gen, role: String = "MANUTENTORE_BASE") -> StaffData:
	var s := _sm.recruit(role)
	assert_true(_sm.assign_to_room(s, room_id))
	return s


# --- Riposo ---

func test_tired_worker_rests_and_comes_back():
	var w := _worker()
	var colleague := _worker()
	assert_eq(w.post_room_id, _gen)
	w.stanchezza = ShiftManager.REST_AT
	_shifts.on_cycle()
	assert_eq(w.on_break, Break.RIPOSO)
	assert_eq(_room(w.assigned_room_id).type, Type.ALLOGGI)
	assert_eq(w.post_room_id, _gen, "The post is still his")
	assert_eq(StaffRules.worker_count(_room(_gen)), 1, "On a break he does not count")
	assert_string_contains(ShiftManager.describe(w), "riposa, poi torna a Generatore")
	w.stanchezza = ShiftManager.REST_UNTIL + 1
	_shifts.on_cycle()
	assert_eq(w.on_break, Break.RIPOSO, "Not rested yet")
	w.stanchezza = ShiftManager.REST_UNTIL
	_shifts.on_cycle()
	assert_eq(w.on_break, Break.NONE)
	assert_eq(w.assigned_room_id, _gen)
	assert_eq(colleague.on_break, Break.NONE)


func test_nobody_leaves_his_room_uncovered():
	var bar := _build(Type.BAR)
	var w := _worker()
	w.stanchezza = 100
	w.stress = ShiftManager.RELAX_AT
	_shifts.on_cycle()
	assert_eq(w.on_break, Break.NONE, "The only worker stays, however tired")
	assert_true(StaffRules.is_staffed(_room(_gen)), "The room keeps running")
	assert_lt(w.get_work_efficiency(), 0.75, "But he works badly")
	w.stress = ShiftManager.BREAKDOWN_STRESS
	_shifts.on_cycle()
	assert_eq(w.assigned_room_id, bar.id, "Only close to a breakdown does he walk out")
	assert_false(StaffRules.is_staffed(_room(_gen)))


func test_two_workers_take_turns():
	var a := _worker()
	var b := _worker()
	a.stanchezza = ShiftManager.REST_AT
	b.stanchezza = ShiftManager.REST_AT
	_shifts.on_cycle()
	assert_eq(a.on_break, Break.RIPOSO)
	assert_eq(b.on_break, Break.NONE, "The last one at work waits for the colleague")
	assert_true(StaffRules.is_staffed(_room(_gen)), "The room never stops")
	b.stanchezza = 100
	_shifts.on_cycle()
	assert_eq(b.on_break, Break.NONE)
	a.stanchezza = ShiftManager.REST_UNTIL
	_shifts.on_cycle()
	assert_eq(a.on_break, Break.NONE, "A is back")
	_shifts.on_cycle()
	assert_eq(b.on_break, Break.RIPOSO, "Now B can go")
	assert_true(StaffRules.is_staffed(_room(_gen)))


func test_resting_goes_where_nobody_clashes():
	var a := _worker()
	_worker()
	var rival := _sm.recruit("PILOTA")
	rival.primary_trait = StaffData.Trait.AGGRESSIVO
	rival.secondary_trait = StaffData.Trait.IMPULSIVO
	a.primary_trait = StaffData.Trait.PRUDENTE
	a.secondary_trait = StaffData.Trait.ANALITICO
	if a.is_compatible_with(rival):
		pass_test("These traits do not clash")
		return
	# Il rivale è negli Alloggi più vuoti: si va negli altri
	_sm.assign_to_room(rival, _quarters)
	a.stanchezza = ShiftManager.REST_AT
	_shifts.on_cycle()
	assert_eq(a.on_break, Break.RIPOSO)
	assert_ne(a.assigned_room_id, _quarters)


func test_resting_worker_keeps_his_place():
	for i in 3:
		_worker()
	GameState.staff[0].stanchezza = ShiftManager.REST_AT
	_shifts.on_cycle()
	assert_eq(StaffRules.worker_count(_room(_gen)), 2)
	assert_eq(StaffRules.posted_count(_room(_gen)), 3)
	var fourth := _sm.recruit("MANUTENTORE_BASE")
	assert_false(_sm.assign_to_room(fourth, _gen), "The place of who is resting is not free")
	assert_string_contains(StaffRules.describe(_room(_gen)), "1 in pausa")


# --- Relax e cure ---

func test_stressed_worker_goes_to_a_relax_room():
	var bar := _build(Type.BAR)
	var w := _worker()
	_worker()
	w.stress = ShiftManager.RELAX_AT
	_shifts.on_cycle()
	assert_eq(w.on_break, Break.RELAX)
	assert_eq(w.assigned_room_id, bar.id)
	w.stress = ShiftManager.RELAX_UNTIL
	_shifts.on_cycle()
	assert_eq(w.assigned_room_id, _gen)


func test_no_relax_room_no_break():
	var w := _worker()
	w.stress = 100
	_shifts.on_cycle()
	assert_eq(w.on_break, Break.NONE)
	assert_eq(w.assigned_room_id, _gen)


func test_injured_worker_goes_to_the_infirmary_only_with_a_medic():
	var infirmary := _build(Type.INFERMERIA)
	var w := _worker()
	w.salute = ShiftManager.CURE_AT - 1
	_shifts.on_cycle()
	assert_eq(w.on_break, Break.NONE, "No Medico, no point in going")
	_worker(infirmary.id, "MEDICO")
	_shifts.on_cycle()
	assert_eq(w.on_break, Break.CURE)
	assert_eq(w.assigned_room_id, infirmary.id)
	w.salute = ShiftManager.CURE_UNTIL
	_shifts.on_cycle()
	assert_eq(w.assigned_room_id, _gen)


func test_traumatized_staff_goes_to_the_infirmary():
	var infirmary := _build(Type.INFERMERIA)
	_worker(infirmary.id, "MEDICO")
	var hangar := _build(Type.HANGAR)
	var pilot := _sm.recruit("PILOTA")
	_sm.assign_to_robot(pilot)
	_sm.assign_to_room(pilot, hangar.id)
	pilot.trauma = StaffData.TRAUMATIZED
	_shifts.on_cycle()
	assert_eq(pilot.on_break, Break.CURE, "A traumatized pilot breaks down in combat: therapy first")
	assert_eq(pilot.assigned_room_id, infirmary.id)
	pilot.trauma = StaffData.SHAKEN
	_shifts.on_cycle()
	assert_eq(pilot.on_break, Break.CURE, "Until he is calm again")
	pilot.trauma = StaffData.SHAKEN - 1
	_shifts.on_cycle()
	assert_eq(pilot.assigned_room_id, hangar.id)
	var lone := _worker()
	lone.trauma = 80
	_shifts.on_cycle()
	assert_eq(lone.on_break, Break.NONE, "The last worker of a room stays")


func test_one_break_leads_to_the_next():
	var bar := _build(Type.BAR)
	var w := _worker()
	_worker()
	w.stress = 90
	w.stanchezza = 100
	_shifts.on_cycle()
	assert_eq(w.assigned_room_id, bar.id, "Stress first")
	w.stress = 10
	_shifts.on_cycle()
	assert_eq(w.on_break, Break.RIPOSO, "Then straight to bed, without going back to work")
	assert_eq(_room(w.assigned_room_id).type, Type.ALLOGGI)


# --- Piloti ---

func test_pilots_take_breaks_too():
	var bar := _build(Type.BAR)
	var hangar := _build(Type.HANGAR)
	var waiting := _sm.recruit("PILOTA")
	_sm.assign_to_robot(waiting)
	_sm.assign_to_room(waiting, hangar.id)
	var loose := _sm.recruit("PILOTA")
	_sm.assign_to_robot(loose)
	waiting.stanchezza = ShiftManager.REST_AT
	loose.stress = ShiftManager.RELAX_AT
	_shifts.on_cycle()
	assert_eq(waiting.on_break, Break.RIPOSO)
	assert_true(waiting.assigned_to_robot, "Still in the crew")
	assert_eq(loose.assigned_room_id, bar.id)
	loose.stress = 0
	_shifts.on_cycle()
	assert_eq(loose.assigned_room_id, -1, "Back to having no room")
	assert_eq(loose.on_break, Break.NONE)


# --- Chi non va in pausa ---

func test_people_placed_by_hand_in_care_rooms_stay_there():
	var guest := _sm.recruit("ADDETTO_SICUREZZA")
	_sm.assign_to_room(guest, _quarters)
	guest.stress = 100
	guest.stanchezza = 0
	_build(Type.BAR)
	_shifts.on_cycle()
	assert_eq(guest.assigned_room_id, _quarters)
	assert_eq(guest.on_break, Break.NONE)


func test_manual_break_returns_to_the_post_by_itself():
	var w := _worker()
	w.stanchezza = 60
	assert_true(_sm.assign_to_room(w, _quarters), "Sent to rest by hand")
	assert_eq(w.on_break, Break.RIPOSO)
	assert_eq(w.post_room_id, _gen)
	w.stanchezza = ShiftManager.REST_UNTIL
	_shifts.on_cycle()
	assert_eq(w.assigned_room_id, _gen)


func test_unassigning_clears_the_post():
	var w := _worker()
	_worker()
	w.stanchezza = 100
	_shifts.on_cycle()
	assert_eq(w.on_break, Break.RIPOSO)
	_sm.unassign(w)
	assert_eq(w.post_room_id, -1)
	assert_eq(w.on_break, Break.NONE)
	w.stanchezza = 0
	_shifts.on_cycle()
	assert_eq(w.assigned_room_id, -1, "Nothing to go back to")


func test_mad_staff_goes_to_calm_down():
	var bar := _build(Type.BAR)
	var w := _worker()
	w.stress = 95
	w.mad = true
	_shifts.on_cycle()
	assert_eq(w.assigned_room_id, bar.id, "A mad worker does not work anyway: to the Bar")
	assert_eq(w.on_break, Break.RELAX)
	w.mad = false
	w.stress = ShiftManager.RELAX_UNTIL
	_shifts.on_cycle()
	assert_eq(w.assigned_room_id, _gen, "Calm again: back to work")


func test_catatonic_staff_is_left_alone():
	var w := _worker()
	w.stanchezza = 100
	w.catatonic_cycles = 3
	_shifts.on_cycle()
	assert_eq(w.assigned_room_id, _gen)


# --- Allarme e turni forzati ---

func test_alarm_keeps_the_hangar_crew_at_work():
	var hangar := _build(Type.HANGAR)
	var tech := _worker(hangar.id, "TECNICO_HANGAR")
	_worker(hangar.id, "TECNICO_HANGAR")
	var other := _worker()
	_worker()
	tech.stanchezza = 100
	_shifts.on_cycle()
	assert_eq(tech.on_break, Break.RIPOSO)
	WorldManager.start_attack([WorldData.REGIONS.keys()[0]])
	other.stanchezza = 100
	_shifts.on_cycle()
	assert_eq(tech.assigned_room_id, hangar.id, "Recalled: the Robot must launch")
	assert_eq(other.on_break, Break.RIPOSO, "The others rest as usual")
	_shifts.on_cycle()
	assert_eq(tech.on_break, Break.NONE, "No break at the Hangar during an alarm")


func test_forced_shifts_recall_everyone_and_cost_stress():
	var w := _worker()
	_worker()
	w.stanchezza = 100
	_shifts.on_cycle()
	assert_eq(w.on_break, Break.RIPOSO)
	GameState.forced_shifts = true
	_shifts.on_cycle()
	assert_eq(w.assigned_room_id, _gen, "Back at once")
	var stress := w.stress
	_shifts.on_cycle()
	assert_eq(w.on_break, Break.NONE, "Nobody rests")
	assert_eq(w.stress, stress + ShiftManager.FORCED_STRESS)
	GameState.forced_shifts = false
	_shifts.on_cycle()
	assert_eq(w.on_break, Break.RIPOSO, "Back to normal")


func test_new_game_starts_with_normal_shifts():
	GameState.forced_shifts = true
	GameState.start_new_game("Altro", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	assert_false(GameState.forced_shifts)


# --- Stanze che cambiano ---

func test_destroyed_post_frees_the_worker():
	var w := _worker()
	_worker()
	w.stanchezza = 100
	_shifts.on_cycle()
	var dm := DamageManager.new()
	add_child_autofree(dm)
	dm.set_process(false)
	dm._destroy_room(_gen)
	w.stanchezza = 0
	_shifts.on_cycle()
	assert_eq(w.post_room_id, -1)
	assert_eq(w.assigned_room_id, -1)
	assert_eq(w.on_break, Break.NONE)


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


# --- Salvataggio e interfaccia ---

func test_breaks_survive_save_and_load():
	var w := _worker()
	_worker()
	w.stanchezza = 100
	_shifts.on_cycle()
	GameState.forced_shifts = true
	var saver := SaveManager.new()
	add_child_autofree(saver)
	var path := "user://test_shift_save.json"
	assert_eq(saver.save_game(path), OK)
	GameState.start_new_game("Altro", GameData.EnergyType.MAGNETICA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	assert_eq(saver.load_game(path), OK)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var loaded: StaffData = GameState.staff.filter(func(s): return s.id == w.id)[0]
	assert_eq(loaded.on_break, Break.RIPOSO)
	assert_eq(loaded.post_room_id, _gen)
	assert_true(GameState.forced_shifts)
	GameState.forced_shifts = false


func test_view_runs_the_shifts_and_the_emergency_switch():
	var view: Control = load("res://scenes/base_view.tscn").instantiate()
	add_child_autofree(view)
	view.resource_manager.set_process(false)
	var w := _worker()
	_worker()
	w.stanchezza = 100
	view._on_payroll(true)
	assert_eq(w.on_break, Break.RIPOSO)
	assert_true(view.staff_panel.staff_list.get_children().any(func(entry): return not entry.is_queued_for_deletion() \
		and entry.get_children().any(func(c): return c is Label and "in pausa: riposa" in c.text)))
	view.staff_panel.forced_shifts_check.button_pressed = true
	assert_true(GameState.forced_shifts)
	assert_eq(w.assigned_room_id, _gen, "Recalled at once")
	assert_true(GameState.event_log.any(func(e): return "Turni forzati" in e["text"]))
	view.staff_panel.forced_shifts_check.button_pressed = false
	assert_false(GameState.forced_shifts)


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

