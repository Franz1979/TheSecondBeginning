class_name GameSimulation
extends RefCounted

# Driver del tempo della simulazione del villaggio (2026-10-17, refactoring GameScene blocco 3 — docs/design/
# gamescene_refactoring.md): l'ordine dei passi di logica del giro "al secondo" e del giro giornaliero, in un punto solo e
# senza nodi. La scena (oggi GameScene 2D, domani quella 3D) gli passa il contesto, il momento di gioco e un GameEffects, poi
# esegue gli effetti. Statico e senza stato: lo stato dei passi vive in GameData (e nei suoi *_runtime).
#
# Dal blocco 5e (2026-10-18) qui anche il riallineamento giornaliero della produzione, i cantieri maturati e il giro annuale.
#
# Blocco 5a (2026-10-18): la simulazione diventa anche un'ISTANZA che possiede la popolazione (individui e Folk) e i
# servizi che la fanno vivere (movimento, azioni, tempo). La scena la crea, le passa dati della partita, mondo e celle
# vive per riferimento, e legge da lei individui e Folk. tick_second / tick_day restano statici e ricevono context().
# L'array degli individui non va MAI riassegnato dopo setup_population: lo stesso oggetto lo tengono GameSettings,
# GameTimeService, CoordinatorService e i contesti.

var game_data: GameData
var world: World
var individuals: Array[HumanIndividual] = []
var folk: Folk
# Macrocelle vive (Vector2i -> LiveMacroCell): lo stesso dizionario della scena, per riferimento (path_grid e macro_state
# servono alla simulazione).
var live_cells: Dictionary = {}
# Un solo servizio di movimento e uno di azioni per tutti gli individui (lo stato per individuo vive sulle Task).
var movement_service := HumanIndividualMovementService.new()
var action_service := HumanIndividualActionService.new()
# Nascite, morti e ricalcoli giornalieri/annuali agganciati all'orologio (start_time).
var time_service: GameTimeService


# Contesto per i servizi: solo riferimenti, nessuna copia.
func context() -> GameContext:
	var ctx := GameContext.new()
	ctx.game_data = game_data
	ctx.world = world
	ctx.individuals = individuals
	ctx.folk = folk
	ctx.live_cells = live_cells
	return ctx


# Popolazione all'ingresso in scena (prima in GameScene._ready). true = popolo già esistente riusato (salvataggio appena
# caricato o ritorno da WorldScene/MacroCellScene: GameSettings.active_human_individuals non vuoto, stessi oggetti, mai
# una copia); false = partita nuova, popolo seminato in `start_macro_coords`.
#
# set_current_era in ENTRAMBI i rami (fix di persistenza del 2026-09-12): le durate per età dell'Era si ricalcolano sempre
# da HumanRules/EraRules invece di fidarsi del JSON, che può essere stato scritto prima di un cambio delle fasce d'età.
# human_rules_ref non è mai salvato né propagato col popolo: va riassegnato a ogni ricostruzione.
func setup_population(human_rules: HumanRules, start_macro_coords: Vector2i) -> bool:
	game_data.set_current_era(game_data.current_era_name, human_rules)
	if not GameSettings.active_human_individuals.is_empty():
		folk = GameSettings.active_human_folk
		individuals = GameSettings.active_human_individuals
		folk.human_rules_ref = human_rules
		return true
	var seeding_result := HumanSeedingService.new().seed_player_start(
		start_macro_coords, game_data.starting_group_size_preference, human_rules,
		game_data.starting_folk_name if game_data.starting_folk_name != "" else Folk.pick_random_name(), game_data.get_absolute_day(),
		game_data.era_effective_age_band_durations_male, game_data.era_effective_age_band_durations_female, game_data
	)
	folk = seeding_result.folk
	individuals = seeding_result.individuals
	# Pubblicati subito (2026-10-01): i servizi statici li leggono da GameSettings fin dalla prima sessione.
	publish_to_settings()
	# Tutto il gruppo nasce nella macrocella di partenza (posizioni già assolute, centrate da HumanSeedingService).
	for member in individuals:
		member.home_macro_coords = start_macro_coords
	# Istantanee dell'anno 0 (l'anno di partenza non "rotola" mai, quindi GameTimeService non le scriverebbe).
	StatisticsSnapshotService.record_year_zero(game_data, individuals)
	return false


# Individuo seguito al ripristino: lo stesso che lo era all'uscita o al salvataggio (game_data.player_individual_id); il
# primo se non si trova (rete di sicurezza per dati incoerenti).
func find_focus_individual() -> HumanIndividual:
	for member in individuals:
		if member.id == game_data.player_individual_id:
			return member
	return individuals[0] if not individuals.is_empty() else null


