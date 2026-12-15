class_name WarehousePanel
extends VBoxContainer

# Cassetto "Gestione scorte" (2026-10-10, richiesta utente — gestione dei magazzini). Contenuto del SideDrawer come
# TaskAssignmentPanel: stesso posto (accanto all'info panel), stessa larghezza (SideDrawer.WIDTH), il tempo non si ferma.
# Lo apre e lo richiude il bottone della riga del governo (GameInfoPanel.WAREHOUSE_SLOT_INDEX, GameScene.
# _toggle_warehouse_drawer), acceso solo con l'idea REQUIRED_IDEA_ID completata.
#
# Elenco in sola lettura delle risorse del villaggio (VillageStockService.get_village_stock): una riga per risorsa con
# icona, nome e quantità totale; anche le risorse a zero (sbiadite), fuori solo quelle non ancora scoperte
# (TerrainScatteredResourceService.is_resource_locked). Dal 2026-10-10 (ritocco) una linguetta per categoria
# (SecondaryResourceTypes.Category, solo icona e nome nel tooltip, stile delle linguette dell'info panel): sotto solo
# l'elenco della categoria scelta, all'apertura il Cibo, poi l'ultima scelta (_last_category, per la sessione). In testa
# al Cibo il totale in calorie e i giorni di autonomia. Accanto al titolo del cassetto la barra di riempimento dei
# depositi (SideDrawer.set_header_extra). I dati li passa GameScene (refresh_stock), una volta al secondo a cassetto
# aperto come l'Assegnazione; le righe si ricostruiscono solo quando cambia l'elenco delle risorse visibili.

# Idea che accende il bottone (dopo l'assegnazione delle task nell'albero delle idee).
const REQUIRED_IDEA_ID := "warehouse_management"
# Id del contenuto nel SideDrawer.
const DRAWER_CONTENT_ID := &"warehouse"

# Stesse misure delle righe del cassetto dell'Assegnazione (TaskAssignmentPanel).
const SECTION_FONT_SIZE: int = 12
const LIST_FONT_SIZE: int = 11
const LIST_ICON_SIDE: float = 20.0
const ZERO_QUANTITY_COLOR := Color(1.0, 1.0, 1.0, 0.45)

# Linguette: icona disegnata (StockCategoryIcon) resa una volta in un SubViewport e usata come texture, come le icone
# disegnate dell'Aiuto (HelpDialog._drawn_icon_texture).
const TAB_ICON_SIDE: int = 18
const TAB_ICON_RENDER_SIDE: int = 48

# Barra di riempimento dei depositi: stesso stile della barra del carico di lavoro dell'Assegnazione
# (TaskAssignmentPanel, WORKLOAD_*), riempimento di un solo colore: verde, rosso da FILL_RED_FROM_PERCENT.
const FILL_BAR_HEIGHT: float = 16.0
const FILL_BAR_MIN_WIDTH: float = 60.0
const FILL_BAR_BG_COLOR := Color(0.08, 0.09, 0.11, 1.0)
const FILL_BAR_BORDER_COLOR := Color(0.75, 0.85, 1.0, 0.45)
const FILL_RED_FROM_PERCENT: int = 85
const FILL_GREEN := Color(0.35, 0.75, 0.35, 1.0)
const FILL_RED := Color(0.85, 0.25, 0.25, 1.0)

# Ordine delle linguette, da sinistra a destra (2026-10-10, richiesta utente).
const TAB_ORDER: Array[int] = [
	SecondaryResourceTypes.Category.FOOD, SecondaryResourceTypes.Category.GRAIN,
	SecondaryResourceTypes.Category.RAW_MATERIAL, SecondaryResourceTypes.Category.SEMI_FINISHED,
	SecondaryResourceTypes.Category.TOOL, SecondaryResourceTypes.Category.MEDICINAL,
	SecondaryResourceTypes.Category.APPAREL,
]

# Livello minimo (2026-10-10, richiesta utente): campo − [numero] + a destra della quantità, passo 1,
# scrivibile; 0 = nessun livello (trattino). Quantità sotto il livello: numero in rosso (vince sullo sbiadito delle risorse
# a zero). Sul totale del cibo lo stesso campo in giorni di autonomia. Colonne di larghezza fissa, uguali su tutte le
# righe: quantità e campo restano allineati, il nome si tronca. Valori della partita (GameData.stock_min_levels /
# stock_min_food_days): arrivano da GameScene (set_min_levels, prima di _ready) e ogni cambio esce con min_level_changed /
# min_food_days_changed. L'aggiornamento di ogni secondo tocca solo le quantità, mai i campi: niente testo né focus persi.
# Dal 2026-10-11 (gestione scorte, primo passo) il livello dei materiali grezzi che si raccolgono, tagliano o estraggono
# (StockRequestService.source_kind_for) fa nascere ordini nella coda dei lavori (WarehouseManagerService.request_stock), con il
# suo tooltip (warehouse_min_level_auto_tooltip); per le altre risorse e per i giorni del cibo resta solo indicativo.
signal min_level_changed(resource_name: String, level: int)
# Massimo per risorsa (2026-10-18, Fossa dei rifiuti): secondo campo della riga; oltre, l'eccedenza va buttata.
signal max_level_changed(resource_name: String, level: int)
signal min_food_days_changed(days: int)
# Regole di stoccaggio (2026-10-11): riga "⚙ Regole di stoccaggio" in fondo al cassetto che apre e chiude le regole,
# come "Regole di assegnazione" del cassetto delle task. Per ora una regola: destinazione di carne e pelli in eccesso negli
# ordini di caccia del magazzino (GameData.stock_excess_meat_destination), con il pulsante delle destinazioni della caccia
# (ButcherDestinationButton). Stato e opzioni li passa GameScene (set_excess_meat_destination), la scelta esce con
# excess_meat_destination_changed. Aperta o chiusa resta per la sessione (_rules_open).
signal excess_meat_destination_changed(destination: String)
# Regola "Pesce in eccesso" (2026-10-31): come quella della carne, per le pesche del magazzino
# (GameData.stock_excess_fish_destination), con il pulsante in modalità pesce (ButcherDestinationPair.set_fish_mode).
signal excess_fish_destination_changed(destination: String)
# Inventario (2026-10-11): riga in cima al cassetto con il prossimo inventario (o chi lo sta facendo), dati da GameScene
# (set_inventory_info); i numeri del cassetto sono quelli dell'ultimo inventario, non in tempo reale. Frequenza nelle
# Regole di stoccaggio (ore tra un inventario e l'altro), esce con inventory_interval_changed.
signal inventory_interval_changed(hours: int)
# Regola "Ripetizioni per ordine" (2026-11-29, GameData.stock_order_repeats_max): valore da GameScene
# (set_order_repeats, prima di _ready), i cambi escono con order_repeats_changed.
signal order_repeats_changed(repeats: int)
# Regola "Combustibile negli edifici che lo usano" (2026-10-16, FuelStockService): una casella accesa/spenta
# (GameData.stock_fuel_rule_enabled) e sotto una riga per tipo di edificio con il suo minimo (− [N] +,
# GameData.stock_fuel_min_by_type). Stato e righe da GameScene (set_fuel_rule, prima di _ready); i cambi escono con
# fuel_rule_toggled / fuel_min_changed.
signal fuel_rule_toggled(enabled: bool)
signal fuel_min_changed(type_name: String, level: int)
# Regola "Livelli d'acqua negli edifici" (2026-12-09, prima "Acqua per tettoia" del 2026-11-07): righe per tipo da
# GameScene (set_water_rule, prima di _ready e a ogni "Modifica…"); i cambi escono con water_level_changed. L'acqua di ogni
# edificio si legge nel suo pannello, non qui.
signal water_level_changed(type_name: String, level: int)
# Regola "Trappole per zona" (2026-11-07, TrapService): numero voluto in ogni zona per tipo di trappola; una zona può avere
# il proprio numero (pannello della zona). Valori da GameScene (set_trap_rule), i cambi escono con trap_per_zone_changed.
signal trap_per_zone_changed(trap_name: String, level: int)
# Regola "Rifornisci le Attrezzerie" (2026-10-18, ToolkitStockService): accesa/spenta e pezzi voluti per tipo e attrezzo.
signal toolkit_rule_toggled(enabled: bool)
signal toolkit_target_changed(type_name: String, tool_name: String, level: int)
# Elenchi per tipo di edificio da ricalcolare (2026-10-27, bugfix: calcolati una volta sola, mancavano gli edifici sbloccati
# dopo): emesso all'apertura dei popup "Modifica…" del combustibile e delle Attrezzerie. Chi è collegato risponde subito con set_fuel_rule
# e set_toolkit_rule.
signal rule_rows_refresh_requested
var _fuel_rule_enabled: bool = false
# [{"type", "name", "level", "max"}], una riga per tipo di edificio con le giare (WaterShelterStockService.get_rule_rows).
var _water_rows: Array[Dictionary] = []
var _water_missing: int = 0
# [{"trap": nome, "level": int}], una riga per tipo di trappola.
var _trap_rows: Array[Dictionary] = []
# Massimo del campo delle trappole per zona.
const TRAP_LEVEL_MAX: int = 20
const WATER_MISSING_COLOR := Color(0.95, 0.35, 0.30, 1.0)
var _fuel_rows: Array[Dictionary] = []
var _toolkit_rule_enabled: bool = false
# [{"type", "name", "tools": [{"tool", "level", "max"}]}] (ToolkitStockService.get_rule_rows).
var _toolkit_rows: Array[Dictionary] = []
var _toolkit_popup: PopupPanel = null
const TOOLKIT_POPUP_INSET: int = 8
const TOOLKIT_POPUP_BG_COLOR := Color(0.12, 0.14, 0.18, 1.0)
const TOOLKIT_POPUP_BORDER_COLOR := Color(0.75, 0.85, 1.0, 0.6)
# Regola "Banchetti spontanei" (2026-10-17): casella "al massimo un terzo delle scorte" (GameData.stock_banquet_safe_only).
# Le calorie sono quelle della "Soglia calorie" dello spiazzo (2026-10-18, richiesta utente: prima c'era anche un campo
# qui). Stato da GameScene (set_banquet_rule, prima di _ready); i cambi escono con banquet_safe_only_toggled.
signal banquet_safe_only_toggled(enabled: bool)
var _banquet_safe_only: bool = true
# Regola "Cuoci la carne lasciata nelle postazioni" (2026-10-20, GameData.stock_workstation_food_rule_enabled): una
# casella. Stato da GameScene (set_workstation_food_rule, prima di _ready); i cambi escono con workstation_food_rule_toggled.
signal workstation_food_rule_toggled(enabled: bool)
var _workstation_food_rule_enabled: bool = true
const INVENTORY_INTERVAL_OPTIONS: Array[int] = [6, 12, 24, 48, 72, 120]
var _inventory_label: Label = null
var _inventory_info: Array = []
var _inventory_interval: int = 24
var _order_repeats: int = 5
# Stretta (2026-10-25, richiesta utente: più spazio al nome): basta per quattro cifre.
const QUANTITY_COLUMN_WIDTH: float = 32.0
# Parte in prestito tra parentesi dopo la quantità (2026-12-03, richiesta utente — "10 (4)": 10 in tutto, 4 nelle cinture
# di chi li usa), in azzurro e più piccola, in una sua colonna stretta subito a destra della quantità (_quantity_cell).
const IN_USE_COLUMN_WIDTH: float = 24.0
const IN_USE_COLOR := Color(0.55, 0.8, 1.0, 1.0)
const QUANTITY_CELL_SEPARATION: int = 2
const LEVEL_BUTTON_WIDTH: float = 16.0
const LEVEL_EDIT_WIDTH: float = 38.0
const LEVEL_MAX: int = 99999
const BELOW_LEVEL_COLOR := Color(0.95, 0.35, 0.3, 1.0)
# Scorta oltre il massimo (2026-10-18): ambra.
const ABOVE_MAX_COLOR := Color(0.95, 0.72, 0.25, 1.0)
const LEVEL_NONE_TEXT := "—"
# Righe compatte (2026-10-18, richiesta utente): campi Min/Max stretti con + e − piccoli impilati a destra, rotella per
# cambiarli; massimo vuoto = ∞. Stili propri (margini minimi) perché il tema di base allarga campo e bottoni.
# Stretti (2026-10-25, richiesta utente: più spazio al nome); il LineEdit non si allarga più alla larghezza minima del tema
# (minimum_character_width a 0 in _style_compact_edit). Dal 2026-11-15 (richiesta utente) 29 px, quattro cifre: tettoia
# dell'acqua fino a 4000, semi dei campi oltre 1000.
const LEVEL_COMPACT_EDIT_WIDTH: float = 29.0
# Campo compatto con un massimo fissato a quattro cifre (2026-11-14, richiesta utente: "Acqua per tettoia" mostrava 110
# per 1100): un po' più largo. Il massimo libero (LEVEL_MAX) resta stretto.
const LEVEL_COMPACT_WIDE_EDIT_WIDTH: float = 38.0
const LEVEL_COMPACT_BUTTON_SIZE := Vector2(10.0, 9.0)
# Larghezza fissa della colonna di un campo compatto (campo + bottoni), uguale nelle righe e nell'intestazione "Min"/"Max"
# (2026-10-18: prima l'intestazione misurava un campo di prova fuori dalla scena, senza tema, e le etichette scivolavano).
const LEVEL_COMPACT_COLUMN_WIDTH: float = 40.0
const LEVEL_COMPACT_FONT_SIZE: int = 10
const LEVEL_COMPACT_BUTTON_FONT_SIZE: int = 9
const LEVEL_COMPACT_BG := Color(0.10, 0.11, 0.14, 1.0)
const LEVEL_COMPACT_BORDER := Color(1.0, 1.0, 1.0, 0.18)
const LEVEL_COMPACT_BORDER_FOCUS := Color(1.0, 1.0, 1.0, 0.7)
const LEVEL_INFINITE_TEXT := "∞"
const COLUMN_HEADER_COLOR := Color(1.0, 1.0, 1.0, 0.55)

