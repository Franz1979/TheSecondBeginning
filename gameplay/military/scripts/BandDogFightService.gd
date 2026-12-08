class_name BandDogFightService
extends RefCounted

# Cani nello scontro della razzia (2026-12-07, richiesta utente — passo 2b.5). Stessa logica degli abitanti
# (BandFightService), con le regole generiche del colpo (CombatService, Combatant.of_animal: il morso come arma, salute =
# health_ratio × DomesticAnimalRules.combat_max_health). Stateless, funzioni statiche; lo stato è nel DomesticAnimal
# (fight_*, mai salvato) e nel membro della banda (BandFightService.MEMBER_FIGHT_DOG).
#
# Chi: i cani di guardia (DomesticAnimalGuardService.guard_dogs: adulti o vecchi, col corpo nella macrocella della banda)
# di una specie con combat_max_health > 0, con almeno il 40% di salute.
#   - Abbaiano ai razziatori entro guard_alarm_radius (bark_emitter), di nuovo ogni guard_bark_interval_hours.
#   - Entrano nello scontro (solo a razzia aperta): il cane che segue una persona (follow_person_id) che combatte va contro
#     lo stesso razziatore; altrimenti aiuta l'abitante che combatte più vicino entro guard_help_radius (stesso razziatore);
#     altrimenti (2026-12-08, richiesta utente) aiuta il cane che combatte più vicino entro guard_help_radius: contro il suo
#     razziatore, o se lì non c'è posto contro uno di quelli che lo attaccano; altrimenti (2026-12-08, richiesta utente)
#     morde il razziatore più vicino che porta via un rapito entro guard_help_radius (sotto il 40% lo molla);
#     altrimenti si difende da solo: morde il razziatore più vicino entro DEFEND_RADIUS da lui. Sempre se su quel razziatore
#     da vicino ci sono meno di MAX_DOG_ATTACKERS (abitanti da mischia + cani; 5, 2026-12-08: i cani si affollano più degli
#     uomini, che restano a MAX_ATTACKERS). Morso 800 (dog.tres, 2026-12-08: tra coltello e lancia di legno).
# Colpi (a ogni giro dello scontro): il cane a portata morde; se il razziatore ha lui come bersaglio è uno scambio conteso,
# altrimenti di fianco. Un razziatore libero (senza rapito) morso si volta contro il cane (MEMBER_FIGHT_DOG). I razziatori
# liberi si uniscono contro un cane come contro un uomo (entro ENGAGE_RADIUS, o la gittata per l'arciere; al massimo MAX_ATTACKERS su un cane, arcieri compresi — 2026-12-08), ma non vanno a
# cercarsi i cani da soli. Il cane dà il colpo alle spalle a chi si volta ma non lo riceve (2026-12-08: scappa più veloce
# di un uomo); l'inseguimento vale nei due sensi. Difesa del cane (dog.tres, 2026-12-08): 12 da vicino, 8 contro le frecce.
# Sotto il 40% il cane scappa verso il magazzino (al passo delle sue ferite) e chi lo aveva come bersaglio lo insegue se è
# più veloce (l'arciere tira finché lo ha a gittata); arrivato, torna a seguire la gente. A 0 muore (carcassa, come le altre
# morti dei domestici). Ferite gravi: sotto il 20% per BandFightService.CRITICAL_DAYS muore (tick_critical).
# Resoconto: cani caduti e feriti (BandFightService.REPORT_DOGS_*). Nessuna skill per i cani.

const DEFEND_RADIUS: float = 3.0
const MAX_DOG_ATTACKERS: int = 5
const POINT_REPLAN_DISTANCE: float = 0.5
const HOME_ARRIVED_DISTANCE: float = 2.0
const HOURS_PER_DAY: float = 24.0


# --- Chi combatte ---

static func _fights(animal: DomesticAnimal) -> bool:
	var rules := DomesticAnimalCalculator.get_rules(animal.species)
	return rules != null and rules.combat_max_health > 0.0