# Messa a punto della popolazione appena pronta (prima in GameScene._ready, dopo la semina o il ripristino):
#   - villaggi: centri completi senza villaggio collegati in silenzio (idempotente);
#   - stamina, capacità di trasporto e parametri vitali ricalcolati subito: HumanIndividual._init gira prima che folk_ref
#     sia assegnato (sia nella semina sia nel caricamento), quindi resterebbero ai valori di riserva fino al primo giorno;
#   - task "zombie" di salvataggi vecchi ripulite (current_task o coda già concluse), poi chi è libero riceve subito
#     bisogno / coda / attività idle (resolve_idle_individual presume un individuo libero: chi ha una task non si tocca).
func initialize_population() -> void:
	VillageService.sync_with_existing_centers(folk, world, individuals)
	var era_rules := EraCalculator.get_era_rules(game_data.current_era_name)
	for member in individuals:
		HumanStaminaIndividualService.recalculate_max_stamina(member, game_data, era_rules)
		HumanCarryCapacityIndividualService.recalculate_max_carry_capacity(member, game_data)
		HumanVitalsIndividualService.recalculate_vitals(member, game_data)
		TaskQueueService.purge_finished_tasks(member)
		HumanIndividualActionService.recover_zombie_current_task(member)
		if member.current_task == null:
			HumanIndividualActionService.resolve_idle_individual(member, GameContext.age_band_for(member, game_data), world)


# Zona libera per il gruppo appena seminato (2026-10-30, richiesta utente — un pipottino nato chiuso tra le rocce non si
# muoveva più): la semina (HumanSeedingService) mette la griglia al centro della macrocella prima che le rocce esistano.
# Chiamata una volta sola da GameScene._ready per una partita nuova, con la cella di partenza già viva (rocce e griglia di
# pathfinding pronte) e prima di qualunque frame (nessun percorso ancora calcolato). La griglia si sposta tutta insieme
# sulla microcella libera più vicina in una regione di almeno START_REGION_MIN_CELLS; chi cade su un ostacolo o fuori da
# quella regione va sulla sua microcella libera più vicina dentro la regione.
# Risorse vicine (2026-10-30, richiesta utente — regola semplice): tra i punti validi vince il più vicino al centro che ha
# rocce e alberi a circa START_RESOURCE_RADIUS microcelle; nessuno = il più vicino senza questa condizione. Il "vicino" è
# misurato a blocchi di START_RESOURCE_BLOCK microcelle (il blocco del punto e quelli attorno), per non scorrere tutte le
# rocce e gli alberi per ogni candidato.
# Ruscello (2026-10-30, richiesta utente): cascata 1) rocce, alberi e ruscello (entro START_STREAM_RADIUS) vicini;
# 2) solo il ruscello; 3) rocce e alberi; 4) il punto libero più vicino. Mai sopra il ruscello (calpestabile, quindi non
# escluso dalla griglia): né il punto scelto né i singoli membri, che finendoci vanno sulla microcella libera più vicina.
const START_REGION_MIN_CELLS: int = 400
const START_RESOURCE_BLOCK: int = 5
const START_RESOURCE_RADIUS: int = 10
const START_STREAM_RADIUS: int = 15


