class_name DebugLogging

# Interruttore unico per tutti i print di debug temporanei aggiunti per validare growth/
# surplus/migration/mortality (terra e FISH). Metti a true per riattivarli tutti insieme
# senza scommentare riga per riga nei singoli servizi.
const ENABLED := true

# Filtro dedicato per i log diagnostici di seeding/crescita/migrazione di FISH
# (ParametricResourceSetupService.populate_fish, FaunaGrowthService,
# FaunaMigrationService) — mostra il calcolo (capacità, presence_chance, densità, spazio/
# quantità risultante) per ogni cella dove la risorsa viene effettivamente seminata/cresce/
# migra, non per ogni cella esaminata (altrimenti 10000 righe anche quando la risorsa è assente).
# A false: nessun comportamento di simulazione cambia, solo il print viene soppresso.
const SHOW_FAUNA_DIAGNOSTICS_LOGS := false

# Filtro dedicato per [DAY TIMING] (WorldTimeService.advance_day) — tempo dei 4 passi che girano
# OGNI giorno indipendentemente dai checkpoint stagionali (consumo/predazione/stagger territorio/
# fame). Esteso (richiesta utente, 2026-09-05 — "nascondi i log timing, rendono illeggibile
# l'evento mortality") a coprire anche [LOD TIMING]/[GAMESCENE DAY]/[DAY TOTAL]/[SECONDARY STOCK
# SKIP], prima sparsi tra questo flag e DebugLogging.ENABLED — tutti diagnostici di
# performance/timing, stesso interruttore unico. A false: nessun comportamento di simulazione
# cambia, solo il print viene soppresso — rimetti a true per riavere tutto il gruppo com'era
# (utile quando si torna a misurare i checkpoint stagionali).
const SHOW_DAILY_TIMING_LOGS := false

# Righe [WILD ANIMAL VISITS]/[WILD ANIMAL GROUPS] (visite e gruppi degli animali selvatici): passano da log_wild_animal.
const SHOW_WILD_ANIMAL_LOGS := false

# Righe [WILD FAUNA] (riquadri, spostamenti e nascite della fauna selvatica). Solo log.
const SHOW_WILD_FAUNA_LOGS := false

# Righe [WASTE] (rifiuti del villaggio). Solo log.
const SHOW_WASTE_LOGS := false

static func log_wild_animal(text: String) -> void:
	if SHOW_WILD_ANIMAL_LOGS:
		print(text)

# Righe di eventi di gioco che prima uscivano sempre (fughe, mangiatoie, addomesticazione, semina, case, edifici, pulizia
# dei cantieri, produzione, magazzino, nascite e concepimenti, infezioni, influenza, celle scoperte, misure del
# salvataggio): spente il 2026-11-14, richiesta utente. Passano tutte da print_event.
const SHOW_GAME_EVENT_LOGS := false

static func print_event(text: String) -> void:
	if SHOW_GAME_EVENT_LOGS:
		print(text)

# Righe [FIRE] dell'incendio negli edifici (2026-11-28, richiesta utente): accensione, fasi, allarme, crollo.
const SHOW_FIRE_LOGS := false

static func print_fire(text: String) -> void:
	if SHOW_FIRE_LOGS:
		print(text)

# Righe [CATENA] dello stesso lavoro di fila (2026-11-30, richiesta utente — JobBoardService.try_chain_same_kind): catena
# riuscita (con travois e attrezzi tenuti) o a vuoto.
const SHOW_JOB_CHAIN_LOGS := false

static func print_chain(text: String) -> void:
	if SHOW_JOB_CHAIN_LOGS:
		print(text)

# Righe [INGREDIENTI] della regola "niente posto senza ingredienti per un ciclo" (2026-12-05, richiesta utente —
# ProductionEvictionService.update_input_gate): un ordine "Produci" trattenuto in coda perché mancano gli ingredienti, e
# quando li ha e può prendere il posto. Solo ai cambi di stato. Accese per la prova; da spegnere a prova finita.
const SHOW_INPUT_GATE_LOGS := false

static func print_input_gate(text: String) -> void:
	if SHOW_INPUT_GATE_LOGS:
		print(text)

# Righe [RIPONI] degli attrezzi in prestito riposti (2026-12-05, richiesta utente — ToolFetchService.
# try_return_borrowed_tools): chi, cosa, dove e da dove parte (alla presa di un lavoro dalla lista o appena libero). Accese
# per la prova del riponi alla presa; da spegnere a prova finita.
const SHOW_BORROWED_TOOLS_LOGS := false

static func print_borrowed_tools(text: String) -> void:
	if SHOW_BORROWED_TOOLS_LOGS:
		print(text)

# Righe [WM CIBO] dei giorni di cibo del magazzino (2026-11-30, richiesta utente — FoodDaysAuditService): conti del WM
# all'inventario e calorie entrate/uscite dall'inventario precedente.
const SHOW_WM_FOOD_LOGS := false

static func print_wm_food(text: String) -> void:
	if SHOW_WM_FOOD_LOGS:
		print(text)

# Righe [TERRITORIO] del territorio dei villaggi (2026-12-12, richiesta utente — VillageTerritoryService): edifici e
# strisce di sentiero contati per villaggio e tipo, a ogni ricalcolo. Accese per la prova del passo 1; da spegnere dopo.
const SHOW_TERRITORY_LOGS := true

static func print_territory(text: String) -> void:
	if SHOW_TERRITORY_LOGS:
		print(text)

# Righe [TRIBUTO] della consegna a banda e mercanti (2026-12-12, richiesta utente: i "Porta alla banda" restavano in
# coda): stato periodico (cosa manca, quanto c'è nei magazzini, chi porta) e motivi di rifiuto per persona
# (MerchantTradeJobProvider), casse [CASSA] (ShippingCrateService). Spente il 2026-12-13 dopo le prove.
const SHOW_TRIBUTE_LOGS := false

static func print_tribute(text: String) -> void:
	if SHOW_TRIBUTE_LOGS:
		print(text)

# Righe [MERCHANT] della visita del mercante (2026-11-29, richiesta utente): arrivo, permanenza, partenza.
const SHOW_MERCHANT_LOGS := false

