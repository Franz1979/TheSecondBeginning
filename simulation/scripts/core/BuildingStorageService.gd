class_name BuildingStorageService
extends RefCounted

# Storage per un SINGOLO edificio (2026-09-09, richiesta utente — Step 2, gestione a SLOT: uno slot
# contiene UNA SOLA risorsa alla volta, "slot univoci" — sostituisce il modello Step 1, dove
# storage_slot_count/storage_space_per_slot erano solo moltiplicati insieme per una capacità totale
# di SPAZIO, senza vincolo su quanti TIPI di risorsa diversi potessero convivere) — funzioni
# statiche stateless, stesso pattern di TaskFactory/TerrainScatteredResourceService: nessuna
# istanza, opera sempre su un Building passato dal chiamante. Legge/scrive Building.stored_resources
# e BuildingRules.storage_slot_count/storage_space_per_slot/accepted_categories (già esistenti).
#
# FORMATO stored_resources (2026-09-09, richiesta utente — Step 3 decadimento a lotto unico):
# resource_name -> {"quantity": int, "decay_fraction": float}, non più resource_name -> int diretto
# (vecchio formato Step 1/2). decay_fraction è una MEDIA PESATA sulla quantità di tutto ciò che è
# stato depositato nel tempo per quel resource_name in questo edificio (vedi store() sotto per la
# formula) — un "lotto unico" per tipo di risorsa per edificio, non un lotto per singolo deposito:
# depositare pietre già leggermente decadute sopra pietre fresche fa avanzare la decay_fraction
# media di tutte, mai due sotto-pile separate tracciate a parte. ResourceDecayService.
# advance_building_decay è l'unico altro punto che scrive decay_fraction (avanzamento giornaliero);
# ogni funzione qui sotto che legge una entry usa SEMPRE .get("quantity"/"decay_fraction", ...) —
# mai un cast diretto a int come nel vecchio formato — retrocompatibilità con save pre-decadimento
# gestita da GameLoadService (vedi lì), non qui: questo file assume SEMPRE il formato nuovo.
#
# ATTREZZI COME ISTANZE (2026-09-26, richiesta utente — step 1: il magazzino): SOLO per le risorse di
# categoria TOOL (ToolInstance.is_tool_resource) la voce può avere una terza chiave, "used_instances":
# Array di istanze USATE (ToolInstance, oggi {"remaining_uses": int}). "quantity" resta il TOTALE dei
# pezzi (nuovi + usati) — i nuovi si ricavano per differenza (quantity - used_instances.size()) — così
# ogni lettore esterno di "quantity" (UI, WarehouseSelectionService, ProductionService, RetrieveAction…)
# resta corretto senza modifiche, e spazio/slot non cambiano (un'istanza occupa lo stesso space_per_unit
# di un pezzo nuovo). La chiave c'è solo se la lista non è vuota: una voce senza istanze è identica al
# formato di sempre. Invariante: used_instances.size() <= quantity, ogni istanza utilizzabile (> 0 usi).
# Ingresso: store() per i pezzi nuovi, store_tool_instance() per un pezzo usato (a usi pieni rientra
# tra i nuovi, rotto viene rifiutato). Uscita: withdraw_tool_units() restituisce le unità con il loro
# stato (prima le istanze più consumate, poi i nuovi); withdraw()/withdraw_stored() applicano lo stesso
# ordine ma restituiscono solo il conteggio. Tutte le altre risorse restano esattamente come prima.
#
# MODELLO A SLOT: ogni risorsa occupa ceil(spazio_totale_risorsa / storage_space_per_slot) slot
# INTERI (arrotondati per eccesso — un'unità non si spezza mai tra due slot), mai condivisi con
# un'altra risorsa (es. 6 slot pietre + 3 slot rami = 9/9, nessuno spazio residuo nell'ultimo slot
# di ciascun gruppo utilizzabile da un tipo diverso). Questo è PIÙ RESTRITTIVO del semplice
# "spazio totale libero" del modello Step 1 in caso di frammentazione: due risorse che insieme
# userebbero meno spazio della capacità totale possono comunque riempire tutti gli slot se ciascuna
# lascia un resto parziale nel proprio ultimo slot (vedi store() sotto per il calcolo esatto).
#
# Spazio sempre in termini di SecondaryResourceRules.space_per_unit (stessa unità già usata da
# PickUpAction/HumanIndividual.max_carry_capacity per lo zaino individuale) — un edificio non ha
# un'unità di misura propria diversa, stesso "spazio" astratto su entrambi i lati.

# Vero se esiste ALMENO UN Building COMPLETO con vera capacità di storage (2026-09-13/14, richiesta
# utente — "bonus di partenza" per il fabbisogno stick di SetupSiteAction: NON legato a "questo è il
# primo edificio della partita" — legato a "esiste GIÀ ALTROVE nel villaggio spazio di storage
# utilizzabile", indipendentemente da quanti edifici sono già stati costruiti prima o dopo: se
# l'unico storage esistente venisse in futuro demolito, il prossimo cantiere torna a ricevere il
# bonus automaticamente, nessuna logica "solo se è il primo in assoluto"). Scansione lineare di
# world.buildings, stesso principio "costo accettabile finché il numero di edifici resta piccolo"
# già assunto altrove nel progetto (es. TaskPersistenceService._find_building_by_id,
# HumanIndividualActionService._find_building_by_id). `get_capacity(building) > 0` (2026-09-14,
# richiesta utente — FIX: prima controllava solo storage_slot_count > 0, ignorando
# storage_space_per_slot: "storage slot e storage space", ENTRAMBI devono dare capacità reale >0,
# stessa formula già usata da get_capacity sotto — un tipo con uno dei due a 0, es. Stick Tent/
# Pebble Circle, storage_slot_count=storage_space_per_slot=0, non conta come "storage reale" anche
# se completo). `is_complete` obbligatorio: un cantiere che ha ricevuto il proprio bonus di
# partenza e non è ancora finito non deve "sbloccare" il ciclo normale per il PROSSIMO cantiere —
# solo uno storage DAVVERO utilizzabile lo fa. Richiamata ad OGNI attivazione di SetupSiteAction
# (mai cachata).
static func world_has_any_storage_building(world: World) -> bool:
	if world == null:
		return false
	# Postazioni di lavoro escluse (2026-09-27): il loro storage è riservato alla produzione e non fa da magazzino
	# generico (WarehouseSelectionService.find_best le esclude), quindi non conta come "storage reale" — un focolare
	# con slot non toglie il bonus di partenza al primo sito di deposito.
	for building in world.buildings:
		if building.is_complete and get_capacity(building) > 0 and building.rules != null and not building.rules.is_workstation:
			return true
	return false


# Slot effettivi del magazzino (2026-10-10, effetti dello stato "Danneggiato" — passo 2): a metà per difetto, mai sotto 1,
# se l'edificio è danneggiato (Building.get_effective_capacity); lo spazio per slot non cambia, quindi la capienza è la
# metà. Quello che c'è già resta anche oltre: gli slot liberi e il depositabile non scendono sotto zero, quindi non entra
# altro finché non si torna sotto. Tutte le letture "quanti slot ha" passano da qui (ricerca del magazzino compresa,
# via get_max_depositable).
static func get_slot_count(building: Building) -> int:
	if building == null or building.rules == null:
		return 0
	return building.get_effective_capacity(building.rules.storage_slot_count)


static func get_capacity(building: Building) -> int:
	if building == null or building.rules == null:
		return 0
	return get_slot_count(building) * building.rules.storage_space_per_slot


static func get_used_space(building: Building) -> float:
	if building == null:
		return 0.0
	var used := 0.0
	for resource_name in building.stored_resources.keys():
		var entry: Dictionary = building.stored_resources[resource_name]
		var quantity: int = int(entry.get("quantity", 0))
		var resource_rules := CaloricCalculator.get_caloric_source_rules(String(resource_name))
		# Nei contenitori dell'Attrezzeria (2026-11-13, StorageContainerService): nessuno spazio di magazzino.
		if resource_rules == null or StorageContainerService.uses_container(building, resource_rules):
			continue
		used += float(quantity) * resource_rules.space_per_unit
	# Casse di spedizione (2026-12-13, ShippingCrateService): la merce promessa è ancora qui, occupa spazio.
	var crated := ShippingCrateService.building_totals(building)
	for resource_name in crated:
		var crate_rules := CaloricCalculator.get_caloric_source_rules(String(resource_name))
		if crate_rules == null or StorageContainerService.uses_container(building, crate_rules):
			continue
		used += float(crated[resource_name]) * crate_rules.space_per_unit
	return used


