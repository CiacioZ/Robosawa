class_name RobosawaTheme
extends RefCounted
## Il tema dell'interfaccia con i colori del logo (vedi UiPalette).
## tools/build_theme.gd lo salva in PATH, che è il tema del progetto
## (Impostazioni progetto → GUI → Tema → Personalizzato): dopo aver cambiato
## questo file o la palette va rilanciato quello.
##
## Ogni stile parte da quello del tema predefinito di Godot e ne cambia solo colori
## e bordi: margini e misure restano gli stessi, così l'impaginazione non si sposta.

const PATH := "res://assets/theme/robosawa_theme.tres"
## Tema per i contenitori il cui testo sta direttamente sullo sfondo delle schermate
## (menu, nuova partita, barra degli strumenti): solo i colori del testo.
const ON_BG_PATH := "res://assets/theme/robosawa_theme_on_background.tres"
const P := preload("res://scripts/ui/ui_palette.gd")
const RADIUS := 4
## Inclinazione dei pulsanti del menu principale, come i lati della fascia del logo
const SLANT := 0.22

## Varianti da assegnare con theme_type_variation
const PRIMARY_BUTTON := &"PrimaryButton"            ## rosso: l'azione principale o l'allarme
const SLANTED_BUTTON := &"SlantedButton"            ## inclinato (menu principale)
const SLANTED_PRIMARY_BUTTON := &"SlantedPrimaryButton"
const HEADER_LABEL := &"HeaderLabel"                ## titolo di sezione in giallo
const MUTED_LABEL := &"MutedLabel"                  ## testo secondario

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
	t.set_color("checkbox_checked_color", &"CheckBox", P.on_bg_accent())
	t.set_color("checkbox_unchecked_color", &"CheckBox", P.on_bg_text())
	t.set_color("button_checked_color", &"CheckButton", P.on_bg_accent())
	t.set_color("button_unchecked_color", &"CheckButton", P.on_bg_text())
	return t


## Da assegnare a un contenitore il cui testo sta sullo sfondo.
static func on_background() -> Theme:
	return load(ON_BG_PATH)


## Da assegnare a un pannello dentro un contenitore on_background(): torna il tema normale.
static func panel_theme() -> Theme:
	return load(PATH)


static func build() -> Theme:
	var base := ThemeDB.get_default_theme()
	var t := Theme.new()
	_buttons(t, base, &"Button")
	_buttons(t, base, &"OptionButton")
	_primary(t, base)
	_slanted(t, SLANTED_BUTTON, &"Button")
	_slanted(t, SLANTED_PRIMARY_BUTTON, PRIMARY_BUTTON)
	_checks(t, base)
	_labels(t)
	_panels(t, base)
	_inputs(t, base)
	_popups(t, base)
	_bars(t, base)
	return t


## Copia uno stile del tema predefinito cambiandone colori e bordo.
static func _style(base: Theme, name: String, type: StringName, bg: Color,
		border := Color(0, 0, 0, 0), width := 0) -> StyleBoxFlat:
	var sb: StyleBoxFlat = base.get_stylebox(name, type).duplicate()
	sb.bg_color = bg
	sb.draw_center = bg.a > 0.0
	sb.border_color = border
	sb.set_border_width_all(width)
	if sb.corner_radius_top_left == 3:   # gli angoli standard; barre e cursori restano tondi
		sb.set_corner_radius_all(RADIUS)
	return sb


## Contorno del controllo attivo da tastiera: crema, sopra lo stile normale.
static func _focus(base: Theme, type: StringName) -> StyleBoxFlat:
	var sb := _style(base, "focus", type, Color(0, 0, 0, 0), Color(P.CREAM, 0.85), 2)
	return sb


static func _line(base: Theme, name: String, type: StringName, color: Color) -> StyleBoxLine:
	var sb: StyleBoxLine = base.get_stylebox(name, type).duplicate()
	sb.color = color
	return sb


