class_name ClearOrderService
extends RefCounted

# Sgombero di una microcella (2026-11-15, richiesta utente — "Rimuovi tutto" dal pannello della microcella, doppio clic):
# un ordine al villaggio, non a un pipottino. La microcella segnata (GameData.clear_orders) fa nascere nella lista dei
# lavori un lavoro ogni CHUNK piante (ClearOrderJobProvider), fino a MAX_WORKERS persone insieme: ciascuno fa una serie
# "taglia tutto qui" da CHUNK piante (CutZoneService.make_cell_series), la stessa del cantiere nel bosco, e porta la legna
# al deposito come sempre. Più persone sulla stessa microcella tagliano piante diverse: la prenotazione è sulla pianta.
# Il segno sparisce da solo quando la microcella non ha più alberi né cespugli vivi.
# Roccia (KIND_ROCK, passo 2): un lavoro ogni CHUNK estrazioni, ciascuno una serie da CHUNK estrazioni sulla stessa roccia
# (QuarryZoneService.make_rock_series con SERIES_FLAG): più persone sulla stessa roccia sommano il lavoro (l'avanzamento
# è della roccia, MacroCellState.cut_work_progress), la prenotazione della roccia non le ferma. Piccone, come la cava.
# Stateless, funzioni statiche.

const KIND_PLANTS := "plants"
const KIND_ROCK := "rock"
# Argilla (2026-11-15, passo 3): come la roccia, serie da CHUNK scavi sul giacimento (fonte SOURCE_CLAY). Libera la
# microcella per costruirci (BuildingVerificationService, criterio 14).
const KIND_CLAY := "clay"
# Segno sulla serie di estrazione di uno sgombero: la roccia presa da altri non ferma né rifiuta (ExtractionCommandService,
# WorkFollowUpService.continue_quarry_rock_series).
const SERIES_FLAG := "clear_order"
# Piante per lavoro: una serie da tanto, poi il pipottino torna alla lista.
const CHUNK: int = 5
# Persone insieme sulla stessa microcella, al massimo (e massimo del selettore, vedi order_workers).
const MAX_WORKERS: int = 4
# Campo dell'ordine col numero di persone scelto (order_workers).
const WORKERS_KEY := "workers"
# Come il taglio del cantiere: ascia, stesse età.
const TOOL_CATEGORIES: Array = [TaskTypes.ToolCategory.CHOPPING]
const AGE_KIND := DrawerOrderService.TYPE_CUT
const ROCK_TOOL_CATEGORIES: Array = [TaskTypes.ToolCategory.DIGGING]
const ROCK_AGE_KIND := DrawerOrderService.TYPE_QUARRY


static func order_key(macro_coords: Vector2i, lot: Vector2i) -> String:
	return "%d,%d,%d,%d" % [macro_coords.x, macro_coords.y, lot.x, lot.y]


static func get_order(game_data: GameData, macro_coords: Vector2i, lot: Vector2i) -> Dictionary:
	if game_data == null:
		return {}
	return game_data.clear_orders.get(order_key(macro_coords, lot), {})


static func is_marked(game_data: GameData, macro_coords: Vector2i, lot: Vector2i) -> bool:
	return not get_order(game_data, macro_coords, lot).is_empty()


static func mark(game_data: GameData, macro_coords: Vector2i, lot: Vector2i, kind: String, workers: int = MAX_WORKERS,
		with_pebbles: bool = false) -> void:
	if game_data == null:
		return
	game_data.clear_orders[order_key(macro_coords, lot)] = make_order(macro_coords, lot, kind, workers, with_pebbles)
	game_data.clear_orders_revision += 1


# Ordine di sgombero (non ancora segnato: anche per contare le parti di un ordine possibile, vedi part_amounts).
static func make_order(macro_coords: Vector2i, lot: Vector2i, kind: String, workers: int = MAX_WORKERS, with_pebbles: bool = false) -> Dictionary:
	var order := {
		"macro_x": macro_coords.x, "macro_y": macro_coords.y, "x": lot.x, "y": lot.y, "kind": kind,
		WORKERS_KEY: clampi(workers, 1, MAX_WORKERS),
	}
	if with_pebbles and kind == KIND_ROCK:
		order[PEBBLES_KEY] = true
	return order


