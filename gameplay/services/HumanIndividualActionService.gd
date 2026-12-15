class_name HumanIndividualActionService
extends RefCounted

# Emesso QUANDO Building.is_awaiting_material passa da false a true — SOLO la transizione, MAI ad
# ogni tentativo fallito successivo (2026-09-14, richiesta utente — segnalazione player per un
# cantiere bloccato per mancanza di materiale) — vedi _resolve_material_shortage per il punto
# esatto in cui scatta. GameScene (che possiede sia questa istanza, individual_action_service, sia
# notification_popup) si collega una volta in _ready(), stesso principio già seguito per
# GameTimeService.individual_resource_decayed -> GameScene._on_individual_resource_decayed
# (l'unico altro segnale di dominio che già finisce in un popup) — non un nuovo canale, la stessa
# convenzione. Portare un segnale (non una chiamata diretta a NotificationPopup) mantiene questo
# service ignaro di UI/NotificationPopup, esattamente come richiesto per ogni altro *Service del
# progetto.
signal building_material_blocked(building: Building)

# Emesso QUANDO _handle_pending_warehouse_search scarta DAVVERO il carico di un individuo per
# mancanza di destinazione (2026-09-14, richiesta utente — step C del piano "rerouting": "rendiamo
# esplicito il discard con un simbolo sulla mappa") — copre ENTRAMBI gli scenari B1/B2 di quella
# funzione (nessun candidato trovato, sia per una ricerca iniziale sia per un re-routing), stesso
# unico punto in cui individual.discard_carried_resource() viene chiamato da questo file. Portato
# come segnale (non una chiamata diretta a un effetto visivo) per lo stesso motivo di
# building_material_blocked sopra: questo service resta ignaro di GameScene/MicroCellRenderer,
# chi ascolta decide come e se reagire visivamente. resource_name/quantity passati ESPLICITI (non
# letti da individual dopo il fatto, che discard_carried_resource() ha già azzerato) — sono gli
# stessi valori locali già risolti da search["resource_name"]/search["quantity"] in
# _handle_pending_warehouse_search, il vero residuo scartato.
signal carried_resource_discarded(individual: HumanIndividual, resource_name: String, quantity: int)

# Macellazione dopo la caccia (2026-09-26, richiesta utente): una caccia conclusa con la preda uccisa chiede di
# accodare la macellazione della carcassa appena creata. `carcass` = {"macro_x", "macro_y", "micro_x", "micro_y",
# "id"} (HuntService.CONTEXT_PENDING_BUTCHER). Segnale e non assegnazione diretta: costruire la Task, controllare
# lama e coda e mostrare l'icona spetta a chi ascolta (GameScene._on_butcher_after_hunt_requested).
signal butcher_after_hunt_requested(individual: HumanIndividual, carcass: Dictionary)
# Caccia di gruppo (2026-11-11): macellazione finita, i compagni di caccia aiutano a portare i prodotti
# (ButcherAction.CONTEXT_PENDING_HELPERS). Decide chi ascolta (GameScene -> WorkFollowUpService.butcher_helpers).
signal butcher_helpers_requested(individual: HumanIndividual, request: Dictionary)

# Trasporto di un mucchio a terra al magazzino (2026-09-27, richiesta utente — generico, oggi usato dalla demolizione):
# uno step chiede di accodare allo stesso individuo "porta il mucchio al magazzino" scrivendo in context
# CONTEXT_PENDING_GROUND_PILE_HAUL = {"macro_x", "macro_y", "micro_x", "micro_y"} (microcella del mucchio). Stesso
# schema della macellazione dopo la caccia: segnale, e la Task la costruisce chi ascolta
# (GameScene._on_ground_pile_haul_requested).
signal ground_pile_haul_requested(individual: HumanIndividual, pile_ref: Dictionary)
# Punti addomesticazione da assegnare (CONTEXT_PENDING_DOMESTICATION_POINTS): {specie domestica: punti}.
signal domestication_points_earned(individual: HumanIndividual, points: Dictionary)
# Risorse raccolte da terra in una tappa (2026-11-15): la scena ne fa scattare la scoperta alla prima raccolta.
signal terrain_resources_collected(individual: HumanIndividual, resource_names: Array)
# Caccia (diretta o in zona) interrotta per un motivo da mostrare al giocatore (2026-10-01: nessuna arma da caccia
# rimasta). `message` già tradotto; GameScene lo mostra come i rifiuti dei comandi.
signal hunt_ended_with_message(individual: HumanIndividual, message: String)
# Serie di cacce fino a un limite di carne (2026-10-01): una macellazione della serie è finita sotto il limite; GameScene
# accoda una nuova caccia nella stessa zona (o chiude la serie se la zona non c'è più o manca il coltello).
signal hunt_zone_series_continue_requested(individual: HumanIndividual, series: Dictionary)
# Serie di cacce finita (2026-10-09, per gli ordini di caccia del cassetto): `reason` HuntZoneService.SERIES_END_COMPLETE
# (carne consegnata fino al limite, a fine macellazione) o SERIES_END_NO_PREY (uscita finita dopo PatrolAreaAction.PATROL_DAYS_WITHOUT_PREY_LIMIT giorni senza prede).
signal hunt_zone_series_ended(individual: HumanIndividual, series: Dictionary, reason: String)
# Serie di estrazioni in zona (2026-10-05): la consegna dell'ultima estrazione è finita e il mucchio è vuoto — GameScene
# accoda l'estrazione successiva (o chiude la serie se non può partire).
signal quarry_zone_series_continue_requested(individual: HumanIndividual, series: Dictionary)
# Serie di tagli in zona (2026-10-06): taglio successivo dopo l'ultima consegna a mucchio vuoto (_continue_cut_zone_series).
signal cut_zone_series_continue_requested(individual: HumanIndividual, series: Dictionary)
# Serie di pesca in zona (2026-10-31): una Task della serie è finita (consegna fatta o punto vuoto); GameScene accoda la
# pesca successiva o chiude la serie (WorkFollowUpService.continue_fish_series).
signal fish_zone_series_continue_requested(individual: HumanIndividual, series: Dictionary)
# Cantiere nel bosco (2026-10-18): la pulizia ha trovato piante vive; la scena fa tagliare il costruttore (se ha l'ascia) o
# chiama postpone_for_site_cut.
signal site_cut_requested(individual: HumanIndividual, task: Task, site: Building)
# Detriti dei ceppi rimasti nel cantiere (2026-10-18): la scena fa sgomberare il costruttore (con una Fossa con posto) o
# chiama postpone_for_site_debris.
signal site_debris_requested(individual: HumanIndividual, task: Task, site: Building)
# Macellazione con destinazione una postazione di lavorazione (essiccatoio, affumicatoio — 2026-10-03): nessuna
# postazione di quel tipo ha posto per `resource_name` (carne o pelli) e la risorsa ripiega sul magazzino. Una volta per
# Task e per risorsa (CONTEXT_PROCESSING_FULL_NOTIFIED); GameScene mostra il popup con il nome dell'edificio di
# `destination` (ButcherDestinationService).
signal processing_station_full(individual: HumanIndividual, resource_name: String, destination: String)
# Risorse già segnalate con processing_station_full in questa Task (Array di nomi, nel context: regge il salvataggio).
# Stessa chiave di quando valeva solo per l'essiccatoio, così le Task salvate allora la ritrovano.
const CONTEXT_PROCESSING_FULL_NOTIFIED := "drying_full_notified"
const CONTEXT_PENDING_GROUND_PILE_HAUL := "pending_ground_pile_haul"
# Punti addomesticazione guadagnati nello step (2026-11-12, animali catturati vivi arrivati in tettoia, KeepAnimalAction):
# {specie domestica: punti}. Li assegna GameScene (domestication_points_earned), con la scoperta al superamento della soglia.
const CONTEXT_PENDING_DOMESTICATION_POINTS := "pending_domestication_points"
# Messaggio da mostrare al giocatore quando la Task si chiude per CONTEXT_PENDING_TASK_ABORT (2026-10-04 — raccolta da un
# mucchio senza deposito con posto): testo già tradotto, consumato insieme all'abort e mostrato con task_message_requested.
const CONTEXT_PENDING_PLAYER_MESSAGE := "pending_player_message"
# Messaggio per il giocatore da una Task chiusa (2026-10-04, CONTEXT_PENDING_PLAYER_MESSAGE): GameScene lo mostra come i
# rifiuti dei comandi.
signal task_message_requested(individual: HumanIndividual, message: String)
# Ferita da lavoro (2026-10-25, InjuryRollService): `condition_id` appena presa a fine azione, `activity_key` = chiave di
# traduzione dell'attività ("cacciando"). GameScene mostra il messaggio.
signal injury_occurred(individual: HumanIndividual, condition_id: String, activity_key: String)
# Materiali troppo pesanti (2026-10-16, richiesta utente): chi costruisce o ripara `building` non porta nemmeno un'unità
# di `names` (MaterialSupplyService.get_uncarryable_materials) e non ha altro da portare. GameScene rimette il lavoro in
# coda (lo prenderà solo chi può portarli) e mostra il messaggio "non ha spazio per trasportare". Una volta per Task
# (CONTEXT_TOO_HEAVY_RELEASED).
signal material_too_heavy(individual: HumanIndividual, building: Building, names: Array[String])
const CONTEXT_TOO_HEAVY_RELEASED := "material_too_heavy_released"

# Servizio single-responsibility (stesso pattern di HumanIndividualMovementService, stesso
# livello/cartella): applica lo step ATTIVO della Task corrente di un HumanIndividual
# (individual.current_task), se presente — costo/recupero di stamina E happiness (2026-09-13,
# richiesta utente — secondo meccanismo parallelo, vedi Action.get_happiness_delta) per questo
# istante, poi verifica se quello step è concluso e fa avanzare la Task di conseguenza. Girato ogni
# frame da GameScene._process, DOPO individual_movement_service.advance_movement (vedi lì per il
# perché dell'ordine: WalkAction.get_stamina_delta calcola la distanza percorsa confrontando
# individual.position con l'ultima nota, quindi deve leggere la position già aggiornata di questo
# frame — e advance_movement NON chiama più individual.stop() all'arrivo, vedi lì: è QUESTO
# servizio, non quello, a decidere quando una Task è davvero conclusa).
#
# current_happiness è clampata a 0 verso il basso (2026-09-19, richiesta utente: nessun parametro
# vitale scende sotto 0; prima poteva andare in negativo) — l'auto-interrupt quando si esaurisce
# arriverà in uno step successivo. Il tetto massimo GIORNALIERO (non per-frame) resta responsabilità di
# HumanStaminaIndividualService/HumanVitalsIndividualService, mai di questo servizio.
# current_stamina INVECE è clampata a 0 verso il basso qui sotto (richiesta utente — blocco task
# sotto la soglia di Emergency Rest): non deve mai scendere sotto zero, altrimenti il rapporto
# current_stamina/max_stamina usato da _resolve_active_stamina_need_priority/can_assign_task
# risulterebbe negativo invece di restare fermo a 0.0.

# Sistema di interrupt/coda da stamina critica (2026-09-13, richiesta utente) — soglie sul
# rapporto current_stamina/max_stamina, valutate OGNI frame per l'individuo attivo (vedi
# _resolve_active_stamina_need_priority/_handle_stamina_interrupt sotto). Numero più BASSO =
# priorità più urgente, STESSO significato/STESSI valori di Task.interrupt_priority (10 =
# emergency_rest.tres, 30 = rest.tres, passo 10 per lasciare spazio ai bisogni futuri come fame e sete) — le due soglie sotto sono la fonte di verità che decide
# QUANDO ciascuna delle due priorità è "attiva", non duplicate altrove.
const STAMINA_EMERGENCY_REST_THRESHOLD: float = 0.05
const STAMINA_REST_THRESHOLD: float = 0.20

# Priorita' di interrupt delle due Task-bisogno di stamina (2026-09-19, richiesta utente): rinumerate da
# 1/2 a 10/30 (passo 10, spazio per i bisogni futuri: fame, sete). Devono coincidere con
# interrupt_priority di emergency_rest.tres e rest.tres. Numero piu' BASSO = piu' urgente. Usate da
# _resolve_active_stamina_need_priority, dai confronti in _handle_stamina_interrupt/
# resolve_idle_individual e da HumanIndividual.can_assign_task (soglia di emergenza).
const INTERRUPT_PRIORITY_EMERGENCY_REST: int = 10
const INTERRUPT_PRIORITY_REST: int = 30

# Priorita' di interrupt del bisogno di PROVVISTE (2026-09-19, richiesta utente): stesso schema di
# quelle di stamina sopra, in un blocco a se' (mai fuso con esse): UNA sola priorita', l'emergenza
# restock (20), tra Emergency Rest (10) e Rest (30). Numero piu' BASSO = piu' urgente. Il rifornimento
# NON emergenziale non e' un bisogno-interrupt: sara' una Task perditempo (leisure_restock) con
# interrupt_priority -1, come wander e leisure_rest. Letta da _resolve_active_food_need_priority, da HumanIndividual.can_assign_task e dagli agganci
# automatici (_handle_food_interrupt, resolve_idle_individual) che assegnano emergency_restock.
const INTERRUPT_PRIORITY_EMERGENCY_RESTOCK: int = 20
# Bere urgente (2026-10-30, sete — emergency_drink.tres, ThirstService): più urgente del cibo, meno del riposo d'emergenza.
const INTERRUPT_PRIORITY_EMERGENCY_DRINK: int = 15
# Fuga dal pericolo (2026-10-30, lupi L5a — flee.tres, DangerFleeService): più urgente di ogni bisogno, quindi nessun
# bisogno la interrompe, e ammessa anche sotto la soglia di stamina e da malati (HumanIndividual.get_assign_rejection_reason).
const INTERRUPT_PRIORITY_FLEE: int = 5

# Soglia di autonomia delle provviste, in giorni (food_calories_held / consumo calorico giornaliero):
# fino a questa (compresa) e' emergenza.
const FOOD_AUTONOMY_EMERGENCY_DAYS: float = 1.0
# Tolleranza sul confronto dell'emergenza (2026-09-19): l'autonomia e' un rapporto di float e le
# calorie scendono per sottrazioni ripetute, quindi "esattamente 1 giorno" puo' risultare 1.0000000002.
# Senza tolleranza il confronto <= mancherebbe proprio il caso che deve scattare.
const FOOD_AUTONOMY_EPSILON: float = 0.001
# Haul di cibo con la fame addosso (2026-11-03, richiesta utente — _can_eat_from_harvest): si prosegue fino alla raccolta
# solo con la riserva corporea almeno a questa frazione; sotto, l'interruzione di sempre.
const FOOD_HAUL_MIN_RESERVE_RATIO: float = 0.5

# `world` (2026-09-09, richiesta utente — nato per il re-routing UnloadAction su magazzino pieno,
# poi GENERALIZZATO alla ricerca magazzino post-PickUp, vedi _handle_pending_warehouse_search
# sotto) — DEVIAZIONE rispetto alla firma precedente (solo individual/delta): necessario per passare
# a WarehouseSelectionService.find_best, che deve conoscere World.buildings per scegliere un
# magazzino. Default null (non `world: World` obbligatorio) così qualunque futuro chiamante che non
# ha ancora un World a portata di mano non rompe la compilazione — _handle_pending_warehouse_search
# tratta world null come "nessun candidato disponibile" (stesso comportamento del ramo "nessun
# magazzino trovato", vedi lì), mai un crash. UNICO call site oggi: GameScene._process, che passa
# macro_world.
#
# `game_data` (2026-09-13, richiesta utente, sistema di interrupt/coda da stamina critica) — STESSA
# DEVIAZIONE/STESSO principio di `world` sopra: necessario per risolvere l'age_band dell'individuo
# (vedi _resolve_age_band sotto) quando questo service assegna da sé una Task-bisogno tramite
# NeedTaskAssignmentService, che richiede un age_band per individual.assign_task(). Default null —
# se assente, l'intero sistema di interrupt automatico resta disattivato per questa chiamata
# (_handle_stamina_interrupt/_handle_task_completion_need_and_queue tornano no-op), mai un crash:
# stesso comportamento "difensivo, non un caso reale" già riservato a world null sopra. UNICO call
# site oggi: GameScene._process, che passa il proprio game_data.
func apply_action(individual: HumanIndividual, delta: float, world: World = null, game_data: GameData = null) -> void:
	# Fallback di rest implicito RIMOSSO (2026-09-12, richiesta utente — "un individuo senza
	# current_task valida deve semplicemente non fare nulla qui: nessun recupero automatico, nessun
	# consumo automatico"). Un individuo con current_task null/conclusa resta a stamina invariata
	# indefinitamente finché non gli viene assegnata manualmente una nuova Task — il vero recupero
	# stamina tornerà a breve dentro una Rest Task esplicita (Walk verso casa + RestAction), non
	# più come fallback implicito di questa funzione. Verificato (indagine dedicata, giro
	# precedente): ogni lettore di current_task/current_action nel codebase è già null-safe, e
	# questo era l'UNICO punto dell'intero progetto che rigenerava current_stamina — rimuoverlo
	# senza sostituto è quindi una regressione di gameplay attesa/temporanea, non un bug.
	if individual.current_task == null or individual.current_task.is_finished():
		return
	# Avanzamento automatico Task (2026-09-07, richiesta utente, introdotto insieme a Task) —
	# applica lo step ATTIVO (mai la Task intera: Task non sa nulla di stamina, vedi Task.gd), poi
	# se quello step è concluso fa avanzare l'indice: se la Task risulta conclusa DOPO l'avanzamento
	# ferma per davvero l'individuo (stop(), che azzera is_moving/current_task — vedi HumanIndividual.
	# gd), altrimenti attiva subito il nuovo step attivo (activate(), vedi Action.gd/WalkAction.gd)
	# così il movimento prosegue senza soluzione di continuità verso la destinazione successiva,
	# nello stesso frame in cui il precedente è arrivato — nessun frame "fermo" in mezzo.
	# `task` tenuto in una variabile locale (2026-09-07, necessario per il log di costo sotto):
	# individual.stop() azzera individual.current_task, quindi senza questo riferimento la Task non
	# sarebbe più raggiungibile nel momento in cui va stampato il suo riepilogo costi.
	var task := individual.current_task

	# Fabbisogno materiale (2026-09-13, richiesta utente — Build Task collegata a un vero
	# fabbisogno di materiale) — controllato QUI, PRIMA di risolvere `action`/calcolare qualunque
	# delta di questo frame: se SetupSiteAction.activate() ha scritto una richiesta (vedi
	# SetupSiteAction.gd per il perché "ad ogni attivazione", non solo la prima), questo step non
	# deve accumulare NULLA questo frame. A differenza di _handle_stamina_interrupt (valutato DOPO i
	# delta, righe sotto), questo va PRIMA: quel meccanismo reagisce a uno stato che è già maturato
	# questo frame, questo invece deve IMPEDIRE che una Action bloccata maturi alcunché. Non ritorna nulla
	# (2026-09-20): non riassegna mai individual.current_task, quindi `task` resta valido.
	_handle_pending_material_shortage(individual, task, world, game_data)
	# La Build è appena andata in coda per far partire un ordine del giocatore (_yield_after_supply_delivery): il
	# resto di questo frame non riguarda più `task`.
	if individual.current_task != task:
		return
	# Cantiere nel bosco (2026-10-18): piante vive alla pulizia -> la scena decide (taglia lui o si rimanda).
	if task.context.has(ClearAction.CONTEXT_PENDING_SITE_CUT):
		var site := _find_building_by_id(world, int(task.context[ClearAction.CONTEXT_PENDING_SITE_CUT]))
		task.context.erase(ClearAction.CONTEXT_PENDING_SITE_CUT)
		if site != null:
			site_cut_requested.emit(individual, task, site)
		if individual.current_task != task:
			return
	# Detriti sul cantiere (2026-10-18): prima lo sgombero -> la scena decide (sgombera lui o si rimanda).
	if task.context.has(BuildAction.CONTEXT_PENDING_SITE_DEBRIS):
		var debris_site := _find_building_by_id(world, int(task.context[BuildAction.CONTEXT_PENDING_SITE_DEBRIS]))
		task.context.erase(BuildAction.CONTEXT_PENDING_SITE_DEBRIS)
		if debris_site != null:
			site_debris_requested.emit(individual, task, debris_site)
		if individual.current_task != task:
			return
	# Prodotti finiti pieni a metà ordine con "Porta al deposito" (2026-10-08, ProduceAction): giro di consegna.
	_handle_pending_output_delivery(individual, task, world)

	var action := task.get_current_action()
	var stamina_delta := action.get_stamina_delta(individual, task.context, delta)
	individual.current_stamina = max(individual.current_stamina + stamina_delta, 0.0)
	# happiness (2026-09-13, richiesta utente) — STESSO ciclo/STESSO frame di stamina sopra, secondo
	# metodo parallelo e indipendente (vedi Action.get_happiness_delta per il perché non è un
	# secondo valore di ritorno dello stesso metodo). Nessun clamp qui: stesso principio di stamina
	# sopra, il tetto giornaliero vive in HumanVitalsIndividualService, non per-frame.
	var happiness_delta := action.get_happiness_delta(individual, task.context, delta)
	# Mai sotto zero (2026-09-19, richiesta utente: nessun parametro vitale puo' andare sotto 0), come
	# current_stamina sopra. Il tetto massimo resta quello giornaliero.
	individual.current_happiness = maxf(individual.current_happiness + happiness_delta, 0.0)

	# Step concluso in questo tick (2026-11-21, richiesta utente — lancia persa a caccia): si chiude PRIMA dei bisogni qui
	# sotto. Uno step istantaneo (ThrowAction) produce il suo effetto dentro get_stamina_delta e lascia nel context le
	# richieste che solo finish_current_step consuma (recupero dell'arma, macellazione): un bisogno valutato prima le
	# lasciava in sospeso con lo step già sparito — la lancia, che vive solo nel recupero, si perdeva. Ora lo step si chiude,
	# i seguiti entrano nella Task e il bisogno scatta al frame dopo, sullo step successivo (la sospensione lo conserva).
	var step_completed := action.is_complete(individual, task.context)
	if not step_completed and _handle_needs_and_hunt_limit(individual, task, action, delta, world, game_data):
		return

	# Accumulo costo per-step (2026-09-07, richiesta utente; happiness aggiunta 2026-09-13) — stessi
	# stamina_delta/happiness_delta/delta appena applicati sopra, nessun ricalcolo: vedi Task.
	# record_step_cost/print_cost_summary.
	task.record_step_cost(stamina_delta, happiness_delta, delta)
	if step_completed:
		# Tempo REALE dello step appena concluso (2026-09-20, richiesta utente): DOPO record_step_cost (l'ultimo
		# delta e' gia' incluso), PRIMA di finish_current_step (che avanza current_step_index).
		if DebugLogging.ENABLED and DebugLogging.SHOW_ACTION_TIME_LOGS:
			_log_action_time(individual, task, action)
		finish_current_step(individual, task, world, game_data)


# Bisogni che interrompono la Task in corso e limite dei giorni senza catture della caccia in zona, nell'ordine di sempre.
# true = la Task corrente è stata sostituita o chiusa: `task`/`action` non valgono più per questo frame.
func _handle_needs_and_hunt_limit(
	individual: HumanIndividual, task: Task, action: Action, delta: float, world: World, game_data: GameData
) -> bool:
	# Interrupt/coda da bisogno stamina (2026-09-13, richiesta utente) - valutato SUBITO DOPO i due
	# delta di apply_action (stesso frame, stessa lettura di current_stamina appena aggiornata), solo se
	# lo step non si è concluso in questo frame (2026-11-21), PRIMA di record_step_cost: se scatta, individual.current_task punta ORA a una
	# Task-bisogno diversa da `task` - `task`/`action` locali sono a questo punto riferimenti alla
	# Task VECCHIA (scartata o messa in coda), quindi ritorna immediatamente per non continuare a
	# operare su di loro in questo stesso frame. La nuova Task-bisogno riceve il proprio primo
	# apply_action dal prossimo frame, stesso principio gia' in uso per un normale cambio di step
	# (activate() ora, delta dal prossimo giro del ciclo).
	if _handle_stamina_interrupt(individual, task, world, game_data):
		return true
	# Sete (2026-10-30): bere urgente, blocco a sé come le provviste sotto (ThirstService.handle_interrupt esce al primo
	# confronto finché l'acqua è sopra la soglia d'emergenza).
	if ThirstService.needs_emergency_drink(individual) and game_data != null 			and ThirstService.handle_interrupt(individual, task, _resolve_age_band(individual, game_data)):
		return true
	# Bisogno di PROVVISTE (2026-09-19, richiesta utente): blocco a se', MAI fuso con quello di stamina
	# sopra (come dice il commento su _resolve_active_stamina_need_priority). Stesso schema: bool di
	# ritorno, true se ha sostituito individual.current_task.
	if _handle_food_interrupt(individual, task, world, game_data):
		return true
	# Caccia in zona (2026-10-10): giorni senza catture dell'uscita, con la chiusura durante l'inseguimento.
	return _tick_zone_hunt_without_capture(individual, task, action, delta, world, game_data)


# Log [ACTION TIME] (DebugLogging.SHOW_ACTION_TIME_LOGS): nome dell'azione (get_script().get_global_name(), come
# Task.print_cost_summary), giorni di gioco trascorsi nello step (Task.step_days_elapsed, il valore accumulato da
# record_step_cost, quindi il tempo effettivamente maturato e non la stima di activate) e i secondi reali che
# corrispondono a velocita' 1x (GameClockController.SECONDS_PER_DAY_BY_SPEED[X1]; a 2x/4x/X8 vanno divisi per 2/4/8).
func _log_action_time(individual: HumanIndividual, task: Task, action: Action) -> void:
	var step_index: int = task.current_step_index
	var days_elapsed: float = task.step_days_elapsed[step_index] if step_index >= 0 and step_index < task.step_days_elapsed.size() else 0.0
	var seconds_at_1x: float = days_elapsed * GameClockController.SECONDS_PER_DAY_BY_SPEED[GameClockController.Speed.X1]
	print("[ACTION TIME] #%d %s: %s (step %d/%d di '%s') - %.4f giorni = %.3f s a 1x" % [
		individual.id, individual.name, action.get_script().get_global_name(), step_index + 1, task.steps.size(),
		task.task_name, days_elapsed, seconds_at_1x
	])


