class_name DrawerOrderJobProvider
extends RefCounted

# Fornitore "ordini del cassetto" della lista dei lavori (2026-10-09; spostato da GameScene il 2026-10-17, refactoring
# GameScene blocco 2c): un lavoro per voce di GameData.drawer_orders, chiave "order:<id>". "Produci" (tipo produce,
# edificio scelto al momento: DrawerOrderService.choose_produce_building), ordini di zona (taglio, estrazione, raccolta,
# caccia) e ordini "transport" del gestore scorte. Qui la parte di regola (quali lavori, chi può prenderli, chi ci
# lavora); presa, X e Rimetti in coda restano alla scena.
# Gli ordini "transport" (essiccatoio, combustibile) li crea il gestore delle scorte (WarehouseManagerService): destinazione,
# sorgente e quantità si scelgono al momento (WarehouseManagerService.transport_order_pick).


static func collect(ctx: GameContext, provider: Dictionary, assigned: Dictionary) -> Array[Dictionary]:
	var state: Dictionary = {}
	collect_step(ctx, provider, assigned, state, 0)
	return state["jobs"]


# Ordini del cassetto a tappe (2026-12-07, scatti col cassetto pieno: 30+ ordini, 15–30 ms in un solo fotogramma del giro
# della lista — JobBoardRound): un pezzo di ordini per chiamata finché il tempo `budget_usec` non è speso (almeno un
# ordine per chiamata, così il giro avanza sempre; 0 = tutti in una volta, come `collect`). `state` è vuoto alla prima
# chiamata e tiene fra le tappe: elenco degli ordini fotografato all'inizio, posti occupati, prenotazioni di zona, indice
# e lavori raccolti ("jobs"). true quando gli ordini sono finiti. Assegnazioni e prenotazioni restano quelle dell'inizio,
# come la firma del giro: un cambiamento a metà fa rifare la lista alla prima domanda.
static func collect_step(ctx: GameContext, provider: Dictionary, assigned: Dictionary, state: Dictionary, budget_usec: int) -> bool:
	# Tempi per tipo d'ordine (2026-10-24, assegnatore — JobBoardTimingService): "ordine:<tipo>", più "ordini (prima)" per
	# le prenotazioni lette una volta sola.
	var timing := JobBoardTimingService.is_enabled()
	var started := JobBoardTimingService.now() if timing else 0
	if state.is_empty():
		var jobs: Array[Dictionary] = []
		state["jobs"] = jobs
		state["index"] = 0
		state["orders"] = ctx.game_data.drawer_orders.duplicate()
		if (state["orders"] as Array).is_empty():
			return true
		var busy_counts: Dictionary = {}
		for claimed_key in assigned["produce"].keys():
			var building_id := int(String(claimed_key).get_slice(":", 0))
			busy_counts[building_id] = int(busy_counts.get(building_id, 0)) + 1
		state["busy_counts"] = busy_counts
		Perf3D.mark(&"gb_drawer_order") # TEMPORANEO misura bacheca: fin qui
		state["zone_claims"] = DrawerOrderService.collect_zone_claims(ctx.individuals)
		Perf3D.mark(&"gbo_prenotazioni") # TEMPORANEO misura bacheca
		if timing:
			JobBoardTimingService.add("ordini (prima)", started)
	var orders: Array = state["orders"]
	var jobs_out: Array[Dictionary] = state["jobs"]
	var busy: Dictionary = state["busy_counts"]
	var claims: Dictionary = state["zone_claims"]
	var step_start := Time.get_ticks_usec()
	var index := int(state["index"])
	while index < orders.size():
		var order: Dictionary = orders[index]
		index += 1
		# Ordini decisi da un inventario ancora in corso (2026-10-11): escono alla fine del conteggio.
		if bool(order.get(StockRequestService.INVENTORY_PENDING_KEY, false)):
			continue
		var order_type := String(order.get("type", ""))
		started = JobBoardTimingService.now() if timing else 0
		if DrawerOrderService.is_zone_order_type(order_type):
			jobs_out.append(_zone_job(ctx, provider, order, claims))
		elif order_type == DrawerOrderService.TYPE_TRANSPORT:
			jobs_out.append(_transport_job(ctx, provider, order))
		elif order_type == DrawerOrderService.TYPE_PRODUCE:
			jobs_out.append(_produce_job(ctx, provider, order, busy))
		else:
			continue
		Perf3D.mark_count(StringName("gbo_" + order_type)) # TEMPORANEO misura bacheca: ordini di questo tipo
		if timing:
			JobBoardTimingService.add("ordine:%s" % order_type, started)
		if budget_usec > 0 and Time.get_ticks_usec() - step_start >= budget_usec:
			break
	state["index"] = index
	return index >= orders.size()


