class_name RetrieveAction
extends Action

# Operazione simmetrica di UnloadAction ramo RESOURCE, ma in PRELIEVO invece che in deposito
# (2026-09-12, richiesta utente) — preleva una quantità di resource_name da target_building.
# stored_resources tramite BuildingStorageService.withdraw() (nuovo, vedi lì), invece di raccoglierla
# da terreno sparso come PickUpAction (TerrainScatteredResourceService). Pensata per due usi: (1)
# prelevare da un magazzino per portare merce altrove, (2) recuperare materiale già consegnato a un
# cantiere ABORTITO (target_building con is_complete == false) — per questo BuildingStorageService.
# withdraw() non ha alcun guard is_complete/is_demolished, a differenza di store()/can_accept()/
# get_max_depositable() usati per il DEPOSITO.
#
# Bersaglio TEMPORALE come PickUpAction/ThinkAction (un accumulatore _elapsed confrontato con
# _duration, stesso schema esatto — vedi get_stamina_delta/is_complete sotto), con target_building
# che identifica DOVE prelevare (non un movimento: l'individuo deve già essere lì, garantito da un
# WalkAction precedente nella stessa Task, stesso principio già seguito da UnloadAction/PickUpAction).
#
# NESSUN side-effect automatico tipo "cerca dove scaricare" (2026-09-12, richiesta utente, DEVIAZIONE
# deliberata da PickUpAction.on_complete, che scrive SEMPRE context["pending_warehouse_search"] dopo
# una raccolta riuscita) — chi costruisce la Task decide esplicitamente il prossimo step (Walk verso
# la destinazione, Unload lì), questa Action si limita a prelevare e basta.

# Costo stamina TOTALE = questo × spazio_prelevato — STESSO valore/STESSA formula di
# PickUpAction.STAMINA_COST_PER_SPACE_UNIT (richiesta esplicita utente: "verifica la formula esatta
# in PickUpAction e replicala identica, non inventare un nuovo coefficiente"). Costante SEPARATA
# (non condivisa/importata), stesso principio già seguito ovunque nel progetto: nessuna costante
# condivisa tra Action diverse.
const STAMINA_COST_PER_SPACE_UNIT: float = 2.0


# Emesso da on_complete() SOLO quando un prelievo reale è avvenuto (_quantity_to_retrieve > 0 E
# BuildingStorageService.withdraw ha davvero restituito qualcosa) — stesso principio di
# disaccoppiamento di PickUpAction.resource_collected/UnloadAction.resource_deposited: questa classe
# non conosce MicroCellRenderer/BuildingInfoPanel/GameScene, si limita a segnalare "ho prelevato
# `quantity` unità di `resource_name` da `building`", chi crea la Task decide se/come rinfrescare il
# disegno (es. la griglia di stoccaggio del pannello edificio, stesso consumatore di
# resource_deposited).
signal resource_retrieved(resource_name: String, building: Building, quantity: int)


