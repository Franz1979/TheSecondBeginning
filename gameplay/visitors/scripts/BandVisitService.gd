class_name BandVisitService
extends RefCounted

# Sosta della banda (2026-12-01, richiesta utente — filone militare, passo 1a: arriva, si ferma a distanza, riparte).
# Stateless, funzioni statiche. Girato ogni secondo reale da GameSimulation.tick_second con il momento di gioco `now` (in
# giorni), accanto a MerchantVisitService.tick. Una banda ferma (fase STAYING, VisitorService._on_target_reached) riceve
# al primo giro il suo momento di partenza (VisitorParty.depart_day, salvato) e l'avviso d'arrivo; passato quello riparte
# verso il bordo (VisitorService.dismiss) e sparisce. Per ora non fa altro: scelte del giocatore, umore e razzia verranno
# nei passi successivi.

# Giorni di gioco di sosta, a caso tra i due estremi (richiesta utente: 2-3 giorni).
const STAY_DAYS_MIN: float = 2.0
const STAY_DAYS_MAX: float = 3.0
# Banda che non tratta (2026-12-13, BandTalkService.refuses_talk): guarda il villaggio circa una giornata, poi attacca.
const NO_TALK_STAY_DAYS: float = 1.0

# Grido della banda all'arrivo, per attirare l'attenzione (2026-12-01, richiesta utente: band_call.wav): lo imposta
# GameScene (stesso schema di MerchantVisitService.arrival_emitter). Riceve la VisitorParty.
static var arrival_emitter: Callable = Callable()
# Attacco della banda (2026-12-03, richiesta utente — la prima razzia subita fa scoprire Difesa del villaggio): lo imposta
# GameScene (scoperta BAND_RAID_SUFFERED). Riceve la VisitorParty. Chiamato quando una banda che ha attaccato (anche senza
# niente da prendere) esce dalla mappa (BandRaidService.raid_left; 2026-12-04, richiesta utente: prima all'attacco, e la
# scoperta copriva gli avvisi della razzia).
static var raid_emitter: Callable = Callable()


# Log TEMPORANEO (2026-12-01, prova dell'utente: banda ferma subito sul bordo, nella nebbia): perché si è fermata.
# Motivo ("vista dal villaggio" se la microcella è nel raggio di vista adesso, altrimenti "distanza minima"), ultimo giorno in cui
# la nebbia l'ha vista contro oggi, distanza dal centro, abitanti entro STOP_LOG_RADIUS (coordinate globali, anche dalle
# macrocelle accanto) e il più vicino. Da togliere quando la fermata è verificata.
const STOP_LOG_RADIUS: float = 10.0


static func log_stop_reason(party: VisitorParty, live_cells: Dictionary, today: int, individuals: Array[HumanIndividual], world: World = null) -> void:
	if not DebugLogging.ENABLED:
		return
	var microcell := Vector2i(party.position.floor())
	var last_seen := -1
	var has_memory := false
	if live_cells.has(party.macro_coords):
		var cell: LiveMacroCell = live_cells[party.macro_coords]
		if cell.fog_of_war_renderer != null and cell.fog_of_war_renderer.fog_of_war_memory != null:
			has_memory = true
			last_seen = int(cell.fog_of_war_renderer.fog_of_war_memory.last_seen_by_position.get(microcell, -1))
	var seen := VisitorService.is_visible_now(live_cells, party.macro_coords, party.position)
	var edge := VisitorService.band_edge_distance(party, world) if world != null else INF
	var edge_building := VisitorService.band_edge_building(party, world) if world != null else null
	var edge_label := "%s #%d" % [edge_building.building_type_name, edge_building.id] if edge_building != null else "nessuno"
	var band_global := Vector2(party.macro_coords) * float(World.WIDTH) + party.position
	var near := 0
	var nearest_distance := INF
	var nearest_label := "nessuno"
	for member in individuals:
		var member_global := Vector2(member.home_macro_coords) * float(World.WIDTH) + member.position
		var distance := member_global.distance_to(band_global)
		if distance <= STOP_LOG_RADIUS:
			near += 1
		if distance < nearest_distance:
			nearest_distance = distance
			nearest_label = "#%d %s a %.1f (macrocella %s, %s)" % [member.id, member.name, distance, str(member.home_macro_coords), str(member.position.floor())]
	print("[BAND] Banda #%d ferma: bordo del villaggio (%s) a %.1f (fermata a %.1f, atteggiamento %s); vista adesso %s; microcella %s, distanza dal centro %.1f; nebbia: memoria %s, vista l'ultima volta il giorno %d, oggi %d; abitanti entro %d: %d; il più vicino: %s." % [
		party.id, edge_label, edge, VisitorService.band_stop_distance(party), str(party.band_attitude), "sì" if seen else "no", str(microcell), party.position.distance_to(party.target_point),
		"presente" if has_memory else "ASSENTE", last_seen, today, int(STOP_LOG_RADIUS), near, nearest_label])


