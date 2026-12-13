class_name GameTimeService
extends RefCounted

# Step 2 del piano riproduzione (2026-09-06): nascondono (non rimuovono) i riepiloghi annuali
# "[HUMAN MORTALITY]"/"[HUMAN COUPLING]" già verificati in sessioni precedenti — richiesta utente:
# troppo rumore in console ora che si aggiunge "[HUMAN CONCEPTION]" (quello sì sempre attivo, vedi
# _run_annual_human_conception sotto). Riattivabili a `true` senza dover riscrivere nulla. Non
# tocca "[HUMAN MORTALITY DEBUG]" (diagnostico per-individuo, tag distinto, non menzionato dalla
# richiesta) né alcun'altra logica dei due service.
const DEBUG_LOG_MORTALITY := false
const DEBUG_LOG_COUPLING := false
# Log spenti il 2026-11-09 (richiesta utente: restano accesi solo concepimento e parto): [HUMAN DEATH]/[DEATH LOG]/
# [DEAD BODY LOG] e gli altri di questo file ([RANDOM EVENTS], [EXPIRED OBJECTS CLEANUP]). Riattivabili a true.
const DEBUG_LOG_DEATHS := false
const DEBUG_LOG_OTHER := false

# Primo consumatore gameplay-side dei checkpoint temporali classificati esposti da
# GameClockController (day_advanced/season_ended/year_rolled_over, propagati da WorldTimeService.
# advance_day senza duplicare i confronti su SeasonCalculator — vedi ricognizione 2026-09-05).
#
# RefCounted come gli altri *Service del progetto, ma a differenza di quelli (stateless,
# "istanzia con .new() e chiama il metodo" — vedi CLAUDE.md) questa istanza deve restare VIVA per
# tutta la durata di GameScene: è la connessione ai segnali stessa a doverle sopravvivere. Il
# chiamante (GameScene) la tiene in un campo (game_time_service), esattamente come tiene clock
# (GameClockController) — se l'unico riferimento uscisse di scope, Godot libererebbe l'istanza e
# le connessioni smetterebbero di scattare senza errore visibile.

# Step 6 (2026-09-05): emesso PRIMA di rimuovere l'individuo da _human_individuals (vedi
# _apply_scheduled_human_deaths sotto), con l'indice che aveva in quell'array in quel momento —
# GameScene.human_individual_views è parallelo per indice a human_individuals (stessa collezione
# di GameScene, vedi il commento lì: "parallelo per indice... la riparentazione richiede di
# trovare la view di un individuo per indice"), quindi GameScene deve rimuovere/liberare la view
# corrispondente ALLO STESSO indice prima che la rimozione qui sotto sfasi tutto ciò che segue.
# age_at_death/partner_freed (sistema notifiche, 2026-09-05): già calcolati qui per il log
# console, passati a GameScene così può comporre il testo del popup di morte senza doverli
# ricalcolare — questa classe non sa nulla di UI/popup, si limita a fornire i dati.
# cause/day AGGIUNTI (Step 9, 2026-09-05): prima GameScene leggeva individual.scheduled_death_day
# direttamente per il "giorno" del popup — sbagliato per una morte immediata (kill_individual_now
# sotto, causa MURDER) che non passa mai da scheduled_death_day, quel campo resterebbe -1. day è
# ora sempre il giorno vero passato a _kill_individual, cause la causa vera invece del fisso
# OLD_AGE di prima — nessun consumo ancora nel testo del popup (arriva in uno step successivo),
# ma il segnale porta già il dato corretto.
# Evento casuale applicato (2026-09-26, richiesta utente — gameplay/events/): `popup_text` già tradotto, "" =
# nessun popup. GameScene lo mostra con NotificationPopup (tipo RANDOM_EVENT).
signal random_event_applied(event_id: String, popup_text: String)

signal individual_died(
	individual: HumanIndividual, index: int, age_at_death: int, partner_freed: bool,
	cause: DeathTypes.DeathCause, day: int
)
# Emesso UNA VOLTA a fine giornata, DOPO che tutte le rimozioni/aggiornamenti di il totale del
# giorno sono completati — a differenza di individual_died sopra (emesso PRIMA di ogni singola
# rimozione, con l'indice ancora valido per human_individual_views), questo è il punto giusto per
# rinfrescare pannelli che leggono lo stato AGGIORNATO (es. la scheda 👨‍👩‍👧, che mostra anche
# il totale) — bugfix, richiesta utente, 2026-09-05: collegare il refresh direttamente dentro
# individual_died mostrava ancora i dati vecchi, perché a quel punto la rimozione non era ancora
# avvenuta. Non emesso nei giorni senza morti (nessun refresh inutile).
signal human_population_changed
# Un corpo è scaduto senza sepoltura e il villaggio ne ha subito le conseguenze (2026-10-04, funerale — vedi
# _apply_unburied_body_consequences): GameScene mostra l'avviso.
signal unburied_body_expired(body_name: String)
# Preavviso (2026-10-04): un corpo non sepolto scadrà tra `days_remaining` giorni (ExpiredObjectRules.unburied_warning_days).
signal unburied_body_warning(body_name: String, days_remaining: int)
# Step 4 del piano riproduzione (2026-09-06) — stesso schema simmetrico di individual_died sopra:
# emesso DOPO che il neonato è già stato aggiunto a _human_individuals (HumanBirthIndividualService
# lo appende direttamente, vedi _apply_scheduled_births sotto), non prima — GameScene lo ascolta
# per creare la HumanIndividualView corrispondente e tenerla parallela per indice a
# human_individual_views (stesso invariante già rispettato per le rimozioni di individual_died).
signal individual_born(individual: HumanIndividual)
# Step 2 dell'effetto nato-morto (2026-09-06) — simmetrico a individual_born sopra, ma per
# l'esito OPPOSTO del tiro sopravvivenza figlio (vedi HumanBirthIndividualService._roll_
# childbirth_survival): quando fallisce, nessun HumanIndividual viene mai creato (vedi
# _run_births_in_group), quindi non esiste un figlio da passare come individual_born fa — solo
# `mother` (chi ha vissuto il nato-morto), sufficiente per comporre il testo del popup (Step 3,
# GameScene). Nessun parametro aggiuntivo (father_id/year) aggiunto in anticipo: nessun consumatore
# ne ha bisogno oggi.
signal human_stillbirth(mother: HumanIndividual)
# Decadimento zaino (2026-09-09, richiesta utente, Step 3 decadimento) — emesso da
# _advance_daily_individual_resource_decay sotto quando ResourceDecayService.advance_individual_
# decay riporta una perdita (decay_fraction >= 1.0, risorsa rimossa). Stesso identico principio di
# disaccoppiamento di individual_died/individual_born sopra: questa classe non sa nulla di popup/
# UI, si limita a segnalare il FATTO, GameScene decide come mostrarlo.
signal individual_resource_decayed(individual: HumanIndividual, resource_name: String, quantity: int)
# Capo di vestiario indossato arrivato a 0 giorni di consumo e sparito (2026-10-11), stesso principio del segnale sopra.
signal individual_apparel_worn_out(individual: HumanIndividual, resource_name: String)

# Emesso il giorno in cui un individuo finisce le provviste e comincia a consumare la riserva corporea
# (2026-09-19, richiesta utente): una volta per inizio di consumo, vedi body_reserve_in_use. GameScene
# lo trasforma in un popup di alert.
signal individual_started_body_reserve(individual: HumanIndividual)

# Una condizione di salute è passata in convalescenza o è guarita (2026-10-25, HealthConditionService): change è
# "convalescence" o "recovered". GameScene lo trasforma in un popup.
signal health_condition_changed(individual: HumanIndividual, condition_id: String, change: String)

# Riscaldamento delle case (2026-10-22, HouseHeatingService): case il cui stato "riscaldata" è cambiato oggi. GameScene
# ridisegna le loro celle (fumo sul tetto) e il pannello dell'edificio.
signal houses_heating_changed(buildings: Array)

# Giorni consecutivi di fame dopo i quali un individuo muore per STARVATION (2026-09-19, richiesta
# utente). Un individuo che consuma calorie conta i giorni con body_calories a 0; un INFANT senza nessun
# adulto che lo porta conta i giorni da orfano. Vedi _apply_daily_starvation e HumanIndividual.starvation_days.
const STARVATION_DAYS: int = 5

var _game_data: GameData
# Riferimenti (non copie) allo STESSO Array/Folk che GameScene possiede —
# un Array in GDScript è per riferimento, quindi la rimozione reale (Step 6, vedi
# _apply_scheduled_human_deaths sotto) fatta qui resta visibile a GameScene senza dover ripassare
# nulla ad ogni chiamata. _human_folk (non solo human_rules_ref preso una volta sola) perché
# human_rules_ref potrebbe in teoria essere riassegnato più avanti (cambio Era) — leggerlo fresco
# ad ogni anno invece di cachearlo resta corretto in entrambi i casi.
var _human_individuals: Array[HumanIndividual]
var _human_folk: Folk
# Riferimento al World condiviso (2026-09-14, richiesta utente — controllo giornaliero di
# ritentativo per un individuo bloccato su SetupSiteAction, vedi HumanIndividualActionService.
# retry_blocked_material_shortages) — STESSO oggetto di GameScene.macro_world, per riferimento
# (World è una classe, non un Resource value-type), mai una copia. Nessun altro consumatore in
# questo file lo usa ancora: aggiunto ORA perché questo è il primo ricalcolo giornaliero che deve
# conoscere World.buildings (i precedenti — stamina/carry capacity/vitali/decadimento — operano
# solo su HumanIndividual, mai su Building).
var _world: World
# Istanza CONDIVISA di HumanIndividualActionService (2026-09-14, richiesta utente/bugfix parser —
# STESSA istanza di GameScene.individual_action_service, quella che guida apply_action ogni frame):
# retry_blocked_material_shortages/_resolve_material_shortage sono metodi D'ISTANZA (mai stati
# static — _resolve_material_shortage in particolare deve poter emettere il segnale building_
# material_blocked, e i segnali in GDScript vivono solo su un'istanza), quindi questa classe non
# può più richiamarli per nome di classe: deve girare sulla STESSA istanza a cui GameScene è già
# collegato per quel segnale.
var _individual_action_service: HumanIndividualActionService


# Connessione UNA TANTUM (richiesta utente, 2026-09-05) — chiamata da GameScene._setup_clock
# subito dopo clock.day_advanced.connect(...), stesso punto di inizializzazione, nessun registry
# dedicato esiste ancora nel progetto per questo scopo (vedi ricognizione).
#
# human_individuals/human_folk (Step 5 del piano mortalità): servono per agganciare
# HumanMortalityIndividualService.check_mortality a year_rolled_over — vedi _on_year_rolled_over
# sotto.
func connect_to_clock(
	clock: GameClockController,
	game_data: GameData,
	human_individuals: Array[HumanIndividual],
	human_folk: Folk,
	world: World,
	individual_action_service: HumanIndividualActionService
) -> void:
	_game_data = game_data
	_human_individuals = human_individuals
	_human_folk = human_folk
	_world = world
	_individual_action_service = individual_action_service
	_rebuild_human_event_schedule()
	clock.day_advanced.connect(_on_day_advanced)
	clock.year_rolled_over.connect(_on_year_rolled_over)
	clock.season_ended.connect(_on_season_ended)


