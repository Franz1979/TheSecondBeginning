class_name BandBargainService
extends RefCounted

# Contrattiamo (2026-12-12, richiesta utente — potere del capo villaggio, passo C2). Stateless, funzioni statiche.
# Dopo che il capo ha parlato con la banda (BandTalkService.CHIEF_TALKED) il giocatore compone un'offerta di merce
# (BandOfferDialog: anche merce diversa da quella chiesta, solo dalle scorte del villaggio e solo merce che a una banda
# interessa, BandRaidService.is_wanted) e "Fai l'offerta" tira subito (make_offer). Una sola offerta per banda (BARGAINED).
#
# Probabilità che accettino (chance):
#   - valori ai prezzi base dei mercanti (MerchantVisitService.trade_value);
#   - nell'offerta la merce "giusta" conta per intero, l'altra per WRONG_GOODS_FACTOR: a una banda affamata o disperata
#     va bene il cibo, a una sazia le cose di valore;
#   - r = valore offerto (pesato) / valore chiesto; r >= 1 accettano di sicuro, senza tiro;
#   - sotto: BASE_SLOPE × r − BASE_OFFSET, + LEADERSHIP_BONUS_MAX × Leadership del capo / SKILL_MAX, + forza (banda più
#     debole +STRENGTH_BONUS, più forte −STRENGTH_BONUS), + atteggiamento (curiosi +ATTITUDE_BONUS, ostili −ATTITUDE_BONUS),
#     tra CHANCE_MIN e CHANCE_MAX.
# Accettano: la richiesta diventa l'offerta (la richiesta originale resta in ORIGINAL_DEMAND) e si prosegue come con
# Accettiamo (BandTalkService.accept: consegna entro TRIBUTE_DAYS). PAID_RATIO = min(r, 1), per i malus proporzionali
# del passo C3. Rifiutano: come Rifiutiamo (BandTalkService.refuse).

const WRONG_GOODS_FACTOR: float = 0.75
const BASE_SLOPE: float = 120.0
const BASE_OFFSET: float = 20.0
const LEADERSHIP_BONUS_MAX: float = 15.0
const STRENGTH_BONUS: float = 15.0
const ATTITUDE_BONUS: float = 10.0
const CHANCE_MIN: float = 5.0
const CHANCE_MAX: float = 95.0

# Stato in VisitorParty.band_talk (salvato con la banda).
const BARGAINED := "bargained"
const ORIGINAL_DEMAND := "original_demand"
const PAID_RATIO := "paid_ratio"

# Chiavi del contesto (context): quello che serve alla formula, calcolato una volta all'apertura della finestra.
const CTX_HUNGER := "hunger"
const CTX_STRENGTH_TIER := "strength_tier"
const CTX_ATTITUDE := "attitude"
const CTX_LEADERSHIP := "leadership"
const CTX_CHIEF_NAME := "chief_name"


# Parte pagata rispetto alla richiesta (passo C3, malus proporzionali): 1 senza contrattazione riuscita.
static func paid_ratio(party: VisitorParty) -> float:
	return clampf(float(party.band_talk.get(PAID_RATIO, 1.0)), 0.0, 1.0) if party != null else 1.0


static func has_bargained(party: VisitorParty) -> bool:
	return party != null and bool(party.band_talk.get(BARGAINED, false))


# Si può contrattare: in sosta, dopo che ha parlato il capo, non ancora accettato né contrattato.
static func can_bargain(party: VisitorParty) -> bool:
	return party != null and party.phase == VisitorTypes.Phase.STAYING and BandTalkService.has_talked(party) \
		and BandTalkService.chief_talked(party) and not BandTalkService.is_accepted(party) and not has_bargained(party) \
		and not BandTalkService.demand(party).is_empty()


# Contesto della formula per la finestra e per il tiro.
static func context(party: VisitorParty, game_data: GameData, world: World, individuals: Array[HumanIndividual]) -> Dictionary:
	var chief := _band_chief(party, individuals)
	return {
		CTX_HUNGER: party.band_hunger if party.band_hunger >= 0 else VisitorTypes.BandHunger.HUNGRY,
		CTX_STRENGTH_TIER: BandVisitService.strength_tier(party, game_data, world, individuals),
		CTX_ATTITUDE: BandVisitService.attitude_tier(party),
		CTX_LEADERSHIP: chief.skill_leadership if chief != null else 0.0,
		CTX_CHIEF_NAME: chief.name if chief != null else "",
	}


