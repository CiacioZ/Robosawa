# test_new_families.gd - Volanti, Covata e Colossi nello scontro col Boss (varietà, passo 2)
extends GutTest

var _cm: CombatManager
var _pilot: StaffData


func before_each() -> void:
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.TITANO_SOLITARIO, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	var bm := BaseManager.new()
	add_child_autofree(bm)
	bm.build_room(RoomData.RoomType.HANGAR, Vector2i.ZERO)
	bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO)
	var sm := StaffManager.new()
	add_child_autofree(sm)
	_pilot = sm.recruit("PILOTA")
	_pilot.stats = { "attacco": 5, "difesa": 5, "tecnica": 5 }
	_pilot.lealta = 100
	_pilot.stress = 0
	_pilot.primary_trait = StaffData.Trait.PRUDENTE
	_pilot.secondary_trait = StaffData.Trait.ANALITICO
	sm.assign_to_robot(_pilot)
	GameState.stats["victories"] = 20      # niente sconti per chi impara


func _rng(s := 1) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	return rng


func _duel(family: String, hp := 100000, auto := false) -> BossDuel:
	GameState.next_enemy = { "family": family, "name": EnemyData.FAMILIES[family]["name"], "nemesis": false, "ability": "", "level": 5 }
	_cm = CombatManager.new()
	add_child_autofree(_cm)
	assert_true(_cm.start_combat())
	_cm.current_phase = CombatManager.CombatPhase.ROBOT
	_cm.boss["hp"] = hp
	_cm.boss["max_hp"] = hp
	GameState.robot.max_hp = 100000
	GameState.robot.hp = 100000
	var d := BossDuel.new()
	d.auto = auto
	d.calibration = false
	d.finisher_enabled = false
	d.setup(_cm, _rng())
	d.crisis_at = -1
	return d


## Uno scambio intero senza prove. defended: 0 prende tutto, 1 para tutto, 2 tutto alla perfezione.
func _exchange(d: BossDuel, command: String, part := "", defended := 1) -> Dictionary:
	d.waits = {}
	d.heat = 0
	d.covered = ""
	assert_eq(d.order(command), "", "%s can be used" % command)
	if part != "":
		assert_eq(d.aim_at(part), "", "%s is within reach" % part)
	d.confirm()
	var result := d.last_result
	_finish(d, defended)
	return result


func _finish(d: BossDuel, defended := 1) -> void:
	while d.stage == BossDuel.Stage.STRIKE:
		d.step(0.2)
	if d.stage == BossDuel.Stage.DEFEND:
		for i in d.defense.blows.size():
			d.defense.blows[i]["result"] = ["preso", "bene", "perfetta"][defended]
			if defended == 0:
				d._blow_lands(i)
		d._end_defense()
	while d.stage == BossDuel.Stage.AFTER:
		d.step(0.2)


## La parte è quasi rotta: il prossimo colpo la rompe.
func _weaken(d: BossDuel, part: String) -> void:
	d.parts[part]["hp"] = 1


# --- Le tabelle ---

func test_every_new_species_has_its_attacks_and_parts() -> void:
	for biome in EnemyData.SPECIES:
		for family in EnemyData.SPECIAL:
			var id: String = EnemyData.SPECIES[biome][family][0]
			assert_true(DuelData.ATTACKS.has(id), "%s has its own attacks" % id)
			for blow in DuelData.attacks_of(id):
				for b in DuelData.parse(blow[1]):
					assert_true(DuelData.BLOWS.has(b["kind"]), "%s: known blows" % id)
			for part in DuelData.parts_of(family):
				assert_ne(DuelData.part_name(id, part, family), "")
				assert_true(DuelData.WEAPONS["maglio_perforante"]["parts"].has(DuelData.like(part, family)))
			for part in DuelData.PART_NAMES.get(id, {}):
				assert_true(DuelData.parts_of(family).has(part), "%s: %s is a real part" % [id, part])
			if family == "volanti":
				assert_eq(DuelData.attacks_of(id).size(), 4, "%s also fights on the ground" % id)
				assert_true(DuelData.parse(DuelData.attacks_of(id)[0][1]).all(func(b): return b["kind"] == "D"), "%s: a dive can be parried" % id)


