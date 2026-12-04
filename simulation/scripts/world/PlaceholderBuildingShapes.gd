class_name PlaceholderBuildingShapes
extends RefCounted

# Disegni PROVVISORI degli edifici segnaposto (2026-09-26, richiesta utente — graticcio, affumicatoio, sepoltura,
# vallo di terra: esistono solo nell'albero delle idee e nella barra di costruzione, senza ricette né funzioni).
# Un solo disegno condiviso da mappa (MicroCellRenderer._draw_buildings), anteprima di piazzamento
# (BuildingGhost) e icona della barra (le *Icon.gd di questi tipi), invece di tre copie. Tutti senza porta
# (has_door = false): nessuna rotazione.
#
# draw(canvas, type, center, invalid, scale): `center` è il centro della microcella nello spazio del canvas,
# `scale` = pixel per unità di disegno (1.0 sulla mappa: una microcella = 10 px); `invalid` = anteprima su una
# posizione non edificabile (tinta rossastra semitrasparente, come le altre sagome di BuildingGhost).

# "clothing_hut" non è più qui (2026-10-20): sulla mappa e nell'anteprima usa ClothingHutShape (vista dall'alto); il suo ramo
# di draw() resta per la sola icona della barra (ClothingHutIcon, vista di fronte). Lo stesso per "smokehouse" (2026-10-23):
# mappa e anteprima con SmokehouseShape, qui solo l'icona (SmokehouseIcon).
# Lo stesso per "drying_rack" (2026-10-31): mappa e anteprima con DryingRackShape, qui solo l'icona (DryingRackIcon).
const TYPES: Array[String] = ["burial", "earthwork", "stacked_stones", "rubble", "teaching_stump", "waste_pit", "stone_ford",
	"rabbit_hutch", "chicken_coop", "small_granary", "farmer_hut", "trial_garden", "clay_oven", "field_plot", "spinning_hut",
	"domestication_pen", "stable", "hay_meadow_plot"]

# Stalla (2026-11-19, richiesta utente), 4x3 vista dall'alto: x da -20 a 20, y da -15 a 15. Dietro (nord) la stalla
# coperta, davanti (sud) il cortile. Il segno della specie tenuta sta su una tavoletta sulla falda sud (draw_species_sign).
const STABLE_ROOF_RECT := Rect2(-19.4, -14.4, 38.8, 18.4)
const STABLE_RIDGE_Y: float = -5.2
const STABLE_WALL_DEPTH: float = 1.2
const STABLE_DOOR_RECT := Rect2(-3.2, 3.4, 6.4, 1.9)
const STABLE_YARD_RECT := Rect2(-19.4, 5.2, 38.8, 9.2)
const STABLE_TROUGH_RECT := Rect2(-17.4, 5.9, 9.0, 1.6)
const STABLE_GATE_HALF_WIDTH: float = 2.6
const STABLE_YARD := Color(0.56, 0.45, 0.31, 1.0)
const STABLE_DUNG_COLOR := Color(0.30, 0.22, 0.12, 1.0)
const STABLE_STRAW_BITS: Array[Vector2] = [Vector2(-12.0, 9.0), Vector2(-7.5, 11.6), Vector2(-3.0, 8.4), Vector2(2.5, 10.8),
	Vector2(6.8, 7.6), Vector2(10.4, 11.2), Vector2(14.6, 8.8), Vector2(-15.6, 12.2), Vector2(0.4, 12.6)]
const STABLE_DUNG: Array[Vector2] = [Vector2(-9.6, 12.4), Vector2(4.6, 12.2), Vector2(12.2, 9.6), Vector2(-4.8, 10.0)]
const STABLE_SIGN_RECT := Rect2(8.4, -3.6, 8.4, 6.0)
const STABLE_SIGN_BOARD := Color(0.76, 0.62, 0.42, 1.0)
# Sagome di fianco, rivolte a destra: colore, semiassi del corpo, zampe, testa, segno particolare.
const STABLE_SIGN_ANIMALS := {
	"goat": {"color": Color(0.55, 0.45, 0.35), "rx": 1.7, "ry": 0.85, "leg": 1.1, "head": 0.55, "feature": "horns"},
	"sheep": {"color": Color(0.93, 0.91, 0.84), "rx": 1.9, "ry": 1.15, "leg": 0.8, "head": 0.5, "feature": "wool"},
	"pig": {"color": Color(0.88, 0.62, 0.60), "rx": 2.0, "ry": 1.05, "leg": 0.6, "head": 0.6, "feature": "snout"},
	"donkey": {"color": Color(0.58, 0.56, 0.54), "rx": 1.9, "ry": 0.95, "leg": 1.3, "head": 0.55, "feature": "long_ears"},
	"horse": {"color": Color(0.50, 0.32, 0.18), "rx": 2.1, "ry": 0.95, "leg": 1.45, "head": 0.55, "feature": "mane"},
	"cattle": {"color": Color(0.32, 0.22, 0.16), "rx": 2.2, "ry": 1.15, "leg": 1.1, "head": 0.65, "feature": "wide_horns"},
}
const STABLE_HORN := Color(0.90, 0.86, 0.72, 1.0)

# Filatoio (2026-11-15, segnaposto), vista dall'alto: capanna col tetto di frasche e, davanti a est, un fuso piantato col
# suo disco e una matassa di fibra di lino appesa a un paletto.
const SPINNING_HUT_RECT := Rect2(-4.2, -3.2, 6.0, 6.0)
const SPINNING_HUT_DOOR_RECT := Rect2(-2.0, 2.2, 1.6, 0.6)
const SPINNING_FLAX_FIBER := Color(0.86, 0.82, 0.68, 1.0)
const SPINNING_FLAX_FIBER_DARK := Color(0.70, 0.66, 0.52, 1.0)

# Orto delle prove (2026-11-15, ramo piante), vista dall'alto: terra smossa a solchi, recinto alla buona di paletti storti
# e radi (alcuni tratti legati, altri no) e un mucchietto di terra a est. Paletti: posizioni fisse un po' irregolari.
const GARDEN_BED_RECT := Rect2(-3.4, -3.4, 6.2, 6.8)
const GARDEN_STAKES: Array[Vector2] = [
	Vector2(-3.8, -3.9), Vector2(-1.6, -4.1), Vector2(0.7, -3.8), Vector2(3.1, -4.0),
	Vector2(3.3, -1.5), Vector2(3.0, 1.1), Vector2(3.4, 3.7),
	Vector2(1.0, 3.9), Vector2(-1.4, 3.6), Vector2(-3.9, 3.8),
	Vector2(-3.6, 1.2), Vector2(-4.0, -1.4),
]
# Tratti di graticcio tra paletti consecutivi (indice del primo): il resto del recinto resta aperto.
const GARDEN_WATTLE_FROM: Array[int] = [0, 1, 3, 4, 7, 9, 10]
const GARDEN_HEAP_CENTER := Vector2(4.4, -0.2)
# Terra dissodata (2026-11-15, richiesta utente): più scura del terreno intorno, solchi ancora più scuri.
const GARDEN_SOIL := Color(0.30, 0.22, 0.14, 1.0)
const GARDEN_FURROW := Color(0.21, 0.15, 0.09, 1.0)

# Capanna del contadino (2026-11-15, ramo piante), vista dall'alto: rettangolo di legno, tetto di paglia a due falde, porta
# sul lato sud (+y, ruota con la direzione), due attrezzi appoggiati a est e un mucchietto di bastoni a ovest.
const FARMER_HUT_RECT := Rect2(-2.8, -3.0, 5.6, 5.4)
const FARMER_HUT_DOOR_RECT := Rect2(-0.8, 2.0, 1.6, 0.6)

# Piccolo granaio (2026-11-15, ramo piante), vista dall'alto: tondo, rialzato su quattro pietre che sporgono, muro
# d'argilla e tetto conico di paglia con le falde e il nodo in cima.
# Casa delle granaglie (2026-11-15, 2x1 con porta, ruota con la direzione): a ovest il granaio tondo rialzato su pietre,
# a est la capanna dove si lavora, porta a sud sulla microcella di destra (door_offset 1). Tetti di frasche, niente paglia.
const GRANARY_SILO_CENTER := Vector2(-5.0, 0.0)
const GRANARY_STILT_RADIUS: float = 4.2
const GRANARY_WALL_RADIUS: float = 3.9
const GRANARY_ROOF_RADIUS: float = 3.3
const GRANARY_HOUSE_RECT := Rect2(0.4, -4.2, 9.0, 8.4)
const GRANARY_HOUSE_ROOF_RECT := Rect2(1.0, -3.6, 7.8, 7.2)
const GRANARY_DOOR_RECT := Rect2(4.1, 3.6, 1.8, 0.7)
const BRANCH_ROOF := Color(0.45, 0.38, 0.22, 1.0)
# Forno d'argilla (2026-11-15), vista dall'alto: base di pietre tonda, cupola d'argilla più chiara in cima, la bocca scura
# sul lato sud (+y, ruota con la direzione) e un'apertura per il fumo in cima.
const OVEN_BASE_RADIUS: float = 4.3
const OVEN_DOME_RADIUS: float = 3.5
const OVEN_MOUTH_RECT := Rect2(-1.2, 2.6, 2.4, 1.6)
const OVEN_CLAY_LIGHT := Color(0.82, 0.62, 0.44, 1.0)
const OVEN_MOUTH := Color(0.14, 0.10, 0.08, 1.0)
const BRANCH_ROOF_DARK := Color(0.31, 0.26, 0.14, 1.0)
const CLAY_WALL := Color(0.72, 0.52, 0.36, 1.0)

