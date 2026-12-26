# boss_duel_panel.gd - Pannello della console nello scontro col Boss, disegnato con _draw
# In attesa della decisione: il Boss mostra che cosa prepara e il Robot la difesa scelta.
# In calibrazione: la barra delle frequenze con la zona verde (critico al centro) e l'ago che
# scorre. Poi l'esito dello scambio. Sotto la console, in pixel art (CombatArt, "boss"), il
# Robot e il Boss al tramonto sulla città eseguono le mosse dello scambio.
class_name BossDuelPanel
extends Control

signal clicked

const COLOR_BG := UiPalette.INK
const COLOR_BAR := UiPalette.RAISED
const COLOR_ZONE := Color(0.3, 0.8, 0.45)
const COLOR_CRIT := Color(0.6, 1.0, 0.6)
const COLOR_NEEDLE := UiPalette.YELLOW
const COLOR_ALARM := Color(1.0, 0.35, 0.3)

var duel: BossDuel


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _process(_delta: float) -> void:
	if duel != null and is_visible_in_tree():
		queue_redraw()   # la scena è animata anche quando lo scambio aspetta


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		clicked.emit()
		accept_event()


func _draw() -> void:
	if duel != null and CombatArt.available("boss"):
		_draw_pixel_art()
		return
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_BG)
	if duel == null:
		return
	var font := get_theme_default_font()
	match duel.stage:
		BossDuel.Stage.CALIBRATE:
			_draw_calibration(font, 1.0)
		BossDuel.Stage.FINISHER:
			_draw_finisher(font)
		BossDuel.Stage.DECIDE:
			draw_string(font, Vector2(16, size.y * 0.55), _intent_text(), HORIZONTAL_ALIGNMENT_LEFT, size.x - 32, 18, Color(1, 1, 1, 0.8))
		BossDuel.Stage.AFTER:
			if duel.command == "colpo_finale" and duel.last_result.get("dealt", 0) > 0:
				_draw_finisher_blast(font)
			else:
				draw_string(font, Vector2(16, size.y * 0.55), duel.message, HORIZONTAL_ALIGNMENT_LEFT, size.x - 32, 20,
					Color(1, 1, 1, 0.8))


## Che cosa prepara il Boss, per la striscia in alto.
func _intent_text() -> String:
	if duel.intent_hidden():
		return "Blackout: non si vede che cosa prepara il Boss"
	return "Il Boss prepara: %s" % BossDuel.INTENTS[duel.intent]["name"]


func _draw_timer(total: float) -> void:
	var left := clampf(1.0 - duel.stage_time / total, 0.0, 1.0)
	draw_rect(Rect2(0, size.y - 5, size.x * left, 5), COLOR_NEEDLE)


# --- Finisher ---

func _draw_finisher(font: Font) -> void:
	var f := duel.finisher
	if f == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.85, 0.3, 0.05))
	draw_rect(Rect2(0, 0, size.x, 46), Color(UiPalette.INK, 0.75))
	draw_string(font, Vector2(24, 32), "COLPO FINALE — " + f.message, HORIZONTAL_ALIGNMENT_LEFT, size.x - 48, 18, COLOR_NEEDLE)
	if f.stage == FinisherGame.Stage.SAFETY:
		# Tre coperture: aperte quelle già sbloccate
		for i in f.code.size():
			var box := Rect2(size.x / 2 - 150 + i * 110, size.y * 0.5 - 24, 80, 72)
			var open := i < f.unlocked
			draw_rect(box, COLOR_ZONE if open else COLOR_BAR)
			draw_rect(box, Color(1, 1, 1, 0.4), false, 2.0)
			draw_string(font, box.position + Vector2(0, 48), f.code[i], HORIZONTAL_ALIGNMENT_CENTER, 80, 32,
				Color(0, 0, 0, 0.8) if open else Color.WHITE)
		draw_rect(Rect2(0, size.y - 5, size.x * clampf(f.safety_time / (FinisherGame.SAFETY_SECONDS + 1.0), 0.0, 1.0), 5), COLOR_ALARM)
		return
	# Anelli che si stringono: uno per chi preme
	var n := f.rings.size()
	for i in n:
		var ring: Dictionary = f.rings[i]
		var center := Vector2((i + 0.5) / n * size.x, size.y * 0.55)
		var max_r := minf(size.y * 0.3, size.x / n * 0.4)
		draw_circle(center, max_r + 16, Color(UiPalette.INK, 0.6))
		draw_arc(center, 10, 0, TAU, 24, Color(1, 1, 1, 0.9), 3.0)
		var color := COLOR_NEEDLE
		if ring["score"] >= 0.0:
			color = COLOR_ZONE if ring["score"] >= 0.5 else COLOR_ALARM
		draw_arc(center, 10 + max_r * f.ring_radius(ring), 0, TAU, 48, color, 5.0 if ring == f.next_ring() else 3.0)
		var label: String = ring["label"] if ring["key"] == "SPAZIO" else "%s (%s)" % [ring["label"], ring["key"]]
		draw_string_outline(font, Vector2(center.x - 80, size.y - 10), label, HORIZONTAL_ALIGNMENT_CENTER, 160, 15, 4, UiPalette.INK)
		draw_string(font, Vector2(center.x - 80, size.y - 10), label, HORIZONTAL_ALIGNMENT_CENTER, 160, 15, Color.WHITE)


