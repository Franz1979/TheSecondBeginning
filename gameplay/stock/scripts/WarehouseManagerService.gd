class_name WarehouseManagerService
extends RefCounted

# Gestore delle scorte del magazzino (2026-10-11; spostato da GameScene il 2026-10-17, refactoring GameScene blocco 4 — regole
# invariate). Statico; lo stato che vive solo in partita sta in GameData.stock_runtime (StockRuntimeState), gli ordini in
# GameData.drawer_orders (DrawerOrderService). Il magazzino GENERA soltanto: gli ordini li assegna la coda dei lavori.
#
# Magazzino acceso: idea WarehousePanel.REQUIRED_IDEA_ID, coda dei lavori attiva (punto di assegnazione) e almeno un deposito
# (edificio di categoria Stoccaggio completo). Inventario: ogni GameData.inventory_interval_hours ore di gioco dalla fine
# dell'ultimo entra in coda il lavoro "Inventario" (InventoryJobProvider); chi lo prende va al deposito più vicino
# (InventoryAction): all'arrivo il magazzino conta (foto delle scorte in GameData.stock_snapshot) e decide gli ordini
# (on_inventory_started -> request_stock: gli annullamenti subito, i nuovi nascosti con StockRequestService.
# INVENTORY_PENDING_KEY); alla fine del conteggio gli ordini escono in coda (on_inventory_finished).
#
# Ordini decisi: ogni risorsa con un livello minimo (GameData.stock_min_levels) che si procura con raccolta, taglio o
# estrazione (StockRequestService.source_kind_for) e sta sotto il livello genera ordini di zona del cassetto in zona
# automatica, marcati StockRequestService.ORDER_KEY; più caccia, produzione, essiccatoio, combustibile e giorni di cibo,
# ciascuno con la sua regola sotto. Ordini non presi diventati di troppo si tolgono; quelli presi finiscono la loro serie.

const INVENTORY_TASK_NAME := "task_inventory_name"
# Ordini del magazzino appena nati (2026-10-11, contro l'oscillazione): un ordine non preso si toglie come "di troppo" solo
# dopo STOCK_ORDER_MIN_AGE_DAYS di gioco dalla nascita (StockRequestService.CREATED_AT_KEY, salvato con l'ordine); con il
# livello tolto si toglie subito. Chi mangia dal deposito e chi consegna fanno salire e scendere la scorta di continuo.
const STOCK_ORDER_MIN_AGE_DAYS: float = 1.0
# Interruttore delle difese contro l'oscillazione (2026-10-11, prova): con gli ordini decisi solo all'inventario non c'è
# più il ricalcolo continuo che le rendeva necessarie, quindi spente — età minima (_order_too_young) e margine di
# un'unità nel giudizio "di troppo" (_margin). true = comportamento di prima.
const STOCK_ANTI_OSCILLATION: bool = false
# Trasporti del magazzino verso l'essiccatoio: ricetta nel context della Transport Task (pezzi in viaggio, dry_traveling).
const STOCK_DRY_KEY := "stock_dry_recipe"
# Eccedenza da buttare (2026-10-18, Fossa dei rifiuti): risorsa dell'ordine "transport" verso la Fossa e delle sue Task.
const STOCK_WASTE_KEY := "stock_waste_resource"


# --- Magazzino e inventario ---

static func is_enabled(ctx: GameContext) -> bool:
	if ctx.game_data == null or ctx.world == null or ctx.folk == null:
		return false
	if not ctx.folk.completed_ideas.has(WarehousePanel.REQUIRED_IDEA_ID) or not JobBoardService.is_enabled(ctx.folk):
		return false
	return first_storage_building(ctx.world) != null


static func is_storage_building(building: Building) -> bool:
	return building != null and building.rules != null and building.rules.category == BuildingTypes.Category.STORAGE \
		and building.is_complete and not building.is_demolished and not building.is_out_of_service()


static func first_storage_building(world: World) -> Building:
	for building in world.buildings:
		if is_storage_building(building):
			return building
	return null


static func nearest_storage_building(world: World, worker: HumanIndividual) -> Building:
	return SpatialSelectionService.find_nearest(
		world.buildings, worker.position, worker.home_macro_coords, is_storage_building, [],
		PathfindingService.reachability_for(worker)
	) as Building


# Inventario scaduto: mai fatto, o passate inventory_interval_hours ore dalla fine dell'ultimo.
static func is_inventory_due(game_data: GameData, now: float) -> bool:
	if game_data.last_inventory_end < 0.0:
		return true
	return now >= next_inventory_time(game_data)


static func next_inventory_time(game_data: GameData) -> float:
	return game_data.last_inventory_end + float(game_data.inventory_interval_hours) / 24.0


# Ore di ritardo oltre le quali l'inventario è "in ritardo": un intero intervallo (GameData.inventory_interval_hours).
static func inventory_overdue_hours(game_data: GameData) -> float:
	return float(game_data.inventory_interval_hours)


static func inventory_workers(individuals: Array[HumanIndividual]) -> Array[HumanIndividual]:
	var workers: Array[HumanIndividual] = []
	for member in individuals:
		for task in JobWorkScanService.open_tasks(member):
			if task.task_name == INVENTORY_TASK_NAME:
				workers.append(member)
				break
	return workers


# Ordine del magazzino deciso durante un inventario: nascosto finché il conteggio non finisce.
static func mark_inventory_pending(game_data: GameData, order: Dictionary) -> void:
	var runtime := game_data.stock_runtime
	if runtime.inventory_pending:
		order[StockRequestService.INVENTORY_PENDING_KEY] = true
		runtime.inventory_new_orders += 1


# Inizio del conteggio (InventoryAction.on_started): foto delle scorte e ordini decisi (i nuovi nascosti). Ritorna quanti
# ordini nuovi usciranno alla fine.
static func on_inventory_started(ctx: GameContext, now: float, worker: HumanIndividual, effects: GameEffects) -> int:
	if ctx.game_data == null or ctx.world == null:
		return 0
	var game_data := ctx.game_data
	# Colonna "Qtà": stesso totale su cui decide il gestore (depositi + attrezzi del villaggio in uso, in_use_stock).
	game_data.stock_snapshot = VillageStockService.get_village_stock(ctx.world)
	var in_use := in_use_stock(ctx.individuals)
	for resource_name in in_use.keys():
		game_data.stock_snapshot[resource_name] = int(game_data.stock_snapshot.get(resource_name, 0)) + int(in_use[resource_name])
	game_data.stock_snapshot_in_use = in_use
	game_data.stock_snapshot_processing = VillageStockService.get_workstation_stock(ctx.world, StockRequestService.DERIVED_LEVEL_RESOURCES)
	game_data.stock_snapshot_fill = VillageStockService.get_storage_fill(ctx.world)
	game_data.stock_snapshot_time = now
	game_data.stock_runtime.inventory_pending = true
	game_data.stock_runtime.inventory_new_orders = 0
	request_stock(ctx, now, effects)
	game_data.stock_runtime.inventory_pending = false
	if DebugLogging.ENABLED and DebugLogging.SHOW_JOB_BOARD_LOGS:
		print("[JOB BOARD] Inventario iniziato da %s: %d ordini nuovi da emettere." % [
			worker.name if worker != null else "?", game_data.stock_runtime.inventory_new_orders
		])
	return game_data.stock_runtime.inventory_new_orders


# Fine del conteggio (InventoryAction.on_finished): gli ordini decisi escono in coda, parte l'intervallo per il prossimo.
static func on_inventory_finished(game_data: GameData, now: float, worker: HumanIndividual, effects: GameEffects) -> void:
	if game_data == null:
		return
	var released := 0
	for order in game_data.drawer_orders:
		if order.has(StockRequestService.INVENTORY_PENDING_KEY):
			order.erase(StockRequestService.INVENTORY_PENDING_KEY)
			released += 1
	game_data.last_inventory_end = now
	game_data.last_inventory_by = worker.name if worker != null else ""
	if DebugLogging.ENABLED and DebugLogging.SHOW_JOB_BOARD_LOGS:
		print("[JOB BOARD] Inventario finito da %s: %d ordini in coda; prossimo inventario a giorno %.2f." % [
			game_data.last_inventory_by, released, next_inventory_time(game_data)
		])
	effects.refresh_pending()


# --- Creazione degli ordini del magazzino ---

static func _create_zone_order(ctx: GameContext, now: float, kind: String, count: int, zone_id: int, extra: Dictionary) -> void:
	_mark_new_order(ctx.game_data, now, DrawerOrderService.add_zone_order(ctx.game_data, kind, count, zone_id, extra))


static func _create_produce_order(ctx: GameContext, now: float, recipe: String, quantity: int, extra: Dictionary) -> void:
	_mark_new_order(ctx.game_data, now, DrawerOrderService.add_produce_order(ctx.game_data, recipe, quantity, true, extra))


# Ordine appena creato dal magazzino: momento di nascita e, durante un inventario, nascosto finché il conteggio non finisce.
static func _mark_new_order(game_data: GameData, now: float, order: Dictionary) -> void:
	if order.has(StockRequestService.ORDER_KEY):
		order[StockRequestService.CREATED_AT_KEY] = now
		mark_inventory_pending(game_data, order)
		FoodDaysAuditService.note_order(order, "nato")


# Margine di un'unità contro l'oscillazione: il valore se STOCK_ANTI_OSCILLATION, altrimenti 0.
static func _margin(value: float) -> float:
	return value if STOCK_ANTI_OSCILLATION else 0.0


static func _order_too_young(order: Dictionary, level: float, now: float) -> bool:
	if not STOCK_ANTI_OSCILLATION or level <= 0 or not order.has(StockRequestService.CREATED_AT_KEY):
		return false
	return now - float(order[StockRequestService.CREATED_AT_KEY]) < STOCK_ORDER_MIN_AGE_DAYS


# --- Giro del magazzino ---

# Decide gli ordini (solo all'inizio di un inventario, on_inventory_started): raccolta, taglio ed estrazione per livello,
# poi caccia, produzione, essiccatoio, combustibile e giorni di cibo; aggiorna i nomi da riempire. Con un cambiamento,
# "In sospeso" va ricalcolato (effetto).
static func request_stock(ctx: GameContext, now: float, effects: GameEffects) -> void:
	if ctx.game_data == null or ctx.world == null or ctx.folk == null:
		return
	if not is_enabled(ctx):
		return
	var game_data := ctx.game_data
	var stock := VillageStockService.get_village_stock(ctx.world)
	var claims := DrawerOrderService.collect_zone_claims(ctx.individuals)
	var carry_capacity := average_carry_capacity(ctx)
	# Ordini del magazzino ancora aperti, per risorsa.
	var open_by_resource: Dictionary = {}
	for order in game_data.drawer_orders:
		if order.has(StockRequestService.ORDER_KEY):
			var resource_name := String(order[StockRequestService.ORDER_KEY])
			if not open_by_resource.has(resource_name):
				open_by_resource[resource_name] = []
			(open_by_resource[resource_name] as Array).append(order)
	var names: Array = game_data.stock_min_levels.keys()
	for resource_name in open_by_resource.keys():
		if not names.has(resource_name):
			names.append(resource_name)
	var changed := false
	var season := int(SeasonCalculator.get_season_for_day(game_data.current_day))
	for resource_name in names:
		var source_kind := StockRequestService.source_kind_for(String(resource_name))
		# Caccia: una domanda sola per carne, pelle, tendini e ossa (_request_hunt); produzione ed essiccatoio a parte.
		if source_kind == "" or source_kind == StockRequestService.SOURCE_HUNT or source_kind == StockRequestService.SOURCE_PRODUCE \
				or source_kind == StockRequestService.SOURCE_DRY or source_kind == StockRequestService.SOURCE_FISH:
			continue
		var unit_yield := _unit_yield(String(resource_name), source_kind, carry_capacity)
		var level := int(game_data.stock_min_levels.get(resource_name, 0))
		var quantity := int(stock.get(resource_name, 0))
		var orders: Array = open_by_resource.get(resource_name, [])
		var coverages: Dictionary = {}
		var total_coverage := 0
		var any_taken := false
		for order in orders:
			var coverage := _order_coverage(order, claims, String(resource_name), unit_yield)
			coverages[int(order["id"])] = coverage
			total_coverage += coverage
			any_taken = any_taken or bool(order.get("taken", false))
		# Taglio ed estrazione: la resa cade in un mucchio a terra e arriva al magazzino dopo (consegna della serie). Con un
		# ordine in corso i mucchi della risorsa contano come coperti, altrimenti in quell'attesa nascerebbe un ordine doppio.
		if any_taken and source_kind != StockRequestService.SOURCE_GATHER:
			for pile in game_data.ground_piles:
				if not GroundPileService.is_locked(pile):
					total_coverage += pile.get_quantity(String(resource_name))
		# Di troppo: i non presi, dal più nuovo, finché senza di loro il livello resta coperto.
		for index in range(orders.size() - 1, -1, -1):
			var order: Dictionary = orders[index]
			if bool(order.get("taken", false)):
				continue
			var coverage := int(coverages[int(order["id"])])
			if StockRequestService.is_order_surplus(level, quantity, total_coverage, coverage, int(_margin(unit_yield))) \
					and not _order_too_young(order, level, now):
				total_coverage -= coverage
				DrawerOrderService.remove(game_data, int(order["id"]))
				orders.remove_at(index)
				changed = true
				if DebugLogging.ENABLED and DebugLogging.SHOW_JOB_BOARD_LOGS:
					print("[JOB BOARD] Magazzino: ordine #%d per %s tolto (livello %d coperto)." % [int(order["id"]), resource_name, level])
		var counts := StockRequestService.compute_new_order_counts(
			level, quantity, total_coverage, orders.size(), unit_yield,
			StockRequestService.get_stock_series_max(source_kind, game_data.stock_order_repeats_max),
			StockRequestService.get_stock_max_orders(source_kind, game_data.stock_order_repeats_max)
		)
		var extra := {StockRequestService.ORDER_KEY: String(resource_name)}
		if source_kind == StockRequestService.SOURCE_GATHER:
			extra["criterion_kind"] = PickUpAction.CriterionKind.NAME
			extra["criterion_category"] = -1
			extra["resource_name"] = String(resource_name)
		elif source_kind == StockRequestService.SOURCE_QUARRY:
			extra["source"] = ExtractionSourceService.source_for_resource(String(resource_name))
		# Fuori stagione (2026-11-28, richiesta utente: uova fuori primavera, fieno fuori estate...): nessun ordine nuovo e
		# i non presi si tolgono (i presi finiscono il loro giro); alla stagione giusta il livello li richiede da solo.
		if TerrainScatteredResourceService.is_out_of_season(String(resource_name), season):
			for order in orders:
				if not bool(order.get("taken", false)):
					DrawerOrderService.remove(game_data, int(order["id"]))
					changed = true
			continue
		# Cibo raccolto (2026-10-11): se adesso non si trova in nessuna zona, nessun ordine né avviso (lo coprono i giorni di
		# autonomia, _request_food_days); gli ordini non presi rimasti fermi si tolgono.
		if is_food(String(resource_name)) and order_blocked_reason(ctx, source_kind, extra) != "":
			for order in orders:
				if not bool(order.get("taken", false)):
					DrawerOrderService.remove(game_data, int(order["id"]))
					changed = true
			continue
		# Raccolta senza nessun magazzino che la accetti (2026-11-27): resta un solo ordine non preso, il più vecchio, con la
		# X del motivo; gli altri non presi si tolgono (i presi finiscono il loro viaggio). Appena c'è posto riparte da solo.
		if source_kind == StockRequestService.SOURCE_GATHER and not WarehouseSelectionService.any_accepts(ctx.world, String(resource_name)):
			var kept_untaken := false
			for order in orders.duplicate():
				if bool(order.get("taken", false)):
					continue
				if not kept_untaken:
					kept_untaken = true
					continue
				DrawerOrderService.remove(game_data, int(order["id"]))
				orders.erase(order)
				changed = true
		counts = _limit_if_blocked(ctx, counts, orders.size(), source_kind, extra)
		for count in counts:
			_create_zone_order(ctx, now, source_kind, count, -1, extra.duplicate())
			changed = true
	if _request_hunt(ctx, now, stock, claims, open_by_resource.get(StockRequestService.HUNT_GROUP_KEY, [])):
		changed = true
	if _request_fish(ctx, now, stock, claims, open_by_resource.get(StockRequestService.FISH_GROUP_KEY, [])):
		changed = true
	if _request_produce(ctx, now, stock):
		changed = true
	if _request_dry(ctx, now, stock):
		changed = true
	if _request_fuel(ctx, now):
		changed = true
	if _request_toolkits(ctx, now):
		changed = true
	if _request_water(ctx, now, stock):
		changed = true
	if _request_feeders(ctx, now, stock):
		changed = true
	if _request_bedding(ctx, now, stock):
		changed = true
	if _request_manure(ctx, now):
		changed = true
	if _request_live_products(ctx, now):
		changed = true
	if _request_field_seeds(ctx, now, stock):
		changed = true
	if _request_ingredient_stock(ctx, now, stock):
		changed = true
	# Macellazione oltre le soglie "Macella oltre" (2026-11-14, pezzo 2c).
	if SlaughterStockService.plan(ctx.world, ctx.game_data, ctx.individuals):
		changed = true
	if _cancel_stuck_auto_cook_orders(ctx, stock):
		changed = true
	if _request_workstation_food(ctx, stock):
		changed = true
	if _request_food_days(ctx, now, stock):
		changed = true
	if _request_waste(ctx, now, stock):
		changed = true
	_update_fill_names(ctx, stock)
	if changed:
		effects.refresh_pending()


