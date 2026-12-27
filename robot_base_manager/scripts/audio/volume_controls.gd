class_name VolumeControls
extends VBoxContainer
## I cursori dei volumi (musica, effetti, voci) e il pulsante che toglie l'audio: nelle Opzioni
## del menu principale e nel pulsante 🔊 della barra in alto.

const TRY := { "effetti": "conferma", "voci": "voce_ragazzo_pronto" }

var _sliders := {}
var _values := {}
var _mute: CheckBox


func _init() -> void:
	name = "VolumeControls"
	add_theme_constant_override("separation", 6)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 8)
	add_child(grid)
	for group: String in Audio.BUSES:
		var label := Label.new()
		label.text = Audio.NAMES[group]
		grid.add_child(label)
		var slider := HSlider.new()
		slider.name = group.capitalize()
		slider.max_value = 1.0
		slider.step = 0.05
		slider.custom_minimum_size = Vector2(200, 24)
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.value_changed.connect(func(v: float): Audio.set_volume(group, v))
		slider.drag_ended.connect(func(_changed): _sample(group))
		grid.add_child(slider)
		_sliders[group] = slider
		var value := Label.new()
		value.custom_minimum_size = Vector2(48, 0)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(value)
		_values[group] = value
	_mute = CheckBox.new()
	_mute.name = "Mute"
	_mute.text = "Senza audio (tasto M)"
	_mute.toggled.connect(func(on: bool): Audio.set_muted(on))
	add_child(_mute)
	Audio.volumes_changed.connect(_refresh)
	_refresh()


## Lasciando il cursore si sente un esempio del nuovo volume.
func _sample(group: String) -> void:
	if TRY.has(group):
		Audio.play(TRY[group], 0.0, 1.0, 0.0, Audio.BUSES[group])


func _refresh() -> void:
	for group: String in _sliders:
		_sliders[group].set_value_no_signal(Audio.volumes[group])
		_values[group].text = "%d%%" % roundi(Audio.volumes[group] * 100)
	_mute.set_pressed_no_signal(Audio.muted)
