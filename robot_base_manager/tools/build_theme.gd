extends SceneTree
## Rigenera il tema del progetto (assets/theme/robosawa_theme.tres) dai colori di UiPalette.
## Da rilanciare dopo ogni modifica a scripts/ui/robosawa_theme.gd o ui_palette.gd:
##   godot --headless --path . -s tools/build_theme.gd

const ThemeBuilder := preload("res://scripts/ui/robosawa_theme.gd")


func _init() -> void:
	var err := ResourceSaver.save(ThemeBuilder.build(), ThemeBuilder.PATH)
	print("Tema salvato in %s: %s" % [ThemeBuilder.PATH, error_string(err)])
	var err_bg := ResourceSaver.save(ThemeBuilder.build_on_background(), ThemeBuilder.ON_BG_PATH)
	print("Tema salvato in %s: %s" % [ThemeBuilder.ON_BG_PATH, error_string(err_bg)])
	quit(0 if err == OK and err_bg == OK else 1)
