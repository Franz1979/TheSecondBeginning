class_name GameStateReader
extends RefCounted

# L'UNICO file della vista 3D che conosce GameScene: legge le celle accese e la camera 2D e li passa al 3D in forma
# semplice (Cell3DSource). Se GameScene cambia, si aggiusta solo questo file.
# Non scrive mai nello stato della simulazione; tocca solo la vista 2D (visibilità, camera).

# Passi con cui la terra battuta in cantiere cresce nel 3D (10 = ogni 10% di lavoro).
const DIRT_GROUND_STEPS := 10.0
# Terra battuta anche sotto ogni edificio finito (2026-11-19, prova dell'utente, come nel 2D): le sue microcelle entrano
# nella maschera della terra battuta. false = com'era prima (terra nuda della cella vuota). Mai sotto i campi.
const BEATEN_UNDER_BUILDINGS := true
# Macerie (2026-11-23, richiesta utente): appoggiate sul terreno della cella com'è, senza la terra battuta degli edifici.
# Sbarramento sul ruscello (2026-12-13): sull'acqua niente terra battuta.
const NO_BEATEN_UNDER_TYPES := ["field", "hay_meadow", "dirt_ground", "rubble", "stream_barrier"]
# Edifici con la terra battuta un po' più scura sotto (2026-11-19, richiesta utente: il deposito non deve sembrare un
# cantiere). Vuoto = tutti uguali; quanto più scura: beaten_dark_amount in terrain.gdshader. Tolto il deposito il 2026-11-21
# (richiesta utente): col modello dei bastoni sul contorno il fondo torna chiaro come sotto la tenda di rami.
const DARKER_BEATEN_TYPES := []

var _game: Node2D
# Etichette 2D in spazio schermo nascoste mentre il 3D è acceso (work_areas), rimesse da set_2d_visible(true).
var _hidden_screen_labels: Array = []
# Sagoma 2D di ogni renderer degli animali (id del renderer -> {"length", "color"}), letta una volta (animals).
var _animal_shapes: Dictionary = {}
# Lista dei visibili rifatta a turni (animals, _visible_animals): per ogni renderer (id dell'istanza) ->
# {"shown": Array degli individui visibili, "building": id -> individuo della lista in costruzione, "seen": fotogramma}.
const ANIMAL_VISIBILITY_TURNS := 6
var _animal_lists: Dictionary = {}
var _animal_turn := 0
# Animali tenuti nei recinti che girano (2026-11-28, _walking_kept_animals): il loro giro, l'ultimo istante letto e
# l'aspetto per specie.
var _kept_wander := KeptAnimalWander3D.new()
var _kept_wander_usec := 0
var _kept_looks: Dictionary = {}
# Un collo più lontano di così (microcelle) dal capo della corda non è il suo (un fotogramma di ritardo tra 2D e lettura).
const ROPE_MATCH_DISTANCE := 0.5
# Id delle prede dell'imbuto nel passo del 3D: lontani da quelli dei selvatici (positivi) e dei tenuti (-1 - id).
const FUNNEL_PREY_ID_BASE := -1000000000
const FUNNEL_PREY_ID_STRIDE := 64
# Id dei membri dei gruppi di visitatori nel passo del 3D delle persone (_visitor_members): lontani da quelli degli abitanti
# (positivi). Un posto ogni VISITOR_ID_STRIDE per gruppo.
const VISITOR_ID_BASE := -2000000000
const VISITOR_ID_STRIDE := 32
# DEBUG (2026-12-02, richiesta utente: da ferma la banda quasi non si vede): aura rossa sopra tutta la banda (People3D,
# PeopleSnapshot3D.aura_*), attorno ai membri visibili, AURA_MARGIN oltre il più lontano dal centro. Da spegnere (false)
# quando non serve più. show_band_aura: acceso/spento dal pulsante 🔴 della barra di debug (GameScene, "toggle_band_aura").
const DEBUG_MARK_BAND := true
static var show_band_aura: bool = true
const AURA_MARGIN := 0.4


# Braci del focolare (2026-11-21, richiesta utente), solo vista: dopo una cottura le braci restano accese per
# HEARTH_EMBERS_AFTER_COOKING_DAYS (un giorno di gioco) anche se la ricetta ha bruciato tutto il combustibile, invece di
# passare subito a spento. Con combustibile in deposito restano sempre braci (si capisce che lì c'è legna). Il
# combustibile e la simulazione non cambiano. Ultimo momento acceso per id dell'edificio (giorni assoluti + frazione),
# solo mentre la cella è accesa e non salvato: dopo un caricamento un focolare senza combustibile riparte spento.
const HEARTH_EMBERS_AFTER_COOKING_DAYS := 1.0
var _hearth_last_burning: Dictionary = {}


func _init(game: Node2D) -> void:
	_game = game


# Momento di gioco in giorni (assoluti più la frazione del giorno in corso), come GameScene._job_board_now.
func _game_time_days() -> float:
	var game_data: GameData = GameSettings.active_game_data
	if game_data == null:
		return 0.0
	var clock: GameClockController = _game.get("clock")
	return float(game_data.get_absolute_day()) + (clock.get_day_progress() if clock != null else 0.0)


# Coordinate delle macrocelle accese adesso.
func live_cell_coords() -> Array:
	var live: Dictionary = _game.get("live_cells")
	return live.keys()


# Angolo della macrocella in microcelle rispetto al centro corrente (stesso posto del suo container 2D).
func cell_origin(coords: Vector2i) -> Vector2:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.container == null:
		return Vector2.ZERO
	return cell.container.position / float(MicroCellRenderer.CELL_SIZE)


# Nebbia della cella (2026-11-21): la STESSA texture del 2D (FogOfWarRenderer.get_fog_texture, un pixel per microcella,
# alfa = velo), nessuna copia. Col 2D nascosto il suo _draw() non gira: update_fog_texture fa lo stesso lavoro (solo il
# disegno della nebbia, non lo stato del gioco). null se la cella non ha nebbia.
func fog_texture(coords: Vector2i) -> Texture2D:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.fog_of_war_renderer == null:
		return null
	cell.fog_of_war_renderer.update_fog_texture()
	return cell.fog_of_war_renderer.get_fog_texture()


# Persone visibili, dalle stesse HumanIndividualView del 2D (una per persona nelle celle accese): grandezza per età e
# sesso, fase del passo e colori (pelle, vestito, capelli, grigi da anziani, copricapo) come li calcola il 2D.
# Riempie `snapshot` (riusato a ogni fotogramma).
func people(snapshot: PeopleSnapshot3D) -> void:
	snapshot.clear()
	var live: Dictionary = _game.get("live_cells")
	var views: Dictionary = _game.get("human_individual_views")
	for value in views.values():
		if not is_instance_valid(value):
			continue
		var view := value as HumanIndividualView
		if view == null or not view.visible or view.individual == null:
			continue
		var individual := view.individual
		var cell: LiveMacroCell = live.get(individual.home_macro_coords)
		if cell == null or cell.container == null:
			continue
		var band := view._current_age_band
		var hair: Color = HumanIndividualView.HAIR_COLOR_BY_TRAIT.get(individual.hair_color,
			HumanIndividualView.HAIR_COLOR_BY_TRAIT[HumanTypes.HairColor.BROWN])
		if band == HumanTypes.AgeBand.OLD:
			hair = HumanIndividualView.GRAY_HAIR_COLOR
		var origin := cell.container.position / float(MicroCellRenderer.CELL_SIZE)
		snapshot.ids.append(individual.id)
		snapshot.positions.append(origin + individual.position)
		snapshot.grounds.append(Vector2(individual.home_macro_coords) * float(World.WIDTH) + individual.position)
		snapshot.facings.append(individual.facing_direction)
		snapshot.sizes.append(absf(view.scale.x) / HumanIndividualView.BASE_DRAW_SCALE)
		snapshot.walk_phases.append(view.walk_phase)
		snapshot.body_colors.append(HumanIndividualView.body_draw_color(individual, band))
		snapshot.hair_colors.append(hair)
		snapshot.cap_colors.append(HumanIndividualView.head_cap_color(individual, band))
		snapshot.females.append(1 if individual.sex == HumanTypes.Sex.FEMALE else 0)
		snapshot.pregnant.append(1 if individual.is_pregnant else 0)
		snapshot.selected.append(1 if individual.is_selected else 0)
		var towing := 0
		if individual.is_towing():
			towing = 2 if not individual.carried_resources.is_empty() or individual.carried_body_id >= 0 else 1
		snapshot.towing.append(towing)
		snapshot.weapons.append("")
	_visitor_members(snapshot, live)
	_dead_bodies(snapshot, live)


# Gruppi di visitatori in cammino o in attesa (2026-11-28, richiesta utente: la famiglia che arriva non si vedeva in 3D),
# dalle stesse VisitorPartyView del 2D: posizione nella formazione, grandezza, colori e fase del passo come le calcola il
# 2D. Stessi pupazzi delle persone, mai gravidi né selezionati; mercanti e schiavi della carovana col travois carico
# (2026-11-29, VisitorPartyView.has_travois). Id negativi per il passo del 3D.
func _visitor_members(snapshot: PeopleSnapshot3D, live: Dictionary) -> void:
	var views: Dictionary = _game.get("_visitor_party_views")
	for value in views.values():
		if not is_instance_valid(value):
			continue
		var view := value as VisitorPartyView
		if view == null or view.party == null:
			continue
		var party := view.party
		var cell: LiveMacroCell = live.get(party.macro_coords)
		if cell == null or cell.container == null:
			continue
		var origin := cell.container.position / float(MicroCellRenderer.CELL_SIZE)
		var aura := party.party_type == VisitorTypes.PartyType.BAND and DEBUG_MARK_BAND and show_band_aura
		var aura_points := PackedVector2Array()
		for i in range(party.members.size()):
			var member: Dictionary = party.members[i]
			var position := VisitorService.get_member_position(party, i)
			# Nel nero della nebbia (mai visto) non si disegna (2026-12-02, richiesta utente), come i sassi: anche fuori dalla
			# macrocella all'ingresso (get_fog_alpha = 1).
			if _is_under_black_fog(cell, Vector2i(position.floor())):
				continue
			snapshot.ids.append(VISITOR_ID_BASE - party.id * VISITOR_ID_STRIDE - i)
			snapshot.positions.append(origin + position)
			snapshot.grounds.append(Vector2(party.macro_coords) * float(World.WIDTH) + position)
			snapshot.facings.append(VisitorService.get_member_facing(party, i))
			var member_scale: float = view._member_scales[i] if i < view._member_scales.size() else HumanIndividualView.BASE_DRAW_SCALE
			snapshot.sizes.append(member_scale / HumanIndividualView.BASE_DRAW_SCALE)
			snapshot.walk_phases.append(view.walk_phase)
			snapshot.body_colors.append(view._member_body_colors[i] if i < view._member_body_colors.size() else HumanIndividualView.SKIN_COLOR)
			snapshot.hair_colors.append(HumanIndividualView.HAIR_COLOR_BY_TRAIT.get(member.get("hair_color", HumanTypes.HairColor.BROWN),
				HumanIndividualView.HAIR_COLOR_BY_TRAIT[HumanTypes.HairColor.BROWN]))
			snapshot.cap_colors.append(view._member_cap_colors[i] if i < view._member_cap_colors.size() else Color(0, 0, 0, 0))
			snapshot.females.append(1 if member.get("sex", HumanTypes.Sex.MALE) == HumanTypes.Sex.FEMALE else 0)
			snapshot.pregnant.append(0)
			snapshot.selected.append(0)
			snapshot.towing.append(2 if VisitorPartyView.has_travois(member) else 0)
			snapshot.weapons.append(String(member.get("weapon", "")))
			if aura:
				aura_points.append(position)
			# Rapito al seguito (2026-12-06, BandRaidService.try_kidnap): id dopo quelli dei membri (BandVisitEvent.BAND_MAX_SIZE).
			var captive: Dictionary = member.get("captive", {})
			# Rapito nello stato "rapito" (2026-12-07): è un abitante, lo disegna la vista delle persone.
			if not captive.is_empty() and int(captive.get("individual_id", -1)) == -1:
				var captive_position := BandRaidService.captive_position(party, i)
				snapshot.ids.append(VISITOR_ID_BASE - party.id * VISITOR_ID_STRIDE - BandVisitEvent.BAND_MAX_SIZE - i)
				snapshot.positions.append(origin + captive_position)
				snapshot.grounds.append(Vector2(party.macro_coords) * float(World.WIDTH) + captive_position)
				snapshot.facings.append(VisitorService.get_member_facing(party, i))
				snapshot.sizes.append(view._resolve_member_scale(captive) / HumanIndividualView.BASE_DRAW_SCALE)
				snapshot.walk_phases.append(view.walk_phase)
				snapshot.body_colors.append(VisitorPartyView.captive_body_color(captive))
				snapshot.hair_colors.append(HumanIndividualView.HAIR_COLOR_BY_TRAIT.get(captive.get("hair_color", HumanTypes.HairColor.BROWN),
					HumanIndividualView.HAIR_COLOR_BY_TRAIT[HumanTypes.HairColor.BROWN]))
				snapshot.cap_colors.append(Color(0, 0, 0, 0))
				snapshot.females.append(1 if int(captive.get("sex", 0)) == int(HumanTypes.Sex.FEMALE) else 0)
				snapshot.pregnant.append(0)
				snapshot.selected.append(0)
				snapshot.towing.append(0)
				snapshot.weapons.append("")
		if not aura_points.is_empty():
			var center := Vector2.ZERO
			for point in aura_points:
				center += point
			center /= float(aura_points.size())
			var radius := 0.0
			for point in aura_points:
				radius = maxf(radius, point.distance_to(center))
			snapshot.aura_positions.append(origin + center)
			snapshot.aura_grounds.append(Vector2(party.macro_coords) * float(World.WIDTH) + center)
			snapshot.aura_radii.append(radius + AURA_MARGIN)


# Armi scagliate a terra in attesa di recupero (2026-11-21): i DroppedWeaponMarker del 2D (GameScene.
# _dropped_weapon_markers, cacciatore -> segnaposto), figli del contenitore della cella del punto di caduta.
func weapon_drops(snapshot: WeaponDropsSnapshot3D) -> void:
	snapshot.clear()
	var markers: Dictionary = _game.get("_dropped_weapon_markers")
	if markers == null or markers.is_empty():
		return
	var live: Dictionary = _game.get("live_cells")
	for hunter_id in markers:
		var marker := markers[hunter_id] as DroppedWeaponMarker
		if marker == null or not is_instance_valid(marker):
			continue
		var container := marker.get_parent() as Node2D
		if container == null:
			continue
		for coords in live:
			var cell: LiveMacroCell = live[coords]
			if cell == null or cell.container != container:
				continue
			var local := marker.position / float(MicroCellRenderer.CELL_SIZE)
			snapshot.weapons.append(marker.weapon_name)
			snapshot.positions.append(container.position / float(MicroCellRenderer.CELL_SIZE) + local)
			snapshot.grounds.append(Vector2(coords) * float(World.WIDTH) + local)
			snapshot.rotations.append(marker.rotation)
			snapshot.seeds.append(int(hunter_id))
			break


# Bandierina del raduno (2026-12-13, RallyService): {} se non c'è raduno del villaggio del giocatore o la sua macrocella
# non è accesa; altrimenti "position" (microcelle nella vista, come cell_origin) e "ground" (microcelle assolute).
func rally_flag() -> Dictionary:
	var village := RallyService.player_village()
	if not RallyService.is_active(village):
		return {}
	var macro := RallyService.macro_of(village)
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(macro)
	if cell == null or cell.container == null:
		return {}
	var point := RallyService.point_of(village)
	return {"position": cell_origin(macro) + point, "ground": Vector2(macro) * float(World.WIDTH) + point}


# Morti a terra (2026-11-21): le DeadBodyView del 2D (GameScene.dead_body_views), figlie del contenitore di una cella
# accesa; anche quelle trascinate verso la sepoltura (la posizione la muove il 2D). Colori e grandezza come le disegna
# il 2D; la testa sta dalla parte -X locale della figurina (SUPINE_HEAD_AXIS_OFFSET < 0), ruotata con `rotation`.
func _dead_bodies(snapshot: PeopleSnapshot3D, live: Dictionary) -> void:
	var views: Dictionary = _game.get("dead_body_views")
	if views == null or views.is_empty():
		return
	var coords_of: Dictionary = {} # contenitore della cella -> coordinate
	for coords in live:
		var cell: LiveMacroCell = live[coords]
		if cell != null and cell.container != null:
			coords_of[cell.container] = coords
	for value in views.values():
		if not is_instance_valid(value):
			continue
		var view := value as DeadBodyView
		if view == null or not view.visible or not coords_of.has(view.get_parent()):
			continue
		var coords: Vector2i = coords_of[view.get_parent()]
		var container := view.get_parent() as Node2D
		var local := view.position / float(MicroCellRenderer.CELL_SIZE)
		var body_color: Color = view._body_color
		if body_color.a <= 0.0:
			body_color = HumanIndividualView.CLOTHING_COLOR_BY_TRAIT.get(view._clothing_color,
				HumanIndividualView.CLOTHING_COLOR_BY_TRAIT[HumanTypes.ClothingColor.TAN])
		snapshot.dead_positions.append(container.position / float(MicroCellRenderer.CELL_SIZE) + local)
		snapshot.dead_grounds.append(Vector2(coords) * float(World.WIDTH) + local)
		snapshot.dead_heads.append(-Vector2.from_angle(view.rotation))
		snapshot.dead_sizes.append(absf(view.scale.x) / HumanIndividualView.BASE_DRAW_SCALE)
		snapshot.dead_body_colors.append(body_color)
		snapshot.dead_hair_colors.append(HumanIndividualView.HAIR_COLOR_BY_TRAIT.get(view._hair_color,
			HumanIndividualView.HAIR_COLOR_BY_TRAIT[HumanTypes.HairColor.BROWN]))
		snapshot.dead_females.append(1 if view._sex == HumanTypes.Sex.FEMALE else 0)
		snapshot.dead_selected.append(1 if view.is_selected else 0)


