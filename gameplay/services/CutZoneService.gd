class_name CutZoneService
extends RefCounted

# Taglio delle piante nelle zone di lavoro (2026-10-06, richiesta utente — Cut in zona): lavoro "cut" della zona
# (WorkAreaTypes.JOBS, sbloccato da work_areas_advanced come caccia ed estrazione), filtro per tipo di pianta, piante
# disponibili, scelta della zona e della pianta. Separato da HaulZoneService/HuntZoneService/QuarryZoneService, sullo
# schema di QuarryZoneService: le piante prenotate da un pipottino (una CutAction in corso o in coda) sono ESCLUSE. Il
# taglio vero passa dalla stessa funzione del clic destro (GameScene._assign_cut_task). Stateless, funzioni statiche.
#
# Filtro (WorkArea.filters["cut"], vedi WorkAreaInfoPanel): {"all": bool, "groups": [String] (tipi spuntati per intero,
# "tree"/"shrub"), "plants": [String] (piante spuntate nei tipi parziali, plant_key "<tipo>_<sottotipo>")}. Senza filtro
# vale il valore iniziale del lavoro (WorkAreaTypes.get_default_filters).

const CUT_JOB := "cut"
# Zona della task (etichetta "Taglio (Zona 1)"), scritta nel context da GameScene._assign_cut_task e portata nel mucchio e
# nella consegna (CutAction.on_complete, GameScene._on_ground_pile_haul_requested), stessa chiave in tutti e tre.
const CONTEXT_WORK_AREA_ID := "cut_work_area_id"
# Tipi di pianta del filtro, nell'ordine dell'albero del pannello; i sottotipi di ciascuno vengono dai dati
# (ResourceCalculator.get_subtype_rules), i nomi da IconRegistry.get_plant_display_name come nel popup del taglio.
const PLANT_OBJECT_TYPES: Array[GameTypes.WorldObjectType] = [GameTypes.WorldObjectType.TREE, GameTypes.WorldObjectType.SHRUB]
# Stesso punteggio dell'estrazione (QuarryZoneService): zona = disponibili / (distanza + offset) × fattore per ogni altro
# pipottino che taglia già lì; pianta = distanza + penalità per ogni pianta prenotata da altri nel suo lotto o in uno a
# una microcella di distanza.
const ZONE_DISTANCE_OFFSET: float = QuarryZoneService.ZONE_DISTANCE_OFFSET
const ZONE_CROWDING_FACTOR: float = QuarryZoneService.ZONE_CROWDING_FACTOR
const NEIGHBOR_RESERVED_PENALTY: float = QuarryZoneService.NEIGHBOR_RESERVED_PENALTY

# Serie di tagli (2026-10-06, passo 3 — copiata dalla serie dell'estrazione, dati propri del taglio): "Piante da
# tagliare" del comando Taglia, da COUNT_MIN a COUNT_MAX (ricordato in UserOptions.work_area_cut_count, la prima volta
# COUNT_DEFAULT). La serie viaggia col taglio (context CONTEXT_SERIES), il mucchio (pile_ref SERIES_ZONE_KEY) e la
# consegna fino a mucchio vuoto (zona della consegna, SERIES_ZONE_KEY): {"id": String, "work_area_id": int, "done": int
# (tagli conclusi), "target": int}. Alla chiusura dell'ultima consegna HumanIndividualActionService chiede il taglio
# successivo (GameScene._on_cut_zone_series_continue_requested); qualunque intoppo chiude la serie con un messaggio.
const COUNT_MIN: int = 1
const COUNT_MAX: int = 5
const COUNT_DEFAULT: int = 2
const CONTEXT_SERIES := "cut_zone_series"
const SERIES_ZONE_KEY := "cut_series"
# Messaggio di serie interrotta (chiave tr() di HumanIndividualActionService.series_stopped_message).
const SERIES_STOPPED_KEY := "cut_series_stopped"
# Risorsa voluta dalla serie (2026-10-11, ordini del magazzino — StockRequestService): solo le piante il cui taglio la dà
# (SubtypeRules.cut_yield_resource_name), es. "wood" = solo alberi. Assente = qualunque pianta ammessa dalla zona.
const SERIES_YIELD_KEY := "yield_resource"


