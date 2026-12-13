class_name SpindleIcon
extends Control

# Icona disegnata "fuso" (2026-12-13, richiesta utente — Filatura): un'asta di legno in diagonale con la fusaiola d'osso
# (un disco schiacciato visto un po' di sbieco) verso il basso e un gomitolo di filo avvolto sopra. Stesso schema di
# BoneAwlIcon: solo _draw(), coordinate relative, nessun randf().
#
# draw_into (statica) è la geometria vera, condivisa con DepositStorageIcons (icona nel magazzino sulla mappa).

const WOOD_COLOR := Color(0.55, 0.40, 0.22, 1.0)
const WOOD_OUTLINE_COLOR := Color(0.30, 0.20, 0.10, 1.0)
const BONE_COLOR := Color(0.92, 0.89, 0.80, 1.0)
const BONE_OUTLINE_COLOR := Color(0.50, 0.46, 0.37, 1.0)
const THREAD_COLOR := Color(0.86, 0.80, 0.62, 1.0)
const THREAD_DARK_COLOR := Color(0.66, 0.60, 0.44, 1.0)

# Asta: dalla punta in alto a destra al piede in basso a sinistra.
const SHAFT_TOP := Vector2(0.80, 0.10)
const SHAFT_BOTTOM := Vector2(0.22, 0.90)
# Lungo l'asta (0 = punta, 1 = piede): centro del filo avvolto e della fusaiola.
const THREAD_AT := 0.42
const WHORL_AT := 0.74


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	draw_into(self, Vector2.ZERO, size)


# Disegna il fuso dentro il rettangolo (origin, area) di `canvas`.
static func draw_into(canvas: CanvasItem, origin: Vector2, area: Vector2) -> void:
	var unit := minf(area.x, area.y)
	var at := func(point: Vector2) -> Vector2:
		return origin + Vector2(point.x * area.x, point.y * area.y)
	var top: Vector2 = at.call(SHAFT_TOP)
	var bottom: Vector2 = at.call(SHAFT_BOTTOM)
	var along := (top - bottom).normalized()
	var across := Vector2(-along.y, along.x)
	# Asta.
	canvas.draw_line(top, bottom, WOOD_OUTLINE_COLOR, unit * 0.075, true)
	canvas.draw_line(top, bottom, WOOD_COLOR, unit * 0.045, true)
	# Filo avvolto: un fuso di giri attorno all'asta, più largo al centro.
	var thread_center := top.lerp(bottom, THREAD_AT)
	var thread_half := unit * 0.17
	var turns := 7
	for i in range(turns + 1):
		var t := float(i) / float(turns) * 2.0 - 1.0
		var width := unit * 0.11 * (1.0 - t * t * 0.7)
		var c := thread_center - along * t * thread_half
		canvas.draw_line(c - across * width, c + across * width, THREAD_DARK_COLOR if i % 2 == 0 else THREAD_COLOR,
			unit * 0.05, true)
	# Fusaiola d'osso: ellisse di traverso all'asta.
	var whorl_center := top.lerp(bottom, WHORL_AT)
	var whorl := PackedVector2Array()
	for i in range(16):
		var a := TAU * float(i) / 16.0
		whorl.append(whorl_center + across * cos(a) * unit * 0.17 + along * sin(a) * unit * 0.06)
	canvas.draw_colored_polygon(whorl, BONE_COLOR)
	var closed := whorl.duplicate()
	closed.append(whorl[0])
	canvas.draw_polyline(closed, BONE_OUTLINE_COLOR, unit * 0.03, true)
	# Il foro della fusaiola: l'asta che ci passa in mezzo.
	canvas.draw_circle(whorl_center, unit * 0.03, WOOD_OUTLINE_COLOR)
