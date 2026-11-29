class_name FireWaterAction
extends Action

# Prendi o getta l'acqua (2026-11-28, incendio passo 3): i due step fermi di un viaggio d'acqua dello spegnimento,
# inseriti da FirefightingService prima di BeatFlamesAction insieme alle due corse ([Run alla fonte, attingi, Run al
# fuoco, getta]). L'acqua non la tocca questa azione: la toglie dalla fonte e la getta sul fuoco FirefightingService nel
# giro al secondo (ha il mondo), poi scrive il proprio segnale nel context (CONTEXT_WATER_DRAWN / CONTEXT_WATER_THROWN) e
# lo step finisce. Per sicurezza finisce comunque dopo MAX_WAIT_DAYS (fuoco finito mentre si era in viaggio).

const MAX_WAIT_DAYS: float = 0.25

# true = getta (al fuoco), false = attingi (alla fonte).
var is_throw: bool = false
var _elapsed: float = 0.0


func _init(p_is_throw: bool = false) -> void:
	target = null
	is_throw = p_is_throw


func get_stamina_delta(individual: Variant, context: Dictionary, delta: float) -> float:
	_elapsed += delta
	return 0.0


func is_complete(individual: Variant, context: Dictionary) -> bool:
	if bool(context.get(FirefightingService.CONTEXT_FIRE_OVER, false)) or _elapsed >= MAX_WAIT_DAYS:
		return true
	var key := FirefightingService.CONTEXT_WATER_THROWN if is_throw else FirefightingService.CONTEXT_WATER_DRAWN
	return bool(context.get(key, false))


func get_save_data() -> Dictionary:
	return {"is_throw": is_throw, "elapsed": _elapsed}


func load_save_data(data: Dictionary) -> void:
	_elapsed = float(data.get("elapsed", 0.0))
