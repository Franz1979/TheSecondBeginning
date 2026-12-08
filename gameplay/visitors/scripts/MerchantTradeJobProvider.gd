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
# Log [MERCHANT] dello stato del lavoro (2026-11-29, prima prova: nessuno arrivava e non si capiva perché): al più una
# riga per carovana ogni STATUS_LOG_HOURS ore di gioco, e ogni motivo di rifiuto nuovo una volta sola per carovana.
const STATUS_LOG_HOURS: int = 2

# id carovana -> ultima ora di gioco (assoluta) con la riga di stato.
static var _last_status_hour: Dictionary = {}
# "id carovana|motivo" -> true: motivi di rifiuto già scritti.
static var _logged_rejections: Dictionary = {}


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
		var source := WarehouseSelectionService.find_source_for_retrieval(
			ctx.world, worker.position, worker.home_macro_coords, resource_name, [], 1, worker.id, Callable(), true
		)
		if source == null:
			continue
		return TaskFactory.build_task(definition, {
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
		})
	return null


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


# Merci offerte ancora da portare tolte quelle già in viaggio con `carriers` (nome -> quantità, solo > 0).
static func _left_to_assign(party: VisitorParty, carriers: Array) -> Dictionary:
	var left := MerchantVisitService.remaining_to_deliver(party)
	for carrier in carriers:
		var task := _deliver_task_of(carrier as HumanIndividual, party.id)
		if task == null:
			continue
		var resource_name := String(task.context.get(MerchantVisitService.CONTEXT_LOAD_RESOURCE, ""))
		if left.has(resource_name):
			left[resource_name] = int(left[resource_name]) - int(task.context.get(MerchantVisitService.CONTEXT_LOAD_QUANTITY, 0))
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
