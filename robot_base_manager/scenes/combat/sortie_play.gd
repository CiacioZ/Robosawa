# sortie_play.gd - La Sortita da giocare: campo, comandi e plancia (2026-12-27)
# Legge tastiera e mouse, fa avanzare SortieGame e mostra ShooterStage; sotto, le schede
# dei Piloti (cliccarle vuol dire prendere i comandi di quella navicella) e i comandi
# speciali. La partita sta tutta in SortieGame, i disegni in ShooterStage.
class_name SortiePlay
extends VBoxContainer

const NERVES_EVERY := 12.0          # ogni quanto si controllano crolli e disobbedienza
const BANNER_SECONDS := 2.2
const LESSON_SECONDS := 5.0         # quanto resta un suggerimento

var combat_manager: CombatManager
var game: SortieGame
var stage: ShooterStage
var arena: Control
var prompt: KeyPrompt
var paused := false
var _overlay: Control
var _cards: Array[ShipCard] = []
var _weapon: Label
var _dash: Button
var _bomb: Button
var _cover: Button
var _swap: Button
var _scraps: Label
var _tender: Label                  # la navicella di supporto: HP e carichi
var _nerves := NERVES_EVERY
var _banner := ["", "", -9.0]       # titolo, riga sotto, quando
var _row: HBoxContainer
var _tight := false
var _hand := "tasti"                # ultimo comando usato: "tasti" o "mouse"
var _lessons := {}                  # suggerimenti già dati → quando
var _mouse_fire := false


func _init() -> void:
	name = "SortiePlay"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 6)
	arena = Control.new()
	arena.name = "Arena"
	arena.size_flags_vertical = Control.SIZE_EXPAND_FILL
	arena.clip_contents = true
	arena.mouse_filter = Control.MOUSE_FILTER_STOP
	arena.gui_input.connect(_on_arena_input)
	add_child(arena)
	prompt = KeyPrompt.new()
	add_child(prompt)


func setup(cm: CombatManager) -> void:
	combat_manager = cm
	game = SortieGame.create(cm.sortie_forces())
	game.auto = cm.sortie_auto
	game.on_hit = cm.sortie_hit
	game.on_support = cm.hit_support
	if SortieStage.available():
		stage = ShooterStage.new()
		stage.combat_manager = cm
		stage.game = game
		arena.add_child(stage)
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_overlay)
	arena.add_child(_overlay)
	_build_console()
	_refresh()
	if cm.scramble_message != "":
		_say("SORTITA", cm.scramble_message)


# --- Plancia ---

