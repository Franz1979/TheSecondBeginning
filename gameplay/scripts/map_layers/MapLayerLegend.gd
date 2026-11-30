extends PanelContainer

# Legenda del layer della mappa acceso (2026-11-29, richiesta utente): piccolo riquadro in alto a sinistra, un quadratino
# di colore e una riga di testo per voce, dalla voce "legend" di MapLayerRegistry. Nascosta con "Nessuno" o con un layer
# senza legenda. Non blocca il mouse. Se il riquadro dei consigli (StrategicHintPanel, stesso angolo) è aperto, si mette
# sotto. Componente muto, costruito via codice; lo crea e lo aggiorna GameScene (_set_active_map_layer).

const LEFT_MARGIN := 16.0
const GAP := 8.0
const SWATCH_SIZE := 14.0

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
		_place()


func _place() -> void:
	var y := top_margin
	if hint_panel != null and is_instance_valid(hint_panel) and hint_panel.visible:
		y = hint_panel.position.y + hint_panel.size.y + GAP
	position = Vector2(LEFT_MARGIN, y)
