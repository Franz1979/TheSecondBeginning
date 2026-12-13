class_name HumanIndividual
extends RefCounted

# Stato puro del singolo individuo controllabile in GameScene — nessuna grafica, nessun
# bisogno/statistica/inventario/IA (scope futuro, deliberatamente escluso qui).
# RefCounted, non Node — la resa visiva vive solo in HumanIndividualView, che
# legge questo stato ma non viceversa.
#
# position/target_position sono in coordinate MICROCELLA continue (float), locali a
# home_macro_coords sotto (NON necessariamente "la macrocella corrente"/center_macro_coords di
# GameScene — vedi lì: solo il bersaglio di movimento corrente coincide sempre con quella, chiunque
# altro resta ancorato a qualunque macrocella occupasse l'ultima volta che la sua position è stata
# scritta) — stesso spazio di MicroCellRenderer/AnimalGroupRenderer (CELL_SIZE = 10px per
# microcella), NON le coordinate macro di GameData.player_macro_cell_x/y (quelle restano di
# competenza di GameScene).

var position: Vector2 = Vector2.ZERO
var target_position: Vector2 = Vector2.ZERO
var is_moving: bool = false
# Verso cui l'individuo è rivolto ORA (2026-09-04, richiesta utente: persistere l'orientamento nel
# salvataggio) — PRIMA viveva solo su HumanIndividualView (resa, mai salvata: le view sono
# ricreate da zero ad ogni caricamento, ripartendo da un default fisso). Spostato qui perché la
# persistenza passa SOLO da HumanIndividual (GameSaveService/GameLoadService non toccano mai le
# view) — non è più un puro dettaglio di resa: è "verso dove guarda" un individuo, un dato di
# stato legittimo (utile in futuro anche per meccaniche non visive, es. un cono di visione).
# Aggiornato da HumanIndividualMovementService.advance_movement (l'unico scrittore di position,
# stesso principio) — CONGELATO all'ultimo valore quando fermo, mai azzerato: HumanIndividualView
# lo legge direttamente per `rotation`, non ne mantiene più una copia propria.
var facing_direction: Vector2 = Vector2.RIGHT
# Coordinate macro ASSOLUTE della macrocella a cui `position` è locale (bugfix, 2026-09-02 — PRIMA
# implicito/assunto sempre "la cella centrale corrente", assunzione vera finché ogni individuo si
# spostava rigidamente col leader; rotta da Step 1/2 del piano movimento indipendente: un individuo
# lasciato indietro resta nella macrocella in cui si trovava, che può smettere di essere il centro).
# Valorizzato dal seeding iniziale (stessa cella per tutto il gruppo) e poi SOLO da GameScene quando
# la posizione di un individuo viene ri-scritta in una macrocella diversa (oggi: solo il bersaglio
# corrente, quando attraversa un bordo — vedi GameScene._attempt_macro_cell_transition). Sentinella
# (-1,-1) = non ancora valorizzato, stessa convenzione già in uso altrove nel progetto (es.
# GameData.player_macro_cell_x/y). GameScene lo usa per parentare/ri-parentare HumanIndividualView
# sotto il container della macrocella giusta (vedi LiveMacroCell.container) — mai per calcoli di
# simulazione, solo rendering.
var home_macro_coords: Vector2i = Vector2i(-1, -1)
# Percorso (2026-09-27, pathfinding step 2): waypoint intermedi (centri di microcella) verso target_position,
# calcolati da HumanIndividualMovementService con PathfindingService.find_path quando un WalkAction parte (path_pending)
# e ricalcolati dal punto in cui si è quando cambia un blocco sulla macrocella (path_block_version). Il moto resta
# rettilineo tra un punto e l'altro; l'ultimo tratto va alla posizione esatta di target_position. Valido solo finché
# target_position == path_target (un'altra azione che cambia bersaglio lo invalida). Nessuno di questi campi è salvato:
# al caricamento WalkAction.activate lo richiede di nuovo.
var path: Array[Vector2] = []
var path_target: Vector2 = Vector2.ZERO
var path_pending: bool = false
var path_active: bool = false
var path_failed: bool = false
var path_block_version: int = -1
# Arrivo prima di una barriera (2026-10-25, PathfindingService.find_path): destinazione originale della camminata il cui
# percorso è stato accorciato alla microcella libera prima (path_target è allora quella cella). WalkAction la usa per
# considerarsi arrivata lì (lavori su vallo, palizzata, cancello chiuso e loro cantieri dalla cella accanto).
var path_barrier_stop: bool = false
var path_barrier_destination: Vector2 = Vector2.ZERO
# microcelle/secondo — ridotto da 4.5 a 2.0 (richiesta utente, 2026-09-04: troppo veloce per
# leggere l'animazione delle gambe appena aggiunta a HumanIndividualView), poi ulteriormente a 1.2
# (richiesta utente, 2026-09-04: ancora troppo veloce, indipendentemente dal ritmo delle gambe —
# vedi HumanIndividualView.WALK_PHASE_SPEED, parametro deliberatamente NON accoppiato a questo).
# NON più allineato ad AnimalRules.hop_speed (boar/mouflon) come prima: se in futuro serve
# ripristinare quel confronto come riferimento di bilanciamento, va ridiscusso esplicitamente, non
# è più valido as-is.
# 10.0 (richiesta utente, 2026-09-07, ritarato dal precedente 4.8 in coppia con la ritaratura di
# SECONDS_PER_DAY_BY_SPEED — vedi GameClockController): con game_delta espresso come frazione di
# giorno di gioco, questo valore rappresenta ora DIRETTAMENTE le microcelle percorse in un giorno
# intero di cammino continuo, qualunque sia la velocità di gioco (delta=1.0 giorno → move_speed
# microcelle), non più un tarocco derivato da un microcelle/secondo reale. Scala linearmente con la
# velocità di gioco (2x=doppio, 4x=quadruplo) per costruzione.
var move_speed: float = 10.0
# Moltiplicatore di velocità dell'Action di movimento ATTUALMENTE attiva (2026-09-13, richiesta
# utente, bugfix RunAction) — letto da HumanIndividualMovementService.advance_movement insieme a
# move_speed sopra, MAI persistito (stesso trattamento di is_moving/target_position/path, vedi
# GameSaveService: un campo derivato dall'Action attiva, mai uno stato proprio dell'individuo).
# Scritto SOLO da Action.activate()/sottoclassi — default 1.0 nella classe base (ogni Action
# stazionaria o WalkAction lo ottiene gratis, stesso principio già seguito per is_moving=false),
# RunAction.activate() lo sovrascrive a RunAction.RUN_INTENSITY_MULTIPLIER: prima di questo campo
# advance_movement leggeva SOLO move_speed, quindi RunAction — pur costando 2x stamina/microcella —
# si muoveva alla IDENTICA velocità di WalkAction (bug concettuale: "correre" doveva anche accorciare
# il tempo di arrivo, non solo costare di più per la stessa andatura).
var move_speed_multiplier: float = 1.0
# Moltiplicatori di movimento del TERRENO nella microcella in cui si trova l'individuo (2026-09-19,
# richiesta utente — terra battuta 0.95 di stamina): scritti SOLO da MovementTerrainService.
# update_individual (chiamata da HumanIndividualMovementService.advance_movement, prima di
# apply_action nello stesso frame), letti da HumanIndividualMovementService (velocità) e da
# WalkAction/RunAction.get_stamina_delta (quota base del costo). MAI persistiti: derivati dalla
# posizione, come move_speed_multiplier. 1.0 = nessun effetto (microcella non in mappa, cella non
# viva).
var terrain_stamina_multiplier: float = 1.0
var terrain_speed_multiplier: float = 1.0
# Memo dell'ultima risoluzione (chiave = macrocella + microcella, versione della mappa di quella
# cella): finché entrambe non cambiano, update_individual non rilegge nulla — l'individuo cambia
# microcella ogni ~0.1 giorno di gioco, cioè ogni migliaia di frame.
var terrain_cache_key: Vector4i = Vector4i(-999999, -999999, -999999, -999999)
var terrain_cache_version: int = -1
# Memo del traino (2026-10-23, travois): se traina e versione della vegetazione della cella (-1 senza traino), così
# agganciare/sganciare il mezzo o un taglio nel bosco riaggiornano la velocità anche senza cambiare microcella.
var terrain_cache_towing: bool = false
var terrain_cache_vegetation_version: int = -1
var is_selected: bool = false

# --- Dati anagrafici — solo campi per ora, nessuna logica di riproduzione/formazione coppie ---

# Identificatore stabile assegnato UNA volta alla creazione, mai ricalcolato.
var id: int = 0
var sex: HumanTypes.Sex = HumanTypes.Sex.MALE
# Anno di nascita virtuale (calendario di gioco) — l'età si ricava sempre al volo altrove come
# get_age/get_age_years (vedi birth_day sotto), mai salvata come campo separato (evita un secondo dato da
# tenere sincronizzato ad ogni avanzamento anno).
var birth_year_virtual: int = 0
# Giorno dell'anno di nascita (0..GameData.DAYS_PER_YEAR-1, 2026-11-09): con birth_year_virtual dà il compleanno vero.
# L'età si legge SOLO da get_age/get_age_years, mai sottraendo gli anni a mano. 0 per i salvataggi precedenti.
var birth_day: int = 0
# Giorno (0..GameData.DAYS_PER_YEAR-1) in cui questo individuo morirà quest'anno, se
# HumanMortalityIndividualService.check_mortality l'ha marcato — Step 4 del piano mortalità.
# Sentinella -1 = nessuna morte programmata quest'anno (default, e valore di TUTTI gli individui
# non marcati: check_mortality non tocca mai questo campo per loro). A differenza di età/age_band
# (mai persistiti, sempre ricalcolati al volo da birth_year_virtual) questo VA persistito: è
# un'estrazione singola non ricalcolabile — ritirare il dado una seconda volta darebbe un giorno
# diverso, quindi il valore va salvato non appena estratto. Azzerato a -1 al rollover d'anno
# (nessun individuo può "morire" per un giorno dell'anno scorso) — non ancora implementato in
# questo step, arriverà insieme all'aggancio al tick giornaliero (Step 6).
var scheduled_death_day: int = -1
# Causa della morte programmata sopra — irrilevante finché scheduled_death_day resta -1 (nessuna
# morte in corso). Step 9 del piano mortalità (2026-09-05): scheduled_death_day da solo non diceva
# PERCHÉ un individuo stava morendo, serviva per distinguere OLD_AGE (HumanMortalityIndividualService)
# da MURDER (bottone di debug "Kill" — vedi GameTimeService.kill_individual_now, che non passa MAI
# da scheduled_death_day/scheduled_death_cause, uccide immediatamente). Default OLD_AGE puramente
# come placeholder innocuo (mai letto finché scheduled_death_day è -1).
var scheduled_death_cause: DeathTypes.DeathCause = DeathTypes.DeathCause.OLD_AGE
# Sentinella -1 = genitore/partner sconosciuto o non applicabile (es. un fondatore senza
# genitori nella partita, o nessun partner ancora assegnato) — stesso principio del sentinella -1
# già usato altrove nel progetto (es. Building.construction_started_day) per "non ancora valorizzato/non applicabile".
var mother_id: int = -1
var father_id: int = -1
# Nessuna logica di formazione coppie qui: solo il campo, valorizzato da un futuro service.
var partner_id: int = -1
# Id della Building residenziale (tenda o Hut) assegnata come casa di questo individuo (2026-09-12, richiesta utente),
# scritto da AssignHouseService. -1 = nessuna casa, stessa convenzione di mother_id/father_id/partner_id sopra.
var house_id: int = -1
# Step 3 del piano riproduzione (2026-09-06): valorizzato da HumanConceptionIndividualService al giorno 110,
# nessun'altra logica lo tocca in questo passo — il parto (che lo riazzererà) è un task separato,
# non ancora scritto. Default false, come ogni HumanIndividual appena creato (fondatore o figlio).
var is_pregnant: bool = false
# Tratti/padre del figlio in arrivo, PRECALCOLATI da HumanConceptionIndividualService nello stesso
# istante in cui is_pregnant diventa true (padre = partner ATTUALE della donna in quel momento,
# sicuramente vivo — zero ambiguità) — Step 2 del piano riproduzione (2026-09-06). Il motivo:
# capelli/carnagione sono ereditari (HumanIndividual.roll_inherited_hair_color/
# roll_inherited_skin_color) e richiedono i DUE genitori nel momento in cui il tiro avviene; al
# day 20 (nascita, HumanBirthIndividualService), il padre potrebbe essere morto nel frattempo — ma
# il tiro è già cristallizzato qui, quindi lo stato del padre a quel punto (vivo o morto) non ha
# alcuna importanza. Default = valore enum zero/placeholder innocuo, mai letto finché is_pregnant
# è false (stesso principio di HumanIndividual.scheduled_death_cause).
var pending_child_hair_color: HumanTypes.HairColor = HumanTypes.HairColor.BLONDE
var pending_child_skin_color: HumanTypes.SkinColor = HumanTypes.SkinColor.LIGHT
# -1 = nessuna gravidanza in corso (stessa convenzione -1 di mother_id/father_id/partner_id sopra)
# — mai letto finché is_pregnant è false. HumanBirthIndividualService lo usa come father_id del
# neonato, MAI woman.partner_id (che potrebbe essere già stato azzerato da _free_partner_if_any
# se il padre è morto tra il concepimento e la nascita).
var pending_child_father_id: int = -1
# Concepimento e parto sparsi nell'anno (2026-11-09): giorni ASSOLUTI (GameData.get_absolute_day), -1 = nessuno.
# scheduled_conception_day fissato dal tiro annuale (HumanConceptionIndividualService.run_conception), quel giorno la
# donna resta incinta e si fissa scheduled_birth_day (concepimento + GESTATION_DAYS). Iscritti in
# GameData.human_event_schedule, salvati qui.
var scheduled_conception_day: int = -1
var scheduled_birth_day: int = -1
# Id del figlio da trasportare finché non cammina da solo (richiesta utente, 2026-09-06, piano
# "trasporto neonati") — valorizzato UNA VOLTA alla nascita (HumanBirthIndividualService, stesso
# momento in cui il neonato riceve mother_id = questo individuo), MAI più scritto altrove per
# tutta la vita del figlio TRANNE dal consumatore stesso (GameScene._sync_dependent_child_position,
# chiamato ad ogni frame in cui questo individuo è il bersaglio di movimento corrente), che lo
# riporta a -1 in due casi: il figlio non si trova più (morto) o ha superato la soglia d'età
# (era_rules.min_birth_spacing_years). Deliberatamente NIENT'ALTRO scrive mai -1 qui (né la morte
# del figlio né il compleanno hanno un proprio hook dedicato) — la query di consumo si "auto-
# manutiene" da sola nell'unico punto in cui il campo viene letto, invece di richiedere due
# invalidazioni sincronizzate sparse nel codice (rischio di stato stantio se una delle due venisse
# dimenticata in futuro). -1 = nessun figlio da trasportare, stessa convenzione già in uso per
# mother_id/father_id/partner_id/pending_child_father_id sopra.
var dependent_child_id: int = -1
var name: String = ""
# Popolo e villaggio di appartenenza (2026-10-12, richiesta utente — sostituiscono source_group_ref): folk_ref
# sempre valorizzato per gli individui del player, village_ref null finché non esiste un villaggio (nasce col
# village center). Valorizzati dal chiamante che crea l'individuo (semina, nascita, visitatori, caricamento).
var folk_ref: Folk = null
var village_ref: Village = null

# Tratti d'aspetto (2026-09-04, richiesta utente) — vedi HumanTypes.HairColor/ClothingColor per il
# perché sono enum e non Color diretti qui. Assegnati UNA volta alla creazione (vedi
# assign_hair_color/assign_random_clothing sotto, stesso momento di assign_random_name) e mai più
# ricalcolati: stato che persiste per tutta la vita dell'individuo, salvato/caricato come
# sex/birth_year_virtual (vedi GameSaveService/GameLoadService). La mappatura enum->Color vera
# resta in HumanIndividualView (l'aspetto): questa classe resta puro stato, come sempre in questo
# file.
var hair_color: HumanTypes.HairColor = HumanTypes.HairColor.BROWN
var clothing_color: HumanTypes.ClothingColor = HumanTypes.ClothingColor.TAN
# Carnagione (2026-09-06) — stesso trattamento genetico di hair_color (vedi assign_skin_color
# sotto), un solo valore possibile oggi (HumanTypes.SkinColor.LIGHT) ma già persistito/ereditato
# come se non lo fosse, pronto per quando arriveranno altri valori.
var skin_color: HumanTypes.SkinColor = HumanTypes.SkinColor.LIGHT


# --- Sistema Stamina/Action/Task (2026-09-06/07, refactor Stamina, richiesta utente) ---

# Task correntemente in corso — nullable, default null (nessuna task, individuo implicitamente a
# Rest, vedi HumanIndividualActionService.apply_action). RINOMINATO da current_action: Action
# (2026-09-07, richiesta utente) — SOSTITUISCE del tutto il vecchio campo, mai affiancato: un
# individuo ora esegue sempre una SEQUENZA di step (Task, anche a un solo step, vedi set_target
# sotto), mai una singola Action isolata. Valorizzato da set_target sotto (comando esplicito del
# player) e da HumanIndividualActionService.apply_action (avanzamento automatico/completamento);
# azzerato da stop() sotto.
var current_task: Task = null

# Coda personale di Task SOSPESE (2026-09-13, richiesta utente, in preparazione al sistema di
# interrupt da stamina critica). Contiene SOLO Task con is_suspendable == true (oggi
# haul_resource/transport, vedi task_definition.gd) — una Task-bisogno (Rest/Emergency Rest,
# interrupt_priority >= 0) non finisce mai qui: sostituisce semplicemente current_task, la Task di
# lavoro interrotta va spinta in coda PRIMA di quella sostituzione (logica non ancora scritta).
# Semantica LIFO (nessun timestamp: non serve per una coda LIFO semplice) — l'ultima Task sospesa
# è la prima a riprendere quando la coda si svuota verso current_task.
#
# Solo il DATO vive qui (2026-09-13, richiesta utente, refactoring di posizione) — le due funzioni
# meccaniche che lo manipolano (push/pop) sono state spostate su TaskQueueService
# (gameplay/services/TaskQueueService.gd), stesso principio "individuo come stato puro, la logica
# vive nei service" già seguito da HumanCalculator/HumanStaminaIndividualService: mai chiamate
# direttamente qui, sempre TaskQueueService.push_suspended_task(individual, ...)/
# pop_suspended_task(individual).
var task_queue: Array[Task] = []

# Impostato a true da ThinkAction.on_complete quando un ciclo di riflessione si conclude
# (2026-09-07, richiesta utente, primo passo del futuro Daydream) — un flag "in sospeso", non un
# contatore: NESSUNA logica lo consuma/azzera ancora in questo passo (arriverà con la futura
# DepositThoughtAction, che leggerà questo flag per sapere se c'è un pensiero da depositare e lo
# rimetterà a false). Default false, mai toccato da Walk/Rest.
var pending_thought: bool = false

