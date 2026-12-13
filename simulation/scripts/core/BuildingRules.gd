class_name BuildingRules
extends Resource

# Dati statici per un TIPO di edificio (una .tres per tipo, es. "hut.tres", "granary.tres") —
# stesso schema di AnimalRules per le specie animali: qui vive solo la DEFINIZIONE, mai lo stato
# di una singola istanza piazzata sulla mappa (quello è Building.gd). Caricata per convenzione da
# BuildingCalculator, stesso principio di AnimalCalculator/ResourceCalculator.

@export var building_name: String = "" # chiave tr(), es. "building_hut" — mai una stringa già tradotta qui

# Categoria del tipo (2026-09-07, richiesta utente) — vedi BuildingTypes.gd (stesso principio
# ExpiredObjectTypes/NotificationTypes: enum tenuto fuori da questa classe Resource). Nessun default
# esplicito: il primo valore dell'enum (RESIDENTIAL) è già un default ragionevole per un tipo non
# ancora classificato, stesso comportamento implicito di GDScript per qualunque campo enum-typed
# senza assegnazione — non serve un valore sentinella "non impostato" con solo due categorie
# esistenti, entrambe già valorizzate esplicitamente nei .tres. Solo il dato in questo passo: non
# ancora consultato da BuildBar/altra UI (nessun sottomenu per categoria ancora costruito).
@export var category: BuildingTypes.Category

# RINOMINATO da tech_level_required: int (2026-09-07, richiesta utente — modello dati albero
# tecnologie, vedi Idea.gd): "" = sempre costruibile (sostituisce il vecchio significato "0"),
# altrimenti Idea.id dell'idea che deve risultare in Folk.completed_ideas prima che questo edificio
# sia costruibile. Nessun riferimento orfano al vecchio nome/significato — tech_level_required non
# era consultato da nessuna logica (verificato in ricognizione, 2026-09-07), quindi il rename è
# sicuro: nessun confronto numerico da riscrivere altrove. Il confronto vero (Folk.completed_ideas.
# has(required_idea_id)) vive altrove, quando esisterà un vero consumatore: qui è solo il dato, non
# ancora consultato da nessuna logica.
@export var required_idea_id: String = ""
# Seconda idea richiesta (2026-12-02, Prato da foraggio: Agricoltura + Allevamento, che sblocca fieno e pagliaio). "" =
# nessuna. Stesso controllo e stesso avviso di required_idea_id (GameScene._building_type_availability).
@export var also_required_idea_id: String = ""
# Specie domestica che deve essere addomesticata (GameData.domesticated_species) perché l'edificio si possa costruire
# (2026-11-13, idea Allevamento: conigliera col coniglio domestico, pollaio con la gallina). "" = nessun vincolo. Con
# l'idea completa ma la specie non ancora addomesticata lo slot si vede spento, col motivo nel tooltip.
@export var required_domesticated_species: String = ""

# Tempo minimo di processo, indipendente dalla forza lavoro sotto — anche con manodopera
# sufficiente a completare il lavoro in un solo giorno, la costruzione non può comunque finire
# prima di questi giorni (fasi che non si parallelizzano: es. una parete deve asciugare). Non
# ancora consultato da nessuna logica (vedi required_labor sotto per lo stesso discorso) — in
# futuro il completamento richiederà ENTRAMBE le soglie soddisfatte, non solo questa.
@export var min_construction_days: int = 5

# Quantità totale di lavoro necessaria per completare la costruzione, nella stessa unità del
# "daily" che verrà aggiunto alla futura classe Uomo (es. capanna=500, un uomo con daily=50 ci
# mette 10 giorni da solo, dieci uomini un giorno solo — ma vedi min_construction_days sopra per
# il floor che comunque si applica). Presuppone una popolazione di lavoratori assegnabile che oggi
# non esiste ancora (solo l'HumanIndividual del player, nessuna popolazione NPC umana) — per ora è solo
# il dato, non consultato da nessuna logica, stesso principio degli altri campi "futuri" qui sotto.
# Macerie (rubble.tres, 2026-10-10): non si costruiscono mai, ma hanno required_labor = 600 apposta — lo sgombero è una
# Demolish, che costa sempre metà del lavoro di costruzione (DemolishAction.get_required_labor), quindi 300.
@export var required_labor: int = 0

# Fasi visibili del cantiere (2026-11-19, richiesta utente — regola generale per la vista 3D): frazione di required_labor
# da cui parte ogni fase dopo l'allestimento, in ordine crescente (es. tenda di rami [0.0, 0.4] = struttura da 0%,
# copertura dal 40%). Vuoto = nessuna fase propria (cantiere generico). Letto da BuildingConstructionStage; se mancano i
# disegni della fase, chi disegna non la applica.
@export var construction_stage_thresholds: Array[float] = []

# -1 = non degrada mai (nessuna scadenza per età) — mai 0, che si leggerebbe come "degrada subito".
@export var lifespan_years: int = -1

# Storage a SLOT (2026-09-07, richiesta utente — sostituisce concettualmente il vecchio
# storage_capacity: int, un singolo numero assoluto, rimosso) — capacità = storage_slot_count ×
# storage_space_per_slot, ma nessuna delle due metà è ancora consultata da alcuna logica: solo il
# dato, in attesa di un futuro sistema di storage a slot (non ancora costruito). Default 0/0 =
# nessuno storage, comportamento "innocuo" per un tipo che non lo valorizza esplicitamente.
@export var storage_slot_count: int = 0
@export var storage_space_per_slot: int = 0
# Categorie tenute SFUSE negli slot (2026-11-15, Casa delle granaglie, richiesta utente): una risorsa di queste categorie
# che altrove va nei contenitori dell'Attrezzeria (SecondaryResourceRules.stored_in_container, es. le Granaglie nei vasi da
# semi) qui sta negli slot come ogni altra risorsa, senza vasi e senza usurarli. Vuoto = sempre nei contenitori.
# Letto solo da StorageContainerService.is_loose_in.
@export var loose_categories: Array[int] = []

