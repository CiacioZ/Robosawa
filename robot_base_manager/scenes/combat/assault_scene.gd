# assault_scene.gd - Quello che si vede solo nell'assalto finale (2026-12-30): l'Imperatore che si
# trasforma, la corazza che si apre e si richiude, la macchina che spara dalla base (una scena per ogni
# Tesi) e i suoi effetti negli scambi dopo. È un pezzo di BossStage, a parte perché serve una volta sola.
class_name AssaultScene
extends RefCounted

## Il colore della macchina di ogni Tesi
const COLORS := {
	GameData.EnergyType.NUCLEARE: Color("#ffa030"), GameData.EnergyType.PSICOTRONICA: Color("#ff78d2"),
	GameData.EnergyType.XENOBIOLOGIA: Color("#8cf060"), GameData.EnergyType.FOTONICA: Color("#ffe890"),
	GameData.EnergyType.QUANTISTICA: Color("#66e4ff"), GameData.EnergyType.MAGNETICA: Color("#74a4ff"),
}
## Il varco nello sfondo (oltre.py), da cui arrivano i colpi della macchina
const GATE := Vector2(474, 146)
const CUT := 1.35                  # quanto resta sullo schermo la macchina che spara
const HITS := BossDuel.MACHINE_HITS
const PEAK := BossDuel.TRANSFORM_PEAK
const SLAM := PEAK + 1.5           # la corazza si chiude
const RED := Color("#ff3a3a")
const BOLTS := [1.3, 1.75, 2.1, 2.35, 2.55, 2.7, 2.85]      # i fulmini che lo svegliano

var stage: BossStage
var _was_open := false
var _closed_at := -9.0


func _init(boss_stage: BossStage) -> void:
	stage = boss_stage


func _cm() -> CombatManager:
	return stage.duel.cm


func color() -> Color:
	return COLORS.get(GameState.energy_type, Color.WHITE)


## La corazza si vede aperta: finché dura un colpo della macchina, e un attimo quando nasce.
func armour_open() -> bool:
	var duel := stage.duel
	if duel.stage == BossDuel.Stage.TRANSFORM:
		return duel.stage_time < SLAM
	if duel.stage == BossDuel.Stage.MACHINE and duel.stage_time < HITS:
		return false
	return not _cm().is_armoured()


## Da dove arrivano i colpi: dal varco, o dal cielo se è l'Imperatore a essere venuto sulla Terra.
func gate() -> Vector2:
	return stage._origin() + GATE if _cm().beyond else Vector2(stage.view.size.x * 0.16, -40.0)


func _head() -> Vector2:
	return stage.part_spot("testa")


func _alone(at: Vector2, radius: float, tint: Color, alpha: float) -> void:
	stage._effects.append(["alone", at, radius, Color(tint, clampf(alpha, 0.0, 1.0))])


# --- La trasformazione ---

