class_name StrategicHintService
extends RefCounted

# Consigli strategici (2026-11-27, richiesta utente): avvisi non bloccanti che spiegano al giocatore un problema del
# villaggio e cosa può fare (StrategicHintPanel, in alto a sinistra). Servizio senza stato: regole dalla cartella dati
# (StrategicHintRules, stesso schema di RiteService.list_rules), stato in GameData (salvato):
#   - last_thought_day: giorno assoluto dell'ultimo pensiero depositato (note_thought_deposited); -1 = non ancora
#     contato (partita nuova o salvataggio vecchio): il conteggio parte dal primo giro giornaliero;
#   - strategic_hint_last_shown: id -> giorno dell'ultimo avviso (attesa repeat_days).
# Si spengono tutti insieme dall'opzione UserOptions.show_strategic_hints (niente spegnimento del singolo consiglio).
# Giro una volta al giorno da GameSimulation.tick_day; il riquadro lo mostra GameScene (GameEffects.strategic_hints).
# Un nuovo consiglio: un .tres in DATA_DIR e un ramo in build_hint con la sua condizione.

const DATA_DIR := "res://gameplay/advice/data/"
const NO_TIME_TO_THINK_ID := "no_time_to_think"
# Suggerimento della lezione sostituito da quello della costruzione se non c'è un Ceppo dell'insegnamento utilizzabile.
const TIP_LESSON_KEY := "advice_no_time_to_think_tip_lesson"
const TIP_BUILD_STUMP_KEY := "advice_no_time_to_think_tip_build_stump"
const TEACHING_STUMP_TYPE := "teaching_stump"
# "Tettoia delle gabbie piena" (2026-12-02, richiesta utente): avviso prima della stagione delle nascite.
const CAGE_SHELTER_FULL_ID := "cage_shelter_full"
# Giorni prima del primo giorno della stagione delle nascite in cui l'avviso può uscire.
const CAGE_SHELTER_WARNING_DAYS := 30
# Posti liberi al massimo perché la tettoia conti come piena.
const CAGE_SHELTER_MAX_FREE_PLACES := 3

# "Attrezzi tutti in prestito" (2026-12-03, richiesta utente — Ux fermo al focolare senza coltello, 5 coltelli contati in
# Gestione scorte ma tutti nelle cinture di chi fa la corda di fila).
const TOOLS_ALL_BORROWED_ID := "tools_all_borrowed"
# "Attrezzi senza posto" (2026-12-05, richiesta utente — save test3d: archi, lance, asce, picconi e il bastone da scavo
# nelle cinture da mesi perché l'unico deposito con gli Attrezzi aveva i 9 riquadri occupati da altri tipi).
const TOOLS_NO_STORAGE_ID := "tools_no_storage"

# "Le piante selvatiche non cambiano da sole" (2026-12-05, richiesta utente): dopo Addomesticazione delle piante, promemoria
# finché non c'è un orto con una pianta selvatica in coltivazione. Seconda frase e suggerimento secondo il caso.
const WILD_PLANTS_IDLE_ID := "wild_plants_idle"
const PLANT_DOMESTICATION_IDEA_ID := "plant_domestication"
const WILD_PLANTS_NO_GARDEN_KEY := "advice_wild_plants_idle_no_garden"
const WILD_PLANTS_NO_SEEDS_KEY := "advice_wild_plants_idle_no_seeds"
const WILD_PLANTS_IDLE_GARDEN_KEY := "advice_wild_plants_idle_idle_garden"
const WILD_PLANTS_TIP_BUILD_KEY := "advice_wild_plants_idle_tip_build"
const WILD_PLANTS_TIP_GATHER_KEY := "advice_wild_plants_idle_tip_gather"
const WILD_PLANTS_TIP_SOW_KEY := "advice_wild_plants_idle_tip_sow"
# Semi mancanti e dove trovarli (2026-12-10).
const WILD_PLANTS_MISSING_SEEDS_KEY := "advice_wild_plants_idle_missing_seeds"
const WILD_PLANTS_WHERE_GRASS_KEY := "advice_wild_plants_idle_where_grass"
const WILD_PLANTS_WHERE_PIT_KEY := "advice_wild_plants_idle_where_pit"
const WILD_PLANTS_KEEP_ASIDE_KEY := "advice_wild_plants_idle_keep_aside"
const WILD_PLANTS_KEEP_SEEDS_KEY := "advice_wild_plants_idle_keep_seeds"
# "Animali domestici senza casa" (2026-12-05, richiesta utente): specie piccola addomesticata con animali ancora nella
# tettoia delle gabbie e nessun edificio d'allevamento della specie (DomesticTransferService: senza posto i piccoli
# domestici si macellano appena nati).
const HOMELESS_ANIMALS_ID := "homeless_domestic_animals"
const ANIMAL_HUSBANDRY_IDEA_ID := "animal_husbandry"
const HOMELESS_SPECIES_KEY_PREFIX := "advice_homeless_domestic_animals_species_"
const HOMELESS_TIP_BUILD_KEY_PREFIX := "advice_homeless_domestic_animals_tip_build_"
# "Rifiuti senza Fossa" (2026-12-07, richiesta utente): mucchi di Rifiuti del villaggio con detriti e nessuna Fossa aperta
# con posto dove sgomberarli. Seconda frase e suggerimenti secondo il caso (nessuna Fossa / Fosse piene o chiuse).
const WASTE_NO_PIT_ID := "waste_no_pit"
const WASTE_NONE_KEY := "advice_waste_no_pit_none"
const WASTE_FULL_KEY := "advice_waste_no_pit_full"
const WASTE_TIP_BUILD_ANOTHER_KEY := "advice_waste_no_pit_tip_build_another"
const WASTE_TIP_REOPEN_KEY := "advice_waste_no_pit_tip_reopen"
# "Allevamento senza cucciolate" (2026-12-10, richiesta utente): specie piccola addomesticata con il suo edificio
# d'allevamento finito, senza una coppia (maschio + femmina, anche giovani, nello stesso edificio) né lì né in una tettoia
# delle gabbie: nei BREEDING_NO_PAIR_WARNING_DAYS prima della stagione delle nascite, una volta l'anno (repeat_days 330).
const BREEDING_NO_PAIR_ID := "breeding_no_pair"
const BREEDING_NO_PAIR_WARNING_DAYS := 60
const BREEDING_NO_PAIR_KEY_PREFIX := "advice_breeding_no_pair_"
# "Specie da addomesticare ferme" (2026-12-12, richiesta utente — galline catturabili ma nessuno ci prova): specie con
# l'idea richiesta, non ancora addomesticata, catturabile viva con le idee note, e nessun edificio che la faccia avanzare.
const CAPTURABLE_IDLE_ID := "capturable_species_idle"
const CAPTURABLE_TIP_PREFIX := "advice_capturable_species_idle_tip_"
# "Cibo senza zone di raccolta" (2026-12-12, richiesta utente: il WM non ordinava raccolte e non si capiva perché).
const FOOD_NO_ZONE_ID := "food_no_gather_zone"
# "Veglia a rischio" e "Cerchio fermo" (2026-12-12, richiesta utente — veglia saltata, passo 2c.2): la penalità della veglia
# saltata vale solo per le stagioni spuntate, quindi il primo avvisa in tempo chi ha spuntato ma non potrà farla (e gli dice
# che può togliere la spunta), il secondo invita chi non spunta mai ma potrebbe farla.
const STAR_VIGIL_AT_RISK_ID := "star_vigil_at_risk"
# Giorni prima dell'annuncio della veglia (StarVigilRiteRules.convocation_days_before) in cui l'avviso può uscire.
const STAR_VIGIL_AT_RISK_WINDOW_DAYS := 15
const STAR_VIGIL_AT_RISK_NO_GUIDE_KEY := "advice_star_vigil_at_risk_no_guide"
const STAR_VIGIL_AT_RISK_NOBODY_KEY := "advice_star_vigil_at_risk_no_guide_nobody"
const STAR_VIGIL_AT_RISK_FEW_ADULTS_KEY := "advice_star_vigil_at_risk_few_adults"
const STAR_VIGIL_AT_RISK_TIP_RITUAL_KEY := "advice_star_vigil_at_risk_tip_ritual"
const STAR_VIGIL_IDLE_ID := "star_vigil_idle"
const CHIEF_HUT_LOST_ID := "chief_hut_lost"
# "Banda pagata di nuovo" (2026-12-13, richiesta utente — razzia non sempre comprabile, passo 3b): una banda pagata almeno
# due volte ha il ritorno fissato (BandReturnService): tornerà ancora e chiederà di più.
const BAND_PAID_AGAIN_ID := "band_paid_again"
const FOOD_NO_ZONE_TIP_DRAW_KEY := "advice_food_no_gather_zone_tip_draw"
const FOOD_NO_ZONE_TIP_EMPTY_KEY := "advice_food_no_gather_zone_tip_empty"
const FOOD_NO_ZONE_TIP_WINTER_KEY := "advice_food_no_gather_zone_tip_winter"
const FOOD_NO_ZONE_TIP_OTHER_KEY := "advice_food_no_gather_zone_tip_other"

