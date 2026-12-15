class_name BuildingInfoPanel
extends VBoxContainer

# Corpo del pannello edificio dentro GameInfoTabs.selection_content — Step 5 del piano "centra
# generalizzato + selezione edifici" (richiesta utente, 2026-09-04), stesso principio "muto" di
# VegetationInfoPanel/HumanIndividualInfoPanel: istanziato dinamicamente da GameScene, riceve solo
# l'oggetto Building già risolto (stesso schema di HumanIndividualInfoPanel.show_individual, che
# prende l'HumanIndividual intero) — non conosce GameScene/selezione/BuildingCalculator. Label
# tr()-wrapped (richiesta utente 2026-09-06, insieme a VegetationInfoPanel/HumanIndividualInfoPanel/
# DeadBodyInfoPanel): solo le chiavi, nessuna riga aggiunta ancora a strings.csv/
# strings.it.translation. building.rules.building_name già tr()-wrapped da prima (documentato in
# BuildingRules stessa). Nascosto di default (nessuna selezione all'apertura della scena). Solo
# consultazione, nessuna interazione (a differenza di VegetationInfoPanel.cut_requested) — non
# esiste ancora alcuna azione giocatore su un edificio già piazzato.
#
# TypeLabel (Step 6, richiesta utente 2026-09-04): mai esistita qui come nodo separato dall'inizio
# — sollevata direttamente dentro GameInfoTabs.title_label, sulla STESSA riga del bottone "🎯".
# GameScene la imposta (game_info_tabs.set_selection_title) subito insieme a show_building, con la
# stessa formula tr(building.rules.building_name)/building_type_name che sarebbe finita qui.
#
# StorageGrid (2026-09-09, richiesta utente — sostituisce StoredResourcesLabel, un flat testo
# "resource_name quantity, ..." che non comunicava lo spazio/slot occupati) — griglia di
# building.rules.storage_slot_count riquadri (es. deposit_site = 9 -> 3x3), uno per SLOT, non uno
# per tipo di risorsa: vedi BuildingStorageService.get_slot_breakdown per il modello "slot univoci"
# (una risorsa può occupare più slot consecutivi, mai condivisi con un'altra risorsa). Ogni slot
# pieno mostra l'icona della risorsa (stesso fallback a 3 livelli — icona disegnata/emoji/iniziale
# — già in uso in HumanIndividualInfoPanel per il riquadro trasportato) più il numero di OGGETTI
# presenti (non lo spazio occupato — 2026-09-10, richiesta utente, vedi _build_storage_slot per il
# perché), con tooltip al passaggio del mouse (solo nome risorsa) e una barra verticale di
# riempimento sul bordo destro (spazio_occupato/capacità, a colpo d'occhio). Slot oltre quelli
# restituiti da
# get_slot_breakdown sono vuoti (grigio spento, nessuna icona/tooltip/barra).
#
# Sezione "Impostazioni" (2026-09-09, richiesta utente) — DENTRO questo pannello, non un menu/
# popup a parte (deciso esplicitamente con l'utente: nessun pattern "icona in un pannello di
# selezione apre un secondo pannello" esiste già nel progetto, costruirne uno per due checkbox +
# un bottone placeholder è prematuro — se le impostazioni-edificio cresceranno, estrarle in un
# pannello dedicato resta un refactor contenuto). Strutturata GENERICA/estensibile per tipo, non
# hardcoded al solo storage: _refresh_settings_section sotto è il punto in cui una futura
# capacità diversa (edificio X ha la caratteristica Y) aggiungerebbe il proprio blocco — oggi
# l'unico blocco esistente è "building.rules.storage_slot_count > 0 -> mostra i toggle categoria".
# Toggle categoria (Building.enabled_categories, il filtro PER-ISTANZA — vedi BuildingStorageService.
# can_accept) mostrati SOLO tra le categorie che il TIPO già accetta (building.rules.
# accepted_categories, o TUTTE le categorie esistenti se il tipo non ha restrizioni proprie — vuoto
# = nessun limite di tipo) — richiesta esplicita utente: l'istanza può solo restringere, mai
# scegliere tra categorie che il tipo comunque rifiuterebbe.

# Emesso quando il player preme EmptyAllButton (2026-09-11, richiesta utente — "abilita il button
# empty all con il comando che davvero azzera tutto il materiale... per ora non pensiamo a dove
# vada, lo fai solo sparire dal gioco e dal deposito") — stesso principio "muto" di
# VegetationInfoPanel.cut_requested: questo pannello non tocca mai Building.stored_resources da sé,
# si limita a segnalare l'intenzione, GameScene decide se/come agire (qui: svuota per davvero + le
# necessarie chiamate di refresh alla mappa, che questo pannello non ha modo di raggiungere). A
# DIFFERENZA di cut_requested (nessun payload, GameScene tiene la propria selezione a parte), qui
# building è passato ESPLICITO nel segnale: più diretto che far ri-risolvere a GameScene lo stesso
# _current_building che questo pannello ha già in mano.
signal empty_all_requested(building: Building)

# Ordine di produzione cambiato dalla griglia delle ricette (2026-09-27, richiesta utente — sostituisce i bottoni
# "Produci …" e il campo Quantità): clic sinistro su un'icona +1, destro −1. Stesso principio "muto" di
# empty_all_requested: GameScene, con quantity > 0, entra (o resta) nella modalità di scelta del lavoratore con la
# quantità aggiornata; con quantity 0 ne esce. Una ricetta alla volta: un ordine (Produce Task) ne contiene una sola.
# deliver_to_warehouse (2026-09-26): spunta "Consegna al magazzino" sotto la griglia (RetrieveAction.deliver_to_warehouse).
# keep_for_building (2026-10-04, Attrezzeria): spunta "Tieni per l'edificio", esclusiva con deliver_to_warehouse.
signal production_order_changed(building: Building, resource_name: String, quantity: int, deliver_to_warehouse: bool, keep_for_building: bool)
# Attrezzeria (2026-10-04, BuildingToolkitService): clic su un attrezzo del magazzino (from_output false) o dei prodotti
# finiti (true) per metterne un pezzo nell'Attrezzeria; clic su un attrezzo dell'Attrezzeria per rimetterlo nel magazzino.
signal toolkit_deposit_requested(building: Building, tool_name: String, from_output: bool)
signal toolkit_withdraw_requested(building: Building, tool_name: String)

# Emesso al click su un'icona OCCUPATA della griglia residenti (2026-09-12, richiesta utente —
# "puoi fare che la icona delle persone nella vista edificio funzioni come un centra su di loro?")
# — stesso principio "muto" di empty_all_requested sopra: questo pannello non sa cosa significhi
# "centrare la camera"/selezionare un individuo (nessun riferimento a GameScene/human_individuals
# oltre ai Dictionary già risolti che gli arrivano), si limita a segnalare QUALE individuo (per id,
# l'unico dato stabile che ha in mano — mai un riferimento HumanIndividual vivo, che questo
# pannello non possiede). GameScene risolve l'id sul vero oggetto e riusa la STESSA funzione già
# dietro al bottone "🎯" per-riga del pannello popolazione (_on_population_individual_center_
# requested) — stesso comportamento "seleziona+centra" ovunque nel progetto, non una variante
# diversa solo per questo pannello.
signal resident_center_requested(individual_id: int)

# X rossa accanto a "Stato" (2026-09-26, richiesta utente — annullare il lavoro dall'edificio): stesso
# principio "muto" di empty_all_requested. GameScene chiude le Task di costruzione/produzione su questo
# edificio di chi ci lavora (in corso e in coda), lasciando intatto il lavoro accumulato sull'edificio.
# Visibile solo se qualcuno ci lavora: con il costruttore/lavoratore "mancante" non c'è nulla da annullare.
signal work_cancel_requested(building: Building)
# X su una riga "In produzione" (2026-10-04, ordini separati): annulla solo quell'ordine (chiave in
# Building.production_progress). GameScene._on_production_order_cancel_requested.
signal production_order_cancel_requested(building: Building, order_key: String)
# "Assegna" su una riga di un ordine senza lavoratore (2026-10-04): GameScene._on_production_order_assign_requested.
signal production_order_assign_requested(building: Building, order_key: String)
# Riti dal pannello (2026-10-14, richiesta utente — come gli ordini di produzione): clic su un rito della sezione "Riti",
# "Assegna" e X sulla riga del rito ordinato. GameScene: _on_rite_requested / _on_rite_order_assign_requested /
# _on_rite_order_cancel_requested.
signal rite_requested(building: Building, rite_id: String)
signal rite_order_assign_requested(building: Building)
# "Convoca adesso" (2026-12-13, CouncilMotiveService): GameScene apre la finestra della proposta.
signal convoke_now_requested(building: Building)
signal rite_order_cancel_requested(building: Building)

# Bottone "Demolisci" (2026-09-27, richiesta utente — prima era un bottone della BuildBar): stesso principio "muto" di
# empty_all_requested, GameScene apre la conferma (DemolishConfirmationDialog). Nascosto per un edificio già "da
# demolire".
signal demolish_requested(building: Building)
# Bottone "Migliora in …" (2026-10-03, richiesta utente — miglioramento): GameScene apre la scelta del lavoratore col
# mirino (_on_upgrade_requested) e, alla scelta, avvia il miglioramento.
signal upgrade_requested(building: Building)
# "Ripara" (2026-10-10, richiesta utente): GameScene apre il mirino per scegliere chi ripara (_on_repair_requested).
signal repair_requested(building: Building)
# "Sgombera" (2026-10-10, macerie): GameScene avvia lo sgombero (_on_clear_rubble_requested).
signal clear_rubble_requested(building: Building)
# Fossa dei rifiuti (2026-10-18): "Svuota", "Annulla svuotamento", "Chiudi/Riapri ai rifiuti".
signal empty_pit_requested(building: Building)
signal cancel_empty_pit_requested(building: Building)
signal waste_closed_toggle_requested(building: Building)
# Tettoia dell'acqua (2026-11-07): livello d'acqua voluto della singola tettoia (-1 = regola generale, 0 = esclusa).
signal water_target_changed(building: Building, level: int)
# Giorni di cibo della singola mangiatoia (2026-11-14, FeederStockService): -1 = regola generale, 0 = esclusa.
signal feeder_days_changed(building: Building, days: int)
# Giorni di paglia della singola lettiera (2026-11-17, BeddingStockService): -1 = regola generale, 0 = esclusa.
signal bedding_days_changed(building: Building, days: int)
# Soglia di pulizia del letame della singola conigliera (2026-11-17, ManureStockService): -1 = specie, 0 = esclusa.
signal manure_clean_changed(building: Building, value: int)
# Soglia di raccolta dei prodotti da vivi del singolo edificio (2026-11-17, LiveProductStockService): -1 = specie, 0 = esclusa.
signal live_product_collect_changed(building: Building, value: int)
# Specie tenuta (2026-11-12, tettoia delle gabbie — KeptAnimalService): "" = Qualunque.
signal kept_species_changed(building: Building, species: String)
# Specie coltivata (2026-11-15, orto delle prove — CultivationService): "" = nessuna; solo a terreno vuoto.
signal crop_species_changed(building: Building, species: String)
# "Coltiva in automatico" (2026-11-15): Semina e Mietitura nella lista dei lavori per questo terreno.
signal crop_auto_mode_changed(building: Building, mode: int)
# Livello dei semi nel capanno del campo (2026-11-15, passo 3a): -1 = regola generale, 0 = nessuno, > 0 = suo.
signal field_seed_level_changed(building: Building, level: int)
# Al lavoro insieme nel terreno (2026-12-08, CropWorkerLimitService): -1 = regola generale.
signal crop_worker_limit_changed(building: Building, limit: int)
# "Porta al deposito" dell'edificio (2026-11-16, Building.production_deliver): 1 = sì, 0 = no. Esce quando si tocca la spunta.
signal production_deliver_changed(building: Building, value: int)
# Cura del campo (2026-11-15, FieldFertilityService): rimedio e soglia del campo, -1 = come la regola.
signal field_care_remedy_changed(building: Building, remedy: int)
signal field_care_threshold_changed(building: Building, threshold: int)
# Soglia "Macella oltre" della tettoia (2026-11-14, pezzo 2): 0 = ∞.
signal slaughter_above_changed(building: Building, value: int)
# 🔪 sulla riga di un animale in tettoia (2026-11-14, pezzo 3): ordina o annulla la macellazione.
signal kept_animal_slaughter_toggled(animal_id: int)
# "Sposta" (2026-12-06): ➜ sulla riga di un animale, e "Sposta tutti"/"Annulla" sopra l'elenco.
signal kept_animal_move_toggled(animal_id: int)
signal kept_animals_move_all(building: Building, on: bool)
# "Macella tutti" (2026-12-11, richiesta utente: svuotare la tettoia per cambiare specie), accanto a "Sposta tutti".
signal kept_animals_slaughter_all(building: Building, on: bool)
# Pulsante "Addomesticazioni" della tettoia delle gabbie (2026-11-12): GameScene apre il pannello delle Addomesticazioni.
signal domestication_panel_requested
# Cancello (2026-10-23): Apri/Chiudi.
signal gate_toggle_requested(building: Building)
# Sposta qui il centro del villaggio (2026-10-26, cerchio del consiglio): GameScene apre la conferma (irreversibile, nome).
signal village_center_move_requested(building: Building)
# Dai un nome al villaggio (2026-10-26): GameScene apre il dialogo col nome.
signal village_naming_requested(building: Building)
# Edifici sulla stessa microcella (2026-10-25, richiesta utente): una riga "Anche qui:" chiede di selezionare quell'edificio
# (show_shared_building_links).
signal shared_building_requested(building: Building)

# Icone di influenza (2026-10-02, richiesta utente — sostituiscono il bottone "Mostra influenza"): una per tipo
# (politica, cultura, religione), nell'intestazione della scheda accanto al 🎯. Clic: GameScene mostra per qualche
# secondo il cerchio del solo tipo cliccato. `influence_type` = InfluenceService.InfluenceType.
signal influence_footprint_requested(building: Building, influence_type: int)
# Anteprima al passaggio del mouse (2026-10-02, richiesta utente): con il puntatore su un'icona ABILITATA il cerchio di
# quel tipo resta visibile fisso; influence_preview_ended lo toglie subito (puntatore uscito, icona disabilitata,
# pannello nascosto o edificio cambiato). Nessuna anteprima sulle icone disabilitate.
signal influence_preview_started(building: Building, influence_type: int)
signal influence_preview_ended

# Icone di influenza: ordine, voce di MapLayerRegistry da cui prendere l'emoji e chiavi dei tooltip per tipo.
const INFLUENCE_BUTTONS: Array[Dictionary] = [
	{"type": InfluenceService.InfluenceType.POLITICAL, "layer_id": "political_influence", "tooltip_key": "building_influence_political_tooltip", "none_key": "building_influence_political_none_tooltip"},
	{"type": InfluenceService.InfluenceType.CULTURAL, "layer_id": "cultural_influence", "tooltip_key": "building_influence_cultural_tooltip", "none_key": "building_influence_cultural_none_tooltip"},
	{"type": InfluenceService.InfluenceType.RELIGIOUS, "layer_id": "religious_influence", "tooltip_key": "building_influence_religious_tooltip", "none_key": "building_influence_religious_none_tooltip"},
	# Disagio (2026-10-18): Fossa dei rifiuti e macerie.
	{"type": InfluenceService.InfluenceType.DISCOMFORT, "layer_id": "discomfort_influence", "tooltip_key": "building_influence_discomfort_tooltip", "none_key": "building_influence_discomfort_none_tooltip"},
]
const INFLUENCE_BUTTON_SIZE := Vector2(22, 22)
const INFLUENCE_BUTTON_DISABLED_COLOR := Color(0.5, 0.5, 0.5)
# Riga comandi (2026-10-03): icone disegnate (BuildingCommandIcon) dentro pulsanti del tema di base, grandi quanto il
# 🎯 "centra" (misurato da un pulsante di prova con lo stesso testo). Margine dell'icona dal bordo del pulsante, e
# opacità dell'icona a comando spento (lo sfondo spento è già quello del tema).
const COMMAND_ICON_SIZE_PROBE_TEXT := "🎯"
const COMMAND_ICON_INSET: float = 4.0
const COMMAND_ICON_DISABLED_MODULATE := Color(1, 1, 1, 0.35)


# Bottone "Annulla demolizione" (2026-09-27, richiesta utente): visibile per un edificio "da demolire" finché il
# lavoro di demolizione non è iniziato (DemolishAction.LABOR_KEY a 0); GameScene chiude le Demolish Task e toglie
# il flag.
signal demolition_cancel_requested(building: Building)
# Posti del pagliaio (2026-12-09, HaystackSlotService): scelta del posto `index` ("rule" = come la regola generale).
signal haystack_slot_changed(building: Building, index: int, choice: String)

# Colore della scritta di stato "In demolizione" (2026-09-27): arancio, demolizione iniziata e non più annullabile.
const DEMOLITION_IN_PROGRESS_STATUS_COLOR := Color(1.0, 0.55, 0.15, 1.0)

const STORAGE_SLOT_SIZE: float = 32.0
# Slot del magazzino per riga al massimo (2026-10-31; 6 dal 2026-12-11, richiesta utente: i 6 posti del forno su una riga).
const STORAGE_GRID_MAX_COLUMNS: int = 6
const EMPTY_STORAGE_SLOT_COLOR := Color(0.3, 0.3, 0.3, 0.4)

# Griglia residenti (2026-09-12, richiesta utente — "quadrati simili a quelli dello storage per
# rappresentare individui residenti") — STESSA dimensione/STESSO colore slot-vuoto di StorageGrid
# sopra, costanti DUPLICATE apposta (non condivise) invece di riusare STORAGE_SLOT_SIZE/
# EMPTY_STORAGE_SLOT_COLOR direttamente: stesso principio già in uso altrove nel progetto per due
# concetti visivamente simili ma concettualmente indipendenti (es. BuildingGhost/MicroCellRenderer
# duplicano la stessa geometria invece di condividerla) — un domani le due griglie potrebbero
# divergere (dimensione slot diversa, ecc.) senza che l'una trascini l'altra.
const RESIDENT_SLOT_SIZE: float = 32.0
const EMPTY_RESIDENT_SLOT_COLOR := Color(0.3, 0.3, 0.3, 0.4)
# Sfondo neutro/caldo per uno slot OCCUPATO (a differenza degli slot storage, che usano
# IconRegistry.get_resource_color per tipo di risorsa — qui non esiste un "tipo" di persona da
# colorare diversamente, un solo colore neutro per ogni residente, l'icona sopra fa la
# distinzione uomo/donna/bimbo/bimba).
const OCCUPIED_RESIDENT_SLOT_COLOR := Color(0.72, 0.62, 0.48, 1.0)

# "Serbatoietto" di riempimento slot (2026-09-10, richiesta utente — "se vogliamo esagerare
# potremmo provare a mettere sull'icona una specie di serbatoietto") — striscia verticale sul bordo
# destro dello slot, alta quanto lo slot intero (track, sempre visibile, semitrasparente) con sopra
# una seconda striscia (fill) ancorata al FONDO la cui altezza è space_used/space_capacity ×
# STORAGE_SLOT_SIZE — si riempie dal basso verso l'alto come un vero serbatoio. Posizione/size
# ESPLICITI (non anchor), non serve l'anchor math altrove usato per icon_node/space_label: box è
# sempre esattamente STORAGE_SLOT_SIZE×STORAGE_SLOT_SIZE (custom_minimum_size fissa), nessun
# ridimensionamento dinamico da inseguire.
const STORAGE_SLOT_FILL_BAR_WIDTH: float = 4.0
const STORAGE_SLOT_FILL_BAR_TRACK_COLOR := Color(0.0, 0.0, 0.0, 0.5)
const STORAGE_SLOT_FILL_BAR_FILL_COLOR := Color(1.0, 1.0, 1.0, 0.85)
# Slot oltre la capienza di un edificio danneggiato (2026-10-10): tinta rossastra.
const STORAGE_SLOT_OVER_CAPACITY_MODULATE := Color(1.0, 0.5, 0.5, 0.75)

@onready var status_label: Label = $StatusRow/StatusLabel
# Centro del villaggio (2026-10-26, richiesta utente): riga a tutta larghezza sopra lo stato, solo sull'edificio che è
# davvero il centro (Village.center_building_id).
@onready var village_center_label: Label = $VillageCenterLabel
# X accanto a "Stato" (2026-09-26, richiesta utente): annulla il lavoro in corso sull'edificio
# (costruzione o produzione) di TUTTI gli individui che ci lavorano — vedi work_cancel_requested.
@onready var cancel_work_button: Button = $StatusRow/CancelWorkButton
@onready var construction_phase_label: Label = $ConstructionPhaseLabel
@onready var construction_progress_bar_margin: MarginContainer = $ConstructionProgressBarMargin
@onready var construction_progress_bar: ProgressBar = $ConstructionProgressBarMargin/ConstructionProgressBar
@onready var awaiting_material_label: Label = $AwaitingMaterialLabel
# Costruttore assegnato di un cantiere (dal 2026-09-27 solo cantiere: il lavoratore di una workstation ha la propria
# riga, AssignedWorkerLabel, nella sezione Produzione).
@onready var assigned_builder_label: Label = $AssignedBuilderLabel
# Avvisi "attrezzi mancanti" dei lavoratori della workstation (2026-09-25, richiesta utente): riga a
# parte, arancione, sotto "Lavoratore assegnato" — testi già risolti da GameScene
# (_resolve_production_tool_wait_lines), nascosta se non ce ne sono.
@onready var tool_wait_label: Label = $ToolWaitLabel
# Terza riga dell'intestazione (2026-09-27, richiesta utente): "Costruito anno X" (prima due righe; l'Integrità dal
# 2026-10-10 ha la propria riga con barra, vedi _durability_label).
@onready var built_year_label: Label = $BuiltYearLabel
# "Influenza ricevuta: …" (2026-10-02, richiesta utente): solo per un edificio RESIDENTIAL completo, tipi di influenza
# che coprono la casa (InfluenceService.get_house_coverage) o "nessuna".
@onready var influence_received_label: Label = $InfluenceReceivedLabel
@onready var residents_caption: Label = $ResidentsCaption
# Residenti in fila (2026-10-10, richiesta utente — prima una griglia quadrata, es. 2×2): da sinistra a destra, a capo
# da sola quando non ci stanno più in larghezza. Nome del nodo invariato.
@onready var residents_grid: HFlowContainer = $ResidentsGrid
@onready var storage_caption: Label = $StorageCaption
@onready var storage_grid: GridContainer = $StorageGrid
# Buffer di uscita della produzione (2026-09-23, richiesta utente) — caption con pezzi usati/capienza,
# griglia di chip col contenuto, avviso giallo quando il buffer pieno blocca la produzione. Nascosti
# per un edificio senza buffer (BuildingRules.production_output_slots <= 0).
# Voci in avanzamento automatico (2026-10-03, essiccatoio): una riga per risorsa, al posto delle sezioni della produzione
# con lavoratore — vedi _refresh_auto_progress.
@onready var auto_progress_label: Label = $AutoProgressLabel
@onready var output_buffer_caption: Label = $OutputBufferCaption
@onready var output_buffer_grid: HFlowContainer = $OutputBufferGrid
@onready var output_buffer_full_label: Label = $OutputBufferFullLabel
# Materiali consegnati (2026-09-24, richiesta utente) — contenuto di stored_resources per una
# workstation SENZA storage (storage_slot_count <= 0), dove StorageGrid resta nascosta: senza questa
# sezione il materiale consegnato per le ricette non compariva da nessuna parte. Distinta dal buffer
# di uscita (prodotti) sopra. Vedi _refresh_delivered_materials.
@onready var delivered_materials_caption: Label = $DeliveredMaterialsCaption
@onready var delivered_materials_grid: HFlowContainer = $DeliveredMaterialsGrid
# Produzioni sospese (2026-09-24, richiesta utente) — record presenti su production_progress senza
# nessuna Produce Task che ci lavori: "Produzione sospesa: X, N% completata", una riga per ricetta.
@onready var suspended_production_label: Label = $SuspendedProductionLabel
# Sezione Produzione (2026-09-27, richiesta utente — riorganizzazione del pannello delle workstation): separatore,
# titolo, griglia delle ricette (4 per riga) con la spunta "Consegna al magazzino", poi lo stato della produzione in
# corso ("In produzione:" con icone, quantità e X di annullo; lavoratore assegnato; cosa serve ancora, combustibile
# compreso). Tutto nascosto per un edificio che non è una workstation completa.
@onready var production_separator: HSeparator = $ProductionSeparator
@onready var production_recipes_caption: Label = $ProductionRecipesCaption
@onready var production_recipes_container: VBoxContainer = $ProductionRecipesContainer
@onready var production_status_row: HBoxContainer = $ProductionStatusRow
@onready var production_status_caption: Label = $ProductionStatusRow/ProductionStatusCaption
@onready var production_status_items: HFlowContainer = $ProductionStatusRow/ProductionStatusItems
@onready var production_cancel_button: Button = $ProductionStatusRow/ProductionCancelButton
@onready var assigned_worker_label: Label = $AssignedWorkerLabel
@onready var production_needs_caption: Label = $ProductionNeedsCaption
@onready var production_needs_grid: HFlowContainer = $ProductionNeedsGrid
# Mucchio a terra nella microcella dell'edificio (2026-09-26, ground drop — tipicamente un sentiero o un altro
# edificio MOVEMENT, dove un mucchio può stare): vedi show_ground_pile.
@onready var ground_pile_caption: Label = $GroundPileCaption
@onready var ground_pile_container: VBoxContainer = $GroundPileContainer
# Righe degli altri edifici sulla stessa microcella (show_shared_building_links), contenitore creato in _ready prima delle
# impostazioni.
var _shared_links_box: VBoxContainer
@onready var settings_separator: HSeparator = $SettingsSeparator
@onready var settings_caption: Label = $SettingsCaption
@onready var accepted_categories_caption: Label = $AcceptedCategoriesCaption
@onready var category_toggles_container: VBoxContainer = $CategoryTogglesContainer
# Riga dei comandi a icone (2026-10-03, richiesta utente — sostituisce i bottoni larghi a testo; dal 2026-10-10 in alto,
# fuori dallo scroll, vedi _mount_command_bar):
# tutte a sinistra: Migliora, Svuota tutto, un piccolo spazio fisso, Demolisci per ultimo. "Annulla cantiere" (stesso
# DemolishButton su un cantiere) e "Annulla demolizione" prendono il posto di Demolisci. Pulsanti come il 🎯 con
# un'icona disegnata (_setup_command_icon_buttons); il nome del comando è la prima riga del tooltip. Visibili solo quando hanno senso; esistenti ma non disponibili = spenti con il motivo.
@onready var command_icon_row: HBoxContainer = $CommandIconRow
@onready var upgrade_button: TooltipButton = $CommandIconRow/UpgradeButton
@onready var empty_all_button: Button = $CommandIconRow/EmptyAllButton
@onready var demolish_button: Button = $CommandIconRow/DemolishButton
@onready var cancel_demolition_button: Button = $CommandIconRow/CancelDemolitionButton
# Pulsante -> la sua BuildingCommandIcon.
var _command_icons: Dictionary = {}
# Spaziatore elastico della riga comandi (2026-10-10): separa i comandi a sinistra da Demolisci a destra.
var _command_icon_spacer: Control = null
# "Ripara" (2026-10-10, richiesta utente): creato in codice subito dopo Migliora (_build_repair_controls), stesso stile
# delle altre icone. Riga di stato "Riparazione in corso: Nome (#id)" sotto lo stato, mentre qualcuno ha la Task.
var repair_button: TooltipButton = null
# "Sgombera" (2026-10-10, richiesta utente — macerie): l'unico comando del pannello delle macerie, a sinistra, creato in
# codice come Ripara (_build_repair_controls). Su ogni altro edificio resta nascosto.
var clear_rubble_button: Button = null
# Comandi della Fossa dei rifiuti (2026-10-18), creati con gli altri in _build_repair_controls.
var empty_pit_button: Button = null
var cancel_empty_pit_button: Button = null
var waste_closed_button: Button = null
var gate_button: Button = null
var move_center_button: Button = null
var name_village_button: Button = null
var _repair_status_label: Label = null
# Riparazione ferma per materiale (2026-10-10, passo 4): riga arancione subito sotto _repair_status_label.
var _repair_wait_label: Label = null
# Effetti dello stato "Danneggiato" (2026-10-10): riga breve sotto lo stato.
var _damaged_effects_label: Label = null
# "Nome (#id)" di chi ha la Repair Task su questo edificio (in corso o in coda), da show_building.
var _repairer_names: Array[String] = []

# Edificio correntemente mostrato (2026-09-09) — MAI esistito prima come campo: show_building
# riceveva `building` solo come parametro locale, nessun consumatore ne aveva bisogno dopo il
# ritorno della funzione. I toggle categoria sotto sono l'eccezione: un CheckBox premuto dal
# player deve sapere SU QUALE Building scrivere enabled_categories, in un momento (il callback
# `toggled`) in cui `building` del parametro originale non è più in scope — stesso motivo per cui
# un riferimento va tenuto qui, non ricavato altrove (questo pannello non conosce GameScene/
# selezione, resta "muto" come dichiarato in testa al file).
var _current_building: Building = null

# Ordine in preparazione nella griglia delle ricette (2026-09-27, richiesta utente): una ricetta alla volta
# (_order_recipe, "" = nessuna) e la sua quantità (0 = nessun ordine). Tenuto qui perché la griglia si ricostruisce
# a ogni show_building, anche al refresh giornaliero. Torna a 0 cambiando edificio, dopo l'assegnazione o uscendo
# dalla scelta del lavoratore (reset_production_order).
var _order_recipe: String = ""
var _order_quantity: int = 0
var _order_quantity_building_id: int = -1
# Nomi di chi produce qui, dall'ultimo show_building: servono a ricostruire la griglia dopo un clic.
var _last_production_claimant_names: Array[String] = []
# Spunta "Consegna al magazzino" (2026-09-26): riparte dal default di UserOptions a ogni cambio di edificio, come
# la quantità; il cambio vale per gli ordini di questo pannello (stesso schema di "Ripeti" nei dialog).
var _order_deliver: bool = true
# true = alla prossima ricostruzione della griglia la spunta riparte dal valore dell'edificio (cambio d'edificio in coda).
var _order_deliver_from_building: bool = false
var _order_keep_for_building: bool = false
# Ordini in coda (2026-10-09, richiesta utente — con l'idea dell'assegnazione, set_production_queue_mode): la griglia
# non prepara più un ordine per il mirino, ma mostra l'ordine appena messo in coda da questo pannello (GameScene ne tiene
# la chiave) e le ricette restano accese anche a edificio al completo (gli ordini in più aspettano in coda).
var _production_queue_mode: bool = false
# Suggerimento "come assegnarlo" (2026-10-09, richiesta utente): sotto "Costruttore assegnato: mancante" di un cantiere
# (anche di miglioramento) e, per un edificio da demolire senza demolitore, sopra la riga dei comandi a icone (dove
# c'era il bottone "Assegna demolitore", tolto lo stesso giorno: resta il clic destro con un individuo selezionato);
# arancione come gli altri avvisi, va a capo (il pannello resta largo 300 px). Il testo dipende dall'idea
# dell'assegnazione e dallo stato del lavoro in coda, passati da GameScene prima di ogni show_building
# (set_assign_hint_state). Sparisce appena c'è un lavoratore.
var _assign_hint_label: Label = null
var _assign_hint_queue_enabled: bool = false
var _assign_hint_locked: bool = false
# Riga "Uscita piena: si fermerà dopo N" sotto le spunte dell'ordine (2026-10-08, _update_order_output_warning).
var _order_output_warning_label: Label = null
# Stesso colore dell'avviso "Prodotti finiti pieni" (OutputBufferFullLabel nella scena).
const ORDER_OUTPUT_WARNING_COLOR := Color(0.95, 0.75, 0.1, 1.0)
# Sezione "Attrezzeria" nel corpo (2026-10-04): creata in codice, sotto i prodotti finiti. Visibile su ogni edificio
# completo con l'Attrezzeria (BuildingToolkitService.has_toolkit), nessun tipo di edificio nominato.
var _toolkit_box: VBoxContainer = null
var _toolkit_caption: Label = null
var _toolkit_grid: HFlowContainer = null
# Vasi dell'Attrezzeria in una sezione loro (2026-11-15, richiesta utente): stessi pezzi, didascalia "Vasi (n/max)".
var _container_caption: Label = null
var _container_grid: HFlowContainer = null


# Elenco dei sepolti di un cumulo (2026-10-04, cumulo sepolcrale passo 3b): nel corpo del pannello, subito sotto lo stato
# — intestazione "Sepolti: N/max", poi un nome per riga con l'anno di sepoltura (Building.buried). Creato in codice;
# righe su una sola riga tagliate con i puntini (testo intero nel tooltip): il pannello non si allarga mai.
const BURIED_FONT_SIZE: int = 10
const BURIED_ROW_INDENT: int = 8
# Stadi del prato nella riga dei lotti, per CultivationService.MeadowLook (MOWN, GROWING, READY, WINTER).
const MEADOW_LOOK_KEYS: Array[String] = ["building_meadow_mown", "building_meadow_growing", "building_meadow_ready",
	"building_meadow_winter"]
var _buried_box: VBoxContainer = null
# Animali tenuti (2026-11-12, tettoia delle gabbie): specie scelta e elenco, sotto i sepolti.
var _kept_box: VBoxContainer = null

# Sacralità (2026-10-04, richiesta utente): punti di influenza religiosa nel corpo del pannello, sotto lo stato e sopra
# l'elenco dei sepolti, per gli edifici completi con raggio religioso — "Sacralità: 20 / 100" (punti e soglia
# successiva), una barra sottile dalla soglia precedente alla successiva, "Raggio: 5 (+0)" (base più bonus delle soglie).
# Oltre l'ultima soglia: solo il valore, senza barra. Il tooltip dell'icona dell'influenza religiosa resta com'è.
# Dal 2026-10-17 (richiesta utente) un blocco per ogni tipo d'influenza con raggio di base: Autorità (politica),
# Tradizione (cultura), Sacralità (religione), nello stesso stile; _sacredness_box li contiene tutti.
const SACREDNESS_BAR_HEIGHT: float = 4.0
const INFLUENCE_POINT_KEYS := {
	InfluenceService.InfluenceType.POLITICAL: "building_authority",
	InfluenceService.InfluenceType.CULTURAL: "building_tradition",
	InfluenceService.InfluenceType.RELIGIOUS: "building_sacredness",
}
# Calo annuo senza guadagni, per tipo (tooltip dell'icona dell'influenza).
const INFLUENCE_NEGLECT_KEYS := {
	InfluenceService.InfluenceType.POLITICAL: "building_influence_no_meeting_tooltip",
	InfluenceService.InfluenceType.CULTURAL: "building_influence_no_lesson_tooltip",
	InfluenceService.InfluenceType.RELIGIOUS: "building_influence_no_rite_tooltip",
}
var _sacredness_box: VBoxContainer = null
# InfluenceService.InfluenceType -> {"box", "separator", "label", "bar"}. Dal 2026-10-17 una riga sola per tipo
# ("Autorità 0 / 100 · raggio 5 (+0)"), barra del colore del tipo (InfluenceFootprintOverlay.COLORS, come l'icona) e una
# riga sottile tra un tipo e l'altro.
var _influence_blocks: Dictionary = {}

# Integrità (2026-10-10, richiesta utente): solo per un edificio completo, sotto "Costruito: anno N" — "Integrità: 90%"
# e una barra con lo stile e le dimensioni di quella della costruzione, colorata per soglie (Building.DURABILITY_*_RATIO).
# Tooltip con i punti interi "54/60". Creata in codice.
const DURABILITY_FILL_COLOR_GOOD := Color(0.3, 0.68, 0.3, 1)
const DURABILITY_FILL_COLOR_DAMAGED := Color(0.85, 0.72, 0.2, 1)
const DURABILITY_FILL_COLOR_CRITICAL := Color(0.82, 0.25, 0.2, 1)
var _durability_label: Label = null
var _durability_bar_margin: MarginContainer = null
var _durability_bar: ProgressBar = null
var _durability_fill_style: StyleBoxFlat = null
# Riga "Riempimento: N / capienza" e barra della Fossa dei rifiuti (2026-10-18, richiesta utente): stessa forma della riga
# dell'Integrità, sotto i materiali per la riparazione; visibile solo per un edificio completo con
# BuildingRules.waste_capacity > 0. Riempimento color terra, rosso a fossa piena. Creata in codice.
const WASTE_FILL_COLOR := Color(0.55, 0.42, 0.28, 1)
const WASTE_FILL_COLOR_FULL := Color(0.82, 0.25, 0.2, 1)
var _waste_label: Label = null
var _waste_bar_margin: MarginContainer = null
var _waste_bar: ProgressBar = null
var _waste_fill_style: StyleBoxFlat = null
# Tettoia dell'acqua (2026-11-07): riga "Livello voluto" sotto la barra dell'acqua e tacchetta del livello sulla barra.
var _shelter_target_row: HBoxContainer = null
# Livello voluto negli edifici con le giare nell'Attrezzeria (2026-12-09, il forno): stessa riga della tettoia, in fondo
# all'Attrezzeria, sotto le giare. La chiave dell'ultima costruzione sta nel meta "key" di ciascuna riga.
var _jars_target_row: HBoxContainer = null
# Scorta di ingredienti nei vasi da semi (2026-12-11, IngredientStockService — il forno): una riga per ingrediente.
var _ingredient_stock_box: VBoxContainer = null
var _stock_jar_caption: Label = null
var _stock_jar_grid: HFlowContainer = null
var _stock_missing_jars_label: Label = null
var _ingredient_rows_box: VBoxContainer = null
# Vasi/giare dell'Attrezzeria (titolo, posti, barra e livello) in una casella sola (2026-12-09, richiesta utente): negli
# edifici con le giare dell'acqua sale in cima, sopra il Magazzino, come l'acqua della tettoia; negli altri resta in fondo
# all'Attrezzeria.
var _container_box: VBoxContainer = null
# Barra dell'acqua degli edifici con le giare (2026-12-09, come la tettoia): sotto le giare, con la tacchetta del livello.
var _jars_water_bar_margin: MarginContainer = null
var _jars_water_bar: ProgressBar = null
var _jars_target_tick: ColorRect = null
var _shelter_target_tick: ColorRect = null


