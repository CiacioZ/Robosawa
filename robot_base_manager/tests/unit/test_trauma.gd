# test_trauma.gd - Unit test di trauma, PTSD, Berserk e Catatonia (GDD §4.3)
extends GutTest

const Breakdown := TraumaManager.Breakdown

var _tm: TraumaManager
var _bm: BaseManager
var _sm: StaffManager
var _dm: DamageManager


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.XENOBIOLOGIA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_sm = StaffManager.new()
	add_child_autofree(_sm)
	_dm = DamageManager.new()
	add_child_autofree(_dm)
	_tm = TraumaManager.new()
	_tm.setup(_dm)
	add_child_autofree(_tm)
	for i in range(3):
		_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO)


func _pilots(n: int) -> Array[StaffData]:
	var result: Array[StaffData] = []
	for i in range(n):
		var p := _sm.recruit("PILOTA")
		p.stats = { "attacco": 5, "difesa": 5, "tecnica": 5 }
		result.append(p)
	return result


func _nav(p: StaffData, hp: int, breakdown: Breakdown = Breakdown.NONE) -> Dictionary:
	return { "pilot": p, "hp": hp, "max_hp": 50, "breakdown": breakdown }


# --- Stato visibile ---

func test_trauma_state():
	var s := StaffData.new()
	assert_eq(s.trauma_state(), "sereno")
	s.trauma = StaffData.SHAKEN
	assert_eq(s.trauma_state(), "scosso")
	s.trauma = StaffData.TRAUMATIZED
	assert_eq(s.trauma_state(), "traumatizzato")
	assert_true(s.is_traumatized())
	assert_true(s.can_pilot(), "Traumatized pilots may still fly (with confirmation)")


# --- Accumulo ---

func test_combat_leaves_trauma():
	var p := _pilots(3)
	_tm.on_combat_ended(true, [_nav(p[0], 50), _nav(p[1], 20), _nav(p[2], 0)])
	assert_eq(p[0].trauma, TraumaManager.COMBAT_TRAUMA)
	assert_eq(p[1].trauma, TraumaManager.COMBAT_TRAUMA + TraumaManager.HEAVY_DAMAGE_TRAUMA)
	assert_eq(p[2].trauma, TraumaManager.COMBAT_TRAUMA + TraumaManager.SHIP_LOST_TRAUMA)
	_tm.on_combat_ended(false, [_nav(p[0], 50)])
	assert_eq(p[0].trauma, 2 * TraumaManager.COMBAT_TRAUMA + TraumaManager.DEFEAT_TRAUMA)


func test_deaths_traumatize_everyone():
	var p := _pilots(2)
	TraumaManager.on_death_witnessed()
	assert_eq(p[1].trauma, TraumaManager.DEATH_TRAUMA)


# --- Incubi e cure ---

func test_nightmares_and_therapy():
	var gen := _bm.build_room(RoomData.RoomType.GENERATORE, Vector2i.ZERO)
	var infirmary := _bm.build_room(RoomData.RoomType.INFERMERIA, Vector2i.ZERO, gen)
	var zen := _bm.build_room(RoomData.RoomType.GIARDINO_ZEN, Vector2i.ZERO, gen)
	var bar := _bm.build_room(RoomData.RoomType.BAR, Vector2i.ZERO, gen)
	var p := _pilots(3)
	for s in p:
		s.trauma = 60
	_sm.assign_to_room(p[0], infirmary)
	_sm.assign_to_room(p[1], zen)
	_sm.assign_to_room(p[2], bar)
	_tm.on_cycle()
	assert_eq(p[0].trauma, 60 - TraumaManager.THERAPY)
	assert_eq(p[1].trauma, 60 - TraumaManager.MEDITATION)
	assert_eq(p[2].trauma, 60, "The bar does not heal trauma")
	assert_eq(p[2].stress, TraumaManager.NIGHTMARE_STRESS, "Nightmares")


func test_long_rest_in_quarters():
	var quarters: int = GameState.base_graph.nodes.keys()[0]
	var s: StaffData = _pilots(1)[0]
	_sm.assign_to_room(s, quarters)
	s.trauma = 60
	_tm.on_cycle()
	assert_eq(s.trauma, 60, "A short rest is not enough")
	s.room_cycles = TraumaManager.LONG_REST_CYCLES
	_tm.on_cycle()
	assert_eq(s.trauma, 60 - TraumaManager.LONG_REST)


# --- Crolli ---

func test_breakdown_chance_and_kind():
	var s := StaffData.new()
	s.trauma = 49
	assert_eq(TraumaManager.breakdown_chance(s), 0.0)
	s.trauma = 100
	assert_almost_eq(TraumaManager.breakdown_chance(s), 0.25, 0.001)
	s.primary_trait = StaffData.Trait.AGGRESSIVO
	s.secondary_trait = StaffData.Trait.IMPULSIVO
	assert_eq(TraumaManager.breakdown_kind(s, 0.99), Breakdown.BERSERK, "Hotheads go berserk")
	s.primary_trait = StaffData.Trait.PRUDENTE
	s.secondary_trait = StaffData.Trait.SOLITARIO
	assert_eq(TraumaManager.breakdown_kind(s, 0.0), Breakdown.CATATONIA, "Cautious minds freeze")