const SEASON_KEYS := {
	GameTypes.Season.WINTER: "season_winter", GameTypes.Season.SPRING: "season_spring",
	GameTypes.Season.SUMMER: "season_summer", GameTypes.Season.AUTUMN: "season_autumn",
}

static var _rules_cache: Array[StrategicHintRules] = []
static var _rules_loaded: bool = false


static func list_rules() -> Array[StrategicHintRules]:
	if _rules_loaded:
		return _rules_cache
	_rules_loaded = true
	_rules_cache.clear()
	var dir := DirAccess.open(DATA_DIR)
	if dir == null:
		push_warning("StrategicHintService: cartella %s non trovata." % DATA_DIR)
		return _rules_cache
	for file_name in dir.get_files():
		# Nei progetti esportati le risorse testuali possono comparire come "*.tres.remap".
		var resource_file := String(file_name).trim_suffix(".remap")
		if resource_file.get_extension() != "tres":
			continue
		var rules := load(DATA_DIR + resource_file) as StrategicHintRules
		if rules == null or rules.id == "":
			push_error("StrategicHintService: %s non è uno StrategicHintRules valido." % resource_file)
			continue
		_rules_cache.append(rules)
	return _rules_cache


static func get_rules(hint_id: String) -> StrategicHintRules:
	for rules in list_rules():
		if rules.id == hint_id:
			return rules
	return null


# Pensiero depositato (IdeaProgressService.add_thoughts): il conteggio dei giorni senza pensieri riparte.
static func note_thought_deposited(game_data: GameData) -> void:
	if game_data != null:
		game_data.last_thought_day = game_data.get_absolute_day()


# Giro giornaliero (GameSimulation.tick_day): ogni consiglio fuori dall'attesa e con la sua condizione vera
# va nel riquadro.
static func check_daily(ctx: GameContext, effects: GameEffects) -> void:
	if ctx.game_data == null:
		return
	var today := ctx.game_data.get_absolute_day()
	if ctx.game_data.last_thought_day < 0:
		ctx.game_data.last_thought_day = today
	if not UserOptions.show_strategic_hints:
		_capturable_log(ctx.game_data, "consigli spenti nelle opzioni")
		return
	if get_rules(CAPTURABLE_IDLE_ID) == null:
		_capturable_log(ctx.game_data, "file %s.tres non caricato" % CAPTURABLE_IDLE_ID)
	for rules in list_rules():
		var last_shown := ctx.game_data.strategic_hint_last_shown
		if last_shown.has(rules.id) and today - int(last_shown[rules.id]) < rules.repeat_days:
			if rules.id == CAPTURABLE_IDLE_ID:
				_capturable_log(ctx.game_data, "in attesa: esce fra %d giorni (giorno assoluto %d)" % [
					rules.repeat_days - (today - int(last_shown[rules.id])), int(last_shown[rules.id]) + rules.repeat_days])
			continue
		var hint := build_hint(rules, ctx, false)
		if hint.is_empty():
			continue
		last_shown[rules.id] = today
		effects.show_strategic_hint(hint)


# Contenuto del consiglio ({} se la condizione non vale): {"id", "title", "paragraphs": Array[String],
# "tips": Array[String], "visible_seconds"}, testi già tradotti. `force`: salta la condizione (per una prova).
static func build_hint(rules: StrategicHintRules, ctx: GameContext, force: bool) -> Dictionary:
	if rules == null or ctx == null or ctx.game_data == null:
		return {}
	match rules.id:
		NO_TIME_TO_THINK_ID:
			return _build_no_time_to_think(rules, ctx, force)
		CAGE_SHELTER_FULL_ID:
			return _build_cage_shelter_full(rules, ctx, force)
		TOOLS_ALL_BORROWED_ID:
			return _build_tools_all_borrowed(rules, ctx, force)
		TOOLS_NO_STORAGE_ID:
			return _build_tools_no_storage(rules, ctx, force)
		WILD_PLANTS_IDLE_ID:
			return _build_wild_plants_idle(rules, ctx, force)
		HOMELESS_ANIMALS_ID:
			return _build_homeless_domestic_animals(rules, ctx, force)
		WASTE_NO_PIT_ID:
			return _build_waste_no_pit(rules, ctx, force)
		BREEDING_NO_PAIR_ID:
			return _build_breeding_no_pair(rules, ctx, force)
		CAPTURABLE_IDLE_ID:
			return _build_capturable_species_idle(rules, ctx, force)
		FOOD_NO_ZONE_ID:
			return _build_food_no_gather_zone(rules, ctx, force)
		STAR_VIGIL_AT_RISK_ID:
			return _build_star_vigil_at_risk(rules, ctx, force)
		STAR_VIGIL_IDLE_ID:
			return _build_star_vigil_idle(rules, ctx, force)
		CHIEF_HUT_LOST_ID:
			return _build_chief_hut_lost(rules, ctx, force)
		BAND_PAID_AGAIN_ID:
			return _build_band_paid_again(rules, ctx, force)
	return {}


# "Banda pagata di nuovo": c'è un ritorno fissato di una banda già pagata almeno due volte (BandReturnService.PARAM_RETURN,
# "rewarded" >= 2). Col nome della banda; si ripete al più ogni repeat_days (meno del ritorno più vicino, 180 giorni).
static func _build_band_paid_again(rules: StrategicHintRules, ctx: GameContext, force: bool) -> Dictionary:
	var name_key := ""
	for scheduled in ctx.game_data.scheduled_random_events:
		if String((scheduled as Dictionary).get("id", "")) != BandReturnService.EVENT_ID:
			continue
		var returning := BandReturnService.return_params((scheduled as Dictionary).get("params", {}))
		if int(returning.get("rewarded", 0)) >= 2:
			name_key = String(returning.get("name", ""))
			break
	if name_key == "" and not force:
		return {}
	var tips: Array[String] = []
	for tip_key in rules.tip_keys:
		tips.append(TranslationServer.translate(tip_key))
	return _hint_dict(rules, {"name": TranslationServer.translate(name_key) if name_key != "" else "?"}, tips)