# ESTRATTA (2026-09-16, richiesta utente, fix bordo macrocella per le task perditempo) dal corpo
# del blocco `if action.is_complete(...)` di apply_action sopra — STESSO comportamento esatto,
# nessun cambio: SECONDO chiamante ora GameScene._block_border_crossing, che la richiama per le
# SOLE task perditempo (TaskDefinition.is_idle_activity, vedi task_definition.gd) quando il
# movimento viene bloccato al bordo di una macrocella (macrocella inesistente o ingresso in
# acqua) — in quel caso la gamba bloccata viene trattata come conclusa, STESSA identica sequenza
# di chiusura/avanzamento di un arrivo naturale (skill growth/chiusura Task/fallback perditempo
# inclusi se era l'ultima gamba), invece di lasciare l'individuo bloccato per sempre. Per ogni
# altra Task questo metodo continua a essere raggiunto SOLO da qui sotto, in apply_action, quando
# is_complete() è davvero vero — comportamento sul bordo bloccato INVARIATO per loro (nessuna
# chiamata a questo metodo da _block_border_crossing per una Task non idle, vedi quel file).
#
# Ferite da lavoro (2026-10-25, richiesta utente): DOPO tutta la chiusura dello step (effetti di completamento della Task
# compresi, se era l'ultimo) un tiro sul rischio dell'azione (InjuryRollService). Ferita presa: messaggio
# (injury_occurred) e a letto (SicknessService.on_bedridden), che chiude come H quello che il pipottino fa adesso. Niente
# tiro per uno step chiuso da un abbandono (CONTEXT_PENDING_TASK_ABORT: bersaglio sparito, nessun lancio vero).
func finish_current_step(individual: HumanIndividual, task: Task, world: World, game_data: GameData) -> void:
	var action := task.get_current_action()
	var aborted := task.context.has(CONTEXT_PENDING_TASK_ABORT)
	_finish_current_step(individual, task, world, game_data)
	if aborted:
		return
	var injury := InjuryRollService.roll_after_action(individual, action, task.context, game_data)
	if injury.is_empty():
		return
	injury_occurred.emit(individual, String(injury["condition_id"]), String(injury["activity"]))
	var ctx := GameContext.new()
	ctx.game_data = game_data
	ctx.world = world
	ctx.individuals = GameSettings.active_human_individuals
	ctx.folk = individual.folk_ref
	SicknessService.on_bedridden(ctx, individual, GameEffects.new())


func _finish_current_step(individual: HumanIndividual, task: Task, world: World, game_data: GameData) -> void:
	var action := task.get_current_action()
	# on_complete() (2026-09-07, richiesta utente, introdotta con ThinkAction) — SEMPRE PRIMA di
	# advance_to_next_step()/stop(): quello che uno step lascia sull'individuo al proprio termine
	# (es. ThinkAction -> individual.pending_thought = true) deve essere scritto mentre quello
	# step è ancora "il current" per costruzione, non dopo che la Task è già passata oltre.
	action.on_complete(individual, task.context)
	# Pitture rupestri (2026-12-13): fine di un tratto di passeggiata o esplorazione vicino a una roccia dipinta viva.
	InspirationService.on_step_finished(individual, task, action, world)
	# Riparazione finita (2026-10-10, materiali della Ripara — passo 5): il contenitore deve restare vuoto; un avanzo va a
	# terra (GroundPileService.drop_repair_materials). Non a un abbandono: lì materiali e piano restano sull'edificio.
	if action is RepairAction and (action as RepairAction).target_building != null and action.is_target_valid() \
			and not (action as RepairAction).target_building.repair_materials.is_empty() \
			and not task.context.has(CONTEXT_PENDING_TASK_ABORT):
		GroundPileService.drop_repair_materials(game_data, (action as RepairAction).target_building, world)
	# Ricerca magazzino (2026-09-09, richiesta utente — nata come re-routing UnloadAction su
	# magazzino pieno, poi GENERALIZZATA per servire anche la ricerca iniziale post-PickUp di
	# haul_resource, stesso canale/stesso Dictionary per entrambe, vedi _handle_pending_
	# warehouse_search sotto) e "cammina via" dopo un deposito riuscito (vedi _handle_pending_
	# walk_away sotto) — ENTRAMBE DOPO on_complete(), PRIMA di advance_to_next_step(): quello che
	# uno step ha appena scritto in context va consumato mentre è ancora "il current" per
	# costruzione, accodando eventuali nuovi step alla Task corrente PRIMA che l'indice avanzi,
	# così is_finished()/il nuovo current_action sotto vedono già i nuovi step come parte della
	# stessa Task, mai una Task separata. Ordine fra le due chiamate irrilevante in pratica: sono
	# mutuamente esclusive per costruzione (pending_warehouse_search lo scrive solo un deposito
	# NON riuscito/ricerca iniziale, pending_walk_away_position solo un deposito RIUSCITO — mai
	# entrambe nello stesso passaggio, vedi unload_action.gd). Per le task perditempo (secondo
	# chiamante, bordo bloccato) questi tre handler sono no-op garantiti: nessuno dei loro step
	# (Walk/Run/LookAround/Rest/Jump) scrive mai queste chiavi di context.
	_handle_pending_haul_zone_search(individual, task, world)
	_handle_pending_warehouse_search(individual, task, world)
	_handle_pending_thought_target_search(individual, task, world)
	_handle_pending_warehouse_restock(individual, task, world, game_data)
	_handle_pending_walk_away(task)
	_eat_after_pickup_if_hungry(individual, task, action, game_data)
	# Caccia (2026-09-26): recupero dell'arma scagliata e riavvicinamento chiesti da AimAction/ThrowAction/
	# RecoverWeaponAction (step aggiunti subito dopo quello corrente), poi chiusura anticipata chiesta da uno
	# step o dal tetto dei riavvicinamenti.
	_handle_pending_hunt_weapon_recovery(individual, task)
	_handle_pending_hunt_reapproach(individual, task)
	_handle_pending_hunt_butcher(individual, task)
	_handle_pending_butcher_helpers(individual, task)
	_handle_pending_hunt_zone_prey(individual, task)
	_handle_pending_ground_pile_haul(individual, task)
	# Semi raccolti (2026-11-13, piante): unità -> punti col resto in GameData, poi insieme agli altri punti.
	if task.context.has(DomesticPlantCalculator.CONTEXT_PENDING_HARVEST_UNITS):
		var harvested: Dictionary = task.context[DomesticPlantCalculator.CONTEXT_PENDING_HARVEST_UNITS]
		task.context.erase(DomesticPlantCalculator.CONTEXT_PENDING_HARVEST_UNITS)
		DomesticPlantCalculator.add_pending_points(task.context,
			DomesticPlantCalculator.units_to_points(GameSettings.active_game_data, harvested))
	if task.context.has(PickUpAction.CONTEXT_PENDING_TERRAIN_COLLECTED):
		var gathered: Array = task.context[PickUpAction.CONTEXT_PENDING_TERRAIN_COLLECTED]
		task.context.erase(PickUpAction.CONTEXT_PENDING_TERRAIN_COLLECTED)
		terrain_resources_collected.emit(individual, gathered)
	if task.context.has(CONTEXT_PENDING_DOMESTICATION_POINTS):
		var earned: Dictionary = task.context[CONTEXT_PENDING_DOMESTICATION_POINTS]
		task.context.erase(CONTEXT_PENDING_DOMESTICATION_POINTS)
		domestication_points_earned.emit(individual, earned)
	# Riempimento delle giare (2026-11-06): giara riposta e altre da riempire -> il viaggio successivo in coda allo stesso
	# compito, prima che l'indice avanzi.
	if task.context.has(WaterJarService.CONTEXT_PENDING_NEXT_TRIP):
		task.context.erase(WaterJarService.CONTEXT_PENDING_NEXT_TRIP)
		WaterJarService.append_next_trip(individual, task, world)
	# Zuppa di casa (2026-11-07): dopo una tappa con qualcosa ancora da prendere, la tappa successiva subito dopo.
	if task.context.has(HomeSoupService.CONTEXT_PENDING_NEXT_STOP):
		task.context.erase(HomeSoupService.CONTEXT_PENDING_NEXT_STOP)
		HomeSoupService.insert_next_stop(individual, task, world)
	# Avviso del riempimento senza chiusura del compito (serie finita o giara riportata vuota): mostrato subito.
	if WaterJarService.is_fill_task(task) and task.context.has(CONTEXT_PENDING_PLAYER_MESSAGE) \
			and not task.context.has(CONTEXT_PENDING_TASK_ABORT):
		var fill_message := String(task.context[CONTEXT_PENDING_PLAYER_MESSAGE])
		task.context.erase(CONTEXT_PENDING_PLAYER_MESSAGE)
		task_message_requested.emit(individual, fill_message)
	if task.context.has(CONTEXT_PENDING_TASK_ABORT):
		var abort_reason := String(task.context[CONTEXT_PENDING_TASK_ABORT])
		task.context.erase(CONTEXT_PENDING_TASK_ABORT)
		if task.context.has(CONTEXT_PENDING_PLAYER_MESSAGE):
			var player_message := String(task.context[CONTEXT_PENDING_PLAYER_MESSAGE])
			task.context.erase(CONTEXT_PENDING_PLAYER_MESSAGE)
			task_message_requested.emit(individual, player_message)
		# Caccia senza più armi (2026-10-01): messaggio e chiusura, anche in zona (niente pattuglia).
		var stopped_without_weapon := _report_hunt_without_weapon(individual, task)
		# Caccia in zona (2026-10-01): una preda persa durante l'inseguimento riporta alla pattuglia (step successivi
		# sostituiti) invece di chiudere; la Task prosegue sotto come dopo uno step normale.
		if stopped_without_weapon or not _redirect_zone_hunt_to_patrol(individual, task, action, task.current_step_index + 1, abort_reason):
			if HuntService.is_hunt_task(task):
				HuntService.log_event(individual, "caccia chiusa: %s." % abort_reason)
			elif DebugLogging.ENABLED and DebugLogging.SHOW_TASK_LIFECYCLE_LOGS:
				print("[TASK ABORT] Individuo #%d %s: Task '%s' chiusa — %s." % [individual.id, individual.name, task.task_name, abort_reason])
			# Stessa chiusura di un bersaglio non più valido (sotto): nessun effetto di completamento.
			_continue_hunt_zone_series(individual, task)
			_continue_quarry_zone_series(individual, task, game_data)
			_continue_cut_zone_series(individual, task, game_data)
			_continue_fish_zone_series(individual, task)
			_handle_task_completion_need_and_queue(individual, task, world, game_data)
			return
	task.advance_to_next_step()
	# Scarichi programmati rimasti senza carico (2026-09-27): saltati PRIMA del controllo di fine, così se erano gli
	# ultimi passi la Task si chiude qui normalmente (effetti di completamento, riepilogo costi).
	_skip_unloads_without_cargo(individual, task)
	# Passo "allontanati" con un seguito noto (2026-09-27): saltato allo stesso modo, il pipottino resta dov'è.
	_skip_walk_away_with_follow_up(individual, task)
	# Ordine del giocatore in attesa della consegna di rifornimento (2026-09-29, MaterialSupplyService.
	# CONTEXT_YIELD_AFTER_DELIVERY): appena completato un Unload del giro — o se il giro non c'è più (scartato alla
	# ripresa, dopo il Walk di ritorno al cantiere) — la Build va in coda e parte l'ordine. Solo a zaino vuoto: con un
	# avanzo da riportare al magazzino (Walk+Unload appena inseriti) si aspetta anche quello scarico.
	if task.context.has(MaterialSupplyService.CONTEXT_YIELD_AFTER_DELIVERY) and not task.is_finished() \
			and individual.carried_resources.is_empty() \
			and (action is UnloadAction or not MaterialSupplyService.is_in_supply_round(task)):
		_yield_after_supply_delivery(individual, task, world, game_data)
		return
	# Prelievo di rifornimento a vuoto (2026-11-07): si ripianifica dal magazzino, niente ritorno al cantiere a zaino vuoto.
	if _replan_after_empty_supply_retrieve(individual, task, action, world, game_data):
		return
	# Macellazione a più viaggi (2026-10-01): a fine giro, se il mucchio ha ancora prodotti, nuovo Walk + PickUp.
	if task.is_finished():
		_continue_butcher_pile_trips(individual, task, world, game_data)
	if task.is_finished():
		if DebugLogging.ENABLED and DebugLogging.SHOW_TASK_LIFECYCLE_LOGS:
			task.print_cost_summary(individual)
		# Punto ESATTO di completamento naturale con successo (2026-09-13, richiesta utente) —
		# QUI, non dentro individual.stop(): stop() è condiviso anche con l'interruzione
		# MANUALE (tasto H, vedi HumanIndividual.stop()), quindi non distingue da sé "arrivo
		# naturale" da "interrotta a metà" — is_finished() qui invece è vero SOLO quando tutti
		# gli step sono stati completati con successo. Garanzia "una volta sola": individual.
		# current_task cambia sempre (via _handle_task_completion_need_and_queue sotto, che
		# assegna una nuova Task-bisogno/riprende dalla coda/chiama stop()), quindi QUESTA
		# istanza di Task non è più raggiungibile da nessuna chiamata futura di apply_action —
		# lo stesso identico principio già sfruttato da print_cost_summary sopra.
		# Effetti del completamento su skill e parametri vitali: TaskCompletionEffectService (dati in
		# task_completion_effects.tres), non qui - questo servizio parla di singole Action.
		TaskCompletionEffectService.apply_effects(individual, task)
		# Serie di cacce (2026-10-01): prima di bisogno/coda, così la nuova caccia accodata è già lì.
		_continue_hunt_zone_series(individual, task)
		# Serie di estrazioni in zona (2026-10-05): stesso punto, stesso motivo.
		_continue_quarry_zone_series(individual, task, game_data)
		# Serie di tagli in zona (2026-10-06): stesso punto, stesso motivo.
		_continue_cut_zone_series(individual, task, game_data)
		# Serie di pesca in zona (2026-10-31): stesso punto, stesso motivo.
		_continue_fish_zone_series(individual, task)
		# Bisogno/coda (2026-09-13, richiesta utente, Punto 5) — PRIMA di considerare
		# l'individuo libero: se un bisogno stamina è ANCORA attivo, assegna la Task-bisogno
		# corrispondente; altrimenti riprende l'ultima Task sospesa in coda (se presente);
		# solo se nessuna delle due condizioni vale, individual.stop() come prima di questo
		# passo. Vedi _handle_task_completion_need_and_queue per il dettaglio dei tre rami.
		_handle_task_completion_need_and_queue(individual, task, world, game_data)
	else:
		# Validità del bersaglio all'attivazione dello step (2026-09-21, richiesta utente): se il
		# bersaglio persistente dello step che sta per partire è sparito/completato nel frattempo, la
		# Task si chiude (stessa sequenza di una Task conclusa: bisogno -> coda -> perditempo) invece di
		# attivarlo e restare bloccata. Nessun effetto di completamento (skill/vitali): non è un successo.
		var next_action := task.get_current_action()
		# Caccia in zona (2026-10-01): preda persa prima dello step di caccia successivo -> di nuovo pattuglia.
		if not next_action.is_target_valid() and _redirect_zone_hunt_to_patrol(
			individual, task, action, task.current_step_index, HuntService.describe_task_prey_loss(task)
		):
			next_action = task.get_current_action()
		if not next_action.is_target_valid():
			if DebugLogging.ENABLED and DebugLogging.SHOW_SAFETY_LOGS:
				print("[INVALID TARGET] Individuo #%d %s: Task '%s' chiusa — lo step %d/%d (%s) ha un bersaglio non più valido (edificio demolito o già completo)." % [
					individual.id, individual.name, task.task_name, task.current_step_index + 1, task.steps.size(),
					next_action.get_script().get_global_name()
				])
			if HuntService.is_hunt_task(task):
				HuntService.log_event(individual, "caccia chiusa prima dello step %d/%d (%s): %s." % [
					task.current_step_index + 1, task.steps.size(), next_action.get_script().get_global_name(),
					HuntService.describe_task_prey_loss(task)
				])
			_handle_task_completion_need_and_queue(individual, task, world, game_data)
			return
		next_action.activate(individual, task.context)


# Consuma task.context["pending_warehouse_search"] (2026-09-09, richiesta utente — GENERALIZZATO da
# _handle_pending_reroute: un unico canale/Dictionary riusato sia dal re-routing UnloadAction su
# magazzino pieno — UnloadAction.activate, vedi lì — sia dalla ricerca magazzino INIZIALE dopo un
# PickUp riuscito — PickUpAction.on_complete, vedi lì). No-op immediato se la chiave non è presente
# (il caso comune, nessuno step ha appena richiesto una ricerca) — questa funzione è chiamata ad OGNI
# step completato di OGNI Task, non solo dopo un PickUp/Unload, quindi deve restare economica quando
# non c'è nulla da fare.
#
# pending_warehouse_search viene SEMPRE rimosso qui (in ENTRAMBI i casi sotto, trovato o non trovato
# un candidato) — mai lasciato oltre questa chiamata, altrimenti lo step successivo (che potrebbe non
# essere affatto un Unload) lo rileggerebbe per errore.
#
# warehouse_search_excluded_building_ids (la lista persistente, NON il campo excluded_building_ids
# dentro il Dictionary appena letto/rimosso — vedi commento su quella chiave in unload_action.gd)
# invece non viene mai toccato qui: è UnloadAction.activate, non questa funzione, a farlo crescere
# quando scopre un nuovo magazzino pieno.
#
# discard_on_failure (dentro il Dictionary) distingueva in origine DUE esiti diversi per "nessun
# candidato" (true = re-routing, perdita; false/assente = ricerca iniziale, nessuna perdita) — dal
# fix unificato "scarico a terra" (2026-09-12, richiesta utente) i DUE esiti ora CONVERGONO sullo
# stesso risultato pratico (HumanIndividual.discard_carried_resource, vedi lì per il log/il TODO sul
# futuro sistema di scarico a terra): true = re-routing fallito (Scenario B2, un edificio già
# raggiunto è risultato pieno), false/assente = ricerca iniziale fallita (Scenario B1, nessun
# edificio da abbandonare, ma comunque nessuna destinazione disponibile). Il campo resta comunque
# utile per distinguere i due CONTESTI nel log stampato subito prima di ciascuna chiamata, anche se
# l'esito finale (scarto) è oggi identico.

# Consuma task.context["pending_material_shortage"], scritto da SetupSiteAction.activate() quando
# il Building bersaglio non ha ancora abbastanza del proprio materiale di setup site (BuildingRules.
# setup_site_material_name, 2026-09-13/14, richiesta utente — Build Task collegata a un vero
# fabbisogno di materiale, SOLO per SetupSiteAction) —
# STESSO canale generico/STESSO principio di _handle_pending_warehouse_search sotto, ma chiamato
# da un punto DIVERSO di apply_action (in cima, PRIMA di calcolare qualunque delta — vedi il
# commento lì per il perché): a differenza di pending_warehouse_search (scritto da un'Action che ha
# già consumato il proprio istante, un deposito/raccolta appena riuscita), questo deve essere
# intercettato PRIMA che SetupSiteAction "lavori" anche solo per un frame senza materiale.
#
# Nessun valore di ritorno (2026-09-20, ripulito): ai tempi della Transport automatica dalla Build ritornava
# "ha sostituito individual.current_task", ma quella generazione e' stata rimossa (2026-09-14) e la risoluzione non
# riassegna piu' nulla. `world == null` disattiva l'intero meccanismo (il cantiere resta "fermo": is_complete()
# di SetupSiteAction e' gia' bloccata da sé in quel caso), mai un crash.
# Consegna di rifornimento completata con un ordine del giocatore in attesa (2026-09-29, richiesta utente — vedi
# HumanIndividual._queue_order_after_supply_delivery): la Build va in coda come una normale Task sospesa e parte
# l'ordine (l'ultimo accodato, LIFO). Un eventuale resto del giro (dopo uno scarico di "zaino occupato") viene
# ripianificato alla ripresa (activate_resumed_task → MaterialSupplyService.drop_pending_supply_round). Stessa
# sequenza di resolve_idle_individual per la Task ripresa; se l'ordine non si attiva, risoluzione dell'idle normale.
# Cantiere rimandato per materiale (2026-10-16, richiesta utente — sentiero lungo: i costruttori restavano fermi ai
# cantieri senza materiale e nessuno raccoglieva cibo): nel context della task di costruzione rimessa in coda, l'id
# dell'edificio. Alla ripresa (resolve_idle_individual) la task resta in coda finché nessun magazzino ha il materiale
# (_is_waiting_for_material), così non si cammina a vuoto fino al cantiere.
const CONTEXT_MATERIAL_POSTPONED := "material_postponed_building_id"
# Tipo di lavoro rimandato (2026-10-17, esteso a Produce e riparazione): "build" (default), "produce", "repair" — decide
# quale fabbisogno si ricontrolla alla ripresa.
const CONTEXT_MATERIAL_POSTPONED_KIND := "material_postponed_kind"
const POSTPONED_KIND_BUILD := "build"
const POSTPONED_KIND_PRODUCE := "produce"
const POSTPONED_KIND_REPAIR := "repair"
# Rito sociale in preparazione (2026-10-17, banchetto sullo spiazzo): l'organizzatore senza cibo o combustibile in nessun
# magazzino va in coda come un costruttore; il fabbisogno si ricontrolla con MaterialSupplyService.get_missing_materials.
const POSTPONED_KIND_RITE := "rite"
# Cantiere nel bosco (2026-10-18): costruttore senza ascia con piante vive sul cantiere; riparte quando il cantiere non ha
# più piante (SiteCutService.cells_with_plants), tagliate da chi prende i lavori di taglio.
const POSTPONED_KIND_SITE_CUT := "site_cut"
# Detriti dei ceppi nel cantiere senza una Fossa con posto (2026-10-18): riparte quando c'è una Fossa o i detriti sono
# stati portati via da altri.
const POSTPONED_KIND_SITE_DEBRIS := "site_debris"


# Costruttore senza materiale in nessun magazzino: la task di costruzione va in coda (marcata) e il pipottino torna
# libero. Il cantiere resta suo (la task in coda lo tiene assegnato per la coda dei lavori).
func _postpone_for_material(
	individual: HumanIndividual, task: Task, target_building: Building, world: World, game_data: GameData,
	kind: String = POSTPONED_KIND_BUILD
) -> void:
	task.context[CONTEXT_MATERIAL_POSTPONED] = target_building.id
	task.context[CONTEXT_MATERIAL_POSTPONED_KIND] = kind
	task.context.erase(MaterialSupplyService.CONTEXT_YIELD_AFTER_DELIVERY)
	TaskDebugRegistry.on_task_closed(task)
	TaskQueueService.push_suspended_task(individual, task, true)
	individual.current_task = null
	individual.is_moving = false
	individual.clear_path()
	if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
		print("[BUILD MATERIAL NEEDED] #%d %s: nessun materiale per l'edificio #%d — '%s' rimandata in coda, passa ad altro." % [
			individual.id, individual.name, target_building.id, task.task_name
		])
	if game_data == null:
		individual.stop(false)
		return
	resolve_idle_individual(individual, _resolve_age_band(individual, game_data), world)


# Detriti nel cantiere senza Fossa con posto (2026-10-18): la costruzione va in coda e il costruttore torna libero.
func postpone_for_site_debris(individual: HumanIndividual, task: Task, site: Building, world: World, game_data: GameData) -> void:
	if individual.current_task != task:
		return
	_postpone_for_material(individual, task, site, world, game_data, POSTPONED_KIND_SITE_DEBRIS)


# Cantiere nel bosco (2026-10-18): la costruzione va in coda "in attesa del taglio" e il costruttore torna libero.
func postpone_for_site_cut(individual: HumanIndividual, task: Task, site: Building, world: World, game_data: GameData) -> void:
	if individual.current_task != task:
		return
	_postpone_for_material(individual, task, site, world, game_data, POSTPONED_KIND_SITE_CUT)


# true se `task` è un cantiere rimandato per materiale e nessun magazzino ha ancora quello che manca.
static func _is_waiting_for_material(task: Task, world: World) -> bool:
	if task == null or world == null or not task.context.has(CONTEXT_MATERIAL_POSTPONED):
		return false
	var building := _find_building_by_id(world, int(task.context[CONTEXT_MATERIAL_POSTPONED]))
	if building == null or building.is_demolished:
		return false
	var kind := String(task.context.get(CONTEXT_MATERIAL_POSTPONED_KIND, POSTPONED_KIND_BUILD))
	if kind == POSTPONED_KIND_BUILD and building.is_complete:
		return false
	# In attesa del taglio (2026-10-18): finché il cantiere ha piante vive.
	if kind == POSTPONED_KIND_SITE_CUT:
		return not building.is_complete and not SiteCutService.cells_with_plants(world, building).is_empty()
	if kind == POSTPONED_KIND_SITE_DEBRIS:
		return WasteDisposalService.site_debris_waiting(world, building)
	# Produce (2026-10-24): riparte se l'edificio ha già un ciclo della propria ricetta (ingredienti e combustibile, stesso
	# controllo di ProduceAction), anche se agli ordini nel complesso manca ancora materiale che nessun magazzino ha.
	if kind == POSTPONED_KIND_PRODUCE:
		var produce_step := task.get_current_action() as ProduceAction
		if produce_step != null and produce_step.get_missing_materials().is_empty() \
				and ProductionService.get_missing_fuel_for(building, produce_step.resource_name) <= 0.0:
			return false
	var is_repair := kind == POSTPONED_KIND_REPAIR
	var missing := RepairAction.get_supply_missing(building) if is_repair else MaterialSupplyService.get_missing_materials(building)
	if missing.is_empty():
		return false
	var need := MaterialSupplyService.get_supply_need(world, building, Vector2.ZERO, Vector2i.ZERO, Callable(), is_repair)
	return need.is_empty() or need.get("source", null) == null


# Tipo di rinvio per materiale dello step di lavoro `action` (2026-11-07); "" se lo step non ne ha uno.
static func _postponed_kind_for(action: Action) -> String:
	if action is SetupSiteAction or action is BuildAction:
		return POSTPONED_KIND_BUILD
	if action is RepairAction:
		return POSTPONED_KIND_REPAIR
	if action is ProduceAction:
		return POSTPONED_KIND_PRODUCE
	if action is SocialRiteAttendAction:
		return POSTPONED_KIND_RITE
	return ""


