class_name BandTalkService
extends RefCounted

# Parlaci (2026-12-06, richiesta utente — filone militare, Parlaci passo 1). Stateless, funzioni statiche.
# Nella finestra della banda in sosta, dopo Difesa del villaggio: Parlaci manda a parlare l'adulto socievole
# più vicino in forze (pick_talker), con un lavoro come la trattativa dei mercanti (band_talk.tres: Walk al campo
# della banda → BandTalkAction per TALK_DAYS). Finito di parlare, la banda dice cosa vuole (compute_demand) e la finestra
# si riapre con la richiesta (demand_emitter, GameScene). Risposte:
#   - Diamo: passo 2 (consegna a mano, poi la banda se ne va in pace); oggi spento.
#   - Offriamo di meno: serve l'idea Capo villaggio (CHIEF_IDEA_ID); per ora spento comunque.
#   - Rifiutiamo: l'atteggiamento della banda peggiora di REFUSE_ATTITUDE_STEP.
# La richiesta resta valida fino a fine sosta (la razzia a fine sosta è quella di sempre).
#
# Richiesta (compute_demand): parte da quanto porterebbe via la loro razzia — uomini × carico a mano (BandRaidService.
# RAID_LOAD_SPACE × LOAD_FRACTION_BY_HUNGER) — per DEMAND_RATIO_BY_ATTITUDE (più ostili chiedono di più), più
# WARLIKE_EXTRA se l'indole è bellicosa. Stesso ordine della razzia: affamati e disperati prima il cibo, i sazi prima le cose
# di valore (BandRaidService.NON_FOOD_CATEGORIES); dentro il gruppo la più preziosa per spazio. Solo ciò che il villaggio ha
# nei magazzini della macrocella della banda.
#
# Stato in VisitorParty.band_talk (salvato): TALKER_ID (chi ci sta andando, -1 nessuno), TALKED (ha già parlato), DEMAND
# (nome -> quantità), REFUSED.

const TASK_DEFINITION_PATH := "res://gameplay/scripts/tasks/definitions/band_talk.tres"
const TASK_NAME := "task_band_talk_name"
const CONTEXT_PARTY_ID := "band_talk_party_id"
const CONTEXT_POSITION := "band_talk_position"
const CONTEXT_DAYS := "band_talk_days"
# Durata della chiacchierata: un'ora di gioco, come la trattativa coi mercanti.
const TALK_DAYS: float = 1.0 / 24.0
# Per VisitorTypes.BandAttitude (CURIOUS, WARY, HOSTILE); sconosciuto come WARY.
const DEMAND_RATIO_BY_ATTITUDE := [0.4, 0.5, 0.6]
const WARLIKE_EXTRA: float = 0.15
const REFUSE_ATTITUDE_STEP: int = 1
# Chi va a parlare dev'essere in forze (pick_talker): giorni di provviste e quota di stamina minimi.
const TALKER_MIN_FOOD_DAYS: float = 5.0
const TALKER_MIN_STAMINA: float = 0.5
# Dopo la richiesta la banda aspetta la risposta almeno tanto (giorni di gioco), anche oltre la fine della sosta.
const ANSWER_DAYS: float = 0.5
# Tempo concesso per rispondere: giorno fino a cui la banda aspetta (scritto da wait_for_talk).
const ANSWER_UNTIL := "answer_until"
# Attesa massima della banda per chi viene a parlare (giorni di gioco, richiesta utente): passata, la razzia parte lo
# stesso, con avviso. WAIT_FROM = giorno in cui ha cominciato ad aspettare (scritto da wait_for_talk, salvato).
const MAX_WAIT_DAYS: float = 5.0
const WAIT_FROM := "wait_from"
const CHIEF_IDEA_ID := "village_chief"
# Distanza dal centro della banda a cui si ferma chi va a parlare (microcelle).
const MEETING_DISTANCE: float = 2.0

# Log [BAND TALK] (2026-12-06, prima prova: Ruskan mandato a parlare non ha mai finito, causa da capire): all'invio, a
# ogni ora di gioco finché qualcuno è mandato e non ha ancora parlato, all'arrivo e alla fine. Misura temporanea.
const SHOW_TALK_LOGS: bool = true
const TALK_LOG_HOURS: float = 1.0

