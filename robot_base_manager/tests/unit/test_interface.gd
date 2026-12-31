# test_interface.gd - Icone al posto delle emoji, cornici in pixel art, ritratti nei pannelli
extends GutTest

const SOURCES := ["res://scenes", "res://scripts"]


func before_each():
	GameState.start_new_game("Test", GameData.EnergyType.FOTONICA, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)


## I file di testo del gioco (scene e script).
func _files(dir: String) -> Array:
	var found := []
	for sub in DirAccess.get_directories_at(dir):
		found.append_array(_files(dir + "/" + sub))
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gd") or file.ends_with(".tscn"):
			found.append(dir + "/" + file)
	return found


static func _is_emoji(code: int) -> bool:
	return code >= 0x1F000 or (code >= 0x2190 and code <= 0x21FF) or (code >= 0x2300 and code <= 0x27BF) \
		or (code >= 0x2B00 and code <= 0x2BFF)


func test_every_emoji_in_the_game_has_its_icon():
	var icons: Font = load(RobosawaTheme.ICON_FONT)
	var missing := {}
	var seen := {}
	for dir in SOURCES:
		for path in _files(dir):
			for line in FileAccess.get_file_as_string(path).split("\n"):
				if line.strip_edges().begins_with("#"):
					continue
				for i in line.length():
					var code := line.unicode_at(i)
					if _is_emoji(code):
						seen[code] = true
						if not icons.has_char(code):
							missing[String.chr(code)] = path
	assert_gt(seen.size(), 60, "The scan works")
	assert_eq(missing, {}, "Draw the missing icons in tools/art/scontro/icone.py")


