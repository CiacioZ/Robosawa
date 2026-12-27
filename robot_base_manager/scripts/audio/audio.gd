# audio.gd - Musica, effetti e voci (GDD §7)
# Autoload "Audio". I file stanno in assets/audio (li fanno gli script di tools/audio):
#   Audio.play("laser")            un effetto; se ce ne sono più versioni (laser_1, laser_2…) una a caso
#   Audio.say(persona, "urlo")     la voce inventata di una persona, sempre la stessa per lei
#   Audio.music("boss")            passa a un brano sfumando; "" = silenzio
#   Audio.rotate_music([...])      brani uno dopo l'altro, con una pausa di solo ambiente
#   Audio.jingle("vittoria")       un brano che si suona una volta sola, sopra il silenzio
#   Audio.ambience("fortezza")     il rumore di fondo del posto
# Senza schermo (test, simulatore) tace: con in_headless segna in `history` che cosa suonerebbe.
extends Node

signal volumes_changed

const MUSIC_DIR := "res://assets/audio/musica/"
const SOUND_DIR := "res://assets/audio/effetti/"
## Gruppi regolabili → canale di Godot
const BUSES := { "musica": "Musica", "effetti": "Effetti", "voci": "Voci" }
const NAMES := { "musica": "Musica", "effetti": "Effetti", "voci": "Voci" }
const DEFAULTS := { "musica": 0.7, "effetti": 0.85, "voci": 0.8 }
const VOICES := 20                  # effetti insieme, al massimo
const MIN_GAP := 0.05               # lo stesso effetto non si ripete prima di così (secondi)
const SILENT := -60.0
## Il brano che si suona SOPRA "boss" quando il Colpo Finale è pronto, a tempo con lui
const LAYERS := { "boss": "boss_furia" }
## Corporatura (StaffVisuals) → voce
const TIMBRES := ["ragazzo", "donna", "uomo"]
const MOODS := ["pronto", "urlo", "allarme", "triste"]

var volumes := DEFAULTS.duplicate()
var muted := false
## Accende il gestore senza schermo, per i test
var in_headless := false
var history: Array[String] = []

var _players: Array[AudioStreamPlayer] = []
var _decks: Array[AudioStreamPlayer] = []      # due giradischi: uno sfuma, l'altro entra
var _fades := [null, null]
var _deck := 0
var _ambience: AudioStreamPlayer
var _jingle: AudioStreamPlayer
var _track := ""
var _ambience_name := ""
var _variants := {}                             # nome → file che esistono
var _last := {}                                 # nome → ultimo istante
var _playlist: Array = []
var _next := 0
var _wait := 0.0                                # secondi al prossimo cambio di brano
var _layer: AudioStreamSynchronized
var _layer_db := SILENT
var _furious := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_make_buses()
	for i in VOICES:
		_players.append(_player("Effetti"))
	for i in 2:
		_decks.append(_player("Musica"))
	_ambience = _player("Effetti")
	_jingle = _player("Musica")
	load_settings()
	get_tree().node_added.connect(_on_node_added)


func _player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


## All'uscita niente resta a metà.
func _exit_tree() -> void:
	for p: AudioStreamPlayer in _players + _decks + ([_ambience, _jingle] as Array[AudioStreamPlayer]):
		p.stop()
		p.stream = null
	_layer = null


func enabled() -> bool:
	return DisplayServer.get_name() != "headless" or in_headless


# --- Volumi ---

func _make_buses() -> void:
	for bus: String in BUSES.values():
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	# Tante esplosioni insieme non devono gracchiare
	if AudioServer.get_bus_effect_count(0) == 0:
		AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())


## Volume di un gruppo, da 0 a 1.
func set_volume(group: String, value: float) -> void:
	volumes[group] = clampf(value, 0.0, 1.0)
	_apply_volumes()
	_save("volume_" + group, volumes[group])


func set_muted(on: bool) -> void:
	muted = on
	_apply_volumes()
	_save("muto", on)


func _apply_volumes() -> void:
	for group: String in BUSES:
		var i := AudioServer.get_bus_index(BUSES[group])
		# Il cursore a metà si sente circa la metà: quadrato, non lineare
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(volumes[group] * volumes[group], 0.0001)))
		AudioServer.set_bus_mute(i, muted or volumes[group] <= 0.0)
	volumes_changed.emit()


