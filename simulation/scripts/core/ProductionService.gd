class_name ProductionService
extends RefCounted

# Logica pura del sistema di produzione (2026-09-23, richiesta utente — step 4: ProduceAction) —
# funzioni statiche stateless, stesso pattern di BuildingStorageService/ResourceDecayService: opera
# sempre su un Building passato dal chiamante. Vive nel layer di simulazione (non su ProduceAction,
# gameplay/) perché serve a ENTRAMBI i livelli: BuildingStorageService.can_accept/get_max_depositable
# (simulation/) e ProduceAction/GameScene/BuildingInfoPanel (gameplay/) — stesso motivo per cui
# setup_site_material_name vive su BuildingRules e non su SetupSiteAction.
#
# La ricetta è sulla risorsa PRODOTTA (SecondaryResourceRules gruppo Recipe), la capacità
# produttiva sull'edificio (BuildingRules gruppo Production). Lo stato delle produzioni in corso
# vive su Building.production_progress — DAL 2026-10-04 UN RECORD PER ORDINE (vedi "ORDINI SEPARATI" più sotto, che
# sostituisce quanto segue sui record per ricetta); storico: UN RECORD PER RICETTA (2026-09-24, richiesta utente — più
# ricette contemporanee): {resource_name: {"labor_accumulated": float}}, al più get_max_concurrent_orders
# record. Ogni ProduceAction lavora solo sul record della propria ricetta; più individui sulla
# stessa ricetta sommano il lavoro sullo stesso record. Una ricetta nuova non sovrascrive mai un
# record esistente: se l'edificio è pieno aspetta (start_production ritorna false) finché
# make_room_for non libera un record che nessuno sta più lavorando. Il buffer di uscita resta UNO,
# condiviso da tutte le ricette. Vecchio formato a record singolo convertito da normalize_progress.
#
# Combustibile (recipe_fuel_required/production_fuel_multiplier/fuel_value): gestito dal 2026-09-24,
# vedi la sezione "Combustibile" sotto (get_missing_fuel_for/get_production_demand/_consume_fuel).
#
# ORDINE INTERO (2026-09-26, richiesta utente — materiale per l'ordine intero): ogni record porta anche
# "units_remaining", i pezzi ancora dovuti dalle Produce Task che lavorano quella ricetta (sommati se sono più
# d'una). Lo scrive GameScene (_reconcile_production_units: all'assegnazione, all'annullo e ogni giorno, dalla
# somma delle Task vive), lo decrementa complete_production a ogni ciclo concluso. Il FABBISOGNO dell'edificio
# (get_missing_inputs_for_recipes/get_missing_fuel_for_recipes, quindi get_production_demand e il pannello) è
# calcolato sull'ordine intero: input × cicli ancora dovuti (get_cycles_due), meno lo stoccato. Un record senza
# unità (nessuna Task lo lavora più, "sospeso") torna a un ciclo. Il calcolo per SINGOLO ciclo
# (get_missing_inputs_for/get_missing_fuel_for), usato da ProduceAction e dal completamento, resta invariato: il
# materiale in più resta nell'edificio e serve ai cicli successivi.
#
# BUFFER DI USCITA (2026-09-23, richiesta utente): il prodotto di un ciclo va in
# Building.production_output (a pezzi, capienza BuildingRules.production_output_slots), mai
# direttamente in stored_resources né nello zaino. Se l'edificio ha storage con posto, il buffer si
# travasa lì (flush_output_to_storage: al completamento, dopo ogni prelievo e una volta al giorno);
# a buffer pieno nessun nuovo ciclo avanza né si completa (has_output_room).
#
# INGREDIENTI DAL BUFFER (2026-09-27, richiesta utente — la sacca di pelle al focolare aspettava la corda prodotta
# dallo stesso focolare): una ricetta può usare i propri ingredienti anche dal buffer di uscita della STESSA
# postazione. Disponibile = stored_resources + production_output (get_input_available), letto da ogni controllo
# degli ingredienti (get_missing_inputs_for/_for_recipes, quindi ProduceAction, pannello e get_production_demand);
# al consumo (complete_production) prima lo storage, poi il buffer per quello che manca (_consume_input). Il
# combustibile resta solo dallo storage; consegna automatica al magazzino e limite del buffer invariati.


# true se `building` può produrre `resource_name` ADESSO: edificio completo, non demolito né "da demolire"
# (2026-09-27, Building.is_marked_for_demolition), workstation, e il suo tipo è in recipe_workstation_types della risorsa.
static func can_produce_at(building: Building, resource_name: String) -> bool:
	if building == null or building.rules == null:
		return false
	if building.is_demolished or building.is_out_of_service() or not building.is_complete or not building.rules.is_workstation:
		return false
	var recipe_rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	if recipe_rules == null:
		return false
	# Ricette ad avanzamento automatico (recipe_auto_progress_days > 0, 2026-10-03): non si ordinano con la Produce,
	# escluse qui e quindi da ogni lettore delle ricette producibili (pannello, is_recipe_input_of/is_recipe_material,
	# WarehouseSelectionService.find_nearest_recipe_workstation). Hanno un meccanismo proprio: vedi AVANZAMENTO
	# AUTOMATICO sotto.
	if recipe_rules.recipe_auto_progress_days > 0:
		return false
	# Idea della ricetta (2026-10-23, richiesta utente — travois alla Capanna dell'attrezzista): una ricetta può chiedere
	# un'idea successiva a quella del suo edificio; finché non è scoperta l'edificio non la mostra né la produce.
	if recipe_rules.required_idea_id != "":
		var folk: Folk = GameSettings.active_human_folk
		if folk == null or not folk.completed_ideas.has(recipe_rules.required_idea_id):
			return false
	if not is_species_ready(recipe_rules):
		return false
	return recipe_rules.recipe_workstation_types.has(building.building_type_name)


# Specie della ricetta addomesticata (2026-11-15, SecondaryResourceRules.required_domesticated_species — la macina a sella
# col grano o la segale domestici): basta una delle specie elencate; true se la ricetta non ne chiede.
static func is_species_ready(recipe_rules: SecondaryResourceRules) -> bool:
	if recipe_rules == null or recipe_rules.required_domesticated_species.is_empty():
		return true
	var game_data := GameSettings.active_game_data
	if game_data == null:
		return false
	for species in recipe_rules.required_domesticated_species:
		if game_data.domesticated_species.has(species):
			return true
	return false


# Ricetta conosciuta dal popolo (2026-10-22, richiesta utente — pelle affumicata ordinabile senza l'idea dell'affumicatoio):
# true se la risorsa non è una ricetta (nessun recipe_workstation_types), oppure se la sua idea (required_idea_id) è
# completata e almeno uno dei suoi tipi di postazione non chiede idee o ha la sua completata. Regola unica per la
# Gestione scorte (riga nascosta) e il Warehouse Manager (nessun ordine).
static func is_recipe_known(resource_name: String, folk: Folk) -> bool:
	var recipe_rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	if recipe_rules == null or recipe_rules.recipe_workstation_types.is_empty():
		return true
	if recipe_rules.required_idea_id != "" and (folk == null or not folk.completed_ideas.has(recipe_rules.required_idea_id)):
		return false
	if not is_species_ready(recipe_rules):
		return false
	for type_name in recipe_rules.recipe_workstation_types:
		var building_rules := BuildingCalculator.get_building_rules(String(type_name))
		if building_rules == null:
			continue
		if building_rules.required_idea_id == "" or (folk != null and folk.completed_ideas.has(building_rules.required_idea_id)):
			return true
	return false


# Nome del primo tipo di postazione conosciuto per `resource_name` (tradotto), "" se nessuno.
static func known_workstation_display_name(resource_name: String, folk: Folk) -> String:
	var recipe_rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	if recipe_rules == null:
		return ""
	for type_name in recipe_rules.recipe_workstation_types:
		var building_rules := BuildingCalculator.get_building_rules(String(type_name))
		if building_rules == null:
			continue
		if building_rules.required_idea_id == "" or (folk != null and folk.completed_ideas.has(building_rules.required_idea_id)):
			return String(TranslationServer.translate(building_rules.building_name))
	return ""


