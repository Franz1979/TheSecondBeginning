class_name GateJobProvider
extends RefCounted

# Fornitore "Apri/Chiudi il cancello" della lista dei lavori (2026-12-05, richiesta utente — riga Militare, tipo
# "military"): un lavoro per cancello con l'ordine del pannello (Building.gate_toggle_requested), un solo lavoratore. La
# task è GateService.build_task. Solo celle vive. Assegnazione, X e Rimetti in coda restano alla scena.

const KIND := "military"
const SORT_OFFSET: float = 4480000.0


static func job_key(building_id: int) -> String:
	return "%s:gate:%d" % [KIND, building_id]


static func collect(ctx: GameContext, provider: Dictionary, _assigned: Dictionary) -> Array[Dictionary]:
	var jobs: Array[Dictionary] = []
	if ctx.world == null:
		return jobs
	for building in ctx.world.buildings:
		if not GateService.is_order_open(building):
			continue
		var macro := Vector2i(building.macro_x, building.macro_y)
		if not ctx.live_cells.has(macro):
			continue
		var claimers := _workers_of(ctx, building.id)
		var closing := building.gate_open
		var name := GameContext.tr_text("job_gate_close" if closing else "job_gate_open")
		jobs.append({
			"key": job_key(building.id), "kind": KIND, "name": name, "text": name,
			"log_name": "%s del cancello %d" % ["chiusura" if closing else "apertura", building.id],
			"icon": {"building_command": BuildingCommandIcon.KIND_CLOSE_GATE if closing else BuildingCommandIcon.KIND_OPEN_GATE},
			"macro": macro, "microcell": Vector2i(building.micro_x, building.micro_y),
			"reach_target": building, "entry_kind": "building", "id": building.id, "sort": float(building.id) + SORT_OFFSET,
			"assigned": not claimers.is_empty(), "hidden": false, "blocked_reason": "",
			"target": building, "provider": provider, "claimers": claimers,
		})
	return jobs


static func rejection(ctx: GameContext, worker: HumanIndividual, job: Dictionary) -> String:
	var building: Building = job["target"]
	if not GateService.is_order_open(building):
		return "nessun ordine sul cancello"
	var probe := GateService.build_task(worker, building)
	if probe == null:
		return "cancello non raggiungibile"
	return worker.get_assign_rejection_reason(probe, ctx.age_band_of(worker))


static func workers(_ctx: GameContext, job: Dictionary) -> Array[HumanIndividual]:
	var result: Array[HumanIndividual] = []
	for member in job.get("claimers", []):
		result.append(member as HumanIndividual)
	return result


static func _workers_of(ctx: GameContext, building_id: int) -> Array[HumanIndividual]:
	var result: Array[HumanIndividual] = []
	for member in ctx.individuals:
		for task in JobWorkScanService.open_tasks(member):
			if GateService.is_gate_task(task, building_id):
				result.append(member)
				break
	return result
