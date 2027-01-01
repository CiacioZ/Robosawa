# test_live_show.gd - Unit test della Sala trasmissioni e degli scontri in diretta (2027-01-01)
# Quando si può andare in onda, come salgono e scendono gli Ascolti, che cosa succede se si vince o si perde,
# l'antenna, e il mostro dopo che ha visto tutto.
extends GutTest

const Type := RoomData.RoomType

var _bm: BaseManager
var _sm: StaffManager
var _cm: CombatManager


func before_each():
	seed(5)
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.TITANO_SOLITARIO, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_sm = StaffManager.new()
	add_child_autofree(_sm)
	GameState.stats["victories"] = 6


## Un Robot pronto a partire: l'hangar, il Pilota e chi lo lancia.
func _crew() -> void:
	var hangar := _bm.build_room(Type.HANGAR, Vector2i.ZERO)
	_bm.build_room(Type.ALLOGGI, Vector2i.ZERO)
	_pilot()
	for i in GameState.robot.get_required_support():
		_person(StaffData.Role.TECNICO_HANGAR, GameState.base_graph.nodes[hangar], 70 + i)


func after_each():
	LaunchBays.required = false
	StaffRules.enforced = false


func _room(type: Type, cell: Vector2i) -> RoomData:
	var id := _bm.place_room(type, cell)
	assert_ne(id, -1, "Room placed")
	return GameState.base_graph.nodes[id]


func _studio() -> RoomData:
	return _room(Type.SALA_TRASMISSIONI, Vector2i(6, 1))


func _person(role: int, room: RoomData, id := 50) -> StaffData:
	var s := StaffData.new()
	s.id = id
	s.name = "Persona %d" % id
	s.role = role
	for key: String in StaffData.ROLE_STATS[role]:
		s.stats[key] = 5
	GameState.staff.append(s)
	s.assigned_room_id = room.id
	s.post_room_id = room.id
	room.assigned_staff.append(s.id)
	return s


func _alarm() -> void:
	GameState.attack = {}
	WorldManager.start_attack([GameState.home_region])


func _pilot() -> void:
	var p: StaffData = _sm.recruit("PILOTA")
	p.stress = 0
	p.primary_trait = StaffData.Trait.PRUDENTE
	p.secondary_trait = StaffData.Trait.ANALITICO
	_sm.assign_to_robot(p)


func _fight(family := "corazzati") -> CombatManager:
	GameState.next_enemy = { "family": family, "name": EnemyData.FAMILIES[family]["name"], "nemesis": false, "ability": "", "level": 6 }
	_cm = CombatManager.new()
	add_child_autofree(_cm)
	assert_true(_cm.start_combat())
	_cm.current_phase = CombatManager.CombatPhase.ROBOT
	return _cm


func _duel() -> BossDuel:
	var d := BossDuel.new()
	d.calibration = false
	d.finisher_enabled = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	d.setup(_cm, rng)
	d.crisis_at = -1
	return d


# --- Quando si può ---

func test_what_it_takes() -> void:
	StaffRules.enforced = true
	_alarm()
	assert_string_contains(LiveShow.error(), "Serve una Sala Trasmissioni")
	var studio := _studio()
	assert_string_contains(LiveShow.error(), "Tecnico di Laboratorio")
	_person(StaffData.Role.TECNICO_LABORATORIO, studio)
	assert_eq(LiveShow.error(), "")
	studio.powered = false
	assert_string_contains(LiveShow.error(), "buio")
	studio.powered = true
	studio.flooded = true
	assert_string_contains(LiveShow.error(), "fuori uso")
	studio.flooded = false
	LaunchBays.required = true
	studio.shaft["hp"] = 0
	assert_string_contains(LiveShow.error(), "antenna")
	studio.shaft["hp"] = 10
	assert_eq(LiveShow.error(), "")
	GameState.stats["victories"] = 0
	assert_string_contains(LiveShow.error(), "avanguardia")
	GameState.stats["victories"] = 6
	GameState.attack["final"] = true
	assert_string_contains(LiveShow.error(), "assalto finale")


