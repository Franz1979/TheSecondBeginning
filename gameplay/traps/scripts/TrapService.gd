class_name TrapService
extends RefCounted

# Trappole da piazzare (2026-11-07, capanna del trappoliere — prima la rete per uccelli). Generico per ogni trappola: una
# risorsa è una trappola se SecondaryResourceRules.trap_zone_job non è vuoto, e va nelle zone di lavoro con quel lavoro
# acceso (terra: "hunt", acqua: "fish"). Quante per zona: regola del WM (GameData.stock_traps_per_zone, per tipo) o il
# numero della zona (WorkArea.trap_targets), che vince. Il posto: la microcella della zona col miglior indice della preda
# (site_index), ad almeno trap_min_spacing da un'altra trappola dello stesso tipo. Montata: PlacedTrap in
# GameData.placed_traps. Lavoro "Piazza trappola": TrapJobProvider + place_trap.tres (TakeTrapAction, SetTrapAction).
# Stateless, funzioni statiche (una piccola cache del posto scelto, ricalcolata quando cambia qualcosa).

const TASK_NAME := "task_place_trap_name"
const TASK_DEFINITION_PATH := "res://gameplay/scripts/tasks/definitions/place_trap.tres"
# Svuotamento (2026-11-07): lavoro "Svuota trappola" (TrapJobProvider, empty_trap.tres, EmptyTrapAction).
const EMPTY_TASK_NAME := "task_empty_trap_name"
# Stesse Task per la nassa (2026-11-08), con un nome loro: l'esperienza a fine Task va alla pesca (task_completion_effects.tres).
const FISH_TASK_NAME := "task_place_fish_trap_name"
const EMPTY_FISH_TASK_NAME := "task_empty_fish_trap_name"
const EMPTY_TASK_DEFINITION_PATH := "res://gameplay/scripts/tasks/definitions/empty_trap.tres"
const CONTEXT_TRAP_ID := "trap_id"
# Chiavi del context della Task (JSON-native, salvate con la Task).
const CONTEXT_TRAP_NAME := "trap_name"
const CONTEXT_AREA_ID := "trap_area_id"
const CONTEXT_MACRO_X := "trap_macro_x"
const CONTEXT_MACRO_Y := "trap_macro_y"
const CONTEXT_LOT_X := "trap_lot_x"
const CONTEXT_LOT_Y := "trap_lot_y"
# Piazzamento ordinato col clic destro (2026-11-07): conta per la zona (numero voluto) ma non è il suo lavoro della lista.
const CONTEXT_MANUAL := "trap_manual"
# Giro delle reti di una zona (2026-11-07): la Task svuota più trappole (un EmptyTrapAction con la sua per tappa) e consegna
# una volta sola alla fine. CONTEXT_ROUND = true; CONTEXT_ROUND_CATCH = prede raccolte finora {risorsa: unità}.
const CONTEXT_ROUND := "trap_round"
const CONTEXT_ROUND_CATCH := "trap_round_catch"
# Lavoro di zona del giro (SecondaryResourceRules.trap_zone_job): reti e nasse hanno giri separati, con skill diverse.
const CONTEXT_ROUND_JOB := "trap_round_job"
# Chiave della skill per il montaggio (SkillActionEffects): chi è più bravo monta prima.
const SKILL_EFFECT_KEY := "trap"
const QUARRY_BIRDS := "birds"
# Nassa (2026-11-08): si monta solo sul ruscello e rende secondo i pesci a portata (StreamFishService.get_fish_in_reach).
const QUARRY_FISH := "fish"
# Mazzo di lacci (2026-11-09): conigli e pernici. Si monta fuori da bosco, ruscello, argilla e pietre, e in automatico si
# piazza comunque (numero del WM), senza guardare se ci sono le mandrie: le catture le leggeranno.
const QUARRY_SMALL_GAME := "small_game"
# Fossa con pali (2026-11-11, richiesta utente): come i lacci, ma prende le prede grosse. Lacci = specie delle mandrie con
# AnimalRules.max_hunters == 1, fossa = con max_hunters > 1 (prey_species).
const QUARRY_BIG_GAME := "big_game"
# Cesto a caduta (2026-11-12, richiesta utente — addomesticazione per cattura viva): conigli e pernici presi VIVI. Si monta
# come i lacci (dal 2026-11-18 anche senza tettoia delle gabbie: allora le prede si macellano).
const QUARRY_LIVE_SMALL_GAME := "live_small_game"
# Imbuto di caccia (2026-11-18, richiesta utente — animali grossi): prede grosse (max_hunters > 1) prese VIVE, solo con la
# spinta (trap_daily_catch_chance 0, trap_flee_fall_chance e bocca larga trap_fall_edge_cells). Svuotato da solo come la
# fossa (BIG_GAME_QUARRIES); senza posto nel recinto (trap_live_building_type) le prede si macellano.
const QUARRY_LIVE_BIG_GAME := "live_big_game"
# Trappole a preda grossa (2026-11-15): prendono le specie con max_hunters > 1 (prey_species) e si svuotano col lavoro
# proprio, fuori dal giro (is_emptied_alone). Una futura cattura viva di prede grosse va aggiunta qui.
const BIG_GAME_QUARRIES: Array[String] = [QUARRY_BIG_GAME, QUARRY_LIVE_BIG_GAME]
# Edificio dove vanno le prede vive del cesto (nota nei tooltip, notifica del giorno); le altre trappole a cattura viva lo
# dicono nel campo SecondaryResourceRules.trap_live_building_type (live_building_type_for).
const LIVE_CATCH_BUILDING_TYPE := "cage_shelter"
# Animali vivi presi dai cesti nel giro (2026-11-12, passo B2): [{"wild_species", "species", "is_male", "age_band",
# "building_id", "space", "trap_name"}] (KeptAnimalService.make_entry). Contano come posto prenotato nella tettoia e come
# spazio nello zaino; a fine giro diventano tappe KeepAnimalAction.
const CONTEXT_LIVE_ANIMALS := "trap_live_animals"
const NO_SITE := Vector2i(-1, -1)

static var _trap_names: Array[String] = []
static var _trap_names_loaded: bool = false
# Posto scelto per zona e tipo: "area_id|trap_name" -> {"key": String, "lot": Vector2i}.
static var _site_cache: Dictionary = {}


# Nomi delle risorse che sono trappole (trap_zone_job non vuoto), letti una volta.
static func list_trap_names() -> Array[String]:
	if not _trap_names_loaded:
		_trap_names_loaded = true
		for resource_name in CaloricCalculator.list_secondary_resource_names():
			var rules := get_rules(resource_name)
			if rules != null and rules.trap_zone_job != "":
				_trap_names.append(resource_name)
	return _trap_names


# Lacci, fossa e cesto a caduta (2026-11-12): prendono animali veri delle mandrie (SnareService), stessa logica; stesso
# terreno (niente alberi né pietre) e posti sparsi.
static func is_herd_quarry(rules: SecondaryResourceRules) -> bool:
	return rules != null and rules.trap_quarry in [QUARRY_SMALL_GAME, QUARRY_BIG_GAME, QUARRY_LIVE_SMALL_GAME, QUARRY_LIVE_BIG_GAME]


# Trappole a cattura viva (2026-11-12): il cesto a caduta; dal 2026-11-18 anche l'imbuto di caccia.
static func is_live_catch(rules: SecondaryResourceRules) -> bool:
	return rules != null and rules.trap_quarry in [QUARRY_LIVE_SMALL_GAME, QUARRY_LIVE_BIG_GAME]


# Edificio dove vanno le prede vive di una trappola a cattura viva: quello scritto nei suoi dati, altrimenti la tettoia.
static func live_building_type_for(rules: SecondaryResourceRules) -> String:
	if rules != null and rules.trap_live_building_type != "":
		return rules.trap_live_building_type
	return LIVE_CATCH_BUILDING_TYPE


# Trappole a preda grossa (2026-11-15, richiesta utente — «caccia grossi animali»: BIG_GAME_QUARRIES, oggi la fossa con
# pali; domani anche una cattura viva di prede grosse): fuori dal giro
# delle trappole della zona, ognuna col suo lavoro "Svuota" (TrapJobProvider, JOB_EMPTY). Il giro partiva sempre dalla
# trappola con prede più vicina (di solito una rete) e la resa della preda grossa non entrava mai nello zaino a giro
# iniziato: le fosse non venivano svuotate e le prede marcivano.
static func is_emptied_alone(rules: SecondaryResourceRules) -> bool:
	return is_big_game_quarry(rules)