func _build_console() -> void:
	var panel := PanelContainer.new()
	panel.name = "Console"
	add_child(panel)
	CombatConsole.pad(panel, 8)
	var row := HBoxContainer.new()
	_row = row
	panel.add_child(row)
	var fleet := HBoxContainer.new()
	fleet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fleet.add_theme_constant_override("separation", 6)
	row.add_child(fleet)
	for i in game.ships.size():
		var card := ShipCard.create(game.ships[i]["nav"].get("slot", i), game.ships[i]["nav"]["pilot"])
		card.tooltip_text = "%s — %s: %s.\nPremi per prendere i comandi della sua navicella (o Tab)." % [
			game.ships[i]["nav"]["pilot"].short_name(), _weapon_of(i)["name"], _weapon_of(i)["hint"]] if game.ships.size() > 1 \
			else "%s, da solo contro tutti: con Tab cambi arma." % game.ships[i]["nav"]["pilot"].short_name()
		card.pressed.connect(func(): _switch(i if game.ships.size() > 1 else -1))
		if game.ships.size() == 1:
			card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			card.custom_minimum_size.x = 230
		fleet.add_child(card)
		_cards.append(card)
	var arms := VBoxContainer.new()
	arms.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(arms)
	_weapon = Label.new()
	_weapon.add_theme_font_override("font", CombatLook.TEXT_BOLD)
	arms.add_child(_weapon)
	_scraps = Label.new()
	_scraps.add_theme_font_size_override("font_size", 14)
	_scraps.tooltip_text = "Rottami raccolti in volo: a fine scontro diventano Leghe"
	_scraps.mouse_filter = Control.MOUSE_FILTER_STOP
	arms.add_child(_scraps)
	_tender = Label.new()
	_tender.add_theme_font_size_override("font_size", 14)
	_tender.mouse_filter = Control.MOUSE_FILTER_STOP
	_tender.visible = not game.tender.is_empty()
	_tender.tooltip_text = "La navicella di supporto vola in fondo e non spara. Se la abbattono si perde quello che porta."
	arms.add_child(_tender)
	_dash = _command("Scatto", "Maiusc", "Per un attimo sei velocissimo e i colpi ti attraversano (Maiusc o tasto destro del mouse)", func(): game.dash())
	_bomb = _command("Sbarramento", "E", "Una salva di missili davanti a te: colpisce tutti e cancella i colpi nemici (E)", func(): game.bomb())
	_swap = _command("Cambia" if game.ships.size() > 1 else "Arma", "Tab", "Prendi i comandi della prossima navicella: ognuna ha un'arma diversa (Tab)" if game.ships.size() > 1
		else "Cambia arma (Tab)", func(): _switch(-1))
	_cover = _command("Copritemi", "Q", "Ordine ai compagni: formazione larga all'attacco, oppure stretti attorno a te (Q)", func(): game.toggle_cover())
	_cover.toggle_mode = true
	_cover.visible = game.ships.size() > 1
	for b in [_dash, _bomb, _swap, _cover]:
		row.add_child(b)
	_fit_console(true)


## Finestra piccola, interfaccia ingrandita o cinque Piloti: la plancia si stringe.
func _fit_console(first := false) -> void:
	var room := get_viewport_rect().size.x if is_inside_tree() else 1280.0
	var tight := room < 740.0 + game.ships.size() * 118.0
	if tight == _tight and not first:
		return
	_tight = tight
	_row.add_theme_constant_override("separation", 8 if tight else 14)
	(_weapon.get_parent() as Control).custom_minimum_size.x = 120 if tight else 172
	_weapon.add_theme_font_size_override("font_size", 14 if tight else 16)
	_scraps.add_theme_font_size_override("font_size", 13 if tight else 14)
	_tender.add_theme_font_size_override("font_size", 13 if tight else 14)
	for b in [_dash, _bomb, _swap, _cover]:
		b.custom_minimum_size.x = 84 if tight else 104
		b.add_theme_font_size_override("font_size", 12 if tight else 14)
	for card in _cards:
		card.tighten(tight)


