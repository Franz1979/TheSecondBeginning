class_name DrawerOrderService
extends RefCounted

# Ordini del cassetto "Assegnazione compiti" (2026-10-09; spostati da GameScene il 2026-10-17, refactoring GameScene blocco
# 2c — regole invariate): voci di GameData.drawer_orders, lavori in coda senza destinatario (chiave della lista
# "order:<id>", JobBoardService.drawer_order_key). Una voce per ordine, solo tipi JSON-nativi: {"id": int stabile,
# "type": uno dei TYPE_* qui sotto, ...campi del tipo}. Statico e senza stato: creazione, ricerca, rimozione, chi porta
# gli ordini di zona presi, ritorno in coda, zone e bersagli, scelta dell'edificio di "Produci". Il fornitore della lista
# è DrawerOrderJobProvider; i popup di scelta e la presa vera restano alla scena.
#
# Ordini di zona ("Taglia", "Estrai", "Raccogli", "Caccia"): taglio, estrazione, raccolta o caccia nelle zone di lavoro "a
# chiunque". {"count": quanto resta (piante, pietre, viaggi o carne), "zone_id": zona fissata (-1 = zona automatica),
# "taken": preso da qualcuno, "done_seen": fatti della serie in corso, "total": chiesto all'inizio, "done_before": fatto
# nelle prese precedenti, "started": preso almeno una volta}. Presa: il comando di oggi in silenzio, con l'id dell'ordine
# nella serie (SERIES_KEY); riuscita = ordine "preso" (resta nell'elenco, riga "In corso"). La serie viaggia nel lavoro e
# nella consegna come sempre: chi la porta è al lavoro sull'ordine (collect_zone_claims). Serie finita = ordine tolto.
# Nessuno la porta più (H, interruzione senza ripresa, serie fermata) o "Rimetti in coda" = l'ordine torna in coda con
# quello che resta e la stessa zona (settle_zone_orders, return_order). Interruzione da bisogno (2026-10-09): l'ordine
# resta a chi lo porta, nella sua coda personale, e lo riprende dopo il bisogno come gli altri lavori della lista.
# Taglio ed estrazione non presi (2026-10-23): zona e pianta/roccia le sceglie l'ordine vicino al punto di assegnazione e
# le tiene nei campi "target_*" finché valgono (DrawerOrderTargetService); tolti alla presa e al ritorno in coda.

# "Produci" senza edificio: "recipe", "quantity", "deliver_to_warehouse"; l'edificio si sceglie alla presa.
const TYPE_PRODUCE := "produce"
const TYPE_CUT := "cut"
const TYPE_QUARRY := "quarry"
# "Raccogli" (2026-10-09, quarto tipo): campi in più nella voce "criterion_kind", "criterion_category", "resource_name"
# (cosa raccogliere, come il popup) e "count" = viaggi. L'id dell'ordine sta nella zona della raccolta (si duplica a ogni
# viaggio); fatti = viaggi conclusi (ripetizioni già fatte, più quello in corso se la raccolta è avvenuta).
const TYPE_GATHER := "gather"
# "Caccia" (2026-10-09, quinto tipo): "count" = carne da portare a casa (quella che manca, se l'ordine è tornato in
# coda), "butcher_destination" = destinazione dei prodotti scelta alla creazione. L'id dell'ordine sta nella serie di
# carne (HuntZoneService.CONTEXT_MEAT_SERIES), che passa da caccia a macellazione a caccia successiva; fatti = carne
# consegnata ("delivered", può superare l'obiettivo). Fine: carne consegnata fino all'obiettivo
# (HumanIndividualActionService.hunt_zone_series_ended). Uscita senza prede (PatrolAreaAction.PATROL_DAYS_WITHOUT_PREY_LIMIT
# giorni): zona automatica = si cambia zona e, senza più zone da provare, l'ordine finisce con l'avviso "Caccia finita:
# nessuna preda catturata (N/M carne portate)" (2026-10-10; prima tornava in coda); zona scelta = l'ordine finisce, con
# l'avviso "Caccia: nessuna preda in <zona>" nella campanella.
const TYPE_HUNT := "hunt"
# Ordine "transport" (2026-10-16, rinominato da "dry"): il gestore delle scorte chiede di portare una risorsa dal magazzino
# a un edificio (essiccatoio, combustibile).
const TYPE_TRANSPORT := "transport"
# Ordine "transport" del giocatore (2026-11-06, bottone "Trasporta" del cassetto): da un edificio a un altro scelti sulla
# mappa, {"resource", "quantity", TRANSPORT_SOURCE_KEY: id partenza, TRANSPORT_TARGET_KEY: id destinazione}. Si esegue come
# quelli del magazzino (transport_order_pick / transport_order_task) e si toglie alla presa.
const TRANSPORT_SOURCE_KEY := "transport_source_id"
const TRANSPORT_TARGET_KEY := "transport_target_id"
# Pesca nelle zone (2026-10-31, richiesta utente — pesca dal cassetto, passo 4): pesci da portare a casa ("count"), con la
# destinazione del pescato ("butcher_destination"); serie FishZoneService.CONTEXT_SERIES.
const TYPE_FISH := "fish"
# Falcia (2026-11-29, richiesta utente — fieno selvatico): "count" = microcelle d'erba da falciare nelle zone col lavoro
# "mow". Si esegue come un'estrazione (QuarryAction con la fonte ExtractionSourceService.SOURCE_HAY: stessa serie, stesso
# mucchio e stessa consegna); qui e nei fornitori va dove va TYPE_QUARRY (is_extraction_type), con order_source = fieno.
const TYPE_MOW := "mow"

