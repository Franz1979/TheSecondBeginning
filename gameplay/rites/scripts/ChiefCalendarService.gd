class_name ChiefCalendarService
extends RefCounted

# Calendario del capo (2026-12-12, richiesta utente — passo 2 del giudizio): con un capo, il Consiglio degli anziani lo
# indice lui da solo, ogni council_frequency_days (mese, stagione, anno o mai), al Cerchio sacro del centro. Chi guida
# ogni riunione periodica lo sceglie il giocatore nella Capanna del capo: il capo stesso, il più adatto, o uno degli
# eleggibili. Se chi deve guidare non può (malato, lontano, impegnato) si aspetta fino a WAIT_DAYS giorni ricontrollando;
# poi guida il capo (se può), altrimenti il più adatto; nessuno: il Consiglio salta (solo coesione) e si riprova alla
# scadenza successiva. Senza capo il Consiglio si ordina a mano come prima. Il "Convoca adesso" verrà dopo.
# Stato nel villaggio (Village.council_*, assembly_leader), salvato. Senza stato qui, a parte il ritmo dei tentativi.

const COUNCIL_ID := "council_of_elders"
const ASSEMBLY_ID := "village_assembly"
const LEADER_CHIEF := -1
const LEADER_BEST := -2
# Frequenze del Consiglio, in giorni (0 = mai), nell'ordine del menu.
const COUNCIL_FREQUENCIES: Array[int] = [30, 91, 365, 0]
const COUNCIL_FREQUENCY_KEYS: Array[String] = [
	"chief_calendar_every_month", "chief_calendar_every_season", "chief_calendar_every_year", "chief_calendar_never",
]
# Rinvio massimo quando chi guida non può, in giorni.
const WAIT_DAYS := 3.0
# Ogni quanto si ritenta un avvio non riuscito, in giorni (un quarto di giornata).
const RETRY_DAYS := 0.25
# Gran consiglio annuale (2026-12-12, passo 3): giorno fisso dell'anno, giudica l'anno solare appena chiuso.
const ASSEMBLY_DAY_OF_YEAR := 30
const OUTCOME_SUCCESS := "success"
const OUTCOME_QUARREL := "quarrel"
const OUTCOME_SKIPPED := "skipped"

static var _last_attempt: Dictionary = {}


# Giro al secondo (GameSimulation.tick_second): per ogni villaggio con un capo, il Consiglio quando scade.
static func tick(world: World, game_data: GameData, individuals: Array, now: float) -> void:
	var folk := GameSettings.active_human_folk
	var rules := RiteService.get_rules(COUNCIL_ID) as PoliticalRiteRules
	if folk == null or world == null or game_data == null or rules == null:
		return
	_tick_assembly(folk, world, game_data, individuals, now)
	# Gran consiglio convocato (2026-12-13): prima del Consiglio degli anziani, che altrimenti gli prende il Cerchio.
	CouncilMotiveService.tick(folk, world, game_data, individuals, now)
	for village in folk.villages:
		if not village.has_chief() or village.council_frequency_days <= 0:
			continue
		var circle := VillageService.find_center_building(world, village)
		if circle == null or not RiteService.is_building_usable(circle) or not rules.building_types.has(circle.building_type_name):
			continue
		if not SocialRiteService.find_rite(game_data, circle.id).is_empty():
			continue
		if get_days_until_council(village, circle, game_data) > 0:
			village.council_waiting_since = -1.0
			continue
		var last := float(_last_attempt.get(village.id, -INF))
		if now < last:
			last = -INF
		if now - last < RETRY_DAYS:
			continue
		_last_attempt[village.id] = now
		_try_call_council(village, circle, rules, individuals, game_data, world, now)


# Giorni che mancano al prossimo Consiglio indetto dal capo (0 = è ora). Primo Consiglio: subito, o dopo l'attesa minima
# dall'ultimo tenuto a mano.
static func get_days_until_council(village: Village, circle: Building, game_data: GameData) -> int:
	if village.council_frequency_days <= 0:
		return -1
	var today := game_data.get_absolute_day()
	var last := village.council_last_call_day
	if last < 0 and circle != null and circle.last_rite_end_day.has(COUNCIL_ID):
		last = int(circle.last_rite_end_day[COUNCIL_ID])
	if last < 0:
		return 0
	return maxi(last + village.council_frequency_days - today, 0)


