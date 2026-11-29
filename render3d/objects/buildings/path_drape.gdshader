shader_type spatial;
// Sentiero di ciottoli piegato sul terreno (2026-11-28, richiesta utente: i pezzi non si univano). Il pezzo è appoggiato
// alla quota del centro della sua microcella; il terreno 3D (TerrainMesh3D) ha un vertice per angolo di microcella, per
// cui qui ogni vertice sale o scende della differenza fra il centro e le quattro quote d'angolo, mescolate per la sua
// posizione (BuildingModels3D._drape_path). Per il resto è il materiale dei modelli: colore dei vertici, ruvido 0,9,
// due facce.
render_mode cull_disabled;

// Quote degli angoli meno quella del centro, in unità del mondo: x = nord-ovest, y = nord-est, z = sud-ovest, w = sud-est.
instance uniform vec4 corner_heights = vec4(0.0);
// Scala del modello (BuildingModels3D.MODEL_SCALE): metri del modello -> microcelle.
uniform float model_scale = 0.1;

void vertex() {
	vec2 f = clamp(VERTEX.xz * model_scale + 0.5, 0.0, 1.0);
	// Gli stessi due triangoli del terreno (TerrainMesh3D: diagonale nord-ovest / sud-est), non la superficie bilineare:
	// dove gli angoli sono molto diversi (la riva del ruscello) la bilineare stava fino a 2 cm sotto il terreno e
	// seppelliva i ciottoli (2026-11-29, raccordo col guado).
	float h;
	if (f.x >= f.y) {
		h = corner_heights.x + (corner_heights.y - corner_heights.x) * f.x + (corner_heights.w - corner_heights.y) * f.y;
	} else {
		h = corner_heights.x + (corner_heights.w - corner_heights.z) * f.x + (corner_heights.z - corner_heights.x) * f.y;
	}
	VERTEX.y += h / model_scale;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.9;
	METALLIC = 0.0;
	SPECULAR = 0.5;
}