static func _produce_job(ctx: GameContext, provider: Dictionary, order: Dictionary, busy_counts: Dictionary) -> Dictionary:
	var order_id := int(order["id"])
	var recipe := String(order.get("recipe", ""))
	var quantity := maxi(int(order.get("quantity", 1)), 1)
	var timing := JobBoardTimingService.is_enabled() # TEMPORANEO misura bacheca
	var started := JobBoardTimingService.now() if timing else 0 # TEMPORANEO misura bacheca
	# Ordine scalzato legato alla sua postazione (2026-10-23, ProductionEvictionService.EVICTED_FROM_KEY): solo lì.
	var bound := ProductionEvictionService.bound_building(ctx.world, order)
	var building := DrawerOrderService.choose_produce_building(ctx.world, recipe, quantity, busy_counts, false, bound)
	if timing: # TEMPORANEO misura bacheca
		JobBoardTimingService.add("produce: edificio", started)
		started = JobBoardTimingService.now()
	# Nessun posto libero (2026-10-23, ProductionEvictionService): si prende il posto di un ordine in attesa di materiali,
	# Un ordine già scalzato (anti ping-pong) solo se ha già gli ingredienti di un ciclo (2026-11-10,
	# ProductionEvictionService.has_inputs_for_cycle), e solo nella sua postazione se è legato.
	var evict: Dictionary = {}
	var evict_tried := building == null # TEMPORANEO misura bacheca
	if building == null:
		var already_evicted := order.has(ProductionEvictionService.EVICTED_KEY)
		evict = ProductionEvictionService.find_evictable(ctx.world, ctx.individuals, recipe, quantity, bound)
		if already_evicted and not evict.is_empty() \
				and not ProductionEvictionService.has_inputs_for_cycle(ctx.world, evict["building"], recipe):
			evict = {}
		if not evict.is_empty():
			building = evict["building"]
	if timing and evict_tried: # TEMPORANEO misura bacheca
		JobBoardTimingService.add("produce: scalzare", started)
	if timing: # TEMPORANEO misura bacheca
		started = JobBoardTimingService.now()
	var blocked_reason := ""
	if building == null:
		blocked_reason = GameContext.tr_text("drawer_order_waiting_evicted_building").format({
			"building": "%s #%d" % [bound.get_display_name(), bound.id]
		}) if bound != null else WarehouseManagerService.no_building_reason(ctx, recipe)
		if timing: # TEMPORANEO misura bacheca
			JobBoardTimingService.add("produce: motivo senza edificio", started)
			started = JobBoardTimingService.now()
	# Attrezzo (2026-10-11, stessa regola degli ordini di zona): addosso a qualcuno, nell'Attrezzeria dell'edificio, o da
	# prendere in deposito; altrimenti un edificio la cui Attrezzeria lo copra; nessuno = "Nessuno ha <attrezzo>".
	if building != null:
		var tool_reason := ToolFetchService.blocked_reason(
			ctx, BuildingToolkitService.filter_uncovered(building, ToolFetchService.recipe_tool_categories(recipe)), DrawerOrderService.TYPE_PRODUCE
		)
		if tool_reason != "":
			var covering := DrawerOrderService.choose_produce_building(ctx.world, recipe, quantity, busy_counts, true, bound)
			if covering != null:
				building = covering
				evict = {}
			else:
				blocked_reason = tool_reason
		if timing: # TEMPORANEO misura bacheca
			JobBoardTimingService.add("produce: attrezzi", started)
			started = JobBoardTimingService.now()
	# Niente posto senza ingredienti (2026-12-05, richiesta utente — ProductionEvictionService.input_gate_reason): l'ordine
	# prende la postazione solo con gli ingredienti di un ciclo (deposito dell'edificio più quelli prelevabili dagli altri);
	# altrimenti resta in coda con "Mancano: …" e riprova al giro dopo. Sostituisce, per la presa, la regola del 2026-10-23
	# (assegnato come un cantiere anche senza materiali): così un ordine in attesa non tiene più occupato il posto in cui si
	# fa il suo ingrediente. "Mancano: …" del magazzino (MISSING_KEY) resta per la campanella.
	if building != null and blocked_reason == "":
		blocked_reason = ProductionEvictionService.input_gate_reason(
			ctx.world, building, recipe, JobBoardService.drawer_order_key(order_id), "ordine del cassetto #%d %s ×%d" % [order_id, recipe, quantity]
		)
	if timing: # TEMPORANEO misura bacheca (2026-12-07): ingredienti separati dal testo
		JobBoardTimingService.add("produce: ingredienti", started)
		started = JobBoardTimingService.now()
	var from_warehouse := order.has(StockRequestService.ORDER_KEY)
	var row_name := GameContext.tr_text("drawer_order_produce_row").format({"recipe": IconRegistry.get_resource_display_name(recipe), "quantity": quantity})
	var building_text := (" @ %s #%d" % [building.building_type_name, building.id]) if building != null else ""
	if timing: # TEMPORANEO misura bacheca
		JobBoardTimingService.add("produce: testo", started)
	return {
		"key": JobBoardService.drawer_order_key(order_id), "kind": "produce", "name": row_name, "text": row_name,
		"log_name": "ordine del cassetto #%d %s ×%d%s" % [order_id, recipe, quantity, building_text],
		"icon": {"resource": recipe},
		# Nessun posto sulla mappa: macrocella fuori dal mondo = 🎯 spento e nessuna icona lampeggiante.
		"macro": Vector2i(-1, -1), "microcell": Vector2i(-1, -1), "reach_target": building,
		"entry_kind": "drawer_order", "id": order_id, "sort": float(order_id) + DrawerOrderService.PRODUCE_JOB_SORT_OFFSET,
		"assigned": false, "hidden": false, "warehouse": from_warehouse,
		"blocked_reason": blocked_reason,
		"target": building, "provider": provider, "order": order, "recipe": recipe, "quantity": quantity,
		# Ordine in attesa da scalzare alla presa ({} se c'è un posto libero), vedi ProductionEvictionService.
		"evict": evict,
	}


# Motivo del blocco di un ordine "transport" senza destinazione o sorgente adesso, per tipo d'ordine (2026-11-28,
# richiesta utente: mangiatoie, lettiere, letame, prodotti e capanni del campo cadevano su "Nessun essiccatoio").
# L'essiccatoio resta l'ultimo caso: è l'ordine "transport" senza chiavi proprie.
static func _transport_blocked_key(order: Dictionary) -> String:
	if order.has(WaterShelterStockService.WATER_TARGET_KEY):
		return "pending_stock_water_blocked"
	if DrawerOrderService.is_player_transport_order(order):
		return "drawer_order_player_transport_blocked"
	if order.has(WarehouseManagerService.STOCK_WASTE_KEY):
		return "pending_stock_waste_blocked"
	if order.has(ToolkitStockService.TOOLKIT_TARGET_KEY):
		return "pending_stock_toolkit_blocked"
	if order.has(FuelStockService.FUEL_TARGET_KEY):
		return "pending_stock_fuel_blocked"
	if order.has(FeederStockService.FEEDER_TARGET_KEY):
		return "pending_stock_feeder_blocked"
	if order.has(BeddingStockService.BEDDING_TARGET_KEY):
		return "pending_stock_bedding_blocked"
	if order.has(ManureStockService.MANURE_SOURCE_KEY):
		return "pending_stock_manure_blocked"
	if order.has(LiveProductStockService.LIVE_PRODUCT_SOURCE_KEY):
		return "pending_stock_live_product_blocked"
	if order.has(FieldSeedStockService.SEED_TARGET_KEY):
		return "pending_stock_field_seed_blocked"
	if order.has(FieldSeedStockService.SEED_REMOVE_KEY):
		return "pending_stock_field_seed_remove_blocked"
	if order.has(IngredientStockService.TARGET_KEY):
		return "pending_stock_ingredient_blocked"
	return "pending_stock_dry_blocked"


