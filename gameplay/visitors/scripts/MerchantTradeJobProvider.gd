class_name MerchantTradeJobProvider
extends RefCounted

# Fornitore "mercanti" della lista dei lavori (2026-11-29, richiesta utente — scambio col mercante). Tutti i suoi lavori
# passano davanti agli altri in ogni modo di priorità (JobBoardService.ALWAYS_FIRST_KINDS) e valgono finché i mercanti
# restano: alla loro partenza l'accordo sfuma (MerchantVisitService.cancel_deal).
#   - Passo A, "Tratta coi mercanti" ("trade:<id carovana>", un lavoratore): accordo preso nella finestra del mercato che
#     aspetta ancora qualcuno del villaggio (MerchantVisitService.is_waiting_negotiator). Chi lo prende (adulti) va dai
#     mercanti e tratta (trade_negotiate.tres: Walk -> MerchantNegotiateAction).
#   - Passo B, "Porta ai mercanti" ("trade:<id carovana>:<posto>", al più MerchantVisitService.MAX_CARRIERS insieme,
#     richiesta utente: "carichi divisi col tetto di 3", 6 dal 2026-12-06): dopo la trattativa (MerchantVisitService.is_delivering) le merci
#     offerte vanno portate. Ogni lavoro è un carico: una risorsa, quanto entra nello zaino (vuoto) di chi lo prende, dal
#     magazzino più vicino (trade_deliver.tres: Walk -> Retrieve -> Walk ai mercanti -> MerchantDeliverAction). Si
#     mostrano tanti posti liberi quanti carichi restano da assegnare (stima a LOAD_SPACE_ESTIMATE per carico).
#     Carico misto (2026-12-12, richiesta utente: un viaggio per ogni voce era lento): dallo STESSO magazzino si prendono
#     anche le altre voci che mancano, finché c'è spazio e varietà nello zaino (CONTEXT_LOAD_EXTRA, un Retrieve in più
#     ciascuna, tutti con RetrieveAction.mixed_load).
# Assegnazione e Rimetti in coda restano alla scena.

const TASK_NAME := "task_trade_negotiate_name"
const DELIVER_TASK_NAME := "task_trade_deliver_name"
# Consegna alla banda dopo Accettiamo (2026-12-06, BandTalkService.accept): stesso lavoro, nome e passi suoi (band_deliver.tres).
const BAND_DELIVER_TASK_NAME := "task_band_deliver_name"
const DELIVER_TASK_NAMES: Array[String] = [DELIVER_TASK_NAME, BAND_DELIVER_TASK_NAME]
const TASK_NAMES: Array[String] = [TASK_NAME, DELIVER_TASK_NAME, BAND_DELIVER_TASK_NAME]
const KIND := "trade"
const ROLE_NEGOTIATE := "negotiate"
const ROLE_DELIVER := "deliver"
# Spazio stimato di un carico per contare i posti da mostrare (carico base di un adulto, HumanRules.base_carry_capacity).
const LOAD_SPACE_ESTIMATE: float = 40.0
# Voci in più del carico misto nel contesto della task: nome -> quantità (oltre a CONTEXT_LOAD_RESOURCE/QUANTITY).
const CONTEXT_LOAD_EXTRA := "trade_load_extra"
const RETRIEVE_STEP_DESCRIPTION := "task_transport_step_retrieve"
# Log [MERCHANT] dello stato del lavoro (2026-11-29, prima prova: nessuno arrivava e non si capiva perché): al più una
# riga per carovana ogni STATUS_LOG_HOURS ore di gioco, e ogni motivo di rifiuto nuovo una volta sola per carovana.
const STATUS_LOG_HOURS: int = 2

