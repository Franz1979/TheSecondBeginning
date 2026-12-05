class_name DrawerOrderTargetService
extends RefCounted

# Bersaglio scelto dall'ordine (2026-10-23, richiesta utente — scatti della coda e del coordinatore): per gli ordini di
# taglio ed estrazione del cassetto, zona e pianta/roccia le sceglie L'ORDINE, una volta, vicino al punto di assegnazione
# (scelta dell'utente), e se le tiene finché valgono. Prima si sceglievano per ogni pipottino a ogni domanda
# (DrawerOrderJobProvider.pick_zone_target), con un giro su tutte le piante della macrocella ogni volta. Il pipottino ora
# controlla solo di arrivarci (reach_target della voce) e alla presa riceve quel bersaglio; dalla presa in poi lo prenota
# la sua CutAction/QuarryAction e l'ordine lo lascia (clear_target).
# Caccia (2026-10-24, assegnatore fase 3 — le prede di ogni zona contate per ogni pipottino all'arrivo): la zona la
# sceglie l'ordine dal punto (HuntZoneService.choose_work_area_from); valida finché la zona c'è, ha la caccia e la sua
# macrocella è viva (le prede si cercano pattugliando, come prima); raggiungibilità come prima (sempre sì).
# Raccolta (2026-10-24, assegnatore fase 3 — scatti all'arrivo al punto: HaulZoneService.choose_work_area per ogni
# pipottino, cella per cella con la raggiungibilità sua): la zona la sceglie l'ordine dal punto di assegnazione
# (HaulZoneService.choose_work_area_from), con una cella che ha roba solo per reach_target; niente prenotazione (la
# raccolta non prenota), chi prende lo stesso ordine va nella stessa zona e la raccolta ricontrolla sul posto.
#
# Campi sull'ordine (solo interi, salvati così come sono — GameSaveService/GameLoadService non cambiano):
#   "target_area_id": zona scelta (= zone_id se fissata); "target_macro_x"/"target_macro_y": macrocella; "target_x"/
#   "target_y": microcella (raccolta: una cella con roba); solo taglio: "target_z" (indice dell'individuo) e "target_object_type". Assenti = nessun
#   bersaglio (ordini nuovi, salvataggi precedenti): lo sceglie ensure_target.
# Stateless; solo una memoria non salvata dei tentativi falliti, per non rifare la ricerca a ogni giro della coda.

const TARGET_KEYS: Array[String] = [
	"target_area_id", "target_macro_x", "target_macro_y", "target_x", "target_y", "target_z", "target_object_type",
]
# Senza bersaglio trovato, si riprova dopo RETRY_MSEC (ms reali), poi un'attesa doppia a ogni fallimento fino a
# RETRY_MAX_MSEC (2026-12-05, "bersaglio gather: nuova scelta" da 12-31 ms ogni 2 s per un ordine che non trova niente).
# Si torna a RETRY_MSEC quando un bersaglio si trova o cambia la zona dell'ordine.
const RETRY_MSEC := 2000
const RETRY_MAX_MSEC := 30000
# id ordine -> {"until": Time.get_ticks_msec() oltre il quale riprovare, "delay": attesa usata, "zone": zone_id di allora}
static var _retry_after: Dictionary = {}


static func uses_order_target(order_type: String) -> bool:
	return order_type == DrawerOrderService.TYPE_CUT or order_type == DrawerOrderService.TYPE_QUARRY 		or order_type == DrawerOrderService.TYPE_GATHER or order_type == DrawerOrderService.TYPE_HUNT \
		or order_type == DrawerOrderService.TYPE_FISH or order_type == DrawerOrderService.TYPE_MOW


static func has_target(order: Dictionary) -> bool:
	return order.has("target_area_id")


static func clear_target(order: Dictionary) -> void:
	for key in TARGET_KEYS:
		order.erase(key)


