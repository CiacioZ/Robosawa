class_name RobosawaTheme
extends RefCounted
## Il tema dell'interfaccia con i colori del logo (vedi UiPalette).
## tools/build_theme.gd lo salva in PATH, che è il tema del progetto
## (Impostazioni progetto → GUI → Tema → Personalizzato): dopo aver cambiato
## questo file o la palette va rilanciato quello.
##
## Pannelli, tasti e barre sono piastre in pixel art (PixelStyle); i caratteri hanno in coda
## le icone del gioco, che prendono il posto delle emoji.

const PATH := "res://assets/theme/robosawa_theme.tres"
## Tema per i contenitori il cui testo sta direttamente sullo sfondo delle schermate
## (menu, nuova partita, barra degli strumenti): solo i colori del testo.
const ON_BG_PATH := "res://assets/theme/robosawa_theme_on_background.tres"
const P := preload("res://scripts/ui/ui_palette.gd")
## Inclinazione dei pulsanti del menu principale, come i lati della fascia del logo
const SLANT := 0.36

## Varianti da assegnare con theme_type_variation
const PRIMARY_BUTTON := &"PrimaryButton"            ## rosso: l'azione principale o l'allarme
const SLANTED_BUTTON := &"SlantedButton"            ## inclinato (menu principale)
const SLANTED_PRIMARY_BUTTON := &"SlantedPrimaryButton"
const HEADER_LABEL := &"HeaderLabel"                ## titolo di sezione in giallo
const MUTED_LABEL := &"MutedLabel"                  ## testo secondario
const GAUGE_LABEL := &"GaugeLabel"                  ## numero in un quadrante (barra in alto)
const CARD_BUTTON := &"CardButton"                  ## scheda con un disegno (stanze da costruire)
const DRAWER_PANEL := &"DrawerPanel"                ## pannello appoggiato sulla mappa
const WINDOW_PANEL := &"WindowPanel"                ## finestra in primo piano (bordo giallo)
const STATUS_PANEL := &"StatusPanel"                ## messaggio in fondo alla mappa
const ALERT_PANEL := &"AlertPanel"                  ## lo stesso, quando la base prende danni

const BUTTON_STATES := ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]


## Colori del testo sullo sfondo: scuri sul crema, crema sul blu.
## Un pannello dentro un contenitore con questo tema riprende il tema normale (panel_theme).
static func build_on_background() -> Theme:
	var t := Theme.new()
	t.set_color("font_color", &"Label", P.on_bg_text())
	t.set_type_variation(HEADER_LABEL, &"Label")
	t.set_color("font_color", HEADER_LABEL, P.on_bg_accent())
	t.set_type_variation(MUTED_LABEL, &"Label")
	t.set_color("font_color", MUTED_LABEL, P.on_bg_muted())
	for type in [&"CheckBox", &"CheckButton"]:
		for c in ["font_color", "font_pressed_color", "font_focus_color"]:
			t.set_color(c, type, P.on_bg_text())
		for c in ["font_hover_color", "font_hover_pressed_color"]:
			t.set_color(c, type, P.on_bg_accent())
		t.set_color("font_disabled_color", type, P.on_bg_muted())
	# Il riquadro dei suggerimenti è sempre scuro: il suo testo resta crema anche qui
	# (senza, prendeva il colore di Label qui sopra e non si leggeva)
	t.set_color("font_color", &"TooltipLabel", P.TEXT)
	return t


## Da assegnare a un contenitore il cui testo sta sullo sfondo.
static func on_background() -> Theme:
	return load(ON_BG_PATH)


## Da assegnare a un pannello dentro un contenitore on_background(): torna il tema normale.
static func panel_theme() -> Theme:
	return load(PATH)


