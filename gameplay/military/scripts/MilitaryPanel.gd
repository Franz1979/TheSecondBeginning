class_name MilitaryPanel
extends VBoxContainer

# Pannello militare (2026-12-04, richiesta utente — filone militare): scheda 🛡️ dell'info panel, prima della lente. Come
# le altre schede non ferma il gioco. Compare con l'idea «Difesa del villaggio» (GameScene._refresh_military_tab).
# Due sottoschede, come negli Animali:
#   - Stato: le forze militari del villaggio; per ora "nessun militare pronto";
#   - 📖 Avvenimenti: una riga per avvenimento, dalla più recente, "Anno 50" e il simbolo di cosa è successo
#     (EVENT_SYMBOLS). Il clic apre i dettagli sotto la riga, dentro la scheda (non una finestra, che fermerebbe il gioco);
#     un altro clic li richiude. Oggi gli avvenimenti sono le bande (GameData.band_history, BandHistoryService).
# Si rifà da sola quando lo storico cambia (una banda arriva o se ne va), controllata ogni REFRESH_SECONDS e solo a
# scheda aperta. Lo scorrimento è quello della scheda (GameInfoTabs, MilitaryScroll).

# Rientro della lista del bottino nei dettagli di un avvenimento (pixel).
const LOOT_INDENT: int = 12
const DEFENSE_IDEA_ID := "village_defense"
const REFRESH_SECONDS: float = 1.0
const FONT_SIZE: int = 14
const ROW_HEIGHT: float = 28.0
const STATUS_TAB := 0
const EVENTS_TAB := 1
# Simbolo e colore per VisitorTypes.BandOutcome: banda ancora qui, se ne va in pace, razzia (con o senza bottino), niente
# da prendere.
const EVENT_SYMBOLS: Array[String] = ["👣", "🕊️", "⚔️", "⚔️", "⚔️", "🛡️", "🤝", "🛡️", "🛡️"]
const EVENT_TOOLTIP_KEYS: Array[String] = ["military_event_band_present", "military_event_band_peace",
	"military_event_band_raid", "military_event_band_raid_empty", "military_event_band_nothing", "military_event_band_repelled",
	"military_event_band_paid", "military_event_band_repelled_by_fight", "military_event_band_repelled_by_show"]
const RAID_COLOR := Color(1.0, 0.55, 0.3)
const PEACE_COLOR := Color(0.6, 0.85, 0.6)
const ICON_SIZE := Vector2(22, 17)
# Righe dei dettagli su una riga sola, carattere più piccolo (2026-12-04, richiesta utente).
const DETAIL_FONT_SIZE: int = 12
const DETAIL_BG_COLOR := Color(1, 1, 1, 0.04)
const DETAIL_BORDER_COLOR := Color(1, 1, 1, 0.18)
# Gettoni dei cancelli (aperti / chiusi / da cambiare).
const CHIP_BG_COLOR := Color(1, 1, 1, 0.08)
const CHIP_TEXT_COLOR := Color(0.9, 0.9, 0.9)
const PENDING_COLOR := Color(1.0, 0.85, 0.35)

# Chiudi / Apri tutti i cancelli (2026-12-05, richiesta utente — passo B): GameScene dà gli ordini (GateService.order_all).
signal all_gates_requested(want_open: bool)
# Raduno degli abitanti armati (2026-12-13, RallyService): GameScene apre la scelta del punto.
signal rally_requested

var _game_data: GameData
var _world: World
# Riquadro dei cancelli nella scheda Stato: nascosto finché non c'è un cancello completo.
var _gates_box: VBoxContainer
var _gates_open_chip: PanelContainer
var _gates_closed_chip: PanelContainer
var _gates_pending_chip: PanelContainer
var _gates_broken_chip: PanelContainer
var _close_gates_button: Button
var _rally_button: Button
var _open_gates_button: Button
var _tabs: TabContainer
var _status_box: VBoxContainer
var _experience_label: Label
var _experience_bar: ProgressBar
var _events_box: VBoxContainer
var _signature: String = "-"
var _elapsed: float = 0.0
# Avvenimenti con i dettagli aperti (party_id → true), mantenuti tra un rifacimento e l'altro.
var _expanded: Dictionary = {}