func _command(text: String, key: String, tip: String, action: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(104, 72)
	b.text = "%s\n%s" % [text, key]
	b.set_meta("nome", text)
	b.set_meta("tasto", key)
	b.tooltip_text = tip
	b.add_theme_font_size_override("font_size", 14)
	b.set_meta("muto", true)       # il suono lo fa quello che succede, non il tasto
	b.pressed.connect(func():
		if not paused:
			action.call())
	return b


func _weapon_of(i: int) -> Dictionary:
	return SortieGame.WEAPONS[game.ships[i]["weapon"]]


func _switch(to: int) -> void:
	if paused or not game.switch_ship(to):
		return
	var w := _weapon_of(game.lead)
	_say(w["name"].to_upper(), "%s — %s" % [game.ships[game.lead]["nav"]["pilot"].short_name(), w["hint"]])


func _refresh() -> void:
	_fit_console()
	for i in _cards.size():
		_cards[i].refresh(game.ships[i]["nav"], game.ships[i]["nav"]["hp"])
		_cards[i].set_pressed_no_signal(i == game.lead and game.is_flying(i))
		if game.ships[i]["late"] > 0.0:
			_cards[i].show_late(game.ships[i]["late"])
	var w := _weapon_of(game.lead)
	_weapon.text = "%s %s" % [w["name"], "★".repeat(game.power)]
	_scraps.text = ("%d⚙️ · %d abbattuti" if _tight else "Rottami: %d⚙️ · abbattuti %d") % [game.scraps, game.count["abbattuti"]]
	if not game.allies.is_empty():
		_scraps.text = "🌍 Navi delle regioni: %d/%d" % [game.alive_allies().size(), game.allies.size()] if not _tight else "🌍 %d/%d" % [game.alive_allies().size(), game.allies.size()]
	if _tender.visible:
		_refresh_tender()
	var cool: float = game.ships[game.lead]["dash_cool"]
	_dash.disabled = cool > 0.0
	_bomb.text = "Sbarramento\nE  ×%d" % game.bombs
	_bomb.disabled = game.bombs <= 0
	_cover.text = "%s\nQ" % ("Attaccate" if game.cover else "Copritemi")
	_cover.set_pressed_no_signal(game.cover)


func _refresh_tender() -> void:
	var nav: Dictionary = game.tender["nav"]
	var ratio: float = float(nav["hp"]) / nav["max_hp"]
	var cargo: Array = nav["loads"].map(func(id): return SupportShip.LOADS[id]["icon"])
	if combat_manager.launcher == SupportShip.SHIP:
		cargo.push_front("🤖")
	if nav["hp"] <= 0:
		_tender.text = "Supporto: abbattuta"
	elif game.tender["late"] > 0.0:
		_tender.text = "Supporto: tra %d s" % ceili(game.tender["late"])
	else:
		_tender.text = "%s %d/%d %s" % ["Sup." if _tight else "Supporto", nav["hp"], nav["max_hp"], "".join(cargo)]
	_tender.add_theme_color_override("font_color", UiPalette.DANGER if ratio <= 0.35 else (UiPalette.WARNING if game.tender_in_danger() else UiPalette.TEXT))


# --- Comandi ---

func set_paused(on: bool) -> void:
	paused = on
	if stage != null:
		stage.frozen = on


func _on_arena_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.relative.length() > 1.0:
		_hand = "mouse"
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_mouse_fire = event.pressed
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed and not paused:
			game.dash()
		_hand = "mouse"


## I tasti che valgono al momento della pressione; true se il tasto è stato usato.
func handle_key(key: int) -> bool:
	match key:
		KEY_SHIFT:
			game.dash()
		KEY_E:
			game.bomb()
		KEY_TAB:
			_switch(-1)
		KEY_Q:
			if game.ships.size() > 1:
				game.toggle_cover()
		KEY_SPACE, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_W, KEY_A, KEY_S, KEY_D:
			pass      # si leggono tenendoli premuti, in _read_hands
		_:
			if key >= KEY_1 and key < KEY_1 + maxi(game.ships.size(), 3) and (game.ships.size() == 1 or key - KEY_1 < game.ships.size()):
				_switch(key - KEY_1)
			else:
				return false
	return true


func _read_hands() -> void:
	var dir := Vector2(
		float(Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A)),
		float(Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W)))
	if dir != Vector2.ZERO:
		_hand = "tasti"
	game.move = dir.normalized()
	game.pointer = Vector2(-1, -1)
	if _hand == "mouse" and stage != null and Rect2(Vector2.ZERO, arena.size).has_point(arena.get_local_mouse_position()):
		game.pointer = arena.get_local_mouse_position() / stage.scale_px()
	game.firing = Input.is_key_pressed(KEY_SPACE) or _mouse_fire


## Un pezzo di partita. Lo chiama CombatPhaseShooter a ogni fotogramma.
func advance(delta: float) -> void:
	if paused or game.stage == SortieGame.Stage.OVER:
		return
	if DisplayServer.get_name() != "headless":
		_read_hands()
	game.auto = combat_manager.sortie_auto
	var before := game.events.size()
	game.step(delta)
	combat_manager.sortie_time = game.time
	_announce(game.events.slice(before))
	_nerves -= delta
	if _nerves <= 0.0:
		_nerves += NERVES_EVERY
		var news := combat_manager.sortie_nerves(game.cover)
		for i in news["refused"]:
			game.hold_back(i)
		if not news["texts"].is_empty():
			_say("ATTENZIONE", " ".join(news["texts"]))
	_refresh()
	if game.stage == SortieGame.Stage.OVER:
		combat_manager.finish_sortie(game)