func direct_transform(t: float) -> void:
	var boss := stage._boss
	if t < PEAK:
		var rage := clampf((t - BOLTS[0]) / (PEAK - BOLTS[0]), 0.0, 1.0)
		boss["anim"] = "sconfitto"
		boss["t"] = t
		boss["tint"] = Color.WHITE.lerp(Color(0.36, 0.22, 0.34), clampf(t / 1.1, 0.0, 1.0)).lerp(Color(3.2, 0.7, 0.6), rage * (0.6 + 0.4 * sin(stage._clock * 38.0)))
		if stage._once("cade"):
			Audio.play("morte_mostro")
		for i in 4:
			var f := (t - 0.15 - i * 0.2) / 0.7
			if f > 0.0 and f < 1.0:
				stage._effects.append(["esplosione", stage.boss_center() + Vector2([0, -28, 26, -6][i], [8, -20, 18, -40][i]), f])
				if stage._once("scoppio%d" % i):
					Audio.play("esplosione", 0.0, 0.9)
		if rage > 0.0:
			boss["at"] += Vector2(roundf(sin(stage._clock * 61.0) * 2.5 * rage), 0)
			_alone(stage.boss_center(), 50.0 + 170.0 * rage, RED, 0.2 + 0.5 * rage)
			stage._embers(boss["at"], 0.3 + rage)
			stage._shake = maxf(stage._shake, 3.5 * rage)
			if stage._once("sveglia"):
				Audio.play("carica", 0.0, 0.55)
			stage._label("NON È FINITA…", stage.boss_spot() + Vector2(0, -118), Color("#ff8a7a"), t - BOLTS[0], 26)
		for b: float in BOLTS:
			if t >= b and t < b + 0.16:
				if stage._once("fulmine%s" % b):
					Audio.play("guasto", 1.0, 0.7)
					stage._flash = maxf(stage._flash, 0.35)
					stage._burst(stage.boss_center(), 12, Vector2(0, -80), Color("#ff9a7a"))
		return
	var k := t - PEAK
	if stage._once("nasce"):
		stage._flash = 1.0
		stage._shake = 16.0
		Audio.play("esplosione_grande", 3.0, 0.7)
		Audio.play("ruggito_%d" % stage._roar(), 3.0, 0.6, 0.25)
		stage._burst(stage.boss_center(), 40, Vector2(0, -60), Color("#ffb070"))
	boss["anim"] = "carica_carica" if t < SLAM - 0.2 else "guardia" if t < SLAM + 0.5 else "idle"
	boss["tint"] = Color(6, 5, 5).lerp(Color.WHITE, clampf(k / 0.7, 0.0, 1.0))
	_alone(stage.boss_center(), 150.0 * exp(-k) + 60.0, RED, 0.5)
	if t >= SLAM:
		if stage._once("chiude"):
			Audio.play("porta_blindata", 2.0, 0.8)
			Audio.play("pugno", 0.0, 0.6, 0.1)
			stage._shake = maxf(stage._shake, 9.0)
			stage._burst(stage.boss_center(), 22, Vector2(0, -30), Color("#ffde74"))
		stage._label("SI CHIUDE NELLA CORAZZA", stage.boss_spot() + Vector2(0, -150), UiPalette.YELLOW, t - SLAM, 26)
	else:
		stage._embers(boss["at"], 0.6)
		stage._label("LA SUA SECONDA FORMA", stage.boss_spot() + Vector2(0, -150), Color("#ff8a7a"), k, 30)


# --- La macchina spara ---

func direct_machine(t: float) -> void:
	var boss := stage._boss
	var robot := stage._robot
	var c := color()
	if stage._once("ordine"):
		Audio.play("conferma")
		Audio.play("macchina_carica", 0.0, 1.0, 0.1)
	if t < CUT:
		robot["anim"] = "scudo"
		return
	if stage._once("parte"):
		Audio.play("macchina_spara")
		stage._shake = maxf(stage._shake, 3.0)
	if t < HITS:
		_alone(gate(), 40.0 + 60.0 * (t - CUT), c, 0.9)
		boss["anim"] = "guardia"
		return
	var k := t - HITS
	if stage._once("arriva"):
		stage._flash = 1.0
		stage._shake = 15.0
		Audio.play(_sound())
		stage._burst(stage.boss_center(), 34, Vector2(0, -50), c)
		stage._burst(stage.boss_center(), 14, Vector2(0, -80), Color("#ffde74"))
	if k < 1.0:
		boss["anim"] = "colpito"
		boss["t"] = minf(k, 0.2)
		boss["at"] += Vector2(roundf(16.0 * exp(-k * 3.0) + sin(stage._clock * 40.0) * 2.0 * exp(-k * 2.0)), 0)
	if k < 0.12:
		boss["tint"] = Color(6, 6, 6)
	_alone(stage.boss_center(), 170.0 * exp(-k * 1.6) + 40.0, c, 0.7 * exp(-k))
	var shot: Dictionary = stage.duel.shot
	stage._label("CORAZZA %s" % ("DISTRUTTA" if GameState.energy_type == GameData.EnergyType.NUCLEARE else "APERTA"), stage.boss_spot() + Vector2(0, -150), UiPalette.YELLOW, k - 0.1, 28)
	if shot.get("dealt", 0) > 0:
		stage._label("−%d" % shot["dealt"], stage.boss_spot() + Vector2(0, -112), Color("#ffe26b"), k - 0.1, 40)
	if shot.get("healed", 0) > 0:
		stage._label("+%d HP" % shot["healed"], stage.robot_spot() + Vector2(0, -132), Color("#9af07a"), k - 0.1, 34)
	elif GameState.energy_type != GameData.EnergyType.NUCLEARE:
		var ours: bool = GameState.energy_type in [GameData.EnergyType.XENOBIOLOGIA, GameData.EnergyType.QUANTISTICA, GameData.EnergyType.MAGNETICA]
		stage._label(AssaultData.MACHINES[GameState.energy_type]["label"], (stage.robot_spot() + Vector2(0, -132)) if ours else stage.boss_spot() + Vector2(0, -116), c, k - 0.4, 24)


