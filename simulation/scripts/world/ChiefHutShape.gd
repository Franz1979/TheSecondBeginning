class_name ChiefHutShape
extends RefCounted

# Capanna del capo villaggio (chief_hut, 2026-12-08, richiesta utente — variante B scelta tra tre bozze): disegno di mappa
# (MicroCellRenderer._draw_buildings) e anteprima di piazzamento (BuildingGhost). Vista dall'alto di una tenda conica alta:
# copertura di pelli a spicchi alterni chiari e scuri, otto pali che si incrociano e sporgono appena in punta, una fascia
# dipinta d'ocra punteggiata di rosso a metà del cono e il pennacchio rosso del capo sulla punta. Ingombro 2×2
# (2026-12-08, richiesta utente): il cono sta al centro di un grande spiazzo tondo di terra battuta, chiuso da un recinto
# tondo quasi fino al bordo, col cancello aperto sul lato della porta.
#
# Unità: 1.0 = un pixel sulla mappa (una microcella = 10; le 2×2 vanno da −10 a +10 attorno a `center`, il centro
# dell'ingombro). Coordinate locali con la porta a sud (+y); `direction` ruota tutto come la porta.

const TYPE := "chief_hut"

const HIDE := Color(0.55, 0.42, 0.28, 1.0)
const HIDE_SHADE := Color(0.46, 0.345, 0.227, 1.0)
const OUTLINE := Color(0.3, 0.22, 0.12, 1.0)
const DOOR := Color(0.3, 0.22, 0.12, 1.0)
const OCHRE := Color(0.79, 0.545, 0.17, 1.0)
const RED := Color(0.72, 0.25, 0.18, 1.0)
const FENCE := Color(0.45, 0.35, 0.2, 0.9)
const INVALID_FILL := Color(0.75, 0.15, 0.15, 1.0)
const INVALID_OUTLINE := Color(0.4, 0.05, 0.05, 1.0)

# Cono: raggio (la capanna 2.5), numero di spicchi e di pali, sporgenza dei pali oltre la punta.
const CONE_RADIUS: float = 4.6
const SEGMENTS: int = 8
const POLE_OVERHANG: float = 0.6
const POLE_WIDTH: float = 0.28
const OUTLINE_WIDTH: float = 0.45
# Porta: rientro triangolare sul bordo verso +y.
const DOOR_HALF_WIDTH: float = 0.9
const DOOR_DEPTH: float = 1.3
# Fascia dipinta: raggio, spessore, punti rossi.
const BAND_RADIUS: float = 2.8
const BAND_WIDTH: float = 0.6
const BAND_DOT_RADIUS: float = 0.25
# Pennacchio: asta dalla punta verso nord, bandierina triangolare verso est.
const PENNANT_TOP := Vector2(0.0, -1.75)
const PENNANT_TIP := Vector2(1.3, -1.3)
const PENNANT_BOTTOM := Vector2(0.0, -0.9)
# Spiazzo di terra battuta (colore di base della terra battuta) e recinto tondo con il cancello: raggi, spessore, mezza
# apertura del cancello, anta aperta.
const YARD_RADIUS: float = 8.8
const FENCE_RADIUS: float = 9.0
const FENCE_WIDTH: float = 0.5
const GATE_HALF_WIDTH: float = 1.4
const GATE_LENGTH: float = 1.6
const ARC_POINTS: int = 40
# Portico (chief_hut.py: largo 3 m più l'orlo, dal cono sopra la porta ai pali a 2,6 m dal piede): falda e pali.
const SMOKED := Color(0.34, 0.24, 0.14, 1.0)
const SMOKED_DARK := Color(0.20, 0.14, 0.08, 1.0)
const PORCH_HALF_WIDTH: float = 1.75
const PORCH_BACK_Y: float = 3.3
const PORCH_FRONT_Y: float = 7.5
const PORCH_POLE_X: float = 1.5
const PORCH_POLE_Y: float = 7.2
const PORCH_POLE_RADIUS: float = 0.3


