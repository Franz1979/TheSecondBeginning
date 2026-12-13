class_name GameData
extends RefCounted

const DAYS_PER_YEAR := 365

# Giorno di partenza di una nuova partita (2026-09-19, richiesta utente): 220 = meta' estate
# (SUMMER = 182..272, vedi SeasonCalculator), non piu' 0 = inizio inverno. Costante separata dal default
# di current_day cosi' chi ha bisogno della stagione iniziale (es. il default di
# MicroCellRenderer.current_season) la deriva da qui invece di duplicare la stagione a mano. I
# salvataggi portano il proprio current_day (GameLoadService), quindi non sono toccati.
const START_DAY := 220

var year: int = 0
var current_day: int = START_DAY # 0..DAYS_PER_YEAR-1
# Quanti giorni con controllo stagionale sono passati nella partita: la vegetazione può cambiare solo lì. Confrontato con
# MacroCellState.vegetation_layout_checkpoint per riusare la disposizione di una cella riattivata.
var vegetation_checkpoint_count: int = 0
# Registro per giorno degli eventi umani programmati (2026-11-09): non salvato, ricostruito dai campi
# scheduled_* degli individui da GameTimeService.connect_to_clock. Vedi HumanEventSchedule.
var human_event_schedule := HumanEventSchedule.new()

# Era geologico/tecnologica corrente (richiesta utente, 2026-09-04) — GLOBALE alla partita per
# ora (un solo current_era_name per l'intera GameData, non uno per Folk), coerentemente col fatto
# che oggi esiste un solo Folk simulato (il player). Potrà diventare per-Folk (spostato su Folk
# stesso, chiave di un Dictionary, o simile) quando servirà far progredire fazioni indipendenti a
# ritmi diversi — non prima, nessuna astrazione anticipata qui. Scritto SOLO dal default per ora:
# nessun trigger di avanzamento tech→era esiste ancora (vedi set_current_era sotto, il punto
# d'ingresso pronto per quella futura logica, non ancora chiamato da nessuno).
var current_era_name: String = "paleolithic"

# Cache delle durate effettive delle age band (HumanRules.age_band_durations_male/female ×
# EraRules.longevity_multiplier_by_age dell'Era corrente, vedi EraCalculator.
# compute_effective_age_band_durations) — persistita insieme a current_era_name invece di essere
# ricalcolata ogni anno: il calcolo stesso è banale, ma tenerlo cachato invece che inline evita che
# ogni chiamante debba conoscere sia HumanRules CHE EraRules solo per leggere una durata — gli
# basta questa cache già risolta. Consumata da HumanSeedingService (semina) e HumanCalculator.
# get_age_band (display/aging — collegato 2026-09-04, richiesta utente: PRIMA restava sempre vuoto,
# nessuno chiamava mai set_current_era, vedi lì). Stessa indicizzazione posizionale di HumanRules.
# age_band_durations_male/female (0=INFANT..5=OLD, ESTESO 2026-09-12 per INFANT).
var era_effective_age_band_durations_male: Array[float] = []
var era_effective_age_band_durations_female: Array[float] = []

# Opzioni scelte in NewGameOptionsMenu e difficolta' risultante, valorizzate UNA SOLA VOLTA in
# WorldScene._populate_new_world al momento della creazione di QUESTA partita — mai piu'
# modificate dopo. Non alimentano nessuna logica di simulazione: solo statistica (poter vedere a
# posteriori, su un campione di salvataggi, che opzioni/difficolta' scelgono davvero i
# giocatori). starting_difficulty_ratio e' il prodotto GREZZO dei tre moltiplicatori (vedi
# DifficultyCalculator.compute_difficulty_ratio) — MAI arrotondato, mai in percentuale qui:
# l'arrotondamento all'unita' percentuale e' solo per la barra in NewGameOptionsMenu, i dati
# salvati restano sempre il valore esatto. -1.0 = non applicabile (world_age_mode "CLASSIC").
var starting_world_age_mode: String = ""
var starting_animal_density: String = ""
var starting_population_size: String = ""
var starting_exclude_hostile_start: bool = false
var starting_resource_richness_preference: String = ""
# A differenza dei campi sopra (puramente statistici), questo e' predisposto per un consumo
# FUTURO reale: quando esistera' un punto che deve sapere con quanti individui il player inizia
# la partita (modulo player, non ancora implementato), leggera' questo valore invece di
# ricalcolarlo. Oggi alimenta solo DifficultyCalculator, nessuna differenza pratica.
var starting_group_size_preference: String = ""
# Nome del popolo scelto a inizio partita (2026-10-12) — "" = casuale. Non salvato: serve solo alla semina, poi
# vive in Folk.name (già persistito).
var starting_folk_name: String = ""
# A differenza dei campi puramente statistici sopra, questo alimenta DAVVERO
# FirstStartMacroCellSelectionService (vedi GameScene._ready()), esattamente come
# starting_exclude_hostile_start/
# starting_resource_richness_preference — non e' solo una statistica.
var starting_guarantee_animal_presence: bool = false
# Stesso trattamento di starting_guarantee_animal_presence sopra (2026-09-08, richiesta utente) —
# alimenta DAVVERO FirstStartMacroCellSelectionService (vedi GameScene._ready()), non e' solo una
# statistica.
var starting_guarantee_stone_presence: bool = false
var starting_difficulty_ratio: float = -1.0

# Coordinate della macrocella "sede" del player nella futura vista GameScene (vista principale
# player su una singola macrocella, non ancora implementata). -1 = mai inizializzata: GameScene
# la interpreta come segnale per invocare FirstStartMacroCellSelectionService la primissima
# volta. Vivono qui e non in GameSettings (che è tutto stato di sola sessione, mai scritto nel
# salvataggio — vedi i suoi commenti) perché "il player ha già scelto la sua macrocella" è un
# fatto che appartiene a QUESTA partita salvata e deve sopravvivere a save/load, non solo alla
# sessione corrente. Nessun bool separato: l'esistenza di una coordinata valida è già il segnale.
var player_macro_cell_x: int = -1
var player_macro_cell_y: int = -1

# Id dell'HumanIndividual che era il bersaglio di movimento/streaming corrente (GameScene.
# individual) al momento del salvataggio/cambio-scena — richiesta utente, 2026-09-02 (persistenza
# Folk/HumanIndividual). Sostituisce player_micro_x/y (RIMOSSI, ridondanti
# ora: la posizione di OGNI individuo, bersaglio incluso, viaggia già dentro l'array persistito di
# HumanIndividual — vedi GameSaveService/GameLoadService, sezione "human"). -1 = nessun individuo
# umano persistito in questa partita (mai il caso oggi che il player esista, ma sentinella comunque
# coerente con la convenzione già in uso nel file). GameScene lo usa per ripristinare `individual`
# sul MEDESIMO membro del gruppo invece che sempre sul primo dell'array.
var player_individual_id: int = -1