# Accettiamo (2026-12-06, richiesta utente — Parlaci passo 2): la pace è garantita se il villaggio consegna tutto entro
# TRIBUTE_DAYS; la consegna è quella dei mercanti (VisitorParty.deal, lavori "Porta alla banda" di MerchantTradeJobProvider,
# mucchio bloccato al punto dove si è parlato). Consegnato tutto: la banda prende il mucchio e se ne va in pace (PAID).
# Scaduto il tempo: si tiene quanto consegnato (TRIBUTE) e fa la razzia intera; avviso giallo a metà tempo.
# 10 giorni (2026-12-06, prova dell'utente: con 5 non si arrivava a consegnare 499 bacche); 15 dal 2026-12-12 (richiesta
# utente), come i mercanti dopo l'accordo (MerchantVisitService.DEAL_MIN_STAY_DAYS).
const TRIBUTE_DAYS: float = 15.0
const ACCEPTED := "accepted"
const TRIBUTE_DEADLINE := "tribute_deadline"
const TRIBUTE_HALF_NOTIFIED := "tribute_half_notified"
const TRIBUTE_PAID := "tribute_paid"
# Merci consegnate che la banda si porta via (nome -> quantità): col pagamento o insieme alla razzia.
const TRIBUTE := "tribute"
# Dove si è parlato (chi parlava, a fine chiacchierata): lì si posa quanto chiedono.
const MEET_X := "meet_x"
const MEET_Y := "meet_y"
enum TributeState { NONE, WAITING, PAID, FAILED }

const TALKER_ID := "talker_id"
const TALKED := "talked"
const DEMAND := "demand"
const REFUSED := "refused"
# A parlare è stato il capo del villaggio (2026-12-12, potere Contrattiamo passo C1): solo allora si può contrattare.
const CHIEF_TALKED := "chief_talked"

# Finita la chiacchierata: GameScene riapre la finestra della banda con la richiesta. Riceve la VisitorParty.
static var demand_emitter: Callable = Callable()
# id banda -> giorno dell'ultima riga di stato (log).
static var _last_status_log: Dictionary = {}


static func has_chief() -> bool:
	return GameSettings.active_human_folk != null and GameSettings.active_human_folk.completed_ideas.has(CHIEF_IDEA_ID)


# Banda che non tratta (2026-12-13, richiesta utente — razzia non sempre comprabile, passo 1): bellicosa e non sazia
# (affamata o disperata). Decide solo da com'è fatta la banda (indole e fame, tirate all'arrivo e fisse): le nostre forze
# non le conosce. Parlaci spento, avviso d'arrivo rosso, sosta breve (BandVisitService.NO_TALK_STAY_DAYS); Mostrati in
# forze resta.
static func refuses_talk(party: VisitorParty) -> bool:
	return party != null and party.band_nature == VisitorTypes.BandNature.WARLIKE \
		and (party.band_hunger == VisitorTypes.BandHunger.HUNGRY or party.band_hunger == VisitorTypes.BandHunger.DESPERATE)


# Qualcuno sta andando a parlare (o sta parlando): chi era stato mandato ha ancora il lavoro, in corso o in coda. Se gli è
# stato tolto (bisogno urgente, comando, morte) si può rimandare qualcuno.
static func is_talking(individuals: Array, party: VisitorParty) -> bool:
	var talker_id := int(party.band_talk.get(TALKER_ID, -1))
	if talker_id < 0 or has_talked(party):
		return false
	for member in individuals:
		if member == null or member.id != talker_id:
			continue
		if member.current_task != null and member.current_task.task_name == TASK_NAME:
			return true
		for queued in member.task_queue:
			if queued != null and queued.task_name == TASK_NAME:
				return true
	return false


# Nome di chi sta andando a parlare ("" se nessuno), per la finestra della banda.
static func talker_name(individuals: Array, party: VisitorParty) -> String:
	var talker_id := int(party.band_talk.get(TALKER_ID, -1))
	for member in individuals:
		if member != null and member.id == talker_id:
			return member.name
	return ""


static func has_talked(party: VisitorParty) -> bool:
	return bool(party.band_talk.get(TALKED, false))


static func demand(party: VisitorParty) -> Dictionary:
	return party.band_talk.get(DEMAND, {})


# Capo del villaggio della banda, se può andare a parlare (2026-12-12, potere Contrattiamo passo C1: davanti a una
# minaccia ci va il capo): della macrocella della banda, non malato né rapito, non a un rito (rissa compresa). null se
# il villaggio non ha un capo o il capo non può: allora va il più vicino come prima.
static func available_chief(individuals: Array, party: VisitorParty) -> HumanIndividual:
	var village := ChiefTrustService.village_of_band(party, individuals)
	if village == null or not village.has_chief():
		return null
	for raw in individuals:
		var chief := raw as HumanIndividual
		if chief == null or chief.id != village.chief_individual_id:
			continue
		if chief.home_macro_coords != party.macro_coords or chief.is_sick() or chief.is_captive():
			return null
		if chief.current_task != null and chief.current_task.task_name == SocialRiteService.TASK_NAME:
			return null
		return chief
	return null


