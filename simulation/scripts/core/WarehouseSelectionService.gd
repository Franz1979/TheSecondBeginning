class_name WarehouseSelectionService
extends RefCounted

# true se almeno un edificio accetterebbe un'unità di `resource_name` da find_best (2026-10-28, scatti dei mucchi: ~4,5 ms
# a domanda). Le quattro categorie di find_best insieme coprono ogni edificio con capienza, quindi la risposta è la stessa
# di find_best(...) != null senza esclusioni né raggiungibilità, ma con un solo giro che si ferma al primo.
# Memoria per edificio (2026-10-28, mucchi: con un deposito qualunque si rifacevano tutti i ~100 controlli): con
# `signatures` (id edificio -> firma, building_signature) e `answers` (tenuto dal chiamante: id -> {"signature", "msec",
# "answers": risorsa -> bool}) la risposta di un edificio si riusa finché la sua firma non cambia, al più ANSWER_MSEC
# (rete di sicurezza per ciò che la firma non vede: quote dei riti, domanda di produzione, case di nucleo).
# Scadenza diversa per edificio (2026-10-28): ANSWER_MSEC ± ANSWER_SPREAD_MSEC secondo l'id, così le ~100 risposte non
# scadono tutte nello stesso giro (~13 ms ogni 10 s).
const ANSWER_MSEC := 10000
const ANSWER_SPREAD_MSEC := 2000


static func any_accepts(world: World, resource_name: String, signatures: Dictionary = {}, answers: Variant = null) -> bool:
	if world == null:
		return false
	# Misura (2026-10-28, ~10 ms a giro dei mucchi): una voce per risorsa, con quanti edifici arrivano ai controlli di
	# deposito (can_accept / get_max_depositable) e quanti risposte dalla memoria.
	var timing := JobBoardTimingService.is_enabled()
	var started := JobBoardTimingService.now() if timing else 0
	var checked := 0
	var remembered := 0
	var accepted := false
	var now_msec := Time.get_ticks_msec()
	for building in world.buildings:
		# Postazione-magazzino (2026-12-09, BuildingRules.storage_is_warehouse): conta come un magazzino.
		if building.rules == null or not building.is_complete or building.is_out_of_service() \
				or (building.rules.is_workstation and not building.rules.storage_is_warehouse) \
				or HouseWardrobeService.is_wardrobe_house(building):
			continue
		var entry: Variant = null
		if answers is Dictionary and signatures.has(building.id):
			entry = (answers as Dictionary).get(building.id)
			var expiry_msec: int = ANSWER_MSEC - ANSWER_SPREAD_MSEC + absi(hash(building.id)) % (2 * ANSWER_SPREAD_MSEC + 1)
			if entry == null or int(entry["signature"]) != int(signatures[building.id]) or now_msec - int(entry["msec"]) >= expiry_msec:
				entry = {"signature": signatures[building.id], "msec": now_msec, "answers": {}}
				(answers as Dictionary)[building.id] = entry
			if (entry["answers"] as Dictionary).has(resource_name):
				remembered += 1
				if bool(entry["answers"][resource_name]):
					accepted = true
					break
				continue
		checked += 1
		var building_accepts := BuildingStorageService.can_accept(building, resource_name) \
				and BuildingStorageService.get_max_depositable(building, resource_name) >= 1
		if entry != null:
			entry["answers"][resource_name] = building_accepts
		if building_accepts:
			accepted = true
			break
	if timing:
		JobBoardTimingService.add("magazzino %s: %s, %d edifici controllati, %d dalla memoria, su %d" % [
			resource_name, "sì" if accepted else "no", checked, remembered, world.buildings.size()], started)
	return accepted


# Firma di ciò che decide se un edificio accetta una risorsa (vedi ANSWER_MSEC): cambia a ogni suo deposito o prelievo,
# completamento, messa fuori servizio, categorie o capienza cambiate.
static func building_signature(building: Building) -> int:
	return [
		building.is_complete, building.is_out_of_service(), building.restricts_categories, building.enabled_categories.hash(),
		BuildingStorageService.get_slot_count(building), building.stored_resources.hash(),
		# Posti del pagliaio (2026-12-09): anche quelli della regola generale.
		_haystack_slots_hash(building),
	].hash()


