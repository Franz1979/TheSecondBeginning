class_name TaskTypes

# Single source di verità per gli enum del dominio Task/Action (2026-09-07, richiesta utente,
# riorganizzazione Action/Task) — stesso ruolo/stesso principio di GameTypes.gd (mondo simulato) e
# HumanTypes.gd (dominio umano): un file dedicato per dominio, nessuno dei tre referenzia gli
# altri due. Nessun `extends` (stesso stile di HumanTypes.gd) — puro contenitore di enum, mai
# istanziato.

# Un valore per ogni sottoclasse concreta di Action esistente (WalkAction/RestAction/ThinkAction/
# UnloadAction/PickUpAction) — usato da TaskStepDefinition (vedi task_step_definition.gd) per
# dichiarare QUALE Action istanziare senza che una TaskDefinition/.tres debba referenziare
# direttamente uno script Action concreto; TaskFactory.build_task (vedi task_factory.gd) legge
# questo enum per decidere il case giusto. THINK/UNLOAD aggiunti (2026-09-08, richiesta utente —
# persistenza Task/Action su save/load, vedi TaskPersistenceService; UNLOAD rinominato da DEPOSIT
# il 2026-09-09 insieme a DepositAction->UnloadAction, stesso valore intero — vedi
# TaskPersistenceService per la nota di compatibilità): TaskFactory.build_task NON li
# supporta ancora (nessuna TaskDefinition li usa oggi, solo Task costruite a mano in debug/
# TaskPersistenceService), ma servono comunque a IDENTIFICARE il tipo concreto di uno step salvato —
# stesso enum, due consumatori. PICKUP aggiunto (2026-09-08, richiesta utente, Step 2 del piano
# raccolta/trasporto) — stesso trattamento di THINK/UNLOAD: solo il valore enum, PickUpAction
# esiste (vedi gameplay/scripts/actions/PickUpAction.gd) ma non è ancora cablata in TaskFactory né
# in TaskPersistenceService, testabile solo via i debug hook di GameScene in questo passo. Estendere
# qui (mai altrove) quando arriveranno nuove Action concrete — HARVEST/BUILD, ... — aggiungendo il
# case corrispondente in TaskFactory E in TaskPersistenceService quando toccherà anche a loro.
enum ActionType {
	WALK,
	REST,
	THINK,
	UNLOAD,
	PICKUP,
	# SETUP_SITE (2026-09-10, richiesta utente — prima porzione della Build Task: trigger di
	# piazzamento + SetupSiteAction) — AGGIUNTO IN CODA, mai inserito in mezzo: gli enum precedenti
	# sono già persistiti come interi grezzi nei save esistenti (vedi TaskPersistenceService), un
	# inserimento a metà lista sposterebbe i valori di UNLOAD/PICKUP rompendo quei salvataggi. Vedi
	# gameplay/scripts/actions/SetupSiteAction.gd.
	SETUP_SITE,
	# CLEAR (2026-09-11, richiesta utente — terzo step della Build Task: rimozione vegetazione +
	# riserva spazio edificio, dopo Walk→SetupSite) — STESSO principio di SETUP_SITE sopra, AGGIUNTO
	# IN CODA. Vedi gameplay/scripts/actions/ClearAction.gd.
	CLEAR,
	# BUILD (2026-09-11, richiesta utente — quarto e ultimo step della Build Task: accumulo lavoro
	# giornaliero fino a required_labor, dopo Walk→SetupSite→Clear) — STESSO principio di SETUP_SITE/
	# CLEAR sopra, AGGIUNTO IN CODA. Vedi gameplay/scripts/actions/BuildAction.gd.
	BUILD,
	# LOOK_AROUND (2026-09-12, richiesta utente — Wander Task: Walk→LookAround→Walk→LookAround→Walk)
	# — STESSO principio di SETUP_SITE/CLEAR/BUILD sopra, AGGIUNTO IN CODA. Vedi
	# gameplay/scripts/actions/LookAroundAction.gd.
	LOOK_AROUND,
	# RETRIEVE (2026-09-12, richiesta utente — RetrieveAction: prelievo di una quantità di risorsa da
	# un edificio, operazione simmetrica di UNLOAD ramo RESOURCE ma in prelievo) — STESSO principio di
	# SETUP_SITE/CLEAR/BUILD/LOOK_AROUND sopra, AGGIUNTO IN CODA. TaskFactory.build_task e
	# TaskPersistenceService la supportano già entrambi da questo stesso passo — nessuna
	# TaskDefinition la usa ancora (nessun trigger/Task di trasporto materiale completa esiste ancora,
	# arriverà in un giro successivo). Vedi gameplay/scripts/actions/RetrieveAction.gd.
	RETRIEVE,
	# RUN/JUMP (2026-09-13, richiesta utente — preparazione della futura Task Play, non ancora
	# costruita in questo passo) — STESSO principio di SETUP_SITE/CLEAR/BUILD/LOOK_AROUND/RETRIEVE
	# sopra, AGGIUNTI IN CODA. TaskFactory.build_task e TaskPersistenceService li supportano già
	# entrambi da questo stesso passo — nessuna TaskDefinition li usa ancora (nessun trigger esiste
	# ancora). Vedi gameplay/scripts/actions/RunAction.gd/JumpAction.gd.
	RUN,
	JUMP,
	# RESTOCK_POUCH (2026-09-19, richiesta utente - RestockPouchAction: preleva cibo da un edificio
	# direttamente nelle provviste, senza passare dallo zaino) - STESSO principio di RETRIEVE/RUN/JUMP
	# sopra, AGGIUNTO IN CODA. TaskFactory.build_task e TaskPersistenceService la supportano gia'
	# entrambi da questo stesso passo - nessuna TaskDefinition la usa ancora. Vedi
	# gameplay/scripts/actions/RestockPouchAction.gd.
	RESTOCK_POUCH,
	# PRODUCE (2026-09-23, richiesta utente — ProduceAction, sistema di produzione: Walk→Produce, vedi
	# produce.tres) — AGGIUNTO IN CODA come ogni valore precedente. TaskFactory.build_task e
	# TaskPersistenceService lo supportano entrambi. Vedi gameplay/scripts/actions/ProduceAction.gd.
	PRODUCE,
	# APPROACH_PREY/HUNT (2026-09-26, richiesta utente — caccia, step 2: ApproachPreyAction e la vecchia HuntAction,
	# vedi hunt.tres) — AGGIUNTI IN CODA come ogni valore precedente. TaskFactory.build_task e
	# TaskPersistenceService li supportano entrambi.
	APPROACH_PREY,
	# HUNT: la vecchia HuntAction, SOSTITUITA il 2026-09-26 da AIM + THROW. Il valore resta (i .tres e i
	# salvataggi usano i numeri, mai riordinare): un salvataggio che lo contiene viene ricostruito come
	# ThrowAction (vedi TaskPersistenceService._build_step).
	HUNT,
	# AIM/THROW (2026-09-26, richiesta utente — caccia: mira e tiro separati, AimAction/ThrowAction, vedi
	# hunt.tres) — AGGIUNTI IN CODA. TaskFactory.build_task e TaskPersistenceService li supportano entrambi.
	AIM,
	THROW,
	# RECOVER_WEAPON (2026-09-26, richiesta utente — recupero dell'arma scagliata, RecoverWeaponAction) —
	# AGGIUNTO IN CODA. Mai in un .tres: lo step è inserito a metà Task dopo un lancio; lo supporta solo
	# TaskPersistenceService.
	RECOVER_WEAPON,
	# BUTCHER (2026-09-26, richiesta utente — macellazione, ButcherAction, vedi butcher.tres) — AGGIUNTO IN CODA.
	# TaskFactory.build_task e TaskPersistenceService lo supportano entrambi.
	BUTCHER,
	# DEMOLISH (2026-09-27, richiesta utente — demolizione come Task, DemolishAction, vedi demolish.tres) — AGGIUNTO IN
	# CODA. TaskFactory.build_task e TaskPersistenceService lo supportano entrambi.
	DEMOLISH,
	# Ricerca della cella dentro la zona di raccolta (2026-09-27, work areas passo 2 — SearchHaulZoneAction).
	SEARCH_HAUL_ZONE,
	# Pattuglia di una zona per la caccia (2026-10-01, caccia nelle zone passo 2a — PatrolAreaAction, vedi
	# hunt_zone.tres). AGGIUNTO IN CODA. TaskFactory.build_task e TaskPersistenceService lo supportano entrambi.
	PATROL_AREA,
	# Celebrazione di un rito presso un edificio religioso (2026-10-02, task Rite — RiteAction, vedi rite.tres).
	# AGGIUNTO IN CODA (i .tres salvano il valore numerico, 23). TaskFactory.build_task e TaskPersistenceService lo
	# supportano entrambi.
	RITE,
	# Trasporto dei corpi al cumulo sepolcrale (2026-10-04, cumulo sepolcrale passo 2 — PickUpBodyAction,
	# CarryBodyAction, PutDownBodyAction, vedi bury.tres). AGGIUNTI IN CODA (24, 25, 26). TaskFactory.build_task e
	# TaskPersistenceService li supportano entrambi.
	PICKUP_BODY,
	CARRY_BODY,
	PUT_DOWN_BODY,
	# Corteo (2026-10-04, FollowIndividualAction, vedi procession.tres): segue un pipottino. AGGIUNTO IN CODA (27).
	FOLLOW_INDIVIDUAL,
	# Taglio di una pianta (2026-10-04, CutAction, vedi cut.tres). AGGIUNTO IN CODA (28).
	CUT,
	# Estrazione della pietra da una roccia (2026-10-05, QuarryAction, vedi quarry.tres). AGGIUNTO IN CODA (29).
	QUARRY,
	# Attesa al punto di assegnazione (2026-10-09, WaitAtPointAction, vedi seek_job.tres). AGGIUNTO IN CODA (30).
	WAIT_AT_POINT,
	# Riparazione di un edificio completo (2026-10-10, RepairAction, vedi repair.tres). AGGIUNTO IN CODA (31).
	REPAIR,
	# INVENTORY (2026-10-11, gestore del magazzino — InventoryAction, inventory.tres) — AGGIUNTO IN CODA (32).
	INVENTORY,
	# TALK (2026-10-13, socialità — TalkAction, talk.tres) — AGGIUNTO IN CODA (33).
	TALK,
	# SOCIAL_RITE_ATTEND (2026-10-14, riti sociali — SocialRiteAttendAction, task costruita da SocialRiteService; nato come
	# BANQUET_ATTEND, stesso valore) — IN CODA (34).
	SOCIAL_RITE_ATTEND,
	# REMEDY (2026-10-25, autocura — RemedyAction, take_remedy.tres) — IN CODA (35).
	REMEDY,
	# WAIT_FOR_SAFETY (2026-10-30, fuga dal pericolo — WaitForSafetyAction, flee.tres) — IN CODA (36).
	WAIT_FOR_SAFETY,
	# DRINK (2026-10-30, sete — DrinkAction, drink.tres/emergency_drink.tres) — IN CODA (37).
	DRINK,
	# FISH (2026-10-31, pesca con la lenza nel ruscello — FishAction, fish.tres) — IN CODA (38).
	FISH,
	# SLAUGHTER (2026-11-04, Macella sugli animali domestici — SlaughterAction, slaughter.tres) — IN CODA (39).
	SLAUGHTER,
	# FILL_JAR (2026-11-06, giare d'acqua — FillJarAction, fill_jar.tres) — IN CODA (40).
	FILL_JAR,
	# TAKE_JAR / PUT_JAR (2026-11-06, giare — TakeJarAction/PutJarAction, fill_jar.tres) — IN CODA (41, 42).
	TAKE_JAR,
	PUT_JAR,
	# TAKE_SOUP_INGREDIENTS / COOK_SOUP (2026-11-07, zuppa di casa — TakeSoupIngredientsAction/CookSoupAction,
	# cook_soup.tres) — IN CODA (43, 44).
	TAKE_SOUP_INGREDIENTS,
	COOK_SOUP,
	# TAKE_TRAP / SET_TRAP (2026-11-07, trappole — TakeTrapAction/SetTrapAction, place_trap.tres) — IN CODA (45, 46).
	TAKE_TRAP,
	SET_TRAP,
	# EMPTY_TRAP (2026-11-07, svuotamento delle trappole — EmptyTrapAction, empty_trap.tres) — IN CODA (47).
	EMPTY_TRAP,
	# KEEP_ANIMAL (2026-11-12, animali vivi dei cesti nella tettoia delle gabbie — KeepAnimalAction, solo tappa aggiunta
	# a fine giro) — IN CODA (48).
	KEEP_ANIMAL,
	# PIT_DRIVE (2026-11-14, spinta verso le fosse — PitDriveAction, pit_drive.tres) — IN CODA (49).
	PIT_DRIVE,
	# TAKE_SEEDS / SOW (2026-11-15, Semina dell'orto e dei campi — TakeSeedsAction/SowAction, sow.tres) — IN CODA (50, 51).
	TAKE_SEEDS,
	SOW,
	# REAP (2026-11-15, Mietitura — ReapAction, reap.tres) — IN CODA (52).
	REAP,
	# RETILL (2026-11-15, Rizollatura del campo — RetillAction, retill.tres) — IN CODA (53).
	RETILL,
	# TAKE_ANIMALS (2026-11-16, Trasferisci animali — TakeAnimalsAction, transfer_animals.tres) — IN CODA (54).
	TAKE_ANIMALS,
	# PUT_HALTER (2026-11-18, Conduci al recinto — PutHalterAction, lead_animal.tres) — IN CODA (55).
	PUT_HALTER,
	# BEAT_FLAMES (2026-11-28, incendio passo 2b — BeatFlamesAction, extinguish_fire.tres) — IN CODA (56).
	BEAT_FLAMES,
	# FIRE_WATER (2026-11-28, incendio passo 3 — FireWaterAction: attingi/getta, inserita da FirefightingService) — IN CODA (57).
	FIRE_WATER,
	# NEGOTIATE (2026-11-29, scambio col mercante — MerchantNegotiateAction, trade_negotiate.tres) — IN CODA (58).
	NEGOTIATE,
	# DELIVER_TO_MERCHANTS (2026-11-29, scambio col mercante passo B — MerchantDeliverAction, trade_deliver.tres) — IN CODA (59).
	DELIVER_TO_MERCHANTS,
	# TAKE_ANIMAL_FOR_MERCHANTS (2026-11-29, animali venduti ai mercanti — MerchantTakeAnimalAction,
	# trade_deliver_animal.tres) — IN CODA (60).
	TAKE_ANIMAL_FOR_MERCHANTS,
	# GATE (2026-12-05, aprire o chiudere un cancello come lavoro — GateAction, gate.tres) — IN CODA (61).
	GATE,
	# BAND_TALK (2026-12-06, Parlaci con la banda — BandTalkAction, band_talk.tres) — IN CODA (62).
	BAND_TALK,
	# CAPTIVE (2026-12-07, rapito dalla banda — CaptiveAction, captive.tres) — IN CODA (63).
	CAPTIVE,
	# COMBAT_DUEL (2026-12-07, scontro uno contro uno con un razziatore — CombatDuelAction, combat_duel.tres) — IN CODA (64).
	COMBAT_DUEL,
	# SHOW_FORCE (2026-12-12, schierati davanti alla banda — ShowForceAction, show_force.tres) — IN CODA (65).
	SHOW_FORCE,
	# RALLY (2026-12-13, raduno degli abitanti armati alla bandierina — RallyAction, rally.tres) — IN CODA (66).
	RALLY,
}