func _sound() -> String:
	return { GameData.EnergyType.NUCLEARE: "macchina_testata", GameData.EnergyType.PSICOTRONICA: "macchina_mente", GameData.EnergyType.XENOBIOLOGIA: "macchina_radici",
		GameData.EnergyType.FOTONICA: "macchina_luce", GameData.EnergyType.QUANTISTICA: "macchina_portale", GameData.EnergyType.MAGNETICA: "macchina_scudo" }.get(GameState.energy_type, "esplosione_grande")


## L'attacco che gli torna addosso: i colpi entrano nel portale davanti al Robot ed escono da quello
## che ha sopra la testa.
func direct_return(t: float) -> void:
	var boss := stage._boss
	if t < 0.75:
		boss["anim"] = "raffica_carica" if t < 0.25 else "raffica"
		boss["t"] = -1.0 if t < 0.25 else t - 0.25
		if t > 0.3 and stage._once("sparo"):
			Audio.play("laser_nemico", 2.0, 0.7)
	for i in 4:
		var f := (t - 0.3 - i * 0.12) / 0.4
		var from: Vector2 = stage.boss_center() + Vector2(-34, -14)
		if f > 0.0 and f < 1.0:
			stage._effects.append(["plasma", from.lerp(_front_portal(), f), int(stage._clock * 18.0 + i) % 4])
		var g := (t - 1.0 - i * 0.12) / 0.3
		if g > 0.0 and g < 1.0:
			stage._effects.append(["plasma", _top_portal().lerp(stage.boss_center() + Vector2(i * 9 - 14, -20), g), int(stage._clock * 18.0 + i) % 4])
	if t > 1.25:
		stage._land_hit("ritorno", stage.boss_center() + Vector2(0, -20), t - 1.25, stage.duel.returned, true, "devastante")
		if t < 2.0:
			boss["anim"] = "colpito"
			boss["t"] = t - 1.25
	stage._label("IL SUO ATTACCO TORNA INDIETRO!", stage.robot_spot() + Vector2(40, -146), color(), t - 0.7, 26)


func _front_portal() -> Vector2:
	return stage.robot_spot() + Vector2(58, -70)


func _top_portal() -> Vector2:
	return stage.boss_spot() + Vector2(0, -158)


# --- Durante gli scambi ---

## La corazza che si richiude, e gli effetti della macchina che durano ancora.
func direct_status() -> void:
	var open := armour_open()
	if _was_open and not open and _cm().is_second_form() and stage.duel.stage != BossDuel.Stage.TRANSFORM:
		_closed_at = stage._clock
		Audio.play("porta_blindata", 0.0, 0.85)
		stage._shake = maxf(stage._shake, 5.0)
	_was_open = open
	var age := stage._clock - _closed_at
	if age < 1.3:
		stage._label("LA CORAZZA SI RICHIUDE", stage.boss_spot() + Vector2(0, -150), Color("#c8d6e0"), age, 24)
	if stage.duel.auto or not _cm().machine_works(GameData.EnergyType.PSICOTRONICA):
		return
	if stage._boss["anim"] == "idle" and stage.duel.stage in [BossDuel.Stage.DECIDE, BossDuel.Stage.CALIBRATE]:
		stage._boss["anim"] = "guardia"
		stage._boss["at"] += Vector2(roundf(sin(stage._clock * 3.0) * 4.0), 0)


