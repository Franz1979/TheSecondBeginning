extends Control

# Icona dell'edificio "hay_meadow" (Prato da foraggio, 2026-12-02): lo stesso disegno della mappa (FieldShape.draw_type),
# scalato al proprio rettangolo (5 microcelle per lato). Registrata in IconRegistry.BUILDING_ICON_NODES.


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	FieldShape.draw_type(self, FieldShape.MEADOW_TYPE, size * 0.5, GameTypes.Direction.SOUTH, false,
		minf(size.x, size.y) / (FieldShape.CELL * 5.0))
