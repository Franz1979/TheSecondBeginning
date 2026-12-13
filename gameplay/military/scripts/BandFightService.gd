class_name BandFightService
extends RefCounted

# Scontro durante la razzia (2026-12-07, richiesta utente — livello non organizzato, senza capo villaggio). Usa le regole
# generiche del colpo (CombatService, Combatant); qui solo chi entra nello scontro, contro chi, quando e cosa succede
# dopo. Stateless, funzioni statiche. Passo 2a: uno contro uno; passo 2b.1: più contro uno.
#
# Chi entra (try_engage, da BandRaidService.scare_villagers, prima della fuga): uomini e donne adulti (fascia fertile o
# matura), non rapiti né malati, che non stanno già scappando, con almeno il 40% di salute e GIÀ in cintura un'arma
# Combattimento da corpo a corpo (coltello compreso) o arco con frecce (arciere, 2b.2: vedi sotto). Nessuno va a
# prendere armi apposta. Bersaglio: un razziatore entro ENGAGE_RADIUS, libero (scontro nuovo, uno contro uno) o già in uno
# scontro (si unisce, 2b.1), con meno di MAX_ATTACKERS dei nostri addosso; prima quello con meno dei nostri addosso, poi chi
# sta combattendo (si aiuta chi è in meno), poi il più vicino. Chi non ne ha uno a tiro scappa come prima.
# I razziatori si uniscono anche loro (_raiders_join, ogni giro): un razziatore libero (non in scontro, non ferito, senza
# rapito, in razzia, fuori dal varco) entro ENGAGE_RADIUS da uno dei nostri che combatte contro la banda prende lui come
# bersaglio, al massimo MAX_ATTACKERS razziatori su uno; prima in aiuto del compagno con più dei nostri addosso.
#
# Bersagli: ogni combattente ne ha uno (abitante: il razziatore nel context del compito del duello; razziatore:
# MEMBER_FIGHT_WITH, l'id dell'abitante). Ogni CombatService.EXCHANGE_INTERVAL_DAYS (un secondo reale a 1×) un giro per
# banda: chi è a portata del suo bersaglio (REACH_DISTANCE) colpisce:
#   - io miro a lui e lui mira a me: scambio conteso (CombatService.melee_exchange);
#   - io miro a lui e lui combatte con un altro: colpo di fianco (side_strike: lui non risponde, la sua difesa conta).
# Chi scende sotto il 40% si volta: colpo alle spalle da CIASCUN avversario a portata che lo aveva come bersaglio (una volta
# a testa per scontro); se sopravvive l'abitante scappa dai razziatori come gli altri, il razziatore molla il rapito,
# smette di razziare e torna dove la banda si era fermata al passo dei feriti ("wounded", nessuno lo affronta più).
# Perso il bersaglio (morto, scappato) si passa a un altro: prima chi ha noi come bersaglio, poi un nemico che combatte
# entro ENGAGE_RADIUS con meno di MAX_ATTACKERS addosso. Nessuno: per l'abitante lo scontro finisce, il razziatore riprende
# la razzia. Chi resta APPROACH_TIMEOUT_DAYS senza avvicinarsi al bersaglio (ostacoli) lascia perdere: il conto riparte
# ogni volta che guadagna almeno APPROACH_PROGRESS_STEP sulla distanza più corta raggiunta (2026-12-08, abitanti e cani;
# prima era un tempo fisso dall'inizio e chi partiva lontano non arrivava in tempo; poi anche i razziatori,
# MEMBER_BEST_DISTANCE, non salvato).
#
# Dopo lo scontro, per l'abitante vivo che ha combattuto: ferita da battaglia (CombatService.end_fight), un uso dell'arma,
# skill Militare +SKILL_PER_FIGHT (più +SKILL_PER_HIT a ogni colpo a segno e +SKILL_PER_KILL a chi dà il colpo che
# uccide). Resoconto della razzia in VisitorParty.band_combat.
#
# Nel membro della banda: MEMBER_UID (fisso), MEMBER_FIGHT_WITH, MEMBER_FIGHT_SINCE, MEMBER_FIGHT_STARTED, MEMBER_WOUNDED
# (salvati, VisitorParty). Nel context del compito del duello: CONTEXT_PARTY_ID, CONTEXT_MEMBER_UID (bersaglio),
# CONTEXT_SINCE, CONTEXT_STARTED, CONTEXT_OVER (salvati col compito).
#
# Arcieri (2026-12-07, passo 2b.2, decisioni utente): chi ha in cintura un'arma a munizioni con la munizione (oggi arco e
# frecce; il razziatore con l'arco parte con un mazzo) è arciere. Non va a contatto: sta tra ARCHER_MIN_DISTANCE e la
# gittata dell'arma (max_range, 6 per l'arco) dal bersaglio e a ogni giro tira una freccia (side_strike da lontano: il
# bersaglio non risponde, conta la sua difesa da lontano). Gli arcieri NON contano nel limite di MAX_ATTACKERS (che vale per
# chi sta a contatto), entrano e si uniscono entro la gittata invece che entro ENGAGE_RADIUS, e scelgono prima un nemico che
# sta combattendo. Raggiunto a contatto da un nemico da mischia: arretra (non tira, nessun colpo alle spalle: non scappa);
# se dopo un giro (EXCHANGE_INTERVAL_DAYS) è ancora a contatto è "messo alle strette" (CONTEXT_CORNERED / MEMBER_CORNERED):
# prende quel nemico come bersaglio e combatte da vicino con la migliore arma da mischia, a mani nude se non ne ha; libero
# dal contatto torna a tirare. Finite le frecce: con un'arma da mischia va a contatto come gli altri; senza, esce dallo
# scontro (l'abitante si mette al sicuro come chi scappa, il razziatore torna a razziare).
# Fuori dal 2b.2: colpire un compagno per sbaglio, la freccia disegnata.
#
# Inseguimento (2026-12-07, passo 2b.4, decisioni utente; vale per i due lati): chi si volta per scappare (sotto il 40%)
# è inseguito da chi lo aveva come bersaglio, se è più veloce di lui (le ferite rallentano: CombatService.speed_factor,
# anche per i nostri), il razziatore solo se non porta via un rapito. L'arciere non corre: tira finché lo ha a gittata.
# Ogni giro chi lo ha a portata (o a gittata) lo colpisce senza la sua difesa (CombatService.chase_strike). Finisce dopo
# CHASE_MAX_DAYS, o quando il fuggiasco è a più di CHASE_MAX_DISTANCE da dove ha cominciato a scappare, o esce dalla
# gittata dell'arciere: poi si cerca un altro bersaglio come quando lo si perde. L'inseguimento è scontro in corso (la
# banda non se ne va). Inseguitore abitante: CONTEXT_CHASE_* nel compito del duello; razziatore: MEMBER_CHASE_*.
# Ferite gravi (tick_critical, ogni fotogramma): sotto il 20% (CombatService.CRAWL_HEALTH_RATIO) per CRITICAL_DAYS si
# muore. Abitante: solo con la ferita da battaglia, conto in HumanIndividual.critical_wound_since (salvato); il rimedio
# preso sulla ferita (l'unguento, HealthConditionService.KEY_REMEDY) ferma il conto quel giorno; muore per le ferite
# (wound_death_emitter, causa WOUNDS: nel resoconto "morto per le ferite"). Razziatore: MEMBER_CRITICAL_SINCE, finché la
# banda è sulla mappa; muore lasciando corpo e mucchio come in combattimento.
#
# Cani (2026-12-07, passo 2b.5): BandDogFightService. Un razziatore può avere come bersaglio un cane invece di un abitante
# (MEMBER_FIGHT_DOG, solo se MEMBER_FIGHT_WITH è -1); i cani a contatto contano nel limite di MAX_ATTACKERS (_melee_on),
# danno il colpo alle spalle a chi si volta e inseguono chi scappa come gli abitanti.

const ENGAGE_RADIUS: float = 5.0
const REACH_DISTANCE: float = 1.0
# Margine oltre REACH_DISTANCE entro cui si colpisce (chi si avvicina si ferma a REACH_DISTANCE).
const REACH_MARGIN: float = 0.3
const APPROACH_TIMEOUT_DAYS: float = 0.25
const APPROACH_PROGRESS_STEP: float = 0.2
const MAX_ATTACKERS: int = 3
# Armati contro la razzia (2026-12-08, richiesta utente: con l'entrata entro 5 scappavano tutti prima, vedendo la razzia
# a 10): l'armato attacca un razziatore entro ENGAGE_SIGHT_RADIUS (= BandRaidService.RAID_SIGHT_RADIUS) invece di
# scappare, se non è in inferiorità.
const ENGAGE_SIGHT_RADIUS: float = 10.0
# Inferiorità (2b.3, 2026-12-08, attiva): in inferiorità se i nemici armati (non feriti, senza rapito, arcieri compresi)
# superano gli alleati armati (sé compreso: abitanti che combattono o potrebbero combattere e non scappano, cani che
# combattono) di almeno INFERIORITY_MARGIN. Prima di entrare si contano entro ENGAGE_SIGHT_RADIUS (quello che vede):
# in inferiorità non attacca e scappa come gli altri, senza colpi alle spalle. Durante lo scontro, a ogni giro, entro
# ENGAGE_RADIUS: in inferiorità si volta e scappa, colpo alle spalle da ciascun avversario a portata (una volta a testa)
# e inseguimento come per il ferito. I razziatori non scappano per inferiorità; chi lotta col suo rapitore nemmeno.
# Il log riporta anche la regola stretta (nemici > alleati) per confrontare le soglie.
const INFERIORITY_MARGIN: int = 2
# Lotta del rapito (2026-12-08, richiesta utente). L'adulto afferrato (BandRaidService.try_kidnap, would_struggle) lotta
# col razziatore che lo tiene: compito del duello con CONTEXT_STRUGGLE, il razziatore ha lui come bersaglio e
# MEMBER_STRUGGLE; scambi contesi a ogni giro, con l'arma della cintura o a mani nude. È uno scontro dei nostri: gli
# armati entro ENGAGE_RADIUS e i cani entro guard_help_radius accorrono come sempre. Gli altri razziatori non si uniscono
# contro di lui (lo tengono, non serve). Finita STRUGGLE_DAYS: se nessuno (abitante o cane) ha quel razziatore come
# bersaglio viene portato via (BandRaidService.take_captive); altrimenti la lotta continua finché: il razziatore cade,
# scappa ferito o lascia → libero; lui scende sotto il 40% → portato via (non scappa, niente colpi alle spalle); nessuno
# lo aiuta più → portato via. Non scappa mai per inferiorità. La banda che se ne va (end_struggles) porta via chi lotta
# ancora. Stato non salvato, come il resto dello scontro.
const STRUGGLE_DAYS: float = 0.25
const CONTEXT_STRUGGLE := "duel_struggle"
const CONTEXT_STRUGGLE_UNTIL := "duel_struggle_until"
const MEMBER_STRUGGLE := "struggle_with"
const SKILL_PER_FIGHT: float = 1.0
const SKILL_PER_HIT: float = 1.0
const SKILL_PER_KILL: float = 5.0
# Arciere (2b.2): distanza minima dal bersaglio; si mette a gittata − ARCHER_RANGE_MARGIN quando si avvicina.
const ARCHER_MIN_DISTANCE: float = 3.0
const ARCHER_RANGE_MARGIN: float = 1.0
# Inseguimento (2b.4).
const CHASE_MAX_DISTANCE: float = 10.0
const CHASE_MAX_DAYS: float = 1.0 / 8.0
# Ferite gravi (2b.4): giorni sotto il 20% prima di morire.
const CRITICAL_DAYS: float = 1.0