# Attrezzi che servono per gli ordini di zona e per i comandi corrispondenti della barra (CommandBar.ACTIONS legge questi):
# caccia = coltello per la macellazione e arma da caccia (dal 2026-10-11 il coltello non è più un'arma), taglio = accetta,
# estrazione = piccone; la raccolta nessuno.
const HUNT_TOOL_CATEGORIES: Array = [TaskTypes.ToolCategory.BUTCHERING, TaskTypes.ToolCategory.HUNTING]
const CUT_TOOL_CATEGORIES: Array = [TaskTypes.ToolCategory.CHOPPING]
const QUARRY_TOOL_CATEGORIES: Array = [TaskTypes.ToolCategory.DIGGING]
# Pesca = lenza (2026-10-31): per ora solo il comando della barra, l'ordine del cassetto arriverà dopo.
const FISH_TOOL_CATEGORIES: Array = [TaskTypes.ToolCategory.FISHING]
const MOW_TOOL_CATEGORIES: Array = [TaskTypes.ToolCategory.REAPING]

# Id dell'ordine del cassetto nella serie (salvato con lei) o nella zona della raccolta.
const SERIES_KEY := "drawer_order_id"
# Marca nel context del ritorno del carico nato togliendo un ordine di zona: fuori dalle righe "Diretto" di "In corso".
const CARGO_KEY := "drawer_order_cargo"
# Ordini "Produci" del cassetto dopo tutti gli altri lavori nell'ordine delle righe.
const PRODUCE_JOB_SORT_OFFSET: float = 4000000.0
# Righe dei tagli, delle estrazioni, delle raccolte e delle cacce dopo quelle di "Produci".
const ZONE_JOB_SORT_OFFSET := {TYPE_CUT: 4500000.0, TYPE_QUARRY: 4700000.0, TYPE_GATHER: 4300000.0, TYPE_HUNT: 4900000.0, TYPE_FISH: 4950000.0, TYPE_MOW: 4750000.0}


# Taglio, estrazione, raccolta e caccia: ordini su una zona di lavoro.
static func is_zone_order_type(order_type: String) -> bool:
	return order_type == TYPE_CUT or order_type == TYPE_QUARRY or order_type == TYPE_GATHER or order_type == TYPE_HUNT \
		or order_type == TYPE_FISH or order_type == TYPE_MOW


