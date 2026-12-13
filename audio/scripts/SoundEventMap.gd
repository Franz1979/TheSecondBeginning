class_name SoundEventMap
extends RefCounted

# Tabella evento di gioco -> id sonoro (2026-09-26, richiesta utente — banchi sonori). È l'UNICO posto da
# modificare per dare un suono a un evento: il codice di gioco chiama AudioManager.play_event(evento) con
# una delle chiavi qui sotto e non conosce mai gli id dei file. Gli id devono esistere in un banco
# (audio/banks/*.tres); un id assente produce un solo push_warning da AudioManager, nessun crash.
#
# Per aggiungere un evento: una riga qui (evento -> id), e la chiamata AudioManager.play_event nel punto
# del codice in cui l'evento avviene.

const EVENTS: Dictionary = {
	# Interfaccia
	&"ui_click": &"ui_click",
	&"ui_selection": &"ui_select",
	# Riga nuova nella campanella "In sospeso" (2026-10-08, GameScene.pending_entry_added).
	&"pending_entry_added": &"bell",
	# Mondo
	# Thoughts (2026-10-08): file nuovo thought.wav al posto di idea_spark.wav, che non c'è più.
	&"idea_completed": &"thought",
	# Richiamo del coordinatore (2026-10-09, GameScene.coordinator_called): "hey" alla sua posizione.
	&"coordinator_call": &"hey",
	# Talk (2026-10-13, GameScene.talk_sound_requested): chi chiama, chi risponde, poi uno a testa a inizio conversazione.
	&"talk_call": &"hey_2",
	&"talk_answer": &"yeah",
	&"talk_caller": &"talk_1",
	&"talk_partner": &"talk_2",
	# Inizio di un rito sociale (2026-10-14, SocialRiteRules.start_sound_id): evento "social_rite_started:<id>".
	&"social_rite_started:paleolithic_banquet": &"paleolithic_banquet",
	# Lezione al Ceppo dell'insegnamento (2026-10-16).
	&"social_rite_started:oral_lesson": &"lesson",
	# Veglia delle stelle (2026-10-29): coro all'inizio, richiamo della guida alla chiamata (StarVigilService).
	&"social_rite_started:star_vigil": &"chorus_for_stars_fest",
	&"star_vigil_call": &"call_for_stars_fest",
	# Rivolta contro il capo (2026-12-12): la rissa sotto la Capanna del capo (ChiefRevoltService).
	&"social_rite_started:riot": &"riots",
	# Mostrati in forze (2026-12-12): grido di guerra all'inizio dello schieramento.
	&"social_rite_started:show_force": &"war_cry",
	# Corteo e acclamazione del nuovo capo (2026-12-13, ChiefProcessionService): grida di festa alla partenza e all'arrivo.
	&"social_rite_started:chief_acclaim": &"crowd_cheering",
	# Richiamo di caccia su una preda grossa ferita (2026-11-11, HuntCallService): fischio con le dita.
	&"hunt_call": &"finger_whistle",
	# Spinta verso le fosse (2026-11-14, PitDriveAction): grido di chi spaventa la mandria.
	&"pit_drive_shout": &"hunt_shout",
	&"fire_alarm": &"fire_alarm",
	# Chi scappa dai razziatori (2026-12-04, BandRaidService.scare_villagers): urlo di panico.
	&"raid_panic": &"panic_scream",
	# Arrivo di un gruppo di animali selvatici in visita (2026-10-28, lupi L1): evento "wild_animal_arrived:<specie>".
	&"wild_animal_arrived:wolf": &"wolf_howl",
	# Carovana dei mercanti arrivata allo Spiazzo delle feste (2026-11-29): merchants_1; merchants_2 ("merchants_talk") servirà alla trattativa.
	&"merchants_arrived": &"merchants",
	# Banda ferma vicino al villaggio (2026-12-01, BandVisitService): band_call, grido per attirare l'attenzione.
	&"band_arrived": &"band_call",
	# Trattativa coi mercanti (2026-11-29, MerchantNegotiateAction): merchants_2, posizionale.
	&"merchants_talk": &"merchants_talk",
	# Inizio della carica di un gruppo in visita (2026-10-30, lupi L4): evento "wild_animal_charged:<specie>".
	&"wild_animal_charged:wolf": &"wolf_attack",
	# Animale domestico cliccato o entrato nell'inquadratura (2026-11-03, cane passo 3): evento "domestic_animal_call:<specie>".
	&"domestic_animal_call:dog": &"dog_bark",
	# Uccisione ordinata con Macella (2026-11-04): solo il verso della specie, evento "domestic_animal_slaughtered:<specie>";
	# specie assente = nessun suono. La macellazione della carcassa non ha suono.
	&"domestic_animal_slaughtered:dog": &"dog_yelp",
	# Abbaio d'allarme verso un branco in visita (2026-11-06, cane passo 8.1): evento "domestic_animal_alarm:<specie>".
	&"domestic_animal_alarm:dog": &"dog_defense",
	# Tettoia delle gabbie cliccata con animali dentro (2026-11-12): verso della specie tenuta, evento
	# "kept_animals_call:<specie domestica>"; specie senza riga = nessun suono.
	&"kept_animals_call:chicken": &"chicken",
	&"kept_animals_call:domestic_rabbit": &"rabbit",
	# Animali grossi (2026-11-28): stesso verso nel recinto, nella stalla e da liberi (inquadrati o cliccati).
	&"kept_animals_call:goat": &"goat",
	&"domestic_animal_call:goat": &"goat",
	&"kept_animals_call:sheep": &"sheep",
	&"domestic_animal_call:sheep": &"sheep",
	&"kept_animals_call:pig": &"pig",
	&"domestic_animal_call:pig": &"pig",
	&"kept_animals_call:donkey": &"donkey",
	&"domestic_animal_call:donkey": &"donkey",
	&"kept_animals_call:horse": &"horse",
	&"domestic_animal_call:horse": &"horse",
	# Il bue nel gioco è "cattle"; il suono si chiama "cow" come i file.
	&"kept_animals_call:cattle": &"cow",
	&"domestic_animal_call:cattle": &"cow",
	# Branco scacciato da un gruppo di persone (2026-10-30, lupi L6.1): grido di guerra di chi lo scaccia.
	&"wild_animal_driven_off": &"war_cry",
	# Suono predefinito dei riti completati (2026-10-04, richiesta utente — prima church_bell, che resta nel banco per
	# usi futuri): quello di una ricetta con RiteRules.completion_sound_id vuoto.
	&"rite_completed": &"rite_paleolithic",
	# Suoni di rito scelti dalla ricetta (RiteRules.completion_sound_id, 2026-10-04): evento "rite_completed:<id>".
	&"rite_completed:funeral_paleolithic": &"funeral_paleolithic",
}


# Id sonoro dell'evento, &"" se l'evento non è in tabella.
static func get_sound_id(event: StringName) -> StringName:
	return EVENTS.get(event, &"")
