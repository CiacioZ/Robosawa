# docking_arena.gd - Campo dell'Aggancio disegnato con _draw, per i tre minigiochi
# Docking del Pilder (Titano), Sincronia (Squadra), Build-Up (Modulare). Coordinate dei
# modelli in frazioni del campo (0-1). Inoltra clic e movimenti del mouse alla scena.
# Con i disegni in pixel art (CombatArt, "docking"): cielo con le nuvole, il Pilder che
# scende sulla testa del Robot, i piloti sotto gli indicatori della Sincronia, il
# lanciatore che spara braccia e gambe verso il nucleo del Modulare.
class_name DockingArena
extends Control

signal clicked(pos: Vector2)

const COLOR_BG := UiPalette.INK
const COLOR_ROBOT := Color(0.55, 0.6, 0.75)
const COLOR_PORT := Color(1.0, 0.8, 0.3)
const COLOR_PILDER := Color(0.45, 0.8, 1.0)
const COLOR_BAND := Color(0.3, 0.9, 0.5, 0.18)
const COLOR_GOOD := Color(0.4, 1.0, 0.55)
const COLOR_BAD := Color(1.0, 0.45, 0.35)

var game: RefCounted
var mouse := Vector2(-1, -1)   # in frazioni del campo
## Piloti della Sincronia, nello stesso ordine dei valori (per disegnarli sotto gli indicatori)
var combat_pilots: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		mouse = _to_field(event.position)
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		clicked.emit(_to_field(event.position))
		accept_event()


func _to_field(p: Vector2) -> Vector2:
	return Vector2(p.x / maxf(size.x, 1.0), p.y / maxf(size.y, 1.0))


func _to_screen(p: Vector2) -> Vector2:
	return Vector2(p.x * size.x, p.y * size.y)


func _draw() -> void:
	if game != null and CombatArt.available("docking"):
		_draw_pixel_art()
		return
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_BG)
	if game is DockingGame:
		_draw_docking(game)
	elif game is SyncGame:
		_draw_sync(game)
	elif game is BuildUpGame:
		_draw_buildup(game)


# --- Docking del Pilder ---

func _draw_docking(g: DockingGame) -> void:
	# Zona di aggancio e testa del Robot che ondeggia
	var zone_y := DockingGame.DOCK_ZONE * size.y
	draw_rect(Rect2(0, zone_y, size.x, size.y - zone_y), Color(1, 1, 1, 0.04))
	draw_line(Vector2(0, zone_y), Vector2(size.x, zone_y), Color(1, 1, 1, 0.2), 1.0)
	var port := _to_screen(Vector2(g.port_x(), 1.0))
	draw_rect(Rect2(port + Vector2(-90, -10), Vector2(180, 30)), COLOR_ROBOT)
	var tol := g.tolerance * size.x
	draw_rect(Rect2(port + Vector2(-tol, -16), Vector2(2 * tol, 6)), COLOR_PORT)
	# Pilder
	var p := _to_screen(g.pilder)
	var aligned := absf(g.pilder.x - g.port_x()) <= g.tolerance
	var color := COLOR_GOOD if aligned and g.in_zone() else COLOR_PILDER
	draw_colored_polygon(PackedVector2Array([p + Vector2(-22, -12), p + Vector2(22, -12), p + Vector2(0, 14)]), color)
	draw_line(Vector2(port.x, p.y + 16), Vector2(port.x, port.y - 18), Color(1, 1, 1, 0.12), 1.0)


# --- Sincronia ---

func _draw_sync(g: SyncGame) -> void:
	var n := g.values.size()
	if n == 0:
		return
	var band_h := SyncGame.BAND * size.y * 0.4
	var center_y := size.y * 0.5
	draw_rect(Rect2(0, center_y - band_h, size.x, 2 * band_h), COLOR_BAND)
	for i in n:
		var x := (i + 0.5) / n * size.x
		draw_line(Vector2(x, size.y * 0.1), Vector2(x, size.y * 0.9), Color(1, 1, 1, 0.15), 2.0)
		var y := center_y + g.values[i] * size.y * 0.4
		var color := COLOR_GOOD if g.in_band(i) else COLOR_BAD
		draw_circle(Vector2(x, y), 16, color)
		draw_string(get_theme_default_font(), Vector2(x - 60, size.y * 0.97), "%d %s" % [i + 1, g.names[i]],
			HORIZONTAL_ALIGNMENT_CENTER, 120, 13, Color(1, 1, 1, 0.8))
	# Tempo rimasto
	var left := 1.0 - g.time / SyncGame.DURATION
	draw_rect(Rect2(0, 0, size.x * left, 4), COLOR_PORT)


# --- Build-Up ---