# Categorie stoccabili in questo edificio (2026-09-09, richiesta utente, BuildingStorageService
# Step 1) — vuoto = accetta qualunque categoria (SecondaryResourceTypes.Category), stesso
# principio "array vuoto = nessuna restrizione" già seguito da AnimalRules.suitable_biomes/
# SubtypeRules.suitable_biomes. deposit_site/hut valorizzati entrambi vuoti per ora (nessun
# edificio specializzato ancora) — un futuro edificio specializzato (es. un granaio solo FOOD)
# lo restringerà esplicitamente nel proprio .tres.
@export var accepted_categories: Array[SecondaryResourceTypes.Category] = []
# Spunte di categoria bloccate (2026-09-27, richiesta utente — campfire): il pannello le mostra ma non si possono
# togliere, e Building.enabled_categories viene ignorato (vale solo accepted_categories del tipo).
@export var categories_locked: bool = false

# Moltiplicatore di durabilità PER CATEGORIA DI RISORSA (2026-09-09, richiesta utente) — indice =
# SecondaryResourceTypes.Category (0=FOOD, 1=RAW_MATERIAL, 2=MEDICINAL, 3=SEMI_FINISHED, 4=TOOL, 5=APPAREL, 6=GRAIN — un
# elemento per valore dell'enum, da allungare quando se ne aggiunge uno in fondo), stesso principio "array indicizzato per
# enum" già in uso per HumanRules/AnimalRules (es. caloric_multiplier_by_age). Consultato da
# ResourceDecayService.advance_building_decay: l'incremento giornaliero di decay_fraction diventa
# 1/(day_durability × moltiplicatore) invece di 1/day_durability puro — >1.0 rallenta il
# decadimento (l'edificio "conserva meglio" quella categoria), <1.0 lo accelera, 1.0 = invariato.
# Default [1.0, 1.0, 1.0, 1.0, 1.0] per OGNI tipo che non lo sovrascrive (deposit_site/hut lo sovrascrivono) —
# comportamento identico a prima dell'introduzione di questo campo finché non lo si valorizza
# esplicitamente in un .tres. Indicizzazione diretta (mai .get(), un Array non un Dictionary): un
# accesso fuori range (una futura categoria aggiunta senza aggiornare questo array) va trattato dal
# chiamante come "nessun moltiplicatore" (1.0), non un crash — vedi ResourceDecayService per la
# guardia.
@export var durability_multiplier_by_category: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]

# Nome risorsa (stringa libera per ora, es. "wood"/"stick"/"stone"/"iron" — nessun enum dedicato
# finché non esiste un vero inventario/economia) -> quantità richiesta per completare la
# costruzione VERA E PROPRIA (BuildAction, non ancora scritta — vedi setup_site_material_name/
# setup_site_material_per_cell sotto per il fabbisogno materiale della fase PRECEDENTE, SetupSite).
@export var required_materials: Dictionary = {}

# Fabbisogno materiale della fase SetupSite (2026-09-14, richiesta utente — bugfix/chiarimento:
# SetupSiteAction leggeva required_materials["stick"] sopra, confondendo il fabbisogno del CANTIERE
# ("allestire il cantiere consuma legnetti") con quello della COSTRUZIONE vera e propria (il
# campo sopra, riservato a BuildAction) — DUE fasi/DUE fabbisogni distinti, mai lo stesso numero
# per costruzione: un futuro edificio potrà richiedere 4 stick per allestire il cantiere E un
# secondo materiale diverso (via required_materials) per costruirlo davvero.
#
# Regola (2026-09-14, richiesta utente): SEMPRE 4 stick per MICROCELLA occupata dall'edificio in
# fase di setup — quantità totale = setup_site_material_per_cell × required_space sotto (oggi
# required_space=1 per ogni tipo esistente, quindi sempre 4 totali). Default 4/"stick" su QUESTA
# classe (non sui singoli .tres) apposta: vale per OGNI tipo esistente/futuro senza dover editare
# ciascun .tres uno per uno — un futuro tipo che vorrà un materiale/quantità diversi lo
# sovrascriverà esplicitamente nel proprio .tres, esattamente come rest_multiplier/durability_
# multiplier_by_category sopra.
#
# UNICA FONTE DI VERITÀ per QUESTO fabbisogno, letta sia da SetupSiteAction.get_missing_material_
# quantity (gameplay/) sia da BuildingStorageService.can_accept/get_max_depositable (simulation/,
# ramo edificio incompleto) — deliberatamente su BuildingRules (simulation/) e non su una costante
# di SetupSiteAction (gameplay/): questo progetto non fa mai riferimenti simulation/ -> gameplay/
# (verificato in ricognizione, 2026-09-14), quindi il dato condiviso da servizi di ENTRAMBI i
# livelli deve vivere qui, mai su una classe Action.
@export var setup_site_material_name: String = "stick"
@export var setup_site_material_per_cell: int = 4

@export var max_durability: int = 50

# Crollo (2026-10-10, richiesta utente): a Integrità zero l'edificio crolla; true = al suo posto restano le macerie
# (edificio "rubble", da sgomberare), false = sparisce e la cella torna libera.
@export var leaves_rubble: bool = true

# Difesa (2026-10-04, richiesta utente — "Difesa"/"Defense" a schermo, blocco Info dell'edificio). NESSUNA logica la
# usa ancora: servirà a ridurre i danni degli attacchi agli edifici, insieme alla forza di chi attacca, quando gli
# attacchi esisteranno (oggi niente danneggia un edificio). 10 di base; il vallo difensivo (earthwork) 100.
@export var defense: int = 10

