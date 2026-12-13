class_name ChiefElectionService
extends RefCounted

# Elezione del capo (2026-12-09, richiesta utente — idea Capo villaggio, passo 3a; dati in ChiefElectionRiteRules,
# chief_election.tres). Servizio senza stato: il raduno è un rito sociale (SocialRiteService, record in
# GameData.active_social_rites), l'esito in attesa della scelta sul villaggio (Village.chief_candidate_ids, salvato).
#   - Avvio (tick, giro al secondo): un villaggio senza capo e senza candidati in attesa, con la Capanna del capo finita e
#     il centro che ospita il rito (il Cerchio sacro del consiglio) libero, chiama l'elezione subito, in qualunque giorno.
#     Guida l'adulto con più Leadership (RiteService.can_celebrate). Mai ordinabile (RiteService.is_scheduled_only).
#   - Raduno: convocati tutti; comincia appena al cerchio c'è min_present_ratio degli adulti (fasce counted_age_bands,
#     malati esclusi), altrimenti allo scadere di wait_days con chi c'è. Non fallisce: se non c'è nessun adulto si annulla
#     e il giro seguente lo richiama.
#   - Fine (feast_days dopo l'inizio): felicità, socialità e coesione del raduno, poi i candidati = gli adulti presenti
#     con la somma più alta delle candidate_skills, salvati sul villaggio. Passo 3a: solo nel log; la finestra di scelta
#     è il passo 3b.

const RITE_ID := "chief_election"
const CHIEF_HUT_TYPE := "chief_hut"
# Nel record del rito sociale: momento della chiamata e dell'inizio (giorni, con la frazione).
const RECORD_CALL_KEY := "election_call"
const RECORD_START_KEY := "election_start"
# Tra due tentativi di chiamata non riusciti (guida occupata da un bisogno urgente, cerchio occupato): giorni di gioco.
const RETRY_DAYS := 0.25

# Ultimo tentativo di chiamata per villaggio (id -> momento): solo in memoria, non serve salvarlo.
static var _last_attempt: Dictionary = {}
# Effetto verso la scena (2026-12-09, passo 3d), impostato da GameScene: Callable(Village, chief_name: String), avviso
# della morte del capo (GameScene._on_chief_gone).
static var chief_gone_emitter: Callable = Callable()


static func log_event(text: String) -> void:
	if DebugLogging.ENABLED and DebugLogging.SHOW_CHIEF_ELECTION_LOGS:
		print("[ELEZIONE] %s" % text)


static func get_rules() -> ChiefElectionRiteRules:
	return RiteService.get_rules(RITE_ID) as ChiefElectionRiteRules


# Giro al secondo (GameSimulation.tick_second): `now` è il momento di gioco in giorni, con la frazione del giorno.
static func tick(world: World, game_data: GameData, individuals: Array, now: float) -> void:
	var rules := get_rules()
	var folk := GameSettings.active_human_folk
	if rules == null or world == null or game_data == null or folk == null:
		return
	for village in folk.villages:
		_check_chief_gone(village, individuals, game_data)
		var circle := _election_building(world, village, rules)
		if circle == null:
			continue
		var record := SocialRiteService.find_rite(game_data, circle.id)
		if not record.is_empty():
			if String(record.get("rite_id", "")) == RITE_ID:
				_advance(record, circle, rules, individuals, game_data, now)
			continue
		if village.has_chief() or not village.chief_candidate_ids.is_empty():
			continue
		if not has_finished_chief_hut(world, village):
			continue
		var last_attempt := float(_last_attempt.get(village.id, -INF))
		if now >= last_attempt and now - last_attempt < RETRY_DAYS:
			continue
		_last_attempt[village.id] = now
		_call(circle, village, rules, individuals, game_data, world, now)


# Morte del capo (2026-12-09, passo 3d): se il capo non è più tra gli abitanti (morto, o portato via), il villaggio resta
# senza capo (la fiducia di ognuno si ferma al valore di oggi, VillageService.is_loyalty_active), il capo diventa il capo
# precedente (base ereditaria, ChiefTrustService) e il giro al secondo richiama subito l'elezione. La sua famiglia resta
# nella Capanna del capo fino alla nuova elezione (AssignHouseService._assign_chief_houses).
static func _check_chief_gone(village: Village, individuals: Array, game_data: GameData) -> void:
	if not village.has_chief() or _find(individuals, village.chief_individual_id) != null:
		return
	var chief_id := village.chief_individual_id
	var record := ChiefTrustService.find_death_record(chief_id, game_data)
	var chief_name := String(record.get("name", "#%d" % chief_id))
	village.previous_chief_individual_id = chief_id
	village.chief_individual_id = -1
	ChronicleService.end_chief_term(game_data, village, chief_id, int(record.get("cause", -1)))  # Storia: fine del mandato.
	village.chief_candidate_ids.clear()
	log_event("il capo #%d %s di %s non c'è più: fiducia ferma, si richiama l'elezione." % [
		chief_id, chief_name, village.get_display_name()
	])
	# Capo cacciato (2026-12-12, rivolta): l'avviso rosso l'ha già dato ChiefRevoltService.
	if chief_gone_emitter.is_valid() and int(record.get("cause", -1)) != DeathTypes.DeathCause.EXILED:
		chief_gone_emitter.call(village, chief_name)