# Persone al massimo insieme su un ordine di sgombero (2026-12-01, richiesta utente — selettore 1-MAX_WORKERS accanto a
# "Sgombera", cambiabile anche a ordine partito). Ordini salvati prima di allora: MAX_WORKERS.
static func order_workers(order: Dictionary) -> int:
	return clampi(int(order.get(WORKERS_KEY, MAX_WORKERS)), 1, MAX_WORKERS)


# Cambia il numero di persone di un ordine già segnato. Chi sta già lavorando oltre il nuovo numero finisce la sua serie.
static func set_workers(game_data: GameData, macro_coords: Vector2i, lot: Vector2i, workers: int) -> void:
	var order := get_order(game_data, macro_coords, lot)
	if order.is_empty():
		return
	var value := clampi(workers, 1, MAX_WORKERS)
	if order_workers(order) == value:
		return
	order[WORKERS_KEY] = value
	game_data.clear_orders_revision += 1


static func unmark(game_data: GameData, macro_coords: Vector2i, lot: Vector2i) -> void:
	if game_data == null or not game_data.clear_orders.erase(order_key(macro_coords, lot)):
		return
	game_data.clear_orders_revision += 1


# --- Taglio di una pianta sola (2026-11-30, richiesta utente — "Taglia" sul clic singolo di albero o cespuglio) ---
# Ordine al villaggio come lo sgombero, ma su una pianta precisa: stesso elenco GameData.clear_orders (salvato e ridisegnato
# allo stesso modo, il segno sulla mappa è sulla sua microcella), con una chiave propria (plant_order_key, non si scontra
# con lo sgombero della stessa microcella) e due campi in più: "object_type" e "z" (terza coordinata dell'individuo).
# Un lavoro solo, nel fornitore dello sgombero ("clear_cut", ClearOrderJobProvider.collect): ascia, una pianta.
# Mai assegnabile a mano (scelta dell'utente): per una persona precisa c'è il destro col pipottino.
const KIND_PLANT := "plant"


static func plant_order_key(macro_coords: Vector2i, object_type: GameTypes.WorldObjectType, individual_key: Vector3i) -> String:
	return "p%d,%d,%d,%d,%d,%d" % [macro_coords.x, macro_coords.y, int(object_type), individual_key.x, individual_key.y, individual_key.z]


static func get_plant_order(game_data: GameData, macro_coords: Vector2i, object_type: GameTypes.WorldObjectType, individual_key: Vector3i) -> Dictionary:
	if game_data == null:
		return {}
	return game_data.clear_orders.get(plant_order_key(macro_coords, object_type, individual_key), {})


static func mark_plant(game_data: GameData, macro_coords: Vector2i, object_type: GameTypes.WorldObjectType, individual_key: Vector3i) -> void:
	if game_data == null:
		return
	game_data.clear_orders[plant_order_key(macro_coords, object_type, individual_key)] = {
		"macro_x": macro_coords.x, "macro_y": macro_coords.y, "x": individual_key.x, "y": individual_key.y,
		"kind": KIND_PLANT, "object_type": int(object_type), "z": individual_key.z,
	}
	game_data.clear_orders_revision += 1


static func unmark_plant(game_data: GameData, macro_coords: Vector2i, object_type: GameTypes.WorldObjectType, individual_key: Vector3i) -> void:
	if game_data == null or not game_data.clear_orders.erase(plant_order_key(macro_coords, object_type, individual_key)):
		return
	game_data.clear_orders_revision += 1


# Pianta di un ordine KIND_PLANT, nella forma che vuole il taglio (_assign_cut_task): macro_coords, object_type, individual_key.
static func order_plant(order: Dictionary) -> Dictionary:
	return {
		"macro_coords": order_macro(order), "object_type": int(order.get("object_type", 0)),
		"individual_key": Vector3i(int(order.get("x", 0)), int(order.get("y", 0)), int(order.get("z", 0))),
	}


# true se la pianta c'è ancora, viva, in una cella viva.
static func is_plant_alive(live_cells: Dictionary, plant: Dictionary) -> bool:
	var cell: LiveMacroCell = live_cells.get(plant["macro_coords"])
	return cell != null and cell.macro_state != null \
		and PlantCutService.is_individual_alive(cell.macro_state, plant["object_type"], plant["individual_key"])


