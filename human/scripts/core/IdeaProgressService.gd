class_name IdeaProgressService
extends RefCounted

# Primo consumatore reale del modello dati Idea/Folk (2026-09-07, richiesta utente — prima erano
# solo campi dichiarati, nessuna logica). *Service stateless (RefCounted, static func — stesso
# pattern di HumanStaminaIndividualService.recalculate_max_stamina, stessa cartella): opera su un
# Folk passato dal chiamante, nessuno stato proprio. Non conosce BuildBar/GameScene — segnala un
# completamento solo col valore di ritorno (bool), il chiamante decide se/come reagire (vedi
# GameScene._debug_add_thought, che richiama _refresh_building_slots_buildable SOLO quando torna
# true — lo stesso punto di aggancio predisposto nel passo precedente).


# Incrementa i pensieri investiti nell'Idea attiva di `folk` (scelta dal giocatore, vedi
# select_idea sotto — se nessuna è attiva il pensiero non finisce in nessuna idea) e, se il costo
# viene raggiunto, la completa.
# Ritorna true SOLO nel frame/chiamata in cui un'Idea viene completata (mai per un investimento che
# non la conclude) — il chiamante lo usa per sapere quando propagare il cambiamento altrove (es.
# BuildBar), senza dover ricontrollare da sé completed_ideas prima/dopo.
static func add_thoughts(folk: Folk, amount: int) -> bool:
	# Contatore aggregato (2026-09-10, richiesta utente — "toglilo [il limite], fai che il counter
	# ne accumula ancora anche se non fa scattare nulla": col vecchio comportamento, una volta
	# esaurite tutte le Idee disponibili, ogni pensiero depositato dopo quel punto veniva perso
	# silenziosamente, "return false" sotto usciva PRIMA di scrivere qualunque cosa — un Folk che
	# aveva già completato tutte le idee raggiungibili smetteva di fatto di accumulare qualunque
	# progresso visibile, anche se il giocatore continuava a far pensare i propri individui).
	# folk.thoughts_count è ESATTAMENTE il campo lasciato pronto per questo (vedi Folk.gd: "Nessuna
	# logica lo incrementa ancora in questo passo: solo il campo dichiarato, pronto per essere
	# scritto da un futuro DepositThoughtAction") — incrementato qui SEMPRE, incondizionatamente,
	# prima di qualunque `return false` sotto: un pensiero depositato conta sempre per il totale
	# aggregato, che ci sia o meno un'Idea attiva pronta a consumarlo. Già persistito in save/load
	# (GameSaveService/GameLoadService, invariati — il campo esisteva già), nessuna modifica lì
	# necessaria.
	folk.thoughts_count += amount
	# Consigli strategici (2026-11-27): giorni senza pensieri azzerati.
	StrategicHintService.note_thought_deposited(GameSettings.active_game_data)
	if folk.active_idea_id == "":
		# Nessuna Idea attiva (2026-09-21, richiesta utente — la scelta è del giocatore, vedi
		# select_idea sotto, non più automatica): il pensiero depositato è PERSO ai fini della
		# ricerca. Nessun errore, thoughts_invested/completed_ideas restano invariati; conta solo
		# nel totale aggregato folk.thoughts_count, già incrementato sopra.
		return false

	var active_idea := IdeaCalculator.get_idea(folk.active_idea_id)
	if active_idea == null:
		# Difensivo: active_idea_id valorizzato ma il .tres non è risolvibile — non dovrebbe
		# succedere con dati coerenti (non fallisce silenziosamente sull'incremento, ma nemmeno
		# tenta un cast su null).
		return false

	folk.thoughts_invested[folk.active_idea_id] = folk.thoughts_invested.get(folk.active_idea_id, 0) + amount
	if folk.thoughts_invested[folk.active_idea_id] < active_idea.thoughts_cost:
		return false

	folk.completed_ideas.append(folk.active_idea_id)
	ChronicleService.on_idea_completed(null, folk.active_idea_id)  # Storia della partita (G2).
	folk.thoughts_invested.erase(folk.active_idea_id)
	folk.active_idea_id = ""
	return true


# Suggerimenti comprati dal mercante (2026-11-29, richiesta utente — MerchantVisitService): `amount` pensieri entrano
# nell'idea `idea_id`, attiva o no. Non contano nei pensieri depositati (folk.thoughts_count, consigli strategici) e non
# fissano il decadimento (lo fissa solo il cambio d'idea attiva, IdeaDecayService). Ritorna -1 se l'idea non c'è o è
# già completata (suggerimenti persi), 0 se aggiunti, 1 se l'idea si è completata (il chiamante lo propaga come per
# add_thoughts).
static func add_merchant_thoughts(folk: Folk, idea_id: String, amount: int) -> int:
	var idea := IdeaCalculator.get_idea(idea_id)
	if folk == null or idea == null or amount <= 0 or folk.completed_ideas.has(idea_id):
		return -1
	var invested := int(folk.thoughts_invested.get(idea_id, 0)) + amount
	if invested < idea.thoughts_cost:
		folk.thoughts_invested[idea_id] = invested
		return 0
	folk.completed_ideas.append(idea_id)
	ChronicleService.on_idea_completed(null, idea_id)  # Storia della partita (G2).
	folk.thoughts_invested.erase(idea_id)
	folk.idea_decay_due_day.erase(idea_id)
	if folk.active_idea_id == idea_id:
		folk.active_idea_id = ""
	return 1