# Cani che combattono contro `party` (non in fuga).
static func fighting_dogs(party: VisitorParty, game_data: GameData) -> Array[DomesticAnimal]:
	var result: Array[DomesticAnimal] = []
	if game_data == null:
		return result
	for animal in game_data.domestic_animals:
		if animal.fight_party_id == party.id and not animal.fight_fleeing:
			result.append(animal)
	return result


static func any_dog(party: VisitorParty, game_data: GameData) -> bool:
	return not fighting_dogs(party, game_data).is_empty()


# Cani che hanno `member` come bersaglio.
static func dogs_on(party: VisitorParty, member: Dictionary, game_data: GameData) -> Array[DomesticAnimal]:
	var result: Array[DomesticAnimal] = []
	var uid := int(member.get(BandFightService.MEMBER_UID, -2))
	for animal in fighting_dogs(party, game_data):
		if animal.fight_target_uid == uid:
			result.append(animal)
	return result


# Razziatori che hanno il cane come bersaglio; `melee_only`: non gli arcieri che tirano.
static func raiders_on_dog(party: VisitorParty, animal: DomesticAnimal, melee_only: bool = false) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for member in party.members:
		if int(member.get(BandFightService.MEMBER_FIGHT_WITH, -1)) == -1 \
				and int(member.get(BandFightService.MEMBER_FIGHT_DOG, -1)) == animal.id \
				and not bool(member.get(BandFightService.MEMBER_WOUNDED, false)) \
				and not (melee_only and BandFightService._raider_shooting(party, member)):
			result.append(member)
	return result


# Posizione del cane `dog_id` (per il razziatore che lo ha come bersaglio), Vector2.INF se non c'è più.
static func dog_position(dog_id: int) -> Vector2:
	var game_data: GameData = GameSettings.active_game_data
	var animal := DomesticAnimalService.find_animal(game_data, dog_id) if game_data != null else null
	return animal.position if animal != null and animal.body_id != 0 else Vector2.INF


# Ogni fotogramma (DomesticAnimalBodyService.sync_bodies): true = il corpo lo muove lo scontro (chi segue la gente lo lascia
# stare). Banda sparita, razzia finita o banda rotta: il cane torna a seguire la gente.
static func holds_body(animal: DomesticAnimal, game_data: GameData) -> bool:
	if animal.fight_party_id < 0:
		return false
	var party := BandTalkService.find_party(game_data, animal.fight_party_id)
	if party == null or party.phase != VisitorTypes.Phase.RAIDING or BandFightService.is_routed(party):
		release(animal, party, game_data)
		return false
	return true


# --- Ogni fotogramma (BandFightService.tick) ---

static func update(party: VisitorParty, individuals: Array[HumanIndividual], world: World, game_data: GameData, now: float) -> void:
	if game_data == null:
		return
	_refresh(party, individuals, game_data, now)
	var open := _party_open(party)
	for animal in DomesticAnimalGuardService.guard_dogs(game_data, party.macro_coords):
		if animal.fight_party_id >= 0 and animal.fight_party_id != party.id:
			continue
		var rules := DomesticAnimalCalculator.get_rules(animal.species)
		if rules == null or rules.combat_max_health <= 0.0:
			continue
		_bark(party, animal, rules, now)
		if open and animal.fight_party_id < 0 and animal.health_ratio >= CombatService.FLEE_HEALTH_RATIO:
			_try_engage(party, animal, rules, individuals, game_data, now)
	if open:
		_raiders_join_dogs(party, game_data, now)
	_move(party, world, game_data)


static func _party_open(party: VisitorParty) -> bool:
	return party.phase == VisitorTypes.Phase.RAIDING and not party.band_fleeing and not BandBreachService.is_active(party) \
		and not BandFightService.is_routed(party)