# true se `village` ha una Capanna del capo finita e in servizio.
static func has_finished_chief_hut(world: World, village: Village) -> bool:
	for building in world.buildings:
		if building.building_type_name == CHIEF_HUT_TYPE and building.village_id == village.id \
				and RiteService.is_building_usable(building):
			return true
	return false


# Il centro di `village` se ospita l'elezione (tipo nei building_types, completo e in servizio), altrimenti null.
static func _election_building(world: World, village: Village, rules: ChiefElectionRiteRules) -> Building:
	var center := VillageService.find_center_building(world, village)
	if center == null or not RiteService.is_building_usable(center) or not rules.building_types.has(center.building_type_name):
		return null
	return center


# Chi guida: tra gli abitanti del villaggio che possono guidare (età del rito, non malati), quello con più Leadership.
static func pick_organizer(village: Village, rules: ChiefElectionRiteRules, individuals: Array, game_data: GameData) -> HumanIndividual:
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


# Chiamata: rito sociale con chi guida e convocazione di tutto il villaggio.
static func _call(
	circle: Building, village: Village, rules: ChiefElectionRiteRules, individuals: Array, game_data: GameData, world: World,
	now: float
) -> void:
	var organizer := pick_organizer(village, rules, individuals, game_data)
	if organizer == null:
		return
	var rejection := SocialRiteService.start(organizer, circle, rules, individuals, game_data, world)
	if rejection != "":
		log_event("chiamata all'edificio #%d non partita (%s), si riprova." % [circle.id, rejection])
		return
	SocialRiteService.find_rite(game_data, circle.id)[RECORD_CALL_KEY] = now
	log_event("capanna del capo finita: %s va al cerchio #%d, guida #%d %s (leadership %d)." % [
		village.get_display_name(), circle.id, organizer.id, organizer.name, int(organizer.skill_leadership)
	])


# Inizio (quota di adulti presenti, o attesa scaduta con almeno un adulto) e fine dopo feast_days.
static func _advance(
	record: Dictionary, circle: Building, rules: ChiefElectionRiteRules, individuals: Array, game_data: GameData, now: float
) -> void:
	var phase := String(record.get("phase", ""))
	if phase == SocialRiteService.PHASE_FEASTING:
		if now >= float(record.get(RECORD_START_KEY, now)) + rules.feast_days:
			SocialRiteService.finish_scheduled(circle, individuals, game_data)
		return
	if phase != SocialRiteService.PHASE_WAITING:
		return
	var adults := 0
	var present := 0
	for member in SocialRiteService._village_members(circle, individuals):
		if not _is_counted_adult(member, rules, game_data):
			continue
		adults += 1
		if SocialRiteService.is_attending(member, circle.id):
			present += 1
	var needed := ceili(rules.min_present_ratio * float(adults))
	var call_time := float(record.get(RECORD_CALL_KEY, now))
	var expired := now >= call_time + rules.wait_days
	if present < needed and not expired:
		return
	if present == 0:
		log_event("all'edificio #%d nessun adulto al cerchio in %.1f giorni: elezione annullata, si richiama." % [
			circle.id, rules.wait_days
		])
		SocialRiteService.cancel(circle, individuals, game_data, false)
		return
	SocialRiteService.begin_scheduled(circle)
	record[RECORD_START_KEY] = now
	log_event("comincia all'edificio #%d: al cerchio %d adulti su %d (%s)." % [
		circle.id, present, adults, "attesa scaduta" if present < needed else "quota raggiunta"
	])


static func _is_counted_adult(individual: HumanIndividual, rules: ChiefElectionRiteRules, game_data: GameData) -> bool:
	return not individual.is_sick() and rules.counted_age_bands.has(SocialRiteService._age_band(individual, game_data))


# Somma delle skill dei candidati (candidate_skills, stesso peso).
static func get_candidate_score(individual: HumanIndividual, rules: ChiefElectionRiteRules) -> float:
	var total := 0.0
	for skill_name in rules.candidate_skills:
		total += float(individual.get(skill_name))
	return total


