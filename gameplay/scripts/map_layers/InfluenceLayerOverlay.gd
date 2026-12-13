class_name InfluenceLayerOverlay
extends Node2D

# Overlay dei layer di influenza (2026-10-02, richiesta utente — voci cultural_influence/political_influence/
# religious_influence di MapLayerRegistry): un solo script, parametrizzato da `influence_type` (impostato dal registro,
# "overlay_params"). Stesso contratto show_cell/get_cell di WorkAreaOverlay: figlio del container della macrocella
# mostrata, coordinate locali. Un solo layer è attivo alla volta, quindi tipi diversi restano aree distinte, ognuna con
# il suo colore (InfluenceFootprintOverlay.COLORS).
#
# AREA UNICA (2026-10-04, richiesta utente — prima un cerchio per edificio, con la zona comune più scura e gli archi di
# contorno anche all'interno): i cerchi di tutti gli edifici con InfluenceService.get_effective_radius > 0 si disegnano
# come un'unica area.
#   - Riempimento: i cerchi si disegnano OPACHI dentro un CanvasGroup (_fill_group), che compone il risultato con una
#     sola trasparenza (self_modulate, InfluenceFootprintOverlay.FILL_ALPHA): colore e trasparenza uniformi anche dove
#     i raggi si sovrappongono, comprese eventuali "isole" vuote al centro di un anello di cerchi.
#   - Contorno: per ogni cerchio, solo i tratti che non cadono dentro un altro cerchio (punto medio del tratto fuori da
#     tutti gli altri): il bordo dell'unione, nessun arco all'interno. Stesso colore e spessore del cerchio singolo.
# Il cerchio del singolo edificio (bottone "Mostra influenza", InfluenceFootprintOverlay) non cambia.
#
# Edifici di TUTTE le macrocelle il cui cerchio tocca quella mostrata (non solo quelli della cella stessa): un cerchio
# che sconfina da una macrocella vicina si vede. get_effective_radius esclude già cantieri e edifici demoliti.
#
# Ricalcolo solo quando cambia GameData.buildings_revision (GameScene._refresh_building_slots_buildable: caricamento,
# piazzamento, completamento, demolizione) o la cella mostrata — in _process si confronta solo un intero.
#
# TERRITORIO (2026-12-12, richiesta utente — passo 2 del territorio): politica, cultura e religione non disegnano più i
# cerchi degli edifici (quelli restano sul pulsante del singolo edificio, InfluenceFootprintOverlay) ma il territorio del
# popolo, VillageTerritoryService.get_folk_territory: l'elastico di ogni villaggio e le strisce dei sentieri, come
# un'unica area (stesso CanvasGroup) col bordo esterno dell'unione (tratti di circa una microcella il cui punto medio
# non cade in un altro poligono). Il disagio resta a cerchi attorno alle case.
# Fascia "recente" (passo 4b): tutto il territorio col riempimento chiaro RECENT_FILL_ALPHA, sopra il territorio
# consolidato (VillageTerritoryService.get_folk_consolidated) in un secondo CanvasGroup, con un'alfa scelta perché
# sovrapposti diano esattamente FILL_ALPHA: la parte consolidata ha il colore di sempre, la fascia presa di recente è più chiara.

# Lunghezza massima (microcelle) dei tratti del bordo del territorio: il test "dentro un altro poligono" si fa per tratto.
const TERRITORY_OUTLINE_STEP: float = 1.0
# Alfa del riempimento della terra presa di recente (quella consolidata resta InfluenceFootprintOverlay.FILL_ALPHA).
const RECENT_FILL_ALPHA: float = 0.06

var influence_type: InfluenceService.InfluenceType = InfluenceService.InfluenceType.POLITICAL

var _cell: LiveMacroCell = null
var _drawn_revision: int = -1
# Territorio: chiave di VillageTerritoryService (edifici + allargamenti) dell'ultimo disegno.
var _drawn_territory_key: Array = []
# Cerchi correnti: [centro (px locali), raggio (px)]. Solo il disagio.
var _circles: Array = []
# Territorio: poligoni in px locali da riempire e polilinee del bordo esterno.
var _territory_polygons: Array[PackedVector2Array] = []
var _territory_outline: Array[PackedVector2Array] = []
var _territory_consolidated: Array[PackedVector2Array] = []
var _fill_group: CanvasGroup = null
var _consolidated_group: CanvasGroup = null
var _consolidated_drawer: Node2D = null
var _fill_drawer: Node2D = null
var _outline_drawer: Node2D = null


func _ready() -> void:
	_ensure_drawers()


