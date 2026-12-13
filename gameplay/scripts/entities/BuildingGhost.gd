class_name BuildingGhost
extends Node2D

# Anteprima visiva "fantasma" di un edificio che segue il mouse — per ora SOLO estetica, nessuna
# azione di piazzamento reale (vedi BuildBar/GameScene: nessun sistema di materiali/spazio libero/
# tech esiste ancora, vedi discussione con l'utente). Disegna una capanna TONDA dentro un recinto
# TONDO — "una o dentro una O" — vista DALL'ALTO (non più pareti+tetto di profilo, primo tentativo
# scartato il 2026-08-30 quando è arrivata la richiesta di orientare la porta: di profilo la
# rotazione non si potrebbe leggere a schermo; poi resa tonda con recinto quadrato, poi anche il
# recinto reso tondo — stessa richiesta, coerente con la discussione sul diametro realistico di
# una capanna preistorica). La porta è un vero RITAGLIO a V nel cerchio (non una toppa colorata
# sopra, vedi _hut_polygon: il poligono della capanna segue il cerchio tranne nel punto della
# porta, dove rientra fino all'apice invece di seguire l'arco). Centrato sullo stesso punto di
# ancoraggio (0,0) = il "terreno" sotto il mouse. Semitrasparente apposta per leggersi chiaramente
# come anteprima, non un edificio già piazzato.
#
# Nodo puro (Node2D + _draw(), niente MultiMesh: qui ne esiste sempre e solo UNA istanza alla
# volta, a differenza degli individui vegetali/animali dove il MultiMesh serve a evitare migliaia
# di draw call). Posizione aggiornata dal chiamante (GameScene) ogni frame mentre il piazzamento è
# attivo — questo nodo non legge da solo il mouse, resta muto sul "quando", si limita a sapere
# "come disegnarsi". `rotation_dir` invece è impostato dal chiamante solo al tasto R (vedi
# GameScene._unhandled_input), non ogni frame.
#
# Secondo tipo, Pebble Circle (2026-09-07, richiesta utente) — building_type_name (sotto) dice quale
# sagoma disegnare: "hut" (default, comportamento invariato) resta la capanna descritta sopra,
# "pebble_circle" disegna invece un anello di massi grezzi senza porta/rotazione (vedi
# _draw_pebble_circle). Stesso nodo/stesso ciclo di vita per entrambi, nessun sottotipo di classe.

const COLOR := Color(0.55, 0.42, 0.28, 0.75)
const OUTLINE_COLOR := Color(0.3, 0.22, 0.12, 0.85)
const FENCE_COLOR := Color(0.45, 0.35, 0.2, 0.75)

# Palette alternativa quando is_buildable è false (terreno non edificabile — vedi GameScene.
# _is_position_buildable) — stessa forma, solo tinta rossa al posto del marrone, stessa alpha di
# semitrasparenza della controparte sopra.
const INVALID_COLOR := Color(0.75, 0.15, 0.15, 0.75)
const INVALID_OUTLINE_COLOR := Color(0.4, 0.05, 0.05, 0.85)
const INVALID_FENCE_COLOR := Color(0.65, 0.15, 0.15, 0.75)

const HUT_RADIUS: float = 2.5
const OUTLINE_WIDTH: float = 0.6
const FENCE_RADIUS: float = 4.0
const FENCE_WIDTH: float = 0.4
const GATE_LENGTH: float = 1.5
const DOOR_NOTCH_HALF_WIDTH: float = 1.0
const DOOR_NOTCH_DEPTH: float = 1.3
const CIRCLE_SEGMENTS: int = 24

# Pebble Circle — stessa palette/geometria di MicroCellRenderer._draw_pebble_circle (duplicata
# apposta, stesso principio già in uso per la capanna), qui però anche con la variante rossa "non
# edificabile" (PEBBLE_CIRCLE_INVALID_COLOR), che l'edificio già piazzato non ha bisogno di avere.
# RIVISTA (2026-09-07, richiesta utente: "le pietre sono tutte uguali e sembrano sfocate") — non
# più cerchi perfetti ma poligoni irregolari (vedi _draw_pebble_circle/_pebble_blob_polygon sotto),
# stessa identica logica di MicroCellRenderer (duplicata, non condivisa: vedi commento in testa al
# file) così l'anteprima e l'edificio finito mostrano esattamente la stessa sagoma per sassolino.
# RITARATA 2026-09-12 (rename Stone Circle -> Pebble Circle, richiesta utente — sassolini più
# piccoli e più numerosi) — STESSI valori di MicroCellRenderer, mai lasciati disallineare.
const PEBBLE_CIRCLE_COLOR := Color(0.60, 0.58, 0.54, 0.75)
const PEBBLE_CIRCLE_OUTLINE_COLOR := Color(0.24, 0.22, 0.19, 0.85)
const PEBBLE_CIRCLE_INVALID_COLOR := Color(0.75, 0.15, 0.15, 0.75)
const PEBBLE_CIRCLE_INVALID_OUTLINE_COLOR := Color(0.4, 0.05, 0.05, 0.85)
const PEBBLE_CIRCLE_OUTLINE_WIDTH: float = 0.5
const PEBBLE_CIRCLE_RING_RADIUS: float = 4.0
const PEBBLE_CIRCLE_PEBBLE_RADIUS: float = 0.45
const PEBBLE_CIRCLE_PEBBLE_COUNT: int = 14
const PEBBLE_CIRCLE_BLOB_VERTEX_COUNT: int = 8