# Candidati: gli adulti presenti ammessi dalla scelta `option` di "Chi può guidare il villaggio" (TraditionService), con
# la somma più alta (a parità, l'id più basso); al massimo `limit` (negativo = candidate_count, 0 = tutti).
static func pick_candidates(
	present: Array[HumanIndividual], rules: ChiefElectionRiteRules, game_data: GameData,
	option: String = TraditionService.CHIEF_ANYONE, limit: int = -1
) -> Array[HumanIndividual]:
	var adults: Array[HumanIndividual] = []
	for member in present:
		if _is_counted_adult(member, rules, game_data) and TraditionService.option_allows_chief(option, member):
			adults.append(member)
	adults.sort_custom(func(a: HumanIndividual, b: HumanIndividual) -> bool:
		var score_a := get_candidate_score(a, rules)
		var score_b := get_candidate_score(b, rules)
		return score_a > score_b if score_a != score_b else a.id < b.id
	)
	if limit == 0:
		return adults
	return adults.slice(0, rules.candidate_count if limit < 0 else limit)


# Tutte le skill di un abitante, in ordine: quelle dei candidati sono in candidate_skills, le altre più piccole nella
# finestra.
const ALL_SKILLS: Array[String] = [
	"skill_leadership", "skill_social", "skill_ritual", "skill_military", "skill_cognition", "skill_management",
	"skill_builder", "skill_transporter", "skill_gathering", "skill_hunting", "skill_fishing", "skill_crafting",
	"skill_medicine", "skill_farming", "skill_husbandry",
]


# Villaggio con un'elezione in attesa della scelta (candidati salvati, nessun capo), il primo; null se nessuno. I
# candidati morti o andati via escono dalla lista; se non ne resta nessuno la lista si svuota e il giro al secondo
# richiama l'elezione.
static func find_pending_village(individuals: Array) -> Village:
	var folk := GameSettings.active_human_folk
	if folk == null:
		return null
	for village in folk.villages:
		if village.has_chief() or village.chief_candidate_ids.is_empty():
			continue
		for candidate_id in village.chief_candidate_ids.duplicate():
			var candidate := _find(individuals, candidate_id)
			if candidate == null or candidate.village_ref != village or not TraditionService.can_lead(village, candidate):
				village.chief_candidate_ids.erase(candidate_id)
		if not village.chief_candidate_ids.is_empty():
			return village
		log_event("nessun candidato di %s è ancora nel villaggio: si richiama l'elezione." % village.get_display_name())
	return null


# Dati della finestra per l'elezione in attesa di `village` (ChiefElectionDialog.open_election), dai presenti salvati
# (Village.chief_candidate_ids): vedi _describe_election.
static func describe_election(village: Village, individuals: Array, game_data: GameData) -> Dictionary:
	var pool: Array[HumanIndividual] = []
	for candidate_id in village.chief_candidate_ids:
		var candidate := _find(individuals, candidate_id)
		if candidate != null:
			pool.append(candidate)
	return _describe_election(pool, village, individuals, game_data)


# Anteprima della finestra (2026-12-09, pulsante 👑 della barra di debug): come se tutti gli adulti (fasce
# counted_age_bands, malati esclusi) fossero presenti, nel villaggio del primo di loro (anche nessuno). Non tocca nulla:
# Eleggi non vale (elect rifiuta chi non è tra i presenti salvati).
static func describe_preview(individuals: Array[HumanIndividual], game_data: GameData) -> Dictionary:
	var rules := get_rules()
	if rules == null:
		return {}
	var pool := pick_candidates(individuals, rules, game_data, TraditionService.CHIEF_ANYONE, 0)
	var village: Village = pool[0].village_ref if not pool.is_empty() else null
	return _describe_election(pool, village, individuals, game_data)


# Tradizione "Chi può guidare il villaggio" (T3, 2026-12-10): {"locked": già fissata (dalla seconda elezione),
# "selected": scelta in vigore o di partenza, "options": [{"id", "name", "description"} (chiavi tr)], "candidates":
# {id della scelta: righe dei candidati (_describe), i migliori candidate_count tra `pool` ammessi da quella scelta}}.
static func _describe_election(pool: Array[HumanIndividual], village: Village, individuals: Array, game_data: GameData) -> Dictionary:
	var rules := get_rules()
	var tradition := TraditionService.get_rules(TraditionService.CHIEF_ELIGIBILITY)
	var locked := TraditionService.is_chosen(village, TraditionService.CHIEF_ELIGIBILITY)
	var options: Array = []
	var candidates: Dictionary = {}
	var option_ids: Array[String] = tradition.option_ids if tradition != null else [TraditionService.CHIEF_ANYONE]
	for option_id in option_ids:
		options.append({
			"id": option_id,
			"name": tradition.get_option_name(option_id) if tradition != null else option_id,
			"description": tradition.get_option_description(option_id) if tradition != null else "",
		})
		candidates[option_id] = _describe(pick_candidates(pool, rules, game_data, option_id), village, individuals, game_data) \
			if rules != null else []
	return {
		"locked": locked, "selected": TraditionService.get_option(village, TraditionService.CHIEF_ELIGIBILITY),
		"options": options, "candidates": candidates,
	}


