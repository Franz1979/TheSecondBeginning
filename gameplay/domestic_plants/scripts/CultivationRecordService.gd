class_name CultivationRecordService
extends RefCounted

# Registro della coltivazione (2026-12-08, richiesta utente — scheda 🌾, passo 2). Solo ciò che si semina e si miete negli
# orti e nei campi (la raccolta selvatica in giro resta fuori). In GameData.cultivation_records:
#   specie -> annata (anno della semina, stringa) -> tipo di terreno -> conti
# tipo: KIND_GARDEN (orto, semi selvatici) o KIND_FIELD (campo, solo semi domestici: CultivationService.is_domestic_only).
# Conti: once seminate, piantine nate, piante mature, piante mietute, piante marcite (mature non mietute), once raccolte,
# punti di addomesticazione. Tutto va all'annata della semina (CropLot.sown_year), così un'annata si legge per intero
# anche quando la mietitura cade l'anno dopo. Tenute le ultime KEEP_YEARS annate.
# Prato (2026-12-08, richiesta utente): le colture perenni entrano col tipo KIND_MEADOW e i loro conti: fieno falciato
# ("harvest"), fieno perso a fine estate ("lost"), lotti falciati ("lots"), all'anno della falciatura.
# Stateless.

const KIND_GARDEN := "garden"
const KIND_FIELD := "field"
const KIND_MEADOW := "meadow"
const KEEP_YEARS := 10
const COUNTS: Array[String] = ["sown", "sprouts", "mature", "reaped", "rotten", "harvest", "points"]


static func kind_of(building: Building) -> String:
	return KIND_FIELD if CultivationService.is_domestic_only(building) else KIND_GARDEN


# Annata del lotto: l'anno della semina, o l'anno corrente per un lotto seminato prima del registro.
static func year_of(game_data: GameData, lot: CropLot) -> int:
	return lot.sown_year if lot != null and lot.sown_year >= 0 else game_data.year


# Somma `amounts` (nome del conto -> numero) all'annata `year` di `species` per il terreno `building`.
static func add(game_data: GameData, building: Building, species: String, year: int, amounts: Dictionary) -> void:
	if game_data == null or building == null or species == "":
		return
	var rules := DomesticPlantCalculator.get_rules(species)
	if rules == null:
		return
	if not game_data.cultivation_records.has(species):
		game_data.cultivation_records[species] = {}
	var by_year: Dictionary = game_data.cultivation_records[species]
	var year_key := str(year)
	if not by_year.has(year_key):
		by_year[year_key] = {}
		_prune(by_year)
	var by_kind: Dictionary = by_year.get(year_key, {})
	var kind := KIND_MEADOW if CultivationService.is_perennial(rules) else kind_of(building)
	if not by_kind.has(kind):
		by_kind[kind] = {}
	var counts: Dictionary = by_kind[kind]
	for count_name in amounts.keys():
		counts[count_name] = int(counts.get(count_name, 0)) + int(amounts[count_name])


# Conti di un'annata per tipo di terreno ({} se niente).
static func get_counts(game_data: GameData, species: String, year: int, kind: String) -> Dictionary:
	if game_data == null:
		return {}
	var by_year: Dictionary = game_data.cultivation_records.get(species, {})
	var by_kind: Dictionary = by_year.get(str(year), {})
	return by_kind.get(kind, {})


# Annate registrate di `species` per `kind`, dalla più recente.
static func years(game_data: GameData, species: String, kind: String) -> Array[int]:
	var result: Array[int] = []
	if game_data == null:
		return result
	var by_year: Dictionary = game_data.cultivation_records.get(species, {})
	for year_key in by_year.keys():
		if (by_year[year_key] as Dictionary).has(kind):
			result.append(int(year_key))
	result.sort()
	result.reverse()
	return result