# Riga di un ordine "transport" del magazzino: "Porta N <risorsa> all'essiccatoio" o "… combustibile a <edificio>", sulla
# destinazione scelta adesso; non prendibile se nessuna destinazione con posto o nessuna sorgente.
static func _transport_job(ctx: GameContext, provider: Dictionary, order: Dictionary) -> Dictionary:
	var order_id := int(order["id"])
	var pick := WarehouseManagerService.transport_order_pick(ctx.world, null, order)
	var target: Building = pick.get("target", null)
	var is_fuel := order.has(FuelStockService.FUEL_TARGET_KEY)
	var resource_name := String(pick.get("resource", order.get("resource", "")))
	var quantity := int(pick.get("quantity", order.get("quantity", 1)))
	var row_name := GameContext.tr_text("drawer_order_dry_row").format({"quantity": quantity, "resource": IconRegistry.get_resource_display_name(resource_name)})
	var is_waste := order.has(WarehouseManagerService.STOCK_WASTE_KEY)
	var is_toolkit := order.has(ToolkitStockService.TOOLKIT_TARGET_KEY)
	# Acqua per tettoia (2026-11-07): "Tettoia dell'acqua: riempi 2 giare".
	var is_water := order.has(WaterShelterStockService.WATER_TARGET_KEY)
	if is_water:
		var water_target := WarehouseManagerService.find_building(ctx.world, int(order[WaterShelterStockService.WATER_TARGET_KEY]))
		target = water_target
		row_name = GameContext.tr_text("drawer_order_water_row").format({
			"quantity": int(order.get("quantity", 1)), "building": water_target.get_display_name() if water_target != null else "",
		})
	# Attrezzeria (2026-10-18): "Legnaia: porta 2 Asce".
	if is_toolkit:
		var toolkit_target := WarehouseManagerService.find_building(ctx.world, int(order[ToolkitStockService.TOOLKIT_TARGET_KEY]))
		row_name = GameContext.tr_text("drawer_order_toolkit_row").format({
			"quantity": quantity, "resource": IconRegistry.get_resource_display_name(resource_name),
			"building": toolkit_target.get_display_name() if toolkit_target != null else "",
		})
	# Mangiatoia (2026-11-14): "Tettoia delle gabbie: mangiatoia, porta 60 Verdure".
	if order.has(FeederStockService.FEEDER_TARGET_KEY):
		var feeder_target := WarehouseManagerService.find_building(ctx.world, int(order[FeederStockService.FEEDER_TARGET_KEY]))
		row_name = GameContext.tr_text("drawer_order_feeder_row").format({
			"quantity": quantity, "resource": IconRegistry.get_resource_display_name(resource_name),
			"building": feeder_target.get_display_name() if feeder_target != null else "",
		})
	# Pulizia del letame (2026-11-17): "Conigliera: pulizia, porta via 50 Letame".
	if order.has(ManureStockService.MANURE_SOURCE_KEY):
		var manure_source := WarehouseManagerService.find_building(ctx.world, int(order[ManureStockService.MANURE_SOURCE_KEY]))
		row_name = GameContext.tr_text("drawer_order_manure_row").format({
			"quantity": quantity, "resource": IconRegistry.get_resource_display_name(resource_name),
			"building": manure_source.get_display_name() if manure_source != null else "",
		})
	# Raccolta dei prodotti da vivi (2026-11-17): "Pollaio: raccolta, porta via 10 Uova".
	if order.has(LiveProductStockService.LIVE_PRODUCT_SOURCE_KEY):
		var product_source := WarehouseManagerService.find_building(ctx.world, int(order[LiveProductStockService.LIVE_PRODUCT_SOURCE_KEY]))
		row_name = GameContext.tr_text("drawer_order_live_product_row").format({
			"quantity": quantity, "resource": IconRegistry.get_resource_display_name(resource_name),
			"building": product_source.get_display_name() if product_source != null else "",
		})
	# Lettiera (2026-11-17): "Conigliera: lettiera, porta 30 Paglia".
	if order.has(BeddingStockService.BEDDING_TARGET_KEY):
		var bedding_target := WarehouseManagerService.find_building(ctx.world, int(order[BeddingStockService.BEDDING_TARGET_KEY]))
		row_name = GameContext.tr_text("drawer_order_bedding_row").format({
			"quantity": quantity, "resource": IconRegistry.get_resource_display_name(resource_name),
			"building": bedding_target.get_display_name() if bedding_target != null else "",
		})
	# Capanno del campo (2026-11-15, "Semi nei campi"): "Campo: capanno, porta 200 Orzo" / "… porta via 100 Orzo".
	if order.has(FieldSeedStockService.SEED_TARGET_KEY) or order.has(FieldSeedStockService.SEED_REMOVE_KEY):
		var removing := order.has(FieldSeedStockService.SEED_REMOVE_KEY)
		var shed := WarehouseManagerService.find_building(ctx.world, int(order[FieldSeedStockService.SEED_REMOVE_KEY if removing else FieldSeedStockService.SEED_TARGET_KEY]))
		row_name = GameContext.tr_text("drawer_order_field_seed_remove_row" if removing else "drawer_order_field_seed_row").format({
			"quantity": quantity, "resource": IconRegistry.get_resource_display_name(resource_name),
			"building": shed.get_display_name() if shed != null else "",
		})
	# Scorta di ingredienti (2026-12-11): "Forno d'argilla: scorta, porta 100 Semola d'orzo".
	if order.has(IngredientStockService.TARGET_KEY):
		var station := WarehouseManagerService.find_building(ctx.world, int(order[IngredientStockService.TARGET_KEY]))
		row_name = GameContext.tr_text("drawer_order_ingredient_stock_row").format({
			"quantity": quantity, "resource": IconRegistry.get_resource_display_name(resource_name),
			"building": station.get_display_name() if station != null else "",
		})
	# Eccedenza da buttare (2026-10-18): "Buttare · 70 Rametti".
	if is_waste:
		row_name = GameContext.tr_text("drawer_order_waste_row").format({"quantity": quantity, "resource": IconRegistry.get_resource_display_name(resource_name)})
	# Ordine "Trasporta" del giocatore (2026-11-06): "Trasporta 3 Giara · Capanna del vasaio → Sito di deposito".
	var is_player := DrawerOrderService.is_player_transport_order(order)
	if is_player:
		var player_source := WarehouseManagerService.find_building(ctx.world, int(order[DrawerOrderService.TRANSPORT_SOURCE_KEY]))
		var player_target := WarehouseManagerService.find_building(ctx.world, int(order.get(DrawerOrderService.TRANSPORT_TARGET_KEY, -1)))
		target = player_target
		row_name = GameContext.tr_text("drawer_order_player_transport_row").format({
			"quantity": quantity, "resource": IconRegistry.get_resource_display_name(resource_name),
			"source": player_source.get_display_name() if player_source != null else "",
			"target": player_target.get_display_name() if player_target != null else "",
		})
	var icon: Dictionary = {"resource": resource_name}
	var blocked_key := _transport_blocked_key(order) if pick.is_empty() else ""
	# Mangiatoia (2026-12-06): "piena" e "nessun cibo nei magazzini" separati.
	if pick.is_empty() and order.has(FeederStockService.FEEDER_TARGET_KEY):
		blocked_key = FeederStockService.blocked_reason_key(ctx.game_data,
			WarehouseManagerService.find_building(ctx.world, int(order[FeederStockService.FEEDER_TARGET_KEY])))
	if is_fuel:
		var fuel_target := WarehouseManagerService.find_building(ctx.world, int(order[FuelStockService.FUEL_TARGET_KEY]))
		var fuel_quantity: Variant = quantity
		var fuel_resource := IconRegistry.get_resource_display_name(resource_name)
		# Bloccato (2026-10-19, richiesta utente): nessun combustibile scelto, quindi la quantità vera dell'ordine (in
		# fuel_value) e "combustibile" con il fuoco, invece di una risorsa vuota con quantità 1.
		if pick.is_empty():
			fuel_quantity = String.num(snappedf(float(order.get(FuelStockService.FUEL_AMOUNT_KEY, 0.0)), 0.1))
			fuel_resource = GameContext.tr_text("pending_material_fuel")
			icon = {"text": "🔥"}
		row_name = GameContext.tr_text("drawer_order_fuel_row").format({
			"quantity": fuel_quantity, "resource": fuel_resource,
			"building": fuel_target.get_display_name() if fuel_target != null else "",
		})
	return {
		# Mangiatoie (2026-11-16) e lettiere (2026-11-17), richiesta utente: riga Allevamento per priorità e "Più adatto"; il compito resta il trasporto.
		"key": JobBoardService.drawer_order_key(order_id),
		"kind": DomesticTransferJobProvider.KIND if order.has(FeederStockService.FEEDER_TARGET_KEY) \
			or order.has(BeddingStockService.BEDDING_TARGET_KEY) \
			or order.has(ManureStockService.MANURE_SOURCE_KEY) \
			or order.has(LiveProductStockService.LIVE_PRODUCT_SOURCE_KEY) else "transport",
		"name": row_name, "text": row_name,
		"log_name": "ordine del cassetto #%d trasporto: %d %s" % [order_id, quantity, resource_name],
		"icon": icon,
		"macro": Vector2i(target.macro_x, target.macro_y) if target != null else Vector2i(-1, -1),
		"microcell": Vector2i(target.micro_x, target.micro_y) if target != null else Vector2i(-1, -1), "reach_target": target,
		"entry_kind": "drawer_order", "id": order_id, "sort": float(order_id) + DrawerOrderService.PRODUCE_JOB_SORT_OFFSET,
		"assigned": false, "hidden": false, "warehouse": order.has(StockRequestService.ORDER_KEY),
		"blocked_reason": "" if blocked_key == "" else GameContext.tr_text(blocked_key),
		"target": target, "provider": provider, "order": order,
	}


