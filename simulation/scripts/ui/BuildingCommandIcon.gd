class_name BuildingCommandIcon
extends Control

# Icone disegnate della riga comandi del pannello edificio (2026-10-03, richiesta utente — prima erano emoji): stesso
# stile delle icone disegnate degli edifici (HideTentIcon, EarthworkIcon): forme piene con un contorno scuro, scalate
# al proprio rettangolo. Chiare, pensate per lo sfondo scuro dei pulsanti. Un solo script per tutte le icone, scelte
# con `kind`; il pulsante che la contiene la ridisegna cambiando `kind` (Demolisci <-> Annulla cantiere).
# Annullamenti (2026-10-03, richiesta utente): l'icona della cosa annullata con sopra una croce rossa (_draw_cancel_cross)
# — paletti del cantiere, Migliora, dinamite.

const KIND_UPGRADE := "upgrade"
const KIND_EMPTY_ALL := "empty_all"
const KIND_DEMOLISH := "demolish"
const KIND_CANCEL_SITE := "cancel_site"
const KIND_CANCEL_UPGRADE := "cancel_upgrade"
const KIND_CANCEL_DEMOLITION := "cancel_demolition"
const KIND_REPAIR := "repair"
const KIND_CLEAR_RUBBLE := "clear_rubble"
const KIND_CANCEL_CLEAR_RUBBLE := "cancel_clear_rubble"
# Fossa dei rifiuti (2026-10-18): Svuota (buca con la freccia in su), Annulla svuotamento (barrata), Chiudi (buca coperta
# da un'asse), Riapri (buca con la freccia in giù).
const KIND_EMPTY_PIT := "empty_pit"
const KIND_CANCEL_EMPTY_PIT := "cancel_empty_pit"
const KIND_CLOSE_PIT := "close_pit"
const KIND_OPEN_PIT := "open_pit"
# Cancello (2026-10-23): ante aperte (comando "Apri") e chiuse (comando "Chiudi").
const KIND_OPEN_GATE := "open_gate"
const KIND_CLOSE_GATE := "close_gate"
# Annulla l'ordine di aprire o chiudere (2026-12-05, cancello come lavoro): il cancello com'è adesso con la croce rossa.
const KIND_CANCEL_OPEN_GATE := "cancel_open_gate"
const KIND_CANCEL_CLOSE_GATE := "cancel_close_gate"
# Sposta qui il centro del villaggio (2026-10-26, cerchio del consiglio): anello di pietre con una freccia che vi scende.
const KIND_MOVE_VILLAGE_CENTER := "move_village_center"
# Dai un nome al villaggio (2026-10-26): pietra ritta con segni incisi.
const KIND_NAME_VILLAGE := "name_village"
# Rimuovi tutto (2026-11-15, pannello della microcella — ClearOrderService): ascia su un alberello (piante), piccone su una
# roccia (roccia); gli annullamenti con la croce rossa.
const KIND_CLEAR_PLANTS := "clear_plants"
const KIND_CANCEL_CLEAR_PLANTS := "cancel_clear_plants"
const KIND_CLEAR_ROCK := "clear_rock"
const KIND_CANCEL_CLEAR_ROCK := "cancel_clear_rock"
# Argilla (2026-11-15): chiazza d'argilla bassa con lo stesso piccone sopra.
const KIND_CLEAR_CLAY := "clear_clay"
const KIND_CANCEL_CLEAR_CLAY := "cancel_clear_clay"
# Sgombera tutto (2026-12-02, richiesta utente — doppio clic, ClearOrderService.KIND_ALL): ascia e piccone incrociati.
const KIND_CLEAR_ALL := "clear_all"
const KIND_CANCEL_CLEAR_ALL := "cancel_clear_all"
const CLAY := Color(0.72, 0.46, 0.30, 1.0)
const CLAY_DARK := Color(0.55, 0.33, 0.20, 1.0)

