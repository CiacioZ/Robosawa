# test_canteen.gd - La Mensa: posti, chi resta in piedi, Stress, amicizie, orari e disegni (varietà, passo 3)
extends GutTest

const Type := RoomData.RoomType
const Break := ShiftManager.Break
const DINNER := 12          # l'ora in cui finisce il turno di giorno
const BREAKFAST := 0        # quella del turno di notte

var _bm: BaseManager
var _sm: StaffManager
var _shifts: ShiftManager
var _wm: WellbeingManager
var _gen: int


func before_each() -> void:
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
	for i in 4:
		_bm.build_room(Type.ALLOGGI, Vector2i(10, 5))


func after_each() -> void:
	StaffRules.enforced = false
	Schedule.enforced = false


func _canteen() -> RoomData:
	return GameState.base_graph.nodes[_bm.build_room(Type.MENSA, Vector2i.ZERO, _gen)]


## Tanti Piloti del Robot, tutti dello stesso turno: per loro l'orario vale anche senza una stanza.
func _crowd(n: int, night := false) -> Array:
	var people := []
	for i in n:
		var s := StaffData.new()
		s.role = StaffData.Role.PILOTA
		s.id = 100 + GameState.staff.size()
		s.name = "Prova %d" % s.id
		s.stats = { "attacco": 5, "difesa": 5, "agilita": 5 }
		s.assigned_to_robot = true
		s.night_shift = night
		s.stress = 20
		s.stanchezza = 20
		GameState.staff.append(s)
		people.append(s)
	return people


func _at(hour: int) -> void:
	GameState.day_cycle = hour
	_shifts.on_cycle()


func _seated(room: RoomData) -> Array:
	return GameState.staff.filter(func(s): return s.assigned_room_id == room.id)


# --- I posti ---

func test_more_seats_at_every_level() -> void:
	assert_eq(Canteen.seats(), 0, "No Canteen, no seats")
	var room := _canteen()
	assert_eq(Canteen.seats(), Canteen.SEATS)
	room.level = 3
	assert_eq(Canteen.seats(), Canteen.SEATS + 2 * Canteen.SEATS_PER_LEVEL)
	assert_eq(StaffRules.seats(room), Canteen.seats())
	room.is_active = false
	assert_eq(Canteen.seats(), 0, "In the dark nobody eats there")


func test_the_whole_shift_arrives_together() -> void:
	var room := _canteen()
	var day := _crowd(5)
	var night := _crowd(3, true)
	_at(DINNER)
	assert_eq(_seated(room), day)
	assert_true(day.all(func(s): return s.on_break == Break.PASTO))
	assert_eq(Canteen.peak(), { "hour": DINNER, "people": 5 })
	assert_eq(Canteen.left_out(), 0)
	assert_eq(Canteen.sittings(), ["Alle 06:00 ci vanno in 3.", "Alle 18:00 ci vanno in 5."] as Array[String])
	_at(DINNER + Schedule.MEAL_HOURS)
	assert_eq(_seated(room), [], "Two hours, then off to rest")
	_at(24 + BREAKFAST)
	assert_eq(_seated(room), night, "The night shift eats at dawn")


func test_half_the_seats_are_enough_with_two_shifts() -> void:
	_canteen()
	var everyone := _crowd(14)
	assert_eq(Canteen.left_out(), 14 - Canteen.SEATS)
	for i in 7:
		everyone[i].night_shift = true
	assert_eq(Canteen.left_out(), 0, "Seven at dusk and seven at dawn")


func test_a_different_one_is_left_out_every_day() -> void:
	var room := _canteen()
	var people := _crowd(Canteen.SEATS + 2)
	var out := {}
	for day in 5:
		_at(24 * day + DINNER)
		assert_eq(_seated(room).size(), Canteen.SEATS, "Never more than the seats")
		for s: StaffData in people:
			if s.assigned_room_id != room.id:
				out[s.id] = true
				assert_eq(s.on_break, Break.PASTO, "He eats all the same")
				assert_eq(GameState.base_graph.nodes[s.assigned_room_id].type, Type.ALLOGGI)
		_at(24 * day + DINNER + 5)
	assert_gt(out.size(), 2, "Not always the same two")