# --- Volanti ---

func test_flyers_are_out_of_reach_for_ground_weapons() -> void:
	var d := _duel("volanti")
	assert_true(d.ways.airborne)
	for weapon in ["maglio_perforante", "lama_stellare"]:
		assert_string_contains(d.unavailable(weapon), "In volo")
	for weapon in ["attacco_combinato", "salva_missili"]:
		assert_eq(d.unavailable(weapon), "")
	assert_eq(d.target, "braccia", "The wings are the first thing to aim at")
	assert_true(d.pilot_proposal() in ["attacco_combinato", "salva_missili"], "The pilot never proposes a weapon that cannot reach")


func test_broken_wings_bring_a_flyer_down_for_three_exchanges() -> void:
	var d := _duel("volanti")
	var before := d.attack_factor("attacco_combinato", "corpo")
	_weaken(d, "braccia")
	_exchange(d, "attacco_combinato", "braccia")
	assert_false(d.ways.airborne)
	assert_eq(d.unavailable("maglio_perforante"), "")
	assert_gt(d.attack_factor("attacco_combinato", "corpo") / before, 0.8, "On the ground it hurts more, even with the repeated weapon")
	for i in DuelData.GROUNDED:
		assert_false(d.ways.airborne, "Exchange %d on the ground" % (i + 1))
		assert_eq(d.attack["name"], DuelData.attacks_of(d.species())[3][0], "It fights from the ground")
		_exchange(d, "raffredda")
	assert_true(d.ways.airborne, "Then it takes off again")
	assert_false(d.is_broken("braccia"))
	assert_lt(d.parts["braccia"]["hp"], d.parts["braccia"]["max_hp"], "With wings that hold less")


func test_perfectly_parried_dive_brings_it_down() -> void:
	var d := _duel("volanti")
	var own := DuelData.attacks_of(d.species())
	d.attack = { "name": own[0][0], "pattern": own[0][1], "power": 1.0, "big": false, "dive": true }
	d.intent = "raffica"
	_exchange(d, "attacco_combinato", "corpo", 1)
	assert_true(d.ways.airborne, "A good parry is not enough")
	d.attack = { "name": own[0][0], "pattern": own[0][1], "power": 1.0, "big": false, "dive": true }
	d.intent = "raffica"
	_exchange(d, "attacco_combinato", "corpo", 2)
	assert_false(d.ways.airborne)
	assert_eq(d.ways.ground_left, DuelData.GROUNDED - 1)


func test_harpoon_brings_a_flyer_down_and_stuns_it() -> void:
	GameState.arms["mounted"] = ["arpione", "attacco_combinato", "salva_missili", "lama_stellare"]
	var d := _duel("volanti")
	assert_eq(d.pilot_proposal(), "arpione", "It is made for flyers")
	d.order("arpione")
	d.aim_at("corpo")
	d.confirm()
	assert_false(d.ways.airborne)
	assert_true(d.staggered, "The fall stuns it")
	_finish(d)
	# Un tiro mancato non tiene
	var other := _duel("volanti")
	other.order("arpione")
	other.aim = BossDuel.AIM_MIN
	other._strike()
	assert_true(other.ways.airborne)


func test_without_a_weapon_that_reaches_it_always_dives() -> void:
	GameState.arms["built"] = DuelData.FORGED_WEAPONS.duplicate()
	GameState.arms["mounted"] = ["maglio_perforante", "lama_stellare", "trivella", "lanciafiamme"]
	assert_false(Armory.reaches_sky())
	var d := _duel("volanti")
	for i in 12:
		if d.attack.is_empty() or d.attack["big"]:
			_exchange(d, "raffredda")
			continue
		assert_true(d.attack["dive"], "Its dive can always be parried")
		_exchange(d, "raffredda")


# --- Covata ---

