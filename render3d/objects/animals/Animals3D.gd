class_name Animals3D
extends Node3D

# Oggetto 3D: gli animali come pupazzi semplici fatti a codice (2026-11-21, richiesta utente, passo 1: come le persone).
# Un quadrupede comune per tutte le specie (busto, testa, quattro zampe): cambiano solo le proporzioni, da SHAPES per
# specie selvatica (i domestici usano quella d'origine, come la sagoma del 2D). Lunghezza, colore, grandezza per età,
# posizione e direzione vengono dal 2D (GameStateReader.animals); le zampe vanno con la strada fatta (WalkSteps3D),
# a coppie in diagonale come al trotto. Anello a terra per l'animale selezionato.
# Leggero come le persone: una MultiMesh per pezzo, creata una volta; a ogni fotogramma solo le posizioni delle copie.
# Dettagli di specie (orecchie, corna, code, uccelli, salti del coniglio): passo 2.
#
# Modelli Blender per specie (2026-11-28, richiesta utente): con USE_MODELS al posto dei pupazzi ogni specie ha il suo
# modello (SOURCES_PER_GIOCO/blender/scripts/caprines.py, ovines.py, suids.py, equids.py, bovines.py, galliformes.py,
# leporids.py, cervids.py, canids.py), il domestico diverso dal selvatico (AnimalsSnapshot3D.models). Ogni .glb ha il
# corpo nell'origine (muso verso +X, in metri) e UNA zampa all'attacco anteriore sinistro ("<specie>_leg"; i conigli
# "_front_leg" e "_hind_leg" all'attacco posteriore sinistro); le altre zampe sono la stessa specchiata. Il modello si
# porta alla lunghezza del pupazzo (stessa grandezza di prima) e le zampe oscillano attorno all'anca come quelle dei
# pupazzi; gli uccelli hanno due zampe. Una MultiMesh per pezzo e per specie, creata la prima volta che la specie si
# vede. Il codice dei pupazzi resta intero: USE_MODELS = false per tornare indietro (decisione utente: non ancora sicuro).
const USE_MODELS := true
const MODEL_DIR := "res://render3d/assets/models/animals/"
const TWO_LEGGED := ["partridge", "chicken"]
# Nessun animale coi modelli fa l'ombra vera del sole (scelta utente 2026-11-28, prima solo i piccoli sotto 0,8 m): sui
# piccoli si staccava e li faceva sembrare sollevati, sui grandi le zampe che si muovono la facevano sfarfallare e costava
# a ogni fotogramma. Al suo posto, per tutti, la macchia scura a terra (BlobShadows3D), a qualsiasi qualità, come le persone.
# Ombra a macchia allungata dal sole (BlobShadows3D): larga BLOB_WIDTH lunghezze dell'animale, lunga quanto la sua altezza
# per la stagione più BLOB_EXTRA lunghezze (il corpo è lungo e basso), poco sopra il terreno (in lunghezze).
const BLOB_WIDTH := 0.55
const BLOB_EXTRA := 0.35
const BLOB_LIFT := 0.02