# Ultima linguetta scelta (per tutta la sessione): all'apertura successiva il cassetto riparte da qui.
static var _last_category: int = SecondaryResourceTypes.Category.FOOD
static var _rules_open: bool = false

var _rules_box: VBoxContainer = null
# Strato delle regole (2026-10-24, richiesta utente — come "Regole di assegnazione"): riquadro ancorato in fondo alla zona
# dell'elenco, sopra l'elenco velato, con la riga ⚙ fuori, sotto (_fit_rules_overlay).
var _list_area: Control = null
var _rules_overlay: PanelContainer = null
var _rules_shade: ColorRect = null
var _rules_toggle: Button = null
var _excess_meat_button: ButcherDestinationPair = null
# Ultimo stato ricevuto prima che il pulsante esistesse (set_excess_meat_destination prima di _ready).
var _excess_meat_state: Array = []
var _excess_fish_button: ButcherDestinationPair = null
var _excess_fish_state: Array = []

var _tab_bar: TabBar = null
var _list_box: VBoxContainer = null
# Categoria -> VBoxContainer con le sue righe (solo quella scelta è visibile).
var _category_boxes: Dictionary = {}
# Specie addomesticate (GameData.domesticated_species, da refresh_stock): filtro delle granaglie domestiche.
var _domesticated_species: Array[String] = []
# Nome risorsa -> Label della quantità (aggiornata a ogni refresh_stock).
var _quantity_labels: Dictionary = {}
# Nome risorsa -> Label della parte in prestito "(n)", una per ogni Label di _quantity_labels, nello stesso ordine.
var _in_use_labels: Dictionary = {}
# Nome risorsa -> Array di LineEdit del suo livello: una risorsa può avere più righe (la carne cruda in Materie prime e in
# "Da cucinare o lavorare" del Cibo), con lo stesso livello tenuto allineato (_sync_level_edits).
var _level_edits: Dictionary = {}
# Stessa cosa per il campo del massimo (2026-10-18).
var _max_edits: Dictionary = {}
var _food_summary_label: Label = null
# Livelli minimi (copia locale dei valori della partita) e ultimi dati ricevuti, per ricolorare subito a un cambio.
var _min_levels: Dictionary = {}
var _min_food_days: int = 0
var _max_levels: Dictionary = {}
var _last_stock: Dictionary = {}
# Parte in uso delle quantità (2026-10-24, GameData.stock_snapshot_in_use): solo per il tooltip.
var _last_in_use: Dictionary = {}
# Carne e pesce crudi sulle postazioni (2026-11-08, GameData.stock_snapshot_processing): solo nel numero mostrato.
var _last_processing: Dictionary = {}
var _last_days: float = -1.0
var _food_days_label: Label = null
# Elenco delle risorse mostrate all'ultima ricostruzione (per accorgersi di una risorsa appena scoperta).
var _shown_names: Array[String] = []

var _fill_row: HBoxContainer = null
var _fill_bar: PanelContainer = null
var _fill: ColorRect = null
var _fill_empty: Control = null
var _fill_percent: Label = null


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_inventory_label = Label.new()
	_inventory_label.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	_inventory_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inventory_label.custom_minimum_size.x = 0.0
	_inventory_label.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_inventory_label)
	if _inventory_info.size() == 2:
		set_inventory_info(String(_inventory_info[0]), String(_inventory_info[1]))
	_build_tabs()
	# Zona dell'elenco: un Control semplice con dentro l'elenco a tutta zona e, sopra, velo e strato delle regole.
	_list_area = Control.new()
	_list_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_list_area)
	# Elenco che scorre in altezza dentro il cassetto, mai in larghezza (il cassetto resta largo SideDrawer.WIDTH).
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list_area.add_child(scroll)
	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 3)
	scroll.add_child(_list_box)
	_build_rules_section()
	_build_fill_bar()
	_mount_fill_bar.call_deferred()


# Dati del villaggio (GameScene, una volta al secondo a cassetto aperto): `stock` nome -> quantità
# (VillageStockService.get_village_stock), `daily_calorie_need` = consumo giornaliero di tutti gli individui,
# `storage_fill` = [spazio occupato, spazio totale] dei depositi (VillageStockService.get_storage_fill).
# `in_use` (2026-10-24): la parte di `stock` fuori dai depositi (attrezzi in prestito, travois trainati).
func refresh_stock(stock: Dictionary, daily_calorie_need: float, storage_fill: Array = [], in_use: Dictionary = {}, processing: Dictionary = {},
		domesticated_species: Array[String] = []) -> void:
	if _list_box == null:
		return
	_domesticated_species = domesticated_species
	var names := _visible_resource_names()
	# Livelli spenti (2026-10-31, richiesta utente — prodotti senza la loro postazione completa): righe rifatte quando
	# cambiano (un edificio finito o demolito).
	var locks := _level_locks(names)
	if names != _shown_names or locks != _shown_locks:
		_shown_locks = locks
		_rebuild_rows(names)
	_last_stock = stock
	_last_in_use = in_use
	_last_processing = processing
	var calories := VillageStockService.get_food_calories(stock)
	_last_days = -1.0 if daily_calorie_need <= 0.0 else calories / daily_calorie_need
	if _food_summary_label != null:
		_food_summary_label.text = tr("warehouse_food_total_label").format({"calories": roundi(calories)})
	_apply_quantities()
	if storage_fill.size() >= 2:
		_set_fill(float(storage_fill[0]), float(storage_fill[1]))


# Riga dell'inventario: testo e tooltip (GameScene, a ogni aggiornamento del cassetto).
func set_inventory_info(text: String, tooltip: String) -> void:
	_inventory_info = [text, tooltip]
	if _inventory_label != null:
		_inventory_label.text = text
		_inventory_label.tooltip_text = TooltipText.wrap(tooltip)


# Frequenza dell'inventario della partita (GameScene, prima di _ready).
func set_inventory_interval(hours: int) -> void:
	_inventory_interval = hours


# Ripetizioni per ordine della partita (GameScene, prima di _ready).
func set_order_repeats(repeats: int) -> void:
	_order_repeats = repeats


# Valori della partita (GameScene, prima di aggiungere il pannello al cassetto).
func set_min_levels(levels: Dictionary, food_days: int) -> void:
	_min_levels = levels.duplicate()
	_min_food_days = maxi(food_days, 0)


# Massimi per risorsa della partita (2026-10-18), prima di aggiungere il pannello al cassetto.
func set_max_levels(levels: Dictionary) -> void:
	_max_levels = levels.duplicate()


# `rows`: [{"type", "name" (chiave tr), "level"}] (FuelStockService.get_rule_rows).
func set_fuel_rule(enabled: bool, rows: Array[Dictionary]) -> void:
	_fuel_rule_enabled = enabled
	_fuel_rows = rows.duplicate()


# `max_level`: capienza d'acqua di una tettoia; `missing`: giare che mancano nei magazzini (riga rossa), all'ultimo Inventario.
func set_water_rule(rows: Array[Dictionary], missing: int = 0) -> void:
	_water_rows = rows.duplicate(true)
	_water_missing = missing


func set_trap_rule(rows: Array[Dictionary]) -> void:
	_trap_rows = rows.duplicate(true)


# Regola "Trappole per zona": una riga per tipo di trappola, nome e campo compatto a destra (0 = nessuna).
func _build_trap_rule_rows() -> Control:
	# Una riga sola con "Modifica…" (2026-11-12, richiesta utente: le trappole cominciavano a essere tante), come
	# Attrezzerie e combustibile: nel popup una riga per trappola col numero per zona.
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.tooltip_text = TooltipText.wrap(tr("warehouse_rule_traps_tooltip"))
	var label := Label.new()
	label.text = tr("warehouse_rule_traps_group")
	label.tooltip_text = TooltipText.wrap(row.tooltip_text)
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	var edit_button := Button.new()
	edit_button.text = tr("warehouse_rule_toolkit_edit")
	edit_button.tooltip_text = TooltipText.wrap(tr("warehouse_rule_traps_edit_tooltip"))
	edit_button.focus_mode = Control.FOCUS_NONE
	edit_button.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	edit_button.pressed.connect(func() -> void:
		_open_rule_popup(edit_button, "warehouse_rule_traps_group", "warehouse_rule_traps_empty", func() -> Array: return _trap_rows, _fill_trap_popup)
	)
	row.add_child(edit_button)
	return row


