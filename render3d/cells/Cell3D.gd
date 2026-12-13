class_name Cell3D
extends Node3D

# UNA macrocella accesa nella vista 3D: mette insieme i suoi oggetti 3D (terreno, acqua, ruscello, argilla, griglia, rocce e sassi) a partire
# dai dati letti da GameStateReader. Posizionata come il container 2D della stessa cella (1 microcella = 1 unità 3D).

const WATER_SEA := 0
const WATER_LAKE := 1
const WATER_RIVER := 2
# Coperta nera sopra la nebbia nera piena (fog_cover.gdshader): nasconde il terreno lì sotto, che non si paga più.
const FOG_COVER_SHADER := preload("res://render3d/objects/terrain/fog_cover.gdshader")
const PATH_STRIP := preload("res://render3d/objects/buildings/PathStrip3D.gd")

var coords: Vector2i
var _grid: MeshInstance3D
var _source: Cell3DSource
# Livelli rifatti quando il gioco li cambia (rocce e sassi, alberi): nome -> nodo e nome -> impronta (vedi needs_refresh).
var _layers: Dictionary = {}
var _layer_signatures: Dictionary = {}
var _terrain_material: ShaderMaterial
var _water_material: ShaderMaterial
# Quantità d'argilla per angolo (ClayPatch3D.corner_weights), tenuta per rifare le zolle quando cambia la nebbia.
var _clay_weights: PackedFloat32Array
# Terreno e ciò che serve a rifarlo quando il giacimento d'argilla cambia (refresh_clay_deposit).
var _terrain: MeshInstance3D
var _water_cells: Dictionary
var _stream_mask: Image
var _fog_cover: MeshInstance3D
var _fog_cover_material: ShaderMaterial
var _selected_building_id: int = -1
var _hovered_building_id: int = -1


func build(source: Cell3DSource, materials: Materials3D) -> void:
	coords = source.coords
	_source = source
	name = "Cell_%d_%d" % [coords.x, coords.y]
	place(source.origin)
	var water_cells := _collect_water_cells(source)
	var clay_weights := ClayPatch3D.corner_weights(source)
	_clay_weights = clay_weights
	# Il ruscello lo disegna lo shader del terreno: ogni cella ha la sua copia del materiale con la sua maschera (le
	# texture restano condivise).
	var stream_mask := StreamMask3D.build(source)
	_terrain_material = TerrainMaterial3D.for_cell(materials.terrain, _base_global(), stream_mask)
	_water_cells = water_cells
	_stream_mask = stream_mask
	_terrain = TerrainMesh3D.build(source, water_cells, clay_weights, stream_mask, _terrain_material)
	add_child(_terrain)
	_build_fog_cover()
	_layer_signatures[&"clay_deposit"] = [source.clay_positions.size()]
	_water_material = WaterMesh3D.for_cell(materials.water, _base_global())
	var water := WaterMesh3D.build(water_cells, _water_material)
	if water != null:
		add_child(water)
	# Zolle d'argilla: livello rifatto con la nebbia (refresh_clay).


func place(origin: Vector2) -> void:
	position = Vector3(origin.x, 0.0, origin.y)


# La griglia si costruisce solo la prima volta che serve.
func set_grid_visible(value: bool, materials: Materials3D) -> void:
	if value and _grid == null:
		_grid = GridLines3D.build(_source, materials.grid)
		add_child(_grid)
	if _grid != null:
		_grid.visible = value


# true se l'impronta letta dal gioco per quel livello è cambiata (roccia esaurita, sassi raccolti, alberi nati o tagliati).
func needs_refresh(layer: StringName, signature: Array) -> bool:
	var previous: Array = _layer_signatures.get(layer, [])
	if not _layer_signatures.has(layer) or signature.size() != previous.size():
		return true
	for i in range(signature.size()):
		if not _same_value(signature[i], previous[i]):
			return true
	return false


