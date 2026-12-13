class_name RestockPouchAction
extends Action

# Riempie le provviste (food_space_used / food_calories_held) e ripristina la riserva corporea
# (body_calories) prelevando cibo da un edificio (2026-09-19, richiesta utente). NON passa dallo zaino: preleva DIRETTAMENTE dal magazzino alle
# provviste, cosi' un individuo puo' rifornirsi anche mentre trasporta qualcosa (lo zaino serve al
# trasporto e RetrieveAction funziona solo a zaino vuoto).
#
# RISERVA CORPOREA (2026-09-19, richiesta utente): nella stessa sosta l'individuo prima ricostituisce
# body_calories fino a body_calories_capacity e poi riempie le provviste. All'attivazione chiede a
# FoodSelectionService.select_food(edificio, spazio libero delle provviste, calorie mancanti alla
# riserva): la selezione ha due gruppi (riserva, che ha la precedenza se il cibo non basta, e
# provviste). La riserva non occupa spazio: le calorie del gruppo riserva vanno a body_calories fino
# al massimo; l'eventuale eccedenza (meno di un'unita') passa alle provviste con lo spazio
# proporzionale. Durata: quella delle provviste piu' BODY_RESTORE_DURATION_PER_CALORIE per ogni caloria
# di riserva ripristinata.
#
# Provviste: select_food(target_building, spazio libero delle
# provviste = food_space_capacity - food_space_used); in on_complete toglie le quantita' scelte dal
# magazzino con BuildingStorageService.withdraw e somma spazio e calorie prelevati a
# food_space_used/food_calories_held. Se select_food non sceglie nulla (magazzino svuotato nel
# frattempo, provviste gia' piene) l'azione "fallisce": durata 0, completa subito e NON modifica
# niente - stesso comportamento di RetrieveAction con quantita' 0.
#
# Bersaglio TEMPORALE come RetrieveAction (accumulatore _elapsed confrontato con _duration), con
# target_building che identifica DOVE prelevare: l'individuo deve gia' essere sulla microcella
# dell'edificio (get_required_position, garantito da un WalkAction precedente nella stessa Task).
# Durata e costo stamina sullo schema di RetrieveAction ma DIMEZZATI (2026-09-19, richiesta utente):
# durata = DURATION_FACTOR (0.5) x spazio prelevato / max_carry_capacity, costo stamina totale =
# STAMINA_COST_PER_SPACE_UNIT (1.0, meta' di RetrieveAction) x spazio prelevato. Non
# ammette INFANT. Nessuna Task la usa ancora.

# META' di RetrieveAction.STAMINA_COST_PER_SPACE_UNIT (2.0): 1.0 per unita' di spazio (richiesta utente).
# Costante SEPARATA, nessuna costante condivisa tra Action diverse, come nel resto del progetto.
const STAMINA_COST_PER_SPACE_UNIT: float = 1.0

# Fattore sulla durata di RetrieveAction a parita' di spazio (spazio / max_carry_capacity): 0.5 = la
# meta' del tempo (richiesta utente).
const DURATION_FACTOR: float = 0.5

# Tempo aggiuntivo per OGNI caloria di riserva corporea ripristinata (2026-09-19, richiesta utente:
# "mangiare tanto richiede tempo"): si SOMMA alla durata delle provviste. Stessa unita' della durata
# (frazione di giorno di gioco): 0.001 -> ripristinare le 200 calorie di una riserva vuota aggiunge
# 0.2. Valore iniziale da tarare. Non aggiunge costo di stamina (resta proporzionale allo spazio
# prelevato per le provviste).
const BODY_RESTORE_DURATION_PER_CALORIE: float = 0.001