# La pianta dell'ordine, se `worker` può tagliarla adesso: viva, non prenotata da altri, sulla microcella raggiungibile e
# senza trappola (le stesse regole di CutZoneService.list_available_plants_in_lot). {} altrimenti.
static func pick_order_plant(ctx: GameContext, worker: HumanIndividual, plant: Dictionary) -> Dictionary:
	var key: Vector3i = plant["individual_key"]
	var available := CutZoneService.list_available_plants_in_lot(ctx.live_cells, plant["macro_coords"], Vector2i(key.x, key.y),
		worker, CutZoneService.collect_reserved_plants(ctx.individuals))
	for candidate in available:
		if int(candidate["object_type"]) == int(plant["object_type"]) and candidate["individual_key"] == key:
			return candidate
	return {}


# Chi ha un taglio di questa pianta (in corso o in coda), nell'ordine di `individuals`.
static func plant_claimers(individuals: Array, plant: Dictionary) -> Array[HumanIndividual]:
	var result: Array[HumanIndividual] = []
	for member in individuals:
		var tasks: Array = member.task_queue.duplicate()
		if member.current_task != null and not member.current_task.is_finished():
			tasks.append(member.current_task)
		var holds := false
		for task in tasks:
			for step in task.steps:
				if step is CutAction:
					var cut := step as CutAction
					if cut.macro_coords == plant["macro_coords"] and int(cut.object_type) == int(plant["object_type"]) \
							and cut.individual_key == plant["individual_key"]:
						holds = true
						break
			if holds:
				break
		if holds:
			result.append(member as HumanIndividual)
	return result


static func order_macro(order: Dictionary) -> Vector2i:
	return Vector2i(int(order.get("macro_x", 0)), int(order.get("macro_y", 0)))


static func order_lot(order: Dictionary) -> Vector2i:
	return Vector2i(int(order.get("x", 0)), int(order.get("y", 0)))


# Microcelle segnate della macrocella `macro_coords`.
static func lots_in_cell(game_data: GameData, macro_coords: Vector2i) -> Array[Vector2i]:
	var lots: Array[Vector2i] = []
	if game_data == null:
		return lots
	for order in game_data.clear_orders.values():
		if order_macro(order) == macro_coords:
			lots.append(order_lot(order))
	return lots


# Alberi e cespugli vivi sulla microcella (anche quelli che qualcuno sta già tagliando). 0 se la cella non è viva.
static func count_plants(live_cells: Dictionary, macro_coords: Vector2i, lot: Vector2i) -> int:
	if not live_cells.has(macro_coords):
		return 0
	return CutZoneService.list_available_plants_in_lot(live_cells, macro_coords, lot, null, {}).size()


# true se sulla microcella c'è una roccia in piedi (cella viva). Una roccia dipinta (2026-12-13) non si sgombera.
static func is_rock_lot(live_cells: Dictionary, macro_coords: Vector2i, lot: Vector2i) -> bool:
	var cell: LiveMacroCell = live_cells.get(macro_coords)
	return cell != null and RockStoneService.is_standing_rock(cell.macro_state, lot) \
		and not RockOutcropService.is_outcrop_rock(cell.macro_state, lot)


# true se sulla microcella c'è argilla da scavare (cella viva, nessun edificio sopra).
static func is_clay_lot(live_cells: Dictionary, macro_coords: Vector2i, lot: Vector2i) -> bool:
	var cell: LiveMacroCell = live_cells.get(macro_coords)
	return cell != null and ClayDepositService.get_remaining(cell.macro_state, lot) > 0 and not QuarryZoneService.is_under_building(macro_coords, lot)


# Tipo d'ordine che la microcella avrebbe: roccia, poi argilla, poi piante ("" se niente da togliere). `whole` (sgombero
# della microcella, doppio clic, 2026-12-02): KIND_ALL se c'è qualcosa da togliere (roccia, argilla, piante o sassi).
static func kind_for_lot(live_cells: Dictionary, macro_coords: Vector2i, lot: Vector2i, whole: bool = false) -> String:
	if whole:
		var amounts := part_amounts(live_cells, make_order(macro_coords, lot, KIND_ALL))
		return KIND_ALL if total_amount(amounts) > 0 else ""
	if is_rock_lot(live_cells, macro_coords, lot):
		return KIND_ROCK
	if is_clay_lot(live_cells, macro_coords, lot):
		return KIND_CLAY
	if count_plants(live_cells, macro_coords, lot) > 0:
		return KIND_PLANTS
	return ""


