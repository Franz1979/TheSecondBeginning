class_name ChiefJudgmentService
extends RefCounted

# Giudizio del capo (2026-12-12, richiesta utente — passo 4): alla fine del Gran consiglio annuale (riuscito, in lite o
# saltato) ogni abitante con la fiducia attiva (da ragazzo in su, presente o no; il capo no) dà un voto da 1 a 10
# all'operato del capo nell'anno solare appena chiuso, e il voto muove la sua fiducia: ogni punto sopra 6 +250, ogni
# punto sotto 6 −400. Capo in carica da meno di 6 mesi: solo il resoconto, niente voto sulla fiducia.
# Il voto è la media di 10 parametri da 1 a 10, ognuno 1/10: 7 del villaggio (popolazione, razzie, ricchezza pro capite,
# fame, morti premature, senzatetto, coesione) e 3 personali (mia fame, miei giorni senza casa, familiari persi).
# Contatori per anno solare: quelli dell'anno in corso (`judgment_counters`) e quelli dell'anno chiuso
# (`judgment_closed`), su Village e HumanIndividual, salvati; si chiudono al primo giorno contato del nuovo anno.
# Popolazione, ricchezza e coesione dalle foto di fine anno delle statistiche (le ultime due). Risultati: in
# HumanIndividual.last_judgment e in GameData.chief_judgments (storia per il resoconto del passo 5).

const TRUST_PER_POINT_ABOVE := 250.0
const TRUST_PER_POINT_BELOW := 400.0
const NEUTRAL_VOTE := 6.0
const MIN_TERM_DAYS := 182
# Parametri: popolazione e ricchezza 6 + variazione% / 5; coesione 6 ± 1 a punto.
const PERCENT_PER_POINT := 5.0
# Razzie: base senza razzie e voci.
const RAIDS_BASE := 8.0
const RAID_REPELLED := 1.0
const RAID_PAID := -1.0
const RAID_SUCCESS := -3.0
const RAID_ENEMY_FALLEN := 0.5
const RAID_KIDNAPPED := -1.0
const RAID_OUR_DEAD := -1.0
# Fame: −0,5 al giorno; senza casa: −1 ogni 10 giorni; morti premature: −2 per morto ogni 10 abitanti.
const HUNGER_PER_DAY := 0.5
const HOMELESS_DAYS_PER_POINT := 10.0
const PREMATURE_PER_DEATH := 2.0
const PREMATURE_PER_INHABITANTS := 10.0
# Familiari persi: partner o figlio −4, genitore o fratello −2.
const FAMILY_CLOSE := 4.0
const FAMILY_FAR := 2.0
const PREMATURE_CAUSES := [
	DeathTypes.DeathCause.STARVATION, DeathTypes.DeathCause.DEHYDRATION, DeathTypes.DeathCause.ILLNESS,
	DeathTypes.DeathCause.WOUNDS, DeathTypes.DeathCause.KILLED_BY_WOLF,
]
# Chiavi dei parametri (anche per le traduzioni del passo 5: "chief_judgment_param_<chiave>").
const COMMON_PARAMS: Array[String] = ["population", "raids", "wealth", "hunger", "premature_deaths", "homeless", "cohesion"]
const PERSONAL_PARAMS: Array[String] = ["my_hunger", "my_homeless", "family_lost"]


# --- Contatori ---------------------------------------------------------------------------------------------------------

static func _new_village_counters(year: int) -> Dictionary:
	return {"year": year, "days": 0, "resident_days": 0, "hunger_days": 0, "homeless_days": 0, "premature_deaths": 0,
		"kidnapped": 0, "combat_dead": 0, "raids": {}}


static func _new_individual_counters(year: int) -> Dictionary:
	return {"year": year, "hunger_days": 0, "homeless_days": 0, "family_close": 0, "family_far": 0}


static func _village_counters(village: Village, year: int) -> Dictionary:
	if int(village.judgment_counters.get("year", -1)) != year:
		if not village.judgment_counters.is_empty():
			village.judgment_closed = village.judgment_counters
		village.judgment_counters = _new_village_counters(year)
	return village.judgment_counters


