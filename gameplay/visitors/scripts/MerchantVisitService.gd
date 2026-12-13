class_name MerchantVisitService
extends RefCounted

# Permanenza dei mercanti (2026-11-29, richiesta utente — evento merchant_visit, passo 1). Stateless, funzioni statiche.
# Girato ogni secondo reale da GameSimulation.tick_second con il momento di gioco `now` (in giorni), come l'incendio.
# Una carovana arrivata allo Spiazzo delle feste (fase STAYING, VisitorService._on_target_reached) riceve al primo giro il
# suo momento di partenza (VisitorParty.depart_day, salvato: vale anche dopo un caricamento); passato quello riparte verso
# il bordo (VisitorService.dismiss) e sparisce.
#
# Scambio (2026-11-29, richiesta utente — passo A): Commercia nella finestra del mercato prende l'accordo (agree_trade,
# VisitorParty.deal, salvato) e il tempo riparte. Nella lista dei lavori compare "Tratta coi mercanti"
# (MerchantTradeJobProvider): c'è tempo finché i mercanti restano (richiesta utente), poi l'accordo sfuma. Chi arriva
# tratta per NEGOTIATE_DAYS (MerchantNegotiateAction, voce merchants_talk) e i mercanti posano le merci comprate in un
# mucchio bloccato (GroundPile.merchant_party_id: nessuno lo tocca).
# Passo B: le merci offerte dal villaggio arrivano a carichi ("Porta ai mercanti", al più MAX_CARRIERS persone insieme,
# MerchantDeliverAction -> on_load_delivered) in un secondo mucchio bloccato, dei mercanti. All'ultimo carico lo scambio è
# concluso (_complete_trade): le merci consegnate entrano tra quelle della carovana, il mucchio delle merci comprate si
# sblocca (lo ritirano i lavori dei mucchi) e i mercanti ripartono subito (richiesta utente).
# Se la carovana riparte con un accordo aperto (cancel_deal) si riprende il suo mucchio e quello delle merci consegnate
# torna al villaggio (mucchio normale).

# Giorni di gioco passati allo Spiazzo delle feste.
const STAY_DAYS: float = 10.0


# Merci della carovana (2026-11-29, richiesta utente), sorteggiate all'arrivo (MerchantVisitEvent.apply), salvate in
# VisitorParty.goods:
#   - Quali: GOODS_TYPES tipi tra quelle che il villaggio può avere (_goods_candidates: idea scoperta, pianta addomesticata
#     se la chiede, prezzo >= 0, niente rifiuti, liquidi e cibo che dura meno di GOODS_MIN_DURABILITY_DAYS — il mercante
#     non lo porta, ma lo accetta). GOODS_SCARCE_TYPES sono le più scarse nel villaggio tra quelle con un livello minimo
#     impostato (unità in magazzino e nei mucchi a terra non bloccati diviso il minimo; a pari valore a caso; senza minimo,
#     come la carne cruda, non contano tra le scarse), le altre a caso tra le restanti (anche i posti scarsi rimasti vuoti).
#   - Quante: valore di riga GOODS_ROW_VALUE ± GOODS_ROW_VALUE_SPREAD diviso il valore PROPRIO della merce
#     (SecondaryResourceRules.trade_base_value, non trade_value che avrà le correzioni del momento), arrotondato per eccesso (una
#     merce da 1500 con 2200 di riga: 2), poi al più GOODS_ROW_SPACE di spazio per riga; sempre almeno 1.
#   - Al più GOODS_MAX_PER_CATEGORY righe per categoria (SecondaryResourceRules.category): una merce oltre il tetto si
#     salta e si passa alla successiva, sia tra le scarse sia tra quelle a caso (2026-11-29, richiesta utente: troppe
#     trappole). Con poche categorie sbloccate le righe possono restare meno di GOODS_TYPES.
const GOODS_TYPES: int = 15
const GOODS_SCARCE_TYPES: int = 10
const GOODS_MAX_PER_CATEGORY: int = 3
const GOODS_MIN_DURABILITY_DAYS: int = 30
const GOODS_ROW_VALUE: float = 2000.0
const GOODS_ROW_VALUE_SPREAD: float = 0.3
const GOODS_ROW_SPACE: float = 100.0


# Aggiunge `resource_name` alle merci scelte se la sua categoria non ha già GOODS_MAX_PER_CATEGORY righe.
static func _pick_good(resource_name: String, chosen: Array[String], per_category: Dictionary) -> void:
	var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	var category: int = int(rules.category) if rules != null else -1
	if int(per_category.get(category, 0)) >= GOODS_MAX_PER_CATEGORY:
		return
	per_category[category] = int(per_category.get(category, 0)) + 1
	chosen.append(resource_name)

# Accordo (VisitorParty.deal): "wanted"/"offered" nome -> quantità, "agreed_day"/"deadline_day" momenti di gioco,
# "negotiator_id" chi sta trattando (-1 nessuno), "merchant_pile_id" il mucchio posato dai mercanti (-1 non ancora).
const DEAL_WANTED := "wanted"
const DEAL_OFFERED := "offered"
const DEAL_AGREED_DAY := "agreed_day"
const DEAL_DEADLINE_DAY := "deadline_day"
const DEAL_NEGOTIATOR_ID := "negotiator_id"
const DEAL_MERCHANT_PILE_ID := "merchant_pile_id"
# Passo B: "delivered" nome -> quantità già consegnate, "delivered_pile_id" il mucchio delle merci consegnate (-1 non ancora).
const DEAL_DELIVERED := "delivered"
const DEAL_DELIVERED_PILE_ID := "delivered_pile_id"
# Suggerimenti: "negotiated" trattativa finita (serve quando i mercanti non posano merci, accordo di soli suggerimenti),
# "thoughts" suggerimenti tolti alla carovana alla trattativa, in attesa della fine dello scambio.
const DEAL_NEGOTIATED := "negotiated"
const DEAL_THOUGHTS := "thoughts"
# Animale comprato (chiave ANIMAL_KEY_PREFIX), tolto alla carovana alla trattativa e consegnato a fine scambio ("" nessuno).
const DEAL_ANIMAL := "animal"
# Animali venduti già consegnati (passo 2a): voci {"species", "is_male", "birth_day", "building_id"} per rimetterli al loro
# posto se l'accordo sfuma.
const DEAL_DELIVERED_ANIMALS := "delivered_animals"
# Animale preso in braccio per i mercanti (MerchantTakeAnimalAction, context della Task): DomesticAnimal.id.
const CONTEXT_ANIMAL_ID := "trade_animal_id"
# Grosso venduto condotto con la cavezza (passo 2b, context della Task): id del record LedAnimalService.
const CONTEXT_LED_ID := "trade_led_id"
# Persone che portano carichi insieme alla stessa carovana o banda (richiesta utente: tetto di 3; 6 dal 2026-12-06, dopo la
# prova della banda: in 5 giorni non si arrivava a consegnare).
const MAX_CARRIERS: int = 6
# Tempo per posare un carico davanti ai mercanti (un quarto d'ora di gioco).
const DELIVER_DAYS: float = 1.0 / 96.0
# Carico della task "Porta ai mercanti" (context della Task, salvato): posto, risorsa e quantità prevista.
const CONTEXT_SLOT := "trade_slot"
const CONTEXT_LOAD_RESOURCE := "trade_load_resource"
const CONTEXT_LOAD_QUANTITY := "trade_load_quantity"
# Durata della trattativa (un'ora di gioco).
const NEGOTIATE_DAYS: float = 1.0 / 24.0
# Carovana della task "Tratta coi mercanti" (context della Task, salvato).
const CONTEXT_PARTY_ID := "trade_party_id"
# Punto d'incontro (2026-11-29, richiesta utente: dietro al mercante il mucchio finiva sotto il suo travois): di fianco al
# primo mercante, dal lato esterno della coppia, a MEETING_DISTANCE. Lì si posano i due mucchi e si fermano i pipottini.
const MEETING_DISTANCE: float = 0.7