# Affumicatoi al lavoro (2026-10-23, richiesta utente — fumo sulla mappa solo mentre produce): un affumicatoio fuma se
# qualcuno ci sta facendo la ProduceAction vera e propria, non ferma per materiali, attrezzi o Prodotti finiti pieni (la
# stessa regola del suono della scheggiatura, WorkSoundController._detect_knapping). Aggiorna Building.smoking_now e
# ritorna gli affumicatoi il cui stato è cambiato (cella da ridisegnare). Una volta al secondo (GameSimulation).
# Capanna del guaritore (2026-10-25, richiesta utente — fuoco interno): stessa regola per ogni tipo in SMOKING_TYPES, ma
# fuma solo se la ricetta in lavorazione brucia combustibile (recipe_fuel_required > 0; l'infuso sì, l'unguento no).
# Capanna del vasellaio (2026-11-07, richiesta utente): fuma mentre cuoce giare e ciotole (ricette a combustibile).
# Focolare (2026-11-19, richiesta utente — vista 3D): acceso mentre ci si fa una ricetta a combustibile (carne e pesce
# cotti, lancia indurita al fuoco…). Il 2D del focolare non lo legge (disegna sempre la fiamma); lo usa la vista 3D.
# Forno d'argilla (2026-11-28, incendio negli edifici): acceso mentre cuoce, così FireStateService lo vede come fiamma.
const SMOKING_TYPES: Array[String] = ["smokehouse", "healer_hut", "potter_hut", "campfire", "clay_oven"]

static func refresh_smoking(world: World, individuals: Array[HumanIndividual]) -> Array[Building]:
	var changed: Array[Building] = []
	if world == null:
		return changed
	var working: Dictionary = {}
	for member in individuals:
		var task := member.current_task
		if task == null or task.is_finished():
			continue
		var action := task.get_current_action() as ProduceAction
		if action == null or action.target_building == null or not SMOKING_TYPES.has(action.target_building.building_type_name):
			continue
		var recipe_rules := CaloricCalculator.get_caloric_source_rules(action.resource_name)
		if recipe_rules == null or recipe_rules.recipe_fuel_required <= 0.0:
			continue
		if not action.is_blocked_by_materials() and not action.is_waiting_for_tools() and not is_output_blocking(action.target_building):
			working[action.target_building.id] = true
	for building in world.buildings:
		if not SMOKING_TYPES.has(building.building_type_name):
			continue
		var smoking := working.has(building.id) and not building.is_demolished
		if smoking != building.smoking_now:
			building.smoking_now = smoking
			changed.append(building)
	return changed


# true se nel mondo c'è almeno una postazione completa, non demolita, di un tipo che fa `resource_name` (occupata o no).
static func has_built_workstation_for(world: World, resource_name: String) -> bool:
	var recipe_rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	if world == null or recipe_rules == null:
		return false
	for building in world.buildings:
		if not building.is_demolished and building.is_complete and recipe_rules.recipe_workstation_types.has(building.building_type_name):
			return true
	return false


# --- AVANZAMENTO AUTOMATICO (2026-10-03, richiesta utente — essiccazione, passo 2) ---
# Una ricetta con recipe_auto_progress_days > 0 non passa dalla Produce (esclusa da can_produce_at sopra): i suoi
# ingredienti, depositati nello storage normale di una postazione elencata in recipe_workstation_types, portano nella
# propria voce di stored_resources una frazione AUTO_PROGRESS_KEY da 0 a 1. Sale ogni giorno di 1 /
# recipe_auto_progress_days (advance_auto_progress, dal tick giornaliero degli edifici completi in WorldTimeService);
# a 1 la voce diventa il prodotto (BuildingStorageService.transform_entry). Finché è in avanzamento non deperisce
# (ResourceDecayService.advance_building_decay). Lo storage riservato agli ingredienti (BuildingRules.
# storage_accepts_recipe_materials_only) accetta questi ingredienti (BuildingStorageService._free_storage_allows);
# is_recipe_material/is_recipe_input_of non li contano, quindi la carne macellata va ancora al focolare.
# Per slot dal 2026-11-08 (BuildingStorageService.get_auto_slots, AUTO_SLOTS_KEY): AUTO_PROGRESS_KEY è il formato vecchio
# (un avanzamento per tutta la voce), letto solo per dividerlo negli slot.
const AUTO_PROGRESS_KEY := "auto_progress"
const AUTO_SLOTS_KEY := "auto_slots"
# Tolleranza sulla somma dei passi giornalieri (10 × 0.1 può dare 0.9999999).
const AUTO_PROGRESS_EPSILON: float = 0.0001


# Ricetta ad avanzamento automatico di `building` che ha `input_name` tra gli ingredienti, "" se nessuna. La prima
# in ordine di nome se più d'una. Guarda solo il tipo dell'edificio (workstation elencata nella ricetta), non il suo
# stato: completezza e demolizione le controlla chi chiama (il tick gira solo sugli edifici completi).
static func get_auto_progress_recipe_for_input(building: Building, input_name: String) -> String:
	if building == null or building.rules == null or not building.rules.is_workstation:
		return ""
	for recipe_name in CaloricCalculator.list_secondary_resource_names():
		var recipe_rules := CaloricCalculator.get_caloric_source_rules(recipe_name)
		if recipe_rules == null or recipe_rules.recipe_auto_progress_days <= 0:
			continue
		if recipe_rules.recipe_workstation_types.has(building.building_type_name) and recipe_rules.recipe_inputs.has(input_name):
			return recipe_name
	return ""


# true se `resource_name` è ingrediente di una ricetta ad avanzamento automatico di `building`.
static func is_auto_progress_input(building: Building, resource_name: String) -> bool:
	return get_auto_progress_recipe_for_input(building, resource_name) != ""


# Giorni effettivi di una ricetta ad avanzamento automatico presso `building` (2026-10-10, effetti dello stato
# "Danneggiato" — passo 3): recipe_auto_progress_days, raddoppiati se l'edificio è danneggiato (lavora a metà velocità).
# Punto unico per il tempo: l'avanzamento salvato è una frazione da 0 a 1, quindi entrare o uscire dallo stato cambia solo
# la velocità da quel momento, senza salti. I controlli "è una ricetta ad avanzamento automatico" (> 0) restano sul dato.
static func get_auto_progress_days(building: Building, recipe_rules: SecondaryResourceRules) -> int:
	if recipe_rules == null:
		return 0
	var days: int = recipe_rules.recipe_auto_progress_days
	if days > 0 and building != null and building.is_damaged():
		return days * 2
	return days


# Giorni mancanti alla trasformazione di uno slot di `resource_name` con avanzamento `progress` (per eccesso), -1 se la
# risorsa non è in avanzamento automatico in `building`.
static func get_auto_progress_slot_days(building: Building, resource_name: String, progress: float) -> int:
	var recipe_name := get_auto_progress_recipe_for_input(building, resource_name)
	if recipe_name == "":
		return -1
	var recipe_rules := CaloricCalculator.get_caloric_source_rules(recipe_name)
	return maxi(int(ceil((1.0 - progress) * float(get_auto_progress_days(building, recipe_rules)) - AUTO_PROGRESS_EPSILON)), 0)


