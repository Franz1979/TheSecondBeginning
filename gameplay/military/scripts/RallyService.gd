class_name RallyService
extends RefCounted

# "Raduna abitanti armati" (2026-12-13, richiesta utente — potere del capo villaggio, passo 1: il raduno). Stateless,
# funzioni statiche. Dalla scheda militare o dal riquadro che compare con una banda (RallyPanel), il giocatore mette una
# bandierina con un clic sulla mappa, nella macrocella dove vive il capo; rispondono il capo e gli adulti fertili e maturi
# della stessa macrocella che si fidano del capo almeno a TRUST_THRESHOLD, non malati, non rapiti, senza un bisogno
# urgente o un corpo in spalla (SocialRiteService._skip_reason) — gli stessi di Mostrati in forze. Ognuno prende prima
# l'arma migliore libera dal magazzino (ToolFetchService.plan_fetch sulla categoria HUNTING, in prestito con la regola
# "Riponi gli attrezzi"), poi va al suo posto attorno alla bandierina (file da ROW_SIZE, SPACING tra l'uno e l'altro) e
# resta lì (RallyAction). Cliccando la bandierina la si sposta (move): i radunati la seguono. "Sciogli il raduno"
# (dismiss) li libera e riportano le armi come dopo la caccia.
# Passo 2 (2026-12-13): "Attacca" e "Ritirata" (attack, retreat, tick). Attacca vale contro una banda presente nella
# macrocella: in sosta (l'attacco fa partire la razzia: è guerra), in razzia o che se ne va col bottino (passo 3: si
# insegue finché è nella macrocella; raggiunta entro ENGAGE_SIGHT_RADIUS si ferma e si volta, BandRaidService.recall, e
# resta finché gli uomini del capo combattono o sono a portata, holds_band). Passo 3 anche: la banda se ne va al passo del
# più lento (0,7 col bottino, 0,5 col rapito), il ferito grave molla bottino e rapito, rotta al 40%. All'attacco i radunati CON UN'ARMA corrono (velocità dello scontro, come CombatDuelAction)
# verso il razziatore prendibile più vicino e, entro BandFightService.ENGAGE_SIGHT_RADIUS, entrano nello scontro con le
# regole della razzia (try_engage ordinato: niente rinuncia per inferiorità prima di entrare; durante lo scontro valgono
# tutte); inseguono chi scappa senza i limiti corti della difesa spontanea. Chi è a mani nude resta alla bandierina.
# Finito il duello il compito del raduno riprende: altro razziatore o, finito l'attacco, la bandierina. L'attacco finisce
# da solo quando la banda non razzia più (presi i carichi, rotta, andata). Ritirata: chi combatte si volta (un colpo alle
# spalle da ogni razziatore a portata che lo aveva come bersaglio, BandFightService.retreat_villager), la banda non
# insegue, tutti corrono (×RunAction) alla bandierina e restano radunati.
# Effetti: quelli di fine razzia (BandVisitService): respinta combattendo +20 esperienza e +100 fiducia; razzia
# combattuta +15; la fiducia persa per la razzia scala con la parte del bottino che la banda si porta via
# (band_combat[LOOT_KEPT_SHARE], ChiefTrustService.on_band_outcome).
#
# Stato in Village.rally (salvato, {} = nessun raduno): MACRO_X/Y (macrocella), X/Y (bandierina, microcelle della
# macrocella), IDS (chi ha risposto), SINCE (giorno della chiamata), ATTACKING e PARTY_ID (attacco in corso),
# RETREATING (dalla Ritirata al prossimo Attacca: chi torna alla bandierina corre).

const TASK_DEFINITION_PATH := "res://gameplay/scripts/tasks/definitions/rally.tres"
const TASK_NAME := "task_rally_name"
const CONTEXT_VILLAGE_ID := "rally_village_id"
const CONTEXT_SLOT := "rally_slot"
const CONTEXT_POSITION := "rally_position"
const ICON_KEY := "rally"

const TRUST_THRESHOLD: float = 0.5
const ROW_SIZE: int = 5
const SPACING: float = 1.0
# Entro questa distanza dal proprio posto si conta come arrivato.
const ARRIVED_DISTANCE: float = 1.5