# Il disegno è pensato in un quadrato di DRAWING_SPAN unità, scalato al lato minore del rettangolo.
const DRAWING_SPAN: float = 20.0
const OUTLINE_WIDTH: float = 0.9

const OUTLINE := Color(0.14, 0.11, 0.09, 1.0)
const HOUSE_WALL := Color(0.90, 0.84, 0.70, 1.0)
const HOUSE_ROOF := Color(0.78, 0.55, 0.32, 1.0)
const HOUSE_DOOR := Color(0.40, 0.28, 0.16, 1.0)
const ARROW := Color(0.62, 0.90, 0.50, 1.0)
const CRATE_WOOD := Color(0.86, 0.66, 0.40, 1.0)
const CRATE_INSIDE := Color(0.42, 0.29, 0.16, 1.0)
const CRATE_PLANK_LINE := Color(0.55, 0.38, 0.20, 1.0)
const DYNAMITE_RED := Color(0.90, 0.22, 0.18, 1.0)
const DYNAMITE_BAND := Color(0.95, 0.88, 0.70, 1.0)
const FUSE := Color(0.85, 0.80, 0.68, 1.0)
const SPARK_OUTER := Color(1.0, 0.55, 0.12, 1.0)
const SPARK_INNER := Color(1.0, 0.92, 0.45, 1.0)
const CROSS_RED := Color(0.95, 0.32, 0.28, 1.0)
const STAKE_WOOD := Color(0.88, 0.72, 0.48, 1.0)
const STAKE_ROPE := Color(0.92, 0.88, 0.76, 1.0)
const HAMMER_HANDLE := Color(0.86, 0.66, 0.40, 1.0)
const HAMMER_HEAD := Color(0.72, 0.74, 0.78, 1.0)
const HAMMER_HEAD_FACE := Color(0.88, 0.90, 0.93, 1.0)
const SHOVEL_BLADE := Color(0.70, 0.72, 0.76, 1.0)
const SHOVEL_HANDLE := HAMMER_HANDLE
const PIT_RIM := Color(0.62, 0.50, 0.36, 1.0)
const PIT_HOLE := Color(0.20, 0.16, 0.12, 1.0)
const STONE := Color(0.72, 0.70, 0.66, 1.0)
const TREE_CANOPY := Color(0.42, 0.72, 0.36, 1.0)
const TREE_TRUNK := Color(0.62, 0.44, 0.26, 1.0)

var kind: String = KIND_UPGRADE:
	set(value):
		kind = value
		queue_redraw()

