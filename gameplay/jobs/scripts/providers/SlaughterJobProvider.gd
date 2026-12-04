class_name SlaughterJobProvider
extends RefCounted

# Fornitore "Macella" della lista dei lavori (cane, passo 7, 2026-11-04): un lavoro per animale domestico con l'ordine del
# giocatore (DomesticAnimal.slaughter_requested, 🔪 o soglia del WM). Tipo "husbandry" dal 2026-12-04 (richiesta utente):
# riga Allevamento per priorità, permessi e "Più adatto" (prima "butcher", la riga delle carcasse di caccia). Chiave
# "husbandry:slaughter:<id>" (JobBoardService.get_kind). Solo celle vive. Assegnazione e Rimetti in coda restano alla scena.

const SORT_OFFSET: float = 4460000.0
const KIND := "husbandry"


static func job_key(animal_id: int) -> String:
	return "%s:slaughter:%d" % [KIND, animal_id]


static func collect(ctx: GameContext, provider: Dictionary, _assigned: Dictionary) -> Array[Dictionary]:
	var jobs: Array[Dictionary] = []
	if ctx.game_data == null:
		return jobs
	var tool_blocked := ToolFetchService.blocked_reason(ctx, CarcassJobProvider.TOOL_CATEGORIES, CarcassJobProvider.AGE_KIND)
	for animal in ctx.game_data.domestic_animals:
		if not animal.slaughter_requested:
			continue
		# In tettoia (2026-11-14, pezzo 3): il lavoro sta alla tettoia.
		var where := DomesticAnimalSlaughterService.spot(ctx.world, animal)
		if where.is_empty() or not ctx.live_cells.has(where["macro"]):
			continue
		var macro: Vector2i = where["macro"]
		var claimers := _workers_of(ctx, animal.id)
		var name := GameContext.tr_text("job_butcher").format({"species": KeptAnimalService.display_name(animal)})
		var microcell := Vector2i((where["position"] as Vector2).floor())
		jobs.append({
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
		})
	return jobs


# Motivo per cui `worker` non può prendere il lavoro (HumanIndividual.ASSIGN_OK se può): lama (addosso o in un deposito
# raggiungibile; non serve se c'è nell'Attrezzeria del suo edificio), animale ancora vivo, il compito di prova.
static func rejection(ctx: GameContext, worker: HumanIndividual, job: Dictionary) -> String:
	var animal: DomesticAnimal = job["target"]
	var tool_rejection := ToolFetchService.rejection(ctx, worker, worker_categories(ctx, animal), CarcassJobProvider.AGE_KIND)
	if tool_rejection != "":
		return tool_rejection
	if DomesticAnimalService.find_animal(ctx.game_data, animal.id) == null:
		return "animale non più vivo"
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


static func _workers_of(ctx: GameContext, animal_id: int) -> Array[HumanIndividual]:
	var result: Array[HumanIndividual] = []
	for member in ctx.individuals:
		for task in JobWorkScanService.open_tasks(member):
			if DomesticAnimalSlaughterService.task_slaughters(task, animal_id):
				result.append(member)
				break
	return result