# --- Disegno ---

func draw_front(node: Node2D) -> void:
	var duel := stage.duel
	match duel.stage:
		BossDuel.Stage.TRANSFORM:
			_draw_transform(node, duel.stage_time)
			return
		BossDuel.Stage.MACHINE:
			if duel.stage_time < CUT:
				_draw_cut_in(node, duel.stage_time)
			else:
				_draw_shot(node, duel.stage_time)
			if duel.stage_time < HITS:
				return
	if _cm().machine.get("left", 0) > 0:
		_draw_status(node)
	if duel.command == "colpo_finale" and duel.last_result.get("joint", false) and duel.stage in [BossDuel.Stage.STRIKE, BossDuel.Stage.OVER, BossDuel.Stage.AFTER]:
		_draw_joint(node, duel.stage_time)


func _ellipse(node: Node2D, at: Vector2, radii: Vector2, tint: Color, width := 2.0, from := 0.0, to := TAU) -> void:
	var points := PackedVector2Array()
	var n := maxi(int(24 * absf(to - from) / TAU), 4)
	for i in n + 1:
		points.append((at + Vector2.from_angle(lerpf(from, to, float(i) / n)) * radii).round())
	node.draw_polyline(points, tint, width)


## Una scarica spezzata da un punto all'altro: cambia forma a ogni fotogramma.
func _bolt(node: Node2D, from: Vector2, to: Vector2, tint: Color, width := 3.0, wild := 16.0) -> void:
	var points := PackedVector2Array([from])
	for i in range(1, 9):
		var side := (to - from).normalized().orthogonal()
		points.append((from.lerp(to, i / 9.0) + side * randf_range(-wild, wild)).round())
	points.append(to)
	node.draw_polyline(points, tint, width)
	node.draw_polyline(points, Color(1, 1, 1, tint.a), maxf(width - 2.0, 1.0))


func _draw_transform(node: Node2D, t: float) -> void:
	for b: float in BOLTS:
		if t >= b and t < b + 0.16:
			_bolt(node, Vector2(stage.boss_spot().x + sin(b * 40.0) * 60.0, -6), stage.boss_center(), Color("#ff6a5a"), 4.0)
	for start: float in [PEAK, PEAK + 0.12, SLAM]:
		var k := (t - start) / 0.8
		if k > 0.0 and k < 1.0:
			_ellipse(node, stage.boss_center(), Vector2(1.0, 0.62) * (20.0 + 300.0 * k), Color(Color("#ffd2a0") if start < SLAM else Color("#ffde74"), 1.0 - k), 5.0 - 3.0 * k)