static func chief_talked(party: VisitorParty) -> bool:
	return party != null and bool(party.band_talk.get(CHIEF_TALKED, false))


# Chi va a parlare (2026-12-06, richiesta utente dopo due prove — la skill sociale non conta più finché non ci sarà il
# capo villaggio come persona): l'adulto (fertile o maturo) della macrocella della banda più vicino alla banda, a mani
# vuote (così il comando parte subito: un carico in mano lo farebbe aspettare in coda dietro il trasporto) e in forze
# (_is_fit). null se nessuno.
static func pick_talker(ctx: GameContext, party: VisitorParty) -> HumanIndividual:
	var chief := available_chief(ctx.individuals, party)
	if chief != null:
		return chief
	var center := BandBreachService.band_center(party)
	var best: HumanIndividual = null
	for member in ctx.individuals:
		if member == null or member.home_macro_coords != party.macro_coords or not member.carried_resources.is_empty():
			continue
		# Malati e rapiti (2026-12-12, prova dell'utente: scelta Nira malata, il lavoro rifiutato e nessun altro mandato):
		# l'assegnazione li rifiuterebbe, si passa al più vicino che può andare.
		if member.is_sick() or member.is_captive():
			continue
		var band := ctx.age_band_of(member)
		if band != HumanTypes.AgeBand.FERTILE_ADULT and band != HumanTypes.AgeBand.MATURE_ADULT:
			continue
		if not _is_fit(member, band):
			continue
		if best == null or member.position.distance_squared_to(center) < best.position.distance_squared_to(center):
			best = member
	return best


# In forze per andare a parlare: provviste per almeno TALKER_MIN_FOOD_DAYS; riposo e sete senza bisogno vicino (stamina
# almeno TALKER_MIN_STAMINA, sete sopra la soglia del sorso: non durano giorni, si consumano in ore).
static func _is_fit(member: HumanIndividual, band: HumanTypes.AgeBand) -> bool:
	if member.max_stamina > 0.0 and member.current_stamina / member.max_stamina < TALKER_MIN_STAMINA:
		return false
	if ThirstService.needs_drink(member):
		return false
	if member.folk_ref == null or member.folk_ref.human_rules_ref == null:
		return true
	var era_rules: EraRules = EraCalculator.get_era_rules(GameSettings.active_game_data.current_era_name) 		if GameSettings.active_game_data != null else null
	var daily := HumanCalculator.get_daily_calorie_consumption(member.folk_ref.human_rules_ref, band, member.sex,
		member.dependent_child_id != -1, era_rules)
	return daily <= 0.0 or member.food_calories_held / daily >= TALKER_MIN_FOOD_DAYS


# Parlaci: manda il più socievole dalla banda. false se nessuno può andare (avviso del rifiuto dagli effetti).
static func send_talker(ctx: GameContext, party: VisitorParty, effects: GameEffects) -> bool:
	if party == null or is_talking(ctx.individuals, party) or has_talked(party) or BandShowForceService.was_called(party) \
			or refuses_talk(party):
		return false
	var worker := pick_talker(ctx, party)
	if worker == null:
		return false
	var definition := TaskDefinitionCache.get_definition(TASK_DEFINITION_PATH)
	if definition == null:
		return false
	var meeting := meeting_point(party, worker)
	var task := TaskFactory.build_task(definition, {
		CONTEXT_POSITION: meeting + TaskBuilderService.macro_offset(worker, party.macro_coords),
		CONTEXT_DAYS: TALK_DAYS,
		CONTEXT_PARTY_ID: party.id,
	})
	if task == null:
		return false
	var request := AssignRequest.create(worker, task, "task_activity_band_talk").at_point(party.macro_coords, meeting, "council")
	if not AssignService.commit(request, ctx.age_band_of(worker), effects):
		return false
	party.band_talk[TALKER_ID] = worker.id
	if DebugLogging.ENABLED:
		print("[BAND] Banda #%d: va a parlarci #%d %s (sociale %.0f)." % [party.id, worker.id, worker.name, worker.skill_social])
	if SHOW_TALK_LOGS:
		print("[BAND TALK] Banda #%d: #%d %s mandato; il lavoro è %s; in mano %s; da %s a %s (centro banda %s), distanza %.1f." % [
			party.id, worker.id, worker.name, "IN CORSO" if worker.current_task == task else ("IN CODA dietro '%s'" % (
			worker.current_task.task_name if worker.current_task != null else "?")) if worker.task_queue.has(task) else "NÉ IN CORSO NÉ IN CODA",
			str(worker.carried_resources), str(worker.position), str(meeting), str(BandBreachService.band_center(party)),
			worker.position.distance_to(meeting)])
	return true


