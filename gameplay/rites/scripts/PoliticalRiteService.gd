class_name PoliticalRiteService
extends RefCounted

# Calcoli delle riunioni politiche al Cerchio del consiglio (2026-10-26, richiesta utente — consiglio degli anziani). Il
# raduno (convocazione, attesa, durata, felicità e socialità, coesione) è quello dei riti sociali (SocialRiteService); qui
# solo ciò che è proprio delle riunioni: dove si possono tenere, ogni quanto, e gli effetti a fine riunione. Senza stato.

# Fattore della leadership di chi guida (skill_action_effects.tres, 2026-10-26: bonus 0.25): moltiplica l'Autorità e il
# valore politico prodotti e la lealtà data, non la leadership, la socialità né la coesione guadagnate.
const SKILL_EFFECT_KEY := "council"
# Icone di esito mostrate dalla scena a fine riunione (IconRegistry, 2026-10-26).
const SUCCESS_ICON_KEY := "council_success"
const QUARREL_ICON_KEY := "council_quarrel"


# Motivo (già tradotto) per cui `rules` non si può ordinare a `building` adesso; "" = si può.
static func get_start_rejection(building: Building, rules: PoliticalRiteRules, game_data: GameData) -> String:
	var folk: Folk = GameSettings.active_human_folk
	var center_village: Village = VillageService.find_village_by_center(folk, building.id) if folk != null else null
	if rules.requires_village_center and center_village == null:
		return TranslationServer.translate("political_rite_reject_not_center")
	if rules.requires_village_chief and (center_village == null or not center_village.has_chief()):
		return TranslationServer.translate("political_rite_reject_no_chief")
	var days_left := get_days_until_allowed(building, rules, game_data)
	if days_left > 0:
		return TranslationServer.translate("political_rite_reject_too_soon").format({"days": days_left})
	return ""


# Giorni che mancano perché il rito si possa ordinare di nuovo a `building` (0 = subito).
static func get_days_until_allowed(building: Building, rules: PoliticalRiteRules, game_data: GameData) -> int:
	if building == null or game_data == null or not building.last_rite_end_day.has(rules.id):
		return 0
	var elapsed := game_data.get_absolute_day() - int(building.last_rite_end_day[rules.id])
	return maxi(rules.min_days_between - elapsed, 0)


# Felicità sotto questa frazione del massimo = scontento, per la lite (2026-10-26).
const UNHAPPY_FRACTION := 0.5


# Probabilità di lite della riunione (PoliticalRiteRules, gruppo Quarrel): 0 se la base è 0. `present` = tutti i presenti,
# chi guida compreso.
static func get_quarrel_chance(
	rules: PoliticalRiteRules, leader: HumanIndividual, present: Array[HumanIndividual], village: Village
) -> float:
	if rules.quarrel_base_chance <= 0.0:
		return 0.0
	var chance := rules.quarrel_base_chance + rules.quarrel_unhappy_weight * get_unhappy_share(present)
	if village != null and village.cohesion < rules.quarrel_low_cohesion_threshold:
		chance += rules.quarrel_low_cohesion_chance
	chance += get_trust_factor(rules, present, village)
	if leader != null:
		chance -= get_leadership_factor(rules, leader.skill_leadership)
		if village != null and leader.id == village.chief_individual_id:
			chance -= rules.quarrel_chief_leads_reduction
	return clampf(chance, 0.0, rules.quarrel_max_chance)


# Fattore fiducia della lite (2026-12-12): fiducia media dei presenti, capo escluso; nessuno con la fiducia attiva = 0.
static func get_trust_factor(rules: PoliticalRiteRules, present: Array[HumanIndividual], village: Village) -> float:
	var total := 0.0
	var count := 0
	for member in present:
		if village != null and member.id == village.chief_individual_id:
			continue
		if not VillageService.is_loyalty_active(member) or member.max_loyalty <= 0.0:
			continue
		total += clampf(member.current_loyalty / member.max_loyalty, 0.0, 1.0)
		count += 1
	if count == 0:
		return 0.0
	var average := total / float(count)
	if average < rules.quarrel_trust_low and rules.quarrel_trust_low > 0.0:
		return rules.quarrel_trust_low_max * (rules.quarrel_trust_low - average) / rules.quarrel_trust_low
	if average > rules.quarrel_trust_high and rules.quarrel_trust_high < 1.0:
		return -rules.quarrel_trust_high_max * (average - rules.quarrel_trust_high) / (1.0 - rules.quarrel_trust_high)
	return 0.0


