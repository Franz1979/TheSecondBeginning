class_name VisitorParty
extends RefCounted

# Gruppo di visitatori estranei al villaggio (2026-09-27, richiesta utente — infrastruttura dei visitatori).
# Dato di partita (RefCounted, come GroundPile), salvato in GameData.visitor_parties. Finché resta un
# gruppo i membri NON sono HumanIndividual: sono solo descrizioni (vedi `members`), fuori da
# human_individuals e quindi da ogni servizio del villaggio (vitali, fame, statistiche, selezione, comandi).
# Gli individui veri nascono solo all'accoglienza (VisitorService.materialize_members).
#
# Coordinate: microcella continue, locali a `macro_coords` (stesso spazio di HumanIndividual.position).
# Il gruppo vive sempre e solo nella macrocella del villaggio: entra e esce dal suo bordo.

var id: int = 0
var party_type: VisitorTypes.PartyType = VisitorTypes.PartyType.MIGRANTS
var phase: VisitorTypes.Phase = VisitorTypes.Phase.ARRIVING
var macro_coords: Vector2i = Vector2i(-1, -1)
# Posizione del gruppo (centro della formazione) e direzione di marcia.
var position: Vector2 = Vector2.ZERO
var facing_direction: Vector2 = Vector2.RIGHT
var entry_point: Vector2 = Vector2.ZERO
# Uscita: valorizzata al rifiuto (VisitorService.dismiss), prima resta uguale all'ingresso.
var exit_point: Vector2 = Vector2.ZERO
# Destinazione corrente: il centro del villaggio in ARRIVING, l'uscita in LEAVING.
var target_point: Vector2 = Vector2.ZERO
# Momento di partenza in giorni di gioco (assoluti + frazione) per chi resta da solo (fase STAYING, i mercanti —
# MerchantVisitService): fissato al primo giro dopo l'arrivo; -1 = non ancora fissato. Salvato ("depart_day").
var depart_day: float = -1.0
# Inizio dell'attesa davanti a un ostacolo che chiude la meta (2026-12-05, richiesta utente: tempo massimo, poi mercanti e
# famiglie se ne vanno — VisitorService.tick_blocked), in giorni di gioco assoluti; -1 = non in attesa. Torna a -1 quando
# il gruppo riparte. Salvato ("blocked_since_day").
var blocked_since_day: float = -1.0
# Fame della banda (2026-12-03, VisitorTypes.BandHunger, tirata all'arrivo da BandVisitEvent): -1 per gli altri gruppi.
# Salvata ("band_hunger").
var band_hunger: int = -1
# Indole della banda (VisitorTypes.BandNature, -1 per le bande salvate prima che ci fosse). Salvata ("band_nature").
var band_nature: int = -1
# Atteggiamento della banda (2026-12-03): punteggio, all'arrivo forza + fame + indole (BandVisitEvent.attitude_score), poi
# spostato dalla scelta del giocatore; a parole con BandVisitService.attitude_tier. BAND_ATTITUDE_UNKNOWN per gli altri
# gruppi. Salvato ("band_attitude"); dalle partite col vecchio "band_mood" (fascia) si riprende un punteggio di quella fascia.
const BAND_ATTITUDE_UNKNOWN: int = -1000
const LEGACY_MOOD_SCORES := [-1, 0, 2]
var band_attitude: int = BAND_ATTITUDE_UNKNOWN
# Razzia (2026-12-03, BandRaidService): in fuga col bottino (più svelta della marcia) e il bottino (nome -> quantità).
# Salvati ("band_fleeing", "band_loot"). Nei membri: "raid_building" (id dell'edificio), "raid_done", "loot", salvati.
var band_fleeing: bool = false
var band_loot: Dictionary = {}
# Resoconto (2026-12-03): esito (VisitorTypes.BandOutcome) e bottino per edificio, "id" (String) -> {"type": tipo
# dell'edificio, "loot": nome -> quantità}, scritto da BandRaidService.step a ogni carico. Salvati ("band_outcome",
# "band_loot_by_building").
var band_outcome: int = VisitorTypes.BandOutcome.NONE
var band_loot_by_building: Dictionary = {}
# Edifici incendiati andandosene (2026-12-06, BandRaidService.burn_on_leave): tipi (building_type_name). Salvato ("band_burned").
var band_burned: Array[String] = []
# Rapiti (2026-12-06, BandRaidService.try_kidnap): {"name", "age", "individual_id" (2026-12-07)} per ognuno; chi viene
# liberato ne esce (BandRaidService.release_captive). Salvato ("band_kidnapped"). Nel membro che
# l'ha preso, "captive" = {"name", "sex", "age", "hair_color", "body_color" (html)} per il disegno (salvato).
var band_kidnapped: Array[Dictionary] = []
# Varco nelle mura durante la razzia (2026-12-06, passo 2a — BandBreachService): chiavi BandBreachService.BUILDING_ID,
# CELL_X/Y, KIND, ARRIVED_DAY, NOTIFIED, GIVEN_UP; {} = nessuno. Nei membri "siege_post", "siege_arrived",
# "siege_worker". Salvati ("band_breach" e nei membri).
var band_breach: Dictionary = {}
# Uomini della banda caduti (2026-12-06, passo 2c — BandBreachService.register_loss; oggi nessuno muore). Salvato.
var band_losses: int = 0
# Scontro della razzia (2026-12-07, passo 2a — BandFightService, chiavi REPORT_*): scontri, uccisi/feriti/liberati
# ({"name", "age"}), nemici caduti e scappati feriti. Salvato ("band_combat").
var band_combat: Dictionary = {}
# Prossimo giro di colpi dello scontro (2026-12-07, BandFightService.tick, giorno di gioco). Non salvato: dopo un
# caricamento il primo giro è subito.
var band_fight_next: float = -1.0
# Parlaci (2026-12-06 — BandTalkService): "talker_id", "talked", "demand" (nome -> quantità), "refused"; {} = nessuno
# ci ha parlato. Salvato ("band_talk").
var band_talk: Dictionary = {}
# Nome della banda (2026-12-13, BandReturnService): chiave tr(), se lo conosciamo (Parlaci o ritorno) e quante volte ha
# già preso qualcosa da noi prima di questa visita. Salvati ("band_name", "band_name_known", "band_rewarded").
var band_name: String = ""
var band_name_known: bool = false
var band_rewarded: int = 0
# Merci della carovana dei mercanti (2026-11-29, MerchantVisitService.roll_goods all'arrivo): nome risorsa -> quantità
# (int). Vuoto per gli altri gruppi. Salvato ("goods"); calerà con gli scambi.
var goods: Dictionary = {}
# Accordo di scambio in corso (2026-11-29, MerchantVisitService.agree_trade, chiavi DEAL_*); vuoto = nessuno. Salvato
# ("deal").
var deal: Dictionary = {}
# Idea dei suggerimenti del mercante (2026-11-29, MerchantVisitService.roll_thoughts; quanti nella riga THOUGHTS_KEY di
# goods). "" = nessuno. Salvato ("thought_idea_id").
var thought_idea_id: String = ""
# Domanda della carovana (2026-11-29, MerchantVisitService.roll_demand all'arrivo): merci cercate (pagate di più) e non
# volute (pagate meno). Salvate ("wanted_goods"/"unwanted_goods").
var wanted_goods: Array[String] = []
var unwanted_goods: Array[String] = []