# Step 6 del piano mortalità (2026-09-05): stesso hook giornaliero già esistente usato da
# GameScene._on_day_advanced per vegetazione/eventi — riusato qui, non un nuovo aggancio, stesso
# principio già seguito per year_rolled_over allo Step 5. checkpoint_ran non serve a questa
# applicazione (le morti programmate non ne dipendono), quindi ignorato.
func _on_day_advanced(_checkpoint_ran: bool) -> void:
	_apply_scheduled_human_deaths()
	# Validazione giornaliera dei figli a carico (2026-09-19, richiesta utente) - PRIMA del ricalcolo della
	# stamina, cosi' il malus del figlio a carico sparisce lo stesso giorno in cui il figlio esce da INFANT
	# o muore (le morti programmate sono gia' state applicate sopra).
	_validate_daily_dependent_children()
	_recalculate_daily_max_stamina()
	_recalculate_daily_carry_capacity()
	_recalculate_daily_vitals()
	# Morte per fame (2026-09-19, richiesta utente): dopo il consumo calorico del giorno, che aggiorna
	# body_calories.
	_apply_daily_starvation()
	_log_daily_food_need()
	_apply_daily_vitals_interaction()
	# Morte per malattia (2026-10-24, richiesta utente): dopo l'interazione dei vitali, che cambia la salute.
	_apply_daily_illness_deaths()
	# Malati (2026-10-24, richiesta utente): dopo l'interazione dei vitali, che cambia la salute, chi è malato va a letto
	# (2026-10-25: lascia anche il compito in corso, come con H) e i suoi lavori tornano agli altri.
	SicknessService.release_sick_queues(_build_random_event_context(null, {}).game_context())
	_advance_daily_individual_resource_decay()
	_run_daily_random_events()
	# Mucchi a terra (2026-09-26, ground drop): deperimento a velocità doppia e durata massima, vedi
	# GroundPileService.advance_daily. I mucchi rimossi spariscono dalla mappa da soli (GameScene li
	# riallinea ogni frame).
	GroundPileService.advance_daily(_game_data)
	# Trappole montate (2026-11-07, TrapService): prede che marciscono e tiro della cattura del giorno.
	TrapService.advance_daily(_game_data, _world)
	# Animali legati con la cavezza (2026-11-18): oltre i giorni senza cibo muoiono lì (LedAnimalService).
	LedAnimalService.advance_daily(_game_data)
	TrapService.release_needless_empty_tasks(_build_random_event_context(null, {}).game_context(), GameEffects.new())
	# Punti di influenza degli edifici (2026-10-03, punti e soglie): perdita annua senza riti.
	InfluenceService.advance_daily_neglected_rites(_world, _game_data)
	# Veglia delle stelle (2026-10-29): annuncio e calendario.
	StarVigilService.on_day_advanced(_world, _game_data, _human_individuals)
	# Fiducia nel capo (2026-12-09): chi diventa ragazzo prende quella dei genitori.
	ChiefTrustService.on_day_advanced(_human_individuals, _game_data)
	# Giudizio del capo (2026-12-12): giorni di fame e senza casa dell'anno.
	ChiefJudgmentService.on_day_advanced(_human_individuals, _game_data)
	# Rivolta (2026-12-12, passo R1): avviso dello scontento e scatto della rivolta.
	ChiefRevoltService.on_day_advanced(_human_individuals, _game_data)
	# Capanna del capo persa (2026-12-13): scadenza dei 180 giorni e avvisi.
	ChiefHutLossService.on_day_advanced(_world, _game_data, _human_individuals)
	# Partenze per coesione bassa (2026-12-12): avvisi gialli sotto 25 e sotto 15.
	CohesionDepartureService.on_day_advanced(_game_data)
	# Storia della partita (G7, 2026-12-12): traguardi di popolazione.
	ChronicleService.check_population(_game_data, _human_individuals.size())
	# Decadimento giornaliero dei pensieri nelle idee non attive (2026-09-21, richiesta utente) —
	# INCONDIZIONATO come gli altri _advance_daily_* sopra; IdeaDecayService agisce solo sulle voci
	# scadute di Folk.idea_decay_due_day. Nessun refresh UI: il TechTreePanel ricalcola tutto ad ogni
	# apertura, e mentre è aperto il tempo è fermo.
	IdeaDecayService.apply_daily(
		_human_folk, _game_data.get_absolute_day(), EraCalculator.get_era_rules(_game_data.current_era_name)
	)
	# Ritentativo giornaliero fabbisogno materiale (2026-09-14, richiesta utente) — INCONDIZIONATO,
	# stesso principio "periodico" di ogni _recalculate_daily_*/_advance_daily_* sopra. Vedi
	# HumanIndividualActionService.retry_blocked_material_shortages per il dettaglio/il perché.
	_individual_action_service.retry_blocked_material_shortages(_world, _human_individuals)
	# Pulizia temporale del registro debug 🐞 (2026-09-13, richiesta utente: "le interrotte o
	# completate cancellale dopo 2gg") — INCONDIZIONATO, stesso principio delle altre
	# _recalculate_daily_*/_advance_daily_* sopra: TaskDebugRegistry.on_day_advanced aggiorna il
	# giorno assoluto noto al registro (per stampare correttamente closed_at_absolute_day sulle
	# entry che si chiuderanno OGGI) e rimuove le entry COMPLETED/INTERRUPTED già scadute.
	TaskDebugRegistry.on_day_advanced(_game_data.get_absolute_day())
	# Step 4 del sistema oggetti-scaduti (2026-09-05): giorno 10 fisso, non year_rolled_over (per
	# non sommarsi alle altre operazioni che già girano lì, richiesta utente) — nessun nuovo
	# contatore/segnale, solo una condizione sul giorno corrente già disponibile in questo tick.
	# Indagine preliminare (richiesta utente): WorldTimeService._clear_natural_death_markers usa un
	# meccanismo DIVERSO (checkpoint stagionale via _run_seasonal_checkpoints/SeasonCalculator, non
	# un semplice "if giorno == X" dentro un tick giornaliero) — non pertinente da riusare qui, si
	# segue invece il pattern esplicito richiesto.
	# Mancata sepoltura (2026-10-04): ogni giorno, PRIMA della pulizia annuale qui sotto, così un corpo scaduto ha
	# sempre le sue conseguenze prima di sparire dai dati.
	_apply_unburied_body_consequences()
	if _game_data.current_day == 10:
		_cleanup_expired_objects()
	# Step 3 del piano coupling (2026-09-05): giorno 15 fisso, stesso pattern/motivazione del
	# giorno 10 sopra (un contatore/checkpoint dedicato sarebbe overkill per un singolo "if giorno
	# == X" annuale) — ma un blocco `if` A SÉ, non annidato/fuso con quello del giorno 10 (richiesta
	# esplicita utente): sono due operazioni indipendenti che capitano solo a coincidere sullo
	# stesso hook giornaliero, non un'unica condizione composta. Giorno 15, non giorno 0
	# (year_rolled_over, dove gira già la mortalità): lascia che l'anno sia già "rotolato" e l'età
	# di tutti già coerente con year corrente prima di valutare FERTILE_ADULT per il pool.
	if _game_data.current_day == 15:
		_run_annual_human_coupling()
	# Concepimenti e parti sparsi (2026-11-09): ogni giorno solo le donne iscritte nel registro per oggi, PRIMA del tiro
	# annuale qui sotto, così chi concepisce il giorno del tiro risulta già incinta.
	_apply_scheduled_conceptions()
	_apply_scheduled_births()
	# Tiro annuale del concepimento: giorno 20 (2026-11-09, prima giorno 110), dopo la formazione delle coppie del
	# giorno 15. Fissa il giorno del concepimento di chi lo supera, nei 365 giorni seguenti.
	if _game_data.current_day == 20:
		_run_annual_human_conception()


# Ricalcolo giornaliero di HumanIndividual.max_stamina per l'INTERA popolazione (2026-09-06,
# richiesta utente) — INCONDIZIONATO, nessun `if _game_data.current_day == X` (a differenza dei
# blocchi annuali sotto/sopra): stesso stile di _apply_scheduled_human_deaths in cima a questo
# handler, che gira ogni giorno senza condizioni.
#
# SOLUZIONE TEMPORANEA (richiesta utente, 2026-09-06) — periodica (una volta al giorno, per OGNI
# individuo) invece che event-driven (solo quando qualcosa che influenza max_stamina cambia
# davvero: inizio/fine gravidanza, figlio a carico assegnato/rimosso, cambio age_band). Vedi il
# commento di testa a HumanStaminaIndividualService.recalculate_max_stamina per il perché: il
# progetto non ha oggi nessun meccanismo generale per rilevare questi cambi di stato. Da rivedere
# quando servirà un sistema più granulare (evento-driven invece che periodico) — questo passo si
# limita a garantire che max_stamina non resti mai stantio più di un giorno di gioco.
#
# era_rules risolto UNA VOLTA qui (non per ogni individuo dentro il ciclo) — stesso principio già
# seguito da _run_annual_human_conception/_apply_scheduled_births: non cambia da un individuo
# all'altro nello stesso giorno, ricalcolarlo N volte sarebbe lavoro ripetuto inutile (anche se
# EraCalculator.get_era_rules è già cachato da Godot via load(), quindi il costo reale sarebbe
# comunque basso — resta comunque il pattern corretto per coerenza col resto del file).
#
# Log diretto (non un accumulatore come HumanIndividualView._process): gira una volta al giorno,
# non ad alta frequenza per-frame, quindi una riga per ricalcolo resta leggibile senza necessità di
# sommare su una finestra di tempo.
func _recalculate_daily_max_stamina() -> void:
	if _human_individuals.is_empty():
		return
	var era_rules := EraCalculator.get_era_rules(_game_data.current_era_name)
	var start_usec := Time.get_ticks_usec()
	for individual in _human_individuals:
		HumanStaminaIndividualService.recalculate_max_stamina(individual, _game_data, era_rules, _world)
	if not DebugLogging.ENABLED or not DebugLogging.SHOW_STAMINA_RECALC_LOGS:
		return
	var elapsed_ms := (Time.get_ticks_usec() - start_usec) / 1000.0
	print("[HUMAN STAMINA RECALC] anno=%d giorno=%d: %d individui ricalcolati in %.3f ms" % [
		_game_data.year, _game_data.current_day, _human_individuals.size(), elapsed_ms
	])


# Validazione giornaliera di HumanIndividual.dependent_child_id per l'INTERA popolazione (2026-09-19,
# richiesta utente - bugfix: prima il riferimento veniva azzerato SOLO da GameScene._sync_dependent_
# child_position, che gira solo per gli individui con una Task attiva, quindi una madre ferma teneva
# il malus di stamina del figlio a carico anche dopo che il figlio aveva superato la fascia INFANT):
# se dependent_child_id != -1 e il figlio non esiste piu' (non e' in _human_individuals) o non e' piu'
# INFANT (stessa formula di GameScene._resolve_age_band), lo azzera. _sync_dependent_child_position
# resta com'e' per la posizione del figlio. Una sola mappa id -> individuo per giorno (O(N)), non una
# ricerca lineare per madre.
func _validate_daily_dependent_children() -> void:
	var individuals_by_id: Dictionary = {}
	var has_dependent_child := false
	for individual in _human_individuals:
		individuals_by_id[individual.id] = individual
		if individual.dependent_child_id != -1:
			has_dependent_child = true
	if not has_dependent_child:
		return
	for mother in _human_individuals:
		if mother.dependent_child_id == -1:
			continue
		var child: HumanIndividual = individuals_by_id.get(mother.dependent_child_id)
		if child == null:
			mother.dependent_child_id = -1
			continue
		var child_age := child.get_age(_game_data.get_absolute_day())
		var child_age_band := HumanCalculator.get_age_band(
			_game_data.era_effective_age_band_durations_male, _game_data.era_effective_age_band_durations_female,
			child.sex, child_age
		)
		if child_age_band != HumanTypes.AgeBand.INFANT:
			mother.dependent_child_id = -1


