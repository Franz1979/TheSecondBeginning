class_name ChronicleService
extends RefCounted

# Storia della partita (2026-12-12, passo 1 — docs/progetto_storia_della_partita.md). Senza stato: l'unico che scrive
# GameData.chronicle e GameData.chronicle_firsts. Chi registra un avvenimento lo fa nel punto in cui il fatto succede,
# mai in un giro periodico (eccezione: i conteggi di fine anno, come le morti raggruppate).
# Voce JSON-nativa, salvata così com'è:
#   "year", "day" (0..364): quando;
#   "size": SIZE_MACRO (in grande) o SIZE_MICRO (in piccolo), vedi la tabella G/M della proposta;
#   "category": una delle CATEGORY_* (filtri del pannello);
#   "key": chiave tr() del testo, coi segnaposto {nome} riempiti da "params";
#   "params": nome -> testo, GIÀ SCRITTO al momento del fatto (chi muore oggi domani non c'è più: niente id da risolvere);
#   "macro": [x, y] della macrocella e "micro": [x, y] della posizione dentro di essa, per centrare la telecamera (stesso
#     bersaglio "punto fisso" degli avvisi cliccabili, vedi entry_target); "macro" = [] se il fatto non ha un posto;
#   "village_id": villaggio del fatto, -1 se nessuno;
#   "ref": riferimento facoltativo ai dettagli altrove (es. il party_id della banda in band_history), -1 se nessuno.

const SIZE_MACRO := "macro"
const SIZE_MICRO := "micro"

const CATEGORY_VILLAGE := "village"
const CATEGORY_CHIEFS := "chiefs"
const CATEGORY_DISCOVERIES := "discoveries"
const CATEGORY_TRADITIONS := "traditions"
const CATEGORY_RITES := "rites"
const CATEGORY_WAR := "war"
const CATEGORY_DISASTERS := "disasters"
const CATEGORY_PEOPLE := "people"
const CATEGORY_VISITS := "visits"


# Aggiunge una voce alla storia, con la data di oggi.
static func record(
	game_data: GameData, size: String, category: String, key: String, params: Dictionary = {},
	macro: Vector2i = Vector2i(-1, -1), micro: Vector2 = Vector2.ZERO, village_id: int = -1, ref: int = -1
) -> void:
	if game_data == null or key == "":
		return
	_append(game_data, game_data.year, game_data.current_day, size, category, key, params, macro, micro, village_id, ref)


static func _append(
	game_data: GameData, year: int, day: int, size: String, category: String, key: String, params: Dictionary,
	macro: Vector2i, micro: Vector2, village_id: int, ref: int
) -> void:
	var text_params: Dictionary = {}
	for param_name in params:
		text_params[String(param_name)] = str(params[param_name])
	game_data.chronicle.append({
		"year": year,
		"day": day,
		"size": size,
		"category": category,
		"key": key,
		"params": text_params,
		"macro": [macro.x, macro.y] if macro.x >= 0 and macro.y >= 0 else [],
		"micro": [micro.x, micro.y],
		"village_id": village_id,
		"ref": ref,
	})


# Come record, ma solo se `first_key` (es. "building:hut", "rite:star_vigil") non è ancora stata scritta. true se ha
# scritto la voce.
static func record_first(
	game_data: GameData, first_key: String, size: String, category: String, key: String, params: Dictionary = {},
	macro: Vector2i = Vector2i(-1, -1), micro: Vector2 = Vector2.ZERO, village_id: int = -1, ref: int = -1
) -> bool:
	if game_data == null or is_first_done(game_data, first_key):
		return false
	game_data.chronicle_firsts[first_key] = true
	record(game_data, size, category, key, params, macro, micro, village_id, ref)
	return true


static func is_first_done(game_data: GameData, first_key: String) -> bool:
	return game_data != null and game_data.chronicle_firsts.has(first_key)


# Parametri aggiunti dopo a un testo: il valore per le voci scritte prima (2026-12-13: nome della banda).
const PARAM_DEFAULTS := {
	"chronicle_band_first_raid": {"name": ""},
	"chronicle_band_raid": {"name": ""},
	"chronicle_band_left": {"name": ""},
}


# Testo della voce, nella lingua attuale.
static func entry_text(entry: Dictionary) -> String:
	var key := String(entry.get("key", ""))
	var params: Dictionary = (PARAM_DEFAULTS.get(key, {}) as Dictionary).duplicate()
	var stored: Variant = entry.get("params", {})
	if stored is Dictionary:
		params.merge(stored as Dictionary, true)
	return TranslationServer.translate(key).format(params)


