extends RandomEvent

# Incendio in un edificio col fuoco (2026-11-28, richiesta utente). Il regista lo tira una volta l'anno come gli altri
# eventi: la probabilità non viene dalle fasce di popolazione (base 1 nel .tres) ma da qui, la somma dei rischi degli
# edifici che possono prendere fuoco con l'acqua vicina che li riduce (FireRiskIndex.year_probability, al massimo 0,5).
# Il giorno estratto l'incendio resta "in attesa" (GameData.building_fire_pending): BuildingFireService sceglie, ora per
# ora, un edificio con brace o fiamma accesa. Nessun popup qui: si vede il fuoco sulla mappa (l'allarme arriverà al passo 2).


func get_probability_multiplier(context: RandomEventContext) -> float:
	return FireRiskIndex.year_probability(context.world, context.game_data)


func apply(context: RandomEventContext) -> bool:
	if context.game_data == null or context.world == null:
		return false
	if FireRiskIndex.risks(context.world, context.game_data).is_empty():
		DebugLogging.print_fire("[FIRE] Incendio estratto, ma nessun edificio può prendere fuoco: niente.")
		return false
	context.game_data.building_fire_pending = true
	DebugLogging.print_fire("[FIRE] Incendio estratto: brucerà il primo edificio acceso (riprova ogni ora).")
	return true
