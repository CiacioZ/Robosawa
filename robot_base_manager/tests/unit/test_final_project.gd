# test_final_project.gd - Il Progetto Finale: Cantiere, blocchi, Generale e nucleo, carica (2026-12-30)
extends GutTest

const T := RoomData.RoomType
const Role := StaffData.Role

var _bm: BaseManager
var _rm: ResourceManager
var _pm: PowerManager


func before_each():
	seed(77)
	Wiring.required = false
	StaffRules.enforced = true
	_start()


func after_each():
	Wiring.required = false
	StaffRules.enforced = false
	GameState.attack = {}


func _start(base := GameData.BaseType.GEOFRONT, energy := GameData.EnergyType.NUCLEARE):
	GameState.start_new_game("Test", energy, base, GameData.RobotArchetype.TITANO_SOLITARIO, false)
	GameState.resources = { "energia": 5000, "leghe": 5000, "fondi": 5000, "dati": 5000 }
	GameState.support["hold"] = ["", "", "", ""]
	_bm = add_child_autofree(BaseManager.new())
	_rm = add_child_autofree(ResourceManager.new())
	_rm.set_process(false)
	_pm = add_child_autofree(PowerManager.new())
	_to_act3()


func _to_act3():
	GameState.story["act"] = 3
	GameState.story["rival"] = "arrested"
	GameState.story["countdown"] = StoryData.ACT3_ATTACKS


func _person(role: int, room_id: int, stats := {}) -> StaffData:
	var s := StaffData.new()
	s.id = 100 + GameState.staff.size()
	s.name = "Persona %d" % s.id
	s.role = role
	s.stats = stats
	s.assigned_room_id = room_id
	s.post_room_id = room_id
	GameState.staff.append(s)
	return s


## Una stanza pronta: accesa, coi suoi addetti e attaccata al primo Generatore.
func _room(type: int, cell: Vector2i, workers := 0) -> RoomData:
	var gens: Array = GameState.base_graph.nodes.values().filter(func(r): return r.type == T.GENERATORE)
	var id := _bm.build_room(type, cell, -1 if gens.is_empty() else gens[0].id)
	for i in workers:
		_person(StaffRules.worker_role(type), id, { "riparazione": 5, "meccanica": 5, "analisi": 5 })
	var room: RoomData = GameState.base_graph.nodes[id]
	room.powered = true
	return room


## Generatore, Officina e Cantiere con i loro addetti.
func _yard(workers := 1) -> RoomData:
	_room(T.GENERATORE, Vector2i(0, 5), 1)
	_room(T.OFFICINA, Vector2i(0, 0), 1)
	return _room(T.CANTIERE, Vector2i(4, 1), workers)


func _body_done():
	GameState.project["blocks"] = FinalProject.BLOCKS
	FinalProject.find_general()


func _engine_done():
	_body_done()
	GameState.project["core"] = FinalProject.FITTED


func _json(data: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(data))


# --- Il Cantiere ---

func test_the_site_arrives_with_the_third_act_and_is_one():
	GameState.story["act"] = 2
	assert_string_contains(BaseLayout.placement_error(T.CANTIERE, Vector2i(3, 0)), "Atto III")
	_to_act3()
	assert_eq(BaseLayout.placement_error(T.CANTIERE, Vector2i(3, 0)), "")
	var id := _bm.place_room(T.CANTIERE, Vector2i(3, 0))
	assert_gt(id, -1)
	assert_eq(FinalProject.site().id, id)
	assert_eq(FinalProject.site().cells().size(), 8, "Four cells on two floors")
	assert_false(FinalProject.site().can_upgrade())
	assert_string_contains(BaseLayout.placement_error(T.CANTIERE, Vector2i(9, 0)), "uno solo")


func test_the_site_does_not_fill_the_fortress():
	_start(GameData.BaseType.FORTEZZA_ITINERANTE)
	assert_gt(_bm.place_room(T.CANTIERE, Vector2i(3, 0)), -1)
	assert_eq(LaunchBays.counted_rooms(), 0)