# Conigliera e pollaio, viste dall'alto. Dal 2026-11-17 (richiesta utente) 2x1 come il piccolo granaio: x da -10 a 10, y da
# -5 a 5; a ovest la parte coperta, a est il recinto.
const STRAW := Color(0.80, 0.70, 0.42, 1.0)
const STRAW_DARK := Color(0.62, 0.52, 0.30, 1.0)
const PEN_GRASS := Color(0.42, 0.55, 0.26, 1.0)
const PEN_GRASS_DARK := Color(0.30, 0.42, 0.18, 1.0)
const PEN_NET := Color(0.85, 0.80, 0.66, 0.45)
# Conigliera: recinto d'erba, fondo d'argilla e cassone coperto.
const HUTCH_RUN_RECT := Rect2(0.4, -4.4, 9.2, 8.8)
const HUTCH_FLOOR_RECT := Rect2(-9.6, -4.4, 9.6, 8.8)
const HUTCH_BOX_RECT := Rect2(-9.0, -4.0, 8.4, 6.4)
const HUTCH_TUFTS: Array[Vector2] = [Vector2(2.4, -1.8), Vector2(5.6, -2.6), Vector2(7.8, 0.6), Vector2(3.6, 2.4), Vector2(6.4, 3.0)]
# Recinto di addomesticazione (2026-11-18): 3x2, prato con ciuffi, steccato di pali con due giri di corda e pietre alla base,
# mangiatoia di legno col fieno nell'angolo nord-ovest, cancello al centro del lato sud.
const PEN_RECT := Rect2(-14.2, -9.2, 28.4, 18.4)
const PEN_TUFTS: Array[Vector2] = [Vector2(-10.0, -3.0), Vector2(-5.5, 4.5), Vector2(-1.0, -1.5), Vector2(3.5, 5.0),
	Vector2(8.0, -2.5), Vector2(11.0, 3.5), Vector2(-11.5, 6.0), Vector2(6.0, 1.0)]
const PEN_TROUGH_RECT := Rect2(-12.0, -7.6, 7.4, 2.6)
# Mezza larghezza del cancello, al centro del lato sud (2026-11-18, richiesta utente).
const PEN_GATE_HALF_WIDTH := 2.4
const PEN_ROPE := Color(0.82, 0.74, 0.52, 1.0)
const PEN_HAY := Color(0.80, 0.70, 0.42, 1.0)
# Pollaio: casetta, nidi lungo il lato nord, recinto di terra battuta con posatoio e chicchi.
const COOP_HOUSE_RECT := Rect2(-9.4, -3.0, 8.4, 7.0)
const COOP_NESTS: Array[Vector2] = [Vector2(-7.6, -3.9), Vector2(-5.2, -3.9), Vector2(-2.8, -3.9)]
const COOP_PEN_RECT := Rect2(0.2, -4.4, 9.4, 8.8)
const COOP_GRAIN: Array[Vector2] = [Vector2(2.2, 1.8), Vector2(3.4, 2.9), Vector2(5.8, 1.2), Vector2(7.4, 2.6), Vector2(4.6, -0.6),
	Vector2(8.0, -1.8)]

# Guado di pietre (stone_ford, 2026-10-31, richiesta utente): pietre piatte in fila sul ruscello, vista dall'alto, ognuna
# col suo bordo scuro d'ombra sotto (come i banchi del ceppo dell'insegnamento). La fila va lungo Y (attraversa un ruscello
# che scorre lungo X); sulla mappa e in anteprima l'angolo viene dal ruscello (StreamMicrocellService.ford_angle, passato
# in draw come angle_override), non dalla direzione dell'edificio. Centro (x, y) e raggio (z).
const STONE_FORD_TYPE := "stone_ford"
const STONE_FORD_STONES: Array[Vector3] = [
	Vector3(0.3, -3.7, 1.15), Vector3(-0.4, -1.3, 1.3), Vector3(0.4, 1.2, 1.3), Vector3(-0.3, 3.6, 1.15),
]
# Mezza lunghezza della fila di base, in microcelle (pietre di testa a ±3.7 su CELL_SIZE 10): serve a calcolare l'allungamento
# dalla fila del guado sul gradino (StreamMicrocellService.ford_span_half_length).
const STONE_FORD_HALF_LENGTH := 0.37
# Oltre questo allungamento la fila prende una pietra in più tra ogni coppia, sennò i salti diventano troppo larghi.
const STONE_FORD_FILL_STRETCH := 1.6


# Pietre del guado (2026-11-28): quelle di base con le distanze lungo Y moltiplicate per `stretch`, più quelle di mezzo se
# la fila è lunga (a zig-zag opposto alle vicine, un po' più piccole).
static func stone_ford_stones(stretch: float) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for i in range(STONE_FORD_STONES.size()):
		var stone := STONE_FORD_STONES[i]
		result.append(Vector3(stone.x, stone.y * stretch, stone.z))
		if stretch >= STONE_FORD_FILL_STRETCH and i < STONE_FORD_STONES.size() - 1:
			var next := STONE_FORD_STONES[i + 1]
			result.append(Vector3(-(stone.x + next.x) * 0.5 + (0.3 if i % 2 == 0 else -0.3), (stone.y + next.y) * 0.5 * stretch, 1.1))
	return result

# Ceppo dell'insegnamento (teaching_stump, 2026-10-16, richiesta utente): aula all'aperto vista dall'alto — il ceppo in
# alto come cattedra (corteccia, sezione chiara con gli anelli) e davanti due file curve di pietre piatte come banchi
# (3 + 3), rivolte al ceppo. Sagome delle pietre con _blob_polygon (seed fissi), stessi grigi del cumulo delle pietre.
const TEACHING_STUMP_CENTER := Vector2(0.0, -2.6)
const TEACHING_STUMP_RADIUS: float = 1.6
# Banchi: centro (x, y) e raggio (z); due file ad arco attorno al ceppo.
const TEACHING_STUMP_SEATS: Array[Vector3] = [
	Vector3(-2.7, 0.3, 0.95), Vector3(0.0, 0.9, 0.95), Vector3(2.7, 0.3, 0.95),
	Vector3(-3.3, 2.9, 0.95), Vector3(0.0, 3.6, 0.95), Vector3(3.3, 2.9, 0.95),
]

# Fossa dei rifiuti (waste_pit, 2026-10-18, richiesta utente): buca vista dall'alto — bordo di terra smossa, fondo
# scuro e qualche scarto sul fondo (un rametto, un pezzo di pelle, un sasso). Sagome con _blob_polygon (seed fissi).
const WASTE_PIT_RIM_RADIUS: float = 4.3
const WASTE_PIT_HOLE_RADIUS: float = 3.1
const WASTE_PIT_RIM := Color(0.50, 0.40, 0.29, 1.0)
const WASTE_PIT_HOLE := Color(0.20, 0.16, 0.12, 1.0)
const WASTE_PIT_SCRAP_HIDE := Color(0.46, 0.38, 0.30, 1.0)
const WASTE_PIT_SCRAP_STONE := Color(0.52, 0.50, 0.47, 1.0)

# Macerie (rubble, 2026-10-10; ridisegnate il 2026-10-18, richiesta utente — "meno cartone animato", nello stile degli
# altri edifici come StorageHutShape: colori di terra smorzati, contorni sottili marroni, nessuna forma gonfia). Vista
# dall'alto: una chiazza bassa di terra smossa con una metà in ombra, schegge di pietra piccole e qualche asse spezzata.
const RUBBLE_GROUND_RADIUS: float = 3.7
# Scala dell'intero disegno delle macerie (2026-10-18): più piccolo della Fossa, che occupa quasi tutta la microcella.
const RUBBLE_DRAW_SCALE: float = 0.7
const RUBBLE_GROUND := Color(0.47, 0.40, 0.31, 1.0)
const RUBBLE_GROUND_SHADE := Color(0.40, 0.34, 0.26, 1.0)
const RUBBLE_OUTLINE := Color(0.30, 0.22, 0.12, 1.0)
const RUBBLE_OUTLINE_WIDTH: float = 0.35
# Schegge di pietra: centro (x, y) e raggio (z); colori nello stesso ordine.
const RUBBLE_CHUNKS: Array[Vector3] = [
	Vector3(-1.6, -0.9, 0.75), Vector3(1.2, -1.6, 0.6), Vector3(0.4, 1.4, 0.8), Vector3(-1.0, 1.9, 0.5),
	Vector3(2.0, 0.6, 0.55), Vector3(-2.3, 0.6, 0.45), Vector3(0.1, -0.2, 0.5),
]
const RUBBLE_CHUNK_COLORS: Array[Color] = [
	Color(0.56, 0.53, 0.48, 1.0), Color(0.50, 0.47, 0.43, 1.0), Color(0.60, 0.57, 0.51, 1.0), Color(0.53, 0.50, 0.45, 1.0),
	Color(0.58, 0.55, 0.49, 1.0), Color(0.49, 0.46, 0.42, 1.0), Color(0.55, 0.52, 0.46, 1.0),
]
# Assi spezzate: estremi (x1, y1, x2, y2), colore chiaro/scuro alternato come le falde dei tetti.
const RUBBLE_BEAMS: Array[Vector4] = [Vector4(-2.8, -2.0, -0.6, -0.4), Vector4(0.9, 2.6, 2.9, 1.2), Vector4(-0.4, -2.7, 1.5, -2.1)]
const RUBBLE_BEAM_WIDTH: float = 0.45
const RUBBLE_BEAM_LIGHT := Color(0.66, 0.51, 0.32, 1.0)
const RUBBLE_BEAM_DARK := Color(0.54, 0.40, 0.24, 1.0)

# Capanna del vestiario (clothing_hut, 2026-10-11, richiesta utente — segnaposto): vista di fronte, una capanna a
# punta di pelli grigio-brune con l'ingresso scuro e, a destra, una pelle tesa ad asciugare su un telaio di due pali.
const CLOTHING_HUT_HIDE := Color(0.52, 0.48, 0.43, 1.0)
const CLOTHING_HUT_HIDE_DARK := Color(0.38, 0.35, 0.32, 1.0)
const CLOTHING_HUT_DOOR := Color(0.16, 0.13, 0.11, 1.0)
const LOG_BARK := Color(0.36, 0.24, 0.12, 1.0)
const LOG_END := Color(0.80, 0.64, 0.42, 1.0)
const LOG_RING := Color(0.60, 0.45, 0.27, 1.0)