# Zoom della Camera2D di GameScene (Camera2D.zoom.x == .y sempre in questo progetto — vedi
# CameraController, lo scroll/le scorciatoie +/- applicano sempre lo stesso delta a entrambi gli
# assi — quindi un solo float basta, a differenza di camera_x/y sotto che sono davvero 2D). -1.0
# = mai valorizzato: GameScene lascia lo zoom di default della .tscn (partita nuova, o save
# precedente l'introduzione di questo campo).
var camera_zoom: float = -1.0
# Distanza della camera 3D dal punto guardato (2026-12-02, richiesta utente: al caricamento il 3D partiva sempre dal
# massimo, perché ricavava la distanza dallo zoom 2D, fermo mentre si gioca in 3D). Scritta da Camera3DController a ogni
# zoom; -1.0 = mai valorizzata (partita nuova o salvataggio precedente): la camera parte dalla sua distanza predefinita.
var camera_3d_distance: float = -1.0

# Posizione della Camera2D di GameScene, in pixel — lo "sgancio camera-player" anticipato nel
# commento sopra (Step 3 del piano movimento indipendente, 2026-09-02: la camera non segue più
# nessun individuo, quindi la sua posizione non è più derivabile da quella di chi la seguiva e va
# persistita per conto proprio). camera_position_saved (booleano esplicito, non il sentinel -1.0
# usato altrove in questo file) segnala "mai valorizzato" — a differenza di player_macro_cell_x/y,
# che vivono in un intervallo stretto e sempre non negativo, CameraController non ha alcun limite
# di pan (vedi la nota "Camera bounds deferred" — memoria di progetto): camera_x/y possono quindi
# legittimamente essere negativi o qualunque valore, rendendo -1.0 un sentinel ambiguo qui.
var camera_x: float = 0.0
var camera_y: float = 0.0
var camera_position_saved: bool = false

# Id dei DiscoveryHintRules già scattati in questa partita (2026-09-28, richiesta utente — sostituisce il vecchio
# bool thought_building_tech_tree_shown, migrato in GameLoadService): una scoperta si mostra una volta per partita.
# Vedi DiscoveryHintService.
var seen_discovery_hints: Array[String] = []

# Punti addomesticazione per specie domestica (2026-10-26, richiesta utente): species_name (es. "dog") -> int.
# Specie mai toccata = chiave assente = 0. Scritti solo da DomesticationPointsService.
var domestication_points: Dictionary = {}
# Specie domestiche che hanno già superato la soglia almeno una volta: la prima addomesticazione (e la sua scoperta)
# scatta una sola volta, anche se i punti poi scendono e risalgono.
var domesticated_species: Array[String] = []
# Anno (GameData.year) della prima addomesticazione per specie (2026-11-07, richiesta utente: la carta del pannello lo
# mostra). Salvataggi più vecchi: chiave assente, la carta non dice l'anno. Scritto solo da DomesticationPointsService.
var domestication_years: Dictionary = {}
# Specie domestiche (animali e piante) presenti al controllo di ieri (2026-11-17, DomesticExtinctionService): l'avviso di
# estinzione esce al passaggio da presente ad assente. Salvato; save precedenti: vuoto (il primo giorno registra soltanto).
var domestic_species_present: Array[String] = []
# Contatori di debug di caccia e trappole per anno (2026-11-15, «caccia grossi animali»): str(anno) -> dati. Scritti solo
# da HuntTrapStatsService, letti da HuntTrapStatsPanel. Salvato.
var hunt_trap_stats: Dictionary = {}
# Unità raccolte non ancora diventate un punto (2026-11-13, piante: DomesticPlantRules.harvested_units_per_point, 1 punto
# ogni 10 once di semi): specie -> resto. Scritto solo da DomesticPlantCalculator.units_to_points. Salvato.
var domestication_harvest_units: Dictionary = {}# Once raccolte da terra non ancora diventate una microcella alla Fossa (2026-11-13, PitSowingService): dal 2026-11-15
# una per risorsa (nome -> once), soglia in SecondaryResourceRules.pit_sowing_units. Salvato.
var pit_sowing_units: Dictionary = {}
# Semi tenuti per l'orto (2026-12-10, richiesta utente): risorse selvatiche (nome -> true) che la zuppa non usa. Spunta
# "Tieni i semi per l'orto" sulla carta della specie nel pannello delle Addomesticazioni (HomeSoupService.soup_seed_names).
# Salvato.
var soup_kept_seeds: Dictionary = {}
# Specie domestiche scoperte (2026-11-12, addomesticazione per cattura viva, passo C): il primo animale vivo arrivato in
# una tettoia rivela la specie nel pannello delle Addomesticazioni (prima è una scheda "?"). Il cane non ne ha bisogno.
# Scritto solo da DomesticationPointsService.discover_species.
var discovered_domestic_species: Array[String] = []
# Statistiche della cattività per specie domestica (2026-11-12, pannello delle Addomesticazioni):
# {specie: {"captured": arrivati vivi in tettoia, "died": morti in un edificio, "born": nati in cattività}}.
# Scritte solo da KeptAnimalService.count_stat.
var domestication_stats: Dictionary = {}
# Animali domestici seguiti uno per uno (cane, passo 1, 2026-11-03 — DomesticAnimalService). Salvati da GameSaveService
# ("domestic_animals"), insieme al prossimo id da assegnare.
var domestic_animals: Array[DomesticAnimal] = []
var next_domestic_animal_id: int = 1
# Giorni assoluti delle persone morte di fame non ancora "contate" da un animale morto, per specie domestica (cane, passo 6,
# DomesticAnimalLifeService.on_person_starved). Salvati.
var domestic_starvation_days: Dictionary = {}
# Per specie domestica (2026-11-06): giorno assoluto del primo arrivo dal branco (assente = non ancora addomesticata) e giorno
# in cui arriva da fuori il prossimo rimpiazzo (assente = nessuno in arrivo). Salvati.
var domestic_first_arrival_day: Dictionary = {}
var domestic_stray_due_day: Dictionary = {}
# Soglia "Macella oltre" per specie domestica (2026-11-14, pezzo 2): animali chiusi in tutte le tettoie oltre cui il WM ne fa
# macellare; assente o 0 = ∞. Salvata.
var domestic_slaughter_above: Dictionary = {}

func allocate_domestic_animal_id() -> int:
	var id := next_domestic_animal_id
	next_domestic_animal_id += 1
	return id

