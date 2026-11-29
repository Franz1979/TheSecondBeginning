class_name OptionsMenu
extends Window

# Menu Opzioni riusabile — stesso pattern di SystemMenuDialog (Window standalone, MarginContainer/
# VBoxContainer, CloseButton + close_requested->hide). Istanziato da MainMenu (avvio, sostituisce
# il vecchio popup placeholder "_show_not_ready_popup") — un secondo punto d'ingresso dal
# SystemMenuDialog in-game è previsto come step successivo, stessa scena/script, nessuna
# duplicazione (richiesta utente, 2026-09-05).
#
# Legge/scrive direttamente l'autoload UserOptions — nessuno stato locale, ogni modifica si applica
# e persiste subito (UserOptions.save_to_disk()), niente pulsanti Salva/Annulla: coerente con
# UserOptions stesso, pensato per essere scritto da una UI reale non appena esiste.
#
# Solo i 2 campi esistenti oggi (show_notification_popups, language) — nessun campo audio/video
# ancora, per scelta esplicita (vedi discussione con l'utente sulla lista di opzioni di Dawn of
# Man). Entrambi liberamente modificabili in qualunque contesto (nessuno dei due richiede un
# vincolo "solo pre-partita" — quella distinzione si riconsidera solo quando esisterà davvero un
# campo così, es. futuri campi video).

@onready var notification_popups_check_box: CheckBox = $MarginContainer/VBoxContainer/NotificationPopupsRow/CheckBox
@onready var notification_popups_label: Label = $MarginContainer/VBoxContainer/NotificationPopupsRow/Label
@onready var discovery_hints_check_box: CheckBox = $MarginContainer/VBoxContainer/DiscoveryHintsRow/CheckBox
@onready var discovery_hints_label: Label = $MarginContainer/VBoxContainer/DiscoveryHintsRow/Label
# Consigli strategici (2026-11-27, richiesta utente — StrategicHintPanel).
@onready var strategic_hints_check_box: CheckBox = $MarginContainer/VBoxContainer/StrategicHintsRow/CheckBox
@onready var strategic_hints_label: Label = $MarginContainer/VBoxContainer/StrategicHintsRow/Label
@onready var language_row: HBoxContainer = $MarginContainer/VBoxContainer/LanguageRow
@onready var language_option_button: OptionButton = $MarginContainer/VBoxContainer/LanguageRow/OptionButton
@onready var language_label: Label = $MarginContainer/VBoxContainer/LanguageRow/Label
@onready var pickup_default_label: Label = $MarginContainer/VBoxContainer/PickupDefaultRow/Label
@onready var pickup_default_option_button: OptionButton = $MarginContainer/VBoxContainer/PickupDefaultRow/OptionButton
@onready var repeat_label: Label = $MarginContainer/VBoxContainer/RepeatRow/Label
@onready var repeat_check_box: CheckBox = $MarginContainer/VBoxContainer/RepeatRow/CheckBox
@onready var delivery_label: Label = $MarginContainer/VBoxContainer/DeliveryRow/Label
@onready var delivery_check_box: CheckBox = $MarginContainer/VBoxContainer/DeliveryRow/CheckBox
# Suono degli avvisi della campanella (2026-10-08, UserOptions.pending_bell_sound), sotto i volumi.
@onready var alert_sound_label: Label = $MarginContainer/VBoxContainer/AlertSoundRow/Label
@onready var alert_sound_check_box: CheckBox = $MarginContainer/VBoxContainer/AlertSoundRow/CheckBox
# Icone di salute sopra la testa (2026-10-25, UserOptions.show_health_icons), ultima riga prima di Chiudi.
@onready var health_icons_label: Label = $MarginContainer/VBoxContainer/HealthIconsRow/Label
@onready var health_icons_check_box: CheckBox = $MarginContainer/VBoxContainer/HealthIconsRow/CheckBox
# Salvataggio automatico a fine anno (2026-11-08, UserOptions.autosave_enabled), dopo le icone di salute.
@onready var autosave_label: Label = $MarginContainer/VBoxContainer/AutosaveRow/Label
@onready var autosave_check_box: CheckBox = $MarginContainer/VBoxContainer/AutosaveRow/CheckBox
# Griglia delle microcelle nella GameScene (2026-11-17, UserOptions.show_grid).
@onready var grid_label: Label = $MarginContainer/VBoxContainer/GridRow/Label
@onready var grid_check_box: CheckBox = $MarginContainer/VBoxContainer/GridRow/CheckBox
# Intestazioni dei tre gruppi (2026-11-17, richiesta utente): schermo e suoni / partita / impostazioni di default dei
# comandi — le ultime decidono solo come si presenta una spunta quando si apre il dialog, non cosa fa il gioco.
@onready var display_header: Label = $MarginContainer/VBoxContainer/DisplayHeader
@onready var game_header: Label = $MarginContainer/VBoxContainer/GameHeader
@onready var defaults_header: Label = $MarginContainer/VBoxContainer/DefaultsHeader
# Grafica 3D (2026-11-20, UserOptions.ssao_enabled / resolution_3d_percent, applicate subito alla vista 3D aperta).
@onready var graphics_3d_header: Label = $MarginContainer/VBoxContainer/Graphics3DHeader
# Livello di qualità 3D (2026-11-23, UserOptions.quality_3d): imposta anche SSAO e risoluzione qui sotto.
const QUALITY_3D_LABEL_KEYS := ["options_quality_3d_low", "options_quality_3d_medium", "options_quality_3d_high"]
@onready var quality_3d_label: Label = $MarginContainer/VBoxContainer/Quality3DRow/Label
@onready var quality_3d_option_button: OptionButton = $MarginContainer/VBoxContainer/Quality3DRow/OptionButton
@onready var ssao_label: Label = $MarginContainer/VBoxContainer/SsaoRow/Label
@onready var ssao_check_box: CheckBox = $MarginContainer/VBoxContainer/SsaoRow/CheckBox
@onready var resolution_3d_label: Label = $MarginContainer/VBoxContainer/Resolution3DRow/Label
@onready var resolution_3d_option_button: OptionButton = $MarginContainer/VBoxContainer/Resolution3DRow/OptionButton
@onready var close_button: Button = $MarginContainer/VBoxContainer/CloseButton