# Spazio totale libero — metrica GENERICA (usata da nessun calcolo di accettazione qui dentro:
# store() sotto usa get_free_slots, più preciso perché tiene conto della frammentazione a slot).
# Resta utile come cifra riassuntiva "quanto spazio resta in totale", non come garanzia che una
# specifica risorsa possa davvero riempirlo tutto (vedi commento in testa al file).
static func get_free_space(building: Building) -> float:
	return maxf(float(get_capacity(building)) - get_used_space(building), 0.0)


# Quante unità della risorsa (dato il suo space_per_unit) entrano in UN singolo slot — 0 se
# un'unità da sola non entra nemmeno in uno slot vuoto (spazio_per_unità > storage_space_per_slot):
# caso limite, nessuna risorsa esistente oggi (pebble/stick) lo incontra mai (spazio_per_unità
# 1.0/10.0 contro slot da 50-100), ma store()/get_slots_used sotto lo trattano comunque come
# "questa risorsa non può mai essere stoccata qui" invece di un crash/comportamento indefinito.
static func _units_per_slot(building: Building, space_per_unit: float) -> int:
	if building == null or building.rules == null or space_per_unit <= 0.0:
		return 0
	return int(floor(float(building.rules.storage_space_per_slot) / space_per_unit))


# Slot INTERI necessari per `quantity` unità dato `units_per_slot` (arrotondato per eccesso — un
# ultimo slot parzialmente pieno conta comunque come 1 intero, coerente col principio "slot
# univoci" dichiarato in testa al file). units_per_slot <= 0 (risorsa che non entra mai in uno slot,
# vedi _units_per_slot sopra) ritorna comunque 1 per quantity > 0 — difensivo, non dovrebbe accadere
# con dati coerenti (store() sotto rifiuta il deposito prima di arrivare a usare questo valore).
static func _slots_for_quantity(quantity: int, units_per_slot: int) -> int:
	if quantity <= 0:
		return 0
	if units_per_slot <= 0:
		return 1
	return int(ceil(float(quantity) / float(units_per_slot)))


# Slot interi TOTALI già occupati da TUTTE le risorse stoccate (somma per tipo, ciascuno arrotondato
# per eccesso indipendentemente — vedi _slots_for_quantity) — la cifra che store() confronta con
# building.rules.storage_slot_count per decidere se un TIPO NUOVO (o l'ampliamento di uno esistente
# oltre il proprio ultimo slot) ha ancora posto.
static func get_slots_used(building: Building) -> int:
	if building == null or building.rules == null:
		return 0
	var total := 0
	# Casse di spedizione (2026-12-13, ShippingCrateService): la merce promessa conta negli slot della sua risorsa.
	var crated := ShippingCrateService.building_totals(building)
	var names: Array = building.stored_resources.keys()
	for resource_name in crated:
		if not building.stored_resources.has(resource_name):
			names.append(resource_name)
	for resource_name in names:
		var entry: Dictionary = building.stored_resources.get(resource_name, {})
		var quantity: int = int(entry.get("quantity", 0)) + int(crated.get(resource_name, 0))
		if quantity <= 0:
			continue
		var resource_rules := CaloricCalculator.get_caloric_source_rules(String(resource_name))
		# Nei contenitori dell'Attrezzeria (2026-11-13): nessuno slot.
		if resource_rules == null or StorageContainerService.uses_container(building, resource_rules):
			continue
		total += _slots_for_quantity(quantity, _units_per_slot(building, resource_rules.space_per_unit))
	return total


static func get_free_slots(building: Building) -> int:
	if building == null or building.rules == null:
		return 0
	return max(get_slot_count(building) - get_slots_used(building), 0)


# DUE livelli, ENTRAMBI devono passare (2026-09-09, richiesta utente — Building.enabled_
# categories, il filtro per-istanza): il TIPO (BuildingRules.accepted_categories, condiviso da
# ogni istanza di quel tipo) resta il tetto massimo — un'istanza non può mai accettare una
# categoria che il proprio TIPO non accetta già, indipendentemente da cosa contenga enabled_
# categories. L'ISTANZA (Building.enabled_categories) può solo RESTRINGERE ulteriormente, mai
# ampliare. Array vuoto in ENTRAMBI i campi = nessuna restrizione a quel livello (stesso
# principio di AnimalRules.suitable_biomes/SubtypeRules.suitable_biomes) — un'istanza appena
# creata (enabled_categories vuoto di default, vedi Building.gd) accetta quindi esattamente tutto
# ciò che il proprio tipo accetta, nessun comportamento diverso finché il player non deflagga
# qualcosa esplicitamente. Una risorsa non risolvibile (resource_name senza .tres valido) non è
# mai accettabile, indipendentemente da entrambi i filtri: nessuna categoria da confrontare.
#
# SOLO categoria — non dice nulla su SE c'è ancora posto (vedi store() sotto, che può comunque
# depositare 0 anche con can_accept true se gli slot sono pieni): stesso principio "domande
# diverse" già separato in get_capacity/get_used_space. Consultato SOLO da store() (controllo IN
# ENTRATA) — mai da get_used_space/get_slots_used/get_slot_breakdown, che restano una lettura pura
# di stored_resources a prescindere da questo filtro: togliere una categoria da enabled_categories
# non tocca mai ciò che è già stoccato, impedisce solo nuovi depositi futuri di quella categoria.
static func can_accept(building: Building, resource_name: String) -> bool:
	if building == null or building.rules == null:
		return false
	# Guard is_demolished (2026-09-12, richiesta utente — bugfix "deposito nel vuoto") — SEMPRE
	# valutato per primo, indipendentemente da is_complete sotto: un edificio demolito (completo o
	# meno) non deve mai accettare nulla da nessun percorso. Un individuo con una Task già in corso
	# verso questo edificio (Walk+Unload) tiene un riferimento diretto che resta valido anche dopo la
	# demolizione (vedi Building.is_demolished per il perché). Stesso rifiuto per un edificio "da demolire"
	# (2026-09-27; dal 2026-10-14 solo a demolizione iniziata, Building.is_out_of_service): non funziona più.
	if building.is_demolished or building.is_out_of_service():
		return false
	var resource_rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	if resource_rules == null:
		return false
	# Guard is_complete SOSTITUITO (2026-09-12, richiesta utente) — PRIMA (2026-09-11) rifiutava
	# INCONDIZIONATAMENTE qualunque deposito su un cantiere non finito. Nuova condizione più fine, ORA
	# A DUE FASI (2026-09-14, richiesta utente — "step 2 della build", BuildAction ora legge davvero
	# required_materials): un cantiere accetta SOLO la risorsa del fabbisogno della fase in cui si
	# trova — setup_site_material_name (BuildingRules.gd) finché site_setup_complete è false, poi
	# rules.required_materials una volta che il setup è concluso (site_setup_complete true, ancora
	# non is_complete) — mai altre risorse, mai oltre il tetto esatto di ciascuna fase (evita che un
	# cantiere accumuli scorte in eccesso come se fosse un vero magazzino). Un edificio COMPLETO non
	# passa mai da questo ramo — comportamento sotto INVARIATO per lui.
	if not building.is_complete:
		# `building.site_setup_complete` (2026-09-14, richiesta utente — bugfix "il materiale non
		# spariva mai": SetupSiteAction.on_complete ora CONSUMA il materiale, vedi quel file — ma
		# senza questo guard un deposito MANUALE tardivo, durante Clear/Build dopo che il setup è
		# già concluso, potrebbe ricrearlo da capo, restando poi lì per sempre esattamente come il
		# bug originale) — RAMO SETUP SITE (site_setup_complete==false): SOLO la risorsa del
		# fabbisogno di setup site, fino al proprio tetto esatto.
		if not building.site_setup_complete:
			if resource_name != building.rules.setup_site_material_name:
				return false
			var required_quantity: int = building.rules.setup_site_material_per_cell * building.rules.required_space
			if required_quantity <= 0:
				return false
			var stored_entry: Dictionary = building.stored_resources.get(resource_name, {})
			var stored_quantity: int = int(stored_entry.get("quantity", 0))
			return stored_quantity < required_quantity
		# RAMO BUILD (2026-09-14, richiesta utente — "step 2 della build": site_setup_complete==true,
		# ancora non is_complete) — SOLO le risorse elencate in rules.required_materials (il
		# fabbisogno della costruzione vera e propria, ora letto davvero da BuildAction, vedi quel
		# file), fino al proprio tetto esatto ciascuna. STESSA struttura del ramo setup site sopra,
		# fonte diversa (required_materials, non setup_site_material_name/per_cell) — un cantiere in
		# Clear/Build NON è comunque un vero magazzino generico, accetta solo ciò che gli serve.
		# Materiali con opzioni (2026-11-15): anche un sostituto di un materiale chiesto, finché il suo posto non è pieno
		# (MaterialOptionsService).
		var build_slot := MaterialOptionsService.slot_for(building.rules.required_materials, resource_name)
		if build_slot == "":
			return false
		var required_build_quantity: int = int(building.rules.required_materials[build_slot])
		if required_build_quantity <= 0:
			return false
		return MaterialOptionsService.missing(building.stored_resources, build_slot, required_build_quantity) > 0
	# RAMO PRODUZIONE (2026-09-23, richiesta utente — ProduceAction): con una produzione in corso
	# (Building.production_progress), i materiali di QUELLA ricetta sono accettati solo fino alla
	# quantità esatta mancante, come un cantiere — indipendentemente dai filtri di categoria sotto
	# (una workstation senza storage deve comunque ricevere i propri input). Ogni altra risorsa
	# prosegue sul ramo magazzino normale, invariato. Combustibile (2026-09-24): con una ricetta in
	# corso che ne richiede, anche le risorse con fuel_value > 0 passano da qui, fino alle unità che
	# mancano a coprirlo (ProductionService.is_production_demand/get_production_demand).
	#
	# STORAGE RISERVATO ALLA PRODUZIONE (2026-09-27, richiesta utente — campfire, BuildingRules.
	# storage_accepts_recipe_materials_only): niente ramo "quantità esatta" sopra — l'edificio ha slot propri per una
	# scorta di più cicli — ma solo ingredienti e combustibile delle sue ricette, dentro i filtri di categoria.
	#
	# FABBISOGNO DELL'ORDINE PRIMA DEI FILTRI (2026-10-02, bugfix "la corda non entra nel focolare"): ingredienti e
	# combustibile della ricetta in produzione sono SEMPRE accettati fino al fabbisogno dell'ordine
	# (_production_quota), anche negli edifici con storage riservato alla produzione e qualunque siano le categorie
	# accettate — quelle valgono solo per lo stoccaggio libero. Prima un semilavorato (es. corda, SEMI_FINISHED) chiesto
	# da una ricetta del focolare (categorie Cibo e Materiali grezzi) era escluso qui ma contato da get_max_depositable:
	# il rifornimento lo portava e lo scarico lo rifiutava. Stessa regola in get_max_depositable.
	if _production_quota(building, resource_name) > 0:
		return true
	if not _free_storage_allows(building, resource_name, resource_rules):
		return false
	# Contenitori dell'Attrezzeria (2026-11-13, vasi da semi): solo con posto nei contenitori montati.
	if StorageContainerService.uses_container(building, resource_rules) and StorageContainerService.room(building, resource_name) <= 0:
		return false
	# Capanno del campo (2026-11-15, passo 3a): solo fino al livello dei semi.
	if FieldSeedStoreService.is_seed_store(building) and FieldSeedStoreService.room(building, resource_name) <= 0:
		return false
	# Scorta di ingredienti (2026-12-11, IngredientStockService — il forno): fuori dall'ordine, solo fino al livello.
	if IngredientStockService.has_stock(building) and StorageContainerService.uses_container(building, resource_rules) \
			and IngredientStockService.room(building, resource_name) <= 0:
		return false
	return true


