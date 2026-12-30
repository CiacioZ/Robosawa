# ship_card.gd - La scheda di una navicella nella console della Sortita (2026-12-26)
# La sua sagoma, il Pilota, gli HP; premerla alza o abbassa lo scudo.
class_name ShipCard
extends Button

const SHIELD_EDGE := Color("#8fe3ff")

var _ship: TextureRect
var _name: Label
var _bar: ProgressBar
var _state: Label
var _shield: TextureRect
var _fill: StyleBoxFlat


static func create(index: int, pilot: StaffData) -> ShipCard:
	var card := ShipCard.new()
	card._build(index, pilot)
	return card


func _build(index: int, pilot: StaffData) -> void:
	toggle_mode = true
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(112, 84)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tooltip_text = "%s: premi per alzare o abbassare il suo scudo.\nCon lo scudo subisce molto meno, ma la riserva cala finché resta alzato." % pilot.short_name()
	add_theme_stylebox_override("pressed", CombatLook.plate(Color("#12384e"), SHIELD_EDGE, 8, 2, 8))
	add_theme_stylebox_override("hover_pressed", CombatLook.plate(Color("#17465f"), SHIELD_EDGE, 8, 2, 8))
	# Il volto del Pilota e la sua navicella
	var face := _picture(StaffVisuals.portrait(pilot), Rect2(7, 7, 42, 42))
	face.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_ship = _picture(CombatLook.ship(index), Rect2(48, 2, 52, 46))
	_shield = _picture(CombatLook.icon("scudo"), Rect2(-30, 5, 24, 24))
	_shield.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_shield.position = Vector2(size.x - 30, 5)
	_name = _label(15, CombatLook.TEXT_BOLD)
	_name.text = pilot.short_name()
	_name.clip_text = true
	_name.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_name.offset_left = 8
	_name.offset_right = -8
	_name.offset_top = -34
	_name.offset_bottom = -14
	_state = _label(13, CombatLook.TEXT)
	_state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_state.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_state.offset_left = 8
	_state.offset_right = -8
	_state.offset_top = -50
	_state.offset_bottom = -32
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill = StyleBoxFlat.new()
	_fill.border_width_top = 2
	_bar.add_theme_stylebox_override("background", CombatLook.plate(Color("#0a121c"), Color("#0a121c"), 0, 0, 0))
	_bar.add_theme_stylebox_override("fill", _fill)
	_bar.custom_minimum_size = Vector2(0, 7)
	add_child(_bar)
	_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bar.offset_left = 8
	_bar.offset_right = -8
	_bar.offset_top = -13
	_bar.offset_bottom = -6


## Con poco posto la scheda si stringe e la navicella si sovrappone un po' al volto.
func tighten(on: bool) -> void:
	custom_minimum_size.x = maxf(custom_minimum_size.x, 112.0) if not on else 84.0
	_ship.position.x = 40.0 if on else 48.0
	_ship.size.x = 42.0 if on else 52.0
	_name.add_theme_font_size_override("font_size", 13 if on else 15)


func _picture(texture: Texture2D, rect: Rect2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = texture
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.position = rect.position
	t.size = rect.size
	add_child(t)
	return t


func _label(font_size: int, font: Font) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_outline_color", Color("#0b0916"))
	l.add_theme_constant_override("outline_size", 4)
	add_child(l)
	return l


## Non è ancora arrivata: il suo pozzo di lancio era rovinato.
func show_late(seconds: float) -> void:
	disabled = true
	_ship.modulate = Color(0.3, 0.3, 0.36)
	_shield.visible = false
	_state.text = "tra %d s" % ceili(seconds)
	_state.add_theme_color_override("font_color", Color("#ffcf5a"))


## Aggiorna la scheda. shown_hp sono gli HP già visti sullo schermo (il colpo è arrivato).
func refresh(nav: Dictionary, shown_hp: int) -> void:
	var down := shown_hp <= 0
	var ratio := clampf(float(shown_hp) / maxf(nav["max_hp"], 1.0), 0.0, 1.0)
	_bar.value = ratio * 100.0
	var color := Color("#7fe36a") if ratio > 0.5 else (Color("#ecaa11") if ratio > 0.25 else Color("#ff5a3c"))
	_fill.bg_color = color
	_fill.border_color = color.lightened(0.45)
	_ship.modulate = Color(0.3, 0.3, 0.36) if down else Color.WHITE
	_shield.modulate = Color.WHITE if nav.get("shield", false) else Color(1, 1, 1, 0.25)
	_shield.visible = not down
	set_pressed_no_signal(nav.get("shield", false))
	disabled = down
	var text := "%d/%d" % [shown_hp, nav["max_hp"]]
	var tint := Color("#c8d6e0")
	if down:
		text = "abbattuta"
		tint = Color("#ff7a5a")
	else:
		match nav.get("breakdown", TraumaManager.Breakdown.NONE):
			TraumaManager.Breakdown.BERSERK:
				text = "Berserk"
				tint = Color("#ff7a5a")
			TraumaManager.Breakdown.CATATONIA:
				text = "Catatonia"
				tint = Color("#b8c4e0")
	_state.text = text
	_state.add_theme_color_override("font_color", tint)
