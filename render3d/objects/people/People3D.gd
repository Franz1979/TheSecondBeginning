class_name People3D
extends Node3D

# Oggetto 3D: le persone, come pupazzi semplici fatti a codice (2026-11-20, richiesta utente: per cominciare a giocare in
# 3D; più avanti modelli veri). Busto a capsula col colore del vestito, testa coi capelli, viso e naso color pelle verso
# la direzione di marcia, gambe e braccia che oscillano col passo del 2D; capelli lunghi per le donne, pancia per le
# incinte, calotta del copricapo, anello a terra per chi è selezionato. Colori, grandezza (età × sesso) e passo vengono
# dal 2D (GameStateReader.people).
# Leggero: una MultiMesh per pezzo, creata una volta sola; a ogni fotogramma si aggiornano solo le posizioni delle copie
# (niente nodi nuovi, niente forme rifatte). Il clic resta quello del gioco (la mappa 2D sotto il puntatore).

# Altezza di un adulto maschio in microcelle (stilizzata più grande del vero, come gli alberi: 1 microcella = 10 m).
# Provato 0.6 il 2026-11-20 (per farli sembrare meno di corsa): sembravano giganti; poi 0.33 (×1,1), poi di nuovo 0.3
# (richiesta utente 2026-11-21).
const HEIGHT := 0.3
# Passi lunghi (2026-11-20, richiesta utente: col ritmo fisso del 2D, visto di fianco, sembravano correre): nel 3D le
# gambe vanno con la strada fatta, un passo ogni STRIDE altezze del pupazzo, invece che a tempo. Fermi (walk_phase 0 nel
# 2D) tornano dritti. Solo l'aspetto: gli spostamenti restano quelli del gioco.
# 0.9 -> 1.0 (2026-11-21, richiesta utente: gambe ancora un po' troppo veloci, -10% di passi).
const STRIDE := 1.0
# Misure dei pezzi in frazioni dell'altezza (pupazzo alto 1, davanti verso -Z).
const TORSO := Vector3(0.32, 0.42, 0.24)
const TORSO_Y := 0.62
const FEMALE_TORSO := 0.92
const HEAD := 0.2
const HEAD_Y := 0.93
const FACE := Vector3(0.15, 0.15, 0.08)
const NOSE := 0.05
const HIP_Y := 0.42
const HIP_X := 0.07
const LEG := Vector3(0.1, 0.42, 0.1)
const SHOULDER_Y := 0.78
const SHOULDER_X := 0.19
const ARM := Vector3(0.08, 0.36, 0.08)
const LONG_HAIR := Vector3(0.21, 0.28, 0.12)
const BELLY := 0.2
const CAP := Vector3(0.22, 0.12, 0.22)
# Passo: quanto ruotano gambe e braccia (radianti al massimo della fase) e quanto salta il corpo.
const LEG_SWING := 0.55
const ARM_SWING := 0.4
const BOB := 0.025
const SKIN := HumanIndividualView.SKIN_COLOR
# Ombra (2026-11-28, richiesta utente): niente ombra vera del sole (si staccava dai piedi e cambiava forma col passo) ma
# un'ombra a macchia che parte dai piedi e si allunga dalla parte opposta al sole fisso, lunga secondo la stagione
# (BlobShadows3D), larga BLOB_SIZE altezze, alzata di BLOB_LIFT altezze.
const BLOB_SIZE := 0.4
const BLOB_LIFT := 0.01
# Raggio della figura per l'anello di selezione (pupazzo alto 1): la striscia di spessore fisso parte da lì (SelectionRing3D).
const RING_RADIUS := 0.38

# Travois trainato (2026-11-28, towed_travois.py: lo stesso del porta travois, più il fagotto a parte se c'è del carico,
# come HumanIndividualView._draw_towed_travois del 2D). Il modello ha l'origine sull'incrocio dei pali, i piedi
# TRAVOIS_FOOT metri dietro (x) e sotto (y); misure in metri, ×TRAVOIS_SCALE per un adulto (pupazzo alto 3 m). L'incrocio
# sta dietro le spalle (TRAVOIS_BACK altezze dietro il centro) e il travois si inclina perché i piedi tocchino il terreno.
const TRAVOIS_MODEL := "res://render3d/assets/models/props/towed_travois.glb"
const TRAVOIS_BUNDLE_MODEL := "res://render3d/assets/models/props/towed_travois_bundle.glb"
const TRAVOIS_SCALE := 0.1
const TRAVOIS_FOOT := Vector2(3.66, 1.41)
const TRAVOIS_BACK := 0.13

