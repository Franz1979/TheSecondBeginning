class_name ChiefJudgmentDialog
extends Window

# Resoconto del giudizio del capo (2026-12-12, richiesta utente — passo 5): finestra bloccante a fine Gran consiglio
# annuale con il voto medio ("Il villaggio giudica l'operato di X nell'ultimo anno: Buono, 7,2"), l'esito della riunione,
# i 7 parametri del villaggio (dato e voto), quanti abitanti per fascia di voto, la fiducia media prima → dopo e Chiudi.
# Capo in carica da meno di 6 mesi: stesso resoconto, senza giudizio. Dati: una voce di GameData.chief_judgments
# (ChiefJudgmentService.judge). Stesso formato delle altre finestre di gioco (ChiefElectionDialog): costruita via codice,
# X nativa nascosta, bloccante (GameScene collega visibility_changed a _on_blocking_dialog_visibility_changed).

signal closed_report(entry: Dictionary)

const WIDTH: int = 520
const CONTENT_MARGIN: int = 12
const DIALOG_MIN_HEIGHT: int = 200
const MAX_HEIGHT_RATIO: float = 0.9
const BUTTON_HEIGHT: int = 32
const TITLE_FONT_SIZE: int = 16
const TITLE_COLOR := Color(1.0, 0.85, 0.45)
const SMALL_FONT_SIZE: int = 11
const SMALL_COLOR := Color(1, 1, 1, 0.6)
const BAND_ORDER: Array[String] = ["bad", "poor", "fair", "good", "great"]

var _margin: MarginContainer
var _box: VBoxContainer
var _entry: Dictionary = {}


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
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 8)
	_margin.add_child(_box)


func open_report(entry: Dictionary) -> void:
	_entry = entry
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	title = tr("chief_judgment_dialog_title")
	var report_only := bool(entry.get("report_only", false))
	var chief_name := String(entry.get("chief_name", ""))
	var vote := float(entry.get("vote", ChiefJudgmentService.NEUTRAL_VOTE))
	var heading := _label(
		tr("chief_judgment_report_only").format({"chief": chief_name}) if report_only
			else tr("chief_judgment_heading").format({"chief": chief_name, "vote": ChiefJudgmentService.vote_text(vote)}),
		TITLE_FONT_SIZE, TITLE_COLOR
	)
	_box.add_child(heading)
	_box.add_child(_label(tr("chief_judgment_outcome_" + String(entry.get("outcome", "success"))), SMALL_FONT_SIZE, SMALL_COLOR))
	# Parametri del villaggio: nome, dato, voto.
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 4)
	var params: Dictionary = entry.get("params", {})
	for key in ChiefJudgmentService.COMMON_PARAMS:
		var param: Dictionary = params.get(key, {})
		var name_label := _label(tr("chief_judgment_param_" + key), 0, Color.WHITE)
		name_label.tooltip_text = TooltipText.wrap(tr("chief_judgment_param_" + key + "_tooltip"))
		name_label.mouse_filter = Control.MOUSE_FILTER_PASS
		name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		grid.add_child(name_label)
		var data_label := _label(ChiefJudgmentService.describe_param(key, param), 0, SMALL_COLOR)
		data_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(data_label)
		var vote_label := _label(ChiefJudgmentService.number_text(float(param.get("vote", 6.0)), 1), 0, Color.WHITE)
		vote_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		vote_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(vote_label)
	_box.add_child(grid)
	_box.add_child(_label(tr("chief_judgment_personal_note"), SMALL_FONT_SIZE, SMALL_COLOR))
	# Quanti per fascia e fiducia media.
	var bands: Dictionary = entry.get("bands", {})
	var band_parts: Array[String] = []
	for band in BAND_ORDER:
		band_parts.append("%s %d" % [tr("chief_judgment_band_" + band), int(bands.get(band, 0))])
	_box.add_child(_label(tr("chief_judgment_voters").format({"n": int(entry.get("voters", 0)), "bands": " · ".join(band_parts)}), 0, Color.WHITE))
	var trust_key := "chief_judgment_trust_unchanged" if report_only else "chief_judgment_trust"
	_box.add_child(_label(tr(trust_key).format({
		"before": ChiefJudgmentService.number_text(float(entry.get("trust_before", 0.0)) * 100.0, 0),
		"after": ChiefJudgmentService.number_text(float(entry.get("trust_after", 0.0)) * 100.0, 0),
	}), 0, Color.WHITE))
	var close_button := Button.new()
	close_button.text = tr("chief_judgment_close")
	close_button.custom_minimum_size = Vector2(0, BUTTON_HEIGHT)
	close_button.pressed.connect(_on_close_pressed)
	_box.add_child(close_button)
	popup_centered(Vector2i(WIDTH, DIALOG_MIN_HEIGHT))
	_fit_height.call_deferred()


func _on_close_pressed() -> void:
	hide()
	closed_report.emit(_entry)


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(0, 0)
	if font_size > 0:
		label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _fit_height() -> void:
	await get_tree().process_frame
	if not visible:
		return
	var max_height := int(float(get_parent().get_viewport().get_visible_rect().size.y) * MAX_HEIGHT_RATIO)
	var wanted := clampi(int(ceil(_margin.get_combined_minimum_size().y)), DIALOG_MIN_HEIGHT, maxi(DIALOG_MIN_HEIGHT, max_height))
	if wanted != size.y:
		size = Vector2i(size.x, wanted)
		move_to_center()