# Elenco degli slot OCCUPATI (mai quelli vuoti — il chiamante, es. BuildingInfoPanel, sa già
# building.rules.storage_slot_count e riempie il resto con slot vuoti nella UI), un Dictionary
# {"resource_name", "quantity", "space_used", "space_capacity"} per slot, ordinati per tipo di
# risorsa nell'ordine di building.stored_resources (ordine di INSERIMENTO, stabile — Dictionary in
# GDScript preserva l'ordine di inserimento, sopravvive a save/load perché stored_resources viene
# serializzato/deserializzato come lo stesso Dictionary). Ultimo slot di ogni gruppo tipicamente
# parziale (space_used < space_capacity) — è esattamente quello il "posto residuo" che una
# quantità aggiuntiva della STESSA risorsa riempirebbe prima di aprirne uno nuovo (vedi store()).
# Edifici il cui contenuto si vede sulla mappa (2026-11-14, scattini a ogni deposito): mucchietti del sito di deposito e
# del deposito coperto, travois appoggiati, giare della tettoia dell'acqua. Gli altri (capanna di stoccaggio, case...)
# mostrano il contenuto solo nel pannello: un deposito o un prelievo lì non va ridisegnato. Un nuovo edificio che disegna
# ciò che contiene va aggiunto qui.
static func shows_contents_on_map(building: Building) -> bool:
	if building == null:
		return false
	match building.building_type_name:
		"deposit_site", "covered_depot", TravoisRackShape.TYPE, WaterJarService.SHELTER_TYPE, HaystackShape.TYPE:
			return true
	return false


static func get_slot_breakdown(building: Building) -> Array:
	var slots: Array = []
	if building == null or building.rules == null:
		return slots
	var slot_capacity_space: int = building.rules.storage_space_per_slot
	for resource_name in building.stored_resources.keys():
		var entry: Dictionary = building.stored_resources[resource_name]
		var quantity: int = int(entry.get("quantity", 0))
		if quantity <= 0:
			continue
		var resource_rules := CaloricCalculator.get_caloric_source_rules(String(resource_name))
		# Nei contenitori dell'Attrezzeria (2026-11-13): si vedono nell'Attrezzeria del pannello, non negli slot.
		if resource_rules == null or StorageContainerService.uses_container(building, resource_rules):
			continue
		var space_per_unit: float = resource_rules.space_per_unit
		var units_per_slot := _units_per_slot(building, space_per_unit)
		# Ingrediente in essiccazione (2026-11-08, richiesta utente): uno slot vero per ogni voce di get_auto_slots, coi suoi giorni.
		if ProductionService.is_auto_progress_input(building, String(resource_name)):
			for auto_slot in get_auto_slots(building, String(resource_name)):
				var auto_quantity: int = int(auto_slot["quantity"])
				slots.append({
					"resource_name": String(resource_name),
					"quantity": auto_quantity,
					"space_used": int(round(float(auto_quantity) * space_per_unit)),
					"space_capacity": slot_capacity_space,
					"auto_days_left": ProductionService.get_auto_progress_slot_days(building, String(resource_name), float(auto_slot["progress"])),
				})
			continue
		var remaining: int = quantity
		while remaining > 0:
			var quantity_in_slot: int = min(remaining, units_per_slot) if units_per_slot > 0 else remaining
			var slot := {
				"resource_name": String(resource_name),
				"quantity": quantity_in_slot,
				"space_used": int(round(float(quantity_in_slot) * space_per_unit)),
				"space_capacity": slot_capacity_space,
			}
			slots.append(slot)
			remaining -= quantity_in_slot
	return slots