# Ordine che nascerebbe già bloccato (2026-10-11 — nessuno ha l'attrezzo addosso, nessuna zona valida): un solo ordine per
# risorsa, che fa da avviso in coda e in campanella; nessuno se ce n'è già uno aperto. Sbloccato, al giro dopo il magazzino
# aggiunge quelli che mancano.
static func _limit_if_blocked(ctx: GameContext, counts: Array[int], open_orders: int, order_type: String, extra: Dictionary) -> Array[int]:
	if counts.is_empty() or order_blocked_reason(ctx, order_type, extra) == "":
		return counts
	var limited: Array[int] = []
	if open_orders == 0:
		limited.append(counts[0])
	return limited


# Motivo per cui un ordine del magazzino di tipo `order_type` sarebbe bloccato adesso ("" = prendibile): lo stesso della
# riga del cassetto (DrawerOrderJobProvider.zone_blocked_reason), su un ordine di prova in zona automatica.
static func order_blocked_reason(ctx: GameContext, order_type: String, extra: Dictionary) -> String:
	if order_type == DrawerOrderService.TYPE_PRODUCE:
		return produce_static_reason(ctx, String(extra.get("recipe", "")))
	var probe := {"type": order_type, "zone_id": -1}
	probe.merge(extra)
	return DrawerOrderJobProvider.zone_blocked_reason(ctx, order_type, -1, null, probe)


# --- Caccia ---

# Caccia del magazzino (2026-10-11). Per ogni prodotto della caccia con un livello: scoperto = livello − scorta − in arrivo
# (mucchi e carcasse a terra, con una caccia del magazzino in corso), tradotto in carne (StockRequestService.
# get_meat_per_unit); la domanda è il MASSIMO, perché la stessa preda li dà tutti. Ordini "hunt" in zona automatica da 5 a
# STOCK_HUNT_MAX_MEAT carne, chiave HUNT_GROUP_KEY. Destinazione dei prodotti: alla presa, stock_hunt_destination. Dopo un
# ordine finito senza prede, pausa fino a StockRuntimeState.hunt_pause_until. true se ha creato o tolto ordini.
static func _request_hunt(ctx: GameContext, now: float, stock: Dictionary, claims: Dictionary, orders: Array) -> bool:
	var game_data := ctx.game_data
	_log_hunt("--- Inventario, caccia (giorno %.2f) ---" % now)
	if not ButcherDestinationService.is_available(ButcherDestinationService.WAREHOUSE, ctx.world, ctx.folk):
		_log_hunt("magazzino non disponibile: nessuna caccia.")
		return false
	var any_taken := false
	var coverages: Dictionary = {}
	var total_coverage := 0
	for order in orders:
		var coverage := _order_coverage(order, claims, HuntZoneService.MEAT_RESOURCE, 1)
		coverages[int(order["id"])] = coverage
		total_coverage += coverage
		any_taken = any_taken or bool(order.get("taken", false))
		_log_hunt("ordine aperto #%d (%s): copre ancora %d carne." % [int(order["id"]), "preso" if bool(order.get("taken", false)) else "in coda", coverage])
	if orders.is_empty():
		_log_hunt("nessun ordine di caccia del magazzino aperto.")
	var arriving := _hunt_arriving(game_data) if any_taken else {}
	if any_taken:
		_log_hunt("in arrivo (mucchi e carcasse a terra, contati perché c'è una caccia in corso): %s" % str(arriving))
	var demand := 0
	var demand_by_resource: Dictionary = {}
	# Livelli della caccia: quelli del giocatore che agiscono (active_min_levels); la carne cruda = quello che nasce dai
	# prodotti che la usano (StockRequestService.DERIVED_LEVEL_RESOURCES, _derived_meat_breakdown). La riserva propria
	# della carne cruda non c'è più (2026-10-31, richiesta utente: marcirebbe in magazzino).
	var levels := active_min_levels(ctx.world, game_data)
	var meat_level := int(_derived_meat_breakdown(ctx, stock)["total"])
	_log_hunt("livello della carne cruda = per le lavorazioni %d." % meat_level)
	if meat_level > 0:
		levels[HuntZoneService.MEAT_RESOURCE] = meat_level
	for resource_name in levels.keys():
		if StockRequestService.source_kind_for(String(resource_name)) != StockRequestService.SOURCE_HUNT:
			continue
		var have := int(stock.get(resource_name, 0))
		if String(resource_name) == HuntZoneService.MEAT_RESOURCE:
			have += meat_in_workstations(ctx.world)
		var uncovered := int(levels[resource_name]) - have - int(arriving.get(resource_name, 0))
		if String(resource_name) == HuntZoneService.MEAT_RESOURCE:
			_log_hunt("%s: livello %d − in casa %d (depositi %d + focolari/affumicatoi %d) − in arrivo %d = scoperto %d." % [
				resource_name, int(levels[resource_name]), have, int(stock.get(resource_name, 0)), meat_in_workstations(ctx.world),
				int(arriving.get(resource_name, 0)), uncovered,
			])
		else:
			_log_hunt("%s: livello %d − in casa %d − in arrivo %d = scoperto %d." % [
				resource_name, int(levels[resource_name]), have, int(arriving.get(resource_name, 0)), uncovered,
			])
		if uncovered <= 0:
			continue
		var meat := ceili(float(uncovered) * StockRequestService.get_meat_per_unit(String(resource_name)))
		_log_hunt("   -> %d scoperti × %.2f carne per pezzo = %d carne da cacciare." % [
			uncovered, StockRequestService.get_meat_per_unit(String(resource_name)), meat,
		])
		demand_by_resource[resource_name] = meat
		demand = maxi(demand, meat)
	_log_hunt("domanda = il massimo tra i prodotti = %d carne; già coperta dagli ordini aperti: %d." % [demand, total_coverage])
	var changed := false
	for index in range(orders.size() - 1, -1, -1):
		var order: Dictionary = orders[index]
		if bool(order.get("taken", false)):
			continue
		var coverage := int(coverages[int(order["id"])])
		if StockRequestService.is_order_surplus(demand, 0, total_coverage, coverage, int(_margin(StockRequestService.HUNT_MEAT_STEP))) \
				and not _order_too_young(order, demand, now):
			total_coverage -= coverage
			DrawerOrderService.remove(game_data, int(order["id"]))
			orders.remove_at(index)
			changed = true
			if DebugLogging.ENABLED and DebugLogging.SHOW_JOB_BOARD_LOGS:
				print("[JOB BOARD] Magazzino: ordine di caccia #%d tolto (domanda %d carne coperta)." % [int(order["id"]), demand])
			_log_hunt("ordine #%d in coda tolto: di troppo (senza di lui la domanda resta coperta)." % int(order["id"]))
	if now < game_data.stock_runtime.hunt_pause_until:
		_log_hunt("in pausa fino al giorno %.2f (ultima caccia finita senza prede): nessun ordine nuovo." % game_data.stock_runtime.hunt_pause_until)
		return changed
	var counts := StockRequestService.compute_new_order_counts(
		demand, 0, total_coverage, orders.size(), 1, StockRequestService.STOCK_HUNT_MAX_MEAT
	)
	var unlimited_counts := counts.size()
	counts = _limit_if_blocked(
		ctx, counts, orders.size(), DrawerOrderService.TYPE_HUNT, {StockRequestService.ORDER_KEY: StockRequestService.HUNT_GROUP_KEY}
	)
	if counts.size() < unlimited_counts:
		_log_hunt("ordini bloccati (%s): al massimo uno, come avviso." % order_blocked_reason(
			ctx, DrawerOrderService.TYPE_HUNT, {StockRequestService.ORDER_KEY: StockRequestService.HUNT_GROUP_KEY}
		))
	if counts.is_empty():
		_log_hunt("nessun ordine nuovo.")
		return changed
	# Destinazione (2026-10-19, richiesta utente): non più decisa qui. Le cacce del gestore portano la coppia carne/pelli
	# della regola con il segno ":auto" (stock_hunt_destination), letta alla presa dell'ordine: allo scarico i prodotti
	# coprono prima i minimi (HuntProductAllocationService), il resto va dove dice la coppia.
	for count in counts:
		_create_zone_order(ctx, now, DrawerOrderService.TYPE_HUNT, StockRequestService.snap_hunt_count(count), -1, {
			StockRequestService.ORDER_KEY: StockRequestService.HUNT_GROUP_KEY,
		})
		_log_hunt("nuovo ordine di caccia: %d carne (%d arrotondato a passi di %d, massimo %d)." % [
			StockRequestService.snap_hunt_count(count), count, StockRequestService.HUNT_MEAT_STEP, StockRequestService.STOCK_HUNT_MAX_MEAT,
		])
		changed = true
	return changed


# Livelli minimi che agiscono (2026-10-31, richiesta utente): senza i crudi di StockRequestService.DERIVED_LEVEL_RESOURCES
# (carne e pesce crudi si procurano solo per i prodotti che li usano: una riserva marcirebbe in magazzino) e senza i prodotti
# con ricetta che non hanno una postazione completa (level_lock_reason; il cassetto Scorte ne spegne il campo). I livelli
# restano salvati: tornano ad agire quando l'edificio è finito.
static func active_min_levels(world: World, game_data: GameData) -> Dictionary:
	var levels := game_data.stock_min_levels.duplicate()
	for resource_name in game_data.stock_min_levels.keys():
		if StockRequestService.DERIVED_LEVEL_RESOURCES.has(String(resource_name)) \
				or level_lock_reason(world, null, String(resource_name)) != "":
			levels.erase(resource_name)
	return levels


# Motivo per cui il livello di `resource_name` è spento ("" = attivo): prodotto con ricetta senza una postazione completa
# che la fa (ProductionService.has_built_workstation_for). `folk` per il nome dell'edificio (null = testo senza nome).
static func level_lock_reason(world: World, folk: Folk, resource_name: String) -> String:
	var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	if rules == null or rules.recipe_inputs.is_empty() or ProductionService.has_built_workstation_for(world, resource_name):
		return ""
	if folk == null:
		return "-"
	var building_name := ProductionService.known_workstation_display_name(resource_name, folk)
	if building_name == "":
		return GameContext.tr_text("warehouse_level_needs_building_unknown")
	return GameContext.tr_text("warehouse_level_needs_building").format({"building": building_name})


static func _log_hunt(text: String, tag: String = "HUNT") -> void:
	if DebugLogging.ENABLED and DebugLogging.SHOW_STOCK_HUNT_LOGS:
		print("[WM %s] %s" % [tag, text])


# --- Pesca ---

# Pesca del magazzino (2026-10-31, richiesta utente — pesca nel gestore scorte, passo 1), come la caccia ma con un prodotto
# solo: livello del pesce crudo = pesce per pesce cotto, affumicato ed essiccato (_derived_meat_breakdown); in casa = depositi + focolari e affumicatoi; scoperto meno gli ordini aperti = ordini "fish" in
# zona automatica da 5 a STOCK_FISH_MAX, chiave FISH_GROUP_KEY. Niente pausa (un ordine senza pesci torna in coda, spento,
# e ne tiene il posto). Destinazione: alla presa, stock_fish_destination. true se ha creato o tolto ordini.
static func _request_fish(ctx: GameContext, now: float, stock: Dictionary, claims: Dictionary, orders: Array) -> bool:
	var game_data := ctx.game_data
	var fish := StockRequestService.FISH_GROUP_KEY
	_log_hunt("--- Inventario, pesca (giorno %.2f) ---" % now, "FISH")
	var coverages: Dictionary = {}
	var total_coverage := 0
	for order in orders:
		var coverage := _order_coverage(order, claims, fish, 1)
		coverages[int(order["id"])] = coverage
		total_coverage += coverage
		_log_hunt("ordine aperto #%d (%s): copre ancora %d pesci." % [int(order["id"]), "preso" if bool(order.get("taken", false)) else "in coda", coverage], "FISH")
	var level := int(_derived_meat_breakdown(ctx, stock, fish)["total"])
	var in_workstations := meat_in_workstations(ctx.world, fish)
	var have := int(stock.get(fish, 0)) + in_workstations
	var demand := maxi(level - have, 0)
	_log_hunt("livello del pesce crudo = per le lavorazioni %d; in casa %d (depositi %d + focolari/affumicatoi %d); scoperto %d; già coperto dagli ordini aperti %d." % [
		level, have, int(stock.get(fish, 0)), in_workstations, demand, total_coverage,
	], "FISH")
	var changed := false
	for index in range(orders.size() - 1, -1, -1):
		var order: Dictionary = orders[index]
		if bool(order.get("taken", false)):
			continue
		var coverage := int(coverages[int(order["id"])])
		if StockRequestService.is_order_surplus(demand, 0, total_coverage, coverage, int(_margin(StockRequestService.HUNT_MEAT_STEP))) \
				and not _order_too_young(order, demand, now):
			total_coverage -= coverage
			DrawerOrderService.remove(game_data, int(order["id"]))
			orders.remove_at(index)
			changed = true
			_log_hunt("ordine #%d in coda tolto: di troppo (senza di lui la domanda resta coperta)." % int(order["id"]), "FISH")
	var extra := {StockRequestService.ORDER_KEY: fish}
	var counts := StockRequestService.compute_new_order_counts(
		demand, 0, total_coverage, orders.size(), 1, StockRequestService.STOCK_FISH_MAX
	)
	var unlimited_counts := counts.size()
	counts = _limit_if_blocked(ctx, counts, orders.size(), DrawerOrderService.TYPE_FISH, extra)
	if counts.size() < unlimited_counts:
		_log_hunt("ordini bloccati (%s): al massimo uno, come avviso." % order_blocked_reason(ctx, DrawerOrderService.TYPE_FISH, extra), "FISH")
	if counts.is_empty():
		_log_hunt("nessun ordine nuovo.", "FISH")
		return changed
	for count in counts:
		_create_zone_order(ctx, now, DrawerOrderService.TYPE_FISH, StockRequestService.snap_hunt_count(count), -1, extra.duplicate())
		_log_hunt("nuovo ordine di pesca: %d pesci (%d arrotondato a passi di %d, massimo %d)." % [
			StockRequestService.snap_hunt_count(count), count, StockRequestService.HUNT_MEAT_STEP, StockRequestService.STOCK_FISH_MAX,
		], "FISH")
		changed = true
	return changed


# Destinazione delle pesche del gestore scorte: allo scarico il pesce copre prima i minimi (HuntProductAllocationService),
# il resto va dove dice la regola "Pesce in eccesso" (GameData.stock_excess_fish_destination), con le parti non più
# disponibili sul magazzino e il segno ":auto" (ButcherDestinationService.resolve_stock).
static func stock_fish_destination(ctx: GameContext) -> String:
	return ButcherDestinationService.resolve_stock(ctx.game_data.stock_excess_fish_destination, ctx.world, ctx.folk)


# Coppia carne/pelli per ciò che avanza dalle cacce del gestore scorte (GameData.stock_excess_meat_destination), con le
# parti non più disponibili sul magazzino e il segno ":auto" (ButcherDestinationService.resolve_stock).
static func stock_hunt_destination(ctx: GameContext) -> String:
	return ButcherDestinationService.resolve_stock(ctx.game_data.stock_excess_meat_destination, ctx.world, ctx.folk)


# Carne cruda nei depositi di focolari e affumicatoi (2026-10-19, richiesta utente): conta per la riserva di carne cruda
# della caccia, così la carne portata lì non fa nascere cacce inutili. Quella sull'essiccatoio no: conta già come carne in
# essiccazione per la carne essiccata. `resource_name` (2026-10-31): anche il pesce crudo per la pesca.
static func meat_in_workstations(world: World, resource_name: String = HuntZoneService.MEAT_RESOURCE) -> int:
	var total := 0
	for building in world.buildings:
		if building.is_demolished or building.rules == null:
			continue
		if building.building_type_name != "campfire" and building.building_type_name != "smokehouse":
			continue
		var entry: Variant = building.stored_resources.get(resource_name, null)
		if entry is Dictionary:
			total += int((entry as Dictionary).get("quantity", 0))
	return total


# Prodotti della caccia già a terra: risorse dei mucchi e resa delle carcasse non ancora macellate (ButcherAction.
# compute_yields). Nome -> quantità.
static func _hunt_arriving(game_data: GameData) -> Dictionary:
	var arriving: Dictionary = {}
	for pile in game_data.ground_piles:
		if GroundPileService.is_locked(pile):
			continue
		for resource_name in pile.resources.keys():
			arriving[resource_name] = int(arriving.get(resource_name, 0)) + pile.get_quantity(String(resource_name))
		for carcass in pile.carcasses:
			var yields := ButcherAction.compute_yields(String(carcass.get("species", "")), int(carcass.get("age_band", -1)))
			for resource_name in yields.keys():
				arriving[resource_name] = int(arriving.get(resource_name, 0)) + int(yields[resource_name])
	return arriving