static func print_merchant(text: String) -> void:
	if SHOW_MERCHANT_LOGS:
		print(text)

# Righe [NASCITE] delle cucciolate in cattività (2026-12-10, richiesta utente): chi partorisce e chi no (e perché), quanti
# piccoli, morti per la lettiera, scappati, e che fine fanno i domestici (trasporto o macellati senza posto).
const SHOW_BIRTH_LOGS := false

static func print_birth(text: String) -> void:
	if SHOW_BIRTH_LOGS:
		print(text)

# Filtro dedicato per [VEG REFRESH TIMING]/[VEG REFRESH TRIGGER]/[DEBUG INDIVIDUI]/[DEBUG SPAZIO]/
# [DEBUG CELLE VIVE] (GameScene._refresh_resource_visuals e affini) — diagnostica per la Proposta 2
# (evitare di costruire MultiMesh per individui coperti da FoW pieno): serve a capire se il costo
# dell'8.9s osservato al checkpoint stagionale (8 celle vive) è nella generazione posizioni
# (VegetationPositionService, indipendente dal FoW) o nel rebuild MultiMesh (MicroCellRenderer.
# set_vegetation_positions e affini) — solo il secondo beneficerebbe di un filtro per visibilità.
# A false (richiesta utente, 2026-09-02 — troppo rumoroso durante l'esplorazione normale, un
# blocco intero ad ogni ~3 microcelle di movimento): nessun comportamento di simulazione cambia,
# solo il print viene soppresso. Rimetti a true per riavere tutto il gruppo come prima.
# Riacceso il 2026-10-03 (richiesta utente — diagnostica del rallentamento sulla raccolta): la riga [VEG REFRESH
# TIMING] ora dice anche chi ha chiesto il ridisegno (motivo=...). Rispento il 2026-10-04 (richiesta utente): il codice
# delle misure resta, basta rimettere true.
# Riacceso il 2026-12-05 (richiesta utente — picchi del ridisegno completo della vegetazione, ~380 ms con il 3D: serve il
# motivo: movimento/nebbia ogni ~3 microcelle). Rispento lo stesso giorno: basta rimettere true.
const SHOW_VEGETATION_REFRESH_TIMING_LOGS := false

# Progetto B fase 2a (2026-10-24, richiesta utente: spento di default): a ogni taglio aggiornato per lotto rifà anche la
# lettura completa della vegetazione e i pesi dei frutti, e avvisa ([CUT PATCH]) se differiscono. Costa quanto prima.
const CHECK_VEGETATION_CUT_PATCH := false

# Progetto B fase 3 (2026-10-24, richiesta utente: spento di default): a ogni ridisegno per aggiunta rifà l'insieme
# visibile della nebbia e le disponibilità di bastoni/sassi/uova/lotti d'erba per intero, e avvisa ([FOG VISIBLE SET],
# [SCATTERED CHECK]) se differiscono da quelli aggiornati per aggiunta. Costa quanto il calcolo completo.
const CHECK_FOG_VISIBLE_SET := false

# Filtro dedicato per [FOW REDRAW TIMING] (FogOfWarRenderer._draw) — diagnostica per lo Step 4 FoW
# multi-sorgente (2026-09-02): misura il costo reale del ciclo da 10.000 celle ora che il test di
# distanza è a N vie (una per sorgente rilevante, vedi GameScene._relevant_source_positions_for_cell)
# invece che a una sola — serve a capire se quell'aggiunta pesa abbastanza da giustificare uno
# "splat" pre-calcolato per-sorgente (rimandato finché non misurato, vedi discussione con l'utente).
# A false (richiesta utente, 2026-09-04 e di nuovo 2026-09-17 — riacceso nel frattempo per una
# sessione di diagnostica, log troppo rumorosi ora che è finita): nessun comportamento di
# simulazione cambia, solo [FOW REDRAW TIMING]/[FOW REDRAW COUNT] vengono soppressi. Non rimosso:
# tornerà utile per rimisurare dopo un futuro cambiamento al ciclo di redraw multi-sorgente.
const SHOW_FOW_REDRAW_TIMING_LOGS := false

# Filtro dedicato per [FOW HINT COUNT] (FogOfWarRenderer._on_hint_layer_draw) — diagnostica
# TEMPORANEA (2026-09-17, richiesta utente) per il bugfix del layer hint macchie-vegetazione-stantia
# che ridisegnava incondizionatamente ad ogni frame di movimento (DXGI_ERROR_DEVICE_REMOVED su
# Intel UHD, migliaia di draw_circle/frame): conta quante volte _on_hint_layer_draw viene eseguito
# e quanti draw_circle emette in totale, aggregato per secondo (non per singola chiamata, troppo
# rumoroso). Default false: nessun comportamento cambia, solo il print viene soppresso.
const SHOW_FOW_HINT_REDRAW_LOGS := false

# Filtro dedicato per [HUMAN VIEW TIMING] (HumanIndividualView._process/_draw) — richiesta utente,
# 2026-09-04: verificare col numero reale (non a occhio dal log FoW, che non misura affatto questo
# nodo — sono CanvasItem separati) se disegnare/animare i pipottini (busto/gambe/braccia/capelli
# via _draw() immediate-mode, fino a ~20 individui contemporanei — vedi ricognizione) pesa in modo
# misurabile. Accumulatori STATIC (non per-istanza: HumanIndividualView ha fino a 20 istanze
# contemporanee, un log per istanza per frame sarebbe troppo rumoroso) sommati su TUTTE le view in
# una finestra di un secondo, stesso principio già usato per [FOW REDRAW COUNT]. A false: nessun
# comportamento di simulazione cambia, solo il print viene soppresso.
# A false (richiesta utente, 2026-09-04 — dato già raccolto: ~0.4-0.45ms per redraw di un singolo
# individuo, confermato col fix dell'early-out in HumanIndividualView). Non rimosso: tornerà utile
# quando più di un individuo potrà muoversi contemporaneamente (oggi limite esplicito a uno solo),
# per rimisurare il costo aggregato in quello scenario.
const SHOW_HUMAN_VIEW_TIMING_LOGS := false