func _ready() -> void:
	_assign_hint_label = Label.new()
	_assign_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_assign_hint_label.custom_minimum_size.x = 0.0
	_assign_hint_label.add_theme_font_size_override("font_size", 10)
	_assign_hint_label.add_theme_color_override("font_color", ORDER_OUTPUT_WARNING_COLOR)
	_assign_hint_label.visible = false
	add_child(_assign_hint_label)
	# Righe degli ordini (2026-10-04, ordini separati) subito sotto "In produzione:".
	_production_orders_box = VBoxContainer.new()
	_production_orders_box.add_theme_constant_override("separation", 2)
	_production_orders_box.visible = false
	add_child(_production_orders_box)
	move_child(_production_orders_box, production_status_row.get_index() + 1)
	_build_toolkit_box()
	add_child(_toolkit_box)
	# Ordine delle sezioni (2026-10-04): Magazzino -> Attrezzeria -> Produzione -> Prodotti finiti -> Impostazioni. I
	# prodotti finiti (didascalia, icone, avviso "pieni") scendono sotto la produzione, prima dei mucchi a terra.
	move_child(_toolkit_box, auto_progress_label.get_index() + 1)
	# Ognuno subito prima della didascalia dei mucchi, nell'ordine didascalia -> icone -> avviso (BUGFIX 2026-10-05: lo
	# spostamento in avanti metteva ogni nodo DOPO quello spostato prima, invertendo l'ordine — le icone finivano sopra
	# la didascalia). move_child lascia il nodo esattamente all'indice dato: se il nodo sta prima della didascalia dei
	# mucchi, quell'indice va preso di uno più piccolo per finirle davanti.
	for output_node in [output_buffer_caption, output_buffer_grid, output_buffer_full_label]:
		var target_index := ground_pile_caption.get_index()
		if output_node.get_index() < target_index:
			target_index -= 1
		move_child(output_node, target_index)
	_build_sacredness_box()
	add_child(_sacredness_box)
	move_child(_sacredness_box, $StatusRow.get_index() + 1)
	_buried_box = VBoxContainer.new()
	_buried_box.add_theme_constant_override("separation", 0)
	add_child(_buried_box)
	move_child(_buried_box, _sacredness_box.get_index() + 1)
	_kept_box = VBoxContainer.new()
	_kept_box.add_theme_constant_override("separation", 0)
	add_child(_kept_box)
	move_child(_kept_box, _buried_box.get_index() + 1)
	# In fondo ai dati dell'edificio, subito prima delle impostazioni (2026-10-25, richiesta utente).
	_shared_links_box = VBoxContainer.new()
	_shared_links_box.add_theme_constant_override("separation", 0)
	add_child(_shared_links_box)
	move_child(_shared_links_box, settings_separator.get_index())
	_build_durability_rows()
	_build_repair_materials_rows()
	# Animali tenuti (2026-11-14, richiesta utente): sotto i dati dell'edificio (stato, costruito, integrità e riparazione).
	move_child(_kept_box, _repair_materials_grid.get_index() + 1)
	_build_waste_rows()
	clear()
	residents_caption.text = tr("building_residents_caption")
	storage_caption.text = tr("building_storage_caption")
	settings_caption.text = tr("building_settings_caption")
	accepted_categories_caption.text = tr("building_settings_accepted_categories_caption")
	# BUGFIX (2026-09-11, richiesta utente) — il bottone esisteva già (testo/visibilità gestiti da
	# _refresh_settings_section) ma non era MAI stato collegato a nulla: un puro decoro che non
	# faceva niente alla pressione. `_current_building` letto FRESCO dentro la lambda (non bindato
	# ora, che sarebbe sempre null: questo _ready() gira una volta sola all'avvio della scena, ben
	# prima che qualunque edificio venga selezionato) — stesso principio di VegetationInfoPanel.
	# cut_requested, un solo collegamento in _ready() che resta valido per tutta la vita del
	# pannello, indipendentemente da quale edificio sia mostrato in un dato momento.
	empty_all_button.pressed.connect(func(): empty_all_requested.emit(_current_building))
	cancel_work_button.tooltip_text = TooltipText.wrap(tr("building_cancel_work_tooltip"))
	cancel_work_button.pressed.connect(func(): work_cancel_requested.emit(_current_building))
	# X della produzione in corso (2026-09-27): stessa azione di annullamento della X accanto allo stato.
	production_cancel_button.tooltip_text = TooltipText.wrap(tr("building_cancel_work_tooltip"))
	production_cancel_button.pressed.connect(func(): work_cancel_requested.emit(_current_building))
	production_separator.visible = false
	_build_influence_buttons()
	# Il gruppo vive fuori dal pannello (intestazione della scheda): si nasconde con lui, e l'anteprima finisce.
	visibility_changed.connect(_on_visibility_changed_for_influence)
	_build_info_button()
	demolish_button.pressed.connect(func(): demolish_requested.emit(_current_building))
	upgrade_button.pressed.connect(func(): upgrade_requested.emit(_current_building))
	cancel_demolition_button.pressed.connect(func(): demolition_cancel_requested.emit(_current_building))
	_build_repair_controls()
	_setup_command_icon_buttons()
	visibility_changed.connect(_update_command_bar_visibility)
	# Dopo l'ingresso in scena: il genitore dello scroll può essere ancora occupato a sistemare i propri figli.
	_mount_command_bar.call_deferred()


# residents_display_data (2026-09-12, richiesta utente — griglia residenti): Array di Dictionary
# {"id","name","age","sex","is_child"}, GIÀ RISOLTI dal chiamante (GameScene._resolve_building_
# residents_display_data) — questo pannello resta "muto" su human_individuals/game_data/
# HumanCalculator, stesso principio dichiarato in testa al file. Default [] così ogni chiamante che
# non lo passa ancora (nessuno oggi, ma comportamento difensivo) mostra semplicemente una griglia
# residenti vuota invece di un errore.
# production_claimant_names (2026-09-24, richiesta utente — blocco ricette): "Nome (#id)" di chi ha
# una Produce Task su questo edificio (attiva o in coda, anche se non ancora arrivato), risolti da
# GameScene._resolve_production_claimant_names. Non vuoto = edificio già impegnato: ricette spente.
#
# production_orders (2026-10-04, ordini separati — prima production_claimed_recipes): una voce per ordine
# dell'edificio, {"key", "recipe", "units", "percent", "worker_name" ("" = nessuno)}, da
# GameScene._resolve_production_orders. production_claimant_names ha un nome per ogni ordine con un lavoratore.
# Storico, production_claimed_recipes (2026-09-24, richiesta utente — produzioni sospese): ricette con almeno
# una Produce Task che ci lavora (GameScene._resolve_production_claimed_recipes). Un record di
# production_progress la cui ricetta non è qui è SOSPESO: il pannello lo segnala come tale e non ne
# mostra il fabbisogno di materiale/combustibile come se qualcuno ci stesse lavorando.
# demolisher_names (2026-09-27): "Nome (#id)" di chi ha la Demolish Task su questo edificio (in corso o in coda) —
# vuoto su un edificio "da demolire" = suggerimento "come assegnarla" (dal 2026-10-09, prima il bottone "Assegna
# demolitore").
# repairer_names (2026-10-10): stesso formato per la Repair Task — riga "Riparazione in corso" e "Ripara" spento.
# gate_worker_names (2026-12-12): stesso formato, chi va ad aprire/chiudere il cancello — "In apertura/In chiusura (nomi)".
func show_building(building: Building, residents_display_data: Array[Dictionary] = [], assigned_builder_names: Array[String] = [], production_claimant_names: Array[String] = [], production_orders: Array[Dictionary] = [], production_tool_wait_lines: Array[String] = [], demolisher_names: Array[String] = [], repairer_names: Array[String] = [], gate_worker_names: Array[String] = []) -> void:
	visible = true
	_current_building = building
	_repairer_names = repairer_names
	# Ordini separati (2026-10-04): ricette degli ordini con un lavoratore (fabbisogno "Materiali per la produzione") e
	# produzioni sospese dagli ordini annullati (Building.production_suspended).
	var working_recipes: Array[String] = []
	for order in production_orders:
		if String(order["worker_name"]) != "" and not working_recipes.has(String(order["recipe"])):
			working_recipes.append(String(order["recipe"]))
	var suspended_recipes: Array[String] = []
	for suspended_name in building.production_suspended.keys():
		suspended_recipes.append(String(suspended_name))
	# "Da demolire" (2026-09-27, Building.is_marked_for_demolition) prima di completo/in costruzione.
	var status_key: String = "building_status_complete" if building.is_complete else "building_status_under_construction"
	# Danneggiato (2026-10-10, Building.is_damaged): al posto di "Completo".
	if building.is_damaged():
		status_key = "building_status_damaged"
	# Demolizione iniziata (2026-09-27, richiesta utente): "In demolizione" in arancio, non più annullabile.
	var demolition_started: bool = building.is_marked_for_demolition and float(building.construction_progress.get(DemolishAction.LABOR_KEY, 0.0)) > 0.0
	if building.is_marked_for_demolition:
		status_key = "building_status_demolition_in_progress" if demolition_started else "building_status_marked_for_demolition"
	# Macerie (2026-10-10): "Crollato", poi "Da sgomberare" / "Sgombero in corso" al posto delle voci della demolizione.
	if building.is_rubble():
		status_key = "building_status_collapsed"
		if building.is_marked_for_demolition:
			status_key = "building_status_rubble_clearing" if demolition_started else "building_status_rubble_marked"
	var status_text: String = tr(status_key)
	# Miglioramento in corso (2026-10-03, richiesta utente): "da <partenza> a <destinazione>" al posto di "in costruzione".
	var upgrade_from_rules := BuildingUpgradeService.get_upgrade_from_rules(building)
	if upgrade_from_rules != null and not building.is_marked_for_demolition:
		status_text = tr("building_status_upgrade_in_progress").format({
			"from": tr(upgrade_from_rules.building_name),
			"to": tr(building.rules.building_name) if building.rules != null else building.building_type_name,
		})
	# Cancello (2026-12-12, richiesta utente): sulla stessa riga "Aperto"/"Chiuso", oppure "In apertura"/"In chiusura" con
	# chi ci sta andando (o "in attesa" se nessuno ancora). Sfondato: resta "Danneggiato".
	if GateService.is_usable(building) and not building.is_marked_for_demolition:
		var gate_text: String
		if building.gate_toggle_requested:
			gate_text = tr("building_gate_closing" if building.gate_open else "building_gate_opening").format({
				"who": ", ".join(gate_worker_names) if not gate_worker_names.is_empty() else tr("building_gate_waiting")})
		else:
			gate_text = tr("building_gate_state_open" if building.gate_open else "building_gate_state_closed")
		status_text += " · " + gate_text
	status_label.text = tr("building_status_label").format({"status": status_text})
	village_center_label.text = tr("building_selection_village_center")
	village_center_label.visible = VillageService.find_village_by_center(GameSettings.active_human_folk, building.id) != null
	if demolition_started:
		status_label.add_theme_color_override("font_color", DEMOLITION_IN_PROGRESS_STATUS_COLOR)
	else:
		status_label.remove_theme_color_override("font_color")
	_refresh_influence_buttons(building)
	_refresh_sacredness(building)
	_refresh_buried_list(building)
	_refresh_kept_animals(building)
	_refresh_crop(building)
	_refresh_info(building)
	_refresh_command_icon_row(building, demolition_started)
	# Riparazione richiesta e non ancora assegnata (2026-10-10, coda dei lavori): "Riparazione in attesa di assegnazione".
	var repair_waiting: bool = repairer_names.is_empty() and building.repair_requested
	# Escluso dalla riparazione automatica (2026-10-10, X del cassetto): riga breve, solo se non c'è altro da dire.
	var repair_excluded: bool = repairer_names.is_empty() and not building.repair_requested and building.repair_auto_excluded
	_repair_status_label.visible = (not repairer_names.is_empty() or repair_waiting or repair_excluded) and building.is_complete
	if _repair_status_label.visible:
		if repair_excluded:
			_repair_status_label.text = tr("building_repair_auto_excluded_label")
		else:
			_repair_status_label.text = tr("building_repair_waiting_label") if repair_waiting else tr("building_repair_in_progress_label").format({"names": ", ".join(repairer_names)})
	_damaged_effects_label.visible = building.is_damaged()
	# Riparazione ferma per materiale (2026-10-10, passo 4): riga arancione sotto lo stato della riparazione.
	var repair_missing := RepairAction.get_supply_missing(building) if building.repair_awaiting_material and not repairer_names.is_empty() else {}
	_repair_wait_label.visible = not repair_missing.is_empty()
	if _repair_wait_label.visible:
		var material_names: Array[String] = []
		for material_name in repair_missing.keys():
			material_names.append(IconRegistry.get_resource_display_name(String(material_name)).to_lower())
		_repair_wait_label.text = tr("building_repair_waiting_material_label").format({"materials": ", ".join(material_names)})
	_refresh_construction_progress(building)
	# "In attesa di materiale" (2026-09-14, richiesta utente — segnalazione player per un cantiere
	# bloccato per mancanza di materiale) — SOLO visibile/valorizzata mentre building.is_awaiting_
	# material resta true (HumanIndividualActionService._resolve_material_shortage gestisce la
	# transizione, questo pannello resta "muto": legge, non decide). Sparisce da sé al prossimo
	# show_building() successivo alla risoluzione (bonus/deposito manuale sufficiente).
	#
	# Solo per la fase setup_site (o is_awaiting_material rimasto true in una transizione limite): in fase "build" la
	# riga "Per completare la costruzione servono:" è stata tolta (2026-10-02, richiesta utente) — ripeteva gli stessi
	# dati (required_materials - stored_resources) della riga "Materiale (consegnato/richiesto):", vedi
	# _refresh_delivered_materials.
	var is_build_phase: bool = _resolve_active_construction_phase(building) == "build"
	# Solo per un cantiere (2026-09-29): una workstation completa può essere "in attesa" per la produzione (rifornimento
	# automatico, ProduceAction) — il suo fabbisogno è già nella sezione Produzione, non nelle righe del cantiere.
	var show_site_awaiting: bool = building.is_awaiting_material and not building.is_complete
	awaiting_material_label.visible = show_site_awaiting and not is_build_phase
	# Produzione in attesa di materiale (2026-09-23, richiesta utente — Produce Task): su un edificio
	# completo con una produzione in corso (Building.production_progress) a cui mancano input, stessa
	# caption+griglia di chip della fase build, con una caption dedicata. Letto da ProductionService,
	# nessun flag su Building: "in attesa" = produzione registrata e input mancanti. Solo le ricette
	# con una Task che ci lavora (2026-09-24): quelle sospese hanno la propria riga sotto.
	# Il fabbisogno della produzione in corso è nella sezione Produzione dal 2026-09-27 (_refresh_production_status).
	_refresh_suspended_production(building, suspended_recipes)
	if show_site_awaiting and not is_build_phase:
		var shortage := _resolve_setup_site_material_shortage(building)
		awaiting_material_label.text = tr("building_awaiting_material_label").format({
			"quantity": shortage["quantity"],
			"material": shortage["material_display_name"],
		})

	# Costruttore assegnato (2026-09-18, richiesta utente — "durante la fase di costruzione... puoi
	# indicare costruttore assegnato: con il nome? e se non c'è scrivere che è mancante") — visibile
	# in TUTTE le fasi di lavorazione attiva (setup_site/clear_site/build), stesso gate di
	# construction_phase_label/construction_progress_bar_margin sopra (_resolve_active_construction_
	# phase != ""), nascosto per un edificio completo. assigned_builder_names arriva già risolto da
	# GameScene._resolve_assigned_builder_names (pannello "muto", stesso principio di
	# residents_display_data): current_task ATTIVA o SOSPESA in task_queue, può contenere più di un
	# nome (BuildingRules.max_builders). Array vuoto -> messaggio "mancante" invece di una riga vuota.
	var is_under_construction: bool = _resolve_active_construction_phase(building) != ""
	assigned_builder_label.visible = is_under_construction
	if is_under_construction:
		assigned_builder_label.text = (
			tr("building_assigned_builder_label").format({"names": ", ".join(assigned_builder_names)})
			if not assigned_builder_names.is_empty()
			else tr("building_assigned_builder_missing")
		)
	# Suggerimento "come assegnarlo" (2026-10-09): cantiere senza costruttore sotto "Costruttore assegnato: mancante";
	# edificio da demolire senza demolitore sopra la riga dei comandi a icone.
	var hint_key := ""
	if building.is_marked_for_demolition:
		if demolisher_names.is_empty():
			# Macerie (2026-10-10): il suggerimento parla di sgombero.
			hint_key = "rubble" if building.is_rubble() else "demolition"
	# Svuotamento di una Fossa (2026-10-18): stesso suggerimento finché nessuno ci lavora.
	elif building.waste_emptying and demolisher_names.is_empty():
		hint_key = "empty_pit"
	elif is_under_construction and assigned_builder_names.is_empty():
		hint_key = "site"
	_assign_hint_label.visible = hint_key != ""
	if hint_key != "":
		var state := "locked" if _assign_hint_queue_enabled and _assign_hint_locked else ("queued" if _assign_hint_queue_enabled else "manual")
		_assign_hint_label.text = tr("building_assign_hint_%s_%s" % [hint_key, state])
		if hint_key == "site":
			move_child(_assign_hint_label, assigned_builder_label.get_index() + 1)
		else:
			# Dal 2026-10-10 la riga dei comandi è in alto, fuori dal pannello: il suggerimento va subito sotto lo stato.
			move_child(_assign_hint_label, $StatusRow.get_index() + 1)
	# Workstation completa (2026-09-24; dal 2026-09-27 nella sezione Produzione): "In produzione:" con la X di annullo,
	# lavoratore assegnato, attesa attrezzi e cosa serve ancora — vedi _refresh_production_status.
	# Postazione che lavora da sola (2026-10-03, ProductionService.has_only_auto_progress_recipes — l'essiccatoio): niente
	# "In produzione", lavoratore assegnato e materiali dell'ordine, al loro posto le voci in avanzamento.
	var is_auto_only: bool = ProductionService.has_only_auto_progress_recipes(building)
	var is_active_workstation: bool = building.is_complete and building.rules != null and building.rules.is_workstation and not is_auto_only
	# X di annullo accanto allo stato (2026-09-26): dal 2026-09-27 solo per i costruttori di un cantiere; la produzione
	# ha la propria X nella riga "In produzione:". Con "mancante" resta nascosta: nessuna Task da annullare.
	# Tolta dal 2026-10-03 (richiesta utente): sul cantiere c'erano due croci, questa e "Annulla cantiere" nella riga dei
	# comandi. Il nodo resta, sempre nascosto.
	cancel_work_button.visible = false
	tool_wait_label.visible = is_active_workstation and not production_tool_wait_lines.is_empty()
	tool_wait_label.text = "\n".join(production_tool_wait_lines) if tool_wait_label.visible else ""
	_refresh_production_status(building, is_active_workstation, production_orders, working_recipes)

	# Terza riga dell'intestazione (2026-09-27): "Costruito anno X". "Non ancora costruito" SOLO per
	# un edificio non completo; completo ma senza anno registrato (built_year < 0, es. salvataggio vecchio) -> "anno non
	# noto", mai la contraddizione con "Stato: Completo".
	var built_text: String
	if building.built_year >= 0:
		built_text = tr("building_built_year_label").format({"year": building.built_year})
	elif building.is_complete:
		built_text = tr("building_built_year_unknown")
	else:
		built_text = tr("building_not_yet_built")
	# Macerie (2026-10-10): "Crollo di <edificio>" al posto dell'anno di costruzione.
	if building.is_rubble():
		# Origine (2026-10-18): crollo, demolizione, ceppi del cantiere o detriti abbandonati.
		built_text = building.get_rubble_origin_text()
		# Detriti ancora da portare alla Fossa dei rifiuti (2026-10-18).
		built_text += "\n" + tr("building_rubble_debris_label").format({"debris": WasteDisposalService.get_debris(building)})
	# Dal 2026-10-10 l'Integrità non è più su questa riga: ha la propria riga con barra sotto (_refresh_durability).
	built_year_label.text = built_text
	_refresh_durability(building)
	_refresh_waste(building)

	_refresh_influence_received(building)
	_refresh_residents_grid(building, residents_display_data)
	_refresh_storage_grid(building)
	_refresh_auto_progress(building, building.is_complete and is_auto_only)
	_refresh_output_buffer(building)
	_refresh_toolkit(building)
	_refresh_delivered_materials(building)
	_refresh_repair_materials(building)
	_refresh_production_recipes(building, production_claimant_names)
	_refresh_rite_section(building)
	_refresh_chief_calendar_section(building)
	_refresh_settings_section(building)


# Riga dei comandi a icone (2026-10-03, richiesta utente): stato di ogni icona e visibilità della riga (nascosta se
# nessuna icona è visibile).
func _refresh_command_icon_row(building: Building, demolition_started: bool) -> void:
	_refresh_upgrade_button(building)
	_refresh_empty_all_button(building)
	# Demolisci / Annulla cantiere (2026-09-27: su un cantiere la conferma annulla il cantiere): stesso bottone, icona
	# e tooltip diversi. Nascosto per un edificio "da demolire", dove al suo posto c'è Annulla demolizione.
	# Macerie (2026-10-10): niente Demolisci, al suo posto "Sgombera" a sinistra.
	# Mai demolibile (2026-12-13, Roccia dipinta): finito, niente Demolisci (il cantiere si annulla).
	demolish_button.visible = not building.is_marked_for_demolition and not building.is_rubble() \
		and BuildingLifecycleService.is_demolishable(building)
	clear_rubble_button.visible = building.is_rubble() and not building.is_marked_for_demolition
	# Fossa dei rifiuti (2026-10-18): sgomberare = portare i detriti alla Fossa a viaggi; serve una Fossa con posto.
	var rubble_tooltip := "%s\n%s" % [tr("building_clear_rubble_button"), tr("building_command_clear_rubble_waste").format({
		"debris": WasteDisposalService.get_debris(building),
	})]
	if clear_rubble_button.visible:
		var has_pit := WasteDisposalService.find_pit_for_debris(GameSettings.active_world, building) != null
		clear_rubble_button.disabled = not has_pit
		if not has_pit:
			rubble_tooltip += "\n" + tr("building_command_clear_rubble_no_pit")
	clear_rubble_button.tooltip_text = TooltipText.wrap(rubble_tooltip)
	demolish_button.disabled = false
	if building.is_complete:
		(_command_icons[demolish_button] as BuildingCommandIcon).kind = BuildingCommandIcon.KIND_DEMOLISH
		demolish_button.tooltip_text = TooltipText.wrap("%s\n%s" % [tr("building_demolish_button"), tr("building_command_demolish_detail")])
		# Fossa dei rifiuti con dei rifiuti (2026-10-18): Demolisci disabilitato.
		if WasteDisposalService.blocks_demolition(building):
			demolish_button.disabled = true
			demolish_button.tooltip_text = TooltipText.wrap("%s\n%s" % [tr("building_demolish_button"), tr("building_command_demolish_waste_pit_not_empty")])
	else:
		var is_upgrade_site := BuildingUpgradeService.is_upgrade_site(building)
		(_command_icons[demolish_button] as BuildingCommandIcon).kind = BuildingCommandIcon.KIND_CANCEL_UPGRADE if is_upgrade_site else BuildingCommandIcon.KIND_CANCEL_SITE
		var detail_key := "building_command_cancel_upgrade_detail" if is_upgrade_site else "building_command_cancel_site_detail"
		demolish_button.tooltip_text = TooltipText.wrap("%s\n%s" % [tr("building_cancel_site_button"), tr(detail_key)])
	# Annulla demolizione: visibile per tutto il tempo in cui l'edificio è "da demolire"; spento, con il motivo, a
	# demolizione iniziata (non più annullabile).
	cancel_demolition_button.visible = building.is_marked_for_demolition
	# Macerie (2026-10-10): la pala barrata al posto della dinamite barrata.
	(_command_icons[cancel_demolition_button] as BuildingCommandIcon).kind = \
		BuildingCommandIcon.KIND_CANCEL_CLEAR_RUBBLE if building.is_rubble() else BuildingCommandIcon.KIND_CANCEL_DEMOLITION
	cancel_demolition_button.disabled = demolition_started
	cancel_demolition_button.tooltip_text = TooltipText.wrap("%s\n%s" % [
		tr("building_cancel_demolition_button"),
		tr("building_command_cancel_demolition_started") if demolition_started else tr("building_command_cancel_demolition_detail"),
	])
	# Sgombero delle macerie (2026-10-10): stesso bottone, testi dello sgombero.
	if building.is_rubble():
		cancel_demolition_button.tooltip_text = TooltipText.wrap("%s\n%s" % [
			tr("building_cancel_clear_rubble_button"),
			tr("building_command_cancel_clear_rubble_started") if demolition_started else tr("building_command_cancel_clear_rubble_detail"),
		])
	# Demolisci da solo a destra (2026-10-10): dopo lo spaziatore elastico; come "Annulla cantiere"/"Annulla miglioramento"
	# lo stesso bottone torna a sinistra con gli altri comandi.
	var spacer_index := _command_icon_spacer.get_index()
	if building.is_complete:
		command_icon_row.move_child(demolish_button, command_icon_row.get_child_count() - 1)
	elif demolish_button.get_index() > spacer_index:
		command_icon_row.move_child(demolish_button, spacer_index)
	_refresh_repair_button(building)
	_refresh_waste_pit_buttons(building)
	_refresh_gate_button(building)
	_refresh_move_center_button(building)
	_refresh_name_village_button(building)
	for button in [upgrade_button, repair_button, clear_rubble_button, empty_all_button, demolish_button, cancel_demolition_button,
			empty_pit_button, cancel_empty_pit_button, waste_closed_button, gate_button, move_center_button,
			name_village_button]:
		_style_command_icon_button(button)
	command_icon_row.visible = upgrade_button.visible or repair_button.visible or clear_rubble_button.visible or empty_all_button.visible \
		or demolish_button.visible or cancel_demolition_button.visible or empty_pit_button.visible or cancel_empty_pit_button.visible \
		or waste_closed_button.visible or gate_button.visible or move_center_button.visible or name_village_button.visible
	_update_command_bar_visibility()


# Riga dei comandi in alto (2026-10-10, richiesta utente): subito sotto la riga del nome, prima di "Stato", con una linea
# sottile sotto, sempre in quel punto. Non scorre con il contenuto: se il pannello sta dentro uno ScrollContainer (la
# scheda Selezione), la riga e la linea vanno nel genitore dello scroll, subito prima di lui (sotto l'intestazione col
# nome, che è già fuori dallo scroll); altrimenti in cima al pannello. Visibile solo col pannello visibile e almeno un
# comando visibile: niente riga vuota né linea da sola.
var _command_bar: VBoxContainer = null


func _mount_command_bar() -> void:
	if _command_bar != null:
		return
	_command_bar = VBoxContainer.new()
	_command_bar.add_theme_constant_override("separation", 2)
	_command_bar.visible = false
	command_icon_row.get_parent().remove_child(command_icon_row)
	_command_bar.add_child(command_icon_row)
	_command_bar.add_child(HSeparator.new())
	var scroll := _find_ancestor_scroll()
	if scroll != null and scroll.get_parent() != null:
		var host := scroll.get_parent()
		host.add_child(_command_bar)
		host.move_child(_command_bar, scroll.get_index())
		# Il pannello non è più il genitore della barra: se sparisce lui, sparisce anche lei.
		tree_exiting.connect(func() -> void:
			if is_instance_valid(_command_bar):
				_command_bar.queue_free()
		)
	else:
		add_child(_command_bar)
		move_child(_command_bar, 0)
	_update_command_bar_visibility()


func _find_ancestor_scroll() -> ScrollContainer:
	var node := get_parent()
	while node != null:
		if node is ScrollContainer:
			return node
		node = node.get_parent()
	return null


func _update_command_bar_visibility() -> void:
	if _command_bar != null and is_instance_valid(_command_bar):
		_command_bar.visible = visible and command_icon_row.visible


# "Ripara" e la riga di stato della riparazione (2026-10-10), creati una volta in _ready. Il pulsante sta subito dopo
# Migliora; la riga subito sotto lo stato, a capo se lunga (il pannello non si allarga).
func _build_repair_controls() -> void:
	# TooltipButton (2026-10-10, materiali della riparazione): tooltip con le icone dei materiali, come Migliora.
	repair_button = TooltipButton.new()
	repair_button.visible = false
	command_icon_row.add_child(repair_button)
	command_icon_row.move_child(repair_button, upgrade_button.get_index() + 1)
	repair_button.pressed.connect(func(): repair_requested.emit(_current_building))
	# Sgombera (2026-10-10): primo della riga, a sinistra.
	clear_rubble_button = Button.new()
	clear_rubble_button.visible = false
	command_icon_row.add_child(clear_rubble_button)
	command_icon_row.move_child(clear_rubble_button, 0)
	clear_rubble_button.pressed.connect(func(): clear_rubble_requested.emit(_current_building))
	# Fossa dei rifiuti (2026-10-18): a sinistra, dopo Sgombera.
	empty_pit_button = Button.new()
	cancel_empty_pit_button = Button.new()
	waste_closed_button = Button.new()
	for pit_button in [empty_pit_button, cancel_empty_pit_button, waste_closed_button]:
		pit_button.visible = false
		command_icon_row.add_child(pit_button)
		command_icon_row.move_child(pit_button, clear_rubble_button.get_index() + 1)
	empty_pit_button.pressed.connect(func(): empty_pit_requested.emit(_current_building))
	cancel_empty_pit_button.pressed.connect(func(): cancel_empty_pit_requested.emit(_current_building))
	waste_closed_button.pressed.connect(func(): waste_closed_toggle_requested.emit(_current_building))
	# Cancello (2026-10-23): a sinistra, dopo Sgombera.
	gate_button = Button.new()
	gate_button.visible = false
	command_icon_row.add_child(gate_button)
	command_icon_row.move_child(gate_button, clear_rubble_button.get_index() + 1)
	gate_button.pressed.connect(func(): gate_toggle_requested.emit(_current_building))
	# Sposta qui il centro (2026-10-26): a sinistra, dopo Sgombera.
	move_center_button = Button.new()
	move_center_button.visible = false
	command_icon_row.add_child(move_center_button)
	command_icon_row.move_child(move_center_button, clear_rubble_button.get_index() + 1)
	move_center_button.pressed.connect(func(): village_center_move_requested.emit(_current_building))
	# Dai un nome al villaggio (2026-10-26): a sinistra, dopo Sgombera.
	name_village_button = Button.new()
	name_village_button.visible = false
	command_icon_row.add_child(name_village_button)
	command_icon_row.move_child(name_village_button, clear_rubble_button.get_index() + 1)
	name_village_button.pressed.connect(func(): village_naming_requested.emit(_current_building))
	_repair_status_label = Label.new()
	_repair_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_repair_status_label.custom_minimum_size.x = 0.0
	_repair_status_label.add_theme_font_size_override("font_size", 10)
	_repair_status_label.visible = false
	add_child(_repair_status_label)
	move_child(_repair_status_label, $StatusRow.get_index() + 1)
	_damaged_effects_label = Label.new()
	_damaged_effects_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_damaged_effects_label.custom_minimum_size.x = 0.0
	_damaged_effects_label.add_theme_font_size_override("font_size", 10)
	_damaged_effects_label.add_theme_color_override("font_color", ORDER_OUTPUT_WARNING_COLOR)
	_damaged_effects_label.text = tr("building_damaged_effects_label")
	_damaged_effects_label.visible = false
	add_child(_damaged_effects_label)
	move_child(_damaged_effects_label, $StatusRow.get_index() + 1)
	_repair_wait_label = Label.new()
	_repair_wait_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_repair_wait_label.custom_minimum_size.x = 0.0
	_repair_wait_label.add_theme_font_size_override("font_size", 10)
	_repair_wait_label.add_theme_color_override("font_color", ORDER_OUTPUT_WARNING_COLOR)
	_repair_wait_label.visible = false
	add_child(_repair_wait_label)
	move_child(_repair_wait_label, _repair_status_label.get_index() + 1)


# Ripara (2026-10-10, richiesta utente): visibile su un edificio completo con Integrità; acceso solo se non è "da
# demolire", nessuno lo sta già riparando e l'Integrità è sotto Building.DURABILITY_REPAIRABLE_RATIO. Tooltip: il
# comando e il lavoro che serve ora (intero), o il motivo per cui è spento.
func _refresh_repair_button(building: Building) -> void:
	repair_button.visible = building.is_complete and building.rules != null and building.rules.max_durability > 0
	if not repair_button.visible:
		return
	var ratio: float = building.current_durability / float(building.rules.max_durability)
	var reason := ""
	if building.is_marked_for_demolition:
		reason = tr("building_command_repair_marked_for_demolition")
	elif not _repairer_names.is_empty():
		reason = tr("building_command_repair_in_progress")
	elif building.repair_requested:
		reason = tr("building_command_repair_already_requested")
	elif ratio >= Building.DURABILITY_REPAIRABLE_RATIO:
		reason = tr("building_command_repair_threshold").format({"percent": roundi(Building.DURABILITY_REPAIRABLE_RATIO * 100.0)})
	repair_button.disabled = reason != ""
	var detail := reason if reason != "" else tr("building_command_repair_labor").format({"labor": ceili(RepairAction.get_labor_to_full(building))})
	repair_button.tooltip_text = TooltipText.wrap("%s\n%s" % [tr("building_repair_button"), detail])
	# Acceso (2026-10-10): tooltip con i materiali che servirebbero adesso (icone come nei tooltip di costruzione) e il
	# lavoro; spento: il testo semplice sopra, con il motivo.
	repair_button.tooltip_builder = _repair_tooltip if reason == "" else Callable()


func _repair_tooltip(_for_text: String) -> Control:
	var building := _current_building
	if building == null:
		return null
	return BuildingCostTooltip.build(
		tr("building_repair_button"), "", RepairAction.compute_plan_materials(building), ceili(RepairAction.get_labor_to_full(building))
	)


# Svuota tutto (2026-10-03, richiesta utente — ora un'icona della riga comandi): su ogni edificio completo con uno
# storage (storage_slot_count > 0), non solo sui depositi. Spento con il motivo se non c'è nulla da svuotare (né
# magazzino né prodotti finiti: GroundPileService.drop_building_contents svuota entrambi).
func _refresh_empty_all_button(building: Building) -> void:
	# Deposito riservato agli eventi (2026-10-17, lo spiazzo): non si svuota, lo consuma solo il rito.
	empty_all_button.visible = building.rules != null and building.rules.storage_slot_count > 0 and building.is_complete \
		and not building.rules.storage_event_only
	if not empty_all_button.visible:
		return
	var has_contents := BuildingUpgradeService.has_stored_resources(building)
	for output_name in building.production_output.keys():
		if int(building.production_output[output_name]) > 0:
			has_contents = true
	empty_all_button.disabled = not has_contents
	empty_all_button.tooltip_text = TooltipText.wrap("%s\n%s" % [
		tr("building_settings_empty_all_button"),
		tr("building_command_empty_all_detail") if has_contents else tr("building_command_empty_all_nothing"),
	])


# Pulsanti della riga comandi: grandi quanto il 🎯 "centra" (misurato col tema di base), ciascuno con la sua icona
# disegnata a tutto riquadro meno COMMAND_ICON_INSET. Aspetto da tasto (2026-10-10): IconButtonStyle, stessa dimensione.
# Disposizione (2026-10-10, richiesta utente): i comandi a sinistra, attaccati (un comando nascosto non occupa posto);
# CommandIconSpacer, prima un vuoto fisso di 10 px, ora si allarga e spinge Demolisci tutto a destra
# (_refresh_command_icon_row). "Annulla demolizione" sta a sinistra, prima dello spaziatore.
func _setup_command_icon_buttons() -> void:
	_command_icon_spacer = $CommandIconRow/CommandIconSpacer
	_command_icon_spacer.custom_minimum_size = Vector2.ZERO
	_command_icon_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_command_icon_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	command_icon_row.move_child(cancel_demolition_button, _command_icon_spacer.get_index())
	var probe := Button.new()
	probe.text = COMMAND_ICON_SIZE_PROBE_TEXT
	add_child(probe)
	var button_size := probe.get_combined_minimum_size()
	remove_child(probe)
	probe.free()
	var kinds := {
		upgrade_button: BuildingCommandIcon.KIND_UPGRADE,
		repair_button: BuildingCommandIcon.KIND_REPAIR,
		clear_rubble_button: BuildingCommandIcon.KIND_CLEAR_RUBBLE,
		empty_pit_button: BuildingCommandIcon.KIND_EMPTY_PIT,
		cancel_empty_pit_button: BuildingCommandIcon.KIND_CANCEL_EMPTY_PIT,
		waste_closed_button: BuildingCommandIcon.KIND_CLOSE_PIT,
		gate_button: BuildingCommandIcon.KIND_CLOSE_GATE,
		move_center_button: BuildingCommandIcon.KIND_MOVE_VILLAGE_CENTER,
		name_village_button: BuildingCommandIcon.KIND_NAME_VILLAGE,
		empty_all_button: BuildingCommandIcon.KIND_EMPTY_ALL,
		demolish_button: BuildingCommandIcon.KIND_DEMOLISH,
		cancel_demolition_button: BuildingCommandIcon.KIND_CANCEL_DEMOLITION,
	}
	for button: Button in kinds:
		button.text = ""
		button.custom_minimum_size = button_size
		button.focus_mode = Control.FOCUS_NONE
		IconButtonStyle.apply(button)
		var icon := BuildingCommandIcon.new()
		icon.kind = kinds[button]
		button.add_child(icon)
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon.offset_left = COMMAND_ICON_INSET
		icon.offset_top = COMMAND_ICON_INSET
		icon.offset_right = -COMMAND_ICON_INSET
		icon.offset_bottom = -COMMAND_ICON_INSET
		_command_icons[button] = icon


# Comando spento: icona attenuata (fondo e bordo spenti li dà IconButtonStyle).
func _style_command_icon_button(button: Button) -> void:
	var icon: BuildingCommandIcon = _command_icons.get(button)
	if icon != null:
		icon.modulate = COMMAND_ICON_DISABLED_MODULATE if button.disabled else Color(1, 1, 1, 1)