var _scale: float = 1.0
var _origin: Vector2 = Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	_scale = minf(size.x, size.y) / DRAWING_SPAN
	_origin = size * 0.5 - Vector2(DRAWING_SPAN, DRAWING_SPAN) * 0.5 * _scale
	match kind:
		KIND_UPGRADE:
			_draw_upgrade()
		KIND_EMPTY_ALL:
			_draw_empty_all()
		KIND_DEMOLISH:
			_draw_demolish()
		KIND_CANCEL_SITE:
			_draw_site_stakes()
			_draw_cancel_cross()
		KIND_CANCEL_UPGRADE:
			_draw_upgrade()
			_draw_cancel_cross()
		KIND_CANCEL_DEMOLITION:
			_draw_demolish()
			_draw_cancel_cross()
		KIND_REPAIR:
			_draw_repair()
		KIND_CLEAR_RUBBLE:
			_draw_clear_rubble()
		KIND_CANCEL_CLEAR_RUBBLE:
			_draw_clear_rubble()
			_draw_cancel_cross()
		KIND_EMPTY_PIT:
			_draw_pit()
			_up_arrow(10.0, 0.6, 9.5, 3.0, 1.2)
		KIND_CANCEL_EMPTY_PIT:
			_draw_pit()
			_up_arrow(10.0, 0.6, 9.5, 3.0, 1.2)
			_draw_cancel_cross()
		KIND_CLOSE_PIT:
			_draw_pit()
			_shape([Vector2(1.5, 11.0), Vector2(18.5, 11.0), Vector2(18.5, 14.0), Vector2(1.5, 14.0)], CRATE_WOOD)
		KIND_OPEN_PIT:
			_draw_pit()
			_down_arrow(10.0, 9.5, 0.6, 3.0, 1.2)
		KIND_OPEN_GATE:
			_draw_gate(true)
		KIND_CLOSE_GATE:
			_draw_gate(false)
		KIND_CANCEL_OPEN_GATE:
			_draw_gate(true)
			_draw_cancel_cross()
		KIND_CANCEL_CLOSE_GATE:
			_draw_gate(false)
			_draw_cancel_cross()
		KIND_MOVE_VILLAGE_CENTER:
			_draw_move_village_center()
		KIND_NAME_VILLAGE:
			_draw_name_village()
		KIND_CLEAR_PLANTS:
			_draw_clear_plants()
		KIND_CANCEL_CLEAR_PLANTS:
			_draw_clear_plants()
			_draw_cancel_cross()
		KIND_CLEAR_ROCK:
			_draw_clear_rock()
		KIND_CANCEL_CLEAR_ROCK:
			_draw_clear_rock()
			_draw_cancel_cross()
		KIND_CLEAR_CLAY:
			_draw_clear_clay()
		KIND_CANCEL_CLEAR_CLAY:
			_draw_clear_clay()
			_draw_cancel_cross()
		KIND_CLEAR_ALL:
			_draw_clear_all()
		KIND_CANCEL_CLEAR_ALL:
			_draw_clear_all()
			_draw_cancel_cross()


# Sgombera tutto: piccone e ascia incrociati al centro, il piccone con la testa in alto a sinistra, l'ascia sopra con la
# lama in alto a destra.
func _draw_clear_all() -> void:
	var pivot := Vector2(10.0, 10.5)
	var pick_angle: float = -PI / 4.0
	var pick_handle: Array = [Vector2(-0.8, -6.5), Vector2(0.8, -6.5), Vector2(0.8, 8.0), Vector2(-0.8, 8.0)]
	var pick_head: Array = [
		Vector2(-6.5, -5.5), Vector2(-2.6, -7.8), Vector2(2.6, -7.8), Vector2(6.5, -5.5), Vector2(2.6, -6.2),
		Vector2(-2.6, -6.2),
	]
	_shape(_rotated(pick_handle, pick_angle, pivot), HAMMER_HANDLE)
	_shape(_rotated(pick_head, pick_angle, pivot), HAMMER_HEAD)
	var axe_angle: float = PI / 4.0
	var axe_handle: Array = [Vector2(-0.8, -7.0), Vector2(0.8, -7.0), Vector2(0.8, 8.0), Vector2(-0.8, 8.0)]
	var axe_blade: Array = [Vector2(0.8, -7.2), Vector2(4.2, -8.4), Vector2(4.2, -3.4), Vector2(0.8, -4.6)]
	_shape(_rotated(axe_handle, axe_angle, pivot), HAMMER_HANDLE)
	_shape(_rotated(axe_blade, axe_angle, pivot), HAMMER_HEAD)


# Rimuovi tutto, piante: alberello a sinistra (chioma a punta e tronco), ascia inclinata a destra con la lama in alto.
func _draw_clear_plants() -> void:
	_shape([Vector2(4.6, 13.0), Vector2(6.6, 13.0), Vector2(6.6, 19.0), Vector2(4.6, 19.0)], TREE_TRUNK)
	_shape([Vector2(5.6, 2.0), Vector2(10.4, 14.0), Vector2(0.8, 14.0)], TREE_CANOPY)
	var angle: float = PI / 6.0
	var pivot := Vector2(14.5, 10.5)
	var handle: Array = [Vector2(-0.8, -6.5), Vector2(0.8, -6.5), Vector2(0.8, 8.5), Vector2(-0.8, 8.5)]
	var blade: Array = [Vector2(0.8, -7.0), Vector2(4.6, -8.6), Vector2(4.6, -2.4), Vector2(0.8, -4.0)]
	_shape(_rotated(handle, angle, pivot), HAMMER_HANDLE)
	_shape(_rotated(blade, angle, pivot), HAMMER_HEAD)


