class_name SelectionRing3D
extends RefCounted

# Anello a terra di chi è selezionato tra persone, morti e animali (2026-11-24, richiesta utente: era un toro scalato con la
# figura, quindi sotto un pipottino diventava sottilissimo). Ora un quadrato piatto per copia nella MultiMesh, scalato al
# raggio esterno; lo shader disegna l'anello con lo spessore FISSO di SelectionFrame3D (striscia RING_CORE con sfumature
# RING_FADE, alone leggero dentro), uguale per un coniglio, un pipottino, un sasso o un edificio. Il raggio della copia lo
# shader lo legge dalla sua scala (MODEL_MATRIX), niente dati in più.

const LIFT := 0.04

static var _mesh: PlaneMesh
static var _material: ShaderMaterial

const _SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 ring_color : source_color;
uniform float core;
uniform float fade;
uniform float ring_alpha;
uniform float fill_alpha;

varying float outer_radius;

void vertex() {
	outer_radius = length(MODEL_MATRIX[0].xyz);
}

void fragment() {
	float d = length(UV * 2.0 - 1.0) * outer_radius;
	float ring_center = outer_radius - fade - core * 0.5;
	float e = abs(d - ring_center);
	float ring = ring_alpha * (1.0 - smoothstep(core * 0.5, core * 0.5 + fade, e));
	float inner = max(ring_center - core * 0.5 - fade, 0.0001);
	float fill = fill_alpha * (1.0 - smoothstep(0.0, inner, d)) * step(d, ring_center);
	ALBEDO = ring_color;
	ALPHA = max(ring, fill);
}
"""


static func mesh() -> PlaneMesh:
	if _mesh == null:
		_mesh = PlaneMesh.new()
		_mesh.size = Vector2(2.0, 2.0)
	return _mesh


static func material() -> ShaderMaterial:
	if _material == null:
		var shader := Shader.new()
		shader.code = _SHADER
		_material = ShaderMaterial.new()
		_material.shader = shader
		_material.set_shader_parameter("ring_color", Color(SelectionFrame3D.COLOR.r, SelectionFrame3D.COLOR.g, SelectionFrame3D.COLOR.b))
		_material.set_shader_parameter("core", SelectionFrame3D.RING_CORE)
		_material.set_shader_parameter("fade", SelectionFrame3D.RING_FADE)
		_material.set_shader_parameter("ring_alpha", SelectionFrame3D.RING_ALPHA)
		_material.set_shader_parameter("fill_alpha", SelectionFrame3D.FILL_ALPHA)
	return _material


# Copia attorno a una figura di raggio `figure_radius` (microcelle): il bordo interno della striscia cade lì.
static func transform(center: Vector3, figure_radius: float) -> Transform3D:
	var outer := figure_radius + SelectionFrame3D.RING_CORE + SelectionFrame3D.RING_FADE
	return Transform3D(Basis.IDENTITY.scaled(Vector3(outer, 1.0, outer)), center + Vector3(0.0, LIFT, 0.0))
