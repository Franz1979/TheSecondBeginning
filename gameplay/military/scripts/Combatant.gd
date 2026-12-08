class_name Combatant
extends RefCounted

# Un combattente (2026-12-07, richiesta utente — scontro, passo 1: regole del colpo). Unico punto in cui CombatService
# legge chi combatte, qualunque cosa sia: un abitante (HumanIndividual) o un nemico (membro di un VisitorParty, oggi un
# uomo della banda). Il servizio di combattimento non sa niente di bande o razzie: vede solo salute, cintura, skill
# Militare, munizioni e il registro dello scontro in corso. Nuovi tipi di combattente si aggiungono qui.
#
# Registro dello scontro (danno preso in tutto lo scontro, colpo alle spalle già subito): per l'abitante in
# GameData.combat_records["h<id>"], per il nemico nel suo membro ("combat"); entrambi salvati. Si azzera a fine scontro
# (CombatService.end_fight).

# ANIMAL (2026-12-07, passo 2b.5): un animale domestico (oggi il cane) che combatte coi suoi valori di guerra
# (DomesticAnimalRules.combat_*: il morso come arma, natural_weapon); salute = health_ratio × combat_max_health; registro in
# GameData.combat_records["a<id>"].
enum Kind { VILLAGER, ENEMY, ANIMAL }

const RECORD_DAMAGE := "damage"
# Colpi alle spalle già presi in questo scontro: chiave di chi ha colpito (key()) -> true. Uno per avversario (2b.1).
const RECORD_BACK_STRIKES_FROM := "back_strikes_from"
# Chiave del registro nel membro del nemico.
const MEMBER_RECORD_KEY := "combat"
# Munizioni del nemico (usi rimasti del suo mazzo di frecce), nel membro; vedi VisitorService.build_band_members.
const MEMBER_AMMO_USES_KEY := "ammo_uses"
const MEMBER_AMMO_NAME_KEY := "ammo"

var kind: Kind = Kind.VILLAGER
var individual: HumanIndividual = null
var party: VisitorParty = null
# Riferimento al Dictionary del membro (non l'indice: cambia quando un compagno muore e viene tolto).
var member: Dictionary = {}
var animal: DomesticAnimal = null
var game_data: GameData = null


static func of_villager(p_individual: HumanIndividual, p_game_data: GameData) -> Combatant:
	var combatant := Combatant.new()
	combatant.kind = Kind.VILLAGER
	combatant.individual = p_individual
	combatant.game_data = p_game_data
	return combatant


static func of_enemy(p_party: VisitorParty, p_member: Dictionary, p_game_data: GameData) -> Combatant:
	var combatant := Combatant.new()
	combatant.kind = Kind.ENEMY
	combatant.party = p_party
	combatant.member = p_member
	combatant.game_data = p_game_data
	return combatant


static func of_animal(p_animal: DomesticAnimal, p_game_data: GameData) -> Combatant:
	var combatant := Combatant.new()
	combatant.kind = Kind.ANIMAL
	combatant.animal = p_animal
	combatant.game_data = p_game_data
	return combatant


func is_villager() -> bool:
	return kind == Kind.VILLAGER


func is_animal() -> bool:
	return kind == Kind.ANIMAL


func get_health() -> float:
	if is_animal():
		return animal.health_ratio * get_max_health()
	return individual.current_health if is_villager() else float(member.get("health", 0.0))


func set_health(value: float) -> void:
	if is_animal():
		DomesticAnimalLifeService.set_health_ratio(animal, maxf(value, 0.0) / get_max_health())
	elif is_villager():
		individual.current_health = maxf(value, 0.0)
	else:
		member["health"] = maxf(value, 0.0)


func get_max_health() -> float:
	if is_animal():
		var rules := DomesticAnimalCalculator.get_rules(animal.species)
		return maxf(rules.combat_max_health if rules != null else 0.0, 1.0)
	if is_villager():
		return maxf(individual.max_health, 1.0)
	return maxf(VisitorService.enemy_max_health(), 1.0)


func get_position() -> Vector2:
	if is_animal():
		return animal.position
	return individual.position if is_villager() else member.get("pos", party.position)


