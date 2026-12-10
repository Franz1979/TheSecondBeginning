class_name HaystackSlotPicker
extends RefCounted

# Scelta dei posti del pagliaio (2026-12-09, richiesta utente — HaystackSlotService): sotto ognuno dei quattro quadrati
# del magazzino un pulsantino col nome della scelta, che apre il menu. Sul pagliaio i quadrati sono quelli veri della
# griglia del magazzino (BuildingInfoPanel._refresh_storage_grid, button); nella regola generale (scheda Agricoltura →
# Tutte, build) quattro quadrati vuoti con lo stesso pulsantino. Scelte: Paglia, Fieno, Libero; sul pagliaio in più
# "Default" (2026-12-09, richiesta utente: come la regola generale), la scelta di partenza: il pulsantino mostra allora in grigio la scelta generale.
# `on_change` riceve (indice del posto, scelta).

const FONT_SIZE := 9
const POPUP_FONT_SIZE := 12
const INHERITED_COLOR := Color(1.0, 1.0, 1.0, 0.5)
const SLOT_SIDE := 32.0
const EMPTY_SLOT_COLOR := Color(0.3, 0.3, 0.3, 0.4)


# Regola generale: quattro quadrati vuoti, ognuno col suo pulsantino sotto.
static func build(game_data: GameData, on_change: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	for i in range(HaystackSlotService.SLOT_COUNT):
		var square := ColorRect.new()
		square.color = EMPTY_SLOT_COLOR
		square.custom_minimum_size = Vector2(SLOT_SIDE, SLOT_SIDE)
		square.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_add_choice_icons(square, HaystackSlotService.general(game_data, i))
		row.add_child(column(square, button(game_data, null, i, on_change)))
	return row


# Simbolino della scelta nel quadrato (2026-12-09, richiesta utente): l'icona della paglia o del fieno; Libero le due
# icone, a metà.
static func _add_choice_icons(square: Control, choice: String) -> void:
	var names: Array[String] = []
	if choice == HaystackSlotService.ANY:
		names.append_array([HaystackSlotService.STRAW, HaystackSlotService.HAY])
	else:
		names.append(choice)
	var holder := HBoxContainer.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_theme_constant_override("separation", 0)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for resource_name in names:
		var box := Control.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var icon := IconRegistry.get_resource_icon_node(resource_name)
		if icon != null:
			icon.set_anchors_preset(Control.PRESET_FULL_RECT)
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			box.add_child(icon)
		holder.add_child(box)
	square.add_child(holder)


# Quadrato con il suo pulsantino sotto, centrati.
static func column(square: Control, picker: Control) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	square.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(square)
	box.add_child(picker)
	return box


# Pulsantino del posto `index`; `building` null = regola generale.
static func button(game_data: GameData, building: Building, index: int, on_change: Callable) -> MenuButton:
	var choices: Array[String] = []
	choices.assign(HaystackSlotService.CHOICES)
	if building != null:
		choices.push_front(HaystackSlotService.RULE)
	var current := HaystackSlotService.own(building, index) if building != null else HaystackSlotService.general(game_data, index)
	var picker := MenuButton.new()
	picker.flat = false
	picker.focus_mode = Control.FOCUS_NONE
	picker.custom_minimum_size = Vector2(SLOT_SIDE, 0.0)
	picker.add_theme_font_size_override("font_size", FONT_SIZE)
	picker.tooltip_text = TooltipText.wrap(TranslationServer.translate(
		"haystack_slots_building_tooltip" if building != null else "haystack_slots_rule_tooltip"))
	if current == HaystackSlotService.RULE:
		picker.text = _choice_name(HaystackSlotService.general(game_data, index))
		for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			picker.add_theme_color_override(color_name, INHERITED_COLOR)
	else:
		picker.text = _choice_name(current)
	var popup := picker.get_popup()
	popup.add_theme_font_size_override("font_size", POPUP_FONT_SIZE)
	for i in range(choices.size()):
		popup.add_radio_check_item(_choice_name(choices[i]), i)
		popup.set_item_checked(i, choices[i] == current)
	popup.id_pressed.connect(func(id: int) -> void:
		if choices[id] != current:
			on_change.call(index, choices[id])
	)
	return picker


static func _choice_name(choice: String) -> String:
	return TranslationServer.translate(String(HaystackSlotService.CHOICE_KEYS.get(choice, choice)))
