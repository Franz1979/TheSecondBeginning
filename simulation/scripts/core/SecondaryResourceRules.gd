class_name SecondaryResourceRules
extends Resource

# Rinominata da CaloricSourceRules (2026-09-08, richiesta utente) — non ogni risorsa secondaria è
# calorica (es. i futuri bastoni), il nome generico riflette meglio il dominio. Campo
# caloric_source_name rinominato in secondary_resource_name di conseguenza, stesso rename in ogni
# .tres/riferimento nel codebase.

@export var secondary_resource_name: String = ""

@export_group("Origin")
# Sottotipo di origine (es. "domesticable_fruit"). Vuoto = la fonte non deriva da un
# sottotipo ma dalla risorsa primaria stessa (caso FORAGE: deriva da GRASS, non da un
# suo sottotipo — GRASS non ne ha).
@export var source_subtype: String = ""
# Frutti/unità per pianta. Non si applica a FORAGE (yield 1:1 con GRASS); resta al
# default finché non serve per una fonte con la propria resa distinta dalla pianta madre.
@export var yield_ratio: float = 1.0

@export_group("Calories")
@export var calories_per_unit: float = 1.0

@export_group("Seasonality")
# Frazione delle unità della risorsa primaria/sottotipo collegata EFFETTIVAMENTE raggiungibile/
# consumabile in quella stagione (indice = GameTypes.Season: WINTER, SPRING, SUMMER, AUTUMN).
# Non è un moltiplicatore del valore calorico per unità (quello resta fisso in
# calories_per_unit) — rappresenta quanto è marcito/sepolto/non raggiungibile. Per FORAGE: 0.6
# in inverno significa che il 40% dell'erba residua non è più foraggiabile, il resto sì.
@export var seasonal_availability_multiplier: Array[float] = [1.0, 1.0, 1.0, 1.0]
# Stagione di reset pieno per fonti a STOCK AGGREGATO persistente (consuming_depletes_primary =
# false): a inizio di questa stagione lo stock si azzera e riparte dal tetto pieno di quella
# stagione, scartando il residuo del ciclo precedente ("i frutti non si accumulano da un anno
# all'altro") — vedi CaloricCalculator.update_secondary_resource_stock/seed_secondary_resource_
# stock_now, gli UNICI due punti che lo leggono.
#
# CHI LO LEGGE (2026-09-19, richiesta utente — commento aggiornato per dire esattamente chi legge
# e chi ignora questo campo, verificato nel codice, non inventato): SOLO le risorse del modello a
# stock aggregato via CaloricCalculator.SECONDARY_SOURCES — oggi berry/acorn/fruit/eggs. Qualunque
# altra risorsa lo IGNORA, pur avendolo presente ed export-abile nel proprio .tres:
#   - forage: consuming_depletes_primary=true, stateless per costruzione, nessuno stock da
#     resettare;
#   - fish_meat (2026-10-31): pesce crudo, materia prima come meat — il pesce si toglie quando lo
#     si pesca (1 pescato = 1 fish_meat), nessuno stock da resettare;
#   - pebble/stick/plant_fiber/mushroom/wild_vegetables (modello "capacità per lotto", vedi
#     TerrainScatteredResourceService): non hanno mai avuto un ciclo legato a questo campo — il
#     loro raccolto (dove esiste, vedi reset_all_lot_harvests_on_season_start) si azzera a ogni inizio
#     stagione (dal 2026-11-21; prima solo quando il moltiplicatore saliva), un evento
#     legato al cambio di stagione, non un singolo "giorno dell'anno" fisso come questo
#     campo. Impostare cycle_start_season su uno di questi sei .tres non ha ALCUN effetto — non è
#     un uso pianificato per il futuro, è semplicemente un campo della classe base non pertinente
#     per questo modello, lasciato qui invece che reso condizionale per non introdurre una
#     sottoclasse solo per questo.
@export var cycle_start_season: GameTypes.Season = GameTypes.Season.SPRING

@export_group("Consumption")
# true = consumare calorie da questa fonte decrementa DIRETTAMENTE la risorsa primaria
# (dedicated_space/resource_quantity) — caso FORAGE. false (futuro) = la fonte ha un proprio
# stock indipendente (frutti maturi) che il consumo intacca senza toccare la pianta madre.
@export var consuming_depletes_primary: bool = true
# NOTA per quando implementeremo il consumo (non ancora fatto): seasonal_availability_multiplier
# sopra è un TETTO MASSIMO di unità raggiungibili, applicato UNA sola volta per calcolare il
# disponibile (vedi CaloricCalculator.get_available_units) — un consumo di X unità da questa
# fonte deve scalare 1:1 la risorsa fisica collegata (resource_quantity[GRASS] per FORAGE, lo
# stock derivato per i frutti), MAI moltiplicando/dividendo di nuovo per questo multiplier.
# fish_meat (2026-10-31) NON è più a consumo diretto: è pesce crudo (consuming_depletes_primary =
# false, 0 calorie, come meat) e il pesce si toglie dalla sua fonte al momento della PESCA, non
# quando lo si mangia. bird_meat non esiste più (diventata meat, 2026-09-26).