func test_it_is_a_choice_of_this_alarm() -> void:
	_person(StaffData.Role.TECNICO_LABORATORIO, _studio())
	LiveShow.choose(true)
	assert_false(LiveShow.is_chosen(), "No alarm, nothing to show")
	_alarm()
	assert_false(LiveShow.is_chosen(), "Off unless one says so")
	LiveShow.choose(true)
	assert_true(LiveShow.is_chosen())
	LiveShow.room().powered = false
	assert_false(LiveShow.is_chosen(), "No signal, no show")
	LiveShow.room().powered = true
	_alarm()
	assert_false(LiveShow.is_chosen(), "The next alarm is another choice")


func test_one_studio_one_desk() -> void:
	StaffRules.enforced = true
	var studio := _studio()
	assert_string_contains(BaseLayout.placement_error(Type.SALA_TRASMISSIONI, Vector2i(0, 1)), "ne basta una")
	assert_eq(StaffRules.max_workers(studio), 1)
	_person(StaffData.Role.TECNICO_LABORATORIO, studio)
	_room(Type.ALLOGGI, Vector2i(0, 0))
	var second: StaffData = _sm.recruit("TECNICO_LABORATORIO")
	assert_ne(_sm.assign_error(second, studio.id), "")
	assert_has(StaffRules.ALWAYS_ON, Type.SALA_TRASMISSIONI, "The signal does not sleep")


func test_the_director_gets_up_at_the_alarm() -> void:
	var s := _person(StaffData.Role.TECNICO_LABORATORIO, _studio())
	assert_true(ShiftManager._is_on_call(s))
	assert_false(ShiftManager._is_on_call(_person(StaffData.Role.TECNICO_LABORATORIO, _room(Type.LABORATORIO, Vector2i(0, 0)), 51)))


func test_on_air_the_fight_is_played_in_full() -> void:
	_crew()
	_person(StaffData.Role.TECNICO_LABORATORIO, _studio())
	GameState.stats["victories"] = 12
	_alarm()
	for on: bool in [false, true]:
		LiveShow.choose(on)
		_cm = CombatManager.new()
		add_child_autofree(_cm)
		_cm.plan = FightPlan.new()
		_cm.plan.quick = true
		_cm.plan.finisher = false
		assert_true(_cm.start_combat())
		assert_eq(LiveShow.is_on_air(_cm.live), on)
		assert_eq([_cm.plan.quick, _cm.plan.finisher], [not on, on])


# --- L'antenna ---

func test_the_antenna_reaches_the_surface() -> void:
	LaunchBays.required = true
	var studio := _studio()
	assert_eq(studio.shaft["cells"], [Vector2i(6, 0)] as Array[Vector2i])
	assert_string_contains(BaseLayout.placement_error(Type.LABORATORIO, Vector2i(5, 0)), "antenna")
	assert_eq(LaunchBays.passage_error(Vector2i(6, 0), BaseGraph.CORRIDOIO, LaunchBays.shaft_cells()), "")
	assert_string_contains(LaunchBays.passage_error(Vector2i(6, 0), BaseGraph.SCALA, LaunchBays.shaft_cells()), "antenna")
	assert_false(LaunchBays.is_hangar(studio), "Nobody leaves from there")
	assert_does_not_have(LaunchBays.ship_hangars(), studio)
	assert_eq(LaunchBays.vanguard(DamageManager.new(), [0.0, 1.0]), null, "The vanguard looks for hangars")


func test_no_way_up_no_studio() -> void:
	LaunchBays.required = true
	_room(Type.LABORATORIO, Vector2i(5, 0))
	assert_string_contains(BaseLayout.placement_error(Type.SALA_TRASMISSIONI, Vector2i(6, 1)), "L'antenna non arriva fuori")
	assert_eq(BaseLayout.placement_error(Type.SALA_TRASMISSIONI, Vector2i(8, 1)), "")


