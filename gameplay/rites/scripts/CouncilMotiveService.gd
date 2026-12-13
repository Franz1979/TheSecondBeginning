class_name CouncilMotiveService
extends RefCounted

# "Convoca adesso" (2026-12-13, richiesta utente — Gran consiglio convocato dal capo per una decisione, passo 1: motivi,
# pulsante e scelta). Stateless, funzioni statiche. I motivi sono i CouncilMotiveRules della cartella DATA_DIR.
# Pulsante nella Capanna del capo (BuildingInfoPanel, sezione "Il capo convoca"), spento col perché (rejection_key):
#   - meno di MIN_DAYS_BETWEEN giorni dall'ultimo Gran consiglio di qualunque tipo (annuale: fine riunione nel Cerchio,
#     building.last_rite_end_day; convocato: Village.convoked_last_day, anche saltato);
#   - un consiglio in corso al Cerchio, o una proposta già in attesa;
#   - nessun motivo disponibile.
# La scelta (CouncilProposalDialog) diventa Village.convoked_proposal (salvata): {"motive", "tradition", "option", "name"},
# più lo stato del consiglio ("started", "waiting_since").
# Passo 2 (2026-12-13): il consiglio (convoked_assembly.tres, rito politico come l'annuale) parte da tick: chi guida come
# il Gran consiglio annuale (Village.assembly_leader), dopo ChiefCalendarService.WAIT_DAYS il capo o il migliore, se no
# saltato. Alla convocazione chi non si fida del capo può non venire (PoliticalRiteService.skips_for_distrust). Esiti
# (on_convoked_ended, da PoliticalRiteService): approvata = fiducia +200 a tutti, Leadership capo +5, coesione +2;
# bocciata (lite) = fiducia −150 a tutti, coesione −1; saltata = fiducia −100 a tutti, coesione −0,5. Sempre: la proposta
# si chiude e i 90 giorni ripartono. Annullato con la X del rito: la proposta cade senza effetti, i 90 giorni ripartono.
# Passo 3: gli effetti della decisione approvata (_apply_decision).

const DATA_DIR := "res://gameplay/rites/data/council_motives/"
const MIN_DAYS_BETWEEN: int = 90
const CONVOKED_ID := "convoked_assembly"
const OUTCOME_CANCELLED := "cancelled"

const PROPOSAL_MOTIVE := "motive"
const PROPOSAL_TRADITION := "tradition"
const PROPOSAL_OPTION := "option"
const PROPOSAL_NAME := "name"
const PROPOSAL_STARTED := "started"
const PROPOSAL_WAITING_SINCE := "waiting_since"

static var _cache: Array[CouncilMotiveRules] = []
static var _loaded := false
static var _last_attempt: Dictionary = {}
# Esito per GameScene (avviso): (village: Village, outcome: String, proposal_text: String, old_name: String — il nome
# prima della decisione, diverso da quello attuale se è stato cambiato).
static var ended_emitter: Callable = Callable()


static func list_motives() -> Array[CouncilMotiveRules]:
	if _loaded:
		return _cache
	_loaded = true
	var dir := DirAccess.open(DATA_DIR)
	if dir == null:
		push_warning("CouncilMotiveService: cartella %s non trovata." % DATA_DIR)
		return _cache
	for file_name in dir.get_files():
		var resource_file := String(file_name).trim_suffix(".remap")
		if resource_file.get_extension() != "tres":
			continue
		var rules := load(DATA_DIR + resource_file) as CouncilMotiveRules
		if rules == null or rules.id == "":
			push_error("CouncilMotiveService: %s non è un CouncilMotiveRules valido." % resource_file)
			continue
		_cache.append(rules)
	_cache.sort_custom(func(a: CouncilMotiveRules, b: CouncilMotiveRules) -> bool: return a.order < b.order)
	return _cache


static func get_motive(motive_id: String) -> CouncilMotiveRules:
	for rules in list_motives():
		if rules.id == motive_id:
			return rules
	return null


# Tradizioni che il villaggio può cambiare: cambiabili, con la loro idea, già scelte una volta.
static func changeable_traditions(village: Village) -> Array[TraditionRules]:
	var result: Array[TraditionRules] = []
	var folk := GameSettings.active_human_folk
	for rules in TraditionService.list_rules():
		if not rules.is_changeable or not TraditionService.is_chosen(village, rules.id):
			continue
		if rules.required_idea_id != "" and (folk == null or not folk.completed_ideas.has(rules.required_idea_id)):
			continue
		result.append(rules)
	return result