# Descrizione dei membri, un Dictionary per membro:
#   "sex": HumanTypes.Sex, "age": int (età FISSA in anni, l'anno di nascita si calcola solo
#   all'accoglienza), "role": VisitorTypes.MemberRole, "hair_color"/"skin_color"/"clothing_color":
#   tratti d'aspetto (HumanTypes.*), sorteggiati alla creazione così la figura disegnata e l'individuo
#   accolto si somigliano, "offset": Vector2 (posto nella formazione, microcelle, nel riferimento della
#   direzione di marcia: x in avanti, y di lato), "partner_index"/"mother_index"/"father_index": indici
#   in questo stesso array (-1 = nessuno), trasformati in id veri all'accoglienza, "weapon": String (2026-12-01, solo
#   la banda: nome della risorsa dell'arma, "" = nessuna), "health": float (2026-12-06, solo i nemici, cioè la banda:
#   salute sulla scala degli abitanti, VisitorService.enemy_max_health; 0 per gli altri).
var members: Array[Dictionary] = []

# Percorso del punto centrale (2026-09-27, pathfinding step 5 — VisitorService.advance): waypoint (centri di microcella)
# verso path_target, calcolato con PathfindingService.find_path e ricalcolato se cambia target_point o un blocco della
# macrocella (path_block_version). NON salvato: al caricamento path_planned è false e si ricalcola dal punto attuale.
var path: Array[Vector2] = []
var path_target: Vector2 = Vector2.ZERO
var path_planned: bool = false
var path_block_version: int = -1
# Destinazione chiusa da un ostacolo (2026-12-05, richiesta utente: nessuno attraversa gli ostacoli, visitatori compresi):
# il percorso porta alla microcella raggiungibile più vicina alla meta e il gruppo si ferma qui ad aspettare che si apra
# un passaggio (cambio di blocco → ricalcolo). Vector2.INF = meta raggiungibile. NON salvato, come il percorso.
var path_stop: Vector2 = Vector2.INF
# Fermo a path_stop (2026-12-05): l'avviso "aprite il cancello" esce una volta per attesa (VisitorService.tick_blocked).
# NON salvati: dopo un caricamento l'avviso può uscire di nuovo.
var blocked_waiting: bool = false
var blocked_notified: bool = false
# Secondo avviso a metà dell'attesa massima già dato (VisitorService.tick_blocked). NON salvato.
var blocked_reminded: bool = false
# Carovana in fila indiana (2026-11-29, VisitorService._record_trail): ultime posizioni della testa, per chi la segue.
# NON salvata: al caricamento i membri ripartono dalle loro posizioni salvate ("pos" nei membri) e la scia si rifà.
var trail: Array[Vector2] = []
# Ripartenza della carovana (VisitorService._regroup_caravan): false finché la fila non è ricomposta. Salvato.
var queue_formed: bool = true
# Centro dello spiazzo dell'accampamento (fissato all'arrivo; INF = mai arrivati). Salvato.
var camp_center: Vector2 = Vector2.INF


