class_name TaskPersistenceService
extends RefCounted

# Serializzazione/deserializzazione di HumanIndividual.current_task per il salvataggio
# (2026-09-08, richiesta utente) — separato da TaskFactory (che costruisce una Task da una
# TaskDefinition ASTRATTA + contesto, un concetto diverso: qui si ricostruisce ESATTAMENTE lo
# stato RUNTIME di una Task già in corso, non si "confeziona" una ricetta). Nessuno stato proprio
# (RefCounted, .new() mai chiamato — solo funzioni statiche, stesso pattern di TaskFactory).
#
# task_name/current_step_index/context/step_descriptions/step_stamina_cost/step_days_elapsed/
# step_happiness_cost (2026-09-13, richiesta utente) sono tutti Dictionary/Array/String/int/float
# già JSON-safe, copiati diretti. Ogni step invece richiede
# di sapere QUALE sottoclasse concreta di Action ricostruire — TaskTypes.ActionType (esteso con
# THINK/UNLOAD apposta per questo, vedi task_types.gd — UNLOAD rinominato da DEPOSIT il 2026-09-09,
# stesso valore intero: nessun save esistente rotto, vedi _action_type_for_step/_build_step) fa da
# chiave, stesso principio già usato da TaskFactory.build_task ma in entrambe le direzioni (qui
# serve anche class->enum, non solo enum->class).
#
# `target` (Action.target, Variant) è coperto GENERICAMENTE: se è un Vector2 (solo WalkAction oggi)
# viene salvato come target_x/target_y (JSON non supporta Vector2 nativamente, stesso trattamento
# già in uso altrove nel progetto — vedi GameSaveService.facing_direction_x/y); se è null (Rest/
# Think/Unload/PickUp) non viene salvato nulla. Qualunque stato interno AGGIUNTIVO di una
# sottoclasse (es. ThinkAction.duration/_elapsed, PickUpAction.target_position/resource_name/
# quantity_to_collect/duration/elapsed) passa da Action.get_save_data()/load_save_data(), non da
# questo file — così una futura Action con un proprio stato non richiede di toccare
# TaskPersistenceService, solo di implementare quei due metodi.
#
# `macro_state` (2026-09-09, richiesta utente, persistenza PickUpAction) — DEVIAZIONE rispetto alla
# firma precedente di deserialize_task/_build_step (prendevano solo `data`/`step_data`): necessaria
# perché PickUpAction.target_position (Vector2i) da solo non identifica una macrocella — serve il
# MacroCellState della cella HOME dell'individuo (stesso riferimento che GameScene._debug_test_two_
# walk_task inietta al momento della costruzione originale, vedi PickUpAction.gd). Non è
# recuperabile da `data` stesso (JSON non trasporta riferimenti a oggetti vivi), quindi il chiamante
# (GameLoadService, che ha già `world` e `individual.home_macro_coords` risolti a questo punto) lo
# risolve e lo inietta — stesso identico principio "chi crea/ricostruisce inietta i riferimenti
# esterni già risolti" già seguito ovunque in questo sistema. null è un valore legittimo (nessun
# MacroCellState risolvibile, es. home_macro_coords invalido) — PickUpAction lo tratta in modo
# difensivo (vedi lì), mai un crash qui.
#
# `world` (2026-09-09, richiesta utente, persistenza UnloadAction ramo fisico) — stesso identico
# principio di `macro_state` sopra: UnloadAction.target_building (Building) non è serializzabile
# per riferimento (JSON non trasporta oggetti vivi), quindi get_save_data() salva solo
# `target_building_id` (vedi unload_action.gd) e qui lo si risolve contro World.buildings, che
# GameLoadService ha già in scope. null è un valore legittimo (building_id non più esistente, es.
# distrutto nel frattempo — non dovrebbe succedere in pratica ma resta una guardia difensiva) — un
# building_id salvato ma non risolvibile è un caso limite accettato, non un errore da segnalare.
# DEVIAZIONE (2026-09-10, richiesta utente — scollegare il ramo di UnloadAction dalla nullità di
# target_building): un target_building_id non risolvibile NON implica più automaticamente il ramo
# pensiero come prima di questo passo — il ramo è deciso da `deposit_kind` (salvato/ricostruito a
# parte, vedi _build_step sotto), un target_building_id sopravvissuto ma non risolvibile con
# deposit_kind RESOURCE lascia semplicemente target_building null nel ramo fisico (guardia difensiva
# in UnloadAction.on_complete, mai un crash — vedi lì).


static func serialize_task(task: Task) -> Dictionary:
	var steps_data: Array = []
	for i in range(task.steps.size()):
		var step := task.steps[i]
		var step_data := {
			"action_type": _action_type_for_step(step),
			"step_description": task.step_descriptions[i] if i < task.step_descriptions.size() else "",
			"stamina_cost": task.step_stamina_cost[i] if i < task.step_stamina_cost.size() else 0.0,
			"days_elapsed": task.step_days_elapsed[i] if i < task.step_days_elapsed.size() else 0.0,
			# happiness_cost (2026-09-13, richiesta utente) — STESSO trattamento di stamina_cost
			# sopra: senza persisterlo, un reload a metà Task azzererebbe silenziosamente il
			# contributo happiness già maturato dagli step precedenti nel futuro log [TASK COST].
			"happiness_cost": task.step_happiness_cost[i] if i < task.step_happiness_cost.size() else 0.0,
		}
		if step.target is Vector2:
			step_data["target_x"] = step.target.x
			step_data["target_y"] = step.target.y
		step_data.merge(step.get_save_data())
		steps_data.append(step_data)
	return {
		"task_name": task.task_name,
		"current_step_index": task.current_step_index,
		"context": task.context,
		"steps": steps_data,
		# interrupt_priority/is_suspendable (2026-09-13, richiesta utente — struttura dati coda
		# personale, in preparazione al sistema di interrupt da stamina critica) — a DIFFERENZA di
		# allowed_age_bands (mai persistito: consultato SOLO al momento di assign_task(), vedi
		# Task.gd), questi due vanno riconsultati CONTINUAMENTE durante l'esecuzione (un interrupt
		# può scattare in qualunque istante, anche dopo un reload) — persistiti qui per non perdere
		# silenziosamente "questa Task di lavoro è sospendibile"/"questa è una Task-bisogno di
		# priorità X" ad ogni salvataggio.
		"interrupt_priority": task.interrupt_priority,
		"is_suspendable": task.is_suspendable,
		# is_idle_activity (2026-09-16, richiesta utente, fix bordo macrocella) — STESSO motivo/
		# STESSO trattamento di interrupt_priority/is_suspendable sopra: un attraversamento di
		# bordo può scattare in qualunque istante futuro, anche dopo un reload, quindi va
		# ricontrollato continuamente, non solo al momento di assign_task().
		"is_idle_activity": task.is_idle_activity,
		"is_urgent": task.is_urgent,
	}