# Bersaglio della voce nel formato degli avvisi cliccabili ({"macro": Vector2i, "micro": Vector2}, vedi
# GameScene._center_on_notification_target); {} se la voce non ha un posto.
static func entry_target(entry: Dictionary) -> Dictionary:
	var macro: Variant = entry.get("macro", [])
	if not (macro is Array and (macro as Array).size() == 2):
		return {}
	var micro: Variant = entry.get("micro", [])
	var micro_pos := Vector2(float(micro[0]), float(micro[1])) if micro is Array and (micro as Array).size() == 2 else Vector2.ZERO
	return {"macro": Vector2i(int(macro[0]), int(macro[1])), "micro": micro_pos}


# Il JSON rende float i numeri: al caricamento gli interi tornano interi, i campi mancanti prendono il default.
static func normalize_loaded_entry(raw: Dictionary) -> Dictionary:
	var params: Variant = raw.get("params", {})
	var macro: Variant = raw.get("macro", [])
	var micro: Variant = raw.get("micro", [])
	return {
		"year": int(raw.get("year", 0)),
		"day": int(raw.get("day", 0)),
		"size": String(raw.get("size", SIZE_MICRO)),
		"category": String(raw.get("category", CATEGORY_VILLAGE)),
		"key": String(raw.get("key", "")),
		"params": (params as Dictionary).duplicate(true) if params is Dictionary else {},
		"macro": [int(macro[0]), int(macro[1])] if macro is Array and (macro as Array).size() == 2 else [],
		"micro": [float(micro[0]), float(micro[1])] if micro is Array and (micro as Array).size() == 2 else [0.0, 0.0],
		"village_id": int(raw.get("village_id", -1)),
		"ref": int(raw.get("ref", -1)),
	}


# --- Avvenimenti (passo 3, 2026-12-12: tabella G/M di docs/progetto_storia_della_partita.md) ---
# Una funzione per avvenimento, chiamata con una riga dal punto in cui il fatto succede. `game_data` null = quello della
# partita in corso (GameSettings.active_game_data), per i servizi che non lo ricevono.

const POPULATION_MILESTONES: Array[int] = [25, 50, 100, 200]
# Morti raggruppate di fine anno (M5) e anno nero (G8).
const GROUPED_DEATHS_MIN := 3
const BLACK_YEAR_FRACTION := 0.10
# Decano e maestro (M6): una sola riga per anno.
const ELDER_MIN_AGE := 70
const MASTER_MIN_SKILL := 500.0
# Cause che non entrano nei conteggi di fine anno: uccisione di debug e rapimento (non è una morte vera).
const IGNORED_DEATH_CAUSES := [
	DeathTypes.DeathCause.MURDER, DeathTypes.DeathCause.KIDNAPPED, DeathTypes.DeathCause.EXILED,
	DeathTypes.DeathCause.LEFT_VILLAGE,
]


static func _data(game_data: GameData) -> GameData:
	return game_data if game_data != null else GameSettings.active_game_data


static func _building_macro(building: Building) -> Vector2i:
	return Vector2i(building.macro_x, building.macro_y)


static func _building_micro(building: Building) -> Vector2:
	return Vector2(building.micro_x + 0.5, building.micro_y + 0.5)


# G1: nasce un villaggio col suo centro.
static func on_village_founded(game_data: GameData, village: Village, center: Building, inhabitants: int) -> void:
	if village == null or center == null:
		return
	record(_data(game_data), SIZE_MACRO, CATEGORY_VILLAGE, "chronicle_village_founded", {"count": inhabitants},
		_building_macro(center), _building_micro(center), village.id)


# G13: il villaggio riceve il nome (battesimo).
static func on_village_named(game_data: GameData, village: Village) -> void:
	if village == null:
		return
	record_first(_data(game_data), "village_named:%d" % village.id, SIZE_MACRO, CATEGORY_VILLAGE, "chronicle_village_named",
		{"village": village.name}, Vector2i(-1, -1), Vector2.ZERO, village.id)


# Nome nuovo dal Gran consiglio convocato (2026-12-13): le voci passate restano col nome di allora.
static func on_village_renamed(game_data: GameData, village: Village, old_name: String) -> void:
	if village == null:
		return
	record(_data(game_data), SIZE_MACRO, CATEGORY_VILLAGE, "chronicle_village_renamed",
		{"old": old_name, "village": village.name}, Vector2i(-1, -1), Vector2.ZERO, village.id)


# G2: idea completata (pensata, regalata o comprata dal mercante).
static func on_idea_completed(game_data: GameData, idea_id: String) -> void:
	var idea := IdeaCalculator.get_idea(idea_id)
	if idea == null:
		return
	record_first(_data(game_data), "idea:" + idea_id, SIZE_MACRO, CATEGORY_DISCOVERIES, "chronicle_idea_completed",
		{"idea": GameContext.tr_text(idea.display_name)})