# SORGENTE del rifornimento (2026-09-26, richiesta utente — rifornirsi dal proprio zaino). Non riordinare: è
# persistita.
#   - BUILDING: il magazzino target_building, come sempre (l'individuo deve essere lì, vedi get_required_position);
#   - BACKPACK: lo zaino dell'individuo (HumanIndividual.carried_resources), sul posto, senza spostarsi. Stessa
#     scelta del cibo (FoodSelectionService.select_food_from_entries: riserva col cibo meno denso, provviste col
#     più denso), stesso travaso in riserva e provviste. Mangia anche il carico che stava trasportando per una
#     task (arriverà meno roba a destinazione). A fine step chiede, se il bisogno resta, il viaggio al magazzino
#     (CONTEXT_PENDING_WAREHOUSE_RESTOCK, consumata da HumanIndividualActionService._handle_pending_warehouse_restock).
#   - SOUP (2026-11-07, zuppa di midollo): la pentola della casa target_building, la parte dell'individuo
#     (HomeSoupService.take_share: riserva del corpo poi saccoccia, felicità e salute della zuppa). La scelta di andarci
#     la fa NeedTaskAssignmentService.build_restock_task.
enum SourceKind { BUILDING, BACKPACK, SOUP }
const CONTEXT_PENDING_WAREHOUSE_RESTOCK := "pending_warehouse_restock"

# Tetto delle provviste mangiando dallo zaino, in giorni di autonomia (2026-11-03, richiesta utente — "se lo magna" senza
# finirsi il carico): la riserva corporea si riempie comunque, il resto del carico prosegue con la task.
const BACKPACK_MEAL_AUTONOMY_DAYS: float = 5.0


# Emesso da on_complete() SOLO quando un rifornimento reale e' avvenuto (almeno un'unita' davvero
# prelevata) - stesso principio di RetrieveAction.resource_retrieved: chi crea la Task decide se/come
# rinfrescare il disegno/il pannello. `quantities`: nome risorsa -> unita' effettivamente prelevate.
signal pouch_restocked(building: Building, quantities: Dictionary)

var target_building: Building = null

# Esito di FoodSelectionService.select_food calcolato in activate(): {"quantities", "space_used",
# "calories"}. Vuoto = niente da prelevare.
var _selection: Dictionary = {}
var _duration: float = 0.0
var _total_stamina_cost: float = 0.0
var _elapsed: float = 0.0
# Tetto di calorie delle provviste applicato in activate() (2026-10-03, HumanIndividualActionService.
# get_restock_pouch_calorie_cap; INF = nessun tetto), solo per il log.
var _pouch_calorie_cap: float = INF
# true dopo load_save_data: activate() non deve ricalcolare la scelta (stessa logica di
# RetrieveAction._restored_from_save).
var _restored_from_save: bool = false


var source_kind: SourceKind = SourceKind.BUILDING
# Pasto dentro un'altra task (2026-11-03, HumanIndividualActionService._queue_eat_from_backpack): a fine step non si
# valuta il viaggio al magazzino, la task prosegue. Persistito.
var inline_meal: bool = false


func _init(p_target_building: Building = null, p_source_kind: int = SourceKind.BUILDING) -> void:
	target_building = p_target_building
	source_kind = p_source_kind as SourceKind
	target = null
	disallowed_age_bands = [HumanTypes.AgeBand.INFANT]