static func make_series(area_id: int, target: int) -> Dictionary:
	return {
		"id": "%d-%d" % [Time.get_ticks_usec(), randi()], "work_area_id": area_id,
		"done": 0, "target": clampi(target, COUNT_MIN, COUNT_MAX),
	}


# Serie del context di un taglio ({} se non ne fa parte).
static func get_series(context: Dictionary) -> Dictionary:
	var series: Variant = context.get(CONTEXT_SERIES, {})
	return series if series is Dictionary else {}


# Serie della zona di una consegna fino a mucchio vuoto ({} se non ne fa parte).
static func get_delivery_series(task: Task) -> Dictionary:
	return get_delivery_series_from_context(task.context)


static func get_delivery_series_from_context(context: Dictionary) -> Dictionary:
	var zone := HaulZoneService.get_zone(context)
	var series: Variant = zone.get(SERIES_ZONE_KEY, {}) if not zone.is_empty() else {}
	return series if series is Dictionary else {}


static func is_series_complete(series: Dictionary) -> bool:
	return int(series.get("done", 0)) >= int(series.get("target", 0))


# Serie su una microcella (2026-10-07, "Tutte le piante" del popup del taglio col clic destro): stessa serie e stesse
# chiavi della serie in zona, con "work_area_id" -1 e la microcella al posto della zona ("cell_macro_x/y", "cell_x/y"),
# nessun filtro per tipo e nessun limite COUNT_MAX (`target` = piante vive e libere della cella all'ordine). Finisce
# senza messaggi quando la cella non ha più piante da tagliare, anche prima di `target`.
static func make_cell_series(macro_coords: Vector2i, lot: Vector2i, target: int) -> Dictionary:
	return {
		"id": "%d-%d" % [Time.get_ticks_usec(), randi()], "work_area_id": -1,
		"done": 0, "target": maxi(target, 1),
		"cell_macro_x": macro_coords.x, "cell_macro_y": macro_coords.y, "cell_x": lot.x, "cell_y": lot.y,
	}


static func is_cell_series(series: Dictionary) -> bool:
	return series.has("cell_x")


static func get_cell_series_macro_coords(series: Dictionary) -> Vector2i:
	return Vector2i(int(series.get("cell_macro_x", 0)), int(series.get("cell_macro_y", 0)))


static func get_cell_series_lot(series: Dictionary) -> Vector2i:
	return Vector2i(int(series.get("cell_x", 0)), int(series.get("cell_y", 0)))


# Piante vive e non prenotate della microcella `lot` di `macro_coords` (quelle disegnate, cached_vegetation_positions
# della cella viva), senza filtro per tipo; con `individual`, solo se la microcella è raggiungibile. Stessa forma di
# list_available_plants.
static func list_available_plants_in_lot(
	live_cells: Dictionary, macro_coords: Vector2i, lot: Vector2i, individual: HumanIndividual, reserved: Dictionary,
	ignore_traps: bool = false
) -> Array[Dictionary]:
	var plants: Array[Dictionary] = []
	var cell: LiveMacroCell = live_cells.get(macro_coords)
	if cell == null or cell.macro_state == null:
		return plants
	if individual != null and not HaulZoneService.is_cell_reachable(individual, macro_coords, lot):
		return plants
	# Microcella con una trappola montata (2026-11-07): le sue piante non si tagliano. Non per il taglio di un cantiere
	# (`ignore_traps`, 2026-11-30, SiteCutService): lì la trappola si distrugge.
	if not ignore_traps and TrapService.trap_lots(GameSettings.active_game_data, macro_coords).has(lot):
		return plants
	# Individui del lotto dall'indice condiviso (VegetationLotIndex, 2026-10-28), non più un giro su tutte le piante.
	for object_type in PLANT_OBJECT_TYPES:
		for key in VegetationLotIndex.keys_in_lot(cell.macro_state, object_type, lot):
			var individual_key: Vector3i = key
			if reserved.has(_plant_reservation_key(macro_coords, object_type, individual_key)):
				continue
			if not PlantCutService.is_individual_alive(cell.macro_state, object_type, individual_key):
				continue
			plants.append({
				"macro_coords": macro_coords, "object_type": object_type, "individual_key": individual_key,
				"subtype": PlantCutService.get_subtype_name(cell.macro_state, object_type, individual_key),
			})
	return plants