# Righe del popup delle trappole: per ogni tipo icona, nome e campo del numero per zona. Il tooltip aggiunge l'eventuale
# vincolo di piazzamento (TrapService.placement_note: il cesto a caduta vuole una tettoia delle gabbie).
func _fill_trap_popup(box: VBoxContainer) -> void:
	for entry in _trap_rows:
		var trap_name := String(entry["trap"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var note := TrapService.placement_note(trap_name)
		row.tooltip_text = TooltipText.wrap(tr("warehouse_rule_traps_tooltip") + ("\n\n" + note if note != "" else ""))
		var icon_box := Control.new()
		icon_box.custom_minimum_size = Vector2(LIST_ICON_SIDE, LIST_ICON_SIDE)
		icon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var icon_node := IconRegistry.get_resource_icon_node(trap_name)
		if icon_node != null:
			icon_node.set_anchors_preset(Control.PRESET_FULL_RECT)
			icon_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon_box.add_child(icon_node)
		row.add_child(icon_box)
		var label := _toolkit_popup_label(IconRegistry.get_resource_display_name(trap_name))
		label.tooltip_text = row.tooltip_text
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(label)
		row.add_child(build_level_field(int(entry["level"]), func(level: int) -> void:
			entry["level"] = level
			trap_per_zone_changed.emit(trap_name, level)
		, "warehouse_rule_traps_tooltip", 1, 0, true, LEVEL_NONE_TEXT, TRAP_LEVEL_MAX))
		box.add_child(row)


# Regola "Livelli d'acqua negli edifici" (2026-12-09): una riga sola con "Modifica…", come trappole e combustibile; nel
# popup una riga per tipo di edificio con le giare e il suo livello (a passi di 100, 0 = spento).
func _build_water_rule_rows() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.tooltip_text = TooltipText.wrap(tr("warehouse_rule_water_tooltip"))
	var label := Label.new()
	label.text = tr("warehouse_rule_water")
	# Giare che mancano (2026-11-07): nella stessa riga, in rosso.
	if _water_missing > 0:
		label.text += " · " + tr("warehouse_rule_water_missing").format({"count": _water_missing})
		label.add_theme_color_override("font_color", WATER_MISSING_COLOR)
	label.tooltip_text = TooltipText.wrap(row.tooltip_text)
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	var edit_button := Button.new()
	edit_button.text = tr("warehouse_rule_toolkit_edit")
	edit_button.tooltip_text = TooltipText.wrap(tr("warehouse_rule_water_edit_tooltip"))
	edit_button.focus_mode = Control.FOCUS_NONE
	edit_button.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	edit_button.pressed.connect(func() -> void:
		_open_rule_popup(edit_button, "warehouse_rule_water", "warehouse_rule_water_empty", func() -> Array: return _water_rows, _fill_water_popup)
	)
	row.add_child(edit_button)
	return row


# Righe del popup dell'acqua: per ogni tipo icona, nome e campo del livello (fino all'acqua di tutte le sue giare piene).
func _fill_water_popup(box: VBoxContainer) -> void:
	for entry in _water_rows:
		var type_name := String(entry.get("type", ""))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.tooltip_text = TooltipText.wrap(tr("warehouse_rule_water_tooltip"))
		row.add_child(IconRegistry.build_building_icon_box(type_name, LIST_ICON_SIDE))
		var label := _toolkit_popup_label(tr(String(entry.get("name", type_name))))
		label.tooltip_text = row.tooltip_text
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(label)
		var max_level := int(entry.get("max", 0))
		row.add_child(build_level_field(int(entry.get("level", 0)), func(level: int) -> void:
			entry["level"] = level
			water_level_changed.emit(type_name, level)
		, "warehouse_rule_water_tooltip", 100, 0, true, LEVEL_NONE_TEXT, max_level if max_level > 0 else LEVEL_MAX))
		box.add_child(row)


func set_banquet_rule(safe_only: bool) -> void:
	_banquet_safe_only = safe_only


# Regole che servono a un edificio (2026-11-07, richiesta utente): "Banchetti spontanei", "Acqua per tettoia" e
# "Rifornisci le Attrezzerie" compaiono solo con almeno un edificio finito che le usa (spiazzo delle feste, tettoia
# dell'acqua, edificio con Attrezzeria). I valori restano salvati anche mentre la regola è nascosta. Default: tutte visibili.
const RULE_BANQUET := "banquet"
const RULE_WATER := "water"
const RULE_TOOLKIT := "toolkit"
# "Trappole per zona" (2026-11-07): con almeno un edificio finito che fabbrica una trappola (capanna del trappoliere).
const RULE_TRAPS := "traps"
# "Coltiva in automatico tutti i terreni" stava qui dal 2026-11-15 al 2026-12-05: ora è "Semina e mietitura automatiche
# nei terreni" nelle Regole di assegnazione (TaskAssignmentPanel), perché non passa dall'inventario.
# "Semi nei campi" e "Cura dei campi" stavano qui dal 2026-11-15 al 2026-12-08: ora nella scheda 🌾 (AgriculturePanel).
# Massimo dei giorni di cibo e di paglia (mangiatoie e lettiere: pannello Animali e pannello dell'edificio). Le due regole
# stavano qui fino al 2026-11-17; ora sono per specie nel pannello Animali (richiesta utente).
const FEEDER_DAYS_MAX := 60
const BANQUET_BUILDING_TYPE := "feast_ground"
var _available_rules: Dictionary = {RULE_BANQUET: true, RULE_WATER: true, RULE_TOOLKIT: true, RULE_TRAPS: true}


func set_available_rules(available: Dictionary) -> void:
	_available_rules = available.duplicate()


func get_available_rules() -> Dictionary:
	return _available_rules


# {RULE_*: bool} dagli edifici finiti e non demoliti di `world`.
static func available_rules_for(world: World) -> Dictionary:
	var result := {RULE_BANQUET: false, RULE_WATER: false, RULE_TOOLKIT: false, RULE_TRAPS: false}
	if world == null:
		return result
	var trap_workstations: Array[String] = []
	for trap_name in TrapService.list_trap_names():
		for type_name in TrapService.get_rules(trap_name).recipe_workstation_types:
			trap_workstations.append(type_name)
	for building in world.buildings:
		if building == null or building.is_demolished or not building.is_complete:
			continue
		if building.building_type_name == BANQUET_BUILDING_TYPE:
			result[RULE_BANQUET] = true
		if WaterShelterStockService.type_has_water_jars(building.building_type_name):
			result[RULE_WATER] = true
		if BuildingToolkitService.type_has_toolkit(building.building_type_name):
			result[RULE_TOOLKIT] = true
		if trap_workstations.has(building.building_type_name):
			result[RULE_TRAPS] = true
	return result


# Regola dei banchetti spontanei: titolo e la casella del terzo delle scorte.
func _build_banquet_rule_rows() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var title := Label.new()
	title.text = tr("warehouse_rule_banquet")
	title.tooltip_text = TooltipText.wrap(tr("warehouse_rule_banquet_tooltip"))
	title.mouse_filter = Control.MOUSE_FILTER_PASS
	title.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	box.add_child(title)
	var safe_toggle := CheckBox.new()
	safe_toggle.text = tr("warehouse_rule_banquet_safe_only")
	safe_toggle.tooltip_text = TooltipText.wrap(tr("warehouse_rule_banquet_safe_only_tooltip"))
	safe_toggle.button_pressed = _banquet_safe_only
	safe_toggle.focus_mode = Control.FOCUS_NONE
	safe_toggle.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	safe_toggle.toggled.connect(func(pressed: bool) -> void:
		_banquet_safe_only = pressed
		banquet_safe_only_toggled.emit(pressed)
	)
	box.add_child(safe_toggle)
	return box


func set_workstation_food_rule(enabled: bool) -> void:
	_workstation_food_rule_enabled = enabled


# Regola della carne lasciata nelle postazioni: una casella, con la spiegazione nel tooltip.
func _build_workstation_food_rule_row() -> Control:
	var toggle := CheckBox.new()
	toggle.text = tr("warehouse_rule_workstation_food")
	toggle.tooltip_text = TooltipText.wrap(tr("warehouse_rule_workstation_food_tooltip"))
	toggle.button_pressed = _workstation_food_rule_enabled
	toggle.focus_mode = Control.FOCUS_NONE
	toggle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toggle.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	toggle.toggled.connect(func(pressed: bool) -> void:
		_workstation_food_rule_enabled = pressed
		workstation_food_rule_toggled.emit(pressed)
	)
	return toggle


func set_toolkit_rule(enabled: bool, rows: Array[Dictionary]) -> void:
	_toolkit_rule_enabled = enabled
	_toolkit_rows = rows.duplicate(true)


# Regola "Rifornisci le Attrezzerie" (2026-10-18): casella accesa/spenta e accanto "Modifica…", che apre il dettaglio in
# un popup (2026-10-18, richiesta utente: aperto sempre nel cassetto lo allargava e occupava troppo; come "Modifica
# ordine…" delle Regole di assegnazione). Nel popup, per ogni tipo con Attrezzeria icona e nome e sotto, rientrati, gli
# attrezzi che accetta con il campo compatto dei pezzi voluti (tetto: pezzi per tipo dell'Attrezzeria). Valgono per
# tutti gli edifici di quel tipo.
func _build_toolkit_rule_rows() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var toggle := CheckBox.new()
	toggle.text = tr("warehouse_rule_toolkit")
	toggle.tooltip_text = TooltipText.wrap(tr("warehouse_rule_toolkit_tooltip"))
	toggle.button_pressed = _toolkit_rule_enabled
	toggle.focus_mode = Control.FOCUS_NONE
	toggle.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toggle.clip_text = true
	toggle.toggled.connect(func(pressed: bool) -> void:
		_toolkit_rule_enabled = pressed
		toolkit_rule_toggled.emit(pressed)
	)
	row.add_child(toggle)
	var edit_button := Button.new()
	edit_button.text = tr("warehouse_rule_toolkit_edit")
	edit_button.tooltip_text = TooltipText.wrap(tr("warehouse_rule_toolkit_edit_tooltip"))
	edit_button.focus_mode = Control.FOCUS_NONE
	edit_button.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	edit_button.pressed.connect(func() -> void:
		_open_rule_popup(edit_button, "warehouse_rule_toolkit", "warehouse_rule_toolkit_empty", func() -> Array: return _toolkit_rows, _fill_toolkit_popup, true)
	)
	row.add_child(edit_button)
	return row


# Popup "Modifica…" delle regole (2026-10-18 Attrezzerie, 2026-10-27 anche combustibile): le righe si ricalcolano a ogni
# apertura (rule_rows_refresh_requested) e il popup si rifà da capo; largo quanto il cassetto, alto quanto le voci (al
# massimo lo schermo, poi scorrono), con il fondo appena sopra il pulsante. Si chiude con un clic fuori o Esc.
# `wide` (2026-12-14, tabella delle Attrezzerie): largo quanto il contenuto, anche oltre il cassetto (sopra gli altri
# cassetti e pannelli), al massimo lo schermo; se non basta scorre anche in orizzontale.
func _open_rule_popup(anchor: Control, title_key: String, empty_key: String, rows: Callable, fill: Callable, wide: bool = false) -> void:
	rule_rows_refresh_requested.emit()
	if _toolkit_popup != null:
		_toolkit_popup.queue_free()
	_toolkit_popup = PopupPanel.new()
	_toolkit_popup.add_theme_stylebox_override("panel", _make_toolkit_popup_style())
	add_child(_toolkit_popup)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if wide else ScrollContainer.SCROLL_MODE_DISABLED
	_toolkit_popup.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 2)
	scroll.add_child(box)
	var title := Label.new()
	title.text = tr(title_key)
	title.add_theme_font_size_override("font_size", SECTION_FONT_SIZE)
	box.add_child(title)
	if (rows.call() as Array).is_empty():
		var empty := Label.new()
		empty.text = tr(empty_key)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
		box.add_child(empty)
	fill.call(box)
	var style := _toolkit_popup.get_theme_stylebox("panel")
	var margins := style.get_minimum_size() if style != null else Vector2.ZERO
	var screen_height := int(get_viewport().get_visible_rect().size.y)
	var screen_width := int(get_viewport().get_visible_rect().size.x)
	var width := int(get_global_rect().size.x) - 2 * TOOLKIT_POPUP_INSET
	if wide:
		var content_width := int(ceilf(box.get_combined_minimum_size().x + margins.x))
		width = clampi(content_width, width, screen_width - 2 * TOOLKIT_POPUP_INSET)
	# Larghezza vera prima di misurare (2026-10-31): senza, le Label che vanno a capo (il messaggio "vuoto") misurano una
	# riga per parola e il popup veniva alto quanto lo schermo.
	box.custom_minimum_size.x = maxf(width - margins.x, box.get_combined_minimum_size().x if wide else 0.0)
	var extra_height := 12 if wide and box.get_combined_minimum_size().x + margins.x > width else 0
	var height := mini(int(ceilf(box.get_combined_minimum_size().y + margins.y)) + extra_height, screen_height - 2 * TOOLKIT_POPUP_INSET)
	var x := clampi(int(get_global_rect().position.x) + TOOLKIT_POPUP_INSET, TOOLKIT_POPUP_INSET, maxi(screen_width - width - TOOLKIT_POPUP_INSET, TOOLKIT_POPUP_INSET))
	var y := clampi(int(anchor.get_global_rect().position.y) - height - 4, 0, maxi(screen_height - height, 0))
	_toolkit_popup.popup(Rect2i(Vector2i(x, y), Vector2i(width, height)))


# Popup delle Attrezzerie a tabella (2026-12-14, richiesta utente: l'elenco edificio → attrezzi era illeggibile con
# tanti edifici): una riga per tipo di edificio, una colonna per attrezzo (icona in testa, i più usati a sinistra), la
# casella dei pezzi voluti dove il tipo accetta l'attrezzo, un puntino dove no; righe a colori alterni, riga in fondo
# con il totale per attrezzo; passando sopra una casella la riga si evidenzia e in alto si legge edificio e attrezzo.
const TOOLKIT_TABLE_NAME_WIDTH: float = 180.0
const TOOLKIT_TABLE_CELL_WIDTH: float = 46.0
const TOOLKIT_TABLE_ROW_HEIGHT: float = 26.0
const TOOLKIT_TABLE_ZEBRA_COLOR := Color(1.0, 1.0, 1.0, 0.05)
const TOOLKIT_TABLE_HOVER_COLOR := Color(0.75, 0.85, 1.0, 0.18)
const TOOLKIT_TABLE_DIM_COLOR := Color(1.0, 1.0, 1.0, 0.25)
const TOOLKIT_TABLE_HINT_COLOR := Color(1.0, 1.0, 1.0, 0.6)
const TOOLKIT_TABLE_GRID_COLOR := Color(1.0, 1.0, 1.0, 0.12)


func _fill_toolkit_popup(box: VBoxContainer) -> void:
	if _toolkit_rows.is_empty():
		return
	var tool_names := _toolkit_table_columns()
	var hint := Label.new()
	hint.text = tr("warehouse_rule_toolkit_hint")
	hint.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	hint.add_theme_color_override("font_color", TOOLKIT_TABLE_HINT_COLOR)
	box.add_child(hint)
	var set_hint := func(text: String) -> void:
		hint.text = text if text != "" else tr("warehouse_rule_toolkit_hint")
	# Griglia (2026-12-14, richiesta utente: nelle righe in basso non si capiva a che attrezzo andava la casella): ogni
	# casella ha la linea verticale a sinistra e la colonna sotto il mouse si illumina tutta, intestazione compresa.
	var column_styles := {}
	for tool_name in tool_names:
		column_styles[tool_name] = []
	var set_column_hover := func(tool_name: String, on: bool) -> void:
		for style in column_styles.get(tool_name, []):
			(style as StyleBoxFlat).bg_color = TOOLKIT_TABLE_HOVER_COLOR if on else Color(0, 0, 0, 0)
	# Intestazione con le icone degli attrezzi: in cima e ripetuta sopra il Totale.
	var add_header_row := func() -> void:
		var header := _toolkit_table_row()
		header.add_child(_toolkit_table_name_cell(null, ""))
		for tool_name in tool_names:
			var display_name := IconRegistry.get_resource_display_name(tool_name)
			var cell := _toolkit_table_cell(column_styles[tool_name])
			cell.tooltip_text = display_name
			cell.mouse_filter = Control.MOUSE_FILTER_STOP
			var icon := PickupChoiceMenu.build_resource_icon_box(tool_name)
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			cell.add_child(icon)
			cell.mouse_entered.connect(func() -> void:
				set_hint.call(display_name)
				set_column_hover.call(tool_name, true)
			)
			cell.mouse_exited.connect(func() -> void:
				set_hint.call("")
				set_column_hover.call(tool_name, false)
			)
			header.add_child(cell)
		box.add_child(header)
	add_header_row.call()
	# Totali per attrezzo (etichette aggiornate a ogni cambio).
	var totals := {}
	var total_labels := {}
	for tool_name in tool_names:
		totals[tool_name] = 0
	var refresh_total := func(tool_name: String) -> void:
		var sum := 0
		for entry in _toolkit_rows:
			for tool_entry in entry.get("tools", []):
				if String(tool_entry.get("tool", "")) == tool_name:
					sum += int(tool_entry.get("level", 0))
		var label: Label = total_labels.get(tool_name)
		if label != null:
			label.text = str(sum) if sum > 0 else LEVEL_NONE_TEXT
	var row_index := 0
	for entry in _toolkit_rows:
		var type_name := String(entry.get("type", ""))
		var building_name := tr(String(entry.get("name", type_name)))
		var by_tool := {}
		for tool_entry in entry.get("tools", []):
			by_tool[String(tool_entry.get("tool", ""))] = tool_entry
		var row_panel := PanelContainer.new()
		var row_style := StyleBoxFlat.new()
		var base_color := TOOLKIT_TABLE_ZEBRA_COLOR if row_index % 2 == 1 else Color(0, 0, 0, 0)
		row_style.bg_color = base_color
		row_style.set_corner_radius_all(3)
		row_panel.add_theme_stylebox_override("panel", row_style)
		row_panel.mouse_filter = Control.MOUSE_FILTER_PASS
		var row := _toolkit_table_row()
		row_panel.add_child(row)
		var on_hover := func(tool_name: String) -> void:
			row_style.bg_color = TOOLKIT_TABLE_HOVER_COLOR
			set_column_hover.call(tool_name, true)
			set_hint.call(building_name if tool_name == "" else "%s · %s" % [building_name, IconRegistry.get_resource_display_name(tool_name)])
		var on_leave := func(tool_name: String) -> void:
			row_style.bg_color = base_color
			set_column_hover.call(tool_name, false)
			set_hint.call("")
		var name_cell := _toolkit_table_name_cell(IconRegistry.build_building_icon_box(type_name, LIST_ICON_SIDE), building_name)
		name_cell.mouse_entered.connect(func() -> void: on_hover.call(""))
		name_cell.mouse_exited.connect(func() -> void: on_leave.call(""))
		row.add_child(name_cell)
		for tool_name in tool_names:
			var cell := _toolkit_table_cell(column_styles[tool_name])
			cell.mouse_entered.connect(func() -> void: on_hover.call(tool_name))
			cell.mouse_exited.connect(func() -> void: on_leave.call(tool_name))
			if not by_tool.has(tool_name):
				var dot := Label.new()
				dot.text = "·"
				dot.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
				dot.add_theme_color_override("font_color", TOOLKIT_TABLE_DIM_COLOR)
				dot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
				cell.add_child(dot)
				row.add_child(cell)
				continue
			var tool_entry: Dictionary = by_tool[tool_name]
			var max_units := int(tool_entry.get("max", 0))
			totals[tool_name] = int(totals[tool_name]) + int(tool_entry.get("level", 0))
			var field := build_level_field(int(tool_entry.get("level", 0)), func(level: int) -> void:
				var clamped := mini(level, max_units)
				tool_entry["level"] = clamped
				toolkit_target_changed.emit(type_name, tool_name, clamped)
				refresh_total.call(tool_name)
			# Massimo dell'Attrezzeria anche nel campo (2026-11-13, bugfix: mostrava il numero scritto oltre il massimo).
			, "warehouse_rule_toolkit_tool_tooltip", 1, 0, true, LEVEL_NONE_TEXT, max_units)
			# Tooltip che dice a che attrezzo va la casella (2026-12-14, richiesta utente), su tutto il campo: il campo, il
			# numero e i pulsanti avevano ognuno il testo generico.
			var cell_tooltip := TooltipText.wrap(tr("warehouse_rule_toolkit_cell_tooltip").format({
				"tool": IconRegistry.get_resource_display_name(tool_name), "building": building_name, "max": max_units}))
			field.tooltip_text = cell_tooltip
			for child in field.find_children("*", "Control", true, false):
				(child as Control).tooltip_text = cell_tooltip
			field.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			field.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			for child in field.find_children("*", "Control", true, false):
				(child as Control).mouse_entered.connect(func() -> void: on_hover.call(tool_name))
			field.mouse_entered.connect(func() -> void: on_hover.call(tool_name))
			cell.add_child(field)
			row.add_child(cell)
		box.add_child(row_panel)
		row_index += 1
	# Riga del totale, separata da una linea e con sopra di nuovo le icone.
	box.add_child(HSeparator.new())
	add_header_row.call()
	var total_row := _toolkit_table_row()
	var total_name := _toolkit_table_name_cell(null, tr("warehouse_rule_toolkit_total"))
	total_row.add_child(total_name)
	for tool_name in tool_names:
		var cell := _toolkit_table_cell(column_styles[tool_name])
		var label := Label.new()
		label.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.text = str(totals[tool_name]) if int(totals[tool_name]) > 0 else LEVEL_NONE_TEXT
		total_labels[tool_name] = label
		cell.add_child(label)
		total_row.add_child(cell)
	box.add_child(total_row)


# Colonne della tabella: tutti gli attrezzi delle righe, prima quelli usati da più tipi, a pari merito nell'ordine in cui
# compaiono.
func _toolkit_table_columns() -> Array[String]:
	var counts := {}
	var order: Array[String] = []
	for entry in _toolkit_rows:
		for tool_entry in entry.get("tools", []):
			var tool_name := String(tool_entry.get("tool", ""))
			if not counts.has(tool_name):
				counts[tool_name] = 0
				order.append(tool_name)
			counts[tool_name] = int(counts[tool_name]) + 1
	var first_seen := {}
	for i in order.size():
		first_seen[order[i]] = i
	order.sort_custom(func(a: String, b: String) -> bool:
		if int(counts[a]) != int(counts[b]):
			return int(counts[a]) > int(counts[b])
		return int(first_seen[a]) < int(first_seen[b])
	)
	return order


func _toolkit_table_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	row.custom_minimum_size.y = TOOLKIT_TABLE_ROW_HEIGHT
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	return row


# Casella della colonna: linea verticale a sinistra (la griglia) e fondo trasparente che si illumina con la colonna; il
# suo stile va in `column_styles`, le caselle della stessa colonna.
func _toolkit_table_cell(column_styles: Array) -> PanelContainer:
	var cell := PanelContainer.new()
	cell.custom_minimum_size = Vector2(TOOLKIT_TABLE_CELL_WIDTH, TOOLKIT_TABLE_ROW_HEIGHT)
	cell.mouse_filter = Control.MOUSE_FILTER_PASS
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	style.border_width_left = 1
	style.border_color = TOOLKIT_TABLE_GRID_COLOR
	cell.add_theme_stylebox_override("panel", style)
	column_styles.append(style)
	return cell


# Cella del nome: icona (facoltativa) e nome accorciato con "…" (il nome intero nel tooltip).
func _toolkit_table_name_cell(icon: Control, text: String) -> HBoxContainer:
	var cell := HBoxContainer.new()
	cell.add_theme_constant_override("separation", 6)
	cell.custom_minimum_size = Vector2(TOOLKIT_TABLE_NAME_WIDTH, TOOLKIT_TABLE_ROW_HEIGHT)
	cell.mouse_filter = Control.MOUSE_FILTER_PASS
	cell.tooltip_text = text
	if icon != null:
		cell.add_child(icon)
	var label := _toolkit_popup_label(text)
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	cell.add_child(label)
	return cell


# Righe del popup del combustibile: per ogni tipo icona, nome e campo della scorta.
func _fill_fuel_popup(box: VBoxContainer) -> void:
	for entry in _fuel_rows:
		var type_name := String(entry.get("type", ""))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.tooltip_text = TooltipText.wrap(tr("warehouse_rule_fuel_type_tooltip"))
		row.add_child(IconRegistry.build_building_icon_box(type_name, LIST_ICON_SIDE))
		var label := _toolkit_popup_label(tr(String(entry.get("name", type_name))))
		label.tooltip_text = TooltipText.wrap(row.tooltip_text)
		label.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(label)
		row.add_child(build_level_field(int(entry.get("level", 0)), func(level: int) -> void:
			entry["level"] = level
			fuel_min_changed.emit(type_name, level)
		, "warehouse_rule_fuel_type_tooltip"))
		box.add_child(row)


# Etichetta del popup che si accorcia con "…" invece di allargarlo.
func _toolkit_popup_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return label


# Fondo pieno con bordo chiaro, come il popup "Modifica ordine…" delle Regole di assegnazione.
func _make_toolkit_popup_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = TOOLKIT_POPUP_BG_COLOR
	style.set_border_width_all(1)
	style.border_color = TOOLKIT_POPUP_BORDER_COLOR
	style.set_corner_radius_all(4)
	style.content_margin_left = 6
	style.content_margin_right = 6
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	return style


# Regola del combustibile: casella accesa/spenta e accanto "Modifica…" (2026-10-27, richiesta utente: l'elenco dei tipi
# si allungava), che apre il popup con, per ogni tipo, icona, nome e campo della scorta.
func _build_fuel_rule_rows() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var toggle := CheckBox.new()
	toggle.text = tr("warehouse_rule_fuel")
	toggle.tooltip_text = TooltipText.wrap(tr("warehouse_rule_fuel_tooltip"))
	toggle.button_pressed = _fuel_rule_enabled
	toggle.focus_mode = Control.FOCUS_NONE
	toggle.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toggle.clip_text = true
	toggle.toggled.connect(func(pressed: bool) -> void:
		_fuel_rule_enabled = pressed
		fuel_rule_toggled.emit(pressed)
	)
	row.add_child(toggle)
	var edit_button := Button.new()
	edit_button.text = tr("warehouse_rule_toolkit_edit")
	edit_button.tooltip_text = TooltipText.wrap(tr("warehouse_rule_fuel_edit_tooltip"))
	edit_button.focus_mode = Control.FOCUS_NONE
	edit_button.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	edit_button.pressed.connect(func() -> void:
		_open_rule_popup(edit_button, "warehouse_rule_fuel", "warehouse_rule_fuel_empty", func() -> Array: return _fuel_rows, _fill_fuel_popup)
	)
	row.add_child(edit_button)
	return row


# Stato del pulsante della regola "Carne e pelli in eccesso" (stessi argomenti di ButcherDestinationButton.set_destination).
func set_excess_meat_destination(is_shown: bool, current: Dictionary, options: Array[Dictionary]) -> void:
	_excess_meat_state = [is_shown, current, options]
	if _excess_meat_button != null:
		_excess_meat_button.set_destination(is_shown, current, options)


# Stato del pulsante della regola "Pesce in eccesso" (stessi argomenti di set_excess_meat_destination).
func set_excess_fish_destination(is_shown: bool, current: Dictionary, options: Array[Dictionary]) -> void:
	_excess_fish_state = [is_shown, current, options]
	if _excess_fish_button != null:
		_excess_fish_button.set_destination(is_shown, current, options)


# Regola "Frequenza dell'inventario" (2026-10-11): ogni 6 h, 12 h, 1, 2, 3 o 5 giorni.
func _build_inventory_interval_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.tooltip_text = TooltipText.wrap(tr("warehouse_rule_inventory_interval_tooltip"))
	var label := Label.new()
	label.text = tr("warehouse_rule_inventory_interval")
	label.tooltip_text = TooltipText.wrap(row.tooltip_text)
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	var picker := OptionButton.new()
	picker.focus_mode = Control.FOCUS_NONE
	picker.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	picker.tooltip_text = TooltipText.wrap(row.tooltip_text)
	for hours in INVENTORY_INTERVAL_OPTIONS:
		var text := tr("warehouse_inventory_every_hours").format({"hours": hours}) if hours < 24 \
			else tr("warehouse_inventory_every_days").format({"days": hours / 24})
		picker.add_item(text, hours)
	picker.select(maxi(INVENTORY_INTERVAL_OPTIONS.find(_inventory_interval), 0))
	picker.item_selected.connect(func(index: int) -> void:
		_inventory_interval = picker.get_item_id(index)
		inventory_interval_changed.emit(_inventory_interval)
	)
	row.add_child(picker)
	return row


# Regola "Ripetizioni per ordine" (2026-11-29): da 1 a StockRequestService.ORDER_REPEATS_MAX.
func _build_order_repeats_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.tooltip_text = TooltipText.wrap(tr("warehouse_rule_order_repeats_tooltip"))
	var label := Label.new()
	label.text = tr("warehouse_rule_order_repeats")
	label.tooltip_text = row.tooltip_text
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	var picker := OptionButton.new()
	picker.focus_mode = Control.FOCUS_NONE
	picker.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	picker.tooltip_text = row.tooltip_text
	for repeats in range(1, StockRequestService.ORDER_REPEATS_MAX + 1):
		picker.add_item(str(repeats), repeats)
	picker.select(clampi(_order_repeats, 1, StockRequestService.ORDER_REPEATS_MAX) - 1)
	picker.item_selected.connect(func(index: int) -> void:
		_order_repeats = picker.get_item_id(index)
		order_repeats_changed.emit(_order_repeats)
	)
	row.add_child(picker)
	return row


func _build_rules_section() -> void:
	add_child(HSeparator.new())
	var toggle := Button.new()
	toggle.text = tr("warehouse_rules")
	toggle.flat = true
	toggle.toggle_mode = true
	toggle.button_pressed = _rules_open
	toggle.focus_mode = Control.FOCUS_NONE
	toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	toggle.add_theme_font_size_override("font_size", SECTION_FONT_SIZE)
	add_child(toggle)
	_rules_toggle = toggle
	_rules_shade = ColorRect.new()
	_rules_shade.color = TaskAssignmentPanel.MODAL_SHADE_COLOR
	_rules_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rules_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_rules_shade.visible = false
	_list_area.add_child(_rules_shade)
	# Strato ancorato in basso, alto quanto il suo contenuto, al massimo quanto la zona dell'elenco (oltre scorre).
	_rules_overlay = PanelContainer.new()
	_rules_overlay.anchor_left = 0.0
	_rules_overlay.anchor_right = 1.0
	_rules_overlay.anchor_top = 1.0
	_rules_overlay.anchor_bottom = 1.0
	_rules_overlay.offset_left = 0.0
	_rules_overlay.offset_right = 0.0
	_rules_overlay.offset_bottom = 0.0
	_rules_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_rules_overlay.visible = false
	_rules_overlay.add_theme_stylebox_override("panel", TaskAssignmentPanel.make_overlay_style(self))
	_list_area.add_child(_rules_overlay)
	var rules_scroll := ScrollContainer.new()
	rules_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rules_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rules_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_rules_overlay.add_child(rules_scroll)
	_rules_box = VBoxContainer.new()
	_rules_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rules_box.add_theme_constant_override("separation", 4)
	rules_scroll.add_child(_rules_box)
	toggle.toggled.connect(_on_rules_toggled)
	_list_area.resized.connect(_fit_rules_overlay)
	_rules_box.minimum_size_changed.connect(_fit_rules_overlay)
	if _rules_open:
		_on_rules_toggled.call_deferred(true)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.tooltip_text = TooltipText.wrap(tr("warehouse_rule_excess_meat_tooltip"))
	var label := Label.new()
	label.text = tr("warehouse_rule_excess_meat")
	label.tooltip_text = TooltipText.wrap(row.tooltip_text)
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	_excess_meat_button = ButcherDestinationPair.new()
	_excess_meat_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_excess_meat_button.tooltip_key = "warehouse_rule_excess_meat_button_tooltip"
	_excess_meat_button.destination_chosen.connect(func(destination: String) -> void: excess_meat_destination_changed.emit(destination))
	row.add_child(_excess_meat_button)
	var fish_row := HBoxContainer.new()
	fish_row.add_theme_constant_override("separation", 6)
	fish_row.tooltip_text = TooltipText.wrap(tr("warehouse_rule_excess_fish_tooltip"))
	var fish_label := Label.new()
	fish_label.text = tr("warehouse_rule_excess_fish")
	fish_label.tooltip_text = TooltipText.wrap(fish_row.tooltip_text)
	fish_label.mouse_filter = Control.MOUSE_FILTER_PASS
	fish_label.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	fish_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fish_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fish_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fish_row.add_child(fish_label)
	_excess_fish_button = ButcherDestinationPair.new()
	_excess_fish_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_excess_fish_button.tooltip_key = "warehouse_rule_excess_fish_button_tooltip"
	_excess_fish_button.set_fish_mode(true)
	_excess_fish_button.destination_chosen.connect(func(destination: String) -> void: excess_fish_destination_changed.emit(destination))
	fish_row.add_child(_excess_fish_button)
	# Frequenza dell'inventario per prima (2026-10-17, richiesta utente), voci divise da un tratteggio.
	DashedSeparator.add_item(_rules_box, _build_inventory_interval_row())
	DashedSeparator.add_item(_rules_box, _build_order_repeats_row())
	DashedSeparator.add_item(_rules_box, row)
	DashedSeparator.add_item(_rules_box, fish_row)
	DashedSeparator.add_item(_rules_box, _build_workstation_food_rule_row())
	DashedSeparator.add_item(_rules_box, _build_fuel_rule_rows())
	if bool(_available_rules.get(RULE_TOOLKIT, true)):
		DashedSeparator.add_item(_rules_box, _build_toolkit_rule_rows())
	if bool(_available_rules.get(RULE_WATER, true)):
		DashedSeparator.add_item(_rules_box, _build_water_rule_rows())
	if bool(_available_rules.get(RULE_TRAPS, true)) and not _trap_rows.is_empty():
		DashedSeparator.add_item(_rules_box, _build_trap_rule_rows())
	if bool(_available_rules.get(RULE_BANQUET, true)):
		DashedSeparator.add_item(_rules_box, _build_banquet_rule_rows())
	if _excess_meat_state.size() == 3:
		var options: Array[Dictionary] = []
		options.assign(_excess_meat_state[2])
		_excess_meat_button.set_destination(bool(_excess_meat_state[0]), _excess_meat_state[1], options)
	if _excess_fish_state.size() == 3:
		var fish_options: Array[Dictionary] = []
		fish_options.assign(_excess_fish_state[2])
		_excess_fish_button.set_destination(bool(_excess_fish_state[0]), _excess_fish_state[1], fish_options)


# Apre e chiude lo strato delle regole: aperto, elenco velato e linguette attenuate e senza mouse (come gli strati
# modali di TaskAssignmentPanel).
func _on_rules_toggled(pressed: bool) -> void:
	_rules_open = pressed
	if _rules_toggle != null and _rules_toggle.button_pressed != pressed:
		_rules_toggle.set_pressed_no_signal(pressed)
	_rules_overlay.visible = pressed
	_rules_shade.visible = pressed
	if _tab_bar != null:
		_tab_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE if pressed else Control.MOUSE_FILTER_STOP
		_tab_bar.modulate = TaskAssignmentPanel.MODAL_DIM_MODULATE if pressed else Color(1, 1, 1, 1)
	if pressed:
		_fit_rules_overlay()
		# Di nuovo a disposizione assestata: le voci che vanno a capo hanno l'altezza vera solo con la larghezza vera.
		_fit_rules_overlay.call_deferred()


# Altezza dello strato: voci + margini del fondo, al massimo l'altezza della zona dell'elenco.
func _fit_rules_overlay() -> void:
	if _rules_overlay == null or _list_area == null or not _rules_overlay.visible:
		return
	var style := _rules_overlay.get_theme_stylebox("panel")
	var margins := style.get_minimum_size().y if style != null else 0.0
	var wanted := margins + _rules_box.get_combined_minimum_size().y
	var height := minf(wanted, _list_area.size.y)
	if not is_equal_approx(_rules_overlay.offset_top, -height):
		_rules_overlay.offset_top = -height


# Clic fuori da una casella del minimo o del massimo (2026-10-24, richiesta utente): le toglie il focus, e focus_exited
# conferma il numero come Invio. Senza, il focus restava lì cliccando su scritte, spazi vuoti o mappa, che non lo
# prendono. Il clic non viene consumato: arriva comunque a quello che c'è sotto.
func _input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed:
		return
	# Solo i clic veri: la rotella, per scorrere l'elenco mentre si scrive, lascia il focus dov'è.
	if click.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
		return
	var focused := get_viewport().gui_get_focus_owner() as LineEdit
	if focused == null or not focused.has_meta("level") or not is_ancestor_of(focused):
		return
	if not focused.get_global_rect().has_point(click.global_position):
		focused.release_focus()


# Esc con le regole aperte le chiude, prima che il tasto arrivi al resto del gioco.
func _unhandled_input(event: InputEvent) -> void:
	if _rules_overlay != null and _rules_overlay.visible and event.is_action_pressed("ui_cancel"):
		_on_rules_toggled(false)
		get_viewport().set_input_as_handled()


# Numeri e colori delle quantità e dei giorni di autonomia dagli ultimi dati ricevuti e dai livelli.
func _apply_quantities() -> void:
	for resource_name in _quantity_labels.keys():
		var quantity: int = int(_last_stock.get(resource_name, 0))
		var level: int = int(_min_levels.get(resource_name, 0))
		var max_level: int = int(_max_levels.get(resource_name, 0))
		var in_use: int = int(_last_in_use.get(resource_name, 0))
		var quantity_tooltip := ""
		if in_use > 0:
			var tooltip_key := "warehouse_quantity_in_use_towing_tooltip" if HumanIndividual.is_towing_resource(resource_name) \
				else "warehouse_quantity_in_use_tooltip"
			quantity_tooltip = TooltipText.wrap(tr(tooltip_key).format({"stored": quantity - in_use, "in_use": in_use}))
		# Crudo sulle postazioni (2026-11-08, richiesta utente): si somma al numero mostrato, le calorie e il gestore non lo vedono.
		var processing: int = int(_last_processing.get(resource_name, 0))
		if processing > 0:
			quantity_tooltip = TooltipText.wrap(tr("warehouse_quantity_processing_tooltip").format({"stored": quantity, "processing": processing}))
			quantity += processing
		for in_use_label in _in_use_labels.get(resource_name, []):
			(in_use_label as Label).text = "(%d)" % in_use if in_use > 0 else ""
			(in_use_label as Label).tooltip_text = quantity_tooltip if in_use > 0 else ""
			(in_use_label as Label).mouse_filter = Control.MOUSE_FILTER_PASS if in_use > 0 else Control.MOUSE_FILTER_IGNORE
		for label in _quantity_labels[resource_name]:
			label.text = str(quantity)
			# Divisione deposito / in uso solo quando qualcosa è in uso (2026-10-24).
			label.tooltip_text = quantity_tooltip
			label.mouse_filter = Control.MOUSE_FILTER_PASS if quantity_tooltip != "" else Control.MOUSE_FILTER_IGNORE
			label.modulate = Color(1, 1, 1, 1)
			if level > 0 and quantity < level:
				label.modulate = BELOW_LEVEL_COLOR
			elif max_level > 0 and quantity > max_level:
				label.modulate = ABOVE_MAX_COLOR
			elif quantity <= 0:
				label.modulate = ZERO_QUANTITY_COLOR
	if _food_days_label != null:
		_food_days_label.text = tr("warehouse_food_days_infinite") if _last_days < 0.0 else "%.1f" % _last_days
		var below := _min_food_days > 0 and _last_days >= 0.0 and _last_days < float(_min_food_days)
		_food_days_label.modulate = BELOW_LEVEL_COLOR if below else Color(1, 1, 1, 1)


# --- Campo del livello minimo: − [numero] + ---

# `on_change(value)` alla conferma di un valore nuovo (bottoni, Invio o uscita dal campo).
# `step` e `min_value` (2026-10-17, calorie dei banchetti: passi di 100, minimo 500); di base 1 e 0, come prima.
# `compact` (2026-10-18, righe delle risorse): [campo stretto][+ sopra, − sotto]; anche la rotella cambia il valore (±1,
# Shift ±10). `none_text`: testo del valore 0 ("—", o "∞" per il massimo).
# Statica dal 2026-11-07 (riusata dal pannello della Tettoia dell'acqua, BuildingInfoPanel: "Livello voluto").
static func build_level_field(
	initial: int, on_change: Callable, tooltip_key: String = "warehouse_min_level_tooltip", step: int = 1, min_value: int = 0,
	compact: bool = false, none_text: String = LEVEL_NONE_TEXT, max_value: int = LEVEL_MAX
) -> Control:
	# Niente più la riga "Rotella del mouse…" sotto il testo (2026-12-13, richiesta utente: come si cambia un numero è
	# intuitivo, il tooltip dice solo cosa vuol dire). La rotella funziona come prima.
	var tooltip := TranslationServer.translate(tooltip_key)
	var field := HBoxContainer.new()
	field.add_theme_constant_override("separation", 0)
	field.tooltip_text = TooltipText.wrap(tooltip)
	field.mouse_filter = Control.MOUSE_FILTER_PASS
	var edit := LineEdit.new()
	var minus := _level_button("−", tooltip)
	var plus := _level_button("+", tooltip)
	var compact_width := LEVEL_COMPACT_WIDE_EDIT_WIDTH if max_value >= 1000 and max_value < LEVEL_MAX else LEVEL_COMPACT_EDIT_WIDTH
	edit.custom_minimum_size = Vector2(compact_width if compact else LEVEL_EDIT_WIDTH, 0.0)
	edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	edit.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	edit.tooltip_text = TooltipText.wrap(tooltip)
	edit.context_menu_enabled = false
	edit.set_meta("level", initial)
	edit.set_meta("none_text", none_text)
	edit.text = _level_text(initial, none_text)
	var commit := func(value: int) -> void:
		var clamped := clampi(value, min_value, max_value)
		edit.text = _level_text(clamped, none_text)
		if clamped == int(edit.get_meta("level")):
			return
		edit.set_meta("level", clamped)
		on_change.call(clamped)
	minus.pressed.connect(func() -> void: commit.call(int(edit.get_meta("level")) - step))
	plus.pressed.connect(func() -> void: commit.call(int(edit.get_meta("level")) + step))
	edit.focus_entered.connect(func() -> void:
		if int(edit.get_meta("level")) <= 0:
			edit.text = ""
		edit.select_all.call_deferred()
	)
	edit.text_submitted.connect(func(text: String) -> void:
		commit.call(int(text) if text.strip_edges().is_valid_int() else 0)
		edit.release_focus()
	)
	edit.focus_exited.connect(func() -> void:
		commit.call(int(edit.text) if edit.text.strip_edges().is_valid_int() else 0)
	)
	if compact:
		edit.gui_input.connect(func(event: InputEvent) -> void:
			var wheel := event as InputEventMouseButton
			if wheel == null or not wheel.pressed:
				return
			var amount := step * (10 if wheel.shift_pressed else 1)
			if wheel.button_index == MOUSE_BUTTON_WHEEL_UP:
				commit.call(int(edit.get_meta("level")) + amount)
				edit.accept_event()
			elif wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				commit.call(int(edit.get_meta("level")) - amount)
				edit.accept_event()
		)
		_style_compact_edit(edit)
		field.add_theme_constant_override("separation", 1)
		field.custom_minimum_size.x = LEVEL_COMPACT_COLUMN_WIDTH
		field.alignment = BoxContainer.ALIGNMENT_CENTER
		field.add_child(edit)
		var buttons := VBoxContainer.new()
		buttons.add_theme_constant_override("separation", 0)
		buttons.alignment = BoxContainer.ALIGNMENT_CENTER
		for button in [plus, minus]:
			_style_compact_button(button)
			buttons.add_child(button)
		field.add_child(buttons)
		return field
	field.add_child(minus)
	field.add_child(edit)
	field.add_child(plus)
	return field


# Campo compatto: font piccolo, margini minimi, bordo sottile (più chiaro col fuoco).
static func _style_compact_edit(edit: LineEdit) -> void:
	edit.add_theme_font_size_override("font_size", LEVEL_COMPACT_FONT_SIZE)
	edit.add_theme_constant_override("minimum_character_width", 0)
	for state in ["normal", "focus", "read_only"]:
		var box := StyleBoxFlat.new()
		box.bg_color = LEVEL_COMPACT_BG
		box.border_color = LEVEL_COMPACT_BORDER_FOCUS if state == "focus" else LEVEL_COMPACT_BORDER
		box.set_border_width_all(1)
		box.set_corner_radius_all(2)
		box.content_margin_left = 1.0
		box.content_margin_right = 1.0
		box.content_margin_top = 1.0
		box.content_margin_bottom = 1.0
		edit.add_theme_stylebox_override(state, box)


# + e − compatti: senza sfondo né margini, solo il segno, uno sopra l'altro.
static func _style_compact_button(button: Button) -> void:
	button.custom_minimum_size = LEVEL_COMPACT_BUTTON_SIZE
	button.add_theme_font_size_override("font_size", LEVEL_COMPACT_BUTTON_FONT_SIZE)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())


