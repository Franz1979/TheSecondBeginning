class_name BandBreachService
extends RefCounted

# Varco nelle mura (2026-12-06, richiesta utente — filone militare, passo 2a). Stateless, funzioni statiche.
# Durante la razzia (BandRaidService), quando la banda ha preso ciò che raggiunge a piedi e dentro le mura resta del
# bottino che non raggiunge, e qualcuno è ancora a mani vuote, sceglie un VARCO: la via più rapida per entrare.
#
# Scelta (choose): un percorso dei pipottini su una griglia di prova in cui i pezzi di mura chiusi (palizzata, vallo,
# cancello chiuso: MicrocellObstacles.barrier_buildings) si possono attraversare a un costo = il tempo di lavoro per
# passarli, tradotto in microcelle di corsa (RUN_SPEED). Il cammino conta col suo tempo vero (il gioco cammina piano:
# ~16 microcelle al giorno di corsa), quindi un cancello aperto lontanissimo non batte un pezzo da rompere qui davanti.
# Cancelli aperti, brecce e macerie (Building.is_rough_passage) sono già attraversabili nella griglia vera: entrano nel
# confronto da soli, col loro peso. Lavoro per pezzo (work_hours):
#   - vallo: EARTHWORK_CLIMB_HOURS (si scavalca, non si rompe);
#   - cancello e palizzata: l'Integrità da togliere fino alla breccia (Building.DURABILITY_DAMAGED_RATIO) divisa per il
#     danno orario dei MAX_WORKERS uomini meglio attrezzati: DAMAGE_PER_MAN_HOUR × attrezzo × 100 / (100 + Difesa),
#     attrezzo = ascia 2, altre armi 1, mani nude 0,5.
# Il varco è il primo pezzo di mura lungo quel percorso (con due cinte, la prima; dopo averla passata si rifà la scelta).
#
# Posti (start): i MAX_WORKERS uomini meglio attrezzati attaccati al pezzo, dalla parte della banda; gli altri ad
# aspettare qualche passo dietro (WAIT_BACK_CELLS). Arrivati tutti: avviso rosso (BandVisitService.tick) e attesa.
# Pazienza (patience_days): PATIENCE_HOURS_BY_HUNGER × uomini / PATIENCE_REFERENCE_SIZE, da quando sono arrivati.
# Lavoro (passo 2b, step): chi lavora ed è al suo posto toglie Integrità al cancello o alla palizzata (stessa formula della
# stima) finché il pezzo diventa Danneggiato = breccia (BuildingMaintenanceService ricalcola i percorsi della cella entro
# un secondo); allora si è aperta una via e chi è a mani vuote riparte a razziare (resume_if_open), passando dalla breccia
# piano e uno alla volta (BandRaidService). Il vallo non si rompe: dopo EARTHWORK_CLIMB_HOURS dall'arrivo lo scavalcano
# uno alla volta, dritti sopra il vallo fino alla prima microcella libera dietro (INSIDE_X/Y); passati tutti, la razzia
# riprende da dentro. Vallo con la palizzata o il cancello attaccati = un'unica cinta (HAS_EARTHWORK: ore del vallo, poi
# si rompe il pezzo, poi si scavalca tutto); due pezzi da rompere diversi di fila: non gestito (CLIMBABLE falso, aspettano).
# Finita la pazienza la razzia finisce come sempre (l'esito "respinta dalle mura" è il 2c). Se nel frattempo si apre una
# via (cancello aperto, breccia per usura) chi è a mani vuote riparte a razziare (resume_if_open).
#
# Stato in VisitorParty.band_breach (salvato): BUILDING_ID, CELL, KIND, ARRIVED_DAY, NOTIFIED, GIVEN_UP, INSIDE_X/Y,
# CLIMBABLE, HAS_EARTHWORK, CROSSING, CLIMB_HOURS; nei membri "siege_post" (Vector2), "siege_arrived", "siege_worker", "siege_crossed".

