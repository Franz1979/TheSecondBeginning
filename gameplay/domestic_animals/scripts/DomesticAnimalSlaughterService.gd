class_name DomesticAnimalSlaughterService
extends RefCounted

# Macella (cane, passo 7, 2026-11-04): ordine del giocatore su un animale domestico, mai automatico. L'animale continua a
# girare finché la persona non lo raggiunge (SlaughterAction).

# Carcassa di un animale ucciso dentro un edificio che tiene animali (recinto, tettoia, conigliera, pollaio, stalla;
# 2026-11-18, richiesta utente): la sua macellazione è lavoro di Allevamento (crescita e velocità, ButcherAction). Salvata
# con la carcassa (GroundPileService).
const CARCASS_KEPT_KEY := "kept_in_building"
# Id dell'edificio dove l'animale è stato ucciso (2026-12-04, richiesta utente — attrezzeria degli edifici con animali): la
# macellazione della carcassa usa la lama della sua Attrezzeria prima di quella in cintura. Salvato con la carcassa.
const CARCASS_SHELTER_KEY := "shelter_id"

# Suono dell'uccisione (GameScene): Callable(DomesticAnimal), chiamata prima che il corpo sparisca.
static var kill_sound_emitter: Callable = Callable()


# true se qualcuno ha una task aperta che macella questo animale.
static func has_worker(individuals: Array, animal_id: int) -> bool:
	for member in individuals:
		for task in JobWorkScanService.open_tasks(member):
			if task_slaughters(task, animal_id):
				return true
	return false


static func task_slaughters(task: Task, animal_id: int) -> bool:
	if task == null or task.is_finished():
		return false
	for step in task.steps:
		if step is SlaughterAction and (step as SlaughterAction).animal_id == animal_id:
			return true
	return false


# Dove si macella `animal` (2026-11-14, pezzo 3): un animale in tettoia sta nella sua tettoia (la sua microcella d'origine,
# come KeepAnimalAction.walk_point), uno libero dov'è. {"macro": Vector2i, "position": Vector2}, vuoto se da nessuna parte.
static func spot(world: World, animal: DomesticAnimal) -> Dictionary:
	if animal == null:
		return {}
	if animal.building_id >= 0:
		var shelter := WarehouseManagerService.find_building(world, animal.building_id)
		if shelter == null:
			return {}
		return {"macro": Vector2i(shelter.macro_x, shelter.macro_y),
			"position": Vector2(shelter.micro_x, shelter.micro_y) + Vector2(0.5, 0.5)}
	if animal.macro_coords.x < 0:
		return {}
	return {"macro": animal.macro_coords, "position": animal.position}


# Punti persi macellando `animal` (pezzo 3): solo in tettoia e prima dell'addomesticazione (DomesticAnimalRules.
# slaughter_point_loss); 0 altrimenti.
static func point_loss(game_data: GameData, animal: DomesticAnimal) -> int:
	if animal.building_id < 0 or DomesticAnimalService.is_domesticated(game_data, animal.species):
		return 0
	var rules := DomesticAnimalCalculator.get_rules(animal.species)
	return rules.slaughter_point_loss if rules != null else 0


# Giorni di lavoro per macellare la carcassa di `animal` (2026-12-13, posti della riga per edificio di SlaughterJobProvider):
# la stessa durata di ButcherAction (carne ÷ MEAT_UNITS_PER_DAY, minimo MIN_DURATION_DAYS), con la specie e la fascia
# della carcassa che lascerebbe kill.
static func work_days(game_data: GameData, animal: DomesticAnimal, today: int) -> float:
	var species := animal.species
	var rules := DomesticAnimalCalculator.get_rules(animal.species)
	if animal.is_wild and rules != null and rules.wild_species_name != "":
		species = rules.wild_species_name
	var band := int(animal.get_age_band(today, DomesticAnimalCalculator.get_wild_rules(animal.species)))
	var meat := int(ButcherAction.compute_yields(species, band)["meat"])
	return maxf(float(meat) / ButcherAction.MEAT_UNITS_PER_DAY, ButcherAction.MIN_DURATION_DAYS)