# L'ordine ha un bersaglio valido (tenuto o appena scelto). Solo ordini di taglio/estrazione non presi.
static func ensure_target(ctx: GameContext, order: Dictionary) -> bool:
	var order_type := String(order.get("type", ""))
	if ctx == null or ctx.game_data == null or ctx.world == null or not uses_order_target(order_type):
		return false
	var reserved := _reserved_for(ctx, order, order_type)
	# Tempi (2026-10-25, picchi di "ordine:gather"): "bersaglio <tipo>: controllo" (cella tenuta, o un'altra della zona)
	# e "bersaglio <tipo>: nuova scelta" (zona e bersaglio da capo).
	var timing := JobBoardTimingService.is_enabled()
	var started := JobBoardTimingService.now() if timing else 0
	if has_target(order):
		var valid := _is_target_valid(ctx, order, order_type, reserved)
		if timing:
			JobBoardTimingService.add("bersaglio %s: controllo" % order_type, started)
		if valid:
			return true
		clear_target(order)
	var order_id := int(order.get("id", -1))
	var zone_id := int(order.get("zone_id", -1))
	var retry: Dictionary = _retry_after.get(order_id, {})
	if not retry.is_empty() and int(retry["zone"]) != zone_id:
		retry = {}
		_retry_after.erase(order_id)
	if not retry.is_empty() and Time.get_ticks_msec() < int(retry["until"]):
		return false
	started = JobBoardTimingService.now() if timing else 0
	var chosen := _choose_target(ctx, order, order_type, reserved)
	if timing:
		JobBoardTimingService.add("bersaglio %s: nuova scelta" % order_type, started)
	if timing: # TEMPORANEO misura bacheca: la scelta riesce o no
		JobBoardTimingService.count("bersaglio %s: %s" % [order_type, "trovato" if chosen else "non trovato"])
	if chosen:
		_retry_after.erase(order_id)
		return true
	if _retry_after.size() > 256:
		_retry_after.clear()
	var delay := RETRY_MSEC if retry.is_empty() else mini(int(retry["delay"]) * 2, RETRY_MAX_MSEC)
	_retry_after[order_id] = {"until": Time.get_ticks_msec() + delay, "delay": delay, "zone": zone_id}
	return false


# {"area": WorkArea, "plant": {...}} o {"area": WorkArea, "rock": {"macro_coords", "position"}}, la stessa forma di
# DrawerOrderJobProvider.pick_zone_target; {} senza bersaglio.
static func get_pick(ctx: GameContext, order: Dictionary) -> Dictionary:
	if not has_target(order):
		return {}
	var area: WorkArea = WorkAreaService.find_by_id(ctx.game_data, int(order["target_area_id"]))
	if area == null:
		return {}
	if String(order.get("type", "")) == DrawerOrderService.TYPE_GATHER or String(order.get("type", "")) == DrawerOrderService.TYPE_HUNT:
		return {"area": area}
	var macro := _target_macro(order)
	var cell := Vector2i(int(order.get("target_x", 0)), int(order.get("target_y", 0)))
	# Falcia (2026-11-29): come l'estrazione, la microcella d'erba al posto della roccia.
	if DrawerOrderService.is_extraction_type(String(order.get("type", ""))):
		return {"area": area, "rock": {"macro_coords": macro, "position": cell}}
	if String(order.get("type", "")) == DrawerOrderService.TYPE_FISH:
		return {"area": area, "spot": {"macro_coords": macro, "position": cell}}
	var object_type := int(order.get("target_object_type", GameTypes.WorldObjectType.TREE)) as GameTypes.WorldObjectType
	var individual_key := Vector3i(cell.x, cell.y, int(order.get("target_z", 0)))
	var macro_state: MacroCellState = ctx.world.get_cell_state_at(macro.x, macro.y)
	return {"area": area, "plant": {
		"macro_coords": macro, "object_type": object_type, "individual_key": individual_key,
		"subtype": PlantCutService.get_subtype_name(macro_state, object_type, individual_key),
	}}


# Bersaglio per il controllo di raggiungibilità della voce (JobBoardService.find_takeable_jobs, reach_target); senza
# bersaglio quello di sempre (macrocella -1 = sempre raggiungibile).
static func reach_target(order: Dictionary) -> Dictionary:
	# Pesca (2026-10-31): il punto è nell'acqua e la riva si sceglie alla presa; raggiungibilità come la caccia (sempre sì,
	# list_available_spots ha già chiesto una riva raggiungibile).
	if not has_target(order) or String(order.get("type", "")) == DrawerOrderService.TYPE_HUNT \
			or String(order.get("type", "")) == DrawerOrderService.TYPE_FISH:
		return {"macro_x": -1, "macro_y": -1, "micro_x": 0, "micro_y": 0}
	return {
		"macro_x": int(order["target_macro_x"]), "macro_y": int(order["target_macro_y"]),
		"micro_x": int(order["target_x"]), "micro_y": int(order["target_y"]),
	}


# Parte della chiave di prova (DrawerOrderJobProvider.probe_key): ordini con bersagli diversi non condividono l'idoneità.
static func target_signature(order: Dictionary) -> String:
	if not has_target(order):
		return "-"
	return "%d,%d,%d,%d,%d,%d" % [
		int(order["target_area_id"]), int(order["target_macro_x"]), int(order["target_macro_y"]),
		int(order["target_x"]), int(order["target_y"]), int(order.get("target_z", 0)),
	]


