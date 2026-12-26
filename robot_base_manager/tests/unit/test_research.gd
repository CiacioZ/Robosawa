# test_research.gd - Unit test di rottami, analisi e albero tecnologico (GDD §6.2)
extends GutTest

const Branch := TechData.Branch

var _rm: ResearchManager
var _bm: BaseManager
var _sm: StaffManager


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.XENOBIOLOGIA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_sm = StaffManager.new()
	add_child_autofree(_sm)
	_rm = ResearchManager.new()
	add_child_autofree(_rm)
	for i in range(2):
		_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO)


func _lab() -> int:
	return _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO)


func _finish(lab_id: int) -> Array:
	var done := []
	for i in range(200):
		done.append_array(_rm.on_cycle())
		if not GameState.research.has(lab_id):
			break
	return done


# --- Albero ---

func test_tree_data_is_consistent():
	for id in TechData.TECHS:
		var tech: Dictionary = TechData.TECHS[id]
		assert_true(TechData.TIERS.has(tech["tier"]), "%s: valid tier" % id)
		for req in tech["requires"]:
			assert_true(TechData.TECHS.has(req), "%s requires an existing tech" % id)
			assert_eq(TechData.TECHS[req]["branch"], tech["branch"], "%s: prerequisite in the same branch" % id)
			assert_lt(TechData.TECHS[req]["tier"], tech["tier"], "%s: prerequisite of a lower tier" % id)
	for branch in Branch.values():
		assert_eq(TechData.branch_techs(branch).size(), 5 if branch == TechData.Branch.INFRASTRUTTURA else 4,
			"4 techs per branch, plus the pneumatic tubes")


# --- Requisiti ---

func test_research_needs_scrap_dati_lab_and_prerequisites():
	assert_string_contains(ResearchManager.blocker("corazza"), "rottame meccanico")
	ResearchManager.add_scrap(1, Branch.ROBOTICA)
	assert_string_contains(ResearchManager.blocker("corazza"), "Laboratorio")
	_lab()
	assert_eq(ResearchManager.blocker("corazza"), "")
	GameState.resources["dati"] = 0
	assert_string_contains(ResearchManager.blocker("corazza"), "💾")
	GameState.resources["dati"] = 1000
	assert_string_contains(ResearchManager.blocker("arma_chiamata"), "Corazza composita", "Prerequisite first")
	GameState.techs.append("corazza")
	assert_string_contains(ResearchManager.blocker("arma_chiamata"), "Lv3", "Tier 2 needs a level 3 scrap")
	ResearchManager.add_scrap(3, Branch.INFRASTRUTTURA)
	assert_string_contains(ResearchManager.blocker("arma_chiamata"), "meccanico", "Wrong scrap type")


func test_start_consumes_cheapest_matching_scrap():
	_lab()
	ResearchManager.add_scrap(5, Branch.ROBOTICA)
	ResearchManager.add_scrap(2, Branch.ROBOTICA)
	assert_true(ResearchManager.start("corazza"))
	assert_eq(GameState.scraps.size(), 1)
	assert_eq(GameState.scraps[0]["level"], 5, "Keeps the valuable scrap")
	assert_eq(GameState.resources["dati"], 1000 - TechData.get_dati_cost("corazza"))
	assert_eq(ResearchManager.blocker("corazza"), "In analisi")


# --- Analisi ---

func test_one_analysis_per_lab():
	var lab_a := _lab()
	ResearchManager.add_scrap(1, Branch.ROBOTICA)
	ResearchManager.add_scrap(1, Branch.XENOSCIENZA)
	assert_true(ResearchManager.start("corazza"))
	assert_string_contains(ResearchManager.blocker("neurostimolanti"), "Laboratorio", "The only lab is busy")
	var lab_b := _lab()
	assert_true(ResearchManager.start("neurostimolanti"), "A second lab runs in parallel")
	assert_eq(GameState.research.size(), 2)
	assert_true(GameState.research.has(lab_a) and GameState.research.has(lab_b))


func test_analysis_completes_and_technicians_speed_it_up():
	var lab := _lab()
	ResearchManager.add_scrap(1, Branch.ROBOTICA)
	ResearchManager.start("corazza")
	for i in range(TechData.get_cycles("corazza") - 1):
		_rm.on_cycle()
	assert_false(ResearchManager.has("corazza"))
	assert_eq(_rm.on_cycle(), ["corazza"])
	assert_true(ResearchManager.has("corazza"))

	var tech := _sm.recruit("TECNICO_LABORATORIO")
	tech.stats["analisi"] = 10
	_sm.assign_to_room(tech, lab)
	assert_almost_eq(ResearchManager.lab_speed(lab), 2.0, 0.001, "Analysis 10 doubles the speed")


func test_dark_lab_pauses_and_lost_lab_returns_scrap():
	var lab := _lab()
	ResearchManager.add_scrap(1, Branch.ROBOTICA)
	ResearchManager.start("corazza")
	GameState.base_graph.nodes[lab].powered = false
	_rm.on_cycle()
	assert_eq(GameState.research[lab]["progress"], 0.0, "No power, no progress")
	GameState.base_graph.remove_room(lab)
	_rm.on_cycle()
	assert_true(GameState.research.is_empty())
	assert_eq(GameState.scraps.size(), 1, "The scrap comes back")