static func _bark(party: VisitorParty, animal: DomesticAnimal, rules: DomesticAnimalRules, now: float) -> void:
	var nearest := BandFightService._nearest_raider_position(party, animal.position)
	if nearest.distance_to(animal.position) > rules.guard_alarm_radius:
		# Fuori portata: al prossimo avvicinamento abbaia subito.
		animal.fight_bark_next = -1.0
		return
	if now < animal.fight_bark_next:
		return
	animal.fight_bark_next = now + rules.guard_bark_interval_hours / HOURS_PER_DAY
	_log("%s #%d abbaia ai razziatori della banda #%d (a %.1f microcelle)." % [animal.species, animal.id, party.id,
		nearest.distance_to(animal.position)])
	if DomesticAnimalGuardService.bark_emitter.is_valid():
		DomesticAnimalGuardService.bark_emitter.call(animal)


# Entrata nello scontro (vedi intestazione).
static func _try_engage(party: VisitorParty, animal: DomesticAnimal, rules: DomesticAnimalRules, individuals: Array[HumanIndividual],
		game_data: GameData, now: float) -> void:
	var target: Dictionary = {}
	var how := ""
	var owner := BandFightService._find_person(individuals, animal.follow_person_id)
	if owner != null and BandFightService._still_fighting(owner, party):
		var mate := BandFightService._duel_target(owner, party)
		if _open_target(party, mate, individuals, game_data):
			target = mate
			how = "insieme a #%d %s" % [owner.id, owner.name]
	if target.is_empty():
		var best_distance := INF
		for person in BandFightService._villagers_fighting(party, individuals):
			var distance := person.position.distance_to(animal.position)
			if distance > rules.guard_help_radius or distance >= best_distance:
				continue
			var mate := BandFightService._duel_target(person, party)
			if _open_target(party, mate, individuals, game_data):
				target = mate
				best_distance = distance
				how = "in aiuto di #%d %s" % [person.id, person.name]
	# Aiuto tra cani (2026-12-08).
	if target.is_empty():
		var best_distance := INF
		for other in fighting_dogs(party, game_data):
			var distance := other.position.distance_to(animal.position)
			if other == animal or distance > rules.guard_help_radius or distance >= best_distance:
				continue
			var mate := _dog_help_target(party, other, individuals, game_data)
			if not mate.is_empty():
				target = mate
				best_distance = distance
				how = "in aiuto di %s #%d" % [other.species, other.id]
	# Contro chi rapisce (2026-12-08).
	if target.is_empty():
		var best_distance := INF
		for member in party.members:
			if not member.has("captive"):
				continue
			var distance := _member_position(party, member).distance_to(animal.position)
			if distance <= rules.guard_help_radius and distance < best_distance and _open_target(party, member, individuals, game_data):
				target = member
				best_distance = distance
				how = "contro chi rapisce %s" % String((member["captive"] as Dictionary).get("name", ""))
	if target.is_empty():
		var best_distance := INF
		for member in party.members:
			var distance := _member_position(party, member).distance_to(animal.position)
			if distance <= DEFEND_RADIUS and distance < best_distance and _open_target(party, member, individuals, game_data):
				target = member
				best_distance = distance
				how = "per difendersi"
	if target.is_empty():
		return
	animal.fight_party_id = party.id
	animal.fight_target_uid = int(target.get(BandFightService.MEMBER_UID, -1))
	animal.fight_since = now
	animal.fight_best_distance = INF
	animal.fight_started = false
	animal.fight_fleeing = false
	animal.fight_chase_since = -1.0
	animal.fight_point = Vector2(INF, INF)
	# Fuori dalla guardia contro i branchi e dalla caccia finché combatte.
	animal.guard_running = true
	animal.guard_confront_group_id = -1
	_log("%s #%d attacca %s (%s)." % [animal.species, animal.id, BandFightService._describe_member(party, target), how])


