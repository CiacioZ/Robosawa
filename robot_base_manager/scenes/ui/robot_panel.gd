# robot_panel.gd - Pannello robot con statistiche, piloti e potenziamento
# Req 8.5
extends PanelContainer

@onready var stats_label := $VBox/StatsLabel
@onready var pilots_label := $VBox/PilotsLabel
signal upgrade_requested(stat_name: String)
signal launch_requested
## Atto III: affidare una città al Robot nero
signal ally_requested
signal support_pilot_chosen(staff: StaffData)

@onready var upgrade_container := $VBox/UpgradeContainer
@onready var launch_button := $VBox/LaunchButton
## Il Robot nell'Hangar e i volti dell'equipaggio
@onready var picture := $VBox/Picture
@onready var pilot_faces := $VBox/Picture/Pilots
@onready var hp_bar := $VBox/HpBar
var _robot_view: Control
var _shown_archetype := -1
## Per mostrare chi ripara il Robot (lo imposta la vista della base)
var resource_manager: ResourceManager:
	set(value):
		resource_manager = value
		support_box.resource_manager = value
var support_box := SupportBox.new()
var arms_box := ArmsBox.new()
## I ricambi del Magazzino, quando il Robot è rotto e ce n'è
var part_button := Button.new()
var ally_button := Button.new()
## La diretta TV dello scontro che sta per cominciare, se c'è la Sala trasmissioni (LiveShow)
var live_box := VBoxContainer.new()
var live_check := CheckBox.new()
var live_note := Label.new()


func _ready() -> void:
	launch_button.pressed.connect(func(): launch_requested.emit())
	ally_button.name = "AllyButton"
	ally_button.pressed.connect(func(): ally_requested.emit())
	$VBox.add_child(ally_button)
	$VBox.move_child(ally_button, launch_button.get_index() + 1)
	_build_live_box()
	support_box.pilot_chosen.connect(func(s): support_pilot_chosen.emit(s))
	part_button.name = "PartButton"
	part_button.pressed.connect(_on_fit_part)
	$VBox.add_child(part_button)
	$VBox.move_child(part_button, stats_label.get_index() + 1)
	$VBox.add_child(arms_box)
	$VBox.move_child(arms_box, upgrade_container.get_index())      # subito sotto il rapporto sul nemico
	arms_box.swapped.connect(_refresh)
	$VBox.add_child(support_box)
	$VBox.move_child(support_box, launch_button.get_index())
	GameState.staff_changed.connect(_refresh)
	GameState.resources_changed.connect(_refresh)
	# Lo Scramble Time dipende da stanze, corridoi e blackout
	GameState.room_changed.connect(_refresh)
	pilots_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_refresh()


