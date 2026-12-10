class_name ChiefElectionRiteRules
extends SocialRiteRules

# Elezione del capo (2026-12-09, richiesta utente — idea Capo villaggio, passo 3a): il raduno al Cerchio sacro del
# consiglio che parte da solo appena la Capanna del capo è finita (ChiefElectionService), mai ordinabile
# (RiteService.is_scheduled_only). Ai campi del raduno (SocialRiteRules: convocati, chi conta, durata, felicità, socialità,
# coesione) aggiunge la partenza anticipata con una quota di adulti presenti e la scelta dei candidati. L'attesa massima
# è SocialRiteRules.wait_days: scaduta, l'elezione si tiene con chi c'è (non fallisce mai).

@export_group("Attendance")
# Quota degli adulti del villaggio (fasce SocialRiteRules.counted_age_bands, malati esclusi) al cerchio con cui l'elezione
# comincia subito, senza aspettare la fine dell'attesa.
@export var min_present_ratio: float = 0.75

@export_group("Candidates")
# Quanti candidati proporre al giocatore: gli adulti presenti con la somma più alta delle skill qui sotto.
@export var candidate_count: int = 3
# Skill (property di HumanIndividual) sommate, tutte con lo stesso peso.
@export var candidate_skills: Array[String] = [
	"skill_leadership", "skill_social", "skill_ritual", "skill_military", "skill_cognition", "skill_management",
]