# Deposita il massimo possibile dato lo SLOT libero (non il semplice spazio totale libero — vedi
# commento in testa al file sulla frammentazione) — stesso arrotondamento floor già usato in
# PickUpAction.activate (mai frazionario). Ritorna quanto è stato EFFETTIVAMENTE depositato (può
# essere 0 se non c'è più slot disponibile, o se la categoria non è accettata) — il chiamante
# (UnloadAction) decide cosa fare del resto non depositato, questo service non lo sa né lo tocca.
#
# Formula slot: il TOTALE di slot che questa risorsa può occupare (i propri, GIÀ contati dentro
# questo budget — non sommati una seconda volta) è tutto ciò che resta dopo aver sottratto gli slot
# delle ALTRE risorse dal totale ("slot univoci", mai condivisi con un tipo diverso). Quindi:
#   slot_usati_da_altri = slot_totali_usati - slot_già_usati_da_questa_risorsa
#   slot_massimi_per_questa_risorsa = storage_slot_count - slot_usati_da_altri
#   unità_massime_raggiungibili = slot_massimi_per_questa_risorsa × unità_per_slot
#   depositabile = min(quantity_richiesta, unità_massime_raggiungibili - quantità_già_presente)
#
# `decay_fraction` (2026-09-09, richiesta utente — Step 3 decadimento) — la frazione di
# decadimento di CIÒ CHE ARRIVA (tipicamente la decay_fraction della varietà in HumanIndividual.carried_resources, vedi
# UnloadAction.on_complete, il chiamante). Se la risorsa è già presente in questo edificio, si
# FONDE con quella esistente via MEDIA PESATA sulla quantità (mai sostituita, mai scartata):
#   nuova_decay_fraction = (quantità_esistente × decay_fraction_esistente
#                            + quantità_depositata × decay_fraction_in_arrivo) / quantità_totale
# Se non ancora presente, la entry nasce direttamente con decay_fraction (nessuna media, un solo
# termine). Default 0.0 (mai deperito) per chiamanti che non hanno ancora un concetto di decadimento
# da passare — comportamento invariato per loro.
static func store(building: Building, resource_name: String, quantity: int, decay_fraction: float = 0.0) -> int:
	if quantity <= 0 or not can_accept(building, resource_name):
		return 0

	var deposit_amount: int = min(quantity, get_max_depositable(building, resource_name))
	if deposit_amount <= 0:
		return 0

	var existing_entry: Dictionary = building.stored_resources.get(resource_name, {})
	var current_quantity: int = int(existing_entry.get("quantity", 0))

	var new_quantity: int = current_quantity + deposit_amount
	# Media pesata sui soli pezzi nuovi già presenti (2026-10-11): le istanze usate hanno ciascuna il proprio
	# deperimento (ToolInstance.merged_lot_decay); senza istanze è la media sulla quantità di sempre.
	var new_decay_fraction: float = ToolInstance.merged_lot_decay(existing_entry, deposit_amount, decay_fraction)
	# Lotti (2026-11-28, StoredLotService): la consegna è un lotto suo, non si mescola con quelli già dentro.
	var lots: Array = []
	if StoredLotService.uses_lots(resource_name):
		lots = StoredLotService.get_lots(existing_entry)
		StoredLotService.add(lots, deposit_amount, decay_fraction)

	# Avanzamento automatico (2026-11-08, richiesta utente — per slot): i pezzi nuovi riempiono l'ultimo slot, con la media
	# solo lì, e quello che avanza apre uno slot nuovo da zero. Per ogni altra risorsa la chiave resta assente.
	var auto_slots: Array = []
	if ProductionService.is_auto_progress_input(building, resource_name):
		auto_slots = get_auto_slots(building, resource_name)
		_add_auto_units(auto_slots, deposit_amount, _units_per_slot_of(building, resource_name), 0.0)

	# Pezzi NUOVI: si sommano a quantity, le eventuali istanze usate già presenti restano (attrezzi).
	_write_entry(building, resource_name, new_quantity, new_decay_fraction, ToolInstance.get_used_instances(existing_entry), auto_slots, lots)
	if not auto_slots.is_empty() and DebugLogging.ENABLED and DebugLogging.SHOW_AUTO_PROGRESS_LOGS:
		print("[DRYING] %s #%d: +%d %s (totale %d), slot: %s." % [
			building.building_type_name, building.id, deposit_amount, resource_name, new_quantity, str(auto_slots)
		])
	# Usura dei contenitori (2026-11-13, vasi da semi): un uso per misura entrata.
	StorageContainerService.wear(building, resource_name, deposit_amount)
	return deposit_amount


# --- ESSICCAZIONE PER SLOT (2026-11-08, richiesta utente) ---
# La voce di un ingrediente ad avanzamento automatico tiene in ProductionService.AUTO_SLOTS_KEY un elenco di slot veri,
# {"quantity", "progress"}, dal più vecchio al più nuovo. Regola fissa: tutti pieni tranne l'ultimo, quindi quanti sono resta
# uguale a _slots_for_quantity e i conti degli slot del magazzino non cambiano. La somma delle quantità è la "quantity" della
# voce. Le voci vecchie (solo AUTO_PROGRESS_KEY, un avanzamento unico) si dividono qui con quell'avanzamento.


# Copia degli slot di `resource_name`, allineata alla quantità della voce. [] se la voce è vuota.
static func get_auto_slots(building: Building, resource_name: String) -> Array:
	var entry: Dictionary = building.stored_resources.get(resource_name, {})
	var quantity: int = int(entry.get("quantity", 0))
	if quantity <= 0:
		return []
	var slots: Array = []
	var known := 0
	for raw_slot in entry.get(ProductionService.AUTO_SLOTS_KEY, []):
		var slot_quantity: int = int(raw_slot["quantity"])
		if slot_quantity > 0:
			slots.append({"quantity": slot_quantity, "progress": float(raw_slot["progress"])})
			known += slot_quantity
	if known > quantity:
		_remove_auto_units(slots, known - quantity)
	elif known < quantity:
		_add_auto_units(slots, quantity - known, _units_per_slot_of(building, resource_name), float(entry.get(ProductionService.AUTO_PROGRESS_KEY, 0.0)))
	return slots


# Riscrive gli slot della voce (avanzamento giornaliero, ProductionService.advance_auto_progress).
static func set_auto_slots(building: Building, resource_name: String, slots: Array) -> void:
	var entry: Dictionary = building.stored_resources.get(resource_name, {})
	if entry.is_empty():
		return
	entry[ProductionService.AUTO_SLOTS_KEY] = slots
	entry.erase(ProductionService.AUTO_PROGRESS_KEY)


static func _units_per_slot_of(building: Building, resource_name: String) -> int:
	var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	return _units_per_slot(building, rules.space_per_unit) if rules != null else 0


# `amount` pezzi con avanzamento `progress`: prima nell'ultimo slot non pieno (media pesata solo lì), il resto in slot nuovi.
static func _add_auto_units(slots: Array, amount: int, units_per_slot: int, progress: float) -> void:
	var slot_size: int = units_per_slot if units_per_slot > 0 else amount
	var remaining := amount
	if not slots.is_empty():
		var last: Dictionary = slots[slots.size() - 1]
		var moved: int = mini(remaining, maxi(slot_size - int(last["quantity"]), 0))
		if moved > 0:
			var total: int = int(last["quantity"]) + moved
			last["progress"] = (float(last["quantity"]) * float(last["progress"]) + float(moved) * progress) / float(total)
			last["quantity"] = total
			remaining -= moved
	while remaining > 0:
		var new_units: int = mini(remaining, slot_size)
		slots.append({"quantity": new_units, "progress": progress})
		remaining -= new_units


# Toglie `amount` pezzi dagli slot più nuovi, i meno avanzati: si perde meno lavoro fatto e la regola degli slot resta.
static func _remove_auto_units(slots: Array, amount: int) -> void:
	var remaining := amount
	while remaining > 0 and not slots.is_empty():
		var last: Dictionary = slots[slots.size() - 1]
		var taken: int = mini(remaining, int(last["quantity"]))
		last["quantity"] = int(last["quantity"]) - taken
		remaining -= taken
		if int(last["quantity"]) <= 0:
			slots.pop_back()


# Deposita UN attrezzo usato (2026-09-26 — attrezzi come istanze, vedi testa del file). Stessi controlli
# di store() per una unità (can_accept, get_max_depositable). Istanza a usi pieni = indistinguibile da un
# pezzo nuovo: passa da store() e rientra nella quantità dei nuovi (vale anche per un attrezzo con
# max_uses <= 0, che non si usura: sempre "pieno"). Istanza parziale: quantity + 1 e l'istanza (copia)
# si aggiunge a used_instances. Rifiutata (false) se la risorsa non è un attrezzo o se l'istanza è rotta
# (0 usi) — guardia: un attrezzo che si rompe sparisce e non deve mai arrivare qui.
# Deperimento (2026-10-11, vestiario): un pezzo a usi pieni rientra nel lotto dei nuovi con il proprio deperimento
# (media pesata di store()); un pezzo parziale resta un'istanza con il suo, fuori dalla media del lotto.
static func store_tool_instance(building: Building, resource_name: String, instance: Dictionary) -> bool:
	if not ToolInstance.uses_instances(resource_name):
		return false
	# Giara con dell'acqua (2026-11-06): l'acqua sta solo nelle Tettoie dell'acqua, che non passano da qui
	# (WaterJarService.put_jar). In ogni altro deposito entra vuota: l'acqua si versa.
	if ToolInstance.get_water(instance) > 0:
		instance = instance.duplicate(true)
		ToolInstance.set_water(instance, 0)
	if ToolInstance.is_full(instance, ToolInstance.get_max_uses(resource_name)):
		return store(building, resource_name, 1, ToolInstance.get_decay_fraction(instance)) == 1
	if not ToolInstance.is_usable(instance):
		return false
	if not can_accept(building, resource_name) or get_max_depositable(building, resource_name) < 1:
		return false

	var entry: Dictionary = (building.stored_resources.get(resource_name, {}) as Dictionary).duplicate(true)
	if not entry.has("decay_fraction"):
		entry["decay_fraction"] = 0.0
	ToolInstance.add_instance_to_entry(entry, instance)
	building.stored_resources[resource_name] = entry
	return true


