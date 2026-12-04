class_name ResourceGrowthService
extends RefCounted

const GROWABLE_TYPES := [
	GameTypes.WorldObjectType.GRASS,
	GameTypes.WorldObjectType.TREE,
	GameTypes.WorldObjectType.SHRUB,
]

# Semina dai vicini (2026-12-02, richiesta utente): vedi _grow_resource_in_cell. Solo celle accese; le confinanti si
# leggono anche spente. L'erba resta fuori (non ha lotti rivendicati e c'è quasi ovunque).
const NEIGHBOR_SEED_RAIN_ENABLED := true
const NEIGHBOR_SEED_MICROCELLS := 10
const NEIGHBOR_SEED_TYPES := [GameTypes.WorldObjectType.TREE, GameTypes.WorldObjectType.SHRUB]
# Distanza del punto d'ingresso dal bordo e margine dagli angoli, in microcelle.
const NEIGHBOR_SEED_EDGE_INSET := 2
const NEIGHBOR_SEED_CORNER_MARGIN := 20


func grow_resources(world: World, game_data: GameData) -> void:
	# Growth deliberately reverses the shared ascending-succession order (used as-is by
	# encroachment/migration/mortality): each type's growth is capped by empty_space read
	# fresh at call time, so whichever type grows first claims the cell's freed space first.
	# Highest succession (TREE) goes first here so the climax type gets first claim on newly
	# freed space, matching real succession (mature stands hold ground rather than losing it
	# back to pioneer species every year). Temporary fix — will need rethinking once growth
	# moves to day-granularity/seasons.
	var ordered_types := ResourceCalculator.get_types_ordered_by_succession(GROWABLE_TYPES)
	ordered_types.reverse()

	var current_absolute_day := game_data.get_absolute_day()
	for state: MacroCellState in LODOrchestrator.engine_states(world):
		var cell := world.get_cell_at(state.x, state.y)
		if cell == null:
			continue

		for resource_type in ordered_types:
			_grow_resource_in_cell(world, cell, state, resource_type, current_absolute_day)


func _grow_resource_in_cell(
	world: World,
	cell: MacroCellData,
	state: MacroCellState,
	resource_type: GameTypes.WorldObjectType,
	current_absolute_day: int
) -> void:
	var current_space: int = state.get_dedicated_space(resource_type)

	#print("DEBUG growth cella (", cell.x, ",", cell.y, ") current_space=", current_space)

	var growth_rate := ResourceCalculator.get_growth_rate(
		resource_type,
		cell.terrain_base,
		cell.biome,
		cell.coast_type
	)
	#print("DEBUG growth_rate=", growth_rate)
	if growth_rate <= 0.0:
		return

	growth_rate *= state.get_active_growth_multiplier(current_absolute_day)

	var empty_space: int = state.get_empty_space()
	var max_reachable_space: int = current_space + empty_space
	#print("DEBUG empty_space=", empty_space, " max_reachable=", max_reachable_space)
	if max_reachable_space <= 0:
		return

	var new_space_float: float = current_space + growth_rate * current_space * (1.0 - float(current_space) / float(max_reachable_space))
	var new_space: int = int(round(min(new_space_float, max_reachable_space)))
	#print("DEBUG new_space_float=", new_space_float, " new_space=", new_space)

	# Floor di ricrescita minima ("seed rain"): la logistica pura sopra resta a 0 per sempre una
	# volta che current_space tocca 0 (proporzionale a se stessa). Banche di semi/radici residue
	# garantiscono almeno 1 microcella equivalente di ricrescita per checkpoint quando c'è ancora
	# spazio libero — ma SOLO se questa cella ha già ospitato questa risorsa in passato
	# (has_ever_grown): una radura mai popolata dal world generator deve poter restare a 0
	# all'infinito, il floor non deve mai crearla dal nulla. Si applica dopo il gate di idoneità
	# bioma/terrain sopra (growth_rate <= 0.0 già uscito) e non supera mai lo spazio libero
	# (max_reachable_space): max(), mai addizione, così non gonfia una crescita già sana.
	if state.has_resource_ever_grown(resource_type):
		var floor_space: int = min(1, max_reachable_space - current_space)
		if floor_space > 0 and (new_space - current_space) < floor_space:
			new_space = current_space + floor_space
	elif NEIGHBOR_SEED_RAIN_ENABLED and current_space == 0 and NEIGHBOR_SEED_TYPES.has(resource_type):
		# Semina dai vicini (2026-12-02, richiesta utente): l'unica eccezione al "mai dal nulla" sopra — una cella che non
		# ha MAI avuto alberi/arbusti li riceve una volta sola, NEIGHBOR_SEED_MICROCELLS insieme, se una confinante ne ha;
		# dall'anno dopo has_ever_grown è acceso e valgono la crescita normale e il floor. Il punto d'ingresso fa nascere
		# il boschetto contro il bordo verso quella confinante (IndividualVegetationService).
		var origin: Variant = _neighbor_seed_origin(world, cell, state, resource_type)
		if origin != null:
			new_space = min(NEIGHBOR_SEED_MICROCELLS, max_reachable_space)
			state.neighbor_seed_origins[resource_type] = origin

	var max_density := ResourceCalculator.get_max_density(
		resource_type,
		cell.terrain_base,
		cell.biome,
		cell.coast_type
	)
	var new_quantity: int = int(round(new_space * max_density))
	#print("DEBUG new_quantity=", new_quantity)

	#if DebugLogging.ENABLED and cell.x == 50 and cell.y == 50:
	#	print("[GROWTH 50,50] %s: space %d -> %d | quantity -> %d" % [
	#		GameTypes.WorldObjectType.keys()[resource_type], current_space, new_space, new_quantity
	#	])

	var subtype_weights := ResourceCalculator.get_biome_weighted_subtype_composition(resource_type, state, cell.biome)
	# Composizione locale interamente a zero (tipico di una cella che riparte dal floor sopra,
	# dopo essere stata svuotata su tutti i sottotipi): nessuna proporzione locale da cui pesare
	# la ripartizione. Ricade sugli stessi pesi initial_ratio_by_biome usati alla generazione del
	# mondo, invece di lasciare dedicated_space e subtype_composition disallineati (vedi
	# ResourceCalculator.get_initial_ratio_subtype_weights). Se resource_type non ha sottotipi
	# (es. GRASS) get_initial_ratio_subtype_weights torna {} e il comportamento resta invariato.
	if subtype_weights.is_empty() and new_space > current_space:
		subtype_weights = ResourceCalculator.get_initial_ratio_subtype_weights(resource_type, cell.biome)
	var gain_split := state.apply_subtype_space_delta(resource_type, new_space - current_space, subtype_weights)
	_apply_age_band_gains(resource_type, state, gain_split)
	state.set_dedicated_space(resource_type, new_space)
	state.set_resource_quantity(resource_type, new_quantity)