# Perché il motivo non si può scegliere (chiave tr), "" = si può.
static func motive_rejection_key(motive: CouncilMotiveRules, village: Village) -> String:
	var folk := GameSettings.active_human_folk
	if motive.required_idea_id != "" and (folk == null or not folk.completed_ideas.has(motive.required_idea_id)):
		return "council_motive_needs_idea"
	match motive.kind:
		CouncilMotiveRules.Kind.CHANGE_TRADITION:
			if changeable_traditions(village).is_empty():
				return "council_motive_no_tradition"
		CouncilMotiveRules.Kind.RENAME_VILLAGE:
			if village.name == "":
				return "council_motive_not_named"
	return ""


# Giorni dall'ultimo Gran consiglio (annuale o convocato), -1 se non ce n'è mai stato uno.
static func days_since_last_assembly(village: Village, world: World, game_data: GameData) -> int:
	var last := village.convoked_last_day
	var circle := VillageService.find_center_building(world, village)
	if circle != null:
		last = maxi(last, int(circle.last_rite_end_day.get(ChiefCalendarService.ASSEMBLY_ID, -1)))
	return -1 if last < 0 else game_data.get_absolute_day() - last


# Perché il pulsante "Convoca adesso" è spento (testo già tradotto), "" = si può.
static func rejection_text(village: Village, world: World, game_data: GameData) -> String:
	if village == null or not village.has_chief() or game_data == null:
		return GameContext.tr_text("convoke_now_no_chief")
	if not village.convoked_proposal.is_empty():
		return GameContext.tr_text("convoke_now_pending")
	var circle := VillageService.find_center_building(world, village)
	var rules := RiteService.get_rules(CONVOKED_ID) as PoliticalRiteRules
	if circle == null or rules == null or not rules.building_types.has(circle.building_type_name) \
			or not RiteService.is_building_usable(circle):
		return GameContext.tr_text("convoke_now_no_circle")
	if not SocialRiteService.find_rite(game_data, circle.id).is_empty():
		return GameContext.tr_text("convoke_now_rite_running")
	if ChiefCalendarService.count_adults(village, circle, GameSettings.active_human_individuals, game_data) < rules.min_village_adults:
		return GameContext.tr_text("convoke_now_few_adults").format({"count": rules.min_village_adults})
	var since := days_since_last_assembly(village, world, game_data)
	if since >= 0 and since < MIN_DAYS_BETWEEN:
		return GameContext.tr_text("convoke_now_too_soon").format({"days": MIN_DAYS_BETWEEN - since})
	for motive in list_motives():
		if motive_rejection_key(motive, village) == "":
			return ""
	return GameContext.tr_text("convoke_now_no_motive")


# La proposta scelta nella finestra. false se non è valida.
static func propose(village: Village, proposal: Dictionary) -> bool:
	var motive := get_motive(String(proposal.get(PROPOSAL_MOTIVE, "")))
	if village == null or motive == null or motive_rejection_key(motive, village) != "":
		return false
	match motive.kind:
		CouncilMotiveRules.Kind.CHANGE_TRADITION:
			var tradition := TraditionService.get_rules(String(proposal.get(PROPOSAL_TRADITION, "")))
			var option := String(proposal.get(PROPOSAL_OPTION, ""))
			if tradition == null or not changeable_traditions(village).has(tradition) or not tradition.option_ids.has(option) \
					or option == TraditionService.get_option(village, tradition.id):
				return false
		CouncilMotiveRules.Kind.RENAME_VILLAGE:
			var new_name := String(proposal.get(PROPOSAL_NAME, "")).strip_edges().left(VillageService.VILLAGE_NAME_MAX_LENGTH)
			if new_name == "" or new_name == village.name:
				return false
			proposal[PROPOSAL_NAME] = new_name
	village.convoked_proposal = proposal.duplicate()
	ChiefElectionService.log_event("Convoca adesso a %s: proposta %s (il consiglio arriva col passo 2)." % [
		village.get_display_name(), str(village.convoked_proposal)])
	return true