# --- Armamento e forza (2026-12-03, richiesta utente — parole nella finestra della banda, niente dettagli) ---
# Valore di un'arma = il suo attack_power nel .tres; per un'arma a munizioni (l'arco) quello della munizione migliore
# (le frecce), come HuntService.get_attack_power. Armamento = media per uomo della banda; forza = somma. La forza del
# villaggio: i difensori (adulti fertili, maturi e anziani) prendono le armi del villaggio (in mano e nelle scorte, solo
# quelle che una banda può portare: BandVisitEvent.WEAPON_WEIGHTS; l'arco solo con delle frecce) dalla più forte in giù,
# una a testa; chi resta senza vale BARE_HANDS_POWER.
const ARMAMENT_POOR_BELOW: float = 11.0
const ARMAMENT_WELL_ABOVE: float = 15.0
const BARE_HANDS_POWER: float = 1.0
const STRENGTH_WEAKER_BELOW: float = 0.7
const STRENGTH_STRONGER_ABOVE: float = 1.3


# Valore di `weapon_name`. `available` (nome -> quantità), se dato, limita le munizioni a quelle presenti (0 se nessuna).
static func weapon_power(weapon_name: String, available: Variant = null) -> float:
	var rules := CaloricCalculator.get_caloric_source_rules(weapon_name)
	if rules == null:
		return 0.0
	if rules.required_ammo_category < 0:
		return rules.attack_power
	var best := 0.0
	for ammo_name in ToolGateService.get_tools_covering(rules.required_ammo_category):
		if available != null and int((available as Dictionary).get(ammo_name, 0)) <= 0:
			continue
		var ammo_rules := CaloricCalculator.get_caloric_source_rules(ammo_name)
		if ammo_rules != null:
			best = maxf(best, ammo_rules.attack_power)
	return best


# Arma più comune nella banda ("" se tutti a mani nude): l'icona dell'Equipaggiamento nella finestra.
static func main_weapon(party: VisitorParty) -> String:
	var counts: Dictionary = {}
	var best := ""
	for member in party.members:
		var weapon := String(member.get("weapon", ""))
		if weapon == "":
			continue
		counts[weapon] = int(counts.get(weapon, 0)) + 1
		if best == "" or int(counts[weapon]) > int(counts[best]):
			best = weapon
	return best


static func band_armament(party: VisitorParty) -> float:
	if party.members.is_empty():
		return 0.0
	return band_strength(party) / float(party.members.size())


static func band_strength(party: VisitorParty) -> float:
	var total := 0.0
	for member in party.members:
		var weapon := String(member.get("weapon", ""))
		total += weapon_power(weapon) if weapon != "" else BARE_HANDS_POWER
	return total


# Attrezzi del villaggio: nome -> quantità, quelli in mano (cintura) più le scorte (VillageStockService).
static func village_tool_pool(world: World, individuals: Array[HumanIndividual]) -> Dictionary:
	var pool: Dictionary = {}
	for member in individuals:
		for slot in range(member.get_tool_slot_count()):
			var tool_name := member.get_equipped_tool(slot)
			if tool_name != "":
				pool[tool_name] = int(pool.get(tool_name, 0)) + 1
	var stock := VillageStockService.get_village_stock(world)
	for resource_name in stock:
		pool[resource_name] = int(pool.get(resource_name, 0)) + int(stock[resource_name])
	return pool


# Armi che il villaggio conosce (2026-12-03, richiesta utente — armi delle bande della stessa epoca): tra quelle che una
# banda può portare (BandVisitEvent.WEAPON_WEIGHTS), quelle che ha già (in mano o nelle scorte) o che sa fabbricare:
# una delle loro postazioni (recipe_workstation_types) ha le idee richieste già completate (come
# GameScene._building_type_availability). Il fuoco non chiede idee: lancia di legno e coltello si conoscono da subito.
static func known_weapons(folk: Folk, pool: Dictionary) -> Array[String]:
	var known: Array[String] = []
	for weapon in BandVisitEvent.WEAPON_WEIGHTS:
		var weapon_name := String(weapon)
		if int(pool.get(weapon_name, 0)) > 0 or _can_craft(weapon_name, folk):
			known.append(weapon_name)
	return known


static func _can_craft(resource_name: String, folk: Folk) -> bool:
	var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	if rules == null:
		return false
	for workstation in rules.recipe_workstation_types:
		var building_rules := BuildingCalculator.get_building_rules(String(workstation))
		if building_rules == null:
			continue
		var unlocked := true
		for idea_id in [building_rules.required_idea_id, building_rules.also_required_idea_id]:
			if idea_id != "" and (folk == null or not folk.completed_ideas.has(idea_id)):
				unlocked = false
		if unlocked:
			return true
	return false