# Idea regalata (2026-10-01, richiesta utente — DiscoveryHintRules.grant_idea_id): completata senza pensieri né
# controllo dei prerequisiti. Azzera i pensieri investiti, la scadenza del decadimento e l'idea attiva se era
# questa (IdeaDecayService ignora comunque le idee completate). Ritorna true solo se l'idea è stata aggiunta ora
# (false se già completata o id non risolvibile): il chiamante propaga il completamento come per add_thoughts.
static func grant_idea(folk: Folk, idea_id: String) -> bool:
	if folk == null or folk.completed_ideas.has(idea_id) or IdeaCalculator.get_idea(idea_id) == null:
		return false
	folk.completed_ideas.append(idea_id)
	ChronicleService.on_idea_completed(null, idea_id)  # Storia della partita (G2).
	folk.thoughts_invested.erase(idea_id)
	folk.idea_decay_due_day.erase(idea_id)
	if folk.active_idea_id == idea_id:
		folk.active_idea_id = ""
	return true


# Prerequisiti di `idea` non ancora completati (2026-11-13, regali in attesa dei prerequisiti).
static func missing_prerequisites(folk: Folk, idea: Idea) -> Array[String]:
	var missing: Array[String] = []
	if folk == null or idea == null:
		return missing
	for prerequisite_id in idea.prerequisites:
		if not folk.completed_ideas.has(prerequisite_id):
			missing.append(prerequisite_id)
	return missing


# "Disponibile" = non ancora completata e con TUTTI i prerequisites già in folk.completed_ideas
# (l'idea attiva stessa resta disponibile: chi distingue "in ricerca" è il chiamante, vedi
# TechTreePanel._state_of).
static func is_available(folk: Folk, idea: Idea) -> bool:
	if folk.completed_ideas.has(idea.id) or idea.discovery_only:
		return false
	# Passaggio d'Era (2026-12-13): le idee di un'Era non ancora raggiunta restano chiuse (EraAdvanceService).
	if not EraAdvanceService.is_idea_era_open(idea, GameSettings.active_game_data):
		return false
	for prerequisite_id in idea.prerequisites:
		if not folk.completed_ideas.has(prerequisite_id):
			return false
	return true


# Scelta del giocatore (2026-09-21, richiesta utente — sostituisce la vecchia scelta automatica per
# ordine alfabetico): rende `idea_id` l'idea attiva di `folk`. Ritorna false (nessuna modifica) se
# l'id non si risolve o l'idea non è disponibile (già completata, prerequisiti mancanti). Cambiare
# idea attiva NON tocca thoughts_invested: il progresso resta per-idea e riprende da dove era se il
# giocatore ci torna.
#
# current_day/era_rules servono al decadimento dei pensieri (vedi IdeaDecayService): l'idea che
# smette di essere attiva parte con la sua scadenza di grazia, quella che torna attiva la perde.
static func select_idea(folk: Folk, idea_id: String, current_day: int, era_rules: EraRules) -> bool:
	var idea := IdeaCalculator.get_idea(idea_id)
	if idea == null or not is_available(folk, idea):
		return false
	if folk.active_idea_id == idea_id:
		return true
	IdeaDecayService.on_idea_deactivated(folk, folk.active_idea_id, current_day, era_rules)
	folk.active_idea_id = idea_id
	IdeaDecayService.on_idea_activated(folk, idea_id)
	return true


# Idea "coperta" (2026-09-21, richiesta utente — TechTreePanel e popup di sblocco): almeno un
# prerequisito non è né completato né disponibile (o non esiste). Idee senza prerequisiti sono
# sempre visibili.
static func is_hidden(folk: Folk, idea: Idea) -> bool:
	# Idea solo da scoperta (Idea.discovery_only): coperta finché non arriva in regalo.
	if idea.discovery_only and not folk.completed_ideas.has(idea.id):
		return true
	for prerequisite_id in idea.prerequisites:
		if folk.completed_ideas.has(prerequisite_id):
			continue
		var prerequisite := IdeaCalculator.get_idea(prerequisite_id)
		if prerequisite == null or not is_available(folk, prerequisite):
			return true
	return false


# Edificio non ancora scoperto (2026-11-01, richiesta utente — BuildBar): richiede un'idea non ancora completata. In
# anticipo lo si legge solo tra gli sblocchi dell'idea, nell'albero.
static func is_building_undiscovered(folk: Folk, rules: BuildingRules) -> bool:
	return folk != null and rules.required_idea_id != "" and not folk.completed_ideas.has(rules.required_idea_id)


# Filtro per IdeaUnlocksService.format_lines (parametro is_hidden): uno sblocco che è un'idea ancora
# coperta va mostrato come "???", altrimenti ne rivelerebbe il nome. Edifici/risorse mai nascosti.
static func is_unlock_hidden(folk: Folk, kind: StringName, unlock_id: String) -> bool:
	if kind != &"idea":
		return false
	var unlocked := IdeaCalculator.get_idea(unlock_id)
	return unlocked != null and is_hidden(folk, unlocked)