# Proposta a parole, per il pannello.
static func proposal_text(village: Village) -> String:
	var proposal := village.convoked_proposal
	var motive := get_motive(String(proposal.get(PROPOSAL_MOTIVE, "")))
	if motive == null:
		return ""
	match motive.kind:
		CouncilMotiveRules.Kind.CHANGE_TRADITION:
			var tradition := TraditionService.get_rules(String(proposal.get(PROPOSAL_TRADITION, "")))
			if tradition != null:
				return GameContext.tr_text("convoke_now_proposal_tradition").format({
					"tradition": GameContext.tr_text(tradition.display_name),
					"option": GameContext.tr_text(tradition.get_option_name(String(proposal.get(PROPOSAL_OPTION, "")))),
				})
		CouncilMotiveRules.Kind.RENAME_VILLAGE:
			return GameContext.tr_text("convoke_now_proposal_rename").format({"name": String(proposal.get(PROPOSAL_NAME, ""))})
	return ""


# Il consiglio è già cominciato (convocati al Cerchio)?
static func is_started(village: Village) -> bool:
	return bool(village.convoked_proposal.get(PROPOSAL_STARTED, false))


# Giro del capo (da ChiefCalendarService.tick): avvio del consiglio per le proposte in attesa, annullo con la X.
static func tick(folk: Folk, world: World, game_data: GameData, individuals: Array, now: float) -> void:
	var rules := RiteService.get_rules(CONVOKED_ID) as PoliticalRiteRules
	if rules == null:
		return
	for village in folk.villages:
		if village.convoked_proposal.is_empty():
			continue
		var circle := VillageService.find_center_building(world, village)
		var rite := SocialRiteService.find_rite(game_data, circle.id) if circle != null else {}
		if is_started(village):
			# Il rito è sparito senza un esito (che chiude la proposta): annullato con la X.
			if String(rite.get("rite_id", "")) != CONVOKED_ID:
				on_convoked_ended(village, OUTCOME_CANCELLED, circle)
			continue
		if not village.has_chief():
			ChiefElectionService.log_event("Gran consiglio convocato di %s: niente capo, proposta ritirata." % village.get_display_name())
			village.convoked_proposal = {}
			continue
		if circle == null or not RiteService.is_building_usable(circle) or not rite.is_empty():
			continue
		var last := float(_last_attempt.get(village.id, -INF))
		if now < last:
			last = -INF
		if now - last < ChiefCalendarService.RETRY_DAYS:
			continue
		_last_attempt[village.id] = now
		_try_start(village, circle, rules, individuals, game_data, world, now)


static func _try_start(
	village: Village, circle: Building, rules: PoliticalRiteRules, individuals: Array, game_data: GameData, world: World,
	now: float
) -> void:
	var proposal := village.convoked_proposal
	if float(proposal.get(PROPOSAL_WAITING_SINCE, -1.0)) < 0.0:
		proposal[PROPOSAL_WAITING_SINCE] = now
	var waited := now - float(proposal[PROPOSAL_WAITING_SINCE])
	var leader := ChiefCalendarService.resolve_leader(village, village.assembly_leader, rules, individuals, game_data)
	if leader != null and SocialRiteService.start(leader, circle, rules, individuals, game_data, world) == "":
		_started(village, "guida #%d %s" % [leader.id, leader.name])
		return
	if waited < ChiefCalendarService.WAIT_DAYS:
		return
	for fallback in [ChiefCalendarService.LEADER_CHIEF, ChiefCalendarService.LEADER_BEST]:
		var other := ChiefCalendarService.resolve_leader(village, fallback, rules, individuals, game_data)
		if other != null and other != leader and SocialRiteService.start(other, circle, rules, individuals, game_data, world) == "":
			_started(village, "dopo %.1f giorni di rinvio guida #%d %s" % [waited, other.id, other.name])
			return
	ChiefElectionService.log_event("Gran consiglio convocato di %s saltato: nessuno può guidarlo dopo %.0f giorni." % [
		village.get_display_name(), ChiefCalendarService.WAIT_DAYS])
	PoliticalRiteService.apply_skip(circle, rules, village, individuals)


static func _started(village: Village, detail: String) -> void:
	village.convoked_proposal[PROPOSAL_STARTED] = true
	ChiefElectionService.log_event("Gran consiglio convocato di %s (%s): %s." % [village.get_display_name(), proposal_text(village), detail])