@export_group("Classification")
# Se questa risorsa è utilizzabile come materiale da costruzione per edifici (BuildingRules.
# required_materials, oggi stringhe libere — vedi commento lì). Indipendente da `category` sotto:
# un materiale grezzo e uno lavorato potranno entrambi averlo true in futuro. Default false —
# nessuna risorsa esistente (frutti/uova/carne/forage) lo è oggi. Solo il dato in questo step:
# nessuna logica lo consulta ancora.
@export var is_construction_material: bool = false
# Vedi SecondaryResourceTypes.Category — enum tenuto separato da questa classe Resource, stesso
# principio già in uso per BuildingTypes.Category/BuildingRules e ExpiredObjectTypes/
# ExpiredObjectRules. Nessun default esplicito assegnato qui (il primo valore dell'enum, FOOD,
# resta il default implicito di GDScript) — coincide col comportamento reale di ogni risorsa
# alimentare senza campo esplicito (forage/berry/fruit/fish_meat/bird_meat). Nessuna logica lo
# consulta ancora.
@export var category: SecondaryResourceTypes.Category
# Gruppo nel cassetto Scorte (2026-11-09, richiesta utente — attrezzi raggruppati): le righe con lo stesso gruppo stanno in
# un riquadro tratteggiato col nome sul bordo (tr("warehouse_group_" + panel_group)). "" = nessun gruppo, righe in fondo
# senza riquadro. Ordine dei gruppi: WarehousePanel.PANEL_GROUP_ORDER. Oggi usato solo dagli attrezzi.
@export var panel_group: String = ""
# Allo scarico di una Task con CONTEXT_PREFER_RECIPE_WORKSTATION (oggi la macellazione) questa risorsa va prima alla
# postazione di lavoro di una sua ricetta, poi al magazzino (2026-10-02, richiesta utente). Default false: le altre
# risorse (pelli, ossa, tendini) vanno al magazzino anche se sono ingredienti di una ricetta. Oggi true solo su meat.
# Letto da WarehouseSelectionService.prefers_recipe_workstation.
@export var prefers_recipe_workstation: bool = false

# Id (Idea.id) che deve essere già in Folk.completed_ideas perché questa risorsa sia raccoglibile
# dagli umani — STESSO campo/STESSO significato di BuildingRules.required_idea_id ("" = sempre
# disponibile, nessun requisito). Consultato SOLO da TerrainScatteredResourceService.
# is_resource_locked (usato a sua volta da get_available e da GameScene._resolve_pickup_candidates
# per popup di raccolta/ispezione microcella) — MAI dal rendering (i puntini su arbusti/alberi
# restano disegnati come sempre, indipendentemente dal blocco).
# Impostato oggi su medicinal_herbs.tres ("plant_lore"), fish_meat.tres ("fishing", idea non ancora creata: resta
# bloccata finché non esisterà la pesca) e forage.tres ("placeholder_unavailable", id segnaposto che non corrisponde a
# nessuna idea: è l'erba da pascolo della fauna, materia prima non commestibile per gli umani; tornerà con l'allevamento); ogni altra risorsa resta sempre
# disponibile. Dal 2026-10-11 nasconde la risorsa
# anche dal cassetto Scorte (WarehousePanel._visible_resource_names): regola unica per le risorse future da scoperta
# (grano, birra...).
@export var required_idea_id: String = ""
# Altre idee, tutte necessarie insieme a required_idea_id, perché la risorsa sia conosciuta (2026-11-16, richiesta utente —
# orzo selvatico: Ceramica per i vasi e Conoscenza delle piante, così i suoi punti partono solo con quell'idea). Lette solo
# da TerrainScatteredResourceService.is_resource_locked, come required_idea_id per le risorse.
@export var also_required_idea_ids: Array[String] = []
# Specie addomesticate (GameData.domesticated_species) di cui ne basta UNA perché la ricetta compaia (2026-11-15,
# richiesta utente — la macina a sella aspetta il grano o la segale domestici), oltre a required_idea_id; vuota = nessuna.
# Lista e non stringa come BuildingRules.required_domesticated_species, perché un attrezzo può servire a più specie.
# Letto da ProductionService.is_species_ready (can_produce_at / is_recipe_known).
@export var required_domesticated_species: Array[String] = []
# Materiali che questa risorsa può sostituire (2026-11-15, richiesta utente — MaterialOptionsService): {chiesto: valore},
# valore = quante unità del chiesto vale una unità di questa (1,0 = alla pari). Si dichiara sul sostituto, mai sul
# materiale chiesto; vale in un senso solo. Es. corda di lino: {"fiber_rope": 1.0}.
@export var substitutes: Dictionary = {}

# Vedi SecondaryResourceTypes.GenerationSource — PURAMENTE descrittivo (documenta la provenienza
# dello stock: pianta/animale vs sparso sul terreno), nessuna logica lo consulta. Default
# PLANT_DERIVED (primo valore dell'enum): coincide col comportamento reale di ogni risorsa
# esistente finora (frutti/uova/carne/forage, tutte derivate da una risorsa primaria vegetale/
# animale via CaloricCalculator) — vedi le .tres esistenti, dove è comunque esplicitato invece di
# lasciato implicito nel default.
@export var generation_source: SecondaryResourceTypes.GenerationSource = SecondaryResourceTypes.GenerationSource.PLANT_DERIVED