static func _level_button(text: String, tooltip: String) -> Button:
	var button := Button.new()
	button.text = text
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(LEVEL_BUTTON_WIDTH, 0.0)
	button.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	button.tooltip_text = TooltipText.wrap(tooltip)
	return button


static func _level_text(level: int, none_text: String = LEVEL_NONE_TEXT) -> String:
	return none_text if level <= 0 else str(level)


func _on_resource_level_changed(resource_name: String, level: int) -> void:
	if level > 0:
		_min_levels[resource_name] = level
	else:
		_min_levels.erase(resource_name)
	_sync_level_edits(resource_name, level)
	min_level_changed.emit(resource_name, level)
	# Minimo sopra il massimo (2026-10-18): il massimo sale con lui.
	var max_level: int = int(_max_levels.get(resource_name, 0))
	if level > 0 and max_level > 0 and level > max_level:
		_set_max_level(resource_name, level)
	_apply_quantities()


# Campo del massimo cambiato (2026-10-18). Massimo sotto il minimo: il minimo scende con lui.
func _on_resource_max_changed(resource_name: String, level: int) -> void:
	_set_max_level(resource_name, level)
	var min_level: int = int(_min_levels.get(resource_name, 0))
	if level > 0 and min_level > level:
		_min_levels[resource_name] = level
		_sync_level_edits(resource_name, level)
		min_level_changed.emit(resource_name, level)
	_apply_quantities()