func _draw_buildup(g: BuildUpGame) -> void:
	# Robot in movimento e lanciatore
	var robot := _to_screen(g.robot_pos())
	draw_circle(robot, BuildUpGame.HIT_RADIUS * size.y, Color(1, 1, 1, 0.06))
	draw_rect(Rect2(robot + Vector2(-16, -22), Vector2(32, 44)), COLOR_ROBOT)
	var launcher := _to_screen(BuildUpGame.LAUNCHER)
	draw_rect(Rect2(launcher + Vector2(-18, -8), Vector2(36, 16)), COLOR_PORT)
	# Pezzo in volo o anteprima della traiettoria verso il mouse
	if not g.projectile.is_empty():
		draw_circle(_to_screen(g.projectile["pos"]), 9, COLOR_PILDER)
	elif not g.finished and mouse.x >= 0.0:
		var aim := aim_from(mouse)
		var points := g.preview(aim.x, aim.y)
		for i in range(0, points.size(), 2):
			draw_circle(_to_screen(points[i]), 2.5, Color(1, 1, 1, 0.6))
	# Pezzi: agganciati, mancati, da lanciare
	for i in BuildUpGame.PIECES.size():
		var label: String = BuildUpGame.PIECES[i].capitalize()
		var color := Color(1, 1, 1, 0.4)
		if i < g.piece:
			color = COLOR_GOOD if g.hit_log[i] else COLOR_BAD
		elif i == g.piece:
			color = COLOR_PILDER
		draw_string(get_theme_default_font(), Vector2(12 + i * 110, 22), label, HORIZONTAL_ALIGNMENT_LEFT, 100, 15, color)


## Angolo (radianti) e forza (0-1) di un lancio verso il punto del mouse.
static func aim_from(target: Vector2) -> Vector2:
	var d := target - BuildUpGame.LAUNCHER
	var angle := atan2(-d.y, d.x)
	var power := clampf(d.length() / 0.9, 0.0, 1.0)
	return Vector2(angle, power)


# --- Pixel art ---

func _draw_pixel_art() -> void:
	var px := CombatArt.pixel_size(size.y, float(CombatArt.phase("docking").get("pixel_height", 110)))
	var t: float = game.time
	_draw_sky(t, px, game is DockingGame)
	if game is DockingGame:
		_px_docking(game, t, px)
	elif game is SyncGame:
		_px_sync(game, t, px)
	elif game is BuildUpGame:
		_px_buildup(game, t, px)


## Cielo di giorno a fasce con le nuvole: salgono se il Pilder scende, altrimenti scorrono.
func _draw_sky(t: float, px: float, descending: bool) -> void:
	var bands := [Color("#2a6fb0"), Color("#3a82c4"), Color("#5596d0"), Color("#74acdc"), Color("#9cc6e8")]
	var band_h := snappedf(size.y / bands.size(), px)
	for i in bands.size():
		draw_rect(Rect2(0, i * band_h, size.x, band_h + px), bands[i])
	var w := size.x / px
	var h := size.y / px
	for i in 7:
		var x := fposmod(i * 47.3 + (0.0 if descending else t * (3.0 + i % 3)), w + 32.0) - 16.0
		var y := fposmod(i * 23.7 - (t * (14.0 + i % 3 * 5.0) if descending else 0.0), h + 12.0) - 6.0
		CombatArt.draw(self, "docking", "nuvole", i % 3, 0, Vector2(x, y) * px, px, Color(1, 1, 1, 0.9))


func _px_docking(g: DockingGame, t: float, px: float) -> void:
	var head_info := CombatArt.info("docking", "testa")
	var head_size := PixelArt.vec(head_info.get("size"), Vector2(72, 46))
	# La testa intera in fondo al campo; la discesa del Pilder (0-1) finisce sul suo aggancio
	var head_center := Vector2(g.port_x() * size.x, size.y - head_size.y / 2.0 * px)
	var port := Vector2(head_center.x, head_center.y - (head_size.y / 2.0 - 7.0) * px)
	var aligned := absf(g.pilder.x - g.port_x()) <= g.tolerance
	var ready := aligned and g.in_zone()
	# guida verticale sopra l'aggancio e linea della zona d'aggancio
	var guide := CombatArt.snap(Vector2(port.x, 0), px).x
	var y := 0.0
	while y < port.y:
		draw_rect(Rect2(guide - px / 2.0, y, px, 2 * px), Color(1, 1, 1, 0.35))
		y += 6 * px
	var zone_y := snappedf(DockingGame.DOCK_ZONE * port.y, px)
	var x := 0.0
	while x < size.x:
		draw_rect(Rect2(x, zone_y, 4 * px, px), Color("#ffd25a", 0.7))
		x += 7 * px
	CombatArt.draw(self, "docking", "testa", 0, 0, head_center, px)
	# luce dell'aggancio: verde quando è il momento
	var light := Color("#5dff9e") if ready else (Color("#ffd25a") if int(t * 4.0) % 2 == 0 else Color("#ff9a2a"))
	var tol := g.tolerance * size.x
	draw_rect(Rect2(CombatArt.snap(Vector2(port.x - tol, port.y), px), Vector2(snappedf(2 * tol, px), px)), light)
	var p := Vector2(g.pilder.x * size.x, g.pilder.y * (port.y - 5 * px))
	CombatArt.draw(self, "docking", "pilder", int(t * 10.0) % 2, 0, p, px, Color(1.3, 1.6, 1.3) if ready else Color.WHITE)