const MACRO_X := "macro_x"
const MACRO_Y := "macro_y"
const X := "x"
const Y := "y"
const IDS := "ids"
const SINCE := "since"
const ATTACKING := "attacking"
const PARTY_ID := "party_id"
const RETREATING := "retreating"
# Nel context del compito: meta dell'attacco (razziatore da raggiungere, coordinate di chi corre) e velocità.
const CONTEXT_GOAL_X := "rally_goal_x"
const CONTEXT_GOAL_Y := "rally_goal_y"
const CONTEXT_SPEED := "rally_speed"
# Ogni quanto (giorni) si riguarda chi raggiungere.
const ATTACK_RETHINK_DAYS: float = 1.0 / 1440.0


# Villaggio del giocatore che può radunare: il primo con un capo.
static func player_village() -> Village:
	var folk := GameSettings.active_human_folk
	if folk == null:
		return null
	for village in folk.villages:
		if village.has_chief():
			return village
	return null


static func is_active(village: Village) -> bool:
	return village != null and not village.rally.is_empty()


static func macro_of(village: Village) -> Vector2i:
	return Vector2i(int(village.rally.get(MACRO_X, 0)), int(village.rally.get(MACRO_Y, 0)))


static func point_of(village: Village) -> Vector2:
	return Vector2(float(village.rally.get(X, 0.0)), float(village.rally.get(Y, 0.0)))


static func chief_of(village: Village, individuals: Array) -> HumanIndividual:
	if village == null or not village.has_chief():
		return null
	for raw in individuals:
		var member := raw as HumanIndividual
		if member != null and member.id == village.chief_individual_id:
			return member
	return null


# Macrocella del raduno: quella dove vive il capo.
static func home_macro(village: Village, individuals: Array) -> Vector2i:
	var chief := chief_of(village, individuals)
	return chief.home_macro_coords if chief != null else Vector2i(-1, -1)


# Il capo può guidare il raduno adesso?
static func chief_available(chief: HumanIndividual, game_data: GameData) -> bool:
	return chief != null and not chief.is_captive() and SocialRiteService._skip_reason(chief, game_data) == ""


# Perché non si può radunare (testo già tradotto), "" = si può.
static func rejection_text(village: Village, individuals: Array, game_data: GameData) -> String:
	if village == null or not village.has_chief():
		return GameContext.tr_text("rally_no_chief")
	if is_active(village):
		return GameContext.tr_text("rally_already_active")
	if not chief_available(chief_of(village, individuals), game_data):
		return GameContext.tr_text("rally_chief_unavailable")
	if responders(village, individuals, game_data).size() <= 1:
		return GameContext.tr_text("rally_nobody")
	return ""


# Chi risponde: il capo per primo, poi chi si fida (vedi in testa).
static func responders(village: Village, individuals: Array, game_data: GameData) -> Array[HumanIndividual]:
	var result: Array[HumanIndividual] = []
	var chief := chief_of(village, individuals)
	if not chief_available(chief, game_data):
		return result
	result.append(chief)
	for raw in individuals:
		var member := raw as HumanIndividual
		if member == null or member == chief or member.village_ref != village \
				or member.home_macro_coords != chief.home_macro_coords or member.is_captive():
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


# Raduno alla bandierina `point` (microcelle di `macro`): arma dal magazzino, cammino al proprio posto, attesa. false se
# non parte nessuno.
static func start(ctx: GameContext, village: Village, macro: Vector2i, point: Vector2, effects: GameEffects) -> bool:
	if rejection_text(village, ctx.individuals, ctx.game_data) != "" or macro != home_macro(village, ctx.individuals):
		return false
	var definition := TaskDefinitionCache.get_definition(TASK_DEFINITION_PATH)
	if definition == null:
		return false
	village.rally = {MACRO_X: macro.x, MACRO_Y: macro.y, X: point.x, Y: point.y, IDS: [], SINCE: ctx.game_data.get_absolute_day()}
	var ids: Array = []
	var people := responders(village, ctx.individuals, ctx.game_data)
	for index in people.size():
		var member := people[index]
		var spot := slot_point(village, index, member)
		var task := TaskFactory.build_task(definition, {
			CONTEXT_POSITION: spot + TaskBuilderService.macro_offset(member, macro),
			CONTEXT_VILLAGE_ID: village.id,
			CONTEXT_SLOT: index,
		})
		if task == null:
			continue
		var request := AssignRequest.create(member, task, "task_activity_rally").at_point(macro, spot, ICON_KEY)
		if not AssignService.commit(request, ctx.age_band_of(member), effects):
			continue
		var plan := ToolFetchService.plan_fetch(ctx.world, member, [TaskTypes.ToolCategory.HUNTING])
		if not plan.is_empty():
			ZoneOrderCommandService.start_tool_fetch(ctx, member, plan, "raduno degli abitanti armati", effects)
		ids.append(member.id)
	if ids.is_empty():
		village.rally = {}
		return false
	village.rally[IDS] = ids
	ChiefElectionService.log_event("Raduno degli abitanti armati di %s alla bandierina %s: chiamati %d." % [
		village.get_display_name(), str(point), ids.size()])
	return true