func _combat(trauma: int) -> CombatManager:
	var cm := CombatManager.new()
	add_child_autofree(cm)
	_bm.build_room(RoomData.RoomType.HANGAR, Vector2i.ZERO)
	for p in _pilots(3):
		p.trauma = trauma
		_sm.assign_to_robot(p)
	assert_true(cm.start_combat())
	for enemy in cm.enemies:
		enemy["hp"] = 100000
		enemy["attack"] = 40
	return cm


func test_catatonic_ship_does_nothing():
	var cm := _combat(0)
	cm.navicelle[0]["breakdown"] = Breakdown.CATATONIA
	cm.navicelle[1]["hp"] = 0
	cm.navicelle[2]["hp"] = 0
	assert_eq(cm.resolve_shooter_turn("attacca")["dealt"], 0, "Frozen pilot does not fire")


func test_berserk_attacks_regardless_and_hits_harder():
	var cm := _combat(0)
	for nav in cm.navicelle:
		nav["hp"] = 1000
		nav["max_hp"] = 1000
	seed(8)
	var calm: Dictionary = cm.resolve_shooter_turn("difendi")
	for nav in cm.navicelle:
		nav["breakdown"] = Breakdown.BERSERK
	seed(8)
	var rage: Dictionary = cm.resolve_shooter_turn("difendi")
	assert_gt(rage["dealt"], calm["dealt"], "Berserk ignores 'defend' and attacks")
	assert_gt(rage["taken"], calm["taken"], "And takes more hits")


func test_berserk_overrides_boss_orders():
	var cm := _combat(0)
	cm._transition_to_robot()
	cm.navicelle[0]["breakdown"] = Breakdown.BERSERK
	cm.boss["hp"] = 100000
	var r := cm.resolve_robot_turn("scudo_energetico")
	assert_true(r["berserk"])
	assert_eq(r["command"], "maglio_perforante", "Berserk attacks instead of shielding")
	assert_gt(r["dealt"], 0)


func test_traumatized_crew_breaks_down_in_combat():
	seed(2)
	var cm := _combat(100)
	var broke := false
	for i in range(20):
		var r := cm.resolve_shooter_turn("attacca")
		if not r["breakdowns"].is_empty():
			broke = true
		for nav in cm.navicelle:
			nav["hp"] = nav["max_hp"]
	assert_true(broke, "25% per turn: someone breaks down in 20 turns")


# --- Dopo lo scontro ---

func test_berserk_rampage_after_combat():
	var hangar := _bm.build_room(RoomData.RoomType.HANGAR, Vector2i.ZERO)
	var p := _pilots(2)
	var relation := RelationsManager.get_relation(p[0].id, p[1].id)
	var texts := _tm.on_combat_ended(true, [_nav(p[0], 50, Breakdown.BERSERK), _nav(p[1], 50)])
	assert_string_contains(texts[0], "continua a combattere")
	assert_eq(p[1].salute, 100 - TraumaManager.RAMPAGE_INJURY, "Crewmates get hurt")
	assert_lt(GameState.base_graph.nodes[hangar].hp, 100, "The Hangar is damaged")
	assert_eq(RelationsManager.get_relation(p[0].id, p[1].id), relation - TraumaManager.RAMPAGE_RELATION)
	assert_eq(p[0].trauma, TraumaManager.COMBAT_TRAUMA + TraumaManager.BREAKDOWN_TRAUMA)


func test_catatonia_lasts_after_combat():
	var p: StaffData = _pilots(1)[0]
	_tm.on_combat_ended(true, [_nav(p, 50, Breakdown.CATATONIA)])
	assert_eq(p.catatonic_cycles, TraumaManager.CATATONIA_CYCLES)
	assert_false(p.can_pilot())
	assert_eq(p.get_efficiency(), 0.0)
	for i in range(TraumaManager.CATATONIA_CYCLES):
		_tm.on_cycle()
	assert_true(p.can_pilot(), "Recovers after the catatonic period")


func test_trauma_and_catatonia_survive_serialization():
	var sm := SaveManager.new()
	add_child_autofree(sm)
	var p: StaffData = _pilots(1)[0]
	p.trauma = 64
	p.catatonic_cycles = 7
	var data = JSON.parse_string(JSON.stringify(sm.serialize_state()))
	assert_true(sm.deserialize_state(data))
	assert_eq(GameState.staff[0].trauma, 64)
	assert_eq(GameState.staff[0].catatonic_cycles, 7)
