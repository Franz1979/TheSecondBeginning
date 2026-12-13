class_name PromisedGoodsService
extends RefCounted

# Merce promessa a mercanti e banda addosso ai portatori. Dal 2026-12-13 la merce promessa ancora in magazzino sta nelle
# casse di spedizione (ShippingCrateService): fuori dalle scorte, nessuno la preleva. Qui resta solo la regola della fame
# di chi porta (2026-12-13, richiesta utente — "se ha fame mangia il tributo se è sostituibile, qualcun altro riprende la
# stessa quantità"): dal proprio carico può mangiare la merce promessa al più quanto ce n'è di libera nelle scorte del
# villaggio. Mangiata quella, le casse si completano da sole dalle scorte (ShippingCrateService.sync) e la promessa resta
# coperta.


# true se `individual` porta adesso merce promessa (consegna in corso o in coda per una carovana in consegna).
static func is_carrying_promise(individual: HumanIndividual) -> bool:
	return not _carrier_parties(individual).is_empty()


# Cibo dello zaino che `individual` può mangiare: per chi porta merce promessa, di ogni merce ancora da consegnare al più
# quanto ce n'è nelle scorte del villaggio. Il resto dello zaino (e chi non porta) resta com'era. Stesso formato di
# carried_resources (copia solo se cambia qualcosa).
static func edible_carried(individual: HumanIndividual) -> Dictionary:
	var entries: Dictionary = individual.carried_resources
	if entries.is_empty():
		return entries
	var parties := _carrier_parties(individual)
	if parties.is_empty():
		return entries
	var promised: Dictionary = {}
	for party in parties:
		var left := MerchantVisitService.remaining_to_deliver(party)
		for resource_name in left:
			if entries.has(resource_name):
				promised[resource_name] = true
	if promised.is_empty():
		return entries
	var stock := VillageStockService.get_village_stock(GameSettings.active_world)
	var result: Dictionary = entries.duplicate(true)
	var notes: Array[String] = []
	for resource_name in promised:
		var carried := int((entries[resource_name] as Dictionary).get("quantity", 0))
		var allowed := clampi(int(stock.get(resource_name, 0)), 0, carried)
		if allowed < carried:
			(result[resource_name] as Dictionary)["quantity"] = allowed
			notes.append("%s %d su %d" % [resource_name, allowed, carried])
	if notes.is_empty():
		return entries
	if DebugLogging.SHOW_TRIBUTE_LOGS:
		print("[TRIBUTO] #%d %s ha fame: del tributo nello zaino può mangiare solo il sostituibile: %s." % [
			individual.id, individual.name, ", ".join(notes)
		])
	return result


# Le carovane in consegna per cui `individual` ha una consegna aperta (in corso o in coda).
static func _carrier_parties(individual: HumanIndividual) -> Array:
	var result: Array = []
	var game_data := GameSettings.active_game_data
	if individual == null or game_data == null:
		return result
	for party in game_data.visitor_parties:
		if MerchantVisitService.is_delivering(party) and ShippingCrateService._has_delivery_for(individual, party.id):
			result.append(party)
	return result
