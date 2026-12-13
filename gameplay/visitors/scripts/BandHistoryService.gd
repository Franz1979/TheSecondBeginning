class_name BandHistoryService
extends RefCounted

# Storico delle bande (2026-12-04, richiesta utente — pannello militare): ogni banda viene annotata in
# GameData.band_history al suo arrivo (record_arrival, da BandVisitEvent) e completata quando si decide come finisce
# (record_outcome, da BandVisitService.tick: razzia finita, se ne va in pace, niente da prendere). Annotata da subito,
# anche prima di Difesa del villaggio: quando il pannello compare, la prima razzia è già lì.
# Voci JSON-native (salvate così come sono): "party_id", "year", "day" (0..364), "members", "armament_key",
# "strength_tier", "hunger", "nature", "attitude" (punteggio), "main_weapon", "outcome" (VisitorTypes.BandOutcome),
# "loot" (nome -> quantità).

static func record_arrival(game_data: GameData, party: VisitorParty, strength_tier: int) -> void:
	if game_data == null or party == null:
		return
	var armament := BandVisitService.band_armament(party)
	var armament_key := "band_armament_armed"
	if armament < BandVisitService.ARMAMENT_POOR_BELOW:
		armament_key = "band_armament_poor"
	elif armament > BandVisitService.ARMAMENT_WELL_ABOVE:
		armament_key = "band_armament_well"
	game_data.band_history.append({
		"party_id": party.id,
		# Nome (2026-12-13, BandReturnService): anche per non ridarlo a una banda nuova.
		"name": party.band_name,
		"name_known": party.band_name_known,
		# Visita numero (2026-12-13, passo 3b): 1 = prima volta, poi una in più per ogni tributo pagato prima.
		"visit": party.band_rewarded + 1,
		"year": game_data.year,
		"day": game_data.current_day,
		"members": party.members.size(),
		"armament_key": armament_key,
		"strength_tier": strength_tier,
		"hunger": party.band_hunger,
		"nature": party.band_nature,
		"attitude": party.band_attitude,
		"main_weapon": BandVisitService.main_weapon(party),
		"outcome": VisitorTypes.BandOutcome.NONE,
		"loot": {},
	})
	# Banda che torna (2026-12-13, passo 3b): riga nella Storia della partita, col nome (al ritorno lo conosciamo già).
	if party.band_rewarded > 0:
		ChronicleService.record(game_data, ChronicleService.SIZE_MICRO, ChronicleService.CATEGORY_WAR, "chronicle_band_returned",
			{"name": BandReturnService.known_name_text(party), "visit": party.band_rewarded + 1}, party.macro_coords,
			party.position, -1, party.id)


# Nostra risposta (2026-12-04, richiesta utente): per ora sempre "nessun intervento"; verranno Parlaci e Mostrati in forze.
const RESPONSE_NONE := "none"
# Difesa spontanea (2026-12-07, richiesta utente): qualcuno dei nostri ha combattuto (BandFightService.fought).
const RESPONSE_SPONTANEOUS := "spontaneous"
const RESPONSE_KEYS := {RESPONSE_NONE: "military_response_none", RESPONSE_SPONTANEOUS: "military_response_spontaneous"}


# Inizio della razzia (giorno di gioco con la frazione), per la durata.
static func record_raid_start(game_data: GameData, party: VisitorParty, now: float) -> void:
	var entry := _find_entry(game_data, party)
	if not entry.is_empty():
		entry["raid_start"] = now


# Esito, bottino, atteggiamento finale (quello che ha deciso l'attacco), nostra risposta e fine della razzia (`now`, se
# c'è stata: -1 altrimenti). Una banda arrivata prima dello storico non ha voce: nessuna annotazione.
static func record_outcome(game_data: GameData, party: VisitorParty, now: float = -1.0) -> void:
	var entry := _find_entry(game_data, party)
	if entry.is_empty():
		return
	var first_outcome := int(entry.get("outcome", VisitorTypes.BandOutcome.NONE)) == VisitorTypes.BandOutcome.NONE
	entry["outcome"] = party.band_outcome
	entry["loot"] = party.band_loot.duplicate()
	entry["burned"] = party.band_burned.duplicate()
	entry["kidnapped"] = party.band_kidnapped.duplicate(true)
	entry["combat"] = party.band_combat.duplicate(true)
	entry["attitude"] = party.band_attitude
	entry["name_known"] = party.band_name_known
	entry["response"] = RESPONSE_SPONTANEOUS if BandFightService.fought(party.band_combat) else RESPONSE_NONE
	if now >= 0.0 and entry.has("raid_start"):
		entry["raid_end"] = now
	# Giudizio del capo (2026-12-12): esito finale della banda nell'anno (ogni volta, conta l'ultimo).
	ChiefJudgmentService.on_band_outcome(party, ChiefTrustService.village_of_band(party, GameSettings.active_human_individuals), game_data)
	if first_outcome:
		_record_chronicle(game_data, party, entry)
	# Fiducia nel capo (2026-12-12, eventi puntuali): razzia respinta, tributo pagato o razzia subita. A ogni esito
	# (2026-12-13): conta la differenza, se la banda attaccata mentre se ne va cambia esito.
	ChiefTrustService.on_band_outcome(party, GameSettings.active_human_individuals)


