class_name ChiefElectionDialog
extends Window

# Finestra dell'elezione del capo (2026-12-09, richiesta utente — idea Capo villaggio, passo 3b): i candidati
# (ChiefElectionService.describe_candidates) affiancati, uno per colonna: nome ed età, somma, le skill dei candidati in
# evidenza con la barretta, le altre skill e salute, felicità e fede più piccole e chiare, quanti andrebbero nella Capanna
# del capo, la fiducia media prevista del villaggio e il pulsante Eleggi. Non si chiude senza scegliere.
#
# Stesso formato delle altre finestre di gioco (BandDialog, EventDecisionDialog): costruita via codice, X nativa
# nascosta, bloccante (GameScene collega visibility_changed a _on_blocking_dialog_visibility_changed).
#
# Tradizione "Chi può guidare il villaggio" (T3, 2026-12-10): in cima una riga coi tre pulsanti (Capi uomini, Capi donne,
# Chiunque). Alla prima elezione si sceglie (di partenza Chiunque) e le colonne si rifanno coi migliori di quel gruppo
# tra i presenti; la scelta si fissa con Eleggi. Dalla seconda elezione la riga mostra la tradizione in vigore, non
# cliccabile (si cambierà col Gran consiglio).

signal chief_chosen(village_id: int, individual_id: int, option: String)

const COLUMN_WIDTH: int = 230
const COLUMN_SEPARATION: int = 8
const CONTENT_MARGIN: int = 12
const CELL_PADDING: float = 8.0
const DIALOG_MIN_HEIGHT: int = 200
const MAX_HEIGHT_RATIO: float = 0.9
const BUTTON_HEIGHT: int = 32
const CELL_BG_COLOR := Color(1, 1, 1, 0.04)
const CELL_BORDER_COLOR := Color(1, 1, 1, 0.18)
# Righe secondarie: più piccole e chiare.
const SMALL_FONT_SIZE: int = 10
const SMALL_COLOR := Color(1, 1, 1, 0.55)
const TRUST_FONT_SIZE: int = 15
const TRUST_COLOR := Color(1.0, 0.85, 0.45)
const SKILL_BAR_HEIGHT: float = 5.0
const SKILL_BAR_BG := Color(1, 1, 1, 0.1)
const SKILL_BAR_FILL := Color(0.55, 0.75, 1.0)

var _village_id: int = -1
var _margin: MarginContainer
var _intro: Label
var _tradition_row: HBoxContainer
var _columns: HBoxContainer
# Dati dell'elezione (ChiefElectionService.describe_election) e scelta della tradizione mostrata.
var _election: Dictionary = {}
var _option: String = ""


func _init() -> void:
	visible = false
	exclusive = true
	transient = true
	unresizable = true


func _ready() -> void:
	var transparent := ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RGBA8))
	add_theme_icon_override("close", transparent)
	add_theme_icon_override("close_pressed", transparent)

	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		_margin.add_theme_constant_override(side, CONTENT_MARGIN)
	add_child(_margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", CONTENT_MARGIN)
	_margin.add_child(box)

	_intro = Label.new()
	_intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_intro)

	_tradition_row = HBoxContainer.new()
	_tradition_row.add_theme_constant_override("separation", 6)
	box.add_child(_tradition_row)

	_columns = HBoxContainer.new()
	_columns.add_theme_constant_override("separation", COLUMN_SEPARATION)
	box.add_child(_columns)


# `election`: ChiefElectionService.describe_election (o describe_preview).
func open_election(village_id: int, village_name: String, election: Dictionary) -> void:
	_village_id = village_id
	_election = election
	_option = String(election.get("selected", ""))
	title = tr("chief_election_dialog_title")
	_intro.text = tr("chief_election_dialog_intro").format({"village": village_name})
	# Larghezza fissa sulla scelta con più candidati: cambiando tradizione la finestra non si allarga né si stringe.
	var count := 1
	var by_option: Dictionary = election.get("candidates", {})
	for option_id in by_option.keys():
		count = maxi(count, (by_option[option_id] as Array).size())
	var width := count * COLUMN_WIDTH + (count - 1) * COLUMN_SEPARATION + 2 * CONTENT_MARGIN
	_intro.custom_minimum_size = Vector2(width - 2 * CONTENT_MARGIN, 0)
	_build_tradition_row()
	_build_columns()
	popup_centered(Vector2i(width, DIALOG_MIN_HEIGHT))
	_fit_height.call_deferred()


func _build_tradition_row() -> void:
	for child in _tradition_row.get_children():
		_tradition_row.remove_child(child)
		child.queue_free()
	var locked := bool(_election.get("locked", false))
	var label := Label.new()
	label.text = tr("chief_election_tradition")
	label.tooltip_text = TooltipText.wrap(tr("chief_election_tradition_locked_tooltip" if locked else "chief_election_tradition_tooltip"))
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	_tradition_row.add_child(label)
	var group := ButtonGroup.new()
	for option in _election.get("options", []):
		var option_id := String(option["id"])
		var button := Button.new()
		button.text = tr(String(option["name"]))
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = option_id == _option
		button.disabled = locked
		var description := String(option.get("description", ""))
		var tooltip := tr(description) if description != "" else ""
		if locked:
			tooltip = (tooltip + "\n\n" if tooltip != "" else "") + tr("chief_election_tradition_locked_tooltip")
		button.tooltip_text = TooltipText.wrap(tooltip)
		button.toggled.connect(_on_option_toggled.bind(option_id))
		_tradition_row.add_child(button)