# Bottone "Migliora in <destinazione>" (2026-10-03, richiesta utente — miglioramento passo 1): per un edificio completo,
# non "da demolire", con BuildingRules.upgrades_to. Spento con il motivo se l'idea della destinazione non è scoperta.
# Tooltip (2026-10-07, richiesta utente): stesso formato dei bottoni della barra degli edifici (BuildingCostTooltip) —
# "Migliora in <edificio>", descrizione breve della destinazione, materiali da portare (già scontati,
# BuildingUpgradeService.get_upgrade_cost), lavoro, poi l'eventuale motivo per cui è spento. Costruito al passaggio
# del mouse (_upgrade_tooltip). Capienza, conservazione, residenti e riposo non stanno più qui (blocco Info e help).
func _refresh_upgrade_button(building: Building) -> void:
	var target := BuildingUpgradeService.get_upgrade_rules(building)
	upgrade_button.visible = target != null and building.is_complete and not building.is_marked_for_demolition
	if not upgrade_button.visible:
		return
	upgrade_button.disabled = _get_upgrade_missing_idea_line(target) != ""
	# Testo semplice di riserva (e perché il tooltip compaia): il nome del comando.
	upgrade_button.tooltip_text = TooltipText.wrap(tr("building_upgrade_button").format({"building": tr(target.building_name)}))
	if not upgrade_button.tooltip_builder.is_valid():
		upgrade_button.tooltip_builder = _upgrade_tooltip


func _upgrade_tooltip(_for_text: String) -> Control:
	var building := _current_building
	var target := BuildingUpgradeService.get_upgrade_rules(building) if building != null else null
	if target == null:
		return null
	var cost := BuildingUpgradeService.get_upgrade_cost(building.rules, target)
	var extra_lines: Array[String] = []
	# Per aggiunta (2026-10-27): l'edificio resta, con i soli materiali elencati diventa la destinazione.
	if BuildingUpgradeService.is_additive(target):
		extra_lines.append(tr("building_upgrade_additive_line").format({
			"building": building.get_display_name(), "target": tr(target.building_name)
		}))
	var missing_idea_line := _get_upgrade_missing_idea_line(target)
	if missing_idea_line != "":
		extra_lines.append(missing_idea_line)
	return BuildingCostTooltip.build(
		tr("building_upgrade_button").format({"building": tr(target.building_name)}), building.rules.upgrades_to,
		cost["to_bring"], int(cost["labor"]), extra_lines
	)


# "Serve l'idea «…»" se l'idea della destinazione non è scoperta, altrimenti "".
func _get_upgrade_missing_idea_line(target: BuildingRules) -> String:
	var folk: Folk = GameSettings.active_human_folk
	if target.required_idea_id == "" or (folk != null and folk.completed_ideas.has(target.required_idea_id)):
		return ""
	var idea := IdeaCalculator.get_idea(target.required_idea_id)
	return tr("tech_tree_requires").format({"ideas": tr(idea.display_name) if idea != null else target.required_idea_id})


# Moltiplicatore di conservazione di una categoria (BuildingRules.durability_multiplier_by_category, indice = categoria);
# 1.0 se l'elenco è più corto.
func _durability_multiplier(rules: BuildingRules, category_index: int) -> float:
	if rules == null or category_index >= rules.durability_multiplier_by_category.size():
		return 1.0
	return rules.durability_multiplier_by_category[category_index]


# Un decimale, come il moltiplicatore di riposo ("1.2").
# Moltiplicatore come scarto percentuale (2026-10-04, richiesta utente — conservazione dei magazzini, riposo delle
# abitazioni, lavoro e combustibile richiesti dalle postazioni): ×1.1 -> "+10%", ×1.0 -> "—", ×0.7 -> "−30%".
func _format_percent_bonus(multiplier: float) -> String:
	var percent := roundi((multiplier - 1.0) * 100.0)
	if percent == 0:
		return "—"
	return ("+%d%%" % percent) if percent > 0 else ("−%d%%" % -percent)


# "3 Corda di fibre, 20 Pelle" in ordine di nome; "nessuno" se vuoto.
func _format_material_list(materials: Dictionary) -> String:
	if materials.is_empty():
		return tr("building_upgrade_nothing")
	var names: Array = materials.keys()
	names.sort()
	var parts: Array[String] = []
	for material_name in names:
		parts.append("%d %s" % [int(materials[material_name]), IconRegistry.get_resource_display_name(String(material_name))])
	return ", ".join(parts)


# Gruppo delle icone di influenza (2026-10-02): creato qui, aggiunto da GameScene a GameInfoTabs.header_actions.
var influence_buttons_box: HBoxContainer = null
var _influence_buttons: Dictionary = {}  # InfluenceService.InfluenceType -> Button
# Tipo in anteprima (puntatore sopra la sua icona abilitata), -1 = nessuna anteprima.
var _previewed_influence_type: int = -1


func _build_influence_buttons() -> void:
	influence_buttons_box = HBoxContainer.new()
	influence_buttons_box.add_theme_constant_override("separation", 2)
	influence_buttons_box.visible = false
	for entry in INFLUENCE_BUTTONS:
		var influence_type: int = entry["type"]
		var button := Button.new()
		# Emoji della voce del layer (MapLayerRegistry): non si può tingere, quindi il colore del cerchio va su bordo
		# e sfondo (_style_influence_button).
		button.text = String(MapLayerRegistry.get_layer(String(entry["layer_id"])).get("icon", "?"))
		button.custom_minimum_size = INFLUENCE_BUTTON_SIZE
		button.add_theme_font_size_override("font_size", 11)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(func(): influence_footprint_requested.emit(_current_building, influence_type))
		button.mouse_entered.connect(func(): _start_influence_preview(influence_type))
		button.mouse_exited.connect(_on_influence_button_mouse_exited.bind(influence_type))
		influence_buttons_box.add_child(button)
		_influence_buttons[influence_type] = button


func _start_influence_preview(influence_type: int) -> void:
	var button: Button = _influence_buttons.get(influence_type)
	if button == null or button.disabled or _current_building == null:
		return
	_previewed_influence_type = influence_type
	influence_preview_started.emit(_current_building, influence_type)


func _on_influence_button_mouse_exited(influence_type: int) -> void:
	if _previewed_influence_type == influence_type:
		_end_influence_preview()


func _end_influence_preview() -> void:
	if _previewed_influence_type < 0:
		return
	_previewed_influence_type = -1
	influence_preview_ended.emit()


func _on_visibility_changed_for_influence() -> void:
	if visible:
		return
	influence_buttons_box.visible = false
	_end_influence_preview()


func _style_influence_button(button: Button, color: Color, enabled: bool) -> void:
	var tint := color if enabled else INFLUENCE_BUTTON_DISABLED_COLOR
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(tint.r, tint.g, tint.b, 0.35 if state == "hover" else 0.2)
		style.border_color = Color(tint.r, tint.g, tint.b, 1.0 if enabled else 0.6)
		style.set_border_width_all(2)
		style.set_corner_radius_all(4)
		button.add_theme_stylebox_override(state, style)
	# Emoji in grigio e semitrasparente da disabilitata.
	button.modulate = Color(1, 1, 1, 1) if enabled else Color(0.6, 0.6, 0.6, 0.6)


# Gruppo nascosto per un edificio non completo o senza alcun raggio; altrimenti ogni icona attiva solo se l'edificio
# ha quel raggio (InfluenceService.get_effective_radius), con il raggio nel tooltip. Un'anteprima in corso finisce se
# il gruppo sparisce o la sua icona diventa disabilitata; altrimenti segue l'edificio mostrato.
func _refresh_influence_buttons(building: Building) -> void:
	if influence_buttons_box == null:
		return
	influence_buttons_box.visible = building.is_complete and InfluenceService.has_any_influence(building)
	for entry in INFLUENCE_BUTTONS:
		var influence_type: int = entry["type"]
		var button: Button = _influence_buttons[influence_type]
		var radius := InfluenceService.get_effective_radius(building, influence_type)
		button.disabled = radius <= 0
		button.tooltip_text = TooltipText.wrap(_influence_tooltip(building, entry, radius))
		_style_influence_button(button, InfluenceFootprintOverlay.COLORS.get(influence_type, Color.WHITE), radius > 0)
	if _previewed_influence_type >= 0:
		var previewed_button: Button = _influence_buttons[_previewed_influence_type]
		if not influence_buttons_box.visible or previewed_button.disabled:
			_end_influence_preview()
		else:
			influence_preview_started.emit(building, _previewed_influence_type)


# Tooltip di un'icona di influenza. Politica e cultura: solo il raggio. Religiosa (2026-10-03, punti e soglie): raggio,
# punti (parte intera) e prossima soglia, solo i punti oltre l'ultima soglia; più la perdita annua se da almeno un
# anno non si celebra un rito (InfluenceService.has_neglected_rites).
func _influence_tooltip(building: Building, entry: Dictionary, radius: int) -> String:
	if radius <= 0:
		return tr(String(entry["none_key"]))
	var influence_type: int = entry["type"]
	# Disagio (2026-10-18): solo il raggio (nessun punto).
	if influence_type == InfluenceService.InfluenceType.DISCOMFORT:
		return tr(String(entry["tooltip_key"])).format({"radius": radius})
	# Nessun rito può farla crescere (2026-12-12): solo il raggio, come la riga del pannello.
	if not RiteService.can_grow_coverage(building.building_type_name, influence_type):
		return tr(String(INFLUENCE_POINT_KEYS[influence_type]) + "_fixed").format({"radius": radius})
	# Cultura e politica (2026-10-17): raggio, poi i punti (Tradizione/Autorità) e l'eventuale calo annuo.
	if influence_type != InfluenceService.InfluenceType.RELIGIOUS:
		# Copertura (2026-12-12): la riga del pannello dice già raggio e prossimo allargamento, il tooltip la ripete.
		var type_points := InfluenceService.get_effective_points(building, influence_type)
		var type_next := InfluenceService.get_next_threshold(building, influence_type, type_points)
		var points_key := String(INFLUENCE_POINT_KEYS[influence_type])
		var type_values := {
			"points": floori(type_points), "next": floori(type_next), "radius": radius,
			"bonus": radius - InfluenceService.get_base_radius(building, influence_type), "next_radius": radius + 1,
		}
		var type_at_max := type_next < 0.0 or radius >= floori(InfluenceService.get_max_radius(building, influence_type))
		var type_text := tr(points_key + ("_max" if type_at_max else "")).format(type_values)
		var type_game_data: GameData = GameSettings.active_game_data
		if type_game_data != null and InfluenceService.has_neglected_rites(building, influence_type, type_game_data.get_absolute_day()):
			type_text += "\n" + tr(String(INFLUENCE_NEGLECT_KEYS[influence_type])).format({"loss": roundi(InfluenceService.get_neglected_rites_loss(building, influence_type))})
		return type_text
	# Valori effettivi (2026-10-10): sacralità a metà su un edificio danneggiato.
	var effective_points := InfluenceService.get_effective_points(building, influence_type)
	var points := floori(effective_points)
	var next_threshold := InfluenceService.get_next_threshold(building, influence_type, effective_points)
	var text: String
	if next_threshold < 0.0 or radius >= floori(InfluenceService.get_max_radius(building, influence_type)):
		text = tr("building_influence_religious_max_tooltip").format({"radius": radius, "points": points})
	else:
		text = tr(String(entry["tooltip_key"])).format({"radius": radius, "points": points, "next": floori(next_threshold),
			"next_radius": radius + 1})
	var game_data: GameData = GameSettings.active_game_data
	if game_data != null and InfluenceService.has_neglected_rites(building, influence_type, game_data.get_absolute_day()):
		text += "\n" + tr("building_influence_no_rite_tooltip").format({"loss": roundi(InfluenceService.get_neglected_rites_loss(building, influence_type))})
	return text


# Icona ℹ delle caratteristiche dell'edificio (2026-10-04, richiesta utente — stesso schema del pannello dell'individuo):
# nell'intestazione della scheda selezione accanto alle icone di influenza e al 🎯 (GameScene aggiunge info_button_box a
# GameInfoTabs.header_actions), visibile quando lo è il pannello. Tooltip con le caratteristiche; al clic apre e chiude
# il blocco _info_block in cima al pannello, chiuso di base, che resta aperto o chiuso passando da un edificio all'altro.
# Le righe vengono dalle regole del tipo (_build_info_lines): magazzini, abitazioni, postazioni di lavoro, e per tutti
# durabilità massima e raggi di influenza di base.
#
# Impaginazione (2026-10-04, richiesta utente): riquadro con lo stesso stile dei riquadri dei parametri vitali del
# pannello dell'individuo (INFO_BOX_COLOR, angoli 4, margini 6); una voce per riga senza andare a capo (etichette che
# tagliano con i puntini, così non allargano mai il pannello; il testo intero resta nel tooltip dell'icona); la
# conservazione su un'intestazione e una riga rientrata per categoria, in percentuale (_format_percent_bonus).
const INFO_BUTTON_TEXT := "ℹ"
# Riquadro e righe dal componente comune InfoCardBlock (2026-10-05, estratto da qui, condiviso con la scheda del tipo
# dei pipottini): stesso aspetto di prima.
const INFO_TOOLTIP_INDENT := "    "
var info_button_box: HBoxContainer = null
var _info_button: Button = null
var _info_block: InfoCardBlock = null
var _info_open: bool = false


func _build_info_button() -> void:
	info_button_box = HBoxContainer.new()
	info_button_box.visible = false
	_info_button = Button.new()
	_info_button.text = INFO_BUTTON_TEXT
	_info_button.focus_mode = Control.FOCUS_NONE
	_info_button.toggle_mode = true
	_info_button.toggled.connect(_on_info_toggled)
	info_button_box.add_child(_info_button)
	_info_block = InfoCardBlock.new()
	_info_block.visible = false
	add_child(_info_block)
	move_child(_info_block, 0)
	visibility_changed.connect(func(): info_button_box.visible = visible)


func _on_info_toggled(pressed: bool) -> void:
	_info_open = pressed
	_info_block.visible = _info_open


func _refresh_info(building: Building) -> void:
	if _info_block == null:
		return
	var rows := _build_info_lines(building.rules)
	_info_button.tooltip_text = TooltipText.wrap(_info_block.set_rows(rows))
	_info_button.set_pressed_no_signal(_info_open)
	_info_block.visible = _info_open
	info_button_box.visible = visible


# Righe del blocco Info: dal tipo dell'edificio (BuildingInfoLines.build, condivisa — 2026-10-07, spostata da qui per
# usarla anche dove l'edificio non esiste in mappa). Nessuna riga dipende dall'edificio costruito.
func _build_info_lines(rules: BuildingRules) -> Array[Dictionary]:
	return BuildingInfoLines.build(rules)


func _build_sacredness_box() -> void:
	_sacredness_box = VBoxContainer.new()
	_sacredness_box.add_theme_constant_override("separation", 4)
	_sacredness_box.visible = false
	for influence_type in [InfluenceService.InfluenceType.POLITICAL, InfluenceService.InfluenceType.CULTURAL, InfluenceService.InfluenceType.RELIGIOUS]:
		var block := VBoxContainer.new()
		block.add_theme_constant_override("separation", 1)
		var separator := HSeparator.new()
		separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
		block.add_child(separator)
		var label := _build_sacredness_label()
		block.add_child(label)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, SACREDNESS_BAR_HEIGHT)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fill := StyleBoxFlat.new()
		fill.bg_color = InfluenceFootprintOverlay.COLORS.get(influence_type, Color.WHITE)
		fill.bg_color.a = 1.0
		bar.add_theme_stylebox_override("fill", fill)
		block.add_child(bar)
		_sacredness_box.add_child(block)
		_influence_blocks[influence_type] = {"box": block, "separator": separator, "label": label, "bar": bar}
	# Riga sotto l'ultimo blocco (2026-10-17, richiesta utente): divide l'influenza da "Costruito: anno N" e il resto.
	var bottom_separator := HSeparator.new()
	bottom_separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sacredness_box.add_child(bottom_separator)


func _build_sacredness_label() -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.add_theme_font_size_override("font_size", BURIED_FONT_SIZE)
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


# Riga "Integrità: N%" e barra (vedi _durability_label): stessi parametri di ConstructionPhaseLabel/
# ConstructionProgressBarMargin del .tscn (font 10, a capo, margini 4, altezza 14, sfondo e angoli della barra della
# costruzione); il riempimento è una copia dello stile della costruzione, ricolorata in _refresh_durability.
func _build_durability_rows() -> void:
	_durability_label = Label.new()
	_durability_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_durability_label.add_theme_font_size_override("font_size", 10)
	_durability_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_durability_label.visible = false
	add_child(_durability_label)
	move_child(_durability_label, built_year_label.get_index() + 1)
	_durability_bar_margin = MarginContainer.new()
	_durability_bar_margin.add_theme_constant_override("margin_left", 4)
	_durability_bar_margin.add_theme_constant_override("margin_right", 4)
	_durability_bar_margin.visible = false
	_durability_bar = ProgressBar.new()
	_durability_bar.custom_minimum_size = construction_progress_bar.custom_minimum_size
	_durability_bar.min_value = 0.0
	_durability_bar.max_value = 100.0
	_durability_bar.show_percentage = false
	_durability_bar.mouse_filter = Control.MOUSE_FILTER_PASS
	_durability_bar.add_theme_stylebox_override("background", construction_progress_bar.get_theme_stylebox("background"))
	_durability_fill_style = construction_progress_bar.get_theme_stylebox("fill").duplicate() as StyleBoxFlat
	if _durability_fill_style != null:
		_durability_bar.add_theme_stylebox_override("fill", _durability_fill_style)
	_durability_bar_margin.add_child(_durability_bar)
	add_child(_durability_bar_margin)
	move_child(_durability_bar_margin, _durability_label.get_index() + 1)


# Apri/Chiudi del cancello (2026-10-23): solo a cancello completo. L'icona mostra il comando (ante aperte = "Apri"), il
# tooltip anche lo stato attuale. Dal 2026-12-05 il pulsante dà l'ordine (qualcuno va al cancello, GateService): con
# l'ordine in attesa il pulsante lo annulla (stesso cancello con la croce rossa).
func _refresh_gate_button(building: Building) -> void:
	gate_button.visible = building.rules != null and building.rules.is_gate and building.is_complete and not building.is_demolished
	if not gate_button.visible:
		return
	var icon := _command_icons[gate_button] as BuildingCommandIcon
	# Cancello sfondato (2026-12-06): pulsante spento, il motivo nel tooltip.
	gate_button.disabled = GateService.is_broken(building)
	if gate_button.disabled:
		icon.kind = BuildingCommandIcon.KIND_CLOSE_GATE if building.gate_open else BuildingCommandIcon.KIND_OPEN_GATE
		gate_button.tooltip_text = TooltipText.wrap(tr("building_gate_broken_detail"))
		return
	if building.gate_toggle_requested:
		icon.kind = BuildingCommandIcon.KIND_CANCEL_CLOSE_GATE if building.gate_open else BuildingCommandIcon.KIND_CANCEL_OPEN_GATE
		gate_button.tooltip_text = TooltipText.wrap("%s\n%s" % [
			tr("building_cancel_close_gate_button" if building.gate_open else "building_cancel_open_gate_button"),
			tr("building_command_cancel_gate_detail"),
		])
		return
	icon.kind = BuildingCommandIcon.KIND_CLOSE_GATE if building.gate_open else BuildingCommandIcon.KIND_OPEN_GATE
	gate_button.tooltip_text = TooltipText.wrap("%s\n%s" % [
		tr("building_close_gate_button" if building.gate_open else "building_open_gate_button"),
		tr("building_command_close_gate_detail" if building.gate_open else "building_command_open_gate_detail"),
	])


# Sposta qui il centro del villaggio (2026-10-26): solo quando VillageService.get_center_move_village lo permette (candidato
# di livello superiore al centro attuale, o villaggio senza centro) e l'edificio non è "da demolire".
func _refresh_move_center_button(building: Building) -> void:
	var village := VillageService.get_center_move_village(GameSettings.active_human_folk, GameSettings.active_world, building)
	move_center_button.visible = village != null and not building.is_marked_for_demolition
	if not move_center_button.visible:
		return
	move_center_button.tooltip_text = TooltipText.wrap("%s\n%s" % [
		tr("building_move_village_center_button"),
		tr("building_command_move_village_center_detail").format({"village": village.get_display_name()}),
	])


# Dai un nome al villaggio (2026-10-26): sul centro di livello sufficiente di un villaggio ancora senza nome
# (VillageService.get_nameable_village).
func _refresh_name_village_button(building: Building) -> void:
	var village := VillageService.get_nameable_village(GameSettings.active_human_folk, GameSettings.active_world, building)
	name_village_button.visible = village != null and not building.is_marked_for_demolition
	if not name_village_button.visible:
		return
	name_village_button.tooltip_text = TooltipText.wrap("%s
%s" % [
		tr("building_name_village_button"), tr("building_command_name_village_detail"),
	])


# Comandi della Fossa dei rifiuti (2026-10-18): Svuota (con rifiuti, non in svuotamento; spento senza un'altra Fossa con
# posto), Annulla svuotamento (in svuotamento), Chiudi/Riapri ai rifiuti (non in svuotamento).
func _refresh_waste_pit_buttons(building: Building) -> void:
	var is_pit := WasteDisposalService.is_pit(building)
	empty_pit_button.visible = is_pit and not building.waste_emptying and building.waste_stored > 0
	cancel_empty_pit_button.visible = is_pit and building.waste_emptying
	waste_closed_button.visible = is_pit and not building.waste_emptying
	if not is_pit:
		return
	var can_empty := WasteDisposalService.can_start_emptying(GameSettings.active_world, building)
	empty_pit_button.disabled = not can_empty
	var empty_lines: Array[String] = [tr("building_empty_pit_button"), tr("building_command_empty_pit_detail")]
	if not can_empty:
		empty_lines.append(tr("building_command_empty_pit_no_other_pit"))
	empty_pit_button.tooltip_text = TooltipText.wrap("\n".join(empty_lines))
	cancel_empty_pit_button.tooltip_text = TooltipText.wrap("%s\n%s" % [tr("building_cancel_empty_pit_button"), tr("building_command_cancel_empty_pit_detail")])
	(_command_icons[waste_closed_button] as BuildingCommandIcon).kind = \
		BuildingCommandIcon.KIND_OPEN_PIT if building.waste_closed else BuildingCommandIcon.KIND_CLOSE_PIT
	waste_closed_button.tooltip_text = TooltipText.wrap("%s\n%s" % [
		tr("building_open_pit_button" if building.waste_closed else "building_close_pit_button"),
		tr("building_command_open_pit_detail" if building.waste_closed else "building_command_close_pit_detail"),
	])


# Riga del riempimento della Fossa dei rifiuti (vedi _waste_label): stessa costruzione di _build_durability_rows, subito
# sotto i materiali per la riparazione.
func _build_waste_rows() -> void:
	_waste_label = Label.new()
	_waste_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_waste_label.add_theme_font_size_override("font_size", 10)
	_waste_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_waste_label.visible = false
	add_child(_waste_label)
	move_child(_waste_label, _repair_materials_grid.get_index() + 1)
	_waste_bar_margin = MarginContainer.new()
	_waste_bar_margin.add_theme_constant_override("margin_left", 4)
	_waste_bar_margin.add_theme_constant_override("margin_right", 4)
	_waste_bar_margin.visible = false
	_waste_bar = ProgressBar.new()
	_waste_bar.custom_minimum_size = construction_progress_bar.custom_minimum_size
	_waste_bar.min_value = 0.0
	_waste_bar.show_percentage = false
	_waste_bar.mouse_filter = Control.MOUSE_FILTER_PASS
	_waste_bar.add_theme_stylebox_override("background", construction_progress_bar.get_theme_stylebox("background"))
	_waste_fill_style = construction_progress_bar.get_theme_stylebox("fill").duplicate() as StyleBoxFlat
	if _waste_fill_style != null:
		_waste_bar.add_theme_stylebox_override("fill", _waste_fill_style)
	_waste_bar_margin.add_child(_waste_bar)
	add_child(_waste_bar_margin)
	move_child(_waste_bar_margin, _waste_label.get_index() + 1)
	_shelter_target_tick = ColorRect.new()
	_shelter_target_tick.color = SHELTER_TARGET_TICK_COLOR
	_shelter_target_tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shelter_target_tick.anchor_top = 0.0
	_shelter_target_tick.anchor_bottom = 1.0
	_shelter_target_tick.offset_left = -1.0
	_shelter_target_tick.offset_right = 1.0
	_shelter_target_tick.visible = false
	_waste_bar.add_child(_shelter_target_tick)
	_shelter_target_row = HBoxContainer.new()
	_shelter_target_row.add_theme_constant_override("separation", 4)
	_shelter_target_row.visible = false
	add_child(_shelter_target_row)
	move_child(_shelter_target_row, _waste_bar_margin.get_index() + 1)


# Riempimento della fossa completa (cantieri: nascosto). Tooltip con lo spazio prenotato dai trasporti in viaggio.
func _refresh_waste(building: Building) -> void:
	# Tettoia dell'acqua (2026-11-06, giare): stessa riga e stessa barra, con l'acqua delle sue giare.
	if WaterJarService.is_shelter(building) and building.is_complete:
		_refresh_shelter_water(building)
		return
	_shelter_target_row.visible = false
	_shelter_target_tick.visible = false
	_shelter_target_row.set_meta("key", "")
	var capacity: int = building.rules.waste_capacity if building.rules != null else 0
	var show := building.is_complete and capacity > 0
	_waste_label.visible = show
	_waste_bar_margin.visible = show
	if not show:
		return
	_waste_label.text = tr("building_info_waste_fill").format({"stored": WasteDisposalService.get_pit_fill(building), "capacity": capacity})
	# Stato della Fossa (2026-10-18): in svuotamento (detriti ancora da portare via) o chiusa ai rifiuti.
	if building.waste_emptying:
		_waste_label.text += "\n" + tr("building_info_waste_emptying").format({"debris": WasteDisposalService.get_debris(building)})
	elif building.waste_closed:
		_waste_label.text += "\n" + tr("building_info_waste_closed")
	var reserved_text: String = tr("building_info_waste_reserved").format({"reserved": building.waste_reserved})
	_waste_label.tooltip_text = TooltipText.wrap(reserved_text)
	_waste_bar.tooltip_text = TooltipText.wrap(reserved_text)
	_waste_bar.max_value = float(capacity)
	_waste_bar.value = float(WasteDisposalService.get_pit_fill(building))
	if _waste_fill_style != null:
		_waste_fill_style.bg_color = WASTE_FILL_COLOR_FULL if building.get_waste_free_space() <= 0 else WASTE_FILL_COLOR


# Acqua della Tettoia dell'acqua (2026-11-06): totale delle giare su quello che conterrebbero tutti i posti pieni.
func _refresh_shelter_water(building: Building) -> void:
	_waste_label.visible = true
	_waste_bar_margin.visible = true
	var waters := WaterJarService.shelter_jar_waters(building)
	var water := WaterJarService.shelter_water(building)
	var capacity := WaterJarService.shelter_capacity(building) * WaterJarService.jar_water_capacity()
	_waste_label.text = tr("building_info_shelter_water").format({
		"water": water, "capacity": capacity, "jars": waters.size(), "places": WaterJarService.shelter_capacity(building),
	})
	_waste_label.tooltip_text = ""
	_waste_bar.tooltip_text = ""
	_waste_bar.max_value = float(maxi(capacity, 1))
	_waste_bar.value = float(water)
	if _waste_fill_style != null:
		_waste_fill_style.bg_color = SHELTER_WATER_COLOR
	_refresh_shelter_target(building, capacity)


const SHELTER_WATER_COLOR := Color(0.30, 0.55, 0.80, 1.0)
const SHELTER_TARGET_TICK_COLOR := Color(1.0, 0.85, 0.35, 1.0)


# Livello voluto della tettoia (2026-11-07, richiesta utente — solo col WM sbloccato): "Livello voluto: regola generale"
# con il campo compatto del WM che mostra il livello del tipo (dal 2026-12-09, GameData.stock_water_by_type); toccandolo
# la tettoia prende un valore suo (0 = esclusa dal WM) e compare ↺ per tornare alla regola generale. Sulla barra, la
# tacchetta del livello.
func _refresh_shelter_target(building: Building, capacity: int) -> void:
	var available := WaterShelterStockService.is_rule_available()
	var target := WaterShelterStockService.target_for(building, GameSettings.active_game_data)
	_shelter_target_tick.visible = available and target > 0 and capacity > 0
	if _shelter_target_tick.visible:
		var fraction := clampf(float(target) / float(capacity), 0.0, 1.0)
		_shelter_target_tick.anchor_left = fraction
		_shelter_target_tick.anchor_right = fraction
	_fill_water_target_row(_shelter_target_row, building, capacity, available)


# Livello voluto del forno e degli altri edifici con le giare nell'Attrezzeria (2026-12-09): la stessa riga, fino all'acqua
# di tutte le giare del tipo piene (le giare che mancano arrivano con «Rifornisci le Attrezzerie»).
func _refresh_jars_target(building: Building) -> void:
	# Con la scorta di ingredienti (2026-12-11, il forno) l'acqua sta nella sezione "Quantità nell'edificio".
	var show := building != null and building.is_complete and WaterJarService.has_water_jars(building) \
		and not IngredientStockService.has_stock(building)
	var available := show and WaterShelterStockService.is_rule_available()
	# Barra dell'acqua (come la tettoia): acqua delle giare presenti su quella che conterrebbero piene; tacchetta al livello.
	_jars_water_bar_margin.visible = show
	_jars_target_tick.visible = false
	if show:
		var capacity := WaterJarService.water_room(building)
		_jars_water_bar.max_value = float(maxi(capacity, 1))
		_jars_water_bar.value = float(WaterJarService.shelter_water(building))
		var target := WaterShelterStockService.target_for(building, GameSettings.active_game_data)
		_jars_target_tick.visible = available and target > 0 and capacity > 0
		if _jars_target_tick.visible:
			var fraction := clampf(float(target) / float(capacity), 0.0, 1.0)
			_jars_target_tick.anchor_left = fraction
			_jars_target_tick.anchor_right = fraction
	_fill_water_target_row(_jars_target_row, building, WaterShelterStockService.max_level_for_type(building.building_type_name) if show else 0,
		available)


# Scorta di ingredienti (2026-12-11, richiesta utente — IngredientStockService): i vasi da semi su una riga loro (titolo e
# riquadri, separati dalle giare), poi una riga per ingrediente delle ricette sbloccate: "Semola d'orzo 80/200", il livello
# in once a passi di un vaso e D (parte uguale) / ↺ (torna alla parte uguale), come "Livello voluto". Senza vasi montati,
# una riga che dice da dove arrivano. Le righe si rifanno solo quando cambiano i livelli (meta "key", per non perdere il
# fuoco del campo); i numeri delle once si aggiornano a ogni giro.
func _refresh_ingredient_stock(building: Building) -> void:
	for child in _stock_jar_grid.get_children():
		_stock_jar_grid.remove_child(child)
		child.queue_free()
	var show := building != null and building.is_complete and IngredientStockService.has_stock(building)
	var names: Array[String] = IngredientStockService.ingredients(building) if show else ([] as Array[String])
	_ingredient_stock_box.visible = show
	if not show:
		_ingredient_rows_box.set_meta("key", "")
		return
	# Vasi da semi: titolo coi conti e un riquadro per pezzo, come la riga dei contenitori.
	var container := IngredientStockService.CONTAINER
	var mounted := BuildingToolkitService.get_quantity(building, container)
	_stock_jar_caption.text = tr("toolkit_containers_caption" + StorageContainerService.text_suffix(container)).format({
		"count": mounted, "max": BuildingToolkitService.get_units_per_type(building, container),
		"stored": StorageContainerService.stored_in(building, container), "capacity": StorageContainerService.capacity_of(building, container)})
	_stock_jar_caption.tooltip_text = TooltipText.wrap(tr("toolkit_storage_tooltip" + StorageContainerService.text_suffix(container)))
	var contents := StorageContainerService.unit_contents(building, container)
	var uses_list := BuildingToolkitService.get_remaining_uses_list(building, container)
	var max_uses := ToolInstance.get_max_uses(container)
	for index in range(mounted):
		var content: Dictionary = contents[index] if index < contents.size() else {}
		var uses := int(uses_list[index]) if index < uses_list.size() else -1
		_stock_jar_grid.add_child(_build_container_unit_chip(building, container, content, uses, max_uses))
	for index in range(maxi(BuildingToolkitService.get_units_per_type(building, container) - mounted, 0)):
		_stock_jar_grid.add_child(_build_missing_container_slot(container))
	_stock_missing_jars_label.visible = mounted < BuildingToolkitService.get_units_per_type(building, container)
	_stock_missing_jars_label.text = tr("building_ingredient_stock_no_jars" if mounted == 0 else "building_ingredient_stock_few_jars")
	# Quantità nell'edificio (2026-12-11, richiesta utente): una barra per l'acqua delle giare e una per ingrediente, con
	# accanto la quantità voluta (+ / − piccoli come nel WM) e D / ↺. Tetti sui contenitori presenti.
	var water := WaterJarService.has_water_jars(building)
	var water_rule := water and WaterShelterStockService.is_rule_available()
	var general_water := WaterShelterStockService.level_for_type(building.building_type_name, GameSettings.active_game_data) if water else 0
	var parts: Array = [building.id, building.ingredient_stock_levels.hash(), mounted, names, water, water_rule,
		building.water_target_override, general_water, WaterJarService.water_room(building) if water else 0]
	var key := str(parts)
	if key != String(_ingredient_rows_box.get_meta("key", "")):
		_ingredient_rows_box.set_meta("key", key)
		_build_ingredient_rows(building, names, water, water_rule, general_water)
	for bar in _ingredient_rows_box.get_meta("bars", []):
		var resource := String((bar as ProgressBar).get_meta("resource", ""))
		var stored := 0
		var level := 0
		if resource == WaterJarService.WATER:
			stored = WaterJarService.shelter_water(building)
			level = WaterShelterStockService.target_for(building, GameSettings.active_game_data)
		else:
			stored = IngredientStockService.stored(building, resource)
			level = IngredientStockService.target_level(building, resource)
		(bar as ProgressBar).max_value = float(maxi(level, 1))
		(bar as ProgressBar).value = float(mini(stored, level)) if level > 0 else 0.0
		(bar as ProgressBar).tooltip_text = "%s: %d/%d" % [IconRegistry.get_resource_display_name(resource), stored, level]


func _build_ingredient_rows(building: Building, names: Array[String], water: bool, water_rule: bool, general_water: int) -> void:
	for child in _ingredient_rows_box.get_children():
		_ingredient_rows_box.remove_child(child)
		child.queue_free()
	var bars: Array = []
	var title := Label.new()
	title.text = tr("building_ingredient_stock_title")
	title.add_theme_font_size_override("font_size", 10)
	title.tooltip_text = TooltipText.wrap(tr("building_ingredient_stock_tooltip"))
	title.mouse_filter = Control.MOUSE_FILTER_STOP
	_ingredient_rows_box.add_child(title)
	if water:
		var override := building.water_target_override
		var on_water := func(level: int) -> void: water_target_changed.emit(building, level)
		var on_water_reset := func() -> void: water_target_changed.emit(building, -1)
		_ingredient_rows_box.add_child(_build_stock_bar_row(WaterJarService.WATER, bars,
			(override if override >= 0 else general_water) if water_rule else -1, override >= 0, 100,
			WaterJarService.water_room(building), on_water, on_water_reset,
			"building_info_shelter_target_tooltip", "building_info_shelter_target_reset", "building_info_shelter_target_default_tooltip"))
	var unit := maxi(IngredientStockService.step(), 1)
	for ingredient in names:
		var on_level := func(level: int) -> void:
			IngredientStockService.set_level(building, ingredient, level)
			_ingredient_rows_box.set_meta("key", "")
			_refresh_ingredient_stock(building)
		var on_reset := func() -> void:
			IngredientStockService.reset_level(building, ingredient)
			_ingredient_rows_box.set_meta("key", "")
			_refresh_ingredient_stock(building)
		_ingredient_rows_box.add_child(_build_stock_bar_row(ingredient, bars, IngredientStockService.planned_level(building, ingredient),
			IngredientStockService.is_manual(building, ingredient), unit, IngredientStockService.max_level_for(building, ingredient),
			on_level, on_reset, "building_ingredient_stock_row_tooltip", "building_ingredient_stock_reset_tooltip",
			"building_ingredient_stock_default_tooltip"))
	_ingredient_rows_box.set_meta("bars", bars)


# Riga della quantità nell'edificio: nome, barra (riempita da _refresh_ingredient_stock), quantità voluta col + / −
# piccoli e D / ↺. `level` < 0 = niente campo (regola non ancora sbloccata).
func _build_stock_bar_row(resource: String, bars: Array, level: int, manual: bool, step: int, max_level: int,
		on_level: Callable, on_reset: Callable, tooltip_key: String, reset_key: String, default_key: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var label := Label.new()
	label.text = IconRegistry.get_resource_display_name(resource)
	label.add_theme_font_size_override("font_size", 10)
	label.custom_minimum_size = Vector2(86.0, 0.0)
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.custom_minimum_size = Vector2(40.0, 10.0)
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	bar.add_theme_stylebox_override("background", construction_progress_bar.get_theme_stylebox("background"))
	var fill := construction_progress_bar.get_theme_stylebox("fill").duplicate() as StyleBoxFlat
	if fill != null:
		fill.bg_color = SHELTER_WATER_COLOR if resource == WaterJarService.WATER else Color(0.85, 0.72, 0.42)
		bar.add_theme_stylebox_override("fill", fill)
	bar.set_meta("resource", resource)
	bars.append(bar)
	row.add_child(bar)
	if level >= 0:
		row.add_child(WarehousePanel.build_level_field(mini(level, max_level), on_level, tooltip_key, step, 0, true,
			WarehousePanel.LEVEL_NONE_TEXT, maxi(max_level, 0)))
		var marker := Button.new()
		marker.text = "↺" if manual else "D"
		marker.focus_mode = Control.FOCUS_NONE
		marker.add_theme_font_size_override("font_size", 12)
		marker.custom_minimum_size = Vector2(22.0, 22.0)
		marker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if manual:
			marker.tooltip_text = TooltipText.wrap(tr(reset_key))
			marker.pressed.connect(on_reset)
		else:
			marker.mouse_default_cursor_shape = Control.CURSOR_ARROW
			marker.tooltip_text = TooltipText.wrap(tr(default_key))
		row.add_child(marker)
	return row


# Riga "Livello voluto" in `row` (tettoia o edificio con le giare), visibile solo con `available`. Si ricostruisce solo
# quando cambia qualcosa (meta "key"), per non perdere il fuoco del campo.
func _fill_water_target_row(row: HBoxContainer, building: Building, capacity: int, available: bool) -> void:
	row.visible = available
	if not available:
		row.set_meta("key", "")
		return
	var general := WaterShelterStockService.level_for_type(building.building_type_name, GameSettings.active_game_data)
	var override := building.water_target_override
	var key := "%d:%d:%d:%d" % [building.id, override, general, capacity]
	if key == String(row.get_meta("key", "")):
		return
	row.set_meta("key", key)
	for child in row.get_children():
		row.remove_child(child)
		child.queue_free()
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 10)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	if override < 0:
		label.text = tr("building_info_shelter_target_general")
	elif override == 0:
		label.text = tr("building_info_shelter_target_excluded")
	else:
		label.text = tr("building_info_shelter_target_own")
	label.tooltip_text = TooltipText.wrap(tr("building_info_shelter_target_tooltip"))
	row.add_child(label)
	var shown := override if override >= 0 else general
	row.add_child(WarehousePanel.build_level_field(shown, func(level: int) -> void:
		water_target_changed.emit(building, level)
	, "building_info_shelter_target_tooltip", 100, 0, true, WarehousePanel.LEVEL_NONE_TEXT, capacity))
	# Riquadro fisso in fondo (2026-11-07, come la riga delle trappole nella zona): "D" col default del villaggio, ↺ col
	# valore proprio dell'edificio (riporta al default); sempre della stessa misura, così la riga non si sposta.
	var marker := Button.new()
	marker.text = "↺" if override >= 0 else "D"
	marker.focus_mode = Control.FOCUS_NONE
	marker.add_theme_font_size_override("font_size", 12)
	marker.custom_minimum_size = Vector2(22.0, 22.0)
	marker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if override >= 0:
		marker.tooltip_text = TooltipText.wrap(tr("building_info_shelter_target_reset"))
		marker.pressed.connect(func() -> void: water_target_changed.emit(building, -1))
	else:
		marker.mouse_default_cursor_shape = Control.CURSOR_ARROW
		marker.tooltip_text = TooltipText.wrap(tr("building_info_shelter_target_default_tooltip"))
	row.add_child(marker)


