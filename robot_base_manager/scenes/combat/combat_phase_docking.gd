# combat_phase_docking.gd - Aggancio tra Sortita e Boss (GDD §3.1-3.3)
# Un minigioco per archetipo: Docking del Pilder (Titano), Sincronia (Squadra),
# Build-Up (Modulare). Il risultato (0-1 per statistica) vale ±15% sulle statistiche del
# Robot contro il Boss; "Automatico" chiude col risultato medio.
extends Control

const TITLES := {
	GameData.RobotArchetype.TITANO_SOLITARIO: "AGGANCIO — Il Pilder nella testa del Titano",
	GameData.RobotArchetype.SQUADRA_COMBINATA: "AGGANCIO — La Squadra in sintonia",
	GameData.RobotArchetype.MODULARE_MAGNETICO: "AGGANCIO — Braccia e gambe dalla catapulta",
}
const HELP := {
	GameData.RobotArchetype.TITANO_SOLITARIO: "Frecce sinistra e destra per restare sopra la testa del Robot, poi Spazio o clic sotto la linea gialla. Più sei centrato, più il Robot è forte.",
	GameData.RobotArchetype.SQUADRA_COMBINATA: "Tieni ogni navicella dentro il suo anello per 10 secondi. Clicca quella che scappa, premi il suo numero, o Spazio per la più lontana.",
	GameData.RobotArchetype.MODULARE_MAGNETICO: "Mira col mouse: più lontano punti, più forte lanci. Le braccia danno Attacco, le gambe Difesa e Velocità. Ogni pezzo perso costa %d Leghe.",
}

var combat_manager: CombatManager
var game: RefCounted
var paused := false
var prompt: KeyPrompt
var pause_button: Button
var _rng := RandomNumberGenerator.new()
## Istruzioni prima della fase: finché sono aperte il minigioco è fermo
var briefing: PhaseBriefing
var gauges := {}               # statistica → BonusGauge

@onready var arena: DockingArena = %Arena
@onready var title_label: Label = %Title
@onready var help_label: Label = %HelpLabel
@onready var status_label: Label = %StatusLabel
@onready var continue_button: Button = %ContinueButton
@onready var auto_button: Button = %AutoButton
@onready var gauges_box: HBoxContainer = %Gauges


func _enter_tree() -> void:
	theme = CombatLook.theme()


func _ready() -> void:
	_rng.randomize()
	arena.clicked.connect(_on_arena_clicked)
	continue_button.pressed.connect(_finish)
	auto_button.pressed.connect(_auto)
	continue_button.visible = false
	for stat in ["attacco", "difesa", "velocita"]:
		gauges[stat] = BonusGauge.create({ "velocita": "Velocità" }.get(stat, stat.capitalize()))
		gauges_box.add_child(gauges[stat])
	prompt = KeyPrompt.new()
	prompt.pressed.connect(_main_action)
	$VBox.add_child(prompt)
	$VBox.move_child(prompt, arena.get_index() + 1)
	pause_button = Button.new()
	pause_button.text = "Pausa (P)"
	pause_button.focus_mode = Control.FOCUS_NONE
	pause_button.pressed.connect(_toggle_pause)
	auto_button.get_parent().add_child(pause_button)
	auto_button.get_parent().add_child(UiSettings.make_speed_button())


func set_combat_manager(cm: CombatManager) -> void:
	combat_manager = cm
	game = create_game(cm, _rng)
	arena.combat_pilots = cm.navicelle.map(func(n): return n["pilot"])
	arena.game = game
	title_label.text = TITLES[GameState.robot_archetype]
	help_label.text = HELP[GameState.robot_archetype]
	if game is BuildUpGame:
		help_label.text = help_label.text % cm.piece_cost()
		title_label.text = launch_title(cm)
		if game.from_ship:
			help_label.text += " Il primo che manchi, la navicella lo riprende."
		elif game.far:
			help_label.text += " Siamo lontani: il campo è più stretto e la mira si vede meno."
		if cm.pieces_sunk > 0:
			help_label.text += " La navicella di supporto è caduta coi suoi pezzi: ne partono altri dalla base."
	_refresh()
	auto_button.get_parent().add_child(PhaseBriefing.make_help_button(
		func(): briefing.show_phase(CombatBriefings.AGGANCIO, combat_manager, true)))
	briefing = PhaseBriefing.create(self)
	LiveBadge.attach(auto_button.get_parent(), cm, func(): briefing.show_phase(CombatBriefings.LIVE, combat_manager, true))
	# Negli scontri rapidi si va subito al sodo: le istruzioni restano nel pulsante
	if cm.plan == null or not cm.plan.quick:
		briefing.show_phase(CombatBriefings.AGGANCIO, cm)


