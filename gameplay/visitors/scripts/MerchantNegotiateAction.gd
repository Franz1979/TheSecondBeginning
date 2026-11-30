class_name MerchantNegotiateAction
extends Action

# Trattativa coi mercanti (2026-11-29, richiesta utente — scambio col mercante, passo A): secondo step di "Tratta coi
# mercanti" (trade_negotiate.tres, MerchantTradeJobProvider), dopo il Walk fino ai mercanti allo Spiazzo delle feste.
# All'arrivo parte la voce della trattativa (MerchantVisitService.on_negotiation_started, suono merchants_talk); dopo
# max_days di gioco i mercanti posano le merci comprate nel loro mucchio bloccato (MerchantVisitService.on_negotiated).
# Se nel frattempo l'accordo è sfumato o la carovana è ripartita, finisce subito senza effetti.
# La carovana è nel context della Task (MerchantVisitService.CONTEXT_PARTY_ID).

var max_days: float = MerchantVisitService.NEGOTIATE_DAYS
var _elapsed: float = 0.0


func _init(p_max_days: float = MerchantVisitService.NEGOTIATE_DAYS) -> void:
	target = null
	max_days = p_max_days


func activate(individual: Variant, context: Dictionary) -> void:
	super(individual, context)
	var party_id := int(context.get(MerchantVisitService.CONTEXT_PARTY_ID, -1))
	if not MerchantVisitService.on_negotiation_started(GameSettings.active_game_data, party_id, individual):
		_elapsed = max_days


func get_stamina_delta(_individual: Variant, _context: Dictionary, delta: float) -> float:
	_elapsed += delta
	return 0.0


func is_complete(_individual: Variant, _context: Dictionary) -> bool:
	return _elapsed >= max_days


func on_complete(individual: Variant, context: Dictionary) -> void:
	super(individual, context)
	MerchantVisitService.on_negotiated(GameSettings.active_game_data, GameSettings.active_world,
		int(context.get(MerchantVisitService.CONTEXT_PARTY_ID, -1)), individual, context)


func get_save_data() -> Dictionary:
	return {"max_days": max_days, "elapsed": _elapsed}


func load_save_data(data: Dictionary) -> void:
	_elapsed = float(data.get("elapsed", 0.0))
