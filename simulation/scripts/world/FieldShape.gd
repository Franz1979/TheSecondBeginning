class_name FieldShape
extends RefCounted

# Disegno del Campo con capanno (2026-11-15, richiesta utente — ramo piante, campi), vista dall'alto: un solo disegno per
# mappa (MicroCellRenderer._draw_buildings), anteprima di piazzamento (BuildingGhost) e icona della barra (FieldIcon).
# Microcelle del campo in coordinate di griglia NON ruotate, (0,0) = il capanno nell'angolo; la rotazione scelta al
# piazzamento gira tutto attorno al centro, così il capanno finisce nell'angolo voluto. Oggi le microcelle sono sempre il
# 3×3 di base (BASE_CELLS); con gli appezzamenti arriverà la forma vera (`cells`) e recinto e terra la seguiranno da soli:
# - terra dissodata a solchi su ogni microcella coltivata;
# - capanno piccolo (attrezzeria: bastoni da scavo e falcetti) sulla microcella (0,0);
# - recinto di pali e rami lungo il bordo vero: un tratto su ogni lato di microcella che non confina con un'altra del campo;
# - cancellino sul lato nord della microcella accanto al capanno (sempre bordo: nulla sta sopra la riga del capanno).
# `center`: centro del rettangolo 3×3 nello spazio del canvas; `scale`: pixel per unità (1.0 sulla mappa: 10 px a cella).

const TYPE := "field"
# Appezzamento (2026-11-15): l'edificio 1×1 che, finito, entra nel campo (BuildingLifecycleService.merge_field_plot).
const PLOT_TYPE := "field_plot"
const CELL := 10.0
const SHED_CELL := Vector2i(0, 0)
const GATE_CELL := Vector2i(1, 0)
const BASE_SIZE := Vector2i(3, 3)

const SOIL := Color(0.30, 0.22, 0.14, 1.0)
const FURROW := Color(0.21, 0.15, 0.09, 1.0)
const SHED_FLOOR := Color(0.42, 0.33, 0.22, 1.0)
const WOOD := Color(0.55, 0.38, 0.20, 1.0)
const WOOD_DARK := Color(0.36, 0.24, 0.12, 1.0)
const WOOD_LIGHT := Color(0.70, 0.52, 0.30, 1.0)
const STRAW := Color(0.80, 0.70, 0.42, 1.0)
const STRAW_DARK := Color(0.62, 0.52, 0.30, 1.0)
const STONE := Color(0.62, 0.61, 0.58, 1.0)
const FENCE_INSET := 0.6
# Prato da foraggio (2026-12-02): erba al posto della terra a solchi, recinto di soli bastoni piantati, capanno di frasche.
const MEADOW_TYPE := "hay_meadow"
const MEADOW_GRASS := Color(0.40, 0.55, 0.24, 1.0)
const MEADOW_GRASS_DARK := Color(0.30, 0.44, 0.17, 1.0)
const MEADOW_GRASS_LIGHT := Color(0.55, 0.66, 0.32, 1.0)
const MEADOW_STAKE_STEP := 1.25
const BRANCH_ROOF := Color(0.45, 0.40, 0.24, 1.0)
const BRANCH_ROOF_DARK := Color(0.33, 0.28, 0.16, 1.0)


# Campo generico (2026-12-02, richiesta utente — Prato da foraggio): è "un campo" ogni edificio coltivato che si allarga
# con gli appezzamenti (BuildingRules.field_max_side > 0), non solo il tipo "field". La misura di base è il suo footprint.
static func is_field(building: Building) -> bool:
	return building != null and is_field_rules(building.rules)


static func is_field_rules(rules: BuildingRules) -> bool:
	return rules != null and rules.field_max_side > 0 and rules.cultivation_lots > 0


static func is_field_type(building_type_name: String) -> bool:
	return is_field_rules(BuildingCalculator.get_building_rules(building_type_name))


# Disegno di un campo qualunque per tipo (mappa, anteprima, icona): misura dal footprint, il prato col suo stile.
static func draw_type(
	canvas: CanvasItem, building_type_name: String, center: Vector2, direction: GameTypes.Direction = GameTypes.Direction.SOUTH,
	invalid: bool = false, scale: float = 1.0, cells: Array[Vector2i] = []
) -> void:
	var rules := BuildingCalculator.get_building_rules(building_type_name)
	var size := rules.footprint if rules != null and rules.footprint != Vector2i.ZERO else BASE_SIZE
	draw(canvas, center, direction, invalid, scale, cells, size, building_type_name == MEADOW_TYPE)


