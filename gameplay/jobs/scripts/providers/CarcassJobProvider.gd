class_name CarcassJobProvider
extends RefCounted

# Fornitore "macellazione" della lista dei lavori (2026-11-01, richiesta utente — cacciatore col solo arco, carcassa
# rimasta a terra): un lavoro per carcassa ("butcher:<id>") per chiunque abbia una lama (addosso o da prendere in deposito),
# come il taglio per i cantieri con l'ascia. La task è quella di sempre (TaskBuilderService.build_butcher_task): macella e
# porta via. Assegnato = qualcuno ha una macellazione di quella carcassa. Solo celle vive. Assegnazione e Rimetti in coda
# restano alla scena.

const SORT_OFFSET: float = 4450000.0
const TOOL_CATEGORIES: Array = [TaskTypes.ToolCategory.BUTCHERING]
# Non è l'età della caccia: niente neonati né bambini (ToolFetchService.age_ok); il resto lo dice il compito di prova.
const AGE_KIND := DrawerOrderService.TYPE_CUT


static func job_key(carcass_id: int) -> String:
	return "butcher:%d" % carcass_id


# Carcassa di un animale ucciso in un edificio d'allevamento (2026-12-13, richiesta utente): tipo "husbandry" come la sua
# uccisione (priorità, permessi e "Più adatto" di Allevamento; la skill lo era già, ButcherAction), chiave propria
# "husbandry:carcass:<id>". La voce "butcher" resta solo per le prede ("Macellazione delle prede").
static func kept_job_key(carcass_id: int) -> String:
	return "%s:carcass:%d" % [SlaughterJobProvider.KIND, carcass_id]


static func is_kept_carcass(carcass: Dictionary) -> bool:
	return int(carcass.get(DomesticAnimalSlaughterService.CARCASS_SHELTER_KEY, -1)) >= 0 \
		or bool(carcass.get(DomesticAnimalSlaughterService.CARCASS_KEPT_KEY, false))


static func collect(ctx: GameContext, provider: Dictionary, _assigned: Dictionary) -> Array[Dictionary]:
	var jobs: Array[Dictionary] = []
	if ctx.game_data == null:
		return jobs
	var tool_blocked := ToolFetchService.blocked_reason(ctx, TOOL_CATEGORIES, AGE_KIND)
	var claimers_by_carcass: Dictionary = {}
	var kept_by_hunter: Dictionary = {}
	_scan_tasks(ctx, claimers_by_carcass, kept_by_hunter)
	# Edifici con animali ancora segnati (2026-12-13): la loro riga di SlaughterJobProvider conta già chi macella le loro
	# carcasse, quindi una carcassa loro con qualcuno al lavoro non ha una riga propria (la persona comparirebbe due volte).
	var shelters_with_row: Dictionary = {}
	for animal in ctx.game_data.domestic_animals:
		if animal.slaughter_requested and animal.building_id >= 0:
			shelters_with_row[animal.building_id] = true
	for pile in ctx.game_data.ground_piles:
		if pile.carcasses.is_empty() or not ctx.live_cells.has(pile.macro_coords):
			continue
		for carcass in pile.carcasses:
			var carcass_id := int(carcass.get("id", -1))
			if kept_by_hunter.has(carcass_id) or not bool(carcass.get("butcherable", true)):
				continue
			var claimers: Array[HumanIndividual] = []
			claimers.assign(claimers_by_carcass.get(carcass_id, []))
			if not claimers.is_empty() and shelters_with_row.has(int(carcass.get(DomesticAnimalSlaughterService.CARCASS_SHELTER_KEY, -1))):
				continue
			var name := GameContext.tr_text("job_butcher").format({"species": carcass_species_name(String(carcass.get("species", "")))})
			var kept := is_kept_carcass(carcass)
			jobs.append({
				"key": kept_job_key(carcass_id) if kept else job_key(carcass_id), "kind": SlaughterJobProvider.KIND if kept else "butcher", "name": name, "text": name,
				"log_name": "macellazione della carcassa #%d" % carcass_id,
				"icon": {"command": "butcher"}, "macro": pile.macro_coords, "microcell": pile.microcell,
				"reach_target": {
					"macro_x": pile.macro_coords.x, "macro_y": pile.macro_coords.y, "micro_x": pile.microcell.x, "micro_y": pile.microcell.y,
				},
				"entry_kind": "ground_pile", "id": pile.id, "sort": float(carcass_id) + SORT_OFFSET,
				"assigned": not claimers.is_empty(), "hidden": false,
				"blocked_reason": "" if not claimers.is_empty() or _covered_by_toolkit(ctx, carcass) else tool_blocked,
				"target": pile, "carcass_id": carcass_id, "provider": provider, "claimers": claimers,
			})
	return jobs


