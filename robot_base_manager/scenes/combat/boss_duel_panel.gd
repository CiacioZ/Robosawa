# boss_duel_panel.gd - Lo schermo dello scontro col Boss
# La scena in pixel art la disegna BossStage; qui sopra stanno le parti da leggere: i segni
# sulle parti del mostro, le prove delle armi, i colpi da evitare, sicure e anelli del Colpo
# Finale, i danni.
class_name BossDuelPanel
extends Control

signal clicked
signal part_clicked(id: String)

const COLOR_BAR := Color("#16283a")
const COLOR_ZONE := Color("#3fae5e")
const COLOR_CRIT := Color("#c6ff8a")
const COLOR_NEEDLE := UiPalette.YELLOW
const COLOR_ALARM := Color("#ff5a4a")
const PLACE_SECONDS := 3.2         # quanto resta scritto dove si combatte

var duel: BossDuel:
	set(value):
		duel = value
		if stage != null:
			stage.duel = value
var stage: BossStage
var _overlay: Control


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	if BossStage.available():
		stage = BossStage.new()
		stage.duel = duel
		add_child(stage)
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)


func _process(_delta: float) -> void:
	if duel != null and is_visible_in_tree():
		_overlay.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var id := part_at(event.position)
		if id != "":
			part_clicked.emit(id)
		else:
			clicked.emit()
		accept_event()


## La parte del mostro sotto il puntatore, mentre si sceglie ("" se nessuna).
func part_at(at: Vector2) -> String:
	if stage == null or duel == null or duel.auto or duel.stage != BossDuel.Stage.DECIDE:
		return ""
	for id in duel.targets():
		if stage.to_screen(stage.part_spot(id)).distance_to(at) < 26.0:
			return id
	return ""


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UiPalette.INK)


func _draw_overlay() -> void:
	if duel == null:
		return
	_draw_frame()
	_draw_place()
	match duel.stage:
		BossDuel.Stage.DECIDE:
			if not duel.auto:
				_draw_parts()
				_draw_intent()
				_draw_damage()      # morsi, cadute e nascite arrivano a scambio finito
		BossDuel.Stage.CALIBRATE:
			_draw_test()
		BossDuel.Stage.DEFEND:
			_draw_damage()
			_draw_defense()
		BossDuel.Stage.FINISHER:
			_draw_finisher()
		BossDuel.Stage.MACHINE when duel.stage_time < AssaultScene.CUT:
			_draw_machine_order()
		_:
			_draw_damage()


## Bordo della scena: i lati sfumano nel buio e una cornice sottile la stacca dalla console.
func _draw_frame() -> void:
	var dark := Color(UiPalette.INK, 0.55)
	var clear := Color(UiPalette.INK, 0.0)
	var w := size.x * 0.10
	for side in 2:
		var x0 := 0.0 if side == 0 else size.x
		var x1 := w if side == 0 else size.x - w
		_overlay.draw_polygon(PackedVector2Array([Vector2(x0, 0), Vector2(x1, 0), Vector2(x1, size.y), Vector2(x0, size.y)]),
			PackedColorArray([dark, clear, clear, dark]))
	_overlay.draw_rect(Rect2(Vector2.ZERO, size), CombatLook.EDGE, false, 2.0)


## Dove siamo: il nome della regione, per qualche secondo all'inizio.
func _draw_place() -> void:
	var name := place_name()
	if stage == null or name == "" or stage._clock > PLACE_SECONDS:
		return
	var fade := clampf(stage._clock / 0.3, 0.0, 1.0) * clampf((PLACE_SECONDS - stage._clock) / 0.6, 0.0, 1.0)
	var wide := CombatLook.DISPLAY.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x * 0.5 * clampf(stage._clock / 0.5, 0.0, 1.0)
	_text(name, Vector2(size.x / 2.0, 44), 34, Color(UiPalette.CREAM, fade), 12)
	_overlay.draw_rect(Rect2(size.x / 2.0 - wide, 54, wide * 2.0, 3), Color(UiPalette.YELLOW, fade))


func place_name() -> String:
	if duel.cm.beyond:
		return "OLTRE IL VARCO"
	return WorldManager.region_name(WorldManager.defending()).to_upper() if WorldManager.defending() != "" else ""