static func roll_goods(game_data: GameData, world: World) -> Dictionary:
	var goods: Dictionary = {}
	var candidates := _goods_candidates(game_data)
	if candidates.is_empty():
		return goods
	var stock := _village_units(game_data, world)
	# Le più scarse (2026-11-29, richiesta utente): solo tra le merci con un livello minimo impostato dal giocatore
	# (GameData.stock_min_levels > 0, sotto o sopra che siano), ordinate per scorta / minimo, a pari valore a caso.
	var tie_break: Dictionary = {}
	var ratio: Dictionary = {}
	var ranked: Array[String] = []
	for resource_name in candidates:
		var level := int(game_data.stock_min_levels.get(resource_name, 0)) if game_data != null else 0
		if level <= 0:
			continue
		ratio[resource_name] = float(stock.get(resource_name, 0)) / level
		tie_break[resource_name] = randf()
		ranked.append(resource_name)
	ranked.sort_custom(func(a: String, b: String) -> bool:
		var ra := float(ratio[a])
		var rb := float(ratio[b])
		return ra < rb if ra != rb else float(tie_break[a]) < float(tie_break[b]))
	var chosen: Array[String] = []
	var per_category: Dictionary = {}
	for resource_name in ranked:
		if chosen.size() >= mini(GOODS_SCARCE_TYPES, GOODS_TYPES):
			break
		_pick_good(resource_name, chosen, per_category)
	var others: Array[String] = []
	for resource_name in candidates:
		if not chosen.has(resource_name):
			others.append(resource_name)
	others.shuffle()
	for resource_name in others:
		if chosen.size() >= GOODS_TYPES:
			break
		_pick_good(resource_name, chosen, per_category)
	for resource_name in chosen:
		var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
		var price := maxf(rules.trade_base_value, 1.0)
		var row_value := GOODS_ROW_VALUE * randf_range(1.0 - GOODS_ROW_VALUE_SPREAD, 1.0 + GOODS_ROW_VALUE_SPREAD)
		var quantity := ceili(row_value / price)
		if rules.space_per_unit > 0.0:
			quantity = mini(quantity, floori(GOODS_ROW_SPACE / rules.space_per_unit + FoodSelectionService.UNIT_FIT_EPSILON))
		goods[resource_name] = maxi(quantity, 1)
	return goods


# Suggerimenti del mercante (2026-11-29, richiesta utente): pensieri da comprare, tutti su una sola idea, nella riga
# THOUGHTS_KEY di VisitorParty.goods (quantità = quanti) con l'idea in VisitorParty.thought_idea_id. Sorteggiati all'arrivo
# (roll_thoughts): idea a caso tra quelle studiabili ora (IdeaProgressService.is_available, anche quella attiva) della
# stessa era (o senza era); nessuna = niente suggerimenti. Quanti: tetto = abitanti / THOUGHTS_PEOPLE_PER_STEP fra 1 e
# THOUGHTS_MAX, poi 1 più un tiro al THOUGHT_STEP_CHANCE per ogni punto del tetto oltre il primo; mai più di quelli che mancano all'idea.
# THOUGHT_VALUE l'uno, nessuno spazio; il villaggio non li vende. A scambio concluso entrano nell'idea senza decadere
# finché non la si attiva (IdeaProgressService.add_merchant_thoughts), una lampadina per suggerimento.
const THOUGHTS_KEY := "merchant_thoughts"
const THOUGHT_VALUE: int = 1000
const THOUGHTS_MAX: int = 10
const THOUGHTS_PEOPLE_PER_STEP: int = 10
# Riuscita di ogni tiro oltre il primo suggerimento (2026-11-29, richiesta utente: più generoso del testa o croce).
const THOUGHT_STEP_CHANCE: float = 0.7
const THOUGHT_ICON := "💡"


static func roll_thoughts(party: VisitorParty, folk: Folk, game_data: GameData, population: int) -> void:
	party.thought_idea_id = ""
	party.goods.erase(THOUGHTS_KEY)
	if folk == null:
		return
	var era := game_data.current_era_name if game_data != null else ""
	var ideas: Array[Idea] = []
	for idea_id in IdeaCalculator.list_idea_ids():
		var idea := IdeaCalculator.get_idea(idea_id)
		if idea == null or not IdeaProgressService.is_available(folk, idea):
			continue
		if idea.era != "" and idea.era != era:
			continue
		if _thoughts_missing(folk, idea) <= 0:
			continue
		ideas.append(idea)
	if ideas.is_empty():
		return
	var chosen: Idea = ideas.pick_random()
	var cap := clampi(floori(float(population) / THOUGHTS_PEOPLE_PER_STEP), 1, THOUGHTS_MAX)
	var count := 1
	for i in range(cap - 1):
		if randf() < THOUGHT_STEP_CHANCE:
			count += 1
	count = mini(count, _thoughts_missing(folk, chosen))
	party.thought_idea_id = chosen.id
	party.goods[THOUGHTS_KEY] = count
	DebugLogging.print_merchant("[MERCHANT] Carovana #%d: %d suggerimenti sull'idea '%s' (tetto %d, abitanti %d)." % [
		party.id, count, chosen.id, cap, population])


static func _thoughts_missing(folk: Folk, idea: Idea) -> int:
	return idea.thoughts_cost - int(folk.thoughts_invested.get(idea.id, 0))


# Suggerimenti ancora buoni: l'idea c'è e non è già completata (altrimenti la riga non si mostra e non si applica).
static func thoughts_valid(party: VisitorParty, folk: Folk) -> bool:
	return party != null and folk != null and party.thought_idea_id != "" \
		and IdeaCalculator.get_idea(party.thought_idea_id) != null and not folk.completed_ideas.has(party.thought_idea_id)


# Merci da mostrare nel mercato: senza la riga dei suggerimenti se la loro idea è già stata completata.
static func market_goods(party: VisitorParty, folk: Folk, game_data: GameData = null, world: World = null) -> Dictionary:
	var shown := party.goods.duplicate()
	if not thoughts_valid(party, folk):
		shown.erase(THOUGHTS_KEY)
	# Animali: tanti quanti ci stanno, posti divisi fra le righe della stessa specie (prima i maschi).
	var groups: Dictionary = {}
	for resource_name in party.goods:
		var animal := parse_animal_key(String(resource_name))
		if animal.is_empty():
			continue
		var group := "%s:%s" % [animal["species"], animal["wild"]]
		if not groups.has(group):
			groups[group] = {"species": String(animal["species"]), "wild": bool(animal["wild"]), "keys": []}
		groups[group]["keys"].append(String(resource_name))
	for group in groups.values():
		var keys: Array = group["keys"]
		keys.sort_custom(func(a: String, b: String) -> bool: return bool(parse_animal_key(a)["is_male"]) and not bool(parse_animal_key(b)["is_male"]))
		var total := 0
		for key in keys:
			total += int(party.goods[key])
		var places := _animal_places(game_data, world, party, String(group["species"]), bool(group["wild"]), total)
		for key in keys:
			var quantity := mini(int(party.goods[key]), places)
			places -= quantity
			if quantity > 0:
				shown[key] = quantity
			else:
				shown.erase(key)
	return shown


# Nome della riga dei suggerimenti nel mercato ("" senza suggerimenti).
static func thoughts_label(party: VisitorParty) -> String:
	var idea := IdeaCalculator.get_idea(party.thought_idea_id) if party != null and party.thought_idea_id != "" else null
	if idea == null:
		return ""
	return GameContext.tr_text("market_thoughts_row").format({"idea": GameContext.tr_text(idea.display_name)})


# Fine dello scambio coi suggerimenti comprati: lo imposta GameScene (stesso schema di arrival_emitter). Riceve la
# VisitorParty, l'id dell'idea, quanti suggerimenti e il punto d'incontro (microcelle locali); applica e mostra le lampadine.
static var thoughts_emitter: Callable = Callable()
# Scambio concluso (2026-12-12, richiesta utente): lo imposta GameScene per l'avviso. Riceve la VisitorParty e il
# mucchio delle merci comprate (null se lo scambio era solo animali o suggerimenti).
static var trade_done_emitter: Callable = Callable()


