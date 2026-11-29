class_name FirefightingService
extends RefCounted

# Spegnimento degli incendi negli edifici (2026-11-28, incendio passo 2b). Stateless, funzioni statiche.
#   - RICHIAMO: all'allarme (BuildingFireService._check_discovery) accorrono tutti gli adulti e gli anziani in piedi del
#     villaggio, ovunque siano: compito extinguish_fire (corsa al bordo dell'edificio, poi BeatFlamesAction), che
#     interrompe il lavoro come la sete e lo fa riprendere dopo (il lavoro sospendibile torna dalla coda).
#   - TERRA E RAMI: ogni persona arrivata toglie una parte della crescita della fase, così che EARTH_BREAK_EVEN_PEOPLE
#     persone tengano il fuoco fermo (4 principio, 15 pieno; devastante la terra non serve, si resta ad aspettare). Vale
#     uguale per ogni edificio, qualunque sia fire_burn_days (2026-11-28, richiesta utente: prima 15/5 livelli fissi al
#     giorno, una persona bastava a fermare un forno). Lo applica BuildingFireService._advance.
#   - USTIONI (passo 2c): chi batte le fiamme tira ogni BURN_ROLL_INTERVAL_DAYS (4 ore) con BURN_CHANCE_FIGHTER della fase
#     (niente al principio, 2% pieno, 8% devastante); chi è ancora dentro tira una volta quando il fuoco entra nella fase
#     piena (10%) e in quella devastante (25%). Condizione "burn" (a letto, SicknessService.on_bedridden).
#   - BAMBINI E RAGAZZI (passo 2c): all'allarme chi è entro CHILD_FLEE_RADIUS scappa lontano dal fuoco (fuga dei lupi,
#     DangerFleeService con il profilo "fire", nessun riparo: corre via) e aspetta finché il fuoco non è finito.
#   - ACQUA (passo 3): chi è arrivato sceglie il mezzo che rende di più (choose_means): terra e rami, oppure viaggi d'acqua
#     da 20 unità ([Run alla fonte, attingi, Run al fuoco, getta] inseriti prima di BeatFlamesAction, così finito il getto
#     si torna a scegliere). Fonti: giare di una tettoia o di un edificio (anche quello che brucia), per chiunque, che si
#     svuotano davvero; il ruscello solo con otre o ciotola. Un getto vale la crescita della fase durante un viaggio di
#     riferimento (WATER_REFERENCE_ROUND_TRIP microcelle di corsa) diviso WATER_BREAK_EVEN_PEOPLE: con l'acqua a 10
#     microcelle 1, 4 e 8 persone tengono fermo il fuoco; più lontana, viaggi più lunghi e meno resa. Le giare vuotate le
#     riempie il lavoro normale.
#   - FINE: fuoco spento o edificio crollato -> end_firefighting, tutti tornano al lavoro e i bambini riprendono.

