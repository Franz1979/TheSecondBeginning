class_name CouncilProposalDialog
extends Window

# Finestra del "Convoca adesso" (2026-12-13, richiesta utente — CouncilMotiveService, passo 1): il motivo (spenti quelli
# non disponibili, col perché nel suggerimento), poi per "Cambiare una tradizione" quale tradizione e la nuova scelta
# (non quella in vigore), per "Cambiare il nome" il nome nuovo. "Convoca" emette proposal_made; Annulla chiude.
# Stesso formato delle altre finestre di gioco: costruita via codice, X nativa nascosta, bloccante.

signal proposal_made(village_id: int, proposal: Dictionary)

const DIALOG_WIDTH: int = 480
const DIALOG_HEIGHT: int = 340
const CONTENT_MARGIN: int = 12
const BUTTON_HEIGHT: int = 32

var _village: Village = null
var _motives: Array[CouncilMotiveRules] = []
var _traditions: Array[TraditionRules] = []

var _motive_picker: OptionButton
var _motive_description: Label
var _tradition_box: VBoxContainer
var _tradition_picker: OptionButton
var _option_picker: OptionButton
var _option_description: Label
var _name_box: VBoxContainer
var _name_edit: LineEdit
var _confirm: Button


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

	box.add_child(_label(tr("convoke_now_intro")))
	_motive_picker = OptionButton.new()
	_motive_picker.item_selected.connect(func(_index: int) -> void: _refresh())
	box.add_child(_motive_picker)
	_motive_description = _label("")
	_motive_description.add_theme_font_size_override("font_size", 11)
	box.add_child(_motive_description)
	box.add_child(HSeparator.new())

	_tradition_box = VBoxContainer.new()
	box.add_child(_tradition_box)
	_tradition_picker = OptionButton.new()
	_tradition_picker.item_selected.connect(func(_index: int) -> void: _fill_options())
	_tradition_box.add_child(_tradition_picker)
	_tradition_box.add_child(_label(tr("convoke_now_new_option")))
	_option_picker = OptionButton.new()
	_option_picker.item_selected.connect(func(_index: int) -> void: _refresh_option_description())
	_tradition_box.add_child(_option_picker)
	_option_description = _label("")
	_option_description.add_theme_font_size_override("font_size", 11)
	_tradition_box.add_child(_option_description)

	_name_box = VBoxContainer.new()
	box.add_child(_name_box)
	_name_box.add_child(_label(tr("convoke_now_new_name")))
	_name_edit = LineEdit.new()
	_name_edit.max_length = VillageService.VILLAGE_NAME_MAX_LENGTH
	_name_edit.text_changed.connect(func(_text: String) -> void: _refresh_confirm())
	_name_box.add_child(_name_edit)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(spacer)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	box.add_child(buttons)
	_confirm = Button.new()
	_confirm.text = tr("convoke_now_confirm")
	_confirm.tooltip_text = TooltipText.wrap(tr("convoke_now_confirm_tooltip"))
	_confirm.custom_minimum_size = Vector2(0, BUTTON_HEIGHT)
	_confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm.pressed.connect(_on_confirm)
	buttons.add_child(_confirm)
	var cancel := Button.new()
	cancel.text = tr("band_offer_cancel")
	cancel.custom_minimum_size = Vector2(0, BUTTON_HEIGHT)
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(hide)
	buttons.add_child(cancel)


func open_for(village: Village) -> void:
	_village = village
	title = tr("convoke_now_title")
	_motives = CouncilMotiveService.list_motives()
	_motive_picker.clear()
	var first_enabled := -1
	for index in _motives.size():
		var motive := _motives[index]
		_motive_picker.add_item(tr(motive.display_name), index)
		var reason := CouncilMotiveService.motive_rejection_key(motive, village)
		if reason != "":
			_motive_picker.set_item_disabled(index, true)
			_motive_picker.set_item_tooltip(index, tr(reason))
		elif first_enabled < 0:
			first_enabled = index
	if first_enabled >= 0:
		_motive_picker.select(first_enabled)
	_traditions = CouncilMotiveService.changeable_traditions(village)
	_tradition_picker.clear()
	for index in _traditions.size():
		_tradition_picker.add_item(tr(_traditions[index].display_name), index)
	_name_edit.text = ""
	_fill_options()
	_refresh()
	popup_centered(Vector2i(DIALOG_WIDTH, DIALOG_HEIGHT))


func _selected_motive() -> CouncilMotiveRules:
	var index := _motive_picker.selected
	return _motives[index] if index >= 0 and index < _motives.size() and not _motive_picker.is_item_disabled(index) else null


func _selected_tradition() -> TraditionRules:
	var index := _tradition_picker.selected
	return _traditions[index] if index >= 0 and index < _traditions.size() else null


func _refresh() -> void:
	var motive := _selected_motive()
	_motive_description.text = tr(motive.description) if motive != null else ""
	_tradition_box.visible = motive != null and motive.kind == CouncilMotiveRules.Kind.CHANGE_TRADITION
	_name_box.visible = motive != null and motive.kind == CouncilMotiveRules.Kind.RENAME_VILLAGE
	_refresh_confirm()


# Nuove scelte della tradizione selezionata: tutte tranne quella in vigore.
func _fill_options() -> void:
	_option_picker.clear()
	var tradition := _selected_tradition()
	if tradition != null and _village != null:
		var current := TraditionService.get_option(_village, tradition.id)
		for index in tradition.option_ids.size():
			if tradition.option_ids[index] == current:
				continue
			_option_picker.add_item(tr(tradition.option_names[index]))
			_option_picker.set_item_metadata(_option_picker.item_count - 1, tradition.option_ids[index])
	_refresh_option_description()


func _refresh_option_description() -> void:
	var tradition := _selected_tradition()
	var option := _selected_option()
	_option_description.text = tr(tradition.get_option_description(option)) if tradition != null and option != "" else ""
	_refresh_confirm()


func _selected_option() -> String:
	var index := _option_picker.selected
	return String(_option_picker.get_item_metadata(index)) if index >= 0 else ""


func _refresh_confirm() -> void:
	if _confirm == null:
		return
	var proposal := _build_proposal()
	_confirm.disabled = proposal.is_empty()


func _build_proposal() -> Dictionary:
	var motive := _selected_motive()
	if motive == null or _village == null:
		return {}
	match motive.kind:
		CouncilMotiveRules.Kind.CHANGE_TRADITION:
			var tradition := _selected_tradition()
			var option := _selected_option()
			if tradition == null or option == "":
				return {}
			return {CouncilMotiveService.PROPOSAL_MOTIVE: motive.id, CouncilMotiveService.PROPOSAL_TRADITION: tradition.id,
				CouncilMotiveService.PROPOSAL_OPTION: option}
		CouncilMotiveRules.Kind.RENAME_VILLAGE:
			var new_name := _name_edit.text.strip_edges()
			if new_name == "" or new_name == _village.name:
				return {}
			return {CouncilMotiveService.PROPOSAL_MOTIVE: motive.id, CouncilMotiveService.PROPOSAL_NAME: new_name}
	return {}


func _on_confirm() -> void:
	var proposal := _build_proposal()
	if proposal.is_empty() or _village == null:
		return
	hide()
	proposal_made.emit(_village.id, proposal)


func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(DIALOG_WIDTH - 2 * CONTENT_MARGIN, 0)
	return label