# Filtro dedicato per [HUMAN STAMINA RECALC] (HumanStaminaIndividualService, agganciato a
# GameTimeService._on_day_advanced) — riga diretta (non un accumulatore come SHOW_HUMAN_VIEW_
# TIMING_LOGS sopra: gira una volta al GIORNO, non ad alta frequenza per-frame, quindi una riga per
# ricalcolo resta leggibile) col tempo impiegato a ricalcolare HumanIndividual.max_stamina per
# l'intera popolazione. A false: nessun comportamento di simulazione cambia (il ricalcolo gira
# comunque ogni giorno), solo il print viene soppresso.
const SHOW_STAMINA_RECALC_LOGS := false

# Filtro dedicato per [HUMAN CARRY CAPACITY RECALC] (HumanCarryCapacityIndividualService,
# agganciato a GameTimeService._on_day_advanced) — stesso identico trattamento di
# SHOW_STAMINA_RECALC_LOGS sopra (riga diretta, una volta al giorno) per il ricalcolo di
# HumanIndividual.max_carry_capacity. A false: nessun comportamento di simulazione cambia (il
# ricalcolo gira comunque ogni giorno), solo il print viene soppresso.
const SHOW_CARRY_CAPACITY_RECALC_LOGS := false

# Filtro dedicato per [HUMAN VITALS RECALC] (HumanVitalsIndividualService, agganciato a
# GameTimeService._on_day_advanced) — 2026-09-13, richiesta utente, 5 nuovi parametri vitali
# hunger/thirst/health/happiness/loyalty: stesso identico trattamento di SHOW_STAMINA_RECALC_LOGS/
# SHOW_CARRY_CAPACITY_RECALC_LOGS sopra (riga diretta SOLO quando un clamp scatta davvero, non un
# accumulatore). A false: nessun comportamento di simulazione cambia (il ricalcolo gira comunque
# ogni giorno), solo il print viene soppresso.
const SHOW_VITALS_RECALC_LOGS := false

# Filtro dedicato per [VITALS INTERACTION] (HumanVitalsInteractionService, agganciato a
# GameTimeService._on_day_advanced, SUBITO DOPO HumanVitalsIndividualService.recalculate_vitals)
# — 2026-09-13, richiesta utente: le due regole giornaliere stamina->happiness/happiness->loyalty.
# Riga diretta SOLO per gli individui toccati (stesso principio "non ogni ricalcolo, solo l'evento
# reale" di SHOW_VITALS_RECALC_LOGS sopra — qui però OGNI individuo è sempre "toccato", una delle
# due regole scatta comunque in un verso o nell'altro, quindi la riga è sempre stampata per ognuno,
# non solo quando cambia qualcosa). A false: nessun comportamento di simulazione cambia, solo il
# print viene soppresso.
const SHOW_VITALS_INTERACTION_LOGS := false
# Riga [VITALS INTERACTION] solo per chi ha una malattia in corso (2026-10-24, prova dell'evento malattia), compreso il
# giorno in cui guarisce; false = tutti.
const VITALS_INTERACTION_LOG_ONLY_ILL := true

# Filtro dedicato per [SELECTED PANEL REFRESH] (GameScene._on_day_advanced, refresh giornaliero del
# pannello individuo selezionato) — riga diretta (stesso stile di SHOW_STAMINA_RECALC_LOGS sopra:
# gira una volta al giorno, costo atteso trascurabile — 0 o 1 individuo selezionato, mai un ciclo
# sulla popolazione intera — ma misurato con un dato reale invece che assunto). A false: nessun
# comportamento di simulazione cambia (il refresh gira comunque ogni giorno), solo il print viene
# soppresso.
const SHOW_SELECTED_PANEL_REFRESH_LOGS := false

# [SELECT TIMING] (2026-10-04, richiesta utente — scattino al clic di selezione): una riga per ogni clic sinistro di
# selezione in GameScene._unhandled_input (tipo selezionato, totale, fasi: ricerca per selettore, selezione/deselezione,
# pannello, scheda, suono, altro) e una riga "draw" dal MicroCellRenderer che ridisegna per quella selezione (tempo di
# _draw e del contorno). Solo misura e stampa, nessun effetto sul comportamento.
const SHOW_SELECTION_TIMING_LOGS := false

# ---------------------------------------------------------------------------------------------
# CATEGORIE (2026-09-16, richiesta utente — "riordino dei log di debug") — SOSTITUISCONO i flag
# dedicati per-feature che c'erano prima in questa posizione (SHOW_TASK_TOTAL_COST_LOGS,
# SHOW_UNLOAD_COMPLETION_LOGS, SHOW_SKILL_GROWTH_LOGS, SHOW_RUN_DEBUG_LOGS, SHOW_JUMP_DEBUG_LOGS —
# rimossi, nessun consumatore li legge più) e SHOW_LOD_CLASSIFICATION_LOGS più sopra (rinominato
# in SHOW_LOD_LOGS, stesso consumatore). Ogni categoria raggruppa TUTTI i prefissi di log di un
# solo sottosistema sotto UN SOLO flag, invece di un flag per singolo tipo di riga — più facile da
# tenere a mente/accendere in blocco quando si indaga un'area, meno voci da scorrere in questo
# file. A false su qualunque di questi: nessun comportamento di simulazione cambia MAI, solo il
# print viene soppresso — stesso principio di ogni altro flag in questo file.
#
# MOVEMENT — [RUN DEBUG] (RunAction.get_stamina_delta), [JUMP DEBUG] (JumpAction.get_stamina_delta).
const SHOW_MOVEMENT_LOGS := false

# MOVEMENT STAMINA (TEMPORANEO, 2026-09-19, richiesta utente) — [MOVE STAMINA DEBUG]
# (MovementStaminaDebugLog, chiamato da WalkAction/RunAction): per UN SOLO individuo, una riga per
# microcella attraversata con moltiplicatore del terreno, quota base, carico+utensili e totale.
# L'id dell'individuo tracciato è la costante sotto (19 = valore iniziale, da cambiare a mano).
const SHOW_MOVEMENT_STAMINA_LOGS := false
const MOVEMENT_STAMINA_LOG_INDIVIDUAL_ID: int = 9