# Edificio LINEARE (2026-10-04, richiesta utente — dal vallo difensivo, per futuri mura/strade): pezzi da una microcella
# che si collegano a vista ai pezzi vicini sui quattro lati (mai in diagonale), finiti o cantieri, anche oltre il bordo di
# macrocella. I vicini li calcola GameScene (_linear_shape_at, una funzione per qualunque edificio lineare), il disegno è
# LinearShape con lo stile del tipo. `linear_link_group`: i pezzi si collegano solo a quelli dello stesso gruppo; ""
# = il nome del tipo (building_type_name), cioè si collegano solo tra loro.
@export var is_linear: bool = false
@export var linear_link_group: String = ""
# Edificio non lineare a cui i pezzi di un gruppo lineare si uniscono come a un loro pezzo (2026-11-10, richiesta utente:
# il guado di pietre continua il sentiero, "pebble_path"). Lui si disegna com'è; cambia solo la forma dei pezzi accanto.
@export var linear_joins_group: String = ""
# Cancello (2026-10-23, richiesta utente): attraversabile solo se l'istanza è aperta (Building.gate_open, Building.is_walkable).
@export var is_gate: bool = false
# Mura che si sfondano (2026-12-06, richiesta utente — palizzata, cancello, vallo): sotto la soglia "Danneggiato"
# (Building.DURABILITY_DAMAGED_RATIO) l'istanza non blocca più, si passa piano e con fatica (breccia, Building.is_rough_passage,
# MovementTerrainService.BREACH_*); riparata sopra la soglia torna a chiudere. Vale anche per l'usura.
@export var breachable: bool = false
# Strada sotto (2026-10-24, richiesta utente): un edificio calpestabile di suolo (walkable, es. sentiero, terra battuta) può
# stare sulla stessa microcella di questo, sotto di lui (oggi il solo cancello). Vedi MicrocellObstacles.ground_hosts.
@export var allows_ground_beneath: bool = false

# Sepolture (2026-10-04, richiesta utente — cumulo sepolcrale, passo 1): numero massimo di defunti che l'edificio può
# accogliere; 0 = non è un luogo di sepoltura. I sepolti stanno in Building.buried; il trasporto dei corpi e il funerale
# arriveranno nei passi successivi.
@export var max_buried: int = 0

# Animali tenuti (2026-11-12, richiesta utente — tettoia delle gabbie, addomesticazione per cattura viva): posti per animali
# vivi, una sola specie per edificio; 0 = l'edificio non tiene animali. Per ora solo il dato e la riga Info: gli animali
# arriveranno con la cattura viva.
@export var animal_capacity: int = 0
# Animali grossi (2026-11-18, recinto di addomesticazione): true = tiene le specie delle prede grosse (AnimalRules.max_hunters
# > 1: capra, pecora, maiale, bue, asino, cavallo), false = quelle piccole (max_hunters == 1, la tettoia delle gabbie).
# KeptAnimalService.selectable_species; ignorato con la specie fissa.
@export var keeps_big_animals: bool = false
# Allevamento con la specie a scelta (2026-11-19, stalla): edificio d'allevamento come conigliera e pollaio (solo domestici,
# arrivo dei trasferimenti) ma con la specie scelta nel pannello fra quelle già addomesticate (KeptAnimalService.is_breeding).
@export var breeding_with_choice: bool = false
# Posti per specie domestica (2026-11-19, stalla): specie -> posti. Vuoto = animal_capacity per tutte (KeptAnimalService.capacity).
@export var animal_capacity_by_species: Dictionary = {}
# Mangiatoia (2026-11-13, punto 4 — AnimalFeederService): spazio per il cibo, come la saccoccia delle persone (il cibo
# entrato diventa calorie); 0 = nessuna mangiatoia.
@export var feeder_space_capacity: int = 0
# Lettiera (2026-11-17, richiesta utente — BeddingService): unità di paglia che tiene; 0 = nessuna lettiera.
@export var bedding_capacity: int = 0
# Letame (2026-11-17, richiesta utente — ManureService): letame che l'edificio tiene prima della pulizia; 0 = nessuno.
@export var manure_capacity: int = 0
# Prodotti da vivi (2026-11-17, richiesta utente — LiveProductService): unità che tiene di ciascun prodotto degli animali
# (pollaio 40 uova); 0 = gli animali qui non producono.
@export var live_product_capacity: int = 0

# Rifiuti (2026-10-18, richiesta utente — Fossa dei rifiuti, passo 1): spazio totale per i rifiuti, come lo spazio di un
# magazzino ma senza slot e senza mai riprendere nulla; 0 = non è una fossa. Occupato e prenotato stanno in
# Building.waste_stored/waste_reserved; piena = non accetta più nulla, se ne costruisce un'altra. Chi ci butta dentro
# (ceppi, macerie, merce dai magazzini) arriverà nei passi successivi.
@export var waste_capacity: int = 0

# Miglioramento (2026-10-03, richiesta utente): nome del tipo di edificio (building_type_name, es. "hide_tent") in cui
# questo può trasformarsi; "" = nessun miglioramento. Una sola destinazione, con lo stesso required_space (un edificio
# più grande nasce solo da una costruzione: BuildingUpgradeService.warn_space_mismatches avvisa all'avvio). Costo e
# materiale recuperato: BuildingUpgradeService.get_upgrade_cost.
@export var upgrades_to: String = ""
# Miglioramento per aggiunta (2026-10-27, richiesta utente — Cerchio delle stelle -> Cerchio sacro), sul tipo di
# DESTINAZIONE: non vuoto = chi si migliora in questo tipo resta com'è e porta solo questi materiali (nome -> quantità),
# senza sconto né materiale recuperato a terra. upgrade_labor: lavoro di quel miglioramento (0 = required_labor).
# required_materials/required_labor restano il costo totale vero (informazioni, macerie).
@export var upgrade_materials: Dictionary = {}
@export var upgrade_labor: int = 0

# Spazio occupato in microcelle (stessa unità di MacroCellState.TOTAL_SPACE/dedicated_space per la
# vegetazione) — quanto della macrocella ospitante viene sottratto al budget condiviso quando
# l'edificio è completo. Non ancora sottratto da nessuna logica reale (nessuna integrazione con
# MacroCellState scritta qui): solo il dato, per ora.
@export var required_space: int = 0
# Ingombro (2026-10-17, docs/design/building_footprint.md): `required_space` vale sempre l'area di `footprint`, la
# impone BuildingCalculator al caricamento (avviso se il .tres dice altro).

