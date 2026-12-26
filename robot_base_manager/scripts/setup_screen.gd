# setup_screen.gd - Schermata creazione partita
extends Control

@onready var name_input := $Scroll/Center/VBox/NameInput
@onready var energy_option := $Scroll/Center/VBox/EnergyOption
@onready var base_option := $Scroll/Center/VBox/BaseOption
@onready var archetype_option := $Scroll/Center/VBox/ArchetypeOption
@onready var energy_description := $Scroll/Center/VBox/EnergyDescription
@onready var base_description := $Scroll/Center/VBox/BaseDescription
@onready var archetype_description := $Scroll/Center/VBox/ArchetypeDescription
@onready var pilots_row := $Scroll/Center/VBox/PilotsRow
@onready var pilots_option := $Scroll/Center/VBox/PilotsRow/PilotsOption
@onready var tutorial_check := $Scroll/Center/VBox/TutorialCheck
@onready var start_button := $Scroll/Center/VBox/StartButton
@onready var message_label := $Scroll/Center/VBox/MessageLabel

func _ready() -> void:
	$Scroll.theme = RobosawaTheme.on_background()   # il testo sta direttamente sullo sfondo
	for e in GameData.EnergyType.values():
		energy_option.add_item(GameData.ENERGY_NAMES[e], e)
	for b in GameData.BaseType.values():
		base_option.add_item(GameData.BASE_NAMES[b], b)
	for a in GameData.RobotArchetype.values():
		archetype_option.add_item(GameData.ARCHETYPE_NAMES[a], a)
	for n in range(GameData.SQUADRA_PILOTS_MIN, GameData.SQUADRA_PILOTS_MAX + 1):
		pilots_option.add_item("%d Piloti" % n, n)
	energy_option.item_selected.connect(func(_i): _update_descriptions())
	base_option.item_selected.connect(func(_i): _update_descriptions())
	archetype_option.item_selected.connect(func(_i): _update_descriptions())
	_update_descriptions()
	start_button.pressed.connect(_on_start)
	# Ritorno al menu principale, nell'angolo in alto a sinistra
	var back := Button.new()
	back.name = "BackButton"
	back.text = "← Menu principale"
	back.pressed.connect(_back_to_menu)
	add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 12)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_back_to_menu()
		get_viewport().set_input_as_handled()


func _back_to_menu() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func _on_start() -> void:
	if name_input.text.is_empty():
		message_label.text = "Inserisci il nome del Professore"
		return
	start_game()
	# Ogni partita nuova ha il suo salvataggio automatico
	GameState.save_slot = SaveManager.new_slot_path()
	get_tree().change_scene_to_file("res://scenes/base_view.tscn")


## Crea la partita con le scelte della schermata (senza cambiare scena).
func start_game() -> void:
	GameState.start_new_game(
		name_input.text,
		energy_option.get_selected_id() as GameData.EnergyType,
		base_option.get_selected_id() as GameData.BaseType,
		archetype_option.get_selected_id() as GameData.RobotArchetype,
		tutorial_check.button_pressed,
		pilots_option.get_selected_id()
	)
	# Nuova partita+: le tecnologie della partita precedente restano sbloccate
	for tech_id in GameState.ng_plus_techs:
		ResearchManager.apply_unlock(tech_id)
	GameState.ng_plus_techs = []
	GameState.story["intro_pending"] = true


## Mostra gli effetti delle scelte correnti e il colore della Tesi.
## La scelta dei piloti compare solo per la Squadra Combinata.
func _update_descriptions() -> void:
	var energy := energy_option.get_selected_id() as GameData.EnergyType
	energy_description.text = GameData.ENERGY_DESCRIPTIONS[energy]
	energy_description.add_theme_color_override("font_color", UiPalette.readable_on_bg(GameData.ENERGY_COLORS[energy]))
	base_description.text = GameData.BASE_DESCRIPTIONS[base_option.get_selected_id()]
	var archetype := archetype_option.get_selected_id() as GameData.RobotArchetype
	archetype_description.text = GameData.ARCHETYPE_DESCRIPTIONS[archetype]
	pilots_row.visible = archetype == GameData.RobotArchetype.SQUADRA_COMBINATA