## La macchina, nella base, mentre spara: una fascia di traverso con il suo colore.
func _draw_cut_in(node: Node2D, t: float) -> void:
	var w := float(stage.view.size.x)
	var open := clampf(t / 0.12, 0.0, 1.0) * clampf((CUT - t) / 0.12, 0.0, 1.0)
	var y := 96.0
	var half := 52.0 * open
	var c := color()
	var slant := 22.0
	var band := func(h: float, tint: Color) -> void:
		node.draw_colored_polygon(PackedVector2Array([Vector2(-4, y - h + slant), Vector2(w + 4, y - h - slant), Vector2(w + 4, y + h - slant), Vector2(-4, y + h + slant)]), tint)
	if half < 2.0:
		return
	band.call(half + 4.0, Color("#0b0916"))
	band.call(half + 2.0, c)
	band.call(half, Color("#10142c").lerp(c, 0.22))
	var step := int(stage._clock * 24.0)
	for i in 26:       # linee di velocità
		var h := fposmod(sin(i * 91.7 + step * 3.1) * 4375.5, 1.0)
		var x := fposmod(sin(i * 37.3 + step * 7.7) * 9871.3, 1.0) * w
		var yy := y + (h * 2.0 - 1.0) * (half - 4.0) + slant * (1.0 - 2.0 * x / w)
		node.draw_rect(Rect2(roundf(x), roundf(yy), 30 + 80 * h, 1), Color(c.lightened(0.4), 0.5))
	var m: Dictionary = PixelArt.room_info(RoomData.RoomType.CANTIERE).get("machine", {})
	var tex := PixelArt.texture(m.get("image", "")) if not m.is_empty() else null
	if tex == null:
		return
	var cell := PixelArt.vec(m["size"])
	var enter := 1.0 - pow(1.0 - clampf(t / 0.3, 0.0, 1.0), 3.0)
	var at := Vector2(lerpf(-60.0, w * 0.24, enter) + t * 6.0, y + slant * 0.5)
	var frame := int(m["built"]) + int(stage._clock * 10.0) % int(m["running"])
	node.draw_circle(at, 30.0 + 6.0 * sin(stage._clock * 22.0) + 14.0 * t, Color(c, 0.35))
	node.draw_texture_rect_region(tex, Rect2((at - cell / 2.0).round(), cell), Rect2(Vector2(frame, GameState.energy_type) * cell, cell))


## Il colpo in volo e quando arriva, uno per Tesi.
func _draw_shot(node: Node2D, t: float) -> void:
	var fly := clampf((t - CUT) / (HITS - CUT), 0.0, 1.0)
	var k := t - HITS
	var c := color()
	var from := gate()
	var goal := stage.boss_center()
	match GameState.energy_type:
		GameData.EnergyType.NUCLEARE:
			if k < 0.0:
				_draw_warhead(node, from, goal, fly * fly)
			else:
				_draw_mushroom(node, goal, k)
		GameData.EnergyType.PSICOTRONICA:
			for i in 6:
				var f := clampf((t - CUT - i * 0.13) / (HITS - CUT), 0.0, 1.2)
				if f > 0.0 and f < 1.0:
					_ellipse(node, from.lerp(_head(), f), Vector2(0.7, 1.0) * (8.0 + 24.0 * f), Color(c.lightened(0.5 if i % 2 == 0 else 0.0), 1.0 - f * 0.4), 2.0)
			for i in 4:
				var g := fposmod(k * 1.1 + i * 0.25, 1.0)
				if k > 0.0:
					_ellipse(node, _head(), Vector2(1.0, 0.6) * (10.0 + 80.0 * g), Color(c, (1.0 - g) * clampf(1.9 - k, 0.0, 1.0)), 3.0)
		GameData.EnergyType.XENOBIOLOGIA:
			var nest := stage.robot_spot() + Vector2(4, -70)
			for i in 14:
				var f := clampf((t - CUT - i * 0.03) / (HITS - CUT), 0.0, 1.0)
				if f > 0.0 and f < 1.0:
					var p := from.lerp(nest, f * f) + Vector2(sin(f * 9.0 + i * 2.0), cos(f * 7.0 + i)) * 12.0 * (1.0 - f)
					node.draw_rect(Rect2(p.round() - Vector2(2, 2), Vector2(4, 4) if i % 3 == 0 else Vector2(3, 3)), c.lightened(0.1 * (i % 5)))
			if k > 0.0:
				_draw_helix(node, stage.robot_spot(), k)
				_draw_roots(node, stage.boss_spot(), clampf(k / 0.5, 0.0, 1.0), clampf(1.9 - k, 0.0, 1.0))
		GameData.EnergyType.FOTONICA:
			if k < 0.0:
				node.draw_line(from, goal, Color(c, 0.4 + 0.5 * fly), 1.0 + 2.0 * fly)
				node.draw_circle(from, 4.0 + 12.0 * fly, Color.WHITE)
			else:
				_draw_ray(node, from, goal, 26.0 * exp(-k * 1.4), c)
		GameData.EnergyType.QUANTISTICA:
			if k < 0.0:
				for i in 9:
					var f := clampf(fly * 1.3 - i * 0.05, 0.0, 1.0)
					var p := from.lerp(_front_portal(), f) + Vector2(sin(i * 2.4 + stage._clock * 9.0), cos(i * 3.1)) * 9.0
					node.draw_set_transform(p.round(), i * 0.7 + stage._clock * 4.0)
					node.draw_rect(Rect2(-3, -3, 6, 6), Color(c.lightened(0.2 * (i % 3)), 0.9))
					node.draw_set_transform(Vector2.ZERO)
			else:
				_bolt(node, _front_portal(), stage.boss_center(), Color(c, clampf(0.6 - k, 0.0, 1.0)), 3.0)
		GameData.EnergyType.MAGNETICA:
			var core := stage.robot_spot() + Vector2(4, -66)
			if k < 0.0:
				for side in [-1.0, 1.0]:
					var points := PackedVector2Array()
					for i in 15:
						var f := fly * i / 14.0
						points.append(from.lerp(core, f) + (core - from).normalized().orthogonal() * side * sin(f * PI) * 34.0)
					node.draw_polyline(points, Color("#ff6a5a") if side > 0.0 else c, 3.0)
			else:
				for side in [-1.0, 1.0]:
					if k < 0.8:
						_bolt(node, core + Vector2(30, 20 * side), stage.boss_center() + Vector2(0, 34 * side), Color("#ff6a5a" if side > 0.0 else "#74a4ff", 1.0 - k), 3.0, 10.0)
	if k > 0.0 and k < 0.8:
		_ellipse(node, goal, Vector2(1.0, 0.62) * (20.0 + 330.0 * k), Color(c.lightened(0.4), 1.0 - k / 0.8), 4.0 - 3.0 * k)