# Animali visibili: tutti i renderer della fauna stanno nelle celle accese (selvatici per specie, visite degli animali
# seguiti, domestici, condotti con la cavezza), quindi si leggono tutti da lì, con lo stesso test del disegno 2D (nebbia,
# pulsante "animali"). Lunghezza e colore dalla sagoma 2D della specie (i domestici col loro colore e la loro taglia), per
# età come nel 2D. Riempie `snapshot` (riusato a ogni fotogramma).
func animals(snapshot: AnimalsSnapshot3D) -> void:
	snapshot.clear()
	_animal_turn += 1
	var live: Dictionary = _game.get("live_cells")
	for coords in live:
		var cell: LiveMacroCell = live[coords]
		if cell == null or cell.container == null:
			continue
		var origin := cell.container.position / float(MicroCellRenderer.CELL_SIZE)
		var ground := Vector2(coords) * float(World.WIDTH)
		for child in cell.container.get_children():
			var renderer := child as AnimalGroupRenderer
			if renderer == null or not renderer.are_animals_shown():
				continue
			var shape := _animal_shape(renderer)
			if shape.is_empty():
				continue
			var ages: Array = renderer.size_multiplier_by_age
			var ropes := _visible_ropes(renderer)
			for value in _visible_animals(renderer):
				var individual := value as AnimalVisualGroup
				if not ropes.is_empty():
					_match_rope(ropes, individual, snapshot.size())
				var age_scale := 1.0
				if individual.age_band >= 0 and individual.age_band < ages.size():
					age_scale = float(ages[individual.age_band])
				var position := renderer.position / float(MicroCellRenderer.CELL_SIZE) + individual.position
				snapshot.ids.append(individual.id)
				snapshot.species.append(renderer.species_name)
				# Specie domestica segnata dal gioco sul renderer dei domestici (GameScene, 2026-11-28); sennò la selvatica.
				snapshot.models.append(String(renderer.get_meta(&"domestic_species", renderer.species_name)))
				snapshot.positions.append(origin + position)
				snapshot.grounds.append(ground + position)
				snapshot.facings.append(individual.direction)
				snapshot.lengths.append(float(shape["length"]) * age_scale)
				snapshot.colors.append(shape["color"])
				snapshot.selected.append(1 if renderer._selected_individual_id == individual.id else 0)
			for rope in ropes:
				if int(rope["animal"]) < 0:
					continue
				var hand := renderer.position / float(MicroCellRenderer.CELL_SIZE) + (rope["hand"] as Vector2)
				snapshot.leash_animals.append(int(rope["animal"]))
				snapshot.leash_hands.append(origin + hand)
				snapshot.leash_grounds.append(ground + hand)
				snapshot.leash_tied.append(1 if rope["tied"] else 0)
	_walking_kept_animals(snapshot, live)


# Corde della cavezza (2026-11-28): quelle che il 2D disegna, figlie del renderer del corpo condotto
# (LedAnimalBodyService.RopeDrawer). Voci {"hand": mano o paletto in microcelle del renderer, "neck": collo, "tied",
# "animal": indice nello snapshot del corpo col collo più vicino (-1 = nessuno), "distance"}. Di solito nessuna: [].
static func _visible_ropes(renderer: AnimalGroupRenderer) -> Array:
	var ropes: Array = []
	if renderer.get_child_count() == 0:
		return ropes
	for child in renderer.get_children():
		var rope := child as LedAnimalBodyService.RopeDrawer
		if rope == null or not rope.visible:
			continue
		ropes.append({"hand": rope.hand_point / float(MicroCellRenderer.CELL_SIZE),
				"neck": rope.neck_point / float(MicroCellRenderer.CELL_SIZE), "tied": rope.tied, "animal": -1,
				"distance": ROPE_MATCH_DISTANCE})
	return ropes


# La corda va all'animale il cui collo (come lo calcola LedAnimalBodyService) è più vicino al capo della corda.
static func _match_rope(ropes: Array, individual: AnimalVisualGroup, index: int) -> void:
	var direction := individual.direction.normalized() if individual.direction.length_squared() > 0.000001 else Vector2.ZERO
	var neck := individual.position + direction * LedAnimalBodyService.NECK_OFFSET
	for rope in ropes:
		var distance := neck.distance_to(rope["neck"] as Vector2)
		if distance < float(rope["distance"]):
			rope["distance"] = distance
			rope["animal"] = index


# Animali tenuti in recinto, stalla, conigliera e pollaio finiti (2026-11-28, passo 2): nel gioco non hanno corpo, il 3D li
# fa girare dentro lo steccato (KeptAnimalWander3D), contati davvero. Punto e direzione in metri del modello Blender, portati
# nel mondo come il modello dell'edificio (BuildingModels3D.build: centro, porta, MODEL_SCALE). Lunghezza e colore come i
# domestici liberi (DomesticAnimalBodyService.build_renderer_config: sagoma della selvatica × body_size_scale, per età).
# Id negativi (-1 - id), per non confondersi coi selvatici nel passo (WalkSteps3D).
# Anche le prede vive dell'imbuto di caccia (2026-11-28): nel 2D un puntino per bestia nel recinto tondo in fondo, qui la
# bestia che gira nel recinto (KeptAnimalWander3D.FUNNEL_AREA); le morte (oltre i giorni senza cibo) non si mostrano.
func _walking_kept_animals(snapshot: AnimalsSnapshot3D, live: Dictionary) -> void:
	var now := Time.get_ticks_usec()
	var real_delta := clampf((now - _kept_wander_usec) / 1000000.0, 0.0, 0.1) if _kept_wander_usec > 0 else 0.0
	_kept_wander_usec = now
	var clock: GameClockController = _game.get("clock")
	var dt := real_delta
	if clock != null:
		dt = clock.get_game_day_delta(real_delta) * float(GameClockController.SECONDS_PER_DAY_BY_SPEED[GameClockController.Speed.X1])
	var game_data: GameData = GameSettings.active_game_data
	if game_data == null:
		return
	var animals_by_building := {}
	for animal in game_data.domestic_animals:
		if animal.building_id < 0:
			continue
		if not animals_by_building.has(animal.building_id):
			animals_by_building[animal.building_id] = []
		(animals_by_building[animal.building_id] as Array).append(animal)
	var day := game_data.get_absolute_day()
	_kept_wander.begin()
	for coords in live:
		var cell: LiveMacroCell = live[coords]
		if cell == null or cell.container == null or cell.renderer == null:
			continue
		var origin := cell.container.position / float(MicroCellRenderer.CELL_SIZE)
		var ground := Vector2(coords) * float(World.WIDTH)
		if animals_by_building.is_empty():
			break
		for entry in cell.renderer.buildings:
			var type_name := String(entry.get("building_type_name", ""))
			var building_id := int(entry.get("id", -1))
			if not KeptAnimalWander3D.has_area(type_name) or not entry.get("is_complete", true) \
					or not animals_by_building.has(building_id):
				continue
			var center := MicroCellRenderer._building_entry_center(entry) / float(MicroCellRenderer.CELL_SIZE)
			var door := _model_door(entry, cell)
			var basis := Basis.looking_at(Vector3(door.x, 0.0, door.y), Vector3.UP)
			for value in animals_by_building[building_id]:
				var animal := value as DomesticAnimal
				var look := _kept_animal_look(animal.species)
				if look.is_empty():
					continue
				var wild_rules: AnimalRules = look["wild_rules"]
				var band := int(animal.get_age_band(day, wild_rules)) if wild_rules != null else int(GameTypes.AgeBand.ADULT)
				var length: float = float(look["length"]) * _kept_age_scale(look, band)
				var walk := _kept_wander.step(animal.id, building_id, type_name, _model_length(look, length), dt)
				var offset := basis * Vector3(walk.x, 0.0, -walk.y) * BuildingModels3D.MODEL_SCALE
				var facing := basis * Vector3(walk.z, 0.0, -walk.w)
				_append_kept(snapshot, -1 - animal.id, look, center + Vector2(offset.x, offset.z), origin, ground,
					Vector2(facing.x, facing.z), length)
	_kept_wander.end()


# Prede vive negli imbuti di caccia delle celle accese: girano nel recinto tondo sulla microcella della trappola. Il recinto
# è tondo, quindi il verso dell'imbuto non conta: i metri del modello vanno dritti in microcelle (× MODEL_SCALE).
func _walking_funnel_prey(snapshot: AnimalsSnapshot3D, game_data: GameData, live: Dictionary, dt: float) -> void:
	for trap in game_data.placed_traps:
		if trap.catch_species.is_empty():
			continue
		var cell: LiveMacroCell = live.get(trap.macro_coords)
		if cell == null or cell.container == null:
			continue
		var rules := TrapService.get_rules(trap.trap_name)
		if rules == null or rules.trap_quarry != TrapService.QUARRY_LIVE_BIG_GAME:
			continue
		var origin := cell.container.position / float(MicroCellRenderer.CELL_SIZE)
		var ground := Vector2(trap.macro_coords) * float(World.WIDTH)
		var center := Vector2(trap.lot) + Vector2(0.5, 0.5)
		for i in range(mini(trap.catch_species.size(), trap.get_caught())):
			if not trap.is_catch_alive(i):
				continue
			var look := _kept_animal_look(trap.catch_species[i])
			if look.is_empty():
				continue
			var band := trap.catch_ages[i] if i < trap.catch_ages.size() else int(GameTypes.AgeBand.ADULT)
			var length: float = float(look["length"]) * _kept_age_scale(look, band)
			var id := FUNNEL_PREY_ID_BASE - trap.id * FUNNEL_PREY_ID_STRIDE - i
			var walk := _kept_wander.step(id, trap.id, KeptAnimalWander3D.FUNNEL_AREA, _model_length(look, length), dt)
			_append_kept(snapshot, id, look, center + Vector2(walk.x, walk.y) * BuildingModels3D.MODEL_SCALE, origin, ground,
				Vector2(walk.z, walk.w), length)


# Lunghezza in metri del modello come la disegna Animals3D (microcelle × 10, SIZE_3D, LARGE_SIZE_3D).
static func _model_length(look: Dictionary, length: float) -> float:
	var model_length := length * 10.0 * Animals3D.SIZE_3D
	if not String(look["wild"]) in Animals3D.FULL_SIZE_SPECIES:
		model_length *= Animals3D.LARGE_SIZE_3D
	return model_length


# Un animale tenuto (o preda dell'imbuto) nello snapshot: `position` in microcelle locali della cella.
static func _append_kept(snapshot: AnimalsSnapshot3D, id: int, look: Dictionary, position: Vector2, origin: Vector2,
		ground: Vector2, facing: Vector2, length: float) -> void:
	snapshot.ids.append(id)
	snapshot.species.append(String(look["wild"]))
	snapshot.models.append(String(look["model"]))
	snapshot.positions.append(origin + position)
	snapshot.grounds.append(ground + position)
	snapshot.facings.append(facing)
	snapshot.lengths.append(length)
	snapshot.colors.append(look["color"])
	snapshot.selected.append(0)


# Aspetto di una specie tenuta (domestica o selvatica): {"wild": specie selvatica (forma), "model": specie del modello (la
# domestica se c'è), "length": lunghezza in microcelle da adulto, "color", "wild_rules"}; {} se la specie non ha una sagoma.
# Tenuto da parte per specie (_kept_looks).
func _kept_animal_look(species: String) -> Dictionary:
	var base: Dictionary = _kept_looks.get(species, {})
	if base.is_empty():
		var rules := DomesticAnimalCalculator.get_rules(species)
		var wild := species
		if rules != null and rules.wild_species_name != "":
			wild = rules.wild_species_name
		var mesh := AnimalGroupRenderer.build_domestic_mesh(wild, rules.body_color) if rules != null \
				else AnimalGroupRenderer.build_species_mesh(wild)
		if mesh == null or mesh.get_surface_count() == 0:
			_kept_looks[species] = {"none": true}
			return {}
		var colors: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		var color: Color = colors[0] if not colors.is_empty() else Color.GRAY
		color.a = 1.0
		base = {"wild": wild, "model": species, "color": color,
				"length": mesh.get_aabb().size.x / float(MicroCellRenderer.CELL_SIZE) * (rules.body_size_scale if rules != null else 1.0),
				"wild_rules": AnimalCalculator.get_animal_rules(wild)}
		_kept_looks[species] = base
	if base.has("none"):
		return {}
	return base


# Grandezza per fascia d'età (size_multiplier_by_age della selvatica, come nel 2D).
static func _kept_age_scale(look: Dictionary, band: int) -> float:
	var wild_rules: AnimalRules = look["wild_rules"]
	if wild_rules == null:
		return 1.0
	var ages: Array = wild_rules.size_multiplier_by_age
	return float(ages[band]) if band >= 0 and band < ages.size() else 1.0


# Lista dei visibili rifatta a turni (2026-11-21, misura [3D TIME]: scorrere a ogni fotogramma tutti gli animali della
# cella, ~580, costava 1-2 ms anche con la nebbia a turni, per vederne 12-37). A ogni fotogramma si controlla solo un
# sesto degli individui di ogni renderer (uno ogni ANIMAL_VISIBILITY_TURNS, a partire dal turno) e si mettono da parte i
# visibili; finito il giro la lista nuova prende il posto di quella mostrata. Gli individui sono gli oggetti del 2D,
# quindi le posizioni restano di ogni fotogramma; solo comparire/sparire (nebbia, nascite, morti) arriva fino a
# ANIMAL_VISIBILITY_TURNS fotogrammi dopo. Un renderer nuovo si controlla tutto subito.
func _visible_animals(renderer: AnimalGroupRenderer) -> Array:
	var key := renderer.get_instance_id()
	var individuals: Array = renderer.get_individuals()
	var entry: Dictionary = _animal_lists.get(key, {})
	if entry.is_empty():
		var shown: Array = []
		for value in individuals:
			if renderer.is_individual_visible(value as AnimalVisualGroup):
				shown.append(value)
		entry = {"shown": shown, "building": {}, "seen": _animal_turn}
		_animal_lists[key] = entry
		_forget_old_animal_lists()
		return shown
	entry["seen"] = _animal_turn
	var phase := _animal_turn % ANIMAL_VISIBILITY_TURNS
	var building: Dictionary = entry["building"]
	for i in range(phase, individuals.size(), ANIMAL_VISIBILITY_TURNS):
		var individual := individuals[i] as AnimalVisualGroup
		if renderer.is_individual_visible(individual):
			building[individual.id] = individual
	if phase == ANIMAL_VISIBILITY_TURNS - 1:
		entry["shown"] = building.values()
		entry["building"] = {}
	return entry["shown"]


# Toglie le liste dei renderer non più letti da un po' (celle spente, specie sparite).
func _forget_old_animal_lists() -> void:
	for key in _animal_lists.keys():
		if _animal_turn - int(_animal_lists[key]["seen"]) > ANIMAL_VISIBILITY_TURNS * 10:
			_animal_lists.erase(key)


# Lunghezza (microcelle) e colore della sagoma 2D di un renderer, letti una volta dalla sua mesh e tenuti da parte.
func _animal_shape(renderer: AnimalGroupRenderer) -> Dictionary:
	var id := renderer.get_instance_id()
	if _animal_shapes.has(id):
		return _animal_shapes[id]
	var shape := {}
	var multimesh: MultiMesh = renderer._multimesh
	if multimesh != null and multimesh.mesh != null and multimesh.mesh.get_surface_count() > 0:
		var colors: PackedColorArray = multimesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		var color: Color = colors[0] if not colors.is_empty() else Color.GRAY
		color.a = 1.0
		shape = {"length": multimesh.mesh.get_aabb().size.x / float(MicroCellRenderer.CELL_SIZE), "color": color}
	_animal_shapes[id] = shape
	return shape


# Icone e animazioni del 2D sulla mappa (2026-11-20, richiesta utente: "paro paro quelle del 2D"): lampadina dell'idea,
# icone dei comandi (costruisci, raccogli, caccia, produci...), riti, funerale, fumetto della chiacchiera, icone che salgono
# dagli edifici. Nel 2D nascono tutte come figlie della cella con z_index 2 (il segno comune di GameScene); in più, sopra
# ogni persona, l'icona di salute (malattia, ferita) e l'icona passeggera (sorso). Le si rilegge così come sono (posizione,
# trasparenza, scala animate dai tween del 2D): una voce per icona visibile, in `out` (riusato).
# Voce: {"source": CanvasItem, "origin": origine 3D della cella (x, z), "ground": origine della cella in microcelle
# assolute, "local": posizione attuale nella cella (pixel 2D), "anchor": punto della cella a cui sta attaccata (pixel 2D;
# Vector2.INF = dov'era quando è comparsa), "scale": scala nella cella, "person_size": grandezza della persona (0 = no)}.
func overhead_icons(out: Array) -> void:
	out.clear()
	var live: Dictionary = _game.get("live_cells")
	for coords in live:
		var cell: LiveMacroCell = live[coords]
		if cell == null or cell.container == null:
			continue
		var origin := cell.container.position / float(MicroCellRenderer.CELL_SIZE)
		var ground := Vector2(coords) * float(World.WIDTH)
		for child in cell.container.get_children():
			if child is HumanIndividualView:
				var view := child as HumanIndividualView
				if not view.visible:
					continue
				var size := absf(view.scale.x) / HumanIndividualView.BASE_DRAW_SCALE
				for icon in view.get_children():
					var item := icon as Node2D
					if item == null or not item.visible or not (item is HealthConditionIcon or item.z_index == 2):
						continue
					out.append({"source": item, "origin": origin, "ground": ground, "local": view.transform * item.position,
						"anchor": view.position, "scale": (item.scale * view.scale).abs(), "person_size": size})
			elif child is CanvasItem and (child as CanvasItem).z_index == 2 and not (child is FogOfWarRenderer):
				var item := child as CanvasItem
				if not item.visible:
					continue
				var local: Vector2 = item.get("position")
				var item_scale: Vector2 = item.get("scale")
				out.append({"source": item, "origin": origin, "ground": ground, "local": local, "anchor": Vector2.INF,
					"scale": item_scale, "person_size": 0.0})


func cell_source(coords: Vector2i) -> Cell3DSource:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null:
		return null
	var source := Cell3DSource.new()
	source.coords = coords
	source.origin = cell_origin(coords)
	source.world = cell.world
	source.water_type = cell.macro_cell.water_type if cell.macro_cell != null else GameTypes.WaterType.NONE
	source.river_positions = cell.river_positions
	source.stream_positions = cell.stream_positions
	if cell.macro_state != null:
		source.clay_positions = cell.macro_state.clay_positions
	var macro_world: World = _game.get("macro_world")
	if macro_world != null and cell.macro_cell != null:
		source.stream_layout = StreamMicrocellService.get_layout(macro_world, cell.macro_cell)
	return source


# Stagione della cella, come la usa il 2D (MicroCellRenderer.current_season).
func season(coords: Vector2i) -> GameTypes.Season:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return GameTypes.Season.SUMMER
	return cell.renderer.current_season


# "Impronta" del giacimento d'argilla: cambia quando una microcella si esaurisce ed esce da clay_positions.
func clay_deposit_signature(coords: Vector2i) -> Array:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.macro_state == null:
		return [0]
	return [cell.macro_state.clay_positions.size()]


# Rocce e sassi della cella, come li disegna il 2D (MicroCellRenderer: posizioni, esaurite, disponibilità dei sassi).
func stone_snapshot(coords: Vector2i) -> StoneSnapshot3D:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	var snapshot := StoneSnapshot3D.new()
	if cell == null or cell.renderer == null:
		return snapshot
	var renderer := cell.renderer
	for pos in renderer.stone_positions:
		var center := renderer.get_stone_screen_position(pos) / float(MicroCellRenderer.CELL_SIZE)
		snapshot.all_centers[pos] = center
		if not renderer.depleted_stone_positions.has(pos) and not _is_under_black_fog(cell, pos):
			snapshot.rock_centers[pos] = center
	snapshot.pebble_quantities = renderer.pebble_availability.duplicate()
	snapshot.painted = _painted_rocks(cell, snapshot.rock_centers)
	return snapshot


