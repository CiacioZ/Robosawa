# sortie_snapshot_body.gd - Corpo di sortie_snapshot.gd: prepara uno scontro dell'Atto II,
# fa scorrere la Sortita (o l'Aggancio con fase=aggancio) e salva lo schermo in PNG.
# archetipo=TITANO_SOLITARIO|SQUADRA_COMBINATA|MODULARE_MAGNETICO
extends Node


func _ready() -> void:
	var opts := {}
	for arg in OS.get_cmdline_user_args():
		var parts := arg.split("=", true, 1)
		if parts.size() == 2:
			opts[parts[0]] = parts[1]
	var wide: PackedStringArray = opts.get("finestra", "1280x720").split("x")
	get_window().size = Vector2i(int(wide[0]), int(wide[1]))
	var archetype: int = GameData.RobotArchetype[opts.get("archetipo", "SQUADRA_COMBINATA")]
	GameState.start_new_game("Foto", GameData.EnergyType.FOTONICA, GameData.BaseType.GEOFRONT, archetype, false)
	if opts.has("piloti"):
		GameState.robot.pilot_slots = int(opts["piloti"])
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	GameState.combat_count = int(opts.get("scontri", "20"))
	var bm := BaseManager.new()
	add_child(bm)
	bm.build_room(RoomData.RoomType.HANGAR, Vector2i.ZERO)
	for i in 2:
		bm.build_room(RoomData.RoomType.ALLOGGI, Vector2i.ZERO)
	var sm := StaffManager.new()
	add_child(sm)
	for i in GameState.robot.get_required_pilots():
		sm.assign_to_robot(sm.recruit("PILOTA"))
	for i in GameState.robot.get_required_support():
		sm.assign_to_room(sm.recruit("TECNICO_HANGAR"), GameState.base_graph.nodes.keys()[0])
	var cm := CombatManager.new()
	add_child(cm)
	if opts.has("rapido"):
		cm.plan = FightPlan.new()
		cm.plan.quick = true
	cm.start_combat()
	_enemy(cm, opts)
	if opts.get("fase", "sortita") == "aggancio":
		await _docking(cm, opts)
		return
	if opts.get("fase", "sortita") == "boss":
		await _boss(cm, opts)
		return
	var view: Control = load("res://scenes/combat/combat_phase_shooter.tscn").instantiate()
	add_child(view)
	view.set_process(false)
	view.set_combat_manager(cm)
	if not opts.has("istruzioni") and view.briefing.is_open():
		view.briefing.start()
	cm.sortie_auto = true
	for i in int(float(opts.get("secondi", "6")) * 10):
		var res := cm.sortie_step(0.1)
		if res.has("dealt"):
			view._log_volley(res)
	cm.sortie_auto = false
	cm.barrage_cooldown = 0.0
	view.arena.stage._clock = 20.0
	view.arena.stage._reset()
	for i in 2:
		await get_tree().process_frame
	var target := cm.best_barrage_target()
	if opts.has("mouse"):
		view.arena._mouse = target * view.arena.size + Vector2(30, 10)
	if opts.has("scudi"):
		cm.toggle_shield(0)
		cm.toggle_shield(2)
	if opts.has("crollo"):
		cm.navicelle[1]["breakdown"] = TraumaManager.Breakdown.BERSERK
		cm.navicelle[2]["breakdown"] = TraumaManager.Breakdown.CATATONIA
	if opts.has("sbarramento"):
		view._on_barrage_requested(target)
	if opts.has("fine"):
		for e in cm.enemies:
			e["hp"] = mini(e["hp"], 1)
		cm.barrage_cooldown = 0.0
		for e in cm.enemies:
			if e["hp"] > 0 and cm.enemy_pos(e).distance_to(target) > CombatManager.BARRAGE_RADIUS:
				e["hp"] = 0
		view._on_barrage_requested(target)
	view._refresh()
	# istante=: secondi di gioco vero prima della foto (colpi in volo, esplosioni)
	view.set_process(true)
	await get_tree().create_timer(float(opts.get("istante", "0.05"))).timeout
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png(opts.get("out", "user://sortita.png"))
	print("Salvato: ", opts.get("out", "user://sortita.png"))
	get_tree().quit()


func _docking(cm: CombatManager, opts: Dictionary) -> void:
	cm.docking_enabled = true
	for e in cm.enemies:
		e["hp"] = 0
	cm.enemies[0]["hp"] = 1
	cm.fire_barrage(cm.enemy_pos(cm.enemies[0]))
	var view: Control = load("res://scenes/combat/combat_phase_docking.tscn").instantiate()
	add_child(view)
	view.set_process(false)
	await get_tree().process_frame
	view.set_combat_manager(cm)
	if not opts.has("istruzioni") and view.briefing.is_open():
		view.briefing.start()
	view.set_process(true)
	await get_tree().create_timer(0.1).timeout
	# secondi=: quanto si gioca (bene) prima della foto; fine=1: fino in fondo; istante=: poi si aspetta
	var g: RefCounted = view.game
	var t := 0.0
	while not g.finished and (opts.has("fine") or t < float(opts.get("secondi", "4"))):
		play_docking(view)
		await get_tree().process_frame
		t += get_process_delta_time()
	if opts.has("fuori") and g is SyncGame:      # due navicelle fuori dal loro anello
		g.values[0] = -0.62
		g.values[g.values.size() - 1] = 0.7
	if opts.has("mouse"):
		view.arena.mouse = Vector2(0.42, 0.18)
	await get_tree().create_timer(float(opts.get("istante", "0.05"))).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(opts.get("out", "user://aggancio.png"))
	print("Salvato: ", opts.get("out", "user://aggancio.png"))
	get_tree().quit()


