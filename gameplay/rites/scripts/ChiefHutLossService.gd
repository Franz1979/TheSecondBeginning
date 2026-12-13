class_name ChiefHutLossService
extends RefCounted

# Capanna del capo persa (2026-12-13, decisioni utente). Un villaggio col capo che resta senza Capanna del capo in
# servizio (bruciata, crollata, demolita o in demolizione: ChiefElectionService.has_finished_chief_hut) ha REBUILD_DAYS
# giorni per averne di nuovo una finita. Intanto il capo resta capo e la famiglia vive altrove.
#   Passo 1 (questo): scadenza salvata (Village.chief_hut_lost_day), avviso giallo alla perdita, giallo a
#   REMINDER_DAYS_LEFT dalla scadenza, avviso normale a Capanna di nuovo finita, consiglio con i giorni rimasti
#   (StrategicHintService, chief_hut_lost).
#   Passo 2: costo della demolizione ordinata dal giocatore (fiducia −200 a tutti, coesione −2).
#   Passo 3: scadenza: il villaggio resta senza capo (l'ex capo resta abitante), coesione −3, la fiducia sparisce,
#   avviso rosso; l'elezione riparte quando c'è una Capanna nuova (come oggi).
# Senza Capanna un capo morto non viene sostituito finché non c'è una Capanna nuova (l'elezione la richiede già).

const REBUILD_DAYS: int = 180
const REMINDER_DAYS_LEFT: int = 30
# Passo 2: demolizione ordinata dal giocatore, al primo lavoro del demolitore (da lì non si annulla più).
const DEMOLITION_TRUST_LOSS: float = 200.0
const DEMOLITION_COHESION_LOSS: float = 2.0
# Passo 3: scadenza senza Capanna.
const EXPIRED_COHESION_LOSS: float = 3.0

# GameScene: Callable(village: Village, days_left: int).
static var lost_emitter: Callable = Callable()
static var reminder_emitter: Callable = Callable()
# GameScene: Callable(village: Village).
static var rebuilt_emitter: Callable = Callable()
static var demolished_emitter: Callable = Callable()
# GameScene: Callable(village: Village, chief_name: String) — avviso rosso "rimasto senza capo".
static var expired_emitter: Callable = Callable()


# Primo lavoro del demolitore su un edificio (BuildingLifecycleService.start_demolition: solo demolizioni ordinate dal
# giocatore; incendio, crollo e macerie passano da demolish). Capanna del capo di un villaggio col capo: fiducia −200 a
# tutti e coesione −2. La perdita e i 180 giorni li vede poi on_day_advanced.
static func on_demolition_started(building: Building, individuals: Array) -> void:
	if building == null or building.building_type_name != ChiefElectionService.CHIEF_HUT_TYPE or not building.is_complete:
		return
	var folk := GameSettings.active_human_folk
	var village: Village = folk.find_village(building.village_id) if folk != null else null
	if village == null or not village.has_chief():
		return
	ChiefTrustService.add_to_village(village, individuals, -DEMOLITION_TRUST_LOSS, "Capanna del capo demolita")
	VillageCohesionService.add(village, -DEMOLITION_COHESION_LOSS, "Capanna del capo demolita")
	if demolished_emitter.is_valid():
		demolished_emitter.call(village)


static func is_lost(village: Village) -> bool:
	return village != null and village.has_chief() and village.chief_hut_lost_day >= 0


static func days_left(village: Village, today: int) -> int:
	if not is_lost(village):
		return REBUILD_DAYS
	return REBUILD_DAYS - (today - village.chief_hut_lost_day)


# Una volta al giorno (GameTimeService).
static func on_day_advanced(world: World, game_data: GameData, individuals: Array) -> void:
	var folk := GameSettings.active_human_folk
	if folk == null or game_data == null or world == null:
		return
	var today := game_data.get_absolute_day()
	for village in folk.villages:
		if not village.has_chief():
			village.chief_hut_lost_day = -1
			village.chief_hut_reminded = false
			continue
		var has_hut := ChiefElectionService.has_finished_chief_hut(world, village)
		if has_hut:
			if village.chief_hut_lost_day >= 0:
				village.chief_hut_lost_day = -1
				village.chief_hut_reminded = false
				ChiefElectionService.log_event("%s ha di nuovo la Capanna del capo." % village.get_display_name())
				if rebuilt_emitter.is_valid():
					rebuilt_emitter.call(village)
			continue
		if village.chief_hut_lost_day < 0:
			village.chief_hut_lost_day = today
			village.chief_hut_reminded = false
			ChiefElectionService.log_event("%s ha perso la Capanna del capo: %d giorni per ricostruirla." % [
				village.get_display_name(), REBUILD_DAYS])
			if lost_emitter.is_valid():
				lost_emitter.call(village, REBUILD_DAYS)
			continue
		var left := days_left(village, today)
		if left <= REMINDER_DAYS_LEFT and left > 0 and not village.chief_hut_reminded:
			village.chief_hut_reminded = true
			if reminder_emitter.is_valid():
				reminder_emitter.call(village, left)
		if left <= 0:
			_expire(village, individuals, game_data)


# Passo 3: scaduti i giorni senza Capanna il villaggio resta senza capo. L'ex capo resta abitante (diventa il capo
# precedente: base ereditaria per i suoi parenti alla prossima elezione), la fiducia si spegne (non c'è più un capo,
# VillageService.is_loyalty_active), coesione −3, avviso rosso; proposta del Gran consiglio e raduno cadono. L'elezione
# riparte da sola quando c'è una Capanna nuova (ChiefElectionService.tick).
static func _expire(village: Village, individuals: Array, game_data: GameData) -> void:
	var chief_id := village.chief_individual_id
	var chief_name := "#%d" % chief_id
	for raw in individuals:
		var person := raw as HumanIndividual
		if person != null and person.id == chief_id:
			chief_name = person.name
			break
	village.previous_chief_individual_id = chief_id
	village.chief_individual_id = -1
	village.chief_candidate_ids.clear()
	village.chief_hut_lost_day = -1
	village.chief_hut_reminded = false
	village.convoked_proposal.clear()
	RallyService.dismiss(village)
	ChronicleService.end_chief_term(game_data, village, chief_id, ChronicleService.TERM_END_NO_HUT)
	VillageCohesionService.add(village, -EXPIRED_COHESION_LOSS, "villaggio rimasto senza capo (Capanna non ricostruita)")
	ChiefElectionService.log_event("%s resta SENZA CAPO: %s non ha più la Capanna da %d giorni." % [
		village.get_display_name(), chief_name, REBUILD_DAYS])
	if expired_emitter.is_valid():
		expired_emitter.call(village, chief_name)
