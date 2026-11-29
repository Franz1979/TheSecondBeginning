class_name FoodDaysAuditService
extends RefCounted

# Misura dei giorni di cibo del magazzino (2026-11-30, richiesta utente — "non arriviamo mai alle calorie richieste dal
# WM"): conta tra un inventario e l'altro le calorie che entrano e escono, e all'inventario le stampa accanto ai conti del
# WM (WarehouseManagerService._request_food_days), righe [WM CIBO] (DebugLogging.SHOW_WM_FOOD_LOGS). Solo misura: non
# cambia nessuna decisione. Contatori in memoria, mai salvati: dopo un caricamento ripartono da zero.

# Calorie portate in deposito dagli ordini "Raccogli tutto il cibo" del WM e numero di scarichi (viaggi).
static var delivered_kcal: float = 0.0
static var delivered_trips: int = 0
# Calorie mangiate dallo zaino durante il lavoro (riserva corporea + provviste, BACKPACK_MEAL_AUTONOMY_DAYS).
static var eaten_from_backpack_kcal: float = 0.0
# Calorie uscite dai depositi per il rifornimento: mangiate subito (riserva corporea) e messe nelle sacche (provviste).
static var storage_eaten_kcal: float = 0.0
static var storage_pouch_kcal: float = 0.0
# Momento (giorni di gioco) dell'ultimo inventario misurato; -1 = nessuno ancora.
static var since: float = -1.0


# --- Vita degli ordini "Raccogli tutto il cibo" (righe [WM CIBO #id]) ---

static func is_food_days_order(order: Dictionary) -> bool:
	return String(order.get(StockRequestService.ORDER_KEY, "")) == StockRequestService.FOOD_DAYS_ORDER_KEY


# Un momento della vita di un ordine dei giorni di cibo: nato, preso, viaggio, tornato in coda, tolto.
static func note_order(order: Dictionary, text: String) -> void:
	if not DebugLogging.SHOW_WM_FOOD_LOGS or not is_food_days_order(order):
		return
	var game_data: GameData = GameSettings.active_game_data
	var day := game_data.get_absolute_day() if game_data != null else -1
	DebugLogging.print_wm_food("[WM CIBO #%d] giorno %d: %s (fatti %d su %d)." % [
		int(order.get("id", -1)), day, text, int(order.get("done_seen", 0)) + int(order.get("done_before", 0)),
		int(order.get("count", 1)) + int(order.get("done_before", 0))])


# All'inventario: stato di ogni ordine di cibo aperto (età, chi lo porta, stato in lista).
static func log_open_orders(ctx: GameContext, now: float) -> void:
	if not DebugLogging.SHOW_WM_FOOD_LOGS:
		return
	var claims := DrawerOrderService.collect_zone_claims(ctx.individuals)
	for order in ctx.game_data.drawer_orders:
		if not is_food_days_order(order):
			continue
		var order_id := int(order["id"])
		var claim: Dictionary = claims.get(order_id, {})
		var who: Array[String] = []
		for member in claim.get("members", []):
			who.append(_holder_text(member as HumanIndividual, order_id))
		var key := JobBoardService.drawer_order_key(order_id)
		var state := ""
		if who.is_empty():
			state = ", bloccato" if JobBoardService.get_state(ctx.game_data, key) == JobBoardService.STATE_LOCKED else ", in lista"
			if JobBoardService.get_wait_seconds(ctx.game_data, key) > 0.0:
				state = ", in attesa di assegnazione a mano"
			if order.has(StockRequestService.INVENTORY_PENDING_KEY):
				state = ", nascosto fino a fine inventario"
		var age := now - float(order.get(StockRequestService.CREATED_AT_KEY, now))
		DebugLogging.print_wm_food("[WM CIBO]   ordine #%d: nato %.1f giorni fa, %s, fatti %d su %d%s." % [
			order_id, age, ("preso da " + ", ".join(who)) if not who.is_empty() else ("preso ma nessuno lo porta" if bool(order.get("taken", false)) else "non preso"),
			int(claim.get("done", 0)) + int(order.get("done_before", 0)), int(order.get("count", 1)) + int(order.get("done_before", 0)),
			state])


# Chi porta l'ordine e cosa sta facendo: il compito in corso (e il passo), e se l'ordine è quello o è in coda (posizione).
static func _holder_text(member: HumanIndividual, order_id: int) -> String:
	var current := member.current_task
	var doing := "niente"
	if current != null:
		var action := current.get_current_action()
		doing = "'%s'%s" % [current.get_activity_description(),
			(" passo %d/%d %s" % [current.current_step_index + 1, current.steps.size(), action.get_class() if action.get_script() == null else action.get_script().get_global_name()]) if action != null else ""]
	var where := "in corso"
	if current == null or DrawerOrderService.order_of_task(current) != order_id:
		where = "in coda"
		for index in range(member.task_queue.size()):
			if DrawerOrderService.order_of_task(member.task_queue[index]) == order_id:
				where = "in coda %d/%d" % [index + 1, member.task_queue.size()]
				break
	return "#%d %s (ordine %s; sta facendo %s; stamina %d%%)" % [member.id, member.name, where, doing,
		roundi(100.0 * member.current_stamina / member.max_stamina) if member.max_stamina > 0.0 else 0]


