class_name ChiefRevoltService
extends RefCounted

# Rivolta contro il capo (2026-12-12, richiesta utente — effetti della fiducia). Finché non ci sono soldati di ruolo la
# rivolta porta sempre alla cacciata del capo. Una volta al giorno, per ogni villaggio con un capo, si conta tra chi ha la
# fiducia attiva (il capo escluso) quanti sono delusi (sotto DISCONTENT_THRESHOLD):
#   - da WARNING_SHARE in su: avviso giallo "il villaggio è scontento del capo", una volta sola finché la quota non torna
#     sotto (Village.revolt_warned);
#   - oltre REVOLT_SHARE: scatta la rivolta (Village.revolt_pending).
# La scena (passo R2): il giro al secondo (tick) avvia il raduno "chief_revolt" (ChiefRevoltRiteRules) alla Capanna del
# capo, guidato dal capopopolo (il deluso con più Leadership); sono convocati i delusi e i fedeli (dal LOYAL_THRESHOLD in
# su) e il capo. Comincia quando sono arrivati tutti o dopo l'attesa massima; la rissa dura feast_days (icona e suono
# riots_1 all'inizio). Alla fine (on_finished): ferite a caso agli adulti presenti, coesione −cohesion_loss, avviso rosso
# e il capo lascia il villaggio vivo (DeathCause.EXILED, come un rapito: nessun corpo). ChiefElectionService vede il capo
# sparito e richiama l'elezione; la famiglia lascia la Capanna alla nuova elezione. Senza una Capanna in servizio il capo
# è cacciato subito, senza scena.
# Stato nel villaggio, salvato.

const DISCONTENT_THRESHOLD := 0.25
const WARNING_SHARE := 1.0 / 3.0
const REVOLT_SHARE := 0.5
const LOYAL_THRESHOLD := 0.5
const RITE_ID := "chief_revolt"
const RECORD_CALL_KEY := "revolt_call"
const RECORD_START_KEY := "revolt_start"
const RETRY_DAYS := 0.25

# Effetto verso la scena, impostato da GameScene: Callable(Village, chief_name: String), avviso giallo.
static var discontent_emitter: Callable = Callable()
# Avviso rosso della cacciata: Callable(Village, chief_name: String).
static var expelled_emitter: Callable = Callable()
# Uscita del capo dal villaggio (GameTimeService.kill_individual_now con DeathCause.EXILED): Callable(HumanIndividual).
static var exile_emitter: Callable = Callable()
static var _last_attempt: Dictionary = {}


static func on_day_advanced(individuals: Array[HumanIndividual], game_data: GameData) -> void:
	var folk := GameSettings.active_human_folk
	if folk == null or game_data == null:
		return
	for village in folk.villages:
		if not village.has_chief():
			village.revolt_warned = false
			village.revolt_pending = false
			continue
		var counts := count_discontent(village, individuals)
		var total := int(counts["total"])
		if total == 0:
			continue
		var share := float(counts["discontent"]) / float(total)
		var chief_name := _chief_name(village, individuals)
		if share >= WARNING_SHARE:
			if not village.revolt_warned:
				village.revolt_warned = true
				ChiefElectionService.log_event("%s è scontento del capo %s: %d delusi su %d." % [
					village.get_display_name(), chief_name, int(counts["discontent"]), total
				])
				if discontent_emitter.is_valid():
					discontent_emitter.call(village, chief_name)
		else:
			village.revolt_warned = false
		if share > REVOLT_SHARE:
			if not village.revolt_pending:
				village.revolt_pending = true
				ChiefElectionService.log_event("RIVOLTA a %s contro il capo %s: %d delusi su %d." % [
					village.get_display_name(), chief_name, int(counts["discontent"]), total
				])
		else:
			village.revolt_pending = false


# {"total": chi ha la fiducia attiva nel villaggio (capo escluso), "discontent": quanti sotto la soglia}.
static func count_discontent(village: Village, individuals: Array) -> Dictionary:
	var total := 0
	var discontent := 0
	for raw in individuals:
		var individual := raw as HumanIndividual
		if individual == null or individual.village_ref != village or individual.id == village.chief_individual_id:
			continue
		if not VillageService.is_loyalty_active(individual) or individual.max_loyalty <= 0.0:
			continue
		total += 1
		if individual.current_loyalty / individual.max_loyalty < DISCONTENT_THRESHOLD:
			discontent += 1
	return {"total": total, "discontent": discontent}


static func _chief_name(village: Village, individuals: Array) -> String:
	for raw in individuals:
		var individual := raw as HumanIndividual
		if individual != null and individual.id == village.chief_individual_id:
			return individual.name
	return ""



# --- Scena (passo R2) --------------------------------------------------------------------------------------------------

static func get_rules() -> ChiefRevoltRiteRules:
	return RiteService.get_rules(RITE_ID) as ChiefRevoltRiteRules


