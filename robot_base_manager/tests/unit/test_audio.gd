# test_audio.gd - Musica, effetti e voci (Audio, SoundDirector, VolumeControls)
extends GutTest

const TEST_SETTINGS := "user://test_audio.cfg"
var _old_path: String
var _view: Control


func before_each():
	_old_path = UiSettings.settings_path
	UiSettings.settings_path = TEST_SETTINGS
	Audio.in_headless = true
	Audio.history.clear()
	Audio._last.clear()


func after_each():
	Audio.music("")
	Audio.ambience("")
	Audio.in_headless = false
	Audio.history.clear()
	DirAccess.remove_absolute(TEST_SETTINGS)
	UiSettings.settings_path = _old_path
	Audio.load_settings()
	if is_instance_valid(_view):
		_view.free()


func _open_base() -> void:
	GameState.start_new_game("Test", GameData.EnergyType.NUCLEARE, GameData.BaseType.GEOFRONT,
		GameData.RobotArchetype.SQUADRA_COMBINATA, false)
	_view = load("res://scenes/base_view.tscn").instantiate()
	add_child(_view)


func _director() -> SoundDirector:
	return _view.get_node("SoundDirector")


func _sources(dir: String, out: Array[String]) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(FileAccess.get_file_as_string(dir.path_join(f)))
	for d in DirAccess.get_directories_at(dir):
		_sources(dir.path_join(d), out)


func test_every_sound_named_in_the_code_exists():
	var sources: Array[String] = []
	_sources("res://scripts", sources)
	_sources("res://scenes", sources)
	var call := RegEx.create_from_string("Audio\\.play(?:\\.bind)?\\(([^\\n]*)")
	var literal := RegEx.create_from_string("\"([a-z_]+(?:_%d)?)\"")
	var found := 0
	for source in sources:
		for m in call.search_all(source):
			for name in literal.search_all(m.get_string(1)):
				var sound := name.get_string(1).trim_suffix("_%d")
				if sound in ["compiuta", "fallita", "undefended", "mission", "shield"]:
					continue        # parole di una condizione, non nomi di suoni
				assert_false(Audio.variants(sound).is_empty(), "The sound «%s» has its file" % sound)
				found += 1
	assert_gt(found, 40, "The scan really found the sounds")


func test_everybody_has_a_voice_of_their_own():
	for timbre: String in Audio.TIMBRES:
		for mood: String in Audio.MOODS:
			assert_eq(Audio.variants("voce_%s_%s" % [timbre, mood]).size(), 3, "%s %s" % [timbre, mood])
	var a := StaffData.new()
	a.name = "Hayato"
	var b := StaffData.new()
	b.name = "Sayaka"
	assert_ne(Audio.voice_of(a), Audio.voice_of(b), "A burly man and a woman sound different")
	assert_eq(Audio.voice_pitch(a), Audio.voice_pitch(a), "Always the same voice")
	Audio.say(a, "urlo")
	assert_has(Audio.history, Audio.voice_of(a) + "_urlo")
	Audio.say(null, "urlo")     # nessuno da far parlare: niente errori


func test_music_files_exist_and_the_layer_fits():
	for track in ["titolo", "base_calma", "base_officina", "base_ombre", "allarme", "sortita", "aggancio", "boss", "boss_furia",
			"boss_finale", "storia", "vittoria", "sconfitta", "finale"]:
		assert_true(ResourceLoader.exists(Audio.MUSIC_DIR + track + ".ogg"), track)
	for track: String in Audio.LAYERS:
		var under: AudioStream = load(Audio.MUSIC_DIR + track + ".ogg")
		var over: AudioStream = load(Audio.MUSIC_DIR + Audio.LAYERS[track] + ".ogg")
		assert_almost_eq(over.get_length(), under.get_length(), 0.001, "The second layer stays in time")
	for place: String in SoundDirector.AMBIENCES.values():
		assert_true(ResourceLoader.exists(Audio.SOUND_DIR + "ambiente_" + place + ".ogg"), place)


