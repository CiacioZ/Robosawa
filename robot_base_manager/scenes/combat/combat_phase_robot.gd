# combat_phase_robot.gd - Scontro col Boss: scelte e abilità (GDD §5.2)
# A tempo fermo la plancia (DuelConsole) mostra che cosa prepara il mostro, le armi e le
# parti da colpire; «Esegui» fa partire la prova dell'arma, poi tocca al mostro e ci si
# difende con le frecce e lo Spazio. Qui stanno tastiera, mouse e scritte; le regole sono in
# BossDuel, WeaponTest e DefenseTest. Negli scontri rapidi (FightPlan) si dà solo un ordine
# e il duello va da solo, veloce.
extends Control

## I gesti di difesa e le frecce della Salva di Missili
const ACTS := { KEY_SPACE: "para", KEY_DOWN: "giu", KEY_S: "giu", KEY_UP: "su", KEY_W: "su",
	KEY_LEFT: "lato", KEY_A: "lato", KEY_RIGHT: "lato", KEY_D: "lato" }
const ARROWS := { KEY_UP: "↑", KEY_W: "↑", KEY_DOWN: "↓", KEY_S: "↓", KEY_LEFT: "←", KEY_A: "←", KEY_RIGHT: "→", KEY_D: "→" }
## Le prove delle armi, in una riga: il tasto e che cosa fare
const HOW := {
	"ritmo": ["SPAZIO", "Tre pugni: premi quando passano sulla linea"],
	"mira": ["← ↑ ↓ →", "Tieni il mirino sul bersaglio (anche col mouse)"],
	"sequenza": ["← ↑ ↓ →", "Ripeti le frecce, in ordine"],
	"carica": ["SPAZIO", "Tieni premuto, e lascia nella zona verde"],
	"cattura": ["SPAZIO", "Spara quando il mirino passa sul mostro"],
	"strattoni": ["← →", "Preso! Tira il cavo: una freccia, poi l'altra, in fretta"],
	"pressione": ["SPAZIO", "Premi e lascia a tratti: la fiamma deve stare nella fascia verde"],
	"equilibrio": ["← →", "Tieni dritta la punta (anche col mouse)"],
	"quadrante": ["SPAZIO", "Ferma la lancetta sullo spicchio acceso, tre volte"],
}
## I carichi della navicella di supporto, nell'ordine della stiva
const LOAD_KEYS := [KEY_Q, KEY_W, KEY_E, KEY_R]
const MACHINE_KEY := KEY_M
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
var console: DuelConsole
var _hand := "tasti"           # ultimo comando usato nella mira: "tasti" o "mouse"
var _release_first := false    # lo Spazio che ha dato il via va lasciato prima di caricare
## Istruzioni prima dello scontro e del primo Colpo Finale: finché sono aperte il duello è fermo
var briefing: PhaseBriefing
var _finisher_briefed := false
var _second_briefed := false


func _enter_tree() -> void:
	theme = CombatLook.theme()


func _ready() -> void:
	_rng.randomize()
	pause_button.pressed.connect(_toggle_pause)
	auto_check.toggled.connect(func(on): if duel != null: duel.auto = on)
	duel_panel.clicked.connect(_main_action)
	duel_panel.part_clicked.connect(_choose_target)
	console = DuelConsole.new()
	console.move_chosen.connect(_on_command_pressed)
	console.target_chosen.connect(_choose_target)
	console.confirmed.connect(_main_action)
	console.load_called.connect(_call_load)
	console.machine_ordered.connect(_fire)
	decide_box.add_child(console)
	skip_button.pressed.connect(_skip)
	prompt = KeyPrompt.new()
	prompt.pressed.connect(_main_action)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	live_box.add_child(row)
	live_box.move_child(row, 0)
	row.add_child(prompt)
	skip_button.reparent(row)
	live_box.add_theme_constant_override("separation", 4)
	live_label.add_theme_font_size_override("font_size", 17)
	live_label.custom_minimum_size.y = 46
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
		CombatBriefings.FINISHER if duel.stage == BossDuel.Stage.FINISHER else CombatBriefings.SECOND if combat_manager.is_second_form()
		else CombatBriefings.BOSS, combat_manager, true)))
	briefing = PhaseBriefing.create(self)
	LiveBadge.attach(bar, cm, func(): briefing.show_phase(CombatBriefings.LIVE, combat_manager, true))
	if quick:
		order_card = OrderCard.create(self)
		order_card.chosen.connect(func(id): duel.order_id = id)
		order_card.full_requested.connect(_play_in_full)
		_ask_order()
	else:
		briefing.show_phase(CombatBriefings.NEW_FAMILY if cm.encounter.get("fresh", false) else CombatBriefings.BOSS, cm)