static func _haystack_slots_hash(building: Building) -> int:
	if not HaystackSlotService.applies(building):
		return 0
	var choices: Array[String] = []
	for i in range(HaystackSlotService.SLOT_COUNT):
		choices.append(HaystackSlotService.effective(GameSettings.active_game_data, building, i))
	return choices.hash()


# Sceglie il magazzino più vicino con posto per quantity_needed unità di resource_name (2026-09-09,
# richiesta utente — re-routing UnloadAction quando il magazzino bersaglio risulta pieno). Stateless,
# stesso pattern "fabbrica statica"/service già in uso da TerrainScatteredResourceService/
# BuildingStorageService: nessuna istanza, opera sempre sugli argomenti passati.
#
# DEVIAZIONE dalla firma letterale richiesta (segnalata, come da istruzioni): la richiesta originale
# era find_best(world, origin_position, resource_name, quantity_needed, excluded_building_ids). Un
# semplice Vector2 origin_position però è ambiguo per il confronto di distanza con edifici che
# possono trovarsi in una macrocella DIVERSA da quella dell'individuo — la stessa conversione
# cross-macrocella già in uso ovunque nel progetto (GameScene._try_assign_unload_command_on_right_
# click/_debug_test_daydream_task) richiede di sapere a quale macrocella origin_position è
# relativa. Aggiunto quindi un parametro origin_macro_coords: Vector2i (tipicamente
# individual.home_macro_coords, la stessa granularità già usata da quei due call site) — senza
# questo, un edificio nella macrocella dell'individuo e uno in una macrocella adiacente con la
# STESSA posizione micro apparirebbero alla stessa distanza, sbagliato.
#
# Filtro capacità: get_max_depositable(...) >= quantity_needed, NON solo "> 0" — coerenza con
# UnloadAction.activate() (vedi lì), che dichiara "pieno" un magazzino che non può accettare
# l'INTERA quantità trasportata, non uno che ne accetterebbe solo una parte. can_accept() non è
# richiamato separatamente: get_max_depositable ritorna comunque un valore >= 0 coerente anche per
# una categoria non accettata (vedi commento lì), quindi il confronto >= quantity_needed (con
# quantity_needed sempre > 0, controllato sotto) lo esclude già implicitamente in ogni caso pratico
# — un edificio con categoria non accettata non ha comunque slot dedicati a quella risorsa.
#
# building.is_complete — RIAPERTO E RICHIUSO (2026-09-11 poi 2026-09-14, richiesta utente): la
# versione 2026-09-11 di questo commento dava per assodato che get_max_depositable rifiutasse
# QUALUNQUE building con is_complete=false, escludendo quindi i cantieri "gratis" — FALSO, e
# CONFERMATO BUG REALE con l'utente: da quando esiste un fabbisogno materiale di SetupSite
# (BuildingRules.setup_site_material_name/setup_site_material_per_cell), get_max_depositable per un
# edificio incompleto ritorna quanto materiale di CANTIERE gli manca ancora — un numero che può
# benissimo essere >= quantity_needed, facendo apparire un hut/stick_tent ancora in costruzione come
# se avesse "posto libero" da magazzino, quando in realtà sta solo segnalando il proprio fabbisogno
# di allestimento. Guard ESPLICITO ora in `has_capacity` sotto (`building.is_complete and ...`): un
# candidato di find_best deve essere DAVVERO finito, mai un cantiere — la consegna DELIBERATA di
# materiale a un cantiere resta possibile SOLO tramite un target scelto a mano dal player (comando
# Transport/Unload manuale in GameScene), mai tramite questa ricerca automatica.
#
# REFACTOR (2026-09-10, richiesta utente — generalizzazione a SpatialSelectionService): questa
# funzione non contiene più l'algoritmo "candidato più vicino ammissibile" — estratto in
# SpatialSelectionService.find_nearest (generico, non conosce Building) perché lo stesso identico
# algoritmo serve anche per futuri candidati non-Building (es. aree di lavoro). Questo service resta
# come thin wrapper: costruisce il/i predicate di dominio e delega la ricerca a SpatialSelectionService,
# che NON acquisisce mai un concetto di priorità/tier (resta generico, riusato as-is anche da
# ThoughtTargetSelectionService, che non ha bisogno di alcuna priorità) — vedi PRIORITÀ PER CATEGORIA
# sotto per dove vive quella logica.
#
# PRIORITÀ PER CATEGORIA (2026-09-10, richiesta utente — "se ho una capanna più vicina di un deposito
# e c'è spazio in entrambi, oggi scarica in capanna perché più vicina": comportamento indesiderato
# quando esiste un edificio DEDICATO allo storage): find_best ora prova fino a TRE ricerche in
# sequenza, stesso `excluded_building_ids` per tutte e tre (un edificio escluso — es. re-routing su
# magazzino pieno — resta escluso ad ogni tier, mai riselezionato), ciascuna una chiamata separata a
# SpatialSelectionService.find_nearest (nessuna modifica lì, resta a singolo predicate/singolo tier):
#   Tier 1 — BuildingTypes.Category.STORAGE (es. deposit_site): il più vicino CON capacità residua
#            sufficiente. Se lo trova, è la risposta — anche se un edificio di un'altra categoria più
#            vicino avrebbe avuto posto.
#   Tier 2 — BuildingTypes.Category.RESIDENTIAL (es. hut): SOLO se il tier 1 non ha trovato nulla
#            (nessuno storage con posto). Stessa logica, categoria diversa.
#   Tier 3 — qualunque ALTRA categoria (oggi solo POLITICAL, es. pebble_circle — che però non ha
#            storage_slot_count valorizzato, quindi in pratica non risulterà mai idoneo finché resta
#            così): SOLO se anche il tier 2 fallisce. STORAGE è esplicitamente escluso da questo
#            tier — se siamo arrivati qui, nessun edificio STORAGE aveva posto (già verificato al
#            tier 1 con lo stesso `excluded_building_ids`), quindi ripeterne la verifica sarebbe
#            ridondante, mai un edificio perso per questo. RESIDENTIAL non è escluso esplicitamente
#            (stesso motivo: già verificato al tier 2, non può più corrispondere qui) — la
#            combinazione dei tre tier copre quindi ESATTAMENTE lo stesso insieme di candidati di
#            un'unica ricerca senza filtro categoria, solo in un ordine di priorità diverso.
#
# Costo: fino a 3 passate O(N) su world.buildings invece di 1 — accettabile finché il numero di
# edifici resta piccolo (stesso principio già assunto altrove nel progetto, es.
# TaskPersistenceService._find_building_by_id). Un singolo passaggio O(N) con più "migliori correnti"
# tracciati in parallelo sarebbe più efficiente ma richiederebbe o inlineare l'algoritmo qui (perdendo
# la delega a SpatialSelectionService) o insegnare un concetto di priorità/tier al service generico
# (accoppiandolo a una logica di dominio che ThoughtTargetSelectionService non deve mai vedere) —
# scartato per lo stesso motivo per cui la priorità vive qui e non lì.
#
# Firma di find_best INVARIATA — nessun call site (HumanIndividualActionService.
# _handle_pending_warehouse_search) tocca.
# `reachable` (2026-09-27, pathfinding step 2b — vale anche per find_nearest_recipe_workstation e
# find_source_for_retrieval): Callable(edificio) -> bool opzionale, passato da chi cerca per un pipottino
# (PathfindingService.reachability_for); esclude gli edifici che il pipottino non può raggiungere. Vedi
# SpatialSelectionService.find_nearest.
# Candidato idoneo (2026-09-28, richiesta utente — bugfix "va nel magazzino che non accetta il cibo"): edificio completo,
# non da demolire, non postazione di lavoro, che ACCETTA la risorsa (BuildingStorageService.can_accept: categorie del
# tipo e quelle impostate dal giocatore sull'edificio) e ha posto per ALMENO UN'UNITÀ (prima: per tutta
# quantity_needed). Il residuo che non entra lo ricolloca UnloadAction.on_complete con il re-routing già esistente, che
# esclude via via i magazzini già tentati (context "warehouse_search_excluded_building_ids"). quantity_needed resta
# nella firma (una richiesta <= 0 non cerca nulla).
static func find_best(
	world: World,
	origin_position: Vector2,
	origin_macro_coords: Vector2i,
	resource_name: String,
	quantity_needed: int,
	excluded_building_ids: Array[int] = [],
	reachable: Callable = Callable()
) -> Building:
	if world == null or quantity_needed <= 0:
		return null

	# is_complete (2026-09-14, richiesta utente — bugfix "il re-routing finisce in un cantiere
	# incompleto che non è affatto un magazzino"): get_max_depositable, per un edificio NON completo,
	# ritorna quanto materiale di SETUP SITE gli manca ancora (vedi BuildingStorageService.gd) — un
	# numero che per COSTRUZIONE può risultare >= quantity_needed anche se quell'edificio non è mai
	# stato un vero magazzino, semplicemente perché il proprio fabbisogno di cantiere combacia per
	# caso con la quantità da ricollocare. find_best cerca SEMPRE una vera destinazione di deposito
	# generica (mai il fabbisogno specifico di un cantiere, che ha il proprio percorso dedicato via
	# consegna MANUALE — vedi GameScene, mai tramite questa ricerca automatica), quindi un candidato
	# deve essere COMPLETO prima ancora di guardare la capacità: uno storage/residenziale vero
	# accetta merce solo da completo (vedi BuildingStorageService.get_max_depositable, ramo
	# "edificio COMPLETO"), mai mentre è ancora un cantiere.
	# Postazioni di lavoro escluse (2026-09-27, richiesta utente): il loro storage è per la produzione, non un
	# magazzino di ripiego; restano raggiungibili solo come destinazione esplicita (comando Transport, consegna
	# degli ingredienti, preferenza di scarico della macellazione — find_nearest_recipe_workstation sotto).
	# Edificio "da demolire" escluso (2026-09-27, Building.is_marked_for_demolition): non funziona più.
	var has_capacity := func(building: Building) -> bool:
		# Case di nucleo (2026-10-22, HouseWardrobeService): non fanno più da magazzino di ripiego.
		# Postazione-magazzino (2026-12-09, BuildingRules.storage_is_warehouse — Casa delle granaglie): ammessa.
		return building.is_complete and not building.is_out_of_service() and building.rules != null \
			and (not building.rules.is_workstation or building.rules.storage_is_warehouse) \
			and not HouseWardrobeService.is_wardrobe_house(building) \
			and BuildingStorageService.can_accept(building, resource_name) \
			and BuildingStorageService.get_max_depositable(building, resource_name) >= 1

	# Deposito dedicato (2026-10-23, l'appoggio per travois): un edificio che accetta la risorsa per nome
	# (BuildingRules.storage_accepted_resources) viene prima di ogni magazzino.
	# Capanno del campo (2026-11-15, passo 3a — FieldSeedStoreService): il suo seme va prima lì, fino al livello; il resto
	# al granaio.
	# Postazione-magazzino (2026-12-09, scelta A dell'utente — Casa delle granaglie): anche lei qui, prima dei magazzini, per
	# ciò che accetta (le granaglie domestiche e lavorate); per tutto il resto can_accept la scarta.
	var dedicated_predicate := func(building: Building) -> bool:
		return building.rules != null and (building.rules.storage_accepted_resources.has(resource_name)
			or building.rules.storage_is_warehouse
			or (FieldSeedStoreService.is_seed_store(building) and FieldSeedStoreService.accepts(building, resource_name))) \
			and has_capacity.call(building)
	var candidate: Variant = SpatialSelectionService.find_nearest(
		world.buildings, origin_position, origin_macro_coords, dedicated_predicate, excluded_building_ids, reachable
	)
	if candidate != null:
		return candidate as Building

	var storage_predicate := func(building: Building) -> bool:
		return building.rules != null and building.rules.category == BuildingTypes.Category.STORAGE and has_capacity.call(building)
	candidate = SpatialSelectionService.find_nearest(
		world.buildings, origin_position, origin_macro_coords, storage_predicate, excluded_building_ids, reachable
	)
	if candidate != null:
		return candidate as Building

	var residential_predicate := func(building: Building) -> bool:
		return building.rules != null and building.rules.category == BuildingTypes.Category.RESIDENTIAL and has_capacity.call(building)
	candidate = SpatialSelectionService.find_nearest(
		world.buildings, origin_position, origin_macro_coords, residential_predicate, excluded_building_ids, reachable
	)
	if candidate != null:
		return candidate as Building

	var other_predicate := func(building: Building) -> bool:
		return building.rules != null and building.rules.category != BuildingTypes.Category.STORAGE and has_capacity.call(building)
	return SpatialSelectionService.find_nearest(
		world.buildings, origin_position, origin_macro_coords, other_predicate, excluded_building_ids, reachable
	) as Building