# Trappole montate sulla mappa (2026-11-07, capanna del trappoliere — PlacedTrap, TrapService). Salvate da GameSaveService
# ("placed_traps"), insieme al prossimo id. placed_traps_revision (non salvata) sale a ogni cambio: il disegno si aggiorna.
var placed_traps: Array[PlacedTrap] = []
var next_placed_trap_id: int = 1
var placed_traps_revision: int = 0
# Animali condotti con la cavezza (2026-11-18, LedAnimalService): in mano a qualcuno o legati dove si è fermato. Salvati
# ("led_animals"), col prossimo id.
var led_animals: Array[Dictionary] = []
var next_led_animal_id: int = 1
# Prede vive macellate oggi per mancanza di posto (2026-11-18, LiveCatchNoticeService): tipo di edificio -> {specie
# selvatica -> numero}. Svuotato ogni giorno dalla notifica; non salvato.
var live_catch_slaughtered_today: Dictionary = {}
# Trappole rotte, posti a riposo (2026-11-07, SecondaryResourceRules.trap_rest_days): {"id", "trap_name", "macro_x",
# "macro_y", "lot_x", "lot_y", "broken_day"} JSON-nativi; tolte da TrapService.advance_daily alla scadenza. Salvate
# ("broken_traps"); il disegno segue placed_traps_revision.
var broken_traps: Array[Dictionary] = []
# Lacci (2026-11-09, SnareService): passaggi del giorno ("area|specie" -> ore) e disturbi dopo una cattura ("area|specie" ->
# {"until_day", "species", "macro_x", "macro_y", "rect": [x, y, w, h]}), salvati. snare_sample_slot (ultima ora contata,
# giorno × 24 + ora) non salvata.
var snare_passages: Dictionary = {}
var snare_disturbances: Dictionary = {}
var snare_sample_slot: int = -1
# Spinta verso le fosse (2026-11-14, richiesta utente — PitDriveService). pit_drive_enabled: regola del WM "Spingi le prede
# grosse verso le fosse", spenta di partenza, salvata. Non salvate: pit_drive_candidates (id zona -> {"species",
# "distance"}, rifatte ogni ora di gioco da PitDriveService.refresh) e pit_drive_last ("zona|specie" -> giorno dell'ultima
# spinta, per non rispingere la stessa specie verso la stessa zona per qualche giorno).
var pit_drive_enabled: bool = false
var pit_drive_candidates: Dictionary = {}
var pit_drive_last: Dictionary = {}
# Regola del WM "Trappole per zona" (2026-11-07): trappole volute in ogni zona del loro lavoro, per tipo di trappola
# (nome -> numero; assente o 0 = nessuna). Una zona può avere il proprio numero (WorkArea.trap_targets). Salvata.
var stock_traps_per_zone: Dictionary = {}
# Regola del WM "Semi nei campi" (2026-11-15, campi passo 3b — FieldSeedStockService): once da tenere nel capanno di ogni
# campo, per seme domestico (nome -> once; assente = FieldSeedStoreService.default_level). Salvata.
var stock_field_seeds: Dictionary = {}
# Registro della coltivazione (2026-12-08, scheda 🌾 — CultivationRecordService): specie -> annata (anno di semina, come
# stringa) -> "garden"/"field" -> {"sown", "sprouts", "mature", "reaped", "rotten", "harvest", "points"}. Ultime 10 annate.
# Salvato; vuoto nei salvataggi precedenti.
var cultivation_records: Dictionary = {}
# Regola del WM "Cura dei campi" (2026-11-15 — FieldFertilityService): rimedio (Remedy) sotto la soglia di fertilità
# (percento). Salvata.
var stock_field_care_remedy: int = FieldFertilityService.DEFAULT_REMEDY
var stock_field_care_threshold: int = FieldFertilityService.DEFAULT_THRESHOLD

func allocate_placed_trap_id() -> int:
	var id := next_placed_trap_id
	next_placed_trap_id += 1
	return id

# Gruppi di animali selvatici seguiti uno per uno (2026-10-26, richiesta utente — primo: il branco di lupi). Creati da
# WildAnimalGroupService.ensure_groups appena esiste un magazzino (dal 2026-10-28).
var wild_animal_groups: Array[WildAnimalGroup] = []
var next_wild_animal_group_id: int = 1
# Visite in corso di quei gruppi al villaggio (2026-10-28, lupi passo L1 — WildAnimalVisitService). Non salvate: al
# caricamento una visita in corso sparisce.
var wild_animal_visits: Array[WildAnimalVisit] = []
# Fauna selvatica ad hoc (2026-10-31, piano fauna passo 1a — WildFaunaService): riquadri delle specie già creati,
# chiave WildFaunaService.region_key -> WildFaunaRegion. Salvati (passo 4, "wild_fauna" nella sezione "game").
var wild_fauna: Dictionary = {}
# Registro delle mete abituali delle mandrie (2026-11-15, HerdHabitService): chiave "x,y:specie" -> Array di
# {"kind": "pascolo"|"acqua", "x": float, "y": float} (microcelle). Scelte una volta, poi sempre quelle. Salvato.
var herd_habit_goals: Dictionary = {}
# Microcelle da sgomberare (2026-11-15, ClearOrderService — pulsante "Rimuovi tutto" del pannello della microcella):
# chiave ClearOrderService.order_key -> {"macro_x", "macro_y", "x", "y", "kind"}. Salvate ("clear_orders").
# clear_orders_revision (non salvata) sale a ogni cambio: il segno sulla mappa si ridisegna.
var clear_orders: Dictionary = {}
var clear_orders_revision: int = 0
# Una mandria ha cambiato cella nel giro di oggi (WildFaunaService.tick_day): la scena ridisegna gli animali delle celle
# vive e lo rimette a false. Mai salvato.
var wild_fauna_moved: bool = false

# Ultimo absolute_day (vedi get_absolute_day sotto) in cui GameScene ha eseguito la pulizia
# periodica di FogOfWarMemory.last_seen_by_position (vedi FogOfWarMemory.prune_stale/
# GameScene._maybe_prune_fog_of_war_memories) — deve sopravvivere a save/load, altrimenti ogni
# ricaricamento farebbe ripartire il conteggio da zero, sfasando la cadenza reale rispetto a
# quanto tempo di gioco è davvero trascorso. Default 0 (non -1 come i sentinel sopra): "mai
# potato" equivale correttamente a "come se fosse stato potato al giorno 0 di questa partita",
# nessun caso speciale da gestire nel confronto (current_absolute_day - questo campo >= intervallo).
var fog_of_war_last_prune_absolute_day: int = 0
# Consigli strategici (2026-11-27, StrategicHintService): giorno assoluto dell'ultimo pensiero depositato (-1 = conteggio
# non ancora partito: partita nuova o salvataggio vecchio, parte dal primo giro giornaliero), id -> giorno dell'ultimo
# avviso. Salvati ("last_thought_day", "strategic_hint_last_shown").
var last_thought_day: int = -1
var strategic_hint_last_shown: Dictionary = {}

# Individui animali delle celle vive al momento del salvataggio (individui animali step 2) — solo
# per rendere identico "salva e ricarica": GameScene li scrive appena prima di salvare
# (_sync_animal_individuals_to_game_data) e al caricamento li ricostruisce nelle celle vive invece
# di rigenerarli dalla popolazione (_take_saved_animal_individuals), poi svuota questo campo.
# Soli tipi JSON-nativi: Array di {"macro_x", "macro_y", "individuals": [{"id", "species",
# "age_band", "x", "y"}]}. Vuoto = nessun individuo salvato (partita nuova o save precedente):
# gli individui si generano dalla popolazione come sempre.
var animal_individuals_by_cell: Array = []
# Prossimo id individuo animale (AnimalGroupRenderer._next_individual_id) al momento del
# salvataggio, così dopo un caricamento un id non viene mai riusato. 0 = non salvato (save
# precedente): il contatore della sessione resta com'è.
var next_animal_individual_id: int = 0