# id carovana -> ultima ora di gioco (assoluta) con la riga di stato.
static var _last_status_hour: Dictionary = {}
# "id carovana|motivo" -> true: motivi di rifiuto già scritti.
static var _logged_rejections: Dictionary = {}
# [TRIBUTO]: id -> ultima ora con la riga di stato; "id|persona|motivo" -> true.
static var _last_tribute_hour: Dictionary = {}
static var _logged_tribute: Dictionary = {}
# [TRIBUTO] portatori seguiti: id banda/carovana -> {id persona: ultima riga scritta}. Restano seguiti anche dopo aver
# smesso di portare, finché nello zaino hanno merce promessa (_watch_carriers).
static var _watched_carriers: Dictionary = {}


static func collect(ctx: GameContext, provider: Dictionary, _assigned: Dictionary, now: float = -1.0) -> Array[Dictionary]:
	var jobs: Array[Dictionary] = []
	if ctx.game_data == null:
		return jobs
	for party in ctx.game_data.visitor_parties:
		if MerchantVisitService.is_waiting_negotiator(party):
			var job := {"id": party.id, "role": ROLE_NEGOTIATE}
			var current_workers := workers(ctx, job)
			if now >= 0.0:
				_log_status(party, current_workers, now)
			jobs.append(_job(party, provider, "%s:%d" % [KIND, party.id], ROLE_NEGOTIATE, -1, not current_workers.is_empty(),
				"task_trade_job_name", "task_trade_job_tooltip", "trattativa con la carovana #%d" % party.id))
		elif MerchantVisitService.is_delivering(party):
			var carriers := delivery_carriers(ctx, party.id)
			var left := _left_to_assign(party, carriers.values())
			var left_space := 0.0
			for resource_name in left:
				left_space += float(left[resource_name]) * maxf(1.0, MerchantVisitService.unit_space(resource_name))
			var open_loads := ceili(left_space / LOAD_SPACE_ESTIMATE)
			var band := party.party_type == VisitorTypes.PartyType.BAND
			if now >= 0.0:
				_log_delivery_status(ctx, party, carriers, left, open_loads, now)
			if DebugLogging.SHOW_TRIBUTE_LOGS:
				_watch_carriers(ctx, party, carriers)
			for slot in range(MerchantVisitService.MAX_CARRIERS):
				var assigned := carriers.has(slot)
				if not assigned:
					if open_loads <= 0:
						continue
					open_loads -= 1
				jobs.append(_job(party, provider, "%s:%d:%d" % [KIND, party.id, slot], ROLE_DELIVER, slot, assigned,
					"task_band_deliver_job_name" if band else "task_trade_deliver_job_name",
					"task_band_deliver_job_tooltip" if band else "task_trade_deliver_job_tooltip",
					("consegna %d alla banda #%d" if band else "consegna %d alla carovana #%d") % [slot + 1, party.id]))
	return jobs


static func _job(
	party: VisitorParty, provider: Dictionary, key: String, role: String, slot: int, assigned: bool, name_key: String,
	tooltip_key: String, log_name: String
) -> Dictionary:
	var meeting := MerchantVisitService.meeting_point(party)
	var microcell := Vector2i(floori(meeting.x), floori(meeting.y))
	var macro := party.macro_coords
	return {
		"key": key, "kind": KIND, "role": role, "slot": slot, "name": GameContext.tr_text(name_key),
		"text": GameContext.tr_text(tooltip_key), "log_name": log_name,
		"icon": {"text": IconRegistry.get_command_icon("transport")}, "macro": macro, "microcell": microcell,
		"reach_target": {"macro_x": macro.x, "macro_y": macro.y, "micro_x": microcell.x, "micro_y": microcell.y},
		"entry_kind": "individual", "id": party.id, "sort": float(party.id),
		"assigned": assigned, "hidden": false, "blocked_reason": "",
		"party": party, "provider": provider,
	}


