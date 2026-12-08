class_name HaulZoneService
extends RefCounted

# Zona di raccolta della Task haul_resource (2026-09-27, richiesta utente — work areas, passo 2). La raccolta lavora
# sempre su una zona scritta nel context della Task (chiave CONTEXT_KEY), NON su una WorkArea: un Dictionary
# JSON-nativo (sopravvive al salvataggio insieme al context, Rect2i spezzato come in WorkArea.to_save_data):
#   macro_x/macro_y        macrocella della zona;
#   rect_x/rect_y/rect_w/rect_h  rettangolo in microcelle locali alla macrocella;
#   criterion_kind/criterion_category/resource_name/quantity_requested  filtro (PickUpAction.CriterionKind ecc.);
#   source_kind            PickUpAction.SourceKind;
#   max_repeats            ripetizioni massime della raccolta (TaskRepeatRules resta la fonte di "attiva" e contatore).
# Il clic del giocatore crea al volo una zona 1×1 sulla cella cliccata (CLICK_MAX_REPEATS). Le WorkArea vere (passo 3a)
# usano la stessa chiave con work_area_id al posto di macrocella e rettangolo (vedi in fondo). Stateless, funzioni statiche. Letture sempre con .get e default: dopo un reload i numeri
# tornano float da JSON.

const CONTEXT_KEY := "haul_zone"
# Ripetizioni massime della zona 1×1 del clic: TaskRepeatRules.MAX_REPEATS (MAX_TRIPS viaggi in tutto).
const CLICK_MAX_REPEATS: int = TaskRepeatRules.MAX_REPEATS
# Consegna "fino a mucchio vuoto" (taglio, 2026-10-04): ripetizioni pari alle unità del mucchio, nessun numero fisso di
# viaggi da mostrare (Task.get_activity_description salta il contatore). Assente nelle altre zone.
const UNTIL_EMPTY_KEY := "until_empty"
# Etichetta della consegna fino a mucchio vuoto (2026-10-05): nome della task del lavoro che ha lasciato il mucchio
# ("task_cut_name", "task_quarry_name"); Task.get_activity_description la mostra al posto di "Raccolta". Assente nelle
# altre zone (raccolta, anche da un mucchio ordinata a mano).
const LABEL_TASK_KEY := "label_task_name"
# Consegna di un lavoro (2026-10-09, richiesta utente): chiave nel context della raccolta che porta via il mucchio lasciato
# da un taglio, un'estrazione o una demolizione (GameScene._on_ground_pile_haul_requested). Quel mucchio non è un lavoro
# "Mucchio" della lista finché la consegna esiste (PileJobProvider.collect).
const JOB_DELIVERY_KEY := "job_pile_delivery"
# Risorsa del mucchio da ritirare (2026-10-09): nome della risorsa se il mucchio ne ha una sola, "" se più d'una. Nella zona
# del ritiro "fino a vuoto" preso dalla lista (duplicata a ogni viaggio) o nel context della consegna dopo una demolizione;
# Task.get_activity_description scrive "Ritiro mucchio (<risorsa>)".
const PILE_RESOURCE_KEY := "pile_resource_name"
# Riempimento dello zaino per le raccolte del magazzino (2026-10-11, richiesta utente): nella zona con questa chiave, finita
# la risorsa dell'ordine, il viaggio continua con le risorse che il magazzino sta chiedendo (stock_fill_names_provider,
# impostato da GameScene: nomi sotto livello e cibo se mancano giorni di autonomia), finché lo zaino è pieno o non c'è più
# niente di utile. Le raccolte ordinate a mano non hanno la chiave e restano come prima.
const STOCK_FILL_KEY := "stock_fill"
static var stock_fill_names_provider: Callable = Callable()


static func get_label_task_name(zone: Dictionary) -> String:
	return String(zone.get(LABEL_TASK_KEY, ""))


static func make_zone(
	macro_coords: Vector2i, rect: Rect2i, criterion_kind: int, criterion_category: int, resource_name: String,
	quantity_requested: int, source_kind: int, max_repeats: int
) -> Dictionary:
	return {
		"macro_x": macro_coords.x,
		"macro_y": macro_coords.y,
		"rect_x": rect.position.x,
		"rect_y": rect.position.y,
		"rect_w": rect.size.x,
		"rect_h": rect.size.y,
		"criterion_kind": criterion_kind,
		"criterion_category": criterion_category,
		"resource_name": resource_name,
		"quantity_requested": quantity_requested,
		"source_kind": source_kind,
		"max_repeats": max_repeats,
	}


# Zona 1×1 equivalente a una PickUpAction già costruita: per le Task salvate prima delle zone (nessuna CONTEXT_KEY nel
# context), con le ripetizioni del clic.
static func from_pickup(step: PickUpAction) -> Dictionary:
	var macro_coords := Vector2i(step.macro_state.x, step.macro_state.y) if step.macro_state != null else Vector2i.ZERO
	return make_zone(
		macro_coords, Rect2i(step.target_position, Vector2i.ONE), int(step.criterion_kind), step.criterion_category,
		step.resource_name, step.quantity_requested, int(step.source_kind), CLICK_MAX_REPEATS
	)


# Zona scritta nel context, {} se assente.
static func get_zone(context: Dictionary) -> Dictionary:
	var zone: Variant = context.get(CONTEXT_KEY, {})
	return zone if zone is Dictionary else {}


static func get_macro_coords(zone: Dictionary) -> Vector2i:
	return Vector2i(int(zone.get("macro_x", 0)), int(zone.get("macro_y", 0)))


static func get_rect(zone: Dictionary) -> Rect2i:
	return Rect2i(int(zone.get("rect_x", 0)), int(zone.get("rect_y", 0)), int(zone.get("rect_w", 1)), int(zone.get("rect_h", 1)))


static func get_criterion_kind(zone: Dictionary) -> int:
	return int(zone.get("criterion_kind", PickUpAction.CriterionKind.NAME))


static func get_criterion_category(zone: Dictionary) -> int:
	return int(zone.get("criterion_category", -1))


static func get_resource_name(zone: Dictionary) -> String:
	return String(zone.get("resource_name", "pebble"))


