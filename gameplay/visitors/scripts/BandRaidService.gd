class_name BandRaidService
extends RefCounted

# Razzia della banda, passo 1: senza difesa (2026-12-03, richiesta utente — filone militare). Stateless, funzioni
# statiche. Quando la banda decide di attaccare (BandVisitService.tick, fine sosta) e nel villaggio c'è qualcosa da
# prendere:
#   1. start_raid: parte la musica della tensione (music_start); gli uomini si dividono tra i RAID_MAX_TARGETS edifici più
#      vicini con del bottino (a turno), fase RAIDING;
#   2. step (da VisitorService.advance, ogni fotogramma): ognuno corre (RAID_RUN_FACTOR) al suo edificio col percorso dei
#      pipottini (PathfindingService.find_path, non salvato: si ricalcola dopo un caricamento) e, arrivato, prende un
#      carico (take_load); se l'edificio è già vuoto passa al più vicino che ha ancora qualcosa. Poi aspetta lì;
#   3. finish_raid (da BandVisitService.tick, quando tutti hanno finito): la banda si riunisce e fugge verso il bordo più
#      svelta della marcia (VisitorParty.band_fleeing, RAID_FLEE_FACTOR in VisitorService); BandVisitService dà l'avviso
#      col bottino. Uscita dalla mappa, la musica si spegne (raid_left, da GameSimulation).
# I tuoi abitanti per ora non reagiscono (la difesa è il passo 2). Il bottino sparisce con la banda.
#
# Cosa prendono (richiesta utente: la fame decide quanto e cosa): ognuno un carico a mano (RAID_LOAD_SPACE, lo spazio di
# un abitante senza attrezzi, HumanRules.base_carry_capacity) per LOAD_FRACTION_BY_HUNGER; affamati e disperati prima il
# cibo, i sazi prima pelli, vestiti, attrezzi e medicine (NON_FOOD_CATEGORIES); dentro ogni gruppo prima ciò che vale di
# più per spazio (trade_base_value / space_per_unit). Le materie prime (pietre, legna...) non le prendono.

const RAID_MAX_TARGETS: int = 3
const RAID_LOAD_SPACE: float = 40.0
# Per VisitorTypes.BandHunger (FED, HUNGRY, DESPERATE); sconosciuta come HUNGRY.
const LOAD_FRACTION_BY_HUNGER := [0.5, 0.8, 1.0]
const NON_FOOD_CATEGORIES := [
	SecondaryResourceTypes.Category.TOOL,
	SecondaryResourceTypes.Category.APPAREL,
	SecondaryResourceTypes.Category.SEMI_FINISHED,
	SecondaryResourceTypes.Category.MEDICINAL,
]
# Corsa verso i magazzini e fuga, rispetto al passo di marcia (VisitorService.MOVE_SPEED).
const RAID_RUN_FACTOR: float = 1.6
const RAID_FLEE_FACTOR: float = 1.6
# Razzia più lunga (2026-12-06, richiesta utente: "la razzia dura davvero poco"):
#   - saccheggio: arrivato all'edificio, ognuno resta a riempire il carico per LOOT_HOURS_FULL_LOAD ore di gioco per un
#     carico intero (RAID_LOAD_SPACE), in proporzione a quanto vuole prendere (LOAD_FRACTION_BY_HUNGER: sazi 1 ora,
#     affamati 1,6, disperati 2); il carico si preleva alla fine ("loot_hours" nel membro, salvato);
#   - fuga carica: la banda fugge in gruppo al passo dei suoi carichi, da RAID_FLEE_FACTOR a mani vuote fino a
#     LOADED_FLEE_FACTOR con tutti a carico pieno (flee_factor, media degli uomini).
const LOOT_HOURS_FULL_LOAD: float = 2.0
const LOADED_FLEE_FACTOR: float = 1.0
# Distanza dall'ingombro dell'edificio a cui si prende il carico (microcelle).
const RAID_REACH_DISTANCE: float = 1.0
const NO_BUILDING: int = -1

# Musica della tensione (theme_tension_band_attack): le imposta GameScene (MusicController.play_tension / stop_tension).
static var music_start: Callable = Callable()
static var music_stop: Callable = Callable()


# true se la razzia parte (c'è qualcosa da prendere); false = niente da rubare, la banda se ne va e basta.
static func start_raid(party: VisitorParty, world: World) -> bool:
	var targets := _lootable_buildings(world, party.macro_coords, party.position)
	targets.resize(mini(targets.size(), RAID_MAX_TARGETS))
	for i in range(party.members.size()):
		var member: Dictionary = party.members[i]
		member["raid_building"] = (targets[i % targets.size()] as Building).id if not targets.is_empty() else NO_BUILDING
		member["raid_done"] = targets.is_empty()
		member["loot"] = {}
		member["loot_hours"] = 0.0
		member.erase("raid_path")
	BandBreachService.clear(party)
	# Niente a portata ma bottino dietro le mura (2026-12-06, passo 2a): la razzia parte dal varco.
	if targets.is_empty() and not BandBreachService.start(party, world):
		if DebugLogging.ENABLED:
			print("[BAND] Banda #%d: nessun edificio con qualcosa da prendere, niente razzia." % party.id)
		return false
	party.phase = VisitorTypes.Phase.RAIDING
	party.band_fleeing = false
	party.band_loot_by_building.clear()
	if music_start.is_valid():
		music_start.call()
	if DebugLogging.ENABLED:
		var names: Array[String] = []
		for building in targets:
			names.append("%s #%d" % [building.building_type_name, building.id])
		print("[BAND] Banda #%d: RAZZIA verso %s." % [party.id, str(names)])
	return true


# Un fotogramma di razzia (fase RAIDING): ognuno verso il suo edificio, preso il carico si ferma.
static func step(party: VisitorParty, game_delta: float, world: World) -> void:
	if world == null:
		return
	# Varco nelle mura in corso (2026-12-06, passo 2a): ognuno al suo posto (BandBreachService).
	if BandBreachService.is_active(party):
		BandBreachService.step(party, game_delta, world)
		return
	var step_length := VisitorService.MOVE_SPEED * game_delta * RAID_RUN_FACTOR
	for i in range(party.members.size()):
		var member: Dictionary = party.members[i]
		# Scontro (2026-12-07, BandFightService): chi combatte sta fermo; il ferito torna dove la banda si era fermata, al
		# passo dei feriti.
		# Chi si è unito a uno scontro (2b.1) corre accanto al suo bersaglio; a portata sta fermo.
		# Arciere (2b.2): a distanza di tiro, arretra se raggiunto (BandFightService.raider_fight_goal).
		if BandFightService.is_fighting(member):
			var spot := BandFightService.raider_fight_goal(party, member)
			if spot != Vector2.INF:
				if (member.get("raid_goal", spot) as Vector2).distance_to(spot) > 1.0:
					member.erase("raid_path")
				run_to_point(party, i, spot, step_length)
			continue
		if bool(member.get(BandFightService.MEMBER_WOUNDED, false)):
			run_to_point(party, i, party.position,
				step_length * CombatService.speed_factor(Combatant.of_enemy(party, member, null)))
			continue
		if bool(member.get("raid_done", true)):
			continue
		var building := _find_building(world, int(member.get("raid_building", NO_BUILDING)))
		if building == null or not _has_loot(building):
			member["loot_hours"] = 0.0
			building = _retarget(party, member, world)
			if building == null:
				member["raid_done"] = true
				continue
		var from: Vector2 = member.get("pos", party.position)
		if _distance_to_building(from, building) <= RAID_REACH_DISTANCE:
			# Saccheggio (2026-12-06): fermo a riempire il carico, poi lo preleva.
			member["face"] = (BuildingFootprint.center_micro(building) - from).normalized()
			member["loot_hours"] = float(member.get("loot_hours", 0.0)) + game_delta * 24.0
			if float(member["loot_hours"]) < loot_hours(party.band_hunger):
				continue
			member["loot"] = take_load(building, party.band_hunger)
			member["loot_hours"] = 0.0
			_record_building_loot(party, building, member["loot"])
			member["raid_done"] = true
			member["face"] = (BuildingFootprint.center_micro(building) - from).normalized()
			if DebugLogging.ENABLED:
				print("[BAND] Banda #%d, uomo %d: preso da %s #%d: %s." % [party.id, i, building.building_type_name, building.id, str(member["loot"])])
			continue
		_run_towards(party, i, building, step_length)