static func is_big_game_quarry(rules: SecondaryResourceRules) -> bool:
	return rules != null and BIG_GAME_QUARRIES.has(rules.trap_quarry)


# Motivo per cui `trap_name` non si può piazzare adesso, già tradotto; "" se si può. Unico punto dei vincoli di
# piazzamento, letto dal lavoro di zona (X rossa), dal clic destro e dall'ordine diretto. Oggi nessun vincolo: dal
# 2026-11-18 (richiesta utente) il cesto a caduta si piazza anche senza tettoia delle gabbie — senza un posto le prede
# vive si macellano allo svuotamento (take_live_catches), con la nota nei tooltip (placement_note) e la notifica del
# giorno (LiveCatchNoticeService). Prima (2026-11-12) voleva una tettoia finita non su "Nessuna".
static func placement_blocked_reason(_world: World, _trap_name: String) -> String:
	return ""


# Nota fissa da aggiungere ai tooltip del numero di trappole (WM, zona), già tradotta; "" se il tipo non ha vincoli.
static func placement_note(trap_name: String) -> String:
	var rules := get_rules(trap_name)
	if is_live_catch(rules):
		return GameContext.tr_text("trap_live_catch_note").format({
			"building": GameContext.tr_text("building_" + live_building_type_for(rules)),
		})
	return ""


# Specie delle mandrie che la trappola prende: lacci max_hunters == 1, fossa max_hunters > 1. Vuoto per le altre.
static func prey_species(rules: SecondaryResourceRules) -> Array[String]:
	var result: Array[String] = []
	if not is_herd_quarry(rules):
		return result
	var big := is_big_game_quarry(rules)
	for species in WildFaunaService.herd_species():
		var animal_rules := AnimalCalculator.get_animal_rules(species)
		if animal_rules != null and (animal_rules.max_hunters > 1) == big:
			result.append(species)
	return result


static func get_rules(trap_name: String) -> SecondaryResourceRules:
	return CaloricCalculator.get_caloric_source_rules(trap_name)


static func is_trap(resource_name: String) -> bool:
	var rules := get_rules(resource_name)
	return rules != null and rules.trap_zone_job != ""


# Trappole di tipo `trap_name` volute in `area`: il numero della zona se c'è, altrimenti quello del WM. 0 se la zona non ha
# acceso il lavoro della trappola.
static func target_for(game_data: GameData, area: WorkArea, trap_name: String) -> int:
	var rules := get_rules(trap_name)
	if game_data == null or area == null or rules == null or not area.enabled_jobs.has(rules.trap_zone_job):
		return 0
	if area.trap_targets.has(trap_name):
		return maxi(int(area.trap_targets[trap_name]), 0)
	return maxi(int(game_data.stock_traps_per_zone.get(trap_name, 0)), 0)


# Attrezzi per svuotare `trap_name` (SecondaryResourceRules.trap_empty_tool_categories).
static func empty_tool_categories(trap_name: String) -> Array[TaskTypes.ToolCategory]:
	var categories: Array[TaskTypes.ToolCategory] = []
	var rules := get_rules(trap_name)
	if rules != null:
		for category in rules.trap_empty_tool_categories:
			if not categories.has(category):
				categories.append(category as TaskTypes.ToolCategory)
	return categories


# Attrezzi per montare `trap_name` (SecondaryResourceRules.trap_setup_tool_categories, 2026-11-11: fossa col piccone).
static func setup_tool_categories(trap_name: String) -> Array[TaskTypes.ToolCategory]:
	var categories: Array[TaskTypes.ToolCategory] = []
	var rules := get_rules(trap_name)
	if rules != null:
		for category in rules.trap_setup_tool_categories:
			if not categories.has(category):
				categories.append(category as TaskTypes.ToolCategory)
	return categories


# Attrezzi per il giro di un lavoro di zona: quelli di tutti i tipi di trappola di quel lavoro (caccia: coltello per le reti).
static func round_tool_categories(zone_job: String) -> Array[TaskTypes.ToolCategory]:
	var categories: Array[TaskTypes.ToolCategory] = []
	for trap_name in list_trap_names():
		var rules := get_rules(trap_name)
		if rules == null or rules.trap_zone_job != zone_job:
			continue
		for category in empty_tool_categories(trap_name):
			if not categories.has(category):
				categories.append(category)
	return categories


static func is_place_task(task: Task) -> bool:
	return task != null and task.task_name in [TASK_NAME, FISH_TASK_NAME] and task.context.has(CONTEXT_TRAP_NAME)


static func is_empty_task(task: Task) -> bool:
	return task != null and task.task_name in [EMPTY_TASK_NAME, EMPTY_FISH_TASK_NAME] and task.context.has(CONTEXT_TRAP_ID)


# Trappole che la Task di svuotamento visita, in ordine: una per EmptyTrapAction (la sua o, se 0, quella del context).
static func task_trap_ids(task: Task) -> Array[int]:
	var ids: Array[int] = []
	if task == null:
		return ids
	for step in task.steps:
		if step is EmptyTrapAction:
			ids.append((step as EmptyTrapAction).resolve_trap_id(task.context))
	return ids


# Trappole già nella Task di svuotamento di qualcuno (in corso o in coda), tranne `excluded`: insieme id -> true.
static func trap_ids_being_emptied(individuals: Array[HumanIndividual], excluded: HumanIndividual = null) -> Dictionary:
	var busy := {}
	for member in individuals:
		if member == excluded:
			continue
		for task in JobWorkScanService.open_tasks(member):
			if is_empty_task(task):
				for trap_id in task_trap_ids(task):
					busy[trap_id] = true
	return busy


static func find_trap(game_data: GameData, trap_id: int) -> PlacedTrap:
	if game_data == null:
		return null
	for trap in game_data.placed_traps:
		if trap.id == trap_id:
			return trap
	return null


# true se la trappola va svuotata: piena, o la preda più vecchia è lì da trap_empty_after_days giorni.
static func needs_emptying(game_data: GameData, trap: PlacedTrap) -> bool:
	var rules := get_rules(trap.trap_name)
	if rules == null or trap.catch_days.is_empty():
		return false
	# Imbuto (2026-11-18): gli animali vivi col recinto prenotato aspettano "Conduci", non lo svuotamento; si svuota appena
	# c'è da macellare (morti o senza posto).
	if is_led_catch(rules):
		return not emptyable_indices(trap, rules).is_empty()
	if trap.get_caught() >= rules.trap_capacity:
		return true
	return game_data.get_absolute_day() - trap.catch_days.min() >= rules.trap_empty_after_days