func activate(individual: Variant, context: Dictionary) -> void:
	super(individual, context)
	if _restored_from_save:
		return
	var free_space: float = maxf(individual.food_space_capacity - individual.food_space_used, 0.0)
	var body_deficit: float = maxf(individual.body_calories_capacity - individual.body_calories, 0.0)
	# Tetto in giorni di autonomia (2026-10-03, richiesta utente): le provviste ricevono calorie solo fino al tetto,
	# oltre al limite di spazio. La riserva corporea (body_deficit) resta fuori dal tetto e si aggiunge.
	_pouch_calorie_cap = HumanIndividualActionService.get_restock_pouch_calorie_cap(
		individual, BACKPACK_MEAL_AUTONOMY_DAYS if source_kind == SourceKind.BACKPACK else -1.0
	)
	var pouch_calorie_room: float = INF if is_inf(_pouch_calorie_cap) else maxf(_pouch_calorie_cap - individual.food_calories_held, 0.0)
	if source_kind == SourceKind.SOUP:
		# Durata e fatica con le regole di sempre, sullo spazio della parte che va nella saccoccia.
		var soup_plan := HomeSoupService.plan_share(individual, target_building)
		var soup_space: float = float(soup_plan.get("pouch", 0.0)) * HomeSoupService.SPACE_PER_CALORIE
		_duration = DURATION_FACTOR * soup_space / individual.max_carry_capacity if individual.max_carry_capacity > 0.0 else 0.0
		_duration += BODY_RESTORE_DURATION_PER_CALORIE * float(soup_plan.get("body", 0.0))
		_total_stamina_cost = STAMINA_COST_PER_SPACE_UNIT * soup_space
		_elapsed = 0.0
		return
	if source_kind == SourceKind.BACKPACK:
		_selection = FoodSelectionService.select_food_from_entries(
			PromisedGoodsService.edible_carried(individual), free_space, body_deficit, "zaino di #%d" % individual.id, pouch_calorie_room
		)
	else:
		_selection = FoodSelectionService.select_food(target_building, free_space, body_deficit, pouch_calorie_room)
	var space_to_take: float = float(_selection.get("space_used", 0.0))
	_duration = 0.0
	_total_stamina_cost = 0.0
	if space_to_take > 0.0 and individual.max_carry_capacity > 0.0:
		_duration = DURATION_FACTOR * space_to_take / individual.max_carry_capacity
		_total_stamina_cost = STAMINA_COST_PER_SPACE_UNIT * space_to_take
	# Quota di durata per la riserva: calorie che la selezione destina alla riserva, al massimo quelle
	# davvero mancanti.
	var body_restore: float = minf(float(_selection.get("body_calories", 0.0)), body_deficit)
	_duration += BODY_RESTORE_DURATION_PER_CALORIE * body_restore
	_elapsed = 0.0


func get_stamina_delta(individual: Variant, context: Dictionary, delta: float) -> float:
	if _duration <= 0.0:
		return 0.0
	_elapsed += delta
	return -(_total_stamina_cost / _duration) * delta


func is_complete(individual: Variant, context: Dictionary) -> bool:
	return _elapsed >= _duration


# Stessa formula di RetrieveAction.get_required_position: posizione dell'edificio nello spazio locale
# di individual.home_macro_coords.
func get_required_position(individual: Variant, context: Dictionary) -> Variant:
	if source_kind == SourceKind.BACKPACK or target_building == null:
		return null
	var macro_offset: Vector2 = Vector2(Vector2i(target_building.macro_x, target_building.macro_y) - individual.home_macro_coords) * World.WIDTH
	# Punto casuale dentro la microcella, mai l'angolo esatto (2026-09-27, PathfindingService.random_point_in_microcell).
	return PathfindingService.random_point_in_microcell(Vector2(target_building.micro_x, target_building.micro_y) + macro_offset)


