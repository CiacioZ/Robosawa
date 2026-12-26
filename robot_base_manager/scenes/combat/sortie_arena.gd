# sortie_arena.gd - Campo della Sortita disegnato con _draw (nemici, navicelle, salve)
# Coordinate del modello in frazioni del campo (0-1); un clic chiede un Fuoco di
# sbarramento in quel punto. Con i disegni in pixel art (CombatArt, "sortie") lo spazio
# scorre sopra la Terra e ogni raffica si vede: i laser delle navicelle, il plasma dei
# nemici in prima fila, scudi, esplosioni e i missili dello sbarramento.
class_name SortieArena
extends Control

signal barrage_requested(pos: Vector2)

const ENEMY_SIZE := 10.0
const SHIP_SIZE := 14.0
const EXPLOSION_SECONDS := 0.6
const COLOR_BG := UiPalette.INK
const COLOR_ENEMY := Color(0.95, 0.35, 0.3)
const COLOR_FRONT := Color(1.0, 0.65, 0.25)
const COLOR_SHIP := Color(0.45, 0.8, 1.0)
const COLOR_SHIELD := Color(0.4, 0.9, 1.0, 0.35)
const COLOR_READY := Color(1.0, 1.0, 1.0, 0.8)
const COLOR_RELOAD := Color(0.6, 0.6, 0.6, 0.35)

## Tempi delle animazioni di una raffica (secondi dopo la raffica)
const SHOT_SECONDS := 0.25        # volo dei laser delle navicelle
const REPLY_DELAY := 0.4          # poi rispondono i nemici
const REPLY_SECONDS := 0.35       # volo del plasma
const FLASH_SECONDS := 0.12       # lampo di chi è colpito
const BLAST_FRAME := 0.1          # durata di un fotogramma di esplosione
const MISSILE_SECONDS := 0.3      # volo dei missili dello sbarramento

var combat_manager: CombatManager
var _mouse := Vector2(-1, -1)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse = event.position
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		barrage_requested.emit(_to_field(event.position))
		accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_mouse = Vector2(-1, -1)
		queue_redraw()


func _to_field(p: Vector2) -> Vector2:
	return Vector2(p.x / maxf(size.x, 1.0), p.y / maxf(size.y, 1.0))


func _to_screen(p: Vector2) -> Vector2:
	return Vector2(p.x * size.x, p.y * size.y)


func _draw() -> void:
	if combat_manager != null and CombatArt.available("sortie"):
		_draw_pixel_art(combat_manager)
	else:
		_draw_plain()


## Versione senza disegni (se mancano le immagini): forme semplici.
func _draw_plain() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_BG)
	if combat_manager == null:
		return
	var cm := combat_manager
	# Stelle di sfondo che scorrono: il Robot avanza verso il Boss
	for i in 40:
		var x := fposmod(i * 0.6180339 * 7.0, 1.0)
		var y := fposmod(i * 0.137 + cm.sortie_time * 0.05 * (1 + i % 3), 1.0)
		draw_circle(_to_screen(Vector2(x, y)), 1.0 + i % 2, Color(1, 1, 1, 0.25))

	# Nemici: la prima fila (quella che spara) in arancione
	var front := 0
	for e in cm.enemies:
		if e["hp"] <= 0:
			continue
		var p := _to_screen(cm.enemy_pos(e))
		var color := COLOR_FRONT if front < CombatManager.WAVE_SIZE else COLOR_ENEMY
		front += 1
		draw_colored_polygon(PackedVector2Array([p + Vector2(-ENEMY_SIZE, -ENEMY_SIZE * 0.7),
			p + Vector2(ENEMY_SIZE, -ENEMY_SIZE * 0.7), p + Vector2(0, ENEMY_SIZE)]), color)
		var ratio := float(e["hp"]) / maxf(e["max_hp"], 1.0)
		draw_rect(Rect2(p + Vector2(-ENEMY_SIZE, -ENEMY_SIZE - 4), Vector2(2 * ENEMY_SIZE * ratio, 2)), Color.GREEN_YELLOW)

	# Navicelle con scudo e HP
	for nav in cm.navicelle:
		var p := _to_screen(nav["pos"])
		var alive: bool = nav["hp"] > 0
		var color := COLOR_SHIP if alive else Color(0.3, 0.3, 0.3)
		draw_colored_polygon(PackedVector2Array([p + Vector2(-SHIP_SIZE, SHIP_SIZE * 0.7),
			p + Vector2(SHIP_SIZE, SHIP_SIZE * 0.7), p + Vector2(0, -SHIP_SIZE)]), color)
		if alive and nav.get("shield", false):
			draw_circle(p, SHIP_SIZE * 1.8, COLOR_SHIELD)
		var ratio := float(nav["hp"]) / maxf(nav["max_hp"], 1.0)
		draw_rect(Rect2(p + Vector2(-SHIP_SIZE, SHIP_SIZE + 4), Vector2(2 * SHIP_SIZE * ratio, 3)), Color.GREEN_YELLOW)
		draw_string(get_theme_default_font(), p + Vector2(-SHIP_SIZE * 2, SHIP_SIZE + 20),
			nav["pilot"].name, HORIZONTAL_ALIGNMENT_CENTER, SHIP_SIZE * 4, 11, Color(1, 1, 1, 0.7))

	# Ultima salva: un'esplosione che svanisce
	var blast: Dictionary = cm.last_barrage
	if not blast.is_empty():
		var age: float = cm.sortie_time - blast.get("time", 0.0)
		if age < EXPLOSION_SECONDS:
			draw_colored_polygon(_ellipse(_to_screen(blast["pos"]), 0.6 + age),
				Color(1.0, 0.8, 0.3, 0.5 * (1.0 - age / EXPLOSION_SECONDS)))

	# Mirino dello sbarramento: pieno quando la salva è pronta
	if _mouse.x >= 0.0:
		var ready := cm.barrage_cooldown <= 0.0
		var ring := _ellipse(_mouse, 1.0)
		ring.append(ring[0])
		draw_polyline(ring, COLOR_READY if ready else COLOR_RELOAD, 2.0)
		draw_line(_mouse + Vector2(-8, 0), _mouse + Vector2(8, 0), COLOR_READY if ready else COLOR_RELOAD)
		draw_line(_mouse + Vector2(0, -8), _mouse + Vector2(0, 8), COLOR_READY if ready else COLOR_RELOAD)