# Riga di stato ogni TALK_LOG_HOURS finché chi è stato mandato non ha parlato (BandVisitService.tick, in sosta).
static func log_talker_status(party: VisitorParty, individuals: Array, now: float) -> void:
	if not SHOW_TALK_LOGS or has_talked(party) or int(party.band_talk.get(TALKER_ID, -1)) < 0:
		return
	if now - float(_last_status_log.get(party.id, -INF)) < TALK_LOG_HOURS / 24.0:
		return
	_last_status_log[party.id] = now
	var talker: HumanIndividual = null
	for member in individuals:
		if member != null and member.id == int(party.band_talk[TALKER_ID]):
			talker = member
			break
	if talker == null:
		print("[BAND TALK] Banda #%d giorno %.2f: chi era stato mandato (#%d) non c'è più." % [party.id, now, int(party.band_talk[TALKER_ID])])
		return
	var task := talker.current_task
	var step_text := "nessuno"
	if task != null and task.current_step_index >= 0 and task.current_step_index < task.steps.size():
		step_text = "%d (%s)" % [task.current_step_index, task.steps[task.current_step_index].get_script().get_global_name()]
	var queued: Array[String] = []
	for entry in talker.task_queue:
		if entry != null:
			queued.append(entry.task_name)
	print("[BAND TALK] Banda #%d giorno %.2f (partenza %.2f): #%d %s, lavoro '%s' passo %s, coda %s, in mano %s, posizione %s, centro banda %s; ancora mandato: %s." % [
		party.id, now, party.depart_day, talker.id, talker.name, task.task_name if task != null else "nessuno", step_text,
		str(queued), str(talker.carried_resources), str(talker.position), str(BandBreachService.band_center(party)),
		"sì" if is_talking(individuals, party) else "NO (lavoro perso)"])


# Punto d'incontro: la microcella libera raggiungibile da `worker` più vicina al centro della banda, a MEETING_DISTANCE
# dalla parte del villaggio. Senza griglia: quel punto.
static func meeting_point(party: VisitorParty, worker: HumanIndividual) -> Vector2:
	var center := BandBreachService.band_center(party)
	var toward := worker.position - center if worker.home_macro_coords == party.macro_coords else Vector2.ZERO
	var point := center + (toward.normalized() * MEETING_DISTANCE if toward.length() > 0.001 else Vector2.ZERO)
	var cell := PathfindingService.get_live_cell(party.macro_coords)
	if cell == null or cell.path_grid == null or worker.home_macro_coords != party.macro_coords:
		return point
	var found := PathfindingService.nearest_reachable_microcell(cell, Vector2i(worker.position.floor()), Vector2i(point.floor()))
	if found == PathfindingService.NO_POCKET_EXIT:
		return point
	return Vector2(found) + Vector2(0.5, 0.5)


# Ogni giro in sosta (BandVisitService.tick), prima della fine sosta. true = la banda aspetta e non attacca ancora:
#   - qualcuno sta venendo a parlare (o parla);
#   - ci hanno parlato: ANSWER_DAYS per rispondere da quando lo vede questo giro (ANSWER_UNTIL, salvato).
# Chi era stato mandato e ha perso il lavoro (morto, comando, bisogno grave): avviso giallo e si può rimandare qualcuno.
static func wait_for_talk(party: VisitorParty, individuals: Array, now: float, effects: GameEffects) -> bool:
	if is_accepted(party):
		return false
	if has_talked(party):
		if not party.band_talk.has(ANSWER_UNTIL):
			party.band_talk[ANSWER_UNTIL] = now + ANSWER_DAYS
		return now < float(party.band_talk[ANSWER_UNTIL])
	var talker_id := int(party.band_talk.get(TALKER_ID, -1))
	if talker_id < 0:
		return false
	if is_talking(individuals, party):
		if not party.band_talk.has(WAIT_FROM):
			party.band_talk[WAIT_FROM] = now
		if now - float(party.band_talk[WAIT_FROM]) < MAX_WAIT_DAYS:
			return true
		# Stanchi di aspettare: niente più chiacchierata, la sosta riprende il suo corso.
		party.band_talk[TALKED] = true
		party.band_talk[ANSWER_UNTIL] = now
		party.band_talk[DEMAND] = {}
		if SHOW_TALK_LOGS:
			print("[BAND TALK] Banda #%d: aspetta da %.1f giorni, non aspetta più." % [party.id, MAX_WAIT_DAYS])
		if effects != null:
			effects.notify(NotificationTypes.NotificationPopupType.BAND_ATTACK,
				GameContext.tr_text("notification_band_tired_of_waiting"), false, NotificationTypes.target_party(party.id))
		return false
	party.band_talk.erase(TALKER_ID)
	party.band_talk.erase(WAIT_FROM)
	var talker_name := ""
	for member in individuals:
		if member != null and member.id == talker_id:
			talker_name = member.name
	if SHOW_TALK_LOGS:
		print("[BAND TALK] Banda #%d: #%d %s ha perso il lavoro, nessuno va più a parlare." % [party.id, talker_id, talker_name])
	if effects != null:
		effects.notify(NotificationTypes.NotificationPopupType.TASK_REJECTED,
			GameContext.tr_text("notification_band_talk_lost").format({"name": talker_name}), false,
			NotificationTypes.target_party(party.id))
	return false


