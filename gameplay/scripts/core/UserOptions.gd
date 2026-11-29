extends Node

# Opzioni PERSISTENTI TRA PARTITE DIVERSE (richiesta utente, 2026-09-05) — deliberatamente
# separato sia da GameData (per-partita, dentro il save JSON: sopravvive a save/load ma è legato a
# QUELLA partita) sia da GameSettings (di sola sessione, mai scritto su disco: sparisce alla
# chiusura del gioco). Queste sono preferenze dell'UTILIZZATORE/installazione — valgono per
# qualunque partita si apra, non vanno riselezionate per ogni save (stesso principio già seguito
# per lingua/notifiche in altri progetti: un giocatore che disattiva i popup li vuole disattivati
# sempre, non solo in un save specifico).
#
# Persistito in user://options.cfg tramite ConfigFile — lo strumento nativo di Godot per poche
# impostazioni chiave-valore persistenti tra riavvii, pensato esattamente per questo caso d'uso
# (risoluzione schermo, keybinding, lingua, ecc.) — non serve la macchina di save/load completa
# già usata per le partite (GameSaveService/GameLoadService restano intatti, mai toccati da qui).
#
# Nessun menu Options reale ancora — solo il dato e la persistenza, pronti per quando arriverà una
# UI vera per cambiarli (save_to_disk() già pubblico per quel momento).

const OPTIONS_FILE_PATH := "user://options.cfg"
const SECTION := "options"
const IT_TRANSLATION_PATH := "res://translations/strings.it.translation"
# Aggiunto insieme a translations/strings.en.csv (richiesta utente, 2026-09-06) — prima ENGLISH
# era un placeholder puro (vedi apply_language sotto), caricava silenziosamente l'IT come tutte le
# altre lingue non ancora reali.
# strings.en.en.translation (2026-11-21): è il nome che Godot dà all'importazione di strings.en.csv (nome del file +
# lingua della colonna, vedi strings.en.csv.import); col vecchio strings.en.translation, che non esiste, l'inglese non si caricava.
const EN_TRANSLATION_PATH := "res://translations/strings.en.en.translation"

var show_notification_popups: bool = true
# Spiegazioni delle scoperte nel DiscoveryPopup (2026-09-28, richiesta utente) — indipendente da
# show_notification_popups: spento, il popup mostra solo le parti "notifica" (es. idea completata e sblocchi).
var show_discovery_hints: bool = true
# Consigli strategici (2026-11-27, richiesta utente — StrategicHintService/StrategicHintPanel): riquadro in alto a sinistra.
var show_strategic_hints: bool = true
# SettingsTypes.Language — NONE (default, richiesta utente 2026-09-05: NON forzare ITALIAN come
# default di questo campo) = nessuna lingua forzata, si usa il comportamento tr() di default
# (locale di sistema + fallback di progetto, vedi project.godot). Che oggi questo mostri comunque
# l'italiano è un effetto del fallback di progetto (locale/fallback="it", unica traduzione reale
# presente), non di questo campo — resta NONE finché l'utente non sceglie esplicitamente una
# lingua dal menu Opzioni. Nessuna logica di cambio lingua reale collegata a questo campo ancora
# (arriverà con l'Options vera).
var language: SettingsTypes.Language = SettingsTypes.Language.NONE