# Avanzamento giornaliero di ogni slot in avanzamento automatico di `building` (per slot dal 2026-11-08); uno slot a frazione
# 1 si trasforma da solo nel prodotto della ricetta: cicli = quantità / unità dell'ingrediente per ciclo, prodotto = cicli ×
# recipe_output_quantity, le unità che non fanno un ciclo intero tornano nell'ultimo slot da 0. Senza posto per il prodotto
# lo slot resta a 1 e ritenta il giorno dopo (push_warning).
static func advance_auto_progress(building: Building) -> void:
	if building == null or building.stored_resources.is_empty():
		return
	for input_name in building.stored_resources.keys().duplicate():
		var recipe_name := get_auto_progress_recipe_for_input(building, String(input_name))
		if recipe_name == "":
			continue
		var recipe_rules := CaloricCalculator.get_caloric_source_rules(recipe_name)
		var slots: Array = BuildingStorageService.get_auto_slots(building, String(input_name))
		var step: float = 1.0 / float(get_auto_progress_days(building, recipe_rules))
		for slot in slots:
			slot["progress"] = minf(float(slot["progress"]) + step, 1.0)
		BuildingStorageService.set_auto_slots(building, String(input_name), slots)
		var per_cycle: int = maxi(int(recipe_rules.recipe_inputs[input_name]), 1)
		var index := 0
		while index < slots.size():
			var ready_slot: Dictionary = slots[index]
			var slot_quantity: int = int(ready_slot["quantity"])
			var cycles: int = slot_quantity / per_cycle
			if float(ready_slot["progress"]) < 1.0 - AUTO_PROGRESS_EPSILON or cycles <= 0:
				index += 1
				continue
			var produced: int = cycles * maxi(recipe_rules.recipe_output_quantity, 0)
			var slots_after: Array = slots.duplicate(true)
			slots_after.remove_at(index)
			BuildingStorageService._add_auto_units(slots_after, slot_quantity - cycles * per_cycle, BuildingStorageService._units_per_slot_of(building, String(input_name)), 0.0)
			var total_left: int = int((building.stored_resources[input_name] as Dictionary).get("quantity", 0)) - cycles * per_cycle
			if not BuildingStorageService.transform_entry(building, String(input_name), total_left, slots_after, recipe_name, produced):
				push_warning("ProductionService: %s #%d — %d %s pronti ma nessuno slot per %d %s, trasformazione rimandata." % [
					building.building_type_name, building.id, slot_quantity, input_name, produced, recipe_name
				])
				index += 1
				continue
			slots = slots_after
			if DebugLogging.ENABLED and DebugLogging.SHOW_AUTO_PROGRESS_LOGS:
				print("[DRYING] %s #%d: %d %s -> %d %s." % [
					building.building_type_name, building.id, cycles * per_cycle, input_name, produced, recipe_name
				])
			# Avviso al giocatore (2026-10-03, essiccazione passo 5): popup in GameScene.
			GameSettings.auto_progress_completed.emit(building, String(input_name), recipe_name, produced)


# true se `building` è una workstation le cui ricette (quelle che elencano il suo tipo) sono TUTTE ad avanzamento
# automatico, e ce n'è almeno una (2026-10-03 — oggi l'essiccatoio). Il pannello edificio mostra allora le voci in
# avanzamento al posto delle sezioni della produzione con lavoratore.
static func has_only_auto_progress_recipes(building: Building) -> bool:
	if building == null or building.rules == null or not building.rules.is_workstation:
		return false
	var found := false
	for recipe_name in CaloricCalculator.list_secondary_resource_names():
		var recipe_rules := CaloricCalculator.get_caloric_source_rules(recipe_name)
		if recipe_rules == null or not recipe_rules.recipe_workstation_types.has(building.building_type_name):
			continue
		if recipe_rules.recipe_auto_progress_days <= 0:
			return false
		found = true
	return found


# --- INGREDIENTI E PRODOTTI DI UNA POSTAZIONE (2026-10-03, richiesta utente — essiccazione passo 3) ---
# Criterio UNICO per i rifornimenti automatici (MaterialSupplyService via WarehouseSelectionService) e per i gruppi
# della scelta del giocatore (GameScene): in una workstation una risorsa è
# INGREDIENTE se è materiale (recipe_inputs) o combustibile (fuel_value > 0 con recipe_fuel_required > 0) di almeno
# una ricetta che elenca quel TIPO di edificio in recipe_workstation_types, ricette ad avanzamento automatico comprese
# — indipendente dallo stato dell'edificio e dagli ordini in corso. Qualunque altra risorsa presente lì, nello storage
# o nel buffer di uscita, è PRODOTTO. Una risorsa che è sia prodotto sia ingrediente di un'altra ricetta dello stesso
# edificio conta come ingrediente. Un edificio che non è una workstation non ha ingredienti.
static func is_workstation_ingredient(building: Building, resource_name: String) -> bool:
	if building == null or building.rules == null or not building.rules.is_workstation:
		return false
	var is_fuel := get_fuel_value(resource_name) > 0.0
	for recipe_name in CaloricCalculator.list_secondary_resource_names():
		var recipe_rules := CaloricCalculator.get_caloric_source_rules(recipe_name)
		if recipe_rules == null or not recipe_rules.recipe_workstation_types.has(building.building_type_name):
			continue
		# Materiali con opzioni (2026-11-15): anche un sostituto di un ingrediente (MaterialOptionsService).
		if MaterialOptionsService.slot_for(recipe_rules.recipe_inputs, resource_name) != "":
			return true
		if is_fuel and recipe_rules.recipe_fuel_required > 0.0:
			return true
	return false


# Prodotti di una workstation che stanno nel suo STORAGE (stored_resources, non il buffer): {nome: quantità}. Vuoto
# per un edificio che non è una workstation.
static func get_stored_product_quantities(building: Building) -> Dictionary:
	var products: Dictionary = {}
	if building == null or building.rules == null or not building.rules.is_workstation:
		return products
	for resource_name in building.stored_resources.keys():
		var quantity: int = int((building.stored_resources[resource_name] as Dictionary).get("quantity", 0))
		if quantity > 0 and not is_workstation_ingredient(building, String(resource_name)):
			products[String(resource_name)] = quantity
	return products


# Ingredienti di una workstation che stanno nel suo storage: {nome: quantità} (il complemento di
# get_stored_product_quantities). Per un edificio che non è una workstation, tutto lo storage.
static func get_stored_ingredient_quantities(building: Building) -> Dictionary:
	var ingredients: Dictionary = {}
	if building == null:
		return ingredients
	var products := get_stored_product_quantities(building)
	for resource_name in building.stored_resources.keys():
		var quantity: int = int((building.stored_resources[resource_name] as Dictionary).get("quantity", 0))
		if quantity > 0 and not products.has(String(resource_name)):
			ingredients[String(resource_name)] = quantity
	return ingredients


# Gruppo "Prodotti" della scelta del giocatore su una workstation: l'intero buffer di uscita più i prodotti nello
# storage (get_stored_product_quantities), sommati per risorsa. {nome: quantità}.
static func get_all_products_quantities(building: Building) -> Dictionary:
	var products := get_stored_product_quantities(building)
	if building == null:
		return products
	for output_name in building.production_output.keys():
		var buffered: int = int(building.production_output[output_name])
		if buffered > 0:
			products[String(output_name)] = int(products.get(String(output_name), 0)) + buffered
	return products


# Nomi delle risorse producibili presso `building` (ordine di list_secondary_resource_names). Vuoto se
# l'edificio non è una workstation valida o nessuna ricetta lo elenca.
static func get_producible_resources(building: Building) -> Array[String]:
	var names: Array[String] = []
	for resource_name in CaloricCalculator.list_secondary_resource_names():
		if can_produce_at(building, resource_name):
			names.append(resource_name)
	return names


# --- ORDINI SEPARATI (2026-10-04, richiesta utente) ---
# Building.production_progress è un dizionario di ORDINI: chiave d'ordine ("o<n>", da Building.production_order_counter)
# -> {"resource_name": ricetta, "labor_accumulated": lavoro del ciclo in corso, "units_remaining": pezzi ancora dovuti,
# "worker_id": pipottino che lo ha ricevuto}. Ogni ordine è una cosa a sé: due ordini della stessa ricetta restano due
# ordini, ciascuno con il suo avanzamento e la sua ProduceAction (ProduceAction.order_key). Al più
# get_max_concurrent_orders ordini per edificio; un ordine nasce all'assegnazione (create_order, occupa subito il posto)
# e sparisce a ordine evaso (complete_production) o annullato (cancel_order).
# Produzioni SOSPESE: Building.production_suspended, ricetta -> lavoro del ciclo interrotto, lasciato da un ordine
# annullato (se due ordini della stessa ricetta lasciano un avanzamento si tiene il più alto). Non occupano posti; un
# nuovo ordine della stessa ricetta riparte da lì (create_order).
# Ordini in coda (2026-10-09, richiesta utente — con l'idea dell'assegnazione): un ordine può nascere senza lavoratore
# (worker_id -1) anche oltre get_max_concurrent_orders, fino a get_max_orders ordini in tutto (create_order con
# allow_over_limit); get_max_concurrent_orders vale allora solo per gli ordini con un lavoratore (lo controlla GameScene). "deliver_to_warehouse" (stesso giorno): la spunta "Porta al
# deposito" dell'ordine, salvata con lui, così un ordine rimasto senza lavoratore la conserva alla riassegnazione.
const ORDER_KEY_PREFIX := "o"


