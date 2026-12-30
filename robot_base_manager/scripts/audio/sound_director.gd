class_name SoundDirector
extends Node
## Sceglie musica e rumori di fondo della partita guardando che cosa succede nella base: calma,
## allarme, combattimento, racconto, resoconto. Fa suonare anche la sirena e gli ultimi secondi.

const EVERY := 0.2
## Brani della base per Atto (Audio.rotate_music)
const BASE_TRACKS := [["base_calma", "base_officina"], ["base_officina", "base_calma"], ["base_ombre", "base_officina"]]
const AMBIENCES := {
	GameData.BaseType.MONTAGNA: "montagna", GameData.BaseType.SOTTOMARINO: "sottomarino", GameData.BaseType.GEOFRONT: "geofront",
	GameData.BaseType.STAZIONE_SPAZIALE: "stazione", GameData.BaseType.FORTEZZA_ITINERANTE: "fortezza",
}
## Sotto questi secondi l'allarme fa il conto alla rovescia
const LAST_SECONDS := 15

var view: Node                 # la schermata della base (base_view.gd)
var _left := 0.0
var _was_alarm := false
var _tick := 0.0
var _rumble := 0.0


func _init(base_view: Node) -> void:
	view = base_view
	name = "SoundDirector"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_was_alarm = WorldManager.is_active() and WorldManager.is_alarm()
	direct()


func _exit_tree() -> void:
	Audio.ambience("")


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		_left = EVERY
		direct()
	_count_down(delta)
	_drill(delta)


## La musica giusta per questo momento; "base" = i brani della base, "" = silenzio.
func wanted() -> String:
	if view.game_over_dialog.visible or view._closing_view != null or view.fight_report.is_open():
		return ""            # parlano le esplosioni, poi la fanfara del resoconto
	if view.story_overlay.visible or view.assault_panel.is_open():
		return "storia"
	if view._combat_view != null:
		match view.combat_manager.current_phase:
			CombatManager.CombatPhase.SHOOTER:
				return "sortita"
			CombatManager.CombatPhase.DOCKING:
				return "aggancio"
			CombatManager.CombatPhase.ROBOT:
				if view.combat_manager.is_falling():
					return ""            # l'Imperatore è a terra: silenzio, finché non si rialza
				if view.combat_manager.is_second_form():
					return "imperatore"
				return "boss_finale" if StoryManager.fight() in [StoryManager.Fight.DUEL, StoryManager.Fight.FINAL] else "boss"
		return ""
	if (WorldManager.is_active() and WorldManager.is_alarm()) or RaidManager.inside():
		return "allarme"
	return "base"


func direct() -> void:
	var track := wanted()
	if track == "base":
		Audio.rotate_music(BASE_TRACKS[clampi(int(GameState.story.get("act", 1)) - 1, 0, 2)])
	elif not (track == "" and Audio.jingle_playing()):
		Audio.music(track, 0.6 if view._combat_view != null else 1.2)
	var away: bool = view._combat_view != null or track == ""       # in battaglia, o mentre si guarda com'è finita
	Audio.ambience("" if away else AMBIENCES.get(GameState.base_type, ""))
	var alarm: bool = WorldManager.is_active() and WorldManager.is_alarm()
	if alarm and not _was_alarm:
		Audio.play("sirena")
		Audio.say(_watchman(), "allarme", 1.4)
	_was_alarm = alarm


## Chi dà l'allarme: chi sta di guardia, altrimenti il primo che capita.
func _watchman() -> StaffData:
	for s: StaffData in GameState.staff:
		if s.role == StaffData.Role.ADDETTO_SICUREZZA:
			return s
	return GameState.staff[0] if not GameState.staff.is_empty() else null


## La trivella di un'incursione: si sente ogni pochi secondi, sempre più forte.
func _drill(delta: float) -> void:
	if not RaidManager.coming() or view._combat_view != null or view.time_paused or get_tree().paused:
		return
	_rumble -= delta
	if _rumble <= 0.0:
		_rumble = 3.2
		var far: float = GameState.raid["left"] / GameState.raid["total"]
		Audio.play("trivella", -12.0 * far)


func _count_down(delta: float) -> void:
	if not _was_alarm or view._combat_view != null or view.time_paused or get_tree().paused or not WorldManager.is_alarm():
		return
	if GameState.attack["countdown"] * ResourceManager.BASE_PRODUCTION_INTERVAL > LAST_SECONDS:
		return
	_tick -= delta
	if _tick <= 0.0:
		_tick = 1.0
		Audio.play("conto")
