# test_final_assault.gd - L'assalto finale (GDD §6.4, 2026-12-30): con che cosa si parte, la Sortita in
# due parti con le navi delle regioni, la seconda forma dell'Imperatore e i colpi della macchina.
extends GutTest

const E := GameData.EnergyType
const Stage := BossDuel.Stage

var _cm: CombatManager
var _bm: BaseManager
var _site: RoomData


func before_each():
	seed(41)
	_start(E.NUCLEARE)


func after_each():
	GameState.attack = {}


## Davanti al varco, con la macchina carica e il Cantiere intatto; lo scontro è già cominciato.
func _start(energy: int, archetype: int = GameData.RobotArchetype.TITANO_SOLITARIO, fight := true) -> void:
	GameState.start_new_game("Test", energy, GameData.BaseType.GEOFRONT, archetype, false, 3)
	GameState.resources = { "energia": 5000, "leghe": 5000, "fondi": 5000, "dati": 5000 }
	_bm = add_child_autofree(BaseManager.new())
	_bm.build_room(RoomData.RoomType.HANGAR, Vector2i(0, 0))
	_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i(0, 3))
	_site = GameState.base_graph.nodes[_bm.build_room(FinalProject.SITE_TYPE, Vector2i(6, 1))]
	GameState.resources["fondi"] = 5000
	var sm: StaffManager = add_child_autofree(StaffManager.new())
	for i in GameState.robot.get_required_pilots():
		var p := sm.recruit("PILOTA")
		p.stats = { "attacco": 5, "difesa": 5, "tecnica": 5 }
		p.lealta = 100
		p.stress = 0
		p.primary_trait = StaffData.Trait.AGGRESSIVO
		p.secondary_trait = StaffData.Trait.IMPULSIVO
		sm.assign_to_robot(p)
	for i in GameState.robot.get_required_support():
		sm.assign_to_room(sm.recruit("TECNICO_HANGAR"), 0)
	GameState.story.merge({ "act": 3, "rival": "arrested", "countdown": 5, "risk": 0 }, true)
	GameState.project.merge({ "blocks": FinalProject.BLOCKS, "core": FinalProject.FITTED, "charge": FinalProject.CHARGE }, true)
	for id in GameState.regions:
		GameState.regions[id]["panic"] = 0
	GameState.next_enemy = {}
	if fight:
		_take_off()


func _take_off() -> void:
	WorldManager.start_attack([GameState.home_region])
	GameState.attack["final"] = true
	WorldManager.set_defending(GameState.home_region)
	GameState.story["fight"] = StoryManager.Fight.FINAL
	_cm = add_child_autofree(CombatManager.new())
	_cm.docking_enabled = false
	assert_true(_cm.start_combat())


## Finita la Sortita, davanti all'Imperatore.
func _duel(second := false) -> BossDuel:
	for e in _cm.enemies:
		e["hp"] = 0
	_cm._end_sortie()
	assert_eq(_cm.current_phase, CombatManager.CombatPhase.ROBOT)
	var d := BossDuel.new()
	d.finisher_enabled = false
	d.calibration = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	d.setup(_cm, rng)
	d.crisis_at = -1
	if second:
		_cm.boss["hp"] = 0
		d._take_second_form()
	return d


## Uno scambio intero: l'arma, e quante difese riescono (0-1).
func _exchange(d: BossDuel, command: String, defended := 0.0) -> void:
	d.waits = {}
	d.heat = 0
	d.order(command)
	d.aim_at("corpo")
	d.confirm()
	_to_decision(d, defended)


func _to_decision(d: BossDuel, defended := 0.0) -> void:
	var guard := 0
	while d.stage not in [Stage.DECIDE, Stage.OVER] and guard < 400:
		guard += 1
		if d.stage == Stage.DEFEND:
			for i in d.defense.play(defended, d._rng):
				d._blow_lands(i)
			d._end_defense()
		else:
			d.step(0.2)


# --- Con che cosa si parte ---

func test_calm_regions_send_a_ship():
	var ids: Array = GameState.regions.keys()
	assert_eq(FinalAssault.ships().size(), ids.size(), "Everyone is calm")
	GameState.regions[ids[0]]["panic"] = AssaultData.SHIP_PANIC
	GameState.regions[ids[1]]["panic"] = AssaultData.SHIP_PANIC - 1
	GameState.regions[ids[2]]["withdrawn"] = true
	var ships := FinalAssault.ships()
	assert_false(ids[0] in ships, "Too scared")
	assert_true(ids[1] in ships)
	assert_false(ids[2] in ships, "It has left us")
	assert_eq(_cm.sortie_forces()["allies"], ships)


