class_name PoliticalRiteRules
extends SocialRiteRules

# Riunioni politiche (2026-10-26, richiesta utente — consiglio degli anziani, poi l'assemblea): riti politici al Cerchio del
# consiglio. Ai campi comuni dei riti sociali (raduno, attesa, durata, felicità e socialità, coesione) aggiunge l'Autorità
# dell'edificio, il valore politico del villaggio e la leadership, calcolati da PoliticalRiteService. Chi guida
# (organizzatore) ha almeno RiteRules.min_skill di leadership (RiteService.can_celebrate col tipo POLITICAL). Solo su
# ordine dal pannello (idle_cooldown_days 0): con il Capo villaggio si potranno programmare.

# Solo dove l'edificio è il centro del villaggio (Village.center_building_id).
@export var requires_village_center: bool = true
# Solo in un villaggio con un capo (Village.has_chief, 2026-12-08: l'assemblea arriva con il Capo villaggio).
@export var requires_village_chief: bool = false
# Giorni minimi tra la fine di questo rito su un edificio e il suo ordine successivo, anche a mano (Building.last_rite_end_day).
@export var min_days_between: int = 30
# Leadership guadagnata a fine rito (interi, regola delle skill).
@export var leadership_gain_organizer: float = 1.0
# Ai partecipanti niente (2026-11-16, richiesta utente: la Leadership cresce solo a chi guida).
@export var leadership_gain_participant: float = 0.0
# Fiducia nel capo data a ogni presente, chi guida compreso (2026-10-26, gran consiglio). Dal 2026-12-12 (Gran consiglio
# annuale) fissa, senza il fattore della leadership di chi guida; `loyalty_gain_absent` a chi non c'era (capo escluso).
@export var loyalty_gain: float = 0.0
@export var loyalty_gain_absent: float = 0.0
# Presenti che servono (2026-12-12, Gran consiglio annuale): almeno questa quota degli adulti del villaggio, mai meno di
# min_participants. 0 = solo min_participants.
@export var min_participants_adult_share: float = 0.0
# Autorità dell'edificio (punti di influenza POLITICAL): base + per partecipante presente, chi guida escluso.
@export var influence_points_base: float = 5.0
@export var influence_points_per_participant: float = 1.0
# Valore politico del villaggio (Village.add_influence_value), come la cultura per la lezione.
@export var village_political_gain: float = 1.0
@export var village_political_gain_per_participant: float = 0.2

@export_group("Quarrel")
# Lite (2026-10-26, richiesta utente — solo il gran consiglio): tirata a fine riunione, o va bene o va male, niente esiti
# intermedi. Dal 2026-12-12 (Gran consiglio annuale) probabilità = base + peso × quota di presenti scontenti (felicità sotto
# metà del massimo) + extra se la coesione del villaggio è sotto soglia + fattore fiducia − fattore leadership − sconto se
# guida il capo, tra 0 e il massimo.
#   Fattore fiducia (fiducia media dei presenti, capo escluso): sotto trust_low fino a +trust_low_max (a fiducia 0); tra
#   trust_low e trust_high neutro; sopra trust_high fino a −trust_high_max (a fiducia piena).
#   Fattore leadership di chi guida: lineare fino a leadership_mid_reduction a leadership_mid_skill, poi fino a
#   leadership_max_reduction a SKILL_MAX.
# Base 0 = la riunione non litiga mai (consiglio degli anziani).
@export var quarrel_base_chance: float = 0.0
@export var quarrel_unhappy_weight: float = 0.5
@export var quarrel_low_cohesion_threshold: float = 25.0
@export var quarrel_low_cohesion_chance: float = 0.1
@export var quarrel_trust_low: float = 0.5
@export var quarrel_trust_low_max: float = 0.3
@export var quarrel_trust_high: float = 0.75
@export var quarrel_trust_high_max: float = 0.1
@export var quarrel_leadership_mid_skill: float = 500.0
@export var quarrel_leadership_mid_reduction: float = 0.3
@export var quarrel_leadership_max_reduction: float = 0.4
@export var quarrel_chief_leads_reduction: float = 0.05
@export var quarrel_max_chance: float = 0.8
# Effetti della lite: niente Autorità, valore politico, leadership né coesione positiva; lealtà persa dai presenti
# scontenti (gli altri non guadagnano nulla) e coesione del villaggio in calo.
@export var quarrel_loyalty_loss_unhappy: float = 25.0
@export var quarrel_cohesion_loss: float = 0.3
# Gran consiglio convocato (2026-12-13, "Convoca adesso"): la lite è la proposta bocciata e costa fiducia a TUTTI gli
# abitanti con la fiducia attiva, capo escluso (0 = nessuno), oltre a quella degli scontenti.
@export var quarrel_loyalty_loss_all: float = 0.0

@export_group("Skipped")
# Rito saltato (2026-10-26, richiesta utente): attesa scaduta senza il minimo di partecipanti — non l'annullo con la X.
# Coesione persa dal villaggio e lealtà persa da tutti i suoi abitanti (solo dopo il battesimo, VillageService.
# is_loyalty_active). L'attesa tra due ordini (min_days_between) non parte: si può riprovare subito.
@export var skip_cohesion_loss: float = 0.0
@export var skip_loyalty_loss: float = 0.0

@export_group("Convoked")
# Gran consiglio convocato (2026-12-13, CouncilMotiveService): Leadership data al capo (non a chi guida) se la proposta
# è approvata; assenza per sfiducia alla convocazione: chi ha la fiducia nel capo sotto distrust_absence_threshold
# (quota di max_loyalty) non viene con probabilità che sale fino a distrust_absence_max a fiducia zero. 0 = spento.
@export var leadership_gain_chief: float = 0.0
@export var distrust_absence_threshold: float = 0.0
@export var distrust_absence_max: float = 0.0
