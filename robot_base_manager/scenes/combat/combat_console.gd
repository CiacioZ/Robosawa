# combat_console.gd - Margini delle console dei combattimenti (2026-12-26)
class_name CombatConsole
extends RefCounted

const MARGIN := 12


## Stacca i comandi dal bordo del pannello.
static func pad(panel: PanelContainer, margin: int = MARGIN) -> void:
	var style := panel.get_theme_stylebox("panel").duplicate()
	style.set_content_margin_all(margin)
	panel.add_theme_stylebox_override("panel", style)