func relocate_start_group(cell: LiveMacroCell) -> void:
	if cell == null or individuals.is_empty():
		return
	var centroid := Vector2.ZERO
	for member in individuals:
		centroid += member.position
	centroid /= float(individuals.size())
	var near := Vector2i(floori(centroid.x), floori(centroid.y))
	var stone_blocks := _resource_blocks(cell.path_obstacles.stones.keys() if cell.path_obstacles != null else [])
	var tree_cells: Array = []
	for key in cell.cached_vegetation_positions.get(GameTypes.WorldObjectType.TREE, []):
		var plant: Vector3i = key
		tree_cells.append(Vector2i(plant.x, plant.y))
	var tree_blocks := _resource_blocks(tree_cells)
	var stream_blocks := _resource_blocks(cell.stream_positions.keys())
	var off_stream := func(microcell: Vector2i) -> bool:
		return not cell.stream_positions.has(microcell)
	var has_resources_near := func(microcell: Vector2i) -> bool:
		return _blocks_near(stone_blocks, microcell) and _blocks_near(tree_blocks, microcell)
	var has_stream_near := func(microcell: Vector2i) -> bool:
		return _blocks_near(stream_blocks, microcell, START_STREAM_RADIUS)
	var rules: Array[Callable] = [
		func(microcell: Vector2i) -> bool:
			return off_stream.call(microcell) and has_stream_near.call(microcell) and has_resources_near.call(microcell),
		func(microcell: Vector2i) -> bool:
			return off_stream.call(microcell) and has_stream_near.call(microcell),
		func(microcell: Vector2i) -> bool:
			return off_stream.call(microcell) and has_resources_near.call(microcell),
		off_stream,
	]
	var anchor := PathfindingService.NO_POCKET_EXIT
	for rule in rules:
		anchor = PathfindingService.find_open_microcell(cell, near, START_REGION_MIN_CELLS, -1, rule)
		if anchor != PathfindingService.NO_POCKET_EXIT:
			break
	if anchor == PathfindingService.NO_POCKET_EXIT:
		anchor = PathfindingService.find_open_microcell(cell, near, START_REGION_MIN_CELLS)
	if anchor == PathfindingService.NO_POCKET_EXIT:
		return
	var region := PathfindingService.get_region(cell, anchor)
	var offset := Vector2(anchor) + Vector2(0.5, 0.5) - centroid
	for member in individuals:
		var target: Vector2 = member.position + offset
		var microcell := Vector2i(floori(target.x), floori(target.y))
		if PathfindingService.get_region(cell, microcell) != region or cell.stream_positions.has(microcell):
			var free := PathfindingService.find_open_microcell(cell, microcell, 0, region, off_stream)
			if free != PathfindingService.NO_POCKET_EXIT:
				target = Vector2(free) + Vector2(0.5, 0.5)
		if DebugLogging.ENABLED and target.distance_to(member.position) > 0.01:
			print("[SPAWN] #%d %s: da %s a %s (zona libera della partenza)." % [member.id, member.name, member.position, target])
		member.position = target


# Blocchi di START_RESOURCE_BLOCK microcelle che contengono almeno una delle `microcells` (1 = sì).
static func _resource_blocks(microcells: Array) -> PackedByteArray:
	var side: int = ceili(float(World.WIDTH) / float(START_RESOURCE_BLOCK))
	var blocks := PackedByteArray()
	blocks.resize(side * side)
	for microcell in microcells:
		var position: Vector2i = microcell
		var bx := clampi(position.x / START_RESOURCE_BLOCK, 0, side - 1)
		var by := clampi(position.y / START_RESOURCE_BLOCK, 0, side - 1)
		blocks[by * side + bx] = 1
	return blocks


# true se un blocco entro `radius` microcelle da `microcell` (in blocchi, per eccesso) ha la risorsa.
static func _blocks_near(blocks: PackedByteArray, microcell: Vector2i, radius: int = START_RESOURCE_RADIUS) -> bool:
	var side: int = ceili(float(World.WIDTH) / float(START_RESOURCE_BLOCK))
	var reach: int = ceili(float(radius) / float(START_RESOURCE_BLOCK))
	var bx := microcell.x / START_RESOURCE_BLOCK
	var by := microcell.y / START_RESOURCE_BLOCK
	for y in range(maxi(by - reach, 0), mini(by + reach, side - 1) + 1):
		for x in range(maxi(bx - reach, 0), mini(bx + reach, side - 1) + 1):
			if blocks[y * side + x] == 1:
				return true
	return false


# Pubblica popolo e individui in GameSettings, dove li leggono i servizi statici e le altre scene (stessi oggetti).
func publish_to_settings() -> void:
	GameSettings.active_human_folk = folk
	GameSettings.active_human_individuals = individuals


