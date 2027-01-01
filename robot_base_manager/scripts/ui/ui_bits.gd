class_name UiBits
extends RefCounted
## Pezzi dell'interfaccia usati in più pannelli: disegni in pixel art dentro una cornice, ritratti
## del personale, figure delle stanze e del Robot, indicatori con una barra.

## Grandezza della finestra sulle stanze da costruire (pixel d'arte)
const ROOM_VIEW := Vector2(132, 42)


## Un disegno in pixel art, netto a ogni scala; size in punti (per intero: un pixel = un punto).
static func art(texture: Texture2D, size := Vector2.ZERO) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.custom_minimum_size = size if size != Vector2.ZERO else (texture.get_size() if texture != null else Vector2.ZERO)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	rect.material = PixelArt.sharp_material()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


static func region(path: String, area: Rect2) -> AtlasTexture:
	var sheet := PixelArt.texture(path)
	if sheet == null:
		return null
	var atlas := AtlasTexture.new()
	atlas.atlas = sheet
	atlas.region = area
	return atlas


## Una cornice scura intorno a un disegno.
static func framed(content: Control, border := UiPalette.BORDER) -> PanelContainer:
	var frame := PanelContainer.new()
	var style := PixelStyle.plate(UiPalette.INK, border, Vector2(4, 4))
	style.notch = 1
	frame.add_theme_stylebox_override("panel", style)
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	frame.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	frame.add_child(content)
	return frame


## Il ritratto di una persona con la divisa del suo ruolo; spento se è sotto shock o ferita.
static func portrait(staff: StaffData, side := 80.0) -> PanelContainer:
	var face := art(StaffVisuals.portrait(staff), Vector2(side, side))
	if staff.catatonic_cycles > 0 or staff.is_injured():
		face.modulate = Color(0.55, 0.6, 0.75)
	var frame := framed(face)
	frame.mouse_filter = Control.MOUSE_FILTER_PASS
	frame.tooltip_text = "%s — %s" % [staff.name, StaffRules.ROLE_NAMES[staff.role]]
	return frame


## Il volto di chi ha questo nome, intero o di battesimo (null se non c'è nel personale).
static func face_of(staff_name: String) -> Texture2D:
	for s in GameState.staff:
		if staff_name in [s.name, s.short_name()]:
			return StaffVisuals.portrait(s)
	return null


## Un ritratto piccolo col nome sotto.
static func named_portrait(staff: StaffData, side := 48.0) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	var frame := portrait(staff, side)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(frame)
	var label := Label.new()
	label.text = staff.short_name()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 13)
	box.add_child(label)
	return box


## Toglie subito i figli di un contenitore (i nuovi non si sommano ai vecchi nella stessa disposizione).
static func clear(box: Container) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


## Uno sguardo dentro una stanza di questo tipo: il primo fotogramma del suo disegno.
static func room_view(type: int, size := ROOM_VIEW) -> Control:
	var back := ColorRect.new()
	back.color = UiPalette.INK
	back.custom_minimum_size = size
	back.clip_contents = true
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var info := PixelArt.room_info(type)
	if info.is_empty():
		return back
	var full := Vector2(RoomData.width_of(type), RoomData.height_of(type)) * SectionArt.CELL
	var shown := Vector2(minf(full.x, size.x), minf(full.y - 10.0, size.y))
	var row := clampi(GameState.energy_type, 0, int(info["varianti"]) - 1) if type == RoomData.RoomType.GENERATORE else 0
	# L'Hangar è alto: si vedono la testa e il petto del Robot
	var top := 24.0 if full.y > SectionArt.CELL.y else 10.0
	var area := Rect2(Vector2(roundf((full.x - shown.x) / 2.0), row * full.y + top), shown)
	back.add_child(_centered(art(region(info["image"], area)), size))
	if info.has("robot"):
		area = Rect2(Vector2(GameState.robot_archetype * full.x + roundf((full.x - shown.x) / 2.0), top), shown)
		back.add_child(_centered(art(region(info["robot"], area)), size))
	if info.has("machine"):                 # finita, come sarà
		var m: Dictionary = info["machine"]
		area = Rect2(Vector2(m["built"] - 1, GameState.energy_type) * PixelArt.vec(m["size"]) + Vector2(roundf((float(m["size"][0]) - shown.x) / 2.0), top - float(m["at"][1])), shown)
		back.add_child(_centered(art(region(m["image"], area)), size))
	return back


static func _centered(picture: TextureRect, size: Vector2) -> TextureRect:
	picture.position = ((size - picture.custom_minimum_size) / 2.0).round()
	picture.size = picture.custom_minimum_size
	return picture


## Il Robot nell'Hangar, dalla cintura in su.
static func robot_view(archetype: int, size := Vector2(112, 92)) -> Control:
	var back := ColorRect.new()
	back.color = UiPalette.INK
	back.custom_minimum_size = size
	back.clip_contents = true
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var info := PixelArt.room_info(RoomData.RoomType.HANGAR)
	if not info.has("robot"):
		return back
	back.add_child(_centered(art(region(info["image"], Rect2(Vector2(0, 14), size))), size))
	back.add_child(_centered(art(region(info["robot"], Rect2(Vector2(archetype * 112.0, 14), size))), size))
	return back


## Un indicatore: «❤ Salute 100» e sotto una barra sottile. good: il valore alto è un bene.
static func gauge(text: String, value: float, maximum: float, good := true) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 1)
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 14)
	box.add_child(label)
	var bar := ProgressBar.new()
	bar.max_value = maximum
	bar.value = value
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 12)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ratio := value / maxf(maximum, 1.0)
	var well := ratio if good else 1.0 - ratio
	bar.add_theme_stylebox_override("fill", RobosawaTheme.bar_fill(
		UiPalette.GOOD if well >= 0.6 else (UiPalette.WARNING if well >= 0.3 else UiPalette.DANGER)))
	box.add_child(bar)
	return box


## Il testo con le righe lunghe spezzate tra una parola e l'altra; gli a capo che c'erano restano.
static func wrapped(text: String, width := 66) -> String:
	var lines := PackedStringArray()
	for row in text.split("\n"):
		var line := ""
		for word in row.split(" "):
			if line != "" and line.length() + 1 + word.length() > width:
				lines.append(line)
				line = word
			else:
				line = word if line == "" else line + " " + word
		lines.append(line)
	return "\n".join(lines)


## La stessa frase con la maiuscola.
static func sentence(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)
