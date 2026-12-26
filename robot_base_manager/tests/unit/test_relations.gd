# test_relations.gd - Unit test della rete di relazioni 0-100 (GDD §4.2)
# Valori iniziali dai caratteri, evoluzione (lavoro, gioco, liti, combattimenti),
# effetti su produzione e combattimento, amici e rivali, salvataggio.
extends GutTest

var _rel: RelationsManager
var _bm: BaseManager
var _sm: StaffManager
var _hm: HarmonyManager


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.XENOBIOLOGIA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_sm = StaffManager.new()
	add_child_autofree(_sm)
	_hm = HarmonyManager.new()
	add_child_autofree(_hm)
	_rel = RelationsManager.new()
	_rel.setup(_hm)
	add_child_autofree(_rel)
	for i in range(4):
		_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO)


func _staff(primary: StaffData.Trait, secondary: StaffData.Trait) -> StaffData:
	var s := StaffData.new()
	s.id = GameState.staff.size()
	s.name = "S%d" % s.id
	s.role = StaffData.Role.PILOTA
	s.primary_trait = primary
	s.secondary_trait = secondary
	s.stats = { "attacco": 5, "difesa": 5, "tecnica": 5 }
	GameState.staff.append(s)
	RelationsManager.init_relations(s)
	return s


# --- Valori iniziali ---

func test_initial_relations_from_traits():
	var a := _staff(StaffData.Trait.AGGRESSIVO, StaffData.Trait.ANALITICO)
	var enemy := _staff(StaffData.Trait.PRUDENTE, StaffData.Trait.COOPERATIVO)    # Aggressivo vs Prudente
	var kin := _staff(StaffData.Trait.AGGRESSIVO, StaffData.Trait.COOPERATIVO)    # tratto in comune
	var secondary_clash := _staff(StaffData.Trait.COOPERATIVO, StaffData.Trait.IMPULSIVO)  # Impulsivo vs Analitico, solo secondari
	assert_eq(RelationsManager.get_relation(a.id, enemy.id), RelationsManager.INCOMPATIBLE_START)
	assert_eq(RelationsManager.get_relation(a.id, kin.id), RelationsManager.SHARED_TRAIT_START)
	assert_eq(RelationsManager.get_relation(a.id, secondary_clash.id), RelationsManager.DEFAULT, "Only primary traits clash")
	assert_eq(RelationsManager.get_relation(enemy.id, a.id), RelationsManager.get_relation(a.id, enemy.id), "Symmetric")


func test_recruit_sets_relations():
	var a := _sm.recruit("PILOTA")
	var b := _sm.recruit("PILOTA")
	assert_true(GameState.relations.has("%d_%d" % [a.id, b.id]))


# --- Evoluzione ---

func test_working_together_bonds_or_strains():
	var lab := _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO)
	var a := _staff(StaffData.Trait.COOPERATIVO, StaffData.Trait.ANALITICO)
	var b := _staff(StaffData.Trait.COOPERATIVO, StaffData.Trait.PRUDENTE)
	var c := _staff(StaffData.Trait.SOLITARIO, StaffData.Trait.AGGRESSIVO)  # incompatibile con a
	for s in [a, b, c]:
		s.assigned_room_id = lab
	var ab := RelationsManager.get_relation(a.id, b.id)
	var ac := RelationsManager.get_relation(a.id, c.id)
	_rel.on_cycle([0.999, 0.999, 0.999])
	assert_eq(RelationsManager.get_relation(a.id, b.id), ab + RelationsManager.WORK_TOGETHER)
	assert_eq(RelationsManager.get_relation(a.id, c.id), ac - RelationsManager.WORK_TOGETHER)