# Deposita in sequenza le unità di un attrezzo (istanze, es. prese dallo zaino con HumanIndividual.
# take_carried_tool_units) finché il magazzino le accetta (2026-09-26, step 2 — UnloadAction). Si ferma
# al primo rifiuto: ritorna quante unità, dall'inizio dell'Array, sono state depositate — le restanti
# restano al chiamante, che le rimette dove le aveva prese.
static func store_tool_units(building: Building, resource_name: String, units: Array) -> int:
	var stored := 0
	for unit in units:
		if not store_tool_instance(building, resource_name, unit):
			break
		stored += 1
	return stored


# Preleva fino a `quantity_requested` unità di un attrezzo restituendole CON il loro stato (2026-09-26 —
# attrezzi come istanze): un Array di istanze ToolInstance, una per unità prelevata; un pezzo nuovo
# esce come istanza a usi pieni (ToolInstance.create(max_uses)). Stessa sequenza di withdraw(): prima
# stored_resources (istanze più consumate, poi pezzi nuovi — vedi _take_stored_tool_units), poi il
# buffer di uscita della produzione (sempre pezzi nuovi), poi il travaso del buffer nello storage.
# Array vuoto se la risorsa non è un attrezzo o non c'è nulla da prelevare.
# `fullest_first` (2026-10-24, munizioni per la caccia): prima i pezzi più pieni — il buffer di uscita (sempre nuovi),
# poi stored_resources con nuovi e istanze per usi decrescenti (ToolInstance.take_units_from_entry).
static func withdraw_tool_units(building: Building, resource_name: String, quantity_requested: int, fullest_first: bool = false) -> Array:
	var units: Array = []
	if building == null or quantity_requested <= 0 or not ToolInstance.uses_instances(resource_name):
		return units
	if building.is_out_of_service():
		return units
	return _withdraw_tool_units_uncapped(building, resource_name, quantity_requested, fullest_first)


static func _withdraw_tool_units_uncapped(building: Building, resource_name: String, quantity_requested: int, fullest_first: bool) -> Array:
	var units: Array = []
	var max_uses: int = ToolInstance.get_max_uses(resource_name)
	if fullest_first:
		for i in range(ProductionService.withdraw_output(building, resource_name, quantity_requested)):
			units.append(ToolInstance.create(max_uses))
		units.append_array(_take_stored_tool_units(building, resource_name, quantity_requested - units.size(), true))
		if not units.is_empty():
			ProductionService.flush_output_to_storage(building)
		return units
	units = _take_stored_tool_units(building, resource_name, quantity_requested)
	var from_output: int = ProductionService.withdraw_output(building, resource_name, quantity_requested - units.size())
	for i in range(from_output):
		units.append(ToolInstance.create(max_uses))
	if not units.is_empty():
		ProductionService.flush_output_to_storage(building)
	return units


# Unico punto che (ri)scrive una voce di stored_resources con quantità e decay: quantità 0 = voce
# rimossa; "used_instances" scritta solo se non vuota, così una voce senza istanze resta nel formato di sempre.
# `auto_slots` (2026-11-08, essiccazione per slot): gli slot in avanzamento automatico (ProductionService.AUTO_SLOTS_KEY),
# scritti solo se non vuoti; vuoto = chiave assente, il formato di sempre.
# `lots` (2026-11-28, StoredLotService): i lotti della voce; se non vuoti decay_fraction diventa quello del più vecchio.
static func _write_entry(building: Building, resource_name: String, quantity: int, decay_fraction: float, used_instances: Array, auto_slots: Array = [], lots: Array = []) -> void:
	if quantity <= 0:
		building.stored_resources.erase(resource_name)
		return
	var entry: Dictionary = {"quantity": quantity, "decay_fraction": decay_fraction}
	ToolInstance.set_used_instances(entry, used_instances)
	if not auto_slots.is_empty():
		entry[ProductionService.AUTO_SLOTS_KEY] = auto_slots
	if not lots.is_empty():
		entry[StoredLotService.LOTS_KEY] = lots
		entry["decay_fraction"] = StoredLotService.oldest_decay(lots)
	building.stored_resources[resource_name] = entry


# Trasformazione di un avanzamento automatico concluso (2026-10-03, essiccazione passo 2 — ProductionService.
# advance_auto_progress): la voce `input_name` scende a `input_left` unità, con gli slot rimasti `input_slots`, e
# `product_quantity` unità di `product_name` entrano nello STESSO storage, a deperimento 0, unite all'eventuale voce
# già presente con la media pesata di store(). Scrittura diretta, senza can_accept: il prodotto non è accettato
# dall'esterno (storage riservato agli ingredienti), ma nasce qui. Controlla solo gli slot: false (nulla cambia) se
# dopo la trasformazione le risorse occuperebbero più di storage_slot_count slot.
static func transform_entry(building: Building, input_name: String, input_left: int, input_slots: Array, product_name: String, product_quantity: int) -> bool:
	if building == null or building.rules == null or product_quantity <= 0:
		return false
	var input_rules := CaloricCalculator.get_caloric_source_rules(input_name)
	var product_rules := CaloricCalculator.get_caloric_source_rules(product_name)
	if input_rules == null or product_rules == null:
		return false
	var input_entry: Dictionary = building.stored_resources.get(input_name, {})
	var product_entry: Dictionary = building.stored_resources.get(product_name, {})
	var input_units_per_slot := _units_per_slot(building, input_rules.space_per_unit)
	var product_units_per_slot := _units_per_slot(building, product_rules.space_per_unit)
	var product_current: int = int(product_entry.get("quantity", 0))
	var slots_by_others: int = get_slots_used(building) \
		- _slots_for_quantity(int(input_entry.get("quantity", 0)), input_units_per_slot) \
		- _slots_for_quantity(product_current, product_units_per_slot)
	var slots_after: int = slots_by_others + _slots_for_quantity(maxi(input_left, 0), input_units_per_slot) \
		+ _slots_for_quantity(product_current + product_quantity, product_units_per_slot)
	if slots_after > get_slot_count(building):
		return false
	var input_lots: Array = []
	if StoredLotService.uses_lots(input_name):
		input_lots = StoredLotService.get_lots(input_entry)
		StoredLotService.take_oldest(input_lots, StoredLotService.total(input_lots) - maxi(input_left, 0))
	_write_entry(building, input_name, maxi(input_left, 0), float(input_entry.get("decay_fraction", 0.0)), [], input_slots, input_lots)
	var product_total: int = product_current + product_quantity
	var product_decay: float = float(product_current) * float(product_entry.get("decay_fraction", 0.0)) / float(product_total)
	# Il prodotto appena nato è un lotto fresco suo (2026-11-28, StoredLotService).
	var product_lots: Array = []
	if StoredLotService.uses_lots(product_name):
		product_lots = StoredLotService.get_lots(product_entry)
		StoredLotService.add(product_lots, product_quantity, 0.0)
	_write_entry(building, product_name, product_total, product_decay, ToolInstance.get_used_instances(product_entry), [], product_lots)
	return true


# Un pezzo di un attrezzo tolto dal solo magazzino (il più usato per primo), come istanza; {} se non ce n'è. Usata per
# spostarlo nell'Attrezzeria dell'edificio (2026-10-04, BuildingToolkitService).
static func take_stored_tool_unit(building: Building, resource_name: String) -> Dictionary:
	if building == null or not ToolInstance.uses_instances(resource_name):
		return {}
	var units := _take_stored_tool_units(building, resource_name, 1)
	return units[0] if not units.is_empty() else {}


# Prelievo di un attrezzo dal SOLO stored_resources (ToolInstance.take_units_from_entry: prima le istanze
# più consumate, poi i pezzi nuovi). Ritorna le unità prelevate come istanze (i nuovi a usi pieni).
# decay_fraction della voce invariata, stesso principio "lotto unico" di withdraw_stored.
static func _take_stored_tool_units(building: Building, resource_name: String, quantity_requested: int, fullest_first: bool = false) -> Array:
	if not building.stored_resources.has(resource_name) or quantity_requested <= 0:
		return []
	var entry: Dictionary = (building.stored_resources[resource_name] as Dictionary).duplicate(true)
	var units: Array = ToolInstance.take_units_from_entry(entry, quantity_requested, ToolInstance.get_max_uses(resource_name), fullest_first)
	if int(entry.get("quantity", 0)) <= 0:
		building.stored_resources.erase(resource_name)
	else:
		building.stored_resources[resource_name] = entry
	return units


