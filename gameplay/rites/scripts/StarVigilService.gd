class_name StarVigilService
extends RefCounted

# Veglia delle stelle (2026-10-29, richiesta utente — dati in StarVigilRiteRules, star_vigil.tres). Servizio senza stato,
# stato sull'edificio (Building.star_vigil_*, salvato). La veglia si celebra solo l'ultimo giorno di ogni stagione (il
# giorno prima del cambio). Passo 2a — calendario e annuncio:
#   - stagioni: la veglia si fa da sola nelle stagioni spuntate nel pannello (Building.star_vigil_seasons, tutte di
#     default), nessuna programmazione a mano (2026-10-29, richiesta utente);
#   - annuncio (on_day_advanced), convocation_days_before giorni prima: se la stagione è spuntata, il gioco sceglie chi
#     guida (pick_guide, la skill_ritual più alta tra chi può celebrare) e lo segna sull'edificio; nessuno smette di
#     lavorare. Stagione non spuntata o nessuna guida: la veglia salta (log; effetti della veglia saltata al passo 2c).
# Passo 2b — chiamata, inizio e fine (tick, dal giro al secondo GameSimulation.tick_second):
#   - chiamata, call_days_before_start giorni prima dell'inizio (3, insieme all'annuncio): il rito sociale parte con la
#     guida annunciata (o un'altra, se quella non può più) e tutto il villaggio lascia il lavoro e va al cerchio
#     (SocialRiteService.start; i neonati seguono la madre come sempre). Gli arrivi non fanno cominciare nulla;
#   - inizio, dall'alba del giorno della veglia per start_window_days (appena le condizioni ci sono): servono almeno min_village_adults abitanti nelle fasce counted_age_bands
#     (malati esclusi), almeno min_present_ratio di loro al cerchio e la guida al cerchio; se a fine finestra mancano ancora, la veglia salta;
#   - fine, feast_days dopo l'inizio vero (RECORD_START_KEY) (SocialRiteService.finish_scheduled -> on_finished).
# Passo 2c.1 — tiro sul cielo ed effetti alla fine (on_finished). Passo 2c.2 (2026-12-12) — veglia saltata: _skip_with_penalty. Mai nell'elenco dei riti ordinabili
# (RiteService.is_scheduled_only).

const RITE_ID := "star_vigil"
# Nel record del rito sociale: giorno assoluto della veglia.
const RECORD_VIGIL_DAY_KEY := "vigil_day"
# Nel record: momento (giorni, con la frazione) in cui la veglia è cominciata, per la fine dopo feast_days.
const RECORD_START_KEY := "vigil_start"

# Effetti verso la scena (2026-10-29, richiesta utente — suoni della veglia), impostati da GameScene:
# Callable(HumanIndividual): richiamo della guida alla chiamata (GameScene.star_vigil_called);
static var call_sound_emitter: Callable = Callable()
# Callable(Building): inizio della veglia, icona e coro (GameScene._spawn_social_rite_started_effect, start_sound_id).
static var start_effect_emitter: Callable = Callable()
# Callable(Building, stars_seen: bool, seen_by_guide: bool): esito del cielo a fine veglia, avviso al giocatore
# (GameScene._on_star_vigil_sky_outcome).
static var sky_outcome_emitter: Callable = Callable()
# Callable(Building, reason_key: String): veglia saltata con penalità, avviso giallo (GameScene._on_star_vigil_skipped).
static var skipped_emitter: Callable = Callable()

# Motivi della veglia saltata con penalità (2026-12-12, passo 2c.2): chiave di traduzione dell'avviso.
const SKIP_NO_GUIDE := "notification_star_vigil_skipped_no_guide"
const SKIP_NOT_STARTED := "notification_star_vigil_skipped_not_started"
const SKIP_FEW_PEOPLE := "notification_star_vigil_skipped_few_people"
const SKIP_GUIDE_ABSENT := "notification_star_vigil_skipped_guide_absent"


static func log_event(text: String) -> void:
	if DebugLogging.ENABLED and DebugLogging.SHOW_STAR_VIGIL_LOGS:
		print("[VEGLIA] %s" % text)