## I caratteri del gioco, ognuno con le icone in coda: ⚡ o ⚙️ in un testo diventano i disegni di
## assets/fonts/robosawa-icone.ttf (tools/art/scontro/icone.py). Li crea tools/build_theme.gd.
const ICON_FONT := "res://assets/fonts/robosawa-icone.ttf"
const FONTS := {
	"testo": "res://assets/fonts/barlow-500.woff2",
	"forte": "res://assets/fonts/barlow-600.woff2",
	"titoli": "res://assets/fonts/chakra-petch-700.woff2",
}
const FONT_SIZE := 16
const HEADER_SIZE := 16

## Icone dei controlli, a quadretti di 2 punti: k china, s scuro, b bordo, y giallo, c crema, r rosso
const PIXEL_COLORS := {"k": "#0b1620", "s": "#0e2131", "b": "#2a577a", "y": "#ecaa11", "c": "#efdbbd", "r": "#d82e18", "d": "#5e7385"}
const CHECK_OFF := [".kkkkkkkk.", "kbbbbbbbbk", "kbssssssbk", "kbssssssbk", "kbssssssbk", "kbssssssbk", "kbssssssbk", "kbssssssbk", "kbbbbbbbbk", ".kkkkkkkk."]
const CHECK_ON := [".kkkkkkkk.", "kyyyyyyyyk", "kyssssssyk", "kyssssscyk", "kyssssccyk", "kycssccsyk", "kyccccssyk", "kysccsssyk", "kyyyyyyyyk", ".kkkkkkkk."]
const TOGGLE_OFF := [".kkkkkkkkkkk.", "kbbbbbbbbbbbk", "kbdddsssssssk", "kbdddsssssssk", "kbdddsssssssk", "kbbbbbbbbbbbk", ".kkkkkkkkkkk."]
const TOGGLE_ON := [".kkkkkkkkkkk.", "kyyyyyyyyyyyk", "krrrrrrrcccyk", "krrrrrrrcccyk", "krrrrrrrcccyk", "kyyyyyyyyyyyk", ".kkkkkkkkkkk."]
const ARROW := [".......", "yyyyyyy", ".yyyyy.", "..yyy..", "...y...", "......."]
const GRABBER := [".kkkk.", "kyyyyk", "kyccyk", "kyccyk", "kyyyyk", "kyyyyk", "kyyyyk", ".kkkk."]
const CLOSE := ["r.....r", "rr...rr", ".rr.rr.", "..rrr..", ".rr.rr.", "rr...rr", "r.....r"]


static var _icons := {}


static func font_path(name: String) -> String:
	return "res://assets/fonts/robosawa_%s.tres" % name


static func font(name: String) -> Font:
	return load(font_path(name))


## Un carattere con le icone in coda.
static func build_font(name: String) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = load(FONTS[name])
	f.fallbacks = [load(ICON_FONT)] as Array[Font]
	return f


static func build() -> Theme:
	var t := Theme.new()
	t.default_font = font("testo")
	t.default_font_size = FONT_SIZE
	_buttons(t, &"Button")
	_buttons(t, &"OptionButton")
	_primary(t)
	_slanted(t, SLANTED_BUTTON, &"Button")
	_slanted(t, SLANTED_PRIMARY_BUTTON, PRIMARY_BUTTON)
	_cards(t)
	_checks(t)
	_labels(t)
	_panels(t)
	_inputs(t)
	_popups(t)
	_bars(t)
	return t


## Un'icona a quadretti, netta a ogni scala dell'interfaccia.
static func pixel_icon(rows: Array, px := 2.0) -> Texture2D:
	var key := "%s%s" % ["".join(rows), px]
	if _icons.has(key):
		return _icons[key]
	var svg := ""
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if PIXEL_COLORS.has(row[x]):
				svg += '<rect x="%s" y="%s" width="%s" height="%s" fill="%s"/>' % [x * px, y * px, px, px, PIXEL_COLORS[row[x]]]
	_icons[key] = DPITexture.create_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="%s" height="%s" shape-rendering="crispEdges">%s</svg>'
		% [String(rows[0]).length() * px, rows.size() * px, svg])
	return _icons[key]


