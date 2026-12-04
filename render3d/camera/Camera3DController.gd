class_name Camera3DController
extends Camera3D

# Camera della vista 3D: alta e inclinata, guarda lo stesso punto della camera 2D (che resta la fonte del "dove sono"
# per il gioco: celle accese, ritorno al 2D). Comandi:
# - WASD / frecce: spostamento (secondo la direzione in cui si guarda)
# - mouse al bordo dello schermo: spostamento, con la stessa regola del 2D
# - rotella: zoom
# - tasto centrale trascinato: spostamento
# - tasto destro trascinato: rotazione (orizzontale) e piccola correzione dell'inclinazione (verticale)
# L'inclinazione segue lo zoom, come nei gestionali di villaggi: da lontano più dall'alto (PITCH_FAR_DEG), da vicino
# più di fianco (PITCH_NEAR_DEG). Mai quasi verticale: lì il 3D sembra piatto.
# Il click sinistro passa al gioco (selezione come nel 2D, vedi ground_point e View3D._input); gli altri clic si
# fermano qui.

const PAN_SPEED_PER_DISTANCE := 1.1
const ZOOM_FACTOR := 0.88
const MIN_DISTANCE := 10.0
const MAX_DISTANCE := 450.0
# Distanza di partenza senza una salvata (partita nuova, salvataggio precedente).
const DEFAULT_DISTANCE := 80.0
const PITCH_NEAR_DEG := 35.0
const PITCH_FAR_DEG := 60.0
# Correzione a mano col tasto destro, attorno all'angolo automatico.
const PITCH_OFFSET_MAX_DEG := 8.0
const ROTATE_SPEED := 0.006
const FOV_DEG := 32.0

var _reader: GameStateReader
var _yaw: float = 0.0
var _pitch_offset_deg: float = 0.0
var _distance: float = 80.0
var _edge_pan_hover_time: float = 0.0
# Tasto destro (2026-11-20, richiesta utente: nel 3D il destro non annullava il piazzamento né deselezionava come nel 2D):
# trascinato gira la vista; premuto e lasciato quasi fermo è un clic destro del gioco, ripassato al gioco al rilascio.
const RIGHT_CLICK_MAX_DRAG := 6.0
var _right_drag: float = 0.0
var _passing_right_click := false


# Distanza dal punto guardato (zoom): la usa la luce per le ombre vicine (Lighting3D.follow_camera_distance).
func distance() -> float:
	return _distance


func setup(reader: GameStateReader) -> void:
	_reader = reader
	fov = FOV_DEG
	near = 0.5
	far = 2000.0
	# Distanza iniziale (2026-12-02, richiesta utente): quella salvata nella partita; senza, DEFAULT_DISTANCE. Non più
	# ricavata dallo zoom 2D, che non segue la rotella del 3D e al caricamento portava quasi sempre a MAX_DISTANCE.
	var saved := reader.camera_3d_distance()
	_distance = clampf(saved if saved > 0.0 else DEFAULT_DISTANCE, MIN_DISTANCE, MAX_DISTANCE)
	_update_transform()


func _process(delta: float) -> void:
	if _reader == null:
		return
	if not _reader.camera_input_locked():
		var direction := Vector2.ZERO
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			direction.y -= 1
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			direction.y += 1
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			direction.x -= 1
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			direction.x += 1
		if direction != Vector2.ZERO:
			_reader.move_camera(_screen_to_ground(direction.normalized()) * _distance * PAN_SPEED_PER_DISTANCE * delta)
		# Mouse al bordo dello schermo: come nel 2D, parte dopo una breve attesa.
		var edge := _reader.edge_pan_vector()
		if edge == Vector2.ZERO:
			_edge_pan_hover_time = 0.0
		else:
			_edge_pan_hover_time += delta
			if _edge_pan_hover_time >= _reader.edge_pan_delay():
				_reader.move_camera(_screen_to_ground(edge) * _distance * PAN_SPEED_PER_DISTANCE * delta)
	else:
		_edge_pan_hover_time = 0.0
	_update_transform()