# Deposit Site (2026-09-08, richiesta utente) — "sito di deposito", a disegno una chiazza di terra
# battuta SQUADRATA (2026-09-08, revisione richiesta utente: "molto più squadrato", non un quadrato
# perfetto però): nessuna porta/recinto/rotazione (has_door=false, come lo Pebble Circle). Un solo
# poligono a raggio-per-vertice in "norma del massimo" (vedi _deposit_site_polygon: r(angolo) =
# metà-lato / max(|cos|,|sin|), che traccia esattamente un quadrato quando il jitter è 1) più un
# lieve jitter per vertice — stesso principio "blob" già in uso per i sassolini dello Pebble Circle, ma
# qui la funzione radiale di base è quadrata invece che circolare. Seed fisso: a differenza dello
# Pebble Circle questo tipo non è unico, ma la forma identica tra istanze è lo stesso comportamento
# già accettato per la capanna, sempre identica a se stessa.
const DEPOSIT_SITE_COLOR := Color(0.42, 0.34, 0.24, 0.75)
const DEPOSIT_SITE_OUTLINE_COLOR := Color(0.24, 0.18, 0.12, 0.85)
const DEPOSIT_SITE_INVALID_COLOR := Color(0.75, 0.15, 0.15, 0.75)
const DEPOSIT_SITE_INVALID_OUTLINE_COLOR := Color(0.4, 0.05, 0.05, 0.85)
const DEPOSIT_SITE_OUTLINE_WIDTH: float = 0.5
# 4.5 (2026-09-08, richiesta utente: "allarga ancora di più, quasi ad occupare tutta la microcella")
# — la microcella è larga CELL_SIZE=10 (MicroCellRenderer), quindi mezza cella = 5: 4.5 lascia un
# margine minimo prima del bordo anche col jitter massimo (vedi DepositSiteShape: lati irregolari spostati al più di 0.05 × semilato verso l esterno).
const DEPOSIT_SITE_HALF_SIDE: float = 4.5
# Sagoma con angoli smussati diversamente da DepositSiteShape.build_polygon (2026-09-19, richiesta
# utente) — il vecchio poligono a 8 vertici con jitter (DEPOSIT_SITE_VERTEX_COUNT) non esiste più.

# Dal 2026-10-03 questi colori valgono per l'anteprima della tenda di pelli (TentShapes.draw_hide_tent, il disegno che
# prima avevano entrambe le tende); la tenda di rami ha il proprio disegno (TentShapes.draw_stick_tent). Storia:
# Stick Tent (2026-09-12, richiesta utente — collegamento UI/rendering: il .tres/BuildingRules
# esistevano già da un giro precedente, ma non era ancora disegnabile né come ghost né come
# edificio piazzato) — placeholder semplice: cerchio pieno color paglia/marrone chiaro, PIÙ PICCOLO
# del corpo della capanna (HUT_RADIUS=2.5, qui 2.0), SENZA recinto (nessun recinto in stick_tent.
# tres) — "distinguibile da Hut, coerente con tier inferiore" (richiesta utente): forma più
# semplice/più piccola, nessun dettaglio (recinto, ritaglio porta vero) che la capanna invece ha.
# has_door RESTA vero (default di BuildingRules, mai impostato a false in stick_tent.tres — a
# differenza di pebble_circle/deposit_site, che lo mettono esplicitamente a false): la rotazione
# (tasto R) è quindi significativa anche per questo tipo. BUGFIX (2026-09-12, richiesta utente —
# "has_door è vero ma non si vede la porta"): PRIMA di questo passo il ramo stick_tent ignorava del
# tutto `rotation_dir`, disegnando sempre lo stesso cerchio simmetrico indipendentemente
# dall'orientamento — corretto sotto con un piccolo TRIANGOLO (non un vero ritaglio come la
# capanna, coerente con la semplicità del resto della forma) sul bordo del cerchio, nel verso della
# porta.
const STICK_TENT_COLOR := Color(0.78, 0.62, 0.32, 0.75)
const STICK_TENT_OUTLINE_COLOR := Color(0.45, 0.32, 0.15, 0.85)
const STICK_TENT_INVALID_COLOR := Color(0.75, 0.15, 0.15, 0.75)
const STICK_TENT_INVALID_OUTLINE_COLOR := Color(0.4, 0.05, 0.05, 0.85)
# Geometria, porta (triangolino scuro, sempre opaco) e disegno della tenda di rami: TentShapes (dal 2026-10-03, lo
# stesso disegno della mappa). Qui restano i colori dell'anteprima della tenda di pelli.

# Quale sagoma disegnare — valorizzato da GameScene._on_build_submenu_action_pressed subito dopo
# la creazione (2026-09-07, richiesta utente, Pebble Circle): prima di questo passo l'unico tipo
# esistente (hut) rendeva superfluo dirlo esplicitamente a questo nodo. Default "hut" per lo stesso
# motivo (comportamento invariato se mai lasciato non impostato).
var building_type_name: String = "hut"

# Aggiornato da GameScene ogni frame insieme alla posizione (vedi _is_position_buildable) — questo
# nodo resta comunque muto sul PERCHÉ (acqua/fiume/pietra/fuori mappa), sa solo "disegnami di
# rosso oppure no". Setter con guard+queue_redraw: senza, ridisegnerebbe ad ogni frame anche
# quando il valore non cambia (il chiamante lo scrive ogni frame, non solo ai cambi di stato).
var is_buildable: bool = true:
	set(value):
		if is_buildable == value:
			return
		is_buildable = value
		queue_redraw()

# Orientamento corrente della porta — SOUTH di default (verso il basso/il player), cambiato solo
# dal tasto R (GameScene._unhandled_input chiama rotate_clockwise), mai ogni frame come position.
# Il valore al momento del piazzamento diventa Building.rotation (vedi GameScene._place_building_at).
var rotation_dir: GameTypes.Direction = GameTypes.Direction.SOUTH:
	set(value):
		if rotation_dir == value:
			return
		rotation_dir = value
		queue_redraw()