# Ultimo giorno di gioco (GameData.get_absolute_day) in cui HumanIndividualActionService ha valutato il
# bisogno di provviste di emergenza per questo individuo (2026-09-19, richiesta utente - freno ai
# tentativi): se non c'e' nessun magazzino con cibo la Task emergency_restock non nasce, e non si
# riprova a ogni frame ma al massimo una volta al giorno. -1 = mai valutato. Transitorio: MAI
# persistito (al caricamento riparte da -1 e si rivaluta subito).
var food_need_last_check_day: int = -1

# Fallback usato da _resolve_initial_max_stamina sotto quando la catena folk_ref ->
# folk_ref->human_rules_ref non è ancora risolvibile — stesso valore del nuovo default di
# HumanRules.base_max_stamina, deliberatamente (un fallback "onesto": nessun consumatore reale
# esiste ancora, quindi qualunque numero coerente col resto del sistema va bene).
const FALLBACK_MAX_STAMINA: float = 5000.0

# Stamina attuale e massima — entrambe inizializzate SUBITO alla creazione, allo STESSO valore
# (vedi _init/_resolve_initial_max_stamina sotto), chiamando HumanCalculator.get_max_stamina() con
# i dati anagrafici già noti su self (sex/is_pregnant/dependent_child_id) e gli HumanRules risolti
# tramite folk_ref.human_rules_ref. Nessun sistema di consumo/reset reale esiste
# ancora per current_stamina (arriverà con Walk/Rest collegati a un service esterno, step
# successivo) — questo campo parte semplicemente già pieno. max_stamina invece (2026-09-06,
# richiesta utente) viene già RICALCOLATO ogni giorno da HumanStaminaIndividualService (vedi
# human/scripts/core/HumanStaminaIndividualService.gd, agganciato a GameTimeService._on_day_
# advanced) — soluzione temporanea, vedi commento lì per il perché.
#
# TODO (limite noto, non risolto in questo passo): folk_ref/sex/birth_year_virtual — come
# OGNI altro campo anagrafico di questa classe — vengono sempre valorizzati dal CHIAMANTE DOPO
# HumanIndividual.new() (vedi HumanSeedingService/HumanBirthIndividualService, mai passati a un
# costruttore), quindi _init() qui sotto vede quasi sempre la catena ancora null e ricade sul
# fallback sopra, per ENTRAMBI i campi. Per max_stamina questo è innocuo (il ricalcolo giornaliero
# lo corregge entro al più un giorno di gioco); current_stamina invece resta al fallback finché
# nessun sistema di consumo/reset lo tocca — non ancora un problema reale, nessun consumatore
# esiste.
var current_stamina: float = 0.0
var max_stamina: float = 0.0

# --- Parametri vitali (2026-09-13, richiesta utente) ---
#
# hunger/thirst/health/happiness/loyalty — STESSO identico schema/STESSO identico trattamento di
# current_stamina/max_stamina sopra: inizializzati SUBITO in _init() allo stesso valore (il max
# risolto), ricalcolati ogni giorno da un nuovo service dedicato (HumanVitalsIndividualService, vedi
# human/scripts/core/HumanVitalsIndividualService.gd — stessa cartella di HumanStaminaIndividual
# Service/HumanCarryCapacityIndividualService, agganciato a GameTimeService._on_day_advanced insieme
# a loro), NESSUN sistema di consumo/
# recupero reale ancora per i 5 campi current_* (arriverà con un giro successivo di Task/Action,
# quando si decideranno i moltiplicatori/le formule di drain specifiche per ciascuno — stesso
# principio "dichiarazione pura per ora" già seguito da HumanRules.gd per questi 5 parametri).
#
# Un UNICO fallback generico (FALLBACK_MAX_VITAL sotto) per tutti e 5, non 5 costanti separate
# come FALLBACK_MAX_STAMINA/FALLBACK_MAX_CARRY_CAPACITY sopra: quei due fallback avevano valori
# DIVERSI perché i due default HumanRules corrispondenti (base_max_stamina=5000.0 vs
# base_carry_capacity=30.0) erano diversi fin dall'origine — qui invece tutti e 5 i nuovi
# base_max_<nome> condividono lo STESSO default (5000.0, vedi HumanRules.gd), quindi una singola
# costante basta, senza perdere il principio "fallback onesto = stesso valore del default
# HumanRules corrispondente" già stabilito per stamina/carry capacity.
const FALLBACK_MAX_VITAL: float = 5000.0

var current_thirst: float = 0.0
var max_thirst: float = 0.0
# Consumo d'acqua di oggi (HumanCalculator.get_daily_water_consumption), ricalcolato una volta al giorno da
# HumanVitalsIndividualService.recalculate_vitals e letto a ogni frame da ThirstService.apply_drain. Non salvato.
var daily_water_consumption: float = 0.0
# Bere (ThirstService, non salvati): dopo una ricerca della riva fallita si riprova solo quando current_thirst scende
# sotto questo valore (INF = nessun rinvio); ultima microcella controllata dal sorso al passaggio.
var thirst_retry_below: float = INF
var thirst_last_microcell: Vector2i = Vector2i(-1, -1)
# Nella fascia vicino all'acqua all'ultima microcella controllata (ThirstService.try_sip): niente calo. Non salvato, si
# ricalcola al primo controllo dopo il caricamento.
var thirst_in_water_band: bool = false
# Acqua nell'otre in cintura (2026-10-30, ThirstService): riempita alla riva, bevuta sotto la soglia del sorso. Se l'otre
# non c'è più (posato, rotto) si azzera al primo controllo. Persistito.
var waterskin_water: float = 0.0
# Avviso "sta morendo di sete" già mostrato per questo episodio a zero; azzerato alla prima bevuta. Persistito.
var thirst_zero_alerted: bool = false
var current_health: float = 0.0
var max_health: float = 0.0
# Condizioni di salute in corso (2026-10-25, HealthConditionService — malattie e ferite): lista di {"id" di
# HealthConditionRules, "days" che restano} (il giocatore non vede i giorni). Salvate con la partita.
var health_conditions: Array[Dictionary] = []
# Ferite gravi (2026-12-07, passo 2b.4 — BandFightService.tick_critical): da quando (giorno assoluto) è sotto il 20% con la
# ferita da battaglia senza medicarla; -1 = no. Dopo un giorno muore. Salvato.
var critical_wound_since: float = -1.0
# Postumi permanenti (2026-10-26, HealthConditionService — frattura mal saldata): salute massima persa per sempre, tolta
# ogni giorno in HumanVitalsIndividualService.recalculate_vitals. Salvata.
var permanent_max_health_loss: float = 0.0
# Contagio (2026-10-25, ContagionService): malattie in incubazione {"id", "days", "source_id"} — invisibili al giocatore,
# fuori da health_conditions — e immunità {id condizione: giorno assoluto di scadenza, -1 = per sempre}. Salvate.
var incubating_conditions: Array[Dictionary] = []
var immunities: Dictionary = {}
var current_happiness: float = 0.0
var max_happiness: float = 0.0
var current_loyalty: float = 0.0
var max_loyalty: float = 0.0
# Arrivo da fuori (2026-12-12, CohesionDepartureService): giorno assoluto in cui la famiglia di visitatori è stata accolta,
# -1 = nato qui o all'inizio della partita (anche chi è arrivato nei salvataggi precedenti). Salvato.
var arrived_day: int = -1
# Faith (2026-10-02, richiesta utente): stesso schema di loyalty, ma current_faith nasce a 0, non al massimo.
var current_faith: float = 0.0
var max_faith: float = 0.0

# --- Capacità di trasporto (2026-09-08, richiesta utente) ---
#
# Stesso fallback/schema di FALLBACK_MAX_STAMINA sopra — usato da _resolve_initial_max_carry_
# capacity sotto quando la catena folk_ref->human_rules_ref non è ancora
# risolvibile alla creazione. Stesso valore del nuovo default di HumanRules.base_carry_capacity,
# deliberatamente (un fallback "onesto", stesso principio di FALLBACK_MAX_STAMINA).
const FALLBACK_MAX_CARRY_CAPACITY: float = 30.0

# Fallback della saccoccia del cibo (2026-09-19) - stesso valore del default di
# HumanRules.base_food_space, stesso principio "fallback onesto" di FALLBACK_MAX_CARRY_CAPACITY.
const FALLBACK_MAX_FOOD_SPACE: float = 30.0

# Fallback della riserva corporea (2026-09-19) - stesso valore del default di
# HumanRules.base_body_calories, stesso principio "fallback onesto" di FALLBACK_MAX_FOOD_SPACE.
const FALLBACK_MAX_BODY_CALORIES: float = 200.0

# Ricalcolato ogni giorno da HumanCarryCapacityIndividualService (agganciato a GameTimeService.
# _on_day_advanced) — stesso identico pattern di max_stamina sopra, vedi quel commento per il
# perché è un ricalcolo periodico e non event-driven.
var max_carry_capacity: float = 0.0

# Saccoccia del cibo (2026-09-19, richiesta utente): SPAZIO e CALORIE, non piu' un parametro vitale.
#   - food_space_capacity (ex max_food_space): spazio massimo, ricalcolato da
#     HumanCarryCapacityIndividualService (creazione, ingresso in scena, ogni giorno) con
#     HumanCalculator.get_max_food_space, MAI persistito.
#   - food_space_used (ex current_food_space): spazio occupato dal contenuto, persistito.
#   - food_calories_held: calorie del contenuto, persistite come food_space_used.
# Alla creazione la saccoccia parte piena di frutta (HumanFoodPouchService.fill_with_fruit). Nessun
# consumo in questo passo.
var food_space_capacity: float = 0.0
var food_space_used: float = 0.0
var food_calories_held: float = 0.0
# Transitorio, mai persistito: false finche' la capacita' non e' stata calcolata da HumanRules reali
# (l'_init non le conosce) - vedi HumanFoodPouchService.on_capacity_recalculated. GameLoadService lo
# mette a true se il salvataggio contiene il contenuto.
var food_pouch_resolved: bool = false

# Riserva corporea (2026-09-19, richiesta utente): calorie del corpo, intaccate dal consumo
# giornaliero solo per la parte che le provviste non coprono (HumanVitalsIndividualService.
# apply_daily_calorie_consumption). Per ora SOLO consumo: nessun recupero, nessuna UI, nessuna penalita'
# o morte a 0.
#   - body_calories: calorie attuali, persistite. Alla creazione partono al pieno (fallback
#     FALLBACK_MAX_BODY_CALORIES, poi ricalcolate al valore vero, vedi body_calories_resolved).
#   - body_calories_capacity: massimo (HumanCalculator.get_max_body_calories), ricalcolato da
#     HumanCarryCapacityIndividualService insieme alla capacita' delle provviste, MAI persistito.
#   - body_calories_resolved: transitorio, stessa logica di food_pouch_resolved: false finche' il
#     massimo non e' stato calcolato da HumanRules reali (l'_init non le conosce); la PRIMA volta
#     la riserva viene riportata al pieno vero, da allora in poi solo clamp verso il basso.
#     GameLoadService lo mette a true se il salvataggio contiene body_calories.
var body_calories: float = FALLBACK_MAX_BODY_CALORIES
var body_calories_capacity: float = FALLBACK_MAX_BODY_CALORIES
var body_calories_resolved: bool = false
# true dal giorno in cui la riserva corporea comincia a essere intaccata (provviste esaurite) finche' il
# consumo dalla riserva continua (2026-09-19, richiesta utente): serve a generare l'avviso UNA sola volta
# per inizio di consumo, vedi HumanVitalsIndividualService.apply_daily_calorie_consumption. Persistito, cosi'
# un caricamento a meta' consumo non ripete l'avviso.
var body_reserve_in_use: bool = false
# Giorni consecutivi in stato di "fame" (2026-09-19, richiesta utente): un individuo che consuma calorie
# conta i giorni con body_calories a 0; un INFANT (che non consuma) conta i giorni senza nessun adulto
# che lo porta (nessun individuo con dependent_child_id uguale al suo id). Si azzera il giorno in cui la
# condizione cessa. A GameTimeService.STARVATION_DAYS muore con causa DeathCause.STARVATION. Persistito.
var starvation_days: int = 0
# Giudizio del capo (2026-12-12, ChiefJudgmentService): contatori dell'anno in corso e di quello chiuso (fame, senza casa,
# familiari persi) e ultimo giudizio dato (voto, parametri personali, fiducia prima/dopo). Salvati.
var judgment_counters: Dictionary = {}
var judgment_closed: Dictionary = {}
var last_judgment: Dictionary = {}
# Tempo passato con l'acqua nel corpo a zero, in giorni di gioco (2026-10-31, sete): cresce fotogramma per fotogramma
# (ThirstService.apply_drain), si azzera appena si beve. A ThirstService.DEHYDRATION_DAYS muore subito, causa
# DeathCause.DEHYDRATION. Persistito.
var dehydration_elapsed: float = 0.0
# Fascia d'eta' (HumanTypes.AgeBand come int) usata all'ULTIMO ricalcolo di max_stamina; -1 = non ancora nota.
# Transitorio, NON persistito (2026-09-19, richiesta utente): serve a HumanStaminaIndividualService per
# riconoscere il cambio di fascia e alzare current_stamina in proporzione al nuovo massimo. Dopo un
# caricamento riparte da -1 e viene rivalorizzato al primo ricalcolo (ingresso in scena), senza effetti.
var stamina_age_band: int = -1

# Zaino MULTI-RISORSA (2026-09-20, richiesta utente — sostituisce i tre campi mono-risorsa
# carried_resource_name/carried_quantity/carried_decay_fraction): STESSO modello di
# Building.stored_resources, nome risorsa (SecondaryResourceRules.secondary_resource_name) ->
# {"quantity": int, "decay_fraction": float}. Vuoto = non sta trasportando nulla. Al massimo
# MAX_CARRIED_VARIETIES varietà diverse contemporaneamente: la quinta non entra (add_carried_resource
# ritorna 0). Invarianti: nessuna entry con quantity <= 0 (remove_carried_resource/
# discard_carried_resource_entry la cancellano); decay_fraction 0.0->1.0 PER VARIETÀ, avanzata di
# 1/day_durability al giorno da ResourceDecayService.advance_individual_decay (a 1.0 quella varietà
# deperisce del tutto e la entry sparisce), fusa con media pesata sulla quantità quando arriva altra
# merce della stessa risorsa (vedi add_carried_resource, stessa formula di BuildingStorageService.
# store). Spazio occupato = somma di quantity × SecondaryResourceRules.space_per_unit: calcolato al
# volo da get_carried_space() (mai cachato, mai un campo ridondante su questa classe).
const MAX_CARRIED_VARIETIES: int = 4
var carried_resources: Dictionary = {}

# Corpo in spalla (2026-10-04, cumulo sepolcrale passo 2 — stato "porta il corpo X"): individual_id del record
# DEAD_BODY in game_data.expired_objects, -1 = nessuno. NON occupa lo zaino (get_carried_space resta quello delle
# risorse), ma il cammino costa come a pieno carico (get_walk_load_space). Scritto solo da BodyBurialService.
# PERSISTITO (GameSaveService/GameLoadService, -1 per i save precedenti).
var carried_body_id: int = -1

# Cintura degli attrezzi (2026-09-25, richiesta utente — sostituisce il vecchio campo
# equipped_tool_count, sempre 0): HumanRules.tool_slot_count posti (5 dal 2026-09-27, prima 4), ciascuno "" (vuoto) oppure il
# nome di una risorsa attrezzo (SecondaryResourceRules.tool_categories non vuoto). Dimensionata da
# _ensure_tool_slots. PERSISTITA (GameSaveService/GameLoadService, default vuoto per i save vecchi).
# Un attrezzo in cintura NON occupa spazio nello zaino: il suo costo è il bonus di capacità perso
# (HumanRules.carry_bonus_per_empty_tool_slot per slot vuoto, vedi HumanCalculator.
# get_max_carry_capacity) e WalkAction/RunAction.STAMINA_DRAIN_PER_TOOL per microcella. Spostamenti
# zaino <-> cintura SOLO da equip_tool_from_backpack/unequip_tool_to_backpack. Usi residui per slot in
# equipped_tool_uses (sotto, 2026-09-26).
const DEFAULT_TOOL_SLOT_COUNT: int = 5
var equipped_tools: Array[String] = []
# Usi residui dell'attrezzo in ciascuno slot (2026-09-26, richiesta utente — attrezzi come istanze,
# step 2): array PARALLELO a equipped_tools, stesso indice, stessa lunghezza (riallineati insieme da
# _ensure_tool_slots). Per uno slot vuoto vale 0 e non significa nulla; per uno slot pieno è l'istanza
# dell'attrezzo ridotta ai soli usi (vedi get_equipped_tool_instance). Scritto SOLO dalle funzioni che
# scrivono equipped_tools. PERSISTITO (GameSaveService/GameLoadService, default usi pieni per i save
# vecchi). Calano di uno a ogni ciclo di produzione in cui l'attrezzo serve (step 3, vedi
# consume_equipped_tool_use): a 0 l'attrezzo si rompe e lo slot si svuota.
var equipped_tool_uses: Array[int] = []

