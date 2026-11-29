class_name FireRiskIndex
extends RefCounted

# Indice del rischio d'incendio (2026-11-28, richiesta utente: "usiamo un indice, non rifacciamo tutti i calcoli ogni
# volta"). Una voce per edificio che può prendere fuoco (FireStateService.can_catch_fire senza guardare se brucia già):
# rischio annuale dei dati (BuildingRules.fire_risk_per_year), gradino dell'acqua naturale più vicina (ruscello, fiume,
# lago: fisso) ed elenco degli edifici dell'acqua vicini (tettoia, forno con le giare — WaterJarService.is_fill_target) con
# il loro gradino. Rifatto solo quando cambiano gli edifici (GameData.buildings_revision, numero di edifici) o le celle vive
# (le rive esistono solo lì); tra un rifacimento e l'altro si guarda dal vivo soltanto se le giare vicine hanno acqua.
#
# Regole (decise con l'utente):
#   - rischio di un edificio = rischio dei dati × il gradino dell'acqua più vicina che c'è davvero (giare con acqua, o
#     acqua naturale): entro NEAR_WATER_DISTANCE ×0,5, entro FAR_WATER_DISTANCE ×0,75, oltre ×1;
#   - probabilità dell'anno = somma dei rischi, al massimo MAX_YEAR_PROBABILITY (BuildingFireEvent);
#   - il giorno dell'incendio brucia un edificio acceso, scelto in proporzione al suo rischio.

const NEAR_WATER_DISTANCE: float = 10.0
const FAR_WATER_DISTANCE: float = 25.0
const NEAR_WATER_FACTOR: float = 0.5
const FAR_WATER_FACTOR: float = 0.75
const MAX_YEAR_PROBABILITY: float = 0.5

static var _key: Array = []
static var _entries: Array[Dictionary] = []  # {"building", "base", "natural", "sources": Array di [Building, fattore]}


# Rischio annuale di ogni edificio, nell'ordine dell'indice: [[Building, rischio], ...].
static func risks(world: World, game_data: GameData) -> Array:
	var result: Array = []
	for entry in _get_entries(world, game_data):
		var building: Building = entry["building"]
		if building.is_demolished or building.rules == null:
			continue
		result.append([building, _risk_of(entry)])
	return result


# Probabilità che quest'anno ci sia un incendio: somma dei rischi, con il tetto.
static func year_probability(world: World, game_data: GameData) -> float:
	var total := 0.0
	for pair in risks(world, game_data):
		total += float(pair[1])
	return minf(total, MAX_YEAR_PROBABILITY)


# Edificio acceso che prende fuoco adesso, scelto in proporzione al rischio; null se nessuno è acceso.
static func pick_lit_building(world: World, game_data: GameData, now: float) -> Building:
	var candidates: Array = []
	var total := 0.0
	for pair in risks(world, game_data):
		var building: Building = pair[0]
		var risk := float(pair[1])
		if risk > 0.0 and FireStateService.is_lit(building, now):
			candidates.append(pair)
			total += risk
	if candidates.is_empty():
		return null
	var roll := randf() * total
	for pair in candidates:
		roll -= float(pair[1])
		if roll < 0.0:
			return pair[0]
	return candidates[candidates.size() - 1][0]


static func _risk_of(entry: Dictionary) -> float:
	var factor := float(entry["natural"])
	for source in entry["sources"]:
		var water_building: Building = source[0]
		if not water_building.is_demolished and WaterJarService.shelter_water(water_building) > 0:
			factor = minf(factor, float(source[1]))
	return float(entry["base"]) * factor


static func _get_entries(world: World, game_data: GameData) -> Array[Dictionary]:
	if world == null or game_data == null:
		var none: Array[Dictionary] = []
		return none
	# Cantieri finiti: il completamento non alza sempre buildings_revision, quindi conta anche quanti sono completi (un giro
	# di soli booleani, chiesto al più una volta l'ora mentre un incendio aspetta e al sorteggio annuale).
	var complete := 0
	for building in world.buildings:
		if building.is_complete:
			complete += 1
	var key := [world.get_instance_id(), game_data.buildings_revision, world.buildings.size(), complete,
		PathfindingService.get_live_cells().size()]
	if key == _key:
		return _entries
	_key = key
	_entries = _build(world)
	DebugLogging.print_fire("[FIRE] Indice del rischio rifatto: %d edifici che possono prendere fuoco." % _entries.size())
	return _entries


static func _build(world: World) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var water_buildings: Array[Building] = []
	for building in world.buildings:
		if not building.is_demolished and building.is_complete and WaterJarService.is_fill_target(building):
			water_buildings.append(building)
	for building in world.buildings:
		if building.rules == null or building.rules.fire_risk_per_year <= 0.0 or building.is_demolished or not building.is_complete:
			continue
		var sources: Array = []
		for water_building in water_buildings:
			if water_building == building:
				continue
			var factor := _distance_factor(_world_position(building).distance_to(_world_position(water_building)))
			if factor < 1.0:
				sources.append([water_building, factor])
		# Le giare dell'edificio stesso (il forno) contano a distanza zero.
		if WaterJarService.is_fill_target(building):
			sources.append([building, NEAR_WATER_FACTOR])
		entries.append({
			"building": building,
			"base": building.rules.fire_risk_per_year,
			"natural": _distance_factor(ThirstService.distance_to_water(building)),
			"sources": sources,
		})
	return entries


static func _distance_factor(distance: float) -> float:
	if distance <= NEAR_WATER_DISTANCE:
		return NEAR_WATER_FACTOR
	if distance <= FAR_WATER_DISTANCE:
		return FAR_WATER_FACTOR
	return 1.0


static func _world_position(building: Building) -> Vector2:
	return Vector2(building.micro_x, building.micro_y) + Vector2(building.macro_x, building.macro_y) * World.WIDTH