# Preselezione del dialog di raccolta (2026-09-20, richiesta utente, zaino multi-risorsa): quale voce del menu
# Tutto / categoria / risorsa e' preselezionata quando si apre il PickupChoiceDialog. Tre campi:
#   - pickup_default_kind: PickUpAction.CriterionKind (ALL = "Tutto", il default; CATEGORY; NAME = una risorsa);
#   - pickup_default_category: SecondaryResourceTypes.Category come int (solo con CATEGORY, altrimenti -1);
#   - pickup_default_resource: nome della risorsa (solo con NAME, altrimenti "").
# Se la voce non e' presente nella microcella il dialog ripiega risalendo (categoria, poi "Tutto") — vedi
# PickupChoiceDialog._resolve_default_index. Letto da GameScene tramite get_pickup_default_choice().
var pickup_default_kind: int = PickUpAction.CriterionKind.ALL
var pickup_default_category: int = -1
var pickup_default_resource: String = ""
# Ripetizione automatica di raccolta E trasporto (2026-09-20, richiesta utente; era solo "pickup"): default del
# flag "Ripeti fino a TaskRepeatRules.MAX_TRIPS viaggi" dei dialog di raccolta e di trasporto. Vale anche quando il
# dialog di raccolta non compare (cella con una sola risorsa). Chiave in options.cfg: "repeat_default" (con lettura
# di ripiego della vecchia "pickup_repeat_default").
var repeat_default: bool = false
# Consegna al magazzino dopo la produzione (2026-09-26, richiesta utente): default della spunta "Consegna al
# magazzino" del pannello di produzione. Chiave in options.cfg: "production_delivery_default".
var production_delivery_default: bool = true
# Suono degli avvisi della campanella (2026-10-08): accesa = la "bell" suona quando compare una riga nuova in "In
# sospeso" (AudioEventListener). Spenta: nessun suono, lampeggio della scheda invariato. Chiave in options.cfg:
# "pending_bell_sound".
var pending_bell_sound: bool = true
# Icone di salute sopra la testa dei pipottini (2026-10-25, richiesta utente — HealthConditionIcon): spenta, niente
# faccina col termometro né cerotto sulla mappa. Chiave in options.cfg con lo stesso nome.
var show_health_icons: bool = true
# Salvataggio automatico a fine anno (2026-11-08, richiesta utente — AutosaveService): acceso, a ogni cambio d'anno
# GameScene scrive un salvataggio in user://saves/. Chiave in options.cfg con lo stesso nome.
var autosave_enabled: bool = true
# Griglia delle microcelle nella GameScene (2026-11-17, richiesta utente): spenta, le linee non si disegnano, salvo
# mentre si piazza un edificio (GameScene._apply_grid_visibility). Chiave in options.cfg con lo stesso nome.
# Cambiarla con set_show_grid, che avvisa la scena aperta.
var show_grid: bool = true
signal show_grid_changed
# Grafica 3D (2026-11-20, richiesta utente — menu Opzioni, sezione "Grafica 3D"): ombreggiatura ambientale (SSAO) sì/no
# e risoluzione della scena 3D in percento (100/75/50; sotto 100 FSR ingrandisce, scritte e pannelli restano nitidi).
# Su una scheda integrata l'SSAO costa 6-10 fps. Chiavi in options.cfg con lo stesso nome. Cambiarle con
# set_graphics_3d, che avvisa la vista 3D aperta (View3D).
const RESOLUTION_3D_CHOICES := [100, 75, 50]
var ssao_enabled: bool = true
var resolution_3d_percent: int = 100
signal graphics_changed
# Qualità grafica 3D (2026-11-23, richiesta utente, dalle misure FPS con RenderDoc su Intel UHD): Bassa / Media / Alta.
# Scegliere un livello imposta SSAO e risoluzione (che restano regolabili a mano sotto, come "avanzate") e decide da solo
# LOD degli alberi e filtro delle ombre. Al primo avvio (chiave assente in options.cfg) lo sceglie il gioco dal tipo di
# scheda video: integrata = Bassa, dedicata = Alta, altro = Media (_detect_quality_3d). Chiave "quality_3d".
enum Quality3D { LOW, MEDIUM, HIGH }
const QUALITY_3D_PRESETS := {
	# lod: pixel di errore ammessi per le versioni semplificate dei modelli (Viewport.mesh_lod_threshold);
	# shadow_filter: RenderingServer.ShadowQuality del sole (0 dure, 1 morbide molto basse, 2 basse, 3 medie);
	# bush_far: pixel sullo schermo sotto i quali un cespuglio passa alla versione leggera da lontano (Shrubs3D), 0 = mai
	# (2026-11-27, richiesta utente: 60 in Bassa, cambio a metà della distanza di Media);
	# shadow_size: lato della mappa d'ombra del sole (2026-11-26: 2048 in Bassa, 4096 = valore di Godot; 1024 rendeva
	# sfocate e a scalini le ombre degli alberi da lontano).
	# tree_shadows: alberi (vivi, morti, ceppi) che fanno ombra (2026-11-27, richiesta utente: in Bassa no, sulla Intel UHD
	# i boschi facevano crollare gli FPS; Trees3D.set_shadows).
	Quality3D.LOW: {"resolution": 75, "ssao": false, "lod": 48.0, "shadow_filter": 1, "bush_far": 60.0, "shadow_size": 2048, "tree_shadows": false},
	Quality3D.MEDIUM: {"resolution": 100, "ssao": false, "lod": 32.0, "shadow_filter": 2, "bush_far": 30.0, "shadow_size": 4096, "tree_shadows": true},
	Quality3D.HIGH: {"resolution": 100, "ssao": true, "lod": 16.0, "shadow_filter": 3, "bush_far": 15.0, "shadow_size": 4096, "tree_shadows": true},
}
var quality_3d: Quality3D = Quality3D.MEDIUM
# Minimappa della sidebar chiusa (2026-09-20, richiesta utente): true = nascosta, resta solo il bottone per
# riaprirla; false (default) = visibile. Salvato a ogni click sul bottone.
var minimap_collapsed: bool = false
# Raccolta nelle zone di lavoro (2026-09-27, work areas passo 3b — spunta della barra dei comandi): true = zona scelta in
# automatico con il punteggio, false = il giocatore clicca la zona sulla mappa. Impostazione unica per tutto il gioco.
var work_area_auto_zone: bool = true
# Selettori numerici dei comandi nelle zone (2026-10-01, al posto delle spunte di ripetizione), ricordati dall'ultima
# conferma del rispettivo dialog:
#   - work_area_gather_trips: viaggi della raccolta in zona, 1..HaulZoneService.WORK_AREA_MAX_TRIPS (dialog di Raccogli);
#   - hunt_zone_meat_target: carne da consegnare della serie di cacce, uno di HuntZoneService.MEAT_TARGET_OPTIONS
#     (dialog di Caccia).
# Chiavi in options.cfg con lo stesso nome.
var work_area_gather_trips: int = 5
# Pietre da estrarre del comando Estrai nelle zone (2026-10-05), QuarryZoneService.COUNT_MIN..COUNT_MAX, la prima volta 3.
var work_area_quarry_count: int = 3
# Ultima fonte scelta nel comando Estrai (2026-11-04, ExtractionSourceService).
var work_area_quarry_source: String = "rock"
# Piante da tagliare del comando Taglia nelle zone (2026-10-06), CutZoneService.COUNT_MIN..COUNT_MAX, la prima volta 2.
var work_area_cut_count: int = 2
var hunt_zone_meat_target: int = 10
# Pesci da consegnare del comando Pesca nelle zone (2026-10-31), uno di FishZoneService.TARGET_OPTIONS, la prima volta 10.
var fish_zone_target: int = 10
# Attesa prima dell'assegnazione automatica della lista dei lavori (2026-10-07, impostazioni del cassetto
# "Assegnazione compiti"): secondi scelti dal giocatore; -1 = mai scelto, vale JobBoardService.MANUAL_ASSIGN_WINDOW_SECONDS.
# I limiti li applica JobBoardService.get_manual_assign_window_seconds. Chiave in options.cfg con lo stesso nome.
var job_board_manual_assign_seconds: int = -1
# Regola "Ritira i mucchi abbandonati" (2026-10-07, regole di assegnazione del cassetto): accesa, i mucchi a terra che
# nessuno porta via entrano nella lista dei lavori. Chiave in options.cfg con lo stesso nome.
var job_board_collect_piles: bool = true
# Regola "Svuota le uscite piene" (2026-10-08): Prodotti finiti pieni che fermano un ordine, o (2026-10-17) che senza
# ordini impediscono di avviarne uno nuovo, entrano in coda come lavoro di consegna a magazzino (OutputJobProvider.collect).
# Spenta: niente lavori di questo tipo.
var job_board_empty_full_outputs: bool = true
# Posizione del cassetto laterale (2026-10-09, richiesta utente — SideDrawer): false = "Affiancato" (a sinistra dell'info
# panel, il default), true = "Sopra" (sopra l'info panel, allineato al bordo destro dello schermo). Si cambia dal bottone
# nella barra del titolo del cassetto. Chiave in options.cfg con lo stesso nome.
var side_drawer_overlay: bool = false
# Spunta "Nascondi superati" della BuildBar (2026-10-16, richiesta utente): accesa, un edificio il cui miglioramento
# (BuildingRules.upgrades_to) si può già costruire non compare tra gli edifici. Chiave in options.cfg con lo stesso nome.
var build_bar_hide_superseded: bool = true