## Il colpo che parte: raggio verso il Boss e danno in grande.
func _draw_finisher_blast(font: Font) -> void:
	var fade := clampf(1.0 - duel.stage_time / BossDuel.AFTER_SECONDS, 0.0, 1.0)
	draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.25 * fade))
	var width := 30.0 + 60.0 * fade
	draw_rect(Rect2(size.x / 2 - width / 2, 0, width, size.y), Color(1.0, 0.85, 0.3, 0.6 * fade + 0.2))
	draw_string(font, Vector2(0, size.y * 0.5), "COLPO FINALE!  −%d" % duel.last_result.get("dealt", 0),
		HORIZONTAL_ALIGNMENT_CENTER, size.x, 40, Color.WHITE)


# --- Pixel art: la scena dello scontro ---

const ROBOT_X := 0.27
const BOSS_X := 0.73
## Mosse del Robot → posa di carica (in calibrazione) e posa dell'esecuzione
const CHARGE_POSES := {"maglio_perforante": "maglio_carica", "aggancio_magnetico": "maglio_carica",
	"attacco_combinato": "raggio_carica", "arma_a_chiamata": "raggio_carica", "scudo_energetico": "scudo",
	"manovra_evasiva": "evasione", "salto_temporale": "evasione", "colpo_finale": "finale"}
const STRIKE_POSES := {"maglio_perforante": "maglio", "aggancio_magnetico": "maglio",
	"attacco_combinato": "raggio", "arma_a_chiamata": "raggio", "scudo_energetico": "scudo",
	"manovra_evasiva": "evasione", "salto_temporale": "evasione", "colpo_finale": "finale"}

var _clock := 0.0


func _draw_pixel_art() -> void:
	_clock = Time.get_ticks_msec() / 1000.0
	var px := CombatArt.pixel_size(size.y, float(CombatArt.phase("boss").get("pixel_height", 100)))
	var ground := snappedf(size.y - 7 * px, px)
	_draw_backdrop(px, ground)
	_draw_fighters(px, ground)
	_draw_console_overlay(px)


## Tramonto col sole rosso a strisce (come nel logo), città in due piani, strada.
func _draw_backdrop(px: float, ground: float) -> void:
	var bands := [Color("#1a1030"), Color("#2a1840"), Color("#4a2050"), Color("#7a2c48"), Color("#b8443a"), Color("#e0763a")]
	var band_h := snappedf(ground / bands.size(), px)
	for i in bands.size():
		draw_rect(Rect2(0, i * band_h, size.x, band_h + px), bands[i])
	# sole
	var sun := CombatArt.snap(Vector2(size.x * 0.5, ground - 14 * px), px)
	var r := 22.0
	for row in range(-int(r), 1):
		var half := sqrt(r * r - row * row)
		if int(-row) % 5 == 2 and row < -3:
			continue   # strisce scure attraverso il sole
		draw_rect(Rect2(sun + Vector2(-floorf(half), row) * px, Vector2(floorf(half) * 2, 1) * px), Color("#d82e18"))
	# città: due file di palazzi con finestre accese
	for layer in 2:
		var color := Color("#2a1430") if layer == 0 else Color("#140a1c")
		var x := -fposmod(layer * 13.0, 9.0)
		var k := 0
		while x * px < size.x:
			var w := 6.0 + fposmod(k * 7.3 + layer * 3.0, 9.0)
			var h := (10.0 if layer == 0 else 5.0) + fposmod(k * 11.7 + layer * 5.0, 14.0 if layer == 0 else 10.0)
			draw_rect(Rect2(Vector2(x, 0) * px + Vector2(0, ground - h * px), Vector2(w, h) * px), color)
			if layer == 1:
				for wy in range(2, int(h) - 1, 3):
					for wx in range(1, int(w) - 1, 2):
						if fposmod(k * 3.1 + wx * 1.7 + wy * 2.3, 5.0) < 1.6:
							draw_rect(Rect2(Vector2(x + wx, 0) * px + Vector2(0, ground - (h - wy) * px), Vector2(px, px)),
								Color("#ffd25a", 0.8))
			x += w + 1.0
			k += 1
	draw_rect(Rect2(0, ground, size.x, size.y - ground), Color("#1b1b24"))
	draw_rect(Rect2(0, ground, size.x, px), Color("#3a3a4a"))
	var dash := 0.0
	while dash * px < size.x:
		draw_rect(Rect2(Vector2(dash, 0) * px + Vector2(0, ground + 3 * px), Vector2(4, 1) * px), Color("#ecaa11", 0.6))
		dash += 10.0