# Giorni di gioco che l'oggetto dura DOPO essere stato raccolto, prima di deperire — concetto
# distinto dal deperimento/rigenerazione della risorsa mentre è ancora sulla fonte (quello è già
# gestito da seasonal_availability_multiplier/update_secondary_resource_stock sopra, PRIMA della
# raccolta). -1 = durata infinita, non deperisce mai dopo la raccolta (es. un futuro "sassi/
# pietra" non deperibile). Solo il dato in questo step: nessuna logica di consumo/decadimento
# post-raccolta esiste ancora, nessuna .tres esistente lo valorizza.
@export var day_durability: int = -1

# Spazio/peso occupato da UNA unità della risorsa una volta raccolta — futura base per calcolare
# capacità di trasporto individuale e capienza di storage/deposito. Nessuna unità di misura fissa
# esiste già nel progetto per questo concetto (verificato 2026-09-08): ResourceDensityRules.
# base_density è l'inverso concettuale — quantità per MICROCELLA di terreno, non spazio per
# unità raccolta, dominio diverso (vegetazione in piedi sulla mappa, non un oggetto portabile) —
# e BuildingRules.storage_slot_count/storage_space_per_slot (capacità di stoccaggio di un
# edificio) è già un float "spazio" astratto SENZA unità dichiarata (kg/microcelle/altro), non
# ancora consultato da nessuna logica. Stesso trattamento qui: float generico senza unità
# implicita, pensato per accoppiarsi in futuro proprio con storage_space_per_slot (stesso
# "spazio" astratto su entrambi i lati del calcolo capacità). Solo il dato in questo step:
# nessuna logica di trasporto/storage esiste ancora, nessuna .tres esistente lo valorizza.
@export var space_per_unit: float = 1.0

# Solo rifiuto (2026-10-18, richiesta utente — detriti delle macerie): nessun magazzino lo accetta, non compare tra le
# scorte né nel cassetto del magazzino; si porta solo alla Fossa dei rifiuti (WasteDisposalService.is_waste_only).
@export var waste_only: bool = false

# Valore di scambio di un'unità col mercante (2026-11-29, richiesta utente: prezzi base decisi a mano, una categoria alla
# volta; poi verranno le correzioni del momento). -1 = non si scambia (né il mercante la porta né la accetta). 1 = valore
# di partenza delle merci non ancora prezzate. Letto da MerchantVisitService.trade_value/accepts.
@export_group("Trade")
@export var trade_base_value: float = 1.0
@export_group("")

# Solo in questi tipi di edificio (2026-11-15, richiesta utente — paglia: solo nel pagliaio, "haystack"): nessun altro
# magazzino la accetta (BuildingStorageService._free_storage_allows). Vuoto = qualunque magazzino che ne accetti la categoria.
@export var storage_building_types: Array[String] = []

# Effetto del cibo su felicità e salute di chi lo carica (2026-10-03, richiesta utente): punti ogni 100 calorie
# caricate, applicati SOLO al rifornimento (RestockPouchAction.on_complete, riserva corporea e provviste, sorgente
# magazzino o zaino), mai alla dotazione iniziale né al consumo giornaliero. Anche negativi; 0.0 = nessun effetto.
@export var eat_happiness_per_100_calories: float = 0.0
@export var eat_health_per_100_calories: float = 0.0

# Unità di QUESTA risorsa prodotte da UN individuo maturo (ADULT/OLD, non YOUNG) della vegetazione
# che la genera — 2026-09-16, richiesta utente: prima una costante hardcoded per tipo
# (StickPoolService.STICKS_PER_MATURE_TREE/PlantFiberPoolService.UNITS_PER_MATURE_SHRUB, entrambe
# 3), ora spostata qui così è tarabile da .tres senza toccare codice. Consultato SOLO da
# VegetationPoolService.resolve_units_per_mature_individual (stick.tres/plant_fiber.tres/
# mushroom.tres oggi, le sole risorse lot_source=TREE_INDIVIDUAL/SHRUB_INDIVIDUAL — vedi
# SecondaryResourceTypes.LotSource) — nessun'altra risorsa secondaria lo legge. Default 0 (non 3):
# un .tres che non lo valorizza esplicitamente deve produrre un warning
# visibile (capacity sempre 0), MAI un fallback silenzioso a un numero che sembra normale.
@export var units_per_mature_plant: int = 0

# Probabilità [0.0, 1.0] che una data microcella GRASS diventi un "lotto" raccoglibile per questa
# risorsa (2026-09-18, richiesta utente — eggs raccoglibile per microcella; RINOMINATO da
# nest_probability il 2026-09-19, richiesta utente — wild_vegetables: STESSO meccanismo, un
# secondo consumatore su GRASS oltre agli eggs, "lotto" generico invece di "nido" specifico di
# eggs) — consultato da LotCapacityService.refresh_grass_patch_lot_capacity (2026-09-19, GRASS_PATCH — wild_vegetables e
# ogni futura risorsa dello stesso lot_source), che filtrano le posizioni GRASS correnti della
# macrocella con hash(str(micro_seed) + salt) sulla posizione contro questa soglia — stesso idioma
# già usato da ResourcePositionService per il bordo sfumato dei semi di rumore, salt DIVERSO per
# risorsa (mai lo stesso hash tra eggs e wild_vegetables, altrimenti selezionerebbero sempre
# esattamente le stesse microcelle). Default 0.0 (nessuna .tres esistente lo valorizza tranne
# eggs.tres/wild_vegetables.tres): un .tres che non lo valorizza esplicitamente produce quindi
# zero lotti, mai un fallback silenzioso a una probabilità che sembra normale — stesso principio
# di units_per_mature_plant sopra.
@export var patch_probability: float = 0.0

