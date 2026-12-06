class_name GateAction
extends Action

# Aprire o chiudere un cancello (2026-12-05, richiesta utente — secondo step di gate.tres: Walk → Gate). Lavoro breve fino a
# GATE_LABOR, più svelto con la skill Militare (GateService.SKILL_EFFECT_KEY); finito, il cancello cambia stato
# (GateService.apply_toggle). Se l'ordine viene tolto o il cancello non c'è più, la Task si chiude senza effetti.

const STAMINA_DRAIN_PER_DAY: float = 100.0
# Lavoro per aprire o chiudere: 6 ore di gioco a skill zero (100 al giorno = ~4,2 l'ora), 4 ore a skill piena
# (2026-12-06, richiesta utente: un cancello così grande non si muove in un'ora).
const GATE_LABOR: float = 25.0

var target_building: Building = null
var _labor: float = 0.0
var _done: bool = false


func _init(p_target_building: Building = null) -> void:
	target = null
	target_building = p_target_building
	skill_effect_key = GateService.SKILL_EFFECT_KEY
	disallowed_age_bands = [HumanTypes.AgeBand.INFANT, HumanTypes.AgeBand.CHILD]


func is_target_valid() -> bool:
	return _done or GateService.is_order_open(target_building)


func get_stamina_delta(individual: Variant, context: Dictionary, delta: float) -> float:
	if not GateService.is_order_open(target_building):
		return 0.0
	_labor += STAMINA_DRAIN_PER_DAY * delta * SkillEffectService.get_factor_for_action(self, individual, context)
	return -STAMINA_DRAIN_PER_DAY * delta


func is_complete(_individual: Variant, _context: Dictionary) -> bool:
	return not GateService.is_order_open(target_building) or _labor >= GATE_LABOR


func on_complete(_individual: Variant, _context: Dictionary) -> void:
	if GateService.is_order_open(target_building) and _labor >= GATE_LABOR:
		_done = true
		GateService.apply_toggle(target_building)


func get_save_data() -> Dictionary:
	return {"gate_building_id": target_building.id if target_building != null else -1, "labor": _labor, "done": _done}


func load_save_data(data: Dictionary) -> void:
	_labor = float(data.get("labor", 0.0))
	_done = bool(data.get("done", false))
