class_name RallyPanel
extends PanelContainer

# Riquadro del raduno degli abitanti armati (2026-12-13, richiesta utente — RallyService, passo 1): in alto a sinistra,
# sotto i consigli strategici (GameScene lo riposiziona), non bloccante. Componente muto: GameScene gli passa lo stato
# (refresh) e ascolta i pulsanti. Stati:
#   - banda nella macrocella del capo, nessun raduno: il solo "Raduna abitanti armati" (spento col perché);
#   - raduno in corso: "Arrivati N su M", il quadrante dei soli arrivati contro la banda (se c'è), "Attacca" (spento col
#     perché) e "Sciogli il raduno";
#   - attacco in corso (passo 2): "All'attacco", quanti dei nostri sono ancora in piedi, "Ritirata";
#   - né banda né raduno: nascosto.

signal rally_requested
signal attack_requested
signal dismiss_requested
signal retreat_requested

const PANEL_WIDTH := 300.0
const LEFT_MARGIN := 16.0
const DIAL_SIZE := Vector2(130, 64)

var _title: Label
var _rally_button: Button
var _rally_box: VBoxContainer
var _arrived_label: Label
var _dial: BandDialog.StrengthDial
var _attack_button: Button
var _dismiss_button: Button
var _buttons: HBoxContainer
var _attack_label: Label
var _retreat_button: Button


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(PANEL_WIDTH, 0.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.11, 0.09, 0.92)
	style.border_color = Color(0.7, 0.3, 0.25)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	_title = Label.new()
	_title.text = "🚩 " + tr("rally_panel_title")
	_title.add_theme_font_size_override("font_size", 13)
	box.add_child(_title)
	_rally_button = Button.new()
	_rally_button.text = tr("rally_button")
	_rally_button.focus_mode = Control.FOCUS_NONE
	_rally_button.pressed.connect(func() -> void: rally_requested.emit())
	box.add_child(_rally_button)
	_rally_box = VBoxContainer.new()
	_rally_box.add_theme_constant_override("separation", 6)
	box.add_child(_rally_box)
	_arrived_label = Label.new()
	_arrived_label.add_theme_font_size_override("font_size", 12)
	_rally_box.add_child(_arrived_label)
	_dial = BandDialog.StrengthDial.new()
	_dial.left_text = tr("band_balance_us")
	_dial.right_text = tr("band_balance_them")
	_dial.custom_minimum_size = DIAL_SIZE
	_dial.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_rally_box.add_child(_dial)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	_rally_box.add_child(buttons)
	_buttons = buttons
	_attack_button = Button.new()
	_attack_button.text = "⚔️ " + tr("rally_attack")
	_attack_button.focus_mode = Control.FOCUS_NONE
	_attack_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_attack_button.pressed.connect(func() -> void: attack_requested.emit())
	buttons.add_child(_attack_button)
	_dismiss_button = Button.new()
	_dismiss_button.text = tr("rally_dismiss")
	_dismiss_button.tooltip_text = TooltipText.wrap(tr("rally_dismiss_tooltip"))
	_dismiss_button.focus_mode = Control.FOCUS_NONE
	_dismiss_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dismiss_button.pressed.connect(func() -> void: dismiss_requested.emit())
	buttons.add_child(_dismiss_button)
	_attack_label = Label.new()
	_attack_label.add_theme_font_size_override("font_size", 12)
	_attack_label.add_theme_color_override("font_color", Color(0.95, 0.55, 0.45))
	box.add_child(_attack_label)
	_retreat_button = Button.new()
	_retreat_button.text = "🏳️ " + tr("rally_retreat")
	_retreat_button.tooltip_text = TooltipText.wrap(tr("rally_retreat_tooltip"))
	_retreat_button.focus_mode = Control.FOCUS_NONE
	_retreat_button.pressed.connect(func() -> void: retreat_requested.emit())
	box.add_child(_retreat_button)


# Stato da GameScene: {"band": bool, "active": bool, "rejection": String, "arrived": int, "total": int, "tier": int
# (solo con una banda), "attack_reason": String (perché Attacca è spento)}.
func refresh(state: Dictionary, top: float) -> void:
	var active := bool(state.get("active", false))
	var band := bool(state.get("band", false))
	visible = active or band
	if not visible:
		return
	var attacking := bool(state.get("attacking", false))
	_rally_button.visible = not active
	_rally_box.visible = active and not attacking
	_attack_label.visible = attacking
	_retreat_button.visible = attacking
	if attacking:
		_attack_label.text = "⚔️ " + tr("rally_attacking").format({"n": int(state.get("standing", 0)), "m": int(state.get("total", 0))})
	var rejection := String(state.get("rejection", ""))
	_rally_button.disabled = rejection != ""
	_rally_button.tooltip_text = TooltipText.wrap(tr("rally_button_tooltip") + ("" if rejection == "" else "\n\n" + rejection))
	if active:
		_arrived_label.text = tr("rally_arrived").format({"n": int(state.get("arrived", 0)), "m": int(state.get("total", 0))})
		_dial.visible = band
		if band and _dial.tier != int(state.get("tier", 0)):
			_dial.tier = int(state.get("tier", 0))
			_dial.queue_redraw()
		var attack_reason := String(state.get("attack_reason", ""))
		_attack_button.disabled = attack_reason != ""
		_attack_button.tooltip_text = TooltipText.wrap(tr("rally_attack_tooltip") + ("" if attack_reason == "" else "\n\n" + attack_reason))
	position = Vector2(LEFT_MARGIN, top)
	size = Vector2.ZERO