func _set_max_level(resource_name: String, level: int) -> void:
	if level > 0:
		_max_levels[resource_name] = level
	else:
		_max_levels.erase(resource_name)
	for edit in _max_edits.get(resource_name, []):
		if is_instance_valid(edit) and int(edit.get_meta("level")) != level:
			edit.set_meta("level", level)
			edit.text = _level_text(level, String(edit.get_meta("none_text", LEVEL_NONE_TEXT)))
	max_level_changed.emit(resource_name, level)


# Stesso livello su tutte le righe della risorsa (quella appena cambiata è già a posto).
func _sync_level_edits(resource_name: String, level: int) -> void:
	for edit in _level_edits.get(resource_name, []):
		if is_instance_valid(edit) and int(edit.get_meta("level")) != level:
			edit.set_meta("level", level)
			edit.text = _level_text(level, String(edit.get_meta("none_text", LEVEL_NONE_TEXT)))


func _on_food_days_level_changed(days: int) -> void:
	_min_food_days = days
	_apply_quantities()
	min_food_days_changed.emit(days)


# Etichetta della colonna della quantità: larghezza fissa, allineata a destra.
func _quantity_column_label() -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.custom_minimum_size = Vector2(QUANTITY_COLUMN_WIDTH, 0.0)
	label.clip_text = true
	return label