# Materiali per la riparazione (2026-10-10, Building.repair_materials): didascalia e chip delle risorse presenti con la
# quantità, nello stile di "Materiali consegnati" (stessa didascalia e stessa griglia a capo, duplicate dal .tscn), subito
# sotto la barra dell'Integrità. Visibili solo con il contenitore non vuoto.
var _repair_materials_caption: Label = null
var _repair_materials_grid: HFlowContainer = null


func _build_repair_materials_rows() -> void:
	_repair_materials_caption = delivered_materials_caption.duplicate() as Label
	_repair_materials_caption.visible = false
	add_child(_repair_materials_caption)
	move_child(_repair_materials_caption, _durability_bar_margin.get_index() + 1)
	_repair_materials_grid = delivered_materials_grid.duplicate() as HFlowContainer
	_repair_materials_grid.visible = false
	add_child(_repair_materials_grid)
	move_child(_repair_materials_grid, _repair_materials_caption.get_index() + 1)


# Dal 2026-10-10 (ritocco): "portati / richiesti" per ogni risorsa del piano, come i materiali dei cantieri — portati =
# nel contenitore + già consumati dalla riparazione; richiesti = il piano (Building.repair_plan) o, se nessuno ha ancora
# cominciato, lo stesso calcolo del tooltip di "Ripara" (RepairAction.compute_plan_materials). Visibile da quando la
# riparazione è richiesta o in corso fino alla chiusura; nascosta se la riparazione non chiede materiali.
func _refresh_repair_materials(building: Building) -> void:
	for child in _repair_materials_grid.get_children():
		child.queue_free()
	var repair_active: bool = building.is_complete and (building.repair_requested or not _repairer_names.is_empty())
	var required: Dictionary = {}
	var consumed: Dictionary = {}
	if repair_active:
		if not building.repair_plan.is_empty():
			required = building.repair_plan.get(RepairAction.PLAN_MATERIALS, {})
			consumed = building.repair_plan.get(RepairAction.PLAN_CONSUMED, {})
		else:
			required = RepairAction.compute_plan_materials(building)
	_repair_materials_caption.visible = not required.is_empty()
	_repair_materials_grid.visible = not required.is_empty()
	if required.is_empty():
		return
	_repair_materials_caption.text = tr("building_repair_materials_caption")
	for resource_name in required.keys():
		var needed: int = int(required[resource_name])
		# Materiali con opzioni (2026-11-15, passo 3): anche i sostituti portati e consumati.
		var brought: int = mini(floori(float(consumed.get(resource_name, 0))
			+ MaterialOptionsService.covered(building.repair_materials, String(resource_name)) + 0.0001), needed)
		var quantity_color: Color = MATERIAL_COMPLETE_COLOR if brought >= needed else Color(1, 1, 1, 1)
		_repair_materials_grid.add_child(
			_build_missing_material_chip(String(resource_name), brought, "%d/%d" % [brought, needed], quantity_color,
				MaterialOptionsService.display_name(String(resource_name)))
		)


# Integrità dell'edificio completo (cantieri e upgrade in corso: nascosta). Percentuale per difetto, così non segna
# 100% prima di essere davvero intatto; il colore segue il numero mostrato (69,6% -> "69%", giallo).
func _refresh_durability(building: Building) -> void:
	var max_durability: int = building.rules.max_durability if building.rules != null else 0
	var show := building.is_complete and max_durability > 0
	_durability_label.visible = show
	_durability_bar_margin.visible = show
	if not show:
		return
	var ratio: float = clampf(building.current_durability / float(max_durability), 0.0, 1.0)
	var percent: int = floori(ratio * 100.0 + 0.000001)
	_durability_label.text = tr("building_integrity_percent_label").format({"percent": percent})
	# Danno del fuoco non ancora riparato (2026-12-03, richiesta utente): la riparazione rimette per primo fire_scorch,
	# quindi la scritta resta finché non è stata ripristinata tutta l'Integrità bruciata. Non durante l'incendio.
	if building.fire_scorch > 0.0 and building.fire_level <= 0.0:
		_durability_label.text += " · " + tr("building_integrity_fire_damaged")
	var points_text: String = "%d/%d" % [roundi(building.current_durability), max_durability]
	# Spiegazione (2026-12-05, richiesta utente): usura dell'edificio; sui terreni coltivati, non è la fertilità.
	points_text += "\n" + tr("building_integrity_hint")
	if CultivationService.is_cultivated(building):
		points_text += " " + tr("building_integrity_not_fertility")
	_durability_label.tooltip_text = TooltipText.wrap(points_text)
	_durability_bar.tooltip_text = TooltipText.wrap(points_text)
	_durability_bar.value = percent
	if _durability_fill_style != null:
		var fill_color := DURABILITY_FILL_COLOR_GOOD
		if percent < roundi(Building.DURABILITY_DAMAGED_RATIO * 100.0):
			fill_color = DURABILITY_FILL_COLOR_CRITICAL
		elif percent < roundi(Building.DURABILITY_REPAIRABLE_RATIO * 100.0):
			fill_color = DURABILITY_FILL_COLOR_DAMAGED
		_durability_fill_style.bg_color = fill_color


# Sacralità e raggio religioso attuali (vedi _sacredness_box): solo edifici completi con raggio religioso di base.
func _refresh_sacredness(building: Building) -> void:
	var usable := building != null and building.is_complete and not building.is_demolished
	var any_shown := false
	for influence_type in _influence_blocks.keys():
		var block: Dictionary = _influence_blocks[influence_type]
		var base := InfluenceService.get_base_radius(building, influence_type) if usable else 0
		(block["box"] as Control).visible = base > 0
		if base <= 0:
			continue
		# Gruppo delle coperture (2026-12-12): una riga sopra il primo blocco e una sotto l'ultimo, nessuna in mezzo.
		(block["separator"] as Control).visible = not any_shown
		any_shown = true
		_refresh_influence_block(building, influence_type, block, base)
	_sacredness_box.visible = any_shown


# Un blocco d'influenza: "<Punti>: N / soglia" (o solo N oltre l'ultima soglia), barra dalla soglia precedente, raggio.
func _refresh_influence_block(building: Building, influence_type: int, block: Dictionary, base: int) -> void:
	var label: Label = block["label"]
	var bar: ProgressBar = block["bar"]
	var key := String(INFLUENCE_POINT_KEYS[influence_type])
	# Valori effettivi (2026-10-10): sacralità a metà su un edificio danneggiato (i punti salvati restano interi).
	var points := InfluenceService.get_effective_points(building, influence_type)
	var next_threshold := InfluenceService.get_next_threshold(building, influence_type, points)
	var radius := InfluenceService.get_effective_radius(building, influence_type)
	var values := {"points": floori(points), "next": floori(next_threshold), "radius": radius, "bonus": radius - base,
		"next_radius": radius + 1}
	# "raggio 5 → 6 (0/100)" (2026-12-12); "(max)" anche quando restano soglie ma il raggio è già al tetto; solo
	# "raggio 5" se nessun rito di quell'edificio può far crescere la copertura (RiteService.can_grow_coverage).
	if not RiteService.can_grow_coverage(building.building_type_name, influence_type):
		label.text = tr(key + "_fixed").format(values)
		bar.visible = false
	elif next_threshold < 0.0 or radius >= floori(InfluenceService.get_max_radius(building, influence_type)):
		label.text = tr(key + "_max").format(values)
		bar.visible = false
	else:
		label.text = tr(key).format(values)
		var previous_threshold := 0.0
		for threshold in InfluenceService.get_thresholds(building):
			if threshold <= points:
				previous_threshold = threshold
		bar.visible = true
		bar.min_value = 0.0
		bar.max_value = maxf(next_threshold - previous_threshold, 0.001)
		bar.value = clampf(points - previous_threshold, 0.0, bar.max_value)
	label.tooltip_text = TooltipText.wrap(label.text)


# Elenco dei sepolti (vedi _buried_box): solo per un cumulo (BuildingRules.max_buried > 0).
func _refresh_buried_list(building: Building) -> void:
	for child in _buried_box.get_children():
		_buried_box.remove_child(child)
		child.queue_free()
	var rules: BuildingRules = building.rules if building != null else null
	_buried_box.visible = rules != null and rules.max_buried > 0
	if not _buried_box.visible:
		return
	_buried_box.add_child(_build_buried_label(
		tr("building_info_buried").format({"count": building.buried.size(), "max": rules.max_buried}), 0
	))
	for entry in building.buried:
		var buried_entry: Dictionary = entry if entry is Dictionary else {}
		_buried_box.add_child(_build_buried_label(tr("building_buried_entry").format({
			"name": String(buried_entry.get("name", "?")), "year": int(buried_entry.get("year", 0)),
		}), BURIED_ROW_INDENT))
	# Ossario (2026-11-14): solo il numero delle ossa risistemate, quando ce ne sono.
	if not building.ossuary.is_empty():
		_buried_box.add_child(_build_buried_label(tr("building_info_ossuary").format({
			"count": building.ossuary.size(), "years": BodyBurialService.OSSUARY_YEARS,
		}), 0))


# Pulsante "Addomesticazioni" sulla riga di "Costruito" (2026-11-13, richiesta utente): creato al primo uso, mettendo
# BuiltYearLabel in una riga orizzontale (dopo la costruzione del pannello, che usa ancora il suo indice per l'Integrità).
var _domestication_button: Button = null


func _ensure_domestication_button() -> void:
	if _domestication_button != null:
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var index := built_year_label.get_index()
	remove_child(built_year_label)
	row.add_child(built_year_label)
	built_year_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(row)
	move_child(row, index)
	_domestication_button = Button.new()
	_domestication_button.text = tr("building_kept_open_domestication")
	_domestication_button.focus_mode = Control.FOCUS_NONE
	_domestication_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_domestication_button.add_theme_font_size_override("font_size", BURIED_FONT_SIZE)
	_domestication_button.tooltip_text = TooltipText.wrap(tr("building_kept_open_domestication_tooltip"))
	# Bordo per sembrare un pulsante.
	for state in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.45, 0.68, 0.95, 0.35 if state == "hover" else 0.2)
		style.border_color = Color(0.45, 0.68, 0.95)
		style.set_border_width_all(1)
		style.set_corner_radius_all(4)
		style.content_margin_left = 6.0
		style.content_margin_right = 6.0
		_domestication_button.add_theme_stylebox_override(state, style)
	_domestication_button.pressed.connect(func() -> void: domestication_panel_requested.emit())
	row.add_child(_domestication_button)


# Animali tenuti (2026-11-12, tettoia delle gabbie — KeptAnimalService): "Animali: 3/20", la specie (Qualunque o una
# scelta, cambiabile solo a edificio vuoto) e una riga per animale: nome (la selvatica finché non è addomesticato), sesso,
# età. Solo per gli edifici con animal_capacity e finiti.
# Terreno coltivato (2026-11-15, passo 1 dell'orto — CultivationService): "Coltura:" col menu della specie (cambiabile
# solo a terreno vuoto) e lo stato del terreno. Usa lo stesso contenitore degli animali tenuti (mai entrambi).
func _refresh_crop(building: Building) -> void:
	var game_data: GameData = GameSettings.active_game_data
	if game_data == null or building == null or not building.is_complete or not CultivationService.is_cultivated(building):
		return
	_kept_box.visible = true
	_kept_box.add_child(HSeparator.new())
	# Riordino in sezioni (2026-12-08, richiesta utente: pannello disordinato): "Coltivazione" (coltura, terreno con la
	# stagione, fertilità) e "Regole" (automatico, cura del campo, semi da tenere), con le caselle allineate a destra.
	_kept_box.add_child(_build_crop_section_title("building_crop_section_cultivation"))
	# Prato da foraggio (2026-12-08, richiesta utente: pannello ricalcato su quello del campo): coltura fissa, niente semi,
	# fertilità né cura del campo (il fieno di un lotto è fisso, Maggese e Rizollatura lì non fanno niente). Restano una riga
	# dei lotti con gli stadi del prato, "Mietitura automatica" e l'Attrezzeria.
	var perennial_rules := DomesticPlantCalculator.get_rules(building.crop_species) if building.crop_species != "" else null
	if perennial_rules != null and CultivationService.is_perennial(perennial_rules):
		# Righe un po' distanziate (2026-12-08, richiesta utente: pannello troppo compresso).
		var meadow_box := VBoxContainer.new()
		meadow_box.add_theme_constant_override("separation", 6)
		_kept_box.add_child(meadow_box)
		_add_meadow_lots_row(game_data, building, perennial_rules, meadow_box)
		_add_crop_rules_title()
		_kept_box.add_child(_indented(_build_crop_auto_row(game_data, building, true)))
		_add_crop_worker_row(game_data, building)
		return
	var species_row := HBoxContainer.new()
	species_row.add_theme_constant_override("separation", 6)
	var title := Label.new()
	title.text = tr("building_crop_species")
	title.tooltip_text = TooltipText.wrap(tr("building_crop_species_tooltip"))
	title.mouse_filter = Control.MOUSE_FILTER_PASS
	title.add_theme_font_size_override("font_size", BURIED_FONT_SIZE)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	species_row.add_child(title)
	var picker := OptionButton.new()
	picker.focus_mode = Control.FOCUS_NONE
	picker.add_theme_font_size_override("font_size", BURIED_FONT_SIZE)
	var choices: Array[String] = [""]
	choices.append_array(CultivationService.selectable_species(game_data, building))
	if building.crop_species != "" and not choices.has(building.crop_species):
		choices.append(building.crop_species)
	for i in range(choices.size()):
		var species := choices[i]
		picker.add_item(tr("building_crop_species_none") if species == "" else CultivationService.species_display_name(game_data, species, building), i)
		if species == building.crop_species:
			picker.select(i)
	picker.disabled = not CultivationService.can_change_species(building)
	picker.tooltip_text = TooltipText.wrap(tr("building_crop_species_locked_tooltip") if picker.disabled else tr("building_crop_species_tooltip"))
	var target := building
	picker.item_selected.connect(func(index: int) -> void:
		crop_species_changed.emit(target, choices[index])
	)
	species_row.add_child(picker)
	_kept_box.add_child(_indented(species_row))
	# Stato (2026-11-15, passo 2 dei campi; righe riviste il 2026-12-05 e il 2026-12-08, richiesta utente): "Terreno: <fase>"
	# e sotto i conti (once seminate → piantine nate) e il prossimo passo con la stagione. Nel campo (più lotti) la prima
	# riga elenca le fasi presenti; conti e stagione vengono dalla fase più avanti, sommati sui suoi lotti.
	var crop_lots := CultivationService.lots(building)
	var lot: CropLot = crop_lots[0] if not crop_lots.is_empty() else CropLot.new()
	var multi := crop_lots.size() > 1
	var sown_total := lot.sown
	var sprouts_total := lot.sprouts
	var mature_total := lot.mature
	var crop_rules := DomesticPlantCalculator.get_rules(building.crop_species) if building.crop_species != "" else null
	var state := tr(CultivationService.phase_key(lot.phase))
	var detail_lines: Array[String] = []
	var counts_line := ""
	if multi:
		var counts := {"empty": 0, "sowing": 0, "sown": 0, "sprouted": 0, "ready": 0}
		for each in crop_lots:
			if each.phase > lot.phase:
				lot = each
			match each.phase:
				CultivationService.Phase.SOWN:
					counts["sown"] += 1
				CultivationService.Phase.SPROUTED:
					counts["sprouted"] += 1
				CultivationService.Phase.READY:
					counts["ready"] += 1
				_:
					counts["sowing" if each.seeds > 0 else "empty"] += 1
		sown_total = 0
		sprouts_total = 0
		mature_total = 0
		for each in crop_lots:
			if each.phase == lot.phase:
				sown_total += each.sown
				sprouts_total += each.sprouts
				mature_total += each.mature
		var parts: Array[String] = [tr("building_crop_lots_total").format({"total": crop_lots.size()})]
		for phase_name in ["ready", "sprouted", "sown", "sowing", "empty"]:
			if int(counts[phase_name]) > 0:
				parts.append(tr("building_crop_lots_" + phase_name).format({"count": counts[phase_name]}))
		state = " · ".join(parts)
	if crop_rules != null and not CultivationService.is_perennial(crop_rules):
		match lot.phase:
			CultivationService.Phase.EMPTY:
				if lot.seeds > 0 and not multi:
					var required := CultivationService.sowing_labor(building)
					state = tr("building_crop_sowing").format({"seeds": lot.seeds,
						"percent": int(100.0 * lot.labor / required) if required > 0.0 else 0})
				elif FieldFertilityService.is_resting(building):
					pass  # A maggese niente semina: lo dice la riga "A riposo quest'anno" sotto la fertilità.
				elif CultivationService.is_sowing_season(game_data, building.crop_species):
					detail_lines.append(tr("building_crop_next_sow_now").format({"season": _crop_season_name(crop_rules.sowing_season)}))
				else:
					detail_lines.append(tr("building_crop_next_sow").format({"season": _crop_season_name(crop_rules.sowing_season)}))
			CultivationService.Phase.SOWN:
				detail_lines.append(tr("building_crop_sown_line").format({"sown": sown_total,
					"season": _crop_season_name((crop_rules.sowing_season + 1) % 4)}))
			CultivationService.Phase.SPROUTED:
				counts_line = tr("building_crop_sprouted_line").format({"sown": sown_total, "sprouts": sprouts_total})
				detail_lines.append(tr("building_crop_next_mature").format({"season": _crop_season_name(crop_rules.harvest_season)}))
			CultivationService.Phase.READY:
				if lot.labor > 0.0 and not multi:
					var reap_required := CultivationService.reaping_labor(building)
					state = tr("building_crop_reaping").format({"mature": lot.mature,
						"percent": int(100.0 * lot.labor / reap_required) if reap_required > 0.0 else 0})
				else:
					detail_lines.append(tr("building_crop_ready_line").format({"mature": mature_total,
						"season": _crop_season_name(crop_rules.harvest_season)}))
	_kept_box.add_child(_build_buried_label(tr("building_crop_state").format({"state": state}), BURIED_ROW_INDENT))
	# Seminate → nate: nell'orto (specie ancora selvatica) il tooltip spiega perché ne nascono poche.
	if counts_line != "":
		var counts_tooltip := "" if CultivationService.is_domestic_only(building) else tr("building_crop_sprouted_tooltip")
		_kept_box.add_child(_build_crop_detail_label(counts_line, counts_tooltip))
	for line in detail_lines:
		_kept_box.add_child(_build_crop_detail_label(line, ""))
	# Fertilità del campo (2026-11-15, FieldFertilityService): solo il campo, l'orto resta sempre pieno.
	if FieldFertilityService.applies_to(building):
		_add_fertility_bar(FieldFertilityService.fertility(building))
		if FieldFertilityService.is_resting(building):
			_kept_box.add_child(_build_buried_label(tr("building_field_resting"), BURIED_ROW_INDENT))
		if FieldFertilityService.retill_pending(building) > 0:
			_kept_box.add_child(_build_buried_label(tr("building_field_retill").format({
				"left": FieldFertilityService.retill_pending(building), "total": CultivationService.lots(building).size()}), BURIED_ROW_INDENT))
	_add_crop_rules_title()
	_kept_box.add_child(_indented(_build_crop_auto_row(game_data, building, false)))
	_add_crop_worker_row(game_data, building)
	if FieldFertilityService.applies_to(building):
		_add_field_care_rows(game_data, building)
	if FieldSeedStoreService.is_seed_store(building):
		_add_field_seed_rows(game_data, building)


# "Al lavoro insieme" del terreno (2026-12-08, CropWorkerLimitService), con D / ↺ come i semi da tenere. Non nell'orto
# (un lotto solo: al lavoro c'è sempre al massimo uno).
func _add_crop_worker_row(game_data: GameData, building: Building) -> void:
	if CultivationService.lots(building).size() <= 1:
		return
	var override := building.crop_worker_limit
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var label := Label.new()
	label.add_theme_font_size_override("font_size", BURIED_FONT_SIZE)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.text = tr("building_crop_workers")
	label.tooltip_text = TooltipText.wrap(tr("building_crop_workers_tooltip"))
	row.add_child(label)
	var target := building
	row.add_child(WarehousePanel.build_level_field(CropWorkerLimitService.limit(game_data, building), func(value: int) -> void:
		crop_worker_limit_changed.emit(target, value)
	, "building_crop_workers_tooltip", 1, CropWorkerLimitService.MIN_LIMIT, true, WarehousePanel.LEVEL_NONE_TEXT,
		CropWorkerLimitService.MAX_LIMIT))
	var marker := Button.new()
	marker.text = "↺" if override > 0 else "D"
	marker.focus_mode = Control.FOCUS_NONE
	marker.add_theme_font_size_override("font_size", 12)
	marker.custom_minimum_size = Vector2(22.0, 22.0)
	marker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if override > 0:
		marker.tooltip_text = TooltipText.wrap(tr("building_field_seeds_reset"))
		marker.pressed.connect(func() -> void: crop_worker_limit_changed.emit(target, -1))
	else:
		marker.mouse_default_cursor_shape = Control.CURSOR_ARROW
		marker.tooltip_text = TooltipText.wrap(tr("building_field_seeds_default_tooltip"))
	row.add_child(marker)
	# Un po' più giù (2026-12-08, richiesta utente): la casella del numero stava a ridosso del menu sopra.
	var margin := _indented(row)
	margin.add_theme_constant_override("margin_top", 6)
	_kept_box.add_child(margin)


# Titolo di una sezione del terreno coltivato (2026-12-08): giallo pallido come i titoli della scheda Agricoltura.
func _build_crop_section_title(key: String) -> Label:
	var label := Label.new()
	label.text = tr(key)
	label.add_theme_font_size_override("font_size", BURIED_FONT_SIZE + 1)
	label.add_theme_color_override("font_color", Color(0.85, 0.8, 0.55))
	return label


# Linea e titolo "Regole" del terreno coltivato.
func _add_crop_rules_title() -> void:
	var separator := HSeparator.new()
	separator.add_theme_constant_override("separation", 10)
	_kept_box.add_child(separator)
	_kept_box.add_child(_build_crop_section_title("building_crop_section_rules"))


func _indented(control: Control) -> MarginContainer:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", BURIED_ROW_INDENT)
	margin.add_child(control)
	return margin


# "Semina e mietitura automatiche" (2026-11-15, nomi rivisti il 2026-12-05): come il villaggio (regola di assegnazione, con
# il suo stato di oggi), sì, no. Sul prato (`reap_only`, 2026-12-08) solo "Mietitura automatica": non si semina.
func _build_crop_auto_row(game_data: GameData, building: Building, reap_only: bool) -> Control:
	var tooltip := TooltipText.wrap(tr("building_crop_auto_reap_tooltip" if reap_only else "building_crop_auto_tooltip"))
	var auto_row := HBoxContainer.new()
	auto_row.add_theme_constant_override("separation", 6)
	var auto_title := Label.new()
	auto_title.text = tr("building_crop_auto_reap" if reap_only else "building_crop_auto")
	auto_title.tooltip_text = tooltip
	auto_title.mouse_filter = Control.MOUSE_FILTER_PASS
	auto_title.add_theme_font_size_override("font_size", BURIED_FONT_SIZE)
	auto_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	auto_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	auto_row.add_child(auto_title)
	var auto_picker := OptionButton.new()
	auto_picker.focus_mode = Control.FOCUS_NONE
	auto_picker.add_theme_font_size_override("font_size", BURIED_FONT_SIZE)
	auto_picker.tooltip_text = tooltip
	# "Come il villaggio": per il prato la regola dei prati (2026-12-08), per orti e campi quella dei terreni.
	var rule_on := game_data.stock_meadow_auto if reap_only else game_data.stock_cultivation_auto
	auto_picker.add_item(tr("building_crop_auto_rule").format({"state": tr("building_crop_auto_yes") if rule_on else tr("building_crop_auto_no")}), CultivationService.AutoMode.FOLLOW_RULE)
	auto_picker.add_item(tr("building_crop_auto_always"), CultivationService.AutoMode.ALWAYS)
	auto_picker.add_item(tr("building_crop_auto_never"), CultivationService.AutoMode.NEVER)
	auto_picker.select(auto_picker.get_item_index(clampi(building.crop_auto_mode, 0, 2)))
	var target := building
	auto_picker.item_selected.connect(func(index: int) -> void:
		crop_auto_mode_changed.emit(target, auto_picker.get_item_id(index))
	)
	auto_row.add_child(auto_picker)
	return auto_row


# Lotti del prato (2026-12-08, richiesta utente): una riga sola, "Lotti: 24 · in crescita 24", con gli stadi che si vedono
# anche nella vista 3D (CultivationService.meadow_look). Tooltip: fin dove si allarga con gli appezzamenti.
func _add_meadow_lots_row(game_data: GameData, building: Building, rules, box: VBoxContainer) -> void:
	var season := CultivationService.current_season(game_data)
	var counts := [0, 0, 0, 0]
	var lots := CultivationService.lots(building)
	for lot in lots:
		counts[CultivationService.meadow_look(lot, season)] += 1
	var parts: Array[String] = [tr("building_meadow_lots").format({"total": lots.size()})]
	for look in [CultivationService.MeadowLook.READY, CultivationService.MeadowLook.MOWN,
			CultivationService.MeadowLook.GROWING, CultivationService.MeadowLook.WINTER]:
		if int(counts[look]) > 0:
			parts.append(tr(MEADOW_LOOK_KEYS[look]).format({"count": counts[look]}))
	var row := _build_buried_label(" · ".join(parts), BURIED_ROW_INDENT)
	var label: Label = row if row is Label else row.get_child(0)
	var base := building.rules.footprint.x if building.rules != null else 5
	var widest := maxi(building.rules.field_max_side if building.rules != null else base, base)
	label.tooltip_text = TooltipText.wrap(tr("building_meadow_lots_tooltip").format({
		"base": base, "base_lots": base * base - 1, "max": widest, "max_lots": widest * widest - 1}))
	box.add_child(row)
	# Stagioni (2026-12-08, richiesta utente: come l'orto, "Maturano in estate, poi la Mietitura"): una riga sul momento
	# del prato, dallo stadio più urgente presente.
	var season_key := ""
	if int(counts[CultivationService.MeadowLook.READY]) > 0:
		season_key = "building_meadow_season_ready"
	elif int(counts[CultivationService.MeadowLook.GROWING]) > 0:
		season_key = "building_meadow_season_growing"
	elif int(counts[CultivationService.MeadowLook.MOWN]) > 0:
		season_key = "building_meadow_season_mown"
	elif int(counts[CultivationService.MeadowLook.WINTER]) > 0:
		season_key = "building_meadow_season_winter"
	if season_key != "" and rules != null:
		box.add_child(_build_buried_label(tr(season_key).format({"season": _crop_season_name(rules.harvest_season)}),
			BURIED_ROW_INDENT * 2))


# Cura del campo (2026-11-15): rimedio ("come la regola" o suo) e, con un rimedio, la soglia di fertilità con ↺ come i
# giorni della mangiatoia.
func _add_field_care_rows(game_data: GameData, building: Building) -> void:
	var target := building
	var remedy_row := HBoxContainer.new()
	remedy_row.add_theme_constant_override("separation", 6)
	var remedy_title := Label.new()
	remedy_title.text = tr("building_field_care")
	remedy_title.tooltip_text = TooltipText.wrap(tr("field_care_tooltip"))
	remedy_title.mouse_filter = Control.MOUSE_FILTER_PASS
	remedy_title.add_theme_font_size_override("font_size", BURIED_FONT_SIZE)
	remedy_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	remedy_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	remedy_row.add_child(remedy_title)
	var picker := OptionButton.new()
	picker.focus_mode = Control.FOCUS_NONE
	picker.add_theme_font_size_override("font_size", BURIED_FONT_SIZE)
	picker.tooltip_text = TooltipText.wrap(tr("field_care_tooltip"))
	picker.add_item(tr("building_field_care_rule").format({"remedy": tr(FieldFertilityService.remedy_key(game_data.stock_field_care_remedy))}), 1000)
	for remedy in FieldFertilityService.SELECTABLE_REMEDIES:
		picker.add_item(tr(FieldFertilityService.remedy_key(remedy)), remedy)
	picker.select(picker.get_item_index(building.field_care_remedy if building.field_care_remedy >= 0 else 1000))
	picker.item_selected.connect(func(index: int) -> void:
		var id := picker.get_item_id(index)
		field_care_remedy_changed.emit(target, -1 if id == 1000 else id)
	)
	remedy_row.add_child(picker)
	var remedy_margin := MarginContainer.new()
	remedy_margin.add_theme_constant_override("margin_left", BURIED_ROW_INDENT)
	remedy_margin.add_child(remedy_row)
	_kept_box.add_child(remedy_margin)
	if FieldFertilityService.remedy_for(game_data, building) == FieldFertilityService.Remedy.NONE:
		return
	var override := building.field_care_threshold
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var label := Label.new()
	label.add_theme_font_size_override("font_size", BURIED_FONT_SIZE)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.text = tr("building_field_care_threshold_general") if override < 0 else tr("building_field_care_threshold_own")
	label.tooltip_text = TooltipText.wrap(tr("field_care_threshold_tooltip"))
	row.add_child(label)
	var shown := override if override >= 0 else game_data.stock_field_care_threshold
	row.add_child(WarehousePanel.build_level_field(shown, func(threshold: int) -> void:
		field_care_threshold_changed.emit(target, threshold)
	, "field_care_threshold_tooltip", 5, 0, true, WarehousePanel.LEVEL_NONE_TEXT, 100))
	var marker := Button.new()
	marker.text = "↺" if override >= 0 else "D"
	marker.focus_mode = Control.FOCUS_NONE
	marker.add_theme_font_size_override("font_size", 12)
	marker.custom_minimum_size = Vector2(22.0, 22.0)
	marker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if override >= 0:
		marker.tooltip_text = TooltipText.wrap(tr("building_field_seeds_reset"))
		marker.pressed.connect(func() -> void: field_care_threshold_changed.emit(target, -1))
	else:
		marker.mouse_default_cursor_shape = Control.CURSOR_ARROW
		marker.tooltip_text = TooltipText.wrap(tr("building_field_seeds_default_tooltip"))
	row.add_child(marker)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", BURIED_ROW_INDENT)
	margin.add_child(row)
	_kept_box.add_child(margin)


# Semi nel capanno del campo (2026-11-15, passo 3a): once tenute / livello e il livello, come i giorni della mangiatoia
# (regola generale, nessuno o valore suo, con ↺).
func _add_field_seed_rows(game_data: GameData, building: Building) -> void:
	# "Semi nel capanno" tolto (2026-12-08, richiesta utente): lo dice già la riga dei vasi dell'Attrezzeria.
	var override := building.field_seed_level
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var label := Label.new()
	label.add_theme_font_size_override("font_size", BURIED_FONT_SIZE)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	if override < 0:
		label.text = tr("building_field_seeds_general")
	elif override == 0:
		label.text = tr("building_field_seeds_none")
	else:
		label.text = tr("building_field_seeds_own")
	# Once per lotto (2026-12-13, richiesta utente: il tooltip non diceva quante tenerne; il totale lo fa il giocatore).
	var seeds_tooltip := tr("building_field_seeds_tooltip").format({"per_lot": CultivationService.units_per_lot(building)})
	label.tooltip_text = TooltipText.wrap(seeds_tooltip)
	row.add_child(label)
	var shown := override if override >= 0 else FieldSeedStoreService.rule_level(game_data, building)
	var max_level := maxi(FieldSeedStoreService.max_capacity(building), 1)
	row.add_child(WarehousePanel.build_level_field(mini(shown, max_level), func(level: int) -> void:
		field_seed_level_changed.emit(building, level)
	, seeds_tooltip, 10, 0, true, WarehousePanel.LEVEL_NONE_TEXT, max_level)) # testo già pronto: translate lo lascia com'è
	var marker := Button.new()
	marker.text = "↺" if override >= 0 else "D"
	marker.focus_mode = Control.FOCUS_NONE
	marker.add_theme_font_size_override("font_size", 12)
	marker.custom_minimum_size = Vector2(22.0, 22.0)
	marker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if override >= 0:
		marker.tooltip_text = TooltipText.wrap(tr("building_field_seeds_reset"))
		marker.pressed.connect(func() -> void: field_seed_level_changed.emit(building, -1))
	else:
		marker.mouse_default_cursor_shape = Control.CURSOR_ARROW
		marker.tooltip_text = TooltipText.wrap(tr("building_field_seeds_default_tooltip"))
	row.add_child(marker)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", BURIED_ROW_INDENT)
	margin.add_child(row)
	_kept_box.add_child(margin)


func _refresh_kept_animals(building: Building) -> void:
	if _domestication_button != null:
		_domestication_button.visible = false
	for child in _kept_box.get_children():
		_kept_box.remove_child(child)
		child.queue_free()
	var game_data: GameData = GameSettings.active_game_data
	_kept_box.visible = game_data != null and building != null and building.is_complete and KeptAnimalService.capacity(building) > 0
	if not _kept_box.visible:
		return
	var animals := DomesticAnimalService.get_kept_animals(game_data, building.id)
	# Due gruppi (riordino 2026-11-16, richiesta utente): CIBO (mangiatoia, giorni di scorta); una divisione netta;
	# ANIMALI ("Animali: N/M" col menu della specie, "Macella oltre", tratteggio ed elenco degli animali).
	_kept_box.add_child(HSeparator.new())
	_add_feeder_line(game_data, building, KeptAnimalService.current_species(game_data, building))
	_add_bedding_line(game_data, building)
	_add_manure_line(game_data, building)
	_add_live_product_lines(game_data, building)
	_kept_box.add_child(_build_group_separator())
	var species_row := HBoxContainer.new()
	species_row.add_theme_constant_override("separation", 6)
	# "Animali:" a filo, poi il menu della specie, poi "N/M" (2026-11-16, richiesta utente).
	var title_label := Label.new()
	title_label.text = tr("building_kept_animals")
	title_label.tooltip_text = TooltipText.wrap(tr("building_kept_species_tooltip"))
	title_label.mouse_filter = Control.MOUSE_FILTER_PASS
	title_label.add_theme_font_size_override("font_size", BURIED_FONT_SIZE)
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	species_row.add_child(title_label)
	var count_label := Label.new()
	count_label.text = tr("building_kept_animals_count").format({"count": animals.size(), "max": KeptAnimalService.capacity(building)})
	count_label.tooltip_text = title_label.tooltip_text
	count_label.mouse_filter = Control.MOUSE_FILTER_PASS
	count_label.add_theme_font_size_override("font_size", BURIED_FONT_SIZE)
	count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# Oltre la capienza con una soglia (2026-11-14, pezzo 2b): giorni prima che i più giovani in più scappino, in rosso.
	var days_left := KeptAnimalService.over_capacity_days_left(game_data, building)
	var over_row: Control = null
	if days_left >= 0 and animals.size() > KeptAnimalService.capacity(building):
		over_row = _build_buried_label(tr("building_kept_over_capacity").format({"days": days_left}), BURIED_ROW_INDENT)
		var over_label: Label = over_row if over_row is Label else over_row.get_child(0)
		over_label.add_theme_color_override("font_color", Color(0.95, 0.4, 0.35))
		over_label.tooltip_text = TooltipText.wrap(tr("building_kept_over_capacity_tooltip"))
		over_label.mouse_filter = Control.MOUSE_FILTER_PASS
	var picker := OptionButton.new()
	picker.focus_mode = Control.FOCUS_NONE
	picker.add_theme_font_size_override("font_size", BURIED_FONT_SIZE)
	# Specie fissa (conigliera, pollaio — 2026-11-16): una sola voce, sempre bloccata.
	var fixed := KeptAnimalService.fixed_species(building)
	var choices: Array[String] = []
	if fixed == "":
		# Nessuna (2026-11-16, richiesta utente): tettoia tenuta in piedi senza animali.
		choices.append(KeptAnimalService.NO_SPECIES)
		choices.append("")
	choices.append_array(KeptAnimalService.selectable_species(building))
	var current := KeptAnimalService.current_species(game_data, building)
	for i in range(choices.size()):
		var species := choices[i]
		# Edificio d'allevamento (stalla, 2026-11-19): nomi domestici; tettoia e recinto: selvatici.
		var wild_names := not KeptAnimalService.is_breeding(building)
		var text := tr("building_kept_species_any") if species == "" else KeptAnimalService.species_display_name(species, wild_names)
		if species == KeptAnimalService.NO_SPECIES:
			text = tr("building_kept_species_none")
		# Qualunque con un animale dentro: dice quale specie l'ha fissata.
		if species == "" and building.kept_species == "" and current != "":
			text = tr("building_kept_species_any_fixed").format({"species": KeptAnimalService.species_display_name(current, wild_names)})
		picker.add_item(text, i)
		if species == KeptAnimalService.chosen_species(building):
			picker.select(i)
	picker.disabled = fixed != "" or not animals.is_empty()
	var picker_tooltip := tr("building_kept_species_locked_tooltip") if picker.disabled else tr("building_kept_species_tooltip")
	# "Mangiano: ..." della specie (2026-11-16, richiesta utente — tolto dal tooltip della mangiatoia), nell'ordine della dieta.
	if current != "":
		var foods: Array[String] = []
		for food in AnimalFeederService.accepted_foods(game_data, building):
			# Calorie 0 = cibo non ancora attivo (es. il fieno segnaposto): non si mostra.
			if AnimalFeederService.food_calories(food) > 0.0:
				foods.append("%s (%d)" % [IconRegistry.get_resource_display_name(food), roundi(AnimalFeederService.food_calories(food))])
		if not foods.is_empty():
			picker_tooltip += "

