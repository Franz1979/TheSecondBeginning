class_name VisitorTypes
extends RefCounted

# Enum dei gruppi di visitatori (2026-09-27, richiesta utente — infrastruttura dei visitatori). Vedi
# VisitorParty/VisitorService.

# Tipo del gruppo. MIGRANTS (2026-09-27, ex TEST, stesso valore 0: i salvataggi con il vecchio gruppo di prova
# si ricaricano come migranti) è chi chiede di unirsi al villaggio, es. l'evento family_arrival; mercanti e
# predoni arriveranno come valori nuovi, con lo stesso meccanismo.
# MERCHANTS (2026-11-29, richiesta utente — evento merchant_visit): due mercanti col travois e i loro schiavi col
# fagotto, che vanno allo Spiazzo delle feste, ci restano qualche giorno (MerchantVisitService) e ripartono.
enum PartyType {
	MIGRANTS,
	MERCHANTS,
}

# Fase dell'episodio: in arrivo (cammina dal bordo verso la destinazione), in attesa di decisione (fermo vicino al
# centro, i migranti), in partenza (cammina verso il bordo e sparisce). STAYING (2026-11-29, in coda: i valori salvati
# restano validi): fermo alla destinazione senza decisione del giocatore, finché non riparte da solo (i mercanti).
enum Phase {
	ARRIVING,
	AWAITING_DECISION,
	LEAVING,
	STAYING,
}

# Ruolo del membro nel gruppo. MERCHANT traina un travois carico, SLAVE porta un fagotto in spalla e veste abiti di
# recupero (2026-11-29, in coda).
enum MemberRole {
	ADULT,
	CHILD,
	MERCHANT,
	SLAVE,
}