const DUEL_TASK_DEFINITION_PATH := "res://gameplay/scripts/tasks/definitions/combat_duel.tres"
const DUEL_TASK_NAME := "task_combat_duel_name"
const CONTEXT_PARTY_ID := "duel_party_id"
const CONTEXT_MEMBER_UID := "duel_member_uid"
const CONTEXT_OVER := "duel_over"
const CONTEXT_SINCE := "duel_since"
# Distanza più corta dal bersaglio raggiunta nell'avvicinamento (2026-12-08); assente = nessuna.
const CONTEXT_BEST_DISTANCE := "duel_best_distance"
const CONTEXT_STARTED := "duel_started"
# Arciere (2b.2): tira adesso (ha arco e frecce), gittata, messo alle strette, da quando ha un nemico a contatto; armi usate
# (si consumano una volta a fine scontro).
const CONTEXT_ARCHER := "duel_archer"
const CONTEXT_RANGE := "duel_range"
const CONTEXT_CORNERED := "duel_cornered"
const CONTEXT_CONTACT_SINCE := "duel_contact_since"
const CONTEXT_USED := "duel_used"
const CONTEXT_INFERIOR := "duel_inferior"
# Inseguimento (2b.4): da quando e da dove è cominciata la fuga del razziatore inseguito (bersaglio = CONTEXT_MEMBER_UID).
const CONTEXT_CHASE_SINCE := "duel_chase_since"
const CONTEXT_CHASE_FROM_X := "duel_chase_from_x"
const CONTEXT_CHASE_FROM_Y := "duel_chase_from_y"

const MEMBER_UID := "uid"
const MEMBER_FIGHT_WITH := "fight_with"
const MEMBER_FIGHT_SINCE := "fight_since"
# Distanza più corta dal bersaglio raggiunta nell'avvicinamento (2026-12-08, approach_progress). Non salvata.
const MEMBER_BEST_DISTANCE := "fight_best_distance"
# Non più usato dal 2b.1 (un giro per banda, VisitorParty.band_fight_next); resta nei salvataggi.
const MEMBER_NEXT_EXCHANGE := "fight_next"
const MEMBER_FIGHT_STARTED := "fight_started"
const MEMBER_WOUNDED := "wounded"
# Arciere della banda messo alle strette e da quando ha un nemico a contatto (2b.2; non salvati: dopo un caricamento si
# riparte liberi).
const MEMBER_CORNERED := "cornered"
const MEMBER_CONTACT_SINCE := "contact_since"
# Inseguimento e ferite gravi (2b.4; non salvati).
const MEMBER_CHASE_SINCE := "chase_since"
const MEMBER_CHASE_FROM := "chase_from"
const MEMBER_CRITICAL_SINCE := "critical_since"
# Cane preso di mira (2b.5, DomesticAnimal.id), -1 nessuno; vale solo con MEMBER_FIGHT_WITH -1. Non salvato (lo stato dei
# cani non si salva: dopo un caricamento il razziatore torna libero).
const MEMBER_FIGHT_DOG := "fight_dog"

# Morte per le ferite di un abitante (2b.4): GameScene la collega a GameTimeService.kill_individual_now con la causa WOUNDS.
static var wound_death_emitter: Callable

# Chiavi di VisitorParty.band_combat.
const REPORT_FIGHTS := "fights"
const REPORT_KILLED := "killed"
const REPORT_WOUNDED := "wounded"
const REPORT_FREED := "freed"
const REPORT_ENEMIES_FALLEN := "enemies_fallen"
const REPORT_ENEMIES_FLED := "enemies_fled"
# Banda rotta (2026-12-07, richiesta utente — perdite della banda): persa metà degli uomini, contando i caduti
# (VisitorParty.band_losses, BandBreachService.register_loss da CombatService.kill_enemy) e i feriti scappati verso la
# sosta, la banda smette di razziare e di combattere e scappa subito col bottino e i rapiti che ha (_check_rout); gli
# scontri si chiudono, gli inseguimenti finiscono. Esito "respinta in combattimento" anche con bottino (BandVisitService).
const REPORT_ROUTED := "routed"
# Cani caduti e feriti (2b.5): id degli animali (BandDogFightService).
const REPORT_DOGS_KILLED := "dogs_killed"
const REPORT_DOGS_WOUNDED := "dogs_wounded"


# --- Chi entra nello scontro ---

static func can_fight(person: HumanIndividual, game_data: GameData) -> bool:
	if person == null or game_data == null or person.is_captive() or person.is_sick() or is_dueling(person):
		return false
	var band := GameContext.age_band_for(person, game_data)
	if band != HumanTypes.AgeBand.FERTILE_ADULT and band != HumanTypes.AgeBand.MATURE_ADULT:
		return false
	var combatant := Combatant.of_villager(person, game_data)
	if CombatService.must_flee(combatant):
		return false
	return CombatService.has_melee_weapon(combatant) or CombatService.can_shoot(combatant)


# Razziatore che si può prendere di mira: in razzia, non ferito.
static func is_targetable(party: VisitorParty, member: Dictionary) -> bool:
	if party.phase != VisitorTypes.Phase.RAIDING or party.band_fleeing or BandBreachService.is_active(party) or is_routed(party):
		return false
	return not bool(member.get(MEMBER_WOUNDED, false))


# `person` (libero, non in fuga: lo controlla chi chiama) prende di mira un razziatore entro ENGAGE_RADIUS (vedi sopra).
# true = lo scontro parte (non deve scappare). `ordered` (2026-12-13, attacco ordinato dal capo — RallyService): niente
# rinuncia per inferiorità prima di entrare (durante lo scontro vale).
static func try_engage(party: VisitorParty, person: HumanIndividual, game_data: GameData, now: float, ordered: bool = false) -> bool:
	if not can_fight(person, game_data):
		return false
	var individuals := GameSettings.active_human_individuals
	var combatant := Combatant.of_villager(person, game_data)
	var archer := CombatService.can_shoot(combatant)
	var radius := ENGAGE_SIGHT_RADIUS
	var best: Dictionary = {}
	var best_score: Array = []
	for member in party.members:
		if not is_targetable(party, member):
			continue
		var distance := _member_position(party, member).distance_to(person.position)
		if distance > radius:
			continue
		# Arciere (2b.2): fuori dal limite, prima chi sta combattendo contro uno dei nostri.
		var attackers := 0 if archer else _melee_on(party, member, individuals, game_data)
		if attackers >= MAX_ATTACKERS:
			continue
		# Prima chi tiene uno dei nostri che lotta (lotta del rapito, 2026-12-08).
		var score := [0 if member.has(MEMBER_STRUGGLE) else 1, attackers, 0 if is_fighting(member) else 1, distance]
		if best.is_empty() or _score_less(score, best_score):
			best = member
			best_score = score
	if best.is_empty():
		return false
	# Inferiorità prima di entrare (2b.3): non attacca, scappa (il motivo lo scrive log_flee_without_fight).
	var counts := inferiority_counts(party, person, individuals, game_data, ENGAGE_SIGHT_RADIUS)
	if not ordered and _would_flee(counts):
		return false
	var task := TaskFactory.build_task(TaskDefinitionCache.get_definition(DUEL_TASK_DEFINITION_PATH), {
		CONTEXT_PARTY_ID: party.id,
		CONTEXT_MEMBER_UID: int(best.get(MEMBER_UID, -1)),
		CONTEXT_SINCE: now,
		CONTEXT_STARTED: false,
		CONTEXT_ARCHER: archer,
		CONTEXT_RANGE: CombatService.shoot_range(combatant),
		CONTEXT_USED: [],
	})
	if task == null or not person.assign_task(task, GameContext.age_band_for(person, game_data), true):
		return false
	_log_inferiority(person, counts, "prima di entrare")
	var joining := is_fighting(best)
	if not joining:
		# Razziatore libero: risponde a lui (scambio conteso).
		_set_raider_target(best, person.id, now)
	_log("#%d %s (%s) %s %s a %.1f microcelle." % [person.id, person.name,
		String((CombatService.ranged_weapon(combatant) if archer else CombatService.melee_weapon(combatant)).get("name", "")),
		"si unisce allo scontro contro" if joining else "affronta", _describe_member(party, best), float(best_score[3])])
	return true


# --- Lotta del rapito (vedi STRUGGLE_DAYS) ---

static func would_struggle(person: HumanIndividual, game_data: GameData) -> bool:
	if GameContext.age_band_for(person, game_data) != HumanTypes.AgeBand.FERTILE_ADULT or person.is_sick():
		return false
	return not CombatService.must_flee(Combatant.of_villager(person, game_data))


static func is_struggling(person: HumanIndividual) -> bool:
	return is_dueling(person) and bool(person.current_task.context.get(CONTEXT_STRUGGLE, false))


static func struggling_count(party: VisitorParty, individuals: Array[HumanIndividual]) -> int:
	var count := 0
	for person in individuals:
		if person != null and is_struggling(person) and _duel_party_id(person) == party.id:
			count += 1
	return count


static func start_struggle(party: VisitorParty, member: Dictionary, person: HumanIndividual, game_data: GameData,
		now: float) -> bool:
	var task := TaskFactory.build_task(TaskDefinitionCache.get_definition(DUEL_TASK_DEFINITION_PATH), {
		CONTEXT_PARTY_ID: party.id,
		CONTEXT_MEMBER_UID: int(member.get(MEMBER_UID, -1)),
		CONTEXT_SINCE: now,
		CONTEXT_STARTED: false,
		CONTEXT_ARCHER: false,
		CONTEXT_RANGE: 0.0,
		CONTEXT_USED: [],
		CONTEXT_INFERIOR: false,
		CONTEXT_STRUGGLE: true,
		CONTEXT_STRUGGLE_UNTIL: now + STRUGGLE_DAYS,
	})
	if task == null or not person.assign_task(task, GameContext.age_band_for(person, game_data), true):
		return false
	_set_raider_target(member, person.id, now)
	member[MEMBER_FIGHT_STARTED] = true
	member[MEMBER_STRUGGLE] = person.id
	_mark_started(party, person)
	_log("#%d %s afferrato da %s: lotta (%s)." % [person.id, person.name, _describe_member(party, member),
		String(CombatService.melee_weapon(Combatant.of_villager(person, game_data)).get("name", "")) if CombatService.has_melee_weapon(Combatant.of_villager(person, game_data)) else "mani nude"])
	return true