# Rocce dipinte della cella (2026-12-13): dal registro delle rocce dell'affioramento (MacroCellState.outcrop_rocks, vuoto
# quasi ovunque: allora non costa niente), fase del cantiere o finita e pittura che sbiadisce con l'Integrità.
func _painted_rocks(cell: LiveMacroCell, visible_rocks: Dictionary) -> Dictionary:
	var painted := {}
	if cell.macro_state == null or cell.macro_state.outcrop_rocks.is_empty():
		return painted
	var wanted := {}
	for building_id in cell.macro_state.outcrop_rocks.values():
		wanted[building_id] = true
	var by_id := {}
	var macro_world: World = _game.get("macro_world")
	if macro_world != null:
		for building in macro_world.buildings:
			if wanted.has(building.id):
				by_id[building.id] = building
	for rock in cell.macro_state.outcrop_rocks:
		if not visible_rocks.has(rock):
			continue
		var building: Building = by_id.get(cell.macro_state.outcrop_rocks[rock])
		if building == null or building.is_demolished:
			continue
		painted[rock] = [1 if building.is_complete else 0, PaintedRock3D.fade_of(building)]
	return painted


# Bastoni a terra della cella: la disponibilità per lotto che riceve il 2D (MicroCellRenderer.stick_availability).
func sticks_snapshot(coords: Vector2i) -> SticksSnapshot3D:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	var snapshot := SticksSnapshot3D.new()
	if cell != null and cell.renderer != null:
		snapshot.quantities = cell.renderer.stick_availability.duplicate()
	return snapshot


# "Impronta" dei bastoni: il 2D riceve un dizionario nuovo a ogni rinfresco (set_stick_availability).
func sticks_signature(coords: Vector2i) -> Array:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return []
	return [cell.renderer.stick_availability]


# "Impronta" di rocce e sassi della cella: cambia quando il 2D riceve dati nuovi (rocce esaurite, sassi raccolti).
# Confrontata con is_same/size, costa pochissimo a ogni frame.
func stone_signature(coords: Vector2i) -> Array:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return []
	var renderer := cell.renderer
	return [renderer.stone_positions, renderer.stone_positions.size(), renderer.depleted_stone_positions,
		renderer.depleted_stone_positions.size(), renderer.pebble_availability,
		black_fog_positions(coords, renderer.stone_positions).hash(), _painted_signature(cell)]


# Impronta delle rocce dipinte: cambia con il registro dell'affioramento, la fine del cantiere o un gradino di sbiadimento.
# 0 dove non ce ne sono (quasi ovunque). Senza nebbia: quella è già nell'impronta delle rocce.
func _painted_signature(cell: LiveMacroCell) -> int:
	if cell.macro_state == null or cell.macro_state.outcrop_rocks.is_empty():
		return 0
	var all_rocks := {}
	for rock in cell.macro_state.outcrop_rocks:
		all_rocks[rock] = true
	return _painted_rocks(cell, all_rocks).hash()


# Le microcelle di `positions` (chiavi Vector2i di un Dictionary o elementi di un Array) che il 2D copre col nero pieno
# della nebbia, nell'ordine dato. Nelle impronte va il suo hash() (un numero, confrontato per valore: un elenco nuovo a
# ogni fotogramma sembrerebbe sempre cambiato, vedi Cell3D._same_value).
func black_fog_positions(coords: Vector2i, positions: Variant) -> Array:
	var hidden: Array = []
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null:
		return hidden
	for pos in positions:
		if _is_under_black_fog(cell, pos):
			hidden.append(pos)
	return hidden


# true se il 2D copre la microcella col nero pieno della nebbia (mai vista o dimenticata): lì il 3D non crea gli oggetti
# (rocce), invece di disegnarli e coprirli.
func _is_under_black_fog(cell: LiveMacroCell, pos: Vector2i) -> bool:
	if cell.fog_of_war_renderer == null:
		return false
	return cell.fog_of_war_renderer.get_fog_alpha(pos) >= 0.99


# Frutti caduti a terra (2026-11-21): per ogni risorsa degli alberi da frutto che ha un modello a terra
# (GroundFruit3D.MODELS_BY_RESOURCE), quanto resta su ogni lotto rispetto alla capacità piena dell'anno, con le formule
# dei lotti (LotCapacityService: capacità × moltiplicatore della stagione − raccolto). Solo lotti con un albero in vista.
func ground_fruit_snapshot(coords: Vector2i) -> GroundFruitSnapshot3D:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	var snapshot := GroundFruitSnapshot3D.new()
	if cell == null or cell.renderer == null or cell.macro_state == null:
		return snapshot
	var visible_lots: Dictionary = {}
	for key in cell.renderer.vegetation_positions.get(GameTypes.WorldObjectType.TREE, []):
		visible_lots[Vector2i(key.x, key.y)] = true
	if visible_lots.is_empty():
		return snapshot
	for resource_name: String in GroundFruit3D.MODELS_BY_RESOURCE:
		var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
		if rules == null:
			continue
		var cache: Dictionary = cell.macro_state.lot_capacity_cache.get(resource_name, {})
		var registry: Dictionary = cell.macro_state.lot_registry.get(resource_name, {})
		var fractions: Dictionary = {}
		for lot in cache:
			var base := int(cache[lot])
			if base <= 0 or not visible_lots.has(lot):
				continue
			var seasonal := LotCapacityService._apply_seasonal_availability_to_capacity(rules, base)
			var available := maxi(seasonal - int(registry.get(lot, 0)), 0)
			if available > 0:
				fractions[lot] = minf(float(available) / float(base), 1.0)
		if not fractions.is_empty():
			snapshot.fractions_by_resource[resource_name] = fractions
	return snapshot


# "Impronta" dei frutti a terra: stagione, capacità e raccolto dei lotti (LotCapacityService.get_visual_ratio_signature)
# e l'elenco degli alberi in vista (nebbia).
func ground_fruit_signature(coords: Vector2i) -> Array:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null or cell.macro_state == null:
		return []
	var positions: Array = cell.renderer.vegetation_positions.get(GameTypes.WorldObjectType.TREE, NO_POSITIONS)
	var signature: Array = [cell.renderer.vegetation_positions, positions, positions.size()]
	for resource_name: String in GroundFruit3D.MODELS_BY_RESOURCE:
		signature.append_array(LotCapacityService.get_visual_ratio_signature(cell.macro_state, resource_name))
	return signature


# Alberi a zone (2026-12-05, misura FPS: a ogni passo che cambia la nebbia si rifacevano tutti gli alberi della cella,
# 40-45 ms, per pochi cambiati): come i cespugli (shrub_zones), la cella è divisa nelle zone del 2D e Cell3D.refresh_tree_zones
# rilegge e rifà solo le zone il cui elenco è cambiato, tutte se cambia tree_zone_globals.
# Zona -> {"keys": vivi (Vector3i), "cut": tagliati, "dead": morti (voci del 2D), "hidden": chiavi di tagliati e morti da
# non disegnare (sotto il nero della nebbia; per i ceppi anche sotto un edificio col suo ceppo, _stump_covering_cells)}.
func tree_zones(coords: Vector2i) -> Dictionary:
	var zones := {}
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return zones
	var renderer := cell.renderer
	for key: Vector3i in renderer.vegetation_positions.get(GameTypes.WorldObjectType.TREE, []):
		(_shrub_zone_entry(zones, Vector2i(key.x, key.y))["keys"] as Array).append(key)
	var covered := _stump_covering_cells(renderer)
	for list_name in ["cut", "dead"]:
		var list: Array = renderer.cut_positions.get(GameTypes.WorldObjectType.TREE, []) if list_name == "cut" \
			else renderer.dead_positions.get(GameTypes.WorldObjectType.TREE, [])
		for entry in list:
			var key: Vector3i = entry["key"]
			var lot := Vector2i(key.x, key.y)
			var zone := _shrub_zone_entry(zones, lot)
			(zone[list_name] as Array).append(entry)
			if _is_under_black_fog(cell, lot) or (list_name == "cut" and covered.has(lot)):
				(zone["hidden"] as Array).append(key)
	return zones


# Ciò che vale per tutti gli alberi della cella: cambiato questo, si rifanno tutte le zone (età, stagione e frutti).
func tree_zone_globals(coords: Vector2i) -> Array:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return []
	var renderer := cell.renderer
	return [renderer.tree_current_year, renderer.tree_age_params.hash(), renderer.current_season]


# Alberi vivi, tagliati (ceppi) e morti di una zona (voce di tree_zones), con la stessa posizione e taglia del 2D (riusa
# le sue formule, mai una copia; tagliati e morti con la taglia salvata al momento del taglio o della morte). La memoria
# della lettura (forma di ogni individuo) è della cella, comune a tutte le zone.
func tree_zone_snapshot(coords: Vector2i, zone: Dictionary) -> TreeSnapshot3D:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	var snapshot := TreeSnapshot3D.new()
	if cell == null or cell.renderer == null:
		return snapshot
	var renderer := cell.renderer
	snapshot.season = renderer.current_season
	var lot_counts: Dictionary = renderer._lot_extent_counts(GameTypes.WorldObjectType.TREE)
	var cell_size := float(MicroCellRenderer.CELL_SIZE)
	var hidden: Array = zone["hidden"]
	for entry in zone["cut"]:
		var key: Vector3i = entry["key"]
		if hidden.has(key):
			continue
		var t: Transform2D = renderer._build_tree_stump_transform(key, float(entry["size_multiplier"]), lot_counts)
		var width := t.x.length()
		snapshot.stump_grounds.append((t.origin + Vector2(width * 0.5, t.y.length())) / cell_size)
		snapshot.stump_widths.append(width / cell_size)
		snapshot.stump_seeds.append(hash(key))
	for entry in zone["dead"]:
		var key: Vector3i = entry["key"]
		if hidden.has(key):
			continue
		var t: Transform2D = renderer._build_dead_tree_transform(key, float(entry["size_multiplier"]), lot_counts)
		# Il piede è il punto (0,5; 1) del quadrato unitario della sagoma (vedi _build_dead_tree_transform).
		snapshot.dead_grounds.append((t.origin + t.x * 0.5 + t.y) / cell_size)
		snapshot.dead_heights.append(t.y.length() / cell_size)
		snapshot.dead_seeds.append(hash(key))
	var memory := _read_memory(_tree_read_memory, coords, renderer, [renderer.tree_current_year, renderer.tree_age_params.hash()])
	var items: Dictionary = memory["items"]
	for key in zone["keys"]:
		var signature: Array = renderer._tree_geometry_signature(key, lot_counts)
		var visual: Dictionary = items.get(key, NO_LOT_RATIOS)
		if visual.is_empty() or visual["read_signature"] != signature:
			visual = renderer._compute_tree_visual(key, lot_counts)
			visual["read_signature"] = signature
			items[key] = visual
		snapshot.grounds.append(visual["ground"] / cell_size)
		snapshot.trunk_heights.append(float(visual["trunk_height"]) / cell_size)
		snapshot.trunk_widths.append(float(visual["trunk_width"]) / cell_size)
		snapshot.canopy_radii.append(float(visual["canopy_radius"]) / cell_size)
		snapshot.seeds.append(hash(visual["jitter_pos"]))
		snapshot.conifer.append(1 if visual["is_conifer"] else 0)
		snapshot.fruit_bearing.append(1 if visual["is_fruit_bearing"] else 0)
		snapshot.domesticable.append(1 if visual["is_domesticable"] else 0)
		snapshot.fruit_shown.append(1 if _tree_fruit_shown(renderer, key, visual) else 0)
		var candidate := _tree_fruit_candidate(renderer, visual)
		snapshot.fruit_candidate.append(1 if candidate else 0)
		if candidate:
			snapshot.fruit_keys.append(key)
			snapshot.fruit_jitters.append(visual["jitter_pos"])
			snapshot.fruit_resources.append(_tree_fruit_resource(visual))
	return snapshot


# Memoria della lettura per individuo (2026-11-28, scatto camminando): a ogni passo di 3 microcelle che cambia la nebbia
# il 2D riceve elenchi nuovi e il 3D rifaceva la lettura di TUTTI gli alberi e i cespugli (100-170 ms), anche per uno
# solo in più. Ora si ricalcola solo l'individuo nuovo o cambiato, con le stesse regole della memoria del 2D
# (_tree/_shrub_geometry_cache): firma dell'individuo (sottotipo, anno di nascita, quanti nel lotto) e, per la cella,
# anno corrente e parametri d'età (se cambiano, memoria svuotata). Stagione e frutti si rileggono sempre.
# Per cella: {"renderer", "globals", "items": {Vector3i: dati letti}}; renderer nuovo o cella spenta = memoria via.
var _tree_read_memory: Dictionary = {}
var _shrub_read_memory: Dictionary = {}


func _read_memory(store: Dictionary, coords: Vector2i, renderer: MicroCellRenderer, globals: Array) -> Dictionary:
	var live: Dictionary = _game.get("live_cells")
	for old_coords in store.keys():
		if not live.has(old_coords):
			store.erase(old_coords)
	var memory: Dictionary = store.get(coords, {})
	if memory.is_empty() or not is_same(memory["renderer"], renderer) or memory["globals"] != globals:
		memory = {"renderer": renderer, "globals": globals, "items": {}}
		store[coords] = memory
	return memory


# Frutti di un albero in vista con le regole del 2D (_compute_tree_geometry e _draw): niente sui giovani e sulle conifere,
# solo in FRUITING_SEASONS e solo sugli alberi del lotto ancora da raccogliere (_fruit_stock_shows, sempre gli stessi
# individui). Ghiande (acorn) sui wild_fruit, frutti (fruit) sui domesticable_fruit.
static func _tree_fruit_shown(renderer: MicroCellRenderer, key: Vector3i, visual: Dictionary) -> bool:
	if not _tree_fruit_candidate(renderer, visual):
		return false
	return renderer._fruit_stock_shows(_tree_fruit_resource(visual), key, visual["jitter_pos"])


# Albero i cui frutti dipendono solo dalla raccolta (la stagione e l'età sono già nell'impronta degli alberi).
static func _tree_fruit_candidate(renderer: MicroCellRenderer, visual: Dictionary) -> bool:
	if visual["is_conifer"] or not visual["is_fruit_bearing"] or visual["age_band"] == GameTypes.AgeBand.YOUNG:
		return false
	return renderer.current_season in MicroCellRenderer.FRUITING_SEASONS


static func _tree_fruit_resource(visual: Dictionary) -> String:
	return "fruit" if visual["is_domesticable"] else "acorn"


# Frutti in vista dei candidati (Cell3D.tree_fruit_candidates), con la regola del 2D: alla raccolta si scambiano solo
# quelli cambiati (Trees3D.apply_fruits), come le bacche dei cespugli.
func tree_fruits_shown(coords: Vector2i, candidates: Array) -> PackedByteArray:
	var keys: Array = candidates[0]
	var shown := PackedByteArray()
	shown.resize(keys.size())
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return shown
	var jitters: Array = candidates[1]
	var resources: Array = candidates[2]
	for i in range(keys.size()):
		shown[i] = 1 if cell.renderer._fruit_stock_shows(resources[i], keys[i], jitters[i]) else 0
	return shown


# Impronta della raccolta dei frutti degli alberi (2026-12-05: prima era nell'impronta degli alberi e ogni ghianda
# raccolta rifaceva tutti gli alberi della cella, 30-80 ms): gli elenchi per lotto del 2D, sostituiti solo quando cambiano.
func tree_fruit_signature(coords: Vector2i) -> Array:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return []
	return [cell.renderer.fruit_stock_available_ratio_by_lot.get("acorn", NO_LOT_RATIOS),
		cell.renderer.fruit_stock_available_ratio_by_lot.get("fruit", NO_LOT_RATIOS)]


# "Impronta" degli alberi: cambia quando il 2D riceve un elenco nuovo (nascite, tagli, nebbia), cambia l'anno (età) o la
# stagione. La raccolta dei frutti no (dal 2026-12-05): ha la sua impronta, tree_fruit_signature.
func tree_signature(coords: Vector2i) -> Array:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return []
	var renderer := cell.renderer
	var positions: Array = renderer.vegetation_positions.get(GameTypes.WorldObjectType.TREE, NO_POSITIONS)
	var cut: Array = renderer.cut_positions.get(GameTypes.WorldObjectType.TREE, NO_POSITIONS)
	var dead: Array = renderer.dead_positions.get(GameTypes.WorldObjectType.TREE, NO_POSITIONS)
	return [renderer.vegetation_positions, positions, positions.size(), renderer.tree_current_year,
		renderer.cut_positions, cut, cut.size(), renderer.dead_positions, dead, dead.size(), renderer.current_season,
		_hidden_remains_hash(cell, cut, dead), _stump_covering_cells(renderer).keys().hash()]


# Nelle firme elenchi e dizionari si confrontano per identità (Cell3D._same_value): un elenco fatto nuovo a ogni lettura
# risulta "cambiato" a ogni fotogramma e fa rifare il livello ogni volta (2026-11-28: alberi ed edifici rifatti di
# continuo, 20-27 ms a fotogramma). Lì si mette un valore (hash, testo, numero) o, se manca, questo vuoto fisso.
const NO_LOT_RATIOS := {}
const NO_POSITIONS := []


# Microcelle dove un edificio ha il suo ceppo nel modello (STUMP_COVERING_TYPES, dal piazzamento in poi): lì i ceppi
# d'albero veri, tutti quelli della microcella, non si disegnano (nel 2D li copre il disegno dell'edificio).
const STUMP_COVERING_TYPES: Array[String] = ["teaching_stump"]


static func _stump_covering_cells(renderer: MicroCellRenderer) -> Dictionary:
	var cells := {}
	for entry in renderer.buildings:
		if String(entry.get("building_type_name", "")) in STUMP_COVERING_TYPES:
			cells[entry.get("position", Vector2i(-1, -1))] = true
	return cells


# Cespugli a zone (2026-12-05, richiesta utente — a ogni passo che cambia la nebbia si rileggevano e rifacevano tutti i
# ~5000 cespugli della cella, ~115 ms, per 1-40 cambiati): la cella è divisa nelle zone del 2D
# (MicroCellRenderer.VEGETATION_ZONE_SIZE, uguali ai blocchi di MultiMeshGroup3D), Cell3D.refresh_shrub_zones rilegge e
# rifà solo le zone il cui elenco è cambiato, tutte se cambia shrub_zone_globals.
const SHRUB_ZONE_SIZE := MicroCellRenderer.VEGETATION_ZONE_SIZE


# Zona di una microcella della cella.
static func shrub_zone_of(lot: Vector2i) -> Vector2i:
	return Vector2i(floori(float(lot.x) / SHRUB_ZONE_SIZE), floori(float(lot.y) / SHRUB_ZONE_SIZE))


# Cespugli della cella divisi per zona: zona -> {"keys": vivi (Vector3i), "cut": tagliati, "dead": morti (voci del 2D),
# "hidden": chiavi di tagliati e morti sotto il nero della nebbia}. Stesso ordine degli elenchi del 2D.
func shrub_zones(coords: Vector2i) -> Dictionary:
	var zones := {}
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return zones
	var renderer := cell.renderer
	for key: Vector3i in renderer.vegetation_positions.get(GameTypes.WorldObjectType.SHRUB, []):
		(_shrub_zone_entry(zones, Vector2i(key.x, key.y))["keys"] as Array).append(key)
	for list_name in ["cut", "dead"]:
		var list: Array = renderer.cut_positions.get(GameTypes.WorldObjectType.SHRUB, []) if list_name == "cut" \
			else renderer.dead_positions.get(GameTypes.WorldObjectType.SHRUB, [])
		for entry in list:
			var key: Vector3i = entry["key"]
			var zone := _shrub_zone_entry(zones, Vector2i(key.x, key.y))
			(zone[list_name] as Array).append(entry)
			if _is_under_black_fog(cell, Vector2i(key.x, key.y)):
				(zone["hidden"] as Array).append(key)
	return zones