# CONSEGNA AL MAGAZZINO DOPO LA PRODUZIONE (2026-09-26, richiesta utente — terzo step di produce.tres: Walk ->
# Produce -> Retrieve sullo stesso edificio). Con deliver_to_warehouse = true lo step:
#   - parte a ordine finito (è dopo ProduceAction, che si completa solo a ordine intero) e preleva SOLO la risorsa
#     prodotta, fino ai pezzi prodotti dall'ordine (context[CONTEXT_PRODUCED_COUNT], scritto da
#     ProduceAction.on_complete), SOLO dai Prodotti finiti, mai dal magazzino dell'edificio (2026-10-08,
#     BuildingStorageService.withdraw_auto: il magazzino è riservato agli ingredienti delle ricette);
#   - NON richiede lo zaino vuoto: basta che la varietà possa entrare (MAX_CARRIED_VARIETIES) e lo spazio libero;
#   - prima di prelevare verifica che un magazzino (WarehouseSelectionService.find_best, edificio di produzione
#     escluso) possa ricevere tutto quanto si trasporterà di quella risorsa: se non c'è, non preleva nulla e il
#     prodotto resta nel buffer;
#   - dopo il prelievo scrive context["pending_warehouse_search"] (stessa catena della raccolta: Walk + Unload
#     accodati da HumanIndividualActionService._handle_pending_warehouse_search) con l'edificio di produzione
#     tra gli esclusi, così il viaggio non torna verso sé stesso;
#   - è opzionale: context[CONTEXT_DELIVER_TO_WAREHOUSE] = false (spunta "Consegna al magazzino" del pannello di
#     produzione) lo rende uno step vuoto, completato subito.
const CONTEXT_DELIVER_TO_WAREHOUSE := "production_deliver_to_warehouse"
const CONTEXT_PRODUCED_COUNT := "production_produced_count"
# Modalità "cintura" col pezzo più pieno (2026-10-24, munizioni per la caccia — ToolFetchService.start_fetch): true = esce
# l'unità con più usi rimasti invece della più consumata (BuildingStorageService.withdraw_tool_units, fullest_first).
const CONTEXT_EQUIP_FULLEST := "equip_fullest"

var target_building: Building = null
var resource_name: String = ""
# Quantità RICHIESTA (2026-09-12, richiesta utente) — NON garantita: se target_building non ne ha
# abbastanza (o lo zaino dell'individuo non ha spazio sufficiente), _quantity_to_retrieve sotto
# risulta minore. Il chiamante non deve mai assumere che l'individuo torni con esattamente questa
# quantità in spalla.
var quantity_requested: int = 0

# Quantità che questo step preleverà davvero — risolta in activate() (mai ricalcolata dopo), stesso
# principio esatto di PickUpAction._quantity_to_collect. 0 = niente da prelevare (building senza
# quella risorsa, zaino già occupato da un'altra risorsa, o quantity_requested <= 0) — stesso
# significato di "azione immediatamente completa" già richiesto per PickUpAction.
var _quantity_to_retrieve: int = 0

# Stesso schema esatto di PickUpAction._duration/_total_stamina_cost/_elapsed — vedi lì per il
# perché (ThinkAction generalizzato a un costo/tasso non costante, ma dipendente dallo spazio
# prelevato invece che una costante di classe).
var _duration: float = 0.0
var _total_stamina_cost: float = 0.0
var _elapsed: float = 0.0

# Guardia persistenza — STESSO principio/STESSO motivo di PickUpAction._restored_from_save: senza
# questa guardia, un salvataggio a metà prelievo perderebbe silenziosamente _elapsed (progresso già
# maturato) al reload, dato che GameLoadService richiama SEMPRE activate() sullo step corrente subito
# dopo la deserializzazione.
var _restored_from_save: bool = false


# Modalità "cintura" (2026-09-25, richiesta utente — prendi un attrezzo dal magazzino dal pannello
# individuo): se >= 0, lo step preleva UNA unità dell'attrezzo e la mette direttamente in questo slot
# della cintura (o nel primo libero, se nel frattempo è stato occupato), senza passare dallo zaino e
# senza l'assunzione "zaino vuoto" del prelievo normale. -1 (default) = prelievo normale nello zaino.
# Persistito (get_save_data, letto da TaskPersistenceService._build_step).
var equip_slot_index: int = -1
# Modalità "consegna al magazzino dopo la produzione" (vedi CONSEGNA AL MAGAZZINO in testa al file).
var deliver_to_warehouse: bool = false
# Prelievo di rifornimento di un cantiere (2026-09-29, MaterialSupplyService): se a fine step nello zaino non è
# arrivato nulla di resource_name, scrive context[MaterialSupplyService.CONTEXT_SUPPLY_FAILED] (protezione dai loop).
# Persistito (get_save_data, letto da TaskPersistenceService._build_step).
var material_supply: bool = false
# Cantiere rifornito da questo prelievo: a prelievo riuscito (almeno un'unità) il suo is_awaiting_material torna
# false, così il pannello non mostra "in attesa" mentre il pipottino porta il materiale. Persistito per id.
var supply_target_building: Building = null
# Carico misto (2026-12-12, richiesta utente — consegna a mercanti e banda, MerchantTradeJobProvider): lo zaino può già
# contenere altro; basta che la varietà entri (MAX_CARRIED_VARIETIES) e lo spazio libero. Persistito.
var mixed_load: bool = false
# Ultimo prelievo di un carico da consegnare (2026-12-12, richiesta utente — log [TRIBUTO]: portatori partiti a mani vuote
# verso la banda): se dopo il prelievo addosso non c'è nessuna delle voci di context[CONTEXT_LOAD_NAMES], la Task finisce
# (CONTEXT_PENDING_TASK_ABORT) invece di proseguire. Persistito.
var abort_if_load_empty: bool = false
const CONTEXT_LOAD_NAMES := "retrieve_load_names"