# Log giornaliero del bisogno di PROVVISTE (2026-09-19, richiesta utente): dietro
# DebugLogging.SHOW_FOOD_NEED_LOGS, per l'UNICO individuo FOOD_NEED_LOG_INDIVIDUAL_ID. E' l'unica
# chiamata a HumanIndividualActionService._resolve_active_food_need_priority: solo lettura, nessuna
# Task e nessun interrupt. Chiamata dopo _recalculate_daily_vitals, cioe' dopo il consumo calorico
# del giorno (le calorie stampate sono quelle residue). Consumo e autonomia sono ricalcolati qui solo
# per la riga di log, con la stessa formula della funzione.
func _log_daily_food_need() -> void:
	if not DebugLogging.ENABLED or not DebugLogging.SHOW_FOOD_NEED_LOGS:
		return
	for individual in _human_individuals:
		if individual.id != DebugLogging.FOOD_NEED_LOG_INDIVIDUAL_ID:
			continue
		var human_rules: HumanRules = null
		if individual.folk_ref != null:
			human_rules = individual.folk_ref.human_rules_ref
		if human_rules == null:
			return
		var era_rules := EraCalculator.get_era_rules(_game_data.current_era_name)
		var age := individual.get_age(_game_data.get_absolute_day())
		var age_band := HumanCalculator.get_age_band(
			_game_data.era_effective_age_band_durations_male, _game_data.era_effective_age_band_durations_female,
			individual.sex, age
		)
		var daily_consumption: float = HumanCalculator.get_daily_calorie_consumption(
			human_rules, age_band, individual.sex, individual.dependent_child_id != -1, era_rules
		)
		var autonomy_text := "infinita"
		if daily_consumption > 0.0:
			autonomy_text = "%.2f" % (individual.food_calories_held / daily_consumption)
		var priority: int = HumanIndividualActionService._resolve_active_food_need_priority(
			individual, human_rules, age_band, individual.sex, era_rules
		)
		print("[FOOD NEED DEBUG] anno=%d giorno=%d #%d calorie=%.3f consumo_giornaliero=%.3f autonomia_giorni=%s priorita=%d" % [
			_game_data.year, _game_data.current_day, individual.id, individual.food_calories_held,
			daily_consumption, autonomy_text, priority
		])
		return


# Ricalcolo giornaliero di HumanIndividual.max_carry_capacity per l'INTERA popolazione (2026-09-08,
# richiesta utente) — stesso identico pattern/motivazione di _recalculate_daily_max_stamina sopra
# (INCONDIZIONATO, periodico non event-driven, log diretto una riga per ricalcolo): vedi quel
# commento per il perché. Nessun era_rules qui (a differenza di _recalculate_daily_max_stamina):
# HumanCarryCapacityIndividualService.recalculate_max_carry_capacity non ne ha bisogno, la
# capacità di trasporto non ha un ramo gravidanza/figlio-a-carico come la stamina.
func _recalculate_daily_carry_capacity() -> void:
	if _human_individuals.is_empty():
		return
	var start_usec := Time.get_ticks_usec()
	for individual in _human_individuals:
		HumanCarryCapacityIndividualService.recalculate_max_carry_capacity(individual, _game_data)
	if not DebugLogging.ENABLED or not DebugLogging.SHOW_CARRY_CAPACITY_RECALC_LOGS:
		return
	var elapsed_ms := (Time.get_ticks_usec() - start_usec) / 1000.0
	print("[HUMAN CARRY CAPACITY RECALC] anno=%d giorno=%d: %d individui ricalcolati in %.3f ms" % [
		_game_data.year, _game_data.current_day, _human_individuals.size(), elapsed_ms
	])


# Ricalcolo giornaliero dei 5 nuovi parametri vitali (hunger/thirst/health/happiness/loyalty) per
# l'INTERA popolazione (2026-09-13, richiesta utente) — stesso identico pattern/motivazione di
# _recalculate_daily_max_stamina/_recalculate_daily_carry_capacity sopra (INCONDIZIONATO,
# periodico non event-driven, log diretto una riga per ricalcolo): vedi quel commento per il
# perché. UN SOLO service consolidato per tutti e 5 (HumanVitalsIndividualService.recalculate_
# vitals, non 5 service separati) — vedi quel file per il perché. Nessun era_rules qui, stesso
# motivo di _recalculate_daily_carry_capacity: nessuno dei 5 nuovi get_max_* ha un ramo
# gravidanza/figlio-a-carico.
func _recalculate_daily_vitals() -> void:
	if _human_individuals.is_empty():
		return
	var start_usec := Time.get_ticks_usec()
	var era_rules := EraCalculator.get_era_rules(_game_data.current_era_name)
	for individual in _human_individuals:
		HumanVitalsIndividualService.recalculate_vitals(individual, _game_data)
		# Consumo calorico giornaliero della saccoccia (2026-09-19, richiesta utente): stesso ciclo, quindi
		# per l'INTERA popolazione e non solo per chi ha una task attiva. Dopo il ricalcolo della capacita'
		# (_recalculate_daily_carry_capacity, chiamata prima nello stesso tick).
		if HumanVitalsIndividualService.apply_daily_calorie_consumption(individual, _game_data, era_rules):
			individual_started_body_reserve.emit(individual)
	if not DebugLogging.ENABLED or not DebugLogging.SHOW_VITALS_RECALC_LOGS:
		return
	var elapsed_ms := (Time.get_ticks_usec() - start_usec) / 1000.0
	print("[HUMAN VITALS RECALC] anno=%d giorno=%d: %d individui ricalcolati in %.3f ms" % [
		_game_data.year, _game_data.current_day, _human_individuals.size(), elapsed_ms
	])


# Interazione GIORNALIERA fra i 5 parametri vitali per l'INTERA popolazione (2026-09-13, richiesta
# utente) — SUBITO DOPO _recalculate_daily_vitals sopra nello stesso tick (ordine esplicito
# richiesto: 1° max/clamp esistente, 2° questa interazione), così le due regole di
# HumanVitalsInteractionService.apply_daily_interaction leggono max_stamina/max_happiness e
# current_happiness/current_loyalty già coerenti con l'era/age_band e già clampati per OGGI, non
# dati stantii di ieri. Stesso pattern INCONDIZIONATO/periodico/log diretto delle altre
# _recalculate_daily_* sopra.
func _apply_daily_vitals_interaction() -> void:
	if _human_individuals.is_empty():
		return
	# Una volta per tutta la popolazione (2026-10-22): moltiplicatore del bonus di ogni casa e chi vive con tutto il suo
	# nucleo famigliare.
	var home_multipliers: Dictionary = {}
	if _world != null:
		for building in _world.buildings:
			if building.rules != null and building.rules.max_residents > 0:
				home_multipliers[building.id] = building.rules.home_wellbeing_multiplier
	var united := FamilyNucleusService.united_member_ids(FamilyNucleusService.compute_nuclei(_human_individuals))
	# Riscaldamento (2026-10-22, HouseHeatingService): nelle stagioni fredde il bonus della casa vale solo nelle case
	# riscaldate oggi, altrimenti 0 (moltiplicatore 0, mai il malus del senza casa).
	var season := HumanVitalsInteractionService.current_season()
	var heating := HouseHeatingService.daily_heating(_world, _human_individuals, season)
	var heated: Dictionary = heating["heated"]
	if not (heating["changed"] as Array).is_empty():
		houses_heating_changed.emit(heating["changed"])
	# Zuppa di casa (2026-11-07, HomeSoupService): la freschezza cala (meno nelle case scaldate oggi, quindi dopo il
	# riscaldamento); a zero la pentola va a male.
	HomeSoupService.expire_daily(_world)
	var cold := HouseHeatingService.is_cold_season(season)
	# Contagio (2026-10-25, ContagionService): contagiosi per casa, una volta sola; vuoto = nessun tiro.
	var contagion_sources := ContagionService.household_sources(_human_individuals)
	for individual in _human_individuals:
		var home_multiplier := float(home_multipliers.get(individual.house_id, 1.0))
		if cold and not heated.has(individual.house_id):
			home_multiplier = 0.0
		# Condizioni di salute (2026-10-25): fasi di prima solo per chi ne ha, per annunciare convalescenze e guarigioni.
		var phases_before := HealthConditionService.phases(individual) if not individual.health_conditions.is_empty() else {}
		HumanVitalsInteractionService.apply_daily_interaction(individual, home_multiplier, united.has(individual.id))
		if not phases_before.is_empty():
			for change in HealthConditionService.phase_changes(individual, phases_before):
				if String(change["change"]) == "recovered":
					ContagionService.grant_immunity(individual, String(change["id"]), _game_data)
				health_condition_changed.emit(individual, String(change["id"]), String(change["change"]))
		# Fine dell'incubazione (malattia che si manifesta: a letto con SicknessService.release_sick_queues) e tiri di casa.
		for condition_id in ContagionService.advance_daily(individual, contagion_sources, _game_data):
			health_condition_changed.emit(individual, condition_id, "onset")


# Avanzamento giornaliero della decay_fraction di ogni varietà di HumanIndividual.carried_resources per l'INTERA popolazione
# (2026-09-09, richiesta utente, Step 3 decadimento) — stesso identico pattern/motivazione di
# _recalculate_daily_max_stamina/_recalculate_daily_carry_capacity sopra (INCONDIZIONATO, periodico,
# stessa cadenza giornaliera): ResourceDecayService.advance_individual_decay stessa già no-op per
# zaino vuoto/risorsa non deperibile, nessun filtro aggiuntivo necessario qui. Emette
# individual_resource_decayed una volta per ogni varietà deperita (l'Array di ritorno; una perdita reale
# oggi) — il caso comune (nulla deperisce quel giorno) non emette mai nulla.
# Eventi casuali (2026-09-26, richiesta utente — vedi RandomEventService): sorteggio annuale al giorno
# ROLL_DAY_OF_YEAR (solo con AUTO_ROLL_ENABLED; nessun sorteggio all'avvio di una partita nuova), poi
# applicazione degli eventi programmati per oggi, rimossi dalla lista come le morti programmate.
func _run_daily_random_events() -> void:
	if RandomEventService.AUTO_ROLL_ENABLED and _game_data.current_day == RandomEventService.ROLL_DAY_OF_YEAR:
		var roll_report := RandomEventService.roll_year(_game_data, _build_random_event_context(null, {}))
		if DebugLogging.ENABLED and DebugLogging.SHOW_RANDOM_EVENT_ROLL_LOGS:
			_log_random_event_roll(roll_report)
	for entry in RandomEventService.take_due_events(_game_data):
		_apply_random_event(String(entry.get("id", "")), entry.get("params", {}))


# Log [RANDOM EVENT ROLL] del sorteggio annuale (2026-09-27): dal resoconto di RandomEventService.roll_year, una
# riga per evento (probabilità con fasce, moltiplicatori e raffreddamento, esito e giorno previsto) e poi una per
# ogni tiro di categoria (probabilità usata, tiro, esito ed evento scelto tra i candidati).
func _log_random_event_roll(report: Dictionary) -> void:
	var events: Array = report.get("events", [])
	var categories: Array = report.get("categories", [])
	print("[RANDOM EVENT ROLL] anno=%d giorno=%d: sorteggio di %d eventi, %d categorie con candidati." % [
		_game_data.year, _game_data.current_day, events.size(), categories.size()
	])
	for entry in events:
		if String(entry["ineligible_reason"]) != "":
			print("[RANDOM EVENT ROLL]   '%s': non idoneo (%s)." % [entry["id"], entry["ineligible_reason"]])
			continue
		var in_category := String(entry.get("category", "")) != "" and float(entry["probability"]) > 0.0
		var outcome: String
		if bool(entry["drawn"]):
			var absolute_day: int = entry["absolute_day"]
			outcome = "ESTRATTO, previsto anno %d giorno %d" % [absolute_day / GameData.DAYS_PER_YEAR, absolute_day % GameData.DAYS_PER_YEAR]
		elif bool(entry["no_valid_day"]):
			outcome = "estratto ma nessun giorno nelle stagioni ammesse"
		elif float(entry["probability"]) <= 0.0:
			outcome = "non tirato (probabilità nulla)"
		elif in_category:
			outcome = "non estratto (tiro della categoria '%s', vedi sotto)" % entry["category"]
		else:
			outcome = "non estratto (tiro %.3f)" % float(entry["roll"])
		# Raffreddamento della categoria (2026-09-27): voce a sé, con la categoria e l'anno dell'ultimo evento.
		var category: String = entry.get("category", "")
		var cooldown_text := "raffreddamento=—"
		if category != "":
			var last_year: int = int(_game_data.random_event_category_last_year.get(category, -1))
			cooldown_text = "raffreddamento[%s, ultimo %s]=%.2f" % [
				category, ("anno %d" % last_year) if last_year >= 0 else "mai", float(entry["cooldown_multiplier"])
			]
		print("[RANDOM EVENT ROLL]   '%s': popolazione=%d base=%.3f x villaggio=%.2f x evento=%.2f x %s = %.3f -> %s." % [
			entry["id"], int(entry["population"]), float(entry["base_probability"]), float(entry["village_multiplier"]),
			float(entry["event_multiplier"]), cooldown_text, float(entry["probability"]), outcome
		])
	for category_entry in categories:
		var candidate_texts := PackedStringArray()
		for candidate in category_entry["candidates"]:
			candidate_texts.append("%s=%.3f" % [candidate["id"], float(candidate["probability"])])
		var category_outcome: String
		if bool(category_entry["succeeded"]):
			category_outcome = "RIUSCITO, scelto '%s' (tiro di scelta %.3f)" % [category_entry["chosen_id"], float(category_entry["choice_roll"])]
		else:
			category_outcome = "fallito"
		print("[RANDOM EVENT ROLL]   categoria '%s': candidati [%s], probabilità usata %.3f (la massima), tiro %.3f -> %s." % [
			category_entry["category"], ", ".join(candidate_texts), float(category_entry["probability"]),
			float(category_entry["roll"]), category_outcome
		])