# Nuova Era raggiunta (2026-12-13, EraAdvanceService): una volta per Era.
static func on_era_reached(game_data: GameData, era_name: String) -> void:
	var era_rules := EraCalculator.get_era_rules(era_name)
	if era_rules == null:
		return
	record_first(_data(game_data), "era:" + era_name, SIZE_MACRO, CATEGORY_DISCOVERIES, "chronicle_era_reached",
		{"era": GameContext.tr_text(era_rules.display_name)})


# G3: primo edificio finito di un tipo.
static func on_building_completed(game_data: GameData, building: Building) -> void:
	if building == null or building.building_type_name == "":
		return
	record_first(_data(game_data), "building:" + building.building_type_name, SIZE_MACRO, CATEGORY_VILLAGE,
		"chronicle_first_building", {"building": building.get_display_name()},
		_building_macro(building), _building_micro(building), building.village_id)


# G4 (prima elezione del villaggio, macro) e M1 (le successive, micro, col nome di chi sostituisce).
static func on_chief_elected(game_data: GameData, village: Village, chief: HumanIndividual, previous_name: String) -> void:
	var data := _data(game_data)
	if village == null or chief == null:
		return
	start_chief_term(data, village, chief)
	var params := {"chief": chief.name, "village": village.get_display_name(), "previous": previous_name}
	if record_first(data, "chief_election:%d" % village.id, SIZE_MACRO, CATEGORY_CHIEFS, "chronicle_first_chief", params,
			chief.home_macro_coords, chief.position, village.id):
		return
	var key := "chronicle_new_chief" if previous_name != "" else "chronicle_new_chief_no_previous"
	record(data, SIZE_MICRO, CATEGORY_CHIEFS, key, params, chief.home_macro_coords, chief.position, village.id)


# G10: scelta o cambio di una tradizione (`previous_option` = "" alla prima scelta).
static func on_tradition_chosen(game_data: GameData, village: Village, rules: TraditionRules, option: String,
		previous_option: String) -> void:
	if village == null or rules == null:
		return
	var params := {"tradition": GameContext.tr_text(rules.display_name),
		"option": GameContext.tr_text(rules.get_option_name(option)), "village": village.get_display_name()}
	var key := "chronicle_event_tradition_chosen"
	if previous_option != "":
		key = "chronicle_event_tradition_changed"
		params["previous"] = GameContext.tr_text(rules.get_option_name(previous_option))
	record(_data(game_data), SIZE_MACRO, CATEGORY_TRADITIONS, key, params, Vector2i(-1, -1), Vector2.ZERO, village.id)


# G11: primo rito di un tipo, a rito finito. `leader_name` chi lo guida, `deceased_name` per funerale e memoria.
static func on_rite_finished(game_data: GameData, rite_id: String, rite_name_key: String, leader_name: String,
		deceased_name: String, building: Building) -> void:
	if rite_id == "" or rite_id == "chief_election":
		return  # L'elezione la raccontano G4/M1.
	var key := "chronicle_first_rite_for" if deceased_name != "" else "chronicle_first_rite"
	var macro := _building_macro(building) if building != null else Vector2i(-1, -1)
	var micro := _building_micro(building) if building != null else Vector2.ZERO
	record_first(_data(game_data), "rite:" + rite_id, SIZE_MACRO, CATEGORY_RITES, key,
		{"rite": GameContext.tr_text(rite_name_key), "leader": leader_name, "deceased": deceased_name}, macro, micro,
		building.village_id if building != null else -1)


# G5: specie (animale o pianta) addomesticata.
static func on_species_domesticated(game_data: GameData, species: String, species_name_key: String) -> void:
	record_first(_data(game_data), "domesticated:" + species, SIZE_MACRO, CATEGORY_DISCOVERIES, "chronicle_domesticated",
		{"species": GameContext.tr_text(species_name_key)})


# G6: primo raccolto di una coltura.
static func on_crop_harvested(game_data: GameData, species: String, species_name_key: String, building: Building,
		microcell: Vector2i) -> void:
	if building == null:
		return
	record_first(_data(game_data), "harvest:" + species, SIZE_MACRO, CATEGORY_VILLAGE, "chronicle_first_harvest",
		{"crop": GameContext.tr_text(species_name_key)}, _building_macro(building),
		Vector2(microcell.x + 0.5, microcell.y + 0.5), building.village_id)