# Freccia chiara fuori dal lato della porta (2026-10-04, richiesta utente — scelta dell'orientamento nel miglioramento):
# l'anteprima sta ferma sopra l'edificio di partenza (es. la terra battuta del sito di deposito), dove la porta scura
# si confonde col terreno; sul prato del piazzamento non serve, quindi spenta di default. Accanto, il segno della
# rotazione (_draw_rotate_hint).
const DOOR_MARKER_FILL := Color(0.98, 0.93, 0.75, 1.0)
const DOOR_MARKER_OUTLINE := Color(0.25, 0.18, 0.10, 1.0)
const DOOR_MARKER_BASE: float = 3.4
const DOOR_MARKER_TIP: float = 4.7
const DOOR_MARKER_HALF_WIDTH: float = 1.1
const DOOR_MARKER_OUTLINE_WIDTH: float = 0.3

var show_door_marker: bool = false:
	set(value):
		if show_door_marker == value:
			return
		show_door_marker = value
		queue_redraw()


# Anteprima di un edificio lineare (2026-10-04 — vallo, generalizzato): lati collegati, lati da tagliare (vicini ad
# angolo) e scostamento dal punto del mouse al centro della microcella, scritti da GameScene._sync_linear_ghost a ogni
# fotogramma; ridisegno solo quando cambiano.
var _linear_mask: int = LinearShape.STRAIGHT_MASK
var _linear_clip: int = 0
var _linear_offset: Vector2 = Vector2.ZERO
# Cancello (2026-12-03): true se il verso del varco lo sceglie la R (GateShape.axis_from_rotation); lo scrive GameScene.
var gate_axis_from_rotation: bool = false


func set_linear_preview(neighbor_mask: int, clip_mask: int, offset: Vector2) -> void:
	if neighbor_mask == _linear_mask and clip_mask == _linear_clip and offset.is_equal_approx(_linear_offset):
		return
	_linear_mask = neighbor_mask
	_linear_clip = clip_mask
	_linear_offset = offset
	queue_redraw()


# Rettangolo dell'edificio (2026-10-17, docs/design/building_footprint.md): il fantasma sta già al suo centro
# (sync_footprint_preview, per ogni edificio); qui misura in pixel e punto a metà del lato della porta rispetto al
# centro (Vector2.INF = nessuna porta), usati dalle sagome dei grandi. `_footprint_offset` resta a zero.
var _footprint_offset: Vector2 = Vector2.ZERO
var _footprint_rect_px: Vector2 = Vector2.ZERO
var _footprint_door_px: Vector2 = Vector2.INF


# Aggancio alla griglia (2026-10-17, ogni edificio): sposta il fantasma al centro del rettangolo col mouse (microcella
# `mouse_micro` nello spazio di `cell_container`) al centro — per un 1x1 il centro della microcella — porta compresa.
func sync_footprint_preview(cell_container: Node2D, mouse_micro: Vector2i, rules: BuildingRules) -> void:
	var rect_size := BuildingFootprint.size(rules, rotation_dir)
	var anchor := BuildingFootprint.anchor_from_center(mouse_micro, rules, rotation_dir)
	var center: Vector2 = cell_container.to_global((Vector2(anchor) + Vector2(rect_size) / 2.0) * MicroCellRenderer.CELL_SIZE)
	var door_px: Vector2 = Vector2.INF
	if rules.has_door:
		door_px = BuildingFootprint.door_edge_offset(rules, rotation_dir) * MicroCellRenderer.CELL_SIZE
	global_position = center
	_set_water_band_preview(anchor, rect_size)
	set_footprint_preview(Vector2.ZERO, Vector2(rect_size) * MicroCellRenderer.CELL_SIZE, door_px)


# Alone azzurro della fascia della sete (2026-11-29, richiesta utente): per gli edifici dell'acqua
# (WaterJarService.gives_water_band) il rettangolo fin dove non si perde acqua, tagliato al bordo della macrocella, in
# pixel rispetto al centro del fantasma. Vuoto per gli altri edifici.
const WATER_BAND_FILL := Color(0.45, 0.85, 1.0, 0.18)
const WATER_BAND_BORDER := Color(0.45, 0.85, 1.0, 0.75)
const WATER_BAND_BORDER_WIDTH: float = 1.5
var _water_band_px: Rect2 = Rect2()


func _set_water_band_preview(anchor: Vector2i, rect_size: Vector2i) -> void:
	var band_px := Rect2()
	if WaterJarService.gives_water_band(building_type_name):
		var band := WaterJarService.water_band_rect(Rect2i(anchor, rect_size))
		var px := float(MicroCellRenderer.CELL_SIZE)
		var center := Vector2(anchor) + Vector2(rect_size) / 2.0
		band_px = Rect2((Vector2(band.position) - center) * px, Vector2(band.size) * px)
	if band_px != _water_band_px:
		_water_band_px = band_px
		queue_redraw()


# Il velo resta fuori dall'ingombro (2026-11-29, richiesta utente: sopra il verde/rosso nascondeva la freccia della porta).
func _draw_water_band() -> void:
	if _water_band_px.size == Vector2.ZERO:
		return
	for piece in band_ring(_water_band_px, Rect2(-_footprint_rect_px / 2.0, _footprint_rect_px)):
		draw_rect(piece, WATER_BAND_FILL)
	draw_rect(_water_band_px, WATER_BAND_BORDER, false, WATER_BAND_BORDER_WIDTH)


# I quattro pezzi di `outer` attorno a `inner` (contenuto in outer): sopra e sotto a tutta larghezza, ai lati alti quanto
# inner. Pezzi vuoti scartati. Usata anche da PlacementGhost3D.
static func band_ring(outer: Rect2, inner: Rect2) -> Array[Rect2]:
	var pieces: Array[Rect2] = []
	for piece in [
		Rect2(outer.position.x, outer.position.y, outer.size.x, inner.position.y - outer.position.y),
		Rect2(outer.position.x, inner.end.y, outer.size.x, outer.end.y - inner.end.y),
		Rect2(outer.position.x, inner.position.y, inner.position.x - outer.position.x, inner.size.y),
		Rect2(inner.end.x, inner.position.y, outer.end.x - inner.end.x, inner.size.y),
	]:
		if piece.size.x > 0.0 and piece.size.y > 0.0:
			pieces.append(piece)
	return pieces


