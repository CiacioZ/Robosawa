# combat_phase_shooter.gd - Sortita in tempo reale dalla console (GDD §5.2)
# Le navicelle volano e sparano da sole a ogni raffica; dalla console il giocatore mira
# il Fuoco di sbarramento (clic sul campo, o Spazio per il gruppo più fitto), alza gli
# scudi (S per la navicella più malridotta) e cambia l'assetto (1-5). Pausa con P. Con il
# Pilota automatico decide il computer di bordo. Negli scontri rapidi (FightPlan) si dà
# solo un ordine e la Sortita va da sola, veloce.
extends Control

const TACTICAL_COMMANDS := ["attacca", "concentra_fuoco", "difendi", "copri", "ritirata"]
const STANCE_NAMES := {
	"attacca": "Attacca", "concentra_fuoco": "Concentra fuoco", "difendi": "Difendi",
	"copri": "Copri", "ritirata": "Ritirata",
}

const QUICK_SPEED := 5.0

var combat_manager: CombatManager
var paused := false
var prompt: KeyPrompt
var order_card: OrderCard
var order_id := "metodo"       # ordine dello scontro rapido
var _volleys := 0
var _stance_buttons := {}
var _shield_buttons: Array[Button] = []
## Istruzioni prima della fase: finché sono aperte la Sortita è ferma
var briefing: PhaseBriefing

@onready var arena: SortieArena = %Arena
@onready var enemy_label: Label = %EnemyLabel
@onready var barrage_label: Label = %BarrageLabel
@onready var shields_box: HBoxContainer = %ShieldsBox
@onready var shield_label: Label = %ShieldLabel
@onready var commands_container: HBoxContainer = %CommandsContainer
@onready var log_label: Label = %LogLabel
@onready var pause_button: Button = %PauseButton
@onready var auto_check: CheckButton = %AutoCheck
@onready var console: PanelContainer = %Console
@onready var title_label: Label = %Title


func _ready() -> void:
	prompt = KeyPrompt.new()
	prompt.pressed.connect(_fire_best)
	$VBox.add_child(prompt)
	$VBox.move_child(prompt, arena.get_index() + 1)
	arena.barrage_requested.connect(_on_barrage_requested)
	pause_button.pressed.connect(_toggle_pause)
	auto_check.toggled.connect(func(on): if combat_manager != null: combat_manager.sortie_auto = on)
	for i in TACTICAL_COMMANDS.size():
		var cmd: String = TACTICAL_COMMANDS[i]
		var btn := Button.new()
		btn.toggle_mode = true
		btn.text = "%d %s" % [i + 1, STANCE_NAMES[cmd]]
		btn.focus_mode = Control.FOCUS_NONE
		btn.tooltip_text = "Fuoco ×%.1f, danni subiti ×%.1f" % CombatManager.SHOOTER_COMMANDS[cmd]
		btn.pressed.connect(_set_stance.bind(cmd))
		commands_container.add_child(btn)
		_stance_buttons[cmd] = btn


func set_combat_manager(cm: CombatManager) -> void:
	combat_manager = cm
	arena.combat_manager = cm
	auto_check.button_pressed = cm.sortie_auto
	log_label.text = cm.scramble_message
	if cm.plan != null and not cm.plan.boss:
		title_label.text = "SORTITA — Solo un'avanguardia, senza Boss"
	CombatConsole.pad(console)
	for i in cm.navicelle.size():
		var btn := Button.new()
		btn.toggle_mode = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(_on_shield_pressed.bind(i))
		shields_box.add_child(btn)
		_shield_buttons.append(btn)
	var bar := pause_button.get_parent()
	bar.add_child(UiSettings.make_speed_button())
	bar.add_child(PhaseBriefing.make_help_button(
		func(): briefing.show_phase(CombatBriefings.SORTITA, combat_manager, true)))
	briefing = PhaseBriefing.create(self)
	if _is_quick():
		cm.sortie_auto = true
		order_card = OrderCard.create(self)
		order_card.chosen.connect(_on_order)
		order_card.full_requested.connect(_play_in_full)
		var robot: RobotData = GameState.robot
		order_card.ask("SCONTRO RAPIDO — %s Lv%d" % [cm.encounter.get("name", "Nemici"), cm.encounter.get("level", 1)],
			("%s Un nemico comune: dai un ordine per la Sortita e i Piloti fanno il resto.\nRobot: %d HP su %d." % [
				cm.scramble_message, robot.hp, robot.max_hp]).strip_edges(),
			OrderCard.suggestion(float(robot.hp) / maxi(robot.max_hp, 1)), true)
	else:
		briefing.show_phase(CombatBriefings.SORTITA, cm)
	_refresh()


