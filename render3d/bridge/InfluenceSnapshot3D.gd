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


func size() -> int:
	return colors.size()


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
	return signature
