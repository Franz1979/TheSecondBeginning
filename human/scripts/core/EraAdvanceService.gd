class_name EraAdvanceService
extends RefCounted

# Passaggio d'Era (2026-12-13, richiesta utente). Le idee di un'Era successiva a quella corrente restano chiuse
# (IdeaProgressService.is_available) finché il popolo non entra in quell'Era. Si entra nell'Era successiva quando:
#   1. tutte le idee dell'Era corrente sono completate (anche quelle che si scoprono soltanto, discovery_only);
#   2. il popolo ha almeno EraRules.min_population_to_enter abitanti (neolitico: 50).
# Il cambio non torna mai indietro: se poi gli abitanti scendono sotto il minimo l'Era resta quella raggiunta.
# Controllo da GameScene a ogni idea completata e una volta al giorno (popolazione cresciuta): costa un conto di
# abitanti e, solo se basta, una scorsa delle idee dell'Era (elenco tenuto in memoria, mai il disco).

# Ere in ordine (EraCalculator.list_era_names legge la cartella: tenute qui dopo la prima volta).
static var _era_names: Array[String] = []
# Era -> id delle sue idee (Idea.era), costruito una volta.
static var _idea_ids_by_era: Dictionary = {}


static func _eras() -> Array[String]:
	if _era_names.is_empty():
		_era_names = EraCalculator.list_era_names()
	return _era_names


static func _ideas_of_era(era_name: String) -> Array:
	if _idea_ids_by_era.is_empty():
		for idea_id in IdeaCalculator.list_idea_ids():
			var idea := IdeaCalculator.get_idea(idea_id)
			if idea == null:
				continue
			if not _idea_ids_by_era.has(idea.era):
				_idea_ids_by_era[idea.era] = []
			(_idea_ids_by_era[idea.era] as Array).append(idea_id)
	return _idea_ids_by_era.get(era_name, [])


static func era_index(era_name: String) -> int:
	return _eras().find(era_name)


# true se l'idea appartiene all'Era corrente o a una precedente (o a un'Era sconosciuta: mai bloccata per errore).
static func is_idea_era_open(idea: Idea, game_data: GameData) -> bool:
	if idea == null or game_data == null:
		return true
	var idea_index := era_index(idea.era)
	if idea_index < 0:
		return true
	return idea_index <= era_index(game_data.current_era_name)


# Nome dell'Era successiva a quella corrente, "" se è l'ultima.
static func next_era_name(game_data: GameData) -> String:
	if game_data == null:
		return ""
	var eras := _eras()
	var index := eras.find(game_data.current_era_name)
	if index < 0 or index + 1 >= eras.size():
		return ""
	return eras[index + 1]


# Abitanti richiesti per entrare nell'Era successiva (0 se non c'è o non chiede un minimo).
static func population_required(game_data: GameData) -> int:
	var next_name := next_era_name(game_data)
	if next_name == "":
		return 0
	var rules := EraCalculator.get_era_rules(next_name)
	return rules.min_population_to_enter if rules != null else 0


# Id delle idee dell'Era corrente non ancora completate.
static func missing_ideas(folk: Folk, game_data: GameData) -> Array[String]:
	var missing: Array[String] = []
	if folk == null or game_data == null:
		return missing
	for idea_id in _ideas_of_era(game_data.current_era_name):
		if not folk.completed_ideas.has(String(idea_id)):
			missing.append(String(idea_id))
	return missing


# Prova il passaggio all'Era successiva. Ritorna il nome della nuova Era se è avvenuto ora, "" altrimenti.
# Il chiamante si occupa di avviso, Storia della partita e pannelli.
static func try_advance(folk: Folk, game_data: GameData, population: int, human_rules: HumanRules) -> String:
	var next_name := next_era_name(game_data)
	if next_name == "" or folk == null or human_rules == null:
		return ""
	if population < population_required(game_data):
		return ""
	if not missing_ideas(folk, game_data).is_empty():
		return ""
	game_data.set_current_era(next_name, human_rules)
	return next_name