# Contro chi va un cane che aiuta `other`: il suo razziatore se c'è posto, altrimenti il più vicino tra quelli che lo
# attaccano con posto; {} se nessuno.
static func _dog_help_target(party: VisitorParty, other: DomesticAnimal, individuals: Array[HumanIndividual],
		game_data: GameData) -> Dictionary:
	var mate := _target_of(party, other)
	if _open_target(party, mate, individuals, game_data):
		return mate
	var best: Dictionary = {}
	var best_distance := INF
	for member in raiders_on_dog(party, other):
		var distance := _member_position(party, member).distance_to(other.position)
		if distance < best_distance and _open_target(party, member, individuals, game_data):
			best = member
			best_distance = distance
	return best


static func _open_target(party: VisitorParty, member: Dictionary, individuals: Array[HumanIndividual], game_data: GameData) -> bool:
	return not member.is_empty() and BandFightService.is_targetable(party, member) \
		and BandFightService._melee_on(party, member, individuals, game_data) < MAX_DOG_ATTACKERS


# Razziatori liberi che si uniscono contro un cane (come _raiders_join contro gli abitanti, che hanno la precedenza).
static func _raiders_join_dogs(party: VisitorParty, game_data: GameData, now: float) -> void:
	var dogs := fighting_dogs(party, game_data)
	if dogs.is_empty():
		return
	for member in party.members:
		if BandFightService.is_fighting(member) or bool(member.get(BandFightService.MEMBER_WOUNDED, false)) or member.has("captive"):
			continue
		var raider := Combatant.of_enemy(party, member, null)
		var archer := CombatService.can_shoot(raider)
		if not archer and not CombatService.has_melee_weapon(raider):
			continue
		var radius := CombatService.shoot_range(raider) if archer else BandFightService.ENGAGE_RADIUS
		var position := _member_position(party, member)
		var best: DomesticAnimal = null
		var best_distance := INF
		for animal in dogs:
			var distance := animal.position.distance_to(position)
			if distance > radius or distance >= best_distance \
					or raiders_on_dog(party, animal).size() >= BandFightService.MAX_ATTACKERS:
				continue
			best = animal
			best_distance = distance
		if best != null:
			_set_raider_on_dog(member, best.id, now)
			_log("%s si unisce allo scontro contro %s #%d." % [BandFightService._describe_member(party, member), best.species, best.id])


static func _set_raider_on_dog(member: Dictionary, dog_id: int, now: float) -> void:
	member[BandFightService.MEMBER_FIGHT_WITH] = -1
	member[BandFightService.MEMBER_FIGHT_DOG] = dog_id
	member[BandFightService.MEMBER_FIGHT_SINCE] = now
	member.erase(BandFightService.MEMBER_BEST_DISTANCE)
	member[BandFightService.MEMBER_FIGHT_STARTED] = false