# Stato della produzione letto da un salvataggio: ordini nel formato attuale, e produzioni sospese. Formati vecchi
# (un record per ricetta, 2026-09-24; record singolo, prima): nessun ordine — il lavoro accumulato diventa una produzione
# sospesa della sua ricetta (il più alto), e le ProduceAction dei save vecchi, senza chiave d'ordine, si ricreano il
# proprio ordine al primo tick (ProduceAction._adopt_legacy_order). Voci non riconosciute scartate.
static func load_production_state(building: Building, raw_progress: Dictionary, raw_suspended: Dictionary, order_counter: int) -> void:
	var orders: Dictionary = {}
	var suspended: Dictionary = {}
	for raw_key in raw_suspended.keys():
		var labor := float(raw_suspended[raw_key])
		if labor > 0.0:
			suspended[String(raw_key)] = labor
	var max_index := 0
	if raw_progress.has("resource_name") and not (raw_progress["resource_name"] is Dictionary):
		_merge_suspended(suspended, String(raw_progress["resource_name"]), float(raw_progress.get("labor_accumulated", 0.0)))
	else:
		for raw_key in raw_progress.keys():
			var record: Variant = raw_progress[raw_key]
			if not (record is Dictionary):
				continue
			var key := String(raw_key)
			if (record as Dictionary).has("resource_name"):
				orders[key] = {
					"resource_name": String(record["resource_name"]),
					"labor_accumulated": float(record.get("labor_accumulated", 0.0)),
					"units_remaining": int(record.get("units_remaining", 0)),
					"worker_id": int(record.get("worker_id", -1)),
					"keep_for_building": bool(record.get("keep_for_building", false)),
					# Save di prima del 2026-10-09: la riassegnazione consegnava sempre al magazzino.
					"deliver_to_warehouse": bool(record.get("deliver_to_warehouse", true)),
				}
				# Ordine riservato a un rito sociale (2026-10-14, RESERVED_FOR_KEY): assente nei save precedenti.
				if String(record.get(RESERVED_FOR_KEY, "")) != "":
					orders[key][RESERVED_FOR_KEY] = String(record[RESERVED_FOR_KEY])
				# Cottura automatica del gestore scorte (2026-10-22, AUTO_COOK_KEY): assente nei save precedenti.
				if bool(record.get(AUTO_COOK_KEY, false)):
					orders[key][AUTO_COOK_KEY] = true
				# Ordine nato dal magazzino (2026-10-23, WAREHOUSE_ORDER_KEY): assente nei save precedenti.
				if String(record.get(WAREHOUSE_ORDER_KEY, "")) != "":
					orders[key][WAREHOUSE_ORDER_KEY] = String(record[WAREHOUSE_ORDER_KEY])
				if key.begins_with(ORDER_KEY_PREFIX) and key.substr(ORDER_KEY_PREFIX.length()).is_valid_int():
					max_index = maxi(max_index, int(key.substr(ORDER_KEY_PREFIX.length())))
			else:
				_merge_suspended(suspended, key, float(record.get("labor_accumulated", 0.0)))
	building.production_progress = orders
	building.production_suspended = suspended
	building.production_order_counter = maxi(order_counter, max_index)


static func _merge_suspended(suspended: Dictionary, resource_name: String, labor: float) -> void:
	if resource_name == "" or labor <= 0.0:
		return
	suspended[resource_name] = maxf(float(suspended.get(resource_name, 0.0)), labor)


# Chiavi degli ordini dell'edificio (ordine di inserimento).
static func get_order_keys(building: Building) -> Array[String]:
	var keys: Array[String] = []
	if building == null:
		return keys
	for key in building.production_progress.keys():
		keys.append(String(key))
	return keys


static func has_order(building: Building, order_key: String) -> bool:
	return building != null and order_key != "" and building.production_progress.has(order_key)


static func get_order_recipe(building: Building, order_key: String) -> String:
	if not has_order(building, order_key):
		return ""
	return String((building.production_progress[order_key] as Dictionary).get("resource_name", ""))


static func get_order_worker_id(building: Building, order_key: String) -> int:
	if not has_order(building, order_key):
		return -1
	return int((building.production_progress[order_key] as Dictionary).get("worker_id", -1))


# Pezzi ancora dovuti dall'ordine (0 se l'ordine non c'è).
static func get_order_units(building: Building, order_key: String) -> int:
	if not has_order(building, order_key):
		return 0
	return int((building.production_progress[order_key] as Dictionary).get("units_remaining", 0))


# Pipottino dell'ordine (riassegnazione di un ordine rimasto senza lavoratore, 2026-10-04).
static func set_order_worker_id(building: Building, order_key: String, worker_id: int) -> void:
	if has_order(building, order_key):
		(building.production_progress[order_key] as Dictionary)["worker_id"] = worker_id


static func set_order_units(building: Building, order_key: String, units: int) -> void:
	if has_order(building, order_key):
		(building.production_progress[order_key] as Dictionary)["units_remaining"] = maxi(units, 0)


# Nuovo ordine di `quantity` pezzi di `resource_name` per il pipottino `worker_id`. "" se l'edificio ha già tutti gli
# ordini (get_max_concurrent_orders). Riparte dall'eventuale produzione sospesa della stessa ricetta.
# `keep_for_building` (2026-10-04, Attrezzeria): i pezzi finiti che sono attrezzi vanno nell'Attrezzeria se c'è posto.
# `deliver_to_warehouse` (2026-10-09): spunta "Porta al deposito" dell'ordine. `allow_over_limit` (2026-10-09, ordini in
# coda, solo con l'idea dell'assegnazione): il tetto è get_max_orders (in lavorazione + in coda) invece di
# get_max_concurrent_orders.
static func create_order(building: Building, resource_name: String, quantity: int, worker_id: int, keep_for_building: bool = false, deliver_to_warehouse: bool = true, allow_over_limit: bool = false) -> String:
	if building == null or resource_name == "":
		return ""
	var limit := get_max_orders(building) if allow_over_limit else get_max_concurrent_orders(building)
	if building.production_progress.size() >= limit:
		return ""
	building.production_order_counter += 1
	var key := "%s%d" % [ORDER_KEY_PREFIX, building.production_order_counter]
	var labor := float(building.production_suspended.get(resource_name, 0.0))
	building.production_suspended.erase(resource_name)
	building.production_progress[key] = {
		"resource_name": resource_name, "labor_accumulated": labor, "units_remaining": maxi(quantity, 1), "worker_id": worker_id,
		"keep_for_building": keep_for_building, "deliver_to_warehouse": deliver_to_warehouse and not keep_for_building,
	}
	return key


# Spunte dell'ordine (2026-10-09): "Porta al deposito" e "Tieni per l'edificio" (esclusive: la seconda vince).
static func get_order_deliver_to_warehouse(building: Building, order_key: String) -> bool:
	if not has_order(building, order_key):
		return true
	return bool((building.production_progress[order_key] as Dictionary).get("deliver_to_warehouse", true))


static func get_order_keep_for_building(building: Building, order_key: String) -> bool:
	if not has_order(building, order_key):
		return false
	return bool((building.production_progress[order_key] as Dictionary).get("keep_for_building", false))


static func set_order_delivery(building: Building, order_key: String, deliver_to_warehouse: bool, keep_for_building: bool) -> void:
	if not has_order(building, order_key):
		return
	var record: Dictionary = building.production_progress[order_key]
	record["keep_for_building"] = keep_for_building
	record["deliver_to_warehouse"] = deliver_to_warehouse and not keep_for_building


# Annulla l'ordine: il lavoro del ciclo interrotto diventa produzione sospesa della sua ricetta (il più alto tra quelli
# già sospesi), poi l'ordine sparisce.
static func cancel_order(building: Building, order_key: String) -> void:
	if not has_order(building, order_key):
		return
	var record: Dictionary = building.production_progress[order_key]
	_merge_suspended(building.production_suspended, String(record.get("resource_name", "")), float(record.get("labor_accumulated", 0.0)))
	building.production_progress.erase(order_key)