# Ingombro in microcelle (2026-10-17, docs/design/building_footprint.md): larghezza (lungo il lato della porta) ×
# profondità, descritto con la porta verso sud; la rotazione lo gira tutto (BuildingFootprint). 1x1 = gli edifici di sempre.
@export var footprint: Vector2i = Vector2i(1, 1)
# Cella della porta sul lato della larghezza (porta a sud), contando da sinistra da 0; -1 = al centro (lato pari: la cella
# a sinistra del centro). Conta solo con has_door.
@export var door_offset: int = -1

# Flag per BuildingVerificationService (2026-08-30) — i criteri "questa cella è di un terreno
# proibito" NON sono universali come "non sconosciuta"/"non già occupata": variano da tipo a
# tipo (una capanna non può stare in acqua, un futuro molo sì; una futura cava sì sulla roccia).
# Default = comportamento restrittivo di oggi (solo terreno "normale"), così i tipi esistenti non
# cambiano finché non li si abilita esplicitamente.
@export var buildable_on_water: bool = false
@export var buildable_on_river: bool = false
@export var buildable_on_stone: bool = false
# Serve un ceppo d'albero sulla microcella (2026-10-16, richiesta utente — Ceppo dell'insegnamento): si costruisce solo dove
# è stato tagliato almeno un albero di recente (BuildingSiteClearingService.count_tree_stumps). Le piante vive bloccano
# come sempre; la pulizia del cantiere toglie i ceppi veri, il ceppo dell'edificio è solo disegno.
@export var requires_tree_stump: bool = false
# Solo sul ruscello (2026-10-31, richiesta utente — Guado di pietre, il primo edificio sull'acqua): la microcella dev'essere
# un tratto del ruscello largo 1 (StreamMicrocellService.is_narrow: niente insenature, pozze, fiume né terra). Il ruscello
# smette di essere un ostacolo al piazzamento solo per questi tipi (BuildingVerificationService, Criterio 13).
@export var requires_narrow_stream: bool = false
# Solo sul ruscello, qualunque larghezza (2026-12-13, richiesta utente — Sbarramento sul ruscello): la microcella dev'essere
# del ruscello (insenature comprese); per questi tipi il ruscello non è un ostacolo al piazzamento (BuildingVerificationService,
# Criterio 17). Sul guado di pietre no: è già un edificio.
@export var requires_stream: bool = false
# Affioramento di rocce (2026-12-13, richiesta utente — Roccia dipinta): > 0 = l'edificio È un gruppo di rocce intere
# attaccate (anche in diagonale), preso dalla roccia cliccata verso le più vicine (RockOutcropService.collect_group), con
# almeno questo numero di rocce; forma irregolare (Building.rock_cells). Le sue rocce non si estraggono più. 0 = edificio
# normale.
@export var rock_outcrop_min_rocks: int = 0
# Rocce prese al massimo (2026-12-13, richiesta utente: 12): oltre, solo le più vicine a quella cliccata.
@export var rock_outcrop_max_rocks: int = 12
# Mai demolibile (2026-12-13, richiesta utente — Roccia dipinta): finito, niente Demolisci (pannello, modalità di
# demolizione, BuildingLifecycleService.mark_for_demolition). Il cantiere si può ancora annullare.
@export var demolishable: bool = true
# Coesione a fine anno per ogni roccia dell'affioramento (2026-12-13, richiesta utente — Roccia dipinta): al villaggio
# dell'edificio, solo se finito e vivo (Integrità almeno rock_outcrop_alive_ratio). 0 = nessun effetto.
# Letto da VillageCohesionService.apply_annual_outcrop_gain.
@export var cohesion_per_rock_per_year: float = 0.0
@export var rock_outcrop_alive_ratio: float = 0.5
# Raggi che crescono con le rocce dell'affioramento (2026-12-13, Roccia dipinta): raggio base = cultural_radius /
# religious_radius + floor(rocce × questo valore) (InfluenceService.get_base_radius). 0 = raggio fisso come sempre.
@export var cultural_radius_per_rock: float = 0.0
@export var religious_radius_per_rock: float = 0.0
# Punti di influenza CULTURALE per ogni punto di lavoro di riparazione (2026-12-13, Roccia dipinta: ripassare le pitture,
# 1 punto ogni 20 di lavoro = 0.05). Letto da RepairAction. 0 = la riparazione non dà punti.
@export var repair_cultural_points_per_labor: float = 0.0

# Controlla SOLO il Criterio 7 di BuildingVerificationService (la porta non può affacciarsi su
# terreno ostacolato/ignoto) — un edificio senza porta (es. una futura fontana) semplicemente non
# ha quel vincolo. Il Criterio 8 (non bloccare la porta di un edificio ESISTENTE già piazzato)
# resta invece SEMPRE attivo indipendentemente da questo flag, anche costruendo un edificio senza
# porta propria: è un vincolo sull'edificio ESISTENTE vicino, non su quello che si sta piazzando.
@export var has_door: bool = true

# Raggio di visibilità in MICROCELLE, dentro la macrocella dell'edificio (2026-09-19, commento
# corretto: prima lo descriveva in macrocelle e "collegamento rimandato", ma il codice lo usa già
# così — vedi GameScene._building_visible_positions_for_cell, che alimenta
# FogOfWarRenderer.set_building_visible_positions). 0 = solo la microcella dell'edificio stessa (è
# comunque visibile e "vista" ad ogni ridisegno), 1 = anche le 8 microcelle intorno, 2 = un altro
# anello, ecc. — quadrato di lato 2r+1 (distanza di Chebyshev), ritagliato ai bordi della macrocella
# (nessuna rivelazione oltre il confine). Applicato SOLO agli edifici COMPLETI: un cantiere non
# completo rivela solo la propria microcella (raggio 0), così piazzare un cantiere senza finirlo non
# scopre territorio.
@export var visibility_radius: int = 0

