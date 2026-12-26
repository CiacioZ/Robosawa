# test_thesis_techs.gd - Unit test dei rami tecnologici di Tesi (GDD §6.2)
# Ogni Tesi ha tre tecnologie esclusive in fila, che esistono solo nelle sue partite e
# si sbloccano con i rottami del tipo lasciato dalla sua nemesi.
extends GutTest

const Thesis := GameData.EnergyType

var _bm: BaseManager
var _sm: StaffManager
var _rm: ResearchManager


func before_each():
	_start(Thesis.NUCLEARE)


func _start(thesis: int) -> void:
	GameState.start_new_game("Test", thesis, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_sm = StaffManager.new()
	add_child_autofree(_sm)
	_rm = ResearchManager.new()
	add_child_autofree(_rm)


func _room(type: RoomData.RoomType, connect_to: int = -1) -> RoomData:
	return GameState.base_graph.nodes[_bm.build_room(type, Vector2i.ZERO, connect_to)]


func _unlock(tech_id: String) -> void:
	ResearchManager.apply_unlock(tech_id)
	assert_true(ResearchManager.has(tech_id), "%s unlocked" % tech_id)


# --- Albero ---

func test_every_thesis_has_a_chain_of_three():
	for thesis in Thesis.values():
		var ids: Array = TechData.thesis_techs(thesis)
		assert_eq(ids.size(), 3, "Thesis %d" % thesis)
		assert_eq(ids.map(func(id): return TechData.TECHS[id]["tier"]), [1, 2, 3])
		assert_eq(TechData.TECHS[ids[0]]["requires"], [])
		assert_eq(TechData.TECHS[ids[1]]["requires"], [ids[0]])
		assert_eq(TechData.TECHS[ids[2]]["requires"], [ids[1]])
		for id in ids:
			assert_eq(TechData.TECHS[id]["branch"], EnemyData.NEMESES[thesis]["scrap"],
				"%s: unlocked by the scraps of the thesis nemesis" % id)


func test_common_branches_are_unchanged():
	for branch in TechData.Branch.values():
		var ids: Array = TechData.branch_techs(branch)
		assert_eq(ids.size(), 5 if branch == TechData.Branch.INFRASTRUTTURA else 4)
		assert_true(ids.all(func(id): return TechData.thesis_of(id) == -1))


func test_thesis_techs_exist_only_with_their_thesis():
	assert_true(TechData.is_available("vetrificazione"))
	assert_false(TechData.is_available("risonanza"))
	assert_true(TechData.is_available("corazza"), "Common techs always exist")
	assert_string_contains(ResearchManager.blocker("risonanza"), "Solo con la Tesi")
	ResearchManager.apply_unlock("risonanza")
	assert_false(ResearchManager.has("risonanza"), "New game+ with another thesis drops it")


func test_thesis_tech_is_researched_like_the_others():
	var lab := _room(RoomData.RoomType.LABORATORIO)
	assert_string_contains(ResearchManager.blocker("vetrificazione"), "rottame strutturale")
	ResearchManager.add_scrap(1, TechData.Branch.INFRASTRUTTURA)
	assert_eq(ResearchManager.blocker("vetrificazione"), "")
	assert_string_contains(ResearchManager.blocker("barre_controllo"), "Vetrificazione")
	assert_true(ResearchManager.start("vetrificazione"))
	for i in range(TechData.get_cycles("vetrificazione")):
		_rm.on_cycle()
	assert_true(ResearchManager.has("vetrificazione"))
	assert_false(GameState.research.has(lab.id))


func test_panel_shows_the_thesis_column():
	var panel: Control = load("res://scenes/base_view.tscn").instantiate()
	add_child_autofree(panel)
	panel.research_panel.refresh()
	var column: Node = panel.research_panel.columns.get_children().filter(
		func(c): return not c.is_queued_for_deletion() and c.name == "ThesisColumn")[0]
	assert_string_contains(column.get_child(0).text, "Nucleare")
	assert_eq(column.get_child_count(), 4, "Title and three cards")
	var live: Array = panel.research_panel.columns.get_children().filter(func(c): return not c.is_queued_for_deletion())
	assert_eq(live.size(), 4, "Three common branches and the thesis")


# --- Effetti ---

func test_nucleare():
	var nm := NuclearManager.new()
	add_child_autofree(nm)
	var gen := _room(RoomData.RoomType.GENERATORE)
	gen.level = 3
	_room(RoomData.RoomType.DEPOSITO_SCORIE, gen.id)
	GameState.scorie = 120
	assert_eq(nm.get_disposal(), 2)
	assert_eq(nm.get_production(), 3)
	assert_almost_eq(nm.meltdown_chance(), 0.25, 0.001)
	_unlock("vetrificazione")
	assert_eq(nm.get_disposal(), 3)
	_unlock("barre_controllo")
	assert_almost_eq(nm.meltdown_chance(), 0.125, 0.001)
	_unlock("ciclo_chiuso")
	assert_eq(nm.get_production(), 2, "Half, rounded up")


func test_psicotronica():
	_start(Thesis.PSICOTRONICA)
	_room(RoomData.RoomType.BAR)
	assert_eq(PsychicManager.relax_capacity(), 4)
	assert_eq(PsychicManager.madness_stress(), 90)
	assert_almost_eq(PsychicManager.crit_chance(0.0), 0.25, 0.001)
	_unlock("meditazione_guidata")
	assert_eq(PsychicManager.relax_capacity(), 6)
	_unlock("schermatura_psichica")
	assert_eq(PsychicManager.madness_stress(), 97)
	_unlock("risonanza")
	assert_almost_eq(PsychicManager.crit_chance(0.0), 0.35, 0.001)


func test_xenobiologia():
	_start(Thesis.XENOBIOLOGIA)
	var gen := _room(RoomData.RoomType.GENERATORE)
	_room(RoomData.RoomType.SERRA, gen.id)
	GameState.biomassa = 100
	assert_eq(XenoManager.get_production(), 3)
	assert_almost_eq(XenoManager.infestation_chance(), 0.05, 0.0001)
	assert_eq(XenoManager.generator_multiplier(gen), 1.0)
	_unlock("colture_idroponiche")
	assert_eq(XenoManager.get_production(), 4)
	_unlock("feromoni")
	assert_almost_eq(XenoManager.infestation_chance(), 0.025, 0.0001)
	_unlock("simbiosi")
	assert_almost_eq(XenoManager.generator_multiplier(gen), 1.15, 0.001)
	gen.fed = false
	assert_eq(XenoManager.generator_multiplier(gen), 0.0, "A starving Generator still gives nothing")


func test_fotonica():
	_start(Thesis.FOTONICA)
	var pm := PowerManager.new()
	add_child_autofree(pm)
	var gen := _room(RoomData.RoomType.GENERATORE)
	var battery := _room(RoomData.RoomType.ACCUMULATORE, gen.id)
	GameState.day_cycle = GameData.DAY_CYCLES   # notte
	assert_false(GameState.is_daytime())
	assert_eq(pm.get_battery_storage(battery), 60.0)
	assert_eq(pm.get_generator_capacity(gen), 0.0, "Nothing at night")
	assert_eq(CombatManager.fotonica_defense(), 1.3)
	_unlock("celle_alta_densita")
	assert_eq(pm.get_battery_storage(battery), 90.0)
	var day_kw: float = 0.0
	_unlock("specchi_orbitali")
	assert_gt(pm.get_generator_capacity(gen), 0.0, "A quarter of the normal output at night")
	var night_kw: float = pm.get_generator_capacity(gen)
	GameState.day_cycle = 0
	day_kw = pm.get_generator_capacity(gen)
	assert_almost_eq(night_kw / day_kw, GameData.FOTONICA_MIRRORS_NIGHT / GameData.FOTONICA_DAY, 0.001, "Days are unchanged")
	assert_eq(GameData.thesis_energy_multiplier(Thesis.FOTONICA, 100, false), 0.0, "The data class stays pure")
	_unlock("scudi_prismatici")
	assert_eq(CombatManager.fotonica_defense(), 1.4)


func test_quantistica():
	_start(Thesis.QUANTISTICA)
	var hangar := _room(RoomData.RoomType.HANGAR)
	var quarters := _room(RoomData.RoomType.ALLOGGI, hangar.id)
	_room(RoomData.RoomType.STABILIZZATORE, hangar.id)
	var pilot := _sm.recruit("PILOTA")
	_sm.assign_to_robot(pilot)
	_sm.assign_to_room(pilot, quarters.id)
	var normal: float = ScrambleTime.compute()["seconds"]
	GameState.gravity_cycles = 3
	assert_eq(ScrambleTime.compute()["seconds"], normal * QuantumManager.GRAVITY_SCRAMBLE)
	assert_almost_eq(QuantumManager.anomaly_chance(), 0.04, 0.0001)
	assert_almost_eq(QuantumManager.energy_spread(), 0.4, 0.0001)
	_unlock("ancoraggio")
	assert_almost_eq(QuantumManager.anomaly_chance(), 0.03, 0.0001)
	_unlock("collasso_guidato")
	assert_almost_eq(QuantumManager.energy_spread(), 0.2, 0.0001)
	_unlock("stivali_gravitazionali")
	assert_eq(ScrambleTime.compute()["seconds"], normal, "Upside down, but just as fast")


func test_magnetica():
	_start(Thesis.MAGNETICA)
	var mm := MagneticManager.new()
	add_child_autofree(mm)
	var north := _room(RoomData.RoomType.GENERATORE)
	var south := _room(RoomData.RoomType.GENERATORE, north.id)
	var lab := _room(RoomData.RoomType.LABORATORIO, north.id)
	assert_ne(north.polarity, south.polarity)
	assert_almost_eq(MagneticManager.generator_multiplier(north.id), 1.25, 0.001)
	assert_true(MagneticManager.is_interfered(lab.id))
	assert_eq(MagneticManager.storm_warning(), 3)
	_unlock("bobine_superconduttrici")
	assert_almost_eq(MagneticManager.generator_multiplier(north.id), 1.35, 0.001)
	_unlock("gabbia_faraday")
	assert_false(MagneticManager.is_interfered(lab.id))
	_unlock("previsione_tempeste")
	var report := mm.on_cycle(0.0)
	assert_eq(report["warning"], 8)
	assert_eq(GameState.storm_countdown, 8)