# Log grezzo di ogni morte umana (Step 8 del piano mortalità, 2026-09-05) — un Dictionary per
# evento (individual_id, name, sex, age_at_death, cause: DeathTypes.DeathCause, year, day,
# spouse_id), scritto da GameTimeService._apply_scheduled_human_deaths. NESSUNA statistica
# aggregata calcolata o salvata qui (life expectancy, distribuzione cause, ecc.): quella arriverà
# solo con un futuro pannello statistiche, calcolata al volo da questo array grezzo. Dictionary
# (non una classe DeathEvent dedicata) per coerenza con lo stile già in uso altrove nel progetto
# per record analoghi destinati al salvataggio (es. la sezione "human"."individuals" di
# GameSaveService) — ogni campo è un tipo JSON-nativo (int/String), nessuna conversione necessaria
# al salvataggio.
var death_events: Array[Dictionary] = []

# Log grezzo di ogni nascita (Step 2 piano statistiche, 2026-09-06) — stesso ruolo/stile/schema di
# death_events sopra: un Dictionary per evento (individual_id, mother_id, father_id, sex, year,
# day, child_survived, mother_survived), scritto da HumanBirthIndividualService._create_newborn
# (l'unico punto che crea davvero un neonato). child_survived/mother_survived SEMPRE true per ora
# (placeholder — non esiste ancora il tiro di sopravvivenza figlio/madre, arriverà in uno step
# successivo). Sostituiva un precedente total_births_recorded: int (contatore semplice, rimosso —
# birth_events.size() basta, stesso principio già seguito per le morti, che non hanno mai avuto un
# contatore separato oltre a death_events.size()).
var birth_events: Array[Dictionary] = []

# Snapshot annuale della popolazione umana totale (Step 3 piano statistiche, 2026-09-06) — year
# (int) -> conteggio individui vivi in quell'anno, un punto per anno, scritto da
# StatisticsSnapshotService.record_year_end (SEMPRE, non condizionato) per ogni anno che ROTOLA
# (1, 2, 3...) — l'anno 0 non rotola mai (è l'anno di partenza, non un rollover), quindi quel primo
# punto (il conteggio dei fondatori) è scritto UNA volta a parte da GameScene, nel bootstrap di una
# partita nuova (mai per una partita caricata/ripristinata). Due soli scrittori, entrambi "una
# tantum per quell'anno specifico", mai un terzo punto che li aggiorni. NON ricavabile in modo
# affidabile dai soli death_events/birth_events
# sopra (dipenderebbe dal numero di fondatori iniziali restare sempre corretto, fragile con
# un'eventuale futura immigrazione) — da qui un log dedicato invece di un calcolo derivato.
# Dictionary (chiave int), non Array[Dictionary] come death_events/birth_events sopra: qui la
# chiave stessa (l'anno) è il dato identificante, un Array di {"year":.., "count":..} sarebbe solo
# più verboso per lo stesso contenuto. ATTENZIONE persistenza: JSON non supporta chiavi non-
# stringa — GameSaveService.stringify converte le chiavi int in stringhe automaticamente,
# GameLoadService deve invece riconvertirle esplicitamente in int al caricamento (mai un
# .get(chiave_int, ...) diretto su un Dictionary appena fatto il parsing di un JSON, le sue chiavi
# sono sempre String finché qualcuno non le converte).
var population_snapshots: Dictionary = {}

# Anno (int) -> numero totale di edifici esistenti in quell'anno, un punto per anno (2026-09-12,
# richiesta utente — tab Statistiche/Edifici, grafico "numero di edifici nel tempo") — STESSO
# identico schema/STESSA identica ragione di population_snapshots sopra (Dictionary chiave int, non
# Array[Dictionary]: la chiave stessa è il dato identificante). Due soli scrittori: StatisticsSnapshotService.
# record_year_end scrive un punto per ogni anno che ROTOLA, record_year_zero scrive anche il punto anno 0 nel bootstrap
# di una partita nuova (0 edifici, coerente con population_snapshots[0] = fondatori scritto nello
# stesso punto). ATTENZIONE persistenza — stessa nota di population_snapshots: chiavi int
# convertite a String da JSON.stringify al salvataggio, riconvertite esplicitamente al caricamento.
var building_snapshots: Dictionary = {}

# Le stesse due serie per villaggio (2026-10-12, statistiche filtrabili per villaggio): Village.id (int) -> {anno (int) ->
# conteggio}. Scritte negli stessi punti delle serie totali sopra, a partire dall'anno in cui il villaggio esiste;
# stesse note di persistenza (chiavi int convertite a String da JSON, riconvertite al caricamento).
var village_population_snapshots: Dictionary = {}
var village_building_snapshots: Dictionary = {}
# Ricchezza di fine anno (2026-12-09, scheda Ricchezza delle statistiche, WealthService): parte ("goods"/"animals"/
# "buildings") -> {anno (int) -> valore (float)}. wealth_snapshots è il popolo (villaggi più ciò che non ne ha uno),
# village_wealth_snapshots lo stesso per Village.id (int). La ricchezza per abitante si ricava da population_snapshots.
# Stesse note di persistenza (chiavi int -> String in JSON).
var wealth_snapshots: Dictionary = {}
var village_wealth_snapshots: Dictionary = {}
# Valori assoluti R/C/P per villaggio a ogni cambio d'anno, dopo la crescita annuale (2026-10-12, scheda Influenza delle
# statistiche): Village.id (int) -> {InfluenceService.InfluenceType (int) -> {anno (int) -> valore (float)}}. Il popolo
# è la somma dei villaggi, calcolata dal pannello. Stesse note di persistenza (chiavi int -> String in JSON).
var village_influence_snapshots: Dictionary = {}
# Coesione per villaggio a ogni cambio d'anno, dopo il calo annuale (2026-10-14, VillageCohesionService): Village.id (int)
# -> {anno (int) -> valore (float)}. La popolazione è la media dei villaggi, calcolata dal pannello. Stesse note di
# persistenza (chiavi int -> String in JSON).
var village_cohesion_snapshots: Dictionary = {}
# Media dei parametri dei vivi a ogni cambio d'anno, in percentuale del massimo (2026-10-25, scheda Parametri delle
# statistiche, VitalsAverageService): parametro (String, VitalsAverageService.PARAMETERS) -> {anno (int) -> valore
# (float)}, e la stessa serie per villaggio, Village.id (int) -> {parametro -> {anno -> valore}}. Stesse note di
# persistenza (chiavi int -> String in JSON).
var vital_snapshots: Dictionary = {}
var village_vital_snapshots: Dictionary = {}
# Stesse due serie per le skill (2026-10-25, scheda Skill): skill (String, VitalsAverageService.SKILLS) -> {anno -> %}.
var skill_snapshots: Dictionary = {}
var village_skill_snapshots: Dictionary = {}
# Riti sociali in corso (2026-10-14, SocialRiteService — un record per edificio, formato in testa a SocialRiteService).
# Salvati; la chiave "_frame" è solo di sessione.
var active_social_rites: Array[Dictionary] = []
# Numero del prossimo rito sociale (2026-10-24, bugfix "banchetto con due organizzatori"): ogni rito ha il suo "uid" nel
# record e nello step delle task, così una task di un rito chiuso non vale per il successivo sullo stesso edificio.
var next_social_rite_uid: int = 1

