class_name BandOfferDialog
extends Window

# Finestra dell'offerta del capo alla banda (2026-12-12, richiesta utente — Contrattiamo, passo C2; BandBargainService).
# A sinistra cosa chiedono, a destra cosa offre il capo: parte uguale alla richiesta (fin dove arrivano le scorte), ogni
# riga con − e + (Maiuscolo: di 10 in 10), sotto un elenco per aggiungere altra merce delle scorte che interessa a una
# banda. In fondo il valore offerto su quello chiesto e la probabilità che accettino, rifatti a ogni modifica.
# "Fai l'offerta" emette offer_made; Annulla emette cancelled (GameScene riapre la finestra della banda).
# Stesso formato delle altre finestre di gioco: costruita via codice, X nativa nascosta, bloccante.

signal offer_made(party_id: int, offer: Dictionary)
signal cancelled(party_id: int)

const DIALOG_WIDTH: int = 620
const DIALOG_HEIGHT: int = 460
const CONTENT_MARGIN: int = 12
const BUTTON_HEIGHT: int = 32
const ICON_SIZE := Vector2(22, 18)
const STEP_BIG: int = 10

var _party_id: int = -1
var _demand: Dictionary = {}
var _stock: Dictionary = {}
var _ctx: Dictionary = {}
var _offer: Dictionary = {}
var _chosen := false

var _intro: Label
var _demand_box: VBoxContainer
var _offer_box: VBoxContainer
var _add_picker: OptionButton
var _value_label: Label
var _chance_label: Label
var _offer_button: Button


func _init() -> void:
	visible = false
	exclusive = true
	transient = true
	unresizable = true
	size = Vector2i(DIALOG_WIDTH, DIALOG_HEIGHT)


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
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)

	_intro = Label.new()
	_intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_intro.custom_minimum_size = Vector2(DIALOG_WIDTH - 2 * CONTENT_MARGIN, 0)
	box.add_child(_intro)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 16)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(columns)
	columns.add_child(_column("band_offer_they_ask", true))
	columns.add_child(VSeparator.new())
	columns.add_child(_column("band_offer_we_offer", false))

	_add_picker = OptionButton.new()
	_add_picker.item_selected.connect(_on_add_selected)
	box.add_child(_add_picker)

	box.add_child(HSeparator.new())
	_value_label = Label.new()
	box.add_child(_value_label)
	_chance_label = Label.new()
	_chance_label.add_theme_font_size_override("font_size", 18)
	box.add_child(_chance_label)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	box.add_child(buttons)
	_offer_button = Button.new()
	_offer_button.text = tr("band_offer_make")
	_offer_button.tooltip_text = TooltipText.wrap(tr("band_offer_make_tooltip"))
	_offer_button.custom_minimum_size = Vector2(0, BUTTON_HEIGHT)
	_offer_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_offer_button.pressed.connect(_on_offer_pressed)
	buttons.add_child(_offer_button)
	var cancel := Button.new()
	cancel.text = tr("band_offer_cancel")
	cancel.custom_minimum_size = Vector2(0, BUTTON_HEIGHT)
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(hide)
	buttons.add_child(cancel)
	visibility_changed.connect(_on_visibility_changed)


func _column(title_key: String, is_demand: bool) -> Control:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var heading := Label.new()
	heading.text = tr(title_key)
	heading.add_theme_font_size_override("font_size", 16)
	column.add_child(heading)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 4)
	scroll.add_child(rows)
	if is_demand:
		_demand_box = rows
	else:
		_offer_box = rows
	return column


# `demand` cosa chiedono, `stock` scorte del villaggio (nome -> quantità), `ctx` BandBargainService.context.
func open_offer(party_id: int, demand: Dictionary, stock: Dictionary, ctx: Dictionary) -> void:
	_party_id = party_id
	_demand = demand.duplicate()
	_stock = stock.duplicate()
	_ctx = ctx.duplicate()
	_chosen = false
	_offer.clear()
	for resource_name in _demand:
		var units := mini(int(_demand[resource_name]), int(_stock.get(resource_name, 0)))
		if units > 0:
			_offer[resource_name] = units
	title = tr("band_offer_title")
	_intro.text = tr("band_offer_intro").format({"name": String(_ctx.get(BandBargainService.CTX_CHIEF_NAME, ""))})
	_fill_demand()
	_refresh()
	popup_centered(Vector2i(DIALOG_WIDTH, DIALOG_HEIGHT))


func _fill_demand() -> void:
	_clear(_demand_box)
	var hunger := int(_ctx.get(BandBargainService.CTX_HUNGER, VisitorTypes.BandHunger.HUNGRY))
	for resource_name in _sorted(_demand.keys()):
		var row := _resource_row(resource_name, int(_demand[resource_name]), hunger)
		_demand_box.add_child(row)