func test_the_site_wants_maintainers():
	var site := _yard(0)
	assert_false(StaffRules.is_staffed(site))
	assert_false(FinalProject.is_working())
	_person(Role.TECNICO_HANGAR, site.id)
	assert_false(FinalProject.is_working(), "The wrong people")
	_person(Role.MANUTENTORE_BASE, site.id)
	assert_true(FinalProject.is_working())
	for broken in ["flooded", "breached", "infested", "invaded"]:
		site.set(broken, true)
		assert_false(FinalProject.is_working(), broken)
		site.set(broken, false)
	site.powered = false
	assert_false(FinalProject.is_working())


# --- Fase 1: il corpo ---

func test_nothing_is_built_before_the_site_exists():
	_room(T.GENERATORE, Vector2i(0, 5), 1)
	_room(T.OFFICINA, Vector2i(0, 0), 1)
	assert_false(FinalProject.wants_blocks())
	_rm._produce_all_rooms()
	assert_eq(GameState.project["work"], 0)
	_room(T.CANTIERE, Vector2i(4, 1))
	assert_true(FinalProject.wants_blocks())
	GameState.story["act"] = 2
	assert_false(FinalProject.wants_blocks())


func test_the_workshop_makes_blocks_and_pays_when_it_starts():
	_yard()
	var metal: float = GameState.resources["leghe"]
	_rm._produce_all_rooms()
	assert_eq(GameState.resources["leghe"], metal - FinalProject.BLOCK_METAL)
	var work: int = GameState.project["work"]
	assert_gt(work, 0)
	_rm._produce_all_rooms()
	assert_eq(GameState.resources["leghe"], metal - FinalProject.BLOCK_METAL, "Paid once")
	assert_gt(GameState.project["work"], work)


func test_blocks_wait_for_metal():
	_yard()
	GameState.resources["leghe"] = FinalProject.BLOCK_METAL - 1
	assert_false(FinalProject.wants_blocks())
	assert_eq(_rm.block_crew().size(), 0)
	assert_eq(FinalProject.make_blocks(50), { "metal": 0, "made": 0 })


func test_the_robot_comes_first_unless_told_otherwise():
	_yard()
	GameState.robot.hp = GameState.robot.max_hp / 2
	assert_eq(_rm.repair_jobs().size(), 1)
	assert_eq(_rm.block_crew().size(), 0, "One technician, busy with the Robot")
	assert_string_contains(ProjectText.workshop(_rm)["text"], "ripara il Robot")
	GameState.project["first"] = true
	assert_eq(_rm.repair_jobs().size(), 0)
	assert_string_contains(ProjectText.workshop(_rm)["text"], "blocco 1 di 6")
	var panel: Control = add_child_autofree(load("res://scenes/ui/robot_panel.tscn").instantiate())
	panel.resource_manager = _rm
	panel._refresh()
	assert_string_contains(panel.stats_label.text, "fa prima i blocchi")
	assert_eq(_rm.block_crew().size(), 1)
	var hp: int = GameState.robot.hp
	_rm._produce_all_rooms()
	assert_eq(GameState.robot.hp, hp, "Nobody repairs")
	GameState.project["stock"] = FinalProject.BLOCKS
	assert_eq(_rm.repair_jobs().size(), 1, "All the blocks are made: back to the Robot")


func test_never_more_blocks_than_needed():
	_yard()
	var done := FinalProject.make_blocks(FinalProject.BLOCK_WORK * 20)
	assert_eq(done["made"], FinalProject.BLOCKS)
	assert_eq(done["metal"], FinalProject.BLOCKS * FinalProject.BLOCK_METAL)
	assert_eq(FinalProject.make_blocks(500), { "metal": 0, "made": 0 })


func test_maintainers_mount_the_blocks_one_at_a_time():
	_yard()
	GameState.project["stock"] = 2
	assert_eq(FinalProject.on_cycle(FinalProject.MOUNT_WORK - 1), [] as Array[String])
	assert_eq(GameState.project["blocks"], 0)
	assert_eq(FinalProject.on_cycle(5), ["blocco"] as Array[String])
	assert_eq(GameState.project["blocks"], 1)
	assert_eq(GameState.project["stock"], 1)
	assert_eq(GameState.project["mount"], 4, "The rest goes into the next one")
	assert_eq(FinalProject.on_cycle(0), [] as Array[String], "Nobody at work")