# Quante unità di resource_name entrerebbero ANCORA in questo edificio ORA (2026-09-09, richiesta
# utente — estratto dalla prima metà della formula di store() sopra, per riuso da
# WarehouseSelectionService.find_best e da UnloadAction.activate, che devono chiedere "ci sta?"
# SENZA scrivere nulla — store() sotto ora chiama semplicemente questa funzione invece di duplicare
# la formula). Pura lettura: non modifica building.stored_resources. can_accept NON è ripetuto qui
# dentro, ma dal 2026-10-02 la STESSA regola di accettazione lo è (_production_quota/_free_storage_allows): una
# risorsa che can_accept rifiuta qui vale 0, così il rifornimento non parte mai per un deposito che verrebbe rifiutato.
static func get_max_depositable(building: Building, resource_name: String) -> int:
	if building == null or building.rules == null:
		return 0
	# Guard is_demolished (2026-09-12, richiesta utente — bugfix "deposito nel vuoto") — SEMPRE
	# valutato per primo, indipendentemente da is_complete sotto: STESSO motivo/STESSA posizione di
	# can_accept sopra (chiamata anche DIRETTAMENTE da WarehouseSelectionService.find_best/
	# UnloadAction.activate, vedi lì) — un edificio demolito deve risultare "senza posto" da
	# QUALUNQUE punto lo interroghi. Anche un edificio "da demolire" (2026-09-27): fuori da find_best e
	# dalle ricerche di postazioni di lavoro, che leggono questo valore.
	if building.is_demolished or building.is_out_of_service():
		return 0
	var resource_rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	if resource_rules == null:
		return 0

	var existing_entry: Dictionary = building.stored_resources.get(resource_name, {})
	var current_quantity: int = int(existing_entry.get("quantity", 0))

	# Ramo CANTIERE (2026-09-13, richiesta utente — fix corretto per il vincolo di spazio durante
	# la costruzione, Parte B: DERIVATO dal fabbisogno reale, nessun campo statico per-edificio da
	# configurare) — SOSTITUISCE l'approccio precedente (spazio fisico calcolato via storage_slot_
	# count/storage_space_per_slot, poi combinato con min() al tetto di required_materials): quei
	# due campi restano il vero magazzino, valido SOLO a edificio completo (vedi sotto), MAI
	# consultati qui. A DUE FASI (2026-09-14, richiesta utente — "step 2 della build", BuildAction ora
	# legge davvero required_materials): durante site_setup_complete==false il vincolo è
	# setup_site_material_per_cell × required_space per setup_site_material_name (BuildingRules.gd);
	# una volta concluso il setup (site_setup_complete==true, ancora non is_complete) il vincolo
	# diventa rules.required_materials[resource_name] — il fabbisogno della costruzione vera e
	# propria, ora un vero consumatore (prima solo dato inerte). Qualunque altro resource_name → 0 in
	# entrambe le fasi: un cantiere non deve mai accettare altro che il materiale della fase in corso.
	if not building.is_complete:
		# RAMO SETUP SITE (site_setup_complete==false) — STESSO ramo/STESSA formula di can_accept sopra.
		if not building.site_setup_complete:
			if resource_name != building.rules.setup_site_material_name:
				return 0
			var required_quantity: int = building.rules.setup_site_material_per_cell * building.rules.required_space
			return max(required_quantity - current_quantity, 0)
		# RAMO BUILD (2026-09-14, richiesta utente — "step 2 della build") — STESSO ramo/STESSA
		# formula di can_accept sopra: rules.required_materials, non più setup_site_material_*.
		# Materiali con opzioni (2026-11-15): un sostituto entra fino a riempire il posto del materiale chiesto, contato
		# nelle sue unità (MaterialOptionsService).
		var build_slot := MaterialOptionsService.slot_for(building.rules.required_materials, resource_name)
		if build_slot == "":
			return 0
		var required_build_quantity: int = int(building.rules.required_materials[build_slot])
		var slot_missing := MaterialOptionsService.missing(building.stored_resources, build_slot, required_build_quantity)
		return MaterialOptionsService.units_needed(build_slot, resource_name, float(slot_missing))

	# Ramo PRODUZIONE (2026-09-23, richiesta utente) — STESSA condizione di can_accept sopra: un input
	# della ricetta in corso entra solo fino alla quantità esatta mancante, senza consultare gli slot.
	# Storage riservato alla produzione (2026-09-27, vedi can_accept): niente ramo "quantità esatta", solo
	# ingredienti e combustibile delle sue ricette, poi il normale calcolo a slot sotto.
	# Fabbisogno dell'ordine (2026-10-02, stessa regola di can_accept): sempre accettato, senza filtri di categoria né
	# slot; oltre, lo stoccaggio libero con i filtri (_free_storage_allows) e gli slot sotto. Un input della ricetta in
	# corso in una workstation senza storage riservato entra SOLO fino al fabbisogno (nessuna scorta, come prima).
	var production_quota := _production_quota(building, resource_name)
	# Postazione-magazzino (2026-12-09, BuildingRules.storage_is_warehouse): un ingrediente chiesto entra anche oltre
	# l'ordine, come scorta negli slot.
	if not building.rules.storage_accepts_recipe_materials_only and not building.rules.storage_is_warehouse \
			and ProductionService.is_production_demand(building, resource_name):
		return production_quota
	if not _free_storage_allows(building, resource_name, resource_rules):
		return production_quota
	# Contenitori dell'Attrezzeria (2026-11-13, vasi da semi): il posto nei contenitori montati, niente slot.
	if StorageContainerService.uses_container(building, resource_rules):
		var container_room := StorageContainerService.room(building, resource_name)
		# Capanno del campo (2026-11-15, passo 3a): solo fino al livello dei semi.
		if FieldSeedStoreService.is_seed_store(building):
			container_room = mini(container_room, FieldSeedStoreService.room(building, resource_name))
		# Scorta di ingredienti (2026-12-11, IngredientStockService): fino al livello dell'ingrediente.
		if IngredientStockService.has_stock(building):
			container_room = mini(container_room, IngredientStockService.room(building, resource_name))
		return maxi(container_room, production_quota)

	# Ramo edificio COMPLETO — comportamento ESATTAMENTE INVARIATO rispetto a sempre: storage_slot_
	# count/storage_space_per_slot come UNICO vincolo (mai required_materials qui, un edificio finito
	# può stoccare qualunque categoria accettata, non solo i propri ex-materiali da costruzione).
	var units_per_slot := _units_per_slot(building, resource_rules.space_per_unit)
	if units_per_slot <= 0:
		return production_quota
	var slots_used_by_this_resource: int = _slots_for_quantity(current_quantity, units_per_slot)
	var slots_used_by_others: int = get_slots_used(building) - slots_used_by_this_resource
	var max_slots_for_this_resource: int = max(get_slot_count(building) - slots_used_by_others, 0)
	# Posti del pagliaio (2026-12-09, HaystackSlotService): non oltre i posti della risorsa e quelli liberi.
	if HaystackSlotService.applies(building):
		max_slots_for_this_resource = mini(max_slots_for_this_resource,
			HaystackSlotService.allowed_slots(GameSettings.active_game_data, building, resource_name))
	var max_units_reachable: int = max_slots_for_this_resource * units_per_slot
	return maxi(max(max_units_reachable - current_quantity, 0), production_quota)


# Quanto di `resource_name` manca ancora agli ordini in produzione dell'edificio (ingrediente o combustibile di una
# ricetta in corso, ProductionService.get_production_demand); 0 se non è un fabbisogno. Accettato sempre, senza filtri
# di categoria (2026-10-02) — regola unica per can_accept e get_max_depositable.
static func _production_quota(building: Building, resource_name: String) -> int:
	# Carne pronta per un banchetto in preparazione (2026-10-17): accettata fino a quella che manca, anche se non è un
	# ingrediente del focolare.
	var rite_quota := SocialRiteService.get_material_quota(GameSettings.active_game_data, building.id, resource_name)
	# Deposito riservato agli eventi (2026-10-17, BuildingRules.storage_event_only): solo la quota del rito, e solo nelle
	# categorie accettate dal tipo (vuoto = tutte) — lo spiazzo: cibo e materiali grezzi (il combustibile); un futuro
	# altare: le sue offerte.
	if is_event_only(building):
		return rite_quota if _type_accepts_category(building, resource_name) else 0
	if not ProductionService.is_production_demand(building, resource_name):
		return rite_quota
	return maxi(ProductionService.get_production_demand(building, resource_name), 0) + rite_quota