func test_the_studio_stays_where_its_antenna_is() -> void:
	_studio()
	_room(Type.LABORATORIO, Vector2i(0, 0))
	assert_eq(QuantumManager.swappable_pairs(), [], "Same width, but it cannot be swapped")


func test_the_antenna_is_repaired_like_a_shaft() -> void:
	LaunchBays.required = true
	var studio := _studio()
	var damage := DamageManager.new()
	add_child_autofree(damage)
	watch_signals(damage)
	damage.damage_shaft(studio, 1000)
	assert_signal_emitted(damage, "shaft_collapsed")
	assert_true(LaunchBays.is_broken(studio))
	assert_ne(LiveShow.signal_error(), "")


# --- Gli Ascolti ---

func test_variety_pays() -> void:
	var live := LiveShow.start()
	var before: float = live["rating"]
	LiveShow.on_move(live, "attacco_combinato", 1.0)
	assert_almost_eq(live["rating"] - before, LiveShow.FADE + LiveShow.SHOT, 0.001, "A new weapon, a perfect shot")
	before = live["rating"]
	LiveShow.on_move(live, "maglio_perforante", 0.0)
	assert_almost_eq(live["rating"] - before, LiveShow.FADE, 0.001, "Missed: nobody is impressed")
	LiveShow.on_move(live, "maglio_perforante", 1.0)
	assert_eq(live["note"], "stessa arma")
	assert_lt(live["delta"], LiveShow.AGAIN)
	before = live["rating"]
	LiveShow.on_move(live, "attacco_combinato", 1.0)
	assert_almost_eq(live["rating"] - before, LiveShow.FADE + LiveShow.SHOT * LiveShow.SEEN, 0.001, "Seen not long ago: half")
	assert_eq([LiveShow.appeal(live, "attacco_combinato"), LiveShow.appeal(live, "maglio_perforante"), LiveShow.appeal(live, "lama_stellare")], [-1, 0, 1])
	LiveShow.on_move(live, "lama_stellare", 1.0)
	LiveShow.on_move(live, "salva_missili", 1.0)
	LiveShow.on_move(live, "maglio_perforante", 1.0)
	assert_almost_eq(live["delta"], LiveShow.FADE + LiveShow.SHOT, 0.001, "After three more it is new again")


func test_waiting_bores() -> void:
	var live := LiveShow.start()
	live["rating"] = 50.0
	assert_eq(LiveShow.appeal(live, "raffredda"), -1)
	LiveShow.on_move(live, "raffredda")
	assert_almost_eq(live["delta"], LiveShow.FADE + LiveShow.DULL, 0.001)
	LiveShow.on_move(live, "aggancio_magnetico")
	assert_gt(live["delta"], 0.0, "A special move does not")
	assert_eq(LiveShow.favourite(live), "", "And it is not a weapon")


func test_good_defence_pays() -> void:
	var live := LiveShow.start()
	LiveShow.on_defense(live, 3, 0, 3)
	assert_almost_eq(live["delta"], LiveShow.PARRY, 0.001)
	LiveShow.on_defense(live, 0, 3, 3)
	assert_almost_eq(live["delta"], LiveShow.PARRY * LiveShow.BLOCK, 0.001)
	var turn: int = live["turn"]
	LiveShow.on_defense(live, 0, 0, 3)
	assert_eq(live["turn"], turn, "Nothing to clap for")


func test_the_finale() -> void:
	var live := LiveShow.start()
	LiveShow.on_move(live, "colpo_finale", 1.0)
	assert_eq(live["rating"], LiveShow.START, "Not until it lands")
	LiveShow.on_finale(live)
	assert_almost_eq(live["delta"], LiveShow.FINALE + LiveShow.FINALE_HIT, 0.001)
	assert_eq(live["note"], "COLPO FINALE!")


func test_on_the_brink_they_hold_their_breath() -> void:
	GameState.robot.hp = int(GameState.robot.max_hp * 0.2)
	var live := LiveShow.start()
	LiveShow.on_break(live)
	assert_almost_eq(live["delta"], LiveShow.BROKEN * LiveShow.BREATHLESS, 0.001)
	live["rating"] = 50.0
	LiveShow.on_move(live, "raffredda")
	assert_almost_eq(live["delta"], LiveShow.FADE + LiveShow.DULL, 0.001, "What goes down goes down as usual")