# Fuga del villaggio durante la razzia (2026-12-04, richiesta utente — senza Difesa del villaggio nessuno reagisce): chi
# si trova entro RAID_SIGHT_RADIUS da un razziatore, nella stessa macrocella, scappa lontano da lui (DangerFleeService,
# profilo RAID_DANGER_PROFILE: corri via, mai in casa, perché le capanne sono ciò che razziano). Ripetuto a ogni giro
# (BandVisitService.tick) finché la banda razzia o fugge: chi arriva dopo e li vede scappa anche lui; chi è arrivato al
# punto di fuga e li ha ancora vicini sceglie di nuovo. Chi porta qualcosa lo molla a terra (stop: mucchio a terra) e il
# lavoro che lo portava finisce lì. Il pericolo si chiude quando la banda esce dalla mappa (GameSimulation, end_danger):
# tutti riprendono il lavoro.
const RAID_DANGER_PROFILE := "band_raid"
const RAID_DANGER_ID_BASE: int = -2000000
# 22 -> 12 -> 10 il 2026-12-07 (richiesta utente: con 22 scappava quasi tutto il villaggio, armati compresi).
const RAID_SIGHT_RADIUS: float = 10.0
# Urlo di panico di chi comincia a scappare (2026-12-04, richiesta utente — panic_scream_1, senza reazione del villaggio):
# GameScene, Callable(HumanIndividual). Una volta per persona, non quando sceglie di nuovo dove scappare.
static var panic_emitter: Callable = Callable()


static func danger_id(party: VisitorParty) -> int:
	return RAID_DANGER_ID_BASE - party.id


# Scontro (2026-12-07, passo 2a — BandFightService): chi è armato e ha un razziatore libero a tiro lo affronta invece di
# scappare; chi sta già combattendo non scappa.
static func scare_villagers(party: VisitorParty, individuals: Array[HumanIndividual], world: World, game_data: GameData,
		now: float = 0.0) -> void:
	if party.members.is_empty():
		return
	var id := danger_id(party)
	var no_safe_points: Array[Vector2] = []
	for member in individuals:
		if member == null or member.home_macro_coords != party.macro_coords:
			continue
		var nearest := _nearest_raider(party, member.position)
		if nearest.distance_to(member.position) > RAID_SIGHT_RADIUS:
			continue
		if BandFightService.is_dueling(member):
			continue
		var fleeing := DangerFleeService.is_fleeing_from(member, id)
		# Chi sta già scappando continua a scappare (2026-12-07, decisione utente): non affronta né si unisce.
		if not fleeing and BandFightService.try_engage(party, member, game_data, now):
			continue
		if fleeing and not DangerFleeService.needs_new_escape(member, id):
			continue
		if not fleeing:
			BandFightService.log_flee_without_fight(party, member, game_data)
		if not fleeing and not member.carried_resources.is_empty():
			DebugLogging.print_event("[BAND] #%d %s molla a terra %s e scappa dai razziatori." % [member.id, member.name,
				str(member.carried_resources.keys())])
			member.stop()
		if DangerFleeService.start_flee(member, RAID_DANGER_PROFILE, id, nearest, no_safe_points, world, game_data, fleeing) 				and not fleeing and panic_emitter.is_valid():
			panic_emitter.call(member)


# Banda che se ne va (2026-12-07, richiesta utente: tornare quando la razzia è finita, non quando escono dalla mappa).
# A razzia finita la fuga dai razziatori si chiude (BandVisitService.tick, end_danger) e tutti riprendono il lavoro, ma
# finché la banda è sulla mappa nessuno sta entro PASSING_CLEAR_RADIUS da un razziatore (keep_clear, ogni fotogramma):
#   - chi è dentro (lavora lì, ci passava) esce dalla zona, dalla parte opposta al razziatore più vicino, e lì aspetta;
#   - chi ha la meta o il percorso che entra nella zona si ferma dov'è e aspetta;
#   - riparte quando la banda è lontana PASSING_CLEAR_RADIUS + PASSING_RELEASE_MARGIN sia da lui sia dal punto che lo
#     bloccava (il suo posto di lavoro, o il punto del percorso dentro la zona). Se il nuovo percorso ci rientra, si
#     riferma.
# Usa il compito della fuga (flee.tres: cammina e aspetta) con un pericolo suo (passing_danger_id); all'uscita della banda
# dalla mappa il pericolo si chiude per tutti (GameSimulation).
const PASSING_CLEAR_RADIUS: float = 10.0
const PASSING_RELEASE_MARGIN: float = 2.0
const PASSING_DANGER_ID_BASE: int = -3000000
const CONTEXT_PASS_BLOCKED_X := "pass_blocked_x"
const CONTEXT_PASS_BLOCKED_Y := "pass_blocked_y"


static func passing_danger_id(party: VisitorParty) -> int:
	return PASSING_DANGER_ID_BASE - party.id


static func keep_clear(party: VisitorParty, individuals: Array[HumanIndividual], world: World, game_data: GameData) -> void:
	if party.members.is_empty() or game_data == null:
		return
	var id := passing_danger_id(party)
	for person in individuals:
		if person == null or person.home_macro_coords != party.macro_coords or person.is_captive() \
				or BandFightService.is_dueling(person):
			continue
		var waiting := DangerFleeService.is_fleeing_from(person, id)
		var nearest := _nearest_raider(party, person.position)
		if nearest.distance_to(person.position) < PASSING_CLEAR_RADIUS:
			# Dentro la zona: esce (se sta già uscendo, lo lascia correre).
			if waiting and person.current_task.current_step_index < 1:
				continue
			var blocked := person.position
			if waiting:
				blocked = _blocked_point(person.current_task.context, person.position)
			var away := person.position - nearest
			var direction := away.normalized() if away.length() > 0.001 else Vector2.RIGHT
			var target := (nearest + direction * (PASSING_CLEAR_RADIUS + 1.0)).clamp(
				Vector2(DangerFleeService.RUN_AWAY_BORDER_MARGIN, DangerFleeService.RUN_AWAY_BORDER_MARGIN),
				Vector2(float(World.WIDTH) - DangerFleeService.RUN_AWAY_BORDER_MARGIN,
					float(World.HEIGHT) - DangerFleeService.RUN_AWAY_BORDER_MARGIN))
			_start_passing_wait(person, id, target, blocked, game_data, "esce dalla zona della banda")
			continue
		if waiting:
			# Fuori: riparte quando la banda è lontana da lui e dal punto che lo bloccava.
			var blocked := _blocked_point(person.current_task.context, person.position)
			var clear := PASSING_CLEAR_RADIUS + PASSING_RELEASE_MARGIN
			if nearest.distance_to(person.position) > clear and _nearest_raider(party, blocked).distance_to(blocked) > clear \
					and not bool(person.current_task.context.get(DangerFleeService.CONTEXT_DANGER_OVER, false)):
				person.current_task.context[DangerFleeService.CONTEXT_DANGER_OVER] = true
				DebugLogging.print_event("[BAND] #%d %s: la banda è passata, riprende il lavoro." % [person.id, person.name])
			continue
		# Fuori e in cammino: si ferma se la meta o il percorso entrano nella zona.
		var crossing := _route_point_in_zone(party, person)
		if crossing != Vector2.INF:
			_start_passing_wait(person, id, person.position, crossing, game_data, "si ferma: il suo cammino passa vicino alla banda")