static func _individual_counters(individual: HumanIndividual, year: int) -> Dictionary:
	if int(individual.judgment_counters.get("year", -1)) != year:
		if not individual.judgment_counters.is_empty():
			individual.judgment_closed = individual.judgment_counters
		individual.judgment_counters = _new_individual_counters(year)
	return individual.judgment_counters


static func _add(counters: Dictionary, key: String, amount: int = 1) -> void:
	counters[key] = int(counters.get(key, 0)) + amount


# Una volta al giorno (GameTimeService, giorno nuovo): giorni di fame (calorie del corpo a zero, starvation_days) e senza
# casa per villaggio e per abitante; solo chi sta in un villaggio.
static func on_day_advanced(individuals: Array[HumanIndividual], game_data: GameData) -> void:
	var folk := GameSettings.active_human_folk
	if folk == null or game_data == null:
		return
	var year := game_data.year
	for village in folk.villages:
		_add(_village_counters(village, year), "days")
	for individual in individuals:
		var village := individual.village_ref
		if village == null:
			continue
		var village_counters := _village_counters(village, year)
		var own := _individual_counters(individual, year)
		_add(village_counters, "resident_days")
		if individual.starvation_days > 0:
			_add(village_counters, "hunger_days")
			_add(own, "hunger_days")
		if individual.house_id == -1:
			_add(village_counters, "homeless_days")
			_add(own, "homeless_days")


# Morte o rapimento (ChiefTrustService.on_death, il morto ancora nella lista): morti premature, rapiti e caduti nello
# scontro del villaggio, familiari persi dei parenti (`close`/`far` già calcolati da chi chiama).
static func on_death(dead: HumanIndividual, cause: DeathTypes.DeathCause, game_data: GameData) -> void:
	var village := dead.village_ref
	if village == null or game_data == null:
		return
	var counters := _village_counters(village, game_data.year)
	if PREMATURE_CAUSES.has(cause):
		_add(counters, "premature_deaths")
	elif cause == DeathTypes.DeathCause.KIDNAPPED:
		_add(counters, "kidnapped")
	elif cause == DeathTypes.DeathCause.KILLED_IN_COMBAT:
		_add(counters, "combat_dead")


static func on_family_lost(relative: HumanIndividual, close: bool, game_data: GameData) -> void:
	if game_data == null or relative.village_ref == null:
		return
	_add(_individual_counters(relative, game_data.year), "family_close" if close else "family_far")


# Esito di una banda (BandHistoryService.record_outcome, ogni volta: conta l'esito finale): esito e nemici caduti.
static func on_band_outcome(party: VisitorParty, village: Village, game_data: GameData) -> void:
	if village == null or game_data == null:
		return
	var raids: Dictionary = _village_counters(village, game_data.year)["raids"]
	raids[str(party.id)] = {
		"outcome": int(party.band_outcome),
		"enemies": int(party.band_combat.get(BandFightService.REPORT_ENEMIES_FALLEN, 0)),
		# Contrattiamo (2026-12-12, passo C3): parte pagata del tributo, per il voto proporzionale.
		"paid_ratio": BandBargainService.paid_ratio(party),
	}


# --- Giudizio ---------------------------------------------------------------------------------------------------------

