class_name StrategicHintPanel
extends PanelContainer

# Riquadro dei consigli strategici (2026-11-27, richiesta utente — StrategicHintService): in alto a sinistra, NON
# bloccante (il tempo scorre, nessuna pausa), resta esposto per visible_seconds secondi reali con una barretta che si
# accorcia, poi sparisce da solo; la X lo chiude subito. Niente "non mostrare più" sul singolo consiglio (2026-11-27,
# richiesta utente: inutilmente complesso): si spengono tutti dall'opzione UserOptions.show_strategic_hints. Un consiglio
# alla volta, i successivi in coda. Componente muto, costruito via codice come
# NotificationPopup: riceve il consiglio già tradotto (StrategicHintService.build_hint).

const LEFT_MARGIN := 16.0
const DEFAULT_TOP_MARGIN := 16.0
const PANEL_WIDTH := 360.0
const COLOR_GOLD := Color(0.94, 0.78, 0.35)
const COLOR_BODY := Color(0.86, 0.84, 0.79)

# Distanza dall'alto: la imposta GameScene (sotto la barra di debug quando è visibile).
var top_margin: float = DEFAULT_TOP_MARGIN

var _queue: Array[Dictionary] = []
var _current: Dictionary = {}
var _remaining: float = 0.0
var _total: float = 0.0
var _title_label: Label
var _body_box: VBoxContainer
var _time_bar: ProgressBar


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(PANEL_WIDTH, 0.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.11, 0.09, 0.92)
	style.border_color = Color(0.79, 0.64, 0.29)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	add_theme_stylebox_override("panel", style)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)

	var header := HBoxContainer.new()
	box.add_child(header)
	var header_label := Label.new()
	header_label.text = "💡 " + tr("advice_header")
	header_label.add_theme_color_override("font_color", COLOR_GOLD)
	header_label.add_theme_font_size_override("font_size", 12)
	header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_label)
	var close_button := Button.new()
	close_button.text = "✕"
	close_button.custom_minimum_size = Vector2(24, 24)
	close_button.tooltip_text = tr("advice_close")
	close_button.pressed.connect(_close_current)
	header.add_child(close_button)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 15)
	_title_label.add_theme_color_override("font_color", Color.WHITE)
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Larghezza fissa come le righe del testo (2026-12-03): senza, appena creato il titolo chiedeva un'altezza enorme
	# (quasi una parola per riga) e il riquadro arrivava in fondo allo schermo.
	_title_label.custom_minimum_size = Vector2(PANEL_WIDTH - 28.0, 0.0)
	box.add_child(_title_label)
	# Il riquadro si riporta all'altezza vera a ogni cambio di misura del contenuto, non solo una volta dopo l'apertura.
	minimum_size_changed.connect(_fit_to_content, CONNECT_DEFERRED)

	_body_box = VBoxContainer.new()
	_body_box.add_theme_constant_override("separation", 4)
	box.add_child(_body_box)

	_time_bar = ProgressBar.new()
	_time_bar.show_percentage = false
	_time_bar.custom_minimum_size = Vector2(0, 4)
	_time_bar.max_value = 1.0
	_time_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.27, 0.27, 0.27)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = Color(0.79, 0.64, 0.29)
	_time_bar.add_theme_stylebox_override("background", bar_bg)
	_time_bar.add_theme_stylebox_override("fill", bar_fill)
	box.add_child(_time_bar)


# Consiglio da StrategicHintService.build_hint: {"id", "title", "paragraphs", "tips", "visible_seconds"}.
func enqueue(hint: Dictionary) -> void:
	if hint.is_empty():
		return
	_queue.append(hint)
	if not visible:
		_show_next()


func _show_next() -> void:
	if _queue.is_empty():
		_current = {}
		visible = false
		return
	_current = _queue.pop_front()
	_title_label.text = String(_current.get("title", ""))
	# Tolti subito dall'albero (non solo queue_free): altrimenti a fine fotogramma il riquadro conta ancora le righe vecchie.
	for child in _body_box.get_children():
		_body_box.remove_child(child)
		child.queue_free()
	for paragraph in _current.get("paragraphs", []):
		_body_box.add_child(_make_body_label(String(paragraph)))
	for tip in _current.get("tips", []):
		_body_box.add_child(_make_body_label("• " + String(tip)))
	_total = maxf(float(_current.get("visible_seconds", 25.0)), 1.0)
	_remaining = _total
	_time_bar.value = 1.0
	# Un PanelContainer cresce col contenuto ma non si restringe da solo.
	size = Vector2.ZERO
	position = Vector2(LEFT_MARGIN, top_margin)
	visible = true
	# 2026-11-29 (richiesta utente: la fascia arrivava fino in fondo allo schermo): le righe a capo automatico, prima di
	# conoscere la loro larghezza, chiedono un'altezza enorme (quasi una parola per riga) e il riquadro restava così.
	# Dopo l'impaginazione si riporta all'altezza vera, che finisce poco sotto la barretta.
	_fit_to_content.call_deferred()


func _fit_to_content() -> void:
	if visible:
		reset_size()


func _make_body_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(PANEL_WIDTH - 28.0, 0.0)
	label.add_theme_color_override("font_color", COLOR_BODY)
	label.add_theme_font_size_override("font_size", 13)
	return label


# Tempo reale, non di gioco: il riquadro sparisce anche a gioco fermo.
func _process(delta: float) -> void:
	if not visible or _total <= 0.0:
		return
	# Mouse sopra il riquadro (2026-12-10, richiesta utente): il conto si ferma, così un consiglio lungo si legge con calma.
	if get_global_rect().has_point(get_global_mouse_position()):
		return
	_remaining -= delta
	_time_bar.value = clampf(_remaining / _total, 0.0, 1.0)
	if _remaining <= 0.0:
		_close_current()


func _close_current() -> void:
	_show_next()