func _init(p_target_building: Building, p_resource_name: String, p_quantity_requested: int, p_equip_slot_index: int = -1, p_deliver_to_warehouse: bool = false, p_material_supply: bool = false, p_supply_target_building: Building = null, p_mixed_load: bool = false) -> void:
	mixed_load = p_mixed_load
	target_building = p_target_building
	resource_name = p_resource_name
	quantity_requested = p_quantity_requested
	equip_slot_index = p_equip_slot_index
	deliver_to_warehouse = p_deliver_to_warehouse
	material_supply = p_material_supply
	supply_target_building = p_supply_target_building
	target = null
	# INFANT non può eseguire questa Action (2026-09-12, richiesta utente — collegamento AgeBand.
	# INFANT al gameplay, vedi Action.disallowed_age_bands). CHILD aggiunto 2026-09-13 (richiesta
	# utente).
	disallowed_age_bands = [HumanTypes.AgeBand.INFANT, HumanTypes.AgeBand.CHILD]


# Risolve UNA VOLTA (mai più ricalcolato dopo, stesso principio di PickUpAction.activate) quanto
# verrà prelevato — STESSA identica formula di PickUpAction, con l'unica differenza della fonte
# "disponibile" (target_building.stored_resources invece di TerrainScatteredResourceService):
#   spazio_libero  = max_carry_capacity - individual.get_carried_space() (somma di quantity ×
#                    space_per_unit di ogni varietà già trasportata)
#   disponibile    = target_building.stored_resources.get(resource_name, {}).get("quantity", 0)
#   quantità       = min(quantity_requested, floor(spazio_libero / space_per_unit), disponibile)
#   spazio_prelevato = quantità × space_per_unit
# Stessa assunzione esplicita di PickUpAction: l'individuo arriva con lo zaino vuoto
# (carried_resources vuoto) — se non è così, quantità resta 0 (nessuna azione), nessuna gestione mista di due
# risorse diverse in questo step.
func activate(individual: Variant, context: Dictionary) -> void:
	super(individual, context)
	if _restored_from_save:
		return

	_activate_body(individual, context)