## La Testata: il razzo del Cantiere, in picchiata.
func _draw_warhead(node: Node2D, from: Vector2, to: Vector2, f: float) -> void:
	var at := from.lerp(to, f)
	var dir := (to - from).normalized()
	for i in range(18, 0, -1):
		var p := from.lerp(to, maxf(f - i * 0.022, 0.0))
		var r := 2.0 + i * 0.5
		node.draw_circle((p + dir.orthogonal() * sin(i * 1.7) * i * 0.3).round(), r, Color("#ffc040") if i < 5 else Color(0.78, 0.76, 0.84, 0.7 - i * 0.034))
	var m: Dictionary = PixelArt.room_info(RoomData.RoomType.CANTIERE).get("machine", {})
	var tex := PixelArt.texture(m.get("image", "")) if not m.is_empty() else null
	if tex != null:
		var cell := PixelArt.vec(m["size"])
		node.draw_set_transform(at.round(), dir.angle() + PI / 2.0, Vector2.ONE * lerpf(0.4, 1.0, f))
		node.draw_texture_rect_region(tex, Rect2(Vector2(-18, -44), Vector2(36, 80)), Rect2(Vector2(int(m["built"]) * cell.x + cell.x / 2.0 - 18.0, 2), Vector2(36, 80)))
		node.draw_set_transform(Vector2.ZERO)


## Il fungo: una palla di fuoco che si allarga, poi il gambo e il cappello che salgono.
func _draw_mushroom(node: Node2D, at: Vector2, k: float) -> void:
	var foot := Vector2(at.x, stage.ground())
	var fade := clampf(1.9 - k, 0.0, 1.0)
	var grow := 1.0 - exp(-k * 3.4)
	var rise := 92.0 * (1.0 - exp(-k * 1.6))
	var cap := foot + Vector2(0, -34.0 - rise)
	var shades := [Color("#5a1420"), Color("#b8301e"), Color("#f07028"), Color("#ffc048"), Color("#fff4c0")]
	for n in 5:
		var size := (1.0 - n * 0.17) * grow
		var tint := Color(shades[n], fade)
		var wobble := sin(stage._clock * 9.0 + n) * 1.5
		node.draw_colored_polygon(PackedVector2Array([foot + Vector2(-30 * size, 0), cap + Vector2(-15 * size, 8), cap + Vector2(15 * size, 8), foot + Vector2(30 * size, 0)]), tint)
		for b in 5:        # il cappello, a sbuffi
			var side := (b - 2) / 2.0
			node.draw_circle((cap + Vector2(side * 44.0 * size + wobble, absf(side) * 13.0 * size)).round(), (27.0 - absf(side) * 8.0) * size, tint)
		node.draw_circle(foot + Vector2(0, -4), 34.0 * size, tint)


