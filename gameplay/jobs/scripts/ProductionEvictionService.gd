class_name ProductionEvictionService
extends RefCounted

# Ordini in attesa di materiali scalzati (2026-10-23, richiesta utente). Gli ordini "Produci" si assegnano anche senza
# materiali (come i cantieri): chi li prende, senza materiale in nessun magazzino, va in pausa nella coda personale e
# l'ordine resta sulla postazione. Così però un ordine in attesa tiene occupato un posto, e si crea un tappo quando
# l'ingrediente che aspetta si fa nella stessa postazione (la corda di fibre al focolare per la Sacca di pelle). Regola,
# per edificio e sullo stato di adesso: un ordine della coda che non trova posto in nessuna postazione adatta fa tornare
# in coda l'ordine in attesa più vecchio di una di queste, e ne prende il posto. I materiali già consegnati restano nel
# deposito dell'edificio; il lavoro fatto resta come produzione sospesa della ricetta (ProductionService.cancel_order).
# Anti ping-pong: l'ordine tornato in coda porta EVICTED_KEY e può prendere solo posti liberi; scalza solo se ha già gli
# ingredienti di un ciclo (2026-11-10, has_inputs_for_cycle).
# Esclusi: ordini riservati a un rito, tenuti per l'edificio e cotture automatiche dei giorni di cibo (hanno regole loro).
# Statico e senza stato, come gli altri servizi.

const EVICTED_KEY := "evicted"
# Postazione da cui è stato scalzato (id), se nel suo deposito c'era già qualcuno dei suoi ingredienti (2026-10-23,
# richiesta utente): l'ordine torna solo lì, appena c'è un posto libero, così materiali e lavoro fatto non restano
# altrove e non servono viaggi in più. Si toglie se la postazione non c'è più o non sa più fare la ricetta.
const EVICTED_FROM_KEY := "evicted_from"


# true se l'ordine `order_key` di `building` è in attesa di materiali adesso: la Task del suo lavoratore è in pausa per
# materiali nella coda personale (HumanIndividualActionService._postpone_for_material, tipo produzione) oppure è quella
# corrente con la ProduceAction ferma per materiali o combustibile.
static func is_order_waiting(individuals: Array[HumanIndividual], building: Building, order_key: String) -> bool:
	for member in individuals:
		var current := member.current_task
		if task_has_order(current, building, order_key):
			var action := current.get_current_action() as ProduceAction
			return action != null and action.is_blocked_by_materials()
		for queued in member.task_queue:
			var queued_task := queued as Task
			if task_has_order(queued_task, building, order_key):
				return String(queued_task.context.get(HumanIndividualActionService.CONTEXT_MATERIAL_POSTPONED_KIND, "")) \
					== HumanIndividualActionService.POSTPONED_KIND_PRODUCE
	return false


# Postazione e ordine da scalzare per un ordine di `quantity` pezzi di `recipe` che non trova posto: tra le postazioni
# che sanno farlo (ricetta, quantità per ordine, posto in uscita) ma piene, l'ordine in attesa più vecchio (contatore più
# basso nella chiave). {"building", "order_key"}, {} se nessuno.
# `only_building` (2026-11-10): solo quella postazione (ordine scalzato legato, EVICTED_FROM_KEY).
static func find_evictable(world: World, individuals: Array[HumanIndividual], recipe: String, quantity: int,
		only_building: Building = null) -> Dictionary:
	var best: Dictionary = {}
	var best_index := -1
	if world == null:
		return best
	for building in world.buildings:
		if only_building != null and building != only_building:
			continue
		if not ProductionService.can_produce_at(building, recipe) or ProductionService.get_max_order_quantity(building) < quantity:
			continue
		if not ProductionService.has_output_room(building, recipe):
			continue
		var order_key := oldest_waiting_order(individuals, building)
		if order_key == "":
			continue
		var index := _order_index(order_key)
		if best_index == -1 or index < best_index:
			best_index = index
			best = {"building": building, "order_key": order_key}
	return best


# L'ordine scalzabile più vecchio di `building` tra quelli in attesa di materiali, "" se nessuno. Usata anche dagli ordini
# già sulla postazione senza lavoratore (2026-11-08, ProduceJobProvider): trovano l'edificio pieno e prendono questo posto.
static func oldest_waiting_order(individuals: Array[HumanIndividual], building: Building) -> String:
	var best := ""
	var best_index := -1
	for order_key in ProductionService.get_order_keys(building):
		if not _is_evictable_kind(building, order_key) or not is_order_waiting(individuals, building, order_key):
			continue
		var index := _order_index(order_key)
		if best_index == -1 or index < best_index:
			best_index = index
			best = order_key
	return best