# Toglie dal magazzino le quantita' scelte (gruppo riserva + gruppo provviste, sommati per risorsa) e
# distribuisce quanto EFFETTIVAMENTE prelevato (withdraw puo' restituire meno del richiesto se lo stock
# e' cambiato dopo activate: la riserva ha la precedenza, la mancanza ricade sulle provviste).
#   - le calorie del gruppo riserva vanno a body_calories fino al massimo (calcolato al momento del
#     completamento); l'eccedenza passa alle provviste, con lo spazio del gruppo riserva in
#     proporzione (l'ultima unita' puo' superare il mancante di meno di un'unita');
#   - spazio e calorie del gruppo provviste vanno a food_space_used/food_calories_held; se il totale
#     supera la capacita' (ricalcolata nel frattempo) HumanFoodPouchService.clamp_to_capacity riduce
#     in proporzione.
# Selezione vuota o edificio nullo -> non modifica niente.
func on_complete(individual: Variant, context: Dictionary) -> void:
	if source_kind == SourceKind.SOUP:
		if target_building != null and HomeSoupService.take_share(individual, target_building) > 0.0:
			pouch_restocked.emit(target_building, {})
		return
	var pouch_quantities: Dictionary = _selection.get("quantities", {})
	var body_quantities: Dictionary = _selection.get("body_quantities", {})
	var space_before: float = individual.food_space_used
	var calories_before: float = individual.food_calories_held
	var body_before: float = individual.body_calories
	var happiness_before: float = individual.current_happiness
	var health_before: float = individual.current_health
	if source_kind == SourceKind.BACKPACK and not inline_meal:
		# Il viaggio al magazzino si valuta comunque dopo lo zaino (anche se lo zaino non ha dato nulla).
		context[CONTEXT_PENDING_WAREHOUSE_RESTOCK] = true
	var has_source: bool = source_kind == SourceKind.BACKPACK or target_building != null
	if not has_source or (pouch_quantities.is_empty() and body_quantities.is_empty()):
		_log_completion(individual, {}, space_before, calories_before, body_before, 0.0, 0.0)
		return
	var acc: Dictionary = {
		"withdrawn": {}, "body_calories": 0.0, "body_space": 0.0, "pouch_calories": 0.0, "pouch_space": 0.0,
		"happiness": 0.0, "health": 0.0,
	}
	var short := _take_selection(individual, _selection, acc)
	# Ripiego (2026-12-13, richiesta utente — "se qualcuno te lo mangia sotto gli occhi, prendi altro"): la scelta è fatta
	# all'arrivo e il prelievo alla fine; se nel frattempo qualcuno ha preso una parte del cibo scelto, solo quello che manca
	# (calorie per la riserva e per le provviste, spazio rimasto) si copre con altro cibo dello stesso magazzino, scelto con
	# la stessa FoodSelectionService.select_food. Se il prelievo è completo non cambia niente.
	if short and source_kind == SourceKind.BUILDING and target_building != null:
		var free_space: float = maxf(individual.food_space_capacity - individual.food_space_used - float(acc["pouch_space"]), 0.0)
		var body_deficit: float = maxf(individual.body_calories_capacity - individual.body_calories - float(acc["body_calories"]), 0.0)
		var cap := HumanIndividualActionService.get_restock_pouch_calorie_cap(individual, -1.0)
		var pouch_room: float = INF if is_inf(cap) else maxf(cap - individual.food_calories_held - float(acc["pouch_calories"]), 0.0)
		var fallback := FoodSelectionService.select_food(target_building, free_space, body_deficit, pouch_room)
		if not (fallback.get("quantities", {}) as Dictionary).is_empty() or not (fallback.get("body_quantities", {}) as Dictionary).is_empty():
			if DebugLogging.should_log_restock(int(individual.id)):
				print("[RIFORNIMENTO] #%d %s: in %s #%d manca parte di quello scelto (presi %s), ripiego su %s + riserva %s." % [
					individual.id, individual.name, target_building.building_type_name, target_building.id, str(acc["withdrawn"]),
					str(fallback.get("quantities", {})), str(fallback.get("body_quantities", {}))])
			_take_selection(individual, fallback, acc)
	var withdrawn_quantities: Dictionary = acc["withdrawn"]
	var body_calories_taken: float = acc["body_calories"]
	var body_space_taken: float = acc["body_space"]
	var pouch_calories_added: float = acc["pouch_calories"]
	var pouch_space_added: float = acc["pouch_space"]
	var happiness_gain: float = acc["happiness"]
	var health_gain: float = acc["health"]
	if withdrawn_quantities.is_empty():
		_log_completion(individual, {}, space_before, calories_before, body_before, 0.0, 0.0)
		return
	if happiness_gain != 0.0:
		individual.current_happiness = clampf(individual.current_happiness + happiness_gain, 0.0, maxf(individual.max_happiness, 0.0))
	if health_gain != 0.0:
		individual.current_health = clampf(individual.current_health + health_gain, 0.0, maxf(individual.max_health, 0.0))
	var body_deficit: float = maxf(individual.body_calories_capacity - individual.body_calories, 0.0)
	var body_gain: float = minf(body_calories_taken, body_deficit)
	individual.body_calories += body_gain
	var body_overflow: float = body_calories_taken - body_gain
	if body_overflow > 0.0 and body_calories_taken > 0.0:
		pouch_calories_added += body_overflow
		pouch_space_added += body_space_taken * body_overflow / body_calories_taken
	individual.food_space_used += pouch_space_added
	individual.food_calories_held += pouch_calories_added
	# Misura dei giorni di cibo (2026-11-30, FoodDaysAuditService): calorie mangiate subito e messe nelle provviste.
	FoodDaysAuditService.note_restock(source_kind == SourceKind.BACKPACK, target_building, body_gain, pouch_calories_added)
	HumanFoodPouchService.clamp_to_capacity(individual)
	_log_completion(individual, withdrawn_quantities, space_before, calories_before, body_before, body_gain, pouch_calories_added, happiness_before, health_before)
	if source_kind == SourceKind.BUILDING:
		pouch_restocked.emit(target_building, withdrawn_quantities)