func to_save_data() -> Dictionary:
	var members_data: Array = []
	for member in members:
		var offset: Vector2 = member.get("offset", Vector2.ZERO)
		var member_pos: Vector2 = member.get("pos", Vector2.INF)
		var member_face: Vector2 = member.get("face", Vector2.RIGHT)
		members_data.append({
			"has_pos": member.has("pos"),
			"pos_x": member_pos.x if member.has("pos") else 0.0,
			"pos_y": member_pos.y if member.has("pos") else 0.0,
			"face_x": member_face.x,
			"face_y": member_face.y,
			"sex": int(member.get("sex", 0)),
			"age": int(member.get("age", 0)),
			"role": int(member.get("role", 0)),
			"hair_color": int(member.get("hair_color", 0)),
			"skin_color": int(member.get("skin_color", 0)),
			"clothing_color": int(member.get("clothing_color", 0)),
			"offset_x": offset.x,
			"offset_y": offset.y,
			"partner_index": int(member.get("partner_index", -1)),
			"mother_index": int(member.get("mother_index", -1)),
			"father_index": int(member.get("father_index", -1)),
			"weapon": String(member.get("weapon", "")),
			"health": float(member.get("health", 0.0)),
			"ammo": String(member.get("ammo", "")),
			"ammo_uses": int(member.get("ammo_uses", 0)),
			"combat": (member.get("combat", {}) as Dictionary).duplicate(),
			"raid_building": int(member.get("raid_building", -1)),
			"raid_done": bool(member.get("raid_done", true)),
			"loot": (member.get("loot", {}) as Dictionary).duplicate(),
			"loot_hours": float(member.get("loot_hours", 0.0)),
			"has_siege_post": member.has("siege_post"),
			"siege_x": (member.get("siege_post", Vector2.ZERO) as Vector2).x,
			"siege_y": (member.get("siege_post", Vector2.ZERO) as Vector2).y,
			"siege_arrived": bool(member.get("siege_arrived", false)),
			"siege_worker": bool(member.get("siege_worker", false)),
			"siege_crossed": bool(member.get("siege_crossed", false)),
			"siege_on_top": bool(member.get("siege_on_top", false)),
			"captive": (member.get("captive", {}) as Dictionary).duplicate(),
			# Scontro (2026-12-07, BandFightService).
			"uid": int(member.get(BandFightService.MEMBER_UID, -1)),
			"fight_with": int(member.get(BandFightService.MEMBER_FIGHT_WITH, -1)),
			"fight_since": float(member.get(BandFightService.MEMBER_FIGHT_SINCE, 0.0)),
			"fight_next": float(member.get(BandFightService.MEMBER_NEXT_EXCHANGE, 0.0)),
			"fight_started": bool(member.get(BandFightService.MEMBER_FIGHT_STARTED, false)),
			"wounded": bool(member.get(BandFightService.MEMBER_WOUNDED, false)),
		})
	return {
		"id": id,
		"party_type": int(party_type),
		"phase": int(phase),
		"macro_x": macro_coords.x,
		"macro_y": macro_coords.y,
		"position_x": position.x,
		"position_y": position.y,
		"facing_x": facing_direction.x,
		"facing_y": facing_direction.y,
		"entry_x": entry_point.x,
		"entry_y": entry_point.y,
		"exit_x": exit_point.x,
		"exit_y": exit_point.y,
		"target_x": target_point.x,
		"target_y": target_point.y,
		"depart_day": depart_day,
		"blocked_since_day": blocked_since_day,
		"band_hunger": band_hunger,
		"band_nature": band_nature,
		"band_attitude": band_attitude,
		"band_fleeing": band_fleeing,
		"band_loot": band_loot.duplicate(),
		"band_outcome": band_outcome,
		"band_loot_by_building": band_loot_by_building.duplicate(true),
		"band_burned": band_burned.duplicate(),
		"band_kidnapped": band_kidnapped.duplicate(true),
		"band_breach": band_breach.duplicate(),
		"band_losses": band_losses,
		"band_combat": band_combat.duplicate(true),
		"band_talk": band_talk.duplicate(true),
		"band_name": band_name,
		"band_name_known": band_name_known,
		"band_rewarded": band_rewarded,
		"goods": goods.duplicate(),
		"deal": deal.duplicate(true),
		"thought_idea_id": thought_idea_id,
		"wanted_goods": wanted_goods.duplicate(),
		"unwanted_goods": unwanted_goods.duplicate(),
		"members": members_data,
		"queue_formed": queue_formed,
		"has_camp_center": camp_center != Vector2.INF,
		"camp_x": camp_center.x if camp_center != Vector2.INF else 0.0,
		"camp_y": camp_center.y if camp_center != Vector2.INF else 0.0,
	}