# "Capanna del capo da ricostruire" (2026-12-13, ChiefHutLossService): i giorni rimasti prima di restare senza capo.
static func _build_chief_hut_lost(rules: StrategicHintRules, ctx: GameContext, force: bool) -> Dictionary:
	var village := RallyService.player_village()
	if not force and not ChiefHutLossService.is_lost(village):
		return {}
	var left := ChiefHutLossService.days_left(village, ctx.game_data.get_absolute_day()) if village != null \
		else ChiefHutLossService.REBUILD_DAYS
	var tips: Array[String] = []
	for tip_key in rules.tip_keys:
		tips.append(TranslationServer.translate(tip_key))
	return _hint_dict(rules, {"days": maxi(left, 0)}, tips)


# "Cibo senza zone di raccolta" (2026-12-12, richiesta utente): con i giorni di autonomia impostati, le calorie in deposito
# (scorte del villaggio, come il WM) sotto l'obiettivo e l'ordine "Raccogli tutto il cibo" bloccato (stesso controllo del
# WM, WarehouseManagerService.order_blocked_reason). Suggerimento a cascata: nessuna zona di raccolta disegnata -> disegnala;
# zone senza cibo -> allargale o un altro bosco (d'inverno: caccia, pesca, scorte); altro motivo (attrezzi…) -> il motivo.
static func _build_food_no_gather_zone(rules: StrategicHintRules, ctx: GameContext, force: bool) -> Dictionary:
	var game_data := ctx.game_data
	var days := game_data.stock_min_food_days
	var daily := WarehouseManagerService.village_daily_calorie_need(ctx)
	var stock_kcal := VillageStockService.get_food_calories(VillageStockService.get_village_stock(ctx.world))
	var extra := {
		StockRequestService.ORDER_KEY: StockRequestService.FOOD_DAYS_ORDER_KEY,
		"criterion_kind": PickUpAction.CriterionKind.CATEGORY,
		"criterion_category": SecondaryResourceTypes.Category.FOOD, "resource_name": "",
	}
	var reason := WarehouseManagerService.order_blocked_reason(ctx, DrawerOrderService.TYPE_GATHER, extra)
	if not force:
		if days <= 0 or daily <= 0.0 or reason == "":
			return {}
		if stock_kcal >= WarehouseManagerService.food_days_target_calories(ctx, days):
			return {}
	var days_left := stock_kcal / daily if daily > 0.0 else 0.0
	var hint := _hint_dict(rules, {"days": "%.1f" % days_left, "target": maxi(days, 1)}, [] as Array[String])
	var tips: Array[String] = []
	if reason != "" and reason != GameContext.tr_text("drawer_cut_no_valid_zone"):
		tips.append(TranslationServer.translate(FOOD_NO_ZONE_TIP_OTHER_KEY).format({"reason": reason}))
	elif DrawerOrderService.zone_areas(game_data, DrawerOrderService.TYPE_GATHER).is_empty():
		tips.append(TranslationServer.translate(FOOD_NO_ZONE_TIP_DRAW_KEY))
	else:
		tips.append(TranslationServer.translate(FOOD_NO_ZONE_TIP_EMPTY_KEY))
		if int(SeasonCalculator.get_season_for_day(game_data.current_day)) == GameTypes.Season.WINTER:
			tips.append(TranslationServer.translate(FOOD_NO_ZONE_TIP_WINTER_KEY))
	hint["tips"] = tips
	return hint


# "Specie da addomesticare ferme": verifica a cascata per specie (2026-12-12, richiesta utente):
#   1) idea sbloccata, specie non ancora addomesticata e catturabile viva con le idee note (_live_trap_for: i grossi senza
#      Trappole avanzate restano fuori; il cane, senza idea richiesta, ha la sua strada)? no -> niente consiglio;
#   2) c'è un edificio (tettoia delle gabbie, recinto di addomesticazione) che può accoglierla? no -> consiglio;
#   3) ci sono le trappole che la catturano (piazzate o volute in una zona)? no -> consiglio.
# Suggerimento (_capturable_missing_tip): per specie il pezzo che manca, senza doppioni. Il primo avviso trigger_days dopo
# che la condizione vale (come wild_plants_idle), poi repeat_days.
static func _build_capturable_species_idle(rules: StrategicHintRules, ctx: GameContext, force: bool) -> Dictionary:
	var game_data := ctx.game_data
	var entries: Array[Dictionary] = []
	for species in DomesticAnimalCalculator.list_species():
		var animal_rules := DomesticAnimalCalculator.get_rules(species)
		if animal_rules == null or animal_rules.required_idea_id == "" or not _idea_known(ctx, animal_rules.required_idea_id):
			continue
		if DomesticAnimalService.is_domesticated(game_data, species):
			continue
		var trap_name := _live_trap_for(ctx, animal_rules.wild_species_name)
		if trap_name == "":
			if not force:
				_capturable_log(game_data, "%s: non catturabile con le idee note" % species)
			continue
		var tip := _capturable_missing_tip(ctx, species, KeptAnimalService.species_display_name(species, true), trap_name)
		if not force:
			_capturable_log(game_data, "%s (%s): %s" % [species, trap_name, "niente manca" if tip == "" else tip])
		if tip != "":
			entries.append({"species": species, "tip": tip})
	if not force:
		if entries.is_empty():
			return {}
		var last_shown := game_data.strategic_hint_last_shown
		if not last_shown.has(rules.id):
			last_shown[rules.id] = game_data.get_absolute_day() - rules.repeat_days + rules.trigger_days
			_capturable_log(game_data, "condizione vera la prima volta: avviso fra %d giorni" % rules.trigger_days)
			return {}
		_capturable_log(game_data, "AVVISO MOSTRATO")
	if entries.is_empty():
		var sample_name := KeptAnimalService.species_display_name("chicken", true)
		entries.append({"species": "chicken", "tip": _capturable_missing_tip(ctx, "chicken", sample_name, "drop_basket", true)})
	var names: Array[String] = []
	var tips: Array[String] = []
	for entry in entries:
		var species := String(entry["species"])
		var wild_name := KeptAnimalService.species_display_name(species, true)
		names.append(wild_name if names.is_empty() else wild_name.to_lower())
		var tip := String(entry["tip"])
		if tip != "" and not tips.has(tip):
			tips.append(tip)
	return _hint_dict(rules, {"species": _join_names(names)}, tips)


static func _capturable_log(game_data: GameData, text: String) -> void:
	if DebugLogging.ENABLED and DebugLogging.SHOW_CAPTURABLE_HINT_LOGS:
		print("[CONSIGLIO ANIMALI] anno=%d giorno=%d %s" % [game_data.year, game_data.current_day, text])


static func _idea_known(ctx: GameContext, idea_id: String) -> bool:
	return idea_id == "" or (ctx.folk != null and ctx.folk.completed_ideas.has(idea_id))


# Prima trappola a cattura viva che prende `wild_species` (trap_prey_weights, o le prede delle mandrie per l'imbuto) con
# tutte le idee note: la sua, quella dell'edificio dove si fabbrica e quella dell'edificio dove si tiene. "" se nessuna.
static func _live_trap_for(ctx: GameContext, wild_species: String) -> String:
	for trap_name in TrapService.list_trap_names():
		var trap_rules := TrapService.get_rules(trap_name)
		if not TrapService.is_live_catch(trap_rules) or not _idea_known(ctx, trap_rules.required_idea_id):
			continue
		var catches := trap_rules.trap_prey_weights.has(wild_species) if not trap_rules.trap_prey_weights.is_empty() \
				else TrapService.prey_species(trap_rules).has(wild_species)
		if not catches:
			continue
		var keeper := BuildingCalculator.get_building_rules(TrapService.live_building_type_for(trap_rules))
		if keeper != null and not _idea_known(ctx, keeper.required_idea_id):
			continue
		var workstation_known := trap_rules.recipe_workstation_types.is_empty()
		for type_name in trap_rules.recipe_workstation_types:
			var workstation := BuildingCalculator.get_building_rules(type_name)
			if workstation != null and _idea_known(ctx, workstation.required_idea_id):
				workstation_known = true
				break
		if workstation_known:
			return trap_name
	return ""


