class_name RockOutcropService
extends RefCounted

# Affioramento di rocce (2026-12-13, richiesta utente — Pitture rupestri, Roccia dipinta): un edificio che È un gruppo di
# rocce intere attaccate (BuildingRules.rock_outcrop_min_rocks > 0), forma irregolare (Building.rock_cells, dentro
# BuildingFootprint.cells_of come le celle in più di un campo). Funzioni senza stato:
# - collect_group: il gruppo che prenderebbe un clic su una roccia (piazzamento e anteprima);
# - register/unregister: il registro delle rocce protette (MacroCellState.outcrop_rocks, solo in memoria);
# - is_outcrop_rock: la domanda della cava e dello sgombero ("questa roccia si può estrarre?").

# Gli 8 vicini (anche in diagonale), lati prima: a parità di passi il gruppo cresce prima di lato che di sbieco.
const NEIGHBORS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
]
const MICROCELLS_PER_SIDE := 100


static func is_outcrop_type(rules: BuildingRules) -> bool:
	return rules != null and rules.rock_outcrop_min_rocks > 0


# true se in `position` c'è una roccia intera: in piedi e mai toccata dalla cava (quindi anche senza sassi di scarto).
static func is_intact_rock(macro_state: MacroCellState, position: Vector2i) -> bool:
	return RockStoneService.is_standing_rock(macro_state, position) \
		and not macro_state.quarried_stone_by_position.has(position)


# Il gruppo di rocce che prende un clic su `start`: rocce intere attaccate (8 vicini), in ordine di passi dalla roccia
# cliccata, fino a `max_rocks`; `occupied` (Dictionary di Vector2i, basta .has()) = microcelle con già un edificio, saltate.
# La prima è sempre `start`. Vuoto se `start` non è una roccia intera libera. Chi chiama controlla il minimo.
static func collect_group(macro_state: MacroCellState, start: Vector2i, max_rocks: int, occupied: Variant = null) -> Array[Vector2i]:
	var group: Array[Vector2i] = []
	if macro_state == null or not _is_eligible(macro_state, start, occupied):
		return group
	var visited := {start: true}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size() and group.size() < max_rocks:
		var current := queue[head]
		head += 1
		group.append(current)
		for offset in NEIGHBORS:
			var next := current + offset
			if visited.has(next) or not _inside(next):
				continue
			visited[next] = true
			if _is_eligible(macro_state, next, occupied):
				queue.append(next)
	return group


static func _is_eligible(macro_state: MacroCellState, position: Vector2i, occupied: Variant) -> bool:
	if occupied != null and occupied.has(position):
		return false
	return _inside(position) and is_intact_rock(macro_state, position)


static func _inside(position: Vector2i) -> bool:
	return position.x >= 0 and position.y >= 0 and position.x < MICROCELLS_PER_SIDE and position.y < MICROCELLS_PER_SIDE


# Segna le rocce dell'edificio come protette (piazzamento del cantiere, caricamento).
static func register(world: World, building: Building) -> void:
	var state := _state_of(world, building)
	if state == null:
		return
	for rock in building.rock_cells:
		state.outcrop_rocks[rock] = building.id


# Le libera (edificio tolto dal mondo: oggi solo un cantiere annullato, la roccia dipinta finita non si demolisce).
static func unregister(world: World, building: Building) -> void:
	var state := _state_of(world, building)
	if state == null:
		return
	for rock in building.rock_cells:
		if int(state.outcrop_rocks.get(rock, -1)) == building.id:
			state.outcrop_rocks.erase(rock)


# Affioramento dipinto vivo (2026-12-13): finito e con Integrità almeno rules.rock_outcrop_alive_ratio (pitture non
# sbiadite oltre metà). Solo così dà coesione a fine anno e ispira chi passa.
static func is_alive(building: Building) -> bool:
	if building == null or building.rules == null or building.rock_cells.is_empty():
		return false
	if not building.is_complete or building.is_demolished or building.rules.max_durability <= 0:
		return false
	return building.current_durability / float(building.rules.max_durability) >= building.rules.rock_outcrop_alive_ratio


# true se la roccia in `position` fa parte di un affioramento dipinto (o del suo cantiere): non si estrae.
static func is_outcrop_rock(macro_state: MacroCellState, position: Vector2i) -> bool:
	return macro_state != null and macro_state.outcrop_rocks.has(position)


static func _state_of(world: World, building: Building) -> MacroCellState:
	if world == null or building == null or building.rock_cells.is_empty():
		return null
	return world.get_cell_state_at(building.macro_x, building.macro_y)
