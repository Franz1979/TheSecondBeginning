class_name BandShowForceService
extends RefCounted

# Mostrati in forze (2026-12-12, richiesta utente — potere del capo villaggio, passo 1: pulsante e chiamata a raccolta).
# Stateless, funzioni statiche. Nella finestra della banda in sosta, al posto di Parlaci (solo prima di parlarci), il capo
# chiama a raccolta: rispondono gli adulti fertili e maturi della macrocella della banda che si fidano del capo almeno a
# TRUST_THRESHOLD, non malati, non rapiti, senza un bisogno urgente o un corpo in spalla (SocialRiteService._skip_reason),
# più il capo, che deve poter andare (BandTalkService.available_chief). Ognuno prende prima l'arma migliore libera dal
# magazzino (ToolFetchService.plan_fetch sulla categoria HUNTING, in prestito con la regola "Riponi gli attrezzi"), poi
# cammina al suo posto nella fila dello schieramento (deploy_point: a SHOW_DISTANCE dal centro della banda verso il capo,
# la fila di traverso) e aspetta lì (ShowForceAction).
# Una volta sola per banda (CALLED).
# Passo 2 (tick, ogni secondo da GameSimulation): si aspetta che arrivino tutti, al massimo GATHER_DAYS; poi STAND_DAYS
# schierati (all'inizio icona e suono, started_emitter); alla fine la banda conta la forza di chi è sul posto
# (deployed_strength: per ognuno l'arma più forte che ha in cintura, BARE_HANDS a mani nude) e tira la fuga
# (flee_chance). La decisione (DECISION_FLEE / DECISION_ATTACK) chiude l'attesa degli schierati; fuga o attacco veri e
# gli effetti arrivano col passo 3.
# Probabilità di fuga (punti percentuali): q = forza degli schierati / forza della banda; 60 × q − 20; fame sazia +10,
# disperata −20; indole pacifica +10, bellicosa −15; atteggiamento curiosa +10, ostile −10; Leadership del capo fino a
# +10; tra 5 e 95.
#
# Stato in VisitorParty.band_talk (salvato): CALLED (giorno della chiamata), CALLED_IDS (chi ha risposto), POINT_X/Y,
# STARTED (inizio dello schieramento), DECISION, CHANCE, SHOWN_STRENGTH.

const TASK_DEFINITION_PATH := "res://gameplay/scripts/tasks/definitions/show_force.tres"
const TASK_NAME := "task_show_force_name"
const CONTEXT_PARTY_ID := "show_force_party_id"
const CONTEXT_POSITION := "show_force_position"
const CONTEXT_DAYS := "show_force_days"

const TRUST_THRESHOLD: float = 0.5
const GATHER_DAYS: float = 3.0 / 24.0
const STAND_DAYS: float = 1.0 / 24.0
# Tetto di sicurezza dell'attesa sul posto (la decisione la chiude prima).
const MAX_DAYS: float = GATHER_DAYS + STAND_DAYS + 1.0 / 24.0
# Distanza della fila dal centro della banda (microcelle) e spazio tra due schierati.
const SHOW_DISTANCE: float = 7.0
const ROW_SPACING: float = 1.0

const CALLED := "show_called"
const CALLED_IDS := "show_called_ids"
const POINT_X := "show_point_x"
const POINT_Y := "show_point_y"
const STARTED := "show_started"
const DECISION := "show_decision"
const CHANCE := "show_chance"
const SHOWN_STRENGTH := "show_strength"
const DECISION_FLEE := "flee"
const DECISION_ATTACK := "attack"
# Decisione già applicata da BandVisitService.tick (passo 3: fuga o razzia).
const APPLIED := "show_applied"

# Probabilità di fuga (vedi in testa).
const FLEE_SLOPE: float = 60.0
const FLEE_OFFSET: float = 20.0
const HUNGER_BONUS := {0: 10.0, 1: 0.0, 2: -20.0}
const NATURE_BONUS := {0: 10.0, 1: 0.0, 2: -15.0}
const ATTITUDE_BONUS := {0: 10.0, 1: 0.0, 2: -10.0}
const LEADERSHIP_BONUS_MAX: float = 10.0
const CHANCE_MIN: float = 5.0
const CHANCE_MAX: float = 95.0

# Inizio dello schieramento (icona e suono, GameScene): Callable(party: VisitorParty, point: Vector2).
static var started_emitter: Callable = Callable()


static func was_called(party: VisitorParty) -> bool:
	return party != null and party.band_talk.has(CALLED)


# Perché il pulsante è spento (chiave di traduzione), "" = si può.
static func rejection_key(party: VisitorParty, individuals: Array, game_data: GameData) -> String:
	if not BandTalkService.has_chief():
		return "band_option_needs_chief"
	if was_called(party):
		return "band_show_force_done"
	var village := ChiefTrustService.village_of_band(party, individuals)
	if village == null or not village.has_chief():
		return "band_show_force_no_chief"
	if BandTalkService.available_chief(individuals, party) == null:
		return "band_show_force_chief_unavailable"
	if responders(party, individuals, game_data).size() <= 1:
		return "band_show_force_nobody"
	return ""