func _activate_body(individual: Variant, context: Dictionary) -> void:
	var free_space: float = individual.max_carry_capacity - individual.get_carried_space()

	if deliver_to_warehouse:
		_activate_delivery(individual, context, free_space)
		return

	if equip_slot_index >= 0:
		_activate_equip(individual)
		return

	var resource_rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	var space_per_unit: float = resource_rules.space_per_unit if resource_rules != null else 0.0

	var available: int = 0
	if mixed_load:
		# Consegna a mercanti e banda (2026-12-13, ShippingCrateService): dalla cassa della carovana in questo edificio.
		available = ShippingCrateService.quantity_in(target_building, int(context.get(MerchantVisitService.CONTEXT_PARTY_ID, -1)), resource_name)
	elif target_building != null:
		# Include il buffer di uscita della produzione (2026-09-23): BuildingStorageService.withdraw
		# preleva da entrambi. Rifornimento automatico (2026-10-08): da una workstation solo i Prodotti finiti.
		available = BuildingStorageService.get_auto_available_quantity(target_building, resource_name) if _is_automatic() \
			else BuildingStorageService.get_available_quantity(target_building, resource_name)

	_quantity_to_retrieve = 0
	var backpack_ok: bool = individual.can_carry_variety(resource_name) if mixed_load else individual.carried_resources.is_empty()
	if backpack_ok and space_per_unit > 0.0:
		_quantity_to_retrieve = max(0, min(quantity_requested, min(int(floor(free_space / space_per_unit + FoodSelectionService.UNIT_FIT_EPSILON)), available)))

	var space_retrieved: float = float(_quantity_to_retrieve) * space_per_unit
	_duration = 0.0
	_total_stamina_cost = 0.0
	if _quantity_to_retrieve > 0 and individual.max_carry_capacity > 0.0:
		_duration = space_retrieved / individual.max_carry_capacity
		_total_stamina_cost = STAMINA_COST_PER_SPACE_UNIT * space_retrieved
	_elapsed = 0.0


# Modalità "cintura": una sola unità, se il magazzino ce l'ha e se c'è uno slot in cui può entrare
# (HumanIndividual.find_slot_for_direct_equip). Durata e stamina con la stessa formula del prelievo
# normale, sullo spazio di quell'unità.
# Consegna dopo la produzione: pezzi da prelevare = min(prodotti dall'ordine, disponibili, quanti ne entrano),
# solo se la varietà può entrare nello zaino e un magazzino può riceverli; altrimenti 0 (niente prelievo, tutto
# resta nell'edificio).
func _activate_delivery(individual: Variant, context: Dictionary, free_space: float) -> void:
	_quantity_to_retrieve = 0
	_duration = 0.0
	_total_stamina_cost = 0.0
	_elapsed = 0.0
	if target_building == null or not bool(context.get(CONTEXT_DELIVER_TO_WAREHOUSE, true)):
		return
	var resource_rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	var space_per_unit: float = resource_rules.space_per_unit if resource_rules != null else 0.0
	if space_per_unit <= 0.0 or not individual.can_carry_variety(resource_name):
		return
	var wanted: int = int(context.get(CONTEXT_PRODUCED_COUNT, quantity_requested))
	# Solo dai Prodotti finiti, mai dal magazzino dell'edificio (2026-10-08, BuildingStorageService.withdraw_auto).
	var available: int = BuildingStorageService.get_auto_available_quantity(target_building, resource_name)
	var quantity: int = mini(mini(wanted, available), int(floor(free_space / space_per_unit)))
	if quantity <= 0:
		return
	# La ricerca dopo il prelievo cercherà un posto per TUTTO quello che si trasporta di questa risorsa.
	var total_carried: int = quantity + individual.get_carried_quantity(resource_name)
	var excluded_ids: Array[int] = [target_building.id]
	var destination := WarehouseSelectionService.find_best(
		GameSettings.active_world, individual.position, individual.home_macro_coords, resource_name, total_carried, excluded_ids,
		PathfindingService.reachability_for(individual)
	)
	if destination == null:
		if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
			print("[PRODUCE DELIVERY] #%d: nessun magazzino può ricevere %d %s — il prodotto resta nell'edificio #%d." % [
				individual.id, total_carried, resource_name, target_building.id
			])
		return
	# find_best accetta anche un magazzino con posto per una parte sola (2026-09-28): si preleva solo quanto la
	# destinazione può ricevere, il resto del prodotto resta nell'edificio invece di finire scartato dal re-routing.
	var destination_room: int = BuildingStorageService.get_max_depositable(destination, resource_name) - individual.get_carried_quantity(resource_name)
	quantity = mini(quantity, destination_room)
	if quantity <= 0:
		return
	_quantity_to_retrieve = quantity
	var space_retrieved: float = float(quantity) * space_per_unit
	if individual.max_carry_capacity > 0.0:
		_duration = space_retrieved / individual.max_carry_capacity
		_total_stamina_cost = STAMINA_COST_PER_SPACE_UNIT * space_retrieved