# Motivo per cui `worker` non potrebbe prendere il lavoro (HumanIndividual.ASSIGN_OK se può): età e malattia dalla task;
# per un carico anche zaino non vuoto o merce che non c'è più in nessun magazzino.
static func rejection(ctx: GameContext, worker: HumanIndividual, job: Dictionary) -> String:
	var task := build_task(ctx, worker, job)
	var reason := ""
	if task == null:
		reason = "nessun carico da portare (zaino non vuoto o merce non disponibile)" if String(job.get("role", "")) == ROLE_DELIVER \
			else "definizione mancante"
	else:
		reason = worker.get_assign_rejection_reason(task, ctx.age_band_of(worker))
		# Grosso (passo 2b): la cavezza addosso o in deposito, come per "Conduci".
		if reason == HumanIndividual.ASSIGN_OK and needs_halter(task):
			var tool_rejection := ToolFetchService.rejection(ctx, worker, LeadAnimalJobProvider.tool_categories(),
				LeadAnimalJobProvider.TOOL_AGE_KIND)
			if tool_rejection != "":
				reason = tool_rejection
	# [TRIBUTO] (2026-12-12): motivo di rifiuto di un carico, una volta per persona e motivo; anche chi può prenderlo.
	if String(job.get("role", "")) == ROLE_DELIVER:
		var tribute_key := "%d|%d|%s" % [int(job["id"]), worker.id, reason]
		if not _logged_tribute.has(tribute_key):
			_logged_tribute[tribute_key] = true
			DebugLogging.print_tribute("[TRIBUTO] #%d: #%d %s %s \"%s\"%s." % [int(job["id"]), worker.id, worker.name,
				"può prendere" if reason == HumanIndividual.ASSIGN_OK else "non può prendere", String(job.get("name", "")),
				"" if reason == HumanIndividual.ASSIGN_OK else ": " + reason])
	if reason != HumanIndividual.ASSIGN_OK:
		var log_key := "%d|%s" % [int(job["id"]), reason]
		if not _logged_rejections.has(log_key):
			_logged_rejections[log_key] = true
			DebugLogging.print_merchant("[MERCHANT] Carovana #%d: \"%s\" non adatto a #%d %s: %s." % [
				int(job["id"]), String(job.get("name", "")), worker.id, worker.name, reason])
	return reason


# true se la task porta un grosso ai mercanti (serve la cavezza).
static func needs_halter(task: Task) -> bool:
	return task != null and MerchantVisitService.is_big_animal_key(String(task.context.get(MerchantVisitService.CONTEXT_LOAD_RESOURCE, "")))


# La task del lavoro `job` per `worker` (trattativa o carico); null se non si può.
static func build_task(ctx: GameContext, worker: HumanIndividual, job: Dictionary) -> Task:
	var party: VisitorParty = job.get("party")
	if party == null:
		return null
	if String(job.get("role", ROLE_NEGOTIATE)) == ROLE_DELIVER:
		return _build_deliver_task(ctx, worker, party, int(job.get("slot", 0)))
	var definition := TaskDefinitionCache.get_definition(TaskBuilderService.TRADE_NEGOTIATE_TASK_DEFINITION_PATH)
	if definition == null:
		return null
	return TaskFactory.build_task(definition, {
		"trade_merchant_position": MerchantVisitService.meeting_point(party) + TaskBuilderService.macro_offset(worker, party.macro_coords),
		"trade_negotiate_days": MerchantVisitService.NEGOTIATE_DAYS,
		MerchantVisitService.CONTEXT_PARTY_ID: party.id,
	})