# Bersagli persi, inseguimenti finiti, avvicinamenti troppo lunghi (come BandFightService._refresh_targets).
static func _refresh(party: VisitorParty, individuals: Array[HumanIndividual], game_data: GameData, now: float) -> void:
	for animal in fighting_dogs(party, game_data):
		var target := _target_of(party, animal)
		if animal.fight_chase_since >= 0.0:
			if target.is_empty() or BandFightService._chase_over(_member_position(party, target), animal.position,
					animal.fight_chase_from, animal.fight_chase_since, now, -1.0):
				_log("%s #%d smette di inseguire." % [animal.species, animal.id])
				animal.fight_chase_since = -1.0
				_retarget(party, animal, individuals, game_data)
			continue
		if target.is_empty() or not BandFightService.is_targetable(party, target):
			_retarget(party, animal, individuals, game_data)
			continue
		if not animal.fight_started:
			# Si sta avvicinando: il conto riparte (BandFightService.APPROACH_PROGRESS_STEP).
			var distance := animal.position.distance_to(_member_position(party, target))
			if distance < animal.fight_best_distance - BandFightService.APPROACH_PROGRESS_STEP:
				animal.fight_best_distance = distance
				animal.fight_since = now
		if not animal.fight_started and now - animal.fight_since > BandFightService.APPROACH_TIMEOUT_DAYS:
			_log("%s #%d non riesce a raggiungere %s: lascia perdere." % [animal.species, animal.id,
				BandFightService._describe_member(party, target)])
			release(animal, party, game_data)
	for member in party.members.duplicate():
		var dog_id := int(member.get(BandFightService.MEMBER_FIGHT_DOG, -1))
		if dog_id == -1 or int(member.get(BandFightService.MEMBER_FIGHT_WITH, -1)) != -1:
			continue
		var animal := DomesticAnimalService.find_animal(game_data, dog_id)
		var raider_position := _member_position(party, member)
		if member.has(BandFightService.MEMBER_CHASE_SINCE):
			var shooting := BandFightService._raider_shooting(party, member)
			if animal == null or animal.fight_party_id != party.id or BandFightService._chase_over(animal.position, raider_position,
					member.get(BandFightService.MEMBER_CHASE_FROM, animal.position), float(member[BandFightService.MEMBER_CHASE_SINCE]),
					now, CombatService.shoot_range(Combatant.of_enemy(party, member, null)) if shooting else -1.0):
				_log("%s smette di inseguire il cane." % BandFightService._describe_member(party, member))
				BandFightService._free_raider(party, member, game_data)
			continue
		if animal == null or animal.fight_party_id != party.id or animal.fight_fleeing:
			BandFightService._free_raider(party, member, game_data)
			continue
		BandFightService.approach_progress(member, raider_position.distance_to(animal.position), now)
		if not bool(member.get(BandFightService.MEMBER_FIGHT_STARTED, false)) \
				and now - float(member.get(BandFightService.MEMBER_FIGHT_SINCE, now)) > BandFightService.APPROACH_TIMEOUT_DAYS:
			BandFightService._free_raider(party, member, game_data)


# Perso il bersaglio: prima un razziatore che ha il cane come bersaglio, poi uno che combatte entro ENGAGE_RADIUS, poi uno
# entro DEFEND_RADIUS (sempre col posto da vicino libero). Nessuno: il cane esce dallo scontro.
static func _retarget(party: VisitorParty, animal: DomesticAnimal, individuals: Array[HumanIndividual], game_data: GameData) -> void:
	var best: Dictionary = {}
	var best_distance := INF
	for member in raiders_on_dog(party, animal):
		var distance := _member_position(party, member).distance_to(animal.position)
		if distance < best_distance and BandFightService.is_targetable(party, member):
			best = member
			best_distance = distance
	if best.is_empty():
		for member in party.members:
			var distance := _member_position(party, member).distance_to(animal.position)
			var in_range := distance <= DEFEND_RADIUS or (BandFightService.is_fighting(member) and distance <= BandFightService.ENGAGE_RADIUS)
			if in_range and distance < best_distance and _open_target(party, member, individuals, game_data):
				best = member
				best_distance = distance
	if best.is_empty():
		release(animal, party, game_data)
		return
	animal.fight_target_uid = int(best.get(BandFightService.MEMBER_UID, -1))
	animal.fight_best_distance = INF
	_log("%s #%d passa a %s." % [animal.species, animal.id, BandFightService._describe_member(party, best)])


# Fine dello scontro per il cane: i razziatori che lo avevano come bersaglio tornano liberi, il cane torna a seguire la gente.
static func release(animal: DomesticAnimal, party: VisitorParty, game_data: GameData) -> void:
	if party != null:
		for member in party.members:
			if int(member.get(BandFightService.MEMBER_FIGHT_DOG, -1)) == animal.id \
					and int(member.get(BandFightService.MEMBER_FIGHT_WITH, -1)) == -1:
				BandFightService._free_raider(party, member, game_data)
	if game_data != null:
		Combatant.of_animal(animal, game_data).clear_record()
	animal.fight_party_id = -1
	animal.fight_target_uid = -1
	animal.fight_started = false
	animal.fight_fleeing = false
	animal.fight_chase_since = -1.0
	animal.fight_point = Vector2(INF, INF)
	animal.guard_running = false
	# Sceglie di nuovo chi seguire al prossimo fotogramma.
	animal.follow_person_id = -1
	animal.follow_hours_left = 0.0