func _text(text: String, center: Vector2, font_size: int, color: Color, outline := 8, font: Font = CombatLook.DISPLAY) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var at := Vector2(center.x - w / 2.0, center.y)
	_overlay.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline, Color(Color("#0b0916"), color.a))
	_overlay.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _plate(rect: Rect2, color: Color, border: Color) -> void:
	_overlay.draw_style_box(CombatLook.plate(color, border, 8, 2, 0), rect)


## Sopra la testa del mostro: il nome dell'attacco che prepara.
func _draw_intent() -> void:
	if stage == null:
		_text(intent_text(), size / 2.0, 20, Color.WHITE)
		return
	var hidden := duel.intent_hidden()
	var big: bool = hidden or duel.intent == "devastante"
	var color := COLOR_ALARM if big else UiPalette.YELLOW
	var title := intent_text()
	var w := CombatLook.DISPLAY.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 58.0
	var at := stage.to_screen(stage.boss_spot() + Vector2(0, -stage.boss_height() - 22.0))
	var cramped := at.y < 24.0
	if cramped:       # scena bassa (c'è un guasto da riparare): accanto alla testa, non sopra
		at = Vector2(at.x + 74.0 * stage.scale_px() + w / 2.0, 30.0)
	at.y += roundf(sin(Time.get_ticks_msec() / 260.0) * 2.0)
	at.x = clampf(at.x, w / 2.0 + 8.0, size.x - w / 2.0 - 8.0)
	var rect := Rect2(at.x - w / 2.0, at.y - 18, w, 36)
	_plate(rect, Color("#150e1c", 0.94), color)
	var tex := CombatLook.icon("ignoto" if hidden else duel.intent)
	if tex != null:
		_overlay.draw_texture_rect(tex, Rect2(rect.position + Vector2(8, 4), Vector2(28, 28)), false)
	_overlay.draw_string(CombatLook.DISPLAY, rect.position + Vector2(44, 24), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
	if not hidden and duel.attack.get("dive", false) and duel.ways.airborne:
		_text("Parala alla perfezione e cade", Vector2(clampf(at.x, 120.0, size.x - 120.0), rect.end.y + 16.0), 15, UiPalette.CREAM, 6, CombatLook.TEXT_BOLD)


## Che cosa prepara il mostro, a parole.
func intent_text() -> String:
	if duel.intent_hidden():
		return "NON SI VEDE"
	return "RACCOGLIE ENERGIA" if duel.intent == "accumulo" else str(duel.attack.get("name", "")).to_upper()


## Le parti da colpire: un anello con gli HP che restano; quella scelta è gialla e più grande.
func _draw_parts() -> void:
	if stage == null or not duel.needs_target():
		return
	var mouse := part_at(_overlay.get_local_mouse_position())
	for id in duel.targets():
		var at := stage.to_screen(stage.part_spot(id)).round()
		at = at.clamp(Vector2(24, 24), size - Vector2(24, 24))      # mai fuori dalla scena
		var p: Dictionary = duel.parts.get(id, { "hp": duel.ways.brood, "max_hp": DuelData.BROOD_MAX })
		var chosen: bool = id == duel.target
		var r := 19.0 if chosen else 13.0
		var color := UiPalette.YELLOW if chosen else (Color.WHITE if id == mouse else Color("#c8d6e0"))
		_overlay.draw_circle(at, r + 4.0, Color("#0b0916", 0.55))
		_overlay.draw_arc(at, r, 0, TAU, 40, Color("#0b0916"), 7.0, true)
		_overlay.draw_arc(at, r, -PI / 2.0, -PI / 2.0 + TAU * float(p["hp"]) / p["max_hp"], 40, color, 4.0, true)
		if chosen:
			for k in 4:
				var a := k * PI / 2.0 + Time.get_ticks_msec() / 900.0
				_overlay.draw_line(at + Vector2.from_angle(a) * (r - 6.0), at + Vector2.from_angle(a) * (r + 9.0), color, 2.0, true)
			_overlay.draw_circle(at, 2.5, color)
		if chosen or id == mouse:
			var label := duel.part_name(id) + (" (protetta)" if id == duel.covered else (" (%d)" % duel.ways.brood if id == DuelData.LITTLE_ONES else ""))
			_text(label, at + Vector2(0, r + 22.0), 15, color, 6, CombatLook.TEXT_BOLD)


## Danni ed esiti: la scritta scatta in grande e poi sale.
func _draw_damage() -> void:
	if stage == null:
		_text(duel.message, size / 2.0, 20, Color.WHITE)
		return
	for t in stage.texts:
		var age: float = t[3]
		if age > 1.3:
			continue
		var pop := 1.0 + 0.7 * exp(-age * 14.0)
		var at := stage.to_screen(t[1])
		_text(t[0], Vector2(at.x, maxf(at.y, 44.0)), int(t[4] * pop), t[2], 12)      # mai fuori dalla scena
	if duel.command == "colpo_finale" and duel.last_result.get("dealt", 0) > 0 and duel.stage_time < 0.44 and duel.stage != BossDuel.Stage.DECIDE:
		_text("COLPO FINALE!", Vector2(size.x / 2.0, 52), 40, UiPalette.YELLOW, 14)


## La macchina che spara: il suo nome sulla fascia che la mostra nella base.
func _draw_machine_order() -> void:
	var t := duel.stage_time
	var fade := clampf(t / 0.15, 0.0, 1.0) * clampf((AssaultScene.CUT - t) / 0.12, 0.0, 1.0)
	var at := Vector2(size.x * 0.63 + 90.0 * exp(-t * 9.0) - t * 8.0, (96.0 - 7.0) * (stage.scale_px() if stage != null else 2.0))
	var color: Color = AssaultScene.COLORS.get(GameState.energy_type, Color.WHITE)
	_text(StoryManager.project_name().to_upper(), at, 40 if size.x > 1000.0 else 30, Color(color.lightened(0.35), fade), 14)
	_text("FUOCO!" if t > 0.55 else "ORDINE RICEVUTO", at + Vector2(20.0, 36.0), 24, Color(1.0, 1.0, 1.0, fade), 10)


# --- Le prove delle armi ---

func _draw_test() -> void:
	var t := duel.test
	if t == null:
		return
	match t.kind:
		"ritmo":
			_draw_rhythm(t)
		"mira":
			_draw_aiming(t)
		"sequenza":
			_draw_sequence(t)
		"carica":
			_draw_charge(t)
		"cattura":
			_draw_catch(t)
		"pressione":
			_draw_pressure(t)
		"equilibrio":
			_draw_balance(t)
		"quadrante":
			_draw_dial(t)


func _banner(title: String, hint: String, tall := 104.0) -> Rect2:
	var w := minf(size.x * 0.56, 720.0)
	var box := Rect2(size.x / 2.0 - w / 2.0, 14, w, tall)
	_plate(box, Color("#0c1420", 0.9), CombatLook.EDGE)
	_overlay.draw_string(CombatLook.DISPLAY, box.position + Vector2(18, 24), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UiPalette.YELLOW)
	_overlay.draw_string(CombatLook.TEXT, box.position + Vector2(18, 24), hint, HORIZONTAL_ALIGNMENT_RIGHT, w - 36, 14, UiPalette.TEXT)
	return box


## Maglio: le tacche corrono verso la linea, una per pugno.
func _draw_rhythm(t: WeaponTest) -> void:
	var box := _banner("TRE PUGNI A TEMPO", "premi quando il pugno è sulla linea")
	var y := box.position.y + 66.0
	var line := box.position.x + 110.0
	var speed := (box.size.x - 150.0) / 1.5
	_overlay.draw_rect(Rect2(box.position.x + 18, y - 3, box.size.x - 36, 6), COLOR_BAR)
	_overlay.draw_rect(Rect2(line - t.margin * speed, y - 20, t.margin * speed * 2.0, 40), Color(COLOR_ZONE, 0.55))
	_overlay.draw_rect(Rect2(line - t.margin * 0.45 * speed, y - 20, t.margin * 0.9 * speed, 40), Color(COLOR_CRIT, 0.6))
	_overlay.draw_rect(Rect2(line - 2, y - 26, 4, 52), Color("#fff2c0"))
	var icon := CombatLook.icon("maglio_perforante")
	for b in t.beats:
		var x: float = line + (b["at"] - t.time) * speed
		if b["quality"] >= 0.0:
			if t.time - b["at"] < 0.5:
				_text("PERFETTO" if b["quality"] >= 1.0 else ("BENE" if b["quality"] > 0.0 else "MANCATO"), Vector2(line + 90.0, y - 14 + 0 * x),
					17, COLOR_CRIT if b["quality"] >= 1.0 else (COLOR_ZONE if b["quality"] > 0.0 else COLOR_ALARM), 6)
			continue
		if x < box.end.x - 10.0 and x > box.position.x:
			_overlay.draw_circle(Vector2(x, y), 21, Color("#0b0916"))
			_overlay.draw_circle(Vector2(x, y), 18, UiPalette.RED)
			if icon != null:
				_overlay.draw_texture_rect(icon, Rect2(Vector2(x - 14, y - 14), Vector2(28, 28)), false)


## Raggio: il cerchio vaga sul mostro, il mirino lo insegue.
func aim_center() -> Vector2:
	return stage.to_screen(stage.part_spot(duel.target)) if stage != null else size / 2.0


## Raggio della prova di mira, in punti dello schermo.
func aim_reach() -> float:
	return minf(size.y * 0.36, 130.0)


func _draw_aiming(t: WeaponTest) -> void:
	_banner("TIENI IL MIRINO SUL BERSAGLIO", "frecce o mouse")
	var center := aim_center()
	center.y = maxf(center.y, aim_reach() * 0.8 + 60.0)
	var reach := aim_reach()
	var goal := center + t.target * reach
	var here := center + t.sight * reach
	var on := t.sight.distance_to(t.target) <= t.margin
	_overlay.draw_circle(goal, t.margin * reach + 3.0, Color("#0b0916", 0.5))
	_overlay.draw_arc(goal, t.margin * reach, 0, TAU, 48, COLOR_CRIT if on else COLOR_ALARM, 4.0, true)
	_overlay.draw_circle(goal, 4.0, COLOR_CRIT if on else COLOR_ALARM)
	for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		_overlay.draw_line(here + dir * 7.0, here + dir * 24.0, Color("#0b0916"), 6.0)
		_overlay.draw_line(here + dir * 8.0, here + dir * 23.0, UiPalette.YELLOW, 3.0)
	_overlay.draw_arc(here, 15.0, 0, TAU, 32, UiPalette.YELLOW, 2.0, true)
	var bar := Rect2(size.x / 2.0 - 180, 56, 360, 18)
	_overlay.draw_rect(bar, COLOR_BAR)
	_overlay.draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(t.inside / ((WeaponTest.AIM_SECONDS - WeaponTest.AIM_WARMUP) * 0.85), 0.0, 1.0), bar.size.y)), COLOR_ZONE)
	_overlay.draw_rect(bar, Color("#7fa8c0"), false, 2.0)
	_timer(bar, t.left(), COLOR_NEEDLE)