## Il Modulare: da dove arrivano i pezzi.
static func launch_title(cm: CombatManager) -> String:
	if cm.launcher == SupportShip.SHIP:
		return "AGGANCIO — Braccia e gambe dalla navicella di supporto"
	return "AGGANCIO — Lancio lungo dalla catapulta" if SupportShip.is_far() else TITLES[GameData.RobotArchetype.MODULARE_MAGNETICO]


## Il minigioco dell'archetipo, preparato con chi vi partecipa.
static func create_game(cm: CombatManager, rng: RandomNumberGenerator) -> RefCounted:
	var pilots: Array = cm.navicelle.map(func(n): return n["pilot"])
	match GameState.robot_archetype:
		GameData.RobotArchetype.SQUADRA_COMBINATA:
			var sync := SyncGame.new()
			sync.setup(pilots, rng)
			return sync
		GameData.RobotArchetype.MODULARE_MAGNETICO:
			var technicians := []
			for s in GameState.staff:
				var room: RoomData = GameState.base_graph.nodes.get(s.assigned_room_id)
				if s.role == StaffData.Role.TECNICO_HANGAR and LaunchBays.launches_pieces(room):
					technicians.append(s)
			var build := BuildUpGame.new()
			if cm.launcher == SupportShip.SHIP:
				build.setup_ship(cm.support["pilot"], rng)
			else:
				build.setup(technicians, rng, SupportShip.is_far())
			return build
	var dock := DockingGame.new()
	dock.setup(pilots[0] if not pilots.is_empty() else null, cm.launched_cold, rng)
	return dock


func _briefing_open() -> bool:
	return briefing != null and briefing.is_open()


func _process(delta: float) -> void:
	if game == null or game.finished or paused or _briefing_open():
		return
	if game is DockingGame:
		game.steer(int(Input.is_action_pressed("ui_right")) - int(Input.is_action_pressed("ui_left")))
	game.step(delta * UiSettings.combat_time_scale())
	_refresh()


func _toggle_pause() -> void:
	paused = not paused
	pause_button.text = "Riprendi (P)" if paused else "Pausa (P)"
	if arena.stage != null:
		arena.stage.frozen = paused


## Spazio: aggancia (Titano), riporta al centro il cerchio più lontano (Squadra), lancia il
## pezzo verso il mouse (Modulare); a gioco finito, si va dal Boss.
func _main_action() -> void:
	if game == null or paused or _briefing_open():
		return
	if game.finished:
		_finish()
		return
	if game is DockingGame:
		game.dock()
	elif game is SyncGame:
		game.push(_farthest_ring(game))
	elif game is BuildUpGame and arena.mouse.x >= 0.0:
		var aim := DockingArena.aim_from(arena.mouse, game.launcher)
		game.launch(aim.x, aim.y)
	_refresh()


static func _farthest_ring(sync: SyncGame) -> int:
	var best := 0
	for i in sync.values.size():
		if absf(sync.values[i]) > absf(sync.values[best]):
			best = i
	return best