# Banda rotta (BandFightService._check_rout): tutti i suoi cani escono dallo scontro.
static func release_party(party: VisitorParty, game_data: GameData) -> void:
	if game_data == null:
		return
	for animal in game_data.domestic_animals:
		if animal.fight_party_id == party.id:
			release(animal, party, game_data)


# Corpo: di corsa accanto al bersaglio (o dietro a chi scappa), al magazzino se scappa; le ferite rallentano.
static func _move(party: VisitorParty, world: World, game_data: GameData) -> void:
	for animal in game_data.domestic_animals.duplicate():
		if animal.fight_party_id != party.id or animal.body_id == 0:
			continue
		# Il rallentamento delle ferite lo fa già il motore degli animali (AnimalGroupRenderer._wounded_speed_factor): uno solo.
		var speed := 1.0
		if animal.fight_fleeing:
			var home := DomesticAnimalBodyService._home_point(animal, WildAnimalGroupService.find_anchor_storage(world))
			if animal.position.distance_to(home) <= HOME_ARRIVED_DISTANCE:
				_log("%s #%d è al sicuro al magazzino." % [animal.species, animal.id])
				release(animal, party, game_data)
				continue
			_go(animal, home, speed)
			continue
		var target := _target_of(party, animal)
		if target.is_empty():
			continue
		var target_position := _member_position(party, target)
		var point := target_position
		if animal.fight_chase_since < 0.0:
			if animal.position.distance_to(target_position) <= BandFightService.REACH_DISTANCE:
				point = animal.position
			else:
				point = target_position + (animal.position - target_position).normalized() * BandFightService.REACH_DISTANCE * 0.9
		_go(animal, point, speed)


static func _go(animal: DomesticAnimal, point: Vector2, speed: float) -> void:
	if animal.fight_point.distance_to(point) <= POINT_REPLAN_DISTANCE:
		return
	animal.fight_point = point
	AnimalGroupRenderer.set_live_behavior(animal.body_id, AnimalVisualGroup.Behavior.GO_TO, point, 0.0, 0.0, speed, true)


# --- Giro di colpi (BandFightService.tick, dopo quello degli abitanti) ---

static func strike_round(party: VisitorParty, individuals: Array[HumanIndividual], world: World, game_data: GameData, now: float) -> void:
	if game_data == null:
		return
	# Cani: mordono chi hanno a portata.
	for animal in fighting_dogs(party, game_data):
		if animal.fight_fleeing or DomesticAnimalService.find_animal(game_data, animal.id) == null:
			continue
		var target := _target_of(party, animal)
		if target.is_empty() or not BandFightService._in_reach(animal.position, _member_position(party, target)):
			continue
		var dog := Combatant.of_animal(animal, game_data)
		var enemy := Combatant.of_enemy(party, target, game_data)
		if animal.fight_chase_since >= 0.0:
			BandFightService._after_chase_hit(party, CombatService.chase_strike(dog, enemy, false, world, now), game_data)
			continue
		_mark_started(party, animal)
		var result: Dictionary
		if int(target.get(BandFightService.MEMBER_FIGHT_DOG, -1)) == animal.id \
				and int(target.get(BandFightService.MEMBER_FIGHT_WITH, -1)) == -1 and not BandFightService._raider_shooting(party, target):
			result = CombatService.melee_exchange(dog, enemy, world, now)
		else:
			# Razziatore libero morso: si volta contro il cane (dal prossimo giro risponde).
			if not BandFightService.is_fighting(target) and not target.has("captive"):
				_set_raider_on_dog(target, animal.id, now)
				_log("%s si volta contro %s #%d." % [BandFightService._describe_member(party, target), animal.species, animal.id])
			result = CombatService.side_strike(dog, enemy, false, world, now)
		target[BandFightService.MEMBER_FIGHT_STARTED] = true
		BandFightService._after_hit(party, result, dog, enemy, individuals, world, game_data, now)
	# Razziatori contro i cani: l'arciere tira da lontano, da vicino colpisce chi non è in scambio conteso con lui.
	for member in party.members.duplicate():
		if not party.members.has(member) or bool(member.get(BandFightService.MEMBER_WOUNDED, false)) \
				or int(member.get(BandFightService.MEMBER_FIGHT_WITH, -1)) != -1:
			continue
		var animal := DomesticAnimalService.find_animal(game_data, int(member.get(BandFightService.MEMBER_FIGHT_DOG, -1)))
		if animal == null or animal.fight_party_id != party.id:
			continue
		var enemy := Combatant.of_enemy(party, member, game_data)
		var distance := animal.position.distance_to(_member_position(party, member))
		var ranged := BandFightService._raider_shooting(party, member) and not BandFightService._in_reach_distance(distance) \
			and distance <= CombatService.shoot_range(enemy)
		if not ranged and not BandFightService._in_reach_distance(distance):
			continue
		var dog := Combatant.of_animal(animal, game_data)
		if member.has(BandFightService.MEMBER_CHASE_SINCE):
			_after_chase_strike(party, animal, CombatService.chase_strike(enemy, dog, ranged, world, now), game_data)
			continue
		if animal.fight_fleeing:
			continue
		if not ranged and animal.fight_target_uid == int(member.get(BandFightService.MEMBER_UID, -2)):
			continue
		member[BandFightService.MEMBER_FIGHT_STARTED] = true
		_mark_started(party, animal)
		BandFightService._after_hit(party, CombatService.side_strike(enemy, dog, ranged, world, now), enemy, dog, individuals, world,
			game_data, now)


