# boss_duel_panel.gd - Lo schermo dello scontro col Boss
# La scena in pixel art la disegna BossStage; qui sopra stanno le parti da leggere: che cosa
# prepara il Boss, la barra di calibrazione, sicure e anelli del Colpo Finale, i danni.
class_name BossDuelPanel
extends Control

signal clicked

const COLOR_BAR := Color("#16283a")
const COLOR_ZONE := Color("#3fae5e")
const COLOR_CRIT := Color("#c6ff8a")
const COLOR_NEEDLE := UiPalette.YELLOW
const COLOR_ALARM := Color("#ff5a4a")

var duel: BossDuel:
	set(value):
		duel = value
		if stage != null:
			stage.duel = value
var stage: BossStage
var _overlay: Control


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	if BossStage.available():
		stage = BossStage.new()
		stage.duel = duel
		add_child(stage)
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)


func _process(_delta: float) -> void:
	if duel != null and is_visible_in_tree():
		_overlay.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		clicked.emit()
		accept_event()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UiPalette.INK)


func _draw_overlay() -> void:
	if duel == null:
		return
	_draw_frame()
	match duel.stage:
		BossDuel.Stage.DECIDE:
			if not duel.auto:
				_draw_intent()
		BossDuel.Stage.CALIBRATE:
			_draw_calibration()
		BossDuel.Stage.FINISHER:
			_draw_finisher()
		_:
			_draw_damage()


## Bordo della scena: i lati sfumano nel buio e una cornice sottile la stacca dalla console.
func _draw_frame() -> void:
	var dark := Color(UiPalette.INK, 0.55)
	var clear := Color(UiPalette.INK, 0.0)
	var w := size.x * 0.10
	for side in 2:
		var x0 := 0.0 if side == 0 else size.x
		var x1 := w if side == 0 else size.x - w
		_overlay.draw_polygon(PackedVector2Array([Vector2(x0, 0), Vector2(x1, 0), Vector2(x1, size.y), Vector2(x0, size.y)]),
			PackedColorArray([dark, clear, clear, dark]))
	_overlay.draw_rect(Rect2(Vector2.ZERO, size), CombatLook.EDGE, false, 2.0)


func _text(text: String, center: Vector2, font_size: int, color: Color, outline := 8, font: Font = CombatLook.DISPLAY) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var at := Vector2(center.x - w / 2.0, center.y)
	_overlay.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline, Color("#0b0916"))
	_overlay.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _plate(rect: Rect2, color: Color, border: Color) -> void:
	_overlay.draw_style_box(CombatLook.plate(color, border, 8, 2, 0), rect)


## Sopra la testa del Boss: l'icona e il nome del colpo che prepara.
func _draw_intent() -> void:
	if stage == null:
		_text(intent_text(), size / 2.0, 20, Color.WHITE)
		return
	var hidden := duel.intent_hidden()
	var strong: bool = hidden or BossDuel.INTENTS[duel.intent]["power"] >= 1.0
	var color := COLOR_ALARM if strong else UiPalette.YELLOW
	var title: String = "NON SI VEDE" if hidden else BossDuel.INTENTS[duel.intent]["name"]
	var w := CombatLook.DISPLAY.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 58.0
	var at := stage.to_screen(stage.boss_spot() + Vector2(0, -stage.boss_height() - 22.0))
	var cramped := at.y < 24.0
	if cramped:       # scena bassa (c'è un guasto da riparare): accanto alla testa, non sopra
		at = Vector2(at.x - 62.0 * stage.scale_px() - w / 2.0, 30.0)
	at.y += roundf(sin(Time.get_ticks_msec() / 260.0) * 2.0)
	at.x = clampf(at.x, w / 2.0 + 8.0, size.x - w / 2.0 - 8.0)
	var rect := Rect2(at.x - w / 2.0, at.y - 18, w, 36)
	if not cramped:
		_overlay.draw_colored_polygon(PackedVector2Array([Vector2(at.x - 8, rect.end.y - 1), Vector2(at.x + 8, rect.end.y - 1), Vector2(at.x, rect.end.y + 9)]), color)
	_plate(rect, Color("#150e1c", 0.94), color)
	var tex := CombatLook.icon("ignoto" if hidden else duel.intent)
	if tex != null:
		_overlay.draw_texture_rect(tex, Rect2(rect.position + Vector2(8, 4), Vector2(28, 28)), false)
	_overlay.draw_string(CombatLook.DISPLAY, rect.position + Vector2(44, 24), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)