func test_between_nothing_and_everybody() -> void:
	var live := LiveShow.start()
	for i in 30:
		LiveShow.on_move(live, "maglio_perforante", 0.0)
	assert_eq(LiveShow.rating(live), 0)
	for i in 30:
		LiveShow.on_defense(live, 3, 0, 3)
	assert_eq(LiveShow.rating(live), 100)


func test_a_fight_off_the_air_counts_nothing() -> void:
	LiveShow.on_move({}, "maglio_perforante", 1.0)
	LiveShow.on_sortie({}, 1.0)
	LiveShow.on_finale({})
	assert_eq(LiveShow.finish({}, true, 5)["funds"], 0)
	assert_eq(GameState.panic_log, {})


func test_the_duel_reports_what_happens() -> void:
	_crew()
	_fight()
	GameState.robot.max_hp = 100000
	GameState.robot.hp = 100000
	_cm.boss["hp"] = 100000
	_cm.boss["max_hp"] = 100000
	_cm.live = LiveShow.start()
	var d := _duel()
	d.order("attacco_combinato")
	d.confirm()
	assert_eq(_cm.live["used"], { "attacco_combinato": 1 })
	assert_gt(_cm.live["delta"], 0.0)
	var turn: int = _cm.live["turn"]
	var guard := 0
	while d.stage != BossDuel.Stage.DEFEND and guard < 200:
		d.step(0.1)
		guard += 1
	if d.stage == BossDuel.Stage.DEFEND:
		for i in d.defense.blows.size():
			d.defense.blows[i]["result"] = "perfetta"
		d._end_defense()
		assert_gt(_cm.live["turn"], turn)
		assert_eq(_cm.live["note"], "che difesa!")


func test_sortie_docking_and_finale_are_shown_too() -> void:
	_crew()
	_fight()
	_cm.current_phase = CombatManager.CombatPhase.SHOOTER
	_cm.docking_enabled = true
	_cm.live = LiveShow.start()
	_cm._end_sortie()
	assert_almost_eq(_cm.live["rating"], LiveShow.START + LiveShow.SORTIE, 0.01)
	_cm.current_phase = CombatManager.CombatPhase.DOCKING
	_cm.finish_docking({ "attacco": 1.0, "difesa": 1.0, "velocita": 1.0, "lost_pieces": 0 })
	assert_almost_eq(_cm.live["rating"], LiveShow.START + LiveShow.SORTIE + LiveShow.DOCKING, 0.01)
	_cm.last_command = "colpo_finale"
	_cm._end_combat(true)
	assert_eq(_cm.live["note"], "COLPO FINALE!")


# --- Com'è andata ---

func test_a_win_is_worth_money_and_calms_the_world() -> void:
	_studio()
	for id in GameState.regions:
		GameState.regions[id]["panic"] = 30
	var live := LiveShow.start()
	live["rating"] = 60.0
	var before: int = GameState.resources["fondi"]
	var result := LiveShow.finish(live, true, 10)
	assert_eq(result["funds"], roundi((LiveShow.PRIZE + 10 * LiveShow.PRIZE_PER_LEVEL) * 0.6))
	assert_eq(GameState.resources["fondi"], before + result["funds"])
	for id in GameState.regions:
		assert_eq(GameState.regions[id]["panic"], 30 + LiveShow.WIN_PANIC)
	assert_string_contains(result["lines"][0], "Ascolti 60%")
	assert_eq(GameState.tv["last"], { "rating": 60, "funds": result["funds"], "won": true })


func test_a_defeat_is_seen_by_everybody() -> void:
	_studio()
	var live := LiveShow.start()
	live["rating"] = 80.0
	for id in GameState.regions:
		GameState.regions[id]["panic"] = 0
	var before: int = GameState.resources["fondi"]
	LiveShow.finish(live, false, 10)
	assert_eq(GameState.resources["fondi"], before, "No sponsor pays for that")
	for id in GameState.regions:
		assert_eq(GameState.regions[id]["panic"], LiveShow.LOSS_PANIC)