# Ripresa senza materiale (2026-11-07, richiesta utente — Kessa e Thal tornavano al cantiere lontano per scoprire che il
# materiale mancava ancora): una task interrotta (per un bisogno) a metà di un giro non ancora caricato, o ferma sullo step
# di lavoro, la cui ripresa porterebbe al cantiere senza che nessun magazzino abbia quello che manca. Viene marcata come
# rimandata per materiale (stesso controllo di _is_waiting_for_material) e resta in coda; riparte da sola quando un
# magazzino ha il materiale. Solo a zaino vuoto: con un carico la ripresa normale lo consegna o lo ripone. true = trattenuta.
static func _hold_resume_without_material(individual: HumanIndividual, task: Task, world: World) -> bool:
	if task == null or world == null or task.is_finished() or task.context.has(CONTEXT_MATERIAL_POSTPONED) \
			or not individual.carried_resources.is_empty() or not is_task_valid(task):
		return false
	var blocked := MaterialSupplyService.get_pending_round_blocked_step(task)
	if blocked == null:
		blocked = task.get_current_action()
	var kind := _postponed_kind_for(blocked)
	var site: Building = blocked.get("target_building") if kind != "" else null
	if site == null:
		return false
	task.context[CONTEXT_MATERIAL_POSTPONED] = site.id
	task.context[CONTEXT_MATERIAL_POSTPONED_KIND] = kind
	if not _is_waiting_for_material(task, world):
		task.context.erase(CONTEXT_MATERIAL_POSTPONED)
		task.context.erase(CONTEXT_MATERIAL_POSTPONED_KIND)
		return false
	if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
		print("[BUILD MATERIAL NEEDED] #%d %s: '%s' non ripresa — nessun magazzino ha il materiale per #%d, resta in coda." % [
			individual.id, individual.name, task.task_name, site.id
		])
	return true


# Prelievo di rifornimento a vuoto (2026-11-07, richiesta utente — un altro aveva preso il materiale prima): invece di
# tornare al cantiere a zaino vuoto, si ripianifica dal magazzino. Un altro magazzino ha il materiale → nuovo giro da qui;
# nessuno → la task va in coda come rimandata per materiale; altrimenti (sorgente non utilizzabile da lui) ritorno al
# cantiere come prima. Un secondo prelievo a vuoto di fila torna al comportamento di prima (CONTEXT_SUPPLY_REPLANNED).
# true = gestito, il chiamante si ferma.
func _replan_after_empty_supply_retrieve(
	individual: HumanIndividual, task: Task, action: Action, world: World, game_data: GameData
) -> bool:
	if world == null or not (action is RetrieveAction and (action as RetrieveAction).material_supply):
		return false
	if not task.context.has(MaterialSupplyService.CONTEXT_SUPPLY_FAILED):
		task.context.erase(MaterialSupplyService.CONTEXT_SUPPLY_REPLANNED)
		return false
	if task.context.has(MaterialSupplyService.CONTEXT_SUPPLY_REPLANNED):
		task.context.erase(MaterialSupplyService.CONTEXT_SUPPLY_REPLANNED)
		return false
	if not individual.carried_resources.is_empty() or task.is_finished():
		return false
	if not MaterialSupplyService.drop_rest_of_supply_round(task):
		return false
	task.context.erase(MaterialSupplyService.CONTEXT_SUPPLY_FAILED)
	task.context[MaterialSupplyService.CONTEXT_SUPPLY_REPLANNED] = true
	var blocked := task.get_current_action()
	var site: Building = blocked.get("target_building") if MaterialSupplyService.is_supplied_step(blocked) else null
	if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
		print("[MATERIAL SUPPLY] #%d %s: prelievo a vuoto — niente ritorno al cantiere, si ripianifica dal magazzino." % [
			individual.id, individual.name
		])
	if site != null and MaterialSupplyService.try_supply_at_level_zero(individual, task, world, site):
		return true
	var kind := _postponed_kind_for(blocked)
	if site != null and kind != "":
		task.context[CONTEXT_MATERIAL_POSTPONED] = site.id
		task.context[CONTEXT_MATERIAL_POSTPONED_KIND] = kind
		var waiting := _is_waiting_for_material(task, world)
		task.context.erase(CONTEXT_MATERIAL_POSTPONED)
		task.context.erase(CONTEXT_MATERIAL_POSTPONED_KIND)
		if waiting:
			task.context.erase(MaterialSupplyService.CONTEXT_SUPPLY_REPLANNED)
			_postpone_for_material(individual, task, site, world, game_data, kind)
			return true
	# Sorgente non utilizzabile da lui: ritorno al cantiere come prima (Walk di ritorno della ripresa).
	if activate_resumed_task(individual, task, world):
		return true
	if game_data == null:
		individual.stop(false)
	else:
		resolve_idle_individual(individual, _resolve_age_band(individual, game_data), world)
	return true


func _yield_after_supply_delivery(individual: HumanIndividual, task: Task, world: World, game_data: GameData) -> void:
	task.context.erase(MaterialSupplyService.CONTEXT_YIELD_AFTER_DELIVERY)
	var order := TaskQueueService.pop_suspended_task(individual)
	TaskDebugRegistry.on_task_closed(task)
	TaskQueueService.push_suspended_task(individual, task)
	individual.current_task = null
	individual.is_moving = false
	individual.clear_path()
	if DebugLogging.ENABLED and DebugLogging.SHOW_TASK_LIFECYCLE_LOGS:
		print("[MATERIAL SUPPLY] #%d %s: consegna completata — '%s' in coda, parte '%s'." % [
			individual.id, individual.name, task.task_name, order.task_name if order != null else "(nessun ordine)"
		])
	if order != null:
		individual.current_task = order
		TaskDebugRegistry.on_task_assigned(individual, order)
		if activate_resumed_task(individual, order, world):
			return
	if game_data == null:
		individual.stop(false)
		return
	resolve_idle_individual(individual, _resolve_age_band(individual, game_data), world)


func _handle_pending_material_shortage(individual: HumanIndividual, task: Task, world: World, game_data: GameData = null) -> void:
	if not task.context.has("pending_material_shortage"):
		return
	var shortage: Dictionary = task.context["pending_material_shortage"]
	task.context.erase("pending_material_shortage")
	if world == null:
		return

	# "missing" (2026-09-14, richiesta utente — GENERALIZZATO da resource_name/quantity_needed
	# singoli a Dictionary[String, int]): BuildAction può avere PIÙ risorse mancanti insieme (vedi
	# BuildAction.get_missing_materials), SetupSiteAction ne scrive sempre e sola una — STESSA forma
	# per entrambe, nessun ramo speciale qui per distinguerle.
	var missing: Dictionary = shortage.get("missing", {})
	var target_building_id := int(shortage.get("target_building_id", -1))
	if missing.is_empty():
		return
	var target_building := _find_building_by_id(world, target_building_id)
	if target_building == null:
		return

	# Rifornimento automatico "livello 0" (2026-09-29, richiesta utente — setup site e costruzione, MaterialSupplyService.is_supplied_step): prima
	# prova ad andare da sé a prendere il materiale (MaterialSupplyService, che inserisce gli step e attiva il nuovo
	# step corrente); se non è possibile, comportamento di prima (bonus deposit_site, attesa, popup).
	if MaterialSupplyService.is_supplied_step(task.get_current_action()) and MaterialSupplyService.try_supply_at_level_zero(individual, task, world, target_building):
		return
	# Più costruttori (2026-10-17): se tutto quello che manca lo stanno già portando altri, aspetta sul posto (niente
	# viaggio doppio, niente "in attesa di materiale", niente rinvio in coda).
	if not (task.get_current_action() is RepairAction) and MaterialSupplyService.is_fully_in_transit(target_building, individual):
		if DebugLogging.ENABLED and (DebugLogging.SHOW_TRANSPORT_BUILD_LOGS or DebugLogging.SHOW_BUILDERS_LOGS):
			print("[BUILD MATERIAL NEEDED] #%d %s aspetta al cantiere #%d: %s già in arrivo con altri, nessun viaggio." % [
				individual.id, individual.name, target_building.id, str(missing)
			])
		return
	if _release_if_too_heavy(individual, task, target_building):
		return
	# Riparazione senza sorgente (2026-10-10, materiali della riparazione — passo 3): resta in attesa, ferma dove finiscono
	# i materiali, senza il percorso dei cantieri (bonus, avviso). Avviso e ritentativi arrivano nel passo 4.
	# Dal 2026-10-17 (richiesta utente): niente attesa ferma, la riparazione va in coda e il pipottino fa altro.
	if task.get_current_action() is RepairAction:
		_mark_repair_awaiting_material(target_building, missing)
		_postpone_for_material(individual, task, target_building, world, game_data, POSTPONED_KIND_REPAIR)
		return
	_resolve_material_shortage(world, target_building, missing)
	# Cantiere senza materiale in nessun magazzino (2026-10-16): la costruzione va in coda e il pipottino fa altro.
	var current_step := task.get_current_action()
	if target_building.is_awaiting_material and (current_step is SetupSiteAction or current_step is BuildAction):
		_postpone_for_material(individual, task, target_building, world, game_data)
		return
	# Produce senza ingredienti o combustibile in nessun magazzino (2026-10-17, richiesta utente): stessa regola; l'ordine
	# di produzione resta suo.
	if target_building.is_awaiting_material and current_step is ProduceAction:
		_postpone_for_material(individual, task, target_building, world, game_data, POSTPONED_KIND_PRODUCE)
		return
	# Organizzatore di un banchetto senza cibo o combustibile in nessun magazzino (2026-10-17, richiesta utente): stessa
	# regola, il rito resta in preparazione e suo; riparte da solo quando un magazzino ha il materiale.
	if target_building.is_awaiting_material and current_step is SocialRiteAttendAction:
		_postpone_for_material(individual, task, target_building, world, game_data, POSTPONED_KIND_RITE)
		return
	# Ordine del giocatore in attesa di una consegna (CONTEXT_YIELD_AFTER_DELIVERY) ma nessun nuovo giro possibile:
	# la Build resterebbe ferma in attesa con l'ordine bloccato in coda — va in coda subito e parte l'ordine.
	if task.context.has(MaterialSupplyService.CONTEXT_YIELD_AFTER_DELIVERY):
		_yield_after_supply_delivery(individual, task, world, game_data)


# Corpo condiviso di risoluzione del fabbisogno materiale (2026-09-14, richiesta utente — controllo
# giornaliero di ritentativo per un individuo bloccato) — ESTRATTO da _handle_pending_material_
# shortage sopra (che lo consumava una volta sola, al momento in cui SetupSiteAction.activate()
# scrive pending_material_shortage) perché ora serve un SECONDO chiamante: retry_blocked_material_
# shortages sotto, che lo richiama ad ogni giorno di gioco per QUALUNQUE individuo ancora bloccato,
# senza dover passare da un context/flag one-shot (quel canale resta comunque il percorso normale,
# invariato — questa funzione è ora il nucleo comune a entrambi).
#
# Esiti (2026-09-14, richiesta utente — "va eliminato totalmente... il pipottino resta in attesa del materiale,
# non può avanzare se non c'è materiale"; ripulito 2026-09-20): bonus di partenza (SOLO deposit_site + nessuno
# storage nel mondo, vedi sotto) oppure "bloccato in attesa" con la notifica building_material_blocked. La
# vecchia ricerca sorgente + Transport Task automatica non esiste piu': niente riassegnazione di
# individual.current_task e nessun valore di ritorno.
func _resolve_material_shortage(world: World, target_building: Building, missing: Dictionary) -> void:
	# Edificio demolito o già completo (2026-09-21, richiesta utente): nessun fabbisogno da risolvere —
	# né il bonus di partenza (non si iniettano materiali su un edificio orfano), né la notifica
	# "materiale necessario". Lo stato di attesa eventualmente rimasto viene ripulito. Eccezione (2026-09-29): una
	# workstation completa in attesa di input o combustibile per la produzione (ProduceAction) è un fabbisogno vero.
	if target_building.is_demolished or (target_building.is_complete and not _is_workstation(target_building)):
		target_building.is_awaiting_material = false
		return
	# BONUS DI PARTENZA (2026-09-13/14, richiesta utente) — SOLO per un cantiere di tipo
	# "deposit_site" (Building.building_type_name, STESSA stringa/STESSO campo già usato ovunque nel
	# progetto per questo confronto — vedi GameScene._demolish_building/microCellRenderer.gd/
	# BuildingGhost.gd, tutti `building.building_type_name == "deposit_site"`), MAI per hut/
	# stick_tent/qualunque altro tipo, indipendentemente da quanti storage esistano o meno nel
	# mondo (CORREZIONE 2026-09-14: la condizione sul tipo mancava nella prima versione di questo
	# ramo, che applicava il bonus a QUALUNQUE cantiere). ENTRAMBE le condizioni devono valere:
	# 1) è un deposit_site, 2) nel mondo non esiste ANCORA nessun edificio COMPLETO con vera
	# capacità di storage (BuildingStorageService.world_has_any_storage_building) — SOLO questo
	# bonus fa arrivare il materiale automaticamente: hut/stick_tent/qualunque altro tipo (e un
	# deposit_site quando la condizione sopra non vale) restano bloccati finché il player non
	# deposita il materiale a mano (vedi il ramo sotto — comportamento voluto, "il player si
	# arrangia").
	#
	# Scritto QUI (non in SetupSiteAction.activate(), dove il fabbisogno viene rilevato) perché
	# quella classe non ha accesso a `world` (Action.activate riceve solo individual/context, per
	# design — vedi Action.gd) — questo è già il punto in cui `world` diventa disponibile per
	# risolvere qualunque cosa riguardi altri edifici (world_has_any_storage_building sotto).
	#
	# Struttura dati IDENTICA a store()/withdraw() ({"quantity", "decay_fraction"}) ma decay_fraction
	# SEMPRE 0.0 (richiesta esplicita, non una media pesata con quanto già presente): il materiale è
	# "garantito" dal nulla, non arriva fisicamente da nessuna parte da cui ereditare un decadimento.
	# quantity_needed è già ESATTAMENTE il residuo mancante (SetupSiteAction.
	# get_missing_material_quantity = required - stored), sommarlo allo stored attuale porta quindi
	# ESATTAMENTE al tetto richiesto, mai oltre.
	#
	# Ricontrollato ad OGNI chiamata (mai una sola volta/mai cachato) — vedi world_has_any_storage_
	# building per il perché: se l'unico storage esistente venisse distrutto, il prossimo deposit_
	# site tornerebbe a ricevere il bonus automaticamente, nessuna logica "solo alla prima Task" qui.
	#
	# Nessun cambio di individual.current_task —
	# SetupSiteAction resta lo step attivo: il chiamante (apply_action) prosegue nello STESSO frame
	# a calcolare get_stamina_delta/is_complete su di essa, che rilegge get_missing_material_
	# quantity() dal vivo e lo trova ora a 0 — "procede direttamente come se il materiale fosse già
	# arrivato", nello stesso istante, nessun frame di ritardo aggiuntivo.
	if target_building.building_type_name == "deposit_site" and not BuildingStorageService.world_has_any_storage_building(world):
		# Loop su TUTTE le risorse mancanti (2026-09-14, richiesta utente — generalizzato per
		# BuildAction, che può averne più di una insieme): ciascuna garantita al proprio tetto
		# esatto, stessa formula/stessa struttura dati di prima, solo ripetuta per voce.
		for resource_name in missing.keys():
			var quantity_needed: int = int(missing[resource_name])
			var existing_entry: Dictionary = target_building.stored_resources.get(resource_name, {})
			var current_quantity: int = int(existing_entry.get("quantity", 0))
			# duplicate() (2026-09-26 — attrezzi come istanze): conserva le altre chiavi della voce
			# (es. "used_instances" di un attrezzo, vedi BuildingStorageService) invece di ricostruirla da zero.
			var bonus_entry: Dictionary = existing_entry.duplicate(true)
			bonus_entry["quantity"] = current_quantity + quantity_needed
			bonus_entry["decay_fraction"] = 0.0
			target_building.stored_resources[resource_name] = bonus_entry
		# is_awaiting_material -> false (2026-09-14, richiesta utente — segnalazione player) — il
		# bonus risolve il fabbisogno all'istante, nessun motivo per restare "in attesa" anche se lo
		# era da un tentativo precedente. Nessuna notifica per la transizione true->false (punto 3
		# della richiesta: "nessuna notifica necessaria", il progresso visibile del cantiere basta).
		target_building.is_awaiting_material = false
		if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
			print("[BUILD MATERIAL BONUS] Building #%d: nessun edificio di storage completo esiste ancora nel mondo — garantiti direttamente (bonus di partenza), nessuna Transport generata: %s." % [
				target_building.id, str(missing)
			])
		return

	# Transport Task automatica RIMOSSA (2026-09-14, richiesta utente — "va eliminato totalmente...
	# il pipottino resta in attesa del materiale, non può avanzare se non c'è materiale"): fuori dal
	# bonus di partenza sopra, questo servizio non cerca più una sorgente né assegna più nessuna
	# Transport Task da sé — il cantiere resta semplicemente bloccato (is_complete() di
	# SetupSiteAction resta false, get_stamina_delta/get_happiness_delta restano a 0, vedi quel
	# file) finché il materiale non arriva per un'altra via (oggi: solo il bonus sopra, o un
	# deposito MANUALE del player — BuildingStorageService.can_accept continua ad accettare il
	# materiale di setup site su un cantiere non finito).
	#
	# is_awaiting_material — TRANSIZIONE, non stato (2026-09-14, richiesta utente — segnalazione
	# player) — il segnale building_material_blocked scatta SOLO al passaggio false->true (punto 2
	# della richiesta originale: "nessuna ripetizione se il blocco persiste nei giorni successivi").
	if not target_building.is_awaiting_material:
		target_building.is_awaiting_material = true
		building_material_blocked.emit(target_building)
	if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
		print("[BUILD MATERIAL NEEDED] Building #%d: manca ancora %s — cantiere bloccato in attesa (nessuna Transport automatica)." % [
			target_building.id, str(missing)
		])


# Controllo giornaliero di ritentativo per un individuo bloccato su SetupSiteAction in attesa di
# materiale (2026-09-14, richiesta utente) — oggi la ricerca di una sorgente scatta UNA SOLA volta,
# quando SetupSiteAction.activate() scrive pending_material_shortage (vedi _handle_pending_
# material_shortage sopra): se in quel momento nessun magazzino ha ancora scorte, il context flag
# viene comunque consumato/cancellato e l'individuo resta bloccato per sempre su quello step, anche
# se un magazzino viene rifornito minuti/giorni dopo (verificato in un'indagine dedicata, giro
# precedente — "bloccato ma stabile", nessun loop/spam, ma nessun ritentativo automatico). Questa
# funzione richiama lo STESSO corpo di risoluzione (_resolve_material_shortage sopra, nessuna
# logica duplicata) una volta al giorno per OGNI individuo ancora fermo in quello stato esatto.
#
# Chiamata da GameTimeService._on_day_advanced (2026-09-14), stesso hook giornaliero già usato per
# _recalculate_daily_max_stamina/_recalculate_daily_carry_capacity/ecc. — INCONDIZIONATA, nessun
# `if giorno == X`, stesso principio "periodico, non event-driven" già seguito da quei ricalcoli.
#
# Filtro a 3 condizioni, TUTTE necessarie:
#   1) current_task != null e current_task.task_name == "task_build_name" — SOLO la Build Task,
#      stessa stringa già usata altrove (TaskCompletionEffects, task_completion_effects.tres).
#   2) lo step ATTIVO è un SetupSiteAction (`is`) — BuildAction/ClearAction non hanno un fabbisogno
#      materiale in questo giro (bypassate per costruzione, vedi SetupSiteAction.gd), quindi non
#      possono mai essere "bloccate" per questo motivo.
#   3) SetupSiteAction.get_missing_material_quantity() > 0 — lettura pura, ESATTAMENTE la stessa
#      formula/lo stesso dato già usato da activate()/get_stamina_delta/is_complete di quella
#      classe: nessun secondo calcolo che potrebbe disallinearsi.
#
# `world` obbligatorio qui (a differenza di apply_action, che lo accetta null per difesa) — GameTimeService
# lo ha sempre disponibile al momento della chiamata: un guard difensivo resta comunque in testa, coerente con
# lo stile "mai un crash" del resto del file.
#
# (Il vecchio log [BUILD MATERIAL RETRY], che confermava lo sblocco tramite una nuova Transport automatica, e'
# stato rimosso il 2026-09-20 insieme a quella generazione: i due esiti restanti stampano gia' i propri log —
# [BUILD MATERIAL BONUS]/[BUILD MATERIAL NEEDED] — dentro _resolve_material_shortage.)
#
# NON static (bugfix, 2026-09-14 — "Cannot call non-static function _resolve_material_shortage()
# from the static function retry_blocked_material_shortages()"): _resolve_material_shortage è
# un'istanza (mai stata static), e ora deve anche poter emettere building_material_blocked (segnale
# d'istanza — vedi sopra) — questa funzione deve quindi girare sulla STESSA istanza di
# HumanIndividualActionService che GameScene già possiede (individual_action_service, la stessa che
# guida apply_action ogni frame), non più chiamabile per nome di classe. GameTimeService la riceve
# ora da GameScene._setup_clock (vedi connect_to_clock), la tiene in _individual_action_service.
func retry_blocked_material_shortages(world: World, all_individuals: Array[HumanIndividual]) -> void:
	if world == null:
		return
	for individual in all_individuals:
		var task := individual.current_task
		if task == null or not (task.task_name == "task_build_name" or task.task_name == "task_produce_name" or task.task_name == "task_repair_name" \
				or task.task_name == SocialRiteService.TASK_NAME):
			continue
		var action := task.get_current_action()
		# ESTESO a BuildAction (2026-09-14, richiesta utente — "step 2 della build", il quarto step
		# ora ha un proprio fabbisogno materiale) — STESSO principio, due rami paralleli invece di
		# uno solo: ciascuno risolve `missing`/`target_building` dalla propria Action, poi convergono
		# sulla STESSA _resolve_material_shortage sotto (nessuna logica duplicata tra i due tipi).
		var missing: Dictionary = {}
		var target_building: Building = null
		if action is SetupSiteAction:
			var setup_action := action as SetupSiteAction
			target_building = setup_action.target_building
			var missing_quantity := setup_action.get_missing_material_quantity()
			if target_building != null and missing_quantity > 0:
				missing[target_building.rules.setup_site_material_name] = missing_quantity
		elif action is BuildAction:
			var build_action := action as BuildAction
			target_building = build_action.target_building
			missing = build_action.get_missing_materials()
		elif action is ProduceAction:
			# Produzione (2026-09-29): solo se l'ultimo tick era fermo per materiale o combustibile — attrezzi mancanti,
			# buffer pieno o coda dell'edificio piena restano come prima. Fabbisogno dell'ordine intero.
			var produce_action := action as ProduceAction
			target_building = produce_action.target_building
			if produce_action.is_blocked_by_materials():
				missing = MaterialSupplyService.get_missing_materials(target_building)
		elif action is SocialRiteAttendAction:
			# Preparazione di un rito sociale ferma per materiale (2026-10-16, banchetto): stesso ritentativo della Produce.
			var rite_action := action as SocialRiteAttendAction
			target_building = rite_action.target_building
			if rite_action.is_blocked_by_materials():
				missing = MaterialSupplyService.get_missing_materials(target_building)
		elif action is RepairAction:
			# Riparazione ferma per materiale (2026-10-10, passo 4): stesso ritentativo, solo il rifornimento (niente bonus
			# né avvisi dei cantieri); se ancora nulla, resta in attesa.
			var repair_building: Building = (action as RepairAction).target_building
			if repair_building == null or not repair_building.repair_awaiting_material or not RepairAction.is_building_repairable(repair_building):
				continue
			var repair_missing := RepairAction.get_supply_missing(repair_building)
			if repair_missing.is_empty():
				repair_building.repair_awaiting_material = false
				continue
			if MaterialSupplyService.try_supply_at_level_zero(individual, task, world, repair_building):
				repair_building.repair_awaiting_material = false
			else:
				_release_if_too_heavy(individual, task, repair_building)
			continue
		if target_building == null:
			continue
		# Edificio demolito o già completo (2026-09-21, richiesta utente): niente retry, niente popup né
		# bonus di partenza — solo pulizia dello stato di attesa. Prima di `missing.is_empty()`: un
		# cantiere completato risulta "con materiali mancanti" (il completamento li consuma).
		if target_building.is_demolished or (target_building.is_complete and not (action is ProduceAction) and not (action is SocialRiteAttendAction)):
			target_building.is_awaiting_material = false
			continue
		if missing.is_empty():
			continue
		# Rifornimento automatico (2026-09-29, setup site, costruzione e produzione): se nel frattempo un magazzino ha la risorsa, il
		# pipottino riparte da sé invece di restare in attesa.
		if MaterialSupplyService.is_supplied_step(action) and MaterialSupplyService.try_supply_at_level_zero(individual, task, world, target_building):
			continue
		if _release_if_too_heavy(individual, task, target_building):
			continue
		_resolve_material_shortage(world, target_building, missing)


# Materiali troppo pesanti (2026-10-16, richiesta utente): costruzione (SetupSite/Build) o riparazione ferma per
# materiale, nessun giro possibile e almeno una risorsa mancante che `individual` non porta nemmeno a zaino vuoto —
# invece dell'attesa (che il retry giornaliero ritenterebbe a vuoto per sempre) chiede a GameScene di rimettere il
# lavoro in coda (material_too_heavy). true = richiesta fatta (anche in un giro precedente della stessa Task).
func _release_if_too_heavy(individual: HumanIndividual, task: Task, target_building: Building) -> bool:
	var action := task.get_current_action()
	var for_repair := action is RepairAction
	if not (for_repair or action is SetupSiteAction or action is BuildAction):
		return false
	if task.context.has(CONTEXT_TOO_HEAVY_RELEASED):
		return true
	var names := MaterialSupplyService.get_uncarryable_materials(individual, target_building, for_repair)
	if names.is_empty():
		return false
	task.context[CONTEXT_TOO_HEAVY_RELEASED] = true
	if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
		print("[BUILD MATERIAL TOO HEAVY] #%d %s: non porta nemmeno un'unità di %s per Building #%d (capacità %.1f) — lavoro rimesso in coda." % [
			individual.id, individual.name, str(names), target_building.id, individual.max_carry_capacity
		])
	material_too_heavy.emit(individual, target_building, names)
	return true