# Misura del rettangolo di base del campo (il 3×3 del campo; BASE_SIZE se l'edificio non ha scheda).
static func base_size_of(building: Building) -> Vector2i:
	if building == null or building.rules == null or building.rules.footprint == Vector2i.ZERO:
		return BASE_SIZE
	return building.rules.footprint


# Microcelle del campo nella macrocella (2026-11-15, passo 2b — lotti): le celle di base girate come il disegno (stessa
# rotazione attorno al centro del 3×3, Building.rotation), dall'ancora in alto a sinistra. Senza il capanno se
# `include_shed` è false (i lotti coltivati).
static func world_cells(building: Building, include_shed: bool = false) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var turns := posmod(int(building.rotation) - int(GameTypes.Direction.SOUTH), 4)
	var size := base_size_of(building)
	var center := Vector2i(building.micro_x, building.micro_y) + size / 2
	for cell in base_cells_of(building):
		if cell == SHED_CELL and not include_shed:
			continue
		var offset := cell - size / 2
		for i in range(turns):
			offset = Vector2i(-offset.y, offset.x)
		result.append(center + offset)
	return result


# Tutte le microcelle del campo nella macrocella, capanno compreso (2026-11-15, appezzamenti): il 3×3 e gli appezzamenti
# entrati (Building.field_extra_cells).
static func field_cells(building: Building) -> Array[Vector2i]:
	return world_cells(building, true)


# Celle del campo in coordinate di griglia NON ruotate (2026-11-15, appezzamenti): il 3×3 di base più gli appezzamenti
# entrati. È la forma che il disegno (draw, `cells`) segue col recinto.
static func base_cells_of(building: Building) -> Array[Vector2i]:
	var cells := base_cells(base_size_of(building))
	if building != null:
		for cell in building.field_extra_cells:
			if not cells.has(cell):
				cells.append(cell)
	return cells


# Inverso di world_cells (2026-11-15, appezzamenti): la microcella `microcell` della macrocella nelle coordinate di griglia
# NON ruotate del campo, (0,0) = il capanno; fuori dal 3×3 continua (es. (4,4) = l'angolo opposto del quadrato 5×5).
static func base_cell_of(building: Building, microcell: Vector2i) -> Vector2i:
	var turns := posmod(int(building.rotation) - int(GameTypes.Direction.SOUTH), 4)
	var size := base_size_of(building)
	var center := Vector2i(building.micro_x, building.micro_y) + size / 2
	var offset := microcell - center
	for i in range(turns):
		offset = Vector2i(offset.y, -offset.x)
	return offset + size / 2


static func base_cells(size: Vector2i = BASE_SIZE) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in range(size.y):
		for x in range(size.x):
			cells.append(Vector2i(x, y))
	return cells


static func draw(
	canvas: CanvasItem, center: Vector2, direction: GameTypes.Direction = GameTypes.Direction.SOUTH, invalid: bool = false,
	scale: float = 1.0, cells: Array[Vector2i] = [], base_size: Vector2i = BASE_SIZE, meadow: bool = false
) -> void:
	var field_cells := cells if not cells.is_empty() else base_cells(base_size)
	var lookup: Dictionary = {}
	for cell in field_cells:
		lookup[cell] = true
	var angle := float(int(direction) - int(GameTypes.Direction.SOUTH)) * PI / 2.0
	canvas.draw_set_transform(center, angle, Vector2.ONE)
	var tint := func(color: Color) -> Color: return PlaceholderBuildingShapes.INVALID_TINT if invalid else color
	# Origine della griglia: angolo in alto a sinistra del 3×3 di base, centrato.
	var origin := -Vector2(base_size) * CELL * 0.5 * scale
	var corner := func(cell: Vector2i) -> Vector2: return origin + Vector2(cell) * CELL * scale
	var w := func(width: float) -> float: return width * scale
	if meadow:
		_draw_meadow(canvas, field_cells, lookup, corner, scale, tint)
		canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	# Terra e solchi.
	for cell in field_cells:
		var top_left: Vector2 = corner.call(cell)
		if cell == SHED_CELL:
			canvas.draw_rect(Rect2(top_left, Vector2.ONE * CELL * scale), tint.call(SHED_FLOOR))
			continue
		canvas.draw_rect(Rect2(top_left, Vector2.ONE * CELL * scale), tint.call(SOIL))
		for i in range(3):
			var y := (2.2 + float(i) * 2.8) * scale
			canvas.draw_line(top_left + Vector2(w.call(1.0), y), top_left + Vector2(w.call(CELL - 1.0), y + w.call(0.15)),
				tint.call(FURROW), w.call(0.4), true)
	_draw_shed(canvas, corner.call(SHED_CELL), scale, tint)
	_draw_fence(canvas, field_cells, lookup, corner, scale, tint)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# Prato da foraggio (2026-12-02): erba con qualche ciuffo (posizioni fisse per cella), capanno di frasche sulla cella
