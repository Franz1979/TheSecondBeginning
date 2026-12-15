class_name MerchantVisitEvent
extends RandomEvent

# Visita del mercante (2026-11-29, richiesta utente — passo 1: arriva, resta, riparte; lo scambio nei passi successivi).
# Due mercanti adulti e cinque schiavi (2026-11-29, richiesta utente: prima da 1 a 3 col fagotto), tutti col travois
# carico (anche se il villaggio non conosce ancora il travois: sette travois), entrano dal bordo e camminano fino allo
# Spiazzo delle feste (RandomEventRules.required_building_type nel .tres), ci restano MerchantVisitService.STAY_DAYS
# giorni e ripartono. Le merci si sorteggiano all'arrivo (MerchantVisitService.roll_goods). Nessun popup né notifica per
# ora: si vedono sulla mappa e nelle righe [MERCHANT] (DebugLogging.SHOW_MERCHANT_LOGS).
#
# Probabilità a fasce di abitanti nel .tres (2026-11-29, richiesta utente; alzate il 2026-12-14: 0 sotto i 10, 20% sotto i 20, 35% fino a 29, 50% fino a 49, 60% fino a 74, 65% fino a 99, 70% da 100; moltiplicatori più avanti), categoria "merchants" senza
# raffreddamento. L'attivazione manuale dal menu di debug salta i vincoli: qui centro e spiazzo sono ricontrollati.

const MERCHANT_COUNT: int = 2
const SLAVE_COUNT: int = 5


# Riuscito solo se la carovana compare davvero: senza centro, senza l'edificio richiesto o senza un bordo raggiungibile
# ritorna false.
func apply(context: RandomEventContext) -> bool:
	var center := VisitorService.find_village_center(context.world)
	if center == null:
		DebugLogging.print_merchant("[MERCHANT] Nessun centro del villaggio completo: il mercante non arriva.")
		return false
	var destination := center
	if context.rules.required_building_type != "":
		destination = VisitorService.find_complete_building(context.world, context.rules.required_building_type, center)
		if destination == null:
			DebugLogging.print_merchant("[MERCHANT] Nessun edificio '%s' completo: il mercante non arriva." % context.rules.required_building_type)
			return false
	var members := VisitorService.build_caravan_members(_roll_merchant_ages(context.game_data), _roll_slaves(context.game_data, SLAVE_COUNT))
	var party := VisitorService.spawn_party(context.game_data, context.world, destination, VisitorTypes.PartyType.MERCHANTS, members)
	if party == null:
		DebugLogging.print_merchant("[MERCHANT] Nessuna microcella di bordo raggiungibile: il mercante non arriva.")
		return false
	party.goods = MerchantVisitService.roll_goods(context.game_data, context.world)
	MerchantVisitService.roll_thoughts(party, context.human_folk, context.game_data, context.human_individuals.size())
	MerchantVisitService.roll_animal(party, context.game_data)
	MerchantVisitService.roll_demand(party, context.game_data)
	DebugLogging.print_merchant("[MERCHANT] Carovana #%d in arrivo: %d mercanti e %d schiavi, entra da %s verso lo spiazzo #%d (macrocella %s); merci %s." % [
		party.id, MERCHANT_COUNT, SLAVE_COUNT, str(party.entry_point), destination.id, str(party.macro_coords), str(party.goods)])
	return true


# Età dei mercanti: nella fascia fertile maschile, con gli stessi margini delle famiglie in arrivo.
static func _roll_merchant_ages(game_data: GameData) -> Array[int]:
	var age_range := FamilyArrivalEvent._fertile_age_range(_durations(game_data, HumanTypes.Sex.MALE))
	var ages: Array[int] = []
	for i in range(MERCHANT_COUNT):
		ages.append(randi_range(age_range.x, age_range.y))
	return ages


# Schiavi: sesso a caso, età nella fascia fertile del loro sesso.
static func _roll_slaves(game_data: GameData, count: int) -> Array[Dictionary]:
	var slaves: Array[Dictionary] = []
	for i in range(count):
		var sex := HumanTypes.Sex.MALE if randf() < 0.5 else HumanTypes.Sex.FEMALE
		var age_range := FamilyArrivalEvent._fertile_age_range(_durations(game_data, sex))
		slaves.append({"age": randi_range(age_range.x, age_range.y), "sex": sex})
	return slaves


static func _durations(game_data: GameData, sex: HumanTypes.Sex) -> Array[float]:
	if game_data == null:
		return [] as Array[float]
	return game_data.era_effective_age_band_durations_male if sex == HumanTypes.Sex.MALE else game_data.era_effective_age_band_durations_female