# Svuota la trappola (EmptyTrapAction all'arrivo): prende tutte le prede ancora dentro, toglie un uso (a zero la trappola
# sparisce) e restituisce {"resource", "quantity", "decay_fraction", "preys", "products"}: trap_catch_yield unità per preda,
# vecchie in media quanto le prede (giorni dalla cattura / day_durability della risorsa). Senza prede non consuma l'uso
# (quantity 0). "products": [{"resource", "quantity", "decay_fraction"}] da mettere nello zaino; per i lacci (2026-11-09)
# la macellazione di ogni preda (catch_products), altrimenti la sola trap_catch_resource. "preys": prede tolte.
static func empty(game_data: GameData, trap: PlacedTrap) -> Dictionary:
	var rules := get_rules(trap.trap_name)
	var result := {"resource": rules.trap_catch_resource if rules != null else "", "quantity": 0, "decay_fraction": 0.0,
		"preys": 0, "products": []}
	if rules == null or trap.catch_days.is_empty():
		return result
	var day := game_data.get_absolute_day()
	if is_herd_quarry(rules):
		# Imbuto (2026-11-18): restano dentro gli animali vivi che aspettano "Conduci"; l'uso si toglie quando resta vuoto.
		var indices := emptyable_indices(trap, rules)
		result["preys"] = indices.size()
		_count_outcome(game_data, trap, rules, HuntTrapStatsService.TRAP_RECOVERED, indices)
		result["products"] = catch_products(trap, day, indices)
		for product in result["products"]:
			result["quantity"] = int(result["quantity"]) + int(product["quantity"])
			if String(product["resource"]) == "hide":
				HuntTrapStatsService.add_hides_produced(game_data, HuntTrapStatsService.HIDE_SOURCE_TRAPS, int(product["quantity"]))
		for i in range(indices.size() - 1, -1, -1):
			_remove_catch(trap, indices[i])
		if trap.catch_days.is_empty():
			_consume_use(game_data, trap, rules, day, "ultimo svuotamento")
		game_data.placed_traps_revision += 1
		return result
	result["preys"] = trap.get_caught()
	_count_outcome(game_data, trap, rules, HuntTrapStatsService.TRAP_RECOVERED)
	var total_age := 0
	for catch_day in trap.catch_days:
		total_age += maxi(day - catch_day, 0)
	var caught := trap.get_caught()
	var resource_rules := get_rules(rules.trap_catch_resource)
	var durability := float(resource_rules.day_durability) if resource_rules != null else 0.0
	if durability > 0.0:
		result["decay_fraction"] = clampf(float(total_age) / float(caught) / durability, 0.0, 1.0)
	result["quantity"] = caught * maxi(rules.trap_catch_yield, 0)
	result["products"] = [{"resource": result["resource"], "quantity": result["quantity"], "decay_fraction": result["decay_fraction"]}]
	trap.clear_catches()
	_consume_use(game_data, trap, rules, day, "ultimo svuotamento")
	game_data.placed_traps_revision += 1
	return result


# Prodotti della macellazione delle prede di un laccio (2026-11-09): per preda ButcherAction.compute_yields(specie, età),
# ognuno vecchio quanto la preda (giorni dalla cattura / day_durability del prodotto). Una voce per preda e prodotto.
static func catch_products(trap: PlacedTrap, day: int, indices: Array[int] = []) -> Array:
	var products: Array = []
	for i in range(trap.catch_days.size()):
		if not indices.is_empty() and not indices.has(i):
			continue
		var species := trap.catch_species[i] if i < trap.catch_species.size() else ""
		var age_band := trap.catch_ages[i] if i < trap.catch_ages.size() else int(GameTypes.AgeBand.ADULT)
		var yields := ButcherAction.compute_yields(species, age_band)
		for resource_name in yields:
			var quantity := int(yields[resource_name])
			if quantity <= 0:
				continue
			var resource_rules := get_rules(String(resource_name))
			var durability := float(resource_rules.day_durability) if resource_rules != null else 0.0
			var decay := clampf(float(maxi(day - trap.catch_days[i], 0)) / durability, 0.0, 1.0) if durability > 0.0 else 0.0
			products.append({"resource": String(resource_name), "quantity": quantity, "decay_fraction": decay})
	return products


# Spazio nello zaino dei prodotti della macellazione di una preda (ButcherAction.compute_yields): anche lo spazio che
# occupa un animale vivo portato in braccio (passo B2, 2026-11-12, "spazio = sua carne").
static func prey_space(species: String, age_band: int) -> float:
	var space := 0.0
	var yields := ButcherAction.compute_yields(species, age_band)
	for resource_name in yields:
		var product_rules := CaloricCalculator.get_caloric_source_rules(String(resource_name))
		space += float(yields[resource_name]) * (product_rules.space_per_unit if product_rules != null else 0.0)
	return space


# Cattura viva allo svuotamento (2026-11-12, passo B2): toglie dal cesto gli animali ancora vivi che hanno un posto in una
# tettoia (KeptAnimalService.find_building_with_room, contando i posti già prenotati da `reserved` e da quelli presi qui) e
# li restituisce come voci da portare in braccio (KeptAnimalService.make_entry). Quelli senza posto e i morti restano: li
# macella empty(). Se il cesto resta vuoto, l'uso lo toglie qui (empty() senza prede non lo toglie).
static func take_live_catches(game_data: GameData, world: World, trap: PlacedTrap, reserved: Array) -> Array:
	var taken: Array = []
	var rules := get_rules(trap.trap_name)
	# Imbuto (2026-11-18): le prede grosse non si portano in braccio; il posto lo prenotano alla cattura (reserve_pen) e le
	# porta "Conduci al recinto". Quelle senza posto le macella empty().
	if not is_live_catch(rules) or is_led_catch(rules) or trap.catch_days.is_empty():
		return taken
	for i in range(trap.catch_days.size() - 1, -1, -1):
		if not trap.is_catch_alive(i):
			continue
		var wild_species := trap.catch_species[i] if i < trap.catch_species.size() else ""
		var species := KeptAnimalService.domestic_species_for_wild(wild_species)
		if species == "":
			continue
		var building := KeptAnimalService.find_building_with_room(game_data, world, species, trap.macro_coords, reserved + taken,
			null, true, trap.lot)
		if building == null:
			log_line("%s #%d: %s vivo ma nessuna tettoia con posto, si macella" % [trap.trap_name, trap.id, wild_species])
			LiveCatchNoticeService.record(game_data, wild_species, species, live_building_type_for(rules))
			continue
		var age_band := trap.catch_ages[i] if i < trap.catch_ages.size() else int(GameTypes.AgeBand.ADULT)
		var is_male := i < trap.catch_sexes.size() and trap.catch_sexes[i] == 1
		taken.append(KeptAnimalService.make_entry(wild_species, species, is_male, age_band, building.id, trap.trap_name))
		HuntTrapStatsService.add_trap_outcome(game_data, trap.trap_name, wild_species, HuntTrapStatsService.TRAP_RECOVERED)
		_remove_catch(trap, i)
	if taken.is_empty():
		return taken
	if trap.catch_days.is_empty():
		_consume_use(game_data, trap, rules, game_data.get_absolute_day(), "ultimo svuotamento")
	game_data.placed_traps_revision += 1
	return taken


# Prede grosse condotte (2026-11-18, imbuto di caccia — lavoro "Conduci al recinto"): le trappole con QUARRY_LIVE_BIG_GAME.
static func is_led_catch(rules: SecondaryResourceRules) -> bool:
	return rules != null and rules.trap_quarry == QUARRY_LIVE_BIG_GAME


# true se la preda `index` aspetta "Conduci": viva e con un recinto prenotato.
static func is_waiting_to_be_led(trap: PlacedTrap, index: int) -> bool:
	return trap.is_catch_alive(index) and trap.pen_id_of(index) >= 0


# Prede che lo svuotamento prende: tutte, tranne (imbuto) quelle che aspettano "Conduci".
static func emptyable_indices(trap: PlacedTrap, rules: SecondaryResourceRules) -> Array[int]:
	var indices: Array[int] = []
	for i in range(trap.catch_days.size()):
		if is_led_catch(rules) and is_waiting_to_be_led(trap, i):
			continue
		indices.append(i)
	return indices


# Prenota alla cattura il recinto per la preda `index` appena presa (2026-11-18, richiesta utente: "alla cattura"). Solo
# imbuto e animale vivo: il recinto con posto più vicino, contando i posti già prenotati (KeptAnimalService.reservations,
# anche quelli delle trappole). Nessuno: resta -1, avviso, e allo svuotamento si macella.
static func reserve_pen(game_data: GameData, trap: PlacedTrap, rules: SecondaryResourceRules, index: int) -> void:
	while trap.catch_pen_ids.size() <= index:
		trap.catch_pen_ids.append(-1)
	if not is_led_catch(rules) or not trap.is_catch_alive(index):
		return
	var wild_species := trap.catch_species[index] if index < trap.catch_species.size() else ""
	var species := KeptAnimalService.domestic_species_for_wild(wild_species)
	if species == "":
		return
	var pen := KeptAnimalService.find_building_with_room(game_data, GameSettings.active_world, species, trap.macro_coords,
		KeptAnimalService.reservations(GameSettings.active_human_individuals), null, true, trap.lot)
	if pen == null:
		log_line("%s #%d: %s vivo ma nessun recinto con posto, si macellerà" % [trap.trap_name, trap.id, wild_species])
		LiveCatchNoticeService.record(game_data, wild_species, species, live_building_type_for(rules))
		return
	trap.catch_pen_ids[index] = pen.id
	log_line("%s #%d: %s vivo, posto prenotato nel %s #%d" % [trap.trap_name, trap.id, wild_species, pen.building_type_name, pen.id])


