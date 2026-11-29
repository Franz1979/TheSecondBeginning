shader_type spatial;
// Ombra a macchia di persone e animali piccoli (2026-11-28, BlobShadows3D): al posto dell'ombra vera del sole, che sugli
// oggetti piccoli si stacca. Un'ellisse a terra che parte dai piedi (lato -Z del quadrato) e si allunga dalla parte opposta
// al sole (+Z), più scura ai piedi e più chiara in punta, come un'ombra vera proiettata.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform float darkness = 0.5;
// Quanto resta di scuro in punta rispetto ai piedi.
uniform float tip_fade = 0.45;
// Da che parte del raggio comincia a sfumare il bordo (0 = sfuma dal centro, 1 = bordo netto).
uniform float edge_start = 0.45;

varying float along;

void vertex() {
	along = VERTEX.z + 0.5;
}

void fragment() {
	float d = length(UV * 2.0 - vec2(1.0));
	ALBEDO = vec3(0.0);
	ALPHA = darkness * (1.0 - smoothstep(edge_start, 1.0, d)) * mix(1.0, tip_fade, clamp(along, 0.0, 1.0));
}