func test_who_starts_eating_in_his_room_does_not_run_back_and_forth() -> void:
	var room := _canteen()
	room.is_active = false
	var s: StaffData = _crowd(1)[0]
	_at(DINNER)
	var place := s.assigned_room_id
	assert_ne(place, room.id)
	room.is_active = true
	_at(DINNER + 1)
	assert_eq(s.assigned_room_id, place, "He finishes his meal where he began")


# --- Che cosa cambia ---

func test_at_the_table_the_day_is_forgotten() -> void:
	var room := _canteen()
	var people := _crowd(Canteen.FEW + 2)
	_at(DINNER)
	_wm.on_cycle(true)
	for s: StaffData in people:
		if s.assigned_room_id == room.id:
			assert_eq([s.stress, s.stanchezza], [20 - Canteen.RELIEF, 20 - Canteen.REST])
		else:
			assert_gte(s.stress, 20 + Canteen.ALONE - 2, "Alone in his room")


func test_a_handful_of_people_do_without() -> void:
	var few := _crowd(Canteen.FEW - 1)
	assert_false(Canteen.is_needed())
	_at(DINNER)
	_wm.on_cycle(true)
	assert_true(few.all(func(p): return p.stress <= 20), "Nobody minds")
	_crowd(1)
	assert_true(Canteen.is_needed())
	few[0].stress = 20
	_wm.on_cycle(true)
	assert_gt(few[0].stress, 20, "Now they do")


func test_eating_together_makes_friends_or_quarrels() -> void:
	var room := _canteen()
	var harmony := HarmonyManager.new()
	var relations := RelationsManager.new()
	add_child_autofree(harmony)
	add_child_autofree(relations)
	relations.setup(harmony)
	var people := _crowd(3)
	for s: StaffData in people:
		s.primary_trait = StaffData.Trait.SOLITARIO
		s.secondary_trait = StaffData.Trait.PRUDENTE
	_at(DINNER)
	assert_eq(_seated(room).size(), 3)
	var before := RelationsManager.get_relation(people[0].id, people[1].id)
	assert_true(people[0].is_compatible_with(people[1]))
	relations.on_cycle([1.0, 1.0, 1.0])
	assert_eq(RelationsManager.get_relation(people[0].id, people[1].id), before + Canteen.TOGETHER)
	# Uno che non va d'accordo con nessuno
	var pair := _clash()
	people[2].primary_trait = pair[0]
	people[0].primary_trait = pair[1]
	assert_false(people[0].is_compatible_with(people[2]))
	assert_eq(relations.on_cycle([1.0, 1.0, 1.0]), [], "Most of the times they just look at their plates")
	var said: Array = relations.on_cycle([0.0, 0.0, 0.0])
	assert_eq(said.size(), 1 if people[1].is_compatible_with(people[2]) else 2)
	assert_string_contains(said[0], "a tavola")


## Due caratteri che non si sopportano.
func _clash() -> Array:
	for a: int in StaffData.Trait.values():
		for b: int in StaffData.Trait.values():
			var x := StaffData.new()
			var y := StaffData.new()
			x.primary_trait = a
			y.primary_trait = b
			x.secondary_trait = StaffData.Trait.PRUDENTE
			y.secondary_trait = StaffData.Trait.PRUDENTE
			if not x.is_compatible_with(y):
				return [a, b]
	return []


func test_nobody_is_sent_there_by_hand() -> void:
	var room := _canteen()
	var s := _sm.recruit("MANUTENTORE_BASE")
	assert_string_contains(_sm.assign_error(s, room.id), "da soli")
	room.hp -= 10
	assert_eq(_sm.assign_error(s, room.id), "", "But a Maintainer can go and fix it")


# --- Pannelli, consigli, salvataggi ---