# Scatena subito un evento (barra di debug), senza vincoli di sorteggio: stesso percorso dell'applicazione
# programmata (effetti + popup).
# Parametro RandomEventService.PARAM_FROM_DEBUG (2026-12-13): l'evento sa di essere stato lanciato dalla barra di debug.
func trigger_random_event_now(event_id: String) -> void:
	_apply_random_event(event_id, {RandomEventService.PARAM_FROM_DEBUG: true})


func _apply_random_event(event_id: String, params: Dictionary) -> void:
	var rules := RandomEventService.get_rules(event_id)
	if rules == null:
		push_warning("GameTimeService: evento casuale '%s' sconosciuto." % event_id)
		return
	var popup_text := RandomEventService.apply_event(_build_random_event_context(rules, params))
	if DebugLogging.ENABLED and DEBUG_LOG_OTHER:
		print("[RANDOM EVENTS] anno=%d giorno=%d: applicato '%s'." % [_game_data.year, _game_data.current_day, event_id])
	random_event_applied.emit(event_id, popup_text)


func _build_random_event_context(rules: RandomEventRules, params: Dictionary) -> RandomEventContext:
	var context := RandomEventContext.new()
	context.rules = rules
	context.game_data = _game_data
	context.world = _world
	context.human_individuals = _human_individuals
	context.human_folk = _human_folk
	context.params = params
	return context


func _advance_daily_individual_resource_decay() -> void:
	if _human_individuals.is_empty():
		return
	for individual in _human_individuals:
		# Una emissione per varietà deperita (zaino multi-risorsa, 2026-09-20).
		for lost in ResourceDecayService.advance_individual_decay(individual):
			individual_resource_decayed.emit(individual, lost["resource_name"], lost["quantity"])
		# Consumo del vestiario indossato (2026-10-11, richiesta utente): un giorno in meno a ogni capo addosso, dopo i suoi
		# bonus del giorno (HumanVitalsInteractionService, regola 0b, già applicata); a 0 il capo sparisce.
		for slot_index in range(individual.equipped_apparel.size()):
			var apparel_name: String = individual.get_equipped_apparel(slot_index)
			if apparel_name != "" and individual.consume_apparel_day(slot_index):
				individual_apparel_worn_out.emit(individual, apparel_name)


# Step 4 del sistema oggetti-scaduti (2026-09-05): rimuove da game_data.expired_objects i record
# scaduti secondo ExpiredObjectCalculator.is_expired, valutati contro le ExpiredObjectRules del
# proprio object_type (get_object_rules — null e quindi skip se un futuro tipo non avesse ancora
# un .tres). Iterazione ALL'INDIETRO con remove_at, stesso idioma già usato per
# _apply_scheduled_human_deaths. SOLO pulizia del dato — nessun rendering/view toccati qui (la
# rappresentazione visiva, incluso far smettere di disegnare un corpo scaduto anche PRIMA che
# l'array venga fisicamente ripulito qui, resta un passo a parte).
func _cleanup_expired_objects() -> void:
	var removed_count := 0
	var i := _game_data.expired_objects.size() - 1
	while i >= 0:
		var record: Dictionary = _game_data.expired_objects[i]
		var rules := ExpiredObjectCalculator.get_object_rules(record["object_type"])
		if rules != null and ExpiredObjectCalculator.is_expired(record, rules, _game_data.year, _game_data.current_day):
			_game_data.expired_objects.remove_at(i)
			removed_count += 1
		i -= 1
	# "Always announce" come [HUMAN MORTALITY] (richiesta utente) — stampa anche "0 rimossi", non
	# solo quando succede qualcosa (a differenza di [HUMAN DEATH]/[DEAD BODY LOG], che loggano solo
	# eventi reali).
	if DebugLogging.ENABLED and DEBUG_LOG_OTHER:
		print("[EXPIRED OBJECTS CLEANUP] anno=%d, giorno=%d: %d record rimossi (rimasti: %d)" % [
			_game_data.year, _game_data.current_day, removed_count, _game_data.expired_objects.size()
		])


# Mancata sepoltura (2026-10-04, richiesta utente — funerale, ultimo passo): ogni corpo (DEAD_BODY) appena scaduto senza
# essere stato sepolto, ovunque si trovi (anche sulla lastra accanto al cumulo), viene valutato UNA volta sola (flag
# "unburied_applied" nel record, salvato). Se il popolo ha già scoperto l'idea che sblocca il cumulo sepolcrale, tutti i
# vivi del villaggio perdono ExpiredObjectRules.unburied_faith_loss di fede e unburied_happiness_loss di felicità; i
# parenti del morto (partner, genitori, figli — BodyBurialService.get_relative_ids) le perdono moltiplicate per
# unburied_relatives_multiplier al posto di quelle. Valori limitati tra 0 e il massimo. Prima della scoperta: nessun
# effetto, e il corpo resta segnato come valutato (la scoperta successiva non lo punisce a posteriori). Il villaggio è
# la popolazione del giocatore (_human_individuals), quella a cui il morto apparteneva.
func _apply_unburied_body_consequences() -> void:
	var rules := ExpiredObjectCalculator.get_object_rules(ExpiredObjectTypes.ExpiredObjectType.DEAD_BODY)
	if rules == null:
		return
	for record in _game_data.expired_objects:
		if record["object_type"] != ExpiredObjectTypes.ExpiredObjectType.DEAD_BODY or bool(record.get("unburied_applied", false)):
			continue
		if not ExpiredObjectCalculator.is_expired(record, rules, _game_data.year, _game_data.current_day):
			_warn_unburied_body(record, rules)
			continue
		record["unburied_applied"] = true
		if not _is_burial_idea_discovered():
			continue
		_apply_unburied_penalty(record, rules)
		unburied_body_expired.emit(BodyBurialService.get_body_name(record))


# Preavviso (2026-10-04, richiesta utente): un corpo a terra (non in spalla) a cui restano al massimo
# ExpiredObjectRules.unburied_warning_days giorni, una volta sola (flag "unburied_warned" nel record, salvato), solo dopo
# la scoperta dell'idea del cumulo. Prima della scoperta il corpo non viene segnato: può essere avvisato più tardi.
func _warn_unburied_body(record: Dictionary, rules: ExpiredObjectRules) -> void:
	if rules.unburied_warning_days <= 0 or bool(record.get("unburied_warned", false)) or ExpiredObjectCalculator.is_carried(record):
		return
	var days_remaining := ExpiredObjectCalculator.get_days_remaining(record, rules, _game_data.year, _game_data.current_day)
	if days_remaining > rules.unburied_warning_days or not _is_burial_idea_discovered():
		return
	record["unburied_warned"] = true
	unburied_body_warning.emit(BodyBurialService.get_body_name(record), days_remaining)


# true se il popolo ha scoperto l'idea che sblocca il cumulo sepolcrale (BuildingRules.required_idea_id di "burial";
# nessuna idea richiesta = scoperta).
func _is_burial_idea_discovered() -> bool:
	var burial_rules := BuildingCalculator.get_building_rules("burial")
	if burial_rules == null:
		return false
	if burial_rules.required_idea_id == "":
		return true
	return _human_folk != null and _human_folk.completed_ideas.has(burial_rules.required_idea_id)


func _apply_unburied_penalty(record: Dictionary, rules: ExpiredObjectRules) -> void:
	var relative_ids := BodyBurialService.get_relative_ids(record, _human_individuals)
	var log_enabled := DebugLogging.ENABLED and DebugLogging.SHOW_RITE_LOGS
	if log_enabled:
		print("[RITE] mancata sepoltura di %s: -%.0f fede e -%.0f felicità al villaggio, x%.1f ai parenti." % [
			BodyBurialService.get_body_name(record), rules.unburied_faith_loss, rules.unburied_happiness_loss,
			rules.unburied_relatives_multiplier
		])
	# Valore assoluto R del villaggio del morto (2026-10-12, passo 4 Folk/Village): anche senza centro (una perdita, non
	# un guadagno); mai sotto 0 (Village.add_influence_value).
	var dead_village_id := int((record.get("type_specific_data", {}) as Dictionary).get("village_id", -1))
	var dead_village: Village = _human_folk.find_village(dead_village_id) if _human_folk != null else null
	if dead_village != null and rules.unburied_village_religion_loss > 0.0:
		dead_village.add_influence_value(InfluenceService.InfluenceType.RELIGIOUS, -rules.unburied_village_religion_loss)
		if log_enabled:
			print("[RITE]   valore religioso di %s: -%.0f (totale %.2f)." % [
				dead_village.get_display_name(), rules.unburied_village_religion_loss,
				dead_village.get_influence_value(InfluenceService.InfluenceType.RELIGIOUS)
			])
	for individual in _human_individuals:
		var is_relative := relative_ids.has(individual.id)
		var multiplier := rules.unburied_relatives_multiplier if is_relative else 1.0
		var faith_before := individual.current_faith
		var happiness_before := individual.current_happiness
		individual.current_faith = clampf(individual.current_faith - rules.unburied_faith_loss * multiplier, 0.0, maxf(individual.max_faith, 0.0))
		individual.current_happiness = clampf(
			individual.current_happiness - rules.unburied_happiness_loss * multiplier, 0.0, maxf(individual.max_happiness, 0.0)
		)
		if log_enabled:
			print("[RITE]   #%d %s%s: fede %.1f -> %.1f, felicità %.1f -> %.1f." % [
				individual.id, individual.name,
				" (parente: %s)" % ReligiousRiteEffectService._relative_kind_text(relative_ids[individual.id]) if is_relative else "",
				faith_before, individual.current_faith, happiness_before, individual.current_happiness
			])


# Step 3 del piano coupling (2026-09-05): formazione coppie FERTILE_ADULT/senza-partner, chiamata
# da _on_day_advanced sopra al giorno 15 fisso. Stessa fonte di durate EFFETTIVE (scalate per Era)
# già passata a check_mortality in _run_annual_human_mortality_determination sotto — un solo posto
# di verità per età/age_band, mai due fonti diverse nello stesso anno.
func _run_annual_human_coupling() -> void:
	if _human_individuals.is_empty():
		return
	var durations_male := _game_data.era_effective_age_band_durations_male
	var durations_female := _game_data.era_effective_age_band_durations_female
	var formed := HumanCouplingIndividualService.form_couples(
		_human_individuals, _game_data.get_absolute_day(), durations_male, durations_female
	)
	if not DebugLogging.ENABLED or not DEBUG_LOG_COUPLING:
		return
	if formed.is_empty():
		print("[HUMAN COUPLING] anno=%d: nessuna nuova coppia formata" % _game_data.year)
		return
	var details: Array[String] = []
	for pair in formed:
		var a: HumanIndividual = pair["a"]
		var b: HumanIndividual = pair["b"]
		details.append("#%d %s + #%d %s" % [a.id, a.name, b.id, b.name])
	print("[HUMAN COUPLING] anno=%d: %d coppie formate -> %s" % [
		_game_data.year, formed.size(), ", ".join(details)
	])