# Slot del vestiario (2026-10-11, richiesta utente — vestiti, scarpe, monili, sul modello della cintura degli attrezzi).
# Posti FISSI e tipizzati, indicizzati da ApparelSlot: ciascuno accetta solo i capi (categoria APPAREL) del suo
# SecondaryResourceRules.apparel_kind (APPAREL_SLOT_KIND). Due array paralleli come la cintura, ma qui l'istanza
# (ToolInstance) resta INTERA, con i suoi due stati indipendenti: il consumo (remaining_uses, GIORNI indossato: ne cala
# uno al giorno, a 0 il capo sparisce — consume_apparel_day) e il deperimento da riposto (decay_fraction), congelato
# finché il capo è addosso e ripreso da lì quando torna nello zaino o in un magazzino. Indipendenti dalla cintura:
# nessun effetto su capacità di trasporto o stamina. Gli effetti del vestiario (salute, felicità, ...) arriveranno
# dopo. Scritti SOLO da _set_apparel_slot. PERSISTITI (GameSaveService/GameLoadService, vuoti per i save vecchi).
# HEAD (copricapo) aggiunto in fondo: gli slot si salvano per indice, non riordinare.
enum ApparelSlot { BODY, FEET, NECK, WRIST_LEFT, WRIST_RIGHT, HEAD }
const APPAREL_SLOT_KIND := {
	ApparelSlot.BODY: SecondaryResourceTypes.ApparelKind.BODY,
	ApparelSlot.FEET: SecondaryResourceTypes.ApparelKind.FEET,
	ApparelSlot.NECK: SecondaryResourceTypes.ApparelKind.NECK,
	ApparelSlot.WRIST_LEFT: SecondaryResourceTypes.ApparelKind.WRIST,
	ApparelSlot.WRIST_RIGHT: SecondaryResourceTypes.ApparelKind.WRIST,
	ApparelSlot.HEAD: SecondaryResourceTypes.ApparelKind.HEAD,
}
# Capi nuovi con cui parte un pipottino della partita iniziale (HumanSeedingService) o di una famiglia in arrivo
# (VisitorService), ApparelSlot -> nome risorsa (equip_starting_apparel). I nati non ne ricevono.
const STARTING_APPAREL := {
	ApparelSlot.BODY: "fur_dress",
	ApparelSlot.HEAD: "fur_cap",
}
var equipped_apparel: Array[String] = []
var equipped_apparel_instances: Array[Dictionary] = []
# Mezzo da traino (2026-10-23, richiesta utente — travois): nome della risorsa trainata ("" = nessuna) e la sua istanza
# (ToolInstance, usi residui). Non sta in cintura né nello zaino: aggiunge il suo carry_capacity_bonus alla capacità
# (HumanCarryCapacityIndividualService) e si disegna dietro al pipottino. Scritti SOLO da attach_towed/detach_towed/
# consume_towed_use. PERSISTITI (GameSaveService/GameLoadService, vuoti per i save vecchi).
# Morte con il mezzo agganciato (2026-10-23, deciso con l'utente, per ora): il mezzo si perde con il pipottino, nessuno lo
# lascia a terra né lo riporta. Da rivedere quando gli oggetti del morto resteranno accanto al corpo.
var towed_resource: String = ""
var towed_instance: Dictionary = {}
# "Slot" del mezzo da traino per RetrieveAction.equip_slot_index / UnloadAction.unequip_slot_index (prendi e riponi): fuori
# dal campo della cintura e del vestiario, così le due azioni lo riconoscono. Salvato come numero: non cambiarlo.
const TOWED_SLOT: int = 100
# Ultimo avviso del controllo attrezzi (ToolGateService, 2026-09-25): testo già tradotto, mostrato nel
# pannello individuo; "" = nessun avviso. Scritto da GameScene quando un'assegnazione viene rifiutata
# per mancanza di attrezzi, azzerato alla prima assegnazione che lo supera. Transitorio, non salvato.
# Stesso canale per l'avviso di rottura di un attrezzo (2026-09-26, step 3 — scritto da ProduceAction).
#
# Durata del messaggio (2026-10-05, richiesta utente — regola unica per tutti i messaggi del pannello dell'abitante):
# ogni scrittura passa da questo setter, che fa ripartire il conto e scioglie il legame con una task. Di base il
# messaggio scade PANEL_MESSAGE_DURATION_DAYS giorni di gioco dopo essere comparso (task rifiutata, fallita o chiusa);
# un avviso dato al comando su una task che parte lo stesso si lega invece a quella task (bind_panel_message_to_task) e
# resta finché la task è in corso o in coda. La scadenza la applica GameScene._expire_panel_messages, con l'orologio di
# gioco della scena (panel_message_shown_at = -1: conto non ancora partito). Gli stati ancora veri (attesa di attrezzo o
# di materiale) non passano da qui.
const PANEL_MESSAGE_DURATION_DAYS: float = 0.25
var tool_gate_warning: String = "":
	set(value):
		tool_gate_warning = value
		panel_message_task = null
		panel_message_shown_at = -1.0
var panel_message_task: Task = null
var panel_message_shown_at: float = -1.0
# Lista dei lavori saltata una volta (2026-10-07, richiesta utente): acceso da GameScene quando il giocatore annulla con
# H la task corrente (solo con l'idea dell'assegnazione), così il pipottino non riprende subito il lavoro appena lasciato.
# Spento da resolve_idle_individual al primo controllo della lista (saltato), o prima se il pipottino riceve una task
# (assign_task non di bisogno) o ne riprende una dalla coda personale. Mai salvato.
var skip_job_board_once: bool = false
# Attrezzi in prestito (2026-10-11, ordini della coda): presi in deposito per un lavoro (GameScene.
# _start_zone_order_tool_fetch), [{"tool_name", "building_id"}]. Con la regola "Riponi gli attrezzi presi per un lavoro"
# vengono riposti appena l'individuo è libero (ToolFetchService.return_borrowed_tools). Quelli già suoi o messi dal giocatore
# non ci sono mai. Salvato da GameSaveService ("borrowed_tools").
var borrowed_tools: Array = []
# Arrivato al punto di assegnazione con "Cerca lavoro" (2026-10-09, WaitAtPointAction.on_complete): al prossimo
# resolve_idle_individual prende il lavoro dalla lista (o va allo svago), senza ripartire con un'altra "Cerca lavoro".
# Letto e spento all'inizio di resolve_idle_individual (un bisogno che arriva prima lo fa perdere). Mai salvato.
var job_seek_arrived: bool = false
# Stesso lavoro di fila (2026-11-30, richiesta utente — JobBoardService.SAME_KIND_CHAIN_ENABLED): tipo di lista
# (JobBoardService.priority_kind) dell'ultimo lavoro preso dalla lista, "" = nessuno. Scritto da JobBoardService.take_job,
# spento dal primo tentativo di catena che non trova niente. Mai salvato: dopo un caricamento si riparte dal cerchio.
var last_job_kind: String = ""
# Idea nata da un evento (2026-11-14, InspirationService — chiacchierata, lezione): al prossimo resolve_idle_individual
# parte un daydream, dopo i bisogni e prima di coda, attrezzi, lista dei lavori e svago. Letto e spento lì come
# job_seek_arrived (un bisogno che arriva prima la fa perdere). Mai salvato.
var inspired: bool = false


# Lega il messaggio attuale a `task` (avviso al comando su una task che parte lo stesso): sparisce quando la task non è
# più in corso né in coda, invece che dopo PANEL_MESSAGE_DURATION_DAYS.
func bind_panel_message_to_task(task: Task) -> void:
	panel_message_task = task


# Toglie il messaggio se è scaduto (`now_days` = orologio di gioco in giorni). true se lo ha tolto.
func expire_panel_message(now_days: float) -> bool:
	if tool_gate_warning == "":
		return false
	if panel_message_task != null:
		var running := current_task == panel_message_task and not panel_message_task.is_finished()
		if running or task_queue.has(panel_message_task):
			return false
		tool_gate_warning = ""
		return true
	if panel_message_shown_at < 0.0:
		panel_message_shown_at = now_days
		return false
	if now_days - panel_message_shown_at < PANEL_MESSAGE_DURATION_DAYS:
		return false
	tool_gate_warning = ""
	return true
# Numero di attrezzi in cintura — RICAVATO da equipped_tools, non più un campo a sé. Stessi lettori
# di prima: HumanCalculator.get_max_carry_capacity (bonus per slot vuoto) e WalkAction/RunAction
# (stamina per attrezzo).
var equipped_tool_count: int:
	get:
		var count: int = 0
		for tool_name in equipped_tools:
			if tool_name != "":
				count += 1
		return count

# --- Skill (2026-09-13, richiesta utente) ---
#
# leadership/builder/management/transporter/gathering/cognition — 6 valori 0.0 di default, range
# CONCETTUALE 0-1000 (nessun clamp scritto qui: nessuna crescita/uso esiste ancora, quindi non c'è
# oggi alcun modo di superare 1000 da rispettare). A differenza dei parametri vitali sopra (stamina/
# hunger/thirst/health/happiness/loyalty), NESSUNA formula base×moltiplicatore/HumanRules dietro
# questi campi — non esiste un "massimo" da risolvere alla creazione, quindi nessun _resolve_
# initial_skill_* e nessuna riga aggiunta a _init() sotto: il default di dichiarazione (0.0) basta
# da solo, sia per la semina iniziale (HumanSeedingService) sia per un neonato
# (HumanBirthIndividualService) — nessuna distinzione fra i due casi, nessuna ereditarietà dai
# genitori (arriverà in un giro successivo). Solo il dato dichiarato/persistito in questo passo:
# nessuna crescita da Task completate, nessuna influenza sull'efficacia delle azioni.
# Tetto unico delle skill, uguale alla scala delle formule degli effetti (2026-10-10): la crescita
# (TaskCompletionEffectService, Leadership in CoordinatorService) si ferma qui; le barre del pannello dell'individuo vanno
# fino a qui.
const SKILL_MAX: float = 1000.0
var skill_leadership: float = 0.0
var skill_builder: float = 0.0
var skill_management: float = 0.0
var skill_transporter: float = 0.0
var skill_gathering: float = 0.0
var skill_cognition: float = 0.0
# hunting (2026-09-13, richiesta utente — 7ma skill, aggiunta dopo le prime 6) — STESSO identico
# trattamento/STESSO default 0.0 delle altre 6 sopra, nessuna eccezione.
var skill_hunting: float = 0.0
# crafting (2026-09-24, richiesta utente — 8a skill, produzione presso le workstation): stesso
# trattamento/default delle altre. Cresce al completamento della Produce Task (task_completion_
# effects.tres); dal 2026-09-27 accelera produzione e macellazione (SkillEffectService, chiavi "produce"/"butcher").
var skill_crafting: float = 0.0
# ritual (2026-10-02, richiesta utente — 9a skill, riti presso gli edifici religiosi): stesso trattamento/default
# delle altre. Nessuna azione la usa né la fa crescere ancora (arriverà con la task Rito).
var skill_ritual: float = 0.0
# social (2026-10-13, richiesta utente — 10a skill, socialità): stesso trattamento/default delle altre, inclusa
# nella semina iniziale (dote innata, non esclusa come ritual). Nessuna azione la usa né la fa crescere ancora
# (arriverà con la task talk; poi feste e riunioni).
var skill_social: float = 0.0
# medicine (2026-10-25, richiesta utente — 11a skill, guaritore): stesso trattamento/default delle altre, inclusa nella
# semina iniziale. Cresce somministrando rimedi (task heal) e producendo alla capanna del guaritore
# (BuildingRules.production_skill); accelera solo i tempi, mai l'effetto del rimedio.
var skill_medicine: float = 0.0
# fishing (2026-10-31, richiesta utente — 12a skill, pesca con la lenza): stesso trattamento/default delle altre, inclusa
# nella semina iniziale. Cresce a ogni sessione di pesca completata (task_completion_effects.tres); alza la probabilità di
# presa (SkillEffectService, chiave "fish"), come la caccia alza quella di colpire.
var skill_fishing: float = 0.0
# farming (2026-11-15, richiesta utente — 13a skill, agricoltura): stesso trattamento/default delle altre, inclusa nella
# semina iniziale e ereditata alle nascite.
# Crescerà con la Semina e la Mietitura (orto delle prove e campi, CultivationService).
var skill_farming: float = 0.0
# husbandry (2026-11-16, richiesta utente — 14a skill, allevamento): stesso trattamento/default delle altre, inclusa nella
# semina iniziale e ereditata alle nascite. Crescerà con i lavori della riga "Allevamento" (trasferimento degli animali
# domestici, poi uova, lettiera...), accelerandone i tempi come le altre skill.
var skill_husbandry: float = 0.0
# military (2026-12-04, richiesta utente — 15a skill, filone militare): stesso trattamento/default delle altre, compare con
# l'idea Difesa del villaggio (SKILL_REQUIRED_IDEAS) come la scheda 🛡️; ereditata alle nascite. Nessuna azione la usa
# né la fa crescere ancora (arriverà con la reazione alle razzie).
var skill_military: float = 0.0


# Nomi di TUTTE le property skill_* dell'istanza, raccolti via reflection (2026-09-13, richiesta
# utente — seeding/nascita NON devono hardcodare il conteggio/i nomi delle skill: un'ottava skill
# futura viene inclusa automaticamente da qui, senza dover toccare HumanSeedingService/
# HumanBirthIndividualService). get_property_list() è lo strumento nativo di Godot per
# l'introspezione delle property di uno script; PROPERTY_USAGE_SCRIPT_VARIABLE seleziona solo le
# `var` dichiarate in GDScript (esclude eventuali property native ereditate da Object/RefCounted
# che iniziassero per caso con lo stesso prefisso — nessuna oggi, ma la guardia resta corretta a
# prescindere). Usato insieme a Object.get(name)/Object.set(name, value) dai due chiamanti, mai
# un dizionario/array cachato qui: la lista va ricalcolata ad ogni uso perché è la stessa identica
# introspezione ad "auto-aggiornarsi" quando un domani si aggiungerà un ottavo campo skill_*.
# Skill che compaiono solo dopo un'idea (2026-11-16, richiesta utente): finché il popolo non ha l'idea la riga è nascosta
# (pannello della persona, statistiche) e la skill resta fuori dalla distribuzione iniziale dei punti
# (HumanSeedingService.seed_random_skills). La skill esiste sempre, salvata e ereditata come le altre.
const SKILL_REQUIRED_IDEAS := {
	"skill_farming": "plant_domestication",
	# Dal 2026-11-16 con la tettoia delle gabbie (mangiatoie sotto Allevamento), non più con l'idea Allevamento.
	"skill_husbandry": "animal_domestication",
	"skill_medicine": "herbal_medicine",
	"skill_military": "village_defense",
}


# true se la skill `skill_name` ("skill_farming") è già comparsa per `folk` (null = nessuna idea).
static func is_skill_discovered(skill_name: String, folk: Folk) -> bool:
	var idea := String(SKILL_REQUIRED_IDEAS.get(skill_name, ""))
	return idea == "" or (folk != null and folk.completed_ideas.has(idea))


func get_skill_property_names() -> Array[String]:
	var names: Array[String] = []
	for property in get_property_list():
		var property_name: String = property["name"]
		if property_name.begins_with("skill_") and property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			names.append(property_name)
	return names


func _init() -> void:
	var initial_stamina := _resolve_initial_max_stamina()
	current_stamina = initial_stamina
	max_stamina = initial_stamina
	max_carry_capacity = _resolve_initial_max_carry_capacity()
	food_space_capacity = _resolve_initial_food_space_capacity()
	HumanFoodPouchService.fill_with_fruit(self)
	var initial_thirst := _resolve_initial_max_thirst()
	current_thirst = initial_thirst
	max_thirst = initial_thirst
	var initial_health := _resolve_initial_max_health()
	current_health = initial_health
	max_health = initial_health
	var initial_happiness := _resolve_initial_max_happiness()
	current_happiness = initial_happiness
	max_happiness = initial_happiness
	# Lealtà da 0 (2026-10-26, richiesta utente): si costruisce dal battesimo del villaggio (VillageService.is_loyalty_active);
	# chi arriva da fuori parte sempre da 0, i neonati dalla media dei genitori (HumanBirthIndividualService).
	current_loyalty = 0.0
	max_loyalty = _resolve_initial_max_loyalty()
	current_faith = 0.0
	max_faith = _resolve_initial_max_faith()


# Vedi il TODO sul campo current_stamina sopra per i limiti di questa risoluzione "al volo".
# age_band: nessun riferimento a GameData esiste su questa classe (per design — vedi commento di
# testa al file, "stato puro"), quindi l'età vera (che richiede current_year) non è calcolabile da
# qui in nessun momento, non solo ora — FERTILE_ADULT è usato come default deliberato (non un
# valore a caso): è la fascia "di riferimento" con moltiplicatore 1.0 sia per età che per sesso
# nella maggior parte dei HumanRules, lo stesso principio già dichiarato per
# HumanRules.stamina_multiplier_by_age. era_rules passato null: rilevante solo per il ramo
# has_dependent_child di get_max_stamina, che quindi qui non applica mai quel moltiplicatore
# (comunque quasi sempre false a questo punto, vedi TODO sopra).
func _resolve_initial_max_stamina() -> float:
	var human_rules: HumanRules = null
	if folk_ref != null:
		human_rules = folk_ref.human_rules_ref
	if human_rules == null:
		return FALLBACK_MAX_STAMINA
	return HumanCalculator.get_max_stamina(
		human_rules, HumanTypes.AgeBand.FERTILE_ADULT, sex, is_pregnant, dependent_child_id != -1, null
	)


# Stessa risoluzione "al volo" di _resolve_initial_max_stamina sopra, stessi identici limiti/
# motivazione (vedi il TODO su current_stamina sopra) — FERTILE_ADULT come default per lo stesso
# motivo (fascia di riferimento, moltiplicatore 1.0 sia per età che per sesso).
func _resolve_initial_max_carry_capacity() -> float:
	var human_rules: HumanRules = null
	if folk_ref != null:
		human_rules = folk_ref.human_rules_ref
	if human_rules == null:
		return FALLBACK_MAX_CARRY_CAPACITY
	return HumanCalculator.get_max_carry_capacity(human_rules, HumanTypes.AgeBand.FERTILE_ADULT, sex, equipped_tool_count, 1.0, equipped_tools)


# 5 risoluzioni "al volo" per i nuovi parametri vitali (2026-09-13) — STESSO identico
# pattern/STESSI identici limiti di _resolve_initial_max_stamina/_resolve_initial_max_carry_
# capacity sopra (vedi quei commenti per il TODO su folk_ref quasi sempre null a questo
# punto): FERTILE_ADULT come default deliberato (fascia di riferimento, moltiplicatore 1.0 per
# ogni asse su tutti e 5 i nuovi parametri, vedi HumanRules.gd). Cinque funzioni separate, non una
# generica parametrizzata su un Callable — stessa scelta stilistica già fatta qui per stamina/carry
# capacity (mai unificate in un helper condiviso), nessun nuovo pattern di indirizione introdotto.
func _resolve_initial_food_space_capacity() -> float:
	var human_rules: HumanRules = null
	if folk_ref != null:
		human_rules = folk_ref.human_rules_ref
	if human_rules == null:
		return FALLBACK_MAX_FOOD_SPACE
	return HumanCalculator.get_max_food_space(human_rules, HumanTypes.AgeBand.FERTILE_ADULT, sex)


func _resolve_initial_max_thirst() -> float:
	var human_rules: HumanRules = null
	if folk_ref != null:
		human_rules = folk_ref.human_rules_ref
	if human_rules == null:
		return FALLBACK_MAX_VITAL
	return HumanCalculator.get_max_thirst(human_rules, HumanTypes.AgeBand.FERTILE_ADULT, sex)


func _resolve_initial_max_health() -> float:
	var human_rules: HumanRules = null
	if folk_ref != null:
		human_rules = folk_ref.human_rules_ref
	if human_rules == null:
		return FALLBACK_MAX_VITAL
	return HumanCalculator.get_max_health(human_rules, HumanTypes.AgeBand.FERTILE_ADULT, sex)


func _resolve_initial_max_happiness() -> float:
	var human_rules: HumanRules = null
	if folk_ref != null:
		human_rules = folk_ref.human_rules_ref
	if human_rules == null:
		return FALLBACK_MAX_VITAL
	return HumanCalculator.get_max_happiness(human_rules, HumanTypes.AgeBand.FERTILE_ADULT, sex)


# Loyalty verso chi/cosa non è ancora definito concettualmente — vedi HumanRules.base_max_loyalty
# per lo stesso avvertimento.
func _resolve_initial_max_loyalty() -> float:
	var human_rules: HumanRules = null
	if folk_ref != null:
		human_rules = folk_ref.human_rules_ref
	if human_rules == null:
		return FALLBACK_MAX_VITAL
	return HumanCalculator.get_max_loyalty(human_rules, HumanTypes.AgeBand.FERTILE_ADULT, sex)