## Missili: le frecce da ripetere, una alla volta.
func _draw_sequence(t: WeaponTest) -> void:
	var box := _banner("AGGANCIA I BERSAGLI", "ripeti le frecce, in ordine")
	var n := t.keys.size()
	for i in n:
		var rect := Rect2(size.x / 2.0 + (i - n / 2.0) * 58.0 + 4.0, box.position.y + 36.0, 50, 46)
		var done: bool = i < t.pressed.size()
		var color := UiPalette.YELLOW if i == t.pressed.size() else Color("#8fa4b4")
		if done:
			color = COLOR_ZONE if t.pressed[i] else COLOR_ALARM
		draw_key(_overlay, rect.grow(3.0) if i == t.pressed.size() else rect, { "↑": "su", "↓": "giu", "←": "lato", "→": "destra" }[t.keys[i]], color)
	_timer(Rect2(box.position.x + 18, box.position.y + 40, box.size.x - 36, 44), t.left(), COLOR_NEEDLE)


## Lama: la barra sale finché si tiene premuto, sempre più in fretta.
func _draw_charge(t: WeaponTest) -> void:
	var box := _banner("CARICA E LASCIA", "tieni premuto Spazio, lascia nella zona verde")
	var bar := Rect2(box.position.x + 18, box.position.y + 44, box.size.x - 36, 26)
	var full := bar.size.x / 1.12
	_overlay.draw_rect(bar, COLOR_BAR)
	_overlay.draw_rect(Rect2(bar.position.x + full, bar.position.y, bar.end.x - bar.position.x - full, bar.size.y), Color("#5a1a1c"))
	_overlay.draw_rect(Rect2(bar.position.x + t.zone * full, bar.position.y, t.margin * full, bar.size.y), COLOR_ZONE)
	_overlay.draw_rect(Rect2(bar.position, Vector2(t.level * full, bar.size.y)), Color(UiPalette.YELLOW.lerp(COLOR_ALARM, clampf(t.level - 0.7, 0.0, 0.4) * 2.0), 0.85))
	_overlay.draw_rect(Rect2(bar.position.x + t.zone * full - 1, bar.position.y - 5, 3, bar.size.y + 10), Color("#fff2c0"))
	_overlay.draw_rect(Rect2(bar.position.x + (t.zone + t.margin) * full - 1, bar.position.y - 5, 3, bar.size.y + 10), Color("#fff2c0"))
	_overlay.draw_rect(bar, Color("#7fa8c0"), false, 2.0)
	if not t.holding:
		_timer(bar, t.left(), COLOR_NEEDLE)