# Salto senza penalità (stagione non spuntata, cerchio non in servizio): si rinuncia solo ai benefici.
static func _log_skip(building: Building, vigil_day: int, reason: String) -> void:
	log_event("all'edificio #%d salta la veglia del giorno %d: %s. Conseguenze: nessuna, solo niente benefici." % [
		building.id, vigil_day, reason
	])


# Salto con penalità (2026-12-12, passo 2c.2, regola B decisa con l'utente): la stagione era spuntata e il cerchio in
# servizio, ma la veglia non si è fatta. −skip_faith_loss_population di fede a ogni abitante del villaggio del cerchio, di
# qualunque età, −skip_cohesion_loss di coesione al villaggio, avviso giallo. Una sola veglia per villaggio e per stagione
# (on_day_advanced), quindi una sola penalità.
static func _skip_with_penalty(
	building: Building, rules: StarVigilRiteRules, individuals: Array, vigil_day: int, reason: String, reason_key: String
) -> void:
	var members := SocialRiteService._village_members(building, individuals)
	for member in members:
		member.current_faith = ReligiousRiteEffectService._clamp_faith(member, member.current_faith - rules.skip_faith_loss_population)
	var village := SocialRiteService._village_of(building)
	var cohesion_before := village.cohesion if village != null else 0.0
	VillageCohesionService.add(village, -rules.skip_cohesion_loss, "veglia delle stelle saltata")
	log_event("all'edificio #%d salta la veglia del giorno %d: %s. Conseguenze: fede -%.0f a %d abitanti, coesione %.2f -> %.2f." % [
		building.id, vigil_day, reason, rules.skip_faith_loss_population, members.size(), cohesion_before,
		village.cohesion if village != null else 0.0
	])
	if skipped_emitter.is_valid():
		skipped_emitter.call(building, reason_key)


# Perché `building` non può ospitare il rito (per il log), "" se può.
static func _unusable_reason(building: Building) -> String:
	if building.rules == null:
		return "regole dell'edificio mancanti"
	if building.is_demolished:
		return "demolito"
	if not building.is_complete:
		return "non ancora finito"
	if building.is_out_of_service():
		return "fuori servizio"
	return ""


static func get_rules() -> StarVigilRiteRules:
	return RiteService.get_rules(RITE_ID) as StarVigilRiteRules


# true se `building` può ospitare la veglia adesso (tipo nei building_types, completo e in servizio).
static func is_vigil_building(building: Building, rules: StarVigilRiteRules) -> bool:
	return rules != null and RiteService.is_building_usable(building) and rules.building_types.has(building.building_type_name)


# Giorno assoluto della prossima veglia: l'ultimo giorno della stagione in corso (oggi stesso, se è quel giorno).
static func get_next_vigil_day(game_data: GameData) -> int:
	var season := SeasonCalculator.get_season_for_day(game_data.current_day)
	return game_data.year * GameData.DAYS_PER_YEAR + SeasonCalculator.get_season_end_day(season)


static func get_days_until_vigil(game_data: GameData) -> int:
	return get_next_vigil_day(game_data) - game_data.get_absolute_day()


# Stagione in corso, la cui ultima giornata è la prossima veglia.
static func get_current_season(game_data: GameData) -> GameTypes.Season:
	return SeasonCalculator.get_season_for_day(game_data.current_day)


# true se la veglia di fine `season` si fa a `building` (spunta del pannello).
static func is_season_enabled(building: Building, season: int) -> bool:
	return building.star_vigil_seasons.has(season)


# Spunta o toglie `season` (pannello). Una veglia già annunciata per questa stagione resta.
static func set_season_enabled(building: Building, season: int, enabled: bool) -> void:
	if enabled and not building.star_vigil_seasons.has(season):
		building.star_vigil_seasons.append(season)
		building.star_vigil_seasons.sort()
	elif not enabled:
		building.star_vigil_seasons.erase(season)


# Chi guida: tra gli abitanti del villaggio dell'edificio che possono celebrare (RiteService.can_celebrate: età del rito,
# non malati, skill_ritual minima), quello con la skill_ritual più alta. null se nessuno.
static func pick_guide(building: Building, rules: StarVigilRiteRules, individuals: Array, game_data: GameData) -> HumanIndividual:
	var folk := GameSettings.active_human_folk
	var village: Village = folk.find_village(building.village_id) if folk != null else null
	var best: HumanIndividual = null
	for member in individuals:
		var individual := member as HumanIndividual
		if individual == null or (village != null and individual.village_ref != village):
			continue
		if not RiteService.can_celebrate(rules, individual, _age_band(individual, game_data)):
			continue
		if best == null or individual.skill_ritual > best.skill_ritual:
			best = individual
	return best