# Pianta successiva di una serie su microcella: la prima delle piante vive e libere della cella (stessa microcella,
# quindi tutte alla stessa distanza dal pipottino); {} se nessuna.
static func choose_plant_in_lot(
	live_cells: Dictionary, macro_coords: Vector2i, lot: Vector2i, individual: HumanIndividual, reserved: Dictionary,
	ignore_traps: bool = false
) -> Dictionary:
	var plants := list_available_plants_in_lot(live_cells, macro_coords, lot, individual, reserved, ignore_traps)
	return plants[0] if not plants.is_empty() else {}


static func is_cut_job_unlocked() -> bool:
	return WorkAreaTypes.is_job_unlocked(CUT_JOB)


# Zone con il taglio attivo (ordine di GameData.work_areas). Vuoto senza l'idea.
static func list_cut_work_areas(game_data: GameData) -> Array[WorkArea]:
	var areas: Array[WorkArea] = []
	if game_data == null or not is_cut_job_unlocked():
		return areas
	for area in game_data.work_areas:
		if area.enabled_jobs.has(CUT_JOB):
			areas.append(area)
	return areas


# true se esiste almeno una zona con il taglio attivo (stato del bottone: nessun giro sulle piante).
static func has_cut_work_area(game_data: GameData) -> bool:
	return not list_cut_work_areas(game_data).is_empty()


# true se la zona taglia questa pianta: idea completata, taglio abilitato e filtro della zona ("all", tipo spuntato per
# intero o pianta spuntata); senza filtro, il valore iniziale del lavoro.
static func work_area_accepts_plant(area: WorkArea, object_type: GameTypes.WorldObjectType, subtype_name: String) -> bool:
	if area == null or not area.enabled_jobs.has(CUT_JOB) or not is_cut_job_unlocked():
		return false
	var filters: Variant = area.filters.get(CUT_JOB, null)
	if not (filters is Dictionary):
		filters = WorkAreaTypes.get_default_filters(CUT_JOB)
	if bool(filters.get("all", false)):
		return true
	if (filters.get("groups", []) as Array).has(group_key(object_type)):
		return true
	return (filters.get("plants", []) as Array).has(plant_key(object_type, subtype_name))


# Piante prenotate: chiave "macro_x|macro_y|tipo|x|y|indice" di ogni CutAction in corso o in coda di qualunque pipottino.
static func collect_reserved_plants(individuals: Array) -> Dictionary:
	var reserved: Dictionary = {}
	for member in individuals:
		var tasks: Array = member.task_queue.duplicate()
		if member.current_task != null and not member.current_task.is_finished():
			tasks.append(member.current_task)
		for task in tasks:
			for step in task.steps:
				if step is CutAction:
					var cut := step as CutAction
					reserved[_plant_reservation_key(cut.macro_coords, cut.object_type, cut.individual_key)] = true
	return reserved