static func get_quantity_requested(zone: Dictionary) -> int:
	return int(zone.get("quantity_requested", -1))


static func get_source_kind(zone: Dictionary) -> int:
	return int(zone.get("source_kind", PickUpAction.SourceKind.TERRAIN))


static func get_max_repeats(zone: Dictionary) -> int:
	return int(zone.get("max_repeats", CLICK_MAX_REPEATS))


static func is_until_empty(zone: Dictionary) -> bool:
	return bool(zone.get(UNTIL_EMPTY_KEY, false))


# Cella bersaglio della raccolta dentro la zona, null se nessuna cella ha qualcosa per il filtro. Una zona 1×1 dà
# sempre la sua cella, anche vuota (il comportamento del clic di sempre: si va comunque e la raccolta a vuoto chiude
# la Task). Altrimenti la cella con qualcosa da raccogliere più vicina a `from_position` (coordinate locali
# dell'individuo, lo stesso sistema di PickUpAction.target_position). Disponibilità = PickUpAction.has_candidates_at,
# la stessa del PickUp; l'elenco delle risorse del catalogo è letto una volta sola per tutta la zona.
static func find_target_cell(zone: Dictionary, macro_state: MacroCellState, from_position: Vector2) -> Variant:
	var rect := get_rect(zone)
	if rect.size == Vector2i.ONE:
		return rect.position
	if macro_state == null:
		return null
	var criterion_kind := get_criterion_kind(zone)
	var names := PickUpAction.list_candidate_names(criterion_kind, get_resource_name(zone))
	var best: Variant = null
	var best_distance := INF
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var cell := Vector2i(x, y)
			if not PickUpAction.has_candidates_at(macro_state, cell, get_source_kind(zone), criterion_kind, get_criterion_category(zone), names):
				continue
			var distance := from_position.distance_squared_to(Vector2(cell) + Vector2(0.5, 0.5))
			if distance < best_distance:
				best_distance = distance
				best = cell
	return best


# true se almeno una cella della zona ha ancora qualcosa per il filtro (controllo della ripetizione).
static func has_available(zone: Dictionary, macro_state: MacroCellState) -> bool:
	if macro_state == null:
		return false
	var rect := get_rect(zone)
	var criterion_kind := get_criterion_kind(zone)
	var names := PickUpAction.list_candidate_names(criterion_kind, get_resource_name(zone))
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			if PickUpAction.has_candidates_at(macro_state, Vector2i(x, y), get_source_kind(zone), criterion_kind, get_criterion_category(zone), names):
				return true
	return false


# --- Zone vere (WorkArea) — 2026-09-27, richiesta utente, work areas passo 3a ---
# Per una WorkArea la zona del context contiene solo work_area_id e il filtro dell'ordine (criterion_kind,
# criterion_category, resource_name) più source_kind (sempre TERRAIN) e max_repeats: rettangolo, macrocella e filtro
# della zona si rileggono dalla WorkArea (GameData.work_areas) a ogni ricerca, così le modifiche del giocatore valgono
# subito e una zona eliminata risulta assente (resolve_work_area -> null). Si raccolgono solo le risorse che passano
# sia il filtro dell'ordine sia quello della zona (allowed_names).

# Ripetizioni massime di una raccolta in una WorkArea (una ripetizione = un viaggio completo fino allo scarico).
const WORK_AREA_MAX_REPEATS: int = 5
# Viaggi della raccolta in zona (2026-10-01, selettore "viaggi" del dialog di Raccogli, UserOptions.work_area_gather_trips):
# da 1 a WORK_AREA_MAX_TRIPS. N viaggi = il primo + (N - 1) ripetizioni (max_repeats della zona); 1 = nessuna ripetizione.
const WORK_AREA_MAX_TRIPS: int = 5
# Scelta della cella: una cella verso cui sta già andando un altro pipottino che raccoglie nella stessa zona conta
# come più lontana di tante microcelle (per ogni pipottino diretto lì).
const HEADING_CELL_DISTANCE_PENALTY: float = 6.0
# Scelta della cella: a caso tra le migliori N.
const CELL_CHOICE_TOP_COUNT: int = 3
# Scelta della cella per calorie (2026-11-28, richiesta utente — si raccoglievano sempre le bacche, mai ghiande, frutta e
# funghi: la cella era la più vicina con un cibo qualsiasi). Con almeno un cibo tra le risorse ammesse, punteggio = calorie
# che entrano nello zaino da quella cella (cibi più densi prima, come il piano del PickUp) / (distanza +
# CELL_CALORIE_DISTANCE_OFFSET), distanza con la stessa penalità HEADING_CELL_DISTANCE_PENALTY; a caso tra le migliori
# CELL_CHOICE_TOP_COUNT. Senza cibo tra le risorse, la più vicina come prima. Più alto l'offset, più contano le calorie
# rispetto al cammino (da tarare). GATHER_CELL_BY_CALORIES_ENABLED = false rimette esattamente la scelta di prima.
const GATHER_CELL_BY_CALORIES_ENABLED := true
const CELL_CALORIE_DISTANCE_OFFSET: float = 20.0
# Scelta della zona per calorie (2026-11-28, richiesta utente — passo 2: contando le unità fino a 100, una zona di bacche
# valeva quanto un bosco di querce e vinceva la più vicina). Quando le risorse ammesse di OGNI zona candidata sono tutte
# cibo (es. "Raccogli tutto il cibo" dei giorni di cibo), il disponibile della zona si conta in calorie (unità ×
# calorie_per_unit) fino a ZONE_CHOICE_CALORIE_CAP, al posto delle unità fino a ZONE_CHOICE_AVAILABLE_CAP; distanza e
# affollamento come prima. Con non-cibo tra le risorse, unità come prima. Tetto = WORK_AREA_MAX_TRIPS zaini (~30 di
# spazio) del cibo più denso (12 calorie/spazio, ghiande e funghi): oltre, conta di nuovo la vicinanza (da tarare).
# GATHER_ZONE_BY_CALORIES_ENABLED = false rimette esattamente la scelta di prima.
const GATHER_ZONE_BY_CALORIES_ENABLED := true
const ZONE_CHOICE_CALORIE_CAP := 1800
# Scelta della zona: punteggio = disponibile / (distanza + ZONE_DISTANCE_OFFSET) × ZONE_CROWDING_FACTOR^(pipottini che
# già raccolgono lì).
const ZONE_DISTANCE_OFFSET: float = 10.0
const ZONE_CROWDING_FACTOR: float = 0.7
# Risorse raccolte nel viaggio in corso (context, solo WorkArea): cercate al magazzino a fine viaggio.
const CONTEXT_TRIP_RESOURCES := "haul_trip_resources"
const HAUL_JOB := "haul"


