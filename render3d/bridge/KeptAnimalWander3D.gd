class_name KeptAnimalWander3D
extends RefCounted

# Animali tenuti nei recinti (2026-11-28, richiesta utente, passo 2): nel gioco un animale di recinto, stalla, conigliera o
# pollaio non ha corpo né posizione (DomesticAnimalBodyService lo salta), quindi il 3D se ne inventa una: ognuno gira a caso
# dentro lo steccato del modello Blender del suo edificio, cammina fino a un punto, si ferma qualche secondo, riparte.
# Solo vista: nel gioco non cambia niente. Deterministico per id (stesso animale, stessi punti), tenuto qui finché lo si vede.
#
# Aree in metri del modello Blender (x, y di Blender; +Y = davanti, verso la porta), dalle ricette in
# SOURCES_PER_GIOCO/blender/scripts: "rect" = dentro lo steccato, "blocks" = rettangoli da non attraversare (mangiatoie,
# tettoia della stalla, casetta del pollaio), "rounds" = cerchi (x, y, raggio) da non attraversare (tana della conigliera),
# "circle" = raggio di un recinto tondo attorno all'origine (dentro anche questo, oltre a "rect").
# La tettoia della stalla e la casetta del pollaio restano fuori: gli animali sono più alti del tetto (stalla, 1,5-2,5 m)
# e del pavimento su pali (pollaio, 0,5 m), ci passerebbero attraverso.
const AREAS := {
	# domestication_pen.py: HALF_X, HALF_Y = 14.2, 9.2; TROUGH (x 4.6-12.0, y -7.6/-5.0).
	"domestication_pen": {"rect": Rect2(-14.2, -9.2, 28.4, 18.4), "blocks": [Rect2(4.6, -7.6, 7.4, 2.6)], "rounds": []},
	# stable.py: FENCE_X, FENCE_Y = 19.2, 14.2; tettoia SHED_X 5.0, y da -13.2 fino allo steccato dietro; TROUGH.
	"stable": {"rect": Rect2(-19.2, -14.2, 38.4, 28.4),
			"blocks": [Rect2(-5.0, -14.2, 10.0, 5.8), Rect2(6.5, -12.6, 4.0, 1.2)], "rounds": []},
	# rabbit_hutch.py: RUN_X -9.6..9.6, RUN_Y -4.4..4.4; tana DEN_C (5.4, -0.6) con la gronda EAVE_R 2.5.
	"rabbit_hutch": {"rect": Rect2(-9.6, -4.4, 19.2, 8.8), "blocks": [], "rounds": [Vector3(5.4, -0.6, 2.5)]},
	# chicken_coop.py: PEN_X -9.6..9.6, PEN_Y -4.4..4.4; casetta HOUSE_X 4.0-8.0, HOUSE_Y -2.0/1.0 con la gronda (0,4 m).
	"chicken_coop": {"rect": Rect2(-9.6, -4.4, 19.2, 8.8), "blocks": [Rect2(3.6, -2.4, 4.8, 3.8)], "rounds": []},
	# Prede vive nell'imbuto di caccia (2026-11-28): il recinto tondo in fondo, traps.py FUNNEL_PEN_R 3.8 (non un edificio:
	# GameStateReader lo usa con FUNNEL_AREA). Piccolo per gli animali grossi: quasi girano sul posto.
	"hunting_funnel": {"rect": Rect2(-3.8, -3.8, 7.6, 7.6), "circle": 3.8, "blocks": [], "rounds": []},
}
const FUNNEL_AREA := "hunting_funnel"
# Passo: lunghezze del corpo al secondo (a velocità 1x del gioco).
const WALK_LENGTHS := 0.5
# Sosta tra un tratto e l'altro (secondi a 1x).
const WAIT_MIN := 1.5
const WAIT_MAX := 6.0
# Distanza da steccato e ostacoli oltre mezza lunghezza del corpo (metri del modello).
const EDGE_GAP := 0.3
const TRIES := 8
const PATH_SAMPLES := 6