const TASK_DEFINITION_PATH := "res://gameplay/scripts/tasks/definitions/extinguish_fire.tres"
const TASK_NAME := "task_extinguish_fire_name"
const CONTEXT_FIRE_BUILDING_ID := "fire_building_id"
const CONTEXT_FIRE_OVER := "fire_over"
const CONTEXT_FIRE_PHASE := "fire_phase"
const CONTEXT_TARGET := "extinguish_target"
const CONTEXT_MAX_DAYS := "extinguish_max_days"
# Tetto di sicurezza dell'attesa sul posto (il fuoco più lungo dura 4 giorni).
const MAX_FIGHT_DAYS: float = 6.0
# Persone che con terra e rami tengono fermo il fuoco, per fase; 0 = la terra non serve.
const EARTH_BREAK_EVEN_PEOPLE: Array[float] = [4.0, 15.0, 0.0]
# Raggio dell'allarme (2026-11-29, richiesta utente): accorre solo chi è entro tante microcelle dal bordo dell'edificio.
const FIGHTER_CALL_RADIUS: float = 15.0
const FIGHTER_AGE_BANDS: Array[int] = [HumanTypes.AgeBand.FERTILE_ADULT, HumanTypes.AgeBand.MATURE_ADULT, HumanTypes.AgeBand.OLD]
const BURN_CONDITION_ID := "burn"
const BURN_ROLL_INTERVAL_DAYS: float = 4.0 / 24.0
const BURN_CHANCE_FIGHTER: Array[float] = [0.0, 0.02, 0.08]
const BURN_CHANCE_INSIDE: Array[float] = [0.0, 0.10, 0.25]
const FLEE_PROFILE := "fire"
const CHILD_FLEE_RADIUS: float = 10.0
const CHILD_FLEE_AGE_BANDS: Array[int] = [HumanTypes.AgeBand.CHILD, HumanTypes.AgeBand.TEENAGER]
# Id dei pericoli del fuoco per la fuga: negativi, lontani dagli id dei gruppi di animali in visita.
const FLEE_DANGER_ID_BASE: int = -1000000
# Acqua (passo 3).
const WATER_PER_TRIP: int = 20
const WATER_BREAK_EVEN_PEOPLE: Array[float] = [1.0, 4.0, 8.0]
const WATER_REFERENCE_ROUND_TRIP: float = 20.0
# Viaggio più corto considerato (fonte attaccata al fuoco): niente resa infinita.
const WATER_MIN_ROUND_TRIP: float = 2.0
# Chi batte con la terra torna a valutare l'acqua ogni ora di gioco.
const MEANS_RECHECK_DAYS: float = 1.0 / 24.0
const CONTEXT_WATER_DRAWN := "fire_water_drawn"
const CONTEXT_WATER_THROWN := "fire_water_thrown"
const CONTEXT_WATER_CARRIED := "fire_water_carried"
const CONTEXT_WATER_SOURCE_ID := "fire_water_source_id"
const CONTEXT_MEANS := "fire_means"
const CONTEXT_NEXT_CHOICE := "fire_next_choice"
# Distanza dal bordo dell'edificio a cui ci si ferma a battere.
const STAND_OFF: float = 0.7


static func earth_works(phase: int) -> bool:
	return phase >= 0 and phase < EARTH_BREAK_EVEN_PEOPLE.size() and EARTH_BREAK_EVEN_PEOPLE[phase] > 0.0


# Livelli al giorno tolti da una persona con terra e rami su `building`, nella fase `phase`.
static func earth_levels_per_day(building: Building, phase: int) -> float:
	if not earth_works(phase):
		return 0.0
	return BuildingFireService.phase_growth_per_day(building, phase) / EARTH_BREAK_EVEN_PEOPLE[phase]


# Gli adulti e anziani in piedi entro FIGHTER_CALL_RADIUS corrono a spegnere `building`. Chi combatte già un altro fuoco resta lì, tranne chi
# aspetta senza poter fare nulla (fase devastante, niente acqua): corre sul nuovo, che si può ancora salvare (passo 4).
# Chi ha dato l'allarme (`shouter`) accorre anche da oltre il raggio (2026-11-29, richiesta utente). Numero di chi è partito.
static func call_firefighters(ctx: GameContext, building: Building, shouter: HumanIndividual = null) -> int:
	var definition := TaskDefinitionCache.get_definition(TASK_DEFINITION_PATH)
	var started := 0
	for member in ctx.individuals:
		if member == null or member.is_sick() or is_fighting(member, building.id):
			continue
		if is_fighting(member) and not is_waiting(member):
			continue
		var age_band := ctx.age_band_of(member)
		if not int(age_band) in FIGHTER_AGE_BANDS:
			continue
		if member != shouter and BuildingFireService.distance_to_building(member, building) > FIGHTER_CALL_RADIUS:
			continue
		var task := TaskFactory.build_task(definition, {
			CONTEXT_TARGET: _stand_point(member, building),
			CONTEXT_MAX_DAYS: MAX_FIGHT_DAYS,
			CONTEXT_FIRE_BUILDING_ID: building.id,
			CONTEXT_FIRE_PHASE: BuildingFireService.phase_of(building.fire_level),
		})
		var interrupted := member.current_task.task_name if member.current_task != null else "(niente)"
		if not member.assign_task(task, age_band, true):
			DebugLogging.print_fire("[FIRE] #%d %s non può accorrere (compito rifiutato)." % [member.id, member.name])
			continue
		started += 1
		DebugLogging.print_fire("[FIRE] #%d %s corre a spegnere %s #%d, interrompe '%s'." % [
			member.id, member.name, building.get_display_name(), building.id, interrupted])
	return started


