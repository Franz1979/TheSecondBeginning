class_name CombatService
extends RefCounted

# Regole del colpo (2026-12-07, richiesta utente — scontro, passo 1). Generiche: valgono per OGNI combattimento (razzia
# oggi, domani altri), tra due Combatant qualsiasi. Chi entra nello scontro, con chi e quando lo decide chi usa il
# servizio (passo 2 per la razzia); qui solo cosa succede a un colpo. Stateless, funzioni statiche.
#
# Colpisce?   soglia = mira × skill Militare × salute di chi colpisce × difesa di chi è colpito, tra 5% e 95%
#               mira    = handling / (handling + HANDLING_CURVE_K)                      (valori di guerra dell'arma)
#               skill   = 1 + SKILL_BONUS × skill Militare (0-1)                         (chiave SKILL_EFFECT_KEY)
#               salute  = HEALTH_FACTOR_MIN + (1 − HEALTH_FACTOR_MIN) × salute / salute massima
#               difesa  = DEFENSE_CURVE_K / (DEFENSE_CURVE_K + difesa)  (da vicino, o da lontano contro le frecce;
#                         non conta nel colpo alle spalle)
# Quanto male? danno = attacco × caso tra DAMAGE_ROLL_MIN e DAMAGE_ROLL_MAX × ARMOR_CURVE_K / (ARMOR_CURVE_K + armatura)
#
# Tre modi di colpire:
#   scambio conteso (melee_exchange): tirano tutti e due; colpisce chi riesce da solo; se riescono entrambi vince il
#     margine (soglia − tiro) più alto e l'altro è parato; nessuno = niente.
#   colpo di fianco (side_strike): tira solo l'attaccante (un altro avversario nel corpo a corpo, o una freccia); il
#     bersaglio non risponde ma la sua difesa conta.
#   colpo alle spalle (back_strike): a chi si volta per scappare, una volta per avversario in uno scontro; niente difesa.
#
# Armi in guerra (decisione 2026-12-06): da lontano solo le armi a munizioni (required_ammo_category >= 0, oggi l'arco):
# mira dell'arma, danno della munizione, un uso di munizione per tiro. Tutte le altre, lance comprese, solo corpo a
# corpo. Senza armi Combattimento in cintura: mani nude (BARE_HANDS).
#
# Dopo il colpo: sotto FLEE_HEALTH_RATIO deve scappare (lo decide chi usa il servizio), a 0 muore. Abitante: causa
# "ucciso in combattimento" (villager_death_emitter). Nemico: corpo a terra e, accanto, un mucchio con arma, frecce e
# bottino (kill_enemy). A fine scontro (end_fight) l'abitante prende la ferita da battaglia se ha preso almeno
# BATTLE_WOUND_MIN_DAMAGE in tutto lo scontro o se è finito sotto la soglia di malattia (a letto).

const HANDLING_CURVE_K: float = 10.0
const DEFENSE_CURVE_K: float = 20.0
const ARMOR_CURVE_K: float = 20.0
const HIT_CHANCE_MIN: float = 0.05
const HIT_CHANCE_MAX: float = 0.95
const HEALTH_FACTOR_MIN: float = 0.6
const DAMAGE_ROLL_MIN: float = 0.5
const DAMAGE_ROLL_MAX: float = 1.5
# Chiave della skill Militare in skill_action_effects.tres (bonus 0.5: da ×1 a ×1,5). Per i nemici, che non sono
# individui, lo stesso bonus è SKILL_BONUS_FALLBACK.
const SKILL_EFFECT_KEY := "combat_strike"
const SKILL_BONUS_FALLBACK: float = 0.5
# Mani nude: non sono un oggetto, quindi i loro valori di guerra stanno qui.
const BARE_HANDS := {"name": "", "handling": 4, "attack": 150, "defense": 1, "ranged_defense": 0}
# Sotto questa frazione della salute massima chi combatte deve scappare.
const FLEE_HEALTH_RATIO: float = 0.4
# Feriti più lenti (vale per tutti): sotto SLOW_HEALTH_RATIO ×SLOW_SPEED_FACTOR, sotto CRAWL_HEALTH_RATIO
# ×CRAWL_SPEED_FACTOR. Pronto per il passo 2 (movimento).
const SLOW_HEALTH_RATIO: float = 0.4
const SLOW_SPEED_FACTOR: float = 0.6
const CRAWL_HEALTH_RATIO: float = 0.2
const CRAWL_SPEED_FACTOR: float = 0.3
const BATTLE_WOUND_ID := "battle_wound"
const BATTLE_WOUND_MIN_DAMAGE: float = 1000.0
const SICK_HEALTH_THRESHOLD_FALLBACK: float = 500.0
# Ritmo: uno scambio (e una freccia) ogni secondo reale a 1× = 1/16 di giorno. Per il passo 2.
const EXCHANGE_INTERVAL_DAYS: float = 1.0 / 16.0
# Id dei corpi dei nemici (record DEAD_BODY): negativi, lontani da quelli degli abitanti e dei visitatori disegnati.
const ENEMY_BODY_ID_BASE: int = -2000000