static func is_available(human_folk: Folk) -> bool:
	return human_folk != null and human_folk.completed_ideas.has(DEFENSE_IDEA_ID)


func setup(game_data: GameData, world: World = null) -> void:
	_world = world
	if _game_data == game_data:
		return
	_game_data = game_data
	_expanded.clear()
	_signature = "-"


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs = TabContainer.new()
	_tabs.add_theme_font_size_override("font_size", FONT_SIZE)
	add_child(_tabs)
	_status_box = _make_page(tr("military_tab_status"))
	_events_box = _make_page("📖")
	_tabs.set_tab_tooltip(EVENTS_TAB, tr("military_tab_events"))
	_fill_status()


func _make_page(title: String) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.name = title.validate_node_name()
	page.add_theme_constant_override("separation", 4)
	_tabs.add_child(page)
	_tabs.set_tab_title(_tabs.get_tab_count() - 1, title)
	return page


# Stato militare (2026-12-04): ancora niente forze organizzate. Sotto, l'esperienza militare del popolo (2026-12-05,
# MilitaryExperienceService): barra con fondo scala provvisorio, valore preciso nel testo.
func _fill_status() -> void:
	_status_box.add_child(_label(tr("military_status_none"), true))
	_status_box.add_child(HSeparator.new())
	_experience_label = _label("", false)
	_experience_label.tooltip_text = TooltipText.wrap(tr("military_experience_tooltip"))
	_experience_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_status_box.add_child(_experience_label)
	_experience_bar = ProgressBar.new()
	_experience_bar.max_value = MilitaryExperienceService.BAR_MAX
	_experience_bar.show_percentage = false
	_experience_bar.custom_minimum_size = Vector2(0, 14)
	var fill := StyleBoxFlat.new()
	fill.bg_color = RAID_COLOR.darkened(0.25)
	fill.set_corner_radius_all(4)
	_experience_bar.add_theme_stylebox_override("fill", fill)
	_status_box.add_child(_experience_bar)
	_rally_button = Button.new()
	_rally_button.text = "🚩 " + tr("rally_button")
	_rally_button.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	_rally_button.pressed.connect(func() -> void: rally_requested.emit())
	_status_box.add_child(_rally_button)
	_fill_gates()
	_refresh_status()


# Cancelli (2026-12-05): titolo con la porta, tre "gettoni" (aperti 🔓, chiusi 🔒, da cambiare 🚶 — quest'ultimo solo con
# ordini in corso) e i due comandi affiancati. Ogni comando dà a ciascun cancello lo stesso ordine del suo pulsante: ci va
# qualcuno (riga Militare della lista dei lavori). Impaginazione rifatta il 2026-12-05 (richiesta utente: più ordinata).
func _fill_gates() -> void:
	_gates_box = VBoxContainer.new()
	_gates_box.add_theme_constant_override("separation", 6)
	_gates_box.add_child(HSeparator.new())
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	var title := _label("🚪 " + tr("military_gates_title"), false)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_gates_open_chip = _chip("military_gates_open_tooltip", CHIP_TEXT_COLOR)
	_gates_closed_chip = _chip("military_gates_closed_tooltip", CHIP_TEXT_COLOR)
	_gates_pending_chip = _chip("military_gates_pending_tooltip", PENDING_COLOR)
	_gates_broken_chip = _chip("military_gates_broken_tooltip", RAID_COLOR)
	header.add_child(_gates_open_chip)
	header.add_child(_gates_closed_chip)
	header.add_child(_gates_pending_chip)
	header.add_child(_gates_broken_chip)
	_gates_box.add_child(header)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	_close_gates_button = _gate_button("🔒", "military_close_all_gates", "military_close_all_gates_tooltip", false)
	_open_gates_button = _gate_button("🔓", "military_open_all_gates", "military_open_all_gates_tooltip", true)
	buttons.add_child(_close_gates_button)
	buttons.add_child(_open_gates_button)
	_gates_box.add_child(buttons)
	_status_box.add_child(_gates_box)