# Piante della zona tagliabili da `individual`: quelle disegnate oggi nella macrocella della zona (cached_vegetation_positions
# della cella viva, lo stesso insieme in cui il clic destro trova la pianta), vive, ammesse dal filtro, raggiungibili e
# non prenotate. Macrocella non viva = nessuna pianta (il taglio richiede la cella viva, come il clic destro).
# Array di {"macro_coords": Vector2i, "object_type": WorldObjectType, "individual_key": Vector3i, "subtype": String}.
# `yield_resource` (facoltativo, SERIES_YIELD_KEY): solo le piante il cui taglio dà quella risorsa.
# `limit` (2026-10-22 come first_only, scatti: la coda chiedeva solo "ce n'è almeno una?" costruendo l'elenco intero;
# 2026-12-07 limite generico per il conto con tetto delle zone): si ferma a `limit` piante trovate (0 = tutte).
# Giro alleggerito (2026-12-07, scatti della scelta del bersaglio di taglio, 60-80 ms in macrocelle boscose): sblocco e
# zona controllati una volta, filtro della zona e resa ricordati per sottotipo, chiave di prenotazione costruita per ultima.
static func list_available_plants(
	area: WorkArea, live_cells: Dictionary, individual: HumanIndividual, reserved: Dictionary, yield_resource: String = "",
	limit: int = 0
) -> Array[Dictionary]:
	var plants: Array[Dictionary] = []
	if area == null or not area.enabled_jobs.has(CUT_JOB) or not is_cut_job_unlocked():
		return plants
	var cell: LiveMacroCell = live_cells.get(area.macro_coords)
	if cell == null or cell.macro_state == null:
		return plants
	var reachable_by_lot: Dictionary = {}
	# Microcelle con una trappola montata (2026-11-07): le loro piante non si tagliano.
	var trap_lots := TrapService.trap_lots(GameSettings.active_game_data, area.macro_coords)
	var check_reserved := not reserved.is_empty()
	for object_type in PLANT_OBJECT_TYPES:
		# sottotipo -> true se filtro della zona e resa voluta lo ammettono
		var accepted_by_subtype: Dictionary = {}
		for key in cell.cached_vegetation_positions.get(object_type, []):
			var individual_key: Vector3i = key
			var lot := Vector2i(individual_key.x, individual_key.y)
			if not area.rect.has_point(lot) or trap_lots.has(lot):
				continue
			if not PlantCutService.is_individual_alive(cell.macro_state, object_type, individual_key):
				continue
			var subtype_name := PlantCutService.get_subtype_name(cell.macro_state, object_type, individual_key)
			var accepted: Variant = accepted_by_subtype.get(subtype_name)
			if accepted == null:
				accepted = work_area_accepts_plant(area, object_type, subtype_name) \
					and (yield_resource == "" or plant_yields(object_type, subtype_name, yield_resource))
				accepted_by_subtype[subtype_name] = accepted
			if not bool(accepted):
				continue
			if check_reserved and reserved.has(_plant_reservation_key(area.macro_coords, object_type, individual_key)):
				continue
			if individual != null:
				# Una volta per microcella (2026-10-22, scatti: più piante sullo stesso lotto rifacevano la stessa ricerca).
				if not reachable_by_lot.has(lot):
					reachable_by_lot[lot] = HaulZoneService.is_cell_reachable(individual, area.macro_coords, lot)
				if not bool(reachable_by_lot[lot]):
					continue
			plants.append({
				"macro_coords": area.macro_coords, "object_type": object_type,
				"individual_key": individual_key, "subtype": subtype_name,
			})
			if limit > 0 and plants.size() >= limit:
				return plants
	return plants


# Pianta per `individual` nella zona: tra quelle disponibili, la più vicina con la penalità di affollamento (piante
# prenotate da altri nello stesso lotto o in quelli accanto, come per le rocce); {} se nessuna.
static func choose_plant(
	area: WorkArea, live_cells: Dictionary, individual: HumanIndividual, reserved: Dictionary, yield_resource: String = ""
) -> Dictionary:
	return choose_plant_from(area, live_cells, individual.home_macro_coords, individual.position, individual, reserved, yield_resource)