# A ogni fotogramma (tick): liberato, portato via o ancora in lotta.
static func _update_struggles(party: VisitorParty, individuals: Array[HumanIndividual], game_data: GameData, now: float) -> void:
	for person in _villagers_fighting(party, individuals):
		if not is_struggling(person):
			continue
		var holder := _duel_target(person, party)
		if holder.is_empty() or bool(holder.get(MEMBER_WOUNDED, false)) or int(holder.get(MEMBER_STRUGGLE, -1)) != person.id:
			if not holder.is_empty() and int(holder.get(MEMBER_STRUGGLE, -1)) == person.id:
				holder.erase(MEMBER_STRUGGLE)
			_log("#%d %s si libera: chi lo teneva non c'è più." % [person.id, person.name])
			_finish_villager(party, person, game_data)
			continue
		if now < float(person.current_task.context.get(CONTEXT_STRUGGLE_UNTIL, now)):
			continue
		if _struggle_helpers(party, holder, person, individuals, game_data) > 0:
			continue
		_log("#%d %s: nessuno accorre in aiuto, %s lo porta via." % [person.id, person.name, _describe_member(party, holder)])
		_capture(party, holder, person, game_data)


# Chi accorre contro il razziatore che tiene `person` (abitanti e cani che lo hanno come bersaglio, lui escluso).
static func _struggle_helpers(party: VisitorParty, holder: Dictionary, person: HumanIndividual,
		individuals: Array[HumanIndividual], game_data: GameData) -> int:
	var helpers := _villagers_on(party, holder, individuals).size() - 1
	return helpers + BandDogFightService.dogs_on(party, holder, game_data).size()


static func _capture(party: VisitorParty, holder: Dictionary, person: HumanIndividual, game_data: GameData) -> void:
	_close_duel(person)
	holder.erase(MEMBER_STRUGGLE)
	_free_raider(party, holder, game_data)
	if not BandRaidService.take_captive(party, holder, person, game_data):
		_log("#%d %s: compito del rapito rifiutato, resta libero." % [person.id, person.name])


# La banda se ne va (BandVisitService, fuga col bottino): chi lotta ancora viene portato via.
static func end_struggles(party: VisitorParty, individuals: Array[HumanIndividual], game_data: GameData) -> void:
	for person in individuals:
		if person == null or not is_struggling(person) or _duel_party_id(person) != party.id:
			continue
		var holder := _duel_target(person, party)
		if holder.is_empty() or bool(holder.get(MEMBER_WOUNDED, false)):
			_finish_villager(party, person, game_data)
			continue
		_log("#%d %s: la banda se ne va, %s lo porta via." % [person.id, person.name, _describe_member(party, holder)])
		_capture(party, holder, person, game_data)


# --- Inferiorità (2b.3, solo log) ---

# x = nemici armati, y = alleati armati (sé compreso) entro ENGAGE_RADIUS da `person`.
static func inferiority_counts(party: VisitorParty, person: HumanIndividual, individuals: Array[HumanIndividual],
		game_data: GameData, radius: float = ENGAGE_RADIUS) -> Vector2i:
	var enemies := 0
	for member in party.members:
		if bool(member.get(MEMBER_WOUNDED, false)) or member.has("captive"):
			continue
		if _member_position(party, member).distance_to(person.position) > radius:
			continue
		var raider := Combatant.of_enemy(party, member, game_data)
		if CombatService.has_melee_weapon(raider) or CombatService.can_shoot(raider):
			enemies += 1
	var allies := 0
	var danger := BandRaidService.danger_id(party)
	for other in individuals:
		if other == null or other.current_health <= 0.0 or other.position.distance_to(person.position) > radius:
			continue
		if other == person or is_dueling(other) 				or (can_fight(other, game_data) and not DangerFleeService.is_fleeing_from(other, danger)):
			allies += 1
	for animal in BandDogFightService.fighting_dogs(party, game_data):
		if animal.position.distance_to(person.position) <= radius:
			allies += 1
	return Vector2i(enemies, allies)


# Misura (2026-12-08, richiesta utente): un adulto armato che comincia a scappare senza combattere, e perché.
static func log_flee_without_fight(party: VisitorParty, person: HumanIndividual, game_data: GameData) -> void:
	if person == null or game_data == null or person.is_captive():
		return
	var band := GameContext.age_band_for(person, game_data)
	if band != HumanTypes.AgeBand.FERTILE_ADULT and band != HumanTypes.AgeBand.MATURE_ADULT:
		return
	var combatant := Combatant.of_villager(person, game_data)
	var archer := CombatService.can_shoot(combatant)
	if not archer and not CombatService.has_melee_weapon(combatant):
		return
	var weapon := String((CombatService.ranged_weapon(combatant) if archer else CombatService.melee_weapon(combatant)).get("name", ""))
	var radius := ENGAGE_SIGHT_RADIUS
	var reason := ""
	if person.is_sick():
		reason = "malato"
	elif CombatService.must_flee(combatant):
		reason = "ferito"
	elif _would_flee(inferiority_counts(party, person, GameSettings.active_human_individuals, game_data, ENGAGE_SIGHT_RADIUS)):
		var counts := inferiority_counts(party, person, GameSettings.active_human_individuals, game_data, ENGAGE_SIGHT_RADIUS)
		reason = "in inferiorità, %d nemici armati contro %d dei nostri entro %.0f" % [counts.x, counts.y, ENGAGE_SIGHT_RADIUS]
	else:
		var nearest := INF
		var full := 0
		for member in party.members:
			if not is_targetable(party, member):
				continue
			var distance := _member_position(party, member).distance_to(person.position)
			nearest = minf(nearest, distance)
			if distance <= radius and not archer 					and _melee_on(party, member, GameSettings.active_human_individuals, game_data) >= MAX_ATTACKERS:
				full += 1
		if nearest > radius:
			reason = "razziatore più vicino a %.1f (entra entro %.1f)" % [nearest, radius]
		elif full > 0:
			reason = "i razziatori a tiro hanno già %d dei nostri addosso" % MAX_ATTACKERS
		else:
			reason = "non è riuscito a prendere il compito dello scontro"
	_log("[SENZA SCONTRO] #%d %s (%s) scappa senza combattere: %s." % [person.id, person.name, weapon, reason])


static func _would_flee(counts: Vector2i) -> bool:
	return counts.x - counts.y >= INFERIORITY_MARGIN


# Durante lo scontro (a ogni giro): in inferiorità si volta e scappa. true = è scappato (o è morto voltandosi).
static func _check_inferiority(party: VisitorParty, person: HumanIndividual, individuals: Array[HumanIndividual],
		world: World, game_data: GameData, now: float) -> bool:
	var counts := inferiority_counts(party, person, individuals, game_data)
	if not _would_flee(counts):
		return false
	_log_inferiority(person, counts, "durante lo scontro")
	var villager := Combatant.of_villager(person, game_data)
	for striker in _opponents_of(party, villager, individuals, game_data):
		var back := CombatService.back_strike(striker, villager, world, now)
		if bool(back["hit"]) and String(back["outcome"]) == CombatService.OUTCOME_DEAD:
			_report_killed(party, person, game_data)
			return true
	_finish_villager(party, person, game_data)
	var no_safe_points: Array[Vector2] = []
	DangerFleeService.start_flee(person, BandRaidService.RAID_DANGER_PROFILE, BandRaidService.danger_id(party),
		_nearest_raider_position(party, person.position), no_safe_points, world, game_data, false)
	_start_raider_chases(party, person, now)
	return true


# Ritirata ordinata dal capo (2026-12-13, RallyService.retreat): `person` si volta, un colpo alle spalle da ciascun
# razziatore a portata che lo aveva come bersaglio; la banda non insegue. Il compito del raduno riprende (bandierina).
static func retreat_villager(party: VisitorParty, person: HumanIndividual, individuals: Array[HumanIndividual],
		world: World, game_data: GameData, now: float) -> void:
	var villager := Combatant.of_villager(person, game_data)
	for striker in _opponents_of(party, villager, individuals, game_data):
		var back := CombatService.back_strike(striker, villager, world, now)
		if bool(back["hit"]) and String(back["outcome"]) == CombatService.OUTCOME_DEAD:
			_report_killed(party, person, game_data)
			return
	for member in _raiders_on(party, person):
		_free_raider(party, member, game_data)
	_finish_villager(party, person, game_data)
	_log("#%d %s si ritira." % [person.id, person.name])


static func _log_inferiority(person: HumanIndividual, counts: Vector2i, when: String) -> void:
	var text := "non più in inferiorità"
	if _would_flee(counts):
		text = "IN INFERIORITÀ (+%d): scappa" % INFERIORITY_MARGIN
	elif counts.x > counts.y:
		text = "in inferiorità solo con la regola stretta: combatterebbe"
	elif when == "prima di entrare":
		text = "non in inferiorità"
	_log("[INFERIORITÀ] #%d %s %s, %d nemici armati contro %d dei nostri: %s." % [person.id, person.name, when,
		counts.x, counts.y, text])


static func _score_less(a: Array, b: Array) -> bool:
	for i in range(a.size()):
		if a[i] != b[i]:
			return a[i] < b[i]
	return false


static func is_dueling(person: HumanIndividual) -> bool:
	return person.current_task != null and not person.current_task.is_finished() \
		and person.current_task.task_name == DUEL_TASK_NAME


static func is_fighting(member: Dictionary) -> bool:
	return int(member.get(MEMBER_FIGHT_WITH, -1)) != -1 or int(member.get(MEMBER_FIGHT_DOG, -1)) != -1


static func any_fight(party: VisitorParty) -> bool:
	for member in party.members:
		if is_fighting(member):
			return true
	for person in GameSettings.active_human_individuals:
		if person != null and _duel_party_id(person) == party.id:
			return true
	return BandDogFightService.any_dog(party, GameSettings.active_game_data)


# Il razziatore del compito del duello (context): {"party", "member"}, {} se non c'è più.
static func find_opponent(context: Dictionary) -> Dictionary:
	var game_data: GameData = GameSettings.active_game_data
	if game_data == null:
		return {}
	var party_id := int(context.get(CONTEXT_PARTY_ID, -1))
	var uid := int(context.get(CONTEXT_MEMBER_UID, -1))
	for party in game_data.visitor_parties:
		if party.id != party_id:
			continue
		for member in party.members:
			if int(member.get(MEMBER_UID, -2)) == uid:
				return {"party": party, "member": member}
	return {}


