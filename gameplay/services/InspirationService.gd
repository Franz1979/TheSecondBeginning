class_name InspirationService
extends RefCounted

# Ispirazione (2026-11-14, richiesta utente — più idee man mano che il villaggio evolve): un evento fa nascere un'idea in
# un individuo, che appena libero parte con un daydream (Walk → Think → deposito al Cerchio dei pensieri), come lo svago.
# Parte comune a tutte le fonti: chi può riceverla, il tiro, il flag HumanIndividual.inspired e la partenza del daydream.
# Ogni fonte decide solo la propria probabilità e chi la riceve:
#   - chiacchierata: TalkService.roll_talk_idea (a fine Talk conclusa);
#   - lezione al Ceppo: TeachingRiteService.apply_lesson (all'insegnante).
# Servizio senza stato.


static func log_event(individual: HumanIndividual, text: String) -> void:
	if DebugLogging.ENABLED and DebugLogging.SHOW_INSPIRATION_LOGS and individual != null:
		print("[ISPIRAZIONE] #%d %s: %s" % [individual.id, individual.name, text])


# Un'idea ha senso solo con un Cerchio dei pensieri finito dove depositarla (stesso controllo dello svago).
static func is_possible() -> bool:
	return ThoughtTargetSelectionService.has_thought_accepting_building(GameSettings.active_world)


# Può ricevere un'idea: fascia d'età ammessa dal daydream, nessun pensiero già in attesa di deposito né idea già ricevuta.
static func can_receive(individual: HumanIndividual) -> bool:
	if individual == null or individual.pending_thought or individual.inspired:
		return false
	var definition := TaskDefinitionCache.get_definition(IdleTaskAssignmentService.DAYDREAM_TASK_DEFINITION_PATH)
	if definition == null:
		return false
	if definition.allowed_age_bands.is_empty():
		return true
	var game_data := GameSettings.active_game_data
	if game_data == null:
		return false
	var age_band := HumanCalculator.get_age_band(
		game_data.era_effective_age_band_durations_male, game_data.era_effective_age_band_durations_female,
		individual.sex, individual.get_age(game_data.get_absolute_day())
	)
	return definition.allowed_age_bands.has(age_band)


# Tiro con probabilità `chance` (0-1): se riesce, `individual` riceve l'idea. `source` per il log (es. "dalla lezione").
# Il chiamante ha già verificato is_possible e can_receive. Ritorna true se l'idea è nata.
static func try_inspire(individual: HumanIndividual, chance: float, source: String) -> bool:
	var roll := randf()
	if roll >= chance:
		log_event(individual, "nessuna idea %s (tiro %.2f, serviva sotto %.2f)." % [source, roll, chance])
		return false
	individual.inspired = true
	log_event(individual, "è nata un'idea %s (probabilità %.2f): appena libero va a pensarci." % [source, chance])
	return true


# --- Pensiero pronto depositato subito (2026-12-13, richiesta utente) ---
# Un pensiero già fatto e non ancora depositato (HumanIndividual.pending_thought: Think finito e deposito interrotto da un
# bisogno, o nato davanti alle pitture) prima aspettava che lo svago estraesse di nuovo il sogno a occhi aperti, che poi
# si consumava per portarlo. Ora, appena libero e dopo i bisogni, la persona va subito al Cerchio dei pensieri: lo stesso
# sogno a occhi aperti "da pensiero pronto" di sempre (niente giro, Think a durata 0, deposito). Solo se un edificio dei
# pensieri raggiungibile c'è davvero: senza, la Task finirebbe subito e ripartirebbe a ogni momento libero.
static func try_deposit_pending_thought(individual: HumanIndividual, age_band: HumanTypes.AgeBand, world: World) -> bool:
	if individual == null or not individual.pending_thought or world == null:
		return false
	var target := ThoughtTargetSelectionService.find_best(
		world, individual.position, individual.home_macro_coords, [], PathfindingService.reachability_for(individual)
	)
	if target == null:
		return false
	if not IdleTaskAssignmentService.assign_daydream(individual, age_band, world):
		return false
	log_event(individual, "va subito a depositare il pensiero pronto.")
	return true