## Le ondate e la nave madre si annunciano da sole.
func _announce(news: Array) -> void:
	for e in news:
		match e[0]:
			"ondata":
				var kinds := []
				for g in game.waves[e[2] - 1]:
					kinds.append(ALIEN_HINTS[g[0]])
				_say("ONDATA %d DI %d" % [e[2], game.waves.size()], kinds[0])
			"varco":
				if game.forces.get("crossing", true):
					_say("IL VARCO", "Via libera: si passa dall'altra parte")
				else:
					_say("IL VARCO SI SPALANCA", "Esce la guardia dell'Imperatore")
			"oltre":
				if game.forces.get("crossing", true):
					_say("IL MONDO DELL'IMPERATORE", "Un attimo di respiro: le squadre riparano le navicelle. Poi arriva la sua guardia")
			"arrivo":
				_say("%s È QUI" % game.ships[e[2]]["nav"]["pilot"].short_name().to_upper(), "Il suo pozzo di lancio era rovinato: è partito dopo gli altri")
			"supporto_arriva":
				_say("LA NAVICELLA DI SUPPORTO È QUI", "Vola in fondo, dietro a voi")
			"supporto_abbattuta":
				_say("NAVICELLA DI SUPPORTO ABBATTUTA", _loss_text())
			"nave_madre":
				_say("L'AMMIRAGLIA DELL'IMPERATORE" if game.gate_at > 0 else "LA NAVE MADRE", "Distruggi le quattro torrette, poi il nucleo: il mostro arriverà ferito")
			"abbattuta":
				if not game.alive_ships().is_empty():
					var pilot: StaffData = game.ships[e[2]]["nav"]["pilot"]
					_say("%s ABBATTUTO" % pilot.short_name().to_upper(), "Hai preso i comandi di %s" % game.ships[game.lead]["nav"]["pilot"].short_name())
					Audio.say(pilot, "urlo")


## Che cosa si è perso con la navicella di supporto.
func _loss_text() -> String:
	var lost: Array = combat_manager.support.get("lost_loads", []).map(func(id): return SupportShip.load_name(id))
	if combat_manager.pieces_sunk > 0:
		return "Persi i pezzi del Robot: %s" % ("li lancerà la catapulta" if combat_manager.launcher != "" else "senza Tecnici alla catapulta dovrà farne a meno")
	return "Il Pilota è in salvo. %s" % ("Persi: %s" % ", ".join(lost) if not lost.is_empty() else "La stiva era vuota")


## Come si combatte ogni nave aliena, in una riga.
const ALIEN_HINTS := {
	"invasori": "Dischi invasori: sparano dove sei, poi si tuffano",
	"volanti": "Stormi: entrano dai lati e attraversano lo schermo",
	"covata": "Navi covata: colpisci le uova prima che si aprano",
	"colossi": "Navi colossali: distruggi i cannoni uno alla volta, poi lo scafo",
	"corazzati": "Corazzati: lenti, i colpi normali rimbalzano a metà",
	"veloci": "Caccia veloci: arrivano in picchiata",
	"rigeneranti": "Rigeneranti: se smetti di colpirli guariscono",
	"divoratori": "Divoratori: ti inseguono per morderti",
	"spettri": "Spettri: quando svaniscono non si possono colpire",
	"sciame": "Sciame: tanti, piccoli, in fila",
	"vampiri": "Vampiri: il filo di luce è l'avviso, poi arriva il raggio",
	"viaggiatori": "Viaggiatori: saltano da un punto all'altro",
	"ferrofagi": "Ferrofagi: seminano mine, falle scoppiare da lontano",
	"kurogane": "Droni del Robot nero: ti restano davanti e sparano a raffica",
	"guardia": "La guardia dell'Imperatore: girano in cerchio e sparano a ventaglio",
}


