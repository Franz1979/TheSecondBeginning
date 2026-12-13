class_name PaintedRockIcon
extends Control

# Icona della Roccia dipinta (2026-12-13, richiesta utente — Pitture rupestri): masso grigio con i segni d'ocra
# (PaintedRockShape.draw_icon), scalato al proprio rettangolo. Registrata in IconRegistry.BUILDING_ICON_NODES.


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	# Il disegno occupa circa una microcella (10 unità): lo si scala al lato minore del rettangolo.
	PaintedRockShape.draw_icon(self, size * 0.5, minf(size.x, size.y) / 10.0)