" + tr("building_kept_species_eats").format({"foods": ", ".join(foods)})
	picker.tooltip_text = TooltipText.wrap(picker_tooltip)
	var target := building
	picker.item_selected.connect(func(index: int) -> void:
		kept_species_changed.emit(target, choices[index])
	)
	if fixed != "":
		# Specie fissa (2026-12-10, richiesta utente): niente menu a una voce, solo il nome; il tooltip dice cosa mangiano.
		var fixed_label := Label.new()
		fixed_label.text = KeptAnimalService.species_display_name(fixed, not KeptAnimalService.is_breeding(building))
		fixed_label.add_theme_font_size_override("font_size", BURIED_FONT_SIZE)
		fixed_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		fixed_label.mouse_filter = Control.MOUSE_FILTER_PASS
		var eats_tooltip := picker_tooltip.trim_prefix(tr("building_kept_species_locked_tooltip")).strip_edges()
		fixed_label.tooltip_text = TooltipText.wrap(eats_tooltip) if eats_tooltip != "" else ""
		picker.queue_free()
		species_row.add_child(fixed_label)
	else:
		species_row.add_child(picker)
	species_row.add_child(count_label)
	_kept_box.add_child(species_row)
	# Edificio d'allevamento vuoto (2026-12-10, richiesta utente): dice da dove arriveranno gli animali.
	if animals.is_empty() and KeptAnimalService.is_breeding(building):
		var source_label := Label.new()
		source_label.text = tr("building_kept_breeding_empty_big" if building.rules.keeps_big_animals else "building_kept_breeding_empty_small")
		source_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		source_label.add_theme_font_size_override("font_size", BURIED_FONT_SIZE)
		source_label.add_theme_color_override("font_color", Color(0.65, 0.65, 0.65))
		_kept_box.add_child(source_label)
	if over_row != null:
		_kept_box.add_child(over_row)
	if FeederStockService.is_rule_available():
		_add_slaughter_above_row(building)
	if not animals.is_empty():
		_kept_box.add_child(DashedSeparator.new())
	# "Sposta" (2026-12-06, richiesta utente: svuotare l'edificio senza demolirlo): pulsante per tutti sopra l'elenco, ➜ per
	# riga. Acceso solo se un altro edificio dello stesso tipo ha posto; spento, il tooltip dice perché.
	var move_reserved := KeptAnimalService.reservations(GameSettings.active_human_individuals)
	var move_candidates := DomesticTransferService.move_candidates(game_data, building)
	var building_kind := tr("building_" + building.building_type_name)
	if not animals.is_empty():
		_add_move_all_row(game_data, building, animals, move_candidates, move_reserved, building_kind)
	# Pulsante "Addomesticazioni" (2026-11-13, richiesta utente): sulla riga di "Costruito", a fianco del menu non ci stava.
	_ensure_domestication_button()
	# Solo dove si addomestica (2026-12-10, richiesta utente): tettoia delle gabbie e recinto, non conigliera/pollaio/stalla.
	_domestication_button.visible = not KeptAnimalService.is_breeding(building)
	var today := game_data.get_absolute_day()
	for animal in animals:
		var animal_text := tr("building_kept_animal_row").format({
			"name": KeptAnimalService.display_name(animal),
			# Simbolo invece della parola (2026-12-06, richiesta utente: la riga era troppo lunga).
			"sex": "♂" if animal.is_male else "♀",
			"age": animal.get_age_years(today),
		})
		# Fame (2026-11-14): digiuno da N giorni, in rosso.
		if animal.days_without_food > 0:
			animal_text += " · " + tr("building_kept_animal_hungry").format({"days": animal.days_without_food})
		if animal.slaughter_requested:
			var slaughter_key := "building_kept_animal_to_slaughter"
			if animal.slaughter_no_room:
				slaughter_key = "building_kept_animal_to_slaughter_no_room"
			elif animal.slaughter_by_wm:
				slaughter_key = "building_kept_animal_to_slaughter_wm"
			animal_text += " · " + tr(slaughter_key)
		if animal.carried_by >= 0:
			animal_text += " · " + tr("building_kept_animal_in_transit")
		elif animal.move_requested and not animal.slaughter_requested:
			animal_text += " · " + tr("building_kept_animal_to_move")
		var animal_row := _build_buried_label(animal_text, BURIED_ROW_INDENT)
		var animal_label: Label = animal_row if animal_row is Label else animal_row.get_child(0)
		if animal.days_without_food > 0:
			animal_label.add_theme_color_override("font_color", Color(0.95, 0.4, 0.35))
		# 🔪 Macella / ✕ Annulla (pezzo 3), accanto al testo.
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 2)
		animal_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(animal_row)
		var slaughter_button := Button.new()
		slaughter_button.text = "✕" if animal.slaughter_requested else "🔪"
		slaughter_button.focus_mode = Control.FOCUS_NONE
		slaughter_button.add_theme_font_size_override("font_size", 11)
		slaughter_button.custom_minimum_size = Vector2(22.0, 20.0)
		slaughter_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slaughter_button.tooltip_text = TooltipText.wrap(tr("animal_slaughter_cancel_tooltip") if animal.slaughter_requested
			else tr("building_kept_animal_slaughter_tooltip"))
		var animal_id := animal.id
		slaughter_button.pressed.connect(func() -> void: kept_animal_slaughter_toggled.emit(animal_id))
		if not KeptAnimalService.is_big_species(animal.species):
			line.add_child(_build_move_button(game_data, building, animal, move_reserved, building_kind))
		line.add_child(slaughter_button)
		_kept_box.add_child(line)


# ➜ Sposta / ↩ Annulla sulla riga di un animale (2026-12-06). Spento se è in braccio a qualcuno, se è da macellare o se
# nessun altro edificio dello stesso tipo ha posto per lui.
func _build_move_button(game_data: GameData, building: Building, animal: DomesticAnimal, reserved: Array,
		building_kind: String) -> Button:
	var button := Button.new()
	button.text = "↩" if animal.move_requested else "➜"
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 11)
	button.custom_minimum_size = Vector2(22.0, 20.0)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var tooltip := tr("building_kept_animal_move_cancel_tooltip") if animal.move_requested \
		else tr("building_kept_animal_move_tooltip").format({"building": building_kind})
	if animal.carried_by >= 0:
		button.disabled = true
		tooltip = tr("building_kept_animal_move_in_transit_tooltip")
	elif animal.slaughter_requested:
		button.disabled = true
		tooltip = tr("building_kept_animal_move_slaughter_tooltip")
	elif not animal.move_requested:
		var single: Array[DomesticAnimal] = [animal]
		if DomesticTransferService.movable_count(game_data, GameSettings.active_world, single, building, reserved) == 0:
			button.disabled = true
			tooltip = tr("building_kept_move_no_room_tooltip").format({"building": building_kind})
	button.tooltip_text = TooltipText.wrap(tooltip)
	var animal_id := animal.id
	button.pressed.connect(func() -> void: kept_animal_move_toggled.emit(animal_id))
	return button


# "Sposta tutti" (o "Annulla spostamento" se l'ordine ce l'hanno già tutti), a destra sopra l'elenco degli animali, col
# tooltip che dice quanti trovano posto adesso.
# Accanto, "Macella tutti" (o "Annulla macellazione" se l'ordine ce l'hanno già tutti quelli non in braccio).
func _add_move_all_row(game_data: GameData, building: Building, animals: Array, candidates: Array[DomesticAnimal],
		reserved: Array, building_kind: String) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	var target := building
	if not candidates.is_empty():
		row.add_child(_build_move_all_button(game_data, building, candidates, reserved, building_kind))
	var slaughter_all_on := true
	var any_free := false
	for animal in animals:
		if animal.carried_by >= 0:
			continue
		any_free = true
		if not animal.slaughter_requested and not DomesticAnimalSlaughterService.has_worker(
				GameSettings.active_human_individuals, animal.id):
			slaughter_all_on = false
	if any_free:
		var slaughter_button := Button.new()
		slaughter_button.text = tr("building_kept_slaughter_all_cancel") if slaughter_all_on else tr("building_kept_slaughter_all")
		slaughter_button.focus_mode = Control.FOCUS_NONE
		slaughter_button.add_theme_font_size_override("font_size", BURIED_FONT_SIZE)
		slaughter_button.tooltip_text = TooltipText.wrap(tr("building_kept_slaughter_all_cancel_tooltip") if slaughter_all_on
			else tr("building_kept_slaughter_all_tooltip"))
		slaughter_button.pressed.connect(func() -> void: kept_animals_slaughter_all.emit(target, not slaughter_all_on))
		row.add_child(slaughter_button)
	if row.get_child_count() > 0:
		_kept_box.add_child(row)
	else:
		row.queue_free()


func _build_move_all_button(game_data: GameData, building: Building, candidates: Array[DomesticAnimal], reserved: Array,
		building_kind: String) -> Button:
	var all_on := true
	for animal in candidates:
		if not animal.move_requested:
			all_on = false
			break
	var fits := DomesticTransferService.movable_count(game_data, GameSettings.active_world, candidates, building, reserved)
	var button := Button.new()
	button.text = tr("building_kept_move_all_cancel") if all_on else tr("building_kept_move_all")
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", BURIED_FONT_SIZE)
	var tooltip := tr("building_kept_move_all_cancel_tooltip")
	if not all_on:
		if fits == 0:
			button.disabled = true
			tooltip = tr("building_kept_move_no_room_tooltip").format({"building": building_kind})
		else:
			tooltip = tr("building_kept_move_all_tooltip").format({"fits": fits, "count": candidates.size(),
				"building": building_kind})
	button.tooltip_text = TooltipText.wrap(tooltip)
	var target := building
	button.pressed.connect(func() -> void: kept_animals_move_all.emit(target, not all_on))
	return button


# Sezione Mangiatoia (2026-11-16, semplificata su richiesta dell'utente): "Mangiatoia: 34 / 200 spazio · 340 calorie" e
# la barra; nel loro tooltip la specie, i cibi accettati, quanti giorni basta (ai presenti e a tettoia piena) e i cibi
# dentro con la freschezza. Col gestore scorte, "Giorni di scorta: [5] D/↺". Specie non decisa: "scegli la specie".
func _add_feeder_line(game_data: GameData, building: Building, species: String) -> void:
	if AnimalFeederService.capacity(building) <= 0:
		return
	var have := AnimalFeederService.calories(game_data, building)
	var text := tr("building_feeder_line").format({
		"space": int(ceil(AnimalFeederService.space_used(game_data, building))), "max": AnimalFeederService.capacity(building),
		"calories": int(floor(have)),
	})
	# I cibi che la specie mangia stanno nel tooltip del menu della specie (2026-11-16, richiesta utente).
	var tooltip := tr("building_feeder_tooltip_no_species")
	var full_need := 0.0
	if species != "":
		tooltip = tr("building_feeder_tooltip")
		# Durata: ai presenti (quanto mangiano oggi) e a tettoia piena (tutti i posti, specie scelta).
		var parts: Array[String] = []
		var need := AnimalFeederService.daily_calories_needed(game_data, building)
		if need > 0.0:
			parts.append(tr("building_feeder_days_present").format({"days": floori(have / need)}))
		full_need = AnimalFeederService.target_daily_calories(game_data, building) if KeptAnimalService.chosen_species(building) != "" else 0.0
		if full_need > 0.0:
			parts.append(tr("building_feeder_full_days").format({"days": floori(have / full_need)}))
		if not parts.is_empty():
			tooltip += "\n\n" + tr("building_feeder_lasts").format({"parts": " · ".join(parts)})
	# Cibi dentro, nell'ordine in cui si mangiano.
	var rows := AnimalFeederService.food_rows(game_data, building)
	if not rows.is_empty():
		tooltip += "\n\n" + tr("building_feeder_foods")
		for row in rows:
			tooltip += "\n• " + tr("building_feeder_food_row").format({
				"food": IconRegistry.get_resource_display_name(String(row["food"])),
				"units": roundi(float(row["units"])), "calories": roundi(float(row["calories"])),
				"freshness": roundi(float(row["freshness"]) * 100.0),
			})
	_add_feeder_label(text, tooltip)
	# Barra come quella dell'Integrità (stessi stili della barra di costruzione).
	var bar := ProgressBar.new()
	bar.custom_minimum_size = construction_progress_bar.custom_minimum_size
	bar.min_value = 0.0
	bar.max_value = float(AnimalFeederService.capacity(building))
	bar.value = AnimalFeederService.space_used(game_data, building)
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_PASS
	bar.tooltip_text = TooltipText.wrap(tooltip)
	bar.add_theme_stylebox_override("background", construction_progress_bar.get_theme_stylebox("background"))
	bar.add_theme_stylebox_override("fill", construction_progress_bar.get_theme_stylebox("fill"))
	var bar_margin := MarginContainer.new()
	bar_margin.add_theme_constant_override("margin_left", 4)
	bar_margin.add_theme_constant_override("margin_right", 4)
	bar_margin.add_child(bar)
	_kept_box.add_child(bar_margin)
	if species == "":
		_add_feeder_label(tr("building_feeder_choose_species"), tooltip)
		return
	if FeederStockService.is_rule_available():
		_add_feeder_days_row(game_data, building, full_need)


# Lettiera (2026-11-17, BeddingService): "Lettiera: 30 / 60 paglia · ~20 giorni" con la barra; nel tooltip quanto basta ai
# presenti e a posti pieni. Col gestore scorte, "Giorni di paglia: [20] D/↺" come la mangiatoia.
func _add_bedding_line(game_data: GameData, building: Building) -> void:
	if BeddingService.capacity(building) <= 0:
		return
	_kept_box.add_child(HSeparator.new())
	var have := building.bedding_straw
	var text := tr("building_bedding_line").format({"units": int(floor(have)), "max": BeddingService.capacity(building)})
	var tooltip := tr("building_bedding_tooltip")
	var parts: Array[String] = []
	var use := BeddingService.daily_use(game_data, building)
	if use > 0.0:
		text += " · " + tr("building_feeder_days_left").format({"days": floori(have / use)})
		parts.append(tr("building_feeder_days_present").format({"days": floori(have / use)}))
	var full_use := BeddingService.target_daily_use(game_data, building)
	if full_use > 0.0:
		parts.append(tr("building_bedding_full_days").format({"days": floori(have / full_use)}))
	if not parts.is_empty():
		tooltip += "\n\n" + tr("building_feeder_lasts").format({"parts": " · ".join(parts)})
	# Rischio per i piccoli (2026-11-17): giorni vuota dalle ultime nascite e cosa succede se manca il giorno delle nascite.
	var species_rules := BeddingService.species_rules(game_data, building)
	if species_rules != null and species_rules.newborn_death_without_bedding > 0.0:
		var max_risk := species_rules.newborn_death_without_bedding
		tooltip += "\n\n" + tr("building_bedding_risk").format({
			"empty": building.bedding_days_empty, "days": building.bedding_days_with_animals,
			"risk": roundi(max_risk * BeddingService.year_empty_ratio(building) * 100.0), "max": roundi(max_risk * 100.0),
		})
	# Malattie (2026-11-17): lettiera vuota adesso.
	if species_rules != null and species_rules.death_chance_without_bedding > 0.0 and BeddingService.is_empty(building):
		tooltip += "\n\n" + tr("building_dirty_death_bedding").format({"chance": "%.1f" % (species_rules.death_chance_without_bedding * 100.0)})
	_add_feeder_label(text, tooltip)
	var bar := ProgressBar.new()
	bar.custom_minimum_size = construction_progress_bar.custom_minimum_size
	bar.min_value = 0.0
	bar.max_value = float(BeddingService.capacity(building))
	bar.value = have
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_PASS
	bar.tooltip_text = TooltipText.wrap(tooltip)
	bar.add_theme_stylebox_override("background", construction_progress_bar.get_theme_stylebox("background"))
	bar.add_theme_stylebox_override("fill", construction_progress_bar.get_theme_stylebox("fill"))
	var bar_margin := MarginContainer.new()
	bar_margin.add_theme_constant_override("margin_left", 4)
	bar_margin.add_theme_constant_override("margin_right", 4)
	bar_margin.add_child(bar)
	_kept_box.add_child(bar_margin)
	if BeddingStockService.is_rule_available() and full_use > 0.0:
		_add_bedding_days_row(game_data, building, full_use)


# Letame (2026-11-17, ManureService): "Letame: 30 / 100" con la barra; nel tooltip quanto ne fanno al giorno e fra quanto è
# pieno. Col gestore scorte, "Pulisci oltre (%): [50] D/↺".
func _add_manure_line(game_data: GameData, building: Building) -> void:
	var capacity := ManureService.capacity(building)
	if capacity <= 0:
		return
	_kept_box.add_child(HSeparator.new())
	var have := ManureService.stored(building)
	var tooltip := tr("building_manure_tooltip")
	var made := ManureService.daily_production(game_data, building)
	if made > 0.0:
		tooltip += "\n\n" + tr("building_manure_rate").format({"per_day": "%.2f" % made,
			"days": floori(float(maxi(capacity - have, 0)) / made)})
	# Malattie (2026-11-17): letame al massimo adesso.
	var manure_rules := BeddingService.species_rules(game_data, building)
	if manure_rules != null and manure_rules.death_chance_full_manure > 0.0 and have >= capacity:
		tooltip += "\n\n" + tr("building_dirty_death_manure").format({"chance": "%.1f" % (manure_rules.death_chance_full_manure * 100.0)})
	_add_feeder_label(tr("building_manure_line").format({"units": have, "max": capacity}), tooltip)
	var bar := ProgressBar.new()
	bar.custom_minimum_size = construction_progress_bar.custom_minimum_size
	bar.min_value = 0.0
	bar.max_value = float(capacity)
	bar.value = float(have)
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_PASS
	bar.tooltip_text = TooltipText.wrap(tooltip)
	bar.add_theme_stylebox_override("background", construction_progress_bar.get_theme_stylebox("background"))
	bar.add_theme_stylebox_override("fill", construction_progress_bar.get_theme_stylebox("fill"))
	var bar_margin := MarginContainer.new()
	bar_margin.add_theme_constant_override("margin_left", 4)
	bar_margin.add_theme_constant_override("margin_right", 4)
	bar_margin.add_child(bar)
	_kept_box.add_child(bar_margin)
	if ManureStockService.is_rule_available():
		_add_manure_clean_row(game_data, building)


# Prodotti da vivi (2026-11-17, LiveProductService): "Uova: 12 / 40" per prodotto, con la barra; nel tooltip quanto ne
# fanno oggi e in ogni stagione.
func _add_live_product_lines(game_data: GameData, building: Building) -> void:
	var capacity := LiveProductService.capacity(building)
	if capacity <= 0:
		return
	var rules := BeddingService.species_rules(game_data, building)
	if rules == null or rules.live_products.is_empty():
		return
	var today := LiveProductService.daily_production(game_data, building)
	for entry in rules.live_products:
		var product_rules := entry as LiveProductRules
		if product_rules == null or product_rules.product.is_empty():
			continue
		var product := product_rules.product
		var product_name := tr("carried_resource_tooltip_" + product)
		var have := LiveProductService.stored(building, product)
		_kept_box.add_child(HSeparator.new())
		var tooltip := tr("building_live_product_tooltip").format({"product": product_name})
		tooltip += "\n\n" + tr("building_live_product_seasons").format({
			"winter": "%.2f" % product_rules.per_day(GameTypes.Season.WINTER),
			"spring": "%.2f" % product_rules.per_day(GameTypes.Season.SPRING),
			"summer": "%.2f" % product_rules.per_day(GameTypes.Season.SUMMER),
			"autumn": "%.2f" % product_rules.per_day(GameTypes.Season.AUTUMN),
		})
		var made := float(today.get(product, 0.0))
		tooltip += "\n\n" + (tr("building_live_product_rate").format({"per_day": "%.2f" % made}) if made > 0.0
			else tr("building_live_product_none_today"))
		_add_feeder_label(tr("building_live_product_line").format({"product": product_name, "units": have, "max": capacity}), tooltip)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = construction_progress_bar.custom_minimum_size
		bar.min_value = 0.0
		bar.max_value = float(capacity)
		bar.value = float(have)
		bar.show_percentage = false
		bar.mouse_filter = Control.MOUSE_FILTER_PASS
		bar.tooltip_text = TooltipText.wrap(tooltip)
		bar.add_theme_stylebox_override("background", construction_progress_bar.get_theme_stylebox("background"))
		bar.add_theme_stylebox_override("fill", construction_progress_bar.get_theme_stylebox("fill"))
		var bar_margin := MarginContainer.new()
		bar_margin.add_theme_constant_override("margin_left", 4)
		bar_margin.add_theme_constant_override("margin_right", 4)
		bar_margin.add_child(bar)
		_kept_box.add_child(bar_margin)
	if LiveProductStockService.is_rule_available():
		_add_live_product_collect_row(game_data, building)


# Col gestore scorte, "Raccogli oltre (%): [25] D/↺" (2026-11-17, LiveProductStockService), come la pulizia del letame.
func _add_live_product_collect_row(game_data: GameData, building: Building) -> void:
	var override := building.live_product_collect_override
	var general := LiveProductStockService.species_collect_above(game_data, KeptAnimalService.current_species(game_data, building))
	var shown := override if override >= 0 else general
	var detail := tr("building_feeder_days_general")
	if override == 0:
		detail = tr("building_live_product_collect_excluded")
	elif override > 0:
		detail = tr("building_bedding_days_own")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var label := Label.new()
	label.add_theme_font_size_override("font_size", BURIED_FONT_SIZE)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.text = tr("building_live_product_collect_label")
	label.tooltip_text = TooltipText.wrap(tr("building_live_product_collect_tooltip") + "\n\n" + detail)
	row.add_child(label)
	row.add_child(WarehousePanel.build_level_field(shown, func(value: int) -> void:
		live_product_collect_changed.emit(building, value)
	, "building_live_product_collect_tooltip", 5, 0, true, WarehousePanel.LEVEL_NONE_TEXT, 100))
	var marker := Button.new()
	marker.text = "↺" if override >= 0 else "D"
	marker.focus_mode = Control.FOCUS_NONE
	marker.add_theme_font_size_override("font_size", 12)
	marker.custom_minimum_size = Vector2(22.0, 22.0)
	marker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if override >= 0:
		marker.tooltip_text = TooltipText.wrap(tr("building_feeder_days_reset"))
		marker.pressed.connect(func() -> void: live_product_collect_changed.emit(building, -1))
	else:
		marker.mouse_default_cursor_shape = Control.CURSOR_ARROW
		marker.tooltip_text = TooltipText.wrap(tr("building_feeder_days_default_tooltip"))
	row.add_child(marker)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", BURIED_ROW_INDENT)
	margin.add_child(row)
	_kept_box.add_child(margin)


func _add_manure_clean_row(game_data: GameData, building: Building) -> void:
	var override := building.manure_clean_override
	var general := ManureStockService.species_clean_above(game_data, KeptAnimalService.current_species(game_data, building))
	var shown := override if override >= 0 else general
	var detail := tr("building_feeder_days_general")
	if override == 0:
		detail = tr("building_manure_clean_excluded")
	elif override > 0:
		detail = tr("building_bedding_days_own")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var label := Label.new()
	label.add_theme_font_size_override("font_size", BURIED_FONT_SIZE)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.text = tr("building_manure_clean_label")
	label.tooltip_text = TooltipText.wrap(tr("building_manure_clean_tooltip") + "\n\n" + detail)
	row.add_child(label)
	row.add_child(WarehousePanel.build_level_field(shown, func(value: int) -> void:
		manure_clean_changed.emit(building, value)
	, "building_manure_clean_tooltip", 5, 0, true, WarehousePanel.LEVEL_NONE_TEXT, 100))
	var marker := Button.new()
	marker.text = "↺" if override >= 0 else "D"
	marker.focus_mode = Control.FOCUS_NONE
	marker.add_theme_font_size_override("font_size", 12)
	marker.custom_minimum_size = Vector2(22.0, 22.0)
	marker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if override >= 0:
		marker.tooltip_text = TooltipText.wrap(tr("building_feeder_days_reset"))
		marker.pressed.connect(func() -> void: manure_clean_changed.emit(building, -1))
	else:
		marker.mouse_default_cursor_shape = Control.CURSOR_ARROW
		marker.tooltip_text = TooltipText.wrap(tr("building_feeder_days_default_tooltip"))
	row.add_child(marker)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", BURIED_ROW_INDENT)
	margin.add_child(row)
	_kept_box.add_child(margin)


func _add_bedding_days_row(game_data: GameData, building: Building, full_use: float) -> void:
	var override := building.bedding_days_override
	var general := BeddingStockService.species_days(game_data, KeptAnimalService.current_species(game_data, building))
	var shown := override if override >= 0 else general
	var detail := tr("building_feeder_days_general")
	if override == 0:
		detail = tr("building_feeder_days_excluded")
	elif override > 0:
		detail = tr("building_bedding_days_own")
	if shown > 0:
		var target := full_use * float(shown)
		detail += " · " + tr("building_bedding_target").format({"units": ceili(target - 0.000001)})
		var capacity := float(BeddingService.capacity(building))
		if target > capacity:
			detail += " " + tr("building_bedding_target_capped").format({"days": floori(capacity / full_use)})
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var label := Label.new()
	label.add_theme_font_size_override("font_size", BURIED_FONT_SIZE)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.text = tr("building_bedding_wm_keeps")
	label.tooltip_text = TooltipText.wrap(tr("building_bedding_days_tooltip") + "\n\n" + detail)
	row.add_child(label)
	row.add_child(WarehousePanel.build_level_field(shown, func(days: int) -> void:
		bedding_days_changed.emit(building, days)
	, "building_bedding_days_tooltip", 1, 0, true, WarehousePanel.LEVEL_NONE_TEXT, WarehousePanel.FEEDER_DAYS_MAX))
	var marker := Button.new()
	marker.text = "↺" if override >= 0 else "D"
	marker.focus_mode = Control.FOCUS_NONE
	marker.add_theme_font_size_override("font_size", 12)
	marker.custom_minimum_size = Vector2(22.0, 22.0)
	marker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if override >= 0:
		marker.tooltip_text = TooltipText.wrap(tr("building_feeder_days_reset"))
		marker.pressed.connect(func() -> void: bedding_days_changed.emit(building, -1))
	else:
		marker.mouse_default_cursor_shape = Control.CURSOR_ARROW
		marker.tooltip_text = TooltipText.wrap(tr("building_feeder_days_default_tooltip"))
	row.add_child(marker)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", BURIED_ROW_INDENT)
	margin.add_child(row)
	_kept_box.add_child(margin)


# Divisione netta tra due gruppi del pannello: linea spessa con spazio sopra e sotto.
func _build_group_separator() -> HSeparator:
	var separator := HSeparator.new()
	separator.add_theme_constant_override("separation", 18)
	var line := StyleBoxLine.new()
	line.thickness = 3
	line.color = Color(1.0, 1.0, 1.0, 0.45)
	separator.add_theme_stylebox_override("separator", line)
	return separator


func _add_feeder_label(text: String, tooltip: String) -> void:
	var line := _build_buried_label(text, BURIED_ROW_INDENT)
	var label: Label = line if line is Label else line.get_child(0)
	label.tooltip_text = TooltipText.wrap(tooltip)
	_kept_box.add_child(line)


# "Giorni di scorta: [5] D/↺" (2026-11-16, come gli altri edifici): il campo mostra il valore generale finché la tettoia
# non ne ha uno suo (0 = esclusa: la riempi a mano); ↺ torna alla regola generale, D = la segue. Nel tooltip della
# scritta: da dove viene il numero, le calorie dell'obiettivo e, se non ci stanno, quanti giorni ne tiene la mangiatoia.
func _add_feeder_days_row(game_data: GameData, building: Building, full_need: float) -> void:
	var override := building.feeder_days_override
	var general := FeederStockService.species_days(game_data, KeptAnimalService.current_species(game_data, building))
	var shown := override if override >= 0 else general
	var detail := tr("building_feeder_days_general")
	if override == 0:
		detail = tr("building_feeder_days_excluded")
	elif override > 0:
		detail = tr("building_feeder_days_own")
	if shown > 0 and full_need > 0.0:
		var target := full_need * float(shown)
		detail += " · " + tr("building_feeder_target").format({"days": shown, "calories": roundi(target)})
		var max_calories := AnimalFeederService.max_calories(game_data, building)
		if max_calories > 0.0 and target > max_calories:
			detail += " " + tr("building_feeder_target_capped").format({"days": floori(max_calories / full_need)})
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var label := Label.new()
	label.add_theme_font_size_override("font_size", BURIED_FONT_SIZE)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.text = tr("building_feeder_wm_keeps")
	label.tooltip_text = TooltipText.wrap(tr("building_feeder_days_tooltip") + "\n\n" + detail)
	row.add_child(label)
	row.add_child(WarehousePanel.build_level_field(shown, func(days: int) -> void:
		feeder_days_changed.emit(building, days)
	, "building_feeder_days_tooltip", 1, 0, true, WarehousePanel.LEVEL_NONE_TEXT, WarehousePanel.FEEDER_DAYS_MAX))
	var marker := Button.new()
	marker.text = "↺" if override >= 0 else "D"
	marker.focus_mode = Control.FOCUS_NONE
	marker.add_theme_font_size_override("font_size", 12)
	marker.custom_minimum_size = Vector2(22.0, 22.0)
	marker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if override >= 0:
		marker.tooltip_text = TooltipText.wrap(tr("building_feeder_days_reset"))
		marker.pressed.connect(func() -> void: feeder_days_changed.emit(building, -1))
	else:
		marker.mouse_default_cursor_shape = Control.CURSOR_ARROW
		marker.tooltip_text = TooltipText.wrap(tr("building_feeder_days_default_tooltip"))
	row.add_child(marker)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", BURIED_ROW_INDENT)
	margin.add_child(row)
	_kept_box.add_child(margin)


# Sezione Macellazione (2026-11-16): "Macella oltre: [∞] animali" (campo da 1 alla capienza, ∞ = nessuna macellazione);
# la spiegazione sta nel tooltip. Fa parte del gruppo Animali (_refresh_kept_animals).
func _add_slaughter_above_row(building: Building) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var label := Label.new()
	label.add_theme_font_size_override("font_size", BURIED_FONT_SIZE)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.text = tr("building_slaughter_above")
	label.tooltip_text = TooltipText.wrap(tr("building_slaughter_above_tooltip"))
	row.add_child(label)
	var value := KeptAnimalService.building_slaughter_above(building)
	row.add_child(WarehousePanel.build_level_field(value, func(new_value: int) -> void:
		slaughter_above_changed.emit(building, new_value)
	, "building_slaughter_above_tooltip", 1, 0, true, "∞", maxi(KeptAnimalService.capacity(building), 1)))
	var unit := Label.new()
	unit.add_theme_font_size_override("font_size", BURIED_FONT_SIZE)
	unit.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	unit.mouse_filter = Control.MOUSE_FILTER_PASS
	unit.text = tr("building_slaughter_above_unit")
	unit.tooltip_text = label.tooltip_text
	row.add_child(unit)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", BURIED_ROW_INDENT)
	margin.add_child(row)
	_kept_box.add_child(margin)


# Fertilità del campo (2026-12-05, richiesta utente: barra come l'Integrità): "Fertilità: N%" e sotto la barra, stessi
# fondo e angoli della barra della costruzione, verde / giallo sotto il 70% / rosso sotto il 50%; la spiegazione nel
# tooltip di scritta e barra.
func _add_fertility_bar(fertility: float) -> void:
	var percent := roundi(clampf(fertility, 0.0, 1.0) * 100.0)
	var tooltip := TooltipText.wrap(tr("building_field_fertility_tooltip"))
	var row := _build_buried_label(tr("building_field_fertility").format({"percent": percent}), BURIED_ROW_INDENT)
	var label: Label = row if row is Label else row.get_child(0)
	label.tooltip_text = tooltip
	_kept_box.add_child(row)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", BURIED_ROW_INDENT)
	margin.add_theme_constant_override("margin_right", 4)
	var bar := ProgressBar.new()
	bar.custom_minimum_size = construction_progress_bar.custom_minimum_size
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = percent
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_PASS
	bar.tooltip_text = tooltip
	bar.add_theme_stylebox_override("background", construction_progress_bar.get_theme_stylebox("background"))
	var fill := construction_progress_bar.get_theme_stylebox("fill").duplicate() as StyleBoxFlat
	if fill != null:
		fill.bg_color = DURABILITY_FILL_COLOR_GOOD if percent >= 70 else (DURABILITY_FILL_COLOR_DAMAGED if percent >= 50 else DURABILITY_FILL_COLOR_CRITICAL)
		bar.add_theme_stylebox_override("fill", fill)
	margin.add_child(bar)
	_kept_box.add_child(margin)


# Riga di dettaglio del terreno coltivato (2026-12-05): rientrata sotto "Terreno:", col tooltip proprio se c'è (sulla
# Label, che altrimenti mostra il suo testo).
func _build_crop_detail_label(text: String, tooltip: String) -> Control:
	var row := _build_buried_label(text, BURIED_ROW_INDENT * 2)
	if tooltip != "":
		var label: Label = row if row is Label else row.get_child(0)
		label.tooltip_text = TooltipText.wrap(tooltip)
	return row


# Nome della stagione (GameTypes.Season) in minuscolo, per le righe del terreno ("in autunno").
func _crop_season_name(season: int) -> String:
	return tr(STAR_VIGIL_SEASON_KEYS[posmod(season, 4)]).to_lower()


func _build_buried_label(text: String, indent: int) -> Control:
	var label := Label.new()
	label.text = text
	label.tooltip_text = TooltipText.wrap(text)
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.add_theme_font_size_override("font_size", BURIED_FONT_SIZE)
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if indent <= 0:
		return label
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", indent)
	margin.add_child(label)
	return margin


func clear() -> void:
	if _waste_label != null:
		_waste_label.visible = false
		_waste_bar_margin.visible = false
	if _buried_box != null:
		_buried_box.visible = false
	if _kept_box != null:
		_kept_box.visible = false
	if _domestication_button != null:
		_domestication_button.visible = false
	if _toolkit_box != null:
		_toolkit_box.visible = false
	if _sacredness_box != null:
		_sacredness_box.visible = false
	visible = false
	_end_influence_preview()
	_current_building = null
	show_ground_pile([])
	show_shared_building_links([])


# Contenuto del mucchio a terra nella stessa microcella dell'edificio (2026-09-26, ground drop), una riga per
# risorsa già formattata da GameScene; lista vuota = nessun mucchio, sezione nascosta. Chiamata dopo
# show_building, allo stesso modo in cui il pannello del mucchio mostra le risorse naturali della microcella.
func show_ground_pile(lines: Array[String]) -> void:
	for child in ground_pile_container.get_children():
		child.queue_free()
	ground_pile_caption.visible = not lines.is_empty()
	ground_pile_container.visible = not lines.is_empty()
	ground_pile_caption.text = tr("building_ground_pile_caption")
	ground_pile_caption.tooltip_text = ""
	ground_pile_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for line in lines:
		var label := Label.new()
		label.text = line
		label.add_theme_font_size_override("font_size", 10)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ground_pile_container.add_child(label)


# Raccolto a terra di un terreno coltivato (2026-12-08, CultivationService.harvest_on_ground): una riga col totale dei
# mucchi sui lotti, al posto del solo mucchio sotto l'edificio.
func show_harvest_on_ground(summary: Dictionary) -> void:
	var totals: Dictionary = summary.get("resources", {})
	var piles := int(summary.get("piles", 0))
	if piles <= 0 or totals.is_empty():
		show_ground_pile([])
		return
	var parts: Array[String] = []
	for resource_name in totals:
		parts.append("%s %s" % [IconRegistry.get_resource_display_name(String(resource_name)), NumberFormatter.format_int(int(totals[resource_name]))])
	var line := tr("building_harvest_on_ground_line").format({"resources": " · ".join(parts), "piles": piles})
	var lines: Array[String] = [line]
	show_ground_pile(lines)
	ground_pile_caption.text = tr("building_harvest_on_ground_caption")
	ground_pile_caption.tooltip_text = TooltipText.wrap(tr("building_harvest_on_ground_tooltip"))
	ground_pile_caption.mouse_filter = Control.MOUSE_FILTER_STOP
	for child in ground_pile_container.get_children():
		if child is Label:
			(child as Label).tooltip_text = ground_pile_caption.tooltip_text
			(child as Label).mouse_filter = Control.MOUSE_FILTER_STOP


# Altri edifici sulla stessa microcella (2026-10-25, richiesta utente): `links` = [{"building", "text"}], testo già
# composto da GameScene ("Anche qui: …" con lo stato); vuoto = nessuna riga. Chiamata dopo show_building.
func show_shared_building_links(links: Array[Dictionary]) -> void:
	for child in _shared_links_box.get_children():
		child.queue_free()
	_shared_links_box.visible = not links.is_empty()
	# Testo normale + pulsante 🔄 a destra (2026-10-25, richiesta utente): si capisce che il click cambia edificio.
	for link in links:
		var other: Building = link["building"]
		var row := HBoxContainer.new()
		var label := Label.new()
		label.text = String(link["text"])
		label.add_theme_font_size_override("font_size", 10)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(label)
		var button := Button.new()
		button.text = "🔄"
		button.custom_minimum_size = Vector2(28, 24)
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.tooltip_text = TooltipText.wrap(tr("building_shared_microcell_tooltip"))
		button.pressed.connect(func(): shared_building_requested.emit(other))
		row.add_child(button)
		_shared_links_box.add_child(row)


