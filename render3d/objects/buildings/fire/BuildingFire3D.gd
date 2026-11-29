class_name BuildingFire3D
extends Node3D

# UN edificio in fiamme nella vista 3D (2026-11-28, incendio negli edifici), sopra il suo modello, con i pezzi del focolare
# (HearthFire3D: la stessa fiamma flame.gdshader, il fumo smoke_particles, la luce che tremola) ingranditi a ogni fase:
#   - principio: fumo che sale e due fiammelle basse;
#   - pieno: più lingue di fuoco sull'ingombro, fumo denso, luce calda;
#   - devastante: rogo alto su tutto l'ingombro, colonna di fumo scura, luce forte.
# Misure in microcelle (1 = una microcella), base a terra al centro dell'edificio. build() costruisce quelli di una cella.

# Per fase (0, 1, 2): numero di lingue, loro altezza, fumo (sbuffi, opacità, velocità, misura), luce.
const FLAME_COUNTS: Array[int] = [2, 5, 9]
const FLAME_HEIGHTS: Array[float] = [0.35, 0.7, 1.15]
const SMOKE_AMOUNTS: Array[int] = [10, 18, 28]
const SMOKE_OPACITIES: Array[float] = [0.35, 0.5, 0.62]
const SMOKE_VELOCITIES: Array[float] = [0.5, 0.7, 0.9]
const SMOKE_SIZES: Array[float] = [0.8, 1.2, 1.7]
const LIGHT_ENERGIES: Array[float] = [0.4, 0.9, 1.6]
const LIGHT_RANGES: Array[float] = [1.5, 2.5, 4.0]
# Il fumo parte da sopra il tetto (le capanne sono alte circa mezza microcella, BuildingModels3D.HEATED_SMOKE_TOP).
const SMOKE_HEIGHT := 0.55
const OBJECT_LAYER := 2

var _light: OmniLight3D
var _base_energy := 0.0
var _time := 0.0


# base_global: angolo della cella in microcelle assolute (per l'altezza del terreno). null se niente brucia.
static func build(snapshot: BuildingFireSnapshot3D, base_global: Vector2) -> Node3D:
	if snapshot.size() == 0:
		return null
	var node := Node3D.new()
	node.name = "BuildingFires"
	for i in range(snapshot.size()):
		var center := snapshot.centers[i]
		var fire := BuildingFire3D.new()
		fire.setup(snapshot.phases[i], snapshot.seeds[i], snapshot.sizes[i])
		fire.position = Vector3(center.x, GroundHeight3D.land_height(base_global.x + center.x, base_global.y + center.y), center.y)
		node.add_child(fire)
	return node


func setup(phase: int, fire_seed: int, footprint: Vector2) -> void:
	phase = clampi(phase, 0, 2)
	name = "BuildingFire"
	var rng := RandomNumberGenerator.new()
	rng.seed = fire_seed
	var shader: Shader = load(HearthFire3D.FLAME_SHADER_PATH)
	var half := footprint * 0.5
	for k in range(FLAME_COUNTS[phase]):
		var height := FLAME_HEIGHTS[phase] * rng.randf_range(0.7, 1.2)
		var quad := QuadMesh.new()
		quad.size = Vector2(height * 0.7, height)
		quad.center_offset = Vector3(0.0, height * 0.5, 0.0)
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter("seed", float(posmod(fire_seed + k * 97, 1000)) / 100.0)
		material.set_shader_parameter("intensity", rng.randf_range(1.1, 1.5))
		var flame := MeshInstance3D.new()
		flame.mesh = quad
		flame.material_override = material
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.layers = OBJECT_LAYER
		# Il primo fuoco sta sul tetto, gli altri sparsi sull'ingombro (al devastante anche sopra, sulle pareti in fiamme).
		var spread := 0.15 if k == 0 else 0.8
		flame.position = Vector3(rng.randf_range(-half.x, half.x) * spread, rng.randf_range(0.0, SMOKE_HEIGHT * 0.6 * phase),
			rng.randf_range(-half.y, half.y) * spread)
		add_child(flame)
	var smoke := HearthFire3D.smoke_particles(SMOKE_AMOUNTS[phase], SMOKE_OPACITIES[phase], SMOKE_VELOCITIES[phase],
		SMOKE_SIZES[phase])
	smoke.position = Vector3(0.0, SMOKE_HEIGHT, 0.0)
	add_child(smoke)
	_light = OmniLight3D.new()
	_light.name = "FireLight"
	_light.light_color = HearthFire3D.LIGHT_COLOR
	_base_energy = LIGHT_ENERGIES[phase]
	_light.light_energy = _base_energy
	_light.omni_range = LIGHT_RANGES[phase]
	_light.omni_attenuation = HearthFire3D.LIGHT_ATTENUATION_BURNING
	_light.shadow_enabled = false
	_light.position = Vector3(0.0, SMOKE_HEIGHT + 0.3, 0.0)
	add_child(_light)


func _process(delta: float) -> void:
	if _light == null:
		return
	_time += delta
	_light.light_energy = _base_energy * (1.0 + 0.2 * sin(_time * 9.0) + 0.12 * sin(_time * 15.3))