# Una trappola `trap_name` è già piazzata, o è voluta (numero > 0) in una zona: la cattura è avviata.
static func _live_trap_active(game_data: GameData, trap_name: String) -> bool:
	for trap in game_data.placed_traps:
		if trap != null and trap.trap_name == trap_name:
			return true
	for area in game_data.work_areas:
		if TrapService.target_for(game_data, area, trap_name) > 0:
			return true
	return false


# Passi 2 e 3 della cascata: il pezzo che manca per catturare `species` con `trap_name`, "" se non manca niente.
# 2) edificio che la accoglie: nessuno del tipo -> costruiscilo; ci sono ma su Nessuna/altra specie/occupati -> sceglila o
# costruiscine un altro. 3) trappole piazzate o volute: senza, secondo il caso: edificio dove si fabbricano, trappole nei
# depositi, zona con il lavoro della trappola, numero nella zona. `force`: salta il passo 3 (anteprima di prova).
static func _capturable_missing_tip(ctx: GameContext, species: String, wild_name: String, trap_name: String,
		force: bool = false) -> String:
	var trap_rules := TrapService.get_rules(trap_name)
	var keeper_type := TrapService.live_building_type_for(trap_rules)
	var keeper_rules := BuildingCalculator.get_building_rules(keeper_type)
	var params := {
		"species": wild_name,
		"trap": IconRegistry.get_resource_display_name(trap_name),
		"building": TranslationServer.translate(keeper_rules.building_name) if keeper_rules != null else keeper_type,
		"job": TranslationServer.translate("work_area_job_" + trap_rules.trap_zone_job),
	}
	if not _has_keeper_for(ctx, keeper_type, species):
		if not _has_building_of_type(ctx.world, keeper_type):
			return TranslationServer.translate(CAPTURABLE_TIP_PREFIX + "build_keeper").format(params)
		return TranslationServer.translate(CAPTURABLE_TIP_PREFIX + "keeper_busy").format(params)
	if _live_trap_active(ctx.game_data, trap_name) and not force:
		return ""
	if not _stored_anywhere(ctx.world, trap_name):
		for type_name in trap_rules.recipe_workstation_types:
			if _has_building_of_type(ctx.world, type_name):
				return TranslationServer.translate(CAPTURABLE_TIP_PREFIX + "make_traps").format(params)
		var workstation := BuildingCalculator.get_building_rules(trap_rules.recipe_workstation_types[0]) \
				if not trap_rules.recipe_workstation_types.is_empty() else null
		params["workstation"] = TranslationServer.translate(workstation.building_name) if workstation != null else ""
		return TranslationServer.translate(CAPTURABLE_TIP_PREFIX + "build_workstation").format(params)
	for area in ctx.game_data.work_areas:
		if area != null and area.enabled_jobs.has(trap_rules.trap_zone_job):
			return TranslationServer.translate(CAPTURABLE_TIP_PREFIX + "set_number").format(params)
	return TranslationServer.translate(CAPTURABLE_TIP_PREFIX + "make_zone").format(params)


# Un edificio `keeper_type` non demolito che può prendere `species`: non su Nessuna, specie scelta Qualunque o la sua, e
# vuoto o già con la sua specie.
static func _has_keeper_for(ctx: GameContext, keeper_type: String, species: String) -> bool:
	if ctx.world == null:
		return false
	for building in ctx.world.buildings:
		if building == null or building.is_demolished or building.building_type_name != keeper_type:
			continue
		if KeptAnimalService.accepts_none(building):
			continue
		var chosen := KeptAnimalService.chosen_species(building)
		var current := KeptAnimalService.current_species(ctx.game_data, building)
		if (chosen == "" or chosen == species) and (current == "" or current == species):
			return true
	return false


# "Allevamento senza cucciolate": per ogni edificio d'allevamento a specie fissa (conigliera, pollaio) con la specie
# addomesticata e almeno un edificio finito, nessuna coppia della specie in quegli edifici né in una tettoia delle gabbie, e
# la stagione delle nascite fra 1 e BREEDING_NO_PAIR_WARNING_DAYS giorni. Frase secondo il caso: edifici vuoti, manca il
# maschio, manca la femmina, maschi e femmine in edifici diversi, maschi o femmine ancora giovani il giorno delle nascite
# (2026-12-13: contano solo gli adulti a quel giorno; giorno dalle cucciolate multiple, days_until_next_birth), maschi o
# femmine che quel giorno saranno vecchi (2026-12-14). Testi per specie (suffisso species_name), "other" generico.
static func _build_breeding_no_pair(rules: StrategicHintRules, ctx: GameContext, force: bool) -> Dictionary:
	var game_data := ctx.game_data
	var entries: Array[Dictionary] = []
	for type_name in BuildingCalculator.list_building_type_names():
		var building_rules := BuildingCalculator.get_building_rules(type_name)
		if building_rules == null or building_rules.animal_capacity <= 0 or building_rules.required_domesticated_species == "":
			continue
		var species := building_rules.required_domesticated_species
		if not DomesticAnimalService.is_domesticated(game_data, species) or ctx.world == null:
			continue
		var wild_rules := DomesticAnimalCalculator.get_wild_rules(species)
		if wild_rules == null:
			continue
		var domestic_rules := DomesticAnimalCalculator.get_rules(species)
		var days_left := DomesticAnimalLifeService.days_until_next_birth(domestic_rules, wild_rules, game_data.current_day)
		if days_left <= 0 or days_left > BREEDING_NO_PAIR_WARNING_DAYS:
			continue
		# Contano solo gli animali adulti il giorno delle nascite (2026-12-13, richiesta utente); i giovani che non lo
		# saranno ancora danno i casi young_male / young_female.
		var birth_day := game_data.get_absolute_day() + days_left
		var has_building := false
		var any_male := false
		var any_female := false
		var young_male := false
		var young_female := false
		var old_male := false
		var old_female := false
		var has_pair := false
		for building in ctx.world.buildings:
			if building == null or building.rules == null or building.is_demolished:
				continue
			var is_own := building.building_type_name == type_name and building.is_complete
			var is_cage_shelter := building.rules.animal_capacity > 0 and not building.rules.keeps_big_animals \
					and not KeptAnimalService.is_breeding(building)
			if not is_own and not is_cage_shelter:
				continue
			has_building = has_building or is_own
			var males := 0
			var females := 0
			var young_males := 0
			var young_females := 0
			var old_males := 0
			var old_females := 0
			for animal in DomesticAnimalService.get_kept_animals(game_data, building.id):
				if animal.species != species or animal.slaughter_requested:
					continue
				# Vecchi a parte dai giovani (2026-12-14): chi invecchia prima delle nascite dà i casi old_male / old_female.
				var band_then := animal.get_age_band(birth_day, wild_rules)
				if animal.is_male:
					if band_then == GameTypes.AgeBand.ADULT:
						males += 1
					elif band_then == GameTypes.AgeBand.OLD:
						old_males += 1
					else:
						young_males += 1
				elif band_then == GameTypes.AgeBand.ADULT:
					females += 1
				elif band_then == GameTypes.AgeBand.OLD:
					old_females += 1
				else:
					young_females += 1
			if males > 0 and females > 0:
				has_pair = true
				break
			if is_own:
				any_male = any_male or males > 0
				any_female = any_female or females > 0
				young_male = young_male or young_males > 0
				young_female = young_female or young_females > 0
				old_male = old_male or old_males > 0
				old_female = old_female or old_females > 0
		if not has_building or has_pair:
			continue
		var has_male := any_male or young_male or old_male
		var has_female := any_female or young_female or old_female
		var case := "empty"
		if any_male and any_female:
			case = "split"
		elif has_male and has_female:
			if not any_male:
				case = "young_male" if young_male else "old_male"
			else:
				case = "young_female" if young_female else "old_female"
		elif has_male:
			case = "no_female"
		elif has_female:
			case = "no_male"
		entries.append({"species": species, "rules": building_rules, "case": case, "season": wild_rules.birth_season,
			"interval": domestic_rules.litter_interval_days if domestic_rules != null and domestic_rules.litters_per_year > 1 else 0})
	if entries.is_empty():
		if not force:
			return {}
		var sample := BuildingCalculator.get_building_rules("rabbit_hutch")
		entries.append({"species": "domestic_rabbit", "rules": sample, "case": "empty", "season": GameTypes.Season.SPRING})
	var hint := _hint_dict(rules, {}, [] as Array[String])
	var paragraphs: Array[String] = []
	var tips: Array[String] = []
	for entry in entries:
		var species := String(entry["species"])
		var building_rules: BuildingRules = entry["rules"]
		var params := {
			"building": TranslationServer.translate(building_rules.building_name) if building_rules != null else "",
			"species": KeptAnimalService.species_display_name(species, false),
			"wild": KeptAnimalService.species_display_name(species, true),
			"season": _season_name(int(entry["season"])),
			"interval": int(entry.get("interval", 0)),
		}
		var case_key := BREEDING_NO_PAIR_KEY_PREFIX + String(entry["case"]) + "_"
		paragraphs.append(_translate_or(case_key + species, case_key + "other", params))
		tips.append(_translate_or(BREEDING_NO_PAIR_KEY_PREFIX + "tip_capture_" + species, BREEDING_NO_PAIR_KEY_PREFIX + "tip_capture_other", params))
		# Più cucciolate all'anno (2026-12-13): il testo con l'intervallo.
		var season_key := BREEDING_NO_PAIR_KEY_PREFIX + ("tip_season_multi_" if int(params["interval"]) > 0 else "tip_season_")
		tips.append(_translate_or(season_key + species, season_key + "other", params))
	if entries.size() == 1:
		hint["title"] = TranslationServer.translate(BREEDING_NO_PAIR_KEY_PREFIX + "title_one").format({"building": _building_name_of(entries[0])})
	hint["paragraphs"] = paragraphs
	hint["tips"] = tips
	return hint