# Una volta al giorno (GameTimeService._on_day_advanced): pulizia dei giorni passati e annuncio.
static func on_day_advanced(world: World, game_data: GameData, individuals: Array) -> void:
	var rules := get_rules()
	if rules == null or world == null or game_data == null:
		return
	var today := game_data.get_absolute_day()
	var next_day := get_next_vigil_day(game_data)
	var season := get_current_season(game_data)
	var is_convocation_day := next_day - today == rules.convocation_days_before
	var circle_found := false
	# Villaggi già serviti oggi (annuncio o penalità): una sola veglia, e una sola penalità, per villaggio e stagione.
	var handled_villages := {}
	for building in world.buildings:
		# Annuncio di un giorno passato senza che la veglia sia mai partita (cerchio occupato da un altro rito fino alla
		# fine): si chiude. Con la veglia ancora in corso resta, la chiude la sua fine (tick).
		if building.star_vigil_announced_day >= 0 and building.star_vigil_announced_day < today \
				and SocialRiteService.find_rite(game_data, building.id).is_empty():
			_skip_with_penalty(building, rules, individuals, building.star_vigil_announced_day,
				"non è mai partita (cerchio occupato da un altro rito fino alla fine)", SKIP_NOT_STARTED)
			clear_announcement(building)
		if not rules.building_types.has(building.building_type_name):
			continue
		if not RiteService.is_building_usable(building):
			if is_convocation_day:
				_log_skip(building, next_day, "il cerchio (%s) è %s" % [building.building_type_name, _unusable_reason(building)])
			continue
		circle_found = true
		if not is_convocation_day or building.star_vigil_announced_day == next_day:
			continue
		if not is_season_enabled(building, season):
			_log_skip(building, next_day, "stagione non spuntata nel pannello del cerchio")
			continue
		if handled_villages.has(building.village_id) or _village_has_announcement(world, building, next_day):
			log_event("all'edificio #%d nessuna veglia il giorno %d: il villaggio la fa già (o l'ha già saltata) a un altro cerchio." % [
				building.id, next_day
			])
			continue
		handled_villages[building.village_id] = true
		var guide := pick_guide(building, rules, individuals, game_data)
		if guide == null:
			_skip_with_penalty(building, rules, individuals, next_day, "nessuno può guidarla (%s; %s)" % [
				_guide_requirements_text(rules), _best_ritual_text(building, rules, individuals, game_data)
			], SKIP_NO_GUIDE)
			continue
		building.star_vigil_announced_day = next_day
		building.star_vigil_guide_id = guide.id
		log_event("annunciata all'edificio #%d per il giorno %d, guida #%d %s (rito %d)." % [
			building.id, next_day, guide.id, guide.name, int(guide.skill_ritual)
		])
	if is_convocation_day and not circle_found:
		log_event("salta la veglia del giorno %d: nessun cerchio in servizio (tipi: %s). Conseguenze: nessuna." % [
			next_day, ", ".join(rules.building_types)
		])


# true se un altro cerchio dello stesso villaggio di `building` ha già annunciato la veglia di `vigil_day`.
static func _village_has_announcement(world: World, building: Building, vigil_day: int) -> bool:
	for other in world.buildings:
		if other != building and other.village_id == building.village_id and other.star_vigil_announced_day == vigil_day:
			return true
	return false


# Perché la veglia del villaggio di `building` salterebbe se fosse oggi (consigli "Veglia a rischio" e "Cerchio fermo",
# 2026-12-12): "" se si può fare, altrimenti BLOCKER_FEW_ADULTS (meno di min_village_adults adulti sani nelle fasce
# contate) o BLOCKER_NO_GUIDE (nessuno può guidarla). I presenti all'alba non si possono prevedere e restano fuori.
const BLOCKER_NO_GUIDE := "no_guide"
const BLOCKER_FEW_ADULTS := "few_adults"