func load_settings() -> void:
	var config := ConfigFile.new()
	config.load(UiSettings.settings_path)
	for group: String in BUSES:
		volumes[group] = clampf(float(config.get_value("audio", "volume_" + group, DEFAULTS[group])), 0.0, 1.0)
	muted = bool(config.get_value("audio", "muto", false))
	_apply_volumes()


func _save(key: String, value: Variant) -> void:
	var config := ConfigFile.new()
	config.load(UiSettings.settings_path)
	config.set_value("audio", key, value)
	config.save(UiSettings.settings_path)


## M toglie e rimette l'audio (mai mentre si scrive in un campo di testo).
func _unhandled_key_input(event: InputEvent) -> void:
	if event.pressed and not event.echo and event.keycode == KEY_M and not event.is_command_or_control_pressed():
		set_muted(not muted)
		get_viewport().set_input_as_handled()


# --- Effetti ---

## I file di un effetto: "laser" → laser_1, laser_2, laser_3 (o uno solo, senza numero).
func variants(sound: String) -> Array:
	if not _variants.has(sound):
		var found := []
		if ResourceLoader.exists(SOUND_DIR + sound + ".ogg"):
			found.append(sound)
		var i := 1
		while ResourceLoader.exists("%s%s_%d.ogg" % [SOUND_DIR, sound, i]):
			found.append("%s_%d" % [sound, i])
			i += 1
		_variants[sound] = found
	return _variants[sound]


## Suona un effetto. db alza o abbassa, pitch lo fa più acuto o più grave, delay lo ritarda.
func play(sound: String, db := 0.0, pitch := 1.0, delay := 0.0, bus := "Effetti") -> void:
	if not enabled():
		return
	if delay > 0.0:
		get_tree().create_timer(delay).timeout.connect(play.bind(sound, db, pitch, 0.0, bus))
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last.get(sound, -1.0)) < MIN_GAP:
		return
	_last[sound] = now
	history.append(sound)
	var files := variants(sound)
	if files.is_empty():
		push_warning("Suono mancante: " + sound)
		return
	if DisplayServer.get_name() == "headless":
		return
	var player := _free_player()
	player.stream = load(SOUND_DIR + files[randi() % files.size()] + ".ogg")
	player.bus = bus
	player.volume_db = db
	player.pitch_scale = pitch * (randf_range(0.96, 1.04) if files.size() > 1 else 1.0)
	player.play()


## Un lettore libero; se sono tutti occupati, quello più avanti col suo suono.
func _free_player() -> AudioStreamPlayer:
	var oldest := _players[0]
	for p in _players:
		if not p.playing:
			return p
		if p.get_playback_position() > oldest.get_playback_position():
			oldest = p
	return oldest


## La voce di una persona (parole inventate, via radio): il timbro viene dalla corporatura,
## l'altezza dal nome, così ognuno ha la sua.
func say(staff: StaffData, mood: String, delay := 0.0) -> void:
	if staff == null:
		return
	play(voice_of(staff) + "_" + mood, 0.0, voice_pitch(staff), delay, "Voci")


static func voice_of(staff: StaffData) -> String:
	var builds: Array = PixelArt.sprite().get("builds", [])
	var face := StaffVisuals.face_index(staff)
	return "voce_" + TIMBRES[builds[face] if face < builds.size() else 0]


static func voice_pitch(staff: StaffData) -> float:
	return 0.92 + 0.16 * float(absi(staff.name.hash()) % 100) / 99.0


# --- Musica ---

## Il brano che si sta suonando ("" = nessuno).
func current_music() -> String:
	return _track


func music(track: String, fade := 1.2) -> void:
	_playlist = []
	_switch(track, fade)


## Brani della base: due giri ciascuno, poi mezzo minuto di solo ambiente.
func rotate_music(tracks: Array, fade := 2.5) -> void:
	if _playlist == tracks:
		return
	_playlist = tracks.duplicate()
	_next = randi() % maxi(tracks.size(), 1)
	_play_next(fade)


func _play_next(fade: float) -> void:
	var track: String = _playlist[_next % _playlist.size()]
	_next += 1
	_switch(track, fade)
	var stream: AudioStream = _decks[_deck].stream
	_wait = (stream.get_length() if stream != null else 60.0) * 2.0 - 3.0


func _switch(track: String, fade: float) -> void:
	if not enabled() or track == _track:
		return
	_track = track
	_furious = false
	_layer = null
	if track != "":
		history.append("musica:" + track)
		_hush_jingle()
	if DisplayServer.get_name() == "headless":
		return
	_fade(_deck, SILENT, fade)
	if track == "":
		return
	_deck = 1 - _deck
	var player := _decks[_deck]
	player.stream = _music_stream(track)
	player.volume_db = SILENT
	player.play()
	_fade(_deck, 0.0, minf(fade, 0.8))


