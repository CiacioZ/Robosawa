# bonus_gauge.gd - Quanto l'Aggancio cambia una statistica contro il Boss (2026-12-27)
# Una barra che parte dal centro: verde a destra se il Robot ci guadagna, rossa a sinistra se
# ci perde. Durante il minigioco mostra che cosa si otterrebbe adesso.
class_name BonusGauge
extends Control

const GOOD := Color("#7fe36a")
const BAD := Color("#ff5a3c")

var stat := ""
var value := 0.0                   # da -DOCKING_SPAN a +DOCKING_SPAN
var sure := false                  # vero quando il risultato è definitivo
var _shown := 0.0


static func create(stat_name: String) -> BonusGauge:
	var gauge := BonusGauge.new()
	gauge.stat = stat_name
	gauge.custom_minimum_size = Vector2(148, 46)
	gauge.mouse_filter = Control.MOUSE_FILTER_PASS
	gauge.tooltip_text = "%s del Robot contro il Boss: da −%d%% a +%d%% secondo com'è andato l'Aggancio" % [
		stat_name, roundi(CombatManager.DOCKING_SPAN * 100), roundi(CombatManager.DOCKING_SPAN * 100)]
	return gauge


func _process(delta: float) -> void:
	_shown = move_toward(_shown, value, delta * 0.6)
	queue_redraw()


func text() -> String:
	var percent := roundi(value * 100.0)
	return "%s%d%%" % ["+" if percent > 0 else ("−" if percent < 0 else "±"), absi(percent)]


func _draw() -> void:
	var fade := 1.0 if sure else 0.72
	var color := GOOD if value > 0.005 else (BAD if value < -0.005 else Color("#c8d6e0"))
	draw_string(CombatLook.DISPLAY, Vector2(0, 16), stat.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(UiPalette.YELLOW, fade))
	draw_string(CombatLook.DISPLAY, Vector2(0, 17), text(), HORIZONTAL_ALIGNMENT_RIGHT, size.x, 18, Color(color, fade))
	var bar := Rect2(0, 26, size.x, 10)
	draw_rect(bar, Color("#0a121c"))
	var middle := size.x / 2.0
	var length := _shown / CombatManager.DOCKING_SPAN * middle
	if absf(length) > 0.5:
		var fill := Rect2(minf(middle, middle + length), bar.position.y, absf(length), bar.size.y)
		draw_rect(fill, Color(color, fade))
		draw_rect(Rect2(fill.position, Vector2(fill.size.x, 3)), Color(color.lightened(0.45), fade))
	for i in 7:
		draw_rect(Rect2(size.x * i / 6.0 - 0.5, bar.end.y + 2, 1, 4), Color("#5a86a4"))
	draw_rect(Rect2(middle - 1, bar.position.y - 3, 2, bar.size.y + 6), Color("#fff2dc"))