# Log del combattimento ([COMBAT], [INFERIORITÀ], [SENZA SCONTRO]): spenti il 2026-12-08 a razzia provata; true per riaccenderli.
const SHOW_COMBAT_LOGS: bool = false

# Morte di un abitante in combattimento: GameScene la collega a GameTimeService.kill_individual_now con la causa
# KILLED_IN_COMBAT (stesso schema di BandRaidService.kidnap_emitter). Riceve l'HumanIndividual.
static var villager_death_emitter: Callable


# --- Armi ---

# Valori di guerra di una risorsa come Dictionary (vedi BARE_HANDS), {} se non è un'arma Combattimento.
static func _weapon_values(resource_name: String) -> Dictionary:
	var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	if rules == null or not rules.tool_categories.has(TaskTypes.ToolCategory.COMBAT):
		return {}
	return {
		"name": resource_name, "handling": rules.combat_handling, "attack": rules.combat_attack,
		"defense": rules.combat_defense, "ranged_defense": rules.combat_ranged_defense,
		"ammo_category": rules.required_ammo_category, "range": rules.max_range,
	}


static func _aim(handling: float) -> float:
	return handling / (handling + HANDLING_CURVE_K) if handling > 0.0 else 0.0


# Scudo = oggetto Combattimento che non serve a colpire (né attacco né mira): la sua difesa si somma a quella dell'arma.
static func _is_shield(values: Dictionary) -> bool:
	return int(values.get("attack", 0)) <= 0 and int(values.get("handling", 0)) <= 0


# Arma da corpo a corpo: la migliore (mira × attacco) tra le armi Combattimento in cintura senza munizioni; mani nude se
# nessuna.
static func melee_weapon(combatant: Combatant) -> Dictionary:
	# Animale (2b.5): il suo morso.
	if combatant.is_animal():
		return combatant.natural_weapon()
	var best: Dictionary = BARE_HANDS
	var best_score := _aim(float(BARE_HANDS["handling"])) * float(BARE_HANDS["attack"])
	for resource_name in combatant.get_belt():
		var values := _weapon_values(resource_name)
		if values.is_empty() or int(values["ammo_category"]) >= 0 or _is_shield(values):
			continue
		var score := _aim(float(values["handling"])) * float(values["attack"])
		if score > best_score:
			best = values
			best_score = score
	return best


# Arma da lontano: la migliore tra quelle a munizioni con la munizione in cintura. Il danno ("attack") è della
# munizione, "ammo" il suo nome. {} se non può tirare.
static func ranged_weapon(combatant: Combatant) -> Dictionary:
	var best: Dictionary = {}
	var best_score := 0.0
	for resource_name in combatant.get_belt():
		var values := _weapon_values(resource_name)
		if values.is_empty() or int(values["ammo_category"]) < 0:
			continue
		var ammo_name := combatant.get_ammo_name(int(values["ammo_category"]))
		var ammo_rules := CaloricCalculator.get_caloric_source_rules(ammo_name) if ammo_name != "" else null
		if ammo_rules == null:
			continue
		values["attack"] = ammo_rules.combat_attack
		values["ammo"] = ammo_name
		var score := _aim(float(values["handling"])) * float(values["attack"])
		if score > best_score:
			best = values
			best_score = score
	return best


