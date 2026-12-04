class_name MarketDialog
extends Window

# Finestra del mercato (2026-11-29, richiesta utente — mercante, passo 2): si apre col clic su uno dei due mercanti
# fermi allo Spiazzo delle feste (GameScene._try_open_merchant_market).
#
# Disegno dell'utente: in cima la carovana (mercanti, schiavi, giorni alla partenza); sotto due colonne, a sinistra il
# Mercante e a destra il Villaggio, separate da una riga verticale; in fondo i pulsanti Commercia, Decidi dopo e
# Lasciali andare.
#   - Villaggio: una riga per risorsa presente (VillageStockService.get_village_stock, contata sul momento: depositi, case,
#     prodotti finiti) con icona, nome, quantità disponibile e il campo − [N] + della quantità offerta (0..disponibile,
#     WarehousePanel.build_level_field). Ordine per categoria come le linguette delle scorte, poi per nome. Le quantità
#     offerte ripartono da zero a ogni apertura. In fondo il valore totale offerto (MerchantVisitService.trade_value: prezzo base
#     del .tres, poi le correzioni del momento): numero a destra della bilancia.
#   - Mercante: le merci della carovana (VisitorParty.goods, MerchantVisitService.roll_goods), stesse righe del villaggio
#     col campo − [N] + della quantità voluta; in fondo lo spazio libero della carovana (MerchantVisitService.FREE_SPACE +
#     spazio delle merci comprate − spazio delle merci offerte, rosso se sotto zero).
#   - Sotto le colonne la bilancia (2026-11-29, richiesta utente, al posto delle scritte "Valore offerto/richiesto"): a
#     sinistra il valore chiesto dal mercante, a destra quello offerto dal villaggio, solo i numeri; in mezzo una barra che
#     pende dalla parte che vale di più (BalanceBar), verde quando l'offerta basta.
#   - Il villaggio non può offrire ciò che il mercante porta già, né liquidi (MerchantVisitService.accepts).
#   - Commercia: acceso solo quando l'offerta del villaggio bilancia quella del mercante (valore offerto >= valore
#     richiesto, richiesto > 0) e la carovana ha posto per tutto (spazio libero >= 0). Lo scambio vero (chi porta cosa e dove) è il passo successivo: per ora non fa nulla.
#     Decidi dopo: chiude, la carovana resta. Lasciali andare: emette caravan_dismissed (la carovana riparte subito) e
#     chiude.
#
# Formato del pannello Statistiche (richiesta utente, StatisticsPanel): Window a dimensione FISSA della stessa altezza,
# margini 10, X nativa nascosta e inerte. Bloccante: GameScene collega visibility_changed a
# _on_blocking_dialog_visibility_changed (tempo e camera fermi). Costruita interamente via codice, nessun .tscn.

signal caravan_dismissed(party_id: int)
# Commercia (2026-11-29, passo A): accordo preso, quantità scelte (nome -> int). MerchantVisitService.agree_trade.
signal trade_agreed(party_id: int, wanted: Dictionary, offered: Dictionary)

const DIALOG_SIZE := Vector2i(660, 880)
const CONTENT_MARGIN: int = 10
const COLUMN_SEPARATION: int = 8
const AVAILABLE_COLUMN_WIDTH: float = 48.0
# Colonna del prezzo per unità (2026-11-29, richiesta utente — correzioni 1 e 2, MerchantVisitService.market_pricing):
# ocra il prezzo normale, verde se i mercanti cercano la merce, grigio se non la vogliono; perché nel suggerimento.
const PRICE_COLUMN_WIDTH: float = 44.0
const PRICE_COLOR := Color(0.92, 0.8, 0.5, 1.0)
const PRICE_WANTED_COLOR := Color(0.45, 0.85, 0.4, 1.0)
const PRICE_UNWANTED_COLOR := Color(0.6, 0.6, 0.6, 1.0)
const OVER_SPACE_COLOR := Color(1.0, 0.45, 0.4, 1.0)
const BALANCE_BAR_HEIGHT: float = 18.0
const BALANCE_VALUE_WIDTH: float = 56.0
const BALANCE_VALUE_FONT_SIZE: int = 18