static func make_work_area_zone(
	area_id: int, criterion_kind: int, criterion_category: int, resource_name: String, max_repeats: int = WORK_AREA_MAX_REPEATS
) -> Dictionary:
	return {
		"work_area_id": area_id,
		"criterion_kind": criterion_kind,
		"criterion_category": criterion_category,
		"resource_name": resource_name,
		"quantity_requested": -1,
		"source_kind": PickUpAction.SourceKind.TERRAIN,
		"max_repeats": max_repeats,
	}


static func get_work_area_id(zone: Dictionary) -> int:
	return int(zone.get("work_area_id", -1))


static func is_work_area_zone(zone: Dictionary) -> bool:
	return get_work_area_id(zone) >= 0


# WorkArea della zona, null se eliminata (o se la zona non è di una WorkArea).
static func resolve_work_area(zone: Dictionary) -> WorkArea:
	if not is_work_area_zone(zone):
		return null
	return WorkAreaService.find_by_id(GameSettings.active_game_data, get_work_area_id(zone))


# Limite "solo cibo" delle zone (2026-10-01, richiesta utente): attivo finché il Folk del giocatore non ha completato
# WorkAreaTypes.ADVANCED_REQUIRED_IDEA_ID. Le idee si leggono da GameSettings.active_human_folk (stesso canale di
# TerrainScatteredResourceService.is_resource_locked e di active_game_data/active_human_individuals già usati qui),
# così nessuna firma cambia. Senza un Folk attivo il limite resta acceso. Letto ad ogni chiamata, mai memorizzato:
# completata l'idea, le zone esistenti accettano subito tutto.
static func is_food_only_limit_active() -> bool:
	var folk := GameSettings.active_human_folk
	return folk == null or not folk.completed_ideas.has(WorkAreaTypes.ADVANCED_REQUIRED_IDEA_ID)


# true se la zona raccoglie questa risorsa: raccolta abilitata e filtro della zona ("all", oppure categoria o risorsa
# spuntate — vedi WorkAreaInfoPanel). Col limite "solo cibo" ogni risorsa non FOOD è rifiutata e "all" vale come
# "tutto il cibo" (anche per le zone salvate prima). Unico punto del vincolo: allowed_names_for, choose_work_area,
# list_work_area_resources e has_haul_work_area passano tutti da qui.
static func work_area_accepts(area: WorkArea, resource_name: String) -> bool:
	if area == null or not area.enabled_jobs.has(HAUL_JOB):
		return false
	if not _resource_gatherable(resource_name):
		return false
	return _area_filter_accepts(area, resource_name)


# Parte di work_area_accepts uguale per tutte le zone (2026-12-06, picchi della scelta di zona: si ripeteva zona per zona
# su tutto il catalogo).
static func _resource_gatherable(resource_name: String) -> bool:
	var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	# Fieno (2026-11-28): non con la raccolta, solo col suo lavoro e l'attrezzo.
	if rules != null and not rules.harvest_tool_categories.is_empty():
		return false
	if is_food_only_limit_active() and (rules == null or int(rules.category) != int(SecondaryResourceTypes.Category.FOOD)):
		return false
	# Risorsa da contenitore (2026-11-13, semi selvatici nei vasi): niente raccolta senza posto nei vasi montati di un
	# magazzino.
	if rules != null and rules.stored_in_container != "" and not StorageContainerService.village_has_room(resource_name):
		return false
	return true


# Parte di work_area_accepts che dipende dalla zona: il suo filtro.
static func _area_filter_accepts(area: WorkArea, resource_name: String) -> bool:
	var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	var filters: Variant = area.filters.get(HAUL_JOB, null)
	if not (filters is Dictionary):
		filters = WorkAreaTypes.get_default_filters(HAUL_JOB)
	if bool(filters.get("all", true)):
		return true
	var categories: Array = filters.get("categories", [])
	if rules != null and categories.has(int(rules.category)):
		return true
	var resources: Array = filters.get("resources", [])
	return resources.has(resource_name)


# Risorse dell'ordine accettate anche dalla zona (catalogo letto una volta sola).
static func allowed_names(zone: Dictionary, area: WorkArea) -> Array[String]:
	return allowed_names_for(area, get_criterion_kind(zone), get_criterion_category(zone), get_resource_name(zone))


static func allowed_names_for(area: WorkArea, criterion_kind: int, criterion_category: int, resource_name: String) -> Array[String]:
	return _allowed_names_in_area(area, order_gatherable_names(criterion_kind, criterion_category, resource_name))


# Risorse dell'ordine che passano i controlli uguali per tutte le zone (criterio, fieno, solo cibo, vasi): da calcolare
# una volta per scelta e passare a _allowed_names_in_area zona per zona.
static func order_gatherable_names(criterion_kind: int, criterion_category: int, resource_name: String) -> Array[String]:
	var result: Array[String] = []
	for candidate_name in PickUpAction.list_candidate_names(criterion_kind, resource_name):
		if criterion_kind == PickUpAction.CriterionKind.CATEGORY:
			var rules := CaloricCalculator.get_caloric_source_rules(candidate_name)
			if rules == null or int(rules.category) != criterion_category:
				continue
		if _resource_gatherable(candidate_name):
			result.append(candidate_name)
	return result


# Stesso risultato di allowed_names_for, partendo dai nomi già passati da order_gatherable_names.
static func _allowed_names_in_area(area: WorkArea, gatherable: Array[String]) -> Array[String]:
	var result: Array[String] = []
	if area == null or not area.enabled_jobs.has(HAUL_JOB):
		return result
	for candidate_name in gatherable:
		if _area_filter_accepts(area, candidate_name):
			result.append(candidate_name)
	return result