# Livello effettivo della carne cruda per la caccia (2026-10-11, eccezione di StockRequestService.DERIVED_LEVEL_RESOURCES):
# per ogni prodotto con un livello che ha la carne tra gli ingredienti (carne cotta, affumicata, essiccata), i pezzi che
# mancano (livello − scorta − in produzione fattibile − in essiccazione o in viaggio verso l'essiccatoio) × carne per pezzo,
# più la carne già impegnata (ordini sulle postazioni, ordini "Produci" fattibili, trasporti verso l'essiccatoio), così che
# "livello − carne in deposito" dia la carne da cacciare. {"total": livello effettivo della carne, "dry": carne mancante
# per l'essiccatoio, "other": carne mancante per le ricette con lavoro (carne cotta, affumicata)}.
# `ingredient` (2026-10-31): la carne cruda per la caccia, o il pesce crudo per la pesca (pesce cotto, affumicato, essiccato).
static func _derived_meat_breakdown(ctx: GameContext, stock: Dictionary, ingredient: String = HuntZoneService.MEAT_RESOURCE) -> Dictionary:
	var game_data := ctx.game_data
	var meat := ingredient
	var log_tag := "HUNT" if ingredient == HuntZoneService.MEAT_RESOURCE else "FISH"
	var in_production := _units_in_production(ctx, true)
	var needed := 0
	var needed_dry := 0
	var levels := active_min_levels(ctx.world, game_data)
	for resource_name in levels.keys():
		var rules := CaloricCalculator.get_caloric_source_rules(String(resource_name))
		if rules == null or not rules.recipe_inputs.has(meat):
			continue
		var have := int(stock.get(resource_name, 0)) + int(in_production.get(resource_name, 0))
		if rules.recipe_auto_progress_days > 0:
			have += dry_in_racks(ctx.world, String(resource_name), meat) + dry_traveling(ctx.individuals, String(resource_name))
			for order in game_data.drawer_orders:
				if String(order.get("type", "")) == DrawerOrderService.TYPE_TRANSPORT and String(order.get("recipe", "")) == String(resource_name):
					have += int(order.get("quantity", 0))
		var missing := int(levels[resource_name]) - have
		_log_hunt("  lavorazione %s: livello %d − ce l'ho %d (scorta %d + in produzione/essiccazione/viaggio/trasporti %d) = mancano %d × %d %s." % [
			resource_name, int(levels[resource_name]), have, int(stock.get(resource_name, 0)),
			have - int(stock.get(resource_name, 0)), maxi(missing, 0), int(rules.recipe_inputs[meat]), meat,
		], log_tag)
		if missing > 0:
			needed += missing * int(rules.recipe_inputs[meat])
			if rules.recipe_auto_progress_days > 0:
				needed_dry += missing * int(rules.recipe_inputs[meat])
	# Ordini già sulle postazioni senza l'ingrediente (2026-10-31, richiesta utente — una cottura presa senza carne contava
	# come "in produzione" e toglieva la caccia): quello che manca loro, tolto quanto ha in mano chi ci lavora, e che
	# nemmeno il deposito copre, va procurato. La parte coperta dal deposito la conta già "in deposito già impegnata" qui sotto.
	var unfed := maxi(_workstation_missing(ctx, meat) - int(stock.get(meat, 0)), 0)
	if unfed > 0:
		_log_hunt("  %s che manca alle postazioni e non c'è in deposito: %d." % [meat, unfed], log_tag)
		needed += unfed
	if needed <= 0:
		_log_hunt("  %s per le lavorazioni: 0 (nessun prodotto sotto livello)." % meat, log_tag)
		return {"total": 0, "dry": 0, "other": 0}
	var free := int(_production_available(ctx, stock).get(meat, 0))
	for order in game_data.drawer_orders:
		if String(order.get("type", "")) == DrawerOrderService.TYPE_TRANSPORT and not order.has(FuelStockService.FUEL_TARGET_KEY) \
				and not DrawerOrderService.is_player_transport_order(order) and String(order.get("resource", "")) == meat:
			free -= int(order.get("quantity", 0))
	free = maxi(free, 0)
	_log_hunt("  %s per le lavorazioni: %d mancanti + in deposito già impegnata %d (in deposito %d − libera %d) = %d." % [
		meat, needed, maxi(int(stock.get(meat, 0)) - free, 0), int(stock.get(meat, 0)), free, needed + maxi(int(stock.get(meat, 0)) - free, 0),
	], log_tag)
	return {"total": needed + maxi(int(stock.get(meat, 0)) - free, 0), "dry": needed_dry, "other": needed - needed_dry}


# `resource_name` che manca agli ordini sulle postazioni complete (ProductionService.get_missing_inputs: oltre a quello che
# hanno nel deposito), meno quanto ne hanno in mano i lavoratori di quegli ordini (giro di rifornimento in corso).
static func _workstation_missing(ctx: GameContext, resource_name: String) -> int:
	var total := 0
	for building in ctx.world.buildings:
		if building.is_demolished or building.rules == null or not building.rules.is_workstation or not building.is_complete:
			continue
		var missing := int(ProductionService.get_missing_inputs(building).get(resource_name, 0))
		if missing <= 0:
			continue
		var worker_ids: Dictionary = {}
		for order_key in ProductionService.get_order_keys(building):
			worker_ids[ProductionService.get_order_worker_id(building, order_key)] = true
		for individual in ctx.individuals:
			if worker_ids.has(individual.id):
				missing -= individual.get_carried_quantity(resource_name)
		total += maxi(missing, 0)
	return total


# --- Produzione ---

# Produzione del magazzino (2026-10-11). Per ogni prodotto con ricetta (StockRequestService.SOURCE_PRODUCE) con un livello:
# scoperto = livello − scorta − già in produzione (unità ancora da fare degli ordini sulle postazioni per quella ricetta +
# quantità degli ordini "Produci" del cassetto non presi, di chiunque). Ordini "Produci" del cassetto con ORDER_KEY e
# "Porta al deposito". Gli ingredienti NON si procurano mai. Esempio (corda: 3 fibre ciascuna, livello 5, 8 fibre): "Corda
# ×2" parte subito; per le altre 3 un solo ordine fermo "Corda ×3 · Mancano: 7 Fibre vegetali". Regole:
#   - prenotazione: gli ingredienti vanno prima agli ordini sulle postazioni (quello che manca loro), poi agli ordini non
#     presi dal più vecchio (quelli a mano prenotano tutto; quelli del magazzino la parte fattibile);
#   - riduzione: un ordine fermo del magazzino che può fare almeno 1 pezzo si riduce a quella quantità e parte; il resto
#     torna, al giro dopo, un solo ordine fermo;
#   - mai più di un ordine fermo per prodotto (anche per postazione o attrezzo mancanti). Gli ordini a mano non si toccano.
# Il motivo "Mancano: …" dell'ordine fermo (calcolato con le prenotazioni) resta nell'ordine (StockRequestService.MISSING_KEY),
# letto dalla riga della coda e dalla campanella. true se ha creato, ridotto o tolto ordini.
# Attrezzi del villaggio in uso (2026-10-24, regola concordata con l'utente): nome -> pezzi fuori dai depositi che ci
# torneranno da soli, quindi contano nella scorta per il minimo (non tra gli ingredienti disponibili):
#   - in cintura in prestito (HumanIndividual.borrowed_tools, regola "Riponi gli attrezzi presi per un lavoro" accesa),
#     anche mentre li sta riportando (dal 2026-11-01 la voce resta nei prestiti fino al deposito); solo finché è in
#     cintura o lo sta prendendo, per non contarlo due volte appena depositato;
#   - mezzo da traino agganciato (towed_resource: torna sempre, appoggio o magazzino).
# Non contano gli attrezzi di proprietà (presi con la regola spenta o dati dal giocatore), la sacca presa con la sua regola,
# i capi indossati, i pezzi rotti.
static func in_use_stock(individuals: Array) -> Dictionary:
	var in_use: Dictionary = {}
	for member in individuals:
		var human := member as HumanIndividual
		if human == null:
			continue
		var returning: Dictionary = {}
		for task in JobWorkScanService.open_tasks(human):
			if task.context.has(ToolFetchService.BORROWED_TOOL_RETURN_KEY):
				returning[String(task.context.get("tool_resource_name", ""))] = true
		for entry in human.borrowed_tools:
			var borrowed_name := String(entry.get("tool_name", ""))
			if borrowed_name == "":
				continue
			if returning.has(borrowed_name) and ToolFetchService.find_belt_slot_by_name(human, borrowed_name) == -1:
				continue
			in_use[borrowed_name] = int(in_use.get(borrowed_name, 0)) + 1
		if human.towed_resource != "":
			in_use[human.towed_resource] = int(in_use.get(human.towed_resource, 0)) + 1
	return in_use


static func _request_produce(ctx: GameContext, now: float, stock: Dictionary) -> bool:
	var game_data := ctx.game_data
	var changed := false
	var available := _workstation_free_stock(ctx.world, stock)
	for order in game_data.drawer_orders:
		if String(order.get("type", "")) != DrawerOrderService.TYPE_PRODUCE:
			continue
		var order_recipe := String(order.get("recipe", ""))
		var order_quantity := maxi(int(order.get("quantity", 1)), 1)
		var order_fuel := _recipe_fuel_per_cycle(ctx.world, order_recipe)
		if not order.has(StockRequestService.ORDER_KEY):
			_reserve_recipe(available, order_recipe, order_quantity, order_fuel)
			continue
		var makeable := _makeable_units(order_recipe, order_quantity, available, order_fuel)
		if makeable > 0:
			if makeable < order_quantity:
				order["quantity"] = makeable
				changed = true
				if DebugLogging.ENABLED and DebugLogging.SHOW_JOB_BOARD_LOGS:
					print("[JOB BOARD] Magazzino: ordine #%d %s ridotto a ×%d (la parte fattibile)." % [int(order["id"]), order_recipe, makeable])
			_reserve_recipe(available, order_recipe, makeable, order_fuel)
			order[StockRequestService.MISSING_KEY] = ""
		else:
			order[StockRequestService.MISSING_KEY] = _produce_missing_text(order_recipe, order_quantity, available, order_fuel)
	var in_production := _units_in_production(ctx)
	var in_use := in_use_stock(ctx.individuals)
	# Livello spento (2026-10-31: nessuna postazione completa) = 0, così gli ordini del magazzino già in coda si tolgono.
	var active_levels := active_min_levels(ctx.world, game_data)
	# Scorta di ingredienti nelle postazioni (2026-12-12, richiesta utente — il forno fa macinare): la somma dei livelli
	# delle postazioni fa da minimo, il più alto tra questo e quello del WM; spenta come il minimo senza la postazione.
	var station_levels := IngredientStockService.production_levels(ctx.world)
	var level_names: Array = game_data.stock_min_levels.keys()
	for station_ingredient in station_levels.keys():
		if level_lock_reason(ctx.world, null, String(station_ingredient)) != "":
			station_levels.erase(station_ingredient)
		elif not level_names.has(station_ingredient):
			level_names.append(station_ingredient)
	for resource_name in level_names:
		var recipe := String(resource_name)
		if StockRequestService.source_kind_for(recipe) != StockRequestService.SOURCE_PRODUCE:
			continue
		var level := maxi(int(active_levels.get(resource_name, 0)), int(station_levels.get(resource_name, 0)))
		# Attrezzi del villaggio in uso (2026-10-24): fanno scorta, torneranno al deposito da soli.
		var quantity := int(stock.get(recipe, 0)) + int(in_use.get(recipe, 0))
		var wm_orders: Array = []
		for order in game_data.drawer_orders:
			if String(order.get("type", "")) == DrawerOrderService.TYPE_PRODUCE and String(order.get("recipe", "")) == recipe \
					and order.has(StockRequestService.ORDER_KEY):
				wm_orders.append(order)
		# Ricetta di una postazione non ancora scoperta (2026-10-22): nessun ordine, e via quelli del magazzino già in coda
		# (salvataggi di prima). Il livello resta salvato e torna ad agire con l'idea. Gli ordini a mano non si toccano.
		if not ProductionService.is_recipe_known(recipe, ctx.folk):
			for order in wm_orders:
				DrawerOrderService.remove(game_data, int(order["id"]))
				changed = true
			continue
		var coverage := int(in_production.get(recipe, 0))
		for index in range(wm_orders.size() - 1, -1, -1):
			var order: Dictionary = wm_orders[index]
			var order_quantity := maxi(int(order.get("quantity", 1)), 1)
			if StockRequestService.is_order_surplus(level, quantity, coverage, order_quantity, int(_margin(1))) \
					and not _order_too_young(order, level, now):
				coverage -= order_quantity
				DrawerOrderService.remove(game_data, int(order["id"]))
				wm_orders.remove_at(index)
				changed = true
		var uncovered := level - quantity - coverage
		if uncovered <= 0:
			continue
		var max_quantity := maxi(_best_produce_quantity(ctx.world, recipe), 1)
		var has_waiting := false
		for order in wm_orders:
			if String(order.get(StockRequestService.MISSING_KEY, "")) != "":
				has_waiting = true
		# Postazione o attrezzo che mancano: un solo ordine fermo, nessuno se ce n'è già uno.
		if produce_static_reason(ctx, recipe) != "":
			if wm_orders.is_empty():
				_create_produce_order(ctx, now, recipe, mini(uncovered, max_quantity), {StockRequestService.ORDER_KEY: recipe})
				changed = true
			continue
		var fuel_per_cycle := _recipe_fuel_per_cycle(ctx.world, recipe)
		var order_count := wm_orders.size()
		while uncovered > 0 and order_count < StockRequestService.MAX_ORDERS_PER_RESOURCE:
			var makeable := _makeable_units(recipe, mini(uncovered, max_quantity), available, fuel_per_cycle)
			if makeable <= 0:
				break
			_reserve_recipe(available, recipe, makeable, fuel_per_cycle)
			_create_produce_order(ctx, now, recipe, makeable, {StockRequestService.ORDER_KEY: recipe, StockRequestService.MISSING_KEY: ""})
			uncovered -= makeable
			order_count += 1
			changed = true
		if uncovered > 0 and not has_waiting and order_count < StockRequestService.MAX_ORDERS_PER_RESOURCE:
			var waiting_quantity := mini(uncovered, max_quantity)
			_create_produce_order(ctx, now, recipe, waiting_quantity, {
				StockRequestService.ORDER_KEY: recipe,
				StockRequestService.MISSING_KEY: _produce_missing_text(recipe, waiting_quantity, available, fuel_per_cycle),
			})
			changed = true
	return changed


# Scorte meno quello che manca agli ordini già sulle postazioni (lo preleverà chi li fa).
static func _workstation_free_stock(world: World, stock: Dictionary) -> Dictionary:
	var available := stock.duplicate()
	for building in world.buildings:
		if building.is_demolished or building.rules == null or not building.rules.is_workstation or not building.is_complete:
			continue
		var asked := ProductionService.get_missing_inputs(building)
		for name in asked.keys():
			available[name] = maxi(int(available.get(name, 0)) - int(asked[name]), 0)
	return available


# Scorte libere per nuovi ordini "Produci": quelle delle postazioni (_workstation_free_stock) meno gli ingredienti
# prenotati dagli ordini "Produci" del cassetto non presi e fattibili.
static func _production_available(ctx: GameContext, stock: Dictionary) -> Dictionary:
	var available := _workstation_free_stock(ctx.world, stock)
	for order in ctx.game_data.drawer_orders:
		if String(order.get("type", "")) != DrawerOrderService.TYPE_PRODUCE:
			continue
		if order.has(StockRequestService.ORDER_KEY) and String(order.get(StockRequestService.MISSING_KEY, "")) != "":
			continue
		var recipe := String(order.get("recipe", ""))
		_reserve_recipe(available, recipe, maxi(int(order.get("quantity", 1)), 1), _recipe_fuel_per_cycle(ctx.world, recipe))
	return available


# Combustibile per ciclo di `recipe` sulla postazione che la farebbe adesso (0 se nessuna o se non ne serve).
static func _recipe_fuel_per_cycle(world: World, recipe: String) -> float:
	var building := DrawerOrderService.choose_produce_building(world, recipe, 1, {})
	return ProductionService.get_required_fuel(building, recipe) if building != null else 0.0


# Pezzi di `recipe` (fino a `max_units`) che le scorte `available` coprono per intero, combustibile compreso.
static func _makeable_units(recipe: String, max_units: int, available: Dictionary, fuel_per_cycle: float) -> int:
	for units in range(max_units, 0, -1):
		if StockRequestService.missing_for_recipe(recipe, units, available, fuel_per_cycle).is_empty():
			return units
	return 0


# Toglie da `available` gli ingredienti e il combustibile di `units` pezzi di `recipe` (combustibile: prima le risorse che
# bruciano di più, mai gli ingredienti della ricetta).
static func _reserve_recipe(available: Dictionary, recipe: String, units: int, fuel_per_cycle: float) -> void:
	var rules := CaloricCalculator.get_caloric_source_rules(recipe)
	if rules == null or units <= 0:
		return
	for input_name in rules.recipe_inputs.keys():
		var name := String(input_name)
		available[name] = maxi(int(available.get(name, 0)) - int(rules.recipe_inputs[input_name]) * units, 0)
	var fuel_needed := fuel_per_cycle * float(units)
	if fuel_needed <= 0.0:
		return
	var fuels: Array = []
	for name in available.keys():
		var fuel_rules := CaloricCalculator.get_caloric_source_rules(String(name))
		if fuel_rules != null and fuel_rules.fuel_value > 0.0 and not rules.recipe_inputs.has(name):
			fuels.append(name)
	fuels.sort_custom(func(a, b) -> bool:
		return CaloricCalculator.get_caloric_source_rules(String(a)).fuel_value > CaloricCalculator.get_caloric_source_rules(String(b)).fuel_value
	)
	for name in fuels:
		if fuel_needed <= 0.0:
			break
		var value := CaloricCalculator.get_caloric_source_rules(String(name)).fuel_value
		var take := mini(int(available[name]), ceili(fuel_needed / value))
		available[name] = int(available[name]) - take
		fuel_needed -= float(take) * value