# Voci (KeptAnimalService.make_entry, "led" e spazio 0) delle prede che aspettano "Conduci" in tutte le trappole: posti
# prenotati per KeptAnimalService.reservations.
static func waiting_entries(game_data: GameData) -> Array:
	var entries: Array = []
	if game_data == null:
		return entries
	for trap in game_data.placed_traps:
		for i in range(trap.catch_days.size()):
			if is_waiting_to_be_led(trap, i):
				entries.append(led_entry(trap, i, trap.pen_id_of(i)))
	return entries


# Voce dell'animale `index` della trappola condotto al recinto `pen_id`: senza spazio nello zaino (non si porta in braccio).
static func led_entry(trap: PlacedTrap, index: int, pen_id: int) -> Dictionary:
	var wild_species := trap.catch_species[index] if index < trap.catch_species.size() else ""
	var age_band := trap.catch_ages[index] if index < trap.catch_ages.size() else int(GameTypes.AgeBand.ADULT)
	var is_male := index < trap.catch_sexes.size() and trap.catch_sexes[index] == 1
	var entry := KeptAnimalService.make_entry(wild_species, KeptAnimalService.domestic_species_for_wild(wild_species), is_male,
		age_band, pen_id, trap.trap_name)
	entry["space"] = 0.0
	entry["led"] = true
	entry["catch_day"] = trap.catch_days[index]
	return entry


# Indici delle prede che aspettano "Conduci" in `trap`, prima quelle con meno giorni da vivere.
static func waiting_indices(trap: PlacedTrap, day: int) -> Array[int]:
	var indices: Array[int] = []
	for i in range(trap.catch_days.size()):
		if is_waiting_to_be_led(trap, i):
			indices.append(i)
	indices.sort_custom(func(a: int, b: int) -> bool:
		return live_survival_days(trap, a) - (day - trap.catch_days[a]) < live_survival_days(trap, b) - (day - trap.catch_days[b]))
	return indices


# Giorni che restano da vivere alla preda che ne ha meno fra quelle che aspettano "Conduci" in `trap` (INF se nessuna).
static func days_left_to_lead(trap: PlacedTrap, day: int) -> float:
	var best := INF
	for i in waiting_indices(trap, day):
		best = minf(best, float(live_survival_days(trap, i) - (day - trap.catch_days[i])))
	return best


# Toglie dalla trappola la preda `index` presa con la cavezza (PutHalterAction) e ne restituisce la voce. Contata come
# recuperata; trappola vuota: un uso in meno, come l'ultimo svuotamento.
static func take_led_catch(game_data: GameData, trap: PlacedTrap, index: int) -> Dictionary:
	var rules := get_rules(trap.trap_name)
	var entry := led_entry(trap, index, trap.pen_id_of(index))
	HuntTrapStatsService.add_trap_outcome(game_data, trap.trap_name, String(entry["wild_species"]), HuntTrapStatsService.TRAP_RECOVERED)
	_remove_catch(trap, index)
	if trap.catch_days.is_empty() and rules != null:
		_consume_use(game_data, trap, rules, game_data.get_absolute_day(), "ultimo animale condotto via")
	game_data.placed_traps_revision += 1
	return entry


# Giorni di macellazione sul posto delle prede di un laccio (ritmo di ButcherAction); 0 per le altre trappole. Dal
# 2026-11-18 contano anche gli animali vivi (cesto, imbuto): senza posto si macellano lì (take_live_catches), e quelli
# che hanno posto allungano di poco la tappa (stima, da rivedere con la cavezza).
static func butcher_days(trap: PlacedTrap) -> float:
	var rules := get_rules(trap.trap_name)
	if rules == null or not is_herd_quarry(rules):
		return 0.0
	var days := 0.0
	for i in range(trap.catch_days.size()):
		if is_waiting_to_be_led(trap, i):
			continue
		var species := trap.catch_species[i] if i < trap.catch_species.size() else ""
		var age_band := trap.catch_ages[i] if i < trap.catch_ages.size() else int(GameTypes.AgeBand.ADULT)
		var meat := float(ButcherAction.compute_yields(species, age_band)["meat"])
		days += maxf(meat / ButcherAction.MEAT_UNITS_PER_DAY, ButcherAction.MIN_DURATION_DAYS)
	return days


# Toglie un uso alla trappola e fa ripartire il conto dell'usura a riposo. A zero usi la trappola è rotta: sparisce (le
# prede rimaste si perdono) e il posto va a riposo. true se si è rotta.
static func _consume_use(game_data: GameData, trap: PlacedTrap, rules: SecondaryResourceRules, day: int, reason: String) -> bool:
	var uses := trap.get_remaining_uses() - 1
	trap.instance[ToolInstance.KEY_REMAINING_USES] = uses
	trap.last_wear_day = day
	if uses > 0:
		return false
	# Prede rimaste dentro la trappola che si rompe: perse, contate come marcite.
	_count_outcome(game_data, trap, rules, HuntTrapStatsService.TRAP_SPOILED)
	game_data.placed_traps.erase(trap)
	if rules.trap_rest_days > 0:
		game_data.broken_traps.append({
			"id": trap.id, "trap_name": trap.trap_name, "macro_x": trap.macro_coords.x, "macro_y": trap.macro_coords.y,
			"lot_x": trap.lot.x, "lot_y": trap.lot.y, "broken_day": day,
		})
	log_line("%s #%d in %s %s: %s, la trappola è rotta (posto a riposo %d giorni)" % [trap.trap_name, trap.id, trap.macro_coords, trap.lot, reason, rules.trap_rest_days])
	return true


# Task "Piazza trappola" ancora aperte di tutti (in corso o in coda).
static func open_place_tasks(individuals: Array[HumanIndividual]) -> Array[Task]:
	var result: Array[Task] = []
	for member in individuals:
		if member == null:
			continue
		for task in JobWorkScanService.open_tasks(member):
			if is_place_task(task):
				result.append(task)
	return result


# Trappole di tipo `trap_name` della zona: montate più quelle in viaggio verso di lei.
static func count_for_area(game_data: GameData, individuals: Array[HumanIndividual], area: WorkArea, trap_name: String) -> int:
	var count := 0
	for trap in game_data.placed_traps:
		if trap.trap_name == trap_name and trap.work_area_id == area.id:
			count += 1
	for task in open_place_tasks(individuals):
		if String(task.context[CONTEXT_TRAP_NAME]) == trap_name and int(task.context.get(CONTEXT_AREA_ID, 0)) == area.id:
			count += 1
	return count


# Parte fissa dell'indice della preda sulla microcella (senza stagione): 0 = qui non prende niente.
static func site_index(trap_name: String, world: World, macro_coords: Vector2i, lot: Vector2i) -> float:
	var rules := get_rules(trap_name)
	if rules == null or world == null:
		return 0.0
	match rules.trap_quarry:
		QUARRY_BIRDS:
			var cell := world.get_cell_at(macro_coords.x, macro_coords.y)
			var state := world.get_cell_state_at(macro_coords.x, macro_coords.y)
			if cell == null or state == null:
				return 0.0
			return BirdPresenceService.get_site_index(state, cell.biome, lot)
		QUARRY_FISH:
			var game_data: GameData = GameSettings.active_game_data
			var cell := world.get_cell_at(macro_coords.x, macro_coords.y)
			var state := world.get_cell_state_at(macro_coords.x, macro_coords.y)
			if game_data == null or cell == null or state == null:
				return 0.0
			var fish := StreamFishService.get_fish_in_reach(state, StreamMicrocellService.get_positions(world, cell),
				macro_coords.x, macro_coords.y, lot, game_data.get_absolute_day())
			return clampf(float(fish) / float(StreamFishService.TRAP_FULL_FISH), 0.0, 1.0)
		QUARRY_SMALL_GAME, QUARRY_BIG_GAME, QUARRY_LIVE_SMALL_GAME, QUARRY_LIVE_BIG_GAME:
			return 1.0
	return 0.0


