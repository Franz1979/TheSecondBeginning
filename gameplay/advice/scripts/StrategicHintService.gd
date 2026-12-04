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
	return {}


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
