class_name MovementTerrainService
extends RefCounted

# "Cosa c'è in questa microcella e come influisce su chi ci cammina" (2026-09-19, richiesta utente):
# UN SOLO punto che risolve i modificatori di movimento del terreno — oggi stamina e velocità,
# domani modificatori naturali (salite, paludi) e, in una fase a parte, percorribilità. Service
# stateless come gli altri (RefCounted, static), salvo il contatore di versione sotto.
#
# MAPPA SPARSA, non una griglia densa (richiesta utente): LiveMacroCell.movement_modifiers contiene
# SOLO le microcelle che deviano dalla norma — Vector2i -> Vector2(stamina, velocità) — come già
# fanno la memoria della Fog of War e i registri del raccolto; l'assenza significa (1.0, 1.0).
# Costruita da rebuild() quando cambia qualcosa che la influenza (oggi: gli edifici della cella,
# vedi GameScene._refresh_building_visuals, che copre completamento, piazzamento, demolizione,
# riattivazione cella e rinfresco dei vicini di bordo); i moltiplicatori vengono RISOLTI qui, alla
# costruzione, mai riletti dal .tres di BuildingRules a ogni query.
#
# Interrogazione: update_individual(), chiamata da HumanIndividualMovementService.advance_movement
# (nello stesso frame, prima di apply_action) pubblica i due moltiplicatori sull'individuo
# (HumanIndividual.terrain_*_multiplier), come già fa move_speed_multiplier: WalkAction/RunAction
# restano senza dipendenze dal mondo. Un memo sull'individuo (chiave microcella + versione mappa)
# rende la chiamata quasi gratuita nei frame in cui non cambia microcella.

# Versione univoca globale assegnata a ogni rebuild (mai riusata, nemmeno tra celle diverse o dopo
# la disattivazione/ricreazione di una cella): il memo dell'individuo confronta solo (chiave,
# versione). 0 è riservato a "mai costruita" (LiveMacroCell.movement_version di default).
static var _next_version: int = 1

# Sentinella di versione per "cella non viva" nel memo (diversa da ogni versione reale >= 1 e dal
# default -1 dell'individuo).
const VERSION_NOT_LIVE: int = -2

# Velocità di chi traina un mezzo (2026-10-23, richiesta utente — travois) fuori dai fondi (BuildingRules.
# towing_speed_multiplier): prato 0.85, bosco (microcella con alberi o arbusti) 0.5. Si moltiplica con la velocità del
# terreno.
const TOWING_SPEED_GRASS: float = 0.85
const TOWING_SPEED_FOREST: float = 0.5
# Guado del ruscello (2026-10-30, richiesta utente): chi cammina nelle microcelle del ruscello (LiveMacroCell.stream_positions)
# va a metà velocità e si stanca il doppio. Vale anche per gli animali (PathfindingService.move_with_collision, solo la
# velocità). Chi traina ha in più TOWING_SPEED_STREAM, che con STREAM_SPEED dà 0.3.
const STREAM_STAMINA: float = 2.0
const STREAM_SPEED: float = 0.5
const TOWING_SPEED_STREAM: float = 0.6
# Passaggi faticosi (2026-12-06, richiesta utente — Building.is_rough_passage): nella breccia delle mura (pezzo Danneggiato)
# si passa piano e con fatica; sulle macerie (anche di una capanna crollata) un po' meno.
const BREACH_SPEED: float = 0.33
const BREACH_STAMINA: float = 2.0
const RUBBLE_SPEED: float = 0.5
const RUBBLE_STAMINA: float = 1.5
# Guado di pietre (2026-10-31, richiesta utente): su una microcella di LiveMacroCell.stream_crossings il ruscello non
# moltiplica più; valgono solo i moltiplicatori dell'edificio (stone_ford.tres: fatica 1.5, velocità 0.7, traino 0.6).
# Danneggiato = come il ruscello nudo (le pietre smosse non aiutano).


# Ricostruisce la mappa sparsa di UNA cella viva da macro_world.buildings. Solo edifici COMPLETI e
# non demoliti (un cantiere non modifica il cammino), solo i tipi con un moltiplicatore diverso da
# 1.0. Nessuna scansione della griglia 100x100: costo O(edifici del mondo), a eventi rari.
# Fiumi/rocce/pendenze NON sono qui; il ruscello sì (2026-10-30, STREAM_*): una nuova fonte si aggiunge come un altro
# blocco di questa funzione, componendo per prodotto.
static func rebuild(cell: LiveMacroCell, macro_world: World) -> void:
	var modifiers: Dictionary = {}
	var towing_surfaces: Dictionary = {}
	var stream_crossings: Dictionary = {}
	var rough_passages: Dictionary = {}
	if macro_world != null:
		for building in macro_world.buildings:
			if building.macro_x != cell.macro_x or building.macro_y != cell.macro_y:
				continue
			if not building.is_complete or building.is_demolished or building.rules == null:
				continue
			if not building.is_walkable() and building.is_rough_passage():
				var rubble := building.is_rubble()
				var rough_stamina: float = RUBBLE_STAMINA if rubble else BREACH_STAMINA
				var rough_speed: float = RUBBLE_SPEED if rubble else BREACH_SPEED
				for key in BuildingFootprint.cells_of(building):
					var rough_existing: Vector2 = modifiers.get(key, Vector2.ONE)
					modifiers[key] = Vector2(rough_existing.x * rough_stamina, rough_existing.y * rough_speed)
					rough_passages[key] = rough_speed
				continue
			if building.rules.requires_narrow_stream:
				if building.is_damaged():
					continue
				for key in BuildingFootprint.cells_of(building):
					stream_crossings[key] = true
			# Danneggiato (2026-10-10): niente risparmio di stamina (la mappa si ricostruisce quando lo stato cambia,
			# BuildingMaintenanceService.sync_damaged_buildings).
			var stamina: float = building.get_effective_multiplier(building.rules.movement_stamina_multiplier)
			var speed: float = building.rules.movement_speed_multiplier
			if building.rules.towing_speed_multiplier >= 0.0:
				for key in BuildingFootprint.cells_of(building):
					towing_surfaces[key] = building.rules.towing_speed_multiplier
			if is_equal_approx(stamina, 1.0) and is_equal_approx(speed, 1.0):
				continue
			# Ingombro (2026-10-17): su tutte le microcelle del rettangolo.
			for key in BuildingFootprint.cells_of(building):
				var existing: Vector2 = modifiers.get(key, Vector2.ONE)
				modifiers[key] = Vector2(existing.x * stamina, existing.y * speed)
	for key in cell.stream_positions:
		if stream_crossings.has(key):
			continue
		var existing: Vector2 = modifiers.get(key, Vector2.ONE)
		modifiers[key] = Vector2(existing.x * STREAM_STAMINA, existing.y * STREAM_SPEED)
	cell.movement_modifiers = modifiers
	cell.towing_surfaces = towing_surfaces
	cell.stream_crossings = stream_crossings
	cell.rough_passages = rough_passages
	cell.movement_version = _next_version
	_next_version += 1