func _say(title: String, hint: String) -> void:
	_banner = [title, hint, Time.get_ticks_msec() / 1000.0]


## Il suggerimento sotto il campo: i comandi arrivano uno alla volta, quando servono.
func refresh_prompt() -> void:
	if game.stage == SortieGame.Stage.OVER:
		return
	if game.auto:
		prompt.show_prompt("", "Pilota automatico: guida il computer di bordo")
		return
	var s: Dictionary = game.ships[game.lead]
	var close := game.bullets.filter(func(b): return b["pos"].distance_to(s["pos"]) < 60.0).size()
	if _lesson("muovi", true):
		prompt.show_prompt("SPAZIO", "Tieni premuto per sparare · frecce (o mouse) per muoverti", true)
	elif _lesson("scatto", close >= 1 and s["dash_cool"] <= 0.0):
		prompt.show_prompt("MAIUSC", "Scatto: passi in mezzo ai colpi", true)
	elif _lesson("proteggi", game.tender_in_danger()):
		prompt.show_prompt("", "Mirano alla navicella di supporto: mettiti in mezzo, o abbattili prima che sparino", true)
	elif _lesson("bomba", game.bombs > 0 and (game.aliens.size() >= 5 or game.bullets.size() > 10)):
		prompt.show_prompt("E", "Sbarramento: colpisce tutti e cancella i colpi nemici", true)
	elif _lesson("cambio", game.wave >= 2):
		prompt.show_prompt("TAB", "Prendi un'altra navicella: ognuna ha un'arma diversa" if game.ships.size() > 1 else "Cambia arma", true)
	elif _lesson("copri", game.ships.size() > 1 and game.wave >= 3):
		prompt.show_prompt("Q", "«Copritemi»: i compagni ti volano attorno", true)
	elif game.stage == SortieGame.Stage.MOTHER:
		prompt.show_prompt("", "%s · il mostro si sgancia tra %.0f s" % [
			"Colpisci il nucleo!" if game.mother["state"] == "nucleo" else "Prima le torrette, poi il nucleo", ceilf(game.mother_left())])
	else:
		prompt.show_prompt("", "Il tuo bersaglio è il puntino bianco: conta solo quello")


## Vero mentre va mostrato quel suggerimento: la prima volta che serve, per qualche secondo.
func _lesson(id: String, when: bool) -> bool:
	if _lessons.has(id):
		return game.time - _lessons[id] < LESSON_SECONDS
	if not when or _lessons.values().any(func(t): return game.time - t < LESSON_SECONDS):
		return false
	_lessons[id] = game.time
	return true


# --- Scritte sopra il campo ---

func _process(_delta: float) -> void:
	if _overlay != null and is_visible_in_tree():
		_overlay.queue_redraw()


func _text(text: String, center: Vector2, font_size: int, color: Color, outline := 6, font: Font = CombatLook.DISPLAY) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var at := Vector2(clampf(center.x - w / 2.0, 6.0, maxf(arena.size.x - w - 6.0, 6.0)), center.y)
	_overlay.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline, Color(Color("#0b0916"), color.a))
	_overlay.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw_overlay() -> void:
	if stage == null or game == null:
		return
	if stage.arrived():
		for i in game.ships.size():
			_draw_ship_label(i)
		for t in stage.texts:
			var age: float = stage._clock - t[3]
			var fade := clampf((SortieArena.LABEL_SECONDS - age) * 3.0, 0.0, 1.0)
			var at: Vector2 = stage.to_screen(t[1]) + Vector2(0, -22.0 * minf(age, 1.0))
			_text(t[0], Vector2(at.x, maxf(at.y, 26.0)), int((22 if t[4] else 15) * (1.0 + 0.6 * exp(-age * 14.0))), Color(t[2], fade))
	if stage.is_over():
		if stage.ending_time() > SortieArena.BANNER_AT:
			_draw_ending()
	else:
		_draw_banner()
	_overlay.draw_rect(Rect2(Vector2.ZERO, arena.size), CombatLook.EDGE, false, 2.0)