# .get() con default per OGNI campo (2026-09-08) — questo intero sistema di persistenza è nuovo,
# nessun save precedente lo contiene mai: stesso principio già richiesto da CLAUDE.md per campi
# nuovi/opzionali, qui applicato fin dal primo giorno invece che aggiunto in un secondo passo.
# Ritorna una Task vuota (nessuno step) se `data` è vuoto/malformato — il chiamante
# (GameLoadService) decide se assegnarla o meno a individual.current_task in base a "esisteva un
# current_task nel salvataggio" (vedi lì), questa funzione resta pura rispetto a quella decisione.
# Ritorna invece NULL (2026-09-21, richiesta utente) se uno step Build/SetupSite/Clear ha un
# target_building_id che non si risolve più (edificio demolito dopo il salvataggio, o mai caricato):
# ricostruirla con target nullo la lascerebbe bloccata per sempre (BuildAction/SetupSiteAction con
# target null non completano mai) — il chiamante deve scartarla (current_task null / non in coda).
# `macro_state`/`world` — vedi i commenti in testa al file: propagati a _build_step, `macro_state`
# consultato per il solo caso PICKUP e `world` per il solo caso UNLOAD, ignorati per ogni altro
# action_type.
#
# BUGFIX (2026-09-10, richiesta utente — una Task salvata a metà del PRIMO step si "ferma"
# silenziosamente quando raggiunge il secondo, es. Walk→PickUp salvata durante il Walk): PRIMA di
# questo passo, load_save_data() veniva chiamato incondizionatamente su OGNI step ricostruito
# (dentro _build_step, vedi lì), inclusi gli step con indice DIVERSO da current_step_index — sia
# quelli già completati (innocuo, mai più riattivati) sia, soprattutto, quelli FUTURI mai ancora
# attivati nella sessione originale. Per Action con un guard `_restored_from_save` (PickUpAction/
# UnloadAction: activate() ricalcola quantità/durata dinamicamente e salta il ricalcolo se "già
# ripristinato da un save"), questo marcava incorrettamente uno step mai eseguito come "già in
# corso con progresso reale a zero" — quando la Task lo raggiungeva naturalmente più tardi, il suo
# PRIMO vero activate() veniva silenziosamente saltato, lasciandolo bloccato a durata/quantità zero
# (si "completa" istantaneamente senza fare nulla). Ora load_save_data() è chiamato SOLO per lo
# step all'indice current_step_index (l'unico per cui può esistere un progresso reale da
# preservare) — gli step precedenti e successivi restano nel loro stato di default appena
# costruito (_restored_from_save resta false su PickUpAction/UnloadAction), così il loro primo vero
# activate() — quando/se la Task li raggiunge — calcola tutto da zero come dovrebbe. Nessuna
# modifica a PickUpAction/UnloadAction/_build_step: il fix è interamente qui.
static func deserialize_task(data: Dictionary, macro_state: MacroCellState, world: World) -> Task:
	var steps: Array[Action] = []
	var step_descriptions: Array[String] = []
	var step_stamina_cost: Array[float] = []
	var step_days_elapsed: Array[float] = []
	var step_happiness_cost: Array[float] = []
	var current_step_index := int(data.get("current_step_index", 0))
	var raw_steps_data: Array = data.get("steps", [])
	for i in range(raw_steps_data.size()):
		var step_data: Dictionary = raw_steps_data[i]
		var step := _build_step(int(step_data.get("action_type", -1)), step_data, macro_state, world)
		if step == null:
			continue
		# Bersaglio non risolvibile (Build/SetupSite/Clear): scarta l'intera Task — vedi il commento sul
		# valore di ritorno sopra.
		# Un funerale (RiteAction con body_id, 2026-10-04) non ha ancora l'edificio finché il corpo non è sulla lastra.
		var is_pending_funeral: bool = step is RiteAction and (step as RiteAction).body_id != -1
		if (step is BuildAction or step is SetupSiteAction or step is ClearAction or step is ProduceAction or step is RiteAction) and step.get("target_building") == null and not is_pending_funeral:
			push_warning("TaskPersistenceService: task '%s' scartata al caricamento — l'edificio target dello step %d non esiste più." % [
				String(data.get("task_name", "")), i
			])
			return null
		# Solo lo step CORRENTE riceve load_save_data() — vedi BUGFIX sopra. `i` è l'indice
		# nell'array grezzo salvato (data["steps"]), che coincide con l'indice in task.steps al
		# momento del salvataggio (serialize_task itera task.steps con lo stesso indice) — lo skip
		# di uno step null qui sotto non altera questa corrispondenza, dato che action_type
		# sconosciuto/-1 non è un caso reale (push_error in _build_step, non un ramo normale).
		if i == current_step_index:
			step.load_save_data(step_data)
		steps.append(step)
		step_descriptions.append(String(step_data.get("step_description", "")))
		step_stamina_cost.append(float(step_data.get("stamina_cost", 0.0)))
		step_days_elapsed.append(float(step_data.get("days_elapsed", 0.0)))
		step_happiness_cost.append(float(step_data.get("happiness_cost", 0.0)))

	var task := Task.new(steps)
	task.task_name = String(data.get("task_name", ""))
	task.current_step_index = current_step_index
	task.context = data.get("context", {})
	task.step_descriptions = step_descriptions
	task.step_stamina_cost = step_stamina_cost
	task.step_days_elapsed = step_days_elapsed
	task.step_happiness_cost = step_happiness_cost
	# interrupt_priority/is_suspendable — .get() con i default di classe (-1/false, "non è una
	# Task-bisogno"/"non sospendibile"), stesso trattamento di ogni altro campo opzionale in questo
	# file: un save precedente a questi due campi non li conteneva mai, il default resta corretto.
	task.interrupt_priority = int(data.get("interrupt_priority", -1))
	task.is_suspendable = bool(data.get("is_suspendable", false))
	# is_idle_activity — STESSO trattamento .get() con default (false, "non è una task perditempo")
	# di interrupt_priority/is_suspendable sopra.
	task.is_idle_activity = bool(data.get("is_idle_activity", false))
	task.is_urgent = bool(data.get("is_urgent", false))
	return task