# Fonte di estrazione di un ordine di roccia o d'argilla.
static func source_of(kind: String) -> String:
	return ExtractionSourceService.SOURCE_CLAY if kind == KIND_CLAY else ExtractionSourceService.SOURCE_ROCK


# Estrazioni (o scavi) che restano per esaurire la fonte della microcella. 0 se la cella non è viva o è finita.
static func count_extractions(live_cells: Dictionary, macro_coords: Vector2i, lot: Vector2i, source: String = ExtractionSourceService.SOURCE_ROCK) -> int:
	var cell: LiveMacroCell = live_cells.get(macro_coords)
	if cell == null or cell.macro_state == null:
		return 0
	return QuarryZoneService.extractions_to_deplete_source(source, cell.macro_state, lot)


# Quanto resta da togliere per un ordine del tipo `kind`: piante, estrazioni o scavi.
static func count_for(live_cells: Dictionary, macro_coords: Vector2i, lot: Vector2i, kind: String) -> int:
	if kind == KIND_PLANTS:
		return count_plants(live_cells, macro_coords, lot)
	return count_extractions(live_cells, macro_coords, lot, source_of(kind))


# Lavori per la microcella: uno ogni CHUNK piante o estrazioni, da 1 a `workers` (le persone scelte per l'ordine).
static func jobs_for(amount: int, workers: int = MAX_WORKERS) -> int:
	return clampi(ceili(float(amount) / float(CHUNK)), 1, clampi(workers, 1, MAX_WORKERS))


# Chi ha un'estrazione sulla roccia o sul giacimento (in corso o in coda), nell'ordine di `individuals`.
static func rock_claimers(individuals: Array, macro_coords: Vector2i, rock: Vector2i, source: String = ExtractionSourceService.SOURCE_ROCK) -> Array[HumanIndividual]:
	var result: Array[HumanIndividual] = []
	for member in individuals:
		var tasks: Array = member.task_queue.duplicate()
		if member.current_task != null and not member.current_task.is_finished():
			tasks.append(member.current_task)
		var holds := false
		for task in tasks:
			for step in task.steps:
				if step is QuarryAction and (step as QuarryAction).is_same_rock(macro_coords, rock, source):
					holds = true
					break
			if holds:
				break
		if holds:
			result.append(member as HumanIndividual)
	return result


# Pianta da tagliare per `worker` sulla microcella ({} se nessuna viva, libera e raggiungibile).
static func pick_plant(ctx: GameContext, worker: HumanIndividual, macro_coords: Vector2i, lot: Vector2i) -> Dictionary:
	return CutZoneService.choose_plant_in_lot(ctx.live_cells, macro_coords, lot, worker, CutZoneService.collect_reserved_plants(ctx.individuals))


# Serie di un lavoro: "taglia tutto qui" fermo a CHUNK piante (finisce prima se la cella si svuota).
static func make_series(macro_coords: Vector2i, lot: Vector2i) -> Dictionary:
	return CutZoneService.make_cell_series(macro_coords, lot, CHUNK)


# Serie di un lavoro sulla roccia: CHUNK estrazioni sulla roccia della microcella (finisce prima se si esaurisce).
static func make_rock_series(macro_coords: Vector2i, lot: Vector2i, source: String = ExtractionSourceService.SOURCE_ROCK) -> Dictionary:
	var series := QuarryZoneService.make_rock_series(macro_coords, lot, CHUNK, source)
	series[SERIES_FLAG] = true
	return series


static func is_clear_series(series: Dictionary) -> bool:
	return bool(series.get(SERIES_FLAG, false))