# Banda in sosta fuori dal villaggio (2026-12-07, richiesta utente: i pipottini le andavano vicino senza problemi; a
# distanza, quando parte all'attacco c'è il tempo di scappare). Finché la banda aspetta (fase STAYING, non in fuga, non
# pagata con Accettiamo) nessuno sta entro CAMP_CLEAR_RADIUS da un suo uomo (keep_clear_of_camp, da GameSimulation):
#   1. chi è dentro esce dalla zona, dalla parte opposta all'uomo più vicino, e poi riprende quello che faceva;
#   2. chi va a un lavoro (compito della lista, interrupt_priority -1) con la meta dentro la zona lo lascia come col tasto
#      H; la lista dei lavori non dà lavori il cui punto è nella zona (JobBoardService.find_takeable_jobs, in_camp_zone)
#      finché la banda è lì;
#   3. chi ci passa soltanto non si ferma (per ora, scelta dell'utente: niente giro attorno alla zona); se entra, regola 1.
# Esclusi chi va a parlarci (Parlaci), chi combatte, i rapiti e chi sta già scappando da qualcosa.
# 8 -> 5 il 2026-12-07 (richiesta utente: con 8 nessuno era più abbastanza vicino da combattere).
const CAMP_CLEAR_RADIUS: float = 5.0
const CAMP_DANGER_ID_BASE: int = -4000000
const WORK_TASK_PRIORITY: int = -1


static func camp_danger_id(party: VisitorParty) -> int:
	return CAMP_DANGER_ID_BASE - party.id


static func camp_zone_active(party: VisitorParty) -> bool:
	return party.party_type == VisitorTypes.PartyType.BAND and party.phase == VisitorTypes.Phase.STAYING 		and not party.band_fleeing and not party.members.is_empty() 		and not bool(party.band_talk.get(BandTalkService.ACCEPTED, false))


# true se `point` (microcelle locali della macrocella `macro_coords`) è entro CAMP_CLEAR_RADIUS da un uomo di una banda in
# sosta.
static func in_camp_zone(game_data: GameData, macro_coords: Vector2i, point: Vector2) -> bool:
	if game_data == null:
		return false
	for party in game_data.visitor_parties:
		if party.macro_coords == macro_coords and camp_zone_active(party) 				and _nearest_raider(party, point).distance_to(point) < CAMP_CLEAR_RADIUS:
			return true
	return false


# Punto di un bersaglio della lista dei lavori (edificio o altro con macro_x/y e micro_x/y): dentro la zona?
static func job_target_in_camp_zone(game_data: GameData, target: Variant) -> bool:
	if target == null or not (target is Object) or game_data == null or game_data.visitor_parties.is_empty():
		return false
	var macro_coords := Vector2i(int(target.macro_x), int(target.macro_y))
	return in_camp_zone(game_data, macro_coords, Vector2(float(target.micro_x) + 0.5, float(target.micro_y) + 0.5))


static func keep_clear_of_camp(ctx: GameContext, effects: GameEffects) -> void:
	if ctx == null or ctx.game_data == null:
		return
	for party in ctx.game_data.visitor_parties:
		if not camp_zone_active(party):
			continue
		var id := camp_danger_id(party)
		for person in ctx.individuals.duplicate():
			if person == null or person.home_macro_coords != party.macro_coords or person.is_captive() 					or BandFightService.is_dueling(person):
				continue
			var task: Task = person.current_task
			if task != null and not task.is_finished() and (task.task_name == BandTalkService.TASK_NAME 					or task.context.has(DangerFleeService.CONTEXT_DANGER_ID)):
				continue
			var nearest := _nearest_raider(party, person.position)
			if nearest.distance_to(person.position) < CAMP_CLEAR_RADIUS:
				_step_out_of_camp(person, party, id, nearest, ctx.game_data)
				continue
			if task != null and not task.is_finished() and task.interrupt_priority == WORK_TASK_PRIORITY and person.is_moving 					and _nearest_raider(party, person.target_position).distance_to(person.target_position) < CAMP_CLEAR_RADIUS:
				DebugLogging.print_event("[BAND] #%d %s lascia '%s': il lavoro è troppo vicino alla banda #%d." % [person.id,
					person.name, task.task_name, party.id])
				TaskCancelService.stop_current_task(ctx, person, effects, "lavoro troppo vicino alla banda")


# Esce dalla zona e poi riprende quello che faceva (attesa zero).
static func _step_out_of_camp(person: HumanIndividual, party: VisitorParty, id: int, nearest: Vector2, game_data: GameData) -> void:
	var away := person.position - nearest
	var direction := away.normalized() if away.length() > 0.001 else Vector2.RIGHT
	var target := (nearest + direction * (CAMP_CLEAR_RADIUS + 1.0)).clamp(
		Vector2(DangerFleeService.RUN_AWAY_BORDER_MARGIN, DangerFleeService.RUN_AWAY_BORDER_MARGIN),
		Vector2(float(World.WIDTH) - DangerFleeService.RUN_AWAY_BORDER_MARGIN,
			float(World.HEIGHT) - DangerFleeService.RUN_AWAY_BORDER_MARGIN))
	var task := TaskFactory.build_task(TaskDefinitionCache.get_definition(DangerFleeService.FLEE_TASK_DEFINITION_PATH), {
		"flee_target": target,
		"flee_max_wait_days": 0.0,
		DangerFleeService.CONTEXT_DANGER_ID: id,
		DangerFleeService.CONTEXT_SHELTERED: true,
	})
	if task != null and person.assign_task(task, GameContext.age_band_for(person, game_data), true):
		DebugLogging.print_event("[BAND] #%d %s si allontana dalla banda #%d in sosta." % [person.id, person.name, party.id])


static func _blocked_point(context: Dictionary, fallback: Vector2) -> Vector2:
	if not context.has(CONTEXT_PASS_BLOCKED_X):
		return fallback
	return Vector2(float(context[CONTEXT_PASS_BLOCKED_X]), float(context[CONTEXT_PASS_BLOCKED_Y]))


# Primo punto del cammino di `person` (waypoint del percorso, poi la meta) entro PASSING_CLEAR_RADIUS da un razziatore;
# Vector2.INF se nessuno o se non cammina.
static func _route_point_in_zone(party: VisitorParty, person: HumanIndividual) -> Vector2:
	if not person.is_moving:
		return Vector2.INF
	var points: Array[Vector2] = []
	if person.path_active and person.path_target == person.target_position:
		points.append_array(person.path)
	points.append(person.target_position)
	for point in points:
		if _nearest_raider(party, point).distance_to(point) < PASSING_CLEAR_RADIUS:
			return point
	return Vector2.INF


static func _start_passing_wait(person: HumanIndividual, id: int, target: Vector2, blocked: Vector2, game_data: GameData,
		reason: String) -> void:
	var task := TaskFactory.build_task(TaskDefinitionCache.get_definition(DangerFleeService.FLEE_TASK_DEFINITION_PATH), {
		"flee_target": target,
		"flee_max_wait_days": DangerFleeService.DEFAULT_MAX_WAIT_DAYS,
		DangerFleeService.CONTEXT_DANGER_ID: id,
		DangerFleeService.CONTEXT_SHELTERED: true,
		CONTEXT_PASS_BLOCKED_X: blocked.x,
		CONTEXT_PASS_BLOCKED_Y: blocked.y,
	})
	if task != null and person.assign_task(task, GameContext.age_band_for(person, game_data), true):
		DebugLogging.print_event("[BAND] #%d %s %s." % [person.id, person.name, reason])