# Carico per `worker` (zaino vuoto): la prima risorsa offerta (in ordine di nome) che resta da assegnare e che c'è in un
# magazzino, quanto ne entra nello zaino. null se nessuna.
static func _build_deliver_task(ctx: GameContext, worker: HumanIndividual, party: VisitorParty, slot: int) -> Task:
	if not worker.carried_resources.is_empty() or worker.max_carry_capacity <= 0.0:
		return null
	var definition := TaskDefinitionCache.get_definition(TaskBuilderService.BAND_DELIVER_TASK_DEFINITION_PATH
		if party.party_type == VisitorTypes.PartyType.BAND else TaskBuilderService.TRADE_DELIVER_TASK_DEFINITION_PATH)
	if definition == null:
		return null
	var others: Array = []
	var carriers := delivery_carriers(ctx, party.id)
	for carrier_slot in carriers:
		if carriers[carrier_slot] != worker:
			others.append(carriers[carrier_slot])
	var left := _left_to_assign(party, others)
	# Casse di spedizione (2026-12-13, ShippingCrateService): il carico si prende da una cassa di questa carovana, solo
	# quello che gli altri portatori non stanno già andando a prendere.
	var claimed := _claimed_from_crates(others, party.id)
	var names: Array = left.keys()
	names.sort()
	for resource_name in names:
		var quantity_left := int(left[resource_name])
		if quantity_left <= 0:
			continue
		# Animale venduto (passo 2a): uno per viaggio, dall'edificio che ne ha uno vendibile.
		if MerchantVisitService.is_animal_key(String(resource_name)):
			var animal_task := _build_animal_task(ctx, worker, party, slot, String(resource_name))
			if animal_task != null:
				return animal_task
			continue
		var space := MerchantVisitService.unit_space(resource_name)
		var units := quantity_left if space <= 0.0 else mini(quantity_left, floori(worker.max_carry_capacity / space + FoodSelectionService.UNIT_FIT_EPSILON))
		if units <= 0:
			continue
		var source := _crate_source(ctx, worker, party.id, String(resource_name), claimed)
		if source == null:
			continue
		units = mini(units, _crate_free(source, party.id, String(resource_name), claimed))
		var free_space := worker.max_carry_capacity - float(units) * maxf(0.0, space)
		var extra := _extra_load(left, names, String(resource_name), source, free_space, party.id, claimed)
		var task := TaskFactory.build_task(definition, {
			"transport_source_position": TaskBuilderService.building_arrival_point(worker, source),
			"transport_source_building": source,
			"transport_resource_name": resource_name,
			"transport_quantity": units,
			"trade_merchant_position": MerchantVisitService.meeting_point(party) + TaskBuilderService.macro_offset(worker, party.macro_coords),
			"trade_deliver_days": MerchantVisitService.DELIVER_DAYS,
			MerchantVisitService.CONTEXT_PARTY_ID: party.id,
			MerchantVisitService.CONTEXT_SLOT: slot,
			MerchantVisitService.CONTEXT_LOAD_RESOURCE: resource_name,
			MerchantVisitService.CONTEXT_LOAD_QUANTITY: units,
			CONTEXT_LOAD_EXTRA: extra,
		})
		if task != null:
			_add_mixed_retrieves(task, source, extra, String(resource_name))
		return task
	return null


# Carico misto: le altre voci di `left` (in ordine di `names`, animali esclusi) che `source` ha, quanto ne entra in
# `free_space`, al più HumanIndividual.MAX_CARRIED_VARIETIES - 1 voci oltre a `first_name`. nome -> quantità.
static func _extra_load(left: Dictionary, names: Array, first_name: String, source: Building, free_space: float, party_id: int, claimed: Dictionary) -> Dictionary:
	var extra: Dictionary = {}
	for resource_name in names:
		if extra.size() >= HumanIndividual.MAX_CARRIED_VARIETIES - 1 or free_space <= 0.0:
			break
		var load_name := String(resource_name)
		if load_name == first_name or MerchantVisitService.is_animal_key(load_name):
			continue
		var space := MerchantVisitService.unit_space(load_name)
		if space <= 0.0:
			continue
		var units := mini(mini(int(left[resource_name]), _crate_free(source, party_id, load_name, claimed)),
			floori(free_space / space + FoodSelectionService.UNIT_FIT_EPSILON))
		if units <= 0:
			continue
		extra[load_name] = units
		free_space -= float(units) * space
	return extra


