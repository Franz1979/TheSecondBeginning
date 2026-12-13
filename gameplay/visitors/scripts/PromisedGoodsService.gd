class_name PromisedGoodsService
extends RefCounted

# Merce promessa a mercanti e banda (2026-12-12, richiesta utente — log [TRIBUTO]: gli abitanti consumavano il tributo e
# il WM la contava ancora come scorta, quindi non ordinava raccolte). Servizio senza stato: il prenotato non si salva e
# non si accumula, si rifà ogni volta dagli accordi in corso:
#   prenotato = promesso − già consegnato − quello che i portatori hanno adesso nello zaino
# per ogni carovana in consegna (MerchantVisitService.is_delivering), tutte le merci tranne gli animali. Scende da solo a
# ogni consegna; se un portatore mangia dal suo zaino o riporta il carico in magazzino, il calcolo dopo lo rimette in
# magazzino. Passo 1: VillageStockService.get_village_stock lo toglie dalle scorte (il WM ordina subito per ripristinare).
# Passo 2 (blocco): ogni prelievo da un edificio che conta nelle scorte del villaggio (VillageStockService.counts_in_stock)
# prende al più quello che supera il prenotato (cap, chiamato da BuildingStorageService). Liberi solo i portatori della
# consegna (begin_bypass/end_bypass: MerchantTradeJobProvider e i loro RetrieveAction). Anche i prelievi a mano dal
# pannello sono bloccati; nessuna eccezione per la fame (chi porta può mangiare solo dal proprio zaino).
# Memoria per fotogramma: prenotato e "libero sopra la riserva" si rifanno al primo prelievo di ogni fotogramma (solo con
# accordi in corso); i prelievi dello stesso fotogramma lo scalano.

static var _frame: int = -1
static var _free: Dictionary = {}
static var _bypass: int = 0


# nome -> quantità ancora da tenere nei magazzini (solo > 0). Vuoto senza accordi in corso (nessun giro sugli abitanti).
static func reserved(game_data: GameData, individuals: Array) -> Dictionary:
	var result: Dictionary = {}
	if game_data == null:
		return result
	var delivering: Dictionary = {}
	for party in game_data.visitor_parties:
		if not MerchantVisitService.is_delivering(party):
			continue
		delivering[party.id] = true
		var left := MerchantVisitService.remaining_to_deliver(party)
		for resource_name in left:
			if MerchantVisitService.is_animal_key(String(resource_name)):
				continue
			result[resource_name] = int(result.get(resource_name, 0)) + int(left[resource_name])
	if result.is_empty():
		return result
	# Quello che i portatori hanno già addosso non è più in magazzino.
	for member in individuals:
		var human := member as HumanIndividual
		if human == null or human.carried_resources.is_empty():
			continue
		for task in JobWorkScanService.open_tasks(human):
			if not MerchantTradeJobProvider.DELIVER_TASK_NAMES.has(task.task_name) \
					or not delivering.has(int(task.context.get(MerchantVisitService.CONTEXT_PARTY_ID, -1))):
				continue
			for resource_name in result.keys():
				result[resource_name] = int(result[resource_name]) - human.get_carried_quantity(String(resource_name))
			break
	for resource_name in result.keys():
		if int(result[resource_name]) <= 0:
			result.erase(resource_name)
	return result


# Portatori della consegna e calcoli interni: niente tetto finché il contatore è > 0.
static func begin_bypass() -> void:
	_bypass += 1


static func end_bypass() -> void:
	_bypass = maxi(_bypass - 1, 0)


# Quanto di `quantity` si può prelevare di `resource_name` da `building` lasciando nel villaggio il prenotato.
static func cap(building: Building, resource_name: String, quantity: int) -> int:
	if quantity <= 0 or _bypass > 0 or not VillageStockService.counts_in_stock(building, resource_name):
		return quantity
	_refresh()
	if not _free.has(resource_name):
		return quantity
	return mini(quantity, int(_free[resource_name]))


# Prelievo fatto (BuildingStorageService.withdraw): scala il libero di questo fotogramma.
static func note_withdrawn(building: Building, resource_name: String, quantity: int) -> void:
	if quantity <= 0 or _bypass > 0 or _frame != Engine.get_process_frames() or not _free.has(resource_name):
		return
	if VillageStockService.counts_in_stock(building, resource_name):
		_free[resource_name] = maxi(int(_free[resource_name]) - quantity, 0)


static func _refresh() -> void:
	var frame := Engine.get_process_frames()
	if frame == _frame:
		return
	_frame = frame
	_free.clear()
	var promised := reserved(GameSettings.active_game_data, GameSettings.active_human_individuals)
	if promised.is_empty():
		return
	begin_bypass()
	var stock := VillageStockService.get_village_stock(GameSettings.active_world, true)
	end_bypass()
	for resource_name in promised:
		_free[resource_name] = maxi(int(stock.get(resource_name, 0)) - int(promised[resource_name]), 0)
