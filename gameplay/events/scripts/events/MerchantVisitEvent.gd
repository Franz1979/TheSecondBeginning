class_name MerchantVisitEvent
extends RandomEvent

# Visita del mercante (2026-11-29, richiesta utente — passo 1: arriva, resta, riparte; lo scambio nei passi successivi).
# Due mercanti adulti col travois carico (anche se il villaggio non conosce ancora il travois) e da 1 a 3 schiavi col
# fagotto entrano dal bordo e camminano fino allo Spiazzo delle feste (RandomEventRules.required_building_type nel .tres),
# ci restano MerchantVisitService.STAY_DAYS giorni e ripartono. Nessun popup né notifica per ora: si vedono sulla mappa e
# nelle righe [MERCHANT] (DebugLogging.SHOW_MERCHANT_LOGS).
#
# Probabilità a fasce di abitanti nel .tres (0 sotto i 20, poi +10% ogni 20, 50% da 100), categoria "merchants" senza
# raffreddamento. L'attivazione manuale dal menu di debug salta i vincoli: qui centro e spiazzo sono ricontrollati.

const MERCHANT_COUNT: int = 2
const SLAVE_COUNT_MIN: int = 1
const SLAVE_COUNT_MAX: int = 3
# Numero di schiavi sorteggiato al tiro e salvato nell'appuntamento (params["slaves"]); senza (debug) si sorteggia qui.
const PARAMS_SLAVES_KEY := "slaves"
var _rolled_slaves: int = 0


func get_probability_multiplier(_context: RandomEventContext) -> float:
	_rolled_slaves = randi_range(SLAVE_COUNT_MIN, SLAVE_COUNT_MAX)
	return 1.0


func get_schedule_params() -> Dictionary:
	if _rolled_slaves <= 0:
		return {}
	return {PARAMS_SLAVES_KEY: _rolled_slaves}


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
	var slave_count := int(context.params.get(PARAMS_SLAVES_KEY, 0))
	if slave_count <= 0:
		slave_count = randi_range(SLAVE_COUNT_MIN, SLAVE_COUNT_MAX)
	var members := VisitorService.build_caravan_members(_roll_merchant_ages(context.game_data), _roll_slaves(context.game_data, slave_count))
	var party := VisitorService.spawn_party(context.game_data, context.world, destination, VisitorTypes.PartyType.MERCHANTS, members)
	if party == null:
		DebugLogging.print_merchant("[MERCHANT] Nessuna microcella di bordo raggiungibile: il mercante non arriva.")
		return false
	DebugLogging.print_merchant("[MERCHANT] Carovana #%d in arrivo: %d mercanti e %d schiavi, entra da %s verso lo spiazzo #%d (macrocella %s)." % [
		party.id, MERCHANT_COUNT, slave_count, str(party.entry_point), destination.id, str(party.macro_coords)])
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
