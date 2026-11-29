class_name RightClickCommandService
extends RefCounted

# Scelta dei comandi del clic destro con un pipottino selezionato (2026-10-24, refactoring GameScene 5B.7 — prima la
# catena di _try_assign_*_command_on_right_click in GameScene._unhandled_input, con hit-test e condizioni in ogni
# funzione). La scena raccoglie i bersagli una volta (RightClickTargets), qui si decide quali comandi valgono e in che
# ordine; la scena li prova in quell'ordine e il primo che consuma il clic vince (un comando può ancora rinunciare, per
# esempio il trasporto da un edificio vuoto). Nessun comando = movimento verso il punto. Senza stato.

enum Command { BURY, HUNT, BUTCHER, CUT, QUARRY, PICKUP, BUILD, TRANSPORT, FISH, CLAY, FILL_JAR, TRAP, MOW }


# Comandi possibili per `targets`, in ordine di priorità:
#   - trasporto a metà (`transport_pending`, sorgente già scelta): solo TRANSPORT, il clic vale per la destinazione;
#   - sulla sagoma di un corpo vince sempre la sepoltura; poi un animale (bersaglio esplicito, si muove), una carcassa;
#   - taglio e cava solo con l'attrezzo (CHOPPING / DIGGING, in cintura o nello zaino), con la pianta o la roccia
#     visibile in dettaglio e mai su un edificio con un lavoro da riprendere (è per Costruisci/Demolisci/Ripara);
#   - argilla (2026-11-04) con l'attrezzo DIGGING, come la cava: `targets.clay` c'è solo dopo l'idea Vasellame;
#   - falciatura (2026-11-29) col falcetto (REAPING) su una microcella d'erba con fieno (`targets.hay`), visibile in
#     dettaglio: anche nel popup delle trappole;
#   - pesca (2026-10-31) su un punto del ruscello con pesci visibile in dettaglio. Senza la lenza (FISHING, in cintura o
#     nello zaino) resta il comando, come la caccia senza arma: lo rifiuta FishCommandService con l'avviso (2026-11-01,
#     richiesta utente — prima diventava un "vai lì" muto), a meno che lì ci sia altro da fare (raccolta, edificio);
#   - trappole (2026-11-07) prima del taglio, su una microcella senza edifici, rocce né argilla dove se ne può piazzare una
#     (targets.trap_place_options): il popup ha anche Raccogli, Taglia e Pesca se valgono; lo stesso popup se sul ruscello
#     c'è una nassa con pesci e il lavoratore ha la lenza (2026-11-08): si sceglie tra pescare e svuotarla;
#   - raccolta (su un edificio con un lavoro da riprendere solo mucchi a terra e trappole), poi costruzione (o riparazione) e trasporto sull'edificio; su una Tettoia dell'acqua completa, prima di
#     costruzione e trasporto, il riempimento delle giare (2026-11-06, WaterJarCommandService).
static func candidates(ctx: GameContext, worker: HumanIndividual, targets: RightClickTargets, transport_pending: bool) -> Array[Command]:
	var commands: Array[Command] = []
	if transport_pending:
		if targets.building != null:
			commands.append(Command.TRANSPORT)
		return commands
	if targets.body_id != -1:
		commands.append(Command.BURY)
	if targets.prey != null:
		commands.append(Command.HUNT)
	if targets.carcass_pile != null:
		commands.append(Command.BUTCHER)
	var on_resumable_building := has_resumable_work(ctx, targets.building)
	# Sul cantiere (2026-11-21): niente raccolta delle risorse naturali (verdure, erbe, semi, uova...), come taglio e
	# cava: il destro è Costruisci e la pulizia le toglie. Prima, con una risorsa nota, vinceva la raccolta e serviva un
	# secondo clic per costruire; con una sconosciuta si costruiva subito. Restano i mucchi a terra e le trappole.
	if on_resumable_building:
		var kept: Array[Dictionary] = []
		for candidate in targets.pickup_candidates:
			if int(candidate.get("source_kind", PickUpAction.SourceKind.TERRAIN)) != PickUpAction.SourceKind.TERRAIN:
				kept.append(candidate)
		targets.pickup_candidates = kept
	var day := ctx.game_data.get_absolute_day()
	if targets.building == null and targets.rock.is_empty() and targets.clay.is_empty() \
			and (not targets.trap_place_options.is_empty() or _can_fish_or_empty_trap(worker, targets)):
		commands.append(Command.TRAP)
	if can_cut(ctx, worker, targets):
		commands.append(Command.CUT)
	if not on_resumable_building and not targets.rock.is_empty() \
			and ToolGateService.has_tool_for(worker, TaskTypes.ToolCategory.DIGGING):
		if FogOfWarVerificationService.is_detail_visible(ctx.live_cells, targets.rock["macro_coords"], targets.rock["position"], day):
			commands.append(Command.QUARRY)
	if not on_resumable_building and not targets.clay.is_empty() \
			and ToolGateService.has_tool_for(worker, TaskTypes.ToolCategory.DIGGING):
		if FogOfWarVerificationService.is_detail_visible(ctx.live_cells, targets.clay["macro_coords"], targets.clay["position"], day):
			commands.append(Command.CLAY)
	if can_mow(ctx, worker, targets, on_resumable_building):
		commands.append(Command.MOW)
	if not targets.stream_fish.is_empty() and (ToolGateService.has_tool_for(worker, TaskTypes.ToolCategory.FISHING) 			or (targets.pickup_candidates.is_empty() and targets.building == null)):
		if FogOfWarVerificationService.is_detail_visible(ctx.live_cells, targets.stream_fish["macro_coords"], targets.stream_fish["position"], day):
			commands.append(Command.FISH)
	if not targets.pickup_candidates.is_empty():
		commands.append(Command.PICKUP)
	if targets.building != null:
		# Giare degli edifici (2026-11-16, passo 3b): anche il forno.
		if WaterJarService.is_fill_target(targets.building) and targets.building.is_complete and not on_resumable_building:
			commands.append(Command.FILL_JAR)
		commands.append(Command.BUILD)
		commands.append(Command.TRANSPORT)
	return commands