# Libera posti annullando gli ordini che nessuno sta più lavorando (non in `claimed_keys`: chiave -> true), quello con
# meno lavoro per primo, finché l'edificio non ha un posto libero. true se c'è posto.
# Ordine riservato (2026-10-14, riti sociali — la cottura del banchetto, SocialRiteService): lo lavora il rito, non una
# Produce Task. Fuori dalla coda dei lavori, dalle righe d'ordine del pannello e mai liberato come "senza lavoratore".
# Il campo si salva con l'ordine (Building.production_progress).
const RESERVED_FOR_KEY := "reserved_for"


static func mark_order_reserved(building: Building, order_key: String, reserved_for: String) -> void:
	if has_order(building, order_key):
		(building.production_progress[order_key] as Dictionary)[RESERVED_FOR_KEY] = reserved_for


static func is_order_reserved(building: Building, order_key: String) -> bool:
	return has_order(building, order_key) and String((building.production_progress[order_key] as Dictionary).get(RESERVED_FOR_KEY, "")) != ""


# Cottura automatica del gestore scorte (2026-10-22, richiesta utente): ordine nato dai giorni di cibo o dalla regola
# "Cuoci la carne lasciata nelle postazioni". Se gli ingredienti vanno persi (carne marcita) l'Inventario lo toglie e libera
# la postazione (WarehouseManagerService._cancel_stuck_auto_cook_orders); gli ordini del giocatore non si toccano. Salvato.
const AUTO_COOK_KEY := "auto_cook"


static func mark_order_auto_cook(building: Building, order_key: String) -> void:
	if has_order(building, order_key):
		(building.production_progress[order_key] as Dictionary)[AUTO_COOK_KEY] = true


static func is_order_auto_cook(building: Building, order_key: String) -> bool:
	return has_order(building, order_key) and bool((building.production_progress[order_key] as Dictionary).get(AUTO_COOK_KEY, false))


# Ordine nato da un ordine del magazzino (2026-10-23, ProductionEvictionService): la chiave del magazzino
# (StockRequestService.ORDER_KEY, la ricetta), così se l'ordine viene scalzato torna in coda come ordine del magazzino.
# Salvato.
const WAREHOUSE_ORDER_KEY := "warehouse_order"


static func mark_order_from_warehouse(building: Building, order_key: String, warehouse_key: String) -> void:
	if has_order(building, order_key) and warehouse_key != "":
		(building.production_progress[order_key] as Dictionary)[WAREHOUSE_ORDER_KEY] = warehouse_key


# "" se l'ordine non viene dal magazzino.
static func get_order_warehouse_key(building: Building, order_key: String) -> String:
	if not has_order(building, order_key):
		return ""
	return String((building.production_progress[order_key] as Dictionary).get(WAREHOUSE_ORDER_KEY, ""))


static func free_slot_from_unclaimed(building: Building, claimed_keys: Dictionary) -> bool:
	if building == null:
		return false
	var capacity := get_max_concurrent_orders(building)
	while building.production_progress.size() >= capacity:
		var evict_key := ""
		var evict_labor := INF
		for key in building.production_progress.keys():
			if claimed_keys.has(String(key)) or is_order_reserved(building, String(key)):
				continue
			var labor := get_labor_accumulated(building, String(key))
			if labor < evict_labor:
				evict_labor = labor
				evict_key = String(key)
		if evict_key == "":
			return false
		cancel_order(building, evict_key)
	return true


# Ricette con almeno un ordine sull'edificio, senza doppioni (ordine di inserimento) — fabbisogno, magazzino, avvisi.
static func get_active_resource_names(building: Building) -> Array[String]:
	var names: Array[String] = []
	if building == null:
		return names
	for record in building.production_progress.values():
		var recipe := String((record as Dictionary).get("resource_name", ""))
		if recipe != "" and not names.has(recipe):
			names.append(recipe)
	return names


static func has_active_production(building: Building) -> bool:
	return building != null and not building.production_progress.is_empty()


# true se almeno un ordine dell'edificio è della ricetta `resource_name`.
static func is_recipe_active(building: Building, resource_name: String) -> bool:
	return get_active_resource_names(building).has(resource_name)


# Pezzi ancora dovuti per la ricetta, sommati su tutti i suoi ordini.
static func get_units_remaining(building: Building, resource_name: String) -> int:
	var units := 0
	for key in get_order_keys(building):
		if get_order_recipe(building, key) == resource_name:
			units += get_order_units(building, key)
	return units


# Cicli ancora dovuti per la ricetta, sommati sui suoi ordini (ciascuno: pezzi dovuti / pezzi per ciclo, per eccesso,
# almeno 1); 1 se la ricetta non ha ordini (il comportamento di prima per un ciclo isolato).
static func get_cycles_due(building: Building, resource_name: String) -> int:
	var recipe_rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	var per_cycle: int = maxi(recipe_rules.recipe_output_quantity, 1) if recipe_rules != null else 1
	var cycles := 0
	for key in get_order_keys(building):
		if get_order_recipe(building, key) != resource_name:
			continue
		cycles += maxi(int(ceil(float(get_order_units(building, key)) / float(per_cycle))), 1)
	return maxi(cycles, 1)


# Avanzamento del ciclo in corso dell'ordine, 0.0..1.0 (lavoro accumulato / richiesto).
static func get_order_cycle_progress(building: Building, order_key: String) -> float:
	var required := get_required_labor(building, get_order_recipe(building, order_key))
	if required <= 0.0:
		return 0.0
	return clampf(get_labor_accumulated(building, order_key) / required, 0.0, 1.0)


# Avanzamento della produzione sospesa della ricetta, 0.0..1.0 (pannello, "Produzione sospesa").
static func get_suspended_progress(building: Building, resource_name: String) -> float:
	var required := get_required_labor(building, resource_name)
	if building == null or required <= 0.0:
		return 0.0
	return clampf(float(building.production_suspended.get(resource_name, 0.0)) / required, 0.0, 1.0)


# Lavoro accumulato sull'ordine (0.0 se l'ordine non c'è).
static func get_labor_accumulated(building: Building, order_key: String) -> float:
	if not has_order(building, order_key):
		return 0.0
	return float((building.production_progress[order_key] as Dictionary).get("labor_accumulated", 0.0))


# Aggiunge `amount` di lavoro all'ordine; no-op se l'ordine non c'è.
static func add_labor(building: Building, order_key: String, amount: float) -> void:
	if not has_order(building, order_key):
		return
	var record: Dictionary = building.production_progress[order_key]
	record["labor_accumulated"] = float(record.get("labor_accumulated", 0.0)) + amount


# Lavoro richiesto per UN ciclo della ricetta di `resource_name` presso `building` =
# recipe_labor × BuildingRules.production_labor_multiplier. 0.0 se la ricetta non è risolvibile.
static func get_required_labor(building: Building, resource_name: String) -> float:
	var recipe_rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	if recipe_rules == null:
		return 0.0
	# Danneggiato (2026-10-10): moltiplicatore a 1 (Building.get_effective_multiplier).
	var multiplier: float = building.get_effective_multiplier(building.rules.production_labor_multiplier) if building != null and building.rules != null else 1.0
	return recipe_rules.recipe_labor * multiplier


# Quantità di `input_name` utilizzabile come ingrediente presso `building`: stored_resources più il buffer di uscita
# della stessa postazione (2026-09-27, vedi INGREDIENTI DAL BUFFER in testa al file).
static func get_input_available(building: Building, input_name: String) -> int:
	if building == null:
		return 0
	var stored_entry: Dictionary = building.stored_resources.get(input_name, {})
	return int(stored_entry.get("quantity", 0)) + int(building.production_output.get(input_name, 0))


# Quanto dell'ingrediente `input_name` coprono, presso `building`, lui stesso e i suoi sostituti (2026-11-15, materiali
# con opzioni — MaterialOptionsService): get_input_available di ogni opzione × il suo valore, in unità di `input_name`.
static func get_input_covered(building: Building, input_name: String) -> float:
	if building == null:
		return 0.0
	var covered := 0.0
	var options := MaterialOptionsService.options_for(input_name)
	for option_name in options.keys():
		covered += float(get_input_available(building, String(option_name))) * float(options[option_name])
	return covered


