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
	get_window().size = Vector2i(1280, 720)
	var archetype: int = GameData.RobotArchetype[opts.get("archetipo", "SQUADRA_COMBINATA")]
	GameState.start_new_game("Foto", GameData.EnergyType.FOTONICA, GameData.BaseType.GEOFRONT, archetype, false)
	GameState.resources = { "energia": 1000, "leghe": 1000, "fondi": 1000, "dati": 1000 }
	GameState.combat_count = 20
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
	var target := cm.best_barrage_target()
	view._on_barrage_requested(target)
	view.arena._mouse = target * view.arena.size + Vector2(30, 10)
	view._refresh()
	for i in 4:
		await get_tree().process_frame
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
	var g: RefCounted = view.game
	for i in 30:
		if g is DockingGame:
			g.steer(signi(int(sign(g.port_x() - g.pilder.x))))
		elif g is SyncGame and i % 6 == 0:
			g.push(i / 6 % g.values.size())
		g.step(0.1)
	if g is BuildUpGame:
		var aim := DockingArena.aim_from(g.robot_pos() + Vector2(0, -0.1))
		g.launch(aim.x, aim.y)
		for i in 4:
			g.step(0.1)
		view.arena.mouse = Vector2(0.55, 0.25)
	view._refresh()
	for i in 4:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(opts.get("out", "user://aggancio.png"))
	print("Salvato: ", opts.get("out", "user://aggancio.png"))
	get_tree().quit()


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
	if stadio != "decidi":
		d.confirm()
	if stadio == "esito":
		d.needle = d.zone_center
		d.calibrate()
		d.step(0.35)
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
	for i in 4:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(opts.get("out", "user://boss.png"))
	print("Salvato: ", opts.get("out", "user://boss.png"))
	get_tree().quit()