# Step 3 del piano riproduzione (2026-09-06): concepimento (SOLO concepimento, nessun parto)
# FERTILE_ADULT/FERTILE_ADULT senza figlio sotto soglia, chiamata da _on_day_advanced sopra al
# giorno 20 fisso (prima 110). Fissa solo il giorno del concepimento (vedi _apply_scheduled_conceptions). Stessa fonte di durate EFFETTIVE già passata a check_mortality/form_couples —
# un solo posto di verità per età/age_band. era_rules risolto qui da EraCalculator.get_era_rules
# (stesso canale già esistente usato per la cache delle durate in GameData.set_current_era) — MAI
# un nuovo canale di cache per le probabilità scalari di Reproduction, verificato con l'utente
# 2026-09-06: qui basta una singola moltiplicazione scalare fatta al momento in
# HumanConceptionIndividualService, non serve nulla di pre-calcolato.
#
# Log "[HUMAN CONCEPTION]" NON dietro DEBUG_LOG_* (richiesta utente): è il log nuovo che serve
# vedere, a differenza dei due riepiloghi esistenti sopra appena nascosti. Include il tempo (ms)
# della sola fase di query "figli sotto soglia" per l'intero gruppo — richiesta utente, verifica
# empirica del costo invece di darlo per scontato.
#
# Log ESPLICATIVO (richiesta utente, 2026-09-06) — non solo il conteggio finale: mostra ogni fase
# della cascata (A: idonee -> B: scartate per spaziamento, CON la soglia in anni -> C: candidate al
# tiro, CON probabilità ed esito OK/NO per ciascuna -> concepimenti finali), così è chiaro dove
# "si perdono" le donne che sembravano poter concepire ma non l'hanno fatto. Ogni segmento con
# lista vuota viene omesso dai dettagli (mai "0 scartate: " senza nulla dopo), tranne il primo
# (idonee) e l'ultimo (concepimenti), sempre presenti anche a zero — sono i due estremi della
# cascata, utili anche quando non c'è nulla in mezzo da mostrare.
func _run_annual_human_conception() -> void:
	if _human_folk == null or _human_folk.human_rules_ref == null or _human_individuals.is_empty():
		return
	var era_rules := EraCalculator.get_era_rules(_game_data.current_era_name)
	if era_rules == null:
		return
	var durations_male := _game_data.era_effective_age_band_durations_male
	var durations_female := _game_data.era_effective_age_band_durations_female
	var result := HumanConceptionIndividualService.run_conception(
		_human_individuals, _game_data.get_absolute_day(), durations_male, durations_female,
		_human_folk.human_rules_ref, era_rules
	)
	var query_time_ms: float = result["query_time_usec"] / 1000.0
	var scheduled: Array[HumanIndividual] = result["scheduled"]
	for woman in scheduled:
		_game_data.human_event_schedule.add(HumanEventSchedule.Kind.CONCEPTION, woman.scheduled_conception_day, woman)
	if not DebugLogging.ENABLED:
		return
	var eligible_women: Array[HumanIndividual] = result["eligible_women"]
	var excluded_already_pregnant: Array[HumanIndividual] = result["excluded_already_pregnant"]
	var excluded_self_not_fertile: Array[HumanIndividual] = result["excluded_self_not_fertile"]
	var excluded_partner_not_fertile: Array[HumanIndividual] = result["excluded_partner_not_fertile"]
	var excluded_partner_missing: Array[HumanIndividual] = result["excluded_partner_missing"]
	var excluded_self_sick: Array[HumanIndividual] = result["excluded_self_sick"]
	var excluded_partner_sick: Array[HumanIndividual] = result["excluded_partner_sick"]
	var discarded_for_spacing: Array[HumanIndividual] = result["discarded_for_spacing"]
	var candidates: Array[HumanIndividual] = result["candidates"]
	var min_birth_spacing_years: int = result["min_birth_spacing_years"]
	var conception_probability: float = result["conception_probability"]

	# Stage fase (A) — "coppie totali" (richiesta utente, 2026-09-06: sapere anche QUANTE coppie
	# esistevano prima di qualunque esclusione, non solo il risultato "idonee") + "escluse", con
	# motivo per ciascuna (già incinta / lei non più fertile / partner non più fertile / partner
	# introvabile — quest'ultimo un caso difensivo, non dovrebbe capitare). SEMPRE presenti, anche
	# a zero escluse (stesso principio di "scartate per spaziamento" sotto: l'assenza di uno stage
	# si legge come "controllo non fatto", non come "zero", quindi vanno mostrati comunque).
	var excluded_total := (
		excluded_already_pregnant.size() + excluded_self_not_fertile.size()
		+ excluded_partner_not_fertile.size() + excluded_partner_missing.size()
		+ excluded_self_sick.size() + excluded_partner_sick.size()
	)
	var total_couples := eligible_women.size() + excluded_total
	var excluded_details: Array[String] = []
	for woman in excluded_already_pregnant:
		excluded_details.append("#%d %s (già incinta)" % [woman.id, woman.name])
	for woman in excluded_self_not_fertile:
		excluded_details.append("#%d %s (lei non più fertile)" % [woman.id, woman.name])
	for woman in excluded_partner_not_fertile:
		excluded_details.append("#%d %s (partner non più fertile)" % [woman.id, woman.name])
	for woman in excluded_partner_missing:
		excluded_details.append("#%d %s (partner introvabile)" % [woman.id, woman.name])
	for woman in excluded_self_sick:
		excluded_details.append("#%d %s (lei a letto)" % [woman.id, woman.name])
	for woman in excluded_partner_sick:
		excluded_details.append("#%d %s (partner a letto)" % [woman.id, woman.name])

	# Stage "scartate per spaziamento" SEMPRE presente, anche a zero (richiesta utente, 2026-09-06 —
	# la sua ASSENZA veniva letta come "il controllo non è stato fatto", non come "0 scartate":
	# a differenza degli altri stage, questo è un controllo che gira comunque su ogni idonea, quindi
	# va confermato esplicitamente anche quando non scarta nessuno). Solo l'elenco nomi resta
	# condizionato (mai ": " seguito da nulla).
	var stages: Array[String] = []
	stages.append("%d coppie totali" % total_couples)
	stages.append(
		"%d escluse per fertilità/gravidanza/salute%s" % [
			excluded_total, (": " + ", ".join(excluded_details)) if excluded_total > 0 else ""
		]
	)
	stages.append("%d donne idonee (coppia FERTILE_ADULT)" % eligible_women.size())
	stages.append(
		"%d scartate per figlio sotto soglia (soglia<=%d anni)%s" % [
			discarded_for_spacing.size(), min_birth_spacing_years,
			(": " + _format_individuals(discarded_for_spacing)) if not discarded_for_spacing.is_empty() else ""
		]
	)
	if not candidates.is_empty():
		var candidate_details: Array[String] = []
		for woman in candidates:
			candidate_details.append("#%d %s %s" % [woman.id, woman.name, "OK" if scheduled.has(woman) else "NO"])
		stages.append("%d candidate al tiro (prob=%.1f%%): %s" % [
			candidates.size(), conception_probability * 100.0, ", ".join(candidate_details)
		])
	var scheduled_details: Array[String] = []
	for woman in scheduled:
		scheduled_details.append("#%d %s (%s)" % [woman.id, woman.name, _format_absolute_day(woman.scheduled_conception_day)])
	stages.append(
		"%d concepimenti fissati" % scheduled.size()
		if scheduled.is_empty() else
		"%d concepimenti fissati: %s" % [scheduled.size(), ", ".join(scheduled_details)]
	)
	DebugLogging.print_event("[HUMAN CONCEPTION] tiro anno=%d: %s (query figli-sotto-soglia: %.3f ms)" % [
		_game_data.year, " -> ".join(stages), query_time_ms
	])


# Formatta una lista di HumanIndividual come "#id nome, #id nome, ..." — stesso formato compatto
# già usato in tutti i log di questo file (HUMAN COUPLING/HUMAN BIRTH/ecc.), estratto qui perché
# _run_annual_human_conception sopra lo ripete tre volte (idonee scartate, candidate, concepimenti).
func _format_individuals(individuals: Array[HumanIndividual]) -> String:
	var details: Array[String] = []
	for individual in individuals:
		details.append("#%d %s" % [individual.id, individual.name])
	return ", ".join(details)


