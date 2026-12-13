class_name VillageTerritoryService
extends RefCounted

# Territorio dei villaggi (2026-12-12, richiesta utente — sessione "influenze e tradizioni"). Stateless, con una cache
# statica rifatta solo quando cambiano gli edifici. Per ogni villaggio del popolo e per ogni tipo d'influenza
# (politica, culturale, religiosa):
#   - CONTORNO: un "elastico" (inviluppo convesso) attorno alle microcelle degli edifici che contano per quel tipo
#     (BuildingRules.territory_political/cultural/religious), allargato di HULL_MARGIN microcelle;
#   - STRISCE: ogni microcella delle vie di passaggio (Category.MOVEMENT) che conta per quel tipo dà un quadrato largo
#     PATH_STRIP_HALF_WIDTH attorno a sé — la strada tra due villaggi è territorio, i boschi ai lati no.
# Il territorio del popolo è l'insieme dei poligoni dei suoi villaggi (l'unione la fa chi disegna, come i cerchi del
# layer di oggi). Contano solo edifici completi, non demoliti, non macerie, di un villaggio del popolo.
# ALLARGAMENTO (passo 4): l'elastico si allarga in più delle microcelle date dalla tabella di TerritoryRules per il valore
# d'influenza del villaggio di quel tipo (crescita continua, piccola). Le strisce dei sentieri restano strette.
# CONSOLIDATO: lo stesso territorio con l'allargamento che il villaggio aveva TerritoryRules.recent_years anni fa (dalla
# storia delle statistiche, GameData.village_influence_snapshots): chi disegna lo riempie pieno, la fascia tra questo e
# il territorio di oggi più chiara ("terra presa di recente").
#
# Coordinate: microcelle ASSOLUTE del mondo (macrocella × World.WIDTH/HEIGHT + microcella), angoli delle microcelle.

const HULL_MARGIN: float = 3.0
const PATH_STRIP_HALF_WIDTH: float = 2.0
const RULES_PATH := "res://simulation/data/territory/territory_rules.tres"
# Allargamento arrotondato a questo passo (microcelle): i valori che crescono un poco non rifanno i poligoni.
const EXTENSION_STEP: float = 0.25
const TYPES: Array[InfluenceService.InfluenceType] = [
	InfluenceService.InfluenceType.POLITICAL,
	InfluenceService.InfluenceType.CULTURAL,
	InfluenceService.InfluenceType.RELIGIOUS,
]

# Cache: village_id -> {tipo (int) -> Array[PackedVector2Array]} e la chiave con cui è stata fatta.
static var _by_village: Dictionary = {}
# Stessa forma, territorio consolidato.
static var _consolidated_by_village: Dictionary = {}
static var _key: Array = []
static var _rules: TerritoryRules = null


# Poligoni del territorio del popolo per `influence_type` (tutti i villaggi insieme). Vuoto senza villaggi o edifici.
static func get_folk_territory(influence_type: InfluenceService.InfluenceType, world: World = null, game_data: GameData = null,
		folk: Folk = null) -> Array[PackedVector2Array]:
	_ensure(world, game_data, folk)
	var result: Array[PackedVector2Array] = []
	for village_id in _by_village:
		result.append_array((_by_village[village_id] as Dictionary).get(int(influence_type), []))
	return result


# Poligoni del territorio consolidato del popolo (allargamento di recent_years anni fa) per `influence_type`.
static func get_folk_consolidated(influence_type: InfluenceService.InfluenceType, world: World = null, game_data: GameData = null,
		folk: Folk = null) -> Array[PackedVector2Array]:
	_ensure(world, game_data, folk)
	var result: Array[PackedVector2Array] = []
	for village_id in _consolidated_by_village:
		result.append_array((_consolidated_by_village[village_id] as Dictionary).get(int(influence_type), []))
	return result


# Poligoni del territorio di un solo villaggio per `influence_type`.
static func get_village_territory(village_id: int, influence_type: InfluenceService.InfluenceType, world: World = null,
		game_data: GameData = null, folk: Folk = null) -> Array[PackedVector2Array]:
	_ensure(world, game_data, folk)
	var result: Array[PackedVector2Array] = []
	result.append_array((_by_village.get(village_id, {}) as Dictionary).get(int(influence_type), []))
	return result