# Fattore leadership della lite (2026-12-12): −30% a 500, −40% a 1000 (valori del .tres).
static func get_leadership_factor(rules: PoliticalRiteRules, leadership: float) -> float:
	var mid := rules.quarrel_leadership_mid_skill
	if leadership <= mid:
		return rules.quarrel_leadership_mid_reduction * maxf(leadership, 0.0) / mid if mid > 0.0 else 0.0
	var extra := (minf(leadership, HumanIndividual.SKILL_MAX) - mid) / maxf(HumanIndividual.SKILL_MAX - mid, 1.0)
	return rules.quarrel_leadership_mid_reduction + (rules.quarrel_leadership_max_reduction - rules.quarrel_leadership_mid_reduction) * extra


static func get_unhappy_share(present: Array[HumanIndividual]) -> float:
	if present.is_empty():
		return 0.0
	var unhappy := 0
	for member in present:
		if _is_unhappy(member):
			unhappy += 1
	return float(unhappy) / float(present.size())


static func _is_unhappy(member: HumanIndividual) -> bool:
	return member.current_happiness < member.max_happiness * UNHAPPY_FRACTION


# Riunione saltata (attesa scaduta, SocialRiteService.advance): coesione persa dal villaggio, lealtà persa da tutti i suoi
# abitanti con la lealtà attiva. `village` = villaggio dell'edificio.
static func apply_skip(building: Building, rules: PoliticalRiteRules, village: Village, individuals: Array) -> void:
	if village == null:
		return
	VillageCohesionService.add(village, -rules.skip_cohesion_loss, "riunione '%s' saltata" % rules.id)
	var losers := 0
	if rules.skip_loyalty_loss > 0.0:
		for member in individuals:
			var individual := member as HumanIndividual
			if individual == null or individual.village_ref != village or not VillageService.is_loyalty_active(individual):
				continue
			individual.current_loyalty = clampf(individual.current_loyalty - rules.skip_loyalty_loss, 0.0, individual.max_loyalty)
			losers += 1
	SocialRiteService.log_event("'%s' all'edificio #%d saltato: coesione -%.2f, lealtà -%.0f a %d abitanti." % [
		rules.id, building.id, rules.skip_cohesion_loss, rules.skip_loyalty_loss, losers,
	])
	if rules.id == ChiefCalendarService.ASSEMBLY_ID:
		ChiefCalendarService.on_assembly_ended(village, ChiefCalendarService.OUTCOME_SKIPPED)
	# Gran consiglio convocato (2026-12-13): la proposta cade, i 90 giorni ripartono.
	if rules.id == CouncilMotiveService.CONVOKED_ID:
		CouncilMotiveService.on_convoked_ended(village, ChiefCalendarService.OUTCOME_SKIPPED, building)