# Giro per fotogramma (2026-10-18, blocco 5b — prima in GameScene._process). `real_delta` in secondi reali, `game_delta`
# in frazione di giorno (0 in pausa); `focus` = individuo seguito dalla telecamera. Ordine:
#   1. orologio della lista dei lavori (secondi reali, solo a gioco in corso);
#   2. per ogni individuo con una Task attiva: movimento PRIMA delle azioni (WalkAction misura la distanza dalla posizione
#      già aggiornata), poi passaggio di macrocella, poi figlio al seguito (segue la madre nello stesso fotogramma). Il
#      filtro sulla Task attiva è solo un'ottimizzazione (apply_action è già un no-op senza Task). Gira a ogni fotogramma:
#      con popolazioni molto più grandi andrà rivalutato;
#   3. gruppi di visitatori (camminano da soli, non sono nella popolazione; quelli usciti dalla mappa spariscono);
#   4. corpi in spalla: posati se la Task che li porta non è più quella in corso;
#   5. cortei funebri.
# I collegamenti dei segnali degli step li fa la scena prima di chiamare (GameScene._ensure_step_signals).
func tick_frame(real_delta: float, game_delta: float, is_playing: bool, focus: HumanIndividual, effects: GameEffects) -> void:
	# Tempi per passo (DebugLogging.SHOW_SIM_FRAME_TIMING_LOGS): solo log, stampato sopra SIM_FRAME_SLOW_MSEC.
	var timing := DebugLogging.SHOW_SIM_FRAME_TIMING_LOGS
	var frame_started := Time.get_ticks_usec() if timing else 0
	var parts: Dictionary = {}
	var worst_usec := 0
	var worst_label := ""
	var step_started := frame_started
	if is_playing and game_data != null:
		JobBoardService.advance_clock(game_data, real_delta)
	if timing:
		parts["orologio lista"] = Time.get_ticks_usec() - step_started
	var active_individuals: Array[HumanIndividual] = []
	var dehydrated: Array[HumanIndividual] = []
	for member in individuals:
		# Sete (2026-10-30): calo continuo per tutti, nello stesso giro (ThirstService); chi finisce i giorni a zero muore
		# dopo il giro, per non toccare la lista mentre la si scorre.
		if ThirstService.apply_drain(member, game_delta, effects):
			dehydrated.append(member)
		elif member.current_task != null and not member.current_task.is_finished():
			active_individuals.append(member)
	for member in dehydrated:
		time_service.kill_individual_now(member, DeathTypes.DeathCause.DEHYDRATION)
	for member in active_individuals:
		var member_started := Time.get_ticks_usec() if timing else 0
		var action_label := ""
		if timing:
			var action := member.current_task.get_current_action()
			action_label = "%s / %s" % [member.current_task.task_name, action.get_script().get_global_name() if action != null and action.get_script() != null else "-"]
		movement_service.advance_movement(member, game_delta, live_cells)
		ThirstService.try_sip(member, effects)
		var part_started := Time.get_ticks_usec() if timing else 0
		if timing:
			parts["movimento"] = int(parts.get("movimento", 0)) + part_started - member_started
		action_service.apply_action(member, game_delta, world, game_data)
		if timing:
			var now_usec := Time.get_ticks_usec()
			parts["azioni"] = int(parts.get("azioni", 0)) + now_usec - part_started
			part_started = now_usec
		# Il rapito segue il razziatore anche sul bordo: niente passaggio di macrocella (2026-12-07).
		if not member.is_captive():
			IndividualBorderService.check_crossing(member, world, game_data, action_service, focus, effects)
		IndividualBorderService.sync_dependent_child(member, individuals, game_data, effects)
		if timing:
			var now_usec := Time.get_ticks_usec()
			parts["confini e figli"] = int(parts.get("confini e figli", 0)) + now_usec - part_started
			if now_usec - member_started > worst_usec:
				worst_usec = now_usec - member_started
				worst_label = "#%d %s (%s)" % [member.id, member.name, action_label]
	if timing:
		step_started = Time.get_ticks_usec()
	if game_data != null and not game_data.visitor_parties.is_empty():
		var departed: Array[VisitorParty] = []
		for party in game_data.visitor_parties:
			var was_arriving := party.phase == VisitorTypes.Phase.ARRIVING
			if VisitorService.advance(party, game_delta, live_cells, world):
				departed.append(party)
			elif was_arriving and party.party_type == VisitorTypes.PartyType.BAND and party.phase == VisitorTypes.Phase.STAYING:
				BandVisitService.log_stop_reason(party, live_cells, game_data.get_absolute_day(), individuals, world)
		for party in departed:
			# Banda in fuga dopo la razzia (2026-12-03): uscita dalla mappa, si spegne la musica della tensione.
			if party.party_type == VisitorTypes.PartyType.BAND:
				# I rapiti escono dal villaggio con la banda (2026-12-07, stato "rapito").
				BandRaidService.lose_captives(party, individuals)
				BandRaidService.raid_left(party)
				# Ha preso qualcosa: tornerà (2026-12-13, BandReturnService).
				BandReturnService.on_band_left(party, game_data)
				# Chi era scappato dai razziatori riprende il lavoro (2026-12-04).
				DangerFleeService.end_danger(individuals, BandRaidService.danger_id(party))
				# Chi aspettava che la banda passasse (2026-12-07, BandRaidService.keep_clear).
				DangerFleeService.end_danger(individuals, BandRaidService.passing_danger_id(party))
			game_data.visitor_parties.erase(party)
	# Visite dei gruppi di animali selvatici (2026-10-28, lupi passo L1).
	WildAnimalVisitService.advance_all(game_data, world, game_delta, folk, individuals, effects)
	if timing:
		parts["visitatori"] = Time.get_ticks_usec() - step_started
		step_started = Time.get_ticks_usec()
	for member in individuals:
		if member.carried_body_id != -1:
			BodyBurialService.enforce_carrier(member)
	if timing:
		parts["corpi in spalla"] = Time.get_ticks_usec() - step_started
		step_started = Time.get_ticks_usec()
	ProcessionService.tick(game_delta)
	if timing:
		parts["cortei"] = Time.get_ticks_usec() - step_started
		var total_usec := Time.get_ticks_usec() - frame_started
		if total_usec >= DebugLogging.SIM_FRAME_SLOW_MSEC * 1000:
			var texts: Array[String] = []
			for part_name in parts:
				if int(parts[part_name]) >= 500:
					texts.append("%s %.1f" % [part_name, int(parts[part_name]) / 1000.0])
			print("[SIM FRAME] %.1f ms (%d in azione) — %s; il più lento: %s %.1f ms" % [
				total_usec / 1000.0, active_individuals.size(), ", ".join(texts), worst_label, worst_usec / 1000.0])