func set_footprint_preview(offset: Vector2, rect_px: Vector2, door_px: Vector2) -> void:
	if offset.is_equal_approx(_footprint_offset) and rect_px.is_equal_approx(_footprint_rect_px) and door_px == _footprint_door_px:
		return
	_footprint_offset = offset
	_footprint_rect_px = rect_px
	_footprint_door_px = door_px
	queue_redraw()


# Angolo del guado di pietre sotto il mouse (2026-11-04, StreamMicrocellService.ford_angle), scritto da
# GameScene._sync_footprint_ghost a ogni fotogramma; ridisegno solo quando cambia.
var _stream_crossing_angle: float = 0.0


func set_stream_crossing_angle(angle: float) -> void:
	if is_equal_approx(angle, _stream_crossing_angle):
		return
	_stream_crossing_angle = angle
	queue_redraw()


# Guado sul gradino diagonale (2026-11-28, GameScene._sync_ford_span_ghost): la fila sulle due microcelle in microcelle della
# cella (letta anche dal 3D) e il suo centro in coordinate della sagoma; vuota = guado su un tratto solo.
var _ford_span := PackedVector2Array()
var _ford_span_offset := Vector2.ZERO


func set_ford_span(span: PackedVector2Array, offset: Vector2) -> void:
	if span == _ford_span and offset.is_equal_approx(_ford_span_offset):
		return
	_ford_span = span
	_ford_span_offset = offset
	queue_redraw()


# Roccia dipinta (2026-12-13, GameScene._sync_footprint_ghost): le rocce che il clic prenderebbe, in microcelle rispetto a
# quella sotto il mouse (dove sta il fantasma). Vuoto = nessun gruppo (non è una roccia intera): resta la sola microcella.
var _rock_cells: Array[Vector2i] = []
const ROCK_OUTCROP_FILL := Color(0.80, 0.42, 0.18, 0.45)
const ROCK_OUTCROP_BORDER := Color(0.55, 0.24, 0.08, 0.9)
const ROCK_OUTCROP_BORDER_WIDTH: float = 0.6


func set_rock_cells(offsets: Array[Vector2i]) -> void:
	if offsets == _rock_cells:
		return
	_rock_cells = offsets.duplicate()
	queue_redraw()


# Un quadrato per roccia del gruppo: ocra se il piazzamento va bene, rosso se no (anche quando le rocce sono troppo poche).
func _draw_rock_outcrop() -> void:
	var px := float(MicroCellRenderer.CELL_SIZE)
	var cells: Array[Vector2i] = _rock_cells
	if cells.is_empty():
		cells = [Vector2i.ZERO]
	var fill := ROCK_OUTCROP_FILL if is_buildable else INVALID_COLOR
	var border := ROCK_OUTCROP_BORDER if is_buildable else INVALID_OUTLINE_COLOR
	for offset in cells:
		var rect := Rect2((Vector2(offset) - Vector2(0.5, 0.5)) * px, Vector2(px, px))
		draw_rect(rect, fill)
		draw_rect(rect, border, false, ROCK_OUTCROP_BORDER_WIDTH)


# Palizzata e cancello (2026-10-25, richiesta utente — servivano due R per ribaltarli): salta le direzioni che sul pezzo
# corrente si disegnano uguali a quella attuale (sui pezzi dritti ne restano due, sugli angoli tutte e quattro).
func rotate_clockwise() -> void:
	# Guado di pietre (2026-11-04, richiesta utente): si orienta da solo sul ruscello, la R non ha effetto.
	if building_type_name == PlaceholderBuildingShapes.STONE_FORD_TYPE:
		return
	var next: int = (rotation_dir + 1) % 4
	if LinearShapes.has_side(building_type_name):
		# Cancello senza cinta né strada accanto (2026-12-03): la R gira anche il varco, quindi nessuna direzione si salta.
		if gate_axis_from_rotation:
			rotation_dir = next
			return
		var current := LinearShapes.side_signature(building_type_name, _linear_mask, PalisadeShape.side_vector(rotation_dir))
		for i in range(3):
			if LinearShapes.side_signature(building_type_name, _linear_mask, PalisadeShape.side_vector(next)) != current:
				break
			next = (next + 1) % 4
	rotation_dir = next


func _draw() -> void:
	_draw_water_band()
	_draw_shape()
	if show_door_marker:
		_draw_door_marker()


func _draw_door_marker() -> void:
	var forward := _direction_vector(rotation_dir)
	var side := Vector2(-forward.y, forward.x)
	var points := PackedVector2Array([
		forward * DOOR_MARKER_BASE + side * DOOR_MARKER_HALF_WIDTH,
		forward * DOOR_MARKER_TIP,
		forward * DOOR_MARKER_BASE - side * DOOR_MARKER_HALF_WIDTH,
	])
	draw_colored_polygon(points, DOOR_MARKER_FILL)
	var outline := points.duplicate()
	outline.append(points[0])
	draw_polyline(outline, DOOR_MARKER_OUTLINE, DOOR_MARKER_OUTLINE_WIDTH, true)
	_draw_rotate_hint(forward * ROTATE_HINT_FORWARD + side * ROTATE_HINT_SIDE)