static func can_shoot(combatant: Combatant) -> bool:
	return not ranged_weapon(combatant).is_empty()


# Gittata dell'arma da lontano (2026-12-07, passo 2b.2: max_range dell'arco), 0 se non può tirare.
static func shoot_range(combatant: Combatant) -> float:
	return float(ranged_weapon(combatant).get("range", 0.0))


# Ha un'arma da corpo a corpo vera (non le mani nude).
static func has_melee_weapon(combatant: Combatant) -> bool:
	return String(melee_weapon(combatant).get("name", "")) != ""


# Difesa da vicino (`ranged` false) o da lontano (true): la migliore tra le armi in cintura (mani nude se nessuna) più la
# somma degli scudi.
static func defense(combatant: Combatant, ranged: bool) -> float:
	var key := "ranged_defense" if ranged else "defense"
	if combatant.is_animal():
		return float(combatant.natural_weapon().get(key, 0.0))
	var best_weapon := float(BARE_HANDS[key])
	var shields := 0.0
	for resource_name in combatant.get_belt():
		var values := _weapon_values(resource_name)
		if values.is_empty():
			continue
		if _is_shield(values):
			shields += float(values[key])
		else:
			best_weapon = maxf(best_weapon, float(values[key]))
	return best_weapon + shields


# Armatura (attutisce il danno). Oggi 0 per tutti: arriverà come campo sui vestiti (somma dei capi indossati).
static func armor(_combatant: Combatant) -> float:
	return 0.0


# --- Formule ---

static func _skill_factor(combatant: Combatant) -> float:
	if combatant.is_villager():
		return SkillEffectService.get_factor(SKILL_EFFECT_KEY, combatant.individual)
	return 1.0 + SKILL_BONUS_FALLBACK * combatant.get_skill_ratio(SKILL_EFFECT_KEY)


static func health_ratio(combatant: Combatant) -> float:
	return clampf(combatant.get_health() / combatant.get_max_health(), 0.0, 1.0)


static func _health_factor(combatant: Combatant) -> float:
	return HEALTH_FACTOR_MIN + (1.0 - HEALTH_FACTOR_MIN) * health_ratio(combatant)


# Soglia di riuscita di `attacker` con `weapon` contro `target`. `ranged`: difesa da lontano; `ignore_defense`: colpo
# alle spalle.
static func hit_chance(attacker: Combatant, weapon: Dictionary, target: Combatant, ranged: bool, ignore_defense: bool = false) -> float:
	var chance := _aim(float(weapon.get("handling", 0))) * _skill_factor(attacker) * _health_factor(attacker)
	if not ignore_defense:
		chance *= DEFENSE_CURVE_K / (DEFENSE_CURVE_K + defense(target, ranged))
	return clampf(chance, HIT_CHANCE_MIN, HIT_CHANCE_MAX)


static func roll_damage(weapon: Dictionary, target: Combatant) -> float:
	var damage := float(weapon.get("attack", 0)) * randf_range(DAMAGE_ROLL_MIN, DAMAGE_ROLL_MAX)
	return damage * ARMOR_CURVE_K / (ARMOR_CURVE_K + armor(target))


# --- I tre modi di colpire ---
# Ognuno ritorna {"hit": bool, "attacker": Combatant, "target": Combatant, "damage": float, "outcome": String}
# (outcome di apply_hit; "" se nessun colpo).

# Scambio conteso nel corpo a corpo tra `a` e `b`.
static func melee_exchange(a: Combatant, b: Combatant, world: World, now: float) -> Dictionary:
	var weapon_a := melee_weapon(a)
	var weapon_b := melee_weapon(b)
	var margin_a := hit_chance(a, weapon_a, b, false) - randf()
	var margin_b := hit_chance(b, weapon_b, a, false) - randf()
	if margin_a < 0.0 and margin_b < 0.0:
		_log("%s e %s si studiano: nessun colpo." % [a.describe(), b.describe()])
		return {"hit": false, "attacker": null, "target": null, "damage": 0.0, "outcome": ""}
	var a_wins := margin_a >= margin_b
	if margin_a >= 0.0 and margin_b >= 0.0:
		_log("%s e %s affondano insieme: %s para e colpisce." % [a.describe(), b.describe(), (a if a_wins else b).describe()])
	var attacker := a if a_wins else b
	var target := b if a_wins else a
	return _land(attacker, target, weapon_a if a_wins else weapon_b, world, now, "scambio")