# [forza, difensori, armati]: forza del villaggio, quanti difensori, quanti di loro hanno un'arma.
static func village_strength(game_data: GameData, world: World, individuals: Array[HumanIndividual]) -> Array:
	var defenders := 0
	for member in individuals:
		var age_band := GameContext.age_band_for(member, game_data)
		if age_band == HumanTypes.AgeBand.FERTILE_ADULT or age_band == HumanTypes.AgeBand.MATURE_ADULT \
				or age_band == HumanTypes.AgeBand.OLD:
			defenders += 1
	var pool := village_tool_pool(world, individuals)
	var powers: Array[float] = []
	for weapon in BandVisitEvent.WEAPON_WEIGHTS:
		var quantity := mini(int(pool.get(weapon, 0)), defenders)
		var power := weapon_power(String(weapon), pool)
		if power <= 0.0:
			continue
		for k in range(quantity):
			powers.append(power)
	powers.sort()
	powers.reverse()
	var armed := mini(powers.size(), defenders)
	var total := float(defenders - armed) * BARE_HANDS_POWER
	for i in range(armed):
		total += powers[i]
	return [total, defenders, armed]


# Forza della banda rispetto al villaggio: -1 più deboli, 0 pari, 1 più forti (STRENGTH_WEAKER_BELOW/_STRONGER_ABOVE).
static func strength_tier(party: VisitorParty, game_data: GameData, world: World, individuals: Array[HumanIndividual]) -> int:
	return _strength_tier_of(band_strength(party), float(village_strength(game_data, world, individuals)[0]))


static func _strength_tier_of(strength: float, village_total: float) -> int:
	var ratio := strength / village_total if village_total > 0.0 else INF
	if ratio < STRENGTH_WEAKER_BELOW:
		return -1
	if ratio > STRENGTH_STRONGER_ABOVE:
		return 1
	return 0


# Momento della visita per la finestra (2026-12-03, richiesta utente): "staying" (in arrivo o in sosta: stato e scelte),
# "raiding" (stato, senza scelte), "leaving" (resoconto: esito e bottino, report()).
static func dialog_view(party: VisitorParty) -> String:
	match party.phase:
		VisitorTypes.Phase.RAIDING:
			return "raiding"
		VisitorTypes.Phase.LEAVING:
			return "leaving"
	return "staying"


# Resoconto della visita: "outcome_text" (frase), "loot" (nome -> quantità, totale) e "by_building" (Array di
# [nome dell'edificio tradotto, nome -> quantità]).
static func report(party: VisitorParty) -> Dictionary:
	var by_building: Array = []
	for key in party.band_loot_by_building:
		var entry: Dictionary = party.band_loot_by_building[key]
		by_building.append([GameContext.tr_text("building_" + String(entry.get("type", ""))), entry.get("loot", {})])
	return {
		"outcome_text": GameContext.tr_text(OUTCOME_KEYS[party.band_outcome])
			if party.band_outcome > 0 and party.band_outcome < OUTCOME_KEYS.size() else "",
		"loot": party.band_loot,
		# Pagata (2026-12-06): non è bottino ma quanto le abbiamo dato.
		"loot_label": "band_report_tribute" if party.band_outcome == VisitorTypes.BandOutcome.PAID else "band_report_loot",
		"by_building": by_building,
		"burned": BandRaidService.burned_text(party.band_burned),
		"kidnapped": BandRaidService.kidnapped_text(party.band_kidnapped),
		# Scontro (2026-12-07): uccisi, feriti, liberati, nemici caduti e scappati feriti.
		"combat": BandFightService.report_lines(party.band_combat),
	}


const DEFENSE_IDEA_ID := "village_defense"


# Frase dell'esito per VisitorTypes.BandOutcome (NONE senza frase).
const OUTCOME_KEYS: Array[String] = ["", "band_outcome_left_in_peace", "band_outcome_raid_success", "band_outcome_raid_empty",
	"band_outcome_nothing_to_take", "band_outcome_repelled_by_walls", "band_outcome_paid", "band_outcome_repelled_by_fight",
	"band_outcome_repelled_by_show"]


# Consegnato tutto quello che chiedevano (2026-12-06, Accettiamo): la banda si porta via le merci (BandTalkService.TRIBUTE)
# e se ne va in pace, avviso marrone; esperienza militare nessuna.
static func _leave_paid(party: VisitorParty, game_data: GameData, world: World, now: float, effects: GameEffects,
		individuals: Array[HumanIndividual]) -> void:
	BandTalkService.recall_talker(party, individuals)
	party.band_loot = (party.band_talk.get(BandTalkService.TRIBUTE, {}) as Dictionary).duplicate()
	party.band_outcome = VisitorTypes.BandOutcome.PAID
	BandHistoryService.record_outcome(game_data, party, now)
	if DebugLogging.ENABLED:
		print("[BAND] Banda #%d: pagata con %s, se ne va in pace." % [party.id, str(party.band_loot)])
	if effects != null:
		effects.notify(NotificationTypes.NotificationPopupType.BAND_LEFT, GameContext.tr_text("notification_band_paid"), false,
			NotificationTypes.target_party(party.id))
	if VisitorService.dismiss(party, world) and DebugLogging.ENABLED:
		print("[BAND] Banda #%d riparte verso %s." % [party.id, str(party.exit_point)])