# Righe volume audio (2026-09-21, richiesta utente): nome del nodo riga, chiave tr() dell'etichetta e campo di
# UserOptions. Slider e label vengono risolti per nome in _ready (stesso schema Label + controllo delle altre righe).
const VOLUME_ROWS := [
	{"row": "MasterVolumeRow", "label_key": "options_volume_master", "field": "master_volume"},
	{"row": "MusicVolumeRow", "label_key": "options_volume_music", "field": "music_volume"},
	{"row": "AmbienceVolumeRow", "label_key": "options_volume_ambience", "field": "ambience_volume"},
	{"row": "SfxVolumeRow", "label_key": "options_volume_sfx", "field": "sfx_volume"},
	{"row": "UiVolumeRow", "label_key": "options_volume_ui", "field": "ui_volume"},
]
var _volume_sliders: Dictionary = {}  # field -> HSlider
var _volume_labels: Dictionary = {}  # field -> Label
var _volumes_dirty: bool = false

# Bugfix (richiesta utente, 2026-09-06): _resize_to_content() prima si limitava a INSEGUIRE il
# contenuto corrente (size = get_contents_minimum_size() ogni volta) — passando a una lingua col
# testo reale più corto (es. Italiano, una volta caricata la traduzione) la finestra si RIMPICCIOLIVA
# fin sotto lo spazio che la dropdown/testo servono davvero, tagliandoli. Osservazione dell'utente:
# lo stato di default (NONE, prima di scegliere una lingua — chiavi tr() grezze, tipicamente le
# stringhe più lunghe di tutte) è già la dimensione "massima" che serve. Invece di ricalcolare da
# zero ogni volta, si tiene il PIÙ GRANDE mai visto (mai ridotto), partendo naturalmente da quello
# stato NONE alla primissima apertura.
var _max_content_size := Vector2i.ZERO

# Ordine di visualizzazione nella dropdown = ordinale di SettingsTypes.Language (indice
# OptionButton == valore enum), nessuna mappa separata necessaria.
const LANGUAGE_LABEL_KEYS := [
	"language_none",
	"language_italian",
	"language_english",
	"language_german",
	"language_french",
	"language_spanish",
]