# political_radius/cultural_radius/religious_radius: raggio in MICROCELLE (2026-10-02, chiarimento utente — prima
# il commento diceva macrocelle, ma nessun codice li leggeva ancora), stessa unità di visibility_radius sopra e del
# raggio della fog of war, misurato dal centro della microcella dell'edificio. 0 = nessuna influenza di quel tipo.
# Raggio BASE: il raggio effettivo (che in futuro potrà crescere) si legge SOLO da InfluenceService.
# get_effective_radius, mai direttamente da qui. Oggi lo usa solo l'impronta mostrata dal pannello edificio
# (bottone "Mostra influenza", InfluenceFootprintOverlay); nessun effetto di gioco ancora.
@export var political_radius: int = 0
@export var cultural_radius: int = 0
@export var religious_radius: int = 0
# Tetto del raggio di influenza effettivo (2026-10-02; dal 2026-10-03 con punti e soglie): il raggio cresce di +1 per
# soglia raggiunta fino a raggio base × questo moltiplicatore (InfluenceService). Vale per tutti e tre i tipi.
@export var influence_max_multiplier: float = 2.0
# Soglie di punti di influenza (2026-10-03, richiesta utente), in ordine crescente: ognuna raggiunta vale +1 al raggio
# base, sempre entro influence_max_multiplier; il 10% della soglia superiore della fascia è anche la perdita annua senza
# riti (InfluenceService). Vale per tutti e tre i tipi.
@export var influence_level_thresholds: Array[float] = [100.0, 300.0, 600.0, 1000.0, 2000.0]

# Territorio del villaggio (2026-12-12, richiesta utente — VillageTerritoryService): l'edificio conta nel territorio di
# quel tipo d'influenza. Di partenza tutti accesi; le eccezioni si spengono nel .tres (campi, prato, orto e vie di
# passaggio solo politici; macerie in nessuno). Le vie di passaggio (Category.MOVEMENT) fanno una striscia lungo il
# percorso invece di allargare il contorno.
@export var territory_political: bool = true
@export var territory_cultural: bool = true
@export var territory_religious: bool = true

# Unicità (2026-09-07, richiesta utente; dal 2026-10-26 per TIPO, prima "un qualunque centro villaggio") — al più UN
# edificio di questo tipo (cantiere compreso) in tutta la partita: cerchio di sassi, cerchio del consiglio. Controllato da
# GameScene._building_type_availability, che spegne lo slot in BuildBar — DELIBERATAMENTE non in
# BuildingVerificationService.is_position_buildable (quella resta legata a terreno/spazio/sovrapposizioni di UNA posizione).
@export var is_unique: bool = false

# Livello di centro del villaggio (2026-10-26, richiesta utente — cerchio del consiglio; sostituisce is_village_center):
# 0 = non può fare da centro; cerchio di sassi 1, cerchio del consiglio 2. Il centro vero è Village.center_building_id:
# un candidato completato lo diventa da solo solo se il villaggio non ha centro; altrimenti il giocatore ce lo sposta dal
# pannello, solo verso un livello superiore (niente ping pong) — VillageService.can_move_center.
@export var village_center_tier: int = 0
# Livello minimo del centro del villaggio per costruirlo (2026-12-08, richiesta utente — Capanna del capo villaggio, 2 =
# Cerchio sacro del consiglio): serve un villaggio il cui centro completo abbia village_center_tier almeno questo.
# Controllato con l'idea in GameScene._building_type_availability. 0 = nessun vincolo.
@export var required_village_center_tier: int = 0


func can_be_village_center() -> bool:
	return village_center_tier > 0

# Flag per un futuro service generico "trova l'edificio più vicino che accetta X" (2026-09-10,
# richiesta utente — SOLO il dato in questo passo, nessuna logica di ricerca qui né altrove:
# quel service arriverà in un giro successivo, oggi la ricerca magazzino resta quella specifica
# di WarehouseSelectionService, non ancora generalizzata). Vero per lo Pebble Circle (vedi
# pebble_circle.tres) — è già la destinazione del ramo "pensiero" di UnloadAction (Daydream, vedi
# unload_action.gd), questo campo si limita a rendere quel fatto un dato consultabile su
# BuildingRules invece che implicito nel codice. Stesso stile di is_village_center sopra (dato di
# TIPO, non di istanza — nessuna logica ancora lo legge). Default false — nessun tipo esistente
# (hut/deposit_site) è toccato.
@export var accepts_thoughts: bool = false

# Punto di assegnazione (2026-10-09, coordinatore passo 1): l'edificio dove gli individui liberi vanno a cercare lavoro
# (task "Cerca lavoro", seek_job.tres). Vale solo se l'edificio è completo e non da demolire
# (JobBoardService.find_assignment_point). Oggi il cerchio di sassi.
@export var is_assignment_point: bool = false