# Fuggita davanti allo schieramento (2026-12-12, Mostrati in forze passo 3): a mani vuote, conta come razzia respinta
# (fiducia nel capo e voto Razzie), esperienza militare +8, avviso.
static func _leave_shown(party: VisitorParty, game_data: GameData, world: World, now: float, effects: GameEffects,
		individuals: Array[HumanIndividual]) -> void:
	BandTalkService.recall_talker(party, individuals)
	party.band_loot = {}
	party.band_outcome = VisitorTypes.BandOutcome.REPELLED_BY_SHOW
	BandHistoryService.record_outcome(game_data, party, now)
	MilitaryExperienceService.add_show_force(world)
	if DebugLogging.ENABLED:
		print("[BAND] Banda #%d: fugge davanti allo schieramento." % party.id)
	if effects != null:
		effects.notify(NotificationTypes.NotificationPopupType.BAND_REPELLED,
			GameContext.tr_text("notification_band_show_force_fled"), false, NotificationTypes.target_party(party.id))
	VisitorService.dismiss(party, world)


# Contenuto della finestra della banda (BandDialog.open_band), frasi già tradotte, numeri solo nel log [BAND]:
# "armament" (frase), "strength" (frase), "strength_tier" (-1 più deboli, 0 pari, 1 più forti: la bilancia),
# "hunger" (VisitorTypes.BandHunger, -1 se sconosciuta: la ciotola) e "hunger_text" (frase, "" se sconosciuta).
static func describe(party: VisitorParty, game_data: GameData, world: World, individuals: Array[HumanIndividual]) -> Dictionary:
	var armament := band_armament(party)
	var strength := band_strength(party)
	var village: Array = village_strength(game_data, world, individuals)
	var village_total: float = village[0]
	var ratio := strength / village_total if village_total > 0.0 else INF
	var armament_key := "band_armament_armed"
	if armament < ARMAMENT_POOR_BELOW:
		armament_key = "band_armament_poor"
	elif armament > ARMAMENT_WELL_ABOVE:
		armament_key = "band_armament_well"
	var tier := _strength_tier_of(strength, village_total)
	var strength_key: String = {-1: "band_strength_weaker", 0: "band_strength_equal", 1: "band_strength_stronger"}[tier]
	if DebugLogging.ENABLED:
		print("[BAND] Banda #%d: armamento %.1f per uomo (%s), forza %.0f; villaggio %.0f (%d difensori, %d armati): rapporto %.2f (%s)." % [
			party.id, armament, armament_key, strength, village_total, int(village[1]), int(village[2]), ratio, strength_key])
	# Fame (2026-12-03, VisitorParty.band_hunger): nessuna riga per una banda salvata prima che ci fosse.
	var hunger := party.band_hunger if party.band_hunger >= 0 and party.band_hunger < HUNGER_KEYS.size() else -1
	return {
		"armament": GameContext.tr_text(armament_key),
		"strength": GameContext.tr_text(strength_key),
		"strength_tier": tier,
		"hunger": hunger,
		"hunger_text": GameContext.tr_text(HUNGER_KEYS[hunger]) if hunger >= 0 else "",
		"view": dialog_view(party),
		# "Mostrati in forze" solo con Difesa del villaggio (2026-12-03, richiesta utente).
		"has_defense": has_defense(),
		"report": report(party),
		"main_weapon": main_weapon(party),
		"nature": party.band_nature if party.band_nature >= 0 and party.band_nature < NATURE_KEYS.size() else -1,
		"nature_text": GameContext.tr_text(NATURE_KEYS[party.band_nature])
			if party.band_nature >= 0 and party.band_nature < NATURE_KEYS.size() else "",
		"attitude": attitude_tier(party),
		"attitude_text": GameContext.tr_text(ATTITUDE_KEYS[attitude_tier(party)]) if attitude_tier(party) >= 0 else "",
		# Parlaci (2026-12-06, BandTalkService).
		"talking": BandTalkService.is_talking(individuals, party),
		"talker_name": BandTalkService.talker_name(individuals, party),
		"talked": BandTalkService.has_talked(party),
		"demand": BandTalkService.demand(party),
		"stock": BandTalkService.village_stock(party, world) if BandTalkService.has_talked(party) else {},
		# Accettiamo (2026-12-06): accordo preso; cosa manca per poterlo prendere (testo, "" = c'è tutto).
		"accepted": BandTalkService.is_accepted(party),
		# Già portati alla banda dopo Accettiamo (2026-12-12, richiesta utente): nome -> quantità.
		"delivered": party.deal.get(MerchantVisitService.DEAL_DELIVERED, {}) if BandTalkService.is_accepted(party) else {},
		"missing_text": BandRaidService.loot_text(BandTalkService.missing(party, world)) if BandTalkService.has_talked(party) else "",
		"refused": bool(party.band_talk.get(BandTalkService.REFUSED, false)),
		"has_chief": BandTalkService.has_chief(),
		# Contrattiamo (2026-12-12, passo C1): solo se a parlare è stato il capo.
		"chief_talked": BandTalkService.chief_talked(party),
		# Contrattiamo (passo C2): si può ora; già fatto (una sola offerta per banda).
		"can_bargain": BandBargainService.can_bargain(party),
		"bargained": BandBargainService.has_bargained(party),
		# Mostrati in forze (2026-12-12, passo 1): perché è spento ("" = si può) e se è già stato fatto.
		"show_force_rejection": BandShowForceService.rejection_key(party, individuals, game_data),
		"show_force_called": BandShowForceService.was_called(party),
		# Banda che non tratta (2026-12-13): Parlaci spento e una riga nella finestra.
		"refuses_talk": BandTalkService.refuses_talk(party),
		# Nome e ritorno (2026-12-13, BandReturnService): titolo della finestra e riga "Li conosciamo".
		"name_text": BandReturnService.known_name_text(party),
		"rewarded": party.band_rewarded,
		# Giorni di cibo oggi e se accettiamo (2026-12-13, passo 2): solo dopo la richiesta e prima di accettare.
		"food_days": BandTalkService.food_days(party, game_data, world, individuals)
			if BandTalkService.has_talked(party) and not BandTalkService.is_accepted(party) else [],
	}