func test_good_maintainers_are_faster():
	var site := _yard(0)
	assert_eq(_rm.mount_rate(), 0.0)
	var s := _person(Role.MANUTENTORE_BASE, site.id, { "riparazione": 1 })
	var slow := _rm.mount_rate()
	assert_gt(slow, 0.0)
	s.stats["riparazione"] = 10
	assert_gt(_rm.mount_rate(), slow * 1.5)
	_person(Role.MANUTENTORE_BASE, site.id, { "riparazione": 10 })
	assert_gt(_rm.mount_rate(), slow * 3.0, "Two together")


func test_progress_grows_all_the_way():
	_yard()
	var last := -1
	for i in 400:
		_rm._produce_all_rooms()
		assert_true(FinalProject.percent() >= last, "Never goes back")
		last = FinalProject.percent()
		if FinalProject.phase() > 1:
			break
	assert_eq(FinalProject.phase(), 2)
	assert_eq(FinalProject.percent(), 33)


# --- Fase 2: il motore ---

func test_the_general_comes_from_another_biome():
	for i in 20:
		_body_done()
		var known: Array = EnemyData.SPECIES[GameState.base_type].values()
		assert_does_not_have(known, GameState.project["general"]["species"])
		assert_true(GameState.next_enemy["general"])
		assert_false(GameState.next_enemy["nemesis"])
		assert_eq(EnemyManager.species(GameState.next_enemy), GameState.project["general"]["species"])
	assert_string_contains(EnemyManager.title(GameState.next_enemy), "Generale " + FinalProject.general_name())
	assert_string_contains(EnemyManager.intelligence_report(), FinalProject.general_name(), "Known even without a Radar")


func test_an_attack_already_on_keeps_its_enemy():
	WorldManager.start_attack([GameState.home_region])
	var enemy := GameState.next_enemy.duplicate()
	_body_done()
	assert_eq(GameState.next_enemy, enemy)
	assert_false(GameState.attack.get("general", false))
	GameState.attack = {}
	WorldManager.start_attack(["europa", "asia"])
	StoryManager.on_alarm()
	assert_true(GameState.attack["general"])
	assert_eq(GameState.attack["targets"], ["europa"], "No dilemma with the core at stake")
	assert_true(GameState.next_enemy["general"])


func test_the_last_attack_belongs_to_the_emperor():
	_body_done()
	GameState.story["countdown"] = 1
	WorldManager.start_attack([GameState.home_region])
	StoryManager.on_alarm()
	assert_true(GameState.attack.get("final", false))
	assert_false(GameState.attack.get("general", false))


func test_the_general_is_a_full_and_harder_fight():
	_body_done()
	var cm: CombatManager = add_child_autofree(CombatManager.new())
	GameState.story["fight"] = StoryManager.Fight.NORMAL
	cm._generate_enemies()
	var normal: int = cm.boss["max_hp"]
	GameState.story["fight"] = StoryManager.Fight.GENERAL
	cm._generate_enemies()
	assert_almost_eq(float(cm.boss["max_hp"]), normal * StoryData.GENERAL_HP, 2.0)
	assert_eq(cm.encounter["species"], GameState.project["general"]["species"])
	GameState.stats["victories"] = 20
	assert_false(FightPlan.decide(true).quick, "Never in a hurry")


func test_winning_takes_the_core_and_losing_brings_the_same_general_back():
	_body_done()
	var name := FinalProject.general_name()
	GameState.story["fight"] = StoryManager.Fight.GENERAL
	assert_eq(StoryManager.on_combat_ended(false), "core_lost")
	assert_eq(FinalProject.general_name(), name)
	assert_true(GameState.next_enemy["general"])
	assert_eq(FinalProject.phase(), 2)
	GameState.story["fight"] = StoryManager.Fight.GENERAL
	assert_eq(StoryManager.on_combat_ended(true), "core_won")
	assert_eq(GameState.project["core"], FinalProject.WON)
	assert_false(GameState.next_enemy.get("general", false), "The next one is an ordinary enemy")
	assert_false(FinalProject.waits_for_general())