func _ensure_drawers() -> void:
	if _fill_group != null:
		return
	_fill_group = CanvasGroup.new()
	_fill_group.self_modulate = Color(1.0, 1.0, 1.0, InfluenceFootprintOverlay.FILL_ALPHA)
	add_child(_fill_group)
	_fill_drawer = Node2D.new()
	_fill_drawer.draw.connect(_draw_fill)
	_fill_group.add_child(_fill_drawer)
	# Sopra il riempimento chiaro: a + b(1 - a) = FILL_ALPHA con b = RECENT_FILL_ALPHA.
	_consolidated_group = CanvasGroup.new()
	_consolidated_group.self_modulate = Color(1.0, 1.0, 1.0,
		(InfluenceFootprintOverlay.FILL_ALPHA - RECENT_FILL_ALPHA) / (1.0 - RECENT_FILL_ALPHA))
	add_child(_consolidated_group)
	_consolidated_drawer = Node2D.new()
	_consolidated_drawer.draw.connect(_draw_consolidated)
	_consolidated_group.add_child(_consolidated_drawer)
	_outline_drawer = Node2D.new()
	_outline_drawer.draw.connect(_draw_outline)
	add_child(_outline_drawer)


func show_cell(cell: LiveMacroCell) -> void:
	_cell = cell
	_drawn_revision = -1
	_drawn_territory_key = []
	_ensure_drawers()
	_refresh()


func get_cell() -> LiveMacroCell:
	return _cell


func _process(_delta: float) -> void:
	var game_data: GameData = GameSettings.active_game_data
	if _cell == null or game_data == null:
		return
	if _is_territory():
		if VillageTerritoryService.get_change_key(game_data) != _drawn_territory_key:
			_refresh()
	elif game_data.buildings_revision != _drawn_revision:
		_refresh()


func _refresh() -> void:
	var game_data: GameData = GameSettings.active_game_data
	var world: World = GameSettings.active_world
	_circles.clear()
	_territory_polygons.clear()
	_territory_outline.clear()
	_territory_consolidated.clear()
	if _cell != null and game_data != null and world != null and _is_territory():
		_drawn_territory_key = VillageTerritoryService.get_change_key(game_data)
		_build_territory(world, game_data)
	elif _cell != null and game_data != null and world != null:
		_drawn_revision = game_data.buildings_revision
		var origin := Vector2i(_cell.macro_x, _cell.macro_y)
		var cell_px := float(World.WIDTH * MicroCellRenderer.CELL_SIZE)
		var cell_rect := Rect2(Vector2.ZERO, Vector2(cell_px, cell_px))
		for building in world.buildings:
			var radius := InfluenceFootprintOverlay.radius_px(building, influence_type)
			if radius <= 0.0:
				continue
			var center := InfluenceFootprintOverlay.building_center_px(building, origin)
			# Solo i cerchi che toccano la macrocella mostrata: distanza dal centro al punto più vicino del rettangolo.
			var nearest := Vector2(clampf(center.x, cell_rect.position.x, cell_rect.end.x), clampf(center.y, cell_rect.position.y, cell_rect.end.y))
			if center.distance_to(nearest) > radius:
				continue
			_circles.append([center, radius])
	if _fill_drawer != null:
		_fill_group.self_modulate.a = RECENT_FILL_ALPHA if _is_territory() else InfluenceFootprintOverlay.FILL_ALPHA
		_fill_drawer.queue_redraw()
		_consolidated_drawer.queue_redraw()
		_outline_drawer.queue_redraw()


func _is_territory() -> bool:
	return influence_type != InfluenceService.InfluenceType.DISCOMFORT


# Poligoni del territorio del popolo che toccano la macrocella mostrata, convertiti in px locali per il disegno.
func _build_territory(world: World, game_data: GameData) -> void:
	var geometry := territory_geometry(influence_type, Vector2i(_cell.macro_x, _cell.macro_y), world, game_data)
	var px := float(MicroCellRenderer.CELL_SIZE)
	for polygon in geometry["polygons"]:
		_territory_polygons.append(_scaled(polygon, px))
	for polyline in geometry["outline"]:
		_territory_outline.append(_scaled(polyline, px))
	for polygon in geometry["consolidated"]:
		_territory_consolidated.append(_scaled(polygon, px))