# Unità ancora da produrre per ricetta: ordini sulle postazioni (con o senza lavoratore) + ordini "Produci" del cassetto
# non ancora presi. `ready_only`: senza gli ordini del magazzino fermi per i materiali (non produrranno finché non arrivano).
static func _units_in_production(ctx: GameContext, ready_only: bool = false) -> Dictionary:
	var units: Dictionary = {}
	for building in ctx.world.buildings:
		if building.is_demolished or building.rules == null or not building.rules.is_workstation:
			continue
		for order_key in ProductionService.get_order_keys(building):
			var recipe := ProductionService.get_order_recipe(building, order_key)
			units[recipe] = int(units.get(recipe, 0)) + ProductionService.get_order_units(building, order_key)
	for order in ctx.game_data.drawer_orders:
		if String(order.get("type", "")) == DrawerOrderService.TYPE_PRODUCE:
			if ready_only and String(order.get(StockRequestService.MISSING_KEY, "")) != "":
				continue
			var recipe := String(order.get("recipe", ""))
			units[recipe] = int(units.get(recipe, 0)) + maxi(int(order.get("quantity", 1)), 1)
	return units


# Quantità massima di un ordine di `recipe` sulla postazione migliore che la fa (0 = nessuna postazione).
static func _best_produce_quantity(world: World, recipe: String) -> int:
	var best := 0
	for building in world.buildings:
		if ProductionService.can_produce_at(building, recipe):
			best = maxi(best, ProductionService.get_max_order_quantity(building))
	return best


# Motivo per cui un ordine "Produci" del magazzino di `recipe` sarebbe fermo per la postazione o l'attrezzo ("" = no).
static func produce_static_reason(ctx: GameContext, recipe: String) -> String:
	var building := DrawerOrderService.choose_produce_building(ctx.world, recipe, 1, {})
	if building == null:
		return no_building_reason(ctx, recipe)
	var tool_reason := ToolFetchService.blocked_reason(
		ctx, BuildingToolkitService.filter_uncovered(building, ToolFetchService.recipe_tool_categories(recipe)), DrawerOrderService.TYPE_PRODUCE
	)
	if tool_reason != "" and DrawerOrderService.choose_produce_building(ctx.world, recipe, 1, {}, true) == null:
		return tool_reason
	return ""


# Nessuna postazione per `recipe` (2026-10-22): "Nessun Affumicatoio costruito" se non ce n'è nessuna completa,
# "Nessun edificio libero" se ci sono ma sono occupate o piene.
static func no_building_reason(ctx: GameContext, recipe: String) -> String:
	if not ProductionService.has_built_workstation_for(ctx.world, recipe):
		var building_name := ProductionService.known_workstation_display_name(recipe, ctx.folk)
		if building_name != "":
			return GameContext.tr_text("drawer_order_no_building_built").format({"building": building_name})
	return GameContext.tr_text("drawer_order_no_free_building")


# Motivo per cui l'ordine "Produci" del magazzino `order` è fermo ("" = no): postazione o attrezzo, altrimenti i materiali
# calcolati dall'ultimo giro del magazzino con le prenotazioni (StockRequestService.MISSING_KEY).
static func produce_order_reason(ctx: GameContext, order: Dictionary) -> String:
	var static_reason := produce_static_reason(ctx, String(order.get("recipe", "")))
	if static_reason != "":
		return static_reason
	return String(order.get(StockRequestService.MISSING_KEY, ""))


# "Mancano: 6 Fibre vegetali, combustibile 3" per `recipe` × `quantity` con le scorte `available`; "" se c'è tutto.
static func _produce_missing_text(recipe: String, quantity: int, available: Dictionary, fuel_per_cycle: float) -> String:
	var missing := StockRequestService.missing_for_recipe(recipe, quantity, available, fuel_per_cycle)
	if missing.is_empty():
		return ""
	var parts: Array[String] = []
	for name in missing.keys():
		if String(name) == StockRequestService.FUEL_KEY:
			parts.append("%s %s" % [GameContext.tr_text("pending_material_fuel"), str(snappedf(float(missing[name]), 0.1))])
		else:
			parts.append("%d %s" % [int(missing[name]), IconRegistry.get_resource_display_name(String(name))])
	return GameContext.tr_text("drawer_order_missing_materials").format({"materials": ", ".join(parts)})


# --- Essiccatoio e combustibile (ordini "transport") ---

# Essiccatoio del magazzino (2026-10-11). Prodotti ad avanzamento automatico (StockRequestService.SOURCE_DRY: carne e pelle
# essiccate): sotto livello, con l'ingrediente crudo in deposito e un essiccatoio con posto, il magazzino crea un ordine
# "transport" del cassetto: trasporto deposito → essiccatoio (la Transport Task esistente, con ripetizione fino alla
# quantità), che la coda assegna come gli altri. Calcolo: scoperto = livello − scorta − in essiccazione (ingrediente nel
# magazzino degli essiccatoi) − in viaggio (trasporti del magazzino, STOCK_DRY_KEY) − ordini "transport" aperti; un solo
# ordine aperto per prodotto. Ingrediente mancante, essiccatoio pieno o assente: nessun ordine, una voce in campanella
# (StockRuntimeState.dry_warnings, ricalcolata a ogni giro). I prodotti pronti restano nell'essiccatoio (contano nelle
# scorte, VillageStockService). La presa toglie l'ordine dal cassetto, come la produzione.
static func _request_dry(ctx: GameContext, now: float, stock: Dictionary) -> bool:
	var game_data := ctx.game_data
	var warnings := game_data.stock_runtime.dry_warnings
	var changed := false
	warnings.clear()
	# Senza essiccatoio completo il livello è spento (2026-10-31, active_min_levels): nessun trasporto né avviso.
	var active_levels := active_min_levels(ctx.world, game_data)
	for resource_name in active_levels.keys():
		var recipe := String(resource_name)
		if StockRequestService.source_kind_for(recipe) != StockRequestService.SOURCE_DRY:
			continue
		var ingredient := dry_ingredient(recipe)
		if ingredient == "":
			continue
		var level := int(active_levels[resource_name])
		var open_orders: Array = []
		var pending := 0
		for order in game_data.drawer_orders:
			if String(order.get("type", "")) == DrawerOrderService.TYPE_TRANSPORT and String(order.get("recipe", "")) == recipe:
				open_orders.append(order)
				pending += int(order.get("quantity", 0))
		# Coperto senza gli ordini aperti (la loro quantità non deve far sembrare il livello raggiunto e farli togliere).
		var covered_without := int(stock.get(recipe, 0)) + dry_in_racks(ctx.world, recipe, ingredient) + dry_traveling(ctx.individuals, recipe)
		var covered := covered_without + pending
		# Ordini non presi da togliere: di troppo anche senza di loro (con il margine di un pezzo e non appena nati), o che
		# non possono più partire (essiccatoio senza posto, niente da portare: diventano l'avviso in campanella).
		for order in open_orders.duplicate():
			if not order.has(StockRequestService.ORDER_KEY):
				continue
			var surplus := covered_without >= level + _margin(1) and not _order_too_young(order, level, now)
			if surplus or transport_order_pick(ctx.world, null, order).is_empty():
				DrawerOrderService.remove(game_data, int(order["id"]))
				open_orders.erase(order)
				covered -= int(order.get("quantity", 0))
				changed = true
		if covered >= level or not open_orders.is_empty():
			continue
		var racks := _dry_racks(ctx.world, recipe)
		if racks.is_empty():
			warnings[recipe] = GameContext.tr_text("pending_stock_dry_no_rack")
			continue
		var room := 0
		for rack in racks:
			room = maxi(room, BuildingStorageService.get_max_depositable(rack, ingredient))
		if room <= 0:
			warnings[recipe] = GameContext.tr_text("pending_stock_dry_rack_full")
			continue
		var available := int(stock.get(ingredient, 0))
		if available <= 0:
			warnings[recipe] = GameContext.tr_text("pending_stock_dry_missing").format({"resource": IconRegistry.get_resource_display_name(ingredient)})
			continue
		var quantity := mini(level - covered, mini(available, room))
		var order_id := game_data.next_drawer_order_id
		game_data.next_drawer_order_id += 1
		var dry_order := {
			"id": order_id, "type": DrawerOrderService.TYPE_TRANSPORT, "recipe": recipe, "resource": ingredient, "quantity": quantity,
			StockRequestService.ORDER_KEY: recipe, StockRequestService.CREATED_AT_KEY: now,
		}
		mark_inventory_pending(game_data, dry_order)
		game_data.drawer_orders.append(dry_order)
		changed = true
		if DebugLogging.ENABLED and DebugLogging.SHOW_JOB_BOARD_LOGS:
			print("[JOB BOARD] Ordine del cassetto #%d: porta %d %s all'essiccatoio, dal magazzino per %s." % [order_id, quantity, ingredient, recipe])
	return changed


# Regola "Combustibile negli edifici che lo usano" (2026-10-16): decide FuelStockService; qui solo il cassetto. Gli ordini
# sono "transport" con FuelStockService.FUEL_TARGET_KEY (edificio da rifornire) e FUEL_AMOUNT_KEY (combustibile da
# portare), senza ORDER_KEY: non hanno un livello di scorta. true se ha creato o tolto ordini.
static func _request_fuel(ctx: GameContext, now: float) -> bool:
	var game_data := ctx.game_data
	var open_orders: Array = game_data.drawer_orders.filter(func(order: Dictionary) -> bool: return order.has(FuelStockService.FUEL_TARGET_KEY))
	var plan := FuelStockService.plan_orders(ctx.world, game_data, open_orders, FuelStockService.traveling_fuel(ctx.individuals))
	for order_id in plan["remove"]:
		DrawerOrderService.remove(game_data, int(order_id))
	for need in plan["create"]:
		var order_id := game_data.next_drawer_order_id
		game_data.next_drawer_order_id += 1
		var fuel_order := {
			"id": order_id, "type": DrawerOrderService.TYPE_TRANSPORT, FuelStockService.FUEL_TARGET_KEY: int(need[FuelStockService.FUEL_TARGET_KEY]),
			FuelStockService.FUEL_AMOUNT_KEY: float(need[FuelStockService.FUEL_AMOUNT_KEY]), StockRequestService.CREATED_AT_KEY: now,
		}
		mark_inventory_pending(game_data, fuel_order)
		game_data.drawer_orders.append(fuel_order)
		if DebugLogging.ENABLED and DebugLogging.SHOW_JOB_BOARD_LOGS:
			print("[JOB BOARD] Ordine del cassetto #%d: porta %.1f di combustibile a %s #%d." % [
				order_id, float(need[FuelStockService.FUEL_AMOUNT_KEY]), (need["building"] as Building).building_type_name,
				int(need[FuelStockService.FUEL_TARGET_KEY]),
			])
	return not (plan["remove"] as Array).is_empty() or not (plan["create"] as Array).is_empty()


# Regola "Acqua per tettoia" (2026-11-07, WaterShelterStockService): ordini "transport" con WATER_TARGET_KEY (la tettoia) e
# "quantity" (giare da riempire); senza ORDER_KEY. Un ordine aperto per tettoia, aggiornato a ogni inventario. true se ha
# cambiato ordini.
# Log [WATER] dell'inventario (2026-11-16, acqua come risorsa — passo 2): solo quando cambia qualcosa negli ordini.
static func _log_water_plan(ctx: GameContext, game_data: GameData, plan: Dictionary) -> void:
	if (plan["create"] as Array).is_empty() and (plan["update"] as Array).is_empty() and (plan["remove"] as Array).is_empty() \
			and int(plan["missing"]) <= 0:
		return
	for building in ctx.world.buildings:
		var target := 0
		if WaterShelterStockService.is_served(building):
			target = WaterShelterStockService.target_for(building, game_data)
		elif WaterShelterStockService.is_served_jars(building):
			target = WaterShelterStockService.jars_target(building, game_data)
		if target <= 0:
			continue
		print("[WATER] WM: %s #%d acqua %d/%d, livello %d, viaggi già decisi %d." % [
			building.building_type_name, building.id, WaterJarService.shelter_water(building), WaterJarService.water_room(building), target,
			WaterJarService.planned_trips(building),
		])
	for need in plan["create"]:
		print("[WATER] WM: nuovo ordine, %d giare per l'edificio #%d." % [int(need["quantity"]), int(need[WaterShelterStockService.WATER_TARGET_KEY])])
	for update in plan["update"]:
		print("[WATER] WM: ordine #%d aggiornato a %d giare." % [int((update["order"] as Dictionary)["id"]), int(update["quantity"])])
	if not (plan["remove"] as Array).is_empty():
		print("[WATER] WM: ordini tolti %s." % str(plan["remove"]))
	if int(plan["missing"]) > 0:
		print("[WATER] WM: mancano %d giare nei magazzini." % int(plan["missing"]))


static func _request_water(ctx: GameContext, now: float, stock: Dictionary) -> bool:
	var game_data := ctx.game_data
	var open_orders: Array = game_data.drawer_orders.filter(func(order: Dictionary) -> bool: return order.has(WaterShelterStockService.WATER_TARGET_KEY))
	var plan := WaterShelterStockService.plan_orders(ctx.world, game_data, open_orders, int(stock.get(WaterJarService.JAR, 0)))
	game_data.stock_runtime.water_jars_missing = int(plan["missing"])
	if DebugLogging.ENABLED and DebugLogging.SHOW_WATER_LOGS:
		_log_water_plan(ctx, game_data, plan)
	for order_id in plan["remove"]:
		DrawerOrderService.remove(game_data, int(order_id))
	for update in plan["update"]:
		(update["order"] as Dictionary)["quantity"] = int(update["quantity"])
	for need in plan["create"]:
		var order_id := game_data.next_drawer_order_id
		game_data.next_drawer_order_id += 1
		var water_order := {
			"id": order_id, "type": DrawerOrderService.TYPE_TRANSPORT,
			WaterShelterStockService.WATER_TARGET_KEY: int(need[WaterShelterStockService.WATER_TARGET_KEY]),
			"resource": WaterJarService.JAR, "quantity": int(need["quantity"]), StockRequestService.CREATED_AT_KEY: now,
		}
		mark_inventory_pending(game_data, water_order)
		game_data.drawer_orders.append(water_order)
		if DebugLogging.ENABLED and DebugLogging.SHOW_JOB_BOARD_LOGS:
			print("[JOB BOARD] Ordine del cassetto #%d: riempi %d giare per la tettoia #%d." % [
				order_id, int(need["quantity"]), int(need[WaterShelterStockService.WATER_TARGET_KEY]),
			])
	return not (plan["remove"] as Array).is_empty() or not (plan["create"] as Array).is_empty() or not (plan["update"] as Array).is_empty()


# Massimo per risorsa (2026-10-18, richiesta utente — Fossa dei rifiuti): per ogni risorsa con GameData.stock_max_levels,
# eccedenza = scorta − massimo − in viaggio verso la Fossa (Task con STOCK_WASTE_KEY) − ordini aperti; se > 0, un ordine
# "transport" (STOCK_WASTE_KEY = risorsa, senza ORDER_KEY: non è un livello minimo) magazzino → Fossa. Un solo ordine aperto
# per risorsa; quelli non presi si tolgono se l'eccedenza sparisce (o il massimo è stato tolto). true se ha cambiato ordini.
static func _request_waste(ctx: GameContext, now: float, stock: Dictionary) -> bool:
	var game_data := ctx.game_data
	var changed := false
	var open_by_resource: Dictionary = {}
	for order in game_data.drawer_orders:
		if order.has(STOCK_WASTE_KEY):
			open_by_resource[String(order[STOCK_WASTE_KEY])] = order
	for resource_name in open_by_resource.keys():
		var order: Dictionary = open_by_resource[resource_name]
		var max_level := int(game_data.stock_max_levels.get(resource_name, 0))
		var excess_without := int(stock.get(resource_name, 0)) - max_level - _waste_traveling(ctx.individuals, resource_name)
		if max_level <= 0 or excess_without <= 0:
			DrawerOrderService.remove(game_data, int(order["id"]))
			open_by_resource.erase(resource_name)
			changed = true
	for resource_name in game_data.stock_max_levels.keys():
		var waste_name := String(resource_name)
		if open_by_resource.has(waste_name):
			continue
		var excess := int(stock.get(waste_name, 0)) - int(game_data.stock_max_levels[resource_name]) - _waste_traveling(ctx.individuals, waste_name)
		if excess <= 0:
			continue
		var order_id := game_data.next_drawer_order_id
		game_data.next_drawer_order_id += 1
		var waste_order := {
			"id": order_id, "type": DrawerOrderService.TYPE_TRANSPORT, STOCK_WASTE_KEY: waste_name, "resource": waste_name, "quantity": excess,
			StockRequestService.CREATED_AT_KEY: now,
		}
		mark_inventory_pending(game_data, waste_order)
		game_data.drawer_orders.append(waste_order)
		changed = true
		if DebugLogging.ENABLED and DebugLogging.SHOW_JOB_BOARD_LOGS:
			print("[JOB BOARD] Ordine del cassetto #%d: butta %d %s nella Fossa (oltre il massimo)." % [order_id, excess, waste_name])
	return changed