# Risorse tra `names` di cui almeno un'unità entra ancora nello zaino: spazio libero sufficiente e, per una varietà
# non ancora trasportata, varietà sotto HumanIndividual.MAX_CARRIED_VARIETIES. Vuoto = zaino "pieno" per l'ordine.
static func fitting_names(individual: HumanIndividual, names: Array[String]) -> Array[String]:
	var result: Array[String] = []
	var free_space: float = individual.max_carry_capacity - individual.get_carried_space()
	var at_variety_cap: bool = individual.carried_resources.size() >= HumanIndividual.MAX_CARRIED_VARIETIES
	for candidate_name in names:
		var rules := CaloricCalculator.get_caloric_source_rules(candidate_name)
		if rules == null or rules.space_per_unit <= 0.0:
			continue
		if at_variety_cap and not individual.carried_resources.has(candidate_name):
			continue
		if int(floor(free_space / rules.space_per_unit + FoodSelectionService.UNIT_FIT_EPSILON)) <= 0:
			continue
		result.append(candidate_name)
	return result


# Offset (in microcelle) della macrocella `macro_coords` rispetto alla home dell'individuo: le posizioni
# dell'individuo sono locali alla home.
static func macro_offset_for(individual: HumanIndividual, macro_coords: Vector2i) -> Vector2:
	return Vector2(macro_coords - individual.home_macro_coords) * World.WIDTH


# Stessa regola di PathfindingService.reachability_for: regioni della sola macrocella home; fuori di lì true.
static func is_cell_reachable(individual: HumanIndividual, macro_coords: Vector2i, cell: Vector2i) -> bool:
	if macro_coords != individual.home_macro_coords:
		return true
	var live_cell := PathfindingService.get_live_cell(macro_coords)
	var from := Vector2i(floori(individual.position.x), floori(individual.position.y))
	return PathfindingService.is_reachable(live_cell, from, cell)


# Quanti pipottini stanno raccogliendo (Task in corso) in ciascuna WorkArea: {area_id: conteggio}, `exclude` escluso.
# Un solo giro sui pipottini per tutta la scelta della zona (2026-12-06, scatti: il fattore di affollamento rifaceva il
# giro su tutti i pipottini per ogni zona, zone × persone a ogni scelta).
static func gatherers_by_area(exclude: HumanIndividual = null) -> Dictionary:
	var counts: Dictionary = {}
	for other in GameSettings.active_human_individuals:
		if other == null or other == exclude or other.current_task == null or other.current_task.is_finished():
			continue
		var area_id := get_work_area_id(get_zone(other.current_task.context))
		counts[area_id] = int(counts.get(area_id, 0)) + 1
	return counts


# true se l'individuo sta raccogliendo (Task in corso) nella WorkArea `area_id`.
static func is_gathering_in(individual: HumanIndividual, area_id: int) -> bool:
	if individual == null or individual.current_task == null or individual.current_task.is_finished():
		return false
	return get_work_area_id(get_zone(individual.current_task.context)) == area_id


# Cella verso cui l'individuo sta andando a raccogliere nella WorkArea `area_id` (primo PickUp dal passo corrente in
# poi), null se nessuna.
static func heading_cell(individual: HumanIndividual, area_id: int) -> Variant:
	if not is_gathering_in(individual, area_id):
		return null
	var task: Task = individual.current_task
	for i in range(task.current_step_index, task.steps.size()):
		if task.steps[i] is PickUpAction:
			return (task.steps[i] as PickUpAction).target_position
	return null


# Cella di raccolta nella WorkArea per `individual`: celle raggiungibili con qualcosa tra `names`; distanza dalla
# posizione attuale, + HEADING_CELL_DISTANCE_PENALTY per ogni altro pipottino della stessa zona diretto lì; a caso tra
# le migliori CELL_CHOICE_TOP_COUNT. null se nessuna.
static func find_work_area_target_cell(area: WorkArea, macro_state: MacroCellState, names: Array[String], individual: HumanIndividual) -> Variant:
	if area == null or macro_state == null or names.is_empty():
		return null
	var headed: Dictionary = {}
	for other in GameSettings.active_human_individuals:
		if other == individual:
			continue
		var other_cell: Variant = heading_cell(other, area.id)
		if other_cell != null:
			headed[other_cell] = int(headed.get(other_cell, 0)) + 1
	if GATHER_CELL_BY_CALORIES_ENABLED:
		var foods := _foods_by_density(names)
		if not foods.is_empty():
			return _find_cell_by_calories(area, macro_state, names, individual, headed, foods)
	var offset := macro_offset_for(individual, area.macro_coords)
	var scored: Array = []
	for y in range(area.rect.position.y, area.rect.end.y):
		for x in range(area.rect.position.x, area.rect.end.x):
			var cell := Vector2i(x, y)
			if not PickUpAction.has_candidates_at(macro_state, cell, PickUpAction.SourceKind.TERRAIN, PickUpAction.CriterionKind.ALL, -1, names):
				continue
			if not is_cell_reachable(individual, area.macro_coords, cell):
				continue
			var distance := individual.position.distance_to(Vector2(cell) + Vector2(0.5, 0.5) + offset)
			distance += HEADING_CELL_DISTANCE_PENALTY * float(headed.get(cell, 0))
			scored.append({"cell": cell, "distance": distance})
	if scored.is_empty():
		return null
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["distance"]) < float(b["distance"]))
	return scored[randi() % mini(CELL_CHOICE_TOP_COUNT, scored.size())]["cell"]


# Cibi tra `names` (categoria FOOD, calorie e spazio > 0), per calorie/spazio decrescente come il piano del PickUp
# (FoodSelectionService.is_denser_food_first): [{"name", "space", "calories"}, ...]. Vuoto = nessun cibo.
static func _foods_by_density(names: Array[String]) -> Array:
	var foods: Array = []
	for candidate_name in names:
		var rules := CaloricCalculator.get_caloric_source_rules(candidate_name)
		if rules == null or int(rules.category) != int(SecondaryResourceTypes.Category.FOOD):
			continue
		if rules.space_per_unit <= 0.0 or rules.calories_per_unit <= 0.0:
			continue
		foods.append({"name": candidate_name, "space": rules.space_per_unit, "calories": rules.calories_per_unit})
	foods.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return FoodSelectionService.is_denser_food_first(
			float(a["calories"]) / float(a["space"]), String(a["name"]), float(b["calories"]) / float(b["space"]), String(b["name"])
		)
	)
	return foods