# id dell'animale -> {"building", "pos", "target", "facing": Vector2 (metri del modello), "wait", "step", "seen"}.
var _states: Dictionary = {}
var _turn := 0


static func has_area(type_name: String) -> bool:
	return AREAS.has(type_name)


func begin() -> void:
	_turn += 1


# Un passo dell'animale `id` nell'edificio `building_id` di tipo `type_name` (con AREAS), lungo `length` metri del modello,
# dopo `dt` secondi (a 1x). Torna (x, y) del punto e (z, w) della direzione, in metri del modello Blender.
func step(id: int, building_id: int, type_name: String, length: float, dt: float) -> Vector4:
	var area: Dictionary = AREAS[type_name]
	var gap := length * 0.5 + EDGE_GAP
	var state: Dictionary = _states.get(id, {})
	if state.is_empty() or int(state["building"]) != building_id:
		var start := _pick(area, gap, id, 0, Vector2.INF)
		var angle := _rand(id, 0, 98) * TAU
		state = {"building": building_id, "pos": start, "target": start, "facing": Vector2(cos(angle), sin(angle)),
				"wait": _rand(id, 0, 99) * WAIT_MAX, "step": 1}
		_states[id] = state
	state["seen"] = _turn
	var pos: Vector2 = state["pos"]
	var target: Vector2 = state["target"]
	if pos == target:
		state["wait"] = float(state["wait"]) - dt
		if float(state["wait"]) <= 0.0:
			var n := int(state["step"])
			state["step"] = n + 1
			state["target"] = _pick(area, gap, id, n, pos)
			state["wait"] = lerpf(WAIT_MIN, WAIT_MAX, _rand(id, n, 99))
	else:
		var to := target - pos
		var move := WALK_LENGTHS * length * dt
		state["facing"] = to.normalized()
		pos = target if to.length() <= move else pos + to.normalized() * move
		state["pos"] = pos
	var facing: Vector2 = state["facing"]
	return Vector4(pos.x, pos.y, facing.x, facing.y)


# Dimentica gli animali non visti in questo giro (usciti dall'edificio, morti, celle spente).
func end() -> void:
	for id in _states.keys():
		if int(_states[id]["seen"]) != _turn:
			_states.erase(id)


# Un punto libero dentro lo steccato (TRIES tentativi); da `from` (se non INF) anche raggiungibile in linea retta senza
# passare sugli ostacoli. Se non ne trova resta dov'è (o va al centro, la prima volta).
static func _pick(area: Dictionary, gap: float, id: int, n: int, from: Vector2) -> Vector2:
	var rect: Rect2 = (area["rect"] as Rect2).grow(-gap)
	var fallback: Vector2 = (area["rect"] as Rect2).get_center() if from == Vector2.INF else from
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return fallback
	if area.has("circle") and float(area["circle"]) - gap <= 0.0:
		return fallback
	for k in range(TRIES):
		var point := rect.position + rect.size * Vector2(_rand(id, n, 2 * k), _rand(id, n, 2 * k + 1))
		if not _is_free(area, point, gap):
			continue
		if from != Vector2.INF and not _is_path_free(area, from, point, gap):
			continue
		return point
	return fallback


static func _is_free(area: Dictionary, point: Vector2, gap: float) -> bool:
	if area.has("circle") and point.length() > float(area["circle"]) - gap:
		return false
	for block in area["blocks"]:
		if (block as Rect2).grow(gap).has_point(point):
			return false
	for round in area["rounds"]:
		var circle := round as Vector3
		if point.distance_to(Vector2(circle.x, circle.y)) < circle.z + gap:
			return false
	return true


static func _is_path_free(area: Dictionary, from: Vector2, to: Vector2, gap: float) -> bool:
	for i in range(1, PATH_SAMPLES + 1):
		if not _is_free(area, from.lerp(to, float(i) / PATH_SAMPLES), gap):
			return false
	return true


# Numero fisso tra 0 e 1 per (animale, tratto, uso).
static func _rand(id: int, n: int, k: int) -> float:
	return float(posmod(hash(Vector3i(id, n, k)), 10007)) / 10006.0