# Animale del mercante (2026-11-29, richiesta utente — passo 1: in vendita e acquisto). Metà delle carovane
# (ANIMAL_CHANCE) porta animali adulti, specie e sesso a caso (quanti: vedi DOG_SPECIES e ANIMAL_SMALL_MAX), come righe di VisitorParty.goods con chiave
# ANIMAL_KEY_PREFIX + "specie:m|f:d|w" (specie domestica di arrivo; d = domestico, w = selvatico): tutto si ricava dalla
# chiave. Domestici: solo specie addomesticate davvero (GameData.domesticated_species). Selvatici vivi: solo specie che si
# tengono (KeptAnimalService.can_be_kept) con l'addomesticazione cominciata (punti o specie scoperta) e non finita.
# Prezzo: trade_base_value del maschio adulto (DomesticAnimalRules per il domestico, AnimalRules per il selvatico),
# femmina × ANIMAL_FEMALE_PRICE_FACTOR; spazio 0 (cammina da solo). La riga si mostra solo se c'è dove metterlo
# (animal_destination). A fine scambio (_hand_over_animal): grossi legati con la cavezza al punto d'incontro ("Conduci al
# recinto"), più una cavezza per il villaggio; piccoli dentro l'edificio (selvatici nella tettoia delle gabbie, con i punti
# di cattura; domestici in conigliera o pollaio); il cane libero, come quelli che arrivano da soli.
const ANIMAL_CHANCE: float = 0.5
const ANIMAL_KEY_PREFIX := "merchant_animal:"
const ANIMAL_FEMALE_PRICE_FACTOR: float = 1.5
const ANIMAL_ICON := "🐾"
const HALTER_RESOURCE := "halter"
# Precedenza al cane (2026-12-08, richiesta utente): cane addomesticato ma nessuno vivo nel villaggio → la carovana che porta
# un animale (tiro di ANIMAL_CHANCE riuscito) porta una coppia di cani, maschio e femmina, invece del sorteggio.
const DOG_SPECIES := "dog"
# Piccoli (2026-12-08, richiesta utente): da ANIMAL_SMALL_MIN a ANIMAL_SMALL_MAX capi, sesso tirato per ciascuno; i grossi
# (KeptAnimalService.is_big_species) e il cane fuori dalla precedenza sempre 1.
const ANIMAL_SMALL_MIN := 1
const ANIMAL_SMALL_MAX := 3


static func roll_animal(party: VisitorParty, game_data: GameData) -> void:
	if game_data == null:
		return
	if randf() >= ANIMAL_CHANCE:
		DebugLogging.print_merchant("[MERCHANT] Carovana #%d: niente animale (tiro del %d%% non riuscito)." % [party.id, roundi(ANIMAL_CHANCE * 100.0)])
		return
	var choices: Array[Array] = []
	for species in DomesticAnimalCalculator.list_species():
		var rules := DomesticAnimalCalculator.get_rules(species)
		if rules == null:
			continue
		if game_data.domesticated_species.has(species):
			if rules.trade_base_value >= 0.0 and (KeptAnimalService.can_be_kept(rules) or rules.individuals_enabled):
				choices.append([species, false])
			continue
		var wild_rules := DomesticAnimalCalculator.get_wild_rules(species)
		if not KeptAnimalService.can_be_kept(rules) or wild_rules == null or wild_rules.trade_base_value < 0.0:
			continue
		if DomesticationPointsService.get_points(game_data, species) > 0 or game_data.discovered_domestic_species.has(species):
			choices.append([species, true])
	if choices.is_empty():
		DebugLogging.print_merchant("[MERCHANT] Carovana #%d: nessuna specie da portare." % party.id)
		return
	for option in choices:
		if String(option[0]) == DOG_SPECIES and not bool(option[1]) and not _village_has_dog(game_data):
			party.goods[animal_key(DOG_SPECIES, true, false)] = 1
			party.goods[animal_key(DOG_SPECIES, false, false)] = 1
			DebugLogging.print_merchant("[MERCHANT] Carovana #%d porta una coppia di cani (nessun cane nel villaggio)." % party.id)
			return
	var choice: Array = choices.pick_random()
	var species := String(choice[0])
	var wild := bool(choice[1])
	var count := 1
	if not KeptAnimalService.is_big_species(species) and not _is_free_species(species):
		count = randi_range(ANIMAL_SMALL_MIN, ANIMAL_SMALL_MAX)
	for i in count:
		var key := animal_key(species, randf() < 0.5, wild)
		party.goods[key] = int(party.goods.get(key, 0)) + 1
	DebugLogging.print_merchant("[MERCHANT] Carovana #%d porta %d %s%s." % [party.id, count, species, " (selvatici)" if wild else ""])


# true se nel villaggio c'è almeno un cane domestico vivo.
static func _village_has_dog(game_data: GameData) -> bool:
	for animal in game_data.domestic_animals:
		if animal.species == DOG_SPECIES and not animal.is_wild:
			return true
	return false


static func animal_key(species: String, is_male: bool, wild: bool) -> String:
	return "%s%s:%s:%s" % [ANIMAL_KEY_PREFIX, species, "m" if is_male else "f", "w" if wild else "d"]


static func is_animal_key(resource_name: String) -> bool:
	return resource_name.begins_with(ANIMAL_KEY_PREFIX)


# {"species", "is_male", "wild"} dalla chiave; vuoto se non è un animale.
static func parse_animal_key(resource_name: String) -> Dictionary:
	if not is_animal_key(resource_name):
		return {}
	var parts := resource_name.substr(ANIMAL_KEY_PREFIX.length()).split(":")
	if parts.size() != 3:
		return {}
	return {"species": parts[0], "is_male": parts[1] == "m", "wild": parts[2] == "w"}


static func _animal_value(resource_name: String) -> int:
	var animal := parse_animal_key(resource_name)
	if animal.is_empty():
		return 0
	var price := -1.0
	if bool(animal["wild"]):
		var wild_rules := DomesticAnimalCalculator.get_wild_rules(String(animal["species"]))
		price = wild_rules.trade_base_value if wild_rules != null else -1.0
	else:
		var rules := DomesticAnimalCalculator.get_rules(String(animal["species"]))
		price = rules.trade_base_value if rules != null else -1.0
	if not bool(animal["is_male"]):
		price *= ANIMAL_FEMALE_PRICE_FACTOR
	return maxi(roundi(price), 0)


# Nome della riga: la selvatica d'origine per il selvatico ("Uro ♂"), la domestica per il domestico ("Capra ♀").
static func animal_label(resource_name: String) -> String:
	var animal := parse_animal_key(resource_name)
	if animal.is_empty():
		return resource_name
	return "%s %s" % [KeptAnimalService.species_display_name(String(animal["species"]), bool(animal["wild"])),
		"♂" if bool(animal["is_male"]) else "♀"]


# Dove andrebbe adesso l'animale `resource_name` comprato dalla carovana `party`: null = nessun posto (la riga non si mostra,
# a fine scambio resta ai mercanti). Il cane non ha edificio: si accetta sempre (true via `free_ok`).
# Domestico: conigliera, pollaio o stalla con posto (DomesticTransferService.nearest_breeding_building); il grosso, senza
# stalla, anche un recinto. Selvatico: tettoia delle gabbie o recinto di addomesticazione (wild in has_room_for).
static func animal_destination(game_data: GameData, world: World, party: VisitorParty, resource_name: String) -> Building:
	var animal := parse_animal_key(resource_name)
	if animal.is_empty() or game_data == null or world == null:
		return null
	return _destination_for(game_data, world, party, String(animal["species"]), bool(animal["wild"]), [])


# Come animal_destination, con `extra` posti già presi (voci KeptAnimalService.make_entry) oltre alle prenotazioni.
static func _destination_for(game_data: GameData, world: World, party: VisitorParty, species: String, wild: bool,
		extra: Array) -> Building:
	var reserved := KeptAnimalService.reservations(GameSettings.active_human_individuals)
	reserved.append_array(extra)
	if wild:
		return KeptAnimalService.find_building_with_room(game_data, world, species, party.macro_coords, reserved, null, true)
	var breeding := DomesticTransferService.nearest_breeding_building(game_data, world, species, party.macro_coords, reserved)
	if breeding != null or not KeptAnimalService.is_big_species(species):
		return breeding
	return KeptAnimalService.find_building_with_room(game_data, world, species, party.macro_coords, reserved, null, false)


# Quanti `species` (selvatici se `wild`) ci stanno adesso, al più `limit` (più capi dello stesso carico, 2026-12-08).
static func _animal_places(game_data: GameData, world: World, party: VisitorParty, species: String, wild: bool,
		limit: int) -> int:
	if _is_free_species(species):
		return limit
	var rules := DomesticAnimalCalculator.get_rules(species)
	if rules == null or game_data == null or world == null:
		return 0
	var extra: Array = []
	while extra.size() < limit:
		var building := _destination_for(game_data, world, party, species, wild, extra)
		if building == null:
			break
		extra.append(KeptAnimalService.make_entry(rules.wild_species_name, species, true, GameTypes.AgeBand.ADULT,
			building.id, ""))
	return extra.size()


