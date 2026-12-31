# first_look.gd - Le navi di una famiglia mai vista, in una scenetta che si ripete (2026-12-31)
# Sta nelle istruzioni della prima volta (PhaseBriefing, CombatBriefings.NEW_SHIPS) e fa vedere come si
# combattono: lo stormo da anticipare, l'uovo da colpire in tempo, i cannoni da togliere uno alla volta.
class_name FirstLook
extends PixelStage

const HIGH := 92.0                 # altezza in pixel d'arte
const CYCLE := { "volanti": 5.2, "covata": 5.6, "colossi": 6.8 }
const SHOTS := [0.9, 1.9, 2.9, 3.9, 5.0]      # Colossi: quando si rompe ogni cannone, e poi lo scafo

var family := ""
var _back: Node2D
var _ships: Node2D
var _front: Node2D
var _light: Node2D


func _init() -> void:
	super()
	_back = _layer(_draw_back)
	_ships = _layer(_draw_ships)
	_front = _layer(_draw_front)
	_light = _layer(_draw_light, true)


func show_ships(encounter: Dictionary) -> void:
	family = encounter.get("family", "")
	dress(_ships, SortieStage.coat_of(encounter))


func _process(delta: float) -> void:
	if not is_visible_in_tree() or size.y < 10.0:
		return
	_clock += delta
	_fit(HIGH, 620.0)
	for node in [_back, _ships, _front, _light]:
		node.queue_redraw()
	queue_redraw()


## A che punto è la scenetta, in secondi.
func _time() -> float:
	return fposmod(_clock, CYCLE.get(family, 5.0))


func _middle() -> float:
	return view.size.x / 2.0


## La navicella che combatte: resta in basso e va dove serve.
func _hero() -> Vector2:
	var t := _time()
	var x := _middle()
	match family:
		"volanti":
			x += 26.0 * sin(t * 1.3)
		"covata":
			x += 34.0 if t > 3.4 else 34.0 * smoothstep(0.4, 1.4, t)
		"colossi":
			var stops: Array = SortieGame.GUNS.map(func(g): return g.x) + [0.0]
			for i in SHOTS.size():
				if t < SHOTS[i] + 0.1 or i == SHOTS.size() - 1:
					var from: float = stops[i - 1] if i > 0 else 0.0
					x += lerpf(from, stops[i], smoothstep(SHOTS[i] - 0.8, SHOTS[i] - 0.35, t))
					break
	return Vector2(x, view.size.y - 14.0)


# --- Disegno ---

func _draw_back() -> void:
	_back.draw_rect(Rect2(Vector2.ZERO, view.size), Color("#0a0c1e"))
	for key: Array in [["spazio", 0.0], ["stelle_a", 3.0], ["stelle_b", 8.0], ["stelle_c", 18.0]]:
		var tex := PixelArt.texture(CombatArt.info("sortie", "sfondo").get(key[0], ""))
		if tex != null:
			var y := fposmod(_clock * key[1], tex.get_height())
			for k in 2:
				_back.draw_texture(tex, Vector2(roundf((view.size.x - tex.get_width()) / 2.0), roundf(y - k * tex.get_height())))


func _sprite(key: String, col: int, row: int, at: Vector2, tint := Color.WHITE, node: Node2D = _ships) -> void:
	var info := CombatArt.info("sortie", key)
	var tex := PixelArt.texture(info.get("image", ""))
	if tex == null:
		return
	var cell := PixelArt.vec(info["size"])
	var pivot: Vector2 = PixelArt.vec(info["anchor"]) if info.has("anchor") else cell / 2.0
	node.draw_texture_rect_region(tex, Rect2((at - pivot).round(), cell), Rect2(Vector2(col, row) * cell, cell), tint)


func _row(kind: String) -> int:
	return maxi((CombatArt.info("sortie", "aliene").get("rows", []) as Array).find(kind), 0)