# Riparazione ferma per materiale (2026-10-10, passo 4): stato letto da campanella e pannello, con un log alla transizione.
static func _mark_repair_awaiting_material(target_building: Building, missing: Dictionary) -> void:
	if target_building == null or target_building.repair_awaiting_material:
		return
	target_building.repair_awaiting_material = true
	if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
		print("[REPAIR MATERIAL NEEDED] Building #%d: manca ancora %s — riparazione ferma in attesa." % [target_building.id, str(missing)])


static func _is_workstation(building: Building) -> bool:
	return building.rules != null and building.rules.is_workstation


# Scansione lineare di World.buildings (2026-09-13) — STESSA identica funzione/STESSO principio di
# TaskPersistenceService._find_building_by_id, duplicata qui apposta (quella resta privata a quel
# file, nessuna funzione condivisa tra file per questo lookup, stesso principio già seguito
# ovunque in questo progetto). null se non trovato (world null, o building_id non più esistente).
static func _find_building_by_id(world: World, building_id: int) -> Building:
	if world == null:
		return null
	for building in world.buildings:
		if building.id == building_id:
			return building
	return null


# Zaino multi-risorsa (2026-09-20, richiesta utente): la richiesta può portare UNA ricerca per varietà
# residua. Forma nuova (scritta da UnloadAction): {"searches": [{"resource_name", "quantity"}, ...],
# "excluded_building_ids", "discard_on_failure"}. Forma singola storica (scritta da PickUpAction, e
# presente nei salvataggi precedenti): {"resource_name", "quantity", "excluded_building_ids", ...} —
# trattata come una lista di una sola ricerca. Ogni ricerca prova, in ordine di preferenza di
# WarehouseSelectionService.find_best, un magazzino DIVERSO da quelli in excluded_building_ids (i
# rifiutati finora, accumulati da UnloadAction a ogni tentativo fallito): non è quindi "un solo
# tentativo", la catena Walk+Unload+ricerca si ripete finché find_best non trova più nessuno.
# Consuma task.context[SearchHaulZoneAction.CONTEXT_PENDING] (2026-09-27, richiesta utente — work areas, passo 2):
# sceglie la cella di raccolta dentro la zona del context (HaulZoneService.find_target_cell, stessa disponibilità del
# PickUp) e accoda Walk + PickUp verso di lei, costruiti come li costruiva TaskBuilderService.build_pickup_task (stesso jitter
# sul punto d'arrivo, stessa PickUpAction con filtro e sorgente della zona, stesse descrizioni degli step). Nessuna
# cella = nessuno step: la Task si chiude. I segnali del PickUp li collega chi ha creato la Task (step_appended).
# Deposito con posto (2026-10-04, richiesta utente — bugfix del mucchio senza deposito): true se un edificio può
# accettare almeno un'unità di `resource_name` per `individual`. Stessa ricerca di _search_warehouse_for_resource (prima
# la postazione preferita del context, poi il magazzino migliore), cioè quella che oggi, fallendo, finisce in
# [HAUL DISCARD]. Senza mondo nessun controllo (true).
static func has_storage_for(individual: HumanIndividual, resource_name: String, context: Dictionary = {}) -> bool:
	var world: World = GameSettings.active_world
	if world == null or individual == null:
		return true
	var reachable := PathfindingService.reachability_for(individual)
	if ButcherDestinationService.find_preferred_building(
		world, individual.position, individual.home_macro_coords, resource_name, ButcherDestinationService.get_destination(context),
		1, [], reachable
	) != null:
		return true
	return WarehouseSelectionService.find_best(
		world, individual.position, individual.home_macro_coords, resource_name, 1, [], reachable
	) != null


# Le risorse di `names` per cui esiste un deposito con posto (has_storage_for). Solo per i ritiri dai mucchi a terra:
# le risorse arrivate al massimo del villaggio (VillageStockService.names_at_max, 2026-12-07) restano a terra.
static func names_with_storage(individual: HumanIndividual, names: Array[String], context: Dictionary = {}) -> Array[String]:
	var result: Array[String] = []
	var at_max := VillageStockService.names_at_max(GameSettings.active_game_data, GameSettings.active_world)
	for resource_name in names:
		if at_max.has(resource_name):
			continue
		if has_storage_for(individual, resource_name, context):
			result.append(resource_name)
	return result


# "<nome>: nessun deposito ha posto per <risorse>" (testo tradotto).
static func no_storage_message(individual: HumanIndividual, names: Array[String]) -> String:
	var display_names: PackedStringArray = []
	for resource_name in names:
		display_names.append(IconRegistry.get_resource_display_name(resource_name))
	return TranslationServer.translate("pickup_no_storage_for_resource").format({
		"name": individual.name if individual != null else "?", "resource": ", ".join(display_names),
	})


# Serie di lavoro interrotta (2026-10-05, punto unico per le serie in zona — estrazione oggi, taglio domani):
# "<nome>: estrazione interrotta a <fatte>/<totale>: <motivo>". `message_key` = chiave tr() del lavoro (con {name},
# {done}, {total}, {reason}, es. QuarryZoneService.SERIES_STOPPED_KEY); `series` = {"done", "target"}; `reason` già
# tradotto (series_stop_reason_* sotto). Stesso canale degli altri messaggi dell'abitante.
static func series_stopped_message(individual: HumanIndividual, message_key: String, series: Dictionary, reason: String) -> String:
	return TranslationServer.translate(message_key).format({
		"name": individual.name if individual != null else "?",
		"done": int(series.get("done", 0)), "total": int(series.get("target", 0)), "reason": reason,
	})


# Motivi tradotti delle serie interrotte, con i nomi tradotti delle risorse.
static func series_stop_reason_no_storage(names: Array[String]) -> String:
	return TranslationServer.translate("series_stop_no_storage").format({"resource": _display_names(names)})


static func series_stop_reason_stock_at_max(names: Array[String]) -> String:
	return TranslationServer.translate("series_stop_stock_at_max").format({"resource": _display_names(names)})


# `names` divise in {"at_max": al massimo delle scorte, "no_storage": le altre} (2026-12-07).
static func split_at_max(names: Array[String]) -> Dictionary:
	var at_max_set := VillageStockService.names_at_max(GameSettings.active_game_data, GameSettings.active_world)
	var at_max: Array[String] = []
	var no_storage: Array[String] = []
	for resource_name in names:
		if at_max_set.has(resource_name):
			at_max.append(resource_name)
		else:
			no_storage.append(resource_name)
	return {"at_max": at_max, "no_storage": no_storage}


static func series_stop_reason_no_room(names: Array[String]) -> String:
	return TranslationServer.translate("series_stop_no_room").format({"resource": _display_names(names)})


static func _display_names(names: Array[String]) -> String:
	var display_names: PackedStringArray = []
	for resource_name in names:
		display_names.append(IconRegistry.get_resource_display_name(resource_name))
	return ", ".join(display_names)


# Motivo dell'interruzione di una serie scritto da una consegna che si chiude (deposito, spazio): letto da
# _continue_quarry_zone_series, al posto del messaggio normale (un solo messaggio per interruzione).
const CONTEXT_SERIES_STOP_REASON := "series_stop_reason"


# "<nome> non ha spazio per trasportare <risorse>" (testo tradotto, 2026-10-05) — stesso canale e stesso stile di
# no_storage_message.
static func no_room_message(individual: HumanIndividual, names: Array[String]) -> String:
	var display_names: PackedStringArray = []
	for resource_name in names:
		display_names.append(IconRegistry.get_resource_display_name(resource_name))
	return TranslationServer.translate("pickup_no_room_for_resource").format({
		"name": individual.name if individual != null else "?", "resource": ", ".join(display_names),
	})


# Chiusura della Task perché nessuna unità entra nel carico del pipottino (2026-10-05): stesso schema di
# request_no_storage_abort.
static func request_no_room_abort(individual: HumanIndividual, context: Dictionary, names: Array[String]) -> void:
	context[CONTEXT_PENDING_TASK_ABORT] = "nessuno spazio per trasportare %s" % ", ".join(names)
	# Consegna di una serie in zona: il motivo va nel messaggio della serie, non in uno a parte.
	if not QuarryZoneService.get_delivery_series_from_context(context).is_empty() 			or not CutZoneService.get_delivery_series_from_context(context).is_empty():
		context[CONTEXT_SERIES_STOP_REASON] = series_stop_reason_no_room(names)
	else:
		context[CONTEXT_PENDING_PLAYER_MESSAGE] = no_room_message(individual, names)
	if DebugLogging.ENABLED and DebugLogging.SHOW_PICKUP_LOGS:
		print("[PICKUP] #%d %s: nessuno spazio per trasportare %s — raccolta chiusa." % [
			individual.id, individual.name, str(names)
		])


# Chiusura della Task per mancanza di deposito: abort (gestito dopo lo step corrente) e messaggio al giocatore.
# Risorse al massimo delle scorte (2026-12-07, VillageStockService.names_at_max): non sono "senza deposito" ma una scelta
# del giocatore. Solo quelle → chiusura senza avviso (la riga del mucchio dice già "Scorte al massimo"); miste → l'avviso
# nomina solo le risorse davvero senza deposito. In una serie in zona il motivo diventa "scorte al massimo".
static func request_no_storage_abort(individual: HumanIndividual, context: Dictionary, names: Array[String]) -> void:
	var split := split_at_max(names)
	var no_storage: Array[String] = split["no_storage"]
	var at_max: Array[String] = split["at_max"]
	context[CONTEXT_PENDING_TASK_ABORT] = "nessun deposito con posto per %s" % ", ".join(no_storage) if not no_storage.is_empty() \
		else "scorte al massimo per %s" % ", ".join(at_max)
	# Consegna di una serie in zona: il motivo va nel messaggio della serie, non in uno a parte.
	if not QuarryZoneService.get_delivery_series_from_context(context).is_empty() 			or not CutZoneService.get_delivery_series_from_context(context).is_empty():
		context[CONTEXT_SERIES_STOP_REASON] = series_stop_reason_no_storage(no_storage) if not no_storage.is_empty() \
			else series_stop_reason_stock_at_max(at_max)
	elif not no_storage.is_empty():
		context[CONTEXT_PENDING_PLAYER_MESSAGE] = no_storage_message(individual, no_storage)
	if DebugLogging.ENABLED and DebugLogging.SHOW_PICKUP_LOGS:
		print("[PICKUP] #%d %s: nessun deposito ha posto per %s — viaggio non partito, raccolta chiusa." % [
			individual.id, individual.name, str(names)
		])


func _handle_pending_haul_zone_search(individual: HumanIndividual, task: Task, world: World) -> void:
	if not task.context.has(SearchHaulZoneAction.CONTEXT_PENDING):
		return
	task.context.erase(SearchHaulZoneAction.CONTEXT_PENDING)
	var zone := HaulZoneService.get_zone(task.context)
	if zone.is_empty() or world == null:
		return
	if HaulZoneService.is_work_area_zone(zone):
		_continue_work_area_haul(individual, task, world, zone)
		return
	var macro_coords := HaulZoneService.get_macro_coords(zone)
	var macro_state := world.get_cell_state_at(macro_coords.x, macro_coords.y)
	if macro_state == null:
		return
	var found: Variant = HaulZoneService.find_target_cell(zone, macro_state, individual.position)
	if found == null:
		if DebugLogging.ENABLED and DebugLogging.SHOW_PICKUP_LOGS:
			print("[PICKUP] #%d %s: niente da raccogliere nella zona %s — raccolta chiusa." % [
				individual.id, individual.name, str(HaulZoneService.get_rect(zone))
			])
		return
	var target_cell: Vector2i = found
	# Da un mucchio a terra (2026-10-04, richiesta utente — bugfix "raccoglie, non trova deposito, rimette a terra e
	# ricomincia"): il viaggio parte solo se un deposito può accettare almeno un'unità di una delle risorse da prendere.
	# Altrimenti la Task si chiude qui (niente Walk, niente raccolta, niente ripetizioni) con il messaggio al giocatore.
	if HaulZoneService.get_source_kind(zone) == PickUpAction.SourceKind.GROUND_PILE:
		var pile_names: Array[String] = []
		for candidate in PickUpAction.build_candidates_at(
			macro_state, target_cell, PickUpAction.SourceKind.GROUND_PILE, HaulZoneService.get_criterion_kind(zone),
			HaulZoneService.get_criterion_category(zone),
			PickUpAction.list_candidate_names(HaulZoneService.get_criterion_kind(zone), HaulZoneService.get_resource_name(zone))
		):
			pile_names.append(String(candidate["name"]))
		var storable := names_with_storage(individual, pile_names, task.context)
		if not pile_names.is_empty() and storable.is_empty():
			request_no_storage_abort(individual, task.context, pile_names)
			return
		# Spazio (2026-10-05): il viaggio parte solo se almeno un'unità di una risorsa con deposito entra a carico vuoto.
		var carriable: Array[String] = []
		for pile_name in storable:
			if individual.can_carry_one_unit_when_empty(pile_name):
				carriable.append(pile_name)
		if not storable.is_empty() and carriable.is_empty():
			request_no_room_abort(individual, task.context, storable)
			return
	var target_position_jitter: Vector2 = Vector2(randf_range(0.15, 0.85), randf_range(0.15, 0.85))
	var pickup := PickUpAction.new(
		target_cell, macro_state, HaulZoneService.get_resource_name(zone), HaulZoneService.get_quantity_requested(zone),
		HaulZoneService.get_criterion_kind(zone), HaulZoneService.get_criterion_category(zone), HaulZoneService.get_source_kind(zone)
	)
	var new_steps: Array[Action] = [WalkAction.new(Vector2(target_cell) + target_position_jitter), pickup]
	task.append_steps(new_steps)
	var description_count := task.step_descriptions.size()
	task.step_descriptions[description_count - 2] = "task_haul_resource_step_walk"
	task.step_descriptions[description_count - 1] = "task_haul_resource_step_pickup"


# Raccolta in una WorkArea (2026-09-27, richiesta utente — work areas passo 3a), chiamata all'inizio della Task e dopo
# ogni PickUp (anche a vuoto). Zona, rettangolo e filtro si rileggono dalla WorkArea (modifiche del giocatore subito
# valide; zona eliminata = fine viaggio). Se lo zaino ha ancora posto per qualcosa dell'ordine e la zona ha una cella
# raggiungibile con qualcosa (HaulZoneService.find_work_area_target_cell), accoda Walk + PickUp verso di lei; altrimenti
# il viaggio finisce (_end_work_area_trip).
func _continue_work_area_haul(individual: HumanIndividual, task: Task, world: World, zone: Dictionary) -> void:
	var area := HaulZoneService.resolve_work_area(zone)
	var macro_state: MacroCellState = null
	var names: Array[String] = []
	if area != null:
		macro_state = world.get_cell_state_at(area.macro_coords.x, area.macro_coords.y)
		names = HaulZoneService.allowed_names(zone, area)
		var fitting := HaulZoneService.fitting_names(individual, names)
		var found: Variant = HaulZoneService.find_work_area_target_cell(area, macro_state, fitting, individual)
		if found != null:
			var target_cell: Vector2i = found
			var target_position_jitter: Vector2 = Vector2(randf_range(0.15, 0.85), randf_range(0.15, 0.85))
			var pickup := PickUpAction.new(
				target_cell, macro_state, HaulZoneService.get_resource_name(zone), -1, HaulZoneService.get_criterion_kind(zone),
				HaulZoneService.get_criterion_category(zone), PickUpAction.SourceKind.TERRAIN
			)
			pickup.restricted_names = names
			var walk_target: Vector2 = Vector2(target_cell) + target_position_jitter + HaulZoneService.macro_offset_for(individual, area.macro_coords)
			var new_steps: Array[Action] = [WalkAction.new(walk_target), pickup]
			task.append_steps(new_steps)
			var description_count := task.step_descriptions.size()
			task.step_descriptions[description_count - 2] = "task_haul_resource_step_walk"
			task.step_descriptions[description_count - 1] = "task_haul_resource_step_pickup"
			return
		# Raccolta del magazzino (2026-10-11, HaulZoneService.STOCK_FILL_KEY): finita la risorsa dell'ordine, lo zaino si
		# riempie nella stessa zona con quello che il magazzino sta chiedendo.
		if bool(zone.get(HaulZoneService.STOCK_FILL_KEY, false)) and HaulZoneService.stock_fill_names_provider.is_valid():
			var fill_names: Array[String] = []
			for fill_name in HaulZoneService.stock_fill_names_provider.call():
				var candidate := String(fill_name)
				if names.has(candidate) or not HaulZoneService.work_area_accepts(area, candidate):
					continue
				if TerrainScatteredResourceService.is_resource_locked(candidate):
					continue
				# Senza un magazzino che la accetti finirebbe in un mucchio a terra (2026-11-27).
				if not WarehouseSelectionService.any_accepts(world, candidate):
					continue
				fill_names.append(candidate)
			var fill_fitting := HaulZoneService.fitting_names(individual, fill_names)
			var fill_found: Variant = HaulZoneService.find_work_area_target_cell(area, macro_state, fill_fitting, individual) \
				if not fill_fitting.is_empty() else null
			if fill_found != null:
				var fill_cell: Vector2i = fill_found
				var fill_jitter: Vector2 = Vector2(randf_range(0.15, 0.85), randf_range(0.15, 0.85))
				var fill_pickup := PickUpAction.new(
					fill_cell, macro_state, "", -1, PickUpAction.CriterionKind.ALL, -1, PickUpAction.SourceKind.TERRAIN
				)
				fill_pickup.restricted_names = fill_names
				var fill_walk_target: Vector2 = Vector2(fill_cell) + fill_jitter + HaulZoneService.macro_offset_for(individual, area.macro_coords)
				var fill_steps: Array[Action] = [WalkAction.new(fill_walk_target), fill_pickup]
				task.append_steps(fill_steps)
				var fill_count := task.step_descriptions.size()
				task.step_descriptions[fill_count - 2] = "task_haul_resource_step_walk"
				task.step_descriptions[fill_count - 1] = "task_haul_resource_step_pickup"
				return
	_end_work_area_trip(individual, task, world, zone, area, macro_state, names)


# Fine di un viaggio di raccolta in una WorkArea: ricerca del magazzino per le risorse raccolte nel viaggio (stessa
# forma del PickUp di sempre, consumata subito dopo da _handle_pending_warehouse_search) e, se il viaggio ha raccolto
# qualcosa, ripetizione: attiva, sotto il massimo della zona, zona ancora esistente e con qualcosa da raccogliere. La
# ripetizione passa dal segnale repeat_requested del PickUp che ha appena concluso (GameScene accoda la Task). Nessuna
# raccolta nel viaggio = nessuno scarico e nessuna ripetizione: la Task si chiude.
func _end_work_area_trip(
	individual: HumanIndividual, task: Task, world: World, zone: Dictionary, area: WorkArea, macro_state: MacroCellState, names: Array[String]
) -> void:
	var trip_resources: Array = task.context.get(HaulZoneService.CONTEXT_TRIP_RESOURCES, [])
	task.context.erase(HaulZoneService.CONTEXT_TRIP_RESOURCES)
	var searches: Array = []
	for trip_name in trip_resources:
		var carried: int = individual.get_carried_quantity(String(trip_name))
		if carried > 0:
			searches.append({"resource_name": String(trip_name), "quantity": carried})
	if searches.is_empty():
		if DebugLogging.ENABLED and DebugLogging.SHOW_PICKUP_LOGS:
			print("[PICKUP] #%d %s: raccolta nella zona chiusa — niente raccolto in questo viaggio." % [individual.id, individual.name])
		return
	task.context["pending_warehouse_search"] = {"searches": searches, "excluded_building_ids": []}
	if not TaskRepeatRules.is_enabled(task.context) or area == null:
		return
	# Nessun magazzino accetta niente di quello raccolto (2026-11-27): niente viaggio successivo, finirebbe in un altro
	# mucchio a terra. Al più resta il mucchio di questo viaggio.
	var any_storable := false
	for search in searches:
		if WarehouseSelectionService.any_accepts(world, String(search["resource_name"])):
			any_storable = true
			break
	if not any_storable:
		if DebugLogging.ENABLED and DebugLogging.SHOW_PICKUP_LOGS:
			print("[PICKUP] #%d %s: ripetizione nella zona fermata — nessun magazzino accetta il raccolto." % [individual.id, individual.name])
		return
	var repeats_done: int = TaskRepeatRules.get_count(task.context)
	var max_repeats: int = HaulZoneService.get_max_repeats(zone)
	if repeats_done >= max_repeats or not HaulZoneService.work_area_has_available(area, macro_state, names):
		if DebugLogging.ENABLED and DebugLogging.SHOW_PICKUP_LOGS:
			print("[PICKUP] #%d %s: ripetizione nella zona non richiesta (%d/%d)." % [individual.id, individual.name, repeats_done, max_repeats])
		return
	var finishing_step := task.get_current_action()
	if finishing_step is PickUpAction:
		(finishing_step as PickUpAction).repeat_requested.emit(individual, repeats_done + 1, zone.duplicate(true))


# Consuma task.context[ProduceAction.CONTEXT_PENDING_OUTPUT_DELIVERY] (2026-10-08, consegna a metà ordine — vedi
# ProduceAction, CONSEGNA A METÀ ORDINE). Lo step corrente è la ProduceAction ferma per i Prodotti finiti pieni: prima di
# lei entra lo stesso step di consegna di fine ordine (RetrieveAction in modalità deliver_to_warehouse, solo dai
# Prodotti finiti, quanti ne entrano nello zaino), attivato subito. Il resto lo fa il meccanismo di sempre: a prelievo
# fatto la ricerca del magazzino (_search_warehouse_for_resource, con CONTEXT_OUTPUT_DELIVERY_ROUND) mette cammino e
# scarico subito dopo e il ritorno all'edificio; poi la ProduceAction torna corrente e riprende. Stessi controlli
# preventivi dello step di consegna (zaino, magazzino che accetta): se non passano, niente giro, il blocco resta con il
# suo messaggio e la richiesta si ripete dal giorno dopo.
func _handle_pending_output_delivery(individual: HumanIndividual, task: Task, world: World) -> void:
	if not task.context.has(ProduceAction.CONTEXT_PENDING_OUTPUT_DELIVERY):
		return
	task.context.erase(ProduceAction.CONTEXT_PENDING_OUTPUT_DELIVERY)
	var produce := task.get_current_action() as ProduceAction
	if produce == null or produce.target_building == null or world == null:
		return
	var building := produce.target_building
	var resource_name := _pick_output_resource_to_deliver(building, produce.resource_name)
	var units := 0
	var resource_rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	if resource_rules != null and resource_rules.space_per_unit > 0.0 and individual.can_carry_variety(resource_name):
		var free_space: float = individual.max_carry_capacity - individual.get_carried_space()
		units = mini(BuildingStorageService.get_auto_available_quantity(building, resource_name), int(floor(free_space / resource_rules.space_per_unit)))
	var destination: Building = null
	if units > 0:
		var excluded_ids: Array[int] = [building.id]
		destination = WarehouseSelectionService.find_best(
			world, individual.position, individual.home_macro_coords, resource_name,
			units + individual.get_carried_quantity(resource_name), excluded_ids, PathfindingService.reachability_for(individual)
		)
	if destination == null:
		var game_data: GameData = GameSettings.active_game_data
		task.context[ProduceAction.CONTEXT_OUTPUT_DELIVERY_RETRY_DAY] = game_data.get_absolute_day() + 1 if game_data != null else 0
		if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
			print("[PRODUCE DELIVERY] #%d %s: Prodotti finiti pieni a %s #%d ma nessun deposito accetta '%s' (o zaino pieno) — resta fermo, nuovo tentativo domani." % [
				individual.id, individual.name, building.building_type_name, building.id, resource_name
			])
		return
	task.context[ProduceAction.CONTEXT_OUTPUT_DELIVERY_ROUND] = building.id
	var new_steps: Array[Action] = [RetrieveAction.new(building, resource_name, units, -1, true)]
	var descriptions: Array[String] = ["task_produce_step_deliver"]
	task.insert_steps_before_current(new_steps, descriptions)
	task.get_current_action().activate(individual, task.context)
	if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
		print("[PRODUCE DELIVERY] #%d %s: Prodotti finiti pieni a %s #%d — porta %d '%s' al deposito e poi riprende l'ordine." % [
			individual.id, individual.name, building.building_type_name, building.id, units, resource_name
		])


# Risorsa da portare via dai Prodotti finiti a metà ordine: il prodotto dell'ordine se c'è, altrimenti quella con più
# pezzi (a parità, in ordine di nome), così il posto si libera anche se l'uscita è piena di altro.
static func _pick_output_resource_to_deliver(building: Building, order_resource_name: String) -> String:
	if int(building.production_output.get(order_resource_name, 0)) > 0:
		return order_resource_name
	var best_name := ""
	var best_count := 0
	for raw_name in building.production_output.keys():
		var count := int(building.production_output[raw_name])
		if count > best_count or (count == best_count and count > 0 and String(raw_name) < best_name):
			best_count = count
			best_name = String(raw_name)
	return best_name if best_name != "" else order_resource_name


# Edificio di produzione del giro di consegna a metà ordine in corso (ProduceAction.CONTEXT_OUTPUT_DELIVERY_ROUND), o
# null se nessun giro è in corso: la ProduceAction della Task con quell'edificio.
static func _get_output_delivery_round_building(task: Task) -> Building:
	if not task.context.has(ProduceAction.CONTEXT_OUTPUT_DELIVERY_ROUND):
		return null
	var building_id := int(task.context[ProduceAction.CONTEXT_OUTPUT_DELIVERY_ROUND])
	for step in task.steps:
		if step is ProduceAction and (step as ProduceAction).target_building != null and (step as ProduceAction).target_building.id == building_id:
			return (step as ProduceAction).target_building
	return null