# Gettone: numero con l'icona su un fondino arrotondato, spiegato dal tooltip.
func _chip(tooltip_key: String, color: Color) -> PanelContainer:
	var chip := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = CHIP_BG_COLOR
	style.set_corner_radius_all(8)
	style.content_margin_left = 6
	style.content_margin_right = 6
	style.content_margin_top = 1
	style.content_margin_bottom = 1
	chip.add_theme_stylebox_override("panel", style)
	chip.tooltip_text = TooltipText.wrap(tr(tooltip_key))
	chip.mouse_filter = Control.MOUSE_FILTER_STOP
	var label := Label.new()
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(label)
	return chip


func _set_chip(chip: PanelContainer, icon: String, value: int) -> void:
	(chip.get_child(0) as Label).text = "%s %d" % [icon, value]


func _gate_button(icon: String, text_key: String, tooltip_key: String, want_open: bool) -> Button:
	var button := Button.new()
	button.text = "%s %s" % [icon, tr(text_key)]
	button.tooltip_text = TooltipText.wrap(tr(tooltip_key))
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	button.clip_text = true
	button.pressed.connect(func() -> void:
		all_gates_requested.emit(want_open)
		_refresh_gates())
	return button


func _refresh_gates() -> void:
	if _gates_box == null:
		return
	var counts := GateService.counts(_world)
	var open_count := int(counts["open"])
	var closed_count := int(counts["closed"])
	var pending := int(counts["pending"])
	var broken := int(counts["broken"])
	_gates_box.visible = open_count + closed_count + broken > 0
	if not _gates_box.visible:
		return
	_set_chip(_gates_open_chip, "🔓", open_count)
	_set_chip(_gates_closed_chip, "🔒", closed_count)
	_set_chip(_gates_pending_chip, "🚶", pending)
	_gates_pending_chip.visible = pending > 0
	_set_chip(_gates_broken_chip, "💥", broken)
	_gates_broken_chip.visible = broken > 0
	_close_gates_button.disabled = open_count == 0 and pending == 0
	_open_gates_button.disabled = closed_count == 0 and pending == 0


func _refresh_status() -> void:
	if _experience_bar == null:
		return
	var folk: Folk = GameSettings.active_human_folk
	var value := folk.get_military_experience() if folk != null else 0.0
	_experience_label.text = tr("military_experience_value").format({"value": roundi(value)})
	_experience_bar.value = minf(value, MilitaryExperienceService.BAR_MAX)
	_refresh_rally_button()
	_refresh_gates()


# "Raduna abitanti armati" (2026-12-13): spento col perché; nascosto senza un capo.
func _refresh_rally_button() -> void:
	if _rally_button == null:
		return
	var village := RallyService.player_village()
	_rally_button.visible = village != null
	if village == null:
		return
	var reason := RallyService.rejection_text(village, GameSettings.active_human_individuals, GameSettings.active_game_data)
	_rally_button.disabled = reason != ""
	_rally_button.tooltip_text = TooltipText.wrap(tr("rally_button_tooltip") + ("" if reason == "" else "\n\n" + reason))


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_elapsed += delta
	if _elapsed < REFRESH_SECONDS and _signature != "-":
		return
	_elapsed = 0.0
	_refresh_status()
	var signature := _history_signature()
	if signature != _signature:
		_signature = signature
		_rebuild_events()