func test_apart_grudges_fade():
	var lab := _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO)
	var a := _staff(StaffData.Trait.COOPERATIVO, StaffData.Trait.ANALITICO)
	var b := _staff(StaffData.Trait.SOLITARIO, StaffData.Trait.PRUDENTE)
	var c := _staff(StaffData.Trait.COOPERATIVO, StaffData.Trait.PRUDENTE)
	a.assigned_room_id = lab
	b.assigned_room_id = lab
	GameState.relations[RelationsManager._key(a.id, b.id)] = 25
	GameState.relations[RelationsManager._key(a.id, c.id)] = 10
	for i in range(RelationsManager.APART_RECOVERY_CYCLES):
		_rel.on_cycle([0.999, 0.999, 0.999])
	assert_eq(RelationsManager.get_relation(a.id, c.id), 11, "Apart: the grudge fades")
	assert_lt(RelationsManager.get_relation(a.id, b.id), 25, "Together and incompatible: no recovery")
	GameState.relations[RelationsManager._key(a.id, c.id)] = RelationsManager.APART_RECOVERY_CAP
	for i in range(RelationsManager.APART_RECOVERY_CYCLES):
		_rel.on_cycle([0.999, 0.999, 0.999])
	assert_eq(RelationsManager.get_relation(a.id, c.id), RelationsManager.APART_RECOVERY_CAP, "Only up to the cap")


func test_game_room_bonds_more():
	var games := _bm.build_room(RoomData.RoomType.SALA_GIOCHI, Vector2i.ZERO)
	var a := _staff(StaffData.Trait.COOPERATIVO, StaffData.Trait.ANALITICO)
	var b := _staff(StaffData.Trait.COOPERATIVO, StaffData.Trait.PRUDENTE)
	a.assigned_room_id = games
	b.assigned_room_id = games
	var before := RelationsManager.get_relation(a.id, b.id)
	_rel.on_cycle()
	assert_eq(RelationsManager.get_relation(a.id, b.id), before + RelationsManager.PLAY_TOGETHER)


func test_diverbio_hurts_relation():
	var a := _staff(StaffData.Trait.COOPERATIVO, StaffData.Trait.ANALITICO)
	var b := _staff(StaffData.Trait.COOPERATIVO, StaffData.Trait.PRUDENTE)
	var before := RelationsManager.get_relation(a.id, b.id)
	_hm.generate_diverbio(a, b, "Test")
	assert_eq(RelationsManager.get_relation(a.id, b.id), before - RelationsManager.DIVERBIO_PENALTY)


func test_low_relation_quarrels_by_itself():
	var lab := _bm.build_room(RoomData.RoomType.LABORATORIO, Vector2i.ZERO)
	var a := _staff(StaffData.Trait.AGGRESSIVO, StaffData.Trait.ANALITICO)
	var b := _staff(StaffData.Trait.PRUDENTE, StaffData.Trait.COOPERATIVO)
	a.assigned_room_id = lab
	b.assigned_room_id = lab
	RelationsManager.modify(a.id, b.id, -100)
	GameState.diverbi = []
	var quarrels := _rel.on_cycle([0.0])
	assert_eq(quarrels.size(), 1)
	assert_eq(GameState.diverbi.size(), 1)


func test_combat_bonds_pilots():
	var a := _staff(StaffData.Trait.COOPERATIVO, StaffData.Trait.ANALITICO)
	var b := _staff(StaffData.Trait.COOPERATIVO, StaffData.Trait.PRUDENTE)
	var before := RelationsManager.get_relation(a.id, b.id)
	RelationsManager.on_combat_ended(true, [a, b])
	assert_eq(RelationsManager.get_relation(a.id, b.id), before + RelationsManager.VICTORY_BOND)
	RelationsManager.on_combat_ended(false, [a, b])
	assert_eq(RelationsManager.get_relation(a.id, b.id), before + RelationsManager.VICTORY_BOND - RelationsManager.DEFEAT_STRAIN)


func test_relations_are_clamped():
	var a := _staff(StaffData.Trait.COOPERATIVO, StaffData.Trait.ANALITICO)
	var b := _staff(StaffData.Trait.COOPERATIVO, StaffData.Trait.PRUDENTE)
	RelationsManager.modify(a.id, b.id, 500)
	assert_eq(RelationsManager.get_relation(a.id, b.id), 100)
	RelationsManager.modify(a.id, b.id, -500)
	assert_eq(RelationsManager.get_relation(a.id, b.id), 0)