# Arma in mano (2026-12-01, richiesta utente — filone militare passo 1b: la banda armata). Modelli con un capo
# nell'origine e l'arma lungo +X, lunga 1: lance e coltello sono quelli dell'arma scagliata a terra (WeaponDrops3D, punta
# nell'origine, stesse lunghezze di WeaponDrops3D.LENGTHS), arco e ascia quelli di weapons_hand.py (gli stessi pezzi dei
# mucchi del magazzino; arco con un puntale nell'origine, ascia con la testa). Per arma: "model" in WeaponDrops3D.MODEL_DIR,
# "length" in microcelle, "left" = mano sinistra (arco) invece della destra, "grip" = punto impugnato in frazioni dalla
# origine, "up" = inclinata in avanti con l'origine in alto (lance, arco, ascia: oscilla solo HELD_UP_SWING del braccio),
# altrimenti lama in giù lungo il braccio (coltello, lo segue tutto).
const HELD_WEAPONS := {
	"wooden_spear": {"model": "weapon_ground_wooden_spear", "length": 0.34, "left": false, "grip": 0.62, "up": true},
	"stone_spear": {"model": "weapon_ground_stone_spear", "length": 0.34, "left": false, "grip": 0.62, "up": true},
	"stone_knife": {"model": "weapon_ground_stone_knife", "length": 0.1, "left": false, "grip": 0.75, "up": false},
	"bow": {"model": "weapon_hand_bow", "length": 0.28, "left": true, "grip": 0.5, "up": true},
	"stone_axe": {"model": "weapon_hand_stone_axe", "length": 0.12, "left": false, "grip": 0.9, "up": true},
}
# Inclinazione dalla verticale (radianti): 0.15 il 2026-12-01, poi 0.87 (~50°, richiesta utente: dall'alto, ferma, quasi
# verticale la lancia non si vedeva).
const HELD_UP_TILT := 0.87
const HELD_UP_SWING := 0.3
const HELD_DOWN_TILT := 0.35

# Aura rossa di DEBUG sopra un gruppo (PeopleSnapshot3D.aura_*): disco rosso semitrasparente AURA_LIFT microcelle sopra il
# terreno, disegnato sopra a tutto (niente prova di profondità: si vede anche tra gli alberi).
const AURA_LIFT := 0.4
const AURA_COLOR := Color(1.0, 0.0, 0.0, 0.3)

enum Part { TORSO, HEAD, FACE, NOSE, LEG_L, LEG_R, ARM_L, ARM_R, LONG_HAIR, BELLY, CAP, RING }

# Un blocco di dati per pezzo, consegnato al motore una volta per fotogramma (InstanceBuffer3D).
var _buffers: Array[InstanceBuffer3D] = []
# Travois trainati e fagotti sopra (null se il modello manca).
var _travois: InstanceBuffer3D
var _travois_bundles: InstanceBuffer3D
# Armi in mano: nome -> blocco (solo quelle col modello).
var _held: Dictionary = {}
# Aure di debug dei gruppi.
var _auras: InstanceBuffer3D
# Passo di ogni persona, dalla strada fatta (in comune con gli animali).
var _steps := WalkSteps3D.new()
var _blobs: BlobShadows3D


