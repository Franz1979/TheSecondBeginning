class_name CohesionDepartureService
extends RefCounted

# Partenze per coesione bassa (2026-12-12, richiesta utente — scopo della coesione, vedi VillageCohesionService). Un
# villaggio che non sta più insieme perde gente; separato dalla fiducia nel capo (quella ha brontolio e rivolta).
# Senza stato, funzioni statiche. Regole decise con l'utente:
#   - ogni giorno (on_day_advanced): avviso giallo quando la coesione scende sotto WARNING_THRESHOLD ("si sta
#     sfaldando") e quando scende sotto DEPARTURE_THRESHOLD ("al cambio di stagione qualcuno partirà"); ciascuno una
#     volta sola finché la coesione non risale sopra la sua soglia (Village.cohesion_warning_level);
#   - a ogni cambio di stagione (on_season_changed): per ogni villaggio sotto DEPARTURE_THRESHOLD parte UN nucleo
#     (coppia o genitore solo coi figli non accoppiati, FamilyNucleusService) o un adulto senza nucleo; mai un bambino
#     da solo, mai il capo né chi abita con lui, mai l'ultimo gruppo di adulti del villaggio;
#   - chi parte: prima chi è arrivato da meno tempo (HumanIndividual.arrived_day, famiglie di visitatori accolte), poi chi
#     ha meno parenti nel villaggio fuori dal proprio nucleo; a parità a caso;
#   - la partenza: ognuno esce dal villaggio vivo (DeathCause.LEFT_VILLAGE, come un rapito: niente corpo né popup di
#     morte, attrezzi della cintura con sé), la coesione sale di DEPARTURE_COHESION_GAIN (sono partiti i meno legati) e
#     avviso rosso.
# Passo 2: al posto del nucleo compare un gruppo di migranti dov'è il capofamiglia, che cammina fino al bordo più vicino e
# sparisce (VisitorService.spawn_leaving_party); voce nella Storia della partita (ChronicleService.on_family_left). Nella
# Mortalità compaiono con la causa LEFT_VILLAGE.

const WARNING_THRESHOLD := 25.0
const DEPARTURE_THRESHOLD := 15.0
const DEPARTURE_COHESION_GAIN := 4.0
const WARNING_NONE := 0
const WARNING_FRAYING := 1
const WARNING_DEPARTURES := 2

# Effetti verso la scena, impostati da GameScene. Avviso giallo: Callable(Village, level: int) con WARNING_FRAYING o
# WARNING_DEPARTURES.
static var warning_emitter: Callable = Callable()
# Avviso rosso della partenza: Callable(Village, head_name: String, count: int).
static var departed_emitter: Callable = Callable()


static func on_day_advanced(game_data: GameData) -> void:
	var folk := GameSettings.active_human_folk
	if folk == null or game_data == null:
		return
	for village in folk.villages:
		var level := _level_for(village.cohesion)
		if level > village.cohesion_warning_level:
			_log(village, "avviso %d (coesione %.2f)" % [level, village.cohesion])
			if warning_emitter.is_valid():
				warning_emitter.call(village, level)
		village.cohesion_warning_level = level


static func _level_for(cohesion: float) -> int:
	if cohesion < DEPARTURE_THRESHOLD:
		return WARNING_DEPARTURES
	if cohesion < WARNING_THRESHOLD:
		return WARNING_FRAYING
	return WARNING_NONE


# Cambio di stagione. `leave` = Callable(HumanIndividual) che fa uscire la persona (GameTimeService.kill_individual_now
# con LEFT_VILLAGE), usata subito e non conservata.
static func on_season_changed(
	individuals: Array[HumanIndividual], game_data: GameData, world: World, leave: Callable
) -> void:
	var folk := GameSettings.active_human_folk
	if folk == null or game_data == null or not leave.is_valid():
		return
	for village in folk.villages:
		if village.cohesion >= DEPARTURE_THRESHOLD:
			continue
		var unit := pick_departing_unit(village, individuals, game_data)
		if unit.is_empty():
			_log(village, "coesione %.2f ma nessun nucleo può partire" % village.cohesion)
			continue
		var head := unit[0] as HumanIndividual
		var head_name := head.name
		var count := unit.size()
		var macro := head.home_macro_coords
		var micro := head.position
		_log(village, "parte il nucleo di %s (%d persone), coesione %.2f" % [head_name, count, village.cohesion])
		if world != null:
			VisitorService.spawn_leaving_party(game_data, world, macro, micro, unit)
		ChronicleService.on_family_left(game_data, village, head_name, count, macro, micro)
		for member in unit:
			leave.call(member)
		VillageCohesionService.add(village, DEPARTURE_COHESION_GAIN, "partenza del nucleo di %s" % head_name)
		_log(village, "partiti, coesione ora %.2f" % village.cohesion)
		village.cohesion_warning_level = _level_for(village.cohesion)
		if departed_emitter.is_valid():
			departed_emitter.call(village, head_name, count)