# Estrazione e falciatura: lo stesso lavoro (QuarryAction), bersaglio = una microcella della zona (order_source).
static func is_extraction_type(order_type: String) -> bool:
	return order_type == TYPE_QUARRY or order_type == TYPE_MOW


static func tool_categories(order_type: String) -> Array:
	match order_type:
		TYPE_HUNT:
			return HUNT_TOOL_CATEGORIES
		TYPE_CUT:
			return CUT_TOOL_CATEGORIES
		TYPE_QUARRY:
			return QUARRY_TOOL_CATEGORIES
		TYPE_FISH:
			return FISH_TOOL_CATEGORIES
		TYPE_MOW:
			return MOW_TOOL_CATEGORIES
	return []


static func find(game_data: GameData, order_id: int) -> Dictionary:
	if game_data == null:
		return {}
	for order in game_data.drawer_orders:
		if int(order["id"]) == order_id:
			return order
	return {}


static func remove(game_data: GameData, order_id: int) -> void:
	if game_data == null:
		return
	for index in range(game_data.drawer_orders.size()):
		if int(game_data.drawer_orders[index]["id"]) == order_id:
			FoodDaysAuditService.note_order(game_data.drawer_orders[index], "tolto (finito, di troppo o annullato)")
			game_data.drawer_orders.remove_at(index)
			return


# Nuovo ordine "Produci" nell'elenco del cassetto; ritorna la voce (già in elenco).
static func add_produce_order(game_data: GameData, recipe: String, quantity: int, deliver_to_warehouse: bool, extra: Dictionary = {}) -> Dictionary:
	var order_id := game_data.next_drawer_order_id
	game_data.next_drawer_order_id += 1
	var new_order := {
		"id": order_id, "type": TYPE_PRODUCE, "recipe": recipe, "quantity": maxi(quantity, 1),
		"deliver_to_warehouse": deliver_to_warehouse,
	}
	new_order.merge(extra)
	game_data.drawer_orders.append(new_order)
	if DebugLogging.ENABLED and DebugLogging.SHOW_JOB_BOARD_LOGS:
		print("[JOB BOARD] Ordine del cassetto #%d: produci '%s' x%d (porta al deposito: %s)." % [order_id, recipe, quantity, str(deliver_to_warehouse)])
	return new_order


# Nuovo ordine "Trasporta" del giocatore (vedi TRANSPORT_SOURCE_KEY); ritorna la voce (già in elenco).
static func add_transport_order(game_data: GameData, source: Building, target: Building, resource_name: String, quantity: int) -> Dictionary:
	var order_id := game_data.next_drawer_order_id
	game_data.next_drawer_order_id += 1
	var new_order := {
		"id": order_id, "type": TYPE_TRANSPORT, "resource": resource_name, "quantity": maxi(quantity, 1),
		TRANSPORT_SOURCE_KEY: source.id, TRANSPORT_TARGET_KEY: target.id,
	}
	game_data.drawer_orders.append(new_order)
	if DebugLogging.ENABLED and DebugLogging.SHOW_JOB_BOARD_LOGS:
		print("[JOB BOARD] Ordine del cassetto #%d: trasporta %d %s da %s #%d a %s #%d." % [
			order_id, quantity, resource_name, source.building_type_name, source.id, target.building_type_name, target.id
		])
	return new_order


static func is_player_transport_order(order: Dictionary) -> bool:
	return order.has(TRANSPORT_SOURCE_KEY)


# Partenza e destinazione di un ordine "Trasporta" del giocatore, se si può fare adesso: {"target", "source", "resource",
# "quantity"} come le altre scelte di WarehouseManagerService.transport_order_pick; {} se un edificio non c'è più o non
# funziona, se nella partenza non c'è niente da prendere o se la destinazione non ha posto. Quantità = quella chiesta,
# tagliata a ciò che c'è nella partenza.
static func player_transport_pick(world: World, order: Dictionary) -> Dictionary:
	var source := WarehouseManagerService.find_building(world, int(order.get(TRANSPORT_SOURCE_KEY, -1)))
	var target := WarehouseManagerService.find_building(world, int(order.get(TRANSPORT_TARGET_KEY, -1)))
	if source == null or target == null or source.is_demolished or source.is_out_of_service() or not source.is_complete:
		return {}
	var resource_name := String(order.get("resource", ""))
	var quantity := mini(int(order.get("quantity", 1)), BuildingStorageService.get_available_quantity(source, resource_name))
	if quantity <= 0 or TaskBuilderService.transport_trip_target(target, resource_name, quantity) <= 0:
		return {}
	return {"target": target, "source": source, "resource": resource_name, "quantity": quantity}