# Numero massimo di individui che possono lavorare CONTEMPORANEAMENTE alla costruzione di questo
# edificio (2026-09-10, richiesta utente — preparazione Build Task, Step 1: SOLO il dato, nessuna
# logica di condivisione lavoro/assegnazione multipla ancora — arriverà con un giro successivo).
# Stesso stile/stessa posizione di accepts_thoughts sopra (campo semplice di TIPO, non di istanza).
# Default 1 = comportamento invariato per OGNI tipo esistente (hut/deposit_site/pebble_circle):
# nessun .tres da aggiornare, dato che il default vale già per tutti finché non lo si valorizza
# esplicitamente per un tipo che dovrà davvero ammettere più lavoratori in parallelo.
@export var max_builders: int = 1
# Attrezzi obbligatori per costruire (2026-11-15, richiesta utente — dissodare l'orto delle prove col piccone):
# TaskTypes.ToolCategory (2 = scavo). Chi costruisce deve averne uno per ogni categoria (BuildAction, stesso controllo
# della produzione); ogni giorno di lavoro consuma un uso. Vuoto = nessun attrezzo, tutti gli edifici di prima.
@export var construction_tool_categories: Array[int] = []
# Terreno coltivato (2026-11-15, richiesta utente — Semina e Mietitura generiche per orto e campi, CultivationService):
# microcelle seminabili (0 = non si coltiva) e moltiplicatore del lavoro di semina e mietitura (orto 2,0: più lento, più
# fatica; campo 1,0).
@export var cultivation_lots: int = 0
@export var cultivation_labor_multiplier: float = 1.0
# Tetto della resa per pianta matura (2026-11-15, richiesta utente): l'orto rende al più 3 once per pianta anche a specie
# addomesticata (resa della specie oltre questo ignorata), prima e dopo l'addomesticazione; 0 = nessun tetto (il campo).
@export var cultivation_yield_cap: float = 0.0
# Once seminate per lotto (2026-11-15, richiesta utente — campi, passo 2): 0 = quelle della specie
# (DomesticPlantRules.sown_units_per_lot, l'orto); il campo 100.
@export var cultivation_units_per_lot: int = 0
# Solo semi domestici (2026-11-15, richiesta utente — il campo): si sceglie solo una specie già addomesticata con la sua
# risorsa domestica, si semina e si raccoglie quella, col nome domestico; nessun punto di addomesticazione (non servono
# più). false = l'orto (semi selvatici, punti).
@export var cultivation_domestic_only: bool = false
# Coltura fissa (2026-12-02, richiesta utente — Prato da foraggio): la sola specie del terreno, messa da sé e mai
# cambiabile (CultivationService.lots / selectable_species / can_change_species). "" = la sceglie il giocatore (orto, campo).
@export var cultivation_fixed_species: String = ""
# Appezzamenti (2026-11-15, richiesta utente — allargare il campo): lato massimo del quadrato, a partire dal capanno, dentro
# cui il campo cresce (il campo 5; 0 = non si allarga). Agricoltura avanzata potrà alzarlo (fattoria).
@export var field_max_side: int = 0
# Appezzamento di questo campo (2026-12-02, campo generico): il tipo d'edificio 1×1 che lo allarga ("field_plot" per il
# campo). Serve al recupero dei materiali dei salvataggi senza conto (BuildingLifecycleService.complete_demolition).
@export var field_plot_type: String = ""
# true = l'edificio è un appezzamento: si piazza solo accanto (un lato) a un campo finito, dentro il suo quadrato
# field_max_side (BuildingVerificationService.is_field_extension_spot, Criterio 15). Se ne tocca più di uno si sceglie a
# quale attaccarlo (2026-12-02, Building.plot_field_id).
@export var extends_field: bool = false

# Moltiplicatore del recupero stamina per giorno quando un RestAction avviene in questo edificio
# (2026-09-12, richiesta utente — campo base per la Rest Task esplicita: SOLO il dato in questo
# passo, nessuna logica ancora lo legge — RestAction accetta già un parametro rest_multiplier
# moltiplicabile, ma niente qui/altrove risolve ancora questo campo da una Building concreta).
# Default 1.0 = neutro/nessun effetto, comportamento invariato per ogni tipo esistente finché non
# valorizzato esplicitamente (vedi hut.tres, 1.4 — unico .tres toccato in questo passo).
@export var rest_multiplier: float = 1.0

# Capacità residenziale (2026-09-12, richiesta utente — nuovo edificio Stick Tent + AssignHouse
# Service): quanti HumanIndividual.house_id possono puntare a UN'istanza di questo tipo
# contemporaneamente. 0 = non residenziale (default), il comportamento invariato per ogni edificio
# che non lo valorizza esplicitamente (pebble_circle/deposit_site restano a 0 — mai edifici dove
# vivere). Valorizzato sulle case (stick_tent 4, hide_tent 5, hut 6) — vedi AssignHouseService.
# assign_pending_residents, l'unico consumatore oggi (conta gli occupanti scandendo human_
# individuals con house_id == building.id, confronta con questo tetto).
@export var max_residents: int = 0

# Tier del criterio di assegnazione residenziale (2026-09-12, richiesta utente; letto dal 2026-10-22): 1 = casa comune
# (le tende: chi è senza casa, dal più anziano); >= AssignHouseService.NUCLEUS_HOUSE_TIER (2, la Hut) = casa di un
# solo nucleo famigliare, mai dei singoli (FamilyNucleusService, AssignHouseService "DUE PASSATE"). Int semplice.
# DA FARE (2026-10-11, decisione dell'utente — vestiario automatico): chi abita in una casa di tier >= 2 (oggi la Capanna)
# si veste, spoglia e cambia da solo (cambio di stagione, capo consumato, passaggio ad adolescente), prendendo i capi dal
# guardaroba di casa o dai magazzini e riponendo i propri SOLO in casa, con deperimento bassissimo per APPAREL. Sotto il
# tier 2 resta manuale. Nessuna idea nuova: è un dono della Capanna.
@export var residency_assignment_tier: int = 1

# Moltiplicatore del bonus giornaliero della casa (2026-10-22, richiesta utente): chi ci abita riceve
# HumanVitalsInteractionService.HOME_HEALTH_DELTA/HOME_HAPPINESS_DELTA × questo valore. 1.0 = bonus base (tenda di rami).
@export var home_wellbeing_multiplier: float = 1.0