func test_the_game_fonts_carry_the_icons():
	for name in RobosawaTheme.FONTS:
		var font := RobosawaTheme.font(name)
		assert_true(font.fallbacks.any(func(f): return f.resource_path == RobosawaTheme.ICON_FONT), name)
	var theme: Theme = load(RobosawaTheme.PATH)
	assert_eq(theme.default_font.resource_path, RobosawaTheme.font_path("testo"))
	# L'icona è larga circa quanto il testo è alto, e non allunga le righe
	var plain := theme.default_font.get_string_size("Energia", HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	var with_icon := theme.default_font.get_string_size("Energia⚡", HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
	assert_between(with_icon.x - plain.x, 14.0, 22.0)
	assert_almost_eq(with_icon.y, plain.y, 1.0)


## I suggerimenti si leggono ovunque, anche sui pulsanti che stanno sullo sfondo crema, dove
## il testo normale è scuro (segnalazione dell'utente del 2026-12-28).
func test_tooltips_are_readable_on_every_background():
	for theme in [null, RobosawaTheme.on_background(), RobosawaTheme.panel_theme(), CombatLook.theme()]:
		var box := Control.new()
		box.theme = theme
		add_child_autofree(box)
		var text := Label.new()
		text.theme_type_variation = &"TooltipLabel"
		box.add_child(text)
		var plate: PixelStyle = box.get_theme_stylebox("panel", &"TooltipPanel")
		assert_gt(text.get_theme_color("font_color").get_luminance(), 0.6, "Light text")
		assert_lt(plate.fill.get_luminance(), 0.2, "On a dark plate")


func test_long_tooltips_go_on_new_lines():
	var words := "Ripara il Robot danneggiato dopo gli scontri, consumando Leghe. "
	var tip := Label.new()
	tip.theme_type_variation = &"TooltipLabel"
	tip.text = "Officina\n" + words.repeat(5).strip_edges()
	add_child_autofree(tip)
	var lines := tip.text.split("\n")
	assert_gt(lines.size(), 4)
	assert_eq(lines[0], "Officina", "The breaks that were there stay")
	for line in lines:
		assert_lte(line.length(), 66)
	assert_eq(" ".join(lines), "Officina " + words.repeat(5).strip_edges(), "Not a word lost")
	assert_eq(UiBits.wrapped("Breve"), "Breve")


func test_pixel_frames_everywhere():
	var theme: Theme = load(RobosawaTheme.PATH)
	for type in [RobosawaTheme.WINDOW_PANEL, RobosawaTheme.DRAWER_PANEL, RobosawaTheme.STATUS_PANEL, &"PanelContainer", &"TooltipPanel"]:
		assert_true(theme.get_stylebox("panel", type) is PixelStyle, String(type))
	for state in ["normal", "hover", "pressed", "disabled"]:
		assert_true(theme.get_stylebox(state, &"Button") is PixelStyle, state)
	var style := PixelStyle.plate(Color.RED, Color.BLUE, Vector2(10, 6))
	assert_eq(style.get_minimum_size(), Vector2(20, 12))
	style.expand = Vector4(1, 2, 3, 4)
	assert_eq(style._get_draw_rect(Rect2(10, 10, 20, 20)), Rect2(9, 8, 24, 26))


func test_room_cards_show_the_rooms():
	for type in RoomData.RoomType.values():
		var view := UiBits.room_view(type)
		autofree(view)
		assert_gt(view.get_child_count(), 0, RoomData.RoomType.keys()[type])
		for picture in view.get_children():
			assert_not_null(picture.texture)
			assert_lte(picture.custom_minimum_size.x, UiBits.ROOM_VIEW.x)
	assert_eq(autofree(UiBits.room_view(RoomData.RoomType.HANGAR)).get_child_count(), 2, "The Robot stands in the Hangar")


func test_gauge_colors_warn_in_the_right_direction():
	var health: VBoxContainer = autofree(UiBits.gauge("Salute", 20, 100))
	var stress: VBoxContainer = autofree(UiBits.gauge("Stress", 20, 100, false))
	assert_eq((health.get_child(1).get_theme_stylebox("fill") as PixelStyle).fill, UiPalette.DANGER, "Low health is bad")
	assert_eq((stress.get_child(1).get_theme_stylebox("fill") as PixelStyle).fill, UiPalette.GOOD, "Low stress is good")


func test_new_game_preview_follows_the_choices():
	var screen: Control = load("res://scenes/setup_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.set_anchors_preset(Control.PRESET_TOP_LEFT)
	screen.size = Vector2(1280, 720)        # qualunque sia la scala scelta nelle Opzioni
	screen.energy_option.select(3)
	screen.base_option.select(1)
	screen.archetype_option.select(2)
	screen._update_descriptions()
	assert_eq([screen.preview.energy, screen.preview.biome, screen.preview.archetype], [3, 1, 2])
	await wait_process_frames(2)
	assert_eq(screen.preview.custom_minimum_size, BasePreview.VIEW * BasePreview.ZOOM)


func test_new_game_choices_are_never_cut():
	var screen: Control = load("res://scenes/setup_screen.tscn").instantiate()
	add_child_autofree(screen)
	screen.set_anchors_preset(Control.PRESET_TOP_LEFT)
	# Finestra di partenza a tutte le scale dell'interfaccia (1280 × 720 diviso la scala), poi più stretta
	for window: Vector2 in [Vector2(1600, 900), Vector2(1280, 720), Vector2(1164, 655), Vector2(1024, 576), Vector2(760, 576)]:
		screen.size = window
		await wait_process_frames(3)
		var inside: Rect2 = screen.get_global_rect()
		var choices: Rect2 = screen.name_input.get_global_rect()
		assert_gte(choices.position.x, inside.position.x, "Left edge visible at %s" % window)
		assert_lte(choices.end.x, inside.end.x, "Right edge visible at %s" % window)
		if screen.preview.is_visible_in_tree():
			assert_lte(screen.preview.get_global_rect().end.x, inside.end.x, "Preview inside the screen at %s" % window)
		var title: Control = screen.get_node("Scroll/Center/Columns/VBox/Title")
		assert_gte(title.get_global_rect().position.y, screen.get_node("BackButton").get_global_rect().end.y, "Title below the back button")
	assert_false(screen.preview.is_visible_in_tree(), "No room for the preview")