func test_the_schedule_panel_counts_the_seats() -> void:
	var panel := SchedulePanel.new()
	add_child_autofree(panel)
	_crowd(4)
	panel.open()
	var text: Label = panel.find_child("Meals", true, false).get_node("Text")
	assert_string_contains(text.text, "In 4 ci si arrangia")
	_crowd(Canteen.FEW)
	panel.open()
	text = panel.find_child("Meals", true, false).get_node("Text")
	assert_string_contains(text.text, "Costruiscila")
	_canteen()
	panel.open()
	text = panel.find_child("Meals", true, false).get_node("Text")
	assert_string_contains(text.text, "%d posti a tavola" % Canteen.SEATS)
	assert_string_contains(text.text, "Alle 18:00 ci vanno in 14.")
	assert_string_contains(text.text, "in 6 restano senza posto")


func test_the_advisor_asks_for_a_canteen_then_for_a_bigger_one() -> void:
	var rm := ResourceManager.new()
	var advisor := AdvisorManager.new()
	rm.set_process(false)
	add_child_autofree(rm)
	add_child_autofree(advisor)
	advisor.resources = rm
	var now := func() -> Array: return advisor._advice().filter(func(a): return a["when"].call()).map(func(a): return a["id"])
	_crowd(Canteen.FEW - 1)
	assert_does_not_have(now.call(), "senza_mensa")
	_crowd(1)
	assert_has(now.call(), "senza_mensa")
	_canteen()
	assert_does_not_have(now.call(), "senza_mensa")
	assert_has(now.call(), "mensa_piccola")
	for advice: Dictionary in advisor._advice().filter(func(a): return "mensa" in a["id"]):
		assert_ne(ManualPages.page(advice["page"]), {})
	assert_string_contains(ManualPages.live("mensa", rm, {}), "%d posti" % Canteen.SEATS)


func test_old_schedules_make_room_for_the_meal() -> void:
	assert_eq(Schedule.fitted({ Schedule.SLEEP: 7, Schedule.PLAY: 3, Schedule.STUDY: 2 }), Schedule.DEFAULT)
	assert_eq(Schedule.fitted({ Schedule.SLEEP: 12, Schedule.PLAY: 0, Schedule.STUDY: 0 }), { Schedule.SLEEP: 10, Schedule.PLAY: 0, Schedule.STUDY: 0 })
	assert_eq(Schedule.fitted({ Schedule.SLEEP: 0, Schedule.PLAY: 0, Schedule.STUDY: 12 }), { Schedule.SLEEP: 0, Schedule.PLAY: 0, Schedule.STUDY: 10 })
	assert_eq(Schedule.fitted(Schedule.PRESETS["Straordinari"]), Schedule.PRESETS["Straordinari"], "Overtime stays overtime")


# --- Quello che si vede ---

func test_people_sit_down_or_stand_with_a_tray() -> void:
	var room := _canteen()
	room.level = 3
	var people := _crowd(14)
	_at(DINNER)
	assert_eq(_seated(room).size(), 14)
	var there: Array = SectionPeople.places(room, people, 1.0)["people"]
	assert_eq(there.size(), 14)
	assert_eq(there.filter(func(p): return p["pose"] == "mangia").size(), 8, "Eight stools at the long table")
	assert_true(there.all(func(p): return p["pose"] in ["mangia", StaffVisuals.STANDING_MEAL, "cammina"]))
	assert_eq(StaffVisuals.describe(people[0], room), "mangia in Mensa")
	for pose in ["mangia", StaffVisuals.STANDING_MEAL]:
		assert_has(PixelArt.sprite()["poses"], pose)
	assert_ne(PixelArt.room_info(Type.MENSA)["front"]["image"], "", "The table is drawn over the people")
	assert_not_null(PixelArt.texture(PixelArt.room_info(Type.MENSA)["front"]["image"]))


func test_alone_in_his_room_he_holds_the_tray() -> void:
	var s: StaffData = _crowd(1)[0]
	_at(DINNER)
	var place: RoomData = GameState.base_graph.nodes[s.assigned_room_id]
	assert_eq(StaffVisuals.activity(s, place), StaffVisuals.STANDING_MEAL)
	assert_string_contains(StaffVisuals.describe(s, place), "non c'è una Mensa")
	var there: Array = SectionPeople.places(place, [s], 1.0)["people"]
	assert_true(there[0]["pose"] in [StaffVisuals.STANDING_MEAL, "cammina"], "Not in bed: he is eating")