func _px_sync(g: SyncGame, t: float, px: float) -> void:
	var n := g.values.size()
	if n == 0:
		return
	var pilots: Array = []
	if combat_pilots.size() == n:
		pilots = combat_pilots
	var font := get_theme_default_font()
	var top := snappedf(size.y * 0.1, px)
	var bottom := snappedf(size.y * 0.72, px)
	var center_y := (top + bottom) / 2.0
	var band_h := SyncGame.BAND * (bottom - top) * 0.5
	for i in n:
		var cx := snappedf((i + 0.5) / n * size.x, px)
		var tube := Rect2(cx - 4 * px, top, 8 * px, bottom - top)
		draw_rect(tube.grow(px), UiPalette.INK)
		draw_rect(tube, Color("#1b2733"))
		draw_rect(Rect2(tube.position.x, center_y - band_h, tube.size.x, 2 * band_h), Color("#3bd17a", 0.35))
		var value_y := snappedf(center_y + g.values[i] * (bottom - top) * 0.5, px)
		var good := g.in_band(i)
		var orb := Color("#5dff9e") if good else Color("#ff5a3c")
		draw_rect(Rect2(cx - 3 * px, value_y - 2 * px, 6 * px, 4 * px), UiPalette.INK)
		draw_rect(Rect2(cx - 2 * px, value_y - 1.5 * px, 4 * px, 3 * px), orb)
		var feet := Vector2(cx, size.y - 8 * px)
		if i < pilots.size():
			PixelArt.draw_person(self, pilots[i], "pc" if good else "attesa", int(t * 3.0 + i) % 2, feet, 1, px)
		var label := "%d %s" % [i + 1, g.names[i]]
		draw_string_outline(font, Vector2(cx - 80, size.y - 2 * px), label, HORIZONTAL_ALIGNMENT_CENTER, 160, 14, 4, UiPalette.INK)
		draw_string(font, Vector2(cx - 80, size.y - 2 * px), label, HORIZONTAL_ALIGNMENT_CENTER, 160, 14, Color.WHITE)
	var left := 1.0 - g.time / SyncGame.DURATION
	draw_rect(Rect2(0, 0, size.x, 2 * px), UiPalette.INK)
	draw_rect(Rect2(0, 0, snappedf(size.x * left, px), 2 * px), COLOR_PORT)


## Attacchi dei pezzi sul nucleo (in pixel dal centro): braccia alle spalle, gambe alle anche.
const SLOTS := [Vector2(-14, -3), Vector2(14, -3), Vector2(-6, 20), Vector2(6, 20)]


func _px_buildup(g: BuildUpGame, t: float, px: float) -> void:
	var core := _to_screen(g.robot_pos())
	for i in g.hit_log.size():
		if g.hit_log[i]:
			var kind: String = BuildUpGame.PIECES[i]
			var row := 0 if kind == "braccio" else 1
			CombatArt.draw(self, "docking", "pezzi", 0, row, core + SLOTS[i] * px + Vector2(0, 6 * px), px)
	CombatArt.draw(self, "docking", "nucleo", 0, 0, core, px)
	var launcher := _to_screen(BuildUpGame.LAUNCHER)
	CombatArt.draw(self, "docking", "lanciatore", 0, 0, launcher, px)
	if not g.projectile.is_empty():
		var row := 0 if g.current_piece() == "braccio" else 1
		CombatArt.draw(self, "docking", "pezzi", int(t * 12.0) % 4, row, _to_screen(g.projectile["pos"]), px)
	elif not g.finished and mouse.x >= 0.0:
		var aim := aim_from(mouse)
		var points := g.preview(aim.x, aim.y)
		for i in range(0, points.size(), 2):
			draw_rect(Rect2(CombatArt.snap(_to_screen(points[i]), px), Vector2(px, px)), Color("#f7ecd9"))
	# i quattro pezzi: agganciati (verdi), persi (rossi), quello da lanciare (giallo)
	var font := get_theme_default_font()
	for i in BuildUpGame.PIECES.size():
		var kind: String = BuildUpGame.PIECES[i]
		var tint := Color(1, 1, 1, 0.45)
		var label := kind.capitalize()
		var label_color := Color(1, 1, 1, 0.6)
		if i < g.piece:
			tint = Color.WHITE if g.hit_log[i] else Color(1, 1, 1, 0.35)
			label = ("✓ " if g.hit_log[i] else "✗ ") + label
			label_color = COLOR_GOOD if g.hit_log[i] else COLOR_BAD
		elif i == g.piece:
			tint = Color(1.4, 1.4, 1.0) if int(t * 4.0) % 2 == 0 else Color.WHITE
			label_color = COLOR_PORT
		var pos := Vector2(14 * px + i * 22 * px, 12 * px)
		CombatArt.draw(self, "docking", "pezzi", 0, 0 if kind == "braccio" else 1, pos, px, tint)
		draw_string_outline(font, pos + Vector2(-50, 14 * px), label, HORIZONTAL_ALIGNMENT_CENTER, 100, 14, 4, UiPalette.INK)
		draw_string(font, pos + Vector2(-50, 14 * px), label, HORIZONTAL_ALIGNMENT_CENTER, 100, 14, label_color)
