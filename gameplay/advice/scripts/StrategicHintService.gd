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
	return {}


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