static func _nearest_raider(party: VisitorParty, from: Vector2) -> Vector2:
	var best: Vector2 = party.members[0]["pos"]
	for member in party.members:
		var pos: Vector2 = member["pos"]
		if pos.distance_squared_to(from) < best.distance_squared_to(from):
			best = pos
	return best


static func all_done(party: VisitorParty) -> bool:
	for member in party.members:
		if not bool(member.get("raid_done", true)):
			return false
	# Nessuno se ne va a scontro in corso (2026-12-07, BandFightService).
	return not BandFightService.any_fight(party)


# Fine razzia: la banda si riunisce dov'è il grosso e fugge verso il bordo. Ritorna il bottino (nome -> quantità).
static func finish_raid(party: VisitorParty, world: World) -> Dictionary:
	var loot: Dictionary = {}
	var center := Vector2.ZERO
	for member in party.members:
		var carried: Dictionary = member.get("loot", {})
		for resource_name in carried:
			loot[resource_name] = int(loot.get(resource_name, 0)) + int(carried[resource_name])
		center += member.get("pos", party.position)
	# Quanto il villaggio aveva già consegnato senza finire in tempo (2026-12-06, Accettiamo): se lo portano via anche quello.
	var tribute: Dictionary = party.band_talk.get(BandTalkService.TRIBUTE, {})
	for resource_name in tribute:
		loot[resource_name] = int(loot.get(resource_name, 0)) + int(tribute[resource_name])
	# La testa riparte dal razziatore più vicino al grosso (2026-12-05): un punto dove c'è davvero qualcuno, non la media,
	# che può cadere sopra un edificio o dall'altra parte di un ostacolo.
	if not party.members.is_empty():
		center /= float(party.members.size())
		var head: Vector2 = party.members[0].get("pos", party.position)
		for member in party.members:
			var pos: Vector2 = member.get("pos", party.position)
			if pos.distance_to(center) < head.distance_to(center):
				head = pos
		party.position = head
	party.band_loot = loot
	# Parte del bottino che si portano via (2026-12-13): sul valore, contro quello caduto coi razziatori uccisi.
	var dropped := float(party.band_combat.get(LOOT_DROPPED_VALUE, 0.0))
	if dropped > 0.0:
		var kept := loot_value(loot)
		party.band_combat[LOOT_KEPT_SHARE] = kept / (kept + dropped) if kept + dropped > 0.0 else 0.0
	BandBreachService.clear(party)
	party.band_outcome = VisitorTypes.BandOutcome.RAID_SUCCESS if not loot.is_empty() else VisitorTypes.BandOutcome.RAID_EMPTY
	party.band_fleeing = true
	party.phase = VisitorTypes.Phase.STAYING
	VisitorService.dismiss(party, world)
	for member in party.members:
		member.erase("raid_path")
	if DebugLogging.ENABLED:
		print("[BAND] Banda #%d fugge col bottino: %s." % [party.id, str(loot)])
	return loot


# Una banda è uscita dalla mappa (GameSimulation): se era in fuga, fine della musica; se aveva attaccato (anche senza
# niente da prendere), la scoperta della prima razzia (BandVisitService.raid_emitter), dopo gli avvisi della razzia.
static func raid_left(party: VisitorParty) -> void:
	if party.band_fleeing and music_stop.is_valid():
		music_stop.call()
	var attacked := party.band_outcome == VisitorTypes.BandOutcome.RAID_SUCCESS \
		or party.band_outcome == VisitorTypes.BandOutcome.RAID_EMPTY or party.band_outcome == VisitorTypes.BandOutcome.NOTHING_TO_TAKE \
		or party.band_outcome == VisitorTypes.BandOutcome.REPELLED_BY_WALLS 		or party.band_outcome == VisitorTypes.BandOutcome.REPELLED_BY_FIGHT
	if attacked and BandVisitService.raid_emitter.is_valid():
		BandVisitService.raid_emitter.call(party)


# Incendio alla partenza (2026-12-06, richiesta utente — razzia più dannosa, pezzo 1): finita una razzia riuscita (non
# respinta dalle mura), la banda dà fuoco agli edifici che ha razziato, col fuoco degli incendi (BuildingFireService.ignite:
# cresce, si propaga, si spegne con l'acqua, lascia l'annerito). Quanti secondo l'atteggiamento: curiosi nessuno,
# diffidenti (e sconosciuto) ognuno con BURN_WARY_CHANCE, ostili da BURN_HOSTILE_MIN a BURN_HOSTILE_MAX, i più grossi.
# Mai gli edifici non infiammabili (BuildingRules.non_flammable). I tipi bruciati vanno in VisitorParty.band_burned.
const BURN_WARY_CHANCE: float = 1.0 / 3.0
const BURN_HOSTILE_MIN: int = 1
const BURN_HOSTILE_MAX: int = 2
# Edifici con animali (2026-12-06, richiesta utente: "se passano vicino a un edificio con animali lo incendiano e gli
# animali scappano"): quelli con animali tenuti dentro entro BURN_ANIMALS_DISTANCE microcelle da un edificio razziato,
# anche non razziati, prendono fuoco con BURN_ANIMALS_CHANCE ciascuno (non curiosi; a parte dalla scelta degli ostili, che
# prenderebbe sempre il recinto, enorme). Gli animali scappano da soli all'allarme (DomesticAnimalLifeService.flee_from_fire).
const BURN_ANIMALS_DISTANCE: float = 5.0
const BURN_ANIMALS_CHANCE: float = 1.0 / 3.0


static func burn_on_leave(party: VisitorParty, world: World, game_data: GameData, now: float, effects: GameEffects) -> void:
	if effects == null or world == null:
		return
	var tier := BandVisitService.attitude_tier(party)
	if tier == VisitorTypes.BandAttitude.CURIOUS:
		return
	var candidates: Array[Building] = []
	for key in party.band_loot_by_building:
		var building := _find_building(world, int(key))
		if building != null and _can_burn(building):
			candidates.append(building)
	var animal_buildings := _animal_buildings_near(world, game_data, candidates)
	var chosen: Array[Building] = []
	if tier == VisitorTypes.BandAttitude.HOSTILE:
		candidates.sort_custom(func(a: Building, b: Building) -> bool:
			var size_a := BuildingFootprint.size_of(a)
			var size_b := BuildingFootprint.size_of(b)
			return size_a.x * size_a.y > size_b.x * size_b.y)
		chosen = candidates.slice(0, randi_range(BURN_HOSTILE_MIN, BURN_HOSTILE_MAX))
	else:
		for building in candidates:
			if randf() < BURN_WARY_CHANCE:
				chosen.append(building)
	for building in animal_buildings:
		if not chosen.has(building) and randf() < BURN_ANIMALS_CHANCE:
			chosen.append(building)
	for building in chosen:
		if BuildingFireService.ignite(null, building, now, effects, "razzia della banda #%d" % party.id, party.id):
			party.band_burned.append(building.building_type_name)
	if DebugLogging.ENABLED:
		print("[BAND] Banda #%d andandosene incendia: %s (candidati %d)." % [party.id, str(party.band_burned), candidates.size()])


static func _can_burn(building: Building) -> bool:
	return not building.is_demolished and building.is_complete and not building.is_rubble() and building.fire_level <= 0.0 \
		and not (building.rules != null and building.rules.non_flammable)


