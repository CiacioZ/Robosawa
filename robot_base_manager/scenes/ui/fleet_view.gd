# fleet_view.gd - La flotta schierata davanti al varco, nella schermata della partenza (2026-12-30)
# Fa vedere chi parte davvero: le navicelle dei Piloti, quella di supporto e le navi delle regioni.
class_name FleetView
extends PixelStage

const HIGH := 108.0                # altezza in pixel d'arte
const BACK := Vector2(1200, 420)

var ships := 1                     # le navicelle dei Piloti
var regions := []                  # le regioni che mandano una nave
var with_support := false
var _layer_back: Node2D
var _layer_ships: Node2D


func _init() -> void:
	super()
	_layer_back = _layer(_draw_sky)
	_layer_ships = _layer(_draw_ships)


func _process(delta: float) -> void:
	if not is_visible_in_tree() or size.y < 10.0:
		return
	_clock += delta
	_fit(HIGH, BACK.x)
	_layer_back.queue_redraw()
	_layer_ships.queue_redraw()
	queue_redraw()


func _draw_sky() -> void:
	var w := float(view.size.x)
	var h := float(view.size.y)
	var skies: Dictionary = CombatArt.info("sortie", "sfondo")
	var x := roundf((w - BACK.x) / 2.0)
	_layer_back.draw_rect(Rect2(0, 0, w, h), Color("#080a1c"))
	for key: String in ["spazio", "stelle_a", "stelle_b", "stelle_c"]:
		var tex := PixelArt.texture(skies.get(key, ""))
		if tex != null:
			_layer_back.draw_texture(tex, Vector2(x, -60.0))
	var earth := PixelArt.texture(skies.get("terra", ""))
	if earth != null:
		_layer_back.draw_texture(earth, Vector2(x, h - 34.0))
	_draw_vortex(_layer_back, Vector2(w * 0.5, 26.0), 30.0 + sin(_clock * 1.3))


func _draw_ships() -> void:
	var w := float(view.size.x)
	for k in regions.size():       # metà per lato, a scalare
		var side := -1.0 if k % 2 == 0 else 1.0
		var at := Vector2(w * 0.5 + side * (76.0 + (k / 2) * 34.0), 62.0 + (k / 2) * 7.0 + sin(_clock * 1.6 + k) * 1.5)
		_ship("regioni", maxi((CombatArt.info("sortie", "regioni").get("rows", []) as Array).find(regions[k]), 0), at, k)
	if with_support:
		_ship("supporto", 0, Vector2(w * 0.5, 89.0 + sin(_clock * 1.1) * 1.5), 0)
	for i in ships:
		var off := i - (ships - 1) / 2.0
		_ship("navicelle", i, Vector2(w * 0.5 + off * 40.0, 53.0 + absf(off) * 8.0 + sin(_clock * 1.8 + i * 1.7) * 1.5), i)


func _ship(key: String, row: int, at: Vector2, i: int) -> void:
	var info := CombatArt.info("sortie", key)
	var tex := PixelArt.texture(info.get("image", ""))
	if tex == null:
		return
	var cell := PixelArt.vec(info["size"])
	_layer_ships.draw_texture_rect_region(tex, Rect2((at - cell / 2.0).round(), cell), Rect2(Vector2(int(_clock * 10.0 + i * 3) % 8, row) * cell, cell))