# Chiave leggera per chi disegna (overlay 2D, vista 3D): cambia con gli edifici e con gli allargamenti arrotondati.
static func get_change_key(game_data: GameData = null, folk: Folk = null) -> Array:
	if game_data == null:
		game_data = GameSettings.active_game_data
	if folk == null:
		folk = GameSettings.active_human_folk
	if game_data == null or folk == null:
		return []
	return [game_data.buildings_revision, game_data.year, _extensions(folk)]


# Allargamento (microcelle, arrotondato a EXTENSION_STEP) per villaggio e tipo: [id, P, C, R, id, P, C, R, ...].
static func _extensions(folk: Folk) -> Array:
	var result := []
	for village in folk.villages:
		result.append(village.id)
		for influence_type in TYPES:
			result.append(get_extension(village.get_influence_value(influence_type)))
	return result


static func get_extension(influence: float) -> float:
	var rules := _get_rules()
	if rules == null:
		return 0.0
	return snappedf(rules.get_extension(influence), EXTENSION_STEP)


static func _get_rules() -> TerritoryRules:
	if _rules == null:
		_rules = load(RULES_PATH) as TerritoryRules
	return _rules


# Valore d'influenza del villaggio recent_years anni fa, dalla storia delle statistiche: l'anno esatto, se manca (villaggio
# più giovane) il primo anno registrato dopo, se non c'è storia il valore di oggi (niente fascia chiara).
static func _past_influence(village: Village, influence_type: InfluenceService.InfluenceType, game_data: GameData) -> float:
	var rules := _get_rules()
	var years := rules.recent_years if rules != null else 0
	var history: Dictionary = (game_data.village_influence_snapshots.get(village.id, {}) as Dictionary).get(int(influence_type), {})
	if years <= 0 or history.is_empty():
		return village.get_influence_value(influence_type)
	var target := game_data.year - years
	if history.has(target):
		return float(history[target])
	var best_year := -1
	for year in history:
		if int(year) > target and (best_year < 0 or int(year) < best_year):
			best_year = int(year)
	return float(history[best_year]) if best_year >= 0 else village.get_influence_value(influence_type)


# Ricalcolo solo se cambia la chiave: partita, revisione degli edifici, numero di edifici e di completi (il completamento
# non alza sempre buildings_revision, come in FireRiskIndex), villaggi del popolo e allargamenti.
static func _ensure(world: World, game_data: GameData, folk: Folk) -> void:
	if world == null:
		world = GameSettings.active_world
	if game_data == null:
		game_data = GameSettings.active_game_data
	if folk == null:
		folk = GameSettings.active_human_folk
	if world == null or game_data == null or folk == null:
		_by_village = {}
		_consolidated_by_village = {}
		_key = []
		return
	var complete := 0
	for building in world.buildings:
		if building.is_complete:
			complete += 1
	var village_ids: Array[int] = []
	for village in folk.villages:
		village_ids.append(village.id)
	var key := [world.get_instance_id(), game_data.buildings_revision, world.buildings.size(), complete, village_ids, game_data.year,
		_extensions(folk)]
	if key == _key:
		return
	_key = key
	_consolidated_by_village = {}
	_by_village = _build(world, folk, game_data)