# Pezzi già in viaggio verso la Fossa per `resource_name`: residuo dei trasporti con STOCK_WASTE_KEY (il più alto per
# individuo, come dry_traveling).
static func _waste_traveling(individuals: Array[HumanIndividual], resource_name: String) -> int:
	var total := 0
	for member in individuals:
		var best := 0
		for task in JobWorkScanService.open_tasks(member):
			if String(task.context.get(STOCK_WASTE_KEY, "")) == resource_name:
				best = maxi(best, int(task.context.get("transport_requested_remaining", 0)))
		total += best
	return total


# Regola "Rifornisci le Attrezzerie" (2026-10-18, ToolkitStockService): ordini "transport" deposito → Attrezzeria con
# TOOLKIT_TARGET_KEY/TOOLKIT_TOOL_KEY, senza ORDER_KEY (non è un livello minimo); avvisi in StockRuntimeState.
# toolkit_warnings. true se ha creato o tolto ordini.
static func _request_toolkits(ctx: GameContext, now: float) -> bool:
	var game_data := ctx.game_data
	var open_orders: Array = game_data.drawer_orders.filter(func(order: Dictionary) -> bool: return order.has(ToolkitStockService.TOOLKIT_TARGET_KEY))
	var in_transit := ToolkitStockService.traveling(ctx.individuals)
	# Prima i pezzi già nel magazzino dell'edificio stesso (2026-11-13, montaggio sul posto), poi i trasporti dagli altri.
	var mounted := ToolkitStockService.mount_from_own_storage(ctx.world, game_data, in_transit)
	var plan := ToolkitStockService.plan_orders(ctx.world, game_data, open_orders, in_transit)
	game_data.stock_runtime.toolkit_warnings = plan["warnings"]
	for order_id in plan["remove"]:
		DrawerOrderService.remove(game_data, int(order_id))
	for need in plan["create"]:
		var order_id := game_data.next_drawer_order_id
		game_data.next_drawer_order_id += 1
		var toolkit_order := {
			"id": order_id, "type": DrawerOrderService.TYPE_TRANSPORT,
			ToolkitStockService.TOOLKIT_TARGET_KEY: int(need[ToolkitStockService.TOOLKIT_TARGET_KEY]),
			ToolkitStockService.TOOLKIT_TOOL_KEY: String(need[ToolkitStockService.TOOLKIT_TOOL_KEY]),
			"resource": String(need[ToolkitStockService.TOOLKIT_TOOL_KEY]), "quantity": int(need["quantity"]),
			StockRequestService.CREATED_AT_KEY: now,
		}
		mark_inventory_pending(game_data, toolkit_order)
		game_data.drawer_orders.append(toolkit_order)
		if DebugLogging.ENABLED and DebugLogging.SHOW_JOB_BOARD_LOGS:
			print("[JOB BOARD] Ordine del cassetto #%d: porta %d %s all'Attrezzeria di %s #%d." % [
				order_id, int(need["quantity"]), String(need[ToolkitStockService.TOOLKIT_TOOL_KEY]),
				(need["building"] as Building).building_type_name, int(need[ToolkitStockService.TOOLKIT_TARGET_KEY]),
			])
	return mounted > 0 or not (plan["remove"] as Array).is_empty() or not (plan["create"] as Array).is_empty()


# Regola "Rifornisci le mangiatoie" (2026-11-14, FeederStockService): ordini "transport" deposito → mangiatoia con
# FEEDER_TARGET_KEY/FEEDER_FOOD_KEY; avvisi in StockRuntimeState.feeder_warnings. true se ha creato o tolto ordini.
static func _request_feeders(ctx: GameContext, now: float, stock: Dictionary) -> bool:
	var game_data := ctx.game_data
	var open_orders: Array = game_data.drawer_orders.filter(func(order: Dictionary) -> bool: return order.has(FeederStockService.FEEDER_TARGET_KEY))
	var plan := FeederStockService.plan_orders(ctx.world, game_data, open_orders, FeederStockService.traveling(ctx.individuals),
		stock, average_carry_capacity(ctx))
	game_data.stock_runtime.feeder_warnings = plan["warnings"]
	for order_id in plan["remove"]:
		DrawerOrderService.remove(game_data, int(order_id))
	for need in plan["create"]:
		var order_id := game_data.next_drawer_order_id
		game_data.next_drawer_order_id += 1
		var food := String(need[FeederStockService.FEEDER_FOOD_KEY])
		var feeder_order := {
			"id": order_id, "type": DrawerOrderService.TYPE_TRANSPORT,
			FeederStockService.FEEDER_TARGET_KEY: int(need[FeederStockService.FEEDER_TARGET_KEY]),
			FeederStockService.FEEDER_FOOD_KEY: food, "resource": food, "quantity": int(need["quantity"]),
			StockRequestService.CREATED_AT_KEY: now,
		}
		mark_inventory_pending(game_data, feeder_order)
		game_data.drawer_orders.append(feeder_order)
		DebugLogging.print_event("[FEEDER] Ordine del cassetto #%d: porta %d %s alla mangiatoia di %s #%d." % [
			order_id, int(need["quantity"]), food, (need["building"] as Building).building_type_name,
			int(need[FeederStockService.FEEDER_TARGET_KEY]),
		])
	return not (plan["remove"] as Array).is_empty() or not (plan["create"] as Array).is_empty()


# Regola "Lettiera" (2026-11-17, BeddingStockService): ordini "transport" magazzino → lettiera con BEDDING_TARGET_KEY
# (paglia); avvisi in StockRuntimeState.bedding_warnings. true se ha creato o tolto ordini.
static func _request_bedding(ctx: GameContext, now: float, stock: Dictionary) -> bool:
	var game_data := ctx.game_data
	var open_orders: Array = game_data.drawer_orders.filter(func(order: Dictionary) -> bool: return order.has(BeddingStockService.BEDDING_TARGET_KEY))
	var plan := BeddingStockService.plan_orders(ctx.world, game_data, open_orders, BeddingStockService.traveling(ctx.individuals),
		stock, average_carry_capacity(ctx))
	game_data.stock_runtime.bedding_warnings = plan["warnings"]
	for order_id in plan["remove"]:
		DrawerOrderService.remove(game_data, int(order_id))
	for need in plan["create"]:
		var order_id := game_data.next_drawer_order_id
		game_data.next_drawer_order_id += 1
		var bedding_order := {
			"id": order_id, "type": DrawerOrderService.TYPE_TRANSPORT,
			BeddingStockService.BEDDING_TARGET_KEY: int(need[BeddingStockService.BEDDING_TARGET_KEY]),
			"resource": BeddingService.RESOURCE, "quantity": int(need["quantity"]),
			StockRequestService.CREATED_AT_KEY: now,
		}
		mark_inventory_pending(game_data, bedding_order)
		game_data.drawer_orders.append(bedding_order)
		DebugLogging.print_event("[BEDDING] Ordine del cassetto #%d: porta %d paglia alla lettiera di %s #%d." % [
			order_id, int(need["quantity"]), (need["building"] as Building).building_type_name,
			int(need[BeddingStockService.BEDDING_TARGET_KEY]),
		])
	return not (plan["remove"] as Array).is_empty() or not (plan["create"] as Array).is_empty()


# Pulizia del letame (2026-11-17, ManureStockService): ordini "transport" edificio → letamaio o Fossa con MANURE_SOURCE_KEY;
# avvisi in StockRuntimeState.manure_warnings. true se ha creato o tolto ordini.
static func _request_manure(ctx: GameContext, now: float) -> bool:
	var game_data := ctx.game_data
	var open_orders: Array = game_data.drawer_orders.filter(func(order: Dictionary) -> bool: return order.has(ManureStockService.MANURE_SOURCE_KEY))
	var plan := ManureStockService.plan_orders(ctx.world, game_data, open_orders, ManureStockService.traveling(ctx.individuals))
	game_data.stock_runtime.manure_warnings = plan["warnings"]
	for order_id in plan["remove"]:
		DrawerOrderService.remove(game_data, int(order_id))
	for need in plan["create"]:
		var order_id := game_data.next_drawer_order_id
		game_data.next_drawer_order_id += 1
		var manure_order := {
			"id": order_id, "type": DrawerOrderService.TYPE_TRANSPORT,
			ManureStockService.MANURE_SOURCE_KEY: int(need[ManureStockService.MANURE_SOURCE_KEY]),
			"resource": ManureService.RESOURCE, "quantity": int(need["quantity"]),
			StockRequestService.CREATED_AT_KEY: now,
		}
		mark_inventory_pending(game_data, manure_order)
		game_data.drawer_orders.append(manure_order)
		DebugLogging.print_event("[MANURE] Ordine del cassetto #%d: porta via %d letame da %s #%d." % [
			order_id, int(need["quantity"]), (need["building"] as Building).building_type_name,
			int(need[ManureStockService.MANURE_SOURCE_KEY]),
		])
	return not (plan["remove"] as Array).is_empty() or not (plan["create"] as Array).is_empty()


# Raccolta dei prodotti da vivi (2026-11-17, LiveProductStockService): ordini "transport" edificio → magazzino con
# LIVE_PRODUCT_SOURCE_KEY; avvisi in StockRuntimeState.live_product_warnings. true se ha creato o tolto ordini.
static func _request_live_products(ctx: GameContext, now: float) -> bool:
	var game_data := ctx.game_data
	var open_orders: Array = game_data.drawer_orders.filter(func(order: Dictionary) -> bool:
		return order.has(LiveProductStockService.LIVE_PRODUCT_SOURCE_KEY))
	var plan := LiveProductStockService.plan_orders(ctx.world, game_data, open_orders, LiveProductStockService.traveling(ctx.individuals))
	game_data.stock_runtime.live_product_warnings = plan["warnings"]
	for order_id in plan["remove"]:
		DrawerOrderService.remove(game_data, int(order_id))
	for need in plan["create"]:
		var order_id := game_data.next_drawer_order_id
		game_data.next_drawer_order_id += 1
		var product_order := {
			"id": order_id, "type": DrawerOrderService.TYPE_TRANSPORT,
			LiveProductStockService.LIVE_PRODUCT_SOURCE_KEY: int(need[LiveProductStockService.LIVE_PRODUCT_SOURCE_KEY]),
			"resource": String(need["resource"]), "quantity": int(need["quantity"]),
			StockRequestService.CREATED_AT_KEY: now,
		}
		mark_inventory_pending(game_data, product_order)
		game_data.drawer_orders.append(product_order)
		DebugLogging.print_event("[LIVE PRODUCT] Ordine del cassetto #%d: porta via %d %s da %s #%d." % [
			order_id, int(need["quantity"]), String(need["resource"]), (need["building"] as Building).building_type_name,
			int(need[LiveProductStockService.LIVE_PRODUCT_SOURCE_KEY]),
		])
	return not (plan["remove"] as Array).is_empty() or not (plan["create"] as Array).is_empty()


# Regola "Semi nei campi" (2026-11-15, FieldSeedStockService): ordini "transport" magazzino → capanno del campo
# (SEED_TARGET_KEY) e capanno → magazzino per i semi che il capanno non tiene più (SEED_REMOVE_KEY). true se ha creato o
# tolto ordini.
static func _request_field_seeds(ctx: GameContext, now: float, stock: Dictionary) -> bool:
	var game_data := ctx.game_data
	var open_orders: Array = game_data.drawer_orders.filter(func(order: Dictionary) -> bool:
		return order.has(FieldSeedStockService.SEED_TARGET_KEY) or order.has(FieldSeedStockService.SEED_REMOVE_KEY))
	var plan := FieldSeedStockService.plan_orders(ctx.world, game_data, open_orders, FieldSeedStockService.traveling(ctx.individuals),
		stock, active_min_levels(ctx.world, game_data))
	for order_id in plan["remove"]:
		DrawerOrderService.remove(game_data, int(order_id))
	for need in plan["create"]:
		var order_id := game_data.next_drawer_order_id
		game_data.next_drawer_order_id += 1
		var seed_order := {
			"id": order_id, "type": DrawerOrderService.TYPE_TRANSPORT, "resource": String(need["resource"]),
			"quantity": int(need["quantity"]), StockRequestService.CREATED_AT_KEY: now,
		}
		var removing: bool = need.has(FieldSeedStockService.SEED_REMOVE_KEY)
		var key: String = FieldSeedStockService.SEED_REMOVE_KEY if removing else FieldSeedStockService.SEED_TARGET_KEY
		seed_order[key] = int(need[key])
		mark_inventory_pending(game_data, seed_order)
		game_data.drawer_orders.append(seed_order)
		DebugLogging.print_event("[SEMI] Ordine del cassetto #%d: %s %d %s %s capanno del campo #%d." % [
			order_id, "porta via" if removing else "porta", int(need["quantity"]), String(need["resource"]),
			"dal" if removing else "al", int(need[key]),
		])
	return not (plan["remove"] as Array).is_empty() or not (plan["create"] as Array).is_empty()


# Scorta di ingredienti nelle postazioni (2026-12-11, IngredientStockService — semola e farine nel forno): ordini
# "transport" magazzino → postazione (TARGET_KEY) per gli ingredienti sotto la metà del livello. true se ha creato o tolto
# ordini.
static func _request_ingredient_stock(ctx: GameContext, now: float, stock: Dictionary) -> bool:
	var game_data := ctx.game_data
	var open_orders: Array = game_data.drawer_orders.filter(func(order: Dictionary) -> bool:
		return order.has(IngredientStockService.TARGET_KEY))
	var plan := IngredientStockService.plan_orders(ctx.world, open_orders, IngredientStockService.traveling(ctx.individuals), stock)
	for order_id in plan["remove"]:
		DrawerOrderService.remove(game_data, int(order_id))
	for need in plan["create"]:
		var order_id := game_data.next_drawer_order_id
		game_data.next_drawer_order_id += 1
		var stock_order := {
			"id": order_id, "type": DrawerOrderService.TYPE_TRANSPORT, "resource": String(need["resource"]),
			"quantity": int(need["quantity"]), StockRequestService.CREATED_AT_KEY: now,
			IngredientStockService.TARGET_KEY: int(need[IngredientStockService.TARGET_KEY]),
		}
		mark_inventory_pending(game_data, stock_order)
		game_data.drawer_orders.append(stock_order)
		DebugLogging.print_event("[SCORTA INGREDIENTI] Ordine del cassetto #%d: porta %d %s alla postazione #%d." % [
			order_id, int(need["quantity"]), String(need["resource"]), int(need[IngredientStockService.TARGET_KEY]),
		])
	return not (plan["remove"] as Array).is_empty() or not (plan["create"] as Array).is_empty()


# Avviso in campanella della regola "Rifornisci le mangiatoie": mangiatoie sotto l'obiettivo senza cibo da ricevere.
static func collect_feeder_entries(ctx: GameContext) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var names: Array[String] = []
	for building_id in ctx.game_data.stock_runtime.feeder_warnings:
		var building := find_building(ctx.world, int(building_id))
		if building != null:
			names.append(building.get_display_name())
	if names.is_empty():
		return entries
	var row_name := GameContext.tr_text("pending_stock_feeder")
	var reason := GameContext.tr_text("pending_stock_feeder_missing").format({"buildings": ", ".join(names)})
	var entry := PendingEntryService.make_entry("stock_feeder", "%s\n%s" % [row_name, reason], {
		"kind": "none", "id": -1, "macro": Vector2i(-1, -1), "sort": 0.0, "name": row_name, "detail": reason,
	}, false)
	entry["disabled_reason"] = GameContext.tr_text("pending_stock_blocked_detail")
	entries.append(entry)
	return entries


# Avviso in campanella della regola "Lettiera": lettiere sotto l'obiettivo senza paglia da ricevere.
static func collect_bedding_entries(ctx: GameContext) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var names: Array[String] = []
	for building_id in ctx.game_data.stock_runtime.bedding_warnings:
		var building := find_building(ctx.world, int(building_id))
		if building != null:
			names.append(building.get_display_name())
	if names.is_empty():
		return entries
	var row_name := GameContext.tr_text("pending_stock_bedding")
	var reason := GameContext.tr_text("pending_stock_bedding_missing").format({"buildings": ", ".join(names)})
	var entry := PendingEntryService.make_entry("stock_bedding", "%s\n%s" % [row_name, reason], {
		"kind": "none", "id": -1, "macro": Vector2i(-1, -1), "sort": 0.0, "name": row_name, "detail": reason,
	}, false)
	entry["disabled_reason"] = GameContext.tr_text("pending_stock_blocked_detail")
	entries.append(entry)
	return entries


# Avviso in campanella della pulizia del letame: edifici oltre la soglia senza letamaio né Fossa con posto.
static func collect_manure_entries(ctx: GameContext) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var names: Array[String] = []
	for building_id in ctx.game_data.stock_runtime.manure_warnings:
		var building := find_building(ctx.world, int(building_id))
		if building != null:
			names.append(building.get_display_name())
	if names.is_empty():
		return entries
	var row_name := GameContext.tr_text("pending_stock_manure")
	var reason := GameContext.tr_text("pending_stock_manure_missing").format({"buildings": ", ".join(names)})
	var entry := PendingEntryService.make_entry("stock_manure", "%s\n%s" % [row_name, reason], {
		"kind": "none", "id": -1, "macro": Vector2i(-1, -1), "sort": 0.0, "name": row_name, "detail": reason,
	}, false)
	entry["disabled_reason"] = GameContext.tr_text("pending_stock_blocked_detail")
	entries.append(entry)
	return entries