func refresh_stones(snapshot: StoneSnapshot3D, signature: Array, materials: Materials3D) -> void:
	var stones := Node3D.new()
	var base_global := _base_global()
	var rocks := Rock3D.build(snapshot, base_global, materials.vertex_color)
	if rocks != null:
		stones.add_child(rocks)
	var paint := PaintedRock3D.build(snapshot, base_global)
	if paint != null:
		stones.add_child(paint)
	var pebbles := Pebble3D.build(snapshot, base_global, materials.vertex_color)
	if pebbles != null:
		stones.add_child(pebbles)
	_set_layer(&"stones", stones, signature)


func refresh_sticks(snapshot: SticksSnapshot3D, signature: Array, materials: Materials3D) -> void:
	_set_layer(&"sticks", Sticks3D.build(snapshot, _base_global(), materials.vertex_color_linear), signature)


# Frutti a terra (2026-12-05, misura FPS: ogni ghianda raccolta rifaceva lo strato, ~10 ms): il disegno dipende solo da
# quanti mucchietti ha ogni lotto (GroundFruit3D.tier_counts), che cambia di rado; se è uguale si tiene lo strato e si
# aggiorna solo l'impronta. true se lo strato è stato rifatto.
var _ground_fruit_tiers: Dictionary = {}


func refresh_ground_fruit(snapshot: GroundFruitSnapshot3D, signature: Array, materials: Materials3D) -> bool:
	var tiers := GroundFruit3D.tier_counts(snapshot)
	if _layer_signatures.has(&"ground_fruit") and tiers == _ground_fruit_tiers:
		_layer_signatures[&"ground_fruit"] = signature
		return false
	_ground_fruit_tiers = tiers
	_set_layer(&"ground_fruit", GroundFruit3D.build(snapshot, _base_global(), materials.vertex_color_linear), signature)
	return true


func refresh_ground_plants(snapshot: GroundPatchSnapshot3D, signature: Array) -> void:
	_set_layer(&"ground_plants", GroundPlants3D.build(snapshot, _base_global()), signature)


# Piantine coltivate di campi e orti (2026-11-28, CropPlants3D).
func refresh_crops(items: Array, signature: Array) -> void:
	_set_layer(&"crops", CropPlants3D.build(items, _base_global()), signature)


func refresh_grass(snapshot: GrassSnapshot3D, signature: Array) -> void:
	_set_layer(&"grass", GrassTufts3D.build(snapshot, _base_global()), signature)


# Suoli (prato, sottobosco, ghiaia, terra): non è un nodo, è la maschera del materiale del terreno (aggiornata sul posto).
func refresh_ground_cover(snapshot: GroundCoverSnapshot3D, signature: Array) -> void:
	_layer_signatures[&"ground_cover"] = signature
	TerrainMaterial3D.set_cover(_terrain_material, GroundCover3D.build_image(snapshot))
	TerrainWeightsBaker3D.request(self)


# Stagione del 2D: colore dell'erba alta (verde, dorata, secca d'inverno), nel materiale del terreno.
func refresh_season(season: GameTypes.Season, signature: Array) -> void:
	_layer_signatures[&"season"] = signature
	TerrainMaterial3D.set_season(_terrain_material, season)


# Nebbia: la texture del 2D (GameStateReader.fog_texture) data allo shader del terreno; si aggiorna da sola, qui si
# assegna solo quando cambia (la prima volta).
func set_fog(texture: Texture2D) -> void:
	if _terrain_material.get_shader_parameter("fog_mask") != texture:
		_terrain_material.set_shader_parameter("fog_mask", texture)
		_water_material.set_shader_parameter("fog_mask", texture)
		_fog_cover_material.set_shader_parameter("fog_mask", texture)


# Microcelle d'argilla della cella (le stesse del 2D).
# Maschera del ruscello della cella (StreamMask3D), null se non ce n'è: per il guado della sagoma di piazzamento.
func stream_mask() -> Image:
	return _stream_mask


func clay_positions() -> Dictionary:
	return _source.clay_positions


# Giacimento d'argilla cambiato (microcelle esaurite: nel 2D tornano terreno normale, ClayDepositService.extract): rifà
# conca e colore del terreno e toglie le zolle, che View3D rimette (refresh_clay) se resta argilla. Il materiale resta
# lo stesso (maschere e nebbia intatte).
func refresh_clay_deposit(signature: Array) -> void:
	_layer_signatures[&"clay_deposit"] = signature
	_clay_weights = ClayPatch3D.corner_weights(_source)
	var terrain := TerrainMesh3D.build(_source, _water_cells, _clay_weights, _stream_mask, _terrain_material)
	if _terrain != null:
		_terrain.queue_free()
	_terrain = terrain
	add_child(_terrain)
	_build_fog_cover()
	_set_layer(&"clay", null, [])
	_layer_signatures.erase(&"clay")