# --- Interni ---

static func _target_macro(order: Dictionary) -> Vector2i:
	return Vector2i(int(order.get("target_macro_x", 0)), int(order.get("target_macro_y", 0)))


static func _target_key(order: Dictionary, order_type: String) -> String:
	var macro := _target_macro(order)
	var cell := Vector2i(int(order.get("target_x", 0)), int(order.get("target_y", 0)))
	if DrawerOrderService.is_extraction_type(order_type):
		return QuarryZoneService.rock_reservation_key(macro, cell)
	if order_type == DrawerOrderService.TYPE_FISH:
		return FishZoneService.spot_reservation_key(macro, cell)
	return CutZoneService.plant_reservation_key(macro, int(order.get("target_object_type", 0)), Vector3i(cell.x, cell.y, int(order.get("target_z", 0))))


# Prenotati per questo ordine: le piante/rocce nelle task di tutti più i bersagli degli altri ordini dello stesso tipo.
static func _reserved_for(ctx: GameContext, order: Dictionary, order_type: String) -> Dictionary:
	if order_type == DrawerOrderService.TYPE_GATHER or order_type == DrawerOrderService.TYPE_HUNT:
		return {}
	var reserved: Dictionary = DrawerOrderService.zone_reserved(ctx.individuals, order_type).duplicate()
	for other in ctx.game_data.drawer_orders:
		if other == order or String(other.get("type", "")) != order_type or not has_target(other):
			continue
		reserved[_target_key(other, order_type)] = true
	return reserved


static func _is_target_valid(ctx: GameContext, order: Dictionary, order_type: String, reserved: Dictionary) -> bool:
	var area: WorkArea = WorkAreaService.find_by_id(ctx.game_data, int(order["target_area_id"]))
	if area == null or not DrawerOrderService.zone_areas(ctx.game_data, order_type).has(area):
		return false
	var zone_id := int(order.get("zone_id", -1))
	if zone_id >= 0 and zone_id != area.id:
		return false
	var macro := _target_macro(order)
	if macro != area.macro_coords or not ctx.live_cells.has(macro):
		return false
	var cell := Vector2i(int(order.get("target_x", 0)), int(order.get("target_y", 0)))
	if order_type == DrawerOrderService.TYPE_HUNT:
		return true
	if order_type == DrawerOrderService.TYPE_GATHER:
		return _refresh_gather_cell(ctx, order, area, cell)
	if not area.rect.has_point(cell) or reserved.has(_target_key(order, order_type)):
		return false
	var macro_state: MacroCellState = ctx.world.get_cell_state_at(macro.x, macro.y)
	if macro_state == null:
		return false
	if DrawerOrderService.is_extraction_type(order_type):
		var source := DrawerOrderService.order_source(order)
		if source == ExtractionSourceService.SOURCE_CLAY and QuarryZoneService.is_under_building(macro, cell):
			return false
		return QuarryZoneService.area_accepts_source(area, source) and ExtractionSourceService.get_remaining(source, macro_state, cell) > 0
	if order_type == DrawerOrderService.TYPE_FISH:
		var live_cell: LiveMacroCell = ctx.live_cells.get(macro)
		return live_cell != null and live_cell.stream_positions.has(cell) and not FishZoneService.bank_cells(live_cell, cell).is_empty() \
			and StreamFishService.get_fish(macro_state, live_cell.stream_positions, macro.x, macro.y, cell, ctx.game_data.get_absolute_day()) > 0
	var object_type := int(order.get("target_object_type", -1)) as GameTypes.WorldObjectType
	var individual_key := Vector3i(cell.x, cell.y, int(order.get("target_z", 0)))
	if not PlantCutService.is_individual_alive(macro_state, object_type, individual_key):
		return false
	var subtype_name := PlantCutService.get_subtype_name(macro_state, object_type, individual_key)
	if not CutZoneService.work_area_accepts_plant(area, object_type, subtype_name):
		return false
	var yield_resource := DrawerOrderService.order_cut_yield(order)
	return yield_resource == "" or CutZoneService.plant_yields(object_type, subtype_name, yield_resource)