# Toglie l'ordine a chi lo fa (Task corrente e copie in coda), con la regola del carico come la X dell'ordine; chi resta
# libero cerca altro da fare. L'ordine resta sull'edificio: lo toglie chi chiama.
static func release_order_workers(ctx: GameContext, building: Building, order_key: String) -> void:
	var freed: Array[HumanIndividual] = []
	for member in ctx.individuals:
		if task_has_order(member.current_task, building, order_key):
			if CargoReturnService.release_cargo(member, member.current_task, ctx.world) != CargoReturnService.Outcome.RETURNING:
				member.stop(false)
				freed.append(member)
		for queued_task in member.task_queue.duplicate():
			if task_has_order(queued_task, building, order_key) \
					and CargoReturnService.release_cargo(member, queued_task, ctx.world) != CargoReturnService.Outcome.RETURNING:
				member.task_queue.erase(queued_task)
	for member in freed:
		HumanIndividualActionService.resolve_idle_individual(member, ctx.age_band_of(member), ctx.world)


# Scalza l'ordine: lo toglie al lavoratore e dalla postazione e lo rimette nella coda del cassetto, con EVICTED_KEY e,
# se veniva dal magazzino, la sua chiave (il magazzino continua a gestirlo).
static func evict(ctx: GameContext, building: Building, order_key: String) -> void:
	if ctx.game_data == null or not ProductionService.has_order(building, order_key):
		return
	var record: Dictionary = building.production_progress[order_key]
	var recipe := String(record.get("resource_name", ""))
	var units := maxi(int(record.get("units_remaining", 1)), 1)
	var deliver := bool(record.get("deliver_to_warehouse", true))
	var extra := {EVICTED_KEY: true}
	var warehouse_order := ProductionService.get_order_warehouse_key(building, order_key)
	if warehouse_order != "":
		extra[StockRequestService.ORDER_KEY] = warehouse_order
	var bound := _holds_any_input(building, recipe)
	if bound:
		extra[EVICTED_FROM_KEY] = building.id
	release_order_workers(ctx, building, order_key)
	ProductionService.cancel_order(building, order_key)
	var order := DrawerOrderService.add_produce_order(ctx.game_data, recipe, units, deliver, extra)
	if DebugLogging.ENABLED and DebugLogging.SHOW_JOB_BOARD_LOGS:
		print("[JOB BOARD] Ordine %s ×%d in attesa di materiali scalzato da %s #%d: torna in coda come ordine del cassetto #%d%s." % [
			recipe, units, building.building_type_name, building.id, int(order.get("id", -1)),
			", solo per questa postazione (ha già suoi ingredienti)" if bound else ", libero (nessun suo ingrediente lì)"
		])


# Postazione a cui è legato l'ordine del cassetto `order` (EVICTED_FROM_KEY): l'edificio se esiste ancora e sa fare la
# ricetta; altrimenti toglie il segno e ritorna null (l'ordine torna libero). null anche se l'ordine non è legato.
static func bound_building(world: World, order: Dictionary) -> Building:
	if not order.has(EVICTED_FROM_KEY):
		return null
	var building_id := int(order[EVICTED_FROM_KEY])
	var recipe := String(order.get("recipe", ""))
	if world != null:
		for building in world.buildings:
			if building.id == building_id and not building.is_demolished and building.is_complete \
					and CaloricCalculator.get_caloric_source_rules(recipe) != null \
					and CaloricCalculator.get_caloric_source_rules(recipe).recipe_workstation_types.has(building.building_type_name):
				return building
	order.erase(EVICTED_FROM_KEY)
	return null


# Ordine scalzato pronto (2026-11-10, richiesta utente — la corda di fibre ferma dietro al vestito di pelliccia senza
# pelle): un ciclo di `recipe` ha tutti gli ingredienti, nel deposito di `building` più quelli prelevabili in automatico
# dagli altri edifici. Solo così un ordine già scalzato può scalzare a sua volta: chi entra lavora davvero, niente
# andirivieni. Conta anche il combustibile, se la ricetta lo usa.
static func has_inputs_for_cycle(world: World, building: Building, recipe: String) -> bool:
	return missing_for_cycle(world, building, recipe).is_empty()