static func _building_name_of(entry: Dictionary) -> String:
	var building_rules: BuildingRules = entry["rules"]
	return TranslationServer.translate(building_rules.building_name) if building_rules != null else ""


# "Rifiuti senza Fossa": almeno un mucchio di Rifiuti del villaggio (macerie RUBBLE_ORIGIN_VILLAGE con detriti) e nessuna
# Fossa aperta con posto (WasteDisposalService.find_pit_for_debris: la stessa ricerca dello sgombero). Con una Fossa in
# costruzione niente avviso (si risolve da sé). Casi: nessuna Fossa -> costruiscila; Fosse piene o chiuse -> costruiscine
# un'altra, e riaprila se una chiusa (non in svuotamento) ha ancora posto. Ogni repeat_days (il carico dei rifiuti è mensile).
static func _build_waste_no_pit(rules: StrategicHintRules, ctx: GameContext, force: bool) -> Dictionary:
	var debris := 0
	var piles := 0
	var sample: Building = null
	var has_pit := false
	var pit_under_construction := false
	var closed_with_room := false
	if ctx.world != null:
		for building in ctx.world.buildings:
			if building == null or building.is_demolished:
				continue
			if building.is_rubble() and building.rubble_origin == Building.RUBBLE_ORIGIN_VILLAGE:
				var amount := WasteDisposalService.get_debris(building)
				if amount > 0:
					debris += amount
					piles += 1
					sample = building
			elif building.rules != null and building.rules.waste_capacity > 0:
				if not building.is_complete:
					pit_under_construction = true
					continue
				has_pit = true
				if building.waste_closed and not building.waste_emptying and building.get_waste_free_space() > 0:
					closed_with_room = true
	if not force:
		if sample == null or pit_under_construction:
			return {}
		if WasteDisposalService.find_pit_for_debris(ctx.world, sample) != null:
			return {}
	if debris <= 0:
		debris = 25
		piles = 1
	var hint := _hint_dict(rules, {"count": debris, "piles": piles}, [] as Array[String])
	var tips: Array[String] = []
	if not has_pit:
		hint["paragraphs"].append(TranslationServer.translate(WASTE_NONE_KEY))
		for tip_key in rules.tip_keys:
			tips.append(TranslationServer.translate(tip_key))
	else:
		hint["paragraphs"].append(TranslationServer.translate(WASTE_FULL_KEY))
		if closed_with_room:
			tips.append(TranslationServer.translate(WASTE_TIP_REOPEN_KEY))
		tips.append(TranslationServer.translate(WASTE_TIP_BUILD_ANOTHER_KEY))
	hint["tips"] = tips
	return hint


# "Animali domestici senza casa": per ogni edificio a specie fissa (BuildingRules.required_domesticated_species: conigliera,
# pollaio), la specie è addomesticata, ha animali in una tettoia delle gabbie (non allevamento) e non c'è nessun edificio
# di quel tipo, nemmeno in costruzione. Una frase per specie (chiave per specie, altrimenti generica), poi i piccoli
# macellati; suggerimento: senza Allevamento studiarla, con Allevamento un "Costruisci" per edificio. Ogni repeat_days.
static func _build_homeless_domestic_animals(rules: StrategicHintRules, ctx: GameContext, force: bool) -> Dictionary:
	var game_data := ctx.game_data
	var homeless: Array[Dictionary] = []
	for type_name in BuildingCalculator.list_building_type_names():
		var building_rules := BuildingCalculator.get_building_rules(type_name)
		if building_rules == null or building_rules.required_domesticated_species == "":
			continue
		var species := building_rules.required_domesticated_species
		if not DomesticAnimalService.is_domesticated(game_data, species):
			continue
		if _has_building_of_type(ctx.world, type_name) or not _has_species_in_cage_shelter(game_data, ctx.world, species):
			continue
		homeless.append({"species": species, "type_name": type_name, "rules": building_rules})
	if homeless.is_empty():
		if not force:
			return {}
		var sample := BuildingCalculator.get_building_rules("rabbit_hutch")
		homeless.append({"species": "domestic_rabbit", "type_name": "rabbit_hutch", "rules": sample})
	var hint := _hint_dict(rules, {}, [] as Array[String])
	var species_lines: Array[String] = []
	var tips: Array[String] = []
	var has_idea := ctx.folk != null and ctx.folk.completed_ideas.has(ANIMAL_HUSBANDRY_IDEA_ID)
	for entry in homeless:
		species_lines.append(_translate_or(HOMELESS_SPECIES_KEY_PREFIX + String(entry["species"]),
			HOMELESS_SPECIES_KEY_PREFIX + "other", {"species": KeptAnimalService.species_display_name(String(entry["species"]), false)}))
		if has_idea:
			var building_rules: BuildingRules = entry["rules"]
			tips.append(_translate_or(HOMELESS_TIP_BUILD_KEY_PREFIX + String(entry["type_name"]), HOMELESS_TIP_BUILD_KEY_PREFIX + "other",
				{"building": TranslationServer.translate(building_rules.building_name) if building_rules != null else ""}))
	if not has_idea:
		for tip_key in rules.tip_keys:
			tips.append(TranslationServer.translate(tip_key))
	var paragraphs: Array[String] = species_lines
	paragraphs.append_array(hint["paragraphs"])
	hint["paragraphs"] = paragraphs
	hint["tips"] = tips
	return hint


# Testo di `key` se tradotto, altrimenti quello di `fallback_key`; entrambi con `params`.
static func _translate_or(key: String, fallback_key: String, params: Dictionary) -> String:
	var text := TranslationServer.translate(key)
	if text == key:
		text = TranslationServer.translate(fallback_key)
	return text.format(params)


