class_name Walkability3D
extends RefCounted

# Sovrapposizione 3D del layer "Percorribilità" 🚧: le microcelle bloccate della griglia del pathfinding di UNA cella, come
# PathfindingDebugOverlay nel 2D (rosso semitrasparente, PathfindingDebugOverlay.BLOCKED_COLOR). Le microcelle bloccate
# consecutive di una riga arrivano già unite (GameStateReader.walkability_runs), ma qui ogni tratto è diviso a quadratini
# di una microcella, così segue il terreno; sull'acqua resta sopra la superficie (altrimenti finirebbe sotto).

const LIFT := 0.04

static var _material: StandardMaterial3D


# runs: tratti bloccati in microcelle locali (altezza 1). base_global: angolo della cella in microcelle assolute.
static func build(runs: Array[Rect2i], base_global: Vector2) -> Node3D:
	var colors := PackedColorArray()
	colors.resize(runs.size())
	colors.fill(PathfindingDebugOverlay.BLOCKED_COLOR)
	return build_colored(runs, colors, base_global)


# Stessa cosa con un colore per tratto (2026-11-29, layer 🪤 Trappole e 💧 Copertura acqua: TrapLayerOverlay e
# WaterCoverageOverlay danno rettangoli anche alti più di una microcella, divisi qui a quadratini come i tratti).
static func build_colored(runs: Array[Rect2i], run_colors: PackedColorArray, base_global: Vector2) -> Node3D:
	if runs.is_empty():
		return null
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	for r in range(runs.size()):
		var run := runs[r]
		var color := run_colors[r]
		for row in range(run.position.y, run.end.y):
			var y0 := float(row)
			var y1 := float(row + 1)
			# Altezze sul bordo superiore e inferiore, calcolate una volta per colonna e condivise dai quadratini vicini.
			var top: Array[Vector3] = []
			var bottom: Array[Vector3] = []
			for x in range(run.position.x, run.end.x + 1):
				top.append(_on_ground(Vector2(x, y0), base_global))
				bottom.append(_on_ground(Vector2(x, y1), base_global))
			for i in range(run.size.x):
				vertices.append_array(PackedVector3Array([top[i], bottom[i + 1], top[i + 1], top[i], bottom[i], bottom[i + 1]]))
				for k in range(6):
					colors.append(color)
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


static func _on_ground(local: Vector2, base_global: Vector2) -> Vector3:
	var height := maxf(GroundHeight3D.land_height(base_global.x + local.x, base_global.y + local.y), GroundHeight3D.WATER_SURFACE)
	return Vector3(local.x, height + LIFT, local.y)


static func _get_material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _material