# Consuma `required` unità dell'ingrediente `input_name`: prima da stored_resources, poi dal buffer di uscita per
# quello che manca (2026-09-27). Il chiamante ha già verificato la disponibilità (get_missing_inputs_for).
static func _consume_input(building: Building, input_name: String, required: int) -> void:
	var from_storage := BuildingStorageService.withdraw_stored(building, input_name, required)
	if from_storage < required:
		withdraw_output(building, input_name, required - from_storage)


# Consuma `required` unità del posto `input_name` (2026-11-15, materiali con opzioni): prima il materiale chiesto, poi i
# sostituti presenti (in ordine di nome), ognuno pesato col suo valore, anche mescolati. Il chiamante ha già verificato
# la copertura (get_missing_inputs_for).
static func _consume_input_options(building: Building, input_name: String, required: int) -> void:
	var own: int = mini(get_input_available(building, input_name), required)
	if own > 0:
		_consume_input(building, input_name, own)
	var remaining := float(required - own)
	if remaining <= 0.0:
		return
	var substitutes: Array[String] = MaterialOptionsService.option_names(input_name)
	substitutes.erase(input_name)
	substitutes.sort()
	for substitute_name in substitutes:
		if remaining <= 0.0001:
			break
		var units: int = mini(get_input_available(building, substitute_name),
			MaterialOptionsService.units_needed(input_name, substitute_name, remaining))
		if units <= 0:
			continue
		_consume_input(building, substitute_name, units)
		remaining -= float(units) * float(MaterialOptionsService.options_for(input_name)[substitute_name])


# Materiali mancanti per UN ciclo della ricetta di `resource_name`: recipe_inputs meno quanto è già disponibile
# (stored_resources più buffer di uscita, get_input_available) — {resource_name: missing_quantity}, stessa forma di
# BuildAction.get_missing_materials. Vuoto = nulla manca.
static func get_missing_inputs_for(building: Building, resource_name: String) -> Dictionary:
	var missing: Dictionary = {}
	if building == null:
		return missing
	var recipe_rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	if recipe_rules == null:
		return missing
	for input_name in recipe_rules.recipe_inputs.keys():
		var required: int = int(recipe_rules.recipe_inputs[input_name])
		if required <= 0:
			continue
		# Materiali con opzioni (2026-11-15): contano anche i sostituti presenti (get_input_covered).
		var missing_quantity: int = maxi(ceili(float(required) - get_input_covered(building, String(input_name)) - 0.0001), 0)
		if missing_quantity > 0:
			missing[String(input_name)] = missing_quantity
	return missing


# Materiali mancanti per l'ORDINE INTERO di ogni ricetta in corso (2026-09-26: recipe_inputs × get_cycles_due;
# prima un solo ciclo), insieme: il fabbisogno di un input condiviso da più ricette è la SOMMA, confrontata con lo storage
# (condiviso anch'esso). Vuoto se nessuna produzione è in corso o nulla manca. Usato da
# BuildingStorageService (quanto accettare) e dal pannello (cosa manca).
static func get_missing_inputs(building: Building) -> Dictionary:
	return get_missing_inputs_for_recipes(building, get_active_resource_names(building))


# Come get_missing_inputs, ma solo per le ricette in `recipe_names` (2026-09-24 — il pannello mostra
# il fabbisogno delle sole produzioni con una Task che ci lavora, non di quelle sospese).
static func get_missing_inputs_for_recipes(building: Building, recipe_names: Array[String]) -> Dictionary:
	var missing: Dictionary = {}
	if building == null:
		return missing
	var required_totals: Dictionary = {}
	for active_name in recipe_names:
		var recipe_rules := CaloricCalculator.get_caloric_source_rules(String(active_name))
		if recipe_rules == null:
			continue
		var cycles := get_cycles_due(building, String(active_name))
		for input_name in recipe_rules.recipe_inputs.keys():
			var required: int = int(recipe_rules.recipe_inputs[input_name]) * cycles
			if required > 0:
				required_totals[String(input_name)] = int(required_totals.get(String(input_name), 0)) + required
	# Disponibile = storage più buffer di uscita (2026-09-27, get_input_available).
	# Materiali con opzioni (2026-11-15): contano anche i sostituti presenti (get_input_covered).
	for input_name in required_totals.keys():
		var missing_quantity: int = maxi(ceili(float(required_totals[input_name]) - get_input_covered(building, String(input_name)) - 0.0001), 0)
		if missing_quantity > 0:
			missing[input_name] = missing_quantity
	return missing


# Unità di `input_name` presso `building` non impegnate dagli ordini già sull'edificio (2026-10-20, regola della carne
# lasciata nelle postazioni): get_input_available meno recipe_inputs × get_cycles_due di ogni ricetta con ordini. Mai
# sotto 0.
static func get_free_input(building: Building, input_name: String) -> int:
	if building == null:
		return 0
	var committed := 0
	for active_name in get_active_resource_names(building):
		var recipe_rules := CaloricCalculator.get_caloric_source_rules(active_name)
		if recipe_rules == null:
			continue
		committed += int(recipe_rules.recipe_inputs.get(input_name, 0)) * get_cycles_due(building, active_name)
	return maxi(get_input_available(building, input_name) - committed, 0)


# --- Combustibile (2026-09-24, richiesta utente) ---
# Una ricetta con recipe_fuel_required > 0 richiede, oltre ai materiali, un valore combustibile pari a
# recipe_fuel_required × BuildingRules.production_fuel_multiplier. Lo si copre con le risorse in
# building.stored_resources che hanno fuel_value > 0: quantità × fuel_value sommate. Le unità che la
# stessa ricetta usa come MATERIALE (es. lo stick della lancia di legno) non contano come
# combustibile: vengono riservate prima (reserved_inputs), così una risorsa non è mai contata due
# volte. Al completamento il combustibile si consuma a unità intere (per difetto mai: si arrotonda
# per eccesso), decrementando la quantità esatta — vedi _consume_fuel.

const FUEL_EPSILON: float = 0.0001


# Valore combustibile richiesto da UN ciclo della ricetta di `resource_name` presso `building`.
static func get_required_fuel(building: Building, resource_name: String) -> float:
	var recipe_rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	if recipe_rules == null or recipe_rules.recipe_fuel_required <= 0.0:
		return 0.0
	# Danneggiato (2026-10-10): moltiplicatore a 1 (Building.get_effective_multiplier).
	var multiplier: float = building.get_effective_multiplier(building.rules.production_fuel_multiplier) if building != null and building.rules != null else 1.0
	return recipe_rules.recipe_fuel_required * multiplier


# fuel_value di UNA unità di `resource_name` (0.0 = non combustibile o risorsa sconosciuta).
static func get_fuel_value(resource_name: String) -> float:
	var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	return rules.fuel_value if rules != null else 0.0


# Valore combustibile disponibile nello storage, escluse le unità riservate come materiali
# (`reserved_inputs`: {resource_name: quantità}).
static func get_available_fuel(building: Building, reserved_inputs: Dictionary = {}) -> float:
	if building == null:
		return 0.0
	var available := 0.0
	for stored_name in building.stored_resources.keys():
		var fuel_value := get_fuel_value(String(stored_name))
		if fuel_value <= 0.0:
			continue
		var stored_entry: Dictionary = building.stored_resources[stored_name]
		var usable: int = max(int(stored_entry.get("quantity", 0)) - int(reserved_inputs.get(stored_name, 0)), 0)
		available += float(usable) * fuel_value
	return available


# Combustibile mancante per UN ciclo della ricetta di `resource_name` (0.0 = coperto o non richiesto).
static func get_missing_fuel_for(building: Building, resource_name: String) -> float:
	var required := get_required_fuel(building, resource_name)
	if required <= 0.0:
		return 0.0
	var recipe_rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	var missing := required - get_available_fuel(building, recipe_rules.recipe_inputs)
	return missing if missing > FUEL_EPSILON else 0.0


# Combustibile mancante per UN ciclo di OGNI ricetta in corso, insieme (fabbisogni sommati, materiali
# di tutte le ricette in corso riservati) — stessa logica aggregata di get_missing_inputs. Usato da
# BuildingStorageService (quanto accettare) e dal pannello.
static func get_missing_fuel(building: Building) -> float:
	return get_missing_fuel_for_recipes(building, get_active_resource_names(building))