func get_macro_coords() -> Vector2i:
	if is_animal():
		return animal.macro_coords
	return individual.home_macro_coords if is_villager() else party.macro_coords


# Arma naturale dell'animale (il morso) come i valori di guerra di un'arma (CombatService._weapon_values); {} per gli altri.
func natural_weapon() -> Dictionary:
	if not is_animal():
		return {}
	var rules := DomesticAnimalCalculator.get_rules(animal.species)
	if rules == null:
		return {}
	return {"name": "morso", "handling": rules.combat_handling, "attack": rules.combat_attack, "defense": rules.combat_defense,
		"ranged_defense": rules.combat_ranged_defense, "ammo_category": -1, "range": 0.0}


# Nomi delle risorse che ha addosso e che possono servire a combattere: la cintura dell'abitante, l'arma del nemico.
func get_belt() -> Array[String]:
	var names: Array[String] = []
	if is_animal():
		return names
	if is_villager():
		for slot in range(individual.get_tool_slot_count()):
			var tool_name := individual.get_equipped_tool(slot)
			if tool_name != "":
				names.append(tool_name)
	else:
		var weapon := String(member.get("weapon", ""))
		if weapon != "":
			names.append(weapon)
	return names


# Skill Militare da 0 a 1. Il nemico oggi non ne ha (0): il campo "skill_military" nel membro è pronto per quando ce l'avrà.
func get_skill_ratio(skill_effect_key: String) -> float:
	if is_animal():
		return 0.0
	if is_villager():
		return SkillEffectService.get_skill_ratio(skill_effect_key, individual)
	return clampf(float(member.get("skill_military", 0.0)) / HumanIndividual.SKILL_MAX, 0.0, 1.0)


# Munizione disponibile per un'arma che ne richiede della categoria `ammo_category`: nome della risorsa, "" se nessuna.
func get_ammo_name(ammo_category: int) -> String:
	if is_animal():
		return ""
	if is_villager():
		var slot := ToolGateService.find_ammo_slot(individual, ammo_category)
		return individual.get_equipped_tool(slot) if slot != -1 else ""
	if int(member.get(MEMBER_AMMO_USES_KEY, 0)) <= 0:
		return ""
	return String(member.get(MEMBER_AMMO_NAME_KEY, ""))


# Consuma un uso della munizione della categoria `ammo_category` (un tiro). Per l'abitante come nella caccia: a zero usi
# il mazzo sparisce dalla cintura.
func consume_ammo(ammo_category: int) -> void:
	if is_animal():
		return
	if is_villager():
		var slot := ToolGateService.find_ammo_slot(individual, ammo_category)
		if slot != -1:
			individual.consume_equipped_tool_use(slot, game_data)
		return
	member[MEMBER_AMMO_USES_KEY] = maxi(int(member.get(MEMBER_AMMO_USES_KEY, 0)) - 1, 0)


func get_record() -> Dictionary:
	if is_villager() or is_animal():
		var record_key := key()
		if not game_data.combat_records.has(record_key):
			game_data.combat_records[record_key] = {}
		return game_data.combat_records[record_key]
	if not member.has(MEMBER_RECORD_KEY):
		member[MEMBER_RECORD_KEY] = {}
	return member[MEMBER_RECORD_KEY]


func clear_record() -> void:
	if is_villager() or is_animal():
		game_data.combat_records.erase(key())
	else:
		member.erase(MEMBER_RECORD_KEY)


# Chiave stabile del combattente (registro dei colpi alle spalle): "h<id>" l'abitante, "p<banda>u<uid>" il nemico.
func key() -> String:
	if is_animal():
		return "a%d" % animal.id
	if is_villager():
		return "h%d" % individual.id
	return "p%du%d" % [party.id, int(member.get("uid", -1))]


# Per i log.
func describe() -> String:
	if is_animal():
		return "%s #%d" % [animal.species, animal.id]
	if is_villager():
		return "#%d %s" % [individual.id, individual.name]
	return "razziatore %d della banda #%d" % [int(member.get("uid", -1)), party.id]
