class_name WorkFollowUpService
extends RefCounted

# Lavori che partono da soli dopo un altro lavoro (2026-10-18, refactoring GameScene blocco 5d — prima gestori di segnale
# in GameScene): macellazione dopo la caccia, trasporto dei mucchi a terra, prosecuzione delle serie di zona (caccia, cava,
# taglio), ripetizioni di trasporto e raccolta. La scena resta collegata ai segnali e delega qui, poi applica gli effetti
# (popup, icone, pannelli, collegamenti dei segnali delle task nuove). Le task si costruiscono con TaskBuilderService e si
# accodano con TaskQueueService (mai dalle assegnazioni dei comandi). Senza stato.


# --- macellazione dopo la caccia ---

# Richiesta di macellazione della carcassa appena fatta da `hunter` (HumanIndividualActionService.butcher_after_hunt_requested).
# Una sola macellazione per carcassa (se qualcuno ce l'ha già, in corso o in coda, non se ne accoda un'altra). Senza lama
# in cintura, cella o mucchio non disponibili, task non costruibile o età non ammessa, la carcassa resta a terra e la
# macella chi prende il lavoro dalla coda (CarcassJobProvider). Altrimenti la macellazione si accoda come seguito della caccia,
# anche a coda piena (è un seguito, fuori dal limite), con l'icona sulla carcassa.
static func butcher_after_hunt(ctx: GameContext, hunter: HumanIndividual, carcass: Dictionary, effects: GameEffects) -> void:
	var macro_coords := Vector2i(int(carcass.get("macro_x", 0)), int(carcass.get("macro_y", 0)))
	var microcell := Vector2i(int(carcass.get("micro_x", 0)), int(carcass.get("micro_y", 0)))
	var carcass_id: int = int(carcass.get("id", -1))
	HuntService.log_event(hunter, "richiesta macellazione ricevuta: carcassa #%d, da %s (%s)." % [
		carcass_id, String(carcass.get("requested_by", "origine sconosciuta")), HuntService.describe_now()
	])
	for member in ctx.individuals:
		var where := describe_butcher_task_for_carcass(member, carcass_id)
		if where != "":
			HuntService.log_event(hunter, "macellazione non accodata: la carcassa #%d ha già una macellazione — #%d %s, %s." % [
				carcass_id, member.id, member.name, where
			])
			return
	# Animale ucciso in un edificio con Attrezzeria (2026-12-04): basta la lama dell'edificio.
	var shelter_toolkit := DomesticAnimalSlaughterService.carcass_toolkit(ctx.world, carcass)
	var toolkit_blade := shelter_toolkit != null and BuildingToolkitService.covers(shelter_toolkit, TaskTypes.ToolCategory.BUTCHERING)
	if not toolkit_blade and ToolGateService.find_belt_slot_for(hunter, TaskTypes.ToolCategory.BUTCHERING) == -1:
		HuntService.log_event(hunter, "macellazione non accodata: nessuna lama in cintura, la carcassa resta a terra.")
		CommandFeedback.reject(hunter, GameContext.tr_text("hunt_no_knife_carcass_left").format({"name": hunter.name}), effects)
		return
	if GroundPileService.find_carcass(ctx.game_data, macro_coords, microcell, carcass_id).is_empty():
		return
	var cell: LiveMacroCell = ctx.live_cells.get(macro_coords)
	var pile := GroundPileService.find_at(ctx.game_data, macro_coords, microcell)
	if cell == null or cell.macro_state == null or pile == null:
		HuntService.log_event(hunter, "macellazione non accodata: cella o mucchio della carcassa #%d non disponibili, la carcassa resta a terra." % carcass_id)
		return
	var task := TaskBuilderService.build_butcher_task(
		hunter, pile, carcass_id, cell.macro_state, String(carcass.get("butcher_destination",
			# Carcassa senza destinazione (2026-10-22): la coppia predefinita, non più il focolare fisso.
			ButcherDestinationService.resolve_default(ctx.game_data.last_butcher_destination, ctx.world, ctx.folk)))
	)
	if task == null:
		HuntService.log_event(hunter, "macellazione non accodata: task non creata, la carcassa #%d resta a terra." % carcass_id)
		return
	effects.wire_task(GameEffects.WireKind.BUTCHER, task, hunter)
	# Caccia di zona (serie a obiettivo di carne): la carne di questa carcassa conta per la serie.
	if carcass.has("hunt_zone_series"):
		task.context[HuntZoneService.CONTEXT_MEAT_SERIES] = carcass["hunt_zone_series"]
	var hunter_age_band := ctx.age_band_of(hunter)
	for step in task.steps:
		if step.disallowed_age_bands.has(hunter_age_band):
			HuntService.log_event(hunter, "macellazione non accodata: età non ammessa, la carcassa #%d resta a terra." % carcass_id)
			return
	if hunter.task_queue.size() >= TaskQueueService.MAX_QUEUE_SIZE:
		HuntService.log_event(hunter, "macellazione avviata con la coda piena (%d/%d): seguito della caccia, fuori dal limite." % [
			hunter.task_queue.size(), TaskQueueService.MAX_QUEUE_SIZE
		])
	TaskQueueService.push_follow_up_task(hunter, task)
	effects.command_icon_at_microcell(macro_coords, microcell, "butcher")
	HuntService.log_event(hunter, "macellazione accodata sulla carcassa #%d (Task istanza %d, coda ora %d)." % [
		carcass_id, task.get_instance_id(), hunter.task_queue.size()
	])
	effects.refresh_panel(GameEffects.PanelKind.SELECTED_INDIVIDUAL)