# Colpo di fianco: `ranged` true = freccia (consuma una munizione; nessun tiro senza munizioni).
static func side_strike(attacker: Combatant, target: Combatant, ranged: bool, world: World, now: float) -> Dictionary:
	var weapon := ranged_weapon(attacker) if ranged else melee_weapon(attacker)
	if weapon.is_empty():
		return {"hit": false, "attacker": attacker, "target": target, "damage": 0.0, "outcome": ""}
	if ranged:
		attacker.consume_ammo(int(weapon["ammo_category"]))
	var chance := hit_chance(attacker, weapon, target, ranged)
	if randf() >= chance:
		_log("%s %s %s e manca (%.0f%%)." % [attacker.describe(), "tira a" if ranged else "attacca di fianco", target.describe(), chance * 100.0])
		return {"hit": false, "attacker": attacker, "target": target, "damage": 0.0, "outcome": ""}
	return _land(attacker, target, weapon, world, now, "freccia" if ranged else "di fianco")


# Colpo alle spalle a chi si volta per scappare: uno per avversario in tutto lo scontro (2026-12-07, passo 2b.1: da
# ciascuno, la prima volta); poi segnato.
static func back_strike(attacker: Combatant, target: Combatant, world: World, now: float) -> Dictionary:
	var record := target.get_record()
	if not record.get(Combatant.RECORD_BACK_STRIKES_FROM, null) is Dictionary:
		record[Combatant.RECORD_BACK_STRIKES_FROM] = {}
	var taken: Dictionary = record[Combatant.RECORD_BACK_STRIKES_FROM]
	if taken.has(attacker.key()):
		return {"hit": false, "attacker": attacker, "target": target, "damage": 0.0, "outcome": ""}
	taken[attacker.key()] = true
	var weapon := melee_weapon(attacker)
	var chance := hit_chance(attacker, weapon, target, false, true)
	if randf() >= chance:
		_log("%s colpisce alle spalle %s e manca (%.0f%%)." % [attacker.describe(), target.describe(), chance * 100.0])
		return {"hit": false, "attacker": attacker, "target": target, "damage": 0.0, "outcome": ""}
	return _land(attacker, target, weapon, world, now, "alle spalle")


# Colpo a chi scappa (2026-12-07, passo 2b.4 — inseguimento): chi lo raggiunge (o l'arciere che lo ha a gittata, `ranged`)
# colpisce a ogni giro, senza la difesa di chi è girato; a differenza del colpo alle spalle non c'è il limite di uno.
static func chase_strike(attacker: Combatant, target: Combatant, ranged: bool, world: World, now: float) -> Dictionary:
	var weapon := ranged_weapon(attacker) if ranged else melee_weapon(attacker)
	if weapon.is_empty():
		return {"hit": false, "attacker": attacker, "target": target, "damage": 0.0, "outcome": ""}
	if ranged:
		attacker.consume_ammo(int(weapon["ammo_category"]))
	var chance := hit_chance(attacker, weapon, target, ranged, true)
	if randf() >= chance:
		_log("%s %s %s che scappa e manca (%.0f%%)." % [attacker.describe(), "tira a" if ranged else "insegue", target.describe(),
			chance * 100.0])
		return {"hit": false, "attacker": attacker, "target": target, "damage": 0.0, "outcome": ""}
	return _land(attacker, target, weapon, world, now, "freccia a chi scappa" if ranged else "inseguimento")