# Effetti propri della riunione a fine durata (felicità, socialità e coesione li dà SocialRiteService._finish): tiro della
# lite, poi leadership ai presenti, lealtà, Autorità all'edificio, valore politico al villaggio, oppure — se litigano — solo
# la lealtà persa dagli scontenti. Sempre il giorno di fine per l'attesa del prossimo ordine e l'esito per la scena
# (BuildingRuntimeState.political_rite_outcomes). Torna true se è finita in lite.
static func apply_meeting(
	building: Building, rules: PoliticalRiteRules, leader: HumanIndividual, participants: Array[HumanIndividual],
	game_data: GameData
) -> bool:
	building.last_rite_end_day[rules.id] = game_data.get_absolute_day()
	var present: Array[HumanIndividual] = participants.duplicate()
	if leader != null:
		present.append(leader)
	var folk: Folk = GameSettings.active_human_folk
	var village: Village = folk.find_village(building.village_id) if folk != null else null
	var quarrel_chance := get_quarrel_chance(rules, leader, present, village)
	var quarrel := quarrel_chance > 0.0 and randf() < quarrel_chance
	game_data.building_runtime.political_rite_outcomes[building.id] = {"rite_id": rules.id, "quarrel": quarrel}
	if quarrel:
		var losers := 0
		for member in present:
			if _is_unhappy(member) and VillageService.is_loyalty_active(member):
				member.current_loyalty = clampf(member.current_loyalty - rules.quarrel_loyalty_loss_unhappy, 0.0, member.max_loyalty)
				losers += 1
		SocialRiteService.log_event("'%s' all'edificio #%d finisce in LITE (probabilità %.0f%%): %d scontenti su %d perdono %.0f di lealtà." % [
			rules.id, building.id, quarrel_chance * 100.0, losers, present.size(), rules.quarrel_loyalty_loss_unhappy,
		])
		# Gran consiglio convocato (2026-12-13): proposta bocciata, fiducia persa da tutti (capo escluso).
		if rules.quarrel_loyalty_loss_all > 0.0 and village != null:
			var all_losers := 0
			for raw in GameSettings.active_human_individuals:
				var member := raw as HumanIndividual
				if member == null or member.village_ref != village or member.id == village.chief_individual_id \
						or not VillageService.is_loyalty_active(member):
					continue
				member.current_loyalty = clampf(member.current_loyalty - rules.quarrel_loyalty_loss_all, 0.0, member.max_loyalty)
				all_losers += 1
			SocialRiteService.log_event("  fiducia -%.0f a tutti (%d abitanti)." % [rules.quarrel_loyalty_loss_all, all_losers])
		if rules.id == ChiefCalendarService.ASSEMBLY_ID:
			ChiefCalendarService.on_assembly_ended(village, ChiefCalendarService.OUTCOME_QUARREL)
		if rules.id == CouncilMotiveService.CONVOKED_ID:
			CouncilMotiveService.on_convoked_ended(village, ChiefCalendarService.OUTCOME_QUARREL, building)
		return true
	if leader != null:
		leader.skill_leadership = minf(leader.skill_leadership + rules.leadership_gain_organizer, HumanIndividual.SKILL_MAX)
	for participant in participants:
		participant.skill_leadership = minf(participant.skill_leadership + rules.leadership_gain_participant, HumanIndividual.SKILL_MAX)
	var leader_factor := SkillEffectService.get_factor(SKILL_EFFECT_KEY, leader) if leader != null else 1.0
	# Fiducia fissa (2026-12-12, Gran consiglio annuale): ai presenti e, se previsto, a chi non c'era; il capo escluso.
	if rules.loyalty_gain > 0.0 or rules.loyalty_gain_absent > 0.0:
		var chief_id := village.chief_individual_id if village != null else -1
		for raw in GameSettings.active_human_individuals:
			var member := raw as HumanIndividual
			if member == null or member.id == chief_id or not VillageService.is_loyalty_active(member):
				continue
			var gain := rules.loyalty_gain if present.has(member) else rules.loyalty_gain_absent
			if gain <= 0.0 or (not present.has(member) and member.village_ref != village):
				continue
			member.current_loyalty = clampf(member.current_loyalty + gain, 0.0, member.max_loyalty)
	var points := (rules.influence_points_base + rules.influence_points_per_participant * float(participants.size())) * leader_factor
	var authority_before := InfluenceService.get_points(building, InfluenceService.InfluenceType.POLITICAL)
	InfluenceService.add_points(building, InfluenceService.InfluenceType.POLITICAL, points, game_data)
	var authority_after := InfluenceService.get_points(building, InfluenceService.InfluenceType.POLITICAL)
	if village != null and village.center_building_id != -1:
		var village_gain := (rules.village_political_gain + rules.village_political_gain_per_participant * float(participants.size())) * leader_factor
		if village_gain > 0.0:
			village.add_influence_value(InfluenceService.InfluenceType.POLITICAL, village_gain)
			SocialRiteService.log_event("  valore politico di %s: +%.2f (totale %.2f)." % [
				village.get_display_name(), village_gain, village.get_influence_value(InfluenceService.InfluenceType.POLITICAL)
			])
	SocialRiteService.log_event("'%s' all'edificio #%d guidato da %s (x%.2f, lite %.0f%%): %d partecipanti; autorità %.1f -> %.1f (+%.1f)." % [
		rules.id, building.id, "#%d %s" % [leader.id, leader.name] if leader != null else "nessuno", leader_factor,
		quarrel_chance * 100.0, participants.size(), authority_before, authority_after, points,
	])
	if rules.id == ChiefCalendarService.ASSEMBLY_ID:
		ChiefCalendarService.on_assembly_ended(village, ChiefCalendarService.OUTCOME_SUCCESS)
	# Gran consiglio convocato (2026-12-13): proposta approvata, Leadership al capo.
	if rules.leadership_gain_chief > 0.0 and village != null:
		var chief := ChiefCalendarService._find(GameSettings.active_human_individuals, village.chief_individual_id)
		if chief != null:
			chief.skill_leadership = minf(chief.skill_leadership + rules.leadership_gain_chief, HumanIndividual.SKILL_MAX)
	if rules.id == CouncilMotiveService.CONVOKED_ID:
		CouncilMotiveService.on_convoked_ended(village, ChiefCalendarService.OUTCOME_SUCCESS, building)
	return false


# Assenza per sfiducia (2026-12-13, Gran consiglio convocato): `member` non risponde alla convocazione? Sotto la soglia di
# fiducia nel capo la probabilità sale in modo lineare fino a distrust_absence_max a fiducia zero. Il capo viene sempre.
static func skips_for_distrust(rules: PoliticalRiteRules, member: HumanIndividual) -> bool:
	if rules.distrust_absence_max <= 0.0 or rules.distrust_absence_threshold <= 0.0 or member.max_loyalty <= 0.0:
		return false
	var village := member.village_ref
	if village == null or member.id == village.chief_individual_id or not VillageService.is_loyalty_active(member):
		return false
	var ratio := clampf(member.current_loyalty / member.max_loyalty, 0.0, 1.0)
	if ratio >= rules.distrust_absence_threshold:
		return false
	var chance := rules.distrust_absence_max * (rules.distrust_absence_threshold - ratio) / rules.distrust_absence_threshold
	return randf() < chance
