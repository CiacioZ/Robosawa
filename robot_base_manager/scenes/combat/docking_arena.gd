# docking_arena.gd - Il campo dell'Aggancio: la scena del tipo di Robot e le scritte
# Coordinate dei minigiochi in frazioni del campo (0-1). Inoltra clic e movimenti del mouse
# alla fase. La scena in pixel art la disegna la DockingStage adatta al minigioco (Pilder del
# Titano, Sincronia della Squadra, Build-Up del Modulare).
class_name DockingArena
extends Control

signal clicked(pos: Vector2)

const LABEL_SECONDS := 1.6

var game: RefCounted:
	set(value):
		game = value
		_build_stage()
## In frazioni del campo
var mouse := Vector2(-1, -1):
	set(value):
		mouse = value
		if stage != null:
			stage.mouse = value
## Piloti della Sincronia, nello stesso ordine dei valori
var combat_pilots: Array = []
var stage: DockingStage
var _overlay: Control


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	_build_stage()


func _build_stage() -> void:
	if _overlay == null or game == null:
		return
	if stage != null:
		stage.queue_free()
		stage = null
	if not DockingStage.available():
		return
	stage = DockingStage.create(game)
	stage.pilots = combat_pilots
	stage.mouse = mouse
	add_child(stage)
	move_child(stage, 0)


func _process(_delta: float) -> void:
	if game != null and is_visible_in_tree():
		_overlay.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		mouse = _to_field(event.position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		mouse = _to_field(event.position)
		clicked.emit(mouse)
		accept_event()


func _to_field(p: Vector2) -> Vector2:
	return Vector2(p.x / maxf(size.x, 1.0), p.y / maxf(size.y, 1.0))


## Angolo (radianti) e forza (0-1) di un lancio verso il punto del mouse.
static func aim_from(target: Vector2, from := BuildUpGame.CATAPULT_AT) -> Vector2:
	var d := target - from
	var angle := atan2(-d.y, d.x)
	var power := clampf(d.length() / 0.9, 0.0, 1.0)
	return Vector2(angle, power)


# --- Disegno ---

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UiPalette.INK)


func _draw_overlay() -> void:
	if game == null:
		return
	if stage == null:
		_draw_plain()
	else:
		if stage._fitted:
			stage.draw_hud(self)
		for t in stage.texts:
			var age: float = stage._clock - t[3]
			var at := stage.to_screen(t[1]) + Vector2(0, -16.0 * minf(age, 1.0))
			var fade := clampf((LABEL_SECONDS - age) * 3.0, 0.0, 1.0)
			write(t[0], Vector2(at.x, maxf(at.y, 34.0)), int((34 if t[4] else 20) * (1.0 + 0.6 * exp(-age * 14.0))), Color(t[2], fade), 10 if t[4] else 7)
	_overlay.draw_rect(Rect2(Vector2.ZERO, size), CombatLook.EDGE, false, 2.0)


## Il foglio trasparente sopra la scena, alla risoluzione dello schermo.
func canvas() -> Control:
	return _overlay


func write(text: String, center: Vector2, font_size: int, color: Color, outline := 6, font: Font = CombatLook.DISPLAY) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var at := Vector2(clampf(center.x - w / 2.0, 6.0, maxf(size.x - w - 6.0, 6.0)), center.y)
	_overlay.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline, Color(Color("#0b0916"), color.a))
	_overlay.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


## Un tasto disegnato come sulla tastiera.
func key_cap(key: String, center: Vector2, calm := true) -> void:
	var rect := Rect2(center - Vector2(13, 13), Vector2(26, 26))
	_overlay.draw_style_box(CombatLook.plate(Color("#f4e6c8") if calm else UiPalette.YELLOW, Color("#0b0916"), 5, 2, 0), rect)
	var w := CombatLook.DISPLAY.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	_overlay.draw_string(CombatLook.DISPLAY, center + Vector2(-w / 2.0, 6), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, UiPalette.INK)


## Versione senza disegni (se mancano le immagini): forme semplici.
func _draw_plain() -> void:
	if game is DockingGame:
		var port := Vector2(game.port_x() * size.x, size.y - 20.0)
		_overlay.draw_line(Vector2(0, DockingGame.DOCK_ZONE * size.y), Vector2(size.x, DockingGame.DOCK_ZONE * size.y), UiPalette.YELLOW)
		_overlay.draw_rect(Rect2(port - Vector2(game.tolerance * size.x, 6), Vector2(2.0 * game.tolerance * size.x, 12)), UiPalette.YELLOW)
		_overlay.draw_circle(game.pilder * size, 14.0, Color.SKY_BLUE)
	elif game is SyncGame:
		var n: int = game.values.size()
		for i in n:
			var at := Vector2((i + 0.5) / n * size.x, size.y * (0.5 + float(game.values[i]) * 0.4))
			_overlay.draw_circle(at, 16.0, Color.SEA_GREEN if game.in_band(i) else Color.TOMATO)
			write(game.names[i], Vector2(at.x, size.y - 12.0), 14, Color.WHITE)
	elif game is BuildUpGame:
		_overlay.draw_circle(game.robot_pos() * size, game.hit_radius * size.y, Color(1, 1, 1, 0.3))
		if not game.projectile.is_empty():
			_overlay.draw_circle(game.projectile["pos"] * size, 9.0, Color.SKY_BLUE)
