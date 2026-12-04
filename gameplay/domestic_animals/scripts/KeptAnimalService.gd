class_name KeptAnimalService
extends RefCounted

# Animali tenuti negli edifici (2026-11-12, richiesta utente — addomesticazione per cattura viva, passo B1). Oggi la tettoia
# delle gabbie (BuildingRules.animal_capacity > 0); domani recinto, stalla, pollaio. Gli animali sono DomesticAnimal con
# building_id = Building.id (DomesticAnimalService.add_kept_animal / get_kept_animals). La specie dell'edificio è
# Building.kept_species ("" = Qualunque: la fissa il primo animale che entra, finché l'edificio non torna vuoto); si cambia
# solo a edificio vuoto. Una sola specie per edificio. Stateless, statico.


# Specie domestica di arrivo per una selvatica (DomesticAnimalRules.wild_species_name): "rabbit" -> "domestic_rabbit".
# "" se nessuna specie domestica viene da lì.
static func domestic_species_for_wild(wild_species: String) -> String:
	for species in DomesticAnimalCalculator.list_species():
		var rules := DomesticAnimalCalculator.get_rules(species)
		if rules != null and rules.wild_species_name == wild_species:
			return species
	return ""


# Scelta "Nessuna" (2026-11-16, richiesta utente): Building.kept_species = NO_SPECIES, la tettoia resta in piedi (per
# un'emergenza) ma non accetta animali; i cesti la ignorano (le loro prede vive si macellano). Si sceglie solo a
# edificio vuoto, come le altre.
const NO_SPECIES := "none"


static func accepts_none(building: Building) -> bool:
	return building != null and fixed_species(building) == "" and building.kept_species == NO_SPECIES


# Specie fissa dell'edificio (2026-11-16, conigliera passo 1): conigliera e pollaio tengono solo la specie che li sblocca
# (BuildingRules.required_domesticated_species), senza scelta nel pannello e solo da addomesticata. "" = specie da scegliere
# (la tettoia delle gabbie).
static func fixed_species(building: Building) -> String:
	if building == null or building.rules == null or building.rules.animal_capacity <= 0:
		return ""
	return building.rules.required_domesticated_species


# Edificio d'allevamento (2026-11-19): a specie fissa (conigliera, pollaio) o a specie scelta fra le addomesticate (stalla,
# BuildingRules.breeding_with_choice). Solo domestici; i domestici nati in tettoia o recinto ci vanno col trasferimento.
static func is_breeding(building: Building) -> bool:
	if building == null or building.rules == null or building.rules.animal_capacity <= 0:
		return false
	return fixed_species(building) != "" or building.rules.breeding_with_choice


# true per le specie domestiche che vengono da prede grosse (AnimalRules.max_hunters > 1): capra, pecora, maiale, ...
static func is_big_species(species: String) -> bool:
	var wild_rules := DomesticAnimalCalculator.get_wild_rules(species)
	return wild_rules != null and wild_rules.max_hunters > 1


# Specie di un edificio d'allevamento a scelta (`rules`, la stalla) già addomesticate: grosse o piccole come keeps_big_animals.
static func domesticated_choices(game_data: GameData, rules: BuildingRules) -> Array[String]:
	var result: Array[String] = []
	if game_data == null or rules == null:
		return result
	for species in _herd_domestic_species(rules.keeps_big_animals):
		if DomesticAnimalService.is_domesticated(game_data, species):
			result.append(species)
	return result


# Specie domestiche delle prede delle mandrie, grosse (`big`) o piccole.
static func _herd_domestic_species(big: bool) -> Array[String]:
	var result: Array[String] = []
	for wild_species in WildFaunaService.herd_species():
		var wild_rules := AnimalCalculator.get_animal_rules(wild_species)
		if wild_rules == null or (wild_rules.max_hunters > 1) != big:
			continue
		var domestic := domestic_species_for_wild(wild_species)
		if domestic != "" and not result.has(domestic):
			result.append(domestic)
	return result


# Specie scelta: quella fissa dell'edificio, altrimenti quella del pannello ("" = Qualunque, NO_SPECIES = Nessuna).
static func chosen_species(building: Building) -> String:
	if building == null:
		return ""
	var fixed := fixed_species(building)
	return fixed if fixed != "" else building.kept_species