# --- Pitture rupestri (2026-12-13, richiesta utente — Roccia dipinta) ---
# Chi passeggia o esplora e finisce un tratto di cammino entro PAINTED_ROCK_DISTANCE microcelle da una roccia dipinta viva
# (RockOutcropService.is_alive) tira una volta sola per attività: se riesce, il pensiero nasce lì (pending_thought, come
# dopo un Think) senza sognare a occhi aperti, e la persona finisce la sua attività; poi lo deposita alla prima occasione
# libera (try_deposit_pending_thought). Probabilità: base + per roccia dell'affioramento + Cognizione, con un tetto.
const PAINTED_ROCK_TASK_NAMES: Array[String] = ["task_wander_name", "task_explore_name"]
const PAINTED_ROCK_DISTANCE: float = 8.0
const PAINTED_ROCK_BASE_CHANCE: float = 0.25
const PAINTED_ROCK_CHANCE_PER_ROCK: float = 0.01
const PAINTED_ROCK_COGNITION_CHANCE: float = 0.25
const PAINTED_ROCK_MAX_CHANCE: float = 0.6
const PAINTED_ROCK_ROLLED_KEY := "painted_rock_inspiration_rolled"


# Fine di uno step della Task (HumanIndividualActionService._finish_current_step).
static func on_step_finished(individual: HumanIndividual, task: Task, action: Action, world: World) -> void:
	if not action is WalkAction or task == null or not PAINTED_ROCK_TASK_NAMES.has(task.task_name):
		return
	if task.context.has(PAINTED_ROCK_ROLLED_KEY) or world == null:
		return
	var rock := _nearest_alive_painted_rock(individual, world)
	if rock == null:
		return
	task.context[PAINTED_ROCK_ROLLED_KEY] = true
	if not is_possible() or not can_receive(individual):
		return
	var chance := minf(
		PAINTED_ROCK_BASE_CHANCE + PAINTED_ROCK_CHANCE_PER_ROCK * float(rock.rock_cells.size())
			+ PAINTED_ROCK_COGNITION_CHANCE * individual.skill_cognition / HumanIndividual.SKILL_MAX,
		PAINTED_ROCK_MAX_CHANCE
	)
	var roll := randf()
	if roll >= chance:
		log_event(individual, "nessun pensiero davanti alle pitture #%d (tiro %.2f, serviva sotto %.2f)." % [rock.id, roll, chance])
		return
	individual.pending_thought = true
	log_event(individual, "pensiero nato davanti alle pitture #%d (probabilità %.2f): lo depositerà appena libero." % [rock.id, chance])


# La roccia dipinta viva più vicina entro PAINTED_ROCK_DISTANCE (distanza da ogni roccia dell'affioramento, in microcelle
# assolute), null se nessuna.
static func _nearest_alive_painted_rock(individual: HumanIndividual, world: World) -> Building:
	var here := Vector2(individual.home_macro_coords) * float(World.WIDTH) + individual.position
	var best: Building = null
	var best_distance := PAINTED_ROCK_DISTANCE
	for building in world.buildings:
		if building.rock_cells.is_empty() or not RockOutcropService.is_alive(building):
			continue
		var origin := Vector2(building.macro_x, building.macro_y) * float(World.WIDTH) + Vector2(0.5, 0.5)
		for rock in building.rock_cells:
			var distance := here.distance_to(origin + Vector2(rock))
			if distance <= best_distance:
				best_distance = distance
				best = building
	return best


# Daydream dell'individuo ispirato (resolve_idle_individual, dopo i bisogni e prima di coda, lavori e svago). true se partito.
static func start_daydream(individual: HumanIndividual, age_band: HumanTypes.AgeBand, world: World) -> bool:
	if not IdleTaskAssignmentService.assign_daydream(individual, age_band, world):
		log_event(individual, "idea persa: il daydream non è potuto partire.")
		return false
	log_event(individual, "parte a pensare all'idea.")
	return true
