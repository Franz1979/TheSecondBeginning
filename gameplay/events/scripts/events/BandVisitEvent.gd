class_name BandVisitEvent
extends RandomEvent

# Visita della banda (2026-12-01, richiesta utente — filone militare, passo 1a: arriva, si ferma a distanza, riparte).
# Uomini giovani armati entrano dal bordo della macrocella del villaggio e camminano verso il centro, fermandosi appena il
# villaggio li vede (dal 2026-12-03: a una distanza dal bordo del villaggio secondo l'umore, VisitorService.BAND_EDGE_DISTANCE_BY_MOOD); restano qualche giorno (BandVisitService) e ripartono.
# All'arrivo il grido della banda (band_call). Nessuna scelta del giocatore
# per ora: si guardano soltanto.
#
# Quanti: dal BAND_MIN_RATIO al BAND_MAX_RATIO degli adulti fertili e maturi del villaggio (gli anziani non contano),
# tra BAND_MIN_SIZE e BAND_MAX_SIZE. Età nella prima metà della fascia fertile maschile. Arma: una a testa, a caso con i
# pesi di WEAPON_WEIGHTS tra le armi che esistono; per ora solo nei dati del membro ("weapon") e nel log [BAND].
#
# Probabilità a fasce di abitanti nel .tres (richiesta utente: 0 sotto i 20, poi 10/15/20/25/30%), categoria "bands" (dal 2026-12-04, prima "visitors")
# (in alternativa all'arrivo delle famiglie). L'attivazione manuale dal menu di debug salta i vincoli: qui il centro è
# ricontrollato.

const BAND_MIN_RATIO: float = 0.5
const BAND_MAX_RATIO: float = 1.0
const BAND_MIN_SIZE: int = 3
const BAND_MAX_SIZE: int = 20
# Arma -> peso (richiesta utente: soprattutto lance, qualche arco, qualche ascia).
const WEAPON_WEIGHTS: Dictionary = {
	"wooden_spear": 40.0,
	"stone_spear": 25.0,
	"bow": 15.0,
	"stone_axe": 15.0,
	"stone_knife": 5.0,
}
# Pesi propri di ogni banda (2026-12-03, richiesta utente: bande più diverse tra loro): all'arrivo ogni peso di
# WEAPON_WEIGHTS è moltiplicato per un numero a caso tra questi due (roll_band_weights), poi gli uomini tirano l'arma con
# quei pesi. Con pesi uguali per tutte le bande le armi dei singoli si compensano e l'armamento medio viene quasi sempre lo
# stesso; così una banda può uscire piena di lance di legno, un'altra di archi. Non salvati: servono solo all'arrivo.
const BAND_WEIGHT_FACTOR_MIN: float = 0.3
const BAND_WEIGHT_FACTOR_MAX: float = 2.0
# Armi della stessa epoca (2026-12-03, richiesta utente — "A con un tocco di C"): la banda tira i pesi solo tra le armi che
# il villaggio conosce (BandVisitService.known_weapons) più il minimo della sua epoca (ERA_MIN_WEAPONS: anche a inizio
# partita la banda non arriva disarmata); con STEP_AHEAD_CHANCE aggiunge "un passo avanti" la più debole (attack_power) tra
# le armi che il villaggio non conosce ancora, con peso STEP_AHEAD_WEIGHT (prima del fattore della banda): uno o due
# uomini al massimo.
const ERA_MIN_WEAPONS: Dictionary = {
	"paleolithic": ["wooden_spear", "stone_knife"],
	"neolithic": ["wooden_spear", "stone_knife", "stone_axe", "bow", "stone_spear"],
}
# Prove (2026-12-13, richiesta utente): la banda lanciata dalla barra di debug arriva come scelto qui; il sorteggio
# automatico non cambia. "" = normale; DEBUG_BAND_NO_TALK = bellicosa e affamata (BandTalkService.refuses_talk, passo 1);
# DEBUG_BAND_DESPERATE = disperata e neutrale (tratta e chiede tutto il cibo, passo 2). Da rimettere a "" dopo le prove.
const DEBUG_BAND_NO_TALK := "no_talk"
const DEBUG_BAND_DESPERATE := "desperate"
const DEBUG_FORCE_BAND: String = ""
const STEP_AHEAD_CHANCE: float = 0.25
const STEP_AHEAD_WEIGHT: float = 8.0
# Fame (2026-12-03, richiesta utente): tirata all'arrivo, fissa per tutta la sosta (non cresce aspettando). Stagione ->
# probabilità di [ben nutriti, affamati, disperati] (VisitorTypes.BandHunger): l'inverno è duro per tutti, in estate e
# autunno caccia e raccolta rendono.
const HUNGER_BY_SEASON: Dictionary = {
	GameTypes.Season.SPRING: [0.40, 0.45, 0.15],
	GameTypes.Season.SUMMER: [0.60, 0.35, 0.05],
	GameTypes.Season.AUTUMN: [0.65, 0.30, 0.05],
	GameTypes.Season.WINTER: [0.20, 0.50, 0.30],
}


