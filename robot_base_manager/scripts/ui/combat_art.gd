class_name CombatArt
extends RefCounted
## Sprite in pixel art dei minigiochi di combattimento (sezione "combat" di
## assets/art/art.json, immagini in assets/art/combat/). Formato in assets/art/README.md.


static func phase(phase_name: String) -> Dictionary:
	return PixelArt.spec().get("combat", {}).get(phase_name, {})


static func info(phase_name: String, key: String) -> Dictionary:
	return phase(phase_name).get(key, {})


static func available(phase_name: String) -> bool:
	return not phase(phase_name).is_empty()


## Grandezza di un pixel d'arte in punti per un campo alto height punti che deve
## contenere circa pixel_height pixel: multiplo di mezzo punto, così su Retina ogni
## pixel d'arte è un numero intero di pixel dello schermo.
static func pixel_size(height: float, pixel_height: float) -> float:
	return maxf(1.0, floorf(height / maxf(pixel_height, 1.0) * 2.0) / 2.0)


## Punto allineato al reticolo dei pixel d'arte.
static func snap(p: Vector2, px: float) -> Vector2:
	return (p / px).round() * px


## Disegna il fotogramma (col, row) di uno sprite centrato in center. flip specchia in orizzontale.
static func draw(ci: CanvasItem, phase_name: String, key: String, col: int, row: int, center: Vector2,
		px: float, modulate := Color.WHITE, flip := false) -> bool:
	var i := info(phase_name, key)
	var tex: Texture2D = PixelArt.texture(i.get("image", "")) if not i.is_empty() else null
	if tex == null:
		return false
	var size := PixelArt.vec(i.get("size"), Vector2(16, 16))
	var pos := snap(center - size * px / 2.0, px)
	var src := Rect2(Vector2(col, row) * size, size)
	if flip:
		ci.draw_set_transform(pos + Vector2(size.x * px, 0), 0.0, Vector2(-1, 1))
		ci.draw_texture_rect_region(tex, Rect2(Vector2.ZERO, size * px), src, modulate)
		ci.draw_set_transform(Vector2.ZERO)
	else:
		ci.draw_texture_rect_region(tex, Rect2(pos, size * px), src, modulate)
	return true


## Indice di un nome nella lista "names" (o "rows") di uno sprite.
static func index(phase_name: String, key: String, item: String) -> int:
	var i := info(phase_name, key)
	return (i.get("names", i.get("rows", [])) as Array).find(item)


## Barretta degli HP in pixel d'arte: sfondo scuro, verde/giallo/rosso secondo quanto resta.
static func hp_bar(ci: CanvasItem, center: Vector2, width_px: int, ratio: float, px: float) -> void:
	var pos := snap(center - Vector2(width_px * px / 2.0, 0), px)
	ci.draw_rect(Rect2(pos - Vector2(px, px), Vector2(width_px + 2, 3) * px), UiPalette.INK)
	var color := Color("#7fe36a") if ratio > 0.5 else (Color("#ecaa11") if ratio > 0.25 else Color("#ff5a3c"))
	ci.draw_rect(Rect2(pos, Vector2(roundf(width_px * clampf(ratio, 0.0, 1.0)), 1) * px), color)