func _activate_equip(individual: Variant) -> void:
	_quantity_to_retrieve = 0
	_duration = 0.0
	_total_stamina_cost = 0.0
	_elapsed = 0.0
	if target_building == null or BuildingStorageService.get_available_quantity(target_building, resource_name) <= 0:
		return
	if _find_equip_slot(individual) == -1:
		return
	_quantity_to_retrieve = 1
	var resource_rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	var space_retrieved: float = resource_rules.space_per_unit if resource_rules != null else 0.0
	if space_retrieved > 0.0 and individual.max_carry_capacity > 0.0:
		_duration = space_retrieved / individual.max_carry_capacity
		_total_stamina_cost = STAMINA_COST_PER_SPACE_UNIT * space_retrieved


# Stesso schema esatto di PickUpAction.get_stamina_delta/is_complete — unica differenza: il tasso
# non è una costante di classe ma _total_stamina_cost/_duration, risolto in activate() per QUESTA
# istanza. _duration <= 0.0 (quantità 0, "azione immediatamente completa, nessun costo, nessuna
# durata") non incrementa _elapsed e ritorna 0.0 — is_complete() sotto torna comunque vero da subito
# (0.0 >= 0.0).
func get_stamina_delta(individual: Variant, context: Dictionary, delta: float) -> float:
	if _duration <= 0.0:
		return 0.0
	_elapsed += delta
	return -(_total_stamina_cost / _duration) * delta


func is_complete(individual: Variant, context: Dictionary) -> bool:
	return _elapsed >= _duration


# get_required_position (2026-09-13, richiesta utente — fix "Walk di ritorno alla ripresa", vedi
# Action.get_required_position) — null se target_building non risolvibile (nessuna posizione da
# imporre, stesso trattamento difensivo già seguito da on_complete sopra). Altrimenti converte la
# posizione LOCALE dell'edificio (target_building.micro_x/y, relativa alla SUA macrocella
# OSPITANTE) nel sistema di coordinate GLOBALE di individual.position — STESSA identica formula
# già in uso in UnloadAction.on_complete (ramo fisico) per "cammina via dopo il deposito",
# duplicata qui apposta (nessuna costante/funzione condivisa tra Action diverse, stesso principio
# già seguito ovunque in questo sistema).
func get_required_position(individual: Variant, context: Dictionary) -> Variant:
	if target_building == null:
		return null
	var macro_offset: Vector2 = Vector2(Vector2i(target_building.macro_x, target_building.macro_y) - individual.home_macro_coords) * World.WIDTH
	# Punto casuale dentro la microcella, mai l'angolo esatto (2026-09-27, PathfindingService.random_point_in_microcell).
	return PathfindingService.random_point_in_microcell(Vector2(target_building.micro_x, target_building.micro_y) + macro_offset)


