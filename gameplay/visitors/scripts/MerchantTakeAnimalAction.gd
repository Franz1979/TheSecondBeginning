class_name MerchantTakeAnimalAction
extends Action

# Prende un animale da vendere ai mercanti (2026-11-29, richiesta utente — animali del mercante, passo 2a: i piccoli): step
# di "Porta ai mercanti" per un animale (trade_deliver_animal.tres, MerchantTradeJobProvider), dopo il cammino fino
# all'edificio (pollaio, conigliera). All'arrivo sceglie un domestico adulto della specie e del sesso del carico
# (MerchantVisitService.CONTEXT_LOAD_RESOURCE, chiave dell'animale) che si può vendere (MerchantVisitService.
# pick_animal_to_sell: ne resta sempre almeno uno per sesso), lo segna "in braccio" (DomesticAnimal.carried_by, voce in
# TrapService.CONTEXT_LIVE_ANIMALS: pesa nel cammino e non lo rilascia DomesticTransferService.release_orphans) e ne mette
# l'id in MerchantVisitService.CONTEXT_ANIMAL_ID. Nessun animale: il compito si ferma. Costa solo tempo.
# Grosso (passo 2b, `needs_halter`): aspetta la cavezza in cintura (portata dal deposito all'assegnazione, come per
# "Conduci"), poi lo prende con la cavezza (LedAnimalService.start, MerchantVisitService.CONTEXT_LED_ID): cammina dietro a
# chi lo conduce, può scappare, e se il lavoro si ferma resta legato lì ("Conduci" lo riporta in una stalla).

const TAKE_DAYS: float = 0.004

var building_id: int = -1
var needs_halter: bool = false
var _elapsed: float = 0.0
var _resolved: bool = false


func _init(p_building_id: int = -1, p_needs_halter: bool = false) -> void:
	target = null
	building_id = p_building_id
	needs_halter = p_needs_halter
	if needs_halter:
		required_tool_categories = [TaskTypes.ToolCategory.LEADING]
		skill_effect_key = DomesticTransferService.SKILL_EFFECT_KEY
	disallowed_age_bands = [HumanTypes.AgeBand.INFANT, HumanTypes.AgeBand.CHILD]


func get_stamina_delta(individual: Variant, context: Dictionary, delta: float) -> float:
	if not _resolved and needs_halter and not ensure_required_tools(individual):
		return 0.0
	if not _resolved:
		_resolve(individual, context)
	_elapsed += delta
	return 0.0


func is_complete(_individual: Variant, _context: Dictionary) -> bool:
	return _resolved and _elapsed >= TAKE_DAYS


func _resolve(individual: Variant, context: Dictionary) -> void:
	_resolved = true
	if not (individual is HumanIndividual):
		return
	var human := individual as HumanIndividual
	var key := String(context.get(MerchantVisitService.CONTEXT_LOAD_RESOURCE, ""))
	var animal := MerchantVisitService.pick_animal_to_sell(GameSettings.active_game_data, key, building_id)
	if animal == null:
		context[HumanIndividualActionService.CONTEXT_PENDING_TASK_ABORT] = "nessun animale da portare ai mercanti"
		DebugLogging.print_merchant("[MERCHANT] #%d %s: nessun %s da prendere nell'edificio #%d." % [human.id, human.name, key, building_id])
		return
	animal.carried_by = human.id
	var entry := DomesticTransferService.transfer_entry(animal, GameTypes.AgeBand.ADULT, -1)
	if needs_halter:
		var game_data: GameData = GameSettings.active_game_data
		var rules := DomesticAnimalCalculator.get_rules(animal.species)
		entry["wild_species"] = rules.wild_species_name if rules != null else animal.species
		entry["space"] = 0.0
		entry["led"] = true
		entry["catch_day"] = game_data.get_absolute_day()
		var record := LedAnimalService.start(game_data, entry, human)
		context[MerchantVisitService.CONTEXT_LED_ID] = int(record["id"])
	context[TrapService.CONTEXT_LIVE_ANIMALS] = [entry]
	context[MerchantVisitService.CONTEXT_ANIMAL_ID] = animal.id
	DebugLogging.print_merchant("[MERCHANT] #%d %s prende %s #%d dall'edificio #%d per i mercanti." % [human.id, human.name,
		animal.species, animal.id, building_id])


func get_save_data() -> Dictionary:
	return {"elapsed": _elapsed, "resolved": _resolved, "trade_animal_building_id": building_id, "trade_animal_halter": needs_halter}


func load_save_data(data: Dictionary) -> void:
	_elapsed = float(data.get("elapsed", 0.0))
	_resolved = bool(data.get("resolved", false))
