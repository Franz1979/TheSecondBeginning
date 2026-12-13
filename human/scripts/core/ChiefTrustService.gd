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
	_log_talk_counts(game_data)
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


# --- Eventi puntuali (2026-12-12, richiesta utente — passo 1 del giudizio, variante A) ---------------------------------
# Fatti duri che toccano subito la fiducia nel capo (punti su max_loyalty 5000; a fine anno pesano anche nel giudizio).
# Solo chi ha la fiducia attiva (VillageService.is_loyalty_active: villaggio con capo, da ragazzo in su); il capo no.
const EVENT_RAID_REPELLED := 100.0
const EVENT_TRIBUTE_PAID := -50.0
const EVENT_RAID_SUCCESS := -150.0
# Lutto: solo a chi perde il familiare (cause di "Familiari persi": premature, rapito, ucciso in combattimento).
const EVENT_LOSS_CLOSE := -200.0  # partner o figlio
const EVENT_LOSS_FAR := -100.0  # genitore, fratello o sorella
# Disgrazie del villaggio, a tutti.
const EVENT_DEATH_HUNGER_THIRST := -100.0
const EVENT_DEATH_WOLF := -50.0
const EVENT_BUILDING_BURNED := -50.0
const FAMILY_LOSS_CAUSES := [
	DeathTypes.DeathCause.STARVATION, DeathTypes.DeathCause.DEHYDRATION, DeathTypes.DeathCause.ILLNESS,
	DeathTypes.DeathCause.WOUNDS, DeathTypes.DeathCause.KILLED_BY_WOLF, DeathTypes.DeathCause.KIDNAPPED,
	DeathTypes.DeathCause.KILLED_IN_COMBAT,
]


# Aggiunge `amount` alla fiducia di chi ce l'ha attiva in `village` (il capo escluso). Ritorna quanti ne ha toccati.
static func add_to_village(village: Village, individuals: Array, amount: float, reason: String) -> int:
	if village == null or not village.has_chief():
		return 0
	var touched := 0
	for member in individuals:
		var individual := member as HumanIndividual
		if individual == null or individual.village_ref != village or individual.id == village.chief_individual_id:
			continue
		if not VillageService.is_loyalty_active(individual):
			continue
		individual.current_loyalty = clampf(individual.current_loyalty + amount, 0.0, individual.max_loyalty)
		touched += 1
	if touched > 0:
		ChiefElectionService.log_event("fiducia %+.0f a %d abitanti di %s: %s." % [amount, touched, village.get_display_name(), reason])
	return touched


static func _add_to(individual: HumanIndividual, amount: float, reason: String) -> void:
	if individual == null or individual.village_ref == null or individual.id == individual.village_ref.chief_individual_id:
		return
	if not VillageService.is_loyalty_active(individual):
		return
	individual.current_loyalty = clampf(individual.current_loyalty + amount, 0.0, individual.max_loyalty)
	ChiefElectionService.log_event("fiducia %+.0f a #%d %s: %s." % [amount, individual.id, individual.name, reason])


# Esito di una banda (BandHistoryService.record_outcome, solo la prima volta): respinta +, tributo pagato −, razzia
# riuscita −. RAID_EMPTY (razzia senza bottino) conta come riuscita: il villaggio è stato invaso. Il villaggio è quello
# di chi abita nella macrocella della banda.
# Chiamata a ogni esito registrato (2026-12-13, raduno passo 3: la banda attaccata mentre se ne va può cambiare esito):
# si applica solo la differenza rispetto a quanto quella banda ha già dato (band_combat[TRUST_APPLIED_KEY]).
const TRUST_APPLIED_KEY := "trust_applied"


static func on_band_outcome(party: VisitorParty, individuals: Array) -> void:
	var village := village_of_band(party, individuals)
	var amount := 0.0
	var reason := ""
	match party.band_outcome:
		VisitorTypes.BandOutcome.REPELLED_BY_WALLS, VisitorTypes.BandOutcome.REPELLED_BY_FIGHT, VisitorTypes.BandOutcome.REPELLED_BY_SHOW:
			amount = EVENT_RAID_REPELLED
			reason = "razzia respinta"
		VisitorTypes.BandOutcome.PAID:
			# Contrattiamo (2026-12-12, passo C3): malus proporzionale a quanto si è pagato rispetto alla richiesta.
			var paid := BandBargainService.paid_ratio(party)
			amount = EVENT_TRIBUTE_PAID * paid
			reason = "tributo pagato alla banda (%.0f%%)" % (paid * 100.0)
		VisitorTypes.BandOutcome.RAID_SUCCESS, VisitorTypes.BandOutcome.RAID_EMPTY:
			# Attacco del capo (2026-12-13): scala con la parte del bottino che si portano via (1 se nessuno l'ha mollato).
			var kept := BandRaidService.loot_kept_share(party)
			amount = EVENT_RAID_SUCCESS * kept
			reason = "razzia subita (bottino portato via %.0f%%)" % (kept * 100.0)
		_:
			return
	var applied := float(party.band_combat.get(TRUST_APPLIED_KEY, 0.0))
	if is_equal_approx(amount, applied):
		return
	party.band_combat[TRUST_APPLIED_KEY] = amount
	add_to_village(village, individuals, amount - applied, reason if applied == 0.0 else reason + ", esito cambiato")


# Morte o rapimento (GameTimeService._kill_individual, chi muore ancora nella lista): disgrazie del villaggio a tutti,
# lutto ai familiari vivi.
# Villaggio di chi abita nella macrocella della banda (null se nessuno).
static func village_of_band(party: VisitorParty, individuals: Array) -> Village:
	for member in individuals:
		var individual := member as HumanIndividual
		if individual != null and individual.village_ref != null and individual.home_macro_coords == party.macro_coords:
			return individual.village_ref
	return null