func _handle_pending_warehouse_search(individual: HumanIndividual, task: Task, world: World) -> void:
	if not task.context.has("pending_warehouse_search"):
		return
	var search: Dictionary = task.context["pending_warehouse_search"]
	task.context.erase("pending_warehouse_search")

	var searches: Array = []
	if search.has("searches"):
		searches = search["searches"]
	else:
		searches = [{"resource_name": search.get("resource_name", ""), "quantity": search.get("quantity", 0)}]

	# Costruita manualmente (int(id) per elemento), non Array[int](search.get(...)) — stesso motivo
	# di UnloadAction.activate (vedi lì): gestisce anche un context deserializzato da JSON (numeri
	# sempre float, mai int).
	var excluded_building_ids: Array[int] = []
	for raw_id in search.get("excluded_building_ids", []):
		excluded_building_ids.append(int(raw_id))
	var discard_on_failure: bool = bool(search.get("discard_on_failure", false))

	# Magazzini già scelti in QUESTA richiesta: un Unload deposita tutto ciò che l'edificio accetta,
	# quindi se find_best restituisce per una seconda varietà lo stesso magazzino già scelto per una
	# precedente, non si accoda un secondo Walk+Unload identico (viaggio sprecato).
	var targeted_building_ids: Array[int] = []
	# Prodotti delle cacce del gestore scorte (2026-10-19, HuntProductAllocationService; destinazione col segno ":auto"):
	# prima, per ogni risorsa, gli scarichi alle postazioni che coprono i minimi (con il tetto della loro parte), poi il
	# resto alla destinazione scelta. In due giri, così ogni scarico al magazzino (che lascia tutto ciò che accetta) viene
	# dopo quelli alle postazioni. Le cacce ordinate dal giocatore (2026-10-31, richiesta utente — dal 2026-10-22 passavano
	# anche loro dai minimi) vanno solo alla destinazione scelta, col giro normale qui sotto.
	var auto_destination := ButcherDestinationService.get_destination(task.context)
	if task.context.has(ButcherDestinationService.CONTEXT_KEY) and ButcherDestinationService.is_auto(auto_destination):
		var remainders: Array[Dictionary] = []
		for entry in searches:
			var resource_name := String(entry.get("resource_name", ""))
			var quantity := int(entry.get("quantity", 0))
			var rest := _plan_allocated_unloads(individual, task, world, resource_name, quantity, auto_destination, excluded_building_ids, targeted_building_ids)
			if rest > 0:
				remainders.append({"resource_name": resource_name, "quantity": rest})
		for entry in remainders:
			_search_warehouse_for_resource(
				individual, task, world, String(entry["resource_name"]), int(entry["quantity"]),
				excluded_building_ids, discard_on_failure, targeted_building_ids, true
			)
		return
	for entry in searches:
		_search_warehouse_for_resource(
			individual, task, world, String(entry.get("resource_name", "")), int(entry.get("quantity", 0)),
			excluded_building_ids, discard_on_failure, targeted_building_ids
		)


# Parte di `quantity` di `resource_name` che va alle postazioni per coprire i minimi (HuntProductAllocationService):
# un Walk+Unload per postazione, con il tetto della sua parte (UnloadAction.planned_quantities). Ritorna quanto resta per il
# magazzino (la parte del magazzino e quella delle postazioni senza posto). Uno scarico già programmato più avanti per la
# risorsa (re-routing di un residuo) la consegna lui: 0, nessun passo nuovo.
func _plan_allocated_unloads(
	individual: HumanIndividual, task: Task, world: World, resource_name: String, quantity: int, destination: String,
	excluded_building_ids: Array[int], targeted_building_ids: Array[int]
) -> int:
	if resource_name == "" or quantity <= 0:
		return 0
	if ButcherDestinationService.resource_kind(resource_name) == "":
		return quantity
	if _find_later_planned_unload(task, resource_name) != null:
		return 0
	var reachability := PathfindingService.reachability_for(individual)
	var rest := 0
	for share in HuntProductAllocationService.allocate(resource_name, quantity, destination):
		var target := String(share["target"])
		var share_quantity := int(share["quantity"])
		var building := ButcherDestinationService.find_target_building(
			world, individual.position, individual.home_macro_coords, resource_name, target, 1, excluded_building_ids, reachability
		)
		if building == null:
			rest += share_quantity
			continue
		if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
			print("[HUNT SPLIT] #%d %s: %d %s -> %s #%d (minimi del gestore scorte)." % [
				individual.id, individual.name, share_quantity, resource_name, building.building_type_name, building.id
			])
		if targeted_building_ids.has(building.id):
			var shared_unload := _find_later_unload_to(task, building)
			if shared_unload != null:
				if not shared_unload.planned_resources.has(resource_name):
					shared_unload.planned_resources.append(resource_name)
				shared_unload.planned_quantities[resource_name] = int(shared_unload.planned_quantities.get(resource_name, 0)) + share_quantity
				continue
		targeted_building_ids.append(building.id)
		var macro_offset: Vector2 = Vector2(Vector2i(building.macro_x, building.macro_y) - individual.home_macro_coords) * World.WIDTH
		var jitter := Vector2(randf_range(0.15, 0.85), randf_range(0.15, 0.85))
		var unload := UnloadAction.new(building, UnloadAction.DepositKind.RESOURCE)
		unload.planned_resources.append(resource_name)
		unload.planned_quantities[resource_name] = share_quantity
		unload.only_preferred_resources = true
		unload.preferred_destination = ButcherDestinationService.compose(target, target)
		var new_steps: Array[Action] = [WalkAction.new(Vector2(building.micro_x, building.micro_y) + macro_offset + jitter), unload]
		task.append_steps(new_steps)
	return rest


# Primo scarico programmato (UnloadAction.planned_resources) per `resource_name` nei passi SUCCESSIVI a quello corrente
# (indice > current_step_index), o null. I passi già eseguiti, compreso quello corrente, non contano.
static func _find_later_planned_unload(task: Task, resource_name: String) -> UnloadAction:
	for i in range(task.current_step_index + 1, task.steps.size()):
		var step: Action = task.steps[i]
		if step is UnloadAction and (step as UnloadAction).planned_resources.has(resource_name):
			return step as UnloadAction
	return null


# Ultimo scarico verso `building` nei passi successivi a quello corrente, o null — quello appena accodato da questa
# stessa ricerca per un'altra varietà.
static func _find_later_unload_to(task: Task, building: Building) -> UnloadAction:
	for i in range(task.steps.size() - 1, task.current_step_index, -1):
		var step: Action = task.steps[i]
		if step is UnloadAction and (step as UnloadAction).target_building == building:
			return step as UnloadAction
	return null


# Rete di sicurezza (2026-09-27, richiesta utente — viaggi doppi dopo la macellazione): salta, a partire dal passo
# corrente, gli scarichi programmati (planned_resources non vuoto) per cui nello zaino non c'è più NESSUNA delle
# loro risorse, insieme alla camminata che li precede subito. La condizione è per singolo scarico, non "zaino
# vuoto": se lo zaino si svuota a metà, gli scarichi successivi con carico ancora valido restano. Gli scarichi non
# programmati dalla ricerca (manuali, trasporto, consegne) non si saltano mai. Nessuno step viene attivato qui: il
# chiamante attiva quello su cui ci si ferma (o chiude la Task se è finita). Ritorna quanti step ha saltato.
static func _skip_unloads_without_cargo(individual: HumanIndividual, task: Task) -> int:
	var skipped := 0
	while not task.is_finished():
		var current := task.get_current_action()
		var unload_step: UnloadAction = null
		var steps_to_skip := 0
		if current is UnloadAction:
			unload_step = current as UnloadAction
			steps_to_skip = 1
		elif current is WalkAction and task.current_step_index + 1 < task.steps.size() and task.steps[task.current_step_index + 1] is UnloadAction:
			unload_step = task.steps[task.current_step_index + 1] as UnloadAction
			steps_to_skip = 2
		if unload_step == null or unload_step.has_cargo_for(individual):
			break
		if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
			print("[UNLOAD SKIP] #%d %s: '%s' — scarico verso id=%s saltato, nello zaino non c'è più nessuna delle sue risorse %s." % [
				individual.id, individual.name, task.task_name,
				str(unload_step.target_building.id) if unload_step.target_building != null else "?", str(unload_step.planned_resources)
			])
		for _i in range(steps_to_skip):
			task.advance_to_next_step()
		skipped += steps_to_skip
	return skipped


func _search_warehouse_for_resource(
	individual: HumanIndividual, task: Task, world: World, resource_name: String, quantity: int,
	excluded_building_ids: Array[int], discard_on_failure: bool, targeted_building_ids: Array[int], skip_preference: bool = false
) -> void:
	if resource_name == "" or quantity <= 0:
		return

	# Niente viaggi doppi (2026-09-27, richiesta utente): se nei passi SUCCESSIVI a quello corrente c'è già uno scarico
	# programmato per questa risorsa, la consegnerà lui — nessuna destinazione in più. Solo i passi successivi: uno
	# scarico programmato già eseguito (es. magazzino pieno all'arrivo, risorsa rimasta nello zaino) non conta, e il
	# re-routing cerca normalmente un'alternativa.
	# Giro di rifornimento (2026-09-29, richiesta utente — avanzo dell'Unload al cantiere o del Retrieve): il Walk+Unload
	# verso il magazzino va SUBITO dopo lo scarico appena concluso, prima che lo step bloccato torni corrente — non in
	# fondo alla Task, dopo la Build, dove l'avanzo resterebbe nello zaino finché la Build è ferma. Per lo stesso motivo
	# non conta uno scarico programmato più avanti nella Task (sarebbe comunque dopo la Build).
	var in_supply_round := MaterialSupplyService.is_in_supply_round(task)
	# Consegna a metà ordine (2026-10-08, _handle_pending_output_delivery): come il giro di rifornimento, cammino e scarico
	# subito dopo lo step corrente e poi il ritorno all'edificio di produzione, prima della ProduceAction ferma.
	var output_round_building := _get_output_delivery_round_building(task)
	var already_planned: UnloadAction = null if in_supply_round or output_round_building != null else _find_later_planned_unload(task, resource_name)
	if already_planned != null:
		if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
			print("[WAREHOUSE SEARCH] '%s': già in programma uno scarico più avanti (edificio id=%s) — nessun Walk+Unload aggiuntivo." % [
				resource_name, str(already_planned.target_building.id) if already_planned.target_building != null else "?"
			])
		return

	# Preferenza per la postazione di lavoro (2026-09-27, richiesta utente — Task con CONTEXT_PREFER_RECIPE_WORKSTATION,
	# oggi la macellazione): solo per le risorse con SecondaryResourceRules.prefers_recipe_workstation (oggi la carne),
	# prima la postazione più vicina che ne è una ricetta e ne accetta almeno un'unità (la carne al focolare, dove verrà
	# cotta). Le altre (pelli, ossa, tendini) vanno al magazzino con find_best anche se sono ingredienti di ricette del
	# focolare (2026-10-02, richiesta utente): una Build non preleva mai da una postazione di lavoro. Lo scarico alla
	# postazione è marcato only_preferred_resources: lì entrano solo le risorse con il flag, il resto dello zaino resta
	# addosso. Il residuo lo ricolloca UnloadAction con il re-routing normale verso un magazzino.
	# Dal 2026-10-03 (essiccazione passo 4) la preferenza segue la destinazione scelta dal giocatore nell'ordine di caccia
	# (ButcherDestinationService: focolare come sopra, essiccatoio per i suoi ingredienti ad avanzamento automatico,
	# magazzino = nessuna preferenza).
	# `skip_preference` (2026-10-19): resto delle cacce del gestore scorte dopo la divisione per i minimi, che va al
	# magazzino o alla destinazione scelta per ciò che avanza — già decisa da HuntProductAllocationService.
	var candidate: Building = null
	if not skip_preference:
		candidate = ButcherDestinationService.find_preferred_building(
			world, individual.position, individual.home_macro_coords, resource_name,
			ButcherDestinationService.get_destination(task.context), 1, excluded_building_ids,
			PathfindingService.reachability_for(individual)
		)
	var via_workstation_preference := candidate != null
	if candidate == null:
		candidate = WarehouseSelectionService.find_best(
			world, individual.position, individual.home_macro_coords, resource_name, quantity, excluded_building_ids,
			PathfindingService.reachability_for(individual)
		)
		if not skip_preference:
			_notify_processing_station_full(individual, task, resource_name, candidate)
	if candidate != null:
		if targeted_building_ids.has(candidate.id):
			# Stesso magazzino già scelto per un'altra varietà in questa ricerca: la risorsa si aggiunge alle
			# risorse programmate di quello scarico (2026-09-27, planned_resources).
			var shared_unload := _find_later_unload_to(task, candidate)
			if shared_unload != null and not shared_unload.planned_resources.has(resource_name):
				shared_unload.planned_resources.append(resource_name)
			if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
				print("[WAREHOUSE SEARCH] '%s': magazzino id=%d già scelto per un'altra varietà — nessun Walk+Unload aggiuntivo." % [
					resource_name, candidate.id
				])
			return
		targeted_building_ids.append(candidate.id)
		var macro_offset: Vector2 = Vector2(Vector2i(candidate.macro_x, candidate.macro_y) - individual.home_macro_coords) * World.WIDTH
		# Jitter (2026-09-17, richiesta utente — bugfix "i pipottini si fermano sempre nell'angolo in
		# alto a sinistra della microcella", sovrapposti quando più portatori consegnano allo stesso
		# magazzino) — STESSO principio di GameScene._assign_pickup_task/Building.get_resumable_
		# task_context, offset casuale interno alla cella applicato SOLO al punto di arrivo del Walk.
		var target_position_jitter: Vector2 = Vector2(randf_range(0.15, 0.85), randf_range(0.15, 0.85))
		var candidate_position: Vector2 = Vector2(candidate.micro_x, candidate.micro_y) + macro_offset + target_position_jitter
		# DepositKind.RESOURCE passato esplicitamente (2026-09-10, richiesta utente — scollegare il
		# ramo di UnloadAction dalla nullità di target_building): `candidate` qui è sempre un Building
		# risolto (vedi guardia `if candidate != null` sopra), stesso comportamento di ramo fisico di
		# prima di questo passo, ora reso esplicito invece che dedotto dalla non-nullità dell'argomento.
		var planned_unload := UnloadAction.new(candidate, UnloadAction.DepositKind.RESOURCE)
		planned_unload.planned_resources.append(resource_name)
		planned_unload.only_preferred_resources = via_workstation_preference
		if via_workstation_preference:
			planned_unload.preferred_destination = ButcherDestinationService.get_destination(task.context)
		var new_steps: Array[Action] = [WalkAction.new(candidate_position), planned_unload]
		if in_supply_round:
			# Avanzo dello scarico AL CANTIERE (fine del giro): dopo il magazzino il pipottino torna al cantiere e riprende
			# lo step bloccato da lì. Un solo Walk di ritorno, aggiunto dalla prima varietà: le successive si inseriscono
			# subito dopo lo step corrente, quindi prima di esso, e il ritorno resta l'ultimo.
			var site := MaterialSupplyService.get_supply_target(task)
			var current_unload := task.get_current_action() as UnloadAction
			if site != null and current_unload != null and current_unload.target_building == site and targeted_building_ids.size() == 1:
				new_steps.append(WalkAction.new(MaterialSupplyService.building_point(individual, site)))
			task.insert_steps_after_current(new_steps)
		elif output_round_building != null:
			# Il ritorno all'edificio solo dopo il prelievo della consegna (non per un re-routing da magazzino pieno, che si
			# inserisce prima del ritorno già in programma) e una volta sola.
			var current_retrieve := task.get_current_action() as RetrieveAction
			if current_retrieve != null and current_retrieve.deliver_to_warehouse and targeted_building_ids.size() == 1:
				new_steps.append(WalkAction.new(MaterialSupplyService.building_point(individual, output_round_building)))
			task.insert_steps_after_current(new_steps)
		else:
			task.append_steps(new_steps)
		if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
			print("[WAREHOUSE SEARCH] magazzino trovato: id=%d — Walk+Unload accodati alla Task corrente (esclusi finora: %s)." % [
				candidate.id, str(excluded_building_ids)
			])
		return

	if discard_on_failure:
		# Scenario B2 — re-routing fallito (2026-09-09, richiesta utente iniziale — nota di
		# contesto in fase di indagine; UNIFICATO 2026-09-12 sotto discard_carried_resource, che
		# prima duplicava qui lo stesso azzeramento inline senza log/commento dedicato): nessun
		# magazzino alternativo trovato dopo che il target originale è risultato pieno all'arrivo.
		# Vedi HumanIndividual.discard_carried_resource per il log/il TODO sul futuro sistema di
		# scarico a terra — questo print resta qui SOLO per il contesto SPECIFICO del re-routing
		# (perché la ricerca è scattata: magazzino pieno), non duplicato dal log generico della
		# funzione condivisa.
		if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
			print("[WAREHOUSE SEARCH] nessun magazzino alternativo trovato per resource_name='%s' quantity=%d dopo re-routing (magazzino originale pieno all'arrivo)." % [
				resource_name, quantity
			])
		# Zaino multi-risorsa (2026-09-20, richiesta utente — una ricerca per varietà residua): scarta SOLO
		# la varietà di questa ricerca (discard_carried_resource_entry), non l'intero zaino: le altre
		# varietà possono aver già trovato un altro magazzino. Con zaino mono-risorsa l'effetto è quello di
		# prima.
		var discarded_quantity: int = individual.discard_carried_resource_entry(resource_name)
		if discarded_quantity > 0:
			carried_resource_discarded.emit(individual, resource_name, discarded_quantity)
		return

	# Scenario B1 — ricerca INIZIALE (PickUpAction) senza candidato (2026-09-12, richiesta utente
	# — fix unificato "scarico a terra": DECISIONE CAMBIATA rispetto al comportamento precedente,
	# che qui lasciava l'individuo "con la merce in spalla, nessuna perdita" — ora invece scarta
	# anche questo caso, stessa funzione condivisa di B2/Scenario A) — nessun edificio "vicino da
	# abbandonare" in questo caso (a differenza di B2, qui non c'è mai stato un target da cui
	# ripartire), ma il risultato pratico è lo stesso: la Task (solo [Walk, PickUp] per
	# haul_resource) termina qui SENZA aver mai raggiunto un Unload — individual.stop() poco dopo,
	# in apply_action, chiuderebbe comunque lo zaino via il proprio hook di sicurezza (vedi
	# HumanIndividual.stop()), ma scartare QUI, PRIMA della terminazione, è più diretto e
	# corrisponde esattamente al punto richiesto ("prima o durante la terminazione della Task").
	if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
		print("[WAREHOUSE SEARCH] nessun magazzino trovato per resource_name='%s' quantity=%d — nessun edificio da abbandonare in questo caso, ma nessuna destinazione disponibile." % [
			resource_name, quantity
		])
	# Cibo senza deposito (2026-10-31, richiesta utente — "se sta morendo di fame come può non mangiarselo?"): invece di
	# buttarlo lo mangia sul posto, con il rifornimento dallo zaino (riserva corporea, poi provviste). L'avanzo resta
	# nello zaino e a Task chiusa segue la regola del carico (release_orphan_cargo).
	if _queue_eat_from_backpack(individual, task, resource_name):
		return
	var discarded_quantity_b1: int = individual.discard_carried_resource_entry(resource_name)
	if discarded_quantity_b1 > 0:
		carried_resource_discarded.emit(individual, resource_name, discarded_quantity_b1)


# true se `resource_name` nello zaino è cibo commestibile: accoda subito dopo lo step corrente un rifornimento dallo
# zaino (stesso step di emergency_restock_backpack), uno solo anche se più varietà di cibo restano senza deposito.
static func _queue_eat_from_backpack(individual: HumanIndividual, task: Task, resource_name: String) -> bool:
	if not individual.carried_resources.has(resource_name) \
			or not FoodSelectionService.has_edible_food({resource_name: individual.carried_resources[resource_name]}):
		return false
	var next_index := task.current_step_index + 1
	if next_index < task.steps.size():
		var next_step := task.steps[next_index] as RestockPouchAction
		if next_step != null and next_step.source_kind == RestockPouchAction.SourceKind.BACKPACK:
			return true
	var meal := RestockPouchAction.new(null, RestockPouchAction.SourceKind.BACKPACK)
	meal.inline_meal = true
	var new_steps: Array[Action] = [meal]
	var descriptions: Array[String] = ["task_restock_step_backpack"]
	task.insert_steps_after_current(new_steps, descriptions)
	return true


# Pasto a raccolta finita (2026-11-03, richiesta utente — "prende da quello che sta raccogliendo e se lo magna"): con la
# soglia di emergenza attiva e cibo nello zaino mangia sul posto, prima del cammino verso il magazzino o la cella
# successiva. Chiamata dopo le ricerche di fine step, che possono aver appena accodato quel cammino.
func _eat_after_pickup_if_hungry(individual: HumanIndividual, task: Task, action: Action, game_data: GameData) -> void:
	if not action is PickUpAction or game_data == null or task.context.has(CONTEXT_PENDING_TASK_ABORT):
		return
	if _active_food_need_priority(individual, _resolve_age_band(individual, game_data)) != INTERRUPT_PRIORITY_EMERGENCY_RESTOCK:
		return
	for resource_name in individual.carried_resources.keys():
		if _queue_eat_from_backpack(individual, task, String(resource_name)):
			if DebugLogging.should_log_restock(individual.id):
				print("[RESTOCK] #%d %s: fame a raccolta finita, mangia dallo zaino (calorie=%.1f)." % [individual.id, individual.name, individual.food_calories_held])
			return


# true se `task` può proseguire fino alla raccolta invece di interrompersi per il magazzino (2026-11-03): lavoro normale,
# riserva corporea almeno a FOOD_HAUL_MIN_RESERVE_RATIO e cibo tra ciò che raccoglierà (il pasto è _eat_after_pickup_if_hungry).
static func _can_eat_from_harvest(individual: HumanIndividual, task: Task) -> bool:
	if task.interrupt_priority != -1 or individual.body_calories_capacity <= 0.0:
		return false
	if individual.body_calories < FOOD_HAUL_MIN_RESERVE_RATIO * individual.body_calories_capacity:
		return false
	return _will_collect_food(task)


# Prossima raccolta della task: con un PickUp già in programma conta il cibo davvero presente nella sua microcella; alla
# ricerca iniziale nella zona, che non ha ancora una cella, conta se l'ordine ammette del cibo.
static func _will_collect_food(task: Task) -> bool:
	for i in range(task.current_step_index, task.steps.size()):
		var pickup := task.steps[i] as PickUpAction
		if pickup == null:
			continue
		for candidate in pickup._build_candidates():
			if float(candidate["density"]) > 0.0:
				return true
		return false
	if not task.get_current_action() is SearchHaulZoneAction:
		return false
	var zone := HaulZoneService.get_zone(task.context)
	if zone.is_empty():
		return false
	var area := HaulZoneService.resolve_work_area(zone)
	var names: Array[String] = HaulZoneService.allowed_names(zone, area) if area != null \
		else PickUpAction.list_candidate_names(HaulZoneService.get_criterion_kind(zone), HaulZoneService.get_resource_name(zone))
	var is_category: bool = HaulZoneService.get_criterion_kind(zone) == PickUpAction.CriterionKind.CATEGORY
	for candidate_name in names:
		var rules := CaloricCalculator.get_caloric_source_rules(candidate_name)
		if rules == null or rules.calories_per_unit <= 0.0 or rules.space_per_unit <= 0.0:
			continue
		if not is_category or int(rules.category) == HaulZoneService.get_criterion_category(zone):
			return true
	return false


# Consuma task.context["pending_thought_target_search"] (2026-09-10, richiesta utente — handler di
# ricerca per i pensieri, PARALLELO a _handle_pending_warehouse_search sopra ma per il ramo PENSIERO
# di UnloadAction: stesso canale generico/stesso momento di consumo — DOPO on_complete(), PRIMA di
# advance_to_next_step(), vedi apply_action) — usa ThoughtTargetSelectionService invece di
# WarehouseSelectionService come unica differenza di dominio. No-op immediato se la chiave non è
# presente, stesso motivo/stessa economicità di _handle_pending_warehouse_search: questa funzione è
# chiamata ad OGNI step completato di OGNI Task.
#
# Struttura del Dictionary DELIBERATAMENTE più piccola di pending_warehouse_search — SOLO
# excluded_building_ids (nessun resource_name/quantity, che non hanno senso per un pensiero: nessuna
# categoria/capacità residua da verificare, vedi ThoughtTargetSelectionService.find_best) e nessun
# discard_on_failure: quel campo esiste sull'altro canale per distinguere re-routing (perdita
# TEMPORANEA della merce) da ricerca iniziale (nessuna perdita) — qui non esiste ancora uno scenario
# di re-routing (nessun chiamante reale scrive ancora questa chiave, vedi nota in testa al file), e
# comunque non c'è alcun side-effect distruttivo equivalente a carried_* da poter scartare: un
# pensiero non depositato semplicemente resta pending sull'individuo (vedi ramo "nessun candidato"
# sotto), stesso trattamento "nessuna perdita" già riservato alla ricerca INIZIALE del magazzino.
# `excluded_building_ids` viene comunque letto/passato per permettere a un futuro chiamante di
# escludere edifici già provati (es. un secondo tentativo dopo un fallimento), stesso principio
# dell'omonimo campo sull'altro canale — semplicemente non c'è ancora nessuno che lo faccia crescere.
func _handle_pending_thought_target_search(individual: HumanIndividual, task: Task, world: World) -> void:
	if not task.context.has("pending_thought_target_search"):
		return
	var search: Dictionary = task.context["pending_thought_target_search"]
	task.context.erase("pending_thought_target_search")

	# Costruita manualmente (int(id) per elemento), non Array[int](search.get(...)) — stesso motivo
	# di _handle_pending_warehouse_search sopra: gestisce anche un context deserializzato da JSON
	# (numeri sempre float, mai int).
	var excluded_building_ids: Array[int] = []
	for raw_id in search.get("excluded_building_ids", []):
		excluded_building_ids.append(int(raw_id))

	var candidate := ThoughtTargetSelectionService.find_best(
		world, individual.position, individual.home_macro_coords, excluded_building_ids,
		PathfindingService.reachability_for(individual)
	)
	if candidate != null:
		var macro_offset: Vector2 = Vector2(Vector2i(candidate.macro_x, candidate.macro_y) - individual.home_macro_coords) * World.WIDTH
		# Jitter — STESSO principio di _handle_pending_warehouse_search sopra (2026-09-17, richiesta
		# utente, bugfix "angolo in alto a sinistra"/sovrapposizione).
		var target_position_jitter: Vector2 = Vector2(randf_range(0.15, 0.85), randf_range(0.15, 0.85))
		var candidate_position: Vector2 = Vector2(candidate.micro_x, candidate.micro_y) + macro_offset + target_position_jitter
		# DepositKind.THOUGHT passato esplicitamente (stesso principio di DepositKind.RESOURCE in
		# _handle_pending_warehouse_search sopra) — `candidate` qui è sempre un Building risolto
		# (vedi guardia `if candidate != null`), coerente con target_building ora indipendente da
		# deposit_kind (vedi nota in testa a unload_action.gd).
		var new_steps: Array[Action] = [WalkAction.new(candidate_position), UnloadAction.new(candidate, UnloadAction.DepositKind.THOUGHT)]
		task.append_steps(new_steps)
		if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
			print("[THOUGHT TARGET SEARCH] edificio trovato: id=%d — Walk+Unload(THOUGHT) accodati alla Task corrente (esclusi finora: %s)." % [
				candidate.id, str(excluded_building_ids)
			])
		return

	# Nessun edificio con accepts_thoughts trovato — nessun side-effect equivalente a carried_* da
	# ripulire (vedi nota in testa alla funzione): il pensiero resta semplicemente pending
	# sull'individuo (individual.pending_thought, se già true, non viene toccato qui), la Task
	# prosegue/termina senza aver depositato. Nessuna perdita, non un fallimento distruttivo —
	# stesso trattamento "nessun candidato" già riservato alla ricerca INIZIALE del magazzino sopra.
	if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
		print("[THOUGHT TARGET SEARCH] nessun edificio con accepts_thoughts trovato — nessun deposito, la Task prosegue/termina senza aver depositato il pensiero.")