# Merce che si può offrire: nelle scorte e interessante per una banda (cibo o cose di valore).
static func offerable(resource_name: String) -> bool:
	return BandRaidService.is_wanted(resource_name, true) or BandRaidService.is_wanted(resource_name, false)


static func is_right_goods(resource_name: String, hunger: int) -> bool:
	return BandRaidService.is_wanted(resource_name, hunger != VisitorTypes.BandHunger.FED)


static func demand_value(demand: Dictionary) -> float:
	var total := 0.0
	for resource_name in demand:
		total += float(MerchantVisitService.trade_value(String(resource_name))) * float(demand[resource_name])
	return total


# Valore dell'offerta con il peso della merce giusta.
static func offer_value(offer: Dictionary, hunger: int) -> float:
	var total := 0.0
	for resource_name in offer:
		var value := float(MerchantVisitService.trade_value(String(resource_name))) * float(offer[resource_name])
		total += value if is_right_goods(String(resource_name), hunger) else value * WRONG_GOODS_FACTOR
	return total


static func ratio(demand: Dictionary, offer: Dictionary, hunger: int) -> float:
	var wanted := demand_value(demand)
	return offer_value(offer, hunger) / wanted if wanted > 0.0 else 1.0


# Probabilità in punti percentuali (100 = sicuro, offerta pari o superiore).
static func chance(demand: Dictionary, offer: Dictionary, ctx: Dictionary) -> float:
	var r := ratio(demand, offer, int(ctx.get(CTX_HUNGER, VisitorTypes.BandHunger.HUNGRY)))
	if r >= 1.0:
		return 100.0
	var result := BASE_SLOPE * r - BASE_OFFSET
	result += LEADERSHIP_BONUS_MAX * float(ctx.get(CTX_LEADERSHIP, 0.0)) / HumanIndividual.SKILL_MAX
	result -= STRENGTH_BONUS * float(int(ctx.get(CTX_STRENGTH_TIER, 0)))
	match int(ctx.get(CTX_ATTITUDE, -1)):
		VisitorTypes.BandAttitude.CURIOUS:
			result += ATTITUDE_BONUS
		VisitorTypes.BandAttitude.HOSTILE:
			result -= ATTITUDE_BONUS
	return clampf(result, CHANCE_MIN, CHANCE_MAX)


# "Fai l'offerta": tiro, poi accordo (true) o rifiuto (false). `offer` già limitata alle scorte dalla finestra.
static func make_offer(party: VisitorParty, offer: Dictionary, ctx: Dictionary, world: World, now: float) -> bool:
	if not can_bargain(party):
		return false
	var demand := BandTalkService.demand(party)
	var hunger := int(ctx.get(CTX_HUNGER, VisitorTypes.BandHunger.HUNGRY))
	var percent := chance(demand, offer, ctx)
	var roll := randf() * 100.0
	party.band_talk[BARGAINED] = true
	var accepted := not offer.is_empty() and (percent >= 100.0 or roll < percent)
	if DebugLogging.ENABLED:
		print("[BAND] Banda #%d: il capo offre %s per %s (r %.2f, probabilità %.0f%%, tiro %.0f): %s." % [party.id, str(offer),
			str(demand), ratio(demand, offer, hunger), percent, roll, "ACCETTANO" if accepted else "si offendono"])
	if not accepted:
		BandTalkService.refuse(party)
		return false
	party.band_talk[ORIGINAL_DEMAND] = demand.duplicate()
	party.band_talk[PAID_RATIO] = minf(ratio(demand, offer, hunger), 1.0)
	party.band_talk[BandTalkService.DEMAND] = offer.duplicate()
	if not BandTalkService.accept(party, world, now):
		# Scorte cambiate nel frattempo: si torna alla richiesta e conta come rifiuto.
		party.band_talk[BandTalkService.DEMAND] = demand
		party.band_talk.erase(ORIGINAL_DEMAND)
		party.band_talk.erase(PAID_RATIO)
		BandTalkService.refuse(party)
		return false
	return true


static func _band_chief(party: VisitorParty, individuals: Array) -> HumanIndividual:
	var village := ChiefTrustService.village_of_band(party, individuals)
	if village == null or not village.has_chief():
		return null
	for raw in individuals:
		var member := raw as HumanIndividual
		if member != null and member.id == village.chief_individual_id:
			return member
	return null