func _resolve_initial_max_faith() -> float:
	var human_rules: HumanRules = null
	if folk_ref != null:
		human_rules = folk_ref.human_rules_ref
	if human_rules == null:
		return FALLBACK_MAX_VITAL
	return HumanCalculator.get_max_faith(human_rules, HumanTypes.AgeBand.FERTILE_ADULT, sex)


# Liste nomi come semplice testo (un nome per riga), non .tres — pensate per crescere a
# centinaia di voci, molto più comode da editare/versionare come file di testo puro che come
# Array in un Inspector Godot. Nessuna cultura/Folk specifica per ora (il concetto non esiste
# ancora) — un'unica coppia di liste condivisa da tutti.
const MALE_NAMES_PATH := "res://human/data/names/male_names.txt"
const FEMALE_NAMES_PATH := "res://human/data/names/female_names.txt"


# Assegna un nome casuale dalla lista corrispondente a sex — chiamata dal codice che crea
# l'individuo (non automatica in un _init(), stesso principio di prima: il chiamante decide
# quando invocarla). Rilegge il file da disco ad ogni chiamata, deliberatamente senza cache: non
# esiste ancora nessun caso d'uso che la invochi ripetutamente (oggi non è nemmeno collegata a
# nulla) — se in futuro servisse per generare tanti individui in blocco (es. popolare un intero
# villaggio), a quel punto varrà la pena introdurre una cache condivisa, non prima. randi() non
# seeded deliberatamente: a differenza di ResourcePositionService (che deve restare riproducibile
# per i save), la scelta del nome non ha alcun requisito di determinismo.
#
# excluded_names (richiesta utente, 2026-09-02, default vuoto = comportamento invariato di prima):
# nomi da NON pescare — usato da HumanSeedingService per garantire nomi tutti diversi dentro una
# FAMILY. Se l'esclusione svuota il pool (nomi finiti), ripiega sul pool intero invece di lasciare
# l'individuo senza nome: meglio un nome ripetuto per davvero esaurita la lista che nessun nome.
func assign_random_name(excluded_names: Array[String] = []) -> void:
	var path := FEMALE_NAMES_PATH if sex == HumanTypes.Sex.FEMALE else MALE_NAMES_PATH
	var pool := load_name_pool(path)
	if pool.is_empty():
		return
	var available := pool.filter(func(candidate: String) -> bool: return not excluded_names.has(candidate))
	if available.is_empty():
		available = pool
	name = available[randi() % available.size()]


# Probabilità di ereditarietà del colore capelli (2026-09-04, richiesta utente) — vedi
# assign_hair_color sotto. Discusso esplicitamente con l'utente: nessuna base biologica "corretta"
# da rispettare (l'ereditarietà reale è poligenica/ricombinante, non un sorteggio a percentuale fissa
# tra il fenotipo di un genitore o dell'altro) — 40/40 resta comunque una scelta di game-feel
# ragionevole (80% di somiglianza a un genitore, alta ereditabilità plausibile per questo tratto),
# il restante 20% pesca dal pool intero (vedi sotto) per evitare famiglie clonate all'infinito. Il
# terzo caso ("colore a caso") NON è escluso dai due genitori — può ripescare per coincidenza lo
# stesso colore di uno di loro, esattamente come richiesto ("un colore a caso, quindi compreso
# anche madre e padre").
const HAIR_INHERITANCE_MOTHER_CHANCE: float = 0.4
const HAIR_INHERITANCE_FATHER_CHANCE: float = 0.4


# hair_color GENETICO (2026-09-04, richiesta utente) — a differenza di assign_random_clothing
# sotto (sempre puro random, i vestiti non si ereditano), questo pesca dal colore di un genitore
# con le probabilità sopra SE ENTRAMBI sono passati, altrimenti ripiega sul pool intero come prima
# (caso dei fondatori senza genitori: adulti indipendenti di HumanSeedingService._create_adult, o
# le due metà di una coppia fondatrice in _create_family_couple — nessuno dei due ha genitori
# simulati). Un solo metodo con parametri opzionali invece di due metodi separati
# (genetico/fondatore): stesso principio "un solo posto per la logica", il chiamante non deve
# nemmeno sapere se sta creando un fondatore o un figlio, passa semplicemente quello che ha.
func assign_hair_color(mother: HumanIndividual = null, father: HumanIndividual = null) -> void:
	hair_color = roll_inherited_hair_color(mother, father)


# Versione PURA di assign_hair_color sopra (2026-09-06, richiesta utente) — serve al momento del
# CONCEPIMENTO (HumanConceptionIndividualService), quando il figlio non esiste ancora come
# oggetto: lavora solo sui due genitori e ritorna il valore da salvare per dopo
# (HumanIndividual.pending_child_hair_color), invece di scrivere su un ricevente già istanziato.
# Stessa identica logica/percentuali di assign_hair_color, che ora la richiama internamente (zero
# duplicazione, comportamento esterno invariato per tutti i chiamanti esistenti in
# HumanSeedingService). mother/father senza default: a differenza di assign_hair_color, che deve
# restare chiamabile senza argomenti per i fondatori, qui i chiamanti (solo il concepimento, oggi)
# passano sempre entrambi — ma la funzione gestisce comunque null per sicurezza, visto che
# assign_hair_color sopra le delega ANCHE le proprie chiamate senza argomenti.
static func roll_inherited_hair_color(mother: HumanIndividual, father: HumanIndividual) -> HumanTypes.HairColor:
	if mother == null or father == null:
		var pool := HumanTypes.HairColor.values()
		return pool[randi() % pool.size()]
	var roll := randf()
	if roll < HAIR_INHERITANCE_MOTHER_CHANCE:
		return mother.hair_color
	elif roll < HAIR_INHERITANCE_MOTHER_CHANCE + HAIR_INHERITANCE_FATHER_CHANCE:
		return father.hair_color
	var pool := HumanTypes.HairColor.values()
	return pool[randi() % pool.size()]


# Stessa distribuzione 40/40/20 di HAIR_INHERITANCE_MOTHER_CHANCE/FATHER_CHANCE sopra, costanti
# dedicate (non condivise) così le due potranno essere ritarate indipendentemente in futuro senza
# toccarsi a vicenda — oggi hanno comunque lo stesso valore.
const SKIN_INHERITANCE_MOTHER_CHANCE: float = 0.4
const SKIN_INHERITANCE_FATHER_CHANCE: float = 0.4


# skin_color GENETICO — stessa identica struttura/logica di assign_hair_color sopra (un solo
# metodo con parametri opzionali, pool.values() invece di un conteggio hardcoded), applicata a
# HumanTypes.SkinColor invece che HairColor. Con un solo valore possibile oggi (LIGHT) il
# risultato è sempre lo stesso qualunque ramo venga preso — il meccanismo è comunque corretto e
# pronto per quando SkinColor guadagnerà altri membri.
func assign_skin_color(mother: HumanIndividual = null, father: HumanIndividual = null) -> void:
	skin_color = roll_inherited_skin_color(mother, father)


# Versione PURA di assign_skin_color sopra — stesso identico motivo/schema di
# roll_inherited_hair_color sopra, per HumanTypes.SkinColor invece che HairColor.
static func roll_inherited_skin_color(mother: HumanIndividual, father: HumanIndividual) -> HumanTypes.SkinColor:
	if mother == null or father == null:
		var pool := HumanTypes.SkinColor.values()
		return pool[randi() % pool.size()]
	var roll := randf()
	if roll < SKIN_INHERITANCE_MOTHER_CHANCE:
		return mother.skin_color
	elif roll < SKIN_INHERITANCE_MOTHER_CHANCE + SKIN_INHERITANCE_FATHER_CHANCE:
		return father.skin_color
	var pool := HumanTypes.SkinColor.values()
	return pool[randi() % pool.size()]


# clothing_color resta SEMPRE puro random (i vestiti non sono un tratto genetico) — separato da
# assign_hair_color sopra (richiesta utente, 2026-09-04: distinguere i tratti genetici da quelli
# sempre-casuali, in vista di altri tratti genetici futuri). .values() apposta (non un
# range/conteggio hardcoded), stesso motivo di sempre: si estende da sé se l'enum guadagna voci.
func assign_random_clothing() -> void:
	var clothing_colors := HumanTypes.ClothingColor.values()
	clothing_color = clothing_colors[randi() % clothing_colors.size()]


# Statica (2026-10-12): riusata anche per i nomi dei popoli (Folk.pick_random_name).
static func load_name_pool(path: String) -> Array[String]:
	var pool: Array[String] = []
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("Impossibile aprire %s per la lista nomi." % path)
		return pool
	for line in file.get_as_text().split("\n"):
		var trimmed := line.strip_edges()
		if trimmed != "":
			pool.append(trimmed)
	return pool


# Assegnazione GENERICA di una Task (2026-09-09, richiesta utente, Step 4 del piano raccolta/
# trasporto) — generalizza quanto set_target sotto faceva SOLO per il caso singolo-step Walk:
# sostituisce current_task e attiva il primo step, stesso comportamento che finora ogni chiamante
# (set_target, il debug hook tasto T in GameScene) replicava a mano con `current_task = Task.new(
# [...]); step.activate(self)`. UNICO punto ora responsabile di questa coppia di operazioni — un
# futuro TaskFactory/assegnazione da click passerà da qui, non da un terzo percorso equivalente.
#
# get_current_action() può tornare null (Task vuota, nessuno step — vedi Task.gd) — a differenza
# del vecchio set_target, che assumeva sempre un WalkAction concreto e non aveva bisogno di questa
# guardia, un chiamante generico può in teoria passare una Task senza step: stesso principio
# difensivo già richiesto da Task.get_current_action() stessa ("il chiamante non deve mai assumere
# un'Action non-null senza aver controllato prima").
#
# age_band (2026-09-12, richiesta utente — collegamento di HumanTypes.AgeBand.INFANT al gameplay)
# — parametro OBBLIGATORIO, non un default "nessun vincolo": questa classe resta deliberatamente
# "stato puro" (nessun riferimento a GameData, vedi il commento su birth_year_virtual più sopra —
# "età/age_band mai persistiti, sempre ricalcolati al volo"), quindi non può calcolarsi da sola
# l'età corrente. Il CHIAMANTE risolve già age_band con la stessa identica formula usata ovunque
# nel progetto (HumanCalculator.get_age_band + game_data.era_effective_age_band_durations_male/
# female), stesso principio "pannello muto"/dati già risolti già seguito altrove — vedi
# HumanIndividualController._try_set_target/GameScene._resolve_age_band per i punti di calcolo.
# Un default "permissivo" qui sarebbe stato più comodo per i vecchi chiamanti ma avrebbe reso il
# guard sotto silenziosamente aggirabile da qualunque punto che si dimenticasse di passare il dato
# vero — deliberatamente evitato.
#
# GUARD (2026-09-12, richiesta utente, Step 4) — rifiuta l'intera assegnazione se age_band compare
# in disallowed_age_bands di ALMENO UNO degli step della Task (unione dei vincoli su tutti gli step,
# non solo il primo): un INFANT non deve poter accodarsi a metà di una Task che diventerebbe valida
# solo più avanti. Verificato PRIMA di toccare current_task/TaskDebugRegistry/discard_carried_
# resource — se il guard scatta, l'individuo resta ESATTAMENTE come era (nessuna Task toccata,
# nessuno zaino scaricato), come se assign_task non fosse mai stata chiamata. Log SOLO se
# DebugLogging.ENABLED (stesso principio di discard_carried_resource sotto) — non un errore
# dell'utente, un comando semplicemente rifiutato, coerente con l'idioma "return silenzioso" già
# usato da _try_set_target per lo stesso genere di rifiuto.
#
# Ritorna bool (2026-09-13, richiesta utente — bugfix: il chiamante non aveva modo di sapere se
# l'assegnazione fosse davvero riuscita, quindi mostrava sempre l'icona di comando "manina"/
# "martelletto" anche quando il guard rifiutava tutto — vedi GameScene._assign_pickup_task/
# _try_assign_build_command_on_right_click) — PRIMA era void: `false` per ENTRAMBI i rami di rifiuto
# sotto, `true` solo se l'assegnazione è davvero avvenuta. Chi non ha bisogno del risultato può
# continuare a chiamarla come istruzione singola, nessun chiamante esistente si rompe.
# is_interrupt_transition (2026-09-13, richiesta utente — bugfix: il meccanismo di interrupt/coda
# da stamina critica assegnava una Task-bisogno tramite QUESTA stessa funzione, che scartava
# incondizionatamente l'inventario anche quando la Task sostituita veniva solo SOSPESA — non
# abbandonata — vedi il commento su discard_carried_resource() sotto) — default false, invariato
# per OGNI chiamante esistente (nessun call site da aggiornare): un comando manuale del player
# (qualunque tasto/click che assegna una nuova Task) continua a svuotare lo zaino come prima. true
# SOLO per le due chiamate che HumanIndividualActionService/NeedTaskAssignmentService fanno per
# assegnare automaticamente una Task-bisogno a seguito di un interrupt rilevato — mai per i trigger
# manuali E/R, che passano sempre il default false.
# Guard PURO (2026-09-13, richiesta utente, bugfix — vedi assign_task sotto) — STESSA identica
# logica/STESSO log [TASK GUARD] che viveva inline in testa ad assign_task, estratta qui perché un
# CHIAMANTE che oggi esegue side-effect distruttivi PRIMA di provare assign_task (tipicamente
# individual.stop(), per "far ripartire la Task da uno stato pulito" — vedi ogni _assign_*_task/
# _debug_test_*_task in GameScene) ha bisogno di sapere se l'assegnazione andrà a buon fine PRIMA
# di chiamare stop(): senza questo, un rifiuto del guard arriva TROPPO TARDI, quando stop() ha già
# scartato l'inventario/azzerato current_task della Task PRECEDENTE — bug osservato, 2026-09-13
# (daydreaming rifiutata per un FERTILE_ADULT, ma l'haul_resource in corso perdeva comunque lo
# zaino). NESSUN side-effect qui dentro — nessuna chiamata a stop()/discard_carried_resource() da
# questa funzione, solo lettura di task.steps/task.allowed_age_bands.
# Rapito dalla banda (2026-12-07): ha in corso il compito del rapito (captive.tres, CaptiveAction).
func is_captive() -> bool:
	return current_task != null and not current_task.is_finished() and current_task.task_name == BandRaidService.CAPTIVE_TASK_NAME


func can_assign_task(task: Task, age_band: HumanTypes.AgeBand) -> bool:
	return get_assign_rejection_reason(task, age_band) == ASSIGN_OK


# Motivi di rifiuto di un'assegnazione (2026-09-26, richiesta utente — i comandi devono dire PERCHÉ una
# task è stata rifiutata, non solo mostrare la X): ASSIGN_OK = assegnabile. Stringhe usate come chiavi
# dal chiamante (GameScene._report_assign_rejection), mai mostrate così come sono.
const ASSIGN_OK := ""
# Stamina sotto la soglia di Emergency Rest: sono ammesse solo le Task-bisogno.
const ASSIGN_REJECT_LOW_STAMINA := "low_stamina"
# Uno step della task vieta la fascia d'età dell'individuo (Action.disallowed_age_bands) e l'individuo è
# più giovane di un adulto (le fasce vietate oggi sono sempre quelle giovani).
const ASSIGN_REJECT_TOO_YOUNG := "too_young"
# Fascia d'età non ammessa per altri motivi: vietata da uno step ma non giovane, oppure esclusa da
# Task.allowed_age_bands (es. Play solo per bambini).
const ASSIGN_REJECT_AGE_NOT_ALLOWED := "age_not_allowed"
# Malato (2026-10-24, is_sick): sono ammesse solo le Task-bisogno.
const ASSIGN_REJECT_SICK := "sick"
# Rapito dalla banda (2026-12-07, BandRaidService): non riceve nessun compito finché non è liberato.
const ASSIGN_REJECT_CAPTIVE := "captive"

# Malato (2026-10-24, richiesta utente): soglia senza HumanRules risolvibile, stesso default di
# HumanRules.sick_health_threshold.
const FALLBACK_SICK_HEALTH_THRESHOLD: float = 500.0
# Task-bisogno senza priorità di interruzione che un malato può ricevere: riposo lungo (leisure_rest) e
# provviste del tasto F (leisure_restock, leisure_restock_backpack). Riconosciute dal task_name.
const SICK_ALLOWED_TASK_NAMES: Array[String] = ["task_leisure_rest_name", "task_leisure_restock_name", "task_drink_name"]


# Condizione che manda a letto (HealthConditionService) oppure salute sotto HumanRules.sick_health_threshold: solo bisogni (riposo, provviste), nessun lavoro, svago, rito o
# comando diretto (vedi get_assign_rejection_reason). Il compito già in corso si chiude subito come con H, se non è un
# bisogno (SicknessService.on_bedridden, 2026-10-25).
func is_sick() -> bool:
	if not health_conditions.is_empty() and HealthConditionService.requires_bed_rest(self):
		return true
	var threshold := FALLBACK_SICK_HEALTH_THRESHOLD
	if folk_ref != null and folk_ref.human_rules_ref != null:
		threshold = folk_ref.human_rules_ref.sick_health_threshold
	return current_health < threshold


# Riparo per sé (2026-10-31, richiesta utente): malato senza casa e solo per salute bassa (nessuna condizione che manda a
# letto) può lavorare ai cantieri residenziali, altrimenti senza casa perderebbe salute ogni giorno senza uscirne.
func may_build_own_shelter() -> bool:
	return house_id == -1 and not (not health_conditions.is_empty() and HealthConditionService.requires_bed_rest(self))


# Task ammesse dal riparo per sé: "Cerca lavoro" (per arrivare alla lista) e Costruisci su un edificio residenziale
# (rules.max_residents > 0) non completo.
static func is_shelter_task(task: Task) -> bool:
	if task == null:
		return false
	if task.task_name == JobBoardService.SEEK_JOB_TASK_NAME:
		return true
	if not JobWorkScanService.BUILD_TASK_NAMES.has(task.task_name):
		return false
	for step in task.steps:
		var build := step as BuildAction
		if build != null and build.target_building != null and build.target_building.rules != null 				and build.target_building.rules.max_residents > 0 and not build.target_building.is_complete:
			return true
	return false