# Storia della partita (2026-12-12, tabella G12/M2-M4): una riga per banda, al suo esito. La prima razzia (subita o
# respinta) è macro, le razzie dopo micro; la banda che se ne va senza razziare (in pace, pagata, niente da prendere) micro.
# Dettagli già scritti nella riga: bottino o tributo, edifici incendiati, rapiti, uccisi.
const RAID_OUTCOMES := [VisitorTypes.BandOutcome.RAID_SUCCESS, VisitorTypes.BandOutcome.RAID_EMPTY,
	VisitorTypes.BandOutcome.REPELLED_BY_WALLS, VisitorTypes.BandOutcome.REPELLED_BY_FIGHT, VisitorTypes.BandOutcome.REPELLED_BY_SHOW]


static func _record_chronicle(game_data: GameData, party: VisitorParty, entry: Dictionary) -> void:
	var outcome := int(entry.get("outcome", 0))
	if outcome <= 0 or outcome >= BandVisitService.OUTCOME_KEYS.size():
		return
	var params := {
		"members": int(entry.get("members", party.members.size())),
		"outcome": GameContext.tr_text(BandVisitService.OUTCOME_KEYS[outcome]),
		"details": _chronicle_details(entry, outcome),
		# Nome subito dopo il numero di uomini (2026-12-13, richiesta utente), "" se non lo conosciamo.
		"name": GameContext.tr_text("chronicle_detail_band_name").format({"name": entry_name_text(entry)})
			if entry_name_text(entry) != "" else "",
	}
	var category := ChronicleService.CATEGORY_WAR
	if not RAID_OUTCOMES.has(outcome):
		ChronicleService.record(game_data, ChronicleService.SIZE_MICRO, category, "chronicle_band_left", params,
			party.macro_coords, party.position, -1, party.id)
	elif not ChronicleService.record_first(game_data, "raid", ChronicleService.SIZE_MACRO, category,
			"chronicle_band_first_raid", params, party.macro_coords, party.position, -1, party.id):
		ChronicleService.record(game_data, ChronicleService.SIZE_MICRO, category, "chronicle_band_raid", params,
			party.macro_coords, party.position, -1, party.id)


static func _chronicle_details(entry: Dictionary, outcome: int) -> String:
	var parts: Array[String] = []
	# Tributi pagati (2026-12-13, passo 3b).
	if outcome == VisitorTypes.BandOutcome.PAID and int(entry.get("visit", 1)) >= 2:
		parts.append(GameContext.tr_text("chronicle_detail_paid_times").format({"count": int(entry.get("visit", 1))}))
	# Senza l'elenco (2026-12-13, richiesta utente: troppo nella Storia; è nel pannello militare): "hanno preso merce" per
	# il bottino, niente per il tributo (l'esito dice già che le abbiamo dato quello che chiedeva).
	var loot: Variant = entry.get("loot", {})
	if loot is Dictionary and not (loot as Dictionary).is_empty() and outcome != VisitorTypes.BandOutcome.PAID:
		parts.append(GameContext.tr_text("chronicle_detail_loot"))
	var burned := BandRaidService.burned_text(entry.get("burned", []))
	if burned != "":
		parts.append(GameContext.tr_text("chronicle_detail_burned").format({"list": burned}))
	var kidnapped := BandRaidService.kidnapped_text(entry.get("kidnapped", []))
	if kidnapped != "":
		parts.append(GameContext.tr_text("chronicle_detail_kidnapped").format({"list": kidnapped}))
	var combat: Variant = entry.get("combat", {})
	if combat is Dictionary:
		var killed: Variant = (combat as Dictionary).get(BandFightService.REPORT_KILLED, [])
		if killed is Array and not (killed as Array).is_empty():
			parts.append(GameContext.tr_text("chronicle_detail_killed").format({"list": BandRaidService.kidnapped_text(killed)}))
	return (" " + " ".join(parts)) if not parts.is_empty() else ""


