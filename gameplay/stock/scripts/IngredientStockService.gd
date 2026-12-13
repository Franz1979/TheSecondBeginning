class_name IngredientStockService
extends RefCounted

# Scorta di ingredienti nella postazione (2026-12-11, richiesta utente — il forno): prima semola e farine arrivavano solo
# per l'ordine in corso, a dosi, e il fornaio aspettava ogni volta il trasporto. Una postazione con
# BuildingRules.ingredient_stock tiene gli ingredienti delle sue ricette che stanno nei vasi da semi (semola e farine:
# always_in_container) anche oltre l'ordine, nei vasi da semi della sua Attrezzeria (arrivano con «Rifornisci le
# Attrezzerie»):
# - Livello per ingrediente, in once (2026-12-11, richiesta utente: si sceglie la quantità, non i vasi): quello scelto
#   nel pannello (Building.ingredient_stock_levels, a passi di un vaso), altrimenti la parte uguale ("D"): i vasi divisi
#   in parti uguali tra gli ingredienti delle ricette sbloccate (ProductionService.is_recipe_known), a vasi interi (un
#   vaso, una risorsa). Tutto si conta sui vasi presenti (richiesta utente: senza vasi nessun livello): un livello scelto
#   più alto resta salvato ma vale solo fin dove arrivano i vasi.
# - La postazione accetta l'ingrediente fino al livello (room), più la quota dell'ordine.
# - A ogni Inventario (WarehouseManagerService._request_ingredient_stock): un ingrediente sotto la metà del livello (con
#   quanto già in viaggio e gli ordini aperti) fa nascere un ordine "transport" magazzino → postazione fino al livello,
#   mai preso da un'altra postazione con la scorta. Dal 2026-12-12 (richiesta utente) senza guardare il livello minimo
#   del magazzino: spostare l'ingrediente nella postazione non cambia la scorta del villaggio (vedi sotto).
# Gli ordini Produci usano prima quello che c'è (ProductionService.get_missing_inputs_for conta lo stoccato), quindi con
# la scorta piena il fornaio va al forno e cuoce; il resto arriva come prima, solo se manca.
# Scorta del villaggio (2026-12-12, richiesta utente — la farina si conta tutta): la parte non impegnata dagli ordini
# (counted) conta nelle scorte (VillageStockService), ma da lì non la preleva nessuno (ingrediente della postazione).
# Livelli come minimo (2026-12-12, richiesta utente): la somma dei livelli delle postazioni (production_levels) fa da
# minimo di produzione dell'ingrediente (WarehouseManagerService._request_produce: il più alto col minimo del WM), così la
# scorta del forno fa macinare anche senza un minimo impostato. Senza stato.

const CONTAINER := "seed_jar"
const TARGET_KEY := "ingredient_stock_target_id"
const REFILL_BELOW := 0.5


static func has_stock(building: Building) -> bool:
	return building != null and building.rules != null and building.rules.ingredient_stock


# Postazione servita dalla regola: finita, in piedi, in servizio.
static func is_served(building: Building) -> bool:
	return has_stock(building) and building.is_complete and not building.is_demolished and not building.is_out_of_service()


# Ingredienti a scorta: input delle ricette sbloccate del tipo che stanno nei vasi da semi, in ordine di nome.
static func ingredients(building: Building) -> Array[String]:
	var names: Array[String] = []
	if not has_stock(building):
		return names
	var folk := GameSettings.active_human_folk
	for recipe_name in CaloricCalculator.list_secondary_resource_names():
		var recipe_rules := CaloricCalculator.get_caloric_source_rules(recipe_name)
		if recipe_rules == null or not recipe_rules.recipe_workstation_types.has(building.building_type_name):
			continue
		if not ProductionService.is_recipe_known(recipe_name, folk):
			continue
		for input_name in recipe_rules.recipe_inputs.keys():
			var name := String(input_name)
			if StorageContainerService.container_of(name) == CONTAINER and not names.has(name):
				names.append(name)
	names.sort()
	return names


# Capienza di un vaso (passo del livello nel pannello).
static func step() -> int:
	return StorageContainerService.unit_capacity(CONTAINER)


# Once con l'Attrezzeria piena (tetto dei livelli nel pannello).
static func max_capacity(building: Building) -> int:
	return BuildingToolkitService.units_for_rules(building.rules, CONTAINER) * step() if has_stock(building) else 0