# Accoglienza di un gruppo di visitatori (2026-10-18, blocco 5c — prima GameScene._welcome_visitor_party): i membri
# diventano HumanIndividual veri del Folk, con lo stesso percorso delle nascite (casa, vista) e stamina piena; provviste
# e riserva si riempiono al primo ricalcolo della capacità, come per ogni individuo appena creato. Entrano nel villaggio
# del centro che li ha attirati, che guadagna valore politico per ogni adulto. Chi porta una dote va prima a depositarla
# (_give_visitor_dowry), gli altri passano subito dall'idle. Effetti: viste (individual_added, nello stesso ordine),
# collegamento della task della dote, pannello della popolazione.
func welcome_visitor_party(party: VisitorParty, effects: GameEffects) -> void:
	var used_names: Array[String] = []
	for member in individuals:
		used_names.append(member.name)
	var center := VisitorService.find_village_center(world)
	var village := VillageService.find_village_by_center(folk, center.id if center != null else -1)
	var newcomers := VisitorService.materialize_members(party, game_data, folk, village, used_names)
	var era_rules := EraCalculator.get_era_rules(game_data.current_era_name)
	for newcomer in newcomers:
		HumanStaminaIndividualService.recalculate_max_stamina(newcomer, game_data, era_rules, world)
		HumanCarryCapacityIndividualService.recalculate_max_carry_capacity(newcomer, game_data)
		HumanVitalsIndividualService.recalculate_vitals(newcomer, game_data)
		newcomer.current_stamina = newcomer.max_stamina
		individuals.append(newcomer)
	game_data.visitor_parties.erase(party)
	var adult_count := 0
	for newcomer in newcomers:
		if GameContext.age_band_for(newcomer, game_data) >= HumanTypes.AgeBand.FERTILE_ADULT:
			adult_count += 1
	VillageInfluenceService.add_accepted_adults(folk, village, adult_count)
	if party.party_type == VisitorTypes.PartyType.MIGRANTS:
		ChronicleService.on_family_joined(game_data, newcomers, party, village)  # Storia della partita (M9).
	AssignHouseService.assign_pending_residents(world, individuals, game_data.get_absolute_day(), {}, "visitatori accolti (%d)" % newcomers.size())
	# newcomers è nello stesso ordine di party.members (VisitorService.materialize_members): l'indice serve alla dote.
	for i in range(newcomers.size()):
		var newcomer := newcomers[i]
		effects.individual_added(newcomer)
		if not _give_visitor_dowry(party, i, newcomer, effects):
			HumanIndividualActionService.resolve_idle_individual(newcomer, GameContext.age_band_for(newcomer, game_data), world)
	effects.refresh_panel(GameEffects.PanelKind.POPULATION)
	if DebugLogging.ENABLED:
		var labels := PackedStringArray()
		for newcomer in newcomers:
			labels.append("#%d %s" % [newcomer.id, newcomer.name])
		print("[VISITORS] Gruppo #%d accolto: %s entrano nel villaggio." % [party.id, ", ".join(labels)])