# Merce delle casse di `party_id` che gli altri portatori (`others`) stanno andando a prendere e non hanno ancora preso:
# id edificio -> nome -> quantità, letta dai prelievi della loro consegna (passo in corso compreso: prende alla fine).
# Non dal contesto: TaskFactory toglie da task.context le chiavi usate per costruire i passi (transport_source_building).
static func _claimed_from_crates(others: Array, party_id: int) -> Dictionary:
	var claimed: Dictionary = {}
	for carrier in others:
		var task := _deliver_task_of(carrier as HumanIndividual, party_id)
		if task == null:
			continue
		for i in range(task.current_step_index, task.steps.size()):
			var retrieve := task.steps[i] as RetrieveAction
			if retrieve == null or retrieve.target_building == null:
				continue
			var by_name: Dictionary = claimed.get(retrieve.target_building.id, {})
			by_name[retrieve.resource_name] = int(by_name.get(retrieve.resource_name, 0)) + retrieve.quantity_requested
			claimed[retrieve.target_building.id] = by_name
	return claimed


# Quanto di `resource_name` resta da prendere nella cassa di `party_id` in `building`.
static func _crate_free(building: Building, party_id: int, resource_name: String, claimed: Dictionary) -> int:
	var taken := int((claimed.get(building.id, {}) as Dictionary).get(resource_name, 0))
	return maxi(ShippingCrateService.quantity_in(building, party_id, resource_name) - taken, 0)


# La cassa più vicina a `worker` con `resource_name` ancora da prendere; null se nessuna.
static func _crate_source(ctx: GameContext, worker: HumanIndividual, party_id: int, resource_name: String, claimed: Dictionary) -> Building:
	var best: Building = null
	var best_distance := INF
	var reachable := PathfindingService.reachability_for(worker)
	for building in ctx.world.buildings:
		if _crate_free(building, party_id, resource_name, claimed) <= 0:
			continue
		var distance := worker.position.distance_squared_to(SpatialSelectionService._position_relative_to(building, worker.home_macro_coords))
		if distance >= best_distance:
			continue
		if reachable.is_valid() and not reachable.call(building):
			continue
		best = building
		best_distance = distance
	return best


# Un Retrieve in più per ogni voce di `extra`, subito dopo il cammino al magazzino; tutti i Retrieve del carico accettano
# lo zaino già occupato (RetrieveAction.mixed_load). Il Retrieve della definizione resta l'ultimo prelievo: se dopo di lui
# addosso non c'è niente del carico, la Task finisce (2026-12-12, RetrieveAction.abort_if_load_empty) invece di andare a
# mani vuote dai visitatori; le voci tornano da assegnare.
static func _add_mixed_retrieves(task: Task, source: Building, extra: Dictionary, first_name: String) -> void:
	var load_names: Array = [first_name]
	load_names.append_array(extra.keys())
	task.context[RetrieveAction.CONTEXT_LOAD_NAMES] = load_names
	for step in task.steps:
		if step is RetrieveAction:
			(step as RetrieveAction).mixed_load = true
			(step as RetrieveAction).abort_if_load_empty = true
	if extra.is_empty():
		return
	var new_steps: Array[Action] = []
	var descriptions: Array[String] = []
	for resource_name in extra:
		new_steps.append(RetrieveAction.new(source, String(resource_name), int(extra[resource_name]), -1, false, false, null, true))
		descriptions.append(RETRIEVE_STEP_DESCRIPTION)
	# A costruzione lo step corrente è il cammino al magazzino: i Retrieve in più vanno subito dopo.
	task.insert_steps_after_current(new_steps, descriptions)