# Specie che l'edificio può tenere (scelta nel pannello), come specie domestiche di arrivo. La tettoia delle gabbie: le
# prede piccole delle mandrie (AnimalRules.max_hunters == 1, la stessa regola dei lacci) che hanno una specie domestica.
# Il recinto di addomesticazione (BuildingRules.keeps_big_animals, 2026-11-18): le prede grosse (max_hunters > 1).
# Conigliera e pollaio: solo la loro specie fissa. La stalla (2026-11-19): le grosse già addomesticate.
static func selectable_species(building: Building) -> Array[String]:
	var result: Array[String] = []
	if building == null or building.rules == null or building.rules.animal_capacity <= 0:
		return result
	var fixed := fixed_species(building)
	if fixed != "":
		result.append(fixed)
		return result
	if building.rules.breeding_with_choice:
		return domesticated_choices(GameSettings.active_game_data, building.rules)
	return _herd_domestic_species(building.rules.keeps_big_animals)


# Specie tenuta adesso: quella scelta, altrimenti quella del primo animale dentro, altrimenti quella del primo posto
# prenotato (`reserved`, voci make_entry), altrimenti "" (vuota e Qualunque).
static func current_species(game_data: GameData, building: Building, reserved: Array = []) -> String:
	if building == null or accepts_none(building):
		return ""
	if chosen_species(building) != "":
		return chosen_species(building)
	var animals := DomesticAnimalService.get_kept_animals(game_data, building.id)
	if not animals.is_empty():
		return animals[0].species
	for entry in reserved:
		if int(entry.get("building_id", -1)) == building.id:
			return String(entry.get("species", ""))
	return ""


# Posti dell'edificio. Con i posti per specie (stalla, 2026-11-19): quelli di `species`, o della specie tenuta adesso; senza
# specie (Qualunque vuota, Nessuna) il massimo, animal_capacity. Danneggiato (2026-12-02, richiesta utente): a metà
# (Building.get_effective_capacity); chi resta fuori segue la regola dell'oltre-capienza (_check_over_capacity).
static func capacity(building: Building, species: String = "") -> int:
	if building == null or building.rules == null:
		return 0
	return building.get_effective_capacity(_base_capacity(building, species))


static func _base_capacity(building: Building, species: String) -> int:
	var by_species := building.rules.animal_capacity_by_species
	if by_species.is_empty():
		return building.rules.animal_capacity
	var kept := species if species != "" else current_species(GameSettings.active_game_data, building)
	if kept == "" or kept == NO_SPECIES:
		return building.rules.animal_capacity
	return int(by_species.get(kept, 0))


# true se l'edificio, finito, ha un posto libero per un animale di `species` (specie domestica). `reserved`: posti già
# prenotati da chi porta un animale (reservations, voci make_entry): occupano un posto e fissano la specie.
# `wild` (2026-11-17, richiesta utente): l'animale è un selvatico appena catturato (cesto, domani imbuto). I selvatici vanno
# solo nella tettoia delle gabbie (o nel recinto di addomesticazione), mai negli edifici a specie fissa (conigliera, pollaio,
# stalla), nemmeno a specie già addomesticata: senza tettoia con posto si macellano.
static func has_room_for(game_data: GameData, building: Building, species: String, reserved: Array = [],
		wild: bool = false) -> bool:
	if building == null or not building.is_complete or capacity(building) <= 0 or building.is_out_of_service():
		return false
	if accepts_none(building):
		return false
	if not selectable_species(building).has(species):
		return false
	# Allevamento (conigliera, pollaio, stalla): solo animali domestici, quindi solo a specie addomesticata.
	if is_breeding(building) and (wild or not DomesticAnimalService.is_domesticated(game_data, species)):
		return false
	var current := current_species(game_data, building, reserved)
	if current != "" and current != species:
		return false
	var taken := DomesticAnimalService.get_kept_animals(game_data, building.id).size()
	for entry in reserved:
		if int(entry.get("building_id", -1)) == building.id:
			taken += 1
	return taken < capacity(building, species)