static func get_blocker(building: Building, rules: StarVigilRiteRules, individuals: Array, game_data: GameData) -> String:
	if count_village_adults(building, rules, individuals, game_data) < rules.min_village_adults:
		return BLOCKER_FEW_ADULTS
	if pick_guide(building, rules, individuals, game_data) == null:
		return BLOCKER_NO_GUIDE
	return ""


# Adulti sani del villaggio di `building` nelle fasce contate per l'inizio (counted_age_bands), come _try_begin.
static func count_village_adults(building: Building, rules: StarVigilRiteRules, individuals: Array, game_data: GameData) -> int:
	var adults := 0
	for member in SocialRiteService._village_members(building, individuals):
		if not member.is_sick() and rules.counted_age_bands.has(_age_band(member, game_data)):
			adults += 1
	return adults


# Chi ha più Rito nel villaggio di `building` tra le fasce d'età della guida (anche sotto la soglia o malato), null se nessuno.
static func best_ritual_candidate(building: Building, rules: StarVigilRiteRules, individuals: Array, game_data: GameData) -> HumanIndividual:
	var best: HumanIndividual = null
	for member in SocialRiteService._village_members(building, individuals):
		if rules.allowed_age_bands.has(_age_band(member, game_data)) and (best == null or member.skill_ritual > best.skill_ritual):
			best = member
	return best


# Requisiti della guida, per il log "nessuno può guidarla".
static func _guide_requirements_text(rules: StarVigilRiteRules) -> String:
	return "serve un abitante del villaggio non malato, fasce d'età %s, rito almeno %d" % [
		str(rules.allowed_age_bands), int(rules.min_skill)
	]


# Il migliore del villaggio nelle fasce d'età ammesse, per il log "nessuno può guidarla".
static func _best_ritual_text(building: Building, rules: StarVigilRiteRules, individuals: Array, game_data: GameData) -> String:
	var best: HumanIndividual = null
	var in_band := 0
	for member in SocialRiteService._village_members(building, individuals):
		if not rules.allowed_age_bands.has(_age_band(member, game_data)):
			continue
		in_band += 1
		if best == null or member.skill_ritual > best.skill_ritual:
			best = member
	if best == null:
		return "nessun abitante nelle fasce d'età ammesse"
	return "%d nelle fasce ammesse, il migliore #%d %s ha rito %d%s" % [
		in_band, best.id, best.name, int(best.skill_ritual), " ed è malato" if best.is_sick() else ""
	]


# Chiude l'annuncio di `building` (veglia finita, saltata o annullata).
static func clear_announcement(building: Building) -> void:
	building.star_vigil_announced_day = -1
	building.star_vigil_guide_id = -1


# Fase della veglia in corso a `building` (SocialRiteService.PHASE_*), "" se la chiamata non c'è stata.
static func get_active_phase(building: Building, game_data: GameData) -> String:
	var record := SocialRiteService.find_rite(game_data, building.id)
	if record.is_empty() or String(record.get("rite_id", "")) != RITE_ID:
		return ""
	return String(record.get("phase", ""))


# Giro al secondo (GameSimulation.tick_second): `now` è il momento di gioco in giorni, con la frazione del giorno.
static func tick(world: World, game_data: GameData, individuals: Array, now: float) -> void:
	var rules := get_rules()
	if rules == null or world == null or game_data == null:
		return
	var today := game_data.get_absolute_day()
	for building in world.buildings:
		var record := SocialRiteService.find_rite(game_data, building.id)
		if not record.is_empty():
			# Un altro rito al cerchio: la chiamata aspetta che finisca, purché prima del giorno della veglia.
			if String(record.get("rite_id", "")) == RITE_ID:
				_advance(record, building, rules, individuals, game_data, today, now)
			continue
		var vigil_day := building.star_vigil_announced_day
		if vigil_day < 0 or today >= vigil_day or now < float(vigil_day) - rules.call_days_before_start:
			continue
		if not is_vigil_building(building, rules):
			continue
		_call(building, rules, individuals, game_data, world, vigil_day)