## Area della salva sullo schermo: il raggio è in frazioni del campo, quindi un'ellisse.
func _ellipse(center: Vector2, scale: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 40:
		var angle := TAU * i / 40.0
		points.append(center + Vector2(cos(angle) * size.x, sin(angle) * size.y) * CombatManager.BARRAGE_RADIUS * scale)
	return points


# --- Pixel art ---

func _draw_pixel_art(cm: CombatManager) -> void:
	var px := CombatArt.pixel_size(size.y, float(CombatArt.phase("sortie").get("pixel_height", 150)))
	var t := cm.sortie_time
	_draw_space(t, px)
	_draw_enemies(cm, t, px)
	_draw_ships(cm, t, px)
	_draw_volley(cm, t, px)
	_draw_barrage(cm, t, px)
	if _mouse.x >= 0.0:
		var ready := cm.barrage_cooldown <= 0.0
		CombatArt.draw(self, "sortie", "mirino", 0 if ready else 1, 0, _mouse, px)
		if not ready:
			var left := 1.0 - cm.barrage_cooldown / CombatManager.BARRAGE_COOLDOWN
			CombatArt.hp_bar(self, _mouse + Vector2(0, 11 * px), 13, left, px)


## Spazio profondo a fasce, stelle su tre piani che scorrono (il Robot avanza verso il
## Boss), la Luna e la curva della Terra in basso con le nuvole.
func _draw_space(t: float, px: float) -> void:
	var w := ceilf(size.x / px)
	var h := ceilf(size.y / px)
	draw_rect(Rect2(Vector2.ZERO, size), Color("#060b13"))
	draw_rect(Rect2(0, snappedf(size.y * 0.35, px), size.x, size.y), Color("#070d16"))
	draw_rect(Rect2(0, snappedf(size.y * 0.65, px), size.x, size.y), Color("#08101b"))
	var colors := [Color("#2c3a4c"), Color("#7d8a97"), Color("#f7ecd9")]
	var speeds := [3.0, 7.0, 13.0]
	for i in 90:
		var layer := i % 3
		var x := fposmod(i * 37.71, w)
		var y := fposmod(i * 91.37 + t * speeds[layer], h)
		draw_rect(Rect2(Vector2(floorf(x), floorf(y)) * px, Vector2(px, px)), colors[layer])
	CombatArt.draw(self, "sortie", "luna", 0, 0, Vector2(size.x * 0.86, size.y * 0.2), px)
	# La Terra: cerchio enorme di cui si vede solo la cima
	var radius := w * 1.3
	var top := h - 13.0
	var cx := w / 2.0
	var cy := top + radius
	for row in range(int(top), int(h) + 1):
		var dy := cy - row
		if dy > radius:
			continue
		var half := sqrt(radius * radius - dy * dy)
		var x0 := floorf(cx - half)
		var depth := row - top
		var color := Color("#8fe3ff") if depth < 1 else (Color("#3f9ad8") if depth < 2 else Color("#1d4f7a"))
		draw_rect(Rect2(Vector2(x0, row) * px, Vector2(ceilf(half * 2), 1) * px), color)
		if depth >= 3 and int(depth) % 3 == 0:
			# nuvole che scorrono piano
			var k := 0.0
			while k < half * 2:
				var seg := 4.0 + fposmod(row * 7.0 + k * 0.37, 9.0)
				if fposmod(k * 0.13 + row + t * 0.4, 3.0) < 1.2:
					draw_rect(Rect2(Vector2(floorf(x0 + fposmod(k + t * 2.0 * (1 + int(depth) % 2), half * 2)), row) * px,
						Vector2(seg, 1) * px), Color("#e8f4ff", 0.85))
				k += seg + 6.0


## Sprite dei nemici dell'incontro: nemesi, famiglia o invasori generici.
func _enemy_row(cm: CombatManager) -> int:
	var rows: Array = CombatArt.info("sortie", "nemici").get("rows", [])
	var ability: String = cm.encounter.get("ability", "")
	var family: String = cm.encounter.get("family", "")
	for key in [ability, family]:
		if key != "" and rows.has(key):
			return rows.find(key)
	return maxi(rows.find("invasori"), 0)


## Quando è caduto il nemico i (per l'esplosione), -1 se non di recente.
func _death_time(cm: CombatManager, i: int) -> float:
	var v := cm.last_volley
	for shot in v.get("shots", []):
		if shot["enemy"] == i and shot.get("kill", false):
			return v["time"] + SHOT_SECONDS
	var b := cm.last_barrage
	if i in b.get("killed", []):
		return b["time"] + MISSILE_SECONDS
	return -1.0


func _draw_enemies(cm: CombatManager, t: float, px: float) -> void:
	var row := _enemy_row(cm)
	var hit := {}
	var v := cm.last_volley
	if not v.is_empty() and t - v["time"] >= SHOT_SECONDS and t - v["time"] < SHOT_SECONDS + FLASH_SECONDS:
		for shot in v["shots"]:
			hit[shot["enemy"]] = true
	var b := cm.last_barrage
	var blasted: bool = not b.is_empty() and t - b["time"] >= MISSILE_SECONDS and t - b["time"] < MISSILE_SECONDS + FLASH_SECONDS
	var front := 0
	for i in cm.enemies.size():
		var e: Dictionary = cm.enemies[i]
		var p := _to_screen(cm.enemy_pos(e))
		if e["hp"] <= 0:
			var died := _death_time(cm, i)
			if died >= 0.0 and t >= died and t - died < BLAST_FRAME * 6:
				CombatArt.draw(self, "sortie", "esplosione", int((t - died) / BLAST_FRAME), 0, p, px)
			continue
		var attacking := front < CombatManager.WAVE_SIZE
		front += 1
		var flash: bool = hit.has(i) or (blasted and cm.enemy_pos(e).distance_to(b["pos"]) <= CombatManager.BARRAGE_RADIUS)
		var frame := int(t * 3.0 + i * 0.5) % 2
		CombatArt.draw(self, "sortie", "nemici", frame, row, p, px, Color(4, 4, 4) if flash else Color.WHITE)
		if attacking:
			# la prima fila, quella che spara: un segno arancione che pulsa sotto
			var mark := CombatArt.snap(p + Vector2(0, 9 * px), px)
			var c := Color("#ff9a2a") if int(t * 4.0) % 2 == 0 else Color("#ff5a3c")
			draw_rect(Rect2(mark - Vector2(1.5 * px, 0), Vector2(3, 1) * px), c)
			draw_rect(Rect2(mark - Vector2(0.5 * px, -px), Vector2(1, 1) * px), c)
		if e["hp"] < e["max_hp"]:
			CombatArt.hp_bar(self, p + Vector2(0, -9 * px), 12, float(e["hp"]) / maxf(e["max_hp"], 1.0), px)


func _draw_ships(cm: CombatManager, t: float, px: float) -> void:
	var hit := {}
	var v := cm.last_volley
	var arrive := REPLY_DELAY + REPLY_SECONDS
	if not v.is_empty() and t - v["time"] >= arrive and t - v["time"] < arrive + FLASH_SECONDS:
		for h in v["hits"]:
			if not h.get("phased", false) and not h.get("base", false):
				hit[h["nav"]] = true
	var font := get_theme_default_font()
	for i in cm.navicelle.size():
		var nav: Dictionary = cm.navicelle[i]
		var p := _to_screen(nav["pos"]) + Vector2(0, roundf(sin(t * 2.0 + i * 1.7)) * px)
		var row := i % 3
		if nav["hp"] <= 0:
			CombatArt.draw(self, "sortie", "navicelle", 2, row, p, px)
			continue
		var tint := Color.WHITE
		match nav.get("breakdown", TraumaManager.Breakdown.NONE):
			TraumaManager.Breakdown.BERSERK:
				tint = Color(1.6, 0.6, 0.5) if int(t * 6.0) % 2 == 0 else Color.WHITE
			TraumaManager.Breakdown.CATATONIA:
				tint = Color(0.55, 0.55, 0.6)
		if hit.has(i):
			tint = Color(4, 4, 4)
		CombatArt.draw(self, "sortie", "navicelle", int(t * 8.0) % 2, row, p, px, tint)
		if nav.get("shield", false):
			var glow := Color(1.6, 1.6, 1.6) if hit.has(i) else Color.WHITE
			CombatArt.draw(self, "sortie", "scudo", int(t * 4.0) % 2, 0, p, px, glow)
		CombatArt.hp_bar(self, p + Vector2(0, 10 * px), 14, float(nav["hp"]) / maxf(nav["max_hp"], 1.0), px)
		var name_pos := p + Vector2(-60, 13 * px + 11)
		draw_string_outline(font, name_pos, nav["pilot"].name, HORIZONTAL_ALIGNMENT_CENTER, 120, 11, 3, UiPalette.INK)
		draw_string(font, name_pos, nav["pilot"].name, HORIZONTAL_ALIGNMENT_CENTER, 120, 11, Color(1, 1, 1, 0.85))


## I colpi dell'ultima raffica in volo: laser verso i nemici, poi il plasma di risposta.
func _draw_volley(cm: CombatManager, t: float, px: float) -> void:
	var v := cm.last_volley
	if v.is_empty():
		return
	var age: float = t - v["time"]
	for shot in v["shots"]:
		var k := age / SHOT_SECONDS
		if k < 0.0 or k > 1.0 or shot["nav"] < 0 or shot["enemy"] < 0:
			continue
		var from := _to_screen(cm.navicelle[shot["nav"]]["pos"]) + Vector2(0, -8 * px)
		var to := _to_screen(cm.enemy_pos(cm.enemies[shot["enemy"]]))
		CombatArt.draw(self, "sortie", "colpi", 0, 0, from.lerp(to, k), px)
	for h in v["hits"]:
		var k := (age - REPLY_DELAY) / REPLY_SECONDS
		if h["nav"] < 0 or h["enemy"] < 0 or k < 0.0:
			continue
		var from := _to_screen(cm.enemy_pos(cm.enemies[h["enemy"]])) + Vector2(0, 6 * px)
		var to := _to_screen(cm.navicelle[h["nav"]]["pos"])
		if h.get("base", false):
			to = Vector2(from.x, size.y + 20 * px)   # si teletrasporta oltre le difese, verso la base
		if h.get("phased", false):
			if k <= 1.4:
				CombatArt.draw(self, "sortie", "colpi", 3, 0, from.lerp(to, k), px)
		elif k <= 1.0:
			CombatArt.draw(self, "sortie", "colpi", 1, 0, from.lerp(to, k), px)


## Fuoco di sbarramento: missili dalle navicelle al punto, poi la grande esplosione.
func _draw_barrage(cm: CombatManager, t: float, px: float) -> void:
	var b := cm.last_barrage
	if b.is_empty():
		return
	var age: float = t - b["time"]
	var target := _to_screen(b["pos"])
	if age < MISSILE_SECONDS:
		for nav in cm.navicelle:
			if nav["hp"] > 0:
				CombatArt.draw(self, "sortie", "colpi", 2, 0, _to_screen(nav["pos"]).lerp(target, age / MISSILE_SECONDS), px)
	elif age < MISSILE_SECONDS + BLAST_FRAME * 6:
		CombatArt.draw(self, "sortie", "sbarramento", int((age - MISSILE_SECONDS) / BLAST_FRAME), 0, target, px)