# Moltiplicatori di movimento per chi cammina su una microcella occupata da un edificio COMPLETO di
# questo tipo (2026-09-19, richiesta utente — terra battuta: cammino meno faticoso). Default 1.0 =
# nessun effetto. Consultati SOLO da MovementTerrainService.rebuild, che li risolve UNA volta alla
# costruzione della mappa sparsa delle microcelle che deviano dalla norma (LiveMacroCell.
# movement_modifiers) — mai letti da qui a ogni query di movimento.
#   - movement_stamina_multiplier scala la sola quota BASE del costo di stamina per microcella
#     (WalkAction/RunAction.STAMINA_DRAIN_PER_MICROCELL_BASE), non il sovraccarico di carico e
#     utensili. < 1.0 = meno stamina (dirt_ground 0.95), > 1.0 = più stamina.
#   - movement_speed_multiplier scala la velocità di avanzamento (HumanIndividualMovementService).
# Nessuna percorribilità per ora (rocce/edifici non attraversabili): solo stamina e velocità.
@export var movement_stamina_multiplier: float = 1.0
@export var movement_speed_multiplier: float = 1.0
# Velocità di chi traina un mezzo (2026-10-23, richiesta utente — travois) su questo fondo, al posto di quella del terreno
# libero (MovementTerrainService.TOWING_SPEED_GRASS / _FOREST): sentiero 1.0, terra battuta 0.95. < 0 = non è un fondo
# (si usa il terreno sotto). Si moltiplica con movement_speed_multiplier.
@export var towing_speed_multiplier: float = -1.0
# Calpestabile (2026-10-17, richiesta utente — separato dalla categoria per lo Spiazzo delle feste, che è Ricreativo): true
# = l'edificio non blocca le sue microcelle (ci si cammina sopra, ci si posa un mucchio) e può stare davanti alla porta di
# un altro edificio. Prima lo decideva la categoria MOVEMENT, che resta il "tappeto/strada" (elenco, conteggi, preferenza
# del pathfinding); oggi true per terra battuta, sentiero di ciottoli e spiazzo.
@export var walkable: bool = false
# Terra coltivata (2026-11-15, richiesta utente — campo e orto): > 0 = le persone ci camminano sopra (ci lavorano), ma il
# percorso la paga questo × il terreno normale, come il ruscello (PathfindingService.STREAM_WEIGHT_SCALE): la si aggira
# se il giro non è lungo. Non è un fondo: niente mucchi né altri edifici sopra (MicrocellObstacles.cultivated_buildings).
# 0 = regola di sempre (walkable decide).
@export var people_path_weight_scale: float = 0.0
# Chiuso agli animali (2026-11-15, richiesta utente — campo e orto; poi la staccionata): fauna, animali in visita e loro
# percorsi non entrano nelle sue microcelle (MicrocellObstacles.animal_closed, PathfindingService.is_blocked_for_animals).
@export var closed_to_animals: bool = false

