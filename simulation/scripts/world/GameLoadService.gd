class_name GameLoadService
extends RefCounted

# Risorse secondarie rinominate (2026-09-24, richiesta utente): vecchio secondary_resource_name ->
# nuovo. Un save scritto prima della rinomina contiene ancora il vecchio nome ovunque una risorsa è
# citata per nome (stored_resources/production_output/production_progress degli edifici, zaino e
# Task degli individui, oggetti scaduti): senza conversione quel nome non corrisponde a nessun .tres
# né a nessuna icona, e i pannelli ricadono sull'iniziale (es. "R" per "rope").
const RESOURCE_RENAMES := {
	"rope": "fiber_rope",
	# 2026-09-26 (macellazione): bird_meat, fonte virtuale mai consumata, diventa la carne generica.
	"bird_meat": "meat",
}


# Applica RESOURCE_RENAMES alle sezioni del save che citano risorse per nome — edifici, individui
# (Task comprese, serializzate dentro ciascun individuo) e oggetti scaduti — rinominando sia le
# CHIAVI dei Dictionary sia i VALORI stringa che coincidono ESATTAMENTE con un vecchio nome. Le
# celle del mondo non vengono toccate: lì compaiono solo risorse naturali, e sono di gran lunga la
# parte più grande del file.
func _apply_resource_renames(data: Dictionary) -> void:
	if data.has("world") and data["world"] is Dictionary and data["world"].has("buildings"):
		data["world"]["buildings"] = _rename_resources_in(data["world"]["buildings"])
	if data.has("human") and data["human"] is Dictionary and data["human"].has("individuals"):
		data["human"]["individuals"] = _rename_resources_in(data["human"]["individuals"])
	if data.has("game") and data["game"] is Dictionary and data["game"].has("expired_objects"):
		data["game"]["expired_objects"] = _rename_resources_in(data["game"]["expired_objects"])
	if data.has("game") and data["game"] is Dictionary and data["game"].has("ground_piles"):
		data["game"]["ground_piles"] = _rename_resources_in(data["game"]["ground_piles"])


func _rename_resources_in(value: Variant) -> Variant:
	if value is Dictionary:
		var renamed: Dictionary = {}
		for key in value.keys():
			var new_key: Variant = RESOURCE_RENAMES.get(key, key) if key is String else key
			renamed[new_key] = _rename_resources_in(value[key])
		return renamed
	if value is Array:
		var renamed_array: Array = []
		for item in value:
			renamed_array.append(_rename_resources_in(item))
		return renamed_array
	if value is String:
		return RESOURCE_RENAMES.get(value, value)
	return value