# Un edificio del tipo, finito o in costruzione, non demolito.
static func _has_building_of_type(world: World, type_name: String) -> bool:
	if world == null:
		return false
	for building in world.buildings:
		if building != null and building.building_type_name == type_name and not building.is_demolished:
			return true
	return false


# Animali di `species` in una tettoia delle gabbie (contenitore di animali che non è d'allevamento).
static func _has_species_in_cage_shelter(game_data: GameData, world: World, species: String) -> bool:
	if world == null:
		return false
	for building in world.buildings:
		if building == null or building.rules == null or building.rules.animal_capacity <= 0 \
				or building.rules.keeps_big_animals or KeptAnimalService.is_breeding(building):
			continue
		for animal in DomesticAnimalService.get_kept_animals(game_data, building.id):
			if animal.species == species:
				return true
	return false


# "Le piante selvatiche non cambiano da sole": idea Addomesticazione delle piante completata, almeno una specie seminabile
# non ancora domestica, e nessun orto (terreno non solo domestico, finito) che la stia coltivando: lotto seminato o con semi,
# oppure specie selvatica scelta con i suoi semi nei depositi (la semina partirà nella sua stagione). Il primo avviso
# trigger_days dopo che la condizione vale la prima volta (nessun giorno di completamento delle idee salvato: l'attesa si
# segna in strategic_hint_last_shown come se l'avviso fosse uscito repeat_days - trigger_days giorni fa), poi ogni
# repeat_days. Casi: nessun orto -> costruiscilo; orto senza semi selvatici nei depositi -> raccoglili; altrimenti una
# riga per specie con i semi: la sua stagione di semina.
# Semi mancanti (2026-12-10, richiesta utente): esce anche con un orto al lavoro se una specie selvatica non ha semi nei
# depositi né un lotto in un orto ("mancano i semi di ..."), e per ognuna di queste una riga su dove trovarla
# (_wild_seed_where_tip: erba e stagione migliore, oppure la Fossa per l'avena; "tienine da parte" se nella stagione di
# semina non si trova).
static func _build_wild_plants_idle(rules: StrategicHintRules, ctx: GameContext, force: bool) -> Dictionary:
	var game_data := ctx.game_data
	var wild_species: Array[DomesticPlantRules] = []
	for species in DomesticPlantCalculator.list_species():
		var plant := DomesticPlantCalculator.get_rules(species)
		if plant != null and TrialGardenService.can_sow(plant) and not CultivationService.is_perennial(plant) \
				and plant.harvest_resource_name != "" and not game_data.domesticated_species.has(species) \
				and not TerrainScatteredResourceService.is_resource_locked(plant.harvest_resource_name):
			# Risorsa ancora sconosciuta (2026-12-10, richiesta utente: il lino prima della Filatura) -> fuori dal consiglio.
			wild_species.append(plant)
	var with_seeds: Array[DomesticPlantRules] = []
	for plant in wild_species:
		if _stored_anywhere(ctx.world, plant.harvest_resource_name):
			with_seeds.append(plant)
	var has_garden := false
	var garden_in_use := false
	# Specie che un orto sta coltivando adesso (lotto seminato, nato, maturo o con semi): i loro semi non "mancano".
	var in_garden: Array[DomesticPlantRules] = []
	if ctx.world != null:
		for building in ctx.world.buildings:
			if not CultivationService.is_cultivated(building) or CultivationService.is_domestic_only(building) \
					or CultivationService.fixed_species(building) != "" or not building.is_complete or building.is_demolished:
				continue
			has_garden = true
			var crop := DomesticPlantCalculator.get_rules(building.crop_species)
			if crop == null or not wild_species.has(crop):
				continue
			if with_seeds.has(crop):
				garden_in_use = true
			for lot in CultivationService.lots(building):
				if lot.phase != CultivationService.Phase.EMPTY or lot.seeds > 0:
					garden_in_use = true
					if not in_garden.has(crop):
						in_garden.append(crop)
	# Semi mancanti (2026-12-10, richiesta utente): specie ancora selvatiche senza semi nei depositi e non in un orto.
	var missing: Array[DomesticPlantRules] = []
	for plant in wild_species:
		if not with_seeds.has(plant) and not in_garden.has(plant):
			missing.append(plant)
	if not force:
		if ctx.folk == null or not ctx.folk.completed_ideas.has(PLANT_DOMESTICATION_IDEA_ID):
			return {}
		# Anche con l'orto al lavoro, se mancano i semi di qualche specie (2026-12-10): prima taceva appena un orto coltivava.
		if wild_species.is_empty() or (garden_in_use and missing.is_empty()):
			return {}
		var last_shown := game_data.strategic_hint_last_shown
		if not last_shown.has(rules.id):
			last_shown[rules.id] = game_data.get_absolute_day() - rules.repeat_days + rules.trigger_days
			return {}
	if wild_species.is_empty():
		wild_species.append(DomesticPlantCalculator.get_rules("wheat"))
	var plant_names: Array[String] = []
	for plant in wild_species:
		var plant_name := TranslationServer.translate(plant.display_name)
		plant_names.append(plant_name if plant_names.is_empty() else plant_name.to_lower())
	var hint := _hint_dict(rules, {"plants": _join_names(plant_names)}, [] as Array[String])
	var tips: Array[String] = []
	if not has_garden:
		hint["paragraphs"].append(TranslationServer.translate(WILD_PLANTS_NO_GARDEN_KEY))
		tips.append(TranslationServer.translate(WILD_PLANTS_TIP_BUILD_KEY))
	elif with_seeds.is_empty() and not garden_in_use:
		hint["paragraphs"].append(TranslationServer.translate(WILD_PLANTS_NO_SEEDS_KEY))
		tips.append(TranslationServer.translate(WILD_PLANTS_TIP_GATHER_KEY))
	elif garden_in_use and not missing.is_empty():
		var missing_names: Array[String] = []
		for plant in missing:
			missing_names.append(TranslationServer.translate(plant.wild_display_name).to_lower())
		hint["paragraphs"].append(TranslationServer.translate(WILD_PLANTS_MISSING_SEEDS_KEY).format({"plants": _join_names(missing_names)}))
	else:
		hint["paragraphs"].append(TranslationServer.translate(WILD_PLANTS_IDLE_GARDEN_KEY))
		for plant in with_seeds:
			tips.append(TranslationServer.translate(WILD_PLANTS_TIP_SOW_KEY).format({
				"species": TranslationServer.translate(plant.wild_display_name),
				"season": _season_name(plant.sowing_season),
			}))
	# Dove trovare i semi che mancano (2026-12-10, richiesta utente), dai dati della risorsa selvatica.
	for plant in missing:
		var where := _wild_seed_where_tip(plant)
		if where != "":
			tips.append(where)
	# Dove si tengono da parte (2026-12-10): la spunta sulla carta della specie, solo se qualche seme mancante va nella zuppa.
	for plant in missing:
		if HomeSoupService.grain_names().has(plant.harvest_resource_name):
			tips.append(TranslationServer.translate(WILD_PLANTS_KEEP_SEEDS_KEY))
			break
	hint["tips"] = tips
	return hint