# Istanze runtime del futuro sistema oggetti-scaduti (Step 2, 2026-09-05, res://gameplay/scripts/
# core/ExpiredObjectRules.gd — oggi solo DEAD_BODY) — un Dictionary per istanza nel mondo:
# object_type (ExpiredObjectTypes.ExpiredObjectType), individual_id (int, -1 = non applicabile;
# valorizzato per DEAD_BODY, riferimento all'individuo deceduto), position (Vector2),
# appeared_at_year/appeared_at_day (int). A differenza di death_events sopra, "position" NON è un
# tipo JSON-nativo — GameSaveService/GameLoadService lo appiattiscono in position_x/position_y per
# il salvataggio (stessa convenzione già usata per HumanIndividual.position), il campo qui a
# runtime resta un Vector2 vero, come richiesto.
#
# Nessuna comparsa reale/rimozione/visual in questo step — solo la struttura dati e
# ExpiredObjectCalculator.is_expired (query pura, nessuna scrittura qui dentro).
var expired_objects: Array[Dictionary] = []

# Prossimo id progressivo da assegnare a un HumanIndividual appena creato (fondatore o, in
# futuro, neonato di un BirthService) — vedi allocate_human_id sotto. A differenza di
# World.next_building_id (mai salvato come campo a sé, ricalcolato da
# GameLoadService come max(id ancora presenti nel save)+1), questo campo va salvato e ricaricato
# COSÌ COM'È (GameSaveService/GameLoadService, stesso trattamento di is_pregnant): un
# HumanIndividual morto sparisce dal roster vivo ma il suo id resta referenziato altrove
# (death_events, expired_objects, mother_id/father_id/partner_id dei superstiti) — ricalcolare
# "max(id ancora vivi)+1" dopo un caricamento potrebbe quindi riassegnare l'id di un morto a un
# neonato, violando la garanzia di unicità (confermato con l'utente, 2026-09-06).
# HumanSeedingService.seed_player_start chiama allocate_human_id() per OGNI individuo che crea
# (fondatori inclusi, un solo canale condiviso tra i tre percorsi GROUP/FAMILY/COUPLE) invece di
# generare id locali 1..N per conto proprio come faceva prima — un futuro BirthService chiamerà
# lo stesso allocatore per ogni neonato, mai un "max id + 1" calcolato al volo.
var next_human_id: int = 1

func allocate_human_id() -> int:
	var id := next_human_id
	next_human_id += 1
	return id

# Mucchi di risorse a terra (2026-09-26, ground drop — vedi GroundPile/GroundPileService), un solo mucchio
# per microcella. Salvati da GameSaveService ("ground_piles"), insieme al prossimo id da assegnare.
var ground_piles: Array[GroundPile] = []
# Eventi casuali programmati (2026-09-26, richiesta utente — gameplay/events/, RandomEventService): una voce per
# evento {"id": String, "absolute_day": int, "params": Dictionary}, solo tipi JSON-nativi. Salvati da
# GameSaveService ("scheduled_random_events"), applicati e rimossi da GameTimeService il giorno previsto.
var scheduled_random_events: Array[Dictionary] = []
# Incendio negli edifici in attesa (2026-11-28, BuildingFireEvent): il giorno estratto è arrivato ma nessun edificio era
# acceso; BuildingFireService riprova ogni ora di gioco finché uno si accende. Salvato.
var building_fire_pending: bool = false