func test_the_map_tells_who_comes():
	var id: String = GameState.regions.keys()[0]
	assert_string_contains(FinalAssault.ship_text(id), "Manderà una nave")
	GameState.regions[id]["panic"] = 60
	assert_string_contains(FinalAssault.ship_text(id), "sotto %d" % AssaultData.SHIP_PANIC)
	GameState.story["countdown"] = 1
	assert_string_contains(ProjectText.gate(), "col prossimo attacco")
	GameState.story["countdown"] = 0
	assert_string_contains(ProjectText.gate(), "aperto")


func test_after_a_defeat_fewer_ships_come():
	for id in GameState.regions:
		WorldManager.modify_panic(id, StoryData.FINAL_FAIL_PANIC, "prova")
	assert_eq(FinalAssault.ships().size(), 0, "Right after a defeat nobody comes")
	var minutes := StoryData.FINAL_FAIL_PANIC - AssaultData.SHIP_PANIC + 1
	assert_gt(minutes * WorldManager.CALM_PERIOD, StoryData.FINAL_RETRY_CYCLES, "Not even at the first retry")
	for id in GameState.regions:
		WorldManager.modify_panic(id, -minutes, "calma")
	assert_eq(FinalAssault.ships().size(), GameState.regions.size(), "Who waits has them back")


func test_the_machine_is_as_strong_as_its_site():
	assert_eq(FinalAssault.power(), 1.0)
	_site.hp = _site.max_hp / 2
	assert_almost_eq(FinalAssault.power(), 0.5, 0.01)
	assert_true(FinalAssault.can_fire())
	GameState.project["charge"] = 0
	assert_false(FinalAssault.can_fire(), "Not charged")
	GameState.project["charge"] = FinalProject.CHARGE
	GameState.base_graph.nodes.erase(_site.id)
	assert_eq(FinalAssault.power(), 0.0)
	assert_false(FinalAssault.can_fire(), "No site, no shots")


func test_every_effect_can_be_told():
	for energy in E.values():
		GameState.energy_type = energy
		for strength: float in [1.0, 0.5]:
			var line := FinalAssault.effect_line(strength)
			assert_gt(line.length(), 20)
			assert_false("%d" in line or "%%" in line, line)
		assert_eq(FinalAssault.shots(), 1 if energy == E.NUCLEARE else 3)
		assert_ne(FinalAssault.effect_line(1.0), FinalAssault.effect_line(0.5), "A damaged site says so")


func test_the_departure_report():
	var cards := FinalAssault.report([])
	assert_eq(cards.size(), 4)
	assert_eq(cards[0]["state"], 1)
	assert_eq(cards[1]["state"], 1)
	_site.hp = _site.max_hp / 2
	for id in GameState.regions:
		GameState.regions[id]["panic"] = 50
	GameState.robot.hp = GameState.robot.max_hp / 3
	GameState.resources["energia"] = 0
	cards = FinalAssault.report([{ "id": GameState.staff[0].id, "name": "Prova", "grounded": "il pozzo è crollato" }])
	assert_eq(cards[0]["state"], 0, "The machine fires, but weaker")
	assert_string_contains(cards[0]["text"], "50%")
	assert_eq(cards[1]["state"], -1)
	assert_eq(cards[2]["state"], -1)
	assert_string_contains(cards[2]["text"], "il pozzo è crollato")
	assert_eq(cards[3]["state"], -1)
	GameState.project["charge"] = 0
	assert_eq(FinalAssault.report([])[0]["state"], -1)
	# Col rivale reclutato si vede il rischio, e quanto tempo c'è ancora per abbassarlo
	GameState.story.merge({ "rival": "ally", "risk": 28, "countdown": 1 }, true)
	cards = FinalAssault.report([])
	assert_eq(cards.size(), 6)
	assert_string_contains(cards[4]["title"], "28%")
	assert_eq(cards[5]["state"], -1, "Last chance")
	GameState.story["countdown"] = 0
	assert_eq(FinalAssault.report([]).size(), 5, "He is already here")


# --- L'assalto scelto da noi non è un attacco alla base ---