# Fine del Gran consiglio annuale (ChiefCalendarService.on_assembly_ended): parametri del villaggio, voto di ogni abitante,
# fiducia, storia. Ritorna la voce della storia (vuota se il villaggio non ha un capo).
static func judge(village: Village, outcome: String, individuals: Array, game_data: GameData) -> Dictionary:
	if village == null or not village.has_chief() or game_data == null:
		return {}
	var year := game_data.year
	# Contatori dell'anno chiuso: se l'anno nuovo non è ancora stato contato, quelli "in corso" sono già dell'anno prima.
	_village_counters(village, year)
	var closed: Dictionary = village.judgment_closed if int(village.judgment_closed.get("year", -1)) == year - 1 else {}
	var common := _common_params(village, closed, game_data)
	var chief: HumanIndividual = _find(individuals, village.chief_individual_id)
	var term_days := _term_days(village, game_data)
	var report_only := term_days >= 0 and term_days < MIN_TERM_DAYS
	var common_sum := 0.0
	for key in COMMON_PARAMS:
		common_sum += float((common[key] as Dictionary)["vote"])
	var votes_sum := 0.0
	var voters := 0
	var trust_before := 0.0
	var trust_after := 0.0
	var bands := {"bad": 0, "poor": 0, "fair": 0, "good": 0, "great": 0}
	for raw in individuals:
		var individual := raw as HumanIndividual
		if individual == null or individual.village_ref != village or individual.id == village.chief_individual_id:
			continue
		if not VillageService.is_loyalty_active(individual):
			continue
		var personal := _personal_params(individual, year)
		var vote := common_sum
		for key in PERSONAL_PARAMS:
			vote += float((personal[key] as Dictionary)["vote"])
		vote = vote / float(COMMON_PARAMS.size() + PERSONAL_PARAMS.size())
		var before := individual.current_loyalty
		var delta := 0.0 if report_only else get_trust_delta(vote)
		individual.current_loyalty = clampf(before + delta, 0.0, individual.max_loyalty)
		individual.last_judgment = {"year": year - 1, "vote": vote, "report_only": report_only, "params": personal,
			"trust_before": before, "trust_after": individual.current_loyalty}
		votes_sum += vote
		voters += 1
		trust_before += _ratio(before, individual.max_loyalty)
		trust_after += _ratio(individual.current_loyalty, individual.max_loyalty)
		bands[get_vote_band(vote)] = int(bands[get_vote_band(vote)]) + 1
	var average := votes_sum / float(voters) if voters > 0 else NEUTRAL_VOTE
	var entry := {
		"village_id": village.id, "chief_id": village.chief_individual_id, "chief_name": chief.name if chief != null else "",
		"year": year - 1, "judged_on_year": year, "judged_on_day": game_data.current_day, "outcome": outcome,
		"report_only": report_only, "vote": average, "voters": voters, "bands": bands, "params": common,
		"trust_before": trust_before / float(voters) if voters > 0 else 0.0,
		"trust_after": trust_after / float(voters) if voters > 0 else 0.0,
	}
	game_data.chief_judgments.append(entry)
	ChiefElectionService.log_event("GIUDIZIO di %s sull'anno %d (%s%s): voto medio %.1f da %d abitanti, fiducia media %.0f%% -> %.0f%%; %s." % [
		village.get_display_name(), year - 1, outcome, ", solo resoconto: capo da %d giorni" % term_days if report_only else "",
		average, voters, float(entry["trust_before"]) * 100.0, float(entry["trust_after"]) * 100.0, _params_text(common),
	])
	return entry


# Fiducia mossa da un voto: sopra 6 +250 a punto, sotto 6 −400 a punto.
static func get_trust_delta(vote: float) -> float:
	if vote >= NEUTRAL_VOTE:
		return (vote - NEUTRAL_VOTE) * TRUST_PER_POINT_ABOVE
	return (vote - NEUTRAL_VOTE) * TRUST_PER_POINT_BELOW


# Fascia del voto (1-3 Pessimo, 4-5 Scarso, 6 Sufficiente, 7-8 Buono, 9-10 Ottimo), sul voto arrotondato.
static func get_vote_band(vote: float) -> String:
	var rounded := roundi(vote)
	if rounded <= 3:
		return "bad"
	if rounded <= 5:
		return "poor"
	if rounded == 6:
		return "fair"
	if rounded <= 8:
		return "good"
	return "great"