# Fase di lavorazione ATTIVA (2026-09-14, richiesta utente — ESTRATTA da _refresh_construction_
# progress: ora serve anche alla logica dell'alert materiale sotto, un solo punto che decide "in che
# fase siamo" invece di due copie della stessa logica) — "" = edificio completo/nessuna fase attiva.
# Legge tre flag già esistenti su Building (nessun nuovo "stato di fase" introdotto): site_setup_
# complete (SetupSiteAction, vedi Building.gd) -> construction_progress["space_reserved"] (settato
# UNA SOLA VOLTA da ClearAction.on_complete, riusato qui come "Clear è concluso" — STESSA chiave già
# usata per l'idempotenza della riserva di spazio, non una nuova) -> building.is_complete
# (BuildAction.on_complete). Le fasi non ancora raggiunte restano implicitamente "non attive" per
# costruzione (l'ordine dei tre `if` sotto le prova in sequenza, la prima non ancora conclusa vince).
static func _resolve_active_construction_phase(building: Building) -> String:
	if building.is_complete:
		return ""
	if not building.site_setup_complete:
		return "setup_site"
	if not bool(building.construction_progress.get("space_reserved", false)):
		return "clear_site"
	# Giorni minimi (2026-10-17): lavoro finito, l'edificio aspetta lo scadere.
	if BuildingLifecycleService.is_finishing(building):
		return "finishing"
	return "build"


# Barra di avanzamento della fase di lavorazione CORRENTE (2026-09-14, richiesta utente — "75% di
# setup site, o 33% di build, o 19% di clear site") — nascosta del tutto per un edificio già
# completo, stesso principio "nessun elemento fuorviante" già seguito da StorageGrid/ResidentsGrid
# per una capacità assente.
#
# Durata di ciascuna fase: SetupSite ha una soglia FISSA (SetupSiteAction.DURATION_DAYS, uguale per
# ogni edificio) — letta come costante di classe, nessuna istanza necessaria. Clear ha una soglia
# CALCOLATA per-edificio (dipende dalla vegetazione della microcella al momento della costruzione,
# vedi ClearAction._compute_duration) — PRIMA viveva solo dentro l'istanza ClearAction, irraggiungibile
# da questo pannello "muto"; ora persistita da ClearAction._init su Building.construction_progress
# ["clear_duration_days"] la prima volta che una Build Task viene costruita per questo edificio
# (vedi quel file), quindi già disponibile qui appena il cantiere esiste. Build usa building.rules.
# required_labor (dato di tipo, sempre disponibile). duration_days<=0.0 (fase senza alcun lavoro da
# fare, es. microcella già priva di vegetazione per Clear) mostra 100% invece di dividere per zero.
func _has_live_plants_on_site(building: Building) -> bool:
	var world: World = GameSettings.active_world
	if world == null:
		return false
	return BuildingSiteClearingService.has_woody_vegetation(
		world.get_cell_state_at(building.macro_x, building.macro_y), Vector2i(building.micro_x, building.micro_y)
	)


# Fase del cantiere e percentuale della fase (0-100); fase "" = edificio completo. Usata anche dall'elenco edifici
# (BuildingsInfoPanel, 2026-12-03). In finitura: giorni passati sui giorni minimi.
static func get_construction_phase_percent(building: Building) -> Dictionary:
	var phase := _resolve_active_construction_phase(building)
	var progress_days: float = 0.0
	var duration_days: float = 0.0
	match phase:
		"":
			return {"phase": "", "percent": 100.0}
		"setup_site":
			progress_days = float(building.construction_progress.get("site_setup_days_done", 0.0))
			duration_days = SetupSiteAction.get_duration_days(building)
		"clear_site":
			progress_days = float(building.construction_progress.get("clear_days_done", 0.0))
			duration_days = float(building.construction_progress.get("clear_duration_days", 0.0))
		"finishing":
			var min_days: int = building.rules.min_construction_days if building.rules != null else 0
			progress_days = float(min_days - BuildingLifecycleService.get_min_days_left(building))
			duration_days = float(min_days)
		_:
			progress_days = float(building.construction_progress.get("labor_accumulated", 0.0))
			duration_days = float(building.rules.required_labor) if building.rules != null else 0.0
	var percent: float = (clampf(progress_days / duration_days, 0.0, 1.0) * 100.0) if duration_days > 0.0 else 100.0
	return {"phase": phase, "percent": percent}


const CONSTRUCTION_PHASE_NAME_KEYS := {
	"setup_site": "building_construction_phase_setup_site",
	"clear_site": "building_construction_phase_clear_site",
	"build": "building_construction_phase_build",
	"finishing": "building_construction_phase_finishing_short",
}


func _refresh_construction_progress(building: Building) -> void:
	var phase_data := get_construction_phase_percent(building)
	var phase: String = phase_data["phase"]
	if phase == "":
		construction_phase_label.visible = false
		construction_progress_bar_margin.visible = false
		return
	var percent: float = phase_data["percent"]
	if phase == "finishing":
		# In finitura (2026-10-17): giorni passati sui giorni minimi, con quelli che mancano.
		construction_phase_label.visible = true
		construction_progress_bar_margin.visible = true
		construction_phase_label.text = tr("building_construction_phase_finishing").format({"days": BuildingLifecycleService.get_min_days_left(building)})
		construction_progress_bar.value = percent
		return
	var phase_name_key: String = CONSTRUCTION_PHASE_NAME_KEYS[phase]
	construction_phase_label.visible = true
	construction_progress_bar_margin.visible = true
	construction_phase_label.text = tr("building_construction_phase_label").format({
		"phase": tr(phase_name_key),
		"percent": int(round(percent)),
	})
	# Pulizia ferma per piante vive nel lotto (2026-10-04, ClearAction.has_live_plants): a capo nella stessa etichetta
	# (autowrap), il pannello non si allarga.
	if phase == "clear_site" and _has_live_plants_on_site(building):
		construction_phase_label.text += "\n" + tr("build_blocked_cut_trees_first")
	# Cantiere nel bosco (2026-10-18): prima del cantiere vero, il taglio.
	if building.awaiting_site_cut:
		construction_phase_label.text = tr("building_awaiting_site_cut").format({
			"cells": SiteCutService.cells_with_plants(GameSettings.active_world, building).size(),
		})
	construction_progress_bar.value = percent


# Fabbisogno materiale della fase SetupSite (2026-09-14, richiesta utente — testo arricchito
# dell'alert "in attesa di materiale" già esistente, vedi show_building sopra) — STESSA formula di
# SetupSiteAction.get_missing_material_quantity()/BuildingStorageService.can_accept (ramo cantiere),
# letta direttamente da BuildingRules.setup_site_material_name/setup_site_material_per_cell: questo
# pannello non ha un'istanza di SetupSiteAction a disposizione (solo il Building), nessuna
# duplicazione di STATO qui, solo della stessa formula pura già usata altrove (unica fonte di
# verità sul DATO, vedi il commento esteso su BuildingRules per il perché). Chiamata SOLO quando
# building.is_awaiting_material è già true (vedi show_building) — building.rules null resta
# comunque gestito difensivamente (0/"" innocuo, mai un crash), stesso principio già seguito
# ovunque in questo pannello per building.rules assente.
func _resolve_setup_site_material_shortage(building: Building) -> Dictionary:
	if building.rules == null:
		return {"quantity": 0, "material_display_name": ""}
	var material_name: String = building.rules.setup_site_material_name
	var required: int = building.rules.setup_site_material_per_cell * building.rules.required_space
	var stored_entry: Dictionary = building.stored_resources.get(material_name, {})
	var stored: int = int(stored_entry.get("quantity", 0))
	return {
		"quantity": max(required - stored, 0),
		"material_display_name": IconRegistry.get_resource_display_name(material_name),
	}


# Riga di un ordine (2026-10-04, ordini separati): icona del prodotto con i pezzi ancora dovuti (percentuale del ciclo
# nel tooltip), nome del pipottino troncato con i puntini (intero nel tooltip) o l'avviso di lavoratore mancante, e la X
# che annulla solo quell'ordine. Il nome si restringe, la riga non allarga mai il pannello.
var _production_orders_box: VBoxContainer = null


# `is_full` (2026-10-09): edificio con già production_concurrent_orders ordini in lavorazione — "Assegna" spento con il
# motivo nel tooltip, invece di aprire il mirino e poi rifiutare.
func _build_production_order_row(building: Building, order: Dictionary, is_full: bool = false) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var recipe := String(order["recipe"])
	var units := int(order["units"])
	var chip := _build_missing_material_chip(recipe, units)
	chip.tooltip_text = TooltipText.wrap(tr("building_production_status_item_tooltip").format({
		"resource": IconRegistry.get_resource_display_name(recipe), "quantity": units, "percent": int(order["percent"]),
	}))
	row.add_child(chip)
	var worker_name := String(order["worker_name"])
	var name_label := Label.new()
	name_label.text = worker_name if worker_name != "" else tr("building_assigned_worker_missing")
	name_label.tooltip_text = TooltipText.wrap(name_label.text)
	name_label.mouse_filter = Control.MOUSE_FILTER_PASS
	name_label.add_theme_font_size_override("font_size", 10)
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(name_label)
	var order_key := String(order["key"])
	# Ordine senza lavoratore (2026-10-04): pulsante "Assegna", piccolo e a larghezza fissa del testo; il nome accanto si
	# restringe, la riga non allarga il pannello.
	if worker_name == "":
		var assign_button := Button.new()
		assign_button.text = tr("building_assign_production_worker_button")
		assign_button.tooltip_text = TooltipText.wrap(tr("building_assign_production_worker_tooltip"))
		if is_full:
			assign_button.disabled = true
			assign_button.tooltip_text = TooltipText.wrap(tr("building_assign_production_worker_busy"))
		assign_button.focus_mode = Control.FOCUS_NONE
		assign_button.add_theme_font_size_override("font_size", 10)
		assign_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		assign_button.pressed.connect(func(): production_order_assign_requested.emit(building, order_key))
		row.add_child(assign_button)
	# Stessa X rossa della riga di stato (copia di production_cancel_button, stesso stile; flag 0 = senza i suoi
	# collegamenti, così non annulla tutto il lavoro dell'edificio).
	var cancel_button := production_cancel_button.duplicate(0) as Button
	cancel_button.visible = true
	cancel_button.tooltip_text = TooltipText.wrap(tr("building_cancel_production_order_tooltip"))
	cancel_button.pressed.connect(func(): production_order_cancel_requested.emit(building, order_key))
	row.add_child(cancel_button)
	return row


# Stato della produzione in corso (2026-09-27, richiesta utente — sezione Produzione della workstation):
#   - "In produzione:" con un'icona per ricetta con una Produce Task che ci lavora (pezzi ancora dovuti, percentuale
#     del ciclo nel tooltip) o "nulla", e la X di annullo se qualcuno ci lavora (stessa azione di work_cancel_requested);
#   - "Lavoratore assegnato: …" (chi ha una Produce Task qui, attiva o in coda) o "mancante";
#   - "Per questa produzione serve:" con le icone e le quantità mancanti delle ricette al lavoro, combustibile compreso
#     (ProductionService.get_missing_inputs_for_recipes/get_missing_fuel_for_recipes).
# Tutto nascosto per un edificio che non è una workstation completa.
func _refresh_production_status(
	building: Building, is_active_workstation: bool, production_orders: Array[Dictionary], working_recipes: Array[String]
) -> void:
	for child in production_status_items.get_children():
		child.queue_free()
	for child in production_needs_grid.get_children():
		child.queue_free()
	for child in _production_orders_box.get_children():
		_production_orders_box.remove_child(child)
		child.queue_free()
	production_status_row.visible = is_active_workstation
	_production_orders_box.visible = is_active_workstation and not production_orders.is_empty()
	# Ordini separati (2026-10-04): il lavoratore è sulla riga di ciascun ordine; la riga unica e la X comune spariscono.
	assigned_worker_label.visible = false
	production_cancel_button.visible = false
	if not is_active_workstation:
		production_needs_caption.visible = false
		production_needs_grid.visible = false
		return
	production_status_caption.text = tr("building_production_status_caption")
	if production_orders.is_empty():
		var none_label := Label.new()
		none_label.text = tr("building_production_status_none")
		none_label.add_theme_font_size_override("font_size", 10)
		production_status_items.add_child(none_label)
	# "Assegna" spento con l'edificio al completo (2026-10-09): ordini con un lavoratore = production_concurrent_orders.
	var working_count := 0
	for order in production_orders:
		if String(order["worker_name"]) != "":
			working_count += 1
	var is_full := ProductionService.has_max_concurrent_orders(building, working_count)
	for order in production_orders:
		_production_orders_box.add_child(_build_production_order_row(building, order, is_full))
	# Disponibili/richiesti per l'ordine intero (2026-09-29, richiesta utente — prima solo il mancante): ogni input delle
	# ricette in lavorazione (input × cicli ancora dovuti, disponibile = deposito + buffer, get_input_available) e il
	# combustibile, anche quando sono già coperti — la sezione resta visibile finché c'è una produzione in lavorazione
	# con materiali richiesti.
	var required_inputs: Dictionary = {}
	var reserved_inputs: Dictionary = {}
	var required_fuel := 0.0
	for recipe_name in working_recipes:
		var recipe_rules := CaloricCalculator.get_caloric_source_rules(recipe_name)
		if recipe_rules == null:
			continue
		var cycles := ProductionService.get_cycles_due(building, recipe_name)
		required_fuel += ProductionService.get_required_fuel(building, recipe_name) * cycles
		for input_name in recipe_rules.recipe_inputs.keys():
			var required: int = int(recipe_rules.recipe_inputs[input_name]) * cycles
			if required > 0:
				required_inputs[String(input_name)] = int(required_inputs.get(String(input_name), 0)) + required
				reserved_inputs[input_name] = int(reserved_inputs.get(input_name, 0)) + required
	var has_needs: bool = not required_inputs.is_empty() or required_fuel > 0.0
	production_needs_caption.visible = has_needs
	production_needs_grid.visible = has_needs
	if not has_needs:
		return
	production_needs_caption.text = tr("building_production_materials_caption")
	for resource_name in required_inputs.keys():
		var required: int = int(required_inputs[resource_name])
		# Materiali con opzioni (2026-11-15, passo 3): anche i sostituti presenti.
		var available: int = mini(floori(ProductionService.get_input_covered(building, resource_name) + 0.0001), required)
		production_needs_grid.add_child(_build_missing_material_chip(resource_name, available, "%d/%d" % [available, required],
			Color(1, 1, 1, 1), MaterialOptionsService.display_name(resource_name)))
	if required_fuel > 0.0:
		var available_fuel: float = minf(ProductionService.get_available_fuel(building, reserved_inputs), required_fuel)
		production_needs_grid.add_child(_build_fuel_chip(
			maxf(required_fuel - available_fuel, 0.0), "%s/%s" % [_format_fuel(available_fuel), _format_fuel(required_fuel)]
		))


# Chip del combustibile mancante (2026-09-27): "🔥" con il valore mancante; nel tooltip il valore e le risorse che
# fanno da combustibile (fuel_value > 0).
const FUEL_CHIP_COLOR := Color(0.55, 0.3, 0.12, 1.0)

# `amount_text` (2026-09-29): testo del chip, es. "3/10" (disponibile/richiesto); "" = il solo mancante, come prima.
# Il tooltip riporta sempre il mancante.
func _build_fuel_chip(missing_fuel: float, amount_text: String = "") -> Control:
	var shown_text: String = amount_text if amount_text != "" else _format_fuel(missing_fuel)
	var box := ColorRect.new()
	box.custom_minimum_size = Vector2(maxf(MISSING_MATERIAL_CHIP_SIZE, 6.0 * shown_text.length()), MISSING_MATERIAL_CHIP_SIZE)
	box.color = FUEL_CHIP_COLOR
	var fuel_names: Array[String] = []
	for resource_name in CaloricCalculator.list_secondary_resource_names():
		if ProductionService.get_fuel_value(resource_name) > 0.0:
			fuel_names.append(IconRegistry.get_resource_display_name(resource_name))
	box.tooltip_text = TooltipText.wrap(tr("building_awaiting_fuel_production_label").format({
		"amount": "%.1f" % missing_fuel,
		"fuels": ", ".join(fuel_names),
	}))
	var icon_label := Label.new()
	icon_label.text = "🔥"
	icon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	icon_label.anchor_right = 1.0
	icon_label.anchor_bottom = 1.0
	box.add_child(icon_label)
	var amount_label := Label.new()
	amount_label.text = shown_text
	amount_label.add_theme_font_size_override("font_size", 8)
	amount_label.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	amount_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 1))
	amount_label.add_theme_constant_override("shadow_offset_x", 1)
	amount_label.add_theme_constant_override("shadow_offset_y", 1)
	amount_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	amount_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	amount_label.anchor_right = 1.0
	amount_label.anchor_bottom = 1.0
	box.add_child(amount_label)
	return box


# "Produzione sospesa: Corda di fibre, 40% completata" (2026-09-24, richiesta utente) — una riga per
# ogni record senza Task che ci lavori; percentuale = lavoro del ciclo corrente
# (ProductionService.get_cycle_progress). Nascosta se non c'è nulla di sospeso.
# Valore combustibile a una cifra decimale, senza ".0" finale (stesso formato di prima nel chip).
static func _format_fuel(value: float) -> String:
	return ("%.1f" % value).trim_suffix(".0")


func _refresh_suspended_production(building: Building, suspended_recipes: Array[String]) -> void:
	suspended_production_label.visible = building.is_complete and not suspended_recipes.is_empty()
	if not suspended_production_label.visible:
		return
	var lines: Array[String] = []
	for recipe_name in suspended_recipes:
		lines.append(tr("building_production_suspended_label").format({
			"resource": IconRegistry.get_resource_display_name(recipe_name),
			"percent": int(round(ProductionService.get_suspended_progress(building, recipe_name) * 100.0)),
		}))
	suspended_production_label.text = "\n".join(lines)


# "Materiali consegnati" (2026-09-24, richiesta utente) — SOLO per una workstation senza storage
# (storage_slot_count <= 0): lì StorageGrid è nascosta e il materiale consegnato per le ricette
# (input e combustibile, anche di produzioni sospese) non comparirebbe altrimenti. Una chip per
# risorsa di stored_resources, stesso stile del buffer di uscita. Nascosta se vuota; per gli edifici
# CON storage quel contenuto è già nella StorageGrid.
# Cantiere (2026-09-27, richiesta utente): per un edificio non completo, con o senza storage, la stessa sezione
# mostra il materiale da costruzione consegnato (caption "Materiale consegnato") — la StorageGrid resta nascosta
# finché l'edificio non è completo, vedi _refresh_storage_grid.
func _refresh_delivered_materials(building: Building) -> void:
	for child in delivered_materials_grid.get_children():
		child.queue_free()
	var has_storage: bool = building.rules != null and building.rules.storage_slot_count > 0
	var is_workstation: bool = building.rules != null and building.rules.is_workstation
	var entries: Dictionary = {}
	for resource_name in building.stored_resources.keys():
		var quantity: int = int(building.stored_resources[resource_name].get("quantity", 0))
		if quantity > 0:
			entries[String(resource_name)] = quantity
	var is_site: bool = not building.is_complete
	# Cantiere (2026-09-29, richiesta utente): sempre, finché la fase non è completa, consegnato/richiesto per ogni
	# materiale della fase in corso (es. "11/100"), non solo quanto consegnato — anche durante i giri di rifornimento,
	# quando il cantiere non è "in attesa". Il messaggio arancione resta solo per l'attesa vera (show_building).
	if is_site:
		var requirements := _resolve_site_phase_requirements(building)
		delivered_materials_caption.visible = not requirements.is_empty()
		delivered_materials_grid.visible = not requirements.is_empty()
		if requirements.is_empty():
			return
		delivered_materials_caption.text = tr("building_site_materials_progress_caption")
		for resource_name in requirements.keys():
			var required: int = int(requirements[resource_name])
			# Materiali con opzioni (2026-11-15): conta anche i sostituti consegnati.
			var delivered: int = mini(floori(MaterialOptionsService.covered(entries, String(resource_name)) + 0.0001), required)
			# Materiale completo (2026-10-02, richiesta utente): numero in verde.
			var quantity_color: Color = MATERIAL_COMPLETE_COLOR if delivered >= required else Color(1, 1, 1, 1)
			delivered_materials_grid.add_child(
				_build_missing_material_chip(resource_name, delivered, "%d/%d" % [delivered, required], quantity_color,
					MaterialOptionsService.display_name(String(resource_name)))
			)
		return
	var show_section: bool = (is_workstation and not has_storage) and not entries.is_empty()
	delivered_materials_caption.visible = show_section
	delivered_materials_grid.visible = show_section
	if not show_section:
		return
	delivered_materials_caption.text = tr("building_site_delivered_materials_caption" if is_site else "building_delivered_materials_caption")
	for resource_name in entries.keys():
		delivered_materials_grid.add_child(_build_missing_material_chip(resource_name, int(entries[resource_name])))


# Materiali richiesti dalla fase in corso del cantiere: setup → il materiale di allestimento; sgombero e costruzione →
# required_materials (consegnabili già durante lo sgombero). {nome: quantità richiesta}, vuoto se nulla è richiesto.
func _resolve_site_phase_requirements(building: Building) -> Dictionary:
	var requirements: Dictionary = {}
	if building.rules == null:
		return requirements
	if _resolve_active_construction_phase(building) == "setup_site":
		var setup_required: int = building.rules.setup_site_material_per_cell * building.rules.required_space
		if building.rules.setup_site_material_name != "" and setup_required > 0:
			requirements[building.rules.setup_site_material_name] = setup_required
		return requirements
	for resource_name in building.rules.required_materials.keys():
		var required: int = int(building.rules.required_materials[resource_name])
		if required > 0:
			requirements[String(resource_name)] = required
	return requirements


# Chip singola: STESSO schema a 3 livelli (icona disegnata/emoji/iniziale) + sfondo colorato per
# risorsa + numero in basso a destra già usato da _build_storage_slot sopra — coerenza visiva tra
# "cosa manca" e "cosa c'è già in magazzino" invece di inventare un terzo stile. Più piccola dello
# slot storage (MISSING_MATERIAL_CHIP_SIZE < STORAGE_SLOT_SIZE): qui è un'indicazione secondaria,
# non la griglia principale del pannello. Nessuna barra di riempimento (non ha senso per una
# quantità mancante, che non ha una "capacità").
const MISSING_MATERIAL_CHIP_SIZE: float = 24.0

# `quantity_text` (2026-09-29): testo alternativo alla quantità, es. "11/100" (consegnato/richiesto) — il chip si
# allarga per contenerlo. "" = la sola quantità, come sempre. `quantity_color` (2026-10-02): colore del numero.
const MATERIAL_COMPLETE_COLOR := Color(0.45, 0.95, 0.45, 1.0)

# `shown_name` (2026-11-15, materiali con opzioni): nome nel tooltip al posto di quello della risorsa (es. "Corda di fibre /
# Corda di lino", MaterialOptionsService.display_name); "" = il nome della risorsa.
func _build_missing_material_chip(
	resource_name: String, quantity: int, quantity_text: String = "", quantity_color: Color = Color(1, 1, 1, 1),
	shown_name: String = ""
) -> Control:
	var box := ColorRect.new()
	var shown_text: String = quantity_text if quantity_text != "" else str(quantity)
	box.custom_minimum_size = Vector2(maxf(MISSING_MATERIAL_CHIP_SIZE, 6.0 * shown_text.length()), MISSING_MATERIAL_CHIP_SIZE)
	box.color = IconRegistry.get_resource_color(resource_name)
	# "%s (%s)" — STESSO formato già in uso in OptionChoiceDialog.gd per le voci dell'OptionButton,
	# non una nuova convenzione per il solo tooltip di questa chip.
	box.tooltip_text = TooltipText.wrap("%s (%s)" % [shown_name if shown_name != "" else IconRegistry.get_resource_display_name(resource_name), shown_text])

	var icon_node: Control = IconRegistry.get_resource_icon_node(resource_name)
	if icon_node != null:
		box.add_child(icon_node)
		icon_node.anchor_left = 0.0
		icon_node.anchor_top = 0.0
		icon_node.anchor_right = 1.0
		icon_node.anchor_bottom = 1.0
		icon_node.offset_left = 0.0
		icon_node.offset_top = 0.0
		icon_node.offset_right = 0.0
		icon_node.offset_bottom = 0.0
	else:
		var initial_label := Label.new()
		var icon_text: String = IconRegistry.get_resource_icon(resource_name)
		initial_label.text = icon_text if icon_text != "" else resource_name.substr(0, 1).to_upper()
		initial_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		initial_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		initial_label.anchor_right = 1.0
		initial_label.anchor_bottom = 1.0
		box.add_child(initial_label)

	var quantity_label := Label.new()
	quantity_label.text = shown_text
	quantity_label.add_theme_font_size_override("font_size", 8)
	quantity_label.add_theme_color_override("font_color", quantity_color)
	quantity_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 1))
	quantity_label.add_theme_constant_override("shadow_offset_x", 1)
	quantity_label.add_theme_constant_override("shadow_offset_y", 1)
	quantity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	quantity_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	quantity_label.anchor_right = 1.0
	quantity_label.anchor_bottom = 1.0
	box.add_child(quantity_label)

	return box


# Griglia delle ricette (2026-09-27, richiesta utente — sostituisce i bottoni "Produci …" e il campo Quantità): una
# icona per risorsa producibile presso questo edificio (ProductionService.get_producible_resources), RECIPE_GRID_COLUMNS
# per riga. Clic sinistro +1, destro −1 (mai sotto 0, mai sopra ProductionService.get_max_order_quantity); la quantità
# si legge sull'icona. Una ricetta alla volta: un ordine (Produce Task) contiene una sola ricetta, quindi dare +1 a
# un'altra ricetta azzera la precedente. Ogni cambio emette production_order_changed: GameScene apre (o aggiorna) la
# scelta del lavoratore con quantity > 0, la chiude con 0. Sotto la griglia la spunta "Consegna al magazzino".
#
# Icona spenta (2026-09-24, stesse regole dei vecchi bottoni) con il motivo nel tooltip: postazione già impegnata
# (Produce Task assegnate arrivate a ProductionService.get_max_concurrent_orders) e/o buffer di uscita senza posto per un
# ciclo di QUESTA ricetta. Il tooltip di ogni icona ha nome, ingredienti, combustibile, lavoro e attrezzi richiesti.
# 5 (2026-10-31, richiesta utente): con icone da 32 px nella larghezza del pannello ce ne stanno 5.
const RECIPE_GRID_COLUMNS: int = 5
const RECIPE_ICON_SIZE: float = 32.0
const RECIPE_SELECTED_BORDER_COLOR := Color(1.0, 0.85, 0.2, 1.0)

func _refresh_production_recipes(building: Building, production_claimant_names: Array[String]) -> void:
	for child in production_recipes_container.get_children():
		child.queue_free()
	_last_production_claimant_names = production_claimant_names
	var producible := ProductionService.get_producible_resources(building)
	production_separator.visible = not producible.is_empty()
	production_recipes_caption.visible = not producible.is_empty()
	production_recipes_container.visible = not producible.is_empty()
	production_recipes_caption.text = tr("building_production_recipes_caption")
	if producible.is_empty():
		return

	if _order_quantity_building_id != building.id:
		_order_quantity_building_id = building.id
		_order_recipe = ""
		_order_quantity = 0
		_order_deliver = UserOptions.production_delivery_default
		_order_keep_for_building = false
	var max_quantity := ProductionService.get_max_order_quantity(building)
	if not producible.has(_order_recipe):
		_order_recipe = ""
		_order_quantity = 0
	_order_quantity = clampi(_order_quantity, 0, max_quantity)
	# Senza un ordine in preparazione la spunta parte dal valore dell'edificio (2026-11-16, Building.production_deliver),
	# o dal predefinito delle Opzioni se l'edificio non ne ha uno suo.
	# "Tieni per l'edificio" accesa la tiene spenta (spunte esclusive).
	if (_order_quantity == 0 or _order_deliver_from_building) and not _order_keep_for_building:
		_order_deliver = building.deliver_to_warehouse_or(UserOptions.production_delivery_default)
	_order_deliver_from_building = false

	var grid := GridContainer.new()
	grid.columns = RECIPE_GRID_COLUMNS
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	production_recipes_container.add_child(grid)
	var is_busy := not _production_queue_mode and ProductionService.has_max_concurrent_orders(building, production_claimant_names.size())
	for resource_name in producible:
		var disabled_reasons: Array[String] = []
		if is_busy:
			# Un nome per ordine (2026-10-04): lo stesso pipottino con due ordini compare una volta.
			var busy_names: Array[String] = []
			for claimant_name in production_claimant_names:
				if not busy_names.has(claimant_name):
					busy_names.append(claimant_name)
			disabled_reasons.append(tr("produce_recipe_disabled_busy").format({"workers": ", ".join(busy_names)}))
		# Buffer di uscita pieno (2026-09-23, richiesta utente): nessuna nuova assegnazione finché il
		# prodotto non viene ritirato.
		if not ProductionService.has_output_room(building, resource_name):
			disabled_reasons.append(tr("produce_recipe_disabled_output_full"))
		# Coda dell'edificio piena (2026-10-09, solo con l'idea): production_max_orders ordini in tutto. Resta accesa la
		# ricetta dell'ordine in preparazione, i cui clic ne cambiano la quantità senza crearne un altro.
		if _production_queue_mode and ProductionService.has_max_orders(building) \
				and not (resource_name == _order_recipe and _order_quantity > 0):
			disabled_reasons.append(tr("produce_recipe_disabled_queue_full"))
		var quantity: int = _order_quantity if resource_name == _order_recipe else 0
		grid.add_child(_build_recipe_icon(building, resource_name, quantity, max_quantity, disabled_reasons))

	var deliver_check_box := CheckBox.new()
	deliver_check_box.text = tr("produce_deliver_checkbox")
	deliver_check_box.add_theme_font_size_override("font_size", 10)
	deliver_check_box.button_pressed = _order_deliver
	var keep_check_box := CheckBox.new()
	deliver_check_box.toggled.connect(func(pressed: bool) -> void:
		_order_deliver = pressed
		# La scelta resta all'edificio per gli ordini dopo (2026-11-16, richiesta utente — niente tasto per tornare al
		# predefinito: una volta toccata, la spunta è sua).
		if _current_building != null:
			production_deliver_changed.emit(_current_building, 1 if pressed else 0)
		# Spunte esclusive (2026-10-04): consegnare al magazzino toglie "Tieni per l'edificio".
		if pressed and _order_keep_for_building:
			_order_keep_for_building = false
			keep_check_box.set_pressed_no_signal(false)
		# Ordine già in preparazione: la scelta del lavoratore riceve la spunta aggiornata.
		if _order_quantity > 0 and _current_building != null:
			production_order_changed.emit(_current_building, _order_recipe, _order_quantity, _order_deliver, _order_keep_for_building)
	)
	production_recipes_container.add_child(deliver_check_box)
	# "Tieni per l'edificio" (2026-10-04, Attrezzeria): i pezzi finiti che sono attrezzi vanno nell'Attrezzeria se c'è
	# posto. Esclusiva con "Consegna al magazzino". Dal 2026-10-08 compare solo se la ricetta scelta fa un attrezzo E
	# l'Attrezzeria ha posto per lui (BuildingToolkitService.can_add: tipo presente con pezzi liberi, o tipo libero) e, dal
	# 2026-10-08, solo se l'attrezzo serve a una ricetta dell'edificio (is_accepted_tool, controllo dentro can_add);
	# nascosta = spenta, "Porta al deposito" resta com'è.
	keep_check_box.visible = BuildingToolkitService.can_add(building, _order_recipe)
	keep_check_box.text = tr("produce_keep_for_building_checkbox")
	keep_check_box.tooltip_text = TooltipText.wrap(tr("produce_keep_for_building_tooltip"))
	keep_check_box.add_theme_font_size_override("font_size", 10)
	if not keep_check_box.visible:
		_order_keep_for_building = false
	keep_check_box.button_pressed = _order_keep_for_building
	keep_check_box.toggled.connect(func(pressed: bool) -> void:
		_order_keep_for_building = pressed
		if pressed and _order_deliver:
			_order_deliver = false
			deliver_check_box.set_pressed_no_signal(false)
		if _order_quantity > 0 and _current_building != null:
			production_order_changed.emit(_current_building, _order_recipe, _order_quantity, _order_deliver, _order_keep_for_building)
		_update_order_output_warning(building)
	)
	production_recipes_container.add_child(keep_check_box)
	# Avviso dell'ordine (2026-10-08): va a capo, il pannello non si allarga.
	_order_output_warning_label = Label.new()
	_order_output_warning_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_order_output_warning_label.custom_minimum_size.x = 0.0
	_order_output_warning_label.add_theme_font_size_override("font_size", 10)
	_order_output_warning_label.add_theme_color_override("font_color", ORDER_OUTPUT_WARNING_COLOR)
	production_recipes_container.add_child(_order_output_warning_label)
	deliver_check_box.toggled.connect(func(_pressed: bool) -> void: _update_order_output_warning(building))
	_update_order_output_warning(building)


# Avviso "Uscita piena: si fermerà dopo N" (2026-10-08, richiesta utente): con "Porta al deposito" spenta e i pezzi
# ordinati oltre i posti liberi nei Prodotti finiti (più, con "Tieni per l'edificio" accesa, i posti liberi
# nell'Attrezzeria per quell'attrezzo). Solo un avviso: l'ordine si può dare lo stesso. Con "Porta al deposito" accesa il
# pipottino porta via i pezzi a metà ordine (ProduceAction, consegna a metà ordine): nessun avviso.
func _update_order_output_warning(building: Building) -> void:
	if _order_output_warning_label == null or not is_instance_valid(_order_output_warning_label):
		return
	var should_warn := false
	var free_places := 0
	if building != null and _order_recipe != "" and _order_quantity > 0 and not _order_deliver:
		free_places = maxi(ProductionService.get_output_capacity(building) - ProductionService.get_output_used(building), 0)
		if _order_keep_for_building:
			free_places += BuildingToolkitService.get_free_units_for(building, _order_recipe)
		should_warn = _order_quantity > free_places
	_order_output_warning_label.visible = should_warn
	_order_output_warning_label.text = tr("produce_output_full_warning").format({"count": free_places}) if should_warn else ""


# Ordini in coda (2026-10-09): chiamata da GameScene prima di ogni show_building. `enabled` = idea dell'assegnazione
# completata; con lei la ricetta e la quantità della griglia sono quelle dell'ordine in coda creato da questo pannello
# per `building_id` (`recipe` "" / `units` 0 = nessuno, o già preso da un pipottino). Cambiando edificio le spunte
# ripartono dal default, come senza l'idea.
func set_production_queue_mode(enabled: bool, building_id: int = -1, recipe: String = "", units: int = 0) -> void:
	_production_queue_mode = enabled
	if not enabled:
		return
	if _order_quantity_building_id != building_id:
		# Il valore dell'edificio si legge alla ricostruzione della griglia (qui c'è solo l'id).
		_order_deliver_from_building = true
		_order_keep_for_building = false
	_order_quantity_building_id = building_id
	_order_recipe = recipe if units > 0 else ""
	_order_quantity = maxi(units, 0) if recipe != "" else 0


# Suggerimento "come assegnarlo" (2026-10-09): `queue_enabled` = idea dell'assegnazione completata; `locked` = il lavoro
# dell'edificio (cantiere, miglioramento o demolizione) è bloccato in coda. Chiamata da GameScene prima di show_building.
func set_assign_hint_state(queue_enabled: bool, locked: bool) -> void:
	_assign_hint_queue_enabled = queue_enabled
	_assign_hint_locked = locked


# Riporta l'ordine in preparazione a 0 (2026-09-27): chiamata da GameScene dopo l'assegnazione o quando si esce dalla
# scelta del lavoratore senza sceglierne uno. Ricostruisce la griglia se il pannello mostra un edificio.
func reset_production_order() -> void:
	_order_recipe = ""
	_order_quantity = 0
	if _current_building != null and visible:
		_refresh_production_recipes(_current_building, _last_production_claimant_names)


# Icona di una ricetta nella griglia: stesso stile delle altre chip (icona della risorsa su fondo colorato), la
# quantità ordinata in basso a destra (solo se > 0) e un bordo evidenziato sulla ricetta dell'ordine in preparazione.
func _build_recipe_icon(
	building: Building, resource_name: String, quantity: int, max_quantity: int, disabled_reasons: Array[String]
) -> Control:
	var box := _build_missing_material_chip(resource_name, quantity)
	box.custom_minimum_size = Vector2(RECIPE_ICON_SIZE, RECIPE_ICON_SIZE)
	# La chip mostra sempre il numero: qui solo se l'icona fa parte dell'ordine.
	for child in box.get_children():
		if child is Label and (child as Label).text == str(quantity) and (child as Label).horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
			(child as Label).visible = quantity > 0
			(child as Label).add_theme_font_size_override("font_size", 11)
	if quantity > 0:
		var border := ReferenceRect.new()
		border.border_color = RECIPE_SELECTED_BORDER_COLOR
		border.border_width = 2.0
		border.editor_only = false
		border.mouse_filter = Control.MOUSE_FILTER_IGNORE
		border.anchor_right = 1.0
		border.anchor_bottom = 1.0
		box.add_child(border)
	var tooltip_lines: Array[String] = [_describe_recipe(building, resource_name)]
	if not disabled_reasons.is_empty():
		tooltip_lines.append("\n".join(disabled_reasons))
	box.tooltip_text = TooltipText.wrap("\n".join(tooltip_lines))
	if not disabled_reasons.is_empty():
		box.modulate = Color(1, 1, 1, 0.4)
		return box
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	box.gui_input.connect(func(event: InputEvent) -> void:
		if not (event is InputEventMouseButton) or not event.pressed:
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			_change_production_order(building, resource_name, 1, max_quantity)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			accept_event()
			_change_production_order(building, resource_name, -1, max_quantity)
	)
	return box