func test_free_laboratories_study_the_core():
	_yard()
	_body_done()
	GameState.project["core"] = FinalProject.WON
	assert_eq(FinalProject.study_rate(), 0)
	FinalProject.on_cycle(10)
	assert_eq(GameState.project["study"], 0, "No laboratory")
	var lab := _room(T.LABORATORIO, Vector2i(9, 0), 1)
	assert_gt(FinalProject.study_rate(), 0)
	GameState.research[lab.id] = { "tech": "corazza", "progress": 0.0, "scrap": { "type": 0, "level": 1 } }
	assert_eq(FinalProject.study_rate(), 0, "Busy with research")
	GameState.research = {}
	var data: float = GameState.resources["dati"]
	var events: Array[String] = []
	for i in 1000:
		events = FinalProject.on_cycle(0)
		if not events.is_empty():
			break
	assert_eq(events, ["studiato"] as Array[String])
	assert_eq(GameState.project["study"], FinalProject.STUDY)
	assert_almost_eq(data - GameState.resources["dati"], float(FinalProject.STUDY_DATA), 60.0, "Data paid along the way")


func test_the_study_waits_for_data():
	_yard()
	_body_done()
	GameState.project["core"] = FinalProject.WON
	_room(T.LABORATORIO, Vector2i(9, 0), 1)
	GameState.resources["dati"] = 0
	FinalProject.on_cycle(0)
	assert_eq(GameState.project["study"], 0)


func test_the_studied_core_is_mounted():
	_yard()
	_body_done()
	GameState.project["core"] = FinalProject.STUDIED
	assert_eq(FinalProject.on_cycle(FinalProject.CORE_WORK - 1), [] as Array[String])
	assert_eq(FinalProject.on_cycle(1), ["motore"] as Array[String])
	assert_eq(FinalProject.phase(), 3)


# --- Fase 3: il pieno ---

func test_charging_takes_power_and_time():
	var site := _yard()
	assert_false(FinalProject.charge(true), "Not before the machine is whole")
	_engine_done()
	assert_eq(site.get_load_kw(), RoomData.LOAD_KW[T.CANTIERE])
	assert_true(FinalProject.charge(true))
	assert_eq(site.get_load_kw(), FinalProject.CHARGE_KW)
	FinalProject.on_cycle(0)
	assert_eq(GameState.project["charge"], 1)
	site.powered = false
	FinalProject.on_cycle(0)
	assert_eq(GameState.project["charge"], 1, "In the dark it waits")
	site.powered = true
	FinalProject.charge(false)
	assert_eq(site.get_load_kw(), RoomData.LOAD_KW[T.CANTIERE])
	FinalProject.on_cycle(0)
	assert_eq(GameState.project["charge"], 1, "Stopped by hand")
	FinalProject.charge(true)
	var events: Array[String] = []
	for i in FinalProject.CHARGE - 1:
		events = FinalProject.on_cycle(0)
	assert_eq(events, ["pieno"] as Array[String])
	assert_true(FinalProject.is_ready())
	assert_eq(site.get_load_kw(), RoomData.LOAD_KW[T.CANTIERE], "The load goes back to normal")
	assert_true(StoryManager.can_launch_final())


func test_the_charge_never_turns_off_the_other_rooms():
	StaffRules.enforced = false
	var gen := _room(T.GENERATORE, Vector2i(0, 0))
	gen.level = 2
	var site := _room(T.CANTIERE, Vector2i(2, 0))
	var others := [_room(T.BAR, Vector2i(6, 0)), _room(T.LABORATORIO, Vector2i(8, 0))]
	for r: RoomData in others:
		GameState.base_graph.add_edge(gen.id, r.id, "cavo_energia")
	_engine_done()
	FinalProject.charge(true)
	_pm.update_grid()
	assert_false(site.powered, "30 kW are not enough for the charge")
	for r: RoomData in others:
		assert_true(r.powered, "%s stays on" % T.keys()[r.type])
	gen.level = 5
	_pm.update_grid()
	assert_true(site.powered)
	for r: RoomData in others:
		assert_true(r.powered)