# Preleva DAVVERO tramite BuildingStorageService.withdraw() — no-op se _quantity_to_retrieve è 0 o
# target_building è null, stesso principio "istantaneo senza effetti" di PickUpAction.on_complete
# quando _quantity_to_collect è 0.
#
# decay_fraction letta DA target_building.stored_resources PRIMA di chiamare withdraw() (2026-09-12,
# richiesta utente — coerenza col decadimento, DEVIAZIONE deliberata da PickUpAction, che invece
# forza sempre 0.0: lì la fonte, terreno sparso, non traccia mai un decadimento reale; qui invece
# target_building.stored_resources SÌ, vedi ResourceDecayService.advance_building_decay — ignorarla
# resetterebbe silenziosamente a "fresco" merce già parzialmente deperita) — withdraw() non la
# restituisce esplicitamente (lascia la entry residua invariata, stesso principio "lotto unico" di
# store(): prelevare una PARTE non cambia la media di quella che resta, quindi la media di quella
# prelevata è la STESSA), va letta a parte da chi chiama, PRIMA che l'eventuale svuotamento della
# entry (quantità residua a 0) la rimuova dal Dictionary.
#
# carried_resources (add_carried_resource) caricato con la quantità EFFETTIVAMENTE prelevata
# (`withdrawn`, il valore di ritorno di withdraw()), MAI _quantity_to_retrieve stesso — richiesta
# esplicita utente: "il chiamante deve sapere quanto ha in spalla l'individuo dopo, non presumere
# sempre la quantità richiesta". In pratica coincidono sempre (nessuna finestra in cui lo stock del
# building possa cambiare tra activate() e questo on_complete(), la Task avanza sempre in modo
# sincrono step-per-step), ma questa Action non fa mai quell'assunzione.
func on_complete(individual: Variant, context: Dictionary) -> void:
	var carried_before: int = individual.get_carried_quantity(resource_name) if material_supply else 0
	_complete_retrieve(individual, context)
	if abort_if_load_empty and not _carries_any_load(individual, context):
		context[HumanIndividualActionService.CONTEXT_PENDING_TASK_ABORT] = "nessuna merce del carico prelevata"
	if not material_supply:
		return
	if individual.get_carried_quantity(resource_name) <= carried_before:
		# Prelievo fallito: is_awaiting_material resta com'è (il popup non si ripete a ogni retry giornaliero).
		context[MaterialSupplyService.CONTEXT_SUPPLY_FAILED] = true
	elif supply_target_building != null:
		supply_target_building.is_awaiting_material = false


# Prelievo automatico (2026-10-08): rifornimento di un cantiere o di una produzione, o "Porta al deposito". Da una
# workstation prende solo dai Prodotti finiti (BuildingStorageService.withdraw_auto); gli altri prelievi (a mano) tutto.
func _is_automatic() -> bool:
	return material_supply or deliver_to_warehouse


func _carries_any_load(individual: Variant, context: Dictionary) -> bool:
	var names: Array = context.get(CONTEXT_LOAD_NAMES, [resource_name])
	for load_name in names:
		if individual.get_carried_quantity(String(load_name)) > 0:
			return true
	return false


func _complete_retrieve(individual: Variant, context: Dictionary) -> void:
	if _quantity_to_retrieve <= 0 or target_building == null:
		return
	if mixed_load:
		var taken := ShippingCrateService.take_to_backpack(target_building, int(context.get(MerchantVisitService.CONTEXT_PARTY_ID, -1)),
			resource_name, _quantity_to_retrieve, individual)
		if taken > 0:
			resource_retrieved.emit(resource_name, target_building, taken)
		return
	if deliver_to_warehouse:
		_complete_delivery(individual, context)
		return
	if equip_slot_index >= 0:
		_complete_equip(individual, bool(context.get(CONTEXT_EQUIP_FULLEST, false)))
		return
	if ToolInstance.uses_instances(resource_name):
		_complete_tool_retrieve(individual)
		return
	_complete_named_retrieve(individual)


