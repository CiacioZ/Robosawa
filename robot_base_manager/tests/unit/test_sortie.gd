# test_sortie.gd - Unit test della Sortita in tempo reale (task.md §6.2)
# Raffiche a tempo, Fuoco di sbarramento ad area, scudi per navicella, assetti e
# Pilota automatico.
extends GutTest

var _bm: BaseManager
var _cm: CombatManager


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	_bm = BaseManager.new()
	add_child_autofree(_bm)
	_bm.build_room(RoomData.RoomType.HANGAR, Vector2i.ZERO)
	for i in range(2):
		_bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO)
	var sm := StaffManager.new()
	add_child_autofree(sm)
	for i in range(3):
		var p := sm.recruit("PILOTA")
		p.stats = { "attacco": 5, "difesa": 5, "tecnica": 5 }
		p.lealta = 100
		sm.assign_to_robot(p)
	GameState.combat_count = 12   # livello ~9: più file di nemici
	_cm = CombatManager.new()
	add_child_autofree(_cm)
	seed(7)
	assert_true(_cm.start_combat())


func _alive() -> int:
	return _cm.enemies.filter(func(e): return e["hp"] > 0).size()


## Nemici e navicelle che non muoiono: per misurare senza che la Sortita finisca.
func _immortal() -> void:
	for e in _cm.enemies:
		e["hp"] = 100000
		e["max_hp"] = 100000
	for n in _cm.navicelle:
		n["hp"] = 100000
		n["max_hp"] = 100000


# --- Tempo e raffiche ---

func test_volleys_come_on_a_timer():
	_immortal()
	assert_eq(_cm.sortie_step(CombatManager.VOLLEY_SECONDS / 2), {}, "Nothing before the timer")
	var result := _cm.sortie_step(CombatManager.VOLLEY_SECONDS / 2)
	assert_true(result.has("dealt"), "A volley when the timer expires")
	assert_gt(result["dealt"], 0)


func test_formation_has_positions_front_first():
	var first: Vector2 = _cm.enemy_pos(_cm.enemies[0])
	var last: Vector2 = _cm.enemy_pos(_cm.enemies[-1])
	assert_gt(first.y, last.y, "The first enemies are the front row, closest to the ships")
	for n in _cm.navicelle:
		assert_gt(n["pos"].y, first.y, "Ships below the enemies")


func test_stance_changes_the_next_volley():
	assert_true(_cm.set_stance("difendi"))
	assert_false(_cm.set_stance("balla"))
	_immortal()
	_cm.sortie_step(CombatManager.VOLLEY_SECONDS)
	assert_eq(_cm.command_log.get("difendi", 0), 1)


# --- Fuoco di sbarramento ---

func test_barrage_hits_every_enemy_in_the_area():
	var center: Vector2 = _cm.enemy_pos(_cm.enemies[1])
	var inside := []
	for e in _cm.enemies:
		if _cm.enemy_pos(e).distance_to(center) <= CombatManager.BARRAGE_RADIUS:
			inside.append(e)
	assert_gt(inside.size(), 1, "The formation is dense enough for an area hit")
	var before: Array = _cm.enemies.map(func(e): return e["hp"])
	var shot := _cm.fire_barrage(center)
	assert_eq(shot["hits"], inside.size())
	for i in _cm.enemies.size():
		var e: Dictionary = _cm.enemies[i]
		if e in inside:
			assert_lt(e["hp"], before[i], "Hit inside the radius")
		else:
			assert_eq(e["hp"], before[i], "Untouched outside")


func test_barrage_needs_to_reload():
	var target := _cm.best_barrage_target()
	assert_false(_cm.fire_barrage(target).is_empty())
	assert_true(_cm.fire_barrage(target).is_empty(), "Reloading")
	_immortal()
	_cm.sortie_step(CombatManager.BARRAGE_COOLDOWN)
	assert_false(_cm.fire_barrage(target).is_empty(), "Ready again")


func test_best_target_is_the_densest_group():
	var target := _cm.best_barrage_target()
	var count := func(p: Vector2) -> int:
		return _cm.enemies.filter(func(e): return e["hp"] > 0 and _cm.enemy_pos(e).distance_to(p) <= CombatManager.BARRAGE_RADIUS).size()
	for e in _cm.enemies:
		assert_true(count.call(target) >= count.call(_cm.enemy_pos(e)))


func test_barrage_can_end_the_sortie():
	for e in _cm.enemies:
		e["hp"] = 0
	var last: Dictionary = _cm.enemies[0]
	last["hp"] = 1
	_cm.fire_barrage(_cm.enemy_pos(last))
	assert_eq(_cm.current_phase, CombatManager.CombatPhase.ROBOT, "Last enemy down: on to the Boss")


# --- Scudi ---

func test_shield_reduces_damage_and_drains():
	for e in _cm.enemies:
		e["hp"] = 100000
		e["attack"] = 60
	seed(3)
	var normal: int = _cm.resolve_shooter_turn("attacca")["taken"]
	for n in _cm.navicelle:
		n["hp"] = n["max_hp"]
	for i in _cm.navicelle.size():
		assert_true(_cm.toggle_shield(i))
	seed(3)
	var shielded: int = _cm.resolve_shooter_turn("attacca")["taken"]
	assert_lt(shielded, normal, "Shields absorb part of the hits")
	var reserve := _cm.shield_reserve
	_cm.sortie_step(0.5)
	assert_almost_eq(_cm.shield_reserve, reserve - 0.5 * _cm.navicelle.size(), 0.001, "Each raised shield drains the reserve")