# Risoluzione annuale delle gravidanze (vedi HumanBirthIndividualService per la logica di
# dettaglio — hair_color/skin_color/father_id vengono SOLO da pending_child_*, mai da un nuovo
# tiro o da woman.partner_id), chiamata ogni giorno da _on_day_advanced sopra. Nessun tiro
# sesso pesato (50/50 puro, confermato). Effetto nato-morto (tiro sopravvivenza figlio) ed effetto
# morte materna (tiro sopravvivenza madre, 2026-09-06) sono entrambi ORA reali e completamente
# indipendenti l'uno dall'altro — vedi il ciclo su birth_results sotto.
#
# individual_born emesso DOPO
# che il neonato è già in _human_individuals (append fatto dentro HumanBirthIndividualService
# stesso, array condiviso per riferimento) — GameScene crea la view in risposta.
#
# Log "[HUMAN BIRTH]" NON dietro DEBUG_LOG_* (richiesta utente, stesso trattamento di
# "[HUMAN CONCEPTION]" sopra): è il log nuovo che serve vedere — resta comunque dietro
# DebugLogging.ENABLED come tutti gli altri log di questo file.
#
# Parti sparsi (2026-11-09): non più al giorno 20 per tutte, ma ogni giorno per le sole donne iscritte nel registro per
# oggi (ancora nel roster, ancora incinte, col giorno del parto uguale a oggi — annullamento pigro come per le morti).
func _apply_scheduled_births() -> void:
	var absolute_today := _game_data.get_absolute_day()
	var due: Array = _game_data.human_event_schedule.take(HumanEventSchedule.Kind.BIRTH, absolute_today)
	if due.is_empty():
		return
	if _human_folk == null or _human_folk.human_rules_ref == null:
		return
	var era_rules := EraCalculator.get_era_rules(_game_data.current_era_name)
	if era_rules == null:
		return
	var mothers: Array[HumanIndividual] = []
	for woman: HumanIndividual in due:
		if woman.is_pregnant and woman.scheduled_birth_day == absolute_today and _human_individuals.has(woman):
			mothers.append(woman)
	if mothers.is_empty():
		return
	var result := HumanBirthIndividualService.run_births(
		mothers, _human_individuals, _game_data, _human_folk.human_rules_ref, era_rules
	)
	# birth_results: un elemento per OGNI gravidanza risolta (successo O nato-morto), non più tre
	# array paralleli — vedi HumanBirthIndividualService.run_births per il perché del cambio.
	var birth_results: Array[Dictionary] = result["birth_results"]
	# individual_born per i nati VIVI, human_stillbirth per i nati morti (entry["newborn"] == null
	# — vedi HumanBirthIndividualService._run_births_in_group) — Step 2 dell'effetto nato-morto,
	# 2026-09-06. Effetto morte materna (STEP 2/3, 2026-09-06): DOPO il segnale sul figlio (nato
	# vivo o nato-morto, comunque già risolto), se il tiro sopravvivenza-madre è fallito risolviamo
	# PRIMA la custodia dell'eventuale figlio a carico (_transfer_or_orphan_dependent_child, deve
	# girare mentre mother.dependent_child_id è ancora leggibile e PRIMA che _kill_individual la
	# rimuova) e SOLO DOPO chiamiamo la pipeline di morte esistente, riusata as-is: rimozione da
	# _human_individuals, death_events, notifica popup (già generica, userà "death_cause_
	# childbirth"), azzeramento partner_id del padre superstite (_free_partner_if_any, invariato —
	# evento separato da dependent_child_id, entrambi si applicano). mother_index ricalcolato FRESCO
	# per ogni morte (mai un indice cacheato): se più madri muoiono nello stesso anno, ogni
	# _kill_individual precedente ha già spostato gli indici di chi viene dopo nell'array.
	for entry in birth_results:
		var mother: HumanIndividual = entry["mother"]
		var newborn: HumanIndividual = entry["newborn"]
		if newborn != null:
			# Nascita (2026-10-10, richiesta utente — evento di felicità): tutto il villaggio guadagna felicità, i genitori di
			# più al posto del valore del villaggio. Il neonato no.
			var birth_rules := HumanVitalsInteractionService.get_human_rules(mother)
			if birth_rules != null:
				var parent_ids := {}
				for parent_id in [newborn.mother_id, newborn.father_id]:
					if int(parent_id) != -1:
						parent_ids[int(parent_id)] = true
				HumanVitalsInteractionService.apply_happiness_event(
					_human_individuals, birth_rules.birth_village_happiness_gain, parent_ids,
					birth_rules.birth_parent_happiness_gain, newborn.id, "nascita di %s" % newborn.name
				)
			# Casa per chi ne è senza (2026-10-18, refactoring GameScene blocco 5c — prima in GameScene, subito prima della
			# vista del neonato).
			AssignHouseService.assign_pending_residents(_world, _human_individuals, _game_data.get_absolute_day(), {},
				"nascita di %s #%d" % [newborn.name, newborn.id])
			individual_born.emit(newborn)
		else:
			human_stillbirth.emit(mother)
		var roll: Dictionary = entry["survival_roll"]
		if not roll["mother_survived_roll"]:
			# La custodia del figlio a carico passa ora da _kill_individual (a OGNI morte, qualunque causa).
			var mother_index := _human_individuals.find(mother)
			if mother_index != -1:
				var mother_age_at_death := mother.get_age_years(_game_data.get_absolute_day())
				_kill_individual(
					mother, mother_index, DeathTypes.DeathCause.CHILDBIRTH, _game_data.current_day, mother_age_at_death
				)
	# Stesso motivo/meccanismo di _apply_scheduled_human_deaths: la scheda 👨‍👩‍👧 mostra
	# il totale, appena cambiato sopra — senza questo resterebbe coi dati vecchi fino al
	# prossimo rollover d'anno. _kill_individual (se chiamata sopra) lo aggiorna già da sé ad ogni
	# morte materna, questo emit resta comunque necessario per il caso "solo nascite, nessuna
	# morte materna quest'anno".
	human_population_changed.emit()
	if not DebugLogging.ENABLED:
		return
	# "sopravvivenza_figlio" e "sopravvivenza_madre" hanno ORA ENTRAMBI un effetto reale (STEP 3
	# effetto nato-morto + STEP 3 effetto morte materna, 2026-09-06): un fallimento del primo
	# produce un nato-morto (nessun #id/nome, l'individuo non è mai stato creato); un fallimento
	# del secondo aggiunge "MADRE DECEDUTA (causa: parto)" alla riga, indipendentemente dall'esito
	# del figlio (i due tiri restano completamente slegati, come da progetto).
	var details: Array[String] = []
	for entry in birth_results:
		var mother: HumanIndividual = entry["mother"]
		var newborn: HumanIndividual = entry["newborn"]
		var roll: Dictionary = entry["survival_roll"]
		var mother_roll_text := "SUCCESSO" if roll["mother_survived_roll"] else "FALLIMENTO"
		var mother_outcome_suffix := "" if roll["mother_survived_roll"] else " | MADRE DECEDUTA (causa: parto)"
		if roll.get("mother_bedridden", false):
			mother_outcome_suffix = " | madre a letto" + mother_outcome_suffix
		if newborn != null:
			details.append(
				"#%d %s -> #%d %s (padre #%d) [sopravvivenza_figlio: %.1f%% -> SUCCESSO, sopravvivenza_madre: %.1f%% -> %s]%s" % [
					mother.id, mother.name, newborn.id, newborn.name, newborn.father_id,
					roll["child_survival_probability"] * 100.0,
					roll["mother_survival_probability"] * 100.0, mother_roll_text,
					mother_outcome_suffix,
				]
			)
		else:
			details.append(
				"#%d %s -> NATO MORTO [sopravvivenza_figlio: %.1f%% -> FALLIMENTO, sopravvivenza_madre: %.1f%% -> %s]%s" % [
					mother.id, mother.name,
					roll["child_survival_probability"] * 100.0,
					roll["mother_survival_probability"] * 100.0, mother_roll_text,
					mother_outcome_suffix,
				]
			)
	DebugLogging.print_event("[HUMAN BIRTH] anno=%d giorno=%d: %d esiti -> %s" % [
		_game_data.year, _game_data.current_day, birth_results.size(), ", ".join(details)
	])


# Concepimenti del giorno (2026-11-09): le donne iscritte nel registro per oggi dal tiro annuale. Annullamento pigro
# (fuori dal roster o giorno cambiato: saltata in silenzio). Chi non ha più un partner vivo perde il concepimento.
func _apply_scheduled_conceptions() -> void:
	var absolute_today := _game_data.get_absolute_day()
	var due: Array = _game_data.human_event_schedule.take(HumanEventSchedule.Kind.CONCEPTION, absolute_today)
	if due.is_empty():
		return
	var details: Array[String] = []
	for woman: HumanIndividual in due:
		if woman.scheduled_conception_day != absolute_today or not _human_individuals.has(woman):
			continue
		var father := HumanConceptionIndividualService.conceive(woman, _human_individuals, absolute_today)
		if father == null:
			details.append("#%d %s SALTATO (nessun partner vivo)" % [woman.id, woman.name])
			continue
		_game_data.human_event_schedule.add(HumanEventSchedule.Kind.BIRTH, woman.scheduled_birth_day, woman)
		details.append("#%d %s incinta di #%d %s, parto %s" % [
			woman.id, woman.name, father.id, father.name, _format_absolute_day(woman.scheduled_birth_day)
		])
	if DebugLogging.ENABLED and not details.is_empty():
		print("[HUMAN CONCEPTION] anno=%d giorno=%d: %s" % [_game_data.year, _game_data.current_day, ", ".join(details)])


# "anno A giorno G" da un giorno assoluto, per i log di concepimento e parto.
func _format_absolute_day(absolute_day: int) -> String:
	return "anno %d giorno %d" % [
		floori(float(absolute_day) / float(GameData.DAYS_PER_YEAR)), posmod(absolute_day, GameData.DAYS_PER_YEAR)
	]


func _on_year_rolled_over() -> void:
	DebugLogging.print_event("GameTimeService: nuovo anno, year=%d" % _game_data.year)
	# Coesione (2026-10-14): calo annuale, poi le serie di fine anno per le statistiche (popolazione, coesione, medie,
	# influenze, edifici), prima della determinazione della mortalità: StatisticsSnapshotService.
	VillageCohesionService.apply_annual_decay(_human_folk)
	VillageCohesionService.apply_annual_outcrop_gain(_human_folk, _world)
	StatisticsSnapshotService.record_year_end(_game_data, _human_individuals, _human_folk, _world)
	# Storia della partita (M5/G8, 2026-12-12): morti raggruppate dell'anno appena finito.
	ChronicleService.on_year_end(_game_data, _human_individuals.size())
	# Ossario (2026-11-14): i sepolti da OSSUARY_YEARS anni liberano il posto nel cumulo.
	BodyBurialService.move_old_to_ossuary(_world, _game_data.year)
	_run_annual_human_mortality_determination()
	# Registro (2026-11-09): il giro giornaliero di oggi (giorno 0) è già passato prima di questo segnale, quindi
	# chi ha estratto il giorno 0 muore adesso — prima moriva al giorno 0 dell'anno DOPO.
	_apply_scheduled_human_deaths()


# Registro per giorno (2026-11-09): ricostruito dai campi scheduled_* salvati, all'aggancio al clock (partita
# nuova o caricata). Solo i giorni ancora da venire: il giro di oggi è già passato quando si salva.
func _rebuild_human_event_schedule() -> void:
	var schedule := _game_data.human_event_schedule
	schedule.clear()
	var absolute_today := _game_data.get_absolute_day()
	for individual in _human_individuals:
		if individual.scheduled_death_day > _game_data.current_day:
			schedule.add(HumanEventSchedule.Kind.DEATH, _death_absolute_day(individual), individual)
		# Concepimento fissato ma con il giorno già passato (non dovrebbe capitare): tolto, altrimenti la donna resterebbe
		# esclusa da ogni tiro futuro.
		if individual.scheduled_conception_day != -1:
			if individual.scheduled_conception_day > absolute_today:
				schedule.add(HumanEventSchedule.Kind.CONCEPTION, individual.scheduled_conception_day, individual)
			else:
				individual.scheduled_conception_day = -1
		if individual.is_pregnant:
			# Salvataggi precedenti ai parti sparsi: incinta senza giorno del parto -> il prossimo giorno 20, quando avrebbe
			# partorito col sistema vecchio. Giorno già passato (non dovrebbe capitare): domani.
			if individual.scheduled_birth_day == -1:
				var birth_year := _game_data.year if _game_data.current_day < 20 else _game_data.year + 1
				individual.scheduled_birth_day = birth_year * GameData.DAYS_PER_YEAR + 20
			elif individual.scheduled_birth_day <= absolute_today:
				individual.scheduled_birth_day = absolute_today + 1
			schedule.add(HumanEventSchedule.Kind.BIRTH, individual.scheduled_birth_day, individual)


# scheduled_death_day è un giorno dell'anno corrente (estratto a capodanno), non assoluto.
func _death_absolute_day(individual: HumanIndividual) -> int:
	return _game_data.year * GameData.DAYS_PER_YEAR + individual.scheduled_death_day


# Step 5 del piano mortalità (2026-09-05): determinazione + assegnazione scheduled_death_day
# annuale sulla popolazione umana REALE — prima di questo step girava solo isolatamente sui dati
# fittizi di res://tools/mortality_test/.
#
# Gira SOLO sulla popolazione a piena simulazione: oggi _human_individuals È già solo quella (un
# solo Folk/insediamento esiste nel progetto, nessuna rappresentazione aggregata "lontana" per gli
# umani ancora — a differenza degli animali non c'è un secondo livello da filtrare qui). Quando in
# futuro esisterà un equivalente umano del LOD animale (popolazioni umane rappresentate solo in
# forma aggregata), questo metodo andrà limitato ai soli individui a piena simulazione, stesso
# principio già seguito da WorldTimeService per gli animali (Livello 2 vs aggregato Livello 1).
func _run_annual_human_mortality_determination() -> void:
	if _human_folk == null or _human_folk.human_rules_ref == null or _human_individuals.is_empty():
		return
	# Durate EFFETTIVE (scalate per Era corrente), non le durate BASE di HumanRules — bugfix,
	# richiesta utente, 2026-09-05: prima il gate age_band e la curva di probabilità leggevano
	# rules.age_band_durations_male/female direttamente, ignorando EraRules.
	# longevity_multiplier_by_age — un individuo poteva risultare ancora FERTILE_ADULT/MATURE_ADULT
	# qui mentre i pannelli (che già usavano game_data.era_effective_age_band_durations_male/female)
	# lo mostravano OLD. Stessa fonte già usata da GameScene per i pannelli, un solo posto di verità.
	var durations_male := _game_data.era_effective_age_band_durations_male
	var durations_female := _game_data.era_effective_age_band_durations_female
	# Tiro per abitante (2026-12-03, richiesta utente: chi muore, cosa è uscito e quanto serviva): stampato da
	# check_mortality ([HUMAN MORTALITY ROLL], solo maturi e anziani: gli altri non tirano), dietro DEBUG_LOG_MORTALITY.
	# Sostituisce il vecchio [HUMAN MORTALITY DEBUG], che mostrava la soglia ma non il tiro.
	var marked := HumanMortalityIndividualService.check_mortality(
		_human_individuals, _human_folk.human_rules_ref, _game_data.get_absolute_day(), durations_male, durations_female,
		DebugLogging.ENABLED and DEBUG_LOG_MORTALITY
	)
	for individual in marked:
		_game_data.human_event_schedule.add(HumanEventSchedule.Kind.DEATH, _death_absolute_day(individual), individual)
	if not DebugLogging.ENABLED or not DEBUG_LOG_MORTALITY:
		return
	if marked.is_empty():
		print("[HUMAN MORTALITY] anno=%d: nessun individuo marcato per morire" % _game_data.year)
		return
	var details: Array[String] = []
	for individual in marked:
		details.append("#%d %s (giorno %d)" % [individual.id, individual.name, individual.scheduled_death_day])
	print("[HUMAN MORTALITY] anno=%d: %d individui marcati per morire quest'anno -> %s" % [
		_game_data.year, marked.size(), ", ".join(details)
	])


