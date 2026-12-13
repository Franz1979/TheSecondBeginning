class_name ShippingCrateService
extends RefCounted

# Casse di spedizione (2026-12-13, richiesta utente — "togliere dai magazzini la merce promessa, in una specie di
# magazzino per spedizione, e nessuno la vede più disponibile"). Prende il posto della prenotazione per conteggio
# (PromisedGoodsService, 2026-12-12), che obbligava ogni lettura del magazzino a ricordarsi di togliere il promesso.
#
# Regole:
#   - finché una carovana (mercanti o banda) aspetta la consegna (MerchantVisitService.is_delivering), la merce promessa
#     ancora da portare esce dagli edifici dove conta nelle scorte (VillageStockService.building_stock: magazzini, case, prodotti delle postazioni),
#     dai più vicini al punto d'incontro, ed entra nella cassa della carovana in quell'edificio (Building.shipping_crates);
#   - nelle casse sta esattamente "promesso − consegnato − quello che i portatori hanno addosso": se manca merce la cassa
#     si completa appena arriva in magazzino (anche quella che marcisce, o che un portatore affamato ha mangiato dal suo
#     carico); se ce n'è troppa (un portatore ha già preso di più) l'avanzo torna in magazzino, dai più lontani;
#   - solo i portatori di quella carovana prelevano dalla cassa (RetrieveAction.mixed_load, take_to_backpack);
#   - a fine accordo (consegna finita, banda che attacca o se ne va, mercanti che partono) le casse tornano in magazzino e
#     le consegne ancora aperte di quella carovana si chiudono (chi ha merce addosso la riporta in magazzino);
#   - edificio crollato o bruciato del tutto: la cassa si perde col resto; fuori servizio (da demolire): torna in
#     magazzino, che segue la demolizione. In entrambi i casi la cassa si riforma dagli altri magazzini.
#   - animali esclusi (restano negli edifici, MerchantVisitService.animal_source_building).
# Stateless; sync una volta al secondo da GameSimulation.tick_second.

const KEY_QUANTITY := "quantity"
const KEY_DECAY := "decay_fraction"
const KEY_INSTANCES := "instances"


# --- Letture ---

static func party_key(party_id: int) -> String:
	return str(party_id)


# Quanto c'è di `resource_name` nella cassa di `party_id` in `building`.
static func quantity_in(building: Building, party_id: int, resource_name: String) -> int:
	if building == null or building.shipping_crates.is_empty():
		return 0
	var crate: Dictionary = building.shipping_crates.get(party_key(party_id), {})
	return int((crate.get(resource_name, {}) as Dictionary).get(KEY_QUANTITY, 0))


# Tutte le casse di `building` insieme: nome -> quantità (spazio e slot del magazzino).
static func building_totals(building: Building) -> Dictionary:
	var totals: Dictionary = {}
	if building == null or building.shipping_crates.is_empty():
		return totals
	for key in building.shipping_crates:
		var crate: Dictionary = building.shipping_crates[key]
		for resource_name in crate:
			totals[resource_name] = int(totals.get(resource_name, 0)) + int((crate[resource_name] as Dictionary).get(KEY_QUANTITY, 0))
	return totals


# Le casse di `party_id` in tutto il mondo: nome -> quantità.
static func party_totals(world: World, party_id: int) -> Dictionary:
	var totals: Dictionary = {}
	if world == null:
		return totals
	var key := party_key(party_id)
	for building in world.buildings:
		if building.shipping_crates.is_empty() or not building.shipping_crates.has(key):
			continue
		var crate: Dictionary = building.shipping_crates[key]
		for resource_name in crate:
			totals[resource_name] = int(totals.get(resource_name, 0)) + int((crate[resource_name] as Dictionary).get(KEY_QUANTITY, 0))
	return totals


# --- Giro al secondo ---

static func sync(world: World, game_data: GameData, individuals: Array) -> void:
	if world == null or game_data == null:
		return
	var delivering: Dictionary = {}
	for party in game_data.visitor_parties:
		if MerchantVisitService.is_delivering(party):
			delivering[party.id] = party
	_release_ended(world, delivering)
	_close_ended_deliveries(world, individuals, delivering)
	for party_id in delivering:
		_balance(world, delivering[party_id], individuals)