func test_our_assault_leaves_the_home_region_alone():
	assert_true(FinalAssault.is_ours())
	assert_false(WorldManager.is_home_attack(), "We fight beyond the gate")
	assert_eq(WorldManager.resolve_attack(false), "")
	assert_eq(GameState.regions[GameState.home_region]["panic"], 0)
	assert_false(WorldManager.is_alarm())
	GameState.story["countdown"] = 0
	WorldManager.start_attack([GameState.home_region])
	GameState.attack["final"] = true
	WorldManager.set_defending(GameState.home_region)
	assert_false(FinalAssault.is_ours())
	assert_true(WorldManager.is_home_attack(), "This time he comes to us")


func test_our_assault_can_be_given_up():
	var wm: WorldManager = add_child_autofree(WorldManager.new())
	GameState.attack["countdown"] = 1
	var report := wm.on_cycle(false)
	assert_false(report.get("final_missed", false), "Nobody has lost anything")
	assert_false(WorldManager.is_alarm())
	assert_eq(StoryManager.fight(), StoryManager.Fight.NORMAL)
	assert_eq(GameState.regions[GameState.home_region]["panic"], 0)
	# Quello imposto dal conto alla rovescia invece no
	GameState.story["countdown"] = 0
	WorldManager.start_attack([GameState.home_region])
	GameState.attack.merge({ "final": true, "countdown": 1 }, true)
	assert_true(wm.on_cycle(false).get("final_missed", false))


func test_the_ending_without_the_machine():
	assert_eq(StoryManager.ending(), StoryData.ENDINGS[E.NUCLEARE])
	GameState.project["charge"] = 0
	assert_eq(StoryManager.ending(), StoryData.ENDING_ALONE)


# --- La Sortita: il varco, la guardia, le navi delle regioni ---

func _sortie(changes := {}) -> SortieGame:
	var forces := _cm.sortie_forces()
	forces.merge(changes, true)
	var g := SortieGame.create(forces, SortieGame.FIELD, 7)
	g.on_hit = _cm.sortie_hit
	return g


func test_the_gate_is_halfway():
	var g := _sortie()
	assert_gt(g.gate_at, 0)
	assert_lt(g.gate_at, g.waves.size())
	for i in g.waves.size():
		var kinds: Array = g.waves[i].map(func(group): return group[0])
		assert_eq("guardia" in kinds, i >= g.gate_at, "The guard waits beyond: wave %d" % (i + 1))
	var nav: Dictionary = g.ships[0]["nav"]
	nav["hp"] = 1
	g.bombs = 0
	g.wave = g.gate_at
	g._run_waves()
	assert_eq(g.stage, SortieGame.Stage.GATE)
	assert_false(g.beyond)
	g.step(0.2)
	for i in 60:
		g.step(0.1)
	assert_true(g.beyond)
	assert_eq(g.stage, SortieGame.Stage.WAVES)
	assert_gt(g.wave, g.gate_at, "And the guard is here")
	assert_gte(nav["hp"], int(nav["max_hp"] * SortieGame.GATE_REPAIR), "The crew has fixed something on the way")
	assert_eq(g.bombs, 1)


func test_a_common_sortie_has_no_gate():
	_start(E.NUCLEARE, GameData.RobotArchetype.TITANO_SOLITARIO, false)
	_cm = add_child_autofree(CombatManager.new())
	assert_true(_cm.start_combat())
	var g := _sortie()
	assert_eq(g.gate_at, 0)
	assert_true(g.allies.is_empty())
	assert_eq(g.gate_progress(), 0.0)


func test_region_ships_fight_and_fall():
	var g := _sortie({ "allies": ["europa", "africa"] })
	assert_eq(g.allies.size(), 2)
	var fired := false
	for i in 80:
		g.step(0.05)
		fired = fired or g.shots.any(func(s): return s["kind"] == "alleata")
	assert_true(fired, "They fire too")
	var ally: Dictionary = g.allies[0]
	ally["grace"] = 0.0
	ally["hp"] = 1
	assert_true(g._hurt_ally(ally, "colpo"))
	assert_eq(g.alive_allies().size(), 1)
	assert_eq(g.events.back()[0], "alleata_abbattuta")
	g.result = "vittoria"
	_cm.finish_sortie(g)
	assert_eq(_cm.region_ships, { "sent": 2, "back": 1 }, "The report tells who came back")


# --- L'Imperatore ---

func test_the_emperor_belongs_to_no_family():
	assert_eq(_cm.encounter["family"], "")
	assert_eq(_cm.boss["form"], 1)
	assert_true(_cm.beyond)
	assert_eq(_cm.machine["shots"], 1)
	assert_eq(_cm.machine["power"], 1.0)