# Fine sosta (razzia o partenza, BandVisitService.tick; 2026-12-06, richiesta utente): chi stava andando a parlare
# lascia perdere e torna al suo lavoro (il lavoro "Parla con la banda" di questa banda tolto, in corso o in coda).
static func recall_talker(party: VisitorParty, individuals: Array) -> void:
	var talker_id := int(party.band_talk.get(TALKER_ID, -1))
	if talker_id < 0:
		return
	party.band_talk.erase(TALKER_ID)
	for member in individuals:
		if member == null or member.id != talker_id:
			continue
		for queued in member.task_queue.duplicate():
			if queued != null and queued.task_name == TASK_NAME and int(queued.context.get(CONTEXT_PARTY_ID, -1)) == party.id:
				member.task_queue.erase(queued)
		var task: Task = member.current_task
		if task != null and task.task_name == TASK_NAME and int(task.context.get(CONTEXT_PARTY_ID, -1)) == party.id:
			member.stop(false)
			if SHOW_TALK_LOGS:
				print("[BAND TALK] Banda #%d: fine sosta, #%d %s smette di andare a parlare e torna al lavoro." % [
					party.id, member.id, member.name])


# Giorni che restano prima che la banda attacchi (o riparta), per "Prendi tempo": la fine della sosta, ma non prima della
# fine del tempo per rispondere. 0 se è già passata.
static func days_left(party: VisitorParty, now: float) -> float:
	var until := party.depart_day
	if party.band_talk.has(ANSWER_UNTIL):
		until = maxf(until, float(party.band_talk[ANSWER_UNTIL]))
	return maxf(0.0, until - now)


# Chi parla è arrivato (BandTalkAction): TALK_START la banda è in sosta, si comincia; TALK_WAIT sta ancora arrivando
# (2026-12-13, richiesta utente — Parlaci mandato prima che si fermi: prima la chiacchierata saltava), chi parla la
# aspetta lì; TALK_SKIP non c'è più o non è più in sosta, la chiacchierata salta. `log_wait`: scrive anche l'attesa.
const TALK_START := 1
const TALK_WAIT := 0
const TALK_SKIP := -1


static func on_talk_started(game_data: GameData, party_id: int, log_wait: bool = true) -> int:
	var party := _find_party(game_data, party_id)
	var state := TALK_SKIP
	if party != null and party.phase == VisitorTypes.Phase.STAYING:
		state = TALK_START
	elif party != null and party.phase == VisitorTypes.Phase.ARRIVING:
		state = TALK_WAIT
	if SHOW_TALK_LOGS and (state != TALK_WAIT or log_wait):
		print("[BAND TALK] Banda #%d: arrivato a parlare; %s." % [party_id,
			{TALK_START: "comincia", TALK_WAIT: "la banda sta ancora arrivando, aspetta che si fermi",
			TALK_SKIP: "banda non più in sosta, salta"}[state]])
	return state