# Preleva le quantità di `selection` (riserva + provviste, sommate per risorsa) e le somma in `acc`. true se almeno una
# risorsa è uscita meno del richiesto (lo stock è cambiato dopo la scelta).
func _take_selection(individual: Variant, selection: Dictionary, acc: Dictionary) -> bool:
	var pouch_quantities: Dictionary = selection.get("quantities", {})
	var body_quantities: Dictionary = selection.get("body_quantities", {})
	var resource_names: Array = []
	for resource_name in body_quantities.keys():
		resource_names.append(String(resource_name))
	for resource_name in pouch_quantities.keys():
		if not resource_names.has(String(resource_name)):
			resource_names.append(String(resource_name))
	var short := false
	var withdrawn_quantities: Dictionary = acc["withdrawn"]
	for resource_name in resource_names:
		var requested_body: int = int(body_quantities.get(resource_name, 0))
		var requested_pouch: int = int(pouch_quantities.get(resource_name, 0))
		var withdrawn: int = _withdraw_from_source(individual, resource_name, requested_body + requested_pouch)
		if withdrawn < requested_body + requested_pouch:
			short = true
		if withdrawn <= 0:
			continue
		var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
		if rules == null:
			continue
		withdrawn_quantities[resource_name] = int(withdrawn_quantities.get(resource_name, 0)) + withdrawn
		var body_units: int = mini(requested_body, withdrawn)
		var pouch_units: int = mini(requested_pouch, withdrawn - body_units)
		acc["body_calories"] = float(acc["body_calories"]) + float(body_units) * rules.calories_per_unit
		acc["body_space"] = float(acc["body_space"]) + float(body_units) * rules.space_per_unit
		acc["pouch_calories"] = float(acc["pouch_calories"]) + float(pouch_units) * rules.calories_per_unit
		acc["pouch_space"] = float(acc["pouch_space"]) + float(pouch_units) * rules.space_per_unit
		# Effetto del cibo su felicità e salute (2026-10-03, SecondaryResourceRules.eat_*_per_100_calories).
		var loaded_calories: float = float(body_units + pouch_units) * rules.calories_per_unit
		acc["happiness"] = float(acc["happiness"]) + loaded_calories * rules.eat_happiness_per_100_calories / 100.0
		acc["health"] = float(acc["health"]) + loaded_calories * rules.eat_health_per_100_calories / 100.0
	return short