# UnloadAction: `units` di `resource_name` depositati in `building` da una task con `context`. Conta solo il cibo
# scaricato in un deposito dagli ordini dei giorni di cibo.
static func note_unload(context: Dictionary, building: Building, deposited_by_resource: Dictionary, individual: HumanIndividual = null) -> void:
	if not DebugLogging.SHOW_WM_FOOD_LOGS or building == null or not WarehouseManagerService.is_storage_building(building):
		return
	var zone := HaulZoneService.get_zone(context)
	if not zone.has(DrawerOrderService.SERIES_KEY):
		return
	var game_data: GameData = GameSettings.active_game_data
	if game_data == null:
		return
	var order := DrawerOrderService.find(game_data, int(zone[DrawerOrderService.SERIES_KEY]))
	if String(order.get(StockRequestService.ORDER_KEY, "")) != StockRequestService.FOOD_DAYS_ORDER_KEY:
		return
	var kcal := 0.0
	for resource_name in deposited_by_resource.keys():
		var rules := CaloricCalculator.get_caloric_source_rules(String(resource_name))
		if rules != null and rules.category == SecondaryResourceTypes.Category.FOOD:
			kcal += float(deposited_by_resource[resource_name]) * rules.calories_per_unit
	if kcal > 0.0:
		delivered_kcal += kcal
		delivered_trips += 1
		note_order(order, "viaggio consegnato da %s: %d kcal in %s #%d" % [
			("#%d %s" % [individual.id, individual.name]) if individual != null else "?", roundi(kcal),
			building.get_display_name(), building.id])


# RestockPouchAction: calorie caricate (`body_kcal` mangiate subito, `pouch_kcal` nelle provviste) da zaino o deposito.
static func note_restock(from_backpack: bool, building: Building, body_kcal: float, pouch_kcal: float) -> void:
	if not DebugLogging.SHOW_WM_FOOD_LOGS:
		return
	if from_backpack:
		eaten_from_backpack_kcal += body_kcal + pouch_kcal
	elif building != null and WarehouseManagerService.is_storage_building(building):
		storage_eaten_kcal += body_kcal
		storage_pouch_kcal += pouch_kcal


# Riga dell'inventario: i conti del WM e cosa è successo dall'inventario precedente; poi i contatori ripartono.
static func log_inventory(now: float, target: float, stock_kcal: float, arriving_kcal: float, processing_kcal: float,
		missing: float, kcal_per_trip: float, village_need: float) -> void:
	if not DebugLogging.SHOW_WM_FOOD_LOGS:
		return
	DebugLogging.print_wm_food("[WM CIBO] Inventario giorno %.2f: obiettivo %d kcal (consumo %d/giorno) — in deposito %d, creduto in arrivo %d, in lavorazione %d — mancano %d (stima %d kcal a viaggio)." % [
		now, roundi(target), roundi(village_need), roundi(stock_kcal), roundi(arriving_kcal), roundi(processing_kcal),
		roundi(maxf(missing, 0.0)), roundi(kcal_per_trip)])
	if since >= 0.0:
		var average := delivered_kcal / float(delivered_trips) if delivered_trips > 0 else 0.0
		DebugLogging.print_wm_food("[WM CIBO]   dal giorno %.2f: consegnate %d kcal in %d viaggi (%d a viaggio, stima %d); mangiate dallo zaino %d; dai depositi mangiate %d e messe nelle sacche %d." % [
			since, roundi(delivered_kcal), delivered_trips, roundi(average), roundi(kcal_per_trip),
			roundi(eaten_from_backpack_kcal), roundi(storage_eaten_kcal), roundi(storage_pouch_kcal)])
	since = now
	delivered_kcal = 0.0
	delivered_trips = 0
	eaten_from_backpack_kcal = 0.0
	storage_eaten_kcal = 0.0
	storage_pouch_kcal = 0.0


# Riga degli ordini lanciati: viaggi necessari, lanciati, già aperti e se il tetto li ha fermati.
static func log_orders(trips_needed: int, counts: Array[int], open_orders: int, max_orders: int) -> void:
	if not DebugLogging.SHOW_WM_FOOD_LOGS:
		return
	var launched := 0
	for count in counts:
		launched += count
	var capped := open_orders + counts.size() >= max_orders and launched < trips_needed
	DebugLogging.print_wm_food("[WM CIBO]   viaggi necessari %d, lanciati %d in %d ordini nuovi (%d già aperti)%s." % [
		trips_needed, launched, counts.size(), open_orders, ", FERMATI DAL TETTO di %d ordini" % max_orders if capped else ""])
