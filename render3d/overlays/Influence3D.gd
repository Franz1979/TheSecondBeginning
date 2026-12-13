class_name Influence3D
extends RefCounted

# Sovrapposizione 3D: i cerchi di influenza di UNA cella (InfluenceSnapshot3D), come InfluenceLayerOverlay e
# InfluenceFootprintOverlay nel 2D: riempimento trasparente e bordo nel colore del tipo (InfluenceFootprintOverlay.COLORS),
# poggiati sul terreno e appena sollevati (seguono le colline). Senza luce né ombre: è interfaccia, non mondo.
#
# Gruppo "unione" (layer): come il CanvasGroup del 2D, colore e trasparenza uniformi anche dove i cerchi si
# sovrappongono — ogni cerchio riempie solo la parte fuori dai cerchi precedenti (pezzi del riempimento ritagliati contro
# quei cerchi) — e il contorno è solo il bordo esterno dell'unione (tratti col punto medio fuori da tutti gli altri).

const BORDER_SCALE := 0.6
# Un filo sopra le aree di lavoro (WorkAreas3D.LIFT), così le due cose non si mescolano a strisce.
const LIFT := 0.035
# Riempimento a "spicchi di anello": anelli ogni RING_STEP microcelle (al massimo MAX_RINGS), così segue il terreno.
const RING_STEP := 1.0
const MAX_RINGS := 32

static var _material: StandardMaterial3D


# base_global: angolo della cella in microcelle assolute. null se non c'è niente da mostrare.
static func build(snapshot: InfluenceSnapshot3D, base_global: Vector2) -> Node3D:
	if snapshot.size() == 0:
		return null
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var segments: int = InfluenceFootprintOverlay.CIRCLE_POINTS
	var width := InfluenceFootprintOverlay.BORDER_WIDTH / float(MicroCellRenderer.CELL_SIZE) * BORDER_SCALE
	for g in range(snapshot.colors.size()):
		var base_color := snapshot.colors[g]
		var fill_color := Color(base_color.r, base_color.g, base_color.b, snapshot.fill_alphas[g])
		var border_color := Color(base_color.r, base_color.g, base_color.b, snapshot.border_alphas[g])
		var group := snapshot.circles[g]
		var union := snapshot.unions[g]
		for i in range(group.size()):
			# Unione: si ritaglia contro i cerchi precedenti (riempimento) e si scartano i tratti dentro gli altri (bordo).
			var previous := group.slice(0, i) if union else PackedVector3Array()
			_add_fill(vertices, colors, group[i], previous, segments, fill_color, base_global)
			_add_border(vertices, colors, group, i, union, segments, width, border_color, base_global)
	for t in range(snapshot.territory_colors.size()):
		var base_color := snapshot.territory_colors[t]
		# Tutto il territorio chiaro, poi sopra il consolidato con l'alfa che sovrapposta dà FILL_ALPHA (come il 2D).
		_add_territory_fill(vertices, colors, snapshot.territory_polygons[t],
			Color(base_color.r, base_color.g, base_color.b, InfluenceLayerOverlay.RECENT_FILL_ALPHA), base_global)
		_add_territory_fill(vertices, colors, snapshot.territory_consolidated[t],
			Color(base_color.r, base_color.g, base_color.b,
				(InfluenceFootprintOverlay.FILL_ALPHA - InfluenceLayerOverlay.RECENT_FILL_ALPHA) / (1.0 - InfluenceLayerOverlay.RECENT_FILL_ALPHA)),
			base_global)
		_add_territory_border(vertices, colors, snapshot.territory_outlines[t], width,
			Color(base_color.r, base_color.g, base_color.b, 1.0), base_global)
	if vertices.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _get_material()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var node := Node3D.new()
	node.add_child(instance)
	return node


# Spicchi di anello del cerchio `circle` (x, y, raggio), ognuno ritagliato contro i cerchi `clip` (si tiene la parte fuori).
static func _add_fill(vertices: PackedVector3Array, colors: PackedColorArray, circle: Vector3, clip: PackedVector3Array,
		segments: int, color: Color, base_global: Vector2) -> void:
	var center := Vector2(circle.x, circle.y)
	var radius := circle.z
	var rings := clampi(ceili(radius / RING_STEP), 1, MAX_RINGS)
	for ring in range(rings):
		var r0 := radius * float(ring) / rings
		var r1 := radius * float(ring + 1) / rings
		for k in range(segments):
			var dir_a := Vector2.from_angle(TAU * float(k) / segments)
			var dir_b := Vector2.from_angle(TAU * float(k + 1) / segments)
			var poly := PackedVector2Array([center + dir_a * r0, center + dir_a * r1, center + dir_b * r1, center + dir_b * r0])
			for other in clip:
				poly = _clip_outside(poly, Vector2(other.x, other.y), other.z)
				if poly.size() < 3:
					break
			if poly.size() < 3:
				continue
			for t in range(1, poly.size() - 1):
				_add_triangle(vertices, colors, poly[0], poly[t], poly[t + 1], color, base_global)


