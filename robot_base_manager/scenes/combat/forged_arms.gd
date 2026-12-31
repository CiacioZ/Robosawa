# forged_arms.gd - I colpi delle quattro armi dell'Armeria, visti nella scena del Boss (2026-12-31)
# L'Arpione che parte col suo cavo, la vampa del Lanciafiamme, la Trivella che scava, il Raggio Gelante.
# È un pezzo di BossStage: direct() decide che cosa fanno i due, draw() disegna gli effetti.
class_name ForgedArms
extends RefCounted

const FLAME_SPEED := 0.34          # quanto ci mette una vampa ad arrivare

var stage: BossStage


func _init(boss_stage: BossStage) -> void:
	stage = boss_stage


## Il Robot colpisce. t: secondi dall'inizio dello scambio. Ritorna quando arriva il colpo (-1 se l'arma
## non è di quelle dell'Armeria).
func direct(command: String, t: float, chest: Vector2) -> float:
	var robot: Dictionary = stage._robot
	var kind := BossStage.robot_kind()
	match command:
		"arpione":
			robot["anim"] = "maglio"
			robot["t"] = minf(t, 0.2)
			var from: Vector2 = robot["at"] + stage.point(kind, "maglio", "pugno", Vector2(26, -84)) + Vector2(14, 0)
			if t > 0.2 and stage._once("suono"):
				Audio.play("cavo")
			var out := clampf((t - 0.2) / 0.26, 0.0, 1.0)
			if t > 0.58:       # tira: tutto il Robot si piega all'indietro
				robot["at"] += Vector2(roundf(-12.0 * sin(clampf((t - 0.58) / 0.5, 0.0, 1.0) * PI)), 0)
			if t > 0.2 and t < 1.3:
				stage._effects.append(["arpione", from, from.lerp(chest, out), t, 1.0 - clampf((t - 1.05) / 0.25, 0.0, 1.0)])
			return 0.46
		"lanciafiamme":
			robot["anim"] = "raggio"
			robot["t"] = t
			if t > 0.12 and stage._once("suono"):
				Audio.play("fiamme")
			if t > 0.1:
				stage._effects.append(["vampa", robot["at"] + stage.point(kind, "raggio", "petto", Vector2(20, -84)), chest, t - 0.1])
			return 0.44
		"trivella":
			var reach := maxf(chest.x - stage.robot_spot().x - 92.0, 16.0)
			var go := clampf((t - 0.06) / 0.32, 0.0, 1.0)
			var back := clampf((t - 0.98) / 0.36, 0.0, 1.0)
			robot["anim"] = "maglio" if t < 1.05 else "idle"
			robot["t"] = minf(t * 0.7, 0.2) if t < 1.05 else -1.0
			robot["ghost"] = go > 0.0 and go < 1.0
			robot["at"] += Vector2(roundf(reach * go * go * (1.0 - back * back * (3.0 - 2.0 * back))), 0)
			if t > 0.1 and stage._once("suono"):
				Audio.play("trivella")
			if t > 0.4 and t < 0.98:
				stage._shake = maxf(stage._shake, 2.5)
				if randf() < 0.6:
					stage._burst(chest, 3, Vector2(-120, -60), Color("#ffd86a"))
			if t < 1.05:
				stage._effects.append(["trivella", robot["at"] + stage.point(kind, "maglio", "pugno", Vector2(26, -84)) + Vector2(30, 0), t])
			return 0.44
		"raggio_gelante":
			robot["anim"] = "raggio"
			robot["t"] = t
			if t > 0.16 and stage._once("suono"):
				Audio.play("gelo")
			if t > 0.18 and t < 1.0:
				stage._beam("raggio_gelo", robot["at"] + stage.point(kind, "raggio", "petto", Vector2(20, -84)), chest, t)
			return 0.28
	return -1.0


## Disegna un effetto, se è suo. Ritorna false se non lo conosce.
func draw(node: Node2D, e: Array) -> bool:
	match e[0]:
		"arpione":
			_draw_cable(node, e[1], e[2], 1.0 if e[3] > 0.5 else 0.0, e[4])
			stage._strip(node, "arpione", 0, e[2] + Vector2(-6, 0), Color(1, 1, 1, e[4]))
		"vampa":
			_draw_flames(node, e[1], e[2], e[3])
		"trivella":
			stage._strip(node, "trivella", int(e[2] * 30.0) % 4, e[1])
		"fiamme":
			for i in 5:
				var at: Vector2 = e[1] + Vector2([-34, -14, 8, 26, 42][i], [-4, 3, -2, 4, -6][i])
				stage._strip(node, "fiammella", (int(stage._clock * 11.0) + i * 2) % 6, at + Vector2(0, -12))
			for i in 4:
				var high: Vector2 = stage.boss_center() + Vector2([-22, 6, 24, -6][i], [-16, -30, -4, 16][i])
				stage._strip(node, "fiammella", (int(stage._clock * 12.0) + i * 3) % 6, high)
		"ghiaccio":
			stage._strip(node, "ghiaccio", 0, e[1] + Vector2(-2, -10))
		"ancora":
			var foot: Vector2 = e[1] + Vector2(-60, 0)
			foot.y = stage.ground() + 2.0
			_draw_cable(node, foot, e[1], 1.0, 1.0)
			node.draw_colored_polygon(PackedVector2Array([foot + Vector2(-7, 4), foot + Vector2(0, -7), foot + Vector2(7, 4)]), Color("#707884"))
		_:
			return false
	return true


