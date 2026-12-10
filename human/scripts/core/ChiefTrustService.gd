class_name ChiefTrustService
extends RefCounted

# Fiducia nel capo all'elezione (2026-12-09, richiesta utente — idea Capo villaggio, passi 3b/3c). Senza stato. Per ogni
# abitante una sua fiducia iniziale, in frazione della sua fiducia massima (HumanIndividual.max_loyalty):
#   base         BASE_STRANGER (20%) per un capo estraneo al capo precedente, quindi anche per il primo capo
#                per un parente del capo precedente (get_previous_chief_relatives, passo 3d) invece HEIR_FACTOR (40%) ×
#                la fiducia che quell'abitante aveva nel capo precedente (ferma dal giorno della sua morte): pareggio
#                con l'estraneo al 50%, amato = vantaggio, odiato = svantaggio;
#   famiglia     + FAMILY_BONUS (10%) a chi è della famiglia dell'eletto (get_family);
#   variabile    + VARIABLE_MAX (50%) × C / (C + P): C = somma delle skill dei candidati (ChiefElectionRiteRules.
#                candidate_skills) del capo, P = la stessa somma dell'abitante. Pari = metà (25%), un abitante senza skill
#                tutta (50%), uno molto più bravo del capo vicino a 0.
# La finestra dell'elezione mostra la media prevista per ogni candidato (get_average_initial_trust).

const BASE_STRANGER := 0.2
const FAMILY_BONUS := 0.1
const VARIABLE_MAX := 0.5
const HEIR_FACTOR := 0.4


# Famiglia dell'eletto (2026-12-09, richiesta utente: "solo lui e famiglia sua"): l'eletto, il partner (reciproco e vivo)
# e i figli vivi dell'uno o dell'altro non ancora in coppia. Genitori e fratelli no. Ordine: eletto, partner, figli dal più
# giovane (escono per primi i figli adulti più vecchi, come nelle Hut).
static func get_family(elected: HumanIndividual, individuals: Array) -> Array[HumanIndividual]:
	var family: Array[HumanIndividual] = [elected]
	var by_id: Dictionary = {}
	for member in individuals:
		var individual := member as HumanIndividual
		if individual != null:
			by_id[individual.id] = individual
	var partner: HumanIndividual = by_id.get(elected.partner_id)
	if partner != null and partner.partner_id == elected.id:
		family.append(partner)
	else:
		partner = null
	var children: Array[HumanIndividual] = []
	for individual in by_id.values():
		if individual == elected or individual == partner:
			continue
		var is_child: bool = individual.mother_id == elected.id or individual.father_id == elected.id \
			or (partner != null and (individual.mother_id == partner.id or individual.father_id == partner.id))
		if not is_child:
			continue
		var child_partner: HumanIndividual = by_id.get(individual.partner_id)
		if child_partner != null and child_partner.partner_id == individual.id:
			continue
		children.append(individual)
	children.sort_custom(func(a: HumanIndividual, b: HumanIndividual) -> bool:
		return a.get_birth_absolute_day() > b.get_birth_absolute_day()
	)
	family.append_array(children)
	return family


# Somma delle skill dei candidati di `individual`.
static func get_skill_sum(individual: HumanIndividual, rules: ChiefElectionRiteRules) -> float:
	return ChiefElectionService.get_candidate_score(individual, rules)


# Fiducia iniziale di `inhabitant` in `chief`, frazione 0–1 della sua fiducia massima. `family_ids`: id della famiglia
# dell'eletto (get_family), per il bonus.
# `heir`: l'eletto è parente del capo precedente (base ereditaria).
static func get_initial_trust_ratio(
	chief: HumanIndividual, inhabitant: HumanIndividual, rules: ChiefElectionRiteRules, family_ids: Dictionary,
	heir: bool = false
) -> float:
	var chief_sum := get_skill_sum(chief, rules)
	var inhabitant_sum := get_skill_sum(inhabitant, rules)
	var total := chief_sum + inhabitant_sum
	var share := chief_sum / total if total > 0.0 else 0.5
	var base := BASE_STRANGER
	if heir:
		var previous_trust := inhabitant.current_loyalty / inhabitant.max_loyalty if inhabitant.max_loyalty > 0.0 else 0.0
		base = HEIR_FACTOR * clampf(previous_trust, 0.0, 1.0)
	var ratio := base + VARIABLE_MAX * share
	if family_ids.has(inhabitant.id):
		ratio += FAMILY_BONUS
	return clampf(ratio, 0.0, 1.0)


# Abitanti che ricevono la fiducia: quelli del villaggio da ragazzo in su (is_trust_age), l'eletto escluso.
static func get_trusting_inhabitants(chief: HumanIndividual, village: Village, individuals: Array) -> Array[HumanIndividual]:
	var result: Array[HumanIndividual] = []
	var game_data := GameSettings.active_game_data
	for member in individuals:
		var individual := member as HumanIndividual
		if individual != null and individual != chief and individual.village_ref == village and is_trust_age(individual, game_data):
			result.append(individual)
	return result


