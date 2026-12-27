# combat_phase_shooter.gd - Sortita in tempo reale dalla console (GDD §5.2)
# Le navicelle volano e sparano da sole a ogni raffica; dalla console il giocatore mira
# il Fuoco di sbarramento (clic sul campo, o Spazio per il gruppo più fitto), alza gli
# scudi (S per la navicella più malridotta) e cambia l'assetto (1-5). Pausa con P. Con il
# Pilota automatico decide il computer di bordo. Negli scontri rapidi (FightPlan) si dà
# solo un ordine e la Sortita va da sola, veloce.
extends Control

## La chiusura della Sortita è finita: si può passare alla fase dopo
signal farewell_done

const TACTICAL_COMMANDS := ["attacca", "concentra_fuoco", "difendi", "copri", "ritirata"]
const STANCE_NAMES := {
	"attacca": "Attacca", "concentra_fuoco": "Concentra fuoco", "difendi": "Difendi",
	"copri": "Copri", "ritirata": "Ritirata",
}
const STANCE_SHORT := { "concentra_fuoco": "Concentra" }

const QUICK_SPEED := 5.0

var combat_manager: CombatManager
var paused := false
var prompt: KeyPrompt
var order_card: OrderCard
var order_id := "metodo"       # ordine dello scontro rapido
var _volleys := 0
var _stance_buttons := {}
var _shield_full := 0.1        # la riserva degli scudi all'inizio
var _cards: Array[ShipCard] = []
## Istruzioni prima della fase: finché sono aperte la Sortita è ferma
var briefing: PhaseBriefing
var _farewell := false         # si guarda la chiusura mentre la fase dopo aspetta

@onready var arena: SortieArena = %Arena
@onready var enemy_label: Label = %EnemyLabel
@onready var barrage_label: Label = %BarrageLabel
@onready var shields_box: HBoxContainer = %ShieldsBox
@onready var shield_label: Label = %ShieldLabel
@onready var shield_bar: ProgressBar = %ShieldBar
@onready var barrage_button: Button = %BarrageButton
@onready var barrage_bar: ProgressBar = %BarrageBar
@onready var stance_label: Label = %StanceLabel
@onready var commands_container: HBoxContainer = %CommandsContainer
@onready var log_label: Label = %LogLabel
@onready var pause_button: Button = %PauseButton
@onready var auto_check: CheckButton = %AutoCheck
@onready var console: PanelContainer = %Console
@onready var title_label: Label = %Title


func _enter_tree() -> void:
	theme = CombatLook.theme()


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
		btn.text = "%d %s" % [i + 1, STANCE_SHORT.get(cmd, STANCE_NAMES[cmd])]
		btn.focus_mode = Control.FOCUS_NONE
		btn.tooltip_text = "%s: fuoco ×%.1f, danni subiti ×%.1f" % ([STANCE_NAMES[cmd]] + CombatManager.SHOOTER_COMMANDS[cmd])
		btn.custom_minimum_size = Vector2(80, 84)
		btn.icon = CombatLook.icon(cmd)
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		btn.add_theme_constant_override("icon_max_width", 36)
		btn.add_theme_font_size_override("font_size", 14)
		btn.pressed.connect(_set_stance.bind(cmd))
		commands_container.add_child(btn)
		_stance_buttons[cmd] = btn
	barrage_button.icon = CombatLook.icon("sbarramento")
	barrage_button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	barrage_button.add_theme_constant_override("icon_max_width", 48)
	barrage_button.pressed.connect(_fire_best)
	barrage_label.add_theme_font_override("font", CombatLook.DISPLAY)
	barrage_label.add_theme_font_size_override("font_size", 18)
	CombatLook.thin_bar(barrage_bar, UiPalette.YELLOW)
	CombatLook.thin_bar(shield_bar, Color("#46b8e8"))