func test_a_dorsale_is_suggested_for_the_charge():
	Wiring.required = true
	StaffRules.enforced = false
	var gen := _room(T.GENERATORE, Vector2i(0, 0))
	gen.level = 5
	var site: RoomData = GameState.base_graph.nodes[_bm.build_room(T.CANTIERE, Vector2i(6, 0))]
	var box := ProjectBox.new()
	box.resource_manager = _rm
	box.power_manager = _pm
	add_child_autofree(box)
	box.refresh(_pm.update_grid())
	assert_true(box.line_button.visible and not box.line_button.disabled, "First of all it must be connected")
	assert_string_contains(box.line_button.text, "Collega")
	var thin: Array[Vector2i] = []
	for x in range(1, 7):
		thin.append(Vector2i(x, 0))
	assert_eq(_bm.build_wire(Wiring.CANALINA, thin), "")
	box.refresh(_pm.update_grid())
	assert_false(box.line_button.visible)
	_engine_done()
	_pm.update_grid()
	assert_true(site.powered, "Fine as it is, before the charge")
	var need := FinalProject.extra_kw()
	assert_lt(_pm.spare_for(site.id, need), need)
	var plan := _pm.plan_feed(site.id, need)
	assert_eq(plan["error"], "")
	assert_almost_eq(plan["kw"], need, 0.01)
	assert_eq(_bm.build_wire(plan["kind"], plan["path"]), "")
	_pm.update_grid()
	assert_almost_eq(_pm.spare_for(site.id, need), need, 0.01)
	FinalProject.charge(true)
	var report := _pm.update_grid()
	assert_true(site.powered)
	assert_eq(FinalProject.needed_kw(), 0.0)
	assert_string_contains(ProjectText.now(_rm, _pm, report)["text"], "In carica")
	# A carica cominciata la dorsale brucia: il riquadro propone di rifarla
	for wire: Vector3i in GameState.base_graph.wires:
		if GameState.base_graph.wires[wire]["kind"] == Wiring.DORSALE:
			GameState.base_graph.wires[wire]["hp"] = 0
	report = _pm.update_grid()
	assert_false(site.powered)
	assert_eq(FinalProject.needed_kw(), FinalProject.CHARGE_KW, "Nothing arrives any more")
	var now := ProjectText.now(_rm, _pm, report)
	assert_true(now["blocked"])
	assert_string_contains(now["text"], "dorsale")
	box.refresh(report)
	assert_true(box.line_button.visible)
	assert_false(box.line_button.disabled)
	assert_string_contains(box.line_button.text, "dorsale")
	plan = _pm.plan_feed(site.id, FinalProject.needed_kw())
	assert_eq(_bm.build_wire(plan["kind"], plan["path"]), "")
	_pm.update_grid()
	assert_true(site.powered, "And the charge goes on")
	gen.level = 2
	_pm.update_grid()
	assert_string_contains(_pm.plan_feed(site.id, FinalProject.needed_kw())["error"], "avanzano", "No line helps without kW")


func test_a_full_line_is_left_alone():
	Wiring.required = true
	StaffRules.enforced = false
	var gen := _room(T.GENERATORE, Vector2i(0, 0))
	var site: RoomData = GameState.base_graph.nodes[_bm.build_room(T.CANTIERE, Vector2i(6, 0))]
	var line: Array[Vector2i] = []
	for x in range(1, 7):
		line.append(Vector2i(x, 0))
	assert_eq(_bm.build_wire(Wiring.DORSALE, line), "")
	var own := {}
	for c in site.cells():
		own[c] = true
	var goals := {}
	for c in gen.cells():
		goals[c] = true
	assert_eq(Wiring.plan_wire(Wiring.DORSALE, Wiring._cheapest(Wiring.DORSALE, own, goals, {}))["error"], "Qui c'è già", "The free way is the one already there")
	var full := { Wiring.between(Vector2i(3, 0), Vector2i(4, 0)): true }
	var plan := Wiring.plan_wire(Wiring.DORSALE, Wiring._cheapest(Wiring.DORSALE, own, goals, {}, full))
	assert_eq(plan["error"], "", "Around it")
	assert_does_not_have(plan["wires"], full.keys()[0])


func test_by_night_the_solar_charge_waits_for_dawn():
	_start(GameData.BaseType.GEOFRONT, GameData.EnergyType.FOTONICA)
	StaffRules.enforced = false
	var gen := _room(T.GENERATORE, Vector2i(0, 0))
	gen.level = 5
	var site := _room(T.CANTIERE, Vector2i(2, 0))
	_engine_done()
	GameState.day_cycle = 3
	assert_false(FinalProject.is_dark())
	FinalProject.charge(true)
	var report := _pm.update_grid()
	assert_true(site.powered)
	GameState.day_cycle = GameData.DAY_CYCLES + 1
	assert_true(FinalProject.is_dark())
	report = _pm.update_grid()
	assert_false(site.powered)
	var now := ProjectText.now(_rm, _pm, report)
	assert_string_contains(now["text"], "alba")
	assert_false(now["blocked"], "Nothing to fix: it starts again by itself")


