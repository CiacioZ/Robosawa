class_name DayStrip
extends Control
## Le 24 ore della giornata, un riquadro per ora dall'alba in poi, colorate secondo che cosa si fa;
## una tacca segna l'ora di adesso. Serve per l'orario di una persona e per le ore coperte di una stanza.

const COLORS := {
	"lavoro": UiPalette.ACCENT,
	"straordinari": UiPalette.ACTION,
	Schedule.EAT: Color("#e8d3a0"),
	Schedule.PLAY: UiPalette.GOOD,
	Schedule.STUDY: UiPalette.INFO,
	Schedule.SLEEP: UiPalette.STEEL,
	"da sola": Color(0.47, 0.37, 0.13),
	"nessuno": UiPalette.INK,
}
const NAMES := {
	"lavoro": "Lavoro", "straordinari": "Straordinari", Schedule.EAT: "Mensa", Schedule.PLAY: "Ricreazione",
	Schedule.STUDY: "Addestramento", Schedule.SLEEP: "Sonno", "da sola": "Va avanti da sola",
	"nessuno": "Ferma: nessuno di turno",
}

## Che cosa si fa a ogni ora: 24 chiavi di COLORS
var hours: Array = []:
	set(value):
		if value != hours:
			hours = value
			queue_redraw()


func _init(width := 264.0, height := 14.0) -> void:
	custom_minimum_size = Vector2(width, height + 4.0)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_PASS


func _ready() -> void:
	GameState.staff_changed.connect(queue_redraw)


## La giornata di chi fa queste ore.
static func day_of(s: StaffData) -> Array:
	return range(Schedule.HOURS).map(func(h: int) -> String:
		var task := Schedule.task_at(s, h)
		return task if task != "" else ("straordinari" if Schedule.is_overtime(s, h) else "lavoro"))


## Le ore in cui una stanza va avanti.
static func day_of_room(room: RoomData) -> Array:
	var alone := "da sola" if room.type in StaffRules.ALWAYS_ON and StaffRules.is_staffed(room) else "nessuno"
	return Array(Schedule.coverage(room)).map(func(n: int) -> String: return "lavoro" if n > 0 else alone)


## Un quadratino del suo colore e il nome, per la legenda.
static func legend(keys: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	for key: String in keys:
		var box := ColorRect.new()
		box.color = COLORS[key]
		box.custom_minimum_size = Vector2(12, 12)
		box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(box)
		var label := Label.new()
		label.text = NAMES[key] + "  "
		label.add_theme_font_size_override("font_size", 13)
		row.add_child(label)
	return row


func _draw() -> void:
	var step := size.x / Schedule.HOURS
	var height := size.y - 4.0
	draw_rect(Rect2(0, 2, size.x, height), UiPalette.INK)
	for h in mini(hours.size(), Schedule.HOURS):
		var x := floorf(h * step) + 1.0
		draw_rect(Rect2(x, 3, floorf((h + 1) * step) - x, height - 2.0), COLORS[hours[h]])
	# Il tramonto, a metà
	draw_rect(Rect2(floorf(size.x / 2.0), 0, 1, size.y), UiPalette.TEXT)
	var now := (Schedule.now() + 0.5) * step
	draw_colored_polygon(PackedVector2Array([Vector2(now - 4, 0), Vector2(now + 4, 0), Vector2(now, 6)]), UiPalette.TEXT)
	draw_rect(Rect2(floorf(now), 2, 1, height), UiPalette.INK)


func _get_tooltip(at: Vector2) -> String:
	var hour := clampi(int(at.x / size.x * Schedule.HOURS), 0, Schedule.HOURS - 1)
	return "%s-%s: %s" % [Schedule.clock(hour), Schedule.clock(hour + 1), NAMES[hours[hour]].to_lower()] if hour < hours.size() else ""
