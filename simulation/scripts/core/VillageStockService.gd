class_name VillageStockService
extends RefCounted

# Scorte del villaggio (2026-10-10, richiesta utente — cassetto "Gestione scorte", sola lettura). Stateless, stesso
# pattern degli altri *Service. Contano, per ogni edificio COMPLETO e non demolito:
#   - le scorte (Building.stored_resources) degli edifici che NON sono postazioni di lavoro: depositi e case;
#   - i prodotti finiti (Building.production_output) delle postazioni di lavoro;
#   - nelle postazioni senza uscita (l'essiccatoio, dal 2026-10-11) i prodotti pronti nel loro magazzino;
#   - nelle postazioni con la scorta di ingredienti (il forno, dal 2026-12-12: IngredientStockService.counted) farine e
#     semola non impegnate dagli ordini: si contano, ma da lì non le preleva nessuno.
# Non contano: ingredienti e combustibile nel magazzino delle postazioni di lavoro (le loro stored_resources), l'Attrezzeria,
# i materiali di cantieri (edifici non completi) e riparazioni (Building.repair_materials, contenitore a parte), quello
# che gli individui hanno addosso e i mucchi a terra.
# Dal 2026-12-12 non conta la merce promessa a mercanti e banda (PromisedGoodsService.reserved).


# Risorse arrivate al massimo (2026-12-07, richiesta utente): nome -> true per ogni risorsa con GameData.stock_max_levels > 0
# e scorta del villaggio >= massimo. I mucchi a terra di queste risorse non si portano in deposito (restano a terra, scadono
# coi loro 200 giorni); tornano prendibili da soli quando la scorta scende. L'eccedenza già in deposito resta alla Fossa
# (WarehouseManagerService._request_waste). Vuoto senza massimi: nessun giro sugli edifici.
static func names_at_max(game_data: GameData, world: World) -> Dictionary:
	var result: Dictionary = {}
	if game_data == null or world == null or game_data.stock_max_levels.is_empty():
		return result
	var stock := get_village_stock(world)
	for resource_name in game_data.stock_max_levels.keys():
		var max_level := int(game_data.stock_max_levels[resource_name])
		if max_level > 0 and int(stock.get(String(resource_name), 0)) >= max_level:
			result[String(resource_name)] = true
	return result


# Totale per risorsa: nome -> quantità (int), solo le risorse presenti.
static func get_village_stock(world: World, keep_promised: bool = false) -> Dictionary:
	var totals: Dictionary = {}
	if world == null:
		return totals
	for building in world.buildings:
		if building.rules == null or building.is_demolished or not building.is_complete:
			continue
		# Deposito riservato agli eventi (2026-10-17, lo spiazzo): non è una scorta, nessuno ci può prelevare.
		if building.rules.storage_event_only:
			continue
		# Macerie e Fosse in svuotamento (2026-10-18): i detriti non sono una scorta.
		if WasteDisposalService.is_debris_source(building):
			continue
		# Postazione-magazzino (2026-12-09, BuildingRules.storage_is_warehouse — Casa delle granaglie): magazzino e prodotti
		# finiti sono scorta, tranne gli ingredienti impegnati dagli ordini in corso (stessa quantità dei prelievi automatici).
		if BuildingStorageService.is_warehouse_workstation(building):
			var names: Array = building.stored_resources.keys()
			for output_name in building.production_output.keys():
				if not names.has(output_name):
					names.append(output_name)
			for resource_name in names:
				_add(totals, String(resource_name), BuildingStorageService.get_warehouse_workstation_free(building, String(resource_name)))
		elif building.rules.is_workstation:
			for output_name in building.production_output.keys():
				_add(totals, String(output_name), int(building.production_output[output_name]))
			# Scorta di ingredienti (2026-12-12, richiesta utente — la farina si conta tutta, anche nel forno).
			if IngredientStockService.has_stock(building):
				for ingredient in IngredientStockService.ingredients(building):
					_add(totals, ingredient, IngredientStockService.counted(building, ingredient))
			# Postazioni senza uscita (2026-10-11, l'essiccatoio): il prodotto resta nel loro magazzino al posto
			# dell'ingrediente; contano le risorse che non sono loro ingredienti né combustibile (lo stesso criterio dei
			# prelievi automatici, BuildingStorageService.get_auto_available_quantity).
			if building.rules.production_output_slots <= 0:
				for resource_name in building.stored_resources.keys():
					if ProductionService.is_workstation_ingredient(building, String(resource_name)):
						continue
					var stored: Dictionary = building.stored_resources[resource_name]
					_add(totals, String(resource_name), int(stored.get("quantity", 0)))
		else:
			for resource_name in building.stored_resources.keys():
				# Combustibile di una casa riscaldabile (2026-10-22): riservato alla casa, non è una scorta.
				if HouseHeatingService.is_fuel_reserved(building, String(resource_name)) \
						or HouseWardrobeService.is_apparel_reserved(building, String(resource_name)) \
						or HouseWardrobeService.is_bowl_reserved(building, String(resource_name)) \
						or FieldSeedStoreService.is_seed_reserved(building, String(resource_name)):
					continue
				var entry: Dictionary = building.stored_resources[resource_name]
				_add(totals, String(resource_name), int(entry.get("quantity", 0)))
	# Merce promessa a mercanti e banda (2026-12-12, PromisedGoodsService): non è più del villaggio, non si conta.
	# keep_promised: il totale lordo (solo PromisedGoodsService, per il tetto ai prelievi).
	if keep_promised:
		return totals
	var promised: Dictionary = PromisedGoodsService.reserved(GameSettings.active_game_data, GameSettings.active_human_individuals)
	for resource_name in promised:
		if not totals.has(resource_name):
			continue
		var left := int(totals[resource_name]) - int(promised[resource_name])
		if left > 0:
			totals[resource_name] = left
		else:
			totals.erase(resource_name)
	return totals