# Pietre rituali (stacked_stones, ridisegnate 2026-10-02 — seconda versione, richiesta utente: un luogo rituale
# costruito apposta, non un mucchio): vista dall'alto, composizione SIMMETRICA attorno al centro, dal basso in alto —
# una pelle stesa come base, un piccolo cumulo di 3 pietre al centro, 4 ossa a raggiera sui quattro lati, 4 rametti
# a raggiera sulle diagonali (tra un osso e l'altro). Niente contorno né ombreggiatura. Colori di pelle, ossa e
# rametti presi dalle icone delle risorse (HideIcon/BoneIcon/StickIcon), così restano gli stessi del resto del gioco.
const STACKED_STONES_HIDE_RADIUS: float = 4.1
const STACKED_STONES_HIDE_VERTICES: int = 12
# Cumulo: centro (x, y) e raggio (z) di ogni pietra, dalla base alla cima, ognuna un po' più chiara della precedente.
const STACKED_STONES_PILE: Array[Vector3] = [
	Vector3(0.0, 0.15, 1.7), Vector3(0.25, -0.15, 1.1), Vector3(-0.1, -0.35, 0.6),
]
const STACKED_STONES_PILE_COLORS: Array[Color] = [
	Color(0.62, 0.60, 0.56, 1.0), Color(0.72, 0.70, 0.66, 1.0), Color(0.81, 0.79, 0.75, 1.0),
]
# Ossa (assi cardinali) e rametti (diagonali): da raggio interno a raggio esterno, spessore, e per le ossa il raggio
# delle due estremità arrotondate.
const STACKED_STONES_BONE_INNER: float = 2.2
const STACKED_STONES_BONE_OUTER: float = 3.5
const STACKED_STONES_BONE_WIDTH: float = 0.45
const STACKED_STONES_BONE_KNOB_RADIUS: float = 0.32
const STACKED_STONES_STICK_INNER: float = 2.0
const STACKED_STONES_STICK_OUTER: float = 3.9
const STACKED_STONES_STICK_WIDTH: float = 0.35
const STACKED_STONES_BLOB_VERTICES: int = 9

const WOOD := Color(0.55, 0.38, 0.20, 1.0)
const WOOD_DARK := Color(0.36, 0.24, 0.12, 1.0)
const MEAT_STRIP := Color(0.62, 0.20, 0.16, 1.0)
const SMOKEHOUSE_WALL := Color(0.40, 0.30, 0.22, 1.0)
const SMOKE := Color(0.78, 0.78, 0.76, 0.75)
const EARTH := Color(0.47, 0.36, 0.24, 1.0)
const EARTH_DARK := Color(0.33, 0.25, 0.16, 1.0)
const STONE := Color(0.62, 0.61, 0.58, 1.0)
const OUTLINE := Color(0.18, 0.14, 0.12, 1.0)
const INVALID_TINT := Color(0.9, 0.25, 0.25, 0.55)
# Lastra-altare del cumulo sepolcrale (2026-10-04, passo 3a): rettangolo in unità di disegno (centro della microcella =
# 0,0; microcella da -5 a 5), nella striscia libera sotto il tumulo (le pietre del cerchio arrivano a y 2.65).
const BURIAL_SLAB_RECT := Rect2(-3.0, 2.85, 6.0, 1.95)
const BURIAL_SLAB_EDGE: float = 0.45
# Lastra di pietra (2026-10-08, richiesta utente — la pietra è ora tra i materiali del cumulo; prima letto di terra
# battuta): grigi della famiglia di rocce e sassi (MicroCellRenderer.COLOR_STONE/COLOR_PEBBLE, PebbleIcon), il piano un filo
# più scuro e freddo delle pietre del cerchio (STONE) per staccarsene, il bordo inferiore come il contorno dei sassi e una
# venatura sottile che la fa leggere come una lastra spaccata, non un rettangolo grigio.
const SLAB_TOP := Color(0.55, 0.54, 0.52, 1.0)
const SLAB_EDGE := Color(0.36, 0.35, 0.33, 1.0)
const SLAB_CRACK := Color(0.42, 0.41, 0.39, 1.0)
const SLAB_CRACK_WIDTH: float = 0.18


# Direzione dell'edificio (2026-10-17, richiesta utente — tutti gli edifici ruotabili): i disegni sono fatti verso SUD;
# gli altri ruotano di 90° per passo (orario, N-E-S-W), tranne quelli visti di fronte, che a OVEST si specchiano soltanto
# (ruotati sembrerebbero coricati). Una sola draw_set_transform per edificio: nessun costo di disegno in più.
const FRONT_VIEW_TYPES: Array[String] = ["drying_rack", "smokehouse", "clothing_hut", "earthwork"]


static func _direction_angle(building_type: String, direction: GameTypes.Direction) -> float:
	if FRONT_VIEW_TYPES.has(building_type):
		return 0.0
	return float(int(direction) - int(GameTypes.Direction.SOUTH)) * PI / 2.0


static func _direction_mirror(building_type: String, direction: GameTypes.Direction) -> float:
	return -1.0 if FRONT_VIEW_TYPES.has(building_type) and direction == GameTypes.Direction.WEST else 1.0


# Centro della lastra in microcelle, relativo all'angolo della microcella del cumulo (0..1): dove si posa il corpo. Ruota
# con la direzione del cumulo (2026-10-17).
static func burial_slab_center_microcell(direction: GameTypes.Direction = GameTypes.Direction.SOUTH) -> Vector2:
	return Vector2(0.5, 0.5) + (BURIAL_SLAB_RECT.get_center() / 10.0).rotated(_direction_angle("burial", direction))


