class_name Village
extends RefCounted

# Un insediamento di un Folk (2026-10-12, richiesta utente — sostituisce HumanPopulationGroup): stato di partita,
# RefCounted come Folk. Nasce SOLO al completamento di un village center (1 villaggio = 1 centro) — la fondazione
# automatica arriverà in un passo successivo; finché non esiste, gli individui hanno folk_ref ma village_ref null.
# Abitanti mai salvati qui: si contano dagli individui con village_ref == questo villaggio (vedi Folk/count_*).

var id: int = 0
var folk_ref: Folk = null
# Vuoto finché il giocatore non lo battezza (idea paleolitica avanzata, passo futuro).
var name: String = ""
# Building.id del village center; -1 = senza centro (es. demolito: il villaggio resta in vita ma non genera).
var center_building_id: int = -1
# Valori assoluti di influenza (2026-10-12, passo 4 Folk/Village): InfluenceService.InfluenceType (int) -> float,
# voce assente = 0. Senza tetto, con i decimali (mostrati arrotondati). Crescita annuale: VillageInfluenceService;
# gli altri incrementi/decrementi arriveranno dagli eventi, sempre tramite add_influence_value. Mai sotto 0.
var influence_values: Dictionary = {}
# Coesione 0–100 (2026-10-14): modificata solo da VillageCohesionService. Salvata; 50 anche per i salvataggi precedenti.
var cohesion: float = VillageCohesionService.INITIAL_COHESION
# Esperienza militare (2026-12-05): cresce solo con gli avvenimenti (MilitaryExperienceService), mai sotto 0, senza
# tetto. Salvata; 0 per i salvataggi precedenti.
var military_experience: float = 0.0
# Capo del villaggio (2026-12-08, idea Capo villaggio): HumanIndividual.id dell'eletto, -1 = nessun capo. Accende la
# Fiducia nel capo (VillageService.is_loyalty_active). Salvato; -1 per i salvataggi precedenti. L'elezione arriva dopo.
var chief_individual_id: int = -1
# Candidati dell'elezione del capo in attesa della scelta del giocatore (2026-12-09, ChiefElectionService): id degli
# abitanti, vuoto = nessuna elezione in attesa. Finché non è vuoto l'elezione non si richiama. Salvato; [] per i
# salvataggi precedenti.
var chief_candidate_ids: Array[int] = []
# Capo precedente (2026-12-09, passo 3d): HumanIndividual.id del capo morto, -1 = nessuno (primo capo). Per la base
# ereditaria della fiducia quando si elegge un suo parente (ChiefTrustService). Salvato; -1 per i salvataggi precedenti.
var previous_chief_individual_id: int = -1


# Nome mostrato: quello scelto dal giocatore, altrimenti il provvisorio "Village <id>" (2026-10-12, richiesta utente).
func get_display_name() -> String:
	return name if name != "" else "Village %d" % id


func get_influence_value(influence_type: InfluenceService.InfluenceType) -> float:
	return float(influence_values.get(influence_type, 0.0))


# Unico punto di modifica dei valori (crescita annuale, riti, eventi): mai sotto 0, nessun tetto (2026-10-12).
func add_influence_value(influence_type: InfluenceService.InfluenceType, amount: float) -> void:
	influence_values[influence_type] = maxf(get_influence_value(influence_type) + amount, 0.0)


func has_chief() -> bool:
	return chief_individual_id >= 0


func add_military_experience(amount: float) -> void:
	military_experience = maxf(military_experience + amount, 0.0)


# Abitanti di questo villaggio tra gli individui passati (tipicamente i vivi del player).
func count_inhabitants(individuals: Array[HumanIndividual]) -> int:
	var count := 0
	for individual in individuals:
		if individual.village_ref == self:
			count += 1
	return count