func test_the_first_form_falls_and_changes():
	var d := _duel()
	_cm.boss["hp"] = 1
	d.heat = 60
	d.waits = { "raggio_fotonico": 3 }
	var old: int = _cm.boss["max_hp"]
	_exchange(d, "lama_stellare")
	assert_eq(d.stage, Stage.DECIDE, "Not over: he has changed")
	assert_true(_cm.is_second_form())
	assert_true(_cm.is_armoured())
	assert_almost_eq(float(_cm.boss["max_hp"]), old * AssaultData.SECOND_HP[E.NUCLEARE], 2.0)
	assert_eq(_cm.boss["hp"], _cm.boss["max_hp"])
	assert_eq(_cm.encounter["species"], EnemyData.SECOND_SPECIES)
	assert_eq(d.heat, 0, "The Robot has cooled down")
	assert_true(d.waits.is_empty())
	assert_true(d.parts.values().all(func(p): return not p["broken"]), "New parts")
	assert_true(GameState.story["second_form"], "The manual can tell it now")
	_cm.boss["hp"] = 1
	_exchange(d, "lama_stellare")
	assert_eq(d.stage, Stage.OVER)
	assert_eq(_cm.current_phase, CombatManager.CombatPhase.NONE)


func test_the_armour_halves_every_weapon():
	_duel(true)
	var closed: int = _cm.forecast_robot_turn("maglio_perforante")["dealt"]
	_cm.machine["open"] = 1
	assert_almost_eq(closed / float(_cm.forecast_robot_turn("maglio_perforante")["dealt"]), AssaultData.ARMOUR, 0.03)


func test_the_machine_waits_for_the_second_form():
	var d := _duel()
	assert_ne(d.fire(), "")
	assert_eq(_cm.machine["shots"], 1)
	assert_false(d.should_fire())


func test_an_order_does_not_cost_the_exchange():
	_start(E.PSICOTRONICA)
	var d := _duel(true)
	var exchange := d.exchange
	assert_eq(d.fire(), "")
	assert_eq(d.stage, Stage.MACHINE)
	_to_decision(d)
	assert_eq(d.exchange, exchange)
	assert_false(_cm.is_armoured())
	assert_ne(d.fire(), "", "It is recharging")
	for i in AssaultData.OPEN_EXCHANGES:
		_cm.boss["hp"] = _cm.boss["max_hp"]
		_exchange(d, "lama_stellare")
	assert_true(_cm.is_armoured(), "Closed again")
	assert_eq(_cm.machine_unavailable(), "")
	assert_eq(_cm.machine["shots"], 2)


func test_without_the_machine_nobody_fires():
	_start(E.FOTONICA, GameData.RobotArchetype.TITANO_SOLITARIO, false)
	GameState.project["charge"] = 0
	_take_off()
	var d := _duel(true)
	assert_true(_cm.machine.is_empty())
	assert_false(d.has_machine())
	assert_ne(d.fire(), "")
	assert_false(_cm.is_joint_blow())
	assert_eq(_cm.armour_factor("colpo_finale"), AssaultData.ARMOUR, "The armour stops the finisher too")


# --- I colpi delle sei macchine ---

func test_the_warhead_destroys_the_armour():
	_duel(true)
	var hp: int = _cm.boss["hp"]
	assert_eq(_cm.fire_machine()["dealt"], int(_cm.boss["max_hp"] * AssaultData.WARHEAD))
	assert_eq(_cm.boss["hp"], hp - int(_cm.boss["max_hp"] * AssaultData.WARHEAD))
	for i in 9:
		_cm.end_exchange()
	assert_false(_cm.is_armoured(), "Forever")
	assert_ne(_cm.machine_unavailable(), "", "One shot only")


func test_the_warhead_never_kills():
	_duel(true)
	_cm.boss["hp"] = 3
	_cm.fire_machine()
	assert_eq(_cm.boss["hp"], 1, "The last blow is ours")


func test_the_amplifier_holds_him():
	_start(E.PSICOTRONICA)
	var d := _duel(true)
	d.fire()
	_to_decision(d)
	var hp: int = GameState.robot.hp
	for i in 2:
		_cm.boss["hp"] = _cm.boss["max_hp"]
		_exchange(d, "lama_stellare")
		assert_eq(GameState.robot.hp, hp, "He does not attack")
	assert_eq(_cm.attack_share(), 1.0, "Then he is himself again")