static func draw(
	canvas: CanvasItem, building_type: String, canvas_center: Vector2, invalid: bool = false, scale: float = 1.0,
	direction: GameTypes.Direction = GameTypes.Direction.SOUTH, angle_override: float = NAN, ford_stretch: float = 1.0
) -> void:
	# Tutto si disegna attorno all'origine dentro la trasformazione della direzione, ripristinata alla fine.
	# `angle_override` (guado di pietre): angolo libero al posto delle quattro direzioni.
	var draw_angle := _direction_angle(building_type, direction) if is_nan(angle_override) else angle_override
	canvas.draw_set_transform(canvas_center, draw_angle, Vector2(_direction_mirror(building_type, direction), 1.0))
	var center := Vector2.ZERO
	var tint := func(color: Color) -> Color: return INVALID_TINT if invalid else color
	var p := func(x: float, y: float) -> Vector2: return center + Vector2(x, y) * scale
	var w := func(width: float) -> float: return width * scale
	match building_type:
		"drying_rack":
			# Due pali, una traversa e quattro strisce di carne appese.
			canvas.draw_line(p.call(-3.2, 3.0), p.call(-3.2, -2.6), tint.call(WOOD_DARK), w.call(0.6), true)
			canvas.draw_line(p.call(3.2, 3.0), p.call(3.2, -2.6), tint.call(WOOD_DARK), w.call(0.6), true)
			canvas.draw_line(p.call(-3.8, -2.4), p.call(3.8, -2.4), tint.call(WOOD), w.call(0.6), true)
			for x in [-2.2, -0.8, 0.6, 2.0]:
				canvas.draw_line(p.call(x, -2.2), p.call(x + 0.2, 0.6), tint.call(MEAT_STRIP), w.call(0.7), true)
		"smokehouse":
			# Capanno conico di rami chiuso, con fumo che esce dalla cima.
			var body := PackedVector2Array([p.call(-3.4, 3.0), p.call(0.0, -2.8), p.call(3.4, 3.0)])
			canvas.draw_colored_polygon(body, tint.call(SMOKEHOUSE_WALL))
			var outline := body.duplicate()
			outline.append(body[0])
			canvas.draw_polyline(outline, tint.call(OUTLINE), w.call(0.3), true)
			canvas.draw_line(p.call(-1.2, 3.0), p.call(0.0, -1.0), tint.call(WOOD_DARK), w.call(0.3), true)
			canvas.draw_line(p.call(1.2, 3.0), p.call(0.0, -1.0), tint.call(WOOD_DARK), w.call(0.3), true)
			if not invalid:
				canvas.draw_circle(p.call(0.4, -3.6), w.call(0.8), SMOKE)
				canvas.draw_circle(p.call(1.3, -4.4), w.call(0.6), SMOKE)
		"burial":
			# Tumulo ovale di terra con un cerchio di pietre e una pietra ritta.
			# Ovale come poligono (2026-10-17: prima una draw_set_transform propria, che annullerebbe quella della direzione).
			var mound := PackedVector2Array()
			for i in range(24):
				var mound_angle := TAU * float(i) / 24.0
				mound.append(p.call(cos(mound_angle) * 3.6, sin(mound_angle) * 3.6 * 0.6))
			canvas.draw_colored_polygon(mound, tint.call(EARTH))
			for i in range(8):
				var angle := TAU * float(i) / 8.0
				canvas.draw_circle(p.call(cos(angle) * 3.6, sin(angle) * 2.2), w.call(0.45), tint.call(STONE))
			canvas.draw_rect(Rect2(p.call(-0.5, -2.8), Vector2(1.0, 2.6) * scale), tint.call(STONE))
			# Lastra-altare (2026-10-04, cumulo sepolcrale passo 3a; di pietra dal 2026-10-08): piatta e bassa, nella striscia
			# libera sotto il tumulo — piano grigio, un bordo inferiore più scuro che ne suggerisce il poco spessore e una
			# venatura spezzata. Il corpo posato accanto al cumulo ci viene disteso sopra (burial_slab_center_microcell).
			canvas.draw_rect(Rect2(p.call(BURIAL_SLAB_RECT.position.x, BURIAL_SLAB_RECT.position.y), BURIAL_SLAB_RECT.size * scale), tint.call(SLAB_TOP))
			canvas.draw_rect(Rect2(
				p.call(BURIAL_SLAB_RECT.position.x, BURIAL_SLAB_RECT.end.y - BURIAL_SLAB_EDGE), Vector2(BURIAL_SLAB_RECT.size.x, BURIAL_SLAB_EDGE) * scale
			), tint.call(SLAB_EDGE))
			canvas.draw_polyline(PackedVector2Array([
				p.call(-1.6, BURIAL_SLAB_RECT.position.y), p.call(-1.1, 3.55), p.call(-1.4, 3.95), p.call(-0.9, BURIAL_SLAB_RECT.end.y - BURIAL_SLAB_EDGE),
			]), tint.call(SLAB_CRACK), w.call(SLAB_CRACK_WIDTH), true)
			canvas.draw_line(p.call(1.3, 3.25), p.call(2.2, 3.75), tint.call(SLAB_CRACK), w.call(SLAB_CRACK_WIDTH), true)
		"earthwork":
			# Argine di terra ad arco, con il ciglio più scuro.
			var ridge := PackedVector2Array()
			for i in range(9):
				var t := float(i) / 8.0
				ridge.append(p.call(-4.0 + 8.0 * t, 1.0 - sin(t * PI) * 2.6))
			canvas.draw_polyline(ridge, tint.call(EARTH), w.call(2.2), true)
			canvas.draw_polyline(ridge, tint.call(EARTH_DARK), w.call(0.5), true)
		"clothing_hut":
			# Telaio con la pelle tesa (dietro), poi la capanna a punta con l'ingresso e le cuciture.
			canvas.draw_line(p.call(2.4, 3.8), p.call(2.4, -1.6), tint.call(WOOD_DARK), w.call(0.45), true)
			canvas.draw_line(p.call(4.4, 3.8), p.call(4.4, -1.6), tint.call(WOOD_DARK), w.call(0.45), true)
			canvas.draw_colored_polygon(PackedVector2Array([
				p.call(2.5, -1.2), p.call(4.3, -1.2), p.call(4.1, 1.6), p.call(2.7, 1.6),
			]), tint.call(CLOTHING_HUT_HIDE_DARK))
			var hut := PackedVector2Array([p.call(-1.0, -4.0), p.call(2.0, 3.8), p.call(-4.2, 3.8)])
			canvas.draw_colored_polygon(hut, tint.call(CLOTHING_HUT_HIDE))
			canvas.draw_colored_polygon(PackedVector2Array([
				p.call(-1.1, 0.6), p.call(0.1, 3.8), p.call(-2.3, 3.8),
			]), tint.call(CLOTHING_HUT_DOOR))
			canvas.draw_line(p.call(-1.0, -4.0), p.call(-2.6, -0.2), tint.call(CLOTHING_HUT_HIDE_DARK), w.call(0.25), true)
			canvas.draw_line(p.call(-1.0, -4.0), p.call(0.6, -0.2), tint.call(CLOTHING_HUT_HIDE_DARK), w.call(0.25), true)
			canvas.draw_line(p.call(-1.0, -4.0), p.call(-1.2, -5.0), tint.call(WOOD_DARK), w.call(0.4), true)
			canvas.draw_line(p.call(-1.0, -4.0), p.call(-0.5, -4.9), tint.call(WOOD_DARK), w.call(0.4), true)
			var hut_outline := hut.duplicate()
			hut_outline.append(hut[0])
			canvas.draw_polyline(hut_outline, tint.call(OUTLINE), w.call(0.3), true)
		"rubble":
			# Detriti dal fondo in su, poi le travi spezzate sopra (con il contorno scuro sotto il legno).
			# Più piccole della Fossa dei rifiuti (2026-10-18, richiesta utente): tutto il disegno scalato di RUBBLE_DRAW_SCALE.
			var rp := func(x: float, y: float) -> Vector2: return p.call(x * RUBBLE_DRAW_SCALE, y * RUBBLE_DRAW_SCALE)
			var rw := func(width: float) -> float: return w.call(width * RUBBLE_DRAW_SCALE)
			# Terra smossa: la chiazza in ombra sotto, quella chiara sopra spostata verso destra e in alto (resta un bordo
			# d'ombra a sinistra e in basso), contorno sottile; poi assi e schegge, ognuna col suo contorno.
			var ground := _blob_polygon(center, rw.call(RUBBLE_GROUND_RADIUS), 300, 12, 0.88, 1.06)
			canvas.draw_colored_polygon(ground, tint.call(RUBBLE_GROUND_SHADE))
			canvas.draw_colored_polygon(
				_blob_polygon(rp.call(0.35, -0.35), rw.call(RUBBLE_GROUND_RADIUS * 0.82), 300, 12, 0.88, 1.06), tint.call(RUBBLE_GROUND)
			)
			var ground_outline := ground.duplicate()
			ground_outline.append(ground[0])
			canvas.draw_polyline(ground_outline, tint.call(RUBBLE_OUTLINE), rw.call(RUBBLE_OUTLINE_WIDTH), true)
			for i in range(RUBBLE_BEAMS.size()):
				var beam: Vector4 = RUBBLE_BEAMS[i]
				canvas.draw_line(rp.call(beam.x, beam.y), rp.call(beam.z, beam.w), tint.call(RUBBLE_OUTLINE), rw.call(RUBBLE_BEAM_WIDTH + 0.25), true)
				canvas.draw_line(rp.call(beam.x, beam.y), rp.call(beam.z, beam.w), tint.call(RUBBLE_BEAM_LIGHT if i % 2 == 0 else RUBBLE_BEAM_DARK), rw.call(RUBBLE_BEAM_WIDTH), true)
			for i in range(RUBBLE_CHUNKS.size()):
				var chunk: Vector3 = RUBBLE_CHUNKS[i]
				var stone := _blob_polygon(rp.call(chunk.x, chunk.y), rw.call(chunk.z), 310 + i, 6, 0.75, 1.15)
				canvas.draw_colored_polygon(stone, tint.call(RUBBLE_CHUNK_COLORS[i]))
				var stone_outline := stone.duplicate()
				stone_outline.append(stone[0])
				canvas.draw_polyline(stone_outline, tint.call(RUBBLE_OUTLINE), rw.call(0.2), true)
		"domestication_pen":
			var pen := Rect2(p.call(PEN_RECT.position.x, PEN_RECT.position.y), PEN_RECT.size * scale)
			canvas.draw_rect(pen, tint.call(PEN_GRASS))
			for tuft in PEN_TUFTS:
				for side in [-0.35, 0.0, 0.35]:
					canvas.draw_line(p.call(tuft.x, tuft.y), p.call(tuft.x + side, tuft.y - 0.9), tint.call(PEN_GRASS_DARK), w.call(0.22), true)
			# Mangiatoia: cassa di tavole su quattro gambe, piena di fieno con le paglie che sporgono.
			var trough := Rect2(p.call(PEN_TROUGH_RECT.position.x, PEN_TROUGH_RECT.position.y), PEN_TROUGH_RECT.size * scale)
			for leg in [Vector2(0.4, 0.0), Vector2(PEN_TROUGH_RECT.size.x - 0.4, 0.0)]:
				canvas.draw_line(p.call(PEN_TROUGH_RECT.position.x + leg.x, PEN_TROUGH_RECT.end.y - 0.2),
					p.call(PEN_TROUGH_RECT.position.x + leg.x, PEN_TROUGH_RECT.end.y + 0.8), tint.call(WOOD_DARK), w.call(0.4), true)
			canvas.draw_rect(trough, tint.call(WOOD_DARK))
			canvas.draw_rect(trough.grow(-w.call(0.4)), tint.call(PEN_HAY))
			for i in range(7):
				var straw_x := PEN_TROUGH_RECT.position.x + 0.6 + float(i) * 1.0
				canvas.draw_line(p.call(straw_x, PEN_TROUGH_RECT.position.y + 0.3), p.call(straw_x + 0.5, PEN_TROUGH_RECT.position.y - 0.6),
					tint.call(STRAW_DARK), w.call(0.2), true)
			canvas.draw_line(p.call(PEN_TROUGH_RECT.position.x, PEN_TROUGH_RECT.get_center().y),
				p.call(PEN_TROUGH_RECT.end.x, PEN_TROUGH_RECT.get_center().y), tint.call(WOOD), w.call(0.2), true)
			# Steccato aperto sul cancello (lato sud, al centro): pietre alla base, due giri di corda e i pali.
			var left := PEN_RECT.position.x
			var right := PEN_RECT.end.x
			var top := PEN_RECT.position.y
			var bottom := PEN_RECT.end.y
			var fence := [Vector2(PEN_GATE_HALF_WIDTH, bottom), Vector2(right, bottom), Vector2(right, top), Vector2(left, top),
				Vector2(left, bottom), Vector2(-PEN_GATE_HALF_WIDTH, bottom)]
			for side_index in range(fence.size() - 1):
				var from: Vector2 = fence[side_index]
				var to: Vector2 = fence[side_index + 1]
				var stones := maxi(int(round(from.distance_to(to) / 1.6)), 1)
				for i in range(stones):
					var at: Vector2 = from.lerp(to, (float(i) + 0.5) / float(stones))
					canvas.draw_circle(p.call(at.x, at.y), w.call(0.5), tint.call(SLAB_EDGE))
					canvas.draw_circle(p.call(at.x, at.y), w.call(0.38), tint.call(STONE))
			for inset in [0.0, 0.6]:
				var rope := PackedVector2Array()
				for corner in fence:
					var c: Vector2 = corner
					var inner := Vector2(c.x - signf(c.x) * inset if absf(c.x) > PEN_GATE_HALF_WIDTH else c.x, c.y - signf(c.y) * inset)
					rope.append(p.call(inner.x, inner.y))
				canvas.draw_polyline(rope, tint.call(PEN_ROPE), w.call(0.25 if inset == 0.0 else 0.2), true)
			for side_index in range(fence.size() - 1):
				var from: Vector2 = fence[side_index]
				var to: Vector2 = fence[side_index + 1]
				var posts := maxi(int(round(from.distance_to(to) / 3.5)), 1)
				for i in range(posts):
					var at: Vector2 = from.lerp(to, float(i) / float(posts))
					canvas.draw_circle(p.call(at.x, at.y), w.call(0.55), tint.call(WOOD_DARK))
					canvas.draw_circle(p.call(at.x, at.y), w.call(0.35), tint.call(WOOD))
			# Cancello: due pali grossi e un'anta di tre traverse con il saettone, chiusa.
			for bar_y in [-0.5, 0.0, 0.5]:
				canvas.draw_line(p.call(-PEN_GATE_HALF_WIDTH, bottom + bar_y), p.call(PEN_GATE_HALF_WIDTH, bottom + bar_y),
					tint.call(WOOD), w.call(0.3), true)
			canvas.draw_line(p.call(-PEN_GATE_HALF_WIDTH, bottom + 0.5), p.call(PEN_GATE_HALF_WIDTH, bottom - 0.5),
				tint.call(WOOD_DARK), w.call(0.25), true)
			for gate_x in [-PEN_GATE_HALF_WIDTH, PEN_GATE_HALF_WIDTH]:
				canvas.draw_circle(p.call(gate_x, bottom), w.call(0.85), tint.call(WOOD_DARK))
				canvas.draw_circle(p.call(gate_x, bottom), w.call(0.55), tint.call(WOOD))
		"rabbit_hutch":
			# 2x1 (2026-11-17, richiesta utente). Est: recinto d'erba con qualche ciuffo, steccato basso e una fila di pietre
			# alla base contro lo scavo. Ovest: fondo d'argilla battuta (si vede sul davanti) e cassone di legno col tetto di
			# paglia, con le stecche della gabbia sul davanti.
			var run := Rect2(p.call(HUTCH_RUN_RECT.position.x, HUTCH_RUN_RECT.position.y), HUTCH_RUN_RECT.size * scale)
			canvas.draw_rect(run, tint.call(PEN_GRASS))
			for tuft in HUTCH_TUFTS:
				for side in [-0.35, 0.0, 0.35]:
					canvas.draw_line(p.call(tuft.x, tuft.y), p.call(tuft.x + side, tuft.y - 0.9), tint.call(PEN_GRASS_DARK), w.call(0.22), true)
			canvas.draw_rect(run, tint.call(WOOD_DARK), false, w.call(0.35))
			for i in range(9):
				var stone_x := HUTCH_RUN_RECT.position.x + 0.5 + float(i) * 1.03
				for stone_y in [HUTCH_RUN_RECT.position.y, HUTCH_RUN_RECT.end.y]:
					canvas.draw_circle(p.call(stone_x, stone_y), w.call(0.5), tint.call(SLAB_EDGE))
					canvas.draw_circle(p.call(stone_x, stone_y), w.call(0.38), tint.call(STONE))
			for i in range(8):
				var stone_y := HUTCH_RUN_RECT.position.y + 0.6 + float(i) * 1.08
				canvas.draw_circle(p.call(HUTCH_RUN_RECT.end.x, stone_y), w.call(0.5), tint.call(SLAB_EDGE))
				canvas.draw_circle(p.call(HUTCH_RUN_RECT.end.x, stone_y), w.call(0.38), tint.call(STONE))
			var clay_floor := Rect2(p.call(HUTCH_FLOOR_RECT.position.x, HUTCH_FLOOR_RECT.position.y), HUTCH_FLOOR_RECT.size * scale)
			canvas.draw_rect(clay_floor, tint.call(CLAY_WALL))
			var box := Rect2(p.call(HUTCH_BOX_RECT.position.x, HUTCH_BOX_RECT.position.y), HUTCH_BOX_RECT.size * scale)
			canvas.draw_rect(box, tint.call(WOOD_DARK))
			canvas.draw_rect(box.grow(-w.call(0.5)), tint.call(STRAW))
			for i in range(6):
				var thatch_x := HUTCH_BOX_RECT.position.x + 1.0 + float(i) * 1.3
				canvas.draw_line(p.call(thatch_x, HUTCH_BOX_RECT.position.y + 0.7), p.call(thatch_x + 0.4, HUTCH_BOX_RECT.end.y - 0.7),
					tint.call(STRAW_DARK), w.call(0.22), true)
			# Gabbia sul davanti, sopra il fondo d'argilla.
			var cage_top := HUTCH_BOX_RECT.end.y
			canvas.draw_line(p.call(HUTCH_BOX_RECT.position.x, cage_top + 1.4), p.call(HUTCH_BOX_RECT.end.x, cage_top + 1.4),
				tint.call(WOOD_DARK), w.call(0.35), true)
			for i in range(7):
				var slat_x := HUTCH_BOX_RECT.position.x + 0.6 + float(i) * 1.2
				canvas.draw_line(p.call(slat_x, cage_top), p.call(slat_x, cage_top + 1.4), tint.call(WOOD_DARK), w.call(0.28), true)
		"chicken_coop":
			# 2x1 (2026-11-17, richiesta utente). Est: recinto di terra battuta coi paletti fitti e la rete di fibra sopra,
			# un posatoio su due paletti e chicchi a terra. Ovest: casetta di legno col tetto di paglia, i nidi di paglia lungo
			# il lato nord e la porticina a est con la scaletta che scende nel recinto.
			var pen := Rect2(p.call(COOP_PEN_RECT.position.x, COOP_PEN_RECT.position.y), COOP_PEN_RECT.size * scale)
			canvas.draw_rect(pen, tint.call(EARTH))
			for grain in COOP_GRAIN:
				canvas.draw_circle(p.call(grain.x, grain.y), w.call(0.25), tint.call(STRAW))
			# Posatoio: una stanga su due paletti.
			canvas.draw_line(p.call(3.0, -2.6), p.call(7.6, -2.6), tint.call(WOOD), w.call(0.45), true)
			canvas.draw_circle(p.call(3.0, -2.6), w.call(0.4), tint.call(WOOD_DARK))
			canvas.draw_circle(p.call(7.6, -2.6), w.call(0.4), tint.call(WOOD_DARK))
			# Rete: un graticcio leggero sopra tutto il recinto.
			if not invalid:
				for i in range(6):
					var net_x := COOP_PEN_RECT.position.x + float(i) * 1.9
					canvas.draw_line(p.call(net_x, COOP_PEN_RECT.position.y), p.call(minf(net_x + 4.0, COOP_PEN_RECT.end.x),
						COOP_PEN_RECT.position.y + (minf(net_x + 4.0, COOP_PEN_RECT.end.x) - net_x) * 2.2), PEN_NET, w.call(0.12), true)
			# Paletti fitti tutt'intorno.
			canvas.draw_rect(pen, tint.call(WOOD_DARK), false, w.call(0.3))
			for i in range(13):
				var post_x := COOP_PEN_RECT.position.x + float(i) * (COOP_PEN_RECT.size.x / 12.0)
				canvas.draw_circle(p.call(post_x, COOP_PEN_RECT.position.y), w.call(0.35), tint.call(WOOD_DARK))
				canvas.draw_circle(p.call(post_x, COOP_PEN_RECT.end.y), w.call(0.35), tint.call(WOOD_DARK))
			for i in range(1, 12):
				var post_y := COOP_PEN_RECT.position.y + float(i) * (COOP_PEN_RECT.size.y / 12.0)
				canvas.draw_circle(p.call(COOP_PEN_RECT.end.x, post_y), w.call(0.35), tint.call(WOOD_DARK))
			# Casetta.
			var house := Rect2(p.call(COOP_HOUSE_RECT.position.x, COOP_HOUSE_RECT.position.y), COOP_HOUSE_RECT.size * scale)
			canvas.draw_rect(house, tint.call(WOOD_DARK))
			canvas.draw_rect(house.grow(-w.call(0.5)), tint.call(STRAW))
			var ridge_y := COOP_HOUSE_RECT.get_center().y
			canvas.draw_line(p.call(COOP_HOUSE_RECT.position.x + 0.5, ridge_y), p.call(COOP_HOUSE_RECT.end.x - 0.5, ridge_y),
				tint.call(STRAW_DARK), w.call(0.35), true)
			for i in range(6):
				var thatch_x := COOP_HOUSE_RECT.position.x + 1.0 + float(i) * 1.3
				canvas.draw_line(p.call(thatch_x, COOP_HOUSE_RECT.position.y + 0.7), p.call(thatch_x + 0.3, ridge_y - 0.4),
					tint.call(STRAW_DARK), w.call(0.2), true)
				canvas.draw_line(p.call(thatch_x, ridge_y + 0.4), p.call(thatch_x + 0.3, COOP_HOUSE_RECT.end.y - 0.7),
					tint.call(STRAW_DARK), w.call(0.2), true)
			# Nidi di paglia lungo il lato nord.
			for nest in COOP_NESTS:
				canvas.draw_circle(p.call(nest.x, nest.y), w.call(0.9), tint.call(STRAW_DARK))
				canvas.draw_circle(p.call(nest.x, nest.y), w.call(0.55), tint.call(STRAW))
			# Porticina a est e scaletta verso il recinto.
			var door := Rect2(p.call(COOP_HOUSE_RECT.end.x - 0.5, 0.0), Vector2(0.5, 1.6) * scale)
			canvas.draw_rect(door, tint.call(OUTLINE))
			canvas.draw_line(p.call(COOP_HOUSE_RECT.end.x, 0.4), p.call(COOP_HOUSE_RECT.end.x + 2.6, 1.6), tint.call(WOOD), w.call(0.3), true)
			canvas.draw_line(p.call(COOP_HOUSE_RECT.end.x, 1.2), p.call(COOP_HOUSE_RECT.end.x + 2.6, 2.4), tint.call(WOOD), w.call(0.3), true)
			for i in range(4):
				var rung := 0.5 + float(i) * 0.65
				canvas.draw_line(p.call(COOP_HOUSE_RECT.end.x + rung, 0.4 + rung * 0.46), p.call(COOP_HOUSE_RECT.end.x + rung, 1.2 + rung * 0.46),
					tint.call(WOOD_DARK), w.call(0.2), true)
		"stable":
			# Cortile davanti: terra battuta, paglia sparsa, letame, la mangiatoia contro il muro.
			canvas.draw_rect(Rect2(p.call(STABLE_YARD_RECT.position.x, STABLE_YARD_RECT.position.y), STABLE_YARD_RECT.size * scale),
				tint.call(STABLE_YARD))
			for bit in STABLE_STRAW_BITS:
				canvas.draw_line(p.call(bit.x, bit.y), p.call(bit.x + 0.9, bit.y - 0.4), tint.call(STRAW), w.call(0.22), true)
			for dung in STABLE_DUNG:
				canvas.draw_circle(p.call(dung.x, dung.y), w.call(0.45), tint.call(STABLE_DUNG_COLOR))
			var stable_trough := Rect2(p.call(STABLE_TROUGH_RECT.position.x, STABLE_TROUGH_RECT.position.y), STABLE_TROUGH_RECT.size * scale)
			canvas.draw_rect(stable_trough, tint.call(WOOD_DARK))
			canvas.draw_rect(stable_trough.grow(-w.call(0.35)), tint.call(PEN_HAY))
			# Steccato del cortile, aperto al centro del lato sud dal cancelletto.
			var yard_left := STABLE_YARD_RECT.position.x
			var yard_right := STABLE_YARD_RECT.end.x
			var yard_top := STABLE_YARD_RECT.position.y
			var yard_bottom := STABLE_YARD_RECT.end.y
			var fence_runs := [
				[Vector2(STABLE_GATE_HALF_WIDTH, yard_bottom), Vector2(yard_right, yard_bottom), Vector2(yard_right, yard_top)],
				[Vector2(yard_left, yard_top), Vector2(yard_left, yard_bottom), Vector2(-STABLE_GATE_HALF_WIDTH, yard_bottom)],
			]
			for fence_run in fence_runs:
				var rope := PackedVector2Array()
				for corner in fence_run:
					rope.append(p.call((corner as Vector2).x, (corner as Vector2).y))
				canvas.draw_polyline(rope, tint.call(PEN_ROPE), w.call(0.25), true)
				for side_index in range(fence_run.size() - 1):
					var from: Vector2 = fence_run[side_index]
					var to: Vector2 = fence_run[side_index + 1]
					var posts := maxi(int(round(from.distance_to(to) / 3.0)), 1)
					for i in range(posts + 1):
						var at := from.lerp(to, float(i) / float(posts))
						canvas.draw_circle(p.call(at.x, at.y), w.call(0.5), tint.call(WOOD_DARK))
						canvas.draw_circle(p.call(at.x, at.y), w.call(0.32), tint.call(WOOD))
			for bar_y in [-0.3, 0.3]:
				canvas.draw_line(p.call(-STABLE_GATE_HALF_WIDTH, yard_bottom + bar_y), p.call(STABLE_GATE_HALF_WIDTH, yard_bottom + bar_y),
					tint.call(WOOD), w.call(0.3), true)
			# Stalla coperta: due falde di paglia (nord più scura), righe della paglia, colmo, bordo.
			var roof := STABLE_ROOF_RECT
			canvas.draw_rect(Rect2(p.call(roof.position.x, roof.position.y), Vector2(roof.size.x, STABLE_RIDGE_Y - roof.position.y) * scale),
				tint.call(STRAW_DARK))
			canvas.draw_rect(Rect2(p.call(roof.position.x, STABLE_RIDGE_Y), Vector2(roof.size.x, roof.end.y - STABLE_RIDGE_Y) * scale),
				tint.call(STRAW))
			var stroke_x := roof.position.x + 0.8
			while stroke_x < roof.end.x - 0.4:
				canvas.draw_line(p.call(stroke_x, roof.position.y + 0.5), p.call(stroke_x, STABLE_RIDGE_Y - 0.6), tint.call(STRAW), w.call(0.18), true)
				canvas.draw_line(p.call(stroke_x, STABLE_RIDGE_Y + 0.6), p.call(stroke_x, roof.end.y - 0.5), tint.call(STRAW_DARK), w.call(0.18), true)
				stroke_x += 1.3
			canvas.draw_line(p.call(roof.position.x, STABLE_RIDGE_Y), p.call(roof.end.x, STABLE_RIDGE_Y), tint.call(WOOD_DARK), w.call(0.6), true)
			canvas.draw_rect(Rect2(p.call(roof.position.x, roof.position.y), roof.size * scale), tint.call(OUTLINE), false, w.call(0.3))
			# Muro d'argilla sul davanti, la porta larga di assi, i pali agli angoli.
			canvas.draw_rect(Rect2(p.call(roof.position.x, roof.end.y), Vector2(roof.size.x, STABLE_WALL_DEPTH) * scale), tint.call(CLAY_WALL))
			canvas.draw_rect(Rect2(p.call(STABLE_DOOR_RECT.position.x, STABLE_DOOR_RECT.position.y), STABLE_DOOR_RECT.size * scale),
				tint.call(WOOD))
			for plank in range(1, 4):
				var plank_x := STABLE_DOOR_RECT.position.x + STABLE_DOOR_RECT.size.x * float(plank) / 4.0
				canvas.draw_line(p.call(plank_x, STABLE_DOOR_RECT.position.y), p.call(plank_x, STABLE_DOOR_RECT.end.y), tint.call(WOOD_DARK),
					w.call(0.18), true)
			for corner in [Vector2(roof.position.x, roof.position.y), Vector2(roof.end.x, roof.position.y),
					Vector2(roof.position.x, roof.end.y + STABLE_WALL_DEPTH), Vector2(roof.end.x, roof.end.y + STABLE_WALL_DEPTH)]:
				canvas.draw_circle(p.call(corner.x, corner.y), w.call(0.7), tint.call(WOOD_DARK))
				canvas.draw_circle(p.call(corner.x, corner.y), w.call(0.45), tint.call(WOOD))
		"spinning_hut":
			var walls := Rect2(p.call(SPINNING_HUT_RECT.position.x, SPINNING_HUT_RECT.position.y), SPINNING_HUT_RECT.size * scale)
			canvas.draw_rect(walls, tint.call(WOOD_DARK))
			canvas.draw_rect(walls.grow(-float(w.call(0.45))), tint.call(BRANCH_ROOF))
			canvas.draw_line(p.call(-1.2, SPINNING_HUT_RECT.position.y + 0.45), p.call(-1.2, SPINNING_HUT_RECT.end.y - 0.45),
				tint.call(BRANCH_ROOF_DARK), w.call(0.35), true)
			var door := Rect2(p.call(SPINNING_HUT_DOOR_RECT.position.x, SPINNING_HUT_DOOR_RECT.position.y), SPINNING_HUT_DOOR_RECT.size * scale)
			canvas.draw_rect(door, tint.call(CLOTHING_HUT_DOOR))
			# Fuso: asta col disco (fusaiola) e un po' di filo avvolto.
			canvas.draw_line(p.call(3.2, -3.4), p.call(3.2, 1.4), tint.call(WOOD), w.call(0.3), true)
			canvas.draw_circle(p.call(3.2, 0.6), w.call(0.8), tint.call(STONE))
			canvas.draw_circle(p.call(3.2, -1.6), w.call(0.45), tint.call(SPINNING_FLAX_FIBER))
			# Paletto con la matassa di fibra appesa.
			canvas.draw_line(p.call(4.4, -1.0), p.call(4.4, 3.6), tint.call(WOOD_DARK), w.call(0.35), true)
			for i in range(4):
				var x := 3.8 + float(i) * 0.4
				canvas.draw_line(p.call(4.4, -0.6), p.call(x, 2.6), tint.call(SPINNING_FLAX_FIBER if i % 2 == 0 else SPINNING_FLAX_FIBER_DARK),
					w.call(0.22), true)
		"field_plot":
			# Appezzamento (2026-11-15): la stessa terra a solchi del campo (FieldShape) su tutta la microcella, con quattro
			# paletti agli angoli dove arriverà il recinto.
			canvas.draw_rect(Rect2(p.call(-5.0, -5.0), Vector2(10.0, 10.0) * scale), tint.call(GARDEN_SOIL))
			for i in range(3):
				var furrow_y := -2.8 + float(i) * 2.8
				canvas.draw_line(p.call(-4.0, furrow_y), p.call(4.0, furrow_y + 0.15), tint.call(GARDEN_FURROW), w.call(0.4), true)
			for stake in [Vector2(-4.3, -4.3), Vector2(4.3, -4.3), Vector2(4.3, 4.3), Vector2(-4.3, 4.3)]:
				canvas.draw_circle(p.call(stake.x, stake.y), w.call(0.55), tint.call(WOOD_DARK))
		"hay_meadow_plot":
			# Appezzamento di prato (2026-12-02): l'erba del Prato da foraggio (FieldShape) con quattro bastoni agli angoli.
			canvas.draw_rect(Rect2(p.call(-5.0, -5.0), Vector2(10.0, 10.0) * scale), tint.call(FieldShape.MEADOW_GRASS))
			for i in range(5):
				var tuft: Vector2 = p.call(-3.6 + float(i) * 1.8, -2.0 + float(i % 3) * 2.0)
				canvas.draw_line(tuft, tuft + Vector2(-0.4, -1.0) * scale, tint.call(FieldShape.MEADOW_GRASS_DARK), w.call(0.25), true)
				canvas.draw_line(tuft, tuft + Vector2(0.4, -1.1) * scale, tint.call(FieldShape.MEADOW_GRASS_LIGHT), w.call(0.25), true)
			for stake in [Vector2(-4.4, -4.4), Vector2(4.4, -4.4), Vector2(4.4, 4.4), Vector2(-4.4, 4.4)]:
				canvas.draw_circle(p.call(stake.x, stake.y), w.call(0.4), tint.call(WOOD_DARK))
		"trial_garden":
			var bed := Rect2(p.call(GARDEN_BED_RECT.position.x, GARDEN_BED_RECT.position.y), GARDEN_BED_RECT.size * scale)
			canvas.draw_rect(bed, tint.call(GARDEN_SOIL))
			for i in range(4):
				var y := GARDEN_BED_RECT.position.y + 1.0 + float(i) * 1.6
				canvas.draw_line(p.call(GARDEN_BED_RECT.position.x + 0.5, y), p.call(GARDEN_BED_RECT.end.x - 0.5, y + 0.15),
					tint.call(GARDEN_FURROW), w.call(0.35), true)
			for i in GARDEN_WATTLE_FROM:
				var a: Vector2 = GARDEN_STAKES[i]
				var b: Vector2 = GARDEN_STAKES[(i + 1) % GARDEN_STAKES.size()]
				canvas.draw_line(p.call(a.x, a.y), p.call(b.x, b.y), tint.call(WOOD), w.call(0.25), true)
			for stake in GARDEN_STAKES:
				canvas.draw_circle(p.call(stake.x, stake.y), w.call(0.4), tint.call(WOOD_DARK))
			canvas.draw_colored_polygon(_blob_polygon(p.call(GARDEN_HEAP_CENTER.x, GARDEN_HEAP_CENTER.y), w.call(0.9), 600, 8, 0.8, 1.1),
				tint.call(GARDEN_SOIL))
		"farmer_hut":
			var walls := Rect2(p.call(FARMER_HUT_RECT.position.x, FARMER_HUT_RECT.position.y), FARMER_HUT_RECT.size * scale)
			canvas.draw_rect(walls, tint.call(WOOD_DARK))
			# Tetto di frasche (2026-11-15: niente paglia prima dell'Agricoltura).
			canvas.draw_rect(walls.grow(-float(w.call(0.45))), tint.call(BRANCH_ROOF))
			canvas.draw_line(p.call(0.0, FARMER_HUT_RECT.position.y + 0.45), p.call(0.0, FARMER_HUT_RECT.end.y - 0.45),
				tint.call(BRANCH_ROOF_DARK), w.call(0.35), true)
			var door := Rect2(p.call(FARMER_HUT_DOOR_RECT.position.x, FARMER_HUT_DOOR_RECT.position.y), FARMER_HUT_DOOR_RECT.size * scale)
			canvas.draw_rect(door, tint.call(CLOTHING_HUT_DOOR))
			# Attrezzi appoggiati a est: due manici, uno con la pietra forata, uno con la lama.
			canvas.draw_line(p.call(3.3, -2.6), p.call(3.7, 1.8), tint.call(WOOD), w.call(0.35), true)
			canvas.draw_circle(p.call(3.6, 0.9), w.call(0.45), tint.call(STONE))
			canvas.draw_line(p.call(4.2, -2.2), p.call(4.3, 2.0), tint.call(WOOD), w.call(0.35), true)
			canvas.draw_line(p.call(4.3, -2.2), p.call(4.8, -1.6), tint.call(SLAB_EDGE), w.call(0.4), true)
			# Bastoni a ovest.
			for i in range(3):
				var y := -1.4 + float(i) * 0.5
				canvas.draw_line(p.call(-4.6, y), p.call(-3.2, y + 0.3), tint.call(WOOD), w.call(0.3), true)
		"clay_oven":
			# Base di pietre: un anello di sassi attorno alla cupola.
			for i in range(10):
				var angle := TAU * float(i) / 10.0
				var stone_pos: Vector2 = center + Vector2(cos(angle), sin(angle)) * w.call(OVEN_BASE_RADIUS)
				canvas.draw_circle(stone_pos, w.call(0.9), tint.call(SLAB_EDGE))
				canvas.draw_circle(stone_pos, w.call(0.7), tint.call(STONE))
			canvas.draw_circle(center, w.call(OVEN_DOME_RADIUS), tint.call(CLAY_WALL))
			canvas.draw_circle(p.call(-0.5, -0.6), w.call(OVEN_DOME_RADIUS * 0.6), tint.call(OVEN_CLAY_LIGHT))
			var mouth := Rect2(p.call(OVEN_MOUTH_RECT.position.x, OVEN_MOUTH_RECT.position.y), OVEN_MOUTH_RECT.size * scale)
			canvas.draw_rect(mouth, tint.call(OVEN_MOUTH))
			canvas.draw_circle(center, w.call(0.6), tint.call(OVEN_MOUTH))
		"small_granary":
			# Granaio tondo a ovest: quattro pietre, muro d'argilla, tetto conico di frasche col nodo in cima.
			var silo: Vector2 = p.call(GRANARY_SILO_CENTER.x, GRANARY_SILO_CENTER.y)
			for i in range(4):
				var angle := TAU * (float(i) + 0.5) / 4.0
				var stilt: Vector2 = silo + Vector2(cos(angle), sin(angle)) * w.call(GRANARY_STILT_RADIUS)
				canvas.draw_circle(stilt, w.call(0.9), tint.call(SLAB_EDGE))
				canvas.draw_circle(stilt, w.call(0.7), tint.call(STONE))
			canvas.draw_circle(silo, w.call(GRANARY_WALL_RADIUS), tint.call(CLAY_WALL))
			canvas.draw_circle(silo, w.call(GRANARY_ROOF_RADIUS), tint.call(BRANCH_ROOF))
			for i in range(8):
				var angle := TAU * float(i) / 8.0
				var dir := Vector2(cos(angle), sin(angle))
				canvas.draw_line(silo + dir * w.call(0.6), silo + dir * w.call(GRANARY_ROOF_RADIUS),
					tint.call(BRANCH_ROOF_DARK), w.call(0.2), true)
			canvas.draw_circle(silo, w.call(0.7), tint.call(WOOD_DARK))
			# Capanna del lavoro a est: muro d'argilla, tetto di frasche a due falde, porta a sud.
			var house := Rect2(p.call(GRANARY_HOUSE_RECT.position.x, GRANARY_HOUSE_RECT.position.y), GRANARY_HOUSE_RECT.size * scale)
			canvas.draw_rect(house, tint.call(CLAY_WALL))
			var roof := Rect2(p.call(GRANARY_HOUSE_ROOF_RECT.position.x, GRANARY_HOUSE_ROOF_RECT.position.y),
				GRANARY_HOUSE_ROOF_RECT.size * scale)
			canvas.draw_rect(roof, tint.call(BRANCH_ROOF))
			var ridge_y := GRANARY_HOUSE_ROOF_RECT.get_center().y
			canvas.draw_line(p.call(GRANARY_HOUSE_ROOF_RECT.position.x, ridge_y), p.call(GRANARY_HOUSE_ROOF_RECT.end.x, ridge_y),
				tint.call(WOOD_DARK), w.call(0.35), true)
			for i in range(5):
				var x := GRANARY_HOUSE_ROOF_RECT.position.x + 0.8 + float(i) * 1.55
				canvas.draw_line(p.call(x, GRANARY_HOUSE_ROOF_RECT.position.y + 0.3), p.call(x + 0.3, ridge_y - 0.3),
					tint.call(BRANCH_ROOF_DARK), w.call(0.2), true)
				canvas.draw_line(p.call(x, ridge_y + 0.3), p.call(x + 0.3, GRANARY_HOUSE_ROOF_RECT.end.y - 0.3),
					tint.call(BRANCH_ROOF_DARK), w.call(0.2), true)
			var door := Rect2(p.call(GRANARY_DOOR_RECT.position.x, GRANARY_DOOR_RECT.position.y), GRANARY_DOOR_RECT.size * scale)
			canvas.draw_rect(door, tint.call(CLOTHING_HUT_DOOR))
		"waste_pit":
			# Bordo di terra, fondo scuro, poi gli scarti sopra il fondo.
			canvas.draw_colored_polygon(_blob_polygon(center, w.call(WASTE_PIT_RIM_RADIUS), 500, 12, 0.9, 1.06), tint.call(WASTE_PIT_RIM))
			canvas.draw_colored_polygon(_blob_polygon(center, w.call(WASTE_PIT_HOLE_RADIUS), 501, 10, 0.85, 1.05), tint.call(WASTE_PIT_HOLE))
			canvas.draw_colored_polygon(_blob_polygon(p.call(0.9, 0.8), w.call(0.9), 502, 7, 0.7, 1.1), tint.call(WASTE_PIT_SCRAP_HIDE))
			canvas.draw_colored_polygon(_blob_polygon(p.call(-1.1, 1.2), w.call(0.55), 503), tint.call(WASTE_PIT_SCRAP_STONE))
			canvas.draw_line(p.call(-1.6, -0.9), p.call(1.0, -1.5), tint.call(WOOD), w.call(0.35), true)
		"teaching_stump":
			# Ceppo: corteccia scura, sezione chiara, due anelli. Poi i banchi, ognuno col suo bordo scuro sotto.
			var stump_center: Vector2 = p.call(TEACHING_STUMP_CENTER.x, TEACHING_STUMP_CENTER.y)
			canvas.draw_circle(stump_center, w.call(TEACHING_STUMP_RADIUS), tint.call(LOG_BARK))
			canvas.draw_circle(stump_center, w.call(TEACHING_STUMP_RADIUS * 0.8), tint.call(LOG_END))
			canvas.draw_arc(stump_center, w.call(TEACHING_STUMP_RADIUS * 0.5), 0.0, TAU, 16, tint.call(LOG_RING), w.call(0.18), true)
			canvas.draw_arc(stump_center, w.call(TEACHING_STUMP_RADIUS * 0.22), 0.0, TAU, 12, tint.call(LOG_RING), w.call(0.15), true)
			for i in range(TEACHING_STUMP_SEATS.size()):
				var seat: Vector3 = TEACHING_STUMP_SEATS[i]
				canvas.draw_colored_polygon(
					_blob_polygon(p.call(seat.x, seat.y + 0.2), w.call(seat.z), 400 + i, 8, 0.85, 1.1), tint.call(SLAB_EDGE)
				)
				canvas.draw_colored_polygon(
					_blob_polygon(p.call(seat.x, seat.y), w.call(seat.z), 400 + i, 8, 0.85, 1.1),
					tint.call(STACKED_STONES_PILE_COLORS[i % STACKED_STONES_PILE_COLORS.size()])
				)
		"stone_ford":
			# Guado sul gradino diagonale (2026-11-28): `ford_stretch` allunga la fila (le distanze, non le pietre) e, se
			# lunga, aggiunge le pietre di mezzo (stone_ford_stones).
			var ford_stones := stone_ford_stones(ford_stretch)
			for i in range(ford_stones.size()):
				var ford_stone: Vector3 = ford_stones[i]
				canvas.draw_colored_polygon(
					_blob_polygon(p.call(ford_stone.x, ford_stone.y + 0.25), w.call(ford_stone.z), 900 + i, 8, 0.85, 1.1),
					tint.call(SLAB_EDGE)
				)
				canvas.draw_colored_polygon(
					_blob_polygon(p.call(ford_stone.x, ford_stone.y), w.call(ford_stone.z), 900 + i, 8, 0.85, 1.1),
					tint.call(STACKED_STONES_PILE_COLORS[i % STACKED_STONES_PILE_COLORS.size()])
				)
		"stacked_stones":
			# Dal basso in alto: pelle, cumulo, ossa (assi cardinali), rametti (diagonali). Sagome irregolari
			# deterministiche (seed fisso), stabili tra un ridisegno e l'altro; disposizione regolare a raggiera.
			canvas.draw_colored_polygon(
				_blob_polygon(center, w.call(STACKED_STONES_HIDE_RADIUS), 200, STACKED_STONES_HIDE_VERTICES, 0.9, 1.08),
				tint.call(HideIcon.HIDE_COLOR)
			)
			for i in range(STACKED_STONES_PILE.size()):
				var stone: Vector3 = STACKED_STONES_PILE[i]
				canvas.draw_colored_polygon(
					_blob_polygon(p.call(stone.x, stone.y), w.call(stone.z), i), tint.call(STACKED_STONES_PILE_COLORS[i])
				)
			for i in range(4):
				var bone_dir := Vector2.RIGHT.rotated(TAU * float(i) / 4.0)
				var bone_inner: Vector2 = p.call(bone_dir.x * STACKED_STONES_BONE_INNER, bone_dir.y * STACKED_STONES_BONE_INNER)
				var bone_outer: Vector2 = p.call(bone_dir.x * STACKED_STONES_BONE_OUTER, bone_dir.y * STACKED_STONES_BONE_OUTER)
				canvas.draw_line(bone_inner, bone_outer, tint.call(BoneIcon.BONE_COLOR), w.call(STACKED_STONES_BONE_WIDTH), true)
				# Estremità doppie dell'osso: due cerchietti affiancati per lato, perpendicolari all'osso.
				var side: Vector2 = bone_dir.orthogonal() * w.call(STACKED_STONES_BONE_KNOB_RADIUS * 0.7)
				for end_point in [bone_inner, bone_outer]:
					canvas.draw_circle(end_point + side, w.call(STACKED_STONES_BONE_KNOB_RADIUS), tint.call(BoneIcon.BONE_COLOR))
					canvas.draw_circle(end_point - side, w.call(STACKED_STONES_BONE_KNOB_RADIUS), tint.call(BoneIcon.BONE_COLOR))
			for i in range(4):
				var stick_dir := Vector2.RIGHT.rotated(TAU * (float(i) + 0.5) / 4.0)
				canvas.draw_line(
					p.call(stick_dir.x * STACKED_STONES_STICK_INNER, stick_dir.y * STACKED_STONES_STICK_INNER),
					p.call(stick_dir.x * STACKED_STONES_STICK_OUTER, stick_dir.y * STACKED_STONES_STICK_OUTER),
					tint.call(StickIcon.STICK_COLOR_DARK), w.call(STACKED_STONES_STICK_WIDTH), true
				)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# Segno della specie tenuta nella stalla (2026-11-19, richiesta utente): una tavoletta sulla falda sud del tetto con la