# class->enum, verso opposto di TaskFactory.build_task (che fa enum->class) — necessario qui perché
# si parte da un'istanza Action già viva (quella corrente della Task in corso), non da una
# TaskDefinition dichiarativa. push_error + ActionType impossibile (-1, mai un valore enum valido,
# vedi _build_step sotto che lo scarta) invece di far fallire l'intero salvataggio per un solo step
# di tipo sconosciuto.
static func _action_type_for_step(step: Action) -> int:
	# CarryBodyAction PRIMA di WalkAction: ne è una sottoclasse (2026-10-04, cumulo sepolcrale passo 2).
	if step is CarryBodyAction:
		return TaskTypes.ActionType.CARRY_BODY
	if step is PickUpBodyAction:
		return TaskTypes.ActionType.PICKUP_BODY
	if step is PutDownBodyAction:
		return TaskTypes.ActionType.PUT_DOWN_BODY
	if step is FollowIndividualAction:
		return TaskTypes.ActionType.FOLLOW_INDIVIDUAL
	if step is WalkAction:
		return TaskTypes.ActionType.WALK
	if step is RestAction:
		return TaskTypes.ActionType.REST
	if step is ThinkAction:
		return TaskTypes.ActionType.THINK
	if step is UnloadAction:
		return TaskTypes.ActionType.UNLOAD
	if step is PickUpAction:
		return TaskTypes.ActionType.PICKUP
	# SETUP_SITE/CLEAR (2026-09-11, richiesta utente — chiude un gap mai colmato: SETUP_SITE fu
	# aggiunta a TaskTypes.ActionType il 2026-09-10 insieme a SetupSiteAction, ma questa funzione
	# non fu MAI estesa per riconoscerla — un salvataggio a metà SetupSiteAction cadeva nel
	# push_error/-1 sotto, quindi serialize_task scriveva action_type=-1 per quello step e
	# _build_step lo scartava silenziosamente al reload (nessun crash, nessun log visibile — lo
	# step spariva e basta). Aggiunte insieme, stesso schema, ora che CLEAR (ClearAction) arriva a
	# introdurre lo stesso identico bisogno per un secondo tipo.
	if step is SetupSiteAction:
		return TaskTypes.ActionType.SETUP_SITE
	if step is ClearAction:
		return TaskTypes.ActionType.CLEAR
	# BUILD (2026-09-11, richiesta utente — quarto e ultimo step della Build Task, aggiunta insieme
	# al proprio case in _build_step sotto, stesso schema di SETUP_SITE/CLEAR: mai lasciata
	# "temporaneamente" scoperta come accadde per SETUP_SITE al suo debutto).
	if step is BuildAction:
		return TaskTypes.ActionType.BUILD
	# PRODUCE (2026-09-23, richiesta utente — ProduceAction), aggiunta insieme al proprio case in
	# _build_step sotto.
	if step is ProduceAction:
		return TaskTypes.ActionType.PRODUCE
	# LOOK_AROUND (2026-09-12, richiesta utente — Wander Task, aggiunta insieme al proprio case in
	# _build_step sotto, stesso schema di BUILD sopra: mai lasciata "temporaneamente" scoperta).
	if step is LookAroundAction:
		return TaskTypes.ActionType.LOOK_AROUND
	# RETRIEVE (2026-09-12, richiesta utente — RetrieveAction, aggiunta insieme al proprio case in
	# _build_step sotto, stesso schema di LOOK_AROUND sopra: mai lasciata "temporaneamente" scoperta
	# come accadde storicamente per SETUP_SITE al suo debutto).
	if step is RetrieveAction:
		return TaskTypes.ActionType.RETRIEVE
	# RESTOCK_POUCH (2026-09-19, richiesta utente): aggiunta insieme al proprio case in _build_step
	# sotto, stesso schema di RETRIEVE.
	if step is RestockPouchAction:
		return TaskTypes.ActionType.RESTOCK_POUCH
	# RUN/JUMP (2026-09-13, richiesta utente, aggiunte insieme ai propri case in _build_step sotto,
	# stesso schema di RETRIEVE sopra: mai lasciate "temporaneamente" scoperte come accadde
	# storicamente per SETUP_SITE al suo debutto).
	if step is RunAction:
		return TaskTypes.ActionType.RUN
	if step is JumpAction:
		return TaskTypes.ActionType.JUMP
	# APPROACH_PREY/HUNT (2026-09-26, caccia step 2), aggiunte insieme ai propri case in _build_step.
	if step is ApproachPreyAction:
		return TaskTypes.ActionType.APPROACH_PREY
	# AIM/THROW (2026-09-26, mira e tiro separati — sostituiscono HUNT, vedi _build_step per i vecchi salvataggi).
	if step is AimAction:
		return TaskTypes.ActionType.AIM
	if step is ThrowAction:
		return TaskTypes.ActionType.THROW
	if step is RecoverWeaponAction:
		return TaskTypes.ActionType.RECOVER_WEAPON
	if step is ButcherAction:
		return TaskTypes.ActionType.BUTCHER
	if step is DemolishAction:
		return TaskTypes.ActionType.DEMOLISH
	if step is SearchHaulZoneAction:
		return TaskTypes.ActionType.SEARCH_HAUL_ZONE
	if step is PatrolAreaAction:
		return TaskTypes.ActionType.PATROL_AREA
	if step is RiteAction:
		return TaskTypes.ActionType.RITE
	if step is CutAction:
		return TaskTypes.ActionType.CUT
	if step is QuarryAction:
		return TaskTypes.ActionType.QUARRY
	# WAIT_AT_POINT (2026-10-09, WaitAtPointAction, seek_job.tres), aggiunta insieme al proprio case in _build_step.
	if step is WaitAtPointAction:
		return TaskTypes.ActionType.WAIT_AT_POINT
	# WAIT_FOR_SAFETY (2026-10-30, WaitForSafetyAction, flee.tres), aggiunta insieme al proprio case in _build_step.
	if step is WaitForSafetyAction:
		return TaskTypes.ActionType.WAIT_FOR_SAFETY
	# CAPTIVE (2026-12-07, CaptiveAction, captive.tres).
	if step is CaptiveAction:
		return TaskTypes.ActionType.CAPTIVE
	# COMBAT_DUEL (2026-12-07, CombatDuelAction, combat_duel.tres).
	if step is CombatDuelAction:
		return TaskTypes.ActionType.COMBAT_DUEL
	# RALLY (2026-12-13, RallyAction, rally.tres).
	if step is RallyAction:
		return TaskTypes.ActionType.RALLY
	# SHOW_FORCE (2026-12-12, ShowForceAction, show_force.tres).
	if step is ShowForceAction:
		return TaskTypes.ActionType.SHOW_FORCE
	# DRINK (2026-10-30, DrinkAction, drink.tres/emergency_drink.tres), aggiunta insieme al proprio case in _build_step.
	if step is DrinkAction:
		return TaskTypes.ActionType.DRINK
	# FISH (2026-10-31, FishAction, fish.tres), aggiunta insieme al proprio case in _build_step.
	if step is SlaughterAction:
		return TaskTypes.ActionType.SLAUGHTER
	# FILL_JAR (2026-11-06, FillJarAction, fill_jar.tres), aggiunta insieme al proprio case in _build_step.
	if step is FillJarAction:
		return TaskTypes.ActionType.FILL_JAR
	# TAKE_JAR / PUT_JAR (2026-11-06, giare), aggiunte insieme ai propri case in _build_step.
	if step is TakeJarAction:
		return TaskTypes.ActionType.TAKE_JAR
	if step is PutJarAction:
		return TaskTypes.ActionType.PUT_JAR
	# TAKE_TRAP / SET_TRAP (2026-11-07, trappole), aggiunte insieme ai propri case in _build_step.
	if step is TakeTrapAction:
		return TaskTypes.ActionType.TAKE_TRAP
	if step is SetTrapAction:
		return TaskTypes.ActionType.SET_TRAP
	if step is EmptyTrapAction:
		return TaskTypes.ActionType.EMPTY_TRAP
	if step is KeepAnimalAction:
		return TaskTypes.ActionType.KEEP_ANIMAL
	if step is PitDriveAction:
		return TaskTypes.ActionType.PIT_DRIVE
	# TAKE_SEEDS / SOW (2026-11-15, Semina).
	if step is TakeSeedsAction:
		return TaskTypes.ActionType.TAKE_SEEDS
	if step is SowAction:
		return TaskTypes.ActionType.SOW
	if step is ReapAction:
		return TaskTypes.ActionType.REAP
	if step is RetillAction:
		return TaskTypes.ActionType.RETILL
	if step is GateAction:
		return TaskTypes.ActionType.GATE
	if step is TakeAnimalsAction:
		return TaskTypes.ActionType.TAKE_ANIMALS
	if step is PutHalterAction:
		return TaskTypes.ActionType.PUT_HALTER
	# NEGOTIATE (2026-11-29, MerchantNegotiateAction, trade_negotiate.tres), aggiunta insieme al proprio case in _build_step.
	if step is BandTalkAction:
		return TaskTypes.ActionType.BAND_TALK
	if step is MerchantNegotiateAction:
		return TaskTypes.ActionType.NEGOTIATE
	# DELIVER_TO_MERCHANTS (2026-11-29, MerchantDeliverAction, trade_deliver.tres).
	if step is MerchantDeliverAction:
		return TaskTypes.ActionType.DELIVER_TO_MERCHANTS
	# TAKE_ANIMAL_FOR_MERCHANTS (2026-11-29, MerchantTakeAnimalAction, trade_deliver_animal.tres).
	if step is MerchantTakeAnimalAction:
		return TaskTypes.ActionType.TAKE_ANIMAL_FOR_MERCHANTS
	# BEAT_FLAMES (2026-11-28, BeatFlamesAction, extinguish_fire.tres), aggiunta insieme al proprio case in _build_step.
	if step is BeatFlamesAction:
		return TaskTypes.ActionType.BEAT_FLAMES
	# FIRE_WATER (2026-11-28, FireWaterAction), aggiunta insieme al proprio case in _build_step.
	if step is FireWaterAction:
		return TaskTypes.ActionType.FIRE_WATER
	# TAKE_SOUP_INGREDIENTS / COOK_SOUP (2026-11-07, zuppa di casa), aggiunte insieme ai propri case in _build_step.
	if step is TakeSoupIngredientsAction:
		return TaskTypes.ActionType.TAKE_SOUP_INGREDIENTS
	if step is CookSoupAction:
		return TaskTypes.ActionType.COOK_SOUP
	if step is FishAction:
		return TaskTypes.ActionType.FISH
	# REPAIR (2026-10-10, RepairAction, repair.tres), aggiunta insieme al proprio case in _build_step.
	if step is RepairAction:
		return TaskTypes.ActionType.REPAIR
	# INVENTORY (2026-10-11, InventoryAction, inventory.tres), aggiunta insieme al proprio case in _build_step.
	if step is InventoryAction:
		return TaskTypes.ActionType.INVENTORY
	# TALK (2026-10-13, TalkAction, talk.tres), aggiunta insieme al proprio case in _build_step.
	if step is TalkAction:
		return TaskTypes.ActionType.TALK
	# SOCIAL_RITE_ATTEND (2026-10-14, SocialRiteAttendAction), aggiunta insieme al proprio case in _build_step.
	if step is SocialRiteAttendAction:
		return TaskTypes.ActionType.SOCIAL_RITE_ATTEND
	# REMEDY (2026-10-25, RemedyAction, take_remedy.tres), aggiunta insieme al proprio case in _build_step.
	if step is RemedyAction:
		return TaskTypes.ActionType.REMEDY
	push_error("TaskPersistenceService._action_type_for_step: tipo Action sconosciuto (%s)." % step.get_script().get_global_name())
	return -1


