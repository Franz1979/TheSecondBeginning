class_name TaskAssignmentPanel
extends VBoxContainer

# Contenuto "Assegnazione delle task" del cassetto laterale (SideDrawer, 2026-10-07, richiesta utente — bottone
# "Assegnazione" della riga del governo del villaggio di GameInfoPanel). Il titolo lo mostra il cassetto.
#
# Prima bozza della disposizione (2026-10-07): NESSUN bottone ha effetto per ora.
#   - in alto, subito sotto il titolo del cassetto (senza titolo di sezione): un bottone per comando della barra dei
#     comandi (CommandBar.ACTIONS, stesso ordine e stesse icone disegnate, CommandButtonIcon), larghi uguali, icona e
#     nome sotto; tooltip provvisorio "In arrivo";
#   - separatore;
#   - "In coda" (era "In lista") e, sotto, "In corso" (2026-10-07: lavori con almeno un lavoratore, con i loro nomi):
#     occupano il resto dell'altezza, dentro uno scroll; ogni riga ha anche la X che cancella il lavoro;
#   - in fondo "⚙ Regole di assegnazione", chiusa all'apertura: si apre come uno strato sopra le due sezioni
#     (_build_settings_section).
#   Storia di "In coda": i lavori in lista (passo A, 2026-10-07 —
#     JobBoardService, oggi i cantieri di edifici nuovi) passati da GameScene (set_listed_entries) una volta al secondo,
#     come la scheda "In sospeso": una riga per lavoro senza nessuno assegnato, attivo o bloccato, con icona e nome
#     dell'edificio. Attivo: bottone "Blocca" (lock_requested). Bloccato: riga attenuata, "Bloccato" accanto al nome,
#     bottone "Sblocca" (unlock_requested). Clic sulla riga = centra la visuale (entry_activated). Vuota: "Nessun
#     compito in lista". Righe rifatte solo quando l'elenco cambia davvero.

# Idea che sblocca il bottone (GameScene._is_task_assignment_available) e voce tra i suoi sblocchi nell'albero
# (IdeaUnlocksService.TOOLS).
const REQUIRED_IDEA_ID := "task_assignment"
# Id del contenuto nel cassetto (SideDrawer.show_content).
const DRAWER_CONTENT_ID := &"task_assignment"

const SECTION_FONT_SIZE: int = 12
# Solo icona (2026-11-29, richiesta utente: i nomi non ci stavano più, "Produc", "Traspo"): bottoni circa quadrati, il
# nome va in testa al tooltip (_set_command_tooltip).
const BUTTON_HEIGHT: float = 34.0
const BUTTON_ICON_SIDE: float = 24.0
const BUTTON_SEPARATION: int = 4

# Clic su una riga della lista (centra la visuale) e bottoni "Blocca" / "Sblocca": GameScene decide cosa fare.
signal entry_activated(entry: Dictionary)
signal lock_requested(entry: Dictionary)
signal unlock_requested(entry: Dictionary)
# X di una riga (2026-10-07): cancella il lavoro con lo stesso comando del pannello edificio (lo decide GameScene).
signal cancel_requested(entry: Dictionary)
# "Rimetti in coda" di una riga in corso (2026-10-07): toglie il lavoro a chi lo fa, senza bloccarlo (GameScene).
signal requeue_requested(entry: Dictionary)
# Priorità (2026-10-08): modo scelto (JobBoardService.PRIORITY_*) e ordine dei tipi per "Personalizzata". Valgono subito:
# GameScene li scrive nella partita (GameData) e riordina le righe.
signal priority_mode_changed(mode: String)
signal kind_order_changed(order: Array[String])
# Soglia della riparazione automatica cambiata (2026-10-10, dato della partita): GameScene la scrive in GameData.
signal auto_repair_percent_changed(percent: int)
# Spunta "Sgombera sempre le macerie" cambiata (2026-10-10, dato della partita): GameScene la scrive in GameData.
signal auto_clear_rubble_changed(enabled: bool)
# Regola "Riponi gli attrezzi presi per un lavoro" (2026-10-11, GameData.job_board_return_borrowed_tools).
signal return_borrowed_tools_changed(enabled: bool)
# Regola "Prendi la sacca se disponibile" (2026-10-19, GameData.job_board_take_bag).
signal take_bag_changed(enabled: bool)
# Regola "Prendi l'otre se disponibile" (2026-10-31, GameData.job_board_take_waterskin).
signal take_waterskin_changed(enabled: bool)
# Regola "Indossa i capi disponibili" (2026-10-19, GameData.job_board_wear_apparel).
signal wear_apparel_changed(enabled: bool)
# Regola "Un solo costruttore per cantiere" (2026-10-17, GameData.job_board_single_builder).
signal single_builder_changed(enabled: bool)
# Regola "Spingi le prede grosse verso le fosse" (2026-11-14, PitDriveService; spostata qui dalle regole di stoccaggio):
# visibile solo dopo la prima fossa. Stato da GameScene (set_pit_drive, prima di _ready).
signal pit_drive_changed(enabled: bool)
var _pit_drive_shown: bool = false
var _pit_drive_enabled: bool = false
# "Semina e mietitura automatiche nei terreni" stava qui dal 2026-12-05 al 2026-12-08: ora nella scheda 🌾 (AgriculturePanel).
# Bottone "Produci" (2026-10-09, ordini creati dal cassetto): GameScene risponde con open_produce_overlay (le ricette).
# "Invia in coda" nello strato = produce_orders_submitted: `orders` = [{"recipe", "quantity"}] delle ricette preparate,
# `deliver_to_warehouse` = la spunta "Porta al deposito" al momento dell'invio.
signal produce_order_requested
signal produce_orders_submitted(orders: Array[Dictionary], deliver_to_warehouse: bool)
# Bottone "Trasporta" (2026-11-06): GameScene apre la scelta di partenza e destinazione sulla mappa (un secondo clic la chiude).
signal transport_order_requested
# Bottoni "Taglia" ed "Estrai" (2026-10-09, ordini del cassetto di zona — `kind` "cut" / "quarry"): GameScene risponde con
# open_zone_order_overlay. Nello strato, "Scegli zona" = zone_pick_requested (scelta sulla mappa, poi set_order_zone);
# "Invia in coda" = zone_order_submitted
# (`zone_id` -1 = zona automatica).
signal zone_order_requested(kind: String)
signal zone_pick_requested
signal zone_order_submitted(kind: String, count: int, zone_id: int)
# Pulsante della destinazione della caccia nello strato "Caccia" (2026-10-09, ButcherDestinationButton condiviso con la
# barra dei comandi): GameScene la scrive subito in GameData.last_butcher_destination.
signal butcher_destination_chosen(destination: String)
# Lo stesso pulsante nello strato "Pesca" (2026-11-03): GameScene la scrive in GameData.last_fish_destination.
signal fish_destination_chosen(destination: String)

const LIST_FONT_SIZE: int = 11
const LIST_ICON_SIDE: float = 20.0
const DISABLED_MODULATE := Color(1, 1, 1, 0.45)
const LOCKED_MODULATE := Color(1, 1, 1, 0.55)
const WAITING_MODULATE := Color(1, 1, 1, 0.7)
# Prova 2026-11-26 (richiesta utente): nelle righe "In corso" il clic sul nome del lavoro centra il posto, quello sul nome
# di chi lo fa (seconda riga, illuminata al passaggio) centra il pipottino. false = com'era prima: tutta la riga va sul
# pipottino. Da togliere (o tenere solo la parte che resta) dopo la prova.
const SPLIT_IN_PROGRESS_CLICK := true
const WORKER_HOVER_MODULATE := Color(1.25, 1.25, 0.8, 1.0)
# Stacco tra "Blocca"/"Sblocca" e la X della riga (2026-10-11: 2 px più le separazioni della riga, prima 10).
const CANCEL_BUTTON_GAP: float = 2.0
# Bottone di stato compatto (2026-10-11, cassetto largo 300): margine interno orizzontale e verticale (px).
const COMPACT_BUTTON_PADDING_X: float = 4.0
const COMPACT_BUTTON_PADDING_Y: float = 1.0
# Stili compatti già fatti (stato del bottone -> StyleBox), riusati a ogni ricostruzione dell'elenco.
var _compact_styles: Dictionary = {}
# Parti dello spazio libero delle due sezioni (circa 60% "In coda", 40% "In corso").
const QUEUED_STRETCH: float = 3.0
const IN_PROGRESS_STRETCH: float = 2.0
# Fondo dello strato delle regole se il colore del cassetto non si può leggere.
const SETTINGS_OVERLAY_FALLBACK_COLOR := Color(0.12, 0.14, 0.18, 1.0)
# Spazio tra le voci e il bottone in fondo negli strati "Produci" e "Taglia".
const SETTINGS_CONTENT_SEPARATION: int = 6
# Bordo del riquadro dello strato, che lo stacca dalle sezioni sotto.
const SETTINGS_OVERLAY_BORDER_WIDTH: int = 1
const SETTINGS_OVERLAY_BORDER_COLOR := Color(0.75, 0.85, 1.0, 0.6)

var _list_box: VBoxContainer = null
var _list_signature: String = "-"
var _pending_list_entries: Array[Dictionary] = []
var _in_progress_box: VBoxContainer = null
var _in_progress_signature: String = "-"
var _pending_in_progress_entries: Array[Dictionary] = []
# Righe riusate (2026-10-24, scatti: _fill_box rifaceva tutte le righe anche se ne cambiava una sola, ~38 ms al secondo
# con un conto alla rovescia attivo): per sezione (in_progress), chiave -> {"row": Control, "signature": String}.
var _rows_by_section: Dictionary = {false: {}, true: {}}
# Voce più recente per chiave, per sezione: i bottoni di una riga riusata agiscono sui dati dell'ultimo aggiornamento.
var _latest_entries: Dictionary = {false: {}, true: {}}
var _settings_box: VBoxContainer = null
# Strato delle regole di assegnazione (2026-10-07): copre la zona delle due sezioni, che sotto restano ferme.
var _settings_overlay: PanelContainer = null
# Zona delle due sezioni (limite d'altezza dello strato), riga in basso e sua freccia.
var _sections_area: Control = null
var _settings_toggle: Button = null
# Casella dell'attesa (alla chiusura dello strato si applica anche il numero scritto a mano e non confermato).
var _wait_spin: SpinBox = null
# Soglia della riparazione automatica (2026-10-10), stessa forma della voce dell'attesa.
var _auto_repair_spin: SpinBox = null
var _auto_repair_percent: int = JobBoardService.AUTO_REPAIR_DEFAULT_PERCENT
var _auto_clear_rubble: bool = false
var _return_borrowed_tools: bool = true
var _take_bag: bool = false
var _take_waterskin: bool = false
# Voce dell'otre nascosta finché non è scoperta l'idea che lo sblocca (2026-11-08, richiesta utente): riga e tratteggio sopra.
var _take_waterskin_available: bool = false
var _take_waterskin_row: Control = null
var _take_waterskin_separator: Control = null
var _wear_apparel: bool = false
var _single_builder: bool = false
# Priorità (2026-10-08): valori passati da GameScene prima di _ready (set_priority_settings), elenco dei tipi visibile solo
# con "Personalizzata".
var _priority_mode: String = JobBoardService.DEFAULT_PRIORITY_MODE
var _kind_order: Array[String] = []
var _kind_order_panel: Control = null
var _kind_order_box: VBoxContainer = null
var _kind_order_popup: PopupPanel = null
var _kind_order_anchor: Control = null
const KIND_ORDER_POPUP_INSET: int = 8
# Bottone "Produci" (2026-10-09): acceso solo se esiste un edificio completo dove si può fare almeno una ricetta
# (set_produce_available, da GameScene; valore tenuto qui se arriva prima di _ready).
var _produce_button: Button = null
var _produce_available: bool = false
# Strato "Produci" (2026-10-09, richiesta utente — al posto del popup a parte): si apre in alto nella zona delle sezioni,
# subito sotto la riga dei cinque bottoni, e scende solo quanto serve (al massimo tutta la zona, poi le ricette
# scorrono); stesso stile dello strato delle regole. Ricette a bottoni per categoria con l'icona a sinistra (come il
# popup "Raccogli nelle zone di lavoro", PickupChoiceMenu). Stesso gesto della griglia delle ricette del pannello
# dell'edificio: clic sinistro +1, destro −1, ma solo per preparare (2026-10-09, richiesta utente: in coda non entra
# niente finché non si invia); ogni ricetta preparata resta evidenziata con la quantità sul bottone ("×3"). In fondo,
# sempre visibile, una riga: "Porta al deposito" a sinistra, "Invia in coda" (spento senza nessuna quantità > 0: crea un
# ordine del cassetto per ricetta preparata, produce_orders_submitted, e chiude) e "Annulla" a destra. Annulla, un
# secondo clic su "Produci", Esc o l'apertura delle regole chiudono senza creare niente; riaprendo, le quantità partono
# da zero (un ordine inviato si toglie solo con la X della sua riga in coda). Ricette passate da GameScene:
# {"name", "category", "max_quantity"}.
var _produce_overlay: PanelContainer = null
var _produce_box: VBoxContainer = null
var _produce_footer: HBoxContainer = null
var _produce_deliver_check: CheckBox = null
var _produce_submit_button: Button = null
var _produce_recipes: Array[Dictionary] = []
var _produce_buttons: Array[Button] = []
# Quantità preparate: ricetta -> pezzi (> 0); azzerate a ogni apertura.
var _produce_quantities: Dictionary = {}
# Strato "Taglia" (2026-10-09, richiesta utente — ordini del cassetto, taglio nelle zone "a chiunque"): stesso stile e
# comportamento dello strato "Produci" (in alto, modale, chiusura con il secondo clic su "Taglia", Annulla, Esc). Dentro:
# piante da tagliare (limiti del popup del comando), zona ("Zona automatica" con l'opzione accesa, altrimenti "Scegli
# zona" sulla mappa e la zona scelta), in fondo "Invia in coda" (spento finché manca la zona, se serve) e "Annulla".
# Strato condiviso da "Taglia" ed "Estrai" (2026-10-09): `_zone_kind` dice quale ordine sta preparando; titolo e voce
# del numero cambiano a ogni apertura. Bottone, stato e motivo per tipo.
const ZONE_KIND_CUT := "cut"
const ZONE_KIND_QUARRY := "quarry"
# "Raccogli" (2026-10-09, quarto tipo): stesso strato, più la scelta di cosa raccogliere (il menu del popup "Raccogli
# nelle zone di lavoro", PickupChoiceMenu) e i viaggi al posto del numero.
const ZONE_KIND_GATHER := "gather"
# "Caccia" (2026-10-09, quinto tipo): carne da portare a casa (5/10/15/20) al posto del numero, e la riga del pulsante
# della destinazione (visibile come quello della barra dei comandi, set_butcher_destination).
const ZONE_KIND_HUNT := "hunt"
# "Pesca" (2026-10-31, richiesta utente — pesca dal cassetto, passo 4): come la caccia, pesci da portare a casa (5/10/15/20)
# e la riga della destinazione con il solo pulsante del pesce (set_fish_mode).
const ZONE_KIND_FISH := "fish"
var _fish_button: Button = null
# "Falcia" (2026-11-29, richiesta utente — fieno selvatico): stesso strato, solo il numero di microcelle; bottone col
# falcetto dopo quelli della barra dei comandi (la barra non ha la Falcia).
const ZONE_KIND_MOW := "mow"
var _mow_button: Button = null
var _hunt_destination_label: Label = null
var _hunt_button: Button = null
var _hunt_destination_row: HBoxContainer = null
var _hunt_destination_button: ButcherDestinationPair = null
var _hunt_destination_shown: bool = false
# Ultimo stato di caccia e pesca (2026-11-03): il pulsante mostra l'uno o l'altro secondo lo strato aperto.
var _hunt_destination_state: Dictionary = {"shown": false, "current": {}, "options": []}
var _fish_destination_state: Dictionary = {"shown": false, "current": {}, "options": []}
var _zone_kind: String = ZONE_KIND_CUT
var _cut_button: Button = null
var _quarry_button: Button = null
var _gather_button: Button = null
var _gather_section: VBoxContainer = null
var _gather_list: VBoxContainer = null
var _gather_menu: PickupChoiceMenu = null
var _gather_chosen: bool = false
var _quarry_source_rows: ResourceChoiceRows = null
var _quarry_count_tooltip: String = ""
var _zone_available: Dictionary = {}  # tipo -> bool
var _zone_unavailable_reason: Dictionary = {}  # tipo -> motivo
var _cut_title_label: Label = null
var _cut_count_label: Label = null
var _cut_overlay: PanelContainer = null
var _cut_box: VBoxContainer = null
var _cut_footer: HBoxContainer = null
var _cut_count_spin: SpinBox = null
var _cut_zone_label: Label = null
var _cut_zone_button: Button = null
# Riga della zona scelta a mano (2026-10-09): sotto "Scegli zona in automatico [interruttore]", visibile a interruttore
# spento — la zona scelta (o "nessuna") a sinistra, "Scegli zona" a destra.
var _cut_zone_pick_row: HBoxContainer = null
# Interruttore della zona automatica (2026-10-09, AutoZoneToggle: lo stesso della barra dei comandi, legato a
# UserOptions.work_area_auto_zone): acceso = zona automatica, niente scelta; spento = "Scegli zona".
var _cut_auto_zone_toggle: AutoZoneToggle = null
var _cut_submit_button: Button = null
var _cut_auto_zone: bool = true
var _cut_zone_id: int = -1
var _cut_zone_name: String = ""
# true mentre il giocatore sceglie la zona sulla mappa (Esc lo annulla lì, non chiude lo strato).
var _cut_zone_picking: bool = false
# Strati modali (2026-10-09, richiesta utente): con "Regole" o "Produci" aperto il resto del cassetto si scurisce e non
# risponde a clic né rotellina — le sezioni sotto un velo (_modal_shade, STOP, tra le sezioni e gli strati), i cinque
# bottoni in alto e la riga "⚙ Regole" attenuati e senza mouse — tranne il bottone che ha aperto lo strato ("Produci" o
# "⚙ Regole"), che lo richiude. Fuori dal cassetto non cambia nulla. _update_modal_state a ogni apertura e chiusura.
var _command_row: HBoxContainer = null
var _modal_shade: ColorRect = null
const MODAL_SHADE_COLOR := Color(0.0, 0.0, 0.0, 0.35)
const MODAL_DIM_MODULATE := Color(0.6, 0.6, 0.6, 1.0)


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 6)
	_build_new_task_section()
	add_child(HSeparator.new())
	_build_list_section()
	_build_settings_section()
	_debug_instance = weakref(self) # TEMPORANEO misura del cassetto (2026-12-07)