# Seguito noto (2026-09-27, richiesta utente — regola unica per ogni passo "allontanati"): true se `individual` sa già
# cosa farà dopo lo step corrente di `task` — altri step nella stessa Task dopo quello corrente, oppure Task in coda
# (task_queue, dove finiscono anche i viaggi ripetuti di transport e raccolta, accodati prima della fine dello scarico).
static func has_known_follow_up(individual: HumanIndividual, task: Task) -> bool:
	if task != null and task.current_step_index + 1 < task.steps.size():
		return true
	return not individual.task_queue.is_empty()


# Salta, a partire dallo step corrente, i passi "allontanati" (WalkAction.is_walk_away) quando c'è un seguito noto
# (has_known_follow_up): il pipottino resta dov'è e la Task successiva (o lo step successivo) parte da lì, lasciando
# ad A* la scelta del lato da cui uscire. Nessuno step viene attivato qui: il chiamante attiva quello su cui ci si
# ferma, o chiude la Task se è finita. Senza seguito noto l'allontanati resta.
static func _skip_walk_away_with_follow_up(individual: HumanIndividual, task: Task) -> void:
	while not task.is_finished():
		var current := task.get_current_action()
		if not (current is WalkAction and (current as WalkAction).is_walk_away):
			return
		if not has_known_follow_up(individual, task):
			return
		if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
			print("[WALK AWAY] #%d %s: '%s' — allontanati saltato, seguito noto (step successivi o coda di %d)." % [
				individual.id, individual.name, task.task_name, individual.task_queue.size()
			])
		task.advance_to_next_step()


# Consuma task.context["pending_walk_away_position"] scritto da UnloadAction.on_complete() (vedi lì)
# subito dopo un deposito FISICO riuscito (2026-09-09, richiesta utente — haul_resource, ultimo
# step "cammina via" — stesso schema di walk_away in Daydream). No-op se la chiave non è presente
# (il caso comune). A differenza di _handle_pending_warehouse_search sopra, non ha bisogno di
# `individual`/`world`: la posizione è già completamente risolta da chi ha scritto la chiave.
# Chiusura anticipata di una Task chiesta da uno step (2026-09-26): lo step scrive in Task.context questa
# chiave con il motivo, finish_current_step la consuma e chiude la Task come per un bersaglio non più
# valido (bisogno -> coda -> perditempo, nessun effetto di completamento). Oggi usata dalla caccia (arma
# sparita, bersaglio perso al lancio, tetto dei riavvicinamenti raggiunto).
const CONTEXT_PENDING_TASK_ABORT := "pending_task_abort"
# Chiave di task.context (2026-09-27): true = la ricerca del magazzino dopo una raccolta preferisce, per gli
# ingredienti di una ricetta, la postazione di lavoro più vicina (vedi _search_warehouse_for_resource). Dal 2026-10-03
# non è più scritta: la sostituisce ButcherDestinationService.CONTEXT_KEY, che la legge ancora come "focolare" per le
# Task dei salvataggi precedenti.
const CONTEXT_PREFER_RECIPE_WORKSTATION := "prefer_recipe_workstation"


# Riavvicinamento della caccia (2026-09-26, richiesta utente): AimAction/ThrowAction scrivono
# HuntService.CONTEXT_PENDING_REAPPROACH quando il tiro non parte (bersaglio uscito dalla gittata) o, dopo un
# tiro valido non letale, quando la caccia prosegue. Qui, con lo step richiedente ancora corrente, si
# inseriscono SUBITO DOPO di lui gli step per tornare sul bersaglio (HuntService.build_reapproach_steps):
#   - dopo la mira: [Approach, Aim] — il Throw già in coda resta e segue la nuova mira;
#   - dopo un lancio non partito o un tiro non letale: [Approach, Aim, Throw].
# I riavvicinamenti da tiro NON PARTITO contano verso HuntService.MAX_REAPPROACHES (contatore in
# Task.context, salvato con la Task): oltre il tetto la caccia si chiude. Quelli dopo un tiro valido no.
func _handle_pending_hunt_reapproach(individual: HumanIndividual, task: Task) -> void:
	if not task.context.has(HuntService.CONTEXT_PENDING_REAPPROACH):
		return
	var mode := String(task.context[HuntService.CONTEXT_PENDING_REAPPROACH])
	task.context.erase(HuntService.CONTEXT_PENDING_REAPPROACH)
	var requesting_action := task.get_current_action()
	var combat_target: CombatTarget = null
	if requesting_action is AimAction:
		combat_target = (requesting_action as AimAction).combat_target
	elif requesting_action is ThrowAction:
		combat_target = (requesting_action as ThrowAction).combat_target
	elif requesting_action is RecoverWeaponAction:
		combat_target = (requesting_action as RecoverWeaponAction).combat_target
	if combat_target == null:
		return
	# Tetto dei tiri a vuoto (2026-10-10, HuntService.MAX_MISSED_THROWS_PER_PREY): qui il recupero dell'arma è già
	# concluso (o l'arma non era scagliata), quindi si può lasciare la preda senza perderla. Chiusura come per preda persa:
	# caccia diretta chiusa, caccia in zona di nuovo in pattuglia (_redirect_zone_hunt_to_patrol) con la preda ignorata.
	if mode == HuntService.REAPPROACH_AFTER_THROW \
			and HuntService.get_missed_throws(task.context, combat_target.target_id) >= HuntService.MAX_MISSED_THROWS_PER_PREY:
		HuntService.log_event(individual, "%d tiri a vuoto su %s, preda lasciata." % [HuntService.MAX_MISSED_THROWS_PER_PREY, combat_target.describe()])
		if HuntZoneService.is_zone_hunt_task(task):
			HuntZoneService.ignore_prey(task.context, combat_target.target_id)
		task.context[CONTEXT_PENDING_TASK_ABORT] = "%d tiri a vuoto su %s, preda lasciata" % [
			HuntService.MAX_MISSED_THROWS_PER_PREY, combat_target.describe()
		]
		return
	if mode != HuntService.REAPPROACH_AFTER_THROW:
		var count: int = int(task.context.get(HuntService.CONTEXT_REAPPROACH_COUNT, 0)) + 1
		task.context[HuntService.CONTEXT_REAPPROACH_COUNT] = count
		if count > HuntService.MAX_REAPPROACHES:
			task.context[CONTEXT_PENDING_TASK_ABORT] = "tiro non partito per la %da volta, tetto di %d riavvicinamenti superato" % [count, HuntService.MAX_REAPPROACHES]
			return
		HuntService.log_event(individual, "riavvicinamento %d/%d a %s dopo un tiro non partito." % [count, HuntService.MAX_REAPPROACHES, combat_target.describe()])
	var include_throw := mode != HuntService.REAPPROACH_AFTER_AIM
	var new_steps := HuntService.build_reapproach_steps(combat_target, include_throw)
	var descriptions: Array[String] = ["task_hunt_step_approach", "task_hunt_step_aim"]
	if include_throw:
		descriptions.append("task_hunt_step_throw")
	task.insert_steps_after_current(new_steps, descriptions)


# Recupero dell'arma scagliata (2026-09-26, richiesta utente): ThrowAction scrive HuntService.
# CONTEXT_PENDING_WEAPON_RECOVERY quando l'arma, ancora integra, è rimasta a terra (preda uccisa o tiro a
# vuoto). Qui, con il ThrowAction ancora corrente, si inserisce subito dopo di lui un RecoverWeaponAction che
# porta con sé l'arma: da questo momento l'arma esiste solo in quello step.
func _handle_pending_hunt_weapon_recovery(individual: HumanIndividual, task: Task) -> void:
	if not task.context.has(HuntService.CONTEXT_PENDING_WEAPON_RECOVERY):
		return
	var request: Dictionary = task.context[HuntService.CONTEXT_PENDING_WEAPON_RECOVERY]
	task.context.erase(HuntService.CONTEXT_PENDING_WEAPON_RECOVERY)
	var throw_action := task.get_current_action() as ThrowAction
	if throw_action == null:
		return
	var weapon_name := String(request.get("weapon", ""))
	var recover := RecoverWeaponAction.new(
		weapon_name, int(request.get("uses", 0)), throw_action.combat_target, bool(request.get("prey_killed", false))
	)
	var new_steps: Array[Action] = [recover]
	var descriptions: Array[String] = ["task_hunt_step_recover_weapon"]
	task.insert_steps_after_current(new_steps, descriptions)
	HuntService.log_event(individual, "%s a terra: si va a recuperarla." % IconRegistry.get_resource_display_name(weapon_name))


# Macellazione dopo la caccia (2026-09-26): consuma HuntService.CONTEXT_PENDING_BUTCHER (scritto da
# RecoverWeaponAction dopo il recupero dell'arma, o da ThrowAction se l'arma si è rotta col colpo letale) e lo
# passa a chi ascolta butcher_after_hunt_requested. Qui nessuna decisione: lama in cintura, coda piena e carcassa
# ancora presente li valuta GameScene.
func _handle_pending_hunt_butcher(individual: HumanIndividual, task: Task) -> void:
	if not task.context.has(HuntService.CONTEXT_PENDING_BUTCHER):
		return
	var carcass: Dictionary = task.context[HuntService.CONTEXT_PENDING_BUTCHER]
	task.context.erase(HuntService.CONTEXT_PENDING_BUTCHER)
	# Serie di cacce (2026-10-01): passa alla macellazione, che conta la carne consegnata.
	var series := HuntZoneService.get_meat_series(task.context)
	if not series.is_empty():
		# Preda catturata (2026-10-09): le zone provate a vuoto si azzerano.
		var carried_series := series.duplicate()
		carried_series.erase(HuntZoneService.SERIES_TRIED_ZONES_KEY)
		carcass["hunt_zone_series"] = carried_series
	# Destinazione dei prodotti scelta nell'ordine di caccia (2026-10-03): passa alla macellazione.
	if task.context.has(ButcherDestinationService.CONTEXT_KEY):
		carcass["butcher_destination"] = String(task.context[ButcherDestinationService.CONTEXT_KEY])
	# Diagnosi (2026-09-27, macellazione accodata due volte): quale Task/step consuma la richiesta e quando.
	var step := task.get_current_action()
	HuntService.log_event(individual, "richiesta macellazione consumata: carcassa #%d, da %s, Task '%s' (istanza %d) step %d/%d %s (%s)." % [
		int(carcass.get("id", -1)), String(carcass.get("requested_by", "origine sconosciuta")), task.task_name,
		task.get_instance_id(), task.current_step_index + 1, task.steps.size(),
		step.get_script().get_global_name() if step != null else "-", HuntService.describe_now()
	])
	butcher_after_hunt_requested.emit(individual, carcass)


# Compagni di caccia al mucchio (2026-11-11): consuma ButcherAction.CONTEXT_PENDING_HELPERS, con la destinazione della
# macellazione, e lo passa a chi ascolta butcher_helpers_requested.
func _handle_pending_butcher_helpers(individual: HumanIndividual, task: Task) -> void:
	if not task.context.has(ButcherAction.CONTEXT_PENDING_HELPERS):
		return
	var request: Dictionary = (task.context[ButcherAction.CONTEXT_PENDING_HELPERS] as Dictionary).duplicate()
	task.context.erase(ButcherAction.CONTEXT_PENDING_HELPERS)
	if task.context.has(ButcherDestinationService.CONTEXT_KEY):
		request["butcher_destination"] = String(task.context[ButcherDestinationService.CONTEXT_KEY])
	butcher_helpers_requested.emit(individual, request)


# Trasporto del mucchio al magazzino (2026-09-27): consuma CONTEXT_PENDING_GROUND_PILE_HAUL e lo passa a chi ascolta
# ground_pile_haul_requested. Qui nessuna decisione: mucchio ancora presente, coda piena e magazzino disponibile li
# valuta GameScene.
# Macellazione a più viaggi (2026-10-01, richiesta utente): chiamata quando la Task con
# ButcherAction.CONTEXT_PILE_TRIPS ha finito i suoi passi (l'ultimo scarico del giro). Se il mucchio della carcassa
# esiste ancora e contiene prodotti della macellazione (ButcherAction.PRODUCT_NAMES), accoda Walk fino al mucchio +
# PickUp dal mucchio limitato a quei prodotti: il PickUp riscrive la ricerca del magazzino come il primo (carne
# preferibilmente alla workstation della ricetta, CONTEXT_PREFER_RECIPE_WORKSTATION, il resto al magazzino), quindi il
# giro si ripete da solo, senza un limite fisso. Niente viaggio (la Task si chiude normalmente) se:
#   - il mucchio è sparito o non ha più prodotti (deperiti o raccolti da altri);
#   - il viaggio precedente non ne ha tolto nessuno (totale non sceso: zaino senza posto, garanzia di terminazione);
#   - nessuna destinazione raggiungibile accetta i prodotti rimasti (si raccoglierebbe solo per scartare).
func _continue_butcher_pile_trips(individual: HumanIndividual, task: Task, world: World, game_data: GameData) -> void:
	if not task.context.has(ButcherAction.CONTEXT_PILE_TRIPS) or world == null:
		return
	var trips: Dictionary = task.context[ButcherAction.CONTEXT_PILE_TRIPS]
	var data: GameData = game_data if game_data != null else GameSettings.active_game_data
	var macro_coords := Vector2i(int(trips.get("macro_x", 0)), int(trips.get("macro_y", 0)))
	var microcell := Vector2i(int(trips.get("micro_x", 0)), int(trips.get("micro_y", 0)))
	var pile: GroundPile = GroundPileService.find_at(data, macro_coords, microcell) if data != null else null
	var macro_state := world.get_cell_state_at(macro_coords.x, macro_coords.y)
	if pile == null or macro_state == null:
		_log_butcher_trips_end(individual, "mucchio sparito")
		return
	var remaining: Array[String] = []
	var total := 0
	for product_name in ButcherAction.PRODUCT_NAMES:
		var quantity := pile.get_quantity(product_name)
		if quantity > 0:
			remaining.append(product_name)
			total += quantity
	if remaining.is_empty():
		_log_butcher_trips_end(individual, "mucchio senza più prodotti")
		return
	var last_total := int(trips.get("last_total", -1))
	if last_total >= 0 and total >= last_total:
		_log_butcher_trips_end(individual, "l'ultimo viaggio non ha raccolto nulla (restano %d)" % total)
		return
	if not _has_butcher_product_destination(individual, task, world, remaining):
		_log_butcher_trips_end(individual, "nessuna destinazione per %s" % str(remaining))
		return
	trips["last_total"] = total
	task.context[ButcherAction.CONTEXT_PILE_TRIPS] = trips
	# Magazzini rifiutati nel giro precedente (UnloadAction): un nuovo giro riparte da zero, possono aver fatto posto.
	task.context.erase("warehouse_search_excluded_building_ids")
	var macro_offset: Vector2 = Vector2(macro_coords - individual.home_macro_coords) * World.WIDTH
	var pickup := PickUpAction.new(
		microcell, macro_state, remaining[0], -1, PickUpAction.CriterionKind.ALL, -1, PickUpAction.SourceKind.GROUND_PILE
	)
	pickup.restricted_names = remaining
	var new_steps: Array[Action] = [WalkAction.new(pile.get_position() + macro_offset), pickup]
	task.append_steps(new_steps)
	var description_count := task.step_descriptions.size()
	task.step_descriptions[description_count - 2] = "task_butcher_step_return_to_pile"
	task.step_descriptions[description_count - 1] = "task_haul_resource_step_pickup"
	if HuntService.is_logging() or (DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS):
		print("[BUTCHER] #%d %s: nuovo viaggio al mucchio %s/%s — restano %d unità di %s." % [
			individual.id, individual.name, str(macro_coords), str(microcell), total, str(remaining)
		])


# Avviso "postazione piena" (2026-10-03 — essiccatoio, poi generico per ogni postazione di lavorazione): con una
# destinazione di lavorazione, una risorsa che dovrebbe andarci non ha trovato posto in nessuna postazione di quel tipo e
# ripiega su un magazzino (`fallback` non nullo). Solo avviso: lo scarico non cambia. Una volta per Task e per risorsa.
func _notify_processing_station_full(individual: HumanIndividual, task: Task, resource_name: String, fallback: Building) -> void:
	if fallback == null:
		return
	var destination := ButcherDestinationService.get_destination(task.context)
	if not ButcherDestinationService.is_processing_resource(destination, resource_name):
		return
	var notified: Array = task.context.get(CONTEXT_PROCESSING_FULL_NOTIFIED, [])
	if notified.has(resource_name):
		return
	notified.append(resource_name)
	task.context[CONTEXT_PROCESSING_FULL_NOTIFIED] = notified
	processing_station_full.emit(individual, resource_name, destination)


# true se almeno un prodotto rimasto ha una destinazione raggiungibile: la workstation della ricetta (se la Task la
# preferisce) o un magazzino — stessa coppia di ricerche di _search_warehouse_for_resource.
func _has_butcher_product_destination(individual: HumanIndividual, task: Task, world: World, product_names: Array[String]) -> bool:
	var reachability := PathfindingService.reachability_for(individual)
	var destination := ButcherDestinationService.get_destination(task.context)
	for product_name in product_names:
		if ButcherDestinationService.find_preferred_building(
			world, individual.position, individual.home_macro_coords, product_name, destination, 1, [], reachability
		) != null:
			return true
		if WarehouseSelectionService.find_best(
			world, individual.position, individual.home_macro_coords, product_name, 1, [], reachability
		) != null:
			return true
	return false


func _log_butcher_trips_end(individual: HumanIndividual, reason: String) -> void:
	if HuntService.is_logging() or (DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS):
		print("[BUTCHER] #%d %s: macellazione conclusa, nessun altro viaggio — %s." % [individual.id, individual.name, reason])


# Serie di cacce fino a un limite di carne (2026-10-01, passo 2b): chiamata quando una Task si chiude (completata o
# chiusa in anticipo). Solo per una macellazione della serie (la caccia passa la serie alla macellazione all'uccisione:
# una caccia che finisce senza preda non ha seguito). Sotto il limite: GameScene accoda una nuova caccia nella stessa
# zona; raggiunto: la serie è conclusa. L'annullamento del giocatore (H) non passa da qui: chiude la serie.
# Serie di estrazioni in zona (2026-10-05, passo 2): chiamata quando una Task si chiude (completata o chiusa in anticipo,
# negli stessi due punti della serie di cacce). Solo per una consegna fino a mucchio vuoto che porta la serie nella sua
# zona. Si aspetta l'ultima consegna: se un'altra Task della stessa serie è ancora in corso o in coda (la ripetizione
# della consegna, accodata dal PickUp prima che questa si chiuda), niente. Mucchio ancora pieno = consegna non riuscita:
# la serie si chiude. Mucchio vuoto e serie non finita: GameScene accoda l'estrazione successiva. L'annullamento del
# giocatore (H) non passa da qui: chiude la serie.
func _continue_quarry_zone_series(individual: HumanIndividual, task: Task, game_data: GameData) -> void:
	var series := QuarryZoneService.get_delivery_series(task)
	if series.is_empty():
		return
	var series_id := String(series.get("id", ""))
	var others: Array = individual.task_queue.duplicate()
	if individual.current_task != null and individual.current_task != task and not individual.current_task.is_finished():
		others.append(individual.current_task)
	for other in others:
		if other == task:
			continue
		var other_series := QuarryZoneService.get_delivery_series(other)
		if other_series.is_empty():
			other_series = QuarryZoneService.get_series(other.context)
		if String(other_series.get("id", "")) == series_id:
			WorkFollowUpService.temp_series_log(individual, "cava: consegna chiusa, aspetto un'altra task della stessa serie ('%s')." % other.task_name)
			return
	var zone := HaulZoneService.get_zone(task.context)
	var data: GameData = game_data if game_data != null else GameSettings.active_game_data
	var pile := GroundPileService.find_at(data, HaulZoneService.get_macro_coords(zone), HaulZoneService.get_rect(zone).position) if data != null else null
	WorkFollowUpService.temp_series_log(individual, "cava: consegna '%s' chiusa (finita %s), mucchio %s, serie %s." % [task.task_name, str(task.is_finished()), "pieno" if pile != null and not pile.resources.is_empty() else "vuoto", str(series)])
	if pile != null and not pile.resources.is_empty():
		# Consegna non riuscita: la serie si chiude, col motivo scritto dalla consegna (deposito, spazio) se c'è.
		if task.context.has(CONTEXT_SERIES_STOP_REASON) and not QuarryZoneService.is_series_complete(series):
			task_message_requested.emit(individual, series_stopped_message(
				individual, QuarryZoneService.series_stopped_key(series), series, String(task.context[CONTEXT_SERIES_STOP_REASON])
			))
		return
	if QuarryZoneService.is_series_complete(series):
		return
	quarry_zone_series_continue_requested.emit(individual, series.duplicate())


# Serie di tagli in zona (2026-10-06, passo 3): copia di _continue_quarry_zone_series con i dati del taglio
# (CutZoneService), stessi due punti di chiamata. Si aspetta l'ultima consegna della serie; mucchio ancora pieno =
# consegna non riuscita: la serie si chiude, col messaggio del motivo scritto dalla consegna. Mucchio vuoto o sparito
# (anche svuotato da un altro pipottino) = consegna riuscita: GameScene accoda il taglio successivo, se la serie non è
# finita. L'annullamento del giocatore (H) non passa da qui: chiude la serie.
func _continue_cut_zone_series(individual: HumanIndividual, task: Task, game_data: GameData) -> void:
	var series := CutZoneService.get_delivery_series(task)
	if series.is_empty():
		return
	var series_id := String(series.get("id", ""))
	var others: Array = individual.task_queue.duplicate()
	if individual.current_task != null and individual.current_task != task and not individual.current_task.is_finished():
		others.append(individual.current_task)
	for other in others:
		if other == task:
			continue
		var other_series := CutZoneService.get_delivery_series(other)
		if other_series.is_empty():
			other_series = CutZoneService.get_series(other.context)
		if String(other_series.get("id", "")) == series_id:
			WorkFollowUpService.temp_series_log(individual, "taglio: consegna chiusa, aspetto un'altra task della stessa serie ('%s')." % other.task_name)
			return
	var zone := HaulZoneService.get_zone(task.context)
	var data: GameData = game_data if game_data != null else GameSettings.active_game_data
	var pile := GroundPileService.find_at(data, HaulZoneService.get_macro_coords(zone), HaulZoneService.get_rect(zone).position) if data != null else null
	WorkFollowUpService.temp_series_log(individual, "taglio: consegna '%s' chiusa (finita %s), mucchio %s, serie %s." % [task.task_name, str(task.is_finished()), "pieno" if pile != null and not pile.resources.is_empty() else "vuoto", str(series)])
	if pile != null and not pile.resources.is_empty():
		if task.context.has(CONTEXT_SERIES_STOP_REASON) and not CutZoneService.is_series_complete(series):
			task_message_requested.emit(individual, series_stopped_message(
				individual, CutZoneService.SERIES_STOPPED_KEY, series, String(task.context[CONTEXT_SERIES_STOP_REASON])
			))
		return
	if CutZoneService.is_series_complete(series):
		return
	cut_zone_series_continue_requested.emit(individual, series.duplicate())


# Giorni senza catture della caccia in zona (2026-10-10, HuntZoneService.CONTEXT_UNSIGHTED_DAYS): avanzano per ogni frame
# in cui l'uscita è la Task corrente, dall'arrivo nella zona in poi (HuntZoneService.CONTEXT_CAPTURE_CLOCK_STARTED) —
# qualunque step, dopo i controlli dei bisogni (il tempo in coda non conta) — e li
# azzera solo un'uccisione (ThrowAction). Raggiunto il limite (PatrolAreaAction.PATROL_DAYS_WITHOUT_PREY_LIMIT):
#   - in pattuglia la chiusura la fa PatrolAreaAction stessa (stesso esito di prima);
#   - durante avvicinamento o mira l'uscita si chiude qui, come per "nessuna preda" (CONTEXT_NO_PREY: cambio di zona,
#     fine del comando, ordine del cassetto come prima), senza on_complete dello step interrotto;
#   - lancio e recupero dell'arma non vengono interrotti (l'arma scagliata vive solo nello step di recupero): dopo di
#     loro si torna ad avvicinarsi o a pattugliare, e lì il limite chiude.
# true = Task chiusa, il resto del frame non la riguarda più.
func _tick_zone_hunt_without_capture(
	individual: HumanIndividual, task: Task, action: Action, delta: float, world: World, game_data: GameData
) -> bool:
	# Il tragitto verso la zona non conta: si parte all'arrivo nella zona (PatrolAreaAction) o al primo avvistamento.
	if not HuntZoneService.is_zone_hunt_task(task) or not HuntZoneService.is_capture_clock_started(task.context):
		return false
	HuntZoneService.add_days_without_capture(task.context, delta)
	if not HuntZoneService.is_no_capture_limit_reached(task.context):
		return false
	if not (action is ApproachPreyAction or action is AimAction):
		return false
	task.context[HuntZoneService.CONTEXT_NO_PREY] = true
	individual.clear_path()
	individual.target_position = individual.position
	individual.is_moving = false
	HuntZoneService.log_no_capture_end(individual, task.context, "l'avvicinamento" if action is ApproachPreyAction else "la mira")
	HuntService.log_event(individual, "caccia chiusa: nessuna cattura per %.1f giorni." % PatrolAreaAction.PATROL_DAYS_WITHOUT_PREY_LIMIT)
	_continue_hunt_zone_series(individual, task)
	_handle_task_completion_need_and_queue(individual, task, world, game_data)
	return true