# Risolve la microcella sotto `individual.position` (coordinate microcella continue, locali a
# home_macro_coords — possono uscire da [0, World.WIDTH) quando cammina in una macrocella vicina,
# da cui la divisione con floor) e aggiorna terrain_stamina_multiplier/terrain_speed_multiplier.
# Memo: se chiave e versione della mappa sono invariate rispetto all'ultima chiamata, non fa nulla.
# Cella non viva o microcella assente dalla mappa -> (1.0, 1.0).
static func update_individual(individual: HumanIndividual, live_cells: Dictionary) -> void:
	var micro_world_x: int = floori(individual.position.x)
	var micro_world_y: int = floori(individual.position.y)
	var macro_offset_x: int = floori(float(micro_world_x) / float(World.WIDTH))
	var macro_offset_y: int = floori(float(micro_world_y) / float(World.HEIGHT))
	var macro_coords := Vector2i(
		individual.home_macro_coords.x + macro_offset_x, individual.home_macro_coords.y + macro_offset_y
	)
	var micro := Vector2i(micro_world_x - macro_offset_x * World.WIDTH, micro_world_y - macro_offset_y * World.HEIGHT)
	var key := Vector4i(macro_coords.x, macro_coords.y, micro.x, micro.y)

	var cell: LiveMacroCell = live_cells.get(macro_coords)
	var version: int = cell.movement_version if cell != null else VERSION_NOT_LIVE
	var towing: bool = individual.is_towing()
	var vegetation_version: int = cell.vegetation_layout_version if towing and cell != null else -1
	if key == individual.terrain_cache_key and version == individual.terrain_cache_version \
			and towing == individual.terrain_cache_towing and vegetation_version == individual.terrain_cache_vegetation_version:
		return
	individual.terrain_cache_key = key
	individual.terrain_cache_version = version
	individual.terrain_cache_towing = towing
	individual.terrain_cache_vegetation_version = vegetation_version

	var modifier := Vector2.ONE
	if cell != null:
		modifier = cell.movement_modifiers.get(micro, Vector2.ONE)
	individual.terrain_stamina_multiplier = modifier.x
	individual.terrain_speed_multiplier = modifier.y * (_towing_speed_at(cell, micro) if towing else 1.0)


# Velocità di chi traina un travois sulla microcella `micro` di `cell` (2026-11-29, carovana dei mercanti — VisitorService):
# il moltiplicatore del terreno (lo stesso di update_individual) per quello del traino. Cella non viva = prato.
static func towing_speed_multiplier(cell: LiveMacroCell, micro: Vector2i) -> float:
	var modifier: Vector2 = cell.movement_modifiers.get(micro, Vector2.ONE) if cell != null else Vector2.ONE
	return modifier.y * _towing_speed_at(cell, micro)


# Velocità di traino sulla microcella: il fondo se c'è, altrimenti bosco o prato. Cella non viva = prato.
static func _towing_speed_at(cell: LiveMacroCell, micro: Vector2i) -> float:
	if cell == null:
		return TOWING_SPEED_GRASS
	if cell.towing_surfaces.has(micro):
		return float(cell.towing_surfaces[micro])
	if cell.stream_positions.has(micro):
		return TOWING_SPEED_STREAM
	return TOWING_SPEED_FOREST if _forest_cells(cell).has(micro) else TOWING_SPEED_GRASS


# Microcelle col bosco della cella (vedi LiveMacroCell.forest_cells): ricavate dall'elenco delle piante disegnate solo se
# la vegetazione è cambiata dall'ultima volta. Chiamata solo per chi traina, al cambio di microcella.
static func _forest_cells(cell: LiveMacroCell) -> Dictionary:
	if cell.forest_cells_version == cell.vegetation_layout_version:
		return cell.forest_cells
	var forest: Dictionary = {}
	for object_type in [GameTypes.WorldObjectType.TREE, GameTypes.WorldObjectType.SHRUB]:
		for key in cell.cached_vegetation_positions.get(object_type, []):
			var plant: Vector3i = key
			forest[Vector2i(plant.x, plant.y)] = true
	cell.forest_cells = forest
	cell.forest_cells_version = cell.vegetation_layout_version
	return forest