func _refresh() -> void:
	var robot: RobotData = GameState.robot
	picture.visible = robot != null
	hp_bar.visible = robot != null
	_place_buttons(WorldManager.is_alarm() or StoryManager.can_launch_final())
	_refresh_live()
	launch_button.text = "☄ L'ASSALTO FINALE" if StoryManager.can_launch_final() and (not WorldManager.is_alarm() or FinalAssault.is_ours()) else "🚀 LANCIA IL ROBOT"
	ally_button.visible = StoryManager.ally_can_go()
	ally_button.text = StoryManager.tell("🤖 Manda {robot_nero}")
	ally_button.tooltip_text = StoryManager.tell("Difende lui una delle città attaccate. {cognome} si fida di più ogni volta che gliene affidi una.")
	var scramble := ScrambleTime.compute()
	support_box.refresh(scramble)
	arms_box.refresh()
	_refresh_parts(robot)
	if robot == null:
		stats_label.text = "Nessun Robot assemblato"
		pilots_label.text = ""
		return
	_refresh_picture(robot)

	var arch_name: String = GameData.ARCHETYPE_NAMES.get(robot.archetype, "Sconosciuto")
	stats_label.text = "%s\nAttacco %d · Difesa %d · Velocità %d\n❤ HP %d/%d\nRifornimento al lancio: %d⚡%s" % [
		arch_name, robot.attacco, robot.difesa, robot.velocita, robot.hp, robot.max_hp,
		CombatManager.refuel_cost(), "" if GameState.resources["energia"] >= CombatManager.refuel_cost() else " — NON BASTA, partirà a secco"
	]

	stats_label.text += _repair_text(robot)

	# Piloti assegnati
	var names: Array[String] = []
	for pilot_id in robot.assigned_pilots:
		for s in GameState.staff:
			if s.id == pilot_id:
				names.append(s.short_name())
	pilots_label.text = "Piloti (%d/%d): %s" % [
		robot.assigned_pilots.size(), robot.get_required_pilots(),
		", ".join(names) if not names.is_empty() else "nessuno"
	]
	_refresh_scramble(scramble)
	# Allarme della mappa del mondo: dove si combatte
	if WorldManager.is_active():
		if WorldManager.is_alarm():
			# Senza Radar si sa solo che bestie ci sono da quelle parti: il resto lo dice il rapporto qui sotto
			var blind := EnemyManager.radar_level() < EnemyManager.RADAR_FAMILY
			var targets := WorldManager.our_targets().map(func(t): return WorldManager.region_name(t) + (" (%s)" % EnemyManager.who_comes(t) if blind else ""))
			pilots_label.text += "\n⚠ Bersaglio: %s" % " o ".join(targets)
		elif not StoryManager.can_launch_final():
			pilots_label.text += "\nNessun attacco: il Robot parte all'allarme"
	# Rapporto d'intelligence sul prossimo nemico (GDD §6.1): sta in alto, è la prima cosa da sapere
	var report := EnemyManager.intelligence_report()
	if report != "":
		pilots_label.text += "\n" + report
		pilots_label.tooltip_text += ("\n\n" if pilots_label.tooltip_text != "" else "") + EnemyManager.intelligence_details()
	# Trama (GDD §6.4): Rivale nell'Atto II, conto alla rovescia nell'Atto III
	match StoryManager.act():
		2:
			if GameState.story["rival"] == "active":
				pilots_label.text += "\nGloria di %s: %d/100%s" % [StoryManager.rival_surname(), GameState.story["glory"],
					" — duello al prossimo allarme" if GameState.story["duel_pending"] else ""]
		3:
			pilots_label.text += "\n☄ %s\n☄ %s" % [ProjectText.gate(), ProjectText.summary()]
			if StoryManager.has_ally():
				pilots_label.text += "\n🤖 %s %s. %s" % [StoryManager.black_robot(), "combatte con te: +%d%% di danno" % roundi((StoryData.ALLY_DAMAGE - 1.0) * 100) \
					if StoryManager.ally_beside_us() else "difende %s" % WorldManager.region_name(GameState.attack["ally"]), StoryManager.risk_text()]
	# Affinità dell'equipaggio (GDD §4.2): conta per le mosse combinate
	if robot.assigned_pilots.size() >= 2:
		var crew := GameState.staff.filter(func(s): return s.id in robot.assigned_pilots)
		pilots_label.text += "\nAffinità equipaggio: %d" % int(RelationsManager.group_affinity(crew))

	# Aggiorna bottoni potenziamento
	_refresh_upgrades(robot)


## Con l'allarme il pannello si apre da solo, e i pulsanti per partire salgono in cima: nell'Atto III
## i testi sono tanti, e in fondo non si vedevano.
func _place_buttons(urgent: bool) -> void:
	var box: VBoxContainer = $VBox
	if urgent == (launch_button.get_index() < stats_label.get_index()):
		return
	var mine: Array[Control] = [launch_button, live_box, ally_button]
	for control in mine:
		box.move_child(control, box.get_child_count() - 1)
	if urgent:
		mine.reverse()
		for control in mine:
			box.move_child(control, hp_bar.get_index() + 1)


func _build_live_box() -> void:
	live_box.name = "LiveBox"
	live_box.add_theme_constant_override("separation", 0)
	live_check.name = "LiveCheck"
	live_check.text = "📡 Manda in diretta TV lo scontro"
	live_check.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	live_check.toggled.connect(func(on: bool):
		LiveShow.choose(on)
		Audio.play("in_onda" if on else "seleziona")
		_refresh_live())
	live_box.add_child(live_check)
	live_note.theme_type_variation = RobosawaTheme.MUTED_LABEL
	live_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	live_note.custom_minimum_size.x = 60
	live_box.add_child(live_note)
	$VBox.add_child(live_box)
	$VBox.move_child(live_box, launch_button.get_index() + 1)


