class_name JobChainService
extends RefCounted

# Stesso lavoro di fila (2026-11-30, richiesta utente — JobBoardService.try_chain_same_kind): quali lavori della lista
# può prendere subito chi si è appena liberato, senza riporre travois e attrezzi e senza passare dal cerchio.
#   1. Travois: chi lo traina prende un lavoro di qualsiasi tipo che lo vuole (job_wants_towing), anche se deve prendere
#      un attrezzo in più. Se non ce n'è nessuno, nessuna catena: lo ripone come prima.
#   2. Tutti gli altri: un lavoro dello stesso tipo dell'ultimo preso, se non serve prendere niente oppure se usa almeno
#      un attrezzo che ha già addosso (tiene quello, prende solo quello che manca). Mai se dovrebbe andare a prendere
#      attrezzi senza averne in mano nessuno che il lavoro usa.
# Le due domande sui lavori (attrezzi e travois) usano le stesse funzioni dell'assegnazione, così restano allineate:
# job_tool_categories le stesse categorie che ogni assegnazione passa a ToolFetchService.plan_fetch, e le tre regole del
# travois (zone, trasporti, cantieri) vivono qui e sono chiamate anche da ZoneOrderCommandService,
# TransportCommandService e BuildingCommandService. Senza stato.

const MODE_TOWING := "travois"
const MODE_SAME_KIND := "stesso tipo"


# --- Travois: le tre regole, usate anche all'assegnazione ---

# Ordine di zona: serie di più viaggi, caccia e pesca escluse (si insegue la preda, il pescato torna nello zaino).
static func zone_order_wants_towing(order_type: String, count: int) -> bool:
	return order_type != DrawerOrderService.TYPE_HUNT and order_type != DrawerOrderService.TYPE_FISH and count > 1


# Trasporto del cassetto: il riempimento delle giare sempre; gli altri se il carico supera lo zaino.
static func transport_order_wants_towing(worker: HumanIndividual, order: Dictionary, resource_name: String, quantity: int) -> bool:
	if order.has(WaterShelterStockService.WATER_TARGET_KEY):
		return true
	return ToolFetchService.needs_towing_for(worker, resource_name, quantity)


# Cantiere: materiali mancanti per più di un carico (BuildingCommandService.site_needs_towing).
static func site_wants_towing(worker: HumanIndividual, building: Building) -> bool:
	return BuildingCommandService.site_needs_towing(worker, building)


# Un lavoro della lista che userebbe il travois (le stesse tre regole).
static func job_wants_towing(worker: HumanIndividual, job: Dictionary) -> bool:
	var provider_name := String((job.get("provider", {}) as Dictionary).get("name", ""))
	match provider_name:
		"building":
			var kind := String(job.get("kind", ""))
			return (kind == "build" or kind == "upgrade") and job.get("target") is Building \
				and site_wants_towing(worker, job["target"])
		"drawer_order":
			var order: Dictionary = job.get("order", {})
			var order_type := String(order.get("type", ""))
			if DrawerOrderService.is_zone_order_type(order_type):
				return zone_order_wants_towing(order_type, int(order.get("count", 1)))
			if order_type == DrawerOrderService.TYPE_TRANSPORT:
				return transport_order_wants_towing(worker, order, String(order.get("resource", "")), int(order.get("quantity", 0)))
	return false


# --- Attrezzi: le categorie che l'assegnazione del lavoro passa a plan_fetch ---

static func job_tool_categories(ctx: GameContext, worker: HumanIndividual, job: Dictionary) -> Array:
	var provider_name := String((job.get("provider", {}) as Dictionary).get("name", ""))
	var target: Variant = job.get("target")
	match provider_name:
		"building":
			var kind := String(job.get("kind", ""))
			if (kind == "build" or kind == "upgrade") and target is Building:
				return BuildingJobProvider.construction_tool_categories(target)
		"site_cut", "clear_cut":
			return ClearOrderService.TOOL_CATEGORIES if provider_name == "clear_cut" else SiteCutService.TOOL_CATEGORIES
		"clear_quarry":
			return ClearOrderService.ROCK_TOOL_CATEGORIES
		"butcher", "slaughter":
			return CarcassJobProvider.TOOL_CATEGORIES
		"produce":
			if target is Building:
				return BuildingToolkitService.filter_uncovered(target, ToolFetchService.recipe_tool_categories(String(job.get("recipe", ""))))
		"drawer_order":
			var order: Dictionary = job.get("order", {})
			var order_type := String(order.get("type", ""))
			if order_type == DrawerOrderService.TYPE_PRODUCE:
				var recipe_tools := ToolFetchService.recipe_tool_categories(String(job.get("recipe", order.get("recipe", ""))))
				return BuildingToolkitService.filter_uncovered(target, recipe_tools) if target is Building else recipe_tools
			if DrawerOrderService.is_zone_order_type(order_type):
				return DrawerOrderService.tool_categories(order_type)
		"trap":
			return TrapJobProvider.job_tool_categories(job)
		"cultivate":
			if target is Building:
				return CultivationJobProvider.worker_tools(ctx, target, String(job.get("job_type", "")), worker)
		"lead_animal":
			if int(job.get("led_id", -1)) < 0:
				return LeadAnimalJobProvider.tool_categories()
	return []


# --- La scelta della catena ---

# true se `job` va bene per la catena di `worker` nel modo `mode` (`kind` = tipo dell'ultimo lavoro, per MODE_SAME_KIND).
# `stats` (facoltativo) conta i lavori dello stesso tipo scartati per gli attrezzi, per il log.
static func accepts(ctx: GameContext, worker: HumanIndividual, job: Dictionary, mode: String, kind: String, stats: Dictionary) -> bool:
	var job_kind := JobBoardService.priority_kind(String(job.get("kind", "")))
	if JobBoardService.CHAIN_EXCLUDED_KINDS.has(job_kind):
		return false
	if mode == MODE_TOWING:
		return job_wants_towing(worker, job)
	if job_kind != kind:
		return false
	var categories := job_tool_categories(ctx, worker, job)
	if categories.is_empty() or ToolFetchService.plan_fetch(ctx.world, worker, categories).is_empty():
		return true
	# Deve prendere qualcosa: va bene solo se almeno un attrezzo che il lavoro usa ce l'ha già addosso.
	if ToolFetchService.member_missing_categories(worker, categories).size() < categories.size():
		return true
	stats["no_tools"] = int(stats.get("no_tools", 0)) + 1
	return false