# Zolle d'argilla, tranne sotto il nero della nebbia (`hidden`: microcelle, da GameStateReader.black_fog_positions).
func refresh_clay(hidden: Array, signature: Array, materials: Materials3D) -> void:
	var hidden_set := {}
	for pos in hidden:
		hidden_set[pos] = true
	_set_layer(&"clay", ClayPatch3D.build(_source, _clay_weights, materials.vertex_color, hidden_set), signature)


# Alberi a zone (2026-12-05, GameStateReader.tree_zones), come i cespugli (refresh_shrub_zones): un figlio per zona
# (Trees3D.build della zona); si rileggono e rifanno solo le zone il cui elenco (vivi, tagliati, morti, nascosti) è
# cambiato, tutte se cambiano anno, parametri d'età o stagione. Le zone sparite si tolgono.
func refresh_tree_zones(reader: GameStateReader, signature: Array, materials: Materials3D) -> void:
	_layer_signatures[&"trees"] = signature
	var container: Node3D = _layers.get(&"trees")
	if container == null:
		container = Node3D.new()
		container.name = "Trees"
		add_child(container)
		_layers[&"trees"] = container
	var globals := reader.tree_zone_globals(coords)
	var all_dirty: bool = container.get_meta(&"globals", []) != globals
	container.set_meta(&"globals", globals)
	var existing := {}
	for child in container.get_children():
		existing[child.get_meta(&"zone")] = child
	var zones := reader.tree_zones(coords)
	var base_global := _base_global()
	for zone: Vector2i in zones:
		var data: Dictionary = zones[zone]
		var zone_signature: Array = [data["keys"], data["cut"], data["dead"], data["hidden"]]
		var old: Node3D = existing.get(zone)
		existing.erase(zone)
		if old != null and not all_dirty and old.get_meta(&"zone_signature") == zone_signature:
			continue
		var node := Trees3D.build(reader.tree_zone_snapshot(coords, data), base_global, materials.vertex_color)
		if old != null:
			container.remove_child(old)
			old.queue_free()
		if node == null:
			continue
		node.name = "Zone_%d_%d" % [zone.x, zone.y]
		node.set_meta(&"zone", zone)
		node.set_meta(&"zone_signature", zone_signature)
		container.add_child(node)
	for zone in existing:
		container.remove_child(existing[zone])
		(existing[zone] as Node).queue_free()


# Alberi i cui frutti cambiano con la raccolta, come costruiti dall'ultimo refresh_tree_zones: [individui, jitter, risorse]
# di tutte le zone in fila, nell'ordine dei figli (vuoti se nessuno). refresh_tree_fruits divide `shown` nello stesso ordine.
func tree_fruit_candidates() -> Array:
	var keys: Array = []
	var jitters: Array = []
	var resources: Array = []
	var container: Node3D = _layers.get(&"trees")
	if container != null:
		for zone_node in container.get_children():
			if zone_node.has_meta(&"fruit_keys"):
				keys.append_array(zone_node.get_meta(&"fruit_keys"))
				jitters.append_array(zone_node.get_meta(&"fruit_jitters"))
				resources.append_array(zone_node.get_meta(&"fruit_resources"))
	return [keys, jitters, resources]


# Frutti degli alberi raccolti o ricresciuti: cambiano solo quegli alberi (Trees3D.apply_fruits, zona per zona), senza
# rifare il livello.
func refresh_tree_fruits(shown: PackedByteArray, signature: Array) -> void:
	_layer_signatures[&"tree_fruits"] = signature
	var container: Node3D = _layers.get(&"trees")
	if container == null:
		return
	var offset := 0
	for zone_node in container.get_children():
		if not zone_node.has_meta(&"fruit_keys"):
			continue
		var count: int = (zone_node.get_meta(&"fruit_keys") as Array).size()
		Trees3D.apply_fruits(zone_node, shown.slice(offset, offset + count))
		offset += count