# true se quello che `building` tiene di `resource_name` conta nelle scorte del villaggio (stesse regole di
# get_village_stock, senza le postazioni di lavoro normali: i loro prodotti e ingredienti restano fuori dal blocco della
# merce promessa). Usata da PromisedGoodsService.cap.
static func counts_in_stock(building: Building, resource_name: String) -> bool:
	if building == null or building.rules == null or building.is_demolished or not building.is_complete:
		return false
	if building.rules.storage_event_only or WasteDisposalService.is_debris_source(building):
		return false
	if BuildingStorageService.is_warehouse_workstation(building):
		return true
	if building.rules.is_workstation:
		return false
	return not (HouseHeatingService.is_fuel_reserved(building, resource_name)
		or HouseWardrobeService.is_apparel_reserved(building, resource_name)
		or HouseWardrobeService.is_bowl_reserved(building, resource_name)
		or FieldSeedStoreService.is_seed_reserved(building, resource_name))


# Quantità di `resource_names` nel magazzino delle postazioni di lavoro complete (2026-11-08, richiesta utente — carne e pesce
# crudi sul graticcio): solo da mostrare nel cassetto, fuori da get_village_stock e quindi dalle decisioni del gestore.
static func get_workstation_stock(world: World, resource_names: Array[String]) -> Dictionary:
	var totals: Dictionary = {}
	if world == null:
		return totals
	for building in world.buildings:
		if building.rules == null or building.is_demolished or not building.is_complete or not building.rules.is_workstation:
			continue
		for resource_name in resource_names:
			if building.stored_resources.has(resource_name):
				_add(totals, resource_name, int((building.stored_resources[resource_name] as Dictionary).get("quantity", 0)))
	return totals


# Calorie totali del cibo in `stock` (quantità × SecondaryResourceRules.calories_per_unit, solo categoria FOOD).
static func get_food_calories(stock: Dictionary) -> float:
	var calories := 0.0
	for resource_name in stock.keys():
		var rules := CaloricCalculator.get_caloric_source_rules(String(resource_name))
		if rules != null and rules.category == SecondaryResourceTypes.Category.FOOD:
			calories += float(stock[resource_name]) * rules.calories_per_unit
	return calories


# Riempimento dei depositi (2026-10-10, barra del cassetto "Gestione scorte"): [spazio occupato, spazio totale] dei soli
# edifici di categoria STORAGE completi e non demoliti — non le case né gli edifici di produzione. Spazio occupato =
# BuildingStorageService.get_used_space (quantità × spazio per unità); spazio totale = get_capacity, con gli slot
# effettivi (a metà se il deposito è danneggiato). Il contenuto oltre la capienza di un deposito danneggiato conta tutto.
static func get_storage_fill(world: World) -> Array:
	var used := 0.0
	var capacity := 0.0
	if world == null:
		return [used, capacity]
	for building in world.buildings:
		if building.rules == null or building.is_demolished or not building.is_complete:
			continue
		if building.rules.category != BuildingTypes.Category.STORAGE:
			continue
		used += BuildingStorageService.get_used_space(building)
		capacity += float(BuildingStorageService.get_capacity(building))
	return [used, capacity]


static func _add(totals: Dictionary, resource_name: String, quantity: int) -> void:
	if quantity <= 0:
		return
	totals[resource_name] = int(totals.get(resource_name, 0)) + quantity
