class_name HaystackSlotService
extends RefCounted

# Posti del pagliaio per paglia o fieno (2026-12-09, richiesta utente: col molto fieno la paglia non trovava posto e
# restava sul campo, bloccando la semina). Ognuno dei quattro posti (i trespoli di HaystackShape) è Paglia, Fieno o
# Libero (tutti e due, com'era prima). Regola generale nella scheda Agricoltura (GameData.stock_haystack_slots, di
# partenza 2 paglia e 2 fieno); ogni pagliaio può scegliere posto per posto (Building.haystack_slots), "Default"
# di partenza.
# Gli slot del magazzino restano virtuali (BuildingStorageService: una risorsa occupa slot interi, mai condivisi):
# qui si conta solo quanti posti può usare una risorsa, quelli suoi più i liberi (allowed_slots), e
# BuildingStorageService non ne lascia occupare di più. Un posto già pieno dell'altra risorsa quando si cambia la scelta
# non si svuota: si libera con l'uso. arrange mette gli slot occupati al loro posto per la griglia del pannello.
# Stateless.

const STRAW := "straw"
const HAY := "hay"
const ANY := "any"
# Solo sull'edificio: vale la regola generale.
const RULE := "rule"
const CHOICES: Array[String] = [STRAW, HAY, ANY]
const SLOT_COUNT: int = HaystackShape.RACK_COUNT
const DEFAULT_RULE: Array[String] = [STRAW, STRAW, HAY, HAY]
const CHOICE_KEYS := {STRAW: "haystack_slot_straw", HAY: "haystack_slot_hay", ANY: "haystack_slot_any", RULE: "haystack_slot_rule"}


static func applies(building: Building) -> bool:
	return building != null and building.building_type_name == HaystackShape.TYPE


# Scelta della regola generale per il posto `index`.
static func general(game_data: GameData, index: int) -> String:
	if game_data != null and index < game_data.stock_haystack_slots.size() and CHOICES.has(game_data.stock_haystack_slots[index]):
		return game_data.stock_haystack_slots[index]
	return DEFAULT_RULE[index]


# Scelta propria del pagliaio per il posto `index`: RULE se non ne ha.
static func own(building: Building, index: int) -> String:
	if building != null and index < building.haystack_slots.size() and CHOICES.has(building.haystack_slots[index]):
		return building.haystack_slots[index]
	return RULE


static func effective(game_data: GameData, building: Building, index: int) -> String:
	var choice := own(building, index)
	return general(game_data, index) if choice == RULE else choice


static func set_general(game_data: GameData, index: int, choice: String) -> void:
	if game_data == null or index < 0 or index >= SLOT_COUNT or not CHOICES.has(choice):
		return
	var slots: Array[String] = []
	for i in range(SLOT_COUNT):
		slots.append(choice if i == index else general(game_data, i))
	game_data.stock_haystack_slots = slots


static func set_own(building: Building, index: int, choice: String) -> void:
	if building == null or index < 0 or index >= SLOT_COUNT or not (CHOICES.has(choice) or choice == RULE):
		return
	var slots: Array[String] = []
	for i in range(SLOT_COUNT):
		slots.append(choice if i == index else own(building, i))
	# Tutti "come la regola": niente scelta propria (il salvataggio resta vuoto).
	if slots.count(RULE) == SLOT_COUNT:
		building.haystack_slots.clear()
	else:
		building.haystack_slots = slots


# Posti che `resource_name` può occupare nel pagliaio: i suoi e quelli liberi.
static func allowed_slots(game_data: GameData, building: Building, resource_name: String) -> int:
	var count := 0
	for i in range(SLOT_COUNT):
		var choice := effective(game_data, building, i)
		if choice == ANY or choice == resource_name:
			count += 1
	return count


# Gli slot occupati (BuildingStorageService.get_slot_breakdown) messi ai loro posti: prima quelli della loro risorsa, poi
# i liberi, poi (scelta cambiata a posto pieno) qualunque posto vuoto. {} = posto vuoto; oltre SLOT_COUNT solo se non
# bastano i posti (danneggiato o troppo pieno).
static func arrange(game_data: GameData, building: Building, breakdown: Array) -> Array:
	var placed: Array = []
	for i in range(SLOT_COUNT):
		placed.append({})
	var waiting: Array = breakdown.duplicate()
	for wanted in ["own", ANY, "anywhere"]:
		var still: Array = []
		for slot_data in waiting:
			var resource_name := String((slot_data as Dictionary).get("resource_name", ""))
			var position := -1
			for i in range(SLOT_COUNT):
				if not (placed[i] as Dictionary).is_empty():
					continue
				var choice := effective(game_data, building, i)
				if wanted == "anywhere" or (wanted == "own" and choice == resource_name) or (wanted == ANY and choice == ANY):
					position = i
					break
			if position >= 0:
				placed[position] = slot_data
			else:
				still.append(slot_data)
		waiting = still
	placed.append_array(waiting)
	return placed
