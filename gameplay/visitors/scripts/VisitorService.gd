class_name VisitorService
extends RefCounted

# Gruppi di visitatori (2026-09-27, richiesta utente — infrastruttura dei visitatori). Stateless, funzioni
# statiche, stesso pattern degli altri *Service. Il dato vive in VisitorParty (GameData.visitor_parties);
# GameScene fa avanzare i gruppi ogni frame con advance(), li disegna (VisitorPartyView) e ne applica gli
# esiti (accoglienza con materialize_members, rifiuto con dismiss).
#
# Ciclo di un gruppo:
#   ARRIVING           entra da una microcella di bordo non d'acqua (find_border_point) e cammina in linea
#                      retta verso il centro del villaggio (find_village_center); a ARRIVAL_RADIUS si ferma.
#   AWAITING_DECISION  fermo: attende l'esito (oggi: comandi di debug).
#   LEAVING            dopo il rifiuto cammina verso il bordo più vicino e, arrivato, sparisce.
#   STAYING            (2026-11-29, i mercanti) al posto di AWAITING_DECISION: fermo alla destinazione (lo Spiazzo delle
#                      feste) senza decisione; MerchantVisitService lo rimette in cammino (dismiss) a fine permanenza.
# Nessun contatto con i servizi del villaggio: niente stamina, cibo, terreno, statistiche o selezione.

# Velocità in microcelle per giorno di gioco: la stessa di HumanIndividual.move_speed (default), così il
# gruppo cammina al passo dei pipottini.
const MOVE_SPEED: float = 10.0
# Distanza dal centro del villaggio a cui il gruppo si ferma (microcelle): non finisce sopra l'edificio.
const ARRIVAL_RADIUS: float = 3.0
# Scarto tra i membri nella formazione (microcelle): di lato tra i due di una fila, all'indietro tra le file.
const FORMATION_SIDE_SPACING: float = 0.5
const FORMATION_ROW_SPACING: float = 0.55
const FORMATION_ROW_SIZE: int = 2
# Carovana dei mercanti (2026-11-29, _caravan_offset): tutti col travois. I mercanti in testa affiancati, gli schiavi dietro
# a file di FORMATION_ROW_SIZE, larghe come quella dei mercanti; ogni fila a CARAVAN_TRAVOIS_GAP dalla precedente (lo
# spazio di un travois).
const CARAVAN_SIDE_SPACING: float = 0.8
const CARAVAN_TRAVOIS_GAP: float = 0.9
# Sosta dei mercanti (2026-11-29, prova dell'utente: con ARRIVAL_RADIUS dall'angolo restavano fuori dallo spiazzo): la meta
# è il centro del rettangolo dell'edificio (BuildingFootprint.center_micro, il fuoco dello Spiazzo 2x2) e la testa della
# carovana si ferma a questa distanza: 0,75 (richiesta utente, prima 1,3 sul bordo) = i mercanti dentro lo spiazzo tra i
# tronchi (a ~0,56) e il bordo (a 1), travois sul bordo, schiavi appena fuori. Lo spiazzo è calpestabile.
const MERCHANT_ARRIVAL_RADIUS: float = 0.75
# Banda (2026-12-01, richiesta utente — filone militare, passo 1a; fermata cambiata il 2026-12-03, vedi sotto): prima si fermava appena
# il villaggio la vede ADESSO (microcella della testa nel raggio di vista attuale, is_visible_now), in gruppo compatto; comunque mai più
# vicina di questa distanza dal centro (microcelle), anche se nessuno l'ha vista.
const BAND_MIN_DISTANCE: float = 6.0
# Fermata dal bordo del villaggio (2026-12-03, richiesta utente — al posto di "appena il villaggio la vede": un cacciatore
# lontano la fermava in mezzo al bosco): la banda si ferma quando l'edificio più vicino (band_edge_distance) è a questa
# distanza (microcelle), secondo l'atteggiamento (BandVisitService.attitude_tier): curiosi vicini a guardare, diffidenti a distanza,
# ostili né vicini né lontani ma raccolti (BAND_ARC_HOSTILE_*). BAND_MIN_DISTANCE dal centro resta il limite.
const BAND_EDGE_DISTANCE_BY_ATTITUDE := {
	VisitorTypes.BandAttitude.CURIOUS: 4.0,
	VisitorTypes.BandAttitude.WARY: 8.0,
	VisitorTypes.BandAttitude.HOSTILE: 6.0,
}
const BAND_EDGE_DISTANCE_DEFAULT: float = 8.0
# Distanza dal bordo del punto d'ingresso/uscita (centro della microcella di bordo).
const BORDER_INSET: float = 0.5
# Regole per tipo di gruppo (VisitorPartyRules): {PARTY_RULES_DIR}{tipo}_party.tres.
const PARTY_RULES_DIR := "res://gameplay/visitors/data/"
# Tolleranza sul floor(capacità / spazio per unità) della dote, come FoodSelectionService.UNIT_FIT_EPSILON.
const DOWRY_UNIT_FIT_EPSILON: float = 0.000001

static var _party_rules_cache: Dictionary = {}


# Regole del tipo di gruppo, caricate per convenzione dal nome dell'enum (es. MIGRANTS -> migrants_party.tres).
# null se il tipo non ha un .tres (nessuna dote). Una sola lettura per tipo per sessione.
static func get_party_rules(party_type: VisitorTypes.PartyType) -> VisitorPartyRules:
	if _party_rules_cache.has(party_type):
		return _party_rules_cache[party_type]
	var path := PARTY_RULES_DIR + String(VisitorTypes.PartyType.keys()[party_type]).to_lower() + "_party.tres"
	var rules: VisitorPartyRules = load(path) as VisitorPartyRules if ResourceLoader.exists(path) else null
	_party_rules_cache[party_type] = rules
	return rules


# Dote del membro `member_index` accolto come `individual` (capacità di trasporto già calcolata): {"resource_name",
# "quantity"}, quantity 0 se il tipo di gruppo non ha dote o il ruolo del membro non la porta. Quantità = unità
# intere che stanno in dowry_carry_fill_ratio x max_carry_capacity.
static func get_member_dowry(party: VisitorParty, member_index: int, individual: HumanIndividual) -> Dictionary:
	var none := {"resource_name": "", "quantity": 0}
	var rules := get_party_rules(party.party_type)
	if rules == null or rules.dowry_resource_name == "" or member_index < 0 or member_index >= party.members.size():
		return none
	if not rules.dowry_member_roles.has(int(party.members[member_index].get("role", -1))):
		return none
	var resource_rules := CaloricCalculator.get_caloric_source_rules(rules.dowry_resource_name)
	if resource_rules == null or resource_rules.space_per_unit <= 0.0:
		return none
	var space: float = individual.max_carry_capacity * rules.dowry_carry_fill_ratio
	var quantity: int = int(floor(space / resource_rules.space_per_unit + DOWRY_UNIT_FIT_EPSILON))
	return {"resource_name": rules.dowry_resource_name, "quantity": maxi(quantity, 0)}


# Edificio centro del villaggio: quello del primo villaggio del popolo che ne ha uno (Village.center_building_id, dal
# 2026-10-26 — col cerchio del consiglio un candidato completo non è per forza il centro), completo e non demolito. null
# se non esiste.
static func find_village_center(world: World) -> Building:
	var folk: Folk = GameSettings.active_human_folk
	if world == null or folk == null:
		return null
	for village in folk.villages:
		var center := VillageService.find_center_building(world, village)
		if center != null:
			return center
	return null


# Edificio completo e non demolito di tipo `type_name` (2026-11-29, mercante — lo Spiazzo delle feste): quello nella
# macrocella di `near` se c'è (di solito il centro del villaggio), altrimenti il primo trovato. null se non esiste.
static func find_complete_building(world: World, type_name: String, near: Building = null) -> Building:
	if world == null or type_name == "":
		return null
	var found: Building = null
	for building in world.buildings:
		if building.building_type_name != type_name or not building.is_complete or building.is_demolished:
			continue
		if near == null or (building.macro_x == near.macro_x and building.macro_y == near.macro_y):
			return building
		if found == null:
			found = building
	return found


# Punto di destinazione del centro del villaggio: il centro della sua microcella.
static func get_building_point(building: Building) -> Vector2:
	return Vector2(float(building.micro_x) + 0.5, float(building.micro_y) + 0.5)