# DAILY CALORIE (2026-09-19, richiesta utente) - [DAILY CALORIE DEBUG] (HumanVitalsIndividualService.
# apply_daily_calorie_consumption): per UN SOLO individuo, una riga al giorno con consumo calcolato,
# calorie e spazio della saccoccia prima/dopo e capacita'. Stesso schema di
# SHOW_MOVEMENT_STAMINA_LOGS: nessun effetto sulla simulazione, solo print.
const SHOW_DAILY_CALORIE_LOGS := false
const DAILY_CALORIE_LOG_INDIVIDUAL_ID: int = 9

# FOOD NEED (2026-09-19, richiesta utente) - [FOOD NEED DEBUG] (GameTimeService._log_daily_food_need,
# che chiama HumanIndividualActionService._resolve_active_food_need_priority): per UN SOLO individuo,
# una riga al giorno con calorie, consumo giornaliero, autonomia in giorni e priorita' risultante.
# Solo lettura del bisogno: nessuna Task, nessun interrupt. Stesso schema di SHOW_DAILY_CALORIE_LOGS.
const SHOW_FOOD_NEED_LOGS := false
const FOOD_NEED_LOG_INDIVIDUAL_ID: int = 9

# FOOD SOURCE (2026-09-19, richiesta utente) - [FOOD SOURCE DEBUG] (WarehouseSelectionService.
# find_source_for_retrieval): esito della ricerca del magazzino piu' vicino che soddisfa il criterio, per UN SOLO individuo
# (l'id passato dal chiamante come requesting_individual_id). Solo print: nessun effetto sulla ricerca.
const SHOW_FOOD_SOURCE_LOGS := false
const FOOD_SOURCE_LOG_INDIVIDUAL_ID: int = 9

# FOOD SELECTION (2026-09-19, richiesta utente) - [FOOD SELECTION DEBUG] (FoodSelectionService.
# select_food): candidati ordinati per calorie/spazio e scelta fatta per riempire lo spazio libero.
# Solo print: nessun effetto sul calcolo. Il service non riceve l'individuo, quindi nessun filtro per id.
const SHOW_FOOD_SELECTION_LOGS := false

# RESTOCK (2026-09-19, richiesta utente) - [RESTOCK] (NeedTaskAssignmentService.
# assign_leisure_restock_task e RestockPouchAction.on_complete): assegnazione della Task leisure_restock
# (magazzino scelto o nessuno trovato) e completamento del rifornimento (quantita' prelevate per
# risorsa, spazio e calorie prima/dopo). RESTOCK_LOG_INDIVIDUAL_ID = -1 significa TUTTI gli individui.
# Solo print: nessun effetto sulla simulazione.
const SHOW_RESTOCK_LOGS := false
# THIRST (2026-10-30): [THIRST] sorsi al passaggio, compiti di bere assegnati, ricerche della riva fallite (ThirstService).
const SHOW_THIRST_LOGS := false
# WATER (2026-11-16, richiesta utente — acqua come risorsa, passo 1): [WATER] acqua versata nella tettoia dopo un
# riempimento, bevute alla tettoia e dalla giara portata, acqua persa (demolizione, posti pieni), conversione delle
# tettoie dei salvataggi vecchi (WaterJarService, GroundPileService). Solo print. Da spegnere dopo le prove.
const SHOW_WATER_LOGS := false
# COLTIVAZIONE (2026-11-16): [COLTIVAZIONE] semina, mietitura, semi del capanno (CultivationService.log_line).
const SHOW_CULTIVATION_LOGS := false
# RIZOLLATURA (2026-12-12, richiesta utente — la rizollatura non partiva prima della semina): [RIZOLLATURA] decisione
# d'inizio raccolto (anche quando non si rizolla, col perché), lavoro di un lotto bloccato (al cambio di motivo), inizio,
# fine, mietitura del lotto (FieldFertilityService.retill_log). TEMPORANEO: spegnere a indagine chiusa.
const SHOW_RETILL_LOGS := false
# SEMINA ALLA FOSSA (2026-12-12, richiesta utente: vedere quando arriva la prima semina dopo la correzione dei lotti
# seminati che sparivano): [SEMINA] contatore delle once verso la prossima nascita, nascite e avena infestante
# (PitSowingService._log). Spento il 2026-12-12 dopo la prova (richiesta utente).
const SHOW_PIT_SOWING_LOGS := false
const RESTOCK_LOG_INDIVIDUAL_ID: int = -1

# true se il log RESTOCK e' attivo per questo individuo (flag acceso e id configurato uguale, oppure -1).
static func should_log_restock(individual_id: int) -> bool:
	return ENABLED and SHOW_RESTOCK_LOGS and (RESTOCK_LOG_INDIVIDUAL_ID == -1 or RESTOCK_LOG_INDIVIDUAL_ID == individual_id)

# PICKUP (2026-09-20, richiesta utente — zaino multi-risorsa): [PICKUP] (PickUpAction.on_complete) una riga per
# raccolta con criterio (nome/categoria/tutto), cosa e' stato raccolto, perche' si e' fermata (spazio pieno,
# 4 varieta', niente altro disponibile, quantita' richiesta raggiunta) e lo zaino dopo. Solo print.
const SHOW_PICKUP_LOGS := false

# ACTION TIME (2026-09-20, richiesta utente): [ACTION TIME] (HumanIndividualActionService.apply_action, subito prima
# di finish_current_step) una riga per OGNI step completato di qualunque Task: azione, giorni di gioco davvero
# trascorsi (step_days_elapsed, non la stima di activate) e secondi equivalenti a velocita' 1x. Solo print.
const SHOW_ACTION_TIME_LOGS := false

# RESOURCE_POOL — [DBG_POOL] (VegetationPoolService).
const SHOW_RESOURCE_POOL_LOGS := false