# Prelievo per nome nello zaino (da stored_resources e buffer di uscita), con la decay_fraction media della parte
# presa dal magazzino dell'edificio (quella dal buffer è fresca).
func _complete_named_retrieve(individual: Variant) -> void:
	var stored_entry: Dictionary = target_building.stored_resources.get(resource_name, {})
	var stored_quantity: int = int(stored_entry.get("quantity", 0))
	var stored_decay_fraction: float = float(stored_entry.get("decay_fraction", 0.0))
	var withdrawn: int = 0
	if _is_automatic():
		# Prelievo automatico (2026-10-08): da una workstation solo i Prodotti finiti, sempre freschi.
		if BuildingStorageService.is_output_only_source(target_building):
			stored_quantity = 0
		withdrawn = BuildingStorageService.withdraw_auto(target_building, resource_name, _quantity_to_retrieve)
	else:
		withdrawn = BuildingStorageService.withdraw(target_building, resource_name, _quantity_to_retrieve)
	if withdrawn <= 0:
		return
	# withdraw preleva prima da stored_resources, poi dal buffer di uscita (2026-09-23), dove il prodotto
	# è sempre fresco (0.0): media pesata sulle due parti.
	var from_stored: int = min(withdrawn, stored_quantity)
	# Lotti (2026-11-28, StoredLotService): dal magazzino escono prima i più vecchi, col loro deperimento.
	if from_stored > 0 and StoredLotService.uses_lots(resource_name):
		stored_decay_fraction = StoredLotService.take_oldest(StoredLotService.get_lots(stored_entry), from_stored)
	var decay_fraction: float = float(from_stored) * stored_decay_fraction / float(withdrawn)
	individual.add_carried_resource(resource_name, withdrawn, decay_fraction)
	resource_retrieved.emit(resource_name, target_building, withdrawn)


# Modalità "cintura": ricontrolla lo slot al momento del prelievo (può essere cambiato durante il
# prelievo), preleva UNA unità e la mette in cintura. Se non c'è più posto non preleva nulla: l'attrezzo
# resta nel magazzino, mai perso né finito nello zaino. game_data null: capacità corretta del solo
# bonus dello slot (vedi HumanIndividual._recalculate_carry_capacity_after_tool_change).
# Consegna dopo la produzione: prelievo (attrezzi come istanze, il resto per nome), poi la ricerca del magazzino
# con l'edificio di produzione escluso.
func _complete_delivery(individual: Variant, context: Dictionary) -> void:
	var carried_before: int = individual.get_carried_quantity(resource_name)
	if ToolInstance.uses_instances(resource_name):
		_complete_tool_retrieve(individual)
	else:
		_complete_named_retrieve(individual)
	var carried_now: int = individual.get_carried_quantity(resource_name)
	if carried_now <= carried_before:
		return
	context["pending_warehouse_search"] = {
		"searches": [{"resource_name": resource_name, "quantity": carried_now}],
		"excluded_building_ids": [target_building.id],
	}


func _complete_equip(individual: Variant, fullest_first: bool = false) -> void:
	var slot: int = _find_equip_slot(individual)
	if slot == -1:
		return
	# Usi residui conservati (2026-09-26, attrezzi come istanze): esce l'unità più consumata del
	# magazzino (la più piena con `fullest_first`), con il suo stato, e rientra con lo stesso stato se la cintura la rifiuta.
	var units: Array = BuildingStorageService.withdraw_tool_units(target_building, resource_name, 1, fullest_first)
	if units.is_empty():
		return
	var equipped: bool = false
	if slot == HumanIndividual.TOWED_SLOT:
		# Mezzo da traino (2026-10-23, travois): si aggancia dietro, non in cintura.
		equipped = individual.attach_towed(resource_name, units[0], null)
	elif _is_apparel():
		equipped = individual.equip_apparel_direct(resource_name, slot, units[0])
	else:
		equipped = individual.equip_tool_direct(resource_name, slot, null, units[0])
	if not equipped:
		BuildingStorageService.store_tool_instance(target_building, resource_name, units[0])
		return
	resource_retrieved.emit(resource_name, target_building, units.size())


# Modalità "addosso" (2026-10-11, vestiario): se la risorsa è un capo, equip_slot_index è uno slot del vestiario
# (HumanIndividual.ApparelSlot) e il capo prelevato si indossa; altrimenti è uno slot della cintura, come sempre.
func _is_apparel() -> bool:
	return HumanIndividual.is_apparel_resource(resource_name)


func _find_equip_slot(individual: Variant) -> int:
	if HumanIndividual.is_towing_resource(resource_name):
		return HumanIndividual.TOWED_SLOT if not individual.is_towing() else -1
	if _is_apparel():
		return individual.find_apparel_slot_for(resource_name, equip_slot_index)
	return individual.find_slot_for_direct_equip(resource_name, equip_slot_index)