# Chiacchierata finita (BandTalkAction.on_complete): la richiesta, poi la finestra.
static func on_talked(game_data: GameData, world: World, party_id: int, individual: Variant) -> void:
	var party := _find_party(game_data, party_id)
	if SHOW_TALK_LOGS:
		print("[BAND TALK] Banda #%d: chiacchierata finita (%s)." % [party_id,
			"banda assente" if party == null else ("ok" if party.phase == VisitorTypes.Phase.STAYING else "banda non più in sosta")])
	if party == null or party.phase != VisitorTypes.Phase.STAYING:
		return
	party.band_talk[TALKED] = true
	# Il nome della banda (2026-12-13, BandReturnService): chi ha parlato lo porta indietro.
	party.band_name_known = true
	party.band_talk[DEMAND] = compute_demand(party, world)
	if individual is HumanIndividual and (individual as HumanIndividual).village_ref != null:
		var village := (individual as HumanIndividual).village_ref
		party.band_talk[CHIEF_TALKED] = village.has_chief() and village.chief_individual_id == (individual as HumanIndividual).id
	if individual is HumanIndividual and (individual as HumanIndividual).home_macro_coords == party.macro_coords:
		party.band_talk[MEET_X] = (individual as HumanIndividual).position.x
		party.band_talk[MEET_Y] = (individual as HumanIndividual).position.y
	if DebugLogging.ENABLED:
		print("[BAND] Banda #%d: dopo aver parlato con %s chiede %s." % [party.id,
			(individual as HumanIndividual).name if individual is HumanIndividual else "?", str(party.band_talk[DEMAND])])
	if demand_emitter.is_valid():
		demand_emitter.call(party)


# Rifiutiamo: l'atteggiamento peggiora (una volta sola).
static func refuse(party: VisitorParty) -> void:
	if party == null or bool(party.band_talk.get(REFUSED, false)):
		return
	party.band_talk[REFUSED] = true
	if party.band_attitude != VisitorParty.BAND_ATTITUDE_UNKNOWN:
		party.band_attitude += REFUSE_ATTITUDE_STEP
	if DebugLogging.ENABLED:
		print("[BAND] Banda #%d: richiesta rifiutata, atteggiamento ora %d." % [party.id, party.band_attitude])


# Cosa chiede la banda (vedi in testa): nome -> quantità.
static func compute_demand(party: VisitorParty, world: World) -> Dictionary:
	var hunger := party.band_hunger if party.band_hunger >= 0 and party.band_hunger < BandRaidService.LOAD_FRACTION_BY_HUNGER.size() \
		else VisitorTypes.BandHunger.HUNGRY
	var attitude := BandVisitService.attitude_tier(party)
	var ratio: float = DEMAND_RATIO_BY_ATTITUDE[attitude if attitude >= 0 else VisitorTypes.BandAttitude.WARY]
	if party.band_nature == VisitorTypes.BandNature.WARLIKE:
		ratio += WARLIKE_EXTRA
	# Disperati (2026-12-13, richiesta utente — razzia non sempre comprabile, passo 2): il carico pieno e solo cibo.
	var desperate := hunger == VisitorTypes.BandHunger.DESPERATE
	if desperate:
		ratio = 1.0
	# Ritorno (2026-12-13, passo 3a): ogni volta che ha già preso qualcosa da noi chiede di più, fino al carico pieno.
	ratio = minf(ratio + BandReturnService.DEMAND_STEP * float(party.band_rewarded), 1.0)
	var space_left := float(party.members.size()) * BandRaidService.RAID_LOAD_SPACE \
		* float(BandRaidService.LOAD_FRACTION_BY_HUNGER[hunger]) * ratio
	var stock := village_stock(party, world)
	if DebugLogging.ENABLED:
		_log_demand_food(party, world, stock, hunger, space_left)
	var result: Dictionary = {}
	var food_first := hunger != VisitorTypes.BandHunger.FED
	var groups: Array = [true] if desperate else ([true, false] if food_first else [false, true])
	for group in groups:
		var names: Array = []
		for resource_name in stock.keys():
			if BandRaidService.is_wanted(String(resource_name), group):
				names.append(resource_name)
		# Disperati (2026-12-13, passo 2): prima il cibo che sfama subito, per calorie per spazio; granaglie e farine
		# (0 calorie, si mangiano solo cotte) in fondo, se resta posto.
		if desperate:
			names.sort_custom(func(a: String, b: String) -> bool:
				return _calories_per_space(a) > _calories_per_space(b))
		else:
			names.sort_custom(func(a: String, b: String) -> bool:
				return BandRaidService.value_per_space(a) > BandRaidService.value_per_space(b))
		for resource_name in names:
			var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
			var unit_space := maxf(rules.space_per_unit, 0.001)
			var units := mini(int(stock[resource_name]), int(floor(space_left / unit_space)))
			if units <= 0:
				continue
			result[resource_name] = units
			space_left -= float(units) * unit_space
	return result


