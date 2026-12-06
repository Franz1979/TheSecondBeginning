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
		if bool(member.get("raid_done", true)):
			continue
		var building := _find_building(world, int(member.get("raid_building", NO_BUILDING)))
		if building == null or not _has_loot(building):
			building = _retarget(party, member, world)
			if building == null:
				member["raid_done"] = true
				continue
		var from: Vector2 = member.get("pos", party.position)
		if _distance_to_building(from, building) <= RAID_REACH_DISTANCE:
			member["loot"] = take_load(building, party.band_hunger)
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
const RAID_SIGHT_RADIUS: float = 22.0
# Urlo di panico di chi comincia a scappare (2026-12-04, richiesta utente — panic_scream_1, senza reazione del villaggio):
# GameScene, Callable(HumanIndividual). Una volta per persona, non quando sceglie di nuovo dove scappare.
static var panic_emitter: Callable = Callable()


static func danger_id(party: VisitorParty) -> int:
	return RAID_DANGER_ID_BASE - party.id


static func scare_villagers(party: VisitorParty, individuals: Array[HumanIndividual], world: World, game_data: GameData) -> void:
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
		var fleeing := DangerFleeService.is_fleeing_from(member, id)
		if fleeing and not DangerFleeService.needs_new_escape(member, id):
			continue
		if not fleeing and not member.carried_resources.is_empty():
			DebugLogging.print_event("[BAND] #%d %s molla a terra %s e scappa dai razziatori." % [member.id, member.name,
				str(member.carried_resources.keys())])
			member.stop()
		if DangerFleeService.start_flee(member, RAID_DANGER_PROFILE, id, nearest, no_safe_points, world, game_data, fleeing) 				and not fleeing and panic_emitter.is_valid():
			panic_emitter.call(member)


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
	return true


# Fine razzia: la banda si riunisce dov'è il grosso e fugge verso il bordo. Ritorna il bottino (nome -> quantità).
static func finish_raid(party: VisitorParty, world: World) -> Dictionary:
	var loot: Dictionary = {}
	var center := Vector2.ZERO
	for member in party.members:
		var carried: Dictionary = member.get("loot", {})
		for resource_name in carried:
			loot[resource_name] = int(loot.get(resource_name, 0)) + int(carried[resource_name])
		center += member.get("pos", party.position)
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
		or party.band_outcome == VisitorTypes.BandOutcome.REPELLED_BY_WALLS
	if attacked and BandVisitService.raid_emitter.is_valid():
		BandVisitService.raid_emitter.call(party)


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


# Versioni pubbliche per BandBreachService (2026-12-06).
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