## Pulsanti normali: blu dell'elmo; acceso (interruttori) = bordo giallo.
static func _buttons(t: Theme, base: Theme, type: StringName) -> void:
	t.set_stylebox("normal", type, _style(base, "normal", type, P.RAISED, P.BORDER, 1))
	t.set_stylebox("hover", type, _style(base, "hover", type, P.RAISED_HOVER, P.BORDER_LIGHT, 1))
	t.set_stylebox("pressed", type, _style(base, "pressed", type, P.STEEL, P.YELLOW, 2))
	t.set_stylebox("hover_pressed", type, _style(base, "pressed", type, P.BORDER_LIGHT, P.YELLOW, 2))
	t.set_stylebox("disabled", type, _style(base, "disabled", type, Color(P.RAISED, 0.45), Color(P.BORDER, 0.35), 1))
	t.set_stylebox("focus", type, _focus(base, type))
	t.set_color("font_color", type, P.TEXT)
	t.set_color("font_hover_color", type, P.TEXT_ON_RED)
	t.set_color("font_pressed_color", type, P.TEXT_ON_RED)
	t.set_color("font_hover_pressed_color", type, P.TEXT_ON_RED)
	t.set_color("font_focus_color", type, P.TEXT)
	t.set_color("font_disabled_color", type, P.DISABLED)


## Pulsante principale: rosso del sole, bordo giallo sotto il mouse.
static func _primary(t: Theme, base: Theme) -> void:
	var type := PRIMARY_BUTTON
	t.set_type_variation(type, &"Button")
	t.set_stylebox("normal", type, _style(base, "normal", &"Button", P.ACTION))
	t.set_stylebox("hover", type, _style(base, "hover", &"Button", P.ACTION, P.YELLOW, 2))
	t.set_stylebox("pressed", type, _style(base, "pressed", &"Button", P.ACTION_DARK, P.YELLOW, 2))
	t.set_stylebox("hover_pressed", type, _style(base, "pressed", &"Button", P.ACTION_DARK, P.YELLOW, 2))
	t.set_stylebox("disabled", type, _style(base, "disabled", &"Button", Color(P.ACTION, 0.3)))
	t.set_stylebox("focus", type, _focus(base, &"Button"))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(c, type, P.TEXT_ON_RED)
	t.set_color("font_disabled_color", type, Color(P.TEXT_ON_RED, 0.45))


## Variante inclinata: gli stessi stili con i lati obliqui.
static func _slanted(t: Theme, type: StringName, from: StringName) -> void:
	t.set_type_variation(type, from)
	for state in BUTTON_STATES:
		var sb: StyleBoxFlat = t.get_stylebox(state, from).duplicate()
		sb.skew = Vector2(SLANT, 0)
		sb.set_corner_radius_all(2)
		t.set_stylebox(state, type, sb)


## Caselle di spunta e interruttori: senza sfondo come nel tema predefinito (nel tema del
## progetto erediterebbero gli stili di Button, che viene prima nella ricerca).
static func _checks(t: Theme, base: Theme) -> void:
	for type in [&"CheckBox", &"CheckButton"]:
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var source: String = state if base.has_stylebox(state, type) else "normal"
			t.set_stylebox(state, type, base.get_stylebox(source, type).duplicate())
		t.set_stylebox("focus", type, _focus(base, type))
		t.set_color("font_color", type, P.TEXT)
		t.set_color("font_hover_color", type, P.TEXT_ON_RED)
		t.set_color("font_pressed_color", type, P.TEXT)
		t.set_color("font_hover_pressed_color", type, P.TEXT_ON_RED)
		t.set_color("font_focus_color", type, P.TEXT)
		t.set_color("font_disabled_color", type, P.DISABLED)
	t.set_color("checkbox_checked_color", &"CheckBox", P.YELLOW)
	t.set_color("checkbox_unchecked_color", &"CheckBox", P.TEXT)
	t.set_color("button_checked_color", &"CheckButton", P.YELLOW)
	t.set_color("button_unchecked_color", &"CheckButton", P.TEXT)


static func _labels(t: Theme) -> void:
	t.set_color("font_color", &"Label", P.TEXT)
	t.set_type_variation(HEADER_LABEL, &"Label")
	t.set_color("font_color", HEADER_LABEL, P.ACCENT)
	t.set_type_variation(MUTED_LABEL, &"Label")
	t.set_color("font_color", MUTED_LABEL, P.MUTED)
	t.set_color("font_color", &"TooltipLabel", P.TEXT)


