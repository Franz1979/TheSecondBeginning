class_name Traps3D
extends RefCounted

# Oggetto 3D: le trappole montate di UNA cella (TrapsSnapshot3D, 2026-11-27). Modelli nostri (SOURCES_PER_GIOCO/blender/
# scripts/traps.py): in metri (scala 0,1 = una microcella da 10 m), centrati nell'origine e lunghi lungo +X, girati qui
# verso l'angolo del 2D. Le corde delle braccia dell'imbuto vanno da x 0 a x 1 m: si allungano fino al palo dopo. Un
# MultiMesh per modello presente nella cella.

const MODEL_DIR := "res://render3d/assets/models/props/"
const MODEL_SCALE := 0.1
const MODELS := [
	"rete", "rete_rotta", "nassa", "nassa_rotta", "laccio", "laccio_rotto", "fossa", "fossa_rotta",
	"cesto", "cesto_chiuso", "cesto_rotto", "imbuto_recinto", "imbuto_recinto_rotto", "imbuto_palo", "imbuto_corda",
]
# La nassa sta mezza nell'acqua: il suo centro (0,1 m sopra l'origine del modello) poco sotto la superficie.
const WATER_SINK := 0.02
# Nel ruscello (2026-11-28): l'acqua è il letto stesso, un solco nel terreno (StreamMask3D.bed_depth_at), non il livello
# fisso di fiumi e laghi (WATER_SURFACE): la nassa va sul letto, un poco dentro.
const STREAM_SINK := 0.01
# Modelli più grandi della scala comune (richiesta utente 2026-11-28: cesto a caduta +20%).
const MODEL_ENLARGE := {"cesto": 1.2, "cesto_chiuso": 1.2, "cesto_rotto": 1.2}


# stream_mask: maschera del ruscello della cella (StreamMask3D, null = niente ruscello).
static func build(snapshot: TrapsSnapshot3D, base_global: Vector2, material: Material, stream_mask: Image = null) -> Node3D:
	if snapshot.size() == 0:
		return null
	var meshes: Array = []
	var transforms: Array = []
	var index_by_model := {}
	for i in range(snapshot.size()):
		var model := snapshot.models[i]
		if not index_by_model.has(model):
			var mesh := ModelMesh3D.load_mesh(MODEL_DIR + "trap_" + model + ".glb")
			if mesh == null:
				continue
			index_by_model[model] = meshes.size()
			meshes.append(mesh)
			transforms.append([])
		var position := snapshot.positions[i]
		if snapshot.in_water[i] == 1:
			position = _snap_to_stream_water(position, stream_mask)
		var y := GroundHeight3D.land_height(base_global.x + position.x, base_global.y + position.y)
		if snapshot.in_water[i] == 1:
			var bed := _stream_bed(base_global, position, stream_mask)
			y = bed - STREAM_SINK if bed != INF else GroundHeight3D.WATER_SURFACE - WATER_SINK
		var length := snapshot.lengths[i]
		var scale := MODEL_SCALE * float(MODEL_ENLARGE.get(model, 1.0))
		var size := Vector3(length if length > 0.0 else scale, scale, scale)
		# +X del modello verso l'angolo del 2D (x = est, y = sud del 2D = +Z del 3D).
		var basis := Basis(Vector3.UP, -snapshot.angles[i]) * Basis.from_scale(size)
		(transforms[index_by_model[model]] as Array).append(Transform3D(basis, Vector3(position.x, y, position.y)))
	var root := Node3D.new()
	root.name = "Traps"
	root.add_child(MultiMeshGroup3D.build("Models", meshes, transforms, material, [], true))
	return root


# La nassa sull'acqua del ruscello 3D (2026-11-28, richiesta utente: stava sulla riva). Il punto d'acqua viene dal 2D,
# ma il ruscello 3D segue una linea levigata (StreamMask3D.smooth_path) che se ne scosta fino a mezza microcella: qui si
# cerca attorno, entro SNAP_RADIUS_PX pixel della maschera, il pixel con più acqua (R, 1 al centro), a parità il più
# vicino. Senza ruscello (fiume, lago) o senz'acqua attorno la posizione resta quella del 2D.
const SNAP_RADIUS_PX := 3


static func _snap_to_stream_water(position: Vector2, stream_mask: Image) -> Vector2:
	if stream_mask == null:
		return position
	var size := stream_mask.get_width()
	var px := StreamMask3D.PIXELS_PER_MICROCELL
	var cx := int(floor(position.x * px))
	var cy := int(floor(position.y * px))
	var best := 0.5
	var best_distance := INF
	var best_pixel := Vector2i(-1, -1)
	for dy in range(-SNAP_RADIUS_PX, SNAP_RADIUS_PX + 1):
		for dx in range(-SNAP_RADIUS_PX, SNAP_RADIUS_PX + 1):
			var x := cx + dx
			var y := cy + dy
			if x < 0 or y < 0 or x >= size or y >= size or dx * dx + dy * dy > SNAP_RADIUS_PX * SNAP_RADIUS_PX:
				continue
			var water := stream_mask.get_pixel(x, y).r
			var distance := float(dx * dx + dy * dy)
			if water > best + 0.01 or (absf(water - best) <= 0.01 and distance < best_distance):
				best = maxf(best, water)
				best_distance = distance
				best_pixel = Vector2i(x, y)
	if best_pixel.x < 0:
		return position
	return (Vector2(best_pixel) + Vector2(0.5, 0.5)) / float(px)


# Quota del letto del ruscello sotto `position` (microcelle locali), come la disegna TerrainMesh3D: terreno meno il solco
# ai quattro angoli della microcella, mescolati per la posizione dentro di lei. INF se lì non c'è ruscello (fiume, lago).
static func _stream_bed(base_global: Vector2, position: Vector2, stream_mask: Image) -> float:
	if stream_mask == null:
		return INF
	var i := int(floor(position.x))
	var j := int(floor(position.y))
	var fx := position.x - float(i)
	var fy := position.y - float(j)
	var depth := 0.0
	var heights: Array[float] = []
	for corner in [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i, j + 1), Vector2i(i + 1, j + 1)]:
		var d := StreamMask3D.bed_depth_at(stream_mask, corner.x, corner.y)
		depth = maxf(depth, d)
		heights.append(GroundHeight3D.land_height(base_global.x + corner.x, base_global.y + corner.y) - d)
	if depth <= 0.0:
		return INF
	return lerpf(lerpf(heights[0], heights[1], fx), lerpf(heights[2], heights[3], fx), fy)