# --- Sassi dello sgombero della microcella (2026-12-01, richiesta utente) ---
# "Sgombera" dal doppio clic su una microcella con roccia o sassi di scarto (RockStoneService.get_waste_pebbles) toglie
# tutto ciò che impedisce di costruire (BuildingVerificationService, criterio 12): le estrazioni e anche i sassi. L'ordine
# di roccia porta PEBBLES_KEY; "Sgombera roccia" dal clic singolo no (solo estrazioni). I sassi si portano via con la
# raccolta di sempre (zona 1×1 sulla roccia, come il destro sui sassi), PEBBLE_TRIPS viaggi per lavoro, nel fornitore
# "clear_pebbles" (ClearOrderJobProvider.collect_pebbles). Persone e chiusura: vedi lo sgombero "tutto" (part_jobs, is_done).
# Dal 2026-12-02 il doppio clic segna KIND_ALL e "Anche i sassi" non c'è più: PEBBLES_KEY resta solo per gli ordini salvati prima.
const PEBBLES_KEY := "pebbles"
# Viaggi per lavoro (come le serie da CHUNK estrazioni).
const PEBBLE_TRIPS: int = CHUNK
# Sassi che un lavoro porta via, a stima: PEBBLE_TRIPS viaggi da circa 8 sassi (portata 40 di un adulto, sasso da 5).
# Serve solo a non mandare 4 persone per 10 sassi.
const PEBBLES_PER_JOB: int = PEBBLE_TRIPS * 8
# Segno nella zona della raccolta: viaggio di uno sgombero (pebble_claimers lo riconosce).
const PEBBLE_ZONE_FLAG := "clear_order_pebbles"


static func order_with_pebbles(order: Dictionary) -> bool:
	return bool(order.get(PEBBLES_KEY, false))


# Sassi sulla roccia della microcella (0 se la cella non è viva o non c'è una roccia, o se i sassi non sono ancora
# raccoglibili: senza l'idea che li sblocca la raccolta non li vede).
static func count_pebbles(live_cells: Dictionary, macro_coords: Vector2i, lot: Vector2i) -> int:
	var cell: LiveMacroCell = live_cells.get(macro_coords)
	if cell == null or cell.macro_state == null:
		return 0
	var resource_name := RockStoneService.get_waste_resource_name()
	if resource_name == "" or TerrainScatteredResourceService.is_resource_locked(resource_name):
		return 0
	return RockStoneService.get_waste_pebbles(cell.macro_state, lot)


# Chi sta portando via i sassi di quella roccia per uno sgombero (raccolta in corso o in coda con PEBBLE_ZONE_FLAG).
static func pebble_claimers(individuals: Array, macro_coords: Vector2i, lot: Vector2i) -> Array[HumanIndividual]:
	var result: Array[HumanIndividual] = []
	for member in individuals:
		var tasks: Array = member.task_queue.duplicate()
		if member.current_task != null and not member.current_task.is_finished():
			tasks.append(member.current_task)
		for task in tasks:
			var zone := HaulZoneService.get_zone(task.context)
			if bool(zone.get(PEBBLE_ZONE_FLAG, false)) and int(zone.get("macro_x", -1)) == macro_coords.x 					and int(zone.get("macro_y", -1)) == macro_coords.y and int(zone.get("rect_x", -1)) == lot.x 					and int(zone.get("rect_y", -1)) == lot.y:
				result.append(member as HumanIndividual)
				break
	return result


# Zona della raccolta dei sassi di uno sgombero: 1×1 sulla roccia, solo sassi, PEBBLE_TRIPS viaggi.
static func make_pebble_zone(macro_coords: Vector2i, lot: Vector2i) -> Dictionary:
	var zone := HaulZoneService.make_zone(
		macro_coords, Rect2i(lot, Vector2i.ONE), PickUpAction.CriterionKind.NAME, -1, RockStoneService.get_waste_resource_name(),
		-1, PickUpAction.SourceKind.TERRAIN, PEBBLE_TRIPS - 1
	)
	zone[PEBBLE_ZONE_FLAG] = true
	return zone


# --- Sgombero "tutto" della microcella (2026-12-02, richiesta utente) ---
# Il doppio clic segna KIND_ALL: la microcella va pulita di tutto ciò che c'è ADESSO — estrazioni (roccia o argilla),
# alberi e cespugli (l'erba no), sassi di scarto (i mucchi a terra no). Le parti non si fissano al clic: a ogni giro della
# lista si ricontano (part_amounts), quindi entrano anche le piante cresciute dopo e i sassi delle estrazioni. Ogni parte ha
# il suo fornitore (taglio, cava, raccolta: ClearOrderJobProvider) e i posti dell'ordine (order_workers) si dividono in
# quest'ordine: estrazioni, taglio, sassi; chi lavora già tiene il suo posto (part_jobs). L'ordine si chiude in un punto
# solo (is_done): niente più da togliere e nessuno al lavoro. Gli altri tipi (KIND_PLANTS, KIND_ROCK, KIND_CLAY, anche
# dai salvataggi) sono ordini con meno parti, stesse regole.
const KIND_ALL := "all"
const PART_EXTRACTIONS := "extractions"
const PART_PLANTS := "plants"
const PART_PEBBLES := "pebbles"
const PARTS: Array[String] = [PART_EXTRACTIONS, PART_PLANTS, PART_PEBBLES]