# Step 6 del piano mortalità (2026-09-05): applicazione REALE delle morti programmate dallo
# Step 5 (HumanIndividual.scheduled_death_day) — rimozione da _human_individuals/allineamento
# di il totale, pulizia partner_id del coniuge superstite (vedi _free_partner_if_any sotto).
#
# Step 9 (2026-09-05): il corpo per-singolo-individuo è stato estratto in _kill_individual sotto —
# condiviso con kill_individual_now (morte immediata di debug, causa MURDER, mai passa da
# scheduled_death_day). Comportamento del percorso OLD_AGE qui INVARIATO, solo il codice è ora
# condiviso invece che duplicato.
func _apply_scheduled_human_deaths() -> void:
	if _human_individuals.is_empty():
		return
	var today := _game_data.current_day
	# any_removed è INDIPENDENTE da DebugLogging.ENABLED (bugfix in corso d'opera: prima si
	# decideva se emettere human_population_changed guardando removed_log_lines, popolato SOLO a
	# log abilitati — con ENABLED=false il segnale non sarebbe mai scattato, lasciando la scheda
	# 👨‍👩‍👧 stantia anche a fronte di rimozioni vere).
	var any_removed := false
	var removed_log_lines: Array[String] = []
	# Registro per giorno (2026-11-09): solo gli iscritti di oggi, non più tutta la popolazione. Annullamento pigro:
	# salta chi non è più nel roster o il cui giorno di morte è cambiato (vedi HumanEventSchedule).
	var absolute_today := _game_data.get_absolute_day()
	for individual: HumanIndividual in _game_data.human_event_schedule.take(HumanEventSchedule.Kind.DEATH, absolute_today):
		if _death_absolute_day(individual) != absolute_today:
			continue
		var i := _human_individuals.find(individual)
		if i == -1:
			continue
		var age_at_death := individual.get_age_years(_game_data.get_absolute_day())
		var partner_freed := _kill_individual(
			individual, i, individual.scheduled_death_cause, today, age_at_death
		)
		any_removed = true
		if DebugLogging.ENABLED:
			removed_log_lines.append("#%d %s (eta'=%d, causa=%s%s)" % [
				individual.id, individual.name, age_at_death,
				_cause_debug_name(individual.scheduled_death_cause),
				", coniuge liberato" if partner_freed else ""
			])
	if not any_removed:
		return
	# Nessuna riga se oggi non muore nessuno (a differenza del riepilogo annuale sopra, che
	# stampa sempre) — evita spam giornaliero, richiesta utente.
	if DebugLogging.ENABLED and DEBUG_LOG_DEATHS and not removed_log_lines.is_empty():
		print("[HUMAN DEATH] giorno=%d: %s" % [today, ", ".join(removed_log_lines)])
	# Solo ora (dopo TUTTE le rimozioni/il totale del giorno) — vedi commento sul signal.
	human_population_changed.emit()


# Step 9c del piano mortalità (2026-09-05): morte IMMEDIATA di debug (bottone "Kill (debug)" su
# HumanIndividualInfoPanel), causa sempre MURDER — deliberatamente NON passa da
# scheduled_death_day/scheduled_death_cause: quel meccanismo è pensato per "un giorno a caso di
# QUEST'anno" (giorno-dell'anno, non assoluto), quindi se il tick di oggi fosse già passato
# impostarlo ora farebbe morire l'individuo tra un anno, non oggi (analisi discussa con l'utente).
# Qui invece si chiama subito _kill_individual con il giorno vero di oggi.
#
# Indice trovato per RIFERIMENTO (Array.find usa l'uguaglianza di default per Object = identità),
# non per id — coerente con come questa classe non ha mai un indice stabile a parte quello
# nell'array stesso. No-op silenzioso se l'individuo non è (più) nel roster, stesso principio
# difensivo di _free_partner_if_any.
# `cause` (2026-10-31): anche la morte per sete, che scatta a metà giornata (GameSimulation.tick_frame).
func kill_individual_now(individual: HumanIndividual, cause: DeathTypes.DeathCause = DeathTypes.DeathCause.MURDER) -> void:
	var index := _human_individuals.find(individual)
	if index == -1:
		return
	var age_at_death := individual.get_age_years(_game_data.get_absolute_day())
	var partner_freed := _kill_individual(
		individual, index, cause, _game_data.current_day, age_at_death
	)
	if DebugLogging.ENABLED and DEBUG_LOG_DEATHS:
		print("[HUMAN DEATH] kill immediato: #%d %s (eta'=%d, causa=%s%s)" % [
			individual.id, individual.name, age_at_death, _cause_debug_name(cause),
			", coniuge liberato" if partner_freed else ""
		])
	# Fuori dal ciclo giornaliero, nessun batch da attendere — stesso segnale che
	# _apply_scheduled_human_deaths emette a fine giornata, qui subito.
	human_population_changed.emit()


# Elaborazione condivisa di UNA morte, qualunque sia la causa/il chiamante (Step 9, 2026-09-05 —
# estratta da _apply_scheduled_human_deaths, che la chiama per OLD_AGE; kill_individual_now sopra
# la chiama per MURDER, immediatamente, senza mai passare da scheduled_death_day). age_at_death
# passato dal chiamante (non ricalcolato qui) — entrambi i chiamanti lo calcolano comunque per il
# proprio log, evita di farlo due volte. Ritorna partner_freed così ciascun chiamante può comporre
# il proprio messaggio di log nel proprio formato, senza che questa funzione sappia nulla di log.
#
# Step 8 (2026-09-05): il DeathEvent è costruito PRIMA di _free_partner_if_any e PRIMA della
# rimozione dal roster sotto, così spouse_id cattura il partner_id del defunto come snapshot ("il
# coniuge al momento della morte", altrimenti perso). -1 = nessun partner, stessa convenzione di
# HumanIndividual.partner_id stesso.
func _kill_individual(
	individual: HumanIndividual, index: int, cause: DeathTypes.DeathCause, day: int, age_at_death: int
) -> bool:
	# Mezzo da traino (2026-10-23, travois): per ora si perde con il morto (vedi HumanIndividual.towed_resource).
	# Custodia del figlio a carico (2026-09-19, richiesta utente): a OGNI morte, qualunque causa, mentre
	# dependent_child_id e' ancora leggibile e l'individuo e' ancora nel roster (il padre e' cercato li').
	# Se il padre non puo' prenderlo in carico il bambino resta orfano, vedi _apply_daily_starvation.
	_transfer_or_orphan_dependent_child(individual)
	# Corpo in spalla (2026-10-04, cumulo sepolcrale passo 2): chi muore mentre porta un corpo lo posa dove si trova,
	# prima di diventare a sua volta un corpo.
	BodyBurialService.put_down_carried_body(individual)
	# Morto per la ferita da battaglia (2026-12-07): nel resoconto della banda passa tra gli uccisi.
	BandFightService.on_villager_died(individual, _game_data, cause)
	# Fiducia nel capo (2026-12-12, eventi puntuali): disgrazie del villaggio e lutto dei familiari, prima che il morto
	# esca dalla lista.
	ChiefTrustService.on_death(individual, cause, _human_individuals)
	# Attrezzi della cintura (2026-10-19, richiesta utente): non finiscono nella tomba, cadono in un mucchio accanto al
	# corpo con i loro usi residui e tornano in magazzino come ogni mucchio (PileJobProvider). Zaino e vestiario no.
	# Chi parte (LEFT_VILLAGE, 2026-12-12) se li porta via.
	if cause != DeathTypes.DeathCause.LEFT_VILLAGE:
		GroundPileService.drop_entries(
			_game_data, individual.home_macro_coords, individual.position, individual.take_equipped_tools_as_entries(), _world
		)
	_game_data.death_events.append({
		"individual_id": individual.id,
		"name": individual.name,
		"sex": individual.sex,
		"age_at_death": age_at_death,
		"cause": cause,
		"year": _game_data.year,
		"day": day,
		"spouse_id": individual.partner_id,
		# Genitori (2026-10-06, riga Figli del pannello individuo): i figli morti si ritrovano dal registro delle morti.
		# Assenti nei record salvati prima di questa data: lì il ripiego è birth_events (GameScene._resolve_children).
		"mother_id": individual.mother_id,
		"father_id": individual.father_id,
		# Villaggio al momento della morte (2026-10-12, statistiche per villaggio), -1 = nessuno. Non ricostruibile dopo.
		"village_id": individual.village_ref.id if individual.village_ref != null else -1,
	})
	# Storia della partita (M6, 2026-12-12): decano o maestro.
	ChronicleService.on_individual_died(_game_data, individual, cause, age_at_death, _human_individuals)
	# Log di verifica SEPARATO dal riepilogo "[HUMAN DEATH]" (mai toccato, richiesta esplicita) —
	# conferma che l'evento è stato davvero registrato in game_data.death_events e mostra il
	# conteggio totale accumulato (utile anche per controllare che sopravviva a un save/load).
	if DebugLogging.ENABLED and DEBUG_LOG_DEATHS:
		print("[DEATH LOG] registrato: %s (totale eventi finora: %d)" % [
			_game_data.death_events[-1], _game_data.death_events.size()
		])
	# Step 3 del sistema oggetti-scaduti (2026-09-05): comparsa di un DEAD_BODY, in parallelo al
	# DeathEvent sopra — stesso momento (PRIMA della rimozione dal roster sotto, individual.position
	# è ancora quella al momento della morte), stesso anno/giorno passati al DeathEvent (year/day
	# qui sotto coincidono esattamente con quelli appena scritti sopra). Nessuna rimozione/
	# decadimento/visual qui — solo la comparsa del dato (Step 4 se ne occuperà).
	var body_record := {
		"object_type": ExpiredObjectTypes.ExpiredObjectType.DEAD_BODY,
		"individual_id": individual.id,
		"position": individual.position,
		# Step 6 (2026-09-05): necessario per il hit-test di selezione (DeadBodySelectorController),
		# stesso identico bisogno di HumanIndividual.home_macro_coords — senza questo campo,
		# candidate.position non sarebbe traducibile nello spazio locale della cella centrale per un
		# corpo comparso in una macrocella diversa da quella attualmente al centro. Generico (non
		# type_specific_data): riguarda DOVE il record vive, non COSA il tipo specifico comporta —
		# rilevante per qualunque futuro ExpiredObjectType con una posizione nel mondo.
		"home_macro_coords": individual.home_macro_coords,
		"appeared_at_year": _game_data.year,
		"appeared_at_day": day,
		# Step 5 (2026-09-05): snapshot dell'aspetto al momento della morte — DeadBodyView lo userà
		# per disegnare il corpo (stessa scala/colori di quando l'individuo era vivo), senza dover
		# tenere in vita l'HumanIndividual originale (già rimosso dal roster poco sotto). Tutti
		# valori int/enum, già JSON-nativi come il resto del record — vedi commento sopra su
		# GameSaveService/GameLoadService, nessuna gestione speciale oltre quella già esistente per
		# expired_objects nel suo complesso. "name" aggiunto allo Step 6 per DeadBodyInfoPanel
		# (String, anch'esso già JSON-nativo).
		"type_specific_data": {
			"name": individual.name,
			# Villaggio al momento della morte (2026-10-12, passo 4 Folk/Village): a chi togliere il valore R per la
			# mancata sepoltura (_apply_unburied_penalty). -1 = nessuno; assente nei record precedenti.
			"village_id": individual.village_ref.id if individual.village_ref != null else -1,
			"sex": individual.sex,
			"age_at_death": age_at_death,
			"cause": cause,
			"hair_color": individual.hair_color,
			"clothing_color": individual.clothing_color,
			# Colore del busto al momento della morte (2026-10-11, vestiario — HumanIndividualView.body_draw_color): il corpo
			# a terra resta del colore che aveva in vita. Stringa html; i record precedenti ne sono privi (ricade sul tratto).
			"body_color": HumanIndividualView.body_draw_color_now(individual, _game_data).to_html(),
			# Carnagione (2026-09-06) — stesso trattamento di hair_color/clothing_color sopra, per
			# completezza dello snapshot. Nessun consumo visivo ancora: SKIN_COLOR in
			# HumanIndividualView (ereditato da DeadBodyView) resta oggi una costante fissa, non
			# pilotata per-individuo, esattamente come per un individuo vivo — innocuo finché
			# HumanTypes.SkinColor ha un solo membro possibile.
			"skin_color": individual.skin_color,
			# Parentela (2026-10-04, cumulo sepolcrale passo 2): id di genitori e partner al momento della morte, -1 =
			# nessuno (stessa convenzione di HumanIndividual). L'id del defunto è "individual_id" del record. I record
			# precedenti restano senza queste chiavi: chi le legge usa .get(chiave, -1).
			"mother_id": individual.mother_id,
			"father_id": individual.father_id,
			"partner_id": individual.partner_id,
			# Leadership al momento della morte (2026-10-04, corteo funebre esteso): quanti abitanti oltre ai parenti
			# vengono convocati (BodyBurialService.convoke_funeral_procession). Record precedenti: .get(..., 0.0).
			"skill_leadership": individual.skill_leadership,
		},
	}
	# Rapito (2026-12-06): nessun corpo; il record serve solo per i parenti nell'evento di felicità sotto.
	if not DeathTypes.leaves_alive(cause):
		_game_data.expired_objects.append(body_record)
	# Log di verifica, stesso stile/scopo di "[DEATH LOG]" sopra per death_events — conferma che il
	# record è stato registrato in game_data.expired_objects e mostra il conteggio totale.
	if DebugLogging.ENABLED and DEBUG_LOG_DEATHS and not DeathTypes.leaves_alive(cause):
		print("[DEAD BODY LOG] registrato: %s (totale oggetti scaduti finora: %d)" % [
			_game_data.expired_objects[-1], _game_data.expired_objects.size()
		])
	# Morte (2026-10-10, richiesta utente — evento di felicità): tutto il villaggio perde felicità, i parenti (partner,
	# genitori, figli, dal record del corpo appena registrato) di più al posto del valore del villaggio. Si somma
	# all'eventuale calo successivo per il corpo rimasto insepolto (_apply_unburied_penalty).
	# Chi parte (LEFT_VILLAGE, 2026-12-12) non è un lutto: nessun calo di felicità.
	var death_rules := HumanVitalsInteractionService.get_human_rules(individual)
	if death_rules != null and cause != DeathTypes.DeathCause.LEFT_VILLAGE:
		HumanVitalsInteractionService.apply_happiness_event(
			_human_individuals, -death_rules.death_village_happiness_loss,
			BodyBurialService.get_relative_ids(body_record, _human_individuals),
			-death_rules.death_relative_happiness_loss, individual.id, "morte di %s" % individual.name
		)
	var partner_freed := _free_partner_if_any(individual)
	# EMESSO PRIMA della rimozione sotto, con l'indice ancora valido (la scena oggi toglie la vista per id).
	individual_died.emit(individual, index, age_at_death, partner_freed, cause, day)
	_human_individuals.remove_at(index)
	# Case dei vivi riassegnate (2026-10-18, refactoring GameScene blocco 5c — prima in GameScene._on_human_individual_died).
	AssignHouseService.assign_pending_residents(_world, _human_individuals, _game_data.get_absolute_day(), {},
		"morte di %s #%d" % [individual.name, individual.id])
	return partner_freed


