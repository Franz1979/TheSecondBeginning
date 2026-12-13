class_name ResourceLayerOverlay
extends Node2D

# Layer della mappa "Risorse" 🪨 (2026-12-10, richiesta utente — per vedere dov'è l'avena selvatica e simili): colora le
# microcelle della macrocella corrente che hanno una risorsa raccoglibile, un colore per risorsa, solo per le risorse
# spuntate nella legenda a sinistra (MapLayerLegend, voce "legend_toggles" di MapLayerRegistry). Pensato per la vista 3D,
# che legge layer_rects/layer_colors/layer_signature come per le trappole (GameStateReader.map_layer_rects_overlay); il
# disegno 2D è lo stesso, minimo.
# - Risorse: tutte quelle a capacità per lotto (LotCapacityService: erba, alberi, arbusti, sassi) più i frutti di alberi e
#   arbusti (TerrainScatteredResourceService.FRUIT_STOCK_SOURCES). Quelle ancora sconosciute (idea mancante) no.
# - Nebbia: solo le microcelle già viste (FogOfWarMemory).
# - Stagione: una microcella con la risorsa ma a zero adesso (fuori stagione o già raccolta) resta colorata, più spenta.
# - Spunte: per la sessione (shown_resources, statica), all'inizio tutte spente.
# - Colore: fisso per risorsa (posizione nell'elenco di tutte le risorse, tonalità sparse), uguale in ogni macrocella.

const FULL_ALPHA := 0.85
const EMPTY_ALPHA := 0.3
# Ogni quanto ricontrollare se i dati sono cambiati (stagione, raccolti, nebbia): secondi reali.
const CHECK_SECONDS := 0.5

# Risorse spuntate nella legenda (nome -> true), per tutta la sessione.
static var shown_resources: Dictionary = {}
# Cambia a ogni spunta: l'overlay si rifà.
static var toggles_revision: int = 0
# Overlay acceso adesso (la legenda ne legge le risorse presenti); null se nessuno.
static var active: ResourceLayerOverlay = null

var _cell: LiveMacroCell = null
var _rects: Array[Rect2i] = []
var _colors: PackedColorArray = PackedColorArray()
var _signature: Array = []
# Risorse presenti nella macrocella (nome, in ordine di nome visualizzato), lette dalla legenda.
var present: Array[String] = []
# Cambia quando cambia `present`: la legenda si rifà.
var present_revision: int = 0
var _check_left := 0.0


static func set_shown(resource_name: String, shown: bool) -> void:
	if shown:
		shown_resources[resource_name] = true
	else:
		shown_resources.erase(resource_name)
	toggles_revision += 1


func show_cell(cell: LiveMacroCell) -> void:
	_cell = cell
	active = self
	_signature = []
	_rebuild()


func get_cell() -> LiveMacroCell:
	return _cell


func _exit_tree() -> void:
	if active == self:
		active = null


func _process(delta: float) -> void:
	_check_left -= delta
	if _check_left > 0.0:
		return
	_check_left = CHECK_SECONDS
	if _data_signature() != _signature:
		_rebuild()


func layer_signature() -> Array:
	return _signature


func layer_rects() -> Array[Rect2i]:
	return _rects


func layer_colors() -> PackedColorArray:
	return _colors


# Colore fisso di una risorsa: tonalità sparse col rapporto aureo sulla posizione nell'elenco di tutte le risorse.
static func color_of(resource_name: String) -> Color:
	var index := _all_resource_names().find(resource_name)
	if index < 0:
		return Color(0.9, 0.9, 0.9)
	return Color.from_hsv(fmod(0.08 + float(index) * 0.618034, 1.0), 0.8, 1.0)


static var _all_names_cache: Array[String] = []


static func _all_resource_names() -> Array[String]:
	if _all_names_cache.is_empty():
		var names: Array[String] = LotCapacityService.get_all_lot_capacity_resource_names()
		for fruit_name in TerrainScatteredResourceService.FRUIT_STOCK_SOURCES.keys():
			if not names.has(String(fruit_name)):
				names.append(String(fruit_name))
		names.sort()
		_all_names_cache = names
	return _all_names_cache


# Rapporto disponibile/capacità per lotto (0 = la risorsa c'è ma adesso è a zero) di una risorsa nella macrocella.
static func _ratios_by_lot(macro_state: MacroCellState, resource_name: String) -> Dictionary:
	if TerrainScatteredResourceService.FRUIT_STOCK_SOURCES.has(resource_name):
		return TerrainScatteredResourceService.get_fruit_stock_visual_ratios_by_lot(resource_name, macro_state)
	return LotCapacityService.get_visual_ratios_by_lot(macro_state, resource_name)


# Impronta leggera: spunte, stagione, raccolti, numero di lotti per risorsa, microcelle viste.
func _data_signature() -> Array:
	if _cell == null or _cell.macro_state == null:
		return [&"resources"]
	var state := _cell.macro_state
	var season := -1
	if GameSettings.active_game_data != null:
		season = SeasonCalculator.get_season_for_day(GameSettings.active_game_data.current_day)
	var sizes: Array = []
	for resource_name in _all_resource_names():
		sizes.append((state.lot_capacity_cache.get(resource_name, {}) as Dictionary).size())
	# Microcelle viste: quante ne ricorda la nebbia (cresce esplorando).
	var seen := _cell.fog_of_war_memory.last_seen_by_position.size() if _cell.fog_of_war_memory != null else 0
	return [&"resources", _cell.macro_x, _cell.macro_y, toggles_revision, season, sizes.hash(), state.lot_registry.hash(),
		state.berry_harvested_by_lot.hash(), seen]


func _rebuild() -> void:
	_rects.clear()
	_colors = PackedColorArray()
	_signature = _data_signature()
	var new_present: Array[String] = []
	if _cell != null and _cell.macro_state != null:
		var state := _cell.macro_state
		var memory := _cell.fog_of_war_memory
		for resource_name in _all_resource_names():
			if TerrainScatteredResourceService.is_resource_locked(resource_name):
				continue
			var ratios := _ratios_by_lot(state, resource_name)
			var seen_lots: Array[Vector2i] = []
			for key in ratios.keys():
				var lot := Vector2i(key.x, key.y)
				if memory == null or memory.has_ever_been_seen(lot):
					seen_lots.append(lot)
			if seen_lots.is_empty():
				continue
			new_present.append(resource_name)
			if not shown_resources.has(resource_name):
				continue
			var color := color_of(resource_name)
			for lot in seen_lots:
				var ratio := float(ratios.get(lot, 0.0))
				_rects.append(Rect2i(lot, Vector2i.ONE))
				_colors.append(Color(color, FULL_ALPHA if ratio > 0.0 else EMPTY_ALPHA))
	new_present.sort_custom(func(a: String, b: String) -> bool:
		return IconRegistry.get_resource_display_name(a) < IconRegistry.get_resource_display_name(b))
	if new_present != present:
		present = new_present
		present_revision += 1
	queue_redraw()


func _draw() -> void:
	var cell_size := float(MicroCellRenderer.CELL_SIZE)
	for i in range(_rects.size()):
		var rect := _rects[i]
		draw_rect(Rect2(Vector2(rect.position) * cell_size, Vector2(rect.size) * cell_size), _colors[i])