# Avviso in campanella della raccolta dei prodotti da vivi: edifici oltre la soglia senza un magazzino con posto.
static func collect_live_product_entries(ctx: GameContext) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var names: Array[String] = []
	for building_id in ctx.game_data.stock_runtime.live_product_warnings:
		var building := find_building(ctx.world, int(building_id))
		if building != null:
			names.append(building.get_display_name())
	if names.is_empty():
		return entries
	var row_name := GameContext.tr_text("pending_stock_live_product")
	var reason := GameContext.tr_text("pending_stock_live_product_missing").format({"buildings": ", ".join(names)})
	var entry := PendingEntryService.make_entry("stock_live_product", "%s\n%s" % [row_name, reason], {
		"kind": "none", "id": -1, "macro": Vector2i(-1, -1), "sort": 0.0, "name": row_name, "detail": reason,
	}, false)
	entry["disabled_reason"] = GameContext.tr_text("pending_stock_blocked_detail")
	entries.append(entry)
	return entries


# Cotture automatiche rimaste senza ingredienti (2026-10-22, richiesta utente — carne marcita prima della cottura): a ogni
# Inventario si tolgono gli ordini sulle postazioni marcati ProductionService.AUTO_COOK_KEY (giorni di cibo, carne lasciata
# nelle postazioni) che non possono fare più nemmeno un pezzo, liberando la postazione (la ProduceAction di chi ci lavorava
# si chiude da sola: ordine sparito), e gli ordini "Produci" dei giorni di cibo non ancora presi nella stessa condizione.
# Gli ordini del giocatore non si toccano. Riga [FOOD DAYS] sempre stampata. true se ha tolto qualcosa.
static func _cancel_stuck_auto_cook_orders(ctx: GameContext, stock: Dictionary) -> bool:
	var changed := false
	for building in ctx.world.buildings:
		if building.is_demolished or building.rules == null or not building.rules.is_workstation:
			continue
		for order_key in ProductionService.get_order_keys(building):
			if not ProductionService.is_order_auto_cook(building, order_key) or ProductionService.is_order_reserved(building, order_key):
				continue
			if not order_lacks_ingredients(building, order_key, stock, ctx.individuals):
				continue
			DebugLogging.print_event("[FOOD DAYS] Ordine automatico '%s' x%d su %s #%d tolto: ingredienti persi, postazione liberata." % [
				ProductionService.get_order_recipe(building, order_key), ProductionService.get_order_units(building, order_key),
				building.building_type_name, building.id,
			])
			ProductionService.cancel_order(building, order_key)
			changed = true
	for order in ctx.game_data.drawer_orders.duplicate():
		if not order.has(StockRequestService.FOOD_DAYS_KEY) or bool(order.get("taken", false)):
			continue
		if _recipe_lacks_ingredients(String(order.get("recipe", "")), {}, stock):
			DebugLogging.print_event("[FOOD DAYS] Ordine del cassetto #%d '%s' tolto: ingredienti persi." % [int(order["id"]), String(order.get("recipe", ""))])
			DrawerOrderService.remove(ctx.game_data, int(order["id"]))
			changed = true
	return changed


# true se l'ordine della postazione non può fare nemmeno un pezzo: per un suo ingrediente, quello nel deposito della
# postazione, nello zaino di chi lavora l'ordine (giro di rifornimento in corso) e nelle scorte del villaggio (`stock`,
# VillageStockService) è meno di un ciclo.
static func order_lacks_ingredients(building: Building, order_key: String, stock: Dictionary, individuals: Array = []) -> bool:
	var stored: Dictionary = {}
	for resource_name in building.stored_resources.keys():
		var entry: Variant = building.stored_resources[resource_name]
		stored[String(resource_name)] = int((entry as Dictionary).get("quantity", 0)) if entry is Dictionary else 0
	var worker_id := ProductionService.get_order_worker_id(building, order_key)
	for member in individuals:
		var individual: HumanIndividual = member
		if individual.id != worker_id:
			continue
		for resource_name in individual.carried_resources.keys():
			var carried: Variant = individual.carried_resources[resource_name]
			if carried is Dictionary:
				stored[String(resource_name)] = int(stored.get(String(resource_name), 0)) + int((carried as Dictionary).get("quantity", 0))
		break
	return _recipe_lacks_ingredients(ProductionService.get_order_recipe(building, order_key), stored, stock)


static func _recipe_lacks_ingredients(recipe: String, stored: Dictionary, stock: Dictionary) -> bool:
	var rules := CaloricCalculator.get_caloric_source_rules(recipe)
	if rules == null:
		return false
	for input_name in rules.recipe_inputs.keys():
		var per_cycle := int(rules.recipe_inputs[input_name])
		if per_cycle > 0 and int(stored.get(String(input_name), 0)) + int(stock.get(String(input_name), 0)) < per_cycle:
			return true
	return false


# Regola "Cuoci la carne lasciata nelle postazioni" (2026-10-20, richiesta utente — GameData.
# stock_workstation_food_rule_enabled): la carne in un focolare o in un affumicatoio non è nelle scorte
# (VillageStockService) e nessun'altra regola la lavora, così marciva lì. A ogni Inventario, per ogni postazione con
# ingredienti di una ricetta di cibo non impegnati dai suoi ordini (ProductionService.get_free_input), un ordine sulla
# postazione stessa per quello che si può fare, dalla ricetta più calorica, a prescindere da minimi e giorni di cibo; solo
# il massimo del prodotto lo limita. Solo le ricette di cibo: pelli, fibre e tendini durano a lungo e hanno più usi.
# Prima dei giorni di cibo, che contano questi ordini come cibo in arrivo (_food_processing_calories).
static func _request_workstation_food(ctx: GameContext, stock: Dictionary) -> bool:
	var game_data := ctx.game_data
	if not game_data.stock_workstation_food_rule_enabled:
		return false
	var changed := false
	var in_production := _units_in_production(ctx)
	for building in ctx.world.buildings:
		if building.is_demolished or building.rules == null or not building.rules.is_workstation or not building.is_complete \
				or building.is_out_of_service():
			continue
		for recipe in _food_recipes_by_calories():
			if not ProductionService.can_produce_at(building, recipe):
				continue
			if ProductionService.has_max_orders(building) or not ProductionService.has_output_room(building, recipe):
				break
			var rules := CaloricCalculator.get_caloric_source_rules(recipe)
			var cycles := -1
			for input_name in rules.recipe_inputs.keys():
				var per_cycle := int(rules.recipe_inputs[input_name])
				if per_cycle <= 0:
					continue
				var input_cycles := floori(float(ProductionService.get_free_input(building, String(input_name))) / float(per_cycle))
				cycles = input_cycles if cycles < 0 else mini(cycles, input_cycles)
			var units := maxi(cycles, 0) * maxi(rules.recipe_output_quantity, 1)
			units = mini(units, ProductionService.get_max_order_quantity(building))
			var recipe_max := int(game_data.stock_max_levels.get(recipe, 0))
			if recipe_max > 0:
				units = mini(units, recipe_max - int(stock.get(recipe, 0)) - int(in_production.get(recipe, 0)))
			if units <= 0:
				continue
			var order_key := ProductionService.create_order(building, recipe, units, -1, false, true, true)
			if order_key == "":
				break
			ProductionService.mark_order_auto_cook(building, order_key)
			in_production[recipe] = int(in_production.get(recipe, 0)) + units
			changed = true
			if DebugLogging.ENABLED and DebugLogging.SHOW_JOB_BOARD_LOGS:
				print("[JOB BOARD] Magazzino: %d %s su %s #%d con gli ingredienti lasciati lì." % [
					units, recipe, building.building_type_name, building.id,
				])
	return changed


# Avviso in campanella della regola "Rifornisci le Attrezzerie": attrezzi che mancano e nessun magazzino ha.
static func collect_toolkit_entries(game_data: GameData) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var warnings: Dictionary = game_data.stock_runtime.toolkit_warnings
	if warnings.is_empty():
		return entries
	var parts: Array[String] = []
	for tool_name in warnings.keys():
		parts.append("%d %s" % [int(warnings[tool_name]), IconRegistry.get_resource_display_name(String(tool_name))])
	var row_name := GameContext.tr_text("pending_stock_toolkit")
	var reason := GameContext.tr_text("pending_stock_toolkit_missing").format({"tools": ", ".join(parts)})
	var entry := PendingEntryService.make_entry("stock_toolkit", "%s\n%s" % [row_name, reason], {
		"kind": "none", "id": -1, "macro": Vector2i(-1, -1), "sort": 0.0, "name": row_name, "detail": reason,
	}, false)
	entry["disabled_reason"] = GameContext.tr_text("pending_stock_blocked_detail")
	entries.append(entry)
	return entries


# Avviso in campanella della regola "Acqua per tettoia" (2026-11-07): giare che mancano nei magazzini per tenere le tettoie
# al loro livello (StockRuntimeState.water_jars_missing, ricalcolato a ogni Inventario).
static func collect_water_entries(game_data: GameData) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var missing := game_data.stock_runtime.water_jars_missing
	if missing <= 0:
		return entries
	var row_name := GameContext.tr_text("pending_stock_water")
	var reason := GameContext.tr_text("pending_stock_water_missing").format({"count": missing})
	var entry := PendingEntryService.make_entry("stock_water", "%s\n%s" % [row_name, reason], {
		"kind": "none", "id": -1, "macro": Vector2i(-1, -1), "sort": 0.0, "name": row_name, "detail": reason,
	}, false)
	entry["disabled_reason"] = GameContext.tr_text("pending_stock_blocked_detail")
	entries.append(entry)
	return entries


# Ingrediente della ricetta ad avanzamento automatico (il primo; oggi ce n'è uno solo per ricetta), "" se nessuno.
static func dry_ingredient(recipe: String) -> String:
	var rules := CaloricCalculator.get_caloric_source_rules(recipe)
	if rules == null or rules.recipe_inputs.is_empty():
		return ""
	return String(rules.recipe_inputs.keys()[0])


# Essiccatoi completi e non demoliti che fanno `recipe`.
static func _dry_racks(world: World, recipe: String) -> Array[Building]:
	var racks: Array[Building] = []
	var rules := CaloricCalculator.get_caloric_source_rules(recipe)
	if rules == null:
		return racks
	for building in world.buildings:
		if building.is_demolished or not building.is_complete or building.is_out_of_service():
			continue
		if rules.recipe_workstation_types.has(building.building_type_name):
			racks.append(building)
	return racks


# Pezzi in essiccazione: l'ingrediente nel magazzino degli essiccatoi di `recipe` (una unità di ingrediente = un pezzo).
static func dry_in_racks(world: World, recipe: String, ingredient: String) -> int:
	var total := 0
	for rack in _dry_racks(world, recipe):
		var entry: Variant = rack.stored_resources.get(ingredient, null)
		if entry is Dictionary:
			total += int((entry as Dictionary).get("quantity", 0))
	return total


# Pezzi in viaggio verso l'essiccatoio: il residuo da consegnare dei trasporti del magazzino per `recipe` (il più alto per
# individuo: i viaggi ripetuti portano lo stesso residuo).
static func dry_traveling(individuals: Array[HumanIndividual], recipe: String) -> int:
	var total := 0
	for member in individuals:
		var best := 0
		for task in JobWorkScanService.open_tasks(member):
			if String(task.context.get(STOCK_DRY_KEY, "")) == recipe:
				best = maxi(best, int(task.context.get("transport_requested_remaining", 0)))
		total += best
	return total


# Destinazione, sorgente, risorsa e pezzi di un ordine "transport" per `worker` (o per chiunque, con `worker` null):
# {"target", "source", "resource", "quantity"}, {} se non può partire.
# - essiccatoio: l'essiccatoio di `recipe` con più posto per la risorsa dell'ordine, deposito più vicino che la ha;
# - combustibile (FuelStockService.FUEL_TARGET_KEY, 2026-10-16): l'edificio dell'ordine; quale combustibile, quanti pezzi
#   e da dove li sceglie FuelStockService.pick_fuel adesso, non alla creazione dell'ordine.
# Carico pieno di chi va (2026-11-17, richiesta utente — mangiatoie, lettiere, letame): gli ordini sono fatti su uno zaino
# medio; con un lavoratore si porta fino alla sua capacità vera (max_carry_capacity, borsa e travois compresi), mai meno
# dell'ordine e mai oltre `available` (quanto c'è nella sorgente scelta). Il posto nella destinazione lo limita il
# chiamante. Senza lavoratore (anteprima della riga) resta la quantità dell'ordine.
static func _full_load_quantity(worker: HumanIndividual, order_quantity: int, resource_name: String, available: int) -> int:
	if worker == null:
		return order_quantity
	var unit_space := AnimalFeederService.unit_space(resource_name)
	if unit_space <= 0.0:
		return order_quantity
	var worker_units := floori(worker.max_carry_capacity / unit_space + 0.000001)
	return maxi(order_quantity, mini(worker_units, available))