static func _common_params(village: Village, closed: Dictionary, game_data: GameData) -> Dictionary:
	var params := {}
	# Popolazione: ultime due foto di fine anno.
	var population := _last_two(game_data.village_population_snapshots.get(village.id, {}))
	params["population"] = _change_param(population)
	# Ricchezza pro capite: somma delle parti / abitanti, nelle stesse foto.
	var wealth_by_year := {}
	var wealth_parts: Dictionary = game_data.village_wealth_snapshots.get(village.id, {})
	var population_by_year: Dictionary = game_data.village_population_snapshots.get(village.id, {})
	for part in wealth_parts:
		var by_year: Dictionary = wealth_parts[part]
		for year_key in by_year:
			wealth_by_year[int(year_key)] = float(wealth_by_year.get(int(year_key), 0.0)) + float(by_year[year_key])
	var per_capita := {}
	for year_key in wealth_by_year:
		var inhabitants := float(_get_year(population_by_year, year_key))
		if inhabitants > 0.0:
			per_capita[year_key] = float(wealth_by_year[year_key]) / inhabitants
	params["wealth"] = _change_param(_last_two(per_capita))
	# Coesione: 6 ± 1 a punto di variazione.
	var cohesion := _last_two(game_data.village_cohesion_snapshots.get(village.id, {}))
	if cohesion.size() == 2:
		var change := float(cohesion[1]) - float(cohesion[0])
		params["cohesion"] = {"data": [cohesion[0], cohesion[1]], "vote": _clamp_vote(NEUTRAL_VOTE + change)}
	else:
		params["cohesion"] = {"data": [], "vote": NEUTRAL_VOTE}
	# Razzie: base 8, voci per esito finale di ogni banda, nemici caduti, rapiti, nostri caduti.
	var raids: Dictionary = closed.get("raids", {})
	var raid_vote := RAIDS_BASE
	var raid_counts := {"repelled": 0, "paid": 0, "success": 0, "enemies": 0, "paid_percents": []}
	for raid in raids.values():
		match int((raid as Dictionary).get("outcome", 0)):
			VisitorTypes.BandOutcome.REPELLED_BY_WALLS, VisitorTypes.BandOutcome.REPELLED_BY_FIGHT, VisitorTypes.BandOutcome.REPELLED_BY_SHOW:
				raid_vote += RAID_REPELLED
				raid_counts["repelled"] = int(raid_counts["repelled"]) + 1
			VisitorTypes.BandOutcome.PAID:
				var paid := clampf(float((raid as Dictionary).get("paid_ratio", 1.0)), 0.0, 1.0)
				raid_vote += RAID_PAID * paid
				raid_counts["paid"] = int(raid_counts["paid"]) + 1
				(raid_counts["paid_percents"] as Array).append(roundi(paid * 100.0))
			VisitorTypes.BandOutcome.RAID_SUCCESS, VisitorTypes.BandOutcome.RAID_EMPTY:
				raid_vote += RAID_SUCCESS
				raid_counts["success"] = int(raid_counts["success"]) + 1
		var enemies := int((raid as Dictionary).get("enemies", 0))
		raid_vote += RAID_ENEMY_FALLEN * float(enemies)
		raid_counts["enemies"] = int(raid_counts["enemies"]) + enemies
	var kidnapped := int(closed.get("kidnapped", 0))
	var combat_dead := int(closed.get("combat_dead", 0))
	raid_vote += RAID_KIDNAPPED * float(kidnapped) + RAID_OUR_DEAD * float(combat_dead)
	raid_counts["kidnapped"] = kidnapped
	raid_counts["our_dead"] = combat_dead
	params["raids"] = {"data": raid_counts, "vote": _clamp_vote(raid_vote)}
	# Fame e senzatetto: giorni medi per abitante (giorni-persona / abitanti medi dell'anno).
	var days := int(closed.get("days", 0))
	var resident_days := int(closed.get("resident_days", 0))
	var average_inhabitants := float(resident_days) / float(days) if days > 0 else 0.0
	var hunger := float(closed.get("hunger_days", 0)) / average_inhabitants if average_inhabitants > 0.0 else 0.0
	params["hunger"] = {"data": hunger, "vote": _clamp_vote(10.0 - HUNGER_PER_DAY * hunger)}
	var homeless := float(closed.get("homeless_days", 0)) / average_inhabitants if average_inhabitants > 0.0 else 0.0
	params["homeless"] = {"data": homeless, "vote": _clamp_vote(10.0 - homeless / HOMELESS_DAYS_PER_POINT)}
	# Morti premature ogni 10 abitanti, con la media delle due foto della popolazione.
	var deaths := int(closed.get("premature_deaths", 0))
	var population_average := (float(population[0]) + float(population[1])) / 2.0 if population.size() == 2 \
		else (float(population[0]) if population.size() == 1 else average_inhabitants)
	var per_ten := float(deaths) * PREMATURE_PER_INHABITANTS / population_average if population_average > 0.0 else float(deaths)
	params["premature_deaths"] = {"data": deaths, "vote": _clamp_vote(10.0 - PREMATURE_PER_DEATH * per_ten)}
	return params