# Stessi controlli (e stessi log [TASK GUARD]) di sempre, nello stesso ordine, ma restituisce il MOTIVO
# del primo rifiuto invece di un semplice sì/no. can_assign_task sopra è ora solo un involucro.
func get_assign_rejection_reason(task: Task, age_band: HumanTypes.AgeBand) -> String:
	# Rapito (2026-12-07): nessun compito, né bisogni né comandi, finché il compito del rapito è in corso.
	if is_captive():
		return ASSIGN_REJECT_CAPTIVE
	# Blocco sotto la soglia di Emergency Rest (richiesta utente) — sotto HumanIndividualAction
	# Service.STAMINA_EMERGENCY_REST_THRESHOLD (stessa soglia, unica fonte di verità, che fa già
	# scattare l'Emergency Rest automatica in _resolve_active_stamina_need_priority) l'individuo
	# può SOLO riposare: qualunque Task diversa da Rest/Emergency Rest viene rifiutata QUI, anche
	# se assegnata manualmente dal giocatore. Le due Task-bisogno si riconoscono da
	# task.interrupt_priority (10 = emergency_rest.tres, 30 = rest.tres — stesso schema già usato da
	# _handle_stamina_interrupt), mai da un secondo confronto su task_name.
	if max_stamina > 0.0 and current_stamina / max_stamina < HumanIndividualActionService.STAMINA_EMERGENCY_REST_THRESHOLD:
		# Accetta le Task-bisogno di stamina (10 Emergency Rest, 30 Rest) e l'emergenza di provviste (20
		# Emergency Restock - 2026-09-19): sotto la soglia di emergenza ci si puo' solo rifocillare oltre
		# che riposare.
		if not [
			HumanIndividualActionService.INTERRUPT_PRIORITY_EMERGENCY_REST,
			HumanIndividualActionService.INTERRUPT_PRIORITY_EMERGENCY_RESTOCK,
			HumanIndividualActionService.INTERRUPT_PRIORITY_EMERGENCY_DRINK,
			HumanIndividualActionService.INTERRUPT_PRIORITY_REST,
			HumanIndividualActionService.INTERRUPT_PRIORITY_FLEE,
		].has(task.interrupt_priority):
			if DebugLogging.ENABLED and DebugLogging.SHOW_TASK_LIFECYCLE_LOGS:
				print("[TASK GUARD] Individuo #%d %s: stamina %.1f/%.1f sotto la soglia Emergency Rest — solo Task-bisogno (Rest/Emergency Rest, Emergency Restock) ammesse, '%s' rifiutata." % [
					id, name, current_stamina, max_stamina, task.task_name
				])
			return ASSIGN_REJECT_LOW_STAMINA
	# Malato (2026-10-24): stesse Task-bisogno della soglia di stamina sopra, più riposo lungo e provviste del tasto F.
	if is_sick() and not [
		HumanIndividualActionService.INTERRUPT_PRIORITY_EMERGENCY_REST,
		HumanIndividualActionService.INTERRUPT_PRIORITY_EMERGENCY_RESTOCK,
		HumanIndividualActionService.INTERRUPT_PRIORITY_EMERGENCY_DRINK,
		HumanIndividualActionService.INTERRUPT_PRIORITY_REST,
		HumanIndividualActionService.INTERRUPT_PRIORITY_FLEE,
	].has(task.interrupt_priority) and not SICK_ALLOWED_TASK_NAMES.has(task.task_name) 			and not (may_build_own_shelter() and is_shelter_task(task)):
		if DebugLogging.ENABLED and DebugLogging.SHOW_TASK_LIFECYCLE_LOGS:
			print("[TASK GUARD] Individuo #%d %s: malato (salute %.1f) — solo Task-bisogno ammesse, '%s' rifiutata." % [
				id, name, current_health, task.task_name
			])
		return ASSIGN_REJECT_SICK
	for step in task.steps:
		if step.disallowed_age_bands.has(age_band):
			if DebugLogging.ENABLED and DebugLogging.SHOW_TASK_LIFECYCLE_LOGS:
				print("[TASK GUARD] Individuo #%d (age_band=%s) NON può eseguire %s — assegnazione rifiutata." % [
					id, HumanTypes.AgeBand.keys()[age_band], step.get_script().get_global_name()
				])
			return ASSIGN_REJECT_TOO_YOUNG if age_band < HumanTypes.AgeBand.FERTILE_ADULT else ASSIGN_REJECT_AGE_NOT_ALLOWED
	# allowed_age_bands (2026-09-13, richiesta utente, Play Task CHILD-only) — vincolo di TASK,
	# indipendente dal loop sopra (vedi Task.allowed_age_bands per il perché): vuoto = nessun
	# vincolo aggiuntivo, non vuoto = SOLO quelle fasce ammesse, tutte le altre rifiutate.
	if not task.allowed_age_bands.is_empty() and not task.allowed_age_bands.has(age_band):
		if DebugLogging.ENABLED and DebugLogging.SHOW_TASK_LIFECYCLE_LOGS:
			print("[TASK GUARD] Individuo #%d (age_band=%s) NON può eseguire la Task '%s' — riservata a %s — assegnazione rifiutata." % [
				id, HumanTypes.AgeBand.keys()[age_band], task.task_name,
				str(task.allowed_age_bands.map(func(b: int) -> String: return HumanTypes.AgeBand.keys()[b]))
			])
		return ASSIGN_REJECT_AGE_NOT_ALLOWED
	return ASSIGN_OK


func assign_task(task: Task, age_band: HumanTypes.AgeBand, is_interrupt_transition: bool = false) -> bool:
	# PRIMISSIMO controllo (2026-09-13, richiesta utente, bugfix) — can_assign_task sopra, PRIMA di
	# QUALUNQUE side-effect (TaskDebugRegistry.on_task_closed/discard_carried_resource/sostituzione
	# di current_task sotto): se rifiuta, return immediato — nessun effetto collaterale di alcun
	# tipo, l'individuo resta ESATTAMENTE come era. Il log [TASK GUARD] (dentro can_assign_task)
	# scatta quindi sempre PRIMA di qualunque log [HAUL DISCARD]/altro side-effect, mai dopo.
	if not can_assign_task(task, age_band):
		return false
	# Una task ricevuta (non un bisogno) annulla il salto della lista dopo un H del giocatore.
	if not is_interrupt_transition:
		skip_job_board_once = false
	# Corteo (2026-10-04, richiesta utente): non usa lo zaino, quindi le regole dello zaino occupato qui sotto non lo
	# fermano — interrompe la task in corso come qualunque comando (sospendibile -> in coda con il suo carico, ripresa
	# dopo il corteo), il partecipante cammina con lo zaino in spalla e il carico non viene mai rilasciato né scaricato.
	# Solo per il Corteo: per ogni altra task le regole dello zaino restano com'erano.
	# Rito sociale (2026-10-14, richiesta utente — come il corteo funebre): stessa eccezione.
	var ignores_backpack: bool = task.task_name == ProcessionService.PROCESSION_TASK_NAME or task.task_name == SocialRiteService.TASK_NAME

	# Zaino occupato + Task NON-bisogno (2026-09-13, richiesta utente; MOTIVO AGGIORNATO 2026-09-20). Il
	# blocco serve a NON INTERROMPERE UN TRASPORTO A META': chi ha qualcosa in spalla sta portando un carico
	# verso un magazzino (haul_resource/transport), e un nuovo comando manuale che diventasse subito
	# current_task lo sostituirebbe — la Task in corso finirebbe in coda o, se nessuna Task sospesa possiede
	# quel carico, lo zaino verrebbe scartato (vedi il ramo generico piu' sotto). La nuova Task aspetta invece
	# il proprio turno in coda. Conseguenza voluta o da rivedere: con lo zaino non vuoto un nuovo comando
	# di raccolta NON parte, anche se PickUpAction ora saprebbe raccogliere a zaino occupato.
	# (Motivo STORICO, non piu' valido: il blocco nacque perche' PickUpAction richiedeva lo zaino vuoto e una
	# seconda PickUpAction con lo zaino occupato collezionava SEMPRE 0, senza log — la Task nuova si
	# concludeva "vuota" e quella precedente riprendeva dalla coda. Dal passo 2 dello zaino multi-risorsa
	# PickUpAction raccoglie anche a zaino occupato, nel rispetto dello spazio e del tetto di 4 varieta', quindi
	# la protezione da pickup a vuoto non e' piu' necessaria.) — SOLO per task.interrupt_priority == -1 (comando
	# manuale o Task auto-generata come la Transport di Build, MAI per una Task-bisogno: vedi sotto,
	# quel ramo resta invariato e vince sempre). Quando lo zaino è occupato, la nuova Task NON
	# diventa current_task: entra direttamente in coda TRAMITE LO STESSO MECCANISMO già usato per
	# sospendere una Task IN CORSO (TaskQueueService.push_suspended_task) — ma qui applicato a una
	# Task MAI attivata (current_step_index resta 0, il default di Task._init, mai toccato): quando
	# pop_suspended_task la riprenderà più tardi (individuo libero, zaino di nuovo vuoto),
	# resolve_idle_individual la troverà a current_step_index=0 e la farà partire dal proprio primo
	# step esattamente come una Task assegnata per la prima volta oggi — nessuna modifica necessaria
	# a quel meccanismo, già generico rispetto a "da dove riparte" una Task in coda.
	#
	# current_task NON toccato in questo ramo — resta esattamente quello che era (nessun
	# TaskDebugRegistry.on_task_closed/on_task_assigned per lui, nessuna sospensione/scarto, nessuna
	# chiamata ad activate() sulla nuova Task): prosegue indisturbato fino al proprio completamento
	# naturale, ignaro che una seconda Task è stata messa in attesa.
	#
	# Ritorna true (2026-09-13, CORRETTO — richiesta utente: "l'assegnazione è corretta ma ha solo
	# fatto coda, dovrebbe mostrare la manina, non la X") — DEVIAZIONE dalla prima versione di
	# questo ramo, che ritornava false equiparando "accodata" a "rifiutata dal guard età" sopra: i
	# due esiti sono semanticamente diversi (un rifiuto del guard non ha ALCUN effetto collaterale,
	# l'individuo resta esattamente come era; questo ramo invece PRODUCE un effetto reale — la Task
	# è stata accettata e messa in coda, partirà da sola non appena l'individuo si libera) — un
	# chiamante UI che usa il valore di ritorno per scegliere l'icona di comando (✋/🔨/📦 vs ❌,
	# vedi GameScene._assign_transport_task/_try_assign_pickup_command_on_right_click) deve
	# vedere "comando accettato" qui, non "comando rifiutato".
	#
	# RISTRETTO (2026-09-15, richiesta utente — "cosa c'entra lo zaino con Rest?", bugfix
	# incoerenza): la condizione originale guardava SOLO lo zaino, ignorando del tutto quale fosse
	# la Task in corso — risultato, un individuo a Rest/Daydream/Wander/Play (Task NON persistenti,
	# is_suspendable == false, che non hanno MAI riempito loro stesse lo zaino) restava protetto
	# dall'interruzione solo perché lo zaino aveva un residuo di un lavoro precedente, un
	# comportamento indistinguibile da "a volte interrompe, a volte no" per chi gioca. Ora questo
	# ramo scatta SOLO se la Task in corso è essa stessa persistente (current_task.is_suspendable):
	# è LEI la proprietaria legittima di quel carico (PickUp/Retrieve che raccoglierebbe 0 se
	# rilanciata a zaino pieno resta l'unico vero motivo di attesa), quindi ha senso farla proseguire
	# e mettere il nuovo comando in coda dietro di lei. Il caso "Task in corso NON persistente + zaino
	# pieno" è gestito dal ramo NUOVO subito sotto, non più qui.
	# ZOMBIE GUARD (2026-09-16, richiesta utente, fix "task zombie") — "not current_task.is_finished()"
	# aggiunto: una current_task GIÀ CONCLUSA (current_step_index >= steps.size()) non è mai la
	# "proprietaria legittima" del carico occupato, anche se is_suspendable=true — non deve MAI
	# entrare in questo ramo (che la lascerebbe proseguire indisturbata mettendo `task` in coda
	# dietro di lei): cade invece nel ramo generico più sotto (~riga 806+, guardato allo stesso
	# modo), che la scarta con un log invece di trattarla come ancora in corso.
	if not ignores_backpack and task.interrupt_priority == -1 and not carried_resources.is_empty() and current_task != null and not current_task.is_finished() and current_task.is_suspendable:
		# Giro di rifornimento con lo zaino carico (2026-09-29, richiesta utente): il pipottino finisce solo la
		# consegna in corso, poi la Build va in coda e parte l'ordine — vedi _queue_order_after_supply_delivery.
		if MaterialSupplyService.is_in_supply_round(current_task):
			return _queue_order_after_supply_delivery(task, current_task)
		# Guardia task.is_suspendable (2026-09-16, richiesta utente — bugfix: "perché Wander si è
		# accodata? non dovrebbe essere una che non si accoda mai?") — PRIMA di questo passo il ramo
		# accodava SEMPRE `task` (il comando NUOVO), controllando solo current_task.is_suspendable
		# (la Task GIÀ in corso): un comando non pensato per sopravvivere a un'interruzione (Rest/
		# Daydream/Wander/Play, is_suspendable=false PER DESIGN — vedi il commento sopra "che non
		# hanno MAI riempito loro stesse lo zaino") finiva comunque in coda se dato mentre lo zaino
		# era occupato da un'altra Task persistente, contraddicendo esattamente quel design. Ora: solo
		# un comando esso stesso sospendibile viene accodato; uno non sospendibile viene scartato
		# (nessun effetto, Task in corso invariata) — return false (non più true): qui non è successo
		# nulla di reale da segnalare come "comando accettato" (a differenza del caso accodato sotto,
		# che resta true per lo stesso motivo già documentato altrove in questo file).
		if not task.is_suspendable:
			if DebugLogging.ENABLED and DebugLogging.SHOW_TASK_LIFECYCLE_LOGS:
				print("[TASK DISCARDED - ZAINO OCCUPATO] Individuo #%d %s: '%s' non sospendibile, scartata invece di essere accodata (zaino occupato: %s) — Task in corso '%s' prosegue indisturbata." % [
					id, name, task.task_name, str(carried_resources), current_task.task_name
				])
			return false
		TaskQueueService.push_suspended_task(self, task)
		if DebugLogging.ENABLED and DebugLogging.SHOW_TASK_LIFECYCLE_LOGS:
			print("[TASK QUEUED - ZAINO OCCUPATO] Individuo #%d %s: '%s' rimandata in coda (zaino occupato: %s) — Task in corso '%s' prosegue indisturbata." % [
				id, name, task.task_name, str(carried_resources),
				current_task.task_name if current_task != null else "(nessuna)"
			])
		return true

	# "Proprietario del carico" (2026-09-15, richiesta utente, NUOVO — completa il fix sopra):
	# se la Task in corso NON è persistente (sta per essere scartata, mai sospesa — vedi il ramo
	# sotto) ma lo zaino ha comunque del carico, quel carico appartiene necessariamente all'ULTIMA
	# Task sospesa in coda (solo una Task persistente può averlo riempito e poi essere stata
	# interrotta da un bisogno con quel carico ancora addosso — mai una Rest/Daydream/Wander/Play).
	# Invece di scartare quella responsabilità insieme alla Task in corso, la ripeschiamo e la
	# facciamo ripartire SUBITO al posto del nuovo comando, che va lui in coda dietro di lei —
	# stesso esito pratico di "current_task persistente + zaino pieno" sopra, solo raggiunto passando
	# per una Rest/Wander/etc. di mezzo invece che direttamente. `task` viene RIASSEGNATA qui (shadow
	# deliberato del parametro): il resto della funzione sotto prosegue invariato, trattando la Task
	# ripescata come "quella da assegnare" — nessuna duplicazione della logica di sostituzione sotto.
	#
	# resuming_cargo_owner (usata più sotto) — SOLO per evitare che discard_carried_resource() scatti
	# nel ramo "current_task non sospendibile" qualche riga sotto: quel ramo esiste per scartare un
	# carico quando la Task che lo trasportava sparisce senza successori, MAI quando invece stiamo
	# proprio ripescando quella successora (la Task ripescata qui sotto userà quel carico a breve).
	var resuming_cargo_owner := false
	# Ritorno al magazzino del carico rimasto senza proprietario (2026-09-29, _release_orphan_cargo_for_order): se
	# valorizzato, diventa la Task corrente e `task` va in coda (vedi sotto, prima di current_task = task).
	var cargo_return_task: Task = null
	# ZOMBIE GUARD (2026-09-16, richiesta utente, fix "task zombie") — "or current_task.is_finished()"
	# aggiunto: una current_task GIÀ CONCLUSA va trattata come assente/non sospendibile ai fini di
	# questa ricerca del "proprietario del carico" — stesso principio del guard gemello sopra: non
	# è mai lei la legittima proprietaria di un carico ancora da consegnare.
	if not ignores_backpack and task.interrupt_priority == -1 and not carried_resources.is_empty() and (current_task == null or not current_task.is_suspendable or current_task.is_finished()):
		var cargo_owner_task := TaskQueueService.pop_suspended_task(self)
		# Bersaglio non più valido (2026-09-21, richiesta utente): la task in coda viene scartata pulita,
		# non ripresa — si prova la successiva, o nessuna.
		while cargo_owner_task != null and not HumanIndividualActionService.is_task_valid(cargo_owner_task):
			if DebugLogging.ENABLED and DebugLogging.SHOW_SAFETY_LOGS:
				print("[INVALID TARGET] Individuo #%d %s: task '%s' scartata dalla coda (ripresa per zaino occupato) — bersaglio non più valido." % [
					id, name, cargo_owner_task.task_name
				])
			if HuntService.is_hunt_task(cargo_owner_task):
				HuntService.log_event(self, "caccia scartata dalla coda (ripresa per zaino occupato): %s." % HuntService.describe_task_prey_loss(cargo_owner_task))
			cargo_owner_task = TaskQueueService.pop_suspended_task(self)
		if cargo_owner_task != null:
			# Guardia task.is_suspendable (2026-09-16, richiesta utente — STESSO bugfix del ramo sopra):
			# `task` (il comando NUOVO) va accodato SOLO se sospendibile lui stesso — altrimenti
			# scartato silenziosamente, mai accodato. La ripresa del cargo owner (sotto, task =
			# cargo_owner_task) resta INVARIATA in entrambi i casi: è lei il motivo di questo ramo,
			# indipendente da cosa succede al comando nuovo.
			# Build ripresa a metà di un giro di rifornimento (2026-09-29, richiesta utente): stessa regola del ramo
			# "zaino occupato" sopra — l'ordine parte appena finita la consegna in corso.
			if MaterialSupplyService.is_in_supply_round(cargo_owner_task):
				_queue_order_after_supply_delivery(task, cargo_owner_task)
			elif task.is_suspendable:
				TaskQueueService.push_suspended_task(self, task)
				if DebugLogging.ENABLED and DebugLogging.SHOW_TASK_LIFECYCLE_LOGS:
					print("[TASK QUEUED - ZAINO OCCUPATO] Individuo #%d %s: '%s' rimandata in coda dietro '%s' (zaino occupato: %s) — '%s' ripresa subito, Task in corso '%s' interrotta." % [
						id, name, task.task_name, cargo_owner_task.task_name, str(carried_resources),
						cargo_owner_task.task_name, current_task.task_name if current_task != null else "(nessuna)"
					])
			elif DebugLogging.ENABLED and DebugLogging.SHOW_TASK_LIFECYCLE_LOGS:
				print("[TASK DISCARDED - ZAINO OCCUPATO] Individuo #%d %s: '%s' non sospendibile, scartata invece di essere accodata — '%s' ripresa subito, Task in corso '%s' interrotta." % [
					id, name, task.task_name, cargo_owner_task.task_name, current_task.task_name if current_task != null else "(nessuna)"
				])
			task = cargo_owner_task
			resuming_cargo_owner = true

	# TaskDebugRegistry (2026-09-12, richiesta utente — tab di debug 🐞) — chiude l'entry della
	# Task PRECEDENTE (se ce n'era una in corso, mai chiusa perché sostituita direttamente qui
	# senza passare da stop()) PRIMA di sovrascriverla, poi registra la NUOVA. Vedi TaskDebugRegistry.
	# gd per il perché questi due punti (qui e stop() sotto) bastano a coprire ogni Task mai
	# assegnata.
	# Zuppa di casa (2026-11-07, log di debug): cottura sostituita prima di finire.
	HomeSoupService.log_interrupted(self, current_task, "sostituita da '%s'" % task.task_name)
	TaskDebugRegistry.on_task_closed(current_task)
	# Disposizione della Task PRECEDENTE, sospendibile o no (2026-09-13, richiesta utente — CAMBIO
	# COMPORTAMENTO: la sospendibilità ora conta SEMPRE, indipendentemente da CHI causa la
	# sostituzione — comando manuale del player (tasti R/G/P/Y, click destro Build, ecc.) O
	# interrupt automatico da bisogno, un solo punto invece di due copie della stessa logica).
	#
	# current_task.is_suspendable == true (build/haul_resource/transport oggi) — SOSPESA in
	# task_queue invece di scartata, qualunque sia la causa della sostituzione: TaskQueueService.
	# push_suspended_task(self, current_task) PRIMA di sovrascriverla, così pop_suspended_task la
	# ritrova più tardi esattamente come lasciata. discard_carried_resource() NON scatta in questo
	# ramo (mai, nemmeno per un comando manuale) — l'inventario non è perso, solo in pausa insieme
	# alla Task che lo sta trasportando.
	#
	# current_task non sospendibile (daydream/wander/play/rest/emergency_rest) — discard_carried_
	# resource() scatta TRANNE quando is_interrupt_transition == true (2026-09-13, bugfix precedente
	# — un comando manuale del player resta una perdita vera; un'assegnazione AUTOMATICA di una
	# Task-bisogno non deve mai scartare nulla) OPPURE quando resuming_cargo_owner == true
	# (2026-09-15, NUOVO — vedi sopra: qui il carico non va perso, sta per essere ripreso in mano
	# dalla Task appena ripescata).
	# ZOMBIE GUARD (2026-09-16, richiesta utente, fix "task zombie") — controllata PRIMA di
	# is_suspendable: una current_task già conclusa (current_step_index >= steps.size()) non va MAI
	# sospesa in coda, qualunque sia is_suspendable — verrebbe ripescata più tardi da
	# resolve_idle_individual/pop_suspended_task come se fosse ancora in corso, restando bloccata
	# per sempre (activate_resumed_task la trova già finita e non fa nulla). Log gated dalla
	# categoria SAFETY (2026-09-16, richiesta utente — riordino log di debug: prima stampava
	# sempre, indipendentemente da DebugLogging.ENABLED; SHOW_SAFETY_LOGS default true mantiene la
	# stessa visibilità a impostazioni invariate). discard_carried_resource() STESSO trattamento
	# del ramo "non sospendibile" sotto: una task finita non ha più nulla da proteggere, ma la
	# guardia is_interrupt_transition/resuming_cargo_owner resta la stessa per coerenza
	# (un'assegnazione automatica non deve mai scartare nulla, un ripescaggio del cargo owner
	# nemmeno).
	# Caccia non sospendibile (2026-09-26): sostituita da un bisogno o da un nuovo comando viene annullata,
	# mai messa in coda — la preda si muove. Solo log (DebugLogging.SHOW_HUNT_LOGS): lo scarto è quello
	# comune a ogni Task non sospendibile, nei rami qui sotto.
	if HuntService.is_hunt_task(current_task) and not current_task.is_finished() and not current_task.is_suspendable:
		HuntService.log_event(self, "caccia annullata: sostituita da '%s'%s." % [
			task.task_name, " (bisogno urgente)" if is_interrupt_transition else ""
		])
	if current_task != null and current_task.is_finished():
		if DebugLogging.ENABLED and DebugLogging.SHOW_SAFETY_LOGS:
			print("[ZOMBIE GUARD] Individuo #%d %s: current_task '%s' (step %d/%d) già conclusa — scartata invece di sospesa in coda, HumanIndividual.assign_task (ramo generico)." % [
				id, name, current_task.task_name, current_task.current_step_index, current_task.steps.size()
			])
		if not is_interrupt_transition and not resuming_cargo_owner and not ignores_backpack:
			cargo_return_task = _release_orphan_cargo_for_order()
	elif current_task != null and current_task.is_suspendable:
		if HuntService.is_hunt_task(current_task):
			HuntService.log_event(self, "caccia sospesa e messa in coda: sostituita da '%s'%s." % [
				task.task_name, " (bisogno urgente)" if is_interrupt_transition else ""
			])
		# Interrotta da un bisogno automatico (2026-10-10): rientra in coda anche oltre il limite, nessuna espulsione.
		TaskQueueService.push_suspended_task(self, current_task, is_interrupt_transition)
		if DebugLogging.ENABLED and DebugLogging.SHOW_TASK_LIFECYCLE_LOGS:
			print("[TASK SUSPEND] Individuo #%d %s: Task '%s' sospesa e messa in coda (sostituita da '%s')." % [
				id, name, current_task.task_name, task.task_name
			])
	elif not is_interrupt_transition and not resuming_cargo_owner:
		# Corteo: il carico resta in spalla, nessun riporto al magazzino prima di partire.
		if not ignores_backpack:
			cargo_return_task = _release_orphan_cargo_for_order()
		# Daydream scartata a metà (2026-09-16, richiesta utente, "Daydreaming nel fallback
		# perditempo") — pending_thought azzerato QUI: senza questo, un Think già completato prima
		# dello scarto (individual.pending_thought=true, vedi ThinkAction.on_complete) resterebbe
		# "appeso" per sempre se questa Task non arriva mai a un Unload che lo consumi (l'UNICO altro
		# punto che lo tocca è unload_action.gd, su deposito riuscito o edificio demolito). Rilevata
		# via `step is ThinkAction` (nessun'altra Task nel progetto ne usa uno, vedi think_action.gd)
		# invece di un confronto su task_name, stesso principio già seguito per is_idle_activity/
		# is_suspendable — SOLO qui, non nel ramo ZOMBIE GUARD sopra: una daydream già CONCLUSA
		# normalmente (finished==true) può legittimamente aver lasciato un pending_thought vero, in
		# attesa di una FUTURA Daydream che lo depositi — quel caso non è "scartata a metà", non va
		# azzerato. current_task != null esplicito qui (BUGFIX 2026-09-16 — questo ramo NON lo
		# garantiva già, a differenza dei due sopra: è raggiunto anche quando current_task è null,
		# es. la primissima Task mai assegnata a un individuo, causa del crash "Invalid access to
		# property or key 'steps' on a base object of type 'Nil'").
		if current_task != null:
			for step in current_task.steps:
				if step is ThinkAction:
					pending_thought = false
					break
	# Carico rimasto senza proprietario (2026-09-29, regola unica — CargoReturnService): prima il ritorno al magazzino
	# come Task corrente, il nuovo ordine va in coda e parte dopo (resolve_idle_individual lo riprende a ritorno finito).
	if cargo_return_task != null:
		TaskQueueService.push_suspended_task(self, task)
		CargoReturnService.connect_unload_signals(self, cargo_return_task)
		if DebugLogging.ENABLED and DebugLogging.SHOW_TASK_LIFECYCLE_LOGS:
			print("[CARGO RETURN] Individuo #%d %s: carico %s senza proprietario — prima lo riporta al magazzino, '%s' in coda." % [
				id, name, str(carried_resources.keys()), task.task_name
			])
		task = cargo_return_task
	current_task = task
	TaskDebugRegistry.on_task_assigned(self, task)
	# Attivazione (2026-09-15) — la Task ripescata come "proprietaria del carico" (resuming_cargo_
	# owner) usa la STESSA logica "Walk di ritorno alla ripresa" già in uso per una ripresa normale
	# da coda (HumanIndividualActionService.activate_resumed_task, estratta apposta da resolve_idle_
	# individual per questo secondo chiamante): un individuo può benissimo essersi spostato altrove
	# (a fare Rest, tipicamente) rispetto a dove quella Task si aspetta di trovarlo. Una Task MAI
	# sospesa prima (il caso comune, resuming_cargo_owner == false) non ne ha bisogno — current_step_
	# index è ancora quello di partenza, activate() semplice come sempre.
	if resuming_cargo_owner:
		HumanIndividualActionService.activate_resumed_task(self, task)
	else:
		var current_action := task.get_current_action()
		if current_action != null:
			current_action.activate(self, task.context)
	return true