static func _mark_started(party: VisitorParty, animal: DomesticAnimal) -> void:
	if not animal.fight_started:
		animal.fight_started = true
		BandFightService._report_add(party, BandFightService.REPORT_FIGHTS, 1)


# --- Conseguenze ---

# Colpo a un cane (BandFightService._after_hit, dopo i colpi alle spalle): morto o in fuga.
static func after_dog_hit(party: VisitorParty, animal: DomesticAnimal, outcome: String, game_data: GameData, now: float) -> void:
	if outcome == CombatService.OUTCOME_DEAD:
		_report_dog(party, BandFightService.REPORT_DOGS_KILLED, animal.id)
		release(animal, party, game_data)
	elif outcome == CombatService.OUTCOME_MUST_FLEE:
		_dog_flees(party, animal, now)


# Colpo a un cane che scappa (inseguimento).
static func _after_chase_strike(party: VisitorParty, animal: DomesticAnimal, result: Dictionary, game_data: GameData) -> void:
	if bool(result["hit"]) and String(result["outcome"]) == CombatService.OUTCOME_DEAD:
		_report_dog(party, BandFightService.REPORT_DOGS_KILLED, animal.id)
		release(animal, party, game_data)


# Il cane scende sotto il 40%: scappa verso il magazzino; chi lo aveva come bersaglio lo insegue se più veloce.
static func _dog_flees(party: VisitorParty, animal: DomesticAnimal, now: float) -> void:
	animal.fight_fleeing = true
	animal.fight_chase_since = -1.0
	animal.fight_target_uid = -1
	animal.fight_point = Vector2(INF, INF)
	_report_dog(party, BandFightService.REPORT_DOGS_WOUNDED, animal.id)
	_log("%s #%d scappa ferito verso il magazzino." % [animal.species, animal.id])
	var dog_speed := _dog_speed(animal)
	for member in raiders_on_dog(party, animal):
		if member.has("captive"):
			continue
		if not BandFightService._raider_shooting(party, member) and BandFightService._fight_speed() <= dog_speed:
			continue
		member[BandFightService.MEMBER_CHASE_SINCE] = now
		member[BandFightService.MEMBER_CHASE_FROM] = animal.position
		_log("%s insegue %s #%d." % [BandFightService._describe_member(party, member), animal.species, animal.id])