# Ingredienti che mancano per un ciclo di `recipe` in `building` (stesso conto di has_inputs_for_cycle): nomi delle
# risorse, MaterialSupplyService.FUEL_KEY per il combustibile; vuoto = si può partire. Senza regole: [recipe].
static func missing_for_cycle(world: World, building: Building, recipe: String) -> Array[String]:
	var missing: Array[String] = []
	var rules := CaloricCalculator.get_caloric_source_rules(recipe)
	if rules == null or world == null:
		missing.append(recipe)
		return missing
	for input_name in rules.recipe_inputs.keys():
		var needed := float(rules.recipe_inputs[input_name])
		# Materiali con opzioni (2026-11-15): anche i sostituti, pesati col loro valore (MaterialOptionsService).
		var have := ProductionService.get_input_covered(building, String(input_name))
		var options := MaterialOptionsService.options_for(String(input_name))
		# Prelevabile dagli altri edifici = totale del villaggio (contato una volta per fotogramma) meno la postazione.
		for option_name in options.keys():
			if have >= needed - 0.0001:
				break
			var others := _auto_total(world, String(option_name)) - _own_auto(building, String(option_name))
			have += others * float(options[option_name])
		if have < needed - 0.0001:
			missing.append(String(input_name))
	# Combustibile (2026-11-10, richiesta utente): quello che manca nel deposito della postazione, coperto da quello
	# prelevabile in automatico dagli altri edifici.
	var missing_fuel := ProductionService.get_missing_fuel_for(building, recipe)
	if missing_fuel > ProductionService.FUEL_EPSILON:
		missing_fuel -= _fuel_total(world) - _fuel_value_of(building)
	if missing_fuel > ProductionService.FUEL_EPSILON:
		missing.append(MaterialSupplyService.FUEL_KEY)
	return missing


# Conteggio unico del prelevabile (2026-12-07, scatti della bacheca: ogni ordine "Produci" trattenuto rifaceva il giro di
# tutti gli edifici per ogni ingrediente, ~10 ms al secondo con 27 ordini e 170 edifici). Totale per risorsa su tutti gli
# edifici non demoliti e totale del combustibile, rifatti al primo uso di ogni fotogramma; chi li usa toglie la parte
# della propria postazione. Stesso risultato del giro per edificio.
static var _auto_frame := -1
static var _auto_totals: Dictionary = {}
static var _fuel_total_cache := -1.0


# Giro unico (2026-12-07, dopo la prima misura: gli ordini trattenuti chiedono risorse quasi tutte diverse, quindi il
# totale per risorsa rifaceva comunque un giro di 170 edifici a ogni nome nuovo). Ora un solo giro per fotogramma legge
# il deposito e i Prodotti finiti di ogni edificio e riempie insieme i totali di tutte le risorse e del combustibile;
# una risorsa che non compare in nessun edificio vale 0, come prima.
static func _refresh_auto_frame(world: World) -> void:
	var frame := Engine.get_process_frames()
	if frame == _auto_frame:
		return
	_auto_frame = frame
	_auto_totals.clear()
	_fuel_total_cache = 0.0
	for other in world.buildings:
		# Semi riservati al campo (2026-12-12, bugfix — ordini di semola d'orzo che scattavano senza orzo): il capanno dei
		# semi non è una sorgente di prelievo (FieldSeedStoreService.is_seed_reserved, come WarehouseSelectionService).
		if other.is_demolished or FieldSeedStoreService.is_seed_reserved(other, ""):
			continue
		for stored_name in other.stored_resources.keys():
			var res_name := String(stored_name)
			var quantity := float(BuildingStorageService.get_auto_available_quantity(other, res_name))
			_auto_totals[res_name] = float(_auto_totals.get(res_name, 0.0)) + quantity
			var fuel_value := ProductionService.get_fuel_value(res_name)
			if fuel_value > 0.0:
				_fuel_total_cache += quantity * fuel_value
		for output_name in other.production_output.keys():
			var res_name := String(output_name)
			if other.stored_resources.has(res_name):
				continue
			_auto_totals[res_name] = float(_auto_totals.get(res_name, 0.0)) \
				+ float(BuildingStorageService.get_auto_available_quantity(other, res_name))


static func _auto_total(world: World, resource_name: String) -> float:
	_refresh_auto_frame(world)
	return float(_auto_totals.get(resource_name, 0.0))


static func _own_auto(building: Building, resource_name: String) -> float:
	return 0.0 if building.is_demolished or FieldSeedStoreService.is_seed_reserved(building, "") else float(BuildingStorageService.get_auto_available_quantity(building, resource_name))


static func _fuel_total(world: World) -> float:
	_refresh_auto_frame(world)
	return _fuel_total_cache