# --- TEMPORANEO misura del cassetto (2026-12-07): pezzi visibili per parte, letti da Perf3D ogni intervallo. ---
# "pezzi" = nodi CanvasItem visibili; "disegnati" = quelli con un _draw proprio (icone disegnate a poligoni).
static var _debug_instance: WeakRef = null


static func debug_count_line() -> String:
	if _debug_instance == null:
		return ""
	var panel := _debug_instance.get_ref() as TaskAssignmentPanel
	if panel == null or not panel.is_inside_tree() or not panel.is_visible_in_tree():
		return ""
	var parts := PackedStringArray()
	var counted: Dictionary = {}
	for part in [["bottoni", panel._command_row], ["in coda", panel._list_box], ["in corso", panel._in_progress_box]]:
		var node: Node = part[1]
		if node == null:
			continue
		var tally := [0, 0]
		_debug_count(node, tally, counted)
		parts.append("%s %d (disegnati %d)" % [part[0], tally[0], tally[1]])
	var rest := [0, 0]
	_debug_count(panel, rest, counted)
	parts.append("resto %d (disegnati %d)" % [rest[0], rest[1]])
	return "[PERF3D]   cassetto: " + ", ".join(parts)


static func _debug_count(node: Node, tally: Array, counted: Dictionary) -> void:
	if node is CanvasItem and not (node as CanvasItem).visible:
		return
	if not counted.has(node):
		counted[node] = true
		if node is CanvasItem:
			tally[0] += 1
			if node.get_script() != null and node.has_method("_draw"):
				tally[1] += 1
	for child in node.get_children():
		_debug_count(child, tally, counted)


func _build_new_task_section() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", BUTTON_SEPARATION)
	add_child(row)
	_command_row = row
	for action in CommandBar.ACTIONS:
		var command_button := _build_command_button(action)
		row.add_child(command_button)
		# "Taglia" ed "Estrai" (2026-10-09): aprono lo strato dell'ordine di zona (ordini del cassetto); un secondo clic sullo
		# stesso bottone lo richiude. Gli altri due restano senza effetto.
		var zone_kind := ""
		if action["id"] == CommandBar.CUT_ACTION:
			zone_kind = ZONE_KIND_CUT
			_cut_button = command_button
		elif action["id"] == CommandBar.QUARRY_ACTION:
			zone_kind = ZONE_KIND_QUARRY
			_quarry_button = command_button
		elif action["id"] == CommandBar.GATHER_ACTION:
			zone_kind = ZONE_KIND_GATHER
			_gather_button = command_button
		elif action["id"] == CommandBar.HUNT_ACTION:
			zone_kind = ZONE_KIND_HUNT
			_hunt_button = command_button
		elif action["id"] == CommandBar.FISH_ACTION:
			zone_kind = ZONE_KIND_FISH
			_fish_button = command_button
		if zone_kind != "":
			_connect_zone_button(command_button, zone_kind)
	_mow_button = _build_command_button({"icon": "mow", "tooltip_key": "drawer_mow_button"})
	_connect_zone_button(_mow_button, ZONE_KIND_MOW)
	row.add_child(_mow_button)
	_apply_zone_available(ZONE_KIND_MOW)
	_apply_zone_available(ZONE_KIND_CUT)
	_apply_zone_available(ZONE_KIND_QUARRY)
	_apply_zone_available(ZONE_KIND_GATHER)
	_apply_zone_available(ZONE_KIND_HUNT)
	_apply_zone_available(ZONE_KIND_FISH)
	# Quinto bottone "Produci" (2026-10-09): stessa forma, la riga si divide la larghezza.
	_produce_button = _build_command_button({"icon": "produce", "tooltip_key": "drawer_produce_button"})
	_produce_button.pressed.connect(func() -> void:
		if _produce_overlay != null and _produce_overlay.visible:
			close_produce_overlay()
		else:
			produce_order_requested.emit()
	)
	row.add_child(_produce_button)
	_apply_produce_available()
	# Settimo bottone "Trasporta" (2026-11-06): ordine da un edificio a un altro, scelti sulla mappa.
	var transport_button := _build_command_button({"icon": "transport", "tooltip_key": "drawer_transport_button"})
	_set_command_tooltip(transport_button, tr("drawer_transport_button_tooltip"))
	transport_button.pressed.connect(func() -> void: transport_order_requested.emit())
	row.add_child(transport_button)


# Un bottone d'ordine di zona apre il suo strato; un secondo clic sullo stesso bottone lo richiude.
func _connect_zone_button(button: Button, zone_kind: String) -> void:
	button.pressed.connect(func() -> void:
		if _cut_overlay != null and _cut_overlay.visible and _zone_kind == zone_kind:
			close_cut_overlay()
		else:
			zone_order_requested.emit(zone_kind)
	)


# Stato del bottone "Taglia" / "Estrai" (2026-10-09, `kind` ZONE_KIND_*): acceso con almeno una zona del lavoro e un
# individuo in età da lavoro con l'attrezzo; spento con il motivo nel tooltip (`reason`).
func set_zone_order_available(kind: String, available: bool, reason: String = "") -> void:
	_zone_available[kind] = available
	_zone_unavailable_reason[kind] = reason
	_apply_zone_available(kind)


func _zone_button(kind: String) -> Button:
	match kind:
		ZONE_KIND_QUARRY:
			return _quarry_button
		ZONE_KIND_GATHER:
			return _gather_button
		ZONE_KIND_HUNT:
			return _hunt_button
		ZONE_KIND_FISH:
			return _fish_button
		ZONE_KIND_MOW:
			return _mow_button
	return _cut_button


func _apply_zone_available(kind: String) -> void:
	var button := _zone_button(kind)
	if button == null:
		return
	var available := bool(_zone_available.get(kind, false))
	button.disabled = not available
	var button_tooltip_key: String = String({ZONE_KIND_QUARRY: "drawer_quarry_button_tooltip", ZONE_KIND_GATHER: "drawer_gather_button_tooltip", ZONE_KIND_HUNT: "drawer_hunt_button_tooltip", ZONE_KIND_FISH: "drawer_fish_button_tooltip", ZONE_KIND_MOW: "drawer_mow_button_tooltip"}.get(kind, "drawer_cut_button_tooltip"))
	_set_command_tooltip(button, tr(button_tooltip_key) if available else String(_zone_unavailable_reason.get(kind, "")))
	if not available and _cut_overlay != null and _cut_overlay.visible and _zone_kind == kind:
		close_cut_overlay()


# Stato del bottone "Produci": spento con il motivo nel tooltip se non c'è un edificio dove produrre.
func set_produce_available(available: bool) -> void:
	_produce_available = available
	_apply_produce_available()


func _apply_produce_available() -> void:
	if _produce_button == null:
		return
	_produce_button.disabled = not _produce_available
	if not _produce_available:
		close_produce_overlay()
	_set_command_tooltip(_produce_button, tr("drawer_produce_button_tooltip") if _produce_available else tr("drawer_produce_no_building"))


# Bottone di un comando: solo l'icona disegnata, al centro (2026-11-29); il nome resta nel meta "command_name" per il
# tooltip.
func _build_command_button(action: Dictionary) -> Button:
	var button := Button.new()
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(0.0, BUTTON_HEIGHT)
	button.focus_mode = Control.FOCUS_NONE
	button.set_meta("command_name", tr(String(action.get("tooltip_key", ""))))
	_set_command_tooltip(button, tr("task_assignment_coming_soon"))
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.add_child(center)
	var icon := _baked_command_icon(String(action.get("icon", "")), BUTTON_ICON_SIDE)
	center.add_child(icon)
	return button


# Tooltip di un bottone dei comandi: il nome sulla prima riga, poi la spiegazione o il motivo.
func _set_command_tooltip(button: Button, body: String) -> void:
	var command_name := String(button.get_meta("command_name", ""))
	button.tooltip_text = TooltipText.wrap(body if command_name == "" or body == "" else "%s
%s" % [command_name, body])


# "In coda" e "In corso" ad altezza fissa (2026-10-07, richiesta utente): si dividono la zona tra i bottoni in alto e
# "⚙ Regole di assegnazione" in basso in proporzione (QUEUED_STRETCH : IN_PROGRESS_STRETCH, circa 60/40), mai in base al
# numero di righe, separate da una linea. Ognuna ha il titolo sempre visibile e sotto il proprio scorrimento verticale,
# che compare solo se le righe non ci stanno, con lo spazio della barra sempre riservato (SCROLL_MODE_RESERVE: bottoni e
# X non si spostano quando la barra compare). Vuota: stessa altezza, "nessun compito" dentro.
# La zona è un Control semplice (non un contenitore): dentro, le sezioni a tutta zona e, sopra, lo strato delle regole
# di assegnazione, nascosto finché la sua riga non viene aperta.
func _build_list_section() -> void:
	var area := Control.new()
	area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(area)
	var sections := VBoxContainer.new()
	sections.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sections.add_theme_constant_override("separation", 6)
	area.add_child(sections)
	_sections_area = area
	# Velo degli strati modali: sopra le sezioni, sotto gli strati (aggiunti dopo), nascosto finché nessuno è aperto.
	_modal_shade = ColorRect.new()
	_modal_shade.color = MODAL_SHADE_COLOR
	_modal_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_shade.visible = false
	area.add_child(_modal_shade)
	_list_box = _build_section(sections, tr("task_assignment_list_section"), QUEUED_STRETCH)
	_list_title = _list_box.get_parent().get_parent().get_child(0) as Label
	_build_queue_filter_button()
	_setup_virtual_section(false, _list_box)
	sections.add_child(HSeparator.new())
	_in_progress_box = _build_section(
		sections, tr("task_assignment_in_progress_section"), IN_PROGRESS_STRETCH, tr("task_assignment_in_progress_tooltip")
	)
	# Solo le righe visibili anche qui (2026-12-07, passo 2: come "In coda").
	_setup_virtual_section(true, _in_progress_box)
	_build_workload_bar()
	# Strato ancorato in basso, alto quanto il suo contenuto (_fit_settings_overlay).
	_settings_overlay = PanelContainer.new()
	_settings_overlay.anchor_left = 0.0
	_settings_overlay.anchor_right = 1.0
	_settings_overlay.anchor_top = 1.0
	_settings_overlay.anchor_bottom = 1.0
	_settings_overlay.offset_left = 0.0
	_settings_overlay.offset_right = 0.0
	_settings_overlay.offset_bottom = 0.0
	_settings_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_settings_overlay.visible = false
	_settings_overlay.add_theme_stylebox_override("panel", _make_settings_overlay_style())
	area.add_child(_settings_overlay)
	_build_produce_overlay(area)
	_build_cut_overlay(area)
	_apply_list_entries(_pending_list_entries)
	_apply_in_progress_entries(_pending_in_progress_entries)


# Filtro della coda con un pulsante unico (2026-12-14, richiesta utente; prima una spunta "solo assegnabili"): riga
# "Lavori in coda: [Tutti] (62)". A ogni clic il pulsante passa da Tutti ad Assegnabili a Non assegnabili (fermi con un
# motivo nella seconda riga, o bloccati da te); il numero a destra conta i lavori del filtro scelto. Pulsante bordato,
# di un colore suo, per non sembrare un "Blocca". Solo vista, per la sessione.
enum QueueFilter { ALL, READY, STALLED }
const QUEUE_FILTER_KEYS := ["task_assignment_filter_all", "task_assignment_filter_ready", "task_assignment_filter_stalled"]
const QUEUE_FILTER_COLOR := Color(0.95, 0.78, 0.4)
var _queue_filter: int = QueueFilter.ALL
var _filter_button: Button = null
var _filter_count_label: Label = null
var _filter_counts: Array[int] = [0, 0, 0]


func _build_queue_filter_button() -> void:
	var section := _list_title.get_parent()
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 5)
	section.add_child(title_row)
	section.move_child(title_row, _list_title.get_index())
	section.remove_child(_list_title)
	_list_title.text = tr("task_assignment_list_section_label")
	_list_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(_list_title)
	_filter_button = Button.new()
	_filter_button.focus_mode = Control.FOCUS_NONE
	_filter_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_filter_button.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	_filter_button.tooltip_text = TooltipText.wrap(tr("task_assignment_filter_tooltip"))
	_filter_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_filter_button.add_theme_stylebox_override("normal", _make_filter_button_style(0.0))
	_filter_button.add_theme_stylebox_override("hover", _make_filter_button_style(0.18))
	_filter_button.add_theme_stylebox_override("pressed", _make_filter_button_style(0.3))
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color",
			"icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		_filter_button.add_theme_color_override(color_name, QUEUE_FILTER_COLOR)
	# Imbuto del filtro (come quello dei fogli di calcolo) a sinistra della scritta.
	_filter_button.icon = _make_filter_funnel_icon()
	_filter_button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_filter_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_filter_button.pressed.connect(func() -> void:
		_queue_filter = (_queue_filter + 1) % QUEUE_FILTER_KEYS.size()
		_update_queue_filter_button()
		_list_signature = "-"
		_apply_list_entries(_pending_list_entries)
	)
	title_row.add_child(_filter_button)
	_filter_count_label = Label.new()
	_filter_count_label.add_theme_font_size_override("font_size", SECTION_FONT_SIZE)
	_filter_count_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(_filter_count_label)
	_fix_filter_button_width()
	_update_queue_filter_button()


# Imbuto stilizzato bianco (il colore lo dà il tema del pulsante), con bordi sfumati: ogni pixel coperto in parte dal
# disegno prende un'opacità pari alla parte coperta (4x4 campioni per pixel).
const FILTER_ICON_SIZE := 12
const FILTER_FUNNEL_SHAPE := [
	Vector2(0.5, 1.0), Vector2(11.5, 1.0), Vector2(7.3, 6.0), Vector2(7.3, 10.0),
	Vector2(4.7, 11.5), Vector2(4.7, 6.0),
]


static func _make_filter_funnel_icon() -> ImageTexture:
	var polygon := PackedVector2Array(FILTER_FUNNEL_SHAPE)
	var image := Image.create(FILTER_ICON_SIZE, FILTER_ICON_SIZE, false, Image.FORMAT_RGBA8)
	for y in FILTER_ICON_SIZE:
		for x in FILTER_ICON_SIZE:
			var inside := 0
			for sy in 4:
				for sx in 4:
					if Geometry2D.is_point_in_polygon(Vector2(x + (sx + 0.5) / 4.0, y + (sy + 0.5) / 4.0), polygon):
						inside += 1
			image.set_pixel(x, y, Color(1, 1, 1, inside / 16.0))
	return ImageTexture.create_from_image(image)