# Dote del nuovo arrivato (VisitorPartyRules del tipo di gruppo, es. ghiande per i migranti adulti): zaino riempito in
# proporzione alla capacità di trasporto, deposito al magazzino come prima attività. true = task di deposito assegnata (il
# chiamante NON risolve l'idle).
#
# La task si assegna PRIMA di riempire lo zaino: assign_task, per chi non ha una task in corso, scarta a terra il carico,
# e con lo zaino ancora vuoto non c'è nulla da scartare (l'UnloadAction legge lo zaino solo all'arrivo). Per lo stesso
# motivo non si passa dall'idle con lo zaino pieno. La task è sospendibile: un bisogno la mette in coda con il carico.
# Senza un magazzino che accetti la dote, la dote si dà lo stesso e si torna all'idle: il carico finirà a terra come
# mucchio raccoglibile.
func _give_visitor_dowry(party: VisitorParty, member_index: int, newcomer: HumanIndividual, effects: GameEffects) -> bool:
	var dowry := VisitorService.get_member_dowry(party, member_index, newcomer)
	var resource_name: String = dowry["resource_name"]
	var quantity: int = dowry["quantity"]
	if quantity <= 0:
		return false
	# Prima un magazzino con posto per tutta la dote; altrimenti uno che ne accetti almeno un'unità (il residuo lo
	# ricolloca UnloadAction.on_complete con il re-routing già esistente).
	var warehouse := WarehouseSelectionService.find_best(
		world, newcomer.position, newcomer.home_macro_coords, resource_name, quantity, [],
		PathfindingService.reachability_for(newcomer)
	)
	if warehouse == null:
		warehouse = WarehouseSelectionService.find_best(
			world, newcomer.position, newcomer.home_macro_coords, resource_name, 1, [],
			PathfindingService.reachability_for(newcomer)
		)
	var assigned := false
	if warehouse != null:
		var task := TaskBuilderService.build_unload_resource_task(newcomer, warehouse)
		if task != null:
			assigned = newcomer.assign_task(task, GameContext.age_band_for(newcomer, game_data))
			# Il primo passo è la camminata verso il magazzino: i segnali dell'UnloadAction si collegano dagli effetti, nello
			# stesso fotogramma, prima che lo scarico si attivi.
			effects.wire_unload_task(task, newcomer)
	var added := newcomer.add_carried_resource(resource_name, quantity)
	if DebugLogging.ENABLED:
		print("[VISITORS] Dote di #%d %s: %d %s nello zaino, %s." % [
			newcomer.id, newcomer.name, added, resource_name,
			("deposito accodato al magazzino #%d" % warehouse.id) if assigned else "nessun magazzino disponibile (finirà a terra)"
		])
	return assigned


# Aggancia nascite, morti e ricalcoli all'orologio (GameTimeService, stessi array per riferimento). La scena collega i
# suoi segnali al servizio restituito; il suo day_advanced va collegato PRIMA di chiamare questa funzione, così il giro
# giornaliero della scena precede morti e nascite come sempre.
func start_time(clock: GameClockController) -> GameTimeService:
	time_service = GameTimeService.new()
	time_service.connect_to_clock(clock, game_data, individuals, folk, world, action_service)
	return time_service