# Scelta della cella per calorie (vedi GATHER_CELL_BY_CALORIES_ENABLED): le stesse celle di find_work_area_target_cell
# (lette dalla memoria _area_cell_totals, raggiungibili), punteggio = calorie che entrano / (distanza + penalità +
# CELL_CALORIE_DISTANCE_OFFSET); a parità la più vicina. Una cella con solo non-cibo vale 0 (il PickUp mette comunque il
# cibo prima). A caso tra le migliori CELL_CHOICE_TOP_COUNT.
static func _find_cell_by_calories(
	area: WorkArea, macro_state: MacroCellState, names: Array[String], individual: HumanIndividual, headed: Dictionary, foods: Array
) -> Variant:
	var offset := macro_offset_for(individual, area.macro_coords)
	var free_space: float = individual.max_carry_capacity - individual.get_carried_space()
	var scored: Array = []
	for entry in _area_cell_totals(area, macro_state, names):
		var cell: Vector2i = entry[0]
		if not is_cell_reachable(individual, area.macro_coords, cell):
			continue
		var by_name: Dictionary = entry[2]
		var room := free_space
		var calories := 0.0
		for food in foods:
			var units := int(by_name.get(food["name"], 0))
			if units <= 0:
				continue
			var space := float(food["space"])
			var take := mini(units, int(floor(room / space + FoodSelectionService.UNIT_FIT_EPSILON)))
			if take <= 0:
				continue
			calories += float(take) * float(food["calories"])
			room -= float(take) * space
		var distance := individual.position.distance_to(Vector2(cell) + Vector2(0.5, 0.5) + offset)
		distance += HEADING_CELL_DISTANCE_PENALTY * float(headed.get(cell, 0))
		scored.append({"cell": cell, "distance": distance, "score": calories / (distance + CELL_CALORIE_DISTANCE_OFFSET)})
	if scored.is_empty():
		return null
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a["score"]), float(b["score"])):
			return float(a["score"]) > float(b["score"])
		return float(a["distance"]) < float(b["distance"])
	)
	return scored[randi() % mini(CELL_CHOICE_TOP_COUNT, scored.size())]["cell"]


# Unità disponibili di `names` nelle celle della WorkArea (solo quelle raggiungibili da `individual`, se passato).
static func count_available(area: WorkArea, macro_state: MacroCellState, names: Array[String], individual: HumanIndividual = null) -> int:
	if area == null or macro_state == null or names.is_empty():
		return 0
	var total := 0
	for entry in _area_cell_totals(area, macro_state, names):
		if individual == null or is_cell_reachable(individual, area.macro_coords, entry[0]):
			total += int(entry[1])
	return total


# true se count_available sarebbe > 0, fermandosi alla prima cella buona (2026-10-18, scatti: la lista dei lavori lo
# chiedeva più volte per fotogramma, ognuna scorrendo tutta la zona).
static func has_available_in_area(area: WorkArea, macro_state: MacroCellState, names: Array[String], individual: HumanIndividual = null) -> bool:
	if area == null or macro_state == null or names.is_empty():
		return false
	for entry in _area_cell_totals(area, macro_state, names):
		if individual == null or is_cell_reachable(individual, area.macro_coords, entry[0]):
			return true
	return false


# Celle della WorkArea con qualcosa tra `names`: [[cell, unità, {nome: unità > 0}], ...]; la raggiungibilità, che dipende dal pipottino,
# resta fuori. Tenute in memoria (2026-10-19 per fotogramma; 2026-10-22 tra un fotogramma e l'altro, scatti: la prima
# scansione di ogni fotogramma costava ~40 ms, ~6000 letture) finché: non passano CELL_TOTALS_MAX_AGE_MSEC, non cambia
# il giorno e nessuno raccoglie da terra (TerrainScatteredResourceService.consume_revision). Gli altri cambiamenti della
# disponibilità (consumo degli animali, stagioni, cantieri...) arrivano entro la durata massima; la raccolta vera
# ricontrolla comunque la disponibilità sul posto.
const CELL_TOTALS_MAX_AGE_MSEC := 2000
const CELL_TOTALS_CACHE_MAX := 256
static var _cell_totals_cache: Dictionary = {}


static func _area_cell_totals(area: WorkArea, macro_state: MacroCellState, names: Array[String]) -> Array:
	var now_msec := Time.get_ticks_msec()
	var day := GameSettings.active_game_data.get_absolute_day() if GameSettings.active_game_data != null else -1
	var revision := TerrainScatteredResourceService.consume_revision
	var cache_key := [area.id, area.macro_coords, area.rect, names]
	var cached: Variant = _cell_totals_cache.get(cache_key)
	if cached != null and now_msec - int(cached["time"]) < CELL_TOTALS_MAX_AGE_MSEC \
			and int(cached["day"]) == day and int(cached["revision"]) == revision:
		return cached["result"]
	if _cell_totals_cache.size() >= CELL_TOTALS_CACHE_MAX:
		_cell_totals_cache.clear()
	var result: Array = []
	for y in range(area.rect.position.y, area.rect.end.y):
		for x in range(area.rect.position.x, area.rect.end.x):
			var cell := Vector2i(x, y)
			var cell_total := 0
			var by_name: Dictionary = {}
			for candidate_name in names:
				var units := maxi(PickUpAction.get_source_available_at(macro_state, cell, PickUpAction.SourceKind.TERRAIN, candidate_name), 0)
				if units > 0:
					cell_total += units
					by_name[candidate_name] = units
			if cell_total > 0:
				result.append([cell, cell_total, by_name])
	_cell_totals_cache[cache_key] = {"result": result, "time": now_msec, "day": day, "revision": revision}
	return result


# true se nella WorkArea c'è ancora qualcosa tra `names` (controllo della ripetizione).
static func work_area_has_available(area: WorkArea, macro_state: MacroCellState, names: Array[String]) -> bool:
	if area == null or macro_state == null or names.is_empty():
		return false
	for y in range(area.rect.position.y, area.rect.end.y):
		for x in range(area.rect.position.x, area.rect.end.x):
			if PickUpAction.has_candidates_at(macro_state, Vector2i(x, y), PickUpAction.SourceKind.TERRAIN, PickUpAction.CriterionKind.ALL, -1, names):
				return true
	return false