func _boss_row() -> int:
	var cm := duel.cm
	var rows: Array = CombatArt.info("boss", "boss").get("rows", [])
	if cm.encounter.get("name", "") == StoryData.BLACK_ROBOT and rows.has("robot_nero"):
		return rows.find("robot_nero")
	for key in [cm.encounter.get("ability", ""), cm.encounter.get("family", "")]:
		if key != "" and rows.has(key):
			return rows.find(key)
	return maxi(rows.find("invasori"), 0)


## Robot a sinistra e Boss a destra: le pose seguono le fasi dello scambio.
func _draw_fighters(px: float, ground: float) -> void:
	var t := duel.stage_time
	var robot_x := size.x * ROBOT_X
	var boss_x := size.x * BOSS_X
	var idle := "idle" if int(_clock * 2.0) % 2 == 0 else "idle_b"
	var robot_pose := idle
	var boss_pose := idle
	var robot_dx := 0.0
	var boss_dx := 0.0
	var robot_tint := Color.WHITE
	var boss_tint := Color.WHITE
	var effects := []    # [tipo, posizione, fotogramma o dati]
	var texts := []      # [testo, posizione, colore]
	var chest_y := ground - 37 * px
	var cmd := duel.command
	var result := duel.last_result
	var preparing := duel.stage in [BossDuel.Stage.DECIDE, BossDuel.Stage.CALIBRATE, BossDuel.Stage.FINISHER]
	if preparing and not duel.intent_hidden() and not duel.auto:
		# il Boss mostra che cosa prepara
		match duel.intent:
			"carica", "devastante":
				boss_pose = "carica_carica"
			"raffica":
				boss_pose = "raffica_carica"
			"guardia":
				effects.append(["barriera", Vector2(boss_x - 13 * px, ground - 26 * px), int(_clock * 4.0) % 2])
		if duel.intent in ["accumulo", "devastante"]:
			var glow := 0.5 + 0.5 * sin(_clock * (5.0 if duel.intent == "accumulo" else 12.0))
			boss_tint = Color.WHITE.lerp(Color(2.2, 1.5, 0.8), glow)
	match duel.stage:
		BossDuel.Stage.DECIDE:
			if not duel.auto:
				robot_pose = { "scudo": "scudo", "evasione": "evasione", "affondo": CHARGE_POSES.get(cmd, idle) }.get(duel.stance, idle)
		BossDuel.Stage.CALIBRATE:
			robot_pose = CHARGE_POSES.get(cmd, idle)
		BossDuel.Stage.FINISHER:
			robot_pose = "finale"
		BossDuel.Stage.AFTER:
			var k := t / BossDuel.AFTER_SECONDS
			var dealt: int = result.get("dealt", 0)
			var taken: int = result.get("taken", 0)
			if k < 0.5:
				# il Robot esegue la mossa
				var q := k / 0.5
				robot_pose = STRIKE_POSES.get(cmd, idle)
				if robot_pose == "maglio":
					robot_dx = (boss_x - robot_x) * 0.55 * minf(q * 2.0, 1.0)
				elif robot_pose == "evasione":
					robot_dx = -10 * px
				if robot_pose in ["raggio", "finale"] and dealt > 0:
					effects.append(["raggio", Vector2(robot_x + 14 * px, chest_y), Vector2(boss_x - 10 * px, chest_y),
						3.0 if robot_pose == "finale" else 1.0])
				if dealt > 0 and q > 0.3:
					boss_pose = "colpito"
					if q < 0.55:
						boss_tint = Color(4, 4, 4)
					effects.append(["impatto", Vector2(boss_x - 8 * px, chest_y), int((q - 0.3) / 0.7 * 4.0)])
					var label := "−%d" % dealt
					if duel.aim >= BossDuel.AIM_CRITICAL:
						label = "CRITICO! " + label
					texts.append([label, Vector2(boss_x, ground - 64 * px - q * 6 * px), Color("#ffe26b")])
				if cmd == "colpo_finale" and dealt > 0:
					for i in 3:
						effects.append(["esplosione", Vector2(boss_x + (i - 1) * 12 * px, chest_y + (i % 2) * 10 * px),
							int(q * 6.0 + i) % 6])
			else:
				# il Boss risponde
				var q := (k - 0.5) / 0.5
				var blow: String = { "carica": "carica", "devastante": "carica", "accumulo": "" }.get(duel.last_intent, "raffica")
				var blocked := duel.last_right and not duel.auto
				if blow == "" or (taken == 0 and not blocked):
					# non colpisce: accumula energia, o è bloccato dall'Aggancio magnetico
					if duel.last_intent == "accumulo":
						boss_pose = "carica_carica"
						boss_tint = Color.WHITE.lerp(Color(2.4, 1.6, 0.8), q)
				elif blow == "carica":
					boss_pose = "carica"
					boss_dx = -(boss_x - robot_x) * 0.42 * minf(q * 2.0, 1.0)
				else:
					boss_pose = "raffica"
					for i in 3:
						var f := clampf(q * 2.2 - i * 0.3, 0.0, 1.0)
						if f > 0.0 and f < 1.0:
							effects.append(["plasma", Vector2(boss_x - 14 * px, ground - 42 * px).lerp(Vector2(robot_x + 6 * px, chest_y), f), 0])
				if blocked and blow == "carica":
					robot_pose = "scudo"
					effects.append(["barriera", Vector2(robot_x + 13 * px, ground - 26 * px), int(_clock * 8.0) % 2])
					texts.append(["BLOCCATO", Vector2(robot_x, ground - 64 * px), Color("#8fe3ff")])
				elif blocked and blow != "":
					robot_pose = "evasione"
					robot_dx = -12 * px
					texts.append(["SCHIVATO", Vector2(robot_x, ground - 64 * px), Color("#8fe3ff")])
				if taken > 0 and q > 0.45:
					if not blocked:
						robot_pose = "colpito"
						robot_dx = -4 * px
					if q < 0.65:
						robot_tint = Color(4, 4, 4)
					effects.append(["impatto", Vector2(robot_x + 8 * px, chest_y), int((q - 0.45) / 0.55 * 4.0)])
					texts.append(["−%d" % taken, Vector2(robot_x, ground - 56 * px - q * 6 * px), Color("#ff6a4d")])
		BossDuel.Stage.OVER:
			if duel.cm.boss.get("hp", 1) <= 0:
				boss_pose = "sconfitto"
				effects.append(["esplosione", Vector2(boss_x, chest_y), int(_clock * 10.0) % 6])
	# ombre a terra
	for x in [robot_x + robot_dx, boss_x + boss_dx]:
		draw_rect(Rect2(CombatArt.snap(Vector2(x - 14 * px, ground), px), Vector2(28, 1) * px), Color(0, 0, 0, 0.35))
	var row := _boss_row()
	var boss_names: Array = CombatArt.info("boss", "boss").get("names", [])
	var robot_names: Array = CombatArt.info("boss", "robot").get("names", [])
	if robot_pose == "evasione" and duel.stage == BossDuel.Stage.AFTER:
		_draw_fighter("robot", maxi(robot_names.find(robot_pose), 0), 0, Vector2(robot_x, ground), px, Color(1, 1, 1, 0.3))
	_draw_fighter("boss", maxi(boss_names.find(boss_pose), 0), row, Vector2(boss_x + boss_dx, ground), px, boss_tint)
	_draw_fighter("robot", maxi(robot_names.find(robot_pose), 0), 0, Vector2(robot_x + robot_dx, ground), px, robot_tint)
	for e in effects:
		match e[0]:
			"raggio":
				_draw_beam(e[1], e[2], px, e[3])
			"impatto":
				CombatArt.draw(self, "boss", "impatto", clampi(e[2], 0, 3), 0, e[1], px * 1.5 if px < 3 else px)
			"plasma":
				CombatArt.draw(self, "sortie", "colpi", 1, 0, e[1], px)
			"barriera":
				CombatArt.draw(self, "boss", "barriera", e[2], 0, e[1], px)
			"esplosione":
				CombatArt.draw(self, "sortie", "sbarramento", clampi(e[2], 0, 5), 0, e[1], px)
	var font := get_theme_default_font()
	for item in texts:
		var fs := 22
		var w := font.get_string_size(item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string_outline(font, item[1] - Vector2(w / 2, 0), item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, UiPalette.INK)
		draw_string(font, item[1] - Vector2(w / 2, 0), item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, item[2])


## Un lottatore con i piedi in feet (centro in basso dello sprite).
func _draw_fighter(key: String, col: int, row: int, feet: Vector2, px: float, tint: Color) -> void:
	var info := CombatArt.info("boss", key)
	var size_px := PixelArt.vec(info.get("size"), Vector2(48, 60))
	var anchor := PixelArt.vec(info.get("anchor"), Vector2(24, 59))
	var center := feet + (size_px / 2.0 - anchor - Vector2(0, 1)) * px
	CombatArt.draw(self, "boss", key, col, row, center, px, tint)


## Raggio a strati (arancio, giallo, bianco): width 1 = Attacco Combinato, 3 = Colpo Finale.
func _draw_beam(from: Vector2, to: Vector2, px: float, width: float) -> void:
	var y := CombatArt.snap(from, px).y
	var x0 := minf(from.x, to.x)
	var length := absf(to.x - from.x)
	var flicker := 1.0 if int(_clock * 20.0) % 2 == 0 else 0.0
	for layer in [[5.0, Color("#ff7a1f")], [3.0, Color("#ffd25a")], [1.0, Color("#ffffff")]]:
		var h: float = (layer[0] * width + flicker) * px
		draw_rect(Rect2(x0, y - h / 2.0, length, h), layer[1])


## La console sopra la scena: che cosa prepara il Boss, calibrazione, Colpo Finale, esito.
func _draw_console_overlay(px: float) -> void:
	var font := get_theme_default_font()
	match duel.stage:
		BossDuel.Stage.DECIDE:
			if not duel.auto:
				var strong: bool = duel.intent_hidden() or BossDuel.INTENTS[duel.intent]["power"] >= 1.0
				_banner(font, "⚠ " + _intent_text(), Color("#ff8a70") if strong else UiPalette.YELLOW)
		BossDuel.Stage.CALIBRATE:
			_draw_calibration(font, px)
		BossDuel.Stage.FINISHER:
			_draw_finisher(font)
		BossDuel.Stage.AFTER:
			if duel.command == "colpo_finale" and duel.last_result.get("dealt", 0) > 0:
				var fade := clampf(1.0 - duel.stage_time / BossDuel.AFTER_SECONDS, 0.0, 1.0)
				draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.3 * fade))
				_banner(font, "COLPO FINALE!  −%d" % duel.last_result.get("dealt", 0), UiPalette.YELLOW)
			elif duel.message != "":
				_banner(font, duel.message, Color.WHITE)