const DAMAGE_PER_MAN_HOUR: float = 10.0
const TOOL_FACTOR_AXE: float = 2.0
const TOOL_FACTOR_WEAPON: float = 1.0
const TOOL_FACTOR_BARE_HANDS: float = 0.5
const AXE_WEAPONS: Array[String] = ["stone_axe"]
const MAX_WORKERS: int = 4
const EARTHWORK_TYPE := "earthwork"
const EARTHWORK_CLIMB_HOURS: float = 3.0
# Per VisitorTypes.BandHunger (FED, HUNGRY, DESPERATE); sconosciuta come HUNGRY.
const PATIENCE_HOURS_BY_HUNGER := [6.0, 12.0, 24.0]
const PATIENCE_REFERENCE_SIZE: float = 6.0
const HOURS_PER_DAY: float = 24.0
# Edifici col bottino dietro le mura provati come meta del percorso (i più vicini in linea d'aria).
const MAX_LOOT_GOALS: int = 3
# Quanto dietro il pezzo aspetta chi non lavora (microcelle lungo il percorso).
const WAIT_BACK_CELLS: int = 4
# Arrivato al posto: entro questa distanza.
const POST_REACH_DISTANCE: float = 0.2

const BUILDING_ID := "building_id"
const CELL_X := "cell_x"
const CELL_Y := "cell_y"
const KIND := "kind"
const ARRIVED_DAY := "arrived_day"
const NOTIFIED := "notified"
const GIVEN_UP := "given_up"
const INSIDE_X := "inside_x"
const INSIDE_Y := "inside_y"
const CLIMBABLE := "climbable"
const CROSSING := "crossing"
const CLIMB_HOURS := "climb_hours"
const HAS_EARTHWORK := "has_earthwork"
const DEADLINE_DAY := "deadline_day"
# Ogni caduto davanti al varco taglia questa parte della pazienza che resta (2026-12-06, passo 2c, richiesta utente).
const LOSS_PATIENCE_CUT: float = 0.25


static func run_speed() -> float:
	return VisitorService.MOVE_SPEED * BandRaidService.RAID_RUN_FACTOR


# Varco in corso (scelto, non abbandonato).
static func is_active(party: VisitorParty) -> bool:
	return not party.band_breach.is_empty() and not bool(party.band_breach.get(GIVEN_UP, false))


static func tool_factor(weapon: String) -> float:
	if weapon.is_empty():
		return TOOL_FACTOR_BARE_HANDS
	return TOOL_FACTOR_AXE if AXE_WEAPONS.has(weapon) else TOOL_FACTOR_WEAPON


# Indici dei membri dal meglio attrezzato in giù (a pari attrezzo, l'ordine della banda).
static func _members_by_tool(party: VisitorParty) -> Array[int]:
	var indices: Array[int] = []
	for i in range(party.members.size()):
		indices.append(i)
	indices.sort_custom(func(a: int, b: int) -> bool:
		var fa := tool_factor(String(party.members[a].get("weapon", "")))
		var fb := tool_factor(String(party.members[b].get("weapon", "")))
		return fa > fb if not is_equal_approx(fa, fb) else a < b)
	return indices


# Integrità tolta in un'ora dai MAX_WORKERS uomini meglio attrezzati a `building` (con la sua Difesa).
static func hourly_damage(party: VisitorParty, building: Building) -> float:
	var total := 0.0
	var ordered := _members_by_tool(party)
	for k in range(mini(MAX_WORKERS, ordered.size())):
		total += tool_factor(String(party.members[ordered[k]].get("weapon", "")))
	var defense := float(building.rules.defense) if building.rules != null else 0.0
	return total * DAMAGE_PER_MAN_HOUR * 100.0 / (100.0 + maxf(defense, 0.0))


# Ore di lavoro per passare `building` (pezzo di mura completo). INF = non si passa.
static func work_hours(party: VisitorParty, building: Building) -> float:
	if building == null or building.rules == null or not building.is_complete or building.is_demolished:
		return INF
	if building.building_type_name == EARTHWORK_TYPE:
		return EARTHWORK_CLIMB_HOURS
	var breach_at := Building.DURABILITY_DAMAGED_RATIO * float(building.rules.max_durability)
	var to_remove := maxf(building.current_durability - breach_at, 0.0)
	var damage := hourly_damage(party, building)
	if damage <= 0.0:
		return INF
	return to_remove / damage


# Pazienza in giorni: fame × uomini / PATIENCE_REFERENCE_SIZE.
static func patience_days(party: VisitorParty) -> float:
	var hunger := party.band_hunger if party.band_hunger >= 0 and party.band_hunger < PATIENCE_HOURS_BY_HUNGER.size() \
		else VisitorTypes.BandHunger.HUNGRY
	var hours := float(PATIENCE_HOURS_BY_HUNGER[hunger]) * float(party.members.size()) / PATIENCE_REFERENCE_SIZE
	return hours / HOURS_PER_DAY