# --- Pulsanti ---

## Un tasto sporgente: chiaro in alto, scuro in basso.
static func _key(fill: Color, border: Color, margin := Vector2(10, 5)) -> PixelStyle:
	var s := PixelStyle.plate(fill, border, margin)
	s.light = fill.lightened(0.22)
	s.shade = fill.darkened(0.38)
	s.content_margin_bottom = margin.y + 1
	return s


## Lo stesso tasto premuto o acceso: rientra e il testo scende.
static func _key_down(fill: Color, border: Color, margin := Vector2(10, 5)) -> PixelStyle:
	var s := PixelStyle.plate(fill, border, margin)
	s.light = fill.darkened(0.4)
	s.content_margin_top = margin.y + 1
	return s


## Contorno del controllo attivo da tastiera, sopra lo stile normale.
static func _focus_frame() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.draw_center = false
	s.border_color = Color(P.CREAM, 0.85)
	s.set_border_width_all(2)
	s.set_expand_margin_all(1)
	return s


static func _key_states(t: Theme, type: StringName, fill: Color, hover: Color, down: Color, border: Color, hot: Color) -> void:
	t.set_stylebox("normal", type, _key(fill, border))
	t.set_stylebox("hover", type, _key(hover, hot))
	t.set_stylebox("pressed", type, _key_down(down, P.YELLOW))
	t.set_stylebox("hover_pressed", type, _key_down(down.lightened(0.12), P.YELLOW))
	# Spento: piatto e grigio (senza trasparenze: sta anche sullo sfondo crema)
	var off := PixelStyle.plate(P.PANEL.lerp(P.DISABLED, 0.22), P.PANEL.lerp(P.DISABLED, 0.38), Vector2(10, 5))
	off.outline = P.INK.lerp(P.DISABLED, 0.25)
	t.set_stylebox("disabled", type, off)
	t.set_stylebox("focus", type, _focus_frame())


## Pulsanti normali: blu dell'elmo; acceso (interruttori) = bordo giallo.
static func _buttons(t: Theme, type: StringName) -> void:
	_key_states(t, type, P.RAISED, P.RAISED_HOVER, P.STEEL.darkened(0.25), P.BORDER, P.BORDER_LIGHT)
	t.set_font("font", type, font("forte"))
	t.set_color("font_color", type, P.TEXT)
	t.set_color("font_hover_color", type, P.TEXT_ON_RED)
	t.set_color("font_pressed_color", type, P.HIGHLIGHT)
	t.set_color("font_hover_pressed_color", type, P.HIGHLIGHT)
	t.set_color("font_focus_color", type, P.TEXT)
	t.set_color("font_disabled_color", type, P.DISABLED.lightened(0.15))
	if type == &"OptionButton":
		t.set_icon("arrow", type, pixel_icon(ARROW))
		t.set_constant("arrow_margin", type, 8)


## Pulsante principale: rosso del sole, bordo giallo sotto il mouse.
static func _primary(t: Theme) -> void:
	var type := PRIMARY_BUTTON
	t.set_type_variation(type, &"Button")
	_key_states(t, type, P.ACTION, P.ACTION.lightened(0.12), P.ACTION_DARK, Color("#ff7a4a"), P.YELLOW)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(c, type, P.TEXT_ON_RED)
	t.set_color("font_disabled_color", type, P.DISABLED.lightened(0.15))


## Variante inclinata per il menu principale: gli stessi tasti con i lati obliqui, più alti.
static func _slanted(t: Theme, type: StringName, from: StringName) -> void:
	t.set_type_variation(type, from)
	t.set_font("font", type, font("titoli"))
	for state in BUTTON_STATES:
		if state == "focus":
			continue
		var sb: PixelStyle = t.get_stylebox(state, from).duplicate()
		sb.slant = SLANT
		sb.px = 3.0
		sb.notch = 0
		t.set_stylebox(state, type, sb)
	var focus := PixelStyle.plate(Color(0, 0, 0, 0), Color(0, 0, 0, 0))
	focus.outline = Color(0, 0, 0, 0)
	t.set_stylebox("focus", type, focus)