func _ready() -> void:
	for key in LANGUAGE_LABEL_KEYS:
		language_option_button.add_item(tr(key))
	for percent in UserOptions.RESOLUTION_3D_CHOICES:
		resolution_3d_option_button.add_item("%d%%" % percent)
	# Voci nell'ordine di UserOptions.Quality3D (LOW, MEDIUM, HIGH): l'indice è il livello. Testi in _refresh_texts.
	for i in range(UserOptions.Quality3D.size()):
		quality_3d_option_button.add_item("")
	for row_data in VOLUME_ROWS:
		var row_path: String = "MarginContainer/VBoxContainer/%s" % row_data["row"]
		var slider: HSlider = get_node(row_path + "/Slider")
		_volume_sliders[row_data["field"]] = slider
		_volume_labels[row_data["field"]] = get_node(row_path + "/Label")
		slider.value_changed.connect(_on_volume_changed.bind(row_data["field"]))
	_refresh_texts()

	notification_popups_check_box.toggled.connect(_on_notification_popups_toggled)
	discovery_hints_check_box.toggled.connect(_on_discovery_hints_toggled)
	strategic_hints_check_box.toggled.connect(_on_strategic_hints_toggled)
	language_option_button.item_selected.connect(_on_language_selected)
	pickup_default_option_button.item_selected.connect(_on_pickup_default_selected)
	repeat_check_box.toggled.connect(_on_repeat_toggled)
	delivery_check_box.toggled.connect(_on_delivery_toggled)
	alert_sound_check_box.toggled.connect(_on_alert_sound_toggled)
	health_icons_check_box.toggled.connect(_on_health_icons_toggled)
	autosave_check_box.toggled.connect(_on_autosave_toggled)
	grid_check_box.toggled.connect(_on_grid_toggled)
	ssao_check_box.toggled.connect(_on_ssao_toggled)
	resolution_3d_option_button.item_selected.connect(_on_resolution_3d_selected)
	quality_3d_option_button.item_selected.connect(_on_quality_3d_selected)
	close_button.pressed.connect(hide)
	# I volumi si applicano in tempo reale (_on_volume_changed) ma si salvano su disco alla chiusura del
	# menu: visibility_changed copre il CloseButton e qualunque altro hide(), anche per le modifiche da tastiera
	# (che non emettono drag_ended). Nessun salvataggio a vuoto: solo se un volume è cambiato (_volumes_dirty).
	visibility_changed.connect(_on_visibility_changed)
	# close_requested NON collegato a hide() + X nascosta (richiesta utente, 2026-09-05, stesso
	# motivo/meccanismo di SystemMenuDialog._hide_native_close_button): si chiude solo dal
	# CloseButton esplicito.
	var transparent := ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RGBA8))
	add_theme_icon_override("close", transparent)
	add_theme_icon_override("close_pressed", transparent)


# Richiamata ad ogni apertura (non solo alla creazione) — rilegge da UserOptions così il menu
# riflette sempre lo stato attuale anche se cambiato altrove (es. da codice/debug).
#
# show_language (richiesta utente, 2026-09-05): il menu di sistema IN-GAME passa false — lì si
# vuole mostrare solo il toggle notifiche, non la scelta lingua (decisione esplicita dell'utente
# per questo contesto, non un vincolo tecnico come per show_notification_popups). MainMenu
# continua a passare il default true. Nasconde l'intera riga, non solo la disabilita — un campo
# non pertinente in quel contesto non deve nemmeno occupare spazio.
func open_menu(show_language: bool = true) -> void:
	notification_popups_check_box.set_pressed_no_signal(UserOptions.show_notification_popups)
	discovery_hints_check_box.set_pressed_no_signal(UserOptions.show_discovery_hints)
	strategic_hints_check_box.set_pressed_no_signal(UserOptions.show_strategic_hints)
	language_option_button.select(UserOptions.language)
	language_row.visible = show_language
	# La preselezione raccolta e' pertinente sia dal menu principale sia in partita: la riga c'e' sempre.
	_select_pickup_default_from_options()
	repeat_check_box.set_pressed_no_signal(UserOptions.repeat_default)
	delivery_check_box.set_pressed_no_signal(UserOptions.production_delivery_default)
	alert_sound_check_box.set_pressed_no_signal(UserOptions.pending_bell_sound)
	health_icons_check_box.set_pressed_no_signal(UserOptions.show_health_icons)
	autosave_check_box.set_pressed_no_signal(UserOptions.autosave_enabled)
	grid_check_box.set_pressed_no_signal(UserOptions.show_grid)
	_sync_graphics_3d_controls()
	for field in _volume_sliders.keys():
		(_volume_sliders[field] as HSlider).set_value_no_signal(float(UserOptions.get(field)))
	exclusive = true
	_resize_to_content()
	popup_centered()


