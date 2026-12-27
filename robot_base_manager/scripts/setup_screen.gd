# setup_screen.gd - Schermata creazione partita
extends Control

@onready var name_input := $Scroll/Center/Columns/VBox/NameInput
@onready var energy_option := $Scroll/Center/Columns/VBox/EnergyOption
@onready var base_option := $Scroll/Center/Columns/VBox/BaseOption
@onready var archetype_option := $Scroll/Center/Columns/VBox/ArchetypeOption
@onready var energy_description := $Scroll/Center/Columns/VBox/EnergyDescription
@onready var base_description := $Scroll/Center/Columns/VBox/BaseDescription
@onready var archetype_description := $Scroll/Center/Columns/VBox/ArchetypeDescription
@onready var pilots_row := $Scroll/Center/Columns/VBox/PilotsRow
@onready var pilots_option := $Scroll/Center/Columns/VBox/PilotsRow/PilotsOption
@onready var tutorial_check := $Scroll/Center/Columns/VBox/TutorialCheck
@onready var start_button := $Scroll/Center/Columns/VBox/StartButton
@onready var message_label := $Scroll/Center/Columns/VBox/MessageLabel
## Com'è la base con le scelte di adesso
var preview: BasePreview
var _preview_frame: PanelContainer

## Spazio che l'anteprima lascia libero: colonna delle scelte, distanza, cornice, bordi e barra
const PREVIEW_MARGINS := 100.0

func _ready() -> void:
	Audio.music("titolo")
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
	preview = BasePreview.new()
	_preview_frame = UiBits.framed(preview, UiPalette.YELLOW)
	_preview_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	$Scroll/Center/Columns.add_child(_preview_frame)
	resized.connect(_fit_preview)
	_fit_preview()
	_update_descriptions()
	start_button.pressed.connect(_on_start)
	# Ritorno al menu principale, nell'angolo in alto a sinistra
	var back := Button.new()
	back.name = "BackButton"
	back.text = "← Menu principale"
	back.pressed.connect(_back_to_menu)
	add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 12)


## Con l'interfaccia ingrandita o la finestra stretta l'anteprima cede il posto alle scelte.
func _fit_preview() -> void:
	var choices: Control = $Scroll/Center/Columns/VBox
	_preview_frame.visible = preview.fit_width(size.x - choices.get_combined_minimum_size().x - PREVIEW_MARGINS)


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
	preview.show_choices(energy, base_option.get_selected_id(), archetype)