## Schede con un disegno sopra e il testo sotto (stanze da costruire).
static func _cards(t: Theme) -> void:
	t.set_type_variation(CARD_BUTTON, &"Button")
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var sb: PixelStyle = t.get_stylebox(state, &"Button").duplicate()
		sb.content_margin_left = 6
		sb.content_margin_right = 6
		sb.content_margin_top = 53   # lo spazio del disegno (UiBits.ROOM_VIEW)
		sb.content_margin_bottom = 6
		t.set_stylebox(state, CARD_BUTTON, sb)
	t.set_font_size("font_size", CARD_BUTTON, 14)


## Caselle di spunta e interruttori: solo il segno e il testo, senza tasto intorno.
static func _checks(t: Theme) -> void:
	for type in [&"CheckBox", &"CheckButton"]:
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var empty := StyleBoxEmpty.new()
			empty.set_content_margin_all(4)
			t.set_stylebox(state, type, empty)
		t.set_stylebox("focus", type, _focus_frame())
		t.set_font("font", type, font("testo"))
		t.set_color("font_color", type, P.TEXT)
		t.set_color("font_hover_color", type, P.TEXT_ON_RED)
		t.set_color("font_pressed_color", type, P.TEXT)
		t.set_color("font_hover_pressed_color", type, P.TEXT_ON_RED)
		t.set_color("font_focus_color", type, P.TEXT)
		t.set_color("font_disabled_color", type, P.DISABLED)
		t.set_constant("h_separation", type, 8)
	for key in ["checked", "checked_disabled", "radio_checked", "radio_checked_disabled"]:
		t.set_icon(key, &"CheckBox", pixel_icon(CHECK_ON))
		t.set_icon("un" + key if not key.begins_with("radio") else key.replace("radio_", "radio_un"), &"CheckBox", pixel_icon(CHECK_OFF))
	for key in ["checked", "checked_disabled"]:
		t.set_icon(key, &"CheckButton", pixel_icon(TOGGLE_ON))
		t.set_icon("un" + key, &"CheckButton", pixel_icon(TOGGLE_OFF))
	t.set_color("checkbox_checked_color", &"CheckBox", Color.WHITE)
	t.set_color("checkbox_unchecked_color", &"CheckBox", Color.WHITE)
	t.set_color("button_checked_color", &"CheckButton", Color.WHITE)
	t.set_color("button_unchecked_color", &"CheckButton", Color.WHITE)


static func _labels(t: Theme) -> void:
	t.set_color("font_color", &"Label", P.TEXT)
	t.set_type_variation(HEADER_LABEL, &"Label")
	t.set_color("font_color", HEADER_LABEL, P.ACCENT)
	t.set_font("font", HEADER_LABEL, font("titoli"))
	t.set_font_size("font_size", HEADER_LABEL, HEADER_SIZE)
	t.set_type_variation(MUTED_LABEL, &"Label")
	t.set_color("font_color", MUTED_LABEL, P.MUTED)
	t.set_color("font_color", &"TooltipLabel", P.TEXT)
	# Un numero nel suo quadrante (le risorse nella barra in alto)
	t.set_type_variation(GAUGE_LABEL, &"Label")
	t.set_font("font", GAUGE_LABEL, font("forte"))
	t.set_stylebox("normal", GAUGE_LABEL, _sunk(Vector2(5, 3)))


## Un incavo: campi di testo, quadranti, fondo delle barre.
static func _sunk(margin: Vector2, border := P.BORDER) -> PixelStyle:
	var s := PixelStyle.plate(P.PANEL_DEEP.darkened(0.25), border.darkened(0.25), margin)
	s.outline = P.INK
	s.light = P.INK
	s.notch = 1
	return s