# Rimuovi tutto, roccia: masso nella metà bassa, piccone inclinato sopra con la testa a due punte.
func _draw_clear_rock() -> void:
	_shape([
		Vector2(1.5, 18.5), Vector2(2.5, 13.0), Vector2(6.0, 10.5), Vector2(11.5, 10.0), Vector2(16.0, 12.0),
		Vector2(18.5, 18.5),
	], STONE)
	var angle: float = -PI / 5.0
	var pivot := Vector2(10.0, 7.0)
	var handle: Array = [Vector2(-0.8, -2.0), Vector2(0.8, -2.0), Vector2(0.8, 11.0), Vector2(-0.8, 11.0)]
	var head: Array = [
		Vector2(-7.5, -1.0), Vector2(-3.0, -3.4), Vector2(3.0, -3.4), Vector2(7.5, -1.0), Vector2(3.0, -1.6),
		Vector2(-3.0, -1.6),
	]
	_shape(_rotated(handle, angle, pivot), HAMMER_HANDLE)
	_shape(_rotated(head, angle, pivot), HAMMER_HEAD)


# Rimuovi tutto, argilla: chiazza piatta nella metà bassa con una zolla scavata più scura, piccone inclinato sopra.
func _draw_clear_clay() -> void:
	_shape([
		Vector2(1.0, 17.0), Vector2(3.0, 14.0), Vector2(8.0, 13.0), Vector2(14.0, 13.5), Vector2(18.5, 15.5),
		Vector2(18.0, 18.5), Vector2(10.0, 19.2), Vector2(2.5, 18.8),
	], CLAY)
	_shape([Vector2(7.0, 16.0), Vector2(9.5, 14.8), Vector2(12.5, 15.4), Vector2(11.5, 17.2), Vector2(8.2, 17.4)], CLAY_DARK)
	var angle: float = -PI / 5.0
	var pivot := Vector2(10.0, 6.0)
	var handle: Array = [Vector2(-0.8, -2.0), Vector2(0.8, -2.0), Vector2(0.8, 11.0), Vector2(-0.8, 11.0)]
	var head: Array = [
		Vector2(-7.5, -1.0), Vector2(-3.0, -3.4), Vector2(3.0, -3.4), Vector2(7.5, -1.0), Vector2(3.0, -1.6),
		Vector2(-3.0, -1.6),
	]
	_shape(_rotated(handle, angle, pivot), HAMMER_HANDLE)
	_shape(_rotated(head, angle, pivot), HAMMER_HEAD)


# Dai un nome al villaggio (2026-10-26): pietra ritta arrotondata in cima, con tre righe di segni incisi.
func _draw_name_village() -> void:
	_shape([
		Vector2(4.5, 19.0), Vector2(4.0, 7.0), Vector2(6.0, 2.8), Vector2(10.0, 1.2), Vector2(14.0, 2.8), Vector2(16.0, 7.0),
		Vector2(15.5, 19.0),
	], STONE)
	for row_y in [7.0, 10.5, 14.0]:
		draw_line(_p(Vector2(7.0, row_y)), _p(Vector2(13.0, row_y)), OUTLINE, OUTLINE_WIDTH * 1.4 * _scale, true)


# Sposta il centro (2026-10-26): anello di sei pietre nella metà bassa, freccia verde che scende al suo centro.
func _draw_move_village_center() -> void:
	var ring_center := Vector2(10.0, 13.5)
	for index in 6:
		var stone_center: Vector2 = ring_center + Vector2.from_angle(TAU * float(index) / 6.0) * Vector2(7.0, 4.6)
		_shape([
			stone_center + Vector2(-1.6, -1.1), stone_center + Vector2(1.6, -1.1),
			stone_center + Vector2(1.6, 1.1), stone_center + Vector2(-1.6, 1.1),
		], STONE)
	_down_arrow(10.0, 12.5, 0.6, 2.8, 1.1)