func set_combat_manager(cm: CombatManager) -> void:
	combat_manager = cm
	arena.combat_manager = cm
	auto_check.button_pressed = cm.sortie_auto
	log_label.text = cm.scramble_message
	if cm.plan != null and not cm.plan.boss:
		title_label.text = "SORTITA — Solo un'avanguardia"
	for i in cm.navicelle.size():
		var card := ShipCard.create(i, cm.navicelle[i]["pilot"])
		card.pressed.connect(_on_shield_pressed.bind(i))
		shields_box.add_child(card)
		_cards.append(card)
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
	if combat_manager == null or paused or _briefing_open():
		return
	if combat_manager.current_phase != CombatManager.CombatPhase.SHOOTER:
		_refresh_cards()          # Sortita finita: gli ultimi colpi arrivano
		if _farewell and (arena.stage == null or arena.stage.ending_time() >= SortieStage.ENDING_SECONDS):
			_end_farewell()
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


## La Sortita è finita e la fase dopo aspetta sotto: ultime esplosioni, poi farewell_done.
func play_farewell() -> void:
	_farewell = true
	prompt.show_prompt("SPAZIO", "Avanti")
	mouse_filter = Control.MOUSE_FILTER_STOP


func _end_farewell() -> void:
	if _farewell:
		_farewell = false
		farewell_done.emit()


func _briefing_open() -> bool:
	return (briefing != null and briefing.is_open()) or (order_card != null and order_card.is_open())


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo or _briefing_open():
		return
	var key: int = event.keycode
	if _farewell:
		if key in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
			_end_farewell()
		get_viewport().set_input_as_handled()
		return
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
	pause_button.text = "Riprendi (P)" if paused else "Pausa (P)"
	if arena.stage != null:
		arena.stage.frozen = paused


## Spazio: lo sbarramento sul gruppo di nemici più fitto.
func _fire_best() -> void:
	_end_farewell()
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
		if command != combat_manager.stance:
			Audio.play("assetto")
		combat_manager.set_stance(command)
	_refresh()


func _on_shield_pressed(index: int) -> void:
	if combat_manager != null and not combat_manager.toggle_shield(index):
		log_label.text = "Scudi esauriti: niente più protezione per questa Sortita"
		Audio.play("errore")
	elif combat_manager != null and combat_manager.navicelle[index].get("shield", false):
		Audio.play("scudo_su")
	_refresh()


func _on_barrage_requested(pos: Vector2) -> void:
	if _farewell:
		_end_farewell()
		return
	if combat_manager == null or paused or _briefing_open() \
			or combat_manager.current_phase != CombatManager.CombatPhase.SHOOTER:
		return
	var shot := combat_manager.fire_barrage(pos)
	if shot.is_empty():
		log_label.text = "Sbarramento in ricarica"
		Audio.play("errore")
		return
	log_label.text = "Sbarramento: nessun nemico in quel punto" if shot["hits"] == 0 \
		else "Sbarramento: %d %s, %d danni" % [shot["hits"], "nemico colpito" if shot["hits"] == 1 else "nemici colpiti", shot["dealt"]]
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
	arena.aiming = not cm.sortie_auto and not _is_quick()
	var ready := cm.barrage_cooldown <= 0.0
	barrage_label.text = "PRONTO\nSpazio" if ready else "Ricarica\n%.1f s" % cm.barrage_cooldown
	barrage_button.disabled = not ready
	barrage_bar.value = 1.0 - cm.barrage_cooldown / CombatManager.BARRAGE_COOLDOWN
	_shield_full = maxf(_shield_full, cm.shield_reserve)
	shield_bar.value = cm.shield_reserve / maxf(_shield_full, 0.1)
	shield_label.text = "%.1f s" % cm.shield_reserve
	_refresh_cards()
	for cmd in _stance_buttons:
		_stance_buttons[cmd].set_pressed_no_signal(cmd == cm.stance)
	var mods: Array = CombatManager.SHOOTER_COMMANDS.get(cm.stance, [1.0, 1.0])
	stance_label.text = "fuoco ×%s · danni ×%s" % [_times(mods[0]), _times(mods[1])]


func _refresh_cards() -> void:
	for i in _cards.size():
		var nav: Dictionary = combat_manager.navicelle[i]
		_cards[i].refresh(nav, arena.stage.shown_hp(i) if arena.stage != null else nav["hp"])


func _times(value: float) -> String:
	return ("%.1f" % value).replace(".", ",").trim_suffix(",0")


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
		text += " — Sfasamento: %d colpi nemici attraversano le navicelle" % result["phased"]
	log_label.text = text