# Il gruppo che parte (capofamiglia per primo), vuoto se nessuno può. Vedi le regole in testa.
static func pick_departing_unit(village: Village, individuals: Array[HumanIndividual], game_data: GameData) -> Array:
	var residents: Array[HumanIndividual] = []
	for individual in individuals:
		if individual.village_ref == village:
			residents.append(individual)
	var today := game_data.get_absolute_day()
	var nuclei := FamilyNucleusService.compute_nuclei(residents)
	var units: Array = []
	for nucleus_key in nuclei["members"].keys():
		var members: Array = (nuclei["members"][nucleus_key] as Array).duplicate()
		var heads: Array = nuclei["heads"].get(nucleus_key, [])
		if not heads.is_empty():
			members.erase(heads[0])
			members.push_front(heads[0])
		units.append(members)
	for individual in residents:
		if not nuclei["by_member"].has(individual.id) and FamilyNucleusService.is_adult(individual, today):
			units.append([individual])
	var chief_house := _chief_house_id(village, residents)
	var adult_count := 0
	for individual in residents:
		if FamilyNucleusService.is_adult(individual, today):
			adult_count += 1
	var best: Array = []
	var best_arrived := 0
	var best_relatives := 0
	var best_roll := 0.0
	for unit in units:
		if not _can_leave(unit, village, chief_house, adult_count, today):
			continue
		var arrived := _latest_arrival(unit)
		var relatives := _relatives_outside(unit, residents)
		var roll := randf()
		var better := best.is_empty()
		if not better:
			if arrived != best_arrived:
				better = arrived > best_arrived
			elif relatives != best_relatives:
				better = relatives < best_relatives
			else:
				better = roll < best_roll
		if better:
			best = unit
			best_arrived = arrived
			best_relatives = relatives
			best_roll = roll
	return best


static func _can_leave(unit: Array, village: Village, chief_house: int, adult_count: int, today: int) -> bool:
	var unit_adults := 0
	for raw in unit:
		var member := raw as HumanIndividual
		if member.id == village.chief_individual_id:
			return false
		if chief_house != -1 and member.house_id == chief_house:
			return false
		if FamilyNucleusService.is_adult(member, today):
			unit_adults += 1
	# Mai l'ultimo gruppo di adulti: dopo la partenza deve restare almeno un adulto.
	return unit_adults > 0 and adult_count - unit_adults > 0


static func _chief_house_id(village: Village, residents: Array[HumanIndividual]) -> int:
	if not village.has_chief():
		return -1
	for individual in residents:
		if individual.id == village.chief_individual_id:
			return individual.house_id
	return -1


# Giorno d'arrivo più recente tra i membri (-1 = tutti nati qui).
static func _latest_arrival(unit: Array) -> int:
	var latest := -1
	for raw in unit:
		latest = maxi(latest, (raw as HumanIndividual).arrived_day)
	return latest


# Abitanti fuori dal gruppo che sono partner, genitore, figlio, fratello o sorella di qualcuno del gruppo.
static func _relatives_outside(unit: Array, residents: Array[HumanIndividual]) -> int:
	var count := 0
	for other in residents:
		if unit.has(other):
			continue
		for raw in unit:
			if _are_relatives(raw as HumanIndividual, other):
				count += 1
				break
	return count


static func _are_relatives(a: HumanIndividual, b: HumanIndividual) -> bool:
	if a.partner_id == b.id or b.partner_id == a.id:
		return true
	if a.mother_id == b.id or a.father_id == b.id or b.mother_id == a.id or b.father_id == a.id:
		return true
	return (a.mother_id >= 0 and a.mother_id == b.mother_id) or (a.father_id >= 0 and a.father_id == b.father_id)


static func _log(village: Village, text: String) -> void:
	if DebugLogging.ENABLED and DebugLogging.SHOW_COHESION_DEPARTURE_LOGS:
		print("[PARTENZE] %s: %s" % [village.get_display_name(), text])
