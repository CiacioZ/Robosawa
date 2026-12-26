# test_combat_art.gd - Disegni dei minigiochi di combattimento (CombatArt) e registro della raffica
extends GutTest


func before_each():
	PixelArt.reload()


func _check_sheet(phase: String, key: String, columns: int, rows: int) -> void:
	var info := CombatArt.info(phase, key)
	assert_false(info.is_empty(), "%s/%s in art.json" % [phase, key])
	var tex := PixelArt.texture(info.get("image", ""))
	assert_not_null(tex, "%s/%s loads" % [phase, key])
	if tex != null:
		var size := PixelArt.vec(info["size"])
		assert_eq(tex.get_size(), Vector2(size.x * columns, size.y * rows), "%s/%s size" % [phase, key])


func test_sortie_sprites():
	_check_sheet("sortie", "navicelle", 3, 3)
	var enemies: Array = CombatArt.info("sortie", "nemici")["rows"]
	_check_sheet("sortie", "nemici", 2, enemies.size())
	for family in EnemyData.FAMILIES:
		assert_has(enemies, family, "A sprite for the %s" % family)
	for thesis in EnemyData.NEMESES:
		assert_has(enemies, EnemyData.NEMESES[thesis]["id"], "A sprite for every nemesis")
	_check_sheet("sortie", "esplosione", 6, 1)
	_check_sheet("sortie", "sbarramento", 6, 1)
	_check_sheet("sortie", "colpi", 4, 1)


func test_boss_sprites():
	var robot: Array = CombatArt.info("boss", "robot")["names"]
	_check_sheet("boss", "robot", robot.size(), 1)
	var boss := CombatArt.info("boss", "boss")
	_check_sheet("boss", "boss", (boss["names"] as Array).size(), (boss["rows"] as Array).size())
	assert_has(boss["rows"], "robot_nero", "Kurogane has its own look")
	for pose in BossDuelPanel.CHARGE_POSES.values() + BossDuelPanel.STRIKE_POSES.values():
		assert_has(robot, pose)


func test_docking_sprites():
	_check_sheet("docking", "pilder", 2, 1)
	_check_sheet("docking", "pezzi", 4, 2)
	_check_sheet("docking", "nuvole", 3, 1)


func test_pixel_size_keeps_whole_pixels_on_retina():
	for h in [300.0, 420.0, 517.0, 760.0]:
		var px := CombatArt.pixel_size(h, 120.0)
		assert_eq(px * 2.0, roundf(px * 2.0), "Height %d" % h)
		assert_gte(px, 1.0)


func test_volley_is_recorded_for_the_animation():
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.TITANO_SOLITARIO, false)
	var cm := CombatManager.new()
	add_child_autofree(cm)
	var pilot := StaffData.new()
	pilot.id = 99
	pilot.name = "Prova"
	pilot.role = StaffData.Role.PILOTA
	pilot.stats = { "attacco": 6, "difesa": 6, "tecnica": 6, "velocita": 6 }
	cm.current_phase = CombatManager.CombatPhase.SHOOTER
	cm.navicelle = [{ "pilot": pilot, "hp": 100, "max_hp": 100, "stats": pilot.stats, "pos": Vector2(0.5, 0.88),
		"breakdown": TraumaManager.Breakdown.NONE, "shield": false }]
	cm.enemies = [{ "hp": 5000, "max_hp": 5000, "attack": 8, "defense": 2, "home": Vector2(0.5, 0.4) }]
	cm.encounter = { "family": "", "name": "Nemici", "nemesis": false, "ability": "", "level": 1 }
	cm.resolve_shooter_turn("attacca")
	var v := cm.last_volley
	assert_eq(v["shots"].size(), 1, "The ship's laser")
	assert_eq(v["shots"][0]["nav"], 0)
	assert_eq(v["shots"][0]["enemy"], 0)
	assert_gt(v["shots"][0]["dmg"], 0)
	assert_eq(v["hits"].size(), 1, "The enemy's reply")