static func _shrub_zone_entry(zones: Dictionary, lot: Vector2i) -> Dictionary:
	var zone := shrub_zone_of(lot)
	if not zones.has(zone):
		zones[zone] = {"keys": [], "cut": [], "dead": [], "hidden": []}
	return zones[zone]


# Ciò che vale per tutti i cespugli della cella: cambiato questo, si rifanno tutte le zone (età, stagione dei frutti).
func shrub_zone_globals(coords: Vector2i) -> Array:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return []
	var renderer := cell.renderer
	return [renderer.shrub_current_year, renderer.shrub_age_params.hash(), renderer.current_season]


# Cespugli vivi, tagliati e morti di una zona (voce di shrub_zones), con le stesse bolle (posizione, taglia, colore) del
# 2D: riusa le sue formule, mai una copia. Dagli stessi elenchi del 2D (i vivi filtrati dalla nebbia; tagliati e morti
# saltati qui sotto il nero). La memoria della lettura (forma di ogni individuo) è della cella, comune a tutte le zone.
func shrub_zone_snapshot(coords: Vector2i, zone: Dictionary) -> ShrubSnapshot3D:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	var snapshot := ShrubSnapshot3D.new()
	if cell == null or cell.renderer == null:
		return snapshot
	var renderer := cell.renderer
	var cell_size := float(MicroCellRenderer.CELL_SIZE)
	var lot_counts: Dictionary = renderer._lot_extent_counts(GameTypes.WorldObjectType.SHRUB)
	var memory := _read_memory(_shrub_read_memory, coords, renderer, [renderer.shrub_current_year, renderer.shrub_age_params.hash()])
	var items: Dictionary = memory["items"]
	for key in zone["keys"]:
		var signature: Array = renderer._shrub_geometry_signature(key, lot_counts)
		var visual: Dictionary = items.get(key, NO_LOT_RATIOS)
		if visual.is_empty() or visual["read_signature"] != signature:
			visual = renderer._compute_shrub_visual(key, lot_counts)
			visual["read_signature"] = signature
			var geometry: Dictionary = renderer._compute_shrub_geometry(key, lot_counts, false)
			var transforms: Array = geometry["blob_transforms"]
			var blob_centers := PackedVector2Array()
			var blob_radii := PackedFloat32Array()
			for t: Transform2D in transforms:
				blob_centers.append(t.origin / cell_size)
				blob_radii.append(t.x.length() / cell_size)
			visual["blob_centers"] = blob_centers
			visual["blob_radii"] = blob_radii
			visual["blob_colors"] = PackedColorArray(geometry["blob_colors"])
			items[key] = visual
		snapshot.centers.append(visual["center"] / cell_size)
		snapshot.seeds.append(hash(visual["jitter_pos"]))
		snapshot.fruit_bearing.append(1 if visual["is_fruit_bearing"] else 0)
		snapshot.fruit_state.append(_shrub_fruit_state(renderer, key, visual))
		if _shrub_berry_candidate(renderer, visual):
			snapshot.berry_index.append(snapshot.centers.size() - 1)
			snapshot.berry_keys.append(key)
			snapshot.berry_jitters.append(visual["jitter_pos"])
		snapshot.blob_starts.append(snapshot.blob_centers.size())
		snapshot.blob_centers.append_array(visual["blob_centers"])
		snapshot.blob_radii.append_array(visual["blob_radii"])
		snapshot.blob_colors.append_array(visual["blob_colors"])
	snapshot.blob_starts.append(snapshot.blob_centers.size())
	var hidden: Array = zone["hidden"]
	for entry in zone["cut"]:
		var key: Vector3i = entry["key"]
		if hidden.has(key):
			continue
		var t: Transform2D = renderer._build_shrub_stump_transform(key, float(entry["size_multiplier"]), lot_counts)
		snapshot.cut_centers.append(t.origin / cell_size)
		snapshot.cut_radii.append(t.x.length() / cell_size)
		snapshot.cut_seeds.append(hash(key))
	for entry in zone["dead"]:
		var key: Vector3i = entry["key"]
		if hidden.has(key):
			continue
		var t: Transform2D = renderer._build_dead_marker_transform(GameTypes.WorldObjectType.SHRUB, key,
			float(entry["size_multiplier"]), lot_counts)
		snapshot.dead_centers.append(t.origin / cell_size)
		snapshot.dead_radii.append(t.x.length() / cell_size)
		snapshot.dead_seeds.append(hash(key))
	return snapshot


# Stato dei frutti di un cespuglio con le regole del 2D (_rebuild_shrub_multimeshes): niente frutti sui giovani, bacche
# solo in FRUITING_SEASONS e solo sui cespugli ancora da raccogliere (_fruit_stock_shows, sempre gli stessi individui);
# i fiori (solo 3D, il 2D non li ha) nella stagione prima delle bacche, la primavera.
static func _shrub_fruit_state(renderer: MicroCellRenderer, key: Vector3i, visual: Dictionary) -> int:
	if not visual["is_fruit_bearing"] or visual["age_band"] == GameTypes.AgeBand.YOUNG:
		return ShrubSnapshot3D.FRUIT_BARE
	if renderer.current_season == GameTypes.Season.SPRING:
		return ShrubSnapshot3D.FRUIT_FLOWERS
	if _shrub_berry_candidate(renderer, visual) and renderer._fruit_stock_shows("berry", key, visual["jitter_pos"]):
		return ShrubSnapshot3D.FRUIT_BERRIES
	return ShrubSnapshot3D.FRUIT_BARE


# Cespuglio che in questa stagione può avere le bacche: da frutto, adulto, estate o autunno. Se le ha davvero lo dice la
# raccolta (_fruit_stock_shows), che cambia spesso: per questi soli il 3D cambia modello senza rifare la cella.
static func _shrub_berry_candidate(renderer: MicroCellRenderer, visual: Dictionary) -> bool:
	return visual["is_fruit_bearing"] and visual["age_band"] != GameTypes.AgeBand.YOUNG \
		and renderer.current_season in MicroCellRenderer.FRUITING_SEASONS


# Per ciascun cespuglio candidato (ShrubSnapshot3D.berry_keys/berry_jitters): 1 se ha le bacche da mostrare, con la
# regola del 2D. Letto solo quando cambia la raccolta (shrub_berry_signature).
func shrub_berries_shown(coords: Vector2i, keys: Array, jitters: Array) -> PackedByteArray:
	var shown := PackedByteArray()
	shown.resize(keys.size())
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return shown
	for i in range(keys.size()):
		shown[i] = 1 if cell.renderer._fruit_stock_shows("berry", keys[i], jitters[i]) else 0
	return shown


# Impronta della raccolta delle bacche: l'elenco per lotto del 2D, che GameScene sostituisce solo quando cambia
# (set_fruit_stock_available_ratio_by_lot). A parte da shrub_signature, come il 2D che lì rifà solo i frutti.
func shrub_berry_signature(coords: Vector2i) -> Array:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return []
	return [cell.renderer.fruit_stock_available_ratio_by_lot.get("berry", NO_LOT_RATIOS)]


# "Impronta" dei cespugli: cambia quando il 2D riceve elenchi nuovi (nascite, tagli, nebbia) o cambia l'anno (età), la
# stagione. La raccolta delle bacche no (dal 2026-11-21): ha la sua impronta, shrub_berry_signature.
func shrub_signature(coords: Vector2i) -> Array:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return []
	var renderer := cell.renderer
	var positions: Array = renderer.vegetation_positions.get(GameTypes.WorldObjectType.SHRUB, NO_POSITIONS)
	var cut: Array = renderer.cut_positions.get(GameTypes.WorldObjectType.SHRUB, NO_POSITIONS)
	var dead: Array = renderer.dead_positions.get(GameTypes.WorldObjectType.SHRUB, NO_POSITIONS)
	return [renderer.vegetation_positions, positions, positions.size(), renderer.shrub_current_year,
		renderer.cut_positions, cut, cut.size(), renderer.dead_positions, dead, dead.size(), renderer.current_season,
		_hidden_remains_hash(cell, cut, dead)]


# Tagliati e morti (alberi o cespugli) sotto il nero della nebbia: il 2D non li filtra (li copre col nero), il 3D non li
# crea (2026-11-21). Nell'impronta va questo numero, così compaiono e spariscono quando la nebbia si apre o si chiude.
func _hidden_remains_hash(cell: LiveMacroCell, cut: Array, dead: Array) -> int:
	var hidden: Array = []
	for list in [cut, dead]:
		for entry in list:
			var key: Vector3i = entry["key"]
			if _is_under_black_fog(cell, Vector2i(key.x, key.y)):
				hidden.append(key)
	return hidden.hash()


# Focolari finiti della cella (dallo stesso elenco di edifici che disegna il 2D) col loro stato: acceso mentre ci si fa
# una ricetta a combustibile (Building.smoking_now, ProductionService.refresh_smoking), braci se ha combustibile nel
# deposito, spento altrimenti. Spiazzo delle feste (2026-11-23): il falò al centro, acceso durante il banchetto.
func hearth_snapshot(coords: Vector2i) -> HearthSnapshot3D:
	var snapshot := HearthSnapshot3D.new()
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return snapshot
	for entry in _hearth_entries(cell.renderer):
		var center := MicroCellRenderer._building_entry_center(entry) / float(MicroCellRenderer.CELL_SIZE)
		# Affumicatoio (2026-11-22), capanne del guaritore e del vasaio (2026-11-27): il focolare sta dentro l'anello di
		# pietre del loro modello (BuildingModels3D.MODEL_HEARTHS).
		var type_name := String(entry.get("building_type_name", ""))
		var in_model := BuildingModels3D.MODEL_HEARTHS.has(type_name)
		if in_model:
			center += BuildingModels3D.model_hearth_offset(type_name, TentShapes.direction_vector(entry.get("rotation", GameTypes.Direction.SOUTH)))
		snapshot.centers.append(center)
		snapshot.states.append(_hearth_state(int(entry.get("id", -1))))
		snapshot.seeds.append(hash(int(entry.get("id", -1))))
		snapshot.with_stones.append(0 if in_model else 1)
		snapshot.scales.append(float(BuildingModels3D.MODEL_HEARTH_SCALES.get(type_name, 1.0)))
	return snapshot


# Edifici in fiamme della cella (2026-11-28, incendio negli edifici): dallo stesso elenco di edifici del 2D ("fire_level"),
# con la fase del fuoco.
func building_fire_snapshot(coords: Vector2i) -> BuildingFireSnapshot3D:
	var snapshot := BuildingFireSnapshot3D.new()
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return snapshot
	for entry in cell.renderer.buildings:
		var fire_level := float(entry.get("fire_level", 0.0))
		if fire_level <= 0.0 or not entry.get("is_complete", true):
			continue
		snapshot.centers.append(MicroCellRenderer._building_entry_center(entry) / float(MicroCellRenderer.CELL_SIZE))
		snapshot.sizes.append(Vector2(entry.get("size", Vector2i(1, 1))))
		snapshot.phases.append(BuildingFireService.phase_of(fire_level))
		snapshot.seeds.append(hash(int(entry.get("id", -1))))
	return snapshot


# "Impronta" degli edifici in fiamme: l'elenco degli edifici del 2D (rifatto quando il fuoco passa una decina,
# BuildingFireService.REDRAW_STEP) e la fase di ciascuno, così si rifà solo al cambio di fase o d'elenco.
func building_fire_signature(coords: Vector2i) -> Array:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return []
	var signature: Array = []
	for entry in cell.renderer.buildings:
		var fire_level := float(entry.get("fire_level", 0.0))
		if fire_level > 0.0:
			signature.append(int(entry.get("id", -1)))
			signature.append(BuildingFireService.phase_of(fire_level))
	return signature


# "Impronta" dei focolari: cambia con l'elenco degli edifici del 2D o con lo stato di un focolare (letto a ogni frame:
# i focolari sono pochi).
func hearth_signature(coords: Vector2i) -> Array:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return []
	var renderer := cell.renderer
	var signature: Array = [renderer.buildings_layout_signature()]
	for entry in _hearth_entries(renderer):
		signature.append(_hearth_state(int(entry.get("id", -1))))
	return signature


func _hearth_entries(renderer: MicroCellRenderer) -> Array:
	return _complete_entries_of_type(renderer, "campfire") + _complete_entries_of_type(renderer, BuildingModels3D.SMOKEHOUSE_TYPE) 		+ _complete_entries_of_type(renderer, "healer_hut") 		+ _complete_entries_of_type(renderer, "potter_hut") 		+ _complete_entries_of_type(renderer, BuildingModels3D.FEAST_GROUND_TYPE)


# Edifici con modello Blender (BuildingModels3D.MODELS), finiti o in cantiere, più ogni cantiere non ancora allestito
# (cartello), con la fase decisa dal gioco (BuildingConstructionStage). Stesso elenco, centro e porta del 2D.
func building_models(coords: Vector2i) -> BuildingModelsSnapshot3D:
	var snapshot := BuildingModelsSnapshot3D.new()
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return snapshot
	var by_id := _buildings_by_id()
	var kept := _kept_animals_by_building()
	for entry in _model_entries(cell.renderer):
		snapshot.type_names.append(String(entry.get("building_type_name", "")))
		snapshot.ids.append(int(entry.get("id", -1)))
		snapshot.centers.append(MicroCellRenderer._building_entry_center(entry) / float(MicroCellRenderer.CELL_SIZE))
		snapshot.doors.append(_model_door(entry, cell))
		snapshot.stages.append(_stage_of_entry(entry, by_id))
		snapshot.fills.append(_pit_fill(entry, by_id))
		snapshot.rack_loads.append(_rack_loads(entry, by_id))
		snapshot.fuel_piles.append(_fuel_piles(entry, by_id))
		snapshot.linear_masks.append(int(entry.get("linear_neighbors", 0)))
		snapshot.site_debris.append(_has_site_debris(entry))
		# Forno al lavoro (2026-12-10): fuma come una casa riscaldata (BuildingModels3D.BAKING_SMOKE_TYPES).
		snapshot.heated.append(bool(entry.get("heated", false)) or (bool(entry.get("smoking", false))
				and BuildingModels3D.BAKING_SMOKE_TYPES.has(String(entry.get("building_type_name", "")))))
		snapshot.travois_counts.append(_rack_travois_count(entry))
		snapshot.gate_open.append(bool(entry.get("gate_open", true)))
		snapshot.jar_waters.append(_shelter_jar_waters(entry))
		snapshot.kept_animals.append(_kept_animals(entry, kept))
		snapshot.field_cells.append(entry.get("field_cells", []))
		snapshot.meadow_stages.append(_meadow_stages(entry, by_id))
		snapshot.scorch.append(float(entry.get("scorch", 0.0)))
		snapshot.job_signs.append(_job_sign(entry))
		snapshot.ford_spans.append(entry.get("ford_span", PackedVector2Array()))
	snapshot.ford_links = ford_links(cell.renderer.buildings)
	return snapshot


# Impronta: elenco del 2D + fase di ogni edificio con modello (cambia mentre il lavoro avanza).
# 2026-12-06 (misura: ~5-6 ms per fotogramma, spalmati su tutte le voci): la parte che dipende solo dall'elenco del 2D
# (voci con modello e loro impronta per valori, che copre già porte, fuoco, cancello, travois, giare, annerito, detriti e
# cartello) si tiene in memoria finché l'elenco è lo stesso oggetto (_models_signature_cache). A ogni fotogramma si
# guardano solo le liste brevi degli edifici con uno stato che il 2D non conosce: fase del cantiere, riempimento della
# fossa, carichi, catasta/attrezzi/pagliaio, stadi del prato, animali nella tettoia delle gabbie.
func building_models_signature(coords: Vector2i) -> Array:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return []
	var signature: Array = [cell.renderer.buildings_layout_signature()]
	var cached := _models_signature_parts(coords, cell.renderer)
	if not cached["has_entries"]:
		return signature
	signature.append(cached["values_hash"])
	var needs_buildings: bool = not (cached["sites"] as Array).is_empty() or not (cached["pits"] as Array).is_empty() \
			or not (cached["racks"] as Array).is_empty() or not (cached["piles"] as Array).is_empty() \
			or not (cached["meadows"] as Array).is_empty()
	var by_id := _buildings_by_id() if needs_buildings else {}
	for entry in cached["sites"]:
		signature.append(_stage_of_entry(entry, by_id))
	for entry in cached["pits"]:
		signature.append(_pit_fill(entry, by_id))
	for entry in cached["racks"]:
		signature.append(",".join(_rack_loads(entry, by_id)))
	for entry in cached["piles"]:
		signature.append(",".join(_fuel_piles(entry, by_id)))
	for entry in cached["meadows"]:
		signature.append(_meadow_stage_code(entry, by_id))
	if not (cached["cages"] as Array).is_empty():
		var kept := _kept_animals_by_building()
		for entry in cached["cages"]:
			signature.append(",".join(_kept_animals(entry, kept)))
	return signature


var _models_signature_cache: Dictionary = {} # coords -> parti della firma dei modelli legate all'elenco del 2D


# Parti della firma dei modelli che cambiano solo con l'elenco del 2D (rifatte quando l'elenco è un oggetto nuovo).
func _models_signature_parts(coords: Vector2i, renderer: MicroCellRenderer) -> Dictionary:
	var buildings: Array = renderer.buildings
	var cached: Dictionary = _models_signature_cache.get(coords, {})
	if not cached.is_empty() and is_same(cached["list"], buildings):
		return cached
	var entries := _model_entries(renderer)
	var by_id := _buildings_by_id() if not entries.is_empty() else {}
	var hashes: Array = []
	var sites: Array = []
	var pits: Array = []
	var racks: Array = []
	var piles: Array = []
	var meadows: Array = []
	var cages: Array = []
	for entry in entries:
		hashes.append(_entry_values_hash(coords, buildings, entry))
		if not entry.get("is_complete", true):
			sites.append(entry)
			continue
		var type_name := String(entry.get("building_type_name", ""))
		if WasteDisposalService.is_pit(by_id.get(int(entry.get("id", -1)))):
			pits.append(entry)
		if type_name == BuildingModels3D.RACK_TYPE or type_name == BuildingModels3D.SMOKEHOUSE_TYPE:
			racks.append(entry)
		if type_name == BuildingModels3D.SMOKEHOUSE_TYPE or BuildingModels3D.TOOL_SHOWCASES.has(type_name) \
				or type_name == HaystackShape.TYPE:
			piles.append(entry)
		if type_name == FieldShape.MEADOW_TYPE:
			meadows.append(entry)
		if type_name == BuildingModels3D.CAGE_SHELTER_TYPE:
			cages.append(entry)
	cached = {
		"list": buildings, "has_entries": not entries.is_empty(), "values_hash": hash(hashes),
		"sites": sites, "pits": pits, "racks": racks, "piles": piles, "meadows": meadows, "cages": cages,
	}
	_models_signature_cache[coords] = cached
	return cached


# Impronta per valori di una voce del 2D (2026-12-05, passo A — un deposito o un prelievo rifà l'elenco degli edifici
# della cella, oggetto nuovo, e le firme che lo contenevano rifacevano suolo, cottura del terreno, terra battuta, focolari
# e modelli): tutti i campi tranne il contenuto dei posti (ENTRY_HASH_SKIPPED_KEYS, letto dai mucchietti con la loro
# firma). Ricalcolata solo quando l'elenco del 2D è un oggetto nuovo; in mezzo, una lettura per id.
const ENTRY_HASH_SKIPPED_KEYS: Array[String] = ["slot_breakdown"]
var _entry_hash_cache: Dictionary = {} # coords -> {"list": elenco del 2D, "hashes": id -> int}