# Giro al secondo su chi combatte `building`: scrive la fase (per la fatica), fa scegliere il mezzo a chi è al posto,
# attinge e getta l'acqua di chi è arrivato alla fonte o al fuoco. {"beaters": chi batte con la terra, "water_levels":
# livelli tolti dai getti di questo giro}.
static func update_fighters(ctx: GameContext, building: Building, now: float) -> Dictionary:
	var beaters := 0
	var water_levels := 0.0
	var phase := BuildingFireService.phase_of(building.fire_level)
	for member in ctx.individuals:
		if not is_fighting(member, building.id):
			continue
		var task := member.current_task
		task.context[CONTEXT_FIRE_PHASE] = phase
		var action := task.get_current_action()
		if action is FireWaterAction:
			if (action as FireWaterAction).is_throw:
				water_levels += _throw(member, building, phase)
			else:
				_draw(ctx, member, building)
		elif action is BeatFlamesAction:
			if now >= float(task.context.get(CONTEXT_NEXT_CHOICE, -INF)) and choose_means(ctx, member, building, phase, now):
				continue
			if earth_works(phase):
				beaters += 1
	return {"beaters": beaters, "water_levels": water_levels}


# Sceglie tra terra e acqua per chi è al posto. true = è partito per un viaggio d'acqua.
static func choose_means(ctx: GameContext, member: HumanIndividual, building: Building, phase: int, now: float) -> bool:
	var task := member.current_task
	var source := _best_water_source(ctx, member, building, phase)
	var earth_rate := earth_levels_per_day(building, phase)
	if source.is_empty() or float(source["rate"]) <= earth_rate:
		task.context[CONTEXT_NEXT_CHOICE] = now + MEANS_RECHECK_DAYS
		_note_means(member, building, "terra e rami" if earth_works(phase) else "aspetta (niente acqua)")
		return false
	task.context[CONTEXT_WATER_DRAWN] = false
	task.context[CONTEXT_WATER_THROWN] = false
	task.context[CONTEXT_WATER_CARRIED] = 0
	task.context[CONTEXT_WATER_SOURCE_ID] = int(source["building_id"])
	var back: Vector2 = task.context.get(CONTEXT_TARGET, member.position)
	var steps: Array[Action] = [RunAction.new(source["point"]), FireWaterAction.new(false), RunAction.new(back), FireWaterAction.new(true)]
	var descriptions: Array[String] = ["task_extinguish_fire_step_fetch", "task_extinguish_fire_step_draw",
		"task_extinguish_fire_step_back", "task_extinguish_fire_step_throw"]
	task.insert_steps_before_current(steps, descriptions)
	# Il compito è già in corso: la corsa appena inserita va attivata qui (altrimenti la persona resta ferma).
	task.get_current_action().activate(member, task.context)
	_note_means(member, building, "acqua da %s (a %.1f microcelle)" % [String(source["label"]), float(source["distance"])])
	return true


# Fonte d'acqua che rende di più per `member` al fuoco di `building`: giare con almeno un viaggio d'acqua, o il ruscello
# con otre o ciotola. {"point", "building_id" (-1 ruscello), "distance", "rate" (livelli al giorno), "label"}; {} nessuna.
static func _best_water_source(ctx: GameContext, member: HumanIndividual, building: Building, phase: int) -> Dictionary:
	var best := {}
	for candidate in ctx.world.buildings:
		if candidate.is_demolished or not candidate.is_complete or not WaterJarService.is_fill_target(candidate):
			continue
		var water := WaterJarService.shelter_water_available(candidate) if WaterJarService.is_shelter(candidate) 			else WaterJarService.shelter_water(candidate)
		if water < WATER_PER_TRIP:
			continue
		var point := WaterJarService.arrival_point(member, candidate)
		best = _better(best, member, building, phase, point, candidate.id, candidate.get_display_name())
	if ToolGateService.has_tool_for(member, TaskTypes.ToolCategory.CONTAINER) or ToolGateService.has_tool_for(member, TaskTypes.ToolCategory.WATERSKIN):
		var stream: Variant = ThirstService.pick_water_point(member)
		if stream != null:
			best = _better(best, member, building, phase, stream, -1, "ruscello")
	return best