# Giorno in cui finisce la pazienza al varco (DEADLINE_DAY, fissato all'arrivo di tutti; INF se non sono ancora arrivati).
static func deadline_day(party: VisitorParty) -> float:
	var arrived := float(party.band_breach.get(ARRIVED_DAY, -1.0))
	if arrived < 0.0:
		return INF
	return float(party.band_breach.get(DEADLINE_DAY, arrived + patience_days(party)))


# Un uomo della banda è caduto (2026-12-06, passo 2c, richiesta utente — da chiamare quando esisterà lo scontro, DOPO averlo
# tolto da party.members; `size_before` = quanti erano prima). Al varco la pazienza che resta si ricalcola sugli uomini
# rimasti e ogni caduto ne taglia LOSS_PATIENCE_CUT; persa metà della banda (rispetto a quando è arrivata), fuga subito.
static func register_loss(party: VisitorParty, now: float, size_before: int) -> void:
	party.band_losses += 1
	if not is_active(party) or float(party.band_breach.get(ARRIVED_DAY, -1.0)) < 0.0:
		return
	var left := maxf(deadline_day(party) - now, 0.0)
	left *= float(party.members.size()) / maxf(float(size_before), 1.0) * (1.0 - LOSS_PATIENCE_CUT)
	if party.band_losses * 2 >= party.members.size() + party.band_losses:
		left = 0.0
	party.band_breach[DEADLINE_DAY] = now + left
	if DebugLogging.ENABLED:
		print("[BAND] Banda #%d: un caduto al varco (%d in tutto), pazienza residua %.1f ore." % [party.id, party.band_losses,
			left * HOURS_PER_DAY])


# Punto della banda da cui si cerca il varco: il membro più vicino al grosso.
static func band_center(party: VisitorParty) -> Vector2:
	if party.members.is_empty():
		return party.position
	var center := Vector2.ZERO
	for member in party.members:
		center += member.get("pos", party.position)
	center /= float(party.members.size())
	var best: Vector2 = party.members[0].get("pos", party.position)
	for member in party.members:
		var pos: Vector2 = member.get("pos", party.position)
		if pos.distance_to(center) < best.distance_to(center):
			best = pos
	return best


# true se qualcuno della banda è ancora a mani vuote.
static func has_empty_hands(party: VisitorParty) -> bool:
	for member in party.members:
		if (member.get("loot", {}) as Dictionary).is_empty():
			return true
	return false


# Sceglie il varco: {"building": Building, "cell": Vector2i (microcella del pezzo), "path": Array[Vector2i] (percorso
# di prova fino al pezzo compreso)}. {} se non c'è bottino dietro le mura o nessun pezzo si passa.
static func choose(party: VisitorParty, world: World) -> Dictionary:
	var cell := PathfindingService.get_live_cell(party.macro_coords)
	if cell == null or cell.path_grid == null or cell.path_obstacles == null or world == null:
		return {}
	var start := Vector2i(band_center(party).floor())
	if PathfindingService.is_blocked(cell, start):
		return {}
	var goals := _goal_cells(party, world, cell, start)
	if goals.is_empty():
		return {}
	var by_id: Dictionary = {}
	for building in world.buildings:
		if building.macro_x == party.macro_coords.x and building.macro_y == party.macro_coords.y:
			by_id[building.id] = building
	var grid := _trial_grid(party, cell, by_id)
	var best_path: Array[Vector2i] = []
	var best_cost := INF
	for goal in goals:
		var path: Array[Vector2i] = grid.get_id_path(start, goal)
		if path.is_empty():
			continue
		var cost := 0.0
		for i in range(1, path.size()):
			cost += grid.get_point_weight_scale(path[i])
		if cost < best_cost:
			best_cost = cost
			best_path = path
	for i in range(best_path.size()):
		var microcell: Vector2i = best_path[i]
		if cell.path_obstacles.barrier_buildings.has(microcell) and i > 0:
			var building: Building = by_id.get(int(cell.path_obstacles.barrier_buildings[microcell]))
			if building == null:
				return {}
			# La cinta da passare: i pezzi di mura di fila lungo il percorso, fino alla prima microcella libera dietro
			# (INSIDE). Vallo + palizzata (o cancello) attaccati contano come un'unica cinta (2026-12-06, richiesta
			# utente): si lavora sul pezzo da rompere, ma prima ci vogliono le ore del vallo, e alla breccia la si
			# scavalca tutta (CROSSING). Due pezzi da rompere diversi di fila: non gestito (CLIMBABLE falso, aspettano).
			var inside := Vector2i(-1, -1)
			var has_earthwork := false
			var breakable: Building = null
			var breakable_cell := microcell
			var climbable := true
			for j in range(i, best_path.size()):
				var after: Vector2i = best_path[j]
				if not cell.path_obstacles.barrier_buildings.has(after):
					inside = after
					break
				var piece: Building = by_id.get(int(cell.path_obstacles.barrier_buildings[after]))
				if piece == null:
					climbable = false
				elif piece.building_type_name == EARTHWORK_TYPE:
					has_earthwork = true
				elif breakable == null:
					breakable = piece
					breakable_cell = after
				elif piece != breakable:
					climbable = false
			return {"building": breakable if breakable != null else building, "cell": breakable_cell, "first_cell": microcell,
				"path": best_path.slice(0, i + 1), "inside": inside, "has_earthwork": has_earthwork,
				"climbable": climbable and has_earthwork and inside.x >= 0}
	return {}