# Cella della colonna "Qtà": `quantity_label` più la colonna stretta della parte in prestito (`in_use_label`, oppure uno
# spazio vuoto della stessa larghezza, così righe, totale del cibo e intestazione restano allineati).
func _quantity_cell(quantity_label: Control, in_use_label: Label = null) -> HBoxContainer:
	var cell := HBoxContainer.new()
	cell.add_theme_constant_override("separation", QUANTITY_CELL_SEPARATION)
	cell.add_child(quantity_label)
	var tail: Control = in_use_label if in_use_label != null else Control.new()
	tail.custom_minimum_size.x = IN_USE_COLUMN_WIDTH
	tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(tail)
	return cell


func _in_use_column_label() -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", LIST_FONT_SIZE - 1)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.modulate = IN_USE_COLOR
	return label


# --- Linguette per categoria ---

func _build_tabs() -> void:
	_tab_bar = TabBar.new()
	_tab_bar.clip_tabs = false
	_tab_bar.add_theme_constant_override("h_separation", 0)
	add_child(_tab_bar)
	for category in TAB_ORDER:
		var tab_index := _tab_bar.tab_count
		_tab_bar.add_tab("", _category_icon_texture(int(category)))
		_tab_bar.set_tab_icon_max_width(tab_index, TAB_ICON_SIDE)
		_tab_bar.set_tab_tooltip(tab_index, _category_name(int(category)))
		_tab_bar.set_tab_metadata(tab_index, int(category))
	_tab_bar.current_tab = clampi(_tab_index_of(_last_category), 0, _tab_bar.tab_count - 1)
	_tab_bar.tab_changed.connect(func(tab: int) -> void:
		_last_category = int(_tab_bar.get_tab_metadata(tab))
		_show_selected_category()
	)
	# Le icone sono pronte solo dopo il fotogramma in cui i SubViewport le disegnano.
	_redraw_tabs_after_render.call_deferred()