# Caccia di gruppo (2026-11-11, richiesta utente): macellazione finita da `butcher`, i compagni che inseguivano la preda
# all'uccisione (request["helpers"], ButcherAction.CONTEXT_PENDING_HELPERS) vanno al mucchio e ne portano via un carico
# ciascuno, fino a mucchio vuoto, con la stessa destinazione della macellazione (focolare/essiccatoio/magazzino). Solo chi
# è libero in quel momento: senza task, in svago, in "Cerca lavoro" o in pattuglia di caccia senza una preda puntata (la
# pattuglia va in coda e riprende dopo). Gli altri no: il mucchio resta comunque nella lista dei lavori (PileJobProvider).
static func butcher_helpers(ctx: GameContext, butcher: HumanIndividual, request: Dictionary, effects: GameEffects) -> void:
	var macro_coords := Vector2i(int(request.get("macro_x", 0)), int(request.get("macro_y", 0)))
	var microcell := Vector2i(int(request.get("micro_x", 0)), int(request.get("micro_y", 0)))
	var pile := GroundPileService.find_at(ctx.game_data, macro_coords, microcell)
	var cell: LiveMacroCell = ctx.live_cells.get(macro_coords)
	if pile == null or pile.resources.is_empty() or cell == null or cell.macro_state == null:
		return
	var helper_ids: Array = request.get("helpers", [])
	var sent: PackedStringArray = []
	var skipped: PackedStringArray = []
	for member in ctx.individuals:
		if member == butcher or not helper_ids.has(member.id):
			continue
		if not _is_free_to_carry(member):
			skipped.append(member.name)
			continue
		var task := TaskBuilderService.build_pile_job_task(member, pile, cell.macro_state)
		if task == null:
			continue
		task.context[CONTEXT_BUTCHER_HELPER] = true
		if request.has("butcher_destination"):
			task.context[ButcherDestinationService.CONTEXT_KEY] = String(request["butcher_destination"])
		effects.wire_task(GameEffects.WireKind.PICKUP, task, member)
		if not member.assign_task(task, ctx.age_band_of(member)) or (member.current_task != task and not member.task_queue.has(task)):
			skipped.append(member.name)
			continue
		effects.wire_task(GameEffects.WireKind.STEP_SIGNALS, task, member)
		sent.append(member.name)
	if not sent.is_empty():
		effects.command_icon_at_microcell(macro_coords, microcell, "pickup")
		effects.refresh_panel(GameEffects.PanelKind.SELECTED_INDIVIDUAL)
	HuntService.log_event(butcher, "macellazione finita: aiutano a portare %s%s." % [
		", ".join(sent) if not sent.is_empty() else "nessuno",
		"" if skipped.is_empty() else " (occupati: %s)" % ", ".join(skipped)
	])


# Context del ritiro di un compagno di caccia (butcher_helpers): come i viaggi del macellatore, non chiude il mucchio
# alla lista dei lavori (PileJobProvider.collect_claims).
const CONTEXT_BUTCHER_HELPER := "butcher_helper_haul"


static func _is_free_to_carry(member: HumanIndividual) -> bool:
	if member.is_sick():
		return false
	var task := member.current_task
	if task == null or task.is_finished():
		return true
	if task.is_idle_activity or task.task_name == JobBoardService.SEEK_JOB_TASK_NAME:
		return true
	return HuntService.is_hunt_task(task) and task.is_suspendable \
			and int(task.context.get(HuntZoneService.CONTEXT_PREY_ID, -1)) < 0


# Dove `member` ha già una macellazione della carcassa `carcass_id` (task in corso e/o posizioni in coda); "" se nessuna.
static func describe_butcher_task_for_carcass(member: HumanIndividual, carcass_id: int) -> String:
	var places := PackedStringArray()
	if task_butchers_carcass(member.current_task, carcass_id):
		places.append("task in corso (istanza %d)" % member.current_task.get_instance_id())
	for i in range(member.task_queue.size()):
		if task_butchers_carcass(member.task_queue[i], carcass_id):
			places.append("in coda posizione %d (istanza %d)" % [i + 1, member.task_queue[i].get_instance_id()])
	return "; ".join(places)


static func task_butchers_carcass(task: Task, carcass_id: int) -> bool:
	if task == null or task.is_finished():
		return false
	for step in task.steps:
		if step is ButcherAction and (step as ButcherAction).carcass_id == carcass_id:
			return true
	return false


# --- mucchi a terra ---