# Microcelle libere accanto agli edifici col bottino che la banda NON raggiunge (i MAX_LOOT_GOALS più vicini): la più
# vicina alla banda per ciascuno.
static func _goal_cells(party: VisitorParty, world: World, cell: LiveMacroCell, start: Vector2i) -> Array[Vector2i]:
	var buildings: Array = []
	for building in world.buildings:
		if building.macro_x != party.macro_coords.x or building.macro_y != party.macro_coords.y:
			continue
		if not BandRaidService.has_loot(building) or BandRaidService.building_reachable(cell, start, building):
			continue
		buildings.append(building)
	var from := Vector2(start) + Vector2(0.5, 0.5)
	buildings.sort_custom(func(a: Building, b: Building) -> bool:
		return BandRaidService.distance_to_building(from, a) < BandRaidService.distance_to_building(from, b))
	var goals: Array[Vector2i] = []
	for building in buildings:
		if goals.size() >= MAX_LOOT_GOALS:
			break
		var low := Vector2i(building.micro_x, building.micro_y)
		var size: Vector2i = BuildingFootprint.size_of(building)
		var best := Vector2i(-1, -1)
		for y in range(low.y - 1, low.y + size.y + 1):
			for x in range(low.x - 1, low.x + size.x + 1):
				if y != low.y - 1 and y != low.y + size.y and x != low.x - 1 and x != low.x + size.x:
					continue
				var ring := Vector2i(x, y)
				if not PathfindingService._in_bounds(ring) or PathfindingService.is_blocked(cell, ring):
					continue
				if best.x < 0 or Vector2(ring).distance_to(Vector2(start)) < Vector2(best).distance_to(Vector2(start)):
					best = ring
		if best.x >= 0:
			goals.append(best)
	return goals


# Griglia di prova: blocchi e pesi della griglia vera, ma i pezzi di mura chiusi si attraversano al costo del lavoro.
# Niente diagonali: così nessun percorso scivola tra due pezzi in diagonale senza passarne uno.
static func _trial_grid(party: VisitorParty, cell: LiveMacroCell, by_id: Dictionary) -> AStarGrid2D:
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, World.WIDTH, World.HEIGHT)
	grid.cell_size = Vector2.ONE
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	grid.default_estimate_scale = 0.0
	grid.update()
	var terrain := PathfindingService.terrain_weight()
	grid.fill_weight_scale_region(grid.region, terrain)
	var solid := cell.path_solid
	for index in range(solid.size()):
		if solid[index] == 1:
			grid.set_point_solid(Vector2i(index % World.WIDTH, index / World.WIDTH), true)
	for position in cell.path_weights.keys():
		grid.set_point_weight_scale(position, float(cell.path_weights[position]))
	var hours_by_building: Dictionary = {}
	for position in cell.path_obstacles.barrier_buildings.keys():
		var building_id := int(cell.path_obstacles.barrier_buildings[position])
		if not hours_by_building.has(building_id):
			hours_by_building[building_id] = work_hours(party, by_id.get(building_id))
		var hours: float = hours_by_building[building_id]
		if is_inf(hours) or not PathfindingService._in_bounds(position):
			continue
		grid.set_point_solid(position, false)
		grid.set_point_weight_scale(position, maxf(hours / HOURS_PER_DAY * run_speed() * terrain, terrain))
	return grid