## Il cavo d'acciaio: teso è una linea dritta, se no fa la pancia.
func _draw_cable(node: Node2D, from: Vector2, to: Vector2, tight: float, alpha: float) -> void:
	var sag := (1.0 - tight) * from.distance_to(to) * 0.14
	var points := PackedVector2Array()
	for i in 13:
		var k := i / 12.0
		points.append((from.lerp(to, k) + Vector2(0, sag * sin(k * PI))).round())
	node.draw_polyline(points, Color(Color("#14101f"), alpha), 4.0)
	node.draw_polyline(points, Color(Color("#e0d6be"), alpha), 2.0)
	for i in range(1, 12):
		node.draw_rect(Rect2(points[i] - Vector2.ONE, Vector2(2, 2)), Color(Color("#787064"), alpha))


## Tante vampate, una dietro l'altra, che si allargano man mano che arrivano; vicino all'ugello un getto solo.
func _draw_flames(node: Node2D, from: Vector2, to: Vector2, t: float) -> void:
	for i in 44:
		var age := t - i * 0.02
		if age <= FLAME_SPEED * 0.3 or age > FLAME_SPEED + 0.42:
			continue
		var k := age / FLAME_SPEED
		var wild := sin(i * 12.9 + 4.0)
		var at := from.lerp(to, minf(k, 1.0)) + Vector2(cos(i * 7.3) * 7.0 + maxf(k - 1.0, 0.0) * 26.0 * wild, wild * 19.0 * minf(k, 1.3) - maxf(k - 1.0, 0.0) * 34.0)
		stage._strip_scaled(node, "vampa", clampi(2 + int(age / (FLAME_SPEED + 0.42) * 7.0), 2, 8), at, lerpf(0.55, 1.35, minf(k, 1.0)) * (0.85 + 0.25 * absf(cos(i * 5.1))))
	if t > 0.92:
		return
	var along := (to - from).normalized()
	var across := Vector2(-along.y, along.x)
	var far := from.distance_to(to) * minf(t / 0.2, 1.0)
	for ring: Array in [[0.80, 13.0, Color("#e2461c")], [0.68, 9.5, Color("#ff8a2a")], [0.52, 6.5, Color("#ffd65a")], [0.34, 3.5, Color("#fffbe0")]]:
		var tip: float = far * ring[0] * (1.0 + 0.09 * sin(t * 61.0 + ring[1]))
		var shape := PackedVector2Array()
		for side: float in [-1.0, 1.0]:
			var edge := []
			for k in 9:      # si allarga, poi finisce a punta, e i bordi tremano
				var u := k / 8.0
				var wide: float = (2.5 + ring[1] * sin(pow(u, 0.8) * PI) + (2.4 * sin(t * 47.0 * side + k * 2.1) if k > 1 else 0.0)) * (1.0 - pow(u, 6.0))
				edge.append((from + along * tip * u + across * side * maxf(wide, 0.0)).round())
			if side > 0.0:
				edge.reverse()
				edge = edge.slice(1)
			shape.append_array(PackedVector2Array(edge))
		node.draw_colored_polygon(shape, ring[2])
	node.draw_circle(from.round(), 7.0, Color("#ffe07a"))
	node.draw_circle(from.round(), 4.0, Color("#ffffff"))


func draw_light(node: Node2D, e: Array) -> void:
	match e[0]:
		"vampa":
			if e[3] < 1.0:
				stage._radial_at(node, e[1], 50.0, Color(1.0, 0.6, 0.2, 0.7))
				stage._radial_at(node, (e[1] as Vector2).lerp(e[2], clampf(e[3] / FLAME_SPEED, 0.0, 1.0)), 110.0, Color(1.0, 0.45, 0.12, 0.6))
		"ghiaccio":
			stage._radial_at(node, e[1] + Vector2(0, -14), 60.0, Color(0.4, 0.8, 1.0, 0.35))
		"raggio":
			if e[1] == "raggio_gelo":
				stage._radial_at(node, e[3], 80.0, Color(0.4, 0.8, 1.0, 0.7))