# Microcella di bordo della macrocella `macro_coords` più vicina a `from_point`, non d'acqua. I quattro lati
# sono provati dal più vicino; su ciascun lato si parte dalla microcella allineata a `from_point` e ci si
# allarga alternando i due versi. Ritorna il centro della microcella scelta, o null se tutta la cornice è
# acqua (o la cella non esiste).
#
# Pathfinding (2026-09-27, step 5): con `reach_from` (microcella del villaggio da cui il punto deve essere raggiungibile)
# e la griglia della cella disponibile, il punto deve anche essere su una microcella LIBERA e RAGGIUNGIBILE
# (PathfindingService.is_blocked / is_reachable). Se nessun punto del bordo lo è, si ripiega sulla scelta di sempre
# (solo non acqua) con un log [VISITOR].
#
# Con `random_start` (2026-10-31, richiesta utente — lupi in visita, che non hanno una strada da cui arrivare) i lati
# sono provati in ordine casuale e su ciascuno si parte da una microcella a caso: `from_point` è ignorato.
static func find_border_point(world: World, macro_coords: Vector2i, from_point: Vector2, reach_from: Variant = null,
		random_start: bool = false) -> Variant:
	if world == null:
		return null
	var cell: MacroCellData = world.get_cell_at(macro_coords.x, macro_coords.y)
	if cell == null:
		return null
	var water: Variant = RiverMicrocellService.get_water_microcells(world, cell)
	if water == null:
		return null
	var live_cell := PathfindingService.get_live_cell(macro_coords)
	if reach_from != null and live_cell != null and live_cell.path_grid != null:
		var from_cell: Vector2i = reach_from
		var strict: Variant = _scan_border(from_point, func(microcell: Vector2i) -> bool:
			return not (water as Dictionary).has(microcell) and not PathfindingService.is_blocked(live_cell, microcell) 				and PathfindingService.is_reachable(live_cell, from_cell, microcell)
		, random_start)
		if strict != null:
			return strict
		# Villaggio chiuso (2026-12-05): un punto libero fuori da ogni sacca, da cui si arriva almeno davanti all'ostacolo
		# (prima: il primo punto non d'acqua, anche sopra un ostacolo).
		var free: Variant = _scan_border(from_point, func(microcell: Vector2i) -> bool:
			return not (water as Dictionary).has(microcell) and not PathfindingService.is_blocked(live_cell, microcell) \
				and PathfindingService.is_approachable(live_cell, microcell)
		, random_start)
		if DebugLogging.ENABLED:
			print("[VISITOR] Nessun punto del bordo di %s libero e raggiungibile da %s: si entra da %s." % [
				macro_coords, from_cell, str(free) if free != null else "il primo punto non d'acqua"
			])
		if free != null:
			return free
	return _scan_border(from_point, func(microcell: Vector2i) -> bool: return not (water as Dictionary).has(microcell),
		random_start)


# Scansione della cornice (vedi find_border_point): primo punto per cui `accept` (Callable(Vector2i) -> bool) è vero,
# lati dal più vicino a `from_point`, su ciascun lato a partire dalla microcella allineata (con `random_start` lati in
# ordine casuale e partenza a caso su ciascuno). Centro della microcella o null.
static func _scan_border(from_point: Vector2, accept: Callable, random_start: bool = false) -> Variant:
	var width := World.WIDTH
	var height := World.HEIGHT
	# [distanza dal lato, lato] — 0 ovest, 1 est, 2 nord, 3 sud.
	var sides: Array = [
		[from_point.x, 0], [float(width) - from_point.x, 1], [from_point.y, 2], [float(height) - from_point.y, 3],
	]
	if random_start:
		sides.shuffle()
	else:
		sides.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for side_entry in sides:
		var side: int = side_entry[1]
		var vertical_side := side <= 1
		var length := height if vertical_side else width
		var aligned: int = randi_range(0, length - 1) if random_start 			else clampi(int(from_point.y if vertical_side else from_point.x), 0, length - 1)
		for step in range(length * 2):
			var delta: int = (step + 1) / 2 * (1 if step % 2 == 1 else -1)
			var along: int = aligned + delta
			if along < 0 or along >= length:
				continue
			var microcell: Vector2i
			match side:
				0: microcell = Vector2i(0, along)
				1: microcell = Vector2i(width - 1, along)
				2: microcell = Vector2i(along, 0)
				_: microcell = Vector2i(along, height - 1)
			if accept.call(microcell):
				return Vector2(microcell) + Vector2(BORDER_INSET, BORDER_INSET)
	return null


# Nuovo gruppo di tipo `party_type` con i membri `members` (vedi VisitorParty.members; es. build_family_members),
# che entra dal bordo della macrocella di `center_building` più vicino all'edificio e ci cammina. `center_building` è la
# destinazione: il centro del villaggio per i migranti, lo Spiazzo delle feste per i mercanti (2026-11-29).
# Aggiunto a game_data.visitor_parties. null (nessuna aggiunta) se non c'è un punto d'ingresso valido o i membri
# sono vuoti. Il posto di ciascuno nella formazione è assegnato qui (carovana per i mercanti, _caravan_offset).
static func spawn_party(
	game_data: GameData, world: World, center_building: Building, party_type: VisitorTypes.PartyType, members: Array[Dictionary]
) -> VisitorParty:
	if members.is_empty():
		return null
	var macro_coords := Vector2i(center_building.macro_x, center_building.macro_y)
	var center_point := BuildingFootprint.center_micro(center_building) if party_type == VisitorTypes.PartyType.MERCHANTS \
		else get_building_point(center_building)
	# Ingresso raggiungibile dal centro del villaggio (2026-09-27, pathfinding step 5). La banda (2026-12-01, richiesta
	# utente) entra da un lato a caso, come i lupi in visita, invece che dal lato più vicino al centro: arriva da più
	# lontano e si fa avvistare per strada.
	var entry: Variant = find_border_point(world, macro_coords, center_point, Vector2i(center_building.micro_x, center_building.micro_y),
		party_type == VisitorTypes.PartyType.BAND)
	if entry == null:
		return null
	var party := VisitorParty.new()
	party.id = game_data.allocate_visitor_party_id()
	party.party_type = party_type
	party.phase = VisitorTypes.Phase.ARRIVING
	party.macro_coords = macro_coords
	party.entry_point = entry
	party.exit_point = entry
	party.position = entry
	party.target_point = center_point
	var heading: Vector2 = center_point - party.position
	party.facing_direction = heading.normalized() if heading.length() > 0.0 else Vector2.RIGHT
	party.members = members
	for i in range(party.members.size()):
		if party_type == VisitorTypes.PartyType.MERCHANTS:
			party.members[i]["offset"] = _caravan_offset(party.members, i)
		elif party_type == VisitorTypes.PartyType.BAND:
			party.members[i]["offset"] = _band_cloud_offset(party, i)
		else:
			party.members[i]["offset"] = _formation_offset(i, party.members.size())
	game_data.visitor_parties.append(party)
	return party


# Carovana (2026-11-29): i mercanti (ruolo MERCHANT) con l'età di ciascuno in `merchant_ages`, poi gli schiavi (SLAVE),
# ciascuno {"age": int, "sex": HumanTypes.Sex}. Tratti d'aspetto a caso, nessuna parentela. Il posto nella carovana lo
# assegna spawn_party.
static func build_caravan_members(merchant_ages: Array[int], slaves: Array[Dictionary]) -> Array[Dictionary]:
	var members: Array[Dictionary] = []
	for age in merchant_ages:
		var merchant := _build_adult_member(HumanTypes.Sex.MALE, age, -1)
		merchant["role"] = VisitorTypes.MemberRole.MERCHANT
		members.append(merchant)
	for slave in slaves:
		var member := _build_adult_member(slave.get("sex", HumanTypes.Sex.MALE), int(slave.get("age", 20)), -1)
		member["role"] = VisitorTypes.MemberRole.SLAVE
		members.append(member)
	return members


# Banda (2026-12-01, richiesta utente — filone militare, passo 1a): solo uomini, uno per voce di `band`
# ({"age": int, "weapon": String}), ruolo BAND_MEMBER, tratti d'aspetto a caso, nessuna parentela. Il posto nella
# formazione lo assegna spawn_party (la stessa dei migranti, compatta).
static func build_band_members(band: Array[Dictionary]) -> Array[Dictionary]:
	var members: Array[Dictionary] = []
	for entry in band:
		var member := _build_adult_member(HumanTypes.Sex.MALE, int(entry.get("age", 20)), -1)
		member["role"] = VisitorTypes.MemberRole.BAND_MEMBER
		member["weapon"] = String(entry.get("weapon", ""))
		member["health"] = enemy_max_health()
		# Identità fissa nella banda (2026-12-07, BandFightService): l'indice cambia quando qualcuno cade.
		member[BandFightService.MEMBER_UID] = members.size()
		give_enemy_ammo(member)
		members.append(member)
	return members


# Salute dei nemici (2026-12-06, richiesta utente — scontro, passo 1): la stessa scala degli abitanti (HumanRules,
# 0-5000). Un nemico è un uomo adulto nel pieno delle forze: salute massima di un maschio in fascia fertile, dalle
# regole umane del giocatore. Salute nel membro: "health" (float, salvata); a 0 il nemico è morto (passi successivi).
# Munizioni del nemico (2026-12-07 — CombatService): un'arma che ne richiede riceve un mazzo pieno della prima munizione
# che la copre ("ammo" nome, "ammo_uses" usi rimasti). Le frecce finiscono tirando; quelle rimaste cadono nel mucchio
# accanto al corpo.
static func give_enemy_ammo(member: Dictionary) -> void:
	var rules := CaloricCalculator.get_caloric_source_rules(String(member.get("weapon", "")))
	if rules == null or rules.required_ammo_category < 0 or String(member.get("ammo", "")) != "":
		return
	var covering := ToolGateService.get_tools_covering(rules.required_ammo_category)
	if covering.is_empty():
		return
	member["ammo"] = String(covering[0])
	member["ammo_uses"] = ToolInstance.get_max_uses(String(covering[0]))


