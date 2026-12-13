class_name View3D
extends Node3D

# Vista 3D di debug di GameScene: si accende e si spegne col pulsante "3D" (View3DToggleButton). Solo da guardare:
# legge lo stato del gioco tramite GameStateReader e non scrive mai nella simulazione.
# Acceso: nasconde la mappa 2D (la UI resta), crea luce, camera e una Cell3D per ogni macrocella accesa, e le tiene
# allineate a ogni frame (celle che si accendono/spengono, centro che si sposta).
# Spento: libera tutto il 3D (costo zero) e rimette il 2D com'era.

signal active_changed(active: bool)

const GROUP := &"view_3d"
const HOVER_ENABLED := false
# Partita che parte già in 3D (2026-11-27, richiesta utente); il pulsante resta per tornare al 2D. false = parte in 2D.
const START_IN_3D := true

var active: bool = false

var _reader: GameStateReader
var _materials: Materials3D
var _world_root: Node3D
var _camera: Camera3DController
var _cells: Dictionary = {} # Vector2i -> Cell3D
# Edificio sotto il mouse ({"coords", "id"}, vuoto = nessuno), aggiornato in _input.
var _hovered_building: Dictionary = {}
# Anteprima del piazzamento di un edificio (segue il mouse, non sta in una cella).
var _placement_ghost: PlacementGhost3D
# Icone dei lavori sotto il nome delle zone (sullo schermo).
var _work_area_icons: WorkAreaIcons3D
# Persone (pupazzi), rilette e spostate a ogni fotogramma; l'istantanea si riusa.
var _people: People3D
var _people_snapshot := PeopleSnapshot3D.new()
var _weapon_drops: WeaponDrops3D
var _rally_flag: RallyFlag3D
var _weapon_drops_snapshot := WeaponDropsSnapshot3D.new()
# Icone e animazioni del 2D (lampadina, comandi, riti, salute) copiate sullo schermo sopra il loro punto.
var _overhead_icons: OverheadIcons3D
# Animali (pupazzi a quadrupede), riletti a ogni fotogramma come le persone.
var _animals: Animals3D
var _animals_snapshot := AnimalsSnapshot3D.new()


# Alberi lontani semplificati (2026-11-20, scena di prova TreeStressTest: da lontano 52 -> 60 fps): pixel di errore che il
# LOD dei modelli importati (pini, CommonTree) può introdurre; Godot sceglie la versione semplificata per blocco
# (MultiMeshGroup3D). Da vicino resta sempre il modello pieno. La soglia la decide il livello di qualità 3D del giocatore
# (UserOptions.quality_3d_lod_threshold, 2026-11-23: Bassa 48, Media 32, Alta 16), vedi _apply_graphics_options. Le
# catture RenderDoc mostrano alberi e cespugli limitati dai vertici, non dai pixel: soglia alta = versioni leggere prima.

var _lighting: Lighting3D
var _perf_far_hide_applied := false # TEMPORANEO misura FPS (tasto F3 di Perf3D)
var _perf_aniso_level := -1 # TEMPORANEO misura FPS (tasto F3 di Perf3D): livello anisotropo di partenza


func _ready() -> void:
	add_to_group(GROUP)
	set_process(false)
	# La sospensione del disegno 2D (MicroCellRenderer.drawing_suspended) è statica: una partita lasciata in 3D non la
	# passa alla successiva.
	MicroCellRenderer.drawing_suspended = false
	tree_exiting.connect(func() -> void: MicroCellRenderer.drawing_suspended = false)
	Perf3D.reset_keys() # TEMPORANEO misura FPS: ogni partita parte con tutto acceso
	# Differito: il _ready della scena di gioco (genitore) viene dopo il nostro, e il 3D legge la partita già caricata.
	if START_IN_3D:
		activate.call_deferred()


func toggle() -> void:
	if active:
		deactivate()
	else:
		activate()