## Si decide a ogni allarme; quando non si può, qui c'è scritto perché.
func _refresh_live() -> void:
	live_box.visible = WorldManager.is_alarm() and LiveShow.room() != null and not GameState.attack.get("final", false)
	if not live_box.visible:
		return
	var why := LiveShow.error()
	live_check.disabled = why != ""
	live_check.set_pressed_no_signal(LiveShow.is_chosen())
	var robot: RobotData = GameState.robot
	live_note.text = why + "." if why != "" else LiveShow.stakes() + (" ⚠ Il Robot è al %d%%." % int(robot.integrity() * 100) if robot != null and robot.integrity() < 0.6 else "")
	live_note.tooltip_text = "Lo scontro si gioca per intero, con la barra degli Ascolti. Il mostro dopo arriverà preparato contro l'arma che usi di più"


## Il Robot (spento se è malridotto), i volti dei Piloti e la barra degli HP.
func _refresh_picture(robot: RobotData) -> void:
	if _robot_view == null or _shown_archetype != robot.archetype:
		if _robot_view != null:
			_robot_view.get_parent().queue_free()
		_robot_view = UiBits.robot_view(robot.archetype)
		_shown_archetype = robot.archetype
		var frame := UiBits.framed(_robot_view)
		picture.add_child(frame)
		picture.move_child(frame, 0)
	_robot_view.modulate = Color(0.75, 0.65, 0.65) if robot.integrity() < 0.5 else Color.WHITE
	UiBits.clear(pilot_faces)
	for s in GameState.staff:
		if s.id in robot.assigned_pilots:
			pilot_faces.add_child(UiBits.named_portrait(s))
	hp_bar.max_value = robot.max_hp
	hp_bar.value = robot.hp
	hp_bar.add_theme_stylebox_override("fill", RobosawaTheme.bar_fill(UiPalette.GOOD if robot.integrity() >= 0.66 else \
		(UiPalette.WARNING if robot.integrity() >= 0.33 else UiPalette.DANGER)))


## Un ricambio per volta, dall'elemento più malridotto.
func _on_fit_part() -> void:
	if SpareParts.fit_robot(1) > 0:
		Audio.play("costruisci")
		GameState.resources_changed.emit()


func _refresh_parts(robot: RobotData) -> void:
	part_button.visible = robot != null and robot.is_damaged() and SpareParts.stock() > 0 and not (resource_manager != null and resource_manager.robot_away)
	if not part_button.visible:
		return
	part_button.disabled = SpareParts.is_shut() or SpareParts.needed(robot) == 0
	part_button.text = "📦 Monta un ricambio: +%d HP (%d)" % [mini(SpareParts.part_hp(robot), robot.max_hp - robot.hp), SpareParts.stock()]
	part_button.tooltip_text = SpareParts.why_shut() if SpareParts.is_shut() else "Manca così poco che ci pensa l'Officina" if part_button.disabled \
		else "Dal Magazzino, all'istante e senza spendere altro. In Magazzino %s" % SpareParts.describe()


