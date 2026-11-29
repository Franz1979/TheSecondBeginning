class_name MarketDialog
extends Window

# Finestra del mercato (2026-11-29, richiesta utente — mercante, passo 2): si apre col clic su uno dei due mercanti
# fermi allo Spiazzo delle feste (GameScene._try_open_merchant_market).
#
# Disegno dell'utente: in cima la carovana (mercanti, schiavi, giorni alla partenza); sotto due colonne, a sinistra il
# Mercante e a destra il Villaggio, separate da una riga verticale; in fondo i pulsanti Commercia, Verifica più tardi e
# Lasciali andare.
#   - Villaggio: una riga per risorsa presente (VillageStockService.get_village_stock, contata sul momento: depositi, case,
#     prodotti finiti) con icona, nome, quantità disponibile e il campo − [N] + della quantità offerta (0..disponibile,
#     WarehousePanel.build_level_field). Ordine per categoria come le linguette delle scorte, poi per nome. Le quantità
#     offerte ripartono da zero a ogni apertura. In fondo il valore totale offerto (MerchantVisitService.trade_value, oggi 1
#     a unità: i valori veri dipenderanno da disponibilità e momento, da decidere).
#   - Mercante: per ora vuoto ("le merci arriveranno presto"), valore richiesto 0.
#   - Commercia: acceso solo quando l'offerta del villaggio bilancia quella del mercante (valore offerto >= valore
#     richiesto, richiesto > 0): oggi sempre spento. Verifica più tardi: chiude, la carovana resta. Lasciali andare:
#     emette caravan_dismissed (la carovana riparte subito) e chiude.
#
# Formato del pannello Statistiche (richiesta utente, StatisticsPanel): Window a dimensione FISSA della stessa altezza,
# margini 10, X nativa nascosta e inerte. Bloccante: GameScene collega visibility_changed a
# _on_blocking_dialog_visibility_changed (tempo e camera fermi). Costruita interamente via codice, nessun .tscn.

signal caravan_dismissed(party_id: int)

const DIALOG_SIZE := Vector2i(660, 880)
const CONTENT_MARGIN: int = 10
const COLUMN_SEPARATION: int = 8
const AVAILABLE_COLUMN_WIDTH: float = 48.0

var _party_id: int = -1
var _header_label: Label
var _merchant_title: Label
var _merchant_rows: VBoxContainer
var _merchant_total_label: Label
var _village_title: Label
var _village_rows: VBoxContainer
var _village_total_label: Label
var _trade_button: Button
var _later_button: Button
var _dismiss_button: Button
# Quantità offerte dal villaggio: nome risorsa -> int (solo > 0).
var _village_offer: Dictionary = {}
# Valore richiesto dalle merci del mercante scelte (oggi sempre 0: nessuna merce).
var _merchant_value: int = 0


func _init() -> void:
	visible = false
	exclusive = true
	transient = true
	unresizable = true
	size = DIALOG_SIZE


func _ready() -> void:
	var transparent := ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RGBA8))
	add_theme_icon_override("close", transparent)
	add_theme_icon_override("close_pressed", transparent)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, CONTENT_MARGIN)
	add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", COLUMN_SEPARATION)
	margin.add_child(box)

	_header_label = Label.new()
	_header_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_header_label)
	box.add_child(HSeparator.new())

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", COLUMN_SEPARATION)
	box.add_child(columns)
	var merchant_column := _build_column(columns)
	_merchant_title = merchant_column[0]
	_merchant_rows = merchant_column[1]
	_merchant_total_label = merchant_column[2]
	columns.add_child(VSeparator.new())
	var village_column := _build_column(columns)
	_village_title = village_column[0]
	_village_rows = village_column[1]
	_village_total_label = village_column[2]

	box.add_child(HSeparator.new())
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", COLUMN_SEPARATION)
	box.add_child(buttons)
	_trade_button = _build_button(buttons)
	_later_button = _build_button(buttons)
	_later_button.pressed.connect(hide)
	_dismiss_button = _build_button(buttons)
	_dismiss_button.pressed.connect(_on_dismiss_pressed)


# Colonna: titolo, elenco che scorre, totale in fondo. [titolo, contenitore delle righe, totale].
func _build_column(parent: Container) -> Array:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_stretch_ratio = 1.0
	parent.add_child(column)
	var title_label := Label.new()
	title_label.add_theme_font_size_override("font_size", WarehousePanel.SECTION_FONT_SIZE + 2)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title_label)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 4)
	scroll.add_child(rows)
	var total_label := Label.new()
	total_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(total_label)
	return [title_label, rows, total_label]


func _build_button(parent: Container) -> Button:
	var button := Button.new()
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(0, 32)
	parent.add_child(button)
	return button


