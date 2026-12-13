class_name ExtractionSourceService
extends RefCounted

# Fonti dell'estrazione (2026-11-04, richiesta utente — Vasellame, passo 3: generalizzare la Quarry). QuarryAction non sa
# cosa sta scavando: chiede qui quanto resta nel bersaglio, cosa si ottiene e dove sta il lavoro già fatto. Una fonte nuova
# aggiunge la sua costante e un caso in ogni funzione. Stateless, funzioni statiche.

const SOURCE_ROCK := "rock"
const SOURCE_CLAY := "clay"
# Fieno (2026-11-29, richiesta utente — Falcia, sul modello di Taglia/Estrai): un lotto d'erba (GRASS_PATCH di hay.tres)
# falciato col falcetto, tutto in una volta (un taglio l'anno, d'estate). Non è una scelta di "Estrai": ha il suo lavoro
# di zona ("mow"), il suo ordine (DrawerOrderService.TYPE_MOW), il suo attrezzo e la sua skill (tool_category, skill_key).
const SOURCE_HAY := "hay"
const HAY_RESOURCE_NAME := "hay"
# Fonti di "Estrai" (scelta dello strato, risorsa -> fonte per il magazzino): il fieno no.
const QUARRY_SOURCES: Array[String] = [SOURCE_ROCK, SOURCE_CLAY]


# Risorsa che si ottiene dalla fonte.
static func get_resource_name(source: String) -> String:
	match source:
		SOURCE_ROCK:
			var rules := ResourceCalculator.get_density_rules(GameTypes.WorldObjectType.ROCK)
			return rules.extraction_yield_resource_name if rules != null else ""
		SOURCE_CLAY:
			return ClayDepositService.RESOURCE_NAME
		SOURCE_HAY:
			return HAY_RESOURCE_NAME
	push_error("ExtractionSourceService.get_resource_name: fonte sconosciuta '%s'." % source)
	return ""


# Fonte da cui si ottiene `resource_name`; "" se non si estrae.
static func source_for_resource(resource_name: String) -> String:
	for source: String in QUARRY_SOURCES:
		if get_resource_name(source) == resource_name:
			return source
	return ""


# Unità di un'estrazione piena; 0 se la fonte non si estrae.
static func units_per_extraction(source: String) -> int:
	match source:
		SOURCE_ROCK:
			var rules := ResourceCalculator.get_density_rules(GameTypes.WorldObjectType.ROCK)
			return maxi(rules.extraction_units_per_extraction, 0) if rules != null and rules.extraction_yield_resource_name != "" else 0
		SOURCE_CLAY:
			return ClayDepositService.UNITS_PER_EXTRACTION
		SOURCE_HAY:
			var hay_rules := CaloricCalculator.get_caloric_source_rules(HAY_RESOURCE_NAME)
			return hay_rules.patch_capacity_max if hay_rules != null else 0
	return 0


# Voci per ResourceChoiceRows: una per ogni fonte conosciuta.
static func list_source_choices() -> Array[Dictionary]:
	var choices: Array[Dictionary] = []
	for source in list_known_sources():
		var resource_name := get_resource_name(source)
		choices.append({"id": source, "text": IconRegistry.get_resource_display_name(resource_name), "resource_name": resource_name})
	return choices


# Fonti già conosciute: la risorsa non è bloccata da un'idea non ancora scoperta.
static func list_known_sources() -> Array[String]:
	var sources: Array[String] = []
	for source: String in QUARRY_SOURCES:
		if not TerrainScatteredResourceService.is_resource_locked(get_resource_name(source)):
			sources.append(source)
	return sources


# Quanto resta nel bersaglio (0 = esaurito, o nessun bersaglio in quella posizione).
# Roccia dipinta (2026-12-13): una roccia di un affioramento dipinto non ha nulla da estrarre (RockOutcropService).
static func get_remaining(source: String, macro_state: MacroCellState, position: Vector2i) -> int:
	match source:
		SOURCE_ROCK:
			if RockOutcropService.is_outcrop_rock(macro_state, position):
				return 0
			return RockStoneService.get_remaining_stone(macro_state, position)
		SOURCE_CLAY:
			return ClayDepositService.get_remaining(macro_state, position)
		SOURCE_HAY:
			# Quello che il lotto ha adesso: 0 fuori estate, già falciato o senza l'idea che lo fa conoscere.
			return TerrainScatteredResourceService.get_available(macro_state, HAY_RESOURCE_NAME, position) if macro_state != null else 0
	push_error("ExtractionSourceService.get_remaining: fonte sconosciuta '%s'." % source)
	return 0


# Estrae dal bersaglio: {"resource_name", "quantity"}, {} se non si ottiene nulla.
static func extract(source: String, macro_state: MacroCellState, position: Vector2i) -> Dictionary:
	match source:
		SOURCE_ROCK:
			if RockOutcropService.is_outcrop_rock(macro_state, position):
				return {}
			return RockStoneService.extract(macro_state, position)
		SOURCE_CLAY:
			return ClayDepositService.extract(macro_state, position)
		SOURCE_HAY:
			# Tutto il lotto in una volta (100): segnato come raccolto nel registro dei lotti, torna pieno all'estate dopo
			# (LotCapacityService.reset_all_lot_harvests_on_season_start).
			var quantity := get_remaining(SOURCE_HAY, macro_state, position)
			if quantity <= 0:
				return {}
			TerrainScatteredResourceService.consume(macro_state, HAY_RESOURCE_NAME, position, quantity)
			return {"resource_name": HAY_RESOURCE_NAME, "quantity": quantity}
	push_error("ExtractionSourceService.extract: fonte sconosciuta '%s'." % source)
	return {}


# Chiave del lavoro già fatto in MacroCellState.cut_work_progress.
static func progress_key(source: String, position: Vector2i) -> String:
	match source:
		SOURCE_ROCK:
			return CutAction.progress_key(GameTypes.WorldObjectType.ROCK, Vector3i(position.x, position.y, 0))
		SOURCE_CLAY:
			return "clay|%d|%d" % [position.x, position.y]
		SOURCE_HAY:
			return "hay|%d|%d" % [position.x, position.y]
	push_error("ExtractionSourceService.progress_key: fonte sconosciuta '%s'." % source)
	return ""


# Attrezzo del lavoro: piccone per pietra e argilla, falcetto per il fieno.
static func tool_category(source: String) -> TaskTypes.ToolCategory:
	return TaskTypes.ToolCategory.REAPING if source == SOURCE_HAY else TaskTypes.ToolCategory.DIGGING


# Chiave della skill e dei rischi (skill_action_effects.tres, action_injury_risks.tres): "reap" (Agricoltura, come la
# Mietitura) per il fieno, "quarry" per il resto.
static func skill_key(source: String) -> String:
	return "reap" if source == SOURCE_HAY else "quarry"


# Lavoro di zona che dà i bersagli della fonte (WorkAreaTypes.JOBS).
static func work_area_job(source: String) -> String:
	return "mow" if source == SOURCE_HAY else "quarry"


# Nome della task (etichetta "Falciatura (Zona 1)", consegna del mucchio, icona della riga).
static func task_name(source: String) -> String:
	return "task_mow_name" if source == SOURCE_HAY else "task_quarry_name"