## Una piastra avvitata.
static func panel_style(border := P.BORDER, margin := Vector2(12, 10), fill := P.PANEL) -> PixelStyle:
	var s := PixelStyle.plate(fill, border, margin)
	s.light = fill.lightened(0.10)
	s.shade = fill.darkened(0.25)
	s.notch = 3
	s.rivets = true
	return s


## Una finestra in primo piano: bordo giallo con il segno rosso, come la fascia del logo.
static func window_style(margin := Vector2(18, 14)) -> PixelStyle:
	var s := panel_style(P.YELLOW, margin)
	s.accent = P.RED
	return s


## Un tasto della tastiera, nei suggerimenti.
static func keycap_style(fill: Color, border: Color) -> PixelStyle:
	var s := _key(fill, border, Vector2(12, 4))
	s.depth = 2
	s.notch = 1
	return s


static func _panels(t: Theme) -> void:
	var inner := PixelStyle.plate(P.PANEL.darkened(0.12), P.BORDER.darkened(0.2), Vector2(8, 6))
	inner.notch = 1
	for type in [&"PanelContainer", &"Panel"]:
		t.set_stylebox("panel", type, inner)
	# Pannelli appoggiati sulla mappa e finestre in primo piano
	t.set_type_variation(DRAWER_PANEL, &"PanelContainer")
	t.set_stylebox("panel", DRAWER_PANEL, panel_style())
	t.set_type_variation(WINDOW_PANEL, &"PanelContainer")
	t.set_stylebox("panel", WINDOW_PANEL, window_style())
	t.set_type_variation(STATUS_PANEL, &"PanelContainer")
	var status := PixelStyle.plate(Color(P.INK, 0.94), P.BORDER, Vector2(16, 9))
	status.accent = P.YELLOW
	t.set_stylebox("panel", STATUS_PANEL, status)
	t.set_type_variation(ALERT_PANEL, &"PanelContainer")
	var alert := PixelStyle.plate(Color("#3a1218", 0.97), P.RED, Vector2(16, 9))
	alert.accent = P.RED
	t.set_stylebox("panel", ALERT_PANEL, alert)
	t.set_stylebox("panel", &"PopupPanel", panel_style())
	var dialog := PixelStyle.plate(P.PANEL, Color(0, 0, 0, 0), Vector2(16, 12))
	dialog.outline = Color(0, 0, 0, 0)
	dialog.notch = 0
	t.set_stylebox("panel", &"AcceptDialog", dialog)
	# Finestre di dialogo: la barra del titolo fa parte del bordo
	for key in ["embedded_border", "embedded_unfocused_border"]:
		var frame := panel_style(P.YELLOW if key == "embedded_border" else P.BORDER, Vector2(6, 6))
		frame.rivets = false
		frame.accent = P.RED
		frame.expand = Vector4(8, 38, 8, 8)
		t.set_stylebox(key, &"Window", frame)
	t.set_constant("title_height", &"Window", 34)
	t.set_font("title_font", &"Window", font("titoli"))
	t.set_font_size("title_font_size", &"Window", 17)
	t.set_color("title_color", &"Window", P.ACCENT)
	t.set_icon("close", &"Window", pixel_icon(CLOSE))
	t.set_icon("close_pressed", &"Window", pixel_icon(CLOSE))
	var tip := PixelStyle.plate(Color(P.INK, 0.97), P.YELLOW, Vector2(10, 6))
	tip.notch = 1
	t.set_stylebox("panel", &"TooltipPanel", tip)
	for type in [&"HSeparator", &"VSeparator"]:
		var line := StyleBoxLine.new()
		line.color = P.BORDER
		line.thickness = 2
		line.vertical = type == &"VSeparator"
		t.set_stylebox("separator", type, line)