# Edifici con animali tenuti dentro, che possono bruciare, entro BURN_ANIMALS_DISTANCE da uno di `raided` (anche razziati).
static func _animal_buildings_near(world: World, game_data: GameData, raided: Array[Building]) -> Array[Building]:
	var result: Array[Building] = []
	if game_data == null or raided.is_empty():
		return result
	var with_animals: Dictionary = {}
	for animal in game_data.domestic_animals:
		if animal.building_id >= 0:
			with_animals[animal.building_id] = true
	for building in world.buildings:
		if not with_animals.has(building.id) or not _can_burn(building):
			continue
		var rect := BuildingFireService.world_rect(building)
		for other in raided:
			if other == building or BuildingFireService.rect_distance(rect, BuildingFireService.world_rect(other)) <= BURN_ANIMALS_DISTANCE:
				result.append(building)
				break
	return result


# Rapimenti (2026-12-06, richiesta utente — razzia più dannosa): durante la razzia chi si trova entro KIDNAP_DISTANCE
# microcelle da un razziatore che non ha ancora un rapito viene preso (chi capita a tiro: niente caccia alle persone).
# Tetto secondo l'atteggiamento: curiosi nessuno, diffidenti (e sconosciuto) KIDNAP_SHARE_WARY della banda, ostili
# KIDNAP_SHARE_HOSTILE (almeno 1). Preferenza (_kidnap_priority): donne nella prima metà dell'età fertile, poi ragazzi,
# bambini, uomini nella prima metà dell'età fertile; mai neonati, adulti maturi e anziani. Il razziatore tiene il suo
# carico (richiesta utente: "carico più rapito"). Stato "rapito" (2026-12-07, richiesta utente): la persona resta un
# abitante con il compito del rapito (captive.tres, CaptiveAction) che la tiene dietro il razziatore (member["captive"]
# con "individual_id"; la disegnano le viste degli abitanti, non quelle della banda). Esce dal villaggio solo quando la
# banda esce dalla mappa (lose_captives -> kidnap_emitter -> GameTimeService, DeathCause.KIDNAPPED, morte senza corpo);
# se il suo razziatore cade prima (release_captive) torna libera e riprende il lavoro. Niente riscatto.
# Lotta del rapito (2026-12-08, richiesta utente): l'adulto (non malato, sopra il 40%) afferrato non viene portato via
# subito ma lotta col razziatore (BandFightService.start_struggle, vedi lì); bambini e ragazzi presi subito. Chi lotta
# conta nel tetto dei rapiti.
const KIDNAP_DISTANCE: float = 3.0
const KIDNAP_SHARE_WARY: float = 0.25
const KIDNAP_SHARE_HOSTILE: float = 0.5
# Distanza del rapito dietro il suo razziatore (microcelle).
const CAPTIVE_BEHIND: float = 0.9

# Compito del rapito (captive.tres): priorità 1, più urgente della fuga (5), così nessun bisogno lo interrompe.
const CAPTIVE_TASK_DEFINITION_PATH := "res://gameplay/scripts/tasks/definitions/captive.tres"
const CAPTIVE_TASK_NAME := "task_captive_name"
# Nel context del compito del rapito: liberato (letto da CaptiveAction.is_complete).
const CONTEXT_RELEASED := "captive_released"

# Toglie il rapito dal villaggio quando la banda esce dalla mappa (GameScene -> GameTimeService.kill_individual_now con
# DeathCause.KIDNAPPED).
static var kidnap_emitter: Callable = Callable()


static func max_captives(party: VisitorParty) -> int:
	var tier := BandVisitService.attitude_tier(party)
	if tier == VisitorTypes.BandAttitude.CURIOUS:
		return 0
	var share := KIDNAP_SHARE_HOSTILE if tier == VisitorTypes.BandAttitude.HOSTILE else KIDNAP_SHARE_WARY
	return maxi(1, floori(float(party.members.size()) * share))


static func try_kidnap(party: VisitorParty, individuals: Array[HumanIndividual], game_data: GameData, now: float = 0.0) -> void:
	if party.phase != VisitorTypes.Phase.RAIDING or game_data == null or not kidnap_emitter.is_valid():
		return
	var room := max_captives(party) - party.band_kidnapped.size() - BandFightService.struggling_count(party, individuals)
	if room <= 0:
		return
	var today := game_data.get_absolute_day()
	var candidates: Array = []  # [priorità, distanza, persona, indice del razziatore]
	for person in individuals:
		if person == null or person.home_macro_coords != party.macro_coords:
			continue
		if person.is_captive() or BandFightService.is_dueling(person):
			continue
		var priority := _kidnap_priority(person, game_data, today)
		if priority < 0:
			continue
		var best_index := -1
		var best_distance := KIDNAP_DISTANCE
		for i in range(party.members.size()):
			if party.members[i].has("captive") or BandFightService.is_fighting(party.members[i]) 					or bool(party.members[i].get(BandFightService.MEMBER_WOUNDED, false)):
				continue
			var distance := VisitorService.get_member_position(party, i).distance_to(person.position)
			if distance <= best_distance:
				best_distance = distance
				best_index = i
		if best_index >= 0:
			candidates.append([priority, best_distance, person, best_index])
	if candidates.is_empty():
		return
	candidates.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	var taken: Array[HumanIndividual] = []
	for candidate in candidates:
		if taken.size() >= room:
			break
		var raider: Dictionary = party.members[int(candidate[3])]
		if raider.has("captive"):
			continue
		var person: HumanIndividual = candidate[2]
		if taken.has(person):
			continue
		if BandFightService.would_struggle(person, game_data):
			if BandFightService.start_struggle(party, raider, person, game_data, now):
				taken.append(person)
			continue
		if take_captive(party, raider, person, game_data):
			taken.append(person)


# Il razziatore `raider` porta via `person` (compito del rapito). false se il compito non parte.
static func take_captive(party: VisitorParty, raider: Dictionary, person: HumanIndividual, game_data: GameData) -> bool:
	var task := TaskFactory.build_task(TaskDefinitionCache.get_definition(CAPTIVE_TASK_DEFINITION_PATH), {})
	if task == null or not person.assign_task(task, GameContext.age_band_for(person, game_data), true):
		return false
	var age := person.get_age_years(game_data.get_absolute_day())
	raider["captive"] = {"individual_id": person.id, "name": person.name, "sex": int(person.sex), "age": age,
		"hair_color": int(person.hair_color), "body_color": HumanIndividualView.body_draw_color_now(person, game_data).to_html()}
	party.band_kidnapped.append({"name": person.name, "age": age, "individual_id": person.id})
	if DebugLogging.ENABLED:
		print("[BAND] Banda #%d rapisce #%d %s (%d anni), %d/%d." % [party.id, person.id, person.name, age,
			party.band_kidnapped.size(), max_captives(party)])
	return true


# Preferenza del rapimento (più basso = prima), -1 = non lo prendono (vedi sopra).
static func _kidnap_priority(person: HumanIndividual, game_data: GameData, today: int) -> int:
	var age := float(person.get_age_years(today))
	var band := HumanCalculator.get_age_band(game_data.era_effective_age_band_durations_male,
		game_data.era_effective_age_band_durations_female, person.sex, age)
	match band:
		HumanTypes.AgeBand.TEENAGER:
			return 1
		HumanTypes.AgeBand.CHILD:
			return 2
		HumanTypes.AgeBand.FERTILE_ADULT:
			var durations: Array[float] = game_data.era_effective_age_band_durations_female 				if person.sex == HumanTypes.Sex.FEMALE else game_data.era_effective_age_band_durations_male
			var start := HumanCalculator.get_age_band_start_age(durations, HumanTypes.AgeBand.FERTILE_ADULT)
			var half := start + float(durations[HumanTypes.AgeBand.FERTILE_ADULT]) * 0.5 				if durations.size() > int(HumanTypes.AgeBand.FERTILE_ADULT) else start
			if age >= half:
				return -1
			return 0 if person.sex == HumanTypes.Sex.FEMALE else 3
	return -1