# Punto d'ingresso (microcella) per la semina dai vicini: verso la confinante N/S/E/O con più spazio di `resource_type`,
# a NEIGHBOR_SEED_EDGE_INSET dal bordo, in un punto del lato fissato dal micro_seed (uguale per alberi e arbusti, così
# arrivano insieme come un boschetto misto). null se nessuna confinante ne ha.
func _neighbor_seed_origin(world: World, cell: MacroCellData, state: MacroCellState, resource_type: GameTypes.WorldObjectType) -> Variant:
	var best_offset := Vector2i.ZERO
	var best_space := 0
	for offset: Vector2i in ResourceMigrationService.NEIGHBOR_OFFSETS:
		var neighbor_state := world.get_cell_state_at(cell.x + offset.x, cell.y + offset.y)
		if neighbor_state == null:
			continue
		var space := neighbor_state.get_dedicated_space(resource_type)
		if space > best_space:
			best_space = space
			best_offset = offset
	if best_space <= 0:
		return null
	var span: int = World.WIDTH - 2 * NEIGHBOR_SEED_CORNER_MARGIN
	var along: int = NEIGHBOR_SEED_CORNER_MARGIN + absi(hash(str(state.micro_seed) + "_seed_edge")) % span
	if best_offset.y < 0:
		return Vector2i(along, NEIGHBOR_SEED_EDGE_INSET)
	if best_offset.y > 0:
		return Vector2i(along, World.HEIGHT - 1 - NEIGHBOR_SEED_EDGE_INSET)
	if best_offset.x > 0:
		return Vector2i(World.WIDTH - 1 - NEIGHBOR_SEED_EDGE_INSET, along)
	return Vector2i(NEIGHBOR_SEED_EDGE_INSET, along)


# Le nuove unità di crescita sono sempre "nate" quest'anno (età 0): finiscono per intero in
# YOUNG, mai spostando individui già maturi — solo per i sottotipi con track_age_bands=true
# (oggi solo SHRUB), no-op per gli altri.
func _apply_age_band_gains(resource_type: GameTypes.WorldObjectType, state: MacroCellState, split: Dictionary) -> void:
	for subtype_name in split.keys():
		var rule := ResourceCalculator.get_subtype_rule(resource_type, subtype_name)
		if rule == null or not rule.track_age_bands:
			continue
		state.add_age_band_gain(resource_type, subtype_name, int(split[subtype_name]))
