class_name RallyAction
extends Action

# Al raduno degli abitanti armati (2026-12-13, richiesta utente — RallyService, passo 1): unico step di "Raduno"
# (rally.tres). Cammina al proprio posto attorno alla bandierina e resta lì finché il raduno non viene sciolto
# (RallyService.dismiss) o non ne fa più parte. Come ApproachPreyAction il bersaglio non è fisso: a ogni tick
# (get_stamina_delta) il posto si ricalcola dalla bandierina, che il giocatore può spostare; se cambia, nuova richiesta
# di percorso (Action.request_path: il pathfinding parte da path_pending, non dal tipo di azione). Non è una WalkAction
# (persistenza, ripresa dalla coda e bordi la tratterebbero come una camminata fissa). Stamina della camminata con la
# stessa formula di WalkAction. Niente da salvare: il posto si ritrova dal villaggio (context della Task).

var _target: Variant = null
# Posto "grezzo" (senza controllo del percorso) dell'ultimo calcolo: il posto raggiungibile si ricalcola solo se cambia.
var _raw: Variant = null
var _last_position: Variant = null


func _init() -> void:
	target = null
	disallowed_age_bands = [HumanTypes.AgeBand.INFANT]


func activate(individual: Variant, context: Dictionary) -> void:
	super(individual, context)
	_target = null
	_raw = null
	_last_position = null
	_retarget(individual, context)


func get_stamina_delta(individual: Variant, context: Dictionary, delta: float) -> float:
	_retarget(individual, context)
	if _last_position == null:
		_last_position = individual.position
		return 0.0
	var distance: float = individual.position.distance_to(_last_position)
	_last_position = individual.position
	if distance <= 0.0001:
		return 0.0
	return WalkAction.compute_walk_stamina_delta(individual, distance, "raduno")


func on_complete(individual: Variant, context: Dictionary) -> void:
	super(individual, context)
	individual.move_speed_multiplier = 1.0


func is_complete(individual: Variant, context: Dictionary) -> bool:
	return RallyService.village_for(context, individual.id) == null


# Al proprio posto (per il conto degli arrivati nel riquadro).
func is_in_place(individual: Variant) -> bool:
	return _target != null and individual.position.distance_to(_target) <= RallyService.ARRIVED_DISTANCE


func _retarget(individual: Variant, context: Dictionary) -> void:
	var village := RallyService.village_for(context, individual.id)
	if village == null:
		return
	# Velocità (passo 2): corsa all'attacco o nella Ritirata, passo normale fermi alla bandierina.
	var speed := float(context.get(RallyService.CONTEXT_SPEED, 1.0))
	individual.move_speed_multiplier = speed if not is_in_place(individual) or context.has(RallyService.CONTEXT_GOAL_X) else 1.0
	var slot := int(context.get(RallyService.CONTEXT_SLOT, 0))
	var attacking := context.has(RallyService.CONTEXT_GOAL_X)
	var raw := Vector2(float(context[RallyService.CONTEXT_GOAL_X]), float(context.get(RallyService.CONTEXT_GOAL_Y, 0.0))) \
		if attacking else RallyService.slot_raw(village, slot)
	# All'attacco la meta (un razziatore) si muove: nuovo percorso solo se si è spostata di mezza microcella.
	if _raw != null and (_raw as Vector2).distance_to(raw) < (0.5 if attacking else 0.01):
		return
	_raw = raw
	var wanted: Vector2 = (raw if attacking else RallyService.slot_point(village, slot, individual)) \
		+ TaskBuilderService.macro_offset(individual, RallyService.macro_of(village))
	_target = wanted
	individual.target_position = wanted
	individual.is_moving = true
	request_path(individual, wanted)
