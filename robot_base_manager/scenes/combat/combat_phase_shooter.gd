# combat_phase_shooter.gd - Sortita in tempo reale dalla console (GDD §5.2)
# Le navicelle volano e sparano da sole a ogni raffica; dalla console il giocatore mira
# il Fuoco di sbarramento (clic sul campo), alza gli scudi delle navicelle e cambia
# l'assetto. Pausa con Spazio, assetti con i tasti 1-5. Con il Pilota automatico decide
# il computer di bordo.
extends Control

const TACTICAL_COMMANDS := ["attacca", "concentra_fuoco", "difendi", "copri", "ritirata"]
const STANCE_NAMES := {
	"attacca": "Attacca", "concentra_fuoco": "Concentra fuoco", "difendi": "Difendi",
	"copri": "Copri", "ritirata": "Ritirata",
}

var combat_manager: CombatManager
var paused := false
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


func _ready() -> void:
	arena.barrage_requested.connect(_on_barrage_requested)
	pause_button.pressed.connect(_toggle_pause)
	auto_check.toggled.connect(func(on): if combat_manager != null: combat_manager.sortie_auto = on)
	for i in TACTICAL_COMMANDS.size():
		var cmd: String = TACTICAL_COMMANDS[i]
		var btn := Button.new()
		btn.toggle_mode = true
		btn.text = "%d %s" % [i + 1, STANCE_NAMES[cmd]]
		btn.tooltip_text = "Fuoco ×%.1f, danni subiti ×%.1f" % CombatManager.SHOOTER_COMMANDS[cmd]
		btn.pressed.connect(_set_stance.bind(cmd))
		commands_container.add_child(btn)
		_stance_buttons[cmd] = btn


func set_combat_manager(cm: CombatManager) -> void:
	combat_manager = cm
	arena.combat_manager = cm
	auto_check.button_pressed = cm.sortie_auto
	log_label.text = cm.scramble_message
	for i in cm.navicelle.size():
		var btn := Button.new()
		btn.toggle_mode = true
		btn.pressed.connect(_on_shield_pressed.bind(i))
		shields_box.add_child(btn)
		_shield_buttons.append(btn)
	_refresh()
	pause_button.get_parent().add_child(PhaseBriefing.make_help_button(
		func(): briefing.show_phase(CombatBriefings.SORTITA, combat_manager, true)))
	briefing = PhaseBriefing.create(self)
	briefing.show_phase(CombatBriefings.SORTITA, cm)


func _process(delta: float) -> void:
	if combat_manager == null or paused or _briefing_open() \
			or combat_manager.current_phase != CombatManager.CombatPhase.SHOOTER:
		return
	var result := combat_manager.sortie_step(delta)
	if result.has("dealt"):
		_log_volley(result)
	if combat_manager.current_phase == CombatManager.CombatPhase.SHOOTER:
		_refresh()


func _briefing_open() -> bool:
	return briefing != null and briefing.is_open()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo or _briefing_open():
		return
	var key: int = event.keycode
	if key == KEY_SPACE:
		_toggle_pause()
	elif key >= KEY_1 and key < KEY_1 + TACTICAL_COMMANDS.size():
		_set_stance(TACTICAL_COMMANDS[key - KEY_1])
	else:
		return
	get_viewport().set_input_as_handled()


func _toggle_pause() -> void:
	paused = not paused
	pause_button.text = "▶ Riprendi" if paused else "⏸ Pausa"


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
	barrage_label.text = "💥 Sbarramento: %s" % ("PRONTO — clic sul campo" if cm.barrage_cooldown <= 0.0
		else "ricarica %.1f s" % cm.barrage_cooldown)
	shield_label.text = "🛡 Scudi: %.1f s" % cm.shield_reserve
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