# Categorie di tool richiedibili da un'Action (2026-09-08, richiesta utente — SOLO struttura dati,
# nessuna logica di verifica/possesso ancora: vedi Action.required_tool_categories). Valori
# INDICATIVI, solo per fissare il pattern — da espandere quando arriverà il vero sistema tool
# (equip/verifica/PickUp), stesso principio "non un caso ipotetico anticipato" già seguito per
# BuildingTypes.Category/SecondaryResourceTypes.Category: si aggiungono voci qui quando servirà
# davvero, mai in anticipo.
# BUTCHERING/COMBAT (2026-09-25, richiesta utente — campi degli attrezzi) aggiunti IN FONDO: i .tres
# salvano il valore numerico (vedi SecondaryResourceRules.tool_categories), mai riordinare.
enum ToolCategory {
	HUNTING,
	CUTTING,
	DIGGING,
	CRAFTING,
	BUTCHERING,
	COMBAT,
	# SEWING (2026-09-27, richiesta utente — punteruolo d'osso, bone_awl.tres) aggiunto IN FONDO, stesso motivo.
	SEWING,
	# CARRYING (2026-09-27, richiesta utente — sacca di pelle, hide_bag.tres) aggiunto IN FONDO, stesso motivo.
	# Nessuna Action la richiede: la sacca non si usura (max_uses = 0).
	CARRYING,
	# CHOPPING (2026-09-28, richiesta utente) aggiunto IN FONDO, stesso motivo: abbattere/sgrossare legno — più
	# specifica di CUTTING (che il coltello copre). Richiesta dalla task Cut per abbattere alberi e
	# arbusti (CutAction, dal 2026-10-04 l'unico modo: piazzamento e pulizia del cantiere non la usano più).
	CHOPPING,
	# AMMO (2026-10-04, richiesta utente — mazzo di frecce, arrow_bundle.tres) aggiunto IN FONDO, stesso motivo: le
	# munizioni di un'arma che non si lancia (l'arco). Nessuna logica la legge ancora: la caccia con l'arco arriva dopo.
	AMMO,
	# TOWING (2026-10-23, richiesta utente — travois, travois.tres) aggiunto IN FONDO, stesso motivo: un mezzo da trainare,
	# non da cintura (per questo non CARRYING, che le regole della sacca mettono in cintura). Nessuna Action la richiede.
	TOWING,
	# CONTAINER (2026-10-24, richiesta utente — ciotola di pietra, stone_bowl.tres) aggiunto IN FONDO, stesso motivo: un
	# recipiente. Nessuna ricetta la richiede ancora: servirà al rimedio con le erbe medicinali e alle ricette future.
	CONTAINER,
	# WATERSKIN (2026-10-30, richiesta utente — otre, waterskin.tres) aggiunto IN FONDO, stesso motivo: una riserva d'acqua
	# in cintura (SecondaryResourceRules.water_capacity), letta da ThirstService. Nessuna Action la richiede.
	WATERSKIN,
	# FISHING (2026-10-31, richiesta utente — lenza, fishing_line.tres) aggiunto IN FONDO, stesso motivo: senza uno
	# strumento da pesca non si pesca (niente idea, come la caccia con la lancia). Nessuna Action la richiede ancora.
	FISHING,
	# TRAP (2026-11-07, richiesta utente — rete per uccelli, bird_net.tres) aggiunto IN FONDO, stesso motivo: una trappola
	# da piazzare, mai da cintura. Nessuna Action la richiede, così nessuno se la prende in cintura.
	TRAP,
	# SOWING e REAPING (2026-11-15, richiesta utente — bastone da scavo e falcetto di selce, ramo piante) aggiunte IN FONDO,
	# stesso motivo: seminare e mietere nell'orto delle prove e poi nel campo. Separate da DIGGING/CUTTING perché il bastone
	# non deve valere per la cava né il falcetto come coltello. Nessuna Action le richiede ancora.
	SOWING,
	REAPING,
	# POUNDING e GRINDING (2026-11-15, richiesta utente — mortaio e macina a sella, Casa delle granaglie) aggiunte IN FONDO,
	# stesso motivo: pestare orzo e avena col mortaio, macinare grano e segale con la sella. Separate perché il mortaio
	# non deve valere come macina né viceversa. Nessuna Action le richiede ancora.
	POUNDING,
	GRINDING,
	# LEADING (2026-11-18, richiesta utente — cavezza, halter.tres) aggiunta IN FONDO, stesso motivo: condurre a piedi un
	# animale vivo (dall'imbuto al recinto, poi alla stalla). Nessuna Action la richiede ancora.
	LEADING,
	# SPINNING (2026-12-13, richiesta utente — fuso, spindle.tres, Filatura) aggiunta IN FONDO, stesso motivo: filare la
	# fibra di lino al Filatoio. Nessuna Action la richiede: solo la ricetta del filo di lino.
	SPINNING,
}
