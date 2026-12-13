class_name PaintedRock3D
extends RefCounted

# Oggetto 3D: la pittura delle rocce dipinte (2026-12-13, Pitture rupestri) di UNA macrocella. Richiesta utente: a video la
# roccia NON cambia, il giocatore vede la stessa roccia che si colora. Quindi qui non c'è nessuna roccia: solo lo strato di
# pittura preparato da SOURCES_PER_GIOCO/blender/scripts/painted_rock.py sulle 3 rocce della cava (stesse unità), messo con
# la stessa forma e la stessa trasformazione della roccia (Rock3D.variant_of/transform_of). Due fasi: cantiere (le prime
# figure e la pietra del colore) e finita. Le pitture sbiadiscono (lifespan 5 anni): l'opacità segue l'Integrità a gradini.

const MODEL_DIR := "res://render3d/assets/models/painted_rock/"
# Indice = fase × 3 + forma (Rock3D.MODELS).
const MODELS := [
	"painted_rock_medium_1_1_cantiere", "painted_rock_medium_2_1_cantiere", "painted_rock_medium_3_1_cantiere",
	"painted_rock_medium_1_2_finita", "painted_rock_medium_2_2_finita", "painted_rock_medium_3_2_finita",
]
# Gradini di sbiadimento: l'opacità cambia solo a ogni decimo di Integrità, così lo strato si rifà di rado (una volta ogni
# sei mesi circa con 5 anni di vita).
const FADE_STEPS := 10
# Opacità a Integrità quasi zero: si vede ancora l'ombra delle figure, poi l'edificio sparisce e le rocce tornano normali.
const FADE_MIN := 0.15

static var _meshes: Array = []
static var _material: StandardMaterial3D = null


# Opacità della pittura di `building`, a gradini. Il cantiere è sempre pieno (pittura fresca).
static func fade_of(building: Building) -> float:
	if not building.is_complete or building.rules == null or building.rules.max_durability <= 0:
		return 1.0
	var ratio := clampf(building.current_durability / float(building.rules.max_durability), 0.0, 1.0)
	var step := ceilf(ratio * FADE_STEPS) / float(FADE_STEPS)
	return lerpf(FADE_MIN, 1.0, step)


# null se la cella non ha rocce dipinte visibili.
static func build(snapshot: StoneSnapshot3D, base_global: Vector2) -> Node3D:
	if snapshot.painted.is_empty():
		return null
	if _meshes.is_empty():
		_meshes = ModelMesh3D.load_meshes(MODEL_DIR, MODELS, ".glb")
		_material = FlatMeshBuilder.vertex_color_linear_material()
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var buckets: Array = []
	var colors: Array = []
	for i in range(_meshes.size()):
		buckets.append([])
		colors.append([])
	for pos: Vector2i in snapshot.painted:
		if not snapshot.rock_centers.has(pos):
			continue
		var phase: int = snapshot.painted[pos][0]
		var index := phase * Rock3D.MODELS.size() + Rock3D.variant_of(pos)
		buckets[index].append(Rock3D.transform_of(pos, snapshot.rock_centers[pos], base_global))
		colors[index].append(Color(1.0, 1.0, 1.0, float(snapshot.painted[pos][1])))
	# Niente ombre: la pittura è un velo sulla roccia, l'ombra la fa già la roccia.
	return MultiMeshGroup3D.build("PaintedRocks", _meshes, buckets, _material, colors, false)