# Trasporto al magazzino di un mucchio a terra appena lasciato (HumanIndividualActionService.ground_pile_haul_requested:
# demolizione, sgombero, "fino a svuotare" delle serie di cava e taglio). Un mucchio già vuoto di una serie di taglio fa
# proseguire la serie. Coda piena: il mucchio resta a terra. Solo le risorse che un magazzino raggiungibile accetta; senza
# nessuna, o (fino a svuotare) senza posto per un'unità, avviso: "serie interrotta" se il mucchio è di una serie, altrimenti
# il messaggio generico. Fino a svuotare: zona di raccolta di una microcella che si ripete finché il mucchio è vuoto.
static func ground_pile_haul(ctx: GameContext, carrier: HumanIndividual, pile_ref: Dictionary, effects: GameEffects) -> void:
	var game_data := ctx.game_data
	var macro_coords := Vector2i(int(pile_ref.get("macro_x", 0)), int(pile_ref.get("macro_y", 0)))
	var microcell := Vector2i(int(pile_ref.get("micro_x", 0)), int(pile_ref.get("micro_y", 0)))
	var pile := GroundPileService.find_at(game_data, macro_coords, microcell)
	var cell: LiveMacroCell = ctx.live_cells.get(macro_coords)
	if (pile == null or pile.resources.is_empty()) and pile_ref.has(CutZoneService.SERIES_ZONE_KEY):
		var emptied_series: Variant = pile_ref[CutZoneService.SERIES_ZONE_KEY]
		if emptied_series is Dictionary:
			continue_cut_series(ctx, carrier, (emptied_series as Dictionary).duplicate(), effects)
		return
	if pile == null or pile.resources.is_empty() or cell == null or cell.macro_state == null:
		temp_series_log(carrier, "consegna del mucchio %s non accodata: %s." % [str(pile_ref), "mucchio sparito o vuoto" if pile == null or pile.resources.is_empty() else "cella non caricata"])
		return
	if carrier.task_queue.size() >= TaskQueueService.MAX_QUEUE_SIZE:
		if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
			print("[GROUND PILE HAUL] #%d %s: coda piena, il mucchio #%d resta a terra." % [carrier.id, carrier.name, pile.id])
		return
	var resource_names := pile.get_resource_names()
	# Massimo delle scorte (2026-12-07): le risorse al massimo restano a terra, come se non avessero destinazione, ma senza
	# l'avviso "nessun deposito" (HumanIndividualActionService.split_at_max).
	var at_max := VillageStockService.names_at_max(game_data, ctx.world)
	var with_destination: Array[String] = []
	for resource_name in resource_names:
		if pile.get_quantity(resource_name) > 0 and not at_max.has(resource_name) and WarehouseSelectionService.find_best(
			ctx.world, carrier.position, carrier.home_macro_coords, resource_name, 1, [],
			PathfindingService.reachability_for(carrier)
		) != null:
			with_destination.append(resource_name)
	if with_destination.is_empty():
		if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
			print("[GROUND PILE HAUL] #%d %s: nessun magazzino raggiungibile accetta il contenuto del mucchio #%d, resta a terra." % [
				carrier.id, carrier.name, pile.id
			])
		if bool(pile_ref.get("until_empty", false)):
			var split := HumanIndividualActionService.split_at_max(resource_names)
			var no_storage: Array[String] = split["no_storage"]
			var no_storage_reason := HumanIndividualActionService.series_stop_reason_no_storage(no_storage) if not no_storage.is_empty() \
				else HumanIndividualActionService.series_stop_reason_stock_at_max(split["at_max"])
			if not quarry_pile_series_stopped(game_data, carrier, pile_ref, no_storage_reason, effects) \
					and not cut_pile_series_stopped(game_data, carrier, pile_ref, no_storage_reason, effects) \
					and not no_storage.is_empty():
				CommandFeedback.reject(carrier, HumanIndividualActionService.no_storage_message(carrier, no_storage), effects)
		return
	if bool(pile_ref.get("until_empty", false)):
		var carriable := false
		for resource_name in with_destination:
			if carrier.can_carry_one_unit_when_empty(resource_name):
				carriable = true
				break
		if not carriable:
			var no_room_reason := HumanIndividualActionService.series_stop_reason_no_room(with_destination)
			if not quarry_pile_series_stopped(game_data, carrier, pile_ref, no_room_reason, effects) \
					and not cut_pile_series_stopped(game_data, carrier, pile_ref, no_room_reason, effects):
				CommandFeedback.reject(carrier, HumanIndividualActionService.no_room_message(carrier, with_destination), effects)
			return
	var until_empty: bool = bool(pile_ref.get("until_empty", false))
	var task := TaskBuilderService.build_pickup_task(
		cell.macro_state, microcell, resource_names[0], -1, PickUpAction.CriterionKind.ALL, -1, until_empty, 0,
		PickUpAction.SourceKind.GROUND_PILE
	)
	if until_empty:
		var pile_units := 0
		for resource_name in resource_names:
			pile_units += pile.get_quantity(resource_name)
		var until_empty_zone := HaulZoneService.make_zone(
			macro_coords, Rect2i(microcell, Vector2i.ONE), PickUpAction.CriterionKind.ALL, -1, resource_names[0], -1,
			PickUpAction.SourceKind.GROUND_PILE, maxi(pile_units, 1)
		)
		until_empty_zone[HaulZoneService.UNTIL_EMPTY_KEY] = true
		# Le serie di cava e taglio, la zona di lavoro e l'etichetta del lavoro seguono il mucchio nelle ripetizioni.
		if pile_ref.has(QuarryZoneService.SERIES_ZONE_KEY):
			until_empty_zone[QuarryZoneService.SERIES_ZONE_KEY] = pile_ref[QuarryZoneService.SERIES_ZONE_KEY]
		if pile_ref.has(CutZoneService.SERIES_ZONE_KEY):
			until_empty_zone[CutZoneService.SERIES_ZONE_KEY] = pile_ref[CutZoneService.SERIES_ZONE_KEY]
		if pile_ref.has(CutZoneService.CONTEXT_WORK_AREA_ID):
			until_empty_zone[CutZoneService.CONTEXT_WORK_AREA_ID] = pile_ref[CutZoneService.CONTEXT_WORK_AREA_ID]
		if pile_ref.has(HaulZoneService.LABEL_TASK_KEY):
			until_empty_zone[HaulZoneService.LABEL_TASK_KEY] = pile_ref[HaulZoneService.LABEL_TASK_KEY]
		task.context[HaulZoneService.CONTEXT_KEY] = until_empty_zone
	task.context[HaulZoneService.JOB_DELIVERY_KEY] = true
	task.context[HaulZoneService.PILE_RESOURCE_KEY] = resource_names[0] if resource_names.size() == 1 else ""
	var carrier_age_band := ctx.age_band_of(carrier)
	for step in task.steps:
		if step.disallowed_age_bands.has(carrier_age_band):
			temp_series_log(carrier, "consegna del mucchio non accodata: età non ammessa.")
			return
	TaskQueueService.push_suspended_task(carrier, task)
	effects.wire_task(GameEffects.WireKind.PICKUP, task, carrier)
	# L'icona solo per i mucchi senza etichetta di lavoro (gli altri hanno già la loro riga nella lista).
	if not pile_ref.has(HaulZoneService.LABEL_TASK_KEY):
		effects.command_icon_at_microcell(macro_coords, microcell, "pickup")
	if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
		print("[GROUND PILE HAUL] #%d %s: trasporto del mucchio #%d al magazzino accodato (coda ora %d)." % [
			carrier.id, carrier.name, pile.id, carrier.task_queue.size()
		])
	effects.refresh_panel(GameEffects.PanelKind.SELECTED_INDIVIDUAL)