# Chiamata: rito sociale con la guida e convocazione di tutto il villaggio.
static func _call(
	building: Building, rules: StarVigilRiteRules, individuals: Array, game_data: GameData, world: World, vigil_day: int
) -> void:
	var guide := _find(individuals, building.star_vigil_guide_id)
	if guide == null or not RiteService.can_celebrate(rules, guide, _age_band(guide, game_data)):
		var replacement := pick_guide(building, rules, individuals, game_data)
		if replacement == null:
			_skip_without_call(building, rules, individuals, vigil_day, "nessuno può guidarla", SKIP_NO_GUIDE)
			return
		log_event("all'edificio #%d la guida #%d non può più, guida #%d %s (rito %d)." % [
			building.id, building.star_vigil_guide_id, replacement.id, replacement.name, int(replacement.skill_ritual)
		])
		guide = replacement
		building.star_vigil_guide_id = guide.id
	var rejection := SocialRiteService.start(guide, building, rules, individuals, game_data, world)
	if rejection != "":
		_skip_without_call(building, rules, individuals, vigil_day, "chiamata non partita (%s)" % rejection, SKIP_NOT_STARTED)
		return
	SocialRiteService.find_rite(game_data, building.id)[RECORD_VIGIL_DAY_KEY] = vigil_day
	log_event("chiamata all'edificio #%d: il villaggio va al cerchio per la veglia del giorno %d, guida #%d %s." % [
		building.id, vigil_day, guide.id, guide.name
	])
	if call_sound_emitter.is_valid():
		call_sound_emitter.call(guide)


# Inizio all'alba del giorno della veglia (controllo dei presenti) e fine dopo feast_days.
static func _advance(
	record: Dictionary, building: Building, rules: StarVigilRiteRules, individuals: Array, game_data: GameData, today: int,
	now: float
) -> void:
	var vigil_day := int(record.get(RECORD_VIGIL_DAY_KEY, building.star_vigil_announced_day))
	var phase := String(record.get("phase", ""))
	if phase == SocialRiteService.PHASE_WAITING and today >= vigil_day:
		_try_begin(record, building, rules, individuals, game_data, vigil_day, now)
	elif phase == SocialRiteService.PHASE_FEASTING 			and now >= float(record.get(RECORD_START_KEY, float(vigil_day))) + rules.feast_days:
		SocialRiteService.finish_scheduled(building, individuals, game_data)


static func _try_begin(
	record: Dictionary, building: Building, rules: StarVigilRiteRules, individuals: Array, game_data: GameData, vigil_day: int,
	now: float
) -> void:
	var adults := 0
	var present := 0
	for member in SocialRiteService._village_members(building, individuals):
		if member.is_sick() or not rules.counted_age_bands.has(_age_band(member, game_data)):
			continue
		adults += 1
		if SocialRiteService.is_attending(member, building.id):
			present += 1
	var needed := ceili(rules.min_present_ratio * float(adults))
	var guide := _find(individuals, int(record.get("organizer_id", -1)))
	var reason := ""
	var reason_key := SKIP_FEW_PEOPLE
	if adults < rules.min_village_adults:
		reason = "nel villaggio solo %d adulti, ne servono %d" % [adults, rules.min_village_adults]
	elif present < needed:
		reason = "al cerchio %d adulti su %d, ne servono %d" % [present, adults, needed]
	elif guide == null or not SocialRiteService.is_attending(guide, building.id):
		reason = "la guida #%d non è al cerchio (%s)" % [int(record.get("organizer_id", -1)), _activity_text(guide)]
		reason_key = SKIP_GUIDE_ABSENT
	if reason != "":
		# Finestra d'inizio: finché è aperta si aspetta, senza log (il controllo gira ogni secondo).
		if now < float(vigil_day) + rules.start_window_days:
			return
		_skip_with_penalty(building, rules, individuals, vigil_day, reason, reason_key)
		# Le task del rito finiscono da sole (SocialRiteAttendAction vede il rito sparito).
		SocialRiteService.cancel(building, individuals, game_data, false)
		return
	SocialRiteService.begin_scheduled(building)
	record[RECORD_START_KEY] = now
	if start_effect_emitter.is_valid():
		start_effect_emitter.call(building)
	log_event("comincia all'edificio #%d: al cerchio %d adulti su %d, guida #%d %s." % [
		building.id, present, adults, guide.id, guide.name
	])