const ENEMY_HUMAN_RULES_PATH := "res://human/data/human_rules/player_human_rules.tres"
const ENEMY_FALLBACK_MAX_HEALTH: float = 5000.0


static func enemy_max_health() -> float:
	var rules := load(ENEMY_HUMAN_RULES_PATH) as HumanRules
	if rules == null:
		return ENEMY_FALLBACK_MAX_HEALTH
	return HumanCalculator.get_max_health(rules, HumanTypes.AgeBand.FERTILE_ADULT, HumanTypes.Sex.MALE)


# Posto nella carovana (stesso riferimento di _formation_offset: x in avanti, y di lato): i mercanti affiancati nella
# fila di testa (forward 0), gli schiavi dietro a file di FORMATION_ROW_SIZE dalla distanza dei travois in poi.
static func _caravan_offset(members: Array[Dictionary], index: int) -> Vector2:
	var merchant_count := 0
	for member in members:
		if member.get("role", VisitorTypes.MemberRole.ADULT) == VisitorTypes.MemberRole.MERCHANT:
			merchant_count += 1
	if index < merchant_count:
		return Vector2(0.0, (float(index) - float(merchant_count - 1) / 2.0) * CARAVAN_SIDE_SPACING)
	var slave_index := index - merchant_count
	var slave_count := members.size() - merchant_count
	var row: int = slave_index / FORMATION_ROW_SIZE
	var col: int = slave_index % FORMATION_ROW_SIZE
	var row_count: int = mini(FORMATION_ROW_SIZE, slave_count - row * FORMATION_ROW_SIZE)
	var side := (float(col) - float(row_count - 1) / 2.0) * CARAVAN_SIDE_SPACING
	return Vector2(-CARAVAN_TRAVOIS_GAP * float(row + 1), side)


# Famiglia: padre (indice 0), madre (indice 1), poi i figli nell'ordine di `children`, ciascuno
# {"age": int, "sex": HumanTypes.Sex}. Tratti d'aspetto degli adulti a caso, dei figli ereditati (40/40/20,
# stesse probabilità di HumanIndividual.roll_inherited_*). Il posto nella formazione lo assegna spawn_party.
static func build_family_members(father_age: int, mother_age: int, children: Array[Dictionary]) -> Array[Dictionary]:
	var members: Array[Dictionary] = []
	members.append(_build_adult_member(HumanTypes.Sex.MALE, father_age, 1))
	members.append(_build_adult_member(HumanTypes.Sex.FEMALE, mother_age, 0))
	var father := members[0]
	var mother := members[1]
	for child in children:
		members.append({
			"sex": child.get("sex", HumanTypes.Sex.MALE),
			"age": int(child.get("age", 0)),
			"role": VisitorTypes.MemberRole.CHILD,
			"hair_color": _roll_inherited_trait(mother["hair_color"], father["hair_color"], HumanTypes.HairColor.values()),
			"skin_color": _roll_inherited_trait(mother["skin_color"], father["skin_color"], HumanTypes.SkinColor.values()),
			"clothing_color": _random_value(HumanTypes.ClothingColor.values()),
			"partner_index": -1,
			"mother_index": 1,
			"father_index": 0,
		})
	return members


static func _build_adult_member(sex: HumanTypes.Sex, age: int, partner_index: int) -> Dictionary:
	return {
		"sex": sex,
		"age": age,
		"role": VisitorTypes.MemberRole.ADULT,
		"hair_color": _random_value(HumanTypes.HairColor.values()),
		"skin_color": _random_value(HumanTypes.SkinColor.values()),
		"clothing_color": _random_value(HumanTypes.ClothingColor.values()),
		"partner_index": partner_index,
		"mother_index": -1,
		"father_index": -1,
	}


static func _random_value(pool: Array) -> int:
	return pool[randi() % pool.size()]


static func _roll_inherited_trait(mother_value: int, father_value: int, pool: Array) -> int:
	var roll := randf()
	if roll < HumanIndividual.HAIR_INHERITANCE_MOTHER_CHANCE:
		return mother_value
	if roll < HumanIndividual.HAIR_INHERITANCE_MOTHER_CHANCE + HumanIndividual.HAIR_INHERITANCE_FATHER_CHANCE:
		return father_value
	return _random_value(pool)


# Posto nella formazione (x in avanti, y di lato, nel riferimento della direzione di marcia): file da
# FORMATION_ROW_SIZE, la prima davanti, ogni fila centrata sul proprio numero di membri.
static func _formation_offset(index: int, count: int) -> Vector2:
	var row: int = index / FORMATION_ROW_SIZE
	var col: int = index % FORMATION_ROW_SIZE
	var row_count: int = mini(FORMATION_ROW_SIZE, count - row * FORMATION_ROW_SIZE)
	var rows: int = ceili(float(count) / float(FORMATION_ROW_SIZE))
	var side := (float(col) - float(row_count - 1) / 2.0) * FORMATION_SIDE_SPACING
	var forward := (float(rows - 1) / 2.0 - float(row)) * FORMATION_ROW_SPACING
	return Vector2(forward, side)


# Accampamento dei mercanti (2026-11-29, richiesta utente): fermi allo Spiazzo (STAYING) gli schiavi lasciano la fila e
# vanno a piedi in cerchio attorno al centro dello spiazzo (party.target_point), a CAMP_CIRCLE_RADIUS, rivolti verso il
# centro col travois verso l'esterno; i mercanti si affiancano dentro lo spiazzo. Ripartendo si rimettono in fila.
const CAMP_CIRCLE_RADIUS: float = 1.7


# Posizione del membro `index`: posizione del gruppo più il suo offset ruotato secondo la direzione di marcia (in cerchio
# per gli schiavi dell'accampamento, vedi CAMP_CIRCLE_RADIUS).
static func get_member_position(party: VisitorParty, index: int) -> Vector2:
	if _has_own_positions(party):
		_ensure_member_positions(party)
		return party.members[index]["pos"]
	var offset: Vector2 = party.members[index].get("offset", Vector2.ZERO)
	return party.position + offset.rotated(party.facing_direction.angle())


# Direzione in cui guarda il membro `index`: quella di marcia (della carovana, quella del suo passo).
static func get_member_facing(party: VisitorParty, index: int) -> Vector2:
	if _has_own_positions(party):
		_ensure_member_positions(party)
		return party.members[index]["face"]
	return party.facing_direction


# Posto del membro `index` nell'accampamento (2026-11-29): gli schiavi in cerchio attorno al centro dello spiazzo, i
# mercanti affiancati alla testa (il loro "offset" di carovana). Direzione: verso il centro per gli schiavi, quella
# d'arrivo per i mercanti.
static func get_member_camp_point(party: VisitorParty, index: int) -> Vector2:
	var camp_slot := _camp_slot(party, index)
	if camp_slot >= 0:
		return party.target_point - _camp_direction(party, camp_slot) * CAMP_CIRCLE_RADIUS
	var offset: Vector2 = party.members[index].get("offset", Vector2.ZERO)
	return party.position + Vector2(0.0, offset.y).rotated(party.facing_direction.angle())


static func _camp_facing(party: VisitorParty, index: int) -> Vector2:
	var camp_slot := _camp_slot(party, index)
	return _camp_direction(party, camp_slot) if camp_slot >= 0 else party.facing_direction


# --- Carovana in fila indiana (2026-11-29, richiesta utente) ---
# In marcia ognuno segue la scia della testa (party.trail) a CARAVAN_TRAVOIS_GAP dal precedente, così la fila piega
# lungo il percorso. Allo Spiazzo ognuno raggiunge il suo posto (get_member_camp_point) camminando a MOVE_SPEED attorno
# al centro (_step_around: niente passaggi sul fuoco). Ripartendo ognuno torna al suo posto in fila dietro alla testa e
# solo a fila ricomposta (party.queue_formed) la carovana si incammina. Posizioni salvate ("pos"/"face" dei membri).
const TRAIL_SAMPLE_DISTANCE: float = 0.1
const MEMBER_REACH_DISTANCE: float = 0.03


# Primo uso o salvataggio senza posizioni: in fila (in marcia) o già al posto (accampati).
static func _ensure_member_positions(party: VisitorParty) -> void:
	if party.members.is_empty() or party.members[0].has("pos"):
		return
	if party.party_type == VisitorTypes.PartyType.BAND:
		_place_band_members(party)
		return
	for i in range(party.members.size()):
		var spot: Array = _line_spot(party, i)
		if party.phase == VisitorTypes.Phase.STAYING:
			party.members[i]["pos"] = get_member_camp_point(party, i)
			party.members[i]["face"] = _camp_facing(party, i)
		else:
			party.members[i]["pos"] = spot[0]
			party.members[i]["face"] = spot[1]