func _start_duel(auto: bool) -> void:
	duel = BossDuel.new()
	duel.auto = auto
	duel.calibration = UiSettings.calibration
	duel.finisher_enabled = combat_manager.plan == null or combat_manager.plan.finisher
	duel.setup(combat_manager, _rng)
	duel_panel.duel = duel
	console.duel = duel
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
	var pace := delta * (QUICK_SPEED if quick else UiSettings.combat_time_scale())
	if duel.stage == BossDuel.Stage.CALIBRATE:
		_feed_test(pace)
	var before := duel.blows_taken.size()
	duel.step(pace)
	if duel.blows_taken.size() > before and duel.stage != BossDuel.Stage.OVER and randf() < 0.3:
		Audio.say(_speaker(), "triste", 0.1)
	# La prima volta che tocca scegliere contro la seconda forma: che cosa cambia
	if combat_manager.is_second_form() and duel.stage == BossDuel.Stage.DECIDE and not duel.auto and not _second_briefed:
		_second_briefed = true
		briefing.show_phase(CombatBriefings.SECOND, combat_manager)
	_refresh()


## Le mani sulla prova dell'arma: frecce tenute premute, mouse, Spazio tenuto o lasciato.
func _feed_test(delta: float) -> void:
	var hold := Input.is_key_pressed(KEY_SPACE) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if _release_first:
		if hold:
			hold = false
		else:
			_release_first = false
	var move := Vector2(
		float(Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A)),
		float(Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W)))
	if move != Vector2.ZERO:
		_hand = "tasti"
	var pointer := Vector2.INF
	if _hand == "mouse":
		pointer = (duel_panel.get_local_mouse_position() - duel_panel.aim_center()) / maxf(duel_panel.aim_reach(), 1.0)
	duel.feed_test(delta, move, pointer, hold)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.relative.length() > 1.0:
		_hand = "mouse"


func _unhandled_key_input(event: InputEvent) -> void:
	if duel == null or not event.pressed or event.echo or _briefing_open():
		return
	if _press(event.keycode):
		get_viewport().set_input_as_handled()


## Un tasto, secondo il momento dello scontro. Ritorna true se è servito a qualcosa.
func _press(key: int) -> bool:
	if key == KEY_P:
		_toggle_pause()
		return true
	if paused:
		return false
	match duel.stage:
		BossDuel.Stage.DEFEND:
			if not ACTS.has(key):
				return false
			_defend(ACTS[key])
			return true
		BossDuel.Stage.CALIBRATE:
			if key in [KEY_ENTER, KEY_KP_ENTER]:
				_skip()
			elif key == KEY_SPACE:
				_test_key("SPAZIO")
			elif ARROWS.has(key):
				_test_key(ARROWS[key])
			else:
				return false
			return true
		BossDuel.Stage.DECIDE:
			if key in [KEY_RIGHT, KEY_DOWN, KEY_TAB]:
				duel.cycle_target(1)
				Audio.play("tocco")
				_refresh()
				return true
			if key in [KEY_LEFT, KEY_UP]:
				duel.cycle_target(-1)
				Audio.play("tocco")
				_refresh()
				return true
			if key == MACHINE_KEY and duel.has_machine():
				_fire()
				return true
			if key in LOAD_KEYS:
				var i := LOAD_KEYS.find(key)
				if i < duel.hold.size() and not duel.hold[i]["used"]:
					_call_load(duel.hold[i]["id"])
					return true
	if key in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		_main_action()
	elif key >= KEY_1 and key <= KEY_9:
		_number(key - KEY_0)
	else:
		return false
	return true