# Misure in frazioni della lunghezza della sagoma 2D (coda e orecchie comprese), davanti verso -Z:
# leg = altezza delle zampe, body = lunghezza / altezza / larghezza del busto, head = grandezza della testa,
# head_up = quanto la testa sta sopra il centro del busto (in altezze del busto).
const SHAPES := {
	"rabbit": {"leg": 0.1, "body": Vector3(0.62, 0.38, 0.38), "head": 0.3, "head_up": 0.35},
	"deer": {"leg": 0.48, "body": Vector3(0.6, 0.26, 0.22), "head": 0.17, "head_up": 1.4},
	"boar": {"leg": 0.2, "body": Vector3(0.66, 0.36, 0.3), "head": 0.26, "head_up": 0.1},
	"tarpan": {"leg": 0.42, "body": Vector3(0.58, 0.28, 0.22), "head": 0.18, "head_up": 1.2},
	"wild_donkey": {"leg": 0.4, "body": Vector3(0.58, 0.28, 0.22), "head": 0.19, "head_up": 1.1},
	"aurochs": {"leg": 0.32, "body": Vector3(0.62, 0.36, 0.3), "head": 0.19, "head_up": 0.4},
	"mouflon": {"leg": 0.34, "body": Vector3(0.58, 0.3, 0.26), "head": 0.2, "head_up": 0.8},
	"bezoar": {"leg": 0.36, "body": Vector3(0.58, 0.3, 0.25), "head": 0.2, "head_up": 0.9},
	"wolf": {"leg": 0.3, "body": Vector3(0.56, 0.24, 0.2), "head": 0.21, "head_up": 0.6},
	"partridge": {"leg": 0.12, "body": Vector3(0.6, 0.48, 0.48), "head": 0.3, "head_up": 0.7},
}
const DEFAULT_SHAPE := {"leg": 0.3, "body": Vector3(0.6, 0.3, 0.25), "head": 0.2, "head_up": 0.6}
# Grandezza rispetto alla sagoma 2D, uguale per tutte le specie (2026-11-21, richiesta utente: troppo grandi, -20%). La
# sagoma 2D è vista dall'alto con orecchie e coda; nel 3D zampe e altezza la fanno sembrare più grossa.
const SIZE_3D := 0.8
# Un altro -20% per tutti tranne coniglio e pernice (2026-11-21, richiesta utente: gli animali grossi sembravano ancora
# troppo grandi). Vale anche per i domestici, che usano la specie d'origine.
const LARGE_SIZE_3D := 0.8
const FULL_SIZE_SPECIES := ["rabbit", "partridge"]
# Zampe: spessore (frazione della lunghezza) e attacco sotto il busto (frazioni di larghezza e lunghezza del busto).
const LEG_THICK := 0.07
const LEG_SPREAD := Vector2(0.3, 0.32)
const LEG_SWING := 0.5
# Un passo ogni STRIDE lunghezze del corpo.
const STRIDE := 0.7
# Sotto questa strada in un fotogramma (microcelle) l'animale è fermo: zampe dritte.
const MOVING_MIN := 0.0005
const LEG_DARKEN := 0.25
# Raggio della figura per l'anello di selezione (in lunghezze dell'animale): la striscia di spessore fisso parte da lì.
const RING_RADIUS := 0.45
# Corda della cavezza (2026-11-28, come la RopeDrawer del 2D: LedAnimalBodyService.ROPE_COLOR / STAKE_COLOR, copiati qui
# perché il 3D legge il gioco solo da GameStateReader): dalla mano di chi lo conduce (o dal paletto, se legato) al collo
# dell'animale, un po' lenta (SAG: frazione della lunghezza al centro). Misure in microcelle.
const ROPE_COLOR := Color(0.62, 0.5, 0.32)
const STAKE_COLOR := Color(0.36, 0.25, 0.14)
const ROPE_THICK := 0.008
const ROPE_SEGMENTS := 6
const ROPE_SAG := 0.08
const ROPE_SAG_TIED := 0.14
# Mano all'altezza del fianco di un adulto (pupazzo alto 0,3, People3D), un poco verso l'animale.
const HAND_HEIGHT := 0.12
const HAND_REACH := 0.03
const STAKE_HEIGHT := 0.07
const STAKE_RADIUS := 0.012
# Collo nel modello: frazioni della lunghezza (dalla coda verso il muso, +X) e dell'altezza del corpo.
const NECK_ALONG := 0.78
const NECK_UP := 0.72

enum Part { BODY, HEAD, LEG_FL, LEG_FR, LEG_BL, LEG_BR, RING, ROPE, STAKE }

# Un blocco di dati per pezzo, consegnato al motore una volta per fotogramma (InstanceBuffer3D).
var _buffers: Array[InstanceBuffer3D] = []
var _steps := WalkSteps3D.new()
# Modelli per nome (USE_MODELS): {"body", "front", "hind": InstanceBuffer3D (hind = front se la zampa è una sola),
# "front_hip", "hind_hip": Vector3 (attacchi di sinistra), "length": lunghezza del corpo, "two_legs": bool}; {} se manca.
var _models: Dictionary = {}
var _blobs: BlobShadows3D
# Collo di ogni animale di questo fotogramma (per indice dello snapshot; INF = non disegnato): ci si attacca la corda.
var _necks := PackedVector3Array()