# Scelta automatica della zona per un ordine di raccolta: valide le WorkArea con raccolta abilitata, intersezione dei
# filtri non vuota e qualcosa di raggiungibile da raccogliere; punteggio = disponibile / (distanza pipottino–centro
# zona + ZONE_DISTANCE_OFFSET) × ZONE_CROWDING_FACTOR per ogni altro pipottino che già raccoglie lì. null se nessuna.
# Tenuta per il fotogramma in corso, per pipottino e scelta dell'ordine (2026-10-22, scatti: il coordinatore valutava lo
# stesso pipottino per ogni ordine di raccolta, rifacendo ogni volta conteggi e raggiungibilità cella per cella).
static var _chosen_area_cache: Dictionary = {}
static var _chosen_area_frame: int = -1


static func choose_work_area(
	game_data: GameData, world: World, individual: HumanIndividual, criterion_kind: int, criterion_category: int, resource_name: String
) -> WorkArea:
	if game_data == null or world == null or individual == null:
		return null
	var frame := Engine.get_process_frames()
	if frame != _chosen_area_frame:
		_chosen_area_cache.clear()
		_chosen_area_frame = frame
	var cache_key := [individual.get_instance_id(), criterion_kind, criterion_category, resource_name]
	if not _chosen_area_cache.has(cache_key):
		_chosen_area_cache[cache_key] = _choose_work_area(game_data, world, individual, criterion_kind, criterion_category, resource_name)
	return _chosen_area_cache[cache_key]


static func _choose_work_area(
	game_data: GameData, world: World, individual: HumanIndividual, criterion_kind: int, criterion_category: int, resource_name: String
) -> WorkArea:
	var best: WorkArea = null
	var best_score := -1.0
	var area_names: Array = []
	var by_calories := GATHER_ZONE_BY_CALORIES_ENABLED
	var gatherable := order_gatherable_names(criterion_kind, criterion_category, resource_name)
	var food_names := _food_name_set(gatherable)
	for area in game_data.work_areas:
		var area_allowed := _allowed_names_in_area(area, gatherable)
		if area_allowed.is_empty():
			continue
		if by_calories and not _all_in_set(area_allowed, food_names):
			by_calories = false
		area_names.append([area, area_allowed])
	var gatherers := gatherers_by_area(individual)
	for pair in area_names:
		var area: WorkArea = pair[0]
		var names: Array[String] = pair[1]
		var macro_state := world.get_cell_state_at(area.macro_coords.x, area.macro_coords.y)
		var available := _zone_calories(area, macro_state, names, individual) if by_calories \
			else count_available(area, macro_state, names, individual)
		if available <= 0:
			continue
		var center := Vector2(area.rect.position) + Vector2(area.rect.size) * 0.5 + macro_offset_for(individual, area.macro_coords)
		var score := float(available) / (individual.position.distance_to(center) + ZONE_DISTANCE_OFFSET)
		score *= pow(ZONE_CROWDING_FACTOR, int(gatherers.get(area.id, 0)))
		if score > best_score:
			best_score = score
			best = area
	return best


# Zona di raccolta scelta dall'ordine del cassetto (2026-10-24, assegnatore fase 3 — DrawerOrderTargetService): come
# _choose_work_area ma da un punto (`origin_macro`/`origin_pos`, il punto di assegnazione) e senza pipottino, quindi
# senza raggiungibilità per cella; solo macrocelle vive.
# Conteggio con tetto (2026-10-24, richiesta utente — scatti alla prima scelta di un ordine di raccolta nuovo, ~30 ms
# contando tutte le celle di tutte le zone): le zone si guardano dalla più vicina, il disponibile si conta fino a
# ZONE_CHOICE_AVAILABLE_CAP (oltre, due zone valgono uguale e vince la più vicina o meno affollata) e una zona che neanche
# col tetto batterebbe la migliore trovata non si conta.
const ZONE_CHOICE_AVAILABLE_CAP := 100


static func choose_work_area_from(
	game_data: GameData, world: World, live_cells: Dictionary, origin_macro: Vector2i, origin_pos: Vector2,
	criterion_kind: int, criterion_category: int, resource_name: String
) -> WorkArea:
	var timing := JobBoardTimingService.is_enabled() # TEMPORANEO misura bacheca: preparazione delle zone di raccolta
	var started := JobBoardTimingService.now() if timing else 0
	var candidates: Array = []
	var gatherers := gatherers_by_area()
	var gatherable := order_gatherable_names(criterion_kind, criterion_category, resource_name)
	var food_names := _food_name_set(gatherable)
	for area in game_data.work_areas:
		if not live_cells.has(area.macro_coords):
			continue
		var names := _allowed_names_in_area(area, gatherable)
		if names.is_empty():
			continue
		var center := Vector2(area.rect.position) + Vector2(area.rect.size) * 0.5 + Vector2(area.macro_coords - origin_macro) * World.WIDTH
		var factor := 1.0 / (origin_pos.distance_to(center) + ZONE_DISTANCE_OFFSET)
		factor *= pow(ZONE_CROWDING_FACTOR, int(gatherers.get(area.id, 0)))
		candidates.append({"area": area, "names": names, "factor": factor})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["factor"]) > float(b["factor"]))
	var by_calories := GATHER_ZONE_BY_CALORIES_ENABLED and not candidates.is_empty()
	for candidate in candidates:
		if by_calories and not _all_in_set(candidate["names"], food_names):
			by_calories = false
	var cap := ZONE_CHOICE_CALORIE_CAP if by_calories else ZONE_CHOICE_AVAILABLE_CAP
	if timing: # TEMPORANEO misura bacheca
		JobBoardTimingService.add("zona gather: preparazione", started)
	var best: WorkArea = null
	var best_score := -1.0
	for candidate in candidates:
		var factor := float(candidate["factor"])
		if cap * factor <= best_score:
			break
		var area: WorkArea = candidate["area"]
		var macro_state := world.get_cell_state_at(area.macro_coords.x, area.macro_coords.y)
		var available := _count_zone_capped(area, macro_state, candidate["names"], cap, by_calories)
		if available <= 0:
			continue
		var score := available * factor
		if score > best_score:
			best_score = score
			best = area
	return best