# true se l'animale è un cane (o un'altra specie sempre libera): niente edificio.
static func _is_free_species(species: String) -> bool:
	var rules := DomesticAnimalCalculator.get_rules(species)
	return rules != null and not KeptAnimalService.can_be_kept(rules)


# Fine dello scambio con l'animale comprato (vedi ANIMAL_CHANCE). `context`: quello della tappa che chiude lo scambio, per i
# punti di cattura dei piccoli selvatici (HumanIndividualActionService.CONTEXT_PENDING_DOMESTICATION_POINTS); i grossi li
# danno all'arrivo nel recinto, come quelli dell'imbuto.
static func _hand_over_animal(game_data: GameData, world: World, party: VisitorParty, resource_name: String,
		context: Dictionary) -> void:
	var animal := parse_animal_key(resource_name)
	var rules := DomesticAnimalCalculator.get_rules(String(animal.get("species", "")))
	if rules == null:
		return
	var species := rules.species_name
	var is_male := bool(animal["is_male"])
	var wild := bool(animal["wild"])
	var point := meeting_point(party)
	if _is_free_species(species):
		var storage := WildAnimalGroupService.find_anchor_storage(world)
		var wild_rules := DomesticAnimalCalculator.get_wild_rules(species)
		var years := (wild_rules.youth_duration_years + wild_rules.adult_duration_years * 0.5) if wild_rules != null else 2.0
		var birth_day := game_data.get_absolute_day() - int(years * GameData.DAYS_PER_YEAR)
		var free_animal := DomesticAnimalService.add_animal(game_data, species, is_male, birth_day,
			storage.village_id if storage != null else -1)
		if free_animal != null:
			free_animal.macro_coords = party.macro_coords
			free_animal.position = point
		DebugLogging.print_merchant("[MERCHANT] Carovana #%d: %s consegnato libero al punto d'incontro." % [party.id, resource_name])
		return
	var building := animal_destination(game_data, world, party, resource_name)
	if building == null:
		DebugLogging.print_merchant("[MERCHANT] Carovana #%d: nessun posto per %s, l'animale resta ai mercanti." % [party.id, resource_name])
		return
	var entry := KeptAnimalService.make_entry(rules.wild_species_name, species, is_male, GameTypes.AgeBand.ADULT, building.id, "")
	if not wild:
		entry["domestic"] = true
	if KeptAnimalService.is_big_species(species):
		entry["space"] = 0.0
		entry["led"] = true
		entry["catch_day"] = game_data.get_absolute_day()
		LedAnimalService.add_tied(game_data, entry, party.macro_coords, point)
		GroundPileService.drop_at(game_data, party.macro_coords, Vector2i(point.floor()),
			{HALTER_RESOURCE: {"quantity": 1, "decay_fraction": 0.0}})
		DebugLogging.print_merchant("[MERCHANT] Carovana #%d: %s legato con la cavezza al punto d'incontro, per la %s #%d; una cavezza a terra." % [
			party.id, resource_name, building.building_type_name, building.id])
		return
	KeptAnimalService.keep_animal(game_data, building, entry)
	if wild:
		var pending: Dictionary = context.get(HumanIndividualActionService.CONTEXT_PENDING_DOMESTICATION_POINTS, {})
		pending[species] = int(pending.get(species, 0)) + KeptAnimalService.capture_points(entry)
		context[HumanIndividualActionService.CONTEXT_PENDING_DOMESTICATION_POINTS] = pending
	DebugLogging.print_merchant("[MERCHANT] Carovana #%d: %s nella %s #%d." % [party.id, resource_name,
		building.building_type_name, building.id])


# Animali del villaggio in vendita (2026-11-29, richiesta utente — passo 2a i piccoli, in braccio; passo 2b i grossi,
# condotti con una cavezza che va via con loro: la riga ne mostra al più quante cavezze ci sono). Solo domestici adulti (né selvatici né il cane), una riga per specie e sesso con la stessa chiave degli animali
# del mercante (animal_key, "d"); se ne vendono quanti ce ne sono meno uno: l'ultimo maschio e l'ultima femmina restano.
# Consegna: "Porta ai mercanti" con un animale per viaggio (MerchantTradeJobProvider, MerchantTakeAnimalAction), a fine
# consegna l'animale lascia il villaggio (on_load_delivered).
static func _village_can_sell(resource_name: String) -> bool:
	var animal := parse_animal_key(resource_name)
	if animal.is_empty() or bool(animal["wild"]):
		return false
	var species := String(animal["species"])
	return DomesticAnimalCalculator.get_rules(species) != null and not _is_free_species(species)


# true per la riga di un grosso (si conduce con la cavezza).
static func is_big_animal_key(resource_name: String) -> bool:
	var animal := parse_animal_key(resource_name)
	return not animal.is_empty() and KeptAnimalService.is_big_species(String(animal["species"]))


# Domestici adulti di `species` e sesso `is_male` che si potrebbero vendere adesso: tenuti in un edificio, non in braccio a
# nessuno, senza ordine di macellazione. `building_id` >= 0: solo quelli di quell'edificio.
static func sellable_animals(game_data: GameData, species: String, is_male: bool, building_id: int = -1) -> Array[DomesticAnimal]:
	var result: Array[DomesticAnimal] = []
	if game_data == null:
		return result
	var today := game_data.get_absolute_day()
	for animal in game_data.domestic_animals:
		if animal.species != species or animal.is_male != is_male or animal.is_wild or animal.building_id < 0 \
				or animal.carried_by >= 0 or animal.slaughter_requested:
			continue
		if building_id >= 0 and animal.building_id != building_id:
			continue
		if DomesticTransferService.age_band_of(animal, today) != GameTypes.AgeBand.ADULT:
			continue
		result.append(animal)
	return result


# Quanti animali della riga `resource_name` il villaggio può vendere: tutti meno uno.
static func sellable_count(game_data: GameData, resource_name: String) -> int:
	if not _village_can_sell(resource_name):
		return 0
	var animal := parse_animal_key(resource_name)
	return maxi(sellable_animals(game_data, String(animal["species"]), bool(animal["is_male"])).size() - 1, 0)


# Scorte del villaggio per la finestra del mercato: magazzini più gli animali in vendita.
static func village_market_stock(game_data: GameData, world: World) -> Dictionary:
	var stock := VillageStockService.get_village_stock(world)
	if game_data == null:
		return stock
	var halters := int(stock.get(HALTER_RESOURCE, 0))
	for species in DomesticAnimalCalculator.list_species():
		for is_male in [true, false]:
			var key := animal_key(species, is_male, false)
			var count := sellable_count(game_data, key)
			if is_big_animal_key(key):
				count = mini(count, halters)
			if count > 0:
				stock[key] = count
	return stock


# Edificio da cui prendere un animale della riga `resource_name` (il primo che ne ha uno vendibile); null se non se ne può
# vendere nessuno (ne resta uno solo).
static func animal_source_building(game_data: GameData, world: World, resource_name: String) -> Building:
	if sellable_count(game_data, resource_name) <= 0 or world == null:
		return null
	var animal := parse_animal_key(resource_name)
	var candidates := sellable_animals(game_data, String(animal["species"]), bool(animal["is_male"]))
	return WarehouseManagerService.find_building(world, candidates[0].building_id) if not candidates.is_empty() else null


# All'edificio (MerchantTakeAnimalAction): l'animale da prendere, se se ne può ancora vendere uno; null altrimenti.
static func pick_animal_to_sell(game_data: GameData, resource_name: String, building_id: int) -> DomesticAnimal:
	if sellable_count(game_data, resource_name) <= 0:
		return null
	var animal := parse_animal_key(resource_name)
	var here := sellable_animals(game_data, String(animal["species"]), bool(animal["is_male"]), building_id)
	return here[0] if not here.is_empty() else null


# Merci che il villaggio può avere e il mercante può portare (vedi roll_goods). `min_durability_days` 0 = anche il cibo
# che dura poco (roll_demand: il mercante lo compra).
static func _goods_candidates(game_data: GameData, min_durability_days: int = GOODS_MIN_DURABILITY_DAYS) -> Array[String]:
	var candidates: Array[String] = []
	for resource_name in CaloricCalculator.list_secondary_resource_names():
		var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
		if rules == null or rules.waste_only or rules.is_liquid or rules.space_per_unit <= 0.0 or rules.trade_base_value < 0.0:
			continue
		if min_durability_days > 0 and rules.day_durability >= 0 and rules.day_durability < min_durability_days:
			continue
		if TerrainScatteredResourceService.is_resource_locked(resource_name, rules):
			continue
		if not ProductionService.is_species_ready(rules):
			continue
		candidates.append(resource_name)
	return candidates