# Sceglie il varco e manda gli uomini ai loro posti. false = niente varco (la razzia finisce come sempre).
static func start(party: VisitorParty, world: World) -> bool:
	if not has_empty_hands(party):
		return false
	var choice := choose(party, world)
	if choice.is_empty():
		return false
	var cell := PathfindingService.get_live_cell(party.macro_coords)
	var building: Building = choice["building"]
	var breach_cell: Vector2i = choice["cell"]
	var first_cell: Vector2i = choice["first_cell"]
	var path: Array = choice["path"]
	var approach: Vector2i = path[path.size() - 2]
	var start_cell := Vector2i(band_center(party).floor())
	# Posti di lavoro: microcelle libere raggiungibili attaccate al pezzo (8 vicini), la più vicina al percorso prima.
	var work_posts: Array[Vector2i] = [approach]
	var around: Array[Vector2i] = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var near := first_cell + Vector2i(dx, dy)
			if near == first_cell or near == approach or not PathfindingService._in_bounds(near):
				continue
			if PathfindingService.is_blocked(cell, near) or not PathfindingService.is_reachable(cell, start_cell, near):
				continue
			around.append(near)
	around.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Vector2(a).distance_to(Vector2(approach)) < Vector2(b).distance_to(Vector2(approach)))
	for near in around:
		if work_posts.size() >= MAX_WORKERS:
			break
		work_posts.append(near)
	# Chi aspetta: attorno a un punto WAIT_BACK_CELLS dietro il posto d'avvicinamento, lungo il percorso.
	var wait_center: Vector2i = path[maxi(path.size() - 2 - WAIT_BACK_CELLS, 0)]
	var ordered := _members_by_tool(party)
	var waiters := maxi(ordered.size() - work_posts.size(), 0)
	var used: Dictionary = {}
	for post in work_posts:
		used[post] = true
	var wait_posts := _free_cells_near(cell, start_cell, wait_center, waiters, used)
	for k in range(ordered.size()):
		var member: Dictionary = party.members[ordered[k]]
		var post_cell: Vector2i
		if k < work_posts.size():
			post_cell = work_posts[k]
		elif k - work_posts.size() < wait_posts.size():
			post_cell = wait_posts[k - work_posts.size()]
		else:
			post_cell = wait_center
		member["siege_post"] = Vector2(post_cell) + Vector2(0.5, 0.5)
		member["siege_arrived"] = false
		member["siege_worker"] = k < work_posts.size()
		member.erase("raid_path")
	party.band_breach = {
		BUILDING_ID: building.id,
		CELL_X: breach_cell.x,
		CELL_Y: breach_cell.y,
		KIND: building.building_type_name,
		ARRIVED_DAY: -1.0,
		NOTIFIED: false,
		GIVEN_UP: false,
		INSIDE_X: (choice["inside"] as Vector2i).x,
		INSIDE_Y: (choice["inside"] as Vector2i).y,
		CLIMBABLE: bool(choice["climbable"]),
		HAS_EARTHWORK: bool(choice["has_earthwork"]),
		CROSSING: false,
	}
	if DebugLogging.ENABLED:
		print("[BAND] Banda #%d: VARCO su %s #%d (microcella %s), lavoro stimato %.1f ore, %d al lavoro, pazienza %.1f ore." % [
			party.id, building.building_type_name, building.id, str(breach_cell), work_hours(party, building),
			mini(work_posts.size(), ordered.size()), patience_days(party) * HOURS_PER_DAY])
		if bool(choice["has_earthwork"]) and building.building_type_name != EARTHWORK_TYPE:
			print("[BAND] Banda #%d: cinta con il vallo attaccato, +%.0f ore per il vallo." % [party.id, EARTHWORK_CLIMB_HOURS])
	return true


