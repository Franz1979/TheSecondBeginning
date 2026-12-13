class_name GameSaveService
extends RefCounted

func save_game_to_json(
	world: World,
	game_data: GameData,
	file_path: String,
	# Vector2i (coord macro) -> FogOfWarMemory — default {} per i due chiamanti (WorldScene/
	# MacroCellScene) che non tengono mai fog viva propria, solo la propagano se l'hanno ricevuta
	# da un caricamento precedente (vedi WorldScene.fog_of_war_memories). GameScene è l'unico
	# chiamante che ne ha sempre una reale da passare.
	fog_of_war_memories: Dictionary = {},
	# Folk/HumanIndividual (richiesta utente, 2026-09-02 — persistenza umana; i Village stanno nel Folk)
	# — default null/[] per lo stesso motivo di fog_of_war_memories sopra: WorldScene/MacroCellScene
	# non generano mai popolazione umana propria, solo la propagano se ricevuta da GameScene tramite
	# GameSettings.active_human_* (vedi WorldScene.human_folk/
	# human_individuals). human_folk può restare null (nessuna sezione
	# "human" scritta in quel caso, vedi sotto) se il salvataggio avviene prima che una partita
	# abbia mai seminato un popolo — non dovrebbe succedere in pratica ma resta difensivo.
	human_folk: Folk = null,
	human_individuals: Array[HumanIndividual] = []
) -> void:
	var measure_start_msec := Time.get_ticks_msec() # MISURA TEMPORANEA (autosave)
	var data := {
		"file_type": "game_save",
		# Registro dei pebble come RACCOLTO delle sole rocce toccate (2026-10-05): senza questo segnale il caricamento lo
		# scarta, perché nei salvataggi precedenti era il residuo di ogni roccia (vedi GameLoadService).
		"pebble_registry_is_harvest": true,
		"game": {
			"year": game_data.year,
			"current_day": game_data.current_day,
			"vegetation_checkpoint_count": game_data.vegetation_checkpoint_count,
			# Era corrente + cache delle durate effettive delle age band (vedi GameData) — la cache
			# è persistita insieme al nome invece di essere ricalcolata al caricamento, stesso
			# principio "non ricalcolare ciò che è già stato cachato" del resto di GameData.
			"current_era_name": game_data.current_era_name,
			# Ultima destinazione della macellazione scelta nell'ordine di caccia (2026-10-03).
			"last_butcher_destination": game_data.last_butcher_destination,
			# Ultima destinazione del pescato (2026-11-03).
			"last_fish_destination": game_data.last_fish_destination,
			"last_slaughter_destination": game_data.last_slaughter_destination,
			# Ordinamento dell'elenco dei pipottini nella scheda popolazione (2026-10-04).
			"population_list_sort": game_data.population_list_sort,
			# Compiti mostrati/nascosti nella scheda popolazione (2026-12-12).
			"population_show_tasks": game_data.population_show_tasks,
			"era_effective_age_band_durations_male": game_data.era_effective_age_band_durations_male,
			"era_effective_age_band_durations_female": game_data.era_effective_age_band_durations_female,
			# Statistica pura (vedi GameData) — mai riletti da nessuna logica di simulazione.
			"starting_world_age_mode": game_data.starting_world_age_mode,
			"starting_animal_density": game_data.starting_animal_density,
			"starting_population_size": game_data.starting_population_size,
			"starting_exclude_hostile_start": game_data.starting_exclude_hostile_start,
			"starting_resource_richness_preference": game_data.starting_resource_richness_preference,
			"starting_group_size_preference": game_data.starting_group_size_preference,
			"starting_guarantee_animal_presence": game_data.starting_guarantee_animal_presence,
			"starting_guarantee_stone_presence": game_data.starting_guarantee_stone_presence,
			"starting_difficulty_ratio": game_data.starting_difficulty_ratio,
			# Sede macrocella del player per GameScene (vedi GameData) — deve sopravvivere a
			# save/load, a differenza dei campi analoghi di GameSettings.
			"player_macro_cell_x": game_data.player_macro_cell_x,
			"player_macro_cell_y": game_data.player_macro_cell_y,
			# Id dell'HumanIndividual bersaglio corrente (vedi GameData — sostituisce player_micro_x/y,
			# rimossi: la posizione viaggia ora dentro human.individuals sotto, per ogni individuo).
			"player_individual_id": game_data.player_individual_id,
			# Zoom camera GameScene (vedi GameData) — deve sopravvivere a save/load come la
			# posizione del player, ma è un solo float (zoom.x == zoom.y sempre).
			"camera_zoom": game_data.camera_zoom,
			"camera_3d_distance": game_data.camera_3d_distance,
			# Posizione camera GameScene (vedi GameData — Step 3, 2026-09-02: la camera non segue
			# più nessun individuo, la sua posizione va salvata per conto proprio).
			"camera_x": game_data.camera_x,
			"camera_y": game_data.camera_y,
			"camera_position_saved": game_data.camera_position_saved,
			# Scoperte già mostrate (vedi GameData, DiscoveryHintService).
			"seen_discovery_hints": game_data.seen_discovery_hints,
			# Punti addomesticazione per specie domestica (vedi GameData, DomesticationPointsService).
			"domestication_points": game_data.domestication_points,
			"domesticated_species": game_data.domesticated_species,
			"domestication_years": game_data.domestication_years,
			"domestic_species_present": game_data.domestic_species_present,
			"hunt_trap_stats": game_data.hunt_trap_stats,
			"domestication_harvest_units": game_data.domestication_harvest_units,			"pit_sowing_units": game_data.pit_sowing_units,
			"soup_kept_seeds": game_data.soup_kept_seeds,
			"discovered_domestic_species": game_data.discovered_domestic_species,
			"domestication_stats": game_data.domestication_stats,
			# Animali domestici (vedi GameData, DomesticAnimal.to_save_data).
			"domestic_animals": game_data.domestic_animals.map(
				func(animal: DomesticAnimal) -> Dictionary: return animal.to_save_data()
			),
			"next_domestic_animal_id": game_data.next_domestic_animal_id,
			# Trappole montate (2026-11-07, PlacedTrap.to_save_data) e regola del WM delle trappole per zona.
			"placed_traps": game_data.placed_traps.map(
				func(trap: PlacedTrap) -> Dictionary: return trap.to_save_data()
			),
			"next_placed_trap_id": game_data.next_placed_trap_id,
			# Animali condotti con la cavezza (2026-11-18, LedAnimalService), record JSON-nativi.
			"led_animals": game_data.led_animals,
			"next_led_animal_id": game_data.next_led_animal_id,
			"broken_traps": game_data.broken_traps,
			"snare_passages": game_data.snare_passages,
			"snare_disturbances": game_data.snare_disturbances,
			"stock_traps_per_zone": game_data.stock_traps_per_zone,
			"stock_field_seeds": game_data.stock_field_seeds,
			"cultivation_records": game_data.cultivation_records,
			"stock_field_care_remedy": game_data.stock_field_care_remedy,
			"stock_field_care_threshold": game_data.stock_field_care_threshold,
			"domestic_starvation_days": game_data.domestic_starvation_days,
			"domestic_first_arrival_day": game_data.domestic_first_arrival_day,
			"domestic_stray_due_day": game_data.domestic_stray_due_day,
			"domestic_slaughter_above": game_data.domestic_slaughter_above,
			# Gruppi di animali che frequentano il villaggio (vedi GameData, WildAnimalGroup.to_save_data).
			"wild_animal_groups": game_data.wild_animal_groups.map(
				func(group: WildAnimalGroup) -> Dictionary: return group.to_save_data()
			),
			"next_wild_animal_group_id": game_data.next_wild_animal_group_id,
			# Riquadri della fauna ad hoc (2026-10-31, passo 4 — WildFaunaRegion.to_save_data); la chiave si ricava.
			"wild_fauna": game_data.wild_fauna.values().map(
				func(entry: WildFaunaRegion) -> Dictionary: return entry.to_save_data()
			),
			# Registro delle mete abituali delle mandrie (2026-11-15, vedi GameData) — soli tipi JSON-nativi.
			"herd_habit_goals": game_data.herd_habit_goals,
			# Microcelle da sgomberare (2026-11-15, vedi GameData) — soli tipi JSON-nativi.
			"clear_orders": game_data.clear_orders,
			# Visite in corso (2026-10-30, vedi WildAnimalVisit.to_save_data).
			"wild_animal_visits": game_data.wild_animal_visits.map(
				func(visit: WildAnimalVisit) -> Dictionary: return visit.to_save_data()
			),
			# Ultimo giorno di pulizia periodica del fog of war (vedi GameData) — deve
			# sopravvivere a save/load per non sfasare la cadenza reale.
			"fog_of_war_last_prune_absolute_day": game_data.fog_of_war_last_prune_absolute_day,
			# Consigli strategici (2026-11-27, vedi GameData).
			"last_thought_day": game_data.last_thought_day,
			"strategic_hint_last_shown": game_data.strategic_hint_last_shown,
			# Individui animali delle celle vive + prossimo id (individui animali step 2, vedi
			# GameData) — già soli tipi JSON-nativi, scritti da GameScene prima del salvataggio.
			"animal_individuals_by_cell": game_data.animal_individuals_by_cell,
			"next_animal_individual_id": game_data.next_animal_individual_id,
			# Log grezzo eventi morte (Step 8, vedi GameData) — Array[Dictionary] di soli tipi
			# JSON-nativi, nessuna conversione necessaria qui a differenza di altri campi sopra.
			"death_events": game_data.death_events,
			# Log grezzo eventi nascita (Step 2 piano statistiche, 2026-09-06, vedi GameData) —
			# stesso trattamento di death_events sopra, soli tipi JSON-nativi.
			"birth_events": game_data.birth_events,
			# Snapshot popolazione/anno (Step 3 piano statistiche, 2026-09-06, vedi GameData.
			# population_snapshots) — scritto COSÌ COM'È: JSON.stringify converte da solo le
			# chiavi int in stringhe, GameLoadService le riconverte al caricamento (vedi lì).
			"population_snapshots": game_data.population_snapshots,
			# Snapshot numero edifici/anno (2026-09-12, richiesta utente — tab Statistiche/Edifici,
			# vedi GameData.building_snapshots) — STESSO trattamento di population_snapshots appena
			# sopra: scritto così com'è, JSON.stringify converte da solo le chiavi int in stringhe.
			"building_snapshots": game_data.building_snapshots,
			# Serie per villaggio (2026-10-12): stesso trattamento, un livello di chiavi in più.
			"village_population_snapshots": game_data.village_population_snapshots,
			"village_building_snapshots": game_data.village_building_snapshots,
			# Ricchezza (2026-12-09): stesso trattamento.
			"wealth_snapshots": game_data.wealth_snapshots,
			"village_wealth_snapshots": game_data.village_wealth_snapshots,
			"village_influence_snapshots": game_data.village_influence_snapshots,
			"village_cohesion_snapshots": game_data.village_cohesion_snapshots,
			# Media dei parametri per anno (2026-10-25): stesso trattamento.
			"vital_snapshots": game_data.vital_snapshots,
			"village_vital_snapshots": game_data.village_vital_snapshots,
			"skill_snapshots": game_data.skill_snapshots,
			"village_skill_snapshots": game_data.village_skill_snapshots,
			# Riti sociali in corso (2026-10-14, SocialRiteService).
			"active_social_rites": game_data.active_social_rites,
			"next_social_rite_uid": game_data.next_social_rite_uid,
			# Istanze oggetti-scaduti (Step 2, vedi GameData.expired_objects) — A DIFFERENZA di
			# death_events sopra, "position" è un Vector2 (non JSON-nativo): _expired_objects_to_json
			# appiattisce ogni record in position_x/position_y, stessa convenzione già usata per
			# HumanIndividual.position poco sotto.
			"expired_objects": _expired_objects_to_json(game_data.expired_objects),
			# Allocatore id HumanIndividual (vedi GameData.next_human_id) — salvato COSÌ COM'È, mai
			# ricalcolato al caricamento (a differenza di World.next_building_id): vedi il commento sul campo per il perché.
			"next_human_id": game_data.next_human_id,
			# Mucchi a terra (2026-09-26, ground drop): GroundPile.to_save_data è già JSON-nativo.
			"ground_piles": game_data.ground_piles.map(func(pile: GroundPile) -> Dictionary: return pile.to_save_data()),
			"next_ground_pile_id": game_data.next_ground_pile_id,
			# Eventi casuali programmati (2026-09-26): già JSON-nativi.
			"scheduled_random_events": game_data.scheduled_random_events,
			# Incendio in attesa di un edificio acceso (2026-11-28).
			"building_fire_pending": game_data.building_fire_pending,
			# Raffreddamento per categoria di eventi (2026-09-27): id categoria -> anno, già JSON-nativo.
			"random_event_category_last_year": game_data.random_event_category_last_year,
			# Stato dei lavori senza nessuno assegnato (2026-10-07, JobBoardService): chiave -> stato, già JSON-nativo.
			"job_board_states": game_data.job_board_states,
			# Priorità della lista (2026-10-08): età dei lavori (chiave -> float), modo e ordine dei tipi, già JSON-nativi.
			"job_board_entered_at": game_data.job_board_entered_at,
			"job_board_priority_mode": game_data.job_board_priority_mode,
			"job_board_kind_order": game_data.job_board_kind_order,
			# Soglia della riparazione automatica (2026-10-10).
			"job_board_auto_repair_percent": game_data.job_board_auto_repair_percent,
			# Sgombero automatico delle macerie (2026-10-10).
			"job_board_auto_clear_rubble": game_data.job_board_auto_clear_rubble,
			# Livelli minimi delle scorte (2026-10-10): già JSON-nativi.
			"stock_min_levels": game_data.stock_min_levels,
			"stock_max_levels": game_data.stock_max_levels,
			"stock_min_food_days": game_data.stock_min_food_days,
			"stock_excess_meat_destination": game_data.stock_excess_meat_destination,
			"stock_excess_fish_destination": game_data.stock_excess_fish_destination,
			"stock_fuel_rule_enabled": game_data.stock_fuel_rule_enabled,
			"stock_water_by_type": game_data.stock_water_by_type,
			"stock_feeder_days": game_data.stock_feeder_days,
			"stock_bedding_days": game_data.stock_bedding_days,
			"stock_feeder_days_by_species": game_data.stock_feeder_days_by_species,
			"stock_bedding_days_by_species": game_data.stock_bedding_days_by_species,
			"stock_manure_clean_by_species": game_data.stock_manure_clean_by_species,
			"stock_live_product_collect_by_species": game_data.stock_live_product_collect_by_species,
			"stock_fuel_min_by_type": game_data.stock_fuel_min_by_type,
			"stock_toolkit_rule_enabled": game_data.stock_toolkit_rule_enabled,
			"stock_toolkit_targets": game_data.stock_toolkit_targets,
			"stock_banquet_safe_only": game_data.stock_banquet_safe_only,
			"stock_workstation_food_rule_enabled": game_data.stock_workstation_food_rule_enabled,
			"stock_cultivation_auto": game_data.stock_cultivation_auto,
			"stock_meadow_auto": game_data.stock_meadow_auto,
			"stock_crop_workers": game_data.stock_crop_workers,
			"stock_haystack_slots": game_data.stock_haystack_slots,
			"pit_drive_enabled": game_data.pit_drive_enabled,
			"job_board_return_borrowed_tools": game_data.job_board_return_borrowed_tools,
			"job_board_take_bag": game_data.job_board_take_bag,
			"job_board_take_waterskin": game_data.job_board_take_waterskin,
			"thirst_enabled": game_data.thirst_enabled,
			"job_board_wear_apparel": game_data.job_board_wear_apparel,
			"real_seconds_in_game": game_data.real_seconds_in_game,
			"real_seconds_playing": game_data.real_seconds_playing,
			"job_board_single_builder": game_data.job_board_single_builder,
			"inventory_interval_hours": game_data.inventory_interval_hours,
			"stock_order_repeats_max": game_data.stock_order_repeats_max,
			"last_inventory_end": game_data.last_inventory_end,
			"last_inventory_by": game_data.last_inventory_by,
			"stock_snapshot": game_data.stock_snapshot,
			"stock_snapshot_in_use": game_data.stock_snapshot_in_use,
			"stock_snapshot_processing": game_data.stock_snapshot_processing,
			"stock_snapshot_fill": game_data.stock_snapshot_fill,
			"stock_snapshot_time": game_data.stock_snapshot_time,
			# Ordini creati dal cassetto (2026-10-09): già JSON-nativi.
			"drawer_orders": game_data.drawer_orders,
			"next_drawer_order_id": game_data.next_drawer_order_id,
			# Posti dei coordinatori (2026-10-09): già JSON-nativi.
			"coordinator_posts": game_data.coordinator_posts,
			# Gruppi di visitatori (2026-09-27): VisitorParty.to_save_data è già JSON-nativo.
			"visitor_parties": game_data.visitor_parties.map(func(party: VisitorParty) -> Dictionary: return party.to_save_data()),
			"next_visitor_party_id": game_data.next_visitor_party_id,
			# Storico delle bande (2026-12-04): già JSON-nativo.
			"band_history": game_data.band_history,
			# Storia della partita (2026-12-12): già JSON-nativa.
			"chronicle": game_data.chronicle,
			"chronicle_firsts": game_data.chronicle_firsts,
			"chief_terms": game_data.chief_terms,
			"chief_judgments": game_data.chief_judgments,
			# Scontri in corso (2026-12-07): già JSON-nativo.
			"combat_records": game_data.combat_records,
			# Zone di lavoro (2026-09-27): WorkArea.to_save_data è già JSON-nativo.
			"work_areas": game_data.work_areas.map(func(area: WorkArea) -> Dictionary: return area.to_save_data()),
			"next_work_area_id": game_data.next_work_area_id,
		},
		"world": {
			"width": World.WIDTH,
			"height": World.HEIGHT,
			"streams_generated": world.streams_generated,
			"cells": [],
			"cell_states": [],
			"buildings": []
		}
	}
	for cell in world.cells:
		data["world"]["cells"].append({
			"x": cell.x,
			"y": cell.y,
			"terrain_base": cell.terrain_base,
			"water_type": cell.water_type,
			"river_shape": cell.river_shape,
			"stream_edges": cell.stream_edges,
			"stream_has_spring": cell.stream_has_spring,
			"coast_type": cell.coast_type,
			"biome": cell.biome
		})
	for state in world.cell_states:
		var state_data := {
			"x": state.x,
			"y": state.y,
			"resource_quantity": state.resource_quantity.duplicate(true),
			"dedicated_space": state.dedicated_space.duplicate(true),
			"has_ever_grown": state.has_ever_grown.duplicate(true),
			"subtype_composition": state.subtype_composition.duplicate(true),
			"age_composition": state.age_composition.duplicate(true),
			"river_space": state.river_space,
			"water_dedicated_space": state.water_dedicated_space.duplicate(true),
			"active_growth_bonuses": state.active_growth_bonuses.duplicate(true),
			"pending_migration_surplus": state.pending_migration_surplus.duplicate(true),
			"secondary_resource_stock": state.secondary_resource_stock.duplicate(true),
			"pending_grass_space_debt": state.pending_grass_space_debt,
			"pending_fish_space_debt": state.pending_fish_space_debt
		}
		# LOD0 (vedi MacroCellState.has_ever_been_discovered): assente (= false al caricamento) per
		# la stragrande maggioranza delle macrocelle di un mondo grande, mai esplorate — stesso
		# principio "non appesantire il salvataggio" già usato per stone_positions sotto, qui ancora
		# più rilevante (potenzialmente decine di migliaia di macrocelle false contro una minoranza
		# vera).
		if state.has_ever_been_discovered:
			state_data["has_ever_been_discovered"] = true
		if state.frozen_since_absolute_day >= 0:
			state_data["frozen_since_absolute_day"] = state.frozen_since_absolute_day
		# Solo le macrocelle già aperte in MacroCellScene hanno posizioni stone generate:
		# la chiave resta assente per tutte le altre, per non appesantire il salvataggio.
		# Guadi (2026-09-27, pathfinding): stesso formato {x,y} di stone_positions, chiave assente se vuoto.
		if not state.ford_positions.is_empty():
			var ford_positions_data: Array = []
			for pos in state.ford_positions:
				ford_positions_data.append({"x": pos.x, "y": pos.y})
			state_data["ford_positions"] = ford_positions_data
		if state.stone_positions_generated:
			var stone_positions_data: Array = []
			for pos in state.stone_positions:
				stone_positions_data.append({"x": pos.x, "y": pos.y})
			state_data["stone_positions"] = stone_positions_data
			# PEBBLE (RIVISTO 2026-10-05): la quantità iniziale di ogni roccia si ricava dalla posizione e non si salva;
			# il raccolto delle sole rocce toccate sta nel registro unificato sotto (lot_registry).
		# Giacimenti di argilla (2026-11-03, ClayDepositService): chiave assente = mai generati.
		if state.clay_positions_generated:
			var clay_positions_data: Array = []
			for pos in state.clay_positions:
				clay_positions_data.append({"x": pos.x, "y": pos.y})
			state_data["clay_positions"] = clay_positions_data
		if not state.extracted_clay_by_position.is_empty():
			var extracted_clay_data: Array = []
			for pos in state.extracted_clay_by_position.keys():
				extracted_clay_data.append({"x": pos.x, "y": pos.y, "amount": int(state.extracted_clay_by_position[pos])})
			state_data["extracted_clay_by_position"] = extracted_clay_data
		# Assente se vuoto (nessun meccanismo di taglio esiste ancora, sempre il caso oggi), stesso
		# principio di stone_positions sopra — non appesantire il salvataggio per un campo mai
		# popolato. Chiave Vector3i (x, y lotto + "i" indice individuo): "i" va salvato insieme a
		# x/y, altrimenti due individui nello stesso lotto collasserebbero sulla stessa entry.
		# origin_type/cut_year sono i due campi del valore (vedi MacroCellState.
		# vegetation_cut_exceptions) — origin_type serve solo a scegliere la finestra di rientro
		# al caricamento, il blocco resta comunque unificato per qualunque tipo.
		if not state.vegetation_cut_exceptions.is_empty():
			var cut_exceptions_data: Array = []
			for key in state.vegetation_cut_exceptions.keys():
				var entry: Dictionary = state.vegetation_cut_exceptions[key]
				cut_exceptions_data.append({
					"x": key.x, "y": key.y, "i": key.z,
					"origin_type": int(entry["origin_type"]), "cut_year": int(entry["cut_year"]),
					"size_multiplier": float(entry.get("size_multiplier", 1.0))
				})
			state_data["vegetation_cut_exceptions"] = cut_exceptions_data
		# Lavoro di taglio già fatto (2026-10-04, task Cut): chiavi String, valori in giorni-base. Assente se vuoto.
		if not state.cut_work_progress.is_empty():
			state_data["cut_work_progress"] = state.cut_work_progress.duplicate()
		# Pietra tolta dalle rocce (2026-10-05, Quarry): solo le rocce toccate, {x,y,amount}. Assente se vuoto.
		if not state.quarried_stone_by_position.is_empty():
			var quarried_data: Array = []
			for pos in state.quarried_stone_by_position.keys():
				quarried_data.append({"x": pos.x, "y": pos.y, "amount": int(state.quarried_stone_by_position[pos])})
			state_data["quarried_stone_by_position"] = quarried_data
		# Pesce dei ruscelli pescato (2026-10-31, StreamFishService): solo le microcelle pescate, {x,y,count,since}.
		# Assente se vuoto.
		if not state.stream_fish_taken.is_empty():
			var stream_fish_data: Array = []
			for pos in state.stream_fish_taken.keys():
				var entry: Dictionary = state.stream_fish_taken[pos]
				stream_fish_data.append({"x": pos.x, "y": pos.y, "count": int(entry["count"]), "since": int(entry["since"])})
			state_data["stream_fish_taken"] = stream_fish_data
		# Stesso principio sopra: assenti se vuote. Popolate solo dopo che MicroCellRenderer ha
		# disegnato la cella almeno una volta (vedi MacroCellState.tree_virtual_birth_year). Chiave
		# Vector3i (x, y lotto + "i" indice individuo locale): "i" va salvato insieme a x/y,
		# altrimenti due individui nello stesso lotto collasserebbero sulla stessa entry salvata e
		# il caricamento ricostruirebbe una chiave Vector2i che non corrisponderebbe mai a nessuna
		# Vector3i cercata a runtime — l'età tornerebbe sempre "non ancora vista" ad ogni reload
		# invece di restare fissa.
		if not state.tree_virtual_birth_year.is_empty():
			var tree_birth_year_data: Array = []
			for key in state.tree_virtual_birth_year.keys():
				tree_birth_year_data.append({"x": key.x, "y": key.y, "i": key.z, "year": state.tree_virtual_birth_year[key]})
			state_data["tree_virtual_birth_year"] = tree_birth_year_data
		if not state.shrub_virtual_birth_year.is_empty():
			var shrub_birth_year_data: Array = []
			for key in state.shrub_virtual_birth_year.keys():
				shrub_birth_year_data.append({"x": key.x, "y": key.y, "i": key.z, "year": state.shrub_virtual_birth_year[key]})
			state_data["shrub_virtual_birth_year"] = shrub_birth_year_data
		# Sottotipo congelato per individuo (vedi MacroCellState.tree_individual_subtype/
		# shrub_individual_subtype) — stessa chiave Vector3i/stesso principio "assente se vuoto" di
		# tree_virtual_birth_year sopra, un campo String in più oltre a "year".
		if not state.tree_individual_subtype.is_empty():
			var tree_subtype_data: Array = []
			for key in state.tree_individual_subtype.keys():
				tree_subtype_data.append({"x": key.x, "y": key.y, "i": key.z, "subtype": state.tree_individual_subtype[key]})
			state_data["tree_individual_subtype"] = tree_subtype_data
		if not state.shrub_individual_subtype.is_empty():
			var shrub_subtype_data: Array = []
			for key in state.shrub_individual_subtype.keys():
				shrub_subtype_data.append({"x": key.x, "y": key.y, "i": key.z, "subtype": state.shrub_individual_subtype[key]})
			state_data["shrub_individual_subtype"] = shrub_subtype_data
		# Lotti rivendicati per sempre da ciascun tipo (vedi MacroCellState.tree_claimed_lots/
		# shrub_claimed_lots) — Vector2i, stesso stile {x,y} già in uso per stone_positions.
		if not state.tree_claimed_lots.is_empty():
			var tree_claimed_lots_data: Array = []
			for pos in state.tree_claimed_lots.keys():
				tree_claimed_lots_data.append({"x": pos.x, "y": pos.y})
			state_data["tree_claimed_lots"] = tree_claimed_lots_data
		if not state.neighbor_seed_origins.is_empty():
			var seed_origins_data: Dictionary = {}
			for object_type in state.neighbor_seed_origins.keys():
				var origin: Vector2i = state.neighbor_seed_origins[object_type]
				seed_origins_data[str(int(object_type))] = {"x": origin.x, "y": origin.y}
			state_data["neighbor_seed_origins"] = seed_origins_data
		if not state.shrub_claimed_lots.is_empty():
			var shrub_claimed_lots_data: Array = []
			for pos in state.shrub_claimed_lots.keys():
				shrub_claimed_lots_data.append({"x": pos.x, "y": pos.y})
			state_data["shrub_claimed_lots"] = shrub_claimed_lots_data
		# Disposizione salvata della vegetazione (2026-10-24, progetto B fase 1): forma compatta di
		# VegetationLayoutService (lotti come y*100+x), solo se pronta.
		if state.vegetation_layout_ready:
			state_data["vegetation_layout"] = VegetationLayoutService.to_save_data(state)
		# Registro unificato "capacità per lotto" (2026-09-19, richiesta utente — refactor
		# lot_source: sostituisce le sezioni separate pebble_quantities/stick_quantities/
		# plant_fiber_quantities/mushroom_quantities/wild_vegetables_harvested_by_lot, due formati
		# diversi, con UN SOLO loop su LotCapacityService.get_all_lot_capacity_resource_names() —
		# stesso principio già in uso per FRUIT_STOCK_SOURCES/berry_harvested_by_lot sotto. "v" =
		# il valore intero grezzo di MacroCellState.lot_registry[resource_name][pos]: quantità
		# RACCOLTA per pebble (STONE_POSITION, dal 2026-10-05) come per stick/plant_fiber/mushroom/
		# wild_vegetables (TREE_INDIVIDUAL/SHRUB_INDIVIDUAL/GRASS_PATCH) — il significato dipende
		# dal lot_source della risorsa, mai da questo blocco (che si limita a salvare il Dictionary
		# così com'è). La "capacity" delle quattro non-STONE_POSITION vive invece in lot_capacity_
		# cache, RUNTIME e MAI persistita (sempre ri-derivabile, vedi MacroCellState).
		var lot_registry_data: Array = []
		for resource_name in LotCapacityService.get_all_lot_capacity_resource_names():
			var per_lot: Dictionary = state.lot_registry.get(resource_name, {})
			if per_lot.is_empty():
				continue
			var lots_data: Array = []
			for pos in per_lot.keys():
				lots_data.append({"x": pos.x, "y": pos.y, "v": int(per_lot[pos])})
			lot_registry_data.append({"resource_name": resource_name, "lots": lots_data})
		if not lot_registry_data.is_empty():
			state_data["lot_registry"] = lot_registry_data
		# Raccolto per lotto delle risorse "fruit stock" (2026-09-17, richiesta utente — bugfix
		# coerenza raccolta/ricrescita, poi GENERALIZZATO in preparazione di fruit/acorn, nessun
		# cambio di comportamento per berry) — UN SOLO blocco che itera
		# TerrainScatteredResourceService.FRUIT_STOCK_SOURCES (oggi solo "berry") invece di un
		# campo per risorsa: vedi MacroCellState.berry_harvested_by_lot, ora annidato per
		# resource_name -> Dictionary sparso Vector2i -> int (SOLO i lotti effettivamente
		# raccolti), mai un checkpoint_day/capacity come stick/plant_fiber sopra (qui la freschezza
		# è data dall'azzeramento stagionale esplicito, non da un confronto col checkpoint growth).
		# SIBLING (3 tab, non annidato dentro plant_fiber_quantities sopra) apposta — vedi il
		# commento su quel blocco per il bug preesistente che questa struttura evita.
		var fruit_stock_harvested_data: Array = []
		for resource_name in TerrainScatteredResourceService.FRUIT_STOCK_SOURCES.keys():
			var per_lot: Dictionary = state.berry_harvested_by_lot.get(resource_name, {})
			if per_lot.is_empty():
				continue
			var lots_data: Array = []
			for pos in per_lot.keys():
				lots_data.append({"x": pos.x, "y": pos.y, "harvested": int(per_lot[pos])})
			fruit_stock_harvested_data.append({"resource_name": resource_name, "lots": lots_data})
		if not fruit_stock_harvested_data.is_empty():
			state_data["berry_harvested_by_lot"] = fruit_stock_harvested_data
		# wild_vegetables (2026-09-19) — ora nel registro unificato "lot_registry" sopra, non più
		# in una sezione dedicata (era l'unica risorsa GRASS_PATCH prima di questo refactor).
		# Stesso formato/principio di vegetation_cut_exceptions sopra, ma per la mortalità naturale
		# (vedi MacroCellState.vegetation_death_exceptions) — campo "death_year" invece di "cut_year".
		if not state.vegetation_death_exceptions.is_empty():
			var death_exceptions_data: Array = []
			for key in state.vegetation_death_exceptions.keys():
				var entry: Dictionary = state.vegetation_death_exceptions[key]
				death_exceptions_data.append({
					"x": key.x, "y": key.y, "i": key.z,
					"origin_type": int(entry["origin_type"]), "death_year": int(entry["death_year"]),
					"size_multiplier": float(entry.get("size_multiplier", 1.0))
				})
			state_data["vegetation_death_exceptions"] = death_exceptions_data
		data["world"]["cell_states"].append(state_data)
	# Edifici piazzati (vedi Building.gd/World.buildings): rules stesso non è mai serializzato (dato statico di tipo), solo building_type_name
	# per ricaricarlo via BuildingCalculator al load. stored_resources (2026-09-09: ora resource_name
	# -> {"quantity","decay_fraction"}, vedi Building.gd — GameLoadService._parse_stored_resources
	# gestisce la retrocompatibilità col vecchio formato int diretto) salvato COSÌ COM'È, il
	# Dictionary annidato passa senza trasformazioni: JSON rappresenta nativamente sia interi che
	# Dictionary innestati, nessuna conversione necessaria qui a differenza del load.
	for building in world.buildings:
		data["world"]["buildings"].append({
			"id": building.id,
			"building_type_name": building.building_type_name,
			"macro_x": building.macro_x,
			"macro_y": building.macro_y,
			"micro_x": building.micro_x,
			"micro_y": building.micro_y,
			"construction_started_day": building.construction_started_day,
			"is_complete": building.is_complete,
			# site_setup_complete (2026-09-11, richiesta utente — cartello "work in progress" sul
			# cantiere non ancora allestito, vedi Building.gd) — persistito così un save a metà
			# "cantiere in attesa" (Building già in world.buildings, SetupSiteAction non ancora
			# completata) continua a mostrare il cartello dopo un reload, invece di saltare
			# direttamente alla fase "solo bastoncini" per default.
			"site_setup_complete": building.site_setup_complete,
			# Edificio "da demolire" (2026-09-27, Demolish Task), vedi Building.is_marked_for_demolition.
			"is_marked_for_demolition": building.is_marked_for_demolition,
			# Riparazione richiesta (2026-10-10), vedi Building.repair_requested.
			"repair_requested": building.repair_requested,
			"repair_auto_excluded": building.repair_auto_excluded,
			# Rito ordinato dal pannello (2026-10-14), vedi Building.requested_rite_id.
			"requested_rite_id": building.requested_rite_id,
			# Livello d'acqua della singola tettoia (2026-11-07), vedi Building.water_target_override.
			"water_target_override": building.water_target_override,
			# Fine dell'ultimo rito per tipo (2026-10-26), vedi Building.last_rite_end_day.
			"last_rite_end_day": building.last_rite_end_day,
			# Soglia di calorie del banchetto (2026-10-17), vedi Building.feast_calorie_threshold.
			"feast_calorie_threshold": building.feast_calorie_threshold,
			# Veglia delle stelle (2026-10-29), vedi Building.star_vigil_*.
			"star_vigil_seasons": building.star_vigil_seasons,
			"star_vigil_announced_day": building.star_vigil_announced_day,
			"star_vigil_guide_id": building.star_vigil_guide_id,
			# Macerie (2026-10-10): tipo dell'edificio crollato.
			"rubble_source_name": building.rubble_source_name,
			"rubble_origin": building.rubble_origin,
			"rubble_auto_excluded": building.rubble_auto_excluded,
			"current_durability": building.current_durability,
			"built_year": building.built_year,
			# Villaggio di appartenenza (2026-10-12), -1 = nessuno.
			"village_id": building.village_id,
			# Punti di influenza e giorno dell'ultimo guadagno per tipo (2026-10-03, punti e soglie): chiavi int -> stringhe in JSON.
			"influence_points": building.influence_points,
			"influence_last_gain_day": building.influence_last_gain_day,
			# Sepolti (2026-10-04, cumulo sepolcrale): elenco di Dictionary JSON-nativi.
			"buried": building.buried,
			# Ossario (2026-11-14): sepolti spostati dopo BodyBurialService.OSSUARY_YEARS anni.
			"ossuary": building.ossuary,
			# Specie tenuta (2026-11-12, tettoia delle gabbie): "" = Qualunque.
			"kept_species": building.kept_species,
			# Mangiatoia (2026-11-13, AnimalFeederService).
			"feeder_space_used": building.feeder_space_used,
			"feeder_calories": building.feeder_calories,
			"feeder_species": building.feeder_species,
			"feeder_foods": building.feeder_foods.duplicate(true),
			"feeder_days_override": building.feeder_days_override,
			# Lettiera (2026-11-17, BeddingService).
			"bedding_straw": building.bedding_straw,
			"bedding_days_override": building.bedding_days_override,
			"bedding_days_with_animals": building.bedding_days_with_animals,
			"bedding_days_empty": building.bedding_days_empty,
			# Letame (2026-11-17, ManureService).
			"manure_pending": building.manure_pending,
			"manure_clean_override": building.manure_clean_override,
			# Prodotti da vivi (2026-11-17, LiveProductService).
			"live_product_pending": building.live_product_pending,
			"live_product_collect_override": building.live_product_collect_override,
			"field_seed_level": building.field_seed_level,
			"ingredient_stock_levels": building.ingredient_stock_levels,
			"crop_worker_limit": building.crop_worker_limit,
			"haystack_slots": building.haystack_slots,
			"production_deliver": building.production_deliver,
			"field_care_remedy": building.field_care_remedy,
			"field_care_threshold": building.field_care_threshold,
			# Terreno coltivato (2026-11-15, CultivationService).
			"crop_species": building.crop_species,
			"crop_lots": building.crop_lots.map(func(lot: CropLot) -> Dictionary: return lot.to_dict()),
			# Appezzamenti entrati nel campo (2026-11-15).
			"field_extra_cells": building.field_extra_cells.map(func(cell: Vector2i) -> Array: return [cell.x, cell.y]),
			# Campo scelto per l'appezzamento (2026-12-02), -1 = nessuna scelta.
			"plot_field_id": building.plot_field_id,
			# Guado sul gradino diagonale (2026-11-28): microcella compagna, [-1, -1] = nessuna.
			"ford_partner": [building.ford_partner.x, building.ford_partner.y],
			# Rocce dell'affioramento (2026-12-13, Roccia dipinta): assenti per ogni altro edificio.
			"rock_cells": building.rock_cells.map(func(cell: Vector2i) -> Array: return [cell.x, cell.y]),
			# Materiali davvero usati (2026-11-15, materiali con opzioni).
			"built_materials": building.built_materials,
			"crop_auto_mode": building.crop_auto_mode,
			"soil_fertility": building.soil_fertility,
			"fertility_tracking": building.fertility_tracking,
			"slaughter_above": building.slaughter_above,
			"over_capacity_since_day": building.over_capacity_since_day,
			# Rifiuti (2026-10-18, Fossa dei rifiuti): spazio occupato e prenotato.
			"waste_stored": building.waste_stored,
			"waste_reserved": building.waste_reserved,
			"waste_emptying": building.waste_emptying,
			"waste_closed": building.waste_closed,
			"gate_open": building.gate_open,
			"gate_toggle_requested": building.gate_toggle_requested,
			"awaiting_site_cut": building.awaiting_site_cut,
			"last_rite_absolute_day": building.last_rite_absolute_day,
			"stored_resources": building.stored_resources,
			# construction_progress (2026-09-10, richiesta utente — preparazione Build Task; primi
			# consumatori arrivati il 2026-09-11 con BuildAction/SetupSiteAction/ClearAction) — stesso
			# trattamento di stored_resources sopra: Dictionary annidato salvato così com'è, nessuna
			# trasformazione (JSON rappresenta nativamente interi/Dictionary innestati/float). Contiene
			# oggi {"site_setup_days_done", "clear_days_done", "labor_accumulated"} (tutti float) per
			# un edificio con una Build Task in corso — persiste "gratis" grazie a questo salvataggio
			# wholesale, nessuna delle tre Action implementa get_save_data/load_save_data per il
			# proprio progresso proprio per questo (solo dati "di identità" del costruttore, vedi quei
			# file). Vuoto per ogni edificio piazzato istantaneamente da _place_building_at (percorso
			# che non passa mai da queste tre Action).
			"construction_progress": building.construction_progress,
			# production_progress (2026-09-23, richiesta utente — ProduceAction; un record per ricetta dal
			# 2026-09-24, {resource_name: {"labor_accumulated": float}}): stesso trattamento
			# wholesale di construction_progress sopra.
			"production_progress": building.production_progress,
			# Ordini separati (2026-10-04): produzioni sospese e contatore delle chiavi d'ordine.
			"production_suspended": building.production_suspended,
			"production_order_counter": building.production_order_counter,
			# Attrezzeria (2026-10-04): stesso formato a istanze del magazzino per gli attrezzi.
			"toolkit": building.toolkit.duplicate(true),
			"production_output": building.production_output,
			# Casse di spedizione (2026-12-13, ShippingCrateService).
			"shipping_crates": building.shipping_crates.duplicate(true),
			# Materiali della riparazione (2026-10-10): nome -> quantità, già JSON-nativo.
			"repair_materials": building.repair_materials,
			# Piano dei materiali della riparazione (2026-10-10): già JSON-nativo (i numeri tornano float, letti con int()/float()).
			"repair_plan": building.repair_plan.duplicate(true),
			# enabled_categories (2026-09-09, richiesta utente) — filtro categorie PER-ISTANZA (vedi
			# Building.gd), Array[SecondaryResourceTypes.Category] serializzato come Array[int]
			# grezzo (JSON non ha un concetto di array tipizzato Godot, gli enum sono int sotto il
			# cofano) — vuoto per ogni edificio che il player non ha ancora ristretto, stesso
			# trattamento "storia reale" già usato per stored_resources sopra.
			"enabled_categories": building.enabled_categories,
			# Segno che il filtro conosce già le Granaglie (2026-11-15): il load non le riaggiunge (GameLoadService).
			"grain_category_known": true,
			# Filtro per-istanza attivo (2026-09-28, Building.restricts_categories): distingue "nessuna restrizione" da
			# "nessuna categoria accettata" quando enabled_categories è vuoto.
			"restricts_categories": building.restricts_categories,
			"rotation": building.rotation,
			# is_awaiting_material (2026-09-14, richiesta utente — segnalazione player per un cantiere
			# bloccato per mancanza di materiale, vedi Building.gd) — persistito così il pannello
			# edificio mostra subito lo stato corretto dopo un reload, senza dover aspettare il
			# prossimo controllo giornaliero (HumanIndividualActionService.
			# retry_blocked_material_shortages) per ricalcolarlo da zero.
			"is_awaiting_material": building.is_awaiting_material,
			# Riscaldamento (2026-10-22, HouseHeatingService).
			"heating_fuel_credit": building.heating_fuel_credit,
			"heated_today": building.heated_today,
			# Zuppa di casa (2026-11-07, HomeSoupService).
			"soup_freshness": building.soup_freshness,
			"soup_shares": building.soup_shares,
			"soup_portions_total": building.soup_portions_total,
			# Incendio (2026-11-28, BuildingFireService).
			"fire_level": building.fire_level,
			"fire_max_level": building.fire_max_level,
			"fire_discovered": building.fire_discovered,
			"fire_injured": building.fire_injured,
			"fire_scorch": building.fire_scorch,
		})

	# Fog of war (vedi FogOfWarMemory.gd/GameScene.fog_of_war_memories) — una entry per macrocella
	# con ALMENO una posizione vista (una macrocella entrata nel set vivo come vicino ma mai
	# davvero osservata dal player, es. avvicinamento poi allontanamento senza attraversare, ha
	# last_seen_by_position vuoto: saltata per non appesantire il salvataggio con entry inutili,
	# stesso principio già usato sopra per stone_positions). Vector2i non è mai una chiave JSON
	# diretta (JSON vuole chiavi stringa): sia le coordinate macro sia quelle micro sono array di
	# oggetti {x,y,...}, stesso stile già in uso per stone_positions/occupied_macrocells sopra,
	# mai un Dictionary con chiave Vector2i serializzato direttamente.
	data["fog_of_war"] = []
	for coords in fog_of_war_memories:
		var memory: FogOfWarMemory = fog_of_war_memories[coords]
		if memory.last_seen_by_position.is_empty():
			continue
		var last_seen_data: Array = []
		for pos in memory.last_seen_by_position:
			last_seen_data.append({
				"x": pos.x,
				"y": pos.y,
				"day": memory.last_seen_by_position[pos]
			})
		data["fog_of_war"].append({
			"macro_x": coords.x,
			"macro_y": coords.y,
			"last_seen": last_seen_data
		})

	# Popolo umano del player (Folk con i suoi Village/HumanIndividual, richiesta utente,
	# 2026-09-02) — sezione assente (nessuna chiave "human") se human_folk è null, stesso principio
	# "non appesantire/non scrivere dati inesistenti" già usato altrove in questo file. human_rules_ref
	# (Folk)/folk_ref (Village)/folk_ref+village_ref (HumanIndividual) non sono mai serializzati come oggetti
	# (village_id per individuo): sono ricollegati da GameLoadService dopo la ricostruzione (un solo Folk
	# esiste oggi, human_rules_ref si ricarica dal path fisso come fa già GameScene al seeding).
	# is_moving/target_position/path di ogni individuo NON sono persistiti (richiesta utente,
	# confermato 2026-09-02): un movimento in corso al salvataggio viene scartato, l'individuo
	# riparte fermo al caricamento — stesso principio per is_selected (mai scritto qui, derivato al
	# caricamento da game_data.player_individual_id, non serve un campo ridondante per individuo).
	if human_folk != null:
		data["human"] = {
			"folk": {
				"id": human_folk.id,
				"name": human_folk.name,
				# thoughts_count/active_idea_id/thoughts_invested/completed_ideas (2026-09-07,
				# richiesta utente — modello dati albero tecnologie) — stesso trattamento diretto di
				# id/name sopra, nessuna retrocompatibilità da questo lato (il caricamento usa .get()
				# con un default per ciascuno, per i salvataggi precedenti a questi campi, vedi
				# GameLoadService). Dictionary/Array di soli String/int, serializzabili da JSON.
				# stringify() così come sono, nessun ciclo di conversione manuale necessario (a
				# differenza di fog_of_war/individuals sopra, che contengono oggetti custom).
				"thoughts_count": human_folk.thoughts_count,
				"active_idea_id": human_folk.active_idea_id,
				"thoughts_invested": human_folk.thoughts_invested,
				"completed_ideas": human_folk.completed_ideas,
				# Giorno assoluto del prossimo decadimento per idea (vedi Folk/IdeaDecayService).
				"idea_decay_due_day": human_folk.idea_decay_due_day,
				# Regali guadagnati in attesa dei prerequisiti (2026-11-13): idea -> id della scoperta.
				"earned_idea_grants": human_folk.earned_idea_grants,
				# Villaggi del Folk (2026-10-12): abitanti mai salvati, si ricavano da village_id degli individui.
				"next_village_id": human_folk.next_village_id,
				"villages": _serialize_villages(human_folk)
			},
			"individuals": []
		}
		for individual in human_individuals:
			# Coda personale di Task sospese (2026-09-13, richiesta utente) — stesso identico
			# meccanismo di current_task (TaskPersistenceService.serialize_task), un elemento per
			# ciascuna Task in task_queue, STESSO ordine (mai riordinato: TaskQueueService.
			# pop_suspended_task legge dalla fine). Array vuoto (caso di oggi, nessun trigger la
			# popola ancora) si serializza semplicemente come [] — nessun caso speciale.
			var task_queue_data: Array = []
			for queued_task in individual.task_queue:
				task_queue_data.append(TaskPersistenceService.serialize_task(queued_task))
			data["human"]["individuals"].append({
				"id": individual.id,
				"sex": individual.sex,
				"birth_year_virtual": individual.birth_year_virtual,
				"birth_day": individual.birth_day,
				"mother_id": individual.mother_id,
				"father_id": individual.father_id,
				"partner_id": individual.partner_id,
				# Villaggio di appartenenza (2026-10-12), -1 = nessuno.
				"village_id": individual.village_ref.id if individual.village_ref != null else -1,
				# Campo base Rest Task esplicita (2026-09-12, richiesta utente) — vedi HumanIndividual.
				# house_id per il commento esteso, -1 = nessuna casa assegnata.
				"house_id": individual.house_id,
				"name": individual.name,
				"position_x": individual.position.x,
				"position_y": individual.position.y,
				"home_macro_x": individual.home_macro_coords.x,
				"home_macro_y": individual.home_macro_coords.y,
				# Tratti d'aspetto (2026-09-04, richiesta utente) — vedi HumanIndividual.gd per il
				# perché sono persistiti. Nessuna retrocompatibilità richiesta con i save
				# precedenti a questi campi (confermato con l'utente) — vale anche per
				# facing_direction sotto.
				"hair_color": individual.hair_color,
				"clothing_color": individual.clothing_color,
				# Carnagione (2026-09-06) — stesso trattamento di hair_color/clothing_color sopra,
				# nessuna retrocompatibilità richiesta.
				"skin_color": individual.skin_color,
				# Orientamento (2026-09-04, richiesta utente: "possibile aggiungere anche
				# l'orientamento al salvataggio?") — prima viveva solo in HumanIndividualView
				# (mai salvato), spostato su HumanIndividual apposta per questo.
				"facing_direction_x": individual.facing_direction.x,
				"facing_direction_y": individual.facing_direction.y,
				# Step 4 piano mortalità (2026-09-05) — estrazione singola non ricalcolabile,
				# vedi HumanIndividual.scheduled_death_day per il perché va persistita.
				"scheduled_death_day": individual.scheduled_death_day,
				# Step 9 piano mortalità (2026-09-05) — nessuna retrocompatibilità richiesta
				# (confermato con l'utente), stesso trattamento di hair_color/clothing_color/
				# facing_direction sopra.
				"scheduled_death_cause": individual.scheduled_death_cause,
				# Step 3 piano riproduzione (2026-09-06) — estrazione di stato non ricalcolabile al
				# volo (a differenza di età/age_band), stesso motivo di scheduled_death_day sopra:
				# va persistita o una gravidanza in corso sparirebbe silenziosamente al reload.
				"is_pregnant": individual.is_pregnant,
				# Step 2 piano riproduzione (2026-09-06) — precalcolati al concepimento, vanno
				# persistiti con la stessa urgenza di is_pregnant sopra: senza, un reload a metà
				# gravidanza perderebbe il padre/i tratti già tirati per il figlio in arrivo,
				# nessuna retrocompatibilità richiesta (stesso trattamento di is_pregnant).
				"pending_child_hair_color": individual.pending_child_hair_color,
				"pending_child_skin_color": individual.pending_child_skin_color,
				"pending_child_father_id": individual.pending_child_father_id,
				"scheduled_conception_day": individual.scheduled_conception_day,
				"scheduled_birth_day": individual.scheduled_birth_day,
				# Piano "trasporto neonati" (2026-09-06) — va persistito o un reload perderebbe il
				# legame "sto trasportando questo figlio" (nessuna retrocompatibilità richiesta,
				# stesso trattamento dei campi pending_child_* sopra).
				"dependent_child_id": individual.dependent_child_id,
				# Stamina (2026-09-08, richiesta utente) — PRIMA non persistita (max_stamina veniva
				# comunque ricalcolato ogni giorno da HumanStaminaIndividualService, current_stamina
				# non aveva ancora un consumatore reale): ora che Rest/Walk la fanno davvero
				# variare, un reload che la azzerasse/reimpostasse al fallback perderebbe stato di
				# gioco reale, stesso motivo di is_pregnant/dependent_child_id sopra.
				"current_stamina": individual.current_stamina,
				"max_stamina": individual.max_stamina,
				# 5 nuovi parametri vitali (2026-09-13, richiesta utente) — STESSO trattamento di
				# current_stamina/max_stamina sopra (persistiti entrambi, non solo il max come
				# max_carry_capacity sotto): oggi nessuna Action li consuma ancora (current_* resta
				# sempre uguale al max appena calcolato), ma la persistenza è predisposta ORA insieme
				# alla dichiarazione dei campi, non rimandata a quando arriverà un vero consumatore —
				# stessa richiesta esplicita già fatta per questo giro. Quando un futuro Action/evento
				# farà davvero variare i current_*, un reload non li perderà silenziosamente.
				# Saccoccia del cibo (2026-09-19): spazio occupato e calorie contenute - la capacita'
				# (food_space_capacity) non e' persistita, la ricalcola HumanCarryCapacityIndividualService.
				"food_space_used": individual.food_space_used,
				"food_calories_held": individual.food_calories_held,
				# Riserva corporea (2026-09-19): solo le calorie attuali, il massimo lo ricalcola
				# HumanCarryCapacityIndividualService.
				"body_calories": individual.body_calories,
				"body_reserve_in_use": individual.body_reserve_in_use,
				"starvation_days": individual.starvation_days,
				"judgment_counters": individual.judgment_counters,
				"judgment_closed": individual.judgment_closed,
				"last_judgment": individual.last_judgment,
				"dehydration_elapsed": individual.dehydration_elapsed,
				"waterskin_water": individual.waterskin_water,
				"thirst_zero_alerted": individual.thirst_zero_alerted,
				"current_thirst": individual.current_thirst,
				"max_thirst": individual.max_thirst,
				"current_health": individual.current_health,
				"max_health": individual.max_health,
				# Condizioni di salute in corso (2026-10-25, HealthConditionService).
				"health_conditions": individual.health_conditions,
				# Postumi permanenti (2026-10-26).
				"permanent_max_health_loss": individual.permanent_max_health_loss,
				# Ferite gravi (2026-12-07, BandFightService.tick_critical).
				"critical_wound_since": individual.critical_wound_since,
				# Contagio (2026-10-25, ContagionService): incubazioni e immunità.
				"incubating_conditions": individual.incubating_conditions,
				"immunities": individual.immunities,
				"current_happiness": individual.current_happiness,
				"max_happiness": individual.max_happiness,
				"current_loyalty": individual.current_loyalty,
				"arrived_day": individual.arrived_day,
				"max_loyalty": individual.max_loyalty,
				"current_faith": individual.current_faith,
				"max_faith": individual.max_faith,
				# 6 nuove skill (2026-09-13, richiesta utente) — nessuna formula base/moltiplicatore
				# dietro (a differenza dei 5 parametri vitali sopra), ma stesso principio "persisti ORA
				# insieme alla dichiarazione, non quando arriverà un consumatore": oggi valgono sempre
				# 0.0 per ogni individuo, ma un futuro reload dopo che una crescita reale le avrà fatte
				# variare non deve perdere silenziosamente quello stato.
				"skill_leadership": individual.skill_leadership,
				"skill_builder": individual.skill_builder,
				"skill_management": individual.skill_management,
				"skill_transporter": individual.skill_transporter,
				"skill_gathering": individual.skill_gathering,
				"skill_cognition": individual.skill_cognition,
				"skill_hunting": individual.skill_hunting,
				"skill_crafting": individual.skill_crafting,
				"skill_ritual": individual.skill_ritual,
				"skill_social": individual.skill_social,
				"skill_medicine": individual.skill_medicine,
				"skill_fishing": individual.skill_fishing,
				"skill_farming": individual.skill_farming,
				"skill_husbandry": individual.skill_husbandry,
				"skill_military": individual.skill_military,
				# Capacità di trasporto (2026-09-08, richiesta utente) — lo zaino è l'unico stato "posseduto"
				# da un individuo che sparirebbe silenziosamente al reload senza persistenza (stesso
				# principio di dependent_child_id sopra: un possesso, non un dato ricalcolabile al volo).
				# max_carry_capacity DELIBERATAMENTE non persistito: ricalcolato ogni giorno da
				# HumanCarryCapacityIndividualService, stesso trattamento che max_stamina aveva PRIMA
				# di questo passo.
				# Zaino multi-risorsa (2026-09-20, richiesta utente): un solo dizionario, nome risorsa ->
				# {"quantity", "decay_fraction"} (quest'ultima, 2026-09-09 Step 3 decadimento, ora per
				# varietà) — sostituisce i tre campi mono-risorsa carried_resource_name/carried_quantity/
				# carried_decay_fraction, che GameLoadService continua a leggere per i salvataggi vecchi.
				"carried_resources": individual.carried_resources.duplicate(true),
				# Corpo in spalla (2026-10-04, cumulo sepolcrale passo 2): individual_id del record DEAD_BODY, -1 = nessuno.
				"carried_body_id": individual.carried_body_id,
				# Cintura degli attrezzi (2026-09-25, richiesta utente): un nome risorsa per slot, "" =
				# vuoto (vedi HumanIndividual.equipped_tools).
				"equipped_tools": Array(individual.equipped_tools),
				# Attrezzi in prestito (2026-10-11, vedi HumanIndividual.borrowed_tools).
				"borrowed_tools": individual.borrowed_tools.duplicate(true),
				# Usi residui per slot (2026-09-26, attrezzi come istanze — vedi HumanIndividual.
				# equipped_tool_uses), parallelo a equipped_tools. Lo zaino sopra porta già le istanze
				# usate dentro le proprie voci ("used_instances"), salvate con il duplicate(true).
				"equipped_tool_uses": Array(individual.equipped_tool_uses),
				# Slot del vestiario (2026-10-11, vedi HumanIndividual.equipped_apparel): un nome per slot ("" = vuoto) e
				# l'istanza intera del capo (consumo e deperimento congelato), parallela.
				"equipped_apparel": Array(individual.equipped_apparel),
				"equipped_apparel_instances": individual.equipped_apparel_instances.duplicate(true),
				# Mezzo da traino (2026-10-23, travois): nome ("" = nessuno) e istanza.
				"towed_resource": individual.towed_resource,
				"towed_instance": individual.towed_instance.duplicate(true),
				# Task/Action in corso (2026-09-08, richiesta utente — "salva anche lo stato della
				# sua action") — null se l'individuo non ha una Task attiva (Rest implicito, vedi
				# HumanIndividualActionService.apply_action), altrimenti l'intera sequenza di step
				# con progresso (vedi TaskPersistenceService.serialize_task): senza, un reload
				# perderebbe qualunque comando Walk/Think/Deposit in corso, tornando tutti gli
				# individui a Rest.
				"current_task": (
					TaskPersistenceService.serialize_task(individual.current_task)
					if individual.current_task != null else null
				),
				# Coda personale di Task sospese (2026-09-13, richiesta utente, struttura dati in
				# preparazione al sistema di interrupt da stamina critica — nessun trigger la popola
				# ancora, quindi oggi è sempre vuota: un Array vuoto si serializza/deserializza
				# comunque correttamente, nessun caso speciale necessario) — STESSO meccanismo di
				# current_task sopra, un elemento serializzato per ciascuna Task in coda, stesso
				# ordine (task_queue.pop_back() legge dalla fine, l'ordine dell'array va preservato).
				"task_queue": task_queue_data,
			})

	# Il testo e il file li fa SaveFileWriter su un altro thread, mentre il gioco va avanti: qui si copia tutto ciò che è
	# ancora un riferimento ai dati vivi (lo stesso per i campi delle macrocelle, copiati sopra). Il resto è costruito qui.
	data["game"] = data["game"].duplicate(true)
	data["world"]["buildings"] = data["world"]["buildings"].duplicate(true)
	if data.has("human"):
		data["human"] = data["human"].duplicate(true)
	SaveFileWriter.write_async(data, file_path)
	# MISURA TEMPORANEA (autosave): da togliere dopo la prova.
	DebugLogging.print_event("[Save misura] thread principale: %d ms" % (Time.get_ticks_msec() - measure_start_msec))