# Larghezza fissa del pulsante (2026-12-14, richiesta utente): quella della scritta più lunga, così il numero a destra
# non si sposta cambiando filtro.
func _fix_filter_button_width() -> void:
	var font := _filter_button.get_theme_font("font")
	var font_size := _filter_button.get_theme_font_size("font_size")
	var widest := 0.0
	for key in QUEUE_FILTER_KEYS:
		widest = maxf(widest, font.get_string_size(tr(key), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	var style := _filter_button.get_theme_stylebox("normal")
	_filter_button.custom_minimum_size.x = ceilf(widest + FILTER_ICON_SIZE
		+ _filter_button.get_theme_constant("h_separation") + style.get_margin(SIDE_LEFT)
		+ style.get_margin(SIDE_RIGHT) + 2.0)


func _make_filter_button_style(fill_alpha: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(QUEUE_FILTER_COLOR.r, QUEUE_FILTER_COLOR.g, QUEUE_FILTER_COLOR.b, fill_alpha)
	style.set_border_width_all(1)
	style.border_color = QUEUE_FILTER_COLOR
	style.set_corner_radius_all(8)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 1
	style.content_margin_bottom = 1
	return style


func _update_queue_filter_button() -> void:
	if _filter_button == null:
		return
	_filter_button.text = tr(QUEUE_FILTER_KEYS[_queue_filter])
	_filter_count_label.text = "(%d)" % _filter_counts[_queue_filter]


# Una sezione dentro `parent`: titolo fuori dallo scorrimento, poi lo scorrimento che riempie l'altezza della sezione.
# Ritorna il contenitore delle righe.
# `title_tooltip` (2026-10-09): tooltip del titolo ("In corso": cosa compare e cosa no).
func _build_section(parent: Control, title: String, stretch: float, title_tooltip: String = "") -> VBoxContainer:
	var section := VBoxContainer.new()
	section.size_flags_vertical = Control.SIZE_EXPAND_FILL
	section.size_flags_stretch_ratio = stretch
	section.add_theme_constant_override("separation", 2)
	parent.add_child(section)
	var title_label := _section_title(title)
	if title_tooltip != "":
		title_label.tooltip_text = TooltipText.wrap(title_tooltip)
		title_label.mouse_filter = Control.MOUSE_FILTER_STOP
	section.add_child(title_label)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	section.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 1)
	scroll.add_child(box)
	return box


# Fondo pieno dello strato, dello stesso colore scuro che si vede nel cassetto: il colore dell'area interna (primo
# PanelContainer sopra questo pannello) composto sopra quello della cornice (il secondo, il cassetto), se è trasparente.
func _make_settings_overlay_style() -> StyleBoxFlat:
	return make_overlay_style(self)


# Stesso fondo per lo strato di un altro cassetto (2026-10-24: Regole di stoccaggio di WarehousePanel), `panel` = il
# contenuto del cassetto.
static func make_overlay_style(panel: Control) -> StyleBoxFlat:
	var panels: Array[PanelContainer] = []
	var node := panel.get_parent()
	while node != null and panels.size() < 2:
		if node is PanelContainer:
			panels.append(node as PanelContainer)
		node = node.get_parent()
	var style := StyleBoxFlat.new()
	style.bg_color = SETTINGS_OVERLAY_FALLBACK_COLOR
	if not panels.is_empty():
		var content_style := panels[0].get_theme_stylebox("panel") as StyleBoxFlat
		if content_style != null:
			var color := content_style.bg_color
			if color.a < 1.0 and panels.size() > 1:
				var frame_style := panels[1].get_theme_stylebox("panel") as StyleBoxFlat
				if frame_style != null:
					color = Color(frame_style.bg_color.r, frame_style.bg_color.g, frame_style.bg_color.b, 1.0).lerp(
						Color(color.r, color.g, color.b, 1.0), color.a
					)
			color.a = 1.0
			style.bg_color = color
	# Riquadro (2026-10-07, richiesta utente): bordo chiaro e angoli arrotondati, così si capisce che è un pannello a sé
	# sopra le sezioni.
	style.set_border_width_all(SETTINGS_OVERLAY_BORDER_WIDTH)
	style.border_color = SETTINGS_OVERLAY_BORDER_COLOR
	style.set_corner_radius_all(4)
	style.content_margin_left = 6
	style.content_margin_right = 6
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	return style


# Lavori in coda: {"key", "text", "enabled", "disabled_reason", "icon", "building_name", "locked", "waiting",
# "wait_seconds", "cancel_disabled", "cancel_tooltip", ...} (voci di GameScene._pending_entry). Prima di _ready restano
# da parte e vengono mostrati appena l'elenco esiste.
func set_listed_entries(entries: Array[Dictionary]) -> void:
	_pending_list_entries = entries
	if _list_box != null:
		_apply_list_entries(entries)


# Lavori in corso (2026-10-07): come quelli in coda, più "workers" (nomi di chi li fa, separati da virgola).
func set_in_progress_entries(entries: Array[Dictionary]) -> void:
	_pending_in_progress_entries = entries
	if _in_progress_box != null:
		_apply_in_progress_entries(entries)


# Titolo "Lavori in coda:" (2026-12-14: il numero sta a destra del pulsante del filtro). Assegnabile = non bloccato da te
# e senza un motivo nella seconda riga (l'attesa per l'assegnazione conta).
var _list_title: Label = null


func _apply_list_entries(entries: Array[Dictionary]) -> void:
	# Assegnabili in cima (2026-12-12, richiesta utente), poi i fermi e i bloccati: ognuno dei due gruppi nell'ordine di
	# priorità che aveva.
	var ready_entries: Array[Dictionary] = []
	var stalled_entries: Array[Dictionary] = []
	for entry in entries:
		if not bool(entry.get("locked", false)) and String(entry.get("status_text", "")) == "":
			ready_entries.append(entry)
		else:
			stalled_entries.append(entry)
	var ready_count := ready_entries.size()
	var total_count := entries.size()
	match _queue_filter:
		QueueFilter.READY:
			entries = ready_entries
		QueueFilter.STALLED:
			entries = stalled_entries
		_:
			ready_entries.append_array(stalled_entries)
			entries = ready_entries
	var counts: Array[int] = [total_count, ready_count, total_count - ready_count]
	if counts != _filter_counts:
		_filter_counts = counts
		_update_queue_filter_button()
	entries = _group_stalled_entries(entries)
	var signature := _entries_signature(entries)
	if signature == _list_signature:
		return
	_list_signature = signature
	var empty_text := tr("task_assignment_list_empty")
	if total_count > 0 and _queue_filter == QueueFilter.READY:
		empty_text = tr("task_assignment_list_empty_assignable")
	elif total_count > 0 and _queue_filter == QueueFilter.STALLED:
		empty_text = tr("task_assignment_list_empty_stalled")
	_fill_virtual(false, entries, empty_text)


# Voci ferme raggruppate (2026-12-10, richiesta utente: undici "Mucchio · Ossa / Scorte al massimo" una sotto l'altra):
# in coda, le voci non bloccate da te con un motivo nella seconda riga, stesso nome e stessa seconda riga, diventano una
# sola riga "Nome ×N" al posto della prima. Le assegnabili, le bloccate e quelle ferme da sole restano righe normali; il
# titolo conta sempre i lavori veri. Il gruppo tiene le sue voci in "group_members": il clic centra a giro una per volta,
# "Blocca" le blocca tutte, la X non c'è (troppi lavori cancellati con un clic). Solo vista: bacheca e fornitori invariati.
const GROUP_KEY_PREFIX := "group:"
var _group_click_index: Dictionary = {}  # chiave del gruppo -> prossima voce da centrare


static func _is_group_entry(entry: Dictionary) -> bool:
	return entry.has("group_members")


func _group_stalled_entries(entries: Array[Dictionary]) -> Array[Dictionary]:
	var members_by_key: Dictionary = {}
	var order: Array = []  # chiave del gruppo o voce singola, nell'ordine della prima comparsa
	for entry in entries:
		var status_text := String(entry.get("status_text", ""))
		if bool(entry.get("locked", false)) or status_text == "":
			order.append(entry)
			continue
		var entry_name := String(entry.get("building_name", entry.get("text", "")))
		var group_key := "%s%s|%s|%s" % [GROUP_KEY_PREFIX, entry_name, _row_status_text(entry, false), str(entry.get("enabled", true))]
		if not members_by_key.has(group_key):
			members_by_key[group_key] = []
			order.append(group_key)
		members_by_key[group_key].append(entry)
	var result: Array[Dictionary] = []
	for item in order:
		if item is Dictionary:
			result.append(item)
			continue
		var members: Array = members_by_key[item]
		if members.size() == 1:
			result.append(members[0])
			continue
		var group: Dictionary = (members[0] as Dictionary).duplicate()
		group["key"] = item
		group["group_members"] = members
		group["group_count"] = members.size()
		result.append(group)
	# Indici dei gruppi spariti tolti.
	for key in _group_click_index.keys():
		if not members_by_key.has(key):
			_group_click_index.erase(key)
	return result


func _apply_in_progress_entries(entries: Array[Dictionary]) -> void:
	var signature := _entries_signature(entries)
	if signature == _in_progress_signature:
		return
	_in_progress_signature = signature
	_fill_virtual(true, entries, tr("task_assignment_in_progress_empty"))


# Righe rifatte solo quando qualcosa di ciò che mostrano cambia davvero.
func _entries_signature(entries: Array[Dictionary]) -> String:
	var parts: PackedStringArray = []
	for entry in entries:
		parts.append(_entry_signature(entry))
	return "\n".join(parts)


# Ciò che una riga mostra: se non cambia, la riga si riusa così com'è. Il conto alla rovescia dell'attesa ("wait_seconds")
# resta fuori (2026-11-14): cambia ogni secondo e si aggiorna sull'etichetta della riga riusata (_refresh_row_status).
func _entry_signature(entry: Dictionary) -> String:
	return "%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s" % [
		"%s×%d" % [entry["key"], int(entry.get("group_count", 0))], entry.get("building_name", ""), entry.get("name_detail", ""), str(entry.get("icon", {})), str(entry.get("enabled", true)), str(entry.get("locked", false)),
		str(entry.get("waiting", false)), str(int(entry.get("wait_seconds", 0)) > 0), entry.get("workers", ""),
		str(entry.get("cancel_disabled", false)), entry.get("cancel_tooltip", "") + "|" + String(entry.get("status_text", "")) + "|" + str(entry.get("direct", false)) + str(entry.get("automatic", false)) + str(entry.get("cargo_return", false)) + str(entry.get("warehouse", false)) + "|" + String(entry.get("progress", "")) + "|" + String(entry.get("text", "")) + "|" + String(entry.get("disabled_reason", "")),
	]


# Righe per chiave (2026-10-24): si rifanno solo quelle la cui firma è cambiata, le nuove si aggiungono, quelle sparite
# si tolgono, le altre restano e vengono solo rimesse nell'ordine delle voci.
func _fill_box(box: VBoxContainer, entries: Array[Dictionary], in_progress: bool, empty_text: String) -> void:
	var old_rows: Dictionary = _rows_by_section[in_progress]
	var new_rows: Dictionary = {}
	var latest: Dictionary = {}
	var ordered: Array[Control] = []
	for entry in entries:
		var key := String(entry["key"])
		var signature := _entry_signature(entry)
		var row: Control = null
		if new_rows.has(key):
			# Chiave doppia (non attesa): riga a sé, non riusabile.
			row = _build_list_row(entry, in_progress)
		else:
			latest[key] = entry
			var old: Variant = old_rows.get(key)
			if old != null and old["signature"] == signature:
				row = old["row"]
				old_rows.erase(key)
				_refresh_row_status(row, entry, in_progress)
			else:
				row = _build_list_row(entry, in_progress)
			new_rows[key] = {"row": row, "signature": signature}
		ordered.append(row)
	_latest_entries[in_progress] = latest
	_rows_by_section[in_progress] = new_rows
	var kept: Dictionary = {}
	for row in ordered:
		kept[row] = true
	for child in box.get_children():
		if not kept.has(child):
			box.remove_child(child)
			child.queue_free()
	if entries.is_empty():
		var empty_label := Label.new()
		empty_label.text = empty_text
		empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_label.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
		empty_label.modulate = Color(1, 1, 1, 0.7)
		box.add_child(empty_label)
		return
	# Spostata solo la riga fuori posto (2026-11-14): ogni move_child fa riordinare il contenitore.
	for i in range(ordered.size()):
		var row := ordered[i]
		if row.get_parent() != box:
			box.add_child(row)
		if row.get_index() != i:
			box.move_child(row, i)


# Solo le righe visibili (2026-12-06, scatti col cassetto aperto: ogni voce era una riga da 10-15 pezzi anche fuori dallo
# scorrimento, fino a 13.000 oggetti 2D e +8-15 ms di GPU a fotogramma). Per sezione si tengono tutte le voci, ma esistono
# davvero solo le righe che cadono nella finestra dello scorrimento, più VIRTUAL_MARGIN_ROWS sopra e sotto; due spaziatori
# vuoti hanno l'altezza delle righe mancanti, così la barra di scorrimento resta giusta. Scorrendo, le righe che escono si
# tolgono e quelle che entrano si fanno (o si riusano, stessa firma di _fill_box). Altezza di una riga: misurata quando è
# stata visibile, altrimenti l'ultima misurata della sua forma (con o senza seconda riga).
# "In coda" (passo 1) e "In corso" (passo 2, 2026-12-07); _fill_box non è più usata dalle due sezioni.
const VIRTUAL_MARGIN_ROWS: int = 3
const VIRTUAL_FALLBACK_ROWS: int = 15
var _virtual_boxes: Dictionary = {}  # sezione -> VBoxContainer delle righe
var _virtual_scrolls: Dictionary = {}  # sezione -> ScrollContainer
var _virtual_spacers: Dictionary = {}  # sezione -> [spaziatore sopra, spaziatore sotto]
var _virtual_empty_labels: Dictionary = {}  # sezione -> Label "nessun compito"
var _virtual_entries: Dictionary = {false: [], true: []}
var _virtual_keys: Dictionary = {false: [], true: []}  # chiave unica per posizione (una chiave doppia ha il suo suffisso)
var _virtual_heights_by_key: Dictionary = {false: {}, true: {}}
var _virtual_heights_by_shape: Dictionary = {false: {false: 22.0, true: 30.0}, true: {false: 22.0, true: 30.0}}
var _virtual_update_queued: Dictionary = {false: false, true: false}


func _setup_virtual_section(in_progress: bool, box: VBoxContainer) -> void:
	var scroll := box.get_parent() as ScrollContainer
	_virtual_boxes[in_progress] = box
	_virtual_scrolls[in_progress] = scroll
	var spacers: Array[Control] = []
	for i in range(2):
		var spacer := Control.new()
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		spacer.visible = false
		box.add_child(spacer)
		spacers.append(spacer)
	_virtual_spacers[in_progress] = spacers
	var empty_label := Label.new()
	empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	empty_label.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	empty_label.modulate = Color(1, 1, 1, 0.7)
	empty_label.visible = false
	box.add_child(empty_label)
	_virtual_empty_labels[in_progress] = empty_label
	scroll.get_v_scroll_bar().value_changed.connect(func(_value: float) -> void: _queue_virtual_update(in_progress))
	scroll.resized.connect(func() -> void: _queue_virtual_update(in_progress))


func _fill_virtual(in_progress: bool, entries: Array[Dictionary], empty_text: String) -> void:
	var latest: Dictionary = {}
	var keys: Array[String] = []
	var used: Dictionary = {}
	for i in range(entries.size()):
		var key := String(entries[i]["key"])
		if not latest.has(key):
			latest[key] = entries[i]
		if used.has(key):
			key = "%s#%d" % [key, i]
		used[key] = true
		keys.append(key)
	_latest_entries[in_progress] = latest
	_virtual_entries[in_progress] = entries
	_virtual_keys[in_progress] = keys
	# Altezze misurate solo delle voci ancora presenti.
	var heights: Dictionary = _virtual_heights_by_key[in_progress]
	for key in heights.keys():
		if not used.has(key):
			heights.erase(key)
	var empty_label: Label = _virtual_empty_labels[in_progress]
	empty_label.text = empty_text
	empty_label.visible = entries.is_empty()
	_update_virtual_window(in_progress, true)


# Scorrimento e cambio d'altezza: una sola volta per fotogramma, a fine fotogramma (i margini coprono il ritardo).
func _queue_virtual_update(in_progress: bool) -> void:
	if _virtual_update_queued[in_progress]:
		return
	_virtual_update_queued[in_progress] = true
	_run_virtual_update.call_deferred(in_progress)


func _run_virtual_update(in_progress: bool) -> void:
	_virtual_update_queued[in_progress] = false
	_update_virtual_window(in_progress, true)


func _virtual_row_height(in_progress: bool, key: String, entry: Dictionary) -> float:
	var heights: Dictionary = _virtual_heights_by_key[in_progress]
	if heights.has(key):
		return float(heights[key])
	return float(_virtual_heights_by_shape[in_progress][_row_status_text(entry, in_progress) != ""])


# `remeasure`: se una riga visibile risulta di un'altezza diversa da quella supposta, rifà i conti una seconda volta.
func _update_virtual_window(in_progress: bool, remeasure: bool) -> void:
	var box: VBoxContainer = _virtual_boxes[in_progress]
	var scroll: ScrollContainer = _virtual_scrolls[in_progress]
	var spacers: Array = _virtual_spacers[in_progress]
	var entries: Array = _virtual_entries[in_progress]
	var keys: Array = _virtual_keys[in_progress]
	var count := entries.size()
	var separation := float(box.get_theme_constant("separation"))
	var tops := PackedFloat32Array()
	var heights := PackedFloat32Array()
	tops.resize(count)
	heights.resize(count)
	var view_top := float(scroll.scroll_vertical)
	var view_bottom := view_top + scroll.size.y
	var first := -1
	var last := -1
	var y := 0.0
	for i in range(count):
		var h := _virtual_row_height(in_progress, String(keys[i]), entries[i])
		tops[i] = y
		heights[i] = h
		if y + h >= view_top and y <= view_bottom:
			if first < 0:
				first = i
			last = i
		y += h + separation
	var total := maxf(y - separation, 0.0)
	if count > 0 and (last < 0 or scroll.size.y <= 0.0):
		# Prima dell'impaginazione (altezza ancora 0) o scorrimento oltre la fine: le prime righe.
		first = 0
		last = mini(count, VIRTUAL_FALLBACK_ROWS) - 1
	if count > 0:
		first = maxi(0, first - VIRTUAL_MARGIN_ROWS)
		last = mini(count - 1, last + VIRTUAL_MARGIN_ROWS)
	# Righe della finestra: riusate se la firma non è cambiata, le altre fatte; quelle uscite tolte.
	var old_rows: Dictionary = _rows_by_section[in_progress]
	var new_rows: Dictionary = {}
	var ordered: Array[Control] = []
	if count > 0:
		for i in range(first, last + 1):
			var entry: Dictionary = entries[i]
			var key := String(keys[i])
			var signature := _entry_signature(entry)
			var row: Control = null
			var old: Variant = old_rows.get(key)
			if old != null and old["signature"] == signature:
				row = old["row"]
				old_rows.erase(key)
				_refresh_row_status(row, entry, in_progress)
			else:
				row = _build_list_row(entry, in_progress)
			new_rows[key] = {"row": row, "signature": signature}
			ordered.append(row)
	for key in old_rows:
		var gone: Control = old_rows[key]["row"]
		if is_instance_valid(gone):
			if gone.get_parent() == box:
				box.remove_child(gone)
			gone.queue_free()
	_rows_by_section[in_progress] = new_rows
	# Ordine nel contenitore: spaziatore sopra, righe, spaziatore sotto, scritta "vuota". Spostata solo la riga fuori posto.
	var top_spacer: Control = spacers[0]
	var bottom_spacer: Control = spacers[1]
	for i in range(ordered.size()):
		var row := ordered[i]
		if row.get_parent() != box:
			box.add_child(row)
		if row.get_index() != i + 1:
			box.move_child(row, i + 1)
	if bottom_spacer.get_index() != ordered.size() + 1:
		box.move_child(bottom_spacer, ordered.size() + 1)
	# Altezze vere delle righe visibili.
	var changed := false
	for j in range(ordered.size()):
		var i := first + j
		var measured := ordered[j].get_combined_minimum_size().y
		if measured <= 0.0:
			continue
		_virtual_heights_by_key[in_progress][String(keys[i])] = measured
		_virtual_heights_by_shape[in_progress][_row_status_text(entries[i], in_progress) != ""] = measured
		if absf(measured - heights[i]) > 0.5:
			changed = true
			heights[i] = measured
	if changed and remeasure:
		_update_virtual_window(in_progress, false)
		return
	# Spaziatori: l'altezza delle righe che mancano sopra e sotto (la separazione del contenitore conta già una volta).
	top_spacer.visible = count > 0 and first > 0
	if top_spacer.visible:
		top_spacer.custom_minimum_size = Vector2(0.0, maxf(tops[first] - separation, 0.0))
	bottom_spacer.visible = count > 0 and last < count - 1
	if bottom_spacer.visible:
		bottom_spacer.custom_minimum_size = Vector2(0.0, maxf(total - (tops[last] + heights[last]) - separation, 0.0))


# La voce più recente con la stessa chiave (riga riusata), altrimenti quella con cui la riga è nata.
func _latest_entry(in_progress: bool, entry: Dictionary) -> Dictionary:
	return _latest_entries[in_progress].get(String(entry["key"]), entry)


# Riga: icona (dell'edificio; per una demolizione la dinamite del bottone "Demolisci"), nome (troncato con i puntini,
# intero nel tooltip) con sotto una seconda riga più piccola, "Bloccato" se lo è, poi "Blocca"/"Sblocca" (testo sempre
# intero) e, staccata, la X piccola che cancella il lavoro (cancel_requested; spenta con il motivo nel tooltip).
# Seconda riga: in coda "In attesa di assegnazione" (col conto alla rovescia durante l'attesa per l'assegnazione a
# mano), in corso i nomi di chi lo fa. In corso, al posto di Blocca/Sblocca, "Rimetti in coda" (requeue_requested).
# Clic su tutta la riga (non sui bottoni) = centra la visuale; voce che non si può centrare: nome spento, spiegazione
# nel tooltip. Bloccato:
# icona, nome e scritta attenuati, i bottoni no.
# Etichetta di stato della riga (seconda riga: chi lavora, motivo, attesa, avanzamento), conservata come meta per
# aggiornarne il testo senza rifare la riga.
const STATUS_LABEL_META := &"status_label"


# Testo della seconda riga.
func _row_status_text(entry: Dictionary, in_progress: bool) -> String:
	var locked := bool(entry.get("locked", false))
	var status_text := ""
	if in_progress:
		status_text = String(entry.get("workers", ""))
	elif not locked and String(entry.get("status_text", "")) != "":
		# Lavoro impossibile per ora (2026-10-07, es. "Nessun magazzino lo accetta"): il motivo, senza conto alla rovescia.
		status_text = String(entry["status_text"])
	elif not locked and bool(entry.get("waiting", false)):
		var wait_seconds := int(entry.get("wait_seconds", 0))
		status_text = tr("task_assignment_waiting") + ((" (%d)" % wait_seconds) if wait_seconds > 0 else "")
	# Avanzamento dell'ordine (2026-10-11, "progress", es. "1/5"): nella seconda riga, accanto a chi lo fa o allo stato.
	var progress := String(entry.get("progress", ""))
	if progress != "":
		status_text = progress if status_text == "" else "%s · %s" % [status_text, progress]
	return status_text


# Riga riusata: solo il conto alla rovescia può essere cambiato fuori dalla firma.
func _refresh_row_status(row: Control, entry: Dictionary, in_progress: bool) -> void:
	if not row.has_meta(STATUS_LABEL_META):
		return
	var status_label: Label = row.get_meta(STATUS_LABEL_META)
	var status_text := _row_status_text(entry, in_progress)
	if is_instance_valid(status_label) and status_label.text != status_text:
		status_label.text = status_text
		status_label.tooltip_text = TooltipText.wrap(status_text)


func _build_list_row(entry: Dictionary, in_progress: bool) -> Control:
	var enabled := bool(entry.get("enabled", true))
	var locked := bool(entry.get("locked", false)) and not in_progress
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var icon := _build_entry_icon(entry)
	if bool(entry.get("warehouse", false)):
		icon = _with_warehouse_badge(icon)
	if locked:
		icon.modulate = LOCKED_MODULATE
	row.add_child(icon)
	var label := Label.new()
	label.text = String(entry.get("building_name", entry.get("text", "")))
	var grouped := _is_group_entry(entry) and not in_progress
	if grouped:
		label.text += " ×%d" % int(entry["group_count"])
	label.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# PASS (2026-10-07): il tooltip resta, il clic arriva alla riga intera (ClickableRow in fondo).
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.tooltip_text = TooltipText.wrap(String(entry.get("text", "")) if enabled else "%s\n%s" % [entry.get("text", ""), entry.get("disabled_reason", "")])
	if not enabled:
		label.modulate = DISABLED_MODULATE
	if locked and enabled:
		label.modulate = LOCKED_MODULATE
	# Seconda riga più piccola sotto il nome, così la riga resta nella larghezza del cassetto.
	var name_box := VBoxContainer.new()
	name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_box.alignment = BoxContainer.ALIGNMENT_CENTER
	name_box.add_theme_constant_override("separation", 0)
	# Testo piccolo accanto al nome (2026-10-07, "name_detail", es. i giorni rimasti di un corpo): sulla stessa riga; se
	# manca lo spazio si accorcia lui con i puntini, non il nome.
	var name_detail := String(entry.get("name_detail", ""))
	if name_detail != "":
		# Il nome non si accorcia mai (2026-10-07, bugfix: con i puntini ancora attivi la sua larghezza minima era quella
		# dei soli puntini e il nome spariva).
		label.size_flags_horizontal = Control.SIZE_FILL
		label.clip_text = false
		label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		var name_line := HBoxContainer.new()
		name_line.add_theme_constant_override("separation", 4)
		name_line.add_child(label)
		var detail_label := Label.new()
		detail_label.text = name_detail
		detail_label.add_theme_font_size_override("font_size", LIST_FONT_SIZE - 2)
		detail_label.clip_text = true
		detail_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		detail_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		detail_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		detail_label.modulate = label.modulate
		name_line.add_child(detail_label)
		name_box.add_child(name_line)
	else:
		name_box.add_child(label)
	var status_text := _row_status_text(entry, in_progress)
	var status_label_ref: Label = null
	if status_text != "":
		var status_label := Label.new()
		status_label_ref = status_label
		status_label.text = status_text
		status_label.tooltip_text = TooltipText.wrap(status_text)
		status_label.mouse_filter = Control.MOUSE_FILTER_PASS
		status_label.add_theme_font_size_override("font_size", LIST_FONT_SIZE - 2)
		status_label.clip_text = true
		status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		status_label.modulate = WAITING_MODULATE
		# Prova 2026-11-26: la seconda riga di un lavoro in corso (chi lo fa) ha il suo clic, che va sul pipottino; il
		# resto della riga va sul posto (vedi SPLIT_IN_PROGRESS_CLICK e il ClickableRow in fondo).
		if in_progress and SPLIT_IN_PROGRESS_CLICK and enabled:
			status_label.mouse_entered.connect(func() -> void: status_label.modulate = WORKER_HOVER_MODULATE)
			status_label.mouse_exited.connect(func() -> void: status_label.modulate = WAITING_MODULATE)
			status_label.gui_input.connect(func(event: InputEvent) -> void:
				if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
					status_label.accept_event()
					entry_activated.emit(_latest_entry(in_progress, entry))
			)
		name_box.add_child(status_label)
	row.add_child(name_box)
	if locked:
		var locked_label := Label.new()
		locked_label.text = tr("task_assignment_locked")
		locked_label.add_theme_font_size_override("font_size", LIST_FONT_SIZE - 1)
		locked_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		locked_label.modulate = LOCKED_MODULATE
		row.add_child(locked_label)
	# In coda: Blocca/Sblocca. In corso (2026-10-07): "Rimetti in coda" — larghezza intera, è il nome a accorciarsi.
	var state_button := Button.new()
	state_button.focus_mode = Control.FOCUS_NONE
	state_button.add_theme_font_size_override("font_size", LIST_FONT_SIZE - 2)
	_make_compact(state_button)
	if in_progress and bool(entry.get("direct", false)):
		# Comando diretto (2026-10-09): "Diretto" piccolo, non cliccabile, largo quanto "Rimetti in coda" (il bottone resta
		# sotto, invisibile e senza mouse, solo per dare la larghezza).
		state_button.text = tr("task_assignment_requeue")
		state_button.modulate = Color(1, 1, 1, 0)
		state_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		state_button.disabled = true
		var direct_holder := MarginContainer.new()
		direct_holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		direct_holder.add_child(state_button)
		var direct_label := Label.new()
		# "Automatico" (2026-10-09, "Cerca lavoro"): partito da solo, stesso stile di "Diretto".
		var automatic := bool(entry.get("automatic", false))
		direct_label.text = tr("task_assignment_automatic") if automatic else tr("task_assignment_direct")
		direct_label.tooltip_text = TooltipText.wrap(tr("task_assignment_automatic_tooltip") if automatic else tr("task_assignment_direct_tooltip"))
		# "Riporta il carico" (2026-10-10): carico della task annullata riportato al magazzino, stesso stile.
		if bool(entry.get("cargo_return", false)):
			direct_label.text = tr("task_assignment_cargo_return")
			direct_label.tooltip_text = TooltipText.wrap(tr("task_assignment_cargo_return_tooltip"))
		direct_label.mouse_filter = Control.MOUSE_FILTER_STOP
		direct_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		direct_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		direct_label.add_theme_font_size_override("font_size", LIST_FONT_SIZE - 2)
		direct_label.modulate = WAITING_MODULATE
		direct_holder.add_child(direct_label)
		row.add_child(direct_holder)
	elif in_progress:
		state_button.text = tr("task_assignment_requeue")
		state_button.tooltip_text = TooltipText.wrap(tr("task_assignment_requeue_tooltip"))
		state_button.pressed.connect(func() -> void: requeue_requested.emit(_latest_entry(in_progress, entry)))
	else:
		state_button.text = tr("task_assignment_unlock") if locked else tr("task_assignment_lock")
		state_button.pressed.connect(func() -> void:
			if locked:
				unlock_requested.emit(_latest_entry(in_progress, entry))
				return
			var latest := _latest_entry(in_progress, entry)
			# Gruppo: tutte le sue voci bloccate (tornano righe singole, i bloccati non si raggruppano).
			if _is_group_entry(latest):
				for member in (latest["group_members"] as Array).duplicate():
					lock_requested.emit(member)
			else:
				lock_requested.emit(latest)
		)
		if grouped:
			state_button.tooltip_text = TooltipText.wrap(tr("task_assignment_lock_group_tooltip").format({"count": int(entry["group_count"])}))
	if state_button.get_parent() == null:
		row.add_child(state_button)
	# Stacco tra "Blocca" e la X, per non premerla per sbaglio.
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(CANCEL_BUTTON_GAP, 0.0)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(gap)
	var cancel_button := Button.new()
	cancel_button.text = "✕"
	cancel_button.focus_mode = Control.FOCUS_NONE
	cancel_button.add_theme_font_size_override("font_size", LIST_FONT_SIZE - 2)
	cancel_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cancel_button.disabled = bool(entry.get("cancel_disabled", false))
	cancel_button.tooltip_text = TooltipText.wrap(String(entry.get("cancel_tooltip", "")))
	cancel_button.pressed.connect(func() -> void: cancel_requested.emit(_latest_entry(in_progress, entry)))
	# Riga "Automatico" (2026-10-09): niente X — resta solo il suo posto, invisibile, per l'allineamento delle colonne.
	# Riga di un gruppo (2026-12-10): niente X, stesso posto invisibile.
	if bool(entry.get("automatic", false)) or bool(entry.get("cargo_return", false)) or grouped:
		cancel_button.modulate = Color(1, 1, 1, 0)
		cancel_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cancel_button.disabled = true
		cancel_button.tooltip_text = ""
	row.add_child(cancel_button)
	# Riga intera cliccabile (2026-10-07, prima solo il nome): centra e seleziona (entry_activated), illuminata al
	# passaggio del mouse; i bottoni tengono il loro clic. Spenta se la voce non si può centrare.
	var clickable_row := ClickableRow.new()
	clickable_row.clickable = enabled
	clickable_row.add_child(row)
	clickable_row.clicked.connect(func() -> void:
		var latest := _latest_entry(in_progress, entry)
		# Prova 2026-11-26: lavoro in corso → il posto (GameScene ripiega sul pipottino se il lavoro non ne ha uno).
		if in_progress and SPLIT_IN_PROGRESS_CLICK:
			latest = latest.duplicate()
			latest["target_click"] = true
		# Gruppo (2026-12-10): una voce per clic, a giro.
		if _is_group_entry(latest):
			var members: Array = latest["group_members"]
			var group_key := String(latest["key"])
			var index := int(_group_click_index.get(group_key, 0)) % members.size()
			_group_click_index[group_key] = index + 1
			latest = members[index]
		entry_activated.emit(latest)
	)
	if status_label_ref != null:
		clickable_row.set_meta(STATUS_LABEL_META, status_label_ref)
	return clickable_row


# Bottone più piccolo (2026-10-11): gli stili del tema con margini interni ridotti, letti quando entra nell'albero.
func _make_compact(button: Button) -> void:
	button.ready.connect(func() -> void:
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			if not _compact_styles.has(state):
				var style := button.get_theme_stylebox(state)
				if style == null:
					continue
				var compact := style.duplicate() as StyleBox
				compact.content_margin_left = COMPACT_BUTTON_PADDING_X
				compact.content_margin_right = COMPACT_BUTTON_PADDING_X
				compact.content_margin_top = COMPACT_BUTTON_PADDING_Y
				compact.content_margin_bottom = COMPACT_BUTTON_PADDING_Y
				_compact_styles[state] = compact
			button.add_theme_stylebox_override(state, _compact_styles[state])
	)


# Icona della riga, decisa dal tipo di lavoro (2026-10-07, generica — GameScene._job_board_drawer_entry, chiave "icon"):
# {"building_command": BuildingCommandIcon.KIND_*} = icona disegnata del pannello edificio (la dinamite per la
# demolizione); {"command": chiave di IconRegistry.COMMAND_ICON_NODES} = icona di comando; altrimenti
# {"building_type": tipo} = l'edificio.
# Ordine creato dal magazzino (2026-10-11, WarehouseManagerService.request_stock): l'icona del lavoro con un piccolo magazzino
# (WarehouseIcon) nell'angolo in basso a destra, su un riquadro scuro; il tooltip spiega da dove viene l'ordine.
const WAREHOUSE_BADGE_RATIO: float = 0.6
const WAREHOUSE_BADGE_BG := Color(0.08, 0.09, 0.11, 0.9)


func _with_warehouse_badge(icon: Control) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(LIST_ICON_SIDE, LIST_ICON_SIDE)
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	holder.mouse_filter = Control.MOUSE_FILTER_PASS
	holder.tooltip_text = TooltipText.wrap(tr("task_assignment_warehouse_tag_tooltip"))
	icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(icon)
	var side := LIST_ICON_SIDE * WAREHOUSE_BADGE_RATIO
	var badge := Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = WAREHOUSE_BADGE_BG
	style.set_corner_radius_all(2)
	badge.add_theme_stylebox_override("panel", style)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.position = Vector2(LIST_ICON_SIDE - side + 2.0, LIST_ICON_SIDE - side + 2.0)
	badge.size = Vector2(side, side)
	var crates := BakedIcon.create("warehouse_badge", side, _new_warehouse_icon)
	crates.set_anchors_preset(Control.PRESET_FULL_RECT)
	badge.add_child(crates)
	holder.add_child(badge)
	return holder


func _build_entry_icon(entry: Dictionary) -> Control:
	var icon_spec: Dictionary = entry.get("icon", {})
	# {"text": emoji} (2026-10-07, es. il 💀 dei corpi): il simbolo centrato nel riquadro dell'icona.
	if icon_spec.has("text"):
		var symbol := Label.new()
		symbol.text = String(icon_spec["text"])
		symbol.add_theme_font_size_override("font_size", LIST_FONT_SIZE + 1)
		symbol.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		symbol.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		symbol.custom_minimum_size = Vector2(LIST_ICON_SIDE, LIST_ICON_SIDE)
		symbol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		return symbol
	if icon_spec.has("building_command"):
		var kind := String(icon_spec["building_command"])
		var command_icon := BakedIcon.create("building_command:" + kind, LIST_ICON_SIDE, _new_building_command_icon.bind(kind))
		command_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		return command_icon
	# {"resource": nome} (2026-10-09, ordini di produzione): icona della risorsa sul suo colore, come le chip del pannello
	# edificio; senza icona l'emoji o l'iniziale.
	if icon_spec.has("resource"):
		var resource_name := String(icon_spec["resource"])
		var chip := ColorRect.new()
		chip.color = IconRegistry.get_resource_color(resource_name)
		chip.custom_minimum_size = Vector2(LIST_ICON_SIDE, LIST_ICON_SIDE)
		chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var resource_icon: Control = null
		if IconRegistry.get_icon_texture(resource_name) != null:
			resource_icon = IconRegistry.get_icon_texture_node(resource_name)
		elif IconRegistry.has_drawn_resource_icon(resource_name):
			resource_icon = BakedIcon.create("resource:" + resource_name, LIST_ICON_SIDE, IconRegistry.get_resource_icon_node.bind(resource_name))
		if resource_icon == null:
			var initial := Label.new()
			var emoji := IconRegistry.get_resource_icon(resource_name)
			initial.text = emoji if emoji != "" else resource_name.substr(0, 1).to_upper()
			initial.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
			initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			resource_icon = initial
		resource_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
		resource_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(resource_icon)
		return chip
	if icon_spec.has("command"):
		var icon := _baked_command_icon(String(icon_spec["command"]), LIST_ICON_SIDE)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		return icon
	var building_type := String(icon_spec.get("building_type", ""))
	if IconRegistry.BUILDING_ICON_NODES.has(building_type):
		return BakedIcon.create("building:" + building_type, LIST_ICON_SIDE, IconRegistry.get_building_icon_node.bind(building_type))
	return IconRegistry.build_building_icon_box(building_type, LIST_ICON_SIDE)


# Icone disegnate del cassetto come immagini (2026-12-07, BakedIcon): un rettangolo con texture invece di decine di
# poligoni per icona. Le fabbriche sono statiche: BakedIcon le richiama anche dopo, per cuocere l'immagine.
static func _baked_command_icon(command_icon_key: String, side: float) -> BakedIcon:
	return BakedIcon.create("command:" + command_icon_key, side, _new_command_icon.bind(command_icon_key))


static func _new_command_icon(command_icon_key: String) -> Control:
	return IconRegistry.get_command_button_icon_node(command_icon_key)


static func _new_building_command_icon(kind: String) -> Control:
	var command_icon := BuildingCommandIcon.new()
	command_icon.kind = kind
	return command_icon


static func _new_warehouse_icon() -> Control:
	return WarehouseIcon.new()


# Regole di assegnazione (2026-10-07, richiesta utente — era "Impostazioni"): riga "⚙ Regole di assegnazione" in fondo
# al cassetto, chiusa all'apertura del cassetto; un clic apre lo strato (_settings_overlay), un secondo lo richiude. Lo
# strato parte dalla riga in basso e sale solo quanto serve alle voci, al massimo fino alla zona delle due sezioni:
# oltre, le voci scorrono. Sopra, il resto delle due sezioni resta visibile e fermo. Una voce = una riga in _settings_box
# (attesa, mucchi, priorità). Attesa e mucchi in UserOptions, la priorità nella partita (2026-10-08, via GameScene), tutto
# applicato appena cambia. Niente "Salva e chiudi" (2026-10-16, richiesta utente — doppione della riga ⚙, e le Regole di
# stoccaggio non l'hanno): si chiude dalla riga o con Esc, e la chiusura applica anche il numero scritto e non confermato.
func _build_settings_section() -> void:
	add_child(HSeparator.new())
	var toggle := Button.new()
	toggle.text = tr("task_assignment_settings")
	toggle.flat = true
	toggle.toggle_mode = true
	toggle.focus_mode = Control.FOCUS_NONE
	toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	toggle.add_theme_font_size_override("font_size", SECTION_FONT_SIZE)
	add_child(toggle)
	_settings_toggle = toggle
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_settings_overlay.add_child(scroll)
	_settings_box = VBoxContainer.new()
	_settings_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings_box.add_theme_constant_override("separation", 4)
	scroll.add_child(_settings_box)
	# Voci divise da un tratteggio (2026-10-17, richiesta utente).
	DashedSeparator.add_item(_settings_box, _build_wait_setting_row())
	DashedSeparator.add_item(_settings_box, _build_auto_repair_setting_row())
	DashedSeparator.add_item(_settings_box, _build_auto_clear_rubble_setting_row())
	DashedSeparator.add_item(_settings_box, _build_return_borrowed_tools_setting_row())
	DashedSeparator.add_item(_settings_box, _build_take_bag_setting_row())
	_take_waterskin_row = _build_take_waterskin_setting_row()
	DashedSeparator.add_item(_settings_box, _take_waterskin_row)
	if _take_waterskin_row.get_index() > 0:
		_take_waterskin_separator = _settings_box.get_child(_take_waterskin_row.get_index() - 1)
	_apply_take_waterskin_available()
	DashedSeparator.add_item(_settings_box, _build_wear_apparel_setting_row())
	DashedSeparator.add_item(_settings_box, _build_single_builder_setting_row())
	if _pit_drive_shown:
		DashedSeparator.add_item(_settings_box, _build_pit_drive_setting_row())
	DashedSeparator.add_item(_settings_box, _build_collect_piles_setting_row())
	DashedSeparator.add_item(_settings_box, _build_empty_outputs_setting_row())
	_build_priority_setting(_settings_box)
	toggle.toggled.connect(_on_settings_toggled)
	_sections_area.resized.connect(_fit_settings_overlay)
	_settings_box.minimum_size_changed.connect(_fit_settings_overlay)


# Chiude lo strato come un clic sulla riga in basso (Esc).
func _close_settings_overlay() -> void:
	_settings_toggle.button_pressed = false


func _on_settings_toggled(pressed: bool) -> void:
	if not pressed:
		# Il numero scritto a mano e non ancora confermato vale anche chiudendo (apply(), come Invio — il salvataggio
		# avviene in value_changed, _store_wait_setting).
		if _wait_spin != null:
			_wait_spin.apply()
		if _auto_repair_spin != null:
			_auto_repair_spin.apply()
	_settings_overlay.visible = pressed
	if pressed:
		# Un solo strato alla volta (2026-10-09): le regole chiudono "Produci" e "Taglia".
		close_produce_overlay()
		close_cut_overlay()
		_fit_settings_overlay()
		# Di nuovo a disposizione assestata: le voci che vanno a capo hanno l'altezza vera solo con la larghezza vera.
		_fit_settings_overlay.call_deferred()
	_update_modal_state()


# Altezza dello strato: voci + margini del fondo, al massimo l'altezza della zona delle due sezioni.
func _fit_settings_overlay() -> void:
	if _settings_overlay == null or _sections_area == null or not _settings_overlay.visible:
		return
	var style := _settings_overlay.get_theme_stylebox("panel")
	var margins := style.get_minimum_size().y if style != null else 0.0
	var wanted := margins + _settings_box.get_combined_minimum_size().y
	var height := minf(wanted, _sections_area.size.y)
	if not is_equal_approx(_settings_overlay.offset_top, -height):
		_settings_overlay.offset_top = -height


# Attesa prima dell'assegnazione automatica (JobBoardService.get_manual_assign_window_seconds): secondi 0..30, passo 1.
# Applicata e salvata appena cambia (value_changed): con le frecce e la rotella subito; il numero scritto a mano quando si
# preme Invio o si esce dalla casella (apply(), stesso accorgimento di CountChoiceDialog). Chiudere lo strato non salva
# nulla di suo.
func _build_wait_setting_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var label := Label.new()
	label.text = tr("task_assignment_setting_wait")
	label.tooltip_text = TooltipText.wrap(tr("task_assignment_setting_wait_tooltip"))
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	row.add_child(label)
	var spin := SpinBox.new()
	spin.min_value = JobBoardService.MANUAL_ASSIGN_WINDOW_MIN_SECONDS
	spin.max_value = JobBoardService.MANUAL_ASSIGN_WINDOW_MAX_SECONDS
	spin.step = 1
	spin.rounded = true
	spin.value = JobBoardService.get_manual_assign_window_seconds()
	spin.tooltip_text = TooltipText.wrap(tr("task_assignment_setting_wait_tooltip"))
	spin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(spin)
	_wait_spin = spin
	spin.value_changed.connect(func(value: float) -> void: _store_wait_setting(int(value)))
	var line_edit := spin.get_line_edit()
	line_edit.text_submitted.connect(func(_text: String) -> void: spin.apply())
	line_edit.focus_exited.connect(func() -> void: spin.apply())
	return row


# Riparazione automatica (2026-10-10, JobBoardService.get_auto_repair_percent): "Ripara gli edifici sotto il …%", da 0 a
# 70 a passi di 10, stessa riga della voce dell'attesa. Dato della partita (GameData), come la priorità: il valore arriva
# da GameScene (set_auto_repair_percent, prima di _ready) e ogni cambio esce con auto_repair_percent_changed; GameScene se
# ne accorge al giro successivo della coda e ricontrolla subito gli edifici.
func set_auto_repair_percent(percent: int) -> void:
	_auto_repair_percent = JobBoardService.clamp_auto_repair_percent(percent)


func _build_auto_repair_setting_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var label := Label.new()
	label.text = tr("task_assignment_setting_auto_repair")
	label.tooltip_text = TooltipText.wrap(tr("task_assignment_setting_auto_repair_tooltip"))
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	row.add_child(label)
	var spin := SpinBox.new()
	spin.min_value = JobBoardService.AUTO_REPAIR_MIN_PERCENT
	spin.max_value = JobBoardService.AUTO_REPAIR_MAX_PERCENT
	spin.step = JobBoardService.AUTO_REPAIR_STEP_PERCENT
	spin.rounded = true
	spin.suffix = "%"
	spin.value = _auto_repair_percent
	spin.tooltip_text = TooltipText.wrap(tr("task_assignment_setting_auto_repair_tooltip"))
	spin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(spin)
	_auto_repair_spin = spin
	spin.value_changed.connect(func(value: float) -> void: _store_auto_repair_setting(int(value)))
	var line_edit := spin.get_line_edit()
	line_edit.text_submitted.connect(func(_text: String) -> void: spin.apply())
	line_edit.focus_exited.connect(func() -> void: spin.apply())
	return row


func _store_auto_repair_setting(percent: int) -> void:
	var clamped := JobBoardService.clamp_auto_repair_percent(percent)
	if _auto_repair_percent == clamped:
		return
	_auto_repair_percent = clamped
	auto_repair_percent_changed.emit(clamped)


# Regola "Sgombera sempre le macerie" (2026-10-10): spunta, spenta all'inizio. Dato della partita come la soglia della
# riparazione: il valore arriva da GameScene (set_auto_clear_rubble, prima di _ready) e ogni cambio esce con
# auto_clear_rubble_changed, subito (come le altre spunte).
func set_auto_clear_rubble(enabled: bool) -> void:
	_auto_clear_rubble = enabled


func _build_auto_clear_rubble_setting_row() -> Control:
	var check := CheckBox.new()
	check.text = tr("task_assignment_setting_auto_clear_rubble")
	check.tooltip_text = TooltipText.wrap(tr("task_assignment_setting_auto_clear_rubble_tooltip"))
	check.focus_mode = Control.FOCUS_NONE
	check.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	check.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	check.button_pressed = _auto_clear_rubble
	check.toggled.connect(func(pressed: bool) -> void:
		if _auto_clear_rubble == pressed:
			return
		_auto_clear_rubble = pressed
		auto_clear_rubble_changed.emit(pressed)
	)
	return check


# Regola "Riponi gli attrezzi presi per un lavoro" (2026-10-11): spunta, accesa all'inizio. Dato della partita come lo
# sgombero delle macerie: il valore arriva da GameScene (set_return_borrowed_tools, prima di _ready), ogni cambio esce con
# return_borrowed_tools_changed. Accesa: gli attrezzi presi in deposito per un ordine della coda tornano in deposito
# quando chi li ha preso è libero (ToolFetchService.return_borrowed_tools).
func set_return_borrowed_tools(enabled: bool) -> void:
	_return_borrowed_tools = enabled


func set_pit_drive(is_shown: bool, enabled: bool) -> void:
	_pit_drive_shown = is_shown
	_pit_drive_enabled = enabled


func _build_pit_drive_setting_row() -> Control:
	var check := CheckBox.new()
	check.text = tr("task_assignment_setting_pit_drive")
	check.tooltip_text = TooltipText.wrap(tr("task_assignment_setting_pit_drive_tooltip"))
	check.focus_mode = Control.FOCUS_NONE
	check.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	check.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	check.button_pressed = _pit_drive_enabled
	check.toggled.connect(func(pressed: bool) -> void:
		if _pit_drive_enabled == pressed:
			return
		_pit_drive_enabled = pressed
		pit_drive_changed.emit(pressed)
	)
	return check


func set_single_builder(enabled: bool) -> void:
	_single_builder = enabled


# Regola "Un solo costruttore per cantiere" (2026-10-17): valore da GameScene (set_single_builder, prima di _ready), ogni
# cambio esce con single_builder_changed. Accesa: la coda dei lavori manda al più un costruttore per cantiere.
func _build_single_builder_setting_row() -> Control:
	var check := CheckBox.new()
	check.text = tr("task_assignment_setting_single_builder")
	check.tooltip_text = TooltipText.wrap(tr("task_assignment_setting_single_builder_tooltip"))
	check.focus_mode = Control.FOCUS_NONE
	check.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	check.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	check.button_pressed = _single_builder
	check.toggled.connect(func(pressed: bool) -> void:
		if _single_builder == pressed:
			return
		_single_builder = pressed
		single_builder_changed.emit(pressed)
	)
	return check


func _build_return_borrowed_tools_setting_row() -> Control:
	var check := CheckBox.new()
	check.text = tr("task_assignment_setting_return_borrowed_tools")
	check.tooltip_text = TooltipText.wrap(tr("task_assignment_setting_return_borrowed_tools_tooltip"))
	check.focus_mode = Control.FOCUS_NONE
	check.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	check.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	check.button_pressed = _return_borrowed_tools
	check.toggled.connect(func(pressed: bool) -> void:
		if _return_borrowed_tools == pressed:
			return
		_return_borrowed_tools = pressed
		return_borrowed_tools_changed.emit(pressed)
	)
	return check


# Regola "Prendi la sacca se disponibile" (2026-10-19): spunta, spenta all'inizio. Valore da GameScene (set_take_bag, prima
# di _ready), ogni cambio esce con take_bag_changed. Accesa: chi si libera senza sacca va a prenderne una in deposito
# (ToolFetchService.try_take_bag).
func set_take_bag(enabled: bool) -> void:
	_take_bag = enabled


func _build_take_bag_setting_row() -> Control:
	var check := CheckBox.new()
	check.text = tr("task_assignment_setting_take_bag")
	check.tooltip_text = TooltipText.wrap(tr("task_assignment_setting_take_bag_tooltip"))
	check.focus_mode = Control.FOCUS_NONE
	check.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	check.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	check.button_pressed = _take_bag
	check.toggled.connect(func(pressed: bool) -> void:
		if _take_bag == pressed:
			return
		_take_bag = pressed
		take_bag_changed.emit(pressed)
	)
	return check


# Regola "Prendi l'otre se disponibile" (2026-10-31): come quella della sacca (set_take_waterskin prima di _ready, ogni
# cambio esce con take_waterskin_changed; ToolFetchService.try_take_waterskin).
func set_take_waterskin(enabled: bool) -> void:
	_take_waterskin = enabled


func set_take_waterskin_available(available: bool) -> void:
	_take_waterskin_available = available
	_apply_take_waterskin_available()


func _apply_take_waterskin_available() -> void:
	if _take_waterskin_row != null:
		_take_waterskin_row.visible = _take_waterskin_available
	if _take_waterskin_separator != null:
		_take_waterskin_separator.visible = _take_waterskin_available


func _build_take_waterskin_setting_row() -> Control:
	var check := CheckBox.new()
	check.text = tr("task_assignment_setting_take_waterskin")
	check.tooltip_text = TooltipText.wrap(tr("task_assignment_setting_take_waterskin_tooltip"))
	check.focus_mode = Control.FOCUS_NONE
	check.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	check.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	check.button_pressed = _take_waterskin
	check.toggled.connect(func(pressed: bool) -> void:
		if _take_waterskin == pressed:
			return
		_take_waterskin = pressed
		take_waterskin_changed.emit(pressed)
	)
	return check


# Regola "Indossa i capi disponibili" (2026-10-19): spunta, spenta all'inizio, per tutti i capi del vestiario. Valore da
# GameScene (set_wear_apparel, prima di _ready), ogni cambio esce con wear_apparel_changed. Accesa: chi si libera con uno
# slot vuoto va a prendere in deposito i capi che gli mancano (ToolFetchService.try_wear_apparel).
func set_wear_apparel(enabled: bool) -> void:
	_wear_apparel = enabled


func _build_wear_apparel_setting_row() -> Control:
	var check := CheckBox.new()
	check.text = tr("task_assignment_setting_wear_apparel")
	check.tooltip_text = TooltipText.wrap(tr("task_assignment_setting_wear_apparel_tooltip"))
	check.focus_mode = Control.FOCUS_NONE
	check.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	check.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	check.button_pressed = _wear_apparel
	check.toggled.connect(func(pressed: bool) -> void:
		if _wear_apparel == pressed:
			return
		_wear_apparel = pressed
		wear_apparel_changed.emit(pressed)
	)
	return check


# Regola "Ritira i mucchi abbandonati" (2026-10-07): spunta, accesa all'inizio; salvata in UserOptions appena cambia.
# Spenta: i mucchi non entrano in coda e le loro righe spariscono (PileJobProvider.collect).
func _build_collect_piles_setting_row() -> Control:
	var check := CheckBox.new()
	check.text = tr("task_assignment_setting_collect_piles")
	check.tooltip_text = TooltipText.wrap(tr("task_assignment_setting_collect_piles_tooltip"))
	check.focus_mode = Control.FOCUS_NONE
	check.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	check.button_pressed = UserOptions.job_board_collect_piles
	check.toggled.connect(func(pressed: bool) -> void:
		if UserOptions.job_board_collect_piles == pressed:
			return
		UserOptions.job_board_collect_piles = pressed
		UserOptions.save_to_disk()
	)
	return check


# Regola "Svuota le uscite piene" (2026-10-08): spunta, accesa all'inizio; salvata in UserOptions appena cambia. Spenta:
# i lavori di consegna dei Prodotti finiti non entrano in coda e le loro righe spariscono (OutputJobProvider.collect).
func _build_empty_outputs_setting_row() -> Control:
	var check := CheckBox.new()
	check.text = tr("task_assignment_setting_empty_outputs")
	check.tooltip_text = TooltipText.wrap(tr("task_assignment_setting_empty_outputs_tooltip"))
	# Testo lungo (2026-10-08): va a capo, il cassetto resta largo SideDrawer.WIDTH.
	check.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	check.focus_mode = Control.FOCUS_NONE
	check.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	check.button_pressed = UserOptions.job_board_empty_full_outputs
	check.toggled.connect(func(pressed: bool) -> void:
		if UserOptions.job_board_empty_full_outputs == pressed:
			return
		UserOptions.job_board_empty_full_outputs = pressed
		UserOptions.save_to_disk()
	)
	return check


# Valori della priorità della partita (GameScene, prima di aggiungere il pannello al cassetto).
func set_priority_settings(mode: String, kind_order: Array[String]) -> void:
	_priority_mode = mode
	_kind_order = kind_order.duplicate()


# Sezione "Priorità" (2026-10-08, richiesta utente): i quattro modi di JobBoardService, uno solo attivo (ButtonGroup), con un
# tooltip di una riga ciascuno; sotto, solo con "Personalizzata", l'elenco dei tipi con ▲▼ per spostarli. Ogni scelta vale
# subito (priority_mode_changed / kind_order_changed). Lo strato si adatta da solo all'altezza (minimum_size_changed di
# _settings_box -> _fit_settings_overlay), oltre il massimo scorre.
func _build_priority_setting(parent: VBoxContainer) -> void:
	if _kind_order.is_empty():
		_kind_order = JobBoardService.get_kind_order(null)
	parent.add_child(HSeparator.new())
	parent.add_child(_section_title(tr("task_assignment_priority_section")))
	var group := ButtonGroup.new()
	# "Modifica ordine…" accanto a "Personalizzata" sulla stessa riga (2026-12-05, richiesta utente: niente riepilogo dei
	# primi tipi sotto), visibile solo con quel modo. L'elenco da riordinare vive nel popup _kind_order_popup.
	var edit_button := Button.new()
	edit_button.text = tr("task_assignment_kind_order_edit")
	edit_button.focus_mode = Control.FOCUS_NONE
	edit_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	edit_button.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	_kind_order_panel = edit_button
	for mode in JobBoardService.PRIORITY_MODES:
		var name_key := String(JobBoardService.PRIORITY_NAME_KEYS[mode])
		var option := CheckBox.new()
		option.button_group = group
		option.text = tr(name_key)
		option.tooltip_text = TooltipText.wrap(tr(name_key + "_tooltip"))
		option.focus_mode = Control.FOCUS_NONE
		option.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
		option.button_pressed = mode == _priority_mode
		option.toggled.connect(func(pressed: bool) -> void:
			if pressed:
				_on_priority_mode_selected(mode)
		)
		if mode == JobBoardService.PRIORITY_CUSTOM:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			row.add_child(option)
			row.add_child(edit_button)
			parent.add_child(row)
		else:
			parent.add_child(option)
	_build_kind_order_popup()
	edit_button.pressed.connect(func() -> void: _open_kind_order_popup(edit_button))
	_rebuild_kind_order_rows()
	_kind_order_panel.visible = _priority_mode == JobBoardService.PRIORITY_CUSTOM


# Popup dell'ordine dei tipi: titolo e l'elenco con ▲▼ (_kind_order_box). Ogni spostamento vale subito; si chiude con un
# clic fuori o con Esc (lo gestisce il popup, che ha il fuoco: lo strato delle regole resta aperto).
func _build_kind_order_popup() -> void:
	_kind_order_popup = PopupPanel.new()
	add_child(_kind_order_popup)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	_kind_order_popup.add_child(box)
	box.add_child(_section_title(tr("task_assignment_kind_order_title")))
	_kind_order_box = VBoxContainer.new()
	_kind_order_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_kind_order_box.add_theme_constant_override("separation", 2)
	box.add_child(_kind_order_box)


# Popup largo quanto il cassetto, alto quanto le voci (una riga ciascuna, niente a capo: l'altezza non dipende dalla
# larghezza), con il fondo appena sopra il pulsante e sempre dentro lo schermo.
func _open_kind_order_popup(anchor: Control) -> void:
	_kind_order_anchor = anchor
	# Un tipo può essere comparso nel frattempo (idea nuova).
	_rebuild_kind_order_rows()
	# Fondo pieno e bordo come gli strati del cassetto (2026-10-18: quello di base del tema era trasparente). All'apertura,
	# quando il pannello è già dentro il cassetto da cui il fondo prende il colore.
	_kind_order_popup.add_theme_stylebox_override("panel", _make_settings_overlay_style())
	_kind_order_popup.popup(_kind_order_popup_rect())


# Rettangolo del popup dalle voci di adesso: anche dopo ogni ▲▼, così non cresce (2026-10-18, prima si allungava).
func _kind_order_popup_rect() -> Rect2i:
	var width := int(get_global_rect().size.x) - 2 * KIND_ORDER_POPUP_INSET
	var height := int(ceilf(_kind_order_popup.get_contents_minimum_size().y))
	var x := int(get_global_rect().position.x) + KIND_ORDER_POPUP_INSET
	var anchor_top := int(_kind_order_anchor.get_global_rect().position.y) if _kind_order_anchor != null else 0
	var screen_height := int(get_viewport().get_visible_rect().size.y)
	var y := clampi(anchor_top - height - 4, 0, maxi(screen_height - height, 0))
	return Rect2i(Vector2i(x, y), Vector2i(width, height))


func _fit_kind_order_popup() -> void:
	if _kind_order_popup == null or not _kind_order_popup.visible:
		return
	var rect := _kind_order_popup_rect()
	_kind_order_popup.position = rect.position
	_kind_order_popup.size = rect.size


func _on_priority_mode_selected(mode: String) -> void:
	if _priority_mode == mode:
		return
	_priority_mode = mode
	_kind_order_panel.visible = mode == JobBoardService.PRIORITY_CUSTOM
	priority_mode_changed.emit(mode)


# Una riga per tipo (2026-12-05, richiesta utente — le ▲▼ erano macchinose): un riquadrino "≡ N. nome" che si trascina su o
# giù tenendo premuto il mouse e si lascia sopra un'altra riga: va prima di lei se lasciato nella metà alta, dopo se nella
# bassa (una linea chiara sul bordo mostra dove). Drag and drop di Godot con set_drag_forwarding, niente script per riga.
func _rebuild_kind_order_rows() -> void:
	for child in _kind_order_box.get_children():
		_kind_order_box.remove_child(child)
		child.queue_free()
	# Tipi non ancora comparsi (JobBoardService.is_kind_discovered) nascosti: lo spostamento riordina solo quelli visibili.
	var visible_indices := _visible_kind_indices()
	for position in visible_indices.size():
		var index := visible_indices[position]
		var row := PanelContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.mouse_default_cursor_shape = Control.CURSOR_MOVE
		row.add_theme_stylebox_override("panel", _kind_row_style(KindDropMark.NONE))
		var label := Label.new()
		label.text = "≡  %d. %s" % [position + 1, JobBoardService.get_kind_name(_kind_order[index])]
		label.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		# Una riga sola, con i puntini se il nome non ci sta (2026-10-18, nel popup — prima andava a capo e il popup, a ogni
		# ricostruzione, si allungava).
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(label)
		row.set_drag_forwarding(
			func(_at: Vector2) -> Variant: return _kind_row_drag_data(row, label.text, position),
			func(at: Vector2, data: Variant) -> bool: return _kind_row_can_drop(row, at, data),
			func(at: Vector2, data: Variant) -> void: _kind_row_drop(row, at, data, position)
		)
		row.mouse_exited.connect(func() -> void: row.add_theme_stylebox_override("panel", _kind_row_style(KindDropMark.NONE)))
		_kind_order_box.add_child(row)
	_fit_kind_order_popup.call_deferred()


enum KindDropMark { NONE, BEFORE, AFTER }
const KIND_ROW_BG := Color(1.0, 1.0, 1.0, 0.06)
const KIND_ROW_BORDER := Color(1.0, 1.0, 1.0, 0.15)
const KIND_ROW_DROP_LINE := Color(0.95, 0.85, 0.45, 1.0)


# Riquadrino della riga; `mark`: linea chiara in alto (va prima) o in basso (va dopo) mentre ci si passa sopra trascinando.
func _kind_row_style(mark: KindDropMark) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = KIND_ROW_BG
	style.border_color = KIND_ROW_BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = 6.0
	style.content_margin_right = 6.0
	style.content_margin_top = 2.0
	style.content_margin_bottom = 2.0
	if mark != KindDropMark.NONE:
		style.border_color = KIND_ROW_DROP_LINE
		style.set_border_width_all(0)
		if mark == KindDropMark.BEFORE:
			style.border_width_top = 3
		else:
			style.border_width_bottom = 3
	return style


func _kind_row_drag_data(row: Control, text: String, position: int) -> Variant:
	var preview := Label.new()
	preview.text = text
	preview.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	preview.modulate = Color(1.0, 1.0, 1.0, 0.8)
	row.set_drag_preview(preview)
	return {"kind_order_position": position}


func _kind_row_can_drop(row: Control, at: Vector2, data: Variant) -> bool:
	if not (data is Dictionary and (data as Dictionary).has("kind_order_position")):
		return false
	var mark: KindDropMark = KindDropMark.BEFORE if at.y < row.size.y * 0.5 else KindDropMark.AFTER
	row.add_theme_stylebox_override("panel", _kind_row_style(mark))
	return true


func _kind_row_drop(row: Control, at: Vector2, data: Variant, target_position: int) -> void:
	var from_position := int((data as Dictionary)["kind_order_position"])
	var insert_at := target_position if at.y < row.size.y * 0.5 else target_position + 1
	_move_kind(from_position, insert_at)


# Indici di _kind_order dei tipi già comparsi per il popolo del giocatore.
func _visible_kind_indices() -> Array[int]:
	var result: Array[int] = []
	var folk: Folk = GameSettings.active_human_folk
	for index in _kind_order.size():
		if JobBoardService.is_kind_discovered(_kind_order[index], folk):
			result.append(index)
	return result


# Sposta il tipo alla posizione visibile `from_position` davanti a quella che ora è `insert_at` (size = in fondo), fra i
# soli tipi visibili: quelli nascosti restano ai loro posti. Avvisa subito; le righe si rifanno a fine frame (quella
# trascinata è una di loro).
func _move_kind(from_position: int, insert_at: int) -> void:
	var visible_indices := _visible_kind_indices()
	if from_position < 0 or from_position >= visible_indices.size():
		return
	var kinds: Array[String] = []
	for index in visible_indices:
		kinds.append(_kind_order[index])
	var moved: String = kinds[from_position]
	kinds.remove_at(from_position)
	if insert_at > from_position:
		insert_at -= 1
	kinds.insert(clampi(insert_at, 0, kinds.size()), moved)
	var changed := false
	for slot in visible_indices.size():
		if _kind_order[visible_indices[slot]] != kinds[slot]:
			changed = true
		_kind_order[visible_indices[slot]] = kinds[slot]
	_rebuild_kind_order_rows.call_deferred()
	if changed:
		kind_order_changed.emit(_kind_order.duplicate())


func _store_wait_setting(seconds: int) -> void:
	var clamped := clampi(seconds, int(JobBoardService.MANUAL_ASSIGN_WINDOW_MIN_SECONDS), int(JobBoardService.MANUAL_ASSIGN_WINDOW_MAX_SECONDS))
	if UserOptions.job_board_manual_assign_seconds == clamped:
		return
	UserOptions.job_board_manual_assign_seconds = clamped
	UserOptions.save_to_disk()


# --- Strato "Produci" (2026-10-09, vedi _produce_overlay) ---

func _build_produce_overlay(area: Control) -> void:
	_produce_overlay = PanelContainer.new()
	# Ancorato in alto (2026-10-09): scende dalla riga dei cinque bottoni, alto quanto il contenuto (_fit_produce_overlay).
	_produce_overlay.anchor_left = 0.0
	_produce_overlay.anchor_right = 1.0
	_produce_overlay.anchor_top = 0.0
	_produce_overlay.anchor_bottom = 0.0
	_produce_overlay.offset_left = 0.0
	_produce_overlay.offset_right = 0.0
	_produce_overlay.offset_top = 0.0
	_produce_overlay.offset_bottom = 0.0
	_produce_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_produce_overlay.visible = false
	_produce_overlay.add_theme_stylebox_override("panel", _make_settings_overlay_style())
	area.add_child(_produce_overlay)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", SETTINGS_CONTENT_SEPARATION)
	_produce_overlay.add_child(content)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	content.add_child(scroll)
	_produce_box = VBoxContainer.new()
	_produce_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_produce_box.add_theme_constant_override("separation", 2)
	scroll.add_child(_produce_box)
	# Fuori dallo scorrimento, sempre visibile, una riga: spunta a sinistra (va a capo se serve, il cassetto non si
	# allarga), bottoni a destra.
	_produce_footer = HBoxContainer.new()
	_produce_footer.add_theme_constant_override("separation", 6)
	content.add_child(_produce_footer)
	_produce_deliver_check = CheckBox.new()
	_produce_deliver_check.text = tr("produce_deliver_checkbox")
	_produce_deliver_check.focus_mode = Control.FOCUS_NONE
	_produce_deliver_check.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_produce_deliver_check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_produce_deliver_check.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	_produce_footer.add_child(_produce_deliver_check)
	_produce_submit_button = Button.new()
	_produce_submit_button.text = tr("drawer_produce_submit")
	_produce_submit_button.focus_mode = Control.FOCUS_NONE
	_produce_submit_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_produce_submit_button.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	_produce_submit_button.pressed.connect(_on_produce_submit_pressed)
	_produce_footer.add_child(_produce_submit_button)
	var cancel_button := Button.new()
	cancel_button.text = tr("transport_dialog_cancel")
	cancel_button.focus_mode = Control.FOCUS_NONE
	cancel_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cancel_button.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	cancel_button.pressed.connect(close_produce_overlay)
	_produce_footer.add_child(cancel_button)
	_sections_area.resized.connect(_fit_produce_overlay)
	_produce_box.minimum_size_changed.connect(_fit_produce_overlay)
	_produce_footer.minimum_size_changed.connect(_fit_produce_overlay)


# Apre lo strato con `recipes` ({"name", "category", "max_quantity"}), quantità tutte a zero e la spunta a
# `deliver_default`. Chiude le regole se aperte.
func open_produce_overlay(recipes: Array[Dictionary], deliver_default: bool) -> void:
	if _produce_overlay == null:
		return
	if _settings_toggle != null and _settings_toggle.button_pressed:
		_settings_toggle.button_pressed = false
	close_cut_overlay()
	_produce_recipes = recipes.duplicate()
	_produce_buttons.clear()
	_produce_quantities.clear()
	for child in _produce_box.get_children():
		_produce_box.remove_child(child)
		child.queue_free()
	_produce_box.add_child(_section_title(tr("drawer_produce_dialog_title")))
	var hint := Label.new()
	hint.text = tr("drawer_produce_overlay_hint")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", LIST_FONT_SIZE - 2)
	hint.modulate = WAITING_MODULATE
	_produce_box.add_child(hint)
	# Per categoria, nell'ordine del popup "Raccogli" (PickUpAction.PRIORITY_CATEGORIES), dentro per nome.
	for category in PickUpAction.PRIORITY_CATEGORIES:
		var indices: Array[int] = []
		for index in range(_produce_recipes.size()):
			if int(_produce_recipes[index].get("category", -1)) == int(category):
				indices.append(index)
		if indices.is_empty():
			continue
		var text_keys: Array = PickupChoiceMenu.CATEGORY_TEXT_KEYS.get(category, ["", ""])
		var header := Label.new()
		header.text = tr(String(text_keys[0])) if String(text_keys[0]) != "" else str(category)
		header.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
		header.modulate = WAITING_MODULATE
		_produce_box.add_child(header)
		for index in indices:
			_produce_box.add_child(_build_produce_recipe_row(index))
	_produce_deliver_check.set_pressed_no_signal(deliver_default)
	_refresh_produce_buttons()
	_produce_overlay.visible = true
	_update_modal_state()
	_fit_produce_overlay()
	_fit_produce_overlay.call_deferred()


# Chiude senza creare niente (Annulla, secondo clic su "Produci", Esc, apertura delle regole).
func close_produce_overlay() -> void:
	if _produce_overlay != null:
		_produce_overlay.visible = false
	_produce_quantities.clear()
	_update_modal_state()


# Stato modale del cassetto (vedi _modal_shade): velo sulle sezioni, bottoni in alto e riga delle regole attenuati e
# senza mouse, salvo il bottone dello strato aperto. Nessuno strato aperto: tutto come prima.
func _update_modal_state() -> void:
	var settings_open := _settings_overlay != null and _settings_overlay.visible
	var produce_open := _produce_overlay != null and _produce_overlay.visible
	var cut_open := _cut_overlay != null and _cut_overlay.visible
	var modal := settings_open or produce_open or cut_open
	if _modal_shade != null:
		_modal_shade.visible = modal
	if _command_row != null:
		for child in _command_row.get_children():
			var control := child as Control
			if control == null:
				continue
			var active := not modal or (produce_open and control == _produce_button) or (cut_open and control == _zone_button(_zone_kind))
			control.mouse_filter = Control.MOUSE_FILTER_STOP if active else Control.MOUSE_FILTER_IGNORE
			control.modulate = Color(1, 1, 1, 1) if active else MODAL_DIM_MODULATE
	if _settings_toggle != null:
		var toggle_active := not modal or settings_open
		_settings_toggle.mouse_filter = Control.MOUSE_FILTER_STOP if toggle_active else Control.MOUSE_FILTER_IGNORE
		_settings_toggle.modulate = Color(1, 1, 1, 1) if toggle_active else MODAL_DIM_MODULATE


# Esc con lo strato aperto (2026-10-09): lo chiude senza creare niente, prima che il tasto arrivi al resto del gioco.
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if _cut_overlay != null and _cut_overlay.visible:
		# Mentre si sceglie la zona sulla mappa, Esc annulla la scelta (GameScene), non lo strato.
		if _cut_zone_picking:
			return
		close_cut_overlay()
		get_viewport().set_input_as_handled()
	elif _produce_overlay != null and _produce_overlay.visible:
		close_produce_overlay()
		get_viewport().set_input_as_handled()
	elif _settings_overlay != null and _settings_overlay.visible:
		# Esc chiude anche le regole (2026-10-09, strati modali): come la riga ⚙, applica il numero scritto.
		_close_settings_overlay()
		get_viewport().set_input_as_handled()


# Riga di una ricetta: icona a sinistra, poi il bottone a tutta riga con il nome (stile della scelta di PickupChoiceMenu).
# Clic sinistro +1, destro −1 sulla quantità preparata (mai sotto 0, mai sopra il massimo della ricetta).
func _build_produce_recipe_row(index: int) -> Control:
	var recipe_name := String(_produce_recipes[index]["name"])
	var max_quantity := maxi(int(_produce_recipes[index].get("max_quantity", 1)), 1)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.add_child(_build_entry_icon({"icon": {"resource": recipe_name}}))
	var button := Button.new()
	button.toggle_mode = true
	button.focus_mode = Control.FOCUS_NONE
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	button.tooltip_text = TooltipText.wrap("%s\n%s" % [IconRegistry.get_resource_display_name(recipe_name), tr("drawer_produce_overlay_hint")])
	_apply_produce_selected_style(button)
	button.set_meta(&"recipe_name", recipe_name)
	# Ricetta che nessuno può fare (2026-10-09: attrezzo che nessun adulto ha e nessuna Attrezzeria copre): spenta, motivo
	# nel tooltip, nessun gesto.
	var disabled_reason := String(_produce_recipes[index].get("disabled_reason", ""))
	if disabled_reason != "":
		button.disabled = true
		button.tooltip_text = TooltipText.wrap("%s\n%s" % [IconRegistry.get_resource_display_name(recipe_name), disabled_reason])
		row.modulate = MODAL_DIM_MODULATE
		_produce_buttons.append(button)
		row.add_child(button)
		return row
	# Il gesto passa da gui_input (il bottone non cambia stato da solo): lo stato "premuto" = quantità preparata > 0.
	button.gui_input.connect(func(event: InputEvent) -> void:
		if not (event is InputEventMouseButton) or not event.pressed:
			return
		var delta := 0
		if event.button_index == MOUSE_BUTTON_LEFT:
			delta = 1
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			delta = -1
		else:
			return
		button.accept_event()
		var quantity := clampi(int(_produce_quantities.get(recipe_name, 0)) + delta, 0, max_quantity)
		if quantity > 0:
			_produce_quantities[recipe_name] = quantity
		else:
			_produce_quantities.erase(recipe_name)
		_refresh_produce_buttons()
	)
	_produce_buttons.append(button)
	row.add_child(button)
	return row


# Nome di ogni ricetta, con "×N" ed evidenziato se preparata; "Invia in coda" acceso solo con almeno una quantità > 0.
func _refresh_produce_buttons() -> void:
	for button in _produce_buttons:
		var recipe_name := String(button.get_meta(&"recipe_name", ""))
		var quantity := int(_produce_quantities.get(recipe_name, 0))
		var display_name := IconRegistry.get_resource_display_name(recipe_name)
		button.text = ("%s  ×%d" % [display_name, quantity]) if quantity > 0 else display_name
		button.set_pressed_no_signal(quantity > 0)
	if _produce_submit_button != null:
		_produce_submit_button.disabled = _produce_quantities.is_empty()


# "Invia in coda": un ordine per ricetta preparata, nell'ordine dello strato, con la spunta attuale; poi chiude.
func _on_produce_submit_pressed() -> void:
	if _produce_quantities.is_empty():
		return
	var orders: Array[Dictionary] = []
	for button in _produce_buttons:
		var recipe_name := String(button.get_meta(&"recipe_name", ""))
		var quantity := int(_produce_quantities.get(recipe_name, 0))
		if quantity > 0:
			orders.append({"recipe": recipe_name, "quantity": quantity})
	var deliver := _produce_deliver_check.button_pressed
	close_produce_overlay()
	produce_orders_submitted.emit(orders, deliver)


# Stile "selezionato" della scelta del popup "Raccogli" (PickupChoiceMenu: stessi colori).
func _apply_produce_selected_style(button: Button) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = PickupChoiceMenu.SELECTED_BG_COLOR
	style.border_color = PickupChoiceMenu.SELECTED_BORDER_COLOR
	style.set_border_width_all(2)
	style.set_corner_radius_all(3)
	style.content_margin_left = 6.0
	style.content_margin_right = 6.0
	style.content_margin_top = 2.0
	style.content_margin_bottom = 2.0
	button.add_theme_stylebox_override("pressed", style)
	button.add_theme_stylebox_override("hover_pressed", style)
	button.add_theme_color_override("font_pressed_color", PickupChoiceMenu.SELECTED_FONT_COLOR)
	button.add_theme_color_override("font_hover_pressed_color", PickupChoiceMenu.SELECTED_FONT_COLOR)


# Altezza dello strato: ricette + spunta + margini, al massimo la zona delle due sezioni (oltre, scorrono le ricette).
func _fit_produce_overlay() -> void:
	if _produce_overlay == null or _sections_area == null or not _produce_overlay.visible:
		return
	var style := _produce_overlay.get_theme_stylebox("panel")
	var margins := style.get_minimum_size().y if style != null else 0.0
	var wanted := margins + _produce_box.get_combined_minimum_size().y + float(SETTINGS_CONTENT_SEPARATION) \
		+ _produce_footer.get_combined_minimum_size().y
	var height := minf(wanted, _sections_area.size.y)
	if not is_equal_approx(_produce_overlay.offset_bottom, height):
		_produce_overlay.offset_bottom = height


# --- Strato "Taglia" (2026-10-09, vedi _cut_overlay) ---

func _build_cut_overlay(area: Control) -> void:
	_cut_overlay = PanelContainer.new()
	_cut_overlay.anchor_left = 0.0
	_cut_overlay.anchor_right = 1.0
	_cut_overlay.anchor_top = 0.0
	_cut_overlay.anchor_bottom = 0.0
	_cut_overlay.offset_left = 0.0
	_cut_overlay.offset_right = 0.0
	_cut_overlay.offset_top = 0.0
	_cut_overlay.offset_bottom = 0.0
	_cut_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_cut_overlay.visible = false
	_cut_overlay.add_theme_stylebox_override("panel", _make_settings_overlay_style())
	area.add_child(_cut_overlay)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", SETTINGS_CONTENT_SEPARATION)
	_cut_overlay.add_child(content)
	# Il contenuto scorre (2026-10-09: il menu di "Raccogli" può essere lungo); i bottoni in fondo restano fuori.
	var cut_scroll := ScrollContainer.new()
	cut_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cut_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cut_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	content.add_child(cut_scroll)
	_cut_box = VBoxContainer.new()
	_cut_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cut_box.add_theme_constant_override("separation", 4)
	cut_scroll.add_child(_cut_box)
	_cut_title_label = _section_title(tr("drawer_cut_title"))
	_cut_box.add_child(_cut_title_label)
	# Cosa raccogliere (solo "Raccogli"): lo stesso menu del popup, testi più piccoli e tagliati per stare nel cassetto.
	_gather_section = VBoxContainer.new()
	_gather_section.add_theme_constant_override("separation", 2)
	_gather_section.visible = false
	_cut_box.add_child(_gather_section)
	_gather_list = VBoxContainer.new()
	_gather_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_gather_section.add_child(_gather_list)
	_gather_menu = PickupChoiceMenu.new()
	_gather_menu.selection_changed.connect(func(_is_resource: bool, _max_quantity: int) -> void:
		_gather_chosen = true
		_refresh_cut_zone(_cut_zone_name)
	)
	# Cosa estrarre (solo "Estrai", con più di una fonte conosciuta). Cambiando risorsa la zona scelta si rifà: poteva non averla.
	_quarry_source_rows = ResourceChoiceRows.new()
	_quarry_source_rows.visible = false
	_quarry_source_rows.selection_changed.connect(func(_id: String) -> void:
		_cut_zone_id = -1
		_cut_zone_name = ""
		_refresh_cut_zone("")
	)
	_cut_box.add_child(_quarry_source_rows)
	var count_row := HBoxContainer.new()
	count_row.add_theme_constant_override("separation", 6)
	var count_label := Label.new()
	_cut_count_label = count_label
	count_label.mouse_filter = Control.MOUSE_FILTER_PASS
	count_label.text = tr("cut_order_dialog_count")
	count_label.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	count_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	count_row.add_child(count_label)
	_cut_count_spin = SpinBox.new()
	_cut_count_spin.step = 1
	_cut_count_spin.rounded = true
	_cut_count_spin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	count_row.add_child(_cut_count_spin)
	_cut_box.add_child(count_row)
	# Destinazione dei prodotti (solo "Caccia"): il pulsante della barra dei comandi, stessa impostazione.
	_hunt_destination_row = HBoxContainer.new()
	_hunt_destination_row.add_theme_constant_override("separation", 6)
	_hunt_destination_row.visible = false
	var destination_label := Label.new()
	_hunt_destination_label = destination_label
	destination_label.text = tr("hunt_destination_button_label")
	destination_label.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	destination_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	destination_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	destination_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hunt_destination_row.add_child(destination_label)
	_hunt_destination_button = ButcherDestinationPair.new()
	_hunt_destination_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hunt_destination_button.destination_chosen.connect(func(destination: String) -> void:
		if _zone_kind == ZONE_KIND_FISH:
			fish_destination_chosen.emit(destination)
		else:
			butcher_destination_chosen.emit(destination)
	)
	_hunt_destination_row.add_child(_hunt_destination_button)
	_cut_box.add_child(_hunt_destination_row)
	# "Scegli zona in automatico" a sinistra e l'interruttore a destra (2026-10-09, come nel popup della caccia).
	var zone_row := HBoxContainer.new()
	zone_row.add_theme_constant_override("separation", 6)
	var auto_zone_label := Label.new()
	auto_zone_label.text = tr("command_bar_auto_zone")
	auto_zone_label.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	auto_zone_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	auto_zone_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	auto_zone_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	zone_row.add_child(auto_zone_label)
	_cut_auto_zone_toggle = AutoZoneToggle.new()
	_cut_auto_zone_toggle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_cut_auto_zone_toggle.auto_zone_changed.connect(func(enabled: bool) -> void:
		_cut_auto_zone = enabled
		_cut_zone_pick_row.visible = not enabled
		_refresh_cut_zone(_cut_zone_name)
		_fit_cut_overlay.call_deferred()
	)
	zone_row.add_child(_cut_auto_zone_toggle)
	_cut_box.add_child(zone_row)
	_cut_zone_pick_row = HBoxContainer.new()
	_cut_zone_pick_row.add_theme_constant_override("separation", 6)
	_cut_zone_label = Label.new()
	_cut_zone_label.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	_cut_zone_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cut_zone_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cut_zone_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_cut_zone_pick_row.add_child(_cut_zone_label)
	_cut_zone_button = Button.new()
	_cut_zone_button.text = tr("drawer_cut_pick_zone")
	_cut_zone_button.focus_mode = Control.FOCUS_NONE
	_cut_zone_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_cut_zone_button.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	_cut_zone_button.pressed.connect(func() -> void:
		_cut_zone_picking = true
		zone_pick_requested.emit()
	)
	_cut_zone_pick_row.add_child(_cut_zone_button)
	_cut_box.add_child(_cut_zone_pick_row)
	# Fuori dal contenuto, sempre visibile: "Invia in coda" e "Annulla" a destra.
	_cut_footer = HBoxContainer.new()
	_cut_footer.add_theme_constant_override("separation", 6)
	_cut_footer.alignment = BoxContainer.ALIGNMENT_END
	content.add_child(_cut_footer)
	_cut_submit_button = Button.new()
	_cut_submit_button.text = tr("drawer_produce_submit")
	_cut_submit_button.focus_mode = Control.FOCUS_NONE
	_cut_submit_button.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	_cut_submit_button.pressed.connect(_on_cut_submit_pressed)
	_cut_footer.add_child(_cut_submit_button)
	var cancel_button := Button.new()
	cancel_button.text = tr("transport_dialog_cancel")
	cancel_button.focus_mode = Control.FOCUS_NONE
	cancel_button.add_theme_font_size_override("font_size", LIST_FONT_SIZE)
	cancel_button.pressed.connect(close_cut_overlay)
	_cut_footer.add_child(cancel_button)
	_sections_area.resized.connect(_fit_cut_overlay)
	_cut_box.minimum_size_changed.connect(_fit_cut_overlay)


# Apre lo strato dell'ordine di zona `kind` (ZONE_KIND_CUT "Taglia" / ZONE_KIND_QUARRY "Estrai") con `title` e la voce del
# numero `count_label`: da `min_count` a `max_count` (parte da `default_count`); `auto_zone` = opzione "zona automatica"
# accesa (niente scelta della zona). Chiude gli altri strati.
# `gather_resources` (solo "Raccogli"): le voci del menu, come per il popup ({"resource_name", "category", "quantity",
# "source_kind"}, HaulZoneService.list_work_area_resources); `gather_default` la voce preselezionata, la stessa del popup
# (UserOptions.get_pickup_default_choice, ripiego come lui). `count_step`: passo del numero (5 per la carne della caccia).
func open_zone_order_overlay(kind: String, title: String, count_label: String, min_count: int, max_count: int, default_count: int, auto_zone: bool, gather_resources: Array = [], gather_default: Dictionary = {}, count_step: int = 1) -> void:
	if _cut_overlay == null:
		return
	if _settings_toggle != null and _settings_toggle.button_pressed:
		_settings_toggle.button_pressed = false
	close_produce_overlay()
	_zone_kind = kind
	_gather_section.visible = kind == ZONE_KIND_GATHER
	_gather_chosen = false
	if kind == ZONE_KIND_GATHER:
		_gather_menu.build(_gather_list, gather_resources, gather_default)
		_gather_chosen = not _gather_menu.get_selected().is_empty()
		_compact_gather_rows(_gather_list)
	_quarry_source_rows.visible = kind == ZONE_KIND_QUARRY and _quarry_source_rows.has_choices()
	var count_tooltip := TooltipText.wrap(_quarry_count_tooltip) if kind == ZONE_KIND_QUARRY and _quarry_count_tooltip != "" else ""
	_cut_count_label.tooltip_text = count_tooltip
	_cut_count_spin.tooltip_text = count_tooltip
	_cut_count_spin.get_line_edit().tooltip_text = count_tooltip
	_cut_title_label.text = title
	_cut_count_label.text = count_label
	_cut_count_spin.step = maxi(count_step, 1)
	_cut_count_spin.min_value = min_count
	_cut_count_spin.max_value = max_count
	_cut_count_spin.value = clampi(default_count, min_count, max_count)
	_hunt_destination_row.visible = kind == ZONE_KIND_HUNT or kind == ZONE_KIND_FISH
	_hunt_destination_label.text = tr("fish_destination_button_label" if kind == ZONE_KIND_FISH else "hunt_destination_button_label")
	_hunt_destination_button.set_fish_mode(kind == ZONE_KIND_FISH)
	_apply_destination_state()
	# Zona automatica: quella dell'opzione (l'interruttore la mostra e la cambia, anche per gli altri posti).
	_cut_auto_zone = UserOptions.work_area_auto_zone if _cut_auto_zone_toggle != null else auto_zone
	_cut_zone_id = -1
	_cut_zone_name = ""
	_cut_zone_picking = false
	_cut_zone_pick_row.visible = not _cut_auto_zone
	_refresh_cut_zone("")
	_cut_overlay.visible = true
	_update_modal_state()
	_fit_cut_overlay()
	_fit_cut_overlay.call_deferred()


# Stato del pulsante della destinazione nello strato (stessi argomenti di CommandBar.set_butcher_destination): la riga
# compare nella "Caccia", sempre (2026-10-09: anche senza essiccatoio, con le destinazioni non disponibili spente).
func set_butcher_destination(is_shown: bool, current: Dictionary, options: Array[Dictionary]) -> void:
	_hunt_destination_shown = is_shown
	_hunt_destination_state = {"shown": is_shown, "current": current, "options": options}
	_apply_destination_state()


# Come set_butcher_destination, per lo strato "Pesca" (2026-11-03).
func set_fish_destination(is_shown: bool, current: Dictionary, options: Array[Dictionary]) -> void:
	_fish_destination_state = {"shown": is_shown, "current": current, "options": options}
	_apply_destination_state()


func _apply_destination_state() -> void:
	if _hunt_destination_button == null:
		return
	var state := _fish_destination_state if _zone_kind == ZONE_KIND_FISH else _hunt_destination_state
	var options: Array[Dictionary] = []
	options.assign(state["options"])
	_hunt_destination_button.set_destination(bool(state["shown"]), state["current"], options)


# Zona scelta sulla mappa (GameScene, dopo zone_pick_requested): `zone_id` -1 = nessuna (scelta annullata).
func set_order_zone(zone_id: int, zone_name: String) -> void:
	_cut_zone_picking = false
	if zone_id < 0:
		return
	_cut_zone_id = zone_id
	_cut_zone_name = zone_name
	_refresh_cut_zone(zone_name)


# Fine della scelta sulla mappa senza zona (Esc, clic destro, clic fuori): lo strato resta com'era.
func end_zone_pick() -> void:
	_cut_zone_picking = false


func close_cut_overlay() -> void:
	if _cut_overlay != null:
		_cut_overlay.visible = false
	_cut_zone_picking = false
	_update_modal_state()


# Testi del menu della raccolta a misura di cassetto: carattere della lista e bottoni che si accorciano con i puntini.
func _compact_gather_rows(node: Node) -> void:
	for child in node.get_children():
		if child is Button:
			(child as Button).clip_text = true
			(child as Button).text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			(child as Button).tooltip_text = TooltipText.wrap((child as Button).text)
			(child as Control).add_theme_font_size_override("font_size", LIST_FONT_SIZE)
		elif child is Label:
			(child as Control).add_theme_font_size_override("font_size", LIST_FONT_SIZE)
		_compact_gather_rows(child)


# Cosa raccogliere scelto nello strato ({"kind", "category", "resource_name", ...} di PickupChoiceMenu.get_selected();
# {} se nessuna voce).
# Da chiamare prima di open_zone_order_overlay per "Estrai" (voci: ResourceChoiceRows; meno di due = nessuna scelta).
func set_quarry_source_choices(choices: Array[Dictionary], selected_id: String, count_tooltip: String) -> void:
	_quarry_source_rows.set_choices(choices, selected_id)
	_compact_gather_rows(_quarry_source_rows)
	_quarry_count_tooltip = count_tooltip


# Risorsa scelta nello strato; la pietra se non c'era niente da scegliere.
func get_quarry_source() -> String:
	if _quarry_source_rows == null or not _quarry_source_rows.visible:
		return ExtractionSourceService.SOURCE_ROCK
	return _quarry_source_rows.get_selected()


func get_gather_choice() -> Dictionary:
	if _gather_menu == null or not _gather_chosen:
		return {}
	return _gather_menu.get_selected()


func _refresh_cut_zone(zone_name: String) -> void:
	# Acceso: l'interruttore dice già "zona automatica", nessuna scritta accanto.
	_cut_zone_label.visible = not _cut_auto_zone
	if _cut_auto_zone:
		_cut_zone_label.text = ""
	elif _cut_zone_id >= 0:
		_cut_zone_label.text = tr("drawer_cut_zone_label").format({"zone": zone_name})
	else:
		_cut_zone_label.text = tr("drawer_cut_zone_label").format({"zone": tr("drawer_cut_zone_none")})
	_cut_submit_button.disabled = (not _cut_auto_zone and _cut_zone_id < 0) or (_zone_kind == ZONE_KIND_GATHER and not _gather_chosen)


func _on_cut_submit_pressed() -> void:
	if not _cut_auto_zone and _cut_zone_id < 0:
		return
	if _zone_kind == ZONE_KIND_GATHER and not _gather_chosen:
		return
	_cut_count_spin.apply()
	var count := int(_cut_count_spin.value)
	var zone_id := -1 if _cut_auto_zone else _cut_zone_id
	close_cut_overlay()
	zone_order_submitted.emit(_zone_kind, count, zone_id)


# Altezza dello strato: contenuto + bottoni + margini, al massimo la zona delle due sezioni.
func _fit_cut_overlay() -> void:
	if _cut_overlay == null or _sections_area == null or not _cut_overlay.visible:
		return
	var style := _cut_overlay.get_theme_stylebox("panel")
	var margins := style.get_minimum_size().y if style != null else 0.0
	var wanted := margins + _cut_box.get_combined_minimum_size().y + float(SETTINGS_CONTENT_SEPARATION) \
		+ _cut_footer.get_combined_minimum_size().y
	var height := minf(wanted, _sections_area.size.y)
	if not is_equal_approx(_cut_overlay.offset_bottom, height):
		_cut_overlay.offset_bottom = height


# --- Carico di lavoro sul titolo "In corso" (2026-10-09, richiesta utente) ---
# Riga del titolo "In corso" (2026-10-09, rivista lo stesso giorno: sotto il titolo sembrava una riga divisoria): a
# sinistra "In corso · 3 al lavoro su 6" (mai a capo), a destra la barra nello spazio rimasto e dopo la percentuale al
# lavoro ("50%"). La barra (2026-10-09, rivista: non più a parti colorate) è un riempimento unico della percentuale al
# lavoro sullo sfondo scuro, con bordo sottile e angoli arrotondati; colore secondo il carico: verde sotto
# WORKLOAD_ORANGE_FROM_PERCENT, arancione fino a WORKLOAD_RED_FROM_PERCENT escluso, rosso da lì in su. Senza spazio la
# barra si accorcia fino a WORKLOAD_BAR_MIN_WIDTH; WORKLOAD_BAR_RIGHT_GAP la tiene un po' più corta dello spazio rimasto.
# Stesso tooltip su titolo, barra e percentuale: solo i conteggi (al lavoro, svago, bisogni personali), su tre righe.
# Valori da GameScene (set_workload) a ogni ricalcolo della lista.
const WORKLOAD_BAR_HEIGHT: float = 16.0
const WORKLOAD_BAR_MIN_WIDTH: float = 40.0
const WORKLOAD_BAR_RIGHT_GAP: float = 20.0
const WORKLOAD_BAR_BG_COLOR := Color(0.08, 0.09, 0.11, 1.0)
const WORKLOAD_BAR_BORDER_COLOR := Color(0.75, 0.85, 1.0, 0.45)
# Soglie del colore del riempimento (percentuale al lavoro).
const WORKLOAD_ORANGE_FROM_PERCENT: int = 60
const WORKLOAD_RED_FROM_PERCENT: int = 85
const WORKLOAD_GREEN := Color(0.35, 0.75, 0.35, 1.0)
const WORKLOAD_ORANGE := Color(0.9, 0.6, 0.2, 1.0)
const WORKLOAD_RED := Color(0.85, 0.25, 0.25, 1.0)
var _in_progress_title: Label = null
var _workload_bar: PanelContainer = null
var _workload_percent: Label = null
var _workload_fill: ColorRect = null
var _workload_empty: Control = null
var _pending_workload: Array = []


func _build_workload_bar() -> void:
	var section := _in_progress_box.get_parent().get_parent() as VBoxContainer
	if section == null:
		return
	_in_progress_title = section.get_child(0) as Label
	if _in_progress_title == null:
		return
	# Il titolo passa in una riga orizzontale, al suo posto: titolo, barra, percentuale.
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	section.add_child(row)
	section.move_child(row, _in_progress_title.get_index())
	section.remove_child(_in_progress_title)
	_in_progress_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	_in_progress_title.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_in_progress_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_in_progress_title)
	_workload_bar = PanelContainer.new()
	_workload_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_workload_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_workload_bar.custom_minimum_size = Vector2(WORKLOAD_BAR_MIN_WIDTH, WORKLOAD_BAR_HEIGHT)
	_workload_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_workload_bar.clip_contents = true
	var style := StyleBoxFlat.new()
	style.bg_color = WORKLOAD_BAR_BG_COLOR
	style.border_color = WORKLOAD_BAR_BORDER_COLOR
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = 1
	style.content_margin_right = 1
	style.content_margin_top = 1
	style.content_margin_bottom = 1
	_workload_bar.add_theme_stylebox_override("panel", style)
	row.add_child(_workload_bar)
	# Riempimento e parte vuota divisi in proporzione alla percentuale (stretch ratio).
	var fill_box := HBoxContainer.new()
	fill_box.add_theme_constant_override("separation", 0)
	fill_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_workload_bar.add_child(fill_box)
	_workload_fill = ColorRect.new()
	_workload_fill.color = WORKLOAD_GREEN
	_workload_fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_workload_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_workload_fill.visible = false
	fill_box.add_child(_workload_fill)
	_workload_empty = Control.new()
	_workload_empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_workload_empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill_box.add_child(_workload_empty)
	_workload_percent = Label.new()
	_workload_percent.add_theme_font_size_override("font_size", SECTION_FONT_SIZE)
	_workload_percent.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_workload_percent.mouse_filter = Control.MOUSE_FILTER_STOP
	row.add_child(_workload_percent)
	# Barra un po' più corta dello spazio rimasto.
	var right_gap := Control.new()
	right_gap.custom_minimum_size = Vector2(WORKLOAD_BAR_RIGHT_GAP, 0.0)
	right_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(right_gap)
	if not _pending_workload.is_empty():
		var pending_extra: Array[Dictionary] = []
		pending_extra.assign(_pending_workload[3])
		set_workload(int(_pending_workload[0]), int(_pending_workload[1]), int(_pending_workload[2]), pending_extra)


# `at_work` + `needs` + `leisure` + le voci di `extra_rows` = individui in età da lavoro. `extra_rows` (2026-10-09):
# [{"key": chiave tr() con {count}, "count": int}] — righe del tooltip subito dopo "Al lavoro" (es. "In cerca di lavoro",
# poi "Coordina"), contate nel totale ma non tra "al lavoro".
func set_workload(at_work: int, needs: int, leisure: int, extra_rows: Array[Dictionary] = []) -> void:
	_pending_workload = [at_work, needs, leisure, extra_rows]
	if _in_progress_title == null or _workload_bar == null:
		return
	var total := at_work + needs + leisure
	for extra in extra_rows:
		total += int(extra.get("count", 0))
	_in_progress_title.text = tr("task_assignment_in_progress_workload").format({"working": at_work, "total": total})
	var percent: int = roundi(100.0 * float(at_work) / float(total)) if total > 0 else 0
	_workload_percent.text = "%d%%" % percent
	var tooltip_lines: Array[String] = [tr("task_assignment_workload_working").format({"count": at_work})]
	for extra in extra_rows:
		tooltip_lines.append(tr(String(extra.get("key", ""))).format({"count": int(extra.get("count", 0))}))
	tooltip_lines.append(tr("task_assignment_workload_leisure").format({"count": leisure}))
	tooltip_lines.append(tr("task_assignment_workload_needs").format({"count": needs}))
	var tooltip := "\n".join(tooltip_lines)
	_in_progress_title.tooltip_text = TooltipText.wrap(tooltip)
	_workload_bar.tooltip_text = TooltipText.wrap(tooltip)
	_workload_percent.tooltip_text = TooltipText.wrap(tooltip)
	_workload_fill.visible = percent > 0
	_workload_empty.visible = percent < 100
	_workload_fill.size_flags_stretch_ratio = maxf(float(percent), 0.001)
	_workload_empty.size_flags_stretch_ratio = maxf(float(100 - percent), 0.001)
	if percent >= WORKLOAD_RED_FROM_PERCENT:
		_workload_fill.color = WORKLOAD_RED
	elif percent >= WORKLOAD_ORANGE_FROM_PERCENT:
		_workload_fill.color = WORKLOAD_ORANGE
	else:
		_workload_fill.color = WORKLOAD_GREEN


func _section_title(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", SECTION_FONT_SIZE)
	return label