# Apre la finestra per la carovana `party_id`. `village_stock`: nome risorsa -> quantità (VillageStockService).
func open_market(party_id: int, merchant_count: int, slave_count: int, days_left: int, village_stock: Dictionary) -> void:
	_party_id = party_id
	_village_offer.clear()
	_merchant_value = 0
	title = tr("market_dialog_title")
	_header_label.text = "%s     %s" % [
		tr("market_dialog_caravan").format({"merchants": merchant_count, "slaves": slave_count}),
		tr("market_dialog_days_left").format({"days": days_left}),
	]
	_merchant_title.text = tr("market_column_merchant")
	_village_title.text = tr("market_column_village")
	_trade_button.text = tr("market_trade")
	_later_button.text = tr("market_check_later")
	_dismiss_button.text = tr("market_let_them_go")
	_fill_merchant_rows()
	_fill_village_rows(village_stock)
	_refresh_totals()
	popup_centered(DIALOG_SIZE)


func _fill_merchant_rows() -> void:
	for child in _merchant_rows.get_children():
		child.queue_free()
	var empty := Label.new()
	empty.text = tr("market_dialog_no_goods")
	empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	empty.modulate = WarehousePanel.ZERO_QUANTITY_COLOR
	_merchant_rows.add_child(empty)


func _fill_village_rows(village_stock: Dictionary) -> void:
	for child in _village_rows.get_children():
		child.queue_free()
	var names: Array[String] = []
	for resource_name in village_stock:
		if int(village_stock[resource_name]) > 0:
			names.append(String(resource_name))
	names.sort_custom(_compare_resources)
	if names.is_empty():
		var empty := Label.new()
		empty.text = tr("market_village_empty")
		empty.modulate = WarehousePanel.ZERO_QUANTITY_COLOR
		_village_rows.add_child(empty)
		return
	for resource_name in names:
		_village_rows.add_child(_build_village_row(resource_name, int(village_stock[resource_name])))


# Per categoria nell'ordine delle linguette delle scorte (WarehousePanel.TAB_ORDER, le altre in fondo), poi per nome.
static func _compare_resources(a: String, b: String) -> bool:
	var rank_a := _category_rank(a)
	var rank_b := _category_rank(b)
	if rank_a != rank_b:
		return rank_a < rank_b
	return IconRegistry.get_resource_display_name(a).naturalnocasecmp_to(IconRegistry.get_resource_display_name(b)) < 0


static func _category_rank(resource_name: String) -> int:
	var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	if rules == null:
		return WarehousePanel.TAB_ORDER.size()
	var index := WarehousePanel.TAB_ORDER.find(rules.category)
	return index if index >= 0 else WarehousePanel.TAB_ORDER.size()


func _build_village_row(resource_name: String, available: int) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(WarehousePanel.build_resource_chip(resource_name))
	var name_label := Label.new()
	name_label.text = IconRegistry.get_resource_display_name(resource_name)
	name_label.add_theme_font_size_override("font_size", WarehousePanel.LIST_FONT_SIZE)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.tooltip_text = TooltipText.wrap(name_label.text)
	name_label.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(name_label)
	var available_label := Label.new()
	available_label.text = str(available)
	available_label.add_theme_font_size_override("font_size", WarehousePanel.LIST_FONT_SIZE)
	available_label.custom_minimum_size.x = AVAILABLE_COLUMN_WIDTH
	available_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	available_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(available_label)
	var on_change := func(quantity: int) -> void: _on_offer_changed(resource_name, quantity)
	row.add_child(WarehousePanel.build_level_field(0, on_change, "market_offer_tooltip", 1, 0, true, WarehousePanel.LEVEL_NONE_TEXT, available))
	return row


func _on_offer_changed(resource_name: String, quantity: int) -> void:
	if quantity > 0:
		_village_offer[resource_name] = quantity
	else:
		_village_offer.erase(resource_name)
	_refresh_totals()


func _refresh_totals() -> void:
	var village_value := 0
	for resource_name in _village_offer:
		village_value += int(_village_offer[resource_name]) * MerchantVisitService.trade_value(resource_name)
	_village_total_label.text = tr("market_value_offered").format({"value": village_value})
	_merchant_total_label.text = tr("market_value_asked").format({"value": _merchant_value})
	var balanced := _merchant_value > 0 and village_value >= _merchant_value
	_trade_button.disabled = not balanced
	_trade_button.tooltip_text = "" if balanced else TooltipText.wrap(tr("market_trade_unbalanced_tooltip"))


func _on_dismiss_pressed() -> void:
	var party_id := _party_id
	hide()
	caravan_dismissed.emit(party_id)