# Viaggio per un animale venduto: cammino all'edificio, presa (MerchantTakeAnimalAction), cammino ai mercanti, consegna.
static func _build_animal_task(ctx: GameContext, worker: HumanIndividual, party: VisitorParty, slot: int, key: String) -> Task:
	var building := MerchantVisitService.animal_source_building(ctx.game_data, ctx.world, key)
	if building == null:
		return null
	var definition := TaskDefinitionCache.get_definition(TaskBuilderService.TRADE_DELIVER_ANIMAL_TASK_DEFINITION_PATH)
	if definition == null:
		return null
	return TaskFactory.build_task(definition, {
		"transport_source_position": KeepAnimalAction.walk_point(worker, building),
		"trade_animal_building_id": building.id,
		"trade_animal_halter": MerchantVisitService.is_big_animal_key(key),
		"trade_merchant_position": MerchantVisitService.meeting_point(party) + TaskBuilderService.macro_offset(worker, party.macro_coords),
		"trade_deliver_days": MerchantVisitService.DELIVER_DAYS,
		MerchantVisitService.CONTEXT_PARTY_ID: party.id,
		MerchantVisitService.CONTEXT_SLOT: slot,
		MerchantVisitService.CONTEXT_LOAD_RESOURCE: key,
		MerchantVisitService.CONTEXT_LOAD_QUANTITY: 1,
	})


# Merci offerte ancora da portare tolte quelle già in viaggio con `carriers` (nome -> quantità, solo > 0). In viaggio
# (2026-12-13, stesso conto delle casse di spedizione): i prelievi che ogni portatore deve ancora fare più la merce che ha
# davvero addosso, non il carico previsto all'assegnazione. Così quello che un portatore ha mangiato dal suo carico (e la
# cassa ha rimpiazzato) torna da assegnare subito.
static func _left_to_assign(party: VisitorParty, carriers: Array) -> Dictionary:
	var left := MerchantVisitService.remaining_to_deliver(party)
	for carrier in carriers:
		var human := carrier as HumanIndividual
		var task := _deliver_task_of(human, party.id)
		if task == null:
			continue
		var in_flight: Dictionary = {}
		# Animale venduto: non passa dallo zaino, conta il carico previsto finché la consegna è aperta.
		var load_name := String(task.context.get(MerchantVisitService.CONTEXT_LOAD_RESOURCE, ""))
		if MerchantVisitService.is_animal_key(load_name):
			in_flight[load_name] = int(task.context.get(MerchantVisitService.CONTEXT_LOAD_QUANTITY, 0))
		for i in range(task.current_step_index, task.steps.size()):
			var retrieve := task.steps[i] as RetrieveAction
			if retrieve != null:
				in_flight[retrieve.resource_name] = int(in_flight.get(retrieve.resource_name, 0)) + retrieve.quantity_requested
		for resource_name in human.carried_resources:
			if left.has(resource_name):
				in_flight[resource_name] = int(in_flight.get(resource_name, 0)) + human.get_carried_quantity(String(resource_name))
		for resource_name in in_flight:
			if left.has(resource_name):
				left[resource_name] = int(left[resource_name]) - int(in_flight[resource_name])
				if int(left[resource_name]) <= 0:
					left.erase(resource_name)
	return left


# Chi porta un carico a questa carovana: posto -> HumanIndividual.
static func delivery_carriers(ctx: GameContext, party_id: int) -> Dictionary:
	var result: Dictionary = {}
	for member in ctx.individuals:
		var task := _deliver_task_of(member, party_id)
		if task != null:
			result[int(task.context.get(MerchantVisitService.CONTEXT_SLOT, 0))] = member
	return result


static func _deliver_task_of(member: HumanIndividual, party_id: int) -> Task:
	if member == null:
		return null
	for task in JobWorkScanService.open_tasks(member):
		if DELIVER_TASK_NAMES.has(task.task_name) and int(task.context.get(MerchantVisitService.CONTEXT_PARTY_ID, -1)) == party_id:
			return task
	return null


