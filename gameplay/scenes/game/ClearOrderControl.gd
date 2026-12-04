class_name ClearOrderControl
extends VBoxContainer

# Riga di stato + pulsante a icona dello sgombero (ClearOrderService), un ordine al villaggio che passa dalla lista dei
# lavori. Tolta da MicroCellInspectionPanel (2026-11-30, richiesta utente — "Sgombera roccia" anche sul clic singolo
# della roccia) per usarla uguale in più pannelli: MicroCellInspectionPanel (doppio clic) e StoneInfoPanel (clic
# singolo). Componente muto: GameScene decide se mostrarlo e cosa scrive (GameScene._apply_clear_action).

signal clear_toggled(marked: bool)
# Numero di persone cambiato dal selettore (2026-12-01): emesso solo su un ordine già segnato (ACTION_UNMARK); prima di
# segnare, il numero resta qui e GameScene lo legge con get_workers quando arriva clear_toggled(true).
signal workers_changed(workers: int)

const ACTION_NONE := ""
const ACTION_MARK := "mark"
const ACTION_UNMARK := "unmark"
# Pulsante a icona come Demolisci del pannello edificio (2026-11-15, richiesta utente): stessa misura (il 🎯 col tema di
# base), IconButtonStyle e un BuildingCommandIcon a tutto riquadro meno ICON_INSET.
const ICON_SIZE_PROBE_TEXT := "🎯"
const ICON_INSET: float = 4.0

var _status_label: Label
var _row: HBoxContainer
var _button: Button
var _icon: BuildingCommandIcon
var _action: String = ACTION_NONE
# Selettore delle persone (2026-12-01, richiesta utente): 1-ClearOrderService.MAX_WORKERS, accanto al pulsante. Solo sugli
# sgomberi di microcella (piante, roccia, argilla), mai sul taglio di una pianta sola.
var _workers_label: Label
var _workers_spin: SpinBox
# Valore messo da set_action (non dal giocatore): niente workers_changed. set_value_no_signal non aggiornerebbe il testo.
var _setting_workers: bool = false


func _init() -> void:
	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 11)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	add_child(_status_label)
	_row = HBoxContainer.new()
	add_child(_row)
	_button = Button.new()
	_button.focus_mode = Control.FOCUS_NONE
	IconButtonStyle.apply(_button)
	_icon = BuildingCommandIcon.new()
	_button.add_child(_icon)
	_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_icon.offset_left = ICON_INSET
	_icon.offset_top = ICON_INSET
	_icon.offset_right = -ICON_INSET
	_icon.offset_bottom = -ICON_INSET
	_button.pressed.connect(func() -> void: clear_toggled.emit(_action == ACTION_MARK))
	_row.add_child(_button)
	_workers_label = Label.new()
	_workers_label.text = tr("clear_order_workers_label")
	_workers_label.add_theme_font_size_override("font_size", 11)
	_workers_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_row.add_child(_workers_label)
	_workers_spin = SpinBox.new()
	_workers_spin.min_value = 1
	_workers_spin.max_value = ClearOrderService.MAX_WORKERS
	_workers_spin.step = 1
	_workers_spin.rounded = true
	_workers_spin.value = ClearOrderService.MAX_WORKERS
	_workers_spin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# Casella stretta (2026-12-01, richiesta utente): un numero di una cifra, carattere piccolo.
	var spin_edit := _workers_spin.get_line_edit()
	spin_edit.add_theme_constant_override("minimum_character_width", 1)
	spin_edit.add_theme_font_size_override("font_size", 11)
	# Il numero scritto a mano vale subito (2026-12-01): cliccare fuori, sulla mappa, non toglie il fuoco alla casella e
	# il valore non si fissava mai; in più il rinfresco del pannello lo riscriveva con quello dell'ordine.
	_workers_spin.update_on_text_changed = true
	spin_edit.text_submitted.connect(func(_text: String) -> void: spin_edit.release_focus())
	_workers_spin.tooltip_text = TooltipText.wrap(tr("clear_order_workers_tooltip"))
	_workers_spin.value_changed.connect(func(value: float) -> void:
		if _action == ACTION_UNMARK and not _setting_workers:
			workers_changed.emit(int(value))
	)
	_row.add_child(_workers_spin)
	set_action(ACTION_NONE)