# Preleva dalla sorgente: dallo zaino (remove_carried_resource) o dal magazzino (BuildingStorageService.withdraw).
func _withdraw_from_source(individual: Variant, resource_name: String, quantity: int) -> int:
	if source_kind == SourceKind.BACKPACK:
		return individual.remove_carried_resource(resource_name, quantity)
	return BuildingStorageService.withdraw(target_building, resource_name, quantity)


# Log diagnostico del completamento (DebugLogging.SHOW_RESTOCK_LOGS, filtro per individuo
# RESTOCK_LOG_INDIVIDUAL_ID, -1 = tutti): quantita' prelevate per risorsa, spazio e calorie prima/dopo,
# e (2026-09-19) le calorie andate alla riserva corporea (con la riserva prima/dopo e il massimo) e
# quelle andate alle provviste. `withdrawn` vuoto = niente prelevato (selezione vuota o stock svuotato
# nel frattempo). In coda (2026-10-03) felicità e salute prima/dopo per l'effetto del cibo caricato
# (SecondaryResourceRules.eat_*_per_100_calories); `happiness_before`/`health_before` NAN = valori correnti (nessun
# prelievo, quindi nessuna variazione).
func _log_completion(
	individual: Variant, withdrawn: Dictionary, space_before: float, calories_before: float,
	body_before: float, body_gain: float, pouch_calories_added: float,
	happiness_before: float = NAN, health_before: float = NAN
) -> void:
	if not DebugLogging.should_log_restock(int(individual.id)):
		return
	var happiness_start: float = individual.current_happiness if is_nan(happiness_before) else happiness_before
	var health_start: float = individual.current_health if is_nan(health_before) else health_before
	print("[RESTOCK] #%d %s: rifornimento da %s %s - prelevato=%s spazio %.2f->%.2f (capacita=%.2f) calorie %.2f->%.2f (tetto=%s) | calorie_riserva=+%.2f (riserva %.2f->%.2f, max=%.2f) calorie_provviste=+%.2f | felicità %+.1f (%.1f → %.1f) · salute %+.1f (%.1f → %.1f)" % [
		individual.id, individual.name,
		"zaino" if source_kind == SourceKind.BACKPACK else (target_building.building_type_name if target_building != null else "(nessun edificio)"),
		("#%d" % target_building.id) if target_building != null else "",
		str(withdrawn) if not withdrawn.is_empty() else "niente (nulla da prelevare)",
		space_before, individual.food_space_used, individual.food_space_capacity,
		calories_before, individual.food_calories_held,
		"nessuno" if is_inf(_pouch_calorie_cap) else "%.2f" % _pouch_calorie_cap,
		body_gain, body_before, individual.body_calories, individual.body_calories_capacity,
		pouch_calories_added,
		individual.current_happiness - happiness_start, happiness_start, individual.current_happiness,
		individual.current_health - health_start, health_start, individual.current_health,
	])


# Stato interno di progresso da persistere (stesso schema di RetrieveAction.get_save_data): la scelta
# fatta in activate, durata/trascorso/costo stamina, e l'id dell'edificio (TaskPersistenceService lo
# risolve al caricamento).
func get_save_data() -> Dictionary:
	var data := {
		"selection": _selection,
		"duration": _duration,
		"elapsed": _elapsed,
		"total_stamina_cost": _total_stamina_cost,
		"source_kind": int(source_kind),
		"inline_meal": inline_meal,
	}
	if not is_inf(_pouch_calorie_cap):
		data["pouch_calorie_cap"] = _pouch_calorie_cap
	if target_building != null:
		data["target_building_id"] = target_building.id
	return data


func load_save_data(data: Dictionary) -> void:
	_selection = data.get("selection", {})
	_duration = float(data.get("duration", 0.0))
	_elapsed = float(data.get("elapsed", 0.0))
	_total_stamina_cost = float(data.get("total_stamina_cost", 0.0))
	_pouch_calorie_cap = float(data.get("pouch_calorie_cap", INF))
	_restored_from_save = true