# Riga di stato della trattativa (al più ogni STATUS_LOG_HOURS ore di gioco per carovana): chi la ha, a che distanza e a
# che passo; nessuno = non ancora presa (tutti occupati, non adatti o mercanti irraggiungibili: i rifiuti hanno la loro riga).
static func _log_status(party: VisitorParty, current_workers: Array[HumanIndividual], now: float) -> void:
	var hour := floori(now * 24.0)
	if hour - int(_last_status_hour.get(party.id, -STATUS_LOG_HOURS)) < STATUS_LOG_HOURS:
		return
	_last_status_hour[party.id] = hour
	var hours_left := (float(party.deal.get(MerchantVisitService.DEAL_DEADLINE_DAY, now)) - now) * 24.0
	if current_workers.is_empty():
		DebugLogging.print_merchant("[MERCHANT] Carovana #%d: \"Tratta coi mercanti\" in lista, nessuno l'ha preso (scade tra %.1f ore)." % [
			party.id, hours_left])
		return
	var worker := current_workers[0]
	var meeting := MerchantVisitService.meeting_point(party) + TaskBuilderService.macro_offset(worker, party.macro_coords)
	var state := "in coda"
	if worker.current_task != null and worker.current_task.task_name == TASK_NAME:
		state = "in cammino" if worker.is_moving else "fermo (passo %d)" % worker.current_task.current_step_index
	DebugLogging.print_merchant("[MERCHANT] Carovana #%d: #%d %s ha \"Tratta coi mercanti\", %s, a %.1f microcelle dai mercanti (scade tra %.1f ore)." % [
		party.id, worker.id, worker.name, state, worker.position.distance_to(meeting), hours_left])


# [TRIBUTO] (2026-12-12, richiesta utente): al più ogni STATUS_LOG_HOURS ore per banda/carovana in consegna: cosa manca,
# quanto ce n'è nei magazzini (nella cella e in tutto il mondo: se cala, lo stanno consumando), chi porta cosa e a che
# passo, quanti posti aperti in lista e quante persone senza lavoro in questo momento.
static func _log_delivery_status(ctx: GameContext, party: VisitorParty, carriers: Dictionary, left: Dictionary, open_loads: int, now: float) -> void:
	if not DebugLogging.SHOW_TRIBUTE_LOGS:
		return
	var hour := floori(now * 24.0)
	if hour - int(_last_tribute_hour.get(party.id, -STATUS_LOG_HOURS)) < STATUS_LOG_HOURS:
		return
	_last_tribute_hour[party.id] = hour
	var remaining := MerchantVisitService.remaining_to_deliver(party)
	var cell_stock := BandTalkService.village_stock(party, ctx.world)
	var crated := ShippingCrateService.party_totals(ctx.world, party.id)
	var stock_parts: Array[String] = []
	for resource_name in remaining:
		stock_parts.append("%s: mancano %d, nelle casse %d, scorte del villaggio %d" % [resource_name, int(remaining[resource_name]),
			int(crated.get(resource_name, 0)), int(cell_stock.get(resource_name, 0))])
	var carrier_parts: Array[String] = []
	for slot in carriers:
		var member := carriers[slot] as HumanIndividual
		var task := _deliver_task_of(member, party.id)
		var state := "in coda"
		if task != null and member.current_task == task:
			state = "passo %d/%d" % [task.current_step_index + 1, task.steps.size()]
		carrier_parts.append("#%d %s (%s + %s, %s)" % [member.id, member.name,
			String(task.context.get(MerchantVisitService.CONTEXT_LOAD_RESOURCE, "?")) if task != null else "?",
			str(task.context.get(CONTEXT_LOAD_EXTRA, {})) if task != null else "{}", state])
	var idle := 0
	for member in ctx.individuals:
		if member.current_task == null and member.task_queue.is_empty():
			idle += 1
	var deadline := float(party.deal.get(MerchantVisitService.DEAL_DEADLINE_DAY, now))
	DebugLogging.print_tribute("[TRIBUTO] %s #%d (scade tra %.1f giorni): %s. Da assegnare: %s, posti aperti %d. Portatori: %s. Senza lavoro adesso: %d." % [
		"Banda" if party.party_type == VisitorTypes.PartyType.BAND else "Carovana", party.id, deadline - now,
		"; ".join(stock_parts) if not stock_parts.is_empty() else "niente da portare", str(left), open_loads,
		", ".join(carrier_parts) if not carrier_parts.is_empty() else "nessuno", idle])