func _on_autosave_toggled(pressed: bool) -> void:
	UserOptions.autosave_enabled = pressed
	UserOptions.save_to_disk()


func _on_grid_toggled(pressed: bool) -> void:
	UserOptions.set_show_grid(pressed)
	UserOptions.save_to_disk()


func _on_ssao_toggled(pressed: bool) -> void:
	UserOptions.set_graphics_3d(pressed, UserOptions.resolution_3d_percent)
	UserOptions.save_to_disk()


func _on_resolution_3d_selected(index: int) -> void:
	UserOptions.set_graphics_3d(UserOptions.ssao_enabled, int(UserOptions.RESOLUTION_3D_CHOICES[index]))
	UserOptions.save_to_disk()


# Livello di qualità: cambia anche SSAO e risoluzione, che il menu rimostra subito.
func _on_quality_3d_selected(index: int) -> void:
	UserOptions.set_quality_3d(index as UserOptions.Quality3D)
	UserOptions.save_to_disk()
	_sync_graphics_3d_controls()


func _sync_graphics_3d_controls() -> void:
	quality_3d_option_button.select(UserOptions.quality_3d)
	ssao_check_box.set_pressed_no_signal(UserOptions.ssao_enabled)
	resolution_3d_option_button.select(maxi(0, UserOptions.RESOLUTION_3D_CHOICES.find(UserOptions.resolution_3d_percent)))


func _on_notification_popups_toggled(pressed: bool) -> void:
	UserOptions.show_notification_popups = pressed
	UserOptions.save_to_disk()


# Spiegazioni delle scoperte (2026-09-28, richiesta utente), indipendente dalle notifiche popup.
func _on_discovery_hints_toggled(pressed: bool) -> void:
	UserOptions.show_discovery_hints = pressed
	UserOptions.save_to_disk()


func _on_strategic_hints_toggled(pressed: bool) -> void:
	UserOptions.show_strategic_hints = pressed
	UserOptions.save_to_disk()


func _on_language_selected(index: int) -> void:
	UserOptions.language = index as SettingsTypes.Language
	UserOptions.save_to_disk()
	UserOptions.apply_language()
	# Rinfresca subito i testi di QUESTA finestra (titolo/label/voci dropdown) così l'effetto del
	# debug NONE->chiavi grezze (vedi UserOptions.apply_language) è visibile senza dover chiudere e
	# riaprire il menu. Il resto della UI del gioco (scene già aperte altrove) non si aggiorna da
	# solo — nessun sistema di retranslation live esiste, non necessario per questo aiuto di debug
	# temporaneo.
	_refresh_texts()
	# Riadatta anche la dimensione della finestra (richiesta utente, 2026-09-05, bugfix: prima solo
	# open_menu() la ricalcolava, quindi passando a NONE a finestra già aperta la chiave grezza
	# lunga restava tagliata finché non si richiudeva e riapriva il menu).
	_resize_to_content()


# size = get_contents_minimum_size() ESPLICITO (popup_centered() da solo non ridimensiona) —
# richiamata sia all'apertura sia dopo ogni cambio lingua (vedi sopra), non solo alla creazione:
# la lunghezza del testo cambia in entrambi i casi. +20px di margine per respiro visivo.
#
# MAI ridotta sotto la più grande già vista (vedi _max_content_size sopra per il perché) — solo
# cresce se il contenuto corrente richiede più spazio, non si restringe mai per un contenuto più
# corto (es. dopo aver scelto una lingua con testo reale più breve delle chiavi grezze di NONE).
func _resize_to_content() -> void:
	var content_size := Vector2i(get_contents_minimum_size()) + Vector2i(0, 20)
	_max_content_size = _max_content_size.max(content_size)
	size = _max_content_size