# --- Effetti ---

func test_unlock_effects():
	var hp := GameState.robot.max_hp
	_rm.unlock("corazza")
	assert_eq(GameState.robot.max_hp, hp + 25)
	var atk := GameState.robot.attacco
	_rm.unlock("telaio")
	assert_eq(GameState.robot.attacco, atk + 2)
	assert_eq(GameState.robot.get_max_stat(1), 10, "Upgrade cap +5")

	var a := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	_bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO, a)
	var old_hp: int = GameState.base_graph.edges[0]["max_hp"]
	_rm.unlock("cavi_schermati")
	assert_eq(GameState.base_graph.edges[0]["max_hp"], old_hp + old_hp / 2, "Existing links reinforced")
	_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO, a)
	assert_eq(GameState.base_graph.edges[-1]["max_hp"], BaseGraph.EDGE_HP["cavo_energia"] * 3 / 2, "New links too")


func test_passive_effects():
	var pm := PowerManager.new()
	add_child_autofree(pm)
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	var kw := pm.get_generator_capacity(GameState.base_graph.nodes[gen])
	GameState.techs.append("generatori_ottimizzati")
	assert_almost_eq(pm.get_generator_capacity(GameState.base_graph.nodes[gen]), kw * 1.2, 0.001)

	var res := ResourceManager.new()
	add_child_autofree(res)
	var energy: float = res.calculate_room_production(gen)["energia"]
	GameState.techs.append("automazione")
	assert_almost_eq(res.calculate_room_production(gen)["energia"], energy * 1.15, 0.001)

	# Ascensori: sbloccano la costruzione degli ascensori tra i piani
	var top := _bm.place_room(RoomData.RoomType.HANGAR, Vector2i(4, 0))
	var bottom := _bm.place_room(RoomData.RoomType.ALLOGGI, Vector2i(4, 3))
	assert_ne(_bm.build_passage(top, bottom, BaseGraph.ASCENSORE), "", "Locked without the tech")
	GameState.techs.append("ascensori")
	assert_eq(_bm.build_passage(top, bottom, BaseGraph.ASCENSORE), "")


func test_called_weapon_once_per_combat():
	var cm := CombatManager.new()
	add_child_autofree(cm)
	_bm.build_room(RoomData.RoomType.HANGAR, Vector2i.ZERO)
	for i in range(3):
		var p := _sm.recruit("PILOTA")
		p.stats = { "attacco": 5, "difesa": 5, "tecnica": 5 }
		_sm.assign_to_robot(p)
	assert_true(cm.start_combat())
	cm._transition_to_robot()
	cm.boss["hp"] = 100000
	assert_eq(cm.resolve_robot_turn("arma_a_chiamata")["outcome"], "weapon_unavailable", "Needs the tech")
	GameState.techs.append("arma_chiamata")
	var hit := cm.resolve_robot_turn("arma_a_chiamata")
	var normal := cm.resolve_robot_turn("maglio_perforante")
	assert_gt(hit["dealt"], normal["dealt"], "Heavier than the hammer")
	assert_eq(cm.resolve_robot_turn("arma_a_chiamata")["outcome"], "weapon_unavailable", "Once per combat")


func test_xeno_science_effects():
	var wm := WellbeingManager.new()
	add_child_autofree(wm)
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	var inf := _bm.build_room(RoomData.RoomType.INFERMERIA, Vector2i.ZERO, gen)
	var s := _sm.recruit("PILOTA")
	_sm.assign_to_room(s, inf)
	s.salute = 50
	GameState.techs.append("terapia_avanzata")
	wm.on_cycle(true)
	assert_eq(s.salute, 50 + 2 * WellbeingManager.INFIRMARY_HEALING)
	var other := _sm.recruit("PILOTA")
	var relation := RelationsManager.get_relation(s.id, other.id)
	GameState.techs.append("sincronia")
	RelationsManager.modify(s.id, other.id, 5)
	assert_eq(RelationsManager.get_relation(s.id, other.id), mini(relation + 10, 100), "Bonds grow double")


# --- Salvataggio ---

func test_research_state_survives_serialization():
	var sm := SaveManager.new()
	add_child_autofree(sm)
	var lab := _lab()
	ResearchManager.add_scrap(1, Branch.ROBOTICA)
	ResearchManager.add_scrap(4, Branch.XENOSCIENZA)
	ResearchManager.start("corazza")
	_rm.on_cycle()
	GameState.techs.append("lanciarazzi")
	var data = JSON.parse_string(JSON.stringify(sm.serialize_state()))
	GameState.research = {}
	GameState.techs = []
	GameState.scraps = []
	assert_true(sm.deserialize_state(data))
	assert_eq(GameState.techs, ["lanciarazzi"] as Array[String])
	assert_eq(GameState.scraps, [{ "type": Branch.XENOSCIENZA, "level": 4 }])
	assert_true(GameState.research.has(lab), "Lab id back to an integer")
	assert_eq(GameState.research[lab]["tech"], "corazza")
	assert_almost_eq(GameState.research[lab]["progress"], 1.0, 0.001)