# (0,0) e recinto di bastoni piantati fitti su ogni lato che dà fuori, senza cancellino.
static func _draw_meadow(canvas: CanvasItem, cells: Array[Vector2i], lookup: Dictionary, corner: Callable, scale: float, tint: Callable) -> void:
	for cell in cells:
		var top_left: Vector2 = corner.call(cell)
		canvas.draw_rect(Rect2(top_left, Vector2.ONE * CELL * scale), tint.call(SHED_FLOOR if cell == SHED_CELL else MEADOW_GRASS))
		if cell == SHED_CELL:
			continue
		for i in range(5):
			var h := absi(hash(Vector3i(cell.x, cell.y, i)))
			var tuft := top_left + Vector2(1.2 + float(h % 76) / 10.0, 1.2 + float((h / 76) % 76) / 10.0) * scale
			var color: Color = MEADOW_GRASS_DARK if i % 2 == 0 else MEADOW_GRASS_LIGHT
			canvas.draw_line(tuft, tuft + Vector2(-0.4, -1.0) * scale, tint.call(color), 0.25 * scale, true)
			canvas.draw_line(tuft, tuft + Vector2(0.4, -1.1) * scale, tint.call(color), 0.25 * scale, true)
	_draw_meadow_shed(canvas, corner.call(SHED_CELL), scale, tint)
	var inset := FENCE_INSET * scale
	var size := CELL * scale
	var stakes: Dictionary = {}
	for cell in cells:
		var top_left: Vector2 = corner.call(cell)
		var sides := [
			[cell + Vector2i(0, -1), top_left + Vector2(0.0, inset), top_left + Vector2(size, inset)],
			[cell + Vector2i(1, 0), top_left + Vector2(size - inset, 0.0), top_left + Vector2(size - inset, size)],
			[cell + Vector2i(0, 1), top_left + Vector2(0.0, size - inset), top_left + Vector2(size, size - inset)],
			[cell + Vector2i(-1, 0), top_left + Vector2(inset, 0.0), top_left + Vector2(inset, size)],
		]
		for side: Array in sides:
			if lookup.has(side[0]):
				continue
			var a: Vector2 = side[1]
			var b: Vector2 = side[2]
			var count := int(round(CELL / MEADOW_STAKE_STEP))
			for i in range(count + 1):
				var point := a.lerp(b, float(i) / float(count))
				stakes[point.round()] = point
	for stake in stakes.values():
		canvas.draw_circle(stake, 0.38 * scale, tint.call(WOOD_DARK))


# Capanno del prato: più piccolo di quello del campo, tetto di frasche a una falda su quattro pali, un falcetto appoggiato.
static func _draw_meadow_shed(canvas: CanvasItem, top_left: Vector2, scale: float, tint: Callable) -> void:
	var p := func(x: float, y: float) -> Vector2: return top_left + Vector2(x, y) * scale
	canvas.draw_rect(Rect2(p.call(2.6, 2.8), Vector2(4.8, 4.2) * scale), tint.call(BRANCH_ROOF))
	for i in range(4):
		var y := 3.4 + float(i) * 1.0
		canvas.draw_line(p.call(2.9, y), p.call(7.1, y + 0.2), tint.call(BRANCH_ROOF_DARK), 0.3 * scale, true)
	for post in [Vector2(2.6, 2.8), Vector2(7.4, 2.8), Vector2(2.6, 7.0), Vector2(7.4, 7.0)]:
		canvas.draw_circle(p.call(post.x, post.y), 0.45 * scale, tint.call(WOOD_DARK))
	canvas.draw_line(p.call(4.0, 8.6), p.call(5.8, 7.9), tint.call(WOOD), 0.35 * scale, true)
	canvas.draw_arc(p.call(6.1, 7.4), 0.8 * scale, -PI * 0.9, PI * 0.1, 6, tint.call(STONE), 0.35 * scale, true)