# --- serie di zona ---

# LOG TEMPORANEO (2026-11-07, prova serie di cava/taglio fermate dopo un'estrazione): da togliere dopo la prova.
static func temp_series_log(worker: HumanIndividual, text: String) -> void:
	if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
		print("[SERIE TEMP] #%d %s: %s" % [worker.id if worker != null else -1, worker.name if worker != null else "?", text])


# Coltello per la caccia di zona (la preda si macella subito): try_satisfy sulla lama; avviso se manca, salvo `silent`.
static func prepare_hunt_knife(ctx: GameContext, hunter: HumanIndividual, silent: bool, effects: GameEffects) -> bool:
	var required: Array[TaskTypes.ToolCategory] = [TaskTypes.ToolCategory.BUTCHERING]
	var gate := ToolGateService.try_satisfy(hunter, required, ctx.game_data)
	if gate["result"] == ToolGateService.Result.OK:
		return true
	if not silent:
		CommandFeedback.tool_gate_failure(hunter, gate, effects)
	return false


# Prossima caccia della serie di zona (HumanIndividualActionService.hunt_zone_series_continue_requested). Ordine del
# cassetto: solo se l'ordine è ancora preso (e se ne registra l'avanzamento). Zona non più di caccia: serie chiusa. Senza
# coltello: avviso e serie chiusa. Altrimenti la caccia successiva si accoda come seguito.
static func continue_hunt_series(ctx: GameContext, hunter: HumanIndividual, series: Dictionary, effects: GameEffects) -> void:
	if hunter == null or not ctx.individuals.has(hunter):
		return
	var drawer_order_id := int(series.get(DrawerOrderService.SERIES_KEY, -1))
	if drawer_order_id >= 0:
		var order := DrawerOrderService.find(ctx.game_data, drawer_order_id)
		if order.is_empty() or not bool(order.get("taken", false)):
			return
		order["done_seen"] = maxi(int(order.get("done_seen", 0)), int(series.get("delivered", 0)))
	var area := WorkAreaService.find_by_id(ctx.game_data, int(series.get("work_area_id", -1)))
	if area == null or not HuntZoneService.list_hunt_work_areas(ctx.game_data).has(area):
		HuntZoneService.log_event(hunter, "serie di caccia chiusa: zona non più disponibile per la caccia.")
		return
	var knife_rejection := HuntZoneService.get_hunt_rejection(hunter)
	if knife_rejection != "":
		HuntZoneService.log_event(hunter, "serie di caccia chiusa: %s" % knife_rejection)
		CommandFeedback.reject(hunter, knife_rejection, effects)
		return
	var task := TaskBuilderService.build_hunt_zone_task(area.id, series)
	if task == null:
		return
	if not prepare_hunt_knife(ctx, hunter, false, effects):
		return
	TaskQueueService.push_follow_up_task(hunter, task)
	HuntZoneService.log_event(hunter, "nuova caccia della serie accodata in %s #%d (%d/%d carne)." % [
		area.name, area.id, int(series.get("delivered", 0)), int(series.get("target", 0))
	])
	effects.refresh_panel(GameEffects.PanelKind.SELECTED_INDIVIDUAL)