## Arpione: il mirino va e viene davanti al mostro; preso, si tira il cavo una mano per volta.
func _draw_catch(t: WeaponTest) -> void:
	if t.hooked < 0.0:
		_banner("SPARA QUANDO È SOTTO TIRO", "premi quando il mirino è sul mostro", 38.0)
		var center := aim_center()
		center.y = maxf(center.y, 150.0)
		var reach := aim_reach() * 1.5
		var on := absf(t.swing) <= t.margin
		var tall := 54.0
		_overlay.draw_rect(Rect2(center.x - reach, center.y - 2, reach * 2.0, 4), Color("#0b0916", 0.6))
		_overlay.draw_rect(Rect2(center.x - t.margin * reach, center.y - tall * 0.6, t.margin * reach * 2.0, tall * 1.2), Color(COLOR_ZONE, 0.35))
		_overlay.draw_rect(Rect2(center.x - t.margin * 0.5 * reach, center.y - tall * 0.6, t.margin * reach, tall * 1.2), Color(COLOR_CRIT, 0.35))
		var x := center.x + t.swing * reach
		for side: float in [-1.0, 1.0]:
			for layer: Array in [[Color("#0b0916"), 8.0], [COLOR_CRIT if on else UiPalette.YELLOW, 4.0]]:
				_overlay.draw_polyline(PackedVector2Array([Vector2(x + side * 14.0, center.y - tall), Vector2(x + side * 28.0, center.y - tall),
					Vector2(x + side * 28.0, center.y + tall), Vector2(x + side * 14.0, center.y + tall)]), layer[0], layer[1])
		_overlay.draw_circle(Vector2(x, center.y), 4.0, COLOR_CRIT if on else UiPalette.YELLOW)
		return
	var box := _banner("TIRA IL CAVO!", "← e →, una alla volta (o tanti clic)")
	var bar := Rect2(box.position.x + 108, box.position.y + 46, box.size.x - 216, 26)
	_overlay.draw_rect(bar, COLOR_BAR)
	_overlay.draw_rect(Rect2(bar.position, Vector2(bar.size.x * minf(float(t.pulls) / WeaponTest.PULLS, 1.0), bar.size.y)), COLOR_ZONE)
	for i in range(1, WeaponTest.PULLS):
		_overlay.draw_rect(Rect2(bar.position.x + bar.size.x * i / WeaponTest.PULLS - 1, bar.position.y, 2, bar.size.y), Color("#0b0916"))
	_overlay.draw_rect(bar, Color("#7fa8c0"), false, 2.0)
	var next: String = "→" if t._last_side == "←" else "←"
	for key: Array in [["←", "lato", bar.position.x - 72], ["→", "destra", bar.end.x + 18]]:
		var hot: bool = key[0] == next or t._last_side in ["", "SPAZIO"]
		draw_key(_overlay, Rect2(key[2], bar.position.y - 10, 54, 46).grow(3.0 if hot else 0.0), key[1], UiPalette.YELLOW if hot else Color("#8fa4b4"))
	_timer(bar, t.left(), COLOR_NEEDLE)