# Volumi audio (2026-09-21, richiesta utente): lineari 0-1, default 0.8, uno per bus (vedi
# audio/buses/default_bus_layout.tres). Applicati ai bus con apply_volumes(), al load e ad ogni modifica.
const DEFAULT_VOLUME: float = 0.8
const VOLUME_BUSES := {
	"master_volume": &"Master",
	"music_volume": &"Music",
	"ambience_volume": &"Ambience",
	"sfx_volume": &"SFX",
	"ui_volume": &"UI",
}
var master_volume: float = DEFAULT_VOLUME
var music_volume: float = DEFAULT_VOLUME
var ambience_volume: float = DEFAULT_VOLUME
var sfx_volume: float = DEFAULT_VOLUME
var ui_volume: float = DEFAULT_VOLUME


func _ready() -> void:
	load_from_disk()
	apply_language()
	apply_volumes()


# Se il file non esiste ancora (primissimo avvio su questa installazione) restano i default
# dichiarati sopra, MA li scriviamo subito su disco (richiesta utente, 2026-09-05: un file
# concreto da poter ispezionare fin da subito in user://, invece di aspettare che l'utente apra
# un pannello Options non ancora costruito).
func load_from_disk() -> void:
	var config := ConfigFile.new()
	if config.load(OPTIONS_FILE_PATH) != OK:
		if DisplayServer.get_name() != "headless":
			_apply_quality_3d_preset(_detect_quality_3d())
		save_to_disk()
		return
	show_notification_popups = bool(config.get_value(SECTION, "show_notification_popups", true))
	show_discovery_hints = bool(config.get_value(SECTION, "show_discovery_hints", true))
	show_strategic_hints = bool(config.get_value(SECTION, "show_strategic_hints", true))
	language = int(config.get_value(SECTION, "language", SettingsTypes.Language.NONE)) as SettingsTypes.Language
	# Preselezione raccolta: valori fuori range (file modificato a mano, enum cambiato) ripiegano su "Tutto".
	var loaded_kind: int = int(config.get_value(SECTION, "pickup_default_kind", PickUpAction.CriterionKind.ALL))
	if loaded_kind < PickUpAction.CriterionKind.NAME or loaded_kind > PickUpAction.CriterionKind.ALL:
		loaded_kind = PickUpAction.CriterionKind.ALL
	pickup_default_kind = loaded_kind
	pickup_default_category = int(config.get_value(SECTION, "pickup_default_category", -1))
	pickup_default_resource = String(config.get_value(SECTION, "pickup_default_resource", ""))
	repeat_default = bool(config.get_value(SECTION, "repeat_default", config.get_value(SECTION, "pickup_repeat_default", false)))
	production_delivery_default = bool(config.get_value(SECTION, "production_delivery_default", true))
	pending_bell_sound = bool(config.get_value(SECTION, "pending_bell_sound", true))
	show_health_icons = bool(config.get_value(SECTION, "show_health_icons", true))
	autosave_enabled = bool(config.get_value(SECTION, "autosave_enabled", true))
	show_grid = bool(config.get_value(SECTION, "show_grid", true))
	ssao_enabled = bool(config.get_value(SECTION, "ssao_enabled", true))
	resolution_3d_percent = int(config.get_value(SECTION, "resolution_3d_percent", 100))
	if not RESOLUTION_3D_CHOICES.has(resolution_3d_percent):
		resolution_3d_percent = 100
	# Livello di qualità: assente (file di prima dei livelli) = scelto dalla scheda, con i suoi SSAO e risoluzione, e
	# scritto subito su disco così la scelta automatica avviene una volta sola.
	if config.has_section_key(SECTION, "quality_3d"):
		quality_3d = clampi(int(config.get_value(SECTION, "quality_3d")), Quality3D.LOW, Quality3D.HIGH) as Quality3D
	elif DisplayServer.get_name() != "headless":
		# Senza schermo (controlli da riga di comando) la scheda non si vede: niente scelta e niente scrittura.
		_apply_quality_3d_preset(_detect_quality_3d())
		call_deferred("save_to_disk")
	minimap_collapsed = bool(config.get_value(SECTION, "minimap_collapsed", false))
	work_area_auto_zone = bool(config.get_value(SECTION, "work_area_auto_zone", true))
	# Letti così come sono: i dialog li riportano nei valori ammessi (PickupChoiceDialog, anche in modalità caccia).
	work_area_gather_trips = int(config.get_value(SECTION, "work_area_gather_trips", 5))
	work_area_quarry_count = int(config.get_value(SECTION, "work_area_quarry_count", 3))
	work_area_quarry_source = String(config.get_value(SECTION, "work_area_quarry_source", "rock"))
	work_area_cut_count = int(config.get_value(SECTION, "work_area_cut_count", 2))
	hunt_zone_meat_target = int(config.get_value(SECTION, "hunt_zone_meat_target", 10))
	fish_zone_target = int(config.get_value(SECTION, "fish_zone_target", 10))
	job_board_manual_assign_seconds = int(config.get_value(SECTION, "job_board_manual_assign_seconds", -1))
	job_board_collect_piles = bool(config.get_value(SECTION, "job_board_collect_piles", true))
	job_board_empty_full_outputs = bool(config.get_value(SECTION, "job_board_empty_full_outputs", true))
	side_drawer_overlay = bool(config.get_value(SECTION, "side_drawer_overlay", false))
	build_bar_hide_superseded = bool(config.get_value(SECTION, "build_bar_hide_superseded", true))
	for field in VOLUME_BUSES.keys():
		set(field, clampf(float(config.get_value(SECTION, field, DEFAULT_VOLUME)), 0.0, 1.0))


