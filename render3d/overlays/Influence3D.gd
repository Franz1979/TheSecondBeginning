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
	for g in range(snapshot.size()):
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