static func _try_call_council(
	village: Village, circle: Building, rules: PoliticalRiteRules, individuals: Array, game_data: GameData, world: World,
	now: float
) -> void:
	if village.council_waiting_since < 0.0:
		village.council_waiting_since = now
	var waited := now - village.council_waiting_since
	var leader := resolve_leader(village, village.council_leader, rules, individuals, game_data)
	if leader != null and _start(leader, circle, rules, individuals, game_data, world):
		_called(village, game_data, "guida #%d %s" % [leader.id, leader.name])
		return
	if waited < WAIT_DAYS:
		return
	# Rinvio finito: il capo, se può, altrimenti il più adatto.
	for fallback in [LEADER_CHIEF, LEADER_BEST]:
		var other := resolve_leader(village, fallback, rules, individuals, game_data)
		if other != null and other != leader and _start(other, circle, rules, individuals, game_data, world):
			_called(village, game_data, "dopo %.1f giorni di rinvio guida #%d %s" % [waited, other.id, other.name])
			return
	PoliticalRiteService.apply_skip(circle, rules, village, individuals)
	_called(village, game_data, "saltato: nessuno può guidarlo dopo %.0f giorni" % WAIT_DAYS)


static func _start(
	leader: HumanIndividual, circle: Building, rules: PoliticalRiteRules, individuals: Array, game_data: GameData, world: World
) -> bool:
	return SocialRiteService.start(leader, circle, rules, individuals, game_data, world) == ""


static func _called(village: Village, game_data: GameData, detail: String) -> void:
	village.council_last_call_day = game_data.get_absolute_day()
	village.council_waiting_since = -1.0
	ChiefElectionService.log_event("Consiglio degli anziani indetto dal capo di %s: %s." % [village.get_display_name(), detail])


# Chi guida secondo la scelta `choice` (LEADER_CHIEF, LEADER_BEST o un id), oggi disponibile; null se non può nessuno.
# Il capo guida senza minimo di Leadership, ma solo nelle età del rito (il Consiglio degli anziani: maturi e anziani).
# Un abitante scelto morto o andato via: la scelta torna sul capo (vale anche per il Gran consiglio).
static func resolve_leader(
	village: Village, choice: int, rules: PoliticalRiteRules, individuals: Array, game_data: GameData
) -> HumanIndividual:
	match choice:
		LEADER_CHIEF:
			var chief := _find(individuals, village.chief_individual_id)
			return chief if chief != null and can_chief_lead(chief, rules, game_data) and not chief.is_sick() else null
		LEADER_BEST:
			return find_best(village, rules, individuals, game_data)
	var chosen := _find(individuals, choice)
	if chosen == null or chosen.village_ref != village:
		_reset_choice(village, rules, choice)
		return null
	return chosen if RiteService.can_celebrate(rules, chosen, SocialRiteService._age_band(chosen, game_data)) else null


static func _reset_choice(village: Village, rules: PoliticalRiteRules, choice: int) -> void:
	if rules.id == COUNCIL_ID and village.council_leader == choice:
		village.council_leader = LEADER_CHIEF
	elif rules.id == ASSEMBLY_ID and village.assembly_leader == choice:
		village.assembly_leader = LEADER_CHIEF
	ChiefElectionService.log_event("chi doveva guidare '%s' a %s non c'è più: torna il capo." % [rules.id, village.get_display_name()])


# Il capo può guidare `rules` per età (il minimo di Leadership non vale per lui).
static func can_chief_lead(chief: HumanIndividual, rules: PoliticalRiteRules, game_data: GameData) -> bool:
	return rules.allowed_age_bands.is_empty() or rules.allowed_age_bands.has(SocialRiteService._age_band(chief, game_data))


# Il più adatto: chi può guidare (età, Leadership minima, non malato) con più Leadership.
static func find_best(village: Village, rules: PoliticalRiteRules, individuals: Array, game_data: GameData) -> HumanIndividual:
	var best: HumanIndividual = null
	for member in individuals:
		var individual := member as HumanIndividual
		if individual == null or individual.village_ref != village:
			continue
		if not RiteService.can_celebrate(rules, individual, SocialRiteService._age_band(individual, game_data)):
			continue
		if best == null or individual.skill_leadership > best.skill_leadership:
			best = individual
	return best


# Eleggibili per la scelta "uno preciso" (menu della Capanna): età del rito e Leadership minima, anche se oggi malati;
# il capo escluso (ha la sua voce). Ordinati per Leadership.
static func list_eligible(village: Village, rules: PoliticalRiteRules, individuals: Array, game_data: GameData) -> Array[HumanIndividual]:
	var result: Array[HumanIndividual] = []
	for member in individuals:
		var individual := member as HumanIndividual
		if individual == null or individual.village_ref != village or individual.id == village.chief_individual_id:
			continue
		if not rules.allowed_age_bands.is_empty() and not rules.allowed_age_bands.has(SocialRiteService._age_band(individual, game_data)):
			continue
		if individual.skill_leadership < rules.min_skill:
			continue
		result.append(individual)
	result.sort_custom(func(a: HumanIndividual, b: HumanIndividual) -> bool: return a.skill_leadership > b.skill_leadership)
	return result


static func _find(individuals: Array, individual_id: int) -> HumanIndividual:
	if individual_id < 0:
		return null
	for member in individuals:
		var individual := member as HumanIndividual
		if individual != null and individual.id == individual_id:
			return individual
	return null



