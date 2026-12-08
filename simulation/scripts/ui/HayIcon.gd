class_name HayIcon
extends Control

# Icona del fieno (2026-12-06, richiesta utente — prima mostrava la "H" del fallback): un mucchietto sciolto di erba secca,
# senza laccio, verde-giallo con qualche filo più verde. Distinta dalla paglia (StrawIcon: covone giallo legato a metà).
# Disegnata a mano come StrawIcon, riempie il proprio Rect2.

const COLOR_HAY := Color(0.78, 0.74, 0.40, 1.0)
const COLOR_HAY_DARK := Color(0.60, 0.58, 0.28, 1.0)
const COLOR_HAY_GREEN := Color(0.52, 0.62, 0.30, 1.0)
const BLADE_COUNT := 11


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var w := size.x
	var h := size.y
	var unit := minf(w, h)
	# Base del mucchietto: una cupola bassa piena.
	var mound := PackedVector2Array()
	var segments := 12
	for i in range(segments + 1):
		var angle := PI + PI * float(i) / float(segments)
		mound.append(Vector2(0.5 * w + cos(angle) * 0.42 * w, 0.90 * h + sin(angle) * 0.38 * h))
	draw_colored_polygon(mound, COLOR_HAY_DARK)
	# Fili sciolti che escono dal mucchio in direzioni diverse, leggermente curvi.
	var width := maxf(unit * 0.045, 1.0)
	for i in range(BLADE_COUNT):
		var t := float(i) / float(BLADE_COUNT - 1) - 0.5
		var base := Vector2((0.5 + t * 0.70) * w, (0.86 - (0.25 - absf(t)) * 0.30) * h)
		var tip := Vector2((0.5 + t * 0.95) * w + sin(float(i) * 2.3) * 0.06 * w, (0.22 + absf(t) * 0.55) * h)
		var mid := (base + tip) * 0.5 + Vector2(sin(float(i) * 1.7) * 0.07 * w, 0.0)
		var color := COLOR_HAY_GREEN if i % 4 == 1 else (COLOR_HAY if i % 2 == 0 else COLOR_HAY_DARK)
		draw_polyline(PackedVector2Array([base, mid, tip]), color, width, true)