# Lettura dal salvataggio: stessa forma, numeri interi.
static func from_save_data(saved: Variant) -> Dictionary:
	var result: Dictionary = {}
	if not (saved is Dictionary):
		return result
	for species in (saved as Dictionary).keys():
		var saved_years = saved[species]
		if not (saved_years is Dictionary):
			continue
		var by_year: Dictionary = {}
		for year_key in (saved_years as Dictionary).keys():
			var saved_kinds = saved_years[year_key]
			if not (saved_kinds is Dictionary):
				continue
			var by_kind: Dictionary = {}
			for kind in (saved_kinds as Dictionary).keys():
				var saved_counts = saved_kinds[kind]
				if not (saved_counts is Dictionary):
					continue
				var counts: Dictionary = {}
				for count_name in (saved_counts as Dictionary).keys():
					counts[String(count_name)] = int(saved_counts[count_name])
				by_kind[String(kind)] = counts
			by_year[str(int(year_key))] = by_kind
		result[String(species)] = by_year
	return result


# In corso (2026-12-08): i terreni di `kind` che coltivano `species` adesso, letti dai loro lotti (niente registro).
# Una voce per terreno: {"building", "lots", "seeds" (once portate, non ancora seminate), "sown", "sprouts", "mature",
# "phase" (la fase più avanzata dei lotti)}.
static func in_progress(world: World, species: String, kind: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if world == null:
		return result
	for building in world.buildings:
		if building == null or building.is_demolished or not building.is_complete or building.crop_species != species \
				or not CultivationService.is_cultivated(building) or kind_of(building) != kind:
			continue
		var entry := {"building": building, "lots": 0, "seeds": 0, "sown": 0, "sprouts": 0, "mature": 0,
			"phase": CultivationService.Phase.EMPTY}
		for lot in CultivationService.lots(building):
			entry["lots"] = int(entry["lots"]) + 1
			entry["seeds"] = int(entry["seeds"]) + lot.seeds
			if lot.phase == CultivationService.Phase.EMPTY:
				continue
			entry["sown"] = int(entry["sown"]) + lot.sown
			entry["sprouts"] = int(entry["sprouts"]) + lot.sprouts
			entry["mature"] = int(entry["mature"]) + lot.mature
			entry["phase"] = maxi(int(entry["phase"]), lot.phase)
		result.append(entry)
	return result


# Annate ancora aperte di `species` per `kind` (passo 3): quelle dei lotti seminati e non ancora mietuti o persi. La resa
# di un'annata aperta non è ancora definitiva. anno -> true.
static func open_years(world: World, game_data: GameData, species: String, kind: String) -> Dictionary:
	var result: Dictionary = {}
	if world == null or game_data == null:
		return result
	for building in world.buildings:
		if building == null or building.is_demolished or building.crop_species != species \
				or not CultivationService.is_cultivated(building) or kind_of(building) != kind:
			continue
		for lot in CultivationService.lots(building):
			if lot.phase != CultivationService.Phase.EMPTY:
				result[year_of(game_data, lot)] = true
	return result


# Resa di un'annata (once raccolte per oncia seminata), -1 se non c'è semina.
static func yield_of(counts: Dictionary) -> float:
	var sown := int(counts.get("sown", 0))
	return float(counts.get("harvest", 0)) / float(sown) if sown > 0 else -1.0


# Resa media delle annate chiuse (non in `open`): totale raccolto ÷ totale seminato. -1 se nessuna.
static func average_yield(game_data: GameData, species: String, kind: String, open: Dictionary) -> float:
	var sown := 0
	var harvest := 0
	for year in years(game_data, species, kind):
		if open.has(year):
			continue
		var counts := get_counts(game_data, species, year, kind)
		sown += int(counts.get("sown", 0))
		harvest += int(counts.get("harvest", 0))
	return float(harvest) / float(sown) if sown > 0 else -1.0


# Ultima annata chiusa con semina, -1 se nessuna.
static func last_closed_year(game_data: GameData, species: String, kind: String, open: Dictionary) -> int:
	for year in years(game_data, species, kind):
		if not open.has(year) and int(get_counts(game_data, species, year, kind).get("sown", 0)) > 0:
			return year
	return -1


# Toglie le annate più vecchie oltre KEEP_YEARS.
static func _prune(by_year: Dictionary) -> void:
	if by_year.size() <= KEEP_YEARS:
		return
	var keys: Array[int] = []
	for year_key in by_year.keys():
		keys.append(int(year_key))
	keys.sort()
	for i in range(keys.size() - KEEP_YEARS):
		by_year.erase(str(keys[i]))