# Posto in fila del membro `index`: [posizione, direzione], a index × CARAVAN_TRAVOIS_GAP dietro alla testa lungo la
# scia; oltre la scia si prosegue dritti all'indietro (all'ingresso: fuori dal bordo, entrano man mano).
static func _line_spot(party: VisitorParty, index: int) -> Array:
	var distance := float(index) * CARAVAN_TRAVOIS_GAP
	var point := party.position
	var direction := party.facing_direction.normalized() if party.facing_direction.length() > 0.0 else Vector2.RIGHT
	for k in range(party.trail.size() - 1, -1, -1):
		var previous: Vector2 = party.trail[k]
		var segment := point - previous
		var length := segment.length()
		if length <= 0.000001:
			continue
		direction = segment / length
		if length >= distance:
			return [point - direction * distance, direction]
		distance -= length
		point = previous
	return [point - direction * distance, direction]


static func _record_trail(party: VisitorParty) -> void:
	if party.trail.is_empty() or party.trail[party.trail.size() - 1].distance_to(party.position) >= TRAIL_SAMPLE_DISTANCE:
		party.trail.append(party.position)
	# Basta la scia che serve all'ultimo della fila (più un margine).
	var needed := float(party.members.size()) * CARAVAN_TRAVOIS_GAP + 1.0
	var max_points := ceili(needed / TRAIL_SAMPLE_DISTANCE) + 2
	while party.trail.size() > max_points:
		party.trail.remove_at(0)


static func _follow_trail(party: VisitorParty) -> void:
	for i in range(party.members.size()):
		var spot: Array = _line_spot(party, i)
		party.members[i]["pos"] = spot[0]
		party.members[i]["face"] = spot[1]


static func _walk_to_camp(party: VisitorParty, game_delta: float) -> void:
	for i in range(party.members.size()):
		_step_member(party, i, get_member_camp_point(party, i), _camp_facing(party, i),
			MOVE_SPEED * game_delta * _towing_speed(party, party.members[i]["pos"]))


# Ripartenza: la scia diventa una fila dritta dietro alla testa, opposta alla prima direzione di marcia; ognuno ci
# cammina e, quando sono tutti al loro posto, la testa parte.
static func _regroup_caravan(party: VisitorParty, game_delta: float) -> void:
	if party.trail.is_empty():
		var goal: Vector2 = party.path[0] if not party.path.is_empty() else party.target_point
		var heading := goal - party.position
		if heading.length() > 0.000001:
			party.facing_direction = heading.normalized()
		var length := float(party.members.size()) * CARAVAN_TRAVOIS_GAP + 1.0
		party.trail.append(party.position - party.facing_direction * length)
		party.trail.append(party.position)
	var all_in_line := true
	for i in range(party.members.size()):
		var spot: Array = _line_spot(party, i)
		if not _step_member(party, i, spot[0], spot[1], MOVE_SPEED * game_delta * _towing_speed(party, party.members[i]["pos"])):
			all_in_line = false
	if all_in_line:
		party.queue_formed = true
		DebugLogging.print_merchant("[MERCHANT] Carovana #%d in fila: riparte." % party.id)


# Un passo di `step` microcelle del membro `index` verso `goal`; arrivato guarda verso `final_facing`. true = arrivato.
static func _step_member(party: VisitorParty, index: int, goal: Vector2, final_facing: Vector2, step: float) -> bool:
	var member: Dictionary = party.members[index]
	var from: Vector2 = member["pos"]
	if from.distance_to(goal) <= MEMBER_REACH_DISTANCE:
		member["pos"] = goal
		member["face"] = final_facing
		return true
	var to := _step_around(from, goal, party.target_point if party.phase == VisitorTypes.Phase.STAYING else _camp_center(party), step)
	member["pos"] = to
	if to.distance_to(from) > 0.000001:
		member["face"] = (to - from).normalized()
	return false


# Passo di chi traina un travois nel punto `point` (microcelle locali alla macrocella della carovana): terreno e fondo come
# per i pipottini (MovementTerrainService.towing_speed_multiplier). Fuori dalla macrocella (all'ingresso): prato.
const MIN_TOWING_SPEED: float = 0.2


static func _towing_speed(party: VisitorParty, point: Vector2) -> float:
	var micro := Vector2i(point.floor())
	var inside := micro.x >= 0 and micro.y >= 0 and micro.x < World.WIDTH and micro.y < World.HEIGHT
	# Mai fermi del tutto (una microcella a velocità 0 bloccherebbe per sempre la fila): almeno MIN_TOWING_SPEED.
	return maxf(MovementTerrainService.towing_speed_multiplier(PathfindingService.get_live_cell(party.macro_coords) if inside else null, micro),
		MIN_TOWING_SPEED)


# Centro dello spiazzo anche a carovana ripartita (target_point è allora l'uscita): il punto d'arrivo salvato.
static func _camp_center(party: VisitorParty) -> Vector2:
	return party.camp_center if party.camp_center != Vector2.INF else party.position


# Passo attorno a `center` in coordinate polari: raggio e angolo vanno verso quelli di `goal` insieme, così il cammino
# gira attorno al centro invece di attraversarlo. Vicinissimi al centro (mercanti) si va dritti.
static func _step_around(from: Vector2, goal: Vector2, center: Vector2, step: float) -> Vector2:
	var from_rel := from - center
	var goal_rel := goal - center
	if from_rel.length() < 0.3 or goal_rel.length() < 0.3:
		var direct := goal - from
		return goal if direct.length() <= step else from + direct.normalized() * step
	var r0 := from_rel.length()
	var r1 := goal_rel.length()
	var a0 := from_rel.angle()
	var turn := wrapf(goal_rel.angle() - a0, -PI, PI)
	var path_length := sqrt(pow(r1 - r0, 2.0) + pow((r0 + r1) / 2.0 * turn, 2.0))
	if path_length <= step:
		return goal
	var fraction := step / path_length
	return center + Vector2.from_angle(a0 + turn * fraction) * (r0 + (r1 - r0) * fraction)


# Posto nel cerchio dell'accampamento (0..schiavi-1) o -1 se il membro non è uno schiavo di mercanti fermi allo Spiazzo.
static func _camp_slot(party: VisitorParty, index: int) -> int:
	if party.party_type != VisitorTypes.PartyType.MERCHANTS or party.phase != VisitorTypes.Phase.STAYING:
		return -1
	if party.members[index].get("role", VisitorTypes.MemberRole.ADULT) != VisitorTypes.MemberRole.SLAVE:
		return -1
	var slot := 0
	for i in range(index):
		if party.members[i].get("role", VisitorTypes.MemberRole.ADULT) == VisitorTypes.MemberRole.SLAVE:
			slot += 1
	return slot


# Direzione dal posto `slot` del cerchio verso il centro: posti a passo uguale, il primo spostato di mezzo passo rispetto
# alla direzione d'arrivo (nessuno proprio dietro ai mercanti).
static func _camp_direction(party: VisitorParty, slot: int) -> Vector2:
	var slave_count := 0
	for member in party.members:
		if member.get("role", VisitorTypes.MemberRole.ADULT) == VisitorTypes.MemberRole.SLAVE:
			slave_count += 1
	var angle := party.facing_direction.angle() + TAU * (float(slot) + 0.5) / float(maxi(1, slave_count))
	return Vector2.from_angle(angle)


# Membri con posizione propria ("pos"/"face", salvate) invece dell'offset rigido: carovana dei mercanti e banda.
static func _has_own_positions(party: VisitorParty) -> bool:
	return party.party_type == VisitorTypes.PartyType.MERCHANTS or party.party_type == VisitorTypes.PartyType.BAND


# --- Banda sparsa e a semicerchio (2026-12-01, richiesta utente: "niente due file precise, sparsi a caso come gli
# animali, poi a semicerchio a osservare il villaggio") ---
# In marcia ognuno ha un posto a caso in una nuvola attorno alla testa (offset salvato, diverso a ogni banda), ondeggia di
# lato per conto suo e ha un passo suo (più lento o più svelto, recupera quando resta indietro). Ferma (STAYING) ognuno
# cammina al suo posto in un semicerchio aperto verso il villaggio e si gira a guardarne il centro (target_point).
# Ripartendo (LEAVING) torna sparso dietro alla testa.
# Raggio della nuvola in marcia (microcelle): larga ~3.
const BAND_CLOUD_RADIUS: float = 1.5
# Ondeggiamento laterale in marcia: ampiezza (microcelle) e onde per microcella percorsa (a fase diversa per ciascuno).
const BAND_SWAY_AMPLITUDE: float = 0.25
const BAND_SWAY_FREQUENCY: float = 0.35
# Passo di ciascuno rispetto alla testa (a caso tra i due) e recupero per microcella di ritardo oltre BAND_CATCH_UP_FROM.
const BAND_PACE_MIN: float = 0.85
const BAND_PACE_MAX: float = 1.15
const BAND_CATCH_UP_FROM: float = 0.4
const BAND_CATCH_UP_GAIN: float = 0.8
# Semicerchio: raggio da 2 (pochi) a 3 (tanti), ampiezza ±70° (±45° sotto i 5), piccole irregolarità per posto.
const BAND_ARC_RADIUS_MIN: float = 2.0
const BAND_ARC_RADIUS_MAX: float = 3.0
const BAND_ARC_HALF_SPAN: float = deg_to_rad(70.0)
const BAND_ARC_HALF_SPAN_SMALL: float = deg_to_rad(45.0)
const BAND_ARC_JITTER: float = 0.25
# Ostili (2026-12-03, richiesta utente): semicerchio più stretto e fitto, come un gruppo pronto a muoversi.
const BAND_ARC_HOSTILE_RADIUS_SCALE: float = 0.65
const BAND_ARC_HOSTILE_SPAN_SCALE: float = 0.8
const BAND_ARC_HOSTILE_JITTER_SCALE: float = 0.5