# Posizione del bersaglio di un razziatore che combatte (per BandRaidService.step: ci corre incontro); Vector2.INF se
# nessuno.
static func raider_target_position(member: Dictionary) -> Vector2:
	var person := _find_person(GameSettings.active_human_individuals, int(member.get(MEMBER_FIGHT_WITH, -1)))
	if person != null:
		return person.position
	# Contro un cane (2b.5).
	var dog_id := int(member.get(MEMBER_FIGHT_DOG, -1))
	return BandDogFightService.dog_position(dog_id) if dog_id != -1 else Vector2.INF


# Dove deve andare l'abitante del duello (CombatDuelAction): {"goal": punto (Vector2.INF = fermo), "face": dove guarda
# (Vector2.INF = nessuno)}. Da mischia: verso il bersaglio fino a REACH_DISTANCE. Arciere (2b.2): tra ARCHER_MIN_DISTANCE
# e la gittata; con un nemico da mischia a contatto arretra.
static func duel_goal(person: HumanIndividual, context: Dictionary) -> Dictionary:
	var found := find_opponent(context)
	if found.is_empty():
		return {"goal": Vector2.INF, "face": Vector2.INF}
	var party: VisitorParty = found["party"]
	var target := _member_position(party, found["member"])
	var position := person.position
	# Inseguimento (2b.4): l'arciere resta dov'è e tira, gli altri corrono dietro al fuggiasco.
	if context.has(CONTEXT_CHASE_SINCE):
		if _villager_shooting(person) or position.distance_to(target) <= REACH_DISTANCE:
			return {"goal": Vector2.INF, "face": target}
		return {"goal": target, "face": target}
	if bool(context.get(CONTEXT_ARCHER, false)) and not bool(context.get(CONTEXT_CORNERED, false)):
		var contact := _contact_raider(party, person)
		if not contact.is_empty():
			return {"goal": _away_point(position, _member_position(party, contact)), "face": target}
		return {"goal": _archer_spot(position, target, float(context.get(CONTEXT_RANGE, 0.0))), "face": target}
	if position.distance_to(target) > REACH_DISTANCE:
		return {"goal": target, "face": target}
	return {"goal": Vector2.INF, "face": target}


# Dove deve andare il razziatore che combatte (BandRaidService.step), Vector2.INF = fermo. Da mischia: accanto al
# bersaglio; arciere (2b.2): come l'abitante arciere.
static func raider_fight_goal(party: VisitorParty, member: Dictionary) -> Vector2:
	var target := raider_target_position(member)
	if target == Vector2.INF:
		return Vector2.INF
	var position := _member_position(party, member)
	if member.has(MEMBER_CHASE_SINCE):
		if _raider_shooting(party, member) or position.distance_to(target) <= REACH_DISTANCE:
			return Vector2.INF
		return target
	if _raider_shooting(party, member):
		var contact := _contact_villager(party, member)
		if contact != null:
			return _away_point(position, contact.position)
		return _archer_spot(position, target, CombatService.shoot_range(Combatant.of_enemy(party, member, null)))
	if position.distance_to(target) <= REACH_DISTANCE:
		return Vector2.INF
	return target + (position - target).normalized() * REACH_DISTANCE * 0.9


# Posto dell'arciere: fermo se è tra ARCHER_MIN_DISTANCE e la gittata, altrimenti sulla stessa linea dentro la fascia.
static func _archer_spot(position: Vector2, target: Vector2, shoot_range: float) -> Vector2:
	var distance := position.distance_to(target)
	if distance >= ARCHER_MIN_DISTANCE and distance <= shoot_range:
		return Vector2.INF
	var direction := (position - target).normalized() if distance > 0.001 else Vector2.RIGHT
	var wanted := maxf(shoot_range - ARCHER_RANGE_MARGIN, ARCHER_MIN_DISTANCE + 0.5) if distance > shoot_range \
		else ARCHER_MIN_DISTANCE + 0.5
	return _clamp_to_map(target + direction * wanted)


# Arretrare: via dal nemico a contatto, fino a ARCHER_MIN_DISTANCE + 0.5.
static func _away_point(position: Vector2, enemy: Vector2) -> Vector2:
	var away := position - enemy
	var direction := away.normalized() if away.length() > 0.001 else Vector2.RIGHT
	return _clamp_to_map(enemy + direction * (ARCHER_MIN_DISTANCE + 0.5))


static func _clamp_to_map(point: Vector2) -> Vector2:
	return point.clamp(Vector2(0.5, 0.5), Vector2(float(World.WIDTH) - 0.5, float(World.HEIGHT) - 0.5))


# --- Lo scontro ---

static func tick(party: VisitorParty, individuals: Array[HumanIndividual], world: World, game_data: GameData, now: float) -> void:
	if game_data == null or is_routed(party):
		return
	if _check_rout(party, individuals, world, game_data, now):
		return
	_update_struggles(party, individuals, game_data, now)
	_raiders_join(party, individuals, now)
	# Cani (2b.5): abbaio, entrata, razziatori contro i cani, bersagli, movimento.
	BandDogFightService.update(party, individuals, world, game_data, now)
	_refresh_targets(party, individuals, game_data, now)
	_update_archers(party, individuals, world, game_data, now)
	if now < party.band_fight_next:
		return
	party.band_fight_next = now + CombatService.EXCHANGE_INTERVAL_DAYS
	_round(party, individuals, world, game_data, now)
	BandDogFightService.strike_round(party, individuals, world, game_data, now)


static func is_routed(party: VisitorParty) -> bool:
	return bool(party.band_combat.get(REPORT_ROUTED, false))


# Banda rotta (vedi REPORT_ROUTED). true se si è rotta adesso.
# Rotta (2026-12-13, raduno passo 3, decisione utente: 40% invece di metà): caduti + feriti gravi almeno ROUT_SHARE degli
# uomini; la banda molla bottino e rapiti (BandRaidService.drop_loot) e scappa (BandRaidService.flee_factor).
const ROUT_SHARE: float = 0.4


static func _check_rout(party: VisitorParty, individuals: Array[HumanIndividual], world: World, game_data: GameData,
		now: float) -> bool:
	var wounded := 0
	for member in party.members:
		if bool(member.get(MEMBER_WOUNDED, false)):
			wounded += 1
	var lost := party.band_losses + wounded
	if lost == 0 or float(lost) < ROUT_SHARE * float(party.members.size() + party.band_losses):
		return false
	party.band_combat[REPORT_ROUTED] = true
	_log("Banda #%d rotta: %d caduti e %d feriti su %d, scappa." % [party.id, party.band_losses, wounded,
		party.members.size() + party.band_losses])
	for person in _villagers_fighting(party, individuals):
		_finish_villager(party, person, game_data)
	for member in party.members:
		member["raid_done"] = true
		if is_fighting(member):
			_free_raider(party, member, game_data)
		BandRaidService.drop_loot(party, member, world, game_data, individuals)
	BandDogFightService.release_party(party, game_data)
	# Al varco: niente più pazienza, se ne vanno subito (BandVisitService).
	if BandBreachService.is_active(party):
		if float(party.band_breach.get(BandBreachService.ARRIVED_DAY, -1.0)) < 0.0:
			party.band_breach[BandBreachService.ARRIVED_DAY] = now
		party.band_breach[BandBreachService.DEADLINE_DAY] = now
	return true


# Razziatori liberi che si uniscono (vedi intestazione).
static func _raiders_join(party: VisitorParty, individuals: Array[HumanIndividual], now: float) -> void:
	if party.phase != VisitorTypes.Phase.RAIDING or party.band_fleeing or BandBreachService.is_active(party) or is_routed(party):
		return
	var fighters := _villagers_fighting(party, individuals)
	if fighters.is_empty():
		return
	for member in party.members:
		if is_fighting(member) or bool(member.get(MEMBER_WOUNDED, false)) or member.has("captive"):
			continue
		# Arciere (2b.2): entro la gittata e fuori dal limite; senza frecce né arma da mischia non si unisce.
		var raider := Combatant.of_enemy(party, member, null)
		var archer := CombatService.can_shoot(raider)
		if not archer and not CombatService.has_melee_weapon(raider):
			continue
		var radius := CombatService.shoot_range(raider) if archer else ENGAGE_RADIUS
		var position := _member_position(party, member)
		var best: HumanIndividual = null
		var best_score: Array = []
		for person in fighters:
			if is_struggling(person):
				continue
			var distance := person.position.distance_to(position)
			if distance > radius or (not archer and _raiders_on(party, person, true).size() >= MAX_ATTACKERS):
				continue
			# Prima in aiuto del compagno con più dei nostri addosso.
			var mate := _duel_target(person, party)
			var pressure := _villagers_on(party, mate, individuals).size() if not mate.is_empty() else 0
			var score := [-pressure, distance]
			if best == null or _score_less(score, best_score):
				best = person
				best_score = score
		if best != null:
			_set_raider_target(member, best.id, now)
			_log("%s si unisce allo scontro contro #%d %s." % [_describe_member(party, member), best.id, best.name])