# NON PIÙ LETTO dal 2026-11-07 (uova passate a lot_source GRASS_PATCH con patch_capacity_min/max): il commento sotto
# descrive il vecchio modello a scorta delle uova, l'unico che lo usava.
# Intervallo [patch_weight_min, patch_weight_max] del peso di UN lotto (2026-09-18, richiesta
# utente — eggs, "i nidi hanno tutti peso uniforme... rendi il peso variabile per nido";
# RINOMINATO da nest_weight_min/max il 2026-09-19 insieme a patch_probability sopra) — consultato
# SOLO da TerrainScatteredResourceService.compute_egg_nest_positions, che risolve il peso di ogni
# nido con hash(str(micro_seed) + salt) sulla posizione (STESSO idioma/STESSA fonte di micro_seed
# di patch_probability sopra, ma un salt DIVERSO — mai lo stesso hash usato per decidere SE una
# posizione è un lotto, altrimenti probabilità e peso sarebbero perfettamente correlati invece che
# indipendenti) interpolato linearmente in questo intervallo. La ripartizione resta stock ×
# peso_nido / peso_totale (TerrainScatteredResourceService.get_egg_stock_available_at) — il totale
# raccoglibile in una macrocella non cambia, solo come si distribuisce tra nidi ricchi e poveri.
# CHI LO LEGGE (2026-09-19, richiesta utente — commento aggiornato per dire esattamente chi legge
# e chi ignora questo campo): SOLO eggs (modello a stock aggregato ripartito per peso, vedi sopra).
# Le risorse "capacità per lotto" (pebble/stick/plant_fiber/mushroom/wild_vegetables) lo IGNORANO
# tutte, pur avendolo presente/export-abile sul proprio .tres come ogni SecondaryResourceRules —
# wild_vegetables in particolare usa invece patch_capacity_min/max sotto (modello a capacità
# ASSOLUTA per lotto, nessuno stock aggregato da ripartire) — due campi distinti perché sono
# concettualmente diversi, non lo stesso valore con un nome diverso; le altre quattro non hanno
# alcun concetto di "peso relativo" nel proprio modello. Default [0.5, 1.5] (richiesta esplicita
# utente): nessun'altra .tres oltre eggs.tres valorizza questi due campi oggi. patch_weight_min ==
# patch_weight_max (incluso il default 0.0==0.0 di una .tres che non li valorizza affatto) equivale
# a peso uniforme — nessun caso speciale nel codice che li consulta, la formula regge da sola anche
# con un intervallo degenere.
@export var patch_weight_min: float = 0.5
@export var patch_weight_max: float = 1.5

# Intervallo [patch_capacity_min, patch_capacity_max] della capacità RAW di UN lotto (2026-09-19,
# richiesta utente — wild_vegetables, "capacità per lotto come stick/mushroom... un valore
# derivato dallo stesso hash (salt diverso) in un intervallo configurabile"): consultato SOLO da
# LotCapacityService.refresh_grass_patch_lot_capacity (lot_source GRASS_PATCH), che risolve la
# capacità RAW di ogni lotto con hash(str(micro_seed) + salt) sulla posizione (stesso idioma di
# patch_probability/patch_weight_min/max sopra, salt ancora diverso — indipendente sia da "è un
# lotto?" sia dal peso eggs) interpolata linearmente in questo intervallo, poi moltiplicata dal
# chiamante per un fattore legato a dedicated_space(GRASS) della macrocella (un prato rado rende
# meno di uno fitto) — quel fattore NON vive qui, è specifico della formula GRASS_PATCH, vedi
# refresh_grass_patch_lot_capacity. A differenza di patch_weight_min/max sopra, questo NON è un peso
# relativo da ripartire su uno stock aggregato: è una capacità ASSOLUTA per lotto, stesso
# significato di units_per_mature_plant × individui_maturi per stick/mushroom, solo che qui non
# ci sono individui da contare (GRASS non ne ha). Default 0 (nessuna .tres esistente lo valorizza
# tranne wild_vegetables.tres): stesso principio "0 = mai configurato, mai un fallback silenzioso"
# di units_per_mature_plant/patch_probability sopra.
@export var patch_capacity_min: int = 0
@export var patch_capacity_max: int = 0
# Semina alla Fossa (2026-11-15, Fossa generica — PitSowingService): once di questa risorsa raccolte da terra perché ne
# nasca una microcella al massimo (patch_capacity_max) vicino alla Fossa. 0 = alla Fossa non nasce.
@export var pit_sowing_units: int = 0
# Infestante della Fossa (2026-11-15, avena): probabilità che spunti sulla stessa microcella quando alla Fossa nasce
# un'altra risorsa (PitSowingService.sow). 0 = mai.
@export var pit_weed_chance: float = 0.0