# Appiattisce ogni record di GameData.expired_objects in un Dictionary di soli tipi JSON-nativi —
# serve perché "position" a runtime è un Vector2 vero (vedi GameData), non serializzabile
# direttamente come death_events. Stessa convenzione già in uso per HumanIndividual.position
# (position_x/position_y separati) poco sopra, solo applicata a un Array intero invece che un
# singolo oggetto.
func _expired_objects_to_json(expired_objects: Array[Dictionary]) -> Array:
	var result: Array = []
	for record in expired_objects:
		var position: Vector2 = record["position"]
		var home_macro_coords: Vector2i = record["home_macro_coords"]
		result.append({
			"object_type": record["object_type"],
			"individual_id": record["individual_id"],
			"position_x": position.x,
			"position_y": position.y,
			# Step 6 (2026-09-05) — necessario per il hit-test di selezione, stessa convenzione di
			# home_macro_x/y già usata per HumanIndividual poco sotto.
			"home_macro_x": home_macro_coords.x,
			"home_macro_y": home_macro_coords.y,
			"appeared_at_year": record["appeared_at_year"],
			"appeared_at_day": record["appeared_at_day"],
			# Step 5 (2026-09-05) — Dictionary annidato di soli int/enum (già JSON-nativi, vedi
			# GameData.expired_objects), passato COSÌ COM'È: il suo contenuto è specifico del
			# object_type (oggi solo DEAD_BODY: sex/age_at_death/hair_color/clothing_color) e a
			# questo livello generico non deve saperlo — un futuro BUILDING_RUIN metterebbe altri
			# campi qui dentro senza mai toccare questa funzione.
			"type_specific_data": record["type_specific_data"],
			# Trasporto del corpo (2026-10-04, cumulo sepolcrale passo 2, vedi BodyBurialService): chi lo porta (-1 =
			# a terra), da quale giorno assoluto, i giorni già passati in spalla e il cumulo accanto a cui è stato posato.
			"carried_by_id": int(record.get("carried_by_id", -1)),
			"carried_since_absolute_day": int(record.get("carried_since_absolute_day", 0)),
			"carried_days_total": int(record.get("carried_days_total", 0)),
			"mound_id": int(record.get("mound_id", -1)),
			# Mancata sepoltura già valutata (2026-10-04, GameTimeService._apply_unburied_body_consequences).
			"unburied_applied": bool(record.get("unburied_applied", false)),
			"unburied_warned": bool(record.get("unburied_warned", false)),
		})
	return result


