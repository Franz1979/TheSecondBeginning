class_name DomesticAnimal
extends RefCounted

# Un animale domestico seguito per individuo (cane, passo 1, 2026-11-03): generico per ogni specie con
# DomesticAnimalRules.individuals_enabled. Si crea solo con DomesticAnimalService.add_animal.
# L'età non si salva: si calcola da birth_day (giorno assoluto, GameData.get_absolute_day), come per WildAnimal.

var id: int = 0
# Nome del file di DomesticAnimalRules (es. "dog").
var species: String = ""
var is_male: bool = true
var birth_day: int = 0
# Village.id del magazzino a cui è arrivato (passo 2); -1 = nessuno (cani di debug).
var village_id: int = -1
# Macrocella e microcella (continua, locale alla macrocella) dove si trova (passo 3), copiata dal corpo a ogni fotogramma;
# -1 = non ancora sulla mappa: lo piazza vicino al magazzino DomesticAnimalBodyService.
var macro_coords: Vector2i = Vector2i(-1, -1)
var position: Vector2 = Vector2(-1.0, -1.0)
# Salute, 0..1 di quella piena (passo 4): la scrive solo DomesticAnimalLifeService, il corpo ne è una copia.
var health_ratio: float = 1.0
# Macella (passo 7): ordine in lista dei lavori.
var slaughter_requested: bool = false
# Segno messo dal gestore scorte (2026-11-14, SlaughterStockService): lo toglie lui se la soglia sale; quelli manuali no.
# Salvato.
var slaughter_by_wm: bool = false
# Segno "manca posto" (2026-11-16, DomesticTransferService): domestico nella tettoia delle gabbie senza posto in un edificio
# d'allevamento. Lo rifà ogni giorno la regola, che lo toglie se il posto arriva. Salvato.
var slaughter_no_room: bool = false
# In trasporto verso un edificio d'allevamento (2026-11-16, Trasferisci animali): id di chi lo porta, -1 nessuno. Resta nella
# tettoia (building_id) finché non arriva; se il lavoro si interrompe torna in attesa (DomesticTransferService.release_orphans).
var carried_by: int = -1
# Ordine "Sposta" (2026-12-06, richiesta utente — svuotare una tettoia senza demolirla): da portare in un altro edificio dello
# stesso tipo con posto (DomesticTransferService.move_target), col lavoro "Trasferisci animali". Lo toglie l'arrivo. Salvato.
var move_requested: bool = false
# Animali tenuti (2026-11-12, addomesticazione per cattura viva): edificio in cui vive (Building.id: tettoia delle gabbie,
# poi recinto, stalla, pollaio); -1 = libero come il cane. Un animale tenuto non ha corpo sulla mappa, non segue, non fa la
# guardia né parte in autunno; invecchia e muore di vecchiaia (DomesticAnimalLifeService).
var building_id: int = -1
# Non ancora addomesticato (2026-11-12): preso vivo prima che la specie arrivi alla soglia. `species` è già quella domestica
# di arrivo (domestic_rabbit), ma tutto ciò che si vede usa la selvatica d'origine (DomesticAnimalRules.wild_species_name).
var is_wild: bool = false
# Giorno in cui è arrivato in cattività (2026-11-12, KeptAnimalService.keep_animal); -1 = mai catturato (nato o arrivato
# domestico). Per il selvatico conta la vita in cattività (DomesticAnimalLifeService.captivity_life_days).
var captured_day: int = -1
# Giorni di fila senza cibo dalla mangiatoia (2026-11-14, AnimalFeederService.feed_day): 0 se ha mangiato oggi o non
# mangia dal villaggio. Oltre DomesticAnimalRules.max_days_without_food muore di fame. Salvato.
var days_without_food: int = 0
# Corpo nel renderer (AnimalVisualGroup.id), 0 = nessuno: mai creato o cella non viva. Mai salvato.
var body_id: int = 0
# Era nell'inquadratura al giro prima e ultimo verso per questo motivo (Time.get_ticks_msec, DomesticAnimalBodyService). Mai
# salvati.
var was_framed: bool = false
var last_framed_call_msec: int = -1
# Dietro alle persone (passo 8.3, DomesticAnimalFollowService): persona seguita (-1 nessuna), ore di gioco alla prossima
# scelta, centro dell'anello dato al corpo. Corsa di guardia in corso (DomesticAnimalGuardService). Mai salvati.
var follow_person_id: int = -1
var follow_hours_left: float = 0.0
var follow_center: Vector2 = Vector2.ZERO
var guard_running: bool = false
# A caccia con una persona (DomesticAnimalHuntService, 2026-11-07): cacciatore (-1 nessuno), centro dato al corpo, di corsa
# per raggiungerlo. Mai salvati: dopo un caricamento il cacciatore se ne riprende uno al primo fotogramma.
var hunt_person_id: int = -1
# Contro il branco in arrivo o in sosta (DomesticAnimalGuardService, 2026-11-07): gruppo affrontato (-1 nessuno), punto da
# cui è partito, punto dove si piazza, di corsa per arrivarci. Mai salvati.
var guard_confront_group_id: int = -1
var guard_post: Vector2 = Vector2.ZERO
var guard_confront_point: Vector2 = Vector2(-1.0, -1.0)
var guard_confront_running: bool = false
var hunt_center: Vector2 = Vector2(-1.0, -1.0)
var hunt_catching_up: bool = false
# Inseguimento della preda del cacciatore (passo 3): preda inseguita (-1 nessuna), ore che restano a tenerla a bada (0 =
# non la tiene), ultimo punto di corsa dato al corpo. Mai salvati.
var hunt_chase_prey_id: int = -1
var hunt_hold_hours_left: float = 0.0
var hunt_chase_point: Vector2 = Vector2(-1.0, -1.0)
# Scontro con una banda (2026-12-07, passo 2b.5 — BandDogFightService): banda (-1 nessuna), razziatore preso di mira (uid),
# da quando, primo colpo dato o preso, in fuga verso il magazzino, inseguimento di un razziatore che scappa (da quando, -1
# nessuno; da dove), ultimo punto dato al corpo, prossimo abbaio (giorno assoluto). Mai salvati: dopo un caricamento il
# cane rientra nello scontro da solo.
var fight_party_id: int = -1
var fight_target_uid: int = -1
var fight_since: float = 0.0
# Distanza più corta dal bersaglio raggiunta nell'avvicinamento (2026-12-08: il conto di "lascia perdere" riparte se si
# avvicina).
var fight_best_distance: float = INF
var fight_started: bool = false
var fight_fleeing: bool = false
var fight_chase_since: float = -1.0
var fight_chase_from: Vector2 = Vector2.ZERO
var fight_point: Vector2 = Vector2(INF, INF)
var fight_bark_next: float = -1.0
# Ferite gravi (passo 2b.5, BandDogFightService.tick_critical): da quando (giorno assoluto) è sotto il 20%; -1 no. Salvato.
var critical_since: float = -1.0