@export_group("Lot capacity")
# Quale delle quattro formule di LotCapacityService risolve i lotti/capacità di questa risorsa —
# vedi SecondaryResourceTypes.LotSource per la spiegazione estesa di ciascun valore. NONE (default)
# = questa risorsa non usa il modello "capacità per lotto" (berry/acorn/fruit/eggs/forage/
# fish_meat/bird_meat restano tutte a NONE). Unica leva che TerrainScatteredResourceService.
# get_available/consume e GameScene._resolve_pickup_candidates leggono per decidere COME trattare
# una risorsa — aggiungerne una nuova in questa famiglia significa impostare questo campo (+ gli
# altri campi già esistenti che la formula scelta consulta: units_per_mature_plant per TREE_
# INDIVIDUAL/SHRUB_INDIVIDUAL, patch_probability/patch_capacity_min/max per GRASS_PATCH, nessuno
# in più per STONE_POSITION) sul proprio .tres, nessun codice nuovo.
@export var lot_source: SecondaryResourceTypes.LotSource = SecondaryResourceTypes.LotSource.NONE
# Attrezzi per prenderla da terra (2026-11-28, fieno col falcetto: TaskTypes.ToolCategory). Non vuoto = non si raccoglie
# con la raccolta normale (destro, aree di raccolta, ordini del WM: TerrainScatteredResourceService.is_pickable falso),
# solo col suo lavoro; l'ispezione della microcella la mostra comunque. Vuoto = raccolta normale (tutte le altre).
@export var harvest_tool_categories: Array[int] = []

@export_group("Fuel")
# Valore combustibile di UNA unità (2026-09-23, richiesta utente — sistema di produzione). 0.0
# (default) = non combustibile. Valorizzato solo su stick.tres (1.0, provvisorio in attesa di
# taratura). Letto da ProductionService (sezione Combustibile, dal 2026-09-24) per coprire
# recipe_fuel_required delle ricette in corso.
@export var fuel_value: float = 0.0

@export_group("Recipe")
# Ricetta di produzione presso una workstation (2026-09-23, richiesta utente — sistema di
# produzione): letta da ProductionService (consumo input, lavoro, combustibile, uscita) e dal
# pannello edificio per i pulsanti ricetta. Oggi valorizzata su fiber_rope, stone_knife e
# wooden_spear. Una risorsa prodotta resta
# questa stessa classe: le risorse naturali lasciano l'intero gruppo ai default (vuoto = non
# producibile).
# Nome risorsa (secondary_resource_name) -> quantità consumata per UN ciclo di produzione — stessa
# forma di BuildingRules.required_materials.
@export var recipe_inputs: Dictionary = {}
# Unità di questa risorsa prodotte da UN ciclo.
@export var recipe_output_quantity: int = 1
# Lavoro necessario per UN ciclo, stessa unità di BuildingRules.required_labor.
@export var recipe_labor: float = 0.0
# Giorni di processo PASSIVO, senza lavoro di un pipottino (2026-10-03, richiesta utente — essiccazione). 0 = ricetta
# normale. Con valore > 0 la ricetta non si ordina con la Produce (ProductionService.can_produce_at la esclude, quindi
# anche pannello, is_recipe_input_of/is_recipe_material e WarehouseSelectionService.find_nearest_recipe_workstation):
# i suoi ingredienti avanzano da soli nello storage della postazione e diventano il prodotto dopo questi giorni (vedi
# AVANZAMENTO AUTOMATICO in ProductionService).
@export var recipe_auto_progress_days: int = 0
# Valore combustibile (somma di fuel_value degli input bruciati) richiesto per UN ciclo — 0.0 =
# nessun combustibile. Moltiplicato da BuildingRules.production_fuel_multiplier (2026-09-24, vedi
# ProductionService.get_required_fuel).
@export var recipe_fuel_required: float = 0.0
# Tipi di edificio (Building.building_type_name, es. "hut" — non la chiave tr() di BuildingRules.
# building_name) presso cui la ricetta è eseguibile. Vuoto = risorsa non producibile.
@export var recipe_workstation_types: Array[String] = []
# Categorie di attrezzo che servono per produrre questa risorsa (2026-09-25, richiesta utente) —
# TaskTypes.ToolCategory, stessa enum di Action.required_tool_categories e di tool_categories sotto.
# ToolGateService le SOMMA a quelle richieste dall'Action (ProduceAction), non le sostituisce, e ogni
# ciclo completato consuma un uso degli attrezzi che le coprono. Valorizzato oggi su fiber_rope e
# wooden_spear (CUTTING). Vuoto = nessun attrezzo richiesto dalla ricetta.
@export var recipe_required_tool_categories: Array[TaskTypes.ToolCategory] = []