func activate() -> void:
	if active:
		return
	var game := get_parent() as Node2D
	if game == null:
		push_warning("View3D: il genitore deve essere la scena di gioco 2D.")
		return
	_reader = GameStateReader.new(game)
	_materials = Materials3D.new()
	_world_root = Node3D.new()
	_world_root.name = "World3D"
	add_child(_world_root)
	_lighting = Lighting3D.new()
	_world_root.add_child(_lighting)
	_apply_graphics_options()
	if not UserOptions.graphics_changed.is_connected(_apply_graphics_options):
		UserOptions.graphics_changed.connect(_apply_graphics_options)
	# Cuoco dei pesi dei bordi del terreno (2026-11-27, misura FPS): prima delle celle, che gli chiedono la cottura.
	var weights_baker := TerrainWeightsBaker3D.new()
	weights_baker.name = "TerrainWeightsBaker"
	_world_root.add_child(weights_baker)
	_camera = Camera3DController.new()
	_camera.name = "Camera3D"
	_world_root.add_child(_camera)
	_camera.setup(_reader)
	_camera.make_current()
	# Niente 3D sotto i pannelli aperti (2026-11-22, misura FPS). preload e non il class_name: il gioco lanciato senza
	# editor (es. da RenderDoc) non ha ancora la classe nuova nell'elenco globale.
	_camera.add_child(preload("res://render3d/camera/PanelOccluder3D.gd").new())
	_camera.add_child(preload("res://render3d/debug/CameraBookmark3D.gd").new()) # TEMPORANEO misura FPS: Ins/Home
	_placement_ghost = PlacementGhost3D.new()
	_placement_ghost.name = "PlacementGhost"
	_world_root.add_child(_placement_ghost)
	_work_area_icons = WorkAreaIcons3D.new()
	_work_area_icons.name = "WorkAreaIcons"
	_world_root.add_child(_work_area_icons)
	_people = People3D.new(_materials.vertex_color)
	_world_root.add_child(_people)
	_weapon_drops = WeaponDrops3D.new(_materials.vertex_color)
	_world_root.add_child(_weapon_drops)
	_rally_flag = RallyFlag3D.new(_materials.vertex_color)
	_world_root.add_child(_rally_flag)
	_animals = Animals3D.new(_materials.vertex_color)
	_world_root.add_child(_animals)
	_overhead_icons = OverheadIcons3D.new()
	_overhead_icons.name = "OverheadIcons"
	_world_root.add_child(_overhead_icons)

	_reader.set_2d_visible(false)
	_reader.set_2d_camera_enabled(false)
	active = true
	_sync_cells()
	set_process(true)
	active_changed.emit(true)


func deactivate() -> void:
	if not active:
		return
	set_process(false)
	active = false
	_cells.clear()
	if UserOptions.graphics_changed.is_connected(_apply_graphics_options):
		UserOptions.graphics_changed.disconnect(_apply_graphics_options)
	_lighting = null
	var viewport := get_viewport()
	viewport.scaling_3d_scale = 1.0
	viewport.mesh_lod_threshold = 1.0
	if _world_root != null:
		_world_root.queue_free()
		_world_root = null
	_camera = null
	_placement_ghost = null
	_work_area_icons = null
	_people = null
	_weapon_drops = null
	_rally_flag = null
	_animals = null
	_overhead_icons = null
	_reader.set_2d_visible(true)
	_reader.set_2d_camera_enabled(true)
	_reader = null
	active_changed.emit(false)


# "Centra" col 3D acceso (2026-11-24): posizione della camera 2D (pixel della vista) perché `world_position` compaia al
# centro della mappa visibile nel 3D. Vedi Camera3DController.centering_target.
func centering_target(world_position: Vector2, screen_offset: Vector2) -> Vector2:
	if _camera == null:
		return world_position
	var cell := float(MicroCellRenderer.CELL_SIZE)
	return _camera.centering_target(world_position / cell, screen_offset) * cell


