class_name AnimalsSnapshot3D
extends RefCounted

# Gli animali visibili (selvatici, di passaggio, domestici, condotti), riletti a ogni fotogramma come le persone. Lo
# stesso oggetto si riusa ogni volta (clear()). Array paralleli.

# Id dell'animale (unico in tutto il gioco, per il passo che segue la strada fatta).
var ids := PackedInt32Array()
# Specie selvatica della sagoma (anche per i domestici: cane = "wolf", come nel 2D).
var species := PackedStringArray()
# Modello 3D dell'animale (2026-11-28): la specie domestica per i domestici (capra, cane...), altrimenti la selvatica.
var models := PackedStringArray()
# Posizione nel mondo 3D (x, z) in microcelle.
var positions := PackedVector2Array()
# Posizione in microcelle assolute del mondo (altezza del terreno).
var grounds := PackedVector2Array()
# Direzione di marcia come nel 2D (x = est, y = sud).
var facings := PackedVector2Array()
# Lunghezza della sagoma 2D (coda e orecchie comprese) in microcelle, già con la grandezza per età.
var lengths := PackedFloat32Array()
# Colore della sagoma 2D (i domestici col loro colore).
var colors := PackedColorArray()
var selected := PackedByteArray()
# Corde della cavezza (2026-11-28, come le disegna il 2D, LedAnimalBodyService.RopeDrawer), array paralleli a parte, una
# voce per corda: indice dell'animale condotto (negli array sopra), capo della corda (mano di chi lo conduce o paletto se è
# legato) nel mondo 3D (x, z) e in microcelle assolute, 1 = legato al paletto.
var leash_animals := PackedInt32Array()
var leash_hands := PackedVector2Array()
var leash_grounds := PackedVector2Array()
var leash_tied := PackedByteArray()


func clear() -> void:
	leash_animals.clear()
	leash_hands.clear()
	leash_grounds.clear()
	leash_tied.clear()
	ids.clear()
	species.clear()
	models.clear()
	positions.clear()
	grounds.clear()
	facings.clear()
	lengths.clear()
	colors.clear()
	selected.clear()


func size() -> int:
	return positions.size()
