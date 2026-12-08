class_name CombatDuelAction
extends Action

# Duello (2026-12-07, richiesta utente — scontro, passo 2a): unico step del compito combat_duel.tres. L'abitante armato che
# affronta un razziatore (BandFightService.try_engage) gli corre incontro e gli resta accanto (l'arciere, 2b.2, a distanza
# di tiro: BandFightService.duel_goal); gli scambi li tira
# BandFightService.tick (uno al secondo a 1×), non questa azione, che si occupa solo di stare lì. Il razziatore si ritrova
# dal context del compito (BandFightService.CONTEXT_PARTY_ID, CONTEXT_MEMBER_UID), salvato.
# Finisce quando lo scontro è chiuso (CONTEXT_OVER, messo da BandFightService), quando il razziatore non c'è più o non
# combatte più con lui; poi resolve_idle_individual riprende il lavoro sospeso. Il costo di stamina è quello del cammino.

const PATH_REPLAN_MIN_INTERVAL_MSEC: int = 250

var _last_position: Variant = null
var _planned_cell: Vector2i = Vector2i(-99999, -99999)
var _last_replan_msec: int = -PATH_REPLAN_MIN_INTERVAL_MSEC


func _init() -> void:
	target = null
	disallowed_age_bands = [HumanTypes.AgeBand.INFANT]


# Velocità nello scontro (2026-12-07, decisione utente): tutti alla corsa dei razziatori (VisitorService.MOVE_SPEED ×
# BandRaidService.RAID_RUN_FACTOR, 16), per avvicinarsi e per arretrare; la fuga resta alla corsa piena (RunAction). Lo
# step successivo lo riporta a 1 (Action.activate).
func activate(individual: Variant, context: Dictionary) -> void:
	super(individual, context)
	individual.move_speed_multiplier = VisitorService.MOVE_SPEED * BandRaidService.RAID_RUN_FACTOR / maxf(individual.move_speed, 0.01)


func get_stamina_delta(individual: Variant, context: Dictionary, delta: float) -> float:
	var stamina_delta := 0.0
	if _last_position != null:
		stamina_delta = WalkAction.compute_walk_stamina_delta(individual, individual.position.distance_to(_last_position), "Duel")
	_last_position = individual.position
	# Dove stare (2026-12-07, passo 2b.2): da mischia accanto al razziatore, arciere tra 3 microcelle e la gittata (arretra
	# se un nemico gli arriva addosso) — BandFightService.duel_goal.
	var where := BandFightService.duel_goal(individual, context)
	var goal: Vector2 = where["goal"]
	var face: Vector2 = where["face"]
	if goal == Vector2.INF:
		_stand_still(individual)
		if face != Vector2.INF and individual.position.distance_to(face) > 0.001:
			individual.facing_direction = (face - individual.position).normalized()
		return stamina_delta
	_move_towards(individual, goal)
	return stamina_delta


# Il bersaglio può cambiare o sparire per un momento (2b.1: morto, scappato; BandFightService ne sceglie un altro o chiude
# lo scontro): qui conta solo la chiusura, o la banda che non c'è più.
func is_complete(individual: Variant, context: Dictionary) -> bool:
	if bool(context.get(BandFightService.CONTEXT_OVER, false)):
		return true
	var game_data: GameData = GameSettings.active_game_data
	return game_data == null or BandTalkService.find_party(game_data, int(context.get(BandFightService.CONTEXT_PARTY_ID, -1))) == null


func on_complete(individual: Variant, context: Dictionary) -> void:
	_stand_still(individual)


# Verso il razziatore: dritti se è nella microcella accanto o senza griglia, altrimenti col percorso (ripianificato quando
# lui cambia microcella, al massimo ogni PATH_REPLAN_MIN_INTERVAL_MSEC).
func _move_towards(individual: HumanIndividual, destination: Vector2) -> void:
	individual.is_moving = true
	var cell: LiveMacroCell = PathfindingService.get_live_cell(individual.home_macro_coords)
	var my_cell := Vector2i(individual.position.floor())
	var destination_cell := Vector2i(destination.floor())
	var adjacent: bool = maxi(absi(destination_cell.x - my_cell.x), absi(destination_cell.y - my_cell.y)) <= 1
	if cell == null or cell.path_grid == null or adjacent:
		if individual.path_active or individual.path_pending:
			individual.clear_path()
		_planned_cell = Vector2i(-99999, -99999)
		individual.target_position = destination
		return
	var path_lost: bool = individual.path_target != individual.target_position or (not individual.path_active and not individual.path_pending)
	var now_msec := Time.get_ticks_msec()
	if (destination_cell != _planned_cell or path_lost) and now_msec - _last_replan_msec >= PATH_REPLAN_MIN_INTERVAL_MSEC:
		_last_replan_msec = now_msec
		_planned_cell = destination_cell
		if not PathfindingService.is_reachable(cell, my_cell, destination_cell):
			_stand_still(individual)
			return
		var destination_center := Vector2(destination_cell) + Vector2(0.5, 0.5)
		request_path(individual, destination_center)
		individual.target_position = destination_center


func _stand_still(individual: Variant) -> void:
	individual.clear_path()
	individual.target_position = individual.position
	individual.is_moving = false