func _entry_values_hash(coords: Vector2i, buildings: Array, entry: Dictionary) -> int:
	var cached: Dictionary = _entry_hash_cache.get(coords, {})
	if cached.is_empty() or not is_same(cached["list"], buildings):
		cached = {"list": buildings, "hashes": {}}
		_entry_hash_cache[coords] = cached
	var id := int(entry.get("id", -1))
	var hashes: Dictionary = cached["hashes"]
	if hashes.has(id):
		return hashes[id]
	var values: Array = []
	for key in entry:
		if String(key) in ENTRY_HASH_SKIPPED_KEYS:
			continue
		values.append(key)
		values.append(entry[key])
	var value_hash := hash(values)
	hashes[id] = value_hash
	return value_hash


# Animali tenuti negli edifici (2026-11-27): id dell'edificio -> specie di ognuno (la domestica se ha un modello accucciato in
# BuildingModels3D.KEPT_ANIMAL_MODELS, se no la selvatica d'origine, DomesticAnimalRules.
# wild_species_name), nell'ordine del gioco. Solo vista: nel gioco non hanno corpo
# (DomesticAnimalBodyService). Un giro solo sugli animali per chiamata.
static func _kept_animals_by_building() -> Dictionary:
	var out := {}
	var game_data: GameData = GameSettings.active_game_data
	if game_data == null:
		return out
	for animal in game_data.domestic_animals:
		if animal.building_id < 0:
			continue
		var wild := animal.species
		# Il domestico col suo modello accucciato se c'è (2026-11-28: coniglio domestico, gallina), se no la selvatica.
		if not BuildingModels3D.KEPT_ANIMAL_MODELS.has(animal.species):
			var rules := DomesticAnimalCalculator.get_rules(animal.species)
			if rules != null and rules.wild_species_name != "":
				wild = rules.wild_species_name
		if not out.has(animal.building_id):
			out[animal.building_id] = PackedStringArray()
		(out[animal.building_id] as PackedStringArray).append(wild)
	return out


# Gli animali da mostrare in un edificio: per ora solo nella tettoia delle gabbie finita.
static func _kept_animals(entry: Dictionary, kept: Dictionary) -> PackedStringArray:
	if String(entry.get("building_type_name", "")) != BuildingModels3D.CAGE_SHELTER_TYPE or not entry.get("is_complete", true):
		return PackedStringArray()
	return kept.get(int(entry.get("id", -1)), PackedStringArray())


# Giare sotto una tettoia dell'acqua finita: lo stesso elenco con cui il 2D le disegna (WaterShelterShape).
static func _shelter_jar_waters(entry: Dictionary) -> Array:
	if String(entry.get("building_type_name", "")) != BuildingModels3D.WATER_SHELTER_TYPE or not entry.get("is_complete", true):
		return []
	return (entry.get("jar_waters", []) as Array).duplicate()


# Travois appoggiati a un porta travois finito: lo stesso numero con cui il 2D li disegna (TravoisRackShape).
static func _rack_travois_count(entry: Dictionary) -> int:
	if String(entry.get("building_type_name", "")) != BuildingModels3D.TRAVOIS_RACK_TYPE or not entry.get("is_complete", true):
		return 0
	return int(entry.get("travois_count", 0))


# Verso dove si gira il modello: la porta come nel 2D; il guado di pietre (2026-11-22) invece di traverso al ruscello,
# con lo stesso angolo che usa il 2D (StreamMicrocellService.ford_angle: la fila, lungo +y, ruotata di quell'angolo).
func _model_door(entry: Dictionary, cell: LiveMacroCell) -> Vector2:
	if String(entry.get("building_type_name", "")) == BuildingModels3D.FORD_TYPE:
		return ford_door(StreamMicrocellService.ford_angle(cell.stream_positions, entry.get("position", Vector2i.ZERO)))
	return TentShapes.direction_vector(entry.get("rotation", GameTypes.Direction.SOUTH))


static func ford_door(angle: float) -> Vector2:
	return Vector2(0.0, 1.0).rotated(angle)


func _model_entries(renderer: MicroCellRenderer) -> Array:
	var entries: Array = []
	for entry in renderer.buildings:
		# Anche ogni cantiere non ancora allestito, di qualsiasi tipo: ha il cartello (come nel 2D).
		var not_set_up: bool = not entry.get("is_complete", true) and not entry.get("site_setup_complete", false)
		# E ogni cantiere coi detriti dei ceppi (2026-11-23): le macerie sopra, anche se il tipo non ha modello.
		# E ogni edificio con un lavoro in attesa (2026-12-05): il cartello verde o rosso, anche se il tipo non ha modello.
		if not_set_up or _has_site_debris(entry) or _job_sign(entry) != BuildingModels3D.JOB_SIGN_NONE \
				or BuildingModels3D.has_models(String(entry.get("building_type_name", ""))):
			entries.append(entry)
	return entries


# Prato da foraggio (2026-12-02): stadio dell'erba di un lotto, CultivationService.MeadowLook (0 falciato, 1 in crescita,
# 2 pronto da falciare, 3 inverno; dal 2026-12-08 l'inverno ha il suo aspetto, prima era la stoppia).
static func meadow_stage(lot: CropLot, season: int) -> int:
	return CultivationService.meadow_look(lot, season)


static func _meadow_building(entry: Dictionary, by_id: Dictionary) -> Building:
	if String(entry.get("building_type_name", "")) != FieldShape.MEADOW_TYPE or not entry.get("is_complete", true):
		return null
	var building: Building = by_id.get(int(entry.get("id", -1)))
	if building == null or GameSettings.active_game_data == null:
		return null
	return building


# Stadi dei lotti del prato finito per il montaggio (BuildingModels3D._meadow_mesh), sulle celle NON ruotate; {} per gli altri.
static func _meadow_stages(entry: Dictionary, by_id: Dictionary) -> Dictionary:
	var stages := {}
	var building := _meadow_building(entry, by_id)
	if building == null:
		return stages
	var season := CultivationService.current_season(GameSettings.active_game_data)
	for lot in CultivationService.lots(building):
		stages[FieldShape.base_cell_of(building, lot.microcell)] = meadow_stage(lot, season)
	return stages


# Impronta degli stadi del prato: un intero, senza elenchi nuovi.
static func _meadow_stage_code(entry: Dictionary, by_id: Dictionary) -> int:
	var building := _meadow_building(entry, by_id)
	if building == null:
		return 0
	var season := CultivationService.current_season(GameSettings.active_game_data)
	var code := 0
	for lot in CultivationService.lots(building):
		code = (code * 4 + meadow_stage(lot, season)) % 1000000007
	return code


# Cartello del lavoro in attesa, dagli stessi campi del 2D (MicroCellRenderer._draw_job_markers): demolizione prima.
static func _job_sign(entry: Dictionary) -> int:
	if bool(entry.get("marked_for_demolition", false)):
		return BuildingModels3D.JOB_SIGN_DEMOLISH
	if bool(entry.get("upgrading", false)):
		return BuildingModels3D.JOB_SIGN_UPGRADE
	return BuildingModels3D.JOB_SIGN_NONE


# Cantiere coi detriti dei ceppi ancora da portare via: lo stesso campo con cui il 2D ci disegna sopra le macerie.
static func _has_site_debris(entry: Dictionary) -> bool:
	return not entry.get("is_complete", true) and entry.get("site_debris", false)


# Cosa è appeso all'essiccatoio finito: un carico per posto occupato, nell'ordine dei posti del gioco
# (BuildingStorageService.get_slot_breakdown, gli stessi del pannello). Ingrediente in essiccazione e prodotto già secco
# restano appesi uguali finché qualcuno non lo porta via. Vuoto se l'edificio non è un essiccatoio finito.
# Affumicatoio finito (2026-11-22): carne, pesce e pelle da affumicare (posti del deposito, gli stessi del pannello) e poi
# quelli già affumicati che aspettano nei Prodotti finiti (uno per tipo), uno dopo l'altro senza buchi (combustibile e
# altro non si appendono).
# Misura del carico (2026-11-23, richiesta utente): "carne_1".."carne_3" secondo quanto è pieno il posto (spazio usato sul
# suo spazio), a terzi; l'impronta cambia solo quando un posto passa di misura.
func _rack_loads(entry: Dictionary, by_id: Dictionary) -> PackedStringArray:
	var loads := PackedStringArray()
	var type_name := String(entry.get("building_type_name", ""))
	var smokehouse := type_name == BuildingModels3D.SMOKEHOUSE_TYPE
	if (type_name != BuildingModels3D.RACK_TYPE and not smokehouse) or not entry.get("is_complete", true):
		return loads
	var building: Building = by_id.get(int(entry.get("id", -1)))
	if building == null:
		return loads
	if not smokehouse:
		for slot in BuildingStorageService.get_slot_breakdown(building):
			var item := String(BuildingModels3D.RACK_ITEM_BY_RESOURCE.get(String((slot as Dictionary).get("resource_name", "")), ""))
			loads.append(_sized_load(item, float(slot.get("space_used", 0)), float(slot.get("space_capacity", 0))))
		return loads
	for slot in BuildingStorageService.get_slot_breakdown(building):
		var item := String(BuildingModels3D.SMOKEHOUSE_ITEM_BY_RESOURCE.get(String((slot as Dictionary).get("resource_name", "")), ""))
		if not item.is_empty():
			loads.append(_sized_load(item, float(slot.get("space_used", 0)), float(slot.get("space_capacity", 0))))
	for output_name in building.production_output.keys():
		var item := String(BuildingModels3D.SMOKEHOUSE_ITEM_BY_RESOURCE.get(String(output_name), ""))
		var quantity := int(building.production_output[output_name])
		if not item.is_empty() and quantity > 0:
			var rules := CaloricCalculator.get_caloric_source_rules(String(output_name))
			var space := float(quantity) * (rules.space_per_unit if rules != null else 0.0)
			loads.append(_sized_load(item, space, float(building.rules.storage_space_per_slot)))
	return loads


# Carico con la sua misura (BuildingModels3D.RACK_LOAD_LEVELS): 1 fino a un terzo del posto, 2 fino a due terzi, 3 oltre.
# Senza capienza nota, la misura piena. "" resta "" (posto con altro).
static func _sized_load(item: String, space_used: float, space_capacity: float) -> String:
	if item.is_empty():
		return item
	var levels := BuildingModels3D.RACK_LOAD_LEVELS
	var level := levels
	if space_capacity > 0.0:
		level = clampi(ceili(space_used / space_capacity * levels - 0.0001), 1, levels)
	return "%s_%d" % [item, level]


# Catasta dell'affumicatoio finito: ceppi se ha legna da ardere, fascine se ha bastoni (nel deposito).
# Attrezzeria finita (2026-11-23) e capanna degli attrezzi agricoli (2026-11-28): un attrezzo per tipo pronto nei Prodotti
# finiti (production_output), al suo posto (BuildingModels3D.TOOL_SHOWCASES). Pagliaio (2026-11-28): un covone per posto
# con dentro qualcosa, a quarti (dal 2026-12-09 per posto, paglia o fieno: HaystackSlotService; suffisso
# BuildingModels3D.PILE_LEVEL_SUFFIX). Vuota per gli altri edifici.
func _fuel_piles(entry: Dictionary, by_id: Dictionary) -> PackedStringArray:
	var piles := PackedStringArray()
	var type_name := String(entry.get("building_type_name", ""))
	var tools: Dictionary = BuildingModels3D.TOOL_SHOWCASES.get(type_name, {})
	var haystack := type_name == HaystackShape.TYPE
	var shows_piles := type_name == BuildingModels3D.SMOKEHOUSE_TYPE or not tools.is_empty() or haystack
	if not shows_piles or not entry.get("is_complete", true):
		return piles
	var building: Building = by_id.get(int(entry.get("id", -1)))
	if building == null:
		return piles
	# Posti del pagliaio (2026-12-09, richiesta utente — HaystackSlotService): ogni covone al suo posto, come la griglia
	# del pannello (arrange), paglia o fieno secondo quello che c'è, a quarti di quel posto.
	if haystack:
		var slots := HaystackSlotService.arrange(GameSettings.active_game_data, building,
			BuildingStorageService.get_slot_breakdown(building))
		for i in range(mini(slots.size(), HaystackShape.RACK_COUNT)):
			var slot: Dictionary = slots[i]
			if int(slot.get("quantity", 0)) <= 0:
				continue
			var capacity := maxf(float(slot.get("space_capacity", 0)), 1.0)
			var level := clampi(roundi(float(slot.get("space_used", 0)) / capacity * HaystackShape.RACK_LEVELS), 1,
				HaystackShape.RACK_LEVELS)
			var is_hay := String(slot.get("resource_name", "")) == HaystackSlotService.HAY
			var stacks := BuildingModels3D.HAYSTACK_HAY_STACKS if is_hay else BuildingModels3D.HAYSTACK_STACKS
			var stack: String = stacks[i]
			piles.append(stack if level >= HaystackShape.RACK_LEVELS else "%s%s%d" % [stack, BuildingModels3D.PILE_LEVEL_SUFFIX, level])
		return piles
	if not tools.is_empty():
		for resource_name in tools:
			if int(building.production_output.get(resource_name, 0)) > 0:
				piles.append(String(tools[resource_name]))
		return piles
	for resource_name in BuildingModels3D.SMOKEHOUSE_FUEL_PILES:
		if int((building.stored_resources.get(resource_name, {}) as Dictionary).get("quantity", 0)) > 0:
			piles.append(String(BuildingModels3D.SMOKEHOUSE_FUEL_PILES[resource_name]))
	return piles


# Riempimento di una fossa dei rifiuti finita, tra 0 e 1, a passi di 1% (il modello si rifà solo quando cambia
# davvero); -1 se l'edificio non è una fossa finita. Rifiuti più detriti, come il gioco (WasteDisposalService).
func _pit_fill(entry: Dictionary, by_id: Dictionary) -> float:
	if not entry.get("is_complete", true):
		return -1.0
	var building: Building = by_id.get(int(entry.get("id", -1)))
	if not WasteDisposalService.is_pit(building):
		return -1.0
	var fill := float(WasteDisposalService.get_pit_fill(building)) / float(building.rules.waste_capacity)
	return snappedf(clampf(fill, 0.0, 1.0), 0.01)


func _stage_of_entry(entry: Dictionary, by_id: Dictionary) -> int:
	if entry.get("is_complete", true):
		return BuildingConstructionStage.COMPLETE
	return BuildingConstructionStage.stage_of(by_id.get(int(entry.get("id", -1))))


func _buildings_by_id() -> Dictionary:
	var by_id := {}
	var macro_world: World = _game.get("macro_world")
	if macro_world != null:
		for building in macro_world.buildings:
			by_id[building.id] = building
	return by_id


# Edifici finiti di un tipo nella cella (es. "deposit_site"), dallo stesso elenco e con lo stesso centro del 2D.
func building_places(coords: Vector2i, type_name: String) -> BuildingPlacesSnapshot3D:
	var snapshot := BuildingPlacesSnapshot3D.new()
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return snapshot
	for entry in _complete_entries_of_type(cell.renderer, type_name):
		snapshot.centers.append(MicroCellRenderer._building_entry_center(entry) / float(MicroCellRenderer.CELL_SIZE))
		snapshot.seeds.append(hash(int(entry.get("id", -1))))
	return snapshot


# Mattonelle dell'edificio "Terra battuta" della cella, con i lati che il 2D lascia dritti (dirt_neighbors, calcolati
# dal gioco): finite (piene) e in cantiere dopo la pulizia, battute quanto il lavoro fatto.
func dirt_ground_tiles(coords: Vector2i) -> DirtGroundSnapshot3D:
	var snapshot := DirtGroundSnapshot3D.new()
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return snapshot
	var by_id := {}
	for entry in cell.renderer.buildings:
		if entry.get("building_type_name", "") != "dirt_ground":
			continue
		var strength := 1.0
		if not entry.get("is_complete", true):
			if by_id.is_empty():
				by_id = _buildings_by_id()
			strength = _dirt_ground_strength(by_id.get(int(entry.get("id", -1))))
			if strength <= 0.0:
				continue
		snapshot.positions.append(entry["position"])
		snapshot.neighbor_masks.append(int(entry.get("dirt_neighbors", 0)))
		snapshot.strengths.append(strength)
		snapshot.shades.append(0.0)
		snapshot.tiles.append(1)
	snapshot.ford_links = ford_links(cell.renderer.buildings)
	if BEATEN_UNDER_BUILDINGS:
		_add_path_ground_tiles(snapshot, cell.renderer.buildings)
		for entry in cell.renderer.buildings:
			if String(entry.get("building_type_name", "")) in NO_BEATEN_UNDER_TYPES:
				continue
			# Il sentiero ha la sua regola, quella del 2D (_add_path_ground_tiles).
			if String(entry.get("building_type_name", "")) == "pebble_path":
				continue
			# Cantieri: terra battuta già da quando l'allestimento è partito (2026-11-19, richiesta utente: non scura
			# durante i lavori e chiara alla fine).
			if not entry.get("is_complete", true) and not _occupies_ground(entry, by_id):
				continue
			var corner: Vector2i = entry["position"]
			var size: Vector2i = entry.get("size", Vector2i(1, 1))
			var shade := 1.0 if String(entry.get("building_type_name", "")) in DARKER_BEATEN_TYPES else 0.0
			for dy in range(size.y):
				for dx in range(size.x):
					snapshot.positions.append(corner + Vector2i(dx, dy))
					snapshot.neighbor_masks.append(0)
					snapshot.strengths.append(1.0)
					snapshot.shades.append(shade)
					snapshot.tiles.append(0)
	return snapshot


# Terra battuta sotto il sentiero di ciottoli (2026-11-28, richiesta utente: "come nel 2D, stesse regole"), copiata da
# MicroCellRenderer: solo i pezzi finiti che confinano con il fondo di un edificio ("linear_ground_fill"), più quelli
# con almeno due pezzi accanto che ce l'hanno (incroci e buchi, un passaggio solo: non si propaga lungo il sentiero
# nell'erba). Mattonella coi lati dritti verso il fondo e verso i pezzi col fondo; gli altri pezzi restano sull'erba.
static func _add_path_ground_tiles(snapshot: DirtGroundSnapshot3D, buildings: Array) -> void:
	var paths := _finished_paths(buildings)
	var fills := _path_ground_fills(paths, buildings)
	var grounded := _grounded_paths(paths, fills)
	for entry in paths:
		var pos: Vector2i = entry["position"]
		# Striscia di terra chiara sotto i sassi (PathStrip3D): nell'erba è tutto il fondo del pezzo; sulla terra battuta
		# (2026-11-28, richiesta utente: i ciottoli sul marrone scuro risaltavano poco) passa sopra la mattonella scura,
		# così sotto i sassi resta chiaro e attorno la terra battuta (terrain.gdshader: striscia dopo la terra battuta).
		snapshot.path_positions.append(pos)
		snapshot.path_masks.append(int(entry.get("linear_neighbors", 0)))
		if not grounded.has(pos):
			continue
		var mask := int(fills.get(pos, 0))
		for side in range(4):
			if int(entry.get("linear_neighbors", 0)) & (1 << side) 					and grounded.has(pos + Vector2i(LinearShape.SIDE_DIRECTIONS[side])):
				mask |= 1 << side
		snapshot.positions.append(pos)
		snapshot.neighbor_masks.append(mask)
		snapshot.strengths.append(1.0)
		snapshot.shades.append(0.0)
		# Più chiara della terra battuta piena (DirtGround3D.PATH_TILE): passaggio verso la striscia sotto i sassi.
		snapshot.tiles.append(DirtGround3D.PATH_TILE)