func load_game_from_json(file_path: String) -> LoadedGame:
	# Un salvataggio appena chiesto può essere ancora in scrittura sul suo thread.
	SaveFileWriter.wait_for_completion()
	if not FileAccess.file_exists(file_path):
		print("File salvataggio non trovato: ", file_path)
		return null
	var json_text := SaveFileWriter.read_text(file_path)
	var data = JSON.parse_string(json_text)
	if data == null:
		print("Errore nella lettura del JSON: ", file_path)
		return null
	if not data.has("file_type") or data["file_type"] != "game_save":
		push_error("Il file selezionato non è una partita salvata.")
		return null
	_apply_resource_renames(data)

	# TaskDebugRegistry (2026-09-12, richiesta utente — fix righe duplicate/fantasma nel pannello di
	# debug 🐞) — registro STATIC (vita di processo), mai svuotato automaticamente tra due
	# caricamenti nella stessa sessione di Godot: senza questo clear(), un individuo con una Task
	# ancora "in corso" al momento del salvataggio manterrebbe qui la sua vecchia riga aperta (mai
	# chiusa, dato che un salvataggio non passa da stop()/assign_task), e la riga NUOVA registrata
	# poco sotto per la Task ricostruita da questo stesso reload si affiancherebbe ad essa invece di
	# continuarla — due righe "in corso" per lo stesso individuo. clear() qui rende vero quanto già
	# documentato in TaskDebugRegistry.gd ("un reload parte con la lista vuota"), PRIMA che
	# individui/Task vengano ricostruiti sotto.
	TaskDebugRegistry.clear()

	var game_data := GameData.new()
	game_data.year = int(data["game"]["year"])
	game_data.current_day = int(data["game"].get("current_day", 0))
	game_data.vegetation_checkpoint_count = int(data["game"].get("vegetation_checkpoint_count", 0))
	# Sincronizza SUBITO il giorno assoluto noto a TaskDebugRegistry (2026-09-13, richiesta utente,
	# pulizia temporale del pannello debug 🐞) — senza questa riga, _current_absolute_day
	# resterebbe al valore stantio di una sessione precedente (o 0, mai avanzato in questa sessione
	# di Godot) fino al prossimo vero avanzamento giorno, rischiando di stampare un
	# closed_at_absolute_day sbagliato su un'entry chiusa PRIMA di quel prossimo tick (es. un
	# individuo che finisce/interrompe la propria Task ricostruita nello stesso frame del reload).
	TaskDebugRegistry.on_day_advanced(game_data.get_absolute_day())
	# .get(key, default) per compatibilità con save precedenti l'introduzione dell'Era (vedi
	# GameData) — "paleolithic"/[] sono gli stessi default della classe (cache vuota finché nessuno
	# ha mai chiamato set_current_era, esattamente come una partita nuova oggi).
	game_data.current_era_name = String(data["game"].get("current_era_name", "paleolithic"))
	# Ultima destinazione della macellazione (2026-10-03): "" (mai scelta) nei salvataggi precedenti.
	game_data.last_butcher_destination = String(data["game"].get("last_butcher_destination", ""))
	# Ultima destinazione del pescato (2026-11-03): nei salvataggi precedenti quella della carne, che il pesce seguiva.
	game_data.last_fish_destination = String(data["game"].get("last_fish_destination", game_data.last_butcher_destination))
	game_data.last_slaughter_destination = String(data["game"].get("last_slaughter_destination", ""))
	# Ordinamento dell'elenco dei pipottini (2026-10-04): "age" (predefinito) nei salvataggi precedenti.
	game_data.population_list_sort = String(data["game"].get("population_list_sort", "age"))
	# Compiti mostrati/nascosti (2026-12-12): visibili nei salvataggi precedenti.
	game_data.population_show_tasks = bool(data["game"].get("population_show_tasks", true))
	game_data.era_effective_age_band_durations_male = _float_array_from_json(
		data["game"].get("era_effective_age_band_durations_male", [])
	)
	game_data.era_effective_age_band_durations_female = _float_array_from_json(
		data["game"].get("era_effective_age_band_durations_female", [])
	)
	# .get(key, default) per compatibilita' con save precedenti l'introduzione della statistica
	# di difficolta' (vedi GameData) — stringhe vuote/-1.0 sono gli stessi default della classe.
	game_data.starting_world_age_mode = String(data["game"].get("starting_world_age_mode", ""))
	game_data.starting_animal_density = String(data["game"].get("starting_animal_density", ""))
	game_data.starting_population_size = String(data["game"].get("starting_population_size", ""))
	game_data.starting_exclude_hostile_start = bool(data["game"].get("starting_exclude_hostile_start", false))
	game_data.starting_resource_richness_preference = String(data["game"].get("starting_resource_richness_preference", ""))
	game_data.starting_group_size_preference = String(data["game"].get("starting_group_size_preference", ""))
	game_data.starting_guarantee_animal_presence = bool(data["game"].get("starting_guarantee_animal_presence", false))
	game_data.starting_guarantee_stone_presence = bool(data["game"].get("starting_guarantee_stone_presence", false))
	game_data.starting_difficulty_ratio = float(data["game"].get("starting_difficulty_ratio", -1.0))
	# .get(key, -1) per compatibilita' con save precedenti l'introduzione della sede player
	# (vedi GameData) — -1 è lo stesso default "mai inizializzata" della classe.
	game_data.player_macro_cell_x = int(data["game"].get("player_macro_cell_x", -1))
	game_data.player_macro_cell_y = int(data["game"].get("player_macro_cell_y", -1))
	# .get(key, -1) — -1 è lo stesso default "nessun bersaglio persistito" della classe (vedi
	# GameData — sostituisce player_micro_x/y, rimossi: la posizione viaggia ora dentro la sezione
	# "human" sotto, per ogni individuo).
	game_data.player_individual_id = int(data["game"].get("player_individual_id", -1))
	# .get(key, -1.0) per compatibilità con save precedenti l'introduzione dello zoom camera
	# (vedi GameData) — -1.0 è lo stesso default "mai valorizzato" della classe.
	game_data.camera_zoom = float(data["game"].get("camera_zoom", -1.0))
	game_data.camera_3d_distance = float(data["game"].get("camera_3d_distance", -1.0))
	# .get(key, 0.0/0.0/false) per compatibilità con save precedenti l'introduzione della posizione
	# camera (vedi GameData) — stessi default "mai valorizzata" della classe.
	game_data.camera_x = float(data["game"].get("camera_x", 0.0))
	game_data.camera_y = float(data["game"].get("camera_y", 0.0))
	game_data.camera_position_saved = bool(data["game"].get("camera_position_saved", false))
	# Scoperte già mostrate (2026-09-28, vedi GameData) — .get(key, []) per i save precedenti. Un save col vecchio
	# thought_building_tech_tree_shown a true riceve come vista la scoperta equivalente.
	game_data.seen_discovery_hints.clear()
	for hint_id in data["game"].get("seen_discovery_hints", []):
		DiscoveryHintService.mark_seen(game_data, String(hint_id))
	if bool(data["game"].get("thought_building_tech_tree_shown", false)):
		DiscoveryHintService.mark_seen(game_data, DiscoveryHintService.LEGACY_THOUGHT_BUILDING_HINT_ID)
	# Punti addomesticazione (2026-10-26, vedi GameData) — .get(key, {}) per i save precedenti; JSON li rende float.
	game_data.domestication_points.clear()
	var saved_domestication_points: Dictionary = data["game"].get("domestication_points", {})
	for species in saved_domestication_points:
		game_data.domestication_points[String(species)] = int(saved_domestication_points[species])
	game_data.domesticated_species.clear()
	for species in data["game"].get("domesticated_species", []):
		game_data.domesticated_species.append(String(species))
	# Anno della prima addomesticazione (2026-11-07): JSON lo rende float.
	# Resto delle unità raccolte per le piante (2026-11-13): vuoto per i salvataggi precedenti.
	game_data.domestication_harvest_units.clear()
	# Semina alla Fossa (2026-11-13): vuoto per i salvataggi precedenti; un numero (prima del 2026-11-15) era solo orzo.
	game_data.pit_sowing_units.clear()
	var saved_pit_units: Variant = data["game"].get("pit_sowing_units", {})
	if saved_pit_units is Dictionary:
		for resource_name in saved_pit_units:
			game_data.pit_sowing_units[String(resource_name)] = int(saved_pit_units[resource_name])
	elif int(saved_pit_units) > 0:
		game_data.pit_sowing_units["wild_seeds"] = int(saved_pit_units)
	# Semi tenuti per l'orto (2026-12-10): vuoto per i salvataggi precedenti.
	game_data.soup_kept_seeds.clear()
	var saved_kept_seeds: Variant = data["game"].get("soup_kept_seeds", {})
	if saved_kept_seeds is Dictionary:
		for resource_name in saved_kept_seeds:
			if bool(saved_kept_seeds[resource_name]):
				game_data.soup_kept_seeds[String(resource_name)] = true
	var saved_harvest_units: Dictionary = data["game"].get("domestication_harvest_units", {})
	for species in saved_harvest_units:
		game_data.domestication_harvest_units[String(species)] = int(saved_harvest_units[species])	# Contatori di debug di caccia e trappole (2026-11-15) — .get() per i save precedenti: vuoti.
	game_data.hunt_trap_stats = HuntTrapStatsService.from_save(data["game"].get("hunt_trap_stats", {}))
	# Specie domestiche presenti ieri (2026-11-17, avviso di estinzione) — .get() per i save precedenti: nessuna.
	game_data.domestic_species_present.clear()
	for species in data["game"].get("domestic_species_present", []):
		game_data.domestic_species_present.append(String(species))
	game_data.domestication_years.clear()
	var saved_domestication_years: Dictionary = data["game"].get("domestication_years", {})
	for species in saved_domestication_years:
		game_data.domestication_years[String(species)] = int(saved_domestication_years[species])
	# Specie scoperte (2026-11-12) — .get() per i save precedenti: nessuna.
	game_data.discovered_domestic_species.clear()
	for species in data["game"].get("discovered_domestic_species", []):
		game_data.discovered_domestic_species.append(String(species))
	# Statistiche della cattività (2026-11-12) — JSON rende i numeri float.
	game_data.domestication_stats.clear()
	var saved_domestication_stats: Dictionary = data["game"].get("domestication_stats", {})
	for species in saved_domestication_stats:
		var counts := {}
		for stat in saved_domestication_stats[species]:
			counts[String(stat)] = int(saved_domestication_stats[species][stat])
		game_data.domestication_stats[String(species)] = counts
	# Animali domestici (2026-11-03) — .get() per i save precedenti: nessun animale.
	game_data.domestic_animals.clear()
	for saved_animal in data["game"].get("domestic_animals", []):
		game_data.domestic_animals.append(DomesticAnimal.from_save_data(saved_animal))
	game_data.next_domestic_animal_id = int(data["game"].get("next_domestic_animal_id", 1))
	# Trappole montate (2026-11-07) — .get() per i save precedenti: nessuna trappola, regola a zero.
	game_data.placed_traps.clear()
	for saved_trap in data["game"].get("placed_traps", []):
		var trap := PlacedTrap.from_save_data(saved_trap)
		if trap.trap_name != "":
			game_data.placed_traps.append(trap)
	game_data.next_placed_trap_id = int(data["game"].get("next_placed_trap_id", 1))
	# Animali condotti con la cavezza (2026-11-18) — .get() per i save precedenti: nessuno. Numeri normalizzati (JSON float).
	game_data.led_animals.clear()
	for saved_led in data["game"].get("led_animals", []):
		if not saved_led is Dictionary or not (saved_led as Dictionary).has("entry"):
			continue
		var led: Dictionary = (saved_led as Dictionary).duplicate(true)
		for key in ["id", "catch_day", "holder_id", "macro_x", "macro_y"]:
			led[key] = int(led.get(key, -1))
		for key in ["x", "y"]:
			led[key] = float(led.get(key, 0.0))
		var led_entry: Dictionary = led["entry"]
		for key in ["age_band", "building_id", "led_id", "catch_day", "animal_id"]:
			if led_entry.has(key):
				led_entry[key] = int(led_entry[key])
		game_data.led_animals.append(led)
	game_data.next_led_animal_id = int(data["game"].get("next_led_animal_id", 1))
	game_data.broken_traps.clear()
	for saved_broken in data["game"].get("broken_traps", []):
		if saved_broken is Dictionary:
			game_data.broken_traps.append(saved_broken)
	game_data.snare_passages = {}
	var saved_passages = data["game"].get("snare_passages", {})
	if saved_passages is Dictionary:
		for key in saved_passages:
			game_data.snare_passages[String(key)] = int(saved_passages[key])
	game_data.snare_disturbances = {}
	var saved_disturbances = data["game"].get("snare_disturbances", {})
	if saved_disturbances is Dictionary:
		for key in saved_disturbances:
			if saved_disturbances[key] is Dictionary:
				game_data.snare_disturbances[String(key)] = saved_disturbances[key]
	game_data.placed_traps_revision += 1
	game_data.stock_traps_per_zone.clear()
	var saved_trap_levels = data["game"].get("stock_traps_per_zone", {})
	if saved_trap_levels is Dictionary:
		for trap_name in saved_trap_levels.keys():
			game_data.stock_traps_per_zone[String(trap_name)] = maxi(int(saved_trap_levels[trap_name]), 0)
	game_data.stock_field_care_remedy = int(data["game"].get("stock_field_care_remedy", FieldFertilityService.DEFAULT_REMEDY))
	game_data.stock_field_care_threshold = clampi(int(data["game"].get("stock_field_care_threshold", FieldFertilityService.DEFAULT_THRESHOLD)), 0, 100)
	# Regola "Semi nei campi" (2026-11-15): vuota nei salvataggi precedenti.
	game_data.stock_field_seeds.clear()
	var saved_field_seeds = data["game"].get("stock_field_seeds", {})
	if saved_field_seeds is Dictionary:
		for seed_name in saved_field_seeds.keys():
			game_data.stock_field_seeds[String(seed_name)] = maxi(int(saved_field_seeds[seed_name]), 0)
	# Registro della coltivazione (2026-12-08): vuoto nei salvataggi precedenti; numeri riportati a interi (JSON li legge float).
	game_data.cultivation_records = CultivationRecordService.from_save_data(data["game"].get("cultivation_records", {}))
	game_data.domestic_starvation_days = data["game"].get("domestic_starvation_days", {})
	game_data.domestic_first_arrival_day = data["game"].get("domestic_first_arrival_day", {})
	game_data.domestic_stray_due_day = data["game"].get("domestic_stray_due_day", {})
	game_data.domestic_slaughter_above = {}
	var saved_slaughter_above: Variant = data["game"].get("domestic_slaughter_above", {})
	if saved_slaughter_above is Dictionary:
		for species in saved_slaughter_above.keys():
			if int(saved_slaughter_above[species]) > 0:
				game_data.domestic_slaughter_above[String(species)] = int(saved_slaughter_above[species])
	# Gruppi di animali in visita (2026-10-26) — .get() per i save precedenti: nessun gruppo, li ricrea
	# WildAnimalGroupService.ensure_groups al primo giorno.
	game_data.wild_animal_groups.clear()
	for saved_group in data["game"].get("wild_animal_groups", []):
		game_data.wild_animal_groups.append(WildAnimalGroup.from_save_data(saved_group))
	game_data.next_wild_animal_group_id = int(data["game"].get("next_wild_animal_group_id", 1))
	# Riquadri della fauna ad hoc (2026-10-31, passo 4) — .get() per i save precedenti: nessun riquadro noto, li crea
	# WildFaunaService.ensure_cell entrando nelle celle.
	game_data.wild_fauna.clear()
	for saved_region in data["game"].get("wild_fauna", []):
		var entry := WildFaunaRegion.from_save_data(saved_region)
		game_data.wild_fauna[WildFaunaService.region_key(entry.species, entry.region)] = entry
	# Registro delle mete abituali (2026-11-15) — .get() per i save precedenti: vuoto, le mete si scelgono entrando.
	game_data.herd_habit_goals = (data["game"].get("herd_habit_goals", {}) as Dictionary).duplicate(true)
	# Microcelle da sgomberare (2026-11-15) — .get() per i save precedenti: nessuna. Numeri riletti come interi.
	game_data.clear_orders.clear()
	var saved_clear_orders: Dictionary = data["game"].get("clear_orders", {})
	for order_key in saved_clear_orders:
		var saved_order: Dictionary = saved_clear_orders[order_key]
		game_data.clear_orders[String(order_key)] = {
			"macro_x": int(saved_order.get("macro_x", 0)), "macro_y": int(saved_order.get("macro_y", 0)),
			"x": int(saved_order.get("x", 0)), "y": int(saved_order.get("y", 0)), "kind": String(saved_order.get("kind", "")),
		}
		# Persone dello sgombero (2026-12-01): assente nei save precedenti, ClearOrderService.order_workers dà il massimo.
		if saved_order.has(ClearOrderService.WORKERS_KEY):
			game_data.clear_orders[String(order_key)][ClearOrderService.WORKERS_KEY] = int(saved_order[ClearOrderService.WORKERS_KEY])
		# Sgombero della microcella con i sassi (2026-12-01): assente nei save precedenti = solo estrazioni.
		if bool(saved_order.get(ClearOrderService.PEBBLES_KEY, false)):
			game_data.clear_orders[String(order_key)][ClearOrderService.PEBBLES_KEY] = true
		# Taglio di una pianta sola (2026-11-30, ClearOrderService.KIND_PLANT): tipo di pianta e terza coordinata.
		if saved_order.has("object_type"):
			game_data.clear_orders[String(order_key)]["object_type"] = int(saved_order["object_type"])
			game_data.clear_orders[String(order_key)]["z"] = int(saved_order.get("z", 0))
	game_data.clear_orders_revision += 1
	# Visite in corso (2026-10-30) — .get() per i save precedenti: nessuna visita. Le ricostruisce alla prima mossa
	# WildAnimalVisitService (collisione, edifici, animali usciti dal branco).
	game_data.wild_animal_visits.clear()
	for saved_visit in data["game"].get("wild_animal_visits", []):
		game_data.wild_animal_visits.append(WildAnimalVisit.from_save_data(saved_visit))
	# .get(key, 0) per compatibilità con save precedenti l'introduzione della pulizia
	# periodica del fog of war (vedi GameData) — 0 è lo stesso default della classe.
	game_data.fog_of_war_last_prune_absolute_day = int(data["game"].get("fog_of_war_last_prune_absolute_day", 0))
	# Consigli strategici (2026-11-27) — .get() per i save precedenti: conteggio da far partire, nessun avviso dato.
	game_data.last_thought_day = int(data["game"].get("last_thought_day", -1))
	game_data.strategic_hint_last_shown = {}
	var saved_hint_days: Variant = data["game"].get("strategic_hint_last_shown", {})
	if saved_hint_days is Dictionary:
		for hint_id in saved_hint_days:
			game_data.strategic_hint_last_shown[String(hint_id)] = int(saved_hint_days[hint_id])
	# Individui animali (step 2, vedi GameData) — .get() con i default della classe per i save
	# precedenti: nessun individuo salvato = rigenerazione dalla popolazione, contatore invariato.
	# Lasciati grezzi (numeri JSON come float): li converte GameScene alla ricostruzione.
	game_data.animal_individuals_by_cell = data["game"].get("animal_individuals_by_cell", [])
	game_data.next_animal_individual_id = int(data["game"].get("next_animal_individual_id", 0))
	# .get(key, []) per compatibilità con save precedenti l'introduzione del log morti (Step 8,
	# vedi GameData.death_events) — [] è lo stesso default della classe.
	game_data.death_events = _dictionary_array_from_json(data["game"].get("death_events", []))
	# .get(key, []) per compatibilità con save precedenti l'introduzione del log nascite (Step 2
	# piano statistiche, 2026-09-06, vedi GameData.birth_events) — [] è lo stesso default della
	# classe, stesso trattamento di death_events sopra.
	game_data.birth_events = _dictionary_array_from_json(data["game"].get("birth_events", []))
	# .get(key, {}) per compatibilità con save precedenti l'introduzione dello snapshot
	# popolazione (Step 3 piano statistiche, 2026-09-06, vedi GameData.population_snapshots) — {}
	# è lo stesso default della classe. _population_snapshots_from_json riconverte le chiavi da
	# String (sempre così dopo JSON.parse_string, JSON non ha chiavi non-stringa) a int.
	game_data.population_snapshots = _population_snapshots_from_json(data["game"].get("population_snapshots", {}))
	# .get(key, {}) per compatibilità con save precedenti l'introduzione dello snapshot edifici
	# (2026-09-12, tab Statistiche/Edifici, vedi GameData.building_snapshots) — {} è lo stesso
	# default della classe. Riusa _population_snapshots_from_json (stesso identico schema chiave
	# int -> valore int, nessuna seconda funzione identica da mantenere in parallelo).
	game_data.building_snapshots = _population_snapshots_from_json(data["game"].get("building_snapshots", {}))
	# Serie per villaggio (2026-10-12) — {} per i salvataggi precedenti.
	game_data.village_population_snapshots = _village_snapshots_from_json(data["game"].get("village_population_snapshots", {}))
	game_data.village_building_snapshots = _village_snapshots_from_json(data["game"].get("village_building_snapshots", {}))
	# Ricchezza (2026-12-09): stesso schema delle medie dei parametri (chiave String -> anno -> float); {} per i vecchi.
	game_data.wealth_snapshots = _vital_snapshots_from_json(data["game"].get("wealth_snapshots", {}))
	game_data.village_wealth_snapshots = _village_vital_snapshots_from_json(data["game"].get("village_wealth_snapshots", {}))
	game_data.village_influence_snapshots = _village_influence_snapshots_from_json(data["game"].get("village_influence_snapshots", {}))
	# Coesione per villaggio (2026-10-14): {} per i salvataggi precedenti.
	game_data.village_cohesion_snapshots = _village_cohesion_snapshots_from_json(data["game"].get("village_cohesion_snapshots", {}))
	# Media dei parametri per anno (2026-10-25): {} per i salvataggi precedenti.
	game_data.vital_snapshots = _vital_snapshots_from_json(data["game"].get("vital_snapshots", {}))
	game_data.village_vital_snapshots = _village_vital_snapshots_from_json(data["game"].get("village_vital_snapshots", {}))
	# Media delle skill per anno (2026-10-25): stesso schema.
	game_data.skill_snapshots = _vital_snapshots_from_json(data["game"].get("skill_snapshots", {}))
	game_data.village_skill_snapshots = _village_vital_snapshots_from_json(data["game"].get("village_skill_snapshots", {}))
	# Riti sociali in corso (2026-10-14): [] per i salvataggi precedenti; numeri JSON riportati a int dove servono.
	game_data.active_social_rites.clear()
	for raw_rite in data["game"].get("active_social_rites", []):
		var social_rite: Dictionary = (raw_rite as Dictionary).duplicate(true)
		social_rite.erase("_frame")
		for int_key in ["building_id", "organizer_id", "uid"]:
			social_rite[int_key] = int(social_rite.get(int_key, -1))
		var convoked: Array = []
		for raw_id in social_rite.get("convoked", []):
			convoked.append(int(raw_id))
		social_rite["convoked"] = convoked
		game_data.active_social_rites.append(social_rite)
	# Numero del prossimo rito sociale (2026-10-24): 1 per i salvataggi precedenti (i loro riti non hanno uid).
	game_data.next_social_rite_uid = int(data["game"].get("next_social_rite_uid", 1))
	# .get(key, []) per compatibilità con save precedenti l'introduzione degli oggetti-scaduti
	# (Step 2, vedi GameData.expired_objects) — [] è lo stesso default della classe.
	game_data.expired_objects = _expired_objects_from_json(data["game"].get("expired_objects", []))
	# .get(key, 1) per compatibilità con save precedenti l'introduzione dell'allocatore id
	# HumanIndividual (vedi GameData.next_human_id) — 1 è lo stesso default della classe. Letto
	# diretto dal JSON, MAI ricalcolato da max(id caricati)+1: vedi il commento sul campo per il
	# perché quel pattern (usato invece per next_building_id sotto)
	# sarebbe sbagliato qui.
	game_data.next_human_id = int(data["game"].get("next_human_id", 1))
	# Mucchi a terra (2026-09-26, ground drop) — .get(key, []) per i salvataggi precedenti. Le voci passano
	# dallo stesso parser dei magazzini (_parse_stored_resources: attrezzi a istanze compresi).
	game_data.ground_piles.clear()
	for raw_pile in data["game"].get("ground_piles", []):
		if raw_pile is Dictionary:
			var pile := GroundPileService.from_save_data(raw_pile, _parse_stored_resources)
			if not pile.is_empty():
				game_data.ground_piles.append(pile)
	game_data.next_ground_pile_id = int(data["game"].get("next_ground_pile_id", 1))
	# Eventi casuali programmati (2026-09-26) — .get(key, []) per i salvataggi precedenti; giorno normalizzato a int
	# (JSON non distingue int/float).
	game_data.scheduled_random_events.clear()
	game_data.building_fire_pending = bool(data["game"].get("building_fire_pending", false))
	for raw_event in data["game"].get("scheduled_random_events", []):
		if raw_event is Dictionary and String(raw_event.get("id", "")) != "":
			var raw_params = raw_event.get("params", {})
			game_data.scheduled_random_events.append({
				"id": String(raw_event["id"]),
				"absolute_day": int(raw_event.get("absolute_day", 0)),
				"params": raw_params if raw_params is Dictionary else {},
			})
	# Raffreddamento per categoria di eventi (2026-09-27) — .get(key, {}) per i salvataggi precedenti; anno
	# normalizzato a int (JSON non distingue int/float).
	game_data.random_event_category_last_year.clear()
	var raw_category_years = data["game"].get("random_event_category_last_year", {})
	if raw_category_years is Dictionary:
		for category in raw_category_years.keys():
			game_data.random_event_category_last_year[String(category)] = int(raw_category_years[category])
	# Stato dei lavori senza nessuno assegnato (2026-10-07, JobBoardService) — .get(key, {}) per i salvataggi precedenti.
	game_data.job_board_states.clear()
	var raw_job_states = data["game"].get("job_board_states", {})
	if raw_job_states is Dictionary:
		for job_key in raw_job_states.keys():
			game_data.job_board_states[String(job_key)] = String(raw_job_states[job_key])
	# Priorità della lista (2026-10-08, JobBoardService) — partite precedenti: nessuna età, "Più adatto", ordine iniziale.
	game_data.job_board_entered_at.clear()
	var raw_entered_at = data["game"].get("job_board_entered_at", {})
	if raw_entered_at is Dictionary:
		for job_key in raw_entered_at.keys():
			game_data.job_board_entered_at[String(job_key)] = float(raw_entered_at[job_key])
	game_data.job_board_priority_mode = String(data["game"].get("job_board_priority_mode", JobBoardService.DEFAULT_PRIORITY_MODE))
	# Soglia della riparazione automatica (2026-10-10) — 50 per i salvataggi precedenti.
	JobBoardService.set_auto_repair_percent(game_data, int(data["game"].get("job_board_auto_repair_percent", JobBoardService.AUTO_REPAIR_DEFAULT_PERCENT)))
	# Sgombero automatico delle macerie (2026-10-10) — spento per i salvataggi precedenti.
	game_data.job_board_auto_clear_rubble = bool(data["game"].get("job_board_auto_clear_rubble", false))
	# Livelli minimi delle scorte (2026-10-10) — nessuno per i salvataggi precedenti; i numeri del JSON tornano float.
	# Massimi per risorsa (2026-10-18): nessuno nei salvataggi precedenti.
	game_data.stock_max_levels.clear()
	var raw_max_levels = data["game"].get("stock_max_levels", {})
	if raw_max_levels is Dictionary:
		for resource_name in raw_max_levels.keys():
			var max_level := int(raw_max_levels[resource_name])
			if max_level > 0:
				game_data.stock_max_levels[String(resource_name)] = max_level
	game_data.stock_min_levels.clear()
	var raw_min_levels = data["game"].get("stock_min_levels", {})
	if raw_min_levels is Dictionary:
		for resource_name in raw_min_levels.keys():
			var level := int(raw_min_levels[resource_name])
			if level > 0:
				game_data.stock_min_levels[String(resource_name)] = level
	game_data.stock_min_food_days = maxi(int(data["game"].get("stock_min_food_days", 0)), 0)
	game_data.stock_excess_meat_destination = String(data["game"].get("stock_excess_meat_destination", "warehouse"))
	game_data.stock_excess_fish_destination = String(data["game"].get("stock_excess_fish_destination", "warehouse"))
	# Regola del combustibile: il primo salvataggio (un solo N per tutti, "stock_fuel_min_per_building") la accende soltanto.
	game_data.stock_fuel_rule_enabled = bool(data["game"].get("stock_fuel_rule_enabled", int(data["game"].get("stock_fuel_min_per_building", 0)) > 0))
	# Livelli d'acqua negli edifici (2026-12-09): per tipo. Salvataggi precedenti: il vecchio "Acqua per tettoia"
	# (2026-11-07) diventa la riga della tettoia; gli altri tipi restano al loro default.
	game_data.stock_water_by_type.clear()
	var raw_water_levels = data["game"].get("stock_water_by_type", null)
	if raw_water_levels is Dictionary:
		for type_name in raw_water_levels:
			game_data.stock_water_by_type[String(type_name)] = maxi(int(raw_water_levels[type_name]), 0)
	elif data["game"].has("stock_water_per_shelter"):
		game_data.stock_water_by_type[WaterJarService.SHELTER_TYPE] = maxi(int(data["game"]["stock_water_per_shelter"]), 0)
	# Rifornisci le mangiatoie (2026-11-14): default per i salvataggi precedenti.
	game_data.stock_feeder_days = maxi(int(data["game"].get("stock_feeder_days", FeederStockService.DEFAULT_DAYS)), 0)
	# Lettiera (2026-11-17): default per i salvataggi precedenti.
	game_data.stock_bedding_days = maxi(int(data["game"].get("stock_bedding_days", BeddingStockService.DEFAULT_DAYS)), 0)
	# Giorni per specie (2026-11-17): vuoti per i salvataggi precedenti (ogni specie usa il numero unico di allora).
	game_data.stock_feeder_days_by_species = {}
	var saved_feeder_days: Variant = data["game"].get("stock_feeder_days_by_species", {})
	if saved_feeder_days is Dictionary:
		for species in saved_feeder_days:
			game_data.stock_feeder_days_by_species[String(species)] = maxi(int(saved_feeder_days[species]), 0)
	game_data.stock_bedding_days_by_species = {}
	var saved_bedding_days: Variant = data["game"].get("stock_bedding_days_by_species", {})
	if saved_bedding_days is Dictionary:
		for species in saved_bedding_days:
			game_data.stock_bedding_days_by_species[String(species)] = maxi(int(saved_bedding_days[species]), 0)
	# Pulizia del letame per specie (2026-11-17): vuota per i salvataggi precedenti.
	game_data.stock_manure_clean_by_species = {}
	var saved_manure_clean: Variant = data["game"].get("stock_manure_clean_by_species", {})
	if saved_manure_clean is Dictionary:
		for species in saved_manure_clean:
			game_data.stock_manure_clean_by_species[String(species)] = maxi(int(saved_manure_clean[species]), 0)
	game_data.stock_live_product_collect_by_species = {}
	var saved_live_collect: Variant = data["game"].get("stock_live_product_collect_by_species", {})
	if saved_live_collect is Dictionary:
		for species in saved_live_collect:
			game_data.stock_live_product_collect_by_species[String(species)] = clampi(int(saved_live_collect[species]), 0, 100)
	# Regola dei banchetti spontanei (2026-10-17) — 500 e accesa per i salvataggi precedenti.
	game_data.stock_banquet_safe_only = bool(data["game"].get("stock_banquet_safe_only", true))
	# Carne lasciata nelle postazioni (2026-10-20) — accesa per i salvataggi precedenti.
	game_data.stock_workstation_food_rule_enabled = bool(data["game"].get("stock_workstation_food_rule_enabled", true))
	game_data.stock_cultivation_auto = bool(data["game"].get("stock_cultivation_auto", true))
	game_data.stock_meadow_auto = bool(data["game"].get("stock_meadow_auto", true))
	game_data.stock_crop_workers = maxi(int(data["game"].get("stock_crop_workers", 4)), 1)
	# Posti dei pagliai (2026-12-09): salvataggi vecchi, 2 paglia e 2 fieno.
	var saved_haystack_slots = data["game"].get("stock_haystack_slots", [])
	game_data.stock_haystack_slots.assign(HaystackSlotService.DEFAULT_RULE)
	if saved_haystack_slots is Array:
		for i in range(mini((saved_haystack_slots as Array).size(), HaystackSlotService.SLOT_COUNT)):
			HaystackSlotService.set_general(game_data, i, String(saved_haystack_slots[i]))
	game_data.pit_drive_enabled = bool(data["game"].get("pit_drive_enabled", false))
	game_data.stock_fuel_min_by_type.clear()
	var raw_fuel_mins = data["game"].get("stock_fuel_min_by_type", {})
	if raw_fuel_mins is Dictionary:
		for type_name in raw_fuel_mins.keys():
			game_data.stock_fuel_min_by_type[String(type_name)] = maxi(int(raw_fuel_mins[type_name]), 0)
	# Regola "Rifornisci le Attrezzerie" (2026-10-18): spenta e senza desiderati nei salvataggi precedenti.
	game_data.stock_toolkit_rule_enabled = bool(data["game"].get("stock_toolkit_rule_enabled", false))
	game_data.stock_toolkit_targets.clear()
	var raw_toolkit_targets = data["game"].get("stock_toolkit_targets", {})
	if raw_toolkit_targets is Dictionary:
		for type_name in raw_toolkit_targets.keys():
			var raw_by_tool = raw_toolkit_targets[type_name]
			if not (raw_by_tool is Dictionary):
				continue
			var by_tool: Dictionary = {}
			for tool_name in raw_by_tool.keys():
				var level := int(raw_by_tool[tool_name])
				if level > 0:
					by_tool[String(tool_name)] = level
			if not by_tool.is_empty():
				game_data.stock_toolkit_targets[String(type_name)] = by_tool
	game_data.job_board_return_borrowed_tools = bool(data["game"].get("job_board_return_borrowed_tools", true))
	game_data.job_board_take_bag = bool(data["game"].get("job_board_take_bag", false))
	game_data.job_board_take_waterskin = bool(data["game"].get("job_board_take_waterskin", false))
	game_data.thirst_enabled = bool(data["game"].get("thirst_enabled", true))
	game_data.job_board_wear_apparel = bool(data["game"].get("job_board_wear_apparel", false))
	game_data.real_seconds_in_game = float(data["game"].get("real_seconds_in_game", 0.0))
	game_data.real_seconds_playing = float(data["game"].get("real_seconds_playing", 0.0))
	game_data.job_board_single_builder = bool(data["game"].get("job_board_single_builder", false))
	# Inventario del magazzino (2026-10-11): salvataggi precedenti = mai fatto (il primo entra subito in coda).
	game_data.inventory_interval_hours = maxi(int(data["game"].get("inventory_interval_hours", 24)), 1)
	game_data.stock_order_repeats_max = clampi(int(data["game"].get("stock_order_repeats_max", StockRequestService.ORDER_REPEATS_MAX)),
		1, StockRequestService.ORDER_REPEATS_MAX)
	game_data.last_inventory_end = float(data["game"].get("last_inventory_end", -1.0))
	game_data.last_inventory_by = String(data["game"].get("last_inventory_by", ""))
	game_data.stock_snapshot.clear()
	var raw_snapshot = data["game"].get("stock_snapshot", {})
	if raw_snapshot is Dictionary:
		for snapshot_name in (raw_snapshot as Dictionary).keys():
			game_data.stock_snapshot[String(snapshot_name)] = int(raw_snapshot[snapshot_name])
	# Parte in uso (2026-10-24): salvataggi precedenti = nessuna.
	game_data.stock_snapshot_in_use.clear()
	var raw_in_use = data["game"].get("stock_snapshot_in_use", {})
	if raw_in_use is Dictionary:
		for in_use_name in (raw_in_use as Dictionary).keys():
			game_data.stock_snapshot_in_use[String(in_use_name)] = int(raw_in_use[in_use_name])
	# Crudo sulle postazioni (2026-11-08): salvataggi precedenti = nessuno.
	game_data.stock_snapshot_processing.clear()
	var raw_processing = data["game"].get("stock_snapshot_processing", {})
	if raw_processing is Dictionary:
		for processing_name in (raw_processing as Dictionary).keys():
			game_data.stock_snapshot_processing[String(processing_name)] = int(raw_processing[processing_name])
	game_data.stock_snapshot_fill = []
	for fill_value in data["game"].get("stock_snapshot_fill", []):
		game_data.stock_snapshot_fill.append(float(fill_value))
	game_data.stock_snapshot_time = float(data["game"].get("stock_snapshot_time", -1.0))
	game_data.job_board_kind_order.clear()
	var raw_kind_order = data["game"].get("job_board_kind_order", [])
	if raw_kind_order is Array:
		for kind in raw_kind_order:
			game_data.job_board_kind_order.append(String(kind))
	# Ordini creati dal cassetto (2026-10-09) — .get(key, []) per i salvataggi precedenti; voci senza id o tipo scartate.
	# I numeri del JSON tornano float: id e quantità riportati a int. Il prossimo id non scende mai sotto uno caricato.
	game_data.drawer_orders.clear()
	var next_order_id := int(data["game"].get("next_drawer_order_id", 1))
	var raw_drawer_orders = data["game"].get("drawer_orders", [])
	if raw_drawer_orders is Array:
		for raw_order in raw_drawer_orders:
			if not (raw_order is Dictionary) or not (raw_order as Dictionary).has("id") or String((raw_order as Dictionary).get("type", "")) == "":
				continue
			var order := (raw_order as Dictionary).duplicate(true)
			order["id"] = int(order["id"])
			order["type"] = String(order["type"])
			# Ordine "dry" rinominato "transport" (2026-10-16); quelli del combustibile senza fuel_amount (primo formato)
			# si scartano: li ricrea il prossimo inventario.
			if order["type"] == "dry":
				order["type"] = "transport"
			if order.has("fuel_target_id"):
				if not order.has("fuel_amount"):
					continue
				order["fuel_target_id"] = int(order["fuel_target_id"])
			if order.has("quantity"):
				order["quantity"] = int(order["quantity"])
			game_data.drawer_orders.append(order)
			next_order_id = maxi(next_order_id, int(order["id"]) + 1)
	game_data.next_drawer_order_id = next_order_id
	# Posti dei coordinatori (2026-10-09) — .get(key, {}) per i salvataggi precedenti; i numeri tornano a int. Se chi
	# coordinava non ha più "Coordina", CoordinatorService libera il posto al primo giro.
	game_data.coordinator_posts.clear()
	var raw_posts = data["game"].get("coordinator_posts", {})
	if raw_posts is Dictionary:
		for post_key in (raw_posts as Dictionary).keys():
			var raw_post = raw_posts[post_key]
			if not (raw_post is Dictionary):
				continue
			var queue: Array = []
			for raw_id in (raw_post as Dictionary).get("queue", []):
				queue.append(int(raw_id))
			game_data.coordinator_posts[String(post_key)] = {
				"coordinator_id": int((raw_post as Dictionary).get("coordinator_id", -1)), "queue": queue,
				"serving_id": int((raw_post as Dictionary).get("serving_id", -1)),
				"serving_since": float((raw_post as Dictionary).get("serving_since", 0.0)),
			}
	# Gruppi di visitatori (2026-09-27) — .get(key, []) per i salvataggi precedenti; voci non valide scartate.
	# Il prossimo id non scende mai sotto quello di un gruppo caricato.
	game_data.visitor_parties.clear()
	game_data.next_visitor_party_id = int(data["game"].get("next_visitor_party_id", 1))
	for raw_party in data["game"].get("visitor_parties", []):
		if not raw_party is Dictionary:
			continue
		var party := VisitorParty.from_save_data(raw_party)
		if party == null:
			continue
		game_data.visitor_parties.append(party)
		game_data.next_visitor_party_id = maxi(game_data.next_visitor_party_id, party.id + 1)
	# Storico delle bande (2026-12-04) — .get(key, []) per i salvataggi precedenti; voci non valide scartate.
	game_data.band_history.clear()
	for raw_entry in data["game"].get("band_history", []):
		if raw_entry is Dictionary:
			game_data.band_history.append((raw_entry as Dictionary).duplicate(true))
	# Storia della partita (2026-12-12) — .get(key, ...) per i salvataggi precedenti (storia vuota); voci non valide scartate.
	game_data.chronicle.clear()
	for raw_entry in data["game"].get("chronicle", []):
		if raw_entry is Dictionary:
			game_data.chronicle.append(ChronicleService.normalize_loaded_entry(raw_entry as Dictionary))
	var raw_firsts: Variant = data["game"].get("chronicle_firsts", {})
	game_data.chronicle_firsts = (raw_firsts as Dictionary).duplicate(true) if raw_firsts is Dictionary else {}
	game_data.chief_terms.clear()
	# Giudizi dei capi (2026-12-12).
	var raw_judgments: Variant = data["game"].get("chief_judgments", [])
	game_data.chief_judgments = (raw_judgments as Array).duplicate(true) if raw_judgments is Array else []
	for raw_term in data["game"].get("chief_terms", []):
		if raw_term is Dictionary:
			game_data.chief_terms.append(ChronicleService.normalize_loaded_term(raw_term as Dictionary))
	# Scontri in corso (2026-12-07) — .get(key, {}) per i salvataggi precedenti.
	var raw_combat: Variant = data["game"].get("combat_records", {})
	game_data.combat_records = (raw_combat as Dictionary).duplicate(true) if raw_combat is Dictionary else {}
	# Zone di lavoro (2026-09-27) — .get(key, []) per i salvataggi precedenti; voci non valide scartate. Il prossimo id
	# non scende mai sotto quello di una zona caricata.
	game_data.work_areas.clear()
	game_data.next_work_area_id = int(data["game"].get("next_work_area_id", 1))
	for raw_area in data["game"].get("work_areas", []):
		if not raw_area is Dictionary:
			continue
		var area := WorkArea.from_save_data(raw_area)
		if area == null:
			continue
		game_data.work_areas.append(area)
		game_data.next_work_area_id = maxi(game_data.next_work_area_id, area.id + 1)
	game_data.work_areas_revision += 1
	for pile in game_data.ground_piles:
		game_data.next_ground_pile_id = maxi(game_data.next_ground_pile_id, pile.id + 1)
		for carcass in pile.carcasses:
			game_data.next_ground_pile_id = maxi(game_data.next_ground_pile_id, int(carcass["id"]) + 1)
	# Carcasse salvate prima che avessero un id (2026-09-26, macellazione): ricevono un id nuovo.
	for pile in game_data.ground_piles:
		for carcass in pile.carcasses:
			if int(carcass["id"]) < 0:
				carcass["id"] = game_data.allocate_ground_pile_id()

	var world_data = data["world"]
	var world := World.new()

	world.cells.clear()
	for cell_data in world_data["cells"]:
		var cell := MacroCellData.new(
			int(cell_data["x"]),
			int(cell_data["y"])
		)
		cell.terrain_base = int(cell_data["terrain_base"])
		cell.water_type = int(cell_data["water_type"])
		cell.river_shape = int(cell_data.get("river_shape", GameTypes.RiverShape.NONE))
		cell.stream_edges = int(cell_data.get("stream_edges", 0))
		cell.stream_has_spring = bool(cell_data.get("stream_has_spring", false))
		cell.coast_type = int(cell_data["coast_type"])
		cell.biome = int(cell_data["biome"])
		world.cells.append(cell)
	# Salvataggi precedenti ai ruscelli: la rete viene generata una sola volta qui.
	world.streams_generated = bool(world_data.get("streams_generated", false))
	if not world.streams_generated:
		StreamNetworkGenerator.generate(world)

	world.cell_states.clear()
	if world_data.has("cell_states"):
		# Pebble (2026-10-05): vedi lo scarto del registro vecchio nel ciclo di lot_registry sotto.
		var pebble_registry_is_harvest: bool = bool(data.get("pebble_registry_is_harvest", false))
		var stone_position_names := LotCapacityService.get_resource_names_for_lot_source(SecondaryResourceTypes.LotSource.STONE_POSITION)
		for state_data in world_data["cell_states"]:
			var state := MacroCellState.new(
				int(state_data["x"]),
				int(state_data["y"])
			)
			var quantity_data = state_data.get("resource_quantity", {})
			for key in quantity_data.keys():
				state.resource_quantity[int(key)] = int(quantity_data[key])
			# Uccelli tolti dalla simulazione il 2026-11-07: il numero dei salvataggi vecchi non si carica.
			state.resource_quantity.erase(GameTypes.WorldObjectType.BIRDS)
			var dedicated = state_data.get("dedicated_space", {})
			for key in dedicated.keys():
				state.dedicated_space[int(key)] = int(dedicated[key])
			var has_ever_grown_data = state_data.get("has_ever_grown", {})
			for key in has_ever_grown_data.keys():
				state.has_ever_grown[int(key)] = bool(has_ever_grown_data[key])
			var subtype_data = state_data.get("subtype_composition", {})
			for type_key in subtype_data.keys():
				var inner: Dictionary = {}
				for subtype_name in subtype_data[type_key].keys():
					inner[subtype_name] = int(subtype_data[type_key][subtype_name])
				state.subtype_composition[int(type_key)] = inner
			# Stesso pattern di subtype_composition sopra, un livello di nesting in più
			# (WorldObjectType -> subtype_name -> AgeBand -> int). .get(key, {}) per compatibilità
			# con save precedenti a questa feature (che non hanno affatto la chiave).
			var age_data = state_data.get("age_composition", {})
			for type_key in age_data.keys():
				var inner_subtypes: Dictionary = {}
				for subtype_name in age_data[type_key].keys():
					var inner_ages: Dictionary = {}
					for age_key in age_data[type_key][subtype_name].keys():
						inner_ages[int(age_key)] = int(age_data[type_key][subtype_name][age_key])
					inner_subtypes[subtype_name] = inner_ages
				state.age_composition[int(type_key)] = inner_subtypes
			state.river_space = int(state_data.get("river_space", 0))
			var water_space_data = state_data.get("water_dedicated_space", {})
			for key in water_space_data.keys():
				state.water_dedicated_space[int(key)] = int(water_space_data[key])
			var pending_surplus_data = state_data.get("pending_migration_surplus", {})
			for key in pending_surplus_data.keys():
				state.pending_migration_surplus[int(key)] = float(pending_surplus_data[key])
			var secondary_stock_data = state_data.get("secondary_resource_stock", {})
			for resource_name in secondary_stock_data.keys():
				state.secondary_resource_stock[resource_name] = float(secondary_stock_data[resource_name])
			state.pending_grass_space_debt = float(state_data.get("pending_grass_space_debt", 0.0))
			state.pending_fish_space_debt = float(state_data.get("pending_fish_space_debt", 0.0))
			# LOD0: assente = false (mai scoperta), vedi GameSaveService per il perché è condizionale.
			state.has_ever_been_discovered = bool(state_data.get("has_ever_been_discovered", false))
			# Assente su una cella scoperta: era accesa al salvataggio, o il salvataggio è vecchio (motore su tutto il mondo,
			# quindi allineata fino a quel giorno). In entrambi i casi è ferma da oggi.
			state.frozen_since_absolute_day = int(state_data.get("frozen_since_absolute_day", game_data.get_absolute_day() if state.has_ever_been_discovered else -1))
			# Guadi (2026-09-27, pathfinding): assente = nessun guado.
			var ford_positions: Array = []
			for pos_data in state_data.get("ford_positions", []):
				ford_positions.append(Vector2i(int(pos_data["x"]), int(pos_data["y"])))
			state.ford_positions = ford_positions
			if state_data.has("stone_positions"):
				var stone_positions: Array = []
				for pos_data in state_data["stone_positions"]:
					stone_positions.append(Vector2i(int(pos_data["x"]), int(pos_data["y"])))
				state.stone_positions = stone_positions
				state.stone_positions_generated = true
				# PEBBLE — nasce/vive insieme a stone_positions (vedi GameSaveService), ora
				# ricaricato dal registro unificato "lot_registry" sotto, non più da una sezione
				# dedicata.
			# Giacimenti di argilla (2026-11-03) — assenti nei salvataggi precedenti: generati alla prossima attivazione.
			if state_data.has("clay_positions"):
				for pos_data in state_data["clay_positions"]:
					state.clay_positions[Vector2i(int(pos_data["x"]), int(pos_data["y"]))] = true
				state.clay_positions_generated = true
			for extracted_clay_data in state_data.get("extracted_clay_by_position", []):
				state.extracted_clay_by_position[Vector2i(int(extracted_clay_data["x"]), int(extracted_clay_data["y"]))] = int(extracted_clay_data["amount"])
			# Lavoro di taglio già fatto (2026-10-04, task Cut) — assente nei salvataggi precedenti.
			var cut_progress_data: Variant = state_data.get("cut_work_progress", {})
			if cut_progress_data is Dictionary:
				for progress_key in cut_progress_data.keys():
					state.cut_work_progress[String(progress_key)] = float(cut_progress_data[progress_key])
			# Pietra tolta dalle rocce (2026-10-05, Quarry) — assente nei salvataggi precedenti.
			for quarried_data in state_data.get("quarried_stone_by_position", []):
				state.quarried_stone_by_position[Vector2i(int(quarried_data["x"]), int(quarried_data["y"]))] = int(quarried_data["amount"])
			# Pesce dei ruscelli pescato (2026-10-31) — assente nei salvataggi precedenti: ruscelli pieni.
			for fish_data in state_data.get("stream_fish_taken", []):
				state.stream_fish_taken[Vector2i(int(fish_data["x"]), int(fish_data["y"]))] = {
					"count": int(fish_data["count"]), "since": int(fish_data["since"])
				}
			for pos_data in state_data.get("vegetation_cut_exceptions", []):
				var cut_key := Vector3i(int(pos_data["x"]), int(pos_data["y"]), int(pos_data["i"]))
				state.vegetation_cut_exceptions[cut_key] = {
					"origin_type": int(pos_data["origin_type"]),
					"cut_year": int(pos_data["cut_year"]),
					"size_multiplier": float(pos_data.get("size_multiplier", 1.0))
				}
			# Vector3i: "i" assente (.get(..., 0)) copre solo le entry già scritte in questa stessa
			# sessione di sviluppo col vecchio formato bacato (x,y senza indice) — non un requisito
			# di compatibilità reale, dato lo stadio del progetto.
			for pos_data in state_data.get("tree_virtual_birth_year", []):
				var tree_key := Vector3i(int(pos_data["x"]), int(pos_data["y"]), int(pos_data.get("i", 0)))
				state.tree_virtual_birth_year[tree_key] = int(pos_data["year"])
			for pos_data in state_data.get("shrub_virtual_birth_year", []):
				var shrub_key := Vector3i(int(pos_data["x"]), int(pos_data["y"]), int(pos_data.get("i", 0)))
				state.shrub_virtual_birth_year[shrub_key] = int(pos_data["year"])
			for pos_data in state_data.get("tree_individual_subtype", []):
				var tree_subtype_key := Vector3i(int(pos_data["x"]), int(pos_data["y"]), int(pos_data["i"]))
				state.tree_individual_subtype[tree_subtype_key] = String(pos_data["subtype"])
			for pos_data in state_data.get("shrub_individual_subtype", []):
				var shrub_subtype_key := Vector3i(int(pos_data["x"]), int(pos_data["y"]), int(pos_data["i"]))
				state.shrub_individual_subtype[shrub_subtype_key] = String(pos_data["subtype"])
			for pos_data in state_data.get("tree_claimed_lots", []):
				state.tree_claimed_lots[Vector2i(int(pos_data["x"]), int(pos_data["y"]))] = true
			for pos_data in state_data.get("shrub_claimed_lots", []):
				state.shrub_claimed_lots[Vector2i(int(pos_data["x"]), int(pos_data["y"]))] = true
			var seed_origins_data: Dictionary = state_data.get("neighbor_seed_origins", {})
			for type_key in seed_origins_data.keys():
				var origin_data: Dictionary = seed_origins_data[type_key]
				state.neighbor_seed_origins[int(type_key)] = Vector2i(int(origin_data["x"]), int(origin_data["y"]))
			# Disposizione salvata della vegetazione (2026-10-24, progetto B fase 1). Assente (salvataggi precedenti) =
			# non pronta: la rifà il generatore alla prima vista.
			VegetationLayoutService.load_save_data(state, state_data.get("vegetation_layout", {}))
			# Registro unificato "capacita per lotto" (2026-09-19, richiesta utente, refactor
			# lot_source) - un solo loop su tutte le entry salvate (una per resource_name presente:
			# pebble/stick/plant_fiber/mushroom/wild_vegetables), stesso principio gia in uso per
			# berry_harvested_by_lot sotto. resource_entry.get("resource_name", "") vuoto -> entry
			# scartata (mai un formato precedente a questo refactor: "NON serve retrocompatibilita
			# con i salvataggi esistenti", richiesta esplicita utente). Solo il registro
			# "raccolto/residuo" viene ricaricato qui - la "capacity" delle risorse non-STONE_
			# POSITION e una cache RUNTIME (MacroCellState.lot_capacity_cache), mai persistita, si
			# ripopola da sola alla prima query/refresh dopo il load.
			for resource_entry in state_data.get("lot_registry", []):
				var lot_resource_name: String = String(resource_entry.get("resource_name", ""))
				if lot_resource_name == "":
					continue
				# Pebble (2026-10-05): nei salvataggi senza "pebble_registry_is_harvest" il registro era il residuo di
				# ogni roccia, non il raccolto — scartato, le rocce ripartono piene.
				if not pebble_registry_is_harvest and stone_position_names.has(lot_resource_name):
					continue
				var lot_registry_per_lot: Dictionary = {}
				for pos_data in resource_entry.get("lots", []):
					lot_registry_per_lot[Vector2i(int(pos_data["x"]), int(pos_data["y"]))] = int(pos_data["v"])
				state.lot_registry[lot_resource_name] = lot_registry_per_lot
			# Raccolto per lotto delle risorse "fruit stock" (2026-09-17, richiesta utente — poi
			# GENERALIZZATO in preparazione di fruit/acorn, nessun cambio di comportamento per
			# berry) — un solo blocco che itera le entry salvate (una per resource_name presente,
			# oggi solo "berry"), .get() con default [] per compatibilità coi save precedenti a
			# questo campo. resource_entry.get("resource_name", "") (BUGFIX, non un ["resource_
			# name"] diretto: un save precedente al formato annidato per risorsa aveva qui il
			# vecchio formato flat {x,y,harvested} SENZA questa chiave — "Invalid access to
			# property or key" su un salvataggio vecchio, segnalato dall'utente) — resource_name
			# vuoto = entry nel vecchio formato, scartata: nessuna migrazione del raccolto pre-
			# refactor, comportamento accettato esplicitamente dall'utente ("non è retrocompatibile,
			# non fa niente").
			for resource_entry in state_data.get("berry_harvested_by_lot", []):
				var resource_name: String = String(resource_entry.get("resource_name", ""))
				if resource_name == "":
					continue
				var per_lot: Dictionary = {}
				for pos_data in resource_entry.get("lots", []):
					per_lot[Vector2i(int(pos_data["x"]), int(pos_data["y"]))] = int(pos_data["harvested"])
				state.berry_harvested_by_lot[resource_name] = per_lot
			# wild_vegetables (2026-09-19) — ora nel registro unificato "lot_registry" sopra, non
			# più in una sezione dedicata.
			for pos_data in state_data.get("vegetation_death_exceptions", []):
				var death_key := Vector3i(int(pos_data["x"]), int(pos_data["y"]), int(pos_data["i"]))
				state.vegetation_death_exceptions[death_key] = {
					"origin_type": int(pos_data["origin_type"]),
					"death_year": int(pos_data["death_year"]),
					"size_multiplier": float(pos_data.get("size_multiplier", 1.0))
				}
			var bonuses_data = state_data.get("active_growth_bonuses", {})
			for key in bonuses_data.keys():
				var bonus_data = bonuses_data[key]
				state.active_growth_bonuses[int(key)] = {
					"multiplier": float(bonus_data["multiplier"]),
					"trigger_absolute_day": int(bonus_data["trigger_absolute_day"]),
					"duration_years": int(bonus_data["duration_years"])
				}
			world.cell_states.append(state)

	# Edifici piazzati (vedi GameSaveService per il formato) — .get(key, []) per compatibilità con
	# save precedenti l'introduzione del sistema di building: nessuna chiave "buildings" -> array
	# vuoto, stesso comportamento di un mondo appena creato senza edifici. Un building_type_name
	# non più risolvibile in BuildingCalculator (rules == null, es. .tres rimosso/rinominato) viene
	# scartato invece di propagare un Building con rules nulla che crasherebbe al primo utilizzo.
	world.buildings.clear()
	if world_data.has("buildings"):
		for building_data in world_data["buildings"]:
			var building_type_name := String(building_data.get("building_type_name", ""))
			var building_rules := BuildingCalculator.get_building_rules(building_type_name)
			if building_rules == null:
				continue
			var building := Building.new(
				building_rules,
				int(building_data["macro_x"]),
				int(building_data["macro_y"]),
				building_type_name
			)
			building.id = int(building_data.get("id", 0))
			building.micro_x = int(building_data.get("micro_x", 0))
			building.micro_y = int(building_data.get("micro_y", 0))
			building.construction_started_day = int(building_data.get("construction_started_day", -1))
			building.is_complete = bool(building_data.get("is_complete", false))
			# site_setup_complete (2026-09-11, richiesta utente) — .get(key, building.is_complete),
			# non un semplice `false`, per compatibilità con save salvati PRIMA che questo campo
			# esistesse: quei save non conoscevano la fase "cantiere in attesa" e ogni edificio lì
			# presente era già completo (is_complete=true — MicroCellRenderer non usa comunque
			# site_setup_complete quando is_complete è true, vedi _draw_buildings) — usare is_complete
			# come fallback evita comportamenti diversi tra un edificio pre-esistente e uno nuovo, pur
			# senza che sia mai osservabile oggi (nessun save pre-esistente ha davvero is_complete=
			# false, la Build Task è arrivata dopo).
			building.site_setup_complete = bool(building_data.get("site_setup_complete", building.is_complete))
			# Edificio "da demolire" (2026-09-27, Demolish Task) — false per i salvataggi precedenti.
			building.is_marked_for_demolition = bool(building_data.get("is_marked_for_demolition", false))
			# Riparazione richiesta (2026-10-10) — false per i salvataggi precedenti.
			building.repair_requested = bool(building_data.get("repair_requested", false))
			# Escluso dalla riparazione automatica (2026-10-10) — false per i salvataggi precedenti.
			building.repair_auto_excluded = bool(building_data.get("repair_auto_excluded", false))
			# Rito ordinato dal pannello (2026-10-14) — "" per i salvataggi precedenti.
			building.requested_rite_id = String(building_data.get("requested_rite_id", ""))
			# Livello d'acqua della singola tettoia (2026-11-07) — regola generale per i salvataggi precedenti.
			building.water_target_override = int(building_data.get("water_target_override", -1))
			# Fine dell'ultimo rito per tipo (2026-10-26) — vuoto per i salvataggi precedenti.
			building.last_rite_end_day = {}
			var saved_last_rite_end_day: Variant = building_data.get("last_rite_end_day", {})
			if saved_last_rite_end_day is Dictionary:
				for rite_key in saved_last_rite_end_day:
					building.last_rite_end_day[String(rite_key)] = int(saved_last_rite_end_day[rite_key])
			# Soglia di calorie del banchetto (2026-10-17) — -1 (valore dei dati) per i salvataggi precedenti.
			building.feast_calorie_threshold = int(building_data.get("feast_calorie_threshold", -1))
			# Veglia delle stelle (2026-10-29) — tutte le stagioni e niente annunciato per i salvataggi precedenti.
			var saved_vigil_seasons = building_data.get("star_vigil_seasons", [0, 1, 2, 3])
			building.star_vigil_seasons.clear()
			if saved_vigil_seasons is Array:
				for season in saved_vigil_seasons:
					building.star_vigil_seasons.append(int(season))
			building.star_vigil_announced_day = int(building_data.get("star_vigil_announced_day", -1))
			building.star_vigil_guide_id = int(building_data.get("star_vigil_guide_id", -1))
			# Macerie (2026-10-10) — "" per i salvataggi precedenti.
			building.rubble_source_name = String(building_data.get("rubble_source_name", ""))
			# Origine delle macerie (2026-10-18): nei salvataggi precedenti crollo se c'è l'edificio d'origine, altrimenti detriti.
			building.rubble_origin = String(building_data.get("rubble_origin",
				Building.RUBBLE_ORIGIN_COLLAPSE if building.rubble_source_name != "" else Building.RUBBLE_ORIGIN_DROPPED))
			building.rubble_auto_excluded = bool(building_data.get("rubble_auto_excluded", false))
			building.current_durability = float(building_data.get("current_durability", 0.0))
			building.built_year = int(building_data.get("built_year", -1))
			# Villaggio di appartenenza (2026-10-12) — -1 per i salvataggi precedenti (VillageService.sync li adotta).
			building.village_id = int(building_data.get("village_id", -1))
			# Punti di influenza e giorno dell'ultimo guadagno (2026-10-03, punti e soglie): assenti nei salvataggi vecchi
			# = punti 0 (il vecchio "influence_radius" del passo 4c è ignorato). JSON salva le chiavi come stringhe:
			# riportate a int (InfluenceService.InfluenceType).
			# Ultimo rito celebrato qui (2026-10-02): -1 (mai) per i salvataggi precedenti.
			building.last_rite_absolute_day = int(building_data.get("last_rite_absolute_day", -1))
			building.influence_points = {}
			var saved_influence_points: Variant = building_data.get("influence_points", {})
			if saved_influence_points is Dictionary:
				for influence_key in (saved_influence_points as Dictionary).keys():
					building.influence_points[int(influence_key)] = float(saved_influence_points[influence_key])
			# Sepolti (2026-10-04, cumulo sepolcrale): [] nei salvataggi precedenti.
			building.buried = []
			for buried_entry in building_data.get("buried", []):
				if buried_entry is Dictionary:
					building.buried.append(buried_entry)
			# Ossario (2026-11-14): [] nei salvataggi precedenti; i sepolti vecchi ci passano al primo fine anno.
			building.ossuary = []
			for ossuary_entry in building_data.get("ossuary", []):
				if ossuary_entry is Dictionary:
					building.ossuary.append(ossuary_entry)
			# Specie tenuta (2026-11-12, tettoia delle gabbie): "" (Qualunque) nei salvataggi precedenti.
			building.kept_species = String(building_data.get("kept_species", ""))
			# Mangiatoia (2026-11-13): vuota nei salvataggi precedenti.
			building.feeder_space_used = float(building_data.get("feeder_space_used", 0.0))
			building.feeder_calories = float(building_data.get("feeder_calories", 0.0))
			building.feeder_species = String(building_data.get("feeder_species", ""))
			building.feeder_foods.clear()
			var saved_feeder_foods: Dictionary = building_data.get("feeder_foods", {})
			for food_name in saved_feeder_foods.keys():
				var food_entry: Dictionary = saved_feeder_foods[food_name]
				# Lotti (2026-11-17): nei salvataggi precedenti il cibo intero diventa un lotto solo.
				var saved_lots: Array = food_entry.get("lots", [
					{"units": food_entry.get("units", 0.0), "decay": food_entry.get("decay", 0.0)},
				])
				var lots: Array = []
				for saved_lot: Dictionary in saved_lots:
					lots.append({"units": float(saved_lot.get("units", 0.0)), "decay": float(saved_lot.get("decay", 0.0))})
				var total_units := 0.0
				var oldest_decay := 0.0
				for lot: Dictionary in lots:
					total_units += float(lot["units"])
					oldest_decay = maxf(oldest_decay, float(lot["decay"]))
				building.feeder_foods[String(food_name)] = {"units": total_units, "decay": oldest_decay, "lots": lots}
			building.feeder_days_override = int(building_data.get("feeder_days_override", -1))
			building.bedding_straw = float(building_data.get("bedding_straw", 0.0))
			building.bedding_days_override = int(building_data.get("bedding_days_override", -1))
			building.bedding_days_with_animals = int(building_data.get("bedding_days_with_animals", 0))
			building.bedding_days_empty = int(building_data.get("bedding_days_empty", 0))
			building.manure_pending = float(building_data.get("manure_pending", 0.0))
			building.manure_clean_override = int(building_data.get("manure_clean_override", -1))
			building.live_product_pending = {}
			var saved_live_pending: Variant = building_data.get("live_product_pending", {})
			if saved_live_pending is Dictionary:
				for product in saved_live_pending:
					building.live_product_pending[String(product)] = float(saved_live_pending[product])
			building.live_product_collect_override = int(building_data.get("live_product_collect_override", -1))
			building.field_seed_level = int(building_data.get("field_seed_level", -1))
			var saved_ingredient_levels = building_data.get("ingredient_stock_levels", {})
			if saved_ingredient_levels is Dictionary:
				for ingredient in saved_ingredient_levels:
					building.ingredient_stock_levels[String(ingredient)] = maxi(int(saved_ingredient_levels[ingredient]), 0)
			building.crop_worker_limit = int(building_data.get("crop_worker_limit", -1))
			var building_haystack_slots = building_data.get("haystack_slots", [])
			if building_haystack_slots is Array:
				for i in range(mini((building_haystack_slots as Array).size(), HaystackSlotService.SLOT_COUNT)):
					HaystackSlotService.set_own(building, i, String(building_haystack_slots[i]))
			building.production_deliver = int(building_data.get("production_deliver", -1))
			building.field_care_remedy = int(building_data.get("field_care_remedy", -1))
			building.field_care_threshold = int(building_data.get("field_care_threshold", -1))
			# Terreno coltivato (2026-11-15): vuoto nei salvataggi precedenti.
			building.crop_species = String(building_data.get("crop_species", ""))
			# Lotti (2026-11-15, passo 2 dei campi); i salvataggi di prima avevano un solo terreno sull'edificio: diventa il
			# lotto della sua microcella (l'orto).
			building.crop_lots.clear()
			if building_data.has("crop_lots"):
				for lot_data in building_data["crop_lots"]:
					building.crop_lots.append(CropLot.from_dict(lot_data))
			elif building_data.has("crop_phase"):
				building.crop_lots.append(CropLot.from_dict({
					"x": building.micro_x, "y": building.micro_y, "phase": building_data.get("crop_phase", 0),
					"sown": building_data.get("crop_sown", 0), "sprouts": building_data.get("crop_sprouts", 0),
					"mature": building_data.get("crop_mature", 0), "seeds": building_data.get("crop_seeds", 0),
					"labor": building_data.get("crop_labor", 0.0)}))
			# Salvataggi con la vecchia casella "crop_auto": spenta -> sempre no, accesa -> come la regola.
			if building_data.has("crop_auto_mode"):
				building.crop_auto_mode = clampi(int(building_data["crop_auto_mode"]), 0, 2)
			else:
				building.crop_auto_mode = 0 if bool(building_data.get("crop_auto", true)) else 2
			building.soil_fertility = float(building_data.get("soil_fertility", 1.0))
			# Appezzamenti entrati nel campo (2026-11-15): assenti nei salvataggi precedenti.
			building.field_extra_cells.clear()
			for cell_data in building_data.get("field_extra_cells", []):
				building.field_extra_cells.append(Vector2i(int(cell_data[0]), int(cell_data[1])))
			# Campo scelto per l'appezzamento (2026-12-02): assente nei salvataggi precedenti.
			building.plot_field_id = int(building_data.get("plot_field_id", -1))
			# Guado sul gradino diagonale (2026-11-28): assente nei salvataggi precedenti (nessuna compagna).
			var saved_partner: Array = building_data.get("ford_partner", [-1, -1])
			building.ford_partner = Vector2i(int(saved_partner[0]), int(saved_partner[1])) if saved_partner.size() == 2 else Building.NO_FORD_PARTNER
			# Rocce dell'affioramento (2026-12-13, Roccia dipinta): assenti nei salvataggi precedenti. Le rocce tornano
			# protette dalla cava (RockOutcropService.register, registro solo in memoria).
			building.rock_cells.clear()
			for cell_data in building_data.get("rock_cells", []):
				building.rock_cells.append(Vector2i(int(cell_data[0]), int(cell_data[1])))
			if not building.rock_cells.is_empty():
				RockOutcropService.register(world, building)
			# Materiali davvero usati (2026-11-15): assenti nei salvataggi precedenti (vale required_materials).
			building.built_materials.clear()
			var saved_built: Dictionary = building_data.get("built_materials", {})
			for material_name in saved_built.keys():
				building.built_materials[String(material_name)] = int(saved_built[material_name])
			var saved_tracking = building_data.get("fertility_tracking", {})
			building.fertility_tracking = saved_tracking if saved_tracking is Dictionary else {}
			# Lotti da rizollare (2026-12-12): il JSON li ricarica come float, needs_retill li cerca come int (CropLot.key_of).
			if building.fertility_tracking.get(FieldFertilityService.KEY_RETILL) is Array:
				var retill_keys: Array = []
				for key in building.fertility_tracking[FieldFertilityService.KEY_RETILL]:
					retill_keys.append(int(key))
				building.fertility_tracking[FieldFertilityService.KEY_RETILL] = retill_keys
			building.slaughter_above = maxi(int(building_data.get("slaughter_above", 0)), 0)
			building.over_capacity_since_day = int(building_data.get("over_capacity_since_day", -1))
			# Rifiuti (2026-10-18, Fossa dei rifiuti): 0 nei salvataggi precedenti.
			building.waste_stored = int(building_data.get("waste_stored", 0))
			building.waste_reserved = int(building_data.get("waste_reserved", 0))
			# Svuota la Fossa (2026-10-18): false nei salvataggi precedenti.
			building.waste_emptying = bool(building_data.get("waste_emptying", false))
			building.waste_closed = bool(building_data.get("waste_closed", false))
			building.gate_open = bool(building_data.get("gate_open", true))
			building.gate_toggle_requested = bool(building_data.get("gate_toggle_requested", false))
			building.awaiting_site_cut = bool(building_data.get("awaiting_site_cut", false))
			building.influence_last_gain_day = {}
			var saved_last_gain_day: Variant = building_data.get("influence_last_gain_day", {})
			if saved_last_gain_day is Dictionary:
				for influence_key in (saved_last_gain_day as Dictionary).keys():
					building.influence_last_gain_day[int(influence_key)] = int(saved_last_gain_day[influence_key])
			# stored_resources (2026-09-09, richiesta utente, Step 3 decadimento) — formato cambiato
			# da resource_name -> int diretto a resource_name -> {"quantity","decay_fraction"} (vedi
			# BuildingStorageService/Building.gd). _parse_stored_resources sotto gestisce ENTRAMBI i
			# formati per voce, cosi' un save salvato PRIMA di questo passo (dove stored_resources
			# era comunque sempre vuoto in pratica, ma la retrocompatibilità resta corretta anche se
			# non lo fosse stato) continua a caricare senza perdere dati — un intero vecchio letto
			# come {"quantity": vecchio_intero, "decay_fraction": 0.0}, mai un breaking change.
			building.stored_resources = _parse_stored_resources(building_data.get("stored_resources", {}))
			# Macerie dei salvataggi precedenti ai detriti (2026-10-18): ricevono i detriti dello sgombero a viaggi.
			if building.is_rubble() and not building.stored_resources.has(WasteDisposalService.DEBRIS_RESOURCE):
				WasteDisposalService.seed_rubble_debris(building)
			# construction_progress (2026-09-10, richiesta utente — preparazione Build Task; primi
			# consumatori arrivati il 2026-09-11 con BuildAction/SetupSiteAction/ClearAction) —
			# .get(key, {}) per compatibilità con save precedenti l'introduzione del campo, stesso
			# pattern già usato per ogni altro campo opzionale in questo file. Nessun parsing dedicato
			# come _parse_stored_resources sopra: il contenuto ("site_setup_days_done"/
			# "clear_days_done"/"labor_accumulated", tutti float) passa così com'è — CONFERMATO
			# (2026-09-11) che basta per tutte e tre: ognuna delle tre Action legge sempre con
			# float(...get(key, 0.0)), quindi tollera sia un float che un intero tornato dal parsing
			# JSON (che non distingue int/float, ogni numero torna come float), nessun cast/
			# retrocompatibilità aggiuntiva necessaria qui.
			building.construction_progress = building_data.get("construction_progress", {})
			# production_progress (2026-09-23, richiesta utente — ProduceAction): stesso .get(key, {}) di
			# construction_progress sopra, vuoto per i save precedenti al campo. Un record per ricetta dal
			# 2026-09-24: ProductionService.normalize_progress converte il vecchio record singolo
			# ({"resource_name", "labor_accumulated"}) senza perdere il progresso.
			# Ordini separati (2026-10-04): i formati vecchi diventano produzioni sospese (ProductionService.load_production_state).
			ProductionService.load_production_state(
				building, building_data.get("production_progress", {}) as Dictionary,
				building_data.get("production_suspended", {}) as Dictionary, int(building_data.get("production_order_counter", 0))
			)
			# Attrezzeria (2026-10-04): vuota per i save precedenti.
			building.toolkit = BuildingToolkitService.load_toolkit(building_data.get("toolkit", {}) as Dictionary)
			# Tettoia dell'acqua dei salvataggi vecchi (2026-11-16, acqua come risorsa): acqua dalle giare alla voce "water".
			WaterJarService.convert_legacy_jars(building)
			# production_output (2026-09-23, buffer di uscita): int() per voce, JSON rende ogni numero float.
			var production_output: Dictionary = {}
			var raw_production_output: Dictionary = building_data.get("production_output", {})
			for output_name in raw_production_output.keys():
				production_output[String(output_name)] = int(raw_production_output[output_name])
			building.production_output = production_output
			# Casse di spedizione (2026-12-13, ShippingCrateService): vuote per i salvataggi precedenti.
			building.shipping_crates = ShippingCrateService.load_crates(building_data.get("shipping_crates", {}) as Dictionary)
			# Materiali della riparazione (2026-10-10): int() per voce come production_output; vuoto per i salvataggi
			# precedenti.
			var repair_materials: Dictionary = {}
			var raw_repair_materials: Dictionary = building_data.get("repair_materials", {})
			for material_name in raw_repair_materials.keys():
				var material_quantity: int = int(raw_repair_materials[material_name])
				if material_quantity > 0:
					repair_materials[String(material_name)] = material_quantity
			building.repair_materials = repair_materials
			# Piano dei materiali della riparazione (2026-10-10) — {} per i salvataggi precedenti.
			var raw_repair_plan: Variant = building_data.get("repair_plan", {})
			building.repair_plan = (raw_repair_plan as Dictionary).duplicate(true) if raw_repair_plan is Dictionary else {}
			# enabled_categories (2026-09-09, richiesta utente) — .get(key, []) per compatibilità
			# con save precedenti l'introduzione del campo, stesso principio già usato per ogni
			# altro campo opzionale in questo file. int() esplicito per voce (non un .assign()
			# diretto): JSON non distingue int/float, ogni numero torna dal parsing come float
			# (stesso motivo per cui tree_claimed_lots sopra fa int(pos_data["x"]) invece di un
			# cast di massa) — un float lasciato dentro un Array[SecondaryResourceTypes.Category]
			# (Array tipizzato int-backed) sarebbe un dato incoerente rispetto a come questo stesso
			# campo viene scritto altrove (sempre veri int).
			var enabled_categories: Array[SecondaryResourceTypes.Category] = []
			for category_value in building_data.get("enabled_categories", []):
				enabled_categories.append(int(category_value))
			# Granaglie (2026-11-15): i semi erano Materiali grezzi; chi li accettava accetta anche le Granaglie. Solo nei
			# salvataggi di prima delle Granaglie (senza grain_category_known): dopo, una spunta tolta resta tolta.
			if not bool(building_data.get("grain_category_known", false)) \
					and enabled_categories.has(SecondaryResourceTypes.Category.RAW_MATERIAL) \
					and not enabled_categories.has(SecondaryResourceTypes.Category.GRAIN):
				enabled_categories.append(SecondaryResourceTypes.Category.GRAIN)
			building.enabled_categories = enabled_categories
			# restricts_categories (2026-09-28): assente nei salvataggi precedenti — lì "vuoto" voleva dire "nessuna
			# restrizione", quindi il filtro è attivo solo se l'elenco non è vuoto (stesso comportamento di prima).
			building.restricts_categories = bool(building_data.get("restricts_categories", not enabled_categories.is_empty()))
			building.rotation = int(building_data.get("rotation", GameTypes.Direction.SOUTH))
			# is_awaiting_material (2026-09-14, richiesta utente) — .get(key, false) per compatibilità
			# con save precedenti l'introduzione del campo, stesso principio di enabled_categories
			# sopra: un cantiere di un save vecchio riparte semplicemente "non in attesa" (il prossimo
			# controllo giornaliero/attivazione di SetupSiteAction lo ricalcola comunque da zero se
			# necessario, vedi Building.gd).
			building.is_awaiting_material = bool(building_data.get("is_awaiting_material", false))
			# Riscaldamento (2026-10-22): assente nei save precedenti.
			# Salvataggi di prima del 2026-11-07: il vecchio debito diventa un anticipo negativo, saldato al primo consumo.
			building.heating_fuel_credit = float(building_data.get("heating_fuel_credit", -float(building_data.get("heating_fuel_due", 0.0))))
			building.heated_today = bool(building_data.get("heated_today", false))
			# Incendio (2026-11-28): assente nei save precedenti.
			building.fire_level = float(building_data.get("fire_level", 0.0))
			building.fire_max_level = float(building_data.get("fire_max_level", 0.0))
			building.fire_discovered = bool(building_data.get("fire_discovered", false))
			building.fire_injured = int(building_data.get("fire_injured", 0))
			building.fire_scorch = float(building_data.get("fire_scorch", 0.0))
			# Zuppa di casa (2026-11-07): assente nei save precedenti. Le chiavi JSON tornano stringhe: id interi.
			# Salvataggi con il vecchio giorno di cottura (solo prove del 2026-11-07): pentola ripartita piena.
			building.soup_freshness = float(building_data.get("soup_freshness", 1.0 if int(building_data.get("soup_cooked_day", -1)) >= 0 else 0.0))
			building.soup_portions_total = int(building_data.get("soup_portions_total", 0))
			building.soup_shares = {}
			var saved_shares: Variant = building_data.get("soup_shares", {})
			if saved_shares is Dictionary:
				for resident_key in (saved_shares as Dictionary).keys():
					building.soup_shares[int(resident_key)] = float((saved_shares as Dictionary)[resident_key])
			world.buildings.append(building)

	var max_loaded_building_id := 0
	for building in world.buildings:
		max_loaded_building_id = max(max_loaded_building_id, building.id)
	world.next_building_id = max_loaded_building_id + 1

	# Fog of war (vedi GameSaveService per il formato) — .get(key, []) per compatibilità con save
	# precedenti l'introduzione di questa sezione: un dizionario vuoto è lo stesso comportamento
	# di sempre (GameScene riparte con fog vuota per ogni macrocella, come faceva sempre prima di
	# questa feature).
	var fog_of_war_memories: Dictionary = {}
	for cell_fog_data in data.get("fog_of_war", []):
		var coords := Vector2i(int(cell_fog_data["macro_x"]), int(cell_fog_data["macro_y"]))
		var memory := FogOfWarMemory.new()
		for entry in cell_fog_data.get("last_seen", []):
			var pos := Vector2i(int(entry["x"]), int(entry["y"]))
			memory.last_seen_by_position[pos] = int(entry["day"])
		fog_of_war_memories[coords] = memory

	# Popolo umano del player (vedi GameSaveService per il formato) — assente (nessuna chiave
	# "human") per un salvataggio precedente questa feature o mai passato da una partita con
	# popolo seminato: in quel caso i tre campi restano ai default di LoadedGame (null/null/[]) e
	# GameScene prende il ramo "semina fresco", esattamente come farebbe senza alcuna sezione
	# "human" scritta. human_rules_ref (Folk) NON è valorizzato qui — path fisso di competenza di
	# GameScene (stesso motivo per cui HumanSeedingService non lo carica da sé, vedi lì: "un domani
	# con piu' Folk questo path fisso andra' sostituito da una vera risoluzione per Folk", non
	# ancora il caso), il chiamante lo assegna dopo aver ricevuto questo Folk esattamente come fa
	# già per un Folk appena seminato.
	var human_folk: Folk = null
	var human_individuals: Array[HumanIndividual] = []
	if data.has("human"):
		var human_data: Dictionary = data["human"]
		human_folk = Folk.new()
		human_folk.id = int(human_data["folk"]["id"])
		human_folk.name = String(human_data["folk"]["name"])
		# .get() con un default per ciascuno (2026-09-07, richiesta utente) — a differenza di
		# id/name sopra, questi campi sono più recenti dei salvataggi esistenti: compatibilità coi
		# save precedenti, stesso principio già usato altrove nel file per campi opzionali. Dictionary/
		# Array assegnati diretti (stesso trattamento di Building.stored_resources sopra), nessun
		# ciclo di conversione per-valore necessario.
		human_folk.thoughts_count = int(human_data["folk"].get("thoughts_count", 0))
		human_folk.active_idea_id = String(human_data["folk"].get("active_idea_id", ""))
		human_folk.thoughts_invested = human_data["folk"].get("thoughts_invested", {})
		var completed_ideas: Array = human_data["folk"].get("completed_ideas", [])
		human_folk.completed_ideas.assign(completed_ideas)
		# Prerequisiti aggiunti dopo (2026-10-27, Conoscenza delle stelle prima di Organizzazione tribale): un'idea completata
		# rende completati anche i prerequisiti che il salvataggio non aveva, risalendo l'albero.
		var pending_ideas: Array = human_folk.completed_ideas.duplicate()
		while not pending_ideas.is_empty():
			var completed_idea := IdeaCalculator.get_idea(String(pending_ideas.pop_back()))
			if completed_idea == null:
				continue
			for prerequisite_id in completed_idea.prerequisites:
				if not human_folk.completed_ideas.has(prerequisite_id) and IdeaCalculator.get_idea(prerequisite_id) != null:
					human_folk.completed_ideas.append(prerequisite_id)
					pending_ideas.append(prerequisite_id)
		# Default {} per i salvataggi precedenti al decadimento dei pensieri (IdeaDecayService inizializza
		# da sé le scadenze mancanti). JSON legge i numeri come float: convertiti a int per-valore.
		# Regali in attesa dei prerequisiti (2026-11-13): vuoto per i salvataggi precedenti.
		human_folk.earned_idea_grants.clear()
		var raw_grants: Variant = human_data["folk"].get("earned_idea_grants", {})
		if raw_grants is Dictionary:
			for grant_idea_id in raw_grants.keys():
				human_folk.earned_idea_grants[String(grant_idea_id)] = String(raw_grants[grant_idea_id])
		var decay_due_day: Dictionary = human_data["folk"].get("idea_decay_due_day", {})
		for decay_idea_id in decay_due_day:
			human_folk.idea_decay_due_day[String(decay_idea_id)] = int(decay_due_day[decay_idea_id])

		# Villaggi del Folk (2026-10-12): default vuoto, i save precedenti avevano un "group" che viene ignorato.
		human_folk.next_village_id = int(human_data["folk"].get("next_village_id", 1))
		for village_data in human_data["folk"].get("villages", []):
			var village := Village.new()
			village.id = int(village_data["id"])
			village.folk_ref = human_folk
			village.name = String(village_data.get("name", ""))
			village.center_building_id = int(village_data.get("center_building_id", -1))
			# Valori assoluti R/C/P (2026-10-12): chiavi riportate a int, {} per i salvataggi precedenti.
			var influence_values: Dictionary = village_data.get("influence_values", {})
			for influence_key in influence_values:
				village.influence_values[int(influence_key)] = float(influence_values[influence_key])
			# Coesione (2026-10-14): 50 per i salvataggi precedenti.
			village.cohesion = float(village_data.get("cohesion", VillageCohesionService.INITIAL_COHESION))
			# Esperienza militare (2026-12-05): 0 per i salvataggi precedenti.
			village.military_experience = float(village_data.get("military_experience", 0.0))
			# Capo del villaggio (2026-12-08): nessun capo per i salvataggi precedenti.
			village.chief_individual_id = int(village_data.get("chief_individual_id", -1))
			# Candidati dell'elezione in attesa (2026-12-09): nessuno per i salvataggi precedenti.
			for raw_id in village_data.get("chief_candidate_ids", []):
				village.chief_candidate_ids.append(int(raw_id))
			# Capo precedente (2026-12-09): nessuno per i salvataggi precedenti.
			village.previous_chief_individual_id = int(village_data.get("previous_chief_individual_id", -1))
			# Tradizioni fissate (2026-12-10): nessuna per i salvataggi precedenti; il giorno torna intero.
			# Calendario del capo (2026-12-12): default per i salvataggi precedenti.
			village.council_frequency_days = int(village_data.get("council_frequency_days", 91))
			village.council_leader = int(village_data.get("council_leader", -2))
			village.assembly_leader = int(village_data.get("assembly_leader", -1))
			village.council_last_call_day = int(village_data.get("council_last_call_day", -1))
			village.council_waiting_since = float(village_data.get("council_waiting_since", -1.0))
			village.assembly_last_year = int(village_data.get("assembly_last_year", -1))
			village.assembly_waiting_since = float(village_data.get("assembly_waiting_since", -1.0))
			# Convoca adesso (2026-12-13): nessuna proposta per i salvataggi precedenti.
			village.convoked_proposal = _dictionary_or_empty(village_data.get("convoked_proposal", {}))
			village.convoked_last_day = int(village_data.get("convoked_last_day", -1))
			# Raduno degli abitanti armati (2026-12-13): id tornati interi (JSON li rilegge come float).
			village.rally = _dictionary_or_empty(village_data.get("rally", {}))
			if village.rally.has(RallyService.IDS):
				var rally_ids: Array = []
				for raw_id in village.rally[RallyService.IDS]:
					rally_ids.append(int(raw_id))
				village.rally[RallyService.IDS] = rally_ids
			village.judgment_counters = _dictionary_or_empty(village_data.get("judgment_counters", {}))
			village.judgment_closed = _dictionary_or_empty(village_data.get("judgment_closed", {}))
			village.revolt_warned = bool(village_data.get("revolt_warned", false))
			village.revolt_pending = bool(village_data.get("revolt_pending", false))
			village.chief_hut_lost_day = int(village_data.get("chief_hut_lost_day", -1))
			village.chief_hut_reminded = bool(village_data.get("chief_hut_reminded", false))
			village.chief_election_present_ids.clear()
			for raw_id in village_data.get("chief_election_present_ids", []):
				village.chief_election_present_ids.append(int(raw_id))
			village.chief_procession = _dictionary_or_empty(village_data.get("chief_procession", {}))
			village.cohesion_warning_level = int(village_data.get("cohesion_warning_level", 0))
			var raw_traditions: Dictionary = village_data.get("traditions", {})
			for tradition_id in raw_traditions.keys():
				var entry: Dictionary = raw_traditions[tradition_id]
				village.traditions[String(tradition_id)] = {
					"option": String(entry.get("option", "")), "day": int(entry.get("day", -1)),
					"changed_day": int(entry.get("changed_day", entry.get("day", -1))),
				}
			human_folk.villages.append(village)

		for individual_data in human_data["individuals"]:
			var individual := HumanIndividual.new()
			individual.id = int(individual_data["id"])
			individual.sex = int(individual_data["sex"])
			individual.birth_year_virtual = int(individual_data["birth_year_virtual"])
			# Compleanno vero (2026-11-09): 0 per i salvataggi precedenti (compleanno a capodanno, come prima).
			individual.birth_day = int(individual_data.get("birth_day", 0))
			individual.mother_id = int(individual_data["mother_id"])
			individual.father_id = int(individual_data["father_id"])
			individual.partner_id = int(individual_data["partner_id"])
			# Campo base Rest Task esplicita (2026-09-12, richiesta utente) — .get() con default -1,
			# stesso trattamento di scheduled_death_day/is_pregnant sopra: compatibilità coi save
			# precedenti a questo campo.
			individual.house_id = int(individual_data.get("house_id", -1))
			individual.name = String(individual_data["name"])
			individual.position = Vector2(float(individual_data["position_x"]), float(individual_data["position_y"]))
			individual.home_macro_coords = Vector2i(
				int(individual_data["home_macro_x"]), int(individual_data["home_macro_y"])
			)
			individual.hair_color = int(individual_data["hair_color"])
			individual.clothing_color = int(individual_data["clothing_color"])
			# Carnagione (2026-09-06) — accesso diretto, stesso trattamento di hair_color/
			# clothing_color sopra, nessuna retrocompatibilità richiesta.
			individual.skin_color = int(individual_data["skin_color"])
			individual.facing_direction = Vector2(
				float(individual_data["facing_direction_x"]), float(individual_data["facing_direction_y"])
			)
			# Step 4 piano mortalità (2026-09-05) — .get() con default -1 (a differenza dei campi
			# sopra, qui serve compatibilità coi save precedenti a questo campo, mai confermata
			# come non necessaria).
			individual.scheduled_death_day = int(individual_data.get("scheduled_death_day", -1))
			# Step 9 piano mortalità (2026-09-05) — accesso diretto, non .get(): nessuna
			# retrocompatibilità richiesta (confermato con l'utente), stesso trattamento di
			# hair_color/clothing_color/facing_direction sopra.
			individual.scheduled_death_cause = int(individual_data["scheduled_death_cause"])
			# Step 3 piano riproduzione (2026-09-06) — .get() con default false, stesso trattamento
			# di scheduled_death_day sopra: compatibilità coi save precedenti a questo campo.
			individual.is_pregnant = bool(individual_data.get("is_pregnant", false))
			# Step 2 piano riproduzione (2026-09-06) — accesso diretto, stesso trattamento di
			# scheduled_death_cause sopra: nessuna retrocompatibilità richiesta.
			individual.pending_child_hair_color = int(individual_data["pending_child_hair_color"])
			individual.pending_child_skin_color = int(individual_data["pending_child_skin_color"])
			individual.pending_child_father_id = int(individual_data["pending_child_father_id"])
			# Concepimento e parto sparsi (2026-11-09): -1 per i salvataggi precedenti (GameTimeService assegna il parto alle
			# incinte senza giorno).
			individual.scheduled_conception_day = int(individual_data.get("scheduled_conception_day", -1))
			individual.scheduled_birth_day = int(individual_data.get("scheduled_birth_day", -1))
			# Piano "trasporto neonati" (2026-09-06) — accesso diretto, nessuna retrocompatibilità
			# richiesta, stesso trattamento dei campi pending_child_* sopra.
			individual.dependent_child_id = int(individual_data["dependent_child_id"])
			individual.folk_ref = human_folk
			individual.village_ref = human_folk.find_village(int(individual_data.get("village_id", -1)))
			# Stamina (2026-09-08, richiesta utente) — .get() con i vecchi fallback di classe come
			# default (FALLBACK_MAX_STAMINA per entrambi, stesso valore usato da _init/
			# HumanStaminaIndividualService quando la catena Rules non è risolvibile): un save
			# precedente a questo campo non aveva alcuno stato reale da perdere (nessun consumo
			# esisteva ancora), quindi il fallback resta un valore onesto anche qui.
			individual.current_stamina = float(individual_data.get("current_stamina", HumanIndividual.FALLBACK_MAX_STAMINA))
			individual.max_stamina = float(individual_data.get("max_stamina", HumanIndividual.FALLBACK_MAX_STAMINA))
			# 5 nuovi parametri vitali (2026-09-13, richiesta utente) — .get() con FALLBACK_MAX_VITAL
			# come default (stesso valore usato da _init/HumanVitalsIndividualService quando la
			# catena Rules non è risolvibile), stesso trattamento di current_stamina/max_stamina
			# sopra: un save precedente a questi campi non aveva alcuno stato reale da perdere
			# (nessun consumo esisteva ancora), quindi il fallback resta un valore onesto anche qui.
			# Saccoccia del cibo (2026-09-19): se ENTRAMBE le chiavi del contenuto ci sono le si usa
			# cosi' come sono; se ne manca una (salvataggi precedenti) l'individuo mantiene il riempimento
			# di frutta dell'_init e food_pouch_resolved resta false: HumanCarryCapacityIndividualService lo
			# rifa' con la capacita' vera all'ingresso in scena (la capacita' non e' persistita e qui non e'
			# ancora nota). Le vecchie chiavi hunger sono ignorate.
			if individual_data.has("food_space_used") and individual_data.has("food_calories_held"):
				individual.food_space_used = float(individual_data["food_space_used"])
				individual.food_calories_held = float(individual_data["food_calories_held"])
				individual.food_pouch_resolved = true
			# Riserva corporea (2026-09-19): se la chiave manca (salvataggi precedenti) l'individuo resta al
			# pieno dell'_init e body_calories_resolved a false: HumanCarryCapacityIndividualService lo riporta
			# al pieno vero all'ingresso in scena.
			if individual_data.has("body_calories"):
				individual.body_calories = float(individual_data["body_calories"])
				individual.body_calories_resolved = true
			individual.body_reserve_in_use = bool(individual_data.get("body_reserve_in_use", false))
			individual.starvation_days = int(individual_data.get("starvation_days", 0))
			individual.judgment_counters = _dictionary_or_empty(individual_data.get("judgment_counters", {}))
			individual.judgment_closed = _dictionary_or_empty(individual_data.get("judgment_closed", {}))
			individual.last_judgment = _dictionary_or_empty(individual_data.get("last_judgment", {}))
			individual.dehydration_elapsed = float(individual_data.get("dehydration_elapsed", individual_data.get("dehydration_days", 0.0)))
			individual.waterskin_water = float(individual_data.get("waterskin_water", 0.0))
			individual.thirst_zero_alerted = bool(individual_data.get("thirst_zero_alerted", false))
			individual.current_thirst = float(individual_data.get("current_thirst", HumanIndividual.FALLBACK_MAX_VITAL))
			individual.max_thirst = float(individual_data.get("max_thirst", HumanIndividual.FALLBACK_MAX_VITAL))
			individual.current_health = float(individual_data.get("current_health", HumanIndividual.FALLBACK_MAX_VITAL))
			individual.max_health = float(individual_data.get("max_health", HumanIndividual.FALLBACK_MAX_VITAL))
			# Condizioni di salute (2026-10-25); i salvataggi del 2026-10-24 avevano una sola malattia (illness_id).
			individual.health_conditions.clear()
			for entry in individual_data.get("health_conditions", []):
				if entry is Dictionary and String(entry.get("id", "")) != "":
					individual.health_conditions.append({
						"id": String(entry["id"]), "days": int(entry.get("days", 0)),
						"phase": String(entry.get("phase", HealthConditionService.PHASE_ACUTE)),
						# Rimedio preso oggi (2026-10-25): assente nei salvataggi precedenti.
						HealthConditionService.KEY_REMEDY: String(entry.get(HealthConditionService.KEY_REMEDY, "")),
					})
			# Postumi permanenti (2026-10-26), assenti nei salvataggi precedenti.
			individual.permanent_max_health_loss = float(individual_data.get("permanent_max_health_loss", 0.0))
			# Ferite gravi (2026-12-07), assenti nei salvataggi precedenti.
			individual.critical_wound_since = float(individual_data.get("critical_wound_since", -1.0))
			# Contagio (2026-10-25): incubazioni e immunità, assenti nei salvataggi precedenti.
			individual.incubating_conditions.clear()
			for entry in individual_data.get("incubating_conditions", []):
				if entry is Dictionary and String(entry.get("id", "")) != "":
					individual.incubating_conditions.append({
						"id": String(entry["id"]), "days": int(entry.get("days", 0)),
						ContagionService.KEY_SOURCE_ID: int(entry.get(ContagionService.KEY_SOURCE_ID, -1)),
					})
			individual.immunities.clear()
			var immunities_data: Dictionary = individual_data.get("immunities", {})
			for condition_id in immunities_data:
				individual.immunities[String(condition_id)] = int(immunities_data[condition_id])
			var old_illness_id := String(individual_data.get("illness_id", ""))
			if old_illness_id != "" and individual.health_conditions.is_empty():
				individual.health_conditions.append({
					"id": old_illness_id, "days": int(individual_data.get("illness_days_remaining", 0)),
					"phase": HealthConditionService.PHASE_ACUTE,
				})
			individual.current_happiness = float(individual_data.get("current_happiness", HumanIndividual.FALLBACK_MAX_VITAL))
			individual.max_happiness = float(individual_data.get("max_happiness", HumanIndividual.FALLBACK_MAX_VITAL))
			individual.current_loyalty = float(individual_data.get("current_loyalty", HumanIndividual.FALLBACK_MAX_VITAL))
			individual.arrived_day = int(individual_data.get("arrived_day", -1))
			individual.max_loyalty = float(individual_data.get("max_loyalty", HumanIndividual.FALLBACK_MAX_VITAL))
			# Faith (2026-10-02): salvataggi più vecchi senza il campo -> 0, come alla nascita.
			individual.current_faith = float(individual_data.get("current_faith", 0.0))
			individual.max_faith = float(individual_data.get("max_faith", HumanIndividual.FALLBACK_MAX_VITAL))
			# 6 nuove skill (2026-09-13, richiesta utente) — .get() con default 0.0: un save precedente
			# a questi campi non può avere mai avuto una skill diversa da 0.0 (nessuna crescita esiste
			# ancora), quindi il default è sempre corretto, non solo un ripiego onesto (stesso
			# trattamento di carried_resources sotto).
			individual.skill_leadership = float(individual_data.get("skill_leadership", 0.0))
			individual.skill_builder = float(individual_data.get("skill_builder", 0.0))
			individual.skill_management = float(individual_data.get("skill_management", 0.0))
			individual.skill_transporter = float(individual_data.get("skill_transporter", 0.0))
			individual.skill_gathering = float(individual_data.get("skill_gathering", 0.0))
			individual.skill_cognition = float(individual_data.get("skill_cognition", 0.0))
			individual.skill_hunting = float(individual_data.get("skill_hunting", 0.0))
			# skill_crafting (2026-09-24): 0.0 per i save precedenti alla skill.
			individual.skill_crafting = float(individual_data.get("skill_crafting", 0.0))
			# skill_ritual (2026-10-02): 0.0 per i save precedenti alla skill.
			individual.skill_ritual = float(individual_data.get("skill_ritual", 0.0))
			# skill_social (2026-10-13): 0.0 per i save precedenti alla skill.
			individual.skill_social = float(individual_data.get("skill_social", 0.0))
			# skill_medicine (2026-10-25): 0.0 per i save precedenti alla skill.
			individual.skill_medicine = float(individual_data.get("skill_medicine", 0.0))
			# skill_fishing (2026-10-31): 0.0 per i save precedenti alla skill.
			individual.skill_fishing = float(individual_data.get("skill_fishing", 0.0))
			# skill_farming (2026-11-15): 0.0 per i save precedenti alla skill.
			individual.skill_farming = float(individual_data.get("skill_farming", 0.0))
			# skill_husbandry (2026-11-16): 0.0 per i save precedenti alla skill.
			individual.skill_husbandry = float(individual_data.get("skill_husbandry", 0.0))
			# skill_military (2026-12-04): 0.0 per i save precedenti alla skill.
			individual.skill_military = float(individual_data.get("skill_military", 0.0))
			# Capacità di trasporto (2026-09-08, richiesta utente) — .get() con default "non sta
			# trasportando nulla": un save precedente a questo campo non può avere mai avuto un
			# individuo in trasporto (nessun PickUp esiste ancora), quindi il default è sempre
			# corretto, non solo un ripiego.
			# Zaino multi-risorsa (2026-09-20, richiesta utente): "carried_resources" = nome ->
			# {"quantity", "decay_fraction"}. Un salvataggio precedente porta invece i tre vecchi campi
			# carried_resource_name/carried_quantity/carried_decay_fraction (decay 2026-09-09, .get() con
			# default 0.0): se "carried_resources" manca e il vecchio nome non è vuoto con quantità > 0, si
			# converte in UNA voce del dizionario. Le entry con quantity <= 0 vengono scartate (invariante
			# del modello: mai una entry vuota).
			# Corpo in spalla (2026-10-04, cumulo sepolcrale passo 2): -1 per i save precedenti.
			individual.carried_body_id = int(individual_data.get("carried_body_id", -1))
			individual.carried_resources = {}
			if individual_data.has("carried_resources"):
				var saved_carried: Dictionary = individual_data["carried_resources"]
				for saved_resource_name in saved_carried.keys():
					var saved_entry: Dictionary = saved_carried[saved_resource_name]
					var saved_quantity: int = int(saved_entry.get("quantity", 0))
					if saved_quantity <= 0:
						continue
					var carried_entry: Dictionary = {
						"quantity": saved_quantity,
						"decay_fraction": float(saved_entry.get("decay_fraction", 0.0)),
					}
					# Istanze usate di un attrezzo (2026-09-26, step 2): stessa lettura del magazzino
					# (_parse_used_instances), assenti nei save precedenti = tutti pezzi nuovi.
					ToolInstance.set_used_instances(
						carried_entry, _parse_used_instances(String(saved_resource_name), saved_entry, saved_quantity)
					)
					individual.carried_resources[String(saved_resource_name)] = carried_entry
			else:
				var legacy_resource_name := String(individual_data.get("carried_resource_name", ""))
				var legacy_quantity := int(individual_data.get("carried_quantity", 0))
				if legacy_resource_name != "" and legacy_quantity > 0:
					individual.carried_resources[legacy_resource_name] = {
						"quantity": legacy_quantity,
						"decay_fraction": float(individual_data.get("carried_decay_fraction", 0.0)),
					}
			# Cintura degli attrezzi (2026-09-25, richiesta utente): .get() con [] per i save precedenti
			# (cintura vuota). Il numero di posti viene poi riallineato a HumanRules.tool_slot_count da
			# HumanIndividual._ensure_tool_slots alla prima lettura.
			individual.equipped_tools.clear()
			for saved_tool in individual_data.get("equipped_tools", []):
				individual.equipped_tools.append(String(saved_tool) if saved_tool != null else "")
			# Attrezzi in prestito (2026-10-11): salvataggi precedenti = nessuno; id degli edifici di nuovo interi.
			individual.borrowed_tools.clear()
			for raw_borrowed in individual_data.get("borrowed_tools", []):
				if raw_borrowed is Dictionary:
					individual.borrowed_tools.append({
						"tool_name": String(raw_borrowed.get("tool_name", "")), "building_id": int(raw_borrowed.get("building_id", -1)),
					})
			# Usi residui per slot (2026-09-26, attrezzi come istanze): parallelo a equipped_tools. Save
			# precedenti (chiave assente) o valore mancante/non valido per uno slot pieno = usi pieni;
			# slot vuoto = 0. Stessa regola di HumanIndividual._ensure_tool_slots.
			var saved_tool_uses: Array = individual_data.get("equipped_tool_uses", [])
			individual.equipped_tool_uses.clear()
			for slot_index in range(individual.equipped_tools.size()):
				var slot_tool: String = individual.equipped_tools[slot_index]
				var slot_uses: int = 0
				if slot_tool != "":
					slot_uses = int(saved_tool_uses[slot_index]) if slot_index < saved_tool_uses.size() else 0
					if slot_uses <= 0:
						slot_uses = ToolInstance.get_max_uses(slot_tool)
				individual.equipped_tool_uses.append(slot_uses)
			# Slot del vestiario (2026-10-11): salvataggi precedenti = nessun capo. Un capo non più valido per il suo slot
			# (risorsa sparita o di altro tipo) viene scartato; un'istanza mancante o consumata riparte da capo nuovo.
			var saved_apparel: Array = individual_data.get("equipped_apparel", [])
			var saved_apparel_instances: Array = individual_data.get("equipped_apparel_instances", [])
			individual.equipped_apparel.clear()
			individual.equipped_apparel_instances.clear()
			for slot_index in range(HumanIndividual.ApparelSlot.size()):
				var apparel_name: String = String(saved_apparel[slot_index]) if slot_index < saved_apparel.size() and saved_apparel[slot_index] != null else ""
				if apparel_name != "" and not HumanIndividual.can_wear_in_slot(apparel_name, slot_index):
					apparel_name = ""
				var apparel_instance: Dictionary = {}
				if apparel_name != "":
					var raw_instance = saved_apparel_instances[slot_index] if slot_index < saved_apparel_instances.size() else null
					apparel_instance = ToolInstance.normalized(raw_instance) if raw_instance is Dictionary and ToolInstance.is_usable(raw_instance) \
						else ToolInstance.create(ToolInstance.get_max_uses(apparel_name))
				individual.equipped_apparel.append(apparel_name)
				individual.equipped_apparel_instances.append(apparel_instance)
			# Mezzo da traino (2026-10-23, travois): save precedenti = nessuno; istanza non valida = usi pieni.
			var towed_name: String = String(individual_data.get("towed_resource", ""))
			if towed_name != "" and HumanIndividual.is_towing_resource(towed_name):
				var raw_towed = individual_data.get("towed_instance", {})
				individual.towed_resource = towed_name
				individual.towed_instance = ToolInstance.normalized(raw_towed) if raw_towed is Dictionary and ToolInstance.is_usable(raw_towed) \
					else ToolInstance.create(ToolInstance.get_max_uses(towed_name))
			# Task/Action in corso (2026-09-08, richiesta utente) — "current_task" assente (save
			# precedente a questo campo) o esplicitamente null (individuo a Rest implicito al
			# momento del salvataggio) lasciano individual.current_task al default null, nessuna
			# Task ricostruita. Quando presente, TaskPersistenceService.deserialize_task ricostruisce
			# l'intera sequenza di step; activate() sullo step corrente RIPRISTINA gli effetti
			# collaterali che un Task vivo avrebbe già applicato (es. WalkAction.activate scrive
			# individual.target_position/is_moving, MAI persistiti a parte — si ricavano SOLO da
			# qui) — senza, un individuo a metà camminata ricomparirebbe fermo, con una Task "Walk"
			# assegnata ma nessun movimento visibile finché non arriva un nuovo comando.
			# macro_state della cella HOME dell'individuo (2026-09-09, richiesta utente, persistenza
			# PickUpAction) — risolto QUI, incondizionatamente (spostato fuori dal ramo current_task
			# 2026-09-13: serve anche alla deserializzazione di task_queue sotto, stesso identico
			# bisogno) perché deserialize_task non può raggiungere World da sé (JSON non trasporta
			# riferimenti a oggetti vivi, vedi TaskPersistenceService per il perché). null se
			# home_macro_coords non è (ancora) valido — get_cell_state_at valida le coordinate da sé,
			# PickUpAction tratta un macro_state null in modo difensivo. `world` passato anche per
			# intero (2026-09-09, persistenza UnloadAction ramo fisico) — world.buildings è già
			# popolato a questo punto (caricato prima degli individui, vedi sopra), TaskPersistenceService.
			# _find_building_by_id lo scansiona per risolvere target_building_id.
			var task_macro_state: MacroCellState = world.get_cell_state_at(
				individual.home_macro_coords.x, individual.home_macro_coords.y
			)
			var current_task_data: Variant = individual_data.get("current_task")
			if current_task_data is Dictionary:
				# null (2026-09-21): task scartata perché il suo edificio target non esiste più — nessuna
				# current_task, l'individuo verrà trattato come libero da GameScene._ready.
				individual.current_task = TaskPersistenceService.deserialize_task(current_task_data, task_macro_state, world)
				# TaskDebugRegistry (2026-09-12, richiesta utente — tab di debug 🐞) — questo percorso
				# scrive current_task DIRETTAMENTE (non passa da HumanIndividual.assign_task, l'unico
				# altro punto che registra — vedi TaskDebugRegistry.gd), quindi va registrato qui a
				# parte perché una Task in corso al momento del salvataggio compaia comunque nella tab
				# dopo un reload, invece di restare invisibile finché non viene chiusa.
				if individual.current_task != null:
					TaskDebugRegistry.on_task_assigned(individual, individual.current_task)
					if not individual.current_task.is_finished():
						individual.current_task.get_current_action().activate(individual, individual.current_task.context)
			# Coda personale di Task sospese (2026-09-13, richiesta utente) — "task_queue" assente
			# (save precedente a questo campo) o vuoto lasciano individual.task_queue al default []
			# (.get() con default [], stesso principio di ogni campo opzionale in questo file).
			# STESSO meccanismo di current_task sopra (TaskPersistenceService.deserialize_task,
			# stesso macro_state/world), ma NESSUN activate()/TaskDebugRegistry qui: queste Task
			# sono SOSPESE, non in esecuzione — activate() riapplicherebbe erroneamente gli effetti
			# collaterali (es. WalkAction.activate scrive is_moving/target_position) di uno step che
			# non deve muovere l'individuo finché non viene ripresa da TaskQueueService.
			# pop_suspended_task (logica di ripresa non ancora scritta, arriverà insieme al vero
			# trigger di interrupt).
			var raw_task_queue: Array = individual_data.get("task_queue", [])
			for queued_task_data in raw_task_queue:
				if queued_task_data is Dictionary:
					var queued_task := TaskPersistenceService.deserialize_task(queued_task_data, task_macro_state, world)
					# null = task scartata (edificio target inesistente), non messa in coda.
					if queued_task != null:
						individual.task_queue.append(queued_task)
			human_individuals.append(individual)

	var loaded_game := LoadedGame.new()
	loaded_game.world = world
	loaded_game.game_data = game_data
	loaded_game.fog_of_war_memories = fog_of_war_memories
	loaded_game.human_folk = human_folk
	loaded_game.human_individuals = human_individuals
	print("Game loaded from JSON: ", file_path)
	return loaded_game


