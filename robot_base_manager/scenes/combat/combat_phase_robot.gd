# combat_phase_robot.gd - Scontro col Boss a decisioni dalla console (GDD §5.2)
# A ogni scambio la console mostra che cosa prepara il Boss, le mosse e le difese con la
# previsione dei danni; il tempo è fermo finché il giocatore non preme «Esegui». Poi la
# calibrazione facoltativa (Spazio), il Finisher per il Colpo Finale e l'esito da guardare.
# Tasti: 1-6 mossa, S/E/A/R difesa, Spazio azione principale, P pausa. Negli scontri rapidi
# (FightPlan) si dà solo un ordine e il duello va da solo, veloce.
extends Control

const STANCE_KEYS := { KEY_S: "scudo", KEY_E: "evasione", KEY_A: "affondo", KEY_R: "ripara" }
const QUICK_SPEED := 3.0       # scontri rapidi: il duello scorre più in fretta

var combat_manager: CombatManager
var duel: BossDuel
var paused := false
var _hp_shown := [0, 0]        # HP mostrati dalle barre: Robot e Boss
var _rng := RandomNumberGenerator.new()

@onready var robot_stats_label: Label = %RobotStatsLabel
@onready var boss_label: Label = %BossLabel
@onready var boss_bar: ProgressBar = %BossBar
@onready var robot_bar: ProgressBar = %RobotBar
@onready var duel_panel: BossDuelPanel = %DuelPanel
@onready var decide_box: VBoxContainer = %Decide
@onready var live_box: VBoxContainer = %Live
@onready var live_label: Label = %LiveLabel
@onready var skip_button: Button = %SkipButton
@onready var intent_name: Label = %IntentName
@onready var intent_icon: TextureRect = %IntentIcon
@onready var intent_hint: Label = %IntentHint
@onready var commands_container: GridContainer = %CommandsContainer
@onready var stances_container: VBoxContainer = %StancesContainer
@onready var forecast_label: Label = %ForecastLabel
var _adviser: Control = null
@onready var confirm_button: Button = %ConfirmButton
@onready var log_label: Label = %LogLabel
@onready var pause_button: Button = %PauseButton
@onready var auto_check: CheckButton = %AutoCheck
@onready var crisis_box: PanelContainer = %CrisisBox
@onready var crisis_label: Label = %CrisisLabel
@onready var crisis_controls: HBoxContainer = %CrisisControls
var prompt: KeyPrompt
var order_card: OrderCard
var _crisis_shown: ConsoleCrisis
var _crisis_state := ""
var _move_buttons := {}
var _stance_buttons := {}
## Istruzioni prima dello scontro e del primo Colpo Finale: finché sono aperte il duello è fermo
var briefing: PhaseBriefing
var _finisher_briefed := false


func _enter_tree() -> void:
	theme = CombatLook.theme()


func _ready() -> void:
	_rng.randomize()
	pause_button.pressed.connect(_toggle_pause)
	auto_check.toggled.connect(func(on): if duel != null: duel.auto = on)
	duel_panel.clicked.connect(_main_action)
	confirm_button.pressed.connect(_main_action)
	skip_button.pressed.connect(_skip)
	prompt = KeyPrompt.new()
	prompt.pressed.connect(_main_action)
	live_box.add_child(prompt)
	live_box.move_child(prompt, 0)
	CombatLook.bar(robot_bar, Color("#3f9be0"), -0.5)
	CombatLook.bar(boss_bar, Color("#e23a2a"), 0.5)


func set_combat_manager(cm: CombatManager) -> void:
	combat_manager = cm
	var quick := cm.plan != null and cm.plan.quick
	_start_duel(cm.sortie_auto or quick)
	auto_check.visible = not quick
	var bar := pause_button.get_parent()
	bar.add_child(UiSettings.make_speed_button())
	bar.add_child(PhaseBriefing.make_help_button(func(): briefing.show_phase(
		CombatBriefings.FINISHER if duel.stage == BossDuel.Stage.FINISHER else CombatBriefings.BOSS, combat_manager, true)))
	briefing = PhaseBriefing.create(self)
	if quick:
		order_card = OrderCard.create(self)
		order_card.chosen.connect(func(id): duel.order_id = id)
		order_card.full_requested.connect(_play_in_full)
		_ask_order()
	else:
		briefing.show_phase(CombatBriefings.BOSS, cm)