static func _fuel_value_of(building: Building) -> float:
	if building.is_demolished:
		return 0.0
	var value := 0.0
	for stored_name in building.stored_resources.keys():
		var fuel_value := ProductionService.get_fuel_value(String(stored_name))
		if fuel_value > 0.0:
			value += float(BuildingStorageService.get_auto_available_quantity(building, String(stored_name))) * fuel_value
	return value


# Niente posto senza ingredienti (2026-12-05, richiesta utente — la corda di fibre ferma dietro alla Sacca di pelle che
# aspettava la corda allo stesso focolare): un ordine "Produci" prende una postazione solo se ha gli ingredienti di un
# ciclo (missing_for_cycle). Altrimenti resta in coda, visibile ma non prendibile ("Mancano: …"), e riprova al giro dopo:
# al focolare si siede solo chi può lavorare davvero. Riguarda gli ordini del cassetto e quelli già sulla postazione
# senza lavoratore; restano fuori riti, ordini tenuti per l'edificio e cotture automatiche (come per lo scalzamento).
# Un ordine già preso che resta senza materiali (consumati da altri nel frattempo) va ancora in pausa: lì vale lo
# scalzamento. Interruttore per la prova.
const INPUT_GATE_ENABLED := true

# Ultimo stato scritto nel log per chiave di lavoro (true = trattenuto), per scrivere solo ai cambi.
static var _input_gate_held: Dictionary = {}


# Motivo del blocco ("Mancano: …") se l'ordine `job_key` di `recipe` non ha gli ingredienti di un ciclo in `building`,
# "" se può prendere il posto. Scrive [INGREDIENTI] ai cambi di stato.
static func input_gate_reason(world: World, building: Building, recipe: String, job_key: String, log_name: String) -> String:
	if not INPUT_GATE_ENABLED or building == null:
		return ""
	var missing := missing_for_cycle(world, building, recipe)
	var held := not missing.is_empty()
	var names: Array[String] = []
	for resource_name in missing:
		names.append(GameContext.tr_text("material_fuel_label") if resource_name == MaterialSupplyService.FUEL_KEY \
			else MaterialOptionsService.display_name(resource_name))
	var was_held: Variant = _input_gate_held.get(job_key, null)
	if was_held == null or bool(was_held) != held:
		if held:
			DebugLogging.print_input_gate("[INGREDIENTI] %s @ %s #%d trattenuto in coda: mancano %s" % [
				log_name, building.building_type_name, building.id, ", ".join(PackedStringArray(missing))])
		elif was_held != null:
			DebugLogging.print_input_gate("[INGREDIENTI] %s @ %s #%d ha gli ingredienti: può prendere il posto" % [
				log_name, building.building_type_name, building.id])
	_input_gate_held[job_key] = held
	if not held:
		return ""
	return GameContext.tr_text("drawer_order_missing_materials").format({"materials": ", ".join(PackedStringArray(names))})


# true se l'ordine `order_key` già su `building` segue la regola degli ingredienti (non riti, tenuti o cotture automatiche).
static func is_input_gated_order(building: Building, order_key: String) -> bool:
	return _is_evictable_kind(building, order_key)


# true se nel deposito di `building` c'è almeno uno degli ingredienti di `recipe`.
static func _holds_any_input(building: Building, recipe: String) -> bool:
	var rules := CaloricCalculator.get_caloric_source_rules(recipe)
	if rules == null:
		return false
	for input_name in rules.recipe_inputs.keys():
		if ProductionService.get_input_covered(building, String(input_name)) > 0.0:
			return true
	return false


static func task_has_order(task: Task, building: Building, order_key: String) -> bool:
	if task == null or task.is_finished():
		return false
	for step in task.steps:
		if step is ProduceAction and (step as ProduceAction).order_key == order_key and (step as ProduceAction).target_building == building:
			return true
	return false


# Riservati a un rito, tenuti per l'edificio e cotture automatiche non si scalzano.
static func _is_evictable_kind(building: Building, order_key: String) -> bool:
	var record: Dictionary = building.production_progress[order_key]
	return String(record.get(ProductionService.RESERVED_FOR_KEY, "")) == "" and not bool(record.get("keep_for_building", false)) \
		and not ProductionService.is_order_auto_cook(building, order_key)


# Numero della chiave d'ordine ("o12" -> 12): più basso = creato prima.
static func _order_index(order_key: String) -> int:
	return int(order_key.trim_prefix(ProductionService.ORDER_KEY_PREFIX))