# Sceglie il magazzino più vicino che ha ALMENO UNA unità di resource_name da CEDERE (2026-09-13,
# richiesta utente — Build Task collegata a un vero fabbisogno di materiale: un cantiere a corto di
# materiale deve trovare una SORGENTE da cui prelevare, operazione OPPOSTA a find_best sopra, che
# invece cerca una DESTINAZIONE con capacità residua per un deposito). Nessuna priorità per
# categoria (a differenza di find_best — STORAGE/RESIDENTIAL/altro): la richiesta non la prevede
# ("un magazzino sorgente con stick disponibili", nessuna gerarchia), quindi un'unica ricerca
# tramite SpatialSelectionService.find_nearest, stesso principio "thin wrapper" già seguito da
# find_best per il proprio algoritmo.
#
# Soglia ">0" (non ">= quantity_needed" come has_capacity sopra in find_best): RetrieveAction
# preleva già "quanto riesce" (min tra richiesta/capacità individuo/disponibilità, vedi
# RetrieveAction.activate) — un magazzino con SOLO 1 unità disponibile resta comunque un candidato
# valido (porterà solo 1 unità questo viaggio, il chiamante dovrà eventualmente generare un
# secondo viaggio per il resto, stesso principio "porta quello che riesci" già confermato per
# haul_resource/transport). [Nota storica: la versione originale non filtrava su is_complete/
# is_demolished, coerente con RetrieveAction che preleva da QUALUNQUE building con stored_resources;
# con la generalizzazione sotto, i candidati devono invece essere completi e non demoliti.]
# GENERALIZZATA (2026-09-19, richiesta utente - assorbe la ricerca "magazzino con cibo", niente due
# ricerche quasi identiche): il vecchio `resource_name: String` diventa `criterion`, che accetta:
#   - un NOME di risorsa (String, es. "stick") - comportamento originale, servira' al futuro Produce;
#   - null o "" - QUALUNQUE risorsa;
#   - una CATEGORIA (SecondaryResourceTypes.Category, es. FOOD) - qualunque risorsa di quella
#     categoria (SecondaryResourceRules.category, via CaloricCalculator.get_caloric_source_rules).
# `min_quantity` (default 1, cioe' quantity > 0 come prima): quantita' minima di UNA singola risorsa
# che soddisfa il criterio - non la somma tra risorse diverse. Un edificio e' candidato se ne ha
# almeno una.
#
# Filtri sull'edificio: COMPLETO e NON demolito (aggiunti insieme alla generalizzazione; la versione
# originale non li aveva). Ritorna l'edificio piu' vicino o null, via SpatialSelectionService.
# find_nearest.
#
# `requesting_individual_id` (opzionale, default -1): serve SOLO al log diagnostico
# (DebugLogging.SHOW_FOOD_SOURCE_LOGS, spento di default) per stampare l'esito per l'individuo con l'id
# configurato; non influisce sulla ricerca.
# Postazione di lavoro più vicina per cui `resource_name` è un INGREDIENTE di una ricetta (ProductionService.
# is_recipe_input_of — il solo combustibile non basta) e che ne accetta almeno `min_quantity` unità (can_accept e
# get_max_depositable). null se nessuna. 2026-09-27, richiesta utente: lo scarico dopo la macellazione porta la carne
# al focolare, dove verrà cotta, prima che al magazzino.
#
# Va chiamata solo per le risorse con prefers_recipe_workstation (vedi sotto): oggi la carne.
# `building_type` (2026-10-03, richiesta utente — la carne è ingrediente anche all'affumicatoio): se non vuoto, solo le
# postazioni di quel tipo (Building.building_type_name); "" = qualunque postazione, il comportamento di prima.
static func find_nearest_recipe_workstation(
	world: World, origin_position: Vector2, origin_macro_coords: Vector2i, resource_name: String, min_quantity: int = 1,
	excluded_building_ids: Array[int] = [], reachable: Callable = Callable(), building_type: String = ""
) -> Building:
	if world == null or min_quantity <= 0:
		return null
	var predicate := func(building: Building) -> bool:
		return (building_type == "" or building.building_type_name == building_type) \
			and building.is_complete and not building.is_out_of_service() and building.rules != null and building.rules.is_workstation \
			and ProductionService.is_recipe_input_of(building, resource_name) \
			and BuildingStorageService.can_accept(building, resource_name) \
			and BuildingStorageService.get_max_depositable(building, resource_name) >= min_quantity
	return SpatialSelectionService.find_nearest(
		world.buildings, origin_position, origin_macro_coords, predicate, excluded_building_ids, reachable
	) as Building


