# combat_phase_robot.gd - Scontro col Boss in tempo reale dalla console (GDD §5.2)
# Il Pilota di testa chiama la mossa (BossDuel); dalla console il giocatore può ordinarne
# un'altra, la calibra fermando l'ago nella zona verde (Spazio o clic) e risponde agli
# allarmi del Boss con Scudo (S) o Evasione (E). Pausa con P. Con il Pilota automatico
# calibrazione e difesa danno il risultato medio. Il pannello Crisi mostra guasti e
# imprevisti della Tesi con i loro comandi (R raffredda, V sfiata, F polarità).
# Req 5.10, 5.12, 5.13, 5.14, 5.15, 5.16
extends Control

const ROBOT_COMMANDS := ["maglio_perforante", "scudo_energetico", "attacco_combinato", "manovra_evasiva", "colpo_finale"]

var combat_manager: CombatManager
var duel: BossDuel
var paused := false
var _rng := RandomNumberGenerator.new()
var _shown_result := {}

@onready var robot_stats_label: Label = %RobotStatsLabel
@onready var boss_label: Label = %BossLabel
@onready var boss_bar: ProgressBar = %BossBar
@onready var robot_bar: ProgressBar = %RobotBar
@onready var call_label: Label = %CallLabel
@onready var duel_panel: BossDuelPanel = %DuelPanel
@onready var defense_box: HBoxContainer = %DefenseBox
@onready var commands_container: HBoxContainer = %CommandsContainer
@onready var log_label: Label = %LogLabel
@onready var pause_button: Button = %PauseButton
@onready var auto_check: CheckButton = %AutoCheck
@onready var crisis_box: PanelContainer = %CrisisBox
@onready var crisis_label: Label = %CrisisLabel
@onready var crisis_controls: HBoxContainer = %CrisisControls
@onready var crisis_bar: ProgressBar = %CrisisBar
var _crisis_shown: ConsoleCrisis
var _crisis_state := ""
## Istruzioni prima dello scontro e del primo Colpo Finale: finché sono aperte il duello è fermo
var briefing: PhaseBriefing
var _finisher_briefed := false


func _ready() -> void:
	_rng.randomize()
	_build_command_buttons()
	pause_button.pressed.connect(_toggle_pause)
	auto_check.toggled.connect(func(on): if duel != null: duel.auto = on)
	duel_panel.clicked.connect(_calibrate)
	_color_bar(boss_bar, Color(0.9, 0.3, 0.3))
	_color_bar(robot_bar, Color(0.35, 0.7, 1.0))
	%ShieldButton.pressed.connect(_defend.bind("scudo"))
	%EvadeButton.pressed.connect(_defend.bind("evasione"))


func set_combat_manager(cm: CombatManager) -> void:
	combat_manager = cm
	duel = BossDuel.new()
	duel.auto = cm.sortie_auto
	duel.setup(cm, _rng)
	duel_panel.duel = duel
	auto_check.button_pressed = duel.auto
	_refresh()
	pause_button.get_parent().add_child(PhaseBriefing.make_help_button(func(): briefing.show_phase(
		CombatBriefings.FINISHER if duel.stage == BossDuel.Stage.FINISHER else CombatBriefings.BOSS, combat_manager, true)))
	briefing = PhaseBriefing.create(self)
	briefing.show_phase(CombatBriefings.BOSS, cm)


func _briefing_open() -> bool:
	return briefing != null and briefing.is_open()


func _process(delta: float) -> void:
	if duel == null or paused or _briefing_open() or duel.stage == BossDuel.Stage.OVER:
		return
	duel.step(delta)
	# Il primo Colpo Finale dello scontro: prima le istruzioni (sicure e anelli)
	if duel.stage == BossDuel.Stage.FINISHER and not _finisher_briefed:
		_finisher_briefed = true
		if briefing != null and briefing.show_phase(CombatBriefings.FINISHER, combat_manager):
			duel.stage_time = 0.0
	if combat_manager.current_phase == CombatManager.CombatPhase.ROBOT:
		_refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	if duel == null or event.echo or _briefing_open():
		return
	# Raffreddamento del reattore: finché il tasto R resta premuto
	if event.keycode == KEY_R and duel.crisis_active():
		duel.crisis.set_cooling(event.pressed)
		get_viewport().set_input_as_handled()
		return
	if not event.pressed:
		return
	# Finisher: sicure (J K L U I O) e anelli (Spazio, 1-5, T)
	if duel.stage == BossDuel.Stage.FINISHER:
		var key := OS.get_keycode_string(event.keycode).to_upper()
		if event.keycode == KEY_SPACE:
			key = "SPAZIO"
		duel.finisher_key(key)
		_refresh()
		get_viewport().set_input_as_handled()
		return
	match event.keycode:
		KEY_V:
			if duel.crisis_active():
				duel.crisis.vent()
		KEY_F:
			if duel.crisis_active():
				duel.crisis.flip_polarity()
		KEY_SPACE:
			_calibrate()
		KEY_S:
			_defend("scudo")
		KEY_E:
			_defend("evasione")
		KEY_P:
			_toggle_pause()
		_:
			return
	get_viewport().set_input_as_handled()