# [BAND] (2026-12-12, richiesta utente: una banda disperata chiedeva una sola carne): il cibo che la banda vede nelle
# scorte del villaggio quando compone la richiesta, e per confronto il cibo in tutti gli edifici (anche ingredienti
# delle postazioni, semi del capanno, case), con l'edificio dove sta.
static func _log_demand_food(party: VisitorParty, world: World, stock: Dictionary, hunger: int, space_left: float) -> void:
	var seen: Dictionary = {}
	for resource_name in stock:
		if BandRaidService.is_wanted(String(resource_name), true):
			seen[resource_name] = int(stock[resource_name])
	var everywhere: Dictionary = {}
	if world != null:
		for building in world.buildings:
			if building.is_demolished:
				continue
			for key in building.stored_resources.keys() + building.production_output.keys():
				var resource_name := String(key)
				if not BandRaidService.is_wanted(resource_name, true):
					continue
				var quantity := int((building.stored_resources[key] as Dictionary).get("quantity", 0)) if building.stored_resources.has(key) \
					else int(building.production_output[key])
				if quantity <= 0:
					continue
				var label := "%s #%d" % [building.building_type_name, building.id]
				var per_building: Dictionary = everywhere.get(resource_name, {})
				per_building[label] = int(per_building.get(label, 0)) + quantity
				everywhere[resource_name] = per_building
	print("[BAND] Banda #%d richiesta: fame %d, spazio da riempire %.1f. Cibo nelle scorte del villaggio: %s. Cibo in tutti gli edifici: %s." % [
		party.id, hunger, space_left, str(seen), str(everywhere)])


static func _calories_per_space(resource_name: String) -> float:
	var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	return rules.calories_per_unit / maxf(rules.space_per_unit, 0.001) if rules != null else 0.0


# Giorni di cibo (2026-12-13, passo 2): [oggi, se accettiamo] = calorie del cibo nelle scorte del villaggio (village_stock)
# diviso il consumo giornaliero del villaggio (WarehouseManagerService.village_daily_calorie_need); vuoto se la richiesta
# non contiene cibo o il consumo è zero.
const FOOD_DAYS_LOW_BELOW: float = 5.0


static func food_days(party: VisitorParty, game_data: GameData, world: World, individuals: Array[HumanIndividual]) -> Array:
	var asked := demand(party)
	var asked_kcal := VillageStockService.get_food_calories(asked)
	if asked_kcal <= 0.0 or world == null or game_data == null:
		return []
	var ctx := GameContext.new()
	ctx.game_data = game_data
	ctx.world = world
	ctx.individuals = individuals
	ctx.folk = GameSettings.active_human_folk
	var daily := WarehouseManagerService.village_daily_calorie_need(ctx)
	if daily <= 0.0:
		return []
	var stock_kcal := VillageStockService.get_food_calories(village_stock(party, world))
	return [stock_kcal / daily, maxf(stock_kcal - asked_kcal, 0.0) / daily]


# Scorte del villaggio, le stesse dei mercanti (VillageStockService.get_village_stock, 2026-12-12, richiesta utente: prima
# si contavano a parte gli edifici razziabili della cella, semi del capanno compresi, e la banda chiedeva merce che la
# consegna non può prelevare). Fuori quindi semi del capanno, combustibile e vestiario delle case, depositi degli eventi.
# Anche per la finestra (BandVisitService.describe, "stock": quanto ne abbiamo di ciò che chiedono).
static func village_stock(_party: VisitorParty, world: World) -> Dictionary:
	return VillageStockService.get_village_stock(world) if world != null else {}


static func is_accepted(party: VisitorParty) -> bool:
	return party != null and bool(party.band_talk.get(ACCEPTED, false))


# La banda `party_id` (solo bande), per la consegna (MerchantVisitService.on_load_delivered).
static func find_party(game_data: GameData, party_id: int) -> VisitorParty:
	var party := _find_party(game_data, party_id)
	return party if party != null and party.party_type == VisitorTypes.PartyType.BAND else null


# Dove posare ciò che chiedono (MerchantVisitService.meeting_point per la banda): dove si è parlato; senza, il punto
# d'incontro calcolato dal centro della banda.
static func delivery_point(party: VisitorParty) -> Vector2:
	if party.band_talk.has(MEET_X):
		return Vector2(float(party.band_talk[MEET_X]), float(party.band_talk[MEET_Y]))
	return BandBreachService.band_center(party)


# Cosa manca nei magazzini per dare quanto chiedono: nome -> quantità mancante (vuoto = c'è tutto).
static func missing(party: VisitorParty, world: World) -> Dictionary:
	var result: Dictionary = {}
	var stock := village_stock(party, world)
	var wanted := demand(party)
	for resource_name in wanted:
		var lack := int(wanted[resource_name]) - int(stock.get(resource_name, 0))
		if lack > 0:
			result[resource_name] = lack
	return result