# Indice del momento (stagione compresa) da quello fisso del posto.
static func current_index(trap_name: String, p_site_index: float, season: GameTypes.Season) -> float:
	var rules := get_rules(trap_name)
	if rules == null:
		return 0.0
	match rules.trap_quarry:
		QUARRY_BIRDS:
			return BirdPresenceService.apply_season(p_site_index, season)
		QUARRY_FISH, QUARRY_SMALL_GAME, QUARRY_BIG_GAME, QUARRY_LIVE_SMALL_GAME, QUARRY_LIVE_BIG_GAME:
			return p_site_index
	return 0.0


# true se l'indice del momento basta per montarci una trappola (almeno "pochi").
static func is_worth_setting(trap_name: String, index: float) -> bool:
	var rules := get_rules(trap_name)
	if rules == null:
		return false
	match rules.trap_quarry:
		QUARRY_BIRDS:
			return BirdPresenceService.level_for_index(index) != BirdPresenceService.Level.NONE
		QUARRY_FISH, QUARRY_SMALL_GAME, QUARRY_BIG_GAME, QUARRY_LIVE_SMALL_GAME, QUARRY_LIVE_BIG_GAME:
			return index > 0.0
	return false


# true se il tipo di trappola si può montare lì quanto a terreno: la nassa solo sul ruscello, le altre mai; nessuna
# sull'argilla, scoperta o no (2026-11-12, richiesta utente — prima solo i lacci e solo dopo la scoperta; quelle già
# montate sull'argilla restano finché si rompono); lacci e fossa (2026-11-09) nemmeno su alberi o pietre (`stone_lots`,
# da _stone_lots_of).
static func _fits_ground(rules: SecondaryResourceRules, stream_positions: Dictionary, lot: Vector2i, macro_state: MacroCellState, stone_lots: Dictionary) -> bool:
	if stream_positions.has(lot) != (rules.trap_quarry == QUARRY_FISH):
		return false
	if macro_state == null or ClayDepositService.has_clay(macro_state, lot):
		return false
	if not is_herd_quarry(rules):
		return true
	if stone_lots.has(lot):
		return false
	return not (macro_state.tree_claimed_lots.has(lot) and VegetationLotIndex.has_lot(macro_state, GameTypes.WorldObjectType.TREE, lot))


# Microcelle con pietre della cella, come insieme (stone_positions è un Array).
static func _stone_lots_of(macro_state: MacroCellState) -> Dictionary:
	var lots := {}
	if macro_state != null:
		for pos in macro_state.stone_positions:
			lots[pos] = true
	return lots


static func _stream_positions_of(world: World, macro_coords: Vector2i) -> Dictionary:
	return StreamMicrocellService.get_positions(world, world.get_cell_at(macro_coords.x, macro_coords.y))


# Posto per una nuova trappola di tipo `trap_name` in `area`: la microcella della zona col miglior indice del momento,
# senza edifici, ad almeno trap_min_spacing da ogni trappola dello stesso tipo (montate o in viaggio). NO_SITE se nessuna
# vale. Ricalcolato solo quando cambiano giorno, zona, trappole o Task aperte.
static func choose_site(game_data: GameData, world: World, individuals: Array[HumanIndividual], area: WorkArea, trap_name: String) -> Vector2i:
	var rules := get_rules(trap_name)
	if rules == null or world == null or area == null:
		return NO_SITE
	# `taken` (stesso tipo): per la distanza minima. `other_lots` (2026-11-12, richiesta utente — fossa sopra un laccio):
	# microcelle di trappole di altri tipi, montate o in viaggio, mai la stessa microcella (come il clic destro,
	# placeable_traps). `resting`: posti a riposo di trappole rotte di qualunque tipo.
	var taken: Array[Vector2i] = []
	var other_lots: Array[Vector2i] = []
	for trap in game_data.placed_traps:
		if trap.macro_coords != area.macro_coords:
			continue
		if trap.trap_name == trap_name:
			taken.append(trap.lot)
		else:
			other_lots.append(trap.lot)
	for task in open_place_tasks(individuals):
		if Vector2i(int(task.context.get(CONTEXT_MACRO_X, -1)), int(task.context.get(CONTEXT_MACRO_Y, -1))) != area.macro_coords:
			continue
		var task_lot := Vector2i(int(task.context.get(CONTEXT_LOT_X, -1)), int(task.context.get(CONTEXT_LOT_Y, -1)))
		if String(task.context[CONTEXT_TRAP_NAME]) == trap_name:
			taken.append(task_lot)
		else:
			other_lots.append(task_lot)
	var day := game_data.get_absolute_day()
	var cache_id := "%d|%s" % [area.id, trap_name]
	var resting := {}
	for broken in broken_in_macro_cell(game_data, area.macro_coords):
		resting[Vector2i(int(broken.get("lot_x", -1)), int(broken.get("lot_y", -1)))] = true
	for lot in other_lots:
		resting[lot] = true
	var cache_key := "%d|%d|%s|%d|%s" % [day, area.revision, str(taken), world.buildings.size(), str(resting.keys())]
	var cached: Dictionary = _site_cache.get(cache_id, {})
	if String(cached.get("key", "")) == cache_key:
		return cached["lot"]
	var occupied := _building_lots(world, area.macro_coords)
	var season := SeasonCalculator.get_season_for_day(game_data.current_day)
	var best := NO_SITE
	var best_index := 0.0
	var stream_positions := _stream_positions_of(world, area.macro_coords)
	var macro_state := world.get_cell_state_at(area.macro_coords.x, area.macro_coords.y)
	var stone_lots := _stone_lots_of(macro_state) if is_herd_quarry(rules) else {}
	# Area libera (trap_clear_radius, imbuto di caccia): niente trappole di nessun tipo, montate, in viaggio o a riposo.
	var trap_area_lots := resting.duplicate()
	for lot in taken:
		trap_area_lots[lot] = true
	var best_score := 0.0
	for y in range(area.rect.position.y, area.rect.end.y):
		for x in range(area.rect.position.x, area.rect.end.x):
			var lot := Vector2i(x, y)
			if occupied.has(lot) or resting.has(lot) or not _fits_ground(rules, stream_positions, lot, macro_state, stone_lots) \
					or not _far_from(lot, taken, rules.trap_min_spacing) \
					or not _area_is_clear(rules, lot, occupied, stream_positions, stone_lots, trap_area_lots) \
					or _inside_clear_area(game_data, area.macro_coords, lot):
				continue
			var index := current_index(trap_name, site_index(trap_name, world, area.macro_coords, lot), season)
			if not is_worth_setting(trap_name, index):
				continue
			# Lacci: tutti i posti valgono uguale; uno sparso a caso (stabile per microcella) invece del primo in alto a sinistra.
			var score := index + (_scatter(lot, area.id) if is_herd_quarry(rules) else 0.0)
			if score > best_score:
				best_score = score
				best_index = index
				best = lot
	if String(cached.get("key", "")).is_empty() or cached.get("lot", NO_SITE) != best:
		log_line("zona #%d %s, %s: %s" % [area.id, area.name, trap_name,
			"posto %s, indice %.2f (%d già prese o in viaggio)" % [best, best_index, taken.size()] if best != NO_SITE else "nessun posto che valga"])
	_site_cache[cache_id] = {"key": cache_key, "lot": best}
	return best


# Numero piccolo (0..0.001) e stabile per microcella e zona: sparge i posti che valgono uguale.
static func _scatter(lot: Vector2i, area_id: int) -> float:
	return float(absi(hash(Vector3i(lot.x, lot.y, area_id))) % 1000) * 0.000001