func _continue_fish_zone_series(individual: HumanIndividual, task: Task) -> void:
	var series := FishZoneService.get_series(task.context)
	if not series.is_empty():
		fish_zone_series_continue_requested.emit(individual, series.duplicate())


func _continue_hunt_zone_series(individual: HumanIndividual, task: Task) -> void:
	if HuntZoneService.is_zone_hunt_task(task):
		# Uscita finita senza prede (2026-10-09): avviso a chi segue la serie.
		if bool(task.context.get(HuntZoneService.CONTEXT_NO_PREY, false)):
			var no_prey_series := HuntZoneService.get_meat_series(task.context)
			if not no_prey_series.is_empty():
				hunt_zone_series_ended.emit(individual, no_prey_series.duplicate(), HuntZoneService.SERIES_END_NO_PREY)
		return
	var series := HuntZoneService.get_meat_series(task.context)
	if series.is_empty():
		return
	if HuntZoneService.is_meat_series_complete(series):
		HuntZoneService.log_event(individual, "serie di caccia conclusa: %d/%d carne consegnata." % [
			int(series.get("delivered", 0)), int(series.get("target", 0))
		])
		hunt_zone_series_ended.emit(individual, series.duplicate(), HuntZoneService.SERIES_END_COMPLETE)
		return
	HuntZoneService.log_event(individual, "macellazione finita con %d/%d carne: si continua a cacciare." % [
		int(series.get("delivered", 0)), int(series.get("target", 0))
	])
	hunt_zone_series_continue_requested.emit(individual, series.duplicate())


# Caccia in zona (2026-10-01, passo 2a): PatrolAreaAction ha avvistato una preda (HuntZoneService.CONTEXT_PENDING_PREY,
# preda già nel context). Si inseriscono subito dopo la pattuglia gli step di caccia di sempre — ApproachPrey → Aim →
# Throw (HuntZoneService.build_chase_steps) — con il conteggio dei riavvicinamenti azzerato. Da lì in poi recupero
# dell'arma, riavvicinamenti e macellazione seguono la catena della caccia diretta.
func _handle_pending_hunt_zone_prey(individual: HumanIndividual, task: Task) -> void:
	if not task.context.has(HuntZoneService.CONTEXT_PENDING_PREY):
		return
	task.context.erase(HuntZoneService.CONTEXT_PENDING_PREY)
	task.context.erase(HuntService.CONTEXT_REAPPROACH_COUNT)
	task.insert_steps_after_current(HuntZoneService.build_chase_steps(task.context), HuntZoneService.CHASE_STEP_DESCRIPTIONS)


# Caccia in zona (2026-10-01, passo 2a): la Task stava per chiudersi (chiusura anticipata, o bersaglio non più valido
# allo step successivo) dopo uno step dell'inseguimento. Se la preda è solo persa (fuga, fuori vista, irraggiungibile,
# tetto dei riavvicinamenti), gli step da `from_index` in poi diventano una PatrolAreaAction nuova e la preda viene
# dimenticata: true, la Task prosegue. false (chiusura normale) se:
#   - non è una caccia in zona, o lo step concluso è la pattuglia stessa (giorno senza avvistamenti, zona sparita);
#   - la zona non esiste più;
#   - non resta nessuna arma da caccia (cintura o zaino) — messaggio. Un'arma rotta o persa con un'altra ancora a
#     disposizione non chiude nulla (regole delle armi, 2026-10-01): il coltello mancante conta solo per iniziare una
#     nuova caccia della serie, non per continuare quella in corso.
func _redirect_zone_hunt_to_patrol(
	individual: HumanIndividual, task: Task, completed_action: Action, from_index: int, reason: String
) -> bool:
	if not HuntZoneService.is_zone_hunt_task(task) or completed_action is PatrolAreaAction:
		return false
	var area := HuntZoneService.resolve_task_area(task)
	if area == null:
		return false
	if not HuntService.has_hunting_weapon_available(individual):
		_emit_no_weapon_message(individual)
		return false
	task.remove_steps(from_index, task.steps.size())
	HuntZoneService.clear_prey_context(task.context)
	var patrol: Array[Action] = [PatrolAreaAction.new(area.id)]
	task.append_steps(patrol)
	task.step_descriptions[task.step_descriptions.size() - 1] = "task_hunt_zone_step_patrol"
	HuntService.log_event(individual, "preda persa (%s): si torna a pattugliare %s." % [reason, area.name])
	return true


# Caccia interrotta per mancanza di armi (HuntService.CONTEXT_NO_WEAPON, scritta da continue_with_other_weapon_or_stop o
# da RecoverWeaponAction): messaggio al giocatore, true = la Task va chiusa (anche una caccia in zona).
func _report_hunt_without_weapon(individual: HumanIndividual, task: Task) -> bool:
	if not task.context.has(HuntService.CONTEXT_NO_WEAPON):
		return false
	task.context.erase(HuntService.CONTEXT_NO_WEAPON)
	_emit_no_weapon_message(individual)
	return true


func _emit_no_weapon_message(individual: HumanIndividual) -> void:
	hunt_ended_with_message.emit(individual, TranslationServer.translate("hunt_no_weapon_left").format({"name": individual.name}))


func _handle_pending_ground_pile_haul(individual: HumanIndividual, task: Task) -> void:
	if not task.context.has(CONTEXT_PENDING_GROUND_PILE_HAUL):
		return
	var pile_ref: Dictionary = task.context[CONTEXT_PENDING_GROUND_PILE_HAUL]
	task.context.erase(CONTEXT_PENDING_GROUND_PILE_HAUL)
	ground_pile_haul_requested.emit(individual, pile_ref)


# Rifornimento dopo lo zaino (2026-09-26, richiesta utente): RestockPouchAction con sorgente BACKPACK scrive
# RestockPouchAction.CONTEXT_PENDING_WAREHOUSE_RESTOCK a fine step. Se il bisogno resta, si accodano Walk +
# RestockPouch(magazzino) verso il magazzino con cibo più vicino. "Resta" dipende dalla task:
#   - emergenza (interrupt_priority == INTERRUPT_PRIORITY_EMERGENCY_RESTOCK): autonomia delle provviste ancora
#     entro la soglia di emergenza (_active_food_need_priority);
#   - rifornimento normale: provviste ancora con almeno LEISURE_RESTOCK_MIN_FREE_SPACE_RATIO di spazio libero
#     (IdleTaskAssignmentService._is_leisure_restock_eligible), la stessa soglia che lo fa partire.
# Nessun magazzino con cibo: niente viaggio, la task finisce con quanto preso dallo zaino.
func _handle_pending_warehouse_restock(individual: HumanIndividual, task: Task, world: World, game_data: GameData) -> void:
	if not task.context.has(RestockPouchAction.CONTEXT_PENDING_WAREHOUSE_RESTOCK):
		return
	task.context.erase(RestockPouchAction.CONTEXT_PENDING_WAREHOUSE_RESTOCK)
	var still_needed: bool = false
	if task.interrupt_priority == INTERRUPT_PRIORITY_EMERGENCY_RESTOCK:
		still_needed = game_data != null and _active_food_need_priority(individual, _resolve_age_band(individual, game_data)) == INTERRUPT_PRIORITY_EMERGENCY_RESTOCK
	else:
		still_needed = IdleTaskAssignmentService._is_leisure_restock_eligible(individual)
	if not still_needed:
		return
	var source := NeedTaskAssignmentService.find_restock_source(individual, world, task.interrupt_priority == INTERRUPT_PRIORITY_EMERGENCY_RESTOCK)
	if source == null:
		if DebugLogging.should_log_restock(individual.id):
			print("[RESTOCK] #%d %s: bisogno ancora attivo dopo lo zaino, ma nessun magazzino con cibo — niente viaggio." % [individual.id, individual.name])
		return
	var macro_offset: Vector2 = Vector2(Vector2i(source.macro_x, source.macro_y) - individual.home_macro_coords) * World.WIDTH
	var target_position: Vector2 = Vector2(source.micro_x, source.micro_y) + macro_offset \
		+ Vector2(randf_range(0.15, 0.85), randf_range(0.15, 0.85))
	var new_steps: Array[Action] = [WalkAction.new(target_position), RestockPouchAction.new(source)]
	var descriptions: Array[String] = ["task_leisure_restock_step_walk", "task_leisure_restock_step_restock"]
	task.insert_steps_after_current(new_steps, descriptions)
	if DebugLogging.should_log_restock(individual.id):
		print("[RESTOCK] #%d %s: bisogno ancora attivo dopo lo zaino — accodato il viaggio al magazzino %s #%d." % [
			individual.id, individual.name, source.building_type_name, source.id
		])


# Consegna di un carico ormai vuoto (2026-09-26, richiesta utente — rifornirsi dal proprio zaino): true se lo zaino
# è vuoto e alla task restano solo cammini e scarichi di risorse (Walk / Unload RESOURCE). È il caso di una task di
# trasporto sospesa il cui carico è stato mangiato nel frattempo: riprenderla farebbe camminare fino al magazzino
# per scaricare nulla, quindi alla ripresa viene scartata (resolve_idle_individual, activate_resumed_task).
static func _unequip_slot_empty(individual: HumanIndividual, unload: UnloadAction) -> bool:
	var slot := unload.unequip_slot_index
	if slot == HumanIndividual.TOWED_SLOT:
		return individual.towed_resource == ""
	if unload.unequip_apparel:
		return individual.get_equipped_apparel(slot) == ""
	return individual.get_equipped_tool(slot) == ""


static func is_empty_cargo_delivery(individual: HumanIndividual, task: Task) -> bool:
	if task == null or not individual.carried_resources.is_empty():
		return false
	var has_unload := false
	for i in range(task.current_step_index, task.steps.size()):
		var step: Action = task.steps[i]
		# Riponi attrezzo/capo (2026-11-01, bugfix: lo store_tool in coda veniva scartato a zaino vuoto): scarica dalla
		# cintura, dal vestiario o dal traino, non dallo zaino — vuoto solo se quello slot è già vuoto.
		if step is UnloadAction and (step as UnloadAction).unequip_slot_index != -1:
			return _unequip_slot_empty(individual, step as UnloadAction)
		if step is UnloadAction and ((step as UnloadAction).deposit_kind == UnloadAction.DepositKind.RESOURCE \
				or (step as UnloadAction).deposit_kind == UnloadAction.DepositKind.REPAIR):
			has_unload = true
			continue
		if step is WalkAction:
			continue
		return false
	return has_unload


func _handle_pending_walk_away(task: Task) -> void:
	if not task.context.has("pending_walk_away_position"):
		return
	var walk_away_position: Vector2 = task.context["pending_walk_away_position"]
	task.context.erase("pending_walk_away_position")
	# Marcato come "allontanati" (2026-09-27): se all'attivazione il pipottino ha un seguito noto viene saltato
	# (_skip_walk_away_with_follow_up).
	var walk_away := WalkAction.new(walk_away_position)
	walk_away.is_walk_away = true
	var new_steps: Array[Action] = [walk_away]
	task.append_steps(new_steps)
	if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
		print("[WALK AWAY] WalkAction accodato verso %s dopo un deposito riuscito." % str(walk_away_position))


# Priorità del bisogno stamina più urgente ATTIVO ORA per `individual`, o -1 se nessuno (2026-09-13,
# richiesta utente, sistema di interrupt/coda da stamina critica) — SOLO stamina in questo passo:
# un futuro bisogno fame/sete si aggiungerà con lo stesso schema (una soglia/un blocco a sé), MAI
# fuso con questo. Guardia difensiva su max_stamina <= 0 (mai un caso reale con i dati attuali, ma
# eviterebbe una divisione per zero se mai accadesse).
#
# STATIC (2026-09-13, richiesta utente — bugfix "individuo mai avviato resta fermo per sempre") —
# non tocca mai `self`, mai l'ha fatto: reso static solo perché resolve_idle_individual sotto
# (anch'essa static, per lo stesso motivo) deve poterla chiamare da un contesto SENZA istanza —
# nessun impatto sui chiamanti esistenti (_handle_stamina_interrupt/_handle_task_completion_need_
# and_queue, entrambi metodi d'istanza), che continuano a chiamarla identica.
static func _resolve_active_stamina_need_priority(individual: HumanIndividual) -> int:
	if individual.max_stamina <= 0.0:
		return -1
	var stamina_percent: float = individual.current_stamina / individual.max_stamina
	if stamina_percent < STAMINA_EMERGENCY_REST_THRESHOLD:
		return INTERRUPT_PRIORITY_EMERGENCY_REST
	if stamina_percent < STAMINA_REST_THRESHOLD:
		return INTERRUPT_PRIORITY_REST
	return -1


# Priorita' del bisogno di PROVVISTE piu' urgente ATTIVO ORA per `individual`, o -1 se nessuno
# (2026-09-19, richiesta utente) - parallela a _resolve_active_stamina_need_priority sopra, in un blocco
# a se'. Autonomia in giorni = food_calories_held / consumo calorico giornaliero
# (HumanCalculator.get_daily_calorie_consumption): fino a FOOD_AUTONOMY_EMERGENCY_DAYS (1 giorno,
# compreso) -> INTERRUPT_PRIORITY_EMERGENCY_RESTOCK; altrimenti -1 (nessun'altra priorita': il
# rifornimento normale e' una Task perditempo, non un bisogno-interrupt). Consumo 0 (INFANT) =
# autonomia infinita -> -1. Regole non risolvibili -> -1.
#
# `era_rules` (opzionale, in coda alla firma richiesta): serve al moltiplicatore dell'allattamento
# (dependent_child_calorie_multiplier) cosi' l'autonomia usa lo STESSO consumo che apply_daily_
# calorie_consumption toglie davvero; senza, il costo del figlio a carico non viene considerato.
#
# STATIC, stesso motivo di _resolve_active_stamina_need_priority. Solo lettura: chi assegna
# emergency_restock e' _handle_food_interrupt (via _active_food_need_priority) e resolve_idle_individual.
static func _resolve_active_food_need_priority(
	individual: HumanIndividual, human_rules: HumanRules, age_band: HumanTypes.AgeBand, sex: HumanTypes.Sex,
	era_rules: EraRules = null
) -> int:
	if human_rules == null:
		return -1
	var daily_consumption: float = HumanCalculator.get_daily_calorie_consumption(
		human_rules, age_band, sex, individual.dependent_child_id != -1, era_rules
	)
	if daily_consumption <= 0.0:
		return -1
	var autonomy_days: float = individual.food_calories_held / daily_consumption
	# <= (non <): l'emergenza scatta GIA' a 1 giorno di autonomia. Le calorie calano di un consumo intero
	# al giorno, quindi l'autonomia vale 5, 4, 3, 2, 1, 0: con < l'emergenza scattava solo a 0.
	if autonomy_days <= FOOD_AUTONOMY_EMERGENCY_DAYS + FOOD_AUTONOMY_EPSILON:
		return INTERRUPT_PRIORITY_EMERGENCY_RESTOCK
	return -1


# Tetto di calorie delle provviste al rifornimento (2026-10-03, richiesta utente): HumanRules.restock_autonomy_days x
# consumo giornaliero dell'individuo, calcolato come per le soglie di autonomia (_resolve_active_food_need_priority:
# moltiplicatori per età e sesso, allattamento con le regole dell'era corrente). Regole o partita non risolvibili, o
# consumo nullo -> INF (nessun tetto, solo lo spazio: il comportamento di prima).
# `autonomy_days` >= 0 sostituisce restock_autonomy_days (2026-11-03, RestockPouchAction.BACKPACK_MEAL_AUTONOMY_DAYS).
static func get_restock_pouch_calorie_cap(individual: HumanIndividual, autonomy_days: float = -1.0) -> float:
	var game_data: GameData = GameSettings.active_game_data
	if individual == null or game_data == null:
		return INF
	var human_rules: HumanRules = null
	if individual.folk_ref != null:
		human_rules = individual.folk_ref.human_rules_ref
	if human_rules == null:
		return INF
	var age_band := HumanCalculator.get_age_band(
		game_data.era_effective_age_band_durations_male, game_data.era_effective_age_band_durations_female,
		individual.sex, individual.get_age(game_data.get_absolute_day())
	)
	var era_rules := EraCalculator.get_era_rules(game_data.current_era_name)
	var daily_consumption: float = HumanCalculator.get_daily_calorie_consumption(
		human_rules, age_band, individual.sex, individual.dependent_child_id != -1, era_rules
	)
	if daily_consumption <= 0.0:
		return INF
	return (autonomy_days if autonomy_days >= 0.0 else human_rules.restock_autonomy_days) * daily_consumption


# Priorita' del bisogno di provviste per `individual` risolvendo regole ed era da soli (2026-09-19):
# HumanRules dalla catena folk_ref -> human_rules_ref, EraRules da
# GameSettings.active_game_data (resolve_idle_individual e' statica e non riceve game_data). Usa
# _resolve_active_food_need_priority (20 o -1). Regole non risolvibili -> -1.
static func _active_food_need_priority(individual: HumanIndividual, age_band: HumanTypes.AgeBand) -> int:
	var human_rules: HumanRules = null
	if individual.folk_ref != null:
		human_rules = individual.folk_ref.human_rules_ref
	var era_rules: EraRules = null
	if GameSettings.active_game_data != null:
		era_rules = EraCalculator.get_era_rules(GameSettings.active_game_data.current_era_name)
	return _resolve_active_food_need_priority(individual, human_rules, age_band, individual.sex, era_rules)


# Interrupt da bisogno di PROVVISTE (2026-09-19, richiesta utente), in un blocco a se' accanto a
# _handle_stamina_interrupt: se il bisogno e' l'emergenza (20) e la Task in corso puo' essere
# interrotta, assegna emergency_restock (che sospende la Task in corso se sospendibile, vedi
# HumanIndividual.assign_task). Nessun guard sullo spazio libero. Ritorna true SOLO se emergency_restock
# e' stata davvero assegnata (l'individuo ha cambiato Task): se nessun magazzino ha cibo la Task non
# nasce e la Task in corso prosegue indisturbata.
#
# FRENO AI TENTATIVI: valutato al massimo UNA VOLTA al giorno di gioco per individuo
# (HumanIndividual.food_need_last_check_day). Le calorie cambiano solo col consumo giornaliero, quindi
# rivalutare a ogni frame non serve; soprattutto, senza magazzino con cibo la ricerca (e il log
# [RESTOCK]) si ripeterebbe a ogni frame. Ricontrollo al giorno successivo.
#
# Uscita rapida, PRIMA di qualunque calcolo: una Task con priorita' <= 20 (Emergency Rest 10,
# Emergency Restock 20) non puo' essere interrotta da questo bisogno; Rest (30) si'.
func _handle_food_interrupt(individual: HumanIndividual, task: Task, world: World, game_data: GameData) -> bool:
	if game_data == null:
		return false
	if task.interrupt_priority != -1 and task.interrupt_priority <= INTERRUPT_PRIORITY_EMERGENCY_RESTOCK:
		return false
	var today: int = game_data.get_absolute_day()
	if individual.food_need_last_check_day == today:
		return false
	var age_band := _resolve_age_band(individual, game_data)
	var needed_priority := _active_food_need_priority(individual, age_band)
	if needed_priority == -1:
		individual.food_need_last_check_day = today
		return false
	if task.interrupt_priority != -1 and needed_priority >= task.interrupt_priority:
		return false
	individual.food_need_last_check_day = today
	if _can_eat_from_harvest(individual, task):
		if DebugLogging.should_log_restock(individual.id):
			print("[RESTOCK] #%d %s: bisogno di provviste di emergenza (calorie=%.1f, riserva=%.1f) - prosegue '%s', mangerà da ciò che raccoglie." % [
				individual.id, individual.name, individual.food_calories_held, individual.body_calories, task.task_name
			])
		return false
	if DebugLogging.should_log_restock(individual.id):
		print("[RESTOCK] #%d %s: bisogno di provviste di emergenza (calorie=%.1f) - Task '%s' in corso, provo emergency_restock." % [
			individual.id, individual.name, individual.food_calories_held, task.task_name
		])
	return NeedTaskAssignmentService.assign_emergency_restock_task(individual, world, age_band, true)


# Age band dell'individuo, risolta con le durate EFFETTIVE per l'Era corrente — STESSO principio
# già fissato ovunque nel dominio umano (es. HumanVitalsIndividualService.recalculate_vitals),
# duplicato qui (non condiviso con GameScene._resolve_age_band) perché questo service non ha
# accesso a quel Node — necessaria per individual.assign_task(task, age_band) quando questo
# service assegna da sé una Task-bisogno (2026-09-13, richiesta utente).
#
# STATIC — stesso motivo/stesso identico trattamento di _resolve_active_stamina_need_priority
# sopra: non tocca mai `self`, reso static solo perché resolve_idle_individual la chiama da un
# contesto senza istanza.
static func _resolve_age_band(individual: HumanIndividual, game_data: GameData) -> HumanTypes.AgeBand:
	var age := individual.get_age(game_data.get_absolute_day())
	return HumanCalculator.get_age_band(
		game_data.era_effective_age_band_durations_male, game_data.era_effective_age_band_durations_female,
		individual.sex, age
	)