func test_shields_drop_when_the_reserve_is_empty():
	_immortal()
	_cm.toggle_shield(0)
	_cm.sortie_step(CombatManager.SHIELD_RESERVE + 1.0)
	assert_eq(_cm.shield_reserve, 0.0)
	assert_false(_cm.navicelle[0]["shield"])
	assert_false(_cm.toggle_shield(0), "Cannot raise without reserve")


func test_fotonica_has_more_shield():
	assert_eq(_cm.shield_reserve, CombatManager.SHIELD_RESERVE)
	_cm.current_phase = CombatManager.CombatPhase.NONE
	GameState.energy_type = GameData.EnergyType.FOTONICA
	assert_true(_cm.start_combat())
	assert_almost_eq(_cm.shield_reserve, CombatManager.SHIELD_RESERVE * CombatManager.FOTONICA_DEFENSE, 0.001)


# --- Pilota automatico ---

func test_autopilot_fires_and_shields():
	_cm.sortie_auto = true
	_cm.navicelle[0]["hp"] = 1
	var alive := _alive()
	_cm.sortie_step(0.1)
	assert_gt(_cm.barrage_cooldown, 0.0, "The barrage was fired")
	assert_lt(_alive() + (1 if _cm.last_barrage["hits"] == 0 else 0), alive + 1)
	assert_true(_cm.navicelle[0]["shield"], "Shield on the damaged ship")


func test_autopilot_finishes_the_sortie():
	_cm.sortie_auto = true
	var guard := 0
	while _cm.current_phase == CombatManager.CombatPhase.SHOOTER and guard < 2000:
		_cm.sortie_step(0.1)
		guard += 1
	assert_ne(_cm.current_phase, CombatManager.CombatPhase.SHOOTER, "The sortie ends on its own")


# --- Console ---

func test_console_drives_the_sortie():
	var view: Control = load("res://scenes/combat/combat_phase_shooter.tscn").instantiate()
	add_child_autofree(view)
	view.set_process(false)   # il tempo lo scandisce il test
	view.set_combat_manager(_cm)
	view._on_barrage_requested(_cm.best_barrage_target())
	assert_gt(_cm.barrage_cooldown, 0.0, "The click fires a barrage")
	assert_gt(_cm.last_barrage["hits"], 0)
	assert_string_contains(view.log_label.text, "Sbarramento")
	view._set_stance("difendi")
	assert_eq(_cm.stance, "difendi")
	assert_true(view._stance_buttons["difendi"].button_pressed)
	view._on_shield_pressed(0)
	assert_true(_cm.navicelle[0]["shield"])
	view._toggle_pause()
	var t := _cm.sortie_time
	view._process(1.0)
	assert_eq(_cm.sortie_time, t, "Paused: time stands still")
	view._toggle_pause()
	view._process(CombatManager.VOLLEY_SECONDS)
	assert_gt(_cm.sortie_time, t)
	assert_string_contains(view.log_label.text, "Raffica")


## La scena non anticipa i conti: chi è colpito cala quando il colpo arriva.
func test_scene_shows_hits_when_they_land():
	var view: Control = load("res://scenes/combat/combat_phase_shooter.tscn").instantiate()
	add_child_autofree(view)
	view.set_process(false)
	view.set_combat_manager(_cm)
	var stage: SortieStage = view.arena.stage
	stage.set_process(false)
	for n in _cm.navicelle:
		n["hp"] = 1000
		n["max_hp"] = 1000
	for e in _cm.enemies:
		e["attack"] = 100
	stage._reset()
	_cm.enemies[0]["hp"] = 1
	_cm._initiative_turns = 0
	_cm.sortie_step(CombatManager.VOLLEY_SECONDS)
	assert_eq(_cm.enemies[0]["hp"], 0)
	stage._follow(0.0)
	assert_true(stage.alien_alive(0), "The laser is still flying")
	var hurt := -1
	for i in _cm.navicelle.size():
		if _cm.navicelle[i]["hp"] < 1000:
			hurt = i
	assert_eq(stage.shown_hp(hurt), 1000, "And so is the reply")
	_cm.sortie_time += 1.2
	stage._follow(0.0)
	assert_false(stage.alien_alive(0), "Now it explodes")
	assert_eq(stage.shown_hp(hurt), _cm.navicelle[hurt]["hp"])
	assert_gt(stage.texts.size(), 0, "Damage in numbers")


func test_farewell_ends_on_its_own_or_with_space():
	var view: Control = load("res://scenes/combat/combat_phase_shooter.tscn").instantiate()
	add_child_autofree(view)
	view.set_process(false)
	view.set_combat_manager(_cm)
	view.arena.stage.set_process(false)
	watch_signals(view)
	for e in _cm.enemies:
		e["hp"] = 0
	_cm.enemies[0]["hp"] = 1
	_cm.fire_barrage(_cm.enemy_pos(_cm.enemies[0]))
	view.play_farewell()
	view.arena.stage._follow(0.1)
	view._process(0.1)
	assert_signal_not_emitted(view, "farewell_done")
	assert_true(view.arena.stage.won())
	view.arena.stage._follow(SortieStage.ENDING_SECONDS + 0.1)
	view._process(0.1)
	assert_signal_emit_count(view, "farewell_done", 1)
	view._process(0.1)
	assert_signal_emit_count(view, "farewell_done", 1, "Only once")