# Cespugli a zone (2026-12-05, GameStateReader.shrub_zones): il livello è un nodo con un figlio per zona (Shrubs3D.build
# della zona); si rileggono e rifanno solo le zone il cui elenco (vivi, tagliati, morti, nascosti dalla nebbia) è cambiato,
# tutte se cambiano anno, parametri d'età o stagione. Le zone sparite si tolgono.
func refresh_shrub_zones(reader: GameStateReader, signature: Array, materials: Materials3D) -> void:
	_layer_signatures[&"shrubs"] = signature
	var container: Node3D = _layers.get(&"shrubs")
	if container == null:
		container = Node3D.new()
		container.name = "Shrubs"
		add_child(container)
		_layers[&"shrubs"] = container
	var globals := reader.shrub_zone_globals(coords)
	var all_dirty: bool = container.get_meta(&"globals", []) != globals
	container.set_meta(&"globals", globals)
	var existing := {}
	for child in container.get_children():
		existing[child.get_meta(&"zone")] = child
	var zones := reader.shrub_zones(coords)
	var base_global := _base_global()
	for zone: Vector2i in zones:
		var data: Dictionary = zones[zone]
		var zone_signature: Array = [data["keys"], data["cut"], data["dead"], data["hidden"]]
		var old: Node3D = existing.get(zone)
		existing.erase(zone)
		if old != null and not all_dirty and old.get_meta(&"zone_signature") == zone_signature:
			continue
		var node := Shrubs3D.build(reader.shrub_zone_snapshot(coords, data), base_global, materials.vertex_color, old)
		if old != null:
			container.remove_child(old)
			old.queue_free()
		if node == null:
			continue
		node.name = "Zone_%d_%d" % [zone.x, zone.y]
		node.set_meta(&"zone", zone)
		node.set_meta(&"zone_signature", zone_signature)
		container.add_child(node)
	for zone in existing:
		container.remove_child(existing[zone])
		(existing[zone] as Node).queue_free()


# Cespugli che possono avere le bacche, come costruiti dall'ultimo refresh_shrub_zones: [individui, jitter] di tutte le
# zone in fila, nell'ordine dei figli (vuoti se nessuno). refresh_shrub_berries divide `shown` nello stesso ordine.
func shrub_berry_candidates() -> Array:
	var keys: Array = []
	var jitters: Array = []
	var container: Node3D = _layers.get(&"shrubs")
	if container != null:
		for zone_node in container.get_children():
			if zone_node.has_meta(&"berry_keys"):
				keys.append_array(zone_node.get_meta(&"berry_keys"))
				jitters.append_array(zone_node.get_meta(&"berry_jitters"))
	return [keys, jitters]


# Bacche raccolte o ricresciute: cambia solo quei cespugli (Shrubs3D.apply_berries, zona per zona), senza rifare il livello.
func refresh_shrub_berries(shown: PackedByteArray, signature: Array) -> void:
	_layer_signatures[&"shrub_berries"] = signature
	var container: Node3D = _layers.get(&"shrubs")
	if container == null:
		return
	var offset := 0
	for zone_node in container.get_children():
		if not zone_node.has_meta(&"berry_keys"):
			continue
		var count: int = (zone_node.get_meta(&"berry_keys") as Array).size()
		Shrubs3D.apply_berries(zone_node, shown.slice(offset, offset + count))
		offset += count


func refresh_hearths(snapshot: HearthSnapshot3D, signature: Array, materials: Materials3D) -> void:
	_set_layer(&"hearths", Hearth3D.build(snapshot, _base_global(), materials.vertex_color), signature)


# Edifici in fiamme (2026-11-28): fiamme, fumo e luce sopra il modello, più grandi a ogni fase.
func refresh_building_fires(snapshot: BuildingFireSnapshot3D, signature: Array) -> void:
	_set_layer(&"building_fires", BuildingFire3D.build(snapshot, _base_global()), signature)


