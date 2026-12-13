class_name BandReturnService
extends RefCounted

# Chi paga attira altri razziatori (2026-12-13, richiesta utente — razzia non sempre comprabile, passo 3a).
# - Ogni banda ha un nome (VisitorParty.band_name, chiave tr() di NAME_KEYS), tirato all'arrivo tra quelli mai usati in
#   partita; lo scopriamo con Parlaci (band_name_known), e al ritorno lo sappiamo già.
# - Una banda pagata col tributo tornerà (dal 2026-12-13 solo pagata, non dopo una razzia riuscita): appuntamento
#   in GameData.scheduled_random_events dell'evento band_visit tra RETURN_DAYS_MIN e RETURN_DAYS_MAX giorni, coi suoi
#   uomini rimasti (età e arma), il nome e quante volte ha preso qualcosa da noi (band_rewarded). Indole e fame si tirano
#   di nuovo all'arrivo.
# - Razzia (riuscita o no), respinta (mura, scontro, Mostrati in forze) o ripartita a mani vuote: non torna più.
# - Una banda alla volta: se all'arrivo del ritorno c'è già una banda, il ritorno slitta di BUSY_DELAY_DAYS_MIN..MAX. Il
#   ritorno riuscito fa ripartire il raffreddamento della categoria "bande" come una banda sorteggiata.
# - Al massimo MAX_RETURNS ritorni: pagata anche all'ultimo, va altrove e non torna più.
# - Ogni volta già premiata alza la richiesta di DEMAND_STEP, fino al carico pieno (BandTalkService.compute_demand).

const NAME_KEYS: Array[String] = [
	"band_name_crow", "band_name_red_valley", "band_name_boar", "band_name_grey_wolf", "band_name_ash",
	"band_name_black_stone", "band_name_falcon", "band_name_marsh", "band_name_bear", "band_name_long_river",
	"band_name_deer", "band_name_burnt_hill",
]
const RETURN_DAYS_MIN: int = 180
const RETURN_DAYS_MAX: int = 365
const BUSY_DELAY_DAYS_MIN: int = 20
const BUSY_DELAY_DAYS_MAX: int = 40
const DEMAND_STEP: float = 0.2
# Ritorni al massimo per banda (2026-12-13, richiesta utente): pagata al quarto ritorno, non torna più.
const MAX_RETURNS: int = 4
# Parametro dell'appuntamento del ritorno: {"name", "rewarded", "members": [{"age", "weapon"}]}.
const PARAM_RETURN := "band_return"
const EVENT_ID := "band_visit"
# Prove (2026-12-13): true = il ritorno arriva tra DEBUG_RETURN_DAYS giorni invece che tra 6 e 12 mesi. Da rimettere a
# false dopo le prove.
const DEBUG_RETURN_SOON: bool = false
const DEBUG_RETURN_DAYS: int = 2


# Nome a una banda nuova: uno mai usato (bande presenti, storico, ritorni in attesa); finiti tutti, uno a caso.
static func pick_name(game_data: GameData) -> String:
	var used: Dictionary = {}
	if game_data != null:
		for party in game_data.visitor_parties:
			if party.band_name != "":
				used[party.band_name] = true
		for entry in game_data.band_history:
			used[String(entry.get("name", ""))] = true
		for scheduled in game_data.scheduled_random_events:
			var params: Variant = scheduled.get("params", {})
			if params is Dictionary:
				used[String(return_params(params).get("name", ""))] = true
	var free: Array[String] = []
	for key in NAME_KEYS:
		if not used.has(key):
			free.append(key)
	var pool := free if not free.is_empty() else NAME_KEYS
	return pool[randi() % pool.size()]


# Nome a parole se lo conosciamo, "" altrimenti.
static func known_name_text(party: VisitorParty) -> String:
	if party == null or party.band_name == "" or not party.band_name_known:
		return ""
	return GameContext.tr_text(party.band_name)


# Torna solo se l'abbiamo pagata (2026-12-13, richiesta utente — "solo il pagare la attira"): la razzia riuscita, coi
# bottino o rapiti, non la fa tornare. Respinta o a mani vuote, mai.
static func got_something(party: VisitorParty) -> bool:
	return party.band_outcome == VisitorTypes.BandOutcome.PAID


# Banda uscita dalla mappa (GameSimulation): se ha preso qualcosa, fissa il ritorno.
static func on_band_left(party: VisitorParty, game_data: GameData) -> void:
	if party == null or game_data == null or party.members.is_empty() or not got_something(party):
		return
	# Tetto dei ritorni (2026-12-13, richiesta utente): dopo MAX_RETURNS ritorni la banda pagata va a cercare altrove.
	if party.band_rewarded >= MAX_RETURNS:
		if DebugLogging.ENABLED:
			print("[BAND] Banda #%d (%s): già tornata %d volte, non torna più." % [party.id, party.band_name, party.band_rewarded])
		return
	var band: Array = []
	for member in party.members:
		band.append({"age": int(member.get("age", 20)), "weapon": String(member.get("weapon", ""))})
	var days := DEBUG_RETURN_DAYS if DEBUG_RETURN_SOON else randi_range(RETURN_DAYS_MIN, RETURN_DAYS_MAX)
	var absolute_day := game_data.get_absolute_day() + days
	game_data.scheduled_random_events.append({
		"id": EVENT_ID, "absolute_day": absolute_day,
		"params": {PARAM_RETURN: {"name": party.band_name, "rewarded": party.band_rewarded + 1, "members": band}},
	})
	if DebugLogging.ENABLED:
		print("[BAND] Banda #%d (%s) ha preso qualcosa (%d volte): torna tra %d giorni con %d uomini." % [
			party.id, party.band_name, party.band_rewarded + 1, days, band.size()])


# Dati del ritorno dai parametri dell'appuntamento ({} se è una banda nuova).
static func return_params(params: Dictionary) -> Dictionary:
	var raw: Variant = params.get(PARAM_RETURN, {})
	return raw as Dictionary if raw is Dictionary else {}


# Uomini del ritorno, nel formato di VisitorService.build_band_members.
static func return_band(data: Dictionary) -> Array[Dictionary]:
	var band: Array[Dictionary] = []
	for raw in data.get("members", []):
		if raw is Dictionary:
			band.append({"age": int(raw.get("age", 20)), "weapon": String(raw.get("weapon", ""))})
	return band


static func has_band_present(game_data: GameData) -> bool:
	for party in game_data.visitor_parties:
		if party.party_type == VisitorTypes.PartyType.BAND:
			return true
	return false


# C'è già una banda: il ritorno slitta (stessi parametri).
static func postpone(game_data: GameData, data: Dictionary) -> void:
	var days := randi_range(BUSY_DELAY_DAYS_MIN, BUSY_DELAY_DAYS_MAX)
	game_data.scheduled_random_events.append({
		"id": EVENT_ID, "absolute_day": game_data.get_absolute_day() + days, "params": {PARAM_RETURN: data.duplicate(true)},
	})
	if DebugLogging.ENABLED:
		print("[BAND] Ritorno di %s rimandato di %d giorni: c'è già una banda." % [String(data.get("name", "")), days])
