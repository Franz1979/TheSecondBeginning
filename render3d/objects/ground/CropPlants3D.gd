class_name CropPlants3D
extends RefCounted

# Oggetto 3D: le piantine COLTIVATE dei campi e dell'orto delle prove di UNA macrocella (2026-11-28, passo 3 dei campi),
# dalle stesse voci del 2D ("crop" dell'entry, CultivationService.crop_visual: una per lotto seminato, germogliato o maturo).
# Scelte con l'utente (SOURCES_PER_GIOCO/blender/scripts/crops_review.py):
#   - lotto germogliato: il germoglio nostro (crop_sprout), uguale per ogni specie, come nel 2D;
#   - granaglia matura: la spiga delle granaglie selvatiche (grains_plant), il fiore grigio tinto col crop_color della
#     specie (GroundPlants3D._tintable);
#   - lino maturo: gli steli del lino selvatico (wild_flax_plant_5).
# In file sui colmi tra i solchi della terra (FIELD_ROWS per il campo, girate con lui: solchi est-ovest a sud, nord-sud
# se girato di un quarto; GARDEN_ROWS per l'orto), PER_ROW per fila; piante = ceil(massimo × ratio), come il 2D. Taglia,
# rotazione e tinta fisse per lotto e indice (hash). Senza ombre: sono tante e basse.

const MODEL_DIR := "res://render3d/assets/models/vegetation/ground_plants/"
const SPROUT_MODEL := "crop_sprout"
# Terra seminata (2026-12-05, scelta A dell'utente, sown_review.py): chicchi chiari sui colmi, SEEDS_PER_ROW per fila
# (più fitti delle piantine), quanti in proporzione alle once seminate; appoggiati SOPRA il colmo (SEED_LIFT), non affondati
# come le piante: sono alti un palmo e sparirebbero nella terra. Spariscono quando il lotto germoglia.
const SEED_MODEL := "crop_seed"
const SEED_HEIGHT := 0.015
const SEED_LIFT := 0.009                                  # colmo dei solchi (0,08 m) e un poco
const SEEDS_PER_ROW := 16
const GRAIN_MODEL := "grains_plant"
const FLAX_MODEL := "wild_flax_plant_5"
const FLAX_SPECIES := "flax"
# Altezze in microcelle (1 = 10 m; una persona è 0,3): spiga 1,5 m, lino 1,3 m, germoglio 0,7 m.
const GRAIN_HEIGHT := 0.15
const FLAX_HEIGHT := 0.13
const SPROUT_HEIGHT := 0.072
# File in metri dal centro della microcella del lotto (2D, y verso sud), e mezza lunghezza in x.
const FIELD_ROWS: Array[float] = [-3.9, -1.4, 1.4, 3.9]   # colmi tra i solchi del pezzo field_terra (field.py)
const FIELD_HALF_X := 3.8
const GARDEN_ROWS: Array[float] = [-1.6, 0.0, 1.6]        # colmi tra i solchi dell'orto (trial_garden.py)
const GARDEN_X := Vector2(-3.0, 2.4)                      # x dell'aiuola (GARDEN_BED_RECT, un poco dentro)
const PER_ROW := 10
const JITTER := 0.2                                       # metri
const SIZE_RANGE := Vector2(0.85, 1.1)
const TONES := [Color(1.0, 1.0, 1.0), Color(0.9, 0.97, 0.9), Color(1.04, 1.0, 0.9), Color(0.95, 1.0, 0.97)]
const SINK := 0.005

static var _meshes: Dictionary = {} # chiave -> [Mesh, altezza della forma]


# items: le voci "crop" dei terreni coltivati della cella, ognuna con "cell" (microcella del lotto), "phase", "ratio",
# "color", "species", più "garden" (orto delle prove) e "turns" (quarti di giro del campo).
static func build(items: Array, base_global: Vector2) -> Node3D:
	var meshes: Array = []
	var transforms: Array = []
	var colors: Array = []
	var index_of: Dictionary = {}
	for item: Dictionary in items:
		var ready := int(item.get("phase", 0)) == CultivationService.Phase.READY
		var sown := int(item.get("phase", 0)) == CultivationService.Phase.SOWN
		var species := String(item.get("species", ""))
		var key: String
		if sown:
			key = SEED_MODEL
		elif not ready:
			key = SPROUT_MODEL
		elif species == FLAX_SPECIES:
			key = FLAX_MODEL
		else:
			key = GRAIN_MODEL + "/" + (item.get("color", Color.WHITE) as Color).to_html(false)
		var entry := _mesh_entry(key, item.get("color", Color.WHITE))
		if entry.is_empty():
			continue
		if not index_of.has(key):
			index_of[key] = meshes.size()
			meshes.append(entry[0])
			transforms.append([])
			colors.append([])
		var k: int = index_of[key]
		var height := SEED_HEIGHT if sown else (SPROUT_HEIGHT if not ready else (FLAX_HEIGHT if species == FLAX_SPECIES else GRAIN_HEIGHT))
		var per_row := SEEDS_PER_ROW if sown else PER_ROW
		var unit := height / maxf(float(entry[1]), 0.001)
		var garden := bool(item.get("garden", false))
		var rows: Array[float] = GARDEN_ROWS if garden else FIELD_ROWS
		var x_range := GARDEN_X if garden else Vector2(-FIELD_HALF_X, FIELD_HALF_X)
		var turns := int(item.get("turns", 0))
		var lot: Vector2i = item.get("cell", Vector2i.ZERO)
		var count := ceili(float(rows.size() * per_row) * clampf(float(item.get("ratio", 0.0)), 0.0, 1.0))
		for i in range(count):
			var h := hash(Vector3i(lot.x, lot.y, i * 7 + 3))
			var row := rows[i / per_row]
			var t := float(i % per_row) / float(per_row - 1)
			var local := Vector2(lerpf(x_range.x, x_range.y, t) + _unit(h) * 2.0 * JITTER - JITTER,
				row + _unit(h / 997) * 2.0 * JITTER - JITTER)
			# Il campo girato di un quarto ha i solchi nord-sud: file girate con lui.
			if turns % 2 == 1:
				local = Vector2(-local.y, local.x)
			var pos := Vector2(lot) + Vector2(0.5, 0.5) + local / 10.0
			var size := unit * lerpf(SIZE_RANGE.x, SIZE_RANGE.y, _unit(h / 31))
			var yaw := _unit(h / 7919) * TAU
			var y := GroundHeight3D.land_height(base_global.x + pos.x, base_global.y + pos.y) + (SEED_LIFT if sown else -SINK)
			(transforms[k] as Array).append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size),
				Vector3(pos.x, y, pos.y)))
			(colors[k] as Array).append(TONES[posmod(h / 13, TONES.size())])
	if meshes.is_empty():
		return null
	return MultiMeshGroup3D.build("CropPlants", meshes, transforms, null, colors, false)


static func _unit(h: int) -> float:
	return float(posmod(h, 1000)) / 1000.0


# [forma, altezza della forma] per chiave (germoglio, lino, spiga di un colore); [] se il modello manca.
static func _mesh_entry(key: String, color: Color) -> Array:
	if _meshes.has(key):
		return _meshes[key]
	var model := key.get_slice("/", 0)
	var tint := color if model == GRAIN_MODEL else Color.WHITE
	var mesh := GroundPlants3D._tintable(ModelMesh3D.load_mesh(MODEL_DIR + model + ".gltf"), tint)
	var result: Array = [] if mesh == null else [mesh, mesh.get_aabb().size.y]
	_meshes[key] = result
	return result