# Casse di carovane che non aspettano più la consegna, o in edifici persi o fuori servizio.
static func _release_ended(world: World, delivering: Dictionary) -> void:
	for building in world.buildings:
		if building.shipping_crates.is_empty():
			continue
		for key in building.shipping_crates.keys():
			if building.is_demolished or building.is_rubble():
				_log("cassa di #%s in %s #%d persa con l'edificio: %s." % [key, building.building_type_name, building.id,
					str(_crate_summary(building.shipping_crates[key]))])
				building.shipping_crates.erase(key)
				continue
			if delivering.has(int(key)) and not building.is_out_of_service():
				continue
			_log("cassa di #%s in %s #%d torna in magazzino: %s." % [key, building.building_type_name, building.id,
				str(_crate_summary(building.shipping_crates[key]))])
			var crate: Dictionary = building.shipping_crates[key]
			for resource_name in crate.keys():
				_return_part(building, key, String(resource_name), int((crate[resource_name] as Dictionary).get(KEY_QUANTITY, 0)))
			building.shipping_crates.erase(key)


# Consegne aperte (in corso o in coda) di carovane che non aspettano più: si chiudono; chi ha merce addosso la riporta in
# magazzino (CargoReturnService, stessa regola delle altre chiusure).
static func _close_ended_deliveries(world: World, individuals: Array, delivering: Dictionary) -> void:
	for member in individuals:
		var human := member as HumanIndividual
		if human == null:
			continue
		if _is_ended_delivery(human.current_task, delivering):
			_log("#%d %s: consegna chiusa, l'accordo è finito." % [human.id, human.name])
			if CargoReturnService.release_cargo(human, human.current_task, world) != CargoReturnService.Outcome.RETURNING:
				human.stop(false)
		for queued_task in human.task_queue.duplicate():
			if not _is_ended_delivery(queued_task, delivering):
				continue
			_log("#%d %s: consegna in coda chiusa, l'accordo è finito." % [human.id, human.name])
			if CargoReturnService.release_cargo(human, queued_task, world) != CargoReturnService.Outcome.RETURNING:
				human.task_queue.erase(queued_task)


static func _is_ended_delivery(task: Task, delivering: Dictionary) -> bool:
	return task != null and not task.is_finished() and MerchantTradeJobProvider.DELIVER_TASK_NAMES.has(task.task_name) \
		and not delivering.has(int(task.context.get(MerchantVisitService.CONTEXT_PARTY_ID, -1)))


# Porta le casse di `party` a "promesso − consegnato − addosso ai portatori".
static func _balance(world: World, party: VisitorParty, individuals: Array) -> void:
	var target := MerchantVisitService.remaining_to_deliver(party)
	for resource_name in target.keys():
		if MerchantVisitService.is_animal_key(String(resource_name)):
			target.erase(resource_name)
	var carried := carried_by_carriers(individuals, party.id)
	var have := party_totals(world, party.id)
	var names: Array = target.keys()
	for resource_name in have:
		if not target.has(resource_name):
			names.append(resource_name)
	for resource_name in names:
		var wanted := maxi(int(target.get(resource_name, 0)) - int(carried.get(resource_name, 0)), 0)
		var current := int(have.get(resource_name, 0))
		if current < wanted:
			_fill(world, party, String(resource_name), wanted - current)
		elif current > wanted:
			_trim(world, party, String(resource_name), current - wanted)


# nome -> quantità addosso a chi ha una consegna (in corso o in coda) per `party_id`.
static func carried_by_carriers(individuals: Array, party_id: int) -> Dictionary:
	var result: Dictionary = {}
	for member in individuals:
		var human := member as HumanIndividual
		if human == null or human.carried_resources.is_empty() or not _has_delivery_for(human, party_id):
			continue
		for resource_name in human.carried_resources:
			result[resource_name] = int(result.get(resource_name, 0)) + human.get_carried_quantity(String(resource_name))
	return result