# Bersagli persi (morto, scappato, ferito, scontro chiuso): se ne cerca un altro; avvicinamento troppo lungo: si lascia.
static func _refresh_targets(party: VisitorParty, individuals: Array[HumanIndividual], game_data: GameData, now: float) -> void:
	for person in _villagers_fighting(party, individuals):
		var context := person.current_task.context
		if bool(context.get(CONTEXT_STRUGGLE, false)):
			continue
		var target := _duel_target(person, party)
		if context.has(CONTEXT_CHASE_SINCE):
			var from := Vector2(float(context.get(CONTEXT_CHASE_FROM_X, 0.0)), float(context.get(CONTEXT_CHASE_FROM_Y, 0.0)))
			var shoot_range := float(context.get(CONTEXT_RANGE, 0.0)) if _villager_shooting(person) else -1.0
			var over := target.is_empty()
			if not over and RallyService.is_attacker(person):
				# Attacco ordinato dal capo (2026-12-13, RallyService): niente limite di tempo e distanza, solo la gittata.
				over = shoot_range >= 0.0 and _member_position(party, target).distance_to(person.position) > shoot_range
			elif not over:
				over = _chase_over(_member_position(party, target), person.position, from, float(context[CONTEXT_CHASE_SINCE]),
					now, shoot_range)
			if over:
				_log("#%d %s smette di inseguire." % [person.id, person.name])
				context.erase(CONTEXT_CHASE_SINCE)
				context.erase(CONTEXT_CHASE_FROM_X)
				context.erase(CONTEXT_CHASE_FROM_Y)
				_retarget_villager(party, person, individuals, game_data)
			continue
		if target.is_empty() or not is_targetable(party, target):
			_retarget_villager(party, person, individuals, game_data)
			continue
		if not bool(context.get(CONTEXT_STARTED, false)):
			# Si sta avvicinando: il conto riparte.
			var distance := person.position.distance_to(_member_position(party, target))
			if distance < float(context.get(CONTEXT_BEST_DISTANCE, INF)) - APPROACH_PROGRESS_STEP:
				context[CONTEXT_BEST_DISTANCE] = distance
				context[CONTEXT_SINCE] = now
		if not bool(context.get(CONTEXT_STARTED, false)) and now - float(context.get(CONTEXT_SINCE, now)) > APPROACH_TIMEOUT_DAYS:
			_log("#%d %s non riesce a raggiungere %s: lascia perdere." % [person.id, person.name, _describe_member(party, target)])
			_close_duel(person)
	for member in party.members.duplicate():
		# Contro un cane (2b.5): BandDogFightService.
		if int(member.get(MEMBER_FIGHT_WITH, -1)) == -1:
			continue
		var person := _find_person(individuals, int(member[MEMBER_FIGHT_WITH]))
		if member.has(MEMBER_CHASE_SINCE):
			if person == null or person.current_health <= 0.0 or _chase_over(person.position, _member_position(party, member),
					member.get(MEMBER_CHASE_FROM, person.position), float(member[MEMBER_CHASE_SINCE]), now,
					CombatService.shoot_range(Combatant.of_enemy(party, member, null)) if _raider_shooting(party, member) else -1.0):
				_log("%s smette di inseguire." % _describe_member(party, member))
				member.erase(MEMBER_CHASE_SINCE)
				member.erase(MEMBER_CHASE_FROM)
				_retarget_raider(party, member, individuals, game_data, now)
			continue
		if person == null or _duel_party_id(person) != party.id:
			_retarget_raider(party, member, individuals, game_data, now)
			continue
		approach_progress(member, _member_position(party, member).distance_to(person.position), now)
		if not bool(member.get(MEMBER_FIGHT_STARTED, false)) and now - float(member.get(MEMBER_FIGHT_SINCE, now)) > APPROACH_TIMEOUT_DAYS:
			_free_raider(party, member, game_data)


# Un giro di colpi: ognuno a portata del suo bersaglio colpisce una volta (scambio conteso o di fianco); l'arciere che
# non è messo alle strette tira se il bersaglio è oltre il contatto ed entro la gittata (2b.2).
static func _round(party: VisitorParty, individuals: Array[HumanIndividual], world: World, game_data: GameData, now: float) -> void:
	# Abitanti: scambio conteso col proprio bersaglio se mira a loro (e combatte da vicino), altrimenti di fianco.
	for person in _villagers_fighting(party, individuals):
		if person.current_health <= 0.0 or not _still_fighting(person, party):
			continue
		if not is_struggling(person) and _check_inferiority(party, person, individuals, world, game_data, now):
			continue
		var target := _duel_target(person, party)
		if target.is_empty():
			continue
		var distance := person.position.distance_to(_member_position(party, target))
		var villager := Combatant.of_villager(person, game_data)
		var enemy := Combatant.of_enemy(party, target, game_data)
		var result: Dictionary
		if person.current_task.context.has(CONTEXT_CHASE_SINCE):
			var shooting := _villager_shooting(person)
			if not (shooting and distance <= float(person.current_task.context.get(CONTEXT_RANGE, 0.0))) and not _in_reach_distance(distance):
				continue
			_note_used(person, String((CombatService.ranged_weapon(villager) if shooting else CombatService.melee_weapon(villager)).get("name", "")))
			_after_chase_hit(party, CombatService.chase_strike(villager, enemy, shooting, world, now), game_data)
			continue
		if _villager_shooting(person):
			if _in_reach_distance(distance) or distance > float(person.current_task.context.get(CONTEXT_RANGE, 0.0)):
				continue
			_note_used(person, String(CombatService.ranged_weapon(villager).get("name", "")))
			result = CombatService.side_strike(villager, enemy, true, world, now)
		else:
			if not _in_reach_distance(distance):
				continue
			_note_used(person, String(CombatService.melee_weapon(villager).get("name", "")))
			if int(target.get(MEMBER_FIGHT_WITH, -1)) == person.id and not _raider_shooting(party, target):
				result = CombatService.melee_exchange(villager, enemy, world, now)
			else:
				result = CombatService.side_strike(villager, enemy, false, world, now)
		_mark_started(party, person)
		target[MEMBER_FIGHT_STARTED] = true
		_after_hit(party, result, villager, enemy, individuals, world, game_data, now)
	# Razziatori: l'arciere tira; da mischia colpisce di fianco chi non è in scambio conteso con lui.
	for member in party.members.duplicate():
		if not party.members.has(member) or not is_fighting(member) or bool(member.get(MEMBER_WOUNDED, false)):
			continue
		var person := _find_person(individuals, int(member[MEMBER_FIGHT_WITH]))
		if person == null or person.current_health <= 0.0:
			continue
		var distance := person.position.distance_to(_member_position(party, member))
		var enemy := Combatant.of_enemy(party, member, game_data)
		if member.has(MEMBER_CHASE_SINCE):
			var shooting := _raider_shooting(party, member)
			if not (shooting and distance <= CombatService.shoot_range(enemy)) and not _in_reach_distance(distance):
				continue
			_after_chase_hit(party, CombatService.chase_strike(enemy, Combatant.of_villager(person, game_data), shooting, world, now),
				game_data)
			continue
		if not _still_fighting(person, party):
			continue
		var ranged := _raider_shooting(party, member)
		if ranged:
			if _in_reach_distance(distance) or distance > CombatService.shoot_range(enemy):
				continue
		else:
			if int(person.current_task.context.get(CONTEXT_MEMBER_UID, -1)) == int(member.get(MEMBER_UID, -2)) \
					and not _villager_shooting(person):
				continue
			if not _in_reach_distance(distance):
				continue
		member[MEMBER_FIGHT_STARTED] = true
		_mark_started(party, person)
		var villager := Combatant.of_villager(person, game_data)
		_after_hit(party, CombatService.side_strike(enemy, villager, ranged, world, now), enemy, villager, individuals, world,
			game_data, now)


# Arcieri (2b.2), a ogni fotogramma: frecce finite (mischia o fuori), contatto con un nemico da mischia (arretra; dopo un
# giro messo alle strette, prende lui come bersaglio), contatto finito (torna a tirare).
static func _update_archers(party: VisitorParty, individuals: Array[HumanIndividual], world: World, game_data: GameData,
		now: float) -> void:
	for person in _villagers_fighting(party, individuals):
		var context := person.current_task.context
		if bool(context.get(CONTEXT_STRUGGLE, false)):
			continue
		var villager := Combatant.of_villager(person, game_data)
		var shoots := CombatService.can_shoot(villager)
		if not shoots:
			if not CombatService.has_melee_weapon(villager):
				_log("#%d %s ha finito le frecce e non ha armi da mischia: si mette al sicuro." % [person.id, person.name])
				_finish_villager(party, person, game_data)
				var no_safe_points: Array[Vector2] = []
				DangerFleeService.start_flee(person, BandRaidService.RAID_DANGER_PROFILE, BandRaidService.danger_id(party),
					_nearest_raider_position(party, person.position), no_safe_points, world, game_data, false)
				continue
			if bool(context.get(CONTEXT_ARCHER, false)):
				_log("#%d %s ha finito le frecce: combatte da vicino." % [person.id, person.name])
			context[CONTEXT_ARCHER] = false
			context[CONTEXT_CORNERED] = false
			context.erase(CONTEXT_CONTACT_SINCE)
			continue
		context[CONTEXT_ARCHER] = true
		context[CONTEXT_RANGE] = CombatService.shoot_range(villager)
		if context.has(CONTEXT_CHASE_SINCE):
			continue
		var contact := _contact_raider(party, person)
		if contact.is_empty():
			context.erase(CONTEXT_CONTACT_SINCE)
			if bool(context.get(CONTEXT_CORNERED, false)):
				context[CONTEXT_CORNERED] = false
				_log("#%d %s non ha più nemici addosso: torna a tirare." % [person.id, person.name])
			continue
		if bool(context.get(CONTEXT_CORNERED, false)):
			continue
		if not context.has(CONTEXT_CONTACT_SINCE):
			context[CONTEXT_CONTACT_SINCE] = now
		elif now - float(context[CONTEXT_CONTACT_SINCE]) >= CombatService.EXCHANGE_INTERVAL_DAYS:
			context[CONTEXT_CORNERED] = true
			context[CONTEXT_MEMBER_UID] = int(contact.get(MEMBER_UID, -1))
			_log("#%d %s non riesce ad arretrare: combatte da vicino con %s." % [person.id, person.name, _describe_member(party, contact)])
	for member in party.members.duplicate():
		if not party.members.has(member) or not is_fighting(member) or bool(member.get(MEMBER_WOUNDED, false)):
			continue
		var raider := Combatant.of_enemy(party, member, game_data)
		if not CombatService.can_shoot(raider):
			member.erase(MEMBER_CORNERED)
			member.erase(MEMBER_CONTACT_SINCE)
			if not CombatService.has_melee_weapon(raider):
				_log("%s ha finito le frecce: torna a razziare." % _describe_member(party, member))
				_free_raider(party, member, game_data)
			continue
		if member.has(MEMBER_CHASE_SINCE):
			continue
		var contact := _contact_villager(party, member)
		if contact == null:
			member.erase(MEMBER_CONTACT_SINCE)
			if bool(member.get(MEMBER_CORNERED, false)):
				member.erase(MEMBER_CORNERED)
				_log("%s non ha più nemici addosso: torna a tirare." % _describe_member(party, member))
			continue
		if bool(member.get(MEMBER_CORNERED, false)):
			continue
		if not member.has(MEMBER_CONTACT_SINCE):
			member[MEMBER_CONTACT_SINCE] = now
		elif now - float(member[MEMBER_CONTACT_SINCE]) >= CombatService.EXCHANGE_INTERVAL_DAYS:
			member[MEMBER_CORNERED] = true
			member[MEMBER_FIGHT_WITH] = contact.id
			member.erase(MEMBER_FIGHT_DOG)
			member.erase(MEMBER_BEST_DISTANCE)
			_log("%s non riesce ad arretrare: combatte da vicino con #%d %s." % [_describe_member(party, member), contact.id, contact.name])


# --- Inseguimento (2b.4) ---