static func _build(world: World, folk: Folk, game_data: GameData) -> Dictionary:
	var result := {}
	# village_id -> {tipo -> {"hull": {Vector2: true} angoli, "paths": Array[Vector2i] microcelle, "count": int}}
	var sources := {}
	for village in folk.villages:
		sources[village.id] = {}
		for influence_type in TYPES:
			sources[village.id][int(influence_type)] = {"hull": {}, "paths": [], "count": 0}
	for building in world.buildings:
		if not sources.has(building.village_id) or not _counts(building):
			continue
		var macro_offset := Vector2i(building.macro_x * World.WIDTH, building.macro_y * World.HEIGHT)
		var is_path := building.rules.category == BuildingTypes.Category.MOVEMENT
		var cells := BuildingFootprint.cells_of(building)
		for influence_type in TYPES:
			if not _counts_for(building.rules, influence_type):
				continue
			var entry: Dictionary = sources[building.village_id][int(influence_type)]
			entry["count"] += 1
			for cell in cells:
				var absolute := cell + macro_offset
				if is_path:
					(entry["paths"] as Array).append(absolute)
					continue
				# Angoli della microcella: l'elastico passa sul bordo esterno degli edifici, non sul centro.
				for corner in [Vector2(absolute), Vector2(absolute + Vector2i(1, 0)), Vector2(absolute + Vector2i(0, 1)), Vector2(absolute + Vector2i(1, 1))]:
					(entry["hull"] as Dictionary)[corner] = true
	for village in folk.villages:
		var by_type := {}
		var consolidated_by_type := {}
		var counts: Array[String] = []
		for influence_type in TYPES:
			var entry: Dictionary = sources[village.id][int(influence_type)]
			var polygons: Array[PackedVector2Array] = []
			var extension := get_extension(village.get_influence_value(influence_type))
			var hull := _hull_polygon((entry["hull"] as Dictionary).keys(), HULL_MARGIN + extension)
			if not hull.is_empty():
				polygons.append(hull)
			var past_extension := minf(get_extension(_past_influence(village, influence_type, game_data)), extension)
			var consolidated: Array[PackedVector2Array] = []
			if past_extension < extension:
				var past_hull := _hull_polygon((entry["hull"] as Dictionary).keys(), HULL_MARGIN + past_extension)
				if not past_hull.is_empty():
					consolidated.append(past_hull)
			elif not hull.is_empty():
				consolidated.append(hull)
			var strips := 0
			for path_cell in entry["paths"]:
				# Microcella di sentiero già dentro il contorno: niente striscia (non aggiunge territorio).
				if not hull.is_empty() and Geometry2D.is_point_in_polygon(Vector2(path_cell) + Vector2(0.5, 0.5), hull):
					continue
				var strip := _strip_square(path_cell)
				polygons.append(strip)
				consolidated.append(strip)
				strips += 1
			by_type[int(influence_type)] = polygons
			consolidated_by_type[int(influence_type)] = consolidated
			counts.append("%s %d edifici, %d strisce, +%.2f (consolidato +%.2f)" % [_type_name(influence_type), int(entry["count"]),
				strips, extension, past_extension])
		result[village.id] = by_type
		_consolidated_by_village[village.id] = consolidated_by_type
		DebugLogging.print_territory("[TERRITORIO] %s: %s" % [village.get_display_name(), "; ".join(counts)])
	return result


static func _counts(building: Building) -> bool:
	return building.rules != null and building.is_complete and not building.is_demolished and not building.is_rubble()


static func _counts_for(rules: BuildingRules, influence_type: InfluenceService.InfluenceType) -> bool:
	match influence_type:
		InfluenceService.InfluenceType.POLITICAL:
			return rules.territory_political
		InfluenceService.InfluenceType.CULTURAL:
			return rules.territory_cultural
		InfluenceService.InfluenceType.RELIGIOUS:
			return rules.territory_religious
	return false


# Elastico allargato di `margin`: inviluppo convesso degli angoli, poi offset arrotondato. Vuoto senza punti.
static func _hull_polygon(corners: Array, margin: float) -> PackedVector2Array:
	if corners.is_empty():
		return PackedVector2Array()
	var hull := Geometry2D.convex_hull(PackedVector2Array(corners))
	var grown := Geometry2D.offset_polygon(hull, margin, Geometry2D.JOIN_ROUND)
	# L'offset di un poligono convesso dà un solo poligono esterno.
	return grown[0] if not grown.is_empty() else hull


static func _strip_square(cell: Vector2i) -> PackedVector2Array:
	var center := Vector2(cell) + Vector2(0.5, 0.5)
	var half := 0.5 + PATH_STRIP_HALF_WIDTH
	return PackedVector2Array([
		center + Vector2(-half, -half), center + Vector2(half, -half),
		center + Vector2(half, half), center + Vector2(-half, half),
	])


static func _type_name(influence_type: InfluenceService.InfluenceType) -> String:
	match influence_type:
		InfluenceService.InfluenceType.POLITICAL:
			return "politico"
		InfluenceService.InfluenceType.CULTURAL:
			return "culturale"
	return "religioso"