## Danni del Robot e riparazione in corso (GDD §3.3).
func _repair_text(robot: RobotData) -> String:
	if not robot.is_damaged():
		return ""
	var text := "\n🔧 Danneggiato (%d%%): " % int(robot.integrity() * 100)
	if resource_manager == null:
		return text + "si ripara in Officina"
	if resource_manager.robot_away:
		return text + "in combattimento"
	var idle := ProjectText.workshop_problem(resource_manager)
	if idle == "" and resource_manager.blocks_first():
		return text + "aspetta, l'Officina fa prima i blocchi per il Cantiere"
	var jobs := resource_manager.repair_jobs()
	var rate := 0.0
	for job: Dictionary in jobs:
		rate += job["rate"]
	if idle != "":
		text += idle
	elif GameState.resources["leghe"] < ResourceManager.REPAIR_METAL_PER_HP:
		return text + "mancano le Leghe per ripararlo"
	elif rate <= 0.0:
		text += "in Officina a quest'ora non c'è nessuno di turno"
	else:
		text += "+%d HP al minuto, gliene mancano %d (%d⚙️)" % [roundi(rate * 60.0 / ResourceManager.BASE_PRODUCTION_INTERVAL),
			robot.max_hp - robot.hp, ceili((robot.max_hp - robot.hp) * ResourceManager.REPAIR_METAL_PER_HP)]
	var ready := resource_manager.repaired_by_next_attack()
	if ready < 1.0 and not WorldManager.is_alarm():
		text += "\n⚠ Al prossimo attacco sarà circa al %d%%" % int(ready * 100)
	# Un elemento per volta: chi ci sta lavorando, e quelli che aspettano
	for part: Dictionary in robot.damaged_elements():
		var on_it := jobs.filter(func(j): return j["element"]["name"] == part["name"])
		text += "\n   %s %d%% — %s" % [part["name"], 100 * part["hp"] / part["max_hp"], "in attesa" if on_it.is_empty() \
			else "ci lavora %s" % on_it[0]["staff"].name if on_it[0]["staff"] != null else "in riparazione"]
	return text


## Scramble Time dell'equipaggio, con il dettaglio per Pilota nel tooltip.
func _refresh_scramble(scramble: Dictionary) -> void:
	if scramble["pilots"].is_empty():
		pilots_label.tooltip_text = ""
		return
	pilots_label.text += "\nScramble: %s" % (ScrambleTime.describe(scramble["seconds"]) \
		if scramble["pilots"].any(func(p): return p["grounded"] == "") else "🔴 nessuno può partire")
	for p: Dictionary in scramble["pilots"]:
		if p["grounded"] != "":
			pilots_label.text += "\n⚠ %s resta a terra: %s" % [p["name"], p["grounded"]]
		elif p["late"] > 0.0:
			pilots_label.text += "\n⚠ %s arriva %d s dopo: il suo pozzo è rovinato" % [p["name"], int(p["late"])]
	if scramble["robot_late"] > 0.0:
		pilots_label.text += "\n⚠ Il pozzo del Titano è rovinato: +%d s" % int(scramble["robot_late"])
	if scramble["arms"] > 0.0:
		pilots_label.text += "\n⚠ Armi cambiate dopo l'allarme: +%d s" % int(scramble["arms"])
	var lines: Array[String] = ["Tempo per salire a bordo e uscire dal pozzo (conta il più lento):"]
	for p in scramble["pilots"]:
		if p["grounded"] != "":
			continue
		var from: String = "nessuna stanza"
		if GameState.base_graph.nodes.has(p["from"]):
			from = RoomData.RoomType.keys()[GameState.base_graph.nodes[p["from"]].type].capitalize()
		var t: String = "irraggiungibile" if p["seconds"] == ScrambleTime.UNREACHABLE else "%d s" % int(p["seconds"])
		lines.append("%s: da %s, %s" % [p["name"], from, t])
	lines.append("Verde < %d s: iniziativa · Gialla: il nemico colpisce la base · Rossa > %d s: Robot freddo" % [
		int(ScrambleTime.GREEN_LIMIT), int(ScrambleTime.YELLOW_LIMIT)])
	pilots_label.tooltip_text = "\n".join(lines)


func _refresh_upgrades(robot: RobotData) -> void:
	for child in upgrade_container.get_children():
		child.queue_free()

	for stat_name in ["attacco", "difesa", "velocita"]:
		var current_val: int = robot.get(stat_name)
		var metal_cost := robot.get_upgrade_metal_cost(current_val)
		var funds_cost := robot.get_upgrade_funds_cost(current_val)
		var research_cost := robot.get_upgrade_research_cost(current_val)

		var btn := Button.new()
		btn.text = "⬆ %s (%d⚙️ %d💰 %d💾)" % ["Velocità" if stat_name == "velocita" else stat_name.capitalize(),
			metal_cost, funds_cost, research_cost]
		btn.disabled = not BaseManager.can_pay(metal_cost, funds_cost, research_cost)
		btn.pressed.connect(func(): upgrade_requested.emit(stat_name))
		upgrade_container.add_child(btn)