# Segno della rotazione (2026-10-04, richiesta utente): freccia curva in senso orario con la lettera R, accanto alla
# freccia della porta, al posto di un testo sulla mappa. Tutto a tratti (anche la R): resta nitido a ogni zoom, dove un
# testo di pochi pixel sarebbe sfocato. La lettera resta dritta qualunque sia l'orientamento.
const ROTATE_HINT_FORWARD: float = 4.2
const ROTATE_HINT_SIDE: float = 3.6
const ROTATE_HINT_BG := Color(0.0, 0.0, 0.0, 0.45)
const ROTATE_HINT_BG_RADIUS: float = 1.8
const ROTATE_HINT_ARC_RADIUS: float = 1.35
const ROTATE_HINT_ARC_START: float = -PI * 0.35
const ROTATE_HINT_ARC_SWEEP: float = PI * 1.5
const ROTATE_HINT_ARROW_SIZE: float = 0.55
const ROTATE_HINT_WIDTH: float = 0.22

func _draw_rotate_hint(center: Vector2) -> void:
	draw_circle(center, ROTATE_HINT_BG_RADIUS, ROTATE_HINT_BG)
	var end_angle: float = ROTATE_HINT_ARC_START + ROTATE_HINT_ARC_SWEEP
	draw_arc(center, ROTATE_HINT_ARC_RADIUS, ROTATE_HINT_ARC_START, end_angle, 16, DOOR_MARKER_FILL, ROTATE_HINT_WIDTH, true)
	# Punta della freccia alla fine dell'arco, lungo la tangente (verso orario: angolo crescente con y verso il basso).
	var tip := center + Vector2(cos(end_angle), sin(end_angle)) * ROTATE_HINT_ARC_RADIUS
	var tangent := Vector2(-sin(end_angle), cos(end_angle))
	var normal := Vector2(cos(end_angle), sin(end_angle))
	draw_colored_polygon(PackedVector2Array([
		tip + tangent * ROTATE_HINT_ARROW_SIZE,
		tip - tangent * ROTATE_HINT_ARROW_SIZE * 0.3 + normal * ROTATE_HINT_ARROW_SIZE * 0.6,
		tip - tangent * ROTATE_HINT_ARROW_SIZE * 0.3 - normal * ROTATE_HINT_ARROW_SIZE * 0.6,
	]), DOOR_MARKER_FILL)
	# Lettera R: asta, occhiello, gamba.
	var r := func(x: float, y: float) -> Vector2: return center + Vector2(x, y)
	draw_line(r.call(-0.35, -0.6), r.call(-0.35, 0.6), DOOR_MARKER_FILL, ROTATE_HINT_WIDTH, true)
	draw_polyline(PackedVector2Array([
		r.call(-0.35, -0.6), r.call(0.1, -0.6), r.call(0.3, -0.45), r.call(0.3, -0.15), r.call(0.1, 0.0), r.call(-0.35, 0.0),
	]), DOOR_MARKER_FILL, ROTATE_HINT_WIDTH, true)
	draw_line(r.call(0.0, 0.0), r.call(0.38, 0.6), DOOR_MARKER_FILL, ROTATE_HINT_WIDTH, true)