# Idoneità di un ordine "transport": la Transport Task di prova (deposito → destinazione) passa il controllo di età/energia.
static func transport_rejection(ctx: GameContext, worker: HumanIndividual, job: Dictionary) -> String:
	var order: Dictionary = job["order"]
	var timing := JobBoardTimingService.is_enabled() # TEMPORANEO misura bacheca
	var started := JobBoardTimingService.now() if timing else 0 # TEMPORANEO misura bacheca
	var pick := WarehouseManagerService.transport_order_pick(ctx.world, worker, order)
	if timing: # TEMPORANEO misura bacheca
		JobBoardTimingService.add("transport: scelta sorgente/destinazione", started)
		started = JobBoardTimingService.now()
	if pick.is_empty():
		return "nessuna destinazione con posto o nessuna sorgente raggiungibile"
	var task := WarehouseManagerService.transport_order_task(worker, order, pick)
	if timing: # TEMPORANEO misura bacheca
		JobBoardTimingService.add("transport: task di prova", started)
		started = JobBoardTimingService.now()
	if task == null:
		return "nessun posto nella destinazione"
	if timing: # TEMPORANEO misura bacheca
		var reason := worker.get_assign_rejection_reason(task, ctx.age_band_of(worker))
		JobBoardTimingService.add("transport: età/energia", started)
		if reason != HumanIndividual.ASSIGN_OK or not order.has(WaterShelterStockService.WATER_TARGET_KEY):
			return reason
	# Riempimento delle giare (2026-11-07): una giara piena non si porta a mano, serve un travois (trainato o da prendere).
	if order.has(WaterShelterStockService.WATER_TARGET_KEY) and not ToolFetchService.can_get_towed(ctx, worker):
		return "nessun travois per la giara piena"
	return worker.get_assign_rejection_reason(task, ctx.age_band_of(worker))