func _is_quick() -> bool:
	return combat_manager != null and combat_manager.plan != null and combat_manager.plan.quick


func _on_order(id: String) -> void:
	order_id = id
	combat_manager.set_stance(FightPlan.ORDERS[id]["stances"][0])
	_refresh()


## Il giocatore vuole giocare questo scontro per intero.
func _play_in_full() -> void:
	combat_manager.plan.play_in_full()
	combat_manager.sortie_auto = false
	auto_check.set_pressed_no_signal(false)
	briefing.show_phase(CombatBriefings.SORTITA, combat_manager)
	_refresh()


func _process(delta: float) -> void:
	if combat_manager == null or paused or _briefing_open() \
			or combat_manager.current_phase != CombatManager.CombatPhase.SHOOTER:
		return
	var result := combat_manager.sortie_step(delta * (QUICK_SPEED if _is_quick() else UiSettings.combat_time_scale()))
	if result.has("dealt"):
		_log_volley(result)
		_volleys += 1
		if _is_quick():
			var stances: Array = FightPlan.ORDERS[order_id]["stances"]
			combat_manager.set_stance(stances[_volleys % stances.size()])
	if combat_manager.current_phase == CombatManager.CombatPhase.SHOOTER:
		_refresh()


func _briefing_open() -> bool:
	return (briefing != null and briefing.is_open()) or (order_card != null and order_card.is_open())


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo or _briefing_open():
		return
	var key: int = event.keycode
	if key == KEY_P:
		_toggle_pause()
	elif key == KEY_SPACE:
		_fire_best()
	elif key == KEY_S:
		_shield_weakest()
	elif key >= KEY_1 and key < KEY_1 + TACTICAL_COMMANDS.size():
		_set_stance(TACTICAL_COMMANDS[key - KEY_1])
	else:
		return
	get_viewport().set_input_as_handled()


func _toggle_pause() -> void:
	paused = not paused
	pause_button.text = "▶ Riprendi (P)" if paused else "⏸ Pausa (P)"


## Spazio: lo sbarramento sul gruppo di nemici più fitto.
func _fire_best() -> void:
	if combat_manager == null or paused or _briefing_open() or _is_quick():
		return
	var target := combat_manager.best_barrage_target()
	if target.x >= 0.0:
		_on_barrage_requested(target)


## La navicella in volo più malridotta che si può ancora proteggere (-1 se nessuna).
func _weakest_ship() -> int:
	var best := -1
	var best_ratio := 1.0
	for i in combat_manager.navicelle.size():
		var nav: Dictionary = combat_manager.navicelle[i]
		var ratio: float = float(nav["hp"]) / nav["max_hp"]
		if nav["hp"] > 0 and not nav.get("shield", false) and ratio < best_ratio:
			best = i
			best_ratio = ratio
	return best


func _shield_weakest() -> void:
	var i := _weakest_ship()
	if i >= 0:
		_on_shield_pressed(i)