# Capanno: quattro pali agli angoli, tetto di paglia a due falde, un bastone da scavo e un falcetto appoggiati.
static func _draw_shed(canvas: CanvasItem, top_left: Vector2, scale: float, tint: Callable) -> void:
	var p := func(x: float, y: float) -> Vector2: return top_left + Vector2(x, y) * scale
	var roof := Rect2(p.call(2.0, 2.2), Vector2(6.0, 5.2) * scale)
	canvas.draw_rect(roof, tint.call(STRAW))
	canvas.draw_line(p.call(5.0, 2.4), p.call(5.0, 7.2), tint.call(STRAW_DARK), 0.4 * scale, true)
	for post in [Vector2(2.0, 2.2), Vector2(8.0, 2.2), Vector2(2.0, 7.4), Vector2(8.0, 7.4)]:
		canvas.draw_circle(p.call(post.x, post.y), 0.5 * scale, tint.call(WOOD_DARK))
	# Bastone da scavo (manico con la pietra) e falcetto, appoggiati sotto la gronda.
	canvas.draw_line(p.call(3.0, 8.6), p.call(5.4, 7.9), tint.call(WOOD), 0.35 * scale, true)
	canvas.draw_circle(p.call(3.1, 8.6), 0.4 * scale, tint.call(STONE))
	canvas.draw_line(p.call(6.0, 8.8), p.call(7.6, 8.1), tint.call(WOOD), 0.35 * scale, true)
	canvas.draw_arc(p.call(7.9, 7.6), 0.8 * scale, -PI * 0.9, PI * 0.1, 6, tint.call(STONE), 0.35 * scale, true)


# Recinto: un tratto (due rami) su ogni lato di microcella che dà fuori dal campo, pali agli angoli; sul lato nord della
# microcella accanto al capanno il cancellino al posto dei rami.
static func _draw_fence(canvas: CanvasItem, cells: Array[Vector2i], lookup: Dictionary, corner: Callable, scale: float, tint: Callable) -> void:
	var inset := FENCE_INSET * scale
	var size := CELL * scale
	var stakes: Dictionary = {}
	for cell in cells:
		var top_left: Vector2 = corner.call(cell)
		# [vicino, inizio, fine] del lato, rientrati verso l'interno del campo.
		var sides := [
			[cell + Vector2i(0, -1), top_left + Vector2(0.0, inset), top_left + Vector2(size, inset)],
			[cell + Vector2i(1, 0), top_left + Vector2(size - inset, 0.0), top_left + Vector2(size - inset, size)],
			[cell + Vector2i(0, 1), top_left + Vector2(0.0, size - inset), top_left + Vector2(size, size - inset)],
			[cell + Vector2i(-1, 0), top_left + Vector2(inset, 0.0), top_left + Vector2(inset, size)],
		]
		for side_index in range(sides.size()):
			var side: Array = sides[side_index]
			if lookup.has(side[0]):
				continue
			var a: Vector2 = side[1]
			var b: Vector2 = side[2]
			var along := (b - a).normalized()
			if cell == GATE_CELL and side_index == 0:
				_draw_gate(canvas, a, b, scale, tint)
			else:
				var across := along.orthogonal() * 0.35 * scale
				canvas.draw_line(a + across, b + across, tint.call(WOOD), 0.3 * scale, true)
				canvas.draw_line(a - across, b - across, tint.call(WOOD), 0.3 * scale, true)
			stakes[a.round()] = a
			stakes[b.round()] = b
			stakes[((a + b) * 0.5).round()] = (a + b) * 0.5
	for stake in stakes.values():
		canvas.draw_circle(stake, 0.55 * scale, tint.call(WOOD_DARK))


# Cancellino: due ante di assi chiare con una traversa, pali più grossi ai lati.
static func _draw_gate(canvas: CanvasItem, a: Vector2, b: Vector2, scale: float, tint: Callable) -> void:
	var along := (b - a)
	var gate_a := a + along * 0.3
	var gate_b := a + along * 0.7
	var middle := (gate_a + gate_b) * 0.5
	var across := along.normalized().orthogonal() * 0.35 * scale
	# Rami del recinto fino al cancello, da tutte e due le parti.
	for segment in [[a, gate_a], [gate_b, b]]:
		canvas.draw_line(segment[0] + across, segment[1] + across, tint.call(WOOD), 0.3 * scale, true)
		canvas.draw_line(segment[0] - across, segment[1] - across, tint.call(WOOD), 0.3 * scale, true)
	for leaf in [[gate_a, middle - along.normalized() * 0.2 * scale], [middle + along.normalized() * 0.2 * scale, gate_b]]:
		canvas.draw_line(leaf[0], leaf[1], tint.call(WOOD_LIGHT), 0.9 * scale, true)
	canvas.draw_circle(gate_a, 0.75 * scale, tint.call(WOOD_DARK))
	canvas.draw_circle(gate_b, 0.75 * scale, tint.call(WOOD_DARK))
