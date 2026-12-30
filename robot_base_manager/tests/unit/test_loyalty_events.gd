# test_loyalty_events.gd - Unit test di Lealtà (GDD §4.4) ed eventi tra il personale (§4.5)
# Effetti della Lealtà, cosa la cambia, disobbedienza in combattimento, eventi
# (rissa, richiesta di aumento, crisi di panico) e le tre risposte.
extends GutTest

const Choice := StaffEventsManager.Choice

var _ev: StaffEventsManager
var _lm: LoyaltyManager
var _sm: StaffManager
var _bm: BaseManager
var _hm: HarmonyManager


func before_each():
	seed(33)        # anche il primo nemico e chi si presenta sono a caso
	GameState.start_new_game("Test", GameData.EnergyType.XENOBIOLOGIA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 100, "dati": 1000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_sm = StaffManager.new()
	add_child_autofree(_sm)
	_hm = HarmonyManager.new()
	add_child_autofree(_hm)
	_lm = LoyaltyManager.new()
	add_child_autofree(_lm)
	_ev = StaffEventsManager.new()
	_ev.setup(_hm, _sm)
	add_child_autofree(_ev)
	for i in range(4):
		_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO)
	GameState.resources["fondi"] = 100


func _recruit(n: int, role: String = "PILOTA") -> Array[StaffData]:
	var result: Array[StaffData] = []
	for i in range(n):
		var s := _sm.recruit(role)
		s.stats = { "attacco": 5, "difesa": 5, "tecnica": 5 }
		result.append(s)
	return result


func _event_of(type: StaffEventsManager.EventType) -> Dictionary:
	for e in _ev.possible_events():
		if e["type"] == type:
			return e
	return {}


# --- Lealtà ---

func test_loyalty_effects():
	var s := StaffData.new()
	assert_almost_eq(s.get_efficiency(), 1.0, 0.001)
	assert_eq(s.disobedience_chance(), 0.0)
	s.lealta = StaffData.LOYAL
	assert_almost_eq(s.get_efficiency(), 1.1, 0.001, "Loyal: +10%")
	s.lealta = 0
	assert_almost_eq(s.get_efficiency(), 0.8, 0.001, "Disloyal: -20%")
	assert_almost_eq(s.disobedience_chance(), StaffData.MAX_DISOBEDIENCE, 0.001)
	s.lealta = StaffData.DISLOYAL
	assert_eq(s.disobedience_chance(), 0.0)


func test_loyalty_from_salaries():
	var s: StaffData = _recruit(1)[0]
	for i in range(LoyaltyManager.PAY_PERIOD):
		_lm.on_cycle(true)
	assert_eq(s.lealta, 50 + LoyaltyManager.PAID_LOYALTY, "A minute of regular pay")
	GameState.unpaid_staff = [s.id]
	_lm.on_cycle(false)
	assert_eq(s.lealta, 50 + LoyaltyManager.PAID_LOYALTY - LoyaltyManager.UNPAID_LOYALTY)


func test_loyalty_from_combat_and_deaths():
	var pilots := _recruit(2)
	LoyaltyManager.on_combat_ended(true, pilots)
	assert_eq(pilots[0].lealta, 50 + LoyaltyManager.VICTORY_LOYALTY)
	LoyaltyManager.on_death()
	assert_eq(pilots[1].lealta, 50 + LoyaltyManager.VICTORY_LOYALTY - LoyaltyManager.DEATH_LOYALTY)


func test_raise_increases_salary():
	var rm := ResourceManager.new()
	add_child_autofree(rm)
	var s: StaffData = _recruit(1)[0]
	s.salary_bonus = 2
	GameState.resources["fondi"] = 0
	rm.process_payroll()
	assert_eq(GameState.resources["fondi"], WorldManager.funding() - 3)


# --- Disobbedienza in combattimento ---

func _combat_crew(lealta: int) -> CombatManager:
	var cm := CombatManager.new()
	add_child_autofree(cm)
	_bm.build_room(RoomData.RoomType.HANGAR, Vector2i.ZERO)
	for p in _recruit(3):
		p.lealta = lealta
		_sm.assign_to_robot(p)
	assert_true(cm.start_combat())
	for enemy in cm.enemies:
		enemy["hp"] = 100000
	return cm