# Fine della veglia (SocialRiteService._finish, presenti già contati). Passo 2c.1 (2026-12-07, richiesta utente): tiro
# sul cielo ed effetti.
#   - Un solo tiro. Stelle viste con probabilità = base della stagione che finisce (quella del giorno della veglia, non di
#     oggi: la veglia finisce all'alba della stagione nuova) + (1 − base) × max_cloud_break_chance × skill_ritual della
#     guida / SKILL_MAX. Il cielo non cambia per la guida: una guida esperta scorge una stella anche tra le nuvole. Un numero
#     caduto oltre la base ma sotto il totale è questo caso (riga del log e testo dell'avviso apposta).
#   - Stelle viste: fede alla guida, ai presenti e agli altri abitanti del villaggio (questi ultimi due × il fattore della
#     skill della guida, come i riti religiosi), felicità e socialità ai presenti, coesione del raduno, punti di influenza
#     RELIGIOUS dell'edificio e valore religioso del villaggio.
#   - Cielo coperto: piccolo calo di fede ai presenti e di coesione; la felicità del raduno resta (richiesta utente), niente
#     socialità, influenza né valore religioso.
#   - In tutti e due i casi la guida guadagna ritual_gain_organizer di skill_ritual e gli altri presenti ritual_gain_present.
static func on_finished(
	record: Dictionary, building: Building, rules: StarVigilRiteRules, present: Array[HumanIndividual], individuals: Array,
	game_data: GameData
) -> void:
	var guide := _find(individuals, int(record.get("organizer_id", -1)))
	var vigil_day := int(record.get(RECORD_VIGIL_DAY_KEY, game_data.get_absolute_day()))
	var season := SeasonCalculator.get_season_for_day(posmod(vigil_day, GameData.DAYS_PER_YEAR))
	var base := rules.clear_sky_chance_by_season[season] if season < rules.clear_sky_chance_by_season.size() else 0.5
	var guide_skill := guide.skill_ritual if guide != null else 0.0
	var chance := base + (1.0 - base) * rules.max_cloud_break_chance * guide_skill / HumanIndividual.SKILL_MAX
	var roll := randf()
	var stars_seen := roll < chance
	var seen_by_guide := stars_seen and roll >= base
	log_event("finisce all'edificio #%d: %d presenti, guida #%d (rito %d); tiro %.2f, sereno %.2f, con l'occhio della guida %.2f." % [
		building.id, present.size(), int(record.get("organizer_id", -1)), int(guide_skill), roll, base, chance
	])
	if seen_by_guide:
		log_event("il cielo era coperto, ma la guida, esperta, ha scorto una stella tra le nuvole.")
	elif stars_seen:
		log_event("cielo sereno, stelle viste da tutti.")
	else:
		log_event("cielo coperto, nessuna stella.")
	# Luogo sacro in uso (2026-12-13, regola giornaliera della fede): la veglia conta come rito, sereno o coperto.
	building.last_rite_absolute_day = game_data.get_absolute_day()
	var village := SocialRiteService._village_of(building)
	var cohesion_before := village.cohesion if village != null else 0.0
	if stars_seen:
		_apply_stars_seen(building, rules, guide, present, individuals, game_data)
		VillageCohesionService.add(village, rules.cohesion_gain, "veglia delle stelle, stelle viste")
	else:
		_apply_cloudy(rules, present)
		VillageCohesionService.add(village, -rules.cloudy_cohesion_loss, "veglia delle stelle, cielo coperto")
	if village != null:
		log_event("coesione %.2f -> %.2f." % [cohesion_before, village.cohesion])
	# Rito ai presenti, sereno o coperto (2026-12-12, richiesta utente).
	var learners := 0
	for member in present:
		if guide != null and member.id == guide.id:
			continue
		member.skill_ritual = minf(member.skill_ritual + rules.ritual_gain_present, maxf(HumanIndividual.SKILL_MAX, member.skill_ritual))
		learners += 1
	log_event("rito +%.0f a %d presenti." % [rules.ritual_gain_present, learners])
	if guide != null:
		var ritual_before := guide.skill_ritual
		guide.skill_ritual = minf(guide.skill_ritual + rules.ritual_gain_organizer, HumanIndividual.SKILL_MAX)
		log_event("guida #%d %s: rito %d -> %d." % [guide.id, guide.name, int(ritual_before), int(guide.skill_ritual)])
	if sky_outcome_emitter.is_valid():
		sky_outcome_emitter.call(building, stars_seen, seen_by_guide)
	clear_announcement(building)


