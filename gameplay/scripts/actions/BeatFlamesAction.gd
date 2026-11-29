class_name BeatFlamesAction
extends Action

# Batti le fiamme (2026-11-28, incendio passo 2b — extinguish_fire.tres): secondo step dello spegnimento, dopo la corsa
# all'edificio. Si resta sul posto a battere con terra e rami finché il fuoco non è spento o l'edificio crollato
# (FirefightingService.end_firefighting mette CONTEXT_FIRE_OVER nel context della Task) o, per sicurezza, fino a
# max_days. L'effetto sul fuoco non è qui: lo calcola BuildingFireService contando chi è a questo step
# (FirefightingService.update_fighters), che scrive anche la fase in CONTEXT_FIRE_PHASE. Fatica come la riparazione
# finché la terra serve; nella fase devastante si aspetta a distanza, senza fatica.

var max_days: float = FirefightingService.MAX_FIGHT_DAYS
var _elapsed: float = 0.0


func _init(p_max_days: float = FirefightingService.MAX_FIGHT_DAYS) -> void:
	target = null
	max_days = p_max_days


func get_stamina_delta(individual: Variant, context: Dictionary, delta: float) -> float:
	_elapsed += delta
	var phase := int(context.get(FirefightingService.CONTEXT_FIRE_PHASE, 0))
	if not FirefightingService.earth_works(phase):
		return 0.0
	return -RepairAction.STAMINA_DRAIN_PER_DAY * delta


func is_complete(individual: Variant, context: Dictionary) -> bool:
	return bool(context.get(FirefightingService.CONTEXT_FIRE_OVER, false)) or _elapsed >= max_days


func get_save_data() -> Dictionary:
	return {"max_days": max_days, "elapsed": _elapsed}


func load_save_data(data: Dictionary) -> void:
	_elapsed = float(data.get("elapsed", 0.0))