# Accettiamo: l'accordo di consegna (come quello dei mercanti, già "trattato") e la scadenza. false se non si può.
static func accept(party: VisitorParty, world: World, now: float) -> bool:
	if party == null or party.phase != VisitorTypes.Phase.STAYING or not has_talked(party) or is_accepted(party):
		return false
	var wanted := demand(party)
	if wanted.is_empty() or not missing(party, world).is_empty():
		return false
	party.deal = {
		MerchantVisitService.DEAL_WANTED: {},
		MerchantVisitService.DEAL_OFFERED: wanted.duplicate(),
		MerchantVisitService.DEAL_DELIVERED: {},
		MerchantVisitService.DEAL_NEGOTIATED: true,
		MerchantVisitService.DEAL_AGREED_DAY: now,
		MerchantVisitService.DEAL_DEADLINE_DAY: now + TRIBUTE_DAYS,
	}
	party.band_talk[ACCEPTED] = true
	party.band_talk[TRIBUTE_DEADLINE] = now + TRIBUTE_DAYS
	if DebugLogging.ENABLED:
		print("[BAND] Banda #%d: richiesta accettata, da consegnare entro il giorno %.2f: %s." % [party.id, now + TRIBUTE_DAYS, str(wanted)])
	return true


# Ultimo carico consegnato (MerchantVisitService.on_load_delivered): la chiusura la fa tick_tribute al giro dopo.
static func on_tribute_delivered(party: VisitorParty) -> void:
	party.band_talk[TRIBUTE_PAID] = true
	if DebugLogging.ENABLED:
		print("[BAND] Banda #%d: consegnato tutto." % party.id)


# Giorni che restano per consegnare (0 se scaduto).
static func tribute_days_left(party: VisitorParty, now: float) -> float:
	return maxf(0.0, float(party.band_talk.get(TRIBUTE_DEADLINE, now)) - now)


# Ogni giro in sosta dopo Accettiamo (BandVisitService.tick). WAITING: si aspetta la consegna (avviso giallo a metà
# tempo); PAID: consegnato tutto, la banda si tiene le merci (TRIBUTE) e il chiamante la fa partire in pace; FAILED: tempo
# scaduto, si tiene quanto consegnato e il chiamante fa partire la razzia (avviso rosso qui).
static func tick_tribute(party: VisitorParty, game_data: GameData, now: float, effects: GameEffects) -> int:
	if not is_accepted(party) or party.deal.is_empty():
		return TributeState.NONE
	if bool(party.band_talk.get(TRIBUTE_PAID, false)):
		_take_delivered(party, game_data)
		return TributeState.PAID
	var deadline := float(party.band_talk.get(TRIBUTE_DEADLINE, now))
	if now >= deadline:
		_take_delivered(party, game_data)
		if DebugLogging.ENABLED:
			print("[BAND] Banda #%d: consegna non finita in tempo, si tiene %s e attacca." % [party.id,
				str(party.band_talk.get(TRIBUTE, {}))])
		if effects != null:
			effects.notify(NotificationTypes.NotificationPopupType.BAND_ATTACK,
				GameContext.tr_text("notification_band_tribute_failed"), false, NotificationTypes.target_party(party.id))
		return TributeState.FAILED
	if not bool(party.band_talk.get(TRIBUTE_HALF_NOTIFIED, false)) and now >= deadline - TRIBUTE_DAYS * 0.5:
		party.band_talk[TRIBUTE_HALF_NOTIFIED] = true
		if effects != null:
			effects.notify(NotificationTypes.NotificationPopupType.TASK_REJECTED,
				GameContext.tr_text("notification_band_tribute_half").format({"days": "%.1f" % (deadline - now)}), false,
				NotificationTypes.target_party(party.id))
	return TributeState.WAITING


# Il mucchio di quanto consegnato passa alla banda (TRIBUTE) e sparisce; l'accordo si chiude.
static func _take_delivered(party: VisitorParty, game_data: GameData) -> void:
	var taken: Dictionary = party.band_talk.get(TRIBUTE, {})
	var pile := GroundPileService.find_by_id(game_data, int(party.deal.get(MerchantVisitService.DEAL_DELIVERED_PILE_ID, -1)))
	if pile != null and pile.merchant_party_id == party.id:
		for resource_name in pile.resources:
			taken[String(resource_name)] = int(taken.get(resource_name, 0)) + pile.get_quantity(String(resource_name))
		GroundPileService.remove_pile(game_data, pile)
	party.band_talk[TRIBUTE] = taken
	party.deal = {}


static func _find_party(game_data: GameData, party_id: int) -> VisitorParty:
	if game_data == null:
		return null
	for party in game_data.visitor_parties:
		if party.id == party_id:
			return party
	return null