# sagoma dell'animale di fianco. `canvas_center` come in draw (centro dell'ingombro). Specie senza sagoma: niente.
static func draw_species_sign(canvas: CanvasItem, species: String, canvas_center: Vector2, scale: float = 1.0) -> void:
	var look: Dictionary = STABLE_SIGN_ANIMALS.get(species, {})
	if look.is_empty():
		return
	canvas.draw_set_transform(canvas_center, 0.0, Vector2.ONE)
	var p := func(x: float, y: float) -> Vector2: return Vector2(x, y) * scale
	var w := func(width: float) -> float: return width * scale
	var board := STABLE_SIGN_RECT
	canvas.draw_rect(Rect2(p.call(board.position.x, board.position.y), board.size * scale), WOOD_DARK)
	canvas.draw_rect(Rect2(p.call(board.position.x + 0.4, board.position.y + 0.4), (board.size - Vector2(0.8, 0.8)) * scale),
		STABLE_SIGN_BOARD)
	var color: Color = look["color"]
	var dark := color.darkened(0.3)
	var rx := float(look["rx"])
	var ry := float(look["ry"])
	var leg := float(look["leg"])
	var head := float(look["head"])
	var feature := String(look["feature"])
	var c := board.get_center() + Vector2(-0.5, -0.1 - leg * 0.35)
	for leg_x in [-rx * 0.65, -rx * 0.35, rx * 0.35, rx * 0.65]:
		canvas.draw_line(p.call(c.x + leg_x, c.y + ry * 0.5), p.call(c.x + leg_x, c.y + ry * 0.5 + leg), dark, w.call(0.35), true)
	# Coda.
	canvas.draw_line(p.call(c.x - rx * 0.95, c.y - ry * 0.2), p.call(c.x - rx - 0.4, c.y + ry * 0.4), dark, w.call(0.22), true)
	var body := PackedVector2Array()
	for i in range(16):
		var angle := TAU * float(i) / 16.0
		body.append(p.call(c.x + cos(angle) * rx, c.y + sin(angle) * ry))
	canvas.draw_colored_polygon(body, color)
	var head_center := Vector2(c.x + rx + head * 0.5, c.y - ry * 0.55)
	canvas.draw_line(p.call(c.x + rx * 0.7, c.y - ry * 0.2), p.call(head_center.x, head_center.y), color, w.call(head * 1.2), true)
	canvas.draw_circle(p.call(head_center.x, head_center.y), w.call(head), color)
	canvas.draw_circle(p.call(head_center.x + head * 0.35, head_center.y - head * 0.2), w.call(0.12), OUTLINE)
	match feature:
		"horns":
			canvas.draw_line(p.call(head_center.x - 0.1, head_center.y - head * 0.8),
				p.call(head_center.x - 0.8, head_center.y - head - 0.8), STABLE_HORN.darkened(0.3), w.call(0.22), true)
		"wide_horns":
			canvas.draw_line(p.call(head_center.x - 0.2, head_center.y - head * 0.7),
				p.call(head_center.x - 0.9, head_center.y - head - 0.6), STABLE_HORN, w.call(0.25), true)
			canvas.draw_line(p.call(head_center.x + 0.2, head_center.y - head * 0.7),
				p.call(head_center.x + 0.7, head_center.y - head - 0.7), STABLE_HORN, w.call(0.25), true)
		"wool":
			for i in range(5):
				canvas.draw_circle(p.call(c.x - rx * 0.7 + float(i) * rx * 0.35, c.y - ry * 0.75), w.call(0.45), color.lightened(0.15))
		"snout":
			canvas.draw_circle(p.call(head_center.x + head * 0.95, head_center.y + head * 0.15), w.call(head * 0.4), color.darkened(0.15))
		"long_ears":
			canvas.draw_line(p.call(head_center.x - 0.1, head_center.y - head * 0.8), p.call(head_center.x - 0.4, head_center.y - head - 1.0),
				color, w.call(0.3), true)
		"mane":
			canvas.draw_line(p.call(head_center.x - 0.2, head_center.y - head * 0.7), p.call(c.x + rx * 0.5, c.y - ry * 0.9),
				dark, w.call(0.35), true)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# Sagoma irregolare vista dall'alto (pietre e pelle delle pietre rituali): `vertices` vertici con raggio jittered attorno a
# `center` (stesso principio di MicroCellRenderer._pebble_blob_polygon), RNG locale seedata con `seed_index` così la
# forma è stabile tra un ridisegno e l'altro.
static func _blob_polygon(
	center: Vector2, radius: float, seed_index: int, vertices: int = STACKED_STONES_BLOB_VERTICES,
	jitter_min: float = 0.8, jitter_max: float = 1.12
) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_index
	var rotation := rng.randf_range(0.0, TAU)
	var points := PackedVector2Array()
	for v in range(vertices):
		var angle: float = rotation + TAU * float(v) / float(vertices)
		points.append(center + Vector2(cos(angle), sin(angle)) * radius * rng.randf_range(jitter_min, jitter_max))
	return points