func _music_stream(track: String) -> AudioStream:
	var stream := _loop(MUSIC_DIR + track + ".ogg")
	if not LAYERS.has(track):
		return stream
	_layer = AudioStreamSynchronized.new()
	_layer.stream_count = 2
	_layer.set_sync_stream(0, stream)
	_layer.set_sync_stream(1, _loop(MUSIC_DIR + LAYERS[track] + ".ogg"))
	_layer_db = SILENT
	_layer.set_sync_stream_volume(1, SILENT)
	return _layer


func _loop(path: String) -> AudioStream:
	var stream: AudioStreamOggVorbis = load(path)
	stream.loop = true
	return stream


func _fade(deck: int, db: float, seconds: float) -> void:
	if _fades[deck] != null:
		_fades[deck].kill()
	var player := _decks[deck]
	if not player.playing:
		return
	var tween := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_fades[deck] = tween
	# In scala lineare: in decibel la coda sparirebbe subito
	tween.tween_method(func(v: float): player.volume_db = linear_to_db(maxf(v, 0.0001)),
		db_to_linear(player.volume_db), db_to_linear(db) if db > SILENT else 0.0, maxf(seconds, 0.01))
	if db <= SILENT:
		tween.tween_callback(player.stop)


## Il momento decisivo: entra (o esce) il secondo strato del brano, a tempo.
func set_fury(on: bool) -> void:
	if on != _furious:
		_furious = on
		history.append("furia" if on else "calma")


## Un brano breve suonato una volta (vittoria, sconfitta, titoli di coda).
func jingle(track: String) -> void:
	if not enabled():
		return
	music("", 0.3)
	history.append("musica:" + track)
	if DisplayServer.get_name() == "headless":
		return
	var stream: AudioStreamOggVorbis = load(MUSIC_DIR + track + ".ogg")
	stream.loop = false
	_jingle.stream = stream
	_jingle.volume_db = 0.0
	_jingle.play()


func _hush_jingle() -> void:
	if _jingle.playing:
		var tween := create_tween()
		tween.tween_property(_jingle, "volume_db", SILENT, 0.5)
		tween.tween_callback(_jingle.stop)


func jingle_playing() -> bool:
	return _jingle.playing


func ambience(place: String) -> void:
	if not enabled() or place == _ambience_name:
		return
	_ambience_name = place
	if place != "":
		history.append("ambiente:" + place)
	if DisplayServer.get_name() == "headless":
		return
	if place == "":
		_ambience.stop()
		return
	_ambience.stream = _loop(SOUND_DIR + "ambiente_" + place + ".ogg")
	_ambience.play()


func _process(delta: float) -> void:
	if _layer != null:
		var wanted := 0.0 if _furious else SILENT
		_layer_db = move_toward(_layer_db, wanted, delta * (90.0 if _furious else 30.0))
		_layer.set_sync_stream_volume(1, _layer_db)
	if _playlist.is_empty() or not enabled():
		return
	_wait -= delta
	if _wait > 0.0:
		return
	if _track != "":
		_switch("", 6.0)
		_wait = randf_range(24.0, 40.0)
	else:
		_play_next(4.0)


# --- Pulsanti: un suono per tutti, senza doverli collegare uno per uno ---

func _on_node_added(node: Node) -> void:
	if node is BaseButton and not node.has_meta("muto"):
		# un pulsante spostato da un contenitore all'altro rientra nell'albero: non si collega due volte
		var action := _on_button.bind(node)
		if not node.pressed.is_connected(action):
			node.pressed.connect(action)
	elif node is TabBar:
		node.tab_changed.connect(func(_tab): play("scatto"))


func _on_button(button: BaseButton) -> void:
	if button.has_meta("suono"):
		play(button.get_meta("suono"))
	elif button.has_meta("cassetto"):
		play("apri" if button.button_pressed else "chiudi")
	elif button.name in [&"CloseButton", &"BackButton"]:
		play("chiudi")
	elif button is CheckBox or button is CheckButton or button is OptionButton:
		play("scatto")
	elif button.theme_type_variation in [RobosawaTheme.PRIMARY_BUTTON, RobosawaTheme.SLANTED_PRIMARY_BUTTON]:
		play("conferma")
	else:
		play("tocco")
