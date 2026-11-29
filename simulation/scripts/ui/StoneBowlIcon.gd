class_name StoneBowlIcon
extends Control

# Icona "ciotola di pietra" (2026-11-28, richiesta utente — al posto dell'emoji 🥣, azzurra e poco realistica, e sulla mappa
# al posto del pallino di ripiego): un blocco di pietra grigia scavato a mano, più tozzo della ciotola di terracotta
# (ClayBowlIcon): sagoma irregolare, parete spessa (orlo largo), base piatta senza piede, lato destro in ombra e qualche
# scheggiatura chiara. Irregolarità fisse (STONE_JITTER), mai casuali: l'icona è sempre la stessa. Stesso schema di
# ClayBowlIcon: draw_into condivisa con DepositStorageIcons.

const BODY_COLOR := Color(0.56, 0.55, 0.52, 1.0)
const SHADE_COLOR := Color(0.40, 0.39, 0.37, 1.0)
const RIM_COLOR := Color(0.68, 0.67, 0.63, 1.0)
const INSIDE_COLOR := Color(0.28, 0.27, 0.26, 1.0)
const OUTLINE_COLOR := Color(0.22, 0.21, 0.20, 1.0)
const CHIP_COLOR := Color(0.78, 0.77, 0.73, 1.0)

# Orlo (ellisse), in frazioni dell'area: più stretto e più alto della terracotta, vasca più profonda.
const RIM_CENTER := Vector2(0.50, 0.38)
const RIM_RADIUS := Vector2(0.40, 0.15)
const BODY_DEPTH: float = 0.40
# Base piatta: la vasca si taglia a questa frazione della profondità.
const FLAT_BASE_FRACTION: float = 0.85
# Interno: frazione dell'orlo (parete spessa).
const INSIDE_SCALE: float = 0.66
const SEGMENTS: int = 20
# Scostamenti fissi del raggio lungo la sagoma (uno per punto, ripetuti), per il contorno grezzo.
const STONE_JITTER: Array[float] = [0.00, 0.04, -0.03, 0.02, 0.05, -0.02, 0.01, -0.04, 0.03, 0.00, -0.03, 0.04, 0.02]
# Scheggiature: centro (frazioni dell'area) e raggio (frazione del lato).
const CHIPS: Array[Vector3] = [Vector3(0.30, 0.56, 0.035), Vector3(0.52, 0.66, 0.025), Vector3(0.40, 0.47, 0.02)]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	draw_into(self, Vector2.ZERO, size)


# Disegna la ciotola dentro il rettangolo (origin, area) di `canvas`.
static func draw_into(canvas: CanvasItem, origin: Vector2, area: Vector2) -> void:
	var p := func(point: Vector2) -> Vector2: return origin + Vector2(point.x * area.x, point.y * area.y)
	var side := minf(area.x, area.y)
	# Vasca: mezza ellisse sotto l'orlo, irregolare e tagliata piatta in basso; il lato destro in ombra.
	var body := PackedVector2Array()
	var shade := PackedVector2Array()
	for i in range(SEGMENTS + 1):
		var angle := PI * float(i) / float(SEGMENTS)
		var jitter := 1.0 + STONE_JITTER[i % STONE_JITTER.size()]
		var depth := minf(sin(angle), FLAT_BASE_FRACTION) * BODY_DEPTH
		var point: Vector2 = p.call(RIM_CENTER + Vector2(cos(angle) * RIM_RADIUS.x * jitter, depth))
		body.append(point)
		if i <= SEGMENTS / 3:
			shade.append(point)
	var outline := body.duplicate()
	outline.append(body[0])
	canvas.draw_polyline(outline, OUTLINE_COLOR, maxf(side * 0.06, 1.0), true)
	canvas.draw_colored_polygon(body, BODY_COLOR)
	shade.append(p.call(RIM_CENTER + Vector2(RIM_RADIUS.x * 0.35, 0.0)))
	canvas.draw_colored_polygon(shade, SHADE_COLOR)
	# Scheggiature chiare sul fianco.
	for chip in CHIPS:
		canvas.draw_circle(p.call(Vector2(chip.x, chip.y)), chip.z * side, CHIP_COLOR)
	# Orlo largo e irregolare, interno scuro più piccolo (parete spessa).
	var rim_radius := Vector2(RIM_RADIUS.x * area.x, RIM_RADIUS.y * area.y)
	_draw_rough_ellipse(canvas, p.call(RIM_CENTER), rim_radius, RIM_COLOR, 0)
	_draw_rough_ellipse(canvas, p.call(RIM_CENTER), rim_radius * INSIDE_SCALE, INSIDE_COLOR, 5)


# Ellisse con il raggio mosso da STONE_JITTER, a partire da `jitter_offset` (orlo e interno non combaciano).
static func _draw_rough_ellipse(canvas: CanvasItem, center: Vector2, radius: Vector2, color: Color, jitter_offset: int) -> void:
	var points := PackedVector2Array()
	for i in range(SEGMENTS):
		var angle := TAU * float(i) / float(SEGMENTS)
		var jitter := 1.0 + STONE_JITTER[(i + jitter_offset) % STONE_JITTER.size()]
		points.append(center + Vector2(cos(angle) * radius.x, sin(angle) * radius.y) * jitter)
	canvas.draw_colored_polygon(points, color)