func test_little_ones_take_half_of_every_blow() -> void:
	var d := _duel("covata")
	assert_eq(d.ways.brood, DuelData.BROOD)
	assert_eq(d.target, DuelData.LITTLE_ONES)
	var screened := d.attack_factor("maglio_perforante", "corpo")
	d.ways.brood = 0
	assert_almost_eq(screened / d.attack_factor("maglio_perforante", "corpo"), DuelData.SCREENED, 0.001)


func test_little_ones_can_be_cleared_but_the_mother_is_untouched() -> void:
	var d := _duel("covata")
	var hp: int = _cm.boss["hp"]
	assert_gt(d.ways.culled("salva_missili"), d.ways.culled("maglio_perforante"), "Missiles clear more of them")
	var result := _exchange(d, "salva_missili", DuelData.LITTLE_ONES)
	assert_eq(result["dealt"], 0)
	assert_eq(_cm.boss["hp"], hp)
	assert_eq(d.ways.brood, DuelData.BROOD - roundi(DuelData.WEAPONS["salva_missili"]["brood"]))


func test_whoever_shields_the_mother_goes_down() -> void:
	var d := _duel("covata")
	_exchange(d, "attacco_combinato", "corpo")
	assert_eq(d.ways.brood, DuelData.BROOD - DuelData.SHIELDS, "One of them took the other half")
	assert_eq(d.last_result.get("culled", 0), DuelData.SHIELDS)


func test_bites_cannot_be_parried_and_grow_with_the_brood() -> void:
	var d := _duel("covata")
	_exchange(d, "maglio_perforante", "corpo", 2)
	var many := d.bitten
	assert_gt(many, 0, "Even with every blow parried")
	assert_eq(100000 - GameState.robot.hp, many)
	d.ways.brood = 2
	_exchange(d, "maglio_perforante", "corpo", 2)
	assert_lt(d.bitten, many)
	d.ways.brood = 0
	d.ways.hatch_in = 9
	_exchange(d, "maglio_perforante", "corpo", 2)
	assert_eq(d.bitten, 0)


func test_more_hatch_every_three_exchanges_until_the_nest_breaks() -> void:
	var d := _duel("covata")
	d.ways.brood = 0
	for i in DuelData.HATCH_EVERY - 1:
		_exchange(d, "raffredda")
		assert_eq(d.ways.brood, 0)
	_exchange(d, "raffredda")
	assert_eq(d.ways.brood, DuelData.HATCH)
	d.ways.brood = DuelData.BROOD_MAX
	d.ways.hatch_in = 1
	_exchange(d, "raffredda")
	assert_eq(d.ways.brood, DuelData.BROOD_MAX, "Never more than that")
	d.ways.brood = 0
	_weaken(d, "nido")
	_exchange(d, "salva_missili", "nido")
	assert_true(d.is_broken("nido"))
	for i in 7:
		_exchange(d, "raffredda")
	assert_eq(d.ways.brood, 0, "No nest, no births")


func test_flames_and_finisher_sweep_the_whole_brood() -> void:
	GameState.arms["built"] = ["lanciafiamme"]
	GameState.arms["mounted"] = ["maglio_perforante", "attacco_combinato", "salva_missili", "lanciafiamme"]
	var d := _duel("covata")
	assert_eq(d.pilot_proposal(), "lanciafiamme")
	assert_almost_eq(d.ways.factor("lanciafiamme", "corpo"), 1.0, 0.001, "The mother takes it in full")
	_exchange(d, "lanciafiamme", "corpo")
	assert_eq(d.ways.brood, 0)
	assert_gt(d.last_result["dealt"], 0)
	d.ways.brood = 5
	_cm.boss["hp"] = 20000
	d.command = "colpo_finale"
	assert_almost_eq(d.ways.factor("colpo_finale", ""), 1.0, 0.001)
	d.confirm()
	assert_eq(d.ways.brood, 0)


# --- Colossi ---