func _start_duel(auto: bool) -> void:
	duel = BossDuel.new()
	duel.auto = auto
	duel.calibration = UiSettings.calibration
	duel.finisher_enabled = combat_manager.plan == null or combat_manager.plan.finisher
	duel.setup(combat_manager, _rng)
	duel_panel.duel = duel
	auto_check.set_pressed_no_signal(auto)
	_refresh()


## Scontro rapido: l'ordine per il Boss, visto com'è uscito il Robot dalla Sortita.
func _ask_order() -> void:
	var robot: RobotData = GameState.robot
	var ratio := float(robot.hp) / maxi(robot.max_hp, 1)
	var boss: Dictionary = combat_manager.boss
	order_card.ask("IL BOSS — %s Lv%d" % [EnemyManager.title(combat_manager.encounter), boss.get("level", 1)],
		"Il Robot arriva con %d HP su %d. Come lo affronta?" % [robot.hp, robot.max_hp],
		OrderCard.suggestion(ratio), true)


func _play_in_full() -> void:
	combat_manager.plan.play_in_full()
	auto_check.visible = true
	_start_duel(false)
	briefing.show_phase(CombatBriefings.BOSS, combat_manager)


## Una scheda sopra la fase (istruzioni o ordine): il duello aspetta.
func _briefing_open() -> bool:
	return (briefing != null and briefing.is_open()) or (order_card != null and order_card.is_open())


func _process(delta: float) -> void:
	if duel == null or paused or _briefing_open():
		return
	if duel.stage == BossDuel.Stage.OVER:
		# Scontro finito, sotto il resoconto: l'ultimo colpo arriva fino in fondo
		duel.stage_time += delta
		_refresh()
		return
	var quick := combat_manager.plan != null and combat_manager.plan.quick
	duel.step(delta * (QUICK_SPEED if quick else UiSettings.combat_time_scale()))
	_refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	if duel == null or not event.pressed or event.echo or _briefing_open():
		return
	var key: int = event.keycode
	if key == KEY_P:
		_toggle_pause()
	elif key == KEY_SPACE:
		_main_action()
	elif key in [KEY_ENTER, KEY_KP_ENTER]:
		if duel.stage == BossDuel.Stage.CALIBRATE:
			_skip()
		else:
			_main_action()
	elif key >= KEY_1 and key <= KEY_9:
		_number(key - KEY_0)
	elif STANCE_KEYS.has(key):
		_choose_stance(STANCE_KEYS[key])
	else:
		return
	get_viewport().set_input_as_handled()


## I numeri: la mossa quando si decide, le sicure e gli anelli nel Colpo Finale.
func _number(n: int) -> void:
	if paused:
		return
	if duel.stage == BossDuel.Stage.FINISHER:
		_finisher(str(n))
		_refresh()
	elif duel.stage == BossDuel.Stage.DECIDE:
		var moves := duel.moves()
		if n <= moves.size():
			_on_command_pressed(moves[n - 1])


## Spazio, clic sulla scena o pulsante: l'azione del momento.
func _main_action() -> void:
	if duel == null or paused or _briefing_open():
		return
	match duel.stage:
		BossDuel.Stage.DECIDE:
			var attack: bool = duel.command not in ["scudo_energetico", "manovra_evasiva", "salto_temporale"]
			duel.confirm()
			Audio.play("conferma")
			if duel.command == "colpo_finale" or randf() < 0.6:
				Audio.say(_speaker(), "urlo" if attack else "pronto", 0.15)
			# Il primo Colpo Finale dello scontro: prima le istruzioni (sicure e anelli)
			if duel.stage == BossDuel.Stage.FINISHER and not _finisher_briefed:
				_finisher_briefed = true
				briefing.show_phase(CombatBriefings.FINISHER, combat_manager)
		BossDuel.Stage.CALIBRATE:
			if duel.can_calibrate():
				duel.calibrate()
				Audio.play("mira_ok" if duel.aim >= BossDuel.AIM_GOOD else "mira_no")
		BossDuel.Stage.FINISHER:
			_finisher("SPAZIO")
		BossDuel.Stage.AFTER:
			# Chi ha già visto l'esito passa subito allo scambio dopo
			duel.stage_time = maxf(duel.stage_time, BossDuel.AFTER_SECONDS)
	_refresh()


