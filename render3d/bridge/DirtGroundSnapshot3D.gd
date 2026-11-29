class_name DirtGroundSnapshot3D
extends RefCounted

# Le mattonelle dell'edificio "Terra battuta" di una cella (e, se BEATEN_UNDER_BUILDINGS, la terra sotto gli altri edifici), come le disegna il 2D: microcella e lati che
# confinano con un altro fondo o edificio ("dirt_neighbors", bit 1 << lato, ordine N, E, S, O). Array paralleli.

var positions: Array[Vector2i] = []
var neighbor_masks := PackedByteArray()
# Quanto è battuta, tra 0 e 1: 1 = finita; in cantiere = lavoro fatto (BuildingConstructionStage.labor_progress).
var strengths := PackedFloat32Array()
# Quanto è più scura, tra 0 e 1 (es. sotto il sito di deposito): canale G della maschera, letto dallo shader.
var shades := PackedFloat32Array()
# 1 = mattonella dell'edificio "Terra battuta" (marrone scuro nel 3D), 0 = terra sotto un altro edificio (chiara):
# canale B della maschera (2026-11-21, richiesta utente). DirtGround3D.PATH_TILE (2026-11-29) = sotto un sentiero di
# ciottoli, a metà tra le due.
var tiles := PackedByteArray()
# Pezzi di sentiero di ciottoli finiti (2026-11-28): sotto i sassi una striscia di terra chiara (PathStrip3D), coi loro
# vicini di sentiero (linear_neighbors, bit 1 << lato, N E S O). Anche quelli con la terra battuta del 2D (in positions),
# dove la striscia passa sopra la mattonella.
var path_positions: Array[Vector2i] = []
var path_masks := PackedByteArray()
# Raccordi tra sentiero e guado (2026-11-28, GameStateReader.ford_links): coppie [inizio, fine] in microcelle della cella,
# dal sentiero alla prima pietra del guado. Striscia di terra anche lì (PathStrip3D), sopra l'erba del bordo.
var ford_links := PackedVector2Array()


func size() -> int:
	return positions.size()
