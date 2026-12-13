class_name InfluenceSnapshot3D
extends RefCounted

# I cerchi di influenza da mostrare in UNA cella, come li mostra il 2D in quel momento:
#   - InfluenceLayerOverlay (layer 🎭 👑 🌙 🪰 acceso, solo sulla macrocella corrente): un gruppo "unione", i cerchi di
#     tutti gli edifici che toccano la cella come un'area sola (riempimento uniforme, solo il contorno esterno);
#   - InfluenceFootprintOverlay (bottone "Mostra influenza" con dissolvenza, anteprima al passaggio del mouse): un gruppo
#     per tipo, cerchio singolo.
# Centri in microcelle locali della cella (anche fuori dalla cella: il cerchio si disegna intero, come nel 2D), raggi in
# microcelle. Array paralleli, un elemento per gruppo.

var colors: Array[Color] = []
# Trasparenza del riempimento e opacità del bordo (dissolvenza dell'impronta già applicata).
var fill_alphas := PackedFloat32Array()
var border_alphas := PackedFloat32Array()
# true = area unica (layer), false = cerchi indipendenti (impronta).
var unions: Array[bool] = []
# Per gruppo: PackedVector3Array di (centro.x, centro.y, raggio).
var circles: Array[PackedVector3Array] = []

# Territorio del popolo (2026-12-12, passo 3 del territorio — layer Influenza politica/culturale/religiosa), un gruppo per
# layer acceso: poligoni da riempire e polilinee del bordo esterno, in microcelle locali della cella
# (InfluenceLayerOverlay.territory_geometry). La firma usa solo tipo e chiave dei cambi (edifici + allargamenti), non i punti.
var territory_colors: Array[Color] = []
var territory_polygons: Array = []
var territory_outlines: Array = []
# Territorio consolidato (riempito pieno; il resto del territorio è la fascia recente, più chiara).
var territory_consolidated: Array = []
var territory_keys: Array = []


func size() -> int:
	return colors.size() + territory_colors.size()


func add_territory(color: Color, polygons: Array, outlines: Array, consolidated: Array, key: Array) -> void:
	if polygons.is_empty():
		return
	territory_consolidated.append(consolidated)
	territory_colors.append(color)
	territory_polygons.append(polygons)
	territory_outlines.append(outlines)
	territory_keys.append(key)


func add(color: Color, fill_alpha: float, border_alpha: float, union: bool, group_circles: PackedVector3Array) -> void:
	if group_circles.is_empty():
		return
	colors.append(color)
	fill_alphas.append(fill_alpha)
	border_alphas.append(border_alpha)
	unions.append(union)
	circles.append(group_circles)


# Impronta per Cell3D.needs_refresh (solo valori, confrontati per valore).
func signature() -> Array:
	var signature: Array = [fill_alphas, border_alphas]
	for i in range(colors.size()):
		signature.append(colors[i])
		signature.append(unions[i])
		signature.append(circles[i])
	for i in range(territory_colors.size()):
		signature.append(territory_colors[i])
		signature.append(territory_keys[i])
	return signature