## La navicella di supporto porta un carico: non consuma lo scambio.
func _call_load(id: String) -> void:
	if duel == null or paused or _briefing_open():
		return
	var why := duel.call_load(id)
	Audio.play("assetto" if why == "" else "errore")
	_refresh()


## Fuoco alla macchina: come i carichi, non consuma lo scambio.
func _fire() -> void:
	if duel == null or paused or _briefing_open():
		return
	if duel.fire() != "":
		Audio.play("errore")
	else:
		Audio.say(_speaker(), "urlo", 0.2)
	_refresh()


func _test_key(key: String) -> void:
	var outcome := duel.test.press(key)
	if outcome != 0:
		Audio.play("mira_ok" if outcome > 0 else "mira_no")
	_refresh()


func _defend(act: String) -> void:
	var outcome := duel.defend(act)
	if outcome == "sbagliata":
		Audio.play("mira_no")
	_refresh()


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
			var attack: bool = duel.is_weapon(duel.command) or duel.command == "colpo_finale"
			duel.confirm()
			_release_first = true
			Audio.play("conferma")
			if duel.command == "colpo_finale" or randf() < 0.6:
				Audio.say(_speaker(), "urlo" if attack else "pronto", 0.15)
			# Il primo Colpo Finale dello scontro: prima le istruzioni (sicure e anelli)
			if duel.stage == BossDuel.Stage.FINISHER and not _finisher_briefed:
				_finisher_briefed = true
				briefing.show_phase(CombatBriefings.FINISHER, combat_manager)
		BossDuel.Stage.CALIBRATE:
			_test_key("SPAZIO")
		BossDuel.Stage.DEFEND:
			_defend("para")
		BossDuel.Stage.FINISHER:
			_finisher("SPAZIO")
		BossDuel.Stage.AFTER:
			# Chi ha già visto l'esito passa subito allo scambio dopo
			duel.stage_time = maxf(duel.stage_time, BossDuel.AFTER_SECONDS)
		BossDuel.Stage.STRIKE:
			if duel.stage_time > 0.9:
				duel.stage_time = BossDuel.STRIKE_SECONDS
		BossDuel.Stage.TRANSFORM:
			if duel.stage_time > AssaultScene.SLAM + 0.4:
				duel.stage_time = BossDuel.TRANSFORM_SECONDS
		BossDuel.Stage.MACHINE:
			if duel.stage_time > BossDuel.MACHINE_HITS + 0.9:
				duel.stage_time = BossDuel.MACHINE_SECONDS
	_refresh()


func _skip() -> void:
	if duel != null and not paused and not _briefing_open():
		duel.skip_test()
		_refresh()


func _on_command_pressed(command: String) -> void:
	if duel == null or paused:
		return
	Audio.play("tocco" if duel.order(command) == "" else "errore")
	_refresh()


func _choose_target(id: String) -> void:
	if duel == null or paused:
		return
	Audio.play("tocco" if duel.aim_at(id) == "" else "errore")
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

