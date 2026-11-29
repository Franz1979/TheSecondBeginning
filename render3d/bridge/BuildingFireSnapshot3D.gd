class_name BuildingFireSnapshot3D
extends RefCounted

# Gli edifici in fiamme di UNA cella (2026-11-28, incendio negli edifici — Building.fire_level, BuildingFireService), dallo
# stesso elenco di edifici che disegna il 2D. Posizioni e ingombri in microcelle, coordinate locali della cella. Array
# paralleli.

var centers := PackedVector2Array()
# Ingombro (larghezza, profondità) in microcelle, già ruotato come nel 2D.
var sizes := PackedVector2Array()
# Fase del fuoco (BuildingFireService.phase_of): 0 principio, 1 pieno, 2 devastante.
var phases := PackedByteArray()
# Seme fisso per edificio (id): posizione delle fiamme.
var seeds := PackedInt32Array()


func size() -> int:
	return centers.size()