# Velocità nello scontro (CombatDuelAction e BandRaidService.step: la corsa dei razziatori).
static func _fight_speed() -> float:
	return VisitorService.MOVE_SPEED * BandRaidService.RAID_RUN_FACTOR


# Un abitante si volta e scappa: i razziatori che lo avevano come bersaglio lo inseguono se più veloci (l'arciere sempre:
# non corre, tira). Chi porta un rapito no.
static func _start_raider_chases(party: VisitorParty, person: HumanIndividual, now: float) -> void:
	var flee_speed := person.move_speed * RunAction.RUN_INTENSITY_MULTIPLIER * CombatService.villager_speed_factor(person)
	for member in _raiders_on(party, person):
		if member.has("captive"):
			continue
		if not _raider_shooting(party, member) and _fight_speed() <= flee_speed:
			continue
		member[MEMBER_CHASE_SINCE] = now
		member[MEMBER_CHASE_FROM] = person.position
		_log("%s insegue #%d %s." % [_describe_member(party, member), person.id, person.name])


# Un razziatore si volta e scappa: gli abitanti che lo avevano come bersaglio lo inseguono se più veloci (l'arciere sempre).
static func _start_villager_chases(party: VisitorParty, member: Dictionary, individuals: Array[HumanIndividual],
		game_data: GameData, now: float) -> void:
	var position := _member_position(party, member)
	var flee_speed := _fight_speed() * CombatService.speed_factor(Combatant.of_enemy(party, member, game_data))
	for person in _villagers_on(party, member, individuals):
		if is_struggling(person):
			continue
		if not _villager_shooting(person) and _fight_speed() * CombatService.villager_speed_factor(person) <= flee_speed:
			continue
		var context := person.current_task.context
		context[CONTEXT_CHASE_SINCE] = now
		context[CONTEXT_CHASE_FROM_X] = position.x
		context[CONTEXT_CHASE_FROM_Y] = position.y
		_log("#%d %s insegue %s." % [person.id, person.name, _describe_member(party, member)])


# Inseguimento finito: troppo tempo, fuggiasco troppo lontano da dove è partito, o fuori gittata (`shoot_range` >= 0 per
# l'arciere).
static func _chase_over(fugitive: Vector2, chaser: Vector2, from: Vector2, since: float, now: float, shoot_range: float) -> bool:
	if now - since > CHASE_MAX_DAYS or fugitive.distance_to(from) > CHASE_MAX_DISTANCE:
		return true
	return shoot_range >= 0.0 and fugitive.distance_to(chaser) > shoot_range


# Conseguenze di un colpo a chi scappa: skill, resoconto (il razziatore era già contato tra i fuggiti: passa ai caduti).
static func _after_chase_hit(party: VisitorParty, result: Dictionary, game_data: GameData) -> void:
	if not bool(result["hit"]):
		return
	var attacker: Combatant = result["attacker"]
	var target: Combatant = result["target"]
	if attacker.is_villager():
		_add_skill(attacker.individual, SKILL_PER_HIT)
	if String(result["outcome"]) != CombatService.OUTCOME_DEAD:
		return
	if target.is_villager():
		_report_killed(party, target.individual, game_data)
		return
	if attacker.is_villager():
		_add_skill(attacker.individual, SKILL_PER_KILL)
	_enemy_fled_then_fell(party)


static func _enemy_fled_then_fell(party: VisitorParty) -> void:
	_report_add(party, REPORT_ENEMIES_FALLEN, 1)
	if int(party.band_combat.get(REPORT_ENEMIES_FLED, 0)) > 0:
		_report_add(party, REPORT_ENEMIES_FLED, -1)


# --- Ferite gravi (2b.4) ---

# Ogni fotogramma (GameSimulation, dopo BandVisitService.tick): vedi intestazione.
static func tick_critical(individuals: Array[HumanIndividual], world: World, game_data: GameData, now: float) -> void:
	if game_data == null:
		return
	for person in individuals:
		if person == null or person.current_health <= 0.0:
			continue
		if person.current_health >= person.max_health * CombatService.CRAWL_HEALTH_RATIO \
				or not HealthConditionService.has_condition(person, CombatService.BATTLE_WOUND_ID):
			if person.critical_wound_since >= 0.0:
				person.critical_wound_since = -1.0
			continue
		if _wound_treated_today(person):
			if person.critical_wound_since >= 0.0:
				person.critical_wound_since = -1.0
				_log("#%d %s: ferita medicata, il conto si ferma." % [person.id, person.name])
			continue
		if person.critical_wound_since < 0.0:
			person.critical_wound_since = now
			_log("#%d %s: ferite gravi (salute %.0f): muore tra %.0f giorno se nessuno lo medica." % [person.id, person.name,
				person.current_health, CRITICAL_DAYS])
		elif now - person.critical_wound_since >= CRITICAL_DAYS:
			_log("#%d %s muore per le ferite." % [person.id, person.name])
			person.critical_wound_since = -1.0
			if wound_death_emitter.is_valid():
				wound_death_emitter.call(person)
	for party in game_data.visitor_parties:
		if party.party_type != VisitorTypes.PartyType.BAND:
			continue
		for member in party.members.duplicate():
			var enemy := Combatant.of_enemy(party, member, game_data)
			if enemy.get_health() <= 0.0 or CombatService.health_ratio(enemy) >= CombatService.CRAWL_HEALTH_RATIO:
				member.erase(MEMBER_CRITICAL_SINCE)
				continue
			if not member.has(MEMBER_CRITICAL_SINCE):
				member[MEMBER_CRITICAL_SINCE] = now
			elif now - float(member[MEMBER_CRITICAL_SINCE]) >= CRITICAL_DAYS:
				_log("%s muore per le ferite." % _describe_member(party, member))
				CombatService.kill_enemy(enemy, world, now)
				if bool(member.get(MEMBER_WOUNDED, false)):
					_enemy_fled_then_fell(party)
				else:
					_report_add(party, REPORT_ENEMIES_FALLEN, 1)
	# Cani (2b.5).
	BandDogFightService.tick_critical(game_data, now)


static func _wound_treated_today(person: HumanIndividual) -> bool:
	for entry in person.health_conditions:
		if String(entry.get("id", "")) == CombatService.BATTLE_WOUND_ID:
			return String(entry.get(HealthConditionService.KEY_REMEDY, "")) != ""
	return false


# Abitante arciere che tira adesso (ha frecce, non messo alle strette).
static func _villager_shooting(person: HumanIndividual) -> bool:
	var context := person.current_task.context
	return bool(context.get(CONTEXT_ARCHER, false)) and not bool(context.get(CONTEXT_CORNERED, false))


# Razziatore arciere che tira adesso.
static func _raider_shooting(party: VisitorParty, member: Dictionary) -> bool:
	return not bool(member.get(MEMBER_CORNERED, false)) and CombatService.can_shoot(Combatant.of_enemy(party, member, null))


# Razziatore da mischia che ha `person` come bersaglio ed è a contatto (il più vicino), {} se nessuno.
static func _contact_raider(party: VisitorParty, person: HumanIndividual) -> Dictionary:
	var best: Dictionary = {}
	var best_distance := INF
	for member in _raiders_on(party, person, true):
		var distance := _member_position(party, member).distance_to(person.position)
		if _in_reach_distance(distance) and distance < best_distance:
			best = member
			best_distance = distance
	return best


# Abitante da mischia che ha `member` come bersaglio ed è a contatto (il più vicino), null se nessuno.
static func _contact_villager(party: VisitorParty, member: Dictionary) -> HumanIndividual:
	var best: HumanIndividual = null
	var best_distance := INF
	var position := _member_position(party, member)
	for person in _villagers_on(party, member, GameSettings.active_human_individuals, true):
		var distance := person.position.distance_to(position)
		if _in_reach_distance(distance) and distance < best_distance:
			best = person
			best_distance = distance
	return best


static func _nearest_raider_position(party: VisitorParty, position: Vector2) -> Vector2:
	var best := party.position
	var best_distance := INF
	for member in party.members:
		var distance := _member_position(party, member).distance_to(position)
		if distance < best_distance:
			best = _member_position(party, member)
			best_distance = distance
	return best


static func _note_used(person: HumanIndividual, weapon_name: String) -> void:
	if weapon_name == "":
		return
	var context := person.current_task.context
	if not context.get(CONTEXT_USED, null) is Array:
		context[CONTEXT_USED] = []
	if not (context[CONTEXT_USED] as Array).has(weapon_name):
		(context[CONTEXT_USED] as Array).append(weapon_name)


# Conseguenze di un colpo (`a` e `b` i due del colpo, chiunque abbia colpito).
static func _after_hit(party: VisitorParty, result: Dictionary, a: Combatant, b: Combatant, individuals: Array[HumanIndividual],
		world: World, game_data: GameData, now: float) -> void:
	if not bool(result["hit"]):
		return
	var attacker: Combatant = result["attacker"]
	var target: Combatant = result["target"]
	var outcome := String(result["outcome"])
	if attacker.is_villager():
		_add_skill(attacker.individual, SKILL_PER_HIT)
	# Il cane (2026-12-08, decisione utente) scappa più veloce di un uomo: nessun colpo alle spalle.
	# Chi lotta col suo rapitore sotto il 40% non scappa: viene portato via (lotta del rapito, 2026-12-08).
	if outcome == CombatService.OUTCOME_MUST_FLEE and target.is_villager() and is_struggling(target.individual):
		var holder := _duel_target(target.individual, party)
		if not holder.is_empty() and int(holder.get(MEMBER_STRUGGLE, -1)) == target.individual.id \
				and not bool(holder.get(MEMBER_WOUNDED, false)):
			_log("#%d %s sopraffatto: %s lo porta via." % [target.individual.id, target.individual.name, _describe_member(party, holder)])
			_capture(party, holder, target.individual, game_data)
			return
	if outcome == CombatService.OUTCOME_MUST_FLEE and not target.is_animal():
		# Si volta: colpo alle spalle da ciascun avversario a portata che lo aveva come bersaglio.
		for striker in _opponents_of(party, target, individuals, game_data):
			var back := CombatService.back_strike(striker, target, world, now)
			if bool(back["hit"]) and striker.is_villager():
				_add_skill(striker.individual, SKILL_PER_HIT)
			if bool(back["hit"]):
				outcome = String(back["outcome"])
				attacker = striker
			if outcome == CombatService.OUTCOME_DEAD:
				break
	if target.is_animal():
		BandDogFightService.after_dog_hit(party, target.animal, outcome, game_data, now)
		return
	if target.is_villager():
		var person := target.individual
		if outcome == CombatService.OUTCOME_DEAD:
			_report_killed(party, person, game_data)
		elif outcome == CombatService.OUTCOME_MUST_FLEE:
			_finish_villager(party, person, game_data)
			var no_safe_points: Array[Vector2] = []
			DangerFleeService.start_flee(person, BandRaidService.RAID_DANGER_PROFILE, BandRaidService.danger_id(party),
				_member_position(party, attacker.member) if not attacker.is_villager() else person.position, no_safe_points,
				world, game_data, false)
			_start_raider_chases(party, person, now)
		return
	if outcome == CombatService.OUTCOME_DEAD:
		if attacker.is_villager():
			_add_skill(attacker.individual, SKILL_PER_KILL)
		_report_add(party, REPORT_ENEMIES_FALLEN, 1)
	elif outcome == CombatService.OUTCOME_MUST_FLEE:
		_raider_flees(party, target.member, individuals, world, game_data, now)


