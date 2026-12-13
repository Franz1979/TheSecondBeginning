class_name ChiefProcessionService
extends RefCounted

# Corteo del capo (2026-12-13, decisioni utente). Scelto il capo nella finestra dell'elezione, il nuovo capo va dal Cerchio
# alla sua Capanna e tutti i presenti all'elezione lo seguono in fila (ProcessionService, come il funerale). La famiglia
# del capo entra nella Capanna all'arrivo (Village.chief_procession non vuoto = trasloco sospeso,
# AssignHouseService._assign_chief_houses).
# Passo 1: corteo, arrivo, casi storti. Passo 2: all'arrivo l'acclamazione (rito chief_acclaim alla Capanna, un'ora, icona
# e grida crowd_cheering_1, solo scena); le stesse grida alla partenza (sound_emitter).
# Nei casi storti niente acclamazione.
# Casi storti: Capanna non raggiungibile o capo malato = niente corteo, trasloco subito; il capo lascia il corteo
# (bisogno urgente, fuga dalla banda) = corteo sciolto, trasloco; non arrivato in MAX_DAYS = corteo sciolto, trasloco.

const TASK_DEFINITION_PATH := "res://gameplay/scripts/tasks/definitions/chief_procession.tres"
const TASK_NAME := "task_chief_procession_name"
const CONTEXT_POSITION := "chief_procession_position"
# Chiavi di Village.chief_procession.
const PENDING := "pending"
const CHIEF_ID := "chief_id"
const HUT_ID := "hut_id"
const SINCE := "since"
const MAX_DAYS: float = 0.5
# Arrivato: entro questa distanza (microcelle) dalla meta.
const ARRIVED_DISTANCE: float = 2.0
# Convocati al corteo fino a questa distanza dal capo (microcelle).
const MAX_FOLLOW_DISTANCE: float = 40.0
const ACCLAIM_RITE_ID := "chief_acclaim"
# GameScene: Callable(macro: Vector2i, point: Vector2) — grida di festa alla partenza del corteo.
static var sound_emitter: Callable = Callable()


# Convocati all'acclamazione: i presenti all'elezione (e il capo, che la guida).
static func is_convoked(member: HumanIndividual) -> bool:
	var village := member.village_ref
	return village != null and (village.chief_election_present_ids.has(member.id) or member.id == village.chief_individual_id)


# Fine dell'acclamazione (SocialRiteService._finish): i presenti all'elezione non servono più.
static func on_acclaim_finished(hut: Building) -> void:
	var folk := GameSettings.active_human_folk
	var village: Village = folk.find_village(hut.village_id) if folk != null else null
	if village != null:
		village.chief_election_present_ids.clear()
	ChiefElectionService.log_event("acclamazione del capo alla Capanna #%d finita." % hut.id)


# Dopo la scelta nella finestra (GameScene._on_chief_chosen): parte il corteo o, se non si può, il trasloco subito.
static func start(ctx: GameContext, village: Village, chief: HumanIndividual, now: float, effects: GameEffects) -> void:
	if village == null or chief == null or village.chief_procession.is_empty():
		return
	var hut := ChiefRevoltService.find_chief_hut(ctx.world, village)
	var reason := _skip_reason(ctx, village, chief, hut)
	if reason != "":
		_finish(ctx, village, "niente corteo (%s)" % reason)
		return
	var macro := Vector2i(hut.macro_x, hut.macro_y)
	var goal := _goal(hut, chief)
	var definition := TaskDefinitionCache.get_definition(TASK_DEFINITION_PATH)
	var task := TaskFactory.build_task(definition, {CONTEXT_POSITION: goal + TaskBuilderService.macro_offset(chief, macro)}) \
		if definition != null else null
	if task == null:
		_finish(ctx, village, "compito del corteo non creato")
		return
	var request := AssignRequest.create(chief, task, "task_activity_chief_procession").at_point(macro, goal, "council")
	if not AssignService.commit(request, ctx.age_band_of(chief), effects) or chief.current_task != task:
		_finish(ctx, village, "il capo non può partire")
		return
	village.chief_procession = {CHIEF_ID: chief.id, HUT_ID: hut.id, SINCE: now}
	var followers: Array = []
	for raw in ctx.individuals:
		var member := raw as HumanIndividual
		if member != null and member.id != chief.id and village.chief_election_present_ids.has(member.id):
			followers.append(member)
	var results := ProcessionService.convoke(chief, task, followers, hut, GameContext.tr_text("task_activity_chief_procession"),
		MAX_FOLLOW_DISTANCE)
	var joined := 0
	for result in results:
		if String(result["outcome"]) == ProcessionService.OUTCOME_CONVOKED:
			joined += 1
	ChiefElectionService.log_event("CORTEO: il capo #%d %s va alla Capanna #%d, lo seguono %d presenti su %d." % [
		chief.id, chief.name, hut.id, joined, followers.size()])
	if sound_emitter.is_valid():
		sound_emitter.call(chief.home_macro_coords, chief.position)