func _process(_delta: float) -> void:
	Perf3D.begin() # TEMPORANEO misura FPS
	if _lighting != null and _lighting.sun != null: # TEMPORANEO misura FPS: tasti F9/F10/F11 di Perf3D
		_lighting.sun.shadow_enabled = not Perf3D.shadows_off
		_lighting.environment.ssao_enabled = UserOptions.ssao_enabled and not Perf3D.ssao_off
		_lighting.environment.glow_enabled = Lighting3D.GLOW_ENABLED and not Perf3D.glow_off
	if _perf_aniso_level < 0: # TEMPORANEO misura FPS: tasto F3 di Perf3D
		_perf_aniso_level = get_viewport().anisotropic_filtering_level
	get_viewport().anisotropic_filtering_level = Viewport.ANISOTROPY_DISABLED if Perf3D.aniso_off else _perf_aniso_level as Viewport.AnisotropicFiltering
	for perf_cell: Cell3D in _cells.values(): # TEMPORANEO misura FPS: tasti F12 (alberi e cespugli) e F4 (terreno) di Perf3D
		if perf_cell._terrain_material != null:
			perf_cell._terrain_material.set_shader_parameter("debug_flat", Perf3D.terrain_flat)
			perf_cell._terrain_material.set_shader_parameter("debug_one_noise", Perf3D.one_noise)
			perf_cell._terrain_material.set_shader_parameter("debug_layers_flat", Perf3D.layers_flat)
		for perf_layer: StringName in [&"trees", &"shrubs"]:
			var perf_node: Node3D = perf_cell._layers.get(perf_layer)
			if perf_node != null:
				perf_node.visible = not Perf3D.vegetation_off
		for perf_layer: StringName in [&"stones", &"sticks", &"ground_fruit", &"ground_plants", &"grass"]: # tasto F3
			var perf_node: Node3D = perf_cell._layers.get(perf_layer)
			if perf_node != null:
				perf_node.visible = not Perf3D.ground_off
	if Perf3D.far_hide_off != _perf_far_hide_applied: # TEMPORANEO misura FPS: tasto F3 di Perf3D, sui blocchi già costruiti
		_perf_far_hide_applied = Perf3D.far_hide_off
		for perf_cell: Cell3D in _cells.values():
			for perf_instance in perf_cell.find_children("*", "MultiMeshInstance3D", true, false):
				if perf_instance.has_meta(&"hide_distance"):
					var perf_end: float = 0.0 if Perf3D.far_hide_off else float(perf_instance.get_meta(&"hide_distance"))
					perf_instance.visibility_range_end = perf_end
					perf_instance.visibility_range_end_margin = perf_end * MultiMeshGroup3D.HIDE_MARGIN
	# Anche a mouse fermo la vista può muoversi (tasti, bordo): la mappa 2D resta allineata al puntatore, così ciò che il
	# gioco segue a ogni fotogramma (trascinamento delle zone, anteprima del piazzamento) resta sotto il mouse.
	var screen := get_viewport().get_mouse_position()
	var ground: Variant = _camera.ground_point(screen) if _camera != null else null
	if ground != null:
		_reader.align_2d_pointer(screen, ground)
	Perf3D.mark(&"3d_puntatore")
	_sync_cells()
	Perf3D.begin()
	if _lighting != null and _camera != null:
		_lighting.follow_camera_distance(_camera.distance())
	Perf3D.mark(&"3d_luce")
	# Anteprima del piazzamento: il gioco la tiene sotto il puntatore allineato; qui solo disegnata.
	# Col ruscello della sua cella (2026-11-26): il guado si mostra dove lo disegnerà BuildingModels3D.ford_fit.
	var ghost_snapshot := _reader.placement_ghost()
	var ghost_cell: Cell3D = _cells.get(ghost_snapshot.coords)
	_placement_ghost.update(ghost_snapshot, ghost_cell.stream_mask() if ghost_cell != null else null)
	Perf3D.mark(&"3d_fantasma")
	_reader.people(_people_snapshot)
	Perf3D.mark(&"lettura_persone")
	_people.update(_people_snapshot)
	Perf3D.mark(&"3d_persone")
	_reader.weapon_drops(_weapon_drops_snapshot)
	_weapon_drops.update(_weapon_drops_snapshot)
	_rally_flag.update(_reader.rally_flag())
	Perf3D.mark(&"armi")
	_reader.animals(_animals_snapshot)
	Perf3D.mark(&"lettura_animali")
	_animals.update(_animals_snapshot)
	Perf3D.mark(&"3d_animali")
	_overhead_icons.update(_reader, _camera)
	Perf3D.mark(&"icone_sopra")
	# Icone dei lavori delle zone: seguono a ogni fotogramma la scritta della loro zona sullo schermo.
	var labels: Array = []
	for coords in _cells:
		labels.append_array((_cells[coords] as Cell3D).work_area_labels())
	_work_area_icons.update(labels, _camera)
	Perf3D.mark(&"icone_zone")
	# Log [3D CONTI] spento il 2026-11-21 (numeri già presi, dava scatti di 6-25 ms ogni 3 secondi): la funzione resta
	# sotto finché non si tolgono tutte le misure temporanee.
	#_log_multimesh_counts_every_interval()