# Fino a `count` microcelle libere, raggiungibili da `from`, attorno a `center` (anelli quadrati crescenti), escluse
# quelle in `used` (che si aggiorna).
static func _free_cells_near(cell: LiveMacroCell, from: Vector2i, center: Vector2i, count: int, used: Dictionary) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var radius := 0
	while result.size() < count and radius <= 6:
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius or result.size() >= count:
					continue
				var candidate := center + Vector2i(dx, dy)
				if used.has(candidate) or not PathfindingService._in_bounds(candidate):
					continue
				if PathfindingService.is_blocked(cell, candidate) or not PathfindingService.is_reachable(cell, from, candidate):
					continue
				used[candidate] = true
				result.append(candidate)
		radius += 1
	return result


# Un fotogramma (fase RAIDING con il varco in corso): ognuno corre al suo posto; chi lavora ed è arrivato rompe il pezzo
# (cancello, palizzata); al vallo, passate EARTHWORK_CLIMB_HOURS dall'arrivo di tutti, lo scavalcano uno alla volta.
static func step(party: VisitorParty, game_delta: float, world: World) -> void:
	var step_length := VisitorService.MOVE_SPEED * game_delta * BandRaidService.RAID_RUN_FACTOR
	if bool(party.band_breach.get(CROSSING, false)):
		_step_crossing(party, step_length)
		return
	var target := breach_target(party)
	var working := 0.0
	for i in range(party.members.size()):
		var member: Dictionary = party.members[i]
		if not member.has("siege_post"):
			continue
		if bool(member.get("siege_arrived", false)):
			if bool(member.get("siege_worker", false)):
				working += tool_factor(String(member.get("weapon", "")))
			continue
		var post: Vector2 = member["siege_post"]
		if BandRaidService.run_to_point(party, i, post, step_length):
			member["siege_arrived"] = true
			member.erase("raid_path")
			member["face"] = (target - post).normalized() if target.distance_to(post) > 0.000001 else member.get("face", Vector2.RIGHT)
	var building := _breach_building(party, world)
	if building == null:
		# Il pezzo non c'è più (demolito, sostituito): si rifà la scelta (BandVisitService.tick).
		clear(party)
		return
	if String(party.band_breach.get(KIND, "")) == EARTHWORK_TYPE:
		# Ore di lavoro al vallo, contate da quando sono arrivati tutti (CLIMB_HOURS, salvate).
		if float(party.band_breach.get(ARRIVED_DAY, -1.0)) < 0.0 or not bool(party.band_breach.get(CLIMBABLE, false)):
			return
		var climbed := float(party.band_breach.get(CLIMB_HOURS, 0.0)) + game_delta * HOURS_PER_DAY
		party.band_breach[CLIMB_HOURS] = climbed
		if climbed >= EARTHWORK_CLIMB_HOURS:
			party.band_breach[CROSSING] = true
			if DebugLogging.ENABLED:
				print("[BAND] Banda #%d: scavalca il vallo #%d, uno alla volta." % [party.id, building.id])
		return
	# Vallo con la palizzata (o il cancello) attaccata (unica cinta): prima le ore del vallo, poi si rompe il pezzo; alla
	# breccia la cinta si scavalca tutta, uno alla volta (il vallo blocca ancora la via).
	var with_earthwork := bool(party.band_breach.get(HAS_EARTHWORK, false))
	if with_earthwork:
		if float(party.band_breach.get(ARRIVED_DAY, -1.0)) < 0.0:
			return
		var climb := float(party.band_breach.get(CLIMB_HOURS, 0.0))
		if climb < EARTHWORK_CLIMB_HOURS:
			party.band_breach[CLIMB_HOURS] = climb + game_delta * HOURS_PER_DAY
			return
		if building.is_damaged():
			if bool(party.band_breach.get(CLIMBABLE, false)):
				party.band_breach[CROSSING] = true
				if DebugLogging.ENABLED:
					print("[BAND] Banda #%d: breccia nella cinta col vallo, la scavalca uno alla volta." % party.id)
			return
	if working <= 0.0 or building.is_damaged():
		return
	var defense := float(building.rules.defense) if building.rules != null else 0.0
	var damage := working * DAMAGE_PER_MAN_HOUR * 100.0 / (100.0 + maxf(defense, 0.0)) * game_delta * HOURS_PER_DAY
	building.current_durability = maxf(building.current_durability - damage, 0.0)
	if building.is_damaged() and DebugLogging.ENABLED:
		print("[BAND] Banda #%d: BRECCIA in %s #%d (Integrità %.0f)." % [party.id, building.building_type_name, building.id,
			building.current_durability])