func _init(material: Material) -> void:
	name = "Animals"
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.5
	capsule.height = 1.0
	capsule.radial_segments = 8
	capsule.rings = 2
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.5
	cylinder.bottom_radius = 0.5
	cylinder.height = 1.0
	cylinder.radial_segments = 5
	cylinder.rings = 1
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 12
	sphere.rings = 6
	for part in Part.values():
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = part != Part.RING
		match part:
			Part.ROPE, Part.STAKE:
				multimesh.mesh = cylinder
			Part.BODY, Part.HEAD:
				multimesh.mesh = sphere
			Part.RING:
				multimesh.mesh = SelectionRing3D.mesh()
			_:
				multimesh.mesh = capsule
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multimesh
		instance.material_override = SelectionRing3D.material() if part == Part.RING else material
		if part == Part.RING or part == Part.ROPE:
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
		_buffers.append(InstanceBuffer3D.new(multimesh))


func update(snapshot: AnimalsSnapshot3D) -> void:
	if USE_MODELS:
		_update_models(snapshot)
		return
	var count := snapshot.size()
	for buffer in _buffers:
		buffer.begin()
	_reset_necks(count)
	for i in range(count):
		var length := snapshot.lengths[i] * SIZE_3D
		if not snapshot.species[i] in FULL_SIZE_SPECIES:
			length *= LARGE_SIZE_3D
		var shape: Dictionary = SHAPES.get(snapshot.species[i], DEFAULT_SHAPE)
		var id := snapshot.ids[i]
		var ground := snapshot.grounds[i]
		var moving := _steps.walked(id, ground) > MOVING_MIN
		var swing := sin(_steps.phase(id, ground, moving, STRIDE * length)) * LEG_SWING
		var facing := snapshot.facings[i]
		var forward := Vector3(facing.x, 0.0, facing.y)
		if forward.length_squared() < 0.0001:
			forward = Vector3.FORWARD
		var place := snapshot.positions[i]
		var y := GroundHeight3D.land_height(ground.x, ground.y)
		var body := Transform3D(Basis.looking_at(forward, Vector3.UP).scaled(Vector3.ONE * length), Vector3(place.x, y, place.y))
		var color := snapshot.colors[i]
		var leg_color := color.darkened(LEG_DARKEN)
		var leg: float = shape["leg"]
		var size: Vector3 = shape["body"]
		var head: float = shape["head"]
		var body_y := leg + size.y * 0.5
		# Busto: ellissoide (x = larghezza, y = altezza, z = lunghezza).
		_put(Part.BODY, body * People3D._box(Vector3(0.0, body_y, 0.0), Vector3(size.z, size.y, size.x)), color)
		var head_center := Vector3(0.0, body_y + size.y * float(shape["head_up"]) * 0.5, -(size.x * 0.5 + head * 0.15))
		_necks[i] = body * head_center
		_put(Part.HEAD, body * People3D._box(head_center, Vector3(head * 0.8, head * 0.8, head * 1.1)), color)
		# Zampe: dall'attacco sotto il busto fino a terra; avanti-sinistra con dietro-destra, come al trotto.
		var top := leg + size.y * 0.25
		var extent := Vector3(LEG_THICK, top, LEG_THICK)
		var lx := size.z * LEG_SPREAD.x
		var lz := size.x * LEG_SPREAD.y
		_put(Part.LEG_FL, body * People3D._limb(Vector3(-lx, top, -lz), extent, swing), leg_color)
		_put(Part.LEG_FR, body * People3D._limb(Vector3(lx, top, -lz), extent, -swing), leg_color)
		_put(Part.LEG_BL, body * People3D._limb(Vector3(-lx, top, lz), extent, -swing), leg_color)
		_put(Part.LEG_BR, body * People3D._limb(Vector3(lx, top, lz), extent, swing), leg_color)
		if snapshot.selected[i] == 1:
			_put(Part.RING, SelectionRing3D.transform(Vector3(place.x, y, place.y), RING_RADIUS * length), Color.WHITE)
	_add_leashes(snapshot)
	for buffer in _buffers:
		buffer.commit()
	_steps.end_frame()


func _put(part: int, transform: Transform3D, color: Color) -> void:
	_buffers[part].add(transform, color)


