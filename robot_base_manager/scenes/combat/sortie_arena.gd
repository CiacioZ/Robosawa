# sortie_arena.gd - Il campo della Sortita: la scena, il mirino e le scritte
# Coordinate del modello in frazioni del campo (0-1); un clic chiede un Fuoco di
# sbarramento in quel punto. La scena in pixel art la disegna SortieStage; qui sopra stanno
# le parti da leggere: nomi e HP dei Piloti, danni, il mirino con l'area colpita.
class_name SortieArena
extends Control

signal barrage_requested(pos: Vector2)

const ENEMY_SIZE := 10.0
const SHIP_SIZE := 14.0
const COLOR_ENEMY := Color(0.95, 0.35, 0.3)
const COLOR_FRONT := Color(1.0, 0.65, 0.25)
const COLOR_SHIP := Color(0.45, 0.8, 1.0)
const COLOR_READY := Color("#fff2c0")
const COLOR_RELOAD := Color("#7f95a8")
const LABEL_SECONDS := 1.2
const BANNER_AT := 0.95            # dopo le ultime esplosioni

var combat_manager: CombatManager:
	set(value):
		combat_manager = value
		if stage != null:
			stage.combat_manager = value
## Lo sbarramento lo mira il giocatore: si mostra il mirino (non col Pilota automatico)
var aiming := true
var stage: SortieStage
var _overlay: Control
var _mouse := Vector2(-1, -1)
var _auto_target := Vector2(-1, -1)      # dove colpirebbe Spazio
var _auto_age := 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	clip_contents = true
	if SortieStage.available():
		stage = SortieStage.new()
		stage.combat_manager = combat_manager
		add_child(stage)
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)


func _process(delta: float) -> void:
	if combat_manager == null or not is_visible_in_tree():
		return
	_auto_age += delta
	if _auto_age > 0.12:
		_auto_age = 0.0
		_auto_target = combat_manager.best_barrage_target() if combat_manager.barrage_cooldown <= 0.0 else Vector2(-1, -1)
	if stage != null:
		stage.targeted = targets() if stage.arrived() else []
	_overlay.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_mouse = event.position
		barrage_requested.emit(_to_field(event.position))
		accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_mouse = Vector2(-1, -1)


func _to_field(p: Vector2) -> Vector2:
	return Vector2(p.x / maxf(size.x, 1.0), p.y / maxf(size.y, 1.0))


func _to_screen(p: Vector2) -> Vector2:
	return Vector2(p.x * size.x, p.y * size.y)


## Dove punta lo sbarramento (frazioni del campo): il mouse, o il gruppo scelto da Spazio.
func aim() -> Vector2:
	return _to_field(_mouse) if _mouse.x >= 0.0 else _auto_target


## I nemici che lo sbarramento colpirebbe adesso.
func targets() -> Array:
	var hit := []
	var at := aim()
	if combat_manager == null or not aiming or at.x < 0.0:
		return hit
	for i in combat_manager.enemies.size():
		var e: Dictionary = combat_manager.enemies[i]
		if e["hp"] > 0 and combat_manager.enemy_pos(e).distance_to(at) <= CombatManager.BARRAGE_RADIUS:
			hit.append(i)
	return hit


# --- Disegno ---

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UiPalette.INK)


func _draw_overlay() -> void:
	if combat_manager == null:
		return
	if stage == null:
		_draw_plain()
	elif stage.arrived():
		_draw_pilots()
		_draw_damage()
	if stage == null or not stage.is_over():
		if aiming and aim().x >= 0.0 and (stage == null or stage.arrived() or _mouse.x >= 0.0):
			_draw_reticle()
	elif stage.ending_time() > BANNER_AT:
		_draw_ending()
	_overlay.draw_rect(Rect2(Vector2.ZERO, size), CombatLook.EDGE, false, 2.0)


func _text(text: String, center: Vector2, font_size: int, color: Color, outline := 6, font: Font = CombatLook.DISPLAY) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var at := Vector2(clampf(center.x - w / 2.0, 6.0, maxf(size.x - w - 6.0, 6.0)), center.y)
	_overlay.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline, Color(Color("#0b0916"), color.a))
	_overlay.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


## Sotto ogni navicella: nome del Pilota e HP. Chi è crollato lo dice.
func _draw_pilots() -> void:
	if stage.won() and stage.ending_time() > 0.6:
		return
	for i in combat_manager.navicelle.size():
		if not stage.ship_alive(i):
			continue
		var nav: Dictionary = combat_manager.navicelle[i]
		var p := stage.to_screen(stage.ship_at(i))
		var half := 34.0
		var y := minf(p.y + 24.0 * stage.scale_px(), size.y - 26.0)
		var ratio := clampf(stage.ship_ratio(i), 0.0, 1.0)
		var color := Color("#7fe36a") if ratio > 0.5 else (Color("#ecaa11") if ratio > 0.25 else Color("#ff5a3c"))
		_overlay.draw_rect(Rect2(p.x - half - 2, y - 2, half * 2 + 4, 9), Color("#0b0916"))
		_overlay.draw_rect(Rect2(p.x - half, y, half * 2 * ratio, 5), color)
		_overlay.draw_rect(Rect2(p.x - half, y, half * 2 * ratio, 2), color.lightened(0.5))
		var state: Array = { TraumaManager.Breakdown.BERSERK: [" — berserk", Color("#ff8a6a")],
			TraumaManager.Breakdown.CATATONIA: [" — catatonia", Color("#b8c4e0")] }.get(
			nav.get("breakdown", TraumaManager.Breakdown.NONE), ["", Color("#fff2dc")])
		_text(nav["pilot"].short_name() + state[0], Vector2(p.x, y + 21), 14, state[1], 5, CombatLook.TEXT_BOLD)


