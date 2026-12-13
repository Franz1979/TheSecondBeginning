class_name PieChart
extends Control

# Componente grafico a torta generico e riusabile (Step 6a del piano statistiche, 2026-09-06) —
# stesso principio di LineChart.gd: Control con _draw() immediate-mode, nessuna scena propria,
# nessuna logica di dominio, nessuna assunzione sui nomi/tipi delle chiavi (str(key) generico —
# oggi fasce d'età come chiavi String, domani cause di morte, qualunque altra distribuzione
# categorica futura senza toccare questo file). Riceve un Dictionary chiave->valore numerico via
# set_data() e disegna una torta con una fetta per chiave, proporzionale al valore sul totale.
#
# Layout: torta a sinistra (quadrata, centrata verticalmente) + legenda a destra (un rigo per
# chiave: quadratino colore + "chiave: valore (percentuale%)") — preferito a etichette incollate
# sul bordo di ogni fetta, che con fette piccole si accavallerebbero o uscirebbero illeggibili.

const PALETTE := [
	Color(0.35, 0.65, 0.95, 1.0),
	Color(0.95, 0.55, 0.35, 1.0),
	Color(0.45, 0.85, 0.55, 1.0),
	Color(0.85, 0.45, 0.85, 1.0),
	Color(0.95, 0.85, 0.35, 1.0),
	Color(0.55, 0.55, 0.95, 1.0),
	Color(0.95, 0.45, 0.55, 1.0),
	Color(0.45, 0.85, 0.85, 1.0),
]

const PLACEHOLDER_COLOR := Color(0.6, 0.6, 0.6, 1.0)
const LABEL_COLOR := Color(0.85, 0.85, 0.85, 1.0)
const LABEL_FONT_SIZE: int = 11
const LEGEND_SWATCH_SIZE: float = 10.0
const LEGEND_ROW_HEIGHT: float = 16.0
const PADDING: float = 8.0
# Nota opzionale sotto la legenda (set_footer): staccata da una riga sottile, più piccola e tenue della legenda.
const FOOTER_COLOR := Color(0.6, 0.6, 0.6, 1.0)
const FOOTER_SEPARATOR_COLOR := Color(0.5, 0.5, 0.5, 0.5)
const FOOTER_FONT_SIZE: int = 9
const FOOTER_GAP: float = 6.0

# Legenda sotto la torta invece che a destra (2026-12-12, torte del Prestigio affiancate in una riga): torta centrata
# in alto, larga al massimo LEGEND_BELOW_PIE_DIAMETER, righe di legenda sotto. Da impostare prima di set_data.
const LEGEND_BELOW_PIE_DIAMETER: float = 110.0
@export var legend_below: bool = false

var _data: Dictionary = {}
var _footer_text: String = ""


func _ready() -> void:
	custom_minimum_size = Vector2(0, 140)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


# Sostituisce interamente i dati mostrati e ridisegna — unico metodo pubblico, stesso principio di
# LineChart.set_data(). `data` può essere vuoto o avere tutti i valori a zero: entrambi i casi
# sono gestiti in _draw() senza eccezioni/divisioni per zero (vedi il controllo su `total` sotto).
func set_data(data: Dictionary) -> void:
	_data = data
	_update_minimum_height()
	queue_redraw()


# Testo secondario disegnato sotto la legenda, separato da una riga sottile ("" = nessuna nota).
# Nessuna logica di dominio: il chiamante decide cosa scriverci.
func set_footer(text: String) -> void:
	_footer_text = text
	_update_minimum_height()
	queue_redraw()


# Altezza minima abbastanza per legenda + nota, mai sotto i 140 di base.
func _update_minimum_height() -> void:
	var needed := PADDING * 2.0 + _data.size() * LEGEND_ROW_HEIGHT
	if legend_below:
		needed += LEGEND_BELOW_PIE_DIAMETER + PADDING
	if _footer_text != "":
		needed += FOOTER_GAP * 2.0 + FOOTER_FONT_SIZE
	custom_minimum_size.y = maxf(140.0, needed)