# Cambia quando arriva una banda (una voce in più) o quando una se ne va (l'esito).
func _history_signature() -> String:
	if _game_data == null:
		return ""
	var parts := PackedStringArray()
	for entry in _game_data.band_history:
		parts.append("%d:%d" % [int(entry.get("party_id", -1)), int(entry.get("outcome", 0))])
	return ",".join(parts)


func _rebuild_events() -> void:
	if _events_box == null:
		return
	for child in _events_box.get_children():
		_events_box.remove_child(child)
		child.queue_free()
	if _game_data == null or _game_data.band_history.is_empty():
		_events_box.add_child(_label(tr("military_events_empty"), true))
		return
	for i in range(_game_data.band_history.size() - 1, -1, -1):
		var entry: Dictionary = _game_data.band_history[i]
		var party_id := int(entry.get("party_id", -1))
		var outcome := clampi(int(entry.get("outcome", 0)), 0, EVENT_SYMBOLS.size() - 1)
		var row := Button.new()
		row.text = "%s %d   %s" % [tr("military_event_year"), int(entry.get("year", 0)), EVENT_SYMBOLS[outcome]]
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.custom_minimum_size = Vector2(0, ROW_HEIGHT)
		row.toggle_mode = true
		row.button_pressed = _expanded.has(party_id)
		row.tooltip_text = TooltipText.wrap(tr(EVENT_TOOLTIP_KEYS[outcome]))
		if outcome == VisitorTypes.BandOutcome.LEFT_IN_PEACE or outcome == VisitorTypes.BandOutcome.REPELLED_BY_WALLS 				or outcome == VisitorTypes.BandOutcome.PAID or outcome == VisitorTypes.BandOutcome.REPELLED_BY_FIGHT \
				or outcome == VisitorTypes.BandOutcome.REPELLED_BY_SHOW:
			row.add_theme_color_override("font_color", PEACE_COLOR)
		elif outcome != VisitorTypes.BandOutcome.NONE:
			row.add_theme_color_override("font_color", RAID_COLOR)
		_events_box.add_child(row)
		var details := _band_details(entry)
		details.visible = row.button_pressed
		_events_box.add_child(details)
		row.toggled.connect(func(on: bool) -> void:
			details.visible = on
			if on:
				_expanded[party_id] = true
			else:
				_expanded.erase(party_id)
		)


