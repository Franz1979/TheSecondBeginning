shader_type spatial;
// Prato da foraggio piegato sul terreno (2026-12-08, richiesta utente: da finito mancava un pezzo di prato e un lato di
// recinto). Il prato è grande (5x5 fino a 10x10 microcelle) e appoggiato rigido alla quota del suo centro: dove il terreno
// sale il tappeto, alto pochi centimetri, finiva sotto terra. Come path_drape, ma con le quote di tutti gli angoli di
// microcella sotto il prato (texture corner_heights, quota meno quella del centro, BuildingModels3D._drape_meadow): ogni
// vertice sale o scende sugli stessi due triangoli del terreno (TerrainMesh3D: diagonale nord-ovest / sud-est).
// Colori dei vertici lineari (modelli Blender e tappeto), ruvido 0,9, due facce.
render_mode cull_disabled;

uniform sampler2D corner_heights : filter_nearest;
// Dalla posizione dell'istanza (centro del prato) all'angolo (0,0) della texture, in microcelle.
uniform vec2 grid_offset = vec2(0.0);
// Scala del modello (BuildingModels3D.MODEL_SCALE): metri del modello -> microcelle.
uniform float model_scale = 0.1;

void vertex() {
	vec3 offset = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - MODEL_MATRIX[3].xyz;
	vec2 g = offset.xz + grid_offset;
	ivec2 size = textureSize(corner_heights, 0);
	ivec2 c = clamp(ivec2(floor(g)), ivec2(0), size - ivec2(2));
	vec2 f = clamp(g - vec2(c), 0.0, 1.0);
	float nw = texelFetch(corner_heights, c, 0).r;
	float ne = texelFetch(corner_heights, c + ivec2(1, 0), 0).r;
	float sw = texelFetch(corner_heights, c + ivec2(0, 1), 0).r;
	float se = texelFetch(corner_heights, c + ivec2(1, 1), 0).r;
	float h;
	if (f.x >= f.y) {
		h = nw + (ne - nw) * f.x + (se - ne) * f.y;
	} else {
		h = nw + (se - sw) * f.x + (sw - nw) * f.y;
	}
	VERTEX.y += h / model_scale;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.9;
	METALLIC = 0.0;
	SPECULAR = 0.5;
}
