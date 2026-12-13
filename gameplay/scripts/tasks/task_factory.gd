class_name TaskFactory

# Fabbrica statica (2026-09-07, richiesta utente, riorganizzazione Action/Task) — nessuno stato,
# un solo metodo statico: non serve nemmeno un'istanza (a differenza dei *Service stateless del
# progetto, che restano RefCounted con .new() per uniformità con gli altri — qui non c'è nulla da
# uniformare, è una pura funzione). Costruisce una Task RUNTIME (Task.gd) a partire da una
# TaskDefinition ASTRATTA (task_definition.gd) + un Dictionary di contesto concreto: per ogni
# TaskStepDefinition (task_step_definition.gd) istanzia l'Action concreta giusta secondo
# action_type, passandole gli argomenti letti da context tramite context_keys, nell'ordine
# dichiarato lì (vedi task_step_definition.gd).

# Supporta WALK, REST, THINK, PICKUP, SETUP_SITE, CLEAR, BUILD, LOOK_AROUND, RETRIEVE, UNLOAD in
# questo passo (2026-09-10, richiesta utente — estensione per haul_resource: aggiunti THINK/PICKUP
# allo schema WALK/REST preesistente, poi SETUP_SITE per la prima porzione della Build Task, poi
# CLEAR (2026-09-11) per il terzo step, poi BUILD (2026-09-11, stesso giorno) per il quarto e
# ultimo, poi RETRIEVE/UNLOAD (2026-09-12, Transport Task) — stesso principio di dispatch
# eterogeneo per-tipo già usato da TaskPersistenceService._build_step, sorgente diversa — lì un
# Dictionary a chiavi fisse per tipo, qui context_keys+context). haul_resource costruita da questa
# factory produce solo i primi due step [Walk, PickUp] — il resto della catena (ricerca magazzino/
# Unload/cammina-via) continua a crescere a runtime via Task.append_steps, invariato (vedi
# HumanIndividualActionService); build.tres invece produce oggi la Build Task COMPLETA [Walk,
# SetupSite, Clear, Build], transport.tres la Transport Task COMPLETA [Walk, Retrieve, Walk,
# Unload] — nessuno step residuo fuori scope per queste due Task.
#
# UNLOAD GAP CHIUSO (2026-09-12, richiesta utente, Transport Task) — PRIMA di questo passo il case
# UNLOAD non esisteva affatto qui ("UNLOAD resta FUORI SCOPE", commento storico): ogni UnloadAction
# nasceva SOLO a runtime (accodata dinamicamente via Task.append_steps, vedi
# HumanIndividualActionService._handle_pending_warehouse_search/_handle_pending_thought_target_
# search) o costruita a mano nei debug hook/comandi diretti di GameScene, mai tramite una vera
# TaskDefinition. Il case sotto fissa SEMPRE deposit_kind a RESOURCE (mai letto da un secondo
# context_keys): l'unico caso in cui una TaskDefinition.tres ha senso di dichiarare esplicitamente
# uno step UNLOAD è il deposito FISICO di una risorsa già in spalla (es. Transport Task) — il ramo
# PENSIERO (THOUGHT) resta sempre e solo costruito dinamicamente a runtime, nessuna TaskDefinition
# ne ha bisogno oggi (daydreaming.tres si ferma a [Walk, Think], il resto cresce a runtime).
#
# REST non richiede un target (RestAction non ne ha uno, vedi RestAction.gd)
# ma accetta un rest_multiplier OPZIONALE da context_keys[0] (2026-09-12, richiesta utente — Rest
# Task esplicita, rest.tres: [Walk, Rest con moltiplicatore] — vedi il case REST sotto). Aggiungere qui un nuovo case
# per ogni futuro ActionType quando arriverà la sua Action concreta — non prima, per non gestire
# azioni che non esistono ancora.
static func build_task(definition: TaskDefinition, context: Dictionary) -> Task:
	var steps: Array[Action] = []
	# step_descriptions (2026-09-07) — array PARALLELO a steps (stesso indice), copiato da
	# TaskStepDefinition.step_description: vedi Task.get_activity_description, il consumatore.
	# Un "" per ogni step SALTATO (context_keys insufficienti/ActionType non supportato, vedi i
	# push_error sotto) manterrebbe l'allineamento indice-per-indice con `steps` rotto altrimenti —
	# ma quei casi sono già errori di configurazione segnalati a parte, non un caso normale da
	# gestire con eleganza qui.
	var step_descriptions: Array[String] = []
	# consumed_context_keys (2026-09-10, richiesta utente — pulizia automatica del context, prima
	# delegata al chiamante via un context.erase() manuale in GameScene._assign_pickup_task) —
	# accumula, per OGNI TaskStepDefinition di questa definition (costruita con successo o scartata
	# per errore di configurazione: vedi sotto), le chiavi dichiarate nel suo context_keys. A fine
	# funzione queste chiavi vengono rimosse da `context` PRIMA di assegnarlo a task.context, così i
	# valori usati SOLO per costruire gli step (es. MacroCellState, Vector2/Vector2i — mai JSON-safe,
	# vedi TaskPersistenceService per la stessa nota su Action.target) non restano appesi a
	# task.context per tutta la vita della Task, a rischio di corrompere un salvataggio a metà Task.
	# Include ANCHE le chiavi di uno step scartato (context mancante/ActionType non supportato): quelle
	# chiavi non sono comunque mai finite in `context` con successo in quel caso (altrimenti lo step
	# non sarebbe stato scartato), quindi un erase() su una chiave assente più sotto è un no-op
	# innocuo — più semplice che distinguere "step riuscito" da "step scartato" qui.
	#
	# Nessuna whitelist/eccezione oggi: nessuna chiave nota serve ad altro scopo nel context oltre a
	# costruire l'Action che la dichiara in context_keys (vedi il report della sessione che ha
	# introdotto questo meccanismo per la verifica fatta). Se in futuro un'Action dovesse rileggere
	# una propria chiave di costruzione anche DOPO essere stata istanziata (via il canale generico
	# Action.get_stamina_delta/is_complete/activate context, vedi Action.gd), quella chiave andrebbe
	# esclusa qui esplicitamente — nessun meccanismo del genere esiste ancora, non costruito in
	# anticipo.
	var consumed_context_keys: Array[String] = []
	for step_definition: TaskStepDefinition in definition.steps:
		consumed_context_keys.append_array(step_definition.context_keys)
		match step_definition.action_type:
			TaskTypes.ActionType.WALK:
				if step_definition.context_keys.is_empty() or not context.has(step_definition.context_keys[0]):
					push_error("TaskFactory.build_task: context_keys[0] mancante/non risolvibile per step WALK di TaskDefinition '%s'." % definition.task_name)
					continue
				# LOG DEBUG TEMPORANEO (2026-09-10, richiesta utente — indagine bug "il pipottino
				# cammina sempre verso lo stesso punto in basso a destra" su build.tres) — DA
				# RIMUOVERE una volta chiuso il bug, non è un log permanente del progetto.
				if DebugLogging.ENABLED and DebugLogging.SHOW_RECONNECT_FACTORY_LOGS:
					print("[TASKFACTORY DEBUG] step WALK di '%s': context_keys[0]='%s' -> target_position=%s" % [
						definition.task_name, step_definition.context_keys[0], str(context[step_definition.context_keys[0]])
					])
				steps.append(WalkAction.new(context[step_definition.context_keys[0]]))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.REST:
				# rest_multiplier/max_duration_days/ignore_stamina_cap TUTTI OPZIONALI (2026-09-12,
				# esteso 2026-09-16, richiesta utente — Rest Task esplicita: Walk verso target_position
				# + Rest con questi tre parametri) — a differenza di WALK/THINK sopra (context_keys[0]
				# obbligatorio), qui un context_keys vuoto/non risolvibile per ciascuna posizione
				# ripiega sul default di RestAction._init (1.0/-1.0/false), comportamento INVARIATO per
				# qualunque TaskDefinition che dichiari REST senza queste chiavi. Vedi step_rest.tres
				# (rest_multiplier, max_duration_days, ignore_stamina_cap in quest'ordine) per l'unico
				# consumatore oggi, riusato sia da rest.tres sia da leisure_rest.tres con valori diversi
				# di contesto.
				var rest_multiplier: float = 1.0
				if step_definition.context_keys.size() > 0 and context.has(step_definition.context_keys[0]):
					rest_multiplier = float(context[step_definition.context_keys[0]])
				var rest_max_duration_days: float = -1.0
				if step_definition.context_keys.size() > 1 and context.has(step_definition.context_keys[1]):
					rest_max_duration_days = float(context[step_definition.context_keys[1]])
				var rest_ignore_stamina_cap: bool = false
				if step_definition.context_keys.size() > 2 and context.has(step_definition.context_keys[2]):
					rest_ignore_stamina_cap = bool(context[step_definition.context_keys[2]])
				steps.append(RestAction.new(rest_multiplier, rest_max_duration_days, rest_ignore_stamina_cap))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.THINK:
				# 1 argomento scalare (duration: float) — stesso schema di WALK sopra, solo il
				# tipo del target cambia (Vector2 -> float): ThinkAction._init(p_duration: float).
				if step_definition.context_keys.is_empty() or not context.has(step_definition.context_keys[0]):
					push_error("TaskFactory.build_task: context_keys[0] mancante/non risolvibile per step THINK di TaskDefinition '%s'." % definition.task_name)
					continue
				steps.append(ThinkAction.new(context[step_definition.context_keys[0]]))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.PICKUP:
				# 3 argomenti eterogenei OBBLIGATORI, nell'ordine atteso da PickUpAction._init(
				# target_position, macro_state, resource_name) — stesso ordine con cui context_keys va
				# compilato in una TaskStepDefinition PICKUP (vedi step_pickup_from_position.tres —
				# nome generico, riusabile da qualunque TaskDefinition, non solo haul_resource: vedi
				# gameplay/scripts/tasks/definitions/haul_resource.tres per l'unico consumatore oggi).
				# 4° argomento OPZIONALE (2026-09-18, richiesta utente — scelta quantità anche per il
				# pickup): context_keys[3], se dichiarato E risolvibile in context, diventa quantity_
				# requested — STESSO principio "opzionale" già seguito da REST sopra (rest_max_
				# duration_days/rest_ignore_stamina_cap), assente = -1 (nessun tetto), comportamento
				# INVARIATO per qualunque TaskDefinition PICKUP che non lo dichiari.
				if step_definition.context_keys.size() < 3:
					push_error("TaskFactory.build_task: context_keys insufficienti (servono 3: target_position, macro_state, resource_name) per step PICKUP di TaskDefinition '%s'." % definition.task_name)
					continue
				var target_position_key: String = step_definition.context_keys[0]
				var macro_state_key: String = step_definition.context_keys[1]
				var resource_name_key: String = step_definition.context_keys[2]
				if not context.has(target_position_key) or not context.has(macro_state_key) or not context.has(resource_name_key):
					push_error("TaskFactory.build_task: una o più chiavi di contesto mancanti ('%s'/'%s'/'%s') per step PICKUP di TaskDefinition '%s'." % [
						target_position_key, macro_state_key, resource_name_key, definition.task_name
					])
					continue
				var pickup_quantity_requested: int = -1
				if step_definition.context_keys.size() > 3 and context.has(step_definition.context_keys[3]):
					pickup_quantity_requested = int(context[step_definition.context_keys[3]])
				# 5° e 6° argomento OPZIONALI (2026-09-20, zaino multi-risorsa): context_keys[4]/[5], se dichiarati E
				# risolvibili in context, sono criterion_kind (PickUpAction.CriterionKind) e criterion_category;
				# assenti = NAME/-1, comportamento INVARIATO (una risorsa per nome).
				var pickup_criterion_kind: int = PickUpAction.CriterionKind.NAME
				if step_definition.context_keys.size() > 4 and context.has(step_definition.context_keys[4]):
					pickup_criterion_kind = int(context[step_definition.context_keys[4]])
				var pickup_criterion_category: int = -1
				if step_definition.context_keys.size() > 5 and context.has(step_definition.context_keys[5]):
					pickup_criterion_category = int(context[step_definition.context_keys[5]])
				steps.append(PickUpAction.new(
					context[target_position_key], context[macro_state_key], context[resource_name_key],
					pickup_quantity_requested, pickup_criterion_kind, pickup_criterion_category
				))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.SETUP_SITE:
				# 1 argomento (target_building: Building) — stesso schema di WALK/THINK sopra, solo il
				# tipo del target cambia (Building invece di Vector2/float): SetupSiteAction._init(
				# target_building). Vedi step_setup_site.tres/gameplay/scripts/tasks/definitions/build.
				# tres per l'unico consumatore oggi.
				if step_definition.context_keys.is_empty() or not context.has(step_definition.context_keys[0]):
					push_error("TaskFactory.build_task: context_keys[0] mancante/non risolvibile per step SETUP_SITE di TaskDefinition '%s'." % definition.task_name)
					continue
				steps.append(SetupSiteAction.new(context[step_definition.context_keys[0]]))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.CLEAR:
				# 3 argomenti eterogenei, nell'ordine atteso da ClearAction._init(target_building,
				# macro_state, is_currently_grass) — stesso schema di PICKUP sopra. Vedi
				# step_clear_site.tres/gameplay/scripts/tasks/definitions/build.tres per l'unico
				# consumatore oggi (2026-09-11, terzo step della Build Task).
				if step_definition.context_keys.size() < 3:
					push_error("TaskFactory.build_task: context_keys insufficienti (servono 3: target_building, macro_state, is_currently_grass) per step CLEAR di TaskDefinition '%s'." % definition.task_name)
					continue
				var clear_building_key: String = step_definition.context_keys[0]
				var clear_macro_state_key: String = step_definition.context_keys[1]
				var clear_is_grass_key: String = step_definition.context_keys[2]
				if not context.has(clear_building_key) or not context.has(clear_macro_state_key) or not context.has(clear_is_grass_key):
					push_error("TaskFactory.build_task: una o più chiavi di contesto mancanti ('%s'/'%s'/'%s') per step CLEAR di TaskDefinition '%s'." % [
						clear_building_key, clear_macro_state_key, clear_is_grass_key, definition.task_name
					])
					continue
				steps.append(ClearAction.new(context[clear_building_key], context[clear_macro_state_key], context[clear_is_grass_key]))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.BUILD:
				# 1 argomento (target_building: Building) — stesso schema di SETUP_SITE sopra.
				# tool_multiplier NON letto da context: resta al default 1.0 di BuildAction._init. La skill
				# (skill_builder) conta a ogni tick tramite SkillEffectService (2026-09-27), non passa da qui. Vedi step_build.tres/gameplay/scripts/tasks/definitions/build.tres per l'unico
				# consumatore oggi (2026-09-11, quarto e ultimo step della Build Task).
				if step_definition.context_keys.is_empty() or not context.has(step_definition.context_keys[0]):
					push_error("TaskFactory.build_task: context_keys[0] mancante/non risolvibile per step BUILD di TaskDefinition '%s'." % definition.task_name)
					continue
				steps.append(BuildAction.new(context[step_definition.context_keys[0]]))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.DEMOLISH:
				# 1 argomento (target_building: Building) — stesso schema di BUILD sopra (2026-09-27, demolish.tres).
				if step_definition.context_keys.is_empty() or not context.has(step_definition.context_keys[0]):
					push_error("TaskFactory.build_task: context_keys[0] mancante/non risolvibile per step DEMOLISH di TaskDefinition '%s'." % definition.task_name)
					continue
				steps.append(DemolishAction.new(context[step_definition.context_keys[0]]))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.RITE:
				# 2 argomenti (edificio, id del rito) — 2026-10-02, RiteAction.
				if step_definition.context_keys.size() < 2 or not context.has(step_definition.context_keys[0]) \
						or not context.has(step_definition.context_keys[1]):
					push_error("TaskFactory.build_task: context_keys mancanti/non risolvibili per step RITE di TaskDefinition '%s'." % definition.task_name)
					continue
				# context_keys[2] facoltativo (2026-10-04, funerale in bury.tres): id del corpo da seppellire.
				var rite_body_id: int = -1
				if step_definition.context_keys.size() > 2 and context.has(step_definition.context_keys[2]):
					rite_body_id = int(context[step_definition.context_keys[2]])
				steps.append(RiteAction.new(context[step_definition.context_keys[0]], String(context[step_definition.context_keys[1]]), rite_body_id))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.CUT:
				# 3 argomenti (macrocella, tipo, chiave dell'individuo) — 2026-10-04, CutAction (cut.tres).
				if step_definition.context_keys.size() < 3 or not context.has(step_definition.context_keys[0]) 						or not context.has(step_definition.context_keys[1]) or not context.has(step_definition.context_keys[2]):
					push_error("TaskFactory.build_task: context_keys mancanti/non risolvibili per step CUT di TaskDefinition '%s'." % definition.task_name)
					continue
				steps.append(CutAction.new(
					context[step_definition.context_keys[0]], context[step_definition.context_keys[1]], context[step_definition.context_keys[2]]
				))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.QUARRY:
				# 2 argomenti (macrocella, posizione del bersaglio) — 2026-10-05, QuarryAction (quarry.tres); un terzo facoltativo,
				# la fonte (2026-11-04, dig_clay.tres), senza è la roccia.
				if step_definition.context_keys.size() < 2 or not context.has(step_definition.context_keys[0]) 						or not context.has(step_definition.context_keys[1]):
					push_error("TaskFactory.build_task: context_keys mancanti/non risolvibili per step QUARRY di TaskDefinition '%s'." % definition.task_name)
					continue
				steps.append(QuarryAction.new(
					context[step_definition.context_keys[0]], context[step_definition.context_keys[1]],
					String(context[step_definition.context_keys[2]]) if step_definition.context_keys.size() > 2 else ExtractionSourceService.SOURCE_ROCK
				))
				step_descriptions.append(step_definition.step_description)
			# Task Seppellisci (2026-10-04, cumulo sepolcrale passo 2, vedi bury.tres): context_keys[0] = id del corpo
			# (record DEAD_BODY), per CARRY_BODY context_keys[1] = cumulo scelto all'assegnazione.
			TaskTypes.ActionType.PICKUP_BODY, TaskTypes.ActionType.CARRY_BODY, TaskTypes.ActionType.PUT_DOWN_BODY:
				if step_definition.context_keys.is_empty() or not context.has(step_definition.context_keys[0]):
					push_error("TaskFactory.build_task: context_keys[0] (id del corpo) mancante per uno step del trasporto del corpo di TaskDefinition '%s'." % definition.task_name)
					continue
				var body_id := int(context[step_definition.context_keys[0]])
				match step_definition.action_type:
					TaskTypes.ActionType.PICKUP_BODY:
						steps.append(PickUpBodyAction.new(body_id))
					TaskTypes.ActionType.CARRY_BODY:
						var mound_id: int = -1
						if step_definition.context_keys.size() > 1 and context.has(step_definition.context_keys[1]):
							mound_id = int(context[step_definition.context_keys[1]])
						steps.append(CarryBodyAction.new(body_id, mound_id))
					_:
						steps.append(PutDownBodyAction.new(body_id))
				step_descriptions.append(step_definition.step_description)
			# Corteo (2026-10-04, procession.tres): context_keys = id della guida, id dell'edificio di arrivo, nome della task
			# della guida e (facoltativo) il suo riferimento, non salvabile, che lo step trattiene.
			TaskTypes.ActionType.FOLLOW_INDIVIDUAL:
				if step_definition.context_keys.size() < 3 or not context.has(step_definition.context_keys[0]) \
						or not context.has(step_definition.context_keys[1]) or not context.has(step_definition.context_keys[2]):
					push_error("TaskFactory.build_task: context_keys mancanti/non risolvibili per step FOLLOW_INDIVIDUAL di TaskDefinition '%s'." % definition.task_name)
					continue
				var keeper_task: Task = null
				if step_definition.context_keys.size() > 3:
					keeper_task = context.get(step_definition.context_keys[3]) as Task
				# context_keys[4] facoltativo (2026-10-04): numero d'ordine nella fila del corteo, -1 = nessuna fila.
				var queue_order: int = -1
				if step_definition.context_keys.size() > 4 and context.has(step_definition.context_keys[4]):
					queue_order = int(context[step_definition.context_keys[4]])
				steps.append(FollowIndividualAction.new(
					int(context[step_definition.context_keys[0]]), int(context[step_definition.context_keys[1]]),
					String(context[step_definition.context_keys[2]]), keeper_task, queue_order
				))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.REPAIR:
				# 1 argomento (target_building: Building) — stesso schema di DEMOLISH (2026-10-10, repair.tres).
				if step_definition.context_keys.is_empty() or not context.has(step_definition.context_keys[0]):
					push_error("TaskFactory.build_task: context_keys[0] mancante/non risolvibile per step REPAIR di TaskDefinition '%s'." % definition.task_name)
					continue
				steps.append(RepairAction.new(context[step_definition.context_keys[0]]))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.INVENTORY:
				# 1 argomento (target_building: Building, il deposito) — stesso schema di REPAIR (2026-10-11, inventory.tres).
				if step_definition.context_keys.is_empty() or not context.has(step_definition.context_keys[0]):
					push_error("TaskFactory.build_task: context_keys[0] mancante/non risolvibile per step INVENTORY di TaskDefinition '%s'." % definition.task_name)
					continue
				steps.append(InventoryAction.new(context[step_definition.context_keys[0]]))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.WAIT_AT_POINT:
				# Attesa al punto di assegnazione (2026-10-09, seek_job.tres e coordinate.tres): context_keys[0] facoltativo,
				# tetto in giorni (assente = nessun tetto: finisce quando CoordinatorService la rilascia).
				var max_wait_days := -1.0
				if not step_definition.context_keys.is_empty() and context.has(step_definition.context_keys[0]):
					max_wait_days = float(context[step_definition.context_keys[0]])
				steps.append(WaitAtPointAction.new(max_wait_days))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.TALK:
				# Nessun argomento (2026-10-13, talk.tres): il partner resta nel context (TalkService.CONTEXT_PARTNER_ID).
				steps.append(TalkAction.new())
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.DRINK:
				# Bere alla riva (2026-10-30, sete): nessun argomento, la riva è il Walk prima.
				steps.append(DrinkAction.new())
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.SLAUGHTER:
				# 1 argomento (id dell'animale domestico) — 2026-11-04, SlaughterAction.
				if step_definition.context_keys.is_empty() or not context.has(step_definition.context_keys[0]):
					push_error("TaskFactory.build_task: context_keys mancanti/non risolvibili per step SLAUGHTER di TaskDefinition '%s'" % definition.task_name)
					continue
				steps.append(SlaughterAction.new(int(context[step_definition.context_keys[0]])))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.FILL_JAR:
				# Riempimento della giara alla riva (2026-11-06): nessun argomento, la riva è il Walk prima.
				steps.append(FillJarAction.new())
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.TAKE_JAR, TaskTypes.ActionType.PUT_JAR:
				# 1 argomento (l'edificio: sorgente della giara o Tettoia dell'acqua) — 2026-11-06, giare.
				if step_definition.context_keys.is_empty() or not context.has(step_definition.context_keys[0]):
					push_error("TaskFactory.build_task: context_keys[0] mancante/non risolvibile per step TAKE_JAR/PUT_JAR di TaskDefinition '%s'." % definition.task_name)
					continue
				var jar_building: Building = context[step_definition.context_keys[0]]
				if step_definition.action_type == TaskTypes.ActionType.TAKE_JAR:
					steps.append(TakeJarAction.new(jar_building))
				else:
					steps.append(PutJarAction.new(jar_building))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.TAKE_TRAP:
				# 1 argomento (l'edificio da cui prendere la trappola) — 2026-11-07, trappole.
				if step_definition.context_keys.is_empty() or not context.has(step_definition.context_keys[0]):
					push_error("TaskFactory.build_task: context_keys[0] mancante/non risolvibile per step TAKE_TRAP di TaskDefinition '%s'." % definition.task_name)
					continue
				steps.append(TakeTrapAction.new(context[step_definition.context_keys[0]]))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.SET_TRAP:
				# Nessun argomento: trappola e posto sono nel context (TrapService.CONTEXT_*) — 2026-11-07.
				steps.append(SetTrapAction.new())
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.EMPTY_TRAP:
				# Nessun argomento: la trappola è nel context (TrapService.CONTEXT_TRAP_ID) — 2026-11-07.
				steps.append(EmptyTrapAction.new())
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.PIT_DRIVE:
				# Nessun argomento: zona e specie nel context (PitDriveAction.CONTEXT_*) — 2026-11-14.
				steps.append(PitDriveAction.new())
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.TAKE_SEEDS, TaskTypes.ActionType.SOW:
				# 1 argomento (magazzino dei semi / terreno da seminare) — 2026-11-15, Semina.
				if step_definition.context_keys.is_empty() or not context.has(step_definition.context_keys[0]):
					push_error("TaskFactory.build_task: context_keys[0] mancante per step %d di TaskDefinition '%s'." % [step_definition.action_type, definition.task_name])
					continue
				if step_definition.action_type == TaskTypes.ActionType.TAKE_SEEDS:
					steps.append(TakeSeedsAction.new(context[step_definition.context_keys[0]]))
				else:
					steps.append(SowAction.new(context[step_definition.context_keys[0]]))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.REAP:
				# 1 argomento (il terreno da mietere) — 2026-11-15, Mietitura.
				if step_definition.context_keys.is_empty() or not context.has(step_definition.context_keys[0]):
					push_error("TaskFactory.build_task: context_keys[0] mancante per step REAP di TaskDefinition '%s'." % definition.task_name)
					continue
				steps.append(ReapAction.new(context[step_definition.context_keys[0]]))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.DELIVER_TO_MERCHANTS:
				# Nessun argomento (2026-11-29, consegna ai mercanti): carovana nel context della Task, durata in context_keys[0].
				var deliver_days := MerchantVisitService.DELIVER_DAYS
				if not step_definition.context_keys.is_empty() and context.has(step_definition.context_keys[0]):
					deliver_days = float(context[step_definition.context_keys[0]])
				steps.append(MerchantDeliverAction.new(deliver_days))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.TAKE_ANIMAL_FOR_MERCHANTS:
				# 1 argomento (id dell'edificio da cui prendere l'animale) — 2026-11-29, animali venduti ai mercanti.
				if step_definition.context_keys.is_empty() or not context.has(step_definition.context_keys[0]):
					push_error("TaskFactory.build_task: context_keys[0] mancante per step TAKE_ANIMAL_FOR_MERCHANTS di TaskDefinition '%s'." % definition.task_name)
					continue
				# context_keys[1] facoltativo (passo 2b): true per un grosso, da condurre con la cavezza.
				var take_halter := step_definition.context_keys.size() > 1 and bool(context.get(step_definition.context_keys[1], false))
				steps.append(MerchantTakeAnimalAction.new(int(context[step_definition.context_keys[0]]), take_halter))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.NEGOTIATE:
				# Nessun argomento (2026-11-29, trattativa coi mercanti): la carovana è nel context della Task
				# (MerchantVisitService.CONTEXT_PARTY_ID), la durata in context_keys[0].
				var negotiate_days := MerchantVisitService.NEGOTIATE_DAYS
				if not step_definition.context_keys.is_empty() and context.has(step_definition.context_keys[0]):
					negotiate_days = float(context[step_definition.context_keys[0]])
				steps.append(MerchantNegotiateAction.new(negotiate_days))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.BAND_TALK:
				# Nessun argomento (2026-12-06, Parlaci): la banda è nel context della Task (BandTalkService.CONTEXT_PARTY_ID),
				# la durata in context_keys[0].
				var talk_days := BandTalkService.TALK_DAYS
				if not step_definition.context_keys.is_empty() and context.has(step_definition.context_keys[0]):
					talk_days = float(context[step_definition.context_keys[0]])
				steps.append(BandTalkAction.new(talk_days))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.RALLY:
				# Raduno degli abitanti armati (2026-12-13): il villaggio e il posto nel context della Task.
				steps.append(RallyAction.new())
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.SHOW_FORCE:
				# Mostrati in forze (2026-12-12): la banda nel context della Task, il tetto dell'attesa in context_keys[0].
				var show_days := BandShowForceService.MAX_DAYS
				if not step_definition.context_keys.is_empty() and context.has(step_definition.context_keys[0]):
					show_days = float(context[step_definition.context_keys[0]])
				steps.append(ShowForceAction.new(show_days))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.BEAT_FLAMES:
				# Nessun argomento (2026-11-28, incendio passo 2b): l'edificio è nel context della Task
				# (FirefightingService.CONTEXT_FIRE_BUILDING_ID), il tetto di sicurezza in context_keys[0].
				var beat_max_days := FirefightingService.MAX_FIGHT_DAYS
				if not step_definition.context_keys.is_empty() and context.has(step_definition.context_keys[0]):
					beat_max_days = float(context[step_definition.context_keys[0]])
				steps.append(BeatFlamesAction.new(beat_max_days))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.PUT_HALTER:
				# 1 argomento (l'id dell'imbuto) — 2026-11-18, Conduci al recinto.
				if step_definition.context_keys.is_empty() or not context.has(step_definition.context_keys[0]):
					push_error("TaskFactory.build_task: context_keys[0] mancante per step PUT_HALTER di TaskDefinition '%s'." % definition.task_name)
					continue
				# 2° argomento (2026-11-18): l'animale legato da riprendere, -1 = dall'imbuto.
				var led_key := step_definition.context_keys[1] if step_definition.context_keys.size() > 1 else ""
				# 3° argomento (2026-11-19): l'animale domestico da portare dal recinto alla stalla, -1 = nessuno.
				var domestic_key := step_definition.context_keys[2] if step_definition.context_keys.size() > 2 else ""
				steps.append(PutHalterAction.new(int(context[step_definition.context_keys[0]]), int(context.get(led_key, -1)),
					int(context.get(domestic_key, -1))))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.TAKE_ANIMALS:
				# 1 argomento (la tettoia delle gabbie) — 2026-11-16, Trasferisci animali.
				if step_definition.context_keys.is_empty() or not context.has(step_definition.context_keys[0]):
					push_error("TaskFactory.build_task: context_keys[0] mancante per step TAKE_ANIMALS di TaskDefinition '%s'." % definition.task_name)
					continue
				steps.append(TakeAnimalsAction.new(context[step_definition.context_keys[0]]))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.GATE:
				# 1 argomento (il cancello) — 2026-12-05, aprire o chiudere come lavoro.
				if step_definition.context_keys.is_empty() or not context.has(step_definition.context_keys[0]):
					push_error("TaskFactory.build_task: context_keys[0] mancante per step GATE di TaskDefinition '%s'." % definition.task_name)
					continue
				steps.append(GateAction.new(context[step_definition.context_keys[0]]))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.RETILL:
				# 1 argomento (il campo da rizollare) — 2026-11-15, Cura del campo.
				if step_definition.context_keys.is_empty() or not context.has(step_definition.context_keys[0]):
					push_error("TaskFactory.build_task: context_keys[0] mancante per step RETILL di TaskDefinition '%s'." % definition.task_name)
					continue
				steps.append(RetillAction.new(context[step_definition.context_keys[0]]))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.TAKE_SOUP_INGREDIENTS:
				# 1 argomento (il magazzino della tappa; quello che manca è nel context) — 2026-11-07, zuppa di casa.
				if step_definition.context_keys.is_empty() or not context.has(step_definition.context_keys[0]):
					push_error("TaskFactory.build_task: context_keys[0] mancante/non risolvibile per step TAKE_SOUP_INGREDIENTS di TaskDefinition '%s'." % definition.task_name)
					continue
				steps.append(TakeSoupIngredientsAction.new(context[step_definition.context_keys[0]]))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.COOK_SOUP:
				# 2 argomenti (la Capanna, ingredienti) — 2026-11-07, zuppa di casa.
				if step_definition.context_keys.size() < 2 or not context.has(step_definition.context_keys[0]) \
						or not context.has(step_definition.context_keys[1]):
					push_error("TaskFactory.build_task: context_keys mancanti/non risolvibili per step COOK_SOUP di TaskDefinition '%s'." % definition.task_name)
					continue
				steps.append(CookSoupAction.new(context[step_definition.context_keys[0]], context[step_definition.context_keys[1]]))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.FISH:
				# 2 argomenti (macrocella, microcella del ruscello) — 2026-10-31, FishAction (fish.tres); la riva è il Walk prima.
				if step_definition.context_keys.size() < 2 or not context.has(step_definition.context_keys[0]) 						or not context.has(step_definition.context_keys[1]):
					push_error("TaskFactory.build_task: context_keys mancanti/non risolvibili per step FISH di TaskDefinition '%s'." % definition.task_name)
					continue
				steps.append(FishAction.new(context[step_definition.context_keys[0]], context[step_definition.context_keys[1]]))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.CAPTIVE:
				# Nessun argomento (2026-12-07, rapito): chi lo tiene si cerca per id della persona (BandRaidService).
				steps.append(CaptiveAction.new())
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.COMBAT_DUEL:
				# Nessun argomento (2026-12-07, duello): il razziatore si cerca dal context (BandFightService).
				steps.append(CombatDuelAction.new())
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.WAIT_FOR_SAFETY:
				# Attesa al riparo (2026-10-30, flee.tres): context_keys[0] facoltativo, tetto di sicurezza in giorni.
				var flee_max_wait_days := DangerFleeService.DEFAULT_MAX_WAIT_DAYS
				if not step_definition.context_keys.is_empty() and context.has(step_definition.context_keys[0]):
					flee_max_wait_days = float(context[step_definition.context_keys[0]])
				steps.append(WaitForSafetyAction.new(flee_max_wait_days))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.PATROL_AREA:
				# 1 argomento (id della WorkArea, 2026-10-01): chiave consumata dalla factory — chi crea la Task scrive
				# anche HuntZoneService.CONTEXT_WORK_AREA_ID, che resta nel context.
				if step_definition.context_keys.is_empty() or not context.has(step_definition.context_keys[0]):
					push_error("TaskFactory.build_task: context_keys[0] mancante/non risolvibile per step PATROL_AREA di TaskDefinition '%s'." % definition.task_name)
					continue
				steps.append(PatrolAreaAction.new(int(context[step_definition.context_keys[0]])))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.SEARCH_HAUL_ZONE:
				# Nessun argomento (2026-09-27, work areas passo 2): la zona resta in context (HaulZoneService.CONTEXT_KEY).
				steps.append(SearchHaulZoneAction.new())
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.PRODUCE:
				# 2 argomenti (target_building, resource_name) — 2026-09-23, ProduceAction.
				# tool_multiplier fisso a 1.0 come per BUILD; skill_crafting accelera il lavoro a ogni tick tramite
				# SkillEffectService (2026-09-27), non passa da qui.
				if step_definition.context_keys.size() < 2:
					push_error("TaskFactory.build_task: context_keys insufficienti (servono 2: target_building, resource_name) per step PRODUCE di TaskDefinition '%s'." % definition.task_name)
					continue
				var produce_building_key: String = step_definition.context_keys[0]
				var produce_resource_name_key: String = step_definition.context_keys[1]
				if not context.has(produce_building_key) or not context.has(produce_resource_name_key):
					push_error("TaskFactory.build_task: una o più chiavi di contesto mancanti ('%s'/'%s') per step PRODUCE di TaskDefinition '%s'." % [
						produce_building_key, produce_resource_name_key, definition.task_name
					])
					continue
				# Terza chiave FACOLTATIVA (2026-09-24, richiesta utente): pezzi ordinati, default 1 se
				# la chiave non è dichiarata o non è nel contesto.
				var produce_quantity: int = 1
				if step_definition.context_keys.size() >= 3 and context.has(step_definition.context_keys[2]):
					produce_quantity = int(context[step_definition.context_keys[2]])
				steps.append(ProduceAction.new(context[produce_building_key], String(context[produce_resource_name_key]), 1.0, produce_quantity))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.BUTCHER:
				# 3 argomenti (2026-09-26, macellazione): macrocella e microcella del mucchio, id della carcassa.
				if step_definition.context_keys.size() < 3:
					push_error("TaskFactory.build_task: context_keys insufficienti (servono 3: macrocella, microcella, id carcassa) per step BUTCHER di TaskDefinition '%s'." % definition.task_name)
					continue
				var butcher_macro_key: String = step_definition.context_keys[0]
				var butcher_micro_key: String = step_definition.context_keys[1]
				var butcher_carcass_key: String = step_definition.context_keys[2]
				if not context.has(butcher_macro_key) or not context.has(butcher_micro_key) or not context.has(butcher_carcass_key):
					push_error("TaskFactory.build_task: una o più chiavi di contesto mancanti ('%s'/'%s'/'%s') per step BUTCHER di TaskDefinition '%s'." % [
						butcher_macro_key, butcher_micro_key, butcher_carcass_key, definition.task_name
					])
					continue
				steps.append(ButcherAction.new(context[butcher_macro_key], context[butcher_micro_key], int(context[butcher_carcass_key])))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.LOOK_AROUND:
				# Nessun argomento — LookAroundAction._init non prende parametri (durata/drain fissi,
				# nessun target). Vedi step_look_around.tres/wander.tres per l'unico consumatore oggi
				# (2026-09-12, richiesta utente, Wander Task).
				steps.append(LookAroundAction.new())
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.RETRIEVE:
				# 3 argomenti eterogenei, nell'ordine atteso da RetrieveAction._init(target_building,
				# resource_name, quantity_requested) — stesso schema di PICKUP/CLEAR sopra. Nessuna
				# TaskDefinition la usa ancora oggi (2026-09-12, richiesta utente — solo l'Action e il
				# collegamento a TaskFactory/persistenza in questo giro, nessuna Task di trasporto
				# materiale completa ancora costruita).
				if step_definition.context_keys.size() < 3:
					push_error("TaskFactory.build_task: context_keys insufficienti (servono 3: target_building, resource_name, quantity_requested) per step RETRIEVE di TaskDefinition '%s'." % definition.task_name)
					continue
				var retrieve_building_key: String = step_definition.context_keys[0]
				var retrieve_resource_name_key: String = step_definition.context_keys[1]
				var retrieve_quantity_key: String = step_definition.context_keys[2]
				if not context.has(retrieve_building_key) or not context.has(retrieve_resource_name_key) or not context.has(retrieve_quantity_key):
					push_error("TaskFactory.build_task: una o più chiavi di contesto mancanti ('%s'/'%s'/'%s') per step RETRIEVE di TaskDefinition '%s'." % [
						retrieve_building_key, retrieve_resource_name_key, retrieve_quantity_key, definition.task_name
					])
					continue
				# Quarta chiave FACOLTATIVA (2026-09-25, richiesta utente — Task "prendi attrezzo",
				# equip_tool.tres): slot della cintura in cui mettere direttamente l'attrezzo prelevato
				# (RetrieveAction.equip_slot_index). Default -1 = prelievo normale nello zaino, se la chiave
				# non è dichiarata (Transport) o non è nel contesto — stesso schema della quantità facoltativa
				# della PRODUCE sopra.
				var retrieve_equip_slot: int = -1
				if step_definition.context_keys.size() >= 4 and context.has(step_definition.context_keys[3]):
					retrieve_equip_slot = int(context[step_definition.context_keys[3]])
				# Quinta chiave FACOLTATIVA (2026-09-26, consegna dopo la produzione, produce.tres): se lo step la
				# dichiara è uno step di consegna al magazzino (RetrieveAction.deliver_to_warehouse), attivo salvo
				# che il contesto dica false.
				var retrieve_deliver: bool = false
				if step_definition.context_keys.size() >= 5:
					retrieve_deliver = bool(context.get(step_definition.context_keys[4], true))
				steps.append(RetrieveAction.new(
					context[retrieve_building_key], context[retrieve_resource_name_key], int(context[retrieve_quantity_key]),
					retrieve_equip_slot, retrieve_deliver
				))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.RESTOCK_POUCH:
				# 1 argomento (target_building: Building), stesso schema di SETUP_SITE/BUILD/UNLOAD. Nessuna
				# TaskDefinition la usa ancora (2026-09-19, richiesta utente - solo l'Action e il collegamento
				# a TaskFactory/persistenza in questo giro).
				if step_definition.context_keys.is_empty():
					push_error("TaskFactory.build_task: context_keys[0] mancante per step RESTOCK_POUCH di TaskDefinition '%s'." % definition.task_name)
					continue
				var restock_building_key: String = step_definition.context_keys[0]
				if not context.has(restock_building_key):
					push_error("TaskFactory.build_task: chiave di contesto mancante '%s' per step RESTOCK_POUCH di TaskDefinition '%s'." % [restock_building_key, definition.task_name])
					continue
				# Seconda chiave FACOLTATIVA (2026-09-26, rifornirsi dal proprio zaino): sorgente del rifornimento
				# (RestockPouchAction.SourceKind), default BUILDING se la chiave non è dichiarata o non è nel contesto.
				var restock_source_kind: int = RestockPouchAction.SourceKind.BUILDING
				if step_definition.context_keys.size() >= 2 and context.has(step_definition.context_keys[1]):
					restock_source_kind = int(context[step_definition.context_keys[1]])
				steps.append(RestockPouchAction.new(context[restock_building_key], restock_source_kind))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.REMEDY:
				# Rimedio (2026-10-25, autocura): stesso schema di RESTOCK_POUCH — context_keys[0] l'edificio (può valere null),
				# context_keys[1] facoltativa la sorgente (RemedyAction.SourceKind), context_keys[2] facoltativo il modo
				# (RemedyAction.Mode, cura somministrata). Nome del rimedio e malato restano nel context.
				if step_definition.context_keys.is_empty() or not context.has(step_definition.context_keys[0]):
					push_error("TaskFactory.build_task: context_keys[0] mancante/non risolvibile per step REMEDY di TaskDefinition '%s'." % definition.task_name)
					continue
				var remedy_source_kind: int = RemedyAction.SourceKind.BUILDING
				if step_definition.context_keys.size() >= 2 and context.has(step_definition.context_keys[1]):
					remedy_source_kind = int(context[step_definition.context_keys[1]])
				var remedy_mode: int = RemedyAction.Mode.USE
				if step_definition.context_keys.size() >= 3 and context.has(step_definition.context_keys[2]):
					remedy_mode = int(context[step_definition.context_keys[2]])
				steps.append(RemedyAction.new(context[step_definition.context_keys[0]], remedy_source_kind, remedy_mode))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.UNLOAD:
				# 1 argomento (target_building: Building) — stesso schema di SETUP_SITE/BUILD sopra.
				# deposit_kind SEMPRE RESOURCE (vedi nota in testa al file per il perché) — mai letto da
				# un secondo context_keys, UnloadAction.new(target_building, DepositKind.RESOURCE)
				# esplicito. Vedi step_unload_transport.tres/transport.tres per l'unico consumatore oggi.
				if step_definition.context_keys.is_empty() or not context.has(step_definition.context_keys[0]):
					push_error("TaskFactory.build_task: context_keys[0] mancante/non risolvibile per step UNLOAD di TaskDefinition '%s'." % definition.task_name)
					continue
				# Seconda chiave FACOLTATIVA (2026-09-25, richiesta utente — Task "riponi attrezzo",
				# store_tool.tres): slot della cintura il cui attrezzo va depositato direttamente
				# (UnloadAction.unequip_slot_index). Default -1 = deposito normale dallo zaino, se la chiave
				# non è dichiarata (Transport, raccolta) o non è nel contesto.
				var unload_unequip_slot: int = -1
				if step_definition.context_keys.size() >= 2 and context.has(step_definition.context_keys[1]):
					unload_unequip_slot = int(context[step_definition.context_keys[1]])
				# Terza chiave FACOLTATIVA (2026-10-11, vestiario): lo slot è del vestiario (UnloadAction.unequip_apparel).
				var unload_unequip_apparel: bool = false
				if step_definition.context_keys.size() >= 3:
					unload_unequip_apparel = bool(context.get(step_definition.context_keys[2], false))
				steps.append(UnloadAction.new(
					context[step_definition.context_keys[0]], UnloadAction.DepositKind.RESOURCE, unload_unequip_slot, unload_unequip_apparel
				))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.RUN:
				# 1 argomento (target: Vector2) — stesso schema di WALK sopra, RunAction.new(target).
				# Nessuna TaskDefinition la usa ancora oggi (2026-09-13, richiesta utente — solo l'Action
				# e il collegamento a TaskFactory/persistenza in questo giro, in preparazione della
				# futura Task Play).
				if step_definition.context_keys.is_empty() or not context.has(step_definition.context_keys[0]):
					push_error("TaskFactory.build_task: context_keys[0] mancante/non risolvibile per step RUN di TaskDefinition '%s'." % definition.task_name)
					continue
				steps.append(RunAction.new(context[step_definition.context_keys[0]]))
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.JUMP:
				# Nessun argomento — JumpAction._init non prende parametri (durata/numero di salti
				# tirati a caso internamente, nessun target). Vedi JumpAction.gd. Nessuna TaskDefinition
				# la usa ancora oggi (2026-09-13, richiesta utente — stesso discorso di RUN sopra).
				steps.append(JumpAction.new())
				step_descriptions.append(step_definition.step_description)
			TaskTypes.ActionType.APPROACH_PREY, TaskTypes.ActionType.HUNT, TaskTypes.ActionType.AIM, TaskTypes.ActionType.THROW:
				# 3 chiavi (prey_id: int, prey_species: String, prey_macro_coords: Vector2i), le stesse per tutti
				# gli step della caccia (vedi hunt.tres): stessa preda. ApproachPreyAction le riceve così come
				# sono; AimAction/ThrowAction (2026-09-26, mira e tiro separati) ricevono un CombatTarget animale
				# costruito da queste. HUNT (vecchia HuntAction, non più usata dai .tres) = ThrowAction.
				if step_definition.context_keys.size() < 3:
					push_error("TaskFactory.build_task: context_keys insufficienti (servono 3: prey_id, prey_species, prey_macro_coords) per step della caccia (APPROACH_PREY/AIM/THROW) di TaskDefinition '%s'." % definition.task_name)
					continue
				var prey_id_key: String = step_definition.context_keys[0]
				var prey_species_key: String = step_definition.context_keys[1]
				var prey_macro_key: String = step_definition.context_keys[2]
				if not context.has(prey_id_key) or not context.has(prey_species_key) or not context.has(prey_macro_key):
					push_error("TaskFactory.build_task: una o più chiavi di contesto mancanti ('%s'/'%s'/'%s') per step della caccia (APPROACH_PREY/AIM/THROW) di TaskDefinition '%s'." % [
						prey_id_key, prey_species_key, prey_macro_key, definition.task_name
					])
					continue
				var prey_id := int(context[prey_id_key])
				var prey_species := String(context[prey_species_key])
				var prey_macro := Vector2i(context[prey_macro_key])
				if step_definition.action_type == TaskTypes.ActionType.APPROACH_PREY:
					steps.append(ApproachPreyAction.new(prey_id, prey_species, prey_macro))
				else:
					var combat_target := CombatTarget.for_animal(prey_id, prey_species, prey_macro)
					if step_definition.action_type == TaskTypes.ActionType.AIM:
						steps.append(AimAction.new(combat_target))
					else:
						steps.append(ThrowAction.new(combat_target))
				step_descriptions.append(step_definition.step_description)
			_:
				push_error("TaskFactory.build_task: ActionType %d non supportato (TaskDefinition '%s')." % [
					step_definition.action_type, definition.task_name
				])
	# Pulizia STRUTTURALE (2026-09-10) — vedi il commento su consumed_context_keys sopra: rimuove da
	# `context` (lo STESSO Dictionary che diventa task.context subito sotto, per riferimento — non
	# una copia) tutte le chiavi appena raccolte, PRIMA dell'assegnazione. `context.erase(key)` su
	# una chiave già assente non solleva errori (ritorna semplicemente false), quindi duplicati in
	# consumed_context_keys (es. due step diversi che dichiarassero la stessa chiave) sono innocui.
	for key in consumed_context_keys:
		context.erase(key)
	var task := Task.new(steps)
	task.context = context
	# task_name/step_descriptions (2026-09-07) — copiati da TaskDefinition, mai lasciati vuoti per
	# una Task nata da una vera ricetta: vedi Task.print_cost_summary/get_activity_description, i
	# consumatori.
	task.task_name = definition.task_name
	task.step_descriptions = step_descriptions
	# allowed_age_bands (2026-09-13, richiesta utente, Play Task CHILD-only) — copiato da
	# TaskDefinition, stesso schema di task_name/step_descriptions sopra. Vedi Task.allowed_
	# age_bands/HumanIndividual.assign_task per il consumatore.
	task.allowed_age_bands = definition.allowed_age_bands
	# interrupt_priority/is_suspendable (2026-09-13, richiesta utente, in preparazione al sistema di
	# interrupt da stamina critica) — copiati da TaskDefinition, stesso schema di allowed_age_bands
	# sopra. Nessun collegamento a logica di interrupt ancora: solo il dato copiato.
	task.interrupt_priority = definition.interrupt_priority
	task.is_suspendable = definition.is_suspendable
	# is_idle_activity (2026-09-16, richiesta utente, fix bordo macrocella) — copiato da
	# TaskDefinition, stesso schema di interrupt_priority/is_suspendable sopra.
	task.is_idle_activity = definition.is_idle_activity
	task.is_urgent = definition.is_urgent
	return task