# Come get_missing_fuel, ma solo per le ricette in `recipe_names` (2026-09-24, vedi
# get_missing_inputs_for_recipes).
static func get_missing_fuel_for_recipes(building: Building, recipe_names: Array[String]) -> float:
	if building == null:
		return 0.0
	var required := 0.0
	var reserved: Dictionary = {}
	for active_name in recipe_names:
		# Ordine intero (2026-09-26): combustibile e materiali riservati × cicli ancora dovuti.
		var cycles := get_cycles_due(building, String(active_name))
		required += get_required_fuel(building, String(active_name)) * cycles
		var recipe_rules := CaloricCalculator.get_caloric_source_rules(String(active_name))
		if recipe_rules == null:
			continue
		for input_name in recipe_rules.recipe_inputs.keys():
			reserved[input_name] = int(reserved.get(input_name, 0)) + int(recipe_rules.recipe_inputs[input_name]) * cycles
	if required <= 0.0:
		return 0.0
	var missing := required - get_available_fuel(building, reserved)
	return missing if missing > FUEL_EPSILON else 0.0


# true se almeno una ricetta in corso richiede combustibile.
static func requires_fuel(building: Building) -> bool:
	for active_name in get_active_resource_names(building):
		if get_required_fuel(building, active_name) > 0.0:
			return true
	return false


# true se `resource_name` serve alle produzioni in corso: materiale di una ricetta, oppure
# combustibile (fuel_value > 0) quando almeno una ricetta ne richiede. In quel caso
# BuildingStorageService la accetta solo fino a get_production_demand, come un cantiere.
static func is_production_demand(building: Building, resource_name: String) -> bool:
	if is_active_recipe_input(building, resource_name):
		return true
	return get_fuel_value(resource_name) > 0.0 and requires_fuel(building)


# Unità di `resource_name` che mancano alle produzioni in corso: materiale mancante + unità intere
# necessarie a coprire il combustibile mancante (se è un combustibile). 0 = nulla da accettare.
static func get_production_demand(building: Building, resource_name: String) -> int:
	var missing_inputs := get_missing_inputs(building)
	var demand: int = int(missing_inputs.get(resource_name, 0))
	# Materiali con opzioni (2026-11-15): un sostituto copre il posto che manca, nelle sue unità.
	if demand == 0:
		var slot := MaterialOptionsService.slot_for(missing_inputs, resource_name)
		if slot != "":
			demand = MaterialOptionsService.units_needed(slot, resource_name, float(missing_inputs[slot]))
	var fuel_value := get_fuel_value(resource_name)
	if fuel_value > 0.0:
		var missing_fuel := get_missing_fuel(building)
		if missing_fuel > 0.0:
			demand += int(ceil(missing_fuel / fuel_value - FUEL_EPSILON))
	return demand


# Brucia combustibile dallo storage fino a coprire `required`: prima le risorse con fuel_value più
# alto (meno unità consumate), a parità in ordine di nome; unità intere, decremento esatto via
# BuildingStorageService.withdraw_stored (la voce sparisce solo se arriva a 0). Chiamata DOPO il
# prelievo dei materiali della ricetta, così non tocca le unità appena consumate come materiale.
# Pubblica (2026-10-22): la usa anche il riscaldamento delle case (HouseHeatingService), stessa regola del focolare.
# Restituisce il combustibile bruciato davvero (pezzi interi: può superare `required`; l'anticipo delle case lo tiene,
# HouseHeatingService.spend_fuel).
static func consume_fuel(building: Building, required: float) -> float:
	return _consume_fuel(building, required)


static func _consume_fuel(building: Building, required: float) -> float:
	if required <= 0.0:
		return 0.0
	var fuel_names: Array[String] = []
	for stored_name in building.stored_resources.keys():
		if get_fuel_value(String(stored_name)) > 0.0:
			fuel_names.append(String(stored_name))
	fuel_names.sort_custom(func(a: String, b: String) -> bool:
		var value_a := get_fuel_value(a)
		var value_b := get_fuel_value(b)
		return value_a > value_b if value_a != value_b else a < b
	)
	var remaining := required
	for fuel_name in fuel_names:
		if remaining <= FUEL_EPSILON:
			break
		var fuel_value := get_fuel_value(fuel_name)
		var stored_entry: Dictionary = building.stored_resources.get(fuel_name, {})
		var units: int = mini(int(stored_entry.get("quantity", 0)), int(ceil(remaining / fuel_value - FUEL_EPSILON)))
		if units <= 0:
			continue
		var burned := BuildingStorageService.withdraw_stored(building, fuel_name, units)
		remaining -= float(burned) * fuel_value
	return required - remaining


# true se `resource_name` è un ingrediente (recipe_inputs) di almeno una ricetta producibile presso `building`
# (get_producible_resources, in corso o no) — 2026-09-27, storage riservato alla produzione e preferenza di scarico
# della macellazione. Il combustibile non conta qui: vedi is_recipe_material.
static func is_recipe_input_of(building: Building, resource_name: String) -> bool:
	for recipe_name in get_producible_resources(building):
		var recipe_rules := CaloricCalculator.get_caloric_source_rules(recipe_name)
		if recipe_rules != null and MaterialOptionsService.slot_for(recipe_rules.recipe_inputs, resource_name) != "":
			return true
	return false


# true se `resource_name` serve alle ricette di `building`: ingrediente di una ricetta producibile, oppure
# combustibile (fuel_value > 0) se almeno una di quelle ricette ne richiede (2026-09-27 — BuildingRules.
# storage_accepts_recipe_materials_only, letto da BuildingStorageService).
static func is_recipe_material(building: Building, resource_name: String) -> bool:
	var is_fuel := get_fuel_value(resource_name) > 0.0
	for recipe_name in get_producible_resources(building):
		var recipe_rules := CaloricCalculator.get_caloric_source_rules(recipe_name)
		if recipe_rules == null:
			continue
		# Materiali con opzioni (2026-11-15): anche un sostituto di un ingrediente.
		if MaterialOptionsService.slot_for(recipe_rules.recipe_inputs, resource_name) != "":
			return true
		if is_fuel and recipe_rules.recipe_fuel_required > 0.0:
			return true
	return false


# true se `input_name` è un materiale di almeno una ricetta in corso — letto da
# BuildingStorageService per decidere se applicare il vincolo "quantità esatta mancante".
static func is_active_recipe_input(building: Building, input_name: String) -> bool:
	if building == null:
		return false
	for active_name in get_active_resource_names(building):
		var recipe_rules := CaloricCalculator.get_caloric_source_rules(active_name)
		# Materiali con opzioni (2026-11-15): anche un sostituto di un ingrediente.
		if recipe_rules != null and MaterialOptionsService.slot_for(recipe_rules.recipe_inputs, input_name) != "":
			return true
	return false


# Ordini di produzione attivi insieme sull'edificio (BuildingRules.production_concurrent_orders, minimo 1) —
# 2026-09-24, richiesta utente (rinominata da get_max_concurrent_orders il 2026-10-03). Chi conta le Task assegnate è il
# chiamante (GameScene: questo layer non vede individui/Task); qui solo il confronto, così pannello e assegnazione usano
# la stessa regola.
static func get_max_concurrent_orders(building: Building) -> int:
	if building == null or building.rules == null:
		return 1
	return max(building.rules.production_concurrent_orders, 1)


# true se l'edificio non accetta un altro ordine (rinominata da is_production_queue_full il 2026-10-03):
# `assigned_count` (Task già assegnate, attive o sospese nella coda dell'individuo, anche con l'individuo non ancora
# arrivato) ha raggiunto get_max_concurrent_orders.
static func has_max_concurrent_orders(building: Building, assigned_count: int) -> bool:
	return assigned_count >= get_max_concurrent_orders(building)


# Ordini in tutto sull'edificio, in lavorazione più in coda senza lavoratore (BuildingRules.production_max_orders,
# 2026-10-09): mai meno di get_max_concurrent_orders; non impostato (0) = get_max_concurrent_orders, nessuna coda in più.
# Vale solo con l'idea dell'assegnazione (ordini in coda): senza, il tetto resta get_max_concurrent_orders.
static func get_max_orders(building: Building) -> int:
	var concurrent := get_max_concurrent_orders(building)
	if building == null or building.rules == null:
		return concurrent
	return maxi(building.rules.production_max_orders, concurrent)