# Riuscito solo se la banda compare davvero: senza centro o senza un bordo raggiungibile ritorna false.
func apply(context: RandomEventContext) -> bool:
	var center := VisitorService.find_village_center(context.world)
	if center == null:
		if DebugLogging.ENABLED:
			print("[BAND] Nessun centro del villaggio completo: la banda non arriva.")
		return false
	# Ritorno di una banda che ha già preso qualcosa (2026-12-13, BandReturnService): stessi uomini; una banda alla volta.
	var returning := BandReturnService.return_params(context.params)
	if not returning.is_empty() and BandReturnService.has_band_present(context.game_data):
		BandReturnService.postpone(context.game_data, returning)
		return false
	var adults := count_fighting_adults(context)
	var band: Array[Dictionary] = []
	if not returning.is_empty():
		band = BandReturnService.return_band(returning)
	if band.is_empty():
		returning = {}
		var new_size := roll_band_size(adults)
		var age_range := _young_age_range(context.game_data)
		var known := BandVisitService.known_weapons(context.human_folk,
			BandVisitService.village_tool_pool(context.world, context.human_individuals))
		var weights := roll_band_weights(allowed_weapon_weights(known, context.game_data.current_era_name))
		for i in range(new_size):
			band.append({"age": randi_range(age_range.x, age_range.y), "weapon": roll_weapon(weights)})
	var size := band.size()
	var party := VisitorService.spawn_party(context.game_data, context.world, center, VisitorTypes.PartyType.BAND,
		VisitorService.build_band_members(band))
	if party == null:
		if DebugLogging.ENABLED:
			print("[BAND] Nessuna microcella di bordo raggiungibile: la banda non arriva.")
		return false
	if returning.is_empty():
		party.band_name = BandReturnService.pick_name(context.game_data)
	else:
		party.band_name = String(returning.get("name", ""))
		party.band_name_known = true
		party.band_rewarded = int(returning.get("rewarded", 0))
	party.band_hunger = roll_hunger(SeasonCalculator.get_season_for_day(context.game_data.current_day))
	var strength_tier := BandVisitService.strength_tier(party, context.game_data, context.world, context.human_individuals)
	party.band_nature = roll_nature()
	if bool(context.params.get(RandomEventService.PARAM_FROM_DEBUG, false)):
		if DEBUG_FORCE_BAND == DEBUG_BAND_NO_TALK:
			party.band_nature = VisitorTypes.BandNature.WARLIKE
			if party.band_hunger == VisitorTypes.BandHunger.FED:
				party.band_hunger = VisitorTypes.BandHunger.HUNGRY
		elif DEBUG_FORCE_BAND == DEBUG_BAND_DESPERATE:
			party.band_nature = VisitorTypes.BandNature.NEUTRAL
			party.band_hunger = VisitorTypes.BandHunger.DESPERATE
	party.band_attitude = attitude_score(party.band_hunger, party.band_nature)
	# Storico (2026-12-04, pannello militare): annotata da subito, completata quando se ne va.
	BandHistoryService.record_arrival(context.game_data, party, strength_tier)
	if DebugLogging.ENABLED:
		var weapons: Array[String] = []
		for member in party.members:
			weapons.append(String(member.get("weapon", "")))
		print("[BAND] Banda #%d in arrivo: %d uomini (adulti fertili e maturi del villaggio: %d), entra da %s (macrocella %s); armi %s; fame %s; forza %d; indole %s; atteggiamento %d (%s); salute %d a testa." % [
			party.id, size, adults, str(party.entry_point), str(party.macro_coords), str(weapons),
			VisitorTypes.BandHunger.keys()[party.band_hunger], strength_tier,
			VisitorTypes.BandNature.keys()[party.band_nature], party.band_attitude,
			VisitorTypes.BandAttitude.keys()[BandVisitService.attitude_tier(party)],
			int(party.members[0].get("health", 0.0)) if not party.members.is_empty() else 0])
	return true


# Adulti fertili e maturi del villaggio: la misura della banda (gli anziani non contano).
static func count_fighting_adults(context: RandomEventContext) -> int:
	var adults := 0
	for member in context.human_individuals:
		var band := GameContext.age_band_for(member, context.game_data)
		if band == HumanTypes.AgeBand.FERTILE_ADULT or band == HumanTypes.AgeBand.MATURE_ADULT:
			adults += 1
	return adults


# Dal BAND_MIN_RATIO al BAND_MAX_RATIO di `adults`, arrotondato, tra BAND_MIN_SIZE e BAND_MAX_SIZE.
static func roll_band_size(adults: int) -> int:
	var ratio := randf_range(BAND_MIN_RATIO, BAND_MAX_RATIO)
	return clampi(roundi(float(adults) * ratio), BAND_MIN_SIZE, BAND_MAX_SIZE)