# Avversari a portata di `target` che lo avevano come bersaglio (per il colpo alle spalle).
static func _opponents_of(party: VisitorParty, target: Combatant, individuals: Array[HumanIndividual], game_data: GameData) -> Array[Combatant]:
	var result: Array[Combatant] = []
	if target.is_villager():
		for member in _raiders_on(party, target.individual, true):
			if _in_reach(target.individual.position, _member_position(party, member)):
				result.append(Combatant.of_enemy(party, member, game_data))
	elif target.is_animal():
		# Cane (2b.5): i razziatori da mischia che lo hanno come bersaglio.
		for member in BandDogFightService.raiders_on_dog(party, target.animal, true):
			if _in_reach(target.animal.position, _member_position(party, member)):
				result.append(Combatant.of_enemy(party, member, game_data))
	else:
		var target_position := _member_position(party, target.member)
		for person in _villagers_on(party, target.member, individuals, true):
			if _in_reach(person.position, target_position):
				result.append(Combatant.of_villager(person, game_data))
		# Anche i cani a contatto (2b.5).
		for animal in BandDogFightService.dogs_on(party, target.member, game_data):
			if _in_reach(animal.position, target_position):
				result.append(Combatant.of_animal(animal, game_data))
	return result


# Perso il bersaglio: prima un razziatore che ha lui come bersaglio, poi uno che combatte entro ENGAGE_RADIUS con meno di
# MAX_ATTACKERS dei nostri addosso. Nessuno: lo scontro finisce.
static func _retarget_villager(party: VisitorParty, person: HumanIndividual, individuals: Array[HumanIndividual], game_data: GameData) -> void:
	var best: Dictionary = {}
	var best_distance := INF
	for member in _raiders_on(party, person):
		var distance := _member_position(party, member).distance_to(person.position)
		if distance < best_distance:
			best = member
			best_distance = distance
	var archer := _villager_shooting(person)
	var radius := float(person.current_task.context.get(CONTEXT_RANGE, 0.0)) if archer else ENGAGE_RADIUS
	if best.is_empty():
		for member in party.members:
			if not is_fighting(member) or not is_targetable(party, member) \
					or (not archer and _melee_on(party, member, individuals, game_data) >= MAX_ATTACKERS):
				continue
			var distance := _member_position(party, member).distance_to(person.position)
			if distance <= radius and distance < best_distance:
				best = member
				best_distance = distance
	if best.is_empty():
		_finish_villager(party, person, game_data)
		return
	person.current_task.context[CONTEXT_MEMBER_UID] = int(best.get(MEMBER_UID, -1))
	person.current_task.context.erase(CONTEXT_BEST_DISTANCE)
	_log("#%d %s passa a %s." % [person.id, person.name, _describe_member(party, best)])


# Perso il bersaglio: prima uno dei nostri che ha lui come bersaglio, poi uno che combatte entro ENGAGE_RADIUS con meno di
# MAX_ATTACKERS razziatori addosso. Nessuno: torna libero.
static func _retarget_raider(party: VisitorParty, member: Dictionary, individuals: Array[HumanIndividual], game_data: GameData,
		now: float) -> void:
	var position := _member_position(party, member)
	var best: HumanIndividual = null
	var best_distance := INF
	for person in _villagers_on(party, member, individuals):
		var distance := person.position.distance_to(position)
		if distance < best_distance:
			best = person
			best_distance = distance
	var archer := _raider_shooting(party, member)
	var radius := CombatService.shoot_range(Combatant.of_enemy(party, member, null)) if archer else ENGAGE_RADIUS
	if best == null and not member.has("captive"):
		for person in _villagers_fighting(party, individuals):
			var distance := person.position.distance_to(position)
			if distance <= radius and distance < best_distance \
					and (archer or _raiders_on(party, person, true).size() < MAX_ATTACKERS):
				best = person
				best_distance = distance
	if best == null:
		_free_raider(party, member, game_data)
		return
	member[MEMBER_FIGHT_WITH] = best.id
	member.erase(MEMBER_FIGHT_DOG)
	member.erase(MEMBER_BEST_DISTANCE)
	_log("%s passa a #%d %s." % [_describe_member(party, member), best.id, best.name])


# Il razziatore scende sotto il 40% e sopravvive al colpo alle spalle: molla il rapito, smette di razziare, ferito.
static func _raider_flees(party: VisitorParty, member: Dictionary, individuals: Array[HumanIndividual], world: World,
		game_data: GameData, now: float) -> void:
	_start_villager_chases(party, member, individuals, game_data, now)
	BandDogFightService.start_dog_chases(party, member, game_data, now)
	# Ferito grave (2026-12-13, raduno passo 3): molla bottino e rapito, tiene l'arma.
	BandRaidService.drop_loot(party, member, world, game_data, individuals)
	member["raid_done"] = true
	member[MEMBER_WOUNDED] = true
	member.erase("raid_path")
	_report_add(party, REPORT_ENEMIES_FLED, 1)
	_free_raider(party, member, game_data)
	_log("%s scappa ferito verso la banda." % _describe_member(party, member))


# Fine dello scontro per l'abitante vivo: se ha combattuto, ferita da battaglia, usura dell'arma, skill; il compito del
# duello si chiude.
static func _finish_villager(party: VisitorParty, person: HumanIndividual, game_data: GameData) -> void:
	var started := is_dueling(person) and bool(person.current_task.context.get(CONTEXT_STARTED, false))
	if started:
		var villager := Combatant.of_villager(person, game_data)
		# Armi usate (2b.2: arco e/o arma da mischia), una volta ciascuna; compiti salvati prima: l'arma da mischia.
		var used: Variant = person.current_task.context.get(CONTEXT_USED, null)
		var weapon_names: Array = (used as Array).duplicate() if used is Array \
			else [String(CombatService.melee_weapon(villager).get("name", ""))]
		if CombatService.end_fight(villager):
			_report_append(party, REPORT_WOUNDED, {"name": person.name, "age": person.get_age_years(game_data.get_absolute_day()),
				"id": person.id})
		_add_skill(person, SKILL_PER_FIGHT)
		for weapon_name in weapon_names:
			if String(weapon_name) == "":
				continue
			for slot in range(person.get_tool_slot_count()):
				if person.get_equipped_tool(slot) == String(weapon_name):
					person.consume_equipped_tool_use(slot, game_data)
					break
	_close_duel(person)


static func _close_duel(person: HumanIndividual) -> void:
	if is_dueling(person):
		person.current_task.context[CONTEXT_OVER] = true


# Razziatore che si avvicina al bersaglio (a `distance`): se guadagna almeno APPROACH_PROGRESS_STEP sulla distanza più
# corta raggiunta, il conto di "lascia perdere" riparte.
static func approach_progress(member: Dictionary, distance: float, now: float) -> void:
	if bool(member.get(MEMBER_FIGHT_STARTED, false)):
		return
	if distance < float(member.get(MEMBER_BEST_DISTANCE, INF)) - APPROACH_PROGRESS_STEP:
		member[MEMBER_BEST_DISTANCE] = distance
		member[MEMBER_FIGHT_SINCE] = now


static func _set_raider_target(member: Dictionary, person_id: int, now: float) -> void:
	member[MEMBER_FIGHT_WITH] = person_id
	member.erase(MEMBER_FIGHT_DOG)
	member.erase(MEMBER_BEST_DISTANCE)
	member[MEMBER_FIGHT_SINCE] = now
	member[MEMBER_FIGHT_STARTED] = false


static func _free_raider(party: VisitorParty, member: Dictionary, game_data: GameData) -> void:
	member.erase(MEMBER_STRUGGLE)
	member[MEMBER_FIGHT_WITH] = -1
	member.erase(MEMBER_FIGHT_DOG)
	member.erase(MEMBER_BEST_DISTANCE)
	member.erase(MEMBER_FIGHT_SINCE)
	member.erase(MEMBER_NEXT_EXCHANGE)
	member.erase(MEMBER_FIGHT_STARTED)
	member.erase(MEMBER_CORNERED)
	member.erase(MEMBER_CONTACT_SINCE)
	member.erase(MEMBER_CHASE_SINCE)
	member.erase(MEMBER_CHASE_FROM)
	member.erase("raid_path")
	if party.members.has(member):
		CombatService.end_fight(Combatant.of_enemy(party, member, game_data))


# Primo colpo di un abitante (o primo colpo ricevuto): lo scontro è cominciato davvero; conta per il resoconto.
static func _mark_started(party: VisitorParty, person: HumanIndividual) -> void:
	if is_dueling(person) and not bool(person.current_task.context.get(CONTEXT_STARTED, false)):
		person.current_task.context[CONTEXT_STARTED] = true
		_report_add(party, REPORT_FIGHTS, 1)


# --- Chi combatte con chi ---

# Abitanti che combattono contro `party` (compito del duello non chiuso).
static func _villagers_fighting(party: VisitorParty, individuals: Array[HumanIndividual]) -> Array[HumanIndividual]:
	var result: Array[HumanIndividual] = []
	for person in individuals:
		if person != null and _still_fighting(person, party):
			result.append(person)
	return result


static func is_fighting_party(person: HumanIndividual, party: VisitorParty) -> bool:
	return person != null and is_dueling(person) and _still_fighting(person, party)


static func _still_fighting(person: HumanIndividual, party: VisitorParty) -> bool:
	return _duel_party_id(person) == party.id and not bool(person.current_task.context.get(CONTEXT_OVER, false))


# Id della banda contro cui `person` combatte, -1 se nessuna.
static func _duel_party_id(person: HumanIndividual) -> int:
	if not is_dueling(person):
		return -1
	return int(person.current_task.context.get(CONTEXT_PARTY_ID, -1))


# Bersaglio dell'abitante (membro della banda), {} se non c'è più.
static func _duel_target(person: HumanIndividual, party: VisitorParty) -> Dictionary:
	if not is_dueling(person):
		return {}
	var uid := int(person.current_task.context.get(CONTEXT_MEMBER_UID, -1))
	for member in party.members:
		if int(member.get(MEMBER_UID, -2)) == uid:
			return member
	return {}