# Pubblico per un futuro menu Options — nessun chiamante reale ancora (i campi sopra si cambiano
# solo da codice/debug per ora).
func set_show_grid(value: bool) -> void:
	if show_grid == value:
		return
	show_grid = value
	show_grid_changed.emit()


# Livello di qualità scelto dal menu: imposta anche SSAO e risoluzione del livello e avvisa la vista 3D aperta.
func set_quality_3d(level: Quality3D) -> void:
	_apply_quality_3d_preset(level)
	graphics_changed.emit()


# LOD e filtro delle ombre del livello attuale (letti dalla vista 3D, View3D / Lighting3D).
func quality_3d_lod_threshold() -> float:
	return float(QUALITY_3D_PRESETS[quality_3d]["lod"])


func quality_3d_shadow_filter() -> int:
	return int(QUALITY_3D_PRESETS[quality_3d]["shadow_filter"])


func quality_3d_bush_far_pixels() -> float:
	return float(QUALITY_3D_PRESETS[quality_3d]["bush_far"])


func quality_3d_shadow_size() -> int:
	return int(QUALITY_3D_PRESETS[quality_3d]["shadow_size"])


func quality_3d_tree_shadows() -> bool:
	return bool(QUALITY_3D_PRESETS[quality_3d]["tree_shadows"])