# Riga della fame per VisitorTypes.BandHunger.
const HUNGER_KEYS: Array[String] = ["band_hunger_fed", "band_hunger_hungry", "band_hunger_desperate"]
# Atteggiamento a parole (2026-12-03): punteggio fino a ATTITUDE_CURIOUS_MAX curiosi, da ATTITUDE_HOSTILE_FROM ostili, in
# mezzo diffidenti. -1 se la banda non ha atteggiamento.
const ATTITUDE_CURIOUS_MAX: int = -1
const ATTITUDE_HOSTILE_FROM: int = 2


static func attitude_tier(party: VisitorParty) -> int:
	return attitude_tier_of_score(party.band_attitude)


# Anche per lo storico (BandHistoryService.entry_info), che conserva solo il punteggio.
static func attitude_tier_of_score(score: int) -> int:
	if score == VisitorParty.BAND_ATTITUDE_UNKNOWN:
		return -1
	if score <= ATTITUDE_CURIOUS_MAX:
		return VisitorTypes.BandAttitude.CURIOUS
	if score >= ATTITUDE_HOSTILE_FROM:
		return VisitorTypes.BandAttitude.HOSTILE
	return VisitorTypes.BandAttitude.WARY


# Razzia sempre a fine sosta (2026-12-04, richiesta utente: una banda che arriva e se ne va senza conseguenze è un evento
# sprecato; prima un tiro sull'atteggiamento, ~2 volte su 3). Sarà il villaggio a evitarla, con Avvicinati (Parlaci,
# Mostrati in forze: da fare); indole e atteggiamento decideranno il prezzo della pace e la durezza della razzia.
static func will_raid(_party: VisitorParty) -> bool:
	return true


# Il villaggio sa trattare con le bande (2026-12-04): idea «Difesa del villaggio», scoperta alla prima razzia. Prima, la
# finestra mostra solo il primo incontro (testo ed Esci) e l'avviso d'arrivo invita a osservarli.
static func has_defense() -> bool:
	return GameSettings.active_human_folk != null and GameSettings.active_human_folk.completed_ideas.has(DEFENSE_IDEA_ID)


# Righe dell'atteggiamento (VisitorTypes.BandAttitude) e dell'indole (VisitorTypes.BandNature).
const ATTITUDE_KEYS: Array[String] = ["band_attitude_curious", "band_attitude_wary", "band_attitude_hostile"]
const NATURE_KEYS: Array[String] = ["band_nature_peaceful", "band_nature_neutral", "band_nature_warlike"]


