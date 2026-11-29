class_name StoredLotService
extends RefCounted

# LOTTI NEI DEPOSITI (2026-11-28, richiesta utente — nel magazzino il cibo marciva tutto insieme: 907 bacche sparite in un
# giorno). Stessa regola delle mangiatoie (AnimalFeederService, lotti del 2026-11-17): in una voce di
# building.stored_resources ogni consegna è un lotto {"quantity", "decay"}, dal più vecchio (deperimento più alto) al più
# fresco. Ogni lotto marcisce per conto suo; si preleva prima dal più vecchio. Consegne con lo stesso deperimento si
# uniscono; oltre MAX_LOTS lotti la consegna si unisce al più fresco (media pesata).
# I lotti stanno DENTRO la voce: gli slot si contano sempre sulla "quantity" totale, nessuno slot in più.
# "decay_fraction" della voce = quello del lotto più vecchio (chi la legge prima di un prelievo porta via quello).
# Solo risorse che deperiscono e senza istanze (attrezzi e vestiario restano col loro modello, ToolInstance).
# Chi scrive la voce senza passare da qui (quantità cambiata a mano, voce riscritta) resta valido: get_lots riallinea i
# lotti alla quantità (ne mancano = un lotto al decay_fraction della voce; ce ne sono di troppo = tolti dai più vecchi).

const LOTS_KEY := "lots"
const MAX_LOTS := 8
const SAME_LOT_DECAY := 0.001


static func uses_lots(resource_name: String) -> bool:
	var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
	return rules != null and rules.day_durability > 0 and not ToolInstance.uses_instances(resource_name)


# Copia dei lotti della voce, dal più vecchio, allineata alla sua quantità. [] per una voce vuota.
static func get_lots(entry: Dictionary) -> Array:
	var quantity: int = int(entry.get("quantity", 0))
	if quantity <= 0:
		return []
	var lots: Array = []
	var known := 0
	var raw_lots: Variant = entry.get(LOTS_KEY, null)
	if raw_lots is Array:
		for raw_lot in raw_lots:
			if raw_lot is Dictionary and int(raw_lot.get("quantity", 0)) > 0:
				lots.append({"quantity": int(raw_lot["quantity"]), "decay": clampf(float(raw_lot.get("decay", 0.0)), 0.0, 1.0)})
				known += int(raw_lot["quantity"])
	_sort(lots)
	if known > quantity:
		take_oldest(lots, known - quantity)
	elif known < quantity:
		add(lots, quantity - known, float(entry.get("decay_fraction", 0.0)))
	return lots


# Aggiunge `quantity` pezzi col deperimento `decay` (unione come nella mangiatoia).
static func add(lots: Array, quantity: int, decay: float) -> void:
	if quantity <= 0:
		return
	decay = clampf(decay, 0.0, 1.0)
	for lot: Dictionary in lots:
		if absf(float(lot["decay"]) - decay) < SAME_LOT_DECAY:
			lot["quantity"] = int(lot["quantity"]) + quantity
			return
	if lots.size() >= MAX_LOTS:
		var freshest: Dictionary = lots[lots.size() - 1]
		var old_quantity := int(freshest["quantity"])
		freshest["decay"] = (float(freshest["decay"]) * old_quantity + decay * quantity) / float(old_quantity + quantity)
		freshest["quantity"] = old_quantity + quantity
		_sort(lots)
		return
	lots.append({"quantity": quantity, "decay": decay})
	_sort(lots)


# Toglie `quantity` pezzi dai lotti più vecchi. Ritorna il deperimento medio di ciò che è stato tolto (0 se niente).
static func take_oldest(lots: Array, quantity: int) -> float:
	var remaining := quantity
	var taken := 0
	var decay_sum := 0.0
	while remaining > 0 and not lots.is_empty():
		var oldest: Dictionary = lots[0]
		var moved: int = mini(remaining, int(oldest["quantity"]))
		oldest["quantity"] = int(oldest["quantity"]) - moved
		decay_sum += float(moved) * float(oldest["decay"])
		taken += moved
		remaining -= moved
		if int(oldest["quantity"]) <= 0:
			lots.pop_front()
	return decay_sum / float(taken) if taken > 0 else 0.0


# Un giorno di deperimento: ogni lotto avanza di `daily_step`, quelli arrivati a 1 spariscono. Ritorna i pezzi persi.
static func advance(lots: Array, daily_step: float) -> int:
	var lost := 0
	for index in range(lots.size() - 1, -1, -1):
		var lot: Dictionary = lots[index]
		lot["decay"] = float(lot["decay"]) + daily_step
		if float(lot["decay"]) >= 1.0:
			lost += int(lot["quantity"])
			lots.remove_at(index)
	return lost


static func total(lots: Array) -> int:
	var result := 0
	for lot: Dictionary in lots:
		result += int(lot["quantity"])
	return result


# Deperimento del lotto più vecchio (0 senza lotti).
static func oldest_decay(lots: Array) -> float:
	return float((lots[0] as Dictionary)["decay"]) if not lots.is_empty() else 0.0


static func _sort(lots: Array) -> void:
	lots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["decay"]) > float(b["decay"]))