## Sotto ogni navicella la barra degli HP; il nome solo sotto la tua.
func _draw_ship_label(i: int) -> void:
	if not stage.ship_alive(i) or (stage.won() and stage.ending_time() > 0.6):
		return
	var p: Vector2 = stage.to_screen(stage.ship_at(i))
	var mine := i == game.lead
	var half := 24.0 if mine else 17.0
	var y := minf(p.y + 21.0 * stage.scale_px(), arena.size.y - 22.0)
	var ratio := clampf(stage.ship_ratio(i), 0.0, 1.0)
	var color := Color("#7fe36a") if ratio > 0.5 else (Color("#ecaa11") if ratio > 0.25 else Color("#ff5a3c"))
	_overlay.draw_rect(Rect2(p.x - half - 2, y - 2, half * 2 + 4, 8), Color("#0b0916"))
	_overlay.draw_rect(Rect2(p.x - half, y, half * 2 * ratio, 4), color)
	if mine:
		_text(game.ships[i]["nav"]["pilot"].short_name(), Vector2(p.x, y + 19), 13, UiPalette.YELLOW, 5, CombatLook.TEXT_BOLD)


func _draw_banner() -> void:
	var age: float = Time.get_ticks_msec() / 1000.0 - _banner[2]
	if age > BANNER_SECONDS or _banner[0] == "":
		return
	var k := clampf(age * 6.0, 0.0, 1.0)
	var fade := clampf((BANNER_SECONDS - age) * 3.0, 0.0, 1.0)
	var y := arena.size.y * 0.44
	_overlay.draw_rect(Rect2(0, y - 34.0 * k, arena.size.x, 62.0 * k), Color("#0b0916", 0.55 * fade))
	_text(_banner[0], Vector2(arena.size.x / 2.0 + (1.0 - k) * 60.0, y), 28, Color(UiPalette.YELLOW, fade), 8)
	_text(_banner[1], Vector2(arena.size.x / 2.0 - (1.0 - k) * 60.0, y + 22.0), 16, Color(1.0, 0.95, 0.86, fade), 5, CombatLook.TEXT_BOLD)


func _draw_ending() -> void:
	var k := clampf((stage.ending_time() - SortieArena.BANNER_AT) * 5.0, 0.0, 1.0)
	var won := stage.won()
	var title := "NAVICELLE ABBATTUTE"
	var hint := "Le difese orbitali non hanno retto"
	if won:
		title = "NAVE MADRE DISTRUTTA" if game.core_broken else ("VIA LIBERA" if not stage.has_boss() else "IL MOSTRO SI SGANCIA")
		hint = "%s arriva sulla Terra%s" % [EnemyManager.title(combat_manager.encounter), ", ferito" if game.core_broken else ""] if stage.has_boss() \
			else "L'avanguardia è distrutta"
		if game.gate_at > 0:
			title = "AMMIRAGLIA DISTRUTTA" if game.core_broken else "LA GUARDIA HA CEDUTO"
			hint = "L'Imperatore %s%s" % ["ti aspetta davanti al suo trono" if combat_manager.beyond else "scende sulla Terra", ", ferito" if game.core_broken else ""]
	var y := maxf(arena.size.y * 0.3, 52.0)
	_overlay.draw_rect(Rect2(0, y - 46.0 * k, arena.size.x, 92.0 * k), Color("#0b0916", 0.72 * k))
	_text(title, Vector2(arena.size.x / 2.0 + (1.0 - k) * 80.0, y + 4.0), 36, Color(UiPalette.YELLOW if won else Color("#ff7a5a"), k), 10)
	_text(hint, Vector2(arena.size.x / 2.0 - (1.0 - k) * 80.0, y + 32.0), 18, Color(1.0, 0.95, 0.86, k), 6, CombatLook.TEXT_BOLD)
