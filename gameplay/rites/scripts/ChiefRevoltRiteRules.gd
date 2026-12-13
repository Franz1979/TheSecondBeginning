class_name ChiefRevoltRiteRules
extends SocialRiteRules

# Rivolta contro il capo (2026-12-12, richiesta utente — passo R2): il raduno sotto la Capanna del capo che parte da solo
# quando più della metà del villaggio è delusa (ChiefRevoltService), mai ordinabile (RiteService.is_scheduled_only).
# Convocati solo i delusi e i fedeli (ChiefRevoltService.is_convoked); attesa massima SocialRiteRules.wait_days, poi la
# rissa (feast_days) con chi c'è. Alla fine: ferite, coesione persa, il capo cacciato dal villaggio.

@export_group("Riot")
# Probabilità di una ferita (wound_condition_id) per ogni adulto presente alla rissa, il capo compreso.
@export var wound_chance: float = 0.2
@export var wound_condition_id: String = "laceration"
# Coesione persa dal villaggio con la cacciata.
@export var cohesion_loss: float = 3.0