# Prossimo sasso della serie di cava (quarry_zone_series_continue_requested): lo stesso sasso se è ancora disponibile,
# altrimenti il prossimo scelto dalla zona. Serie del cassetto: avanzamento registrato e prosegue solo se l'ordine è preso.
# Zona tolta, niente attrezzo per scavare o niente sassi: "serie interrotta".
static func continue_quarry_series(ctx: GameContext, worker: HumanIndividual, series: Dictionary, effects: GameEffects) -> void:
	var game_data := ctx.game_data
	if series.has(DrawerOrderService.SERIES_KEY):
		DrawerOrderService.note_progress(game_data, series)
		var drawer_order := DrawerOrderService.find(game_data, int(series[DrawerOrderService.SERIES_KEY]))
		if drawer_order.is_empty() or not bool(drawer_order.get("taken", false)):
			temp_series_log(worker, "cava: serie %s ferma, ordine #%d %s." % [str(series), int(series[DrawerOrderService.SERIES_KEY]), "sparito" if drawer_order.is_empty() else "non più preso"])
			return
	if worker == null or not ctx.individuals.has(worker) or QuarryZoneService.is_series_complete(series):
		temp_series_log(worker, "cava: serie %s finita o pipottino assente." % str(series))
		return
	temp_series_log(worker, "cava: prosegue la serie %s." % str(series))
	if QuarryZoneService.is_rock_series(series):
		continue_quarry_rock_series(ctx, worker, series, effects)
		return
	# Fonte della serie (2026-11-29): zone e attrezzo dipendono da lei (il fieno: zone "mow" e falcetto).
	var source := QuarryZoneService.get_series_source(series)
	var area := WorkAreaService.find_by_id(game_data, int(series.get("work_area_id", -1)))
	if area == null or not QuarryZoneService.list_work_areas_for_source(game_data, source).has(area):
		series_stopped(game_data, worker, QuarryZoneService.series_stopped_key(series), series, GameContext.tr_text("series_stop_zone_gone"), effects)
		return
	var tool := ExtractionSourceService.tool_category(source)
	if not ToolGateService.has_tool_for(worker, tool):
		series_stopped(game_data, worker, QuarryZoneService.series_stopped_key(series), series, GameContext.tr_text("series_stop_no_tool").format({
			"tools": ToolFetchService.describe_missing_categories([tool]),
		}), effects)
		return
	var macro_state := ctx.world.get_cell_state_at(area.macro_coords.x, area.macro_coords.y)
	var reserved := QuarryZoneService.collect_reserved_rocks(ctx.individuals)
	var available := QuarryZoneService.list_available_rocks(area, macro_state, worker, reserved, false, source)
	var last_rock := Vector2i(int(series.get("rock_x", -1)), int(series.get("rock_y", -1)))
	var rock: Variant = last_rock if available.has(last_rock) else QuarryZoneService.choose_rock(area, macro_state, worker, reserved, source)
	if rock == null:
		var stop_key := "series_stop_no_clay" if source == ExtractionSourceService.SOURCE_CLAY else "series_stop_no_rock"
		if source == ExtractionSourceService.SOURCE_HAY:
			stop_key = "series_stop_no_hay"
		series_stopped(game_data, worker, QuarryZoneService.series_stopped_key(series), series, GameContext.tr_text(stop_key), effects)
		return
	var task := TaskBuilderService.build_quarry_task(worker, area.macro_coords, rock, area.id, series, source)
	if task == null:
		return
	TaskQueueService.push_suspended_task(worker, task)
	effects.wire_task(GameEffects.WireKind.BUILD_STEPS, task, worker)
	effects.refresh_panel(GameEffects.PanelKind.SELECTED_INDIVIDUAL)


# Estrazione successiva della serie su una roccia sola (2026-11-15, popup del clic destro): sempre la stessa roccia. Roccia
# esaurita: la serie finisce senza messaggi (come la serie di cella del taglio). Niente attrezzo per scavare: "serie
# interrotta". Roccia presa da un altro pipottino: la serie si ferma lì, senza messaggi (non nello sgombero della microcella,
# ClearOrderService.SERIES_FLAG).
static func continue_quarry_rock_series(ctx: GameContext, worker: HumanIndividual, series: Dictionary, effects: GameEffects) -> void:
	var macro_coords := QuarryZoneService.get_rock_series_macro_coords(series)
	var rock := QuarryZoneService.get_rock_series_rock(series)
	var source := QuarryZoneService.get_series_source(series)
	var cell: LiveMacroCell = ctx.live_cells.get(macro_coords)
	if cell == null or cell.macro_state == null or ExtractionSourceService.get_remaining(source, cell.macro_state, rock) <= 0:
		temp_series_log(worker, "cava: serie %s, roccia esaurita o cella spenta." % str(series))
		return
	if not ToolGateService.has_tool_for(worker, ExtractionSourceService.tool_category(source)):
		series_stopped(ctx.game_data, worker, QuarryZoneService.series_stopped_key(series), series, GameContext.tr_text("series_stop_no_tool").format({
			"tools": ToolFetchService.describe_missing_categories([ExtractionSourceService.tool_category(source)]),
		}), effects)
		return
	# Sgombero della microcella: gli altri sulla stessa roccia lavorano con lui.
	var shared := ClearOrderService.is_clear_series(series)
	if not shared and QuarryZoneService.collect_reserved_rocks(ctx.individuals).has(QuarryZoneService.rock_reservation_key(macro_coords, rock)):
		temp_series_log(worker, "cava: serie %s, roccia presa da un altro." % str(series))
		return
	var task := TaskBuilderService.build_quarry_task(worker, macro_coords, rock, -1, series, source)
	if task == null:
		return
	TaskQueueService.push_suspended_task(worker, task)
	effects.wire_task(GameEffects.WireKind.BUILD_STEPS, task, worker)
	effects.refresh_panel(GameEffects.PanelKind.SELECTED_INDIVIDUAL)