# Fine del consiglio convocato (PoliticalRiteService: riuscito, lite, saltato; tick: annullato con la X). Gli effetti
# generali li hanno già dati le regole del rito; qui la proposta si chiude e, se approvata, si applica la decisione.
static func on_convoked_ended(village: Village, outcome: String, _building: Building) -> void:
	if village == null or village.convoked_proposal.is_empty():
		return
	var text := proposal_text(village)
	var old_name := village.get_display_name()
	var proposal := village.convoked_proposal.duplicate()
	village.convoked_proposal = {}
	var game_data := GameSettings.active_game_data
	if game_data != null:
		village.convoked_last_day = game_data.get_absolute_day()
	ChiefElectionService.log_event("Gran consiglio convocato di %s finito: %s (%s)." % [village.get_display_name(), outcome, text])
	if outcome == ChiefCalendarService.OUTCOME_SUCCESS:
		_apply_decision(village, proposal)
	if ended_emitter.is_valid():
		ended_emitter.call(village, outcome, text, old_name)


# Effetti della decisione approvata (passo 3, 2026-12-13): la tradizione cambia (TraditionService.choose, che scrive
# anche la Storia) con i suoi change_effects, oppure il villaggio prende il nome nuovo (voce nella Storia) con la fiducia
# per età e la coesione del motivo. Il capo escluso dalla fiducia, come negli effetti generali.
static func _apply_decision(village: Village, proposal: Dictionary) -> void:
	var motive := get_motive(String(proposal.get(PROPOSAL_MOTIVE, "")))
	var game_data := GameSettings.active_game_data
	if motive == null or game_data == null:
		return
	match motive.kind:
		CouncilMotiveRules.Kind.CHANGE_TRADITION:
			var tradition := TraditionService.get_rules(String(proposal.get(PROPOSAL_TRADITION, "")))
			var option := String(proposal.get(PROPOSAL_OPTION, ""))
			if tradition == null:
				return
			var previous := TraditionService.get_option(village, tradition.id)
			if option == previous or not TraditionService.choose(village, tradition.id, option, game_data.get_absolute_day()):
				return
			var effects: Dictionary = tradition.change_effects.get("%s>%s" % [previous, option], {})
			var changed := 0
			for member in _trust_members(village):
				var delta := float(effects.get("male" if member.sex == HumanTypes.Sex.MALE else "female", 0.0))
				if _age_band(member, game_data) == HumanTypes.AgeBand.OLD:
					delta += float(effects.get("old", 0.0))
				changed += _add_trust(member, delta)
			var cohesion := float(effects.get("cohesion", 0.0))
			if cohesion != 0.0:
				VillageCohesionService.add(village, cohesion, "tradizione '%s' cambiata" % tradition.id)
			ChiefElectionService.log_event("  tradizione '%s': %s -> %s; fiducia cambiata a %d abitanti (%s), coesione %+.1f." % [
				tradition.id, previous, option, changed, str(effects), cohesion])
		CouncilMotiveRules.Kind.RENAME_VILLAGE:
			var new_name := String(proposal.get(PROPOSAL_NAME, "")).strip_edges().left(VillageService.VILLAGE_NAME_MAX_LENGTH)
			if new_name == "" or new_name == village.name:
				return
			var old_name := village.name
			village.name = new_name
			ChronicleService.on_village_renamed(null, village, old_name)
			var changed := 0
			for member in _trust_members(village):
				changed += _add_trust(member, float(motive.trust_by_age_band.get(_age_band(member, game_data), 0.0)))
			if motive.cohesion_change != 0.0:
				VillageCohesionService.add(village, motive.cohesion_change, "nome del villaggio cambiato")
			ChiefElectionService.log_event("  nome: %s -> %s; fiducia cambiata a %d abitanti, coesione %+.1f." % [
				old_name, new_name, changed, motive.cohesion_change])


# Abitanti del villaggio con la fiducia nel capo attiva, capo escluso.
static func _trust_members(village: Village) -> Array[HumanIndividual]:
	var result: Array[HumanIndividual] = []
	for raw in GameSettings.active_human_individuals:
		var member := raw as HumanIndividual
		if member != null and member.village_ref == village and member.id != village.chief_individual_id \
				and VillageService.is_loyalty_active(member):
			result.append(member)
	return result


static func _add_trust(member: HumanIndividual, delta: float) -> int:
	if delta == 0.0:
		return 0
	member.current_loyalty = clampf(member.current_loyalty + delta, 0.0, member.max_loyalty)
	return 1


static func _age_band(member: HumanIndividual, game_data: GameData) -> int:
	return SocialRiteService._age_band(member, game_data)