# "Segale selvatica: nell'erba, soprattutto in autunno. Si semina in primavera: tienine da parte." oppure, per una specie
# che nasce solo alla Fossa (patch_probability 0 e pit_weed_chance > 0: l'avena), la riga della Fossa. "Tienine da parte"
# solo se nella stagione di semina la risorsa non si trova (moltiplicatore 0). "" se la risorsa non ha regole.
static func _wild_seed_where_tip(plant: DomesticPlantRules) -> String:
	var seed_rules := CaloricCalculator.get_caloric_source_rules(plant.harvest_resource_name)
	if seed_rules == null:
		return ""
	var species_name := TranslationServer.translate(plant.wild_display_name)
	var multipliers := seed_rules.seasonal_availability_multiplier
	var text := ""
	if seed_rules.patch_probability <= 0.0 and seed_rules.pit_weed_chance > 0.0:
		text = TranslationServer.translate(WILD_PLANTS_WHERE_PIT_KEY).format({"species": species_name})
	else:
		var peak := 0
		for season in range(multipliers.size()):
			if multipliers[season] > multipliers[peak]:
				peak = season
		text = TranslationServer.translate(WILD_PLANTS_WHERE_GRASS_KEY).format({"species": species_name, "season": _season_name(peak)})
	var sowing := plant.sowing_season
	if sowing >= 0 and sowing < multipliers.size() and multipliers[sowing] <= 0.0:
		text += " " + TranslationServer.translate(WILD_PLANTS_KEEP_ASIDE_KEY).format({"season": _season_name(sowing)})
	return text


static func _season_name(season: int) -> String:
	return TranslationServer.translate(String(SEASON_KEYS.get(season, ""))).to_lower()


# "A, b, c e d" (l'ultima unita con la congiunzione tradotta).
static func _join_names(names: Array[String]) -> String:
	if names.size() <= 1:
		return "".join(names)
	return "%s %s %s" % [", ".join(names.slice(0, names.size() - 1)), TranslationServer.translate("advice_list_and"), names[-1]]


# "Attrezzi tutti in prestito": qualcuno è fermo su un passo per attrezzi mancanti (Action.tool_wait_result MISSING_TOOLS)
# e, per una categoria che gli manca, nei depositi non c'è nessun pezzo mentre almeno uno è in prestito nella cintura di un
# altro (WarehouseManagerService.in_use_stock, la stessa parte che Gestione scorte mostra tra parentesi). Stato del momento
# del giro giornaliero, non la foto dell'inventario. Un solo avviso: il primo che aspetta, "e altri N".
static func _build_tools_all_borrowed(rules: StrategicHintRules, ctx: GameContext, force: bool) -> Dictionary:
	var in_use := WarehouseManagerService.in_use_stock(ctx.individuals)
	var waiting_names: Array[String] = []
	var categories: Array = []
	var borrowed_names: Array[String] = []
	var borrowed_count := 0
	for member in ctx.individuals:
		var human := member as HumanIndividual
		if human == null or human.current_task == null or human.current_task.is_finished():
			continue
		var action := human.current_task.get_current_action()
		if action == null or action.tool_wait_result != ToolGateService.Result.MISSING_TOOLS:
			continue
		var blocked := false
		for category in action.tool_wait_missing_categories:
			var in_storage := false
			var borrowed_here := 0
			var tools_here: Array[String] = []
			for tool_name in ToolGateService.get_tools_covering(int(category)):
				if _stored_anywhere(ctx.world, tool_name):
					in_storage = true
					break
				var count := int(in_use.get(tool_name, 0))
				if count > 0:
					borrowed_here += count
					tools_here.append(tool_name)
			if in_storage or borrowed_here <= 0:
				continue
			blocked = true
			if not categories.has(int(category)):
				categories.append(int(category))
				borrowed_count += borrowed_here
				for tool_name in tools_here:
					var display := IconRegistry.get_resource_display_name(tool_name)
					if not borrowed_names.has(display):
						borrowed_names.append(display)
		if blocked:
			waiting_names.append(human.name)
	if waiting_names.is_empty():
		if not force:
			return {}
		var sample := ctx.individuals[0] as HumanIndividual if not ctx.individuals.is_empty() else null
		waiting_names.append(sample.name if sample != null else "?")
		categories.append(TaskTypes.ToolCategory.CUTTING)
		borrowed_count = 4
		borrowed_names.append(IconRegistry.get_resource_display_name("stone_knife"))
	var who := waiting_names[0]
	if waiting_names.size() > 1:
		who = TranslationServer.translate("advice_tools_all_borrowed_others").format({"name": who, "count": waiting_names.size() - 1})
	var tips: Array[String] = []
	for tip_key in rules.tip_keys:
		tips.append(TranslationServer.translate(tip_key))
	return _hint_dict(rules, {
		"name": who, "tools": ToolFetchService.describe_missing_categories(categories), "count": borrowed_count,
		"tool_names": ", ".join(borrowed_names),
	}, tips)


# "Attrezzi senza posto": attrezzi in prestito ancora in cintura che il riponi non saprebbe dove portare
# (ToolFetchService.borrowed_tool_destination nulla: né l'edificio da cui sono stati presi né un deposito che li accetti con
# un riquadro libero). Stato del giro giornaliero; i nomi senza doppioni, il numero contando ogni pezzo.
static func _build_tools_no_storage(rules: StrategicHintRules, ctx: GameContext, force: bool) -> Dictionary:
	var names: Array[String] = []
	var count := 0
	for member in ctx.individuals:
		var human := member as HumanIndividual
		if human == null:
			continue
		for entry in human.borrowed_tools:
			var tool_name := String(entry.get("tool_name", ""))
			if tool_name == "" or ToolFetchService.find_belt_slot_by_name(human, tool_name) == -1:
				continue
			if ToolFetchService.borrowed_tool_destination(ctx.world, human, tool_name, int(entry.get("building_id", -1))) != null:
				continue
			count += 1
			var display := IconRegistry.get_resource_display_name(tool_name)
			if not names.has(display):
				names.append(display)
	if count <= 0:
		if not force:
			return {}
		count = 3
		names.append(IconRegistry.get_resource_display_name("bow"))
		names.append(IconRegistry.get_resource_display_name("digging_stick"))
	var tips: Array[String] = []
	for tip_key in rules.tip_keys:
		tips.append(TranslationServer.translate(tip_key))
	return _hint_dict(rules, {"tool_names": _join_names(names), "count": count}, tips)


# Almeno un pezzo di `tool_name` prelevabile da un deposito (la stessa quantità che guarda il prelievo degli attrezzi).
static func _stored_anywhere(world: World, tool_name: String) -> bool:
	if world == null:
		return false
	for building in world.buildings:
		if building != null and BuildingStorageService.get_available_quantity(building, tool_name) > 0:
			return true
	return false


# "Nessuno ha tempo per pensare": nessun pensiero depositato da trigger_days giorni, con un'idea in sviluppo, un Cerchio
# dei pensieri finito (InspirationService.is_possible) e almeno min_population abitanti.
static func _build_no_time_to_think(rules: StrategicHintRules, ctx: GameContext, force: bool) -> Dictionary:
	var today := ctx.game_data.get_absolute_day()
	var days := today - ctx.game_data.last_thought_day if ctx.game_data.last_thought_day >= 0 else 0
	if not force:
		if days < rules.trigger_days:
			return {}
		if ctx.folk == null or ctx.folk.active_idea_id == "":
			return {}
		if not InspirationService.is_possible():
			return {}
		if ctx.individuals.size() < rules.min_population:
			return {}
	var has_stump := _has_usable_teaching_stump(ctx.world)
	var tips: Array[String] = []
	for tip_key in rules.tip_keys:
		var key := TIP_BUILD_STUMP_KEY if tip_key == TIP_LESSON_KEY and not has_stump else tip_key
		tips.append(TranslationServer.translate(key))
	return _hint_dict(rules, {"days": days}, tips)