# Edificio con posto per `species`, il più vicino a `macro_coords` (prima quelli della stessa macrocella). null se nessuno.
# `same_kind_as` (2026-11-16): solo edifici dello stesso tipo di quello (tettoia → tettoie, allevamento → allevamenti):
# lo spostamento istantaneo dei piccoli non porta mai in conigliera, ci si arriva col trasporto.
# `wild`: selvatico appena catturato, solo tettoie (has_room_for).
# Selvatici (2026-12-03, richiesta utente — prima vinceva sempre la prima costruita della macrocella): fra le tettoie della
# macrocella più vicina vince quella con più giorni di cibo per animale (_food_days, contando anche il nuovo), a parità la
# più vicina in microcelle a `micro_coords` (la trappola; (-1, -1) = non nota, resta l'ordine degli edifici).
static func find_building_with_room(game_data: GameData, world: World, species: String, macro_coords: Vector2i,
		reserved: Array = [], same_kind_as: Building = null, wild: bool = false,
		micro_coords: Vector2i = Vector2i(-1, -1)) -> Building:
	if world == null:
		return null
	var best: Building = null
	var best_distance := INF
	var best_food_days := -1.0
	var best_micro_distance := INF
	for building in world.buildings:
		if not has_room_for(game_data, building, species, reserved, wild):
			continue
		if same_kind_as != null and is_breeding(building) != is_breeding(same_kind_as):
			continue
		var distance := Vector2(Vector2i(building.macro_x, building.macro_y) - macro_coords).length()
		if distance > best_distance:
			continue
		if not wild:
			if distance < best_distance:
				best_distance = distance
				best = building
			continue
		var food_days := _food_days(game_data, building, species, reserved)
		var micro_distance := 0.0
		if micro_coords.x >= 0:
			micro_distance = Vector2(Vector2i(building.micro_x, building.micro_y) - micro_coords).length()
		var better := distance < best_distance
		if not better:
			if absf(food_days - best_food_days) > FOOD_DAYS_TIE:
				better = food_days > best_food_days
			else:
				better = micro_distance < best_micro_distance
		if better:
			best_distance = distance
			best_food_days = food_days
			best_micro_distance = micro_distance
			best = building
	return best


# Scarto sotto cui due tettoie hanno "gli stessi" giorni di cibo (decide la distanza).
const FOOD_DAYS_TIE := 0.01


# Giorni di cibo per animale di `building` se ci arriva un `species` in più: calorie in mangiatoia diviso il fabbisogno del
# giorno di chi c'è, di chi ci sta arrivando (`reserved`) e del nuovo (razione da adulto della specie).
static func _food_days(game_data: GameData, building: Building, species: String, reserved: Array) -> float:
	var rules := DomesticAnimalCalculator.get_rules(species)
	var ration := rules.daily_calories if rules != null else 0.0
	var incoming := 1
	for entry in reserved:
		if int(entry.get("building_id", -1)) == building.id:
			incoming += 1
	var needed := AnimalFeederService.daily_calories_needed(game_data, building) + ration * incoming
	if needed <= 0.0:
		return 0.0
	return AnimalFeederService.calories(game_data, building) / needed


# Cambia la specie scelta: solo a edificio vuoto e fra quelle ammesse ("" = Qualunque, NO_SPECIES = Nessuna). true se
# cambiata.
static func set_kept_species(game_data: GameData, building: Building, species: String) -> bool:
	if building == null or not DomesticAnimalService.get_kept_animals(game_data, building.id).is_empty():
		return false
	if fixed_species(building) != "":
		return false
	if species != "" and species != NO_SPECIES and not selectable_species(building).has(species):
		return false
	building.kept_species = species
	return true


# Nome mostrato di un animale tenuto: la selvatica d'origine finché non è addomesticato ("Coniglio selvatico"), poi la
# domestica.
static func display_name(animal: DomesticAnimal) -> String:
	return species_display_name(animal.species, animal.is_wild)


static func species_display_name(species: String, wild: bool) -> String:
	var rules := DomesticAnimalCalculator.get_rules(species)
	if rules == null:
		return species
	if wild and rules.wild_species_name != "":
		# Nome unico del selvatico (2026-12-03, richiesta utente): lo stesso in ogni pannello, "{specie} selvatico" o la
		# riga propria della specie (animal_wild_name_<specie>, es. il gallo che si chiama già "Gallo selvatico").
		var specific_key := "animal_wild_name_%s" % species
		var pattern := GameContext.tr_text(specific_key)
		if pattern == specific_key:
			pattern = GameContext.tr_text("animal_wild_name")
		return pattern.format({"species": GameContext.tr_text("animal_species_%s" % rules.wild_species_name)})
	return GameContext.tr_text(rules.display_name)


# --- Trasporto dai cesti (passo B2, 2026-11-12) ---

# Voce di un animale vivo portato in braccio verso la tettoia `building_id` (TrapService.CONTEXT_LIVE_ANIMALS e
# KeepAnimalAction.entries). "space": lo spazio nello zaino (peso da vivo, live_space).
static func make_entry(wild_species: String, species: String, is_male: bool, age_band: int, building_id: int,
		trap_name: String) -> Dictionary:
	return {"wild_species": wild_species, "species": species, "is_male": is_male, "age_band": age_band,
		"building_id": building_id, "space": live_space(species, age_band), "trap_name": trap_name}