func _init(material: Material) -> void:
	name = "People"
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.5
	capsule.height = 1.0
	capsule.radial_segments = 10
	capsule.rings = 3
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 10
	sphere.rings = 5
	for part in Part.values():
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = part != Part.RING
		match part:
			Part.TORSO, Part.LEG_L, Part.LEG_R, Part.ARM_L, Part.ARM_R:
				multimesh.mesh = capsule
			Part.RING:
				multimesh.mesh = SelectionRing3D.mesh()
			_:
				multimesh.mesh = sphere
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multimesh
		instance.material_override = SelectionRing3D.material() if part == Part.RING else material
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # la macchia a terra al posto dell'ombra
		add_child(instance)
		_buffers.append(InstanceBuffer3D.new(multimesh))
	_travois = _model_buffer(TRAVOIS_MODEL)
	_travois_bundles = _model_buffer(TRAVOIS_BUNDLE_MODEL)
	_blobs = BlobShadows3D.new(self)
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.01
	disc.radial_segments = 32
	disc.rings = 1
	var aura_material := StandardMaterial3D.new()
	aura_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aura_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aura_material.albedo_color = AURA_COLOR
	aura_material.no_depth_test = true
	aura_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var aura_multimesh := MultiMesh.new()
	aura_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	aura_multimesh.mesh = disc
	var aura_instance := MultiMeshInstance3D.new()
	aura_instance.multimesh = aura_multimesh
	aura_instance.material_override = aura_material
	aura_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(aura_instance)
	_auras = InstanceBuffer3D.new(aura_multimesh)
	for weapon in HELD_WEAPONS:
		var weapon_mesh := ModelMesh3D.load_mesh(WeaponDrops3D.MODEL_DIR + String(HELD_WEAPONS[weapon]["model"]) + ".gltf")
		if weapon_mesh == null:
			continue
		var weapon_multimesh := MultiMesh.new()
		weapon_multimesh.transform_format = MultiMesh.TRANSFORM_3D
		weapon_multimesh.mesh = weapon_mesh
		var weapon_instance := MultiMeshInstance3D.new()
		weapon_instance.multimesh = weapon_multimesh
		weapon_instance.material_override = material
		weapon_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(weapon_instance)
		_held[weapon] = InstanceBuffer3D.new(weapon_multimesh)


# Modello Blender in una MultiMesh, col materiale del .glb (nessun override: i colori dei vertici esportati sono
# lineari e il materiale importato lo sa, come in Animals3D._model_buffer).
func _model_buffer(path: String) -> InstanceBuffer3D:
	var mesh := ModelMesh3D.load_mesh(path)
	if mesh == null:
		return null
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return InstanceBuffer3D.new(multimesh)


func update(snapshot: PeopleSnapshot3D) -> void:
	var count := snapshot.size()
	for buffer in _buffers:
		buffer.begin()
	if _travois != null:
		_travois.begin()
	if _travois_bundles != null:
		_travois_bundles.begin()
	_blobs.begin()
	for buffer in _held.values():
		(buffer as InstanceBuffer3D).begin()
	for i in range(count):
		var size := HEIGHT * snapshot.sizes[i]
		var swing := sin(_steps.phase(snapshot.ids[i], snapshot.grounds[i], snapshot.walk_phases[i] != 0.0, STRIDE * size))
		var facing := snapshot.facings[i]
		var forward := Vector3(facing.x, 0.0, facing.y)
		if forward.length_squared() < 0.0001:
			forward = Vector3.FORWARD
		var ground := snapshot.grounds[i]
		var place := snapshot.positions[i]
		var y := GroundHeight3D.land_height(ground.x, ground.y) + absf(swing) * BOB * size
		var body := Transform3D(Basis.looking_at(forward, Vector3.UP).scaled(Vector3.ONE * size), Vector3(place.x, y, place.y))
		_blobs.add(Vector3(place.x, GroundHeight3D.land_height(ground.x, ground.y), place.y), size, BLOB_SIZE * size,
			BLOB_LIFT * size)
		var female := snapshot.females[i] == 1
		var clothes := snapshot.body_colors[i]
		var hair := snapshot.hair_colors[i]
		var torso := TORSO * (FEMALE_TORSO if female else 1.0)
		_put(Part.TORSO, body * _box(Vector3(0.0, TORSO_Y, 0.0), torso), clothes)
		_put(Part.HEAD, body * _box(Vector3(0.0, HEAD_Y, 0.0), Vector3.ONE * HEAD), hair)
		_put(Part.FACE, body * _box(Vector3(0.0, HEAD_Y - 0.01, -HEAD * 0.32), FACE), SKIN)
		_put(Part.NOSE, body * _box(Vector3(0.0, HEAD_Y - 0.01, -HEAD * 0.5), Vector3.ONE * NOSE), SKIN)
		_put(Part.LEG_L, body * _limb(Vector3(-HIP_X, HIP_Y, 0.0), LEG, swing * LEG_SWING), SKIN)
		_put(Part.LEG_R, body * _limb(Vector3(HIP_X, HIP_Y, 0.0), LEG, -swing * LEG_SWING), SKIN)
		_put(Part.ARM_L, body * _limb(Vector3(-SHOULDER_X, SHOULDER_Y, 0.0), ARM, -swing * ARM_SWING), clothes)
		_put(Part.ARM_R, body * _limb(Vector3(SHOULDER_X, SHOULDER_Y, 0.0), ARM, swing * ARM_SWING), clothes)
		if female:
			_put(Part.LONG_HAIR, body * _box(Vector3(0.0, HEAD_Y - 0.1, HEAD * 0.35), LONG_HAIR), hair)
		if snapshot.pregnant[i] == 1:
			_put(Part.BELLY, body * _box(Vector3(0.0, TORSO_Y - 0.06, -torso.z * 0.45), Vector3.ONE * BELLY), clothes)
		var cap := snapshot.cap_colors[i]
		if cap.a > 0.0:
			_put(Part.CAP, body * _box(Vector3(0.0, HEAD_Y + 0.06, HEAD * 0.08), CAP), cap)
		if snapshot.selected[i] == 1:
			_put(Part.RING, SelectionRing3D.transform(Vector3(place.x, y, place.y), RING_RADIUS * size), Color.WHITE)
		var weapon := snapshot.weapons[i]
		if weapon != "" and _held.has(weapon):
			(_held[weapon] as InstanceBuffer3D).add(body * _held_transform(HELD_WEAPONS[weapon], swing * ARM_SWING))
		if snapshot.towing[i] != 0 and _travois != null:
			var travois := _travois_transform(body, forward, place, ground, TRAVOIS_SCALE * snapshot.sizes[i])
			_travois.add(travois, Color.WHITE)
			if snapshot.towing[i] == 2 and _travois_bundles != null:
				_travois_bundles.add(travois, Color.WHITE)
	_put_dead(snapshot)
	for buffer in _buffers:
		buffer.commit()
	if _travois != null:
		_travois.commit()
	if _travois_bundles != null:
		_travois_bundles.commit()
	_blobs.commit()
	for buffer in _held.values():
		(buffer as InstanceBuffer3D).commit()
	_auras.begin()
	for i in range(snapshot.aura_positions.size()):
		var aura_ground := snapshot.aura_grounds[i]
		var aura_place := snapshot.aura_positions[i]
		var aura_radius := snapshot.aura_radii[i]
		_auras.add(Transform3D(Basis.from_scale(Vector3(aura_radius, 1.0, aura_radius)),
			Vector3(aura_place.x, GroundHeight3D.land_height(aura_ground.x, aura_ground.y) + AURA_LIFT, aura_place.y)))
	_auras.commit()
	_steps.end_frame()