static func _has_delivery_for(human: HumanIndividual, party_id: int) -> bool:
	if _is_delivery_for(human.current_task, party_id):
		return true
	for queued_task in human.task_queue:
		if _is_delivery_for(queued_task, party_id):
			return true
	return false


static func _is_delivery_for(task: Task, party_id: int) -> bool:
	return task != null and not task.is_finished() and MerchantTradeJobProvider.DELIVER_TASK_NAMES.has(task.task_name) \
		and int(task.context.get(MerchantVisitService.CONTEXT_PARTY_ID, -1)) == party_id


# Dal magazzino alla cassa: `amount` di `resource_name`, dagli edifici più vicini al punto d'incontro.
static func _fill(world: World, party: VisitorParty, resource_name: String, amount: int) -> void:
	var sources: Array = []
	var takeable: Dictionary = {}
	for building in world.buildings:
		if building.is_out_of_service():
			continue
		var counted := int(VillageStockService.building_stock(building).get(resource_name, 0))
		var quantity := mini(counted, BuildingStorageService.get_available_quantity(building, resource_name))
		if quantity <= 0:
			continue
		takeable[building] = quantity
		sources.append(building)
	if sources.is_empty():
		return
	# Prima le scorte più fresche (2026-12-13, richiesta utente — 311 bacche già vecchie marcite nello zaino di chi le
	# portava), a parità la più vicina al punto d'incontro.
	var origin := _party_position(party)
	var freshness: Dictionary = {}
	for building in sources:
		freshness[building] = _stored_decay(building, resource_name)
	sources.sort_custom(func(a: Building, b: Building) -> bool:
		if not is_equal_approx(float(freshness[a]), float(freshness[b])):
			return float(freshness[a]) < float(freshness[b])
		return _building_position(a).distance_squared_to(origin) < _building_position(b).distance_squared_to(origin))
	var key := party_key(party.id)
	for building in sources:
		if amount <= 0:
			break
		var moved := _take_from_storage(building, key, resource_name, mini(amount, int(takeable[building])))
		if moved > 0:
			_log("#%d: %d %s nella cassa in %s #%d (marcimento %.2f)." % [party.id, moved, resource_name, building.building_type_name,
				building.id, float(freshness[building])])
		amount -= moved


# Dalla cassa al magazzino: `amount` di `resource_name`, dagli edifici più lontani dal punto d'incontro.
static func _trim(world: World, party: VisitorParty, resource_name: String, amount: int) -> void:
	var key := party_key(party.id)
	var holders: Array = []
	for building in world.buildings:
		if quantity_in(building, party.id, resource_name) > 0:
			holders.append(building)
	var origin := _party_position(party)
	holders.sort_custom(func(a: Building, b: Building) -> bool:
		return _building_position(a).distance_squared_to(origin) > _building_position(b).distance_squared_to(origin))
	for building in holders:
		if amount <= 0:
			break
		var part := mini(amount, quantity_in(building, party.id, resource_name))
		_return_part(building, key, resource_name, part)
		_log("#%d: %d %s tolti dalla cassa in %s #%d (non servono più)." % [party.id, part, resource_name, building.building_type_name, building.id])
		amount -= part


# --- Movimenti ---

# Marcimento di quello che si prenderebbe da `building` (0 = fresco): con i lotti il più vecchio (si prende per primo,
# StoredLotService.take_oldest), altrimenti quello della scorta; 0 per gli attrezzi.
static func _stored_decay(building: Building, resource_name: String) -> float:
	if ToolInstance.uses_instances(resource_name):
		return 0.0
	var stored_entry: Dictionary = building.stored_resources.get(resource_name, {})
	if StoredLotService.uses_lots(resource_name):
		var lots := StoredLotService.get_lots(stored_entry)
		if not lots.is_empty():
			return StoredLotService.oldest_decay(lots)
	return float(stored_entry.get("decay_fraction", 0.0))