func test_the_bridge_heals_the_robot():
	_start(E.XENOBIOLOGIA)
	_duel(true)
	GameState.robot.hp = 10
	var healed: int = _cm.fire_machine()["healed"]
	assert_eq(healed, int(GameState.robot.max_hp * AssaultData.HEAL))
	assert_eq(GameState.robot.hp, 10 + healed)


func test_the_mirror_doubles_the_blows():
	_start(E.FOTONICA)
	_duel(true)
	_cm.machine["open"] = 1
	var plain: int = _cm.forecast_robot_turn("maglio_perforante")["dealt"]
	_cm.fire_machine()
	assert_almost_eq(_cm.forecast_robot_turn("maglio_perforante")["dealt"] / float(plain), 1.0 + AssaultData.BLIND, 0.03)


func test_the_portal_sends_one_attack_back():
	_start(E.QUANTISTICA)
	_duel(true)
	assert_eq(_cm.reflect(false), 0, "No portal yet")
	_cm.fire_machine()
	assert_eq(_cm.attack_share(), 0.0)
	var hp: int = _cm.boss["hp"]
	var back := _cm.reflect(true)
	assert_gt(back, int(_cm.boss["max_hp"] * AssaultData.REFLECT), "The big one hurts more")
	assert_eq(_cm.boss["hp"], hp - back)
	_cm.end_exchange()
	assert_eq(_cm.attack_share(), 1.0, "Only once")


func test_the_shield_deflects_for_three_exchanges():
	_start(E.MAGNETICA)
	_duel(true)
	_cm.fire_machine()
	for i in 3:
		assert_eq(_cm.attack_share(), 0.0, "Exchange %d" % (i + 1))
		_cm.end_exchange()
	assert_eq(_cm.attack_share(), 1.0)


func test_a_damaged_site_means_weaker_shots():
	for energy in [E.PSICOTRONICA, E.QUANTISTICA, E.MAGNETICA]:
		_start(energy, GameData.RobotArchetype.TITANO_SOLITARIO, false)
		_site.hp = _site.max_hp / 2
		_take_off()
		_duel(true)
		_cm.fire_machine()
		assert_almost_eq(_cm.attack_share(), 0.5, 0.02, "Half of the attack gets through")
		assert_false(_cm.is_armoured(), "The armour opens anyway")
	_start(E.NUCLEARE, GameData.RobotArchetype.TITANO_SOLITARIO, false)
	_site.hp = _site.max_hp / 2
	_take_off()
	_duel(true)
	assert_almost_eq(float(_cm.fire_machine()["dealt"]), _cm.boss["max_hp"] * AssaultData.WARHEAD / 2.0, 2.0)


func test_the_last_blow_is_given_together():
	var d := _duel(true)
	assert_true(_cm.is_joint_blow())
	assert_true(_cm.is_armoured())
	assert_gt(_cm.armour_factor("colpo_finale"), 1.0, "The armour does not stop it")
	assert_eq(_cm.armour_factor("maglio_perforante"), AssaultData.ARMOUR)
	_cm.boss["hp"] = int(_cm.boss["max_hp"] * 0.05)
	_exchange(d, "colpo_finale")
	assert_eq(d.stage, Stage.OVER)
	assert_true(d.last_result.get("joint", false))


# --- Dall'inizio alla fine ---

func test_every_thesis_can_reach_the_end():
	for energy in E.values():
		for archetype in GameData.RobotArchetype.values():
			_start(energy, archetype)
			GameState.robot.attacco = 25
			GameState.robot.difesa = 25
			var d := _duel()
			d.play_out(0.9, 90)
			assert_eq(d.stage, Stage.OVER, "%s / %s" % [E.keys()[energy], GameData.RobotArchetype.keys()[archetype]])
			assert_true(GameState.robot.hp <= 0 or _cm.boss["hp"] <= 0)
			if _cm.is_second_form():
				assert_lt(_cm.machine["shots"], FinalAssault.shots(), "The automatic pilot uses the machine")


func test_the_automatic_pilot_fires_too():
	var d := _duel()
	d.auto = true
	GameState.robot.attacco = 25
	GameState.robot.difesa = 25
	var guard := 0
	while d.stage != Stage.OVER and guard < 3000:
		guard += 1
		d.step(0.25)
	assert_eq(d.stage, Stage.OVER)
	assert_true(_cm.is_second_form(), "He has changed on the way")
	assert_eq(_cm.machine["shots"], 0)
