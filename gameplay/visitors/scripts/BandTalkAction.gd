class_name BandTalkAction
extends Action

# Parlare con la banda (2026-12-06, richiesta utente — Parlaci passo 1): secondo step di "Parla con la banda"
# (band_talk.tres, BandTalkService.send_talker), dopo il Walk fino al campo della banda. Dura max_days di gioco (un'ora);
# finita, la banda dice cosa vuole (BandTalkService.on_talked) e si apre la finestra con la richiesta. Se la banda non è
# più in sosta, finisce subito senza effetti. La banda è nel context della Task (BandTalkService.CONTEXT_PARTY_ID).

var max_days: float = BandTalkService.TALK_DAYS
var _elapsed: float = 0.0


func _init(p_max_days: float = BandTalkService.TALK_DAYS) -> void:
	target = null
	max_days = p_max_days


func activate(individual: Variant, context: Dictionary) -> void:
	super(individual, context)
	if not BandTalkService.on_talk_started(GameSettings.active_game_data, int(context.get(BandTalkService.CONTEXT_PARTY_ID, -1))):
		_elapsed = max_days


func get_stamina_delta(_individual: Variant, _context: Dictionary, delta: float) -> float:
	_elapsed += delta
	return 0.0


func is_complete(_individual: Variant, _context: Dictionary) -> bool:
	return _elapsed >= max_days


func on_complete(individual: Variant, context: Dictionary) -> void:
	super(individual, context)
	BandTalkService.on_talked(GameSettings.active_game_data, GameSettings.active_world,
		int(context.get(BandTalkService.CONTEXT_PARTY_ID, -1)), individual)


func get_save_data() -> Dictionary:
	return {"max_days": max_days, "elapsed": _elapsed}


func load_save_data(data: Dictionary) -> void:
	_elapsed = float(data.get("elapsed", 0.0))