# Toglie l'animale e lascia la carcassa macellabile. Ritorna il riferimento alla carcassa (forma di
# HuntService.CONTEXT_KILL_CARCASS), vuoto se non è stato possibile lasciarla.
static func kill(game_data: GameData, animal: DomesticAnimal) -> Dictionary:
	if kill_sound_emitter.is_valid():
		kill_sound_emitter.call(animal)
	var band := animal.get_age_band(game_data.get_absolute_day(), DomesticAnimalCalculator.get_wild_rules(animal.species))
	DebugLogging.print_birth("[NASCITE] macellato %s #%d (%s, %s, età %d, edificio %d; segno: %s)" % [animal.species, animal.id,
		"selvatico" if animal.is_wild else "domestico", "maschio" if animal.is_male else "femmina",
		animal.get_age_years(game_data.get_absolute_day()), animal.building_id,
		"senza posto" if animal.slaughter_no_room else ("WM oltre soglia" if animal.slaughter_by_wm else "manuale")])
	# In tettoia (pezzo 3): la carcassa sta alla tettoia; ancora selvatico, è della specie selvatica e ne ha le rese.
	var where := spot(GameSettings.active_world, animal)
	var macro: Vector2i = where.get("macro", animal.macro_coords)
	var position: Vector2 = where.get("position", animal.position)
	var carcass_species := animal.species
	var rules := DomesticAnimalCalculator.get_rules(animal.species)
	if animal.is_wild and rules != null and rules.wild_species_name != "":
		carcass_species = rules.wild_species_name
	var pile := GroundPileService.drop_carcass(game_data, macro, position, carcass_species, int(band))
	if pile != null and animal.building_id >= 0:
		pile.carcasses[-1][CARCASS_KEPT_KEY] = true
		pile.carcasses[-1][CARCASS_SHELTER_KEY] = animal.building_id
	if animal.body_id != 0:
		AnimalGroupRenderer.remove_live_individual(animal.body_id)
	game_data.domestic_animals.erase(animal)
	if pile == null:
		return {}
	return {
		"macro_x": pile.macro_coords.x, "macro_y": pile.macro_coords.y,
		"micro_x": pile.microcell.x, "micro_y": pile.microcell.y,
		"id": int(pile.carcasses[-1]["id"]),
		CARCASS_SHELTER_KEY: animal.building_id,
	}


# Attrezzeria degli edifici con animali (2026-12-04, richiesta utente): tettoia, conigliera, pollaio, recinto e stalla hanno
# un'Attrezzeria (BuildingToolkitService, dati dell'edificio) per gli attrezzi del lavoro con gli animali, per ora il coltello.
# Uccisione (SlaughterAction) e macellazione della carcassa (ButcherAction) usano prima quella dell'edificio dov'è l'animale,
# poi la cintura; chi prende il lavoro non va a prendere la lama se l'Attrezzeria la copre.

# L'edificio `building_id` se ha un'Attrezzeria, altrimenti null.
static func toolkit_building(world: World, building_id: int) -> Building:
	if building_id < 0 or world == null:
		return null
	var building := WarehouseManagerService.find_building(world, building_id)
	return building if BuildingToolkitService.has_toolkit(building) else null


# Attrezzeria dell'edificio che tiene `animal` (null se libero o senza Attrezzeria).
static func animal_toolkit(world: World, animal: DomesticAnimal) -> Building:
	return toolkit_building(world, animal.building_id) if animal != null else null


# Attrezzeria dell'edificio dove è stato ucciso l'animale della carcassa (null per le prede di caccia).
static func carcass_toolkit(world: World, carcass: Dictionary) -> Building:
	return toolkit_building(world, int(carcass.get(CARCASS_SHELTER_KEY, -1)))


# Categorie di `categories` che deve coprire la persona: quelle che `toolkit` (può essere null) non copre.
static func worker_categories(toolkit: Building, categories: Array) -> Array[TaskTypes.ToolCategory]:
	var typed: Array[TaskTypes.ToolCategory] = []
	for category in categories:
		typed.append(category)
	return BuildingToolkitService.filter_uncovered(toolkit, typed) if toolkit != null else typed


# Un uso per categoria: sul pezzo dell'Attrezzeria che la copre, altrimenti in cintura (come CultivationService.wear_tools).
# Ritorna gli attrezzi rotti.
static func wear_tools(individual: HumanIndividual, toolkit: Building, categories: Array[TaskTypes.ToolCategory]) -> Array[String]:
	var broken: Array[String] = []
	var toolkit_tools: Array[String] = []
	var belt_categories: Array[TaskTypes.ToolCategory] = []
	for category in categories:
		var tool_name := BuildingToolkitService.find_tool_for(toolkit, category) if toolkit != null else ""
		if tool_name == "":
			belt_categories.append(category)
		elif not toolkit_tools.has(tool_name):
			toolkit_tools.append(tool_name)
	for tool_name in toolkit_tools:
		if BuildingToolkitService.consume_use(toolkit, tool_name):
			broken.append(tool_name)
	broken.append_array(ToolGateService.consume_tool_uses(individual, belt_categories, null))
	return broken