func _reset_necks(count: int) -> void:
	if _necks.size() != count:
		_necks.resize(count)
	_necks.fill(Vector3.INF)


# Collo nel modello (muso verso +X): verso il davanti e in alto del corpo.
static func _neck_of(aabb: AABB) -> Vector3:
	return Vector3(aabb.position.x + aabb.size.x * NECK_ALONG, aabb.position.y + aabb.size.y * NECK_UP, 0.0)


# Corde della cavezza: dalla mano (o dal paletto, che si disegna) al collo dell'animale condotto.
func _add_leashes(snapshot: AnimalsSnapshot3D) -> void:
	for k in range(snapshot.leash_animals.size()):
		var index := snapshot.leash_animals[k]
		if index < 0 or index >= _necks.size() or _necks[index] == Vector3.INF:
			continue
		var neck := _necks[index]
		var spot := snapshot.leash_hands[k]
		var ground := snapshot.leash_grounds[k]
		var y := GroundHeight3D.land_height(ground.x, ground.y)
		var tied := snapshot.leash_tied[k] == 1
		var hand := Vector3(spot.x, y + STAKE_HEIGHT, spot.y)
		if tied:
			_put(Part.STAKE, Transform3D(Basis.from_scale(Vector3(STAKE_RADIUS * 2.0, STAKE_HEIGHT, STAKE_RADIUS * 2.0)),
				Vector3(spot.x, y + STAKE_HEIGHT * 0.5, spot.y)), STAKE_COLOR)
		else:
			var toward := Vector2(neck.x - spot.x, neck.z - spot.y)
			var reach := toward.normalized() * HAND_REACH if toward.length_squared() > 0.000001 else Vector2.ZERO
			hand = Vector3(spot.x + reach.x, y + HAND_HEIGHT, spot.y + reach.y)
		_add_rope(hand, neck, ROPE_SAG_TIED if tied else ROPE_SAG)


# Corda da `a` a `b` in ROPE_SEGMENTS tratti dritti, abbassata al centro (parabola) di `sag` × la lunghezza.
func _add_rope(a: Vector3, b: Vector3, sag: float) -> void:
	var drop := a.distance_to(b) * sag
	var previous := a
	for i in range(1, ROPE_SEGMENTS + 1):
		var t := float(i) / ROPE_SEGMENTS
		var point := a.lerp(b, t) + Vector3.DOWN * drop * 4.0 * t * (1.0 - t)
		var step := point - previous
		var length := step.length()
		if length > 0.00001:
			var along := step / length
			var side := along.cross(Vector3.UP)
			side = side.normalized() if side.length_squared() > 0.000001 else Vector3.RIGHT
			var other := side.cross(along)
			_put(Part.ROPE, Transform3D(Basis(side * ROPE_THICK, along * length, other * ROPE_THICK), (previous + point) * 0.5),
				ROPE_COLOR)
		previous = point