## Danni ed esiti: la scritta scatta in grande e poi sale.
func _draw_damage() -> void:
	for t in stage.texts:
		var age: float = stage._clock - t[3]
		if age > LABEL_SECONDS:
			continue
		var base := 26 if t[4] else 17
		var fade := clampf((LABEL_SECONDS - age) * 3.0, 0.0, 1.0)
		var at := stage.to_screen(t[1]) + Vector2(0, -22.0 * minf(age, 1.0))
		_text(t[0], Vector2(at.x, maxf(at.y, 26.0)), int(base * (1.0 + 0.6 * exp(-age * 14.0))), Color(t[2], fade), 8 if t[4] else 6)


## L'area che lo sbarramento colpisce davvero: tratteggio che gira, quanti nemici prende e
## quanto manca alla ricarica. Senza il mouse mostra dove colpirebbe Spazio.
func _draw_reticle() -> void:
	var ready := combat_manager.barrage_cooldown <= 0.0
	var color := COLOR_READY if ready else COLOR_RELOAD
	var center := _to_screen(aim())
	var radius := size * CombatManager.BARRAGE_RADIUS
	var by_hand := _mouse.x >= 0.0
	if not by_hand:
		color.a = 0.45 + 0.25 * sin(Time.get_ticks_msec() / 180.0)
	var spin := fposmod(Time.get_ticks_msec() / 9000.0, 1.0) * TAU if ready else 0.0
	const DASHES := 24
	for i in DASHES:
		var a0 := spin + i * TAU / DASHES
		var points := PackedVector2Array()
		for k in 4:
			var a := a0 + k * TAU / DASHES * 0.6 / 3.0
			points.append(center + Vector2(cos(a), sin(a)) * radius)
		_overlay.draw_polyline(points, Color("#0b0916", 0.6 * color.a), 5.0, true)
		_overlay.draw_polyline(points, color, 2.0, true)
	for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		_overlay.draw_line(center + dir * 5.0, center + dir * 13.0, color, 2.0)
	if not ready:
		var left := combat_manager.barrage_cooldown / CombatManager.BARRAGE_COOLDOWN
		_overlay.draw_arc(center, 22.0, -PI / 2.0, -PI / 2.0 + TAU * (1.0 - left), 32, UiPalette.YELLOW, 4.0, true)
		_text("%.1f s" % combat_manager.barrage_cooldown, center + Vector2(0, radius.y + 20.0), 15, color)
		return
	var count := targets().size()
	var label := "nessun bersaglio" if count == 0 else ("1 bersaglio" if count == 1 else "%d bersagli" % count)
	_text(label if by_hand else "SPAZIO — " + label, center + Vector2(0, radius.y + 20.0), 15, color)


## La Sortita è finita: una riga dice com'è andata mentre la scena si chiude.
func _draw_ending() -> void:
	var k := clampf((stage.ending_time() - BANNER_AT) * 5.0, 0.0, 1.0)
	var won := stage.won()
	var title := "VIA LIBERA" if won else "NAVICELLE ABBATTUTE"
	var hint := ("%s scende sulla Terra!" % EnemyManager.title(combat_manager.encounter) if stage.has_boss() else "L'avanguardia è distrutta") if won \
		else "Le difese orbitali non hanno retto"
	var y := maxf(size.y * 0.15, 52.0)      # in alto: la capsula che scende resta visibile
	_overlay.draw_rect(Rect2(0, y - 46.0 * k, size.x, 92.0 * k), Color("#0b0916", 0.72 * k))
	for side in [-1.0, 1.0]:
		_overlay.draw_rect(Rect2(0, y + side * 46.0 * k - 1.0, size.x, 2), Color(UiPalette.YELLOW if won else Color("#ff5a4a"), k))
	_text(title, Vector2(size.x / 2.0 + (1.0 - k) * 80.0, y + 4.0), 36, Color(UiPalette.YELLOW if won else Color("#ff7a5a"), k), 10)
	_text(hint, Vector2(size.x / 2.0 - (1.0 - k) * 80.0, y + 32.0), 18, Color(1.0, 0.95, 0.86, k), 6, CombatLook.TEXT_BOLD)


## Versione senza disegni (se mancano le immagini): forme semplici.
func _draw_plain() -> void:
	var cm := combat_manager
	var front := 0
	for e in cm.enemies:
		if e["hp"] <= 0:
			continue
		var p := _to_screen(cm.enemy_pos(e))
		var color := COLOR_FRONT if front < CombatManager.WAVE_SIZE else COLOR_ENEMY
		front += 1
		_overlay.draw_colored_polygon(PackedVector2Array([p + Vector2(-ENEMY_SIZE, -ENEMY_SIZE * 0.7),
			p + Vector2(ENEMY_SIZE, -ENEMY_SIZE * 0.7), p + Vector2(0, ENEMY_SIZE)]), color)
	for nav in cm.navicelle:
		var p := _to_screen(nav["pos"])
		_overlay.draw_colored_polygon(PackedVector2Array([p + Vector2(-SHIP_SIZE, SHIP_SIZE * 0.7),
			p + Vector2(SHIP_SIZE, SHIP_SIZE * 0.7), p + Vector2(0, -SHIP_SIZE)]), COLOR_SHIP if nav["hp"] > 0 else Color(0.3, 0.3, 0.3))
		_text(nav["pilot"].short_name(), p + Vector2(0, SHIP_SIZE + 20), 12, Color.WHITE)