# enum->class, stesso principio di TaskFactory.build_task ma senza context_keys (qui il target
# arriva già risolto dentro step_data, non da un Dictionary di contesto esterno). load_save_data()
# NON è più chiamato qui (2026-09-10, BUGFIX — vedi il commento su deserialize_task, l'unico
# chiamante): questa funzione ora si limita a COSTRUIRE lo step con i dati che servono al
# costruttore (target_position/macro_state/resource_name per PICKUP, target_building/deposit_kind
# per UNLOAD, ecc. — questi restano risolti QUI, invariato, perché servono comunque a costruire uno
# step "identico" indipendentemente dal suo indice), mentre load_save_data() — che ripristina
# SOLO il progresso runtime (_elapsed/_duration/...) — è ora responsabilità del chiamante,
# condizionata all'indice dello step.
static func _build_step(action_type: int, step_data: Dictionary, macro_state: MacroCellState, world: World) -> Action:
	var step: Action = null
	match action_type:
		TaskTypes.ActionType.WALK:
			step = WalkAction.new(Vector2(float(step_data.get("target_x", 0.0)), float(step_data.get("target_y", 0.0))))
			# Passo "allontanati" (2026-09-27, WalkAction.is_walk_away) — assente nei salvataggi precedenti.
			(step as WalkAction).is_walk_away = bool(step_data.get("is_walk_away", false))
		TaskTypes.ActionType.REST:
			# rest_multiplier/max_duration_days/ignore_stamina_cap (2026-09-12, esteso 2026-09-16,
			# richiesta utente, Rest Task esplicita) — letti da RestAction.get_save_data (vedi lì),
			# default -1.0/false per compatibilità con save precedenti a questi due campi (nessun
			# tetto/nessuna modalità "per piacere" per una Task salvata prima di questa estensione),
			# stesso trattamento di tool_multiplier per BUILD sotto.
			step = RestAction.new(
				float(step_data.get("rest_multiplier", 1.0)),
				float(step_data.get("max_duration_days", -1.0)),
				bool(step_data.get("ignore_stamina_cap", false))
			)
		TaskTypes.ActionType.THINK:
			step = ThinkAction.new(float(step_data.get("duration", 0.0)))
		TaskTypes.ActionType.UNLOAD:
			var target_building: Building = null
			if step_data.has("target_building_id"):
				target_building = _find_building_by_id(world, int(step_data["target_building_id"]))
			# deposit_kind letto qui PRIMA della costruzione, stesso trattamento di
			# target_building_id sopra (2026-09-10, richiesta utente — scollegare il ramo di
			# UnloadAction dalla nullità di target_building: il discriminatore va ora persistito e
			# ricostruito esplicitamente, non più deducibile dalla presenza di target_building_id —
			# vedi UnloadAction.get_save_data). Default THOUGHT per compatibilità con save più vecchi
			# salvati prima di questo campo.
			var deposit_kind: UnloadAction.DepositKind = int(step_data.get("deposit_kind", UnloadAction.DepositKind.THOUGHT))
			# unequip_slot_index (2026-09-25, modalità "cintura"): -1 per i save precedenti.
			# unequip_apparel (2026-10-11, vestiario): false per i save precedenti.
			step = UnloadAction.new(
				target_building, deposit_kind, int(step_data.get("unequip_slot_index", -1)), bool(step_data.get("unequip_apparel", false))
			)
			# Cambio stagionale del guardaroba (2026-10-22): assente nei save precedenti.
			(step as UnloadAction).replace_with_apparel = String(step_data.get("replace_with_apparel", ""))
			# planned_resources (2026-09-27): vuoto per i save precedenti = scarico mai saltato, come prima.
			for planned_name in step_data.get("planned_resources", []):
				(step as UnloadAction).planned_resources.append(String(planned_name))
			# only_preferred_resources (2026-10-02): false per i save precedenti = deposita tutto, come prima.
			(step as UnloadAction).only_preferred_resources = bool(step_data.get("only_preferred_resources", false))
			# preferred_destination (2026-10-13): "" per i save precedenti = filtro di prima.
			(step as UnloadAction).preferred_destination = String(step_data.get("preferred_destination", ""))
			# planned_quantities (2026-10-19): vuoto per i save precedenti = nessun tetto.
			var planned_quantities: Dictionary = step_data.get("planned_quantities", {})
			for planned_name in planned_quantities.keys():
				(step as UnloadAction).planned_quantities[String(planned_name)] = int(planned_quantities[planned_name])
		TaskTypes.ActionType.PICKUP:
			var pickup_target := Vector2i(
				int(step_data.get("target_position_x", 0)), int(step_data.get("target_position_y", 0))
			)
			# quantity_requested (2026-09-18, richiesta utente) — .get() con default -1 per
			# compatibilità coi save precedenti a questo campo (nessuno di quei save può aver mai
			# avuto un tetto scelto dal player, quindi -1 "nessun tetto" è sempre il valore corretto).
			# criterion_kind/criterion_category (2026-09-20, zaino multi-risorsa) — .get() con default NAME/-1 per
			# i salvataggi precedenti (una raccolta di UNA risorsa per nome, il comportamento di sempre).
			step = PickUpAction.new(
				pickup_target, macro_state, String(step_data.get("resource_name", "pebble")),
				int(step_data.get("quantity_requested", -1)),
				int(step_data.get("criterion_kind", PickUpAction.CriterionKind.NAME)), int(step_data.get("criterion_category", -1)),
				int(step_data.get("source_kind", PickUpAction.SourceKind.TERRAIN))
			)
			# Risorse ammesse della raccolta in una WorkArea (2026-09-27): assenti nei salvataggi precedenti = nessuna restrizione.
			for restricted_name in step_data.get("restricted_names", []):
				(step as PickUpAction).restricted_names.append(String(restricted_name))
		TaskTypes.ActionType.SETUP_SITE:
			# 1 argomento (target_building: Building), stesso schema di UNLOAD sopra per risolvere il
			# riferimento — GAP CHIUSO (2026-09-11, vedi nota su _action_type_for_step): prima d'ora
			# questo case non esisteva affatto, quindi SETUP_SITE non arrivava mai qui (scartato prima,
			# in _action_type_for_step). SetupSiteAction.get_save_data() scrive già "target_building_id"
			# da quando fu introdotta (2026-09-10) — era pronta per questo, semplicemente mai collegata.
			var setup_site_building: Building = null
			if step_data.has("target_building_id"):
				setup_site_building = _find_building_by_id(world, int(step_data["target_building_id"]))
			step = SetupSiteAction.new(setup_site_building)
		TaskTypes.ActionType.CLEAR:
			# 3 argomenti, stesso ordine di ClearAction._init(target_building, macro_state,
			# is_currently_grass) — DEVIAZIONE rispetto a PICKUP sopra: qui NON si riusa il parametro
			# `macro_state` di questa funzione (quello è la macrocella HOME dell'individuo, risolto da
			# GameLoadService — vedi commento in testa al file), perché la macrocella rilevante per
			# ClearAction è quella OSPITANTE il cantiere (target_building.macro_x/macro_y), che
			# potrebbe in teoria non coincidere (stesso limite architetturale noto di
			# GameScene._start_building_task_at — oggi coincidono sempre in pratica, ma questa
			# ricostruzione resta corretta anche se smettessero di farlo). Risolta contro World.
			# get_cell_state_at, `world` già disponibile qui (stesso `world` usato da UNLOAD sopra per
			# _find_building_by_id).
			var clear_target_building: Building = null
			if step_data.has("target_building_id"):
				clear_target_building = _find_building_by_id(world, int(step_data["target_building_id"]))
			var clear_macro_state: MacroCellState = null
			if clear_target_building != null and world != null:
				clear_macro_state = world.get_cell_state_at(clear_target_building.macro_x, clear_target_building.macro_y)
			step = ClearAction.new(
				clear_target_building, clear_macro_state, step_data.get("is_currently_grass", false)
			)
		TaskTypes.ActionType.BUILD:
			# 2 argomenti (target_building, tool_multiplier), stesso schema di
			# SETUP_SITE sopra per il riferimento + BuildAction.get_save_data per il moltiplicatore
			# (2026-09-11, quarto e ultimo step della Build Task). Nessun progresso da ripristinare
			# qui (labor_accumulated vive su Building.construction_progress, già ricostruito per
			# intero da GameLoadService — vedi BuildAction.gd, non richiede load_save_data()).
			var build_target_building: Building = null
			if step_data.has("target_building_id"):
				build_target_building = _find_building_by_id(world, int(step_data["target_building_id"]))
			# skill_multiplier dei save precedenti ignorato (2026-09-27): la skill si legge da SkillEffectService.
			step = BuildAction.new(
				build_target_building,
				float(step_data.get("tool_multiplier", 1.0))
			)
		TaskTypes.ActionType.PRODUCE:
			# 4 argomenti (target_building, resource_name, tool_multiplier, quantity), stesso
			# schema di BUILD sopra (2026-09-23, ProduceAction). Nessun progresso da ripristinare qui:
			# labor_accumulated vive su Building.production_progress, già ricaricato da GameLoadService.
			var produce_target_building: Building = null
			if step_data.has("target_building_id"):
				produce_target_building = _find_building_by_id(world, int(step_data["target_building_id"]))
			# "quantity" (2026-09-24) default 1 per i save precedenti; produced_count arriva da
			# ProduceAction.load_save_data.
			# skill_multiplier dei save precedenti ignorato (2026-09-27): la skill si legge da SkillEffectService.
			step = ProduceAction.new(
				produce_target_building,
				String(step_data.get("resource_name", "")),
				float(step_data.get("tool_multiplier", 1.0)),
				int(step_data.get("quantity", 1))
			)
			# Ordini separati (2026-10-04): chiave dell'ordine dell'edificio, "" per i save precedenti.
			(step as ProduceAction).order_key = String(step_data.get("order_key", ""))
		TaskTypes.ActionType.LOOK_AROUND:
			# Nessun argomento — LookAroundAction._init non prende parametri (2026-09-12, richiesta
			# utente, Wander Task). elapsed/i due flag di cambio direzione arrivano da load_save_data
			# (chiamato dal chiamante SOLO se questo è lo step corrente, vedi deserialize_task sopra),
			# non da qui.
			step = LookAroundAction.new()
		TaskTypes.ActionType.RETRIEVE:
			# 3 argomenti (target_building, resource_name, quantity_requested), stesso schema di
			# UNLOAD/SETUP_SITE sopra per risolvere il riferimento all'edificio (2026-09-12, richiesta
			# utente, RetrieveAction). Nessun progresso da ripristinare qui oltre quantity_to_retrieve/
			# duration/elapsed/total_stamina_cost (arrivano da load_save_data, chiamato dal chiamante
			# SOLO se questo è lo step corrente, vedi deserialize_task sopra).
			var retrieve_target_building: Building = null
			if step_data.has("target_building_id"):
				retrieve_target_building = _find_building_by_id(world, int(step_data["target_building_id"]))
			step = RetrieveAction.new(
				retrieve_target_building,
				String(step_data.get("resource_name", "")),
				int(step_data.get("quantity_requested", 0)),
				# equip_slot_index (2026-09-25, modalità "cintura"): -1 per i save precedenti.
				int(step_data.get("equip_slot_index", -1)),
				# Consegna dopo la produzione (2026-09-26): false per i save precedenti.
				bool(step_data.get("deliver_to_warehouse", false)),
				# Rifornimento di un cantiere (2026-09-29, MaterialSupplyService): false per i save precedenti.
				bool(step_data.get("material_supply", false)),
				_find_building_by_id(world, int(step_data.get("supply_target_building_id", -1))),
				# Carico misto (2026-12-12): false per i save precedenti.
				bool(step_data.get("mixed_load", false))
			)
			(step as RetrieveAction).abort_if_load_empty = bool(step_data.get("abort_if_load_empty", false))
		TaskTypes.ActionType.RESTOCK_POUCH:
			# 1 argomento (target_building), risolto per id come per RETRIEVE/UNLOAD. Il progresso (scelta,
			# durata, trascorso) arriva da RestockPouchAction.load_save_data, chiamato dal chiamante SOLO se
			# questo e' lo step corrente.
			var restock_target_building: Building = null
			if step_data.has("target_building_id"):
				restock_target_building = _find_building_by_id(world, int(step_data["target_building_id"]))
			# Sorgente (2026-09-26, rifornirsi dal proprio zaino): BUILDING per i save precedenti.
			step = RestockPouchAction.new(restock_target_building, int(step_data.get("source_kind", RestockPouchAction.SourceKind.BUILDING)))
			# Qui e non in load_save_data: un pasto ancora da fare non è lo step corrente (false per i save precedenti).
			(step as RestockPouchAction).inline_meal = bool(step_data.get("inline_meal", false))
		TaskTypes.ActionType.RUN:
			# 1 argomento (target: Vector2), stesso schema di WALK sopra (target_x/target_y già
			# coperti genericamente da serialize_task, vedi la nota in testa al file).
			step = RunAction.new(Vector2(float(step_data.get("target_x", 0.0)), float(step_data.get("target_y", 0.0))))
		TaskTypes.ActionType.JUMP:
			# Nessun argomento — JumpAction._init non prende parametri (2026-09-13, richiesta
			# utente). _duration/_jump_count/elapsed/jumps_triggered arrivano da load_save_data
			# (chiamato dal chiamante SOLO se questo è lo step corrente, vedi deserialize_task sopra) —
			# senza quella chiamata l'istanza fresca qui tiene i valori appena tirati a caso dal
			# proprio _init, corretto per uno step non ancora raggiunto.
			step = JumpAction.new()
		TaskTypes.ActionType.APPROACH_PREY, TaskTypes.ActionType.HUNT:
			# 3 argomenti (prey_id, prey_species, prey_macro_coords) da get_save_data dei due step
			# (2026-09-26, caccia step 2). La preda non si risolve qui: resta un id, ritrovato nel registro
			# degli individui vivi (AnimalGroupRenderer.find_live_individual) quando la sua cella è viva —
			# GameScene._activate_hunt_prey_cells la attiva prima del primo tick dopo il caricamento.
			var prey_id := int(step_data.get("prey_id", 0))
			var prey_species := String(step_data.get("prey_species", ""))
			var prey_macro := Vector2i(int(step_data.get("prey_macro_x", 0)), int(step_data.get("prey_macro_y", 0)))
			if action_type == TaskTypes.ActionType.APPROACH_PREY:
				step = ApproachPreyAction.new(prey_id, prey_species, prey_macro)
			else:
				# HUNT: salvataggio precedente alla separazione di mira e tiro (2026-09-26) — ricostruito come
				# ThrowAction sullo stesso bersaglio: il lancio verifica la gittata e, se la preda è lontana,
				# la caccia torna ad avvicinarsi da sé.
				step = ThrowAction.new(CombatTarget.from_save_data(step_data))
		TaskTypes.ActionType.AIM, TaskTypes.ActionType.THROW:
			# Bersaglio da CombatTarget.to_save_data (tipo, id, etichetta, macrocella) più la categoria
			# dell'arma; il progresso della mira arriva da AimAction.load_save_data (solo step corrente).
			var saved_target := CombatTarget.from_save_data(step_data)
			var weapon_category: TaskTypes.ToolCategory = int(step_data.get("weapon_category", TaskTypes.ToolCategory.HUNTING))
			if action_type == TaskTypes.ActionType.AIM:
				step = AimAction.new(saved_target, weapon_category)
			else:
				step = ThrowAction.new(saved_target, weapon_category)
		TaskTypes.ActionType.BUTCHER:
			# Mucchio (macrocella, microcella) e id della carcassa; durata e progresso arrivano da
			# ButcherAction.load_save_data (solo step corrente).
			step = ButcherAction.new(
				Vector2i(int(step_data.get("pile_macro_x", 0)), int(step_data.get("pile_macro_y", 0))),
				Vector2i(int(step_data.get("pile_micro_x", 0)), int(step_data.get("pile_micro_y", 0))),
				int(step_data.get("carcass_id", -1))
			)
		TaskTypes.ActionType.SEARCH_HAUL_ZONE:
			# Nessun dato proprio (2026-09-27): la zona è nel context della Task, salvato con lei.
			step = SearchHaulZoneAction.new()
		TaskTypes.ActionType.PATROL_AREA:
			# Solo la zona (2026-10-01); i giorni senza catture sono nel context della Task
			# (HuntZoneService.CONTEXT_UNSIGHTED_DAYS e CONTEXT_CAPTURE_CLOCK_STARTED), salvati con lei.
			step = PatrolAreaAction.new(int(step_data.get("work_area_id", -1)))
		TaskTypes.ActionType.DEMOLISH:
			# Solo l'edificio: il progresso vive su Building.construction_progress (vedi DemolishAction).
			var demolish_target_building: Building = null
			if step_data.has("target_building_id"):
				demolish_target_building = _find_building_by_id(world, int(step_data["target_building_id"]))
			step = DemolishAction.new(demolish_target_building)
		TaskTypes.ActionType.RITE:
			# Edificio e rito (2026-10-02); il tempo già celebrato lo ripristina RiteAction.load_save_data.
			var rite_target_building: Building = null
			if step_data.has("target_building_id"):
				rite_target_building = _find_building_by_id(world, int(step_data["target_building_id"]))
			step = RiteAction.new(rite_target_building, String(step_data.get("rite_id", "")), int(step_data.get("body_id", -1)))
		TaskTypes.ActionType.CUT:
			# Solo la pianta (2026-10-04): il lavoro già fatto vive su MacroCellState.cut_work_progress (vedi CutAction).
			var cut_object_type: GameTypes.WorldObjectType = int(step_data.get("cut_object_type", GameTypes.WorldObjectType.TREE))
			step = CutAction.new(
				Vector2i(int(step_data.get("cut_macro_x", 0)), int(step_data.get("cut_macro_y", 0))), cut_object_type,
				Vector3i(int(step_data.get("cut_x", 0)), int(step_data.get("cut_y", 0)), int(step_data.get("cut_i", 0)))
			)
		TaskTypes.ActionType.QUARRY:
			# Solo il bersaglio (2026-10-05): il lavoro già fatto vive su MacroCellState.cut_work_progress (vedi QuarryAction).
			# Senza fonte (salvataggi precedenti al 2026-11-04) è una roccia.
			step = QuarryAction.new(
				Vector2i(int(step_data.get("quarry_macro_x", 0)), int(step_data.get("quarry_macro_y", 0))),
				Vector2i(int(step_data.get("quarry_x", 0)), int(step_data.get("quarry_y", 0))),
				String(step_data.get("quarry_source", ExtractionSourceService.SOURCE_ROCK))
			)
		TaskTypes.ActionType.REPAIR:
			# Solo l'edificio: il progresso è Building.current_durability (vedi RepairAction).
			var repair_target_building: Building = null
			if step_data.has("target_building_id"):
				repair_target_building = _find_building_by_id(world, int(step_data["target_building_id"]))
			step = RepairAction.new(repair_target_building)
		TaskTypes.ActionType.INVENTORY:
			# L'edificio; durata ed elapsed arrivano da load_save_data (solo per lo step corrente).
			var inventory_building: Building = null
			if step_data.has("target_building_id"):
				inventory_building = _find_building_by_id(world, int(step_data["target_building_id"]))
			step = InventoryAction.new(inventory_building)
		TaskTypes.ActionType.WAIT_AT_POINT:
			# Tetto dell'attesa; il tempo trascorso arriva da load_save_data (solo per lo step corrente).
			step = WaitAtPointAction.new(float(step_data.get("max_wait_days", -1.0)))
		TaskTypes.ActionType.DRINK:
			# Nessun argomento; il tempo trascorso da load_save_data.
			step = DrinkAction.new()
		TaskTypes.ActionType.SLAUGHTER:
			step = SlaughterAction.new(int(step_data.get("animal_id", -1)))
		TaskTypes.ActionType.FILL_JAR:
			# Nessun argomento; il tempo trascorso da load_save_data.
			step = FillJarAction.new()
		TaskTypes.ActionType.TAKE_JAR:
			# L'edificio per id; il tempo trascorso da load_save_data.
			step = TakeJarAction.new(_find_building_by_id(world, int(step_data.get("jar_building_id", -1))))
		TaskTypes.ActionType.PUT_JAR:
			step = PutJarAction.new(_find_building_by_id(world, int(step_data.get("jar_building_id", -1))))
		TaskTypes.ActionType.TAKE_TRAP:
			# L'edificio per id; il tempo trascorso da load_save_data.
			step = TakeTrapAction.new(_find_building_by_id(world, int(step_data.get("trap_building_id", -1))))
		TaskTypes.ActionType.SET_TRAP:
			step = SetTrapAction.new()
		TaskTypes.ActionType.PIT_DRIVE:
			step = PitDriveAction.new()
		TaskTypes.ActionType.TAKE_SEEDS:
			step = TakeSeedsAction.new(_find_building_by_id(world, int(step_data.get("seed_building_id", -1))))
		TaskTypes.ActionType.SOW:
			# Il terreno nel costruttore: serve anche quando lo step non è il corrente.
			step = SowAction.new(_find_building_by_id(world, int(step_data.get("sow_garden_id", -1))))
		TaskTypes.ActionType.REAP:
			step = ReapAction.new(_find_building_by_id(world, int(step_data.get("reap_garden_id", -1))))
		TaskTypes.ActionType.RETILL:
			step = RetillAction.new(_find_building_by_id(world, int(step_data.get("retill_garden_id", -1))))
		TaskTypes.ActionType.GATE:
			step = GateAction.new(_find_building_by_id(world, int(step_data.get("gate_building_id", -1))))
		TaskTypes.ActionType.EMPTY_TRAP:
			# La trappola della tappa (giro delle trappole, 2026-11-07) nel costruttore: load_save_data vale solo per lo step corrente.
			step = EmptyTrapAction.new(int(step_data.get("trap_id", 0)))
		TaskTypes.ActionType.KEEP_ANIMAL:
			# Tettoia per id e animali in braccio nel costruttore (servono anche agli step non correnti, per i posti prenotati).
			step = KeepAnimalAction.new(_find_building_by_id(world, int(step_data.get("keep_building_id", -1))),
				step_data.get("keep_entries", []))
		TaskTypes.ActionType.FIRE_WATER:
			# Attingi o getta; tempo trascorso da load_save_data, acqua e segnali nel context della Task.
			step = FireWaterAction.new(bool(step_data.get("is_throw", false)))
		TaskTypes.ActionType.DELIVER_TO_MERCHANTS:
			# Durata nel costruttore; tempo trascorso da load_save_data. La carovana è nel context della Task.
			step = MerchantDeliverAction.new(float(step_data.get("max_days", MerchantVisitService.DELIVER_DAYS)))
		TaskTypes.ActionType.TAKE_ANIMAL_FOR_MERCHANTS:
			# Edificio per id nel costruttore; tempo e presa da load_save_data (l'animale è nel context della Task).
			step = MerchantTakeAnimalAction.new(int(step_data.get("trade_animal_building_id", -1)),
				bool(step_data.get("trade_animal_halter", false)))
		TaskTypes.ActionType.NEGOTIATE:
			# Durata nel costruttore; tempo trascorso da load_save_data. La carovana è nel context della Task.
			step = MerchantNegotiateAction.new(float(step_data.get("max_days", MerchantVisitService.NEGOTIATE_DAYS)))
		TaskTypes.ActionType.BAND_TALK:
			# Durata nel costruttore; tempo trascorso da load_save_data. La banda è nel context della Task.
			step = BandTalkAction.new(float(step_data.get("max_days", BandTalkService.TALK_DAYS)))
		TaskTypes.ActionType.BEAT_FLAMES:
			# Tetto dell'attesa nel costruttore; tempo trascorso da load_save_data. L'edificio è nel context della Task.
			step = BeatFlamesAction.new(float(step_data.get("max_days", FirefightingService.MAX_FIGHT_DAYS)))
		TaskTypes.ActionType.PUT_HALTER:
			# L'imbuto per id nel costruttore; tempo da load_save_data.
			step = PutHalterAction.new(int(step_data.get("trap_id", -1)), int(step_data.get("led_id", -1)),
				int(step_data.get("animal_id", -1)))
		TaskTypes.ActionType.TAKE_ANIMALS:
			# Tettoia per id nel costruttore; tempo e animali presi da load_save_data.
			step = TakeAnimalsAction.new(_find_building_by_id(world, int(step_data.get("transfer_shelter_id", -1))))
		TaskTypes.ActionType.TAKE_SOUP_INGREDIENTS:
			# Magazzino per id (quello che manca è nel context della Task); il tempo da load_save_data.
			step = TakeSoupIngredientsAction.new(_find_building_by_id(world, int(step_data.get("soup_building_id", -1))))
		TaskTypes.ActionType.COOK_SOUP:
			step = CookSoupAction.new(
				_find_building_by_id(world, int(step_data.get("soup_house_id", -1))), step_data.get("soup_ingredients", {})
			)
		TaskTypes.ActionType.FISH:
			# La microcella del ruscello; il tempo del tentativo in corso da load_save_data.
			step = FishAction.new(
				Vector2i(int(step_data.get("fish_macro_x", 0)), int(step_data.get("fish_macro_y", 0))),
				Vector2i(int(step_data.get("fish_x", 0)), int(step_data.get("fish_y", 0)))
			)
		TaskTypes.ActionType.CAPTIVE:
			# Nessun argomento: chi tiene il rapito si ritrova dalla banda salvata.
			step = CaptiveAction.new()
		TaskTypes.ActionType.COMBAT_DUEL:
			# Nessun argomento: il razziatore si ritrova dalla banda salvata (context del compito).
			step = CombatDuelAction.new()
		TaskTypes.ActionType.RALLY:
			# Niente argomenti: villaggio e posto dal context della Task.
			step = RallyAction.new()
		TaskTypes.ActionType.SHOW_FORCE:
			# Tetto nel costruttore; tempo trascorso da load_save_data. La banda è nel context della Task.
			step = ShowForceAction.new(float(step_data.get("max_days", BandShowForceService.MAX_DAYS)))
		TaskTypes.ActionType.WAIT_FOR_SAFETY:
			# Tetto dell'attesa; il tempo trascorso da load_save_data. Dopo un caricamento il pericolo non c'è più (le visite
			# non si salvano): l'attesa finisce al tetto.
			step = WaitForSafetyAction.new(float(step_data.get("max_wait_days", DangerFleeService.DEFAULT_MAX_WAIT_DAYS)))
		TaskTypes.ActionType.TALK:
			# Nessun argomento: il partner è nel context della Task, attesa e conversazione da load_save_data.
			step = TalkAction.new()
		TaskTypes.ActionType.REMEDY:
			# Edificio per id (assente = zaino) e sorgente; il nome del rimedio è nel context, il tempo da load_save_data.
			step = RemedyAction.new(
				_find_building_by_id(world, int(step_data.get("target_building_id", -1))),
				int(step_data.get("source_kind", RemedyAction.SourceKind.BUILDING)),
				int(step_data.get("mode", RemedyAction.Mode.USE))
			)
		TaskTypes.ActionType.SOCIAL_RITE_ATTEND:
			# Solo l'edificio: lo stato del rito è in GameData.active_social_rites.
			# Numero del rito (2026-10-24): -1 per i salvataggi precedenti (vale per qualunque rito, come prima).
			step = SocialRiteAttendAction.new(
				_find_building_by_id(world, int(step_data.get("target_building_id", -1))), int(step_data.get("rite_uid", -1))
			)
		TaskTypes.ActionType.PICKUP_BODY:
			step = PickUpBodyAction.new(int(step_data.get("body_id", -1)))
		TaskTypes.ActionType.CARRY_BODY:
			step = CarryBodyAction.new(int(step_data.get("body_id", -1)), int(step_data.get("target_building_id", -1)))
			step.target = Vector2(float(step_data.get("target_x", 0.0)), float(step_data.get("target_y", 0.0)))
		TaskTypes.ActionType.PUT_DOWN_BODY:
			step = PutDownBodyAction.new(int(step_data.get("body_id", -1)))
		TaskTypes.ActionType.FOLLOW_INDIVIDUAL:
			# Il riferimento alla task della guida non si salva: lo step si riaggancia per nome (keeper_task_name).
			step = FollowIndividualAction.new(
				int(step_data.get("guide_id", -1)), int(step_data.get("building_id", -1)), String(step_data.get("keeper_task_name", "")),
				null, int(step_data.get("queue_order", -1))
			)
		TaskTypes.ActionType.RECOVER_WEAPON:
			# Arma a terra (vive solo in questo step), esito del tiro e bersaglio; il punto di caduta è in
			# Task.context (HuntService.CONTEXT_WEAPON_DROP), ripristinato con il resto del context.
			step = RecoverWeaponAction.new(
				String(step_data.get("weapon_name", "")), int(step_data.get("weapon_uses", 0)),
				CombatTarget.from_save_data(step_data), bool(step_data.get("prey_killed", false))
			)
		_:
			push_error("TaskPersistenceService._build_step: action_type %d non supportato." % action_type)
			return null
	return step


# Scansione lineare di World.buildings (stesso pattern già in uso in GameScene._debug_test_daydream_
# task per trovare lo Pebble Circle) — nessun indice per id costruito apposta: il numero di edifici
# resta piccolo per ora, non vale la complessità di un Dictionary id->Building mantenuto a parte.
# null se non trovato (world null, o building_id di un edificio non più esistente) — UnloadAction
# tratta target_building null come ramo pensiero, mai un crash qui.
static func _find_building_by_id(world: World, building_id: int) -> Building:
	if world == null:
		return null
	for building in world.buildings:
		if building.id == building_id:
			return building
	return null
