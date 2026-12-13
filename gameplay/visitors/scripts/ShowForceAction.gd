class_name ShowForceAction
extends Action

# Schierato davanti alla banda (2026-12-12, richiesta utente — Mostrati in forze, passo 1): secondo step di "Schierati"
# (show_force.tres, BandShowForceService.call_to_arms), dopo il Walk al proprio posto nella fila. Sta lì fino a max_days
# di gioco o finché la banda non è più in sosta (BandShowForceService.is_over). La decisione della banda arriverà col
# passo 2. La banda è nel context della Task (BandShowForceService.CONTEXT_PARTY_ID).

var max_days: float = BandShowForceService.MAX_DAYS
var _elapsed: float = 0.0


func _init(p_max_days: float = BandShowForceService.MAX_DAYS) -> void:
	target = null
	max_days = p_max_days


func get_stamina_delta(_individual: Variant, context: Dictionary, delta: float) -> float:
	_elapsed += delta
	if BandShowForceService.is_over(int(context.get(BandShowForceService.CONTEXT_PARTY_ID, -1))):
		_elapsed = max_days
	return 0.0


func is_complete(_individual: Variant, _context: Dictionary) -> bool:
	return _elapsed >= max_days


func get_save_data() -> Dictionary:
	return {"max_days": max_days, "elapsed": _elapsed}


func load_save_data(data: Dictionary) -> void:
	_elapsed = float(data.get("elapsed", 0.0))