@export_group("Tool")
# Campi degli attrezzi (2026-09-25, richiesta utente) — solo il dato: NESSUNA logica li legge ancora
# (equipaggiamento, usura, caccia/combattimento arriveranno dopo). Valorizzati oggi su wooden_spear e
# stone_knife (category TOOL); ogni altra risorsa li lascia ai default (non è un attrezzo).
# Cosa l'attrezzo sa fare — TaskTypes.ToolCategory, la stessa enum di Action.required_tool_categories.
# I .tres salvano i valori numerici dell'enum (Array[int]). Vuoto = non è un attrezzo.
@export var tool_categories: Array[TaskTypes.ToolCategory] = []
# Numero di utilizzi prima di rompersi. 0 = non applicabile (non è un attrezzo, o non si usura).
@export var max_uses: int = 0
# Capacità di trasporto aggiunta quando l'attrezzo è in cintura (2026-09-27, richiesta utente — sacca di pelle):
# conta il bonus più alto tra gli attrezzi in cintura, non la somma (HumanCalculator.get_equipped_carry_bonus).
# 0.0 = nessun bonus.
@export var carry_capacity_bonus: float = 0.0
# Acqua che l'attrezzo contiene (2026-10-30, richiesta utente — otre, categoria WATERSKIN): si riempie alla riva e si beve
# lontano dall'acqua (ThirstService). 0.0 = non contiene acqua.
@export var water_capacity: float = 0.0
# Misure di semi che il recipiente tiene in magazzino (2026-11-13, richiesta utente — vaso da semi, seed_jar.tres): un
# magazzino accetta semi fino a vasi MONTATI in attrezzeria × seed_capacity. 0 = non è un vaso da semi.
@export var seed_capacity: int = 0
# Contenitore in cui la risorsa sta in magazzino (2026-11-13, punto 1d — wild_seeds -> "seed_jar"): entra solo fino alla
# capienza dei contenitori montati nell'Attrezzeria e non occupa slot (StorageContainerService). "" = magazzino normale.
@export var stored_in_container: String = ""
# Sempre nel contenitore (2026-11-15, richiesta utente — semola d'orzo, poi farina): anche negli edifici che tengono sfusa la
# sua categoria (BuildingRules.loose_categories, la Casa delle granaglie) resta nei vasi. Letto da
# StorageContainerService.is_loose_in.
@export var always_in_container: bool = false
# Liquido (2026-11-16, richiesta utente — acqua come risorsa): senza i suoi contenitori si versa. Alla demolizione o
# con "Svuota tutto" non finisce a terra in un mucchio (GroundPileService.drop_building_contents): va persa.
@export var is_liquid: bool = false
# Calorie di gioco per unità quando la mangia un animale (2026-11-13, punto 4): per i cibi che l'uomo non mangia crudi
# (semi, carne e pesce crudi, ossa), che hanno calories_per_unit 0. 0 = per gli animali vale calories_per_unit.
@export var animal_calories_per_unit: float = 0.0
# Efficienza di lavoro dell'attrezzo (2026-10-04, richiesta utente — generico): la durata del lavoro che lo usa si
# divide per questo valore (2.0 = metà tempo). 1.0 = neutro. Oggi lo leggono CutAction e QuarryAction
# (Action.get_tool_efficiency).
@export var work_efficiency: float = 1.0
# Quanto fa male se usato per colpire (caccia/combattimento). 0.0 = non è un'arma.
@export var attack_power: float = 0.0
# Distanza massima, in microcelle, entro cui l'attrezzo può colpire (2026-09-26, richiesta utente —
# caccia, step 1: solo dati, nessuna logica lo legge ancora). 0.0 = arma da corpo a corpo (serve il
# contatto). Scala di riferimento: un umano adulto misura ~0.22 microcelle, quindi 1 microcella ≈ 7-8 m.
# wooden_spear 3.0 (lancio efficace ~20-25 m), stone_knife 1.0 (lancio ravvicinato, ~7-8 m).
@export var max_range: float = 0.0
# Armi a munizioni (2026-10-04, richiesta utente — generico, oggi l'arco): `thrown_on_attack` vero = un'arma a distanza
# (gittata oltre la portata di mischia) viene scagliata, cade a terra e va recuperata, come le lance; falso = resta in
# cintura (niente caduta, niente recupero). Il default vero lascia identiche tutte le armi esistenti; un'arma da mischia
# non viene mai lanciata comunque (HuntService.is_thrown_weapon).
@export var thrown_on_attack: bool = true
# Categoria d'attrezzo (TaskTypes.ToolCategory) della munizione che l'arma richiede in cintura; -1 = nessuna. Con una
# munizione richiesta l'arma funziona solo se in cintura c'è un attrezzo di quella categoria: a ogni tiro consuma un uso
# suo e uno della munizione, e probabilità di colpire e danno usano la forza d'attacco della munizione (HuntService).
@export var required_ammo_category: int = -1

@export_group("Combat")
# Valori di guerra (2026-12-06, richiesta utente — scontro con la banda). Solo per il combattimento contro uomini: la
# caccia NON li legge (resta su attack_power). Li hanno gli oggetti con categoria COMBAT, più le munizioni (le frecce: il
# danno di un tiro d'arco è quello della munizione, come nella caccia). In guerra si colpisce da lontano solo con le armi a
# munizioni (required_ammo_category >= 0, oggi l'arco, gittata max_range); tutte le altre, lance comprese, solo corpo a
# corpo (decisione 2026-12-06: la lancia in guerra non si scaglia).
#   colpisce? = curva(combat_handling) × skill Militare di chi attacca × difesa di chi è colpito
#   danno     = combat_attack × armatura di chi è colpito (oggi 1, neutra)
# Quanto è facile andare a segno con l'oggetto (entra in una curva x / (x + K), mai 100%). 0 = non serve a colpire.
@export var combat_handling: int = 0
# Danno di un colpo a segno, sulla scala della salute degli uomini (HumanRules.base_max_health, 5000). 0 = non fa male.
@export var combat_attack: int = 0
# Quanto aiuta a parare nel corpo a corpo (abbassa la probabilità di essere colpiti). Con più oggetti si sommano le
# difese di un'arma e di uno scudo; tra due armi conta la migliore.
@export var combat_defense: int = 0
# Quanto aiuta a parare i colpi a distanza (frecce, lance lanciate); 0 = non para da lontano (le armi), alto = scudo.
@export var combat_ranged_defense: int = 0