func _on_option_toggled(pressed: bool, option_id: String) -> void:
	if not pressed or option_id == _option:
		return
	_option = option_id
	_build_columns()
	_fit_height.call_deferred()


# Colonne dei candidati della scelta mostrata; nessuno ammesso tra i presenti: la scritta, e niente Eleggi.
func _build_columns() -> void:
	for child in _columns.get_children():
		_columns.remove_child(child)
		child.queue_free()
	var candidates: Array = (_election.get("candidates", {}) as Dictionary).get(_option, [])
	if candidates.is_empty():
		var empty := Label.new()
		empty.text = tr("chief_election_no_candidates")
		empty.modulate = Color(1, 1, 1, 0.6)
		empty.custom_minimum_size = Vector2(COLUMN_WIDTH, 60)
		empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_columns.add_child(empty)
		return
	for info in candidates:
		_columns.add_child(_column(info))


func _column(info: Dictionary) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(COLUMN_WIDTH, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = CELL_BG_COLOR
	style.border_color = CELL_BORDER_COLOR
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(CELL_PADDING)
	panel.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	panel.add_child(column)

	var name_label := Label.new()
	name_label.text = String(info.get("name", ""))
	name_label.add_theme_font_size_override("font_size", 15)
	column.add_child(name_label)
	column.add_child(_small(tr("chief_election_age").format({"age": int(info.get("age", 0))})))
	# Parente del capo precedente (passo 3d): la base della fiducia viene da quanto era amato lui.
	if String(info.get("heir_of", "")) != "":
		var heir := _small(tr("chief_election_heir").format({"name": String(info["heir_of"])}))
		heir.add_theme_color_override("font_color", TRUST_COLOR)
		heir.tooltip_text = TooltipText.wrap(tr("chief_election_heir_tooltip"))
		heir.mouse_filter = Control.MOUSE_FILTER_PASS
		column.add_child(heir)
	var sum_label := Label.new()
	sum_label.text = tr("chief_election_sum").format({"sum": int(info.get("sum", 0))})
	column.add_child(sum_label)

	column.add_child(HSeparator.new())
	for entry in info.get("main_skills", []):
		column.add_child(_skill_row(String(entry["skill"]), float(entry["value"])))

	column.add_child(HSeparator.new())
	var others := GridContainer.new()
	others.columns = 2
	others.add_theme_constant_override("h_separation", 10)
	others.add_theme_constant_override("v_separation", 0)
	for entry in info.get("other_skills", []):
		others.add_child(_small("%s %d" % [tr(String(entry["skill"]) + "_label"), int(entry["value"])]))
	column.add_child(others)
	column.add_child(_small(tr("chief_election_vitals").format({
		"health": roundi(float(info.get("health", 0.0)) * 100.0),
		"happiness": roundi(float(info.get("happiness", 0.0)) * 100.0),
		"faith": roundi(float(info.get("faith", 0.0)) * 100.0),
	})))
	column.add_child(_small(tr("chief_election_family").format({"count": int(info.get("family_count", 1))})))

	column.add_child(HSeparator.new())
	var trust := Label.new()
	trust.text = tr("chief_election_trust").format({"trust": roundi(float(info.get("trust", 0.0)) * 100.0)})
	trust.tooltip_text = TooltipText.wrap(tr("chief_election_trust_tooltip"))
	trust.mouse_filter = Control.MOUSE_FILTER_PASS
	trust.add_theme_font_size_override("font_size", TRUST_FONT_SIZE)
	trust.add_theme_color_override("font_color", TRUST_COLOR)
	column.add_child(trust)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	var button := Button.new()
	button.text = tr("chief_election_elect")
	button.custom_minimum_size = Vector2(0, BUTTON_HEIGHT)
	button.tooltip_text = TooltipText.wrap(tr("chief_election_elect_tooltip").format({"name": String(info.get("name", ""))}))
	button.pressed.connect(_choose.bind(int(info.get("id", -1))))
	column.add_child(button)
	return panel


# Skill in evidenza: nome e valore, sotto la barretta (0–SKILL_MAX).
func _skill_row(skill: String, value: float) -> VBoxContainer:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 1)
	var line := HBoxContainer.new()
	var label := Label.new()
	label.text = tr(skill + "_label")
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(label)
	var number := Label.new()
	number.text = str(int(value))
	line.add_child(number)
	row.add_child(line)
	var bar := ColorRect.new()
	bar.color = SKILL_BAR_BG
	bar.custom_minimum_size = Vector2(0, SKILL_BAR_HEIGHT)
	var fill := ColorRect.new()
	fill.color = SKILL_BAR_FILL
	fill.anchor_bottom = 1.0
	fill.anchor_right = clampf(value / HumanIndividual.SKILL_MAX, 0.0, 1.0)
	bar.add_child(fill)
	row.add_child(bar)
	return row


func _small(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", SMALL_FONT_SIZE)
	label.add_theme_color_override("font_color", SMALL_COLOR)
	return label


func _choose(individual_id: int) -> void:
	var village_id := _village_id
	_village_id = -1
	hide()
	chief_chosen.emit(village_id, individual_id, _option)


func _fit_height() -> void:
	await get_tree().process_frame
	if not visible:
		return
	var max_height := int(float(get_parent().get_viewport().get_visible_rect().size.y) * MAX_HEIGHT_RATIO)
	var wanted := clampi(int(ceil(_margin.get_combined_minimum_size().y)), DIALOG_MIN_HEIGHT, maxi(DIALOG_MIN_HEIGHT, max_height))
	if wanted != size.y:
		size = Vector2i(size.x, wanted)
		move_to_center()