# Nuovo ordine di zona in coda (dal cassetto o dal magazzino); `extra` = campi del tipo. Ritorna la voce (già in elenco).
static func add_zone_order(game_data: GameData, kind: String, count: int, zone_id: int, extra: Dictionary = {}) -> Dictionary:
	var order_id := game_data.next_drawer_order_id
	game_data.next_drawer_order_id += 1
	var new_order := {
		"id": order_id, "type": kind, "count": count, "zone_id": zone_id, "taken": false, "done_seen": 0,
		"total": count, "done_before": 0, "started": false,
	}
	new_order.merge(extra)
	game_data.drawer_orders.append(new_order)
	if DebugLogging.ENABLED and DebugLogging.SHOW_JOB_BOARD_LOGS:
		print("[JOB BOARD] Ordine del cassetto #%d: %s ×%d (zona %s)%s." % [
			order_id, kind, count, "automatica" if zone_id < 0 else "#%d" % zone_id,
			(" dal magazzino per %s" % String(extra[StockRequestService.ORDER_KEY])) if extra.has(StockRequestService.ORDER_KEY) else "",
		])
	return new_order


# Campi della voce "Raccogli" dalla scelta del menu (PickupChoiceMenu.get_selected()); vuota = "Tutto".
static func gather_order_fields(choice: Dictionary) -> Dictionary:
	return {
		"criterion_kind": int(choice.get("kind", PickUpAction.CriterionKind.ALL)),
		"criterion_category": int(choice.get("category", -1)),
		"resource_name": String(choice.get("resource_name", "")),
	}


# Totale chiesto all'inizio (ordini salvati prima di "total": quello che resta più quello già fatto).
static func order_total(order: Dictionary) -> int:
	return int(order.get("total", int(order.get("count", 1)) + int(order.get("done_before", 0))))


# Serie di taglio o di estrazione portata da `task` (il lavoro o la sua consegna), o serie di carne della caccia (la caccia
# o la macellazione nata da lei, 2026-10-09); {} se nessuna.
static func task_zone_series(task: Task) -> Dictionary:
	if task == null:
		return {}
	var series := CutZoneService.get_series(task.context)
	if series.is_empty():
		series = CutZoneService.get_delivery_series(task)
	if series.is_empty():
		series = QuarryZoneService.get_series(task.context)
	if series.is_empty():
		series = QuarryZoneService.get_delivery_series(task)
	if series.is_empty():
		series = HuntZoneService.get_meat_series(task.context)
	if series.is_empty():
		series = FishZoneService.get_series(task.context)
	return series


# Ordine di zona del cassetto portato da `task` e lavoro fatto: {"order_id", "done"}; {} se nessuno. Taglio ed
# estrazione: dalla serie (il lavoro o la sua consegna). Raccolta: dalla zona della raccolta (viaggi conclusi =
# ripetizioni già fatte, più questo se la raccolta del viaggio è già avvenuta).
static func task_zone_info(task: Task) -> Dictionary:
	if task == null:
		return {}
	var series := task_zone_series(task)
	if not series.is_empty() and series.has(SERIES_KEY):
		# Caccia e pesca: fatti = carne / pesci consegnati ("delivered").
		return {
			"order_id": int(series[SERIES_KEY]), "done": int(series.get("done", series.get("delivered", 0))),
			"series_id": String(series.get("id", "")),
		}
	var zone := HaulZoneService.get_zone(task.context)
	if not zone.is_empty() and zone.has(SERIES_KEY):
		var done := TaskRepeatRules.get_count(task.context)
		for step_index in range(mini(task.current_step_index, task.steps.size())):
			if task.steps[step_index] is PickUpAction:
				done += 1
				break
		return {"order_id": int(zone[SERIES_KEY]), "done": done}
	return {}