# Giro al secondo (GameSimulation.tick_second): raduni in corso, e avvio dove la rivolta è scattata.
static func tick(world: World, game_data: GameData, individuals: Array, now: float) -> void:
	var rules := get_rules()
	var folk := GameSettings.active_human_folk
	if rules == null or world == null or game_data == null or folk == null:
		return
	for village in folk.villages:
		var hut := find_chief_hut(world, village)
		if hut != null:
			var record := SocialRiteService.find_rite(game_data, hut.id)
			if not record.is_empty():
				if String(record.get("rite_id", "")) == RITE_ID:
					_advance(record, hut, rules, individuals, game_data, now)
				continue
		if not village.revolt_pending or not village.has_chief():
			continue
		var last := float(_last_attempt.get(village.id, -INF))
		if now >= last and now - last < RETRY_DAYS:
			continue
		_last_attempt[village.id] = now
		if hut == null:
			ChiefElectionService.log_event("rivolta a %s senza Capanna del capo in servizio: cacciata senza raduno." % village.get_display_name())
			_expel(village, rules, individuals, game_data)
			continue
		var leader := find_ringleader(village, rules, individuals, game_data)
		if leader == null:
			continue
		var rejection := SocialRiteService.start(leader, hut, rules, individuals, game_data, world)
		if rejection != "":
			ChiefElectionService.log_event("raduno della rivolta a %s non partito (%s), si riprova." % [village.get_display_name(), rejection])
			continue
		SocialRiteService.find_rite(game_data, hut.id)[RECORD_CALL_KEY] = now
		ChiefElectionService.log_event("il popolo di %s si raduna sotto la Capanna del capo, capopopolo #%d %s." % [
			village.get_display_name(), leader.id, leader.name
		])


static func _advance(
	record: Dictionary, hut: Building, rules: ChiefRevoltRiteRules, individuals: Array, game_data: GameData, now: float
) -> void:
	var phase := String(record.get("phase", ""))
	if phase == SocialRiteService.PHASE_FEASTING:
		if now >= float(record.get(RECORD_START_KEY, now)) + rules.feast_days:
			SocialRiteService.finish_scheduled(hut, individuals, game_data)
		return
	if phase != SocialRiteService.PHASE_WAITING:
		return
	var all_arrived := true
	for raw_id in record.get("convoked", []):
		var member := _find(individuals, int(raw_id))
		if member != null and not SocialRiteService.is_attending(member, hut.id):
			all_arrived = false
			break
	if not all_arrived and now < float(record.get(RECORD_CALL_KEY, now)) + rules.wait_days:
		return
	SocialRiteService.begin_scheduled(hut)
	record[RECORD_START_KEY] = now
	ChiefElectionService.log_event("rissa sotto la Capanna del capo #%d (%s)." % [hut.id, "tutti arrivati" if all_arrived else "attesa scaduta"])


# Fine della rissa (SocialRiteService._finish): ferite, cacciata.
static func on_finished(
	hut: Building, rules: ChiefRevoltRiteRules, present: Array[HumanIndividual], individuals: Array, game_data: GameData
) -> void:
	var folk := GameSettings.active_human_folk
	var village: Village = folk.find_village(hut.village_id) if folk != null else null
	var wounded: Array[String] = []
	for member in present:
		if not rules.counted_age_bands.has(SocialRiteService._age_band(member, game_data)):
			continue
		if randf() < rules.wound_chance and HealthConditionService.add_condition(member, rules.wound_condition_id, game_data):
			wounded.append(member.name)
	ChiefElectionService.log_event("fine della rissa: %d presenti, feriti %s." % [present.size(), str(wounded)])
	if village != null:
		_expel(village, rules, individuals, game_data)


# Cacciata: coesione, avviso rosso, il capo lascia il villaggio.
static func _expel(village: Village, rules: ChiefRevoltRiteRules, individuals: Array, game_data: GameData) -> void:
	village.revolt_pending = false
	village.revolt_warned = false
	var chief := _find(individuals, village.chief_individual_id)
	if chief == null:
		return
	VillageCohesionService.add(village, -rules.cohesion_loss, "capo cacciato dal popolo")
	ChiefElectionService.log_event("il popolo di %s ha cacciato il capo #%d %s." % [village.get_display_name(), chief.id, chief.name])
	if expelled_emitter.is_valid():
		expelled_emitter.call(village, chief.name)
	if exile_emitter.is_valid():
		exile_emitter.call(chief)


# Convocati alla rivolta: il capo, i delusi (sotto DISCONTENT_THRESHOLD) e i fedeli (da LOYAL_THRESHOLD in su).
static func is_convoked(member: HumanIndividual) -> bool:
	var village := member.village_ref
	if village == null or not village.has_chief():
		return false
	if member.id == village.chief_individual_id:
		return true
	if not VillageService.is_loyalty_active(member) or member.max_loyalty <= 0.0:
		return false
	var ratio := member.current_loyalty / member.max_loyalty
	return ratio < DISCONTENT_THRESHOLD or ratio >= LOYAL_THRESHOLD


# Capopopolo: il deluso con più Leadership che può guidare il raduno (età della rivolta, non malato).
static func find_ringleader(village: Village, rules: ChiefRevoltRiteRules, individuals: Array, game_data: GameData) -> HumanIndividual:
	var best: HumanIndividual = null
	for raw in individuals:
		var member := raw as HumanIndividual
		if member == null or member.village_ref != village or member.id == village.chief_individual_id:
			continue
		if not VillageService.is_loyalty_active(member) or member.max_loyalty <= 0.0:
			continue
		if member.current_loyalty / member.max_loyalty >= DISCONTENT_THRESHOLD:
			continue
		if not RiteService.can_celebrate(rules, member, SocialRiteService._age_band(member, game_data)):
			continue
		if best == null or member.skill_leadership > best.skill_leadership:
			best = member
	return best


static func find_chief_hut(world: World, village: Village) -> Building:
	for building in world.buildings:
		if building.building_type_name == ChiefElectionService.CHIEF_HUT_TYPE and building.village_id == village.id \
				and RiteService.is_building_usable(building):
			return building
	return null


static func _find(individuals: Array, individual_id: int) -> HumanIndividual:
	for raw in individuals:
		var individual := raw as HumanIndividual
		if individual != null and individual.id == individual_id:
			return individual
	return null