# Opzioni "Grafica 3D" del giocatore (UserOptions, menu Opzioni): ombreggiatura ambientale e risoluzione 3D. Si
# applicano subito, anche con la vista 3D aperta. La risoluzione sotto il 100% usa FSR per ingrandire; scritte e
# pannelli restano a piena risoluzione.
func _apply_graphics_options() -> void:
	var viewport := get_viewport()
	var resolution_scale := clampf(UserOptions.resolution_3d_percent / 100.0, 0.25, 1.0)
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if resolution_scale < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = resolution_scale
	viewport.mesh_lod_threshold = UserOptions.quality_3d_lod_threshold()
	# Filtro delle ombre del sole del livello di qualità (dure in Bassa: ~1 ms in meno sulla Intel UHD).
	RenderingServer.directional_soft_shadow_filter_set_quality(UserOptions.quality_3d_shadow_filter() as RenderingServer.ShadowQuality)
	# Mappa d'ombra del sole del livello (2048 in Bassa), a 16 bit come il valore di progetto.
	RenderingServer.directional_shadow_atlas_set_size(UserOptions.quality_3d_shadow_size(), true)
	# Cespugli da lontano: distanza di cambio del livello, subito su tutte le celle già costruite.
	MultiMeshGroup3D.set_lod_pixels(get_tree(), UserOptions.quality_3d_bush_far_pixels())
	# Ombre degli alberi del livello (spente in Bassa), subito su tutte le celle già costruite.
	Trees3D.set_shadows(get_tree(), UserOptions.quality_3d_tree_shadows())
	if _lighting != null:
		_lighting.apply_graphics_options()


# La misura dei tempi di persone e animali ([3D TIME], 2026-11-21) è stata tolta a misura finita; i conteggi delle
# MultiMesh qui sotto restano, ogni MULTIMESH_COUNTS_INTERVAL secondi, finché servono alla vegetazione.
const MULTIMESH_COUNTS_INTERVAL := 3.0
var _multimesh_counts_start := 0


func _log_multimesh_counts_every_interval() -> void:
	var now := Time.get_ticks_msec()
	if _multimesh_counts_start == 0:
		_multimesh_counts_start = now
	if now - _multimesh_counts_start < MULTIMESH_COUNTS_INTERVAL * 1000.0:
		return
	_multimesh_counts_start = now
	_log_multimesh_counts()


# TEMPORANEO (2026-11-20, richiesta utente: capire perché le latifoglie a modello bloccano il PC). Con la misura dei
# tempi scrive, per ogni gruppo di MultiMesh (Trunks, BroadleafCrowns, Pines, Rocks...): copie in tutte le celle accese,
# copie con il piede dentro l'inquadratura, triangoli totali; più quante celle sono costruite. Da togliere dopo la misura.
var _mesh_triangles: Dictionary = {} # Mesh -> triangoli (contati una volta)