static func _better(best: Dictionary, member: HumanIndividual, building: Building, phase: int, point: Vector2,
		building_id: int, label: String) -> Dictionary:
	var distance := member.position.distance_to(point)
	var round_trip := maxf(distance * 2.0, WATER_MIN_ROUND_TRIP)
	var rate := throw_levels(member, building, phase) / (round_trip / _run_speed(member))
	if not best.is_empty() and float(best["rate"]) >= rate:
		return best
	return {"point": point, "building_id": building_id, "distance": distance, "rate": rate, "label": label}


# Livelli tolti da un getto pieno di `member` sul fuoco di `building` nella fase `phase`.
static func throw_levels(member: HumanIndividual, building: Building, phase: int) -> float:
	if phase < 0 or phase >= WATER_BREAK_EVEN_PEOPLE.size():
		return 0.0
	var reference_days := WATER_REFERENCE_ROUND_TRIP / _run_speed(member)
	return BuildingFireService.phase_growth_per_day(building, phase) * reference_days / WATER_BREAK_EVEN_PEOPLE[phase]


static func _run_speed(member: HumanIndividual) -> float:
	return maxf(member.move_speed * RunAction.RUN_INTENSITY_MULTIPLIER, 0.001)


# Arrivato alla fonte: prende fino a WATER_PER_TRIP dalle giare (che calano) o dal ruscello.
static func _draw(ctx: GameContext, member: HumanIndividual, building: Building) -> void:
	var context := member.current_task.context
	if bool(context.get(CONTEXT_WATER_DRAWN, false)):
		return
	var source_id := int(context.get(CONTEXT_WATER_SOURCE_ID, -1))
	var taken := WATER_PER_TRIP
	if source_id != -1:
		var source := _find_building(ctx.world, source_id)
		taken = 0 if source == null or source.is_demolished else WaterJarService.take_water(source, WATER_PER_TRIP)
	context[CONTEXT_WATER_CARRIED] = taken
	context[CONTEXT_WATER_DRAWN] = true


# Arrivato al fuoco: getta l'acqua che porta. Livelli tolti.
static func _throw(member: HumanIndividual, building: Building, phase: int) -> float:
	var context := member.current_task.context
	if bool(context.get(CONTEXT_WATER_THROWN, false)):
		return 0.0
	context[CONTEXT_WATER_THROWN] = true
	var carried := int(context.get(CONTEXT_WATER_CARRIED, 0))
	context[CONTEXT_WATER_CARRIED] = 0
	if carried <= 0:
		return 0.0
	return throw_levels(member, building, phase) * float(carried) / float(WATER_PER_TRIP)


static func _note_means(member: HumanIndividual, building: Building, means: String) -> void:
	var context := member.current_task.context
	if String(context.get(CONTEXT_MEANS, "")) == means.get_slice(" (", 0):
		return
	context[CONTEXT_MEANS] = means.get_slice(" (", 0)
	DebugLogging.print_fire("[FIRE] #%d %s su %s #%d: %s." % [member.id, member.name, building.get_display_name(), building.id, means])


static func _find_building(world: World, building_id: int) -> Building:
	for candidate in world.buildings:
		if candidate.id == building_id:
			return candidate
	return null


# Fuoco spento o edificio crollato: chi lo combatteva smette e riprende il lavoro, i bambini tornano.
static func end_firefighting(ctx: GameContext, building_id: int) -> void:
	for member in ctx.individuals:
		if is_fighting(member, building_id):
			member.current_task.context[CONTEXT_FIRE_OVER] = true
	DangerFleeService.end_danger(ctx.individuals, flee_danger_id(building_id))


static func flee_danger_id(building_id: int) -> int:
	return FLEE_DANGER_ID_BASE - building_id