func _color_bar(bar: ProgressBar, color: Color) -> void:
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	bar.add_theme_stylebox_override("fill", fill)


func _toggle_pause() -> void:
	paused = not paused
	pause_button.text = "▶ Riprendi" if paused else "⏸ Pausa (P)"


func _calibrate() -> void:
	if duel != null and not paused and not _briefing_open():
		if duel.stage == BossDuel.Stage.FINISHER:
			duel.finisher_key("SPAZIO")
		else:
			duel.calibrate()
		_refresh()


func _defend(answer: String) -> void:
	if duel != null and not paused and not _briefing_open():
		duel.defend(answer)
		_refresh()


func _refresh() -> void:
	if combat_manager == null or GameState.robot == null:
		return
	var robot: RobotData = GameState.robot
	var stats := combat_manager.get_reduced_robot_stats()
	robot_stats_label.text = "Robot — HP %d/%d · ATK %d · DEF %d · VEL %d" % [robot.hp, robot.max_hp,
		stats.get("attacco", 0), stats.get("difesa", 0), stats.get("velocita", 0)]
	if combat_manager.docking_text() != "":
		robot_stats_label.text += "  ·  " + combat_manager.docking_text()
	robot_bar.max_value = maxi(robot.max_hp, 1)
	robot_bar.value = robot.hp
	var boss: Dictionary = combat_manager.boss
	if not boss.is_empty():
		boss_label.text = "Boss %s Lv%d — HP %d/%d · ATK %d · DEF %d" % [combat_manager.encounter.get("name", ""),
			boss.get("level", 1), boss.get("hp", 0), boss.get("max_hp", 0), boss.get("attack", 0), boss.get("defense", 0)]
		boss_bar.max_value = maxi(boss.get("max_hp", 1), 1)
		boss_bar.value = boss.get("hp", 0)
	if duel == null:
		return
	call_label.text = _call_text()
	_refresh_crisis()
	defense_box.visible = duel.stage == BossDuel.Stage.DEFEND and not duel.guard_done
	if duel.last_result != _shown_result and not duel.last_result.is_empty():
		_shown_result = duel.last_result
		log_label.text = _describe(duel.last_result)
	elif duel.message != "" and duel.stage != BossDuel.Stage.AFTER:
		log_label.text = duel.message
	duel_panel.queue_redraw()


## Chi chiama la mossa: il Pilota (col carattere, se scoperto) o il giocatore con un ordine.
func _call_text() -> String:
	var move: String = BossDuel.NAMES.get(duel.command, duel.command)
	if duel.ordered:
		return "📡 Ordine: «%s!»" % move
	var pilot := combat_manager.lead_pilot()
	if pilot == null:
		return move
	var character := ""
	if pilot.primary_trait_discovered:
		character = " (%s)" % StaffData.Trait.keys()[pilot.primary_trait].capitalize()
	return "%s%s: «%s!»" % [pilot.name, character, move]


func _build_command_buttons() -> void:
	for child in commands_container.get_children():
		child.queue_free()
	var commands: Array = ROBOT_COMMANDS.duplicate()
	if MagneticManager.is_active():
		commands.insert(commands.size() - 1, "aggancio_magnetico")
	if QuantumManager.is_active():
		commands.insert(commands.size() - 1, "salto_temporale")
	if ResearchManager.has("arma_chiamata"):
		commands.insert(commands.size() - 1, "arma_a_chiamata")
	for cmd in commands:
		var btn := Button.new()
		btn.text = BossDuel.NAMES.get(cmd, cmd)
		if CombatManager.COMMAND_ENERGY.has(cmd):
			btn.text += " (%d⚡)" % CombatManager.COMMAND_ENERGY[cmd]
		btn.tooltip_text = "Ordina al Pilota questa mossa (se non ha ancora attaccato vale subito, altrimenti al prossimo scambio)"
		btn.pressed.connect(_on_command_pressed.bind(cmd))
		commands_container.add_child(btn)


func _on_command_pressed(command: String) -> void:
	if duel == null:
		return
	duel.order(command)
	_refresh()