# Chi tiene il rapito `individual_id`: {"party", "index"} della banda e del razziatore, {} se nessuno (liberato, o il
# razziatore non c'è più).
static func find_captive_holder(game_data: GameData, individual_id: int) -> Dictionary:
	if game_data == null:
		return {}
	for party in game_data.visitor_parties:
		if party.party_type != VisitorTypes.PartyType.BAND:
			continue
		for i in range(party.members.size()):
			var captive: Dictionary = party.members[i].get("captive", {})
			if int(captive.get("individual_id", -1)) == individual_id:
				return {"party": party, "index": i}
	return {}


# Il razziatore `member` molla il suo rapito (ferito o ucciso): la persona torna libera e riprende il lavoro sospeso, e
# non conta più tra i rapiti della banda. Nessun effetto su un rapito dei salvataggi precedenti (già fuori dal villaggio).
static func release_captive(party: VisitorParty, member: Dictionary, individuals: Array) -> void:
	var captive: Dictionary = member.get("captive", {})
	member.erase("captive")
	var individual_id := int(captive.get("individual_id", -1))
	if individual_id == -1:
		return
	for i in range(party.band_kidnapped.size() - 1, -1, -1):
		if int(party.band_kidnapped[i].get("individual_id", -1)) == individual_id:
			# Nel resoconto tra i liberati (2026-12-07, BandFightService).
			BandFightService.record_freed(party, party.band_kidnapped[i])
			party.band_kidnapped.remove_at(i)
	for person in individuals:
		if person != null and person.id == individual_id:
			if person.is_captive():
				person.current_task.context[CONTEXT_RELEASED] = true
			if DebugLogging.ENABLED:
				print("[BAND] Banda #%d: #%d %s liberato." % [party.id, person.id, person.name])
			return


# La banda esce dalla mappa: i rapiti che si porta dietro escono dal villaggio (kidnap_emitter, causa "rapimento").
static func lose_captives(party: VisitorParty, individuals: Array) -> void:
	if not kidnap_emitter.is_valid():
		return
	var lost: Array[HumanIndividual] = []
	for member in party.members:
		var individual_id := int((member.get("captive", {}) as Dictionary).get("individual_id", -1))
		if individual_id == -1:
			continue
		for person in individuals:
			# Solo chi è ancora davvero rapito (non chi il giocatore ha fermato a mano).
			if person != null and person.id == individual_id and person.is_captive():
				lost.append(person)
				break
	for person in lost:
		if DebugLogging.ENABLED:
			print("[BAND] Banda #%d esce dalla mappa: #%d %s è perso." % [party.id, person.id, person.name])
		kidnap_emitter.call(person)


# Posizione e direzione del rapito al seguito del razziatore `index`.
static func captive_position(party: VisitorParty, index: int) -> Vector2:
	var face := VisitorService.get_member_facing(party, index)
	return VisitorService.get_member_position(party, index) - face.normalized() * CAPTIVE_BEHIND


# Rapiti a parole: "Zora (16 anni), Ruskan (9 anni)".
static func kidnapped_text(people: Array) -> String:
	var parts: Array[String] = []
	for person in people:
		parts.append(GameContext.tr_text("band_kidnapped_person").format({"name": String(person.get("name", "")),
			"age": int(person.get("age", 0))}))
	return ", ".join(parts)


# Edifici incendiati a parole: "Capanna, Legnaia".
static func burned_text(types: Array) -> String:
	var parts: Array[String] = []
	for type_name in types:
		parts.append(GameContext.tr_text("building_" + String(type_name)))
	return ", ".join(parts)


# Bottino caduto e parte portata via (2026-12-13, attacco del capo — ChiefTrustService.on_band_outcome): valore di
# scambio (MerchantVisitService.trade_value) del bottino lasciato a terra da chi cade, e quota del valore che la banda
# si porta via a fine razzia (1 = tutto, assente = nessuno è caduto col bottino).
const LOOT_DROPPED_VALUE := "loot_dropped_value"
const LOOT_KEPT_SHARE := "loot_kept_share"


static func note_loot_dropped(party: VisitorParty, loot: Dictionary) -> void:
	var value := loot_value(loot)
	if value > 0.0:
		party.band_combat[LOOT_DROPPED_VALUE] = float(party.band_combat.get(LOOT_DROPPED_VALUE, 0.0)) + value


static func loot_value(loot: Dictionary) -> float:
	var total := 0.0
	for resource_name in loot:
		total += float(MerchantVisitService.trade_value(String(resource_name))) * float(loot[resource_name])
	return total


static func loot_kept_share(party: VisitorParty) -> float:
	return clampf(float(party.band_combat.get(LOOT_KEPT_SHARE, 1.0)), 0.0, 1.0)


# Resoconto per edificio (VisitorParty.band_loot_by_building).
static func _record_building_loot(party: VisitorParty, building: Building, carried: Dictionary) -> void:
	if carried.is_empty():
		return
	var key := str(building.id)
	if not party.band_loot_by_building.has(key):
		party.band_loot_by_building[key] = {"type": building.building_type_name, "loot": {}}
	var loot: Dictionary = party.band_loot_by_building[key]["loot"]
	for resource_name in carried:
		loot[resource_name] = int(loot.get(resource_name, 0)) + int(carried[resource_name])


# Bottino a parole: "40 Bacche, 3 Pelli".
static func loot_text(loot: Dictionary) -> String:
	var parts: Array[String] = []
	for resource_name in loot:
		parts.append("%d %s" % [int(loot[resource_name]), IconRegistry.get_resource_display_name(String(resource_name))])
	return ", ".join(parts)


# Ore di gioco per riempire il carico (vedi LOOT_HOURS_FULL_LOAD).
static func loot_hours(hunger: int) -> float:
	return LOOT_HOURS_FULL_LOAD * _load_fraction(hunger)


static func _load_fraction(hunger: int) -> float:
	return LOAD_FRACTION_BY_HUNGER[hunger] if hunger >= 0 and hunger < LOAD_FRACTION_BY_HUNGER.size() 		else LOAD_FRACTION_BY_HUNGER[VisitorTypes.BandHunger.HUNGRY]


# Passo della banda che se ne va dopo la razzia, rispetto alla marcia (2026-12-13, raduno passo 3, decisione utente): la
# banda va al passo del più lento: 1 a mani vuote, CARRY_LOOT_FACTOR col bottino, CARRY_CAPTIVE_FACTOR con un rapito.
# In rotta (BandFightService.is_routed, tutto mollato) scappa a RAID_FLEE_FACTOR × ROUTED_FLEE_FACTOR.
const CARRY_LOOT_FACTOR: float = 0.7
const CARRY_CAPTIVE_FACTOR: float = 0.5
const ROUTED_FLEE_FACTOR: float = 0.8


static func flee_factor(party: VisitorParty) -> float:
	if BandFightService.is_routed(party):
		return RAID_FLEE_FACTOR * ROUTED_FLEE_FACTOR
	var slowest := 1.0
	for member in party.members:
		slowest = minf(slowest, member_pace(member))
	return slowest


static func member_pace(member: Dictionary) -> float:
	if member.has("captive"):
		return CARRY_CAPTIVE_FACTOR
	for resource_name in (member.get("loot", {}) as Dictionary):
		if int(member["loot"][resource_name]) > 0:
			return CARRY_LOOT_FACTOR
	return 1.0