static func _describe(candidates: Array[HumanIndividual], village: Village, individuals: Array, game_data: GameData) -> Array:
	var rules := get_rules()
	var result: Array = []
	if rules == null:
		return result
	var hut_rules := BuildingCalculator.get_building_rules(CHIEF_HUT_TYPE)
	var seats := hut_rules.max_residents if hut_rules != null and hut_rules.max_residents > 0 else 8
	var heirs := ChiefTrustService.get_previous_chief_relatives(village, individuals, game_data)
	var previous_id: int = village.previous_chief_individual_id if village != null else -1
	var previous_name := previous_chief_name(village, individuals, game_data) if village != null else ""
	for candidate in candidates:
		var main_skills: Array = []
		var other_skills: Array = []
		for skill_name in ALL_SKILLS:
			var entry := {"skill": skill_name, "value": float(candidate.get(skill_name))}
			(main_skills if rules.candidate_skills.has(skill_name) else other_skills).append(entry)
		result.append({
			"id": candidate.id, "name": candidate.name, "age": candidate.get_age(game_data.get_absolute_day()),
			"sum": get_candidate_score(candidate, rules), "main_skills": main_skills, "other_skills": other_skills,
			"health": _fraction(candidate.current_health, candidate.max_health),
			"happiness": _fraction(candidate.current_happiness, candidate.max_happiness),
			"faith": _fraction(candidate.current_faith, candidate.max_faith),
			"family_count": mini(ChiefTrustService.get_family(candidate, individuals).size(), seats),
			"trust": ChiefTrustService.get_average_initial_trust(candidate, village, individuals, rules),
			# Parente del capo precedente (passo 3d): nome del capo precedente, "" se no.
			"heir_of": previous_name if heirs.has(candidate.id) else "",
		})
	return result


# Scelta del giocatore nella finestra (passi 3b-3c): il capo è salvato nel villaggio (accende la Fiducia nel capo), i
# candidati si svuotano, ogni abitante riceve la sua fiducia iniziale (ChiefTrustService; il capo stesso la massima) e la
# famiglia del capo entra nella Capanna del capo (AssignHouseService, passata delle case del capo). L'avviso lo dà la
# scena con l'eletto restituito; null se la scelta non vale più.
# `option`: la scelta di "Chi può guidare il villaggio" nella finestra; alla prima elezione si fissa qui (T3), dopo vale
# quella in vigore.
static func elect(
	village_id: int, individual_id: int, option: String, individuals: Array[HumanIndividual], world: World,
	game_data: GameData
) -> HumanIndividual:
	var folk := GameSettings.active_human_folk
	var village: Village = folk.find_village(village_id) if folk != null else null
	var chief := _find(individuals, individual_id)
	var rules := get_rules()
	if village == null or chief == null or rules == null or village.has_chief() \
			or not village.chief_candidate_ids.has(individual_id):
		return null
	var tradition_chosen := TraditionService.is_chosen(village, TraditionService.CHIEF_ELIGIBILITY)
	if tradition_chosen:
		option = TraditionService.get_option(village, TraditionService.CHIEF_ELIGIBILITY)
	if not TraditionService.option_allows_chief(option, chief):
		return null
	if not tradition_chosen:
		TraditionService.choose(village, TraditionService.CHIEF_ELIGIBILITY, option, game_data.get_absolute_day())
	village.chief_individual_id = chief.id
	village.chief_candidate_ids.clear()
	var family_ids: Dictionary = {}
	for member in ChiefTrustService.get_family(chief, individuals):
		family_ids[member.id] = true
	var heir := ChiefTrustService.get_previous_chief_relatives(village, individuals, game_data).has(chief.id)
	var inhabitants := ChiefTrustService.get_trusting_inhabitants(chief, village, individuals)
	# Rapporti calcolati tutti prima di scrivere: la base ereditaria legge la fiducia nel capo precedente.
	var ratios: Array[float] = []
	var total := 0.0
	for inhabitant in inhabitants:
		var ratio := ChiefTrustService.get_initial_trust_ratio(chief, inhabitant, rules, family_ids, heir)
		ratios.append(ratio)
		total += ratio
	for index in inhabitants.size():
		inhabitants[index].current_loyalty = ratios[index] * inhabitants[index].max_loyalty
	chief.current_loyalty = chief.max_loyalty
	log_event("%s elegge capo #%d %s%s: fiducia iniziale media %.0f%% su %d abitanti." % [
		village.get_display_name(), chief.id, chief.name, " (parente del capo precedente)" if heir else "",
		100.0 * total / float(inhabitants.size()) if not inhabitants.is_empty() else 0.0, inhabitants.size(),
	])
	# Trasloco della famiglia all'arrivo del corteo (2026-12-13, ChiefProcessionService.start, chiamato dalla scena):
	# fino ad allora la Capanna resta a chi c'è (AssignHouseService._assign_chief_houses).
	village.chief_procession = {ChiefProcessionService.PENDING: true}
	# Storia della partita (G4 la prima elezione, M1 le altre, 2026-12-12).
	ChronicleService.on_chief_elected(game_data, village, chief, previous_chief_name(village, individuals, game_data))
	return chief