func _skip() -> void:
	if duel != null and not paused and not _briefing_open():
		duel.skip_calibration()
		_refresh()


func _on_command_pressed(command: String) -> void:
	if duel == null or paused:
		return
	Audio.play("tocco" if duel.order(command) == "" else "errore")
	_refresh()


func _choose_stance(id: String) -> void:
	if duel == null or paused:
		return
	Audio.play("tocco" if duel.choose_stance(id) == "" else "errore")
	_refresh()


## Un tasto del Colpo Finale: sicura giusta o anello preso bene, oppure no.
func _finisher(key: String) -> void:
	var game := duel.finisher
	if game == null:
		return
	var unlocked := game.unlocked
	var before := game.score()
	duel.finisher_key(key)
	Audio.play("mira_ok" if game.unlocked > unlocked or game.score() > before else "mira_no")


## Chi parla via radio: il pilota che propone la mossa.
func _speaker() -> StaffData:
	return combat_manager.lead_pilot()


## Boss quasi a terra o Robot allo stremo: la musica cambia passo.
func _set_mood() -> void:
	if duel == null:
		return
	var boss: Dictionary = combat_manager.boss
	var robot: RobotData = GameState.robot
	Audio.set_fury(duel.stage != BossDuel.Stage.OVER and (boss.get("hp", 1) < boss.get("max_hp", 1) * 0.35 or robot.hp < robot.max_hp * 0.25))


func _toggle_pause() -> void:
	paused = not paused
	pause_button.text = "Riprendi (P)" if paused else "Pausa (P)"


# --- Aggiornamento dello schermo ---

func _refresh() -> void:
	if combat_manager == null or GameState.robot == null:
		return
	var robot: RobotData = GameState.robot
	var stats := combat_manager.get_reduced_robot_stats()
	robot_bar.max_value = maxi(robot.max_hp, 1)
	# Le barre calano quando il colpo arriva davvero nella scena, non appena si calcola
	_set_mood()
	var waiting := duel != null and duel.stage in [BossDuel.Stage.AFTER, BossDuel.Stage.OVER] and not duel.last_result.is_empty()
	if not waiting:
		_hp_shown = [robot.hp, combat_manager.boss.get("hp", 0)]
	else:
		if duel.stage_time >= BossStage.BOSS_HITS:
			_hp_shown[0] = robot.hp
		if duel.stage_time >= BossStage.ROBOT_HITS:
			_hp_shown[1] = combat_manager.boss.get("hp", 0)
	robot_bar.value = _hp_shown[0]
	robot_stats_label.text = "Robot — HP %d/%d · ATK %d · DEF %d · VEL %d" % [_hp_shown[0], robot.max_hp,
		stats.get("attacco", 0), stats.get("difesa", 0), stats.get("velocita", 0)]
	robot_stats_label.tooltip_text = combat_manager.docking_text()
	var boss: Dictionary = combat_manager.boss
	if not boss.is_empty():
		boss_label.text = "%s Lv%d — HP %d/%d · ATK %d · DEF %d" % [EnemyManager.title(combat_manager.encounter),
			boss.get("level", 1), _hp_shown[1], boss.get("max_hp", 0), boss.get("attack", 0), boss.get("defense", 0)]
		boss_bar.max_value = maxi(boss.get("max_hp", 1), 1)
		boss_bar.value = _hp_shown[1]
	if duel == null:
		return
	_refresh_crisis()
	var deciding := duel.stage == BossDuel.Stage.DECIDE and not duel.auto
	decide_box.visible = deciding
	live_box.visible = not deciding
	if deciding:
		_refresh_decision()
	else:
		_refresh_live()
	# In fondo: mentre si decide, com'è andato lo scambio prima (o perché un ordine non vale)
	if not deciding:
		log_label.text = ""
	elif duel.message != "":
		log_label.text = duel.message
	elif not duel.last_result.is_empty():
		log_label.text = "Scambio precedente — " + _describe(duel.last_result).replace("\n", " ")
	duel_panel.queue_redraw()