# Cancello (2026-10-23): due pali ai lati e due ante, aperte (girate verso il basso) o chiuse (che si toccano al centro).
func _draw_gate(open: bool) -> void:
	for post_x in [3.0, 17.0]:
		_shape([Vector2(post_x - 1.6, 6.0), Vector2(post_x + 1.6, 6.0), Vector2(post_x + 1.6, 16.0), Vector2(post_x - 1.6, 16.0)], CRATE_WOOD)
	if open:
		_shape([Vector2(4.6, 9.0), Vector2(6.6, 9.0), Vector2(6.6, 17.0), Vector2(4.6, 17.0)], CRATE_WOOD)
		_shape([Vector2(13.4, 9.0), Vector2(15.4, 9.0), Vector2(15.4, 17.0), Vector2(13.4, 17.0)], CRATE_WOOD)
	else:
		_shape([Vector2(4.6, 9.5), Vector2(9.6, 9.5), Vector2(9.6, 12.5), Vector2(4.6, 12.5)], CRATE_WOOD)
		_shape([Vector2(10.4, 9.5), Vector2(15.4, 9.5), Vector2(15.4, 12.5), Vector2(10.4, 12.5)], CRATE_WOOD)


# Migliora: casa a sinistra, freccia in su a destra.
func _draw_upgrade() -> void:
	_shape([Vector2(1.5, 10.0), Vector2(11.5, 10.0), Vector2(11.5, 18.0), Vector2(1.5, 18.0)], HOUSE_WALL)
	_shape([Vector2(0.3, 10.6), Vector2(6.5, 4.2), Vector2(12.7, 10.6)], HOUSE_ROOF)
	_shape([Vector2(5.4, 13.4), Vector2(7.6, 13.4), Vector2(7.6, 18.0), Vector2(5.4, 18.0)], HOUSE_DOOR)
	_up_arrow(16.3, 2.8, 18.0, 2.9, 1.1)


# Svuota tutto: cassa aperta (coperchio ribaltato a sinistra) con una freccia che esce verso l'alto.
func _draw_empty_all() -> void:
	_shape([Vector2(3.0, 10.0), Vector2(17.0, 10.0), Vector2(16.0, 18.5), Vector2(4.0, 18.5)], CRATE_WOOD)
	draw_line(_p(Vector2(3.6, 14.2)), _p(Vector2(16.5, 14.2)), CRATE_PLANK_LINE, OUTLINE_WIDTH * _scale, true)
	# Bocca della cassa vista dall'alto, scura.
	_shape([Vector2(3.0, 10.0), Vector2(17.0, 10.0), Vector2(15.8, 8.6), Vector2(4.2, 8.6)], CRATE_INSIDE)
	# Coperchio aperto, incernierato sul bordo sinistro.
	_shape([Vector2(3.0, 10.0), Vector2(4.2, 8.6), Vector2(1.6, 3.6), Vector2(0.4, 5.0)], CRATE_WOOD)
	_up_arrow(10.0, 0.6, 12.5, 2.6, 1.0)