# Giro "al secondo" (prima dentro GameScene._refresh_pending_entries, stesso ordine): gira ogni secondo reale e a ogni altro
# ricalcolo di "In sospeso". `now`: momento di gioco in giorni (con la frazione del giorno in corso).
static func tick_second(ctx: GameContext, now: float, effects: GameEffects) -> void:
	if ctx.game_data == null or ctx.world == null:
		return
	# Ordini di zona del cassetto (2026-10-09): quelli presi che nessuno porta più tornano in coda (o spariscono a serie
	# finita) prima di raccogliere i lavori.
	DrawerOrderService.settle_zone_orders(ctx)
	# Edifici entrati o usciti dallo stato "Danneggiato" (2026-10-10): mappa del movimento della loro cella aggiornata.
	BuildingMaintenanceService.sync_damaged_buildings(ctx.world, ctx.game_data, effects)
	# Riparazioni richieste (2026-10-10): quelle non più valide si chiudono, poi quelle automatiche sotto soglia.
	BuildingMaintenanceService.settle_repair_requests(ctx.world)
	BuildingMaintenanceService.auto_request_repairs(ctx.world, ctx.game_data, ctx.folk, ctx.individuals)
	# Cantieri nel bosco (2026-10-18): taglio finito -> cantiere normale, nasce il lavoro di costruzione.
	if not BuildingMaintenanceService.finish_site_cuts(ctx.world).is_empty():
		effects.refresh_pending()
		effects.refresh_panel(GameEffects.PanelKind.SELECTED_BUILDING)
		effects.refresh_panel(GameEffects.PanelKind.BUILDINGS)
	# Raggio di disagio delle Fosse (2026-10-18): cambia col riempimento, copertura delle case aggiornata.
	WasteDisposalService.sync_discomfort_radii(ctx.world, ctx.game_data)
	# Detriti posati a terra (2026-10-18): diventano macerie da sgomberare.
	BuildingLifecycleService.settle_ground_debris(ctx, effects)
	# Macerie svuotate dallo sgombero (2026-10-18): tolte, la cella torna libera.
	for building in BuildingMaintenanceService.emptied_rubble(ctx.world):
		BuildingLifecycleService.demolish(ctx, building, effects)
	# Fosse svuotate (2026-10-18): restano vuote e chiuse ai rifiuti.
	if not BuildingMaintenanceService.finish_emptied_pits(ctx.world).is_empty():
		effects.refresh_panel(GameEffects.PanelKind.SELECTED_BUILDING)
		effects.refresh_panel(GameEffects.PanelKind.BUILDINGS)
	# Sgombero automatico delle macerie (2026-10-10): segnate come col clic su "Sgombera".
	for building in BuildingMaintenanceService.rubble_to_clear(ctx.world, ctx.game_data, ctx.folk):
		if not BuildingLifecycleService.mark_for_demolition(ctx.world, building, effects):
			continue
		if DebugLogging.ENABLED and DebugLogging.SHOW_JOB_BOARD_LOGS:
			print("[JOB BOARD] Sgombero richiesto in automatico per le macerie #%d (crollo di %s): in coda come demolish:%d." % [
				building.id, building.get_rubble_source_display_name(), building.id
			])
	# Attrezzi presi in deposito per un lavoro (2026-10-11): la restituzione avviene appena libero (2026-10-24,
	# ToolFetchService.try_return_borrowed_tools in resolve_idle_individual); qui solo la pulizia dei prestiti.
	ToolFetchService.prune_borrowed_tools(ctx)
	# Animali condotti con la cavezza (2026-11-18): chi si è fermato li lega lì dov'è (LedAnimalService).
	LedAnimalService.settle(ctx, effects, now)
	# Veglia delle stelle (2026-10-29): chiamata 3 giorni prima, inizio all'alba, fine dopo un giorno.
	StarVigilService.tick(ctx.world, ctx.game_data, ctx.individuals, now)
	# Elezione del capo (2026-12-09): parte da sola a Capanna del capo finita, inizio con 3 adulti su 4 o a fine attesa.
	ChiefElectionService.tick(ctx.world, ctx.game_data, ctx.individuals, now)
	# Corteo del capo (2026-12-13): arrivo alla Capanna, casi storti, trasloco della famiglia.
	ChiefProcessionService.tick(ctx, now)
	# Calendario del capo (2026-12-12, passo 2): Consiglio degli anziani indetto dal capo.
	ChiefCalendarService.tick(ctx.world, ctx.game_data, ctx.individuals, now)
	# Rivolta (2026-12-12, passo R2): raduno sotto la Capanna del capo, rissa e cacciata.
	ChiefRevoltService.tick(ctx.world, ctx.game_data, ctx.individuals, now)
	# Mostrati in forze (2026-12-12, passo 2): attesa del raduno, schieramento, decisione della banda.
	BandShowForceService.tick(ctx.game_data, ctx.individuals, now)
	# Raduno degli abitanti armati (2026-12-13, passo 2): attacco, chi raggiungere, fine dell'attacco.
	RallyService.tick(ctx.world, ctx.game_data, ctx.individuals, now)
	# Fumo degli affumicatoi (2026-10-23): ridisegno solo delle celle il cui affumicatoio ha iniziato o smesso di lavorare.
	for building in ProductionService.refresh_smoking(ctx.world, ctx.individuals):
		effects.refresh_building_cell(building)
	# Incendi negli edifici (2026-11-28): accensione dell'incendio estratto, crescita, danno e crollo.
	BuildingFireService.tick(ctx, now, effects)
	# Mercanti allo Spiazzo delle feste (2026-11-29): momento di partenza, poi ripartono.
	MerchantVisitService.tick(ctx.game_data, ctx.world, now, effects)
	# Mercanti e famiglie fermi davanti al cancello chiuso (2026-12-05): avviso di aprirlo, dopo l'attesa massima se ne vanno.
	VisitorService.tick_blocked(ctx.game_data, ctx.world, now, effects)
	# Banda ferma a distanza dal villaggio (2026-12-01): avviso, momento di partenza, poi riparte.
	BandVisitService.tick(ctx.game_data, ctx.world, now, effects, ctx.individuals)
	# Casse di spedizione (2026-12-13): merce promessa fuori dal magazzino, ritorno a fine accordo, consegne chiuse.
	ShippingCrateService.sync(ctx.world, ctx.game_data, ctx.individuals)
	# Banda in sosta (2026-12-07): nessuno le sta entro 5 microcelle, niente lavori lì vicino.
	BandRaidService.keep_clear_of_camp(ctx, effects)
	# Ferite gravi (2026-12-07, passo 2b.4): un giorno sotto il 20% senza medicare = morto per le ferite.
	BandFightService.tick_critical(ctx.individuals, ctx.world, ctx.game_data, now)
	# Chi aspetta un attrezzo per produrre (2026-10-23): riprova a prenderlo in deposito.
	for created in ToolFetchService.retry_waiting_fetches(ctx):
		effects.wire_storage_task(created["task"], created["member"])
		effects.refresh_panel(GameEffects.PanelKind.SELECTED_INDIVIDUAL)
	# Coordinatori ai punti di assegnazione (2026-10-09, CoordinatorService). Con la sola idea, anche senza punti
	# (2026-10-10): così, quando l'ultimo punto sparisce, chi va al punto o è in fila smette e il turno del coordinatore
	# finisce.
	# La funzione dell'età la memorizza CoordinatorService: statica, legata alla partita (mai a questo contesto temporaneo).
	if JobBoardService.is_idea_completed(ctx.folk):
		CoordinatorService.tick(ctx.game_data, ctx.world, ctx.individuals, now, GameContext.age_band_for.bind(ctx.game_data))