# Come choose_plant, ma la distanza si misura da `origin_pos` (locale a `origin_macro`) invece che dal pipottino
# (2026-10-23, bersaglio scelto dall'ordine: DrawerOrderTargetService, origine = punto di assegnazione). `individual`
# solo per la raggiungibilità (null = nessun controllo).
static func choose_plant_from(
	area: WorkArea, live_cells: Dictionary, origin_macro: Vector2i, origin_pos: Vector2, individual: HumanIndividual,
	reserved: Dictionary, yield_resource: String = ""
) -> Dictionary:
	var available := list_available_plants(area, live_cells, individual, reserved, yield_resource)
	if available.is_empty():
		return {}
	var reserved_by_lot: Dictionary = {}
	for reservation in reserved.keys():
		var parts := String(reservation).split("|")
		if parts.size() == 6 and int(parts[0]) == area.macro_coords.x and int(parts[1]) == area.macro_coords.y:
			var lot := Vector2i(int(parts[3]), int(parts[4]))
			reserved_by_lot[lot] = int(reserved_by_lot.get(lot, 0)) + 1
	var offset := Vector2(area.macro_coords - origin_macro) * World.WIDTH
	var best: Dictionary = {}
	var best_score := INF
	for plant in available:
		var individual_key: Vector3i = plant["individual_key"]
		var lot := Vector2i(individual_key.x, individual_key.y)
		var score := origin_pos.distance_to(Vector2(lot) + Vector2(0.5, 0.5) + offset)
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				score += NEIGHBOR_RESERVED_PENALTY * float(reserved_by_lot.get(lot + Vector2i(dx, dy), 0))
		if score < best_score:
			best_score = score
			best = plant
	return best


# Scelta automatica della zona: valide le zone con il taglio attivo e almeno una pianta disponibile per `individual`;
# punteggio come l'estrazione (piante disponibili / (distanza dal centro + offset) × fattore per ogni altro pipottino
# che taglia già lì). null se nessuna.
# Tenuta per il fotogramma in corso, per pipottino, prenotazioni e risorsa voluta (2026-10-22, scatti: il coordinatore
# valutava lo stesso pipottino per ogni ordine di taglio, rifacendo ogni volta il giro su tutte le piante).
static var _chosen_area_cache: Dictionary = {}
static var _chosen_area_frame: int = -1


static func choose_work_area(
	game_data: GameData, live_cells: Dictionary, individual: HumanIndividual, reserved: Dictionary, yield_resource: String = ""
) -> WorkArea:
	if game_data == null or individual == null:
		return null
	var frame := Engine.get_process_frames()
	if frame != _chosen_area_frame:
		_chosen_area_cache.clear()
		_chosen_area_frame = frame
	var cache_key := [individual.get_instance_id(), reserved.hash(), yield_resource]
	if not _chosen_area_cache.has(cache_key):
		_chosen_area_cache[cache_key] = choose_work_area_from(
			game_data, live_cells, individual.home_macro_coords, individual.position, individual, reserved, yield_resource
		)
	return _chosen_area_cache[cache_key]


# Come choose_work_area, ma la distanza si misura da `origin_pos` (locale a `origin_macro`) e senza memoria (2026-10-23,
# bersaglio scelto dall'ordine). `individual` solo per raggiungibilità e affollamento (null = nessun controllo, tutti
# contano per l'affollamento).
# Conteggio con tetto come la raccolta (2026-12-07, scatti: ogni zona contava tutte le sue piante): zone guardate dalla
# più vicina e meno affollata, piante contate fino a ZONE_CHOICE_AVAILABLE_CAP (oltre, due zone valgono uguale e vince la
# più vicina), e ci si ferma quando nessuna zona rimasta, neanche col tetto, batterebbe la migliore trovata.
const ZONE_CHOICE_AVAILABLE_CAP := HaulZoneService.ZONE_CHOICE_AVAILABLE_CAP