# Riga di un ordine di zona: "Taglia N piante · …" / "Estrai N pietre · …" con "Zona automatica" o il nome della zona,
# icona del lavoro; 🎯 sulla zona fissata.
static func _zone_job(ctx: GameContext, provider: Dictionary, order: Dictionary, claims: Dictionary) -> Dictionary:
	var order_type := String(order.get("type", DrawerOrderService.TYPE_CUT))
	# Tempi (2026-10-25, picco di "ordine:gather" fuori dal bersaglio): "voce <tipo>: riga" (prenotazioni, avanzamento,
	# scritte), "voce <tipo>: blocco" (zone_blocked_reason, con dentro "attrezzi (lista)" e "bersaglio <tipo>: …"),
	# "voce <tipo>: chiusura" (raggiungibilità e voce).
	var timing := JobBoardTimingService.is_enabled()
	var started := JobBoardTimingService.now() if timing else 0
	var is_quarry := order_type == DrawerOrderService.TYPE_QUARRY
	var order_id := int(order["id"])
	var zone_id := int(order.get("zone_id", -1))
	var area: WorkArea = WorkAreaService.find_by_id(ctx.game_data, zone_id) if zone_id >= 0 else null
	var claim: Dictionary = claims.get(order_id, {})
	var is_assigned := bool(order.get("taken", false)) and not claim.is_empty()
	var remaining := maxi(int(order.get("count", 1)) - (int(claim.get("done", 0)) if is_assigned else 0), 1)
	# Riga (2026-10-09): appena creato "<quanti>"; una volta preso, l'avanzamento dell'ordine intero "fatti/totale" (anche
	# attraverso interruzioni e riprese da altri). Zona: solo quella scelta dal giocatore.
	var total := DrawerOrderService.order_total(order)
	var done := int(order.get("done_before", 0)) + (int(claim.get("done", 0)) if is_assigned else 0)
	# La carne consegnata può superare l'obiettivo (l'ultima preda porta tutta la sua); gli altri tipi no.
	if order_type != DrawerOrderService.TYPE_HUNT:
		done = mini(done, total)
	var is_started := bool(order.get("started", false)) or is_assigned or done > 0
	var row_key := "drawer_order_quarry_row" if is_quarry else "drawer_order_cut_row"
	var icon_key := "quarry" if is_quarry else "cut"
	var row_args := {"count": total, "done": done, "total": total}
	if is_quarry and DrawerOrderService.order_source(order) == ExtractionSourceService.SOURCE_CLAY:
		row_key = "drawer_order_clay_row"
	if order_type == DrawerOrderService.TYPE_MOW:
		row_key = "drawer_order_mow_row"
		icon_key = "mow"
	if order_type == DrawerOrderService.TYPE_GATHER:
		row_key = "drawer_order_gather_row"
		row_args["target"] = gather_target_text(order)
		icon_key = "pickup"
	elif order_type == DrawerOrderService.TYPE_HUNT:
		row_key = "drawer_order_hunt_row"
		icon_key = "hunt"
	elif order_type == DrawerOrderService.TYPE_FISH:
		row_key = "drawer_order_fish_row"
		icon_key = "fish"
	# Avviato (2026-10-11): il nome senza conto, "fatti/totale" va nella seconda riga della voce ("progress").
	var progress := ""
	if is_started:
		row_key = row_key.replace("_row", "_started_row")
		progress = "%d/%d" % [done, total]
	elif total == 1:
		row_key += "_one"
	var row_name := GameContext.tr_text(row_key).format(row_args)
	if zone_id >= 0:
		row_name = GameContext.tr_text("drawer_order_zone_suffix").format({
			"row": row_name, "zone": area.name if area != null else GameContext.tr_text("drawer_cut_zone_gone"),
		})
	var macro := Vector2i(-1, -1)
	var microcell := Vector2i(-1, -1)
	if area != null:
		macro = area.macro_coords
		microcell = area.rect.position + area.rect.size / 2
	# Ordine creato dal magazzino (2026-10-11): magazzino nell'angolo dell'icona della riga.
	var from_warehouse := order.has(StockRequestService.ORDER_KEY)
	if timing:
		JobBoardTimingService.add("voce %s: riga" % order_type, started)
		started = JobBoardTimingService.now()
	# Prima della voce: per taglio/estrazione sceglie anche il bersaglio dell'ordine, letto da reach_target.
	# Ordine preso che in questo momento nessuno porta (2026-10-25, richiesta utente — picchi di 6–7 ms in "voce gather:
	# blocco"): niente motivo di blocco, come per quelli portati. Prima passava dal giro su tutte le zone
	# (area_has_targets, celle rilette a memoria scaduta); settle_zone_orders lo rimette in coda e da lì vale il bersaglio.
	var blocked_reason := "" if bool(order.get("taken", false)) else zone_blocked_reason(ctx, order_type, zone_id, area, order)
	if timing:
		JobBoardTimingService.add("voce %s: blocco" % order_type, started)
		started = JobBoardTimingService.now()
	var job := {
		"key": JobBoardService.drawer_order_key(order_id), "kind": order_type, "name": row_name,
		"warehouse": from_warehouse, "progress": progress,
		"text": (row_name + "\n" + GameContext.tr_text("task_assignment_warehouse_tag_tooltip")) if from_warehouse else row_name,
		"log_name": "ordine del cassetto #%d %s ×%d (%s)" % [order_id, order_type, remaining, "zona automatica" if zone_id < 0 else "zona #%d" % zone_id],
		"icon": {"command": icon_key}, "macro": macro, "microcell": microcell,
		# Raggiungibilità vera nel controllo di idoneità (zona e bersaglio per chi lo prende): qui un bersaglio fuori dalla
		# macrocella, che PathfindingService.reachability_for dà sempre per raggiungibile.
		# Taglio/estrazione (2026-10-23): il bersaglio scelto dall'ordine (DrawerOrderTargetService, scelto in
		# zone_blocked_reason qui sotto), così la raggiungibilità la controlla find_takeable_jobs; senza bersaglio, come prima.
		"reach_target": DrawerOrderTargetService.reach_target(order),
		"entry_kind": "work_area" if area != null else "drawer_order", "id": area.id if area != null else order_id,
		"sort": float(order_id) + float(DrawerOrderService.ZONE_JOB_SORT_OFFSET.get(order_type, 4500000.0)),
		"assigned": is_assigned, "hidden": false,
		"blocked_reason": blocked_reason,
		"target": area, "provider": provider, "order": order,
	}
	if timing:
		JobBoardTimingService.add("voce %s: chiusura" % order_type, started)
	return job


