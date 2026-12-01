class_name ClearOrderJobProvider
extends RefCounted

# Fornitori "sgombero della microcella" della lista dei lavori (2026-11-15, richiesta utente — vedi ClearOrderService).
# Dal 2026-12-02 (sgombero "tutto") ogni fornitore fa i lavori di una parte, per ogni ordine che ha quella parte:
# - collect, tipo "clear_cut" (conta come il Taglio): serie "taglia tutto qui" da ClearOrderService.CHUNK piante, ascia;
#   più i tagli di una pianta sola (KIND_PLANT, a parte);
# - collect_rock, tipo "clear_quarry" (conta come la Cava): serie da CHUNK estrazioni o scavi, piccone;
# - collect_pebbles, tipo "clear_pebbles" (conta come la Raccolta): PEBBLE_TRIPS viaggi della raccolta dei sassi.
# Quantità, persone al lavoro e numero di lavori di ogni parte vengono da ClearOrderService.round_states (contati una volta
# per giro); chi lavora già su quella parte tiene uno dei lavori, il primo al primo. Un ordine finito
# (ClearOrderService.is_done) lo chiude il primo fornitore che lo vede. Assegnazione, X e Rimetti in coda restano alla scena.

const KIND := "clear_cut"
const ROCK_KIND := "clear_quarry"
const SORT_OFFSET: float = 4500000.0


static func job_key(macro_coords: Vector2i, lot: Vector2i, index: int, kind: String = KIND) -> String:
	return "%s:%d:%d:%d:%d:%d" % [kind, macro_coords.x, macro_coords.y, lot.x, lot.y, index]


static func collect(ctx: GameContext, provider: Dictionary, assigned: Dictionary) -> Array[Dictionary]:
	var jobs: Array[Dictionary] = []
	if ctx.game_data == null or ctx.game_data.clear_orders.is_empty():
		return jobs
	var tool_blocked := ToolFetchService.blocked_reason(ctx, ClearOrderService.TOOL_CATEGORIES, ClearOrderService.AGE_KIND)
	var emptied: Array[Dictionary] = []
	var order_index := 0
	for order in ctx.game_data.clear_orders.values():
		order_index += 1
		if String(order.get("kind", "")) == ClearOrderService.KIND_PLANT:
			_collect_plant_order(ctx, provider, order, order_index, tool_blocked, jobs, emptied)
	for order in emptied:
		var dead_plant := ClearOrderService.order_plant(order)
		ClearOrderService.unmark_plant(ctx.game_data, dead_plant["macro_coords"], dead_plant["object_type"], dead_plant["individual_key"])
	for state in _part_states(ctx, assigned, ClearOrderService.PART_PLANTS):
		var macro: Vector2i = state["macro"]
		var lot: Vector2i = state["lot"]
		var name := GameContext.tr_text("job_clear_plants").format({"plants": ClearOrderService.plants_text(state["amounts"])})
		_append_part_jobs(jobs, provider, state, ClearOrderService.PART_PLANTS, tool_blocked, {
			"kind": KIND, "name": name, "icon": {"command": "cut"}, "sort_offset": 0.0,
			"log_name": "sgombero (piante) della microcella %s in %s" % [str(lot), str(macro)],
		}, func(i: int) -> String: return job_key(macro, lot, i))
	return jobs