func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var font := ThemeDB.fallback_font

	var keys := _data.keys()
	var total := 0.0
	for key in keys:
		total += maxf(float(_data[key]), 0.0)

	# Nessuna chiave, o tutte a zero (es. fasce d'età prima che esista un solo individuo) —
	# stesso placeholder di LineChart con zero punti, nessuna torta vuota disegnata.
	if keys.is_empty() or total <= 0.0:
		_draw_placeholder_text(font, "Dati insufficienti")
		# La nota resta visibile anche senza torta (es. solo vie di passaggio, nessun edificio contato).
		_draw_footer(font, PADDING, size.y - PADDING - FOOTER_GAP * 1.5 - FOOTER_FONT_SIZE)
		return

	# Torta = quadrato a sinistra (mai più larga della metà del Control, mai più alta dell'altezza
	# disponibile) — il resto della larghezza è per la legenda.
	var pie_diameter := minf(size.y - PADDING * 2.0, size.x * 0.5)
	var pie_radius := pie_diameter * 0.5
	var pie_center := Vector2(PADDING + pie_radius, size.y * 0.5)
	var legend_x := PADDING + pie_diameter + PADDING * 2.0
	var legend_y := PADDING
	if legend_below:
		pie_diameter = minf(LEGEND_BELOW_PIE_DIAMETER, size.x - PADDING * 2.0)
		pie_radius = pie_diameter * 0.5
		pie_center = Vector2(size.x * 0.5, PADDING + pie_radius)
		legend_x = PADDING
		legend_y = PADDING * 2.0 + pie_diameter

	var start_angle := -PI / 2.0 # ore 12, prima fetta verso l'alto, poi in senso orario
	var color_index := 0
	for key in keys:
		var value := maxf(float(_data[key]), 0.0)
		var fraction := value / total
		var color: Color = PALETTE[color_index % PALETTE.size()]
		color_index += 1
		if value > 0.0:
			var slice_angle := fraction * TAU
			_draw_pie_slice(pie_center, pie_radius, start_angle, slice_angle, color)
			start_angle += slice_angle
		# Riga di legenda comunque disegnata anche per una chiave a valore 0 (es. una fascia d'età
		# senza individui) — stesso principio già seguito da StatisticsPanel per le cause di morte:
		# una categoria a zero compare comunque, invece di sparire silenziosamente dalla lista.
		legend_y = _draw_legend_row(font, legend_x, legend_y, color, key, value, fraction)
	_draw_footer(font, legend_x, legend_y)


func _draw_footer(font: Font, x: float, y: float) -> void:
	if _footer_text == "":
		return
	var line_y := y + FOOTER_GAP * 0.5
	draw_line(Vector2(x, line_y), Vector2(size.x - PADDING, line_y), FOOTER_SEPARATOR_COLOR, 1.0)
	draw_string(
		font, Vector2(x, line_y + FOOTER_GAP + FOOTER_FONT_SIZE), _footer_text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, FOOTER_FONT_SIZE, FOOTER_COLOR
	)


func _draw_pie_slice(center: Vector2, radius: float, start_angle: float, slice_angle: float, color: Color) -> void:
	# Densità dell'arco proporzionale all'ampiezza della fetta (8 segmenti/radiante) — una fetta
	# piccola non ha bisogno di tanti segmenti quanto una quasi intera.
	var segments := maxi(1, int(ceil(absf(slice_angle) * 8.0)))
	var points := PackedVector2Array()
	points.append(center)
	for i in range(segments + 1):
		var angle := start_angle + slice_angle * (float(i) / float(segments))
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	draw_colored_polygon(points, color)


func _draw_legend_row(font: Font, x: float, y: float, color: Color, key: Variant, value: float, fraction: float) -> float:
	draw_rect(Rect2(x, y, LEGEND_SWATCH_SIZE, LEGEND_SWATCH_SIZE), color)
	var label_text := "%s: %s (%.0f%%)" % [str(key), _format_value(value), fraction * 100.0]
	draw_string(
		font, Vector2(x + LEGEND_SWATCH_SIZE + 4.0, y + LEGEND_SWATCH_SIZE), label_text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_FONT_SIZE, LABEL_COLOR
	)
	return y + LEGEND_ROW_HEIGHT


# Interi senza decimali (il caso comune: conteggi) — stessa funzione/motivo di LineChart._format_value.
func _format_value(value: float) -> String:
	if is_equal_approx(value, round(value)):
		return str(int(round(value)))
	return "%.1f" % value


func _draw_placeholder_text(font: Font, text: String) -> void:
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_FONT_SIZE)
	draw_string(font, (size - text_size) / 2.0, text, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_FONT_SIZE, PLACEHOLDER_COLOR)