# Once dei vasi montati adesso.
static func mounted_capacity(building: Building) -> int:
	return BuildingToolkitService.get_quantity(building, CONTAINER) * step() if has_stock(building) else 0


# Livelli per ingrediente su `capacity` once: gli scelti a mano (arrotondati al vaso, entro quello che resta, in ordine
# di nome), poi gli altri in parti uguali a vasi interi, il vaso in più ai primi. {nome: once}.
static func split(building: Building, capacity: int) -> Dictionary:
	var result: Dictionary = {}
	var unit := maxi(step(), 1)
	var names := ingredients(building)
	var left_jars := maxi(capacity, 0) / unit
	var auto_names: Array[String] = []
	for name in names:
		if building.ingredient_stock_levels.has(name):
			var jars := mini(ceili(float(building.ingredient_stock_levels[name]) / float(unit)), left_jars)
			result[name] = jars * unit
			left_jars -= jars
		else:
			auto_names.append(name)
	for i in range(auto_names.size()):
		var share := left_jars / auto_names.size() + (1 if i < left_jars % auto_names.size() else 0)
		result[auto_names[i]] = share * unit
	return result


# Livello dell'ingrediente nel pannello: sui vasi presenti (2026-12-11, richiesta utente: senza vasi nessun livello).
static func planned_level(building: Building, ingredient: String) -> int:
	return target_level(building, ingredient)


# Livello più alto che l'ingrediente può avere: i vasi presenti meno quelli degli altri scelti a mano (chi è in "D" cede
# il suo posto). Senza vasi, 0.
static func max_level_for(building: Building, ingredient: String) -> int:
	var taken := 0
	for name in ingredients(building):
		if name != ingredient and building.ingredient_stock_levels.has(name):
			taken += int(split(building, mounted_capacity(building)).get(name, 0))
	return maxi(mounted_capacity(building) - taken, 0)


# Sceglie a mano il livello di un ingrediente (arrotondato al vaso); gli altri in "D" si ridividono il resto.
static func set_level(building: Building, ingredient: String, level: int) -> void:
	if building != null and ingredient != "":
		var unit := maxi(step(), 1)
		building.ingredient_stock_levels[ingredient] = clampi(roundi(float(level) / float(unit)) * unit, 0, max_level_for(building, ingredient))


# Torna alla parte uguale per l'ingrediente.
static func reset_level(building: Building, ingredient: String) -> void:
	if building != null:
		building.ingredient_stock_levels.erase(ingredient)


static func is_manual(building: Building, ingredient: String) -> bool:
	return building != null and building.ingredient_stock_levels.has(ingredient)


# Livello dell'ingrediente adesso, sui vasi montati.
static func target_level(building: Building, ingredient: String) -> int:
	if not has_stock(building):
		return 0
	return int(split(building, mounted_capacity(building)).get(ingredient, 0))


static func stored(building: Building, ingredient: String) -> int:
	return int((building.stored_resources.get(ingredient, {}) as Dictionary).get("quantity", 0))


# Posto per la scorta dell'ingrediente (fino al livello); 0 per ciò che non è a scorta. La quota dell'ordine in corso
# resta a parte (BuildingStorageService).
static func room(building: Building, resource_name: String) -> int:
	if not has_stock(building) or not ingredients(building).has(resource_name):
		return 0
	return maxi(target_level(building, resource_name) - stored(building, resource_name), 0)


# Quanto dell'ingrediente nella postazione conta nella scorta del villaggio: la parte non impegnata dagli ordini.
static func counted(building: Building, ingredient: String) -> int:
	return ProductionService.get_free_input(building, ingredient) if has_stock(building) else 0


# Ingredienti contati nelle postazioni con la scorta ({nome: quantità}): stanno nella scorta del villaggio ma non si
# prelevano, quindi non si possono portare altrove.
static func counted_in_stations(world: World) -> Dictionary:
	var result: Dictionary = {}
	if world == null:
		return result
	for building in world.buildings:
		if not has_stock(building) or building.is_demolished or not building.is_complete:
			continue
		for ingredient in ingredients(building):
			result[ingredient] = int(result.get(ingredient, 0)) + counted(building, ingredient)
	return result