## Il suggerimento del momento per il minigioco in corso.
func _refresh_prompt() -> void:
	if game.finished:
		prompt.show_prompt("SPAZIO", "Al Boss!")
	elif game is DockingGame:
		var offset: float = game.pilder.x - game.port_x()
		if game.in_zone() and absf(offset) <= game.tolerance:
			prompt.show_prompt("SPAZIO", "ORA! Aggancia", true)
		elif absf(offset) > game.tolerance:
			prompt.show_prompt("→" if offset < 0.0 else "←", "Allinea il Pilder con la testa del Robot", game.in_zone())
		else:
			prompt.show_prompt("", "Allineato: seguilo, si aggancia sotto la linea gialla")
	elif game is SyncGame:
		var far := _farthest_ring(game)
		if game.in_band(far):
			prompt.show_prompt("", "Squadra in sintonia: tieni d'occhio gli anelli")
		else:
			prompt.show_prompt("SPAZIO", "%s è fuori dal suo anello: riportalo dentro" % game.names[far], true)
	elif game is BuildUpGame:
		if game.projectile.is_empty():
			prompt.show_prompt("CLIC", "Mira col mouse e lancia: %s" % game.current_piece(), false)
		else:
			prompt.show_prompt("", "Pezzo in volo…")


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo or game == null or _briefing_open():
		return
	if event.keycode == KEY_P:
		_toggle_pause()
	elif event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		_main_action()
	elif paused or game.finished:
		return
	elif game is SyncGame and event.keycode >= KEY_1 and event.keycode <= KEY_9:
		game.push(event.keycode - KEY_1)
	else:
		return
	_refresh()
	get_viewport().set_input_as_handled()


func _on_arena_clicked(pos: Vector2) -> void:
	if game == null or game.finished or paused or _briefing_open():
		return
	if game is DockingGame:
		game.dock()
	elif game is SyncGame:
		game.push(clampi(int(pos.x * game.values.size()), 0, game.values.size() - 1))
	elif game is BuildUpGame:
		var aim := DockingArena.aim_from(pos, game.launcher)
		game.launch(aim.x, aim.y)
	_refresh()


func _refresh() -> void:
	if game == null:
		return
	_refresh_prompt()
	if game is DockingGame:
		status_label.text = game.message if game.message != "" else ("In zona: aggancia!" if game.in_zone() else "Il Pilder scende verso la vasca di lancio")
	elif game is SyncGame and game.finished:
		status_label.text = "Squadra unita: in sintonia per il %d%% del tempo" % int(round(game.score() * 100))
	elif game is BuildUpGame and game.finished:
		var lost: int = game.missed
		status_label.text = "Tutti i pezzi al loro posto!" if lost == 0 else "%s: %d Leghe per ricostruire" % [
			"Un pezzo perso" if lost == 1 else "%d pezzi persi" % lost, lost * combat_manager.piece_cost()]
	elif game is SyncGame:
		status_label.text = "Sintonia %d%% · ancora %.1f s" % [int(round(game.score() * 100)), maxf(SyncGame.DURATION - game.time, 0.0)]
	elif game is BuildUpGame:
		var next: String = game.current_piece()
		var parts: Array[String] = []
		if game.message != "":
			parts.append(game.message)
		if next != "":
			parts.append("Prossimo: %s (%.0f s per lanciarlo)" % [next, maxf(BuildUpGame.LAUNCH_SECONDS - game._wait, 0.0)])
		status_label.text = "  ·  ".join(parts)
	var effect := CombatManager.docking_multipliers(_projected())
	for stat in gauges:
		gauges[stat].value = effect[stat] - 1.0
		gauges[stat].sure = game.finished
	help_label.visible = not game.finished
	continue_button.visible = game.finished


## Il risultato definitivo, o quello che si otterrebbe adesso.
func _projected() -> Dictionary:
	if game is DockingGame and not game.finished:
		var now: float = clampf(1.0 - absf(game.pilder.x - game.port_x()) / (3.0 * game.tolerance), 0.0, 1.0)
		return { "attacco": now, "difesa": now, "velocita": 0.5 }
	if game is SyncGame and game.time <= 0.0:
		return _average()
	return game.result()


func _finish() -> void:
	if combat_manager != null and game != null:
		combat_manager.finish_docking(game.result())


func _auto() -> void:
	if combat_manager != null:
		combat_manager.finish_docking(_average())


## Quello che verrebbe fuori col Pilota automatico.
func _average() -> Dictionary:
	return CombatManager.auto_docking_result(combat_manager.launcher, SupportShip.is_far())