# Bordo del cerchio `index` del gruppo: striscia verso l'interno, a pezzi di circa una microcella (segue il terreno);
# nell'unione salta i tratti il cui punto medio è dentro un altro cerchio (come InfluenceLayerOverlay._draw_outline).
static func _add_border(vertices: PackedVector3Array, colors: PackedColorArray, group: PackedVector3Array, index: int,
		union: bool, segments: int, width: float, color: Color, base_global: Vector2) -> void:
	var center := Vector2(group[index].x, group[index].y)
	var radius := group[index].z
	var inner := maxf(0.0, radius - width)
	for k in range(segments):
		var angle_a := TAU * float(k) / segments
		var angle_b := TAU * float(k + 1) / segments
		if union and _is_inside_other(center + Vector2.from_angle((angle_a + angle_b) * 0.5) * radius, group, index):
			continue
		var pieces := maxi(1, ceili(radius * (angle_b - angle_a)))
		for p in range(pieces):
			var dir0 := Vector2.from_angle(lerpf(angle_a, angle_b, float(p) / pieces))
			var dir1 := Vector2.from_angle(lerpf(angle_a, angle_b, float(p + 1) / pieces))
			var a := center + dir0 * radius
			var b := center + dir1 * radius
			var c := center + dir1 * inner
			var d := center + dir0 * inner
			_add_triangle(vertices, colors, a, c, b, color, base_global)
			_add_triangle(vertices, colors, a, d, c, color, base_global)


# Territorio (2026-12-12, passo 3): riempimento a quadratini di una microcella, così segue il terreno. Si guarda la
# griglia degli angoli: microcella con i 4 angoli dentro l'unione = quadratino intero; sul bordo (angoli misti, o centro
# dentro) = il quadratino ritagliato contro ogni poligono che lo tocca (pezzi convessi: quadrato ∩ elastico o striscia).
# Solo dentro la cella [0, World.WIDTH] × [0, World.HEIGHT]: il resto lo disegnano le celle vicine.
static func _add_territory_fill(vertices: PackedVector3Array, colors: PackedColorArray, polygons: Array, color: Color,
		base_global: Vector2) -> void:
	if polygons.is_empty():
		return
	var bounds: Array[Rect2] = []
	var area := Rect2()
	for i in range(polygons.size()):
		var polygon: PackedVector2Array = polygons[i]
		var rect := Rect2(polygon[0], Vector2.ZERO)
		for point in polygon:
			rect = rect.expand(point)
		bounds.append(rect)
		area = rect if i == 0 else area.merge(rect)
	var x0 := clampi(floori(area.position.x), 0, World.WIDTH)
	var y0 := clampi(floori(area.position.y), 0, World.HEIGHT)
	var x1 := clampi(ceili(area.end.x), 0, World.WIDTH)
	var y1 := clampi(ceili(area.end.y), 0, World.HEIGHT)
	if x1 <= x0 or y1 <= y0:
		return
	var columns := x1 - x0 + 1
	var corners := PackedByteArray()
	corners.resize(columns * (y1 - y0 + 1))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			corners[(y - y0) * columns + (x - x0)] = 1 if _inside_any(Vector2(x, y), polygons, bounds) else 0
	for y in range(y0, y1):
		for x in range(x0, x1):
			var row := (y - y0) * columns + (x - x0)
			var inside := corners[row] + corners[row + 1] + corners[row + columns] + corners[row + columns + 1]
			var a := Vector2(x, y)
			var b := Vector2(x + 1, y)
			var c := Vector2(x + 1, y + 1)
			var d := Vector2(x, y + 1)
			if inside == 4:
				_add_triangle(vertices, colors, a, b, c, color, base_global)
				_add_triangle(vertices, colors, a, c, d, color, base_global)
				continue
			if inside == 0 and not _inside_any(Vector2(x + 0.5, y + 0.5), polygons, bounds):
				continue
			var square := PackedVector2Array([a, b, c, d])
			var square_rect := Rect2(a, Vector2.ONE)
			for i in range(polygons.size()):
				if not bounds[i].intersects(square_rect):
					continue
				for piece in Geometry2D.intersect_polygons(square, polygons[i]):
					# Quadrato ∩ poligono convesso: nessun buco possibile.
					if piece.size() < 3:
						continue
					for k in range(1, piece.size() - 1):
						_add_triangle(vertices, colors, piece[0], piece[k], piece[k + 1], color, base_global)