func test_disloyal_pilots_refuse_offensive_orders():
	seed(21)
	var cm := _combat_crew(0)
	var refusals := 0
	for i in range(30):
		var r := cm.resolve_shooter_turn("attacca")
		refusals += r["refused"].size()
		for nav in cm.navicelle:
			nav["hp"] = nav["max_hp"]
	assert_gt(refusals, 0, "Some orders refused in 30 turns")
	# Gli ordini difensivi non si rifiutano mai
	for i in range(20):
		assert_true(cm.resolve_shooter_turn("difendi")["refused"].is_empty())
		for nav in cm.navicelle:
			nav["hp"] = nav["max_hp"]


func test_loyal_pilots_never_refuse():
	seed(21)
	var cm := _combat_crew(50)
	for i in range(30):
		assert_true(cm.resolve_shooter_turn("attacca")["refused"].is_empty())
		for nav in cm.navicelle:
			nav["hp"] = nav["max_hp"]


func test_disloyal_crew_refuses_boss_attack():
	seed(4)
	var cm := _combat_crew(0)
	cm._transition_to_robot()
	var refused := false
	for i in range(40):
		cm.boss["hp"] = 100000
		GameState.robot.hp = GameState.robot.max_hp
		var r := cm.resolve_robot_turn("maglio_perforante")
		if r["refused"]:
			refused = true
			assert_eq(r["dealt"], 0, "Refused attack deals no damage")
			assert_eq(r["command"], "scudo_energetico", "The crew defends instead")
	assert_true(refused)


# --- Eventi: condizioni ---

func test_events_need_conditions():
	_recruit(2)
	assert_true(_ev.possible_events().is_empty(), "Calm base: no events")


func test_fight_between_enemies():
	var pair := _recruit(2)
	RelationsManager.modify(pair[0].id, pair[1].id, -40)
	pair[0].assigned_room_id = 1
	pair[1].assigned_room_id = 2
	assert_true(_event_of(StaffEventsManager.EventType.RISSA).is_empty(), "Different rooms: no fight")
	pair[1].assigned_room_id = 1
	var e := _event_of(StaffEventsManager.EventType.RISSA)
	assert_false(e.is_empty())
	assert_eq(e["staff"], [pair[0], pair[1]])
	assert_string_contains(e["text"], pair[0].name)


func test_fight_truce_after_resolution():
	var pair := _recruit(2)
	RelationsManager.modify(pair[0].id, pair[1].id, -40)
	pair[0].assigned_room_id = 1
	pair[1].assigned_room_id = 1
	_ev.resolve(_event_of(StaffEventsManager.EventType.RISSA), Choice.AUTORITARIO)
	assert_true(_event_of(StaffEventsManager.EventType.RISSA).is_empty(), "Truce right after a fight")
	for i in range(StaffEventsManager.FIGHT_PAIR_COOLDOWN):
		_ev.on_cycle([0.999])
	assert_false(_event_of(StaffEventsManager.EventType.RISSA).is_empty(), "The truce ends")


func test_events_respect_gap_and_chance():
	var s: StaffData = _recruit(1)[0]
	s.stress = 90
	for i in range(StaffEventsManager.EVENT_GAP - 1):
		assert_true(_ev.on_cycle([0.0, 0.0]).is_empty(), "Too soon")
	assert_true(_ev.on_cycle([0.999]).is_empty(), "Chance roll failed")
	var e := _ev.on_cycle([0.0, 0.0])
	assert_eq(e["type"], StaffEventsManager.EventType.PANICO)
	assert_true(_ev.on_cycle([0.0, 0.0]).is_empty(), "Gap restarts after an event")


# --- Eventi: risposte ---

func test_fight_choices():
	var pair := _recruit(3)
	var a := pair[0]
	var b := pair[1]
	var bystander := pair[2]
	RelationsManager.modify(a.id, b.id, -40)
	a.assigned_room_id = 1
	b.assigned_room_id = 1
	var e := _event_of(StaffEventsManager.EventType.RISSA)

	GameState.armonia = 50
	_ev.resolve(e, Choice.AUTORITARIO)
	assert_eq(a.lealta, 50 - StaffEventsManager.FIGHT_PUNISH_LOYALTY)
	assert_eq(GameState.armonia, 50 + StaffEventsManager.FIGHT_ORDER_HARMONY)

	var relation := RelationsManager.get_relation(a.id, b.id)
	_ev.resolve(e, Choice.EMPATICO, 0.0)
	assert_eq(RelationsManager.get_relation(a.id, b.id), relation + StaffEventsManager.FIGHT_PEACE, "Mediation works")
	_ev.resolve(e, Choice.EMPATICO, 0.999)
	assert_eq(a.salute, 100 - StaffEventsManager.FIGHT_INJURY, "Mediation fails: they fight again")

	var fondi: int = GameState.resources["fondi"]
	_ev.resolve(e, Choice.CORRUTTIVO)
	assert_eq(GameState.resources["fondi"], fondi - StaffEventsManager.FIGHT_BRIBE)
	assert_eq(bystander.lealta, 50 - StaffEventsManager.FIGHT_ENVY, "The others notice")