# Nome causa per il SOLO log console di debug (non tr(), non user-facing — vedi GameScene per il
# testo del popup, che resta un'altra cosa) — chiave enum minuscola, es. "old_age"/"murder".
func _cause_debug_name(cause: DeathTypes.DeathCause) -> String:
	return String(DeathTypes.DeathCause.keys()[cause]).to_lower()


# Libera partner_id del coniuge superstite di `deceased`, se presente — trovato per scansione
# lineare su _human_individuals (stesso costo già accettato altrove nel progetto per array
# analoghi, es. GameScene._find_building_by_id). MAI mother_id/father_id, di nessuno: restano
# dangling, puramente genealogici (già deciso in sessione precedente). Nessun crash se il
# coniuge non viene trovato (già rimosso in precedenza, o riferimento dangling per altri motivi)
# — skip silenzioso, come richiesto.
func _free_partner_if_any(deceased: HumanIndividual) -> bool:
	if deceased.partner_id == -1:
		return false
	for other in _human_individuals:
		if other.id == deceased.partner_id:
			other.partner_id = -1
			return true
	return false


# Custodia del figlio a carico alla morte di `mother` (2026-09-06, esteso 2026-09-19: ora chiamata da
# _kill_individual a OGNI morte, qualunque causa, non piu' solo il parto) — se ha un figlio a carico
# (dependent_child_id != -1), il riferimento passa al
# padre di quel figlio, se vivo, reperibile e libero — stesso identico campo/meccanismo di
# GameScene._sync_dependent_child_position, che legge dependent_child_id da CHIUNQUE lo tenga
# valorizzato, mai assumendo che sia la madre biologica (nessuna modifica lì necessaria — vedi
# ricognizione, nessun controllo di sesso su questo campo). In OGNI altro caso il bambino resta
# orfano, SEMPRE con lo stesso fallback silenzioso, nessuna distinzione di trattamento: padre
# morto/non trovato, OPPURE padre già occupato con un altro figlio a carico (dependent_child_id
# diverso da quello di questa madre — es. ereditato da una compagna precedente deceduta) sono
# trattati identicamente — nessuna regola su quale dei due figli "vince" in quest'ultimo caso,
# nessun log/avviso di sorta (richiesta esplicita utente, 2026-09-06): è un caso limite raro ma
# previsto, il fallback "resta orfano" è già di per sé il comportamento corretto, senza bisogno di
# visibilità aggiuntiva.
func _transfer_or_orphan_dependent_child(mother: HumanIndividual) -> void:
	if mother.dependent_child_id == -1:
		return
	var child: HumanIndividual = null
	for candidate in _human_individuals:
		if candidate.id == mother.dependent_child_id:
			child = candidate
			break
	if child == null:
		# Il figlio non è (più) nel roster — nulla da trasferire, dependent_child_id sparirà
		# comunque con la madre tra un attimo.
		return
	var father: HumanIndividual = null
	for candidate in _human_individuals:
		if candidate.id == child.father_id:
			father = candidate
			break
	if father == null:
		return
	if father.dependent_child_id != -1:
		return
	father.dependent_child_id = mother.dependent_child_id
	mother.dependent_child_id = -1


# Morte per fame (2026-09-19, richiesta utente), una volta al giorno per l'INTERA popolazione, dopo il
# consumo calorico. Aggiorna HumanIndividual.starvation_days e uccide (causa STARVATION) chi raggiunge
# STARVATION_DAYS:
#   - individuo che consuma calorie (fascia diversa da INFANT): "in fame" se body_calories <= 0;
#   - INFANT (non consuma calorie): "in fame" se nessun individuo del roster lo porta
#     (dependent_child_id uguale al suo id), cioe' e' orfano.
# Il contatore si azzera il giorno in cui la condizione cessa. Le uccisioni passano da _kill_individual
# (death_events, corpo, popup con "death_cause_starvation", custodia del figlio a carico); l'indice e'
# ricalcolato fresco per ogni morte.
func _apply_daily_starvation() -> void:
	if _human_individuals.is_empty():
		return
	var carried_child_ids: Dictionary = {}
	for individual in _human_individuals:
		if individual.dependent_child_id != -1:
			carried_child_ids[individual.dependent_child_id] = true
	var doomed: Array[HumanIndividual] = []
	for individual in _human_individuals:
		var age_band := HumanCalculator.get_age_band(
			_game_data.era_effective_age_band_durations_male, _game_data.era_effective_age_band_durations_female,
			individual.sex, individual.get_age(_game_data.get_absolute_day())
		)
		var starving: bool
		if age_band == HumanTypes.AgeBand.INFANT:
			starving = not carried_child_ids.has(individual.id)
		else:
			starving = individual.body_calories <= 0.0
		individual.starvation_days = (individual.starvation_days + 1) if starving else 0
		if individual.starvation_days >= STARVATION_DAYS:
			doomed.append(individual)
	_kill_doomed(doomed, DeathTypes.DeathCause.STARVATION)


# Uccide `doomed` con la stessa causa (fame), via _kill_individual (death_events, corpo, popup "death_cause_<causa>",
# figlio a carico); l'indice è ricalcolato fresco per ogni morte.
func _kill_doomed(doomed: Array[HumanIndividual], cause: DeathTypes.DeathCause) -> void:
	if doomed.is_empty():
		return
	var removed_log_lines: Array[String] = []
	for individual in doomed:
		var index := _human_individuals.find(individual)
		if index == -1:
			continue
		var age_at_death := individual.get_age_years(_game_data.get_absolute_day())
		var partner_freed := _kill_individual(
			individual, index, cause, _game_data.current_day, age_at_death
		)
		if DebugLogging.ENABLED:
			removed_log_lines.append("#%d %s (eta'=%d, causa=%s%s)" % [
				individual.id, individual.name, age_at_death,
				_cause_debug_name(cause), ", coniuge liberato" if partner_freed else ""
			])
	if DebugLogging.ENABLED and DEBUG_LOG_DEATHS and not removed_log_lines.is_empty():
		print("[HUMAN DEATH] giorno=%d: %s" % [_game_data.current_day, ", ".join(removed_log_lines)])
	human_population_changed.emit()


# Morte per malattia (2026-10-24, richiesta utente): chi ha la salute a 0 muore lo stesso giorno, causa ILLNESS (WOUNDS
# se aveva solo ferite, 2026-10-25: HealthConditionService.death_cause). Stesso
# percorso della fame (_kill_individual: death_events, corpo, popup "death_cause_illness", figlio a carico).
func _apply_daily_illness_deaths() -> void:
	var doomed: Array[HumanIndividual] = []
	for individual in _human_individuals:
		if individual.current_health <= 0.0:
			doomed.append(individual)
	if doomed.is_empty():
		return
	var removed_log_lines: Array[String] = []
	for individual in doomed:
		var index := _human_individuals.find(individual)
		if index == -1:
			continue
		var age_at_death := individual.get_age_years(_game_data.get_absolute_day())
		var cause := HealthConditionService.death_cause(individual)
		var partner_freed := _kill_individual(
			individual, index, cause, _game_data.current_day, age_at_death
		)
		if DebugLogging.ENABLED:
			removed_log_lines.append("#%d %s (eta'=%d, causa=%s%s)" % [
				individual.id, individual.name, age_at_death,
				_cause_debug_name(cause), ", coniuge liberato" if partner_freed else ""
			])
	if DebugLogging.ENABLED and DEBUG_LOG_DEATHS and not removed_log_lines.is_empty():
		print("[HUMAN DEATH] giorno=%d: %s" % [_game_data.current_day, ", ".join(removed_log_lines)])
	human_population_changed.emit()


# Placeholder: nessuna reazione ancora, solo il collegamento richiesto (vedi doc di testa al
# file). Prossimo consumo reale probabilmente qui, quando arriverà una logica per-stagione.
func _on_season_ended(season: GameTypes.Season) -> void:
	# Partenze per coesione bassa (2026-12-12, CohesionDepartureService): sotto 15 parte un nucleo per villaggio.
	CohesionDepartureService.on_season_changed(_human_individuals, _game_data, _world, _leave_village)


func _leave_village(individual: HumanIndividual) -> void:
	kill_individual_now(individual, DeathTypes.DeathCause.LEFT_VILLAGE)