static func _personal_params(individual: HumanIndividual, year: int) -> Dictionary:
	_individual_counters(individual, year)
	var closed: Dictionary = individual.judgment_closed if int(individual.judgment_closed.get("year", -1)) == year - 1 else {}
	var hunger := int(closed.get("hunger_days", 0))
	var homeless := int(closed.get("homeless_days", 0))
	var close := int(closed.get("family_close", 0))
	var far := int(closed.get("family_far", 0))
	return {
		"my_hunger": {"data": hunger, "vote": _clamp_vote(10.0 - HUNGER_PER_DAY * float(hunger))},
		"my_homeless": {"data": homeless, "vote": _clamp_vote(10.0 - float(homeless) / HOMELESS_DAYS_PER_POINT)},
		"family_lost": {"data": {"close": close, "far": far},
			"vote": _clamp_vote(10.0 - FAMILY_CLOSE * float(close) - FAMILY_FAR * float(far))},
	}


# Parametro di variazione percentuale tra due valori (popolazione, ricchezza): 6 + variazione% / 5; senza due foto 6.
static func _change_param(values: Array) -> Dictionary:
	if values.size() < 2 or float(values[0]) <= 0.0:
		return {"data": values, "vote": NEUTRAL_VOTE}
	var percent := (float(values[1]) - float(values[0])) / float(values[0]) * 100.0
	return {"data": values, "vote": _clamp_vote(NEUTRAL_VOTE + percent / PERCENT_PER_POINT)}


# Valori delle ultime due chiavi-anno (in ordine) di un {anno -> valore}; chiavi int o stringa (salvataggi JSON).
static func _last_two(by_year: Dictionary) -> Array:
	var years: Array[int] = []
	for key in by_year:
		years.append(int(key))
	years.sort()
	var result := []
	for index in range(maxi(years.size() - 2, 0), years.size()):
		result.append(_get_year(by_year, years[index]))
	return result


static func _get_year(by_year: Dictionary, year: int) -> Variant:
	if by_year.has(year):
		return by_year[year]
	return by_year.get(str(year), 0)


static func _clamp_vote(value: float) -> float:
	return clampf(value, 1.0, 10.0)


static func _ratio(value: float, maximum: float) -> float:
	return clampf(value / maximum, 0.0, 1.0) if maximum > 0.0 else 0.0


# Giorni di mandato del capo in carica (GameData.chief_terms, mandato aperto); -1 se non si sa.
static func _term_days(village: Village, game_data: GameData) -> int:
	for term in ChronicleService.list_chief_terms(game_data, village.id):
		var data := term as Dictionary
		if int(data.get("end_year", -1)) < 0 and int(data.get("chief_id", -1)) == village.chief_individual_id:
			var start := int(data.get("start_year", 0)) * GameData.DAYS_PER_YEAR + int(data.get("start_day", 0))
			return game_data.get_absolute_day() - start
	return -1


static func _params_text(params: Dictionary) -> String:
	var parts: Array[String] = []
	for key in COMMON_PARAMS:
		parts.append("%s %.1f" % [key, float((params[key] as Dictionary)["vote"])])
	return ", ".join(parts)


