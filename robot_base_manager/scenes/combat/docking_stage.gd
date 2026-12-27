# docking_stage.gd - Base delle tre scene dell'Aggancio in pixel art (2026-12-27)
# Una scena per tipo di Robot: TitanDockStage (la vasca di lancio), SquadDockStage (la
# formazione sopra le nuvole), ModularDockStage (la catapulta magnetica di notte). Leggono il
# minigioco e lo mettono in scena; non decidono niente. Finito il minigioco, il Robot si
# completa: il tempo passato da allora è ending().
class_name DockingStage
extends PixelStage

const BACK_WIDTH := 900.0

var game: RefCounted
var pilots: Array = []
var mouse := Vector2(-1, -1)       # in frazioni del campo
var frozen := false
var texts := []                    # scritte, le disegna DockingArena: [testo, punto, colore, nata a, grande]
var _done := -1.0
var _events := {}
var _still: Array[Node2D] = []     # i piani lontani, che negli scossoni si muovono poco


static func available() -> bool:
	return CombatArt.available("docking") and CombatArt.phase("docking").has("luoghi")


static func create(for_game: RefCounted) -> DockingStage:
	var stage: DockingStage
	if for_game is DockingGame:
		stage = TitanDockStage.new()
	elif for_game is SyncGame:
		stage = SquadDockStage.new()
	else:
		stage = ModularDockStage.new()
	stage.game = for_game
	return stage


func ending() -> float:
	return _clock - _done if _done >= 0.0 else 0.0


func is_over() -> bool:
	return _done >= 0.0


func _process(delta: float) -> void:
	if game == null or not is_visible_in_tree() or size.y < 10.0:
		return
	_fit(float(CombatArt.phase("docking").get("pixel_height", 215)), BACK_WIDTH)
	if not frozen:
		_clock += delta
		_calm_down(delta, _gravity())
	if game.finished and _done < 0.0:
		_done = _clock
	_direct(0.0 if frozen else delta)
	texts = texts.filter(func(t): return _clock - t[3] < 1.6)
	var offset := _shake_offset()
	for node: Node2D in view.get_children():
		node.position = (offset * 0.35).round() if node in _still else offset
		node.queue_redraw()
	queue_redraw()


func _gravity() -> float:
	return 190.0


## Che cosa succede in questo momento (ogni scena ha la sua regia).
func _direct(_delta: float) -> void:
	pass


## Le parti da leggere sopra la scena, disegnate alla risoluzione dello schermo.
func draw_hud(_arena: DockingArena) -> void:
	pass


## Vero una volta sola per ogni cosa che succede.
func _once(id: String) -> bool:
	if _events.has(id):
		return false
	_events[id] = true
	return true


func _say(text: String, at: Vector2, color: Color, big := false) -> void:
	texts.append([text, at, color, _clock, big])


# --- Disegno ---

static func place(key: String) -> Dictionary:
	return CombatArt.info("docking", "luoghi").get(key, {})


static func part(key: String) -> Dictionary:
	return CombatArt.info("docking", "pezzi").get(key, {})


func _image(key: String) -> Texture2D:
	return PixelArt.texture(place(key).get("image", ""))


## Un piano di sfondo intero, con l'angolo in alto a sinistra in at.
func _backdrop(node: Node2D, key: String, at: Vector2, tint := Color.WHITE) -> void:
	var tex := _image(key)
	if tex != null:
		node.draw_texture(tex, at.round(), tint)


## Un fotogramma di una striscia di sfondo (orizzontale o verticale).
func _reel(node: Node2D, key: String, frame: int, at: Vector2, tint := Color.WHITE) -> void:
	var info := place(key)
	var tex := PixelArt.texture(info.get("image", ""))
	if tex == null:
		return
	var cell := PixelArt.vec(info["size"])
	var i := posmod(frame, int(info["frames"]))
	var from := Vector2(0, i * cell.y) if info.get("verticale", false) else Vector2(i * cell.x, 0)
	node.draw_texture_rect_region(tex, Rect2(at.round(), cell), Rect2(from, cell), tint)


## Il fotogramma (col, row) di un pezzo, con l'angolo in alto a sinistra in at.
func _piece(node: Node2D, key: String, col: int, row: int, at: Vector2, tint := Color.WHITE) -> void:
	var info := part(key)
	var tex := PixelArt.texture(info.get("image", ""))
	if tex == null:
		return
	var cell := PixelArt.vec(info["size"])
	node.draw_texture_rect_region(tex, Rect2(at.round(), cell), Rect2(Vector2(col, row) * cell, cell), tint)


## Il Robot completo, con le animazioni dello scontro col Boss. feet = dove poggia i piedi.
func _fighter(node: Node2D, kind: String, anim: String, t: float, feet: Vector2, tint := Color.WHITE) -> void:
	var info: Dictionary = CombatArt.phase("boss").get("lottatori", {}).get(kind, {})
	var a: Dictionary = info.get("anims", {}).get(anim, {})
	var tex := PixelArt.texture(info.get("image", "")) if not a.is_empty() else null
	if tex == null:
		return
	var cell := PixelArt.vec(info["size"])
	var frame := int(a["start"]) + clampi(int(t * float(a["fps"])), 0, int(a["count"]) - 1)
	var cols := int(info["cols"])
	node.draw_texture_rect_region(tex, Rect2((feet - PixelArt.vec(info["anchor"])).round(), cell),
		Rect2(Vector2(frame % cols, frame / cols) * cell, cell), tint)


## Raggi di luce che girano dietro al Robot appena completato.
func _draw_rays(node: Node2D, at: Vector2, radius: float, color: Color) -> void:
	for i in 14:
		var a := i * TAU / 14.0 + _clock * 0.25
		var wide := 0.07 + 0.04 * sin(i * 2.7 + _clock * 1.3)
		node.draw_polygon(PackedVector2Array([at, at + Vector2.from_angle(a - wide) * radius, at + Vector2.from_angle(a + wide) * radius]),
			PackedColorArray([color, Color(color, 0.0), Color(color, 0.0)]))


## Una scarica tra due punti, a zig zag.
func _arc(node: Node2D, from: Vector2, to: Vector2, color: Color, width := 1.0) -> void:
	var points := PackedVector2Array([from])
	var n := maxi(int(from.distance_to(to) / 9.0), 2)
	var side := (to - from).normalized().orthogonal()
	for i in range(1, n):
		points.append(from.lerp(to, float(i) / n) + side * randf_range(-4.5, 4.5))
	points.append(to)
	node.draw_polyline(points, color, width)


func _draw_flash(node: Node2D) -> void:
	if _flash > 0.0:
		node.draw_rect(Rect2(-20, -20, view.size.x + 40, view.size.y + 40), Color(1.0, 0.97, 0.88, _flash * _flash * 0.9))


## Ellisse tratteggiata che gira (pixel d'arte).
func _dashes(node: Node2D, center: Vector2, radius: Vector2, color: Color, count := 16, turn := 0.6) -> void:
	for i in count:
		var a0 := i * TAU / count + _clock * turn
		var points := PackedVector2Array()
		for k in 4:
			var a := a0 + k * TAU / count * 0.55 / 3.0
			points.append(center + Vector2(cos(a), sin(a)) * radius)
		node.draw_polyline(points, color, 1.0)