# Abitanti che hanno `member` come bersaglio; `melee_only` (2b.2): solo chi combatte da vicino (non gli arcieri che tirano).
static func _villagers_on(party: VisitorParty, member: Dictionary, individuals: Array[HumanIndividual],
		melee_only: bool = false) -> Array[HumanIndividual]:
	var result: Array[HumanIndividual] = []
	var uid := int(member.get(MEMBER_UID, -2))
	for person in individuals:
		if person != null and _still_fighting(person, party) and int(person.current_task.context.get(CONTEXT_MEMBER_UID, -1)) == uid \
				and not (melee_only and _villager_shooting(person)):
			result.append(person)
	return result


# Chi sta addosso a `member` da vicino (2b.5): abitanti da mischia e cani (limite di MAX_ATTACKERS).
static func _melee_on(party: VisitorParty, member: Dictionary, individuals: Array[HumanIndividual], game_data: GameData) -> int:
	return _villagers_on(party, member, individuals, true).size() + BandDogFightService.dogs_on(party, member, game_data).size()


# Razziatori che hanno `person` come bersaglio; `melee_only` (2b.2): solo chi combatte da vicino.
static func _raiders_on(party: VisitorParty, person: HumanIndividual, melee_only: bool = false) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for member in party.members:
		if int(member.get(MEMBER_FIGHT_WITH, -1)) == person.id and not bool(member.get(MEMBER_WOUNDED, false)) \
				and not (melee_only and _raider_shooting(party, member)):
			result.append(member)
	return result


static func _member_position(party: VisitorParty, member: Dictionary) -> Vector2:
	return member.get("pos", party.position)


static func _in_reach(a: Vector2, b: Vector2) -> bool:
	return _in_reach_distance(a.distance_to(b))


static func _in_reach_distance(distance: float) -> bool:
	return distance <= REACH_DISTANCE + REACH_MARGIN


static func _find_person(individuals: Array[HumanIndividual], id: int) -> HumanIndividual:
	if id == -1:
		return null
	for person in individuals:
		if person != null and person.id == id:
			return person
	return null


static func _add_skill(person: HumanIndividual, amount: float) -> void:
	var before := person.skill_military
	person.skill_military = minf(before + amount, maxf(HumanIndividual.SKILL_MAX, before))


# --- Resoconto ---

static func _report_add(party: VisitorParty, key: String, amount: int) -> void:
	party.band_combat[key] = int(party.band_combat.get(key, 0)) + amount


static func _report_append(party: VisitorParty, key: String, person: Dictionary) -> void:
	if not party.band_combat.has(key):
		party.band_combat[key] = []
	(party.band_combat[key] as Array).append(person)


# Ucciso in combattimento (2026-12-07): se era già tra i feriti di questa banda (ferito, scappato e raggiunto
# nell'inseguimento) ne esce, così compare una volta sola.
static func _report_killed(party: VisitorParty, person: HumanIndividual, game_data: GameData) -> void:
	var wounded: Variant = party.band_combat.get(REPORT_WOUNDED, [])
	if wounded is Array:
		for j in range((wounded as Array).size() - 1, -1, -1):
			var entry: Dictionary = wounded[j]
			if int(entry.get("id", -1)) == person.id if entry.has("id") else String(entry.get("name", "")) == person.name:
				(wounded as Array).remove_at(j)
		if (wounded as Array).is_empty():
			party.band_combat.erase(REPORT_WOUNDED)
	_report_append(party, REPORT_KILLED, {"name": person.name, "age": person.get_age_years(game_data.get_absolute_day()),
		"id": person.id})


# Un rapito liberato (BandRaidService.release_captive).
static func record_freed(party: VisitorParty, person: Dictionary) -> void:
	_report_append(party, REPORT_FREED, {"name": String(person.get("name", "")), "age": int(person.get("age", 0))})


# Morto per le ferite (2026-12-07, richiesta utente): chi muore con la ferita da battaglia ancora addosso passa, nel
# resoconto della banda in cui è stato ferito, da "feriti" a "uccisi" col segno REPORT_OF_WOUNDS. Si aggiornano la banda
# ancora sulla mappa e la voce più recente dello storico (BandHistoryService) che lo ha tra i feriti. Da
# GameTimeService._kill_individual, per ogni morte.
const REPORT_OF_WOUNDS := "of_wounds"


static func on_villager_died(person: HumanIndividual, game_data: GameData, cause: int) -> void:
	if cause == DeathTypes.DeathCause.KILLED_IN_COMBAT or person == null or game_data == null or not HealthConditionService.has_condition(person, CombatService.BATTLE_WOUND_ID):
		return
	for party in game_data.visitor_parties:
		_move_to_killed(party.band_combat, person)
	for i in range(game_data.band_history.size() - 1, -1, -1):
		var combat: Variant = (game_data.band_history[i] as Dictionary).get("combat", {})
		if combat is Dictionary and _move_to_killed(combat, person):
			_log("#%d %s morto per le ferite: segnato tra gli uccisi della banda #%d." % [person.id, person.name,
				int(game_data.band_history[i].get("party_id", -1))])
			return


# true se `person` era tra i feriti di `combat` (per id; nelle voci senza id, per nome).
static func _move_to_killed(combat: Dictionary, person: HumanIndividual) -> bool:
	var wounded: Variant = combat.get(REPORT_WOUNDED, [])
	if not wounded is Array:
		return false
	for j in range((wounded as Array).size()):
		var entry: Dictionary = wounded[j]
		var same := int(entry.get("id", -1)) == person.id if entry.has("id") else String(entry.get("name", "")) == person.name
		if not same:
			continue
		(wounded as Array).remove_at(j)
		var killed := entry.duplicate()
		killed[REPORT_OF_WOUNDS] = true
		if not combat.get(REPORT_KILLED, null) is Array:
			combat[REPORT_KILLED] = []
		(combat[REPORT_KILLED] as Array).append(killed)
		return true
	return false


# "Malk (24 anni, morto per le ferite), Ux (30 anni)".
static func _killed_text(people: Array) -> String:
	var parts: Array[String] = []
	for person in people:
		var key := "band_report_died_of_wounds_person" if bool(person.get(REPORT_OF_WOUNDS, false)) else "band_kidnapped_person"
		parts.append(GameContext.tr_text(key).format({"name": String(person.get("name", "")), "age": int(person.get("age", 0))}))
	return ", ".join(parts)


static func fought(party_combat: Dictionary) -> bool:
	return int(party_combat.get(REPORT_FIGHTS, 0)) > 0


# Righe del resoconto (finestra della banda, scheda 🛡️), già tradotte; [] se non c'è stato scontro.
static func report_lines(combat: Dictionary) -> Array[String]:
	var lines: Array[String] = []
	# Voci salvate prima del 2026-12-07: chi è tra gli uccisi non si ripete tra i feriti.
	var killed_names: Array = []
	for person in combat.get(REPORT_KILLED, []):
		killed_names.append(String(person.get("name", "")))
	for pair in [[REPORT_KILLED, "band_report_killed"], [REPORT_WOUNDED, "band_report_wounded"], [REPORT_FREED, "band_report_freed"]]:
		var people: Array = combat.get(pair[0], [])
		if String(pair[0]) == REPORT_WOUNDED:
			people = people.filter(func(person): return not killed_names.has(String(person.get("name", ""))))
		if not people.is_empty():
			var text := _killed_text(people) if String(pair[0]) == REPORT_KILLED else BandRaidService.kidnapped_text(people)
			lines.append(GameContext.tr_text(String(pair[1])).format({"people": text}))
	for pair in [[REPORT_ENEMIES_FALLEN, "band_report_enemies_fallen"], [REPORT_ENEMIES_FLED, "band_report_enemies_fled"]]:
		var count := int(combat.get(pair[0], 0))
		if count > 0:
			lines.append(GameContext.tr_text(String(pair[1])).format({"count": count}))
	# Cani (2b.5).
	for pair in [[REPORT_DOGS_KILLED, "band_report_dogs_fallen"], [REPORT_DOGS_WOUNDED, "band_report_dogs_wounded"]]:
		var dogs: Variant = combat.get(pair[0], [])
		if dogs is Array and not (dogs as Array).is_empty():
			lines.append(GameContext.tr_text(String(pair[1])).format({"count": (dogs as Array).size()}))
	if bool(combat.get(REPORT_ROUTED, false)):
		lines.append(GameContext.tr_text("band_report_routed"))
	return lines


# Resoconto salvabile (JSON): copia con i tipi a posto dopo il caricamento.
static func load_report(raw: Variant) -> Dictionary:
	var result: Dictionary = {}
	if not raw is Dictionary:
		return result
	for key in [REPORT_FIGHTS, REPORT_ENEMIES_FALLEN, REPORT_ENEMIES_FLED]:
		if raw.has(key):
			result[key] = int(raw[key])
	if bool(raw.get(REPORT_ROUTED, false)):
		result[REPORT_ROUTED] = true
	# Bottino caduto e parte portata via (2026-12-13, BandRaidService).
	for key in [BandRaidService.LOOT_DROPPED_VALUE, BandRaidService.LOOT_KEPT_SHARE, MilitaryExperienceService.APPLIED_KEY,
			ChiefTrustService.TRUST_APPLIED_KEY]:
		if raw.has(key):
			result[key] = float(raw[key])
	if bool(raw.get(BandRaidService.RECALLED, false)):
		result[BandRaidService.RECALLED] = true
	for key in [REPORT_DOGS_KILLED, REPORT_DOGS_WOUNDED]:
		var raw_dogs: Variant = raw.get(key, [])
		if raw_dogs is Array and not (raw_dogs as Array).is_empty():
			var dog_ids: Array = []
			for dog_id in raw_dogs:
				dog_ids.append(int(dog_id))
			result[key] = dog_ids
	for key in [REPORT_KILLED, REPORT_WOUNDED, REPORT_FREED]:
		var people: Array = []
		var raw_people: Variant = raw.get(key, [])
		if raw_people is Array:
			for person in raw_people:
				if person is Dictionary:
					var loaded := {"name": String(person.get("name", "")), "age": int(person.get("age", 0))}
					if person.has("id"):
						loaded["id"] = int(person["id"])
					if bool(person.get(REPORT_OF_WOUNDS, false)):
						loaded[REPORT_OF_WOUNDS] = true
					people.append(loaded)
		if not people.is_empty():
			result[key] = people
	return result


static func _describe_member(party: VisitorParty, member: Dictionary) -> String:
	return "razziatore %d della banda #%d" % [int(member.get(MEMBER_UID, -1)), party.id]


static func _log(text: String) -> void:
	if DebugLogging.ENABLED and CombatService.SHOW_COMBAT_LOGS:
		print("[COMBAT] " + text)