func test_raise_waits_for_probation():
	var s: StaffData = _recruit(1)[0]
	s.lealta = 40
	s.stats["attacco"] = 9
	assert_eq(s.raise_cooldown, StaffEventsManager.RAISE_PROBATION, "New hires start on probation")
	assert_true(_event_of(StaffEventsManager.EventType.AUMENTO).is_empty(), "No raise during probation")
	for i in range(StaffEventsManager.RAISE_PROBATION):
		_ev.on_cycle([0.999])
	assert_false(_event_of(StaffEventsManager.EventType.AUMENTO).is_empty(), "After probation they may ask")


func test_raise_requests_are_spaced():
	var people := _recruit(2)
	for s in people:
		s.lealta = 40
		s.stats["attacco"] = 9
		s.raise_cooldown = 0
	for i in range(StaffEventsManager.EVENT_GAP - 1):
		_ev.on_cycle([0.999])
	var e := _ev.on_cycle([0.0, 0.0])
	assert_eq(e.get("type"), StaffEventsManager.EventType.AUMENTO, "First request")
	_ev.resolve(e, Choice.EMPATICO)
	assert_true(_event_of(StaffEventsManager.EventType.AUMENTO).is_empty(), "The colleague waits too")
	for i in range(StaffEventsManager.RAISE_GAP):
		_ev.on_cycle([0.999])
	var next := _event_of(StaffEventsManager.EventType.AUMENTO)
	assert_false(next.is_empty(), "After the gap, someone else may ask")
	assert_ne(next["staff"][0], e["staff"][0], "Not the one who just got a promise")


func test_raise_choices_and_insistence():
	var s: StaffData = _recruit(1)[0]
	s.raise_cooldown = 0   # finito il periodo di prova
	s.lealta = 40
	s.stats["attacco"] = 9
	var e := _event_of(StaffEventsManager.EventType.AUMENTO)
	assert_false(e.is_empty())
	_ev.resolve(e, Choice.EMPATICO)
	assert_eq(s.lealta, 40 + StaffEventsManager.RAISE_PROMISE_LOYALTY)
	assert_eq(s.raise_cooldown, StaffEventsManager.RAISE_COOLDOWN)
	assert_true(_event_of(StaffEventsManager.EventType.AUMENTO).is_empty(), "Waits before asking again")
	s.raise_cooldown = 0
	e = _event_of(StaffEventsManager.EventType.AUMENTO)
	assert_string_contains(e["text"], "insistente")
	_ev.resolve(e, Choice.AUTORITARIO)
	assert_eq(s.lealta, 45 - StaffEventsManager.RAISE_REFUSE_LOYALTY - StaffEventsManager.RAISE_REFUSE_PER_PROMISE,
		"Refusing after a promise hurts more")
	_ev.resolve(e, Choice.CORRUTTIVO)
	assert_eq(s.salary_bonus, 1)
	assert_eq(s.get_salary(), StaffData.SALARY_PER_CYCLE + 1)


func test_panic_choices():
	var lab := _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO)
	var s: StaffData = _recruit(1)[0]
	_sm.assign_to_room(s, lab)
	s.stress = 80
	var e := _event_of(StaffEventsManager.EventType.PANICO)
	_ev.resolve(e, Choice.CORRUTTIVO)
	assert_eq(s.stress, 80 - StaffEventsManager.PANIC_PILLS_STRESS)
	assert_eq(s.salute, 100 - StaffEventsManager.PANIC_PILLS_INJURY)
	assert_eq(s.assigned_room_id, lab, "Pills: back to work")
	_ev.resolve(e, Choice.EMPATICO)
	assert_eq(s.assigned_room_id, -1, "Rest: leaves the room")
	assert_eq(s.lealta, 50 + StaffEventsManager.PANIC_REST_LOYALTY)


func test_corrupt_choice_needs_funds():
	var s: StaffData = _recruit(1)[0]
	s.stress = 90
	var e := _event_of(StaffEventsManager.EventType.PANICO)
	GameState.resources["fondi"] = StaffEventsManager.PANIC_PILLS - 1
	assert_false(StaffEventsManager.is_affordable(e, Choice.CORRUTTIVO))
	assert_true(StaffEventsManager.is_affordable(e, Choice.AUTORITARIO))