func test_without_the_site_the_charge_stops_but_nothing_is_lost():
	var site := _yard()
	_engine_done()
	FinalProject.charge(true)
	GameState.project["charge"] = 20
	assert_gt(_bm.demolish_room(site.id), -1)
	FinalProject.on_cycle(0)
	assert_false(GameState.project["charging"])
	assert_eq(FinalProject.phase(), 3)
	GameState.base_graph.rubble.clear()
	assert_gt(_bm.place_room(T.CANTIERE, Vector2i(4, 1)), -1)
	assert_eq(GameState.project["charge"], 20, "The machine is still there")
	assert_eq(FinalProject.site().get_load_kw(), RoomData.LOAD_KW[T.CANTIERE])


# --- Parole ---

func test_words_say_what_is_missing():
	GameState.story["act"] = 1
	assert_string_contains(ProjectText.now(_rm, _pm)["text"], "Atto III")
	_to_act3()
	assert_string_contains(ProjectText.now(_rm, _pm)["text"], "Costruisci il Cantiere")
	assert_string_contains(ProjectText.summary(), "manca il Cantiere")
	var site := _room(T.CANTIERE, Vector2i(4, 1))
	var now := ProjectText.now(_rm, _pm)
	assert_true(now["blocked"])
	assert_string_contains(now["text"], "non ce l'hai")
	assert_string_contains(now["text"], "serve un Manutentore")
	_person(Role.MANUTENTORE_BASE, site.id)
	_room(T.GENERATORE, Vector2i(0, 5), 1)
	var shop := _room(T.OFFICINA, Vector2i(0, 0))
	assert_string_contains(ProjectText.now(_rm, _pm)["text"], "ferma: serve un Tecnico Hangar")
	_person(Role.TECNICO_HANGAR, shop.id)
	assert_false(ProjectText.now(_rm, _pm)["blocked"])
	shop.is_active = false
	assert_string_contains(ProjectText.now(_rm, _pm)["text"], "ferma: è spenta")
	shop.is_active = true
	GameState.resources["leghe"] = 0
	assert_string_contains(ProjectText.now(_rm, _pm)["text"], "⚙️")
	_body_done()
	assert_string_contains(ProjectText.now(_rm, _pm)["text"], FinalProject.general_name())
	GameState.project["core"] = FinalProject.WON
	assert_string_contains(ProjectText.now(_rm, _pm)["text"], "Laboratorio")
	GameState.project["core"] = FinalProject.STUDIED
	assert_string_contains(ProjectText.now(_rm, _pm)["text"], "montano il nucleo")
	GameState.project["core"] = FinalProject.FITTED
	assert_string_contains(ProjectText.now(_rm, _pm)["text"], "kW")
	GameState.project["charge"] = FinalProject.CHARGE
	assert_string_contains(ProjectText.now(_rm, _pm)["text"], "assalto finale")
	for which in range(1, FinalProject.PHASES + 1):
		assert_ne(ProjectText.phase_state(which), "")


func test_every_thesis_has_its_articles():
	for energy in GameData.EnergyType.values():
		GameState.energy_type = energy
		assert_true(StoryManager.the_project().ends_with(StoryData.PROJECTS[energy]))
		assert_true(StoryManager.the_project(1).begins_with("d"))
		assert_ne(ProjectText.summary(), "")


# --- Disegni ---

func test_every_machine_is_drawn():
	var info: Dictionary = PixelArt.room_info(T.CANTIERE)
	var m: Dictionary = info["machine"]
	var size := PixelArt.vec(m["size"])
	assert_eq(int(m["built"]), FinalProject.BLOCKS + 2, "From nothing to whole, plus the core")
	assert_eq(PixelArt.texture(m["image"]).get_size(), size * Vector2(int(m["built"]) + int(m["running"]), GameData.EnergyType.size()))
	assert_eq((m["glow"] as Array).size(), GameData.EnergyType.size())
	for base: Dictionary in EnemyData.SPECIES.values():
		for family: String in base:
			var coat: Dictionary = PixelArt.spec()["combat"]["boss"]["lottatori"][base[family][0]].get("generale", {})
			assert_gt((coat.get("da", []) as Array).size(), 0, "%s has the General's uniform" % base[family][1])


