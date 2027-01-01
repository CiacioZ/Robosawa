# live_badge.gd - Gli Ascolti della diretta, nella barra in alto dello scontro (2027-01-01)
# Il puntino rosso, la barra da 0 a 100 e, per qualche secondo, l'ultima cosa che li ha fatti salire o
# scendere. Legge CombatManager.live (LiveShow). Cliccandolo si rileggono le regole.
class_name LiveBadge
extends Button

const ON_AIR := Color("#ff3a2a")
const GOOD := Color("#7fe36a")
const BAD := Color("#ff6a4c")
const NOTE_SECONDS := 2.6
const WIDE := 236.0
const TIGHT := 176.0

var combat_manager: CombatManager
var _shown := 0.0              # la barra che insegue gli Ascolti
var _turn := 0                 # l'ultimo cambio già mostrato
var _note_left := 0.0
var _clock := 0.0


## Lo mette nella barra in alto di una fase, accanto al titolo. Null se lo scontro non va in onda.
static func attach(bar: HBoxContainer, cm: CombatManager, briefing: Callable) -> LiveBadge:
	if cm == null or cm.live.is_empty():
		return null
	var badge := LiveBadge.new()
	badge.combat_manager = cm
	badge._shown = cm.live["rating"]
	badge._turn = cm.live["turn"]
	badge.pressed.connect(briefing)
	bar.add_child(badge)
	bar.move_child(badge, 1)
	return badge


func _init() -> void:
	name = "LiveBadge"
	focus_mode = Control.FOCUS_NONE
	for state in ["normal", "hover", "pressed", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	tooltip_text = "Gli Ascolti salgono con un bel colpo di un'arma che non si vedeva da un po', con una buona difesa, se rompi un pezzo del mostro e col Colpo Finale. Calano un po' a ogni scambio, e molto se ripeti la stessa arma."


func _ready() -> void:
	custom_minimum_size = Vector2(TIGHT if get_viewport_rect().size.x < 1180.0 else WIDE, 38)


func _process(delta: float) -> void:
	var live: Dictionary = combat_manager.live
	_clock += delta
	_note_left -= delta
	if live.get("turn", 0) != _turn:
		_turn = live["turn"]
		if live["delta"] != 0.0:
			_note_left = NOTE_SECONDS
			_crowd(live["delta"])
	_shown = move_toward(_shown, live.get("rating", 0.0), delta * 22.0)
	queue_redraw()


## Il pubblico si fa sentire solo quando succede qualcosa.
func _crowd(change: float) -> void:
	var volume := 0.0 if absf(change) >= 12.0 else -4.0
	if change >= 6.0:
		Audio.play("applauso", volume)
	elif change <= -6.0:
		Audio.play("delusione", volume)


## Che cosa si legge a sinistra, sopra la barra: la novità degli ultimi secondi, o che si è in onda.
func words() -> String:
	var live: Dictionary = combat_manager.live
	if not LiveShow.is_on_air(live):
		return "SEGNALE PERSO"
	if _note_left <= 0.0 or live["note"] == "":
		return "IN DIRETTA"
	var change := roundi(live["delta"])
	return "%s%d %s" % ["+" if change > 0 else "−" if change < 0 else "±", absi(change), live["note"]]


func _wide(font: Font, points: int) -> float:
	return font.get_string_size(words(), HORIZONTAL_ALIGNMENT_LEFT, -1, points).x


func _draw() -> void:
	var live: Dictionary = combat_manager.live
	var on := LiveShow.is_on_air(live)
	var font := CombatLook.DISPLAY
	var changed := on and _note_left > 0.0
	var color: Color = ON_AIR if not changed else GOOD if live["delta"] > 0.0 else BAD
	if not on:
		color = Color("#8a98a8")
	draw_style_box(CombatLook.plate(Color("#1a0f16") if on else CombatLook.PLATE, Color(color, 0.9), 7, 2, 0), Rect2(Vector2.ZERO, size))
	# Il puntino che lampeggia
	draw_circle(Vector2(14, 13), 5.0, Color(color, 1.0 if not on or fposmod(_clock, 1.2) < 0.8 else 0.25))
	var percent := "%d%%" % roundi(live.get("rating", 0.0))
	var right := font.get_string_size(percent, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	var space := size.x - right - 40.0
	# Coi caratteri grandi c'è meno posto: finché si legge la novità il numero lascia la riga a lei
	if _wide(font, 14) > space:
		space = size.x - 34.0
	else:
		draw_string(font, Vector2(size.x - right - 9, 19), percent, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color.WHITE if on else color)
	var points := 14
	while points > 10 and _wide(font, points) > space:
		points -= 1
	draw_string(font, Vector2(25, 18), words(), HORIZONTAL_ALIGNMENT_LEFT, space, points, color if changed or not on else UiPalette.CREAM)
	var bar := Rect2(9, 25, size.x - 18, 7)
	draw_rect(bar, Color("#0a121c"))
	var fill := Rect2(bar.position, Vector2(bar.size.x * _shown / 100.0, bar.size.y))
	var hot := Color("#e0304a").lerp(Color("#ffd23c"), _shown / 100.0) if on else color
	draw_rect(fill, hot)
	draw_rect(Rect2(fill.position, Vector2(fill.size.x, 2)), hot.lightened(0.4))