static func _breach_building(party: VisitorParty, world: World) -> Building:
	if world == null:
		return null
	var building_id := int(party.band_breach.get(BUILDING_ID, -1))
	for building in world.buildings:
		if building.id == building_id:
			return building if not building.is_demolished else null
	return null


# Scavalcare il vallo uno alla volta: il primo che non è ancora passato va dritto sopra il vallo fino alla microcella
# libera dietro, piano (MovementTerrainService.BREACH_SPEED); gli altri aspettano. Passati tutti: finisce il varco e chi
# è a mani vuote riparte a razziare da dentro.
static func _step_crossing(party: VisitorParty, step_length: float) -> void:
	var over := breach_target(party)
	var inside := Vector2(int(party.band_breach.get(INSIDE_X, 0)), int(party.band_breach.get(INSIDE_Y, 0))) + Vector2(0.5, 0.5)
	for i in range(party.members.size()):
		var member: Dictionary = party.members[i]
		if bool(member.get("siege_crossed", false)):
			continue
		var from: Vector2 = member.get("pos", party.position)
		# Prima fino al pezzo (dal suo posto, che può essere qualche passo indietro), poi sopra e giù dall'altra parte.
		var on_top := bool(member.get("siege_on_top", false))
		var goal := inside if on_top else over
		var length := step_length * (MovementTerrainService.BREACH_SPEED if on_top or from.distance_to(over) <= 1.5 else 1.0)
		var to_goal := goal - from
		if to_goal.length() <= length:
			member["pos"] = goal
			if on_top:
				member["siege_crossed"] = true
			else:
				member["siege_on_top"] = true
		else:
			member["pos"] = from + to_goal.normalized() * length
		if to_goal.length() > 0.000001:
			member["face"] = to_goal.normalized()
		return
	if DebugLogging.ENABLED:
		print("[BAND] Banda #%d: tutti oltre il vallo, riprende la razzia." % party.id)
	clear(party)
	for member in party.members:
		if (member.get("loot", {}) as Dictionary).is_empty():
			member["raid_done"] = false
			member["raid_building"] = BandRaidService.NO_BUILDING


# Centro della microcella del varco.
static func breach_target(party: VisitorParty) -> Vector2:
	return Vector2(int(party.band_breach.get(CELL_X, 0)), int(party.band_breach.get(CELL_Y, 0))) + Vector2(0.5, 0.5)


static func all_arrived(party: VisitorParty) -> bool:
	for member in party.members:
		if member.has("siege_post") and not bool(member.get("siege_arrived", false)):
			return false
	return true


# Si è aperta una via (cancello aperto, breccia per usura): chi è a mani vuote riparte a razziare. true se è successo.
static func resume_if_open(party: VisitorParty, world: World) -> bool:
	if bool(party.band_breach.get(CROSSING, false)):
		return false
	var targets := BandRaidService.lootable_buildings(world, party.macro_coords, band_center(party))
	if targets.is_empty():
		return false
	clear(party)
	for member in party.members:
		if (member.get("loot", {}) as Dictionary).is_empty():
			member["raid_done"] = false
			member["raid_building"] = BandRaidService.NO_BUILDING
			member.erase("raid_path")
	if DebugLogging.ENABLED:
		print("[BAND] Banda #%d: si è aperta una via, riprende la razzia." % party.id)
	return true


# Toglie il varco e i posti dai membri.
static func clear(party: VisitorParty) -> void:
	party.band_breach = {}
	for member in party.members:
		member.erase("siege_post")
		member.erase("siege_arrived")
		member.erase("siege_worker")
		member.erase("siege_crossed")
		member.erase("siege_on_top")
		member.erase("raid_path")


# Chiave di traduzione dell'avviso d'arrivo al varco per il tipo di pezzo.
static func notification_key(party: VisitorParty) -> String:
	match String(party.band_breach.get(KIND, "")):
		EARTHWORK_TYPE:
			return "notification_band_breach_earthwork"
		"gate":
			return "notification_band_breach_gate"
		"stream_barrier":
			return "notification_band_breach_stream_barrier"
	return "notification_band_breach_palisade"