# Unità nel villaggio per risorsa: magazzini (VillageStockService) più i mucchi a terra della macrocella non bloccati.
static func _village_units(game_data: GameData, world: World) -> Dictionary:
	var units := VillageStockService.get_village_stock(world)
	if game_data == null:
		return units
	for pile in game_data.ground_piles:
		if pile.merchant_party_id >= 0:
			continue
		for resource_name in pile.resources:
			units[resource_name] = int(units.get(resource_name, 0)) + pile.get_quantity(String(resource_name))
	return units


# Spazio libero della carovana (2026-11-29, richiesta utente: un numero generico, senza calcoli sui travois): quanto può
# prendere oltre a ciò che porta. Le merci che il villaggio compra liberano in più il loro spazio.
const FREE_SPACE: float = 300.0


# Spazio di un'unità di `resource_name` (SecondaryResourceRules.space_per_unit, come nei magazzini); 0 se sconosciuta.
static func unit_space(resource_name: String) -> float:
	if resource_name == THOUGHTS_KEY or is_animal_key(resource_name):
		return 0.0
	var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	return maxf(0.0, rules.space_per_unit) if rules != null else 0.0


# Il mercante non prende liquidi (2026-11-29, richiesta utente: senza giare non li porta).
static func accepts(resource_name: String) -> bool:
	if is_animal_key(resource_name):
		return _village_can_sell(resource_name)
	var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	return rules != null and not rules.is_liquid and rules.trade_base_value >= 0.0


# Valore di scambio di un'unità di `resource_name` (finestra del mercato): il prezzo base del .tres
# (SecondaryResourceRules.trade_base_value, 2026-11-29 deciso a mano per categoria). Le correzioni del momento
# (disponibilità, stagione, cosa cerca la carovana) verranno qui. 1 se la merce non ha regole.
static func trade_value(resource_name: String) -> int:
	if resource_name == THOUGHTS_KEY:
		return THOUGHT_VALUE
	if is_animal_key(resource_name):
		return _animal_value(resource_name)
	var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	if rules == null:
		return 1
	return maxi(roundi(rules.trade_base_value), 0)


# Correzioni del momento (2026-11-29, richiesta utente — prezzi del mercante, 1 e 2):
#   1. Margine: ciò che il mercante vende vale trade_value + MERCHANT_SELL_MARKUP (anche l animale; i suggerimenti restano fissi a THOUGHT_VALUE), ciò che
#      compra dal villaggio trade_value − MERCHANT_BUY_DISCOUNT.
#   2. Domanda della carovana: all'arrivo (roll_demand) WANTED_COUNT merci cercate (×WANTED_FACTOR sul prezzo d'acquisto)
#      e UNWANTED_COUNT non volute (×UNWANTED_FACTOR), ognuna di categoria diversa dalle altre della stessa lista, tra le
#      merci che il villaggio può avere (_goods_candidates, anche il cibo che dura poco) e che la carovana non porta.
#      Salvate in VisitorParty.wanted_goods/unwanted_goods.
# Nella finestra si vedono solo dal prezzo per unità di ogni riga (verde = cercata, grigio = non voluta, spiegazione nel
# suggerimento al passaggio del mouse; market_pricing).
const MERCHANT_SELL_MARKUP: float = 0.2
const MERCHANT_BUY_DISCOUNT: float = 0.2
const WANTED_FACTOR: float = 1.5
const UNWANTED_FACTOR: float = 0.5
const WANTED_COUNT: int = 3
const UNWANTED_COUNT: int = 3
const PRICING_MERCHANT := "merchant"
const PRICING_VILLAGE := "village"
const PRICING_WANTED := "wanted"
const PRICING_UNWANTED := "unwanted"


static func roll_demand(party: VisitorParty, game_data: GameData) -> void:
	party.wanted_goods.clear()
	party.unwanted_goods.clear()
	var candidates: Array[String] = []
	for resource_name in _goods_candidates(game_data, 0):
		if not party.goods.has(resource_name) and accepts(resource_name):
			candidates.append(resource_name)
	candidates.shuffle()
	var none: Array[String] = []
	_pick_demand(candidates, party.wanted_goods, WANTED_COUNT, none)
	_pick_demand(candidates, party.unwanted_goods, UNWANTED_COUNT, party.wanted_goods)
	DebugLogging.print_merchant("[MERCHANT] Carovana #%d cerca %s, non vuole %s." % [party.id, str(party.wanted_goods), str(party.unwanted_goods)])


# Riempie `picked` con al più `count` merci di `candidates` (già mescolate), una per categoria, saltando `excluded`.
static func _pick_demand(candidates: Array[String], picked: Array[String], count: int, excluded: Array[String]) -> void:
	var categories: Dictionary = {}
	for resource_name in candidates:
		if picked.size() >= count:
			return
		if excluded.has(resource_name):
			continue
		var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
		var category: int = int(rules.category) if rules != null else -1
		if categories.has(category):
			continue
		categories[category] = true
		picked.append(resource_name)


# Prezzo per unità di ciò che il mercante vende (correzione 1). I suggerimenti restano fissi a THOUGHT_VALUE (richiesta
# utente).
static func merchant_price(resource_name: String) -> int:
	if resource_name == THOUGHTS_KEY:
		return THOUGHT_VALUE
	return roundi(float(trade_value(resource_name)) * (1.0 + MERCHANT_SELL_MARKUP))


# Prezzo per unità di ciò che la carovana `party` compra dal villaggio (correzioni 1 e 2); almeno 1 se la merce vale.
static func village_price(party: VisitorParty, resource_name: String) -> int:
	var base := trade_value(resource_name)
	var factor := 1.0 - MERCHANT_BUY_DISCOUNT
	if party != null and party.wanted_goods.has(resource_name):
		factor *= WANTED_FACTOR
	elif party != null and party.unwanted_goods.has(resource_name):
		factor *= UNWANTED_FACTOR
	return maxi(roundi(float(base) * factor), 1 if base > 0 else 0)


# Prezzi per la finestra del mercato: {PRICING_MERCHANT: nome -> prezzo, PRICING_VILLAGE: nome -> prezzo,
# PRICING_WANTED/PRICING_UNWANTED: le merci della domanda}. Copre le righe di `merchant_goods` e `village_stock` e quelle
# dell'accordo già preso.
static func market_pricing(party: VisitorParty, merchant_goods: Dictionary, village_stock: Dictionary) -> Dictionary:
	var merchant: Dictionary = {}
	var village: Dictionary = {}
	var merchant_names: Array = merchant_goods.keys()
	var village_names: Array = village_stock.keys()
	if party != null and not party.deal.is_empty():
		merchant_names.append_array((party.deal.get(DEAL_WANTED, {}) as Dictionary).keys())
		village_names.append_array((party.deal.get(DEAL_OFFERED, {}) as Dictionary).keys())
	for resource_name in merchant_names:
		merchant[String(resource_name)] = merchant_price(String(resource_name))
	for resource_name in village_names:
		village[String(resource_name)] = village_price(party, String(resource_name))
	return {
		PRICING_MERCHANT: merchant, PRICING_VILLAGE: village,
		PRICING_WANTED: party.wanted_goods.duplicate() if party != null else [],
		PRICING_UNWANTED: party.unwanted_goods.duplicate() if party != null else [],
	}


# "Lasciali andare" nella finestra del mercato (2026-11-29): la carovana `party_id`, se ancora ferma allo Spiazzo, riparte
# subito verso il bordo senza aspettare la fine della permanenza. true se è ripartita.
static func send_away(game_data: GameData, world: World, party_id: int) -> bool:
	if game_data == null:
		return false
	for party in game_data.visitor_parties:
		if party.id != party_id or party.party_type != VisitorTypes.PartyType.MERCHANTS:
			continue
		cancel_deal(game_data, party, "lasciati andare")
		if VisitorService.dismiss(party, world):
			DebugLogging.print_merchant("[MERCHANT] Carovana #%d lasciata andare dal mercato: riparte verso %s." % [party.id, str(party.exit_point)])
			return true
		return false
	return false


# Arrivo allo Spiazzo (primo giro in STAYING): lo imposta GameScene per il suono (stesso schema di
# BuildingFireService.alarm_sound_emitter). Riceve la VisitorParty.
static var arrival_emitter: Callable = Callable()
# Voce della trattativa all'arrivo di chi tratta (stesso schema): riceve l'HumanIndividual.
static var talk_emitter: Callable = Callable()