# --- Scelta della zona per calorie (GATHER_ZONE_BY_CALORIES_ENABLED) ---

# Nomi di `names` che sono cibo con calorie (stessa regola di _foods_by_density): una zona sceglie per calorie solo se
# tutti i suoi nomi ci sono (_all_in_set), senza ricalcolare zona per zona.
static func _food_name_set(names: Array[String]) -> Dictionary:
	var result: Dictionary = {}
	for food in _foods_by_density(names):
		result[food["name"]] = true
	return result


static func _all_in_set(names: Array, name_set: Dictionary) -> bool:
	if names.is_empty():
		return false
	for candidate_name in names:
		if not name_set.has(candidate_name):
			return false
	return true


static func _calories_by_name(names: Array[String]) -> Dictionary:
	var result: Dictionary = {}
	for food in _foods_by_density(names):
		result[food["name"]] = float(food["calories"])
	return result


# Calorie di `names` nelle celle della zona raggiungibili da `individual` (dalla memoria _area_cell_totals, come
# count_available), fino a ZONE_CHOICE_CALORIE_CAP.
static func _zone_calories(area: WorkArea, macro_state: MacroCellState, names: Array[String], individual: HumanIndividual) -> int:
	if area == null or macro_state == null or names.is_empty():
		return 0
	var calories_by_name := _calories_by_name(names)
	var total := 0.0
	for entry in _area_cell_totals(area, macro_state, names):
		if individual != null and not is_cell_reachable(individual, area.macro_coords, entry[0]):
			continue
		var by_name: Dictionary = entry[2]
		for candidate_name in by_name:
			total += float(by_name[candidate_name]) * float(calories_by_name.get(candidate_name, 0.0))
		if total >= ZONE_CHOICE_CALORIE_CAP:
			return ZONE_CHOICE_CALORIE_CAP
	return int(total)


# Conto con tetto tenuto in memoria (2026-12-05, richiesta utente — picchi di ~70 ms: ogni ordine di raccolta automatico
# rileggeva le stesse zone, e una zona povera, che non arriva mai al tetto, si legge tutta; un ordine senza zona riprova
# ogni RETRY_MSEC e rifaceva la stessa scansione). Stessa regola di _area_cell_totals: vale finché non passano
# CELL_TOTALS_MAX_AGE_MSEC, non cambia il giorno e nessuno raccoglie da terra (consume_revision).
static var _zone_count_cache: Dictionary = {}


static func _count_zone_capped(area: WorkArea, macro_state: MacroCellState, names: Array[String], cap: int, by_calories: bool) -> int:
	var now_msec := Time.get_ticks_msec()
	var day := GameSettings.active_game_data.get_absolute_day() if GameSettings.active_game_data != null else -1
	var revision := TerrainScatteredResourceService.consume_revision
	var cache_key := [area.id, area.macro_coords, area.rect, names, cap, by_calories]
	var cached: Variant = _zone_count_cache.get(cache_key)
	if cached != null and now_msec - int(cached["time"]) < CELL_TOTALS_MAX_AGE_MSEC \
			and int(cached["day"]) == day and int(cached["revision"]) == revision:
		if JobBoardTimingService.is_enabled(): # TEMPORANEO misura bacheca: conto dalla memoria
			JobBoardTimingService.count("zona gather: conto dalla memoria")
		return int(cached["result"])
	if _zone_count_cache.size() >= CELL_TOTALS_CACHE_MAX:
		_zone_count_cache.clear()
	var timing := JobBoardTimingService.is_enabled() # TEMPORANEO misura bacheca: conto rifatto, col motivo
	var started := JobBoardTimingService.now() if timing else 0
	var result := _count_calories_capped(area, macro_state, names, cap) if by_calories \
		else _count_available_capped(area, macro_state, names, cap)
	if timing:
		var reason := "nuovo" if cached == null else ("raccolta da terra" if int(cached["revision"]) != revision \
			else ("giorno" if int(cached["day"]) != day else "scaduto"))
		JobBoardTimingService.add("zona gather: conto rifatto (%s)" % reason, started)
		JobBoardTimingService.count("zona gather: letta %s" % ("fino al tetto" if result >= cap else "per intero"))
	_zone_count_cache[cache_key] = {"result": result, "time": now_msec, "day": day, "revision": revision}
	return result


# Calorie di `names` nella zona, lette direttamente e fermandosi a `cap` (come _count_available_capped).
static func _count_calories_capped(area: WorkArea, macro_state: MacroCellState, names: Array[String], cap: int) -> int:
	if macro_state == null:
		return 0
	var calories_by_name := _calories_by_name(names)
	var total := 0.0
	for candidate_name in names:
		var calories := float(calories_by_name.get(candidate_name, 0.0))
		if calories <= 0.0:
			continue
		for cell in _zone_positions_for(area, macro_state, candidate_name):
			var units := maxi(PickUpAction.get_source_available_at(macro_state, cell, PickUpAction.SourceKind.TERRAIN, candidate_name), 0)
			total += float(units) * calories
			if total >= cap:
				return cap
	return int(total)


# Unità di `names` nella zona, lette direttamente e fermandosi a `cap`.
static func _count_available_capped(area: WorkArea, macro_state: MacroCellState, names: Array[String], cap: int) -> int:
	if macro_state == null:
		return 0
	var total := 0
	for candidate_name in names:
		for cell in _zone_positions_for(area, macro_state, candidate_name):
			total += maxi(PickUpAction.get_source_available_at(macro_state, cell, PickUpAction.SourceKind.TERRAIN, candidate_name), 0)
			if total >= cap:
				return cap
	return total