# Età della fiducia (2026-12-09, richiesta utente): da ragazzo in su; bambini e neonati non l'hanno mai.
static func is_trust_age(individual: HumanIndividual, game_data: GameData) -> bool:
	if game_data == null:
		return true
	return _age_band_on(individual, game_data, game_data.get_absolute_day()) >= HumanTypes.AgeBand.TEENAGER


static func _age_band_on(individual: HumanIndividual, game_data: GameData, absolute_day: int) -> int:
	return HumanCalculator.get_age_band(
		game_data.era_effective_age_band_durations_male, game_data.era_effective_age_band_durations_female,
		individual.sex, individual.get_age(absolute_day)
	)


# Una volta al giorno (GameTimeService._on_day_advanced, 2026-12-09, richiesta utente): chi oggi è diventato ragazzo in
# un villaggio con un capo riceve la fiducia dei genitori — la media delle loro fiducie in frazione del massimo (solo
# quelli vivi e con la fiducia accesa; il capo stesso è al massimo); orfano: la media degli abitanti con la fiducia accesa.
static func on_day_advanced(individuals: Array[HumanIndividual], game_data: GameData) -> void:
	if game_data == null:
		return
	var today := game_data.get_absolute_day()
	for individual in individuals:
		if individual.village_ref == null or not individual.village_ref.has_chief():
			continue
		if _age_band_on(individual, game_data, today) != HumanTypes.AgeBand.TEENAGER 				or _age_band_on(individual, game_data, today - 1) != HumanTypes.AgeBand.CHILD:
			continue
		var ratios: Array[float] = []
		for parent in individuals:
			if (parent.id == individual.mother_id or parent.id == individual.father_id) and VillageService.is_loyalty_active(parent):
				ratios.append(_trust_ratio(parent))
		var source := "genitori"
		if ratios.is_empty():
			source = "media del villaggio"
			for other in individuals:
				if other != individual and other.village_ref == individual.village_ref and VillageService.is_loyalty_active(other):
					ratios.append(_trust_ratio(other))
		var ratio := 0.0
		for value in ratios:
			ratio += value
		ratio = ratio / float(ratios.size()) if not ratios.is_empty() else BASE_STRANGER
		individual.current_loyalty = ratio * individual.max_loyalty
		ChiefElectionService.log_event("#%d %s diventa ragazzo: fiducia nel capo %.0f%% (%s)." % [
			individual.id, individual.name, ratio * 100.0, source
		])


static func _trust_ratio(individual: HumanIndividual) -> float:
	return clampf(individual.current_loyalty / individual.max_loyalty, 0.0, 1.0) if individual.max_loyalty > 0.0 else 0.0


# Media prevista della fiducia iniziale del villaggio in `chief` (frazione 0–1), per la finestra dell'elezione.
static func get_average_initial_trust(
	chief: HumanIndividual, village: Village, individuals: Array, rules: ChiefElectionRiteRules
) -> float:
	var family_ids := _ids_of(get_family(chief, individuals))
	var heir := get_previous_chief_relatives(village, individuals, GameSettings.active_game_data).has(chief.id)
	var inhabitants := get_trusting_inhabitants(chief, village, individuals)
	if inhabitants.is_empty():
		return 0.0
	var total := 0.0
	for inhabitant in inhabitants:
		total += get_initial_trust_ratio(chief, inhabitant, rules, family_ids, heir)
	return total / float(inhabitants.size())


# Registro della morte di `individual_id` (GameData.death_events), {} se non c'è.
static func find_death_record(individual_id: int, game_data: GameData) -> Dictionary:
	if game_data == null or individual_id < 0:
		return {}
	for index in range(game_data.death_events.size() - 1, -1, -1):
		var record: Dictionary = game_data.death_events[index]
		if int(record.get("individual_id", -1)) == individual_id:
			return record
	return {}


# Parenti vivi del capo precedente di `village` (2026-12-09, richiesta utente: partner, figli, genitori, fratelli e
# sorelle), id -> true; vuoto se non c'è un capo precedente. Genitori e partner del morto dal registro delle morti.
static func get_previous_chief_relatives(village: Village, individuals: Array, game_data: GameData) -> Dictionary:
	var relatives: Dictionary = {}
	var previous_id: int = village.previous_chief_individual_id if village != null else -1
	if previous_id < 0:
		return relatives
	var record := find_death_record(previous_id, game_data)
	var spouse_id := int(record.get("spouse_id", -1))
	var mother_id := int(record.get("mother_id", -1))
	var father_id := int(record.get("father_id", -1))
	for member in individuals:
		var individual := member as HumanIndividual
		if individual == null or individual.id == previous_id:
			continue
		var is_partner := individual.id == spouse_id or individual.partner_id == previous_id
		var is_child := individual.mother_id == previous_id or individual.father_id == previous_id
		var is_parent := individual.id == mother_id or individual.id == father_id
		var is_sibling := (mother_id >= 0 and individual.mother_id == mother_id) or (father_id >= 0 and individual.father_id == father_id)
		if is_partner or is_child or is_parent or is_sibling:
			relatives[individual.id] = true
	return relatives


static func _ids_of(members: Array[HumanIndividual]) -> Dictionary:
	var ids: Dictionary = {}
	for member in members:
		ids[member.id] = true
	return ids