# Generatore deterministico del membro `index` (stessa banda = stessi numeri, anche dopo un caricamento).
static func _band_rng(party: VisitorParty, index: int, salt: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([party.id, index, salt])
	return rng


# Posto a caso nella nuvola (x in avanti, y di lato): uniforme nel disco di raggio BAND_CLOUD_RADIUS.
static func _band_cloud_offset(party: VisitorParty, index: int) -> Vector2:
	var rng := _band_rng(party, index, 0)
	return Vector2.from_angle(rng.randf() * TAU) * BAND_CLOUD_RADIUS * sqrt(rng.randf())


# Punto della nuvola del membro `index` adesso: offset ruotato sulla direzione di marcia più l'ondeggiamento di lato,
# legato alla strada fatta dall'ingresso (fermo il gruppo, fermo l'ondeggiamento).
static func _band_cloud_point(party: VisitorParty, index: int) -> Vector2:
	var rng := _band_rng(party, index, 1)
	var phase := rng.randf() * TAU
	var travelled := party.position.distance_to(party.entry_point)
	var side := party.facing_direction.orthogonal() * sin(travelled * BAND_SWAY_FREQUENCY * TAU + phase) * BAND_SWAY_AMPLITUDE
	var offset: Vector2 = party.members[index].get("offset", Vector2.ZERO)
	return party.position + offset.rotated(party.facing_direction.angle()) + side


static func _band_pace(party: VisitorParty, index: int) -> float:
	return _band_rng(party, index, 2).randf_range(BAND_PACE_MIN, BAND_PACE_MAX)


# Posti nel semicerchio, uno per membro: [posizione, direzione]. Centro dell'arco appena davanti alla testa ferma, arco
# dalla parte opposta al villaggio (aperto verso il villaggio); ognuno prende il posto dal suo lato della nuvola (ordine
# per offset laterale), così nessuno attraversa il gruppo. Rivolti verso il centro del villaggio.
static func _band_arc_spots(party: VisitorParty) -> Array:
	var count := party.members.size()
	var to_village := party.target_point - party.position
	var dir := to_village.normalized() if to_village.length() > 0.000001 else party.facing_direction
	var radius := clampf(BAND_ARC_RADIUS_MIN + float(count - 3) / 12.0 * (BAND_ARC_RADIUS_MAX - BAND_ARC_RADIUS_MIN),
		BAND_ARC_RADIUS_MIN, BAND_ARC_RADIUS_MAX)
	var half_span := BAND_ARC_HALF_SPAN if count >= 5 else BAND_ARC_HALF_SPAN_SMALL
	var jitter := BAND_ARC_JITTER
	if BandVisitService.attitude_tier(party) == VisitorTypes.BandAttitude.HOSTILE:
		radius *= BAND_ARC_HOSTILE_RADIUS_SCALE
		half_span *= BAND_ARC_HOSTILE_SPAN_SCALE
		jitter *= BAND_ARC_HOSTILE_JITTER_SCALE
	var arc_center := party.position + dir * radius * 0.3
	var order: Array = range(count)
	order.sort_custom(func(a: int, b: int) -> bool:
		return float(party.members[a].get("offset", Vector2.ZERO).y) < float(party.members[b].get("offset", Vector2.ZERO).y))
	var spots: Array = []
	spots.resize(count)
	for rank in range(count):
		var index: int = order[rank]
		var rng := _band_rng(party, index, 3)
		var t := 0.5 if count == 1 else float(rank) / float(count - 1)
		var angle := half_span - 2.0 * half_span * t + rng.randf_range(-0.5, 0.5) * jitter / radius
		var point := arc_center - dir.rotated(angle) * (radius + rng.randf_range(-1.0, 1.0) * jitter)
		var look := party.target_point - point
		spots[index] = [point, look.normalized() if look.length() > 0.000001 else dir]
	return spots


# Primo uso o salvataggio senza posizioni: già al posto nel semicerchio (ferma) o nella nuvola (in marcia).
static func _place_band_members(party: VisitorParty) -> void:
	var spots: Array = _band_arc_spots(party) if party.phase == VisitorTypes.Phase.STAYING else []
	for i in range(party.members.size()):
		if party.phase == VisitorTypes.Phase.STAYING:
			party.members[i]["pos"] = spots[i][0]
			party.members[i]["face"] = spots[i][1]
		else:
			party.members[i]["pos"] = _band_cloud_point(party, i)
			party.members[i]["face"] = party.facing_direction


# In marcia: ognuno va verso il suo punto della nuvola col suo passo, più svelto se è rimasto indietro; guarda dove va.
static func _follow_band_cloud(party: VisitorParty, game_delta: float) -> void:
	var flee := BandRaidService.flee_factor(party) if party.band_fleeing else 1.0
	for i in range(party.members.size()):
		var goal := _band_cloud_point(party, i)
		var from: Vector2 = party.members[i]["pos"]
		var lag := from.distance_to(goal)
		var speed := _band_pace(party, i) + maxf(0.0, lag - BAND_CATCH_UP_FROM) * BAND_CATCH_UP_GAIN
		# In fuga dopo la razzia (2026-12-03): tutti più svelti, come la testa (_advance_head); col passo dei carichi
		# (2026-12-06, BandRaidService.flee_factor).
		if party.band_fleeing:
			speed *= flee
		_step_band_member(party, i, goal, party.facing_direction, MOVE_SPEED * game_delta * speed)


# Ferma: ognuno cammina dritto al suo posto nel semicerchio e lì si gira verso il villaggio.
static func _walk_band_to_arc(party: VisitorParty, game_delta: float) -> void:
	var spots := _band_arc_spots(party)
	for i in range(party.members.size()):
		_step_band_member(party, i, spots[i][0], spots[i][1], MOVE_SPEED * game_delta * _band_pace(party, i))


# Un passo di `step` microcelle verso `goal`; arrivato guarda verso `final_facing`, in cammino dove va.
# Attorno agli ostacoli (2026-12-05, richiesta utente: nessuno li attraversa) con la stessa regola degli animali
# (AnimalGroupRenderer, rientro nel gruppetto): ogni passo con la collisione (PathfindingService.move_with_collision: mai
# dentro una microcella bloccata, si scivola lungo l'ostacolo); chi non si avvicina più al suo posto per
# MEMBER_STUCK_DISTANCE di cammino si fa un percorso suo per aggirare (member["detour"], PathfindingService.plan_waypoints
# sulla griglia delle persone), seguito finché non è di nuovo vicino. Con il posto irraggiungibile il percorso porta alla
# microcella libera più vicina e lì si aspetta finché il posto non si sposta (member["detour_goal"]). Non salvati.
const MEMBER_STUCK_DISTANCE: float = 0.5
const MEMBER_STUCK_PROGRESS_RATIO: float = 0.25
const MEMBER_DETOUR_CLEAR_DISTANCE: float = 1.0
const MEMBER_REPLAN_DISTANCE: float = 1.0


static func _step_band_member(party: VisitorParty, index: int, goal: Vector2, final_facing: Vector2, step: float) -> void:
	var member: Dictionary = party.members[index]
	var from: Vector2 = member["pos"]
	var cell := PathfindingService.get_live_cell(party.macro_coords)
	var has_grid := cell != null and cell.path_grid != null
	var goal_free := not has_grid or not PathfindingService.is_blocked(cell, Vector2i(goal.floor()))
	if goal_free and from.distance_to(goal) <= maxf(step, MEMBER_REACH_DISTANCE):
		member["pos"] = goal
		member["face"] = final_facing
		_clear_member_detour(member)
		return
	if not has_grid:
		var direct := goal - from
		member["pos"] = from + direct.normalized() * minf(step, direct.length())
		member["face"] = direct.normalized()
		return
	var detour: Array = member.get("detour", [])
	var detour_goal: Vector2 = member.get("detour_goal", Vector2.INF)
	if detour_goal.distance_to(goal) > MEMBER_REPLAN_DISTANCE or from.distance_to(goal) <= MEMBER_DETOUR_CLEAR_DISTANCE:
		_clear_member_detour(member)
		detour = []
	while not detour.is_empty() and from.distance_to(detour[0]) <= PathfindingService.WAYPOINT_REACH_DISTANCE:
		detour.pop_front()
	# Aggirato fin dove si poteva verso un posto irraggiungibile: si aspetta lì.
	if detour.is_empty() and bool(member.get("detour_parked", false)):
		return
	var aim: Vector2 = detour[0] if not detour.is_empty() else goal
	var to_aim := aim - from
	var length := to_aim.length()
	if length <= 0.000001:
		return
	var blocked_test := func(microcell: Vector2i) -> bool: return PathfindingService.is_blocked(cell, microcell)
	var moved := PathfindingService.move_with_collision(blocked_test, from, to_aim / length * minf(step, length))
	member["pos"] = moved
	if moved.distance_to(from) > 0.000001:
		member["face"] = (moved - from).normalized()
	# Progresso verso il punto mirato: troppo poco per MEMBER_STUCK_DISTANCE di cammino = bloccato.
	if from.distance_to(aim) - moved.distance_to(aim) >= minf(step, length) * MEMBER_STUCK_PROGRESS_RATIO:
		member["stuck"] = 0.0
		return
	member["stuck"] = float(member.get("stuck", 0.0)) + step
	if float(member["stuck"]) < MEMBER_STUCK_DISTANCE:
		return
	member["stuck"] = 0.0
	# Fermo anche sul percorso: salta quel punto e prova il successivo (come gli animali).
	if not detour.is_empty():
		detour.pop_front()
		return
	var plan := PathfindingService.plan_waypoints(party.macro_coords, moved, goal, cell.path_grid)
	var new_detour: Array = plan["path"]
	new_detour.push_front(moved.floor() + Vector2(0.5, 0.5))
	if bool(plan["redirected"]):
		new_detour.append(plan["target"])
	member["detour"] = new_detour
	member["detour_goal"] = goal
	member["detour_parked"] = bool(plan["redirected"])


static func _clear_member_detour(member: Dictionary) -> void:
	member.erase("detour")
	member.erase("detour_goal")
	member.erase("detour_parked")
	member["stuck"] = 0.0


# Carovana di mercanti ferma allo Spiazzo (fase STAYING) con un mercante (ruolo MERCHANT, non gli schiavi) entro
# MERCHANT_CLICK_RADIUS da `point` (microcelle locali a `macro_coords`), il più vicino; null se nessuno (2026-11-29,
# clic che apre il mercato).
const MERCHANT_CLICK_RADIUS: float = 0.5


static func find_merchant_party_at(game_data: GameData, macro_coords: Vector2i, point: Vector2) -> VisitorParty:
	if game_data == null:
		return null
	var best: VisitorParty = null
	var best_distance := MERCHANT_CLICK_RADIUS
	for party in game_data.visitor_parties:
		if party.party_type != VisitorTypes.PartyType.MERCHANTS or party.phase != VisitorTypes.Phase.STAYING:
			continue
		if party.macro_coords != macro_coords:
			continue
		for i in range(party.members.size()):
			if party.members[i].get("role", VisitorTypes.MemberRole.ADULT) != VisitorTypes.MemberRole.MERCHANT:
				continue
			var distance := get_member_position(party, i).distance_to(point)
			if distance <= best_distance:
				best_distance = distance
				best = party
	return best


# Banda (2026-12-02, richiesta utente — filone militare: banda cliccabile) con un membro entro BAND_CLICK_RADIUS da `point`
# (microcelle locali a `macro_coords`), in qualsiasi fase; la più vicina, null se nessuna. `is_hidden` (Callable con la
# microcella, true = nascosta) scarta i membri che non si vedono (nel nero della nebbia): chi non si vede non si clicca.
const BAND_CLICK_RADIUS: float = 0.5


static func find_band_party_at(game_data: GameData, macro_coords: Vector2i, point: Vector2, is_hidden: Callable) -> VisitorParty:
	if game_data == null:
		return null
	var best: VisitorParty = null
	var best_distance := BAND_CLICK_RADIUS
	for party in game_data.visitor_parties:
		if party.party_type != VisitorTypes.PartyType.BAND or party.macro_coords != macro_coords:
			continue
		for i in range(party.members.size()):
			var member_point := get_member_position(party, i)
			var distance := member_point.distance_to(point)
			if distance <= best_distance and not bool(is_hidden.call(Vector2i(member_point.floor()))):
				best_distance = distance
				best = party
	return best


static func is_moving(party: VisitorParty) -> bool:
	return party.phase != VisitorTypes.Phase.AWAITING_DECISION and party.phase != VisitorTypes.Phase.STAYING


# Avanza il gruppo di `game_delta` (frazione di giorno di gioco; 0 in pausa). true = il gruppo è uscito dalla
# mappa e va rimosso (solo in LEAVING).
#
# Pathfinding (2026-09-27, step 5): il punto centrale segue il percorso (_ensure_path) di punto in punto, alla stessa
# velocità; l'ultimo tratto va dritto verso target_point e si ferma a stop_distance come prima. Senza percorso (cella
# non viva, griglia assente, destinazione irraggiungibile) si va in linea retta come prima. I membri restano disposti
# attorno al punto centrale (get_member_position), senza evitare gli ostacoli.
#
# Banda in arrivo (2026-12-03): `world` serve a fermarla alla distanza dal bordo del villaggio del suo umore
# (band_edge_distance, band_stop_distance); senza si ferma solo a BAND_MIN_DISTANCE dal centro.
static func advance(party: VisitorParty, game_delta: float, live_cells: Dictionary = {}, world: World = null) -> bool:
	if game_delta <= 0.0:
		return false
	if party.party_type == VisitorTypes.PartyType.BAND and party.phase == VisitorTypes.Phase.ARRIVING and world != null \
			and band_edge_distance(party, world) <= band_stop_distance(party):
		return _on_target_reached(party)
	var caravan := party.party_type == VisitorTypes.PartyType.MERCHANTS
	if caravan:
		_ensure_member_positions(party)
		# Ripartenza: la testa aspetta che la fila sia ricomposta (richiesta utente).
		if party.phase == VisitorTypes.Phase.LEAVING and not party.queue_formed:
			_ensure_path(party)
			_regroup_caravan(party, game_delta)
			return false
		if party.phase == VisitorTypes.Phase.STAYING:
			_walk_to_camp(party, game_delta)
			return false
	if party.party_type == VisitorTypes.PartyType.BAND:
		_ensure_member_positions(party)
		if party.phase == VisitorTypes.Phase.STAYING:
			_walk_band_to_arc(party, game_delta)
			return false
		# Razzia (2026-12-03): ognuno per conto suo verso il suo magazzino (BandRaidService).
		if party.phase == VisitorTypes.Phase.RAIDING:
			BandRaidService.step(party, game_delta, world)
			return false
	if not is_moving(party):
		return false
	var departed := _advance_head(party, game_delta)
	if caravan:
		_record_trail(party)
		_follow_trail(party)
	elif party.party_type == VisitorTypes.PartyType.BAND:
		_follow_band_cloud(party, game_delta)
	return departed


# Distanza della banda dal bordo del villaggio: dall'ingombro (rettangolo) dell'edificio di riferimento più vicino nella
# sua macrocella; INF se nessuno. Le mura non contano (2026-12-06): con le capanne lontane dalle mura la banda arriva a
# ridosso delle mura, dove la strada si chiude (_on_blocked_stop la ferma lì come arrivata: grido, avviso, sosta).
# Solo capanne e centro (2026-12-07, richiesta utente: una tettoia delle giare isolata faceva fermare la banda lontano
# dal villaggio) il bordo lo fanno le abitazioni (categoria RESIDENTIAL) e i centri dei villaggi; tutto il resto
# (magazzini isolati, tettoie, campi, trappole, recinti) non conta. 
static func band_edge_distance(party: VisitorParty, world: World) -> float:
	var building := band_edge_building(party, world)
	return _distance_to_footprint(party.position, building) if building != null else INF


# Edificio che fa da bordo del villaggio per la banda (il più vicino tra capanne e centri), null se nessuno.
static func band_edge_building(party: VisitorParty, world: World) -> Building:
	var centers: Array[Building] = []
	var folk: Folk = GameSettings.active_human_folk
	if folk != null:
		for village in folk.villages:
			var center := VillageService.find_center_building(world, village)
			if center != null:
				centers.append(center)
	var nearest: Building = null
	var nearest_distance := INF
	for building in world.buildings:
		if building.rules == null or building.is_demolished or building.is_rubble() 				or building.macro_x != party.macro_coords.x or building.macro_y != party.macro_coords.y:
			continue
		if building.rules.category != BuildingTypes.Category.RESIDENTIAL and not centers.has(building):
			continue
		var distance := _distance_to_footprint(party.position, building)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = building
	return nearest


static func _distance_to_footprint(point: Vector2, building: Building) -> float:
	var low := Vector2(building.micro_x, building.micro_y)
	var high := low + Vector2(BuildingFootprint.size_of(building))
	return point.distance_to(Vector2(clampf(point.x, low.x, high.x), clampf(point.y, low.y, high.y)))


static func band_stop_distance(party: VisitorParty) -> float:
	return float(BAND_EDGE_DISTANCE_BY_ATTITUDE.get(BandVisitService.attitude_tier(party), BAND_EDGE_DISTANCE_DEFAULT))


# Il villaggio vede ADESSO `point` (microcelle locali della macrocella `macro_coords`): la sua microcella è nel raggio di
# vista attuale di una persona o di un edificio (FogOfWarRenderer.is_in_radius_now). Non "vista oggi" in memoria (prova
# dell'utente 2026-12-01: la banda si fermava dove qualcuno era passato ore prima, e restava nella nebbia). false se la
# cella non è attiva o è senza nebbia.
static func is_visible_now(live_cells: Dictionary, macro_coords: Vector2i, point: Vector2) -> bool:
	if not live_cells.has(macro_coords):
		return false
	var cell: LiveMacroCell = live_cells[macro_coords]
	if cell.fog_of_war_renderer == null:
		return false
	return cell.fog_of_war_renderer.is_in_radius_now(Vector2i(point.floor()))


static func _advance_head(party: VisitorParty, game_delta: float) -> bool:
	_ensure_path(party)
	var stop_distance := 0.0
	if party.phase == VisitorTypes.Phase.ARRIVING:
		match party.party_type:
			VisitorTypes.PartyType.MERCHANTS:
				stop_distance = MERCHANT_ARRIVAL_RADIUS
			VisitorTypes.PartyType.BAND:
				stop_distance = BAND_MIN_DISTANCE
			_:
				stop_distance = ARRIVAL_RADIUS
	if party.position.distance_to(party.target_point) - stop_distance <= 0.0:
		return _on_target_reached(party)
	# Punti intermedi: si passa al successivo entro PathfindingService.WAYPOINT_REACH_DISTANCE (2026-09-27, lisciatura);
	# la destinazione finale resta esatta.
	while not party.path.is_empty() and party.position.distance_to(party.path[0]) <= PathfindingService.WAYPOINT_REACH_DISTANCE:
		party.path.pop_front()
	var following_waypoint := not party.path.is_empty()
	# Meta chiusa (2026-12-05): l'ultimo tratto porta al punto d'attesa (path_stop), mai dritto oltre l'ostacolo.
	var blocked := party.path_stop != Vector2.INF
	var goal: Vector2 = party.path[0] if following_waypoint else (party.path_stop if blocked else party.target_point)
	var to_goal: Vector2 = goal - party.position
	var remaining := to_goal.length() - (0.0 if following_waypoint or blocked else stop_distance)
	if remaining <= 0.000001:
		if following_waypoint:
			party.path.pop_front()
			return false
		return _on_blocked_stop(party) if blocked else _on_target_reached(party)
	var direction := to_goal / to_goal.length()
	party.facing_direction = direction
	party.blocked_waiting = false
	party.blocked_since_day = -1.0
	var step := MOVE_SPEED * game_delta
	# Carovana (2026-11-29, richiesta utente): tutti col travois, la fila va al passo del primo come chi traina.
	if party.party_type == VisitorTypes.PartyType.MERCHANTS:
		step *= _towing_speed(party, party.position)
	if party.party_type == VisitorTypes.PartyType.BAND and party.band_fleeing:
		step *= BandRaidService.flee_factor(party)
	if step >= remaining:
		party.position += direction * remaining
		if following_waypoint:
			party.path.pop_front()
			return false
		return _on_blocked_stop(party) if blocked else _on_target_reached(party)
	party.position += direction * step
	return false


# Mercanti e famiglie fermi davanti a un ostacolo che chiude la meta (in arrivo) o l'uscita (in partenza) — 2026-12-05,
# richiesta utente. Avviso "apri il cancello" una volta per attesa (ripartiti, un nuovo blocco ne fa uscire un altro).
# In arrivo aspettano al massimo BLOCKED_MAX_WAIT_DAYS (richiesta utente: 10 giorni, con un secondo avviso a
# BLOCKED_REMINDER_DAYS), poi rinunciano e se ne vanno (avviso nello stile degli arrivi);
# chiusi dentro in partenza aspettano finché non si apre, non avendo altra strada. La banda no: si ferma comunque a
# distanza dal villaggio. Chiamato a ogni giro (GameSimulation), con `now` in giorni di gioco assoluti.
const BLOCKED_MAX_WAIT_DAYS: float = 10.0
const BLOCKED_REMINDER_DAYS: float = 5.0


static func tick_blocked(game_data: GameData, world: World, now: float, effects: GameEffects) -> void:
	if game_data == null:
		return
	for party in game_data.visitor_parties:
		if not party.blocked_waiting:
			party.blocked_notified = false
			party.blocked_reminded = false
			continue
		if party.party_type == VisitorTypes.PartyType.BAND:
			continue
		var merchants := party.party_type == VisitorTypes.PartyType.MERCHANTS
		var arriving := party.phase == VisitorTypes.Phase.ARRIVING
		if party.blocked_since_day < 0.0:
			party.blocked_since_day = now
		if arriving and now - party.blocked_since_day >= BLOCKED_MAX_WAIT_DAYS and dismiss(party, world):
			if DebugLogging.ENABLED:
				print("[VISITORS] Gruppo #%d: aspettato %.1f giorni davanti all'ostacolo, rinuncia e riparte verso %s." % [
					party.id, now - party.blocked_since_day, str(party.exit_point)])
			party.blocked_since_day = -1.0
			if effects != null:
				effects.notify(NotificationTypes.NotificationPopupType.VISITORS_GAVE_UP,
					GameContext.tr_text("notification_merchants_gave_up" if merchants else "notification_migrants_gave_up"), false,
					NotificationTypes.target_party(party.id))
			continue
		# Secondo avviso a metà attesa: se non si apre, fra poco se ne vanno.
		if arriving and not party.blocked_reminded and now - party.blocked_since_day >= BLOCKED_REMINDER_DAYS:
			party.blocked_reminded = true
			party.blocked_notified = true
			if effects != null:
				effects.notify(NotificationTypes.NotificationPopupType.VISITORS_BLOCKED,
					GameContext.tr_text("notification_merchants_blocked_reminder" if merchants else "notification_migrants_blocked_reminder")
						.format({"days": int(BLOCKED_REMINDER_DAYS), "left": int(BLOCKED_MAX_WAIT_DAYS - BLOCKED_REMINDER_DAYS)}),
					false, NotificationTypes.target_party(party.id))
			continue
		if party.blocked_notified or effects == null:
			continue
		party.blocked_notified = true
		var key: String
		if arriving:
			key = "notification_merchants_blocked" if merchants else "notification_migrants_blocked"
		else:
			key = "notification_merchants_blocked_exit" if merchants else "notification_migrants_blocked_exit"
		effects.notify(NotificationTypes.NotificationPopupType.VISITORS_BLOCKED, GameContext.tr_text(key), false,
			NotificationTypes.target_party(party.id))


# Arrivati al punto d'attesa davanti all'ostacolo che chiude la meta (2026-12-05). La banda in arrivo si ferma lì come se
# fosse arrivata (sosta a distanza dal villaggio); gli altri aspettano fermi che si apra un passaggio: al prossimo cambio
# di blocco _ensure_path ricalcola e, se la meta è raggiungibile, ripartono. Avviso e attesa massima: tick_blocked.
static func _on_blocked_stop(party: VisitorParty) -> bool:
	if party.party_type == VisitorTypes.PartyType.BAND and party.phase == VisitorTypes.Phase.ARRIVING:
		return _on_target_reached(party)
	if not party.blocked_waiting and DebugLogging.ENABLED:
		print("[VISITOR] Gruppo #%d fermo in %s: la meta %s è chiusa da un ostacolo, aspetta un passaggio." % [
			party.id, str(Vector2i(party.position.floor())), str(Vector2i(party.target_point.floor()))])
	party.blocked_waiting = true
	return false


# Calcola (o ricalcola) il percorso del punto centrale quando serve: prima volta, target_point cambiato (rifiuto, dopo
# un caricamento) o un blocco della macrocella cambiato (LiveMacroCell.path_block_version). Il calcolo è quello dei
# pipottini (PathfindingService.find_path: partenza e destinazione sempre attraversabili); waypoint = centri delle
# microcelle intermedie. Destinazione irraggiungibile (2026-12-05, richiesta utente — prima si proseguiva in linea retta,
# attraverso palizzate e cancelli chiusi): il percorso porta alla microcella raggiungibile più vicina alla meta
# (party.path_stop) e lì il gruppo aspetta; si riprova al prossimo cambio di blocco. Senza griglia (cella non viva) si va
# ancora dritti: non ci sono dati sugli ostacoli.
static func _ensure_path(party: VisitorParty) -> void:
	var cell := PathfindingService.get_live_cell(party.macro_coords)
	var block_version: int = cell.path_block_version if cell != null else -1
	if party.path_planned and party.path_target == party.target_point and party.path_block_version == block_version:
		return
	party.path.clear()
	party.path_planned = true
	party.path_target = party.target_point
	party.path_block_version = block_version
	party.path_stop = Vector2.INF
	if cell == null or cell.path_grid == null:
		return
	var from := Vector2i(party.position.floor())
	var to := Vector2i(party.target_point.floor())
	if not PathfindingService._in_bounds(from) or not PathfindingService._in_bounds(to) or from == to:
		return
	var cells := PathfindingService.find_path(cell, from, to)
	if cells.is_empty():
		var stop := PathfindingService.nearest_reachable_microcell(cell, from, to)
		if stop == PathfindingService.NO_POCKET_EXIT or stop == from:
			party.path_stop = party.position
		else:
			party.path_stop = Vector2(stop) + Vector2(0.5, 0.5)
			cells = PathfindingService.find_path(cell, from, stop)
		if DebugLogging.ENABLED:
			print("[VISITOR] Gruppo #%d: destinazione %s irraggiungibile da %s nella macrocella %s — si ferma in %s." % [
				party.id, to, from, party.macro_coords, str(Vector2i(party.path_stop.floor()))
			])
	else:
		party.blocked_waiting = false
	for i in range(1, cells.size() - 1):
		party.path.append(Vector2(cells[i]) + Vector2(0.5, 0.5))


static func _on_target_reached(party: VisitorParty) -> bool:
	if party.phase == VisitorTypes.Phase.ARRIVING:
		# Mercanti (2026-11-29): nessuna decisione del giocatore, restano lì finché MerchantVisitService li fa ripartire.
		if party.party_type == VisitorTypes.PartyType.MERCHANTS:
			party.phase = VisitorTypes.Phase.STAYING
			party.camp_center = party.target_point
			DebugLogging.print_merchant("[MERCHANT] Carovana #%d arrivata allo Spiazzo delle feste (macrocella %s)." % [party.id, str(party.macro_coords)])
			return false
		# Banda (2026-12-01): nessuna decisione del giocatore, resta ferma finché BandVisitService la fa ripartire.
		if party.party_type == VisitorTypes.PartyType.BAND:
			party.phase = VisitorTypes.Phase.STAYING
			if DebugLogging.ENABLED:
				print("[BAND] Banda #%d ferma nella microcella %s, a %.1f microcelle dal centro del villaggio (macrocella %s)." % [
					party.id, str(Vector2i(party.position.floor())), party.position.distance_to(party.target_point), str(party.macro_coords)])
			return false
		party.phase = VisitorTypes.Phase.AWAITING_DECISION
		if DebugLogging.ENABLED:
			print("[VISITORS] Gruppo #%d arrivato al centro del villaggio: in attesa di decisione." % party.id)
		return false
	if DebugLogging.ENABLED:
		print("[VISITORS] Gruppo #%d uscito dalla macrocella %s." % [party.id, str(party.macro_coords)])
	return true


# Rifiuto: il gruppo si gira verso il bordo più vicino e se ne va. Solo in AWAITING_DECISION o (2026-11-29, fine della
# permanenza dei mercanti) STAYING; false se non applicabile. Senza un bordo valido (non dovrebbe accadere: il gruppo è
# entrato da lì) riusa l'ingresso.
static func dismiss(party: VisitorParty, world: World) -> bool:
	# Anche chi è fermo in arrivo davanti a un ostacolo (2026-12-05, tick_blocked: attesa massima finita).
	var blocked_arrival := party.phase == VisitorTypes.Phase.ARRIVING and party.blocked_waiting
	if party.phase != VisitorTypes.Phase.AWAITING_DECISION and party.phase != VisitorTypes.Phase.STAYING and not blocked_arrival:
		return false
	# Uscita raggiungibile da dove il gruppo si trova (2026-09-27, pathfinding step 5).
	var exit: Variant = find_border_point(world, party.macro_coords, party.position, Vector2i(party.position.floor()))
	party.exit_point = exit if exit != null else party.entry_point
	party.target_point = party.exit_point
	party.phase = VisitorTypes.Phase.LEAVING
	# Carovana (2026-11-29): prima si rimette in fila dietro alla testa (_regroup_caravan), poi parte.
	party.queue_formed = party.party_type != VisitorTypes.PartyType.MERCHANTS
	party.trail.clear()
	return true


# Nucleo che lascia il villaggio per la coesione bassa (2026-12-12, CohesionDepartureService, passo 2): un gruppo di
# migranti già in LEAVING che parte da `from_point` (dov'è il capofamiglia) verso il bordo più vicino e lì sparisce, come
# una famiglia respinta. Membri dalle persone vere (aspetto, età, adulto o bambino), senza parentele: non torneranno.
# null se `leavers` è vuoto.
static func spawn_leaving_party(
	game_data: GameData, world: World, macro_coords: Vector2i, from_point: Vector2, leavers: Array
) -> VisitorParty:
	if leavers.is_empty():
		return null
	var today := game_data.get_absolute_day()
	var members: Array[Dictionary] = []
	for raw in leavers:
		var individual := raw as HumanIndividual
		members.append({
			"sex": individual.sex,
			"age": individual.get_age_years(today),
			"role": VisitorTypes.MemberRole.ADULT if FamilyNucleusService.is_adult(individual, today) else VisitorTypes.MemberRole.CHILD,
			"hair_color": individual.hair_color,
			"skin_color": individual.skin_color,
			"clothing_color": individual.clothing_color,
			"partner_index": -1,
			"mother_index": -1,
			"father_index": -1,
		})
	var party := VisitorParty.new()
	party.id = game_data.allocate_visitor_party_id()
	party.party_type = VisitorTypes.PartyType.MIGRANTS
	party.phase = VisitorTypes.Phase.LEAVING
	party.macro_coords = macro_coords
	party.position = from_point
	party.entry_point = from_point
	var exit: Variant = find_border_point(world, macro_coords, from_point, Vector2i(from_point.floor()))
	party.exit_point = exit if exit != null else from_point
	party.target_point = party.exit_point
	var heading: Vector2 = party.target_point - from_point
	party.facing_direction = heading.normalized() if heading.length() > 0.0 else Vector2.RIGHT
	party.queue_formed = true
	party.members = members
	for i in range(party.members.size()):
		party.members[i]["offset"] = _formation_offset(i, party.members.size())
	game_data.visitor_parties.append(party)
	if DebugLogging.ENABLED:
		print("[VISITORS] Gruppo #%d (%d persone) lascia il villaggio verso %s." % [party.id, members.size(), str(party.exit_point)])
	return party


# Accoglienza: crea gli HumanIndividual veri dei membri (id nuovi, anno di nascita dall'età fissa, nome non
# già in uso, tratti d'aspetto della descrizione, skill iniziali, relazioni dagli indici), nella posizione
# attuale di ciascun membro. NON li aggiunge a nulla: vitali, viste e casa sono del chiamante
# (GameScene._welcome_visitor_party). Un INFANT viene affidato alla madre (dependent_child_id), come nel
# seeding iniziale.
static func materialize_members(
	party: VisitorParty, game_data: GameData, folk: Folk, village: Village, used_names: Array[String]
) -> Array[HumanIndividual]:
	var created: Array[HumanIndividual] = []
	for i in range(party.members.size()):
		var member: Dictionary = party.members[i]
		var individual := HumanIndividual.new()
		individual.id = game_data.allocate_human_id()
		individual.sex = member.get("sex", HumanTypes.Sex.MALE)
		individual.set_birth_for_age(game_data.get_absolute_day(), int(member.get("age", 0)))
		individual.assign_random_name(used_names)
		used_names.append(individual.name)
		individual.hair_color = member.get("hair_color", HumanTypes.HairColor.BROWN)
		individual.skin_color = member.get("skin_color", HumanTypes.SkinColor.LIGHT)
		individual.clothing_color = member.get("clothing_color", HumanTypes.ClothingColor.TAN)
		# Dotazione di vestiario di chi arriva (2026-10-11, richiesta utente): la stessa dell'inizio partita.
		individual.equip_starting_apparel(
			game_data.era_effective_age_band_durations_male, game_data.era_effective_age_band_durations_female, game_data.get_absolute_day()
		)
		HumanSeedingService.seed_random_skills(individual, folk)
		individual.folk_ref = folk
		individual.village_ref = village
		individual.home_macro_coords = party.macro_coords
		individual.position = get_member_position(party, i)
		individual.target_position = individual.position
		individual.facing_direction = party.facing_direction
		# Partenze per coesione bassa (2026-12-12): i nuovi arrivati sono i primi a ripartire (CohesionDepartureService).
		individual.arrived_day = game_data.get_absolute_day()
		created.append(individual)
	for i in range(created.size()):
		var member: Dictionary = party.members[i]
		var partner_index: int = int(member.get("partner_index", -1))
		var mother_index: int = int(member.get("mother_index", -1))
		var father_index: int = int(member.get("father_index", -1))
		if partner_index >= 0 and partner_index < created.size():
			created[i].partner_id = created[partner_index].id
		if mother_index >= 0 and mother_index < created.size():
			created[i].mother_id = created[mother_index].id
		if father_index >= 0 and father_index < created.size():
			created[i].father_id = created[father_index].id
	for i in range(created.size()):
		var child := created[i]
		var mother_index: int = int(party.members[i].get("mother_index", -1))
		if mother_index < 0 or mother_index >= created.size():
			continue
		var age_band := HumanCalculator.get_age_band(
			game_data.era_effective_age_band_durations_male, game_data.era_effective_age_band_durations_female,
			child.sex, child.get_age(game_data.get_absolute_day())
		)
		if age_band == HumanTypes.AgeBand.INFANT and created[mother_index].dependent_child_id == -1:
			created[mother_index].dependent_child_id = child.id
	# Coesione del villaggio che li accoglie (2026-10-14): i nuovi arrivati la diluiscono (VillageCohesionService).
	VillageCohesionService.add_newcomers(village, created, GameSettings.active_human_individuals, game_data)
	return created