# Nome a parole della banda di una voce, "" se non lo conosciamo (2026-12-13, passo 3b).
static func entry_name_text(entry: Dictionary) -> String:
	var name_key := String(entry.get("name", ""))
	if name_key == "" or not bool(entry.get("name_known", false)):
		return ""
	return GameContext.tr_text(name_key)


# Durata della razzia in ore (-1 se non c'è stata o la voce è di prima, 2026-12-04).
static func raid_hours(entry: Dictionary) -> float:
	if not entry.has("raid_start") or not entry.has("raid_end"):
		return -1.0
	return maxf(float(entry["raid_end"]) - float(entry["raid_start"]), 0.0) * 24.0


# Nostra risposta a parole ("" se la banda è ancora qui o la voce è di prima).
static func response_text(entry: Dictionary) -> String:
	var response := String(entry.get("response", ""))
	# Voci scritte prima della difesa spontanea: "nessun intervento" anche se c'era stato uno scontro.
	var combat: Variant = entry.get("combat", {})
	if response == RESPONSE_NONE and combat is Dictionary and BandFightService.fought(combat):
		response = RESPONSE_SPONTANEOUS
	var key := String(RESPONSE_KEYS.get(response, ""))
	return GameContext.tr_text(key) if key != "" else ""


static func _find_entry(game_data: GameData, party: VisitorParty) -> Dictionary:
	if game_data == null or party == null:
		return {}
	for i in range(game_data.band_history.size() - 1, -1, -1):
		var entry: Dictionary = game_data.band_history[i]
		if int(entry.get("party_id", -1)) == party.id:
			return entry
	return {}


# Dettagli di una voce per la scheda 🛡️ (MilitaryPanel): le stesse chiavi di BandVisitService.describe, prese dalla voce.
static func entry_info(entry: Dictionary) -> Dictionary:
	var tier := int(entry.get("strength_tier", 0))
	var strength_key: String = {-1: "band_strength_weaker", 0: "band_strength_equal", 1: "band_strength_stronger"}.get(tier,
		"band_strength_equal")
	var hunger := int(entry.get("hunger", -1))
	if hunger >= BandVisitService.HUNGER_KEYS.size():
		hunger = -1
	var nature := int(entry.get("nature", -1))
	if nature >= BandVisitService.NATURE_KEYS.size():
		nature = -1
	var attitude := BandVisitService.attitude_tier_of_score(int(entry.get("attitude", VisitorParty.BAND_ATTITUDE_UNKNOWN)))
	var outcome := int(entry.get("outcome", 0))
	return {
		"armament": GameContext.tr_text(String(entry.get("armament_key", "band_armament_armed"))),
		"strength": GameContext.tr_text(strength_key),
		"strength_tier": tier,
		"hunger": hunger,
		"hunger_text": GameContext.tr_text(BandVisitService.HUNGER_KEYS[hunger]) if hunger >= 0 else "",
		"main_weapon": String(entry.get("main_weapon", "")),
		"nature": nature,
		"nature_text": GameContext.tr_text(BandVisitService.NATURE_KEYS[nature]) if nature >= 0 else "",
		"attitude": attitude,
		"attitude_text": GameContext.tr_text(BandVisitService.ATTITUDE_KEYS[attitude]) if attitude >= 0 else "",
		"report": {
			"outcome_text": GameContext.tr_text(BandVisitService.OUTCOME_KEYS[outcome])
				if outcome > 0 and outcome < BandVisitService.OUTCOME_KEYS.size() else "",
			"loot": entry.get("loot", {}),
			"loot_label": "band_report_tribute" if outcome == VisitorTypes.BandOutcome.PAID else "band_report_loot",
			"burned": BandRaidService.burned_text(entry.get("burned", [])),
			"kidnapped": BandRaidService.kidnapped_text(entry.get("kidnapped", [])),
			"combat": BandFightService.report_lines(BandFightService.load_report(entry.get("combat", {}))),
		},
	}
