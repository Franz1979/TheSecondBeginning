class_name WaterShelterStockService
extends RefCounted

# Regola del gestore scorte "Acqua per tettoia" (dal 2026-12-09 "Livelli d'acqua negli edifici", vedi sotto) (2026-11-07, richiesta utente — Vasellame, giare: passo 3, regola generale).
# Un solo valore per tutte le Tettoie dell'acqua (dal 2026-12-09 il livello del tipo, GameData.stock_water_by_type, 0 = spenta), al massimo la capienza
# d'acqua di una tettoia. A ogni inventario, per ogni tettoia completa e in servizio: appena l'acqua (con i viaggi già
# decisi) scende sotto il valore, un ordine "transport" del cassetto con WATER_TARGET_KEY e "quantity" = giare da riempire
# (WaterJarService.trips_to_reach). Un ordine aperto per tettoia: aggiornato, o tolto se non serve più. Chi lo prende fa il
# riempimento come il comando diretto (serve un travois). Senza stato.
# Valore della singola tettoia (2026-11-07): Building.water_target_override, dal pannello della tettoia (target_for).
# Giare scarse (2026-11-07, richiesta utente): i viaggi oltre le giare vuote della tettoia vogliono una giara dal magazzino;
# quelle in magazzino vanno prima alla tettoia più a secco rispetto al suo livello (acqua / livello più basso). Una tettoia
# che resta senza viaggi possibili non ha ordine; le giare che mancano in tutto vanno nell'avviso ("missing": riga rossa
# del WM e campanella, StockRuntimeState.water_jars_missing). La produzione automatica delle giare NON si fa (decisione
# utente 2026-11-07).

# Giare degli edifici (2026-11-16, richiesta utente — acqua come risorsa, passo 3c): stessa regola per gli edifici con le
# giare nell'Attrezzeria (WaterJarService.has_water_jars: il forno), allora senza livello da impostare: quando agli ordini in
# produzione manca acqua (ProductionService.get_missing_inputs), un ordine di riempimento per i viaggi che la coprono
# (giare sempre piene), solo con le giare vuote dell'edificio (mai dal magazzino). Vale solo col WM acceso: senza, il forno
# si riempie col clic destro.

# Livelli d'acqua negli edifici (2026-12-09, richiesta utente — il forno restava a secco: l'ordine della pita aspettava
# l'acqua in coda e il riempimento aspettava l'ordine sul forno). La regola "Acqua per tettoia" diventa un livello per
# tipo di edificio con le giare (GameData.stock_water_by_type; get_rule_rows, popup "Modifica…" del WM): la tettoia e ogni
# tipo con le giare nell'Attrezzeria, trovati da soli (type_has_water_jars). Ogni edificio può avere il suo valore
# (Building.water_target_override, pannello dell'edificio). Negli edifici con le giare l'acqua voluta è la più alta tra il
# livello e quella che serve agli ordini in produzione (jars_target); le giare restano solo le loro.

# Nell'ordine del cassetto: id della tettoia (o dell'edificio con le giare) da riempire.
const WATER_TARGET_KEY := "water_shelter_target_id"
# Livello di partenza degli edifici con le giare nell'Attrezzeria (una giara piena): la tettoia parte da 0 (spenta).
const DEFAULT_JARS_BUILDING_LEVEL := 400


# true se il tipo `type_name` tiene acqua nelle giare: la tettoia, o un'Attrezzeria con la giara tra gli attrezzi.
static func type_has_water_jars(type_name: String) -> bool:
	if type_name == WaterJarService.SHELTER_TYPE:
		return true
	var rules := BuildingCalculator.get_building_rules(type_name)
	return rules != null and BuildingToolkitService.type_has_toolkit(type_name) and rules.toolkit_extra_tools.has(WaterJarService.JAR)


# Acqua massima di un edificio di tipo `type_name`: tutti i posti (tettoia) o tutte le giare dell'Attrezzeria, piene.
static func max_level_for_type(type_name: String) -> int:
	var rules := BuildingCalculator.get_building_rules(type_name)
	if rules == null:
		return 0
	if type_name == WaterJarService.SHELTER_TYPE:
		return rules.storage_slot_count * WaterJarService.jar_water_capacity()
	return BuildingToolkitService.units_per_type_for(type_name, WaterJarService.JAR) * WaterJarService.jar_water_capacity()


static func default_level_for(type_name: String) -> int:
	return 0 if type_name == WaterJarService.SHELTER_TYPE else DEFAULT_JARS_BUILDING_LEVEL


# Livello generale del tipo: quello cambiato nel WM, altrimenti il default; al massimo la capienza del tipo.
static func level_for_type(type_name: String, game_data: GameData) -> int:
	var level := default_level_for(type_name)
	if game_data != null and game_data.stock_water_by_type.has(type_name):
		level = int(game_data.stock_water_by_type[type_name])
	return clampi(level, 0, max_level_for_type(type_name))


# Righe del popup della regola: un tipo con le giare per riga, sbloccato (idea richiesta completata). Prima la tettoia.
static func get_rule_rows(game_data: GameData, completed_ideas: Array) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for type_name in BuildingCalculator.list_building_type_names():
		if not type_has_water_jars(type_name):
			continue
		var rules := BuildingCalculator.get_building_rules(type_name)
		if rules.required_idea_id != "" and not completed_ideas.has(rules.required_idea_id):
			continue
		var row := {"type": type_name, "name": rules.building_name, "level": level_for_type(type_name, game_data),
			"max": max_level_for_type(type_name)}
		if type_name == WaterJarService.SHELTER_TYPE:
			rows.push_front(row)
		else:
			rows.append(row)
	return rows