# Bandierina spostata (stessa macrocella): i radunati la seguono da soli (RallyAction).
static func move(village: Village, macro: Vector2i, point: Vector2) -> bool:
	if not is_active(village) or macro != macro_of(village):
		return false
	village.rally[X] = point.x
	village.rally[Y] = point.y
	ChiefElectionService.log_event("Raduno di %s: bandierina spostata a %s." % [village.get_display_name(), str(point)])
	return true


# "Sciogli il raduno": i radunati finiscono l'attesa e tornano liberi (le armi in prestito le riportano da soli).
static func dismiss(village: Village) -> void:
	if not is_active(village):
		return
	village.rally = {}
	ChiefElectionService.log_event("Raduno di %s sciolto." % village.get_display_name())


# Posto numero `slot` attorno alla bandierina: file da ROW_SIZE centrate sotto la bandierina, il capo (0) al centro della
# prima; il punto raggiungibile più vicino per `member`.
static func slot_point(village: Village, slot: int, member: HumanIndividual) -> Vector2:
	var wanted := slot_raw(village, slot)
	var cell := PathfindingService.get_live_cell(macro_of(village))
	if cell == null or cell.path_grid == null or member.home_macro_coords != macro_of(village):
		return wanted
	var found := PathfindingService.nearest_reachable_microcell(cell, Vector2i(member.position.floor()), Vector2i(wanted.floor()))
	if found == PathfindingService.NO_POCKET_EXIT:
		return wanted
	return Vector2(found) + Vector2(0.5, 0.5)


# Posto numero `slot` senza il controllo del percorso (per vedere se la bandierina si è spostata).
static func slot_raw(village: Village, slot: int) -> Vector2:
	var row := slot / ROW_SIZE
	var column := slot % ROW_SIZE
	var side := 0.0 if column == 0 else ceilf(column / 2.0) * (1.0 if column % 2 == 1 else -1.0)
	# Prima fila un passo sotto la bandierina: sul punto non sta nessuno (il clic lì riprende la bandierina).
	return point_of(village) + Vector2(side * SPACING, (row + 1) * SPACING)


# Villaggio del raduno dal context del compito; null se il raduno non c'è più o `member_id` non ne fa parte.
static func village_for(context: Dictionary, member_id: int) -> Village:
	var folk := GameSettings.active_human_folk
	if folk == null:
		return null
	var village := folk.find_village(int(context.get(CONTEXT_VILLAGE_ID, -1)))
	if not is_active(village) or not (village.rally.get(IDS, []) as Array).has(member_id):
		return null
	return village


# Chi ha risposto ed è ancora nel raduno (compito in corso o sospeso per l'arma).
static func members(village: Village, individuals: Array) -> Array[HumanIndividual]:
	var result: Array[HumanIndividual] = []
	if not is_active(village):
		return result
	var ids: Array = village.rally.get(IDS, [])
	for raw in individuals:
		var member := raw as HumanIndividual
		if member == null or not ids.has(member.id) or not _has_rally_task(member):
			continue
		result.append(member)
	return result


# Arrivati: al proprio posto, nel passo di attesa.
static func arrived(village: Village, individuals: Array) -> Array[HumanIndividual]:
	var result: Array[HumanIndividual] = []
	for member in members(village, individuals):
		var task := member.current_task
		if task == null or task.is_finished() or task.task_name != TASK_NAME:
			continue
		var action := task.get_current_action() as RallyAction
		if action != null and action.is_in_place(member):
			result.append(member)
	return result


static func _has_rally_task(member: HumanIndividual) -> bool:
	var task := member.current_task
	if task != null and not task.is_finished() and task.task_name == TASK_NAME:
		return true
	for queued in member.task_queue:
		if queued != null and queued.task_name == TASK_NAME:
			return true
	return false