## Quanto si è resistito finora: la barra delle prove in cui bisogna restare nella fascia.
func _progress(under: Rect2, value: float) -> void:
	var line := Rect2(under.position.x, under.end.y + 8, under.size.x, 10)
	_overlay.draw_rect(line, COLOR_BAR)
	_overlay.draw_rect(Rect2(line.position, Vector2(line.size.x * value, line.size.y)), COLOR_ZONE)
	_overlay.draw_rect(line, Color("#7fa8c0"), false, 2.0)


## Lanciafiamme: la fiamma sale finché si preme e scende appena si lascia; la fascia si sposta.
func _draw_pressure(t: WeaponTest) -> void:
	var box := _banner("TIENI LA FIAMMA NELLA FASCIA", "premi e lascia Spazio, a tratti")
	var bar := Rect2(box.position.x + 18, box.position.y + 40, box.size.x - 36, 28)
	var good := absf(t.level - t.zone) <= t.margin
	_overlay.draw_rect(bar, COLOR_BAR)
	_overlay.draw_rect(Rect2(bar.position, Vector2(bar.size.x * t.level, bar.size.y)), Color(Color("#ff8a2a").lerp(COLOR_ALARM, clampf(t.level - 0.6, 0.0, 0.4) * 2.0), 0.55))
	_overlay.draw_rect(Rect2(bar.position.x + (t.zone - t.margin) * bar.size.x, bar.position.y, t.margin * 2.0 * bar.size.x, bar.size.y), Color(COLOR_CRIT if good else COLOR_ZONE, 0.55))
	_overlay.draw_rect(Rect2(bar.position.x + t.level * bar.size.x - 3, bar.position.y - 6, 6, bar.size.y + 12), Color("#fff2c0"))
	_overlay.draw_rect(bar, Color("#7fa8c0"), false, 2.0)
	_progress(bar, t.steady())


