class_name StrategicHintRules
extends Resource

# Consiglio strategico (2026-11-27, richiesta utente — nuova categoria di avvisi: riquadro non bloccante in alto a
# sinistra, StrategicHintPanel). Un file per consiglio in res://gameplay/advice/data/; la condizione che lo fa scattare
# e la scelta dei suggerimenti sono di StrategicHintService (un ramo per id), qui solo testi e numeri.

@export var id: String = ""
# Chiavi tr(): titolo, paragrafi d'apertura (formattati con i parametri del consiglio, es. {days}) e suggerimenti.
@export var title_key: String = ""
@export var paragraph_keys: Array[String] = []
@export var tip_keys: Array[String] = []
# Giorni di gioco senza il fatto che fa scattare il consiglio (per "nessuno ha tempo per pensare": nessun pensiero
# depositato) prima del primo avviso.
@export var trigger_days: int = 60
# Giorni minimi tra due avvisi dello stesso consiglio, finché il problema resta.
@export var repeat_days: int = 60
# Abitanti minimi: all'inizio della partita il consiglio non serve.
@export var min_population: int = 8
# Secondi reali in cui il riquadro resta esposto prima di sparire da solo (la X lo chiude subito).
@export var visible_seconds: float = 25.0