# Bilancia dello scambio: binario con la tacca al centro; dal centro una barra verso la parte che vale di più, lunga quanto
# lo squilibrio ((offerto − chiesto) / il maggiore dei due, −1..1). Verde se l'offerta basta (e c'è qualcosa da prendere),
# ocra se manca ancora qualcosa.
class BalanceBar extends Control:
	const TRACK_COLOR := Color(0.18, 0.18, 0.2, 1.0)
	const CENTER_COLOR := Color(0.85, 0.85, 0.85, 1.0)
	const SHORT_COLOR := Color(0.85, 0.55, 0.25, 1.0)
	const ENOUGH_COLOR := Color(0.45, 0.75, 0.35, 1.0)
	var tilt: float = 0.0
	var enough: bool = false

	func set_values(asked: int, offered: int) -> void:
		var larger := maxi(asked, offered)
		tilt = 0.0 if larger <= 0 else clampf(float(offered - asked) / float(larger), -1.0, 1.0)
		enough = asked > 0 and offered >= asked
		queue_redraw()

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		draw_rect(rect, TRACK_COLOR)
		var center_x := size.x * 0.5
		var end_x := center_x + tilt * center_x
		var fill_color := ENOUGH_COLOR if enough else SHORT_COLOR
		if absf(end_x - center_x) >= 1.0:
			draw_rect(Rect2(minf(center_x, end_x), 2.0, absf(end_x - center_x), size.y - 4.0), fill_color)
		var marker_x := clampf(end_x, 2.0, size.x - 2.0)
		draw_rect(Rect2(marker_x - 2.0, 0.0, 4.0, size.y), fill_color if tilt != 0.0 or enough else CENTER_COLOR)
		draw_line(Vector2(center_x, 0.0), Vector2(center_x, size.y), CENTER_COLOR, 1.0)

var _party_id: int = -1
var _header_label: Label
var _merchant_title: Label
var _merchant_rows: VBoxContainer
var _merchant_total_label: Label
var _merchant_space_label: Label
var _village_title: Label
var _village_rows: VBoxContainer
var _village_total_label: Label
var _asked_value_label: Label
var _offered_value_label: Label
var _balance_bar: BalanceBar
var _trade_button: Button
var _later_button: Button
var _dismiss_button: Button
# Quantità offerte dal villaggio: nome risorsa -> int (solo > 0).
var _village_offer: Dictionary = {}
# Quantità volute dalle merci del mercante: nome risorsa -> int (solo > 0).
var _merchant_wanted: Dictionary = {}
# Accordo già preso con questa carovana (2026-11-29): finestra in sola lettura, niente secondo accordo.
var _deal_open: bool = false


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
	_merchant_space_label = Label.new()
	_merchant_space_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	merchant_column[3].add_child(_merchant_space_label)
	columns.add_child(VSeparator.new())
	var village_column := _build_column(columns)
	_village_title = village_column[0]
	_village_rows = village_column[1]
	_village_total_label = village_column[2]
	_merchant_total_label.visible = false
	_village_total_label.visible = false

	var balance_row := HBoxContainer.new()
	balance_row.add_theme_constant_override("separation", COLUMN_SEPARATION)
	box.add_child(balance_row)
	_asked_value_label = _build_balance_value(balance_row, HORIZONTAL_ALIGNMENT_RIGHT)
	_balance_bar = BalanceBar.new()
	_balance_bar.custom_minimum_size = Vector2(0, BALANCE_BAR_HEIGHT)
	_balance_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_balance_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	balance_row.add_child(_balance_bar)
	_offered_value_label = _build_balance_value(balance_row, HORIZONTAL_ALIGNMENT_LEFT)

	box.add_child(HSeparator.new())
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", COLUMN_SEPARATION)
	box.add_child(buttons)
	_trade_button = _build_button(buttons)
	_trade_button.pressed.connect(_on_trade_pressed)
	_later_button = _build_button(buttons)
	_later_button.pressed.connect(hide)
	_dismiss_button = _build_button(buttons)
	_dismiss_button.pressed.connect(_on_dismiss_pressed)


# Colonna: titolo, elenco che scorre, totale in fondo. [titolo, contenitore delle righe, totale, colonna].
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
	return [title_label, rows, total_label, column]