# Tettoia che la regola serve: completa, non demolita, in servizio.
static func is_served(building: Building) -> bool:
	return WaterJarService.is_shelter(building) and building.is_complete and not building.is_demolished and not building.is_out_of_service()


# Edificio con le giare (passo 3c) che la regola serve: completo, non demolito, in servizio.
static func is_served_jars(building: Building) -> bool:
	return WaterJarService.has_water_jars(building) and building.is_complete and not building.is_demolished \
		and not building.is_out_of_service()


# Acqua voluta in un edificio con le giare: la più alta tra il suo livello (target_for) e quella che ha più quella che
# manca ai suoi ordini in produzione; 0 = niente.
static func jars_target(building: Building, game_data: GameData) -> int:
	var missing := int(ProductionService.get_missing_inputs(building).get(WaterJarService.WATER, 0))
	var for_orders := WaterJarService.shelter_water(building) + missing if missing > 0 else 0
	return maxi(target_for(building, game_data), for_orders)


# Acqua voluta in `shelter` (tettoia o edificio con le giare): il valore suo (Building.water_target_override; 0 = escluso),
# altrimenti il livello del suo tipo; al massimo quanta ne può tenere.
static func target_for(shelter: Building, game_data: GameData) -> int:
	var level := shelter.water_target_override
	if level < 0:
		level = level_for_type(shelter.building_type_name, game_data)
	return clampi(level, 0, capacity_of(shelter))


# Acqua che `building` può tenere: posti della tettoia, o giare presenti nell'Attrezzeria, tutte piene.
static func capacity_of(building: Building) -> int:
	if WaterJarService.is_shelter(building):
		return WaterJarService.shelter_capacity(building) * WaterJarService.jar_water_capacity()
	return WaterJarService.water_room(building)


# true se il WM è sbloccato (idea della gestione scorte): solo allora il pannello della tettoia mostra "Livello voluto".
static func is_rule_available() -> bool:
	var folk: Folk = GameSettings.active_human_folk
	return folk != null and folk.completed_ideas.has(WarehousePanel.REQUIRED_IDEA_ID)


# Ordini da togliere (id), da aggiornare ({"order", "quantity"}) e da creare ({WATER_TARGET_KEY, "quantity"}), più
# "missing" (giare che mancano nei magazzini). `open_orders`: gli ordini del cassetto con WATER_TARGET_KEY (si tolgono alla
# presa: sono tutti non presi); `storage_jars`: giare nei magazzini (scorta del villaggio, le tettoie non contano).
static func plan_orders(world: World, game_data: GameData, open_orders: Array, storage_jars: int) -> Dictionary:
	var result := {"remove": [], "update": [], "create": [], "missing": 0}
	var open_by_target: Dictionary = {}
	for order in open_orders:
		var target_id := int(order.get(WATER_TARGET_KEY, -1))
		if open_by_target.has(target_id):
			(result["remove"] as Array).append(int(order["id"]))
		else:
			open_by_target[target_id] = order
	var served: Dictionary = {}
	var needs: Array[Dictionary] = []
	var available := storage_jars
	if world != null:
		for building in world.buildings:
			# Giare degli edifici (passo 3c): viaggi solo con le loro giare vuote.
			if is_served_jars(building):
				var jars_level := jars_target(building, game_data)
				var jars_trips := WaterJarService.trips_to_reach(building, jars_level) if jars_level > 0 else 0
				if jars_trips > 0:
					needs.append({
						"building": building, "trips": jars_trips, "own": jars_trips,
						"ratio": float(WaterJarService.shelter_water(building)) / float(jars_level),
					})
				continue
			if not is_served(building):
				continue
			# Giare già attese da un magazzino da viaggi decisi (anche a mano): non sono più disponibili per altri.
			available -= WaterJarService.pending_storage_trips(building)
			var target := target_for(building, game_data)
			if target <= 0:
				continue
			var trips := WaterJarService.trips_to_reach(building, target)
			if trips <= 0:
				continue
			needs.append({
				"building": building, "trips": trips, "own": WaterJarService.free_empty_jars(building),
				"ratio": float(WaterJarService.shelter_water(building)) / float(target),
			})
	# Prima la più a secco rispetto al suo livello; a parità, l'id più basso (ordine stabile).
	needs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if not is_equal_approx(float(a["ratio"]), float(b["ratio"])):
			return float(a["ratio"]) < float(b["ratio"])
		return (a["building"] as Building).id < (b["building"] as Building).id
	)
	available = maxi(available, 0)
	for need in needs:
		var building: Building = need["building"]
		var from_storage := maxi(int(need["trips"]) - int(need["own"]), 0)
		var given := mini(from_storage, available)
		available -= given
		result["missing"] = int(result["missing"]) + from_storage - given
		var trips := mini(int(need["trips"]), int(need["own"]) + given)
		if trips <= 0:
			continue
		served[building.id] = true
		if open_by_target.has(building.id):
			var order: Dictionary = open_by_target[building.id]
			if int(order.get("quantity", 0)) != trips:
				(result["update"] as Array).append({"order": order, "quantity": trips})
		else:
			(result["create"] as Array).append({WATER_TARGET_KEY: building.id, "quantity": trips})
	for target_id in open_by_target.keys():
		if not served.has(int(target_id)):
			(result["remove"] as Array).append(int(open_by_target[target_id]["id"]))
	return result

