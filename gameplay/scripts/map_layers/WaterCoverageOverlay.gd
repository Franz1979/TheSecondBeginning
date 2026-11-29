class_name WaterCoverageOverlay
extends Node2D

# Layer della mappa "Copertura acqua" 💧 (2026-11-29, richiesta utente — come "Percorribilità"): dove si è coperti
# dall'acqua nella macrocella corrente, letto dagli stessi dati che usa la sete (ThirstService), senza calcoli propri:
#   - azzurro chiaro: la fascia senza calo (LiveMacroCell.water_band, entro ThirstService.WATER_BAND_RADIUS dall'acqua,
#     più quella delle tettoie con acqua, WaterJarService.shelter_band_rect);
#   - blu: le rive, dove si beve e ci si ricarica (LiveMacroCell.water_access: ruscello, fiume, bordo verso un lago);
#   - blu pieno: le tettoie delle giare con acqua (WaterJarService.find_drink_shelter: ci si va a bere); grigie se vuote o
#     fuori servizio.
# La fascia e le rive non cambiano in partita (build_water_access all'attivazione); le tettoie sì, quindi il loro stato si
# ricontrolla ogni CHECK_INTERVAL secondi e il disegno si rifà solo se è cambiato. La vista 3D legge gli stessi
# rettangoli (layer_rects / layer_signature, GameStateReader).

const BAND_COLOR := Color(0.45, 0.85, 1.0, 0.22)
const ACCESS_COLOR := Color(0.1, 0.45, 1.0, 0.5)
const SHELTER_COLOR := Color(0.1, 0.35, 1.0, 0.75)
const SHELTER_EMPTY_COLOR := Color(0.6, 0.6, 0.6, 0.55)
const CHECK_INTERVAL := 0.5

var _cell: LiveMacroCell = null
var _revision: int = 0
var _shelter_key: String = ""
var _check_timer: float = 0.0
var _rects: Array[Rect2i] = []
var _colors: PackedColorArray = PackedColorArray()


func show_cell(cell: LiveMacroCell) -> void:
	_cell = cell
	_shelter_key = _compute_shelter_key()
	_rebuild()


func get_cell() -> LiveMacroCell:
	return _cell


func _process(delta: float) -> void:
	_check_timer -= delta
	if _check_timer > 0.0 or _cell == null:
		return
	_check_timer = CHECK_INTERVAL
	var key := _compute_shelter_key()
	if key != _shelter_key:
		_shelter_key = key
		_rebuild()


# Impronta per la vista 3D: cambia solo quando si rifà il disegno.
func layer_signature() -> Array:
	return [&"water_coverage", _revision]


func layer_rects() -> Array[Rect2i]:
	return _rects


func layer_colors() -> PackedColorArray:
	return _colors


# Tettoie della cella con il loro stato (id:usabile), per accorgersi quando una si riempie, si svuota o si rompe.
func _compute_shelter_key() -> String:
	var world: World = GameSettings.active_world
	if world == null or _cell == null:
		return ""
	var key := ""
	for building in _shelters(world):
		key += "%d:%d," % [building.id, 1 if _is_usable(building) else 0]
	return key


func _shelters(world: World) -> Array[Building]:
	var result: Array[Building] = []
	for building in world.buildings:
		if building.macro_x == _cell.macro_x and building.macro_y == _cell.macro_y \
				and WaterJarService.is_shelter(building) and not building.is_demolished:
			result.append(building)
	return result


func _is_usable(shelter: Building) -> bool:
	return WaterJarService.is_drinkable_shelter(shelter)


func _rebuild() -> void:
	_revision += 1
	_rects.clear()
	_colors = PackedColorArray()
	if _cell != null:
		var world: World = GameSettings.active_world
		var shelters: Array[Building] = []
		if world != null:
			shelters = _shelters(world)
		# Fascia delle tettoie con acqua (WaterJarService.shelter_band_rect, la stessa che usa la sete): colorata come quella
		# delle rive, dove non c'è già.
		var shelter_bands: Array[Rect2i] = []
		for shelter in shelters:
			if _is_usable(shelter):
				shelter_bands.append(WaterJarService.shelter_band_rect(shelter))
		# Fascia e rive per riga, le microcelle consecutive dello stesso tipo unite in un rettangolo (come la Percorribilità).
		for y in range(World.HEIGHT):
			var run_start := -1
			var run_color := Color.TRANSPARENT
			for x in range(World.WIDTH + 1):
				var color := Color.TRANSPARENT
				if x < World.WIDTH:
					var micro := Vector2i(x, y)
					if _cell.water_access.has(micro):
						color = ACCESS_COLOR
					elif _cell.water_band.has(micro) or _in_any(shelter_bands, micro):
						color = BAND_COLOR
				if color == run_color:
					continue
				if run_start != -1:
					_rects.append(Rect2i(run_start, y, x - run_start, 1))
					_colors.append(run_color)
				run_start = x if color.a > 0.0 else -1
				run_color = color
		for shelter in shelters:
			var color := SHELTER_COLOR if _is_usable(shelter) else SHELTER_EMPTY_COLOR
			for lot in BuildingFootprint.cells_of(shelter):
				if lot.x >= 0 and lot.y >= 0 and lot.x < World.WIDTH and lot.y < World.HEIGHT:
					_rects.append(Rect2i(lot, Vector2i.ONE))
					_colors.append(color)
	queue_redraw()


static func _in_any(rects: Array[Rect2i], micro: Vector2i) -> bool:
	for rect in rects:
		if rect.has_point(micro):
			return true
	return false


func _draw() -> void:
	var cell_size := float(MicroCellRenderer.CELL_SIZE)
	for i in range(_rects.size()):
		var rect := _rects[i]
		draw_rect(Rect2(Vector2(rect.position) * cell_size, Vector2(rect.size) * cell_size), _colors[i])