# true se l'edificio ha già get_max_orders ordini (2026-10-09, coda dell'edificio piena).
static func has_max_orders(building: Building) -> bool:
	return building != null and building.production_progress.size() >= get_max_orders(building)


# Pezzi ordinabili con un solo comando (BuildingRules.production_max_quantity, minimo 1).
static func get_max_order_quantity(building: Building) -> int:
	if building == null or building.rules == null:
		return 1
	# Danneggiato (2026-10-10): a metà, solo per gli ordini nuovi o modificati (quelli già creati finiscono così).
	return building.get_effective_capacity(max(building.rules.production_max_quantity, 1))


# Capienza del buffer di uscita, in pezzi (BuildingRules.production_output_slots).
static func get_output_capacity(building: Building) -> int:
	if building == null or building.rules == null:
		return 0
	# Danneggiato (2026-10-10): a metà; quello che c'è già resta, le nuove entrate si fermano (uscita piena).
	return building.get_effective_capacity(max(building.rules.production_output_slots, 0))


# Pezzi attualmente nel buffer di uscita (somma di tutte le risorse).
static func get_output_used(building: Building) -> int:
	if building == null:
		return 0
	var used := 0
	for output_name in building.production_output.keys():
		used += int(building.production_output[output_name])
	return used


# true se il buffer di uscita può ricevere un ciclo intero della ricetta di `resource_name`
# (recipe_output_quantity pezzi). false = buffer pieno: il ciclo non avanza né si completa finché
# non viene svuotato (Retrieve, o travaso nello storage).
static func has_output_room(building: Building, resource_name: String) -> bool:
	var recipe_rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	if recipe_rules == null:
		return false
	return get_output_used(building) + max(recipe_rules.recipe_output_quantity, 0) <= get_output_capacity(building)


# true se il buffer (condiviso) non ha posto per un ciclo di almeno una ricetta in corso — letto da
# BuildingInfoPanel per l'avviso.
static func is_output_blocking(building: Building) -> bool:
	for active_name in get_active_resource_names(building):
		if not has_output_room(building, active_name):
			return true
	return false


# true se il buffer di uscita impedisce di avviare un ordine nuovo: almeno una ricetta che l'edificio sa fare non ci starebbe
# per un ciclo intero (has_output_room falso — la stessa condizione che spegne il suo pulsante nel pannello). 2026-10-17:
# letto da OutputJobProvider per la consegna dei Prodotti finiti anche senza un ordine attivo.
static func blocks_new_orders(building: Building) -> bool:
	for recipe_name in get_producible_resources(building):
		if not has_output_room(building, recipe_name):
			return true
	return false


# Travasa il buffer di uscita nello storage normale dell'edificio, per quanto c'è posto
# (BuildingStorageService.store: slot, filtri di categoria). Il prodotto entra a decay_fraction 0.0.
# No-op per un edificio senza storage o con buffer vuoto (il buffer resta pieno finché non lo si svuota). Chiamata al completamento di un ciclo, dopo ogni prelievo (BuildingStorageService.
# withdraw) e una volta al giorno (WorldTimeService), così il buffer si svuota appena si libera spazio.
# No-op anche con BuildingRules.production_output_to_storage false (2026-09-27, campfire con storage: il prodotto
# resta nel buffer, che resta il tetto della produzione).
static func flush_output_to_storage(building: Building) -> void:
	if building == null or building.production_output.is_empty() or BuildingStorageService.get_capacity(building) <= 0:
		return
	if building.rules != null and not building.rules.production_output_to_storage:
		return
	var emptied: Array[String] = []
	for output_name in building.production_output.keys():
		var quantity: int = int(building.production_output[output_name])
		var stored := BuildingStorageService.store(building, String(output_name), quantity, 0.0)
		if stored >= quantity:
			emptied.append(String(output_name))
		elif stored > 0:
			building.production_output[output_name] = quantity - stored
	for output_name in emptied:
		building.production_output.erase(output_name)


# Preleva fino a `quantity_requested` pezzi di `resource_name` dal buffer di uscita. Ritorna quanto
# è stato prelevato davvero; la voce sparisce quando arriva a 0. Usata da BuildingStorageService.
# withdraw (il buffer è una normale sorgente per Retrieve/Transport).
static func withdraw_output(building: Building, resource_name: String, quantity_requested: int) -> int:
	if building == null or quantity_requested <= 0:
		return 0
	var current: int = int(building.production_output.get(resource_name, 0))
	var withdrawn: int = min(quantity_requested, current)
	if withdrawn <= 0:
		return 0
	if current - withdrawn <= 0:
		building.production_output.erase(resource_name)
	else:
		building.production_output[resource_name] = current - withdrawn
	return withdrawn


# Conclude UN ciclo della ricetta `active_name`: consuma la quantità ESATTA di ogni input (decremento
# via BuildingStorageService.withdraw — la voce sparisce solo se arriva a 0, a differenza del
# consumo della Build che cancella l'intera voce), aggiunge recipe_output_quantity della risorsa
# prodotta al buffer di uscita (Building.production_output), rimuove SOLO il record di questa
# ricetta (gli altri restano intatti) e prova il travaso nello storage. Ritorna la quantità prodotta
# (0 se non c'era nulla da concludere: nessun record per la ricetta, ricetta irrisolvibile, materiali
# insufficienti per QUESTA ricetta, combustibile non coperto o buffer pieno — mai un consumo
# parziale). Il combustibile si brucia dopo i materiali (_consume_fuel).
# Ordini separati (2026-10-04): conclude un ciclo dell'ORDINE `order_key` (la ricetta è quella dell'ordine).
static func complete_production(building: Building, order_key: String) -> int:
	if not has_order(building, order_key):
		return 0
	var active_name := get_order_recipe(building, order_key)
	var recipe_rules := CaloricCalculator.get_caloric_source_rules(active_name)
	if recipe_rules == null or not get_missing_inputs_for(building, active_name).is_empty() or not has_output_room(building, active_name):
		return 0
	# Combustibile (2026-09-24): senza copertura completa nessun consumo, come per i materiali.
	if get_missing_fuel_for(building, active_name) > 0.0:
		return 0
	for input_name in recipe_rules.recipe_inputs.keys():
		var required: int = int(recipe_rules.recipe_inputs[input_name])
		if required > 0:
			# Prima lo storage, poi il buffer di uscita della stessa postazione (2026-09-27, _consume_input); anche i
			# sostituti (2026-11-15, _consume_input_options).
			_consume_input_options(building, String(input_name), required)
	_consume_fuel(building, get_required_fuel(building, active_name))

	var produced: int = max(recipe_rules.recipe_output_quantity, 0)
	# "Tieni per l'edificio" (2026-10-04, Attrezzeria): ogni pezzo che è un attrezzo va nell'Attrezzeria se c'è posto,
	# controllato a pezzo; gli altri seguono la strada normale (prodotti finiti, poi travaso).
	var to_output := produced
	if bool((building.production_progress[order_key] as Dictionary).get("keep_for_building", false)):
		var new_piece := ToolInstance.create(ToolInstance.get_max_uses(active_name))
		while to_output > 0 and BuildingToolkitService.add_unit(building, active_name, new_piece):
			to_output -= 1
	if to_output > 0:
		building.production_output[active_name] = int(building.production_output.get(active_name, 0)) + to_output
	# Ordine intero (2026-09-26): il record resta, con lavoro azzerato, finché ci sono pezzi dovuti; sparisce
	# solo a ordine concluso (o se nessuna Task lo reclamava: units_remaining 0, il comportamento di prima).
	# Ordini separati (2026-10-04): l'ordine resta, con lavoro azzerato, finché ha pezzi dovuti; poi sparisce.
	var units_left := get_order_units(building, order_key) - produced
	if units_left > 0:
		var record: Dictionary = building.production_progress[order_key]
		record["labor_accumulated"] = 0.0
		record["units_remaining"] = units_left
	else:
		building.production_progress.erase(order_key)
	flush_output_to_storage(building)
	return produced