## Che cosa prepara il Boss, mosse e difese con i loro effetti, previsione dello scambio.
func _refresh_decision() -> void:
	var hidden := duel.intent_hidden()
	var data: Dictionary = BossDuel.INTENTS[duel.intent]
	intent_name.text = "Non si vede nulla!" if hidden else data["name"]
	intent_icon.texture = CombatLook.icon("ignoto" if hidden else duel.intent)
	intent_name.add_theme_color_override("font_color", UiPalette.DANGER if hidden or data["power"] >= 1.0 else UiPalette.WARNING)
	intent_hint.text = "Blackout: il colpo del Boss è nascosto finché non torna la luce." if hidden else data["hint"]
	if duel.exchange > BossDuel.LONG_FIGHT:
		intent_hint.text += "\nScontro lungo: Robot e Boss sono allo stremo, danni +%d%%." % roundi((duel.long_fight_factor() - 1.0) * 100)
	if duel.crisis_active() and duel.crisis.inverts_defense():
		intent_hint.text += "\n⚛ Comandi invertiti: Scudo fa Evasione ed Evasione fa Scudo."
	var moves := duel.moves()
	if _move_buttons.keys() != moves:
		_build_buttons(commands_container, _move_buttons, moves, _on_command_pressed, Vector2(0, 54))
	for i in moves.size():
		var cmd: String = moves[i]
		var btn: Button = _move_buttons[cmd]
		var why := duel.unavailable(cmd)
		var cost: int = CombatManager.COMMAND_ENERGY.get(cmd, 0)
		var effect: String = BossDuel.DESCRIPTIONS[cmd]
		if why != "":
			effect = why.get_slice(":", 0)
		elif duel.forecast(cmd)["dealt"] > 0:
			effect = "Infligge circa %d" % duel.forecast(cmd)["dealt"]
		btn.text = "%d  %s\n%s" % [i + 1, BossDuel.NAMES[cmd], effect]
		_side_note(btn, str(cost) if cost > 0 and why == "" else "", UiPalette.YELLOW, "energia")
		btn.tooltip_text = BossDuel.DESCRIPTIONS[cmd] if why == "" else why
		btn.disabled = why != ""
		btn.set_pressed_no_signal(cmd == duel.command)
	var stances := duel.stances()
	if _stance_buttons.keys() != stances:
		_build_buttons(stances_container, _stance_buttons, stances, _choose_stance, Vector2(0, 36))
	for id in stances:
		var btn: Button = _stance_buttons[id]
		var why := duel.stance_unavailable(id)
		var taken: int = duel.forecast(duel.command, id)["taken"]
		btn.text = "%s  %s" % [OS.get_keycode_string(STANCE_KEYS.find_key(id)), BossDuel.STANCES[id]["name"]]
		var worst: int = duel.forecast(duel.command, "affondo")["taken"]
		_side_note(btn, "offline" if why != "" else ("subisci ?" if taken < 0 else "−%d HP" % taken),
			UiPalette.MUTED if why != "" or taken < 0 else (UiPalette.GOOD if taken <= worst * 0.5 else (UiPalette.WARNING if taken < worst else UiPalette.DANGER)))
		btn.tooltip_text = BossDuel.STANCES[id]["desc"] if why == "" else why
		btn.disabled = why != ""
		btn.set_pressed_no_signal(id == duel.stance)
	var f := duel.forecast()
	var who := "Il tuo ordine" if duel.ordered else "%s propone" % _pilot_name()
	_show_adviser(combat_manager.lead_pilot())
	forecast_label.text = "%s: %s, %s.  Infliggi circa %d, subisci %s." % [who, BossDuel.NAMES.get(duel.command, duel.command),
		BossDuel.STANCES[duel.stance]["name"], f["dealt"], "?" if f["taken"] < 0 else "circa %d" % f["taken"]]