# Id dell'ordine di zona del cassetto portato da `task`; -1 se nessuno.
static func order_of_task(task: Task) -> int:
	return int(task_zone_info(task).get("order_id", -1))


# Chi porta le serie degli ordini di zona: id ordine -> {"members": [HumanIndividual], "done": fatti (il più alto)}.
static func collect_zone_claims(individuals: Array[HumanIndividual]) -> Dictionary:
	var claims: Dictionary = {}
	for member in individuals:
		for task in JobWorkScanService.open_tasks(member):
			var info := task_zone_info(task)
			if info.is_empty():
				continue
			var order_id := int(info["order_id"])
			if not claims.has(order_id):
				claims[order_id] = {"members": [], "done": 0}
			var claim: Dictionary = claims[order_id]
			if not (claim["members"] as Array).has(member):
				(claim["members"] as Array).append(member)
			claim["done"] = maxi(int(claim["done"]), int(info["done"]))
	return claims


# Fatti di una serie con ordine del cassetto: annotati sull'ordine; serie finita = ordine tolto. Pesca (2026-10-31):
# fatti = pesci consegnati ("delivered").
static func note_progress(game_data: GameData, series: Dictionary) -> void:
	if not series.has(SERIES_KEY):
		return
	var order := find(game_data, int(series[SERIES_KEY]))
	if order.is_empty() or not bool(order.get("taken", false)):
		return
	var done := int(series.get("done", series.get("delivered", 0)))
	order["done_seen"] = maxi(int(order.get("done_seen", 0)), done)
	if done >= int(series.get("target", 0)):
		remove(game_data, int(order["id"]))


# Ordini di zona presi che nessuno porta più: tornano in coda con quello che resta, o spariscono se finiti.
static func settle_zone_orders(ctx: GameContext) -> void:
	if ctx.game_data == null:
		return
	var claims := collect_zone_claims(ctx.individuals)
	for order in ctx.game_data.drawer_orders.duplicate():
		if not is_zone_order_type(String(order.get("type", ""))) or not bool(order.get("taken", false)):
			continue
		var order_id := int(order["id"])
		if claims.has(order_id):
			order["done_seen"] = maxi(int(order.get("done_seen", 0)), int(claims[order_id]["done"]))
			continue
		FoodDaysAuditService.note_order(order, "nessuno lo porta più (lavoro interrotto o abbandonato), torna in coda")
		return_order(ctx, order, true)


# L'ordine di zona torna in coda con quello che resta (o sparisce se finito). `end_if_zone_exhausted` (serie chiusa da
# sola, 2026-10-09): con la zona scelta dal giocatore senza più risorse (o sparita) l'ordine finisce, come il comando
# diretto; con la zona automatica torna in coda (un'altra zona può averla).
static func return_order(ctx: GameContext, order: Dictionary, end_if_zone_exhausted: bool = false) -> void:
	var remaining := int(order.get("count", 1)) - int(order.get("done_seen", 0))
	if remaining <= 0 or (end_if_zone_exhausted and fixed_zone_exhausted(ctx, order)):
		remove(ctx.game_data, int(order["id"]))
		return
	order["total"] = order_total(order)
	order["done_before"] = int(order.get("done_before", 0)) + int(order.get("done_seen", 0))
	order["count"] = remaining
	order["taken"] = false
	order["done_seen"] = 0
	# Bersaglio scelto di nuovo alla prossima lettura della coda (2026-10-23, DrawerOrderTargetService).
	DrawerOrderTargetService.clear_target(order)