func _log_multimesh_counts() -> void:
	if _world_root == null or _camera == null:
		return
	var groups: Dictionary = {} # nome del gruppo -> [copie, copie in vista, triangoli]
	var stack: Array = [_world_root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		stack.append_array(node.get_children())
		if not node is MultiMeshInstance3D:
			continue
		var instance := node as MultiMeshInstance3D
		var multimesh := instance.multimesh
		if multimesh == null or multimesh.mesh == null:
			continue
		var group_name := String(instance.get_parent().name) if instance.get_parent() != null else "?"
		if not groups.has(group_name):
			groups[group_name] = [0, 0, 0]
		var entry: Array = groups[group_name]
		var count := multimesh.instance_count
		entry[0] += count
		entry[2] += count * _triangles_of(multimesh.mesh)
		for k in range(count):
			var foot := instance.global_transform * multimesh.get_instance_transform(k).origin
			if _camera.is_position_in_frustum(foot):
				entry[1] += 1
	var parts := PackedStringArray()
	var total := 0
	for group_name in groups:
		var entry: Array = groups[group_name]
		total += entry[2]
		parts.append("%s %d (in vista %d, %d tri)" % [group_name, entry[0], entry[1], entry[2]])
	print("[3D CONTI] %d celle | %s | triangoli MultiMesh totali %d" % [_cells.size(), ", ".join(parts), total])


func _triangles_of(mesh: Mesh) -> int:
	if _mesh_triangles.has(mesh):
		return _mesh_triangles[mesh]
	var triangles := 0
	for s in range(mesh.get_surface_count()):
		var arrays := mesh.surface_get_arrays(s)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if indices.is_empty():
			triangles += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		else:
			triangles += indices.size() / 3
	_mesh_triangles[mesh] = triangles
	return triangles


# Click nel 3D (2026-11-19): a ogni evento del mouse la mappa 2D nascosta si allinea al punto del terreno sotto il
# puntatore, prima che il gioco legga l'evento (_input viene prima di _unhandled_input). Le selezioni restano del gioco.
func _input(event: InputEvent) -> void:
	if not active or _camera == null or not (event is InputEventMouse):
		return
	var screen := (event as InputEventMouse).position
	var ground: Variant = _camera.ground_point(screen)
	if ground != null:
		_reader.align_2d_pointer(screen, ground)
	# Edificio sotto il mouse: contorno leggero (passaggio del mouse). Spento il 2026-11-19 (richiesta utente: c'era solo
	# sugli edifici, incoerente e fastidioso); true per riaccenderlo.
	if HOVER_ENABLED and event is InputEventMouseMotion:
		_hovered_building = _reader.building_at(ground) if ground != null else {}


# Celle 3D = celle accese del gioco: crea le nuove, toglie quelle spente, riposiziona le altre (il centro può cambiare).
func _sync_cells() -> void:
	Perf3D.begin() # TEMPORANEO misura FPS
	var live := {}
	for coords in _reader.live_cell_coords():
		live[coords] = true
	for coords in _cells.keys():
		if not live.has(coords):
			(_cells[coords] as Cell3D).queue_free()
			_cells.erase(coords)
	for coords in live:
		if _cells.has(coords):
			(_cells[coords] as Cell3D).place(_reader.cell_origin(coords))
			continue
		var source := _reader.cell_source(coords)
		if source == null:
			continue
		var cell := Cell3D.new()
		cell.build(source, _materials)
		_world_root.add_child(cell)
		_cells[coords] = cell
	Perf3D.mark(&"celle_accese")
	var grid_visible := _reader.grid_visible()
	Perf3D.begin()
	for coords in _cells:
		var cell: Cell3D = _cells[coords]
		# Griglia: segue l'opzione del gioco anche mentre si è in 3D.
		cell.set_grid_visible(grid_visible, _materials)
		Perf3D.mark(&"griglia")
		# Nebbia come nel 2D: la sua texture, aggiornata anche col 2D nascosto.
		cell.set_fog(_reader.fog_texture(coords))
		Perf3D.mark(&"nebbia_texture")
		# Stagione: l'erba alta cambia colore a inizio stagione, come nel 2D.
		var season := _reader.season(coords)
		Perf3D.mark(&"firma_season")
		if cell.needs_refresh(&"season", [season]):
			cell.refresh_season(season, [season])
			BlobShadows3D.set_season(season)
			Perf3D.mark_count(&"rifai_season")
		# Giacimento d'argilla: terreno rifatto quando una microcella si esaurisce (torna prato).
		var clay_deposit_signature := _reader.clay_deposit_signature(coords)
		Perf3D.mark(&"firma_clay_deposit")
		if cell.needs_refresh(&"clay_deposit", clay_deposit_signature):
			cell.refresh_clay_deposit(clay_deposit_signature)
			Perf3D.mark_count(&"rifai_clay_deposit")
		# Zolle d'argilla: rifatte quando una parte della pozza entra nel nero della nebbia o ne esce.
		if not cell.clay_positions().is_empty():
			var hidden_clay := _reader.black_fog_positions(coords, cell.clay_positions())
			Perf3D.mark(&"firma_hidden_clay")
			var clay_signature := [hidden_clay.hash()]
			Perf3D.mark(&"firma_clay")
			if cell.needs_refresh(&"clay", clay_signature):
				cell.refresh_clay(hidden_clay, clay_signature, _materials)
				Perf3D.mark_count(&"rifai_clay")
		# Rocce e sassi: rifatti quando il gioco li cambia.
		var stone_signature := _reader.stone_signature(coords)
		Perf3D.mark(&"firma_stone")
		if cell.needs_refresh(&"stones", stone_signature):
			cell.refresh_stones(_reader.stone_snapshot(coords), stone_signature, _materials)
			Perf3D.mark_count(&"rifai_stones")
		# Bastoni a terra: rifatti quando il 2D riceve la disponibilità nuova (raccolta, stagione, nebbia).
		var sticks_signature := _reader.sticks_signature(coords)
		Perf3D.mark(&"firma_sticks")
		if cell.needs_refresh(&"sticks", sticks_signature):
			cell.refresh_sticks(_reader.sticks_snapshot(coords), sticks_signature, _materials)
			Perf3D.mark_count(&"rifai_sticks")
		# Frutti caduti a terra (ghiande): rifatti quando cambiano stagione, capacità o raccolto dei lotti, o la nebbia.
		var ground_fruit_signature := _reader.ground_fruit_signature(coords)
		Perf3D.mark(&"firma_ground_fruit")
		if cell.needs_refresh(&"ground_fruit", ground_fruit_signature):
			if cell.refresh_ground_fruit(_reader.ground_fruit_snapshot(coords), ground_fruit_signature, _materials):
				Perf3D.mark_count(&"rifai_ground_fruit")
			else:
				Perf3D.mark_count(&"rilegge_ground_fruit")
		# Suoli: prato dove c'è erba, sottobosco sotto alberi e cespugli, ghiaia sotto le rocce, terra altrove.
		var cover_signature := _reader.ground_cover_signature(coords)
		Perf3D.mark(&"firma_cover")
		if cell.needs_refresh(&"ground_cover", cover_signature):
			cell.refresh_ground_cover(_reader.ground_cover_snapshot(coords), cover_signature)
			Perf3D.mark_count(&"rifai_ground_cover")
		# Piantine a terra delle risorse "chiazza d'erba" (verdure selvatiche...): rifatte quando cambia la disponibilità.
		var ground_plants_signature := _reader.ground_patch_signature(coords)
		Perf3D.mark(&"firma_ground_plants")
		if cell.needs_refresh(&"ground_plants", ground_plants_signature):
			cell.refresh_ground_plants(_reader.ground_patch_snapshot(coords), ground_plants_signature)
			Perf3D.mark_count(&"rifai_ground_plants")
		# Piantine coltivate di campi e orti (2026-11-28): rifatte quando cambia lo stato di un lotto.
		var crop_signature := _reader.crop_signature(coords)
		Perf3D.mark(&"firma_crops")
		if cell.needs_refresh(&"crops", crop_signature):
			cell.refresh_crops(_reader.crop_snapshot(coords), crop_signature)
			Perf3D.mark_count(&"rifai_crops")
		# Alberi: rifatti quando cambia l'elenco del 2D (nascite, tagli, nebbia) o l'anno.
		var tree_signature := _reader.tree_signature(coords)
		Perf3D.mark(&"firma_tree")
		if cell.needs_refresh(&"trees", tree_signature):
			# A zone (2026-12-05): solo quelle cambiate si rileggono e si rifanno (Cell3D.refresh_tree_zones).
			cell.refresh_tree_zones(_reader, tree_signature, _materials)
			Perf3D.mark_count(&"rifai_trees_zone")
		# Frutti degli alberi raccolti o ricresciuti: solo quegli alberi cambiano modello (come le bacche dei cespugli).
		var tree_fruit_signature := _reader.tree_fruit_signature(coords)
		if cell.needs_refresh(&"tree_fruits", tree_fruit_signature):
			cell.refresh_tree_fruits(_reader.tree_fruits_shown(coords, cell.tree_fruit_candidates()), tree_fruit_signature)
			Perf3D.mark_count(&"frutti_alberi")
		# Cespugli (macchie, rovi da frutto, tagliati): come gli alberi.
		var shrub_signature := _reader.shrub_signature(coords)
		Perf3D.mark(&"firma_shrub")
		if cell.needs_refresh(&"shrubs", shrub_signature):
			Perf3D.log_changed_signature("cespugli", cell._layer_signatures.get(&"shrubs", []), shrub_signature, # TEMPORANEO
				["elenco vegetazione", "posizioni", "quanti", "anno", "elenco tagliati", "tagliati", "quanti tagliati",
				"elenco morti", "morti", "quanti morti", "stagione", "nebbia su tagliati/morti"])
			Perf3D.begin() # TEMPORANEO
			# A zone (2026-12-05): solo quelle cambiate si rileggono e si rifanno (Cell3D.refresh_shrub_zones).
			cell.refresh_shrub_zones(_reader, shrub_signature, _materials)
			Perf3D.mark_count(&"rifai_shrubs_zone")
		# Bacche raccolte o ricresciute: solo quei cespugli cambiano modello (come il 2D, che lì rifà solo i frutti).
		var berry_signature := _reader.shrub_berry_signature(coords)
		if cell.needs_refresh(&"shrub_berries", berry_signature):
			var candidates := cell.shrub_berry_candidates()
			cell.refresh_shrub_berries(_reader.shrub_berries_shown(coords, candidates[0], candidates[1]), berry_signature)
			Perf3D.mark_count(&"bacche_cespugli")
		# Focolari: rifatti quando cambia l'elenco degli edifici del 2D o lo stato di un focolare (acceso, braci, spento).
		var hearth_signature := _reader.hearth_signature(coords)
		Perf3D.mark(&"firma_hearth")
		if cell.needs_refresh(&"hearths", hearth_signature):
			cell.refresh_hearths(_reader.hearth_snapshot(coords), hearth_signature, _materials)
			Perf3D.mark_count(&"rifai_hearths")
		# Edifici in fiamme (2026-11-28): rifatti quando un fuoco si accende, cambia fase o si spegne. Impronta senza fuochi
		# = elenco vuoto fisso, nessun lavoro.
		var fire_signature := _reader.building_fire_signature(coords)
		if cell.needs_refresh(&"building_fires", fire_signature):
			cell.refresh_building_fires(_reader.building_fire_snapshot(coords), fire_signature)
		# Siti di deposito (per ora solo lo spiazzo di terra battuta): rifatti quando cambia l'elenco degli edifici.
		var buildings_signature := _reader.buildings_signature(coords)
		Perf3D.mark(&"firma_buildings")
		if cell.needs_refresh(&"deposit_sites", buildings_signature):
			cell.refresh_deposit_sites(_reader.building_places(coords, "deposit_site"), buildings_signature, _materials)
			Perf3D.mark_count(&"rifai_deposit_sites")
		# Trappole montate (2026-11-27): rifatte quando il 2D le ridisegna (GameData.placed_traps_revision).
		var traps_signature := _reader.traps_signature(coords)
		if cell.needs_refresh(&"traps", traps_signature):
			cell.refresh_traps(_reader.traps_snapshot(coords), traps_signature, _materials)
			Perf3D.mark_count(&"rifai_traps")
		# Mucchietti delle scorte (un segnaposto per posto occupato del magazzino): rifatti quando cambia un posto.
		var piles := _reader.storage_piles(coords)
		Perf3D.mark(&"firma_piles")
		var piles_signature := piles.signature()
		Perf3D.mark(&"firma_piles")
		if cell.needs_refresh(&"storage_piles", piles_signature):
			cell.refresh_storage_piles(piles, piles_signature, _materials)
			Perf3D.mark_count(&"rifai_storage_piles")
		# Terra battuta (l'edificio): mattonelle come nel 2D; in cantiere compare man mano col lavoro.
		var dirt_signature := _reader.dirt_ground_signature(coords)
		Perf3D.mark(&"firma_dirt")
		if cell.needs_refresh(&"dirt_ground", dirt_signature):
			cell.refresh_dirt_ground(_reader.dirt_ground_tiles(coords), dirt_signature)
			Perf3D.mark_count(&"rifai_dirt_ground")
		# Erba calpestata dei pascoli delle mandrie (2026-11-28): come HerdSignLayer nel 2D.
		var trampled_signature := _reader.trampled_grass_signature(coords)
		if cell.needs_refresh(&"trampled_grass", trampled_signature):
			cell.refresh_trampled_grass(_reader.trampled_grass_image(coords), trampled_signature)
			Perf3D.mark_count(&"rifai_trampled_grass")
		# Cerchi di sassi: come i depositi.
		if cell.needs_refresh(&"pebble_circles", buildings_signature):
			cell.refresh_pebble_circles(_reader.building_places(coords, "pebble_circle"), buildings_signature, _materials)
			Perf3D.mark_count(&"rifai_pebble_circles")
		# Aree di lavoro (layer acceso, zona selezionata, scelta della zona, trascinamento): come nel 2D.
		var areas := _reader.work_areas(coords)
		Perf3D.mark(&"firma_areas")
		var areas_signature := areas.signature()
		Perf3D.mark(&"firma_areas")
		if cell.needs_refresh(&"work_areas", areas_signature):
			cell.refresh_work_areas(areas, areas_signature)
			Perf3D.mark_count(&"rifai_work_areas")
		# Cerchi di influenza (layer 🎭 👑 🌙 🪰, bottone "Mostra influenza" e anteprima): come nel 2D.
		var influence := _reader.influence(coords)
		Perf3D.mark(&"firma_influence")
		var influence_signature := influence.signature()
		Perf3D.mark(&"firma_influence")
		if cell.needs_refresh(&"influence", influence_signature):
			cell.refresh_influence(influence, influence_signature)
			Perf3D.mark_count(&"rifai_influence")
		# Percorribilità (layer 🚧): microcelle bloccate in rosso, rifatte solo quando cambia la griglia del pathfinding.
		var walkability_signature := _reader.walkability_signature(coords)
		if cell.needs_refresh(&"walkability", walkability_signature):
			var runs: Array[Rect2i] = []
			if not walkability_signature.is_empty():
				runs = _reader.walkability_runs(coords)
			cell.refresh_walkability(runs, walkability_signature)
			Perf3D.mark_count(&"rifai_walkability")
		# Trappole 🪤 e Copertura acqua 💧: i rettangoli dell'overlay 2D, rifatti solo quando cambia la sua impronta.
		var rects_overlay := _reader.map_layer_rects_overlay(coords)
		var rects_signature: Array = rects_overlay.call("layer_signature") if rects_overlay != null else []
		if cell.needs_refresh(&"map_layer_rects", rects_signature):
			var rects: Array[Rect2i] = []
			var rect_colors := PackedColorArray()
			if rects_overlay != null:
				rects = rects_overlay.call("layer_rects")
				rect_colors = rects_overlay.call("layer_colors")
			cell.refresh_map_layer_rects(rects, rect_colors, rects_signature)
			Perf3D.mark_count(&"rifai_map_layer_rects")
		# Selezione (dal 2D) e edificio sotto il mouse: alone a terra, riquadro, contorno sui modelli.
		var hovered_id: int = int(_hovered_building.get("id", -1)) if _hovered_building.get("coords") == coords else -1
		var selection := _reader.selection(coords, hovered_id)
		Perf3D.mark(&"firma_selection")
		var selection_signature := selection.signature()
		Perf3D.mark(&"firma_selection")
		if cell.needs_refresh(&"selection", selection_signature):
			cell.refresh_selection(selection, selection_signature)
			Perf3D.mark_count(&"rifai_selection")
		# Edifici con modello Blender (tenda di rami): rifatti anche quando la fase del cantiere cambia.
		var models_signature := _reader.building_models_signature(coords)
		Perf3D.mark(&"firma_models")
		if cell.needs_refresh(&"building_models", models_signature):
			cell.refresh_building_models(_reader.building_models(coords), models_signature)
			Perf3D.mark_count(&"rifai_building_models")
