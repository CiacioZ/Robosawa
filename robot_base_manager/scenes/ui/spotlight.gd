# spotlight.gd - La cornice che pulsa attorno a quello che il tutorial sta indicando
class_name Spotlight
extends Control

## Restituisce il Control da indicare, o null
var target := Callable()
var _clock := 0.0


func _init() -> void:
	name = "Spotlight"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	_clock += delta
	queue_redraw()


func _draw() -> void:
	var control: Control = target.call() if target.is_valid() else null
	if control == null or not control.is_visible_in_tree():
		return
	var rect := get_global_transform().affine_inverse() * control.get_global_rect()
	var pulse := 0.5 + 0.5 * sin(_clock * 5.0)
	rect = rect.grow(roundf(2.0 + 3.0 * pulse))
	draw_rect(rect.grow(2), Color(UiPalette.INK, 0.8), false, 2.0)
	draw_rect(rect, UiPalette.YELLOW.lerp(Color.WHITE, pulse * 0.4), false, 3.0)
	# Una freccia che scende verso l'oggetto, o sale se è in cima allo schermo
	var below := rect.position.y < 60.0
	var tip := Vector2(rect.get_center().x, rect.end.y + 4.0 + 5.0 * pulse if below else rect.position.y - 4.0 - 5.0 * pulse)
	var dir := 1.0 if below else -1.0
	var points := PackedVector2Array([tip, tip + Vector2(-10, 14 * dir), tip + Vector2(10, 14 * dir)])
	draw_colored_polygon(points, UiPalette.YELLOW)
	points.append(tip)
	draw_polyline(points, UiPalette.INK, 2.0)