static func _inside_any(point: Vector2, polygons: Array, bounds: Array[Rect2]) -> bool:
	for i in range(polygons.size()):
		if bounds[i].has_point(point) and Geometry2D.is_point_in_polygon(point, polygons[i]):
			return true
	return false


# Bordo esterno del territorio: una striscia centrata su ogni tratto (già lungo al più una microcella, segue il terreno).
# Solo i tratti col punto medio dentro la cella: quelli fuori li disegna la cella vicina.
static func _add_territory_border(vertices: PackedVector3Array, colors: PackedColorArray, outlines: Array, width: float,
		color: Color, base_global: Vector2) -> void:
	var cell_rect := Rect2(0.0, 0.0, World.WIDTH, World.HEIGHT)
	var half := width * 0.5
	for polyline in outlines:
		var points: PackedVector2Array = polyline
		for k in range(points.size() - 1):
			var p0 := points[k]
			var p1 := points[k + 1]
			if not cell_rect.has_point((p0 + p1) * 0.5) or p0.is_equal_approx(p1):
				continue
			var normal := (p1 - p0).normalized().orthogonal() * half
			_add_triangle(vertices, colors, p0 - normal, p1 - normal, p1 + normal, color, base_global)
			_add_triangle(vertices, colors, p0 - normal, p1 + normal, p0 + normal, color, base_global)


static func _is_inside_other(point: Vector2, group: PackedVector3Array, own_index: int) -> bool:
	for j in range(group.size()):
		if j == own_index:
			continue
		if point.distance_squared_to(Vector2(group[j].x, group[j].y)) < group[j].z * group[j].z:
			return true
	return false


# Sutherland-Hodgman con regione "fuori dal cerchio": i pezzi sono piccoli, il taglio lungo una corda basta.
static func _clip_outside(poly: PackedVector2Array, center: Vector2, radius: float) -> PackedVector2Array:
	var r2 := radius * radius
	# Scarto rapido: pezzo lontano dal cerchio, resta intero.
	var bounds := Rect2(poly[0], Vector2.ZERO)
	for point in poly:
		bounds = bounds.expand(point)
	if bounds.grow(radius).has_point(center) == false:
		return poly
	var out := PackedVector2Array()
	var n := poly.size()
	for k in range(n):
		var a := poly[k]
		var b := poly[(k + 1) % n]
		var a_out := a.distance_squared_to(center) >= r2
		var b_out := b.distance_squared_to(center) >= r2
		if a_out and b_out:
			out.append(b)
		elif a_out:
			out.append(_crossing(a, b, center, radius))
		elif b_out:
			out.append(_crossing(a, b, center, radius))
			out.append(b)
	return out


# Punto del segmento a-b sulla circonferenza (un estremo dentro, l'altro fuori: una sola soluzione in [0, 1]).
static func _crossing(a: Vector2, b: Vector2, center: Vector2, radius: float) -> Vector2:
	var d := b - a
	var f := a - center
	var qa := d.dot(d)
	if qa <= 0.0:
		return a
	var qb := 2.0 * f.dot(d)
	var qc := f.dot(f) - radius * radius
	var root := sqrt(maxf(0.0, qb * qb - 4.0 * qa * qc))
	var t := (-qb - root) / (2.0 * qa)
	if t < 0.0 or t > 1.0:
		t = (-qb + root) / (2.0 * qa)
	return a + d * clampf(t, 0.0, 1.0)


static func _add_triangle(vertices: PackedVector3Array, colors: PackedColorArray, a: Vector2, b: Vector2, c: Vector2,
		color: Color, base_global: Vector2) -> void:
	vertices.append(_on_ground(a, base_global))
	vertices.append(_on_ground(b, base_global))
	vertices.append(_on_ground(c, base_global))
	colors.append(color)
	colors.append(color)
	colors.append(color)


static func _on_ground(local: Vector2, base_global: Vector2) -> Vector3:
	return Vector3(local.x, GroundHeight3D.land_height(base_global.x + local.x, base_global.y + local.y) + LIFT, local.y)


static func _get_material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.vertex_color_use_as_albedo = true
		# Colori dei tipi come nel 2D (sRGB).
		_material.vertex_color_is_srgb = true
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _material
