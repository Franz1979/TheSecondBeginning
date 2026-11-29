class_name TrapLayerOverlay
extends Node2D

# Layer della mappa "Trappole" 🪤 (2026-11-29, richiesta utente — come "Percorribilità"): accende le trappole della
# macrocella corrente, che a vista normale sono piccole (una microcella). Ogni trappola: la sua microcella piena e un
# alone di 3x3 microcelle attorno, nel colore dello stato — gialla montata e vuota, verde con prede dentro, grigia rotta.
# Figlio del container della cella (MapLayerRegistry), si ridisegna da sé quando cambiano le trappole
# (GameData.placed_traps_revision). La vista 3D legge gli stessi rettangoli (layer_rects / layer_signature, GameStateReader).

const EMPTY_COLOR := Color(1.0, 0.85, 0.1)
const CAUGHT_COLOR := Color(0.2, 0.95, 0.3)
const BROKEN_COLOR := Color(0.65, 0.65, 0.65)
const CORE_ALPHA := 0.85
const HALO_ALPHA := 0.3
const HALO_RADIUS := 1

var _cell: LiveMacroCell = null
var _drawn_revision: int = -1
var _rects: Array[Rect2i] = []
var _colors: PackedColorArray = PackedColorArray()


func show_cell(cell: LiveMacroCell) -> void:
	_cell = cell
	_drawn_revision = -1
	_rebuild()


func get_cell() -> LiveMacroCell:
	return _cell


func _process(_delta: float) -> void:
	var game_data: GameData = GameSettings.active_game_data
	if game_data != null and game_data.placed_traps_revision != _drawn_revision:
		_rebuild()


# Impronta per la vista 3D: cambia solo quando cambiano le trappole.
func layer_signature() -> Array:
	return [&"traps", _drawn_revision]


func layer_rects() -> Array[Rect2i]:
	return _rects


func layer_colors() -> PackedColorArray:
	return _colors


func _rebuild() -> void:
	_rects.clear()
	_colors = PackedColorArray()
	var game_data: GameData = GameSettings.active_game_data
	if _cell == null or game_data == null:
		queue_redraw()
		return
	_drawn_revision = game_data.placed_traps_revision
	var macro := Vector2i(_cell.macro_x, _cell.macro_y)
	# Prima gli aloni di tutte, poi le microcelle piene: un alone non copre mai la trappola accanto.
	var cores: Array = []
	for trap in TrapService.traps_in_macro_cell(game_data, macro):
		cores.append([trap.lot, CAUGHT_COLOR if trap.get_caught() > 0 else EMPTY_COLOR])
	for broken in TrapService.broken_in_macro_cell(game_data, macro):
		cores.append([Vector2i(int(broken.get("lot_x", 0)), int(broken.get("lot_y", 0))), BROKEN_COLOR])
	var bounds := Rect2i(0, 0, World.WIDTH, World.HEIGHT)
	for core in cores:
		var halo := Rect2i(core[0] - Vector2i.ONE * HALO_RADIUS, Vector2i.ONE * (HALO_RADIUS * 2 + 1)).intersection(bounds)
		_add(halo, core[1], HALO_ALPHA)
	for core in cores:
		_add(Rect2i(core[0], Vector2i.ONE), core[1], CORE_ALPHA)
	queue_redraw()


func _add(rect: Rect2i, color: Color, alpha: float) -> void:
	if rect.size.x <= 0 or rect.size.y <= 0:
		return
	_rects.append(rect)
	_colors.append(Color(color, alpha))


func _draw() -> void:
	var cell_size := float(MicroCellRenderer.CELL_SIZE)
	for i in range(_rects.size()):
		var rect := _rects[i]
		draw_rect(Rect2(Vector2(rect.position) * cell_size, Vector2(rect.size) * cell_size), _colors[i])
