class_name SlaughterJobProvider
extends RefCounted

# Fornitore "Macella" della lista dei lavori (cane, passo 7, 2026-11-04): animali domestici con l'ordine del giocatore
# (DomesticAnimal.slaughter_requested, 🔪 o soglia del WM). Tipo "husbandry" dal 2026-12-04 (richiesta utente): riga
# Allevamento per priorità, permessi e "Più adatto" (prima "butcher", la riga delle carcasse di caccia). Solo celle vive.
# Assegnazione, X e Rimetti in coda restano alla scena.
# Riga per edificio (2026-12-13, richiesta utente — prima una riga per animale, 40 conigli = fino a 40 persone): gli
# animali segnati di una tettoia/conigliera/pollaio/recinto/stalla stanno in una riga sola, "husbandry:slaughter_shelter:
# <id edificio>", con più posti come i cantieri ("open_slots"): un macellatore ogni WORK_DAYS_PER_SLAUGHTERER giorni di
# lavoro (carne ÷ ButcherAction.MEAT_UNITS_PER_DAY degli animali ancora da uccidere), al massimo MAX_SLAUGHTERERS e mai più
# degli animali. Chi la prende ha il prossimo animale libero dell'edificio (stessa task di prima: uccisione e poi la
# macellazione della carcassa come seguito); contano come al lavoro anche quelli che stanno macellando una carcassa
# dell'edificio. Gli animali liberi (fuori da un edificio) restano una riga ciascuno, "husbandry:slaughter:<id>".

const SORT_OFFSET: float = 4460000.0
const KIND := "husbandry"
const MAX_SLAUGHTERERS: int = 4
const WORK_DAYS_PER_SLAUGHTERER: float = 2.0


static func job_key(animal_id: int) -> String:
	return "%s:slaughter:%d" % [KIND, animal_id]


static func shelter_job_key(building_id: int) -> String:
	return "%s:slaughter_shelter:%d" % [KIND, building_id]


# Le chiavi possibili della riga di `animal` (per dimenticarne l'attesa all'assegnazione o all'annullamento).
static func job_keys_for(animal: DomesticAnimal) -> Array[String]:
	var keys: Array[String] = [job_key(animal.id)]
	if animal.building_id >= 0:
		keys.append(shelter_job_key(animal.building_id))
	return keys


static func collect(ctx: GameContext, provider: Dictionary, _assigned: Dictionary) -> Array[Dictionary]:
	var jobs: Array[Dictionary] = []
	if ctx.game_data == null:
		return jobs
	var tool_blocked := ToolFetchService.blocked_reason(ctx, CarcassJobProvider.TOOL_CATEGORIES, CarcassJobProvider.AGE_KIND)
	var claimers_by_animal: Dictionary = {}
	var butchers_by_shelter: Dictionary = {}
	_scan_tasks(ctx, claimers_by_animal, butchers_by_shelter)
	var animals_by_shelter: Dictionary = {}
	for animal in ctx.game_data.domestic_animals:
		if not animal.slaughter_requested:
			continue
		if animal.building_id >= 0:
			if not animals_by_shelter.has(animal.building_id):
				animals_by_shelter[animal.building_id] = []
			(animals_by_shelter[animal.building_id] as Array).append(animal)
			continue
		var job := _animal_job(ctx, provider, animal, claimers_by_animal.get(animal.id, []), tool_blocked)
		if not job.is_empty():
			jobs.append(job)
	var today := ctx.game_data.get_absolute_day()
	for building_id in animals_by_shelter:
		var job := _shelter_job(ctx, provider, int(building_id), animals_by_shelter[building_id], claimers_by_animal,
			butchers_by_shelter.get(building_id, []), tool_blocked, today)
		if not job.is_empty():
			jobs.append(job)
	return jobs