static func _inputs(t: Theme) -> void:
	var type := &"LineEdit"
	t.set_stylebox("normal", type, _sunk(Vector2(10, 5)))
	t.set_stylebox("focus", type, _focus_frame())
	t.set_stylebox("read_only", type, _sunk(Vector2(10, 5), Color(P.BORDER, 0.35)))
	t.set_color("font_color", type, P.TEXT)
	t.set_color("font_placeholder_color", type, Color(P.MUTED, 0.75))
	t.set_color("font_uneditable_color", type, P.MUTED)
	t.set_color("font_selected_color", type, P.TEXT_ON_RED)
	t.set_color("selection_color", type, Color(P.RED, 0.55))
	t.set_color("caret_color", type, P.YELLOW)


## Menu a tendina (OptionButton): voce sotto il mouse in rosso.
static func _popups(t: Theme) -> void:
	var type := &"PopupMenu"
	var panel := PixelStyle.plate(P.PANEL_DEEP, P.BORDER_LIGHT, Vector2(8, 8))
	t.set_stylebox("panel", type, panel)
	var hover := StyleBoxFlat.new()
	hover.bg_color = P.ACTION
	t.set_stylebox("hover", type, hover)
	var line := StyleBoxLine.new()
	line.color = P.BORDER
	line.thickness = 2
	t.set_stylebox("separator", type, line)
	t.set_color("font_color", type, P.TEXT)
	t.set_color("font_hover_color", type, P.TEXT_ON_RED)
	t.set_color("font_disabled_color", type, P.DISABLED)
	t.set_color("font_accelerator_color", type, P.MUTED)
	t.set_color("font_separator_color", type, P.MUTED)
	t.set_constant("v_separation", type, 6)
	for key in ["checked", "radio_checked"]:
		t.set_icon(key, type, pixel_icon(CHECK_ON))
		t.set_icon("unchecked" if key == "checked" else "radio_unchecked", type, pixel_icon(CHECK_OFF))


## Il riempimento di una barra: a tacche, come gli indicatori di una plancia.
static func bar_fill(color: Color) -> PixelStyle:
	var s := PixelStyle.plate(color, Color(0, 0, 0, 0), Vector2.ZERO)
	s.outline = Color(0, 0, 0, 0)
	s.light = color.lightened(0.35)
	s.shade = color.darkened(0.35)
	s.notch = 0
	s.ticks = 10.0
	s.expand = Vector4(-4, -4, -4, -4)   # dentro la cornice del fondo
	return s


static func _bars(t: Theme) -> void:
	var type := &"ProgressBar"
	t.set_stylebox("background", type, _sunk(Vector2(4, 4)))
	t.set_stylebox("fill", type, bar_fill(P.YELLOW))
	t.set_font("font", type, font("forte"))
	t.set_color("font_color", type, P.TEXT)
	t.set_color("font_outline_color", type, P.INK)
	t.set_constant("outline_size", type, 4)
	for bar in [&"VScrollBar", &"HScrollBar"]:
		var track := PixelStyle.plate(P.PANEL_DEEP.darkened(0.3), Color(0, 0, 0, 0), Vector2(5, 5))
		track.notch = 1
		t.set_stylebox("scroll", bar, track)
		t.set_stylebox("scroll_focus", bar, track)
		for state: Array in [["grabber", P.STEEL], ["grabber_highlight", P.BORDER_LIGHT], ["grabber_pressed", P.YELLOW]]:
			var grab := PixelStyle.plate(state[1], P.INK, Vector2(5, 5))
			grab.outline = Color(0, 0, 0, 0)
			grab.light = Color(state[1]).lightened(0.3)
			grab.notch = 1
			t.set_stylebox(state[0], bar, grab)
	for slider in [&"HSlider", &"VSlider"]:
		t.set_stylebox("slider", slider, _sunk(Vector2(4, 4)))
		for state in ["grabber", "grabber_highlight", "grabber_disabled"]:
			t.set_icon(state, slider, pixel_icon(GRABBER))