static func has_part(order: Dictionary, part: String) -> bool:
	var kind := String(order.get("kind", ""))
	match part:
		PART_EXTRACTIONS:
			return kind == KIND_ALL or kind == KIND_ROCK or kind == KIND_CLAY
		PART_PLANTS:
			return kind == KIND_ALL or kind == KIND_PLANTS
		PART_PEBBLES:
			return kind == KIND_ALL or (kind == KIND_ROCK and order_with_pebbles(order))
	return false


# Fonte delle estrazioni dell'ordine: argilla per KIND_CLAY o per un KIND_ALL su un giacimento, altrimenti roccia.
static func order_source(live_cells: Dictionary, order: Dictionary) -> String:
	var kind := String(order.get("kind", ""))
	if kind == KIND_ALL:
		return ExtractionSourceService.SOURCE_CLAY if is_clay_lot(live_cells, order_macro(order), order_lot(order)) \
			else ExtractionSourceService.SOURCE_ROCK
	return source_of(kind)


# Quanto resta adesso per ogni parte dell'ordine (0 per le parti che l'ordine non ha), più "source" delle estrazioni.
static func part_amounts(live_cells: Dictionary, order: Dictionary) -> Dictionary:
	var macro := order_macro(order)
	var lot := order_lot(order)
	var source := order_source(live_cells, order)
	# Alberi e cespugli contati a parte (2026-12-02, richiesta utente — "5 cespugli", non "5 piante"): plants_text.
	var trees := 0
	var shrubs := 0
	if has_part(order, PART_PLANTS) and live_cells.has(macro):
		for plant in CutZoneService.list_available_plants_in_lot(live_cells, macro, lot, null, {}):
			if int(plant["object_type"]) == GameTypes.WorldObjectType.TREE:
				trees += 1
			else:
				shrubs += 1
	return {
		PART_EXTRACTIONS: count_extractions(live_cells, macro, lot, source) if has_part(order, PART_EXTRACTIONS) else 0,
		PART_PLANTS: trees + shrubs,
		PART_PEBBLES: count_pebbles(live_cells, macro, lot) if has_part(order, PART_PEBBLES) else 0,
		"source": source, "trees": trees, "shrubs": shrubs,
	}


# "2 alberi, 1 cespuglio" dalle quantità di part_amounts (solo ciò che c'è; "" se niente), per il pannello e la lista.
static func plants_text(amounts: Dictionary) -> String:
	var parts: Array[String] = []
	var trees := int(amounts.get("trees", 0))
	if trees > 0:
		parts.append(GameContext.tr_text("microcell_clear_part_tree" if trees == 1 else "microcell_clear_part_trees").format({"count": trees}))
	var shrubs := int(amounts.get("shrubs", 0))
	if shrubs > 0:
		parts.append(GameContext.tr_text("microcell_clear_part_shrub" if shrubs == 1 else "microcell_clear_part_shrubs").format({"count": shrubs}))
	return ", ".join(parts)


static func total_amount(amounts: Dictionary) -> int:
	var total := 0
	for part in PARTS:
		total += int(amounts.get(part, 0))
	return total


# Quantità che un lavoro toglie, a stima, per parte: serve solo a non mandare 4 persone per poco.
static func _per_job(part: String) -> int:
	return PEBBLES_PER_JOB if part == PART_PEBBLES else CHUNK


# Lavori di ogni parte: chi lavora già tiene il suo posto; i posti liberi dell'ordine vanno, nell'ordine di PARTS, alle
# parti che hanno ancora qualcosa, non più di quanti ne servono.
static func part_jobs(order: Dictionary, amounts: Dictionary, claimers: Dictionary) -> Dictionary:
	var result := {}
	var free := order_workers(order)
	for part in PARTS:
		var held: int = (claimers.get(part, []) as Array).size()
		result[part] = held
		free -= held
	for part in PARTS:
		var amount := int(amounts.get(part, 0))
		if amount <= 0 or free <= 0:
			continue
		var extra := clampi(ceili(float(amount) / float(_per_job(part))) - int(result[part]), 0, free)
		result[part] = int(result[part]) + extra
		free -= extra
	return result