func _draw_shape() -> void:
	if building_type_name == "painted_rock":
		_draw_rock_outcrop()
		return
	# Smistamento per tipo (2026-09-07, richiesta utente, Pebble Circle) — nessuna porta/rotazione
	# da mostrare per questo tipo (has_door=false), quindi un ramo completamente separato invece di
	# infilare un altro if dentro la geometria della capanna sotto.
	if building_type_name == "pebble_circle":
		_draw_pebble_circle(PEBBLE_CIRCLE_COLOR if is_buildable else PEBBLE_CIRCLE_INVALID_COLOR,
			PEBBLE_CIRCLE_OUTLINE_COLOR if is_buildable else PEBBLE_CIRCLE_INVALID_OUTLINE_COLOR)
		return
	if building_type_name == "deposit_site":
		_draw_deposit_site(DEPOSIT_SITE_COLOR if is_buildable else DEPOSIT_SITE_INVALID_COLOR,
			DEPOSIT_SITE_OUTLINE_COLOR if is_buildable else DEPOSIT_SITE_INVALID_OUTLINE_COLOR)
		return
	# Tende (2026-10-03, scambio di aspetto — TentShapes, lo stesso disegno della mappa): la tenda di pelli con i colori
	# semitrasparenti/rossi di sempre, la tenda di rami semitrasparente o rossastra.
	if building_type_name == "hide_tent":
		TentShapes.draw_hide_tent(self, Vector2.ZERO, rotation_dir,
			STICK_TENT_COLOR if is_buildable else STICK_TENT_INVALID_COLOR,
			STICK_TENT_OUTLINE_COLOR if is_buildable else STICK_TENT_INVALID_OUTLINE_COLOR)
		return
	if building_type_name == "stick_tent":
		TentShapes.draw_stick_tent(self, Vector2.ZERO, rotation_dir, not is_buildable, STICK_TENT_COLOR.a)
		return
	# Capanna di stoccaggio (2026-10-03): lo stesso disegno della mappa, semitrasparente come le altre anteprime.
	if building_type_name == "storage_hut":
		StorageHutShape.draw(self, Vector2.ZERO, rotation_dir, not is_buildable, COLOR.a, StorageHutShape.MAP_SCALE)
		return
	# Deposito coperto (2026-10-04): lo spiazzo del sito di deposito con la tettoia della mappa, semitrasparente.
	if building_type_name == "covered_depot":
		_draw_deposit_site(DEPOSIT_SITE_COLOR if is_buildable else DEPOSIT_SITE_INVALID_COLOR,
			DEPOSIT_SITE_OUTLINE_COLOR if is_buildable else DEPOSIT_SITE_INVALID_OUTLINE_COLOR)
		CoveredDepotShape.draw_cover(self, Vector2.ZERO, not is_buildable, COLOR.a)
		return
	if building_type_name == "dirt_ground":
		_draw_dirt_ground(DIRT_GROUND_COLOR if is_buildable else DIRT_GROUND_INVALID_COLOR)
		return
	if building_type_name == "campfire":
		_draw_campfire(is_buildable)
		return
	# Edifici segnaposto (2026-09-26, richiesta utente) — stesso disegno provvisorio della mappa.
	# Vallo difensivo (2026-10-04): lo stesso disegno a pezzi della mappa, con i collegamenti ai pezzi esistenti e
	# centrato sulla microcella sotto il mouse (set_linear_preview, da GameScene._sync_linear_ghost).
	# Dal 2026-10-16 ogni tipo lineare (vallo, sentiero di ciottoli) passa da LinearShapes.
	if LinearShapes.has_shape(building_type_name):
		# Palizzata (2026-10-23): i pali verso la direzione scelta col tasto di rotazione.
		var outward := PalisadeShape.side_vector(rotation_dir) if LinearShapes.has_side(building_type_name) else Vector2.ZERO
		# Il cancello si mostra sempre aperto, così si vede da che parte si aprono le ante.
		LinearShapes.draw(self, building_type_name, _linear_offset, _linear_mask, not is_buildable, COLOR.a, 1.0, _linear_clip, true, outward, true)
		return
	if building_type_name == PlaceholderBuildingShapes.STONE_FORD_TYPE:
		if _ford_span.size() == 2:
			PlaceholderBuildingShapes.draw(
				self, building_type_name, _ford_span_offset, not is_buildable, 1.0, GameTypes.Direction.SOUTH,
				StreamMicrocellService.ford_span_angle(_ford_span),
				StreamMicrocellService.ford_span_half_length(_ford_span) / PlaceholderBuildingShapes.STONE_FORD_HALF_LENGTH
			)
			return
		PlaceholderBuildingShapes.draw(self, building_type_name, Vector2.ZERO, not is_buildable, 1.0, GameTypes.Direction.SOUTH, _stream_crossing_angle)
		return
	if PlaceholderBuildingShapes.TYPES.has(building_type_name):
		PlaceholderBuildingShapes.draw(self, building_type_name, Vector2.ZERO, not is_buildable, 1.0, rotation_dir)
		return
	# Campo con capanno (2026-11-15): lo stesso disegno della mappa; la rotazione sceglie l'angolo del capanno.
	if FieldShape.is_field_type(building_type_name):
		FieldShape.draw_type(self, building_type_name, Vector2.ZERO, rotation_dir, not is_buildable)
		return
	# Capanna del vestiario (2026-10-20): lo stesso disegno della mappa, semitrasparente.
	if building_type_name == ClothingHutShape.TYPE:
		ClothingHutShape.draw(self, Vector2.ZERO, rotation_dir, not is_buildable, COLOR.a)
		return
	# Capanna del guaritore (2026-10-25): lo stesso disegno della mappa, semitrasparente.
	if building_type_name == ChiefHutShape.TYPE:
		ChiefHutShape.draw(self, _footprint_offset, rotation_dir, not is_buildable, COLOR.a)
		return
	if building_type_name == HealerHutShape.TYPE:
		HealerHutShape.draw(self, Vector2.ZERO, rotation_dir, not is_buildable, COLOR.a)
		return
	# Capanna del trappoliere (2026-11-07): lo stesso disegno della mappa, semitrasparente.
	if building_type_name == TrapperHutShape.TYPE:
		TrapperHutShape.draw(self, Vector2.ZERO, rotation_dir, not is_buildable, COLOR.a)
		return
	# Tettoia delle gabbie (2026-11-12): lo stesso disegno della mappa, semitrasparente, gabbie vuote.
	if building_type_name == CageShelterShape.TYPE:
		CageShelterShape.draw(self, Vector2.ZERO, rotation_dir, not is_buildable, COLOR.a)
		return
	# Capanna del vasellaio (2026-11-03): lo stesso disegno della mappa, semitrasparente.
	if building_type_name == PotterHutShape.TYPE:
		PotterHutShape.draw(self, Vector2.ZERO, rotation_dir, not is_buildable, COLOR.a)
		return
	# Essiccatoio (2026-10-31): lo stesso disegno della mappa, semitrasparente.
	if building_type_name == DryingRackShape.TYPE:
		DryingRackShape.draw(self, Vector2.ZERO, rotation_dir, not is_buildable, COLOR.a)
		return
	# Affumicatoio (2026-10-23): lo stesso disegno della mappa, semitrasparente, senza fumo.
	if building_type_name == SmokehouseShape.TYPE:
		SmokehouseShape.draw(self, Vector2.ZERO, rotation_dir, not is_buildable, COLOR.a)
		return
	# Legnaia (2026-10-18, 2x1): lo stesso disegno della mappa, centrato sul rettangolo, semitrasparente.
	if building_type_name == WoodshedShape.TYPE:
		WoodshedShape.draw(self, _footprint_offset, rotation_dir, not is_buildable, COLOR.a)
		return
	# Appoggio per travois (2026-10-23): la staccionata vuota.
	if building_type_name == TravoisRackShape.TYPE:
		TravoisRackShape.draw(self, _footprint_offset, rotation_dir, 0, not is_buildable, COLOR.a)
		return
	# Pagliaio (2026-11-15): i trespoli vuoti.
	if building_type_name == HaystackShape.TYPE:
		HaystackShape.draw(self, _footprint_offset, 0, not is_buildable, COLOR.a)
		return
	# Tettoia dell'acqua (2026-11-06): pali e tetto, senza giare.
	if building_type_name == WaterShelterShape.TYPE:
		WaterShelterShape.draw(self, _footprint_offset, rotation_dir, [], not is_buildable, COLOR.a)
		return
	# Cerchio del consiglio (2026-10-26): lo stesso disegno della mappa sul rettangolo, semitrasparente.
	if building_type_name == CouncilCircleShape.TYPE or building_type_name == CouncilCircleShape.STAR_TYPE:
		CouncilCircleShape.draw(
			self, _footprint_offset, _footprint_rect_px, not is_buildable, COLOR.a, true, building_type_name == CouncilCircleShape.TYPE
		)
		return
	# Spiazzo delle feste (2026-10-17): lo stesso disegno della mappa sul rettangolo, semitrasparente.
	if building_type_name == FeastGroundShape.TYPE:
		FeastGroundShape.draw(self, _footprint_offset, _footprint_rect_px, not is_buildable, COLOR.a)
		return

	# Capanna dell'attrezzista (2026-09-24, richiesta utente): sagoma della capanna con riempimento
	# proprio e segno "attrezzi incrociati", vedi _draw_toolmaker_hut_mark sotto.
	var is_toolmaker_hut: bool = building_type_name == "toolmaker_hut"
	var color := (TOOLMAKER_HUT_COLOR if is_toolmaker_hut else COLOR) if is_buildable else INVALID_COLOR
	var outline_color := OUTLINE_COLOR if is_buildable else INVALID_OUTLINE_COLOR
	var fence_color := FENCE_COLOR if is_buildable else INVALID_FENCE_COLOR

	_draw_fence(fence_color, rotation_dir)
	var hut_points := _hut_polygon(rotation_dir)
	draw_colored_polygon(hut_points, color)
	# Riempie il ritaglio della porta col colore del bordo (vedi commento in
	# MicroCellRenderer._draw_buildings) invece di lasciarlo trasparente sul terreno sotto.
	draw_colored_polygon(
		PackedVector2Array([hut_points[0], hut_points[hut_points.size() - 1], hut_points[hut_points.size() - 2]]),
		outline_color
	)
	var outline_points := hut_points.duplicate()
	outline_points.append(hut_points[0])
	draw_polyline(outline_points, outline_color, OUTLINE_WIDTH)
	if is_toolmaker_hut and is_buildable:
		_draw_toolmaker_hut_mark()