# Un razziatore si volta e scappa (BandFightService._raider_flees): i cani che lo avevano come bersaglio lo inseguono se più
# veloci.
static func start_dog_chases(party: VisitorParty, member: Dictionary, game_data: GameData, now: float) -> void:
	var position := _member_position(party, member)
	var flee_speed := BandFightService._fight_speed() * CombatService.speed_factor(Combatant.of_enemy(party, member, game_data))
	for animal in dogs_on(party, member, game_data):
		if _dog_speed(animal) <= flee_speed:
			continue
		animal.fight_chase_since = now
		animal.fight_chase_from = position
		_log("%s #%d insegue %s." % [animal.species, animal.id, BandFightService._describe_member(party, member)])


# Velocità del cane: la corsa della specie selvatica d'origine (hop_speed, stessa unità delle persone), rallentata dalle
# ferite con la stessa formula del motore degli animali che lo muove (AnimalGroupRenderer._wounded_speed_factor), così il
# conto dell'inseguimento e il cane vero vanno uguali.
static func _dog_speed(animal: DomesticAnimal) -> float:
	var wild := DomesticAnimalCalculator.get_wild_rules(animal.species)
	var base := wild.hop_speed if wild != null else 0.0
	return base * (AnimalGroupRenderer.WOUNDED_SPEED_MIN + (1.0 - AnimalGroupRenderer.WOUNDED_SPEED_MIN) * clampf(animal.health_ratio, 0.0, 1.0))


# Ferite gravi (BandFightService.tick_critical): sotto il 20% per CRITICAL_DAYS il cane muore.
static func tick_critical(game_data: GameData, now: float) -> void:
	for animal in game_data.domestic_animals.duplicate():
		if animal.building_id >= 0 or not _fights(animal):
			continue
		if animal.health_ratio >= CombatService.CRAWL_HEALTH_RATIO:
			animal.critical_since = -1.0
			continue
		if animal.critical_since < 0.0:
			animal.critical_since = now
			_log("%s #%d: ferite gravi (salute %d%%): muore tra %.0f giorno." % [animal.species, animal.id,
				roundi(animal.health_ratio * 100.0), BandFightService.CRITICAL_DAYS])
		elif now - animal.critical_since >= BandFightService.CRITICAL_DAYS:
			_log("%s #%d muore per le ferite." % [animal.species, animal.id])
			for party in game_data.visitor_parties:
				var wounded: Variant = party.band_combat.get(BandFightService.REPORT_DOGS_WOUNDED, [])
				if wounded is Array and (wounded as Array).has(animal.id):
					_report_dog(party, BandFightService.REPORT_DOGS_KILLED, animal.id)
				if animal.fight_party_id == party.id:
					release(animal, party, game_data)
			DomesticAnimalLifeService.kill(game_data, animal, "ferite gravi")


# Resoconto: un cane una volta sola; il caduto esce dai feriti.
static func _report_dog(party: VisitorParty, key: String, dog_id: int) -> void:
	if not party.band_combat.get(key, null) is Array:
		party.band_combat[key] = []
	var ids: Array = party.band_combat[key]
	if not ids.has(dog_id):
		ids.append(dog_id)
	if key == BandFightService.REPORT_DOGS_KILLED:
		var wounded: Variant = party.band_combat.get(BandFightService.REPORT_DOGS_WOUNDED, [])
		if wounded is Array:
			(wounded as Array).erase(dog_id)
			if (wounded as Array).is_empty():
				party.band_combat.erase(BandFightService.REPORT_DOGS_WOUNDED)


# --- Lettura ---

static func _target_of(party: VisitorParty, animal: DomesticAnimal) -> Dictionary:
	for member in party.members:
		if int(member.get(BandFightService.MEMBER_UID, -2)) == animal.fight_target_uid:
			return member
	return {}


static func _member_position(party: VisitorParty, member: Dictionary) -> Vector2:
	return member.get("pos", party.position)


static func _log(text: String) -> void:
	if DebugLogging.ENABLED and CombatService.SHOW_COMBAT_LOGS:
		print("[COMBAT] " + text)
