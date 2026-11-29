class_name PathStrip3D
extends RefCounted

# Oggetto 3D: la striscia di terra battuta sotto i sassi del sentiero di ciottoli dove il sentiero non ha la terra
# battuta del 2D (2026-11-28, richiesta utente: "terra battuta solo per la larghezza del sentiero e a lato l'erba,
# sfumato"). Maschera fine del materiale del terreno (terrain.gdshader, path_mask), PIXELS_PER_MICROCELL pixel per
# microcella: R = 1 sulla linea del sentiero, 0,5 sul bordo della striscia, 0 lontano. Lo shader taglia a 0,5 col rumore
# e il rilievo della terra, così il bordo è mosso e sfumato.
#
# La linea segue i sassi del modello (SOURCES_PER_GIOCO/blender/scripts/pebble_path.py): stessi pezzi e stesse misure,
# in metri (10 m = una microcella). Braccio: dal centro al lato nord, ondeggia di lato di MEANDER × sin(pi × y / 5);
# angolo: quarto d'arco attorno all'angolo nord-est, raggio 5 - MEANDER × sin(pi × s); centro: disco. I pezzi girati
# di un quarto di giro in senso orario per lato, come BuildingModels3D._path_mesh.

const PIXELS_PER_MICROCELL := 8
const HALF_CELL := 5.0            # pebble_path.py HALF_CELL
const MEANDER := 0.35             # pebble_path.py MEANDER
const CENTER_RADIUS := 1.45       # pebble_path.py CENTER_RADIUS
const STONES_HALF := 1.25         # pebble_path.py PATH_HALF
# Metà larghezza della striscia di terra (bordo a 0,5): un poco più dei sassi, così la terra si vede ai lati.
const STRIP_HALF := 1.5
# Fin dove si disegna attorno al pezzo, in microcelle (oltre il valore è 0).
const REACH := 0.3
# Raccordo col guado: quanto la striscia entra nel pezzo di sentiero, in microcelle (fino al suo centro).
const FORD_LINK_BACK := 0.5


# null se non c'è nessun pezzo da disegnare.
static func build_image(snapshot: DirtGroundSnapshot3D) -> Image:
	if snapshot.path_positions.is_empty() and snapshot.ford_links.is_empty():
		return null
	var size := World.WIDTH * PIXELS_PER_MICROCELL
	var bytes := PackedByteArray()
	bytes.resize(size * size)
	for i in range(snapshot.path_positions.size()):
		_stamp_piece(bytes, size, snapshot.path_positions[i], snapshot.path_masks[i])
	# Raccordi col guado (2026-11-28): la stessa striscia lungo il segmento dal bordo del sentiero verso la fila, allungata
	# indietro fino al centro del pezzo di sentiero (FORD_LINK_BACK), così nessun filo d'erba resta sul bordo tra i due.
	for i in range(0, snapshot.ford_links.size() - 1, 2):
		var a := snapshot.ford_links[i]
		var b := snapshot.ford_links[i + 1]
		_stamp_segment(bytes, size, a - (b - a).normalized() * FORD_LINK_BACK, b)
	return Image.create_from_data(size, size, false, Image.FORMAT_R8, bytes)


# Striscia di terra lungo il segmento a-b (microcelle della cella), con la stessa sfumatura dei pezzi.
static func _stamp_segment(bytes: PackedByteArray, size: int, a: Vector2, b: Vector2) -> void:
	var x0 := maxi(0, int(floor((minf(a.x, b.x) - REACH) * PIXELS_PER_MICROCELL)))
	var x1 := mini(size - 1, int(ceil((maxf(a.x, b.x) + REACH) * PIXELS_PER_MICROCELL)))
	var y0 := maxi(0, int(floor((minf(a.y, b.y) - REACH) * PIXELS_PER_MICROCELL)))
	var y1 := mini(size - 1, int(ceil((maxf(a.y, b.y) + REACH) * PIXELS_PER_MICROCELL)))
	for py in range(y0, y1 + 1):
		for px in range(x0, x1 + 1):
			var point := Vector2(px + 0.5, py + 0.5) / float(PIXELS_PER_MICROCELL)
			var distance := point.distance_to(Geometry2D.get_closest_point_to_segment(point, a, b)) * 10.0
			var value := int(round(clampf(1.0 - distance / (2.0 * STRIP_HALF), 0.0, 1.0) * 255.0))
			var index := py * size + px
			if value > bytes[index]:
				bytes[index] = value


static func _stamp_piece(bytes: PackedByteArray, size: int, pos: Vector2i, mask: int) -> void:
	var corner_turns := -1
	if BuildingModels3D.EARTHWORK_CORNER_TURNS.has(mask):
		corner_turns = int(BuildingModels3D.EARTHWORK_CORNER_TURNS[mask])
	var x0 := maxi(0, int(floor((float(pos.x) - REACH) * PIXELS_PER_MICROCELL)))
	var x1 := mini(size - 1, int(ceil((float(pos.x) + 1.0 + REACH) * PIXELS_PER_MICROCELL)))
	var y0 := maxi(0, int(floor((float(pos.y) - REACH) * PIXELS_PER_MICROCELL)))
	var y1 := mini(size - 1, int(ceil((float(pos.y) + 1.0 + REACH) * PIXELS_PER_MICROCELL)))
	var center := Vector2(pos) + Vector2(0.5, 0.5)
	for py in range(y0, y1 + 1):
		for px in range(x0, x1 + 1):
			# Dal centro del pezzo, in metri del modello: x verso est, y verso nord.
			var local := (Vector2(px + 0.5, py + 0.5) / float(PIXELS_PER_MICROCELL) - center) * 10.0
			var point := Vector2(local.x, -local.y)
			var distance := INF
			if corner_turns >= 0:
				distance = _corner_distance(_unturn(point, corner_turns))
			else:
				distance = point.length() * STONES_HALF / CENTER_RADIUS
				for side in range(4):
					if mask & (1 << side):
						distance = minf(distance, _arm_distance(_unturn(point, side)))
			var value := int(round(clampf(1.0 - distance / (2.0 * STRIP_HALF), 0.0, 1.0) * 255.0))
			var index := py * size + px
			if value > bytes[index]:
				bytes[index] = value


# Il punto nel pezzo com'era prima dei suoi quarti di giro in senso orario (x est, y nord): un giro all'indietro è
# (x, y) -> (-y, x).
static func _unturn(point: Vector2, turns: int) -> Vector2:
	var p := point
	for _i in range(turns):
		p = Vector2(-p.y, p.x)
	return p


# Distanza dalla linea del braccio nord (da (0, 0) a (0, 5), con l'ondeggiare del modello).
static func _arm_distance(p: Vector2) -> float:
	var y := clampf(p.y, 0.0, HALF_CELL)
	var x := MEANDER * sin(PI * y / HALF_CELL)
	return p.distance_to(Vector2(x, y))


# Distanza dalla linea dell'angolo nord-est (quarto d'arco attorno a (5, 5) da (0, 5) a (5, 0)).
static func _corner_distance(p: Vector2) -> float:
	var d := p - Vector2(HALF_CELL, HALF_CELL)
	var angle := atan2(d.y, d.x)
	if angle < 0.0:
		angle += TAU
	var s := (angle - PI) / (PI / 2.0)
	if s < 0.0 or s > 1.0:
		return minf(p.distance_to(Vector2(0.0, HALF_CELL)), p.distance_to(Vector2(HALF_CELL, 0.0)))
	return absf(d.length() - (HALF_CELL - MEANDER * sin(PI * s)))