# Bottino lasciato a terra da un razziatore vivo (2026-12-13, raduno passo 3: ferito grave o banda in rotta): un mucchio
# dove si trova, contato tra il bottino caduto (LOOT_DROPPED_VALUE); il rapito che teneva torna libero. L'arma la tiene.
static func drop_loot(party: VisitorParty, member: Dictionary, world: World, game_data: GameData, individuals: Array) -> void:
	if member.has("captive"):
		release_captive(party, member, individuals)
	var loot: Dictionary = member.get("loot", {})
	var entries: Dictionary = {}
	for resource_name in loot:
		if int(loot[resource_name]) > 0:
			entries[resource_name] = {"quantity": int(loot[resource_name]), "decay_fraction": 0.0}
	member["loot"] = {}
	if entries.is_empty() or game_data == null:
		return
	note_loot_dropped(party, loot)
	GroundPileService.drop_entries(game_data, party.macro_coords, member.get("pos", party.position), entries, world)


# La banda che se ne va si volta a combattere (2026-12-13, raduno passo 3 — RallyService): gli uomini del capo sono a
# portata. Torna in razzia (il motore dello scontro gira lì), tutti col carico preso e fermi; RECALLED evita di rifare a
# fine scontro ciò che è già successo alla prima partenza (incendio, varco, rapimenti).
const RECALLED := "recalled"


static func recall(party: VisitorParty) -> void:
	party.phase = VisitorTypes.Phase.RAIDING
	party.band_fleeing = false
	party.band_combat[RECALLED] = true
	party.path.clear()
	for member in party.members:
		member["raid_done"] = true
		member.erase("raid_path")
	if DebugLogging.ENABLED:
		print("[BAND] Banda #%d: si volta a combattere gli uomini del capo." % party.id)


static func is_recalled(party: VisitorParty) -> bool:
	return bool(party.band_combat.get(RECALLED, false))


# Carico di un uomo da `building`: preleva davvero (BuildingStorageService.withdraw) e ritorna nome -> quantità.
static func take_load(building: Building, hunger: int) -> Dictionary:
	var fraction: float = LOAD_FRACTION_BY_HUNGER[hunger] if hunger >= 0 and hunger < LOAD_FRACTION_BY_HUNGER.size() \
		else LOAD_FRACTION_BY_HUNGER[VisitorTypes.BandHunger.HUNGRY]
	var space_left := RAID_LOAD_SPACE * fraction
	var food_first := hunger != VisitorTypes.BandHunger.FED
	var taken: Dictionary = {}
	for group in ([true, false] if food_first else [false, true]):
		for resource_name in _loot_candidates(building, group):
			var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
			var unit_space := maxf(rules.space_per_unit, 0.001)
			var units := mini(BuildingStorageService.get_available_quantity(building, resource_name), int(floor(space_left / unit_space)))
			if units <= 0:
				continue
			var got := BuildingStorageService.withdraw(building, resource_name, units)
			if got > 0:
				taken[resource_name] = int(taken.get(resource_name, 0)) + got
				space_left -= float(got) * unit_space
	return taken


# Risorse prelevabili di `building` del gruppo cibo (`food` true) o del resto che interessa (NON_FOOD_CATEGORIES), dalla
# più preziosa per spazio.
static func _loot_candidates(building: Building, food: bool) -> Array[String]:
	var names: Array[String] = []
	var seen: Dictionary = {}
	for key in building.stored_resources.keys() + building.production_output.keys():
		var resource_name := String(key)
		if seen.has(resource_name):
			continue
		seen[resource_name] = true
		var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
		if rules == null or _is_food(rules) != food or (not food and not NON_FOOD_CATEGORIES.has(rules.category)):
			continue
		if BuildingStorageService.get_available_quantity(building, resource_name) > 0:
			names.append(resource_name)
	names.sort_custom(func(a: String, b: String) -> bool: return _value_per_space(a) > _value_per_space(b))
	return names


static func _is_food(rules: SecondaryResourceRules) -> bool:
	return rules.calories_per_unit > 0.0 or rules.category == SecondaryResourceTypes.Category.FOOD \
		or rules.category == SecondaryResourceTypes.Category.GRAIN


static func _value_per_space(resource_name: String) -> float:
	var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	return rules.trade_base_value / maxf(rules.space_per_unit, 0.001) if rules != null else 0.0


# Versioni pubbliche per BandBreachService e BandTalkService (2026-12-06).
# La banda vorrebbe `resource_name` nel gruppo cibo (`food` true) o in quello delle cose di valore?
static func is_wanted(resource_name: String, food: bool) -> bool:
	var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	return rules != null and _is_food(rules) == food and (food or NON_FOOD_CATEGORIES.has(rules.category))


static func value_per_space(resource_name: String) -> float:
	return _value_per_space(resource_name)


static func has_loot(building: Building) -> bool:
	return _has_loot(building)


static func building_reachable(cell: LiveMacroCell, from: Vector2i, building: Building) -> bool:
	return _building_reachable(cell, from, building)


static func distance_to_building(point: Vector2, building: Building) -> float:
	return _distance_to_building(point, building)


static func lootable_buildings(world: World, macro_coords: Vector2i, from: Vector2) -> Array:
	return _lootable_buildings(world, macro_coords, from)


# Un passo di corsa verso un punto (2026-12-06, posti del varco): lungo il percorso dei pipottini, rifatto se cambia un
# blocco della macrocella. Se il punto non si raggiunge resta fermo (mai dritti attraverso un ostacolo). true = arrivato.
static func run_to_point(party: VisitorParty, index: int, point: Vector2, step_length: float) -> bool:
	var member: Dictionary = party.members[index]
	var from: Vector2 = member.get("pos", party.position)
	if from.distance_to(point) <= maxf(step_length, BandBreachService.POST_REACH_DISTANCE):
		member["pos"] = point
		return true
	var block_version := PathfindingService.get_block_version(party.macro_coords)
	if not member.has("raid_path") or int(member.get("raid_block_version", -1)) != block_version:
		member["raid_block_version"] = block_version
		var waypoints: Array = []
		var cell := PathfindingService.get_live_cell(party.macro_coords)
		var start := Vector2i(from.floor())
		var goal_cell := Vector2i(point.floor())
		if cell != null and cell.path_grid != null and PathfindingService._in_bounds(start) and start != goal_cell:
			var cells := PathfindingService.find_path(cell, start, goal_cell)
			if cells.is_empty():
				member.erase("raid_path")
				return false
			for i in range(1, cells.size() - 1):
				waypoints.append(Vector2(cells[i]) + Vector2(0.5, 0.5))
		member["raid_path"] = waypoints
		member["raid_goal"] = point
	var path: Array = member["raid_path"]
	while not path.is_empty() and from.distance_to(path[0]) <= PathfindingService.WAYPOINT_REACH_DISTANCE:
		path.pop_front()
	var goal: Vector2 = path[0] if not path.is_empty() else point
	_advance_member(party, index, from, goal, path, step_length)
	return false


static func _has_loot(building: Building) -> bool:
	if building.rules == null or building.is_demolished or not building.is_complete:
		return false
	return not _loot_candidates(building, true).is_empty() or not _loot_candidates(building, false).is_empty()


# Edifici della macrocella con del bottino, dal più vicino a `from`. Solo quelli a cui da `from` si arriva a piedi
# (2026-12-05, richiesta utente: nessuno attraversa gli ostacoli — un magazzino dentro la palizzata chiusa non è un
# bersaglio).
static func _lootable_buildings(world: World, macro_coords: Vector2i, from: Vector2) -> Array:
	var found: Array = []
	var cell := PathfindingService.get_live_cell(macro_coords)
	for building in world.buildings:
		if building.macro_x != macro_coords.x or building.macro_y != macro_coords.y or not _has_loot(building):
			continue
		if not _building_reachable(cell, Vector2i(from.floor()), building):
			continue
		found.append(building)
	found.sort_custom(func(a: Building, b: Building) -> bool: return _distance_to_building(from, a) < _distance_to_building(from, b))
	return found