func _ready() -> void:
	# Misura del pulsante col tema vero: serve essere già nell'albero.
	var probe := Button.new()
	probe.text = ICON_SIZE_PROBE_TEXT
	add_child(probe)
	_button.custom_minimum_size = probe.get_combined_minimum_size()
	remove_child(probe)
	probe.free()


# `action`: ACTION_MARK ("Sgombera"), ACTION_UNMARK ("Annulla sgombero") o ACTION_NONE (tutto nascosto).
# `status`: riga sopra il pulsante ("" = nessuna). `kind`: tipo d'ordine (ClearOrderService.KIND_*), sceglie icona e testi:
# piante (ascia), roccia (piccone) o argilla (piccone sulla chiazza).
# `workers` (2026-12-01): persone dell'ordine già segnato da mostrare nel selettore; 0 = lascia il numero com'è (prima di
# segnare: l'ultimo scelto qui). Selettore nascosto sul taglio di una pianta sola.
# `with_pebbles` (2026-12-01): sgombero di roccia che porta via anche i sassi (testo del tooltip).
func set_action(action: String, status: String = "", kind: String = ClearOrderService.KIND_PLANTS, workers: int = 0,
		with_pebbles: bool = false) -> void:
	_action = action
	_row.visible = action != ACTION_NONE
	var show_workers := kind != ClearOrderService.KIND_PLANT
	_workers_label.visible = show_workers
	_workers_spin.visible = show_workers
	if workers > 0:
		_setting_workers = true
		_workers_spin.value = workers
		_setting_workers = false
	var cancel := action == ACTION_UNMARK
	match kind:
		ClearOrderService.KIND_ROCK:
			_icon.kind = BuildingCommandIcon.KIND_CANCEL_CLEAR_ROCK if cancel else BuildingCommandIcon.KIND_CLEAR_ROCK
		ClearOrderService.KIND_CLAY:
			_icon.kind = BuildingCommandIcon.KIND_CANCEL_CLEAR_CLAY if cancel else BuildingCommandIcon.KIND_CLEAR_CLAY
		ClearOrderService.KIND_ALL:
			_icon.kind = BuildingCommandIcon.KIND_CANCEL_CLEAR_ALL if cancel else BuildingCommandIcon.KIND_CLEAR_ALL
		_:
			_icon.kind = BuildingCommandIcon.KIND_CANCEL_CLEAR_PLANTS if cancel else BuildingCommandIcon.KIND_CLEAR_PLANTS
	if kind == ClearOrderService.KIND_PLANT:
		# Taglio di una pianta sola (2026-11-30): ascia come lo sgombero delle piante, testi propri.
		if cancel:
			_button.tooltip_text = TooltipText.wrap("%s\n%s" % [tr("plant_cut_cancel_button"), tr("plant_cut_cancel_detail")])
		else:
			_button.tooltip_text = TooltipText.wrap("%s\n%s" % [tr("plant_cut_button"), tr("plant_cut_detail")])
	elif cancel:
		_button.tooltip_text = TooltipText.wrap("%s\n%s" % [tr("microcell_clear_cancel_button"), tr("microcell_clear_cancel_detail")])
	else:
		var detail := tr("microcell_clear_plants_detail")
		if kind == ClearOrderService.KIND_ROCK:
			detail = tr("microcell_clear_rock_pebbles_detail" if with_pebbles else "microcell_clear_rock_detail")
		elif kind == ClearOrderService.KIND_CLAY:
			detail = tr("microcell_clear_clay_detail")
		elif kind == ClearOrderService.KIND_ALL:
			# Sgombero "tutto" (2026-12-02).
			detail = tr("microcell_clear_all_detail")
		_button.tooltip_text = TooltipText.wrap("%s\n%s" % [tr("microcell_clear_button"), detail])
	_status_label.text = status
	_status_label.visible = status != ""


# Persone scelte nel selettore, da passare all'ordine quando si segna.
func get_workers() -> int:
	return int(_workers_spin.value)


# Clic fuori dalla casella dei lavoratori (2026-12-01, richiesta utente): la casella perde il fuoco. Un clic sulla mappa
# non è su un Control, quindi Godot non lo toglie da solo e la casella restava attiva (e si prendeva i tasti) finché
# non si chiudeva il pannello. Invio fa lo stesso.
func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed):
		return
	var spin_edit := _workers_spin.get_line_edit()
	if spin_edit.has_focus() and not _workers_spin.get_global_rect().has_point(_workers_spin.get_global_mouse_position()):
		spin_edit.release_focus()