static func _panels(t: Theme, base: Theme) -> void:
	for type in [&"PanelContainer", &"Panel"]:
		t.set_stylebox("panel", type, _style(base, "panel", type, Color(P.PANEL, 0.97), P.BORDER, 1))
	t.set_stylebox("panel", &"PopupPanel", _style(base, "panel", &"PopupPanel", P.PANEL, P.BORDER, 1))
	t.set_stylebox("panel", &"AcceptDialog", _style(base, "panel", &"AcceptDialog", P.PANEL))
	# Finestre di dialogo: la barra del titolo fa parte del bordo
	t.set_stylebox("embedded_border", &"Window", _style(base, "embedded_border", &"Window", P.PANEL, P.YELLOW, 2))
	t.set_stylebox("embedded_unfocused_border", &"Window",
			_style(base, "embedded_unfocused_border", &"Window", P.PANEL, P.BORDER, 2))
	t.set_color("title_color", &"Window", P.ACCENT)
	t.set_stylebox("panel", &"TooltipPanel", _style(base, "panel", &"TooltipPanel", Color(P.INK, 0.96), P.YELLOW, 1))
	t.set_stylebox("separator", &"HSeparator", _line(base, "separator", &"HSeparator", P.BORDER))
	t.set_stylebox("separator", &"VSeparator", _line(base, "separator", &"VSeparator", P.BORDER))


static func _inputs(t: Theme, base: Theme) -> void:
	var type := &"LineEdit"
	t.set_stylebox("normal", type, _style(base, "normal", type, P.PANEL_DEEP, P.BORDER, 1))
	t.set_stylebox("focus", type, _style(base, "focus", type, Color(0, 0, 0, 0), P.YELLOW, 2))
	t.set_stylebox("read_only", type, _style(base, "read_only", type, Color(P.PANEL_DEEP, 0.5), Color(P.BORDER, 0.35), 1))
	t.set_color("font_color", type, P.TEXT)
	t.set_color("font_placeholder_color", type, Color(P.MUTED, 0.75))
	t.set_color("font_uneditable_color", type, P.MUTED)
	t.set_color("font_selected_color", type, P.TEXT_ON_RED)
	t.set_color("selection_color", type, Color(P.RED, 0.55))
	t.set_color("caret_color", type, P.YELLOW)


## Menu a tendina (OptionButton): voce sotto il mouse in rosso.
static func _popups(t: Theme, base: Theme) -> void:
	var type := &"PopupMenu"
	t.set_stylebox("panel", type, _style(base, "panel", type, P.PANEL_DEEP, P.BORDER, 1))
	t.set_stylebox("hover", type, _style(base, "hover", type, P.ACTION))
	t.set_stylebox("separator", type, _line(base, "separator", type, P.BORDER))
	t.set_color("font_color", type, P.TEXT)
	t.set_color("font_hover_color", type, P.TEXT_ON_RED)
	t.set_color("font_disabled_color", type, P.DISABLED)
	t.set_color("font_accelerator_color", type, P.MUTED)
	t.set_color("font_separator_color", type, P.MUTED)


static func _bars(t: Theme, base: Theme) -> void:
	var type := &"ProgressBar"
	t.set_stylebox("background", type, _style(base, "background", type, P.PANEL_DEEP, P.BORDER, 1))
	t.set_stylebox("fill", type, _style(base, "fill", type, P.YELLOW))
	t.set_color("font_color", type, P.TEXT)
	t.set_color("font_outline_color", type, P.INK)
	t.set_constant("outline_size", type, 4)
	for bar in [&"VScrollBar", &"HScrollBar"]:
		t.set_stylebox("scroll", bar, _style(base, "scroll", bar, Color(P.PANEL_DEEP, 0.8)))
		t.set_stylebox("grabber", bar, _style(base, "grabber", bar, P.STEEL))
		t.set_stylebox("grabber_highlight", bar, _style(base, "grabber_highlight", bar, P.BORDER_LIGHT))
		t.set_stylebox("grabber_pressed", bar, _style(base, "grabber_pressed", bar, P.YELLOW))