# LOT_CAPACITY — [LOT CAPACITY] (LotCapacityService.get_available -> _log_lot_capacity, 2026-09-19,
# richiesta utente): per un lotto stampa macrocella, risorsa, posizione, stagione/giorno correnti,
# capacita' BASE (prima della stagione), moltiplicatore stagionale applicato, capacita' stagionale
# risultante, raccolto e disponibilita' finale. Serve a verificare che la stagione di partenza
# della partita sia applicata correttamente alle risorse a capacita' per lotto. get_available e'
# chiamata molto spesso (una volta per posizione ad ogni refresh): ogni lotto viene stampato solo
# alla PRIMA lettura e ogni volta che stagione/capacita'/raccolto cambiano, non ad ogni chiamata.
# Filtrato (richiesta utente): solo risorse alimentari (Category.FOOD) con moltiplicatore stagionale
# diverso da 1.0, al massimo LotCapacityService.LOT_CAPACITY_LOG_MAX_LINES_PER_MACRO_RESOURCE righe per
# macrocella e risorsa.
# Solo print: nessun effetto sulla simulazione. Default false; acceso su richiesta utente
# (2026-09-19) per verificare il seeding stagionale con partenza al giorno 220.
const SHOW_LOT_CAPACITY_LOGS := false

# BERRY_HARVEST — [FRUIT STOCK AVAILABLE]/[FRUIT STOCK CONSUME] (TerrainScatteredResourceService.
# get_fruit_stock_available_at/consume_fruit_stock_at) — diagnostica TEMPORANEA (2026-09-17,
# richiesta utente) per verificare a mano stock aggregato/peso/ripartizione per lotto durante il
# bugfix della coerenza raccolta-microcella (berry_harvested_by_lot). GENERALIZZATA lo stesso
# giorno (richiesta esplicita utente — "il log diventa generico con il nome della risorsa nella
# riga"): ogni riga porta ora resource_name, un solo flag copre qualunque risorsa registrata in
# TerrainScatteredResourceService.FRUIT_STOCK_SOURCES (oggi solo "berry"). Default false: accendere
# solo quando serve, stesso principio di ogni altro flag in questo file.
const SHOW_BERRY_HARVEST_LOGS := false

# RECONNECT_FACTORY — [RECONNECT DEBUG]/[DBG_PICKUP] (GameScene, ricollegamento segnali dopo
# reload), [TASKFACTORY DEBUG] (task_factory.gd), [CENTER DEBUG] (GameScene), [PICKUP CMD DEBUG]
# (GameScene, comando debug raccolta).
const SHOW_RECONNECT_FACTORY_LOGS := false

# TASK_LIFECYCLE — [TASK COST] (Task.print_cost_summary), [INTERRUPT DEBUG]/[RESUME WALKBACK]
# (HumanIndividualActionService), [TASK GUARD]/[TASK SUSPEND] (HumanIndividual), [SKILL GROWTH]
# (HumanIndividualActionService), [QUEUE OVERFLOW] (TaskQueueService).
const SHOW_TASK_LIFECYCLE_LOGS := false

# IDLE — [IDLE FALLBACK] (IdleTaskAssignmentService), [REST]/[EMERGENCY REST]
# (NeedTaskAssignmentService), [WANDER]/[PLAY] (GameScene, trigger manuali tasti G/P per le stesse
# due Task).
const SHOW_IDLE_LOGS := false

# REST CHOICE — [REST] scelta tra riposo a casa e sul posto (2026-09-27, richiesta utente —
# NeedTaskAssignmentService.resolve_rest_target): i due tempi, il costo C della camminata e la decisione.
const SHOW_REST_CHOICE_LOGS := false

# TRANSPORT_BUILD — [UNLOAD] (unload_action.gd), [WALK AWAY]/[WAREHOUSE SEARCH]/
# [THOUGHT TARGET SEARCH]/[BUILD MATERIAL NEEDED]/[BUILD MATERIAL BONUS]/[BUILD MATERIAL RETRY]
# (HumanIndividualActionService), [BUILD]/[BUILD DEBUG]/[TRANSPORT] (GameScene),
# [BUILD PROGRESS DEBUG]/[OCCUPIED SPACE DEBUG] (SetupSiteAction/ClearAction/BuildAction),
# [ASSIGN HOUSE] (AssignHouseService).
const SHOW_TRANSPORT_BUILD_LOGS := false
# Zuppa di casa (2026-11-07, HomeSoupService): piano, tappe, prese, cottura e, col tasto M di debug, il motivo per cui
# non si può cucinare.
const SHOW_SOUP_LOGS := false
# FEEDER — [FEEDER] mangiatoie (2026-11-16, richiesta utente — i trasporti non partono): a ogni Inventario il calcolo di
# FeederStockService.plan_orders per ogni edificio con mangiatoia (giorni, obiettivo, cosa c'è, cosa manca, perché salta),
# gli ordini creati e il cibo marcito. Temporaneo: da spegnere quando il rifornimento funziona.
const SHOW_FEEDER_LOGS := false
# [DOMESTICATION POINTS] (2026-11-17, richiesta utente — i punti della gallina scendono): ogni cambio dei punti
# addomesticazione di un animale, con giorno, prima -> dopo e motivo (cattura, macellazione, fame, fuga, nascite, debug).
# Scritto da DomesticationPointsService.add_points. Temporaneo: da spegnere a causa trovata.
const SHOW_DOMESTICATION_POINTS_LOGS := false


static func print_feeder(text: String) -> void:
	if ENABLED and SHOW_FEEDER_LOGS:
		print(text)