@export_group("Trap")
# Trappole da piazzare (2026-11-07, capanna del trappoliere — TrapService). Lavoro della zona in cui va (WorkAreaTypes.JOBS:
# "hunt" per le trappole di terra, "fish" per quelle d'acqua); "" = non è una trappola.
@export var trap_zone_job: String = ""
# Cosa prende: decide la scelta del posto (TrapService.site_index). "birds" = BirdPresenceService.
@export var trap_quarry: String = ""
# Distanza minima (microcelle, la maggiore tra x e y) da un'altra trappola dello stesso tipo.
@export var trap_min_spacing: int = 5
# Giorni di lavoro per montarla sul posto (skill "trap": chi è più bravo fa prima).
@export var trap_setup_days: float = 0.0
# Prede che tiene prima di doverla svuotare (2026-11-07). Per una trappola max_uses (gruppo Tool) conta gli
# svuotamenti: ognuno toglie un uso, a zero è rotta.
@export var trap_capacity: int = 0
# Cattura (2026-11-07, TrapService.advance_daily): un tiro al giorno. Prende qualcosa con probabilità
# trap_daily_catch_chance × indice del momento; dentro quella fascia, quante prede si decide con la stessa estrazione
# secondo trap_catch_count_weights (pesi per 1, 2, 3… prede, normalizzati).
@export var trap_daily_catch_chance: float = 0.0
@export var trap_catch_count_weights: Array[float] = []
# Giorni dopo cui una preda lasciata nella trappola marcisce (o la porta via un predatore) e si perde.
@export var trap_catch_spoil_days: int = 0
# Svuotamento (2026-11-07, lavoro "Svuota trappola"): parte quando la trappola è piena o la preda più vecchia è lì da
# trap_empty_after_days giorni; dura trap_empty_days giorni di lavoro (skill "trap"). Ogni preda ancora buona dà
# trap_catch_yield unità di trap_catch_resource, vecchie quanto la preda (deperimento ereditato).
@export var trap_empty_after_days: int = 0
@export var trap_empty_days: float = 0.0
@export var trap_catch_resource: String = ""
@export var trap_catch_yield: int = 1
# Riposo del posto (2026-11-07): rotta la trappola, la sua microcella resta a riposo (rete rotta disegnata, niente trappole
# nuove di quel tipo proprio lì) per trap_rest_days giorni. 0 = nessun riposo.
@export var trap_rest_days: int = 0
# Usura a riposo (2026-11-07, richiesta utente): la trappola montata perde un uso ogni trap_idle_wear_days giorni passati
# senza svuotamenti (fibre e corde lasciate fuori marciscono); lo svuotamento consuma già il suo uso e fa ripartire il
# conto. Così una trappola che non prende mai niente prima o poi si rompe e libera il posto. 0 = nessuna usura a riposo.
@export var trap_idle_wear_days: int = 0
# Chiave della skill (SkillActionEffects) per montarla e svuotarla, 2026-11-08: "trap" = caccia, "fish" = pesca (nassa).
@export var trap_skill_effect_key: String = "trap"
# Attrezzi per svuotarla (2026-11-09, richiesta utente: rete col coltello, TaskTypes.ToolCategory): richiesti a ogni
# svuotamento (anche a mano), presi in deposito prima dei lavori automatici, un uso consumato per trappola svuotata.
@export var trap_empty_tool_categories: Array[int] = []
# Attrezzi per montarla (2026-11-11, richiesta utente: fossa col piccone d'osso, TaskTypes.ToolCategory): presi in deposito
# prima del lavoro di zona, un uso consumato a montaggio finito. Vuoto = nessuno (le altre trappole).
@export var trap_setup_tool_categories: Array[int] = []
# Lacci e fossa (SnareService): le specie le decide trap_quarry con AnimalRules.max_hunters (TrapService.prey_species,
# 2026-11-11); qui solo il peso nel tiro per nome di specie, {"rabbit": 0.6}. Specie non scritta = 1.
@export var trap_prey_weights: Dictionary = {}
# Ore di passaggi in un giorno che danno il tiro pieno (meno ore = tiro più basso in proporzione).
@export var trap_full_passage_hours: int = 6
# Giorni in cui, dopo una cattura, i gruppetti di quella specie evitano l'area del laccio.
@export var trap_disturbance_days: int = 0
# Caduta in fuga (2026-11-14, richiesta utente — "spingere verso le fosse"): probabilità che un animale in fuga che passa
# sulla microcella della trappola ci cada (SnareService._on_pit_fall). 0 = nessuna caduta (tutte tranne la fossa).
@export var trap_flee_fall_chance: float = 0.0
# Bocca della trappola (2026-11-18, imbuto di caccia): si cade passando entro questo numero di microcelle dalla trappola
# (1 = quadrato 3×3, la fossa; 3 = 7×7, l'imbuto con le braccia). Solo con trap_flee_fall_chance > 0.
@export var trap_fall_edge_cells: int = 1
# Area libera attorno alla trappola (2026-11-18, richiesta utente — imbuto di caccia, le braccia disegnate): per piazzarla
# tutte le microcelle entro questo raggio (quadrato, 3 = 7×7) devono essere dentro la macrocella e senza edifici, ruscello,
# pietre e altre trappole (montate, a riposo o in viaggio); piante e arbusti ammessi. Nessun'altra trappola si piazza poi
# dentro quest'area. 0 = solo la microcella della trappola (tutte le altre).
@export var trap_clear_radius: int = 0
# Edificio dove vanno le prede vive (2026-11-18, cattura viva): "" = la tettoia delle gabbie (TrapService.
# LIVE_CATCH_BUILDING_TYPE); l'imbuto di caccia il recinto di addomesticazione. Solo nota, notifica e testi.
@export var trap_live_building_type: String = ""
# Laccio piazzato fuori da una zona: i passaggi si contano in un quadrato di questo raggio attorno a lui.
@export var trap_passage_radius: int = 5
# Cattura viva: i giorni che l'animale preso resta vivo nella trappola vengono dalla sua specie (2026-11-18,
# TrapService.live_survival_days); qui non c'è più un numero per trappola.