# Prossima pianta della serie di taglio (cut_zone_series_continue_requested; anche da un mucchio di una serie già vuoto).
# Serie su una cella (taglia tutto qui): continue_cut_cell_series. Serie di zona: pianta scelta dalla zona con la resa
# della serie; zona tolta, niente attrezzo per tagliare o niente piante: "serie interrotta".
static func continue_cut_series(ctx: GameContext, worker: HumanIndividual, series: Dictionary, effects: GameEffects) -> void:
	var game_data := ctx.game_data
	if series.has(DrawerOrderService.SERIES_KEY):
		DrawerOrderService.note_progress(game_data, series)
		var drawer_order := DrawerOrderService.find(game_data, int(series[DrawerOrderService.SERIES_KEY]))
		if drawer_order.is_empty() or not bool(drawer_order.get("taken", false)):
			temp_series_log(worker, "taglio: serie %s ferma, ordine #%d %s." % [str(series), int(series[DrawerOrderService.SERIES_KEY]), "sparito" if drawer_order.is_empty() else "non più preso"])
			return
	if worker == null or not ctx.individuals.has(worker) or CutZoneService.is_series_complete(series):
		temp_series_log(worker, "taglio: serie %s finita o pipottino assente." % str(series))
		return
	temp_series_log(worker, "taglio: prosegue la serie %s." % str(series))
	if CutZoneService.is_cell_series(series):
		continue_cut_cell_series(ctx, worker, series, effects)
		return
	var area := WorkAreaService.find_by_id(game_data, int(series.get("work_area_id", -1)))
	if area == null or not CutZoneService.list_cut_work_areas(game_data).has(area):
		series_stopped(game_data, worker, CutZoneService.SERIES_STOPPED_KEY, series, GameContext.tr_text("series_stop_zone_gone"), effects)
		return
	if not ToolGateService.has_tool_for(worker, TaskTypes.ToolCategory.CHOPPING):
		series_stopped(game_data, worker, CutZoneService.SERIES_STOPPED_KEY, series, GameContext.tr_text("series_stop_no_tool").format({
			"tools": ToolFetchService.describe_missing_categories([TaskTypes.ToolCategory.CHOPPING]),
		}), effects)
		return
	var plant := CutZoneService.choose_plant(
		area, ctx.live_cells, worker, CutZoneService.collect_reserved_plants(ctx.individuals),
		String(series.get(CutZoneService.SERIES_YIELD_KEY, ""))
	)
	if plant.is_empty():
		series_stopped(game_data, worker, CutZoneService.SERIES_STOPPED_KEY, series, GameContext.tr_text("series_stop_no_plant"), effects)
		return
	var task := TaskBuilderService.build_cut_task(worker, plant, area.id, series)
	if task == null:
		return
	TaskQueueService.push_suspended_task(worker, task)
	effects.wire_task(GameEffects.WireKind.BUILD_STEPS, task, worker)
	effects.refresh_panel(GameEffects.PanelKind.SELECTED_INDIVIDUAL)


# Serie "taglia tutto qui" su una cella: la prossima pianta del lotto; finite le piante la serie si chiude in silenzio.
# Senza attrezzo per tagliare: "serie interrotta".
static func continue_cut_cell_series(ctx: GameContext, worker: HumanIndividual, series: Dictionary, effects: GameEffects) -> void:
	var plant := CutZoneService.choose_plant_in_lot(
		ctx.live_cells, CutZoneService.get_cell_series_macro_coords(series), CutZoneService.get_cell_series_lot(series),
		worker, CutZoneService.collect_reserved_plants(ctx.individuals)
	)
	if plant.is_empty():
		return
	if not ToolGateService.has_tool_for(worker, TaskTypes.ToolCategory.CHOPPING):
		series_stopped(ctx.game_data, worker, CutZoneService.SERIES_STOPPED_KEY, series, GameContext.tr_text("series_stop_no_tool").format({
			"tools": ToolFetchService.describe_missing_categories([TaskTypes.ToolCategory.CHOPPING]),
		}), effects)
		return
	var task := TaskBuilderService.build_cut_task(worker, plant, -1, series)
	if task == null:
		return
	TaskQueueService.push_suspended_task(worker, task)
	effects.wire_task(GameEffects.WireKind.BUILD_STEPS, task, worker)
	effects.refresh_panel(GameEffects.PanelKind.SELECTED_INDIVIDUAL)


# Pesca successiva della serie di pesca in zona (fish_zone_series_continue_requested, 2026-10-31): a fine Task, dopo una
# consegna o un punto vuoto. Serie completa: niente. Motivo di fermata scritto dalla pesca (zona senza pesci, lenza rotta
# senza ricambio, zaino pieno a mani vuote), zona tolta, lenza mancante o nessun punto libero: "serie interrotta" (come la
# cava e la caccia: dalla barra la lenza non si va a prendere in deposito). Altrimenti la pesca successiva sul punto
# migliore della zona si accoda come seguito, con i pesci in mano.
static func continue_fish_series(ctx: GameContext, worker: HumanIndividual, series: Dictionary, effects: GameEffects) -> void:
	if worker == null or not ctx.individuals.has(worker):
		return
	# Ordine del cassetto (2026-10-31, passo 4): pesci consegnati annotati sull'ordine, che a serie finita sparisce; ordine
	# tolto o rimesso in coda (Rimetti in coda, X) = la serie non continua. Interrotta qui sotto: torna in coda da sé
	# (settle_zone_orders, nessuno la porta più) con quello che resta.
	if series.has(DrawerOrderService.SERIES_KEY):
		DrawerOrderService.note_progress(ctx.game_data, series)
		var drawer_order := DrawerOrderService.find(ctx.game_data, int(series[DrawerOrderService.SERIES_KEY]))
		if not FishZoneService.is_series_complete(series) and (drawer_order.is_empty() or not bool(drawer_order.get("taken", false))):
			return
	if FishZoneService.is_series_complete(series):
		_log_fish(worker, "serie completata %d/%d." % [int(series.get("delivered", 0)), int(series.get("target", 0))])
		return
	var stop_reason := String(series.get("stop_reason", ""))
	var area := WorkAreaService.find_by_id(ctx.game_data, int(series.get("work_area_id", -1)))
	if stop_reason == "" and (area == null or not FishZoneService.list_fish_work_areas(ctx.game_data).has(area)):
		stop_reason = GameContext.tr_text("series_stop_zone_gone")
	if stop_reason == "" and not ToolGateService.has_tool_for(worker, TaskTypes.ToolCategory.FISHING):
		stop_reason = GameContext.tr_text("series_stop_no_tool").format({
			"tools": ToolFetchService.describe_missing_categories([TaskTypes.ToolCategory.FISHING]),
		})
	var spot: Variant = null
	if stop_reason == "":
		spot = FishZoneService.choose_spot(area, worker, FishZoneService.collect_reserved_spots(ctx.individuals))
		if spot == null:
			stop_reason = GameContext.tr_text("fish_series_stop_no_fish")
	if stop_reason != "":
		_fish_series_stopped(worker, series, stop_reason, effects)
		return
	var task := FishCommandService.build_task(ctx, worker, area.macro_coords, spot, area.id, series)
	if task == null:
		return
	TaskQueueService.push_follow_up_task(worker, task)
	FishCommandService.wire(task, worker, effects)
	_log_fish(worker, "serie %d/%d, prossima pesca in %s %s, %d in mano." % [
		int(series.get("delivered", 0)), int(series.get("target", 0)), str(area.macro_coords), str(spot), int(series.get("in_hand", 0))
	])
	effects.refresh_panel(GameEffects.PanelKind.SELECTED_INDIVIDUAL)


