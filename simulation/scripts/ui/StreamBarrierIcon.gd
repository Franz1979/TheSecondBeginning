class_name StreamBarrierIcon
extends Control

# Icona dello Sbarramento sul ruscello "stream_barrier" (2026-12-13): una striscia d'acqua verticale attraversata da un
# tratto dritto del disegno della mappa (StreamBarrierShape tramite LinearShapes), scalato al proprio rettangolo.
# Registrata in IconRegistry.BUILDING_ICON_NODES.

const WATER_COLOR := Color(0.33, 0.55, 0.78, 1.0)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var unit := minf(size.x, size.y) / 10.0
	var center := size * 0.5
	draw_rect(Rect2(Vector2(center.x - 2.5 * unit, 0.0), Vector2(5.0 * unit, size.y)), WATER_COLOR)
	LinearShapes.draw(self, "stream_barrier", center, LinearShapes.STRAIGHT_MASK, false, 1.0, unit)
