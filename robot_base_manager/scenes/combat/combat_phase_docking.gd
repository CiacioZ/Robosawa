# combat_phase_docking.gd - Aggancio tra Sortita e Boss (GDD §3.1-3.3)
# Un minigioco per archetipo: Docking del Pilder (Titano), Sincronia (Squadra),
# Build-Up (Modulare). Il risultato (0-1 per statistica) vale ±15% sulle statistiche del
# Robot contro il Boss; "Automatico" chiude col risultato medio.
extends Control

const TITLES := {
	GameData.RobotArchetype.TITANO_SOLITARIO: "AGGANCIO — Docking del Pilder",
	GameData.RobotArchetype.SQUADRA_COMBINATA: "AGGANCIO — Sincronia dei Piloti",
	GameData.RobotArchetype.MODULARE_MAGNETICO: "AGGANCIO — Build-Up dei componenti",
}
const HELP := {
	GameData.RobotArchetype.TITANO_SOLITARIO: "←/→ allinea il Pilder all'aggancio che ondeggia; Spazio o clic per agganciare quando è nella zona in basso. Precisione = Attacco e Difesa contro il Boss.",
	GameData.RobotArchetype.SQUADRA_COMBINATA: "Clicca una barra (o premi il suo numero) per riportarla nella fascia verde. Tieni tutta la squadra in sintonia per 8 secondi: Attacco, Difesa e Velocità contro il Boss.",
	GameData.RobotArchetype.MODULARE_MAGNETICO: "Mira col mouse e clicca per lanciare: più lontano punti, più forte lanci. Braccia = Attacco, gambe = Difesa e Velocità; ogni pezzo mancato va ricostruito con le Leghe (%d a questo livello).",
}

var combat_manager: CombatManager
var game: RefCounted
var _rng := RandomNumberGenerator.new()
## Istruzioni prima della fase: finché sono aperte il minigioco è fermo
var briefing: PhaseBriefing

@onready var arena: DockingArena = %Arena
@onready var title_label: Label = %Title
@onready var help_label: Label = %HelpLabel
@onready var status_label: Label = %StatusLabel
@onready var continue_button: Button = %ContinueButton
@onready var auto_button: Button = %AutoButton


func _ready() -> void:
	_rng.randomize()
	arena.clicked.connect(_on_arena_clicked)
	continue_button.pressed.connect(_finish)
	auto_button.pressed.connect(_auto)
	continue_button.visible = false


func set_combat_manager(cm: CombatManager) -> void:
	combat_manager = cm
	game = create_game(cm, _rng)
	arena.game = game
	arena.combat_pilots = cm.navicelle.map(func(n): return n["pilot"])
	title_label.text = TITLES[GameState.robot_archetype]
	help_label.text = HELP[GameState.robot_archetype]
	if game is BuildUpGame:
		help_label.text = help_label.text % cm.piece_cost()
	_refresh()
	auto_button.get_parent().add_child(PhaseBriefing.make_help_button(
		func(): briefing.show_phase(CombatBriefings.AGGANCIO, combat_manager, true)))
	briefing = PhaseBriefing.create(self)
	briefing.show_phase(CombatBriefings.AGGANCIO, cm)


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
				if s.role == StaffData.Role.TECNICO_HANGAR and room != null and room.type == RoomData.RoomType.HANGAR:
					technicians.append(s)
			var build := BuildUpGame.new()
			build.setup(technicians, rng)
			return build
	var dock := DockingGame.new()
	dock.setup(pilots[0] if not pilots.is_empty() else null, cm.launched_cold, rng)
	return dock


func _briefing_open() -> bool:
	return briefing != null and briefing.is_open()


func _process(delta: float) -> void:
	if game == null or game.finished or _briefing_open():
		return
	if game is DockingGame:
		game.steer(int(Input.is_action_pressed("ui_right")) - int(Input.is_action_pressed("ui_left")))
	game.step(delta)
	_refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo or game == null or _briefing_open():
		return
	if game.finished:
		if event.keycode in [KEY_ENTER, KEY_SPACE, KEY_KP_ENTER]:
			_finish()
			get_viewport().set_input_as_handled()
		return
	if game is DockingGame and event.keycode == KEY_SPACE:
		game.dock()
	elif game is SyncGame and event.keycode >= KEY_1 and event.keycode <= KEY_9:
		game.push(event.keycode - KEY_1)
	else:
		return
	_refresh()
	get_viewport().set_input_as_handled()


func _on_arena_clicked(pos: Vector2) -> void:
	if game == null or game.finished or _briefing_open():
		return
	if game is DockingGame:
		game.dock()
	elif game is SyncGame:
		game.push(clampi(int(pos.x * game.values.size()), 0, game.values.size() - 1))
	elif game is BuildUpGame:
		var aim := DockingArena.aim_from(pos)
		game.launch(aim.x, aim.y)
	_refresh()


func _refresh() -> void:
	arena.queue_redraw()
	if game == null:
		return
	if game is DockingGame:
		status_label.text = game.message if game.message != "" else ("In zona: aggancia!" if game.in_zone() else "Discesa in corso…")
	elif game is SyncGame:
		status_label.text = "Sintonia: %d%% · %.1f s" % [int(round(game.score() * 100)), maxf(SyncGame.DURATION - game.time, 0.0)]
	elif game is BuildUpGame:
		var next: String = game.current_piece()
		var parts: Array[String] = []
		if game.message != "":
			parts.append(game.message)
		if next != "":
			parts.append("Prossimo: %s (%.0f s per lanciarlo)" % [next, maxf(BuildUpGame.LAUNCH_SECONDS - game._wait, 0.0)])
		status_label.text = "  ·  ".join(parts)
	if game.finished and not continue_button.visible:
		var effect := CombatManager.docking_multipliers(game.result())
		status_label.text += "  →  ATK ×%.2f · DEF ×%.2f · VEL ×%.2f" % [effect["attacco"], effect["difesa"], effect["velocita"]]
		continue_button.visible = true
		continue_button.grab_focus()


func _finish() -> void:
	if combat_manager != null and game != null:
		combat_manager.finish_docking(game.result())


func _auto() -> void:
	if combat_manager != null:
		combat_manager.finish_docking(CombatManager.auto_docking_result())