# true se `resource_name` va preferibilmente alla postazione di una sua ricetta quando la Task lo chiede
# (SecondaryResourceRules.prefers_recipe_workstation, 2026-10-02 — oggi solo la carne). false per nomi non risolvibili.
static func prefers_recipe_workstation(resource_name: String) -> bool:
	var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	return rules != null and rules.prefers_recipe_workstation


# true se almeno un edificio (esclusi `excluded_building_ids`) può dare `resource_name` a un rifornimento automatico (stessa
# regola di find_source_for_retrieval con workstation_products_only), senza guardare distanza né raggiungibilità.
# 2026-10-17: scelta della carne da portare al banchetto (SocialRiteService).
static func has_retrieval_source(world: World, resource_name: String, excluded_building_ids: Array[int] = []) -> bool:
	if world == null:
		return false
	for building in world.buildings:
		if excluded_building_ids.has(building.id) or not building.is_complete or building.is_demolished or building.is_out_of_service():
			continue
		if not _get_matching_stock(building, resource_name, 1, true).is_empty():
			return true
	return false


static func find_source_for_retrieval(
	world: World,
	origin_position: Vector2,
	origin_macro_coords: Vector2i,
	criterion: Variant = null,
	excluded_building_ids: Array[int] = [],
	min_quantity: int = 1,
	requesting_individual_id: int = -1,
	reachable: Callable = Callable(),
	workstation_products_only: bool = false
) -> Building:
	if world == null:
		return null

	# `workstation_products_only` (2026-10-03, essiccazione passo 3 — rifornimenti automatici, MaterialSupplyService):
	# da una workstation contano solo i suoi Prodotti finiti, mai il magazzino (2026-10-08, vedi _get_matching_stock).
	# false = comportamento di sempre (provviste, attrezzi).
	var has_stock := func(building: Building) -> bool:
		if not building.is_complete or building.is_demolished or building.is_out_of_service():
			return false
		# Macerie e Fosse in svuotamento (2026-10-18): i loro detriti si portano via solo con lo sgombero, mai come sorgente
		# automatica.
		if WasteDisposalService.is_debris_source(building):
			return false
		return not WarehouseSelectionService._get_matching_stock(building, criterion, min_quantity, workstation_products_only).is_empty()

	# Nome preciso (2026-12-05, richiesta utente — picchi dell'idoneità degli ordini: un attrezzo che non c'è da nessuna
	# parte faceva interrogare tutti i ~160 edifici, per ogni attrezzo e ogni ordine): prima un giro semplice tiene solo gli
	# edifici che hanno quel nome in magazzino o tra i prodotti finiti, lo stesso primo controllo di _get_matching_stock.
	var candidates: Array = world.buildings
	if (criterion is String or criterion is StringName) and String(criterion) != "" and String(criterion) != FUEL_CRITERION:
		var single_name := String(criterion)
		candidates = []
		for building in world.buildings:
			if building.stored_resources.has(single_name) or building.production_output.has(single_name):
				candidates.append(building)
	var source := SpatialSelectionService.find_nearest(
		candidates, origin_position, origin_macro_coords, has_stock, excluded_building_ids, reachable
	) as Building

	if DebugLogging.ENABLED and DebugLogging.SHOW_FOOD_SOURCE_LOGS \
			and requesting_individual_id == DebugLogging.FOOD_SOURCE_LOG_INDIVIDUAL_ID:
		if source == null:
			print("[FOOD SOURCE DEBUG] #%d origine=%s criterio=%s min=%d: nessun magazzino completo idoneo (esclusi=%s)." % [
				requesting_individual_id, str(origin_position), str(criterion), min_quantity, str(excluded_building_ids)
			])
		else:
			print("[FOOD SOURCE DEBUG] #%d origine=%s criterio=%s min=%d: trovato %s #%d in macro=(%d,%d) micro=(%d,%d), risorse=%s (esclusi=%s)." % [
				requesting_individual_id, str(origin_position), str(criterion), min_quantity, source.building_type_name,
				source.id, source.macro_x, source.macro_y, source.micro_x, source.micro_y,
				str(_get_matching_stock(source, criterion, min_quantity)), str(excluded_building_ids)
			])
	return source