# Zone di lavoro con il lavoro del tipo d'ordine.
static func zone_areas(game_data: GameData, order_type: String) -> Array[WorkArea]:
	if order_type == TYPE_HUNT:
		return HuntZoneService.list_hunt_work_areas(game_data)
	if order_type == TYPE_FISH:
		return FishZoneService.list_fish_work_areas(game_data)
	if order_type == TYPE_QUARRY:
		return QuarryZoneService.list_quarry_work_areas(game_data)
	if order_type == TYPE_MOW:
		return QuarryZoneService.list_work_areas_for_source(game_data, ExtractionSourceService.SOURCE_HAY)
	if order_type == TYPE_GATHER:
		var areas: Array[WorkArea] = []
		if game_data != null:
			for area in game_data.work_areas:
				if area.enabled_jobs.has(HaulZoneService.HAUL_JOB):
					areas.append(area)
		return areas
	return CutZoneService.list_cut_work_areas(game_data)


# Bersagli già prenotati da altri lavori (rocce o piante); vuoto per raccolta e caccia.
static func zone_reserved(individuals: Array[HumanIndividual], order_type: String) -> Dictionary:
	if is_extraction_type(order_type):
		return QuarryZoneService.collect_reserved_rocks(individuals)
	if order_type == TYPE_FISH:
		return FishZoneService.collect_reserved_spots(individuals)
	if order_type == TYPE_GATHER or order_type == TYPE_HUNT:
		return {}
	return CutZoneService.collect_reserved_plants(individuals)


# La zona ha ancora piante (taglio) o rocce con pietra (estrazione) non prenotate, o risorse da raccogliere per la scelta
# dell'ordine `order` (raccolta: criterion_kind/criterion_category/resource_name; senza, "Tutto"); con `individual`,
# raggiungibili da lui. Solo macrocelle vive.
static func area_has_targets(
	ctx: GameContext, order_type: String, area: WorkArea, individual: HumanIndividual, reserved: Dictionary, order: Dictionary = {}
) -> bool:
	if area == null:
		return false
	# Caccia: basta la macrocella viva (le prede si cercano pattugliando, fino a PatrolAreaAction.PATROL_DAYS_WITHOUT_PREY_LIMIT giorni).
	if order_type == TYPE_HUNT:
		return ctx.live_cells.has(area.macro_coords)
	# Pesca: un punto di ruscello con pesci adesso, non prenotato, con una riva raggiungibile (da `individual`, se c'è).
	if order_type == TYPE_FISH:
		return ctx.live_cells.has(area.macro_coords) and not FishZoneService.list_available_spots(area, individual, reserved, true).is_empty()
	if order_type == TYPE_GATHER:
		if not ctx.live_cells.has(area.macro_coords):
			return false
		var names := HaulZoneService.allowed_names_for(
			area, int(order.get("criterion_kind", PickUpAction.CriterionKind.ALL)), int(order.get("criterion_category", -1)),
			String(order.get("resource_name", ""))
		)
		var gather_state := ctx.world.get_cell_state_at(area.macro_coords.x, area.macro_coords.y)
		return HaulZoneService.has_available_in_area(area, gather_state, names, individual)
	if is_extraction_type(order_type):
		if not ctx.live_cells.has(area.macro_coords):
			return false
		var macro_state := ctx.world.get_cell_state_at(area.macro_coords.x, area.macro_coords.y)
		# Falcia: fieno anche se `order` non ha il tipo (scelta della zona nello strato).
		var source := ExtractionSourceService.SOURCE_HAY if order_type == TYPE_MOW else order_source(order)
		return not QuarryZoneService.list_available_rocks(area, macro_state, individual, reserved, true, source).is_empty()
	return not CutZoneService.list_available_plants(area, ctx.live_cells, individual, reserved, order_cut_yield(order), true).is_empty()


# Cosa estrae un ordine di estrazione (2026-11-04): senza il campo, la pietra (ordini vecchi e del magazzino).
static func order_source(order: Dictionary) -> String:
	if String(order.get("type", "")) == TYPE_MOW:
		return ExtractionSourceService.SOURCE_HAY
	return String(order.get("source", ExtractionSourceService.SOURCE_ROCK))


