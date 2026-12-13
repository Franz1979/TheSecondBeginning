class_name GateService
extends RefCounted

# Cancelli aperti e chiusi da una persona (2026-12-05, richiesta utente — prima il pulsante del pannello li cambiava
# all'istante, "una magia"): il pulsante mette o toglie l'ordine (Building.gate_toggle_requested), il lavoro "Militare"
# della lista (GateJobProvider, tipo "military") manda qualcuno al cancello, che lavora poco (GateAction) e lo cambia.
# Usa e fa crescere la skill Militare (skill_action_effects "military", task_completion_effects "task_gate_name").
# Stateless.

const SKILL_EFFECT_KEY := "military"
const TASK_DEFINITION_PATH := "res://gameplay/scripts/tasks/definitions/gate.tres"
# task_name di gate.tres, per trovare chi ci sta andando (JobWorkScanService.workers_on_building).
const TASK_NAMES: Array[String] = ["task_gate_name"]

# Cambio di stato di un cancello (lo imposta GameScene: ridisegno della cella, griglia dei percorsi, pannello). Riceve
# l'edificio.
static var gate_changed_emitter: Callable = Callable()


# Cancello completo, non demolito.
static func is_gate(building: Building) -> bool:
	return building != null and building.rules != null and building.rules.is_gate and building.is_complete \
		and not building.is_demolished


# Cancello sfondato (2026-12-06, richiesta utente): Danneggiato, è una breccia (Building.is_rough_passage). Non si apre né
# si chiude finché non lo si ripara sopra la soglia.
static func is_broken(building: Building) -> bool:
	return is_gate(building) and building.is_damaged()


# Cancello che si può aprire o chiudere: completo e non sfondato.
static func is_usable(building: Building) -> bool:
	return is_gate(building) and not building.is_damaged()


# Cancello con l'ordine di aprirlo o chiuderlo ancora da eseguire.
static func is_order_open(building: Building) -> bool:
	return is_usable(building) and building.gate_toggle_requested


# Pulsante del pannello: mette l'ordine se non c'è, lo toglie se c'è. true se adesso l'ordine c'è.
static func toggle_order(building: Building) -> bool:
	if not is_usable(building):
		return false
	building.gate_toggle_requested = not building.gate_toggle_requested
	if DebugLogging.ENABLED and DebugLogging.SHOW_JOB_BOARD_LOGS:
		print("[GATE] Cancello #%d: ordine di %s %s." % [building.id, "chiuderlo" if building.gate_open else "aprirlo",
			"dato" if building.gate_toggle_requested else "tolto"])
	return building.gate_toggle_requested


# Lavoro finito: il cancello cambia stato e l'ordine si chiude.
static func apply_toggle(building: Building) -> void:
	if not is_order_open(building):
		return
	building.gate_open = not building.gate_open
	building.gate_toggle_requested = false
	if DebugLogging.ENABLED:
		print("[GATE] Cancello #%d %s." % [building.id, "aperto" if building.gate_open else "chiuso"])
	if gate_changed_emitter.is_valid():
		gate_changed_emitter.call(building)


# Task [Walk → Gate] di `worker` verso `building`: il cammino si ferma accanto al cancello chiuso, dal lato da cui arriva
# (barriere di PathfindingService.find_path), o ci sale sopra se è aperto.
static func build_task(worker: HumanIndividual, building: Building) -> Task:
	if not is_usable(building):
		return null
	var definition := TaskDefinitionCache.get_definition(TASK_DEFINITION_PATH)
	if definition == null:
		return null
	var task := TaskFactory.build_task(definition, {
		"target_position": TaskBuilderService.building_arrival_point(worker, building),
		"target_building": building,
	})
	if task != null:
		task.debug_target_key = GateJobProvider.job_key(building.id)
	return task


# true se `task` apre o chiude il cancello `building_id` (-1 = un cancello qualsiasi).
static func is_gate_task(task: Task, building_id: int = -1) -> bool:
	if task == null:
		return false
	for step in task.steps:
		if step is GateAction:
			var gate := (step as GateAction).target_building
			return building_id < 0 or (gate != null and gate.id == building_id)
	return false


# Chiudi / Apri tutti i cancelli (2026-12-05, richiesta utente — scheda 🛡️, passo B): ogni cancello che non è già come
# voluto riceve l'ordine (lo stesso lavoro del pulsante del cancello); un cancello già come voluto ma con l'ordine opposto
# in attesa lo perde. Ritorna {"ordered": Array[Building] (ordini nuovi), "cancelled": Array[Building] (ordini tolti:
# chi ci stava andando lo ferma il chiamante)}.
static func order_all(world: World, want_open: bool) -> Dictionary:
	var ordered: Array[Building] = []
	var cancelled: Array[Building] = []
	if world != null:
		for building in world.buildings:
			if not is_usable(building):
				continue
			if building.gate_open == want_open:
				if building.gate_toggle_requested:
					building.gate_toggle_requested = false
					cancelled.append(building)
			elif not building.gate_toggle_requested:
				building.gate_toggle_requested = true
				ordered.append(building)
	if DebugLogging.ENABLED:
		print("[GATE] %s tutti i cancelli: %d ordini nuovi, %d ordini opposti tolti." % [
			"Apri" if want_open else "Chiudi", ordered.size(), cancelled.size()])
	return {"ordered": ordered, "cancelled": cancelled}


# Conteggi per la scheda 🛡️: {"open", "closed", "pending", "broken"} sui cancelli completi; gli sfondati solo in "broken".
static func counts(world: World) -> Dictionary:
	var result := {"open": 0, "closed": 0, "pending": 0, "broken": 0}
	if world == null:
		return result
	for building in world.buildings:
		if not is_gate(building):
			continue
		if building.is_damaged():
			result["broken"] += 1
			continue
		result["open" if building.gate_open else "closed"] += 1
		if building.gate_toggle_requested:
			result["pending"] += 1
	return result