# Posizioni della zona dove `resource_name` può esserci (2026-12-05, richiesta utente — picchi del conto delle zone: si
# leggevano tutte le ~1100 celle del rettangolo per ogni risorsa, quasi tutte vuote). Per le risorse a lotti solo le
# posizioni con un lotto (lot_capacity_cache) o con unità in più (lot_registry negativo) dentro la zona; la disponibilità
# vera la dà sempre get_available (blocco per idea, stagione, freschezza). Tutto il rettangolo quando i lotti non sono
# ancora calcolati (sassi: li calcola la prima get_available), sono più delle celle della zona (erba fitta), o la risorsa
# non è a lotti (scorte di frutta).
static func _zone_positions_for(area: WorkArea, macro_state: MacroCellState, resource_name: String) -> Array:
	var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	var capacities: Dictionary = macro_state.lot_capacity_cache.get(resource_name, {})
	var registry: Dictionary = macro_state.lot_registry.get(resource_name, {})
	var area_cells := area.rect.size.x * area.rect.size.y
	if rules == null or rules.lot_source == SecondaryResourceTypes.LotSource.NONE \
			or not macro_state.lot_capacity_cache.has(resource_name) or capacities.size() + registry.size() >= area_cells:
		var all_cells: Array = []
		for y in range(area.rect.position.y, area.rect.end.y):
			for x in range(area.rect.position.x, area.rect.end.x):
				all_cells.append(Vector2i(x, y))
		return all_cells
	var positions: Array = []
	for position in capacities:
		if int(capacities[position]) > 0 and area.rect.has_point(position):
			positions.append(position)
	for position in registry:
		if int(registry[position]) < 0 and int(capacities.get(position, 0)) <= 0 and area.rect.has_point(position):
			positions.append(position)
	return positions


# Prima cella della zona con qualcosa tra `names` (null se nessuna), per la raggiungibilità dell'ordine del cassetto.
# Letta direttamente e fermandosi alla prima (2026-10-24, richiesta utente — scatti della lista del cassetto: prima rifaceva
# tutto _area_cell_totals, la cui memoria scade ogni CELL_TOTALS_MAX_AGE_MSEC e a ogni raccolta da terra); stesso ordine
# di scansione, quindi la stessa cella di prima.
# Con `live_cell` (2026-11-13, richiesta utente — sassi sotto ostacoli: ordine fermo per sempre) salta le celle a cui non ci
# si può avvicinare (PathfindingService.is_approachable).
static func first_available_cell(area: WorkArea, macro_state: MacroCellState, names: Array[String],
		live_cell: LiveMacroCell = null) -> Variant:
	if area == null or macro_state == null or names.is_empty():
		return null
	for y in range(area.rect.position.y, area.rect.end.y):
		for x in range(area.rect.position.x, area.rect.end.x):
			var cell := Vector2i(x, y)
			if _cell_has_any(macro_state, cell, names) and (live_cell == null or PathfindingService.is_approachable(live_cell, cell)):
				return cell
	return null


# true se la cella `cell` della zona ha ancora qualcosa tra `names` (letta direttamente, solo quella cella).
# Con `live_cell` (2026-11-13) anche avvicinabile, come in first_available_cell.
static func is_cell_available(area: WorkArea, macro_state: MacroCellState, names: Array[String], cell: Vector2i,
		live_cell: LiveMacroCell = null) -> bool:
	if area == null or macro_state == null or names.is_empty() or not area.rect.has_point(cell):
		return false
	return _cell_has_any(macro_state, cell, names) and (live_cell == null or PathfindingService.is_approachable(live_cell, cell))


static func _cell_has_any(macro_state: MacroCellState, cell: Vector2i, names: Array[String]) -> bool:
	for candidate_name in names:
		if PickUpAction.get_source_available_at(macro_state, cell, PickUpAction.SourceKind.TERRAIN, candidate_name) > 0:
			return true
	return false


# true se esiste almeno una WorkArea con la raccolta abilitata che accetta almeno una risorsa raccoglibile da terra
# (bottone "Raccogli" della barra comandi): col limite "solo cibo" una zona che filtra solo non-cibo non conta.
static func has_haul_work_area(game_data: GameData) -> bool:
	if game_data == null:
		return false
	for area in game_data.work_areas:
		if not area.enabled_jobs.has(HAUL_JOB):
			continue
		for resource_name in _list_pickable_names():
			if work_area_accepts(area, resource_name):
				return true
	return false


# Risorse raccoglibili da terra (TerrainScatteredResourceService.is_pickable), lette una volta per sessione: il catalogo
# delle .tres non cambia e has_haul_work_area gira ad ogni frame (GameScene._sync_command_bar), mentre
# list_secondary_resource_names scansiona la cartella.
static var _pickable_names_cache: Array[String] = []
static var _pickable_names_loaded: bool = false


static func _list_pickable_names() -> Array[String]:
	if not _pickable_names_loaded:
		_pickable_names_loaded = true
		for resource_name in CaloricCalculator.list_secondary_resource_names():
			if TerrainScatteredResourceService.is_pickable(resource_name):
				_pickable_names_cache.append(resource_name)
	return _pickable_names_cache


# Risorse raccoglibili nelle WorkArea con la raccolta abilitata, per il dialog di scelta: una voce per risorsa con la
# quantità totale nelle zone che la accettano ({"resource_name", "category", "quantity", "source_kind"}).
static func list_work_area_resources(game_data: GameData, world: World) -> Array:
	var entries: Array = []
	if game_data == null or world == null:
		return entries
	var totals: Dictionary = {}
	var catalog := CaloricCalculator.list_secondary_resource_names()
	for area in game_data.work_areas:
		if not area.enabled_jobs.has(HAUL_JOB):
			continue
		var macro_state := world.get_cell_state_at(area.macro_coords.x, area.macro_coords.y)
		for candidate_name in catalog:
			if not work_area_accepts(area, candidate_name):
				continue
			var single: Array[String] = [candidate_name]
			var quantity := count_available(area, macro_state, single)
			if quantity > 0:
				totals[candidate_name] = int(totals.get(candidate_name, 0)) + quantity
	for candidate_name in totals.keys():
		var rules := CaloricCalculator.get_caloric_source_rules(candidate_name)
		entries.append({
			"resource_name": candidate_name,
			"category": int(rules.category) if rules != null else int(SecondaryResourceTypes.Category.FOOD),
			"quantity": int(totals[candidate_name]),
			"source_kind": PickUpAction.SourceKind.TERRAIN,
		})
	return entries