# Trappole piazzabili a mano sulla microcella (clic destro, 2026-11-07): [{"trap_name", "index", "level"}] per ogni tipo
# con una trappola pronta in un edificio e l'indice del momento almeno "pochi". Vuoto se sulla microcella c'è un edificio,
# una trappola montata o a riposo (di qualunque tipo: una sola per microcella) o un piazzamento già in viaggio.
static func placeable_traps(game_data: GameData, world: World, individuals: Array[HumanIndividual], macro_coords: Vector2i, lot: Vector2i) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if game_data == null or world == null:
		return result
	if not traps_at(game_data, macro_coords, lot).is_empty() or _building_lots(world, macro_coords).has(lot):
		return result
	for broken in broken_in_macro_cell(game_data, macro_coords):
		if Vector2i(int(broken.get("lot_x", -1)), int(broken.get("lot_y", -1))) == lot:
			return result
	for task in open_place_tasks(individuals):
		if Vector2i(int(task.context.get(CONTEXT_MACRO_X, -1)), int(task.context.get(CONTEXT_MACRO_Y, -1))) == macro_coords 				and Vector2i(int(task.context.get(CONTEXT_LOT_X, -1)), int(task.context.get(CONTEXT_LOT_Y, -1))) == lot:
			return result
	var season := SeasonCalculator.get_season_for_day(game_data.current_day)
	var stream_positions := _stream_positions_of(world, macro_coords)
	var macro_state := world.get_cell_state_at(macro_coords.x, macro_coords.y)
	var stone_lots := _stone_lots_of(macro_state)
	# Area libera (trap_clear_radius, imbuto di caccia) e aree degli imbuti già montati (2026-11-18). Qui la microcella
	# non ha trappole né piazzamenti in viaggio (controllato sopra): bastano quelle attorno.
	var building_lots := _building_lots(world, macro_coords)
	var trap_area_lots := trap_lots(game_data, macro_coords)
	for broken in broken_in_macro_cell(game_data, macro_coords):
		trap_area_lots[Vector2i(int(broken.get("lot_x", -1)), int(broken.get("lot_y", -1)))] = true
	for task in open_place_tasks(individuals):
		if Vector2i(int(task.context.get(CONTEXT_MACRO_X, -1)), int(task.context.get(CONTEXT_MACRO_Y, -1))) == macro_coords:
			trap_area_lots[Vector2i(int(task.context.get(CONTEXT_LOT_X, -1)), int(task.context.get(CONTEXT_LOT_Y, -1)))] = true
	var inside_clear_area := _inside_clear_area(game_data, macro_coords, lot)
	for trap_name in list_trap_names():
		var rules := get_rules(trap_name)
		if not _fits_ground(rules, stream_positions, lot, macro_state, stone_lots) or not WarehouseSelectionService.has_retrieval_source(world, trap_name):
			continue
		if inside_clear_area or not _area_is_clear(rules, lot, building_lots, stream_positions, stone_lots, trap_area_lots):
			continue
		var index := current_index(trap_name, site_index(trap_name, world, macro_coords, lot), season)
		var level := -1
		if rules.trap_quarry == QUARRY_FISH:
			# A mano la nassa si monta anche senza pesci (2026-11-08, richiesta utente): la scelta è del giocatore.
			var cell := world.get_cell_at(macro_coords.x, macro_coords.y)
			var state := world.get_cell_state_at(macro_coords.x, macro_coords.y)
			level = int(StreamFishService.level_for_count(StreamFishService.get_fish_in_reach(
				state, stream_positions, macro_coords.x, macro_coords.y, lot, game_data.get_absolute_day()))) if state != null and cell != null else 0
		else:
			if not is_worth_setting(trap_name, index):
				continue
			if rules.trap_quarry == QUARRY_BIRDS:
				level = int(BirdPresenceService.level_for_index(index))
		# Vincolo di piazzamento (2026-11-12, cesto senza tettoia delle gabbie): la voce resta, spenta, col motivo.
		result.append({"trap_name": trap_name, "index": index, "level": level, "quarry": rules.trap_quarry,
			"blocked_reason": placement_blocked_reason(world, trap_name)})
	return result


# Zona per una trappola piazzata a mano: la prima che contiene la microcella e ha acceso il lavoro della trappola (conta per
# il suo numero voluto), altrimenti 0.
static func area_for_lot(game_data: GameData, macro_coords: Vector2i, lot: Vector2i, trap_name: String) -> int:
	var rules := get_rules(trap_name)
	if game_data == null or rules == null:
		return 0
	for area in game_data.work_areas:
		if area.macro_coords == macro_coords and area.rect.has_point(lot) and area.enabled_jobs.has(rules.trap_zone_job):
			return area.id
	return 0


static func log_line(text: String) -> void:
	if DebugLogging.ENABLED and DebugLogging.SHOW_TRAP_LOGS:
		print("[TRAP] giorno %d — %s" % [GameSettings.active_game_data.get_absolute_day() if GameSettings.active_game_data != null else -1, text])


# Monta la trappola: PlacedTrap nuova in game_data, con l'indice fisso del posto calcolato adesso.
static func place(game_data: GameData, world: World, trap_name: String, instance: Dictionary, macro_coords: Vector2i, lot: Vector2i, area_id: int) -> PlacedTrap:
	var trap := PlacedTrap.new()
	trap.id = game_data.allocate_placed_trap_id()
	trap.trap_name = trap_name
	trap.macro_coords = macro_coords
	trap.lot = lot
	trap.instance = ToolInstance.normalized(instance)
	trap.placed_day = game_data.get_absolute_day()
	trap.last_wear_day = trap.placed_day
	trap.site_index = site_index(trap_name, world, macro_coords, lot)
	trap.work_area_id = area_id
	game_data.placed_traps.append(trap)
	game_data.placed_traps_revision += 1
	HuntTrapStatsService.add_trap_placed(game_data, trap_name)
	return trap


# Giro giornaliero delle trappole montate (2026-11-07, GameTimeService._on_day_advanced): le prede lasciate troppo a lungo
# marciscono, poi un tiro per trappola non piena. Le trappole sono poche: costa niente.
static func advance_daily(game_data: GameData, world: World) -> void:
	if game_data == null or (game_data.placed_traps.is_empty() and game_data.broken_traps.is_empty()):
		SnareService.end_day(game_data)
		return
	var day := game_data.get_absolute_day()
	var season := SeasonCalculator.get_season_for_day(game_data.current_day)
	SnareService.log_day_passages(game_data)
	var changed := _end_rests(game_data, day)
	for trap in game_data.placed_traps.duplicate():
		var rules := get_rules(trap.trap_name)
		if rules == null:
			continue
		if _kill_live_catches(trap, rules, day):
			changed = true
		if _spoil_old_catches(game_data, trap, rules, day):
			changed = true
		# Usura a riposo (2026-11-07): trap_idle_wear_days senza svuotamenti = un uso in meno.
		if rules.trap_idle_wear_days > 0 and day - trap.last_wear_day >= rules.trap_idle_wear_days:
			changed = true
			if _consume_use(game_data, trap, rules, day, "usura senza svuotamenti"):
				continue
			log_line("%s #%d in %s %s: usura senza svuotamenti, usi rimasti %d" % [trap.trap_name, trap.id, trap.macro_coords, trap.lot, trap.get_remaining_uses()])
		if trap.get_caught() >= rules.trap_capacity:
			continue
		# Lacci (2026-11-09): una preda vera al giorno al massimo, dai passaggi del giorno (SnareService).
		if is_herd_quarry(rules):
			var species := SnareService.roll_catch(game_data, trap, rules, randf())
			if species == "":
				continue
			var age_band := SnareService.take_prey(game_data, trap, rules, species)
			trap.catch_days.append(day)
			trap.catch_species.append(species)
			trap.catch_ages.append(age_band)
			# Cattura viva (2026-11-12, cesto a caduta): l'animale resta vivo, col suo sesso tirato a caso.
			var alive := is_live_catch(rules)
			trap.catch_sexes.append((1 if randf() < 0.5 else 0) if alive else -1)
			trap.catch_death_days.append(-1 if alive else day)
			reserve_pen(game_data, trap, rules, trap.get_caught() - 1)
			changed = true
			HuntTrapStatsService.add_trap_catch(game_data, trap.trap_name, species)
			log_line("%s #%d in %s %s: preso %s%s (ora %d/%d)" % [trap.trap_name, trap.id, trap.macro_coords, trap.lot, species,
				(" vivo, %s" % ("maschio" if trap.catch_sexes[-1] == 1 else "femmina")) if alive else "", trap.get_caught(), rules.trap_capacity])
			continue
		# Nassa: i pesci a portata si contano ogni giorno, e il pescato esce davvero dal ruscello.
		var index_now: float = site_index(trap.trap_name, world, trap.macro_coords, trap.lot) if rules.trap_quarry == QUARRY_FISH else trap.site_index
		var caught := roll_catch(rules, current_index(trap.trap_name, index_now, season), randf())
		caught = mini(caught, rules.trap_capacity - trap.get_caught())
		if rules.trap_quarry == QUARRY_FISH and caught > 0:
			caught = _take_stream_fish(world, trap, caught, day)
		if caught <= 0:
			continue
		for i in range(caught):
			trap.catch_days.append(day)
			trap.catch_death_days.append(day)
		changed = true
		HuntTrapStatsService.add_trap_catch(game_data, trap.trap_name, rules.trap_catch_resource, caught)
		log_line("%s #%d in %s %s: prese %d (ora %d/%d)" % [trap.trap_name, trap.id, trap.macro_coords, trap.lot, caught, trap.get_caught(), rules.trap_capacity])
	SnareService.end_day(game_data)
	if changed:
		game_data.placed_traps_revision += 1