# --- Gran consiglio annuale (2026-12-12, passo 3) ---------------------------------------------------------------------
# Dal giorno ASSEMBLY_DAY_OF_YEAR, una volta l'anno, in ogni villaggio con un capo, al Cerchio sacro del centro. Guida chi
# è scelto nella Capanna (assembly_leader), con lo stesso rinvio del Consiglio. Meno di min_village_adults adulti: non si
# tiene, senza perdite. Se il Cerchio è occupato (un altro rito) si aspetta che si liberi. L'attesa dei presenti, la lite,
# gli effetti e il salto sono quelli delle riunioni politiche (SocialRiteService, PoliticalRiteService), con i valori di
# village_assembly.tres; l'esito arriva a on_assembly_ended.
static func _tick_assembly(folk: Folk, world: World, game_data: GameData, individuals: Array, now: float) -> void:
	if game_data.current_day < ASSEMBLY_DAY_OF_YEAR:
		return
	var rules := RiteService.get_rules(ASSEMBLY_ID) as PoliticalRiteRules
	if rules == null:
		return
	for village in folk.villages:
		if not village.has_chief() or village.assembly_last_year >= game_data.year:
			continue
		var circle := VillageService.find_center_building(world, village)
		if circle == null or not RiteService.is_building_usable(circle) or not rules.building_types.has(circle.building_type_name):
			continue
		if not SocialRiteService.find_rite(game_data, circle.id).is_empty():
			continue
		var key := "assembly_%d" % village.id
		var last := float(_last_attempt.get(key, -INF))
		if now < last:
			last = -INF
		if now - last < RETRY_DAYS:
			continue
		_last_attempt[key] = now
		if count_adults(village, circle, individuals, game_data) < rules.min_village_adults:
			village.assembly_last_year = game_data.year
			ChiefElectionService.log_event("Gran consiglio di %s non tenuto: meno di %d adulti, nessuna perdita." % [
				village.get_display_name(), rules.min_village_adults
			])
			continue
		_try_call_assembly(village, circle, rules, individuals, game_data, world, now)


static func _try_call_assembly(
	village: Village, circle: Building, rules: PoliticalRiteRules, individuals: Array, game_data: GameData, world: World,
	now: float
) -> void:
	if village.assembly_waiting_since < 0.0:
		village.assembly_waiting_since = now
	var waited := now - village.assembly_waiting_since
	var leader := resolve_leader(village, village.assembly_leader, rules, individuals, game_data)
	if leader != null and _start(leader, circle, rules, individuals, game_data, world):
		_assembly_called(village, game_data, "guida #%d %s" % [leader.id, leader.name])
		return
	if waited < WAIT_DAYS:
		return
	for fallback in [LEADER_CHIEF, LEADER_BEST]:
		var other := resolve_leader(village, fallback, rules, individuals, game_data)
		if other != null and other != leader and _start(other, circle, rules, individuals, game_data, world):
			_assembly_called(village, game_data, "dopo %.1f giorni di rinvio guida #%d %s" % [waited, other.id, other.name])
			return
	_assembly_called(village, game_data, "saltato: nessuno può guidarlo dopo %.0f giorni" % WAIT_DAYS)
	PoliticalRiteService.apply_skip(circle, rules, village, individuals)


static func _assembly_called(village: Village, game_data: GameData, detail: String) -> void:
	village.assembly_last_year = game_data.year
	village.assembly_waiting_since = -1.0
	ChiefElectionService.log_event("Gran consiglio annuale di %s: %s." % [village.get_display_name(), detail])


# Adulti del villaggio (età che contano per le riunioni), per il minimo di min_village_adults.
static func count_adults(village: Village, circle: Building, individuals: Array, game_data: GameData) -> int:
	var count := 0
	for member in SocialRiteService._village_members(circle, individuals):
		if member.village_ref == village and SocialRiteService._counts_as_adult(member, game_data):
			count += 1
	return count


# Giorni al prossimo Gran consiglio annuale (0 = oggi o in attesa).
static func get_days_until_assembly(village: Village, game_data: GameData) -> int:
	if village.assembly_last_year < game_data.year and game_data.current_day >= ASSEMBLY_DAY_OF_YEAR:
		return 0
	var target := ASSEMBLY_DAY_OF_YEAR if game_data.current_day < ASSEMBLY_DAY_OF_YEAR else ASSEMBLY_DAY_OF_YEAR + GameData.DAYS_PER_YEAR
	return target - game_data.current_day


# Fine del Gran consiglio annuale (riuscito, in lite o saltato). Il giudizio del capo (passo 4) partirà da qui.
static func on_assembly_ended(village: Village, outcome: String) -> void:
	if village == null:
		return
	ChiefElectionService.log_event("Gran consiglio annuale di %s finito: %s." % [village.get_display_name(), outcome])
	# Giudizio del capo (2026-12-12, passo 4).
	ChiefJudgmentService.judge(village, outcome, GameSettings.active_human_individuals, GameSettings.active_game_data)