# true se l'ordine è finito: niente più da togliere e nessuno al lavoro.
static func is_done(amounts: Dictionary, claimers: Dictionary) -> bool:
	if total_amount(amounts) > 0:
		return false
	for part in PARTS:
		if not (claimers.get(part, []) as Array).is_empty():
			return false
	return true


# Chi lavora agli sgomberi, una passata sola sulle persone: Vector4i(macro x, macro y, lotto x, lotto y) ->
# {PART_*: Array[HumanIndividual]}. Taglio = serie "taglia tutto qui" della microcella (anche del cantiere, come prima);
# estrazioni = un'estrazione o uno scavo su quel lotto; sassi = raccolta con PEBBLE_ZONE_FLAG.
static func collect_claimers(individuals: Array) -> Dictionary:
	var result: Dictionary = {}
	for member in individuals:
		var seen: Dictionary = {}
		for task in JobWorkScanService.open_tasks(member):
			var series := CutZoneService.get_series(task.context)
			if series.is_empty():
				series = CutZoneService.get_delivery_series(task)
			if CutZoneService.is_cell_series(series):
				var cut_macro := CutZoneService.get_cell_series_macro_coords(series)
				var cut_lot := CutZoneService.get_cell_series_lot(series)
				_add_claimer(result, seen, Vector4i(cut_macro.x, cut_macro.y, cut_lot.x, cut_lot.y), PART_PLANTS, member)
			var zone := HaulZoneService.get_zone(task.context)
			if bool(zone.get(PEBBLE_ZONE_FLAG, false)):
				_add_claimer(result, seen, Vector4i(int(zone.get("macro_x", -1)), int(zone.get("macro_y", -1)),
					int(zone.get("rect_x", -1)), int(zone.get("rect_y", -1))), PART_PEBBLES, member)
			for step in task.steps:
				if step is QuarryAction:
					var quarry := step as QuarryAction
					_add_claimer(result, seen, Vector4i(quarry.macro_coords.x, quarry.macro_coords.y,
						quarry.rock_position.x, quarry.rock_position.y), PART_EXTRACTIONS, member)
					break
	return result


static func _add_claimer(result: Dictionary, seen: Dictionary, key: Vector4i, part: String, member: HumanIndividual) -> void:
	var seen_key := [key, part]
	if seen.has(seen_key):
		return
	seen[seen_key] = true
	if not result.has(key):
		result[key] = {}
	var parts: Dictionary = result[key]
	if not parts.has(part):
		parts[part] = [] as Array[HumanIndividual]
	(parts[part] as Array).append(member)


# Stato di ogni ordine di sgombero di microcella (non i tagli di una pianta sola) per il giro della lista in corso:
# order_key -> {"order", "index", "macro", "lot", "amounts", "claimers", "jobs", "done"}. I tre fornitori dello sgombero
# sono chiesti in fotogrammi diversi ma con le stesse assegnazioni `assigned` (JobBoardRound): finché `assigned` è lo
# stesso oggetto, lo stato fatto dal primo vale per gli altri, così persone e quantità si contano una volta per giro.
static var _round_assigned: Dictionary = {}
static var _round_states: Dictionary = {}


static func round_states(ctx: GameContext, assigned: Dictionary) -> Dictionary:
	if is_same(assigned, _round_assigned) and not _round_states.is_empty():
		return _round_states
	var states: Dictionary = {}
	var claimers_by_lot := collect_claimers(ctx.individuals)
	var index := 0
	for key in ctx.game_data.clear_orders.keys():
		var order: Dictionary = ctx.game_data.clear_orders[key]
		index += 1
		if String(order.get("kind", "")) == KIND_PLANT:
			continue
		var macro := order_macro(order)
		var lot := order_lot(order)
		if not ctx.live_cells.has(macro):
			continue
		var amounts := part_amounts(ctx.live_cells, order)
		var claimers: Dictionary = claimers_by_lot.get(Vector4i(macro.x, macro.y, lot.x, lot.y), {})
		states[key] = {
			"order": order, "index": index, "macro": macro, "lot": lot, "amounts": amounts, "claimers": claimers,
			"jobs": part_jobs(order, amounts, claimers), "done": is_done(amounts, claimers),
		}
	_round_assigned = assigned
	_round_states = states
	return states