# Risolve cosa fare per un individuo LIBERO (current_task == null, o comunque da trattare come
# tale — il chiamante garantisce questo) — UNICA fonte di verità per la sequenza "bisogno attivo?
# -> Task-bisogno automatica; altrimenti coda non vuota? -> riprendi l'ultima sospesa; altrimenti
# -> fallback perditempo; altrimenti -> resta libero" (2026-09-13, richiesta utente — bugfix: un
# individuo APPENA creato (seeding), appena nato, o ricostruito da un salvataggio con current_task
# già null non passava MAI da questa logica, restando fermo indefinitamente anche a stamina piena
# — prima viveva SOLO dentro _handle_task_completion_need_and_queue, raggiungibile solo al
# completamento naturale di una Task PREESISTENTE, mai per un individuo che una Task non l'ha mai
# avuta). Riusata da QUATTRO punti: completamento naturale di una Task (_handle_task_completion_
# need_and_queue sotto, che ora delega qui), seeding iniziale (HumanSeedingService.
# seed_player_start), nascita (HumanBirthIndividualService._create_newborn), fine caricamento
# salvataggio (GameLoadService.load_game) — vedi quei file per i rispettivi call site.
#
# STATIC (a differenza degli altri metodi di questa classe, che restano d'istanza per coerenza con
# lo stile "instanzia una volta" della classe — vedi doc di testa al file): i tre chiamanti esterni
# (HumanSeedingService/HumanBirthIndividualService/GameLoadService) non hanno né vogliono
# un'istanza di HumanIndividualActionService — questa funzione (come le due che chiama sopra) non
# tocca mai `self`/stato d'istanza, quindi renderla static non cambia nulla per i chiamanti
# esistenti (_handle_task_completion_need_and_queue, un metodo d'istanza, continua a chiamarla
# identica).
#
# Garantisce SEMPRE uno stato finale ben definito (2026-09-13) — se nessuno dei tre rami sopra si
# applica, individual.stop() esplicito (mai lasciare current_task in un limbo): per un individuo
# GIÀ a current_task null (seeding/nascita/load) questo è un no-op innocuo (TaskDebugRegistry.
# on_task_closed(null) è già un caso esplicitamente previsto — "individuo appena creato, mai
# assegnato" — vedi TaskDebugRegistry.gd; discard_carried_resource() no-op su zaino già vuoto).
static func resolve_idle_individual(individual: HumanIndividual, age_band: HumanTypes.AgeBand, world: World) -> void:
	# "Cerca lavoro" appena finita al punto di assegnazione (2026-10-09): letto e spento qui, prima di tutto.
	var arrived_at_assignment_point := individual.job_seek_arrived
	individual.job_seek_arrived = false
	# Idea nata da un evento (2026-11-14, InspirationService): letta e spenta qui, un bisogno sotto la fa perdere.
	var inspired := individual.inspired
	individual.inspired = false
	var needed_priority := _resolve_active_stamina_need_priority(individual)
	if needed_priority != -1:
		if DebugLogging.ENABLED and DebugLogging.SHOW_TASK_LIFECYCLE_LOGS:
			print("[INTERRUPT DEBUG] #%d %s: individuo libero, bisogno stamina attivo (priorità %d, stamina=%.1f/%.1f)." % [
				individual.id, individual.name, needed_priority, individual.current_stamina, individual.max_stamina
			])
		if needed_priority == INTERRUPT_PRIORITY_EMERGENCY_REST:
			NeedTaskAssignmentService.assign_emergency_rest_task(individual, age_band, true)
		else:
			NeedTaskAssignmentService.assign_rest_task(individual, world, age_band, true)
		return

	# Sete (2026-10-30, ThirstService): urgente prima del cibo; sotto la soglia del sorso si va a bere da liberi, anche da
	# malati, prima di riprendere la coda.
	if ThirstService.needs_emergency_drink(individual) and ThirstService.assign_drink_task(individual, age_band, true, true):
		return

	# Individuo libero con bisogno di provviste di emergenza (2026-09-19, richiesta utente): riceve
	# emergency_restock invece di una perditempo. Nessun guard sullo spazio libero. Se nessun magazzino
	# ha cibo la Task non nasce e si prosegue con coda/perditempo (il caso "resta ad aspettare" verra'
	# dopo). Dopo il bisogno di stamina sopra (che ha la precedenza).
	if _active_food_need_priority(individual, age_band) == INTERRUPT_PRIORITY_EMERGENCY_RESTOCK:
		if DebugLogging.should_log_restock(individual.id):
			print("[RESTOCK] #%d %s: individuo libero con bisogno di provviste di emergenza (calorie=%.1f) - provo emergency_restock." % [
				individual.id, individual.name, individual.food_calories_held
			])
		if NeedTaskAssignmentService.assign_emergency_restock_task(individual, world, age_band, true):
			return

	if ThirstService.needs_drink(individual) and ThirstService.assign_drink_task(individual, age_band, false, false):
		return

	# Malato (2026-10-24, richiesta utente — HumanIndividual.is_sick): dopo i bisogni sopra riporta il carico rimasto
	# senza proprietario, poi solo provviste (stessa regola dello svago: sacca non quasi piena) o riposo, un giorno alla
	# volta. Niente coda (liberata da SicknessService), attrezzi, lista dei lavori né svago.
	if individual.is_sick():
		if CargoReturnService.release_orphan_cargo(individual, world):
			return
		if IdleTaskAssignmentService._is_leisure_restock_eligible(individual) \
				and NeedTaskAssignmentService.assign_leisure_restock_task(individual, world, age_band):
			return
		# Riparo per sé (2026-10-31, richiesta utente — HumanIndividual.may_build_own_shelter): senza casa e malato solo per
		# salute bassa, va alla lista se c'è un cantiere residenziale aperto; lì può prendere solo quello
		# (get_assign_rejection_reason).
		if individual.may_build_own_shelter():
			if arrived_at_assignment_point:
				if JobBoardService.try_take_job(individual):
					var received: Task = individual.current_task if individual.current_task != null else (individual.task_queue.back() if not individual.task_queue.is_empty() else null)
					CoordinatorService.report_departure(individual, received.get_activity_description() if received != null else "?")
					return
				CoordinatorService.report_departure(individual, "")
				JobBoardService.note_empty_trip(GameSettings.active_game_data, individual)
			elif SicknessService.has_open_shelter_job(GameSettings.active_game_data, world) \
					and JobBoardService.try_seek_job(individual, age_band, world) == JobBoardService.SeekOutcome.STARTED:
				return
		NeedTaskAssignmentService.assign_sick_rest_task(individual, world, age_band)
		return

	# Autocura (2026-10-25, richiesta utente — SelfRemedyService): malato o convalescente in piedi con un rimedio
	# disponibile, prima di riprendere la coda (con la coda sempre piena non ci arriverebbe mai).
	if SelfRemedyService.try_take_remedy(individual, age_band, world):
		return

	# Idea nata da un evento (2026-11-14, InspirationService): dopo i bisogni, prima di coda, attrezzi, lavori e svago.
	if inspired and InspirationService.start_daydream(individual, age_band, world):
		return
	# Pensiero pronto (2026-12-13): depositato alla prima occasione libera, non più al prossimo sorteggio dello svago.
	if InspirationService.try_deposit_pending_thought(individual, age_band, world):
		return

	# Attrezzi in prestito con la coda piena (2026-11-01, richiesta utente): prima di riprendere la coda ripone quelli che
	# le task in coda non usano — altrimenti, con sempre qualcosa in coda, non tornerebbero mai al deposito.
	if not individual.task_queue.is_empty() and not individual.skip_job_board_once \
			and ToolFetchService.try_return_borrowed_tools(individual, age_band, world, true):
		return

	var resumed_task := TaskQueueService.pop_suspended_task(individual)
	# Cantieri rimandati per materiale (2026-10-16): restano in coda finché il materiale non c'è, si passa alla successiva.
	var held_for_material: Array[Task] = []
	# ZOMBIE GUARD (2026-09-16, richiesta utente, fix "task zombie") — scarta ogni task già
	# conclusa estratta dalla coda (residuo possibile da un salvataggio precedente a questo fix, o
	# difesa in profondità rispetto alla guardia in HumanIndividual.assign_task che oggi impedisce
	# di accodarne di nuove) e passa alla successiva, finché non se ne trova una valida o la coda si
	# svuota — MAI impostare current_task su una task già finita: activate_resumed_task la
	# troverebbe già conclusa e non farebbe nulla, lasciando l'individuo bloccato per sempre.
	while resumed_task != null and (resumed_task.is_finished() or not is_task_valid(resumed_task) or is_empty_cargo_delivery(individual, resumed_task) \
			or _is_waiting_for_material(resumed_task, world) or _hold_resume_without_material(individual, resumed_task, world)):
		if not resumed_task.is_finished() and is_task_valid(resumed_task) and _is_waiting_for_material(resumed_task, world):
			held_for_material.append(resumed_task)
			resumed_task = TaskQueueService.pop_suspended_task(individual)
			continue
		if is_empty_cargo_delivery(individual, resumed_task) and DebugLogging.ENABLED and DebugLogging.SHOW_TASK_LIFECYCLE_LOGS:
			print("[EMPTY CARGO] Individuo #%d %s: task '%s' scartata dalla coda — restava solo da consegnare un carico che non c'è più." % [
				individual.id, individual.name, resumed_task.task_name
			])
		if DebugLogging.ENABLED and DebugLogging.SHOW_SAFETY_LOGS:
			if resumed_task.is_finished():
				print("[ZOMBIE GUARD] Individuo #%d %s: task '%s' (step %d/%d) scartata dalla coda perché già conclusa — resolve_idle_individual, ripresa da coda." % [
					individual.id, individual.name, resumed_task.task_name, resumed_task.current_step_index, resumed_task.steps.size()
				])
			else:
				# Validità del bersaglio (2026-09-21, richiesta utente): uno step (dal corrente in poi) punta
				# a un edificio demolito/già completo — scartata pulita, mai riattivata (né zombie).
				print("[INVALID TARGET] Individuo #%d %s: task '%s' (step %d/%d) scartata dalla coda — bersaglio non più valido (edificio demolito o già completo)." % [
					individual.id, individual.name, resumed_task.task_name, resumed_task.current_step_index + 1, resumed_task.steps.size()
				])
		if HuntService.is_hunt_task(resumed_task):
			HuntService.log_event(individual, "caccia scartata dalla coda alla ripresa: %s." % [
				"già conclusa" if resumed_task.is_finished() else HuntService.describe_task_prey_loss(resumed_task)
			])
		resumed_task = TaskQueueService.pop_suspended_task(individual)
	# Rimessi in coda nello stesso ordine; quello che riparte non è più "rimandato".
	for i in range(held_for_material.size() - 1, -1, -1):
		individual.task_queue.append(held_for_material[i])
	if resumed_task != null:
		resumed_task.context.erase(CONTEXT_MATERIAL_POSTPONED)
		resumed_task.context.erase(CONTEXT_MATERIAL_POSTPONED_KIND)
	if resumed_task != null:
		individual.skip_job_board_once = false
		if DebugLogging.ENABLED and DebugLogging.SHOW_TASK_LIFECYCLE_LOGS:
			print("[INTERRUPT DEBUG] #%d %s: individuo libero, nessun bisogno attivo — riprende '%s' dalla coda." % [
				individual.id, individual.name, resumed_task.task_name
			])
		TaskDebugRegistry.on_task_closed(individual.current_task)
		individual.current_task = resumed_task
		TaskDebugRegistry.on_task_assigned(individual, resumed_task)
		activate_resumed_task(individual, resumed_task, world)
		return

	# Carico senza proprietario (2026-09-29, regola unica — CargoReturnService): nessuna Task in coda lo reclama, quindi
	# torna al magazzino invece di cadere a terra (prima lo scartava il fallback perditempo, assegnato con assign_task,
	# o lo stop() finale). A terra solo se nessun magazzino lo accetta.
	if CargoReturnService.release_orphan_cargo(individual, world):
		return

	# Lista dei lavori (2026-10-07, assegnazione compiti passo B — JobBoardService): con l'idea dell'assegnazione
	# completata, il lavoro attivo più adatto della lista; solo qui, tra una task e l'altra, mai sopra una task o
	# un'attività di ripiego in corso. Nessun lavoro preso: attività di ripiego come sempre.
	# Dopo un annullo con H del giocatore (skip_job_board_once) la lista si salta una volta: dritto al ripiego.
	# Punto di assegnazione (2026-10-09, coordinatore passo 1): con un punto raggiungibile e un lavoro della lista che può
	# prendere, l'individuo va prima al punto ("Cerca lavoro") e lì lo prende, come oggi; arrivato senza più niente per
	# lui, va allo svago (niente seconda "Cerca lavoro"). Senza punto di assegnazione, presa diretta come prima.
	# Regole "Indossa i capi disponibili" e "Prendi la sacca se disponibile" (2026-10-19, richiesta utente): appena libero,
	# PRIMA della lista dei lavori (con la coda sempre piena non ci si arrivava mai). Solo una verifica: partono solo con
	# uno slot vuoto e un capo/sacca libero in deposito, altrimenti si prosegue con la lista. Non all'arrivo al punto di
	# assegnazione (già verificato alla partenza) né dopo un annullo con H del giocatore.
	# Stesso lavoro di fila (2026-11-30, richiesta utente — JobBoardService.SAME_KIND_CHAIN_ENABLED): dopo bisogni, coda e
	# carico, PRIMA di riporre travois e attrezzi, un altro lavoro della lista dello stesso tipo, preso da dove si trova.
	if not individual.skip_job_board_once and not arrived_at_assignment_point \
			and JobBoardService.try_chain_same_kind(individual):
		return
	if not individual.skip_job_board_once and not arrived_at_assignment_point:
		# Travois (2026-10-24): riportato appena libero, prima di cercare altro.
		if ToolFetchService.try_return_towed(individual, age_band, world):
			return
		# Attrezzi in prestito (2026-10-24): riposti appena libero, stesso motivo del travois.
		if ToolFetchService.try_return_borrowed_tools(individual, age_band, world):
			return
		# Munizioni senza arma (2026-10-25): frecce sue rimaste in cintura senza arco, riposte nel deposito migliore.
		if ToolFetchService.try_store_orphan_ammo(individual, age_band, world):
			return
		if ToolFetchService.try_wear_apparel(individual, age_band, world):
			return
		# Guardaroba della Hut (2026-10-22): cambio stagionale di un capo indossato.
		if ToolFetchService.try_swap_seasonal_apparel(individual, age_band, world):
			return
		if ToolFetchService.try_take_bag(individual, age_band, world):
			return
		if ToolFetchService.try_take_waterskin(individual, age_band, world):
			return
	if individual.skip_job_board_once:
		individual.skip_job_board_once = false
		if DebugLogging.ENABLED and DebugLogging.SHOW_JOB_BOARD_LOGS:
			print("[JOB BOARD] #%d %s: lista saltata una volta (annullo del giocatore)." % [individual.id, individual.name])
	elif arrived_at_assignment_point:
		var job_taken := JobBoardService.try_take_job(individual)
		if job_taken:
			var received: Task = individual.current_task if individual.current_task != null else (individual.task_queue.back() if not individual.task_queue.is_empty() else null)
			CoordinatorService.report_departure(individual, received.get_activity_description() if received != null else "?")
			return
		CoordinatorService.report_departure(individual, "")
		# Viaggio a vuoto (2026-10-24, richiesta utente): non riparte finché i lavori aperti non cambiano.
		JobBoardService.note_empty_trip(GameSettings.active_game_data, individual)
	else:
		var seek_outcome := JobBoardService.try_seek_job(individual, age_band, world)
		if seek_outcome == JobBoardService.SeekOutcome.STARTED:
			return
		# Senza punto di assegnazione nessuno prende lavori dalla coda (2026-10-10, richiesta utente — tolto il ripiego della
		# presa diretta): la coda non è attiva (JobBoardService.is_enabled).

	# Tempi (2026-10-24, fase 0 dell'assegnatore): lo svago si somma alla lista a fine rito.
	var fallback_started := JobBoardTimingService.now() if JobBoardTimingService.is_enabled() else 0
	var fallback_assigned := IdleTaskAssignmentService.assign_idle_fallback(individual, age_band, world)
	if JobBoardTimingService.is_enabled():
		JobBoardTimingService.add("svago (assign_idle_fallback)", fallback_started)
	if fallback_assigned:
		return
	individual.stop()


# Attiva l'azione corrente di una Task appena RIPRESA dalla coda — ESTRATTO da resolve_idle_
# individual sopra (2026-09-15, richiesta utente, "click ripetuto"... no, questo è il giro
# successivo: "se sto facendo C non persistente con A in coda a zaino pieno, riprendo subito A") —
# ORA un SECONDO chiamante, HumanIndividual.assign_task: quando un nuovo comando manuale sostituisce
# una Task in corso NON persistente (Rest/Emergency Rest/Daydream/Wander/Play) mentre lo zaino ha
# ancora il carico di una Task persistente sospesa in coda, quella Task va ripresa SUBITO al posto
# del nuovo comando (che va lui in coda) — STESSA identica logica "Walk di ritorno alla ripresa" di
# sempre, nessun motivo di duplicarla per il nuovo chiamante invece di riusarla.
#
# STATIC — non tocca mai `self`, stesso motivo/stesso trattamento di _resolve_active_stamina_need_
# priority sopra: nessun impatto sul chiamante esistente (resolve_idle_individual, che continua a
# chiamarla identica), HumanIndividual.gd la richiama da un contesto senza istanza di questa classe.
#
# No-op se resumed_task è già conclusa — stesso guard già presente prima di questa estrazione.
#
# Validità (2026-09-21, richiesta utente): ritorna false se la Task non viene attivata — già conclusa, o
# con uno step dal corrente in poi il cui bersaglio non è più valido (vedi is_task_valid); in
# quest'ultimo caso la Task viene CHIUSA qui (registro debug + individual.current_task azzerato se era
# proprio lei). I due chiamanti filtrano già a monte (resolve_idle_individual, HumanIndividual.
# assign_task): questo controllo è la difesa in profondità.
# `world` (2026-09-29, rifornimento automatico): opzionale — se presente, un giro di rifornimento non ancora caricato
# viene ripianificato subito dalla posizione attuale; senza (HumanIndividual.assign_task) si ripianifica al cantiere.
static func activate_resumed_task(individual: HumanIndividual, resumed_task: Task, world: World = null) -> bool:
	if resumed_task.is_finished():
		return false
	# Carico da consegnare ormai vuoto (2026-09-26): vedi is_empty_cargo_delivery.
	if is_empty_cargo_delivery(individual, resumed_task):
		TaskDebugRegistry.on_task_closed(resumed_task)
		if individual.current_task == resumed_task:
			individual.current_task = null
		return false
	# Scarichi programmati rimasti senza carico (2026-09-27): saltati anche alla ripresa, prima del Walk di ritorno. Se
	# restavano solo quelli la Task è finita: chiusa come la consegna a vuoto qui sopra.
	_skip_unloads_without_cargo(individual, resumed_task)
	if resumed_task.is_finished():
		TaskDebugRegistry.on_task_closed(resumed_task)
		if individual.current_task == resumed_task:
			individual.current_task = null
		return false
	if not is_task_valid(resumed_task):
		if DebugLogging.ENABLED and DebugLogging.SHOW_SAFETY_LOGS:
			print("[INVALID TARGET] Individuo #%d %s: task '%s' chiusa alla ripresa — bersaglio non più valido." % [
				individual.id, individual.name, resumed_task.task_name
			])
		if HuntService.is_hunt_task(resumed_task):
			HuntService.log_event(individual, "caccia chiusa alla ripresa: %s." % HuntService.describe_task_prey_loss(resumed_task))
		TaskDebugRegistry.on_task_closed(resumed_task)
		if individual.current_task == resumed_task:
			individual.current_task = null
		return false
	# Giro di rifornimento non ancora caricato (2026-09-29, MaterialSupplyService.drop_pending_supply_round): scartato
	# e ripianificato — durante la sospensione la sorgente può essersi svuotata o il cantiere essere stato rifornito.
	if MaterialSupplyService.drop_pending_supply_round(resumed_task):
		if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
			print("[MATERIAL SUPPLY] #%d %s: '%s' ripresa a metà di un giro non ancora caricato — giro scartato, si ripianifica." % [
				individual.id, individual.name, resumed_task.task_name
			])
		var blocked_action := resumed_task.get_current_action()
		if world != null and MaterialSupplyService.is_supplied_step(blocked_action) \
				and MaterialSupplyService.try_supply_at_level_zero(individual, resumed_task, world, blocked_action.get("target_building")):
			return true
	# Cantiere ripreso con materiale mancante che un magazzino ha (2026-11-07, richiesta utente — Thal tornava al cantiere
	# lontano #69 e solo lì ripartiva per il magazzino): il giro di rifornimento parte da dove si trova, così arriva al
	# cantiere già carico. Solo costruzione e allestimento: la produzione può lavorare un ciclo anche con l'ordine incompleto.
	var site_step := resumed_task.get_current_action()
	if world != null and (site_step is BuildAction or site_step is SetupSiteAction):
		var site: Building = site_step.get("target_building")
		if site != null and not MaterialSupplyService.get_missing_materials(site).is_empty() \
				and MaterialSupplyService.try_supply_at_level_zero(individual, resumed_task, world, site):
			if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
				print("[MATERIAL SUPPLY] #%d %s: '%s' ripresa con materiale mancante — prima al magazzino, non al cantiere #%d." % [
					individual.id, individual.name, resumed_task.task_name, site.id
				])
			return true
	# "Walk di ritorno alla ripresa" (2026-09-13, richiesta utente, in preparazione al fix generico
	# per QUALUNQUE Task sospesa il cui step corrente è un'Action stazionaria con una posizione
	# fisica precisa — PickUp/Unload(RESOURCE)/Retrieve/SetupSite/Clear/Build, vedi Action.
	# get_required_position) — QUI, non dentro TaskQueueService.pop_suspended_task: quel service si
	# dichiara esplicitamente "il meccanismo, non la policy" (vedi il suo commento di testata),
	# mentre questa funzione è il punto che decide cosa fare al momento della ripresa. MAI per un
	# WalkAction (skip esplicito, richiesta utente — riprenderebbe comunque da solo ricalcolando la
	# distanza residua al proprio activate(), nessun secondo Walk sopra un Walk): tecnicamente
	# ridondante con la classe base di get_required_position (WalkAction non la sovrascrive,
	# tornerebbe comunque null), ma reso esplicito per chiarezza e per non dipendere in futuro da
	# quell'omissione se mai qualcuno la aggiungesse per errore.
	# Seppellisci (2026-10-04, funerale): corpo già sulla lastra -> si salta il trasporto e si rifà il rito.
	BodyBurialService.skip_transport_if_on_slab(resumed_task)
	var resumed_action := resumed_task.get_current_action()
	if not (resumed_action is WalkAction):
		var required_position: Variant = resumed_action.get_required_position(individual, resumed_task.context)
		# Solo se l'individuo non è già nella microcella richiesta (2026-09-27): prima era un confronto esatto tra
		# posizioni, vero quasi sempre (l'arrivo normale ha uno scostamento casuale dentro la cella) — un ritorno inutile
		# a ogni ripresa.
		if required_position != null and Vector2i(individual.position.floor()) != Vector2i((required_position as Vector2).floor()):
			if DebugLogging.ENABLED and DebugLogging.SHOW_TASK_LIFECYCLE_LOGS:
				print("[RESUME WALKBACK] #%d %s: '%s' riprende su %s, ma l'individuo è a %s invece di %s — inserito Walk di ritorno." % [
					individual.id, individual.name, resumed_task.task_name,
					resumed_action.get_script().get_global_name(),
					str(individual.position), str(required_position)
				])
			resumed_task.insert_step_before_current(WalkAction.new(required_position))
			resumed_action = resumed_task.get_current_action()
	resumed_action.activate(individual, resumed_task.context)
	return true


# true se OGNI step dal corrente in poi ha ancora un bersaglio valido (Action.is_target_valid) — una
# Task con anche un solo step futuro non valido (es. Build su un edificio nel frattempo demolito o
# completato) va scartata, non ripresa. Static: usata anche da HumanIndividual.assign_task.
static func is_task_valid(task: Task) -> bool:
	for i in range(task.current_step_index, task.steps.size()):
		if not task.steps[i].is_target_valid():
			return false
	return true


# Interrupt/coda da bisogno stamina (2026-09-13, richiesta utente) — chiamata da apply_action
# SUBITO DOPO l'applicazione dei delta stamina/happiness di questo frame, PRIMA di
# record_step_cost/is_complete: valuta se `task` (la Task ATTUALMENTE attiva) va interrotta a
# favore di una Task-bisogno più urgente. Ritorna true se ha sostituito individual.current_task
# (il chiamante deve fermarsi per questo frame — `task`/`action` locali non sono più validi).
#
# no-op (ritorna false) se game_data è null: senza game_data non è risolvibile un age_band per
# individual.assign_task(), quindi l'intero sistema resta disattivato per questa chiamata — stesso
# principio difensivo già riservato a world null altrove in questo file.
#
# Regola di NON-downgrade (richiesta esplicita, Punto 3): se l'individuo sta GIÀ eseguendo una
# Task-bisogno (task.interrupt_priority != -1), interrompe SOLO per una priorità di urgenza
# MAGGIORE (numero più basso); a parità o priorità inferiore, lascia proseguire `task` fino al suo
# naturale is_complete() — mai downgradare una Task-bisogno già in corso solo perché la soglia che
# l'ha attivata non è più superata. Se invece task.interrupt_priority == -1 (lavoro/Task non-
# bisogno), un bisogno attivo interrompe SEMPRE.
func _handle_stamina_interrupt(individual: HumanIndividual, task: Task, world: World, game_data: GameData) -> bool:
	if game_data == null:
		return false
	var needed_priority := _resolve_active_stamina_need_priority(individual)
	if needed_priority == -1:
		return false
	if task.interrupt_priority != -1 and needed_priority >= task.interrupt_priority:
		return false

	if DebugLogging.ENABLED and DebugLogging.SHOW_TASK_LIFECYCLE_LOGS:
		print("[INTERRUPT DEBUG] #%d %s: bisogno stamina attivo (priorità %d, stamina=%.1f/%.1f) — Task '%s' in corso sostituita." % [
			individual.id, individual.name, needed_priority, individual.current_stamina, individual.max_stamina, task.task_name
		])

	# Disposizione della Task sostituita (sospesa in coda se is_suspendable, altrimenti scartata se
	# applicabile) — RIMOSSA da qui (2026-09-13, richiesta utente, CAMBIO COMPORTAMENTO: la
	# sospendibilità conta SEMPRE, indipendentemente da chi causa la sostituzione): ORA interamente
	# gestita da HumanIndividual.assign_task() sotto (chiamata da NeedTaskAssignmentService), un
	# solo punto invece di due copie della stessa logica — vedi quel file per il dettaglio dei due
	# rami (sospendibile -> TaskQueueService.push_suspended_task; non sospendibile -> discard se
	# is_interrupt_transition è false, mai qui che è sempre true).
	var age_band := _resolve_age_band(individual, game_data)
	if needed_priority == INTERRUPT_PRIORITY_EMERGENCY_REST:
		NeedTaskAssignmentService.assign_emergency_rest_task(individual, age_band, true)
	else:
		NeedTaskAssignmentService.assign_rest_task(individual, world, age_band, true)
	return true


# Cosa succede quando una Task termina NATURALMENTE (is_finished() diventa vero) — chiamata da
# apply_action SOLO in quel punto, DOPO la skill growth (2026-09-13, richiesta utente, sistema di
# interrupt/coda da stamina critica, Punto 5). Thin wrapper (2026-09-13, richiesta utente, bugfix
# "individuo mai avviato resta fermo per sempre") — la sequenza bisogno/coda/fallback perditempo
# ORA vive SOLO in resolve_idle_individual sopra (riusata da altri 3 punti fuori da questo file,
# vedi quel commento): qui resta solo il log SPECIFICO di questa transizione ("Task X conclusa"),
# che resolve_idle_individual non potrebbe scrivere da sé (non riceve/non deve ricevere `task`, i
# suoi tre chiamanti esterni non hanno mai una "Task appena conclusa" a cui riferirsi). game_data
# null (mai un caso reale, difensivo) salta direttamente a individual.stop().
func _handle_task_completion_need_and_queue(individual: HumanIndividual, task: Task, world: World, game_data: GameData) -> void:
	if game_data == null:
		individual.stop()
		return
	if DebugLogging.ENABLED and DebugLogging.SHOW_TASK_LIFECYCLE_LOGS:
		print("[INTERRUPT DEBUG] #%d %s: Task '%s' conclusa — valuto bisogno/coda/fallback perditempo." % [
			individual.id, individual.name, task.task_name
		])
	# ZOMBIE GUARD — causa alla radice (2026-09-16, richiesta utente, fix "task zombie") — rilascia
	# QUI la task appena conclusa, PRIMA di chiamare resolve_idle_individual sotto: senza questo,
	# individual.current_task restava puntato alla task già finita (current_step_index ==
	# steps.size()) per tutta la durata di resolve_idle_individual/assign_idle_fallback/assign_task,
	# che la trovava ancora "in corso" e — se is_suspendable (vero per transport/build/
	# haul_resource) — la sospendeva in coda COSÌ COM'È non appena una Task-bisogno o un idle-
	# fallback veniva assegnato a seguire. Alla ripresa, activate_resumed_task la trovava già
	# conclusa e non faceva nulla: individuo bloccato per sempre (vedi ricognizione). Nessun altro
	# punto di questa funzione/di resolve_idle_individual legge ancora `task` dopo questo azzeramento
	# (usano solo `individual`/`age_band`/`world`) — TaskDebugRegistry.on_task_closed PRIMA
	# dell'azzeramento, stesso ordine già in uso da HumanIndividual.stop()/assign_task per lo stesso
	# scopo (mai una entry del pannello 🐞 lasciata "in corso" per una task in realtà già conclusa).
	TaskDebugRegistry.on_task_closed(task)
	individual.current_task = null
	var age_band := _resolve_age_band(individual, game_data)
	resolve_idle_individual(individual, age_band, world)


# ZOMBIE GUARD — recupero da salvataggio (2026-09-16, richiesta utente, fix "task zombie") —
# chiamata da GameScene._ready() PRIMA di valutare se un individuo caricato è libero: un
# salvataggio fatto PRIMA di questo fix può ancora contenere una current_task già conclusa
# (current_step_index >= steps.size()), prodotta dal bug ora corretto alla radice sopra. No-op
# (ritorna false) se current_task è null o non ancora conclusa — il caso comune, nessun log per
# quello. Log gated dalla categoria SAFETY (2026-09-16, richiesta utente — riordino log di debug:
# prima stampava sempre, indipendentemente da DebugLogging.ENABLED; SHOW_SAFETY_LOGS default true
# mantiene la stessa visibilità di prima a impostazioni invariate, ma ora rispetta anche il master
# switch ENABLED come ogni altro log del progetto).
static func recover_zombie_current_task(individual: HumanIndividual) -> bool:
	if individual.current_task == null or not individual.current_task.is_finished():
		return false
	var zombie_task := individual.current_task
	if DebugLogging.ENABLED and DebugLogging.SHOW_SAFETY_LOGS:
		print("[ZOMBIE GUARD] Individuo #%d %s: current_task '%s' (step %d/%d) già conclusa ma mai rilasciata — rilasciata ora, HumanIndividualActionService.recover_zombie_current_task." % [
			individual.id, individual.name, zombie_task.task_name, zombie_task.current_step_index, zombie_task.steps.size()
		])
	TaskDebugRegistry.on_task_closed(zombie_task)
	individual.current_task = null
	return true