# Ordine manuale che sostituisce una Task conclusa o non sospendibile con lo zaino carico (2026-09-29, regola unica
# del carico — CargoReturnService; prima: discard_carried_resource). Se il carico ha un proprietario in coda
# (TaskQueueService.get_cargo_owner) resta nello zaino, sarà lui a usarlo. Senza proprietario: Task di ritorno al
# magazzino (non assegnata qui — la assegna assign_task, mettendo l'ordine in coda); nessun magazzino → a terra, null.
func _release_orphan_cargo_for_order() -> Task:
	if carried_resources.is_empty() or TaskQueueService.get_cargo_owner(self) != null:
		return null
	var return_task := CargoReturnService.build_cargo_return_task(self, GameSettings.active_world)
	if return_task == null:
		discard_carried_resource()
	return return_task


# Ordine del giocatore a metà di un giro di rifornimento con lo zaino carico (2026-09-29, richiesta utente): l'ordine
# va in coda e la Build viene marcata (MaterialSupplyService.CONTEXT_YIELD_AFTER_DELIVERY). Al primo Unload del giro
# completato, HumanIndividualActionService._yield_after_supply_delivery mette la Build in coda e fa partire l'ordine.
# Anche un ordine non sospendibile (Rest/Wander/...) passa dalla coda, solo per questa breve attesa: invece di essere
# scartato come nel ramo generico, parte a consegna finita. Un ordine non sospendibile già in cima alla coda viene
# sostituito da quello nuovo (in coda non ci entra per nessun'altra via, quindi è un ordine precedente di questa stessa
# attesa, superato). Ritorna true: comando accettato.
# `supply_task`: la Build a metà giro (current_task, o la Task proprietaria del carico appena ripresa dalla coda).
func _queue_order_after_supply_delivery(task: Task, supply_task: Task) -> bool:
	if not task_queue.is_empty() and not task_queue.back().is_suspendable:
		var replaced: Task = task_queue.pop_back()
		if DebugLogging.ENABLED and DebugLogging.SHOW_TASK_LIFECYCLE_LOGS:
			print("[MATERIAL SUPPLY] Individuo #%d %s: ordine '%s' in attesa sostituito da '%s'." % [id, name, replaced.task_name, task.task_name])
	TaskQueueService.push_suspended_task(self, task)
	supply_task.context[MaterialSupplyService.CONTEXT_YIELD_AFTER_DELIVERY] = true
	if DebugLogging.ENABLED and DebugLogging.SHOW_TASK_LIFECYCLE_LOGS:
		print("[MATERIAL SUPPLY] Individuo #%d %s: '%s' parte dopo la consegna in corso (zaino: %s), poi '%s' va in coda." % [
			id, name, task.task_name, str(carried_resources), supply_task.task_name
		])
	return true


# Riscritta in termini di assign_task sopra (2026-09-09, richiesta utente — evitare due percorsi
# paralleli che fanno la stessa cosa in modo leggermente diverso). path.clear() resta QUI, non
# dentro assign_task: è specifico del movimento (waypoint di un futuro pathfinding, vedi il campo
# `path` sopra), non ha senso azzerarlo per una Task generica che magari non contiene nemmeno un
# WalkAction (es. una futura Task che inizia con un Rest/Think) — nessuna ragione per spostarlo nel
# metodo generico.
# age_band — stesso parametro OBBLIGATORIO/stesso motivo di assign_task sopra, semplicemente
# inoltrato (vedi lì): questa classe non può calcolarselo da sola. UNICO chiamante oggi,
# HumanIndividualController._try_set_target, lo risolve già per il proprio guard "INFANT non può
# ricevere un comando di movimento" (vedi lì) prima ancora di arrivare qui.
func set_target(target: Vector2, age_band: HumanTypes.AgeBand) -> void:
	path.clear()
	# Cablaggio Walk/Task (2026-09-06/07, richiesta utente) — un comando di movimento esplicito
	# crea SEMPRE una Task NUOVA a un solo step (mai riusata tra due comandi diversi, anche se la
	# precedente non era ancora conclusa — un nuovo target la sostituisce di netto): coerente col
	# design di WalkAction._last_position, pensata per vivere per la durata di UNA sola camminata.
	assign_task(Task.new([WalkAction.new(target)]), age_band)


# Azzera il percorso e il suo stato (2026-09-27, pathfinding step 2): nessun percorso da seguire né da calcolare.
func clear_path() -> void:
	path.clear()
	path_pending = false
	path_active = false
	path_failed = false
	path_barrier_stop = false


# discard_cargo (2026-09-21, richiesta utente): false = lascia lo zaino com'è (usato quando un edificio
# viene completato da altri e la Task va solo chiusa, vedi GameScene._close_tasks_claiming_building).
func stop(discard_cargo: bool = true) -> void:
	is_moving = false
	clear_path()
	# TaskDebugRegistry (2026-09-12, richiesta utente — tab di debug 🐞) — chiude l'entry PRIMA di
	# azzerare current_task sotto: se apply_action ha già verificato is_finished()==true (arrivo
	# naturale), viene marcata "completata"; se stop() è invece chiamata a Task ancora incompleta
	# (tasto H, o qualunque futura interruzione che passi da qui), "interrotta". Vedi TaskDebugRegistry.
	# gd per il criterio esatto.
	# Zuppa di casa (2026-11-07, log di debug): cottura fermata prima di finire.
	HomeSoupService.log_interrupted(self, current_task, "fermata")
	TaskDebugRegistry.on_task_closed(current_task)
	# Scenario A — interruzione manuale con zaino pieno (2026-09-12, richiesta utente, fix
	# unificato "scarico a terra") — stesso principio di assign_task() sopra: copre sia lo stop
	# volontario (tasto H) sia l'arrivo naturale a fine Task con QUALCOSA ancora in spalla
	# (Scenario B1, "ricerca iniziale fallita" — quel percorso scarta già esplicitamente PRIMA di
	# arrivare qui, vedi HumanIndividualActionService._handle_pending_warehouse_search, quindi
	# questa chiamata vi trova già lo zaino vuoto e non fa nulla: rete di sicurezza, non
	# duplicazione). Guard interno a discard_carried_resource(), nessun controllo esplicito qui.
	if discard_cargo:
		discard_carried_resource()
	# Cablaggio Walk/Task (2026-09-06/07, richiesta utente) — la task associata va ripulita ogni
	# volta che il movimento finisce, sia per arrivo naturale (HumanIndividualActionService.
	# apply_action chiama stop() quando la Task risulta conclusa dopo l'ultimo step, NON più
	# HumanIndividualMovementService.advance_movement — vedi lì per il perché) sia per qualunque
	# futura interruzione che passi da qui (stesso punto unico, mai duplicato altrove).
	current_task = null


# Funzione CONDIVISA "scarico a terra" (2026-09-12, richiesta utente, fix unificato per i tre
# scenari in cui un individuo può restare con merce in spalla senza consegnarla durante
# haul_resource — interruzione manuale con zaino pieno, ricerca iniziale fallita, re-routing
# fallito) — UN solo punto invece di tre azzeramenti duplicati dello zaino (carried_resources),
# chiamato da: assign_task()/stop() sopra (Scenario A),
# HumanIndividualActionService._handle_pending_warehouse_search (Scenario B1 — nessun magazzino
# trovato affatto dopo PickUp, E Scenario B2 — magazzino pieno all'arrivo, re-routing fallito;
# quest'ultimo prima duplicava questo stesso azzeramento inline senza log/commento).
#
# Guard interno (non un controllo lato chiamante): no-op silenzioso se lo zaino è già vuoto, così
# ogni chiamante può richiamarla incondizionatamente (stesso principio "rete di sicurezza, mai
# doppio effetto" già seguito per TaskDebugRegistry.on_task_closed).
#
# GROUND DROP (2026-09-26, richiesta utente): il carico NON sparisce più — le voci finiscono in un mucchio a
# terra (GroundPileService.drop_entries) nella microcella dell'individuo, con quantità, deperimento e istanze
# degli attrezzi così come erano nello zaino; il mucchio si può raccogliere (PickUpAction, sorgente
# GROUND_PILE). I chiamanti restano invariati. Il TODO e le valutazioni qui sotto sono storici: il sistema di
# ground drop di cui parlano è questo.
#
# NESSUNO spostamento dell'individuo prima dello scarto. VALUTATO esplicitamente (richiesta
# utente) un piccolo Walk casuale (2-3 microcelle, stesso raggio di REST_TASK_NO_HOUSE_WANDER_RADIUS
# in GameScene.gd) prima di scartare, per evitare che lo scarto si accumuli visivamente sempre sotto
# lo stesso magazzino pieno — SCARTATO per questo giro, motivazione: il punto di chiamata più
# rilevante (assign_task() sopra, Scenario A) è chiamato da OGNI *_assign_*_task in GameScene con
# l'aspettativa che la Task passata diventi current_task e parta SUBITO, in modo sincrono — questo è
# il contratto su cui si basa OGNI chiamante esistente nel progetto. Anteporre un Walk-poi-scarta
# richiederebbe posticipare l'attivazione della Task appena richiesta dall'utente (Rest/Wander/Build/
# qualunque altra) finché quel Walk non finisce, cambiando quel contratto per TUTTI i chiamanti solo
# per questo caso — o, in alternativa, costruire una piccola Action/Task "usa e getta" dedicata da
# incastrare silenziosamente prima, una complicazione architetturale sproporzionata per un
# comportamento che comunque sparirà non appena esisterà il vero sistema di ground-drop (vedi TODO
# sotto) — quel sistema, quando arriverà, avrà comunque bisogno di una propria Action/step dedicato
# (il "lotto" andrà piazzato/animato in un punto preciso), e SOLO a quel punto un piccolo Walk potrà
# diventare naturalmente il primo step di QUELLA sequenza, invece di un'aggiunta isolata qui.
#
# TODO: quando esisterà un sistema di "ground drop" generico (lotto raccoglibile a terra per
# qualunque tipo di risorsa, non solo stick/pebble) e la relativa azione di raccolta, questo scarto
# dovrà materializzare un lotto raccoglibile nella posizione dell'individuo invece di far sparire
# la risorsa. Quel lotto, essendo all'aperto, dovrebbe avere velocità di decay DOPPIA rispetto allo
# standard (oggi non esiste un concetto di decay "outdoor" — vedi indagine precedente su
# ResourceDecayService, che dichiara esplicitamente "materiale abbandonato a terra: FUORI SCOPE").
# Vedi TaskFactory/HumanIndividual per l'inventario attuale (carried_resources, il dizionario azzerato
# qui sotto).
#
# Zaino multi-risorsa (2026-09-20, richiesta utente): scarta TUTTO lo zaino, tutte le varietà — invariato
# rispetto al comportamento mono-risorsa. La perdita di UNA sola varietà (ricerca magazzino fallita per
# una risorsa residua) passa da discard_carried_resource_entry sotto.
func discard_carried_resource() -> void:
	if carried_resources.is_empty():
		return
	if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
		print("[HAUL DISCARD] Individuo #%d ha lasciato a terra %s (nessuna destinazione disponibile)" % [
			id, str(carried_resources)
		])
	_drop_on_ground(carried_resources.duplicate(true))
	carried_resources.clear()


