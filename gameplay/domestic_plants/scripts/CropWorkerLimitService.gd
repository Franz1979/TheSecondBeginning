class_name CropWorkerLimitService
extends RefCounted

# Al lavoro insieme in un terreno (2026-12-08, richiesta utente: senza limite mezzo villaggio andava al prato da fieno).
# Un limite unico per orto, campo o prato: conta chi ha un compito di coltivazione su un suo lotto (Semina, Mietitura,
# Rizollatura — CultivationJobProvider) e chi porta via un mucchio della coda che sta su un suo lotto (PileJobProvider,
# il raccolto lasciato dalla Mietitura). Raggiunto il limite, gli altri lotti e mucchi di quel terreno restano in coda
# bloccati ("Già N al lavoro qui"). Limite: Building.crop_worker_limit, o la regola generale GameData.stock_crop_workers.
# Stateless, conteggi rifatti dai compiti aperti.

const MIN_LIMIT := 1
const MAX_LIMIT := 99


static func limit(game_data: GameData, building: Building) -> int:
	if building != null and building.crop_worker_limit > 0:
		return building.crop_worker_limit
	return maxi(game_data.stock_crop_workers if game_data != null else 4, MIN_LIMIT)


# Chiave del mucchio (PileJobProvider.claim_key) di ogni lotto dei terreni coltivati -> il terreno (Building).
static func lot_pile_keys(world: World) -> Dictionary:
	var keys := {}
	if world == null:
		return keys
	for building in world.buildings:
		if not CultivationService.is_cultivated(building):
			continue
		var macro := Vector2i(building.macro_x, building.macro_y)
		for lot in CultivationService.lots(building):
			keys[PileJobProvider.claim_key(macro, lot.microcell)] = building
	return keys


# Terreno coltivato su un cui lotto sta il mucchio, null se nessuno.
static func building_of_pile(world: World, pile: GroundPile) -> Building:
	if world == null or pile == null:
		return null
	for building in world.buildings:
		if building.macro_x != pile.macro_coords.x or building.macro_y != pile.macro_coords.y \
				or not CultivationService.is_cultivated(building):
			continue
		if CultivationService.find_lot(building, pile.microcell) != null:
			return building
	return null


# Abitanti al lavoro per terreno: id -> quanti (ognuno contato una volta per terreno). `exclude` non conta.
static func busy_counts(ctx: GameContext, pile_keys: Dictionary, exclude: HumanIndividual = null) -> Dictionary:
	var counts := {}
	for member in ctx.individuals:
		if member == exclude:
			continue
		var seen := {}
		for task in JobWorkScanService.open_tasks(member):
			var building_id := -1
			if CultivationJobProvider.is_cultivation_task(task):
				building_id = int(task.context[CultivationService.CONTEXT_BUILDING_ID])
			elif PileJobProvider.is_board_pile_task(task):
				var field: Building = pile_keys.get(PileJobProvider.board_pile_task_claim_key(task))
				building_id = field.id if field != null else -1
			if building_id < 0 or seen.has(building_id):
				continue
			seen[building_id] = true
			counts[building_id] = int(counts.get(building_id, 0)) + 1
	return counts


# Motivo del blocco per un nuovo abitante su `building`, "" se c'è posto.
static func blocked_reason(game_data: GameData, building: Building, counts: Dictionary) -> String:
	var max_workers := limit(game_data, building)
	if int(counts.get(building.id, 0)) < max_workers:
		return ""
	return GameContext.tr_text("crop_workers_blocked").format({"count": max_workers})


# Controllo al momento della presa (la coda può assegnare più lavori prima di rifare l'elenco): conteggio dal vivo.
static func rejection(ctx: GameContext, worker: HumanIndividual, building: Building) -> String:
	if building == null:
		return ""
	return blocked_reason(ctx.game_data, building, busy_counts(ctx, lot_pile_keys(ctx.world), worker))