# Svuotamenti inutili (2026-11-07, richiesta utente): chi va a svuotare una trappola che nel frattempo è tornata vuota
# (prede marcite) o non c'è più perde il lavoro prima di arrivarci: tolto dalla coda, o fermato se è in corso. Chi la sta
# già svuotando (EmptyTrapAction iniziata o fatta) va avanti. Un giro si toglie solo se tutte le sue trappole sono vuote
# (le altre le salta strada facendo). Dopo advance_daily (GameTimeService).
static func release_needless_empty_tasks(ctx: GameContext, effects: GameEffects) -> void:
	if ctx.game_data == null:
		return
	for member in ctx.individuals:
		for task in JobWorkScanService.open_tasks(member):
			if not is_empty_task(task) or _empty_step_reached(task):
				continue
			var trap_ids := task_trap_ids(task)
			var has_catch := false
			for trap_id in trap_ids:
				var trap := find_trap(ctx.game_data, trap_id)
				if trap != null and not emptyable_indices(trap, get_rules(trap.trap_name)).is_empty():
					has_catch = true
					break
			if has_catch:
				continue
			log_line("#%d %s: svuotamento di %s %s tolto, le trappole sono vuote" % [member.id, member.name,
				String(task.context.get(CONTEXT_TRAP_NAME, "")), str(trap_ids)])
			if task == member.current_task:
				TaskCancelService.stop_current_task(ctx, member, effects, "trappola vuota")
			else:
				member.task_queue.erase(task)


# true se la Task di svuotamento è già arrivata al passo EmptyTrapAction (in corso o fatto).
static func _empty_step_reached(task: Task) -> bool:
	for i in range(task.steps.size()):
		if task.steps[i] is EmptyTrapAction:
			return task.current_step_index >= i
	return false


# Toglie dal ruscello fino a `count` pesci a portata della nassa e ridisegna i pesciolini se la cella è sulla mappa.
# Restituisce quanti ne ha tolti.
static func _take_stream_fish(world: World, trap: PlacedTrap, count: int, day: int) -> int:
	var cell := world.get_cell_at(trap.macro_coords.x, trap.macro_coords.y) if world != null else null
	var state := world.get_cell_state_at(trap.macro_coords.x, trap.macro_coords.y) if world != null else null
	if cell == null or state == null:
		return 0
	var positions := StreamMicrocellService.get_positions(world, cell)
	var taken := 0
	for i in range(count):
		if not StreamFishService.take_fish_in_reach(state, positions, trap.macro_coords.x, trap.macro_coords.y, trap.lot, day):
			break
		taken += 1
	var live_cell := PathfindingService.get_live_cell(trap.macro_coords)
	if taken > 0 and live_cell != null and live_cell.renderer != null:
		live_cell.renderer.set_stream_fish_counts(StreamFishService.get_fish_counts(state, positions, trap.macro_coords.x, trap.macro_coords.y, day))
	return taken


# Fine del riposo dei posti delle trappole rotte (trap_rest_days passati): la rete rotta sparisce, il posto torna libero.
static func _end_rests(game_data: GameData, day: int) -> bool:
	var kept: Array[Dictionary] = []
	for broken in game_data.broken_traps:
		var rules := get_rules(String(broken.get("trap_name", "")))
		var rest_days := rules.trap_rest_days if rules != null else 0
		if day - int(broken.get("broken_day", 0)) < rest_days:
			kept.append(broken)
		else:
			log_line("%s #%d in (%d, %d) (%d, %d): fine del riposo, il posto torna libero" % [String(broken.get("trap_name", "")), int(broken.get("id", 0)),
				int(broken.get("macro_x", 0)), int(broken.get("macro_y", 0)), int(broken.get("lot_x", 0)), int(broken.get("lot_y", 0))])
	if kept.size() == game_data.broken_traps.size():
		return false
	game_data.broken_traps = kept
	return true


# Trappole rotte (posti a riposo) della macrocella, eventualmente di un solo tipo.
static func broken_in_macro_cell(game_data: GameData, macro_coords: Vector2i, trap_name: String = "") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if game_data == null:
		return result
	for broken in game_data.broken_traps:
		if Vector2i(int(broken.get("macro_x", -1)), int(broken.get("macro_y", -1))) != macro_coords:
			continue
		if trap_name != "" and String(broken.get("trap_name", "")) != trap_name:
			continue
		result.append(broken)
	return result


# Prede prese da un tiro `roll` (0..1): niente sopra trap_daily_catch_chance × indice; dentro, la fascia si divide tra
# 1, 2, 3… prede secondo i pesi. Pura, per poterla provare a mano.
static func roll_catch(rules: SecondaryResourceRules, index: float, roll: float) -> int:
	var chance := clampf(rules.trap_daily_catch_chance * index, 0.0, 1.0)
	if chance <= 0.0 or roll >= chance:
		return 0
	var weights := rules.trap_catch_count_weights
	var total := 0.0
	for weight in weights:
		total += maxf(weight, 0.0)
	if total <= 0.0:
		return 1
	var position := roll / chance * total
	var cumulative := 0.0
	for i in range(weights.size()):
		cumulative += maxf(weights[i], 0.0)
		if position < cumulative:
			return i + 1
	return weights.size()


# Toglie le prede rimaste più di trap_catch_spoil_days giorni. true se ne ha tolta qualcuna.
# Giorni che restano prima che marcisca la prima preda di `trap` (2026-11-15, richiesta utente: il giro parte dalla più
# vicina a marcire). Una preda viva conta anche i giorni che le restano da vivere. INF se non ci sono prede o non marciscono.
static func days_to_first_spoil(trap: PlacedTrap, day: int) -> float:
	var rules := get_rules(trap.trap_name)
	if rules == null or rules.trap_catch_spoil_days <= 0:
		return INF
	var best := INF
	for i in range(trap.catch_days.size()):
		var left := float(rules.trap_catch_spoil_days)
		if trap.is_catch_alive(i):
			left += float(maxi(live_survival_days(trap, i) - (day - trap.catch_days[i]), 0))
		else:
			left -= float(day - trap.get_catch_spoil_start(i))
		best = minf(best, left)
	return best


static func _spoil_old_catches(game_data: GameData, trap: PlacedTrap, rules: SecondaryResourceRules, day: int) -> bool:
	if rules.trap_catch_spoil_days <= 0 or trap.catch_days.is_empty():
		return false
	var lost := 0
	# Dalla fine, così gli indici delle prede rimaste non cambiano. Le prede vive non marciscono (2026-11-12): prima muoiono
	# (_kill_live_catches), poi contano dal giorno della morte.
	for i in range(trap.catch_days.size() - 1, -1, -1):
		if trap.is_catch_alive(i) or day - trap.get_catch_spoil_start(i) < rules.trap_catch_spoil_days:
			continue
		HuntTrapStatsService.add_trap_outcome(game_data, trap.trap_name, _catch_label(trap, rules, i), HuntTrapStatsService.TRAP_SPOILED)
		_remove_catch(trap, i)
		lost += 1
	if lost <= 0:
		return false
	log_line("%s #%d in %s %s: %d marcite o portate via (ora %d/%d)" % [trap.trap_name, trap.id, trap.macro_coords, trap.lot, lost, trap.get_caught(), rules.trap_capacity])
	return true


# Giorni che la preda viva `index` resta viva nella trappola (2026-11-18, richiesta utente): in trappola non mangia, quindi
# i giorni senza cibo della sua specie domestica d'arrivo (DomesticAnimalRules.max_days_without_food: coniglio 5, gallina 6,
# capra 7, bue 10...). Almeno 1.
static func live_survival_days(trap: PlacedTrap, index: int) -> int:
	return survival_days_for(trap.catch_species[index] if index < trap.catch_species.size() else "")