func _unhandled_input(event: InputEvent) -> void:
	if _reader == null or _reader.camera_input_locked() or _passing_right_click:
		return
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_RIGHT:
			if button.pressed:
				_right_drag = 0.0
			elif _right_drag <= RIGHT_CLICK_MAX_DRAG:
				_pass_right_click(button)
		if button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_UP:
			_distance = maxf(MIN_DISTANCE, _distance * ZOOM_FACTOR)
			_reader.set_camera_3d_distance(_distance)
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_distance = minf(MAX_DISTANCE, _distance / ZOOM_FACTOR)
			_reader.set_camera_3d_distance(_distance)
		# Il tasto sinistro (click e doppio click) passa al gioco, che seleziona come nel 2D (View3D allinea la mappa 2D
		# nascosta al puntatore). Gli altri tasti restano della camera: destro e centrale trascinati muovono la vista.
		if button.button_index != MOUSE_BUTTON_LEFT:
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if motion.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			var world_per_pixel := _distance * 2.0 * tan(deg_to_rad(FOV_DEG) * 0.5) / get_viewport().get_visible_rect().size.y
			_reader.move_camera(_screen_to_ground(-motion.relative) * world_per_pixel)
			get_viewport().set_input_as_handled()
		elif motion.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_right_drag += motion.relative.length()
			_yaw -= motion.relative.x * ROTATE_SPEED
			_pitch_offset_deg = clampf(_pitch_offset_deg + motion.relative.y * ROTATE_SPEED * 40.0, -PITCH_OFFSET_MAX_DEG, PITCH_OFFSET_MAX_DEG)
			get_viewport().set_input_as_handled()


# Clic destro senza trascinamento: lo stesso evento (premuto, poi rilasciato) rimandato al gioco, che lo tratta come nel
# 2D (annulla il piazzamento, deseleziona, ordini col destro). Mentre passa la camera non lo trattiene.
func _pass_right_click(release: InputEventMouseButton) -> void:
	var press := release.duplicate() as InputEventMouseButton
	press.pressed = true
	_passing_right_click = true
	get_viewport().push_input(press)
	get_viewport().push_input(release.duplicate())
	_passing_right_click = false


# Punto del terreno sotto un punto dello schermo, in microcelle (x, y della mappa 2D, coordinate della vista); null se
# il raggio non scende verso il terreno. Prima col piano a quota 0, poi qualche ritocco con l'altezza vera del terreno.
func ground_point(screen: Vector2) -> Variant:
	if _reader == null:
		return null
	var origin := project_ray_origin(screen)
	var direction := project_ray_normal(screen)
	if direction.y > -0.001:
		return null
	var height := 0.0
	var hit := origin
	for i in range(4):
		hit = origin + direction * ((height - origin.y) / direction.y)
		height = _reader.ground_height_at(Vector2(hit.x, hit.z))
	return Vector2(hit.x, hit.z)


# "Centra" (2026-11-24, richiesta utente): punto da far guardare alla camera (microcelle, coordinate della vista) perché
# `point` compaia al centro della parte di mappa visibile, cioè spostato di -screen_offset pixel dal centro dello schermo
# (screen_offset = centro dello schermo - centro della mappa visibile, come lo calcola GameScene._animate_camera_to).
# Tiene conto dell'altezza del terreno sotto il punto (la camera guarda un punto a quota 0), della rotazione e della
# distanza della camera 3D, non dello zoom 2D.
func centering_target(point: Vector2, screen_offset: Vector2) -> Vector2:
	var pitch := deg_to_rad(_current_pitch_deg())
	var toward_camera := Vector2(sin(_yaw), cos(_yaw))
	var target := point - toward_camera * (_reader.ground_height_at(point) / tan(pitch))
	var world_per_pixel := _distance * 2.0 * tan(deg_to_rad(FOV_DEG) * 0.5) / get_viewport().get_visible_rect().size.y
	return target + _screen_to_ground(Vector2(screen_offset.x, screen_offset.y / sin(pitch)) * world_per_pixel)


# Direzione sullo schermo (x a destra, y in basso) -> direzione sul terreno in microcelle (x, y della mappa 2D).
func _screen_to_ground(screen: Vector2) -> Vector2:
	var right := Vector2(cos(_yaw), -sin(_yaw))
	var down := Vector2(sin(_yaw), cos(_yaw))
	return right * screen.x + down * screen.y


func _update_transform() -> void:
	var target_2d := _reader.camera_position()
	var target := Vector3(target_2d.x, 0.0, target_2d.y)
	var pitch := deg_to_rad(_current_pitch_deg())
	var offset := Vector3(sin(_yaw) * cos(pitch), sin(pitch), cos(_yaw) * cos(pitch)) * _distance
	look_at_from_position(target + offset, target, Vector3.UP)


# Angolo automatico dallo zoom (in scala logaritmica: ogni scatto di rotella pesa uguale), più la correzione a mano,
# sempre dentro PITCH_NEAR_DEG..PITCH_FAR_DEG.
func _current_pitch_deg() -> float:
	var t := clampf(log(_distance / MIN_DISTANCE) / log(MAX_DISTANCE / MIN_DISTANCE), 0.0, 1.0)
	return clampf(lerpf(PITCH_NEAR_DEG, PITCH_FAR_DEG, t) + _pitch_offset_deg, PITCH_NEAR_DEG, PITCH_FAR_DEG)