# FISH — [FISH] pesca (2026-10-31, prove della pesca nelle zone): tentativi, fine sessione o viaggio, cambio di punto
# (FishAction), pesci consegnati (unload_action.gd), pesca successiva e fine della serie (WorkFollowUpService). Temporaneo:
# da spegnere quando la pesca nelle zone funziona.
const SHOW_FISH_LOGS := false
# Cacce del gestore scorte (2026-10-31, richiesta utente — capire come nascono): a ogni Inventario il calcolo di
# WarehouseManagerService._request_hunt passo per passo (carne per le lavorazioni, livelli, scoperto per prodotto, domanda,
# ordini tolti/creati). Temporaneo: da spegnere dopo la prova.
const SHOW_STOCK_HUNT_LOGS := false
# BUILDERS — solo le righe dei costruttori (2026-10-17, prove dei più costruttori): assegnazione della task di costruzione
# (o demolizione), cella di lavoro di ciascuno, attesa del materiale già in arrivo con altri, effetti di fine costruzione
# agli altri costruttori. Le stesse righe escono anche con TRANSPORT_BUILD.
const SHOW_BUILDERS_LOGS := false
# UNLOAD_PROGRESS — [UNLOAD] is_complete: false (in corso) (2026-10-17, staccato da TRANSPORT_BUILD): una riga per frame
# per tutta la durata di uno scarico fisico. Solo per indagini sullo scarico.
const SHOW_UNLOAD_PROGRESS_LOGS := false

# HUNT — [HUNT] (2026-09-26, richiesta utente — log di debug della caccia): assegnazione (chi, quale
# preda, quale arma e gittata; rifiuto), avvicinamento (distanza dalla preda ogni
# HUNT_APPROACH_LOG_INTERVAL_DAYS di gioco, non a ogni frame), fine dell'avvicinamento (distanza
# raggiunta e motivo), attesa attrezzi (inizio/fine e motivo), completamento, e chiusura anticipata
# con il motivo (preda sparita, scartata dalla coda, annullata a mano, annullata da un bisogno o da un nuovo comando).
# Punti: GameScene (assegnazione, annullo), ApproachPreyAction/AimAction/ThrowAction, HumanIndividualActionService
# (bersaglio non valido), HumanIndividual.assign_task (sospensione). Stampa tramite HuntService.log_event.
# Macellazione dopo la caccia (2026-09-27, diagnosi "accodata due volte"): chi scrive la richiesta (ThrowAction/
# RecoverWeaponAction), quale Task/step la consuma, la ricezione in GameScene (e il rifiuto se la carcassa ha già
# una macellazione in corso o in coda), l'accodamento, e [BUTCHER] a macellazione compiuta. Ogni riga ha anno,
# giorno e frame del motore (HuntService.describe_now).
const SHOW_HUNT_LOGS := false
# Intervallo tra due righe di avvicinamento, in GIORNI DI GIOCO (1 giorno = 8 s reali a 1x): 0.125 =
# circa una riga al secondo a velocità 1x.
const HUNT_APPROACH_LOG_INTERVAL_DAYS := 0.125
# Caccia nelle zone (2026-10-01, diagnosi "il bottone Caccia non fa nulla"): righe [HUNT ZONE] lungo il comando —
# pressione di bottone/tasto, selezionati, esito di età/stamina/coltello, zone trovate, zona scelta o scelta manuale,
# creazione e assegnazione della Task, primo passo della pattuglia. Indipendente da ENABLED. Spento (2026-10-03, riordino dei log).
# Stampa tramite HuntZoneService.log_event.
const SHOW_HUNT_ZONE_LOGS := false

# AUTO_PROGRESS — [DRYING] (2026-10-03, richiesta utente — essiccatoio): una riga a ogni deposito in una voce ad
# avanzamento automatico (BuildingStorageService.store: edificio, risorsa e quantità entrata, totale, avanzamento prima
# e dopo la media, giorni mancanti) e una alla trasformazione (ProductionService.advance_auto_progress: cosa è diventato
# cosa e in che quantità). Nessuna riga giornaliera. Solo stampa.
const SHOW_AUTO_PROGRESS_LOGS := false

# VEGETATION_REMOVAL — [PLAYER HARVEST] (PlayerHarvestService.cut_individual, una riga per pianta tagliata) e
# [BUILDING SITE CLEARING] (BuildingSiteClearingService, una riga per lotto sgomberato per un edificio) (2026-10-03,
# richiesta utente — riordino dei log: prima sempre accesi). Solo stampa.
const SHOW_VEGETATION_REMOVAL_LOGS := false

# NATURAL_EVENT_NONE — righe "[FIRE]/[DROUGHT]/[SEA_FLOOD] anno=N: nessun evento" (NaturalEventService.trigger_events,
# una per tipo e per anno) (2026-10-03, richiesta utente — riordino dei log). Le righe degli eventi che accadono
# davvero (FireEventEffectService/DroughtEventEffectService/SeaFloodEventEffectService) restano sempre accese.
const SHOW_NATURAL_EVENT_NONE_LOGS := false

# TEMPORANEO (2026-09-27, richiesta utente — diagnosi produzione che non avanza): [PRODUCE BLOCK]
# (ProduceAction._debug_log_block) stampa perché uno step di produzione è fermo — record assente, attrezzi
# mancanti, materiale mancante, buffer di uscita pieno, combustibile mancante — con le quantità in gioco (per
# ciclo e per l'ordine intero), e una riga "ripresa" quando torna a lavorare. Una riga solo quando il messaggio
# cambia, non a ogni tick. Solo stampa: rimuovere flag, variabile e funzioni in ProduceAction insieme.
const SHOW_PRODUCTION_BLOCK_LOGS := false

# RESOURCE_DECAY — [RESOURCE DECAY] (2026-09-26, richiesta utente): ogni giorno, per ogni edificio completo
# (ResourceDecayService.advance_building_decay) e per ogni mucchio a terra (GroundPileService._advance_pile_decay)
# con risorse deperibili, una riga per risorsa: quantità, frazione di deperimento prima -> dopo, incremento del
# giorno e giorni che restano prima che la voce sparisca; e una riga per ogni voce sparita del tutto. Le risorse
# che non deperiscono (day_durability -1) non compaiono. Solo stampa, nessun effetto sulla simulazione.
const SHOW_RESOURCE_DECAY_LOGS := false

# RANDOM_EVENT_ROLL — [RANDOM EVENT ROLL] (2026-09-27, richiesta utente): al sorteggio annuale degli eventi casuali
# (giorno RandomEventService.ROLL_DAY_OF_YEAR), una riga per evento: probabilità base (fascia di popolazione),
# moltiplicatori del villaggio e dell'evento, probabilità risultante, tiro, se è stato estratto e per quale giorno;
# per un evento non idoneo, il motivo. Solo stampa, nessun effetto sul sorteggio.
const SHOW_RANDOM_EVENT_ROLL_LOGS := false