static func transport_order_pick(world: World, worker: HumanIndividual, order: Dictionary) -> Dictionary:
	# Ordine "Trasporta" del giocatore (2026-11-06): partenza e destinazione scelte da lui.
	if DrawerOrderService.is_player_transport_order(order):
		return DrawerOrderService.player_transport_pick(world, order)
	# Acqua per tettoia (2026-11-07): la tettoia dell'ordine; sorgente del primo viaggio come il comando Riempi giare.
	if order.has(WaterShelterStockService.WATER_TARGET_KEY):
		var shelter := find_building(world, int(order[WaterShelterStockService.WATER_TARGET_KEY]))
		var fillable := WaterJarService.fillable_count(shelter)
		if fillable <= 0:
			return {}
		var jar_pick := WaterJarService.pick_source(world, worker, shelter)
		if jar_pick.has("error"):
			return {}
		return {"target": shelter, "source": jar_pick["source"], "resource": WaterJarService.JAR, "quantity": mini(int(order.get("quantity", 1)), fillable)}
	# Eccedenza da buttare (2026-10-18): magazzino più vicino che ha la risorsa → Fossa aperta con posto più vicina a lui.
	if order.has(STOCK_WASTE_KEY):
		var waste_resource := String(order[STOCK_WASTE_KEY])
		var waste_origin := worker.position if worker != null else Vector2.ZERO
		var waste_macro := worker.home_macro_coords if worker != null else Vector2i.ZERO
		var waste_reachability := PathfindingService.reachability_for(worker) if worker != null else Callable()
		var waste_source := WarehouseSelectionService.find_source_for_retrieval(world, waste_origin, waste_macro, waste_resource, [], 1, -1, waste_reachability)
		if waste_source == null:
			return {}
		var pit := WasteDisposalService.find_pit_for(world, 1, waste_source)
		if pit == null or WasteDisposalService.get_max_disposable(pit, waste_resource) <= 0:
			return {}
		return {"target": pit, "source": waste_source, "resource": waste_resource, "quantity": int(order.get("quantity", 1))}
	# Mangiatoia (2026-11-14, regola "Rifornisci le mangiatoie"): magazzino più vicino col cibo → mangiatoia, fin dove ci sta.
	if order.has(FeederStockService.FEEDER_TARGET_KEY):
		var feeder := find_building(world, int(order[FeederStockService.FEEDER_TARGET_KEY]))
		if feeder == null:
			return {}
		# Cibo dell'ordine o, se sparito dai magazzini, un altro della dieta con le stesse calorie (2026-12-06).
		var feeder_pick := FeederStockService.pick_food(world, GameSettings.active_game_data, feeder,
			String(order.get(FeederStockService.FEEDER_FOOD_KEY, "")), int(order.get("quantity", 1)), worker)
		if feeder_pick.is_empty():
			return {}
		var food := String(feeder_pick["food"])
		var feeder_source: Building = feeder_pick["source"]
		var feeder_quantity := _full_load_quantity(worker, int(feeder_pick["quantity"]), food,
			BuildingStorageService.get_available_quantity(feeder_source, food))
		return {"target": feeder, "source": feeder_source, "resource": food, "quantity": mini(feeder_quantity, int(feeder_pick["room"]))}
	# Pulizia del letame (2026-11-17, ManureStockService): dall'edificio al letamaio più vicino con posto, altrimenti alla
	# Fossa; tutto il letame che c'è adesso, fino alla quantità dell'ordine.
	if order.has(ManureStockService.MANURE_SOURCE_KEY):
		var manure_source := find_building(world, int(order[ManureStockService.MANURE_SOURCE_KEY]))
		if manure_source == null:
			return {}
		var manure_left := BuildingStorageService.get_available_quantity(manure_source, ManureService.RESOURCE)
		var manure_target := ManureStockService.pick_destination(world, manure_source)
		if manure_left <= 0 or manure_target == null:
			return {}
		return {"target": manure_target, "source": manure_source, "resource": ManureService.RESOURCE,
			"quantity": mini(_full_load_quantity(worker, int(order.get("quantity", 1)), ManureService.RESOURCE, manure_left), manure_left)}
	# Raccolta dei prodotti da vivi (2026-11-17, LiveProductStockService): dall'edificio al magazzino più vicino con posto;
	# tutto quello che c'è adesso, fino alla quantità dell'ordine.
	if order.has(LiveProductStockService.LIVE_PRODUCT_SOURCE_KEY):
		var product_source := find_building(world, int(order[LiveProductStockService.LIVE_PRODUCT_SOURCE_KEY]))
		var product := String(order.get("resource", ""))
		if product_source == null or product.is_empty():
			return {}
		var product_left := BuildingStorageService.get_available_quantity(product_source, product)
		var product_target := LiveProductStockService.pick_destination(world, product_source, product)
		if product_left <= 0 or product_target == null:
			return {}
		return {"target": product_target, "source": product_source, "resource": product,
			"quantity": mini(int(order.get("quantity", 1)), product_left)}
	# Lettiera (2026-11-17, regola "Lettiera"): magazzino più vicino con la paglia → lettiera, fin dove ci sta.
	if order.has(BeddingStockService.BEDDING_TARGET_KEY):
		var bedding_building := find_building(world, int(order[BeddingStockService.BEDDING_TARGET_KEY]))
		if bedding_building == null:
			return {}
		var bedding_room := BeddingService.max_depositable(bedding_building, BeddingService.RESOURCE)
		var bedding_source := FeederStockService.pick_source(world, bedding_building, BeddingService.RESOURCE, worker)
		if bedding_room <= 0 or bedding_source == null:
			return {}
		var bedding_quantity := _full_load_quantity(worker, int(order.get("quantity", 1)), BeddingService.RESOURCE,
			BuildingStorageService.get_available_quantity(bedding_source, BeddingService.RESOURCE))
		return {"target": bedding_building, "source": bedding_source, "resource": BeddingService.RESOURCE,
			"quantity": mini(bedding_quantity, bedding_room)}
	# Capanno del campo (2026-11-15, regola "Semi nei campi"): magazzino più vicino col seme → capanno, fino al livello.
	if order.has(FieldSeedStockService.SEED_TARGET_KEY):
		var shed := find_building(world, int(order[FieldSeedStockService.SEED_TARGET_KEY]))
		var seed_name := String(order.get("resource", ""))
		if shed == null or not FieldSeedStockService.is_served(shed):
			return {}
		var shed_room := BuildingStorageService.get_max_depositable(shed, seed_name)
		var seed_source := FieldSeedStockService.pick_source(world, shed, seed_name, worker)
		if shed_room <= 0 or seed_source == null:
			return {}
		return {"target": shed, "source": seed_source, "resource": seed_name, "quantity": mini(int(order.get("quantity", 1)), shed_room)}
	# Scorta di ingredienti (2026-12-11, IngredientStockService): magazzino più vicino con l'ingrediente → postazione.
	if order.has(IngredientStockService.TARGET_KEY):
		var station := find_building(world, int(order[IngredientStockService.TARGET_KEY]))
		var ingredient := String(order.get("resource", ""))
		if station == null or not IngredientStockService.is_served(station):
			return {}
		var station_room := BuildingStorageService.get_max_depositable(station, ingredient)
		var ingredient_source := IngredientStockService.pick_source(world, ingredient, worker)
		if station_room <= 0 or ingredient_source == null:
			return {}
		return {"target": station, "source": ingredient_source, "resource": ingredient, "quantity": mini(int(order.get("quantity", 1)), station_room)}
	# Semi che il capanno non tiene più (2026-11-15): capanno → magazzino più vicino che li accetta.
	if order.has(FieldSeedStockService.SEED_REMOVE_KEY):
		var old_shed := find_building(world, int(order[FieldSeedStockService.SEED_REMOVE_KEY]))
		var old_seed := String(order.get("resource", ""))
		if old_shed == null or old_shed.is_demolished:
			return {}
		var old_quantity := mini(int(order.get("quantity", 1)), BuildingStorageService.get_available_quantity(old_shed, old_seed))
		var destination := FieldSeedStockService.pick_destination(world, old_shed, old_seed, worker)
		if old_quantity <= 0 or destination == null:
			return {}
		return {"target": destination, "source": old_shed, "resource": old_seed, "quantity": old_quantity}
	# Attrezzeria (2026-10-18, regola "Rifornisci le Attrezzerie"): magazzino più vicino con l'attrezzo → Attrezzeria.
	if order.has(ToolkitStockService.TOOLKIT_TARGET_KEY):
		var toolkit_target := find_building(world, int(order[ToolkitStockService.TOOLKIT_TARGET_KEY]))
		var tool_name := String(order.get(ToolkitStockService.TOOLKIT_TOOL_KEY, ""))
		if toolkit_target == null:
			return {}
		var room := BuildingToolkitService.get_max_toolkit_depositable(toolkit_target, tool_name)
		var toolkit_source := ToolkitStockService.pick_source(world, toolkit_target, tool_name, worker)
		if room <= 0 or toolkit_source == null:
			return {}
		return {"target": toolkit_target, "source": toolkit_source, "resource": tool_name, "quantity": mini(int(order.get("quantity", 1)), room)}
	if order.has(FuelStockService.FUEL_TARGET_KEY):
		var target := find_building(world, int(order[FuelStockService.FUEL_TARGET_KEY]))
		if target == null or target.is_demolished or not target.is_complete or target.is_out_of_service():
			return {}
		var fuel := FuelStockService.pick_fuel(world, target, float(order.get(FuelStockService.FUEL_AMOUNT_KEY, 0.0)), worker)
		if fuel.is_empty():
			return {}
		return {"target": target, "source": fuel["source"], "resource": fuel["resource"], "quantity": int(fuel["quantity"])}
	var ingredient := String(order.get("resource", ""))
	var best_rack: Building = null
	var best_room := 0
	for rack in _dry_racks(world, String(order.get("recipe", ""))):
		var room := BuildingStorageService.get_max_depositable(rack, ingredient)
		if room > best_room:
			best_room = room
			best_rack = rack
	if best_rack == null:
		return {}
	var origin := worker.position if worker != null else Vector2.ZERO
	var origin_macro := worker.home_macro_coords if worker != null else Vector2i.ZERO
	var reachability := PathfindingService.reachability_for(worker) if worker != null else Callable()
	var source := WarehouseSelectionService.find_source_for_retrieval(world, origin, origin_macro, ingredient, [best_rack.id], 1, -1, reachability)
	if source == null:
		return {}
	return {"target": best_rack, "source": source, "resource": ingredient, "quantity": int(order.get("quantity", 1))}


# Transport Task di un ordine "transport" (deposito → destinazione, con la ripetizione dei viaggi fino alla quantità); null
# se la destinazione non ha bisogno di niente adesso.
static func transport_order_task(worker: HumanIndividual, order: Dictionary, pick: Dictionary) -> Task:
	# Acqua per tettoia (2026-11-07): il compito del riempimento (un viaggio alla volta), null se nessuna riva.
	if order.has(WaterShelterStockService.WATER_TARGET_KEY):
		return WaterJarService.build_fill_task(worker, pick["source"], pick["target"], int(pick["quantity"]))
	var resource_name := String(pick["resource"])
	var quantity := int(pick["quantity"])
	var target: Building = pick["target"]
	var trip_target := TaskBuilderService.transport_trip_target(target, resource_name, quantity)
	if trip_target <= 0:
		return null
	var task := TaskBuilderService.build_transport_task(worker, pick["source"], target, resource_name, trip_target, quantity, true, 0)
	if task != null and order.has(FuelStockService.FUEL_TARGET_KEY):
		task.context[FuelStockService.FUEL_TARGET_KEY] = int(order[FuelStockService.FUEL_TARGET_KEY])
	elif task != null and order.has(FeederStockService.FEEDER_TARGET_KEY):
		task.context[FeederStockService.FEEDER_TARGET_KEY] = int(order[FeederStockService.FEEDER_TARGET_KEY])
		# Il cibo davvero portato (pick_food può averne scelto un altro della dieta).
		task.context[FeederStockService.FEEDER_FOOD_KEY] = resource_name
	elif task != null and order.has(ManureStockService.MANURE_SOURCE_KEY):
		task.context[ManureStockService.MANURE_SOURCE_KEY] = int(order[ManureStockService.MANURE_SOURCE_KEY])
	elif task != null and order.has(LiveProductStockService.LIVE_PRODUCT_SOURCE_KEY):
		task.context[LiveProductStockService.LIVE_PRODUCT_SOURCE_KEY] = int(order[LiveProductStockService.LIVE_PRODUCT_SOURCE_KEY])
	elif task != null and order.has(BeddingStockService.BEDDING_TARGET_KEY):
		task.context[BeddingStockService.BEDDING_TARGET_KEY] = int(order[BeddingStockService.BEDDING_TARGET_KEY])
	elif task != null and order.has(FieldSeedStockService.SEED_TARGET_KEY):
		task.context[FieldSeedStockService.SEED_TARGET_KEY] = int(order[FieldSeedStockService.SEED_TARGET_KEY])
	elif task != null and order.has(FieldSeedStockService.SEED_REMOVE_KEY):
		task.context[FieldSeedStockService.SEED_REMOVE_KEY] = int(order[FieldSeedStockService.SEED_REMOVE_KEY])
	elif task != null and order.has(IngredientStockService.TARGET_KEY):
		task.context[IngredientStockService.TARGET_KEY] = int(order[IngredientStockService.TARGET_KEY])
	elif task != null and order.has(ToolkitStockService.TOOLKIT_TARGET_KEY):
		task.context[ToolkitStockService.TOOLKIT_TARGET_KEY] = int(order[ToolkitStockService.TOOLKIT_TARGET_KEY])
		task.context[ToolkitStockService.TOOLKIT_TOOL_KEY] = String(order.get(ToolkitStockService.TOOLKIT_TOOL_KEY, ""))
	elif task != null and order.has(STOCK_WASTE_KEY):
		task.context[STOCK_WASTE_KEY] = String(order[STOCK_WASTE_KEY])
	elif task != null and not DrawerOrderService.is_player_transport_order(order):
		task.context[STOCK_DRY_KEY] = String(order.get("recipe", ""))
	return task


static func find_building(world: World, building_id: int) -> Building:
	for building in world.buildings:
		if building.id == building_id:
			return building
	return null


# --- Giorni di autonomia del cibo ---

# Tetto agli ordini "Raccogli tutto il cibo" (2026-11-30, richiesta utente — log [WM CIBO]: un viaggio dura giorni, più
# cibo = più persone che raccolgono insieme): false = nessun tetto (StockRequestService.MAX_FOOD_DAYS_ORDERS non vale);
# gli ordini non presi diventati di troppo si tolgono come sempre.
const FOOD_DAYS_ORDER_CAP_ENABLED: bool = false
const FOOD_DAYS_NO_CAP: int = 1000

# Giorni di autonomia del cibo (2026-10-11). Obiettivo = giorni × consumo giornaliero del villaggio; mancano = obiettivo −
# calorie in deposito − calorie in arrivo (ordini del magazzino aperti per il cibo: singoli cibi, carne da cuocere, "tutto
# il cibo"). Se mancano, in quest'ordine:
#   a. la carne cruda in deposito si cucina: ordini "Produci" della ricetta di cibo più calorica fattibile adesso (con
#      prenotazioni, postazione e attrezzo), marcati FOOD_DAYS_KEY; mai fermi;
#   b. per il resto "Raccogli tutto il cibo" in zona automatica (ORDER_KEY = FOOD_DAYS_ORDER_KEY), a serie di viaggi; le
#      calorie di un viaggio si stimano con lo zaino medio × la densità calorica più bassa tra i cibi che si trovano adesso.
#      Nessun cibo in nessuna zona: un solo ordine fermo, con la voce in campanella "Magazzino · Cibo" (rischio fame).
# Gli ordini non presi diventati di troppo (giorni coperti anche senza di loro) si tolgono.
static func _request_food_days(ctx: GameContext, now: float, stock: Dictionary) -> bool:
	var game_data := ctx.game_data
	var changed := false
	var days := game_data.stock_min_food_days
	var claims := DrawerOrderService.collect_zone_claims(ctx.individuals)
	var kcal_per_trip := _food_calories_per_trip(ctx, average_carry_capacity(ctx))
	var days_orders: Array = []
	var meat_orders: Array = []
	for order in game_data.drawer_orders:
		if String(order.get(StockRequestService.ORDER_KEY, "")) == StockRequestService.FOOD_DAYS_ORDER_KEY:
			days_orders.append(order)
		elif order.has(StockRequestService.FOOD_DAYS_KEY):
			meat_orders.append(order)
	if days <= 0:
		for order in days_orders + meat_orders:
			if not bool(order.get("taken", false)):
				DrawerOrderService.remove(game_data, int(order["id"]))
				changed = true
		return changed
	var target := food_days_target_calories(ctx, days)
	var stock_kcal := VillageStockService.get_food_calories(stock)
	var arriving_kcal := _food_orders_arriving(ctx, claims, kcal_per_trip)
	var processing_kcal := _food_processing_calories(ctx, stock)
	var covered := stock_kcal + arriving_kcal + processing_kcal
	# Di troppo: i non presi, dal più nuovo, finché senza di loro i giorni restano coperti.
	var candidates: Array = days_orders + meat_orders
	for index in range(candidates.size() - 1, -1, -1):
		var order: Dictionary = candidates[index]
		if bool(order.get("taken", false)):
			continue
		var order_calories := _food_order_calories(ctx, order, claims, kcal_per_trip)
		# Margine contro l'oscillazione: le calorie di un'unità dell'ordine (un viaggio, un pezzo da cuocere).
		var unit_calories := kcal_per_trip
		if String(order.get("type", "")) == DrawerOrderService.TYPE_PRODUCE:
			var unit_rules := CaloricCalculator.get_caloric_source_rules(String(order.get("recipe", "")))
			unit_calories = unit_rules.calories_per_unit if unit_rules != null else 0.0
		if covered - order_calories >= target + _margin(unit_calories) and not _order_too_young(order, days, now):
			covered -= order_calories
			DrawerOrderService.remove(game_data, int(order["id"]))
			days_orders.erase(order)
			changed = true
	var missing := target - covered
	# Misura (2026-11-30, FoodDaysAuditService): i conti di questo inventario, righe [WM CIBO].
	FoodDaysAuditService.log_inventory(now, target, stock_kcal, arriving_kcal, processing_kcal, missing, kcal_per_trip,
		village_daily_calorie_need(ctx))
	FoodDaysAuditService.log_open_orders(ctx, now)
	if missing <= 0.0:
		return changed
	# a. Carne (o altro ingrediente) da cuocere: ricette di cibo fattibili adesso, la più calorica per prima. Solo la carne
	# cruda libera (2026-10-16): non la riserva né quella avviata all'essiccatoio.
	var available := _production_available(ctx, stock)
	_food_days_free_meat_cut(game_data, available)
	for recipe in _food_recipes_by_calories():
		if missing <= 0.0:
			break
		if produce_static_reason(ctx, recipe) != "":
			continue
		var calories := CaloricCalculator.get_caloric_source_rules(recipe).calories_per_unit
		if calories <= 0.0:
			continue
		var wanted := mini(ceili(missing / calories), maxi(_best_produce_quantity(ctx.world, recipe), 1))
		var fuel_per_cycle := _recipe_fuel_per_cycle(ctx.world, recipe)
		var makeable := _makeable_units(recipe, wanted, available, fuel_per_cycle)
		# Il massimo vince sui giorni di cibo (2026-10-18, richiesta utente): mai oltre il massimo del prodotto.
		var recipe_max := int(game_data.stock_max_levels.get(recipe, 0))
		if recipe_max > 0:
			makeable = mini(makeable, recipe_max - int(stock.get(recipe, 0)))
		if makeable <= 0:
			continue
		_reserve_recipe(available, recipe, makeable, fuel_per_cycle)
		_create_produce_order(ctx, now, recipe, makeable, {
			StockRequestService.ORDER_KEY: recipe, StockRequestService.FOOD_DAYS_KEY: true, StockRequestService.MISSING_KEY: "",
		})
		missing -= float(makeable) * calories
		changed = true
	if missing <= 0.0:
		return changed
	# b. Raccogli tutto il cibo.
	var extra := {
		StockRequestService.ORDER_KEY: StockRequestService.FOOD_DAYS_ORDER_KEY,
		"criterion_kind": PickUpAction.CriterionKind.CATEGORY,
		"criterion_category": SecondaryResourceTypes.Category.FOOD, "resource_name": "",
	}
	if kcal_per_trip <= 0.0:
		if days_orders.is_empty():
			_create_zone_order(ctx, now, DrawerOrderService.TYPE_GATHER, 1, -1, extra.duplicate())
			changed = true
		return changed
	# Viaggi già in lista e non presi da nessuno (2026-11-30): non portano niente finché qualcuno non li prende, ma lanciarne
	# altri non servirebbe: si tolgono dal conto dei nuovi.
	var waiting_trips := 0
	for order in days_orders:
		if not bool(order.get("taken", false)):
			waiting_trips += maxi(int(order.get("count", 1)), 0)
	var trips_needed := maxi(ceili(missing / kcal_per_trip) - waiting_trips, 0)
	var max_orders := StockRequestService.MAX_FOOD_DAYS_ORDERS if FOOD_DAYS_ORDER_CAP_ENABLED else FOOD_DAYS_NO_CAP
	var counts := StockRequestService.compute_new_order_counts(
		trips_needed, 0, 0, days_orders.size(), 1,
		StockRequestService.get_stock_series_max(StockRequestService.SOURCE_GATHER, ctx.game_data.stock_order_repeats_max), max_orders
	)
	counts = _limit_if_blocked(ctx, counts, days_orders.size(), DrawerOrderService.TYPE_GATHER, extra)
	FoodDaysAuditService.log_orders(trips_needed, counts, days_orders.size(), max_orders)
	for count in counts:
		_create_zone_order(ctx, now, DrawerOrderService.TYPE_GATHER, count, -1, extra.duplicate())
		changed = true
	return changed