# Raccordi tra sentiero e guado (2026-11-28, richiesta utente: "ciottoli della strada anche dove è disegnato il guado, e
# niente verde del confine"): per ogni pezzo di sentiero finito che tocca per un lato una microcella di un guado finito,
# un segmento dal bordo tra sentiero e guado verso il centro della fila (sul gradino il mezzo di "ford_span", su un tratto
# solo il centro della microcella): la parte asciutta è la terra tra il sentiero e l'acqua, dove la fila non arriva
# (BuildingModels3D.ford_span_fit la tiene sull'acqua). Coppie [inizio, fine] in microcelle della cella. Solo disegno: la
# striscia di terra (PathStrip3D, che parte già dal centro del pezzo di sentiero) e i ciottolini (BuildingModels3D, solo
# sull'asciutto).


static func ford_links(buildings: Array) -> PackedVector2Array:
	var links := PackedVector2Array()
	var paths := {}
	for entry in _finished_paths(buildings):
		paths[entry["position"]] = true
	if paths.is_empty():
		return links
	for entry in buildings:
		if String(entry.get("building_type_name", "")) != BuildingModels3D.FORD_TYPE or not entry.get("is_complete", true):
			continue
		var cells: Array[Vector2i] = [entry["position"]]
		var partner: Vector2i = entry.get("ford_partner", Building.NO_FORD_PARTNER)
		if partner != Building.NO_FORD_PARTNER:
			cells.append(partner)
		var span: PackedVector2Array = entry.get("ford_span", PackedVector2Array())
		for ford_cell in cells:
			for side in LinearShape.SIDE_DIRECTIONS:
				var step := Vector2i(side)
				if cells.has(ford_cell + step) or not paths.has(ford_cell + step):
					continue
				var edge := Vector2(ford_cell) + Vector2(0.5, 0.5) + Vector2(step) * 0.5
				var target := Vector2(ford_cell) + Vector2(0.5, 0.5)
				if span.size() == 2:
					target = (span[0] + span[1]) * 0.5
				links.append(edge)
				links.append(target)
	return links


# Pezzi di sentiero di ciottoli finiti della cella (voci del 2D).
static func _finished_paths(buildings: Array) -> Array:
	var paths: Array = []
	for entry in buildings:
		if String(entry.get("building_type_name", "")) == "pebble_path" and entry.get("is_complete", true):
			paths.append(entry)
	return paths


# Pezzi di sentiero con la terra battuta sotto, regola del 2D (MicroCellRenderer): confinano col fondo di un edificio
# ("linear_ground_fill"), o hanno almeno due pezzi accanto che ce l'hanno (un passaggio solo). Vector2i -> true.
# Lati di ogni pezzo di sentiero verso un fondo (Vector2i -> maschera dei lati): quello del 2D ("linear_ground_fill":
# terra battuta, capanna di stoccaggio...) più, nel 3D, gli edifici finiti con la terra battuta sotto
# (BEATEN_UNDER_BUILDINGS, gli stessi di dirt_ground_tiles). 2026-12-05, richiesta utente: accanto a un edificio che nel
# 2D sta sull'erba il pezzo restava sull'erba mentre l'edificio aveva il suo fondo chiaro, con una fascia d'erba in mezzo.
static func _path_ground_fills(paths: Array, buildings: Array) -> Dictionary:
	var ground := {}
	if BEATEN_UNDER_BUILDINGS:
		for entry in buildings:
			var type_name := String(entry.get("building_type_name", ""))
			if type_name in NO_BEATEN_UNDER_TYPES or type_name == "pebble_path" or not entry.get("is_complete", true):
				continue
			var corner: Vector2i = entry["position"]
			var size: Vector2i = entry.get("size", Vector2i(1, 1))
			for dy in range(size.y):
				for dx in range(size.x):
					ground[corner + Vector2i(dx, dy)] = true
	var fills := {}
	for entry in paths:
		var pos: Vector2i = entry["position"]
		var neighbors := int(entry.get("linear_neighbors", 0))
		var mask := int(entry.get("linear_ground_fill", 0))
		if not ground.is_empty():
			for side in range(4):
				if not (neighbors & (1 << side)) and ground.has(pos + Vector2i(LinearShape.SIDE_DIRECTIONS[side])):
					mask |= 1 << side
		fills[pos] = mask
	return fills


static func _grounded_paths(paths: Array, fills: Dictionary) -> Dictionary:
	var grounded := {}
	for entry in paths:
		if int(fills.get(entry["position"], 0)) != 0:
			grounded[entry["position"]] = true
	var filled := {}
	for entry in paths:
		var pos: Vector2i = entry["position"]
		if grounded.has(pos):
			continue
		var count := 0
		for side in range(4):
			if int(entry.get("linear_neighbors", 0)) & (1 << side) 					and grounded.has(pos + Vector2i(LinearShape.SIDE_DIRECTIONS[side])):
				count += 1
		if count >= 2:
			filled[pos] = true
	grounded.merge(filled)
	return grounded


# Erba sotto il sentiero, solo nel 3D (2026-11-28, richiesta utente): il gioco toglie l'erba dalla microcella di ogni
# edificio, sentiero compreso, e lì il 3D mostrava il fondo della cella vuota. Un pezzo finito senza terra battuta, con
# l'erba in almeno PATH_GRASS_NEIGHBORS delle quattro microcelle accanto, entra nell'elenco dell'erba del fondo del 3D (niente
# ciuffo: finirebbe sui sassi); sotto i sassi la striscia di terra di PathStrip3D. Il gioco non cambia: l'erba-risorsa resta fuori. Ritorna l'elenco del 2D com'è se non c'è nulla
# da aggiungere, altrimenti una copia allungata.
const PATH_GRASS_NEIGHBORS := 2


static func _grass_with_paths(grass: Array, buildings: Array) -> Array:
	var paths := _finished_paths(buildings)
	if paths.is_empty() or grass.is_empty():
		return grass
	var grounded := _grounded_paths(paths, _path_ground_fills(paths, buildings))
	var grass_set := {}
	for pos in grass:
		grass_set[pos] = true
	var added: Array = []
	for entry in paths:
		var pos: Vector2i = entry["position"]
		if grounded.has(pos) or grass_set.has(pos):
			continue
		var count := 0
		for direction in LinearShape.SIDE_DIRECTIONS:
			if grass_set.has(pos + Vector2i(direction)):
				count += 1
		if count >= PATH_GRASS_NEIGHBORS:
			added.append(pos)
	if added.is_empty():
		return grass
	var result := grass.duplicate()
	result.append_array(added)
	return result


# Impronta della terra battuta: elenco del 2D + avanzamento dei cantieri a passi (non a ogni briciola di lavoro).
func dirt_ground_signature(coords: Vector2i) -> Array:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return []
	var signature: Array = [cell.renderer.buildings_layout_signature()]
	var by_id := {}
	for entry in cell.renderer.buildings:
		if entry.get("is_complete", true):
			continue
		if entry.get("building_type_name", "") == "dirt_ground":
			if by_id.is_empty():
				by_id = _buildings_by_id()
			signature.append(_dirt_ground_strength(by_id.get(int(entry.get("id", -1)))))
		elif BEATEN_UNDER_BUILDINGS:
			signature.append(_occupies_ground(entry, by_id))
	return signature


# Cantiere con l'allestimento partito (BuildingConstructionStage.occupies_ground). by_id si riempie alla prima richiesta.
# Erba calpestata dei pascoli delle mandrie (2026-11-28, richiesta utente): la stessa del 2D (HerdSignLayer), come maschera
# del terreno: un byte per microcella, 255 = centro del pascolo. I pascoli della cella si rileggono dal registro solo
# quando cambia il numero delle sue voci (_pasture_cache: coords -> [numero voci, pascoli]).
var _pasture_cache: Dictionary = {}


func _cell_pastures(coords: Vector2i) -> Array[Vector2]:
	var game_data: GameData = GameSettings.active_game_data
	if game_data == null:
		return [] as Array[Vector2]
	var cached: Array = _pasture_cache.get(coords, [])
	if cached.is_empty() or int(cached[0]) != game_data.herd_habit_goals.size():
		cached = [game_data.herd_habit_goals.size(), HerdSignLayer.pastures_of_cell(game_data, coords)]
		_pasture_cache[coords] = cached
	return cached[1]


# Impronta: senza pascoli solo il numero delle voci del registro; con pascoli anche erba/alberi/arbusti/rocce del 2D
# (stessi elenchi finché il renderer non li sostituisce), il giorno e la nebbia, come i ridisegni del 2D.
func trampled_grass_signature(coords: Vector2i) -> Array:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	var game_data: GameData = GameSettings.active_game_data
	if cell == null or cell.renderer == null or game_data == null:
		return []
	if _cell_pastures(coords).is_empty():
		return [game_data.herd_habit_goals.size()]
	var veg: Dictionary = cell.renderer.vegetation_positions
	return [game_data.herd_habit_goals.size(), veg.get(GameTypes.WorldObjectType.GRASS, NO_POSITIONS),
		veg.get(GameTypes.WorldObjectType.TREE, NO_POSITIONS), veg.get(GameTypes.WorldObjectType.SHRUB, NO_POSITIONS),
		cell.renderer.stone_positions, game_data.get_absolute_day(),
		cell.fog_of_war_renderer.visible_set_version if cell.fog_of_war_renderer != null else -1]


func trampled_grass_image(coords: Vector2i) -> Image:
	var size := World.WIDTH
	var bytes := PackedByteArray()
	bytes.resize(size * size)
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	var game_data: GameData = GameSettings.active_game_data
	var pastures := _cell_pastures(coords)
	if cell != null and cell.renderer != null and game_data != null and not pastures.is_empty():
		var strengths := HerdSignLayer.trampled_strengths(cell, pastures, game_data.get_absolute_day(),
			HerdSignLayer.free_grass_of(cell.renderer))
		for lot in strengths:
			bytes[lot.y * size + lot.x] = int(round(255.0 * float(strengths[lot])))
	return Image.create_from_data(size, size, false, Image.FORMAT_R8, bytes)


func _occupies_ground(entry: Dictionary, by_id: Dictionary) -> bool:
	if by_id.is_empty():
		by_id.merge(_buildings_by_id())
	return BuildingConstructionStage.occupies_ground(by_id.get(int(entry.get("id", -1))))


# Lavoro fatto, a passi di DIRT_GROUND_STEPS, solo dopo la pulizia del cantiere (prima la terra è solo nuda).
func _dirt_ground_strength(building: Building) -> float:
	if building == null or not bool(building.construction_progress.get("ground_cleared", false)):
		return 0.0
	return floorf(BuildingConstructionStage.labor_progress(building) * DIRT_GROUND_STEPS) / DIRT_GROUND_STEPS


# "Impronta" degli edifici della cella: cambia quando il 2D riceve un elenco nuovo.
func buildings_signature(coords: Vector2i) -> Array:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return []
	return [cell.renderer.buildings_layout_signature()]


# Trappole montate della cella (2026-11-27), le stesse del 2D (PlacedTrapLayer): armate e rotte (posti a riposo), sul
# centro della loro microcella e con lo stesso verso per trappola (dal suo id); la nassa sul punto d'acqua del ruscello e
# lungo la corrente; l'imbuto col recinto e le due braccia di pali e corde fino alla bocca (trap_fall_edge_cells).
func traps_snapshot(coords: Vector2i) -> TrapsSnapshot3D:
	var snapshot := TrapsSnapshot3D.new()
	var game_data: GameData = GameSettings.active_game_data
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if game_data == null or cell == null:
		return snapshot
	for trap in TrapService.traps_in_macro_cell(game_data, coords):
		var rules := TrapService.get_rules(trap.trap_name)
		if rules != null:
			_add_trap(snapshot, cell, rules, trap.lot, trap.id, false, trap.get_caught() > 0)
	for broken in TrapService.broken_in_macro_cell(game_data, coords):
		var rules := TrapService.get_rules(String(broken.get("trap_name", "")))
		if rules != null:
			var lot := Vector2i(int(broken.get("lot_x", 0)), int(broken.get("lot_y", 0)))
			_add_trap(snapshot, cell, rules, lot, int(broken.get("id", 0)), true, false)
	return snapshot


# "Impronta" delle trappole: il 2D le ridisegna solo quando cambia GameData.placed_traps_revision.
func traps_signature(coords: Vector2i) -> Array:
	var game_data: GameData = GameSettings.active_game_data
	return [game_data.placed_traps_revision if game_data != null else -1]


# Una trappola: modello e verso come PlacedTrapLayer (stessi angoli per id).
static func _add_trap(snapshot: TrapsSnapshot3D, cell: LiveMacroCell, rules: SecondaryResourceRules, lot: Vector2i, trap_id: int,
		broken: bool, closed: bool) -> void:
	var center := Vector2(lot) + Vector2(0.5, 0.5)
	var even := trap_id % 2 == 0
	var quarry := rules.trap_quarry
	if quarry == TrapService.QUARRY_BIRDS:
		snapshot.add("rete_rotta" if broken else "rete", center, deg_to_rad(-25.0 if even else 20.0))
	elif quarry == TrapService.QUARRY_FISH:
		var flow := Vector2.RIGHT
		if cell.renderer != null:
			var water: Dictionary = cell.renderer.get_stream_water_point(lot)
			if water.has("point"):
				center = (water["point"] as Vector2) / float(MicroCellRenderer.CELL_SIZE)
			flow = water.get("flow", flow)
		snapshot.add("nassa_rotta" if broken else "nassa", center, flow.angle(), 0.0, true)
	elif quarry == TrapService.QUARRY_SMALL_GAME:
		snapshot.add("laccio_rotto" if broken else "laccio", center, deg_to_rad(35.0 if even else -30.0))
	elif quarry == TrapService.QUARRY_BIG_GAME:
		snapshot.add("fossa_rotta" if broken else "fossa", center, deg_to_rad(30.0 if even else -25.0))
	elif quarry == TrapService.QUARRY_LIVE_SMALL_GAME:
		var model := "cesto_rotto" if broken else ("cesto_chiuso" if closed else "cesto")
		snapshot.add(model, center, deg_to_rad(40.0 if even else -35.0))
	elif quarry == TrapService.QUARRY_LIVE_BIG_GAME:
		_add_funnel(snapshot, center, trap_id, rules.trap_fall_edge_cells, broken)


# Imbuto di caccia: recinto aperto verso le braccia e, per braccio, 7 pali dalla gola alla bocca con la corda tra l'uno
# e l'altro (PlacedTrapLayer._draw_hunting_funnel); rotto: recinto rotto e un palo su due, senza corda.
static func _add_funnel(snapshot: TrapsSnapshot3D, center: Vector2, trap_id: int, edge_cells: int, broken: bool) -> void:
	var angle := deg_to_rad(float((trap_id * 67) % 360))
	var along := Vector2(cos(angle), sin(angle))
	var across := Vector2(-along.y, along.x)
	var reach := float(maxi(edge_cells, 1)) + 0.4
	var pen_radius := 0.38
	var posts := 6
	snapshot.add("imbuto_recinto_rotto" if broken else "imbuto_recinto", center, angle)
	for side in [-1.0, 1.0]:
		var mouth: Vector2 = center + along * reach + across * reach * 0.8 * float(side)
		var throat: Vector2 = center + along * pen_radius * 0.9 + across * pen_radius * 0.6 * float(side)
		for i in range(posts + 1):
			if broken and i % 2 == 1:
				continue
			var point: Vector2 = throat.lerp(mouth, float(i) / float(posts))
			snapshot.add("imbuto_palo", point, float(trap_id % 7))
			if not broken and i < posts:
				var step: Vector2 = throat.lerp(mouth, float(i + 1) / float(posts)) - point
				snapshot.add("imbuto_corda", point, step.angle(), step.length())


# Mucchietti dei magazzini della cella: uno per posto occupato del sito di deposito e del deposito coperto, nella stessa
# griglia del 2D (MicroCellRenderer._draw_deposit_site_storage_grid: 3×3 in ordine di riga, centrata sull'edificio).
func storage_piles(coords: Vector2i) -> StoragePilesSnapshot3D:
	var snapshot := StoragePilesSnapshot3D.new()
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return snapshot
	var px := float(MicroCellRenderer.CELL_SIZE)
	var columns := MicroCellRenderer.DEPOSIT_SITE_STORAGE_GRID_COLUMNS
	var spacing := MicroCellRenderer.DEPOSIT_SITE_STORAGE_GRID_CELL_SPACING
	for type_name in ["deposit_site", "covered_depot"]:
		for entry in _complete_entries_of_type(cell.renderer, type_name):
			var center := MicroCellRenderer._building_entry_center(entry)
			var slots: Array = entry.get("slot_breakdown", [])
			for i in range(mini(slots.size(), columns * columns)):
				var resource_name := String((slots[i] as Dictionary).get("resource_name", ""))
				if resource_name == "":
					continue
				var offset := Vector2((float(i % columns) - 1.0) * spacing, (float(i / columns) - 1.0) * spacing)
				snapshot.add((center + offset) / px, resource_name, hash([int(entry.get("id", -1)), i]))
	_add_ground_piles(snapshot, coords)
	return snapshot


# Misura della base dei mucchi a terra (2026-11-29, richiesta utente): spazio occupato = somma di quantità ×
# SecondaryResourceRules.space_per_unit (lo stesso spazio di zaino e travois). Fino a quanto porta una persona a mano
# (HumanRules.base_carry_capacity 40) piccolo, fino a una persona col travois (+ carry_capacity_bonus 100) medio, oltre grande.
const GROUND_PILE_SMALL_MAX_SPACE := 40.0
const GROUND_PILE_MEDIUM_MAX_SPACE := 140.0


