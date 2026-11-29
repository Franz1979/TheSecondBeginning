shader_type spatial;
// Animali tenuti nelle gabbie (2026-11-27, BuildingModels3D._add_caged_animals): movimento finto, tutto qui sulla scheda
// video, senza scheletro né lavoro per fotogramma in GDScript. Ogni animale (una copia del MultiMesh) ha nei suoi dati
// (INSTANCE_CUSTOM) un seme 0..1 (r) e il tipo di movimento (g: 0 = saltello del coniglio, 1 = becchettio della pernice).
// Ognuno ha il suo ritmo (periodo dal seme), così non si muovono a tempo:
//   - coniglio: ogni tanto un saltello sul posto (si alza di pochi centimetri) e durante il saltello si gira un poco;
//   - pernice: ogni tanto becca a terra (si piega in avanti attorno alle zampe e torna su), e ogni tanto si gira.
// I modelli sono in metri, muso verso +X (kept_rabbit.py, kept_partridge.py); colori sui vertici (sRGB) come gli altri.
render_mode cull_back;

uniform float hop_height = 0.06;
uniform float hop_time = 0.35;
uniform float peck_angle = 0.55;
uniform float peck_time = 0.6;
uniform float turn_amount = 1.2;
// Come il materiale del modello importato (BaseMaterial3D.vertex_color_is_srgb): lo copia BuildingModels3D.
uniform bool srgb_colors = true;

float hash1(float n) {
	return fract(sin(n * 127.1 + 311.7) * 43758.5453);
}

vec3 rotate_y(vec3 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(c * v.x + s * v.z, v.y, -s * v.x + c * v.z);
}

// Piega in avanti: il muso (+X) scende, attorno all'asse Z passante per `pivot`.
vec3 pitch(vec3 v, vec3 pivot, float a) {
	vec3 p = v - pivot;
	float c = cos(a);
	float s = sin(a);
	return pivot + vec3(c * p.x + s * p.y, -s * p.x + c * p.y, p.z);
}

void vertex() {
	float seed = INSTANCE_CUSTOM.r;
	float kind = INSTANCE_CUSTOM.g;
	float period = 3.0 + seed * 4.0;
	float t = TIME + seed * 37.0;
	float cycle = floor(t / period);
	float local_t = t - cycle * period;
	// Verso: un piccolo giro ogni ciclo, dal verso del ciclo prima al nuovo, durante il movimento.
	float prev_turn = (hash1(cycle - 1.0 + seed * 91.0) - 0.5) * turn_amount;
	float next_turn = (hash1(cycle + seed * 91.0) - 0.5) * turn_amount;
	float move_time = kind < 0.5 ? hop_time : peck_time;
	float k = clamp(local_t / move_time, 0.0, 1.0);
	float yaw = mix(prev_turn, next_turn, smoothstep(0.0, 1.0, k));
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	if (kind < 0.5) {
		v.y += hop_height * sin(3.14159 * k) * step(local_t, move_time);
	} else {
		// becca solo nei cicli "pari" del seme, così non lo fa sempre: gli altri cicli si gira e basta
		float pecks = step(0.35, hash1(cycle * 3.1 + seed * 17.0));
		float a = peck_angle * sin(3.14159 * k) * step(local_t, move_time) * pecks;
		vec3 pivot = vec3(-0.03, 0.03, 0.0);
		v = pitch(v, pivot, a);
		n = pitch(n, vec3(0.0), a);
	}
	VERTEX = rotate_y(v, yaw);
	NORMAL = rotate_y(n, yaw);
}

void fragment() {
	// Colori dei vertici come il materiale del modello importato (srgb_colors).
	vec3 c = COLOR.rgb;
	ALBEDO = !srgb_colors ? c : mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
	ROUGHNESS = 1.0;
	SPECULAR = 0.2;
}