func test_volumes_are_remembered():
	Audio.set_volume("musica", 0.25)
	Audio.set_muted(true)
	Audio.volumes = Audio.DEFAULTS.duplicate()
	Audio.muted = false
	Audio.load_settings()
	assert_almost_eq(Audio.volumes["musica"], 0.25, 0.001)
	assert_true(Audio.muted)
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index("Musica")))
	Audio.set_muted(false)
	assert_false(AudioServer.is_bus_mute(AudioServer.get_bus_index("Musica")))
	Audio.set_volume("musica", 0.0)
	assert_true(AudioServer.is_bus_mute(AudioServer.get_bus_index("Musica")), "Zero means silence")


func test_volume_controls_follow_the_settings():
	var controls: VolumeControls = autofree(VolumeControls.new())
	add_child(controls)
	controls._sliders["effetti"].value = 0.4
	assert_almost_eq(Audio.volumes["effetti"], 0.4, 0.001, "Moving the slider changes the volume")
	Audio.set_volume("voci", 0.15)
	assert_almost_eq(controls._sliders["voci"].value, 0.15, 0.001, "And the other way round")
	assert_eq(controls._values["voci"].text, "15%")


func test_repeated_sounds_do_not_pile_up():
	for i in 10:
		Audio.play("laser")
	assert_eq(Audio.history.count("laser"), 1)


func test_every_button_clicks():
	var button: Button = autofree(Button.new())
	add_child(button)
	button.pressed.emit()
	assert_eq(Audio.history, ["tocco"] as Array[String])


func test_the_music_follows_the_game():
	_open_base()
	assert_has(SoundDirector.BASE_TRACKS[0], Audio.current_music(), "Calm base")
	assert_has(Audio.history, "ambiente:geofront")
	WorldManager.start_attack([GameState.home_region])
	_director().direct()
	assert_eq(Audio.current_music(), "allarme")
	assert_has(Audio.history, "sirena")
	Audio._last.clear()
	_director().direct()
	assert_eq(Audio.history.count("sirena"), 1, "The siren sounds once per attack")
	_view.show_story("Titolo", "Testo")
	_director().direct()
	assert_eq(Audio.current_music(), "storia")
	_view.story_overlay.visible = false
	get_tree().paused = false
	GameState.attack = {}
	_director().direct()
	assert_has(SoundDirector.BASE_TRACKS[0], Audio.current_music(), "Back to the calm")


func test_the_last_act_sounds_darker():
	_open_base()
	GameState.story["act"] = 3
	_director().direct()
	assert_has(SoundDirector.BASE_TRACKS[2], Audio.current_music())


func test_the_last_seconds_are_counted():
	_open_base()
	WorldManager.start_attack([GameState.home_region])
	_director().direct()
	_director()._count_down(1.0)
	assert_does_not_have(Audio.history, "conto", "Plenty of time left")
	GameState.attack["countdown"] = 2
	_director()._count_down(1.0)
	assert_has(Audio.history, "conto")


func test_refusals_buzz_and_success_does_not():
	_open_base()
	Audio.history.clear()
	_view._on_upgrade_room()
	assert_has(Audio.history, "errore")
	Audio.history.clear()
	Audio._last.clear()
	_view._show_error("Reclutato: Koji")
	assert_does_not_have(Audio.history, "errore")


func test_the_report_plays_the_fanfare():
	var host: Control = autofree(Control.new())
	add_child(host)
	var report := FightReport.create(host)
	report.show_report(true, "Prova", [], 0.05)
	assert_does_not_have(Audio.history, "musica:vittoria", "The last blow first")
	report._process(0.1)
	assert_has(Audio.history, "musica:vittoria")
	report.show_report(false, "Prova", [], 0.05)
	report._process(0.1)
	assert_has(Audio.history, "musica:sconfitta")


func test_silent_without_a_screen():
	Audio.in_headless = false
	Audio.play("laser")
	Audio.music("boss")
	assert_eq(Audio.history.size(), 0, "Tests and simulator stay silent")
