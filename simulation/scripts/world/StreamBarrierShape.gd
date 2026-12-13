class_name StreamBarrierShape
extends RefCounted

# Sbarramento sul ruscello (stream_barrier, 2026-12-13, richiesta utente — Fortificazioni). Vista dall'alto: niente argine
# (si vede l'acqua del ruscello sotto), una fila di pali tondi piantati nel letto lungo ogni braccio, legati da una corda
# che corre da un palo all'altro. Angolo: la fila segue la diagonale tra i punti medi dei due lati, come la palizzata.
# Pezzo isolato: tre pali in fila. Si collega a vallo, palizzata e cancello (linear_link_group "defensive_wall").
# Condiviso da mappa, anteprima e icona (StreamBarrierIcon) tramite LinearShapes.

# Distanza tra due pali lungo la fila (unità di disegno: la microcella è 2 × LinearShape.HALF_CELL).
const POST_SPACING: float = 1.25
const POST_RADIUS: float = 0.6
const POST_OUTLINE_WIDTH: float = 0.35
const ROPE_WIDTH: float = 0.3
const WOOD := Color(0.50, 0.36, 0.21, 1.0)
const WOOD_DARK := Color(0.26, 0.18, 0.10, 1.0)
const TOP := Color(0.78, 0.65, 0.46, 1.0)
const ROPE := Color(0.72, 0.62, 0.42, 1.0)
const INVALID_TINT := Color(0.9, 0.25, 0.25, 0.55)


static func draw(
	canvas: CanvasItem, center: Vector2, neighbor_mask: int, invalid: bool = false, alpha: float = 1.0, scale: float = 1.0
) -> void:
	var tint := func(color: Color) -> Color:
		var base: Color = INVALID_TINT if invalid else color
		return Color(base.r, base.g, base.b, base.a * alpha)
	# Tratti della fila (in unità, rispetto al centro): ognuno [inizio, fine].
	var runs: Array = []
	if LinearShape.is_corner_mask(neighbor_mask):
		var ends: Array[Vector2] = []
		for side in range(4):
			if (neighbor_mask & (1 << side)) != 0:
				ends.append(LinearShape.SIDE_DIRECTIONS[side] * LinearShape.HALF_CELL)
		runs.append([ends[0], ends[1]])
	else:
		for side in range(4):
			if (neighbor_mask & (1 << side)) != 0:
				runs.append([Vector2.ZERO, LinearShape.SIDE_DIRECTIONS[side] * LinearShape.HALF_CELL])
	if runs.is_empty():
		runs.append([Vector2(-POST_SPACING, 0.0), Vector2(POST_SPACING, 0.0)])
	var posts: Array[Vector2] = []
	for run: Array in runs:
		var from: Vector2 = run[0]
		var to: Vector2 = run[1]
		canvas.draw_line(center + from * scale, center + to * scale, tint.call(ROPE), ROPE_WIDTH * scale, true)
		var count := maxi(roundi(from.distance_to(to) / POST_SPACING), 1)
		for i in range(count + 1):
			var post := from.lerp(to, float(i) / float(count))
			# Un palo sul bordo resta a metà: ci pensa il vicino a mettere il suo; il centro una volta sola.
			if posts.has(post):
				continue
			posts.append(post)
	for post in posts:
		var at := center + post * scale
		canvas.draw_circle(at, (POST_RADIUS + POST_OUTLINE_WIDTH) * scale, tint.call(WOOD_DARK))
		canvas.draw_circle(at, POST_RADIUS * scale, tint.call(WOOD))
		canvas.draw_circle(at, POST_RADIUS * 0.45 * scale, tint.call(TOP))