# Carne cruda che i giorni di autonomia non cuociono (2026-10-16 — priorità: lavorazioni, poi i giorni): la carne degli
# ordini "transport" dell'essiccatoio non ancora presi. Quella degli ordini "Produci" è già tolta da _production_available.
# Modifica `available` sul posto. Anche il pesce crudo (2026-10-31), per ogni risorsa di StockRequestService.
# DERIVED_LEVEL_RESOURCES; la riserva cruda non c'è più (2026-10-31).
static func _food_days_free_meat_cut(game_data: GameData, available: Dictionary) -> void:
	for meat in StockRequestService.DERIVED_LEVEL_RESOURCES:
		var kept := 0
		for order in game_data.drawer_orders:
			if String(order.get("type", "")) == DrawerOrderService.TYPE_TRANSPORT and not order.has(FuelStockService.FUEL_TARGET_KEY) \
					and not DrawerOrderService.is_player_transport_order(order) and String(order.get("resource", "")) == meat:
				kept += int(order.get("quantity", 0))
		available[meat] = maxi(int(available.get(meat, 0)) - kept, 0)


# Calorie del cibo già avviato alla lavorazione (2026-10-16): per i giorni di autonomia è cibo in arrivo. Essiccata
# (avanzamento automatico): pezzi nell'essiccatoio, in viaggio e negli ordini "transport" aperti; ricette con lavoro: pezzi
# ancora da fare negli ordini già sulle postazioni (quelli del cassetto li conta _food_orders_arriving), tranne quelli
# riservati (il banchetto: va ai presenti, non nelle scorte).
static func _food_processing_calories(ctx: GameContext, stock: Dictionary) -> float:
	var total := 0.0
	for building in ctx.world.buildings:
		if building.is_demolished or building.rules == null or not building.rules.is_workstation:
			continue
		for order_key in ProductionService.get_order_keys(building):
			# Fermi senza ingredienti (2026-10-22): non sono cibo in arrivo.
			if ProductionService.is_order_reserved(building, order_key) or order_lacks_ingredients(building, order_key, stock, ctx.individuals):
				continue
			var rules := CaloricCalculator.get_caloric_source_rules(ProductionService.get_order_recipe(building, order_key))
			if rules != null and rules.category == SecondaryResourceTypes.Category.FOOD:
				total += float(ProductionService.get_order_units(building, order_key)) * rules.calories_per_unit
	for recipe in CaloricCalculator.list_secondary_resource_names():
		var rules := CaloricCalculator.get_caloric_source_rules(recipe)
		if rules == null or rules.category != SecondaryResourceTypes.Category.FOOD or rules.recipe_auto_progress_days <= 0:
			continue
		var ingredient := dry_ingredient(recipe)
		if ingredient == "":
			continue
		var pieces := dry_in_racks(ctx.world, recipe, ingredient) + dry_traveling(ctx.individuals, recipe)
		for order in ctx.game_data.drawer_orders:
			if String(order.get("type", "")) == DrawerOrderService.TYPE_TRANSPORT and String(order.get("recipe", "")) == recipe:
				pieces += int(order.get("quantity", 0))
		total += float(pieces) * rules.calories_per_unit
	return total


# Calorie da avere per i giorni di autonomia (2026-10-11): giorni minimi più il consumo fino al prossimo inventario (la
# frequenza), così a fine giro si è ancora al minimo e non sotto.
static func food_days_target_calories(ctx: GameContext, days: int) -> float:
	if days <= 0:
		return 0.0
	return (float(days) + float(ctx.game_data.inventory_interval_hours) / 24.0) * village_daily_calorie_need(ctx)


# Consumo giornaliero di calorie di tutti gli individui, con la stessa formula del consumo reale
# (HumanCalculator.get_daily_calorie_consumption: regole umane, fascia d'età, sesso, allattamento, era). Usato dal cassetto
# Scorte e dai giorni di autonomia.
static func village_daily_calorie_need(ctx: GameContext) -> float:
	var daily_need := 0.0
	if ctx.folk != null and ctx.folk.human_rules_ref != null and ctx.game_data != null:
		var era_rules := EraCalculator.get_era_rules(ctx.game_data.current_era_name)
		for member in ctx.individuals:
			daily_need += HumanCalculator.get_daily_calorie_consumption(
				ctx.folk.human_rules_ref, ctx.age_band_of(member), member.sex, member.dependent_child_id != -1, era_rules
			)
	return daily_need


# Calorie stimate di un viaggio "tutto il cibo": zaino × la densità calorica (calorie per spazio) più bassa tra i cibi
# raccoglibili che adesso si trovano in almeno una zona di raccolta; 0 se nessuno.
static func _food_calories_per_trip(ctx: GameContext, carry_capacity: float) -> float:
	var lowest := INF
	var areas := DrawerOrderService.zone_areas(ctx.game_data, DrawerOrderService.TYPE_GATHER)
	for resource_name in CaloricCalculator.list_secondary_resource_names():
		if not is_food(resource_name) or not TerrainScatteredResourceService.is_pickable(resource_name):
			continue
		if TerrainScatteredResourceService.is_resource_locked(resource_name):
			continue
		var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
		if rules.calories_per_unit <= 0.0 or rules.space_per_unit <= 0.0:
			continue
		var probe := {"criterion_kind": PickUpAction.CriterionKind.NAME, "criterion_category": -1, "resource_name": resource_name}
		var found := false
		for area in areas:
			if DrawerOrderService.area_has_targets(ctx, DrawerOrderService.TYPE_GATHER, area, null, {}, probe):
				found = true
				break
		if found:
			lowest = minf(lowest, rules.calories_per_unit / rules.space_per_unit)
	if lowest == INF or carry_capacity <= 0.0:
		return 0.0
	return lowest * carry_capacity


# Calorie in arrivo dagli ordini del magazzino per il cibo: raccolte di singoli cibi, "tutto il cibo", cibo da cuocere.
static func _food_orders_arriving(ctx: GameContext, claims: Dictionary, kcal_per_trip: float) -> float:
	var total := 0.0
	for order in ctx.game_data.drawer_orders:
		total += _food_order_calories(ctx, order, claims, kcal_per_trip)
	return total


# Calorie che un ordine del magazzino porterà ancora (0 se non è un ordine di cibo del magazzino).
# Raccolte (2026-11-30, richiesta utente — log [WM CIBO]: un viaggio di raccolta dura giorni, i viaggi da fare arrivano
# dopo settimane): solo il cibo già nello zaino di chi porta l'ordine, non i viaggi ancora da fare; ordine non preso = 0.
# Gli ordini "Produci" (carne da cuocere) restano contati per intero.
static func _food_order_calories(ctx: GameContext, order: Dictionary, claims: Dictionary, kcal_per_trip: float) -> float:
	if not order.has(StockRequestService.ORDER_KEY):
		return 0.0
	var key := String(order[StockRequestService.ORDER_KEY])
	var order_type := String(order.get("type", ""))
	if order_type == DrawerOrderService.TYPE_PRODUCE:
		var rules := CaloricCalculator.get_caloric_source_rules(key)
		if rules == null or rules.category != SecondaryResourceTypes.Category.FOOD:
			return 0.0
		return float(maxi(int(order.get("quantity", 1)), 1)) * rules.calories_per_unit
	if order_type != DrawerOrderService.TYPE_GATHER:
		return 0.0
	var claim: Dictionary = claims.get(int(order["id"]), {})
	var taken := bool(order.get("taken", false)) and not claim.is_empty()
	if not taken:
		return 0.0
	var all_food := key == StockRequestService.FOOD_DAYS_ORDER_KEY
	if not all_food and not is_food(key):
		return 0.0
	var total := 0.0
	for member in claim.get("members", []):
		total += _carried_food_calories(member as HumanIndividual, "" if all_food else key)
	return total


# Calorie del cibo nello zaino di `member` (solo `only_resource` se non vuoto): il carico, non le provviste.
static func _carried_food_calories(member: HumanIndividual, only_resource: String) -> float:
	if member == null:
		return 0.0
	var total := 0.0
	for resource_name in member.carried_resources.keys():
		if only_resource != "" and String(resource_name) != only_resource:
			continue
		var rules := CaloricCalculator.get_caloric_source_rules(String(resource_name))
		if rules != null and rules.category == SecondaryResourceTypes.Category.FOOD:
			total += float(member.get_carried_quantity(String(resource_name))) * rules.calories_per_unit
	return total


# Ricette di cibo con lavoro (non ad avanzamento automatico), dalla più calorica.
static func _food_recipes_by_calories() -> Array[String]:
	var recipes: Array[String] = []
	for name in CaloricCalculator.list_secondary_resource_names():
		var rules := CaloricCalculator.get_caloric_source_rules(name)
		if rules != null and rules.category == SecondaryResourceTypes.Category.FOOD and not rules.recipe_inputs.is_empty() \
				and rules.recipe_auto_progress_days <= 0:
			recipes.append(name)
	recipes.sort_custom(func(a: String, b: String) -> bool:
		return CaloricCalculator.get_caloric_source_rules(a).calories_per_unit > CaloricCalculator.get_caloric_source_rules(b).calories_per_unit
	)
	return recipes


# --- Helper comuni ---

static func is_food(resource_name: String) -> bool:
	var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	return rules != null and rules.category == SecondaryResourceTypes.Category.FOOD


# Nomi che il magazzino sta chiedendo: risorse raccoglibili sotto il loro livello e, se mancano giorni di autonomia, tutto
# il cibo raccoglibile (StockRuntimeState.fill_names, letti da HaulZoneService per riempire lo zaino).
static func _update_fill_names(ctx: GameContext, stock: Dictionary) -> void:
	var game_data := ctx.game_data
	var fill: Array[String] = []
	for resource_name in game_data.stock_min_levels.keys():
		var name := String(resource_name)
		if StockRequestService.source_kind_for(name) != StockRequestService.SOURCE_GATHER:
			continue
		if int(stock.get(name, 0)) < int(game_data.stock_min_levels[resource_name]):
			fill.append(name)
	if game_data.stock_min_food_days > 0:
		if VillageStockService.get_food_calories(stock) < food_days_target_calories(ctx, game_data.stock_min_food_days):
			for name in CaloricCalculator.list_secondary_resource_names():
				if is_food(name) and TerrainScatteredResourceService.is_pickable(name) and not fill.has(name):
					fill.append(name)
	game_data.stock_runtime.fill_names = fill


# Nome mostrato di un ordine del magazzino: la risorsa, o "Cibo" per i giorni di autonomia.
static func order_display_name(order: Dictionary) -> String:
	var key := String(order.get(StockRequestService.ORDER_KEY, ""))
	if key == StockRequestService.FOOD_DAYS_ORDER_KEY:
		return GameContext.tr_text("warehouse_food_days_name")
	return IconRegistry.get_resource_display_name(key)


# Unità coperte da un ordine del magazzino: quello che resta della serie × resa, più quanto della risorsa portano già nello
# zaino i suoi lavoratori (raccolto ma non ancora scaricato: altrimenti nel viaggio verso il magazzino il deficit
# sembrerebbe scoperto e nascerebbe un ordine doppio).
static func _order_coverage(order: Dictionary, claims: Dictionary, resource_name: String, unit_yield: int) -> int:
	var claim: Dictionary = claims.get(int(order["id"]), {})
	var taken := bool(order.get("taken", false)) and not claim.is_empty()
	var remaining := maxi(int(order.get("count", 1)) - (int(claim.get("done", 0)) if taken else 0), 0)
	var coverage := remaining * unit_yield
	if taken:
		for member in claim.get("members", []):
			coverage += (member as HumanIndividual).get_carried_quantity(resource_name)
	return coverage


# Resa di un'unità dell'ordine: viaggio (zaino medio), pianta tagliata o estrazione.
static func _unit_yield(resource_name: String, source_kind: String, carry_capacity: float) -> int:
	match source_kind:
		StockRequestService.SOURCE_GATHER:
			return StockRequestService.get_gather_units_per_trip(resource_name, carry_capacity)
		StockRequestService.SOURCE_CUT:
			return StockRequestService.get_cut_yield_per_plant(resource_name)
		StockRequestService.SOURCE_QUARRY:
			return StockRequestService.get_quarry_yield_per_extraction(resource_name)
		StockRequestService.SOURCE_MOW:
			return ExtractionSourceService.units_per_extraction(ExtractionSourceService.SOURCE_HAY)
	return 0


# Zaino medio di chi può raccogliere (non neonati né bambini), per stimare un viaggio; 0 se nessuno.
static func average_carry_capacity(ctx: GameContext) -> float:
	var total := 0.0
	var count := 0
	for member in ctx.individuals:
		var age_band := ctx.age_band_of(member)
		if age_band == HumanTypes.AgeBand.INFANT or age_band == HumanTypes.AgeBand.CHILD or member.max_carry_capacity <= 0.0:
			continue
		total += member.max_carry_capacity
		count += 1
	return total / float(count) if count > 0 else 0.0


# --- Voci della campanella ("In sospeso") ---

# Inventario in coda da almeno un intervallo (inventory_overdue_hours) e nessuno che lo fa.
static func collect_inventory_entries(ctx: GameContext, now: float) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if not is_enabled(ctx) or not is_inventory_due(ctx.game_data, now) or not inventory_workers(ctx.individuals).is_empty():
		return entries
	if ctx.game_data.last_inventory_end >= 0.0:
		var overdue_hours := (now - next_inventory_time(ctx.game_data)) * 24.0
		if overdue_hours < inventory_overdue_hours(ctx.game_data):
			return entries
		var text := GameContext.tr_text("pending_inventory_overdue").format({"hours": int(floor(overdue_hours))})
		var entry := PendingEntryService.make_entry("inventory_overdue", text, {"kind": "none", "id": -1, "macro": Vector2i(-1, -1), "sort": 0.0, "name": text}, false)
		entry["disabled_reason"] = GameContext.tr_text("pending_stock_blocked_detail")
		entries.append(entry)
	return entries


# Una voce per ogni ordine del magazzino non preso e bloccato, "Magazzino · <risorsa>" con il motivo sotto; nessun posto da
# centrare (l'ordine sta nella coda delle task). L'essiccatoio ha i suoi avvisi (collect_dry_entries); gli ordini
# dell'inventario in corso non sono ancora usciti.
# `board_jobs` (2026-11-14, scattini — 3-11 ms a secondo): i lavori del giro (DrawerOrderJobProvider._zone_job ha già
# calcolato zone_blocked_reason per ogni ordine di zona, in "blocked_reason"); se l'ordine non c'è (nato dopo il giro) si
# ricalcola come prima.
static func collect_blocked_entries(ctx: GameContext, board_jobs: Array[Dictionary] = []) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if ctx.game_data == null or not JobBoardService.is_enabled(ctx.folk):
		return entries
	var round_reasons: Dictionary = {}
	for job in board_jobs:
		if job.has("blocked_reason"):
			round_reasons[String(job["key"])] = String(job["blocked_reason"])
	# Motivo statico degli ordini "Produci" per ricetta (2026-11-14): uguale per tutti gli ordini della stessa ricetta
	# nello stesso giro, calcolato una volta sola.
	var static_by_recipe: Dictionary = {}
	for order in ctx.game_data.drawer_orders:
		if not order.has(StockRequestService.ORDER_KEY) or bool(order.get("taken", false)):
			continue
		var order_type := String(order.get("type", ""))
		if order_type == DrawerOrderService.TYPE_TRANSPORT or bool(order.get(StockRequestService.INVENTORY_PENDING_KEY, false)):
			continue
		var reason := ""
		if order_type == DrawerOrderService.TYPE_PRODUCE:
			var recipe := String(order.get("recipe", ""))
			if not static_by_recipe.has(recipe):
				static_by_recipe[recipe] = produce_static_reason(ctx, recipe)
			reason = String(static_by_recipe[recipe])
			if reason == "":
				reason = String(order.get(StockRequestService.MISSING_KEY, ""))
		else:
			var order_key := JobBoardService.drawer_order_key(int(order["id"]))
			if round_reasons.has(order_key):
				reason = String(round_reasons[order_key])
			else:
				reason = DrawerOrderJobProvider.zone_blocked_reason(ctx, order_type, int(order.get("zone_id", -1)), null, order)
		if reason == "":
			continue
		var row_name := GameContext.tr_text("pending_stock_blocked").format({"resource": order_display_name(order)})
		var entry := PendingEntryService.make_entry("stock_blocked:%d" % int(order["id"]), "%s\n%s" % [row_name, reason], {
			"kind": "none", "id": -1, "macro": Vector2i(-1, -1), "sort": float(order["id"]),
			"name": row_name, "detail": reason,
		}, false)
		entry["disabled_reason"] = GameContext.tr_text("pending_stock_blocked_detail")
		entries.append(entry)
	return entries


# Una voce per prodotto dell'essiccatoio con un motivo nell'ultimo giro del magazzino ("Magazzino · Carne essiccata", motivo
# sotto; StockRuntimeState.dry_warnings).
static func collect_dry_entries(game_data: GameData) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for recipe in game_data.stock_runtime.dry_warnings.keys():
		var row_name := GameContext.tr_text("pending_stock_blocked").format({"resource": IconRegistry.get_resource_display_name(String(recipe))})
		var reason := String(game_data.stock_runtime.dry_warnings[recipe])
		var entry := PendingEntryService.make_entry("stock_dry:%s" % String(recipe), "%s\n%s" % [row_name, reason], {
			"kind": "none", "id": -1, "macro": Vector2i(-1, -1), "sort": 0.0, "name": row_name, "detail": reason,
		}, false)
		entry["disabled_reason"] = GameContext.tr_text("pending_stock_blocked_detail")
		entries.append(entry)
	return entries