# --- Effetti ---

func test_relation_changes_production():
	var rm := ResourceManager.new()
	add_child_autofree(rm)
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	var a := _staff(StaffData.Trait.AGGRESSIVO, StaffData.Trait.PRUDENTE)
	var b := _staff(StaffData.Trait.AGGRESSIVO, StaffData.Trait.PRUDENTE)
	for s in [a, b]:
		s.assigned_room_id = gen
		GameState.base_graph.nodes[gen].assigned_staff.append(s.id)
	GameState.relations["%d_%d" % [a.id, b.id]] = 50
	var neutral: float = rm.calculate_room_production(gen)["energia"]
	GameState.relations["%d_%d" % [a.id, b.id]] = 100
	var friends: float = rm.calculate_room_production(gen)["energia"]
	GameState.relations["%d_%d" % [a.id, b.id]] = 0
	var enemies: float = rm.calculate_room_production(gen)["energia"]
	assert_gt(friends, neutral)
	assert_lt(enemies, neutral)


func test_affinity_powers_combined_attack():
	var cm := CombatManager.new()
	add_child_autofree(cm)
	var a := _staff(StaffData.Trait.COOPERATIVO, StaffData.Trait.ANALITICO)
	var b := _staff(StaffData.Trait.COOPERATIVO, StaffData.Trait.PRUDENTE)
	cm.navicelle = [{ "pilot": a, "hp": 10, "max_hp": 10 }, { "pilot": b, "hp": 10, "max_hp": 10 }]
	GameState.relations["%d_%d" % [a.id, b.id]] = 50
	var neutral: int = cm.issue_robot_command("attacco_combinato")["damage"]
	GameState.relations["%d_%d" % [a.id, b.id]] = 100
	assert_eq(cm.issue_robot_command("attacco_combinato")["damage"], int(neutral * 1.25))
	GameState.relations["%d_%d" % [a.id, b.id]] = 0
	assert_eq(cm.issue_robot_command("attacco_combinato")["damage"], int(neutral * 0.75))
	var tight: float = cm.issue_tactical_command(a, "attacca")["effectiveness"]
	GameState.relations["%d_%d" % [a.id, b.id]] = 100
	assert_almost_eq(cm.issue_tactical_command(a, "attacca")["effectiveness"], tight + 0.4, 0.001, "Ships coordinate")


func test_best_friend_and_rival():
	var a := _staff(StaffData.Trait.COOPERATIVO, StaffData.Trait.ANALITICO)
	var friend := _staff(StaffData.Trait.COOPERATIVO, StaffData.Trait.PRUDENTE)
	var rival := _staff(StaffData.Trait.COOPERATIVO, StaffData.Trait.PRUDENTE)
	GameState.relations["%d_%d" % [a.id, friend.id]] = 85
	GameState.relations["%d_%d" % [a.id, rival.id]] = 10
	var bonds := RelationsManager.best_and_worst(a)
	assert_eq(bonds["friend"], friend)
	assert_eq(bonds["rival"], rival)
	assert_eq(bonds["rival_value"], 10)


func test_forget_removes_relations():
	var a := _staff(StaffData.Trait.COOPERATIVO, StaffData.Trait.ANALITICO)
	var b := _staff(StaffData.Trait.COOPERATIVO, StaffData.Trait.PRUDENTE)
	RelationsManager.forget(a.id)
	assert_false(GameState.relations.has("%d_%d" % [a.id, b.id]))


func test_relations_survive_serialization():
	var sm := SaveManager.new()
	add_child_autofree(sm)
	var a := _staff(StaffData.Trait.COOPERATIVO, StaffData.Trait.ANALITICO)
	var b := _staff(StaffData.Trait.COOPERATIVO, StaffData.Trait.PRUDENTE)
	GameState.relations["%d_%d" % [a.id, b.id]] = 77
	var data = JSON.parse_string(JSON.stringify(sm.serialize_state()))
	GameState.relations = {}
	assert_true(sm.deserialize_state(data))
	assert_eq(RelationsManager.get_relation(a.id, b.id), 77)
