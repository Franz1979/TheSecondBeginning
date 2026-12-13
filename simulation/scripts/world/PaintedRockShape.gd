class_name PaintedRockShape
extends RefCounted

# Roccia dipinta (2026-12-13, richiesta utente — Pitture rupestri, passo 1): disegno PROVVISORIO, vista dall'alto. Sulla
# mappa le rocce restano quelle di sempre (MicroCellRenderer) e qui sopra, su ognuna, solo qualche segno d'ocra e di
# carbone; i colori veri sulle rocce sono il passo 2. L'icona della barra mette i segni su un masso grigio.
# `center`: centro della microcella nello spazio del canvas; `scale`: pixel per unità (1.0 sulla mappa: 10 px a cella).

const TYPE := "painted_rock"
const OCHRE := Color(0.78, 0.36, 0.14, 1.0)
const RED_OCHRE := Color(0.62, 0.18, 0.10, 1.0)
const CHARCOAL := Color(0.12, 0.10, 0.09, 1.0)
const ROCK := Color(0.58, 0.56, 0.52, 1.0)
const ROCK_DARK := Color(0.36, 0.34, 0.31, 1.0)
const MARK_WIDTH := 0.55


# Segni su una roccia dell'affioramento: un animale stilizzato (dorso e zampe) in ocra o ocra rossa, una mano a puntini di
# carbone; colore e verso scelti dalla posizione, così rocce vicine non sono uguali e il disegno resta fermo.
static func draw_marks(canvas: CanvasItem, center: Vector2, rock: Vector2i, scale: float = 1.0) -> void:
	var pattern := absi((rock.x * 73856093) ^ (rock.y * 19349663))
	var color := OCHRE if pattern % 2 == 0 else RED_OCHRE
	var flip := -1.0 if (pattern >> 1) % 2 == 0 else 1.0
	var s := scale
	# Dorso arcuato e due zampe.
	var back := PackedVector2Array([
		center + Vector2(-2.6 * flip, 0.4) * s,
		center + Vector2(-1.2 * flip, -0.9) * s,
		center + Vector2(0.6 * flip, -1.0) * s,
		center + Vector2(2.2 * flip, -0.2) * s,
	])
	canvas.draw_polyline(back, color, MARK_WIDTH * s, true)
	canvas.draw_line(center + Vector2(-1.4 * flip, -0.6) * s, center + Vector2(-1.7 * flip, 1.4) * s, color, MARK_WIDTH * s, true)
	canvas.draw_line(center + Vector2(1.4 * flip, -0.5) * s, center + Vector2(1.6 * flip, 1.4) * s, color, MARK_WIDTH * s, true)
	# Testa.
	canvas.draw_circle(center + Vector2(2.7 * flip, -0.6) * s, 0.55 * s, color)
	# Mano di carbone in un angolo: palmo e quattro punti.
	var hand := center + Vector2(-2.4 * flip, -2.6) * s
	canvas.draw_circle(hand, 0.45 * s, CHARCOAL)
	for i in range(4):
		var angle := -PI * 0.5 + (float(i) - 1.5) * 0.45
		canvas.draw_circle(hand + Vector2(cos(angle), sin(angle)) * 0.85 * s, 0.18 * s, CHARCOAL)


# Icona: un masso grigio con i segni sopra.
static func draw_icon(canvas: CanvasItem, center: Vector2, scale: float = 1.0) -> void:
	var points := PackedVector2Array()
	for i in range(10):
		var angle := TAU * float(i) / 10.0
		var radius := 4.4 + (0.5 if i % 3 == 0 else -0.2)
		points.append(center + Vector2(cos(angle), sin(angle) * 0.85) * radius * scale)
	canvas.draw_colored_polygon(points, ROCK)
	var outline := points.duplicate()
	outline.append(points[0])
	canvas.draw_polyline(outline, ROCK_DARK, 0.5 * scale, true)
	draw_marks(canvas, center + Vector2(0.0, 0.6) * scale, Vector2i(0, 1), scale)