# +1/−1 sull'ordine: un'altra ricetta azzera la precedente (un ordine contiene una sola ricetta). Emette
# production_order_changed e ricostruisce la griglia.
func _change_production_order(building: Building, resource_name: String, delta: int, max_quantity: int) -> void:
	if resource_name != _order_recipe:
		if delta < 0:
			return
		_order_recipe = resource_name
		_order_quantity = 0
	# A cicli interi (2026-10-18, richiesta utente): ogni clic vale i pezzi di un ciclo della ricetta (la legna da ardere
	# 10 alla volta: da un tronco ne escono 10), tetto arrotondato al ciclo sotto (mai sotto un ciclo).
	var recipe_rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	var step: int = maxi(recipe_rules.recipe_output_quantity, 1) if recipe_rules != null else 1
	var max_by_cycles: int = maxi((max_quantity / step) * step, step)
	_order_quantity = clampi(_order_quantity + delta * step, 0, max_by_cycles)
	if _order_quantity == 0:
		_order_recipe = ""
	# "Tieni per l'edificio" vale solo per un attrezzo con posto nell'Attrezzeria (2026-10-08): spenta prima di avvisare.
	if not BuildingToolkitService.can_add(building, _order_recipe):
		_order_keep_for_building = false
	production_order_changed.emit(building, resource_name, _order_quantity, _order_deliver, _order_keep_for_building)
	_refresh_production_recipes(building, _last_production_claimant_names)


# Tooltip di una ricetta: nome, ingredienti con quantità, combustibile (con il moltiplicatore della postazione), lavoro
# (idem) e attrezzi richiesti.
func _describe_recipe(building: Building, resource_name: String) -> String:
	var recipe_rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	var lines: Array[String] = [IconRegistry.get_resource_display_name(resource_name)]
	if recipe_rules == null:
		return lines[0]
	var inputs: Array[String] = []
	for input_name in recipe_rules.recipe_inputs.keys():
		# Materiali con opzioni (2026-11-15): anche il sostituto, se già disponibile.
		inputs.append("%d %s" % [int(recipe_rules.recipe_inputs[input_name]), MaterialOptionsService.display_name(String(input_name))])
	lines.append(tr("recipe_tooltip_ingredients").format({"items": ", ".join(inputs) if not inputs.is_empty() else "-"}))
	var fuel := ProductionService.get_required_fuel(building, resource_name)
	if fuel > 0.0:
		lines.append(tr("recipe_tooltip_fuel").format({"amount": ("%.1f" % fuel).trim_suffix(".0")}))
	lines.append(tr("recipe_tooltip_labor").format({"labor": int(round(ProductionService.get_required_labor(building, resource_name)))}))
	if not recipe_rules.recipe_required_tool_categories.is_empty():
		var tools: Array[String] = []
		for category in recipe_rules.recipe_required_tool_categories:
			tools.append(tr("tool_category_" + String(TaskTypes.ToolCategory.keys()[category]).to_lower()))
		lines.append(tr("recipe_tooltip_tools").format({"tools": ", ".join(tools)}))
	return "\n".join(lines)


# Buffer di uscita della produzione (2026-09-23, richiesta utente): "Prodotti: {used}/{capacity}",
# una chip per risorsa (stesso stile delle chip "materiale mancante") e l'avviso di buffer pieno
# quando blocca la produzione in corso (ProductionService.is_output_blocking). Tutto nascosto per un
# edificio senza buffer. Ricostruita da zero ad ogni show_building, come le altre griglie.
# Una riga per ogni voce dello storage in avanzamento automatico, sempre visibile (2026-10-03, essiccatoio): risorsa,
# Solo "nulla" quando non c'è niente in essiccazione: i giorni di ogni slot stanno sulla sua icona (2026-11-08, richiesta utente,
# _add_auto_days_marker) e nel suo tooltip.
func _refresh_auto_progress(building: Building, show_section: bool) -> void:
	var drying := false
	if show_section:
		for resource_name in building.stored_resources.keys():
			if ProductionService.is_auto_progress_input(building, String(resource_name)):
				drying = true
				break
	auto_progress_label.visible = show_section and not drying
	auto_progress_label.text = tr("building_auto_progress_none")


func _refresh_output_buffer(building: Building) -> void:
	for child in output_buffer_grid.get_children():
		child.queue_free()
	var capacity := ProductionService.get_output_capacity(building)
	var has_buffer: bool = capacity > 0
	# Titolo e icone solo con almeno un prodotto (2026-10-05, richiesta utente): dove finiscono i prodotti lo dice la riga
	# del blocco Info (building_info_output_*). L'avviso "pieni" resta indipendente.
	var has_products: bool = has_buffer and not building.production_output.is_empty()
	output_buffer_caption.visible = has_products
	output_buffer_grid.visible = has_products
	output_buffer_full_label.visible = has_buffer and ProductionService.is_output_blocking(building)
	if not has_buffer:
		return
	output_buffer_caption.text = tr("building_output_buffer_caption").format({
		"used": ProductionService.get_output_used(building),
		"capacity": capacity,
	})
	for output_name in building.production_output.keys():
		var output_chip := _build_missing_material_chip(String(output_name), int(building.production_output[output_name]))
		_make_toolkit_deposit_target(output_chip, String(output_name), true)
		output_buffer_grid.add_child(output_chip)
	output_buffer_full_label.text = tr("building_output_buffer_full")


# Ricostruita per intero ad ogni show_building (stesso principio "rebuild da zero" già in uso
# ovunque nel progetto per contenuto derivato, es. MicroCellRenderer._rebuild_pebble_multimeshes) —
# nessuna logica di aggiornamento incrementale slot-per-slot, il costo è trascurabile (al più
# storage_slot_count nodi, oggi 4-9). Nascosta del tutto per un edificio senza storage
# (storage_slot_count <= 0, es. Pebble Circle) — nessuna griglia vuota fuorviante per un edificio
# che non può mai stoccare nulla.
func _refresh_storage_grid(building: Building) -> void:
	for child in storage_grid.get_children():
		child.queue_free()

	var slot_count: int = building.rules.storage_slot_count if building.rules != null else 0
	# Solo a edificio completo (2026-09-27, richiesta utente): su un cantiere stored_resources contiene il materiale
	# da costruzione consegnato, mostrato come "Materiale consegnato" da _refresh_delivered_materials.
	if slot_count <= 0 or not building.is_complete:
		storage_caption.visible = false
		storage_grid.visible = false
		_refresh_banquet_storage_summary(null)
		return

	storage_caption.visible = true
	storage_grid.visible = true
	# Colonne (2026-10-31, richiesta utente): al massimo STORAGE_GRID_MAX_COLUMNS per riga, righe bilanciate — 4x2 per 8,
	# 5+4 per 9, 3x2 per 6, 4 in riga per 4. Regola generica per qualunque slot_count, nessuna configurazione per tipo.
	# (La riga unica provata il 2026-09-27 allargava troppo il pannello: il tetto per riga lo evita.)
	var storage_rows := int(ceil(float(slot_count) / float(STORAGE_GRID_MAX_COLUMNS)))
	storage_grid.columns = max(int(ceil(float(slot_count) / float(maxi(storage_rows, 1)))), 1)

	# Danneggiato (2026-10-10, passo 2): slot effettivi (BuildingStorageService.get_slot_count); quelli oltre che contengono
	# ancora qualcosa restano visibili, segnati come fuori capienza. Colonne sempre dagli slot del tipo: la griglia non
	# cambia forma né si allarga.
	var effective_slots: int = BuildingStorageService.get_slot_count(building)
	var breakdown: Array = BuildingStorageService.get_slot_breakdown(building)
	# Pagliaio (2026-12-09, HaystackSlotService): ogni slot al suo posto (paglia, fieno, libero), vuoti compresi, sopra la
	# sua tendina.
	var haystack := HaystackSlotService.applies(building)
	if haystack:
		breakdown = HaystackSlotService.arrange(GameSettings.active_game_data, building, breakdown)
	# Tettoia dell'acqua (2026-11-06): una giara per posto, ognuna con la sua acqua (stesso ordine della griglia).
	var shelter_waters: Array[int] = []
	if WaterJarService.is_shelter(building):
		shelter_waters = WaterJarService.shelter_jar_waters(building)
	for i in range(maxi(effective_slots, mini(breakdown.size(), slot_count))):
		var slot_data: Dictionary = breakdown[i] if i < breakdown.size() else {}
		var slot := _build_storage_slot(slot_data)
		if i < shelter_waters.size() and String(slot_data.get("resource_name", "")) == WaterJarService.JAR:
			var slot_water: Array[int] = [shelter_waters[i]]
			WaterJarService.decorate_jar_box(slot, slot_water)
		if i >= effective_slots and not (haystack and slot_data.is_empty()):
			_mark_slot_over_capacity(slot)
		if haystack and i < HaystackSlotService.SLOT_COUNT:
			var target := building
			storage_grid.add_child(HaystackSlotPicker.column(slot, HaystackSlotPicker.button(GameSettings.active_game_data,
				building, i, func(index: int, choice: String) -> void:
					haystack_slot_changed.emit(target, index, choice))))
			continue
		storage_grid.add_child(slot)
	_refresh_banquet_storage_summary(building)




# Sotto la griglia del deposito di un edificio con banchetto (2026-10-17, lo spiazzo): calorie raccolte sulla soglia e
# combustibile sul falò (SocialRiteService.get_banquet_storage_summary). Etichetta creata alla prima volta.
var _banquet_storage_summary: Label = null


func _refresh_banquet_storage_summary(building: Building) -> void:
	var summary := SocialRiteService.get_banquet_storage_summary(building)
	if summary.is_empty():
		if _banquet_storage_summary != null:
			_banquet_storage_summary.visible = false
		return
	if _banquet_storage_summary == null:
		_banquet_storage_summary = Label.new()
		_banquet_storage_summary.add_theme_font_size_override("font_size", 10)
		_banquet_storage_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(_banquet_storage_summary)
		move_child(_banquet_storage_summary, storage_grid.get_index() + 1)
	_banquet_storage_summary.visible = true
	_banquet_storage_summary.text = tr("building_feast_storage_summary").format({
		"calories": roundi(float(summary["calories"])), "threshold": int(summary["threshold"]),
		"fuel": roundi(float(summary["fuel"])), "fuel_needed": roundi(float(summary["fuel_needed"])),
	})


# slot_data vuoto ({}) = slot libero — riquadro grigio spento, nessuna icona/testo/tooltip. Slot
# occupato ({"resource_name","quantity","space_used","space_capacity"}, vedi BuildingStorageService.
# get_slot_breakdown): stesso schema icona a 3 livelli (disegnata/emoji/iniziale) già in uso per
# HumanIndividualInfoPanel._update_carried_resource_box, qui riletto da IconRegistry invece di
# duplicato — colore di sfondo/nome tooltip risolti dalla STESSA fonte (IconRegistry.
# get_resource_color/get_resource_display_name), quindi una risorsa ha sempre lo stesso colore/nome
# sia nello zaino individuo che qui.
#
# quantity/tooltip/serbatoietto (2026-09-10, richiesta utente — "se deposito 4 bastoni, mi dice
# 40/100... avrebbe più senso indicare il numero degli oggetti"): la scritta grande sull'icona ora
# mostra `quantity` (numero di oggetti, non più lo spazio occupato); il tooltip resta il solo nome
# risorsa (un tentativo intermedio ci aveva aggiunto anche spazio/capacità, tolto su richiesta
# esplicita — quell'informazione si legge dalla barra sotto); una striscia verticale
# ("serbatoietto", STORAGE_SLOT_FILL_BAR_*) sul bordo destro dello slot mostra il livello di
# riempimento a colpo d'occhio senza dover leggere numeri — vedi sotto per l'ordine esatto in cui
# questi elementi vengono aggiunti a `box` (il numero è ristretto di STORAGE_SLOT_FILL_BAR_WIDTH sul
# lato destro apposta per non finire coperto dalla barra, disegnata per ultima/sopra).
# Slot oltre la capienza effettiva (edificio danneggiato): tinta rossastra e motivo nel tooltip.
func _mark_slot_over_capacity(slot: Control) -> void:
	slot.modulate = STORAGE_SLOT_OVER_CAPACITY_MODULATE
	slot.tooltip_text = TooltipText.wrap(("%s\n%s" % [slot.tooltip_text, tr("storage_slot_over_capacity_tooltip")]) if slot.tooltip_text != "" \
		else tr("storage_slot_over_capacity_tooltip"))


func _build_storage_slot(slot_data: Dictionary) -> Control:
	var box := ColorRect.new()
	box.custom_minimum_size = Vector2(STORAGE_SLOT_SIZE, STORAGE_SLOT_SIZE)

	if slot_data.is_empty():
		box.color = EMPTY_STORAGE_SLOT_COLOR
		return box

	var resource_name: String = String(slot_data["resource_name"])
	var space_used: int = int(slot_data["space_used"])
	var space_capacity: int = int(slot_data["space_capacity"])
	box.color = IconRegistry.get_resource_color(resource_name)
	# Tooltip TORNATO al solo nome risorsa (2026-09-10, richiesta utente — "tooltip togli 80/100,
	# lascia solo il nome della risorsa": lo spazio occupato/capacità restano leggibili dalla barra
	# di riempimento sotto, non serve più ripeterli anche qui).
	box.tooltip_text = TooltipText.wrap(IconRegistry.get_resource_display_name(resource_name))
	# Avanzamento automatico (2026-10-03, essiccazione passo 2): giorni mancanti alla trasformazione.
	if slot_data.has("auto_days_left"):
		var auto_days: int = int(slot_data["auto_days_left"])
		box.tooltip_text = TooltipText.wrap("%s ×%d\n%s" % [
			IconRegistry.get_resource_display_name(resource_name), int(slot_data["quantity"]),
			tr("storage_slot_auto_progress_tooltip").format({"days": auto_days}) if auto_days > 0 else tr("storage_slot_auto_progress_ready_tooltip"),
		])

	var icon_node: Control = IconRegistry.get_resource_icon_node(resource_name)
	if icon_node != null:
		box.add_child(icon_node)
		# PRESET_FULL_RECT via ancore+offset DIRETTI (stesso bugfix già documentato in
		# IconButtonRow.configure_slot/HumanIndividualInfoPanel._update_carried_resource_box per
		# queste stesse icone: il preset di default userebbe la minimum size del figlio, zero per
		# un Control senza testo/figli come queste icone).
		icon_node.anchor_left = 0.0
		icon_node.anchor_top = 0.0
		icon_node.anchor_right = 1.0
		icon_node.anchor_bottom = 1.0
		icon_node.offset_left = 0.0
		icon_node.offset_top = 0.0
		icon_node.offset_right = 0.0
		icon_node.offset_bottom = 0.0
	else:
		var initial_label := Label.new()
		var icon_text: String = IconRegistry.get_resource_icon(resource_name)
		initial_label.text = icon_text if icon_text != "" else resource_name.substr(0, 1).to_upper()
		initial_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		initial_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		initial_label.anchor_right = 1.0
		initial_label.anchor_bottom = 1.0
		box.add_child(initial_label)

	# Quantità di OGGETTI in questo slot (2026-09-10, richiesta utente — "avrebbe più senso indicare
	# il numero degli oggetti": prima qui c'era lo spazio occupato "80/100", che si leggeva come "80
	# bastoni" anche quando erano solo 4 — RIMPIAZZATO, non affiancato: lo spazio ora si legge dalla
	# barra di riempimento sotto) — basso a destra, stesso trattamento ombra/colore di
	# CarriedResourceBox/QuantityLabel in HumanIndividualInfoPanel.tscn per coerenza visiva tra i due
	# riquadri risorsa del progetto.
	#
	# offset_right = -STORAGE_SLOT_FILL_BAR_WIDTH (BUGFIX 2026-09-10, richiesta utente — "non hai
	# messo il numero di oggetti sopra l'icona": era presente ma INVISIBILE, la barra di riempimento
	# sotto viene disegnata DOPO — quindi SOPRA nell'ordine di disegno — e occupa esattamente lo
	# stesso angolo in basso a destra dove il numero era ancorato, coprendolo. Restringere il rect
	# del label di STORAGE_SLOT_FILL_BAR_WIDTH sul lato destro libera esattamente lo spazio dov'è la
	# barra, così i due elementi convivono senza sovrapporsi.
	var quantity_label := Label.new()
	quantity_label.text = str(int(slot_data["quantity"]))
	quantity_label.add_theme_font_size_override("font_size", 8)
	quantity_label.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	quantity_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 1))
	quantity_label.add_theme_constant_override("shadow_offset_x", 1)
	quantity_label.add_theme_constant_override("shadow_offset_y", 1)
	quantity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	quantity_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	quantity_label.anchor_right = 1.0
	quantity_label.anchor_bottom = 1.0
	quantity_label.offset_right = -STORAGE_SLOT_FILL_BAR_WIDTH
	box.add_child(quantity_label)

	# "Serbatoietto" di riempimento (2026-09-10, richiesta utente, opzione scelta esplicitamente tra
	# le due proposte) — vedi le costanti STORAGE_SLOT_FILL_BAR_* in testa al file per il principio.
	# Aggiunto PER ULTIMO (sopra icona/quantity_label nell'ordine di disegno) così resta sempre
	# visibile sul bordo destro invece di finire coperto.
	var fill_bar_track := ColorRect.new()
	fill_bar_track.color = STORAGE_SLOT_FILL_BAR_TRACK_COLOR
	fill_bar_track.size = Vector2(STORAGE_SLOT_FILL_BAR_WIDTH, STORAGE_SLOT_SIZE)
	fill_bar_track.position = Vector2(STORAGE_SLOT_SIZE - STORAGE_SLOT_FILL_BAR_WIDTH, 0.0)
	fill_bar_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(fill_bar_track)

	var fill_ratio: float = clampf(float(space_used) / float(space_capacity), 0.0, 1.0) if space_capacity > 0 else 0.0
	var fill_height: float = STORAGE_SLOT_SIZE * fill_ratio
	var fill_bar_fill := ColorRect.new()
	fill_bar_fill.color = STORAGE_SLOT_FILL_BAR_FILL_COLOR
	fill_bar_fill.size = Vector2(STORAGE_SLOT_FILL_BAR_WIDTH, fill_height)
	fill_bar_fill.position = Vector2(STORAGE_SLOT_SIZE - STORAGE_SLOT_FILL_BAR_WIDTH, STORAGE_SLOT_SIZE - fill_height)
	fill_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(fill_bar_fill)

	if slot_data.has("auto_days_left"):
		_add_auto_days_marker(box, int(slot_data["auto_days_left"]))
	_make_toolkit_deposit_target(box, resource_name, false)
	return box


# Giorni di essiccazione sull'icona dello slot (2026-11-08, richiesta utente): numero in alto a sinistra, più grande di quello
# della quantità; slot già pronto ma senza posto per il prodotto: una spunta disegnata.
func _add_auto_days_marker(box: Control, days_left: int) -> void:
	if days_left > 0:
		var days_label := Label.new()
		days_label.text = tr("storage_slot_auto_days_short").format({"days": days_left})
		days_label.add_theme_font_size_override("font_size", 13)
		days_label.add_theme_color_override("font_color", Color(1, 1, 1, 1))
		days_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
		days_label.add_theme_constant_override("outline_size", 4)
		days_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		days_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		days_label.position = Vector2(1.0, -2.0)
		days_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(days_label)
		return
	var check_points := PackedVector2Array([Vector2(7, 16), Vector2(12, 22), Vector2(22, 9)])
	for pass_style in [[5.0, Color(0, 0, 0, 1)], [2.5, Color(0.55, 1.0, 0.55, 1)]]:
		var check_line := Line2D.new()
		check_line.points = check_points
		check_line.width = float(pass_style[0])
		check_line.default_color = pass_style[1]
		box.add_child(check_line)


# Attrezzeria (2026-10-04): un attrezzo nel magazzino o nei prodotti finiti di un edificio con l'Attrezzeria diventa
# cliccabile (clic sinistro, prima nessuna azione su queste icone): un pezzo passa nell'Attrezzeria. Riga nel tooltip.
func _make_toolkit_deposit_target(box: Control, resource_name: String, from_output: bool) -> void:
	var building := _current_building
	# Solo gli attrezzi che servono alle ricette dell'edificio (2026-10-08, BuildingToolkitService.is_accepted_tool): gli
	# altri (armi, attrezzi che nessuna sua ricetta usa) non diventano cliccabili.
	if not BuildingToolkitService.is_accepted_tool(building, resource_name):
		return
	box.tooltip_text += "\n" + tr("toolkit_click_to_store")
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	box.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			toolkit_deposit_requested.emit(building, resource_name, from_output)
	)


# Tooltip di un'icona dell'Attrezzeria (2026-10-04): "Nome · N pezzi", "In uso: u su max" (il pezzo più consumato),
# "Di scorta: …" per gli altri (il numero e il valore pieno se tutti nuovi, altrimenti gli usi di ciascuno; assente con
# un pezzo solo) e cosa fa il clic. `uses_list`: usi rimasti di ogni pezzo, dal più consumato. `click_line` (2026-11-14,
# contenitori) sostituisce la riga del clic.
func _toolkit_tooltip(tool_name: String, quantity: int, uses_list: Array[int], max_uses: int, click_line: String = "",
		max_units: int = 0) -> String:
	var lines: Array[String] = []
	var display_name := IconRegistry.get_resource_display_name(tool_name)
	lines.append(tr("toolkit_tooltip_count_one" if quantity == 1 else "toolkit_tooltip_count").format({"name": display_name, "count": quantity}))
	if max_units > 0:
		lines.append(tr("toolkit_tooltip_max").format({"max": max_units}))
	if not uses_list.is_empty():
		lines.append(tr("toolkit_tooltip_in_use").format({"uses": uses_list[0], "max": max_uses}))
	if uses_list.size() > 1:
		var spare := uses_list.slice(1)
		var all_new := true
		for uses in spare:
			if int(uses) < max_uses:
				all_new = false
		var spare_text := ""
		if all_new:
			spare_text = tr("toolkit_tooltip_uses_of").format({"uses": max_uses, "max": max_uses})
		else:
			var parts: PackedStringArray = []
			for uses in spare:
				parts.append(tr("toolkit_tooltip_uses_of").format({"uses": int(uses), "max": max_uses}))
			spare_text = ", ".join(parts)
		lines.append(tr("toolkit_tooltip_spare").format({"count": spare.size(), "uses": spare_text}))
	if click_line != "":
		lines.append(click_line)
	else:
		lines.append(tr("toolkit_click_to_return_spare" if quantity > 1 else "toolkit_click_to_return"))
	return "\n".join(lines)


# Barra degli usi in basso sull'icona (2026-10-04, stesso aspetto di quella della cintura in HumanIndividualInfoPanel):
# sfondo scuro e riempimento dal rosso al verde in proporzione a `ratio`.
const TOOLKIT_USES_BAR_HEIGHT_FRACTION := 0.14
const TOOLKIT_USES_BAR_BACKGROUND := Color(0, 0, 0, 0.55)


func _build_uses_bar(ratio: float) -> Control:
	ratio = clampf(ratio, 0.0, 1.0)
	var bar := ColorRect.new()
	bar.color = TOOLKIT_USES_BAR_BACKGROUND
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.anchor_left = 0.0
	bar.anchor_right = 1.0
	bar.anchor_top = 1.0 - TOOLKIT_USES_BAR_HEIGHT_FRACTION
	bar.anchor_bottom = 1.0
	var fill := ColorRect.new()
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.anchor_left = 0.0
	fill.anchor_top = 0.0
	fill.anchor_bottom = 1.0
	fill.anchor_right = ratio
	fill.color = Color.RED.lerp(Color.GREEN, ratio)
	bar.add_child(fill)
	return bar


# Sezione "Attrezzeria" (2026-10-04): un'icona per tipo con la quantità e la barra degli usi del pezzo in uso; tooltip
# in _toolkit_tooltip; clic sinistro = il pezzo meno usato torna nel magazzino. Solo su un edificio completo con
# l'Attrezzeria.
func _build_toolkit_box() -> void:
	_toolkit_box = VBoxContainer.new()
	_toolkit_box.visible = false
	# Riga di separazione sopra l'Attrezzeria (2026-12-08, richiesta utente).
	_toolkit_box.add_child(HSeparator.new())
	_toolkit_caption = Label.new()
	_toolkit_caption.add_theme_font_size_override("font_size", 10)
	_toolkit_caption.clip_text = true
	_toolkit_caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_toolkit_box.add_child(_toolkit_caption)
	_toolkit_grid = HFlowContainer.new()
	_toolkit_grid.add_theme_constant_override("h_separation", 4)
	_toolkit_grid.add_theme_constant_override("v_separation", 4)
	_toolkit_box.add_child(_toolkit_grid)
	_container_box = VBoxContainer.new()
	_toolkit_box.add_child(_container_box)
	_container_caption = Label.new()
	_container_caption.add_theme_font_size_override("font_size", 10)
	_container_caption.clip_text = true
	_container_caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_container_box.add_child(_container_caption)
	_container_grid = HFlowContainer.new()
	# Stretti (2026-12-08, richiesta utente): i 10 posti del campo stanno su una riga sola.
	_container_grid.add_theme_constant_override("h_separation", 2)
	_container_grid.add_theme_constant_override("v_separation", 4)
	_container_box.add_child(_container_grid)
	_jars_water_bar_margin = MarginContainer.new()
	_jars_water_bar_margin.add_theme_constant_override("margin_left", 4)
	_jars_water_bar_margin.add_theme_constant_override("margin_right", 4)
	_jars_water_bar_margin.visible = false
	_jars_water_bar = ProgressBar.new()
	_jars_water_bar.custom_minimum_size = construction_progress_bar.custom_minimum_size
	_jars_water_bar.min_value = 0.0
	_jars_water_bar.show_percentage = false
	_jars_water_bar.mouse_filter = Control.MOUSE_FILTER_PASS
	_jars_water_bar.add_theme_stylebox_override("background", construction_progress_bar.get_theme_stylebox("background"))
	var jars_fill := construction_progress_bar.get_theme_stylebox("fill").duplicate() as StyleBoxFlat
	if jars_fill != null:
		jars_fill.bg_color = SHELTER_WATER_COLOR
		_jars_water_bar.add_theme_stylebox_override("fill", jars_fill)
	_jars_water_bar_margin.add_child(_jars_water_bar)
	_container_box.add_child(_jars_water_bar_margin)
	_jars_target_tick = ColorRect.new()
	_jars_target_tick.color = SHELTER_TARGET_TICK_COLOR
	_jars_target_tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_jars_target_tick.anchor_top = 0.0
	_jars_target_tick.anchor_bottom = 1.0
	_jars_target_tick.offset_left = -1.0
	_jars_target_tick.offset_right = 1.0
	_jars_target_tick.visible = false
	_jars_water_bar.add_child(_jars_target_tick)
	_jars_target_row = HBoxContainer.new()
	_jars_target_row.add_theme_constant_override("separation", 4)
	_jars_target_row.visible = false
	_container_box.add_child(_jars_target_row)
	_ingredient_stock_box = VBoxContainer.new()
	_ingredient_stock_box.add_theme_constant_override("separation", 2)
	_ingredient_stock_box.visible = false
	_container_box.add_child(_ingredient_stock_box)
	_stock_jar_caption = Label.new()
	_stock_jar_caption.add_theme_font_size_override("font_size", 10)
	_stock_jar_caption.clip_text = true
	_stock_jar_caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_stock_jar_caption.mouse_filter = Control.MOUSE_FILTER_STOP
	_ingredient_stock_box.add_child(_stock_jar_caption)
	_stock_jar_grid = HFlowContainer.new()
	_stock_jar_grid.add_theme_constant_override("h_separation", 2)
	_stock_jar_grid.add_theme_constant_override("v_separation", 4)
	_ingredient_stock_box.add_child(_stock_jar_grid)
	_stock_missing_jars_label = Label.new()
	_stock_missing_jars_label.add_theme_font_size_override("font_size", 10)
	_stock_missing_jars_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_stock_missing_jars_label.add_theme_color_override("font_color", Color(0.9, 0.75, 0.4))
	_stock_missing_jars_label.visible = false
	_ingredient_stock_box.add_child(_stock_missing_jars_label)
	_ingredient_rows_box = VBoxContainer.new()
	_ingredient_rows_box.add_theme_constant_override("separation", 2)
	_ingredient_stock_box.add_child(_ingredient_rows_box)


func _refresh_toolkit(building: Building) -> void:
	for grid in [_toolkit_grid, _container_grid]:
		for child in (grid as Control).get_children():
			grid.remove_child(child)
			child.queue_free()
	_toolkit_box.visible = building != null and building.is_complete and BuildingToolkitService.has_toolkit(building)
	_container_box.visible = _toolkit_box.visible
	_place_container_box(_toolkit_box.visible and WaterJarService.has_water_jars(building))
	_refresh_jars_target(building if _toolkit_box.visible else null)
	_refresh_ingredient_stock(building if _toolkit_box.visible else null)
	if not _toolkit_box.visible:
		return
	# Edifici con animali (2026-12-04, richiesta utente): senza magazzino, l'Attrezzeria sta sotto l'Integrità (e i materiali
	# della riparazione), prima della sezione degli animali; negli altri edifici resta sotto il Magazzino.
	_place_toolkit_box_after(_repair_materials_grid if KeptAnimalService.capacity(building) > 0 else auto_progress_label)
	# Attrezzi e vasi separati (2026-11-15, richiesta utente): i vasi hanno la loro sezione e non contano tra i tipi.
	var container_types := BuildingToolkitService.get_container_types(building)
	var tools: Array[String] = []
	var containers: Array[String] = []
	for tool_name in BuildingToolkitService.get_tool_names(building):
		if StorageContainerService.unit_capacity(tool_name) > 0:
			containers.append(tool_name)
		else:
			tools.append(tool_name)
	var tool_types := maxi(BuildingToolkitService.get_type_capacity(building) - container_types.size(), 0)
	var show_tools := tool_types > 0 or not tools.is_empty()
	# Giare salite in cima e nessun attrezzo: l'Attrezzeria resterebbe solo la riga di separazione.
	if not show_tools and _container_box.get_parent() != _toolkit_box:
		_toolkit_box.visible = false
	_toolkit_caption.visible = show_tools
	_toolkit_grid.visible = show_tools
	if show_tools:
		# Un tipo solo: niente numero (2026-12-10, richiesta utente); più tipi: quanti ne accetta.
		_toolkit_caption.text = tr("toolkit_caption_single") if tool_types <= 1 else tr("toolkit_caption").format({"types": tool_types})
		if tools.is_empty():
			_toolkit_grid.add_child(_toolkit_empty_label("toolkit_empty"))
		for tool_name in tools:
			_toolkit_grid.add_child(_build_toolkit_chip(building, tool_name))
	var names: Array[String] = container_types.duplicate()
	for container in containers:
		if not names.has(container):
			names.append(container)
	# Vasi della scorta di ingredienti (2026-12-11, richiesta utente: giare e vasi su due righe): li disegna la loro sezione
	# (_refresh_ingredient_stock), qui restano le giare.
	if IngredientStockService.has_stock(building):
		names.erase(IngredientStockService.CONTAINER)
	var show_containers := not names.is_empty()
	_container_caption.visible = show_containers
	_container_grid.visible = show_containers
	if not show_containers:
		return
	# Giare dell'acqua (2026-11-16, passo 3a): testi propri (StorageContainerService.text_suffix). Giare e vasi da semi
	# insieme (2026-12-11, il forno con la scorta di farine): una riga per tipo di contenitore, ognuna coi suoi conti.
	var captions: Array[String] = []
	var suffixes: Array[String] = []
	for container in names:
		var container_suffix := StorageContainerService.text_suffix(container)
		if suffixes.has(container_suffix):
			continue
		suffixes.append(container_suffix)
		var count := 0
		var max_count := 0
		var stored := 0
		var capacity := 0
		for other in names:
			if StorageContainerService.text_suffix(other) != container_suffix:
				continue
			count += BuildingToolkitService.get_quantity(building, other)
			max_count += BuildingToolkitService.get_units_per_type(building, other)
			stored += StorageContainerService.stored_in(building, other)
			capacity += StorageContainerService.capacity_of(building, other)
		captions.append(tr("toolkit_containers_caption" + container_suffix).format({"count": count, "max": max_count,
			"stored": stored, "capacity": capacity}))
	var suffix := suffixes[0]
	_container_caption.text = "\n".join(captions)
	# Spiegazione dei vasi da semi nel tooltip del titolo (2026-11-13, richiesta utente).
	_container_caption.tooltip_text = TooltipText.wrap(tr("toolkit_storage_tooltip" + suffix))
	_container_caption.mouse_filter = Control.MOUSE_FILTER_STOP
	# Niente frase coi vasi tutti vuoti (2026-12-08, richiesta utente): bastano i posti grigi, col loro tooltip.
	# Un riquadro per pezzo (2026-11-30, richiesta utente — come le giare singole della tettoia): pezzi occupati con la
	# loro risorsa (StorageContainerService.unit_contents), poi i vuoti, poi i grigi dei pezzi non montati fino al massimo.
	for container in names:
		var contents := StorageContainerService.unit_contents(building, container)
		var mounted := BuildingToolkitService.get_quantity(building, container)
		var uses_list := BuildingToolkitService.get_remaining_uses_list(building, container)
		var max_uses := ToolInstance.get_max_uses(container)
		for index in range(mounted):
			var content: Dictionary = contents[index] if index < contents.size() else {}
			var uses := int(uses_list[index]) if index < uses_list.size() else -1
			_container_grid.add_child(_build_container_unit_chip(building, container, content, uses, max_uses))
		for index in range(maxi(BuildingToolkitService.get_units_per_type(building, container) - mounted, 0)):
			_container_grid.add_child(_build_missing_container_slot(container))


# Casella dei vasi/giare: `on_top` = sopra il Magazzino (edifici con le giare dell'acqua), altrimenti in fondo
# all'Attrezzeria. Spostata solo quando cambia posto.
func _place_container_box(on_top: bool) -> void:
	var parent: Node = self if on_top else _toolkit_box
	if _container_box.get_parent() != parent:
		_container_box.reparent(parent, false)
	if on_top:
		var target := storage_caption.get_index()
		if _container_box.get_index() < target:
			target -= 1
		if _container_box.get_index() != target:
			move_child(_container_box, target)
	elif _container_box.get_index() != _toolkit_box.get_child_count() - 1:
		_toolkit_box.move_child(_container_box, -1)


# Sposta la casella dell'Attrezzeria subito dopo `anchor` (move_child lascia il nodo all'indice dato: se sta prima
# dell'ancora, l'indice va preso di uno più piccolo).
func _place_toolkit_box_after(anchor: Control) -> void:
	var target := anchor.get_index() + 1
	if _toolkit_box.get_index() < anchor.get_index():
		target -= 1
	if _toolkit_box.get_index() != target:
		move_child(_toolkit_box, target)


func _toolkit_empty_label(key: String) -> Label:
	var label := Label.new()
	label.text = tr(key)
	label.add_theme_font_size_override("font_size", 10)
	return label


# Icona di un pezzo dell'Attrezzeria: quantità, barra degli usi, livello del contenitore (vasi), tooltip col massimo del
# suo tipo; clic sinistro = il pezzo meno usato torna nel magazzino.
func _build_toolkit_chip(building: Building, tool_name: String) -> Control:
	var quantity := BuildingToolkitService.get_quantity(building, tool_name)
	var max_units := BuildingToolkitService.get_units_per_type(building, tool_name)
	var chip := _build_missing_material_chip(tool_name, quantity)
	var uses_list := BuildingToolkitService.get_remaining_uses_list(building, tool_name)
	var max_uses := ToolInstance.get_max_uses(tool_name)
	chip.tooltip_text = TooltipText.wrap(_toolkit_tooltip(tool_name, quantity, uses_list, max_uses, "", max_units))
	# Barra degli usi del pezzo in uso (il più consumato), come in cintura al pipottino.
	if max_uses > 0 and not uses_list.is_empty():
		chip.add_child(_build_uses_bar(float(uses_list[0]) / float(max_uses)))
	# Contenitore (2026-11-13, richiesta utente — vasi da semi): il contenuto si vede nel vaso stesso, con il livello
	# a sinistra e le once nel tooltip, invece di un riquadro a parte.
	var container_capacity := StorageContainerService.capacity_of(building, tool_name)
	if container_capacity > 0:
		var contained := StorageContainerService.stored_in(building, tool_name)
		chip.add_child(_build_container_fill_bar(float(contained) / float(container_capacity)))
		# Riga del clic dei vasi (2026-11-14, richiesta utente): "di scorta" faceva pensare a vasi liberi; il clic toglie
		# solo un vaso che si può svuotare, ed è rifiutato quando i semi non ci starebbero più (blocks_removal).
		var suffix := StorageContainerService.text_suffix(tool_name)
		var container_click := tr(("toolkit_container_click_blocked" if StorageContainerService.blocks_removal(building, tool_name)
			else "toolkit_container_click_return") + suffix)
		chip.tooltip_text = TooltipText.wrap(_toolkit_tooltip(tool_name, quantity, uses_list, max_uses, container_click, max_units)
			+ "\n" + tr("toolkit_container_fill" + suffix).format({"quantity": contained, "capacity": container_capacity}))
	chip.mouse_filter = Control.MOUSE_FILTER_STOP
	chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	chip.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			toolkit_withdraw_requested.emit(building, tool_name)
	)
	return chip


# Riquadro di un singolo pezzo contenitore (2026-11-30, richiesta utente — un riquadro per vaso): once contenute in
# numero, icona piccola della risorsa in alto a destra, livello a sinistra, usi del pezzo in basso; vuoto = sbiadito.
# `content` = {resource, quantity} o vuoto; `uses` < 0 = usi sconosciuti. Clic come il riquadro di prima: torna nel
# magazzino un pezzo vuoto (rifiutato se blocks_removal).
func _build_container_unit_chip(building: Building, container: String, content: Dictionary, uses: int,
		max_uses: int) -> Control:
	var suffix := StorageContainerService.text_suffix(container)
	var capacity := StorageContainerService.unit_capacity(container)
	var resource_name := String(content.get("resource", ""))
	var quantity := int(content.get("quantity", 0))
	var chip := _build_missing_material_chip(container, quantity, str(quantity) if quantity > 0 else " ")
	var lines: Array[String] = []
	if resource_name == "":
		chip.modulate = Color(1, 1, 1, 0.45)
		lines.append(tr("toolkit_container_unit_empty" + suffix))
	else:
		lines.append(tr("toolkit_container_unit" + suffix).format({"name": IconRegistry.get_resource_display_name(resource_name),
			"quantity": quantity, "capacity": capacity}))
		var resource_icon: Control = IconRegistry.get_resource_icon_node(resource_name)
		if resource_icon != null:
			resource_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			resource_icon.anchor_left = 0.5
			resource_icon.anchor_top = 0.0
			resource_icon.anchor_right = 1.0
			resource_icon.anchor_bottom = 0.5
			chip.add_child(resource_icon)
	if capacity > 0:
		chip.add_child(_build_container_fill_bar(float(quantity) / float(capacity)))
	if max_uses > 0 and uses >= 0:
		chip.add_child(_build_uses_bar(float(uses) / float(max_uses)))
		lines.append(tr("toolkit_container_unit_uses").format({"uses": uses, "max": max_uses}))
	lines.append(tr(("toolkit_container_click_blocked" if StorageContainerService.blocks_removal(building, container)
		else "toolkit_container_click_return") + suffix))
	chip.tooltip_text = TooltipText.wrap("\n".join(lines))
	chip.mouse_filter = Control.MOUSE_FILTER_STOP
	chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	chip.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			toolkit_withdraw_requested.emit(building, container)
	)
	return chip