func _apply_quality_3d_preset(level: Quality3D) -> void:
	quality_3d = level
	var preset: Dictionary = QUALITY_3D_PRESETS[level]
	ssao_enabled = bool(preset["ssao"])
	resolution_3d_percent = int(preset["resolution"])


# Scelta automatica al primo avvio, dal tipo di scheda video che Godot sta usando.
func _detect_quality_3d() -> Quality3D:
	var adapter_type := RenderingServer.get_video_adapter_type()
	var level := Quality3D.MEDIUM
	if adapter_type == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
		level = Quality3D.LOW
	elif adapter_type == RenderingDevice.DEVICE_TYPE_DISCRETE_GPU:
		level = Quality3D.HIGH
	print("[UserOptions] scheda video \"%s\" (tipo %d): qualità 3D iniziale %s" % [
		RenderingServer.get_video_adapter_name(), adapter_type, Quality3D.keys()[level]])
	return level


func set_graphics_3d(ssao: bool, resolution_percent: int) -> void:
	if ssao_enabled == ssao and resolution_3d_percent == resolution_percent:
		return
	ssao_enabled = ssao
	resolution_3d_percent = resolution_percent
	graphics_changed.emit()


func save_to_disk() -> void:
	var config := ConfigFile.new()
	config.set_value(SECTION, "show_notification_popups", show_notification_popups)
	config.set_value(SECTION, "show_discovery_hints", show_discovery_hints)
	config.set_value(SECTION, "show_strategic_hints", show_strategic_hints)
	config.set_value(SECTION, "language", language)
	config.set_value(SECTION, "pickup_default_kind", pickup_default_kind)
	config.set_value(SECTION, "pickup_default_category", pickup_default_category)
	config.set_value(SECTION, "pickup_default_resource", pickup_default_resource)
	config.set_value(SECTION, "repeat_default", repeat_default)
	config.set_value(SECTION, "production_delivery_default", production_delivery_default)
	config.set_value(SECTION, "pending_bell_sound", pending_bell_sound)
	config.set_value(SECTION, "show_health_icons", show_health_icons)
	config.set_value(SECTION, "autosave_enabled", autosave_enabled)
	config.set_value(SECTION, "show_grid", show_grid)
	config.set_value(SECTION, "ssao_enabled", ssao_enabled)
	config.set_value(SECTION, "resolution_3d_percent", resolution_3d_percent)
	config.set_value(SECTION, "quality_3d", quality_3d)
	config.set_value(SECTION, "minimap_collapsed", minimap_collapsed)
	config.set_value(SECTION, "work_area_auto_zone", work_area_auto_zone)
	config.set_value(SECTION, "work_area_gather_trips", work_area_gather_trips)
	config.set_value(SECTION, "work_area_quarry_count", work_area_quarry_count)
	config.set_value(SECTION, "work_area_quarry_source", work_area_quarry_source)
	config.set_value(SECTION, "work_area_cut_count", work_area_cut_count)
	config.set_value(SECTION, "hunt_zone_meat_target", hunt_zone_meat_target)
	config.set_value(SECTION, "fish_zone_target", fish_zone_target)
	config.set_value(SECTION, "job_board_manual_assign_seconds", job_board_manual_assign_seconds)
	config.set_value(SECTION, "job_board_collect_piles", job_board_collect_piles)
	config.set_value(SECTION, "job_board_empty_full_outputs", job_board_empty_full_outputs)
	config.set_value(SECTION, "side_drawer_overlay", side_drawer_overlay)
	config.set_value(SECTION, "build_bar_hide_superseded", build_bar_hide_superseded)
	for field in VOLUME_BUSES.keys():
		config.set_value(SECTION, field, get(field))
	config.save(OPTIONS_FILE_PATH)