## Striscia di testo in alto, su fondo scuro.
func _banner(font: Font, text: String, color: Color) -> void:
	draw_rect(Rect2(0, 0, size.x, 32), Color(UiPalette.INK, 0.75))
	draw_string_outline(font, Vector2(14, 23), text, HORIZONTAL_ALIGNMENT_LEFT, size.x - 28, 18, 4, UiPalette.INK)
	draw_string(font, Vector2(14, 23), text, HORIZONTAL_ALIGNMENT_LEFT, size.x - 28, 18, color)


## Barra delle frequenze in alto: zona verde, centro critico, ago.
func _draw_calibration(font: Font, px: float) -> void:
	draw_rect(Rect2(0, 0, size.x, 76), Color(UiPalette.INK, 0.85))
	draw_string(font, Vector2(size.x * 0.08, 22), "CALIBRAZIONE", HORIZONTAL_ALIGNMENT_LEFT, size.x * 0.84, 15, Color(1, 1, 1, 0.9))
	var bar := Rect2(CombatArt.snap(Vector2(size.x * 0.08, 34), px), CombatArt.snap(Vector2(size.x * 0.84, 28), px))
	draw_rect(bar.grow(2.0), UiPalette.INK)
	draw_rect(bar, COLOR_BAR)
	draw_rect(Rect2(bar.position.x + (duel.zone_center - duel.zone_half) * bar.size.x, bar.position.y,
		2 * duel.zone_half * bar.size.x, bar.size.y), COLOR_ZONE)
	draw_rect(Rect2(bar.position.x + (duel.zone_center - duel.zone_half / 3.0) * bar.size.x, bar.position.y,
		2 * duel.zone_half / 3.0 * bar.size.x, bar.size.y), COLOR_CRIT)
	var x := bar.position.x + duel.needle * bar.size.x
	draw_rect(Rect2(x - 5, bar.position.y - 7, 10, bar.size.y + 14), UiPalette.INK)
	draw_rect(Rect2(x - 3, bar.position.y - 7, 6, bar.size.y + 14), COLOR_NEEDLE)
	_draw_timer(BossDuel.CALIBRATE_SECONDS)
