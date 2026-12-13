class_name NotificationTypes

# Single source of truth per i tipi di popup di notifica in-game — stesso ruolo di GameTypes.gd/
# HumanTypes.gd per i rispettivi domini, ma per il sistema di notifiche UI (NotificationPopup).
# Solo DEATH per ora (richiesta utente, 2026-09-05, step "sistema minimo di popup"): nessun altro
# case ipotetico aggiunto in anticipo — il sistema (enum + coda + persistenza del flag di
# visibilità) è già strutturato per accoglierne altri quando arriveranno (es. nascite, eventi
# naturali rilevanti), senza dover toccare NotificationPopup stesso.
enum NotificationPopupType {
	DEATH,
	# Effetto nato-morto (2026-09-06) — riusato SIA per una nascita riuscita SIA per un nato-morto
	# (testi diversi, stesso tipo/stile di popup): non serve un terzo valore, il tipo qui distingue
	# la CATEGORIA dell'evento (nascita, in senso lato) per un futuro uso stilistico (icona/colore
	# diverso da DEATH), non l'esito interno alla categoria.
	BIRTH,
	# Sblocco Idea (2026-09-07, richiesta utente) — riusa lo STESSO NotificationPopup/gate
	# UserOptions.show_notification_popups di morte/nascita (vedi GameScene._on_idea_completed),
	# non un sistema di avvisi separato: si disattiva insieme agli altri da Opzioni.
	# NON PIÙ USATO dal 2026-09-28: l'idea completata va nel DiscoveryPopup (vedi GameScene._on_idea_completed).
	# Lasciato al suo posto per non spostare i valori successivi.
	IDEA_COMPLETED,
	# Decadimento risorsa (2026-09-09, richiesta utente, Step 3 decadimento) — una risorsa
	# trasportata/stoccata ha raggiunto decay_fraction >= 1.0 ed è stata rimossa (zaino individuo o
	# storage edificio, vedi ResourceDecayService) — stesso gate/stesso meccanismo di morte/nascita/
	# idea, riusato per il quarto caso d'uso invece di un sistema di avvisi a parte.
	RESOURCE_DECAYED,
	# Cantiere bloccato per mancanza di materiale da costruzione (2026-09-14, richiesta utente) —
	# PRIMO tipo con uno STILE VISIVO DIVERSO dagli altri (sfondo giallo/triangolo invece del
	# pannello scuro di default — vedi NotificationPopup._show_next), non solo una categoria per un
	# futuro uso stilistico mai arrivato come per BIRTH sopra: un avviso di blocco deve leggersi
	# come "attenzione", non come un evento normale della simulazione.
	MATERIAL_NEEDED,
	# Un individuo ha finito le provviste e comincia a consumare la riserva corporea (2026-09-19, richiesta
	# utente) - stesso stile "alert" giallo di MATERIAL_NEEDED (vedi NotificationPopup._show_next).
	BODY_RESERVE_IN_USE,
	# Task non partita per mancanza di attrezzi (2026-09-25, richiesta utente — ToolGateService):
	# attrezzo assente, oppure cintura piena. Stesso stile "alert" giallo di MATERIAL_NEEDED.
	TOOL_REQUIRED,
	# Comando rifiutato perché l'individuo non è idoneo (2026-09-26, richiesta utente): troppo giovane,
	# fascia d'età non ammessa, stamina insufficiente — vedi HumanIndividual.get_assign_rejection_reason.
	# Aggiunto IN CODA. Stesso stile "alert" giallo di TOOL_REQUIRED.
	TASK_REJECTED,
	# Evento casuale (2026-09-26, richiesta utente — gameplay/events/): stile di default, non di allarme, come le
	# nascite. Aggiunto IN CODA.
	RANDOM_EVENT,
	# Il raggio religioso di un edificio sale o scende di livello (2026-10-03, richiesta utente — punti e soglie,
	# InfluenceService): stile di default. Aggiunto IN CODA.
	INFLUENCE_LEVEL_CHANGED,
	# Essiccazione (2026-10-03, essiccazione passo 5): prodotto pronto (stile di default) e postazione di lavorazione
	# piena con ripiego sul magazzino (stile "alert" giallo; prima DRYING_RACK_FULL, stesso valore, ora vale anche per
	# l'affumicatoio). Aggiunti IN CODA.
	AUTO_PROGRESS_COMPLETED,
	PROCESSING_STATION_FULL,
	# Crollo di un edificio a Integrità zero (2026-10-10, richiesta utente): "Crollo: <edificio>" o, senza macerie,
	# "Edificio perso: <edificio>". Stile di default. Aggiunto IN CODA.
	BUILDING_COLLAPSED,
	# Sfratto da una casa danneggiata (2026-10-10, effetti dello stato "Danneggiato" — passo 5): "<edificio> danneggiato:
	# N individui senza casa". Stile di default. Aggiunto IN CODA.
	HOUSE_EVICTION,
	# Villaggio fondato, centro ripristinato o perso (2026-10-12, passo 2 Folk/Village — VillageService). Stile di
	# default. Aggiunto IN CODA.
	VILLAGE_CENTER_CHANGED,
	# Condizione di salute passata in convalescenza o guarita (2026-10-25, HealthConditionService). Stile di default.
	# Aggiunto IN CODA.
	HEALTH_CONDITION_CHANGED,
	# Esito di una riunione politica (2026-10-26, gran consiglio riuscito o finito in lite). Stile di default. Aggiunto IN CODA.
	POLITICAL_RITE_OUTCOME,
	# Animali selvatici in visita che attaccano una persona (2026-10-30, lupi L4). Stile "pericolo" (dal 2026-12-03; prima "alert"). Aggiunto IN CODA.
	WILD_ANIMAL_ATTACK,
	# Branco scacciato da un gruppo di persone (lupi L6.1, 2026-10-30, WildAnimalVisitService._on_driven_off). Stile di
	# default. Aggiunto IN CODA.
	WILD_ANIMAL_DRIVEN_OFF,
	# Acqua nel corpo (e nell'otre) finita: comincia la disidratazione (2026-10-30, ThirstService). Stile "alert" giallo,
	# come BODY_RESERVE_IN_USE per la fame. Aggiunto IN CODA.
	THIRST_ZERO,
	# Cosa sta succedendo col branco in visita (2026-11-01, WildAnimalVisitService._notify_group): prima visita, si abitua,
	# cacciato, ucciso. Stile di default. Aggiunto IN CODA.
	WILD_ANIMAL_GROUP_NEWS,
	# Edificio dei pensieri troppo lontano dall'acqua, senza otre (2026-11-01, ThirstService.check_thought_building_water).
	# Stile "alert" giallo. Aggiunto IN CODA.
	THOUGHT_BUILDING_FAR_FROM_WATER,
	# Specie da addomesticare scoperta (2026-11-12, primo animale vivo in tettoia): stile di default. Aggiunto IN CODA.
	DOMESTIC_SPECIES_DISCOVERED,
	# Qualcuno ha visto un edificio in fiamme e grida l'allarme (2026-11-28, BuildingFireService). Stile "pericolo" (dal 2026-12-03; prima "alert").
	# Aggiunto IN CODA.
	BUILDING_FIRE,
	# Esito di un incendio spento (2026-11-28, passo 2b): Integrità e merci perse. Stile di default. Aggiunto IN CODA.
	# (Il crollo per incendio usa BUILDING_COLLAPSED con il testo notification_building_burned_down.)
	BUILDING_FIRE_OUTCOME,
	# Carovana dei mercanti ferma allo Spiazzo delle feste (2026-11-29, MerchantVisitService.tick). Stile "arrivi"
	# (NotificationPopup.VISIT_TYPES, 2026-11-29 richiesta utente: più vistoso di quello normale).
	MERCHANTS_ARRIVED,
	# Banda ferma a distanza dal villaggio (2026-12-01, BandVisitService.tick). Stile "arrivi". Aggiunto IN CODA.
	BAND_ARRIVED,
	# La banda attacca a fine sosta (2026-12-03, BandVisitService.tick: per ora solo l'avviso, la razzia verrà dopo).
	# Stile "pericolo" (rosso, NotificationPopup.DANGER_TYPES, dal 2026-12-03; prima "alert" giallo). Aggiunto IN CODA.
	BAND_ATTACK,
	# La banda fugge col bottino della razzia (2026-12-03, BandVisitService.tick). Stile "arrivi" (era "alert"). Aggiunto IN CODA.
	BAND_RAID_LOOT,
	# La banda se ne va senza attaccare (2026-12-03, BandVisitService.tick). Stile "arrivi". Aggiunto IN CODA.
	BAND_LEFT,
	# La banda attacca ma non trova niente da prendere e se ne va (2026-12-03, BandVisitService.tick). Stile "arrivi"
	# come l'arrivo della banda (richiesta utente). Aggiunto IN CODA.
	BAND_RAID_NOTHING,
	# Mercanti o famiglia fermi davanti a un ostacolo che chiude la meta o l'uscita (2026-12-05, richiesta utente: nessuno
	# attraversa gli ostacoli, va aperto il cancello — VisitorService.tick_blocked). Stile "alert" giallo. Aggiunto IN CODA.
	VISITORS_BLOCKED,
	# Mercanti o famiglia che rinunciano dopo l'attesa massima davanti al cancello chiuso e se ne vanno (2026-12-05,
	# VisitorService.tick_blocked). Stile "arrivi". Aggiunto IN CODA.
	VISITORS_GAVE_UP,
	# La banda è arrivata al varco nelle mura (2026-12-06, passo 2a — BandBreachService): sfonda il cancello o la palizzata,
	# o scavalca il vallo. Stile "pericolo" (NotificationPopup.DANGER_TYPES). Aggiunto IN CODA.
	BAND_BREACH,
	# La banda rinuncia davanti alle mura e se ne va a mani vuote (2026-12-06, passo 2c). Stile "arrivi" come gli altri
	# esiti della banda. Aggiunto IN CODA.
	BAND_REPELLED,
	# Esito del cielo a fine Veglia delle stelle (2026-12-07, passo 2c.1 — StarVigilService.on_finished): stelle viste,
	# stella scorta dalla guida tra le nuvole, cielo coperto. Stile normale (notizia, nessuna azione richiesta). Aggiunto IN CODA.
	STAR_VIGIL_OUTCOME,
	# I mercanti ripartono con l'accordo aperto: le merci non sono arrivate in tempo e l'accordo sfuma (2026-12-07, richiesta
	# utente — MerchantVisitService.tick). Stile "arrivi" (com'è andata la visita). Aggiunto IN CODA.
	MERCHANT_DEAL_EXPIRED,
	# Nuovo capo del villaggio eletto (2026-12-09, Capo villaggio passo 3c — ChiefElectionService.elect). Stile normale
	# (notizia). Aggiunto IN CODA.
	CHIEF_ELECTED,
	# Il capo del villaggio non c'è più: niente capo, fiducia ferma, nuova elezione (2026-12-09, passo 3d —
	# ChiefElectionService._check_chief_gone). Stile "problema" giallo. Aggiunto IN CODA.
	CHIEF_GONE,
	# Scambio coi mercanti concluso: tutto consegnato, le merci comprate sono del villaggio, i mercanti ripartono
	# (2026-12-12, richiesta utente — MerchantVisitService._complete_trade). Stile "arrivi". Aggiunto IN CODA.
	MERCHANT_DEAL_DONE,
	# Il villaggio è scontento del capo: un terzo dei delusi, la rivolta si avvicina (2026-12-12, richiesta utente —
	# ChiefRevoltService). Stile "problema" giallo. Aggiunto IN CODA.
	CHIEF_DISCONTENT,
	# Il popolo ha cacciato il capo (2026-12-12, rivolta passo R2 — ChiefRevoltService._expel). Stile "pericolo" rosso.
	# Aggiunto IN CODA.
	CHIEF_EXPELLED,
	# Veglia delle stelle saltata con la stagione spuntata (2026-12-12, passo 2c.2 — StarVigilService._skip_with_penalty): il
	# villaggio perde fede e coesione. Stile "problema" giallo. Aggiunto IN CODA.
	STAR_VIGIL_SKIPPED,
	# Coesione bassa (2026-12-12, CohesionDepartureService): il villaggio si sta sfaldando (sotto 25) o qualcuno partirà al
	# cambio di stagione (sotto 15). Stile "problema" giallo. Aggiunto IN CODA.
	COHESION_LOW,
	# Un nucleo ha lasciato il villaggio per la coesione bassa (2026-12-12). Stile "pericolo" rosso. Aggiunto IN CODA.
	FAMILY_LEFT_VILLAGE,
}

# Bersaglio di un avviso (2026-12-04, richiesta utente): cliccando l'avviso mentre è a schermo la telecamera ci va
# (GameScene._center_on_notification_target). Un gruppo di visitatori o un abitante sono ricordati per id e cercati al
# clic (si muovono); un punto fisso è macrocella + microcella. Se la cosa non c'è più il clic non fa nulla.
static func target_party(party_id: int) -> Dictionary:
	return {"party_id": party_id}


static func target_individual(individual_id: int) -> Dictionary:
	return {"individual_id": individual_id}


static func target_point(macro_coords: Vector2i, micro: Vector2) -> Dictionary:
	return {"macro": macro_coords, "micro": micro}


static func target_building(building: Building) -> Dictionary:
	if building == null:
		return {}
	return target_point(Vector2i(building.macro_x, building.macro_y), BuildingFootprint.center_micro(building))