# `invalid` = anteprima su una posizione non edificabile (tutto rossastro); `alpha` per l'anteprima semitrasparente.
static func draw(
	canvas: CanvasItem, center: Vector2, direction: GameTypes.Direction, invalid: bool = false, alpha: float = 1.0,
	scale: float = 1.0
) -> void:
	var forward := TentShapes.direction_vector(direction)
	var side := Vector2(-forward.y, forward.x)
	var to_canvas := func(local: Vector2) -> Vector2:
		return center + (side * local.x + forward * local.y) * scale
	var tint := func(color: Color, invalid_color: Color) -> Color:
		var base: Color = invalid_color if invalid else color
		return Color(base.r, base.g, base.b, base.a * alpha)

	# Spiazzo di terra battuta.
	canvas.draw_circle(to_canvas.call(Vector2.ZERO), YARD_RADIUS * scale, tint.call(DirtGroundPattern.BASE_COLOR, INVALID_FILL.lightened(0.3)))

	# Recinto aperto verso la porta (+y), con l'anta del cancello aperta sul cardine.
	var gate_half_angle: float = GATE_HALF_WIDTH / FENCE_RADIUS
	var fence_from: float = PI / 2.0 + gate_half_angle
	var fence_to: float = PI / 2.0 + TAU - gate_half_angle
	var fence := PackedVector2Array()
	for i in range(ARC_POINTS + 1):
		var angle: float = lerpf(fence_from, fence_to, float(i) / float(ARC_POINTS))
		fence.append(to_canvas.call(Vector2(cos(angle), sin(angle)) * FENCE_RADIUS))
	canvas.draw_polyline(fence, tint.call(FENCE, INVALID_OUTLINE), FENCE_WIDTH * scale, true)
	var hinge_dir := Vector2(cos(fence_from), sin(fence_from))
	canvas.draw_line(to_canvas.call(hinge_dir * FENCE_RADIUS), to_canvas.call(hinge_dir * (FENCE_RADIUS + GATE_LENGTH)),
		tint.call(FENCE, INVALID_OUTLINE), FENCE_WIDTH * scale, true)

	# Spicchi di pelle alterni, a partire da est (angolo 0) come nella bozza.
	var rim: Array[Vector2] = []
	for i in range(SEGMENTS):
		var angle := TAU * float(i) / float(SEGMENTS)
		rim.append(Vector2(cos(angle), sin(angle)) * CONE_RADIUS)
	for i in range(SEGMENTS):
		var wedge := PackedVector2Array([to_canvas.call(Vector2.ZERO)])
		var a0 := TAU * float(i) / float(SEGMENTS)
		var a1 := TAU * float(i + 1) / float(SEGMENTS)
		for k in range(5):
			var angle: float = lerpf(a0, a1, float(k) / 4.0)
			wedge.append(to_canvas.call(Vector2(cos(angle), sin(angle)) * CONE_RADIUS))
		canvas.draw_colored_polygon(wedge, tint.call(HIDE if i % 2 == 0 else HIDE_SHADE, INVALID_FILL))
	var outline := PackedVector2Array()
	for i in range(ARC_POINTS + 1):
		var angle := TAU * float(i) / float(ARC_POINTS)
		outline.append(to_canvas.call(Vector2(cos(angle), sin(angle)) * CONE_RADIUS))
	canvas.draw_polyline(outline, tint.call(OUTLINE, INVALID_OUTLINE), OUTLINE_WIDTH * scale, true)

	# Fascia dipinta con i punti rossi (sotto i pali).
	canvas.draw_arc(to_canvas.call(Vector2.ZERO), BAND_RADIUS * scale, 0.0, TAU, ARC_POINTS, tint.call(OCHRE, INVALID_FILL),
		BAND_WIDTH * scale, true)
	for i in range(SEGMENTS):
		var angle := TAU * float(i) / float(SEGMENTS)
		canvas.draw_circle(to_canvas.call(Vector2(cos(angle), sin(angle)) * BAND_RADIUS), BAND_DOT_RADIUS * scale,
			tint.call(RED, INVALID_OUTLINE))

	# Pali: dal bordo fino oltre la punta, dove si incrociano.
	for point in rim:
		var dir := point.normalized()
		canvas.draw_line(to_canvas.call(-dir * POLE_OVERHANG), to_canvas.call(point), tint.call(OUTLINE, INVALID_OUTLINE),
			POLE_WIDTH * scale, true)

	# Porta: rientro triangolare scuro sul bordo verso +y.
	canvas.draw_colored_polygon(PackedVector2Array([
		to_canvas.call(Vector2(-DOOR_HALF_WIDTH, CONE_RADIUS - 0.05)), to_canvas.call(Vector2(DOOR_HALF_WIDTH, CONE_RADIUS - 0.05)),
		to_canvas.call(Vector2(0.0, CONE_RADIUS - DOOR_DEPTH)),
	]), tint.call(DOOR, INVALID_OUTLINE))

	# Portico d'accoglienza davanti alla porta (2026-12-08, come il modello 3D): falda di pelli affumicate in tre teli dal
	# cono alla trave, con i due pali agli angoli davanti.
	var porch := _polygon(to_canvas, [
		Vector2(-PORCH_HALF_WIDTH, PORCH_BACK_Y), Vector2(PORCH_HALF_WIDTH, PORCH_BACK_Y),
		Vector2(PORCH_HALF_WIDTH, PORCH_FRONT_Y), Vector2(-PORCH_HALF_WIDTH, PORCH_FRONT_Y),
	])
	canvas.draw_colored_polygon(porch, tint.call(SMOKED, INVALID_FILL.darkened(0.2)))
	for k in [1, 2]:
		var x: float = lerpf(-PORCH_HALF_WIDTH, PORCH_HALF_WIDTH, float(k) / 3.0)
		canvas.draw_line(to_canvas.call(Vector2(x, PORCH_BACK_Y)), to_canvas.call(Vector2(x, PORCH_FRONT_Y)),
			tint.call(SMOKED_DARK, INVALID_OUTLINE), OUTLINE_WIDTH * 0.7 * scale, true)
	porch.append(porch[0])
	canvas.draw_polyline(porch, tint.call(OUTLINE, INVALID_OUTLINE), OUTLINE_WIDTH * scale, true)
	for x in [-PORCH_POLE_X, PORCH_POLE_X]:
		canvas.draw_circle(to_canvas.call(Vector2(x, PORCH_POLE_Y)), PORCH_POLE_RADIUS * scale, tint.call(OUTLINE, INVALID_OUTLINE))

	# Pennacchio del capo sulla punta.
	canvas.draw_line(to_canvas.call(Vector2.ZERO), to_canvas.call(PENNANT_TOP), tint.call(OUTLINE, INVALID_OUTLINE),
		POLE_WIDTH * scale, true)
	var pennant := PackedVector2Array([
		to_canvas.call(PENNANT_TOP), to_canvas.call(PENNANT_TIP), to_canvas.call(PENNANT_BOTTOM),
	])
	canvas.draw_colored_polygon(pennant, tint.call(RED, INVALID_FILL))
	pennant.append(pennant[0])
	canvas.draw_polyline(pennant, tint.call(OUTLINE, INVALID_OUTLINE), OUTLINE_WIDTH * 0.6 * scale, true)


static func _polygon(to_canvas: Callable, points: Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for point in points:
		result.append(to_canvas.call(point))
	return result