# Capanna dell'attrezzista (2026-09-24, richiesta utente) — forma provvisoria, stessa geometria
# (duplicata apposta) di MicroCellRenderer._draw_toolmaker_hut_mark, in versione semitrasparente.
const TOOLMAKER_HUT_COLOR := Color(0.46, 0.40, 0.34, 0.75)
const TOOLMAKER_HUT_MARK_COLOR := Color(0.88, 0.84, 0.76, 0.85)
const TOOLMAKER_HUT_MARK_HALF_LENGTH: float = 1.3
const TOOLMAKER_HUT_MARK_WIDTH: float = 0.35
const TOOLMAKER_HUT_MARK_HEAD_RADIUS: float = 0.4

func _draw_toolmaker_hut_mark() -> void:
	for diagonal in [Vector2(1, -1), Vector2(-1, -1)]:
		var half: Vector2 = diagonal.normalized() * TOOLMAKER_HUT_MARK_HALF_LENGTH
		draw_line(-half, half, TOOLMAKER_HUT_MARK_COLOR, TOOLMAKER_HUT_MARK_WIDTH)
		draw_circle(half, TOOLMAKER_HUT_MARK_HEAD_RADIUS, TOOLMAKER_HUT_MARK_COLOR)


# Recinto: linea circolare CONTINUA con una vera apertura in corrispondenza della porta (stesso
# spicchio mancante di _hut_polygon) più una linea corta verso l'esterno sull'imbocco a simulare
# il cancello aperto — niente tratteggio (richiesta utente, 2026-08-30: leggeva come sfumature
# indistinte vicino alla capanna, non come un recinto). Stessa funzione (duplicata apposta, vedi
# commento in testa al file) di MicroCellRenderer._draw_building_fence.
func _draw_fence(color: Color, direction: GameTypes.Direction) -> void:
	var dir_vector := _direction_vector(direction)
	var gate_center_angle: float = dir_vector.angle()
	var gate_half_angle: float = DOOR_NOTCH_HALF_WIDTH / FENCE_RADIUS
	var start_angle: float = gate_center_angle + gate_half_angle
	var end_angle: float = gate_center_angle - gate_half_angle + TAU
	draw_arc(Vector2.ZERO, FENCE_RADIUS, start_angle, end_angle, CIRCLE_SEGMENTS, color, FENCE_WIDTH, true)

	var hinge_dir := Vector2(cos(start_angle), sin(start_angle))
	var hinge: Vector2 = hinge_dir * FENCE_RADIUS
	draw_line(hinge, hinge + hinge_dir * GATE_LENGTH, color, FENCE_WIDTH)


# Poligono della capanna: segue il cerchio di raggio HUT_RADIUS per quasi tutto il giro, tranne
# nello spicchio della porta (centrato sull'angolo di `direction`), dove rientra fino a un apice
# più vicino al centro (DOOR_NOTCH_DEPTH) — un vero ritaglio, non una toppa colorata sopra. Stessa
# funzione (duplicata apposta, vedi commento in testa al file) di
# MicroCellRenderer._building_hut_polygon, così l'anteprima e l'edificio finito mostrano la porta
# esattamente nello stesso punto una volta piazzato.
func _hut_polygon(direction: GameTypes.Direction) -> PackedVector2Array:
	var dir_vector := _direction_vector(direction)
	var door_center_angle: float = dir_vector.angle()
	var half_angle: float = DOOR_NOTCH_HALF_WIDTH / HUT_RADIUS
	var start_angle: float = door_center_angle + half_angle
	var sweep: float = TAU - half_angle * 2.0
	var points := PackedVector2Array()
	for i in range(CIRCLE_SEGMENTS + 1):
		var t: float = float(i) / float(CIRCLE_SEGMENTS)
		var angle: float = start_angle + sweep * t
		points.append(Vector2(cos(angle), sin(angle)) * HUT_RADIUS)
	points.append(dir_vector * (HUT_RADIUS - DOOR_NOTCH_DEPTH))
	return points


