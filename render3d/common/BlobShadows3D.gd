class_name BlobShadows3D
extends RefCounted

# Macchie d'ombra a terra (2026-11-28, richiesta utente): al posto dell'ombra vera del sole per le figure piccole che si
# muovono (persone, animali). L'ombra vera, con la mappa delle ombre lunga 300 unità, sulle figure piccole si stacca di
# quasi un corpo (le faceva sembrare sollevate) e cambiava forma a ogni passo; la macchia sta sempre sotto i piedi, ferma,
# e costa due triangoli (tutte in una MultiMesh, scritte in blocco come i pezzi delle figure). Shader: blob_shadow.gdshader.
# Uso: new(parent), poi a ogni fotogramma begin(), add() per figura, commit().

const SHADER := preload("res://render3d/common/blob_shadow.gdshader")

var _buffer: InstanceBuffer3D
static var _quad: PlaneMesh
static var _materials: Dictionary = {} # [darkness, edge_start, tip_fade] -> ShaderMaterial


func _init(parent: Node3D) -> void:
	var instance := make_instance("BlobShadows")
	parent.add_child(instance)
	_buffer = InstanceBuffer3D.new(instance.multimesh)


# Una MultiMesh di macchie, vuota, già col materiale (darkness: quanto è scura ai piedi; edge_start: da che parte del
# raggio comincia a sfumare il bordo; tip_fade: quanto scuro resta in punta). Usata anche da Trees3D per le macchie
# fisse sotto gli alberi in qualità Bassa, più piene (2026-11-28: con i valori delle figure quasi non si vedevano).
static func make_instance(node_name: String, darkness: float = 0.5, edge_start: float = 0.45,
		tip_fade: float = 0.45) -> MultiMeshInstance3D:
	if _quad == null:
		_quad = PlaneMesh.new()
		_quad.size = Vector2.ONE
	var key := [darkness, edge_start, tip_fade]
	if not _materials.has(key):
		var material := ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter("darkness", darkness)
		material.set_shader_parameter("edge_start", edge_start)
		material.set_shader_parameter("tip_fade", tip_fade)
		_materials[key] = material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _quad
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	instance.material_override = _materials[key]
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


func begin() -> void:
	_buffer.begin()


# Direzione dell'ombra a terra: dalla parte opposta al sole, che nel gioco è fermo (Lighting3D.SUN_ROTATION_DEG).
# Richiesta utente 2026-11-28: una sola direzione per tutti, come un sole fisso; la lunghezza cambia con la stagione.
static var _direction := _ground_direction_from_sun()
# Lunghezza dell'ombra in altezze della figura, per stagione (sole basso d'inverno, alto d'estate).
const LENGTH_BY_SEASON := {
	GameTypes.Season.WINTER: 1.5, GameTypes.Season.SPRING: 0.95, GameTypes.Season.SUMMER: 0.6, GameTypes.Season.AUTUMN: 1.05,
}
static var _length_factor := 0.95
# Sotto questa altezza sul terreno la macchia sparisce nel terreno (i triangoli del terreno non seguono alla lettera
# GroundHeight3D): il coniglio, con l'alzata in proporzione alla sua taglia, non si vedeva.
const MIN_LIFT := 0.008


static func _ground_direction_from_sun() -> Vector3:
	var light := Basis.from_euler(Lighting3D.SUN_ROTATION_DEG * (PI / 180.0)) * Vector3.FORWARD
	var flat := Vector3(light.x, 0.0, light.z)
	return flat.normalized() if flat.length_squared() > 0.0001 else Vector3.BACK


# Chiamata da View3D quando cambia la stagione.
static func set_season(season: GameTypes.Season) -> void:
	_length_factor = length_factor(season)


static func length_factor(season: GameTypes.Season) -> float:
	return float(LENGTH_BY_SEASON.get(season, 0.95))


# Un'ombra che parte da `ground` (i piedi, già all'altezza del terreno) e si allunga dalla parte opposta al sole: lunga
# `height` (altezza della figura) per il fattore della stagione più `extra`, larga `width`; alzata di `lift` (almeno
# MIN_LIFT) contro lo sfarfallio col terreno.
func add(ground: Vector3, height: float, width: float, lift: float, extra: float = 0.0) -> void:
	_buffer.add(shadow_transform(ground, height, width, lift, extra, _length_factor))


# Posto e misura di una macchia (vedi add); `factor` è il fattore della stagione (length_factor).
static func shadow_transform(ground: Vector3, height: float, width: float, lift: float, extra: float, factor: float) -> Transform3D:
	var length := maxf(height * factor + extra, width)
	var side := Vector3.UP.cross(_direction)
	var basis := Basis(side * width, Vector3.UP, _direction * length)
	# I piedi un poco dentro l'ellisse, non sul bordo: così la macchia copre anche sotto la figura.
	var origin := ground + _direction * (length * 0.5 - width * 0.4) + Vector3(0.0, maxf(lift, MIN_LIFT), 0.0)
	return Transform3D(basis, origin)


func commit() -> void:
	_buffer.commit()