func test_colossus_opens_from_the_legs_up() -> void:
	var d := _duel("colossi")
	assert_eq(d.targets(), ["zampa_a", "zampa_b"] as Array[String])
	assert_string_contains(d.aim_at("testa"), "troppo in alto")
	_weaken(d, "zampa_a")
	_exchange(d, "salva_missili", "zampa_a")
	assert_eq(d.ways.posture, FamilyRules.Posture.STANDING, "One leg still holds")
	_weaken(d, "zampa_b")
	_exchange(d, "salva_missili", "zampa_b")
	assert_eq(d.ways.posture, FamilyRules.Posture.KNEELING)
	assert_eq(d.targets(), ["corpo", "braccia"] as Array[String])
	_weaken(d, "corpo")
	_exchange(d, "maglio_perforante", "corpo")
	assert_eq(d.ways.posture, FamilyRules.Posture.FALLEN)
	assert_true("testa" in d.targets())
	assert_almost_eq(d.ways.factor("maglio_perforante", "testa") / d.ways.factor("maglio_perforante", "braccia"), DuelData.HEAD_BONUS, 0.001)


func test_colossus_blows_are_few_and_heavy() -> void:
	for biome in EnemyData.SPECIES:
		var own := DuelData.attacks_of(EnemyData.SPECIES[biome]["colossi"][0])
		for blow in own.slice(0, 2):
			assert_eq(DuelData.parse(blow[1]).size(), 1, "One blow at a time")
			assert_true("~" in blow[1], "And slow")
	var d := _duel("colossi")
	assert_gt(d.attack["power"], DuelData.ATTACK_POWER)


# --- Le armi dell'Armeria ---

func test_drill_ignores_defense_and_covers() -> void:
	var d := _duel("corazzati")
	_cm.boss["defense"] = 0
	var soft := d.forecast("trivella", "corpo")
	_cm.boss["defense"] = 60
	assert_eq(d.forecast("trivella", "corpo"), soft, "Armour makes no difference")
	d.covered = "corpo"
	assert_eq(d.forecast("trivella", "corpo"), soft)
	assert_lt(d.forecast("lama_stellare", "corpo"), d.forecast("lama_stellare", "gambe"))


func test_drill_breaks_parts_sooner() -> void:
	GameState.arms["mounted"] = ["trivella", "attacco_combinato", "salva_missili", "lama_stellare"]
	var d := _duel("corazzati")
	var hp: int = d.parts["corpo"]["hp"]
	d.order("trivella")
	d.aim_at("corpo")
	d.confirm()
	assert_eq(hp - d.parts["corpo"]["hp"], roundi(d.last_result["dealt"] * DuelData.DRILLED))


func test_flames_stop_regeneration_and_burn() -> void:
	GameState.arms["mounted"] = ["lanciafiamme", "attacco_combinato", "salva_missili", "lama_stellare"]
	var d := _duel("rigeneranti")
	_exchange(d, "lanciafiamme", "corpo")
	for i in DuelData.BURN_EXCHANGES - 1:
		var hp: int = _cm.boss["hp"]
		_exchange(d, "raffredda")
		assert_eq(_cm.boss["hp"], hp - int(_cm.boss["max_hp"] * DuelData.BURN), "It burns instead of healing")
	var burnt: int = _cm.boss["hp"]
	_exchange(d, "raffredda")
	assert_gt(_cm.boss["hp"], burnt, "Then it heals again")


func test_freezing_ray_slows_the_next_attack_and_stops_dodging() -> void:
	GameState.arms["mounted"] = ["raggio_gelante", "attacco_combinato", "salva_missili", "lama_stellare"]
	var d := _duel("veloci")
	var before := d.attack_factor("lama_stellare", "corpo")
	d.order("raggio_gelante")
	d.aim_at("corpo")
	d.confirm()
	while d.stage == BossDuel.Stage.STRIKE:
		d.step(0.2)
	assert_true(d._chilled)
	var chilled := d.blow_power()
	var ease: float = d.defense.window
	d._chilled = false
	assert_almost_eq(chilled / d.blow_power(), DuelData.FROZEN_POWER, 0.001)
	assert_gt(ease, DefenseTest.create(d.attack["pattern"], 5.0, 0.2).window, "More time to react")
	_finish(d)
	assert_almost_eq(d.attack_factor("lama_stellare", "corpo") / before, DuelData.BRITTLE / EnemyData.FAMILIES["veloci"]["dodge"], 0.01)
	for i in 2:
		_exchange(d, "raffredda")
	assert_almost_eq(d.attack_factor("lama_stellare", "corpo"), before, 0.01, "Then it dodges again")


