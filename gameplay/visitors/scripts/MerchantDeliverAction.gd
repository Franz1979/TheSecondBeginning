class_name MerchantDeliverAction
extends Action

# Consegna di un carico ai mercanti (2026-11-29, richiesta utente — scambio col mercante, passo B): ultimo step di "Porta
# ai mercanti" (trade_deliver.tres, MerchantTradeJobProvider), dopo il prelievo dal magazzino e il Walk fino ai mercanti.
# Dopo max_days di gioco (posare il carico) le merci offerte che ha nello zaino passano nel mucchio dei mercanti
# (MerchantVisitService.on_load_delivered); l'ultimo carico chiude lo scambio. Se l'accordo non c'è più, lo zaino resta
# com'è (lo riporta in magazzino la logica solita dello zaino pieno). La carovana è nel context della Task.

var max_days: float = MerchantVisitService.DELIVER_DAYS
var _elapsed: float = 0.0


func _init(p_max_days: float = MerchantVisitService.DELIVER_DAYS) -> void:
	target = null
	max_days = p_max_days


func get_stamina_delta(_individual: Variant, _context: Dictionary, delta: float) -> float:
	_elapsed += delta
	return 0.0


func is_complete(_individual: Variant, _context: Dictionary) -> bool:
	return _elapsed >= max_days


func on_complete(individual: Variant, context: Dictionary) -> void:
	super(individual, context)
	MerchantVisitService.on_load_delivered(GameSettings.active_game_data, GameSettings.active_world,
		int(context.get(MerchantVisitService.CONTEXT_PARTY_ID, -1)), individual, context)


func get_save_data() -> Dictionary:
	return {"max_days": max_days, "elapsed": _elapsed}


func load_save_data(data: Dictionary) -> void:
	_elapsed = float(data.get("elapsed", 0.0))
