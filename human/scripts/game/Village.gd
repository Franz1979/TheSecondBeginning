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
# Tradizioni fissate (2026-12-10, TraditionService): id della tradizione -> {"option": id della scelta, "day": giorno
# assoluto della prima scelta, "changed_day": giorno dell'ultima modifica}. Assente = non ancora scelta (vale la scelta di partenza). Salvato; {} per i
# salvataggi precedenti.
var traditions: Dictionary = {}
# Calendario del capo (2026-12-12, passo 2 — ChiefCalendarService): ogni quanti giorni il capo indice il Consiglio degli
# anziani (0 = mai), chi guida il Consiglio e il Gran consiglio annuale (ChiefCalendarService.LEADER_CHIEF = il capo,
# LEADER_BEST = il più adatto, altrimenti HumanIndividual.id), giorno assoluto dell'ultimo Consiglio indetto o saltato
# (-1 = mai) e da quando si aspetta chi guida (-1 = non si aspetta, rinvio fino a 3 giorni). Salvati; default per i
# salvataggi precedenti.
var council_frequency_days: int = 91
var council_leader: int = -2
var assembly_leader: int = -1
var council_last_call_day: int = -1
var council_waiting_since: float = -1.0
# Gran consiglio annuale (2026-12-12, passo 3): ultimo anno in cui è stato indetto (o non tenuto) e da quando si aspetta
# chi lo guida (-1 = non si aspetta). Salvati.
var assembly_last_year: int = -1
var assembly_waiting_since: float = -1.0
# "Convoca adesso" (2026-12-13, CouncilMotiveService): proposta scelta in attesa del consiglio ({} = nessuna) e giorno
# assoluto dell'ultimo Gran consiglio convocato (anche saltato; -1 mai). Salvati.
var convoked_proposal: Dictionary = {}
var convoked_last_day: int = -1
# Raduno degli abitanti armati (2026-12-13, RallyService): {} = nessuno; macrocella, bandierina, chi ha risposto. Salvato.
var rally: Dictionary = {}
# Giudizio del capo (2026-12-12, ChiefJudgmentService): contatori dell'anno in corso e di quello chiuso. Salvati.
var judgment_counters: Dictionary = {}
var judgment_closed: Dictionary = {}
# Rivolta (2026-12-12, ChiefRevoltService): avviso giallo già dato (finché la quota dei delusi non scende) e rivolta
# scattata. Salvati.
var revolt_warned: bool = false
# Capanna del capo persa (2026-12-13, ChiefHutLossService): giorno assoluto in cui il villaggio col capo è rimasto senza
# Capanna in servizio (-1 = c'è) e promemoria dei 30 giorni già dato. Salvati.
var chief_hut_lost_day: int = -1
# Corteo del capo (2026-12-13, ChiefProcessionService): presenti all'ultima elezione (seguono il nuovo capo) e stato del
# corteo ({} = nessuno; finché c'è, la famiglia del capo non entra ancora nella Capanna). Salvati.
var chief_election_present_ids: Array = []
var chief_procession: Dictionary = {}
var chief_hut_reminded: bool = false
var revolt_pending: bool = false
# Partenze per coesione bassa (2026-12-12, CohesionDepartureService): ultimo avviso giallo dato, COHESION_WARNING_* (0 =
# nessuno, 1 = sotto 25, 2 = sotto 15). Salvato; 0 per i salvataggi precedenti.
var cohesion_warning_level: int = 0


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