## Che cosa prepara il Boss, a parole.
func intent_text() -> String:
	if duel.intent_hidden():
		return "Blackout: non si vede che cosa prepara il Boss"
	return "Il Boss prepara: %s" % BossDuel.INTENTS[duel.intent]["name"]


## Danni ed esiti: la scritta scatta in grande e poi sale.
func _draw_damage() -> void:
	if stage == null:
		_text(duel.message, size / 2.0, 20, Color.WHITE)
		return
	for t in stage.texts:
		var age: float = t[3]
		if age > 1.3:
			continue
		var pop := 1.0 + 0.7 * exp(-age * 14.0)
		var at := stage.to_screen(t[1])
		_text(t[0], Vector2(at.x, maxf(at.y, 44.0)), int(34 * pop), t[2], 12)      # mai fuori dalla scena
	if duel.command == "colpo_finale" and duel.last_result.get("dealt", 0) > 0 and duel.stage_time < 0.44:
		_text("COLPO FINALE!", Vector2(size.x / 2.0, 52), 40, UiPalette.YELLOW, 14)


# --- Calibrazione ---

func _draw_calibration() -> void:
	var w := minf(size.x * 0.56, 760.0)
	var bar := Rect2(size.x / 2.0 - w / 2.0, 44, w, 26)
	_plate(bar.grow_individual(16, 30, 16, 20), Color("#0c1420", 0.92), CombatLook.EDGE)
	_overlay.draw_string(CombatLook.DISPLAY, bar.position + Vector2(0, -10), "CALIBRAZIONE", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UiPalette.YELLOW)
	_overlay.draw_string(CombatLook.TEXT, bar.position + Vector2(0, -10), "al centro +25%   ·   zona verde +10%   ·   fuori −10%",
		HORIZONTAL_ALIGNMENT_RIGHT, w, 14, UiPalette.TEXT)
	_overlay.draw_rect(bar, COLOR_BAR)
	for i in 41:       # tacche dello strumento
		var x := bar.position.x + w * i / 40.0
		_overlay.draw_rect(Rect2(x, bar.position.y, 1, 8 if i % 5 == 0 else 4), Color("#3c6480"))
	var zone := Rect2(bar.position.x + (duel.zone_center - duel.zone_half) * w, bar.position.y, 2.0 * duel.zone_half * w, bar.size.y)
	var core := Rect2(bar.position.x + (duel.zone_center - duel.zone_half / 3.0) * w, bar.position.y, 2.0 * duel.zone_half / 3.0 * w, bar.size.y)
	for part in [[zone, COLOR_ZONE], [core, COLOR_CRIT]]:
		_overlay.draw_rect(part[0], part[1])
		_overlay.draw_rect(Rect2(part[0].position, Vector2(part[0].size.x, 6)), (part[1] as Color).lightened(0.35))
	_overlay.draw_rect(bar, Color("#7fa8c0"), false, 2.0)
	var needle := bar.position.x + duel.needle * w
	_overlay.draw_rect(Rect2(needle - 4, bar.position.y - 6, 8, bar.size.y + 12), Color("#0b0916"))
	_overlay.draw_rect(Rect2(needle - 2, bar.position.y - 4, 4, bar.size.y + 8), Color("#fff2c0"))
	_overlay.draw_colored_polygon(PackedVector2Array([Vector2(needle - 9, bar.position.y - 9), Vector2(needle + 9, bar.position.y - 9), Vector2(needle, bar.position.y + 4)]), COLOR_NEEDLE)
	_timer(bar, 1.0 - duel.stage_time / BossDuel.CALIBRATE_SECONDS, COLOR_NEEDLE)