## Trivella: la punta scappa di lato, la si riporta dritta.
func _draw_balance(t: WeaponTest) -> void:
	var box := _banner("TIENI DRITTA LA TRIVELLA", "correggi con ← e → (o col mouse)")
	var bar := Rect2(box.position.x + 18, box.position.y + 40, box.size.x - 36, 28)
	var middle := bar.get_center().x
	var half := bar.size.x / 2.0
	var good := absf(t.tilt) <= t.margin
	_overlay.draw_rect(bar, COLOR_BAR)
	_overlay.draw_rect(Rect2(middle - t.margin * half, bar.position.y, t.margin * half * 2.0, bar.size.y), Color(COLOR_CRIT if good else COLOR_ZONE, 0.55))
	_overlay.draw_rect(Rect2(middle - 1, bar.position.y, 2, bar.size.y), Color("#fff2c0", 0.7))
	_overlay.draw_rect(bar, Color("#7fa8c0"), false, 2.0)
	var icon := CombatLook.icon("trivella")
	var at := Vector2(middle + t.tilt * (half - 20.0), bar.get_center().y)
	_overlay.draw_circle(at, 23, Color("#0b0916"))
	_overlay.draw_circle(at, 20, COLOR_ZONE if good else UiPalette.RED)
	if icon != null:
		_overlay.draw_set_transform(at, t.tilt * 0.9, Vector2.ONE)
		_overlay.draw_texture_rect(icon, Rect2(-16, -16, 32, 32), false)
		_overlay.draw_set_transform(Vector2.ZERO)
	_progress(bar, t.steady())


## Raggio Gelante: la lancetta gira, e si ferma sullo spicchio acceso.
func _draw_dial(t: WeaponTest) -> void:
	var box := _banner("FERMA LA LANCETTA SULLO SPICCHIO", "premi Spazio, tre volte", 38.0)
	var r := minf(size.y * 0.25, 82.0)
	var c := Vector2(size.x / 2.0, box.end.y + r + 26.0)
	_overlay.draw_circle(c, r + 14.0, Color("#0c1420", 0.92))
	_overlay.draw_arc(c, r + 14.0, 0, TAU, 64, CombatLook.EDGE, 3.0, true)
	_overlay.draw_arc(c, r - 6.0, 0, TAU, 64, COLOR_BAR, 16.0, true)
	var on := absf(t.angle - t.wedge) <= t.margin
	_overlay.draw_arc(c, r - 6.0, t.wedge - t.margin, t.wedge + t.margin, 20, COLOR_ZONE, 16.0, true)
	_overlay.draw_arc(c, r - 6.0, t.wedge - t.margin * 0.5, t.wedge + t.margin * 0.5, 12, COLOR_CRIT, 16.0, true)
	var hand := Vector2.from_angle(t.angle)
	_overlay.draw_line(c, c + hand * (r + 4.0), Color("#0b0916"), 9.0, true)
	_overlay.draw_line(c, c + hand * (r + 3.0), Color("#fff2c0") if on else UiPalette.YELLOW, 5.0, true)
	_overlay.draw_circle(c, 9.0, UiPalette.YELLOW)
	for i in WeaponTest.WEDGES:
		var color := Color("#3a4c5c")
		if i < t.tries.size():
			color = COLOR_CRIT if t.tries[i] >= 1.0 else (COLOR_ZONE if t.tries[i] > 0.0 else COLOR_ALARM)
		_overlay.draw_circle(c + Vector2((i - 1) * 20.0, r * 0.45), 6.5, color)


