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
	entry["outcome"] = party.band_outcome
	entry["loot"] = party.band_loot.duplicate()
	entry["burned"] = party.band_burned.duplicate()
	entry["kidnapped"] = party.band_kidnapped.duplicate(true)
	entry["combat"] = party.band_combat.duplicate(true)
	entry["attitude"] = party.band_attitude
	entry["response"] = RESPONSE_SPONTANEOUS if BandFightService.fought(party.band_combat) else RESPONSE_NONE
	if now >= 0.0 and entry.has("raid_start"):
		entry["raid_end"] = now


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
