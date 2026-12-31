# place_view.gd - Una città attaccata, col suo paesaggio e il mostro che c'è arrivato (2026-12-31)
# Si vede quando le città sono due e bisogna scegliere (CityChoicePanel). Senza un Radar del mostro si
# vede solo la sagoma: chi la riconosce sa già che cosa lo aspetta.
class_name PlaceView
extends PixelStage

const HIGH := 200.0                # altezza in pixel d'arte
const FEET := 30.0
const WAIST := 74.0                # un Colosso non ci sta: si vede dalla vita in su, piegato sulla città

var kind := ""                     # il mostro (combat.boss.lottatori in art.json)
var veiled := false                # solo la sagoma
var land: Landscape
var _back: Node2D
var _glow: Node2D
var _beast: Node2D
var _front: Node2D
var _light: Node2D


func _init() -> void:
	super()
	land = Landscape.new(self)
	_back = _layer(func(): land.draw_back(_back))
	_glow = _layer(func(): land.draw_lights(_glow))
	_beast = _layer(_draw_beast)
	_front = _layer(_draw_front)
	_light = _layer(func(): land.draw_front_lights(_light))


## Che cosa far vedere: la regione, il nemico che c'è e se il Radar l'ha riconosciuto.
func show_place(region: String, encounter: Dictionary, known: bool) -> void:
	land.go(WorldManager.landscape(region))
	kind = EnemyManager.species(encounter, region)[0]
	veiled = not known
	var coat := FightPlan.fights_fought() % EnemyData.COATS
	var coats: Array = BossStage.info(kind).get("tinte", [])
	dress(_beast, coats[coat - 1] if coat > 0 and coat <= coats.size() else {})
	_beast.modulate = Color(0.05, 0.04, 0.12) if veiled else land.tint()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or size.y < 10.0:
		return
	_clock += delta
	_fit(HIGH, Landscape.SIZE.x)
	for node in [_back, _glow, _beast, _front, _light]:
		node.queue_redraw()
	queue_redraw()


## Dove poggia i piedi: più in basso se la figura è bassa, se no la testa resta fuori.
func _feet() -> Vector2:
	return Vector2(roundf(view.size.x * 0.52), view.size.y - (FEET if view.size.y >= 190 else 12.0) + (WAIST if _giant() else 0.0))


func _giant() -> bool:
	return BossStage.info(kind).get("anims", {}).has("idle_1")


func _draw_beast() -> void:
	var info := BossStage.info(kind)
	var tex := PixelArt.texture(info.get("image", ""))
	var idle: Dictionary = info.get("anims", {}).get("idle_1" if _giant() else "idle", {})
	if tex == null or idle.is_empty():
		return
	var cell := PixelArt.vec(info["size"])
	var cols := int(info["cols"])
	var frame := int(idle["start"]) + int(_clock * float(idle["fps"])) % int(idle["count"])
	var wide := float(BossStage.measure(kind, "ombra", 52))
	for i in 6:
		var w := maxf(wide, 30.0) * (1.0 - absf(i - 2.0) / 7.0)
		_beast.draw_rect(Rect2(roundf(_feet().x - w), _feet().y - 3 + i, roundf(w * 2.0), 1), land.shadow())
	_beast.draw_texture_rect_region(tex, Rect2((_feet() - PixelArt.vec(info["anchor"])).round(), cell),
		Rect2(Vector2(frame % cols, frame / cols) * cell, cell))


func _draw_front() -> void:
	var wide := 0.0 if _giant() else float(BossStage.measure(kind, "ombra", 52))
	if land.water().a > 0.0 and wide > 0.0:
		land.draw_ripples(_front, _feet(), wide)
		land.draw_foam(_front, _feet(), wide * 0.8)
	land.draw_front(_front)