static func tick(game_data: GameData, world: World, now: float, effects: GameEffects = null) -> void:
	if game_data == null or game_data.visitor_parties.is_empty():
		return
	for party in game_data.visitor_parties:
		if party.party_type != VisitorTypes.PartyType.MERCHANTS or party.phase != VisitorTypes.Phase.STAYING:
			continue
		if party.depart_day < 0.0:
			party.depart_day = now + STAY_DAYS
			DebugLogging.print_merchant("[MERCHANT] Carovana #%d allo Spiazzo: resta %d giorni (partenza al giorno %.2f)." % [
				party.id, int(STAY_DAYS), party.depart_day])
			ChronicleService.on_merchant_arrived(game_data, party)  # Storia della partita (M10).
			if arrival_emitter.is_valid():
				arrival_emitter.call(party)
			if effects != null:
				effects.notify(NotificationTypes.NotificationPopupType.MERCHANTS_ARRIVED,
					GameContext.tr_text("notification_merchants_arrived").format({"days": int(STAY_DAYS)}), false,
					NotificationTypes.target_party(party.id))
		elif now >= party.depart_day:
			# Accordo aperto alla partenza (2026-12-07, richiesta utente): le merci non sono arrivate in tempo, avviso.
			if not party.deal.is_empty() and effects != null:
				effects.notify(NotificationTypes.NotificationPopupType.MERCHANT_DEAL_EXPIRED,
					GameContext.tr_text("notification_merchant_deal_expired"), false, NotificationTypes.target_party(party.id))
			cancel_deal(game_data, party, "partenza")
			if VisitorService.dismiss(party, world):
				DebugLogging.print_merchant("[MERCHANT] Carovana #%d riparte verso %s." % [party.id, str(party.exit_point)])


# Commercia (finestra del mercato): prende l'accordo se la carovana è ferma allo Spiazzo e non ne ha già uno. true se preso.
static func agree_trade(game_data: GameData, party_id: int, wanted: Dictionary, offered: Dictionary, now: float) -> bool:
	var party := find_party(game_data, party_id)
	if party == null or party.phase != VisitorTypes.Phase.STAYING or not party.deal.is_empty() or wanted.is_empty():
		return false
	# Dopo l'accordo restano almeno DEAL_MIN_STAY_DAYS (richiesta utente), qualunque giorno della visita sia.
	if party.depart_day < 0.0 or party.depart_day < now + DEAL_MIN_STAY_DAYS:
		party.depart_day = now + DEAL_MIN_STAY_DAYS
	party.deal = {
		DEAL_WANTED: wanted.duplicate(), DEAL_OFFERED: offered.duplicate(), DEAL_AGREED_DAY: now,
		DEAL_DEADLINE_DAY: _deal_deadline(party, now), DEAL_NEGOTIATOR_ID: -1, DEAL_MERCHANT_PILE_ID: -1,
		DEAL_DELIVERED: {}, DEAL_DELIVERED_PILE_ID: -1,
	}
	DebugLogging.print_merchant("[MERCHANT] Carovana #%d: accordo preso, il villaggio compra %s e dà %s; qualcuno deve arrivare entro il giorno %.2f." % [
		party.id, str(wanted), str(offered), _deal_deadline(party, now)])
	return true


# Giorni minimi di permanenza dopo l'accordo (2026-11-29, richiesta utente: il tempo per consegnare i carichi; 15 dal
# 2026-12-07, richiesta utente, era 10. La sosta prima dell'accordo, STAY_DAYS, resta 10).
const DEAL_MIN_STAY_DAYS: float = 15.0


# Scadenza dell'accordo (2026-11-29, richiesta utente: "fino a che restano i mercanti"): la loro partenza.
static func _deal_deadline(party: VisitorParty, now: float) -> float:
	return party.depart_day if party.depart_day >= 0.0 else now + STAY_DAYS


# Riga dello stato dell'accordo per la finestra del mercato ("" senza accordo).
static func deal_status_text(game_data: GameData, party: VisitorParty, now: float) -> String:
	if party == null or party.deal.is_empty():
		return ""
	if _is_negotiated(party):
		var total := 0
		var offered: Dictionary = party.deal.get(DEAL_OFFERED, {})
		for resource_name in offered:
			total += int(offered[resource_name])
		var left := 0
		var remaining := remaining_to_deliver(party)
		for resource_name in remaining:
			left += int(remaining[resource_name])
		return GameContext.tr_text("market_deal_goods_down").format({"done": total - left, "total": total})
	var negotiator_id := int(party.deal.get(DEAL_NEGOTIATOR_ID, -1))
	if negotiator_id >= 0:
		return GameContext.tr_text("market_deal_negotiating")
	var days_left := float(party.deal.get(DEAL_DEADLINE_DAY, now)) - now
	if days_left >= 1.0:
		return GameContext.tr_text("market_deal_waiting_days").format({"days": ceili(days_left)})
	return GameContext.tr_text("market_deal_waiting").format({"hours": maxi(0, ceili(days_left * 24.0))})


static func find_party(game_data: GameData, party_id: int) -> VisitorParty:
	if game_data == null:
		return null
	for party in game_data.visitor_parties:
		if party.id == party_id and party.party_type == VisitorTypes.PartyType.MERCHANTS:
			return party
	return null


# Accordo preso e nessuno ancora arrivato dai mercanti (il lavoro "Tratta coi mercanti" è in lista).
static func is_waiting_negotiator(party: VisitorParty) -> bool:
	return party != null and party.party_type == VisitorTypes.PartyType.MERCHANTS and party.phase == VisitorTypes.Phase.STAYING \
		and not party.deal.is_empty() and int(party.deal.get(DEAL_NEGOTIATOR_ID, -1)) < 0 and not _is_negotiated(party)


# Trattativa finita: il flag, o per i salvataggi di prima il mucchio dei mercanti già posato.
static func _is_negotiated(party: VisitorParty) -> bool:
	return bool(party.deal.get(DEAL_NEGOTIATED, false)) or int(party.deal.get(DEAL_MERCHANT_PILE_ID, -1)) >= 0


# Punto d'incontro coi mercanti (microcelle locali alla macrocella della carovana), vedi MEETING_DISTANCE. Per la banda
# (2026-12-06, Accettiamo — la consegna è la stessa dei mercanti): dove si è parlato (BandTalkService.delivery_point).
static func meeting_point(party: VisitorParty) -> Vector2:
	if party.party_type == VisitorTypes.PartyType.BAND:
		return BandTalkService.delivery_point(party)
	for i in range(party.members.size()):
		if party.members[i].get("role", VisitorTypes.MemberRole.ADULT) == VisitorTypes.MemberRole.MERCHANT:
			var side_offset: float = (party.members[i].get("offset", Vector2.ZERO) as Vector2).y
			var outward := Vector2(0.0, 1.0 if side_offset > 0.0 else -1.0).rotated(party.facing_direction.angle())
			return VisitorService.get_member_camp_point(party, i) + outward * MEETING_DISTANCE
	return party.position


# Arrivo di chi tratta (MerchantNegotiateAction.activate): voce della trattativa. false se l'accordo non c'è più.
static func on_negotiation_started(game_data: GameData, party_id: int, worker: Variant) -> bool:
	var party := find_party(game_data, party_id)
	if not is_waiting_negotiator(party) or not (worker is HumanIndividual):
		return false
	party.deal[DEAL_NEGOTIATOR_ID] = (worker as HumanIndividual).id
	DebugLogging.print_merchant("[MERCHANT] Carovana #%d: #%d %s è arrivato a trattare." % [party.id, worker.id, worker.name])
	if talk_emitter.is_valid():
		talk_emitter.call(worker)
	return true


