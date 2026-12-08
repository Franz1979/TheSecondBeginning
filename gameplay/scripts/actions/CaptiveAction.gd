class_name CaptiveAction
extends Action

# Rapito (2026-12-07, richiesta utente — razzia della banda, BandRaidService.try_kidnap): unico step del compito
# captive.tres. La persona resta un abitante ma non decide più niente: ogni fotogramma sta dietro il razziatore che la
# tiene (BandRaidService.captive_position). Il compito ha la priorità più alta (BandRaidService.CAPTIVE_INTERRUPT_PRIORITY):
# nessun bisogno né comando lo interrompe (HumanIndividual.get_assign_rejection_reason rifiuta tutto il resto).
# Finisce quando viene liberata (BandRaidService.release_captive mette CONTEXT_RELEASED) o quando il razziatore che la
# tiene non c'è più; poi resolve_idle_individual riprende il lavoro sospeso. Se invece la banda esce dalla mappa con lei,
# la persona esce dal villaggio (BandRaidService.lose_captives, causa "rapimento"). Nessun costo di stamina.


func _init() -> void:
	target = null


func get_stamina_delta(individual: Variant, context: Dictionary, delta: float) -> float:
	var game_data: GameData = GameSettings.active_game_data
	var holder := BandRaidService.find_captive_holder(game_data, individual.id)
	if not holder.is_empty():
		individual.position = BandRaidService.captive_position(holder["party"], int(holder["index"]))
	return 0.0


func is_complete(individual: Variant, context: Dictionary) -> bool:
	if bool(context.get(BandRaidService.CONTEXT_RELEASED, false)):
		return true
	return BandRaidService.find_captive_holder(GameSettings.active_game_data, individual.id).is_empty()
