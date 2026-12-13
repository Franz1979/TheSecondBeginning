class_name TraditionService
extends RefCounted

# Tradizioni del villaggio (2026-12-10, richiesta utente — sistema delle tradizioni). Senza stato: le definizioni sono i
# TraditionRules in DATA_DIR, la scelta in vigore sta nel villaggio (Village.traditions: id -> {"option", "day", "changed_day"},
# salvato: "day" = giorno assoluto della prima scelta, "changed_day" = giorno dell'ultima modifica, uguale alla prima
# finché non cambia; servirà per vincoli come "non si cambia prima di X anni").
# Unico punto che legge e fissa una tradizione. La prima: "Chi può guidare il villaggio" (CHIEF_ELIGIBILITY), scelta alla
# prima elezione del capo. Il cambio di una tradizione passerà dal Gran consiglio (da progettare).

const DATA_DIR := "res://gameplay/traditions/data/"
const CHIEF_ELIGIBILITY := "chief_eligibility"
const CHIEF_MEN := "men"
const CHIEF_WOMEN := "women"
const CHIEF_ANYONE := "anyone"

static var _rules_cache: Array[TraditionRules] = []
static var _rules_loaded: bool = false


static func log_event(text: String) -> void:
	if DebugLogging.ENABLED and DebugLogging.SHOW_CHIEF_ELECTION_LOGS:
		print("[TRADIZIONE] %s" % text)


# Tutte le tradizioni definite, ordinate per id.
static func list_rules() -> Array[TraditionRules]:
	if _rules_loaded:
		return _rules_cache
	_rules_loaded = true
	_rules_cache.clear()
	var dir := DirAccess.open(DATA_DIR)
	if dir == null:
		push_warning("TraditionService: cartella %s non trovata." % DATA_DIR)
		return _rules_cache
	for file_name in dir.get_files():
		# Nei progetti esportati le risorse testuali possono comparire come "*.tres.remap".
		var resource_file := String(file_name).trim_suffix(".remap")
		if resource_file.get_extension() != "tres":
			continue
		var rules := load(DATA_DIR + resource_file) as TraditionRules
		if rules == null or rules.id == "":
			push_error("TraditionService: %s non è un TraditionRules valido." % resource_file)
			continue
		_rules_cache.append(rules)
	_rules_cache.sort_custom(func(a: TraditionRules, b: TraditionRules) -> bool: return a.id < b.id)
	return _rules_cache


static func get_rules(tradition_id: String) -> TraditionRules:
	for rules in list_rules():
		if rules.id == tradition_id:
			return rules
	return null


# true se `village` ha già fissato la tradizione.
static func is_chosen(village: Village, tradition_id: String) -> bool:
	return village != null and village.traditions.has(tradition_id)


# Scelta in vigore: quella fissata dal villaggio, altrimenti la scelta di partenza della tradizione.
static func get_option(village: Village, tradition_id: String) -> String:
	if is_chosen(village, tradition_id):
		return String((village.traditions[tradition_id] as Dictionary).get("option", ""))
	var rules := get_rules(tradition_id)
	return rules.default_option if rules != null else ""


# Giorno assoluto della prima scelta della tradizione, -1 se non è mai stata fissata.
static func get_chosen_day(village: Village, tradition_id: String) -> int:
	if not is_chosen(village, tradition_id):
		return -1
	return int((village.traditions[tradition_id] as Dictionary).get("day", -1))


# Giorno assoluto dell'ultima modifica (= prima scelta se mai cambiata), -1 se non è mai stata fissata.
static func get_changed_day(village: Village, tradition_id: String) -> int:
	if not is_chosen(village, tradition_id):
		return -1
	var entry: Dictionary = village.traditions[tradition_id]
	return int(entry.get("changed_day", entry.get("day", -1)))


# Fissa la tradizione `tradition_id` di `village` su `option_id` dal giorno `absolute_day`. false se la tradizione o la
# scelta non esistono. La scrittura nella Cronologia della Storia della partita arriverà col suo registro.
static func choose(village: Village, tradition_id: String, option_id: String, absolute_day: int) -> bool:
	var rules := get_rules(tradition_id)
	if village == null or rules == null or not rules.option_ids.has(option_id):
		return false
	var previous := get_option(village, tradition_id) if is_chosen(village, tradition_id) else ""
	# La prima scelta tiene il suo giorno; ogni modifica aggiorna solo l'ultima modifica.
	var first_day := get_chosen_day(village, tradition_id) if previous != "" else absolute_day
	village.traditions[tradition_id] = {"option": option_id, "day": first_day, "changed_day": absolute_day}
	ChronicleService.on_tradition_chosen(null, village, rules, option_id, previous)  # Storia della partita (G10).
	log_event("%s: '%s' = '%s'%s (giorno %d)." % [
		village.get_display_name(), tradition_id, option_id, " al posto di '%s'" % previous if previous != "" else "", absolute_day
	])
	return true


# Tradizioni fissate da `village`, in ordine di id: [{"rules", "option", "day", "changed_day"}].
static func list_chosen(village: Village) -> Array:
	var result: Array = []
	if village == null:
		return result
	for rules in list_rules():
		if is_chosen(village, rules.id):
			result.append({
				"rules": rules, "option": get_option(village, rules.id), "day": get_chosen_day(village, rules.id),
				"changed_day": get_changed_day(village, rules.id),
			})
	return result


# Capo: true se `individual` può essere eletto con la tradizione "Chi può guidare il villaggio" di `village`.
static func can_lead(village: Village, individual: HumanIndividual) -> bool:
	return option_allows_chief(get_option(village, CHIEF_ELIGIBILITY), individual)


# Capo: true se la scelta `option` di "Chi può guidare il villaggio" ammette `individual` (anche prima di fissarla: la
# finestra della prima elezione prova tutte le scelte).
static func option_allows_chief(option: String, individual: HumanIndividual) -> bool:
	match option:
		CHIEF_MEN:
			return individual.sex == HumanTypes.Sex.MALE
		CHIEF_WOMEN:
			return individual.sex == HumanTypes.Sex.FEMALE
	return true