static func on_death(dead: HumanIndividual, cause: DeathTypes.DeathCause, individuals: Array) -> void:
	var village := dead.village_ref
	# Giudizio del capo (2026-12-12): morti premature, rapiti e caduti dell'anno.
	ChiefJudgmentService.on_death(dead, cause, GameSettings.active_game_data)
	match cause:
		DeathTypes.DeathCause.STARVATION, DeathTypes.DeathCause.DEHYDRATION:
			add_to_village(village, individuals, EVENT_DEATH_HUNGER_THIRST, "%s morto di fame o di sete" % dead.name)
		DeathTypes.DeathCause.KILLED_BY_WOLF:
			add_to_village(village, individuals, EVENT_DEATH_WOLF, "%s sbranato dai lupi" % dead.name)
	if not FAMILY_LOSS_CAUSES.has(cause):
		return
	for member in individuals:
		var relative := member as HumanIndividual
		if relative == null or relative == dead:
			continue
		var close := relative.id == dead.partner_id or relative.partner_id == dead.id \
			or relative.mother_id == dead.id or relative.father_id == dead.id
		var far := relative.id == dead.mother_id or relative.id == dead.father_id \
			or (dead.mother_id != -1 and relative.mother_id == dead.mother_id) \
			or (dead.father_id != -1 and relative.father_id == dead.father_id)
		if close:
			_add_to(relative, EVENT_LOSS_CLOSE, "ha perso %s" % dead.name)
		elif far:
			_add_to(relative, EVENT_LOSS_FAR, "ha perso %s" % dead.name)
		if close or far:
			ChiefJudgmentService.on_family_lost(relative, close, GameSettings.active_game_data)


# Edificio bruciato del tutto (BuildingLifecycleService.collapse con macerie del fuoco).
static func on_building_burned(village_id: int, building_name: String, individuals: Array) -> void:
	var folk := GameSettings.active_human_folk
	var village: Village = folk.find_village(village_id) if folk != null and village_id >= 0 else null
	add_to_village(village, individuals, EVENT_BUILDING_BURNED, "%s bruciato" % building_name)


# --- Brontolio (2026-12-12, richiesta utente — effetti della fiducia) --------------------------------------------------
# Variante del Parla: chi ha la fiducia nel capo sotto GRUMBLE_THRESHOLD brontola quando chiacchiera. Chi lo ascolta perde
# GRUMBLE_LISTENER_LOSS se ne aveva di più; due brontoloni si danno ragione e perdono GRUMBLE_PAIR_LOSS a testa; chi
# ascolta e si fida almeno DEFENDER_THRESHOLD difende il capo: il brontolone guadagna DEFENDER_GAIN. Con il capo nessuno
# brontola. Valori da tarare: TalkAction li applica una volta per Parla (on_talk_finished). Fumetto 😤 in GameScene.
const GRUMBLE_THRESHOLD := 0.25
const DEFENDER_THRESHOLD := 0.75
const GRUMBLE_LISTENER_LOSS := 20.0
const GRUMBLE_PAIR_LOSS := 10.0
const DEFENDER_GAIN := 10.0
# Conteggio per la taratura (non salvato): Parla e brontolii dell'anno, scritti nel log al cambio d'anno.
static var _talks_this_year: int = 0
static var _grumbles_this_year: int = 0


static func is_grumbler(individual: HumanIndividual) -> bool:
	if individual == null or individual.village_ref == null or not individual.village_ref.has_chief():
		return false
	if individual.id == individual.village_ref.chief_individual_id or not VillageService.is_loyalty_active(individual):
		return false
	return _trust_ratio(individual) < GRUMBLE_THRESHOLD


static func on_talk_finished(first: HumanIndividual, second: HumanIndividual) -> void:
	_talks_this_year += 1
	if first == null or second == null or first.village_ref == null or first.village_ref != second.village_ref:
		return
	var village := first.village_ref
	if not village.has_chief() or first.id == village.chief_individual_id or second.id == village.chief_individual_id:
		return
	if not VillageService.is_loyalty_active(first) or not VillageService.is_loyalty_active(second):
		return
	var first_grumbles := is_grumbler(first)
	var second_grumbles := is_grumbler(second)
	if not first_grumbles and not second_grumbles:
		return
	_grumbles_this_year += 1
	if first_grumbles and second_grumbles:
		_add_to(first, -GRUMBLE_PAIR_LOSS, "brontola con %s" % second.name)
		_add_to(second, -GRUMBLE_PAIR_LOSS, "brontola con %s" % first.name)
		return
	var grumbler := first if first_grumbles else second
	var listener := second if first_grumbles else first
	if _trust_ratio(listener) >= DEFENDER_THRESHOLD:
		_add_to(grumbler, DEFENDER_GAIN, "%s difende il capo" % listener.name)
	elif listener.current_loyalty > grumbler.current_loyalty:
		_add_to(listener, -GRUMBLE_LISTENER_LOSS, "ascolta %s che brontola" % grumbler.name)


# Al cambio d'anno (on_day_advanced, giorno 0): quanti Parla e brontolii, per tarare i valori.
static func _log_talk_counts(game_data: GameData) -> void:
	if game_data.current_day != 0 or _talks_this_year == 0:
		return
	ChiefElectionService.log_event("anno %d: %d Parla finiti, %d con brontolio." % [game_data.year - 1, _talks_this_year, _grumbles_this_year])
	_talks_this_year = 0
	_grumbles_this_year = 0