func _build_balance_value(parent: Container, alignment: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.custom_minimum_size.x = BALANCE_VALUE_WIDTH
	label.horizontal_alignment = alignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", BALANCE_VALUE_FONT_SIZE)
	parent.add_child(label)
	return label


func _build_button(parent: Container) -> Button:
	var button := Button.new()
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(0, 32)
	parent.add_child(button)
	return button


# Apre la finestra per la carovana `party_id`. `merchant_goods` e `village_stock`: nome risorsa -> quantità (le merci della
# carovana e VillageStockService).
# `deal` (VisitorParty.deal) non vuoto = accordo già preso: le colonne mostrano solo le sue quantità, senza campi, e
# Commercia resta spento; `deal_status` è la riga del suo stato (MerchantVisitService.deal_status_text).
# Nome della riga dei suggerimenti del mercante (MerchantVisitService.thoughts_label), passato da open_market.
var _thoughts_label: String = ""
# Prezzi passati da open_market (MerchantVisitService.market_pricing).
var _pricing: Dictionary = {}


func open_market(
	party_id: int, merchant_count: int, slave_count: int, days_left: int, merchant_goods: Dictionary, village_stock: Dictionary,
	deal: Dictionary = {}, deal_status: String = "", thoughts_label: String = "", pricing: Dictionary = {}
) -> void:
	_party_id = party_id
	_thoughts_label = thoughts_label
	_pricing = pricing
	_village_offer.clear()
	_merchant_wanted.clear()
	_deal_open = not deal.is_empty()
	title = tr("market_dialog_title")
	_header_label.text = "%s     %s" % [
		tr("market_dialog_caravan").format({"merchants": merchant_count, "slaves": slave_count}),
		tr("market_dialog_days_left").format({"days": days_left}),
	]
	if _deal_open and deal_status != "":
		_header_label.text += "\n" + deal_status
	_merchant_title.text = tr("market_column_merchant")
	_village_title.text = tr("market_column_village")
	_trade_button.text = tr("market_trade")
	# Accordo preso (2026-11-29, richiesta utente): la finestra è solo da leggere, resta un solo "Chiudi".
	_later_button.text = tr("market_close") if _deal_open else tr("market_check_later")
	_dismiss_button.text = tr("market_let_them_go")
	_trade_button.visible = not _deal_open
	_dismiss_button.visible = not _deal_open
	_fill_rows(_merchant_rows, merchant_goods, _merchant_wanted, "market_merchant_empty", "market_want_tooltip",
		MerchantVisitService.PRICING_MERCHANT)
	if _deal_open:
		_merchant_wanted = (deal.get(MerchantVisitService.DEAL_WANTED, {}) as Dictionary).duplicate()
		_village_offer = (deal.get(MerchantVisitService.DEAL_OFFERED, {}) as Dictionary).duplicate()
		_fill_fixed_rows(_merchant_rows, _merchant_wanted, MerchantVisitService.PRICING_MERCHANT)
		_fill_fixed_rows(_village_rows, _village_offer, MerchantVisitService.PRICING_VILLAGE,
			deal.get(MerchantVisitService.DEAL_DELIVERED, {}))
		_refresh_totals()
		popup_centered(DIALOG_SIZE)
		return
	var offerable: Dictionary = {}
	for resource_name in village_stock:
		if not merchant_goods.has(resource_name) and MerchantVisitService.accepts(String(resource_name)):
			offerable[resource_name] = village_stock[resource_name]
	_fill_rows(_village_rows, offerable, _village_offer, "market_village_empty", "market_offer_tooltip",
		MerchantVisitService.PRICING_VILLAGE)
	_refresh_totals()
	popup_centered(DIALOG_SIZE)


# Righe di una colonna: una per risorsa con quantità > 0 in `stock`; i campi scrivono in `chosen` (nome -> quantità).
func _fill_rows(rows: VBoxContainer, stock: Dictionary, chosen: Dictionary, empty_key: String, tooltip_key: String, side: String) -> void:
	for child in rows.get_children():
		child.queue_free()
	var names: Array[String] = []
	for resource_name in stock:
		if int(stock[resource_name]) > 0:
			names.append(String(resource_name))
	names.sort_custom(_compare_resources)
	if names.is_empty():
		var empty := Label.new()
		empty.text = tr(empty_key)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.modulate = WarehousePanel.ZERO_QUANTITY_COLOR
		rows.add_child(empty)
		return
	var first_row: HBoxContainer = null
	for resource_name in names:
		var row := _build_row(resource_name, int(stock[resource_name]), chosen, tooltip_key, side) as HBoxContainer
		rows.add_child(row)
		if first_row == null:
			first_row = row
	# Intestazione sopra le colonne (2026-12-02): il campo della quantità scelta in fondo alla riga non ha titolo, solo
	# il suo spazio.
	_add_header_row(rows, first_row.get_child(first_row.get_child_count() - 1).get_combined_minimum_size().x)


# Intestazione "Quantità" / "Prezzo" sopra le colonne delle righe (2026-12-02, richiesta utente), larghe come le loro;
# `field_width` > 0 = spazio vuoto per il campo in fondo alle righe della trattativa.
func _add_header_row(rows: VBoxContainer, field_width: float = 0.0) -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	var filler := Control.new()
	filler.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(filler)
	for cell in [["market_column_quantity", AVAILABLE_COLUMN_WIDTH], ["market_column_price", PRICE_COLUMN_WIDTH]]:
		var label := Label.new()
		label.text = tr(String(cell[0]))
		label.add_theme_font_size_override("font_size", WarehousePanel.LIST_FONT_SIZE - 1)
		label.custom_minimum_size.x = float(cell[1])
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		label.modulate = WarehousePanel.ZERO_QUANTITY_COLOR
		header.add_child(label)
	if field_width > 0.0:
		var spacer := Control.new()
		spacer.custom_minimum_size.x = field_width
		header.add_child(spacer)
	rows.add_child(header)
	rows.move_child(header, 0)


# Righe senza campo (accordo già preso): icona, nome, quantità concordata e prezzo per unità. `delivered` (dalla parte
# del villaggio, VisitorParty.deal[DEAL_DELIVERED]): la quantità diventa "consegnati/concordati" (2026-12-02).
func _fill_fixed_rows(rows: VBoxContainer, entries: Dictionary, side: String, delivered: Variant = null) -> void:
	for child in rows.get_children():
		child.queue_free()
	var names: Array[String] = []
	for resource_name in entries:
		names.append(String(resource_name))
	names.sort_custom(_compare_resources)
	if not names.is_empty():
		_add_header_row(rows)
	for resource_name in names:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.add_child(_row_chip(resource_name))
		var name_label := Label.new()
		name_label.text = _row_name(resource_name)
		name_label.add_theme_font_size_override("font_size", WarehousePanel.LIST_FONT_SIZE)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.clip_text = true
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(name_label)
		var quantity_label := Label.new()
		if delivered is Dictionary:
			quantity_label.text = "%d/%d" % [int((delivered as Dictionary).get(resource_name, 0)), int(entries[resource_name])]
		else:
			quantity_label.text = str(int(entries[resource_name]))
		quantity_label.add_theme_font_size_override("font_size", WarehousePanel.LIST_FONT_SIZE)
		quantity_label.custom_minimum_size.x = AVAILABLE_COLUMN_WIDTH
		quantity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		quantity_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(quantity_label)
		row.add_child(_build_price_label(resource_name, side))
		rows.add_child(row)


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


func _build_row(resource_name: String, available: int, chosen: Dictionary, tooltip_key: String, side: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(_row_chip(resource_name))
	var name_label := Label.new()
	name_label.text = _row_name(resource_name)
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
	row.add_child(_build_price_label(resource_name, side))
	var on_change := func(quantity: int) -> void: _on_quantity_changed(chosen, resource_name, quantity)
	row.add_child(WarehousePanel.build_level_field(0, on_change, tooltip_key, 1, 0, true, WarehousePanel.LEVEL_NONE_TEXT, available))
	return row


# Icona e nome di una riga: la riga dei suggerimenti del mercante (MerchantVisitService.THOUGHTS_KEY) ha la lampadina e
# il nome dell'idea (_thoughts_label), quella dell'animale (MerchantVisitService.is_animal_key) la zampa e specie e sesso,
# le altre la risorsa.
func _row_chip(resource_name: String) -> Control:
	var is_animal := MerchantVisitService.is_animal_key(resource_name)
	if resource_name != MerchantVisitService.THOUGHTS_KEY and not is_animal:
		return WarehousePanel.build_resource_chip(resource_name)
	var chip := Label.new()
	chip.text = MerchantVisitService.ANIMAL_ICON if is_animal else MerchantVisitService.THOUGHT_ICON
	chip.add_theme_font_size_override("font_size", WarehousePanel.LIST_FONT_SIZE)
	chip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return chip


func _row_name(resource_name: String) -> String:
	if resource_name == MerchantVisitService.THOUGHTS_KEY:
		return _thoughts_label
	if MerchantVisitService.is_animal_key(resource_name):
		return MerchantVisitService.animal_label(resource_name)
	return IconRegistry.get_resource_display_name(resource_name)


func _on_quantity_changed(chosen: Dictionary, resource_name: String, quantity: int) -> void:
	if quantity > 0:
		chosen[resource_name] = quantity
	else:
		chosen.erase(resource_name)
	_refresh_totals()


static func _space_of(chosen: Dictionary) -> float:
	var space := 0.0
	for resource_name in chosen:
		space += float(chosen[resource_name]) * MerchantVisitService.unit_space(resource_name)
	return space


# Prezzo per unità di `resource_name` dalla parte `side` (MerchantVisitService.PRICING_MERCHANT/PRICING_VILLAGE).
func _price(resource_name: String, side: String) -> int:
	var prices: Dictionary = _pricing.get(side, {})
	if prices.has(resource_name):
		return int(prices[resource_name])
	return MerchantVisitService.trade_value(resource_name)


func _build_price_label(resource_name: String, side: String) -> Label:
	var label := Label.new()
	label.text = str(_price(resource_name, side))
	label.add_theme_font_size_override("font_size", WarehousePanel.LIST_FONT_SIZE)
	label.custom_minimum_size.x = PRICE_COLUMN_WIDTH
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	var color := PRICE_COLOR
	var tooltip := ""
	var percent := roundi(MerchantVisitService.MERCHANT_SELL_MARKUP * 100.0)
	if resource_name == MerchantVisitService.THOUGHTS_KEY:
		tooltip = tr("market_price_fixed_tooltip")
	elif side == MerchantVisitService.PRICING_MERCHANT:
		tooltip = tr("market_price_merchant_tooltip").format({"percent": percent})
	elif (_pricing.get(MerchantVisitService.PRICING_WANTED, []) as Array).has(resource_name):
		color = PRICE_WANTED_COLOR
		tooltip = tr("market_price_wanted_tooltip").format({"factor": _factor_text(MerchantVisitService.WANTED_FACTOR)})
	elif (_pricing.get(MerchantVisitService.PRICING_UNWANTED, []) as Array).has(resource_name):
		color = PRICE_UNWANTED_COLOR
		tooltip = tr("market_price_unwanted_tooltip").format({"factor": _factor_text(MerchantVisitService.UNWANTED_FACTOR)})
	else:
		tooltip = tr("market_price_village_tooltip").format({"percent": roundi(MerchantVisitService.MERCHANT_BUY_DISCOUNT * 100.0)})
	label.modulate = color
	label.tooltip_text = TooltipText.wrap(tooltip)
	return label


# 1.5 -> "1,5" (il separatore lo decide la traduzione market_price_factor).
func _factor_text(factor: float) -> String:
	return tr("market_price_factor").format({"whole": int(factor), "tenths": roundi((factor - floorf(factor)) * 10.0)})


func _value_of(chosen: Dictionary, side: String) -> int:
	var value := 0
	for resource_name in chosen:
		value += int(chosen[resource_name]) * _price(String(resource_name), side)
	return value


func _refresh_totals() -> void:
	var village_value := _value_of(_village_offer, MerchantVisitService.PRICING_VILLAGE)
	var merchant_value := _value_of(_merchant_wanted, MerchantVisitService.PRICING_MERCHANT)
	_asked_value_label.text = str(merchant_value)
	_offered_value_label.text = str(village_value)
	_balance_bar.set_values(merchant_value, village_value)
	var free_space := MerchantVisitService.FREE_SPACE + _space_of(_merchant_wanted) - _space_of(_village_offer)
	_merchant_space_label.text = tr("market_free_space").format({"space": roundi(free_space)})
	_merchant_space_label.modulate = OVER_SPACE_COLOR if free_space < 0.0 else Color.WHITE
	var balanced := merchant_value > 0 and village_value >= merchant_value
	var fits := free_space >= 0.0
	_trade_button.disabled = _deal_open or not (balanced and fits)
	if _deal_open:
		_trade_button.tooltip_text = TooltipText.wrap(tr("market_deal_open_tooltip"))
	elif not balanced:
		_trade_button.tooltip_text = TooltipText.wrap(tr("market_trade_unbalanced_tooltip"))
	elif not fits:
		_trade_button.tooltip_text = TooltipText.wrap(tr("market_trade_no_space_tooltip"))
	else:
		_trade_button.tooltip_text = ""


func _on_trade_pressed() -> void:
	if _deal_open or _trade_button.disabled:
		return
	var party_id := _party_id
	var wanted := _merchant_wanted.duplicate()
	var offered := _village_offer.duplicate()
	hide()
	trade_agreed.emit(party_id, wanted, offered)


func _on_dismiss_pressed() -> void:
	var party_id := _party_id
	hide()
	caravan_dismissed.emit(party_id)
