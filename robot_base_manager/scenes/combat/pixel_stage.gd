# pixel_stage.gd - Base delle scene in pixel art dei combattimenti (2026-12-26)
# Disegna in un SubViewport grande quanto i pixel d'arte, poi ingrandito netto: anche raggi,
# rotazioni e particelle restano sulla stessa griglia. Offre i piani di disegno, le luci
# sfumate, le strisce di fotogrammi, le tinte (boss_coat.gdshader), le scintille, gli
# scossoni e i lampi. La usano BossStage e SortieStage.
class_name PixelStage
extends Control

const COAT_SHADER := preload("res://scenes/combat/boss_coat.gdshader")
const COAT_COLORS := 32            # quanti colori può cambiare una tinta (come nello shader)

var view: SubViewport
var _px := 2.0
var _fitted := false               # finché non si sa quanto è grande il riquadro non si disegna
var _clock := 0.0
var _shake := 0.0
var _flash := 0.0
var _sparks := []                  # [posizione, velocità, vita, colore]
var _radial: GradientTexture2D


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	view = SubViewport.new()
	view.disable_3d = true
	view.snap_2d_transforms_to_pixel = true
	view.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	view.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
	view.size = Vector2i(820, 220)
	add_child(view)
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	_radial = GradientTexture2D.new()
	_radial.gradient = gradient
	_radial.fill = GradientTexture2D.FILL_RADIAL
	_radial.fill_from = Vector2(0.5, 0.5)
	_radial.fill_to = Vector2(1.0, 0.5)
	_radial.width = 128
	_radial.height = 128


## Un piano della scena. additive: le luci si sommano a quello che c'è sotto.
func _layer(draw_action: Callable, additive := false) -> Node2D:
	var node := Node2D.new()
	node.draw.connect(draw_action)
	if additive:
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		node.material = mat
	view.add_child(node)
	return node


## Adatta la scena alla grandezza del riquadro; back_width è la larghezza dello sfondo.
func _fit(pixel_height: float, back_width: float) -> void:
	_fitted = true
	_px = maxf(CombatArt.pixel_size(size.y, pixel_height), ceilf(size.x / back_width * 2.0) / 2.0)
	var wanted := Vector2i((size / _px).ceil())
	if view.size != wanted:
		view.size = wanted


## Scossoni e lampi si spengono, le scintille volano (gravity in pixel d'arte al secondo²).
func _calm_down(delta: float, gravity := 190.0) -> void:
	_shake = maxf(_shake - delta * 14.0, 0.0)
	_flash = maxf(_flash - delta * 3.5, 0.0)
	for s in _sparks:
		s[0] += s[1] * delta
		s[1] += Vector2(0, gravity) * delta
		s[2] -= delta
	_sparks = _sparks.filter(func(s): return s[2] > 0.0)


func _shake_offset() -> Vector2:
	return Vector2(roundf(randf_range(-_shake, _shake)), roundf(randf_range(-_shake, _shake) * 0.6))


func _draw() -> void:
	if not _fitted:
		return
	draw_texture_rect(view.get_texture(), Rect2(Vector2.ZERO, Vector2(view.size) * _px), false)


## Un punto della scena (pixel d'arte) in punti dello schermo.
func to_screen(p: Vector2) -> Vector2:
	return p * _px


## Quanti punti dello schermo misura un pixel d'arte.
func scale_px() -> float:
	return _px


## Sostituisce i colori di un piano: "da" e "a" sono liste parallele di esadecimali.
static func dress(node: CanvasItem, coat: Dictionary) -> void:
	var from := PackedColorArray()
	var to := PackedColorArray()
	for hex in coat.get("da", []):
		from.append(Color(hex))
	for hex in coat.get("a", []):
		to.append(Color(hex))
	var mat: ShaderMaterial = node.material
	if mat == null:
		mat = ShaderMaterial.new()
		mat.shader = COAT_SHADER
		node.material = mat
	mat.set_shader_parameter("count", mini(from.size(), COAT_COLORS))
	from.resize(COAT_COLORS)
	to.resize(COAT_COLORS)
	mat.set_shader_parameter("from_colors", from)
	mat.set_shader_parameter("to_colors", to)


