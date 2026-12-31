# combat_look.gd - L'aspetto della console dei combattimenti (2026-12-26, nuova grafica)
# Caratteri, pannelli e pulsanti con gli angoli tagliati come una plancia, icone in pixel art
# al posto delle emoji. Lo usano la Sortita e lo scontro col Boss.
class_name CombatLook
extends RefCounted

const DISPLAY := preload("res://assets/fonts/robosawa_titoli.tres")
const SLIM_BUTTON := &"SlimButton"      # più basso: quando le parti da colpire sono cinque
const TEXT := preload("res://assets/fonts/robosawa_testo.tres")
const TEXT_BOLD := preload("res://assets/fonts/robosawa_forte.tres")
const PLATE := Color("#0e1826")
const PLATE_LIGHT := Color("#1b3148")
const EDGE := Color("#2f5673")
const ICON_SIZE := 48.0            # nell'immagine: 24 pixel d'arte raddoppiati

static var _theme: Theme


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = TEXT_BOLD
	t.default_font_size = 17
	t.set_font("font", RobosawaTheme.HEADER_LABEL, DISPLAY)
	t.set_font_size("font_size", RobosawaTheme.HEADER_LABEL, 17)
	t.set_stylebox("panel", &"PanelContainer", plate(PLATE, EDGE, 14, 2, 14))
	var normal := plate(PLATE_LIGHT, EDGE, 8, 1, 8)
	var hover := plate(Color("#264863"), UiPalette.CREAM, 8, 1, 8)
	var pressed := plate(Color("#3b3320"), UiPalette.YELLOW, 8, 2, 8)
	var disabled := plate(Color("#121f2d"), Color("#1d3042"), 8, 1, 8)
	for style in [["normal", normal], ["hover", hover], ["pressed", pressed], ["hover_pressed", pressed], ["disabled", disabled]]:
		t.set_stylebox(style[0], &"Button", style[1])
		var slim: StyleBoxFlat = style[1].duplicate()
		slim.content_margin_top = 2.0
		slim.content_margin_bottom = 2.0
		t.set_stylebox(style[0], SLIM_BUTTON, slim)
	t.set_type_variation(SLIM_BUTTON, &"Button")
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		t.set_stylebox(state, &"CheckBox", StyleBoxEmpty.new())
	t.set_stylebox("normal", RobosawaTheme.PRIMARY_BUTTON, plate(UiPalette.RED, Color("#ff7a4a"), 10, 2, 10))
	t.set_stylebox("hover", RobosawaTheme.PRIMARY_BUTTON, plate(Color("#ee4322"), UiPalette.YELLOW, 10, 2, 10))
	t.set_stylebox("pressed", RobosawaTheme.PRIMARY_BUTTON, plate(UiPalette.ACTION_DARK, UiPalette.YELLOW, 10, 2, 10))
	t.set_font("font", RobosawaTheme.PRIMARY_BUTTON, DISPLAY)
	_theme = t
	return t


## Piastra con gli angoli tagliati.
static func plate(color: Color, border: Color, cut: int, width: int, margin: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(cut)
	s.corner_detail = 1
	s.set_content_margin_all(margin)
	return s


## Barra degli HP: piastra scura inclinata e riempimento pieno.
static func bar(node: ProgressBar, color: Color, lean: float) -> void:
	var back := plate(Color("#0a121c"), Color("#3a5a74"), 0, 2, 0)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.border_color = color.lightened(0.45)
	fill.border_width_top = 4
	fill.set_expand_margin_all(-2)
	for s: StyleBoxFlat in [back, fill]:
		s.skew = Vector2(lean, 0)
	node.add_theme_stylebox_override("background", back)
	node.add_theme_stylebox_override("fill", fill)
	node.custom_minimum_size.y = 18


## Barra sottile (ricarica, riserva degli scudi).
static func thin_bar(node: ProgressBar, color: Color) -> void:
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.border_color = color.lightened(0.45)
	fill.border_width_top = 2
	node.add_theme_stylebox_override("background", plate(Color("#0a121c"), Color("#0a121c"), 0, 0, 0))
	node.add_theme_stylebox_override("fill", fill)


## Icona di una mossa, di una difesa o di un colpo del Boss (null se non c'è).
static func icon(id: String) -> Texture2D:
	var key: String = { "scudo_energetico": "difesa_totale", "manovra_evasiva": "difesa_totale",
		"attacca": "affondo", "difendi": "scudo", "copri": "difesa_totale" }.get(id, id)
	var i := CombatArt.info("boss", "icone")
	var at := (i.get("names", []) as Array).find(key)
	var sheet := PixelArt.texture(i.get("image", "")) if at >= 0 else null
	if sheet == null:
		return null
	var a := AtlasTexture.new()
	a.atlas = sheet
	a.region = Rect2(at * ICON_SIZE, 0, ICON_SIZE, ICON_SIZE)
	return a


## La navicella terrestre del posto index, come immagine per la console.
static func ship(index: int) -> Texture2D:
	var i := CombatArt.info("sortie", "navicelle")
	var sheet := PixelArt.texture(i.get("image", "")) if not i.is_empty() else null
	if sheet == null:
		return null
	var cell := PixelArt.vec(i["size"])
	var a := AtlasTexture.new()
	a.atlas = sheet
	a.region = Rect2(Vector2(0, index % 5) * cell, cell)
	return a