# Stato dei lavori senza nessuno assegnato (2026-10-07, assegnazione compiti passo A — JobBoardService): chiave del lavoro,
# la stessa della scheda "In sospeso" (es. "build:12") -> "listed" (attivo, disponibile per chiunque) o "locked"
# (bloccato, fermo finché il giocatore non lo sblocca). Una chiave assente vale lo stato iniziale del suo tipo. Lo stato resta mentre
# qualcuno ci lavora, così un lavoro abbandonato torna dov'era; la voce si toglie quando il lavoro finisce o sparisce.
# Salvato da GameSaveService ("job_board_states"), solo String.
var job_board_states: Dictionary = {}
# Priorità della lista dei lavori (2026-10-08, JobBoardService): momento d'ingresso in coda di ogni lavoro (chiave ->
# giorni assoluti con la frazione, float), modo scelto (JobBoardService.PRIORITY_*) e ordine dei tipi per
# "Personalizzata" (vuoto = ordine iniziale). Salvati da GameSaveService ("job_board_entered_at",
# "job_board_priority_mode", "job_board_kind_order"); una partita senza questi dati parte da "Più adatto".
var job_board_entered_at: Dictionary = {}
var job_board_priority_mode: String = "best_fit"
var job_board_kind_order: Array[String] = []
# Soglia della riparazione automatica (2026-10-10, regole di assegnazione: "Ripara gli edifici sotto il …%"): dato della
# partita, salvato da GameSaveService ("job_board_auto_repair_percent"); partita nuova e salvataggi vecchi: 50
# (JobBoardService.AUTO_REPAIR_DEFAULT_PERCENT). Letto e scritto da JobBoardService.get/set_auto_repair_percent.
var job_board_auto_repair_percent: int = 50
# Sgombero automatico delle macerie (2026-10-10, regole di assegnazione: "Sgombera sempre le macerie"): dato della partita,
# salvato da GameSaveService ("job_board_auto_clear_rubble"); partita nuova e salvataggi vecchi: spento.
var job_board_auto_clear_rubble: bool = false
# Livelli minimi delle scorte (2026-10-10, cassetto "Gestione scorte"): nome risorsa -> livello (int > 0; assente =
# nessun livello) e livello del cibo in giorni di autonomia (0 = nessuno). Salvati da GameSaveService
# ("stock_min_levels", "stock_min_food_days"); partita nuova e salvataggi vecchi: nessun livello. Dal 2026-10-11 i
# livelli dei materiali grezzi raccolti, tagliati o estratti fanno nascere ordini (WarehouseManagerService.request_stock, ordini
# in drawer_orders con la chiave StockRequestService.ORDER_KEY); gli altri e i giorni del cibo restano solo visivi.
var stock_min_levels: Dictionary = {}
var stock_min_food_days: int = 0
# Massimi per risorsa (2026-10-18, richiesta utente — Fossa dei rifiuti): nome -> int > 0 (assente = nessun massimo), per
# tutto il villaggio, mai sotto il minimo. Oltre, all'Inventario il gestore delle scorte ordina di portare l'eccedenza in
# una Fossa (WarehouseManagerService._request_waste). Salvati come "stock_max_levels".
var stock_max_levels: Dictionary = {}
# Regole di stoccaggio (2026-10-11, cassetto "Gestione scorte"): dal 2026-10-19 coppia carne/pelli
# (ButcherDestinationService.compose) per ciò che, nelle cacce del magazzino, avanza dopo i minimi
# (HuntProductAllocationService). I valori di prima (una voce sola) si leggono come coppia (ButcherDestinationService.parse).
# Salvata da GameSaveService ("stock_excess_meat_destination"); partita nuova e salvataggi vecchi: il magazzino.
var stock_excess_meat_destination: String = "warehouse"
# Regola "Pesce in eccesso" (2026-10-31): come stock_excess_meat_destination, per le pesche del gestore scorte (conta solo
# la parte della carne della coppia). Salvata da GameSaveService ("stock_excess_fish_destination"); partita nuova e
# salvataggi vecchi: il magazzino.
var stock_excess_fish_destination: String = "warehouse"
# Regola "Combustibile negli edifici che lo usano" (2026-10-16, FuelStockService): accesa/spenta e minimo per tipo di
# edificio (nome tipo -> combustibile in fuel_value) cambiato nel cassetto; un tipo assente usa BuildingRules.fuel_stock_min.
# Salvati da GameSaveService ("stock_fuel_rule_enabled", "stock_fuel_min_by_type"); partita nuova: spenta, nessun cambio.
var stock_fuel_rule_enabled: bool = false
# Regola "Livelli d'acqua negli edifici" (2026-12-09, richiesta utente — prima "Acqua per tettoia", 2026-11-07:
# WaterShelterStockService): acqua voluta per tipo di edificio con le giare (nome tipo -> acqua; 0 = regola spenta per quel
# tipo). Un tipo assente usa WaterShelterStockService.default_level_for (tettoia 0, edifici con le giare nell'Attrezzeria
# 400). Salvata ("stock_water_by_type"); i salvataggi con "stock_water_per_shelter" la convertono nella riga della tettoia.
var stock_water_by_type: Dictionary = {}
# Regola "Rifornisci le mangiatoie" (2026-11-14, FeederStockService): giorni di cibo da tenere nelle mangiatoie (0 =
# spenta). Salvata; partita nuova e salvataggi vecchi: FeederStockService.DEFAULT_DAYS.
var stock_feeder_days: int = 5
# Regola "Lettiera" (2026-11-17, BeddingStockService): giorni di paglia da tenere nelle lettiere (0 = spenta). Salvata;
# partita nuova e salvataggi vecchi: BeddingStockService.DEFAULT_DAYS.
var stock_bedding_days: int = 20
# Giorni per specie (2026-11-17, richiesta utente — regole spostate nel pannello Animali): specie -> giorni di cibo nelle
# mangiatoie / di paglia nelle lettiere dei suoi edifici (0 = nessun rifornimento). Una specie senza valore usa
# stock_feeder_days / stock_bedding_days qui sopra, che non si cambiano più dal gioco: restano come default (e per i
# salvataggi di prima, dove erano un solo numero per tutto il villaggio). Salvati.
var stock_feeder_days_by_species: Dictionary = {}
var stock_bedding_days_by_species: Dictionary = {}
# Pulizia del letame per specie (2026-11-17, ManureStockService): specie -> percentuale della capienza oltre la quale
# pulire (0 = mai in automatico); senza valore ManureStockService.DEFAULT_CLEAN_ABOVE. Salvato.
var stock_manure_clean_by_species: Dictionary = {}
# Raccolta dei prodotti da vivi per specie (2026-11-17, LiveProductStockService): specie -> percentuale della capienza oltre
# la quale raccogliere (0 = mai in automatico); senza valore LiveProductStockService.DEFAULT_COLLECT_ABOVE. Salvato.
var stock_live_product_collect_by_species: Dictionary = {}
var stock_fuel_min_by_type: Dictionary = {}
# Regola "Rifornisci le Attrezzerie" (2026-10-18, richiesta utente — ToolkitStockService): accesa/spenta e pezzi voluti
# per tipo di edificio e attrezzo (tipo -> {attrezzo -> int}). Salvati ("stock_toolkit_rule_enabled",
# "stock_toolkit_targets"); partita nuova e salvataggi precedenti: spenta, nessun desiderato.
var stock_toolkit_rule_enabled: bool = false
var stock_toolkit_targets: Dictionary = {}
# Regola "Banchetti spontanei" (2026-10-17, richiesta utente — il gestore scorte non ordina banchetti, autorizza quelli
# spontanei): la casella "al massimo un terzo delle scorte". Vale solo con il gestore scorte sbloccato
# (SocialRiteService._has_idle_food_stock). Le calorie sono la "Soglia calorie" dello spiazzo (2026-10-18; prima anche
# "stock_banquet_calories", ignorato nei salvataggi vecchi). Salvata da GameSaveService ("stock_banquet_safe_only");
# partita nuova e salvataggi vecchi: accesa.
var stock_banquet_safe_only: bool = true
# Regola "Cuoci la carne lasciata nelle postazioni" (2026-10-20, richiesta utente — WarehouseManagerService.
# _request_workstation_food). Salvata da GameSaveService ("stock_workstation_food_rule_enabled"); partita nuova e
# salvataggi vecchi: accesa.
var stock_workstation_food_rule_enabled: bool = true
# Regola "Coltiva in automatico tutti i terreni" (2026-11-15, richiesta utente — CultivationService.is_auto): vale per i
# terreni lasciati su "come la regola"; quelli con "sempre sì" / "sempre no" la ignorano. Salvata da GameSaveService
# ("stock_cultivation_auto"); partita nuova e salvataggi vecchi: accesa.
var stock_cultivation_auto: bool = true
# Regola "Mietitura automatica dei prati" (2026-12-08, richiesta utente: i prati a parte da orti e campi, scheda 🌾 "Tutte"):
# vale per i Prati da foraggio lasciati su "come il villaggio" (CultivationService.is_auto). Salvata da GameSaveService
# ("stock_meadow_auto"); partita nuova e salvataggi vecchi: accesa, come prima valeva stock_cultivation_auto.
var stock_meadow_auto: bool = true
# Al lavoro insieme in un terreno (2026-12-08, richiesta utente: tutti andavano al prato): massimo di abitanti che seminano,
# mietono, rizollano o portano via un mucchio dai lotti di uno stesso orto, campo o prato (CropWorkerLimitService). Ogni
# terreno può avere il suo (Building.crop_worker_limit). Salvata ("stock_crop_workers"); partita nuova e salvataggi vecchi: 4.
var stock_crop_workers: int = 4
# Posti dei pagliai (2026-12-09, richiesta utente — HaystackSlotService): per ognuno dei quattro posti "straw", "hay" o
# "any" (libero). Vale per i pagliai lasciati su "Come la regola" (Building.haystack_slots). Salvata
# ("stock_haystack_slots"); partita nuova e salvataggi vecchi: 2 paglia e 2 fieno.
var stock_haystack_slots: Array[String] = ["straw", "straw", "hay", "hay"]
# Regola di assegnazione "Riponi gli attrezzi presi per un lavoro" (2026-10-11): gli attrezzi presi in deposito per un
# ordine della coda tornano in deposito quando l'individuo è libero (HumanIndividual.borrowed_tools). Salvata da
# GameSaveService ("job_board_return_borrowed_tools"); partita nuova e salvataggi vecchi: accesa.
var job_board_return_borrowed_tools: bool = true
# Regola di assegnazione "Prendi la sacca se disponibile" (2026-10-19, richiesta utente — ToolFetchService.try_take_bag): chi
# si libera senza sacca in cintura e con un posto libero va a prendere in deposito la sacca migliore e la tiene. Salvata da
# GameSaveService ("job_board_take_bag"); partita nuova e salvataggi vecchi: spenta.
var job_board_take_bag: bool = false
# Regola "Prendi l'otre se disponibile" (2026-10-31, richiesta utente — ToolFetchService.try_take_waterskin): come la sacca,
# per l'otre (ThirstService). Salvata da GameSaveService ("job_board_take_waterskin"); partita nuova e salvataggi vecchi: spenta.
var job_board_take_waterskin: bool = false
# Sete attiva (2026-10-31, debug — ThirstService.is_enabled, slot 💧 della barra di debug). Salvata ("thirst_enabled");
# partita nuova e salvataggi vecchi: accesa.
var thirst_enabled: bool = true
# Avviso dell'edificio dei pensieri lontano dall'acqua già dato (2026-11-01, ThirstService.check_thought_building_water).
# Non salvato: dopo un caricamento, se il problema c'è ancora, l'avviso torna una volta.
var thought_water_alerted: bool = false
# Regola di assegnazione "Indossa i capi disponibili" (2026-10-19, richiesta utente — ToolFetchService.try_wear_apparel):
# chi si libera con uno slot del vestiario vuoto va a prendere in deposito i capi che gli mancano e li indossa. Separata
# dalla sacca. Salvata da GameSaveService ("job_board_wear_apparel"); partita nuova e salvataggi vecchi: spenta.
var job_board_wear_apparel: bool = false
# Tempo reale di gioco (2026-10-25, richiesta utente — debug): secondi reali con una scena della partita aperta (pausa
# compresa) e solo con l'orologio in play, contati da GameClockController._process e mostrati nella barra di debug.
# Salvati da GameSaveService; salvataggi vecchi: da zero.
var real_seconds_in_game: float = 0.0
var real_seconds_playing: float = 0.0
# Regola di assegnazione "Un solo costruttore per cantiere" (2026-10-17, più costruttori): accesa, la coda dei lavori manda
# al più un costruttore per cantiere invece che fino a BuildingRules.max_builders (BuildingJobProvider.build_limit). Il
# comando manuale non ne tiene conto. Salvata da GameSaveService ("job_board_single_builder"); partita nuova e salvataggi
# vecchi: spenta.
var job_board_single_builder: bool = false
# Inventario del magazzino (2026-10-11, gestore del magazzino — WarehouseManagerService): frequenza scelta dal giocatore
# (ore di gioco tra la fine di un inventario e la richiesta del successivo), fine dell'ultimo inventario (giorni assoluti
# con la frazione del giorno, -1 = mai), chi l'ha fatto, e la "foto" delle scorte presa all'inizio dell'ultimo
# inventario (il cassetto Scorte mostra quella, non i valori in tempo reale): risorsa -> quantità, [occupato, capienza]
# dei depositi. Salvati da GameSaveService.
var inventory_interval_hours: int = 24
# Regola "Ripetizioni per ordine" (2026-11-29, richiesta utente): tetto delle ripetizioni di fila (viaggi, piante, pietre,
# falciature) degli ordini di raccolta, taglio, estrazione e falciatura del magazzino, compresi i giorni di cibo; da 1 a
# StockRequestService.ORDER_REPEATS_MAX. Caccia e pesca no (seguono la carne e il pesce richiesti).
var stock_order_repeats_max: int = 5
var last_inventory_end: float = -1.0
var last_inventory_by: String = ""
var stock_snapshot: Dictionary = {}
# Parte "in uso" della foto (2026-10-24): attrezzi del villaggio fuori dai depositi (in prestito, travois trainati), già
# compresi in stock_snapshot; il cassetto la mostra nel tooltip della quantità (WarehouseManagerService.in_use_stock).
var stock_snapshot_in_use: Dictionary = {}
# Carne e pesce crudi sulle postazioni nella foto (2026-11-08): NON compresi in stock_snapshot, solo da mostrare nel cassetto.
var stock_snapshot_processing: Dictionary = {}
var stock_snapshot_fill: Array = []
var stock_snapshot_time: float = -1.0
# Ordini creati dal cassetto "Assegnazione compiti" (2026-10-09, richiesta utente): lavori in coda senza destinatario,
# chi li prende lo decide la coda (chiave della lista "order:<id>", DrawerOrderJobProvider.collect). Una voce per
# ordine, solo tipi JSON-nativi: {"id": int stabile, "type": String, ...campi del tipo}. Oggi il solo tipo "produce":
# "recipe" (String), "quantity" (int), "deliver_to_warehouse" (bool); senza edificio, scelto alla presa. Pensato
# generico: i lavori di zona entreranno qui con un "type" loro. Salvati da GameSaveService ("drawer_orders",
# "next_drawer_order_id").
var drawer_orders: Array[Dictionary] = []
var next_drawer_order_id: int = 1
# Posti dei coordinatori (2026-10-09, CoordinatorService): id del punto di assegnazione (String, chiave JSON) ->
# {"coordinator_id": int (-1 = nessuno), "queue": [id di chi aspetta, in ordine di arrivo], "serving_id": int (chi sta
# ricevendo le istruzioni, -1 = nessuno; il coordinatore stesso = autoassegnazione), "serving_since": float (giorni di
# gioco)}. Solo tipi JSON-nativi; salvati da GameSaveService ("coordinator_posts").
var coordinator_posts: Dictionary = {}
# Primo giro di CoordinatorService su questa partita già fatto (posti caricati controllati). Mai salvato.
var coordinator_posts_checked: bool = false
# Stato della lista dei lavori che vive solo durante la partita (attese per l'assegnazione a mano, lavori aperti all'ultimo
# giro). Mai salvato (2026-10-17, refactoring GameScene blocco 2a — vedi JobBoardRuntimeState).
var job_board_runtime: JobBoardRuntimeState = JobBoardRuntimeState.new()
# Stato della manutenzione degli edifici (danneggiati all'ultimo giro, controlli giornalieri di riparazione e sgombero
# automatici). Mai salvato (2026-10-17, refactoring GameScene blocco 3a — vedi BuildingRuntimeState).
var building_runtime: BuildingRuntimeState = BuildingRuntimeState.new()
# Stato del gestore delle scorte (inventario in decisione, nomi da riempire, pausa delle cacce, avvisi dell'essiccatoio).
# Mai salvato (2026-10-17, refactoring GameScene blocco 4 — vedi StockRuntimeState).
var stock_runtime: StockRuntimeState = StockRuntimeState.new()
# Anno dell'ultimo evento avvenuto per ogni CATEGORIA di eventi casuali (2026-09-27, richiesta utente —
# raffreddamento condiviso, vedi RandomEventCategoryRules): id categoria (String) -> anno (int). Scritto da
# RandomEventService.apply_event, letto dal sorteggio. Salvato da GameSaveService ("random_event_category_last_year").
var random_event_category_last_year: Dictionary = {}
var next_ground_pile_id: int = 1