# Mucchi a terra della cella (GameData.ground_piles), 2026-11-29: una base comune (sacchi e fagotti, Piles3D.GROUND_BASE_*)
# della misura data dalla quantità, con davanti il modello della risorsa più abbondante e, piccola, la seconda. Le carcasse
# con il loro modello (_add_carcasses).
func _add_ground_piles(snapshot: StoragePilesSnapshot3D, coords: Vector2i) -> void:
	var game_data: GameData = GameSettings.active_game_data
	if game_data == null:
		return
	for pile in game_data.ground_piles:
		if pile.macro_coords != coords:
			continue
		_add_carcasses(snapshot, pile)
		var names := _ground_pile_top_names(pile)
		if names.is_empty():
			continue
		var center := pile.get_position()
		if _ground_pile_without_base(pile):
			# Taglia dalla misura del mucchio; due risorse affiancate (2026-12-09, Piles3D.GROUND_NO_BASE_*).
			var no_base_tier := ground_pile_tier(pile)
			var size: float = Piles3D.GROUND_NO_BASE_TIER_SIZES[no_base_tier]
			var no_base_radius: float = Piles3D.GROUND_BASE_RADIUS[no_base_tier]
			for i in range(names.size()):
				var side_offset: Vector2 = Piles3D.GROUND_NO_BASE_OFFSETS[mini(i, 1)]
				var at: Vector2 = center if names.size() == 1 else center + side_offset * no_base_radius
				var scale := float(Piles3D.GROUND_NO_BASE_SCALES[names[i]]) * size
				if i > 0:
					scale *= Piles3D.GROUND_NO_BASE_SECOND_SCALE
				snapshot.add(at, names[i], hash([pile.id, i]), scale)
			continue
		var tier := ground_pile_tier(pile)
		# Girata appena (seme = id): i sacchi restano dietro, verso nord, come li vede la camera di partenza.
		var yaw := (float(posmod(hash(pile.id), 1000)) / 1000.0 - 0.5) * 2.0 * Piles3D.GROUND_BASE_YAW_JITTER
		snapshot.add_ground_base(center, tier, yaw)
		var radius: float = Piles3D.GROUND_BASE_RADIUS[tier]
		for i in range(names.size()):
			var fraction: Vector2 = Piles3D.GROUND_TOP_OFFSETS[i]
			var offset := Vector3(fraction.x * radius, 0.0, fraction.y * radius).rotated(Vector3.UP, yaw)
			snapshot.add(center + Vector2(offset.x, offset.z), names[i], hash([pile.id, i]), Piles3D.GROUND_TOP_SCALES[i])


# Solo risorse che stanno a terra da sole, senza la base dei sacchi (Piles3D.GROUND_NO_BASE_SCALES).
static func _ground_pile_without_base(pile: GroundPile) -> bool:
	for resource_name in pile.get_resource_names():
		if not Piles3D.GROUND_NO_BASE_SCALES.has(resource_name):
			return false
	return true


# Misura della base (0 piccolo, 1 medio, 2 grande) dallo spazio occupato; una risorsa senza regole conta 1 a unità.
static func ground_pile_tier(pile: GroundPile) -> int:
	var space := 0.0
	for resource_name in pile.resources.keys():
		var rules := CaloricCalculator.get_caloric_source_rules(String(resource_name))
		space += float(pile.get_quantity(String(resource_name))) * (rules.space_per_unit if rules != null else 1.0)
	if space <= GROUND_PILE_SMALL_MAX_SPACE:
		return 0
	if space <= GROUND_PILE_MEDIUM_MAX_SPACE:
		return 1
	return 2


# Le risorse da mostrare sulla base: le più abbondanti (a pari quantità in ordine di nome), al massimo
# Piles3D.GROUND_TOP_SCALES.size().
func _ground_pile_top_names(pile: GroundPile) -> Array[String]:
	var names := pile.get_resource_names()
	names.sort_custom(func(a: String, b: String) -> bool:
		var qa := pile.get_quantity(a)
		var qb := pile.get_quantity(b)
		return qa > qb if qa != qb else a < b)
	return names.slice(0, Piles3D.GROUND_TOP_SCALES.size())


# Carcasse di un mucchio come GroundPileView.show_pile: stessa rotazione e spostamento stabili (seme id*31+i), stessa
# taglia (_carcass_scale), colore della sagoma 2D della specie (i domestici col loro colore).
func _add_carcasses(snapshot: StoragePilesSnapshot3D, pile: GroundPile) -> void:
	var px := float(MicroCellRenderer.CELL_SIZE)
	for i in range(pile.carcasses.size()):
		var carcass: Dictionary = pile.carcasses[i]
		var species := String(carcass.get("species", ""))
		var rng := RandomNumberGenerator.new()
		rng.seed = pile.id * 31 + i
		var rotation := rng.randf_range(-0.6, 0.6)
		var offset := Vector2(rng.randf_range(-0.8, 0.8), rng.randf_range(-0.6, 0.6))
		var scale := GroundPileView._carcass_scale(species, int(carcass.get("age_band", GameTypes.AgeBand.ADULT)))
		var wild := species
		var color := Color.GRAY
		var domestic := DomesticAnimalCalculator.get_rules(species)
		if domestic != null:
			wild = domestic.wild_species_name
			color = domestic.body_color
		else:
			color = _species_color(species)
		color.a = 1.0
		snapshot.add_carcass(pile.get_position() + offset / px, GroundPileView.CARCASS_BODY_LENGTH * scale / px, rotation,
			color, wild == "partridge")


# Colore della sagoma 2D di una specie selvatica (AnimalGroupRenderer.build_species_mesh).
static func _species_color(species: String) -> Color:
	match species:
		"rabbit": return AnimalGroupRenderer.RABBIT_COLOR
		"deer": return AnimalGroupRenderer.DEER_COLOR
		"boar": return AnimalGroupRenderer.BOAR_COLOR
		"tarpan": return AnimalGroupRenderer.TARPAN_COLOR
		"wild_donkey": return AnimalGroupRenderer.WILD_DONKEY_COLOR
		"aurochs": return AnimalGroupRenderer.AUROCHS_COLOR
		"mouflon": return AnimalGroupRenderer.MOUFLON_COLOR
		"bezoar": return AnimalGroupRenderer.BEZOAR_COLOR
		"wolf": return AnimalGroupRenderer.WOLF_COLOR
		"partridge": return AnimalGroupRenderer.PARTRIDGE_COLOR
	return GroundPileView.CARCASS_FUR_COLOR


func _complete_entries_of_type(renderer: MicroCellRenderer, type_name: String) -> Array:
	var entries: Array = []
	for entry in renderer.buildings:
		if entry.get("building_type_name", "") == type_name and entry.get("is_complete", true):
			entries.append(entry)
	return entries


func _hearth_state(building_id: int) -> int:
	var macro_world: World = _game.get("macro_world")
	if macro_world == null:
		return HearthSnapshot3D.OUT
	for building in macro_world.buildings:
		if building.id != building_id:
			continue
		var now := _game_time_days()
		# Falò dello spiazzo delle feste: acceso solo durante il banchetto, poi braci per un po' e spento (il combustibile
		# nel deposito è quello della prossima festa, non tiene le braci).
		if building.building_type_name == BuildingModels3D.FEAST_GROUND_TYPE:
			if SocialRiteService.has_lit_bonfire(building):
				_hearth_last_burning[building_id] = now
				return HearthSnapshot3D.BURNING
			if now - float(_hearth_last_burning.get(building_id, -INF)) < HEARTH_EMBERS_AFTER_COOKING_DAYS:
				return HearthSnapshot3D.EMBERS
			return HearthSnapshot3D.OUT
		if building.smoking_now:
			_hearth_last_burning[building_id] = now
			return HearthSnapshot3D.BURNING
		var since_burning := now - float(_hearth_last_burning.get(building_id, -INF))
		if since_burning < HEARTH_EMBERS_AFTER_COOKING_DAYS:
			return HearthSnapshot3D.EMBERS
		if ProductionService.get_available_fuel(building) > 0.0:
			return HearthSnapshot3D.EMBERS
		return HearthSnapshot3D.OUT
	return HearthSnapshot3D.OUT


# Cosa copre il suolo della cella: erba, alberi e cespugli, rocce non esaurite. Dagli stessi elenchi che disegna il 2D
# (filtrati dalla nebbia come nel 2D), così con la nebbia anche in 3D resterà coerente.
func ground_cover_snapshot(coords: Vector2i) -> GroundCoverSnapshot3D:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	var snapshot := GroundCoverSnapshot3D.new()
	if cell == null or cell.renderer == null:
		return snapshot
	var renderer := cell.renderer
	snapshot.grass = _grass_with_paths(renderer.vegetation_positions.get(GameTypes.WorldObjectType.GRASS, []), renderer.buildings)
	snapshot.trees = renderer.vegetation_positions.get(GameTypes.WorldObjectType.TREE, [])
	snapshot.shrubs = renderer.vegetation_positions.get(GameTypes.WorldObjectType.SHRUB, [])
	for pos in renderer.stone_positions:
		if not renderer.depleted_stone_positions.has(pos):
			snapshot.rocks.append(pos)
	return snapshot


# "Impronta" del suolo: cambia quando il 2D riceve elenchi nuovi di erba, alberi, cespugli o rocce.
func ground_cover_signature(coords: Vector2i) -> Array:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return []
	var renderer := cell.renderer
	# Gli edifici per l'erba sotto il sentiero (_grass_with_paths).
	var signature: Array = [renderer.vegetation_positions, renderer.buildings_layout_signature()]
	for object_type in [GameTypes.WorldObjectType.GRASS, GameTypes.WorldObjectType.TREE, GameTypes.WorldObjectType.SHRUB]:
		var positions: Array = renderer.vegetation_positions.get(object_type, NO_POSITIONS)
		signature.append(positions)
		signature.append(positions.size())
	signature.append_array([renderer.stone_positions, renderer.stone_positions.size(),
		renderer.depleted_stone_positions, renderer.depleted_stone_positions.size()])
	return signature


# Erba-risorsa della cella (le microcelle d'erba del 2D) e stagione del 2D, per i ciuffi (GrassTufts3D).
func grass_snapshot(coords: Vector2i) -> GrassSnapshot3D:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	var snapshot := GrassSnapshot3D.new()
	if cell == null or cell.renderer == null:
		return snapshot
	# Senza le microcelle del sentiero (_grass_with_paths vale solo per il fondo): un ciuffo finirebbe sui sassi.
	snapshot.positions = cell.renderer.vegetation_positions.get(GameTypes.WorldObjectType.GRASS, [])
	snapshot.season = cell.renderer.current_season
	return snapshot


# "Impronta" dei ciuffi: cambia con l'elenco dell'erba del 2D o con la stagione.
func grass_signature(coords: Vector2i) -> Array:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return []
	var positions: Array = cell.renderer.vegetation_positions.get(GameTypes.WorldObjectType.GRASS, NO_POSITIONS)
	return [cell.renderer.vegetation_positions, positions, positions.size(), cell.renderer.current_season]


# Risorse "chiazza d'erba" della cella (verdure, erbe medicinali, granaglie, lino), come le riceve il 2D
# (MicroCellRenderer.grass_patch_availability), col punto della figurina del 2D (_lot_marker_offset, in microcelle).
const GROUND_PATCH_OWN_MODEL_GRAIN := "wild_flax"


func ground_patch_snapshot(coords: Vector2i) -> GroundPatchSnapshot3D:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	var snapshot := GroundPatchSnapshot3D.new()
	if cell == null or cell.renderer == null:
		return snapshot
	var renderer := cell.renderer
	var px := float(MicroCellRenderer.CELL_SIZE)
	# Granaglie (2026-11-21): il 2D le disegna tutte con una spighetta per lotto (chiave GRAIN_MARKER_KEY, unione); il 3D
	# mette nello stesso punto una spiga per OGNI granaglia del lotto (utente: si vede che sono diverse anche prima di
	# sapere quali sono), "grain" = il suo nome, "cluster" = [posto, quante] per aprirle a ciuffetto (GroundPlants3D).
	# Il lino selvatico resta a parte: avrà il suo modello.
	var grains_by_lot: Dictionary = {} # lotto -> Array di nomi
	for resource in renderer.grass_patch_availability:
		var name := String(resource)
		if name == MicroCellRenderer.GRAIN_MARKER_KEY:
			continue
		var is_grain := name != GROUND_PATCH_OWN_MODEL_GRAIN and MicroCellRenderer._is_grain_resource(name)
		var lots: Dictionary = renderer.grass_patch_availability[resource]
		for lot in lots:
			var quantity := int(lots[lot])
			if quantity <= 0:
				continue
			if is_grain:
				if not grains_by_lot.has(lot):
					grains_by_lot[lot] = []
				(grains_by_lot[lot] as Array).append(name)
				continue
			var offset: Vector2 = renderer._lot_marker_offset(lot, name) / px
			snapshot.items.append({"resource": name, "lot": lot, "pos": Vector2(lot) + Vector2(0.5, 0.5) + offset})
	# Uova (2026-11-21): il 2D le tiene a parte (egg_nest_availability, set_grass_patch_availability le devia lì); un nido
	# per lotto con uova, nello stesso punto dell'ovetto del 2D.
	for lot in renderer.egg_nest_availability:
		if int(renderer.egg_nest_availability[lot]) <= 0:
			continue
		var egg_offset: Vector2 = renderer._lot_marker_offset(lot, MicroCellRenderer.EGG_RESOURCE_NAME) / px
		snapshot.items.append({"resource": MicroCellRenderer.EGG_RESOURCE_NAME, "lot": lot, "pos": Vector2(lot) + Vector2(0.5, 0.5) + egg_offset})
	for lot in grains_by_lot:
		var offset: Vector2 = renderer._lot_marker_offset(lot, MicroCellRenderer.GRAIN_MARKER_KEY) / px
		var names: Array = grains_by_lot[lot]
		names.sort() # ordine fisso: ogni granaglia tiene il suo posto nel ciuffetto
		for i in range(names.size()):
			snapshot.items.append({"resource": MicroCellRenderer.GRAIN_MARKER_KEY, "grain": names[i], "lot": lot,
				"pos": Vector2(lot) + Vector2(0.5, 0.5) + offset, "cluster": [i, names.size()]})
	return snapshot


# "Impronta" delle risorse "chiazza d'erba": cambia quando il 2D riceve una disponibilità nuova per una risorsa.
func ground_patch_signature(coords: Vector2i) -> Array:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return []
	var availability: Dictionary = cell.renderer.grass_patch_availability
	var eggs: Dictionary = cell.renderer.egg_nest_availability
	var signature: Array = [availability, availability.size(), eggs, eggs.size()]
	for resource in availability:
		signature.append(availability[resource])
		signature.append((availability[resource] as Dictionary).size())
	return signature


# Piantine coltivate (2026-11-28, CropPlants3D): le voci "crop" del 2D (CultivationService.crop_visual) di ogni campo e
# orto della cella, con la specie dell'edificio (il lino ha il suo disegno), se è l'orto e i quarti di giro del campo.
func crop_snapshot(coords: Vector2i) -> Array:
	var items: Array = []
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return items
	var by_id := _buildings_by_id()
	for entry in cell.renderer.buildings:
		var crops: Array = entry.get("crop", [])
		# Il prato da foraggio ha l'erba nel suo modello (BuildingModels3D._meadow_mesh).
		if crops.is_empty() or String(entry.get("building_type_name", "")) == FieldShape.MEADOW_TYPE:
			continue
		var building: Building = by_id.get(int(entry.get("id", -1)))
		var species := building.crop_species if building != null else ""
		var garden := not FieldShape.is_field(building)
		var turns := posmod(int(entry.get("rotation", GameTypes.Direction.SOUTH)) - int(GameTypes.Direction.SOUTH), 4)
		for crop: Dictionary in crops:
			var item := crop.duplicate()
			item["species"] = species
			item["garden"] = garden
			item["turns"] = turns
			items.append(item)
	return items


# Impronta delle piantine coltivate: solo valori, uno per campo del 2D (_crop_signature), niente elenchi nuovi.
func crop_signature(coords: Vector2i) -> Array:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return []
	var signature: Array = []
	for entry in cell.renderer.buildings:
		if String(entry.get("building_type_name", "")) == FieldShape.MEADOW_TYPE:
			continue
		for crop: Dictionary in entry.get("crop", []):
			signature.append(int(entry.get("id", -1)))
			signature.append(crop.get("cell", Vector2i.ZERO))
			signature.append(int(crop.get("phase", 0)))
			signature.append(float(crop.get("ratio", 0.0)))
			signature.append(crop.get("color", Color.WHITE))
	return signature


# Opzione "mostra griglia" (la stessa del 2D).
func grid_visible() -> bool:
	return UserOptions.show_grid


# --- Camera 2D: il 3D la usa come punto guardato, così il gioco (celle accese, ritorno al 2D) resta allineato. ---

func _camera_2d() -> Camera2D:
	return _game.get_node_or_null("Camera2D") as Camera2D


# Punto guardato, in microcelle.
func camera_position() -> Vector2:
	var cam := _camera_2d()
	return cam.position / float(MicroCellRenderer.CELL_SIZE) if cam != null else Vector2.ZERO


func camera_zoom() -> float:
	var cam := _camera_2d()
	return cam.zoom.x if cam != null else 1.0


# Distanza della camera 3D salvata nella partita (-1.0 = nessuna, vedi GameData.camera_3d_distance).
func camera_3d_distance() -> float:
	var game_data: GameData = GameSettings.active_game_data
	return game_data.camera_3d_distance if game_data != null else -1.0


func set_camera_3d_distance(value: float) -> void:
	var game_data: GameData = GameSettings.active_game_data
	if game_data != null:
		game_data.camera_3d_distance = value


# Spinta di "mouse al bordo dello schermo" (x, y fra -1 e 1), con la stessa regola del 2D (margine, barra laterale e
# pannelli che coprono la mappa, mouse sopra la UI): calcolata dalla camera 2D, mai copiata.
func edge_pan_vector() -> Vector2:
	var cam := _camera_2d()
	if cam == null or not cam.has_method("_get_edge_pan_vector"):
		return Vector2.ZERO
	return cam.call("_get_edge_pan_vector")


# Attesa prima che parta lo spostamento al bordo (la stessa costante della camera 2D).
func edge_pan_delay() -> float:
	var cam := _camera_2d()
	if cam == null or cam.get_script() == null:
		return 0.3
	return float((cam.get_script() as Script).get_script_constant_map().get("EDGE_PAN_ACTIVATION_DELAY", 0.3))


func move_camera(delta_microcells: Vector2) -> void:
	var cam := _camera_2d()
	if cam != null:
		cam.position += delta_microcells * float(MicroCellRenderer.CELL_SIZE)


# true mentre un popup bloccante è aperto (GameScene blocca la camera 2D): il 3D si ferma allo stesso modo.
func camera_input_locked() -> bool:
	var cam := _camera_2d()
	return cam != null and bool(cam.get("input_locked"))


# --- Vista 2D ---

# Nasconde/mostra tutta la mappa 2D (celle, persone, animali). La UI sta nel CanvasLayer e resta visibile.
func set_2d_visible(value: bool) -> void:
	_game.visible = value
	# Vegetazione 2D non ricostruita mentre è nascosta (2026-12-05, MicroCellRenderer.drawing_suspended); al ritorno ogni
	# cella viva rifà ciò che ha in sospeso.
	MicroCellRenderer.drawing_suspended = not value
	if value:
		for cell in (_game.get("live_cells") as Dictionary).values():
			var live := cell as LiveMacroCell
			if live.renderer == null:
				continue
			if live.renderer.fish_positions_stale and live.macro_state != null:
				_game.call(&"refresh_fish_positions", live)
			live.renderer.resume_drawing()
		for labels in _hidden_screen_labels:
			if is_instance_valid(labels):
				(labels as CanvasLayer).visible = true
		_hidden_screen_labels.clear()


# Click nel 3D (2026-11-19): allinea la mappa 2D nascosta al puntatore, così il punto `ground` (microcelle, coordinate
# della vista) cade esattamente sotto `screen`. Le selezioni del gioco (click, doppio click, pannelli) leggono la posizione
# del mouse sulla mappa 2D e funzionano invariate. Solo la trasformazione della tela del mondo: la UI (CanvasLayer) e il
# 3D non cambiano; la camera 2D la rimette a posto da sola quando si muove o si torna al 2D.
func align_2d_pointer(screen: Vector2, ground: Vector2) -> void:
	var zoom := camera_zoom()
	var world := ground * float(MicroCellRenderer.CELL_SIZE)
	_game.get_viewport().canvas_transform = Transform2D(0.0, Vector2(zoom, zoom), 0.0, screen - world * zoom)