## Testo dell'esito di uno scambio.
func _describe(result: Dictionary) -> String:
	var command: String = result.get("command", "")
	match result.get("outcome", ""):
		"finisher_locked":
			return "Colpo Finale disponibile solo con il Boss sotto il %d%% HP" % int(CombatManager.FINISHER_THRESHOLD * 100)
		"no_energy":
			return "Energia insufficiente: %s richiede %d⚡" % [BossDuel.NAMES.get(command, command), CombatManager.COMMAND_ENERGY.get(command, 0)]
		"grapple_unavailable":
			return "Aggancio magnetico già usato in questo scontro"
		"weapon_unavailable":
			return "L'arma a chiamata è già stata usata in questo scontro"
		"time_jump_unavailable":
			return "Salto temporale già usato in questo scontro"
	if result.has("restored"):
		return "Salto temporale: il tempo si riavvolge, il Robot recupera %d HP" % result["restored"]
	if result.get("grappled", false):
		return "Aggancio magnetico: il Boss è bloccato e non contrattacca"
	if result.get("refused", false):
		return "L'equipaggio rifiuta l'ordine: \"Non attacco, è troppo pericoloso!\" Si difende. Danno subito: %d" % result["taken"]
	var text := "%s → inflitti %d%s, subiti %d" % [BossDuel.NAMES.get(command, command), result.get("dealt", 0),
		" (CRITICO!)" if result.get("critical", false) or duel.aim >= BossDuel.AIM_CRITICAL else "", result.get("taken", 0)]
	if not duel.auto and duel.needs_calibration():
		text += " · calibrazione ×%.2f" % duel.aim
	if not duel.auto and duel.needs_defense():
		text += " · difesa ×%.2f" % duel.guard
	if not result.get("breakdowns", []).is_empty():
		text += " — " + " ".join(result["breakdowns"])
	elif result.get("berserk", false):
		text += " — Il pilota in Berserk ignora gli ordini e attacca!"
	return text


# --- Crisi: guasti della console e imprevisti della Tesi ---

func _refresh_crisis() -> void:
	var crisis := duel.crisis
	# La crisi resta in vista fino a fine scontro: risolta, mostra com'è andata
	crisis_box.visible = crisis != null
	if crisis == null:
		return
	# La descrizione nomina già la crisi; i messaggi delle riparazioni no
	var text := crisis.message if crisis.message == crisis.description() \
		else "%s — %s" % [ConsoleCrisis.NAMES[crisis.kind], crisis.message]
	crisis_label.text = "%s %s" % ["✅" if crisis.resolved else "⚠", text]
	crisis_bar.visible = not crisis.resolved and crisis.kind in [ConsoleCrisis.Kind.REATTORE, ConsoleCrisis.Kind.VAPORE]
	crisis_bar.value = crisis.level * 100.0
	# I comandi si ricostruiscono solo quando cambia lo stato della crisi
	var state := "%s|%s|%s|%s|%d|%s" % [crisis.kind, crisis.resolved, crisis.selected_plug, crisis.connected,
		crisis.spots.size(), crisis.phrases]
	if crisis == _crisis_shown and state == _crisis_state:
		return
	_crisis_shown = crisis
	_crisis_state = state
	for child in crisis_controls.get_children():
		child.queue_free()
	if crisis.resolved:
		return
	match crisis.kind:
		ConsoleCrisis.Kind.CAVO:
			for color in ConsoleCrisis.CABLE_COLORS:
				var plug := _crisis_button("🔌 %s" % color, func(): crisis.select_plug(color))
				plug.disabled = color in crisis.connected
				plug.modulate = _cable_color(color)
				if color == crisis.selected_plug:
					plug.text += " ◀"
			crisis_controls.add_child(VSeparator.new())
			for i in crisis.sockets.size():
				var socket := _crisis_button("Presa %s" % crisis.sockets[i], func(): crisis.plug_into(i))
				socket.disabled = crisis.sockets[i] in crisis.connected
				socket.modulate = _cable_color(crisis.sockets[i])
		ConsoleCrisis.Kind.REATTORE:
			var cool := _crisis_button("❄ Raffredda (tieni premuto R)", func(): pass)
			cool.button_down.connect(func(): crisis.set_cooling(true))
			cool.button_up.connect(func(): crisis.set_cooling(false))
		ConsoleCrisis.Kind.PANICO, ConsoleCrisis.Kind.RISONANZA:
			for i in crisis.phrases.size():
				_crisis_button("📻 «%s»" % crisis.phrases[i], func(): crisis.say(i))
		ConsoleCrisis.Kind.VAPORE:
			_crisis_button("💨 Sfiata (V) — nella zona gialla, dal %d%%" % int(ConsoleCrisis.VENT_FROM * 100), func(): crisis.vent())
		ConsoleCrisis.Kind.POLARITA:
			_crisis_button("🧲 Inverti polarità (F)", func(): crisis.flip_polarity())
		ConsoleCrisis.Kind.BLACKOUT:
			_crisis_button("🔋 Devia dagli Accumulatori (%d di %.0f⚡ di carica)" % [int(ConsoleCrisis.BLACKOUT_CHARGE),
				ConsoleCrisis.battery_charge()], func(): crisis.divert_batteries())
		ConsoleCrisis.Kind.INFEZIONE:
			for i in crisis.spots.size():
				_crisis_button("🦠 Ripulisci chiazza %d" % (i + 1), func(): crisis.clean(i))


func _crisis_button(text: String, action: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.pressed.connect(func():
		action.call()
		_refresh())
	crisis_controls.add_child(btn)
	return btn


func _cable_color(color: String) -> Color:
	return { "rosso": Color(1, 0.5, 0.5), "verde": Color(0.5, 1, 0.6), "blu": Color(0.55, 0.7, 1) }.get(color, Color.WHITE)