# Dal magazzino di `building` alla cassa `key`: quanto è stato spostato.
static func _take_from_storage(building: Building, key: String, resource_name: String, quantity: int) -> int:
	if quantity <= 0:
		return 0
	var entry := _crate_entry(building, key, resource_name)
	if ToolInstance.uses_instances(resource_name):
		var units: Array = BuildingStorageService.withdraw_tool_units(building, resource_name, quantity)
		var instances: Array = entry.get(KEY_INSTANCES, [])
		instances.append_array(units)
		entry[KEY_INSTANCES] = instances
		entry[KEY_QUANTITY] = instances.size()
		_store_entry(building, key, resource_name, entry)
		return units.size()
	# Stesso calcolo del deperimento di RetrieveAction._complete_named_retrieve.
	var stored_entry: Dictionary = building.stored_resources.get(resource_name, {})
	var stored_quantity: int = int(stored_entry.get("quantity", 0))
	var stored_decay: float = float(stored_entry.get("decay_fraction", 0.0))
	var withdrawn := BuildingStorageService.withdraw(building, resource_name, quantity)
	if withdrawn <= 0:
		return 0
	var from_stored: int = mini(withdrawn, stored_quantity)
	if from_stored > 0 and StoredLotService.uses_lots(resource_name):
		stored_decay = StoredLotService.take_oldest(StoredLotService.get_lots(stored_entry), from_stored)
	var decay := float(from_stored) * stored_decay / float(withdrawn)
	var before := int(entry.get(KEY_QUANTITY, 0))
	entry[KEY_DECAY] = (float(before) * float(entry.get(KEY_DECAY, 0.0)) + float(withdrawn) * decay) / float(before + withdrawn)
	entry[KEY_QUANTITY] = before + withdrawn
	_store_entry(building, key, resource_name, entry)
	return withdrawn


# Dalla cassa `key` al magazzino dello stesso edificio.
static func _return_part(building: Building, key: String, resource_name: String, quantity: int) -> void:
	if quantity <= 0:
		return
	var entry := _crate_entry(building, key, resource_name)
	if ToolInstance.uses_instances(resource_name):
		var instances: Array = entry.get(KEY_INSTANCES, [])
		for i in range(mini(quantity, instances.size())):
			BuildingStorageService.put_back_tool_instance(building, resource_name, instances.pop_back())
		entry[KEY_INSTANCES] = instances
		entry[KEY_QUANTITY] = instances.size()
	else:
		var part := mini(quantity, int(entry.get(KEY_QUANTITY, 0)))
		BuildingStorageService.put_back(building, resource_name, part, float(entry.get(KEY_DECAY, 0.0)))
		entry[KEY_QUANTITY] = int(entry.get(KEY_QUANTITY, 0)) - part
	_store_entry(building, key, resource_name, entry)


# Dalla cassa di `party_id` in `building` allo zaino di `individual` (portatore di quella carovana): quanto ne è entrato.
static func take_to_backpack(building: Building, party_id: int, resource_name: String, quantity: int, individual: HumanIndividual) -> int:
	var key := party_key(party_id)
	if building == null or individual == null or quantity <= 0 or quantity_in(building, party_id, resource_name) <= 0:
		return 0
	var entry := _crate_entry(building, key, resource_name)
	var taken := 0
	if ToolInstance.uses_instances(resource_name):
		var instances: Array = entry.get(KEY_INSTANCES, [])
		while taken < quantity and not instances.is_empty():
			if not individual.add_carried_tool_instance(resource_name, instances.back()):
				break
			instances.pop_back()
			taken += 1
		entry[KEY_INSTANCES] = instances
		entry[KEY_QUANTITY] = instances.size()
	else:
		taken = individual.add_carried_resource(resource_name, mini(quantity, int(entry.get(KEY_QUANTITY, 0))),
			float(entry.get(KEY_DECAY, 0.0)))
		entry[KEY_QUANTITY] = int(entry.get(KEY_QUANTITY, 0)) - taken
	_store_entry(building, key, resource_name, entry)
	return taken


static func _crate_entry(building: Building, key: String, resource_name: String) -> Dictionary:
	var crate: Dictionary = building.shipping_crates.get(key, {})
	return (crate.get(resource_name, {KEY_QUANTITY: 0, KEY_DECAY: 0.0}) as Dictionary).duplicate(true)