# Morti a terra (2026-11-21, come DeadBodyView del 2D: la stessa figurina distesa a faccia in giù): lo stesso pupazzo
# coricato, la testa verso `dead_heads`, il davanti (-Z) contro il terreno, braccia lungo i fianchi, niente passo, niente
# viso (non si vede). Il busto sta sul punto del 2D, appoggiato al terreno.
func _put_dead(snapshot: PeopleSnapshot3D) -> void:
	for i in range(snapshot.dead_positions.size()):
		var size := HEIGHT * snapshot.dead_sizes[i]
		var head := Vector3(snapshot.dead_heads[i].x, 0.0, snapshot.dead_heads[i].y).normalized()
		var basis := Basis(head.cross(Vector3.UP), head, Vector3.UP).scaled(Vector3.ONE * size)
		var ground := snapshot.dead_grounds[i]
		var place := snapshot.dead_positions[i]
		var female := snapshot.dead_females[i] == 1
		var torso := TORSO * (FEMALE_TORSO if female else 1.0)
		var y := GroundHeight3D.land_height(ground.x, ground.y) + torso.z * 0.5 * size
		var body := Transform3D(basis, Vector3(place.x, y, place.y) - head * TORSO_Y * size)
		var clothes := snapshot.dead_body_colors[i]
		var hair := snapshot.dead_hair_colors[i]
		_put(Part.TORSO, body * _box(Vector3(0.0, TORSO_Y, 0.0), torso), clothes)
		_put(Part.HEAD, body * _box(Vector3(0.0, HEAD_Y, 0.0), Vector3.ONE * HEAD), hair)
		_put(Part.LEG_L, body * _limb(Vector3(-HIP_X, HIP_Y, 0.0), LEG, 0.0), SKIN)
		_put(Part.LEG_R, body * _limb(Vector3(HIP_X, HIP_Y, 0.0), LEG, 0.0), SKIN)
		_put(Part.ARM_L, body * _limb(Vector3(-SHOULDER_X, SHOULDER_Y, 0.0), ARM, 0.0), clothes)
		_put(Part.ARM_R, body * _limb(Vector3(SHOULDER_X, SHOULDER_Y, 0.0), ARM, 0.0), clothes)
		if female:
			_put(Part.LONG_HAIR, body * _box(Vector3(0.0, HEAD_Y - 0.1, HEAD * 0.35), LONG_HAIR), hair)
		if snapshot.dead_selected[i] == 1:
			_put(Part.RING, SelectionRing3D.transform(Vector3(place.x, y - torso.z * 0.5 * size, place.y), RING_RADIUS * size * 1.4), Color.WHITE)