## Il suggerimento del momento: sbarramento pronto, navicella da proteggere, o attesa.
func _refresh_prompt() -> void:
	var cm := combat_manager
	console.visible = not _is_quick()
	auto_check.visible = not _is_quick()
	if _is_quick():
		prompt.show_prompt("", "%s — i Piloti combattono da soli" % FightPlan.ORDERS[order_id]["name"])
		return
	if cm.sortie_auto:
		prompt.show_prompt("", "Pilota automatico: il computer di bordo mira e protegge")
		return
	var weakest := _weakest_ship()
	if weakest >= 0 and cm.shield_reserve > 0.0 and cm.navicelle[weakest]["hp"] < cm.navicelle[weakest]["max_hp"] * 0.4:
		prompt.show_prompt("S", "%s sta per cadere: alza lo scudo!" % cm.navicelle[weakest]["pilot"].name, true)
	elif cm.barrage_cooldown <= 0.0:
		prompt.show_prompt("SPAZIO", "Sbarramento sul gruppo più fitto (o clicca dove vuoi colpire)", true)
	else:
		prompt.show_prompt("", "Le navicelle sparano da sole · sbarramento pronto tra %.0f s" % ceilf(cm.barrage_cooldown))


func _set_stance(command: String) -> void:
	if combat_manager != null:
		combat_manager.set_stance(command)
	_refresh()


func _on_shield_pressed(index: int) -> void:
	if combat_manager != null and not combat_manager.toggle_shield(index):
		log_label.text = "Scudi esauriti: niente più protezione per questa Sortita"
	_refresh()


func _on_barrage_requested(pos: Vector2) -> void:
	if combat_manager == null or paused or _briefing_open():
		return
	var shot := combat_manager.fire_barrage(pos)
	if shot.is_empty():
		log_label.text = "Sbarramento in ricarica"
		return
	log_label.text = "💥 Sbarramento: %d nemici colpiti, %d danni" % [shot["hits"], shot["dealt"]]
	_refresh()


func _refresh() -> void:
	if combat_manager == null:
		return
	var cm := combat_manager
	var alive := cm.enemies.filter(func(e): return e["hp"] > 0).size()
	enemy_label.text = "%s: %d su %d" % [cm.encounter.get("name", "Nemici"), alive, cm.enemies.size()]
	if not cm.enemies.is_empty():
		var e: Dictionary = cm.enemies[0]
		enemy_label.text += " · Lv%d · ATK %d · DEF %d" % [e["level"], e["attack"], e["defense"]]
	_refresh_prompt()
	barrage_label.text = "💥 Sbarramento: %s" % ("PRONTO" if cm.barrage_cooldown <= 0.0
		else "ricarica %.1f s" % cm.barrage_cooldown)
	shield_label.text = "🛡 Scudi (S): %.1f s" % cm.shield_reserve
	for i in _shield_buttons.size():
		var nav: Dictionary = cm.navicelle[i]
		var btn := _shield_buttons[i]
		btn.text = "%s %d/%d" % [nav["pilot"].name, nav["hp"], nav["max_hp"]]
		btn.set_pressed_no_signal(nav.get("shield", false))
		btn.disabled = nav["hp"] <= 0
	for cmd in _stance_buttons:
		_stance_buttons[cmd].set_pressed_no_signal(cmd == cm.stance)
	arena.queue_redraw()


func _log_volley(result: Dictionary) -> void:
	var text := "Raffica (%s): inflitti %d, subiti %d" % [STANCE_NAMES.get(combat_manager.stance, ""), result["dealt"], result["taken"]]
	if not result["breakdowns"].is_empty():
		text += " — " + " ".join(result["breakdowns"])
	elif not result["refused"].is_empty():
		text += " — %s rifiuta l'ordine: \"Non attacco, è troppo pericoloso!\"" % ", ".join(result["refused"])
	elif result["initiative"]:
		text += " — Iniziativa: nessuna risposta nemica"
	elif result["cold"]:
		text += " — Armi non ancora cariche"
	if result.get("phased", 0) > 0:
		text += " — ⚛ Sfasamento: %d colpi nemici attraversano le navicelle" % result["phased"]
	log_label.text = text
