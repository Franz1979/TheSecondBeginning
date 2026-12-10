class_name WealthService
extends RefCounted

# Ricchezza del villaggio (2026-12-09, richiesta utente — scheda Ricchezza delle statistiche): un numero oggettivo,
# indipendente da ciò che cerca il mercante. Somma dei valori base (SecondaryResourceRules.trade_base_value, gli stessi
# prezzi base del mercato, senza margine né domanda della carovana) di ciò che il villaggio possiede, in tre parti:
#   - Beni: magazzini e postazioni (anche cantieri, combustibile e capi riservati: sono comunque del villaggio), mucchi a
#     terra (non quelli della carovana), zaino, cintura, vestiario e mezzo da traino di ogni abitante;
#   - Animali: i domestici e i selvatici tenuti, al valore base della specie (femmine ×1,5 come al mercato);
#   - Edifici: i materiali di costruzione (required_materials più i legnetti del cantiere) per l'Integrità; solo completi,
#     né macerie né demoliti.
# Non contano: risorse selvatiche, terra, persone, idee; le merci senza valore (trade_base_value < 0, es. acqua) e i
# rifiuti. Attribuzione al villaggio: edifici e scorte per village_id, abitanti per village_ref, animali per village_id
# (o l'edificio che li tiene), mucchi a terra al centro di villaggio più vicino. Ciò che non ha villaggio conta solo per il
# popolo (chiave NO_VILLAGE). Stateless.

const PART_GOODS := "goods"
const PART_ANIMALS := "animals"
const PART_BUILDINGS := "buildings"
const PARTS: Array[String] = [PART_GOODS, PART_ANIMALS, PART_BUILDINGS]
const NO_VILLAGE := -1
# Microcelle per lato di una macrocella (MacroCellState.TOTAL_SPACE = 100×100): per la distanza dei mucchi dai centri.
const MICROCELLS_PER_SIDE := 100


# Village.id (NO_VILLAGE per ciò che non ha villaggio) -> {PART_* -> valore (float)}.
static func compute(game_data: GameData, buildings: Array[Building], individuals: Array[HumanIndividual], folk: Folk) -> Dictionary:
	var result: Dictionary = {}
	var village_of_building: Dictionary = {}  # Building.id -> Village.id
	for building in buildings:
		village_of_building[building.id] = building.village_id
		if building.is_demolished or building.rules == null or WasteDisposalService.is_debris_source(building):
			continue
		_add(result, building.village_id, PART_GOODS, _building_goods_value(building))
		if building.is_complete and not building.is_rubble():
			_add(result, building.village_id, PART_BUILDINGS, building_value(building))
	for individual in individuals:
		var village_id := individual.village_ref.id if individual.village_ref != null else NO_VILLAGE
		_add(result, village_id, PART_GOODS, _individual_goods_value(individual))
	if game_data != null:
		for animal in game_data.domestic_animals:
			var village_id := animal.village_id
			if village_id < 0 and animal.building_id >= 0:
				village_id = int(village_of_building.get(animal.building_id, NO_VILLAGE))
			_add(result, village_id, PART_ANIMALS, animal_value(animal))
		var centers := _village_centers(buildings, folk)
		for pile in game_data.ground_piles:
			if pile.merchant_party_id >= 0:
				continue
			var value := 0.0
			for resource_name in pile.resources:
				value += resource_value(String(resource_name)) * float(pile.get_quantity(String(resource_name)))
			_add(result, _nearest_village(pile, centers), PART_GOODS, value)
	return result


# Somma delle parti per i villaggi in `village_ids` (vuoto = tutto, NO_VILLAGE compreso): {PART_* -> valore}.
static func sum_parts(wealth: Dictionary, village_ids: Array = []) -> Dictionary:
	var totals := {PART_GOODS: 0.0, PART_ANIMALS: 0.0, PART_BUILDINGS: 0.0}
	for village_id in wealth:
		if not village_ids.is_empty() and not village_ids.has(village_id):
			continue
		for part in PARTS:
			totals[part] += float((wealth[village_id] as Dictionary).get(part, 0.0))
	return totals


# Valore base di un'unità: 0 per le merci senza valore, i rifiuti e quelle sconosciute.
static func resource_value(resource_name: String) -> float:
	if resource_name == "":
		return 0.0
	var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	if rules == null or rules.waste_only or rules.trade_base_value < 0.0:
		return 0.0
	return rules.trade_base_value


static func animal_value(animal: DomesticAnimal) -> float:
	return float(MerchantVisitService.trade_value(MerchantVisitService.animal_key(animal.species, animal.is_male, animal.is_wild)))


# Materiali dell'edificio per l'Integrità (1 se l'edificio non si consuma).
static func building_value(building: Building) -> float:
	var rules := building.rules
	var value := float(rules.setup_site_material_per_cell * rules.required_space) * resource_value(rules.setup_site_material_name)
	for resource_name in rules.required_materials:
		value += resource_value(String(resource_name)) * float(rules.required_materials[resource_name])
	if rules.max_durability > 0:
		value *= clampf(building.current_durability / float(rules.max_durability), 0.0, 1.0)
	return value


static func _building_goods_value(building: Building) -> float:
	var value := 0.0
	for resource_name in building.stored_resources:
		var entry: Dictionary = building.stored_resources[resource_name]
		value += resource_value(String(resource_name)) * float(entry.get("quantity", 0))
	for output_name in building.production_output:
		value += resource_value(String(output_name)) * float(building.production_output[output_name])
	return value


static func _individual_goods_value(individual: HumanIndividual) -> float:
	var value := 0.0
	for resource_name in individual.carried_resources:
		value += resource_value(String(resource_name)) * float(individual.get_carried_quantity(String(resource_name)))
	for tool_name in individual.equipped_tools:
		value += resource_value(tool_name)
	for apparel_name in individual.equipped_apparel:
		value += resource_value(apparel_name)
	value += resource_value(individual.towed_resource)
	return value


# Village.id -> posizione in microcelle assolute del suo centro.
static func _village_centers(buildings: Array[Building], folk: Folk) -> Dictionary:
	var centers: Dictionary = {}
	if folk == null:
		return centers
	for village in folk.villages:
		for building in buildings:
			if building.id == village.center_building_id:
				centers[village.id] = Vector2(building.macro_x * MICROCELLS_PER_SIDE + building.micro_x,
					building.macro_y * MICROCELLS_PER_SIDE + building.micro_y)
				break
	return centers


static func _nearest_village(pile: GroundPile, centers: Dictionary) -> int:
	var position := Vector2(pile.macro_coords.x * MICROCELLS_PER_SIDE + pile.microcell.x,
		pile.macro_coords.y * MICROCELLS_PER_SIDE + pile.microcell.y)
	var best := NO_VILLAGE
	var best_distance := INF
	for village_id in centers:
		var distance := position.distance_squared_to(centers[village_id])
		if distance < best_distance:
			best_distance = distance
			best = int(village_id)
	return best


static func _add(result: Dictionary, village_id: int, part: String, value: float) -> void:
	if value <= 0.0:
		return
	if not result.has(village_id):
		result[village_id] = {}
	result[village_id][part] = float(result[village_id].get(part, 0.0)) + value