## Il volto del Pilota accanto alla mossa che propone.
func _show_adviser(pilot: StaffData) -> void:
	if _adviser != null and is_instance_valid(_adviser) and _adviser.get_meta("staff") == pilot:
		return
	if _adviser != null:
		_adviser.queue_free()
		_adviser = null
	if pilot == null:
		return
	_adviser = UiBits.portrait(pilot, 44.0)
	_adviser.set_meta("staff", pilot)
	var row := forecast_label.get_parent()
	row.add_child(_adviser)
	row.move_child(_adviser, forecast_label.get_index())


func _build_buttons(container: Container, map: Dictionary, ids: Array, action: Callable, min_size: Vector2) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
	map.clear()
	for id in ids:
		var btn := Button.new()
		btn.toggle_mode = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.clip_text = true
		btn.custom_minimum_size = min_size
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(action.bind(id))
		btn.icon = CombatLook.icon(id)
		btn.add_theme_constant_override("icon_max_width", 28 if min_size.y < 50 else 32)
		btn.add_theme_constant_override("h_separation", 8)
		container.add_child(btn)
		map[id] = btn


## Nota a destra sul pulsante: il costo in Energia o i danni che si subiscono.
func _side_note(btn: Button, text: String, color: Color, icon := "") -> void:
	var row: HBoxContainer = btn.get_node_or_null("Note")
	if row == null:
		row = HBoxContainer.new()
		row.name = "Note"
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 1)
		row.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT if icon == "" else Control.PRESET_BOTTOM_RIGHT)
		row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		row.grow_vertical = Control.GROW_DIRECTION_BOTH if icon == "" else Control.GROW_DIRECTION_BEGIN
		row.offset_right = -10
		row.offset_bottom -= 0 if icon == "" else 6
		var label := Label.new()
		label.name = "Text"
		row.add_child(label)
		if icon != "":
			var pic := TextureRect.new()
			pic.name = "Icon"
			pic.texture = CombatLook.icon(icon)
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.custom_minimum_size = Vector2(18, 18)
			pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(pic)
		btn.add_child(row)
	row.visible = text != ""
	row.modulate.a = 0.4 if btn.disabled else 1.0
	var note: Label = row.get_node("Text")
	note.text = text
	note.add_theme_color_override("font_color", color)


## Mentre lo scambio è in corso: il tasto da premere, o l'esito.
func _refresh_live() -> void:
	skip_button.visible = duel.stage == BossDuel.Stage.CALIBRATE
	live_label.text = ""
	# L'esito a parole compare quando la scena l'ha già fatto vedere
	var won: bool = combat_manager.boss.get("hp", 1) <= 0
	var told: bool = duel.auto or duel.stage not in [BossDuel.Stage.AFTER, BossDuel.Stage.OVER] \
		or duel.stage_time >= (BossStage.ROBOT_HITS if won else BossStage.BOSS_HITS)
	live_label.modulate.a = 1.0 if told else 0.0
	if duel.auto:
		prompt.show_prompt("", "%s combatte: %s" % [_pilot_name(), FightPlan.ORDERS[duel.order_id]["name"].to_lower()])
		live_label.text = _describe(duel.last_result)
		return
	match duel.stage:
		BossDuel.Stage.CALIBRATE:
			prompt.show_prompt("SPAZIO", "Ferma l'ago nella zona verde", true)
		BossDuel.Stage.FINISHER:
			var f := duel.finisher
			if f.stage == FinisherGame.Stage.SAFETY:
				prompt.show_prompt(f.code[f.unlocked], "Sblocca le sicure nell'ordine mostrato", true)
			else:
				var ring := f.next_ring()
				prompt.show_prompt("SPAZIO", "Premi quando l'anello di %s si chiude" % ring.get("label", ""), true)
		BossDuel.Stage.AFTER, BossDuel.Stage.OVER:
			prompt.show_prompt("SPAZIO", "Avanti")
			prompt.visible = duel.stage == BossDuel.Stage.AFTER
			live_label.text = _describe(duel.last_result)
			if duel.crisis != null and duel.crisis.resolved and duel.crisis.message != "" and duel.stance == "ripara":
				live_label.text += "\n🔧 " + duel.crisis.message