# Ogni secondo (GameSimulation): arrivo, capo che ha lasciato il corteo, tempo scaduto.
static func tick(ctx: GameContext, now: float) -> void:
	var folk := GameSettings.active_human_folk
	if folk == null:
		return
	for village in folk.villages:
		var state := village.chief_procession
		if state.is_empty():
			continue
		# Scelta fatta ma corteo mai partito (caricamento a metà): trasloco.
		if bool(state.get(PENDING, false)):
			_finish(ctx, village, "corteo mai partito")
			continue
		var chief := _find(ctx.individuals, int(state.get(CHIEF_ID, -1)))
		var hut := _find_building(ctx.world, int(state.get(HUT_ID, -1)))
		if chief == null or hut == null or not RiteService.is_building_usable(hut):
			_finish(ctx, village, "capo o Capanna non più disponibili")
			continue
		var walking := chief.current_task != null and not chief.current_task.is_finished() \
			and chief.current_task.task_name == TASK_NAME
		if walking and now - float(state.get(SINCE, now)) > MAX_DAYS:
			chief.stop(false)
			_finish(ctx, village, "non arrivato in mezza giornata")
			continue
		if walking:
			continue
		var arrived := chief.home_macro_coords == Vector2i(hut.macro_x, hut.macro_y) \
			and chief.position.distance_to(_goal(hut, chief)) <= ARRIVED_DISTANCE
		_finish(ctx, village, "arrivato alla Capanna" if arrived else "il capo ha lasciato il corteo")
		if arrived:
			_start_acclaim(ctx, village, chief, hut)


# Acclamazione all'arrivo (passo 2): rito alla Capanna, guidato dal capo. Non parte (rito già in corso…) = niente scena.
static func _start_acclaim(ctx: GameContext, village: Village, chief: HumanIndividual, hut: Building) -> void:
	var rules := RiteService.get_rules(ACCLAIM_RITE_ID) as SocialRiteRules
	var rejection := "regole non trovate" if rules == null \
		else SocialRiteService.start(chief, hut, rules, ctx.individuals, ctx.game_data, ctx.world)
	if rejection != "":
		village.chief_election_present_ids.clear()
		ChiefElectionService.log_event("acclamazione del capo non partita (%s)." % rejection)
		return
	ChiefElectionService.log_event("acclamazione del capo #%d %s alla Capanna #%d." % [chief.id, chief.name, hut.id])


# Perché il corteo non parte ("" = parte).
static func _skip_reason(ctx: GameContext, village: Village, chief: HumanIndividual, hut: Building) -> String:
	if hut == null:
		return "nessuna Capanna del capo in servizio"
	if chief.is_sick() or chief.is_captive() or chief.current_health < chief.max_health * CombatService.SLOW_HEALTH_RATIO:
		return "capo malato o ferito"
	if chief.home_macro_coords != Vector2i(hut.macro_x, hut.macro_y):
		return "capo in un'altra macrocella"
	var cell := PathfindingService.get_live_cell(chief.home_macro_coords)
	if cell == null or cell.path_grid == null:
		return "macrocella non attiva"
	var target := BuildingFootprint.center_micro(hut)
	if PathfindingService.nearest_reachable_microcell(cell, Vector2i(chief.position.floor()), Vector2i(target.floor())) \
			== PathfindingService.NO_POCKET_EXIT:
		return "Capanna non raggiungibile"
	return ""


# Meta del capo: il punto raggiungibile più vicino al centro della Capanna (davanti alla porta, nello spiazzo).
static func _goal(hut: Building, chief: HumanIndividual) -> Vector2:
	var target := BuildingFootprint.center_micro(hut)
	var cell := PathfindingService.get_live_cell(Vector2i(hut.macro_x, hut.macro_y))
	if cell == null or cell.path_grid == null:
		return target
	var found := PathfindingService.nearest_reachable_microcell(cell, Vector2i(chief.position.floor()), Vector2i(target.floor()))
	return target if found == PathfindingService.NO_POCKET_EXIT else Vector2(found) + Vector2(0.5, 0.5)


# Fine del corteo (o niente corteo): la famiglia entra nella Capanna.
# I presenti all'elezione restano per l'acclamazione (cancellati da _start_acclaim o on_acclaim_finished), altrimenti via.
static func _finish(ctx: GameContext, village: Village, why: String) -> void:
	village.chief_procession = {}
	if why != "arrivato alla Capanna":
		village.chief_election_present_ids.clear()
	ChiefElectionService.log_event("corteo del capo di %s finito: %s; la famiglia entra nella Capanna." % [
		village.get_display_name(), why])
	AssignHouseService.assign_pending_residents(ctx.world, ctx.individuals, ctx.game_data.get_absolute_day(), {},
		"corteo del capo: %s" % why)


static func _find(individuals: Array, individual_id: int) -> HumanIndividual:
	for raw in individuals:
		var member := raw as HumanIndividual
		if member != null and member.id == individual_id:
			return member
	return null


static func _find_building(world: World, building_id: int) -> Building:
	if world == null:
		return null
	for building in world.buildings:
		if building.id == building_id:
			return building
	return null