# --- Partite salvate ---

func test_the_machine_is_saved():
	_yard()
	_body_done()
	GameState.project.merge({ "core": FinalProject.FITTED, "charge": 12, "first": true }, true)
	FinalProject.charge(true)
	var sm: SaveManager = autofree(SaveManager.new())
	var before := GameState.project.duplicate(true)
	var data := _json(sm.serialize_state())
	GameState.start_new_game("Altro", 0, 0, 0)
	assert_true(sm.deserialize_state(data))
	assert_eq(GameState.project, before)
	assert_eq(typeof(GameState.project["charge"]), TYPE_INT)
	assert_eq(FinalProject.site().get_load_kw(), FinalProject.CHARGE_KW, "Still charging")


func test_the_general_is_saved_with_the_alarm():
	_body_done()
	WorldManager.start_attack(["europa"])
	StoryManager.on_alarm()
	var sm: SaveManager = autofree(SaveManager.new())
	var name := FinalProject.general_name()
	var data := _json(sm.serialize_state())
	GameState.start_new_game("Altro", 0, 0, 0)
	assert_true(sm.deserialize_state(data))
	assert_true(GameState.attack["general"])
	assert_eq(FinalProject.general_name(), name)
	assert_true(GameState.next_enemy["general"])


func _old_save(stage: int, active: bool) -> void:
	var sm: SaveManager = autofree(SaveManager.new())
	GameState.story["countdown"] = 13
	var data := sm.serialize_state()
	data.erase("project")
	data["story"].merge({ "project_stage": stage, "project_active": active, "project_progress": 30.0 }, true)
	assert_true(sm.deserialize_state(_json(data)))
	assert_eq(GameState.story["countdown"], 13, "The time left does not shrink")
	assert_false(GameState.story.has("project_stage"))


func test_old_games_keep_the_phases_they_had():
	_old_save(0, false)
	assert_eq(FinalProject.phases_done(), 0)
	_old_save(0, true)
	assert_eq(FinalProject.phases_done(), 1, "The one under way was already paid")
	assert_true(FinalProject.waits_for_general())
	assert_true(GameState.next_enemy["general"])
	_old_save(2, false)
	assert_eq(FinalProject.phases_done(), 2)
	assert_false(FinalProject.waits_for_general())
	_old_save(3, false)
	assert_true(FinalProject.is_ready())
	assert_true(StoryManager.can_launch_final(), "Even without a site")


func test_trial_games_start_the_third_act():
	var menu := load("res://scripts/main_menu.gd")
	var sm: SaveManager = autofree(SaveManager.new())
	for energy: String in GameData.EnergyType:
		var path := "%s/atto3_%s.json" % [menu.TRIALS, energy.to_lower()]
		if not FileAccess.file_exists(path):
			continue
		assert_eq(sm.load_game(path), OK, path)
		assert_eq(GameState.energy_type, GameData.EnergyType[energy])
		assert_eq(StoryManager.act(), 3)
		assert_eq(FinalProject.phase(), 1)
		assert_null(FinalProject.site())
		assert_gt(GameState.base_graph.nodes.size(), 10)
	pass_test("Checked the trials that are there")


## E quelle davanti al varco: macchina carica, Cantiere in piedi, si può partire.
func test_trial_games_before_the_assault():
	var menu := load("res://scripts/main_menu.gd")
	var sm: SaveManager = autofree(SaveManager.new())
	for energy: String in GameData.EnergyType:
		var path := "%s/assalto_%s.json" % [menu.TRIALS, energy.to_lower()]
		if not FileAccess.file_exists(path):
			continue
		assert_eq(sm.load_game(path), OK, path)
		assert_eq(GameState.energy_type, GameData.EnergyType[energy])
		assert_true(StoryManager.can_launch_final(), path)
		assert_true(FinalAssault.can_fire(), path)
		assert_gt(FinalAssault.ships().size(), 0, path)
		assert_true(ScrambleTime.compute()["pilots"].all(func(p): return p["grounded"] == ""), path)
	pass_test("Checked the trials that are there")