func _draw_ships() -> void:
	var t := _time()
	var frame := int(_clock * 9.0)
	match family:
		"volanti":
			for i in 5:
				var p := _bird(i, t)
				if t < _shot_down(i):
					_sprite("aliene", (frame + i * 3) % 8, _row("volanti"), p)
		"covata":
			_sprite("aliene", frame % 8, _row("covata"), Vector2(_middle() + 34.0, 24.0 + sin(_clock * 1.6) * 1.5))
			# il primo uovo si apre, il secondo si colpisce in tempo
			if t > 0.4 and t < 2.4:
				var ripe := t > 1.5 and int(_clock * 14.0) % 2 == 0
				_sprite("aliene", frame % 8, _row("uovo"), _egg(t), Color(1.9, 1.9, 1.9) if ripe else Color.WHITE)
			elif t >= 2.4 and t < 3.5:
				for side: float in [-1.0, 1.0]:
					_sprite("aliene", frame % 8, _row("piccolo"), _egg(2.4) + Vector2(side * (9.0 + 30.0 * (t - 2.4)), 26.0 * (t - 2.4)))
			if t > 3.5 and t < 4.5:
				_sprite("aliene", frame % 8, _row("uovo"), _egg(t - 3.1))
		"colossi":
			if t > SHOTS[-1] + 0.25:
				return
			var at := _giant_spot()
			_sprite("colosso", int(_clock * 5.0) % 8, 0, at)
			for i in SortieGame.GUNS.size():
				_sprite("cannoni", 4 if t > SHOTS[i] else int(_clock * 6.0 + i) % 4, 0, at + SortieGame.GUNS[i], Color(5, 5, 5) if absf(t - SHOTS[i]) < 0.06 else Color.WHITE)


func _giant_spot() -> Vector2:
	return Vector2(_middle() + sin(_clock * 0.7) * 3.0, 34.0)


## Lo stormo: a freccia, da un lato all'altro; ne resta indietro qualcuno.
func _bird(i: int, t: float) -> Vector2:
	var place := Vector2(-ceilf(i / 2.0) * 34.0, (1.0 if i % 2 == 0 else -1.0) * ceilf(i / 2.0) * 11.0)
	return Vector2(-40.0 + t * (view.size.x + 190.0) / CYCLE["volanti"], 38.0 + 3.0 * sin(t * 2.0)) + place


func _shot_down(i: int) -> float:
	return [2.6, 2.9, 99.0, 3.3, 99.0][i]


func _egg(t: float) -> Vector2:
	return Vector2(_middle() + 34.0 + sin(t * 3.0) * 2.0, 40.0 + (t - 0.4) * 12.0)


func _draw_front() -> void:
	var t := _time()
	var hero := _hero()
	_sprite("navicelle", int(_clock * 10.0) % 8, 0, hero, Color.WHITE, _front)
	match family:
		"volanti":
			for i in 5:
				if t > _shot_down(i) - 0.35 and t < _shot_down(i):      # il colpo parte prima, e lo aspetta più avanti
					_bolt(hero, _bird(i, _shot_down(i)), (t - _shot_down(i) + 0.35) / 0.35)
				_boom(_bird(i, _shot_down(i)), t - _shot_down(i))
		"covata":
			if t > 4.2 and t < 4.5:
				_bolt(hero, _egg(1.4), (t - 4.2) / 0.3)
			_boom(_egg(1.4), t - 4.5)
		"colossi":
			for i in SHOTS.size():
				var goal: Vector2 = _giant_spot() + (SortieGame.GUNS[i] if i < SortieGame.GUNS.size() else Vector2(0, 8))
				if t > SHOTS[i] - 0.3 and t < SHOTS[i]:
					_bolt(hero, goal, (t - SHOTS[i] + 0.3) / 0.3)
				_boom(goal, t - SHOTS[i])
			for k in 6:
				_boom(_giant_spot() + Vector2([-44, 38, -20, 18, 50, -4][k], [2, -8, -14, 10, 6, -2][k]), t - SHOTS[-1] - 0.08 * k)


func _bolt(from: Vector2, to: Vector2, k: float) -> void:
	var p := (from + Vector2(0, -16)).lerp(to, k)
	var dir := (to - from).normalized()
	_front.draw_line(p - dir * 9.0, p, Color("#ff5a3c"), 3.0)
	_front.draw_line(p - dir * 6.0, p, Color.WHITE, 1.0)


func _boom(at: Vector2, t: float) -> void:
	if t >= 0.0 and t < 0.6:
		_draw_strip(_front, CombatArt.info("sortie", "effetti").get("esplosione", {}), int(t / 0.6 * 10.0), at)


func _draw_light() -> void:
	_radial_at(_light, _hero() + Vector2(0, 15), 14.0, Color(0.35, 0.65, 1.0, 0.5))
