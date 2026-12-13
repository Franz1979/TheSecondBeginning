class_name CouncilMotiveRules
extends Resource

# Motivo di un Gran consiglio convocato fuori calendario (2026-12-13, richiesta utente — "Convoca adesso" del capo): una
# cosa che il capo chiede al villaggio di decidere. Un file per motivo in res://gameplay/rites/data/council_motives/
# (CouncilMotiveService), l'elenco di TUTTO ciò che si può decidere in un consiglio convocato. Oggi:
#   - change_tradition.tres: cambiare una tradizione (solo quelle con TraditionRules.is_changeable);
#   - rename_village.tres: cambiare il nome del villaggio.
# Motivi futuri (idee dell'utente, 2026-12-13), da aggiungere qui come file nuovi con la loro parte di codice:
#   - "Preparatevi alla guerra" / dichiarare guerra a un altro villaggio;
#   - "Più soldati": per avere più soldati il capo deve chiederlo al villaggio.
#   Tutti e due solo dopo i ruoli e i soldati di professione.
# Effetti su due livelli: quelli generali dell'esito (approvata / bocciata / saltata) stanno nelle regole del consiglio
# convocato; quelli della decisione (solo se approvata) stanno qui (rinomina) o nella tradizione e nella sua scelta.

enum Kind { CHANGE_TRADITION, RENAME_VILLAGE }

@export var id: String = ""
# Chiavi tr() di nome e descrizione.
@export var display_name: String = ""
@export var description: String = ""
@export var kind: Kind = Kind.CHANGE_TRADITION
# Idea (Folk.completed_ideas) che serve; vuoto = nessuna.
@export var required_idea_id: String = ""
# Effetti della decisione approvata (passo 3), per i motivi che li hanno qui (rinomina): fiducia nel capo per fascia
# d'età (HumanTypes.AgeBand -> punti) e coesione del villaggio.
@export var trust_by_age_band: Dictionary = {}
@export var cohesion_change: float = 0.0
@export var order: int = 0