# Villaggi del Folk (2026-10-12): solo identità e centro, gli abitanti si ricavano dagli individui.
func _serialize_villages(folk: Folk) -> Array:
	var result: Array = []
	for village in folk.villages:
		result.append({
			"id": village.id,
			"name": village.name,
			"center_building_id": village.center_building_id,
			# Valori assoluti R/C/P (2026-10-12): chiavi int -> stringhe in JSON.
			"influence_values": village.influence_values,
			# Coesione (2026-10-14).
			"cohesion": village.cohesion,
			# Esperienza militare (2026-12-05).
			"military_experience": village.military_experience,
			# Capo del villaggio (2026-12-08).
			"chief_individual_id": village.chief_individual_id,
			# Candidati dell'elezione in attesa della scelta (2026-12-09).
			"chief_candidate_ids": village.chief_candidate_ids,
			# Capo precedente, per la fiducia ereditaria (2026-12-09).
			"previous_chief_individual_id": village.previous_chief_individual_id,
			# Tradizioni fissate (2026-12-10).
			"traditions": village.traditions,
			# Calendario del capo (2026-12-12).
			"council_frequency_days": village.council_frequency_days,
			"council_leader": village.council_leader,
			"assembly_leader": village.assembly_leader,
			"council_last_call_day": village.council_last_call_day,
			"council_waiting_since": village.council_waiting_since,
			"assembly_last_year": village.assembly_last_year,
			"assembly_waiting_since": village.assembly_waiting_since,
			# Convoca adesso (2026-12-13).
			"convoked_proposal": village.convoked_proposal,
			"convoked_last_day": village.convoked_last_day,
			# Raduno degli abitanti armati (2026-12-13).
			"rally": village.rally,
			"judgment_counters": village.judgment_counters,
			"judgment_closed": village.judgment_closed,
			"revolt_warned": village.revolt_warned,
			"revolt_pending": village.revolt_pending,
			"chief_hut_lost_day": village.chief_hut_lost_day,
			"chief_hut_reminded": village.chief_hut_reminded,
			"chief_election_present_ids": village.chief_election_present_ids,
			"chief_procession": village.chief_procession,
			"cohesion_warning_level": village.cohesion_warning_level,
		})
	return result