# JSON.parse_string ritorna un Array untyped (Variant per elemento) — serve una conversione
# esplicita elemento per elemento verso Array[float], nessun costruttore diretto usato altrove nel
# progetto per farlo da un save JSON (vedi GameData.era_effective_age_band_durations_male/female,
# unico consumatore oggi).
func _float_array_from_json(raw: Array) -> Array[float]:
	var result: Array[float] = []
	for value in raw:
		result.append(float(value))
	return result


func _dictionary_array_from_json(raw: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for value in raw:
		result.append(value as Dictionary)
	return result


# Controparte di GameSaveService (population_snapshots) — JSON.parse_string ritorna SEMPRE
# Dictionary con chiavi String (JSON non supporta chiavi non-stringa, vedi GameData.
# population_snapshots per il perché va riconvertito esplicitamente), qui riportate a int così
# come sono scritte a runtime (GameTimeService._on_year_rolled_over le usa come year: int).
func _population_snapshots_from_json(raw: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for year_key in raw.keys():
		result[int(year_key)] = int(raw[year_key])
	return result


# Media dei parametri (2026-10-25): parametro (String) -> {anno -> valore}, anni riportati a int, valori float.
func _vital_snapshots_from_json(raw: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for parameter in raw.keys():
		var by_year: Dictionary = {}
		for year_key in (raw[parameter] as Dictionary).keys():
			by_year[int(year_key)] = float(raw[parameter][year_key])
		result[String(parameter)] = by_year
	return result


# Stesso schema per villaggio: Village.id -> {chiave -> {anno -> valore}}.
func _village_vital_snapshots_from_json(raw: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for village_key in raw.keys():
		result[int(village_key)] = _vital_snapshots_from_json(raw[village_key])
	return result


# Valori R/C/P per villaggio (2026-10-12): Village.id -> tipo -> anno, chiavi riportate a int, valori float.
func _village_influence_snapshots_from_json(raw: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for village_key in raw.keys():
		var by_type: Dictionary = {}
		for type_key in (raw[village_key] as Dictionary).keys():
			var by_year: Dictionary = {}
			for year_key in (raw[village_key][type_key] as Dictionary).keys():
				by_year[int(year_key)] = float(raw[village_key][type_key][year_key])
			by_type[int(type_key)] = by_year
		result[int(village_key)] = by_type
	return result


# Coesione per villaggio (2026-10-14): Village.id -> {anno -> valore}, chiavi riportate a int, valori float.
func _village_cohesion_snapshots_from_json(raw: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for village_key in raw.keys():
		var by_year: Dictionary = {}
		for year_key in (raw[village_key] as Dictionary).keys():
			by_year[int(year_key)] = float(raw[village_key][year_key])
		result[int(village_key)] = by_year
	return result


# Serie per villaggio (2026-10-12): Village.id -> serie annuale, entrambi i livelli di chiavi riportati a int.
func _village_snapshots_from_json(raw: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for village_key in raw.keys():
		result[int(village_key)] = _population_snapshots_from_json(raw[village_key])
	return result


# Controparte di GameSaveService._expired_objects_to_json — ricostruisce position come Vector2
# vero (era appiattito in position_x/position_y solo per il salvataggio, vedi GameData.
# expired_objects per il perché).
func _expired_objects_from_json(raw: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for value in raw:
		var entry: Dictionary = value as Dictionary
		result.append({
			"object_type": int(entry["object_type"]),
			"individual_id": int(entry["individual_id"]),
			"position": Vector2(float(entry["position_x"]), float(entry["position_y"])),
			# Step 6 (2026-09-05) — necessario per il hit-test di selezione, stessa convenzione di
			# HumanIndividual.home_macro_coords poco sotto.
			"home_macro_coords": Vector2i(int(entry["home_macro_x"]), int(entry["home_macro_y"])),
			"appeared_at_year": int(entry["appeared_at_year"]),
			"appeared_at_day": int(entry["appeared_at_day"]),
			# Step 5 (2026-09-05) — Dictionary annidato passato COSÌ COM'È (vedi
			# GameSaveService._expired_objects_to_json): il contenuto è specifico del object_type,
			# questo livello generico non lo interpreta mai. .get(key, {}) perché è dato
			# type-specific/opzionale per costruzione (non tutti gli ExpiredObjectType futuri
			# potrebbero averne bisogno), oltre a coprire i save precedenti a questo campo.
			"type_specific_data": entry.get("type_specific_data", {}) as Dictionary,
			# Trasporto del corpo (2026-10-04, vedi GameSaveService._expired_objects_to_json): assenti nei save precedenti.
			"carried_by_id": int(entry.get("carried_by_id", -1)),
			"carried_since_absolute_day": int(entry.get("carried_since_absolute_day", 0)),
			"carried_days_total": int(entry.get("carried_days_total", 0)),
			"mound_id": int(entry.get("mound_id", -1)),
			"unburied_applied": bool(entry.get("unburied_applied", false)),
			"unburied_warned": bool(entry.get("unburied_warned", false)),
		})
	return result


# Controparte di Building.stored_resources (2026-09-09, richiesta utente, Step 3 decadimento) —
# RETROCOMPATIBILITÀ ESPLICITA col formato precedente (resource_name -> int diretto, PRIMA che
# esistesse decay_fraction): ogni voce viene ispezionata singolarmente, non un unico controllo sul
# Dictionary intero, perché in teoria un save potrebbe (non nella pratica attuale, dove stored_
# resources è comunque sempre vuoto, ma la funzione resta corretta a prescindere) mescolare voci
# vecchie e nuove se modificato a mano. Un valore che risponde a `is Dictionary` è già nel formato
# nuovo (letto con .get() per i due campi, comunque difensivo); qualunque altro tipo (il vecchio
# int, o un float — JSON non distingue i due) viene reinterpretato come "vecchio formato":
# {"quantity": quel numero, "decay_fraction": 0.0} — mai un breaking change per un save preesistente.
#
# "used_instances" (2026-09-26, richiesta utente — attrezzi come istanze, vedi BuildingStorageService):
# letta SOLO per le risorse di categoria TOOL (ToolInstance.is_tool_resource), ignorata per ogni altra.
# Save precedenti (chiave assente) = voce a pura quantità, tutti pezzi nuovi. Istanze non utilizzabili
# scartate (un attrezzo rotto non sta mai in magazzino) e lista limitata a quantity, così l'invariante
# used_instances.size() <= quantity regge anche con un file modificato a mano.
func _parse_stored_resources(raw: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for resource_name in raw.keys():
		var value = raw[resource_name]
		if value is Dictionary:
			var quantity: int = int(value.get("quantity", 0))
			var entry: Dictionary = {
				"quantity": quantity,
				"decay_fraction": float(value.get("decay_fraction", 0.0)),
			}
			ToolInstance.set_used_instances(entry, _parse_used_instances(String(resource_name), value, quantity))
			# Avanzamento automatico (2026-10-03, essiccazione passo 2): solo se salvato, assente nei salvataggi vecchi.
			if value.has(ProductionService.AUTO_PROGRESS_KEY):
				entry[ProductionService.AUTO_PROGRESS_KEY] = clampf(float(value[ProductionService.AUTO_PROGRESS_KEY]), 0.0, 1.0)
			# Essiccazione per slot (2026-11-08): assente nei salvataggi vecchi, BuildingStorageService.get_auto_slots la ricava.
			if value.get(ProductionService.AUTO_SLOTS_KEY) is Array:
				var auto_slots: Array = []
				for raw_slot in value[ProductionService.AUTO_SLOTS_KEY]:
					if raw_slot is Dictionary:
						auto_slots.append({"quantity": int(raw_slot.get("quantity", 0)), "progress": clampf(float(raw_slot.get("progress", 0.0)), 0.0, 1.0)})
				entry[ProductionService.AUTO_SLOTS_KEY] = auto_slots
			# Lotti (2026-11-28, StoredLotService): assenti nei salvataggi vecchi = un lotto solo, ricavato alla prima lettura.
			if value.get(StoredLotService.LOTS_KEY) is Array:
				entry[StoredLotService.LOTS_KEY] = value[StoredLotService.LOTS_KEY]
				entry[StoredLotService.LOTS_KEY] = StoredLotService.get_lots(entry)
			result[resource_name] = entry
		else:
			result[resource_name] = {"quantity": int(value), "decay_fraction": 0.0}
	return result


# Istanze usate di una voce a istanze (magazzino o zaino, 2026-09-26 — vedi ToolInstance): lette SOLO
# per le risorse TOOL, [] per ogni altra o se la chiave manca (save precedenti). Scartate le istanze non
# utilizzabili, lista limitata a `quantity` (invariante used_instances.size() <= quantity).
func _parse_used_instances(resource_name: String, raw_entry: Dictionary, quantity: int) -> Array:
	var used_instances: Array = []
	var raw_instances = raw_entry.get(ToolInstance.KEY_USED_INSTANCES, [])
	if not (raw_instances is Array) or not ToolInstance.uses_instances(resource_name):
		return used_instances
	for raw_instance in raw_instances:
		if used_instances.size() >= quantity:
			break
		if raw_instance is Dictionary and ToolInstance.is_usable(raw_instance):
			used_instances.append(ToolInstance.normalized(raw_instance))
	return used_instances


# Giudizio del capo (2026-12-12): un Dictionary salvato, o {} se manca o è d'altro tipo.
static func _dictionary_or_empty(raw: Variant) -> Dictionary:
	return (raw as Dictionary).duplicate(true) if raw is Dictionary else {}