# Altezza del terreno sotto un punto della vista (microcelle), come la disegna il 3D; 0 fuori dalle celle accese.
func ground_height_at(point: Vector2) -> float:
	for coords in (_game.get("live_cells") as Dictionary):
		var origin := cell_origin(coords)
		var local := point - origin
		if local.x >= 0.0 and local.y >= 0.0 and local.x < World.WIDTH and local.y < World.HEIGHT:
			return GroundHeight3D.land_height(coords.x * World.WIDTH + local.x, coords.y * World.HEIGHT + local.y)
	return 0.0


# Selezioni del 2D nella cella (MicroCellRenderer._selected_*) con le stesse misure del 2D, più l'edificio sotto il
# mouse (hovered_building_id, -1 = nessuno). Persone e animali non ancora: non sono nel 3D.
func selection(coords: Vector2i, hovered_building_id: int) -> SelectionSnapshot3D:
	var snapshot := SelectionSnapshot3D.new()
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.renderer == null:
		return snapshot
	var renderer := cell.renderer
	var px := float(MicroCellRenderer.CELL_SIZE)
	var padding := MicroCellRenderer.SELECTION_OUTLINE_PADDING_RATIO
	var none := Vector2i(-1, -1)
	for key in ["_selected_microcell", "_selected_stick_lot"]:
		var lot: Vector2i = renderer.get(key)
		if lot != none:
			snapshot.squares.append(lot)
	var selected_id: int = renderer.get("_selected_building_id")
	var building_ids: Array[int] = [selected_id]
	if hovered_building_id != selected_id:
		building_ids.append(hovered_building_id)
	for building_id in building_ids:
		if building_id == -1:
			continue
		var center := renderer.get_building_screen_position(building_id)
		if center == Vector2(-1, -1):
			continue
		var radius := MicroCellRenderer.BUILDING_FENCE_RADIUS * padding
		for entry in renderer.buildings:
			if entry.get("id", -1) == building_id:
				var rect_size: Vector2i = entry.get("size", Vector2i(1, 1))
				if rect_size != Vector2i(1, 1):
					radius = maxf(radius, (Vector2(rect_size) * px).length() / 2.0 * padding)
				break
		var is_selected: bool = building_id == selected_id
		_add_halo(snapshot, center / px, radius / px, SelectionSnapshot3D.SELECTED if is_selected else SelectionSnapshot3D.HOVER)
		if is_selected:
			snapshot.selected_building_id = building_id
		else:
			snapshot.hovered_building_id = building_id
	var stone: Vector2i = renderer.get("_selected_stone_position")
	if stone != none and renderer.stone_positions.has(stone):
		_add_halo(snapshot, renderer.get_stone_screen_position(stone) / px, MicroCellRenderer.STONE_MAX_EXTENT * padding / px, SelectionSnapshot3D.SELECTED)
	var plant_type: int = renderer.get("_selected_individual_type")
	if plant_type != -1:
		var key: Vector3i = renderer.get("_selected_individual_key")
		var radius := 1.6 * padding
		# Centro: nel 2D l'anello sta sulla chioma (vista dall'alto); nel 3D l'alone va a terra, attorno al piede del tronco.
		var center := renderer.get_individual_screen_position(plant_type, key)
		if plant_type == GameTypes.WorldObjectType.TREE:
			center = renderer._compute_tree_visual(key, renderer._lot_extent_counts(plant_type))["ground"]
		if renderer.has_individual(plant_type, key):
			if plant_type == GameTypes.WorldObjectType.TREE:
				var visual: Dictionary = renderer._compute_tree_visual(key, renderer._lot_extent_counts(plant_type))
				radius = float(visual["canopy_radius"]) * padding
			elif plant_type == GameTypes.WorldObjectType.SHRUB:
				var visual: Dictionary = renderer._compute_shrub_visual(key, renderer._lot_extent_counts(plant_type))
				radius = (MicroCellRenderer.SHRUB_BLOB_MAX_DISTANCE_RATIO * float(visual["density_scale"])
					+ MicroCellRenderer.SHRUB_BLOB_MAX_RADIUS_RATIO * float(visual["size_multiplier"])) * padding
		_add_halo(snapshot, center / px, radius / px, SelectionSnapshot3D.SELECTED)
	# Mucchio a terra selezionato (2026-11-21): la selezione sta in GameScene, non nel renderer. Raggio della base della
	# sua misura (2026-11-29, Piles3D.GROUND_BASE_RADIUS, già in microcelle); un mucchio di sole carcasse resta col
	# raggio del 2D (GroundPileView._draw: sparpagliamento delle icone più 0,8 lati d'icona).
	var pile_id: int = _game.get("selected_ground_pile_id")
	if pile_id != -1:
		var pile := GroundPileService.find_by_id(_game.get("game_data"), pile_id)
		if pile != null and pile.macro_coords == coords:
			var icon_side := MicroCellRenderer.DEPOSIT_SITE_STORAGE_SQUARE_SIDE * GroundPileView.ICON_SCALE
			var pile_radius := (GroundPileView.SCATTER_RADIUS + icon_side * 0.8) * padding / px
			if not pile.resources.is_empty():
				pile_radius = float(Piles3D.GROUND_BASE_RADIUS[ground_pile_tier(pile)]) * padding
			_add_halo(snapshot, pile.get_position(), pile_radius, SelectionSnapshot3D.SELECTED)
	return snapshot


# Aree di lavoro mostrate dal 2D nella cella (WorkAreaOverlay e WorkAreaDragPreview nel container della cella), con gli
# stessi colori, bordi e riempimenti. Le loro etichette in spazio schermo (MapScreenLabels, un CanvasLayer che il 2D
# nascosto non spegne) seguirebbero la mappa 2D: le nasconde finché il 3D è acceso (set_2d_visible le rimette).
func work_areas(coords: Vector2i) -> WorkAreasSnapshot3D:
	var snapshot := WorkAreasSnapshot3D.new()
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	var game_data: GameData = GameSettings.active_game_data
	if cell == null or cell.container == null or game_data == null:
		return snapshot
	var by_id := {}
	for child in cell.container.get_children():
		if child is WorkAreaOverlay:
			var overlay := child as WorkAreaOverlay
			_hide_screen_labels(overlay)
			for area in overlay._areas_to_draw(game_data):
				var border := WorkAreaOverlay.BORDER_WIDTH
				var fill := WorkAreaOverlay.FILL_ALPHA
				if WorkAreaOverlay.pick_mode:
					border = WorkAreaOverlay.PICK_BORDER_WIDTH
					fill = WorkAreaOverlay.PICK_FILL_ALPHA
				elif area.id == WorkAreaOverlay.selected_area_id:
					border = WorkAreaOverlay.SELECTED_BORDER_WIDTH
				# Una zona sola anche se due overlay la disegnano (layer acceso + zona selezionata).
				if not by_id.has(area.id) or border > float(by_id[area.id]["border"]):
					by_id[area.id] = {"area": area, "border": border, "fill": fill}
		elif child is WorkAreaDragPreview:
			var preview := child as WorkAreaDragPreview
			_hide_screen_labels(preview)
			var rect: Rect2i = preview.get("_rect")
			if rect.size.x > 0 and rect.size.y > 0:
				snapshot.add(rect, WorkAreaDragPreview.PREVIEW_COLOR, WorkAreaOverlay.BORDER_WIDTH, WorkAreaOverlay.FILL_ALPHA,
					"%d×%d" % [rect.size.x, rect.size.y])
	for entry in by_id.values():
		var area: WorkArea = entry["area"]
		snapshot.add(area.rect, area.color, float(entry["border"]), float(entry["fill"]), area.name,
			PackedStringArray(WorkAreaOverlay.job_icon_keys(area)))
	return snapshot


# Cerchi di influenza mostrati dal 2D nella cella (InfluenceLayerOverlay e InfluenceFootprintOverlay nel container della
# cella), con gli stessi colori e trasparenze. La dissolvenza dell'impronta va a scatti di 1/FADE_STEPS: l'impronta
# della firma cambia una ventina di volte in 3 secondi, non a ogni fotogramma.
const INFLUENCE_FADE_STEPS := 20
# Territorio (2026-12-12, passo 3): geometria per cella, rifatta solo quando cambiano layer, tipo, edifici o
# allargamenti (VillageTerritoryService.get_change_key). coords -> {"key": [tipo, chiave], "geometry": InfluenceLayerOverlay.territory_geometry}.
var _territory_cache: Dictionary = {}

func influence(coords: Vector2i) -> InfluenceSnapshot3D:
	var snapshot := InfluenceSnapshot3D.new()
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.container == null:
		return snapshot
	_add_territory(snapshot, coords)
	var px := float(MicroCellRenderer.CELL_SIZE)
	for child in cell.container.get_children():
		if child.is_queued_for_deletion():
			continue
		if child is InfluenceLayerOverlay:
			var layer := child as InfluenceLayerOverlay
			var group := PackedVector3Array()
			for circle in (layer.get("_circles") as Array):
				var center: Vector2 = circle[0]
				group.append(Vector3(center.x / px, center.y / px, float(circle[1]) / px))
			snapshot.add(InfluenceFootprintOverlay.COLORS.get(layer.influence_type, Color.WHITE),
				InfluenceFootprintOverlay.FILL_ALPHA, 1.0, true, group)
		elif child is InfluenceFootprintOverlay:
			var footprint := child as InfluenceFootprintOverlay
			var fade := 1.0
			if not footprint.persistent:
				fade = clampf(float(footprint.get("_remaining")) / InfluenceFootprintOverlay.DURATION, 0.0, 1.0)
				fade = ceilf(fade * INFLUENCE_FADE_STEPS) / INFLUENCE_FADE_STEPS
			var center: Vector2 = footprint.get("_center")
			var radii: Dictionary = footprint.get("_radii_px")
			for influence_type in radii:
				snapshot.add(InfluenceFootprintOverlay.COLORS.get(influence_type, Color.WHITE),
					InfluenceFootprintOverlay.FILL_ALPHA * fade, fade, false,
					PackedVector3Array([Vector3(center.x / px, center.y / px, float(radii[influence_type]) / px)]))
	return snapshot


# Layer Influenza politica/culturale/religiosa acceso: il territorio del popolo su OGNI cella viva (non solo su quella
# corrente come l'overlay 2D), dalla stessa geometria del 2D. Il disagio resta ai cerchi letti dall'overlay.
func _add_territory(snapshot: InfluenceSnapshot3D, coords: Vector2i) -> void:
	var layer := MapLayerRegistry.get_layer(String(_game.get("_active_map_layer_id")))
	var params: Dictionary = layer.get("overlay_params", {})
	if not params.has("influence_type"):
		_territory_cache.erase(coords)
		return
	var type: int = int(params["influence_type"])
	var game_data: GameData = GameSettings.active_game_data
	if type == InfluenceService.InfluenceType.DISCOMFORT or game_data == null:
		_territory_cache.erase(coords)
		return
	var key := [type, VillageTerritoryService.get_change_key(game_data)]
	var entry: Dictionary = _territory_cache.get(coords, {})
	if entry.get("key", []) != key:
		entry = {"key": key, "geometry": InfluenceLayerOverlay.territory_geometry(type, coords, GameSettings.active_world, game_data)}
		_territory_cache[coords] = entry
	var geometry: Dictionary = entry["geometry"]
	snapshot.add_territory(InfluenceFootprintOverlay.COLORS.get(type, Color.WHITE), geometry["polygons"], geometry["outline"], geometry["consolidated"], key)


# Layer "Percorribilità" 🚧 (PathfindingDebugOverlay nel container della cella): impronta = versione della griglia del
# pathfinding se il layer è acceso nella cella, vuota se spento. Così i tratti si ricalcolano solo quando cambia.
func walkability_signature(coords: Vector2i) -> Array:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.container == null or cell.path_grid == null:
		return []
	for child in cell.container.get_children():
		if child is PathfindingDebugOverlay and not child.is_queued_for_deletion():
			return [cell.path_grid_version]
	return []


# Microcelle bloccate della cella, unite per riga come PathfindingDebugOverlay._draw (rettangoli alti una microcella).
func walkability_runs(coords: Vector2i) -> Array[Rect2i]:
	var runs: Array[Rect2i] = []
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.path_grid == null:
		return runs
	for y in range(World.HEIGHT):
		var run_start := -1
		for x in range(World.WIDTH + 1):
			var blocked := x < World.WIDTH and cell.path_grid.is_point_solid(Vector2i(x, y))
			if blocked and run_start == -1:
				run_start = x
			elif not blocked and run_start != -1:
				runs.append(Rect2i(run_start, y, x - run_start, 1))
				run_start = -1
	return runs


# Layer 🪤 Trappole e 💧 Copertura acqua (2026-11-29): l'overlay 2D acceso nella cella (TrapLayerOverlay o
# WaterCoverageOverlay, riconosciuti da layer_rects) tiene già i suoi rettangoli e la loro impronta; null se nessuno dei
# due è acceso lì.
func map_layer_rects_overlay(coords: Vector2i) -> Node2D:
	var cell: LiveMacroCell = (_game.get("live_cells") as Dictionary).get(coords)
	if cell == null or cell.container == null:
		return null
	for child in cell.container.get_children():
		if child.has_method("layer_rects") and not child.is_queued_for_deletion():
			return child
	return null


func _hide_screen_labels(owner: Node) -> void:
	var labels: Node = owner.get("_screen_labels")
	if labels is CanvasLayer and (labels as CanvasLayer).visible:
		(labels as CanvasLayer).visible = false
		_hidden_screen_labels.append(labels)


func _add_halo(snapshot: SelectionSnapshot3D, center: Vector2, radius: float, strength: float) -> void:
	snapshot.halo_centers.append(center)
	snapshot.halo_radii.append(radius)
	snapshot.halo_strengths.append(strength)


# Edificio sotto un punto della vista (microcelle): {"coords": Vector2i, "id": int}, vuoto se nessuno. Come
# GameScene._find_building_at_microcell: se ci sono due strati vince quello che non è un fondo percorribile.
func building_at(point: Vector2) -> Dictionary:
	var macro_world: World = _game.get("macro_world")
	if macro_world == null:
		return {}
	for coords in (_game.get("live_cells") as Dictionary):
		var local := point - cell_origin(coords)
		if local.x < 0.0 or local.y < 0.0 or local.x >= World.WIDTH or local.y >= World.HEIGHT:
			continue
		var lot := Vector2i(int(floor(local.x)), int(floor(local.y)))
		var ground: Building = null
		for building in macro_world.buildings:
			if building.is_demolished or not BuildingFootprint.covers(building, coords, lot):
				continue
			if building.rules != null and building.rules.walkable:
				ground = building
				continue
			return {"coords": coords, "id": building.id}
		if ground != null:
			return {"coords": coords, "id": ground.id}
		return {}
	return {}


# Anteprima del piazzamento (GameScene._building_ghost): il gioco la tiene già sotto il mouse a ogni fotogramma
# (posizione al centro del rettangolo, validità, rotazione col tasto R); qui solo letta. Il fantasma è figlio della scena
# di gioco, quindi la sua posizione su CELL_SIZE è già in coordinate della vista.
func placement_ghost() -> PlacementGhostSnapshot3D:
	var snapshot := PlacementGhostSnapshot3D.new()
	var px := float(MicroCellRenderer.CELL_SIZE)
	var ghost := _game.get("_building_ghost") as BuildingGhost
	var upgrade_coords := Vector2i(-1, -1)
	var center := Vector2.ZERO
	var size := Vector2.ZERO
	var door_offset := Vector2.INF
	if ghost != null and is_instance_valid(ghost):
		center = ghost.position / px
		size = ghost._footprint_rect_px / px
		if ghost._footprint_door_px != Vector2.INF:
			door_offset = ghost._footprint_door_px / px
	else:
		# Migliora (GameScene._upgrade_orientation_ghost): ferma sull'edificio di partenza, senza ingombro impostato;
		# il rettangolo si ricava dalle regole della destinazione con l'orientamento scelto, ancorato all'angolo
		# dell'edificio come in GameScene._is_upgrade_door_blocked.
		ghost = _game.get("_upgrade_orientation_ghost") as BuildingGhost
		var building := _game.get("_upgrade_orientation_building") as Building
		if ghost == null or not is_instance_valid(ghost) or building == null:
			return snapshot
		var target := BuildingUpgradeService.get_upgrade_rules(building)
		upgrade_coords = Vector2i(building.macro_x, building.macro_y)
		if target == null or not (_game.get("live_cells") as Dictionary).has(upgrade_coords):
			return snapshot
		size = Vector2(BuildingFootprint.size(target, ghost.rotation_dir))
		center = cell_origin(upgrade_coords) + Vector2(building.micro_x, building.micro_y) + size / 2.0
		if target.has_door:
			door_offset = BuildingFootprint.door_edge_offset(target, ghost.rotation_dir)
	if size.x <= 0.0 or size.y <= 0.0:
		size = Vector2.ONE
	for coords in (_game.get("live_cells") as Dictionary):
		if upgrade_coords.x >= 0 and coords != upgrade_coords:
			continue
		var origin := cell_origin(coords)
		var local := center - origin
		if local.x < 0.0 or local.y < 0.0 or local.x >= World.WIDTH or local.y >= World.HEIGHT:
			continue
		snapshot.active = true
		snapshot.type_name = ghost.building_type_name
		snapshot.coords = coords
		snapshot.origin = origin
		snapshot.rect = Rect2(local - size / 2.0, size)
		snapshot.door_direction = TentShapes.direction_vector(ghost.rotation_dir)
		# Guado di pietre: di traverso al ruscello sotto il mouse, come l'anteprima 2D (BuildingGhost).
		if ghost.building_type_name == BuildingModels3D.FORD_TYPE:
			snapshot.door_direction = ford_door(ghost._stream_crossing_angle)
			snapshot.ford_span = ghost._ford_span
		# Vallo e sentiero: la forma dai vicini dell'anteprima 2D; i pezzi sono già girati per lato (nord a -Z).
		if BuildingModels3D.is_composed_linear(ghost.building_type_name):
			snapshot.linear_mask = ghost._linear_mask
			snapshot.linear_outward = snapshot.door_direction
			snapshot.door_direction = Vector2(0.0, -1.0)
		# Cancello: sempre aperto come l'anteprima 2D, girato come in BuildingModels3D.build (GateShape.open_side).
		if ghost.building_type_name == BuildingModels3D.GATE_TYPE:
			snapshot.linear_mask = ghost._linear_mask
			snapshot.door_direction = GateShape.open_side(ghost._linear_mask, snapshot.door_direction)
		if door_offset != Vector2.INF:
			snapshot.door_offset = door_offset
		snapshot.buildable = ghost.is_buildable
		return snapshot
	return snapshot


# Spegne il movimento della camera 2D (tasti, bordo, rotella) mentre comanda il 3D.
func set_2d_camera_enabled(value: bool) -> void:
	var cam := _camera_2d()
	if cam != null:
		cam.set_process(value)
		cam.set_process_unhandled_input(value)
		# Tornando al 2D la tela del mondo torna quella della camera (align_2d_pointer l'aveva spostata).
		if value:
			cam.force_update_scroll()