static func _apply_stars_seen(
	building: Building, rules: StarVigilRiteRules, guide: HumanIndividual, present: Array[HumanIndividual], individuals: Array,
	game_data: GameData
) -> void:
	var skill_factor := SkillEffectService.get_factor(RiteAction.SKILL_EFFECT_KEY, guide) if guide != null else 1.0
	var present_ids := {}
	for member in present:
		present_ids[member.id] = true
		member.current_happiness = clampf(member.current_happiness + rules.happiness_gain, 0.0, maxf(member.max_happiness, member.current_happiness))
		var is_guide := guide != null and member.id == guide.id
		var social_gain := rules.social_gain_organizer if is_guide else rules.social_gain_participant
		member.skill_social = minf(member.skill_social + social_gain, HumanIndividual.SKILL_MAX)
		var faith := rules.faith_celebrant if is_guide else rules.faith_present * skill_factor
		member.current_faith = ReligiousRiteEffectService._clamp_faith(member, member.current_faith + faith)
	if guide != null and not present_ids.has(guide.id):
		present_ids[guide.id] = true
		guide.current_faith = ReligiousRiteEffectService._clamp_faith(guide, guide.current_faith + rules.faith_celebrant)
	var others := 0
	for member in SocialRiteService._village_members(building, individuals):
		if present_ids.has(member.id):
			continue
		member.current_faith = ReligiousRiteEffectService._clamp_faith(member, member.current_faith + rules.faith_population * skill_factor)
		others += 1
	var influence_amount := rules.influence_gain * skill_factor
	InfluenceService.add_points(building, InfluenceService.InfluenceType.RELIGIOUS, influence_amount, game_data)
	var village := SocialRiteService._village_of(building)
	var village_amount := 0.0
	if village != null and village.center_building_id != -1 and rules.village_religion_gain != 0.0:
		village_amount = rules.village_religion_gain * skill_factor
		village.add_influence_value(InfluenceService.InfluenceType.RELIGIOUS, village_amount)
	log_event("fede: guida +%.0f, %d presenti +%.0f, %d altri abitanti +%.0f (fattore skill x%.2f); influenza religiosa +%.1f, valore religioso del villaggio +%.2f." % [
		rules.faith_celebrant, present.size(), rules.faith_present * skill_factor, others, rules.faith_population * skill_factor,
		skill_factor, influence_amount, village_amount
	])


static func _apply_cloudy(rules: StarVigilRiteRules, present: Array[HumanIndividual]) -> void:
	for member in present:
		member.current_happiness = clampf(member.current_happiness + rules.happiness_gain, 0.0, maxf(member.max_happiness, member.current_happiness))
		member.current_faith = ReligiousRiteEffectService._clamp_faith(member, member.current_faith - rules.cloudy_faith_loss_present)
	log_event("fede: %d presenti -%.0f; felicità +%.0f ai presenti." % [present.size(), rules.cloudy_faith_loss_present, rules.happiness_gain])


static func _skip_without_call(
	building: Building, rules: StarVigilRiteRules, individuals: Array, vigil_day: int, reason: String, reason_key: String
) -> void:
	_skip_with_penalty(building, rules, individuals, vigil_day, reason, reason_key)
	clear_announcement(building)


# Cosa sta facendo `individual` (per il log della guida assente): la task in corso, "morta o sparita" se non c'è più.
static func _activity_text(individual: HumanIndividual) -> String:
	if individual == null:
		return "morta o sparita"
	var task := individual.current_task
	if task == null or task.is_finished():
		return "senza task"
	return "fa '%s'" % task.task_name


static func _age_band(individual: HumanIndividual, game_data: GameData) -> int:
	return HumanCalculator.get_age_band(
		game_data.era_effective_age_band_durations_male, game_data.era_effective_age_band_durations_female,
		individual.sex, individual.get_age(game_data.get_absolute_day())
	)


static func _find(individuals: Array, individual_id: int) -> HumanIndividual:
	if individual_id < 0:
		return null
	for member in individuals:
		var individual := member as HumanIndividual
		if individual != null and individual.id == individual_id:
			return individual
	return null