func _refresh() -> void:
	_clear(_offer_box)
	var hunger := int(_ctx.get(BandBargainService.CTX_HUNGER, VisitorTypes.BandHunger.HUNGRY))
	if _offer.is_empty():
		var none := Label.new()
		none.text = tr("band_offer_nothing")
		_offer_box.add_child(none)
	for resource_name in _sorted(_offer.keys()):
		var row := _resource_row(resource_name, int(_offer[resource_name]), hunger)
		var minus := Button.new()
		minus.text = "−"
		minus.custom_minimum_size = Vector2(28, 0)
		minus.pressed.connect(_change.bind(resource_name, -1))
		var plus := Button.new()
		plus.text = "+"
		plus.custom_minimum_size = Vector2(28, 0)
		plus.disabled = int(_offer[resource_name]) >= int(_stock.get(resource_name, 0))
		plus.pressed.connect(_change.bind(resource_name, 1))
		row.add_child(minus)
		row.add_child(plus)
		_offer_box.add_child(row)
	# Elenco per aggiungere: merce delle scorte che interessa a una banda e non è già nell'offerta.
	_add_picker.clear()
	_add_picker.add_item(tr("band_offer_add"))
	_add_picker.set_item_metadata(0, "")
	for resource_name in _sorted(_stock.keys()):
		if _offer.has(resource_name) or int(_stock[resource_name]) <= 0 or not BandBargainService.offerable(resource_name):
			continue
		_add_picker.add_item("%s (%d)" % [IconRegistry.get_resource_display_name(resource_name), int(_stock[resource_name])])
		_add_picker.set_item_metadata(_add_picker.item_count - 1, resource_name)
	_add_picker.select(0)
	_add_picker.disabled = _add_picker.item_count <= 1
	# Valore e probabilità.
	var wanted := BandBargainService.demand_value(_demand)
	var offered := BandBargainService.offer_value(_offer, hunger)
	_value_label.text = tr("band_offer_value").format({"offered": "%.0f" % offered, "wanted": "%.0f" % wanted})
	var percent := BandBargainService.chance(_demand, _offer, _ctx)
	_chance_label.text = tr("band_offer_chance_sure") if percent >= 100.0 \
		else tr("band_offer_chance").format({"percent": "%.0f" % percent})
	_offer_button.disabled = _offer.is_empty()


# Riga di una merce: icona, quantità e nome; la merce "giusta" per la fame della banda in verde.
func _resource_row(resource_name: String, units: int, hunger: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var icon := IconRegistry.get_resource_icon_node(resource_name)
	if icon != null:
		icon.custom_minimum_size = ICON_SIZE
		row.add_child(icon)
	var label := Label.new()
	label.text = "%d %s" % [units, IconRegistry.get_resource_display_name(resource_name)]
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.tooltip_text = TooltipText.wrap(tr("band_offer_right_goods" if BandBargainService.is_right_goods(resource_name, hunger)
		else "band_offer_wrong_goods"))
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	if BandBargainService.is_right_goods(resource_name, hunger):
		label.add_theme_color_override("font_color", Color(0.6, 0.9, 0.6))
	row.add_child(label)
	return row


func _change(resource_name: String, direction: int) -> void:
	var step := STEP_BIG if Input.is_key_pressed(KEY_SHIFT) else 1
	var units := clampi(int(_offer.get(resource_name, 0)) + direction * step, 0, int(_stock.get(resource_name, 0)))
	if units <= 0:
		_offer.erase(resource_name)
	else:
		_offer[resource_name] = units
	# Rifatta dopo il segnale: il pulsante premuto è in una riga che _refresh toglie.
	_refresh.call_deferred()


func _on_add_selected(index: int) -> void:
	var resource_name := String(_add_picker.get_item_metadata(index))
	if resource_name == "" or int(_stock.get(resource_name, 0)) <= 0:
		return
	_offer[resource_name] = 1
	_refresh.call_deferred()


func _on_offer_pressed() -> void:
	if _offer.is_empty():
		return
	_chosen = true
	var offer := _offer.duplicate()
	hide()
	offer_made.emit(_party_id, offer)


func _on_visibility_changed() -> void:
	if not visible and not _chosen:
		cancelled.emit(_party_id)


func _sorted(names: Array) -> Array[String]:
	var result: Array[String] = []
	for resource_name in names:
		result.append(String(resource_name))
	result.sort_custom(func(a: String, b: String) -> bool:
		return IconRegistry.get_resource_display_name(a) < IconRegistry.get_resource_display_name(b))
	return result


func _clear(container: Container) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
