extends PanelContainer

# Legenda del layer della mappa acceso (2026-11-29, richiesta utente): piccolo riquadro in alto a sinistra, un quadratino
# di colore e una riga di testo per voce, dalla voce "legend" di MapLayerRegistry. Nascosta con "Nessuno" o con un layer
# senza legenda. Non blocca il mouse. Se il riquadro dei consigli (StrategicHintPanel, stesso angolo) è aperto, si mette
# sotto. Componente muto, costruito via codice; lo crea e lo aggiorna GameScene (_set_active_map_layer).

const LEFT_MARGIN := 16.0
const GAP := 8.0
const SWATCH_SIZE := 14.0
# Per percorso, non per nome di classe (come in MapLayerRegistry: la cache delle classi può non averlo ancora).
const _RESOURCE_OVERLAY := preload("res://gameplay/scripts/map_layers/ResourceLayerOverlay.gd")

# Distanza dall'alto e riquadro dei consigli da scavalcare: li imposta GameScene.
var top_margin: float = 16.0
var hint_panel: Control = null

var _title_label: Label
var _rows: VBoxContainer


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.11, 0.09, 0.85)
	style.border_color = Color(0.45, 0.42, 0.36)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 8.0
	add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 13)
	_title_label.add_theme_color_override("font_color", Color(0.94, 0.78, 0.35))
	box.add_child(_title_label)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 3)
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_rows)


# Mostra la legenda del layer (vuota = nascosta).
func show_layer(layer_id: String) -> void:
	for child in _rows.get_children():
		child.queue_free()
	var layer := MapLayerRegistry.get_layer(layer_id)
	# Legenda a spunte (2026-12-10, layer Risorse): righe dalle risorse presenti, rifatte quando cambiano (_process).
	_toggles_mode = bool(layer.get("legend_toggles", false))
	mouse_filter = Control.MOUSE_FILTER_STOP if _toggles_mode else Control.MOUSE_FILTER_IGNORE
	if _toggles_mode:
		_title_label.text = "%s %s" % [String(layer.get("icon", "")), tr(String(layer.get("name_key", "")))]
		_toggles_overlay = null
		_toggles_revision = -1
		_refresh_toggles()
		visible = true
		_place()
		return
	var entries: Array = layer.get("legend", [])
	if entries.is_empty():
		visible = false
		return
	_title_label.text = "%s %s" % [String(layer.get("icon", "")), tr(String(layer.get("name_key", "")))]
	for entry in entries:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var swatch := ColorRect.new()
		# Colore pieno: con la trasparenza della mappa sul fondo scuro alcuni non si distinguerebbero.
		swatch.color = Color(entry[0] as Color, 1.0)
		swatch.custom_minimum_size = Vector2(SWATCH_SIZE, SWATCH_SIZE)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(swatch)
		var label := Label.new()
		label.text = tr(String(entry[1]))
		label.add_theme_font_size_override("font_size", 12)
		label.add_theme_color_override("font_color", Color(0.86, 0.84, 0.79))
		row.add_child(label)
		_rows.add_child(row)
	# Un PanelContainer cresce col contenuto ma non si restringe da solo.
	size = Vector2.ZERO
	visible = true
	_place()


func _process(_delta: float) -> void:
	if visible:
		if _toggles_mode:
			_refresh_toggles()
		_place()


var _toggles_mode := false
var _toggles_overlay: Object = null
var _toggles_revision := -1


# Righe con la spunta, una per risorsa presente nella macrocella dell'overlay acceso (_RESOURCE_OVERLAY.active):
# rifatte solo se cambia l'overlay o il suo elenco delle risorse presenti.
func _refresh_toggles() -> void:
	var overlay = _RESOURCE_OVERLAY.active
	var revision: int = int(overlay.present_revision) if overlay != null else -2
	if overlay == _toggles_overlay and revision == _toggles_revision:
		return
	_toggles_overlay = overlay
	_toggles_revision = revision
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var names: Array[String] = overlay.present if overlay != null else ([] as Array[String])
	var hint_label := Label.new()
	hint_label.text = tr("map_legend_resources_none") if names.is_empty() else tr("map_legend_resources_hint")
	hint_label.add_theme_font_size_override("font_size", 11)
	hint_label.add_theme_color_override("font_color", Color(0.7, 0.68, 0.63))
	_rows.add_child(hint_label)
	for resource_name in names:
		_rows.add_child(_build_toggle_row(resource_name))
	size = Vector2.ZERO


# Riga cliccabile (2026-12-10, richiesta utente: la spunta dentro il quadratino colorato, senza casella a parte): spenta =
# quadratino scuro col bordo del colore e nome grigio; accesa = quadratino pieno con ✓ e nome chiaro. Clic su quadratino
# o nome.
func _build_toggle_row(resource_name: String) -> Control:
	var color := _RESOURCE_OVERLAY.color_of(resource_name)
	var shown: bool = _RESOURCE_OVERLAY.shown_resources.has(resource_name)
	var row := Button.new()
	row.flat = true
	row.focus_mode = Control.FOCUS_NONE
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	row.custom_minimum_size = Vector2(0, SWATCH_SIZE + 6.0)
	row.pressed.connect(func() -> void:
		_RESOURCE_OVERLAY.set_shown(resource_name, not _RESOURCE_OVERLAY.shown_resources.has(resource_name))
		_toggles_revision = -1)
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.add_child(box)
	var swatch := PanelContainer.new()
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	swatch.custom_minimum_size = Vector2(SWATCH_SIZE + 2.0, SWATCH_SIZE + 2.0)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var swatch_style := StyleBoxFlat.new()
	swatch_style.bg_color = Color(color, 1.0) if shown else Color(color.darkened(0.7), 0.6)
	swatch_style.border_color = Color(color, 1.0)
	swatch_style.set_border_width_all(2)
	swatch_style.set_corner_radius_all(3)
	swatch.add_theme_stylebox_override("panel", swatch_style)
	var check := Label.new()
	check.text = "✓" if shown else ""
	check.mouse_filter = Control.MOUSE_FILTER_IGNORE
	check.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	check.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	check.add_theme_font_size_override("font_size", 12)
	check.add_theme_color_override("font_color", Color(0.05, 0.05, 0.05))
	swatch.add_child(check)
	box.add_child(swatch)
	var label := Label.new()
	label.text = IconRegistry.get_resource_display_name(resource_name)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color(0.93, 0.91, 0.86) if shown else Color(0.62, 0.6, 0.56))
	box.add_child(label)
	# Il Button non prende la misura dai figli: larghezza minima dal nome.
	row.custom_minimum_size.x = SWATCH_SIZE + 14.0 + label.get_minimum_size().x
	return row


func _place() -> void:
	var y := top_margin
	if hint_panel != null and is_instance_valid(hint_panel) and hint_panel.visible:
		y = hint_panel.position.y + hint_panel.size.y + GAP
	position = Vector2(LEFT_MARGIN, y)