# Criterio "combustibile" per find_source_for_retrieval (2026-09-29, rifornimento automatico della Produce): qualunque
# risorsa con fuel_value > 0 (ProductionService.get_fuel_value). Valore sentinella, mai un vero nome di risorsa.
const FUEL_CRITERION := "__fuel__"


# Accesso pubblico a _get_matching_stock (MaterialSupplyService: quale combustibile prendere dalla sorgente scelta).
static func get_matching_stock(building: Building, criterion: Variant, min_quantity: int = 1, workstation_products_only: bool = false) -> Dictionary:
	return _get_matching_stock(building, criterion, min_quantity, workstation_products_only)


# nome risorsa -> quantita' delle sole risorse di stored_resources di `building` che soddisfano
# `criterion` (vedi find_source_for_retrieval: nome, null/"" = qualunque, categoria, FUEL_CRITERION) con quantity >=
# min_quantity (e comunque > 0). Vuoto = nessuna. Era l'helper del cibo, ora
# generalizzato.
static func _get_matching_stock(building: Building, criterion: Variant, min_quantity: int, workstation_products_only: bool = false) -> Dictionary:
	var matching_stock: Dictionary = {}
	var minimum: int = maxi(min_quantity, 1)
	# stored_resources più il buffer di uscita della produzione (2026-09-23): stessa quantità che
	# BuildingStorageService.withdraw può prelevare.
	# Rifornimenti automatici (workstation_products_only, 2026-10-08 — criterio per CONTENITORE, non più per nome): da una
	# workstation contano solo i Prodotti finiti, tutti (anche un ingrediente di una sua ricetta, es. la corda del
	# focolare); il suo magazzino mai. Workstation senza Prodotti finiti (0 posti, es. il graticcio): il magazzino, ma solo
	# per ciò che non è ingrediente né combustibile delle sue ricette. Stessa quantità che
	# BuildingStorageService.withdraw_auto può davvero prelevare (get_auto_available_quantity decide i due casi).
	# Una risorsa precisa (2026-11-14, scattini — trappole cercate 12 volte al secondo su tutti gli edifici): si guarda solo
	# lei, stesso risultato senza calcolare la scorta di tutto il resto dell'edificio.
	var single_name := ""
	if (criterion is String or criterion is StringName) and String(criterion) != "" and String(criterion) != FUEL_CRITERION:
		single_name = String(criterion)
		if not building.stored_resources.has(single_name) and not building.production_output.has(single_name):
			return matching_stock
	var auto_rules := workstation_products_only and BuildingStorageService.is_workstation_source(building)
	var candidate_names: Array = [single_name] if single_name != "" else building.stored_resources.keys()
	# Elenco di nomi (2026-11-15, materiali con opzioni — MaterialOptionsService): solo quelli, come per il nome singolo.
	if criterion is Array:
		candidate_names = []
		for option_name in criterion:
			if building.stored_resources.has(String(option_name)) or building.production_output.has(String(option_name)):
				candidate_names.append(String(option_name))
		if candidate_names.is_empty():
			return matching_stock
	elif single_name == "":
		for output_name in building.production_output.keys():
			if not candidate_names.has(output_name):
				candidate_names.append(output_name)
	for resource_name in candidate_names:
		var quantity: int = BuildingStorageService.get_auto_available_quantity(building, String(resource_name)) if auto_rules \
			else BuildingStorageService.get_available_quantity(building, String(resource_name))
		# Combustibile di una casa riscaldabile (2026-10-22): riservato alla casa, mai una sorgente automatica. Vestiario di una
		# casa di nucleo abitata: riservato ai suoi abitanti, che lo prendono direttamente da casa (HouseWardrobeService).
		if HouseHeatingService.is_fuel_reserved(building, String(resource_name)) \
				or HouseWardrobeService.is_apparel_reserved(building, String(resource_name)) \
				or HouseWardrobeService.is_bowl_reserved(building, String(resource_name)) \
				or FieldSeedStoreService.is_seed_reserved(building, String(resource_name)):
			continue
		if quantity < minimum:
			continue
		if criterion == null or (criterion is String and criterion == ""):
			matching_stock[resource_name] = quantity
		elif (criterion is String or criterion is StringName) and String(criterion) == FUEL_CRITERION:
			if ProductionService.get_fuel_value(String(resource_name)) > 0.0:
				matching_stock[resource_name] = quantity
		elif criterion is String or criterion is StringName:
			if resource_name == String(criterion):
				matching_stock[resource_name] = quantity
		elif criterion is Array:
			matching_stock[resource_name] = quantity
		else:
			var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
			if rules != null and rules.category == int(criterion):
				matching_stock[resource_name] = quantity
	return matching_stock