# --- Difendersi ---

## Un tasto disegnato con la sua freccia (su, giu, lato, destra), la barra (para) o «?».
static func draw_key(on: CanvasItem, rect: Rect2, act: String, color: Color) -> void:
	on.draw_rect(rect, Color("#0b0916"))
	on.draw_rect(rect.grow(-2), color)
	on.draw_rect(Rect2(rect.position + Vector2(2, rect.size.y - 5), Vector2(rect.size.x - 4, 3)), color.darkened(0.4))
	var c := rect.get_center() - Vector2(0, 1)
	var u := minf(rect.size.x, rect.size.y) * 0.3
	var ink := Color("#141a28")
	match act:
		"para":
			on.draw_rect(Rect2(c.x - rect.size.x * 0.32, c.y - u * 0.35, rect.size.x * 0.64, u * 0.8), ink)
		"?":
			var f := CombatLook.DISPLAY
			var fs := int(rect.size.y * 0.7)
			on.draw_string(f, Vector2(c.x - f.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x / 2.0, c.y + fs * 0.36), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
		_:
			var dir: Vector2 = { "su": Vector2.UP, "giu": Vector2.DOWN, "lato": Vector2.LEFT, "destra": Vector2.RIGHT }.get(act, Vector2.UP)
			var side := dir.orthogonal()
			on.draw_colored_polygon(PackedVector2Array([c + dir * u * 1.15, c + side * u * 0.95 + dir * u * 0.1, c - side * u * 0.95 + dir * u * 0.1]), ink)
			on.draw_rect(Rect2(c - dir * u * 0.45 - (dir.abs() * u * 0.6 + side.abs() * u * 0.32), dir.abs() * u * 1.2 + side.abs() * u * 0.64), ink)


## Dopo qualche scontro, contro un attacco già visto il tasto grande non compare più: ci sono
## la fila in alto e i movimenti del mostro.
const HELP_FIGHTS := 7


## Il colpo che arriva: un anello che si stringe sul Robot e il tasto giusto.
func _draw_defense() -> void:
	var d := duel.defense
	if d == null or stage == null:
		return
	var i := d.next()
	# in alto: la fila dei colpi, con com'è andata
	var n := d.blows.size()
	for k in n:
		var b: Dictionary = d.blows[k]
		var rect := Rect2(size.x / 2.0 + (k - n / 2.0) * 44.0 + 3.0, 16, 38, 32)
		var known: bool = duel.attack_known() and not duel.intent_hidden()
		var color := { "perfetta": COLOR_CRIT, "bene": COLOR_ZONE, "preso": COLOR_ALARM }.get(b["result"], UiPalette.CREAM if k == i else Color("#8fa4b4")) as Color
		draw_key(_overlay, rect, d.answer(b["kind"]) if known or b["result"] != "" else "?", color)
	if i < 0:
		return
	var b: Dictionary = d.blows[i]
	var left: float = b["at"] - d.time
	if left > d.lead:
		return
	var center := stage.to_screen(stage.robot_spot() + Vector2(0, -62))
	var r := 17.0 * stage.scale_px()
	var k := clampf(left / d.lead, 0.0, 1.0)
	var close := left <= d.window
	var color := COLOR_CRIT if close else UiPalette.YELLOW
	_overlay.draw_arc(center, r, 0, TAU, 48, Color("#0b0916", 0.8), 8.0, true)
	_overlay.draw_arc(center, r, 0, TAU, 48, Color.WHITE, 3.0, true)
	_overlay.draw_arc(center, r + 60.0 * stage.scale_px() * k, 0, TAU, 64, Color(color, 1.0 - k * 0.5), 5.0, true)
	if not duel.intent_hidden() and (FightPlan.fights_fought() < HELP_FIGHTS or not duel.attack_known()):
		var word: String = DuelData.BLOWS[b["kind"]]["word"]
		if d.swapped and b["kind"] in ["A", "B"]:
			word = "Comandi invertiti!"
		var top := maxf(center.y - 74.0 * stage.scale_px() - 46.0, 78.0)
		draw_key(_overlay, Rect2(center.x - 28, top, 56, 46), d.answer(b["kind"]), color)
		_text(word.to_upper(), Vector2(center.x, top - 9.0), 20, color, 7)


func _timer(under: Rect2, left: float, color: Color) -> void:
	var line := Rect2(under.position.x, under.end.y + 9, under.size.x, 4)
	_overlay.draw_rect(line, Color("#1b2b3a"))
	_overlay.draw_rect(Rect2(line.position, Vector2(line.size.x * clampf(left, 0.0, 1.0), 4)), color)


# --- Colpo Finale ---

func _draw_finisher() -> void:
	var f := duel.finisher
	if f == null:
		return
	_text("COLPO FINALE", Vector2(size.x / 2.0, 42), 32, UiPalette.YELLOW, 12)
	_text(f.message, Vector2(size.x / 2.0, 68), 18, UiPalette.TEXT, 8, CombatLook.TEXT_BOLD)
	if f.stage == FinisherGame.Stage.SAFETY:
		_draw_safeties(f)
	else:
		_draw_rings(f)


## Tre interruttori di sicurezza: si accendono nell'ordine mostrato.
func _draw_safeties(f: FinisherGame) -> void:
	var y := size.y * 0.5 - 40.0
	for i in f.code.size():
		var box := Rect2(size.x / 2.0 - 162 + i * 112, y, 100, 92)
		var open := i < f.unlocked
		var next := i == f.unlocked
		var edge := COLOR_ZONE if open else (UiPalette.YELLOW if next else CombatLook.EDGE)
		_plate(box, Color("#123322") if open else Color("#101c2a"), edge)
		_overlay.draw_circle(box.position + Vector2(50, 16), 5, COLOR_CRIT if open else (Color("#ff8a3a") if next else Color("#3a2028")))
		_text(f.code[i], box.position + Vector2(50, 70), 44 if next else 38, Color.WHITE if open or next else Color("#7f95a8"), 6)
	_timer(Rect2(size.x / 2.0 - 162, y, 324, 96), f.safety_time / (FinisherGame.SAFETY_SECONDS + 1.0), COLOR_ALARM)


## Anelli che si stringono sul bersaglio: uno per chi preme.
func _draw_rings(f: FinisherGame) -> void:
	var n := f.rings.size()
	for i in n:
		var ring: Dictionary = f.rings[i]
		var center := Vector2(size.x / 2.0 + (i - (n - 1) / 2.0) * minf(size.x / n, 260.0), size.y * 0.56)
		var reach := minf(size.y * 0.26, size.x / n * 0.36)
		var next: bool = ring == f.next_ring()
		_overlay.draw_circle(center, reach + 18, Color("#0c1420", 0.72))
		_overlay.draw_arc(center, reach + 18, 0, TAU, 64, CombatLook.EDGE, 2.0, true)
		for k in 12:
			var a := k * TAU / 12.0
			_overlay.draw_line(center + Vector2.from_angle(a) * (reach + 11), center + Vector2.from_angle(a) * (reach + 17), Color("#5a86a4"), 2.0)
		_overlay.draw_circle(center, 9, UiPalette.RED if next else Color("#5a2a2e"))
		_overlay.draw_arc(center, 13, 0, TAU, 32, Color("#fff2dc"), 3.0, true)
		var color := COLOR_NEEDLE if next else Color("#8a7a4a")
		if ring["score"] >= 0.0:
			color = COLOR_CRIT if ring["score"] >= 0.5 else COLOR_ALARM
		_overlay.draw_arc(center, 13 + reach * f.ring_radius(ring), 0, TAU, 64, color, 6.0 if next else 3.0, true)
		_text(ring["label"], center + Vector2(0, reach + 40), 17, Color.WHITE, 8, CombatLook.TEXT_BOLD)