# Stati del giro (ClearOrderService.round_states) degli ordini che hanno la parte `part`. Gli ordini finiti si chiudono qui
# (ClearOrderService.is_done, la stessa regola per i tre fornitori: chi arriva primo lo toglie) e non danno lavori.
static func _part_states(ctx: GameContext, assigned: Dictionary, part: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var states := ClearOrderService.round_states(ctx, assigned)
	for key in states:
		var state: Dictionary = states[key]
		if bool(state["done"]):
			if ctx.game_data.clear_orders.has(key):
				ClearOrderService.unmark(ctx.game_data, state["macro"], state["lot"])
			continue
		if ClearOrderService.has_part(state["order"], part):
			result.append(state)
	return result


# I lavori della parte `part` di un ordine (ClearOrderService.part_jobs): chi lavora già tiene i primi, uno per lavoro.
# `fields`: kind, name, icon, log_name, sort_offset (+ campi in più, es. "source").
static func _append_part_jobs(jobs: Array[Dictionary], provider: Dictionary, state: Dictionary, part: String, tool_blocked: String,
		fields: Dictionary, key_of: Callable) -> void:
	var claimers: Array = state["claimers"].get(part, [])
	var macro: Vector2i = state["macro"]
	var lot: Vector2i = state["lot"]
	var order_index := int(state["index"])
	for i in range(int(state["jobs"].get(part, 0))):
		var job_claimers: Array[HumanIndividual] = []
		if i < claimers.size():
			job_claimers.append(claimers[i] as HumanIndividual)
		var job := {
			"key": key_of.call(i), "kind": fields["kind"], "name": fields["name"], "text": fields["name"],
			"log_name": "%s, lavoro %d" % [fields["log_name"], i + 1],
			"icon": fields["icon"], "macro": macro, "microcell": lot,
			"reach_target": {"macro_x": macro.x, "macro_y": macro.y, "micro_x": lot.x, "micro_y": lot.y},
			"entry_kind": "clear_order", "id": order_index,
			"sort": SORT_OFFSET + float(order_index) + float(fields["sort_offset"]) + float(i) * 0.01,
			"assigned": not job_claimers.is_empty(), "hidden": false,
			# Più lavori che cose libere (le altre le stanno già facendo): niente da prendere per ora.
			"blocked_reason": "" if not job_claimers.is_empty() else tool_blocked,
			"target": state["order"], "cell": lot, "provider": provider, "claimers": job_claimers,
		}
		for field in fields:
			if not job.has(field) and field != "sort_offset":
				job[field] = fields[field]
		jobs.append(job)


# Taglio di una pianta sola (2026-11-30, ClearOrderService.KIND_PLANT): un lavoro, "plant" nel lavoro. Pianta non più viva e
# nessuno che la stia tagliando: il segno si toglie. Chi ha già un taglio su di lei tiene il lavoro.
static func _collect_plant_order(ctx: GameContext, provider: Dictionary, order: Dictionary, order_index: int, tool_blocked: String,
		jobs: Array[Dictionary], emptied: Array[Dictionary]) -> void:
	var plant := ClearOrderService.order_plant(order)
	var macro: Vector2i = plant["macro_coords"]
	if not ctx.live_cells.has(macro):
		return
	var claimers := ClearOrderService.plant_claimers(ctx.individuals, plant)
	if not ClearOrderService.is_plant_alive(ctx.live_cells, plant):
		if claimers.is_empty():
			emptied.append(order)
		return
	var cell: LiveMacroCell = ctx.live_cells[macro]
	var key: Vector3i = plant["individual_key"]
	var lot := Vector2i(key.x, key.y)
	var name := GameContext.tr_text("job_cut_plant").format({"plant": IconRegistry.get_plant_display_name(
		plant["object_type"], PlantCutService.get_subtype_name(cell.macro_state, plant["object_type"], key))})
	var job_claimers: Array[HumanIndividual] = []
	if not claimers.is_empty():
		job_claimers.append(claimers[0])
	jobs.append({
		"key": "%s:%s" % [KIND, ClearOrderService.plant_order_key(macro, plant["object_type"], key)], "kind": KIND,
		"name": name, "text": name, "log_name": "taglio della pianta %s in %s" % [str(key), str(macro)],
		"icon": {"command": "cut"}, "macro": macro, "microcell": lot,
		"reach_target": {"macro_x": macro.x, "macro_y": macro.y, "micro_x": lot.x, "micro_y": lot.y},
		"entry_kind": "clear_order", "id": order_index, "sort": SORT_OFFSET + float(order_index),
		"assigned": not job_claimers.is_empty(), "hidden": false,
		"blocked_reason": "" if not job_claimers.is_empty() else tool_blocked,
		"target": order, "cell": lot, "plant": plant, "provider": provider, "claimers": job_claimers,
	})


# Motivo per cui `worker` non può prendere il lavoro (HumanIndividual.ASSIGN_OK se può): età e ascia (addosso o in un
# deposito raggiungibile), una pianta libera e raggiungibile sulla microcella (o la pianta dell'ordine, se è di una
# pianta sola), il compito di prova.
static func rejection(ctx: GameContext, worker: HumanIndividual, job: Dictionary) -> String:
	var tool_rejection := ToolFetchService.rejection(ctx, worker, ClearOrderService.TOOL_CATEGORIES, ClearOrderService.AGE_KIND)
	if tool_rejection != "":
		return tool_rejection
	var plant := ClearOrderService.pick_order_plant(ctx, worker, job["plant"]) if job.has("plant") \
		else ClearOrderService.pick_plant(ctx, worker, job["macro"], job["cell"])
	if plant.is_empty():
		return "nessuna pianta libera e raggiungibile"
	var probe := TaskBuilderService.build_cut_task(worker, plant, -1, {})
	if probe == null:
		return "nessuna pianta libera e raggiungibile"
	return worker.get_assign_rejection_reason(probe, ctx.age_band_of(worker))


static func collect_rock(ctx: GameContext, provider: Dictionary, assigned: Dictionary) -> Array[Dictionary]:
	var jobs: Array[Dictionary] = []
	if ctx.game_data == null or ctx.game_data.clear_orders.is_empty():
		return jobs
	var tool_blocked := ToolFetchService.blocked_reason(ctx, ClearOrderService.ROCK_TOOL_CATEGORIES, ClearOrderService.ROCK_AGE_KIND)
	for state in _part_states(ctx, assigned, ClearOrderService.PART_EXTRACTIONS):
		var macro: Vector2i = state["macro"]
		var lot: Vector2i = state["lot"]
		var source := String(state["amounts"]["source"])
		var clay := source == ExtractionSourceService.SOURCE_CLAY
		var name := GameContext.tr_text("job_clear_clay" if clay else "job_clear_rock").format(
			{"count": int(state["amounts"][ClearOrderService.PART_EXTRACTIONS])})
		_append_part_jobs(jobs, provider, state, ClearOrderService.PART_EXTRACTIONS, tool_blocked, {
			"kind": ROCK_KIND, "name": name, "icon": {"command": "quarry"}, "sort_offset": 0.0, "source": source,
			"log_name": "sgombero (%s) %s in %s" % ["argilla" if clay else "roccia", str(lot), str(macro)],
		}, func(i: int) -> String: return job_key(macro, lot, i, ROCK_KIND))
	return jobs


# Sassi degli sgomberi di microcella (2026-12-01, ClearOrderService.PEBBLES_KEY): tipo "clear_pebbles", registrato in
# JobBoardService (stato, skill, icona; nelle priorità conta come la Raccolta). Lo stato si legge dalla prima parte della
# chiave, quindi tipo e prefisso della chiave devono coincidere. Un lavoro = ClearOrderService.PEBBLE_TRIPS viaggi della
# raccolta di sempre sulla roccia.
const PEBBLES_KIND := "clear_pebbles"
const PEBBLES_KEY_PREFIX := PEBBLES_KIND


static func collect_pebbles(ctx: GameContext, provider: Dictionary, assigned: Dictionary) -> Array[Dictionary]:
	var jobs: Array[Dictionary] = []
	if ctx.game_data == null or ctx.game_data.clear_orders.is_empty():
		return jobs
	for state in _part_states(ctx, assigned, ClearOrderService.PART_PEBBLES):
		var macro: Vector2i = state["macro"]
		var lot: Vector2i = state["lot"]
		var name := GameContext.tr_text("job_clear_pebbles").format({"count": int(state["amounts"][ClearOrderService.PART_PEBBLES])})
		_append_part_jobs(jobs, provider, state, ClearOrderService.PART_PEBBLES, "", {
			"kind": PEBBLES_KIND, "name": name, "icon": {"command": "pickup"}, "sort_offset": 0.5,
			"log_name": "sgombero dei sassi %s in %s" % [str(lot), str(macro)],
		}, func(i: int) -> String: return job_key(macro, lot, i, PEBBLES_KEY_PREFIX))
	return jobs


# Come rejection, per i sassi: microcella raggiungibile, sassi ancora lì, il compito di prova.
static func rejection_pebbles(ctx: GameContext, worker: HumanIndividual, job: Dictionary) -> String:
	var macro: Vector2i = job["macro"]
	var lot: Vector2i = job["cell"]
	if ClearOrderService.count_pebbles(ctx.live_cells, macro, lot) <= 0:
		return "sassi finiti"
	if not HaulZoneService.is_cell_reachable(worker, macro, lot):
		return "sassi non raggiungibili"
	var probe := TaskBuilderService.build_haul_zone_task(ClearOrderService.make_pebble_zone(macro, lot), true, 0)
	if probe == null:
		return "sassi non raggiungibili"
	return worker.get_assign_rejection_reason(probe, ctx.age_band_of(worker))


# Come rejection, per la roccia: età e piccone, roccia ancora in piedi e raggiungibile, il compito di prova.
static func rejection_rock(ctx: GameContext, worker: HumanIndividual, job: Dictionary) -> String:
	var tool_rejection := ToolFetchService.rejection(ctx, worker, ClearOrderService.ROCK_TOOL_CATEGORIES, ClearOrderService.ROCK_AGE_KIND)
	if tool_rejection != "":
		return tool_rejection
	var macro: Vector2i = job["macro"]
	var lot: Vector2i = job["cell"]
	var source := String(job.get("source", ExtractionSourceService.SOURCE_ROCK))
	if ClearOrderService.count_extractions(ctx.live_cells, macro, lot, source) <= 0:
		return "roccia o argilla esaurita"
	if not HaulZoneService.is_cell_reachable(worker, macro, lot):
		return "roccia non raggiungibile"
	var probe := TaskBuilderService.build_quarry_task(worker, macro, lot, -1, {}, source)
	if probe == null:
		return "roccia non raggiungibile"
	return worker.get_assign_rejection_reason(probe, ctx.age_band_of(worker))


static func workers(_ctx: GameContext, job: Dictionary) -> Array[HumanIndividual]:
	var result: Array[HumanIndividual] = []
	for member in job.get("claimers", []):
		result.append(member as HumanIndividual)
	return result