# Origine della scelta: il punto di assegnazione valido più vicino a `near` (locale a `near_macro`); senza punti, `near`.
# {"macro": Vector2i, "position": Vector2}.
static func _origin(ctx: GameContext, near_macro: Vector2i, near: Vector2) -> Dictionary:
	var best: Dictionary = {"macro": near_macro, "position": near}
	var best_distance := INF
	for building in ctx.world.buildings:
		if not CoordinatorService.is_valid_point(building):
			continue
		var position := SpatialSelectionService._position_relative_to(building, near_macro) + Vector2(0.5, 0.5)
		var distance := position.distance_to(near)
		if distance < best_distance:
			best_distance = distance
			best = {"macro": Vector2i(building.macro_x, building.macro_y), "position": Vector2(building.micro_x, building.micro_y) + Vector2(0.5, 0.5)}
	return best


static func _choose_target(ctx: GameContext, order: Dictionary, order_type: String, reserved: Dictionary) -> bool:
	var zone_id := int(order.get("zone_id", -1))
	var area: WorkArea = null
	var origin: Dictionary
	var timing := JobBoardTimingService.is_enabled() # TEMPORANEO misura bacheca: zona e bersaglio
	var started := JobBoardTimingService.now() if timing else 0
	if zone_id >= 0:
		area = WorkAreaService.find_by_id(ctx.game_data, zone_id)
		if area == null or not DrawerOrderService.zone_areas(ctx.game_data, order_type).has(area):
			return false
		origin = _origin(ctx, area.macro_coords, Vector2(area.rect.position) + Vector2(area.rect.size) * 0.5)
	else:
		# Zona automatica: origine = il punto di assegnazione (il primo valido; senza punti nessuna scelta automatica,
		# come la coda, che senza punti non è attiva).
		origin = _first_point_origin(ctx)
		if origin.is_empty():
			return false
		if order_type == DrawerOrderService.TYPE_HUNT:
			area = HuntZoneService.choose_work_area_from(ctx.game_data, ctx.live_cells, origin["macro"], origin["position"])
		elif order_type == DrawerOrderService.TYPE_GATHER:
			area = HaulZoneService.choose_work_area_from(
				ctx.game_data, ctx.world, ctx.live_cells, origin["macro"], origin["position"],
				int(order.get("criterion_kind", PickUpAction.CriterionKind.ALL)), int(order.get("criterion_category", -1)),
				String(order.get("resource_name", ""))
			)
		elif order_type == DrawerOrderService.TYPE_FISH:
			area = FishZoneService.choose_work_area_from(ctx.game_data, origin["macro"], origin["position"], null, reserved)
		elif DrawerOrderService.is_extraction_type(order_type):
			area = QuarryZoneService.choose_work_area_from(ctx.game_data, ctx.world, origin["macro"], origin["position"], null, reserved, DrawerOrderService.order_source(order))
		else:
			area = CutZoneService.choose_work_area_from(
				ctx.game_data, ctx.live_cells, origin["macro"], origin["position"], null, reserved, DrawerOrderService.order_cut_yield(order)
			)
	if timing: # TEMPORANEO misura bacheca
		JobBoardTimingService.add("scelta %s: zona" % order_type, started)
		started = JobBoardTimingService.now()
	if area == null or not ctx.live_cells.has(area.macro_coords):
		return false
	if order_type == DrawerOrderService.TYPE_HUNT:
		_store(order, area, area.macro_coords, area.rect.position + area.rect.size / 2, 0, 0)
		return true
	if order_type == DrawerOrderService.TYPE_GATHER:
		# Celle chiuse da ostacoli saltate (2026-11-13): un bersaglio irraggiungibile bloccava l'ordine per sempre.
		var gather_cell: Variant = HaulZoneService.first_available_cell(
			area, ctx.world.get_cell_state_at(area.macro_coords.x, area.macro_coords.y), _gather_names(order, area),
			ctx.live_cells.get(area.macro_coords)
		)
		if timing: # TEMPORANEO misura bacheca
			JobBoardTimingService.add("scelta gather: cella", started)
		if gather_cell == null:
			return false
		_store(order, area, area.macro_coords, gather_cell, 0, 0)
		return true
	if order_type == DrawerOrderService.TYPE_FISH:
		var spot: Variant = FishZoneService.choose_spot_from(area, origin["macro"], origin["position"], null, reserved)
		if spot == null:
			return false
		_store(order, area, area.macro_coords, spot, 0, 0)
		return true
	if DrawerOrderService.is_extraction_type(order_type):
		var macro_state: MacroCellState = ctx.world.get_cell_state_at(area.macro_coords.x, area.macro_coords.y)
		var rock: Variant = QuarryZoneService.choose_rock_from(area, macro_state, origin["macro"], origin["position"], null, reserved, DrawerOrderService.order_source(order))
		if timing: # TEMPORANEO misura bacheca
			JobBoardTimingService.add("scelta %s: roccia" % order_type, started)
		if rock == null:
			return false
		_store(order, area, area.macro_coords, rock, 0, 0)
		return true
	var plant := CutZoneService.choose_plant_from(
		area, ctx.live_cells, origin["macro"], origin["position"], null, reserved, DrawerOrderService.order_cut_yield(order)
	)
	if timing: # TEMPORANEO misura bacheca
		JobBoardTimingService.add("scelta cut: pianta", started)
	if plant.is_empty():
		return false
	var individual_key: Vector3i = plant["individual_key"]
	_store(order, area, area.macro_coords, Vector2i(individual_key.x, individual_key.y), individual_key.z, int(plant["object_type"]))
	return true


