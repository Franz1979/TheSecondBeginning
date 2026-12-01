class_name TrapLayerOverlay
extends Node2D

# Layer della mappa "Trappole" 🪤 (2026-11-29, richiesta utente — come "Percorribilità"): accende le trappole della
# macrocella corrente, che a vista normale sono piccole (una microcella). Ogni trappola: la sua microcella piena (l'alone di
# 3x3 tolto il 2026-11-29, richiesta utente), nel colore del suo tipo (2026-12-01, richiesta utente: prima era il colore dello
# stato); una trappola rotta resta del colore del suo tipo ma spenta (BROKEN_ALPHA). Lo stato "con prede" non si vede più qui:
# lo mostrano il disegno della trappola (cesta chiusa, imbuto) e il pannello.
# Figlio del container della cella (MapLayerRegistry), si ridisegna da sé quando cambiano le trappole
# (GameData.placed_traps_revision). La vista 3D legge gli stessi rettangoli (layer_rects / layer_signature, GameStateReader).

const SNARE_COLOR := Color(1.0, 0.85, 0.1)          # lacciolo: giallo
const STAKE_PIT_COLOR := Color(0.95, 0.2, 0.15)     # fossa a pali: rosso
const BIRD_NET_COLOR := Color(0.35, 0.8, 1.0)       # rete per uccelli: azzurro
const FISH_TRAP_COLOR := Color(0.65, 0.3, 0.9)      # nassa: viola (il blu si confonderebbe con l'acqua)
const DROP_BASKET_COLOR := Color(1.0, 0.55, 0.1)    # cesta a caduta: arancione
const HUNTING_FUNNEL_COLOR := Color(1.0, 0.45, 0.75)  # imbuto di caccia: rosa
const OTHER_COLOR := Color(0.9, 0.9, 0.9)           # tipo sconosciuto
const QUARRY_COLORS := {
	"small_game": SNARE_COLOR,
	"big_game": STAKE_PIT_COLOR,
	"birds": BIRD_NET_COLOR,
	"fish": FISH_TRAP_COLOR,
	"live_small_game": DROP_BASKET_COLOR,
	"live_big_game": HUNTING_FUNNEL_COLOR,
}
# Solo per la legenda: un campione grigio accanto a "rotta (colore spento)".
const BROKEN_LEGEND_COLOR := Color(0.65, 0.65, 0.65)
const CORE_ALPHA := 0.85
const BROKEN_ALPHA := 0.3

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
	for trap in TrapService.traps_in_macro_cell(game_data, macro):
		_add(Rect2i(trap.lot, Vector2i.ONE), _type_color(trap.trap_name), CORE_ALPHA)
	for broken in TrapService.broken_in_macro_cell(game_data, macro):
		var lot := Vector2i(int(broken.get("lot_x", 0)), int(broken.get("lot_y", 0)))
		_add(Rect2i(lot, Vector2i.ONE), _type_color(String(broken.get("trap_name", ""))), BROKEN_ALPHA)
	queue_redraw()


static func _type_color(trap_name: String) -> Color:
	var rules := TrapService.get_rules(trap_name)
	if rules == null:
		return OTHER_COLOR
	return QUARRY_COLORS.get(rules.trap_quarry, OTHER_COLOR)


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