static func _scaled(points: PackedVector2Array, factor: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	for point in points:
		result.append(point * factor)
	return result


# Geometria del territorio del popolo per la macrocella `macro`, in MICROCELLE LOCALI della macrocella (condivisa con la
# vista 3D, GameStateReader.influence): {"polygons": i poligoni che toccano la cella, "outline": le polilinee del bordo
# esterno dell'unione, "consolidated": i poligoni del territorio consolidato che toccano la cella}. Il test del bordo guarda TUTTI i poligoni (anche quelli delle celle vicine), così un tratto
# coperto da una striscia di là dal confine della cella non si disegna.
static func territory_geometry(type: InfluenceService.InfluenceType, macro: Vector2i, world: World, game_data: GameData) -> Dictionary:
	var polygons: Array[PackedVector2Array] = []
	var outline: Array[PackedVector2Array] = []
	var origin := Vector2(macro.x * World.WIDTH, macro.y * World.HEIGHT)
	var cell_rect := Rect2(origin, Vector2(World.WIDTH, World.HEIGHT))
	var all_polygons := VillageTerritoryService.get_folk_territory(type, world, game_data)
	var all_bounds: Array[Rect2] = []
	for polygon in all_polygons:
		all_bounds.append(_bounds(polygon))
	for i in range(all_polygons.size()):
		if not all_bounds[i].intersects(cell_rect, true):
			continue
		var polygon := all_polygons[i]
		var local := PackedVector2Array()
		for point in polygon:
			local.append(point - origin)
		polygons.append(local)
		# Bordo: tratti di al più TERRITORY_OUTLINE_STEP, tenuti se il punto medio è fuori da tutti gli altri poligoni.
		var run := PackedVector2Array()
		for k in range(polygon.size()):
			var a := polygon[k]
			var b := polygon[(k + 1) % polygon.size()]
			if a.is_equal_approx(b):
				continue
			var pieces := maxi(1, ceili(a.distance_to(b) / TERRITORY_OUTLINE_STEP))
			for p in range(pieces):
				var p0 := a.lerp(b, float(p) / pieces)
				var p1 := a.lerp(b, float(p + 1) / pieces)
				if _inside_other((p0 + p1) * 0.5, i, all_polygons, all_bounds):
					if run.size() >= 2:
						outline.append(run)
					run = PackedVector2Array()
					continue
				if run.is_empty():
					run.append(p0 - origin)
				run.append(p1 - origin)
		if run.size() >= 2:
			outline.append(run)
	var consolidated: Array[PackedVector2Array] = []
	for polygon in VillageTerritoryService.get_folk_consolidated(type, world, game_data):
		if not _bounds(polygon).intersects(cell_rect, true):
			continue
		var local := PackedVector2Array()
		for point in polygon:
			local.append(point - origin)
		consolidated.append(local)
	return {"polygons": polygons, "outline": outline, "consolidated": consolidated}


static func _bounds(polygon: PackedVector2Array) -> Rect2:
	var rect := Rect2(polygon[0], Vector2.ZERO)
	for point in polygon:
		rect = rect.expand(point)
	return rect


static func _inside_other(point: Vector2, own_index: int, polygons: Array[PackedVector2Array], bounds: Array[Rect2]) -> bool:
	for j in range(polygons.size()):
		if j == own_index or not bounds[j].has_point(point):
			continue
		if Geometry2D.is_point_in_polygon(point, polygons[j]):
			return true
	return false


func _color() -> Color:
	return InfluenceFootprintOverlay.COLORS.get(influence_type, Color.WHITE)


# Cerchi (o poligoni del territorio) opachi: la trasparenza la applica il CanvasGroup una volta sola sull'insieme.
func _draw_fill() -> void:
	var color := _color()
	var opaque := Color(color.r, color.g, color.b, 1.0)
	for polygon in _territory_polygons:
		_fill_drawer.draw_colored_polygon(polygon, opaque)
	for circle in _circles:
		_fill_drawer.draw_circle(circle[0], circle[1], opaque)


func _draw_consolidated() -> void:
	var color := _color()
	var opaque := Color(color.r, color.g, color.b, 1.0)
	for polygon in _territory_consolidated:
		_consolidated_drawer.draw_colored_polygon(polygon, opaque)


# Bordo dell'unione: per ogni cerchio, i tratti (CIRCLE_POINTS per giro) il cui punto medio non è dentro un altro
# cerchio, uniti in polilinee consecutive. Il territorio ha le sue polilinee già pronte.
func _draw_outline() -> void:
	var color := _color()
	for polyline in _territory_outline:
		_outline_drawer.draw_polyline(polyline, color, InfluenceFootprintOverlay.BORDER_WIDTH, true)
	var points_per_circle: int = InfluenceFootprintOverlay.CIRCLE_POINTS
	for i in range(_circles.size()):
		var center: Vector2 = _circles[i][0]
		var radius: float = _circles[i][1]
		var run := PackedVector2Array()
		var runs: Array[PackedVector2Array] = []
		for k in range(points_per_circle):
			var angle_a: float = TAU * float(k) / float(points_per_circle)
			var angle_b: float = TAU * float(k + 1) / float(points_per_circle)
			var mid := center + Vector2.from_angle((angle_a + angle_b) * 0.5) * radius
			if _is_inside_other(mid, i):
				if run.size() >= 2:
					runs.append(run)
				run = PackedVector2Array()
				continue
			if run.is_empty():
				run.append(center + Vector2.from_angle(angle_a) * radius)
			run.append(center + Vector2.from_angle(angle_b) * radius)
		if run.size() >= 2:
			# Un tratto che chiude il giro si salda al primo, se il primo parte dall'angolo 0.
			if not runs.is_empty() and runs[0][0].is_equal_approx(run[run.size() - 1]):
				run.append_array(runs[0].slice(1))
				runs[0] = run
			else:
				runs.append(run)
		for polyline in runs:
			_outline_drawer.draw_polyline(polyline, color, InfluenceFootprintOverlay.BORDER_WIDTH, true)


func _is_inside_other(point: Vector2, own_index: int) -> bool:
	for j in range(_circles.size()):
		if j == own_index:
			continue
		var other_center: Vector2 = _circles[j][0]
		var other_radius: float = _circles[j][1]
		if point.distance_squared_to(other_center) < other_radius * other_radius:
			return true
	return false
