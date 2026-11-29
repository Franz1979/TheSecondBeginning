class_name MerchantVisitService
extends RefCounted

# Permanenza dei mercanti (2026-11-29, richiesta utente — evento merchant_visit, passo 1). Stateless, funzioni statiche.
# Girato ogni secondo reale da GameSimulation.tick_second con il momento di gioco `now` (in giorni), come l'incendio.
# Una carovana arrivata allo Spiazzo delle feste (fase STAYING, VisitorService._on_target_reached) riceve al primo giro il
# suo momento di partenza (VisitorParty.depart_day, salvato: vale anche dopo un caricamento); passato quello riparte verso
# il bordo (VisitorService.dismiss) e sparisce. Lo scambio arriverà nei passi successivi.

# Giorni di gioco passati allo Spiazzo delle feste.
const STAY_DAYS: float = 10.0


# Valore di scambio di un'unità di `resource_name` (2026-11-29, finestra del mercato): per ora 1 per tutte. Richiesta
# utente: i valori veri non saranno fissi ma dipenderanno dalla disponibilità e dal momento — da decidere, qui.
static func trade_value(_resource_name: String) -> int:
	return 1


# "Lasciali andare" nella finestra del mercato (2026-11-29): la carovana `party_id`, se ancora ferma allo Spiazzo, riparte
# subito verso il bordo senza aspettare la fine della permanenza. true se è ripartita.
static func send_away(game_data: GameData, world: World, party_id: int) -> bool:
	if game_data == null:
		return false
	for party in game_data.visitor_parties:
		if party.id != party_id or party.party_type != VisitorTypes.PartyType.MERCHANTS:
			continue
		if VisitorService.dismiss(party, world):
			DebugLogging.print_merchant("[MERCHANT] Carovana #%d lasciata andare dal mercato: riparte verso %s." % [party.id, str(party.exit_point)])
			return true
		return false
	return false


static func tick(game_data: GameData, world: World, now: float) -> void:
	if game_data == null or game_data.visitor_parties.is_empty():
		return
	for party in game_data.visitor_parties:
		if party.party_type != VisitorTypes.PartyType.MERCHANTS or party.phase != VisitorTypes.Phase.STAYING:
			continue
		if party.depart_day < 0.0:
			party.depart_day = now + STAY_DAYS
			DebugLogging.print_merchant("[MERCHANT] Carovana #%d allo Spiazzo: resta %d giorni (partenza al giorno %.2f)." % [
				party.id, int(STAY_DAYS), party.depart_day])
		elif now >= party.depart_day and VisitorService.dismiss(party, world):
			DebugLogging.print_merchant("[MERCHANT] Carovana #%d riparte verso %s." % [party.id, str(party.exit_point)])