# M9: prima famiglia accolta.
static func on_family_joined(game_data: GameData, newcomers: Array, party: VisitorParty, village: Village) -> void:
	if newcomers.is_empty() or party == null:
		return
	record_first(_data(game_data), "family", SIZE_MICRO, CATEGORY_VISITS, "chronicle_first_family",
		{"count": newcomers.size(), "head": (newcomers[0] as HumanIndividual).name}, party.macro_coords, party.position,
		village.id if village != null else -1)


# Un nucleo lascia il villaggio per la coesione bassa (2026-12-12, CohesionDepartureService): in grande la prima volta,
# poi in piccolo; sul punto da cui è partito.
static func on_family_left(game_data: GameData, village: Village, head_name: String, count: int, macro: Vector2i,
		micro: Vector2) -> void:
	var data := _data(game_data)
	if data == null or village == null:
		return
	var params := {"name": head_name, "count": count, "village": village.get_display_name()}
	var key := "chronicle_family_left" if count > 1 else "chronicle_person_left"
	if record_first(data, "family_left", SIZE_MACRO, CATEGORY_VILLAGE, "chronicle_first_family_left", params, macro, micro,
			village.id):
		return
	record(data, SIZE_MICRO, CATEGORY_VILLAGE, key, params, macro, micro, village.id)


# M10: primo mercante arrivato allo Spiazzo.
static func on_merchant_arrived(game_data: GameData, party: VisitorParty) -> void:
	if party == null:
		return
	record_first(_data(game_data), "merchant", SIZE_MICRO, CATEGORY_VISITS, "chronicle_first_merchant", {},
		party.macro_coords, party.position)


# M8: un edificio prende fuoco. Gli incendi appiccati da una banda stanno già nella riga della razzia.
static func on_building_fire(game_data: GameData, building: Building, band_party_id: int) -> void:
	if building == null or band_party_id >= 0:
		return
	record(_data(game_data), SIZE_MICRO, CATEGORY_DISASTERS, "chronicle_building_fire",
		{"building": building.get_display_name()}, _building_macro(building), _building_micro(building), building.village_id)


# M6: morte del decano (il più anziano del villaggio, almeno ELDER_MIN_AGE anni) o di un maestro (il migliore del
# villaggio in una skill, almeno MASTER_MIN_SKILL). Al massimo una riga per anno. `individuals` = i vivi (il morto può
# esserci ancora: viene saltato).
static func on_individual_died(game_data: GameData, individual: HumanIndividual, cause: int, age_years: int,
		individuals: Array) -> void:
	var data := _data(game_data)
	if data == null or individual == null or IGNORED_DEATH_CAUSES.has(cause):
		return
	# M7: sbranato dai lupi, sempre (micro).
	if cause == DeathTypes.DeathCause.KILLED_BY_WOLF:
		record(data, SIZE_MICRO, CATEGORY_PEOPLE, "chronicle_wolf_killed", {"name": individual.name, "age": age_years},
			individual.home_macro_coords, individual.position,
			individual.village_ref.id if individual.village_ref != null else -1)
	if is_first_done(data, "notable_death:%d" % data.year):
		return
	var village := individual.village_ref
	var peers: Array[HumanIndividual] = []
	for other in individuals:
		if other is HumanIndividual and other != individual and (other as HumanIndividual).village_ref == village:
			peers.append(other)
	var today := data.get_absolute_day()
	var key := ""
	var params := {"name": individual.name, "age": age_years}
	if age_years >= ELDER_MIN_AGE:
		key = "chronicle_elder_died"
		for other in peers:
			if other.get_age_years(today) > age_years:
				key = ""
				break
	if key == "":
		for skill_name in individual.get_skill_property_names():
			var value := float(individual.get(skill_name))
			if value < MASTER_MIN_SKILL:
				continue
			var best := true
			for other in peers:
				if float(other.get(skill_name)) > value:
					best = false
					break
			if best:
				key = "chronicle_master_died"
				params["skill"] = GameContext.tr_text(skill_name + "_label")
				params["value"] = int(value)
				break
	if key == "":
		return
	record_first(data, "notable_death:%d" % data.year, SIZE_MICRO, CATEGORY_PEOPLE, key, params,
		individual.home_macro_coords, individual.position, village.id if village != null else -1)