# true se da `from` si arriva a piedi accanto all'ingombro di `building`: una microcella libera della cornice attorno
# all'ingombro nella stessa regione (PathfindingService.is_reachable). Senza griglia: true (nessun dato per dire di no).
static func _building_reachable(cell: LiveMacroCell, from: Vector2i, building: Building) -> bool:
	if cell == null or cell.path_grid == null:
		return true
	var low := Vector2i(building.micro_x, building.micro_y)
	var size: Vector2i = BuildingFootprint.size_of(building)
	for y in range(low.y - 1, low.y + size.y + 1):
		for x in range(low.x - 1, low.x + size.x + 1):
			if y != low.y - 1 and y != low.y + size.y and x != low.x - 1 and x != low.x + size.x:
				continue
			var ring := Vector2i(x, y)
			if PathfindingService._in_bounds(ring) and not PathfindingService.is_blocked(cell, ring) and PathfindingService.is_reachable(cell, from, ring):
				return true
	return false


static func _retarget(party: VisitorParty, member: Dictionary, world: World) -> Building:
	var from: Vector2 = member.get("pos", party.position)
	var targets := _lootable_buildings(world, party.macro_coords, from)
	if targets.is_empty():
		return null
	var building: Building = targets[0]
	member["raid_building"] = building.id
	member.erase("raid_path")
	return building


static func _find_building(world: World, building_id: int) -> Building:
	if building_id == NO_BUILDING:
		return null
	for building in world.buildings:
		if building.id == building_id:
			return building
	return null


static func _distance_to_building(point: Vector2, building: Building) -> float:
	var low := Vector2(building.micro_x, building.micro_y)
	var high := low + Vector2(BuildingFootprint.size_of(building))
	return point.distance_to(Vector2(clampf(point.x, low.x, high.x), clampf(point.y, low.y, high.y)))


# Un passo di corsa verso l'edificio: lungo il percorso dei pipottini fino alla microcella libera accanto, poi a quella.
# Mai dritti attraverso un ostacolo (2026-12-05, richiesta utente): il percorso si rifà se cambia un blocco della
# macrocella (cancello chiuso o aperto, palizzata finita); se l'edificio non si raggiunge più il razziatore lo lascia e
# ne cerca un altro (step → _retarget, che sceglie solo edifici raggiungibili).
static func _run_towards(party: VisitorParty, index: int, building: Building, step_length: float) -> void:
	var member: Dictionary = party.members[index]
	var from: Vector2 = member.get("pos", party.position)
	var block_version := PathfindingService.get_block_version(party.macro_coords)
	if not member.has("raid_path") or int(member.get("raid_block_version", -1)) != block_version:
		var plan := _plan_path(party.macro_coords, from, building)
		member["raid_block_version"] = block_version
		if plan.is_empty():
			member.erase("raid_path")
			member["raid_building"] = NO_BUILDING
			return
		member["raid_path"] = plan["path"]
		member["raid_goal"] = plan["goal"]
	var path: Array = member["raid_path"]
	while not path.is_empty() and from.distance_to(path[0]) <= PathfindingService.WAYPOINT_REACH_DISTANCE:
		path.pop_front()
	var goal: Vector2 = path[0] if not path.is_empty() else member.get("raid_goal", _approach_point(from, building))
	_advance_member(party, index, from, goal, path, step_length)


# Un passo di `party.members[index]` da `from` verso `goal` (primo waypoint di `path`, tolto se raggiunto). Breccia e
# macerie (2026-12-06, passo 2b — LiveMacroCell.rough_passages): si va piano; nella breccia (muro rovinato ancora in piedi,
# MovementTerrainService.BREACH_SPEED) si passa uno alla volta: se la microcella in cui si entrerebbe è di breccia e c'è
# già un compagno, si aspetta. Macerie e cancello aperto: tutti insieme.
static func _advance_member(party: VisitorParty, index: int, from: Vector2, goal: Vector2, path: Array, step_length: float) -> void:
	var member: Dictionary = party.members[index]
	var cell := PathfindingService.get_live_cell(party.macro_coords)
	var here := Vector2i(from.floor())
	if cell != null:
		step_length *= float(cell.rough_passages.get(here, 1.0))
	var to_goal := goal - from
	var reached := to_goal.length() <= step_length
	var next_pos := goal if reached else from + to_goal.normalized() * step_length
	var next_cell := Vector2i(next_pos.floor())
	if cell != null and next_cell != here and _is_breach_cell(cell, next_cell):
		for j in range(party.members.size()):
			if j != index and Vector2i((party.members[j].get("pos", party.position) as Vector2).floor()) == next_cell:
				return
	member["pos"] = next_pos
	if reached and not path.is_empty():
		path.pop_front()
	if to_goal.length() > 0.000001:
		member["face"] = to_goal.normalized()


static func _is_breach_cell(cell: LiveMacroCell, microcell: Vector2i) -> bool:
	return cell.rough_passages.has(microcell) 		and is_equal_approx(float(cell.rough_passages[microcell]), MovementTerrainService.BREACH_SPEED)


# Punto appena fuori dall'ingombro, dalla parte di chi arriva.
static func _approach_point(from: Vector2, building: Building) -> Vector2:
	var low := Vector2(building.micro_x, building.micro_y)
	var high := low + Vector2(BuildingFootprint.size_of(building))
	var closest := Vector2(clampf(from.x, low.x, high.x), clampf(from.y, low.y, high.y))
	var away := from - closest
	if away.length() < 0.000001:
		return closest
	return closest + away.normalized() * (RAID_REACH_DISTANCE * 0.5)


# Percorso fino a un punto accanto all'edificio: {"path": waypoint (centri di microcella), "goal": punto d'arrivo}.
# Il punto è quello appena fuori dall'ingombro dalla parte di chi arriva (_approach_point) se lì si arriva; altrimenti
# (2026-12-05) la microcella libera raggiungibile più vicina che stia a portata dell'edificio (RAID_REACH_DISTANCE).
# {} se l'edificio non si raggiunge. Senza griglia: dritti al punto d'avvicinamento, come prima.
static func _plan_path(macro_coords: Vector2i, from: Vector2, building: Building) -> Dictionary:
	var waypoints: Array = []
	var approach := _approach_point(from, building)
	var cell := PathfindingService.get_live_cell(macro_coords)
	if cell == null or cell.path_grid == null:
		return {"path": waypoints, "goal": approach}
	var start := Vector2i(from.floor())
	var goal_cell := Vector2i(approach.floor())
	var goal := approach
	if not PathfindingService._in_bounds(start):
		return {"path": waypoints, "goal": approach}
	if not PathfindingService._in_bounds(goal_cell) or PathfindingService.is_blocked(cell, goal_cell) or not PathfindingService.is_reachable(cell, start, goal_cell):
		goal_cell = PathfindingService.nearest_reachable_microcell(cell, start, goal_cell, func(microcell: Vector2i) -> bool:
			return _distance_to_building(Vector2(microcell) + Vector2(0.5, 0.5), building) <= RAID_REACH_DISTANCE * 0.9)
		if goal_cell == PathfindingService.NO_POCKET_EXIT:
			return {}
		goal = Vector2(goal_cell) + Vector2(0.5, 0.5)
	if start == goal_cell:
		return {"path": waypoints, "goal": goal}
	var cells := PathfindingService.find_path(cell, start, goal_cell)
	if cells.is_empty():
		return {}
	for i in range(1, cells.size() - 1):
		waypoints.append(Vector2(cells[i]) + Vector2(0.5, 0.5))
	return {"path": waypoints, "goal": goal}