# Travois dietro le spalle: incrocio dei pali dietro le spalle del pupazzo, girato come lui, inclinato attorno ai
# fianchi perché i piedi arrivino al terreno. Prima l'inclinazione come in piano, poi rifatta con l'altezza del terreno
# dove cadono i piedi (salite e discese). `ground` - `place` porta dalle coordinate 3D a quelle del terreno.
func _travois_transform(body: Transform3D, forward: Vector3, place: Vector2, ground: Vector2, model_scale: float) -> Transform3D:
	var apex := body * Vector3(0.0, SHOULDER_Y, TRAVOIS_BACK)
	var length := TRAVOIS_FOOT.length() * model_scale
	var rest := atan2(TRAVOIS_FOOT.y, TRAVOIS_FOOT.x)
	var back := -Vector2(forward.x, forward.z).normalized()
	var apex_ground := ground + Vector2(apex.x, apex.z) - place
	var angle := asin(clampf((apex.y - GroundHeight3D.land_height(apex_ground.x, apex_ground.y)) / length, -1.0, 1.0))
	var feet := apex_ground + back * cos(angle) * length
	angle = asin(clampf((apex.y - GroundHeight3D.land_height(feet.x, feet.y)) / length, -1.0, 1.0))
	var tilt := Basis.looking_at(forward, Vector3.UP) * Basis(Vector3.RIGHT, angle - rest)
	return Transform3D(tilt.scaled_local(Vector3.ONE * model_scale), apex)


# Arma in mano (coordinate del pupazzo alto 1, davanti -Z, destra +X; `spec` = una voce di HELD_WEAPONS): la mano è il
# fondo del braccio destro o sinistro, ruotato come in update (`arm_angle` è quello del braccio destro, il sinistro va al
# contrario). L'asse +X del modello (dall'origine all'altro capo) va in giù e indietro per le armi "up" (origine in alto e
# in avanti), in su lungo il braccio per le altre (lama in giù); l'asse Z del modello va verso la destra del pupazzo (lame
# di piatto verso i fianchi, pancia dell'arco verso l'esterno a sinistra, corda verso il corpo).
static func _held_transform(spec: Dictionary, arm_angle: float) -> Transform3D:
	var left: bool = spec["left"]
	var angle := -arm_angle if left else arm_angle
	var arm := Basis(Vector3.RIGHT, angle)
	var hand := Vector3(-SHOULDER_X if left else SHOULDER_X, SHOULDER_Y, 0.0) + arm * Vector3(0.0, -ARM.y, 0.0)
	var length: float = float(spec["length"]) / HEIGHT
	var along: Vector3
	if spec["up"]:
		along = Basis(Vector3.RIGHT, angle * HELD_UP_SWING) * Vector3(0.0, -cos(HELD_UP_TILT), sin(HELD_UP_TILT))
	else:
		along = arm * Vector3(0.0, cos(HELD_DOWN_TILT), sin(HELD_DOWN_TILT))
	var side := Vector3.RIGHT
	var basis := Basis(along, side.cross(along), side)
	return Transform3D(basis.scaled(Vector3.ONE * length), hand - along * length * float(spec["grip"]))


# Pezzo fermo: forma unitaria scalata a `extent` e messa in `center` (coordinate del pupazzo alto 1).
static func _box(center: Vector3, extent: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY.scaled(extent), center)


# Gamba o braccio: appeso al suo attacco (anca o spalla), ruotato avanti/indietro di `angle` attorno all'asse dei fianchi.
static func _limb(pivot: Vector3, extent: Vector3, angle: float) -> Transform3D:
	var hang := Transform3D(Basis.IDENTITY.scaled(extent), Vector3(0.0, -extent.y * 0.5, 0.0))
	return Transform3D(Basis(Vector3.RIGHT, angle), pivot) * hang


func _put(part: int, transform: Transform3D, color: Color) -> void:
	_buffers[part].add(transform, color)