# Riga di un animale libero (fuori da un edificio): come prima, un lavoro per animale.
static func _animal_job(ctx: GameContext, provider: Dictionary, animal: DomesticAnimal, claimers_raw: Array, tool_blocked: String) -> Dictionary:
	var where := DomesticAnimalSlaughterService.spot(ctx.world, animal)
	if where.is_empty() or not ctx.live_cells.has(where["macro"]):
		return {}
	var macro: Vector2i = where["macro"]
	var claimers: Array[HumanIndividual] = []
	claimers.assign(claimers_raw)
	var name := GameContext.tr_text("job_butcher").format({"species": KeptAnimalService.display_name(animal)})
	var microcell := Vector2i((where["position"] as Vector2).floor())
	return {
		"key": job_key(animal.id), "kind": KIND, "name": name, "text": name,
		"log_name": "macellazione di %s %d" % [animal.species, animal.id],
		"icon": {"command": "butcher"}, "macro": macro, "microcell": microcell,
		"reach_target": {
			"macro_x": macro.x, "macro_y": macro.y, "micro_x": microcell.x, "micro_y": microcell.y,
		},
		"entry_kind": "domestic_animal", "id": animal.id, "sort": float(animal.id) + SORT_OFFSET,
		"assigned": not claimers.is_empty(), "hidden": false,
		"blocked_reason": "" if not claimers.is_empty() or worker_categories(ctx, animal).is_empty() else tool_blocked,
		"target": animal, "provider": provider, "claimers": claimers,
	}


# Riga di un edificio con animali segnati: posti dal lavoro che resta, al lavoro chi uccide uno dei suoi animali e chi
# macella una sua carcassa.
static func _shelter_job(ctx: GameContext, provider: Dictionary, building_id: int, animals: Array, claimers_by_animal: Dictionary,
		butchers: Array, tool_blocked: String, today: int) -> Dictionary:
	var shelter := WarehouseManagerService.find_building(ctx.world, building_id)
	if shelter == null:
		return {}
	var macro := Vector2i(shelter.macro_x, shelter.macro_y)
	if not ctx.live_cells.has(macro):
		return {}
	var workers: Array[HumanIndividual] = []
	for member in butchers:
		if not workers.has(member):
			workers.append(member)
	var free_count := 0
	var work_days := 0.0
	for animal: DomesticAnimal in animals:
		work_days += DomesticAnimalSlaughterService.work_days(ctx.game_data, animal, today)
		var claimers: Array = claimers_by_animal.get(animal.id, [])
		if claimers.is_empty():
			free_count += 1
		for member in claimers:
			if not workers.has(member):
				workers.append(member)
	var limit := slaughterer_limit(work_days, animals.size())
	var open_slots := mini(maxi(limit - workers.size(), 0), free_count)
	var is_assigned := not workers.is_empty()
	var text := GameContext.tr_text("job_butcher_shelter").format({
		"building": shelter.get_display_name(), "count": animals.size(),
	})
	if is_assigned and limit > 1:
		text = "%s · %d/%d" % [text, workers.size(), limit]
	var microcell := Vector2i(shelter.micro_x, shelter.micro_y)
	var toolkit := DomesticAnimalSlaughterService.toolkit_building(ctx.world, building_id)
	var needs_tools := not DomesticAnimalSlaughterService.worker_categories(toolkit, CarcassJobProvider.TOOL_CATEGORIES).is_empty()
	return {
		"key": shelter_job_key(building_id), "kind": KIND, "name": text, "text": text,
		"log_name": "macellazione in %s %d (%d animali, %d al lavoro su %d posti)" % [
			shelter.building_type_name, building_id, animals.size(), workers.size(), limit],
		"icon": {"command": "butcher"}, "macro": macro, "microcell": microcell,
		"reach_target": {
			"macro_x": macro.x, "macro_y": macro.y, "micro_x": microcell.x, "micro_y": microcell.y,
		},
		"entry_kind": "building", "id": building_id, "sort": float(building_id) + SORT_OFFSET,
		"assigned": is_assigned, "open_slots": open_slots if is_assigned else 0, "hidden": false,
		# Tutti gli animali già presi e nessuno al lavoro non capita; senza posti la riga resta solo "In corso".
		"blocked_reason": "" if is_assigned or not needs_tools else tool_blocked,
		"target": shelter, "provider": provider, "claimers": workers,
	}


# Macellatori al massimo per `work_days` giorni di lavoro su `animal_count` animali (almeno 1).
static func slaughterer_limit(work_days: float, animal_count: int) -> int:
	var by_work := ceili(work_days / WORK_DAYS_PER_SLAUGHTERER)
	return maxi(mini(mini(by_work, MAX_SLAUGHTERERS), animal_count), 1)


# Gli animali della riga `job` ancora segnati: l'animale stesso per una riga di un animale libero, quelli dell'edificio
# per una riga di edificio.
static func job_animals(ctx: GameContext, job: Dictionary) -> Array[DomesticAnimal]:
	var result: Array[DomesticAnimal] = []
	var target: Variant = job.get("target")
	if target is DomesticAnimal:
		result.append(target)
	elif target is Building and ctx.game_data != null:
		for animal in ctx.game_data.domestic_animals:
			if animal.slaughter_requested and animal.building_id == (target as Building).id:
				result.append(animal)
	return result