# Estratta da _ready() per poter essere richiamata anche dopo un cambio lingua (vedi sopra) senza
# duplicare le stringhe da (ri)tradurre.
func _refresh_texts() -> void:
	title = tr("options")
	notification_popups_label.text = tr("options_show_notification_popups")
	discovery_hints_label.text = tr("options_show_discovery_hints")
	strategic_hints_label.text = tr("options_show_strategic_hints")
	language_label.text = tr("options_language")
	pickup_default_label.text = tr("options_pickup_default")
	repeat_label.text = tr("options_repeat_default").format({"count": TaskRepeatRules.MAX_TRIPS})
	delivery_label.text = tr("options_production_delivery_default")
	alert_sound_label.text = tr("options_pending_bell_sound")
	health_icons_label.text = tr("options_show_health_icons")
	autosave_label.text = tr("options_autosave")
	grid_label.text = tr("options_show_grid")
	graphics_3d_header.text = tr("options_group_graphics_3d")
	ssao_label.text = tr("options_ssao")
	resolution_3d_label.text = tr("options_resolution_3d")
	quality_3d_label.text = tr("options_quality_3d")
	for key_index in range(QUALITY_3D_LABEL_KEYS.size()):
		quality_3d_option_button.set_item_text(key_index, tr(QUALITY_3D_LABEL_KEYS[key_index]))
	display_header.text = tr("options_group_display")
	game_header.text = tr("options_group_game")
	defaults_header.text = tr("options_group_defaults")
	_rebuild_pickup_default_options()
	# "close_and_save" (non "close_menu", richiesta utente 2026-09-05): stesso identico
	# comportamento (hide()), solo l'etichetta comunica che le modifiche sono già salvate — coerente
	# con UserOptions che persiste ad ogni singola modifica, non solo alla chiusura.
	close_button.text = tr("close_and_save")
	for row_data in VOLUME_ROWS:
		if _volume_labels.has(row_data["field"]):
			(_volume_labels[row_data["field"]] as Label).text = tr(row_data["label_key"])
	for i in LANGUAGE_LABEL_KEYS.size():
		language_option_button.set_item_text(i, tr(LANGUAGE_LABEL_KEYS[i]))


# --- Preselezione del dialog di raccolta (2026-09-20, richiesta utente) ---

# Ricostruisce l'elenco COMPLETO delle scelte possibili (non solo quelle presenti in una cella), con i testi
# nella lingua corrente — chiamata da _refresh_texts, quindi anche dopo un cambio lingua:
#   Tutto
#   -- Categoria --   Tutto il cibo / Tutti i materiali / Tutti i medicinali
#   -- Risorsa --     tutte le risorse raccoglibili (TerrainScatteredResourceService.is_pickable), raggruppate per
#                      categoria nell'ordine di PickUpAction.PRIORITY_CATEGORIES e, dentro, per nome leggibile.
# Escluse le risorse bloccate (TerrainScatteredResourceService.is_resource_locked).
# Ogni voce selezionabile porta come metadata {"kind", "category", "resource_name"}; le intestazioni sono
# separatori (senza metadata). Poi riseleziona la voce salvata in UserOptions.
func _rebuild_pickup_default_options() -> void:
	pickup_default_option_button.clear()
	_add_pickup_default_item(tr("pickup_choice_all"), PickUpAction.CriterionKind.ALL, -1, "")

	pickup_default_option_button.add_separator(tr("options_pickup_default_group_category"))
	for category in PickUpAction.PRIORITY_CATEGORIES:
		var text_keys: Array = PickupChoiceMenu.CATEGORY_TEXT_KEYS.get(category, ["", ""])
		if text_keys[1] == "":
			continue
		_add_pickup_default_item(tr(text_keys[1]), PickUpAction.CriterionKind.CATEGORY, int(category), "")

	pickup_default_option_button.add_separator(tr("options_pickup_default_group_resource"))
	var names_by_category: Dictionary = {}
	for resource_name in CaloricCalculator.list_secondary_resource_names():
		if not TerrainScatteredResourceService.is_pickable(resource_name):
			continue
		var rules := CaloricCalculator.get_caloric_source_rules(resource_name)
		if rules == null:
			continue
		# Risorse ancora bloccate da required_idea_id escluse (2026-10-03, richiesta utente): stessa fonte del blocco
		# di pickup/ispezione. Il menu si ricostruisce ad ogni apertura, quindi l'idea completata le fa comparire.
		if TerrainScatteredResourceService.is_resource_locked(resource_name, rules):
			continue
		var category: int = int(rules.category)
		if not names_by_category.has(category):
			names_by_category[category] = []
		names_by_category[category].append(resource_name)
	for category in PickUpAction.PRIORITY_CATEGORIES:
		var category_names: Array = names_by_category.get(int(category), [])
		category_names.sort_custom(func(a: String, b: String) -> bool:
			return IconRegistry.get_resource_display_name(a) < IconRegistry.get_resource_display_name(b)
		)
		for resource_name in category_names:
			_add_pickup_default_item(IconRegistry.get_resource_display_name(resource_name), PickUpAction.CriterionKind.NAME, int(category), resource_name)

	_select_pickup_default_from_options()