# Prelievo normale (nello zaino) di un attrezzo (2026-09-26, attrezzi come istanze): stesse quantità
# del ramo generico di on_complete, ma le unità escono con il loro stato (prima le istanze più
# consumate, poi i nuovi) ed entrano così nello zaino. decay_fraction non serve: gli attrezzi non
# deperiscono. Un'unità che lo zaino rifiutasse (varietà piena, caso non atteso: activate ha già
# verificato) torna nel magazzino, mai persa.
func _complete_tool_retrieve(individual: Variant) -> void:
	# Prelievo automatico (2026-10-08): da una workstation solo i Prodotti finiti (BuildingStorageService.withdraw_auto).
	var units: Array = BuildingStorageService.withdraw_tool_units_auto(target_building, resource_name, _quantity_to_retrieve) if _is_automatic() \
		else BuildingStorageService.withdraw_tool_units(target_building, resource_name, _quantity_to_retrieve)
	var carried := 0
	for unit in units:
		if individual.add_carried_tool_instance(resource_name, unit):
			carried += 1
		else:
			BuildingStorageService.store_tool_instance(target_building, resource_name, unit)
	if carried > 0:
		resource_retrieved.emit(resource_name, target_building, carried)


# Persistenza — STESSO schema esatto di PickUpAction.get_save_data/load_save_data, con l'aggiunta di
# target_building (via id, stesso principio già seguito da UnloadAction/SetupSiteAction/ClearAction/
# BuildAction: Building non è serializzabile per riferimento, JSON non trasporta oggetti vivi) e di
# total_stamina_cost — quest'ultimo persistito ESPLICITAMENTE a differenza di PickUpAction (che non
# lo fa, gap noto e commentato in unload_action.gd — "un gap preesistente non toccato qui, ma non
# replicato in questa classe"): la formula di costo richiesta va replicata identica, non il suo gap
# di persistenza, stesso principio già scelto da UnloadAction. quantity_requested/resource_name qui
# SOLO per ricostruire il costruttore (vedi TaskPersistenceService._build_step) — la vera quantità in
# corso resta quantity_to_retrieve.
func get_save_data() -> Dictionary:
	var data := {
		"resource_name": resource_name,
		"quantity_requested": quantity_requested,
		"quantity_to_retrieve": _quantity_to_retrieve,
		"duration": _duration,
		"elapsed": _elapsed,
		"total_stamina_cost": _total_stamina_cost,
		# Modalità "cintura" (2026-09-25) — letta da TaskPersistenceService._build_step.
		"equip_slot_index": equip_slot_index,
		"deliver_to_warehouse": deliver_to_warehouse,
		"material_supply": material_supply,
		"mixed_load": mixed_load,
		"abort_if_load_empty": abort_if_load_empty,
	}
	if target_building != null:
		data["target_building_id"] = target_building.id
	if supply_target_building != null:
		data["supply_target_building_id"] = supply_target_building.id
	return data


# Ripristina SOLO il progresso/esito già calcolato da un'activate() precedente — MAI target_building/
# resource_name/quantity_requested, già risolti dal costruttore (vedi get_save_data sopra e
# TaskPersistenceService._build_step). Marca _restored_from_save cosi' la ripetizione di activate()
# che GameLoadService invoca subito dopo (per ripristinare gli effetti collaterali non persistiti
# delle altre Action, es. WalkAction) non sovrascriva questo stato appena ripristinato.
func load_save_data(data: Dictionary) -> void:
	_quantity_to_retrieve = int(data.get("quantity_to_retrieve", 0))
	_duration = float(data.get("duration", 0.0))
	_elapsed = float(data.get("elapsed", 0.0))
	_total_stamina_cost = float(data.get("total_stamina_cost", 0.0))
	_restored_from_save = true