# Falcia (2026-11-29): fieno sotto il mouse, falcetto in cintura o nello zaino, microcella visibile in dettaglio.
static func can_mow(ctx: GameContext, worker: HumanIndividual, targets: RightClickTargets, on_resumable_building: bool = false) -> bool:
	if on_resumable_building or targets.hay.is_empty() or not ToolGateService.has_tool_for(worker, TaskTypes.ToolCategory.REAPING):
		return false
	return FogOfWarVerificationService.is_detail_visible(
		ctx.live_cells, targets.hay["macro_coords"], targets.hay["position"], ctx.game_data.get_absolute_day()
	)


# Nassa con pesci su un punto del ruscello con pesci, e il lavoratore ha la lenza: due lavori possibili, si sceglie.
static func _can_fish_or_empty_trap(worker: HumanIndividual, targets: RightClickTargets) -> bool:
	if targets.stream_fish.is_empty() or not ToolGateService.has_tool_for(worker, TaskTypes.ToolCategory.FISHING):
		return false
	for candidate in targets.pickup_candidates:
		if int(candidate.get("source_kind", PickUpAction.SourceKind.TERRAIN)) == PickUpAction.SourceKind.TRAP:
			return true
	return false


# Taglio possibile: pianta visibile in dettaglio, attrezzo CHOPPING (in cintura o nello zaino), nessun edificio con un
# lavoro da riprendere sotto il clic.
static func can_cut(ctx: GameContext, worker: HumanIndividual, targets: RightClickTargets) -> bool:
	if targets.plant.is_empty() or has_resumable_work(ctx, targets.building) \
			or not ToolGateService.has_tool_for(worker, TaskTypes.ToolCategory.CHOPPING):
		return false
	var plant_key: Vector3i = targets.plant["individual_key"]
	return FogOfWarVerificationService.is_detail_visible(
		ctx.live_cells, targets.plant["macro_coords"], Vector2i(plant_key.x, plant_key.y), ctx.game_data.get_absolute_day()
	)


# true se `building` ha un lavoro da riprendere col clic destro: cantiere o "da demolire" (has_resumable_task), o una
# riparazione richiesta che si può assegnare adesso.
static func has_resumable_work(ctx: GameContext, building: Building) -> bool:
	if building == null:
		return false
	return building.has_resumable_task() or has_assignable_repair(ctx, building)


# Riparazione richiesta (2026-10-10) che si può assegnare adesso col clic destro sull'edificio.
static func has_assignable_repair(ctx: GameContext, building: Building) -> bool:
	return building.repair_requested and BuildingCommandService.can_assign_repair(ctx.individuals, building)
