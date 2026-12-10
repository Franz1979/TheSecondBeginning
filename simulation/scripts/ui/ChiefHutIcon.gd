class_name ChiefHutIcon
extends Control

# Icona della Capanna del capo villaggio nella barra di costruzione (chief_hut, 2026-12-08, richiesta utente): vista di
# fronte, come le icone delle altre capanne. Cono alto di pelli a spicchi chiari e scuri, fascia ocra punteggiata di rosso,
# porta scura in basso sotto il portico d'accoglienza (due pali e una falda di pelli affumicate), i pali che spuntano
# incrociati in cima e il pennacchio rosso del capo. Stessi colori del disegno
# di mappa (ChiefHutShape). Registrata in IconRegistry.BUILDING_ICON_NODES.

const STRIPES: int = 6


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	# Disegno pensato in un quadrato di 10 unità centrato: scalato al lato minore del rettangolo.
	var unit := minf(size.x, size.y) / 10.0
	var origin := size * 0.5
	var p := func(x: float, y: float) -> Vector2:
		return origin + Vector2(x, y) * unit

	var apex: Vector2 = p.call(0.0, -2.9)
	var base_y := 4.4
	var half_base := 3.6
	# Spicchi di pelle alterni dalla punta alla base.
	for i in range(STRIPES):
		var x0 := lerpf(-half_base, half_base, float(i) / float(STRIPES))
		var x1 := lerpf(-half_base, half_base, float(i + 1) / float(STRIPES))
		draw_colored_polygon(PackedVector2Array([apex, p.call(x0, base_y), p.call(x1, base_y)]),
			ChiefHutShape.HIDE if i % 2 == 0 else ChiefHutShape.HIDE_SHADE)

	# Fascia dipinta a metà altezza: trapezio che segue i fianchi del cono, con i punti rossi.
	var band_top := 0.4
	var band_bottom := 1.1
	var half_at := func(y: float) -> float:
		return half_base * (y + 2.9) / (base_y + 2.9)
	draw_colored_polygon(PackedVector2Array([
		p.call(-half_at.call(band_top), band_top), p.call(half_at.call(band_top), band_top),
		p.call(half_at.call(band_bottom), band_bottom), p.call(-half_at.call(band_bottom), band_bottom),
	]), ChiefHutShape.OCHRE)
	for dot_x in [-1.25, -0.62, 0.0, 0.62, 1.25]:
		draw_circle(p.call(dot_x, (band_top + band_bottom) * 0.5), 0.16 * unit, ChiefHutShape.RED)

	# Porta scura in basso al centro.
	draw_colored_polygon(PackedVector2Array([p.call(-0.7, base_y), p.call(0.7, base_y), p.call(0.0, 2.6)]),
		ChiefHutShape.DOOR)

	# Contorno del cono.
	draw_polyline(PackedVector2Array([apex, p.call(-half_base, base_y), p.call(half_base, base_y), apex]),
		ChiefHutShape.OUTLINE, 0.14 * unit, true)

	# Portico d'accoglienza davanti alla porta: due pali e la falda di pelli affumicate.
	for pole_x in [-1.6, 1.6]:
		draw_line(p.call(pole_x, 2.6), p.call(pole_x, 4.6), ChiefHutShape.OUTLINE, 0.22 * unit, true)
	var porch := PackedVector2Array([p.call(-1.3, 1.95), p.call(1.3, 1.95), p.call(1.9, 2.75), p.call(-1.9, 2.75)])
	draw_colored_polygon(porch, ChiefHutShape.SMOKED)
	porch.append(porch[0])
	draw_polyline(porch, ChiefHutShape.OUTLINE, 0.1 * unit, true)

	# Pali incrociati che spuntano dalla punta.
	for tip in [Vector2(-0.75, -4.0), Vector2(0.75, -4.0), Vector2(-0.4, -4.2), Vector2(0.4, -4.2)]:
		draw_line(p.call(0.0, -2.75), p.call(tip.x, tip.y), ChiefHutShape.OUTLINE, 0.14 * unit, true)

	# Pennacchio del capo.
	draw_line(apex, p.call(0.0, -4.7), ChiefHutShape.OUTLINE, 0.12 * unit, true)
	var pennant := PackedVector2Array([p.call(0.0, -4.7), p.call(1.35, -4.3), p.call(0.0, -3.9)])
	draw_colored_polygon(pennant, ChiefHutShape.RED)
	pennant.append(pennant[0])
	draw_polyline(pennant, ChiefHutShape.OUTLINE, 0.07 * unit, true)