static func _land(attacker: Combatant, target: Combatant, weapon: Dictionary, world: World, now: float, how: String) -> Dictionary:
	var damage := roll_damage(weapon, target)
	var health_before := target.get_health()
	var outcome := apply_hit(target, damage, world, now)
	_log("%s colpisce %s (%s, %s): danno %.0f, salute %.0f -> %.0f, %s." % [attacker.describe(), target.describe(), how,
		String(weapon.get("name", "")) if String(weapon.get("name", "")) != "" else "mani nude", damage, health_before,
		maxf(health_before - damage, 0.0), outcome])
	return {"hit": true, "attacker": attacker, "target": target, "damage": damage, "outcome": outcome}


# --- Conseguenze ---

const OUTCOME_STANDING := "in piedi"
const OUTCOME_MUST_FLEE := "deve scappare"
const OUTCOME_DEAD := "morto"


# Toglie `damage` dalla salute di `target`, lo somma al registro dello scontro e risolve la morte. Ritorna l'esito.
static func apply_hit(target: Combatant, damage: float, world: World, now: float) -> String:
	var record := target.get_record()
	record[Combatant.RECORD_DAMAGE] = float(record.get(Combatant.RECORD_DAMAGE, 0.0)) + damage
	target.set_health(target.get_health() - damage)
	if target.get_health() <= 0.0:
		if target.is_villager():
			kill_villager(target)
		elif target.is_animal():
			kill_animal(target)
		else:
			kill_enemy(target, world, now)
		return OUTCOME_DEAD
	return OUTCOME_MUST_FLEE if must_flee(target) else OUTCOME_STANDING


static func must_flee(combatant: Combatant) -> bool:
	return health_ratio(combatant) < FLEE_HEALTH_RATIO


# Velocità di chi è ferito, come moltiplicatore della sua velocità normale.
static func speed_factor(combatant: Combatant) -> float:
	return speed_factor_for_ratio(health_ratio(combatant))


# Rallentamento delle ferite per un abitante (2026-12-07, passo 2b.4: vale anche per i nostri, in ogni movimento —
# HumanIndividualMovementService), dalla sua salute.
static func villager_speed_factor(individual: HumanIndividual) -> float:
	return speed_factor_for_ratio(clampf(individual.current_health / maxf(individual.max_health, 1.0), 0.0, 1.0))


static func speed_factor_for_ratio(ratio: float) -> float:
	if ratio < CRAWL_HEALTH_RATIO:
		return CRAWL_SPEED_FACTOR
	if ratio < SLOW_HEALTH_RATIO:
		return SLOW_SPEED_FACTOR
	return 1.0


static func kill_villager(combatant: Combatant) -> void:
	combatant.clear_record()
	_log("%s muore in combattimento." % combatant.describe())
	if villager_death_emitter.is_valid():
		villager_death_emitter.call(combatant.individual)


# Animale ucciso (2b.5): carcassa e via dagli animali, come le altre morti dei domestici.
static func kill_animal(combatant: Combatant) -> void:
	combatant.clear_record()
	_log("%s muore in combattimento." % combatant.describe())
	DomesticAnimalLifeService.kill(combatant.game_data, combatant.animal, "ucciso in combattimento")