# Risorsa voluta da un ordine di taglio del magazzino (solo le piante che la danno, CutZoneService.SERIES_YIELD_KEY); ""
# per gli ordini del giocatore (qualunque pianta ammessa dalla zona).
static func order_cut_yield(order: Dictionary) -> String:
	if String(order.get("type", "")) != TYPE_CUT:
		return ""
	return String(order.get(StockRequestService.ORDER_KEY, ""))


# Zona fissata dell'ordine sparita, senza più il lavoro o senza più risorse (non prenotate, per la scelta dell'ordine);
# macrocella non viva = non si sa, non esaurita.
static func fixed_zone_exhausted(ctx: GameContext, order: Dictionary) -> bool:
	var zone_id := int(order.get("zone_id", -1))
	if zone_id < 0:
		return false
	var order_type := String(order.get("type", TYPE_CUT))
	var area: WorkArea = WorkAreaService.find_by_id(ctx.game_data, zone_id)
	if area == null or not zone_areas(ctx.game_data, order_type).has(area):
		return true
	if not ctx.live_cells.has(area.macro_coords):
		return false
	# Pesca: i pesci del ruscello tornano col tempo, la zona non si esaurisce (l'ordine torna in coda, spento finché non
	# ci sono pesci).
	if order_type == TYPE_FISH:
		return false
	return not area_has_targets(ctx, order_type, area, null, zone_reserved(ctx.individuals, order_type), order)


# Edificio per un ordine "Produci" del cassetto (lo stesso per ogni pipottino; la vicinanza non conta): tra quelli dove
# ProductionService.can_produce_at vale, che fanno tutta la `quantity` in un ordine (production_max_quantity, 2026-10-09:
# niente più riduzione), non occupati (ordini in lavorazione < production_concurrent_orders), con la coda non piena
# (production_max_orders) e posto in uscita per un ciclo: 0) il più efficiente (production_labor_multiplier più basso,
# 2026-11-11: i vestiti di pelliccia alla Capanna del vestiario prima che al focolare, che li fa solo se la capanna non
# può prendere l'ordine); 1) a parità, il più libero (meno ordini, in corso + in coda); 2) a parità, se la ricetta chiede
# un attrezzo, quello la cui Attrezzeria lo copre; 3) a parità, il primo. `busy_counts`: id edificio
# -> ordini in lavorazione (dalle chiavi "id:ordine" di JobWorkScanService.collect_assignments). null se nessuno.
# `covering_only` (2026-10-09): solo gli edifici la cui Attrezzeria copre tutti gli attrezzi della ricetta (quando nessun
# pipottino adulto li ha: altrimenti nessuno potrebbe prendere l'ordine).
# `only_building` (2026-10-23, ordini scalzati legati alla loro postazione, ProductionEvictionService.EVICTED_FROM_KEY):
# si considera solo quella, con gli stessi controlli.
static func choose_produce_building(
	world: World, recipe: String, quantity: int, busy_counts: Dictionary, covering_only: bool = false, only_building: Building = null
) -> Building:
	var categories := ToolFetchService.recipe_tool_categories(recipe)
	var best: Building = null
	var best_labor := 1.0
	var best_orders := 0
	var best_covered := false
	for building in world.buildings:
		if only_building != null and building != only_building:
			continue
		if not ProductionService.can_produce_at(building, recipe) or ProductionService.get_max_order_quantity(building) < quantity:
			continue
		if ProductionService.has_max_concurrent_orders(building, int(busy_counts.get(building.id, 0))):
			continue
		if ProductionService.has_max_orders(building) or not ProductionService.has_output_room(building, recipe):
			continue
		var orders := building.production_progress.size()
		var covered := not categories.is_empty() and BuildingToolkitService.filter_uncovered(building, categories).is_empty()
		if covering_only and not covered:
			continue
		var labor := building.rules.production_labor_multiplier if building.rules != null else 1.0
		var better := best == null
		if not better:
			if not is_equal_approx(labor, best_labor):
				better = labor < best_labor
			else:
				better = orders < best_orders or (orders == best_orders and covered and not best_covered)
		if better:
			best = building
			best_labor = labor
			best_orders = orders
			best_covered = covered
	return best
