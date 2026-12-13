class_name TraditionRules
extends Resource

# Una tradizione del villaggio (2026-12-10, richiesta utente — sistema delle tradizioni): una regola che il villaggio
# sceglie tra alcune possibilità e poi tiene, finché il Gran consiglio non la cambia (meccanica futura). Un file per
# tradizione in res://gameplay/traditions/data/, caricati da TraditionService. Solo la definizione: la scelta in vigore
# vive nel villaggio (Village.traditions). Ogni tradizione ha il suo momento per la prima scelta (es. la prima elezione
# del capo), deciso da chi la usa.

@export var id: String = ""
# Chiavi tr() del nome e della descrizione della tradizione.
@export var display_name: String = ""
@export var description: String = ""
# Le scelte possibili, in ordine di presentazione: id (salvati) e chiavi tr() di nome e descrizione, stesso indice.
@export var option_ids: Array[String] = []
@export var option_names: Array[String] = []
@export var option_descriptions: Array[String] = []
# Scelta che vale finché il villaggio non ne ha fissata una (e proposta per prima quando si sceglie).
@export var default_option: String = ""
# Idea (Folk.completed_ideas) che porta la tradizione; vuoto = nessuna.
@export var required_idea_id: String = ""
# Si può cambiare con un Gran consiglio convocato ("Convoca adesso", 2026-12-13, motivo change_tradition)? Le usanze
# fisse restano spente.
@export var is_changeable: bool = false
# Effetti del cambio approvato dal Gran consiglio convocato (2026-12-13, passo 3 — CouncilMotiveService), oltre a quelli
# generali dell'approvazione: chiave "da>a" (id delle scelte, es. "anyone>men") -> {"male": fiducia agli uomini,
# "female": alle donne, "old": in più agli anziani, "cohesion": coesione del villaggio}. Voci mancanti = 0; il capo
# escluso, come negli effetti generali.
@export var change_effects: Dictionary = {}


# Nome (chiave tr) della scelta `option_id`, "" se non esiste.
func get_option_name(option_id: String) -> String:
	var index := option_ids.find(option_id)
	return option_names[index] if index >= 0 and index < option_names.size() else ""


func get_option_description(option_id: String) -> String:
	var index := option_ids.find(option_id)
	return option_descriptions[index] if index >= 0 and index < option_descriptions.size() else ""