# Chi risponde alla chiamata: il capo per primo, poi chi si fida (vedi in testa).
static func responders(party: VisitorParty, individuals: Array, game_data: GameData) -> Array[HumanIndividual]:
	var result: Array[HumanIndividual] = []
	var chief := BandTalkService.available_chief(individuals, party)
	if chief == null:
		return result
	result.append(chief)
	for raw in individuals:
		var member := raw as HumanIndividual
		if member == null or member == chief or member.village_ref != chief.village_ref \
				or member.home_macro_coords != party.macro_coords or member.is_captive():
			continue
		var band := GameContext.age_band_for(member, game_data)
		if band != HumanTypes.AgeBand.FERTILE_ADULT and band != HumanTypes.AgeBand.MATURE_ADULT:
			continue
		if not VillageService.is_loyalty_active(member) or member.max_loyalty <= 0.0 \
				or member.current_loyalty / member.max_loyalty < TRUST_THRESHOLD:
			continue
		if SocialRiteService._skip_reason(member, game_data) != "":
			continue
		result.append(member)
	return result


# Chiamata a raccolta: arma dal magazzino, cammino al posto nella fila, attesa. false se non parte nessuno.
static func call_to_arms(ctx: GameContext, party: VisitorParty, now: float, effects: GameEffects) -> bool:
	if rejection_key(party, ctx.individuals, ctx.game_data) != "":
		return false
	var definition := TaskDefinitionCache.get_definition(TASK_DEFINITION_PATH)
	if definition == null:
		return false
	var people := responders(party, ctx.individuals, ctx.game_data)
	var chief := people[0]
	var center := BandBreachService.band_center(party)
	var toward := (chief.position - center).normalized() if chief.position.distance_to(center) > 0.001 else Vector2.DOWN
	var base := center + toward * SHOW_DISTANCE
	var across := Vector2(-toward.y, toward.x)
	var called_ids: Array = []
	for index in people.size():
		var member := people[index]
		# Posti nella fila: il capo al centro, gli altri alternati a destra e a sinistra.
		var side := 0.0 if index == 0 else floorf((index + 1) / 2.0) * (1.0 if index % 2 == 1 else -1.0)
		var spot := deploy_point(party, member, base + across * side * ROW_SPACING)
		var task := TaskFactory.build_task(definition, {
			CONTEXT_POSITION: spot + TaskBuilderService.macro_offset(member, party.macro_coords),
			CONTEXT_DAYS: MAX_DAYS,
			CONTEXT_PARTY_ID: party.id,
		})
		if task == null:
			continue
		var request := AssignRequest.create(member, task, "task_activity_show_force").at_point(party.macro_coords, spot, "council")
		if not AssignService.commit(request, ctx.age_band_of(member), effects):
			continue
		# Arma prima dello schieramento (2026-12-12, richiesta utente: dal magazzino, in prestito come per la caccia).
		var plan := ToolFetchService.plan_fetch(ctx.world, member, [TaskTypes.ToolCategory.HUNTING])
		if not plan.is_empty():
			ZoneOrderCommandService.start_tool_fetch(ctx, member, plan, "schieramento davanti alla banda #%d" % party.id, effects)
		called_ids.append(member.id)
	if called_ids.is_empty():
		return false
	party.band_talk[CALLED] = now
	party.band_talk[CALLED_IDS] = called_ids
	party.band_talk[POINT_X] = base.x
	party.band_talk[POINT_Y] = base.y
	ChiefElectionService.log_event("Mostrati in forze contro la banda #%d: chiamati %d (capo #%d %s)." % [
		party.id, called_ids.size(), chief.id, chief.name])
	return true


# Posto raggiungibile più vicino a `point` per `member` (come BandTalkService.meeting_point).
static func deploy_point(party: VisitorParty, member: HumanIndividual, point: Vector2) -> Vector2:
	var cell := PathfindingService.get_live_cell(party.macro_coords)
	if cell == null or cell.path_grid == null or member.home_macro_coords != party.macro_coords:
		return point
	var found := PathfindingService.nearest_reachable_microcell(cell, Vector2i(member.position.floor()), Vector2i(point.floor()))
	if found == PathfindingService.NO_POCKET_EXIT:
		return point
	return Vector2(found) + Vector2(0.5, 0.5)


# Schierato sul posto (ShowForceAction): true = la banda ha deciso o non è più in sosta (andata via o in razzia).
static func is_over(party_id: int) -> bool:
	var game_data := GameSettings.active_game_data
	if game_data == null:
		return true
	for party in game_data.visitor_parties:
		if party.id == party_id:
			return party.phase != VisitorTypes.Phase.STAYING or party.band_talk.has(DECISION)
	return true


# --- Passo 2: attesa, schieramento, decisione ------------------------------------------------------------------------

