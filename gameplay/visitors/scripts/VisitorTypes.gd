class_name VisitorTypes
extends RefCounted

# Enum dei gruppi di visitatori (2026-09-27, richiesta utente — infrastruttura dei visitatori). Vedi
# VisitorParty/VisitorService.

# Tipo del gruppo. MIGRANTS (2026-09-27, ex TEST, stesso valore 0: i salvataggi con il vecchio gruppo di prova
# si ricaricano come migranti) è chi chiede di unirsi al villaggio, es. l'evento family_arrival; mercanti e
# predoni arriveranno come valori nuovi, con lo stesso meccanismo.
# MERCHANTS (2026-11-29, richiesta utente — evento merchant_visit): due mercanti col travois e i loro schiavi col
# fagotto, che vanno allo Spiazzo delle feste, ci restano qualche giorno (MerchantVisitService) e ripartono.
# BAND (2026-12-01, richiesta utente — filone militare, passo 1a, evento band_visit): uomini giovani armati che si fermano a
# distanza dal villaggio qualche giorno (BandVisitService) e ripartono. Per ora non fanno altro.
enum PartyType {
	MIGRANTS,
	MERCHANTS,
	BAND,
}

# Fase dell'episodio: in arrivo (cammina dal bordo verso la destinazione), in attesa di decisione (fermo vicino al
# centro, i migranti), in partenza (cammina verso il bordo e sparisce). STAYING (2026-11-29, in coda: i valori salvati
# restano validi): fermo alla destinazione senza decisione del giocatore, finché non riparte da solo (i mercanti).
enum Phase {
	ARRIVING,
	AWAITING_DECISION,
	LEAVING,
	STAYING,
	# Banda in razzia (2026-12-03, BandRaidService): ognuno corre al suo magazzino e prende un carico. In coda.
	RAIDING,
}

# Ruolo del membro nel gruppo (2026-11-29, in coda). MERCHANT e SLAVE trainano un travois carico; SLAVE veste abiti di
# recupero. BAND_MEMBER (2026-12-01): uomo della banda, con un'arma ("weapon" nel membro) e la tinta della banda.
enum MemberRole {
	ADULT,
	CHILD,
	MERCHANT,
	SLAVE,
	BAND_MEMBER,
}


# Fame della banda (2026-12-03, richiesta utente — filone militare): tirata all'arrivo secondo la stagione
# (BandVisitEvent.HUNGER_BY_SEASON), fissa per tutta la sosta, salvata (VisitorParty.band_hunger).
enum BandHunger { FED, HUNGRY, DESPERATE }
# Atteggiamento della banda a parole (2026-12-03, richiesta utente — prima "umore"): fascia del punteggio
# VisitorParty.band_attitude (BandVisitService.attitude_tier). Decide la frase e il volto della finestra e la distanza di
# fermata; l'attacco a fine sosta guarda il punteggio.
enum BandAttitude { CURIOUS, WARY, HOSTILE }
# Indole della banda (2026-12-03, richiesta utente): la sua natura, tirata a caso all'arrivo (BandVisitEvent.roll_nature),
# fissa, salvata (VisitorParty.band_nature); entra nell'atteggiamento.
enum BandNature { PEACEFUL, NEUTRAL, WARLIKE }
# Esito della visita della banda (2026-12-03, richiesta utente — resoconto nella finestra mentre se ne va): NONE finché è
# qui; poi in pace, razzia riuscita, razzia a mani vuote (magazzini svuotati da altri prima), niente da prendere. Con la
# difesa verranno respinti/sconfitti, in coda. Salvato (VisitorParty.band_outcome).
# REPELLED_BY_WALLS (2026-12-06, passo 2c — BandBreachService): finita la pazienza davanti alle mura, se ne vanno a mani
# vuote. In coda.
# REPELLED_BY_SHOW (2026-12-12, Mostrati in forze passo 3 — BandShowForceService): fuggita davanti allo schieramento.
# In coda.
enum BandOutcome { NONE, LEFT_IN_PEACE, RAID_SUCCESS, RAID_EMPTY, NOTHING_TO_TAKE, REPELLED_BY_WALLS, PAID, REPELLED_BY_FIGHT,
	REPELLED_BY_SHOW }