## HP di Robot e mostro da mostrare: calano quando il colpo arriva, non quando si calcola.
func _hp_to_show(robot: RobotData) -> Array:
	var now := [robot.hp, combat_manager.boss.get("hp", 0)]
	if duel == null or duel.last_result.is_empty():
		return now
	if duel.stage == BossDuel.Stage.TRANSFORM:      # vita nuova: la sua barra si riempie di nuovo
		return [now[0], int(now[1] * clampf((duel.stage_time - BossDuel.TRANSFORM_PEAK) / 1.4, 0.0, 1.0))]
	if duel.stage == BossDuel.Stage.MACHINE and duel.stage_time < BossDuel.MACHINE_HITS:
		return _hp_shown
	if duel.stage == BossDuel.Stage.AFTER and duel.returned > 0 and duel.stage_time < 1.25:
		return [now[0], _hp_shown[1]]
	var ending: bool = duel.stage == BossDuel.Stage.OVER
	if duel.auto and duel.stage in [BossDuel.Stage.AFTER, BossDuel.Stage.OVER]:
		return [now[0] if duel.stage_time >= BossStage.BOSS_HITS else _hp_shown[0], now[1] if duel.stage_time >= BossStage.ROBOT_HITS else _hp_shown[1]]
	if (duel.stage == BossDuel.Stage.STRIKE or ending) and duel.stage_time < BossStage.ROBOT_HITS:
		return [now[0] if not ending else _hp_shown[0] if now[0] > 0 else 0, _hp_shown[1]]
	return now

func _refresh() -> void:
	if combat_manager == null or GameState.robot == null:
		return
	var robot: RobotData = GameState.robot
	var stats := combat_manager.get_reduced_robot_stats()
	robot_bar.max_value = maxi(robot.max_hp, 1)
	# Le barre calano quando il colpo arriva davvero nella scena, non appena si calcola
	_set_mood()
	_hp_shown = _hp_to_show(robot)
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
	# Quando si combatte la plancia si fa piccola e la scena si allarga
	var tight := console.is_tight()
	decide_box.get_parent().custom_minimum_size.y = (190 if tight else 222) if deciding else 0
	log_label.visible = deciding and not tight and not combat_manager.is_second_form()      # lì il posto serve alla macchina
	if deciding:
		_refresh_decision()
	else:
		_refresh_live()
	# In fondo: mentre si decide, com'è andato lo scambio prima
	log_label.text = ""
	if deciding and not duel.last_result.is_empty():
		log_label.text = "Scambio precedente — " + _describe(duel.last_result).replace("\n", " ")
	duel_panel.queue_redraw()


func _refresh_decision() -> void:
	console.refresh()


## Mentre lo scambio è in corso: il tasto da premere, o l'esito.
func _refresh_live() -> void:
	skip_button.visible = duel.stage == BossDuel.Stage.CALIBRATE
	live_label.text = ""
	# L'esito a parole compare quando la scena l'ha già fatto vedere
	var won: bool = combat_manager.boss.get("hp", 1) <= 0
	var told: bool = duel.auto or duel.stage != BossDuel.Stage.OVER or duel.stage_time >= (BossStage.ROBOT_HITS if won else 0.0)
	live_label.modulate.a = 1.0 if told else 0.0
	if duel.auto:
		prompt.show_prompt("", "%s combatte: %s" % [_pilot_name(), FightPlan.ORDERS[duel.order_id]["name"].to_lower()])
		live_label.text = _describe(duel.last_result)
		return
	match duel.stage:
		BossDuel.Stage.CALIBRATE:
			var how: Array = HOW[duel.test.kind if duel.test.kind != "cattura" or duel.test.hooked < 0.0 else "strattoni"]
			prompt.show_prompt(how[0], how[1], true)
		BossDuel.Stage.DEFEND:
			prompt.show_prompt("", "Difenditi!  ↑ salta · ↓ abbassati · ← → schiva · Spazio para")
			live_label.text = "%s%s" % [duel.attack["name"], " — il suo colpo più forte!" if duel.attack["big"] else ""]
			live_label.modulate.a = 1.0
		BossDuel.Stage.STRIKE:
			prompt.show_prompt("", duel.message if duel.message != "" else DuelData.NAMES.get(duel.command, ""))
			live_label.text = _describe(duel.last_result) if duel.stage_time >= BossStage.ROBOT_HITS else ""
			live_label.modulate.a = 1.0
		BossDuel.Stage.TRANSFORM:
			var born: bool = duel.stage_time >= AssaultScene.SLAM
			prompt.show_prompt("", "L'Imperatore cade… ma non è finita" if duel.stage_time < BossDuel.TRANSFORM_PEAK else "L'Imperatore, nella sua vera forma")
			live_label.text = "" if not born else FinalAssault.radio_text(duel.has_machine())
			live_label.modulate.a = 1.0
		BossDuel.Stage.MACHINE:
			prompt.show_prompt("", "%s: fuoco!" % StoryManager.project_name())
			live_label.text = "" if duel.stage_time < BossDuel.MACHINE_HITS else FinalAssault.effect_line(combat_manager.machine["power"])
			live_label.modulate.a = 1.0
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
			if duel.crisis != null and duel.crisis.resolved and duel.crisis.message != "" and duel.command == "ripara":
				live_label.text += "\n🔧 " + duel.crisis.message