func refresh_deposit_sites(snapshot: BuildingPlacesSnapshot3D, signature: Array, materials: Materials3D) -> void:
	_set_layer(&"deposit_sites", DepositSite3D.build(snapshot, _base_global(), materials.vertex_color), signature)


# Trappole montate sul territorio (2026-11-27), armate e rotte, come il 2D.
func refresh_traps(snapshot: TrapsSnapshot3D, signature: Array, materials: Materials3D) -> void:
	_set_layer(&"traps", Traps3D.build(snapshot, _base_global(), materials.vertex_color_linear, _stream_mask), signature)


# Mucchietti delle scorte nei magazzini (segnaposto colorato per risorsa).
func refresh_storage_piles(snapshot: StoragePilesSnapshot3D, signature: Array, materials: Materials3D) -> void:
	_set_layer(&"storage_piles", Piles3D.build(snapshot, _base_global(), materials.vertex_color_linear), signature)


func refresh_pebble_circles(snapshot: BuildingPlacesSnapshot3D, signature: Array, materials: Materials3D) -> void:
	_set_layer(&"pebble_circles", PebbleCircle3D.build(snapshot, _base_global(), materials.vertex_color), signature)


func refresh_work_areas(snapshot: WorkAreasSnapshot3D, signature: Array) -> void:
	_set_layer(&"work_areas", WorkAreas3D.build(snapshot, _base_global()), signature)


func refresh_walkability(runs: Array[Rect2i], signature: Array) -> void:
	_set_layer(&"walkability", Walkability3D.build(runs, _base_global()), signature)


# Layer 🪤 Trappole e 💧 Copertura acqua (2026-11-29): i rettangoli colorati dell'overlay 2D acceso, sul terreno.
func refresh_map_layer_rects(rects: Array[Rect2i], colors: PackedColorArray, signature: Array) -> void:
	_set_layer(&"map_layer_rects", Walkability3D.build_colored(rects, colors, _base_global()), signature)


func refresh_influence(snapshot: InfluenceSnapshot3D, signature: Array) -> void:
	_set_layer(&"influence", Influence3D.build(snapshot, _base_global()), signature)


# Scritte delle zone di questa cella con le icone dei lavori da mettere sotto (WorkAreaIcons3D).
func work_area_labels() -> Array:
	var labels: Array = []
	var layer: Node = _layers.get(&"work_areas")
	if layer != null:
		for child in layer.get_children():
			if child is Label3D and child.has_meta(WorkAreas3D.ICON_KEYS_META):
				labels.append(child)
	return labels


# Selezione (alone a terra, riquadro) e contorno sui modelli degli edifici selezionati o sotto il mouse.
func refresh_selection(snapshot: SelectionSnapshot3D, signature: Array) -> void:
	_set_layer(&"selection", SelectionFrame3D.build(snapshot, _base_global()), signature)
	_selected_building_id = snapshot.selected_building_id
	_hovered_building_id = snapshot.hovered_building_id
	Outline3D.apply(_layers.get(&"building_models"), _selected_building_id, _hovered_building_id)


func refresh_building_models(snapshot: BuildingModelsSnapshot3D, signature: Array) -> void:
	_set_layer(&"building_models", BuildingModels3D.build(snapshot, _base_global(), _stream_mask), signature)
	Outline3D.apply(_layers.get(&"building_models"), _selected_building_id, _hovered_building_id)


# Terra battuta: come i suoli, è una maschera del materiale del terreno (aggiornata sul posto), non un nodo.
# Solo ciò che è cambiato (2026-12-05, richiesta utente — picchi di ~100 ms: l'impronta contiene tutto l'elenco degli
# edifici, quindi ogni loro cambiamento rifaceva la maschera del sentiero, 92 pezzi pixel per pixel, e la cottura dei pesi):
# la maschera della terra battuta si rimette se i suoi byte sono diversi, quella del sentiero se cambiano i pezzi o i
# raccordi col guado, la cottura solo se una delle due è cambiata.
var _beaten_bytes := PackedByteArray()
var _path_strip_key: Array = []