# Nome -> quantità intera (> 0) da un Dictionary letto dal JSON.
static func _int_quantities(raw: Variant) -> Dictionary:
	var result: Dictionary = {}
	if raw is Dictionary:
		for resource_name in raw:
			if int(raw[resource_name]) > 0:
				result[String(resource_name)] = int(raw[resource_name])
	return result


# Animali comprati (MerchantVisitService.DEAL_ANIMAL, chiave -> capi) dal JSON; i salvataggi di prima del 2026-12-08 hanno
# una sola chiave stringa (un capo).
static func _bought_animals(raw: Variant) -> Dictionary:
	if raw is String:
		return {String(raw): 1} if String(raw) != "" else {}
	return _int_quantities(raw)


# Animali venduti già consegnati (MerchantVisitService.DEAL_DELIVERED_ANIMALS) dal JSON.
static func _given_animals(raw: Variant) -> Array:
	var result: Array = []
	if raw is Array:
		for item in raw:
			if item is Dictionary:
				result.append({"species": String(item.get("species", "")), "is_male": bool(item.get("is_male", false)),
					"birth_day": int(item.get("birth_day", 0)), "building_id": int(item.get("building_id", -1))})
	return result


# JSON non distingue int/float: ogni campo intero passa da int(). null se i dati non sono validi.
static func from_save_data(data: Dictionary) -> VisitorParty:
	var raw_members = data.get("members", [])
	if not raw_members is Array or (raw_members as Array).is_empty():
		return null
	var party := VisitorParty.new()
	party.id = int(data.get("id", 0))
	party.party_type = int(data.get("party_type", 0))
	party.phase = int(data.get("phase", 0))
	party.macro_coords = Vector2i(int(data.get("macro_x", -1)), int(data.get("macro_y", -1)))
	party.position = Vector2(float(data.get("position_x", 0.0)), float(data.get("position_y", 0.0)))
	party.facing_direction = Vector2(float(data.get("facing_x", 1.0)), float(data.get("facing_y", 0.0)))
	party.entry_point = Vector2(float(data.get("entry_x", 0.0)), float(data.get("entry_y", 0.0)))
	party.exit_point = Vector2(float(data.get("exit_x", 0.0)), float(data.get("exit_y", 0.0)))
	party.target_point = Vector2(float(data.get("target_x", 0.0)), float(data.get("target_y", 0.0)))
	party.depart_day = float(data.get("depart_day", -1.0))
	party.blocked_since_day = float(data.get("blocked_since_day", -1.0))
	party.band_hunger = int(data.get("band_hunger", -1))
	party.band_nature = int(data.get("band_nature", -1))
	party.band_fleeing = bool(data.get("band_fleeing", false))
	party.band_loot = _int_dictionary(data.get("band_loot", {}))
	party.band_outcome = int(data.get("band_outcome", VisitorTypes.BandOutcome.NONE))
	party.band_losses = int(data.get("band_losses", 0))
	party.band_name = String(data.get("band_name", ""))
	party.band_name_known = bool(data.get("band_name_known", false))
	party.band_rewarded = int(data.get("band_rewarded", 0))
	party.band_combat = BandFightService.load_report(data.get("band_combat", {}))
	var raw_kidnapped: Variant = data.get("band_kidnapped", [])
	if raw_kidnapped is Array:
		for raw_person in raw_kidnapped:
			if raw_person is Dictionary:
				party.band_kidnapped.append({"name": String(raw_person.get("name", "")), "age": int(raw_person.get("age", 0)),
					"individual_id": int(raw_person.get("individual_id", -1))})
	var raw_burned: Variant = data.get("band_burned", [])
	if raw_burned is Array:
		for type_name in raw_burned:
			party.band_burned.append(String(type_name))
	var raw_talk: Variant = data.get("band_talk", {})
	if raw_talk is Dictionary and not (raw_talk as Dictionary).is_empty():
		party.band_talk = {
			BandTalkService.TALKER_ID: int(raw_talk.get(BandTalkService.TALKER_ID, -1)),
			BandTalkService.TALKED: bool(raw_talk.get(BandTalkService.TALKED, false)),
			BandTalkService.DEMAND: _int_dictionary(raw_talk.get(BandTalkService.DEMAND, {})),
			BandTalkService.REFUSED: bool(raw_talk.get(BandTalkService.REFUSED, false)),
		}
		if raw_talk.has(BandTalkService.WAIT_FROM):
			party.band_talk[BandTalkService.WAIT_FROM] = float(raw_talk[BandTalkService.WAIT_FROM])
		if raw_talk.has(BandTalkService.ANSWER_UNTIL):
			party.band_talk[BandTalkService.ANSWER_UNTIL] = float(raw_talk[BandTalkService.ANSWER_UNTIL])
		# Accettiamo (2026-12-06): accordo, scadenza, avviso di metà tempo, pagato, consegnato tenuto, punto di consegna.
		for key in [BandTalkService.ACCEPTED, BandTalkService.TRIBUTE_HALF_NOTIFIED, BandTalkService.TRIBUTE_PAID]:
			if raw_talk.has(key):
				party.band_talk[key] = bool(raw_talk[key])
		for key in [BandTalkService.TRIBUTE_DEADLINE, BandTalkService.MEET_X, BandTalkService.MEET_Y]:
			if raw_talk.has(key):
				party.band_talk[key] = float(raw_talk[key])
		if raw_talk.has(BandTalkService.TRIBUTE):
			party.band_talk[BandTalkService.TRIBUTE] = _int_dictionary(raw_talk[BandTalkService.TRIBUTE])
	var raw_breach: Variant = data.get("band_breach", {})
	if raw_breach is Dictionary and not (raw_breach as Dictionary).is_empty():
		party.band_breach = {
			BandBreachService.BUILDING_ID: int(raw_breach.get(BandBreachService.BUILDING_ID, -1)),
			BandBreachService.CELL_X: int(raw_breach.get(BandBreachService.CELL_X, 0)),
			BandBreachService.CELL_Y: int(raw_breach.get(BandBreachService.CELL_Y, 0)),
			BandBreachService.KIND: String(raw_breach.get(BandBreachService.KIND, "")),
			BandBreachService.ARRIVED_DAY: float(raw_breach.get(BandBreachService.ARRIVED_DAY, -1.0)),
			BandBreachService.NOTIFIED: bool(raw_breach.get(BandBreachService.NOTIFIED, false)),
			BandBreachService.GIVEN_UP: bool(raw_breach.get(BandBreachService.GIVEN_UP, false)),
			BandBreachService.INSIDE_X: int(raw_breach.get(BandBreachService.INSIDE_X, -1)),
			BandBreachService.INSIDE_Y: int(raw_breach.get(BandBreachService.INSIDE_Y, -1)),
			BandBreachService.CLIMBABLE: bool(raw_breach.get(BandBreachService.CLIMBABLE, false)),
			BandBreachService.HAS_EARTHWORK: bool(raw_breach.get(BandBreachService.HAS_EARTHWORK, false)),
			BandBreachService.CROSSING: bool(raw_breach.get(BandBreachService.CROSSING, false)),
			BandBreachService.CLIMB_HOURS: float(raw_breach.get(BandBreachService.CLIMB_HOURS, 0.0)),
		}
		if raw_breach.has(BandBreachService.DEADLINE_DAY):
			party.band_breach[BandBreachService.DEADLINE_DAY] = float(raw_breach[BandBreachService.DEADLINE_DAY])
	var raw_by_building = data.get("band_loot_by_building", {})
	if raw_by_building is Dictionary:
		for key in raw_by_building:
			var entry = raw_by_building[key]
			if entry is Dictionary:
				party.band_loot_by_building[String(key)] = {
					"type": String(entry.get("type", "")), "loot": _int_dictionary(entry.get("loot", {}))}
	var legacy_mood := int(data.get("band_mood", -1))
	party.band_attitude = int(data.get("band_attitude",
		LEGACY_MOOD_SCORES[legacy_mood] if legacy_mood >= 0 and legacy_mood < LEGACY_MOOD_SCORES.size() else BAND_ATTITUDE_UNKNOWN))
	var raw_goods: Variant = data.get("goods", {})
	if raw_goods is Dictionary:
		for resource_name in raw_goods:
			if int(raw_goods[resource_name]) > 0:
				party.goods[String(resource_name)] = int(raw_goods[resource_name])
	party.thought_idea_id = String(data.get("thought_idea_id", ""))
	for resource_name in data.get("wanted_goods", []):
		party.wanted_goods.append(String(resource_name))
	for resource_name in data.get("unwanted_goods", []):
		party.unwanted_goods.append(String(resource_name))
	var raw_deal: Variant = data.get("deal", {})
	if raw_deal is Dictionary and not (raw_deal as Dictionary).is_empty():
		party.deal = {
			MerchantVisitService.DEAL_WANTED: _int_quantities(raw_deal.get(MerchantVisitService.DEAL_WANTED, {})),
			MerchantVisitService.DEAL_OFFERED: _int_quantities(raw_deal.get(MerchantVisitService.DEAL_OFFERED, {})),
			MerchantVisitService.DEAL_AGREED_DAY: float(raw_deal.get(MerchantVisitService.DEAL_AGREED_DAY, 0.0)),
			MerchantVisitService.DEAL_DEADLINE_DAY: float(raw_deal.get(MerchantVisitService.DEAL_DEADLINE_DAY, 0.0)),
			MerchantVisitService.DEAL_NEGOTIATOR_ID: int(raw_deal.get(MerchantVisitService.DEAL_NEGOTIATOR_ID, -1)),
			MerchantVisitService.DEAL_MERCHANT_PILE_ID: int(raw_deal.get(MerchantVisitService.DEAL_MERCHANT_PILE_ID, -1)),
			MerchantVisitService.DEAL_DELIVERED: _int_quantities(raw_deal.get(MerchantVisitService.DEAL_DELIVERED, {})),
			MerchantVisitService.DEAL_DELIVERED_PILE_ID: int(raw_deal.get(MerchantVisitService.DEAL_DELIVERED_PILE_ID, -1)),
			MerchantVisitService.DEAL_NEGOTIATED: bool(raw_deal.get(MerchantVisitService.DEAL_NEGOTIATED, false)),
			MerchantVisitService.DEAL_THOUGHTS: int(raw_deal.get(MerchantVisitService.DEAL_THOUGHTS, 0)),
			MerchantVisitService.DEAL_ANIMAL: _bought_animals(raw_deal.get(MerchantVisitService.DEAL_ANIMAL, {})),
			MerchantVisitService.DEAL_DELIVERED_ANIMALS: _given_animals(raw_deal.get(MerchantVisitService.DEAL_DELIVERED_ANIMALS, [])),
		}
	for raw_member in raw_members:
		if not raw_member is Dictionary:
			continue
		party.members.append({
			"sex": int(raw_member.get("sex", 0)),
			"age": int(raw_member.get("age", 0)),
			"role": int(raw_member.get("role", 0)),
			"hair_color": int(raw_member.get("hair_color", 0)),
			"skin_color": int(raw_member.get("skin_color", 0)),
			"clothing_color": int(raw_member.get("clothing_color", 0)),
			"offset": Vector2(float(raw_member.get("offset_x", 0.0)), float(raw_member.get("offset_y", 0.0))),
			"partner_index": int(raw_member.get("partner_index", -1)),
			"mother_index": int(raw_member.get("mother_index", -1)),
			"father_index": int(raw_member.get("father_index", -1)),
			# Arma del membro della banda (2026-12-01); "" per gli altri e nei salvataggi precedenti.
			"weapon": String(raw_member.get("weapon", "")),
			# Salute del nemico (2026-12-06); nei salvataggi precedenti la banda riparte in piena salute.
			"health": float(raw_member.get("health", VisitorService.enemy_max_health()
				if int(raw_member.get("role", 0)) == VisitorTypes.MemberRole.BAND_MEMBER else 0.0)),
			# Munizioni e scontro in corso del nemico (2026-12-07); assenti nei salvataggi precedenti (l'arco riceve le sue
			# frecce sotto).
			"ammo": String(raw_member.get("ammo", "")),
			"ammo_uses": int(raw_member.get("ammo_uses", 0)),
			"combat": (raw_member.get("combat", {}) as Dictionary).duplicate() if raw_member.get("combat", {}) is Dictionary else {},
			# Razzia (2026-12-03); assenti nei salvataggi precedenti.
			"raid_building": int(raw_member.get("raid_building", -1)),
			"raid_done": bool(raw_member.get("raid_done", true)),
			"loot": _int_dictionary(raw_member.get("loot", {})),
			# Saccheggio in corso (2026-12-06, BandRaidService.LOOT_HOURS_FULL_LOAD).
			"loot_hours": float(raw_member.get("loot_hours", 0.0)),
			# Scontro (2026-12-07, BandFightService): nei salvataggi precedenti l'identità è l'indice.
			"uid": int(raw_member.get("uid", party.members.size())),
			"fight_with": int(raw_member.get("fight_with", -1)),
			"wounded": bool(raw_member.get("wounded", false)),
		})
		if int(raw_member.get("fight_with", -1)) != -1:
			var fighting: Dictionary = party.members[party.members.size() - 1]
			fighting[BandFightService.MEMBER_FIGHT_SINCE] = float(raw_member.get("fight_since", 0.0))
			fighting[BandFightService.MEMBER_NEXT_EXCHANGE] = float(raw_member.get("fight_next", 0.0))
			fighting[BandFightService.MEMBER_FIGHT_STARTED] = bool(raw_member.get("fight_started", false))
		# Rapito al seguito (2026-12-06, BandRaidService.try_kidnap).
		var raw_captive: Variant = raw_member.get("captive", {})
		if raw_captive is Dictionary and not (raw_captive as Dictionary).is_empty():
			party.members[party.members.size() - 1]["captive"] = {
				"name": String(raw_captive.get("name", "")), "sex": int(raw_captive.get("sex", 0)),
				"age": int(raw_captive.get("age", 0)), "hair_color": int(raw_captive.get("hair_color", 0)),
				"body_color": String(raw_captive.get("body_color", "")),
				# Stato "rapito" (2026-12-07): la persona è ancora nel villaggio; -1 nei salvataggi precedenti (già uscita).
				"individual_id": int(raw_captive.get("individual_id", -1)),
			}
		if bool(raw_member.get("has_pos", false)):
			party.members[party.members.size() - 1]["pos"] = Vector2(float(raw_member.get("pos_x", 0.0)), float(raw_member.get("pos_y", 0.0)))
			party.members[party.members.size() - 1]["face"] = Vector2(float(raw_member.get("face_x", 1.0)), float(raw_member.get("face_y", 0.0)))
		# Posto al varco (2026-12-06, BandBreachService).
		if bool(raw_member.get("has_siege_post", false)):
			var loaded_member: Dictionary = party.members[party.members.size() - 1]
			loaded_member["siege_post"] = Vector2(float(raw_member.get("siege_x", 0.0)), float(raw_member.get("siege_y", 0.0)))
			loaded_member["siege_arrived"] = bool(raw_member.get("siege_arrived", false))
			loaded_member["siege_worker"] = bool(raw_member.get("siege_worker", false))
			loaded_member["siege_crossed"] = bool(raw_member.get("siege_crossed", false))
			loaded_member["siege_on_top"] = bool(raw_member.get("siege_on_top", false))
		# Frecce del nemico con l'arco nei salvataggi precedenti al 2026-12-07: un mazzo pieno.
		if int(raw_member.get("role", 0)) == VisitorTypes.MemberRole.BAND_MEMBER and not raw_member.has("ammo"):
			VisitorService.give_enemy_ammo(party.members[party.members.size() - 1])
	party.queue_formed = bool(data.get("queue_formed", true))
	if bool(data.get("has_camp_center", false)):
		party.camp_center = Vector2(float(data.get("camp_x", 0.0)), float(data.get("camp_y", 0.0)))
	elif party.party_type == VisitorTypes.PartyType.MERCHANTS and party.phase == VisitorTypes.Phase.STAYING:
		party.camp_center = party.target_point
	if party.members.is_empty():
		return null
	return party


# Dizionario nome -> quantità letto dal JSON (le quantità tornano float).
static func _int_dictionary(raw: Variant) -> Dictionary:
	var result: Dictionary = {}
	if raw is Dictionary:
		for key in raw:
			result[String(key)] = int(raw[key])
	return result
