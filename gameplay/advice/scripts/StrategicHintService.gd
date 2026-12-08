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
		return
	for rules in list_rules():
		var last_shown := ctx.game_data.strategic_hint_last_shown
		if last_shown.has(rules.id) and today - int(last_shown[rules.id]) < rules.repeat_days:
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
	return {}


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
static func _build_wild_plants_idle(rules: StrategicHintRules, ctx: GameContext, force: bool) -> Dictionary:
	var game_data := ctx.game_data
	var wild_species: Array[DomesticPlantRules] = []
	for species in DomesticPlantCalculator.list_species():
		var plant := DomesticPlantCalculator.get_rules(species)
		if plant != null and TrialGardenService.can_sow(plant) and not CultivationService.is_perennial(plant) \
				and plant.harvest_resource_name != "" and not game_data.domesticated_species.has(species):
			wild_species.append(plant)
	var with_seeds: Array[DomesticPlantRules] = []
	for plant in wild_species:
		if _stored_anywhere(ctx.world, plant.harvest_resource_name):
			with_seeds.append(plant)
	var has_garden := false
	var garden_in_use := false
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
	if not force:
		if ctx.folk == null or not ctx.folk.completed_ideas.has(PLANT_DOMESTICATION_IDEA_ID):
			return {}
		if wild_species.is_empty() or garden_in_use:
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
	elif with_seeds.is_empty():
		hint["paragraphs"].append(TranslationServer.translate(WILD_PLANTS_NO_SEEDS_KEY))
		tips.append(TranslationServer.translate(WILD_PLANTS_TIP_GATHER_KEY))
	else:
		hint["paragraphs"].append(TranslationServer.translate(WILD_PLANTS_IDLE_GARDEN_KEY))
		for plant in with_seeds:
			tips.append(TranslationServer.translate(WILD_PLANTS_TIP_SOW_KEY).format({
				"species": TranslationServer.translate(plant.wild_display_name),
				"season": TranslationServer.translate(String(SEASON_KEYS.get(plant.sowing_season, ""))).to_lower(),
			}))
	hint["tips"] = tips
	return hint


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
# CAGE_SHELTER_WARNING_DAYS giorni alle nascite (primo giorno della birth_season della selvatica): i piccoli che non ci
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
			var birth_day := SeasonCalculator.get_season_day_range(wild_rules.birth_season).x
			var days_left := posmod(birth_day - game_data.current_day, GameData.DAYS_PER_YEAR)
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