# Banda sulla mappa nella macrocella `macro` (in arrivo, in sosta, in razzia o in partenza); null se non ce n'è.
static func band_in(macro: Vector2i, game_data: GameData) -> VisitorParty:
	if game_data == null:
		return null
	for party in game_data.visitor_parties:
		if party.party_type == VisitorTypes.PartyType.BAND and party.macro_coords == macro:
			return party
	return null


# Forza dei radunati arrivati contro la banda: -1 banda più debole, 0 pari, 1 banda più forte (quadrante).
static func strength_tier(people: Array[HumanIndividual], party: VisitorParty) -> int:
	var ours := BandShowForceService.deployed_strength(people)
	return BandVisitService._strength_tier_of(BandVisitService.band_strength(party), ours)


# --- Passo 2: Attacca e Ritirata ----------------------------------------------------------------------------------------

static func is_attacking(village: Village) -> bool:
	return is_active(village) and bool(village.rally.get(ATTACKING, false))


static func attack_party(village: Village, game_data: GameData) -> VisitorParty:
	if not is_active(village) or game_data == null:
		return null
	var party_id := int(village.rally.get(PARTY_ID, -1))
	for party in game_data.visitor_parties:
		if party.id == party_id:
			return party
	return null


# `person` è all'attacco ordinato dal capo (inseguimento senza i limiti corti)?
static func is_attacker(person: HumanIndividual) -> bool:
	var village := person.village_ref if person != null else null
	return is_attacking(village) and (village.rally.get(IDS, []) as Array).has(person.id)


# Perché "Attacca" è spento (testo già tradotto), "" = si può.
static func attack_reason(village: Village, individuals: Array, game_data: GameData) -> String:
	if not is_active(village):
		return GameContext.tr_text("rally_no_rally")
	var party := band_in(macro_of(village), game_data)
	if party == null:
		return GameContext.tr_text("rally_attack_no_band")
	# La banda che se ne va dopo la razzia si insegue (passo 3); quella che se ne va in pace no.
	if party.phase == VisitorTypes.Phase.LEAVING and not party.band_fleeing:
		return GameContext.tr_text("rally_attack_band_leaving_peace")
	if party.phase != VisitorTypes.Phase.STAYING and party.phase != VisitorTypes.Phase.RAIDING and not party.band_fleeing:
		return GameContext.tr_text("rally_attack_band_not_here")
	if BandFightService.is_routed(party):
		return GameContext.tr_text("rally_attack_band_routed")
	var armed := 0
	for member in arrived(village, individuals):
		if BandFightService.can_fight(member, game_data):
			armed += 1
	if armed == 0:
		return GameContext.tr_text("rally_attack_nobody_armed")
	return ""


# "Attacca": con la banda in sosta parte la razzia (BandRaidService.start_raid), poi i radunati vanno all'attacco. false
# se non si può.
static func attack(village: Village, individuals: Array, world: World, game_data: GameData, now: float, effects: GameEffects) -> bool:
	if attack_reason(village, individuals, game_data) != "":
		return false
	var party := band_in(macro_of(village), game_data)
	if party.phase == VisitorTypes.Phase.STAYING and not party.band_fleeing:
		BandTalkService.recall_talker(party, individuals)
		if not BandRaidService.start_raid(party, world):
			if effects != null:
				effects.notify(NotificationTypes.NotificationPopupType.TASK_REJECTED, GameContext.tr_text("rally_attack_no_fight"))
			return false
		BandHistoryService.record_raid_start(game_data, party, now)
	village.rally[ATTACKING] = true
	village.rally[PARTY_ID] = party.id
	village.rally[RETREATING] = false
	if effects != null:
		effects.notify(NotificationTypes.NotificationPopupType.BAND_ATTACK, GameContext.tr_text("notification_rally_attack"),
			false, NotificationTypes.target_party(party.id))
	ChiefElectionService.log_event("Raduno di %s: ALL'ATTACCO della banda #%d." % [village.get_display_name(), party.id])
	return true


# "Ritirata": chi combatte si volta e corre alla bandierina; la banda non insegue.
static func retreat(village: Village, individuals: Array[HumanIndividual], world: World, game_data: GameData, now: float) -> void:
	if not is_attacking(village):
		return
	var party := attack_party(village, game_data)
	village.rally[ATTACKING] = false
	village.rally[RETREATING] = true
	var ids: Array = village.rally.get(IDS, [])
	var turned := 0
	if party != null:
		for person in individuals:
			if person != null and ids.has(person.id) and BandFightService.is_dueling(person):
				BandFightService.retreat_villager(party, person, individuals, world, game_data, now)
				turned += 1
	ChiefElectionService.log_event("Raduno di %s: RITIRATA (%d si voltano)." % [village.get_display_name(), turned])