func _timer(under: Rect2, left: float, color: Color) -> void:
	var line := Rect2(under.position.x, under.end.y + 9, under.size.x, 4)
	_overlay.draw_rect(line, Color("#1b2b3a"))
	_overlay.draw_rect(Rect2(line.position, Vector2(line.size.x * clampf(left, 0.0, 1.0), 4)), color)


# --- Colpo Finale ---

func _draw_finisher() -> void:
	var f := duel.finisher
	if f == null:
		return
	_text("COLPO FINALE", Vector2(size.x / 2.0, 42), 32, UiPalette.YELLOW, 12)
	_text(f.message, Vector2(size.x / 2.0, 68), 18, UiPalette.TEXT, 8, CombatLook.TEXT_BOLD)
	if f.stage == FinisherGame.Stage.SAFETY:
		_draw_safeties(f)
	else:
		_draw_rings(f)


## Tre interruttori di sicurezza: si accendono nell'ordine mostrato.
func _draw_safeties(f: FinisherGame) -> void:
	var y := size.y * 0.5 - 40.0
	for i in f.code.size():
		var box := Rect2(size.x / 2.0 - 162 + i * 112, y, 100, 92)
		var open := i < f.unlocked
		var next := i == f.unlocked
		var edge := COLOR_ZONE if open else (UiPalette.YELLOW if next else CombatLook.EDGE)
		_plate(box, Color("#123322") if open else Color("#101c2a"), edge)
		_overlay.draw_circle(box.position + Vector2(50, 16), 5, COLOR_CRIT if open else (Color("#ff8a3a") if next else Color("#3a2028")))
		_text(f.code[i], box.position + Vector2(50, 70), 44 if next else 38, Color.WHITE if open or next else Color("#7f95a8"), 6)
	_timer(Rect2(size.x / 2.0 - 162, y, 324, 96), f.safety_time / (FinisherGame.SAFETY_SECONDS + 1.0), COLOR_ALARM)


## Anelli che si stringono sul bersaglio: uno per chi preme.
func _draw_rings(f: FinisherGame) -> void:
	var n := f.rings.size()
	for i in n:
		var ring: Dictionary = f.rings[i]
		var center := Vector2(size.x / 2.0 + (i - (n - 1) / 2.0) * minf(size.x / n, 260.0), size.y * 0.56)
		var reach := minf(size.y * 0.26, size.x / n * 0.36)
		var next: bool = ring == f.next_ring()
		_overlay.draw_circle(center, reach + 18, Color("#0c1420", 0.72))
		_overlay.draw_arc(center, reach + 18, 0, TAU, 64, CombatLook.EDGE, 2.0, true)
		for k in 12:
			var a := k * TAU / 12.0
			_overlay.draw_line(center + Vector2.from_angle(a) * (reach + 11), center + Vector2.from_angle(a) * (reach + 17), Color("#5a86a4"), 2.0)
		_overlay.draw_circle(center, 9, UiPalette.RED if next else Color("#5a2a2e"))
		_overlay.draw_arc(center, 13, 0, TAU, 32, Color("#fff2dc"), 3.0, true)
		var color := COLOR_NEEDLE if next else Color("#8a7a4a")
		if ring["score"] >= 0.0:
			color = COLOR_CRIT if ring["score"] >= 0.5 else COLOR_ALARM
		_overlay.draw_arc(center, 13 + reach * f.ring_radius(ring), 0, TAU, 64, color, 6.0 if next else 3.0, true)
		_text(ring["label"], center + Vector2(0, reach + 40), 17, Color.WHITE, 8, CombatLook.TEXT_BOLD)