func get_age_years(absolute_day: int) -> int:
	return maxi(absolute_day - birth_day, 0) / GameData.DAYS_PER_YEAR


# Fascia d'età dalle durate della specie selvatica, come WildAnimal.get_age_band. Un domestico (non is_wild) con
# DomesticAnimalRules.youth_duration_days > 0 (2026-12-13, richiesta utente) è giovane solo per quei giorni; la durata da
# adulto resta quella della selvatica.
func get_age_band(absolute_day: int, wild_rules: AnimalRules) -> GameTypes.AgeBand:
	if wild_rules == null:
		return GameTypes.AgeBand.YOUNG
	var age_days := maxi(absolute_day - birth_day, 0)
	var youth_days := wild_rules.youth_duration_years * GameData.DAYS_PER_YEAR
	if not is_wild:
		var rules := DomesticAnimalCalculator.get_rules(species)
		if rules != null and rules.youth_duration_days > 0:
			youth_days = rules.youth_duration_days
	if age_days < youth_days:
		return GameTypes.AgeBand.YOUNG
	if age_days < youth_days + wild_rules.adult_duration_years * GameData.DAYS_PER_YEAR:
		return GameTypes.AgeBand.ADULT
	return GameTypes.AgeBand.OLD


func to_save_data() -> Dictionary:
	return {"id": id, "species": species, "is_male": is_male, "birth_day": birth_day, "village_id": village_id,
		"macro_x": macro_coords.x, "macro_y": macro_coords.y, "x": position.x, "y": position.y, "health_ratio": health_ratio,
		"slaughter_requested": slaughter_requested, "slaughter_by_wm": slaughter_by_wm, "slaughter_no_room": slaughter_no_room, "carried_by": carried_by, "move_requested": move_requested, "building_id": building_id, "is_wild": is_wild, "captured_day": captured_day,
		"days_without_food": days_without_food, "critical_since": critical_since}


static func from_save_data(data: Dictionary) -> DomesticAnimal:
	var animal := DomesticAnimal.new()
	animal.id = int(data.get("id", 0))
	animal.species = String(data.get("species", ""))
	animal.is_male = bool(data.get("is_male", true))
	animal.birth_day = int(data.get("birth_day", 0))
	animal.village_id = int(data.get("village_id", -1))
	animal.macro_coords = Vector2i(int(data.get("macro_x", -1)), int(data.get("macro_y", -1)))
	animal.position = Vector2(float(data.get("x", -1.0)), float(data.get("y", -1.0)))
	animal.health_ratio = float(data.get("health_ratio", 1.0))
	animal.slaughter_requested = bool(data.get("slaughter_requested", false))
	animal.slaughter_by_wm = bool(data.get("slaughter_by_wm", false))
	animal.slaughter_no_room = bool(data.get("slaughter_no_room", false))
	animal.carried_by = int(data.get("carried_by", -1))
	animal.move_requested = bool(data.get("move_requested", false))
	# Animali tenuti (2026-11-12): salvataggi precedenti, tutti liberi e addomesticati.
	animal.building_id = int(data.get("building_id", -1))
	animal.is_wild = bool(data.get("is_wild", false))
	animal.captured_day = int(data.get("captured_day", -1))
	animal.days_without_food = int(data.get("days_without_food", 0))
	animal.critical_since = float(data.get("critical_since", -1.0))
	return animal