# Giorni senza cibo della specie domestica d'arrivo di `wild_species` (almeno 1): anche per l'animale legato con la cavezza
# (LedAnimalService), contati dalla cattura.
static func survival_days_for(wild_species: String) -> int:
	var domestic := DomesticAnimalCalculator.get_rules(KeptAnimalService.domestic_species_for_wild(wild_species))
	return maxi(domestic.max_days_without_food if domestic != null else 0, 1)


# Cattura viva (2026-11-12, cesto a caduta): un animale lasciato vivo nella trappola per live_survival_days giorni
# muore; da lì è una preda come quella di un laccio (marcisce, si macella allo svuotamento). true se ne è morto almeno uno.
static func _kill_live_catches(trap: PlacedTrap, rules: SecondaryResourceRules, day: int) -> bool:
	if not is_live_catch(rules):
		return false
	var died := false
	for i in range(trap.catch_days.size()):
		if trap.is_catch_alive(i) and day - trap.catch_days[i] >= live_survival_days(trap, i):
			trap.catch_death_days[i] = day
			died = true
			log_line("%s #%d in %s %s: %s morto nel cesto dopo %d giorni" % [trap.trap_name, trap.id, trap.macro_coords, trap.lot,
				trap.catch_species[i] if i < trap.catch_species.size() else "?", day - trap.catch_days[i]])
	return died


# Contatori di debug (2026-11-15, HuntTrapStatsService): ogni preda ancora dentro la trappola, come `kind`.
static func _count_outcome(game_data: GameData, trap: PlacedTrap, rules: SecondaryResourceRules, kind: String,
		indices: Array[int] = []) -> void:
	for i in range(trap.catch_days.size()):
		if not indices.is_empty() and not indices.has(i):
			continue
		HuntTrapStatsService.add_trap_outcome(game_data, trap.trap_name, _catch_label(trap, rules, i), kind)


# Nome della preda `index` per i contatori: la specie, o la risorsa per nasse e reti (senza specie).
static func _catch_label(trap: PlacedTrap, rules: SecondaryResourceRules, index: int) -> String:
	var species := trap.catch_species[index] if index < trap.catch_species.size() else ""
	return species if species != "" else rules.trap_catch_resource


# Toglie la preda `index` da tutti gli elenchi paralleli della trappola.
static func _remove_catch(trap: PlacedTrap, index: int) -> void:
	for list in [trap.catch_days, trap.catch_species, trap.catch_ages, trap.catch_sexes, trap.catch_death_days, trap.catch_pen_ids]:
		if index < list.size():
			list.remove_at(index)


# Trappole montate sulla microcella (per l'ispezione e il disegno).
static func traps_at(game_data: GameData, macro_coords: Vector2i, lot: Vector2i) -> Array[PlacedTrap]:
	var result: Array[PlacedTrap] = []
	if game_data == null:
		return result
	for trap in game_data.placed_traps:
		if trap.macro_coords == macro_coords and trap.lot == lot:
			result.append(trap)
	return result


# Distrugge le trappole montate sulla microcella `lot` di `macro_coords` (2026-11-30, richiesta utente: cantiere piazzato
# sopra una trappola, il suo taglio la toglie — SiteCutService.make_series). Come la rottura per usura (_consume_use):
# prede rimaste perse e contate come marcite; nessun riposo del posto (c'è un edificio, il piazzamento lo esclude già).
# Quante ne ha tolte.
static func destroy_traps_at(game_data: GameData, macro_coords: Vector2i, lot: Vector2i, reason: String) -> int:
	var removed := 0
	for trap in traps_in_macro_cell(game_data, macro_coords):
		if trap.lot != lot:
			continue
		var rules := get_rules(trap.trap_name)
		if rules != null:
			_count_outcome(game_data, trap, rules, HuntTrapStatsService.TRAP_SPOILED)
		game_data.placed_traps.erase(trap)
		removed += 1
		log_line("%s #%d in %s %s: %s, la trappola è distrutta" % [trap.trap_name, trap.id, trap.macro_coords, trap.lot, reason])
	if removed > 0:
		game_data.placed_traps_revision += 1
	return removed


# Microcelle con una trappola montata nella macrocella (insieme: lot -> true). Il taglio le salta (CutZoneService, 2026-11-07):
# la rete è tesa tra quelle piante.
static func trap_lots(game_data: GameData, macro_coords: Vector2i) -> Dictionary:
	var lots := {}
	for trap in traps_in_macro_cell(game_data, macro_coords):
		lots[trap.lot] = true
	return lots


static func traps_in_macro_cell(game_data: GameData, macro_coords: Vector2i) -> Array[PlacedTrap]:
	var result: Array[PlacedTrap] = []
	if game_data == null:
		return result
	for trap in game_data.placed_traps:
		if trap.macro_coords == macro_coords:
			result.append(trap)
	return result


# Area libera attorno a `lot` per una trappola con trap_clear_radius > 0 (2026-11-18, imbuto di caccia): dentro la
# macrocella, niente edifici (`building_lots`), ruscello, pietre né trappole (`trap_lots_here`, la microcella centrale
# esclusa: la controllano già i chiamanti). Piante e arbusti ammessi. true per le trappole senza area.
static func _area_is_clear(rules: SecondaryResourceRules, lot: Vector2i, building_lots: Dictionary, stream_positions: Dictionary,
		stone_lots: Dictionary, trap_lots_here: Dictionary) -> bool:
	var radius := rules.trap_clear_radius if rules != null else 0
	if radius <= 0:
		return true
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var cell := lot + Vector2i(dx, dy)
			if cell.x < 0 or cell.y < 0 or cell.x >= World.WIDTH or cell.y >= World.HEIGHT:
				return false
			if building_lots.has(cell) or stream_positions.has(cell) or stone_lots.has(cell):
				return false
			if cell != lot and trap_lots_here.has(cell):
				return false
	return true


# true se sulla microcella `lot` non si può costruire un edificio (2026-11-18, richiesta utente — BuildingVerificationService,
# criterio 15): c'è una trappola montata, o sta nell'area libera di un imbuto di caccia (trap_clear_radius). I posti a
# riposo delle trappole rotte non contano.
static func blocks_building_at(game_data: GameData, macro_coords: Vector2i, lot: Vector2i) -> bool:
	if game_data == null:
		return false
	for trap in traps_in_macro_cell(game_data, macro_coords):
		if trap.lot == lot:
			return true
		var rules := get_rules(trap.trap_name)
		if rules != null and rules.trap_clear_radius > 0 \
				and maxi(absi(trap.lot.x - lot.x), absi(trap.lot.y - lot.y)) <= rules.trap_clear_radius:
			return true
	return false


# true se `lot` sta nell'area libera di una trappola già montata della macrocella (trap_clear_radius > 0, l'imbuto di
# caccia): lì non si piazza nessun'altra trappola (2026-11-18).
static func _inside_clear_area(game_data: GameData, macro_coords: Vector2i, lot: Vector2i) -> bool:
	for trap in traps_in_macro_cell(game_data, macro_coords):
		var rules := get_rules(trap.trap_name)
		if rules == null or rules.trap_clear_radius <= 0 or trap.lot == lot:
			continue
		if maxi(absi(trap.lot.x - lot.x), absi(trap.lot.y - lot.y)) <= rules.trap_clear_radius:
			return true
	return false


static func _far_from(lot: Vector2i, taken: Array[Vector2i], spacing: int) -> bool:
	for other in taken:
		if maxi(absi(other.x - lot.x), absi(other.y - lot.y)) < spacing:
			return false
	return true


# Microcelle della macrocella coperte da un edificio, anche calpestabile (2026-11-12, richiesta utente — nasse sul guado:
# niente trappole su guado di pietre, sentieri, terra battuta e spiazzo delle feste; prima questi non contavano).
static func _building_lots(world: World, macro_coords: Vector2i) -> Dictionary:
	var lots: Dictionary = {}
	for building in world.buildings:
		if building == null or building.is_demolished or Vector2i(building.macro_x, building.macro_y) != macro_coords:
			continue
		for lot in BuildingFootprint.cells_of(building):
			lots[lot] = true
	return lots
