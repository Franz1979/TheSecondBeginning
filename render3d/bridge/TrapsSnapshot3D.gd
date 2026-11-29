class_name TrapsSnapshot3D
extends RefCounted

# Le trappole montate di UNA cella (2026-11-27), come le disegna il 2D (PlacedTrapLayer): quelle armate
# (TrapService.traps_in_macro_cell) e quelle rotte, cioè i posti a riposo (TrapService.broken_in_macro_cell). Un pezzo per
# riga: ogni trappola è un modello, l'imbuto di caccia anche i pali e le corde delle sue braccia (GameStateReader.
# traps_snapshot). Posizioni in microcelle, coordinate locali della cella. Array paralleli.

# Modello di Traps3D.MODELS (rete, nassa_rotta, imbuto_palo...).
var models := PackedStringArray()
var positions := PackedVector2Array()
# Verso del modello in pianta (radianti, come l'angolo del 2D: 0 = est, positivo verso sud).
var angles := PackedFloat32Array()
# Lunghezza lungo il verso, in microcelle (solo le corde delle braccia dell'imbuto; 0 = grandezza del modello).
var lengths := PackedFloat32Array()
# 1 = nell'acqua (la nassa: sulla superficie del ruscello), 0 = sul terreno.
var in_water := PackedByteArray()


func size() -> int:
	return models.size()


func add(model: String, position: Vector2, angle: float, length := 0.0, water := false) -> void:
	models.append(model)
	positions.append(position)
	angles.append(angle)
	lengths.append(length)
	in_water.append(1 if water else 0)