# Posto di un pezzo contenitore non montato (fino al massimo del tipo): riquadro grigio come uno slot libero.
func _build_missing_container_slot(container: String) -> Control:
	var slot := ColorRect.new()
	slot.custom_minimum_size = Vector2(MISSING_MATERIAL_CHIP_SIZE, MISSING_MATERIAL_CHIP_SIZE)
	slot.color = Color(0.25, 0.27, 0.3, 1.0)
	slot.tooltip_text = TooltipText.wrap(tr("toolkit_container_unit_missing" + StorageContainerService.text_suffix(container)))
	slot.mouse_filter = Control.MOUSE_FILTER_STOP
	return slot


# Livello di un contenitore dell'Attrezzeria (2026-11-13, vasi da semi): barra verticale a sinistra, piena dal basso.
func _build_container_fill_bar(ratio: float) -> Control:
	ratio = clampf(ratio, 0.0, 1.0)
	var bar := ColorRect.new()
	bar.color = TOOLKIT_USES_BAR_BACKGROUND
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.anchor_left = 0.0
	bar.anchor_right = TOOLKIT_USES_BAR_HEIGHT_FRACTION
	bar.anchor_top = 0.0
	bar.anchor_bottom = 1.0 - TOOLKIT_USES_BAR_HEIGHT_FRACTION
	var fill := ColorRect.new()
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.anchor_left = 0.0
	fill.anchor_right = 1.0
	fill.anchor_bottom = 1.0
	fill.anchor_top = 1.0 - ratio
	fill.color = Color(0.93, 0.78, 0.35)
	bar.add_child(fill)
	return bar


# Griglia residenti (2026-09-12, richiesta utente — "quadrati simili a quelli dello storage per
# rappresentare individui residenti") — STESSO principio/STESSA struttura di _refresh_storage_grid
# sopra: un riquadro per SLOT (building.rules.max_residents, non per residente effettivo — uno
# slot senza residente resta vuoto/grigio, stesso trattamento di uno slot storage libero), colonne
# = ceil(sqrt(max_residents)). Nascosta del tutto per un edificio non residenziale
# (max_residents<=0, es. Pebble Circle/Deposit Site) — stesso principio "nessuna griglia vuota
# fuorviante" già seguito da StorageGrid. Piazzata SOPRA StorageGrid nell'ordine dei nodi (vedi
# BuildingInfoPanel.tscn) — richiesta esplicita utente: "se residential, sopra quello dei
# residenti" — un edificio come Hut, che ha ENTRAMBE le griglie (storage_slot_count E
# max_residents valorizzati), le mostra impilate con un caption ciascuna per restare leggibili.
# Chiave tr() del nome di ogni tipo di influenza nella riga "Influenza ricevuta".
const INFLUENCE_TYPE_NAME_KEYS := {
	InfluenceService.InfluenceType.POLITICAL: "influence_type_political",
	InfluenceService.InfluenceType.CULTURAL: "influence_type_cultural",
	InfluenceService.InfluenceType.RELIGIOUS: "influence_type_religious",
	InfluenceService.InfluenceType.DISCOMFORT: "influence_type_discomfort",
}


# Riga del riscaldamento (2026-10-22, HouseHeatingService): creata al primo uso, subito sotto l'influenza ricevuta. Solo
# per le case riscaldabili: acceso o spento oggi.
var _heating_label: Label = null


func _refresh_heating(building: Building, is_house: bool) -> void:
	var heatable := is_house and HouseHeatingService.is_heatable(building.rules)
	if _heating_label == null:
		if not heatable:
			return
		_heating_label = Label.new()
		_heating_label.autowrap_mode = influence_received_label.autowrap_mode
		_heating_label.add_theme_font_size_override("font_size", influence_received_label.get_theme_font_size("font_size"))
		influence_received_label.add_sibling(_heating_label)
	_heating_label.visible = heatable
	if not heatable:
		# Riga della zuppa (2026-11-10, bugfix): restava visibile dalla casa selezionata prima.
		if _soup_label != null:
			_soup_label.visible = false
		return
	# Solo acceso/spento (2026-10-22, richiesta utente): il combustibile si vede già nel deposito qui sotto.
	_heating_label.text = tr("building_heating_label").format({
		"state": tr("building_heating_warm" if building.heated_today else "building_heating_cold"),
	})
	_refresh_soup(building)


# Zuppa di casa (2026-11-07, HomeSoupService): sotto il riscaldamento, "Zuppa: 2 parti su 3 · buona ancora 2 giorni" o
# "Zuppa: nessuna"; nel tooltip chi deve ancora prendere la sua parte.
var _soup_label: Label = null


func _refresh_soup(building: Building) -> void:
	if _soup_label == null:
		_soup_label = Label.new()
		_soup_label.autowrap_mode = _heating_label.autowrap_mode
		_soup_label.add_theme_font_size_override("font_size", _heating_label.get_theme_font_size("font_size"))
		_soup_label.mouse_filter = Control.MOUSE_FILTER_PASS
		_heating_label.add_sibling(_soup_label)
	_soup_label.visible = HomeSoupService.is_soup_house(building)
	if not _soup_label.visible:
		return
	if not HomeSoupService.has_soup(building):
		_soup_label.text = tr("building_soup_none")
		_soup_label.tooltip_text = TooltipText.wrap(tr("building_soup_tooltip"))
		return
	_soup_label.text = tr("building_soup_label").format({
		"left": building.soup_shares.size(), "total": building.soup_portions_total, "days": HomeSoupService.days_left(building),
	})
	var names: Array[String] = []
	for member in GameSettings.active_human_individuals:
		if building.soup_shares.has(member.id):
			names.append("%s (%d)" % [member.name, roundi(float(building.soup_shares[member.id]))])
	_soup_label.tooltip_text = TooltipText.wrap(tr("building_soup_tooltip") + "\n\n" + tr("building_soup_waiting").format({"names": ", ".join(names)}))


func _refresh_influence_received(building: Building) -> void:
	var is_house: bool = building.rules != null and building.rules.category == BuildingTypes.Category.RESIDENTIAL \
		and building.is_complete and not building.is_demolished
	influence_received_label.visible = is_house
	_refresh_heating(building, is_house)
	if not is_house:
		return
	var names: Array[String] = []
	for influence_type in InfluenceService.get_house_coverage(building.id):
		names.append(tr(String(INFLUENCE_TYPE_NAME_KEYS.get(influence_type, ""))))
	influence_received_label.text = tr("building_influence_received_label").format({
		"types": ", ".join(names) if not names.is_empty() else tr("building_influence_received_none")
	})


func _refresh_residents_grid(building: Building, residents_display_data: Array[Dictionary]) -> void:
	for child in residents_grid.get_children():
		child.queue_free()

	# Posti effettivi (2026-10-10): a metà se la casa è danneggiata; chi è ancora in più fino allo sfratto del giorno resta
	# visibile.
	var max_residents: int = maxi(AssignHouseService.get_max_residents(building), residents_display_data.size()) \
		if building.rules != null and building.rules.max_residents > 0 else 0
	if max_residents <= 0:
		residents_caption.visible = false
		residents_grid.visible = false
		return

	residents_caption.visible = true
	residents_grid.visible = true

	for i in range(max_residents):
		var resident_data: Dictionary = residents_display_data[i] if i < residents_display_data.size() else {}
		residents_grid.add_child(_build_resident_slot(resident_data))


# resident_data vuoto ({}) = slot libero — riquadro grigio spento, nessuna icona/tooltip, stesso
# trattamento di uno slot storage libero. Slot occupato ({"id","name","age","sex","is_child"}, vedi
# GameScene._resolve_building_residents_display_data): sfondo neutro/caldo (OCCUPIED_RESIDENT_
# SLOT_COLOR, nessuna distinzione di colore per tipo — a differenza degli slot storage, qui la
# distinzione visiva è tutta nell'icona), icona uomo/donna/bimbo/bimba (vedi _resident_icon sotto)
# ed hover-tooltip "{nome} ({età})" (richiesta esplicita utente: "facendo hover sull'icona
# pipottino tooltip con nome ed età").
func _build_resident_slot(resident_data: Dictionary) -> Control:
	var box := ColorRect.new()
	box.custom_minimum_size = Vector2(RESIDENT_SLOT_SIZE, RESIDENT_SLOT_SIZE)

	if resident_data.is_empty():
		box.color = EMPTY_RESIDENT_SLOT_COLOR
		return box

	box.color = OCCUPIED_RESIDENT_SLOT_COLOR
	box.tooltip_text = TooltipText.wrap(tr("building_resident_tooltip").format({
		"name": String(resident_data.get("name", "")),
		"age": int(resident_data.get("age", 0)),
	}))

	# Click -> resident_center_requested (2026-09-12, richiesta utente) — gui_input invece di un
	# vero Button (che avrebbe portato con sé lo stile/padding di default del tema, da annullare
	# apposta per un semplice quadrato colorato): stesso principio "Control puro + gui_input" già
	# accettato altrove nel progetto per un'area cliccabile senza i decori di un Button. Cursore a
	# manina (CURSOR_POINTING_HAND) per segnalare che è cliccabile, dato che visivamente è identico
	# a un riquadro storage (mai cliccabile) se non per questo indizio.
	box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	# STOP esplicito (non l'eventuale default ereditato) — gui_input sotto non scatterebbe con
	# MOUSE_FILTER_IGNORE, servirebbe a nulla collegarlo senza questa riga.
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	var individual_id: int = int(resident_data.get("id", -1))
	box.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			resident_center_requested.emit(individual_id)
	)

	var icon_label := Label.new()
	icon_label.text = _resident_icon(int(resident_data.get("sex", HumanTypes.Sex.MALE)), bool(resident_data.get("is_child", false)))
	icon_label.add_theme_font_size_override("font_size", 20)
	icon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	icon_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_label.anchor_right = 1.0
	icon_label.anchor_bottom = 1.0
	box.add_child(icon_label)

	return box


# Emoji uomo/donna/bimbo/bimba (2026-09-12, richiesta utente: "proponi icona per donna/uomo,
# bimbo/bimba, usa donna/uomo per tutte le età superiori a child, bimbo/bimba per le età di
# child") — stesso principio "emoji quando già leggibile da sé" di IconRegistry.BUILDING_ICONS
# ["stick_tent"]="⛺": nessuna icona disegnata a mano necessaria qui, questi quattro emoji sono già
# ampiamente distinguibili. is_child = (age_band == HumanTypes.AgeBand.CHILD), risolto dal
# chiamante — TEENAGER/FERTILE_ADULT/MATURE_ADULT/OLD sono TUTTE "adulto" qui, nessuna ulteriore
# distinzione (richiesta esplicita).
func _resident_icon(sex: int, is_child: bool) -> String:
	if is_child:
		return "👧" if sex == HumanTypes.Sex.FEMALE else "👦"
	return "👩" if sex == HumanTypes.Sex.FEMALE else "👨"


# Punto di estensione GENERICO per contenuto condizionale-al-tipo (2026-09-09, richiesta utente —
# vedi commento in testa al file): oggi un solo blocco (storage -> toggle categoria), una futura
# capacità diversa aggiungerebbe il proprio `if`/blocco qui, ciascuno responsabile di mostrare/
# nascondere SOLO i propri nodi — mai un blocco che nasconde ciò che un altro ha appena mostrato.
# Nessun edificio con capacità da configurare oggi -> l'intera sezione (separatore+titolo compresi)
# resta nascosta, stesso principio già seguito da StorageGrid per storage_slot_count<=0.
# Sezione "Riti" (2026-10-14, richiesta utente — avvio dei riti dal pannello, come la produzione): costruita da codice,
# subito prima delle impostazioni. Per un edificio il cui tipo ammette riti (RiteService.get_type_rites, funerale escluso):
#   - un pulsante per rito; spento con il motivo nel tooltip se ora non si può ordinare (RiteService.get_order_rejection_key);
#   - con un rito ordinato (Building.requested_rite_id) la sua riga: nome, chi lo celebra o "mancante" con "Assegna", X.
# Chi lo celebra lo dice la Task del rito ordinato in corso o in coda (RiteService.get_ordered_rite_workers).
var _rite_section: VBoxContainer = null


const FEAST_THRESHOLD_STEP: int = 100


func _add_feast_threshold_row(building: Building, rules: BanquetRiteRules) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var label := Label.new()
	label.text = tr("building_feast_calorie_threshold").format({"calories": SocialRiteService.get_calorie_threshold(building, rules)})
	label.tooltip_text = TooltipText.wrap(tr("building_feast_calorie_threshold_tooltip").format({"min": rules.min_calorie_threshold}))
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.add_theme_font_size_override("font_size", 10)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	for step in [-FEAST_THRESHOLD_STEP, FEAST_THRESHOLD_STEP]:
		var step_button := Button.new()
		step_button.text = "−" if step < 0 else "+"
		step_button.focus_mode = Control.FOCUS_NONE
		step_button.add_theme_font_size_override("font_size", 10)
		# Congelata mentre c'è un banchetto in corso (2026-10-17): la soglia è fissata all'avvio, vale per il prossimo.
		var locked := not SocialRiteService.find_rite(GameSettings.active_game_data, building.id).is_empty()
		step_button.disabled = locked or (step < 0 and SocialRiteService.get_calorie_threshold(building, rules) <= rules.min_calorie_threshold)
		if locked:
			step_button.tooltip_text = TooltipText.wrap(tr("building_feast_calorie_threshold_locked_tooltip"))
		step_button.pressed.connect(func():
			building.feast_calorie_threshold = maxi(SocialRiteService.get_calorie_threshold(building, rules) + step, rules.min_calorie_threshold)
			_refresh_rite_section(building)
		)
		row.add_child(step_button)
	_rite_section.add_child(row)


# Veglia delle stelle (2026-10-29, StarVigilService): albero delle stagioni come i filtri delle aree di lavoro
# (WorkAreaInfoPanel) — "Tutte le stagioni" con [+]/[−] e spunta parziale, sotto una spunta per stagione — e lo stato della
# prossima veglia. Una stagione senza spunta salta la sua veglia.
const STAR_VIGIL_SEASON_KEYS: Array[String] = ["season_winter", "season_spring", "season_summer", "season_autumn"]
var _star_vigil_seasons_expanded: bool = false


func _add_star_vigil_rows(building: Building, rules: StarVigilRiteRules) -> void:
	var game_data := GameSettings.active_game_data
	if rules == null or game_data == null:
		return
	var enabled_count := building.star_vigil_seasons.size()
	var all_row := HBoxContainer.new()
	all_row.add_theme_constant_override("separation", 2)
	var expand_button := Button.new()
	expand_button.text = "−" if _star_vigil_seasons_expanded else "+"
	expand_button.custom_minimum_size = Vector2(WorkAreaInfoPanel.EXPAND_BUTTON_WIDTH, 0.0)
	expand_button.focus_mode = Control.FOCUS_NONE
	expand_button.add_theme_font_size_override("font_size", 10)
	expand_button.pressed.connect(func():
		_star_vigil_seasons_expanded = not _star_vigil_seasons_expanded
		_refresh_rite_section(building)
	)
	all_row.add_child(expand_button)
	var all_check := _star_vigil_check_box(tr("star_vigil_all_seasons"), enabled_count == STAR_VIGIL_SEASON_KEYS.size())
	all_check.tooltip_text = TooltipText.wrap(tr("star_vigil_seasons_tooltip"))
	if enabled_count > 0 and enabled_count < STAR_VIGIL_SEASON_KEYS.size():
		all_check.add_theme_icon_override("unchecked", WorkAreaInfoPanel.partial_check_icon(self))
	all_check.toggled.connect(func(pressed: bool):
		for season in range(STAR_VIGIL_SEASON_KEYS.size()):
			StarVigilService.set_season_enabled(building, season, pressed)
		_refresh_rite_section(building)
	)
	all_row.add_child(all_check)
	_rite_section.add_child(all_row)
	if _star_vigil_seasons_expanded:
		for season in range(STAR_VIGIL_SEASON_KEYS.size()):
			var season_row := HBoxContainer.new()
			season_row.add_theme_constant_override("separation", 2)
			var indent := Control.new()
			indent.custom_minimum_size = Vector2(WorkAreaInfoPanel.TREE_INDENT + WorkAreaInfoPanel.EXPAND_BUTTON_WIDTH, 0.0)
			season_row.add_child(indent)
			var season_check := _star_vigil_check_box(tr(STAR_VIGIL_SEASON_KEYS[season]), StarVigilService.is_season_enabled(building, season))
			season_check.toggled.connect(func(pressed: bool):
				StarVigilService.set_season_enabled(building, season, pressed)
				_refresh_rite_section(building)
			)
			season_row.add_child(season_check)
			_rite_section.add_child(season_row)
	var next_day := StarVigilService.get_next_vigil_day(game_data)
	var state_key := "star_vigil_state_skipped"
	var guide_name := ""
	var vigil_phase := StarVigilService.get_active_phase(building, game_data)
	if building.star_vigil_announced_day == next_day or vigil_phase != "":
		state_key = "star_vigil_state_announced"
		# Chiamata fatta (2026-10-29, passo 2b): il villaggio va al cerchio, poi la veglia in corso.
		if vigil_phase == SocialRiteService.PHASE_WAITING:
			state_key = "star_vigil_state_called"
		elif vigil_phase == SocialRiteService.PHASE_FEASTING:
			state_key = "star_vigil_state_running"
		for member in GameSettings.active_human_individuals:
			if (member as HumanIndividual).id == building.star_vigil_guide_id:
				guide_name = (member as HumanIndividual).name
	elif StarVigilService.is_season_enabled(building, StarVigilService.get_current_season(game_data)):
		state_key = "star_vigil_state_planned"
	var state_label := Label.new()
	var days_until := StarVigilService.get_days_until_vigil(game_data)
	state_label.text = (tr("star_vigil_today_label") if days_until == 0 else tr("star_vigil_next_label").format({"days": days_until})) 		+ " — " + tr(state_key).format({"guide": guide_name})
	state_label.add_theme_font_size_override("font_size", 10)
	state_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	state_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rite_section.add_child(state_label)


func _star_vigil_check_box(text: String, pressed: bool) -> CheckBox:
	var check_box := CheckBox.new()
	check_box.text = text
	check_box.button_pressed = pressed
	check_box.focus_mode = Control.FOCUS_NONE
	check_box.add_theme_font_size_override("font_size", 10)
	return check_box


func _refresh_rite_section(building: Building) -> void:
	if _rite_section == null:
		_rite_section = VBoxContainer.new()
		_rite_section.add_theme_constant_override("separation", 4)
		add_child(_rite_section)
		move_child(_rite_section, settings_separator.get_index())
	for child in _rite_section.get_children():
		_rite_section.remove_child(child)
		child.queue_free()
	var type_rites := RiteService.get_type_rites(building)
	_rite_section.visible = building.is_complete and not type_rites.is_empty()
	if not _rite_section.visible:
		return
	_rite_section.add_child(HSeparator.new())
	var caption := Label.new()
	caption.text = tr("building_rites_caption")
	_rite_section.add_child(caption)
	var buttons := HFlowContainer.new()
	buttons.add_theme_constant_override("h_separation", 4)
	_rite_section.add_child(buttons)
	var busy := RiteService.get_active_rite_buildings(GameSettings.active_human_individuals)
	for rules in type_rites:
		# Riti a calendario (2026-10-29, Veglia delle stelle): righe proprie invece del pulsante "ordina subito".
		# Elezione del capo (2026-12-09): nessuna riga, parte da sola.
		if RiteService.is_scheduled_only(rules):
			if rules is StarVigilRiteRules:
				_add_star_vigil_rows(building, rules as StarVigilRiteRules)
			continue
		var button := Button.new()
		button.text = tr(rules.display_name)
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_size_override("font_size", 10)
		var rejection_key := RiteService.get_order_rejection_key(building, rules.id, busy)
		button.disabled = rejection_key != ""
		var rite_tooltip := tr(rejection_key) if rejection_key != "" else tr("building_rite_button_tooltip")
		# Riunioni politiche (2026-10-26): mai da sole, a differenza di lezioni e banchetti.
		if rules is PoliticalRiteRules:
			rite_tooltip += "
" + tr("political_rite_order_only_tooltip")
		button.tooltip_text = TooltipText.wrap(rite_tooltip)
		var rite_id := rules.id
		button.pressed.connect(func(): rite_requested.emit(building, rite_id))
		buttons.add_child(button)
		# Banchetto (2026-10-17, Spiazzo delle feste): soglia di calorie di questo edificio, a passi di 100 (mai sotto il
		# minimo dei dati). Bottoni invece di un campo numerico: la sezione si ricostruisce a ogni aggiornamento.
		if rules is BanquetRiteRules:
			_add_feast_threshold_row(building, rules as BanquetRiteRules)
	if building.requested_rite_id == "":
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var ordered := RiteService.get_rules(building.requested_rite_id)
	var rite_label := Label.new()
	rite_label.text = tr("building_rite_order_label").format({"rite": tr(ordered.display_name) if ordered != null else building.requested_rite_id})
	# Rito sociale in preparazione (2026-10-16): l'organizzatore porta il materiale, oppure aspetta che ce ne sia.
	if SocialRiteService.is_preparing(building):
		rite_label.text += " — " + tr("building_rite_awaiting_material" if building.is_awaiting_material else "building_rite_preparing")
	rite_label.add_theme_font_size_override("font_size", 10)
	# Su una riga sua, a capo se serve (2026-10-17, bugfix: con "in attesa di materiale" il testo spingeva fuori dal
	# pannello Assegna e la X); sotto, nome di chi lo fa, Assegna e X.
	rite_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rite_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rite_section.add_child(rite_label)
	var workers := RiteService.get_ordered_rite_workers(building, GameSettings.active_human_individuals)
	var names: Array[String] = []
	for worker in workers:
		names.append(worker.name)
	var name_label := Label.new()
	name_label.text = ", ".join(names) if not names.is_empty() else tr("building_assigned_worker_missing")
	name_label.tooltip_text = TooltipText.wrap(name_label.text)
	name_label.mouse_filter = Control.MOUSE_FILTER_PASS
	name_label.add_theme_font_size_override("font_size", 10)
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(name_label)
	if workers.is_empty():
		var assign_button := Button.new()
		assign_button.text = tr("building_assign_production_worker_button")
		assign_button.tooltip_text = TooltipText.wrap(tr("building_assign_rite_tooltip"))
		assign_button.focus_mode = Control.FOCUS_NONE
		assign_button.add_theme_font_size_override("font_size", 10)
		assign_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		assign_button.pressed.connect(func(): rite_order_assign_requested.emit(building))
		row.add_child(assign_button)
	var cancel_button := production_cancel_button.duplicate(0) as Button
	cancel_button.visible = true
	cancel_button.tooltip_text = TooltipText.wrap(tr("building_cancel_rite_order_tooltip"))
	cancel_button.pressed.connect(func(): rite_order_cancel_requested.emit(building))
	row.add_child(cancel_button)
	_rite_section.add_child(row)


func _refresh_settings_section(building: Building) -> void:
	# Solo a edificio completo (2026-09-27, richiesta utente): su un cantiere "Svuota tutto" e le categorie
	# accettate non hanno senso (stored_resources contiene solo il materiale da costruzione).
	# Deposito riservato agli eventi (2026-10-17): niente categorie da scegliere, entra solo ciò che chiede il rito.
	var has_storage: bool = building.rules != null and building.rules.storage_slot_count > 0 and building.is_complete \
		and not building.rules.storage_event_only \
		and not HouseWardrobeService.is_wardrobe_house(building) \
		and not building.rules.categories_locked
	# Categorie bloccate (2026-12-08, richiesta utente): niente sezione, era una spunta spenta senza scelta possibile (cosa
	# entra si vede già dal Magazzino).
	# Casa di nucleo (2026-12-03, richiesta utente): niente categorie da scegliere, prende già solo combustibile e
	# vestiario (BuildingStorageService._free_storage_allows); togliere una spunta poteva solo bloccare legna o guardaroba.
	_refresh_accepted_categories_toggles(building, has_storage)

	# Almeno un blocco visibile -> mostra la "chrome" condivisa (separatore/titolo). Oggi has_storage è l'unica
	# condizione, ma scritta così non richiede modifiche quando un secondo blocco esisterà (basterà aggiungerlo
	# all'OR). "Svuota tutto" è nella riga dei comandi a icone dal 2026-10-03 (_refresh_empty_all_button).
	var any_section_visible: bool = has_storage
	settings_separator.visible = any_section_visible
	settings_caption.visible = any_section_visible


# Toggle CheckBox per Building.enabled_categories (2026-09-09, richiesta utente) — SOLO per edifici
# con storage (has_storage, dal chiamante): un edificio senza storage non ha categorie da filtrare.
# Categorie mostrate: building.rules.accepted_categories se il TIPO ne ha (vuoto = nessuna
# restrizione di tipo, in quel caso mostra TUTTE le categorie esistenti — SecondaryResourceTypes.
# Category.values()) — richiesta esplicita: l'istanza può scegliere solo tra ciò che il tipo già
# accetta, mai categorie che il tipo rifiuterebbe comunque.
#
# Stato checkbox: checked = categoria attualmente abilitata per QUESTA istanza — building.
# enabled_categories VUOTO significa "nessuna restrizione propria, tutto ciò che il tipo accetta è
# abilitato" (vedi Building.gd), quindi ogni checkbox parte spuntata finché il player non ne
# deflagga almeno una esplicitamente (vedi _on_category_toggled sotto per come si materializza
# l'elenco esplicito al primo deflag).
func _refresh_accepted_categories_toggles(building: Building, has_storage: bool) -> void:
	for child in category_toggles_container.get_children():
		child.queue_free()

	accepted_categories_caption.visible = has_storage
	category_toggles_container.visible = has_storage
	if not has_storage:
		return

	var categories_to_show: Array = (
		building.rules.accepted_categories if not building.rules.accepted_categories.is_empty()
		else SecondaryResourceTypes.Category.values()
	).filter(func(category: int) -> bool: return StorageContainerService.type_can_hold_category(building, category))
	# Filtro sopra (2026-11-15, richiesta utente): niente spunta per una categoria che il tipo non può tenere (Granaglie
	# solo nei vasi, quindi solo dove l'Attrezzeria li prende — non nel Sito di deposito).
	for category in categories_to_show:
		var check_box := CheckBox.new()
		check_box.text = _category_display_name(category)
		# Font ridotto (richiesta utente 2026-09-09) — stessa taglia di AcceptedCategoriesCaption/
		# DurabilityLabel/BuiltYearLabel/IdLabel sopra, più piccola del default tema per un elenco
		# di opzioni secondarie come questo.
		check_box.add_theme_font_size_override("font_size", 10)
		# Categorie bloccate (BuildingRules.categories_locked): dal 2026-12-08 la sezione non si mostra (_refresh_settings_section).
		check_box.button_pressed = not building.restricts_categories or building.enabled_categories.has(category)
		check_box.toggled.connect(_on_category_toggled.bind(category, building, categories_to_show))
		category_toggles_container.add_child(check_box)


# Chiave tr() "category_name_<nome_enum_minuscolo>" (es. FOOD -> "category_name_food") — deriva la
# chiave dal nome dell'enum invece di un match hardcoded: una futura categoria aggiunta a
# SecondaryResourceTypes.Category compare qui da sola (con la chiave grezza come fallback finché
# non le si aggiunge una riga in strings.csv, stesso idioma "tr() ritorna la chiave se non trovata"
# già in uso altrove nel progetto, es. IconRegistry.get_resource_display_name).
func _category_display_name(category: int) -> String:
	var key := "category_name_%s" % SecondaryResourceTypes.Category.keys()[category].to_lower()
	return tr(key)


# ENTRAMBI i rami scrivono direttamente su Building.enabled_categories, MAI su BuildingRules
# (quello resta il tipo, condiviso — vedi Building.gd/BuildingStorageService.can_accept per la
# spiegazione completa dei due livelli). Solo controllo IN ENTRATA (richiesta esplicita utente):
# questo toggle non tocca mai building.stored_resources, solo cosa store() accetterà d'ora in poi.
#
# `categories_to_show` (bind, dallo stesso elenco già risolto da _refresh_accepted_categories_
# toggles) — necessario per materializzare "tutto tranne questa" al primo deflag (pressed=false con
# enabled_categories ancora vuoto, cioè "implicitamente tutto abilitato": vedi Building.gd) E per
# la normalizzazione inversa sotto (se il player riabilita l'ultima categoria mancante, l'elenco
# esplicito torna a coincidere con categories_to_show — a quel punto si ricollassa a [] per
# restare nella forma canonica "nessuna restrizione propria", equivalente ma più pulita).
#
# Filtro attivo (2026-09-28, Building.restricts_categories): il primo deflag attiva il filtro con "tutto tranne questa";
# togliendo l'ultima spunta l'elenco resta vuoto CON il filtro attivo, quindi l'edificio non accetta niente (prima un
# elenco vuoto tornava a voler dire "accetta tutto").
func _on_category_toggled(pressed: bool, category: int, building: Building, categories_to_show: Array) -> void:
	if pressed:
		if building.restricts_categories and not building.enabled_categories.has(category):
			building.enabled_categories.append(category)
	else:
		if not building.restricts_categories:
			building.restricts_categories = true
			building.enabled_categories.clear()
			for shown_category in categories_to_show:
				if shown_category != category:
					building.enabled_categories.append(shown_category)
		else:
			building.enabled_categories.erase(category)

	# Normalizzazione (vedi commento sopra): elenco esplicito che ormai copre di nuovo TUTTO
	# categories_to_show -> filtro spento e elenco vuoto (forma canonica "nessuna restrizione propria").
	if building.restricts_categories:
		var covers_everything := true
		for shown_category in categories_to_show:
			if not building.enabled_categories.has(shown_category):
				covers_everything = false
				break
		if covers_everything:
			building.enabled_categories.clear()
			building.restricts_categories = false

	if _current_building == building:
		_refresh_settings_section(building)


# Calendario del capo (2026-12-12, passo 2 — ChiefCalendarService): nella Capanna del capo, con un capo eletto, ogni
# quanto il capo indice il Consiglio degli anziani e chi guida il Consiglio e il Gran consiglio annuale (il capo, il più
# adatto, o uno degli eleggibili, con la Leadership accanto al nome).
var _chief_calendar_section: VBoxContainer = null


func _refresh_chief_calendar_section(building: Building) -> void:
	if _chief_calendar_section == null:
		_chief_calendar_section = VBoxContainer.new()
		_chief_calendar_section.add_theme_constant_override("separation", 4)
		add_child(_chief_calendar_section)
		move_child(_chief_calendar_section, settings_separator.get_index())
	for child in _chief_calendar_section.get_children():
		_chief_calendar_section.remove_child(child)
		child.queue_free()
	var folk := GameSettings.active_human_folk
	var game_data := GameSettings.active_game_data
	var village: Village = folk.find_village(building.village_id) if folk != null and building.village_id >= 0 else null
	_chief_calendar_section.visible = building.is_complete and game_data != null and village != null and village.has_chief() \
		and building.building_type_name == ChiefElectionService.CHIEF_HUT_TYPE
	if not _chief_calendar_section.visible:
		return
	_chief_calendar_section.add_child(HSeparator.new())
	var caption := Label.new()
	caption.text = tr("chief_calendar_caption")
	caption.tooltip_text = TooltipText.wrap(tr("chief_calendar_tooltip"))
	caption.mouse_filter = Control.MOUSE_FILTER_PASS
	_chief_calendar_section.add_child(caption)
	var council_rules := RiteService.get_rules(ChiefCalendarService.COUNCIL_ID) as PoliticalRiteRules
	var assembly_rules := RiteService.get_rules(ChiefCalendarService.ASSEMBLY_ID) as PoliticalRiteRules
	if council_rules != null:
		var frequency := OptionButton.new()
		for index in ChiefCalendarService.COUNCIL_FREQUENCIES.size():
			frequency.add_item(tr(ChiefCalendarService.COUNCIL_FREQUENCY_KEYS[index]), index)
		var current := ChiefCalendarService.COUNCIL_FREQUENCIES.find(village.council_frequency_days)
		frequency.select(current if current >= 0 else 1)
		frequency.item_selected.connect(func(index: int) -> void:
			village.council_frequency_days = ChiefCalendarService.COUNCIL_FREQUENCIES[index]
			village.council_waiting_since = -1.0
			_refresh_chief_calendar_section(building)
		)
		_chief_calendar_add_row(tr("chief_calendar_council"), frequency, tr("chief_calendar_council_tooltip"))
		_chief_calendar_add_row(tr("chief_calendar_led_by"), _chief_calendar_leader_option(village, council_rules, true, building),
			tr("chief_calendar_council_leader_tooltip"))
		var circle := VillageService.find_center_building(GameSettings.active_world, village)
		var days := ChiefCalendarService.get_days_until_council(village, circle, game_data)
		var state := Label.new()
		state.add_theme_font_size_override("font_size", 10)
		if days < 0:
			state.text = tr("chief_calendar_council_off")
		elif village.council_waiting_since >= 0.0:
			state.text = tr("chief_calendar_council_waiting")
		elif days == 0:
			state.text = tr("chief_calendar_council_today")
		else:
			state.text = tr("chief_calendar_council_next").format({"days": days})
		_chief_calendar_section.add_child(state)
	if assembly_rules != null:
		_chief_calendar_add_row(tr("chief_calendar_assembly_led_by"), _chief_calendar_leader_option(village, assembly_rules, false, building),
			tr("chief_calendar_assembly_leader_tooltip"))
		var assembly_state := Label.new()
		assembly_state.add_theme_font_size_override("font_size", 10)
		var assembly_days := ChiefCalendarService.get_days_until_assembly(village, game_data)
		if village.assembly_waiting_since >= 0.0:
			assembly_state.text = tr("chief_calendar_assembly_waiting")
		elif assembly_days == 0:
			assembly_state.text = tr("chief_calendar_assembly_today")
		else:
			assembly_state.text = tr("chief_calendar_assembly_next").format({"days": assembly_days})
		assembly_state.tooltip_text = TooltipText.wrap(tr("chief_calendar_assembly_tooltip"))
		assembly_state.mouse_filter = Control.MOUSE_FILTER_PASS
		_chief_calendar_section.add_child(assembly_state)
	_refresh_convoke_now(building, village, game_data)


# "Convoca adesso" (2026-12-13, passo 1): pulsante spento col perché; con una proposta in attesa la riga e "Ritira".
func _refresh_convoke_now(building: Building, village: Village, game_data: GameData) -> void:
	if not village.convoked_proposal.is_empty():
		var pending := Label.new()
		var started := CouncilMotiveService.is_started(village)
		pending.text = tr("convoke_now_running_line" if started else "convoke_now_pending_line").format(
			{"proposal": CouncilMotiveService.proposal_text(village)})
		pending.add_theme_font_size_override("font_size", 10)
		pending.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_chief_calendar_section.add_child(pending)
		# Ritirabile solo finché il consiglio non è cominciato (dopo: la X del rito sul Cerchio).
		if started:
			return
		var withdraw := Button.new()
		withdraw.text = tr("convoke_now_withdraw")
		withdraw.tooltip_text = TooltipText.wrap(tr("convoke_now_withdraw_tooltip"))
		withdraw.focus_mode = Control.FOCUS_NONE
		withdraw.pressed.connect(func() -> void:
			village.convoked_proposal = {}
			_refresh_chief_calendar_section(building)
		)
		_chief_calendar_section.add_child(withdraw)
		return
	var button := Button.new()
	button.text = tr("convoke_now_button")
	button.focus_mode = Control.FOCUS_NONE
	var reason := CouncilMotiveService.rejection_text(village, GameSettings.active_world, game_data)
	button.disabled = reason != ""
	button.tooltip_text = TooltipText.wrap(tr("convoke_now_tooltip") + ("" if reason == "" else "\n\n" + reason))
	button.pressed.connect(func() -> void: convoke_now_requested.emit(building))
	_chief_calendar_section.add_child(button)


func _chief_calendar_add_row(text: String, control: Control, tooltip: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 10)
	label.tooltip_text = TooltipText.wrap(tooltip)
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.tooltip_text = TooltipText.wrap(tooltip)
	control.focus_mode = Control.FOCUS_NONE
	row.add_child(control)
	_chief_calendar_section.add_child(row)


# Menu di chi guida: "Il capo", "Il più adatto", poi gli eleggibili (età del rito e Leadership minima) con la Leadership.
func _chief_calendar_leader_option(village: Village, rules: PoliticalRiteRules, is_council: bool, building: Building) -> OptionButton:
	var game_data := GameSettings.active_game_data
	var individuals := GameSettings.active_human_individuals
	var option := OptionButton.new()
	var chief: HumanIndividual = ChiefCalendarService._find(individuals, village.chief_individual_id)
	var chief_text := tr("chief_calendar_leader_chief")
	if chief != null:
		chief_text += " (%s, %d)" % [chief.name, int(chief.skill_leadership)]
	option.add_item(chief_text)
	option.set_item_metadata(0, ChiefCalendarService.LEADER_CHIEF)
	# Consiglio degli anziani: il capo lo guida solo da maturo o anziano (voce spenta, il tooltip lo spiega).
	if chief != null and not ChiefCalendarService.can_chief_lead(chief, rules, game_data):
		option.set_item_disabled(0, true)
	option.add_item(tr("chief_calendar_leader_best"))
	option.set_item_metadata(1, ChiefCalendarService.LEADER_BEST)
	for individual in ChiefCalendarService.list_eligible(village, rules, individuals, game_data):
		option.add_item("%s (%d)" % [individual.name, int(individual.skill_leadership)])
		option.set_item_metadata(option.item_count - 1, individual.id)
	var choice := village.council_leader if is_council else village.assembly_leader
	var selected := 0
	for index in option.item_count:
		if int(option.get_item_metadata(index)) == choice:
			selected = index
	option.select(selected)
	option.item_selected.connect(func(index: int) -> void:
		var value := int(option.get_item_metadata(index))
		if is_council:
			village.council_leader = value
		else:
			village.assembly_leader = value
		_refresh_chief_calendar_section(building)
	)
	return option