static func tick(game_data: GameData, world: World, now: float, effects: GameEffects = null,
		individuals: Array[HumanIndividual] = []) -> void:
	if game_data == null or game_data.visitor_parties.is_empty():
		return
	for party in game_data.visitor_parties:
		if party.party_type != VisitorTypes.PartyType.BAND:
			continue
		# Chi vede i razziatori scappa (2026-12-04), finché razziano o fuggono col bottino.
		if party.phase == VisitorTypes.Phase.RAIDING:
			BandRaidService.scare_villagers(party, individuals, world, game_data, now)
			# Rapimenti (2026-12-06): chi capita a tiro durante la razzia; non dalla banda voltata a combattere (2026-12-13).
			if not BandRaidService.is_recalled(party):
				BandRaidService.try_kidnap(party, individuals, game_data, now)
		elif party.band_fleeing:
			# Lotta del rapito (2026-12-08): la banda se ne va, chi lotta ancora viene portato via.
			BandFightService.end_struggles(party, individuals, game_data)
			# Razzia finita (2026-12-07): nessuno scappa più, ma tutti stanno a distanza dalla banda che se ne va.
			BandRaidService.keep_clear(party, individuals, world, game_data)
		# Scontri uno contro uno (2026-12-07, passo 2a — BandFightService): uno scambio al secondo.
		if party.phase == VisitorTypes.Phase.RAIDING:
			BandFightService.tick(party, individuals, world, game_data, now)
		# Razzia finita (2026-12-03): tutti hanno il loro carico, la banda fugge; avviso col bottino.
		if party.phase == VisitorTypes.Phase.RAIDING:
			# Attacco del capo (2026-12-13, raduno passo 3): finché i suoi uomini combattono o sono a portata, la banda resta.
			if RallyService.holds_band(party, individuals):
				continue
			# Varco nelle mura (2026-12-06, passo 2a — BandBreachService): se si apre una via chi è a mani vuote riparte;
			# arrivati tutti al varco, avviso rosso; finita la pazienza la razzia finisce come sempre (sotto).
			if BandBreachService.is_active(party):
				if BandBreachService.resume_if_open(party, world):
					continue
				var arrived_day := float(party.band_breach.get(BandBreachService.ARRIVED_DAY, -1.0))
				if arrived_day < 0.0:
					if BandBreachService.all_arrived(party):
						party.band_breach[BandBreachService.ARRIVED_DAY] = now
						# Pazienza (2c): una scadenza, che le perdite accorciano (BandBreachService.register_loss).
						party.band_breach[BandBreachService.DEADLINE_DAY] = now + BandBreachService.patience_days(party)
						if effects != null and not bool(party.band_breach.get(BandBreachService.NOTIFIED, false)):
							party.band_breach[BandBreachService.NOTIFIED] = true
							effects.notify(NotificationTypes.NotificationPopupType.BAND_BREACH,
								GameContext.tr_text(BandBreachService.notification_key(party)).format({"count": party.members.size()}),
								false, NotificationTypes.target_point(party.macro_coords, BandBreachService.breach_target(party)))
					continue
				if now < BandBreachService.deadline_day(party):
					continue
				if DebugLogging.ENABLED:
					print("[BAND] Banda #%d: pazienza finita davanti al varco, se ne va." % party.id)
				party.band_breach[BandBreachService.GIVEN_UP] = true
				for member in party.members:
					member["raid_done"] = true
			# Presi i carichi a portata (2026-12-06, passo 2a): se dietro le mura c'è altro e qualcuno è a mani vuote, varco.
			elif BandRaidService.all_done(party) and party.band_breach.is_empty() and not BandRaidService.is_recalled(party) \
					and BandBreachService.start(party, world):
				continue
			if BandRaidService.all_done(party):
				# Le mura hanno tenuto (2026-12-06, passo 2c): pazienza finita davanti al varco. A mani vuote = "Razzia
				# respinta dalle mura"; con qualcosa preso fuori = razzia riuscita, ma l'avviso dice che le mura hanno
				# tenuto. In tutti e due i casi esperienza militare +8 (al posto del +10 della razzia subita).
				var walls_held := not party.band_breach.is_empty() and bool(party.band_breach.get(BandBreachService.GIVEN_UP, false))
				var loot := BandRaidService.finish_raid(party, world)
				# Chi era scappato riprende il lavoro subito, non quando la banda esce dalla mappa (2026-12-07, richiesta
				# utente); resta lontano dalla banda (BandRaidService.keep_clear).
				DangerFleeService.end_danger(individuals, BandRaidService.danger_id(party))
				# Incendio alla partenza (2026-12-06): solo se le mura non li hanno respinti.
				if not walls_held and not BandRaidService.is_recalled(party):
					BandRaidService.burn_on_leave(party, world, game_data, now, effects)
				# Scontro (2026-12-07, passo 2a): a mani vuote e senza rapiti dopo aver combattuto = respinta combattendo.
				var fought := BandFightService.fought(party.band_combat)
				# Banda rotta (2026-12-07, BandFightService.REPORT_ROUTED): respinta combattendo anche col bottino o i rapiti.
				if BandFightService.is_routed(party):
					party.band_outcome = VisitorTypes.BandOutcome.REPELLED_BY_FIGHT
				elif loot.is_empty() and party.band_kidnapped.is_empty() and (walls_held or fought):
					party.band_outcome = VisitorTypes.BandOutcome.REPELLED_BY_FIGHT if fought 						else VisitorTypes.BandOutcome.REPELLED_BY_WALLS
				BandHistoryService.record_outcome(game_data, party, now)
				# Esperienza militare: una sola voce, al posto del +10 della razzia subita (decisione 2026-12-07).
				# Con la banda voltata a combattere (2026-12-13) conta la differenza con la prima partenza.
				if party.band_outcome == VisitorTypes.BandOutcome.REPELLED_BY_FIGHT:
					MilitaryExperienceService.add_for_band(world, party, MilitaryExperienceService.REPELLED_BY_FIGHT_GAIN,
						"la razzia respinta combattendo")
				elif fought:
					MilitaryExperienceService.add_for_band(world, party, MilitaryExperienceService.RAID_FOUGHT_GAIN, "la razzia combattuta")
				elif walls_held:
					MilitaryExperienceService.add_for_band(world, party, MilitaryExperienceService.WALLS_HELD_GAIN, "le mura che hanno tenuto")
				else:
					MilitaryExperienceService.add_for_band(world, party, MilitaryExperienceService.RAID_SUFFERED_GAIN, "la razzia subita")
				if effects != null and party.band_outcome == VisitorTypes.BandOutcome.REPELLED_BY_FIGHT:
					effects.notify(NotificationTypes.NotificationPopupType.BAND_REPELLED,
						GameContext.tr_text("notification_band_repelled_by_fight"), false, NotificationTypes.target_party(party.id))
				elif effects != null and fought:
					# Scontro (2026-12-07, richiesta utente): avviso generico, i dettagli (uccisi, feriti, liberati, nemici
					# caduti) nel resoconto che si apre quando escono dalla mappa.
					effects.notify(NotificationTypes.NotificationPopupType.BAND_RAID_LOOT,
						GameContext.tr_text("notification_band_raid_fought_kidnapped" if not party.band_kidnapped.is_empty()
							else "notification_band_raid_fought"), false, NotificationTypes.target_party(party.id))
				elif effects != null:
					# Il bottino in breve; il resoconto si apre da solo quando escono dalla mappa (GameScene._on_band_raid_suffered).
					# Con dei rapiti (2026-12-06, richiesta utente: un avviso solo, i nomi nel resoconto) l'avviso lo dice, al
					# posto degli altri.
					if not party.band_kidnapped.is_empty():
						effects.notify(NotificationTypes.NotificationPopupType.BAND_RAID_LOOT,
							GameContext.tr_text("notification_band_raid_kidnapped").format({"count": party.band_kidnapped.size()}),
							false, NotificationTypes.target_party(party.id))
					elif walls_held and loot.is_empty():
						effects.notify(NotificationTypes.NotificationPopupType.BAND_REPELLED,
							GameContext.tr_text("notification_band_repelled_by_walls"), false, NotificationTypes.target_party(party.id))
					elif walls_held:
						effects.notify(NotificationTypes.NotificationPopupType.BAND_RAID_LOOT,
							GameContext.tr_text("notification_band_raid_loot_walls_held").format({"loot": BandRaidService.loot_text(loot)}),
							false, NotificationTypes.target_party(party.id))
					else:
						effects.notify(NotificationTypes.NotificationPopupType.BAND_RAID_LOOT,
							GameContext.tr_text("notification_band_raid_loot").format({"loot": BandRaidService.loot_text(loot)})
							if not loot.is_empty() else GameContext.tr_text("notification_band_raid_empty"), false,
							NotificationTypes.target_party(party.id))
			continue
		if party.phase != VisitorTypes.Phase.STAYING:
			continue
		BandTalkService.log_talker_status(party, individuals, now)
		# Mostrati in forze (2026-12-12, passo 3): decisa la fuga, se ne vanno; deciso l'attacco, la razzia parte subito.
		var show_decision := String(party.band_talk.get(BandShowForceService.DECISION, ""))
		if show_decision != "" and not party.band_talk.has(BandShowForceService.APPLIED):
			party.band_talk[BandShowForceService.APPLIED] = true
			if show_decision == BandShowForceService.DECISION_FLEE:
				_leave_shown(party, game_data, world, now, effects, individuals)
				continue
			BandTalkService.recall_talker(party, individuals)
			if effects != null:
				effects.notify(NotificationTypes.NotificationPopupType.BAND_ATTACK,
					GameContext.tr_text("notification_band_show_force_attack"), false, NotificationTypes.target_party(party.id))
			if BandRaidService.start_raid(party, world):
				BandHistoryService.record_raid_start(game_data, party, now)
				continue
			# Niente da prendere: la fine sosta qui sotto chiude come sempre.
			party.depart_day = now
		# Parlaci (2026-12-06, richiesta utente): finché qualcuno viene a parlare, e poi per il tempo della risposta, la
		# banda aspetta anche oltre la fine della sosta.
		var talk_wait := BandTalkService.wait_for_talk(party, individuals, now, effects)
		# Accettiamo (2026-12-06): si aspetta la consegna; consegnato tutto = se ne va in pace; scaduto = razzia intera.
		var tribute := BandTalkService.tick_tribute(party, game_data, now, effects)
		if tribute == BandTalkService.TributeState.PAID:
			_leave_paid(party, game_data, world, now, effects, individuals)
			continue
		if tribute == BandTalkService.TributeState.WAITING:
			continue
		if party.depart_day < 0.0:
			var no_talk := BandTalkService.refuses_talk(party)
			var stay_days := NO_TALK_STAY_DAYS if no_talk else randf_range(STAY_DAYS_MIN, STAY_DAYS_MAX)
			party.depart_day = now + stay_days
			if DebugLogging.ENABLED:
				print("[BAND] Banda #%d resta %.1f giorni (partenza al giorno %.2f)." % [party.id, stay_days, party.depart_day])
			if arrival_emitter.is_valid():
				arrival_emitter.call(party)
			if effects != null and party.band_rewarded > 0:
				# Ritorno (2026-12-13, BandReturnService): il nome e quante volte ha preso qualcosa; rosso se non tratta.
				var returned_text := GameContext.tr_text("notification_band_returned").format({
					"name": GameContext.tr_text(party.band_name), "count": party.band_rewarded})
				if no_talk:
					returned_text += " " + GameContext.tr_text("notification_band_returned_no_talk")
				effects.notify(NotificationTypes.NotificationPopupType.BAND_ATTACK if no_talk
					else NotificationTypes.NotificationPopupType.BAND_ARRIVED, returned_text, false, NotificationTypes.target_party(party.id))
			elif effects != null and no_talk:
				# Banda che non tratta (2026-12-13): avviso rosso (pericolo) al posto di quello d'arrivo.
				effects.notify(NotificationTypes.NotificationPopupType.BAND_ATTACK,
					GameContext.tr_text("notification_band_arrived_no_talk").format({"count": party.members.size()}), false,
					NotificationTypes.target_party(party.id))
			elif effects != null:
				# Dopo Difesa del villaggio (2026-12-04): "per decidere cosa fare" invece di "per osservarli".
				effects.notify(NotificationTypes.NotificationPopupType.BAND_ARRIVED,
					GameContext.tr_text("notification_band_arrived_known" if has_defense() else "notification_band_arrived")
						.format({"count": party.members.size()}), false, NotificationTypes.target_party(party.id))
		elif (now >= party.depart_day and not talk_wait) or tribute == BandTalkService.TributeState.FAILED:
			# Fine sosta (2026-12-03, richiesta utente — passo 2, prima delle scelte del giocatore): attaccano o no secondo
			# l'atteggiamento finale. Per ora l'attacco è solo l'avviso; poi se ne vanno comunque.
			var attack := will_raid(party)
			# Chi stava venendo a parlare torna al lavoro (2026-12-06, BandTalkService).
			BandTalkService.recall_talker(party, individuals)
			if DebugLogging.ENABLED:
				print("[BAND] Banda #%d fine sosta: atteggiamento %d: %s." % [party.id, party.band_attitude,
					"ATTACCA" if attack else "se ne va"])
			if attack and effects != null:
				effects.notify(NotificationTypes.NotificationPopupType.BAND_ATTACK,
					GameContext.tr_text("notification_band_attack"), false, NotificationTypes.target_party(party.id))
			# Razzia (2026-12-03, passo 1: senza difesa): se c'è qualcosa da prendere; altrimenti se ne va.
			if attack and BandRaidService.start_raid(party, world):
				BandHistoryService.record_raid_start(game_data, party, now)
				continue
			party.band_outcome = VisitorTypes.BandOutcome.NOTHING_TO_TAKE if attack else VisitorTypes.BandOutcome.LEFT_IN_PEACE
			# Consegnato in parte e poi niente da razziare (2026-12-06): si portano via almeno quello.
			party.band_loot = (party.band_talk.get(BandTalkService.TRIBUTE, {}) as Dictionary).duplicate()
			BandHistoryService.record_outcome(game_data, party)
			# Attacco senza niente da prendere (2026-12-03, richiesta utente): un avviso che chiude quello d'attacco.
			if attack and effects != null:
				effects.notify(NotificationTypes.NotificationPopupType.BAND_RAID_NOTHING,
					GameContext.tr_text("notification_band_raid_nothing"), false, NotificationTypes.target_party(party.id))
			# Se ne va in pace (2026-12-03, richiesta utente: prima nessun avviso). Stile "arrivi" come l'arrivo.
			if not attack and effects != null:
				effects.notify(NotificationTypes.NotificationPopupType.BAND_LEFT, GameContext.tr_text("notification_band_left"), false,
					NotificationTypes.target_party(party.id))
			if VisitorService.dismiss(party, world) and DebugLogging.ENABLED:
				print("[BAND] Banda #%d riparte verso %s." % [party.id, str(party.exit_point)])