# Anello di sassolini attorno al punto di ancoraggio (0,0) — nessuna porta/rotazione da
# rispettare (has_door=false per questo tipo). Stessa funzione (duplicata apposta, stesso principio
# già in uso per la capanna) di MicroCellRenderer._draw_pebble_circle, così l'anteprima e l'edificio
# finito coincidono esattamente.
func _draw_pebble_circle(color: Color, outline_color: Color) -> void:
	for i in range(PEBBLE_CIRCLE_PEBBLE_COUNT):
		var angle: float = TAU * float(i) / float(PEBBLE_CIRCLE_PEBBLE_COUNT)
		var pebble_center := Vector2(cos(angle), sin(angle)) * PEBBLE_CIRCLE_RING_RADIUS
		var blob := _pebble_blob_polygon(pebble_center, i)
		draw_colored_polygon(blob, color)
		var outline := blob.duplicate()
		outline.append(blob[0])
		draw_polyline(outline, outline_color, PEBBLE_CIRCLE_OUTLINE_WIDTH)


# Stessa identica logica (duplicata apposta) di MicroCellRenderer._pebble_blob_polygon — vedi lì per
# il perché del seed deterministico per indice invece che per posizione/randf() globale.
func _pebble_blob_polygon(center: Vector2, seed_index: int) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_index
	var pebble_radius: float = PEBBLE_CIRCLE_PEBBLE_RADIUS * rng.randf_range(0.8, 1.2)
	var points := PackedVector2Array()
	for v in range(PEBBLE_CIRCLE_BLOB_VERTEX_COUNT):
		var vertex_angle: float = TAU * float(v) / float(PEBBLE_CIRCLE_BLOB_VERTEX_COUNT)
		var vertex_radius: float = pebble_radius * rng.randf_range(0.75, 1.15)
		points.append(center + Vector2(cos(vertex_angle), sin(vertex_angle)) * vertex_radius)
	return points


# Chiazza di terra battuta attorno al punto di ancoraggio (0,0) — nessuna porta/rotazione da
# rispettare (has_door=false per questo tipo). Stessa funzione (duplicata apposta, vedi commento in
# testa al file) di MicroCellRenderer._draw_deposit_site, così l'anteprima e l'edificio finito
# coincidono esattamente.
# Terreno in terra battuta (2026-09-19, richiesta utente) — quadrato pieno di una microcella
# (lato 10 = MicroCellRenderer.CELL_SIZE, coordinate locali del ghost centrate sul mouse), senza
# bordo né rotazione. Stessa geometria (duplicata apposta) di MicroCellRenderer._draw_dirt_ground.
const DIRT_GROUND_COLOR := Color(0.86, 0.77, 0.58, 0.75)
const DIRT_GROUND_INVALID_COLOR := Color(0.75, 0.15, 0.15, 0.75)
const DIRT_GROUND_HALF_SIDE: float = 5.0

func _draw_dirt_ground(color: Color) -> void:
	draw_rect(Rect2(Vector2(-DIRT_GROUND_HALF_SIDE, -DIRT_GROUND_HALF_SIDE), Vector2(DIRT_GROUND_HALF_SIDE, DIRT_GROUND_HALF_SIDE) * 2.0), color)


# Focolare (2026-09-23, richiesta utente) — forma provvisoria: anello di pietre scure attorno a una
# fiamma (cerchio arancio + nucleo giallo), senza porta né rotazione (has_door=false in
# campfire.tres). Stessa geometria (duplicata apposta) di MicroCellRenderer._draw_campfire, in
# versione semitrasparente; tutto rosso se non edificabile.
const CAMPFIRE_STONE_COLOR := Color(0.35, 0.33, 0.30, 0.75)
const CAMPFIRE_FLAME_COLOR := Color(0.95, 0.45, 0.10, 0.75)
const CAMPFIRE_FLAME_CORE_COLOR := Color(1.0, 0.85, 0.30, 0.75)
const CAMPFIRE_INVALID_COLOR := Color(0.75, 0.15, 0.15, 0.75)
const CAMPFIRE_RING_RADIUS: float = 2.6
const CAMPFIRE_STONE_RADIUS: float = 0.6
const CAMPFIRE_STONE_COUNT: int = 8
const CAMPFIRE_FLAME_RADIUS: float = 1.4
const CAMPFIRE_FLAME_CORE_RADIUS: float = 0.7

func _draw_campfire(buildable: bool) -> void:
	var stone_color := CAMPFIRE_STONE_COLOR if buildable else CAMPFIRE_INVALID_COLOR
	for i in range(CAMPFIRE_STONE_COUNT):
		var angle: float = TAU * float(i) / float(CAMPFIRE_STONE_COUNT)
		draw_circle(Vector2(cos(angle), sin(angle)) * CAMPFIRE_RING_RADIUS, CAMPFIRE_STONE_RADIUS, stone_color)
	draw_circle(Vector2.ZERO, CAMPFIRE_FLAME_RADIUS, CAMPFIRE_FLAME_COLOR if buildable else CAMPFIRE_INVALID_COLOR)
	if buildable:
		draw_circle(Vector2.ZERO, CAMPFIRE_FLAME_CORE_RADIUS, CAMPFIRE_FLAME_CORE_COLOR)


func _draw_deposit_site(color: Color, outline_color: Color) -> void:
	draw_colored_polygon(DepositSiteShape.get_polygon(DEPOSIT_SITE_HALF_SIDE), color)
	draw_polyline(DepositSiteShape.get_closed_outline(DEPOSIT_SITE_HALF_SIDE), outline_color, DEPOSIT_SITE_OUTLINE_WIDTH)


func _direction_vector(direction: GameTypes.Direction) -> Vector2:
	match direction:
		GameTypes.Direction.NORTH:
			return Vector2(0, -1)
		GameTypes.Direction.EAST:
			return Vector2(1, 0)
		GameTypes.Direction.WEST:
			return Vector2(-1, 0)
		_: # SOUTH, anche default
			return Vector2(0, 1)