func _add_pickup_default_item(text: String, kind: int, category: int, resource_name: String) -> void:
	pickup_default_option_button.add_item(text)
	var index: int = pickup_default_option_button.item_count - 1
	pickup_default_option_button.set_item_metadata(index, {"kind": kind, "category": category, "resource_name": resource_name})


# Seleziona nel menu la voce salvata in UserOptions; se non c'e' (risorsa non piu' esistente, categoria non
# valida) ripiega su "Tutto" (indice 0).
func _select_pickup_default_from_options() -> void:
	var selected_index: int = 0
	for i in range(pickup_default_option_button.item_count):
		if pickup_default_option_button.is_item_separator(i):
			continue
		var meta: Variant = pickup_default_option_button.get_item_metadata(i)
		if not (meta is Dictionary):
			continue
		if int(meta["kind"]) != UserOptions.pickup_default_kind:
			continue
		if int(meta["kind"]) == PickUpAction.CriterionKind.CATEGORY and int(meta["category"]) != UserOptions.pickup_default_category:
			continue
		if int(meta["kind"]) == PickUpAction.CriterionKind.NAME and String(meta["resource_name"]) != UserOptions.pickup_default_resource:
			continue
		selected_index = i
		break
	pickup_default_option_button.select(selected_index)


func _on_pickup_default_selected(index: int) -> void:
	var meta: Variant = pickup_default_option_button.get_item_metadata(index)
	if not (meta is Dictionary):
		return
	UserOptions.pickup_default_kind = int(meta["kind"])
	UserOptions.pickup_default_category = int(meta["category"]) if int(meta["kind"]) != PickUpAction.CriterionKind.ALL else -1
	UserOptions.pickup_default_resource = String(meta["resource_name"])
	UserOptions.save_to_disk()


# Volume di un bus (2026-09-21): applicato subito ai bus; il salvataggio su disco avviene alla chiusura del menu.
func _on_volume_changed(value: float, field: String) -> void:
	UserOptions.set(field, value)
	UserOptions.apply_volumes()
	_volumes_dirty = true


func _on_visibility_changed() -> void:
	if not visible and _volumes_dirty:
		_volumes_dirty = false
		UserOptions.save_to_disk()


# Default del flag "Ripeti fino a N volte" dei dialog di raccolta e di trasporto (2026-09-20, richiesta utente).
func _on_repeat_toggled(pressed: bool) -> void:
	UserOptions.repeat_default = pressed
	UserOptions.save_to_disk()


# Default della spunta "Consegna al magazzino" del pannello di produzione (2026-09-26, richiesta utente).
func _on_delivery_toggled(pressed: bool) -> void:
	UserOptions.production_delivery_default = pressed
	UserOptions.save_to_disk()


# Suono degli avvisi della campanella (2026-10-08): spento = niente "bell" alle righe nuove, il resto invariato.
func _on_alert_sound_toggled(pressed: bool) -> void:
	UserOptions.pending_bell_sound = pressed
	UserOptions.save_to_disk()


# Icone di salute sopra la testa (2026-10-25): lette ogni frame da HumanIndividualView, l'effetto è immediato.
func _on_health_icons_toggled(pressed: bool) -> void:
	UserOptions.show_health_icons = pressed
	UserOptions.save_to_disk()
