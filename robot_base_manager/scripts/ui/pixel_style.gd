@tool
class_name PixelStyle
extends StyleBox
## Una piastra in pixel art per pannelli, pulsanti e barre: contorno di china, bordo, smusso
## chiaro sopra e scuro sotto, angoli a scalini, rivetti. È fatta di rettangoli, non di
## un'immagine: resta netta a ogni scala dell'interfaccia. La usa RobosawaTheme.

## Grandezza di un pixel della cornice, in punti
@export var px := 2.0
@export var fill := Color(0.1, 0.2, 0.3)
@export var border := Color(0.2, 0.4, 0.5)
@export var outline := Color(0.043, 0.086, 0.125)
## Riga chiara in alto e fascia scura in basso (trasparenti = niente)
@export var light := Color(0, 0, 0, 0)
@export var shade := Color(0, 0, 0, 0)
## Altezza della fascia scura, in pixel della cornice: più alta = pulsante più sporgente
@export var depth := 1
## Scalini agli angoli
@export var notch := 2
## Quattro rivetti negli angoli, se la piastra è abbastanza grande
@export var rivets := false
## Inclinazione dei lati, come la fascia del logo (0 = dritti)
@export var slant := 0.0
## Tacche ogni tot punti, per le barre (0 = nessuna)
@export var ticks := 0.0
## Segmento colorato all'inizio del bordo in alto (trasparente = niente)
@export var accent := Color(0, 0, 0, 0)
## Quanto la piastra esce dal suo riquadro: sinistra, sopra, destra, sotto
@export var expand := Vector4.ZERO


static func plate(fill_color: Color, border_color: Color, margin := Vector2(8, 4)) -> PixelStyle:
	var s := PixelStyle.new()
	s.fill = fill_color
	s.border = border_color
	s.content_margin_left = margin.x
	s.content_margin_right = margin.x
	s.content_margin_top = margin.y
	s.content_margin_bottom = margin.y
	return s


func _get_draw_rect(rect: Rect2) -> Rect2:
	return rect.grow_individual(expand.x, expand.y, expand.z, expand.w)


func _draw(ci: RID, area: Rect2) -> void:
	var rect := _get_draw_rect(area)
	if rect.size.x < px * 2 or rect.size.y < px * 2:
		return
	var inner := rect
	var steps := mini(notch, int(minf(rect.size.x, rect.size.y) / px / 4.0))
	for color: Color in [outline, border, fill]:
		if color.a <= 0.0:
			continue
		_shape(ci, rect, inner, steps, color)
		inner = inner.grow(-px)
		steps = maxi(steps - 1, 0)
	# inner è ora un pixel dentro il riempimento: si torna al suo bordo
	var body := inner.grow(px)
	var edge := px * steps
	if light.a > 0.0:
		_row(ci, rect, Rect2(body.position + Vector2(edge, 0), Vector2(body.size.x - edge * 2, px)), light)
	if shade.a > 0.0:
		var high := minf(px * depth, body.size.y / 3.0)
		_row(ci, rect, Rect2(body.position.x + edge, body.end.y - high, body.size.x - edge * 2, high), shade)
	if ticks > 0.0:
		var x := body.position.x + ticks
		while x < body.end.x - px:
			_row(ci, rect, Rect2(x - px / 2.0, body.position.y, px / 2.0, body.size.y), shade if shade.a > 0.0 else outline)
			x += ticks
	if accent.a > 0.0:
		var from := rect.position + Vector2(px * (notch + 2), px)
		RenderingServer.canvas_item_add_rect(ci, Rect2(from, Vector2(minf(px * 18, rect.size.x / 3.0), px)), accent)
		for i in 3:
			RenderingServer.canvas_item_add_rect(ci, Rect2(from + Vector2(px * (20 + i * 3), 0), Vector2(px * 2, px)), accent)
	if rivets and rect.size.x > 90.0 and rect.size.y > 60.0:
		var inset := px * 3.0
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			var at := rect.position + Vector2(inset, inset) + corner * (rect.size - Vector2(inset * 2 + px, inset * 2 + px))
			RenderingServer.canvas_item_add_rect(ci, Rect2(at, Vector2(px, px)), border.lightened(0.35))
			RenderingServer.canvas_item_add_rect(ci, Rect2(at + Vector2(0, px), Vector2(px, px)), outline)


## Un rettangolo con gli angoli a scalini.
func _shape(ci: RID, whole: Rect2, r: Rect2, steps: int, color: Color) -> void:
	for i in steps:
		var cut := (steps - i) * px
		_row(ci, whole, Rect2(r.position.x + cut, r.position.y + i * px, r.size.x - cut * 2, px), color)
		_row(ci, whole, Rect2(r.position.x + cut, r.end.y - (i + 1) * px, r.size.x - cut * 2, px), color)
	_row(ci, whole, Rect2(r.position.x, r.position.y + steps * px, r.size.x, r.size.y - steps * px * 2), color)


## Un pezzo della piastra; se i lati sono inclinati, una riga di pixel alla volta.
func _row(ci: RID, whole: Rect2, r: Rect2, color: Color) -> void:
	if slant == 0.0:
		RenderingServer.canvas_item_add_rect(ci, r, color)
		return
	var y := r.position.y
	while y < r.end.y - 0.01:
		var high := minf(px, r.end.y - y)
		var shift := roundf((whole.get_center().y - y - high / 2.0) * slant / px) * px
		RenderingServer.canvas_item_add_rect(ci, Rect2(r.position.x + shift, y, r.size.x, high), color)
		y += high