@export_group("Apparel")
# Campi del vestiario (2026-10-11, richiesta utente — vestiti, scarpe, monili; category APPAREL). La durata di un capo
# INDOSSATO riusa max_uses (gruppo Tool sopra), contata in GIORNI: ogni giorno indossato toglie un uso
# (HumanApparelWearIndividualService), a 0 il capo è consumato e sparisce. Riposto in magazzino o nello zaino segue
# invece il normale deperimento a lotto di day_durability, come ogni altra risorsa.
# Slot in cui si indossa (SecondaryResourceTypes.ApparelKind). Letto solo per category APPAREL.
@export var apparel_kind: SecondaryResourceTypes.ApparelKind = SecondaryResourceTypes.ApparelKind.BODY
# Colore con cui il capo indossato si disegna sul pipottino (HumanIndividualView).
@export var apparel_color: Color = Color(0.55, 0.40, 0.25, 1.0)
# Capo tinto (2026-10-11, richiesta utente — per la futura tintoria): true = si disegna con il colore personale di chi lo
# indossa (HumanIndividual.clothing_color) invece che con apparel_color. Nel Paleolitico nessun capo è tinto.
@export var apparel_dyed: bool = false
# Effetto del capo indossato su salute e felicità, per stagione (2026-10-11, richiesta utente — valori, non
# moltiplicatori: un vestito di pelliccia è buono d'inverno e fastidioso d'estate, es. inverno +5/+5, estate 0/-10).
# Delta GIORNALIERI additivi, stessa scala di HumanVitalsInteractionService (casa +10 salute / +5 felicità al giorno),
# indicizzati da GameTypes.Season (WINTER, SPRING, SUMMER, AUTUMN). 0 = nessun effetto. Vestiti e scarpe agiranno
# soprattutto sulla salute, i monili anche sulla felicità. Valgono SOLO mentre il capo è indossato (riposto in zaino o
# magazzino non dà nulla). Applicati ogni giorno da HumanVitalsInteractionService._apply_apparel_bonuses.
@export var health_delta_by_season: Array[float] = [0.0, 0.0, 0.0, 0.0]
@export var happiness_delta_by_season: Array[float] = [0.0, 0.0, 0.0, 0.0]
# Moltiplicatore della fatica del camminare (2026-10-20, richiesta utente — calzari): scala la sola quota BASE del costo
# di stamina per microcella (WalkAction.get_walk_cost_per_microcell, RunAction), mai carico e attrezzi, finché il capo è
# indossato. Generico: i capi indossati si moltiplicano tra loro (HumanIndividual.get_apparel_walk_stamina_multiplier).
# 1.0 = nessun effetto; < 1.0 = si cammina con meno fatica.
@export var walk_stamina_multiplier: float = 1.0

@export_group("Remedy")
# Campi dei rimedi (2026-10-25, richiesta utente — capanna del guaritore; di norma category MEDICINAL). Vuoto
# remedy_treats_condition_ids = la risorsa non cura nulla. Il limite di un'applicazione al giorno per condizione è una
# regola fissa, uguale per tutti i rimedi. Chi applica il rimedio e quando: ancora da decidere, nessuna logica li legge.
# Condizioni curate: id dei .tres di HealthConditionRules (es. "fever").
@export var remedy_treats_condition_ids: Array[String] = []
# Salute restituita a ogni applicazione (valore assoluto, stessa scala di HealthConditionRules.daily_health_loss).
@export var remedy_health_restore: float = 0.0
# true = nel giorno dell'applicazione la condizione curata non toglie salute.
@export var remedy_blocks_daily_loss: bool = false
# true (2026-10-25, richiesta utente — steccatura) = il rimedio si applica una volta sola: resta segnato sulla
# condizione fino alla guarigione (niente seconda dose) e remedy_blocks_daily_loss vale per tutta la condizione.
@export var remedy_lasts_whole_condition: bool = false