# Scarto di UNA sola varietà dello zaino (2026-09-20, zaino multi-risorsa) — usato dalla ricerca
# magazzino (HumanIndividualActionService._handle_pending_warehouse_search) quando fallisce per una
# risorsa residua: le altre varietà, che magari hanno già trovato un altro magazzino, restano in
# spalla. Ritorna la quantità scartata (0 se la varietà non era nello zaino).
func discard_carried_resource_entry(resource_name: String) -> int:
	var discarded: int = get_carried_quantity(resource_name)
	if discarded <= 0:
		return 0
	if DebugLogging.ENABLED and DebugLogging.SHOW_TRANSPORT_BUILD_LOGS:
		print("[HAUL DISCARD] Individuo #%d ha lasciato a terra %d %s (nessuna destinazione disponibile)" % [
			id, discarded, resource_name
		])
	_drop_on_ground({resource_name: (carried_resources[resource_name] as Dictionary).duplicate(true)})
	carried_resources.erase(resource_name)
	return discarded


# Lascia a terra delle voci dello zaino (ground drop, 2026-09-26): mucchio nella microcella dell'individuo.
# Il GameData attivo arriva da GameSettings.active_game_data (l'individuo non ha accesso al mondo); senza,
# il carico va perso come prima, con un avviso.
func _drop_on_ground(entries: Dictionary) -> void:
	var game_data: GameData = GameSettings.active_game_data
	if game_data == null:
		push_warning("HumanIndividual #%d: nessun GameData attivo, il carico scartato va perso (%s)." % [id, str(entries)])
		return
	GroundPileService.drop_entries(game_data, home_macro_coords, position, entries)


# --- Zaino multi-risorsa: accesso al dizionario carried_resources (2026-09-20) ---

# Quantità trasportata di una varietà (0 se assente).
func get_carried_quantity(resource_name: String) -> int:
	var entry: Dictionary = carried_resources.get(resource_name, {})
	return int(entry.get("quantity", 0))


# Frazione di decadimento di una varietà (0.0 se assente).
func get_carried_decay_fraction(resource_name: String) -> float:
	var entry: Dictionary = carried_resources.get(resource_name, {})
	return float(entry.get("decay_fraction", 0.0))


# Spazio occupato dallo zaino: somma di quantity × SecondaryResourceRules.space_per_unit di ogni
# varietà (2026-09-20 — UNICA formula, prima duplicata in PickUp/Retrieve/Walk/Run/GameScene). Una
# varietà con .tres non risolvibile non conta (stesso trattamento di prima: spazio 0).
# Carico che pesa sul cammino (2026-10-04, cumulo sepolcrale passo 2): con un corpo in spalla si cammina come a
# pieno carico (max_carry_capacity), qualunque cosa ci sia nello zaino; altrimenti lo spazio occupato dallo zaino.
# Letto da WalkAction/RunAction al posto di get_carried_space per la stamina.
# Moltiplicatore della fatica del camminare dato dal vestiario (2026-10-20, calzari): prodotto dei
# SecondaryResourceRules.walk_stamina_multiplier dei capi indossati, 1.0 senza capi. In cache, ricalcolato solo quando
# cambia uno slot (_set_apparel_slot) o al primo uso dopo un caricamento (flag vero di default). I bambini non
# indossano capi del villaggio (ToolFetchService), quindi per loro vale sempre 1.0.
var _apparel_walk_multiplier: float = 1.0
var _apparel_walk_multiplier_dirty: bool = true


func get_apparel_walk_stamina_multiplier() -> float:
	if _apparel_walk_multiplier_dirty:
		_apparel_walk_multiplier_dirty = false
		_apparel_walk_multiplier = 1.0
		for apparel_name in equipped_apparel:
			if apparel_name == "":
				continue
			var rules := CaloricCalculator.get_caloric_source_rules(apparel_name)
			if rules != null:
				_apparel_walk_multiplier *= rules.walk_stamina_multiplier
	return _apparel_walk_multiplier


func get_walk_load_space() -> float:
	if carried_body_id != -1:
		# Il corpo pesa quanto il carico pieno della persona, non del mezzo da traino (2026-10-23).
		return maxf(max_carry_capacity - get_towed_carry_bonus(), get_carried_space())
	# Animali vivi in braccio (2026-11-16, richiesta utente): pesano come il resto dello zaino.
	return get_carried_space() + KeptAnimalService.carried_live_space(current_task)


func get_carried_space() -> float:
	var total := 0.0
	for resource_name in carried_resources.keys():
		var quantity: int = get_carried_quantity(String(resource_name))
		if quantity <= 0:
			continue
		var resource_rules := CaloricCalculator.get_caloric_source_rules(String(resource_name))
		if resource_rules == null:
			continue
		total += float(quantity) * resource_rules.space_per_unit
		# Acqua nelle giare (2026-11-06, richiesta utente): una giara pesa il suo ingombro più un decimo dell'acqua che ha.
		if resource_rules.water_capacity > 0.0:
			total += float(ToolInstance.get_entry_water(carried_resources[resource_name])) * ToolInstance.WATER_SPACE_PER_UNIT
	return total


# Vero se almeno un'unità di `resource_name` entra a carico vuoto, con la capienza massima e la cintura attuali
# (max_carry_capacity) — 2026-10-05, messaggio "non ha spazio per trasportare". Stessa tolleranza di PickUpAction.
# Una risorsa senza regole o senza ingombro conta come trasportabile.
func can_carry_one_unit_when_empty(resource_name: String) -> bool:
	var resource_rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	if resource_rules == null or resource_rules.space_per_unit <= 0.0:
		return true
	return int(floor(max_carry_capacity / resource_rules.space_per_unit + FoodSelectionService.UNIT_FIT_EPSILON)) >= 1


# Vero se una varietà può ENTRARE nello zaino quanto a numero di varietà: già presente (si fonde) oppure
# c'è ancora posto sotto MAX_CARRIED_VARIETIES. Non guarda lo spazio in unità — quello resta al
# chiamante (free space / space_per_unit).
func can_carry_variety(resource_name: String) -> bool:
	return carried_resources.has(resource_name) or carried_resources.size() < MAX_CARRIED_VARIETIES


# Aggiunge `quantity` unità con `decay_fraction` in arrivo. Se la varietà c'è già si FONDE con media pesata
# sulla quantità (stessa formula di BuildingStorageService.store); se non c'è e le varietà sono già
# MAX_CARRIED_VARIETIES, non entra. Ritorna quanto è entrato davvero (0 = rifiutato o quantity <= 0).
#
# Attrezzi come istanze (2026-09-26, step 2): per una risorsa TOOL le unità aggiunte qui sono pezzi
# NUOVI — le istanze usate già nello zaino restano (vedi ToolInstance per la forma della voce). Un pezzo
# usato entra invece da add_carried_tool_instance.
func add_carried_resource(resource_name: String, quantity: int, decay_fraction: float = 0.0) -> int:
	if quantity <= 0 or resource_name == "" or not can_carry_variety(resource_name):
		return 0
	var current_quantity: int = get_carried_quantity(resource_name)
	var new_quantity: int = current_quantity + quantity
	# Media sui soli pezzi nuovi (2026-10-11, vedi ToolInstance.merged_lot_decay).
	var new_decay_fraction: float = ToolInstance.merged_lot_decay(carried_resources.get(resource_name, {}), quantity, decay_fraction)
	var entry: Dictionary = {"quantity": new_quantity, "decay_fraction": new_decay_fraction}
	ToolInstance.set_used_instances(entry, ToolInstance.get_used_instances(carried_resources.get(resource_name, {})))
	carried_resources[resource_name] = entry
	return quantity


# Mette nello zaino UN attrezzo con il suo stato (2026-09-26, step 2 — attrezzi come istanze). A usi
# pieni (o attrezzo che non si usura) è indistinguibile da un nuovo: entra come quantità. Parziale:
# quantity + 1 e l'istanza in used_instances. Rifiutato (false) se non è un attrezzo, se è rotto (0 usi)
# o se non c'è posto per la varietà (MAX_CARRIED_VARIETIES). Lo SPAZIO resta a carico del chiamante,
# come per add_carried_resource.
# Deperimento (2026-10-11, vestiario): un pezzo a usi pieni entra nel lotto dei nuovi con il proprio deperimento
# (media di add_carried_resource); un pezzo parziale resta un'istanza con il suo, fuori dalla media.
func add_carried_tool_instance(resource_name: String, instance: Dictionary) -> bool:
	if not ToolInstance.uses_instances(resource_name) or not can_carry_variety(resource_name):
		return false
	if ToolInstance.is_full(instance, ToolInstance.get_max_uses(resource_name)):
		return add_carried_resource(resource_name, 1, ToolInstance.get_decay_fraction(instance)) == 1
	if not ToolInstance.is_usable(instance):
		return false
	var entry: Dictionary = (carried_resources.get(resource_name, {}) as Dictionary).duplicate(true)
	if not entry.has("decay_fraction"):
		entry["decay_fraction"] = 0.0
	ToolInstance.add_instance_to_entry(entry, instance)
	carried_resources[resource_name] = entry
	return true


# Toglie dallo zaino fino a `quantity` unità di un attrezzo e le restituisce con il loro stato
# (2026-09-26, step 2): prima le istanze più consumate, poi i pezzi nuovi (come istanze a usi pieni) —
# stesso ordine del magazzino (ToolInstance.take_units_from_entry). La voce sparisce a quantità 0.
# Array vuoto se la risorsa non è un attrezzo o non è nello zaino.
func take_carried_tool_units(resource_name: String, quantity: int) -> Array:
	if quantity <= 0 or not ToolInstance.uses_instances(resource_name) or not carried_resources.has(resource_name):
		return []
	var entry: Dictionary = (carried_resources[resource_name] as Dictionary).duplicate(true)
	var units: Array = ToolInstance.take_units_from_entry(entry, quantity, ToolInstance.get_max_uses(resource_name))
	if int(entry.get("quantity", 0)) <= 0:
		carried_resources.erase(resource_name)
	else:
		carried_resources[resource_name] = entry
	return units


# Toglie fino a `quantity` unità di una varietà; la entry sparisce a quantità 0. Ritorna quanto è stato
# tolto davvero.
# --- Cintura degli attrezzi (2026-09-25, richiesta utente) — vedi equipped_tools ---

func _get_human_rules() -> HumanRules:
	if folk_ref != null:
		return folk_ref.human_rules_ref
	return null


func get_tool_slot_count() -> int:
	var human_rules := _get_human_rules()
	return human_rules.tool_slot_count if human_rules != null else DEFAULT_TOOL_SLOT_COUNT


# Porta equipped_tools esattamente a get_tool_slot_count() posti ("" = vuoto), senza toccare quelli
# già occupati entro il nuovo numero. Chiamata prima di ogni lettura/scrittura della cintura.
#
# equipped_tool_uses (2026-09-26, step 2) riallineato alla stessa lunghezza, ma NON con il riempimento di
# default di Array[int].resize (0, che per uno slot pieno significherebbe "rotto"): ogni posto nuovo
# prende gli usi pieni dell'attrezzo che contiene, 0 solo se lo slot è vuoto. Copre anche un save
# vecchio che ha equipped_tools ma nessun equipped_tool_uses.
func _ensure_tool_slots() -> void:
	var slot_count: int = get_tool_slot_count()
	if equipped_tools.size() != slot_count:
		# Array[String].resize riempie i nuovi posti con "" (slot vuoti).
		equipped_tools.resize(slot_count)
	if equipped_tool_uses.size() != slot_count:
		var previous_size: int = equipped_tool_uses.size()
		equipped_tool_uses.resize(slot_count)
		for slot_index in range(previous_size, slot_count):
			var tool_name: String = equipped_tools[slot_index]
			equipped_tool_uses[slot_index] = ToolInstance.get_max_uses(tool_name) if tool_name != "" else 0


# Nome dell'attrezzo nello slot, "" se vuoto o fuori range.
func get_equipped_tool(slot_index: int) -> String:
	_ensure_tool_slots()
	if slot_index < 0 or slot_index >= equipped_tools.size():
		return ""
	return equipped_tools[slot_index]


# Usi residui dell'attrezzo nello slot (2026-09-26, step 2), 0 se vuoto o fuori range.
func get_equipped_tool_uses(slot_index: int) -> int:
	if get_equipped_tool(slot_index) == "":
		return 0
	return equipped_tool_uses[slot_index]


# L'attrezzo dello slot come istanza ToolInstance (2026-09-26, step 2) — la forma con cui esce dalla
# cintura verso zaino o magazzino. {} se lo slot è vuoto.
func get_equipped_tool_instance(slot_index: int) -> Dictionary:
	if get_equipped_tool(slot_index) == "":
		return {}
	return ToolInstance.create(equipped_tool_uses[slot_index])


# Svuota la cintura e ne ritorna gli attrezzi come voci formato magazzino (2026-10-19, richiesta utente — attrezzi a
# terra alla morte, GameTimeService._kill_individual): pezzo a usi pieni = nuovo, pezzo usato = istanza con i suoi usi.
# Nessun ricalcolo della capacità: chi la chiama sta per togliere l'individuo dal roster.
func take_equipped_tools_as_entries() -> Dictionary:
	_ensure_tool_slots()
	var entries: Dictionary = {}
	for slot_index in equipped_tools.size():
		var tool_name: String = equipped_tools[slot_index]
		if tool_name == "":
			continue
		var instance := get_equipped_tool_instance(slot_index)
		_set_tool_slot(slot_index, "")
		if not ToolInstance.is_usable(instance):
			continue
		var entry: Dictionary = entries.get(tool_name, {"quantity": 0, "decay_fraction": 0.0})
		if ToolInstance.is_full(instance, ToolInstance.get_max_uses(tool_name)):
			entry["quantity"] = int(entry["quantity"]) + 1
		else:
			ToolInstance.add_instance_to_entry(entry, instance)
		entries[tool_name] = entry
	return entries


# Unico punto che scrive uno slot della cintura (nome + usi insieme, mai uno senza l'altro). `instance`
# vuota = pezzo nuovo (usi pieni). resource_name "" = svuota lo slot (usi 0). Chiamare dopo
# _ensure_tool_slots, con slot_index già validato dal chiamante.
func _set_tool_slot(slot_index: int, resource_name: String, instance: Dictionary = {}) -> void:
	equipped_tools[slot_index] = resource_name
	if resource_name == "":
		equipped_tool_uses[slot_index] = 0
	elif instance.is_empty():
		equipped_tool_uses[slot_index] = ToolInstance.get_max_uses(resource_name)
	else:
		equipped_tool_uses[slot_index] = ToolInstance.get_remaining_uses(instance)


static func is_tool_resource(resource_name: String) -> bool:
	var resource_rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	return resource_rules != null and not resource_rules.tool_categories.is_empty()


# Mezzo da traino (2026-10-23, travois): attrezzo con la categoria TOWING. Non va mai in cintura (vedi towed_resource).
static func is_towing_resource(resource_name: String) -> bool:
	var resource_rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	return resource_rules != null and resource_rules.tool_categories.has(TaskTypes.ToolCategory.TOWING)


# Attrezzo da cintura: un attrezzo che non sia un mezzo da traino.
static func is_belt_tool_resource(resource_name: String) -> bool:
	return is_tool_resource(resource_name) and not is_towing_resource(resource_name)


# Bonus di capacità che uno slot della cintura dà quando è VUOTO (HumanRules.
# carry_bonus_per_empty_tool_slot) — 0 senza regole risolvibili, coerente col fallback della capacità.
func _carry_bonus_per_empty_tool_slot() -> float:
	var human_rules := _get_human_rules()
	return human_rules.carry_bonus_per_empty_tool_slot if human_rules != null else 0.0


# Sposta UNA unità dell'attrezzo dallo zaino al primo slot libero della cintura. Controlli: la risorsa
# è un attrezzo, è nello zaino, c'è uno slot libero, e lo zaino resta entro la capacità ridotta
# (occupare uno slot toglie il suo bonus: senza questo controllo uno zaino quasi pieno finirebbe oltre
# il massimo). Ricalcola poi la capacità di trasporto. Ritorna true se lo spostamento è avvenuto.
func equip_tool_from_backpack(resource_name: String, game_data: GameData) -> bool:
	_ensure_tool_slots()
	if not is_belt_tool_resource(resource_name) or get_carried_quantity(resource_name) <= 0:
		return false
	var free_slot: int = equipped_tools.find("")
	if free_slot == -1:
		return false
	var resource_rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	var space_after: float = get_carried_space() - resource_rules.space_per_unit
	var capacity_after: float = max_carry_capacity - _carry_bonus_per_empty_tool_slot()
	if space_after > capacity_after:
		return false
	# Usi residui conservati (2026-09-26, step 2): esce dallo zaino l'unità più consumata (stesso ordine
	# del magazzino), con il suo stato — vale sia per il click dal pannello sia per il gate degli attrezzi.
	var units: Array = take_carried_tool_units(resource_name, 1)
	if units.is_empty():
		return false
	var tool_bonus_before := HumanCalculator.get_equipped_carry_bonus(equipped_tools)
	_set_tool_slot(free_slot, resource_name, units[0])
	_recalculate_carry_capacity_after_tool_change(game_data, -1, tool_bonus_before)
	return true


# Rimette nello zaino l'attrezzo dello slot. Controlli: slot pieno, varietà disponibile nello zaino
# (MAX_CARRIED_VARIETIES) e spazio sufficiente contando anche il bonus che lo slot, liberandosi,
# restituisce. Ricalcola poi la capacità di trasporto. Ritorna true se lo spostamento è avvenuto.
# L'attrezzo rientra con decay_fraction 0.0: gli attrezzi hanno day_durability -1 (non deperiscono).
func unequip_tool_to_backpack(slot_index: int, game_data: GameData) -> bool:
	var resource_name: String = get_equipped_tool(slot_index)
	if resource_name == "" or not can_carry_variety(resource_name):
		return false
	var resource_rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	var space_per_unit: float = resource_rules.space_per_unit if resource_rules != null else 0.0
	var capacity_after: float = max_carry_capacity + _carry_bonus_per_empty_tool_slot()
	if get_carried_space() + space_per_unit > capacity_after:
		return false
	# Usi residui conservati (2026-09-26, step 2): rientra nello zaino come istanza (come nuovo se a usi pieni).
	if not add_carried_tool_instance(resource_name, get_equipped_tool_instance(slot_index)):
		return false
	var tool_bonus_before := HumanCalculator.get_equipped_carry_bonus(equipped_tools)
	_set_tool_slot(slot_index, "")
	_recalculate_carry_capacity_after_tool_change(game_data, 1, tool_bonus_before)
	return true