# Fine della trattativa (MerchantNegotiateAction.on_complete): i mercanti posano le merci comprate (tolte dalle loro merci)
# in un mucchio bloccato vicino al punto d'incontro.
static func on_negotiated(game_data: GameData, world: World, party_id: int, worker: Variant, context: Dictionary = {}) -> void:
	var party := find_party(game_data, party_id)
	if party == null or party.deal.is_empty() or not (worker is HumanIndividual):
		return
	if int(party.deal.get(DEAL_NEGOTIATOR_ID, -1)) != (worker as HumanIndividual).id or _is_negotiated(party):
		return
	var entries: Dictionary = {}
	var wanted: Dictionary = party.deal.get(DEAL_WANTED, {})
	for resource_name in wanted:
		if resource_name == THOUGHTS_KEY or is_animal_key(String(resource_name)):
			continue
		var quantity := mini(int(wanted[resource_name]), int(party.goods.get(resource_name, 0)))
		if quantity <= 0:
			continue
		entries[String(resource_name)] = {"quantity": quantity, "decay_fraction": 0.0}
	# Suggerimenti comprati: tolti alla carovana ora, entrano nell'idea a scambio concluso (nessun mucchio).
	var thoughts := mini(int(wanted.get(THOUGHTS_KEY, 0)), int(party.goods.get(THOUGHTS_KEY, 0)))
	var pile: GroundPile = null
	if not entries.is_empty():
		pile = GroundPileService.drop_locked(game_data, world, party.macro_coords, meeting_point(party), entries, party.id)
		if pile == null:
			DebugLogging.print_merchant("[MERCHANT] Carovana #%d: nessun posto per posare le merci, accordo sfumato." % party.id)
			party.deal = {}
			return
	if thoughts > 0:
		entries[THOUGHTS_KEY] = {"quantity": thoughts}
	# Animali comprati (chiave -> capi): tolti alla carovana ora, consegnati a fine scambio.
	var bought_animals: Dictionary = {}
	for resource_name in wanted:
		var animal_quantity := mini(int(wanted[resource_name]), int(party.goods.get(resource_name, 0)))
		if is_animal_key(String(resource_name)) and animal_quantity > 0:
			bought_animals[String(resource_name)] = animal_quantity
			entries[String(resource_name)] = {"quantity": animal_quantity}
	for resource_name in entries:
		var left := int(party.goods.get(resource_name, 0)) - int(entries[resource_name]["quantity"])
		if left > 0:
			party.goods[resource_name] = left
		else:
			party.goods.erase(resource_name)
	party.deal[DEAL_MERCHANT_PILE_ID] = pile.id if pile != null else -1
	party.deal[DEAL_NEGOTIATED] = true
	party.deal[DEAL_THOUGHTS] = thoughts
	party.deal[DEAL_ANIMAL] = bought_animals
	var pile_names := entries.keys().filter(func(resource_name: Variant) -> bool:
		return resource_name != THOUGHTS_KEY and not is_animal_key(String(resource_name)))
	if pile != null:
		DebugLogging.print_merchant("[MERCHANT] Carovana #%d: trattativa finita, merci posate nel mucchio #%d (bloccato): %s." % [
			party.id, pile.id, str(pile_names)])
	else:
		DebugLogging.print_merchant("[MERCHANT] Carovana #%d: trattativa finita, nessuna merce da posare." % party.id)
	if thoughts > 0:
		DebugLogging.print_merchant("[MERCHANT] Carovana #%d: %d suggerimenti sull'idea '%s' riservati fino alla fine dello scambio." % [
			party.id, thoughts, party.thought_idea_id])
	if pile != null:
		DebugLogging.print_merchant("[MERCHANT] Carovana #%d: mucchio #%d alla microcella %s (punto d'incontro %s)." % [
			party.id, pile.id, str(pile.microcell), str(meeting_point(party))])
	# Niente da consegnare (il villaggio non dà nulla): lo scambio si chiude subito.
	if not bought_animals.is_empty():
		DebugLogging.print_merchant("[MERCHANT] Carovana #%d: animali %s riservati fino alla fine dello scambio." % [party.id, str(bought_animals)])
	if remaining_to_deliver(party).is_empty():
		_complete_trade(game_data, world, party, context)


# Trattativa fatta, merci del villaggio da portare (lavori "Porta ai mercanti"). Anche la banda dopo Accettiamo (2026-12-06,
# BandTalkService.accept: stesso accordo, solo merci offerte, già "trattato").
static func is_delivering(party: VisitorParty) -> bool:
	return party != null and (party.party_type == VisitorTypes.PartyType.MERCHANTS or party.party_type == VisitorTypes.PartyType.BAND) \
		and party.phase == VisitorTypes.Phase.STAYING and not party.deal.is_empty() and _is_negotiated(party)


# Merci offerte non ancora consegnate: nome -> quantità (solo > 0).
static func remaining_to_deliver(party: VisitorParty) -> Dictionary:
	var left: Dictionary = {}
	if party == null or party.deal.is_empty():
		return left
	var offered: Dictionary = party.deal.get(DEAL_OFFERED, {})
	var delivered: Dictionary = party.deal.get(DEAL_DELIVERED, {})
	for resource_name in offered:
		var quantity := int(offered[resource_name]) - int(delivered.get(resource_name, 0))
		if quantity > 0:
			left[String(resource_name)] = quantity
	return left


# Fine della consegna di un carico (MerchantDeliverAction.on_complete): le merci offerte nello zaino di `worker` passano nel
# mucchio delle merci consegnate (bloccato, vicino al punto d'incontro); l'ultimo carico chiude lo scambio.
static func on_load_delivered(game_data: GameData, world: World, party_id: int, worker: Variant, context: Dictionary = {}) -> void:
	var party := find_party(game_data, party_id)
	# Banda (2026-12-06, Accettiamo): stessa consegna, fine diversa (BandTalkService.on_tribute_delivered).
	if party == null:
		party = BandTalkService.find_party(game_data, party_id)
	if not is_delivering(party) or not (worker is HumanIndividual):
		return
	var human := worker as HumanIndividual
	var offered: Dictionary = party.deal.get(DEAL_OFFERED, {})
	# Animale venduto in braccio (passo 2a): lascia il villaggio.
	if context.has(CONTEXT_ANIMAL_ID):
		_deliver_animal(game_data, party, human, context)
		if remaining_to_deliver(party).is_empty():
			_complete_trade(game_data, world, party, context)
		return
	var entries: Dictionary = {}
	for resource_name in human.carried_resources.keys():
		if offered.has(resource_name):
			entries[resource_name] = (human.carried_resources[resource_name] as Dictionary).duplicate(true)
	if entries.is_empty():
		DebugLogging.print_merchant("[MERCHANT] Carovana #%d: #%d %s è arrivato senza merce da consegnare." % [party.id, human.id, human.name])
		return
	# Merce presa subito (2026-12-13, richiesta utente): banda e mercanti si mettono il carico nelle sacche appena arriva,
	# invece di lasciarlo a terra fino alla fine (nel mucchio marciva, e la merce marcita contava come consegnata). Banda:
	# nel tributo (BandTalkService.TRIBUTE, se lo porta via anche se il tempo scade); mercanti: nelle loro merci (goods), da
	# rendere al villaggio se l'accordo sfuma (cancel_deal). Il mucchio della consegna (DEAL_DELIVERED_PILE_ID) resta solo
	# per i salvataggi di prima.
	var delivered: Dictionary = party.deal.get(DEAL_DELIVERED, {})
	var tribute: Dictionary = party.band_talk.get(BandTalkService.TRIBUTE, {})
	for resource_name in entries:
		var quantity := int((entries[resource_name] as Dictionary).get("quantity", 0))
		human.carried_resources.erase(resource_name)
		delivered[resource_name] = int(delivered.get(resource_name, 0)) + quantity
		if party.party_type == VisitorTypes.PartyType.BAND:
			tribute[resource_name] = int(tribute.get(resource_name, 0)) + quantity
		else:
			party.goods[resource_name] = int(party.goods.get(resource_name, 0)) + quantity
	if party.party_type == VisitorTypes.PartyType.BAND:
		party.band_talk[BandTalkService.TRIBUTE] = tribute
	party.deal[DEAL_DELIVERED] = delivered
	DebugLogging.print_merchant("[MERCHANT] Carovana #%d: #%d %s ha consegnato %s (mancano %s)." % [
		party.id, human.id, human.name, str(entries.keys()), str(remaining_to_deliver(party))])
	if remaining_to_deliver(party).is_empty():
		if party.party_type == VisitorTypes.PartyType.BAND:
			BandTalkService.on_tribute_delivered(party)
		else:
			_complete_trade(game_data, world, party, context)