# Cosa raccogliere, per la riga di "Raccogli": la risorsa, "Tutto il cibo" / "Tutti i materiali" o "Tutto" (gli stessi
# testi del popup).
static func gather_target_text(order: Dictionary) -> String:
	match int(order.get("criterion_kind", PickUpAction.CriterionKind.ALL)):
		PickUpAction.CriterionKind.NAME:
			return IconRegistry.get_resource_display_name(String(order.get("resource_name", "")))
		PickUpAction.CriterionKind.CATEGORY:
			# "ogni cibo" (2026-10-11, richiesta utente) nella riga, al posto di "Tutto il cibo" del popup.
			if int(order.get("criterion_category", -1)) == SecondaryResourceTypes.Category.FOOD:
				return GameContext.tr_text("drawer_order_gather_all_food")
			var keys: Array = PickupChoiceMenu.CATEGORY_TEXT_KEYS.get(int(order.get("criterion_category", -1)), ["", ""])
			if String(keys[1]) != "":
				return GameContext.tr_text(String(keys[1]))
	return GameContext.tr_text("pickup_choice_all")


# Motivo per cui nessuno può prendere l'ordine di zona ora ("" = prendibile): nessuno in età da lavoro con l'attrezzo;
# nessuna zona valida (zona fissata sparita, senza il lavoro o senza piante / rocce / risorse da raccogliere; con la zona
# automatica nessuna zona adatta).
static func zone_blocked_reason(ctx: GameContext, order_type: String, zone_id: int, area: WorkArea, order: Dictionary = {}) -> String:
	var timing := JobBoardTimingService.is_enabled()
	var started := JobBoardTimingService.now() if timing else 0
	var tool_reason := ToolFetchService.blocked_reason(ctx, DrawerOrderService.tool_categories(order_type), order_type)
	if timing:
		JobBoardTimingService.add("attrezzi (lista)", started)
	if tool_reason != "":
		return tool_reason
	# Raccolta di una risorsa da contenitore (2026-11-13, semi nei vasi): X rossa finché nessun magazzino ha posto nei
	# contenitori montati (la stessa regola di HaulZoneService.work_area_accepts), col motivo.
	# Falcia fuori estate (2026-11-29): la X con le stagioni del fieno, come la raccolta di una risorsa fuori stagione.
	if order_type == DrawerOrderService.TYPE_MOW and ctx.game_data != null and TerrainScatteredResourceService.is_out_of_season(
			ExtractionSourceService.HAY_RESOURCE_NAME, int(SeasonCalculator.get_season_for_day(ctx.game_data.current_day))):
		return out_of_season_reason(ExtractionSourceService.HAY_RESOURCE_NAME)
	# Falcia senza un magazzino che accetti il fieno (solo il pagliaio): la X col motivo; il gestore scorte ne tiene uno solo.
	if order_type == DrawerOrderService.TYPE_MOW and ctx.world != null \
			and not WarehouseSelectionService.any_accepts(ctx.world, ExtractionSourceService.HAY_RESOURCE_NAME):
		return GameContext.tr_text("drawer_mow_no_haystack")
	if order_type == DrawerOrderService.TYPE_GATHER:
		var gather_name := String(order.get("resource_name", ""))
		# Fuori stagione (2026-11-28, richiesta utente): l'ordine a mano resta, con la X e le stagioni in cui la risorsa c'è
		# (prima diceva "Nessuna zona valida"). Il WM fuori stagione non ne crea.
		if gather_name != "" and ctx.game_data != null and TerrainScatteredResourceService.is_out_of_season(
				gather_name, int(SeasonCalculator.get_season_for_day(ctx.game_data.current_day))):
			return out_of_season_reason(gather_name)
		if gather_name != "" and StorageContainerService.is_container_resource(gather_name) 				and not StorageContainerService.village_has_room(gather_name):
			return StorageContainerService.no_room_reason(gather_name)
		# Raccolta per nome senza nessun magazzino che la accetti (2026-11-27): X rossa invece di raccogliere e lasciare il
		# carico in un mucchio a terra (bloccato anche lui, PileJobProvider), stesso motivo dei mucchi.
		if gather_name != "" and int(order.get("criterion_kind", -1)) == PickUpAction.CriterionKind.NAME \
				and not WarehouseSelectionService.any_accepts(ctx.world, gather_name):
			return GameContext.tr_text("task_assignment_pile_no_storage")
	# Taglio/estrazione di un ordine non preso (2026-10-23): valido se l'ordine ha (o trova) il suo bersaglio
	# (DrawerOrderTargetService), invece del giro su tutte le zone.
	if DrawerOrderTargetService.uses_order_target(order_type) and order.has("id") and not bool(order.get("taken", false)):
		return "" if DrawerOrderTargetService.ensure_target(ctx, order) else GameContext.tr_text("drawer_cut_no_valid_zone")
	var areas := DrawerOrderService.zone_areas(ctx.game_data, order_type)
	var reserved := DrawerOrderService.zone_reserved(ctx.individuals, order_type)
	if zone_id >= 0:
		if area == null or not areas.has(area) or not DrawerOrderService.area_has_targets(ctx, order_type, area, null, reserved, order):
			return GameContext.tr_text("drawer_cut_no_valid_zone")
		return ""
	for candidate in areas:
		if DrawerOrderService.area_has_targets(ctx, order_type, candidate, null, reserved, order):
			return ""
	return GameContext.tr_text("drawer_cut_no_valid_zone")


const SEASON_NAME_KEYS: Array[String] = ["season_winter", "season_spring", "season_summer", "season_autumn"]


# "Fuori stagione: c'è in Primavera, Estate" (TerrainScatteredResourceService.seasons_in_season).
static func out_of_season_reason(resource_name: String) -> String:
	var names: PackedStringArray = []
	for season in TerrainScatteredResourceService.seasons_in_season(resource_name):
		if season < SEASON_NAME_KEYS.size():
			names.append(GameContext.tr_text(SEASON_NAME_KEYS[season]))
	return GameContext.tr_text("task_assignment_out_of_season").format({"seasons": ", ".join(names)})