## Spore che salgono a spirale attorno al Robot: lo rigenerano.
func _draw_helix(node: Node2D, feet: Vector2, k: float) -> void:
	for i in 34:
		var f := fposmod(i / 34.0 + k * 0.5, 1.0)
		var a := i * 0.75 + k * 5.0
		var p := feet + Vector2(cos(a) * (34.0 - f * 10.0), -f * 130.0)
		if sin(a) > -0.3 or i % 2 == 0:
			node.draw_rect(Rect2(p.round() - Vector2.ONE, Vector2(3, 3)), Color(color().lightened(0.15 * (i % 4)), clampf(1.9 - k, 0.0, 1.0) * (1.0 - f * 0.6)))


## Radici spinose che escono da terra e strappano le piastre.
func _draw_roots(node: Node2D, feet: Vector2, grow: float, fade: float) -> void:
	for i in 6:
		var side := (i - 2.5) / 2.5
		var root := feet + Vector2(side * 54.0, 6)
		var top := feet + Vector2(side * 34.0, -60.0 - 14.0 * (i % 3))
		var bend := feet + Vector2(side * 92.0, -40.0)
		var last := root
		for n in range(1, 11):
			var f := n / 10.0 * grow
			var p := root.bezier_interpolate(root.lerp(bend, 0.6), bend, top, f).round()
			node.draw_line(last, p, Color(Color("#2a6a24"), fade), 6.0 - n * 0.35)
			node.draw_line(last, p, Color(Color("#7ade4a"), fade), 3.0 - n * 0.2)
			if n % 3 == 0:
				node.draw_line(p, p + Vector2(signf(-side) * 6.0, -5), Color(Color("#e8ffb0"), fade), 2.0)
			last = p


## Lo Specchio orbitale: un raggio di sole largo quanto il mostro.
func _draw_ray(node: Node2D, from: Vector2, to: Vector2, half: float, c: Color) -> void:
	if half < 0.8:
		return
	var side := (to - from).normalized().orthogonal()
	var end := to + (to - from).normalized() * 30.0
	for n in 3:
		var w: float = half * [1.0, 0.66, 0.34][n]
		node.draw_colored_polygon(PackedVector2Array([from - side * w * 0.35, end - side * w, end + side * w, from + side * w * 0.35]), [Color(c.darkened(0.12), 0.75), Color("#fff6c8"), Color.WHITE][n])
	node.draw_circle(from, half * 0.6, Color.WHITE)


## Un portale: due anelli che girano in senso opposto attorno al vuoto.
func _draw_portal(node: Node2D, at: Vector2, radii: Vector2) -> void:
	var points := PackedVector2Array()
	for i in 20:
		points.append(at + Vector2.from_angle(i * TAU / 20.0) * radii)
	node.draw_colored_polygon(points, Color("#0a1030", 0.85))
	var spin := stage._clock * 3.0
	for i in 3:
		_ellipse(node, at, radii, color(), 3.0, spin + i * TAU / 3.0, spin + i * TAU / 3.0 + 1.5)
		_ellipse(node, at, radii * 0.72, Color("#c890ff"), 2.0, -spin + i * TAU / 3.0, -spin + i * TAU / 3.0 + 1.2)