# L'animale in braccio a `human` (context: CONTEXT_ANIMAL_ID) passa ai mercanti: tolto dal villaggio, contato come consegnato
# sotto la sua chiave; ricordato in DEAL_DELIVERED_ANIMALS per rimetterlo al suo posto se l'accordo sfuma.
static func _deliver_animal(game_data: GameData, party: VisitorParty, human: HumanIndividual, context: Dictionary) -> void:
	var animal := DomesticAnimalService.find_animal(game_data, int(context.get(CONTEXT_ANIMAL_ID, -1)))
	context.erase(CONTEXT_ANIMAL_ID)
	context.erase(TrapService.CONTEXT_LIVE_ANIMALS)
	# Grosso condotto (passo 2b): finisce la conduzione, la cavezza resta all'animale (va ai mercanti).
	var led_id := int(context.get(CONTEXT_LED_ID, -1))
	context.erase(CONTEXT_LED_ID)
	if led_id >= 0:
		LedAnimalService.finish(game_data, led_id)
	if animal == null or animal.carried_by != human.id:
		DebugLogging.print_merchant("[MERCHANT] Carovana #%d: #%d %s è arrivato senza l'animale." % [party.id, human.id, human.name])
		return
	if led_id >= 0:
		var slot := ToolGateService.find_belt_slot_for(human, TaskTypes.ToolCategory.LEADING)
		if slot >= 0:
			human.lose_equipped_tool(slot, game_data)
	var key := animal_key(animal.species, animal.is_male, false)
	var delivered: Dictionary = party.deal.get(DEAL_DELIVERED, {})
	delivered[key] = int(delivered.get(key, 0)) + 1
	party.deal[DEAL_DELIVERED] = delivered
	var given: Array = party.deal.get(DEAL_DELIVERED_ANIMALS, [])
	given.append({"species": animal.species, "is_male": animal.is_male, "birth_day": animal.birth_day,
		"building_id": animal.building_id})
	party.deal[DEAL_DELIVERED_ANIMALS] = given
	if animal.body_id != 0:
		AnimalGroupRenderer.remove_live_individual(animal.body_id)
	game_data.domestic_animals.erase(animal)
	DebugLogging.print_merchant("[MERCHANT] Carovana #%d: #%d %s ha consegnato %s #%d (mancano %s)." % [
		party.id, human.id, human.name, key, animal.id, str(remaining_to_deliver(party))])


# Scambio concluso: le merci consegnate entrano tra quelle della carovana, il mucchio delle merci comprate diventa del
# villaggio (mucchio normale, lo ritirano i lavori dei mucchi) e i mercanti ripartono subito (richiesta utente).
static func _complete_trade(game_data: GameData, world: World, party: VisitorParty, context: Dictionary = {}) -> void:
	var delivered_pile := GroundPileService.find_by_id(game_data, int(party.deal.get(DEAL_DELIVERED_PILE_ID, -1)))
	if delivered_pile != null and delivered_pile.merchant_party_id == party.id:
		for resource_name in delivered_pile.resources:
			party.goods[resource_name] = int(party.goods.get(resource_name, 0)) + delivered_pile.get_quantity(String(resource_name))
		GroundPileService.remove_pile(game_data, delivered_pile)
	var bought_pile := GroundPileService.find_by_id(game_data, int(party.deal.get(DEAL_MERCHANT_PILE_ID, -1)))
	_unlock_pile(game_data, bought_pile, party.id)
	var thoughts := int(party.deal.get(DEAL_THOUGHTS, 0))
	if thoughts > 0 and thoughts_emitter.is_valid():
		DebugLogging.print_merchant("[MERCHANT] Carovana #%d: %d suggerimenti sull'idea '%s'." % [party.id, thoughts, party.thought_idea_id])
		thoughts_emitter.call(party, party.thought_idea_id, thoughts, meeting_point(party))
	var bought_animals: Dictionary = party.deal.get(DEAL_ANIMAL, {})
	for bought_animal in bought_animals:
		for i in int(bought_animals[bought_animal]):
			_hand_over_animal(game_data, world, party, String(bought_animal), context)
	party.deal = {}
	if trade_done_emitter.is_valid():
		trade_done_emitter.call(party, bought_pile)
	DebugLogging.print_merchant("[MERCHANT] Carovana #%d: scambio concluso, il mucchio #%d è del villaggio; i mercanti ripartono." % [
		party.id, bought_pile.id if bought_pile != null else -1])
	if VisitorService.dismiss(party, world):
		DebugLogging.print_merchant("[MERCHANT] Carovana #%d riparte verso %s." % [party.id, str(party.exit_point)])


# Un mucchio bloccato dei mercanti `party_id` diventa normale: si ritira, si scarica, scade dal giorno di oggi.
static func _unlock_pile(game_data: GameData, pile: GroundPile, party_id: int) -> void:
	if pile == null or pile.merchant_party_id != party_id:
		return
	pile.merchant_party_id = -1
	if game_data != null:
		pile.appeared_at_year = game_data.year
		pile.appeared_at_day = game_data.current_day
	pile.revision += 1


static func _return_animal(game_data: GameData, party: VisitorParty, given: Dictionary) -> void:
	var species := String(given.get("species", ""))
	var world: World = GameSettings.active_world
	var building := WarehouseManagerService.find_building(world, int(given.get("building_id", -1))) if world != null else null
	if building == null or not KeptAnimalService.has_room_for(game_data, building, species):
		building = DomesticTransferService.nearest_breeding_building(game_data, world, species, party.macro_coords, []) \
			if world != null else null
	if building == null:
		DebugLogging.print_merchant("[MERCHANT] Carovana #%d: %s consegnato non ha più posto, perso." % [party.id, species])
		return
	DomesticAnimalService.add_kept_animal(game_data, species, bool(given.get("is_male", false)), int(given.get("birth_day", 0)),
		building.id, false)
	DebugLogging.print_merchant("[MERCHANT] Carovana #%d: %s consegnato torna nella %s #%d." % [party.id, species,
		building.building_type_name, building.id])


# Accordo annullato (sfumato o carovana che riparte): il mucchio dei mercanti, se c'è, torna nelle loro merci.
static func cancel_deal(game_data: GameData, party: VisitorParty, reason: String) -> void:
	if party == null or party.deal.is_empty():
		return
	var pile := GroundPileService.find_by_id(game_data, int(party.deal.get(DEAL_MERCHANT_PILE_ID, -1)))
	if pile != null and pile.merchant_party_id == party.id:
		for resource_name in pile.resources:
			party.goods[resource_name] = int(party.goods.get(resource_name, 0)) + pile.get_quantity(String(resource_name))
		GroundPileService.remove_pile(game_data, pile)
	var thoughts := int(party.deal.get(DEAL_THOUGHTS, 0))
	if thoughts > 0:
		party.goods[THOUGHTS_KEY] = int(party.goods.get(THOUGHTS_KEY, 0)) + thoughts
	var reserved_animals: Dictionary = party.deal.get(DEAL_ANIMAL, {})
	for reserved_animal in reserved_animals:
		party.goods[reserved_animal] = int(party.goods.get(reserved_animal, 0)) + int(reserved_animals[reserved_animal])
	# Animali venduti già consegnati: tornano nel loro edificio (o in un altro con posto); senza posto sono persi.
	for given in party.deal.get(DEAL_DELIVERED_ANIMALS, []):
		_return_animal(game_data, party, given)
	# Merci già consegnate: tornano al villaggio come mucchio normale.
	var delivered_pile := GroundPileService.find_by_id(game_data, int(party.deal.get(DEAL_DELIVERED_PILE_ID, -1)))
	if delivered_pile != null:
		_unlock_pile(game_data, delivered_pile, party.id)
	else:
		# Dal 2026-12-13 sono nelle loro merci (on_load_delivered): escono e tornano a terra al punto d'incontro.
		var returned: Dictionary = {}
		var delivered: Dictionary = party.deal.get(DEAL_DELIVERED, {})
		for resource_name in delivered:
			if is_animal_key(String(resource_name)):
				continue
			var quantity := mini(int(delivered[resource_name]), int(party.goods.get(resource_name, 0)))
			if quantity <= 0:
				continue
			party.goods[resource_name] = int(party.goods[resource_name]) - quantity
			if int(party.goods[resource_name]) <= 0:
				party.goods.erase(resource_name)
			returned[resource_name] = {"quantity": quantity, "decay_fraction": 0.0}
		if not returned.is_empty() and GameSettings.active_world != null:
			GroundPileService.drop_entries(game_data, party.macro_coords, meeting_point(party), returned, GameSettings.active_world, [])
	party.deal = {}
	DebugLogging.print_merchant("[MERCHANT] Carovana #%d: accordo sfumato (%s)." % [party.id, reason])