func _burst(at: Vector2, count: int, push: Vector2, color: Color) -> void:
	for i in count:
		_sparks.append([at, push + Vector2.from_angle(randf() * TAU) * randf_range(30, 170), randf_range(0.25, 0.7), color])


func _draw_sparks(node: Node2D) -> void:
	for s in _sparks:
		var c: Color = s[3]
		node.draw_rect(Rect2(s[0].round(), Vector2(2, 2) if s[2] > 0.3 else Vector2.ONE), c if s[2] > 0.18 else Color("#d8502a"))


func _radial_at(node: Node2D, at: Vector2, radius: float, color: Color) -> void:
	node.draw_texture_rect(_radial, Rect2(at - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), false, color)


## Un fotogramma di una striscia ({image, size, frames}) centrato in un punto.
func _draw_strip(node: Node2D, info: Dictionary, frame: int, center: Vector2, tint := Color.WHITE, flip := false) -> void:
	var tex := PixelArt.texture(info.get("image", "")) if not info.is_empty() else null
	if tex == null:
		return
	var cell := PixelArt.vec(info["size"])
	var src := Rect2(clampi(frame, 0, int(info["frames"]) - 1) * cell.x, 0, cell.x, cell.y)
	var pos := (center - cell / 2.0).round()
	if flip:
		node.draw_set_transform(pos + Vector2(cell.x, 0), 0.0, Vector2(-1, 1))
		node.draw_texture_rect_region(tex, Rect2(Vector2.ZERO, cell), src, tint)
		node.draw_set_transform(Vector2.ZERO)
	else:
		node.draw_texture_rect_region(tex, Rect2(pos, cell), src, tint)


## Un fotogramma ingrandito o rimpicciolito.
func _strip_scaled_info(node: Node2D, info: Dictionary, frame: int, center: Vector2, scaled: float, tint := Color.WHITE) -> void:
	node.draw_set_transform(center.round(), 0.0, Vector2.ONE * scaled)
	_draw_strip(node, info, frame, Vector2.ZERO, tint)
	node.draw_set_transform(Vector2.ZERO)


## Il varco: buio, archi di luce viola che girano sempre più in fretta verso il centro, e in fondo il
## chiarore dell'altro mondo.
func _draw_vortex(node: Node2D, at: Vector2, r: float) -> void:
	var squash := Vector2(1.0, 0.86)
	var n := clampi(int(r * 0.4), 18, 72)
	node.draw_colored_polygon(_ring(at, Vector2.ONE * r * squash, 0.0, TAU * (n - 1.0) / n, n - 1), Color("#100828"))
	for i in 9:
		var f := i / 9.0
		var turn := _clock * (0.9 + f * 2.6) + i * 2.1
		var tint := Color("#4a1f8c").lerp(Color("#d0a4ff"), f)
		for arm in 3:
			var from := turn + arm * TAU / 3.0
			node.draw_polyline(_ring(at, Vector2.ONE * r * (1.0 - f * 0.82) * squash, from, from + 1.5, n / 3), tint, clampf(r * 0.045, 1.5, 9.0))
	node.draw_colored_polygon(_ring(at, Vector2.ONE * r * 0.17 * squash, 0.0, TAU * (n - 1.0) / n, n - 1), Color("#9af0cc"))
	node.draw_polyline(_ring(at, Vector2.ONE * r * squash, 0.0, TAU, n), Color("#8a4ae0"), clampf(r * 0.05, 2.0, 8.0))


func _ring(at: Vector2, radii: Vector2, from: float, to: float, n: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in n + 1:
		points.append(at + Vector2.from_angle(lerpf(from, to, float(i) / n)) * radii)
	return points