# Dettagli di una banda (gli stessi della sua finestra, BandHistoryService.entry_info), uno sotto l'altro con il disegno
# a destra: la scheda è stretta per i riquadri a due colonne.
func _band_details(entry: Dictionary) -> PanelContainer:
	var info := BandHistoryService.entry_info(entry)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = DETAIL_BG_COLOR
	style.border_color = DETAIL_BORDER_COLOR
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(6)
	panel.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	panel.add_child(box)
	box.add_child(_label(tr("military_event_band_title").format({
		"day": int(entry.get("day", 0)) + 1, "count": int(entry.get("members", 0))}), true))
	# Nome e visita numero (2026-12-13, passo 3b).
	var band_name := BandHistoryService.entry_name_text(entry)
	if band_name != "":
		var visit := int(entry.get("visit", 1))
		box.add_child(_label(tr("military_event_band_name_visit" if visit >= 2 else "military_event_band_name").format({
			"name": band_name, "visit": visit}), true))

	var weapon_icon: Control = null
	var main_weapon := String(info.get("main_weapon", ""))
	if main_weapon != "":
		weapon_icon = IconRegistry.get_resource_icon_node(main_weapon)
		if weapon_icon != null:
			weapon_icon.custom_minimum_size = ICON_SIZE
	box.add_child(_detail_row("band_label_armament", String(info.get("armament", "")), weapon_icon))
	# Niente quadrante della forza qui (2026-12-04, richiesta utente: dettagli più corti); resta nella finestra della banda.
	box.add_child(_detail_row("band_label_strength", String(info.get("strength", "")), null))
	var hunger := int(info.get("hunger", -1))
	if hunger >= 0:
		var bowl := BandDialog.HungerBowl.new()
		bowl.hunger = hunger
		bowl.custom_minimum_size = ICON_SIZE
		box.add_child(_detail_row("band_label_hunger", String(info.get("hunger_text", "")), bowl))
	var nature := int(info.get("nature", -1))
	if nature >= 0:
		var nature_icon := BandDialog.NatureIcon.new()
		nature_icon.nature = nature
		nature_icon.custom_minimum_size = ICON_SIZE
		box.add_child(_detail_row("band_label_nature", String(info.get("nature_text", "")), nature_icon))
	var attitude := int(info.get("attitude", -1))
	if attitude >= 0:
		var face := BandDialog.AttitudeFace.new()
		face.attitude = attitude
		face.custom_minimum_size = ICON_SIZE
		box.add_child(_detail_row("band_label_attitude", String(info.get("attitude_text", "")), face))

	var report: Dictionary = info.get("report", {})
	var outcome_text := String(report.get("outcome_text", ""))
	if outcome_text != "":
		box.add_child(HSeparator.new())
		box.add_child(_label(outcome_text, true))
	# Durata della razzia e nostra risposta (2026-12-04, richiesta utente). Poi verranno feriti e morti, nostri e loro.
	var hours := BandHistoryService.raid_hours(entry)
	if hours >= 0.0:
		var duration := tr("duration_less_than_hour")
		if hours >= 1.0:
			duration = tr("military_hour_one") if roundi(hours) == 1 else tr("military_hours").format({"hours": roundi(hours)})
		box.add_child(_detail_row("military_label_raid_duration", duration, null))
	var response := BandHistoryService.response_text(entry)
	if response != "":
		box.add_child(_detail_row("military_label_response", response, null))
	# Rapiti (2026-12-06).
	var kidnapped := String(report.get("kidnapped", ""))
	if kidnapped != "":
		box.add_child(_label(tr("band_report_kidnapped").format({"people": kidnapped}), true))
	# Scontro (2026-12-07): uccisi, feriti, liberati, nemici caduti e scappati feriti.
	for line in report.get("combat", []):
		box.add_child(_label(String(line), true))
	# Edifici incendiati andandosene (2026-12-06).
	var burned := String(report.get("burned", ""))
	if burned != "":
		box.add_child(_label(tr("band_report_burned").format({"buildings": burned}), true))
	var loot: Dictionary = report.get("loot", {})
	if not loot.is_empty():
		box.add_child(_label(tr(String(report.get("loot_label", "band_report_loot"))) + ":", false))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 10)
		flow.add_theme_constant_override("v_separation", 4)
		for resource_name in loot:
			var item := HBoxContainer.new()
			item.add_theme_constant_override("separation", 4)
			var icon := IconRegistry.get_resource_icon_node(String(resource_name))
			if icon != null:
				icon.custom_minimum_size = ICON_SIZE
				item.add_child(icon)
			var amount := Label.new()
			amount.text = "%d %s" % [int(loot[resource_name]), IconRegistry.get_resource_display_name(String(resource_name))]
			item.add_child(amount)
			flow.add_child(item)
		# Rientrato sotto "Bottino:" e largo quanto il riquadro, così va a capo (2026-12-06, richiesta utente).
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var indent := MarginContainer.new()
		indent.add_theme_constant_override("margin_left", LOOT_INDENT)
		indent.add_child(flow)
		box.add_child(indent)
	return panel


# "Argomento: valore" su una riga sola, carattere piccolo, col disegno a destra (2026-12-04, richiesta utente).
func _detail_row(label_key: String, value: String, art: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var text := _label("%s: %s" % [tr(label_key), value], false)
	text.add_theme_font_size_override("font_size", DETAIL_FONT_SIZE)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.clip_text = true
	text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	text.tooltip_text = text.text
	text.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(text)
	if art != null:
		art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(art)
	return row


func _label(text: String, wrap: bool) -> Label:
	var label := Label.new()
	label.text = text
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label