static func _find(individuals: Array, individual_id: int) -> HumanIndividual:
	for raw in individuals:
		var individual := raw as HumanIndividual
		if individual != null and individual.id == individual_id:
			return individual
	return null


# --- Resoconto (passo 5) ----------------------------------------------------------------------------------------------
# Ogni voce di GameData.chief_judgments ha "shown" (finestra già vista); GameScene apre la prima non vista.

static func find_unshown(game_data: GameData) -> Dictionary:
	if game_data == null:
		return {}
	for entry in game_data.chief_judgments:
		if not bool((entry as Dictionary).get("shown", false)):
			return entry
	return {}


# "Buono, 7,2": parola della fascia e voto con un decimale.
static func vote_text(vote: float) -> String:
	return "%s, %s" % [GameContext.tr_text("chief_judgment_band_" + get_vote_band(vote)), number_text(vote, 1)]


# Numero con la virgola in italiano.
static func number_text(value: float, decimals: int) -> String:
	var text := ("%." + str(decimals) + "f") % value
	return text.replace(".", ",") if TranslationServer.get_locale().begins_with("it") else text


static func _signed_percent(before: float, after: float) -> String:
	if before <= 0.0:
		return ""
	var percent := (after - before) / before * 100.0
	return " (%s%s%%)" % ["+" if percent >= 0.0 else "", number_text(percent, 1)]


# Dato di un parametro, già tradotto (`key` da COMMON_PARAMS o PERSONAL_PARAMS).
static func describe_param(key: String, param: Dictionary) -> String:
	var data: Variant = param.get("data", null)
	match key:
		"population", "wealth":
			var values := data as Array if data is Array else []
			if values.size() < 2:
				return GameContext.tr_text("chief_judgment_no_data")
			var decimals := 0 if key == "population" else 1
			return "%s → %s%s" % [number_text(float(values[0]), decimals), number_text(float(values[1]), decimals),
				_signed_percent(float(values[0]), float(values[1]))]
		"cohesion":
			var values := data as Array if data is Array else []
			if values.size() < 2:
				return GameContext.tr_text("chief_judgment_no_data")
			var change := float(values[1]) - float(values[0])
			return "%s → %s (%s%s)" % [number_text(float(values[0]), 1), number_text(float(values[1]), 1),
				"+" if change >= 0.0 else "", number_text(change, 1)]
		"raids":
			var counts := data as Dictionary if data is Dictionary else {}
			var parts: Array[String] = []
			for count_key in ["repelled", "paid", "success", "enemies", "kidnapped", "our_dead"]:
				var count := int(counts.get(count_key, 0))
				if count > 0:
					var part := GameContext.tr_text("chief_judgment_raids_" + count_key).format({"n": count})
					# Tributi contrattati (passo C3): "tributi 1 (60%)".
					var percents: Array = counts.get("paid_percents", []) if count_key == "paid" else []
					if percents.any(func(p: Variant) -> bool: return int(p) < 100):
						part += " (%s)" % ", ".join(PackedStringArray(percents.map(func(p: Variant) -> String: return "%d%%" % int(p))))
					parts.append(part)
			return ", ".join(parts) if not parts.is_empty() else GameContext.tr_text("chief_judgment_raids_none")
		"hunger", "homeless":
			return GameContext.tr_text("chief_judgment_days_each").format({"n": number_text(float(data), 1)})
		"premature_deaths":
			return GameContext.tr_text("chief_judgment_deaths").format({"n": int(data)})
		"my_hunger", "my_homeless":
			return GameContext.tr_text("chief_judgment_days").format({"n": int(data)})
		"family_lost":
			var lost := data as Dictionary if data is Dictionary else {}
			var close := int(lost.get("close", 0))
			var far := int(lost.get("far", 0))
			if close + far == 0:
				return GameContext.tr_text("chief_judgment_family_none")
			return GameContext.tr_text("chief_judgment_family").format({"close": close, "far": far})
	return ""