# Zona e bersaglio per `worker` ({"area", "plant"} per il taglio, {"area", "rock"} per l'estrazione, {"area"} per raccolta e
# caccia; {} se nessuno): zona fissata (se ha ancora il lavoro) o automatica (choose_work_area per lui), poi il bersaglio
# come il comando (choose_plant / choose_rock). Solo macrocelle vive.
static func pick_zone_target(ctx: GameContext, worker: HumanIndividual, job: Dictionary) -> Dictionary:
	var order: Dictionary = job["order"]
	var order_type := String(order.get("type", DrawerOrderService.TYPE_CUT))
	var zone_id := int(order.get("zone_id", -1))
	var reserved := DrawerOrderService.zone_reserved(ctx.individuals, order_type)
	var area: WorkArea = null
	if zone_id >= 0:
		area = WorkAreaService.find_by_id(ctx.game_data, zone_id)
		if area == null or not DrawerOrderService.zone_areas(ctx.game_data, order_type).has(area):
			return {}
	elif order_type == DrawerOrderService.TYPE_HUNT:
		area = HuntZoneService.choose_work_area(ctx.game_data, worker, ctx.live_cells)
	elif DrawerOrderService.is_extraction_type(order_type):
		area = QuarryZoneService.choose_work_area(ctx.game_data, ctx.world, worker, reserved, DrawerOrderService.order_source(order))
	elif order_type == DrawerOrderService.TYPE_GATHER:
		area = HaulZoneService.choose_work_area(
			ctx.game_data, ctx.world, worker, int(order.get("criterion_kind", PickUpAction.CriterionKind.ALL)),
			int(order.get("criterion_category", -1)), String(order.get("resource_name", ""))
		)
	else:
		area = CutZoneService.choose_work_area(ctx.game_data, ctx.live_cells, worker, reserved, DrawerOrderService.order_cut_yield(order))
	if area == null:
		return {}
	# Caccia: la zona, in una macrocella viva.
	if order_type == DrawerOrderService.TYPE_HUNT:
		return {"area": area} if ctx.live_cells.has(area.macro_coords) else {}
	if order_type == DrawerOrderService.TYPE_GATHER:
		# Zona con qualcosa per la scelta, raggiungibile da lui, in una macrocella viva.
		if not DrawerOrderService.area_has_targets(ctx, order_type, area, worker, reserved, order):
			return {}
		return {"area": area}
	if DrawerOrderService.is_extraction_type(order_type):
		if not ctx.live_cells.has(area.macro_coords):
			return {}
		var macro_state := ctx.world.get_cell_state_at(area.macro_coords.x, area.macro_coords.y)
		var rock: Variant = QuarryZoneService.choose_rock(area, macro_state, worker, reserved, DrawerOrderService.order_source(order))
		if rock == null:
			return {}
		return {"area": area, "rock": {"macro_coords": area.macro_coords, "position": rock}}
	var plant := CutZoneService.choose_plant(area, ctx.live_cells, worker, reserved, DrawerOrderService.order_cut_yield(order))
	if plant.is_empty():
		return {}
	return {"area": area, "plant": plant}


# Chiave di prova (JobBoardService.find_takeable_jobs: stessa chiave = stessa idoneità per lo stesso pipottino). Ordini di
# zona (2026-10-23, scatti: il coordinatore rifaceva la stessa scelta di zona e bersaglio per ogni ordine uguale): la
# forma dell'ordine, cioè i soli campi letti da zone_rejection — tipo, zona, scelta della raccolta e viaggi, risorsa
# voluta del taglio. Gli altri ordini: la loro chiave, come prima.
static func probe_key(job: Dictionary) -> String:
	var order: Dictionary = job["order"]
	var order_type := String(order.get("type", ""))
	if not DrawerOrderService.is_zone_order_type(order_type):
		return String(job["key"])
	# Taglio/estrazione (2026-10-23): anche il bersaglio scelto dall'ordine, che entra nella task di prova.
	return "zone|%s|%s|%d|%d|%d|%s|%s|%d|%s" % [
		order_type, DrawerOrderService.order_source(order), int(order.get("zone_id", -1)), int(order.get("criterion_kind", PickUpAction.CriterionKind.ALL)),
		int(order.get("criterion_category", -1)), String(order.get("resource_name", "")), DrawerOrderService.order_cut_yield(order),
		maxi(int(order.get("count", 1)), 1), DrawerOrderTargetService.target_signature(order),
	]


# Idoneità: ordine di zona (zone_rejection), "transport" (transport_rejection), "Produci" come gli ordini dei pannelli — la Produce Task di prova sull'edificio scelto passa il
# controllo di età/energia, e ogni attrezzo che l'Attrezzeria di quell'edificio non copre il pipottino ce l'ha o può
# prenderlo in deposito.
static func rejection(ctx: GameContext, worker: HumanIndividual, job: Dictionary) -> String:
	var order: Dictionary = job["order"]
	if DrawerOrderService.is_zone_order_type(String(order.get("type", ""))):
		return zone_rejection(ctx, worker, job)
	if String(order.get("type", "")) == DrawerOrderService.TYPE_TRANSPORT:
		return transport_rejection(ctx, worker, job)
	var building: Building = job["target"]
	if building == null:
		return "nessun edificio libero"
	var quantity := int(job["quantity"])
	var task := TaskBuilderService.build_produce_task(worker, building, String(job["recipe"]), quantity,
		building.deliver_to_warehouse_or(bool(order.get("deliver_to_warehouse", true))))
	if task == null:
		return "definizione mancante"
	var assign_rejection := worker.get_assign_rejection_reason(task, ctx.age_band_of(worker))
	if assign_rejection != HumanIndividual.ASSIGN_OK:
		return assign_rejection
	var tool_rejection := ToolFetchService.rejection(
		ctx, worker, BuildingToolkitService.filter_uncovered(building, ToolGateService.get_required_categories(task)), DrawerOrderService.TYPE_PRODUCE
	)
	return tool_rejection if tool_rejection != "" else HumanIndividual.ASSIGN_OK