static func choose_work_area_from(
	game_data: GameData, live_cells: Dictionary, origin_macro: Vector2i, origin_pos: Vector2, individual: HumanIndividual,
	reserved: Dictionary, yield_resource: String = ""
) -> WorkArea:
	var candidates: Array = []
	var cutters := cutters_by_area(individual)
	for area in list_cut_work_areas(game_data):
		if not live_cells.has(area.macro_coords):
			continue
		var center := Vector2(area.rect.position) + Vector2(area.rect.size) * 0.5 + Vector2(area.macro_coords - origin_macro) * World.WIDTH
		var factor := 1.0 / (origin_pos.distance_to(center) + ZONE_DISTANCE_OFFSET)
		factor *= pow(ZONE_CROWDING_FACTOR, int(cutters.get(area.id, 0)))
		candidates.append({"area": area, "factor": factor})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["factor"]) > float(b["factor"]))
	var best: WorkArea = null
	var best_score := -1.0
	for candidate in candidates:
		var factor := float(candidate["factor"])
		if ZONE_CHOICE_AVAILABLE_CAP * factor <= best_score:
			break
		var area: WorkArea = candidate["area"]
		var available := list_available_plants(area, live_cells, individual, reserved, yield_resource, ZONE_CHOICE_AVAILABLE_CAP).size()
		if available <= 0:
			continue
		var score := available * factor
		if score > best_score:
			best_score = score
			best = area
	return best


# true se l'individuo ha un taglio in corso nella zona `area_id`.
# true se il taglio di questa pianta dà `resource_name` (SubtypeRules.cut_yield_resource_name del sottotipo).
static func plant_yields(object_type: GameTypes.WorldObjectType, subtype_name: String, resource_name: String) -> bool:
	var rule := ResourceCalculator.get_subtype_rule(object_type, subtype_name)
	return rule != null and rule.cut_yield_resource_name == resource_name and rule.cut_yield_base > 0


# Quanti pipottini hanno un taglio in corso in ciascuna zona: {area_id: conteggio}, `exclude` escluso. Un solo giro sui
# pipottini per tutta la scelta della zona (2026-12-06, stessa regola di HaulZoneService.gatherers_by_area).
static func cutters_by_area(exclude: HumanIndividual = null) -> Dictionary:
	var counts: Dictionary = {}
	for other in GameSettings.active_human_individuals:
		if other == null or other == exclude or other.current_task == null or other.current_task.is_finished():
			continue
		var area_id := int(other.current_task.context.get(CONTEXT_WORK_AREA_ID, -1))
		counts[area_id] = int(counts.get(area_id, 0)) + 1
	return counts


static func is_cutting_in(individual: HumanIndividual, area_id: int) -> bool:
	if individual == null or individual.current_task == null or individual.current_task.is_finished():
		return false
	return int(individual.current_task.context.get(CONTEXT_WORK_AREA_ID, -1)) == area_id


# "tree" / "shrub".
static func group_key(object_type: GameTypes.WorldObjectType) -> String:
	return String(GameTypes.WorldObjectType.keys()[object_type]).to_lower()


# "tree_conifer", "shrub_fruit_bearing" — stessa forma delle chiavi plant_name_<tipo>_<sottotipo>.
static func plant_key(object_type: GameTypes.WorldObjectType, subtype_name: String) -> String:
	return "%s_%s" % [group_key(object_type), subtype_name]


# Sottotipi di `object_type` dai dati (ordine dei .tres di crescita).
static func list_subtype_names(object_type: GameTypes.WorldObjectType) -> Array[String]:
	var names: Array[String] = []
	for rule in ResourceCalculator.get_subtype_rules(object_type):
		names.append(String(rule.subtype_name))
	return names


# Chiave di prenotazione di una pianta, come in collect_reserved_plants (2026-10-23, DrawerOrderTargetService).
static func plant_reservation_key(macro_coords: Vector2i, object_type: int, individual_key: Vector3i) -> String:
	return _plant_reservation_key(macro_coords, object_type, individual_key)


static func _plant_reservation_key(macro_coords: Vector2i, object_type: int, individual_key: Vector3i) -> String:
	return "%d|%d|%d|%d|%d|%d" % [macro_coords.x, macro_coords.y, object_type, individual_key.x, individual_key.y, individual_key.z]