# Ogni secondo (GameSimulation): fine dell'attacco e, all'attacco, chi raggiungere o con chi entrare nello scontro.
static func tick(world: World, game_data: GameData, individuals: Array, now: float) -> void:
	var folk := GameSettings.active_human_folk
	if folk == null or game_data == null:
		return
	for village in folk.villages:
		if not is_active(village):
			continue
		var party := attack_party(village, game_data)
		# Si insegue anche la banda che se ne va col bottino, finché è nella macrocella (passo 3).
		if is_attacking(village) and (party == null or party.macro_coords != macro_of(village) or BandFightService.is_routed(party)
				or (party.phase != VisitorTypes.Phase.RAIDING and not party.band_fleeing)):
			village.rally[ATTACKING] = false
			ChiefElectionService.log_event("Raduno di %s: attacco finito, si torna alla bandierina." % village.get_display_name())
		var attacking := is_attacking(village)
		for person in members(village, individuals):
			var task := person.current_task
			if task == null or task.is_finished() or task.task_name != TASK_NAME or not (task.get_current_action() is RallyAction):
				continue
			var context := task.context
			if not attacking or not BandFightService.can_fight(person, game_data):
				context.erase(CONTEXT_GOAL_X)
				context.erase(CONTEXT_GOAL_Y)
				context[CONTEXT_SPEED] = RunAction.RUN_INTENSITY_MULTIPLIER if bool(village.rally.get(RETREATING, false)) else 1.0
				continue
			var goal := _nearest_target(party, person.position)
			if goal == Vector2.INF:
				context.erase(CONTEXT_GOAL_X)
				context.erase(CONTEXT_GOAL_Y)
				continue
			var in_reach := goal.distance_to(person.position) <= BandFightService.ENGAGE_SIGHT_RADIUS
			# La banda che se ne va (passo 3): raggiunta a ENGAGE_SIGHT_RADIUS si ferma e si volta a combattere.
			if in_reach and party.band_fleeing:
				BandRaidService.recall(party)
			if in_reach and BandFightService.try_engage(party, person, game_data, now, true):
				continue
			context[CONTEXT_GOAL_X] = goal.x
			context[CONTEXT_GOAL_Y] = goal.y
			context[CONTEXT_SPEED] = VisitorService.MOVE_SPEED * BandRaidService.RAID_RUN_FACTOR / maxf(person.move_speed, 0.01)


# La banda `party` resta a combattere (BandVisitService, passo 3): un villaggio la attacca e almeno uno dei suoi radunati
# combatte contro di lei o le corre addosso entro ENGAGE_SIGHT_RADIUS. La rotta la lascia andare.
static func holds_band(party: VisitorParty, individuals: Array) -> bool:
	var folk := GameSettings.active_human_folk
	if folk == null or BandFightService.is_routed(party):
		return false
	for village in folk.villages:
		if not is_attacking(village) or int(village.rally.get(PARTY_ID, -1)) != party.id:
			continue
		var ids: Array = village.rally.get(IDS, [])
		for raw in individuals:
			var person := raw as HumanIndividual
			if person == null or not ids.has(person.id) or person.current_task == null:
				continue
			if BandFightService.is_fighting_party(person, party):
				return true
			var context := person.current_task.context
			if person.current_task.task_name == TASK_NAME and context.has(CONTEXT_GOAL_X) and person.position.distance_to(
					Vector2(float(context[CONTEXT_GOAL_X]), float(context.get(CONTEXT_GOAL_Y, 0.0)))) <= BandFightService.ENGAGE_SIGHT_RADIUS:
				return true
	return false


# Razziatore prendibile più vicino a `from` (Vector2.INF se nessuno); della banda che se ne va, uno qualsiasi non ferito.
static func _nearest_target(party: VisitorParty, from: Vector2) -> Vector2:
	var best := Vector2.INF
	for member in party.members:
		if party.band_fleeing:
			if bool(member.get(BandFightService.MEMBER_WOUNDED, false)):
				continue
		elif not BandFightService.is_targetable(party, member):
			continue
		var position: Vector2 = member.get("pos", party.position)
		if best == Vector2.INF or position.distance_to(from) < best.distance_to(from):
			best = position
	return best