# [TRIBUTO] (2026-12-12, richiesta utente: la merce presa dai portatori spariva senza arrivare alla banda): ogni portatore
# viene seguito, e a ogni cambio si scrive una riga: lavoro corrente (nome, passo e tipo di passo), lavori in coda e merce
# promessa nello zaino. Chi smette di portare resta seguito finché ha merce promessa nello zaino: si vede se la mangia,
# la riporta al magazzino o la lascia a terra.
static func _watch_carriers(ctx: GameContext, party: VisitorParty, carriers: Dictionary) -> void:
	var watched: Dictionary = _watched_carriers.get(party.id, {})
	for slot in carriers:
		var carrier := carriers[slot] as HumanIndividual
		if not watched.has(carrier.id):
			watched[carrier.id] = ""
	if watched.is_empty():
		return
	var offered: Dictionary = party.deal.get(MerchantVisitService.DEAL_OFFERED, {})
	var carrier_ids: Dictionary = {}
	for slot in carriers:
		carrier_ids[(carriers[slot] as HumanIndividual).id] = true
	for member_id in watched.keys():
		var member: HumanIndividual = null
		for individual in ctx.individuals:
			if individual.id == int(member_id):
				member = individual
				break
		if member == null:
			DebugLogging.print_tribute("[TRIBUTO] #%d: portatore #%d non c'è più (morto o andato via)." % [party.id, int(member_id)])
			watched.erase(member_id)
			continue
		var bag: Dictionary = {}
		for resource_name in member.carried_resources:
			if offered.has(resource_name):
				bag[resource_name] = int((member.carried_resources[resource_name] as Dictionary).get("quantity", 0))
		var is_carrier := carrier_ids.has(member.id)
		var line := "%s; lavoro %s; coda [%s]; merce promessa nello zaino %s" % [
			"porta" if is_carrier else "NON porta più", _task_trace(member.current_task), _queue_trace(member), str(bag)]
		if line != String(watched[member_id]):
			watched[member_id] = line
			DebugLogging.print_tribute("[TRIBUTO] #%d: #%d %s %s." % [party.id, member.id, member.name, line])
		if not is_carrier and bag.is_empty():
			DebugLogging.print_tribute("[TRIBUTO] #%d: #%d %s senza più merce promessa nello zaino, non lo seguo più." % [
				party.id, member.id, member.name])
			watched.erase(member_id)
	_watched_carriers[party.id] = watched


# "'nome' passo i/n (TipoPasso)" o "nessuno".
static func _task_trace(task: Task) -> String:
	if task == null or task.is_finished():
		return "nessuno"
	var action := task.get_current_action()
	var action_name := "?"
	if action != null and action.get_script() != null:
		action_name = String((action.get_script() as Script).get_global_name())
	return "'%s' passo %d/%d (%s)" % [task.task_name, task.current_step_index + 1, task.steps.size(), action_name]


static func _queue_trace(member: HumanIndividual) -> String:
	var names: Array[String] = []
	for task in member.task_queue:
		if task != null:
			names.append(String((task as Task).task_name))
	return ", ".join(names)


# Lavoratori del lavoro `job`: chi ha (in corso o in coda) la trattativa con la carovana, o il carico di quel posto.
static func workers(ctx: GameContext, job: Dictionary) -> Array[HumanIndividual]:
	var result: Array[HumanIndividual] = []
	var party_id := int(job["id"])
	var deliver := String(job.get("role", ROLE_NEGOTIATE)) == ROLE_DELIVER
	var slot := int(job.get("slot", -1))
	for member in ctx.individuals:
		for task in JobWorkScanService.open_tasks(member):
			if int(task.context.get(MerchantVisitService.CONTEXT_PARTY_ID, -1)) != party_id:
				continue
			if not deliver and task.task_name == TASK_NAME:
				result.append(member)
				break
			if deliver and DELIVER_TASK_NAMES.has(task.task_name) and int(task.context.get(MerchantVisitService.CONTEXT_SLOT, -1)) == slot:
				result.append(member)
				break
	return result