# Nemico ucciso: corpo a terra (record DEAD_BODY come quello degli abitanti, senza villaggio), accanto un mucchio con la
# sua arma, le frecce rimaste e il bottino che portava; tolto dal gruppo. Per una banda conta come caduto
# (BandBreachService.register_loss: pazienza e fuga). Il rapito che teneva torna libero.
static func kill_enemy(combatant: Combatant, world: World, now: float) -> void:
	var party := combatant.party
	var member := combatant.member
	var game_data := combatant.game_data
	var index := party.members.find(member)
	if index == -1:
		return
	var position: Vector2 = member.get("pos", party.position)
	var entries: Dictionary = {}
	var weapon := String(member.get("weapon", ""))
	if weapon != "":
		entries[weapon] = {"quantity": 1, "decay_fraction": 0.0}
	var ammo_name := String(member.get(Combatant.MEMBER_AMMO_NAME_KEY, ""))
	var ammo_uses := int(member.get(Combatant.MEMBER_AMMO_USES_KEY, 0))
	if ammo_name != "" and ammo_uses > 0:
		var ammo_entry: Dictionary = {}
		if ammo_uses >= ToolInstance.get_max_uses(ammo_name):
			ammo_entry = {"quantity": 1, "decay_fraction": 0.0}
		else:
			ToolInstance.add_instance_to_entry(ammo_entry, ToolInstance.create(ammo_uses))
			ammo_entry["decay_fraction"] = 0.0
		entries[ammo_name] = ammo_entry
	var loot: Dictionary = member.get("loot", {})
	for resource_name in loot:
		var quantity := int(loot[resource_name])
		if quantity > 0:
			entries[resource_name] = {"quantity": quantity, "decay_fraction": 0.0}
	# Valore del bottino caduto (2026-12-13, attacco del capo): per la parte che la banda si porta via (fiducia).
	BandRaidService.note_loot_dropped(party, loot)
	if not entries.is_empty():
		GroundPileService.drop_entries(game_data, party.macro_coords, position, entries, world)
	game_data.expired_objects.append(_enemy_body_record(party, member, index, position, game_data))
	# Il rapito che teneva torna libero (stato "rapito", BandRaidService.release_captive).
	if member.has("captive"):
		BandRaidService.release_captive(party, member, GameSettings.active_human_individuals)
	var size_before := party.members.size()
	party.members.remove_at(index)
	_log("%s muore in combattimento: corpo e mucchio a terra (%s)." % ["razziatore %d della banda #%d" % [int(member.get("uid", -1)), party.id], str(entries.keys())])
	if party.party_type == VisitorTypes.PartyType.BAND:
		BandBreachService.register_loss(party, now, size_before)


static func _enemy_body_record(party: VisitorParty, member: Dictionary, index: int, position: Vector2, game_data: GameData) -> Dictionary:
	return {
		"object_type": ExpiredObjectTypes.ExpiredObjectType.DEAD_BODY,
		"individual_id": ENEMY_BODY_ID_BASE - party.id * 100 - party.band_losses,
		"position": position,
		"home_macro_coords": party.macro_coords,
		"appeared_at_year": game_data.year,
		"appeared_at_day": game_data.current_day,
		"type_specific_data": {
			"name": GameContext.tr_text("combat_enemy_body_name"),
			"village_id": -1,
			"enemy": true,
			"sex": int(member.get("sex", HumanTypes.Sex.MALE)),
			"age_at_death": int(member.get("age", 20)),
			"cause": DeathTypes.DeathCause.KILLED_IN_COMBAT,
			"hair_color": int(member.get("hair_color", 0)),
			"clothing_color": int(member.get("clothing_color", 0)),
			"body_color": VisitorPartyView.band_body_color(party.id, index).to_html(),
			"skin_color": int(member.get("skin_color", 0)),
			"mother_id": -1,
			"father_id": -1,
			"partner_id": -1,
			"skill_leadership": 0.0,
		},
	}


# Fine scontro per `combatant` (vivo): l'abitante prende la ferita da battaglia se ha preso almeno
# BATTLE_WOUND_MIN_DAMAGE in tutto lo scontro o se è sotto la soglia di malattia (a letto). Poi il registro si azzera.
# true se ha preso la ferita (per il resoconto: "feriti").
static func end_fight(combatant: Combatant) -> bool:
	var wounded := false
	if combatant.is_villager() and combatant.get_health() > 0.0:
		var damage := float(combatant.get_record().get(Combatant.RECORD_DAMAGE, 0.0))
		if damage >= BATTLE_WOUND_MIN_DAMAGE or combatant.get_health() < _sick_threshold(combatant.individual):
			if HealthConditionService.add_condition(combatant.individual, BATTLE_WOUND_ID, combatant.game_data):
				wounded = true
				_log("%s: ferita da battaglia (danno preso nello scontro %.0f, salute %.0f)." % [combatant.describe(), damage,
					combatant.get_health()])
	combatant.clear_record()
	return wounded


static func _sick_threshold(individual: HumanIndividual) -> float:
	if individual.folk_ref != null and individual.folk_ref.human_rules_ref != null:
		return individual.folk_ref.human_rules_ref.sick_health_threshold
	return SICK_HEALTH_THRESHOLD_FALLBACK


static func _log(text: String) -> void:
	if DebugLogging.ENABLED and SHOW_COMBAT_LOGS:
		print("[COMBAT] " + text)