# Indole e atteggiamento (2026-12-03, richiesta utente — prima un solo "umore" col carattere a caso dentro): l'indole è la
# natura della banda, a caso (NATURE_CHANCES, nell'ordine di VisitorTypes.BandNature); l'atteggiamento all'arrivo è un
# punteggio = fame (ATTITUDE_FROM_HUNGER) + indole (ATTITUDE_FROM_NATURE). Dal 2026-12-13 (richiesta utente — la banda non
# conosce le nostre forze) la forza rispetto al villaggio non conta più: la forza le si fa vedere con "Mostrati in forze".
# Le fasce a parole e l'attacco a fine sosta: BandVisitService.
const NATURE_CHANCES := [0.25, 0.5, 0.25]
const ATTITUDE_FROM_HUNGER := [0, 1, 2]
const ATTITUDE_FROM_NATURE := [-1, 0, 1]


static func roll_nature() -> int:
	var roll := randf()
	for nature in range(NATURE_CHANCES.size()):
		roll -= float(NATURE_CHANCES[nature])
		if roll < 0.0:
			return nature
	return VisitorTypes.BandNature.NEUTRAL


static func attitude_score(hunger: int, nature: int) -> int:
	var score := 0
	if hunger >= 0 and hunger < ATTITUDE_FROM_HUNGER.size():
		score += int(ATTITUDE_FROM_HUNGER[hunger])
	if nature >= 0 and nature < ATTITUDE_FROM_NATURE.size():
		score += int(ATTITUDE_FROM_NATURE[nature])
	return score


# Fame della banda nella stagione `season` (HUNGER_BY_SEASON), un valore di VisitorTypes.BandHunger.
static func roll_hunger(season: GameTypes.Season) -> int:
	var chances: Array = HUNGER_BY_SEASON.get(season, HUNGER_BY_SEASON[GameTypes.Season.SPRING])
	var roll := randf()
	for i in range(chances.size()):
		roll -= float(chances[i])
		if roll < 0.0:
			return i
	return chances.size() - 1


# Pesi di partenza della banda: WEAPON_WEIGHTS delle armi conosciute dal villaggio (`known`) più il minimo dell'epoca
# `era_name`; con STEP_AHEAD_CHANCE anche la più debole delle sconosciute a STEP_AHEAD_WEIGHT. Mai vuoto: senza niente,
# tutte.
static func allowed_weapon_weights(known: Array[String], era_name: String) -> Dictionary:
	var weights: Dictionary = {}
	for weapon in WEAPON_WEIGHTS:
		if known.has(String(weapon)) or (ERA_MIN_WEAPONS.get(era_name, []) as Array).has(weapon):
			weights[weapon] = float(WEAPON_WEIGHTS[weapon])
	if weights.is_empty():
		return WEAPON_WEIGHTS.duplicate()
	if randf() < STEP_AHEAD_CHANCE:
		var step_ahead := ""
		var weakest := INF
		for weapon in WEAPON_WEIGHTS:
			if weights.has(weapon):
				continue
			var power := BandVisitService.weapon_power(String(weapon))
			if power > 0.0 and power < weakest:
				weakest = power
				step_ahead = String(weapon)
		if step_ahead != "":
			weights[step_ahead] = STEP_AHEAD_WEIGHT
			if DebugLogging.ENABLED:
				print("[BAND] Un passo avanti: la banda porta anche %s, che il villaggio non conosce." % step_ahead)
	return weights


# Pesi delle armi di una banda: quelli di partenza (`base`) ognuno per un fattore a caso tra BAND_WEIGHT_FACTOR_MIN e _MAX.
static func roll_band_weights(base: Dictionary = WEAPON_WEIGHTS) -> Dictionary:
	var weights: Dictionary = {}
	for weapon in base:
		weights[weapon] = float(base[weapon]) * randf_range(BAND_WEIGHT_FACTOR_MIN, BAND_WEIGHT_FACTOR_MAX)
	return weights


# Arma a caso secondo `weights` (arma -> peso; di base WEAPON_WEIGHTS).
static func roll_weapon(weights: Dictionary = WEAPON_WEIGHTS) -> String:
	var total := 0.0
	for weight in weights.values():
		total += float(weight)
	var roll := randf() * total
	var last := ""
	for weapon in weights:
		last = String(weapon)
		roll -= float(weights[weapon])
		if roll < 0.0:
			return last
	return last


# Prima metà della fascia fertile maschile (con gli stessi margini delle famiglie in arrivo): uomini giovani.
static func _young_age_range(game_data: GameData) -> Vector2i:
	var durations: Array[float] = game_data.era_effective_age_band_durations_male if game_data != null else [] as Array[float]
	var fertile := FamilyArrivalEvent._fertile_age_range(durations)
	return Vector2i(fertile.x, maxi(fertile.x, (fertile.x + fertile.y) / 2))