func _tab_index_of(category: int) -> int:
	for tab_index in range(_tab_bar.tab_count):
		if int(_tab_bar.get_tab_metadata(tab_index)) == category:
			return tab_index
	return 0


func _redraw_tabs_after_render() -> void:
	await get_tree().process_frame
	if is_instance_valid(_tab_bar):
		_tab_bar.queue_redraw()


func _category_icon_texture(category: int) -> Texture2D:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(TAB_ICON_RENDER_SIDE, TAB_ICON_RENDER_SIDE)
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var icon := StockCategoryIcon.new()
	icon.category = category
	icon.position = Vector2.ZERO
	icon.size = Vector2(TAB_ICON_RENDER_SIDE, TAB_ICON_RENDER_SIDE)
	viewport.add_child(icon)
	add_child(viewport)
	return viewport.get_texture()


func _category_name(category: int) -> String:
	return tr("category_name_%s" % String(SecondaryResourceTypes.Category.keys()[category]).to_lower())


func _show_selected_category() -> void:
	for category in _category_boxes.keys():
		(_category_boxes[category] as Control).visible = int(category) == _last_category


# --- Elenco ---

# Risorse da mostrare, in ordine alfabetico: solo quelle ottenibili (2026-10-11, regola unica): ogni risorsa
# che dipende da una scoperta dichiara la sua idea in SecondaryResourceRules.required_idea_id e compare solo con l'idea
# completata (es. erbe medicinali con "plant_lore", fish_meat con la futura "fishing").
func _visible_resource_names() -> Array[String]:
	var names: Array[String] = []
	for resource_name in CaloricCalculator.list_secondary_resource_names():
		# Rifiuti (2026-10-18, detriti): mai in magazzino, nessuna riga.
		# Ricette di postazioni non ancora scoperte (2026-10-22): nessuna riga (ProductionService.is_recipe_known).
		# Acqua (2026-11-16, acqua come risorsa — passo 2): finché sta solo nelle tettoie si gestisce con la regola "Acqua per
		# tettoia", nessuna riga di livello.
		if resource_name == WaterJarService.WATER:
			continue
		# Granaglie domestiche (2026-12-05, richiesta utente): la riga solo a specie addomesticata, prima non si possono avere.
		var plant_species := DomesticPlantCalculator.species_of_domestic_resource(resource_name)
		if plant_species != "" and not _domesticated_species.has(plant_species):
			continue
		if not TerrainScatteredResourceService.is_resource_locked(resource_name) and not WasteDisposalService.is_waste_only(resource_name) \
				and ProductionService.is_recipe_known(resource_name, GameSettings.active_human_folk):
			names.append(resource_name)
	# In ordine alfabetico del nome mostrato, nella lingua scelta (2026-10-11, richiesta utente).
	names.sort_custom(func(a: String, b: String) -> bool:
		return IconRegistry.get_resource_display_name(a).naturalnocasecmp_to(IconRegistry.get_resource_display_name(b)) < 0
	)
	return names


func _rebuild_rows(names: Array[String]) -> void:
	for child in _list_box.get_children():
		_list_box.remove_child(child)
		child.queue_free()
	_category_boxes.clear()
	_quantity_labels.clear()
	_in_use_labels.clear()
	_level_edits.clear()
	_max_edits.clear()
	_food_summary_label = null
	_food_days_label = null
	_shown_names = names.duplicate()
	for category in SecondaryResourceTypes.Category.values():
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 3)
		_list_box.add_child(box)
		_category_boxes[int(category)] = box
		if category == SecondaryResourceTypes.Category.FOOD:
			# Riga del totale: testo (calorie), giorni di autonomia nella colonna della quantità, livello in giorni.
			var food_row := HBoxContainer.new()
			food_row.add_theme_constant_override("separation", 6)
			_food_summary_label = Label.new()
			_food_summary_label.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
			_food_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_food_summary_label.custom_minimum_size.x = 0.0
			_food_summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_food_summary_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			food_row.add_child(_food_summary_label)
			_food_days_label = _quantity_column_label()
			food_row.add_child(_quantity_cell(_food_days_label))
			# Giorni minimi (2026-10-18): campo compatto come le righe (+ e − impilati a destra), in fondo alla riga (colonna
			# "Max", così la scritta del totale ha più spazio) e alto quanto quelli delle righe, centrato.
			var days_field := build_level_field(
				_min_food_days, _on_food_days_level_changed, "warehouse_food_days_auto_tooltip", 1, 0, true
			)
			days_field.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			food_row.add_child(days_field)
			box.add_child(food_row)
			box.add_child(HSeparator.new())
		var category_names: Array[String] = []
		for resource_name in names:
			var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
			# La carne cruda (2026-10-11): solo in "Da cucinare o lavorare" del Cibo.
			if StockRequestService.DERIVED_LEVEL_RESOURCES.has(resource_name):
				continue
			if rules != null and rules.category == category:
				category_names.append(resource_name)
		var groups := _panel_groups(category_names)
		if groups.is_empty():
			box.add_child(_build_column_header())
			for resource_name in category_names:
				box.add_child(_build_row(resource_name))
		else:
			_add_grouped_rows(box, groups)
		if category == SecondaryResourceTypes.Category.FOOD:
			_add_food_ingredients_section(box, names)
	_show_selected_category()
	_apply_quantities()


# Gruppi delle righe (2026-11-09, richiesta utente — attrezzi raggruppati, SecondaryResourceRules.panel_group): in quest'ordine,
# poi eventuali gruppi non elencati in ordine alfabetico; le righe senza gruppo in fondo, senza riquadro.
# Granaglie (2026-12-05, richiesta utente): selvatiche, domestiche, lavorate.
const PANEL_GROUP_ORDER: Array[String] = ["hunting", "traps_fishing", "work", "transport", "containers",
	"wild_grains", "domestic_grains", "processed_grains"]


# Gruppo -> nomi (ordine alfabetico già dato da `names`), con "" per le righe senza gruppo. Vuoto se nessuna riga ha un
# gruppo: la linguetta resta un elenco semplice.
func _panel_groups(names: Array[String]) -> Dictionary:
	var groups: Dictionary = {}
	var any_group := false
	for resource_name in names:
		var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
		var group := rules.panel_group if rules != null else ""
		any_group = any_group or group != ""
		if not groups.has(group):
			groups[group] = [] as Array[String]
		(groups[group] as Array[String]).append(resource_name)
	return groups if any_group else {}


func _add_grouped_rows(box: VBoxContainer, groups: Dictionary) -> void:
	# Le righe nei riquadri rientrano di DashedGroupBox.SIDE_INSET a destra: l'intestazione pure, così le colonne combaciano.
	box.add_child(_build_column_header(true, DashedGroupBox.SIDE_INSET))
	var ordered: Array[String] = []
	for group in PANEL_GROUP_ORDER:
		if groups.has(group):
			ordered.append(group)
	var others: Array[String] = []
	for group in groups.keys():
		if String(group) != "" and not ordered.has(String(group)):
			others.append(String(group))
	others.sort()
	ordered.append_array(others)
	if groups.has(""):
		ordered.append("")
	for group in ordered:
		var group_box := DashedGroupBox.new(tr("warehouse_group_" + group) if group != "" else "")
		for resource_name in groups[group]:
			group_box.content.add_child(_build_row(resource_name))
		box.add_child(group_box)