# L'animale che prende chi prende la riga: per un edificio il primo segnato che nessuno sta uccidendo (id più basso);
# null se non ce n'è.
static func next_animal(ctx: GameContext, job: Dictionary) -> DomesticAnimal:
	var target: Variant = job.get("target")
	if target is DomesticAnimal:
		return target if DomesticAnimalService.find_animal(ctx.game_data, (target as DomesticAnimal).id) != null else null
	var claimers_by_animal: Dictionary = {}
	_scan_tasks(ctx, claimers_by_animal, {})
	var best: DomesticAnimal = null
	for animal in job_animals(ctx, job):
		if claimers_by_animal.has(animal.id):
			continue
		if best == null or animal.id < best.id:
			best = animal
	return best


# Motivo per cui `worker` non può prendere il lavoro (HumanIndividual.ASSIGN_OK se può): lama (addosso o in un deposito
# raggiungibile; non serve se c'è nell'Attrezzeria del suo edificio), animale ancora vivo, il compito di prova.
static func rejection(ctx: GameContext, worker: HumanIndividual, job: Dictionary) -> String:
	var animal := next_animal(ctx, job)
	if animal == null:
		return "animale non più vivo o già preso"
	var tool_rejection := ToolFetchService.rejection(ctx, worker, worker_categories(ctx, animal), CarcassJobProvider.AGE_KIND)
	if tool_rejection != "":
		return tool_rejection
	var probe := TaskBuilderService.build_slaughter_task(worker, animal)
	if probe == null:
		return "animale non raggiungibile"
	return worker.get_assign_rejection_reason(probe, ctx.age_band_of(worker))


# Attrezzi che deve avere o andare a prendere chi macella `animal`: la lama, se l'Attrezzeria del suo edificio non ce l'ha
# (2026-12-04).
static func worker_categories(ctx: GameContext, animal: DomesticAnimal) -> Array[TaskTypes.ToolCategory]:
	return DomesticAnimalSlaughterService.worker_categories(
		DomesticAnimalSlaughterService.animal_toolkit(ctx.world, animal), CarcassJobProvider.TOOL_CATEGORIES)


static func workers(_ctx: GameContext, job: Dictionary) -> Array[HumanIndividual]:
	var result: Array[HumanIndividual] = []
	for member in job.get("claimers", []):
		result.append(member as HumanIndividual)
	return result


# true se `task` macella un animale con l'ordine in lista: è la riga di questo lavoro, non un comando diretto.
static func is_listed_task(task: Task, game_data: GameData) -> bool:
	for step in task.steps:
		if step is SlaughterAction:
			var animal := DomesticAnimalService.find_animal(game_data, (step as SlaughterAction).animal_id)
			return animal != null and animal.slaughter_requested
	return false


# Un giro sulle task aperte: chi sta uccidendo quale animale; e chi sta macellando una carcassa di un animale ucciso in un
# edificio (per edificio), che conta come al lavoro sulla riga di quell'edificio.
static func _scan_tasks(ctx: GameContext, claimers_by_animal: Dictionary, butchers_by_shelter: Dictionary) -> void:
	for member in ctx.individuals:
		for task in JobWorkScanService.open_tasks(member):
			for step in task.steps:
				if step is SlaughterAction:
					var animal_id: int = (step as SlaughterAction).animal_id
					if not claimers_by_animal.has(animal_id):
						claimers_by_animal[animal_id] = []
					if not (claimers_by_animal[animal_id] as Array).has(member):
						(claimers_by_animal[animal_id] as Array).append(member)
				elif step is ButcherAction:
					var butcher := step as ButcherAction
					var carcass := GroundPileService.find_carcass(ctx.game_data, butcher.pile_macro_coords, butcher.pile_microcell, butcher.carcass_id)
					var shelter_id := int(carcass.get(DomesticAnimalSlaughterService.CARCASS_SHELTER_KEY, -1))
					if shelter_id < 0:
						continue
					if not butchers_by_shelter.has(shelter_id):
						butchers_by_shelter[shelter_id] = []
					if not (butchers_by_shelter[shelter_id] as Array).has(member):
						(butchers_by_shelter[shelter_id] as Array).append(member)