# Livelli delle postazioni servite, sommati per ingrediente ({nome: once}): minimo di produzione dell'ingrediente.
static func production_levels(world: World) -> Dictionary:
	var result: Dictionary = {}
	if world == null:
		return result
	for building in world.buildings:
		if not is_served(building):
			continue
		for ingredient in ingredients(building):
			var level := target_level(building, ingredient)
			if level > 0:
				result[ingredient] = int(result.get(ingredient, 0)) + level
	return result


static func stock_ids(world: World) -> Array[int]:
	var ids: Array[int] = []
	if world == null:
		return ids
	for building in world.buildings:
		if has_stock(building):
			ids.append(building.id)
	return ids


# Ingredienti in viaggio verso le postazioni: {id: {nome: quantità}} dai trasporti della regola (il residuo più alto per
# individuo e ingrediente: i viaggi ripetuti portano lo stesso residuo).
static func traveling(individuals: Array) -> Dictionary:
	var result: Dictionary = {}
	for member in individuals:
		var individual := member as HumanIndividual
		if individual == null:
			continue
		var best: Dictionary = {}
		for task in JobWorkScanService.open_tasks(individual):
			if not task.context.has(TARGET_KEY):
				continue
			var key := "%d|%s" % [int(task.context[TARGET_KEY]), String(task.context.get("transport_resource_name", ""))]
			best[key] = maxi(int(best.get(key, 0)), int(task.context.get("transport_requested_remaining", 0)))
		for key in best.keys():
			var parts := String(key).split("|")
			var target_id := int(parts[0])
			if not result.has(target_id):
				result[target_id] = {}
			result[target_id][parts[1]] = int(result[target_id].get(parts[1], 0)) + int(best[key])
	return result


# Ordini da togliere (id) e da creare ({TARGET_KEY, "resource", "quantity", "building"}). `open_orders`: ordini del
# cassetto della regola non presi; `in_transit`: traveling(); `stock`: scorta del villaggio. Si porta quello che sta nei
# magazzini (la scorta meno quanto è già nelle postazioni), senza tenere da parte il livello minimo.
static func plan_orders(world: World, open_orders: Array, in_transit: Dictionary, stock: Dictionary) -> Dictionary:
	var result := {"remove": [], "create": []}
	if world == null:
		for order in open_orders:
			(result["remove"] as Array).append(int(order["id"]))
		return result
	var in_stations := counted_in_stations(world)
	var promised: Dictionary = {}
	for order in open_orders:
		var resource := String(order.get("resource", ""))
		promised[resource] = int(promised.get(resource, 0)) + int(order.get("quantity", 0))
	var kept: Dictionary = {}
	for building in world.buildings:
		if not is_served(building):
			continue
		var traveling_here: Dictionary = in_transit.get(building.id, {})
		for ingredient in ingredients(building):
			var target := target_level(building, ingredient)
			var have := stored(building, ingredient) + int(traveling_here.get(ingredient, 0))
			var open_delivery: Array = open_orders.filter(func(order: Dictionary) -> bool:
				return int(order.get(TARGET_KEY, -1)) == building.id and String(order.get("resource", "")) == ingredient)
			for order in open_delivery:
				have += int(order.get("quantity", 0))
				kept[int(order["id"])] = true
			if target <= 0 or not open_delivery.is_empty() or float(have) >= float(target) * REFILL_BELOW:
				continue
			var available := int(stock.get(ingredient, 0)) - int(in_stations.get(ingredient, 0)) - int(promised.get(ingredient, 0))
			var units := mini(target - have, available)
			if units > 0:
				(result["create"] as Array).append({TARGET_KEY: building.id, "resource": ingredient, "quantity": units, "building": building})
				promised[ingredient] = int(promised.get(ingredient, 0)) + units
	for order in open_orders:
		if not kept.has(int(order["id"])):
			(result["remove"] as Array).append(int(order["id"]))
	return result


# Magazzino da cui portare `ingredient` alla postazione: il più vicino a `worker` che lo ha, mai una postazione con la scorta.
static func pick_source(world: World, ingredient: String, worker: HumanIndividual) -> Building:
	if world == null:
		return null
	var origin := worker.position if worker != null else Vector2.ZERO
	var origin_macro := worker.home_macro_coords if worker != null else Vector2i.ZERO
	var reachability := PathfindingService.reachability_for(worker) if worker != null else Callable()
	return WarehouseSelectionService.find_source_for_retrieval(world, origin, origin_macro, ingredient, stock_ids(world), 1, -1, reachability)