static func _log_fish(worker: HumanIndividual, text: String) -> void:
	if DebugLogging.ENABLED and DebugLogging.SHOW_FISH_LOGS:
		print("[FISH] #%d %s: %s" % [worker.id, worker.name, text])


# Avviso "pesca interrotta a 4/10: motivo" (conteggio dei pesci consegnati).
static func _fish_series_stopped(worker: HumanIndividual, series: Dictionary, reason: String, effects: GameEffects) -> void:
	var counts := {"done": int(series.get("delivered", 0)), "target": int(series.get("target", 0))}
	_log_fish(worker, "serie interrotta a %d/%d: %s." % [counts["done"], counts["target"], reason])
	CommandFeedback.reject(worker, HumanIndividualActionService.series_stopped_message(worker, FishZoneService.SERIES_STOPPED_KEY, counts, reason), effects)


# Serie interrotta (cava: QuarryZoneService.SERIES_STOPPED_KEY; taglio: CutZoneService.SERIES_STOPPED_KEY): avanzamento
# dell'eventuale ordine del cassetto registrato, poi l'avviso con il motivo.
static func series_stopped(
	game_data: GameData, worker: HumanIndividual, stopped_key: String, series: Dictionary, reason: String, effects: GameEffects
) -> void:
	temp_series_log(worker, "serie interrotta (%s): %s — %s." % [stopped_key, reason, str(series)])
	DrawerOrderService.note_progress(game_data, series)
	CommandFeedback.reject(worker, HumanIndividualActionService.series_stopped_message(worker, stopped_key, series, reason), effects)


# Mucchio di una serie di cava non finita: "serie interrotta" e true; false se il mucchio non è di una serie di cava (o la
# serie è già completa), così il chiamante dà il suo avviso.
static func quarry_pile_series_stopped(
	game_data: GameData, worker: HumanIndividual, pile_ref: Dictionary, reason: String, effects: GameEffects
) -> bool:
	var series: Variant = pile_ref.get(QuarryZoneService.SERIES_ZONE_KEY, {})
	if not (series is Dictionary) or (series as Dictionary).is_empty():
		return false
	if not QuarryZoneService.is_series_complete(series):
		series_stopped(game_data, worker, QuarryZoneService.series_stopped_key(series), series, reason, effects)
		return true
	return false


# Stessa regola per un mucchio di una serie di taglio.
static func cut_pile_series_stopped(
	game_data: GameData, worker: HumanIndividual, pile_ref: Dictionary, reason: String, effects: GameEffects
) -> bool:
	var series: Variant = pile_ref.get(CutZoneService.SERIES_ZONE_KEY, {})
	if not (series is Dictionary) or (series as Dictionary).is_empty():
		return false
	if not CutZoneService.is_series_complete(series):
		series_stopped(game_data, worker, CutZoneService.SERIES_STOPPED_KEY, series, reason, effects)
		return true
	return false


# --- ripetizioni ---