func allocate_ground_pile_id() -> int:
	var id := next_ground_pile_id
	next_ground_pile_id += 1
	return id

# Gruppi di visitatori presenti (2026-09-27, richiesta utente — gameplay/visitors/, VisitorService): fuori
# dal villaggio finché non vengono accolti o se ne vanno. Salvati da GameSaveService ("visitor_parties"),
# insieme al prossimo id da assegnare.
var visitor_parties: Array[VisitorParty] = []
# Storico delle bande (2026-12-04, pannello militare — BandHistoryService): voci JSON-native, salvate così come sono.
var band_history: Array = []
# Storia della partita (2026-12-12, ChronicleService — docs/progetto_storia_della_partita.md): voci JSON-native in ordine
# di tempo, salvate così come sono ("chronicle"); prime volte già scritte, chiave -> true ("chronicle_firsts").
var chronicle: Array = []
var chronicle_firsts: Dictionary = {}
# Mandati dei capi villaggio (2026-12-12, scheda Capi villaggio della Storia — ChronicleService.start/end_chief_term):
# {"village_id", "chief_id", "name", "start_year", "start_day", "end_year", "end_day", "end_cause"}, fine = -1 se in carica.
var chief_terms: Array = []
# Giudizi dei capi (2026-12-12, ChiefJudgmentService.judge): una voce per Gran consiglio annuale, per la storia e il
# resoconto. Salvati.
var chief_judgments: Array = []
# Registro degli scontri in corso degli abitanti (2026-12-07 — Combatant/CombatService): "h<id>" -> {"damage",
# "back_strike_taken"}. JSON-nativo, salvato ("combat_records"); quello dei nemici sta nei loro membri.
var combat_records: Dictionary = {}
var next_visitor_party_id: int = 1

