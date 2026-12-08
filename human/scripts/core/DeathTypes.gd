class_name DeathTypes

# Single source of truth per le cause di morte umana — stesso ruolo/stile di NotificationTypes.gd,
# ma per il log eventi grezzo (vedi GameData.death_events, Step 8 del piano mortalità, 2026-09-05).
# OLD_AGE (vedi HumanMortalityIndividualService, mortalità età-dipendente reale) e MURDER (Step 9,
# 2026-09-05: morte immediata forzata da un bottone di debug "Kill" su un individuo selezionato —
# non un vero sistema di omicidio/conflitto, solo il nome di causa più onesto per una morte
# non-naturale forzata a scopo di test) — pensato per crescere ulteriormente quando arriveranno
# starvation/malattie/predazione.
enum DeathCause {
	OLD_AGE,
	MURDER,
	# Effetto morte materna (2026-09-06) — tiro "sopravvivenza madre" fallito al parto (vedi
	# HumanBirthIndividualService._roll_childbirth_survival), completamente slegato dall'esito del
	# tiro sopravvivenza figlio (i due restano indipendenti, come già impostato).
	CHILDBIRTH,
	# STARVATION (morte per fame) e ILLNESS (malattia) (2026-09-19, richiesta utente) - AGGIUNTE IN CODA:
	# il valore numerico e' persistito (death_events[].cause, HumanIndividual.scheduled_death_cause), mai
	# riordinare/inserire in mezzo. STARVATION e' generata da GameTimeService._apply_daily_starvation
	# (body_calories a 0 per STARVATION_DAYS giorni, o INFANT orfano per lo stesso numero di giorni);
	# ILLNESS non e' ancora generata da nessun sistema. Le statistiche (StatisticsPanel itera l'enum) e i
	# popup di morte (chiave tr "death_cause_<nome minuscolo>") le registrano.
	STARVATION,
	ILLNESS,
	# Ferite (2026-10-25, richiesta utente): salute a 0 con solo ferite tra le condizioni (HealthConditionService.death_cause).
	WOUNDS,
	# Sete (2026-10-30, richiesta utente): ThirstService.DEHYDRATION_DAYS giorni con l'acqua nel corpo a zero
	# (ThirstService.apply_drain, morte immediata da GameSimulation.tick_frame).
	DEHYDRATION,
	# Rapimento (2026-12-06, richiesta utente — razzia della banda, BandRaidService.try_kidnap): la persona lascia il
	# villaggio viva, portata via dalla banda. Stessa uscita della morte (GameTimeService._kill_individual: famiglia,
	# casa, lavori, felicità) ma senza corpo e senza il popup di morte (l'avviso è della banda).
	KIDNAPPED,
	# Ucciso in combattimento (2026-12-07, richiesta utente — CombatService.kill_villager): salute a 0 per un colpo.
	KILLED_IN_COMBAT,
}
