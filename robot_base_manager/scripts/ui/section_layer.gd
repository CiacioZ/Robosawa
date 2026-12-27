class_name SectionLayer
extends Control
## Un piano del disegno della base (terreno, stanze, persone, luci, scritte): chi lo crea gli
## dice cosa disegnare. Non riceve il mouse: clic e suggerimenti li gestisce SectionView.

var _painter: Callable


func _init(painter: Callable, art := true, additive := false) -> void:
	_painter = painter
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if art:
		# Disegni ingranditi: pixel netti a ogni zoom
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		material = PixelArt.sharp_material()
	if additive:
		var glow := CanvasItemMaterial.new()
		glow.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = glow
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _draw() -> void:
	_painter.call(self)