# --- Cintura <-> magazzino, senza passare dallo zaino (2026-09-25, richiesta utente — task di
# equipaggiamento dal pannello: RetrieveAction/UnloadAction in modalità "slot della cintura") ---

# Slot in cui un attrezzo preso direttamente da un magazzino può entrare: `preferred_slot` se è vuoto,
# altrimenti il primo slot libero; -1 se non è un attrezzo, se la cintura è piena, o se occupare uno
# slot (che toglie il suo bonus di capacità) porterebbe lo zaino attuale oltre il massimo.
func find_slot_for_direct_equip(resource_name: String, preferred_slot: int) -> int:
	_ensure_tool_slots()
	if not is_belt_tool_resource(resource_name):
		return -1
	var slot: int = -1
	if preferred_slot >= 0 and preferred_slot < equipped_tools.size() and equipped_tools[preferred_slot] == "":
		slot = preferred_slot
	else:
		slot = equipped_tools.find("")
	if slot == -1:
		return -1
	if get_carried_space() > max_carry_capacity - _carry_bonus_per_empty_tool_slot():
		return -1
	return slot


# Mette l'attrezzo nello slot (già verificato con find_slot_for_direct_equip) e aggiorna la capacità.
# `instance` (2026-09-26, step 2): lo stato dell'unità presa dal magazzino (BuildingStorageService.
# withdraw_tool_units); vuota = pezzo nuovo, usi pieni.
func equip_tool_direct(resource_name: String, slot_index: int, game_data: GameData, instance: Dictionary = {}) -> bool:
	if get_equipped_tool(slot_index) != "" or slot_index < 0 or slot_index >= equipped_tools.size():
		return false
	if is_towing_resource(resource_name):
		return false
	var tool_bonus_before := HumanCalculator.get_equipped_carry_bonus(equipped_tools)
	_set_tool_slot(slot_index, resource_name, instance)
	_recalculate_carry_capacity_after_tool_change(game_data, -1, tool_bonus_before)
	return true


# Toglie l'attrezzo dallo slot SENZA metterlo nello zaino (il chiamante lo ha già depositato altrove,
# leggendone prima lo stato con get_equipped_tool_instance) e aggiorna la capacità. Ritorna il nome
# tolto, "" se lo slot era vuoto.
func take_equipped_tool(slot_index: int, game_data: GameData) -> String:
	var resource_name: String = get_equipped_tool(slot_index)
	if resource_name == "":
		return ""
	var tool_bonus_before := HumanCalculator.get_equipped_carry_bonus(equipped_tools)
	_set_tool_slot(slot_index, "")
	_recalculate_carry_capacity_after_tool_change(game_data, 1, tool_bonus_before)
	return resource_name


# Toglie UN uso all'attrezzo dello slot (2026-09-26, attrezzi come istanze — step 3, chiamata da
# ToolGateService.consume_tool_uses). A 0 usi l'attrezzo si rompe: sparisce dallo slot senza lasciare
# nulla e la capacità di trasporto si aggiorna come per qualunque slot liberato. Ritorna true se si è
# rotto. No-op (false) per uno slot vuoto o per un attrezzo con max_uses <= 0 (non si usura).
# Attrezzo perso (2026-11-18: la cavezza resta al collo dell'animale scappato, LedAnimalService): lo slot si svuota, come
# a usi finiti. false se lo slot era vuoto.
func lose_equipped_tool(slot_index: int, game_data: GameData) -> bool:
	if get_equipped_tool(slot_index) == "":
		return false
	var tool_bonus_before := HumanCalculator.get_equipped_carry_bonus(equipped_tools)
	_set_tool_slot(slot_index, "")
	_recalculate_carry_capacity_after_tool_change(game_data, 1, tool_bonus_before)
	return true


func consume_equipped_tool_use(slot_index: int, game_data: GameData) -> bool:
	var resource_name: String = get_equipped_tool(slot_index)
	if resource_name == "" or ToolInstance.get_max_uses(resource_name) <= 0:
		return false
	equipped_tool_uses[slot_index] -= 1
	if equipped_tool_uses[slot_index] > 0:
		return false
	var tool_bonus_before := HumanCalculator.get_equipped_carry_bonus(equipped_tools)
	_set_tool_slot(slot_index, "")
	_recalculate_carry_capacity_after_tool_change(game_data, 1, tool_bonus_before)
	return true


# Il bonus di capacità dipende dagli slot vuoti e dagli attrezzi in cintura: stesso ricalcolo completo del giro
# giornaliero (fascia d'età dall'Era corrente, per questo serve game_data). Senza game_data (es. equipaggiamento
# automatico dentro una ProduceAction in attesa di attrezzi, che non lo possiede) si corregge la capacità corrente:
# del bonus di uno slot (`empty_slot_delta` = +1 se uno slot si è liberato, -1 se è stato occupato) e della
# variazione del bonus degli attrezzi (2026-09-27, sacca di pelle: `tool_bonus_before` = HumanCalculator.
# get_equipped_carry_bonus PRIMA del cambio). Il ricalcolo giornaliero riallinea comunque tutto.
func _recalculate_carry_capacity_after_tool_change(game_data: GameData, empty_slot_delta: int, tool_bonus_before: float) -> void:
	if game_data != null:
		HumanCarryCapacityIndividualService.recalculate_max_carry_capacity(self, game_data)
	else:
		max_carry_capacity += float(empty_slot_delta) * _carry_bonus_per_empty_tool_slot()
		max_carry_capacity += HumanCalculator.get_equipped_carry_bonus(equipped_tools) - tool_bonus_before


# --- Mezzo da traino (2026-10-23, richiesta utente — travois) — vedi towed_resource ---

func is_towing() -> bool:
	return towed_resource != ""


# carry_capacity_bonus del mezzo trainato, 0 senza mezzo.
func get_towed_carry_bonus() -> float:
	if towed_resource == "":
		return 0.0
	var resource_rules := CaloricCalculator.get_caloric_source_rules(towed_resource)
	return resource_rules.carry_capacity_bonus if resource_rules != null else 0.0


# Aggancia il mezzo (già tolto dal deposito con la sua istanza; vuota = nuovo, usi pieni). False se ne traina già uno o
# se la risorsa non è un mezzo da traino.
func attach_towed(resource_name: String, instance: Dictionary, game_data: GameData) -> bool:
	if towed_resource != "" or not is_towing_resource(resource_name):
		return false
	var bonus_before := get_towed_carry_bonus()
	towed_resource = resource_name
	towed_instance = ToolInstance.normalized(instance) if not instance.is_empty() else ToolInstance.create(ToolInstance.get_max_uses(resource_name))
	_recalculate_carry_capacity_after_towed_change(game_data, bonus_before)
	return true


# Sgancia il mezzo e ne restituisce l'istanza (il chiamante lo deposita); {} se non ne trainava.
func detach_towed(game_data: GameData) -> Dictionary:
	if towed_resource == "":
		return {}
	var instance := towed_instance
	var bonus_before := get_towed_carry_bonus()
	towed_resource = ""
	towed_instance = {}
	_recalculate_carry_capacity_after_towed_change(game_data, bonus_before)
	return instance


# Toglie `uses` usi al mezzo (1 per viaggio carico, 2 se riportato a un magazzino). A 0 si rompe: sparisce e la capacità
# si aggiorna. Ritorna true se si è rotto. No-op per un mezzo con max_uses <= 0.
func consume_towed_use(uses: int, game_data: GameData) -> bool:
	if towed_resource == "" or ToolInstance.get_max_uses(towed_resource) <= 0:
		return false
	var remaining: int = ToolInstance.get_remaining_uses(towed_instance) - uses
	towed_instance[ToolInstance.KEY_REMAINING_USES] = remaining
	if remaining > 0:
		return false
	detach_towed(game_data)
	return true


# Stesso schema di _recalculate_carry_capacity_after_tool_change: ricalcolo completo con game_data, altrimenti correzione
# della capacità corrente con la differenza di bonus.
func _recalculate_carry_capacity_after_towed_change(game_data: GameData, bonus_before: float) -> void:
	if game_data != null:
		HumanCarryCapacityIndividualService.recalculate_max_carry_capacity(self, game_data)
	else:
		max_carry_capacity += get_towed_carry_bonus() - bonus_before


# --- Vestiario (2026-10-11, richiesta utente) — vedi equipped_apparel ---

# Porta i due array a ApparelSlot.size() posti, senza toccare quelli già occupati. Un posto pieno senza istanza
# (non dovrebbe capitare) riparte da capo nuovo.
func _ensure_apparel_slots() -> void:
	var slot_count: int = ApparelSlot.size()
	if equipped_apparel.size() != slot_count:
		equipped_apparel.resize(slot_count)
	if equipped_apparel_instances.size() != slot_count:
		var previous_size: int = equipped_apparel_instances.size()
		equipped_apparel_instances.resize(slot_count)
		for slot_index in range(previous_size, slot_count):
			var apparel_name: String = equipped_apparel[slot_index]
			equipped_apparel_instances[slot_index] = ToolInstance.create(ToolInstance.get_max_uses(apparel_name)) if apparel_name != "" else {}


static func is_apparel_resource(resource_name: String) -> bool:
	var resource_rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	return resource_rules != null and resource_rules.category == SecondaryResourceTypes.Category.APPAREL


# Il capo `resource_name` va in questo slot (apparel_kind giusto), a prescindere che lo slot sia libero.
static func can_wear_in_slot(resource_name: String, slot_index: int) -> bool:
	if not is_apparel_resource(resource_name) or not APPAREL_SLOT_KIND.has(slot_index):
		return false
	var resource_rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	return int(resource_rules.apparel_kind) == int(APPAREL_SLOT_KIND[slot_index])


# Nome del capo nello slot, "" se vuoto o fuori range.
func get_equipped_apparel(slot_index: int) -> String:
	_ensure_apparel_slots()
	if slot_index < 0 or slot_index >= equipped_apparel.size():
		return ""
	return equipped_apparel[slot_index]


# Istanza del capo nello slot (copia indipendente, con consumo e deperimento congelato), {} se vuoto.
func get_equipped_apparel_instance(slot_index: int) -> Dictionary:
	if get_equipped_apparel(slot_index) == "":
		return {}
	return ToolInstance.normalized(equipped_apparel_instances[slot_index])


# Unico punto che scrive uno slot del vestiario (nome + istanza insieme). `instance` vuota = capo nuovo (consumo
# pieno, deperimento 0). resource_name "" = svuota lo slot. Chiamare dopo _ensure_apparel_slots, slot già validato.
func _set_apparel_slot(slot_index: int, resource_name: String, instance: Dictionary = {}) -> void:
	equipped_apparel[slot_index] = resource_name
	_apparel_walk_multiplier_dirty = true
	if resource_name == "":
		equipped_apparel_instances[slot_index] = {}
	elif instance.is_empty():
		equipped_apparel_instances[slot_index] = ToolInstance.create(ToolInstance.get_max_uses(resource_name))
	else:
		equipped_apparel_instances[slot_index] = ToolInstance.normalized(instance)


# Slot in cui il capo può entrare: `preferred_slot` se è del tipo giusto e libero, altrimenti il primo slot libero
# del tipo giusto (per i polsi il primo dei due libero); -1 se nessuno.
func find_apparel_slot_for(resource_name: String, preferred_slot: int = -1) -> int:
	_ensure_apparel_slots()
	if preferred_slot >= 0 and preferred_slot < equipped_apparel.size() \
			and equipped_apparel[preferred_slot] == "" and can_wear_in_slot(resource_name, preferred_slot):
		return preferred_slot
	for slot_index in range(equipped_apparel.size()):
		if equipped_apparel[slot_index] == "" and can_wear_in_slot(resource_name, slot_index):
			return slot_index
	return -1


# Indossa UN capo preso dallo zaino (il più consumato per primo, come per gli attrezzi) nel suo slot, con il suo
# stato: consumo invariato (pieno se nuovo) e deperimento congelato. Togliere un capo dallo zaino libera solo spazio:
# nessun controllo di capacità. Ritorna true se è avvenuto.
func equip_apparel_from_backpack(resource_name: String, preferred_slot: int = -1) -> bool:
	if get_carried_quantity(resource_name) <= 0:
		return false
	var slot_index: int = find_apparel_slot_for(resource_name, preferred_slot)
	if slot_index == -1:
		return false
	var units: Array = take_carried_tool_units(resource_name, 1)
	if units.is_empty():
		return false
	_set_apparel_slot(slot_index, resource_name, units[0])
	return true


# Toglie il capo dello slot e lo rimette nello zaino con il suo stato (il deperimento riparte da dove era congelato).
# Controlli: varietà e spazio nello zaino. Ritorna true se è avvenuto.
func unequip_apparel_to_backpack(slot_index: int) -> bool:
	var resource_name: String = get_equipped_apparel(slot_index)
	if resource_name == "" or not can_carry_variety(resource_name):
		return false
	var resource_rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	var space_per_unit: float = resource_rules.space_per_unit if resource_rules != null else 0.0
	if get_carried_space() + space_per_unit > max_carry_capacity:
		return false
	if not add_carried_tool_instance(resource_name, get_equipped_apparel_instance(slot_index)):
		return false
	_set_apparel_slot(slot_index, "")
	return true


# Indossa un capo arrivato direttamente da un magazzino (RetrieveAction in modalità vestiario, passo successivo).
# Slot libero e del tipo giusto. `instance` vuota = capo nuovo.
func equip_apparel_direct(resource_name: String, slot_index: int, instance: Dictionary = {}) -> bool:
	if get_equipped_apparel(slot_index) != "" or not can_wear_in_slot(resource_name, slot_index):
		return false
	_set_apparel_slot(slot_index, resource_name, instance)
	return true


# Toglie il capo dallo slot SENZA metterlo nello zaino (il chiamante lo ha già depositato altrove, leggendone prima
# l'istanza con get_equipped_apparel_instance). Ritorna il nome tolto, "" se lo slot era vuoto.
func take_equipped_apparel(slot_index: int) -> String:
	var resource_name: String = get_equipped_apparel(slot_index)
	if resource_name != "":
		_set_apparel_slot(slot_index, "")
	return resource_name


# Toglie UN giorno di consumo al capo dello slot (una volta al giorno, servizio dell'usura). A 0 il capo è consumato:
# sparisce senza lasciare nulla. Ritorna true se si è consumato. No-op per uno slot vuoto o un capo con max_uses <= 0.
func consume_apparel_day(slot_index: int) -> bool:
	var resource_name: String = get_equipped_apparel(slot_index)
	if resource_name == "" or ToolInstance.get_max_uses(resource_name) <= 0:
		return false
	var instance: Dictionary = equipped_apparel_instances[slot_index]
	instance[ToolInstance.KEY_REMAINING_USES] = ToolInstance.get_remaining_uses(instance) - 1
	if ToolInstance.is_usable(instance):
		return false
	_set_apparel_slot(slot_index, "")
	return true


# Bambini e vestiario (2026-10-11, richiesta utente): INFANT e CHILD si danno per vestiti "di recupero" (vestiti vecchi,
# pelli riciclate) — non ricevono capi di partenza, non hanno bonus né malus dal vestiario, non compaiono nella campanella
# "Senza vestito" e nel pannello la figura del vestiario è attenuata. Il vestiario del villaggio si usa
# dall'adolescenza in su. Fascia d'età dalle durate dell'era, come altrove (HumanCalculator.get_age_band).
static func is_apparel_age_band(age_band: HumanTypes.AgeBand) -> bool:
	return age_band != HumanTypes.AgeBand.INFANT and age_band != HumanTypes.AgeBand.CHILD


# Età dal compleanno vero (2026-11-09). today = giorno assoluto (GameData.get_absolute_day). get_age è l'età esatta con la
# virgola (fasce d'età: si cambia fascia il giorno giusto), get_age_years gli anni compiuti (età mostrata, regole intere).
func get_birth_absolute_day() -> int:
	return birth_year_virtual * GameData.DAYS_PER_YEAR + birth_day


func get_age(today: int) -> float:
	return float(today - get_birth_absolute_day()) / float(GameData.DAYS_PER_YEAR)


func get_age_years(today: int) -> int:
	return floori(get_age(today))


# Nascita per chi entra in partita con un'età già decisa (fondatori, visitatori): compleanno a caso, e anno di nascita
# scelto in modo che oggi abbia esattamente age_years anni compiuti.
func set_birth_for_age(today: int, age_years: int) -> void:
	var birth_absolute_day := today - age_years * GameData.DAYS_PER_YEAR - randi() % GameData.DAYS_PER_YEAR
	birth_year_virtual = floori(float(birth_absolute_day) / float(GameData.DAYS_PER_YEAR))
	birth_day = posmod(birth_absolute_day, GameData.DAYS_PER_YEAR)


func uses_village_apparel_at(durations_male: Array[float], durations_female: Array[float], today: int) -> bool:
	return is_apparel_age_band(HumanCalculator.get_age_band(durations_male, durations_female, sex, get_age(today)))


# Stessa domanda con le durate e l'anno della partita; true se game_data manca (nessuna esenzione senza dati).
func uses_village_apparel(game_data: GameData) -> bool:
	if game_data == null:
		return true
	return uses_village_apparel_at(
		game_data.era_effective_age_band_durations_male, game_data.era_effective_age_band_durations_female,
		game_data.get_absolute_day()
	)


# Capi di partenza (STARTING_APPAREL), nuovi, negli slot ancora liberi: pipottini della partita iniziale e famiglie in
# arrivo, solo dall'adolescenza in su (i bambini hanno vestiti di recupero, vedi is_apparel_age_band).
func equip_starting_apparel(durations_male: Array[float], durations_female: Array[float], today: int) -> void:
	if not uses_village_apparel_at(durations_male, durations_female, today):
		return
	_ensure_apparel_slots()
	for slot_index in STARTING_APPAREL:
		var resource_name := String(STARTING_APPAREL[slot_index])
		if equipped_apparel[slot_index] == "" and can_wear_in_slot(resource_name, slot_index):
			_set_apparel_slot(slot_index, resource_name)


# Attrezzi (2026-09-26, step 2): stesso ordine di take_carried_tool_units (prima le istanze più consumate),
# ma lo stato delle unità tolte va perso — chi deve conservarlo usa take_carried_tool_units.
func remove_carried_resource(resource_name: String, quantity: int) -> int:
	if ToolInstance.uses_instances(resource_name):
		return take_carried_tool_units(resource_name, quantity).size()
	var current_quantity: int = get_carried_quantity(resource_name)
	if quantity <= 0 or current_quantity <= 0:
		return 0
	var removed: int = mini(quantity, current_quantity)
	var remaining: int = current_quantity - removed
	if remaining <= 0:
		carried_resources.erase(resource_name)
	else:
		carried_resources[resource_name] = {"quantity": remaining, "decay_fraction": get_carried_decay_fraction(resource_name)}
	return removed