func test_a_bigger_studio_earns_more() -> void:
	var studio := _studio()
	var small := LiveShow.prize(8)
	studio.level = 3
	assert_eq(LiveShow.prize(8), roundi(small * (1.0 + 2 * LiveShow.ROOM_BONUS)))


func test_no_signal_no_money() -> void:
	_studio()
	var live := LiveShow.start()
	LiveShow.on_move(live, "lama_stellare", 1.0)
	LiveShow.cut(live)
	var seen: float = live["rating"]
	LiveShow.on_move(live, "attacco_combinato", 1.0)
	assert_eq(live["rating"], seen, "Nobody is watching any more")
	var result := LiveShow.finish(live, true, 10)
	assert_eq(result["funds"], 0)
	assert_string_contains(result["lines"][0], "interrotta")
	assert_eq([GameState.tv["ready_for"], GameState.panic_log], ["", {}], "No other consequences")


# --- Anche gli alieni guardano la TV ---

func test_the_next_monster_is_ready_for_the_favourite_weapon() -> void:
	_crew()
	_studio()
	var live := LiveShow.start()
	for w in ["lama_stellare", "maglio_perforante", "lama_stellare", "arma_a_chiamata"]:
		LiveShow.on_move(live, w, 1.0)
	assert_eq(LiveShow.favourite(live), "lama_stellare")
	LiveShow.finish(live, true, 5)
	assert_eq(GameState.tv["ready_for"], "lama_stellare")
	assert_string_contains(LiveShow.warning(), "la Lama Stellare")
	_fight()
	assert_eq(_cm.encounter["ready_for"], "lama_stellare")
	var cmd := _cm.issue_robot_command("lama_stellare")
	var seen := _cm._damage_to_boss(cmd, 1.0)
	_cm.encounter["ready_for"] = ""
	assert_almost_eq(seen / float(_cm._damage_to_boss(cmd, 1.0)), LiveShow.EXPECTED, 0.02)
	LiveShow.finish({}, true, 5)
	assert_eq(GameState.tv["ready_for"], "", "One fight only")


func test_quick_fights_leave_that_weapon_alone() -> void:
	_crew()
	_fight()
	var d := _duel()
	assert_eq(d._instead_of("lama_stellare"), "lama_stellare")
	_cm.encounter["ready_for"] = "lama_stellare"
	assert_ne(d._instead_of("lama_stellare"), "lama_stellare")


func test_the_weapons_box_reminds_of_it() -> void:
	var box := ArmsBox.new()
	add_child_autofree(box)
	box.refresh()
	assert_false("TV" in box.note.text or "diretta" in box.note.text)
	GameState.tv["ready_for"] = "maglio_perforante"
	box.refresh()
	assert_string_contains(box.note.text, "Maglio Perforante fa il 40% in meno")


# --- Salvataggi ---

func test_save_and_load() -> void:
	_person(StaffData.Role.TECNICO_LABORATORIO, _studio())
	_alarm()
	LiveShow.choose(true)
	GameState.tv = { "ready_for": "salva_missili", "last": { "rating": 71, "funds": 88, "won": true } }
	var saver := SaveManager.new()
	add_child_autofree(saver)
	var before: Dictionary = GameState.tv.duplicate(true)
	var data: Dictionary = JSON.parse_string(JSON.stringify(saver.serialize_state()))
	GameState.tv = LiveShow.blank()
	assert_true(saver.deserialize_state(data))
	assert_eq_deep(GameState.tv, before)
	assert_true(GameState.attack["live"])
	assert_eq(LiveShow.room().shaft["cells"], [Vector2i(6, 0)] as Array[Vector2i])
	data.erase("tv")
	assert_true(saver.deserialize_state(data), "Games saved before the studio")
	assert_eq_deep(GameState.tv, LiveShow.blank())