# Idoneità per un ordine di zona, come il comando Taglia / Estrai / Raccogli / Caccia: età, attrezzi (addosso, oppure da
# prendere in deposito se nessuno li ha), una zona e un bersaglio per lui, e la task di prova passa il controllo di
# età/energia.
static func zone_rejection(ctx: GameContext, worker: HumanIndividual, job: Dictionary) -> String:
	var order: Dictionary = job["order"]
	var order_type := String(order.get("type", DrawerOrderService.TYPE_CUT))
	var age_band := ctx.age_band_of(worker)
	if age_band == HumanTypes.AgeBand.INFANT or age_band == HumanTypes.AgeBand.CHILD:
		return HumanIndividual.ASSIGN_REJECT_TOO_YOUNG
	var categories := DrawerOrderService.tool_categories(order_type)
	# Tempo degli attrezzi (2026-10-24, assegnatore): "attrezzi (idoneità)", dentro idoneità:<tipo>.
	var timing := JobBoardTimingService.is_enabled()
	var started := JobBoardTimingService.now() if timing else 0
	var tool_rejection := ToolFetchService.rejection(ctx, worker, categories, order_type)
	if timing:
		JobBoardTimingService.add("attrezzi (idoneità)", started)
	if tool_rejection != "":
		return tool_rejection
	# Caccia con l'equipaggiamento già addosso: coltello in cintura, o nello zaino con posto in cintura.
	if order_type == DrawerOrderService.TYPE_HUNT and ToolFetchService.member_missing_categories(worker, categories).is_empty() \
			and HuntZoneService.get_hunt_rejection(worker) != "":
		return "coltello o arma mancanti, o cintura piena"
	# Taglio/estrazione (2026-10-23): il bersaglio scelto dall'ordine (DrawerOrderTargetService), uguale per tutti; la
	# raggiungibilità la controlla find_takeable_jobs con reach_target; raccolta e caccia uguali dal 2026-10-24
	# (assegnatore fase 3).
	var pick := DrawerOrderTargetService.get_pick(ctx, order) if DrawerOrderTargetService.uses_order_target(order_type) \
		else pick_zone_target(ctx, worker, job)
	if pick.is_empty():
		return "nessuna zona valida"
	var area: WorkArea = pick["area"]
	var task: Task = null
	if order_type == DrawerOrderService.TYPE_GATHER:
		var trips := maxi(int(order.get("count", 1)), 1)
		var zone := HaulZoneService.make_work_area_zone(
			area.id, int(order.get("criterion_kind", PickUpAction.CriterionKind.ALL)), int(order.get("criterion_category", -1)),
			String(order.get("resource_name", "")), maxi(trips - 1, 0)
		)
		task = TaskBuilderService.build_haul_zone_task(zone, trips > 1, 0)
	elif order_type == DrawerOrderService.TYPE_HUNT:
		task = TaskBuilderService.build_hunt_zone_task(area.id)
	elif order_type == DrawerOrderService.TYPE_FISH:
		# Pesca (2026-10-31): il punto dell'ordine, con una riva che lui raggiunge (reach_target non la controlla).
		var spot: Dictionary = pick["spot"]
		var fish_macro: Vector2i = spot["macro_coords"]
		var fish_cell: LiveMacroCell = ctx.live_cells.get(fish_macro)
		if fish_cell == null:
			return "nessuna zona valida"
		var bank_reachable := false
		started = JobBoardTimingService.now() if timing else 0
		for bank in FishZoneService.bank_cells(fish_cell, spot["position"]):
			if HaulZoneService.is_cell_reachable(worker, fish_macro, bank):
				bank_reachable = true
				break
		if timing:
			JobBoardTimingService.add("pesca: riva raggiungibile", started)
		if not bank_reachable:
			return "riva non raggiungibile"
		task = TaskBuilderService.build_fish_task(worker, fish_macro, spot["position"])
	elif DrawerOrderService.is_extraction_type(order_type):
		var rock: Dictionary = pick["rock"]
		task = TaskBuilderService.build_quarry_task(worker, rock["macro_coords"], rock["position"], area.id, {}, DrawerOrderService.order_source(order))
	else:
		task = TaskBuilderService.build_cut_task(worker, pick["plant"], area.id)
	if task == null:
		return "definizione mancante"
	if DrawerOrderService.is_extraction_type(order_type) or order_type == DrawerOrderService.TYPE_CUT:
		var carry_rejection := _extraction_carry_rejection(ctx, worker, order_type, order, pick, categories)
		if carry_rejection != "":
			return carry_rejection
	return worker.get_assign_rejection_reason(task, age_band)


# Cava e taglio (2026-11-07, richiesta utente — Mira e Athok estraevano una pietra che non riuscivano a portare: serie
# interrotta e ordine di nuovo in lista dopo ogni estrazione): chi, con gli attrezzi del lavoro in cintura, non porta
# nemmeno un'unità della resa non prende l'ordine. La capacità conta gli attrezzi ancora da prendere (ognuno occupa un
# posto della cintura e ne toglie il bonus); un travois ancora da prendere non conta. "" = idoneo.
static func _extraction_carry_rejection(
	ctx: GameContext, worker: HumanIndividual, order_type: String, order: Dictionary, pick: Dictionary, categories: Array
) -> String:
	var product := ""
	if DrawerOrderService.is_extraction_type(order_type):
		product = ExtractionSourceService.get_resource_name(DrawerOrderService.order_source(order))
	else:
		var plant: Dictionary = pick.get("plant", {})
		var cell: LiveMacroCell = ctx.live_cells.get(plant.get("macro_coords", Vector2i(-1, -1)))
		if not plant.is_empty() and cell != null and cell.macro_state != null:
			product = String(PlantCutService.compute_yield(
				cell.macro_state, plant["object_type"], plant["individual_key"], ctx.game_data.year
			).get("resource_name", ""))
	return ToolFetchService.carry_rejection(worker, categories, product)


# "Produci": mai nessuno (alla presa l'ordine diventa un ordine dell'edificio ed esce dall'elenco). Ordini di zona: chi
# porta la serie dell'ordine (lavoro o consegna, in corso o in coda).
static func workers(ctx: GameContext, job: Dictionary) -> Array[HumanIndividual]:
	var result: Array[HumanIndividual] = []
	var order: Dictionary = job["order"]
	if DrawerOrderService.is_zone_order_type(String(order.get("type", ""))):
		for member in DrawerOrderService.collect_zone_claims(ctx.individuals).get(int(order["id"]), {}).get("members", []):
			result.append(member as HumanIndividual)
	return result
