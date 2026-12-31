# test_combat_art.gd - Disegni dei minigiochi di combattimento (CombatArt) e registro della raffica
extends GutTest

const ROBOTS := ["robot", "robot_squadra", "robot_modulare"]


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
	_check_sheet("sortie", "navicelle", 9, 5)
	var ships: Array = CombatArt.info("sortie", "aliene")["rows"]
	_check_sheet("sortie", "aliene", 8, ships.size())
	_check_sheet("sortie", "nemici", 2, ships.size())
	assert_eq(CombatArt.info("sortie", "nemici")["rows"], ships, "The world map shows the same ships")
	for family in EnemyData.FAMILIES:
		assert_has(ships, family, "A ship for the %s" % family)
	for thesis in EnemyData.NEMESES:
		assert_has(ships, EnemyData.NEMESES[thesis]["ability"], "A ship for every nemesis")
	for list in ["effetti", "sfondo"]:
		assert_gt(CombatArt.info("sortie", list).size(), 3)
		for key in CombatArt.info("sortie", list):
			var item: Variant = CombatArt.info("sortie", list)[key]
			assert_not_null(PixelArt.texture(item["image"] if item is Dictionary else item), "%s loads" % key)
	for key in ["image", "luci"]:
		assert_eq(PixelArt.texture(CombatArt.info("sortie", "nave_madre")[key]).get_size(),
			PixelArt.vec(CombatArt.info("sortie", "nave_madre")["size"]), "Mothership: %s" % key)


## La scorta ha i colori del Boss che accompagna, livrea compresa.
func test_escort_wears_the_colors_of_its_boss():
	var kinds := {}
	for biome in GameData.BaseType.values():
		for family in EnemyData.FAMILIES:
			kinds[EnemyData.SPECIES[biome][family][0]] = { "family": family }
	for ability in EnemyData.NEMESIS_SPECIES:
		kinds[EnemyData.NEMESIS_SPECIES[ability][0]] = { "ability": ability }
	var rows: Array = CombatArt.info("sortie", "aliene")["rows"]
	var seen := {}
	for kind in kinds:
		var encounter: Dictionary = kinds[kind]
		encounter["species"] = [kind, kind]
		assert_eq(rows[SortieStage.alien_row(encounter)], encounter.get("ability", encounter.get("family", "")), "%s: its own ship" % kind)
		for coat in EnemyData.COATS:
			encounter["coat"] = coat
			var colors := SortieStage.coat_of(encounter)
			assert_eq((colors["da"] as Array).size(), (colors["a"] as Array).size())
			assert_lte((colors["da"] as Array).size(), PixelStage.COAT_COLORS)
			assert_false(seen.has(str(colors["a"])), "%s/%d has colors of its own" % [kind, coat])
			seen[str(colors["a"])] = true
	assert_eq(rows[SortieStage.alien_row({ "species": ["robot_nero", ""], "family": "" })], "kurogane")
	var emperor := { "species": EnemyData.FINAL_SPECIES }
	assert_ne(SortieStage.alien_row(emperor, 0), SortieStage.alien_row(emperor, 1), "The Emperor brings every ship")


func _giants() -> Array:
	return EnemyData.SPECIES.values().map(func(kinds): return kinds["colossi"][0])


func _flyers() -> Array:
	return EnemyData.SPECIES.values().map(func(kinds): return kinds["volanti"][0])


func test_boss_fighters_have_every_animation():
	var all: Dictionary = CombatArt.phase("boss")["lottatori"]
	var kinds: Array = ["robot", "robot_squadra", "robot_modulare", "robot_nero", "invasori", EnemyData.FINAL_SPECIES[0]]
	for biome in GameData.BaseType.values():
		for family in EnemyData.FAMILIES:
			kinds.append(EnemyData.SPECIES[biome][family][0])
	for thesis in EnemyData.NEMESES:
		kinds.append(EnemyData.NEMESIS_SPECIES[EnemyData.NEMESES[thesis]["ability"]][0])
	for kind in kinds:
		assert_true(all.has(kind), "A Boss for %s" % kind)
	for kind in all:
		var info: Dictionary = all[kind]
		var tex := PixelArt.texture(info["image"])
		assert_not_null(tex, "%s loads" % kind)
		var cell := PixelArt.vec(info["size"])
		var frames := int(tex.get_width() / cell.x) * int(tex.get_height() / cell.y)
		var wanted: Array = ["idle", "maglio_carica", "maglio", "raggio_carica", "raggio", "scudo", "evasione", "colpito", "finale", "vittoria", "ko"] \
			if kind in ROBOTS else ["idle", "carica_carica", "carica", "raffica_carica", "raffica", "accumulo", "guardia", "colpito", "sconfitto"]
		if kind in _giants():       # hanno tre posizioni, e pochi colpi
			wanted = ["idle", "carica_carica", "carica", "accumulo", "colpito", "pestone_carica", "pestone", "si_piega", "idle_1", "carica_1",
				"colpito_1", "crolla", "idle_2", "carica_2", "colpito_2", "sconfitto"]
		elif kind in _flyers():
			wanted = wanted + ["idle_terra", "carica_carica_terra", "carica_terra", "colpito_terra"]
		for anim in wanted:
			assert_true(info["anims"].has(anim), "%s: %s" % [kind, anim])
			var a: Dictionary = info["anims"][anim]
			assert_true(int(a["start"]) + int(a["count"]) <= frames, "%s/%s is inside the sheet" % [kind, anim])
		if kind not in ROBOTS + ["robot_nero", "invasori"] and not kind.begins_with(EnemyData.FINAL_SPECIES[0]):
			assert_eq((info["tinte"] as Array).size(), EnemyData.COATS - 1, "%s has its coats" % kind)
			for coat in info["tinte"]:
				assert_eq((coat["da"] as Array).size(), (coat["a"] as Array).size())
				assert_lte((coat["da"] as Array).size(), PixelStage.COAT_COLORS)
	for pose in BossStage.CHARGES.values():
		for robot in ROBOTS:
			assert_true(all[robot]["anims"].has(pose), "%s: %s" % [robot, pose])