# Nome del capo precedente: dai morti, o tra i vivi (2026-12-13: decaduto senza Capanna, resta abitante). "" se nessuno.
static func previous_chief_name(village: Village, individuals: Array, game_data: GameData) -> String:
	var previous_id := village.previous_chief_individual_id
	if previous_id < 0:
		return ""
	var living := _find(individuals, previous_id)
	if living != null:
		return living.name
	return String(ChiefTrustService.find_death_record(previous_id, game_data).get("name", ""))


static func _fraction(current: float, maximum: float) -> float:
	return clampf(current / maximum, 0.0, 1.0) if maximum > 0.0 else 0.0


static func _find(individuals: Array, individual_id: int) -> HumanIndividual:
	for member in individuals:
		var individual := member as HumanIndividual
		if individual != null and individual.id == individual_id:
			return individual
	return null


# Fine dell'elezione (SocialRiteService._finish, presenti già contati): effetti del raduno e candidati sul villaggio.
static func on_finished(
	record: Dictionary, circle: Building, rules: ChiefElectionRiteRules, present: Array[HumanIndividual], game_data: GameData
) -> void:
	for member in present:
		member.current_happiness = clampf(member.current_happiness + rules.happiness_gain, 0.0, maxf(member.max_happiness, member.current_happiness))
		var is_organizer := member.id == int(record.get("organizer_id", -1))
		var social_gain := rules.social_gain_organizer if is_organizer else rules.social_gain_participant
		member.skill_social = minf(member.skill_social + social_gain, HumanIndividual.SKILL_MAX)
	var village := SocialRiteService._village_of(circle)
	VillageCohesionService.add(village, rules.cohesion_gain, "elezione del capo")
	if village == null:
		return
	# Corteo del capo (2026-12-13): i presenti seguiranno l'eletto alla Capanna.
	village.chief_election_present_ids.clear()
	for member in present:
		village.chief_election_present_ids.append(member.id)
	# Tutti gli adulti presenti ammessi dalla tradizione in vigore (alla prima elezione tutti: la finestra sceglie la
	# tradizione e rifà i candidati); la finestra ne mostra i migliori. Nessuno ammesso: si richiama l'elezione.
	var option := TraditionService.get_option(village, TraditionService.CHIEF_ELIGIBILITY) \
		if TraditionService.is_chosen(village, TraditionService.CHIEF_ELIGIBILITY) else TraditionService.CHIEF_ANYONE
	var pool := pick_candidates(present, rules, game_data, option, 0)
	village.chief_candidate_ids.clear()
	for candidate in pool:
		village.chief_candidate_ids.append(candidate.id)
	var candidates := pool.slice(0, rules.candidate_count)
	log_event("finisce all'edificio #%d: %d presenti, %d adulti eleggibili (tradizione '%s') per %s, i migliori:" % [
		circle.id, present.size(), pool.size(), option, village.get_display_name()
	])
	if pool.is_empty():
		log_event("  nessun adulto eleggibile tra i presenti: si richiama l'elezione.")
	for candidate in candidates:
		var parts: Array[String] = []
		for skill_name in rules.candidate_skills:
			parts.append("%s %d" % [skill_name.trim_prefix("skill_"), int(candidate.get(skill_name))])
		log_event("  #%d %s: somma %d (%s)." % [
			candidate.id, candidate.name, int(get_candidate_score(candidate, rules)), ", ".join(parts)
		])