# "Tettoia delle gabbie piena": una tettoia delle gabbie (non allevamento, non recinto degli animali grossi) di una specie
# non ancora addomesticata ha al massimo CAGE_SHELTER_MAX_FREE_PLACES posti liberi e mancano al più
# CAGE_SHELTER_WARNING_DAYS giorni alle prossime nascite (DomesticAnimalLifeService.days_until_next_birth): i piccoli che non ci
# stanno scappano e tolgono punti. Le tettoie con "Macella oltre" non contano (lì i piccoli entrano comunque). Un solo
# avviso per tutte le specie in quella situazione; una volta l'anno (repeat_days).
static func _build_cage_shelter_full(rules: StrategicHintRules, ctx: GameContext, force: bool) -> Dictionary:
	var game_data := ctx.game_data
	var species_names: Array[String] = []
	var min_days := -1
	if ctx.world != null:
		for building in ctx.world.buildings:
			if building == null or building.rules == null or building.rules.animal_capacity <= 0 					or building.rules.keeps_big_animals or KeptAnimalService.is_breeding(building) 					or not building.is_complete:
				continue
			var animals := DomesticAnimalService.get_kept_animals(game_data, building.id)
			if animals.is_empty():
				continue
			var species: String = animals[0].species
			if DomesticAnimalService.is_domesticated(game_data, species) 					or KeptAnimalService.has_slaughter_threshold(game_data, building, species):
				continue
			if KeptAnimalService.capacity(building) - animals.size() > CAGE_SHELTER_MAX_FREE_PLACES:
				continue
			var wild_rules := DomesticAnimalCalculator.get_wild_rules(species)
			if wild_rules == null:
				continue
			var days_left := DomesticAnimalLifeService.days_until_next_birth(DomesticAnimalCalculator.get_rules(species),
					wild_rules, game_data.current_day, true)
			if days_left <= 0 or days_left > CAGE_SHELTER_WARNING_DAYS:
				continue
			var display := KeptAnimalService.species_display_name(species, true)
			if not species_names.has(display):
				species_names.append(display)
			min_days = days_left if min_days < 0 else mini(min_days, days_left)
	if species_names.is_empty():
		if not force:
			return {}
		species_names.append(KeptAnimalService.species_display_name("domestic_rabbit", true))
		min_days = CAGE_SHELTER_WARNING_DAYS
	var tips: Array[String] = []
	for tip_key in rules.tip_keys:
		tips.append(TranslationServer.translate(tip_key))
	return _hint_dict(rules, {"species": ", ".join(species_names), "days": min_days}, tips)


# "Veglia a rischio": negli STAR_VIGIL_AT_RISK_WINDOW_DAYS prima dell'annuncio, un cerchio in servizio con la stagione in
# corso spuntata e la veglia non ancora annunciata nel villaggio, che salterebbe se fosse oggi (StarVigilService.get_blocker:
# pochi adulti o nessuna guida). Una volta per stagione (repeat_days 60). Un solo avviso, per il primo villaggio trovato.
static func _build_star_vigil_at_risk(rules: StrategicHintRules, ctx: GameContext, force: bool) -> Dictionary:
	var vigil_rules := StarVigilService.get_rules()
	if vigil_rules == null:
		return {}
	var game_data := ctx.game_data
	var days_to_vigil := StarVigilService.get_days_until_vigil(game_data)
	var days_to_announcement := days_to_vigil - vigil_rules.convocation_days_before
	var next_day := StarVigilService.get_next_vigil_day(game_data)
	var season := StarVigilService.get_current_season(game_data)
	var circle: Building = null
	var blocker := ""
	if ctx.world != null and days_to_announcement >= 0 and days_to_announcement <= STAR_VIGIL_AT_RISK_WINDOW_DAYS:
		var seen_villages := {}
		for building in ctx.world.buildings:
			if building == null or not StarVigilService.is_vigil_building(building, vigil_rules) \
					or not StarVigilService.is_season_enabled(building, season) or seen_villages.has(building.village_id):
				continue
			seen_villages[building.village_id] = true
			if building.star_vigil_announced_day == next_day or StarVigilService._village_has_announcement(ctx.world, building, next_day):
				continue
			blocker = StarVigilService.get_blocker(building, vigil_rules, ctx.individuals, game_data)
			if blocker != "":
				circle = building
				break
	if circle == null and not force:
		return {}
	if blocker == "":
		blocker = StarVigilService.BLOCKER_NO_GUIDE
	var hint := _hint_dict(rules, {"days": days_to_vigil, "season": _season_name(season)}, [])
	var paragraphs: Array[String] = hint["paragraphs"]
	var tips: Array[String] = []
	if blocker == StarVigilService.BLOCKER_FEW_ADULTS:
		paragraphs.append(TranslationServer.translate(STAR_VIGIL_AT_RISK_FEW_ADULTS_KEY).format({
			"adults": StarVigilService.count_village_adults(circle, vigil_rules, ctx.individuals, game_data) if circle != null else 0,
			"min_adults": vigil_rules.min_village_adults,
		}))
	else:
		var best: HumanIndividual = StarVigilService.best_ritual_candidate(circle, vigil_rules, ctx.individuals, game_data) \
				if circle != null else null
		if best == null:
			paragraphs.append(TranslationServer.translate(STAR_VIGIL_AT_RISK_NOBODY_KEY))
		else:
			paragraphs.append(TranslationServer.translate(STAR_VIGIL_AT_RISK_NO_GUIDE_KEY).format({
				"min_skill": int(vigil_rules.min_skill), "name": best.name, "skill": int(best.skill_ritual),
			}))
			tips.append(TranslationServer.translate(STAR_VIGIL_AT_RISK_TIP_RITUAL_KEY))
	for tip_key in rules.tip_keys:
		tips.append(TranslationServer.translate(tip_key))
	hint["paragraphs"] = paragraphs
	hint["tips"] = tips
	return hint


# "Cerchio fermo": un villaggio con un cerchio in servizio e nessuna stagione spuntata su nessuno dei suoi cerchi, che oggi
# potrebbe fare la veglia (StarVigilService.get_blocker vuoto). Una volta l'anno (repeat_days 330). {name}: chi la guiderebbe.
static func _build_star_vigil_idle(rules: StrategicHintRules, ctx: GameContext, force: bool) -> Dictionary:
	var vigil_rules := StarVigilService.get_rules()
	if vigil_rules == null:
		return {}
	var game_data := ctx.game_data
	var guide_name := ""
	if ctx.world != null:
		var villages_with_seasons := {}
		var candidates: Array[Building] = []
		for building in ctx.world.buildings:
			if building == null or not StarVigilService.is_vigil_building(building, vigil_rules):
				continue
			if not building.star_vigil_seasons.is_empty():
				villages_with_seasons[building.village_id] = true
			candidates.append(building)
		for building in candidates:
			if villages_with_seasons.has(building.village_id) \
					or StarVigilService.get_blocker(building, vigil_rules, ctx.individuals, game_data) != "":
				continue
			var guide := StarVigilService.pick_guide(building, vigil_rules, ctx.individuals, game_data)
			guide_name = guide.name if guide != null else ""
			break
	if guide_name == "":
		if not force:
			return {}
		guide_name = "?"
	var tips: Array[String] = []
	for tip_key in rules.tip_keys:
		tips.append(TranslationServer.translate(tip_key))
	return _hint_dict(rules, {"name": guide_name}, tips)


static func _hint_dict(rules: StrategicHintRules, params: Dictionary, tips: Array[String]) -> Dictionary:
	var paragraphs: Array[String] = []
	for paragraph_key in rules.paragraph_keys:
		paragraphs.append(TranslationServer.translate(paragraph_key).format(params))
	return {
		"id": rules.id, "title": TranslationServer.translate(rules.title_key), "paragraphs": paragraphs, "tips": tips,
		"visible_seconds": rules.visible_seconds,
	}


static func _has_usable_teaching_stump(world: World) -> bool:
	if world == null:
		return false
	for building in world.buildings:
		if building != null and building.building_type_name == TEACHING_STUMP_TYPE and RiteService.is_building_usable(building):
			return true
	return false