func refresh_dirt_ground(snapshot: DirtGroundSnapshot3D, signature: Array) -> void:
	_layer_signatures[&"dirt_ground"] = signature
	var changed := false
	var beaten_image := DirtGround3D.build_image(snapshot)
	var beaten_bytes := beaten_image.get_data()
	if beaten_bytes != _beaten_bytes:
		_beaten_bytes = beaten_bytes
		TerrainMaterial3D.set_beaten(_terrain_material, beaten_image)
		changed = true
	var path_key: Array = [snapshot.path_positions, snapshot.path_masks, snapshot.ford_links]
	if path_key != _path_strip_key:
		_path_strip_key = path_key
		TerrainMaterial3D.set_path_strip(_terrain_material, PATH_STRIP.build_image(snapshot))
		changed = true
	if changed:
		TerrainWeightsBaker3D.request(self)


# Erba calpestata dei pascoli: maschera del materiale del terreno come la terra battuta, ma solo tinta (niente pesi cotti).
func refresh_trampled_grass(image: Image, signature: Array) -> void:
	_layer_signatures[&"trampled_grass"] = signature
	TerrainMaterial3D.set_trampled(_terrain_material, image)


# Sostituisce il nodo del livello (null = livello vuoto) e ne ricorda l'impronta.
func _set_layer(layer: StringName, node: Node3D, signature: Array) -> void:
	_layer_signatures[layer] = signature
	var old: Node3D = _layers.get(layer)
	if old != null:
		old.queue_free()
	_layers.erase(layer)
	if node != null:
		node.name = String(layer).capitalize()
		add_child(node)
		_layers[layer] = node


# Coperta della nebbia nera (2026-11-23, misura FPS): la stessa griglia del terreno con fog_cover.gdshader, che la tiene
# appena sopra il terreno solo dove la nebbia è nera piena (letta dalla stessa texture, a ogni fotogramma). Rifatta con il
# terreno (stessa forma); il materiale resta, con la nebbia già assegnata.
func _build_fog_cover() -> void:
	if _fog_cover_material == null:
		_fog_cover_material = ShaderMaterial.new()
		_fog_cover_material.shader = FOG_COVER_SHADER
		_fog_cover_material.set_shader_parameter("cell_origin", _base_global())
		_fog_cover_material.set_shader_parameter("cell_size", float(World.WIDTH))
		var fog: Variant = _terrain_material.get_shader_parameter("fog_mask")
		if fog != null:
			_fog_cover_material.set_shader_parameter("fog_mask", fog)
	if _fog_cover != null:
		_fog_cover.queue_free()
	_fog_cover = MeshInstance3D.new()
	_fog_cover.name = "FogCover"
	_fog_cover.mesh = _terrain.mesh
	_fog_cover.material_override = _fog_cover_material
	_fog_cover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Gli angoli spostati in su o in giù dallo shader escono dal riquadro della griglia: margine per non scartarla.
	_fog_cover.extra_cull_margin = 4.0
	add_child(_fog_cover)


func _base_global() -> Vector2:
	return Vector2(coords.x * World.WIDTH, coords.y * World.HEIGHT)


# Microcelle d'acqua a riempimento pieno: mare/lago dal micro-mondo e fiume. Il ruscello no: lo disegna lo shader del
# terreno (StreamMask3D).
func _collect_water_cells(source: Cell3DSource) -> Dictionary:
	var water := {}
	if source.world != null:
		for micro_cell in source.world.cells:
			if micro_cell.water_type == GameTypes.WaterType.SEA:
				water[Vector2i(micro_cell.x, micro_cell.y)] = WATER_SEA
			elif micro_cell.water_type == GameTypes.WaterType.LAKE:
				water[Vector2i(micro_cell.x, micro_cell.y)] = WATER_LAKE
	for pos in source.river_positions:
		water[pos] = WATER_RIVER
	return water


# Confronto di un pezzo d'impronta: per riferimento gli elenchi del gioco (Array, Dictionary, oggetti: lo stesso elenco =
# niente di cambiato, senza scorrerlo), per valore il resto (numeri, vettori, testi, Packed*Array).
static func _same_value(a: Variant, b: Variant) -> bool:
	if typeof(a) != typeof(b):
		return false
	match typeof(a):
		TYPE_ARRAY, TYPE_DICTIONARY, TYPE_OBJECT:
			return is_same(a, b)
	return a == b