static func tick(game_data: GameData, individuals: Array, now: float) -> void:
	if game_data == null:
		return
	for party in game_data.visitor_parties:
		if party.party_type != VisitorTypes.PartyType.BAND or not was_called(party) or party.band_talk.has(DECISION):
			continue
		if party.phase != VisitorTypes.Phase.STAYING:
			continue
		var present := deployed(party, individuals)
		if not party.band_talk.has(STARTED):
			var everyone := _still_coming(party, individuals) == 0
			if not everyone and now < float(party.band_talk[CALLED]) + GATHER_DAYS:
				continue
			if present.is_empty():
				# Nessuno arrivato (tutti richiamati altrove): niente schieramento, la banda non ha visto nessuno.
				party.band_talk[DECISION] = DECISION_ATTACK
				party.band_talk[CHANCE] = 0.0
				ChiefElectionService.log_event("schieramento contro la banda #%d: nessuno arrivato." % party.id)
				continue
			party.band_talk[STARTED] = now
			ChiefElectionService.log_event("schieramento contro la banda #%d: %d sul posto (%s)." % [
				party.id, present.size(), "tutti arrivati" if everyone else "attesa scaduta"])
			if started_emitter.is_valid():
				started_emitter.call(party, Vector2(float(party.band_talk[POINT_X]), float(party.band_talk[POINT_Y])))
			continue
		if now < float(party.band_talk[STARTED]) + STAND_DAYS:
			continue
		_decide(party, present, individuals, game_data)


# Chi è sul posto adesso: chiamato, con l'attesa dello schieramento in corso.
static func deployed(party: VisitorParty, individuals: Array) -> Array[HumanIndividual]:
	var result: Array[HumanIndividual] = []
	var ids: Array = party.band_talk.get(CALLED_IDS, [])
	for raw in individuals:
		var member := raw as HumanIndividual
		if member == null or not ids.has(member.id):
			continue
		var task := member.current_task
		if task != null and not task.is_finished() and task.task_name == TASK_NAME and task.get_current_action() is ShowForceAction:
			result.append(member)
	return result


# Chiamati ancora in cammino (hanno il lavoro, in corso o in coda, ma non sono ancora sul posto).
static func _still_coming(party: VisitorParty, individuals: Array) -> int:
	var count := 0
	var ids: Array = party.band_talk.get(CALLED_IDS, [])
	for raw in individuals:
		var member := raw as HumanIndividual
		if member == null or not ids.has(member.id):
			continue
		var task := member.current_task
		if task != null and not task.is_finished() and task.task_name == TASK_NAME:
			if not (task.get_current_action() is ShowForceAction):
				count += 1
			continue
		for queued in member.task_queue:
			if queued != null and queued.task_name == TASK_NAME:
				count += 1
				break
	return count


# Forza degli schierati: per ognuno l'arma più forte in cintura (l'arco solo con frecce in cintura), a mani nude
# BandVisitService.BARE_HANDS_POWER.
static func deployed_strength(people: Array[HumanIndividual]) -> float:
	var total := 0.0
	for member in people:
		var own: Dictionary = {}
		for slot in range(member.get_tool_slot_count()):
			var tool_name := member.get_equipped_tool(slot)
			if tool_name != "":
				own[tool_name] = int(own.get(tool_name, 0)) + 1
		var best := 0.0
		for weapon in BandVisitEvent.WEAPON_WEIGHTS:
			if own.has(weapon):
				best = maxf(best, BandVisitService.weapon_power(String(weapon), own))
		total += best if best > 0.0 else BandVisitService.BARE_HANDS_POWER
	return total


static func flee_chance(party: VisitorParty, shown: float, leadership: float) -> float:
	var band := BandVisitService.band_strength(party)
	var q := shown / band if band > 0.0 else 10.0
	var result := FLEE_SLOPE * q - FLEE_OFFSET
	result += float(HUNGER_BONUS.get(party.band_hunger, 0.0))
	result += float(NATURE_BONUS.get(party.band_nature, 0.0))
	result += float(ATTITUDE_BONUS.get(BandVisitService.attitude_tier(party), 0.0))
	result += LEADERSHIP_BONUS_MAX * leadership / HumanIndividual.SKILL_MAX
	return clampf(result, CHANCE_MIN, CHANCE_MAX)


static func _decide(party: VisitorParty, present: Array[HumanIndividual], individuals: Array, _game_data: GameData) -> void:
	var chief := BandBargainService._band_chief(party, individuals)
	var shown := deployed_strength(present)
	var percent := flee_chance(party, shown, chief.skill_leadership if chief != null else 0.0)
	var roll := randf() * 100.0
	var decision := DECISION_FLEE if roll < percent else DECISION_ATTACK
	party.band_talk[DECISION] = decision
	party.band_talk[CHANCE] = percent
	party.band_talk[SHOWN_STRENGTH] = shown
	ChiefElectionService.log_event("banda #%d davanti allo schieramento: %d schierati, forza %.0f contro %.0f, fuga %.0f%%, tiro %.0f: %s (effetti col passo 3)." % [
		party.id, present.size(), shown, BandVisitService.band_strength(party), percent, roll,
		"FUGGE" if decision == DECISION_FLEE else "ATTACCA"])