# Nome della specie di una carcassa (2026-12-13): una specie domestica ("domestic_rabbit", "cattle"…) col nome del pannello
# dell'animale (prima usciva la chiave animal_species_<specie>, che esiste solo per le selvatiche).
static func carcass_species_name(species: String) -> String:
	if DomesticAnimalCalculator.get_rules(species) != null:
		return KeptAnimalService.species_display_name(species, false)
	return GameContext.tr_text("animal_species_%s" % species)


# Un giro sulle task aperte: chi ha già una macellazione, per carcassa; e le carcasse che il cacciatore macellerà appena
# recuperata l'arma (ha la lama in cintura, WorkFollowUpService.butcher_after_hunt): niente riga, nessuno gliele toglie.
# Il cacciatore senza lama non le trattiene: la riga c'è subito.
static func _scan_tasks(ctx: GameContext, claimers_by_carcass: Dictionary, kept_by_hunter: Dictionary) -> void:
	for member in ctx.individuals:
		var has_blade := ToolGateService.find_belt_slot_for(member, TaskTypes.ToolCategory.BUTCHERING) != -1
		for task in JobWorkScanService.open_tasks(member):
			for step in task.steps:
				if step is ButcherAction:
					var carcass_id: int = (step as ButcherAction).carcass_id
					if not claimers_by_carcass.has(carcass_id):
						claimers_by_carcass[carcass_id] = []
					if not (claimers_by_carcass[carcass_id] as Array).has(member):
						(claimers_by_carcass[carcass_id] as Array).append(member)
			if has_blade and task.context.has(HuntService.CONTEXT_KILL_CARCASS):
				kept_by_hunter[int((task.context[HuntService.CONTEXT_KILL_CARCASS] as Dictionary).get("id", -1))] = true
	for carcass_id in claimers_by_carcass:
		kept_by_hunter.erase(carcass_id)


# Motivo per cui `worker` non può prendere il lavoro (HumanIndividual.ASSIGN_OK se può): lama (addosso o in un deposito
# raggiungibile), carcassa ancora a terra, il compito di prova.
static func rejection(ctx: GameContext, worker: HumanIndividual, job: Dictionary) -> String:
	var pile: GroundPile = job["target"]
	var carcass_id := int(job["carcass_id"])
	var tool_rejection := ToolFetchService.rejection(ctx, worker, worker_categories(ctx, pile, carcass_id), AGE_KIND)
	if tool_rejection != "":
		return tool_rejection
	if GroundPileService.find_carcass(ctx.game_data, pile.macro_coords, pile.microcell, carcass_id).is_empty():
		return "carcassa non più a terra"
	var cell: LiveMacroCell = ctx.live_cells.get(pile.macro_coords)
	if cell == null or cell.macro_state == null:
		return "cella della carcassa non disponibile"
	var probe := TaskBuilderService.build_butcher_task(worker, pile, carcass_id, cell.macro_state)
	if probe == null:
		return "carcassa non raggiungibile"
	return worker.get_assign_rejection_reason(probe, ctx.age_band_of(worker))


# Attrezzi che deve avere o andare a prendere chi macella la carcassa: la lama, se la carcassa non è di un animale ucciso in
# un edificio con la lama nell'Attrezzeria (2026-12-04, DomesticAnimalSlaughterService.carcass_toolkit).
static func worker_categories(ctx: GameContext, pile: GroundPile, carcass_id: int) -> Array[TaskTypes.ToolCategory]:
	var carcass := GroundPileService.find_carcass(ctx.game_data, pile.macro_coords, pile.microcell, carcass_id)
	return DomesticAnimalSlaughterService.worker_categories(
		DomesticAnimalSlaughterService.carcass_toolkit(ctx.world, carcass), TOOL_CATEGORIES)


static func _covered_by_toolkit(ctx: GameContext, carcass: Dictionary) -> bool:
	if not carcass.has(DomesticAnimalSlaughterService.CARCASS_SHELTER_KEY):
		return false
	return DomesticAnimalSlaughterService.worker_categories(
		DomesticAnimalSlaughterService.carcass_toolkit(ctx.world, carcass), TOOL_CATEGORIES).is_empty()


static func workers(_ctx: GameContext, job: Dictionary) -> Array[HumanIndividual]:
	var result: Array[HumanIndividual] = []
	for member in job.get("claimers", []):
		result.append(member as HumanIndividual)
	return result


# true se `task` deve ancora macellare una carcassa a terra: è la riga di questo lavoro, non un comando diretto.
static func is_butchering_task(task: Task) -> bool:
	for step in task.steps:
		if step is ButcherAction and (step as ButcherAction).is_target_valid():
			return true
	return false