func _draw_status(node: Node2D) -> void:
	var c := color()
	match GameState.energy_type:
		GameData.EnergyType.PSICOTRONICA:
			for i in 3:
				var g := fposmod(stage._clock * 0.6 + i / 3.0, 1.0)
				_ellipse(node, _head(), Vector2(1.0, 0.5) * (12.0 + 26.0 * g), Color(c, 0.9 * (1.0 - g)), 2.0)
		GameData.EnergyType.FOTONICA:
			var eyes := _head() + Vector2(-8, 2)
			var r := 15.0 + 4.0 * sin(stage._clock * 7.0)
			for i in 4:
				var dir := Vector2.from_angle(i * PI / 4.0 + stage._clock * 0.4)
				node.draw_line(eyes - dir * r * (1.0 if i % 2 == 0 else 0.6), eyes + dir * r * (1.0 if i % 2 == 0 else 0.6), Color(c, 0.95), 2.0)
			node.draw_circle(eyes.round(), 5.0, Color.WHITE)
		GameData.EnergyType.QUANTISTICA:
			_draw_portal(node, _front_portal(), Vector2(15, 46))
			if stage.duel.returned > 0:
				_draw_portal(node, _top_portal(), Vector2(44, 10))
		GameData.EnergyType.MAGNETICA:
			_draw_dome(node, stage.robot_spot() + Vector2(4, -4), 74.0)


## Lo scudo planetario attorno al Robot: una cupola di linee di forza.
func _draw_dome(node: Node2D, at: Vector2, r: float) -> void:
	var hit := clampf(1.0 - (stage.duel.stage_time - _last_blow()) * 3.0, 0.0, 1.0)
	var points := PackedVector2Array()
	for i in 21:
		points.append((at + Vector2.from_angle(PI + i * PI / 20.0) * Vector2(r, r * 1.62)).round())
	node.draw_colored_polygon(points, Color(color(), 0.10 + 0.25 * hit))
	node.draw_polyline(points, Color(color().lightened(0.3 + 0.5 * hit), 0.9), 2.0 + 2.0 * hit)
	for i in range(1, 4):
		var side := (i - 2) * 0.55 + sin(stage._clock * 1.3) * 0.08
		var line := PackedVector2Array()
		for n in 13:
			line.append((at + Vector2(sin(n * PI / 12.0) * r * side, -cos(n * PI / 24.0) * r * 1.62)).round())
		node.draw_polyline(line, Color(Color("#ff8a7a") if i == 2 else color(), 0.4), 1.0)


func _last_blow() -> float:
	return stage.duel.blows_taken[-1][2] if not stage.duel.blows_taken.is_empty() else -9.0


## Il Colpo Finale congiunto: mentre il Robot spara, dal varco arriva anche la macchina.
func _draw_joint(node: Node2D, t: float) -> void:
	var k := t - 0.42
	if k > 0.0 and k < 0.9:
		_draw_ray(node, gate(), stage.boss_center(), 20.0 * (1.0 - k), color())


func draw_light(node: Node2D) -> void:
	var duel := stage.duel
	if duel.stage == BossDuel.Stage.MACHINE and duel.stage_time > CUT and duel.stage_time < HITS:
		var fly := (duel.stage_time - CUT) / (HITS - CUT)
		var ours: bool = GameState.energy_type in [GameData.EnergyType.XENOBIOLOGIA, GameData.EnergyType.QUANTISTICA, GameData.EnergyType.MAGNETICA]
		stage._radial_at(node, gate().lerp(stage.robot_spot() + Vector2(4, -70) if ours else stage.boss_center(), fly * fly), 60.0, Color(color(), 0.7))
	elif _cm().machine.get("left", 0) > 0 and duel.stage != BossDuel.Stage.MACHINE:
		match GameState.energy_type:
			GameData.EnergyType.FOTONICA:
				stage._radial_at(node, _head(), 70.0, Color(color(), 0.6))
			GameData.EnergyType.QUANTISTICA:
				stage._radial_at(node, _front_portal(), 60.0, Color(color(), 0.35))
			GameData.EnergyType.MAGNETICA:
				stage._radial_at(node, stage.robot_spot() + Vector2(0, -60), 100.0, Color(color(), 0.25))
			GameData.EnergyType.PSICOTRONICA:
				stage._radial_at(node, _head(), 50.0, Color(color(), 0.5))