func allocate_visitor_party_id() -> int:
	var id := next_visitor_party_id
	next_visitor_party_id += 1
	return id

# Zone di lavoro (2026-09-27, richiesta utente — work areas, vedi WorkArea/WorkAreaService). Salvate da
# GameSaveService ("work_areas"), insieme al prossimo id da assegnare.
var work_areas: Array[WorkArea] = []
var next_work_area_id: int = 1
# Contatore delle modifiche all'elenco delle zone (runtime, non salvato): alzato da WorkAreaService a ogni
# creazione/eliminazione, letto dalle viste (overlay del layer "Aree di lavoro", minimappa) per ridisegnarsi.
var work_areas_revision: int = 0
# Contatore delle modifiche agli edifici (2026-10-02, runtime, non salvato): alzato da GameScene.
# _refresh_building_slots_buildable (caricamento, piazzamento, completamento, demolizione), letto dagli overlay dei
# layer di influenza (InfluenceLayerOverlay) per ridisegnarsi solo quando serve.
var buildings_revision: int = 0
# Ultima destinazione dei prodotti della macellazione scelta nell'ordine di caccia (2026-10-03, ButcherDestinationService,
# salvata con la partita): proposta all'apertura del dialog e usata dalla caccia diretta. Dal 2026-10-19 coppia carne/pelli;
# un valore di prima si legge come coppia. "" = mai scelta.
var last_butcher_destination: String = ""
# Ultima destinazione del pescato (2026-11-03, richiesta utente — pulsante del pesce nella barra): separata da quella della
# carne, stessa coppia (conta la parte della carne), usata dalla pesca col clic destro e dagli ordini del giocatore.
# "" = mai scelta.
var last_fish_destination: String = ""
# Destinazione dei prodotti di Macella (animali domestici, 2026-11-04): valore suo, indipendente da caccia e pesca. Una sola per tutte le specie.
var last_slaughter_destination: String = ""
# Ordinamento dell'elenco dei pipottini nella scheda popolazione (2026-10-04, salvato con la partita): id di
# HumanPopulationInfoPanel.SORT_OPTIONS ("age", "name", "house"). Un id sconosciuto ricade sul predefinito.
var population_list_sort: String = "age"
# Righe dei compiti visibili nella scheda popolazione ("Nascondi/Mostra compiti", 2026-12-12, salvato con la partita).
var population_show_tasks: bool = true

func allocate_work_area_id() -> int:
	var id := next_work_area_id
	next_work_area_id += 1
	return id

# Monotonic day count since year 0, day 0 — the single source of truth for "how long ago"
# comparisons (e.g. natural-event growth-bonus expiry) that must not reset/round at a year
# boundary the way a per-year counter would.
func get_absolute_day() -> int:
	return year * DAYS_PER_YEAR + current_day

# Advances the calendar by one day. Returns true if this tick rolled the
# year over (current_day wrapped back to 0, year incremented) — callers use
# this to decide whether to run the yearly simulation pipeline.
func advance_day() -> bool:
	current_day += 1
	if current_day >= DAYS_PER_YEAR:
		current_day = 0
		year += 1
		return true
	return false


# Punto d'ingresso pronto per un futuro "on_era_changed" (richiesta utente, 2026-09-04) — ancora
# NESSUN trigger tech→era implementato (vedi current_era_name sopra), ma dal 2026-09-04 questo
# metodo viene comunque chiamato UNA volta, come bootstrap, da GameScene subito prima della semina
# (per l'Era di partenza "paleolithic" — non è un vero cambio Era, solo l'inizializzazione iniziale
# della cache sotto, prima sempre vuota perché nessuno lo chiamava affatto). Deliberatamente NON
# agganciato a nessun tick periodico (advance_day/anno): un cambio Era è un evento raro e discreto,
# non qualcosa da ricontrollare ogni giorno — quando la logica di progressione arriverà, chiamerà
# semplicemente questo metodo nel momento esatto in cui scatta, qualunque punto dell'anno sia.
# human_rules è quello del Folk la cui Era sta cambiando (oggi: sempre quello del player, l'unico
# Folk esistente) — passato esplicitamente invece che letto da un campo di questa classe perché
# GameData non possiede/referenzia alcun Folk/HumanRules (li tiene solo GameSaveService/
# GameLoadService/GameSettings.active_human_folk, vedi loro) e non è questo il posto per aggiungere
# quel collegamento solo per questo calcolo.
func set_current_era(era_name: String, human_rules: HumanRules) -> void:
	var era_rules := EraCalculator.get_era_rules(era_name)
	if era_rules == null:
		push_error("Era sconosciuta o .tres mancante: " + era_name + " — current_era_name/cache invariati.")
		return
	current_era_name = era_name
	var effective_durations := EraCalculator.compute_effective_age_band_durations(human_rules, era_rules)
	era_effective_age_band_durations_male = effective_durations["male"]
	era_effective_age_band_durations_female = effective_durations["female"]