func test_harpoon_pins_ground_monsters() -> void:
	GameState.arms["mounted"] = ["arpione", "attacco_combinato", "salva_missili", "lama_stellare"]
	var d := _duel("corazzati")
	var before := d.attack_factor("lama_stellare", "corpo")
	_exchange(d, "arpione", "corpo")
	assert_almost_eq(d.attack_factor("lama_stellare", "corpo") / before, DuelData.PINNED, 0.001)
	d.exchange = 9
	for i in 30:
		assert_eq(d._next_cover(), "", "A pinned monster covers nothing")
	_exchange(d, "raffredda")
	assert_almost_eq(d.attack_factor("lama_stellare", "corpo"), before, 0.001)


# --- Scontri rapidi ---

func test_quick_fights_count_the_family_and_the_right_weapon() -> void:
	for family in EnemyData.SPECIAL:
		var plain := FamilyRules.odds(family, DuelData.BASE_WEAPONS)
		assert_lte(plain["attack"], 1.0)
		var right := FamilyRules.odds(family, [Armory.made_for(family)])
		assert_gt(right["attack"], plain["attack"], "%s: the right weapon helps" % family)
		assert_lt(right["defense"], plain["defense"])
	assert_eq(FamilyRules.odds("corazzati", DuelData.BASE_WEAPONS), { "attack": 1.0, "defense": 1.0 })


func test_quick_fights_never_stop_on_a_family() -> void:
	for family in EnemyData.SPECIAL:
		var d := _duel(family, 900, true)
		GameState.robot.attacco = 14
		for i in 600:
			d.step(0.5)
			if d.stage == BossDuel.Stage.OVER:
				break
		assert_eq(d.stage, BossDuel.Stage.OVER, "%s: the quick fight ends" % family)


func test_a_player_can_win_against_every_family() -> void:
	for family in EnemyData.SPECIAL:
		var d := _duel(family, 1500)
		GameState.robot.attacco = 14
		d.play_out(0.8)
		assert_eq(d.stage, BossDuel.Stage.OVER, "%s: the fight ends" % family)
		assert_lte(_cm.boss["hp"], 0, "%s can be beaten" % family)


# --- Quando arrivano ---

func test_families_arrive_a_little_at_a_time() -> void:
	GameState.stats["victories"] = 0
	GameState.bestiary = {}
	for family in EnemyData.SPECIAL:
		assert_false(EnemyManager.is_unlocked(family), "%s waits" % family)
	GameState.stats["victories"] = EnemyData.FAMILIES["volanti"]["after"]
	assert_true(EnemyManager.is_unlocked("volanti"))
	assert_false(EnemyManager.is_unlocked("covata"))
	GameState.story["act"] = 2
	GameState.story["act2_combats"] = 0
	assert_true(EnemyManager.is_unlocked("covata"))
	assert_false(EnemyManager.is_unlocked("colossi"))
	GameState.story["act2_combats"] = EnemyData.FAMILIES["colossi"]["after"]
	assert_true(EnemyManager.is_unlocked("colossi"))
	GameState.story["act"] = 3
	GameState.story["act2_combats"] = 0
	for family in EnemyData.SPECIAL:
		assert_true(EnemyManager.is_unlocked(family))