# Ripetizione del trasporto dopo una consegna (UnloadAction.transport_delivered): solo con la ripetizione attiva, sotto
# il numero massimo di ripetizioni, con ancora qualcosa da portare, sorgente e destinazione valide, risorsa ancora nella
# sorgente, posto nella destinazione e coda non piena. Il viaggio successivo si accoda (sospeso).
static func repeat_transport(ctx: GameContext, owner: HumanIndividual, context: Dictionary, delivered: int, effects: GameEffects) -> void:
	if owner == null or not TaskRepeatRules.is_enabled(context) or delivered <= 0:
		return
	var repeats_done: int = TaskRepeatRules.get_count(context)
	# Sgombero delle macerie (2026-10-18): si ripete finché le macerie hanno detriti, senza il tetto dei viaggi, verso la
	# Fossa più vicina con posto (riscelta a ogni viaggio: se quella di prima si è riempita, la successiva).
	if bool(context.get(WasteDisposalService.CONTEXT_DEBRIS_CLEARING, false)):
		_repeat_rubble_clearing(ctx, owner, context, repeats_done, effects)
		return
	if repeats_done >= TaskRepeatRules.MAX_REPEATS:
		return
	var resource_name: String = String(context.get("transport_delivery_resource", ""))
	var remaining: int = int(context.get("transport_requested_remaining", 0)) - delivered
	if resource_name == "" or remaining <= 0:
		return
	var source_building := _find_building(ctx.world, int(context.get("transport_source_id", -1)))
	var destination_building := _find_building(ctx.world, int(context.get("transport_destination_id", -1)))
	if source_building == null or destination_building == null or source_building.is_demolished or not source_building.is_complete:
		return
	if BuildingStorageService.get_available_quantity(source_building, resource_name) <= 0:
		return
	var trip_target: int = TaskBuilderService.transport_trip_target(destination_building, resource_name, remaining)
	if trip_target <= 0:
		return
	if owner.task_queue.size() >= TaskQueueService.MAX_QUEUE_SIZE:
		if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
			print("[TRANSPORT] #%d %s: ripetizione %d non accodata - coda piena (%d)." % [
				owner.id, owner.name, repeats_done + 1, TaskQueueService.MAX_QUEUE_SIZE
			])
		return
	var repeat_task := TaskBuilderService.build_transport_task(
		owner, source_building, destination_building, resource_name, trip_target, remaining, true, repeats_done + 1
	)
	# Trasporto verso la rastrelliera ordinato dal gestore delle scorte: la ripetizione resta sua.
	if context.has(WarehouseManagerService.STOCK_DRY_KEY):
		repeat_task.context[WarehouseManagerService.STOCK_DRY_KEY] = context[WarehouseManagerService.STOCK_DRY_KEY]
	# Eccedenza da buttare (2026-10-18): anche la ripetizione resta del gestore delle scorte.
	if context.has(WarehouseManagerService.STOCK_WASTE_KEY):
		repeat_task.context[WarehouseManagerService.STOCK_WASTE_KEY] = context[WarehouseManagerService.STOCK_WASTE_KEY]
	# Combustibile e Attrezzerie (2026-10-18): anche le loro ripetizioni restano del gestore delle scorte (conteggio "in
	# viaggio").
	for manager_key in [FuelStockService.FUEL_TARGET_KEY, ToolkitStockService.TOOLKIT_TARGET_KEY, ToolkitStockService.TOOLKIT_TOOL_KEY]:
		if context.has(manager_key):
			repeat_task.context[manager_key] = context[manager_key]
	TaskQueueService.push_suspended_task(owner, repeat_task)
	effects.wire_storage_task(repeat_task, owner)
	if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
		print("[TRANSPORT] #%d %s: ripetizione %d/%d accodata - consegnate %d, residuo %d, obiettivo del viaggio %d." % [
			owner.id, owner.name, repeats_done + 1, TaskRepeatRules.MAX_REPEATS, delivered, remaining, trip_target
		])


# Ripetizione della raccolta (PickUpAction.repeat_requested): una zona fuori dalle zone di lavoro richiede la sua
# macrocella viva; coda piena: niente ripetizione. La raccolta successiva si accoda (sospesa).
static func repeat_pickup(ctx: GameContext, owner: HumanIndividual, next_repeat_count: int, zone: Dictionary, effects: GameEffects) -> void:
	if owner == null or zone.is_empty():
		return
	if not HaulZoneService.is_work_area_zone(zone):
		var repeat_cell: LiveMacroCell = ctx.live_cells.get(HaulZoneService.get_macro_coords(zone))
		if repeat_cell == null or repeat_cell.macro_state == null:
			return
	if owner.task_queue.size() >= TaskQueueService.MAX_QUEUE_SIZE:
		if DebugLogging.ENABLED and DebugLogging.SHOW_PICKUP_LOGS:
			print("[PICKUP] #%d %s: ripetizione %d non accodata — coda piena (%d)." % [
				owner.id, owner.name, next_repeat_count, TaskQueueService.MAX_QUEUE_SIZE
			])
		return
	var repeat_task := TaskBuilderService.build_haul_zone_task(zone, true, next_repeat_count)
	TaskQueueService.push_suspended_task(owner, repeat_task)
	effects.wire_task(GameEffects.WireKind.HAUL_ZONE, repeat_task, owner)


static func _find_building(world: World, building_id: int) -> Building:
	if world == null:
		return null
	for building in world.buildings:
		if building.id == building_id:
			return building
	return null


static func _repeat_rubble_clearing(ctx: GameContext, owner: HumanIndividual, context: Dictionary, repeats_done: int, effects: GameEffects) -> void:
	# Sorgente ancora con un lavoro aperto: macerie da sgomberare o Fossa in svuotamento (2026-10-18).
	var rubble := _find_building(ctx.world, int(context.get("transport_source_id", -1)))
	# Sorgente finita (macerie svuotate e tolte): si prosegue sulle macerie da sgomberare vicine (edificio grande).
	if rubble == null or rubble.is_demolished or WasteDisposalService.get_debris(rubble) <= 0:
		rubble = WasteDisposalService.find_next_rubble(ctx.world, context.get(WasteDisposalService.CONTEXT_DEBRIS_SOURCE_CELL, {}))
	if rubble == null or rubble.is_demolished or not WasteDisposalService.has_debris_job(rubble):
		return
	if owner.task_queue.size() >= TaskQueueService.MAX_QUEUE_SIZE:
		return
	var repeat_task := WasteDisposalService.build_debris_clearing_task(ctx.world, owner, rubble)
	if repeat_task == null:
		return
	TaskRepeatRules.write(repeat_task.context, true, repeats_done + 1)
	TaskQueueService.push_suspended_task(owner, repeat_task)
	effects.wire_storage_task(repeat_task, owner)