## Una mossa sensata nel minigioco in corso, come farebbe un buon giocatore.
static func play_docking(view: Control) -> void:
	var g: RefCounted = view.game
	if g is DockingGame:
		g.pilder.x = move_toward(g.pilder.x, g.port_x(), 0.004)
		if g.pilder.y > 0.93:
			g.dock()
	elif g is SyncGame:
		for i in g.values.size():
			if absf(g.values[i]) > 0.24 and g.velocities[i] * g.values[i] > -0.05:
				g.push(i)
	elif g is BuildUpGame and g.projectile.is_empty() and g._wait > 0.7:
		var best := Vector2(0.8, 0.7)
		var closest := 9.0
		for a in range(20, 88, 3):
			for power in range(4, 21):
				var pos := BuildUpGame.LAUNCHER
				var vel := BuildUpGame.launch_velocity(deg_to_rad(a), power / 20.0)
				var dt := 0.03
				for k in 60:
					vel += Vector2(0, BuildUpGame.GRAVITY) * dt
					pos += vel * dt
					var robot := Vector2(0.62 + 0.25 * sin((g.time + k * dt) * BuildUpGame.ROBOT_SPEED + g._phase), BuildUpGame.ROBOT_Y)
					if pos.distance_to(robot) < closest:
						closest = pos.distance_to(robot)
						best = Vector2(deg_to_rad(a), power / 20.0)
		view.arena.mouse = BuildUpGame.LAUNCHER + Vector2(cos(best.x), -sin(best.x)) * best.y * 0.9
		if g._wait > 1.0:
			g.launch(best.x, best.y)


## fase=boss stadio=decidi|calibra|esito|sicure|anelli: lo scontro col Boss a metà, fermo nello stadio scelto.
func _boss(cm: CombatManager, opts: Dictionary) -> void:
	for e in cm.enemies:
		e["hp"] = 0
	cm.enemies[0]["hp"] = 1
	cm.fire_barrage(cm.enemy_pos(cm.enemies[0]))
	var stadio: String = opts.get("stadio", "decidi")
	cm.boss["hp"] = int(cm.boss["max_hp"] * (0.2 if stadio in ["sicure", "anelli"] else 0.62))
	GameState.robot.hp = int(GameState.robot.max_hp * 0.7)
	var view: Control = load("res://scenes/combat/combat_phase_robot.tscn").instantiate()
	add_child(view)
	view.set_process(false)
	await get_tree().process_frame
	view.set_combat_manager(cm)
	if not opts.has("istruzioni") and view.briefing.is_open():
		view.briefing.start()
	var d: BossDuel = view.duel
	if opts.has("crisi"):
		d.crisis = ConsoleCrisis.new()
		d.crisis.setup(ConsoleCrisis.Kind[opts["crisi"]], cm.lead_pilot(), RandomNumberGenerator.new())
	d.crisis_at = -1 if not opts.has("crisi") else d.crisis_at
	if opts.has("intento"):
		d.intent = opts["intento"]
	if opts.has("difesa"):
		d.stance = opts["difesa"]
	if opts.has("mossa"):
		d.command = opts["mossa"]
	if stadio != "decidi":
		d.confirm()
	if stadio == "esito":
		d.needle = d.zone_center
		d.calibrate()
		d.step(float(opts.get("istante", "0.6")))
	if stadio == "sicure":
		d.finisher_key(d.finisher.code[0])
		d.step(0.5)
	elif stadio == "anelli":
		for key in d.finisher.code:
			d.finisher_key(key)
		d.step(0.55)
		d.step(0.7)
	elif stadio == "calibra":
		d.step(0.4)
	view._refresh()
	for i in 24:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(opts.get("out", "user://boss.png"))
	print("Salvato: ", opts.get("out", "user://boss.png"))
	get_tree().quit()


## nemico=<specie> livrea=0-2: che Boss arriva (e quindi la sua scorta nella Sortita).
func _enemy(cm: CombatManager, opts: Dictionary) -> void:
	if not opts.has("nemico"):
		return
	var id: String = opts["nemico"]
	cm.encounter["species"] = [id, id.capitalize()]
	cm.encounter["coat"] = int(opts.get("livrea", "0"))
	cm.encounter["family"] = ""
	cm.encounter["ability"] = ""
	for biome in EnemyData.SPECIES:
		for family in EnemyData.SPECIES[biome]:
			if EnemyData.SPECIES[biome][family][0] == id:
				cm.encounter["species"] = EnemyData.SPECIES[biome][family]
				cm.encounter["family"] = family
				cm.encounter["name"] = EnemyData.FAMILIES[family].get("name", family.capitalize())
	for ability in EnemyData.NEMESIS_SPECIES:
		if EnemyData.NEMESIS_SPECIES[ability][0] == id:
			cm.encounter["species"] = EnemyData.NEMESIS_SPECIES[ability]
			cm.encounter["ability"] = ability
			cm.encounter["name"] = EnemyData.NEMESIS_SPECIES[ability][1]