# La preselezione del dialog di raccolta nel formato atteso da PickupChoiceDialog.open_dialog:
# {"kind", "category", "resource_name"}. Con kind NAME la categoria e' ricavata dalle regole della risorsa (non
# dal valore salvato), cosi' il ripiego "categoria" resta corretto anche se una .tres cambia categoria; se la
# risorsa non ha piu' regole si usa il valore salvato.
func get_pickup_default_choice() -> Dictionary:
	var category: int = pickup_default_category
	if pickup_default_kind == PickUpAction.CriterionKind.NAME:
		var rules := CaloricCalculator.get_caloric_source_rules(pickup_default_resource)
		if rules != null:
			category = int(rules.category)
	return {
		"kind": pickup_default_kind,
		"category": category,
		"resource_name": pickup_default_resource if pickup_default_kind == PickUpAction.CriterionKind.NAME else "",
	}


# TEMPORANEO/DEBUG (richiesta utente, 2026-09-05, esplicitamente da rimuovere a fine debug): con
# NONE, svuota tutte le traduzioni caricate (TranslationServer.clear()) così tr() ritorna la CHIAVE
# grezza invece del testo tradotto — un modo visivo per distinguere "nessuna lingua scelta" da
# "lingua applicata", visto che oggi coincidono per via del fallback di progetto (locale/
# fallback="it", vedi project.godot). ENGLISH ora ha contenuto reale anch'essa (strings.en.csv,
# 2026-09-06) — GERMAN/FRENCH/SPANISH restano segnaposto (nessun file dedicato ancora, vedi
# SettingsTypes.gd) e ricadono sull'IT come le altre lingue non ancora reali facevano tutte prima
# di questo cambio. NON è il futuro sistema di cambio lingua reale (quello dovrà coprire tutte le
# lingue, non solo IT/EN) — solo un aiuto di debug per verificare il flusso NONE, va ripulito
# quando arriverà una vera gestione multi-lingua.
# Applica i cinque volumi lineari ai rispettivi bus: AudioServer.set_bus_volume_db(idx, linear_to_db(v)).
# 0 -> -80 dB (linear_to_db(0) sarebbe -inf). Bus assenti (get_bus_index == -1) vengono saltati.
func apply_volumes() -> void:
	for field in VOLUME_BUSES.keys():
		var bus_index := AudioServer.get_bus_index(VOLUME_BUSES[field])
		if bus_index == -1:
			continue
		AudioServer.set_bus_volume_db(bus_index, linear_to_db(maxf(float(get(field)), 0.0001)))


func apply_language() -> void:
	TranslationServer.clear()
	if language == SettingsTypes.Language.NONE:
		return
	var translation_path := (
		EN_TRANSLATION_PATH if language == SettingsTypes.Language.ENGLISH else IT_TRANSLATION_PATH
	)
	var translation: Translation = load(translation_path)
	if translation != null:
		TranslationServer.add_translation(translation)