# Come update() ma coi modelli Blender: stessa grandezza, stessa direzione e stesso passo dei pupazzi.
func _update_models(snapshot: AnimalsSnapshot3D) -> void:
	for model in _models.values():
		if not model.is_empty():
			for key in ["body", "front", "hind"]:
				(model[key] as InstanceBuffer3D).begin()
	_buffers[Part.RING].begin()
	_buffers[Part.ROPE].begin()
	_buffers[Part.STAKE].begin()
	_reset_necks(snapshot.size())
	if _blobs == null:
		_blobs = BlobShadows3D.new(self)
	_blobs.begin()
	for i in range(snapshot.size()):
		var model := _model(snapshot.models[i])
		if model.is_empty():
			model = _model(snapshot.species[i])
		if model.is_empty():
			continue
		var length := snapshot.lengths[i] * SIZE_3D
		if not snapshot.species[i] in FULL_SIZE_SPECIES:
			length *= LARGE_SIZE_3D
		var id := snapshot.ids[i]
		var ground := snapshot.grounds[i]
		var moving := _steps.walked(id, ground) > MOVING_MIN
		var swing := sin(_steps.phase(id, ground, moving, STRIDE * length)) * LEG_SWING
		var facing := snapshot.facings[i]
		var forward := Vector3(facing.x, 0.0, facing.y)
		if forward.length_squared() < 0.0001:
			forward = Vector3.FORWARD
		var place := snapshot.positions[i]
		var y := GroundHeight3D.land_height(ground.x, ground.y)
		# +X del modello verso la direzione di marcia, portato alla lunghezza del pupazzo.
		var model_scale := length / float(model["length"])
		var model_basis := Basis.looking_at(forward, Vector3.UP) * Basis(Vector3.UP, PI * 0.5) 			* Basis.from_scale(Vector3.ONE * model_scale)
		var body := Transform3D(model_basis, Vector3(place.x, y, place.y))
		(model["body"] as InstanceBuffer3D).add(body)
		_necks[i] = body * (model["neck"] as Vector3)
		_blobs.add(Vector3(place.x, y, place.y), float(model["height"]) * model_scale, BLOB_WIDTH * length,
			BLOB_LIFT * length, BLOB_EXTRA * length)
		# Zampe: oscillano attorno all'anca (asse Z del modello, di traverso); avanti-sinistra con dietro-destra.
		var front: InstanceBuffer3D = model["front"]
		var hind: InstanceBuffer3D = model["hind"]
		var fh: Vector3 = model["front_hip"]
		var hh: Vector3 = model["hind_hip"]
		front.add(body * Transform3D(Basis(Vector3.BACK, swing), fh))
		front.add(body * Transform3D(Basis(Vector3.BACK, -swing), Vector3(fh.x, fh.y, -fh.z)))
		if not model["two_legs"]:
			hind.add(body * Transform3D(Basis(Vector3.BACK, -swing), hh))
			hind.add(body * Transform3D(Basis(Vector3.BACK, swing), Vector3(hh.x, hh.y, -hh.z)))
		if snapshot.selected[i] == 1:
			_put(Part.RING, SelectionRing3D.transform(Vector3(place.x, y, place.y), RING_RADIUS * length), Color.WHITE)
	for model in _models.values():
		if not model.is_empty():
			for key in ["body", "front", "hind"]:
				(model[key] as InstanceBuffer3D).commit()
	_add_leashes(snapshot)
	_buffers[Part.RING].commit()
	_buffers[Part.ROPE].commit()
	_buffers[Part.STAKE].commit()
	_blobs.commit()
	_steps.end_frame()


# Modello di una specie, caricato la prima volta che serve; {} se il .glb non c'è o non ha corpo e zampa.
func _model(model_name: String) -> Dictionary:
	if _models.has(model_name):
		return _models[model_name]
	var model := {}
	var path := MODEL_DIR + model_name + ".glb"
	var scene := load(path) as PackedScene if ResourceLoader.exists(path) else null
	if scene != null:
		var root := scene.instantiate()
		var body := root.find_child(model_name, true, false) as MeshInstance3D
		var front := root.find_child(model_name + "_leg", true, false) as MeshInstance3D
		if front == null:
			front = root.find_child(model_name + "_front_leg", true, false) as MeshInstance3D
		var hind := root.find_child(model_name + "_hind_leg", true, false) as MeshInstance3D
		if body != null and front != null:
			var fh := front.transform.origin
			var length := maxf(body.mesh.get_aabb().size.x, 0.01)
			var front_buffer := _model_buffer(front.mesh)
			model = {
				"body": _model_buffer(body.mesh), "front": front_buffer,
				"hind": _model_buffer(hind.mesh) if hind != null else front_buffer,
				"front_hip": fh, "hind_hip": hind.transform.origin if hind != null else Vector3(-fh.x, fh.y, fh.z),
				"length": length, "height": maxf(body.mesh.get_aabb().end.y, 0.01), "two_legs": model_name in TWO_LEGGED,
				"neck": _neck_of(body.mesh.get_aabb()),
			}
		else:
			push_warning("Animals3D: modello senza corpo o zampa: %s" % path)
		root.free()
	_models[model_name] = model
	return model


func _model_buffer(mesh: Mesh) -> InstanceBuffer3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	# Materiale del .glb (nessun override): i colori dei vertici esportati da Blender sono lineari e il materiale
	# importato lo sa (vertex_color_is_srgb = false); il materiale dei pupazzi li tratterebbe come sRGB e li scurirebbe
	# fino al nero (2026-11-28, animali neri in gioco).
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return InstanceBuffer3D.new(multimesh)