@export_group("Production")
# Sistema di produzione (2026-09-23, richiesta utente) — letti da ProductionService/ProduceAction e
# dal pannello edificio. Workstation oggi: campfire e toolmaker_hut.
# true = questo tipo di edificio può ospitare la produzione di risorse con una ricetta
# (SecondaryResourceRules.recipe_workstation_types elenca i tipi ammessi per ciascuna ricetta).
@export var is_workstation: bool = false
# Moltiplicatore del combustibile richiesto (SecondaryResourceRules.recipe_fuel_required) quando si
# produce in questo edificio — < 1.0 = consuma meno combustibile, 1.0 = neutro.
@export var production_fuel_multiplier: float = 1.0
# Combustibile minimo nel deposito (2026-10-16, regola del gestore scorte "Combustibile negli edifici che lo usano",
# FuelStockService), in unità di fuel_value. Solo il valore di partenza: nel cassetto Gestione scorte si cambia per tipo
# (GameData.stock_fuel_min_by_type). Conta solo per i tipi con una ricetta che brucia combustibile.
@export var fuel_stock_min: int = 0
# Riscaldamento (2026-10-22, richiesta utente — Hut): combustibile (fuel_value) bruciato al giorno da una casa abitata, per
# stagione (GameTypes.Season: WINTER, SPRING, SUMMER, AUTUMN). Vuoto o tutti 0 = casa non riscaldabile (le tende). Vedi
# HouseHeatingService; il minimo di combustibile della casa per il gestore scorte è fuel_stock_min.
@export var heating_fuel_per_day_by_season: Array[float] = []
# Incendio negli edifici (2026-11-28, evento casuale building_fire — gameplay/fire/): rischio annuale che QUESTO edificio,
# acceso (brace o fiamma, FireStateService), prenda fuoco. Sommato su tutti gli edifici (FireRiskIndex) dà la probabilità
# dell'anno; l'acqua vicina lo riduce. 0 = non prende fuoco da solo. Giorni perché bruci tutto se nessuno lo spegne.
@export var fire_risk_per_year: float = 0.0
@export var fire_burn_days: float = 3.0
# Non prende fuoco da un edificio vicino in fiamme (2026-11-28, incendio passo 4): terra, pietra, spazi aperti, campi,
# macerie e il forno d'argilla (che può ancora prendere fuoco da sé, fire_risk_per_year).
@export var non_flammable: bool = false
# Moltiplicatore del lavoro richiesto (SecondaryResourceRules.recipe_labor) quando si produce in
# questo edificio — < 1.0 = serve meno lavoro, 1.0 = neutro.
@export var production_labor_multiplier: float = 1.0
# Skill della produzione in questo edificio (2026-10-25, richiesta utente — capanna del guaritore → "skill_medicine"):
# nome della property skill_* che la Produce qui fa crescere (TaskCompletionEffectService) e che ne accelera il lavoro
# (SkillEffectService, chiave "produce"). Vuoto = quella dei dati, skill_crafting.
@export var production_skill: String = ""
# Capienza del buffer di uscita (2026-09-23, richiesta utente) — numero di PEZZI prodotti che
# l'edificio può tenere in Building.production_output, separato dallo storage a slot e contato a
# unità, non a spazio. 0 = nessun buffer: nessuna produzione può completarsi (il prodotto non avrebbe
# dove andare) — vedi ProductionService.has_output_room.
@export var production_output_slots: int = 0
# Il buffer di uscita si travasa nello storage dell'edificio quando c'è posto (2026-09-27, richiesta utente) —
# ProductionService.flush_output_to_storage. false = il prodotto resta SOLO nel buffer, che resta il tetto della
# produzione (campfire: il suo storage è per la scorta di ingredienti, non per il prodotto).
@export var production_output_to_storage: bool = true
# Storage riservato alla produzione (2026-09-27, richiesta utente — campfire): accetta solo gli ingredienti e il
# combustibile delle ricette che l'edificio sa fare (ProductionService.is_recipe_material), sempre dentro
# accepted_categories e gli slot; senza il vincolo "quantità esatta mancante" di una workstation senza storage,
# così si può portare una scorta per più cicli.
@export var storage_accepts_recipe_materials_only: bool = false
# Risorse ammesse nello storage (2026-10-16, richiesta utente — legnaia: solo tronchi, rametti e legna da ardere): elenco
# esplicito di nomi che si somma ai filtri di categoria; vuoto = nessun filtro per nome. Vale per lo stoccaggio libero
# (BuildingStorageService._free_storage_allows), non per il fabbisogno di un ordine in produzione.
@export var storage_accepted_resources: Array[String] = []
# Gruppi ammessi nello storage (2026-12-09, richiesta utente — Casa delle granaglie: solo granaglie domestiche e lavorate):
# SecondaryResourceRules.panel_group della risorsa; vuoto = nessun filtro. Come storage_accepted_resources vale per lo
# stoccaggio libero, non per il fabbisogno di un ordine in produzione.
@export var storage_accepted_panel_groups: Array[String] = []
# Postazione che fa anche da magazzino (2026-12-09, richiesta utente — Casa delle granaglie): i suoi slot sono una scorta
# vera. Lo scarico automatico la sceglie (WarehouseSelectionService.find_best, nel gruppo dei depositi dedicati, prima dei
# magazzini), il suo contenuto conta nelle scorte del villaggio (VillageStockService) e si preleva in automatico
# (BuildingStorageService.get_auto_available_quantity/withdraw_auto), tranne gli ingredienti già impegnati dagli ordini in
# corso (ProductionService.get_free_input). Un ingrediente oltre il fabbisogno degli ordini entra come scorta libera.
@export var storage_is_warehouse: bool = false
# Deposito riservato agli eventi dell'edificio (2026-10-17, richiesta utente — Spiazzo delle feste, docs/design/
# feast_ground.md): nessuno ci deposita di sua iniziativa (lo stoccaggio libero rifiuta tutto) e nessuno ci preleva
# (né pasti, né rifornimenti, né trasporti, né a mano: BuildingStorageService.get_available_quantity/withdraw danno 0).
# Entra solo ciò che chiede il rito in preparazione (quota del rito, dentro accepted_categories) e lo consuma solo il rito
# (BuildingStorageService.withdraw_stored). Non conta nelle scorte del villaggio (VillageStockService).
# Usato anche dalla Tettoia dell'acqua (2026-11-06): deposito chiuso che gestisce solo WaterJarService (giare con l'acqua).
@export var storage_event_only: bool = false
# Quanti ordini di produzione possono essere ATTIVI INSIEME su questo edificio (2026-09-24, richiesta utente; rinominato
# da production_queue_slots il 2026-10-03: non è una coda) — ogni ordine è una Produce Task assegnata, anche con
# l'individuo ancora in cammino; raggiunto il limite i pulsanti ricetta si spengono ("postazione già impegnata"). 1 =
# un solo ordine alla volta. Vedi ProductionService.get_max_concurrent_orders. La coda (ordini senza lavoratore in attesa,
# solo con l'idea dell'assegnazione) ha il suo limite, production_max_orders qui sotto.
@export var production_concurrent_orders: int = 1
# Quanti ordini può avere l'edificio IN TUTTO (2026-10-09, richiesta utente): in lavorazione più quelli in coda senza
# lavoratore. Vale solo con l'idea dell'assegnazione (ordini in coda); raggiunto il limite le ricette si spengono ("Coda
# dell'edificio piena") e nessuna strada crea un ordine in più. 0 = non impostato: vale production_concurrent_orders
# (nessuna coda in più). Vedi ProductionService.get_max_orders.
@export var production_max_orders: int = 0
# Quanti pezzi si possono ordinare per ricetta con un solo comando (2026-09-24, richiesta utente) —
# il pannello offre una quantità da 1 a questo valore; la Produce Task ripete il ciclo fino a quel
# numero di pezzi, vedi ProduceAction.
@export var production_max_quantity: int = 1
# Attrezzeria (2026-10-04, richiesta utente — BuildingToolkitService): quanti tipi di attrezzo tiene l'edificio
# (0 = nessuna Attrezzeria) e quanti pezzi per tipo. Chi produce qui usa questi attrezzi prima dei propri.
@export var toolkit_tool_types: int = 0
@export var toolkit_units_per_type: int = 0
# Massimo per singolo oggetto dell'Attrezzeria (2026-11-15, richiesta utente): nome -> pezzi, al posto di
# toolkit_units_per_type per quell'oggetto (campo: vasi 8, bastoni e falcetti 10). Chi non c'è usa toolkit_units_per_type.
# Letto solo da BuildingToolkitService.units_for_rules.
@export var toolkit_units_by_tool: Dictionary = {}
# Attrezzi che l'Attrezzeria accetta oltre a quelli delle ricette (2026-11-13, richiesta utente — attrezzeria del
# magazzino: la Capanna di stoccaggio tiene i vasi da semi, ["seed_jar"]). Vuoto = solo la regola delle ricette.
@export var toolkit_extra_tools: Array[String] = []
# Scorta di ingredienti nei vasi da semi (2026-12-11, richiesta utente — il forno: IngredientStockService): gli
# ingredienti delle ricette tenuti nei vasi (semola, farine) restano nella postazione oltre l'ordine, a un livello per
# ingrediente (i vasi divisi tra loro), riportati pieni quando scendono sotto la metà.
@export var ingredient_stock: bool = false