# PATHFINDING — [PATHFINDING] (2026-09-27, pathfinding step 1, PathfindingService): tempo di costruzione della griglia di
# una macrocella (con microcelle bloccate e numero di regioni connesse) e, a ogni costruzione/demolizione di edificio,
# microcelle aggiornate, tempo per microcella e tempo del ricalcolo delle regioni. Solo stampa.
const SHOW_PATHFINDING_LOGS := false

# ANIMAL_PROCESS_TIMING — [ANIMAL TIMING] (2026-09-26, comportamento degli animali step 2): ogni 5 s reali,
# tempo medio per frame speso nel _process di TUTTI gli AnimalGroupRenderer, e di cui nel controllo
# periodico di disagio (AnimalGroupRenderer._run_disturbance_check), con numero di renderer e individui.
# Solo misura, nessun effetto sul comportamento.
const SHOW_ANIMAL_PROCESS_TIMING := false

# HERD_HABIT — [HERD] (2026-11-14, mete abituali delle mandrie passo 1, TEMPORANEO): mete scelte (HerdHabitService),
# partenza verso una meta, arrivo e sosta (AnimalGroupRenderer, "Mete abituali").
const SHOW_HERD_HABIT_LOGS := false


# SAFETY — [ZOMBIE GUARD] (TaskQueueService/HumanIndividualActionService/HumanIndividual),
# [BORDER] (GameScene). Default true (a differenza della maggior parte delle categorie sopra):
# segnalano un'anomalia reale (una task zombie intercettata, un attraversamento di bordo), non un
# evento di routine — utile vederli anche senza aver acceso apposta il debug.
const SHOW_SAFETY_LOGS := false

# DAILY_SUMMARY — [DBG_TASK] (GameScene._on_day_advanced, riepilogo giornaliero task/stamina/
# carico per individuo). Default true, stesso motivo di SHOW_SAFETY_LOGS: introdotto apposta come
# strumento di indagine sempre pronto, non rumoroso quanto le categorie per-frame sopra (gira una
# volta al giorno). Spento (2026-09-17, richiesta utente — "spegni anche dbg task per ora"): nessun
# comportamento di simulazione cambia, solo [DBG_TASK] viene soppresso. Rimetti a true per
# riaverlo.
const SHOW_DAILY_SUMMARY_LOGS := false

# DEBUG TEMPORANEO [FOW DIAG] — rimuovere. Filtro dedicato per [FOW DIAG] (FogOfWarRenderer.setup/
# _draw, GameScene._attempt_macro_cell_transition/_update_live_neighbor) — diagnostica per il bug
# "nero ogni tanto quando un individuo attraversa il bordo macrocella, anche dopo il fix
# precedente": traccia la creazione di ogni FogOfWarRenderer (macrocella, funzione chiamante,
# stato full-flush), ogni flush pieno (sorgenti ricevute, prime posizioni tradotte + individuo/
# posizione grezza/home_macro_coords corrispondenti) e l'ordine reale di aggiornamento posizione/
# home_macro_coords/creazione renderer durante un attraversamento di bordo o un'attivazione di
# vicino. Default true: sessione di diagnostica attiva. Solo log, nessun comportamento di
# simulazione cambia — rimuovere flag e chiamate insieme una volta risolto il bug.
const SHOW_FOW_DIAG_LOGS := false

# TEMPORANEO (2026-09-20, richiesta utente — diagnosi cantiere che non avanza): [TASK WATCH] (GameScene._debug_watch_task)
# stampa, ogni WATCH_TASK_INTERVAL_SECONDS reali, task corrente/step/coda sospesa dell'individuo con id
# WATCH_TASK_INDIVIDUAL_ID (-1 = disattivato). Solo print: rimuovere costanti, chiamata in _process e funzione insieme.
const WATCH_TASK_INDIVIDUAL_ID := -1
const WATCH_TASK_INTERVAL_SECONDS := 1.0

# Riti (2026-10-04, richiesta utente): [RITE] a ogni rito completato, funerale compreso (RiteEffectService.
# apply_completion) — intestazione (rito, edificio, celebrante, ritualità, moltiplicatore, defunto), una riga per ogni
# pipottino che riceve fede (quantità, prima/dopo, motivo) e i punti di influenza dati all'edificio. Solo log.
const SHOW_RITE_LOGS := false

# Pulizia del cantiere (2026-10-04, richiesta utente): [CLEAR] all'inizio della pulizia (edificio, cella, pipottino,
# conto del tempo: erba, ceppi d'albero × mezzo giorno, totale; ceppi di arbusto e piante morte a tempo zero; piante
# vive che la tengono in attesa del taglio) e alla fine (giorni di gioco dall'inizio, tempo sullo step, stamina
# consumata). Solo log (ClearAction).
const SHOW_CLEAR_LOGS := false

# Lista dei lavori (2026-10-07, assegnazione compiti passo B — JobBoardService): una riga ogni volta che un pipottino
# libero guarda la lista (lavori trovati, scelto con il punteggio, o perché nessuno). Solo log.
const SHOW_JOB_BOARD_LOGS := false

# Tempi della lista dei lavori (2026-10-24, fase 0 dell'assegnatore, docs/progetto_assegnatore_unico_lavori.md —
# JobBoardTimingService): [JOB BOARD TIMING] per ogni domanda "c'è un lavoro per lui?" calcolata sopra 2 ms (voce per
# voce) e un riepilogo al secondo (chiamanti, liste rifatte, picco del fotogramma). Acceso per la misura; solo log.
const SHOW_JOB_BOARD_TIMING_LOGS := false # TEMPORANEO acceso per gli ordini Produci (2026-12-07); spento per una prova, da riaccendere
# Tempi della pesca (2026-10-31, misura temporanea — richiesta utente): [FISH TIMING] quando un tentativo di pesca
# (FishAction._attempt) o la scelta di un altro punto (FishAction._series_spot_empty) supera FISH_TIMING_SLOW_MSEC. La
# parte della bacheca (bersaglio, riva raggiungibile, presa) esce in [JOB BOARD TIMING]. Da togliere dopo la misura.
const SHOW_FISH_TIMING_LOGS := false
const FISH_TIMING_SLOW_MSEC := 1.0