# Intestazione delle colonne (2026-10-18): "Qtà", "Min", "Max" allineate ai campi delle righe. Senza with_levels (2026-10-31,
# sezione con solo carne e pesce crudi) "Min" e "Max" restano colonne vuote, così "Qtà" resta allineata. right_inset: spazio
# in fondo, per le righe dentro i riquadri dei gruppi.
func _build_column_header(with_levels: bool = true, right_inset: int = 0) -> Control:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	for column in [["warehouse_column_quantity", QUANTITY_COLUMN_WIDTH, HORIZONTAL_ALIGNMENT_RIGHT],
			["warehouse_column_min", LEVEL_COMPACT_COLUMN_WIDTH, HORIZONTAL_ALIGNMENT_CENTER],
			["warehouse_column_max", LEVEL_COMPACT_COLUMN_WIDTH, HORIZONTAL_ALIGNMENT_CENTER]]:
		var label := Label.new()
		label.text = tr(String(column[0])) if with_levels or String(column[0]) == "warehouse_column_quantity" else ""
		label.add_theme_font_size_override("font_size", LIST_FONT_SIZE - 1)
		label.custom_minimum_size = Vector2(float(column[1]), 0.0)
		label.horizontal_alignment = column[2]
		label.modulate = COLUMN_HEADER_COLOR
		if String(column[0]) == "warehouse_column_quantity":
			# Cosa vuol dire il numero tra parentesi (2026-12-03): spiegato qui, nella cella c'è la divisione.
			label.tooltip_text = TooltipText.wrap(tr("warehouse_column_quantity_tooltip"))
			label.mouse_filter = Control.MOUSE_FILTER_PASS
			header.add_child(_quantity_cell(label))
		else:
			header.add_child(label)
	if right_inset > 0:
		# Senza la separazione dell'HBox: lo spazio dopo "Max" è esattamente right_inset.
		var inset := Control.new()
		inset.custom_minimum_size.x = maxf(0.0, float(right_inset - 6))
		header.add_child(inset)
	return header


# Nome -> motivo per le righe con il livello spento (WarehouseManagerService.level_lock_reason).
var _shown_locks: Dictionary = {}


func _level_locks(names: Array[String]) -> Dictionary:
	var locks: Dictionary = {}
	for resource_name in names:
		var reason := WarehouseManagerService.level_lock_reason(GameSettings.active_world, GameSettings.active_human_folk, resource_name)
		if reason != "":
			locks[resource_name] = reason
	return locks


# Campo Min o Max spento: non si scrive, pulsanti spenti, più chiaro, motivo nel tooltip. Il valore salvato resta.
func _lock_level_field(field: Control, reason: String) -> void:
	field.modulate = Color(1, 1, 1, 0.45)
	field.tooltip_text = TooltipText.wrap(reason)
	var stack: Array[Node] = [field]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is LineEdit:
			(node as LineEdit).editable = false
			(node as LineEdit).focus_mode = Control.FOCUS_NONE
			(node as LineEdit).tooltip_text = TooltipText.wrap(reason)
		elif node is Button:
			(node as Button).disabled = true
			(node as Button).tooltip_text = TooltipText.wrap(reason)
		stack.append_array(node.get_children())


func _build_row(resource_name: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(_build_resource_chip(resource_name))
	var name_label := Label.new()
	name_label.text = IconRegistry.get_resource_display_name(resource_name)
	name_label.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# Nome intero nel tooltip solo quando è troncato coi puntini (2026-10-25, richiesta utente), ricontrollato a ogni
	# ridimensionamento della riga.
	name_label.mouse_filter = Control.MOUSE_FILTER_PASS
	name_label.resized.connect(func() -> void:
		var full_width := name_label.get_theme_font("font").get_string_size(
			name_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_label.get_theme_font_size("font_size")
		).x
		name_label.tooltip_text = TooltipText.wrap(name_label.text) if full_width > name_label.size.x else ""
	)
	row.add_child(name_label)
	var quantity_label := _quantity_column_label()
	var in_use_label := _in_use_column_label()
	row.add_child(_quantity_cell(quantity_label, in_use_label))
	if not _quantity_labels.has(resource_name):
		_quantity_labels[resource_name] = []
		_in_use_labels[resource_name] = []
	(_quantity_labels[resource_name] as Array).append(quantity_label)
	(_in_use_labels[resource_name] as Array).append(in_use_label)
	# Carne e pesce crudi (2026-10-31, richiesta utente): niente Min e Max, solo la quantità — si procurano per i prodotti che
	# li usano (StockRequestService.DERIVED_LEVEL_RESOURCES); spazi vuoti al posto dei campi, per le colonne.
	if StockRequestService.DERIVED_LEVEL_RESOURCES.has(resource_name):
		quantity_label.tooltip_text = TooltipText.wrap(tr("warehouse_raw_derived_tooltip"))
		quantity_label.mouse_filter = Control.MOUSE_FILTER_STOP
		for _column in range(2):
			var spacer := Control.new()
			spacer.custom_minimum_size.x = LEVEL_COMPACT_COLUMN_WIDTH
			row.add_child(spacer)
		return row
	var tooltip_key := "warehouse_min_level_auto_tooltip" if StockRequestService.source_kind_for(resource_name) != "" else "warehouse_min_level_tooltip"
	var on_change := func(level: int) -> void: _on_resource_level_changed(resource_name, level)
	var field := build_level_field(int(_min_levels.get(resource_name, 0)), on_change, tooltip_key, 1, 0, true)
	row.add_child(field)
	if not _level_edits.has(resource_name):
		_level_edits[resource_name] = []
	(_level_edits[resource_name] as Array).append(field.get_child(0))
	# Massimo (2026-10-18, Fossa dei rifiuti): secondo campo, stessa forma.
	var on_max_change := func(level: int) -> void: _on_resource_max_changed(resource_name, level)
	var max_field := build_level_field(
		int(_max_levels.get(resource_name, 0)), on_max_change, "warehouse_max_level_tooltip", 1, 0, true, LEVEL_INFINITE_TEXT
	)
	row.add_child(max_field)
	if not _max_edits.has(resource_name):
		_max_edits[resource_name] = []
	(_max_edits[resource_name] as Array).append(max_field.get_child(0))
	if _shown_locks.has(resource_name):
		_lock_level_field(field, String(_shown_locks[resource_name]))
		_lock_level_field(max_field, String(_shown_locks[resource_name]))
	return row


# "Da cucinare o lavorare" (2026-10-11, richiesta utente) in fondo al Cibo: le risorse visibili NON di categoria cibo che
# sono ingrediente di una ricetta di categoria cibo (oggi la carne cruda: carne cotta, essiccata, affumicata), con la
# stessa riga della loro linguetta (stessa quantità, stesso livello). Non contano nelle calorie: lo dice la scritta.
func _add_food_ingredients_section(box: VBoxContainer, names: Array[String]) -> void:
	var ingredients := _food_ingredient_names(names)
	if ingredients.is_empty():
		return
	box.add_child(HSeparator.new())
	var title := Label.new()
	title.text = tr("warehouse_food_ingredients_title")
	title.add_theme_font_size_override("font_size", SECTION_FONT_SIZE)
	box.add_child(title)
	var note := Label.new()
	note.text = tr("warehouse_food_ingredients_note")
	note.add_theme_font_size_override("font_size", LIST_FONT_SIZE - 1)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 0.0
	note.modulate = ZERO_QUANTITY_COLOR
	box.add_child(note)
	var with_levels := false
	for resource_name in ingredients:
		with_levels = with_levels or not StockRequestService.DERIVED_LEVEL_RESOURCES.has(resource_name)
	box.add_child(_build_column_header(with_levels))
	for resource_name in ingredients:
		box.add_child(_build_row(resource_name))


func _food_ingredient_names(names: Array[String]) -> Array[String]:
	var inputs: Dictionary = {}
	for recipe_name in CaloricCalculator.list_secondary_resource_names():
		var recipe_rules := CaloricCalculator.get_caloric_source_rules(recipe_name)
		if recipe_rules != null and recipe_rules.category == SecondaryResourceTypes.Category.FOOD:
			for input_name in recipe_rules.recipe_inputs.keys():
				inputs[String(input_name)] = true
	var result: Array[String] = []
	for resource_name in names:
		var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
		# Granaglie fuori (2026-12-09, richiesta utente: farine e semola stavano due volte): hanno già la loro linguetta.
		if inputs.has(resource_name) and rules != null and rules.category != SecondaryResourceTypes.Category.FOOD 				and rules.category != SecondaryResourceTypes.Category.GRAIN:
			result.append(resource_name)
	return result


# Icona della risorsa sul suo colore, come le righe del cassetto dell'Assegnazione (TaskAssignmentPanel._build_entry_icon,
# ramo "resource"); senza icona disegnata l'emoji o l'iniziale. Statica dal 2026-11-29 (riusata dalla finestra del mercato,
# MarketDialog).
func _build_resource_chip(resource_name: String) -> Control:
	return build_resource_chip(resource_name)


static func build_resource_chip(resource_name: String) -> Control:
	var chip := ColorRect.new()
	chip.color = IconRegistry.get_resource_color(resource_name)
	chip.custom_minimum_size = Vector2(LIST_ICON_SIDE, LIST_ICON_SIDE)
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var resource_icon: Control = IconRegistry.get_resource_icon_node(resource_name)
	if resource_icon == null:
		var initial := Label.new()
		var emoji := IconRegistry.get_resource_icon(resource_name)
		initial.text = emoji if emoji != "" else resource_name.substr(0, 1).to_upper()
		initial.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
		initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		resource_icon = initial
	resource_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	resource_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(resource_icon)
	return chip


# --- Barra di riempimento dei depositi (accanto al titolo del cassetto) ---

func _build_fill_bar() -> void:
	_fill_row = HBoxContainer.new()
	_fill_row.add_theme_constant_override("separation", 6)
	_fill_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fill_bar = PanelContainer.new()
	_fill_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fill_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_fill_bar.custom_minimum_size = Vector2(FILL_BAR_MIN_WIDTH, FILL_BAR_HEIGHT)
	_fill_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_fill_bar.clip_contents = true
	var style := StyleBoxFlat.new()
	style.bg_color = FILL_BAR_BG_COLOR
	style.border_color = FILL_BAR_BORDER_COLOR
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = 1
	style.content_margin_right = 1
	style.content_margin_top = 1
	style.content_margin_bottom = 1
	_fill_bar.add_theme_stylebox_override("panel", style)
	_fill_row.add_child(_fill_bar)
	# Riempimento e parte vuota divisi in proporzione alla percentuale (stretch ratio), come il carico di lavoro.
	var fill_box := HBoxContainer.new()
	fill_box.add_theme_constant_override("separation", 0)
	fill_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill_bar.add_child(fill_box)
	_fill = ColorRect.new()
	_fill.color = FILL_GREEN
	_fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill.visible = false
	fill_box.add_child(_fill)
	_fill_empty = Control.new()
	_fill_empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fill_empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill_box.add_child(_fill_empty)
	_fill_percent = Label.new()
	_fill_percent.add_theme_font_size_override("font_size", SECTION_FONT_SIZE)
	_fill_percent.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fill_percent.mouse_filter = Control.MOUSE_FILTER_STOP
	_fill_row.add_child(_fill_percent)
	_set_fill(0.0, 0.0)


# La barra va nella riga del titolo del cassetto che contiene questo pannello (SideDrawer.set_header_extra), che la
# libera insieme al contenuto.
func _mount_fill_bar() -> void:
	var node := get_parent()
	while node != null and not (node is SideDrawer):
		node = node.get_parent()
	if node != null and _fill_row != null:
		(node as SideDrawer).set_header_extra(_fill_row)


func _set_fill(used: float, capacity: float) -> void:
	if _fill_bar == null:
		return
	var percent: int = clampi(roundi(100.0 * used / capacity), 0, 100) if capacity > 0.0 else 0
	_fill_percent.text = "%d%%" % percent
	var tooltip := tr("warehouse_storage_fill_tooltip").format({"used": roundi(used), "capacity": roundi(capacity)})
	_fill_bar.tooltip_text = TooltipText.wrap(tooltip)
	_fill_percent.tooltip_text = TooltipText.wrap(tooltip)
	_fill.visible = percent > 0
	_fill_empty.visible = percent < 100
	_fill.size_flags_stretch_ratio = maxf(float(percent), 0.001)
	_fill_empty.size_flags_stretch_ratio = maxf(float(100 - percent), 0.001)
	_fill.color = FILL_RED if percent >= FILL_RED_FROM_PERCENT else FILL_GREEN