## Ogni tipo di Robot è lo stesso nell'Aggancio e contro il Boss, col suo pugno razzo.
func test_every_archetype_has_its_robot():
	var seen := {}
	for archetype in GameData.RobotArchetype.values():
		GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT, archetype, false)
		var kind := BossStage.robot_kind()
		assert_false(seen.has(kind), "%s only once" % kind)
		seen[kind] = true
		assert_true(CombatArt.info("boss", "effetti").has(kind.replace("robot", "pugno")), "Rocket fist of %s" % kind)
	assert_eq(seen.keys(), ROBOTS)


func test_docking_art():
	for list in ["pezzi", "luoghi"]:
		var all: Dictionary = CombatArt.info("docking", list)
		assert_gt(all.size(), 5)
		for key in all:
			var tex := PixelArt.texture(all[key]["image"])
			assert_not_null(tex, "%s loads" % key)
			var cell := PixelArt.vec(all[key]["size"])
			var across := int(all[key]["frames"]) if not all[key].get("verticale", false) else 1
			assert_eq(tex.get_width(), int(cell.x) * across, "%s width" % key)
	assert_eq(PixelArt.texture(DockingStage.part("squadra")["image"]).get_height(), int(DockingStage.part("squadra")["size"][1]) * 5, "A ship for each of the five Pilots")
	for slot in ModularDockStage.SLOTS + ["busto"]:
		assert_has(DockingStage.part("modulare")["names"], slot)


func test_boss_scene_effects_background_and_icons():
	var boss := CombatArt.phase("boss")
	for key in boss["effetti"]:
		var e: Dictionary = boss["effetti"][key]
		assert_eq(PixelArt.texture(e["image"]).get_size(), PixelArt.vec(e["size"]) * Vector2(float(e["frames"]), 1), key)
	for key in boss["sfondo"]:
		assert_eq(PixelArt.texture(boss["sfondo"][key]).get_size(), BossStage.BACK_SIZE, key)
	for id in DuelConsole.ICONS.values() + BossDuel.INTENTS + ["energia", "ignoto", "maglio_perforante", "attacco_combinato",
			"scudo_energetico", "manovra_evasiva", "colpo_finale", "aggancio_magnetico", "salto_temporale", "arma_a_chiamata"]:
		assert_not_null(CombatLook.icon(id), "Icon for %s" % id)


func test_at_home_species_follow_the_biome_and_the_thesis():
	GameState.start_new_game("Test", GameData.EnergyType.FOTONICA, GameData.BaseType.SOTTOMARINO,
		GameData.RobotArchetype.TITANO_SOLITARIO, false)
	var crab := { "family": "corazzati", "name": "Corazzati", "ability": "" }
	assert_eq(EnemyManager.species(crab)[0], "karapax")
	assert_eq(EnemyManager.title(crab), "Corazzati", "Which one depends on where it attacks")
	assert_eq(EnemyManager.title(crab, GameState.home_region), "Karapax (Corazzati)")
	GameState.base_type = GameData.BaseType.FORTEZZA_ITINERANTE
	assert_eq(EnemyManager.species(crab)[0], "scorpiakon", "Another base, another monster")
	assert_eq(EnemyManager.species({ "family": "vampiri", "name": "Vampiri d'Ombra", "ability": "vampiri" })[0], "vampiri")
	assert_eq(EnemyManager.title({ "family": "", "name": "Nemici", "ability": "" }), "Nemici")
	var seen := {}
	for biome in EnemyData.SPECIES:
		for family in EnemyData.SPECIES[biome]:
			seen[EnemyData.SPECIES[biome][family][0]] = true
	assert_eq(seen.size(), 30, "Thirty different monsters")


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