# Scrive la voce; quantità 0 = voce tolta, cassa vuota = tolta.
static func _store_entry(building: Building, key: String, resource_name: String, entry: Dictionary) -> void:
	var crate: Dictionary = building.shipping_crates.get(key, {})
	if int(entry.get(KEY_QUANTITY, 0)) <= 0:
		crate.erase(resource_name)
	else:
		crate[resource_name] = entry
	if crate.is_empty():
		building.shipping_crates.erase(key)
	else:
		building.shipping_crates[key] = crate


# --- Deperimento (una volta al giorno, WorldTimeService, dopo quello del magazzino) ---

static func advance_decay(building: Building) -> void:
	if building == null or building.shipping_crates.is_empty():
		return
	for key in building.shipping_crates.keys():
		var crate: Dictionary = building.shipping_crates[key]
		for resource_name in crate.keys():
			var rules := CaloricCalculator.get_caloric_source_rules(String(resource_name))
			if rules == null or rules.day_durability == -1:
				continue
			var step := 1.0 / (float(rules.day_durability) * ResourceDecayService._durability_multiplier(building, rules.category))
			var entry: Dictionary = crate[resource_name]
			if ToolInstance.uses_instances(String(resource_name)):
				var kept: Array = []
				for instance in entry.get(KEY_INSTANCES, []):
					var decay := ToolInstance.get_decay_fraction(instance) + step
					if decay >= 1.0:
						continue
					ToolInstance.set_decay_fraction(instance, decay)
					kept.append(instance)
				entry[KEY_INSTANCES] = kept
				entry[KEY_QUANTITY] = kept.size()
			else:
				entry[KEY_DECAY] = float(entry.get(KEY_DECAY, 0.0)) + step
				if float(entry[KEY_DECAY]) >= 1.0:
					_log("#%s: %d %s marciti nella cassa in %s #%d." % [key, int(entry.get(KEY_QUANTITY, 0)), resource_name,
						building.building_type_name, building.id])
					entry[KEY_QUANTITY] = 0
			_store_entry(building, String(key), String(resource_name), entry)


# --- Salvataggio ---

# Dal JSON: i numeri tornano float.
static func load_crates(raw: Dictionary) -> Dictionary:
	var crates: Dictionary = {}
	for key in raw:
		var crate: Dictionary = {}
		var raw_crate: Dictionary = raw[key]
		for resource_name in raw_crate:
			var raw_entry: Dictionary = raw_crate[resource_name]
			var entry: Dictionary = {
				KEY_QUANTITY: int(raw_entry.get(KEY_QUANTITY, 0)),
				KEY_DECAY: float(raw_entry.get(KEY_DECAY, 0.0)),
			}
			if raw_entry.has(KEY_INSTANCES):
				var instances: Array = []
				for instance in raw_entry[KEY_INSTANCES]:
					instances.append(ToolInstance.normalized(instance))
				entry[KEY_INSTANCES] = instances
				entry[KEY_QUANTITY] = instances.size()
			if int(entry[KEY_QUANTITY]) > 0:
				crate[String(resource_name)] = entry
		if not crate.is_empty():
			crates[String(key)] = crate
	return crates


# --- Posizioni e log ---

static func _party_position(party: VisitorParty) -> Vector2:
	return Vector2(party.macro_coords) * World.WIDTH + MerchantVisitService.meeting_point(party)


static func _building_position(building: Building) -> Vector2:
	return Vector2(building.macro_x, building.macro_y) * World.WIDTH + Vector2(building.micro_x, building.micro_y)


static func _crate_summary(crate: Dictionary) -> Dictionary:
	var summary: Dictionary = {}
	for resource_name in crate:
		summary[resource_name] = int((crate[resource_name] as Dictionary).get(KEY_QUANTITY, 0))
	return summary


# [CASSA] (log [TRIBUTO], temporaneo).
static func _log(text: String) -> void:
	if DebugLogging.SHOW_TRIBUTE_LOGS:
		print("[CASSA] " + text)