func _pilot_name() -> String:
	var pilot := combat_manager.lead_pilot()
	return pilot.short_name() if pilot != null else "Il Pilota"


## Testo dell'esito di uno scambio.
func _describe(result: Dictionary) -> String:
	if result.is_empty():
		return ""
	var command: String = result.get("command", "")
	match result.get("outcome", ""):
		"finisher_locked":
			return "Colpo Finale disponibile solo con il Boss sotto il %d%% HP" % int(CombatManager.FINISHER_THRESHOLD * 100)
		"no_energy":
			return "Energia insufficiente: %s richiede %d⚡" % [DuelData.NAMES.get(command, command), CombatManager.COMMAND_ENERGY.get(command, 0)]
		"grapple_unavailable":
			return "Aggancio magnetico già usato in questo scontro"
		"weapon_unavailable":
			return "L'arma a chiamata è già stata usata in questo scontro"
		"time_jump_unavailable":
			return "Salto temporale già usato in questo scontro"
	if result.has("restored"):
		return "Salto temporale: il tempo si riavvolge, il Robot recupera %d HP" % result["restored"]
	if result.get("grappled", false):
		return "Aggancio magnetico: il mostro è bloccato e non contrattacca"
	if duel.returned > 0:
		return "Il suo attacco gli torna addosso: %d danni" % duel.returned
	if result.get("refused", false):
		return "L'equipaggio rifiuta l'ordine: \"Non attacco, è troppo pericoloso!\" Si difende. Danno subito: %d" % result["taken"]
	var text := ""
	if command == "raffredda":
		text = "Difesa totale: il Robot si raffredda%s" % (" e recupera %d HP" % result["healed"] if result.get("healed", 0) > 0 else "")
	elif command == "ripara":
		text = "Guasto riparato"
	else:
		text = "%s: %d danni%s" % [DuelData.NAMES.get(command, command), result.get("dealt", 0),
			" (CRITICO!)" if result.get("critical", false) or (duel.aim >= BossDuel.AIM_CRITICAL and not duel.auto) else ""]
		if result.has("culled"):
			var gone := "un piccolo in meno" if result["culled"] == 1 else "%d piccoli in meno" % result["culled"]
			text = "%s: %s" % [DuelData.NAMES.get(command, command), gone] if result.get("dealt", 0) == 0 else text + ", e " + gone
	if duel.auto:
		text += ", %d subiti" % result.get("taken", 0)
	elif duel.stage in [BossDuel.Stage.DECIDE, BossDuel.Stage.AFTER, BossDuel.Stage.OVER]:
		text += "; %d subiti" % result.get("taken", 0)
	if result.has("found") and duel.stage != BossDuel.Stage.DECIDE:
		text += "\n" + ("Punto debole trovato: %s!" if "!" in result["found"] else "%s gli fa poco: cambia arma.") % DuelData.NAMES[command]
	if duel.broken_now != "":
		text += "\n%s: distrutta. Ora %s." % [duel.part_name(duel.broken_now), DuelData.parts_of(duel.ways.family)[duel.broken_now]["broken"]]
	if not result.get("breakdowns", []).is_empty():
		text += "\n" + " ".join(result["breakdowns"])
	elif result.get("berserk", false):
		text += "\nIl pilota in Berserk ignora gli ordini e attacca!"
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