# Bambini e ragazzi entro CHILD_FLEE_RADIUS dal bordo scappano lontano dal fuoco. Numero di chi è partito.
static func send_children_away(ctx: GameContext, building: Building) -> int:
	var fled := 0
	var no_safe_points: Array[Vector2] = []
	for member in ctx.individuals:
		if member == null or not int(ctx.age_band_of(member)) in CHILD_FLEE_AGE_BANDS:
			continue
		if BuildingFireService.distance_to_building(member, building) > CHILD_FLEE_RADIUS:
			continue
		var center := BuildingFireService.rect_for(member, building).get_center()
		if DangerFleeService.start_flee(member, FLEE_PROFILE, flee_danger_id(building.id), center, no_safe_points, ctx.world, ctx.game_data):
			fled += 1
	return fled


# Ustioni di questo giro: `rolls` tiri per chi batte le fiamme, un tiro per chi è dentro se il fuoco è appena entrato in
# una fase più alta. Numero di ustionati.
static func roll_burns(ctx: GameContext, building: Building, old_phase: int, new_phase: int, rolls: int,
		effects: GameEffects) -> int:
	var injured := 0
	var entered := new_phase > old_phase and new_phase >= 0
	for member in ctx.individuals:
		if member == null or member.is_sick():
			continue
		var chance := 0.0
		var tries := 0
		var where := ""
		if rolls > 0 and is_fighting(member, building.id) and member.current_task.get_current_action() is BeatFlamesAction:
			chance = BURN_CHANCE_FIGHTER[clampi(new_phase, 0, BURN_CHANCE_FIGHTER.size() - 1)]
			tries = rolls
			where = "mentre spegne"
		elif entered and BuildingFireService.distance_to_building(member, building) <= 0.0:
			chance = BURN_CHANCE_INSIDE[clampi(new_phase, 0, BURN_CHANCE_INSIDE.size() - 1)]
			tries = 1
			where = "dentro l'edificio"
		if chance <= 0.0:
			continue
		var burned := false
		for i in range(tries):
			if randf() < chance:
				burned = true
				break
		if not burned or not HealthConditionService.add_condition(member, BURN_CONDITION_ID, ctx.game_data):
			continue
		injured += 1
		DebugLogging.print_fire("[FIRE] #%d %s si ustiona %s (%s #%d, fase %d), salute %d." % [
			member.id, member.name, where, building.get_display_name(), building.id, new_phase, int(member.current_health)])
		SicknessService.on_bedridden(ctx, member, effects)
	return injured


# `member` è al posto senza poter fare nulla: batte le fiamme dove la terra non serve (dopo aver cercato l'acqua).
static func is_waiting(member: HumanIndividual) -> bool:
	if not is_fighting(member) or not member.current_task.get_current_action() is BeatFlamesAction:
		return false
	return not earth_works(int(member.current_task.context.get(CONTEXT_FIRE_PHASE, 0)))


# `member` sta combattendo un incendio (`building_id` -1 = uno qualunque).
static func is_fighting(member: HumanIndividual, building_id: int = -1) -> bool:
	if member == null or member.current_task == null or member.current_task.is_finished():
		return false
	if member.current_task.task_name != TASK_NAME:
		return false
	return building_id == -1 or int(member.current_task.context.get(CONTEXT_FIRE_BUILDING_ID, -1)) == building_id


# Punto appena fuori dal bordo dell'edificio, dal lato di chi arriva (nel riferimento di `member`).
static func _stand_point(member: HumanIndividual, building: Building) -> Vector2:
	var rect := BuildingFireService.rect_for(member, building)
	var center := rect.get_center()
	var direction := member.position - center
	if direction.length() < 0.001:
		direction = Vector2.RIGHT.rotated(randf() * TAU)
	direction = direction.normalized().rotated(randf_range(-0.5, 0.5))
	# Dal centro verso chi arriva fino al bordo del rettangolo, poi un poco oltre.
	var half := rect.size / 2.0
	var to_edge := minf(half.x / maxf(absf(direction.x), 0.001), half.y / maxf(absf(direction.y), 0.001))
	return center + direction * (to_edge + STAND_OFF)