# M5 e G8, a fine anno (dopo il cambio d'anno: si conta l'anno appena finito). Per ogni causa con almeno
# GROUPED_DEATHS_MIN morti una riga micro, o macro (anno nero) se i morti sono almeno BLACK_YEAR_FRACTION della
# popolazione dell'anno (vivi a fine anno + morti dell'anno). Datata all'ultimo giorno dell'anno finito.
static func on_year_end(game_data: GameData, living_count: int) -> void:
	var data := _data(game_data)
	if data == null:
		return
	var ended_year := data.year - 1
	var by_cause: Dictionary = {}
	var deaths := 0
	for event in data.death_events:
		if int(event.get("year", -1)) != ended_year:
			continue
		var cause := int(event.get("cause", -1))
		if IGNORED_DEATH_CAUSES.has(cause):
			continue
		deaths += 1
		by_cause[cause] = int(by_cause.get(cause, 0)) + 1
	var population := living_count + deaths
	for cause in by_cause:
		var count := int(by_cause[cause])
		if count < GROUPED_DEATHS_MIN:
			continue
		var black := population > 0 and float(count) >= BLACK_YEAR_FRACTION * float(population)
		var cause_name := String(DeathTypes.DeathCause.find_key(cause)).to_lower()
		_append(data, ended_year, GameData.DAYS_PER_YEAR - 1, SIZE_MACRO if black else SIZE_MICRO, CATEGORY_PEOPLE,
			"chronicle_black_year" if black else "chronicle_grouped_deaths",
			{"count": count, "cause": GameContext.tr_text("death_cause_" + cause_name), "year": ended_year},
			Vector2i(-1, -1), Vector2.ZERO, -1, -1)


# G7: traguardi di popolazione (tutto il popolo), controllati ogni giorno.
static func check_population(game_data: GameData, living_count: int) -> void:
	var data := _data(game_data)
	if data == null:
		return
	for milestone in POPULATION_MILESTONES:
		if living_count >= milestone:
			record_first(data, "population:%d" % milestone, SIZE_MACRO, CATEGORY_VILLAGE, "chronicle_population",
				{"count": milestone})


# --- Mandati dei capi (scheda Capi villaggio, 2026-12-12) ---

# Inizio del mandato di `chief` (dall'elezione, on_chief_elected). Un mandato ancora aperto dello stesso villaggio si
# chiude oggi (non dovrebbe succedere: il capo precedente se ne va prima dell'elezione).
static func start_chief_term(game_data: GameData, village: Village, chief: HumanIndividual) -> void:
	var data := _data(game_data)
	if data == null or village == null or chief == null:
		return
	var open_term := _open_term(data, village.id)
	if not open_term.is_empty():
		_close_term(data, open_term, -1)
	data.chief_terms.append({
		"village_id": village.id, "chief_id": chief.id, "name": chief.name,
		"start_year": data.year, "start_day": data.current_day, "end_year": -1, "end_day": -1, "end_cause": -1,
	})


# Fine del mandato: il capo non è più tra gli abitanti (morto o rapito). `cause` = DeathTypes.DeathCause, -1 sconosciuta.
static func end_chief_term(game_data: GameData, village: Village, chief_id: int, cause: int) -> void:
	var data := _data(game_data)
	if data == null or village == null:
		return
	var open_term := _open_term(data, village.id)
	if not open_term.is_empty() and int(open_term.get("chief_id", -1)) == chief_id:
		_close_term(data, open_term, cause)


# Fine del mandato senza morte (2026-12-13, ChiefHutLossService passo 3): Capanna del capo non ricostruita in tempo.
const TERM_END_NO_HUT: int = -2


static func _open_term(data: GameData, village_id: int) -> Dictionary:
	for i in range(data.chief_terms.size() - 1, -1, -1):
		var term: Dictionary = data.chief_terms[i]
		if int(term.get("village_id", -1)) == village_id and int(term.get("end_year", -1)) < 0:
			return term
	return {}


static func _close_term(data: GameData, term: Dictionary, cause: int) -> void:
	term["end_year"] = data.year
	term["end_day"] = data.current_day
	term["end_cause"] = cause


# Mandati di `village_id`, dal più recente.
static func list_chief_terms(game_data: GameData, village_id: int) -> Array:
	var result: Array = []
	var data := _data(game_data)
	if data == null:
		return result
	for i in range(data.chief_terms.size() - 1, -1, -1):
		if int((data.chief_terms[i] as Dictionary).get("village_id", -1)) == village_id:
			result.append(data.chief_terms[i])
	return result


static func normalize_loaded_term(raw: Dictionary) -> Dictionary:
	return {
		"village_id": int(raw.get("village_id", -1)), "chief_id": int(raw.get("chief_id", -1)),
		"name": String(raw.get("name", "")),
		"start_year": int(raw.get("start_year", 0)), "start_day": int(raw.get("start_day", 0)),
		"end_year": int(raw.get("end_year", -1)), "end_day": int(raw.get("end_day", -1)),
		"end_cause": int(raw.get("end_cause", -1)),
	}