# Peso da vivo nello zaino di un animale di `species` (specie domestica) nella fascia `age_band` (2026-11-16):
# DomesticAnimalRules.live_carry_space_young/_adult (vecchi come adulti); senza dato, la resa macellata (TrapService.prey_space).
static func live_space(species: String, age_band: int) -> float:
	var rules := DomesticAnimalCalculator.get_rules(species)
	if rules != null:
		var space := rules.live_carry_space_young if age_band == GameTypes.AgeBand.YOUNG else rules.live_carry_space_adult
		if space > 0.0:
			return space
	return TrapService.prey_space(species, age_band)


# Spazio degli animali vivi in braccio di chi fa `task` (2026-11-16): catture dei cesti nel context e tappe KeepAnimalAction
# ancora da fare. Pesa nel cammino (HumanIndividual.get_walk_load_space).
static func carried_live_space(task: Task) -> float:
	return entries_space(carried_live_entries(task))


# Gli animali vivi in braccio di chi fa `task` (stesse fonti di carried_live_space), voci make_entry.
static func carried_live_entries(task: Task) -> Array:
	var entries: Array = []
	if task == null:
		return entries
	entries.append_array(task.context.get(TrapService.CONTEXT_LIVE_ANIMALS, []))
	for i in range(task.current_step_index, task.steps.size()):
		var step := task.steps[i]
		if step is KeepAnimalAction:
			entries.append_array((step as KeepAnimalAction).entries)
	return entries


# Animali in braccio raggruppati per specie domestica, nell'ordine in cui compaiono (2026-11-30, richiesta utente: si
# vedono nel Carico del pannello della persona): [{"species", "count", "building_ids": Array[int]}], building_ids =
# tettoie di destinazione (senza doppioni, -1 escluso).
static func carried_live_groups(task: Task) -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	for entry in carried_live_entries(task):
		var species := String(entry.get("species", ""))
		var group: Dictionary = {}
		for existing in groups:
			if existing["species"] == species:
				group = existing
				break
		if group.is_empty():
			group = {"species": species, "count": 0, "building_ids": [] as Array[int]}
			groups.append(group)
		group["count"] = int(group["count"]) + 1
		var building_id := int(entry.get("building_id", -1))
		if building_id >= 0 and not (group["building_ids"] as Array[int]).has(building_id):
			(group["building_ids"] as Array[int]).append(building_id)
	return groups


# Posti prenotati: gli animali in braccio di tutti (context dei giri e tappe KeepAnimalAction ancora da fare), tranne
# quelli di `excluded` (la tappa che li sta sistemando). Si ricavano dalle Task aperte: una Task abbandonata li libera.
static func reservations(individuals: Array[HumanIndividual], excluded: Action = null) -> Array:
	# Animali nell'imbuto col recinto prenotato alla cattura (2026-11-18): il posto è già loro.
	var result: Array = TrapService.waiting_entries(GameSettings.active_game_data)
	# E quelli legati con la cavezza, lasciati da chi li conduceva (LedAnimalService).
	result.append_array(LedAnimalService.tied_entries(GameSettings.active_game_data))
	for member in individuals:
		for task in JobWorkScanService.open_tasks(member):
			result.append_array(task.context.get(TrapService.CONTEXT_LIVE_ANIMALS, []))
			for i in range(task.current_step_index, task.steps.size()):
				var step := task.steps[i]
				if step is KeepAnimalAction and step != excluded:
					result.append_array((step as KeepAnimalAction).entries)
	return result


# Spazio nello zaino degli animali in braccio `entries`.
static func entries_space(entries: Array) -> float:
	var space := 0.0
	for entry in entries:
		space += float(entry.get("space", 0.0))
	return space


# Punti addomesticazione per l'animale `entry` arrivato vivo in tettoia (DomesticAnimalRules.capture_points_*).
static func capture_points(entry: Dictionary) -> int:
	var rules := DomesticAnimalCalculator.get_rules(String(entry.get("species", "")))
	if rules == null:
		return 0
	match int(entry.get("age_band", GameTypes.AgeBand.ADULT)):
		GameTypes.AgeBand.YOUNG:
			return rules.capture_points_young
		GameTypes.AgeBand.OLD:
			return rules.capture_points_old
	return rules.capture_points_adult_male if bool(entry.get("is_male", false)) else rules.capture_points_adult_female