# Fotogrammi lenti del giro per fotogramma (2026-10-28, scatto da 900 ms dentro GameSimulation): [SIM FRAME] quando
# GameSimulation.tick_frame supera SIM_FRAME_SLOW_MSEC, con il tempo di ogni passo e il pipottino/azione più lento.
# Riaccendere per misurare; solo log.
const SHOW_SIM_FRAME_TIMING_LOGS := false
const SIM_FRAME_SLOW_MSEC := 40

# "In corso" del cassetto (2026-10-09, richiesta utente — righe "Diretto" non attese): una riga [IN CORSO] per individuo
# quando la sua riga compare o cambia (task attiva, testo, coda o diretto e perché, chiavi del context). Solo log.
const SHOW_IN_PROGRESS_LOGS := false

# Finestra Aiuto (2026-10-09, richiesta utente — "Indietro" che serviva premere due volte): una riga [HELP] a ogni cambio
# di pagina e a ogni "Indietro", con la pagina e la cronologia intera. Solo log (HelpDialog).
const SHOW_HELP_DIALOG_LOGS := false

# Coordinatore dei lavori (2026-10-09, CoordinatorService): una riga [COORDINATORE] solo quando succede qualcosa — arrivo
# in fila, nuovo coordinatore, inizio di un'assegnazione, lavoro ricevuto o svago, autoassegnazione, fine del turno con
# il motivo, posto liberato al caricamento. Solo log.
const SHOW_COORDINATOR_LOGS := false

# Scelta del vestito (2026-10-25, richiesta utente — ToolFetchService): una riga [APPAREL CHOICE] per slot quando un
# pipottino libero sceglie un capo per uno slot vuoto (candidati col punteggio di stagione, dove lo prende o perché
# niente) e, nel cambio di stagione della Hut, quando esiste un capo migliore (scelto o perché no). Solo log.
const SHOW_APPAREL_CHOICE_LOGS := false

# Guardaroba (2026-10-22, Hut — ToolFetchService/UnloadAction): una riga [WARDROBE] al cambio di stagione (capo preso e
# capo riposto, o tenuto perché il nuovo non è nello zaino). Solo log; spento su richiesta il 2026-10-25.
const SHOW_WARDROBE_LOGS := false

# Talk (2026-10-13, socialità — TalkService/TalkAction): una riga [TALK] per chiamata (partner, raggio, punti
# d'incontro), nessun partner, inizio e fine della conversazione, chiusura senza effetti con il motivo. Acceso su
# richiesta per le prime prove.
const SHOW_TALK_LOGS := false

# Ispirazione (2026-11-14, InspirationService): una riga [ISPIRAZIONE] per tiro (chiacchierata, lezione), idea nata o no,
# partenza del daydream o idea persa.
const SHOW_INSPIRATION_LOGS := false

# Coesione (2026-10-14, VillageCohesionService): una riga [COESIONE] a ogni variazione — talk, idea, nuovi arrivati,
# calo annuale — con valore prima e dopo. Acceso per le prime prove.
const SHOW_COHESION_LOGS := false
# Partenze per coesione bassa (2026-12-12, CohesionDepartureService): avvisi, nucleo scelto, partenza. Provato ok 2026-12-13, spento.
const SHOW_COHESION_DEPARTURE_LOGS := false

# Riti sociali (2026-10-14, SocialRiteService — es. il banchetto): una riga [RITO SOCIALE] per organizzazione, arrivi,
# inizio, cottura, fine o annullo. Acceso per le prime prove.
const SHOW_SOCIAL_RITE_LOGS := false

# Veglia delle stelle (2026-12-12, StarVigilService): una riga [VEGLIA] per annuncio, chiamata, inizio, fine con il tiro
# sul cielo e gli effetti, o il motivo per cui salta (anche cerchio assente o non in servizio). Acceso per le prove.
const SHOW_STAR_VIGIL_LOGS := true

# Elezione del capo (2026-12-09, ChiefElectionService): una riga [ELEZIONE] per chiamata, inizio, fine e candidati. Acceso
# per le prime prove.
const SHOW_CHIEF_ELECTION_LOGS := false

# Consiglio "Specie da addomesticare ferme" (2026-12-12, StrategicHintService): una riga [CONSIGLIO ANIMALI] al giorno con
# l'esito della cascata per specie e l'attesa prima dell'avviso. Provato in test3d e spento il 2026-12-12.
const SHOW_CAPTURABLE_HINT_LOGS := false

# Trappole (2026-11-07, TrapService — rete per uccelli): una riga [TRAP] quando cambia il posto scelto in una zona (o non
# ce n'è), alla presa della trappola all'edificio e al montaggio (dove, usi, indice). Acceso per le prime prove.
const SHOW_TRAP_LOGS := false

# Passaggi delle prede (2026-12-14, temporaneo — poche pernici nei cesti in test3d): una riga [PASSAGGI] a fine giornata
# per zona delle trappole a mandria, con ore di passaggio per specie, disturbi attivi e trappole piene/vuote per tipo.
const SHOW_SNARE_PASSAGE_LOGS := true

# Guardia dei cani (DomesticAnimalGuardService): righe [DOMESTIC GUARD] (abbaia, va incontro, morde, torna dal branco).
const SHOW_DOMESTIC_GUARD_LOGS := false

# Caccia col cane (DomesticAnimalHuntService, HuntZoneService): righe [DOMESTIC HUNT]. Spente il 2026-11-13.
const SHOW_DOMESTIC_HUNT_LOGS := false

# Animali selvatici fermi sul percorso (AnimalGroupRenderer): righe [ANIMAL GO_TO]. Spente il 2026-11-13.
const SHOW_ANIMAL_GO_TO_LOGS := false