# Stoccaggio libero (oltre il fabbisogno degli ordini) di un edificio completo — regola unica per can_accept e
# get_max_depositable (2026-10-02):
#   - storage riservato alla produzione (campfire): solo ingredienti e combustibile delle sue ricette;
#   - workstation senza storage riservato: un input di una ricetta in corso non si accumula oltre il fabbisogno;
#   - poi i filtri di categoria: il TIPO (BuildingRules.accepted_categories, vuoto = tutte) e l'ISTANZA
#     (Building.enabled_categories con restricts_categories, salvo categories_locked).
static func _free_storage_allows(building: Building, resource_name: String, resource_rules: SecondaryResourceRules) -> bool:
	# Deposito riservato agli eventi (2026-10-17): niente stoccaggio libero, entra solo la quota del rito.
	if building.rules.storage_event_only:
		return false
	# Casa di nucleo (2026-10-22, HouseWardrobeService): solo combustibile e vestiario.
	if HouseWardrobeService.is_wardrobe_house(building) and not HouseWardrobeService.accepts(resource_name):
		return false
	# Capanno del campo (2026-11-15, passo 3a, FieldSeedStoreService): solo il seme domestico della specie del campo.
	if FieldSeedStoreService.is_seed_store(building) and not FieldSeedStoreService.accepts(building, resource_name):
		return false
	# Rifiuti (2026-10-18, detriti): nessun magazzino li accetta, vanno solo alla Fossa (WasteDisposalService).
	if resource_rules != null and resource_rules.waste_only:
		return false
	# Solo in certi edifici (2026-11-15, SecondaryResourceRules.storage_building_types — la paglia nel pagliaio).
	if resource_rules != null and not resource_rules.storage_building_types.is_empty() \
			and not resource_rules.storage_building_types.has(building.building_type_name):
		return false
	# Risorse ammesse per nome (2026-10-16, BuildingRules.storage_accepted_resources — legnaia).
	if not building.rules.storage_accepted_resources.is_empty() and not building.rules.storage_accepted_resources.has(resource_name):
		return false
	# Gruppi ammessi (2026-12-09, BuildingRules.storage_accepted_panel_groups — Casa delle granaglie: solo le domestiche).
	if not building.rules.storage_accepted_panel_groups.is_empty() \
			and (resource_rules == null or not building.rules.storage_accepted_panel_groups.has(resource_rules.panel_group)):
		return false
	# Posti del pagliaio (2026-12-09, HaystackSlotService): nessun posto per questa risorsa, né suo né libero.
	if HaystackSlotService.applies(building) \
			and HaystackSlotService.allowed_slots(GameSettings.active_game_data, building, resource_name) <= 0:
		return false
	if building.rules.storage_accepts_recipe_materials_only:
		# Anche gli ingredienti delle ricette ad avanzamento automatico (2026-10-03, essiccazione passo 2): escluse da
		# is_recipe_material (che segue le ricette ordinabili con la Produce), valgono qui per lo storage riservato.
		if not ProductionService.is_recipe_material(building, resource_name) \
				and not ProductionService.is_auto_progress_input(building, resource_name):
			return false
	elif ProductionService.is_production_demand(building, resource_name) and not building.rules.storage_is_warehouse:
		return false
	if not building.rules.accepted_categories.is_empty() and not building.rules.accepted_categories.has(resource_rules.category):
		return false
	# Categorie bloccate (2026-09-27, BuildingRules.categories_locked): il filtro per-istanza non si applica.
	# Filtro per-istanza attivo (Building.restricts_categories, 2026-09-28): enabled_categories è l'elenco esatto, anche
	# vuoto (nessuna categoria accettata).
	if not building.rules.categories_locked and building.restricts_categories and not building.enabled_categories.has(resource_rules.category):
		return false
	return true


# Preleva fino a `quantity_requested` unità di resource_name da questo edificio (2026-09-12,
# richiesta utente — RetrieveAction, operazione simmetrica di store() sopra ma in prelievo invece
# che in deposito). NESSUNA interazione con is_complete/is_demolished — a differenza di can_accept/
# get_max_depositable/store (che restano gate SOLO per il deposito), il prelievo funziona su
# QUALUNQUE building con stored_resources, completo o in costruzione: il caso "recupero materiale
# da un cantiere abortito" richiede esplicitamente che funzioni anche con is_complete == false.
# (Nessun guard esplicito is_demolished nemmeno qui: un edificio demolito ha già stored_resources
# svuotato da GameScene._demolish_building — punto 3 — quindi current_quantity sotto risulta
# comunque 0 per costruzione, stesso risultato di un guard esplicito senza doverne scrivere uno.)
#
# Preleva quel che c'è anche se MENO di quanto richiesto (mai un fallimento, nessuna quantità
# minima) — il chiamante (RetrieveAction) decide cosa fare della differenza, stesso principio
# "quanto è stato EFFETTIVAMENTE fatto" già seguito da store() sopra. Ritorna la quantità
# EFFETTIVAMENTE prelevata.
#
# decay_fraction della quantità RIMASTA lasciata INVARIATA (stesso principio "lotto unico" di
# store(): è una media pesata sull'INTERO stock, non cambia prelevandone una PARTE — chi preleva
# porta con sé la stessa identica media, che il chiamante legge a parte PRIMA di questa chiamata,
# mai calcolata qui dentro, vedi RetrieveAction.on_complete). Entry rimossa dal Dictionary quando la
# quantità residua arriva a 0 — stesso trattamento già riservato altrove a stored_resources quando
# una risorsa si esaurisce (es. ResourceDecayService.advance_building_decay a decadimento completo).
#
# BUFFER DI USCITA (2026-09-23, richiesta utente): dopo stored_resources preleva anche da
# Building.production_output (ProductionService.withdraw_output), così il prodotto di una
# workstation è una normale sorgente per Retrieve/Transport. Poi, con lo spazio appena liberato, prova
# il travaso del buffer nello storage (ProductionService.flush_output_to_storage).
static func withdraw(building: Building, resource_name: String, quantity_requested: int) -> int:
	# Edificio "da demolire" (2026-09-27): niente prelievi, il contenuto cade a terra alla demolizione.
	# Deposito riservato agli eventi (2026-10-17): niente prelievi, lo consuma solo il rito (withdraw_stored).
	if building == null or quantity_requested <= 0 or building.is_out_of_service() or is_event_only(building):
		return 0
	var withdrawn := withdraw_stored(building, resource_name, quantity_requested)
	withdrawn += ProductionService.withdraw_output(building, resource_name, quantity_requested - withdrawn)
	if withdrawn > 0:
		ProductionService.flush_output_to_storage(building)
	return withdrawn


# Rimette nel magazzino merce che era già dell'edificio (2026-12-13, casse di spedizione — ShippingCrateService): senza
# i controlli di accettazione e di spazio di store(), perché lo spazio lo occupava già. Stessa fusione di store()
# (deperimento medio, lotti, slot in essiccazione).
static func put_back(building: Building, resource_name: String, quantity: int, decay_fraction: float) -> void:
	if building == null or quantity <= 0:
		return
	var existing_entry: Dictionary = building.stored_resources.get(resource_name, {})
	var lots: Array = []
	if StoredLotService.uses_lots(resource_name):
		lots = StoredLotService.get_lots(existing_entry)
		StoredLotService.add(lots, quantity, decay_fraction)
	var auto_slots: Array = []
	if ProductionService.is_auto_progress_input(building, resource_name):
		auto_slots = get_auto_slots(building, resource_name)
		_add_auto_units(auto_slots, quantity, _units_per_slot_of(building, resource_name), 0.0)
	_write_entry(building, resource_name, int(existing_entry.get("quantity", 0)) + quantity,
		ToolInstance.merged_lot_decay(existing_entry, quantity, decay_fraction), ToolInstance.get_used_instances(existing_entry),
		auto_slots, lots)


# Come put_back, per un pezzo di attrezzo col suo stato: pieno = pezzo nuovo, altrimenti istanza usata.
static func put_back_tool_instance(building: Building, resource_name: String, instance: Dictionary) -> void:
	if building == null:
		return
	if ToolInstance.is_full(instance, ToolInstance.get_max_uses(resource_name)):
		put_back(building, resource_name, 1, ToolInstance.get_decay_fraction(instance))
		return
	var entry: Dictionary = (building.stored_resources.get(resource_name, {}) as Dictionary).duplicate(true)
	if not entry.has("decay_fraction"):
		entry["decay_fraction"] = 0.0
	ToolInstance.add_instance_to_entry(entry, instance)
	building.stored_resources[resource_name] = entry