# Giro giornaliero (prima in GameScene._on_day_advanced, stesso ordine), dopo il calo giornaliero dell'Integrità
# (WorldTimeService, già girato).
static func tick_day(ctx: GameContext, effects: GameEffects) -> void:
	# Rifiuti del villaggio (2026-10-18): ogni 30 giorni, nelle Fosse o accanto al centro del villaggio.
	BuildingLifecycleService.produce_village_waste(ctx, effects)
	# Edificio dei pensieri troppo lontano dall'acqua (2026-11-01): avviso una volta per episodio.
	ThirstService.check_thought_building_water(ctx, effects)
	# Consigli strategici (2026-11-27): riquadro in alto a sinistra quando una condizione dura da troppo.
	StrategicHintService.check_daily(ctx, effects)
	# Gruppi di animali che frequentano il villaggio (2026-10-26): creati appena esiste un villaggio con centro.
	WildAnimalGroupService.ensure_groups(ctx)
	# Nascite, morti e partenze del gruppo (2026-10-27).
	WildAnimalGroupService.tick_day(ctx)
	# Visite spontanee del gruppo (2026-11-01, lupi L2).
	WildAnimalVisitService.tick_day(ctx)
	# Vecchiaia, guarigione, cucciolate e partenze degli animali domestici (2026-11-03, cane passi 4 e 5).
	DomesticAnimalLifeService.tick_day(ctx, effects)
	# Specie domestiche estinte, animali e piante (2026-11-17): avviso in campanella.
	DomesticExtinctionService.check_daily(ctx, effects)
	# Prede vive macellate per mancanza di posto (2026-11-18): una notifica al giorno.
	LiveCatchNoticeService.flush_daily(ctx, effects)
	# Mandrie della fauna ad hoc che cambiano cella nel loro riquadro (2026-10-31, piano fauna passo 1b).
	WildFaunaService.tick_day(ctx)
	# Crollo a Integrità zero (2026-10-10).
	BuildingLifecycleService.collapse_ruined_buildings(ctx, effects)
	# Case danneggiate (2026-10-10, effetti passo 5): sfratto di chi è in più, poi riassegnazione.
	BuildingLifecycleService.evict_damaged_house_overflow(ctx, effects)
	# Pezzi dovuti degli ordini di produzione riallineati alle Task vive (2026-10-18, blocco 5e — prima in scena dopo tick_day).
	JobWorkScanService.reconcile_all_production_units(ctx.world, ctx.individuals)
	# Cantieri che hanno raggiunto i giorni minimi di costruzione (2026-10-18, blocco 5e): completati, poi la scena esegue
	# il percorso del completamento (effetto building_completed).
	for matured_building in BuildingLifecycleService.complete_matured_constructions(ctx.world):
		effects.building_completed(matured_building)


# Giro annuale (2026-10-18, blocco 5e — prima in GameScene._on_year_rolled_over), al cambio d'anno dell'orologio:
#   - valori assoluti R/C/P dei villaggi (+ somma dei raggi effettivi di questo momento, regola 1 del 2026-10-12).
# Le serie di fine anno delle statistiche (anche influenze ed edifici) le registra StatisticsSnapshotService, chiamato da
# GameTimeService subito dopo questo giro.
# Pannelli di popolazione, individuo selezionato ed edifici rinfrescati come rete di sicurezza periodica.
static func tick_year(ctx: GameContext, effects: GameEffects) -> void:
	VillageInfluenceService.apply_annual_growth(ctx.folk, ctx.world)
	effects.refresh_panel(GameEffects.PanelKind.POPULATION)
	effects.refresh_panel(GameEffects.PanelKind.SELECTED_INDIVIDUAL)
	effects.refresh_panel(GameEffects.PanelKind.BUILDINGS)