func _pilot_name() -> String:
	var pilot := combat_manager.lead_pilot()
	return pilot.name if pilot != null else "Il Pilota"


## Testo dell'esito di uno scambio.
func _describe(result: Dictionary) -> String:
	if result.is_empty():
		return ""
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
	var text := "%s: inflitti %d%s, subiti %d." % [BossDuel.NAMES.get(command, command), result.get("dealt", 0),
		" (CRITICO!)" if result.get("critical", false) or duel.aim >= BossDuel.AIM_CRITICAL else "", result.get("taken", 0)]
	if not duel.auto:
		var answer: String = BossDuel.INTENTS[duel.last_intent]["answer"]
		if result.get("outcome", "") == "victory":
			pass
		elif duel.last_intent == "accumulo":
			text += "\nIl Boss ha accumulato energia: ora arriva il colpo devastante!"
		elif duel.last_right:
			text += "\nDifesa giusta: danni dimezzati."
		elif answer != "" and result.get("taken", 0) > 0:
			text += "\nContro %s %s serviva %s." % ["un" if duel.last_intent == "devastante" else "una",
				BossDuel.INTENTS[duel.last_intent]["name"].to_lower(),
				"lo Scudo" if answer == "scudo" else "l'Evasione"]
	if not result.get("breakdowns", []).is_empty():
		text += " " + " ".join(result["breakdowns"])
	elif result.get("berserk", false):
		text += " Il pilota in Berserk ignora gli ordini e attacca!"
	return text


# --- Crisi: guasti della console e imprevisti della Tesi ---

func _refresh_crisis() -> void:
	var crisis := duel.crisis
	# La crisi resta in vista fino a fine scontro: risolta, mostra com'è andata
	crisis_box.visible = crisis != null
	if crisis == null:
		return
	crisis_label.text = "%s %s — %s" % ["✅" if crisis.resolved else "⚠", ConsoleCrisis.NAMES[crisis.kind], crisis.message]
	# I comandi si ricostruiscono solo quando cambia lo stato della crisi
	var state := "%s|%s|%s|%s" % [crisis.kind, crisis.resolved, crisis.answered, crisis.phrases]
	if crisis == _crisis_shown and state == _crisis_state:
		return
	if crisis != _crisis_shown:
		Audio.play("guasto")
		Audio.say(_speaker(), "allarme", 0.4)
	elif crisis.resolved:
		Audio.play("ripara")
	_crisis_shown = crisis
	_crisis_state = state
	for child in crisis_controls.get_children():
		child.queue_free()
	if crisis.resolved:
		return
	match crisis.kind:
		ConsoleCrisis.Kind.PANICO, ConsoleCrisis.Kind.RISONANZA:
			for i in crisis.phrases.size():
				_crisis_button("📻 «%s»" % crisis.phrases[i], func(): crisis.say(i)).disabled = crisis.answered
		ConsoleCrisis.Kind.BLACKOUT:
			_crisis_button("🔋 Devia dagli Accumulatori (%d di %.0f⚡ di carica)" % [int(ConsoleCrisis.BLACKOUT_CHARGE),
				ConsoleCrisis.battery_charge()], func(): crisis.divert_batteries())


func _crisis_button(text: String, action: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.pressed.connect(func():
		if duel.stage == BossDuel.Stage.DECIDE:
			action.call()
		_refresh())
	crisis_controls.add_child(btn)
	return btn