func test_a_new_family_comes_first_and_is_played_in_full() -> void:
	GameState.bestiary = {}
	GameState.stats["victories"] = 5
	GameState.next_enemy = {}
	EnemyManager.plan_next([0.99, 0.0])
	assert_eq(GameState.next_enemy["family"], "volanti", "Unlocked and never seen: it is its turn")
	assert_true(FightPlan.is_important(), "The first time is played in full")
	GameState.bestiary["albatrax"] = { "armi": [], "colpi": [] }
	assert_false(EnemyManager.is_new("volanti"), "Any flyer counts")
	assert_false(FightPlan.is_important())
	GameState.next_enemy = {}
	EnemyManager.plan_next([0.99, 0.0])
	assert_eq(GameState.next_enemy["family"], "corazzati")


func test_colossi_are_rarer() -> void:
	GameState.story["act"] = 3
	for biome in EnemyData.SPECIES:
		for family in EnemyData.SPECIAL:
			GameState.bestiary[EnemyData.SPECIES[biome][family][0]] = { "armi": [], "colpi": [] }
	var met := {}
	for i in 600:
		var family: String = EnemyManager._ordinary("", 5, (i + 0.5) / 600.0)["family"]
		met[family] = met.get(family, 0) + 1
	assert_eq(met.size(), EnemyData.FAMILIES.size(), "Every family comes")
	assert_almost_eq(float(met["colossi"]) / met["volanti"], 0.4, 0.03)


func test_general_is_always_a_colossus_never_met() -> void:
	GameState.story["act"] = 3
	for i in 12:
		GameState.bestiary = {}
		var met := []
		for biome in EnemyData.SPECIES:
			if biome != GameState.base_type and met.size() < 3:
				met.append(EnemyData.SPECIES[biome]["colossi"][0])
				GameState.bestiary[met[-1]] = { "armi": [], "colpi": [] }
		FinalProject.find_general()
		var general: Dictionary = FinalProject.state()["general"]
		assert_eq(general["family"], "colossi")
		assert_false(general["species"][0] in met, "Never met before")


# --- A schermo ---

func _screen(d: BossDuel) -> Control:
	var view: Control = load("res://scenes/combat/combat_phase_robot.tscn").instantiate()
	add_child_autofree(view)
	view.set_combat_manager(_cm)
	view.set_process(false)
	view.duel = d
	view.duel_panel.duel = d
	view.console.duel = d
	view._refresh()
	return view


func test_console_lists_what_is_out_of_reach() -> void:
	var view := _screen(_duel("colossi"))
	var texts: Array = view.console._part_buttons.values().map(func(b): return b.text)
	assert_eq(texts.size(), 5)
	assert_eq(texts.filter(func(t): return "in alto" in t).size(), 3, "Only the legs at first: %s" % [texts])
	assert_string_contains(view.console.attack_hint.text, "zampe")


func test_the_exchange_is_told_in_words() -> void:
	var d := _duel("covata")
	var view := _screen(d)
	_exchange(d, "salva_missili", DuelData.LITTLE_ONES)
	assert_string_contains(view._describe(d.last_result), "piccoli in meno")
	d.ways.brood = 0
	_weaken(d, "nido")
	d.waits = {}
	d.covered = ""
	d.order("attacco_combinato")
	d.aim_at("nido")
	d.confirm()
	assert_eq(d.broken_now, "nido")
	assert_string_contains(view._describe(d.last_result), "non nascono più piccoli")


func test_every_weapon_test_says_what_to_do() -> void:
	Armory.state()["built"] = DuelData.FORGED_WEAPONS.duplicate()
	for i in 4:
		Armory.mount(i, DuelData.FORGED_WEAPONS[i])
	for weapon: String in DuelData.FORGED_WEAPONS:
		var d := _duel("corazzati")
		var view := _screen(d)
		d.calibration = true
		assert_eq(d.order(weapon), "", weapon)
		d.confirm()
		assert_eq(d.stage, BossDuel.Stage.CALIBRATE, weapon)
		view._refresh()
		view.duel_panel._overlay.queue_redraw()
		assert_true(view.prompt.visible, weapon)
		for i in 40:
			view._feed_test(0.05)
			view._refresh()
		if weapon == "arpione":
			d.test.done = false
			d.test.hooked = 1.0
			view._refresh_live()
			assert_string_contains(view.prompt._text.text, "cavo")