# Quantità prelevabile di resource_name da `building`: stored_resources più il buffer di uscita della
# produzione (2026-09-23) — stessa somma che withdraw() sopra può davvero prelevare. 0 per un edificio
# "da demolire" (2026-09-27): niente prelievi, quindi nemmeno sorgente di ricerche e comandi di prelievo.
static func get_available_quantity(building: Building, resource_name: String) -> int:
	# Deposito riservato agli eventi (2026-10-17): mai una sorgente di prelievo (pasti, rifornimenti, trasporti, a mano).
	if building == null or building.is_out_of_service() or is_event_only(building):
		return 0
	var stored_entry: Dictionary = building.stored_resources.get(resource_name, {})
	return int(stored_entry.get("quantity", 0)) + int(building.production_output.get(resource_name, 0))


# --- PRELIEVI AUTOMATICI (2026-10-08, richiesta utente — regola unica degli edifici di produzione) ---
# Il magazzino di una workstation contiene solo ingredienti e combustibile delle sue ricette e lo usano in automatico solo
# quelle ricette (ProductionService._consume_input); i Prodotti finiti (production_output) li può prelevare chiunque.
# Quindi un prelievo AUTOMATICO (rifornimento di cantieri e produzioni, "Porta al deposito") da una workstation tocca solo
# i Prodotti finiti, qualunque sia la risorsa (anche un ingrediente di una sua ricetta). Da un edificio che non è una
# workstation: tutto, come withdraw/get_available_quantity. A mano (pannello) si usano sempre withdraw e
# get_available_quantity: si preleva tutto, come prima.
#
# Workstation SENZA Prodotti finiti (2026-10-08, bugfix — 0 posti in uscita, ProductionService.get_output_capacity; oggi
# il graticcio, dove il prodotto prende il posto dell'ingrediente nello stesso slot del magazzino): il magazzino resta
# sorgente automatica, ma solo per le risorse che NON sono ingredienti né combustibile delle sue ricette
# (ProductionService.is_workstation_ingredient, il criterio per nome di prima, usato solo qui). Decide il numero di posti
# in uscita, mai il tipo di edificio.

# true se il deposito di `building` è riservato agli eventi dell'edificio (BuildingRules.storage_event_only).
static func is_event_only(building: Building) -> bool:
	return building != null and building.rules != null and building.rules.storage_event_only


static func _type_accepts_category(building: Building, resource_name: String) -> bool:
	var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	if rules == null:
		return false
	return building.rules.accepted_categories.is_empty() or building.rules.accepted_categories.has(rules.category)


# true se `building` è una workstation: i suoi prelievi automatici seguono le regole sopra.
static func is_workstation_source(building: Building) -> bool:
	return building != null and building.rules != null and building.rules.is_workstation


# true se da `building` i prelievi automatici prendono solo dai Prodotti finiti (workstation con posti in uscita).
static func is_output_only_source(building: Building) -> bool:
	return is_workstation_source(building) and not is_warehouse_workstation(building) \
		and ProductionService.get_output_capacity(building) > 0


# true se `building` è una postazione che fa anche da magazzino (BuildingRules.storage_is_warehouse, 2026-12-09 — Casa delle
# granaglie): in automatico si preleva tutto, tranne gli ingredienti impegnati dagli ordini in corso.
static func is_warehouse_workstation(building: Building) -> bool:
	return is_workstation_source(building) and building.rules.storage_is_warehouse


# Quanto di `resource_name` è scorta libera in una postazione-magazzino: magazzino più prodotti finiti, e per un suo
# ingrediente solo la parte non impegnata dagli ordini (ProductionService.get_free_input). Usata anche da VillageStockService.
static func get_warehouse_workstation_free(building: Building, resource_name: String) -> int:
	var available := get_available_quantity(building, resource_name)
	if ProductionService.is_workstation_ingredient(building, resource_name):
		available = mini(available, ProductionService.get_free_input(building, resource_name))
	return available


# true se `resource_name` NON si può prelevare in automatico da una workstation senza Prodotti finiti (è un suo
# ingrediente o combustibile).
static func _is_reserved_in_storage_only_workstation(building: Building, resource_name: String) -> bool:
	return ProductionService.is_workstation_ingredient(building, resource_name)


# Quantità prelevabile in automatico (vedi sopra).
static func get_auto_available_quantity(building: Building, resource_name: String) -> int:
	if not is_workstation_source(building):
		return get_available_quantity(building, resource_name)
	if building.is_out_of_service():
		return 0
	if is_warehouse_workstation(building):
		return get_warehouse_workstation_free(building, resource_name)
	if is_output_only_source(building):
		return int(building.production_output.get(resource_name, 0))
	if _is_reserved_in_storage_only_workstation(building, resource_name):
		return 0
	return get_available_quantity(building, resource_name)


# Prelievo automatico per nome (vedi sopra). Ritorna quanto è stato prelevato.
static func withdraw_auto(building: Building, resource_name: String, quantity_requested: int) -> int:
	if not is_workstation_source(building):
		return withdraw(building, resource_name, quantity_requested)
	if quantity_requested <= 0 or building.is_out_of_service():
		return 0
	if is_warehouse_workstation(building):
		return withdraw(building, resource_name, mini(quantity_requested, get_warehouse_workstation_free(building, resource_name)))
	if not is_output_only_source(building):
		if _is_reserved_in_storage_only_workstation(building, resource_name):
			return 0
		return withdraw(building, resource_name, quantity_requested)
	var withdrawn :=ProductionService.withdraw_output(building, resource_name, quantity_requested)
	if withdrawn > 0:
		ProductionService.flush_output_to_storage(building)
	return withdrawn


# Prelievo automatico di attrezzi come istanze (vedi sopra): dai Prodotti finiti escono sempre pezzi nuovi.
static func withdraw_tool_units_auto(building: Building, resource_name: String, quantity_requested: int) -> Array:
	if not is_workstation_source(building):
		return withdraw_tool_units(building, resource_name, quantity_requested)
	if not is_output_only_source(building):
		if _is_reserved_in_storage_only_workstation(building, resource_name):
			return []
		return withdraw_tool_units(building, resource_name, quantity_requested)
	var units: Array = []
	if quantity_requested <= 0 or not ToolInstance.uses_instances(resource_name) or building.is_out_of_service():
		return units
	var from_output := ProductionService.withdraw_output(building, resource_name, quantity_requested)
	var max_uses: int = ToolInstance.get_max_uses(resource_name)
	for i in range(from_output):
		units.append(ToolInstance.create(max_uses))
	if not units.is_empty():
		ProductionService.flush_output_to_storage(building)
	return units


# Prelievo dal SOLO stored_resources — il corpo originale di withdraw() (vedi il commento sopra
# withdraw per il contratto), estratto il 2026-09-23 per ProductionService.complete_production, che
# consuma gli input senza mai toccare il buffer di uscita né innescarne il travaso.
#
# Attrezzi (2026-09-26 — attrezzi come istanze): stesso ordine di withdraw_tool_units (prima le istanze
# più consumate, poi i nuovi), ma ritorna solo il conteggio — lo stato delle unità prelevate va perso,
# come oggi: zaino e cintura non tracciano ancora gli usi (step successivi).
static func withdraw_stored(building: Building, resource_name: String, quantity_requested: int) -> int:
	if building == null or quantity_requested <= 0:
		return 0
	if ToolInstance.uses_instances(resource_name):
		return _take_stored_tool_units(building, resource_name, quantity_requested).size()
	var existing_entry: Dictionary = building.stored_resources.get(resource_name, {})
	var current_quantity: int = int(existing_entry.get("quantity", 0))
	if current_quantity <= 0:
		return 0

	var withdrawn: int = min(quantity_requested, current_quantity)
	# In essiccazione (2026-11-08): si toglie dagli slot meno avanzati, gli altri restano com'erano.
	var auto_slots: Array = []
	if ProductionService.is_auto_progress_input(building, resource_name):
		auto_slots = get_auto_slots(building, resource_name)
		_remove_auto_units(auto_slots, withdrawn)
	# Lotti (2026-11-28): si preleva prima dal più vecchio.
	var lots: Array = []
	if StoredLotService.uses_lots(resource_name):
		lots = StoredLotService.get_lots(existing_entry)
		StoredLotService.take_oldest(lots, withdrawn)
	_write_entry(building, resource_name, current_quantity - withdrawn, float(existing_entry.get("decay_fraction", 0.0)), [], auto_slots, lots)
	# Usura dei contenitori (2026-11-13, vasi da semi): un uso per misura uscita.
	StorageContainerService.wear(building, resource_name, withdrawn)
	return withdrawn