# Nasce l'individuo nella tettoia (arrivo, KeepAnimalAction): sempre selvatico, anche a specie addomesticata (2026-11-16,
# richiesta utente — un coniglio preso nel bosco non diventa domestico: lo diventano i figli nati in cattività). Data di
# nascita stimata a metà della sua fascia d'età (la trappola segna solo la fascia).
static func keep_animal(game_data: GameData, building: Building, entry: Dictionary) -> DomesticAnimal:
	var species := String(entry.get("species", ""))
	var wild_rules := DomesticAnimalCalculator.get_wild_rules(species)
	var age_years := 1.0
	if wild_rules != null:
		match int(entry.get("age_band", GameTypes.AgeBand.ADULT)):
			GameTypes.AgeBand.YOUNG:
				age_years = wild_rules.youth_duration_years * 0.5
			GameTypes.AgeBand.OLD:
				age_years = wild_rules.youth_duration_years + wild_rules.adult_duration_years + 0.5
			_:
				age_years = wild_rules.youth_duration_years + wild_rules.adult_duration_years * 0.5
	var today := game_data.get_absolute_day()
	var birth_day := today - int(age_years * GameData.DAYS_PER_YEAR)
	# Domestico comprato dai mercanti (2026-11-29, voce con "domestic"): resta domestico, niente cattura.
	var wild := not bool(entry.get("domestic", false))
	var animal := DomesticAnimalService.add_kept_animal(game_data, species, bool(entry.get("is_male", false)), birth_day,
		building.id, wild)
	if animal != null and wild:
		animal.captured_day = today
		count_stat(game_data, species, "captured")
	if animal != null:
		# Unico animale della tettoia (2026-11-14): il trappoliere lascia cibo per 3 giorni.
		if DomesticAnimalService.get_kept_animals(game_data, building.id).size() == 1:
			AnimalFeederService.add_starter_food(game_data, building, animal)
	return animal


# Animali di `species` chiusi adesso in tutte le tettoie.
static func kept_count(game_data: GameData, species: String) -> int:
	var count := 0
	for animal in game_data.domestic_animals:
		if animal.species == species and animal.building_id >= 0:
			count += 1
	return count


# Soglia "Macella oltre" della specie (GameData.domestic_slaughter_above), 0 = ∞.
static func species_slaughter_above(game_data: GameData, species: String) -> int:
	return maxi(int(game_data.domestic_slaughter_above.get(species, 0)), 0)


static func set_species_slaughter_above(game_data: GameData, species: String, value: int) -> void:
	if value > 0:
		game_data.domestic_slaughter_above[species] = value
	else:
		game_data.domestic_slaughter_above.erase(species)


# Soglia "Macella oltre" della tettoia (Building.slaughter_above), 0 = ∞, mai oltre la capienza.
static func building_slaughter_above(building: Building) -> int:
	if building == null or building.slaughter_above <= 0:
		return 0
	return mini(building.slaughter_above, capacity(building))


# true se la specie si tiene nelle tettoie (si cattura viva: punti di cattura); il cane no, è sempre libero.
static func can_be_kept(rules: DomesticAnimalRules) -> bool:
	return rules != null and (rules.capture_points_adult_male > 0 or rules.capture_points_adult_female > 0
		or rules.capture_points_young > 0 or rules.capture_points_old > 0)


# Giorni concessi a una tettoia oltre la capienza, con una soglia impostata, prima che i più giovani in più scappino
# (2026-11-14, richiesta utente: tempo per macellare).
const OVER_CAPACITY_GRACE_DAYS := 10


# true se per `building` e la specie `species` c'è almeno una soglia "Macella oltre": allora i piccoli entrano anche oltre
# la capienza (DomesticAnimalLifeService).
static func has_slaughter_threshold(game_data: GameData, building: Building, species: String) -> bool:
	return building_slaughter_above(building) > 0 or species_slaughter_above(game_data, species) > 0


# Giorni che restano prima che i più giovani in più scappino; -1 se la tettoia non è in attesa.
static func over_capacity_days_left(game_data: GameData, building: Building) -> int:
	if building == null or building.over_capacity_since_day < 0:
		return -1
	return maxi(OVER_CAPACITY_GRACE_DAYS - (game_data.get_absolute_day() - building.over_capacity_since_day), 0)


# Statistiche della cattività (GameData.domestication_stats): "captured", "died", "born".
static func count_stat(game_data: GameData, species: String, stat: String) -> void:
	var counts: Dictionary = game_data.domestication_stats.get(species, {})
	counts[stat] = int(counts.get(stat, 0)) + 1
	game_data.domestication_stats[species] = counts


static func get_stat(game_data: GameData, species: String, stat: String) -> int:
	return int(Dictionary(game_data.domestication_stats.get(species, {})).get(stat, 0))