# Demolisci: candelotto di dinamite rosso con la miccia accesa.
func _draw_demolish() -> void:
	_shape([Vector2(6.5, 7.5), Vector2(13.5, 7.5), Vector2(13.5, 19.0), Vector2(6.5, 19.0)], DYNAMITE_RED)
	_shape([Vector2(6.5, 11.6), Vector2(13.5, 11.6), Vector2(13.5, 13.4), Vector2(6.5, 13.4)], DYNAMITE_BAND)
	var fuse: PackedVector2Array = PackedVector2Array([
		_p(Vector2(10.0, 7.5)), _p(Vector2(10.3, 5.6)), _p(Vector2(11.6, 4.2)), _p(Vector2(13.6, 3.6)),
	])
	draw_polyline(fuse, OUTLINE, (OUTLINE_WIDTH + 1.2) * _scale, true)
	draw_polyline(fuse, FUSE, 1.2 * _scale, true)
	var spark := _p(Vector2(14.6, 3.2))
	for angle in [0.0, 0.8, 1.6, 2.4, 3.2, 4.0, 4.8, 5.6]:
		var direction := Vector2.from_angle(angle)
		draw_line(spark + direction * 1.4 * _scale, spark + direction * 2.6 * _scale, SPARK_OUTER, 0.7 * _scale, true)
	draw_circle(spark, 1.5 * _scale, SPARK_OUTER)
	draw_circle(spark, 0.8 * _scale, SPARK_INNER)


# Ripara (2026-10-10): martello inclinato, manico di legno dal basso a sinistra, testa di pietra in alto a destra.
func _draw_repair() -> void:
	var angle: float = PI / 4.0
	var pivot := Vector2(10.0, 10.0)
	var handle: Array = [Vector2(-1.1, -2.0), Vector2(1.1, -2.0), Vector2(1.1, 10.5), Vector2(-1.1, 10.5)]
	var head: Array = [Vector2(-5.8, -6.2), Vector2(4.2, -6.2), Vector2(4.2, -1.6), Vector2(-5.8, -1.6)]
	var face: Array = [Vector2(4.2, -6.2), Vector2(6.0, -6.6), Vector2(6.0, -1.2), Vector2(4.2, -1.6)]
	_shape(_rotated(handle, angle, pivot), HAMMER_HANDLE)
	_shape(_rotated(head, angle, pivot), HAMMER_HEAD)
	_shape(_rotated(face, angle, pivot), HAMMER_HEAD_FACE)


# Sgombera (2026-10-10, macerie): pala inclinata, manico di legno con la maniglia in alto a destra, lama di pietra in
# basso a sinistra.
func _draw_clear_rubble() -> void:
	var angle: float = PI / 4.0
	var pivot := Vector2(10.0, 10.0)
	var handle: Array = [Vector2(-0.8, -9.0), Vector2(0.8, -9.0), Vector2(0.8, 3.0), Vector2(-0.8, 3.0)]
	var grip: Array = [Vector2(-2.4, -10.2), Vector2(2.4, -10.2), Vector2(2.4, -8.6), Vector2(-2.4, -8.6)]
	var blade: Array = [Vector2(-3.0, 2.6), Vector2(3.0, 2.6), Vector2(3.0, 7.4), Vector2(0.0, 9.6), Vector2(-3.0, 7.4)]
	_shape(_rotated(handle, angle, pivot), SHOVEL_HANDLE)
	_shape(_rotated(grip, angle, pivot), SHOVEL_HANDLE)
	_shape(_rotated(blade, angle, pivot), SHOVEL_BLADE)


# Fossa dei rifiuti vista dall'alto: bordo di terra e fondo scuro, nella metà bassa.
func _draw_pit() -> void:
	_shape([Vector2(1.0, 12.5), Vector2(4.0, 9.5), Vector2(16.0, 9.5), Vector2(19.0, 12.5), Vector2(16.0, 18.5), Vector2(4.0, 18.5)], PIT_RIM)
	_shape([Vector2(3.5, 13.0), Vector2(5.5, 11.2), Vector2(14.5, 11.2), Vector2(16.5, 13.0), Vector2(14.5, 17.0), Vector2(5.5, 17.0)], PIT_HOLE)


