# combat_phase_shooter.gd - La Sortita (GDD §5.2)
# Negli scontri che contano la gioca il giocatore, ai comandi di una navicella: la partita
# e la plancia stanno in SortiePlay. Negli scontri rapidi (FightPlan) si dà solo un ordine
# e le navicelle combattono da sole, a raffiche, nella scena di SortieArena.
extends Control

## La chiusura della Sortita è finita: si può passare alla fase dopo
signal farewell_done

const QUICK_SPEED := 5.0

var combat_manager: CombatManager
var paused := false
var play: SortiePlay           # la Sortita da giocare (null negli scontri rapidi)
var prompt: KeyPrompt
var order_card: OrderCard
var order_id := "metodo"       # ordine dello scontro rapido
var _volleys := 0
## Istruzioni prima della fase: finché sono aperte la Sortita è ferma
var briefing: PhaseBriefing
var _farewell := false         # si guarda la chiusura mentre la fase dopo aspetta

@onready var arena: SortieArena = %Arena
@onready var enemy_label: Label = %EnemyLabel
@onready var pause_button: Button = %PauseButton
@onready var auto_check: CheckButton = %AutoCheck
@onready var title_label: Label = %Title


func _enter_tree() -> void:
	theme = CombatLook.theme()


func _ready() -> void:
	prompt = KeyPrompt.new()
	prompt.pressed.connect(_end_farewell)
	$VBox.add_child(prompt)
	$VBox.move_child(prompt, arena.get_index() + 1)
	pause_button.pressed.connect(_toggle_pause)
	auto_check.toggled.connect(func(on): if combat_manager != null: combat_manager.sortie_auto = on)


func set_combat_manager(cm: CombatManager) -> void:
	combat_manager = cm
	auto_check.button_pressed = cm.sortie_auto
	if cm.plan != null and not cm.plan.boss:
		title_label.text = "SORTITA — Solo un'avanguardia"
	var bar := pause_button.get_parent()
	bar.add_child(UiSettings.make_speed_button())
	bar.add_child(PhaseBriefing.make_help_button(
		func(): briefing.show_phase(CombatBriefings.SORTITA, combat_manager, true)))
	briefing = PhaseBriefing.create(self)
	if _is_quick():
		cm.sortie_auto = true
		arena.combat_manager = cm
		arena.aiming = false
		arena.mouse_default_cursor_shape = Control.CURSOR_ARROW
		order_card = OrderCard.create(self)
		order_card.chosen.connect(_on_order)
		order_card.full_requested.connect(_play_in_full)
		var robot: RobotData = GameState.robot
		order_card.ask("SCONTRO RAPIDO — %s Lv%d" % [cm.encounter.get("name", "Nemici"), cm.encounter.get("level", 1)],
			("%s Un nemico comune: dai un ordine per la Sortita, poi unisci tu il Robot.\nRobot: %d HP su %d." % [
				cm.scramble_message, robot.hp, robot.max_hp]).strip_edges(),
			OrderCard.suggestion(float(robot.hp) / maxi(robot.max_hp, 1)), true)
	elif not cm.navicelle.is_empty() and not cm.enemies.is_empty():
		_start_play()
		briefing.show_all(CombatBriefings.pages(cm, CombatBriefings.NEW_SHIPS if cm.encounter.get("fresh", false) else CombatBriefings.SORTITA), cm)
	LiveBadge.attach(bar, cm, func(): briefing.show_phase(CombatBriefings.LIVE, combat_manager, true))
	_refresh()


## Mette al posto dell'arena la Sortita da giocare.
func _start_play() -> void:
	play = SortiePlay.new()
	$VBox.add_child(play)
	$VBox.move_child(play, arena.get_index())
	arena.visible = false
	prompt.visible = false
	play.prompt.pressed.connect(_end_farewell)
	play.setup(combat_manager)
	move_child(briefing, -1)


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
	_start_play()
	briefing.show_phase(CombatBriefings.SORTITA, combat_manager)
	_refresh()


func _process(delta: float) -> void:
	if combat_manager == null or paused or _briefing_open():
		return
	if combat_manager.current_phase != CombatManager.CombatPhase.SHOOTER:
		if _farewell and _closed_for(SortieStage.ENDING_SECONDS):
			_end_farewell()
		return
	if play != null:
		play.advance(delta * UiSettings.combat_time_scale())
	else:
		var result := combat_manager.sortie_step(delta * QUICK_SPEED)
		if result.has("dealt"):
			_volleys += 1
			var stances: Array = FightPlan.ORDERS[order_id]["stances"]
			combat_manager.set_stance(stances[_volleys % stances.size()])
	if combat_manager.current_phase == CombatManager.CombatPhase.SHOOTER:
		_refresh()


## La Sortita è finita e la fase dopo aspetta sotto: ultime esplosioni, poi farewell_done.
func play_farewell() -> void:
	_farewell = true
	(play.prompt if play != null else prompt).show_prompt("SPAZIO", "Avanti")
	mouse_filter = Control.MOUSE_FILTER_STOP


## La scena di chiusura dura da almeno questi secondi (o non c'è niente da guardare).
func _closed_for(seconds: float) -> bool:
	var stage: SortieStage = play.stage if play != null else arena.stage
	return stage == null or (play != null and play.game.stage != SortieGame.Stage.OVER) or stage.ending_time() >= seconds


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
		# Lo Spazio si sta ancora tenendo premuto per sparare: vale solo dopo un attimo
		if key in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER] and (play == null or _closed_for(0.8)):
			_end_farewell()
	elif key == KEY_P:
		_toggle_pause()
	elif play == null or paused or not play.handle_key(key):
		return
	get_viewport().set_input_as_handled()


func _toggle_pause() -> void:
	paused = not paused
	pause_button.text = "Riprendi (P)" if paused else "Pausa (P)"
	if arena.stage != null:
		arena.stage.frozen = paused
	if play != null:
		play.set_paused(paused)


func _refresh() -> void:
	if combat_manager == null:
		return
	var cm := combat_manager
	auto_check.visible = not _is_quick()
	enemy_label.text = "%s · livello %d" % ["Flotta dell'Imperatore" if StoryManager.fight() == StoryManager.Fight.FINAL else cm.encounter.get("name", "Nemici"),
		cm.encounter.get("level", 1)]
	if play != null:
		play.refresh_prompt()
		return
	var alive := cm.enemies.filter(func(e): return e["hp"] > 0).size()
	enemy_label.text += " · ne restano %d su %d" % [alive, cm.enemies.size()]
	prompt.show_prompt("", "%s — i Piloti combattono da soli" % FightPlan.ORDERS[order_id]["name"])