# Raccolta: la zona ha ancora roba per la scelta dell'ordine; se la cella tenuta è vuota ne prende un'altra della zona.
# Controllo saltato (2026-10-25, richiesta utente — "bersaglio gather: controllo" 1–2 ms ogni secondo: la cella si legge
# per ogni risorsa ammessa) se la stessa cella era buona all'ultimo controllo e da allora nessuno ha raccolto da terra
# (TerrainScatteredResourceService.consume_revision), il giorno è lo stesso e non sono passati GATHER_CHECK_MAX_AGE_MSEC:
# la stessa regola della memoria delle zone (HaulZoneService._area_cell_totals). Gli altri cambiamenti arrivano entro la
# durata massima; la raccolta vera ricontrolla sul posto. Memoria non salvata.
const GATHER_CHECK_MAX_AGE_MSEC := 2000
static var _gather_checks: Dictionary = {}  # id ordine -> {"cell", "area_id", "revision", "day", "time"}


static func _refresh_gather_cell(ctx: GameContext, order: Dictionary, area: WorkArea, cell: Vector2i) -> bool:
	var order_id := int(order.get("id", -1))
	var now_msec := Time.get_ticks_msec()
	var day := ctx.game_data.get_absolute_day()
	var revision := TerrainScatteredResourceService.consume_revision
	var last: Variant = _gather_checks.get(order_id)
	if last != null and last["cell"] == cell and int(last["area_id"]) == area.id and int(last["revision"]) == revision \
			and int(last["day"]) == day and now_msec - int(last["time"]) < GATHER_CHECK_MAX_AGE_MSEC:
		return true
	var macro_state: MacroCellState = ctx.world.get_cell_state_at(area.macro_coords.x, area.macro_coords.y)
	var names := _gather_names(order, area)
	var good_cell: Variant = cell
	var live_cell: LiveMacroCell = ctx.live_cells.get(area.macro_coords)
	if not HaulZoneService.is_cell_available(area, macro_state, names, cell, live_cell):
		good_cell = HaulZoneService.first_available_cell(area, macro_state, names, live_cell)
		if good_cell == null:
			_gather_checks.erase(order_id)
			return false
		_store(order, area, area.macro_coords, good_cell, 0, 0)
	if _gather_checks.size() > 256:
		_gather_checks.clear()
	_gather_checks[order_id] = {"cell": good_cell, "area_id": area.id, "revision": revision, "day": day, "time": now_msec}
	return true


static func _gather_names(order: Dictionary, area: WorkArea) -> Array[String]:
	return HaulZoneService.allowed_names_for(
		area, int(order.get("criterion_kind", PickUpAction.CriterionKind.ALL)), int(order.get("criterion_category", -1)),
		String(order.get("resource_name", ""))
	)


static func _first_point_origin(ctx: GameContext) -> Dictionary:
	var best: Building = null
	for building in ctx.world.buildings:
		if CoordinatorService.is_valid_point(building) and (best == null or building.id < best.id):
			best = building
	if best == null:
		return {}
	return {"macro": Vector2i(best.macro_x, best.macro_y), "position": Vector2(best.micro_x, best.micro_y) + Vector2(0.5, 0.5)}


static func _store(order: Dictionary, area: WorkArea, macro: Vector2i, cell: Vector2i, z: int, object_type: int) -> void:
	order["target_area_id"] = area.id
	order["target_macro_x"] = macro.x
	order["target_macro_y"] = macro.y
	order["target_x"] = cell.x
	order["target_y"] = cell.y
	if String(order.get("type", "")) == DrawerOrderService.TYPE_CUT:
		order["target_z"] = z
		order["target_object_type"] = object_type