# Freccia in giù: come _up_arrow, punta in basso (`tip_y` sotto `top_y`).
func _down_arrow(center_x: float, tip_y: float, top_y: float, head_half_width: float, shaft_half_width: float) -> void:
	var head_base_y: float = tip_y - 6.0
	_shape([
		Vector2(center_x - shaft_half_width, top_y), Vector2(center_x + shaft_half_width, top_y),
		Vector2(center_x + shaft_half_width, head_base_y), Vector2(center_x + head_half_width, head_base_y),
		Vector2(center_x, tip_y), Vector2(center_x - head_half_width, head_base_y),
		Vector2(center_x - shaft_half_width, head_base_y),
	], ARROW)


# Punti ruotati di `angle` attorno all'origine e spostati in `pivot`, in unità del disegno.
func _rotated(points: Array, angle: float, pivot: Vector2) -> Array:
	var result: Array = []
	for point: Vector2 in points:
		result.append(point.rotated(angle) + pivot)
	return result


# Paletti del cantiere: quattro rametti piantati agli angoli di un riquadro visto di sbieco, uniti da una corda.
func _draw_site_stakes() -> void:
	var bases: Array = [Vector2(4.0, 17.5), Vector2(16.0, 17.5), Vector2(6.0, 11.0), Vector2(14.0, 11.0)]
	var heights: Array = [8.0, 8.0, 6.0, 6.0]
	var rope := PackedVector2Array()
	for index in [2, 3, 1, 0, 2]:
		var base: Vector2 = bases[index]
		rope.append(_p(base - Vector2(0.0, float(heights[index]) * 0.75)))
	draw_polyline(rope, OUTLINE, (OUTLINE_WIDTH + 0.8) * _scale, true)
	draw_polyline(rope, STAKE_ROPE, 0.8 * _scale, true)
	for index in bases.size():
		var base: Vector2 = bases[index]
		var height: float = heights[index]
		_shape([
			base + Vector2(-0.9, 0.0), base + Vector2(-0.45, -height), base + Vector2(0.45, -height), base + Vector2(0.9, 0.0),
		], STAKE_WOOD)


# Croce rossa (un "più" ruotato di 45°) con lo stesso contorno, sopra l'icona della cosa annullata.
func _draw_cancel_cross() -> void:
	var arm_half_width: float = 1.4
	var arm_length: float = 8.0
	var a := arm_half_width
	var l := arm_length
	var plus: Array = [
		Vector2(a, -l), Vector2(a, -a), Vector2(l, -a), Vector2(l, a), Vector2(a, a), Vector2(a, l),
		Vector2(-a, l), Vector2(-a, a), Vector2(-l, a), Vector2(-l, -a), Vector2(-a, -a), Vector2(-a, -l),
	]
	var points: Array = []
	for point: Vector2 in plus:
		points.append(point.rotated(PI / 4.0) + Vector2(DRAWING_SPAN, DRAWING_SPAN) * 0.5)
	_shape(points, CROSS_RED)


# Freccia in su, in unità del disegno: punta in (center_x, tip_y), asta fino a bottom_y; punta alta 6.
func _up_arrow(center_x: float, tip_y: float, bottom_y: float, head_half_width: float, shaft_half_width: float) -> void:
	var head_base_y: float = tip_y + 6.0
	_shape([
		Vector2(center_x, tip_y),
		Vector2(center_x + head_half_width, head_base_y),
		Vector2(center_x + shaft_half_width, head_base_y),
		Vector2(center_x + shaft_half_width, bottom_y),
		Vector2(center_x - shaft_half_width, bottom_y),
		Vector2(center_x - shaft_half_width, head_base_y),
		Vector2(center_x - head_half_width, head_base_y),
	], ARROW)


# Poligono pieno con il contorno scuro, in unità del disegno.
func _shape(points: Array, fill: Color) -> void:
	var polygon := PackedVector2Array()
	for point in points:
		polygon.append(_p(point))
	draw_colored_polygon(polygon, fill)
	var outline := polygon.duplicate()
	outline.append(polygon[0])
	draw_polyline(outline, OUTLINE, OUTLINE_WIDTH * _scale, true)


func _p(point: Vector2) -> Vector2:
	return _origin + point * _scale
