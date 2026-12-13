class_name ChroniclePanel
extends Window

# Storia della partita (2026-12-09, richiesta utente — vedi docs/progetto_storia_della_partita.md): si apre dal pulsante
# 📜 della barra in basso, accanto a 📊. Tre schede: Cronologia (gli avvenimenti importanti), Capi villaggio (i
# mandati) e Tradizioni (quelle del villaggio, scelte o cambiate col gran consiglio: meccanica futura). La Cronologia legge GameData.chronicle (ChronicleService, passo 2 2026-12-12): righe per anno, dalla più recente, macro
# in grande e micro in piccolo; righe di solo testo (niente clic per centrare: non serve, utente 2026-12-12).
# Stessa impostazione di StatisticsPanel: finestra a misura fissa, ogni scheda nella sua ScrollContainer, si chiude solo
# dal pulsante Chiudi (X nascosta), schede col titolo via set_tab_title.

const TAB_EVENTS := 0
const TAB_CHIEFS := 1
const TAB_TRADITIONS := 2
const MACRO_FONT_SIZE := 17
const MICRO_FONT_SIZE := 12
const YEAR_FONT_SIZE := 19
const MICRO_ALPHA := 0.75
# Importanti (macro): stella e colore oro; minori (micro): pallino, piccole e sbiadite (2026-12-12, richiesta utente).
const MACRO_MARK := "★"
const MICRO_MARK := "•"
const MACRO_COLOR := Color(1.0, 0.85, 0.45)
# Filtri della Cronologia (2026-12-12): categoria -> icona e chiave tr del nome, nell'ordine dei pulsanti. Spenti/accesi
# restano finché il gioco è aperto (non salvati).
const CATEGORY_FILTERS := [
	[ChronicleService.CATEGORY_VILLAGE, "🏠", "chronicle_category_village"],
	[ChronicleService.CATEGORY_CHIEFS, "👑", "chronicle_category_chiefs"],
	[ChronicleService.CATEGORY_DISCOVERIES, "💡", "chronicle_category_discoveries"],
	[ChronicleService.CATEGORY_TRADITIONS, "📜", "chronicle_category_traditions"],
	[ChronicleService.CATEGORY_RITES, "🕯️", "chronicle_category_rites"],
	[ChronicleService.CATEGORY_WAR, "⚔️", "chronicle_category_war"],
	[ChronicleService.CATEGORY_DISASTERS, "🔥", "chronicle_category_disasters"],
	[ChronicleService.CATEGORY_PEOPLE, "👥", "chronicle_category_people"],
	[ChronicleService.CATEGORY_VISITS, "🧳", "chronicle_category_visits"],
]


@onready var tab_container: TabContainer = $MarginContainer/VBoxContainer/TabContainer
@onready var events_list: VBoxContainer = $MarginContainer/VBoxContainer/TabContainer/EventsTab/EventsScroll/EventsList
@onready var size_filter_bar: HFlowContainer = $MarginContainer/VBoxContainer/TabContainer/EventsTab/SizeFilterBar
@onready var category_filter_bar: HFlowContainer = $MarginContainer/VBoxContainer/TabContainer/EventsTab/CategoryFilterBar
@onready var chiefs_list: VBoxContainer = $MarginContainer/VBoxContainer/TabContainer/ChiefsTab/ChiefsList
@onready var traditions_list: VBoxContainer = $MarginContainer/VBoxContainer/TabContainer/TraditionsTab/TraditionsList
@onready var close_button: Button = $MarginContainer/VBoxContainer/CloseButton

var _game_data: GameData = null
# Filtri spenti: categoria -> true, taglia (SIZE_MACRO/SIZE_MICRO) -> true.
var _hidden_categories: Dictionary = {}
var _category_buttons: Dictionary = {}  # categoria -> Button
var _all_categories_button: Button = null
var _hidden_sizes: Dictionary = {}


func _ready() -> void:
	title = tr("chronicle_tooltip")
	tab_container.set_tab_title(TAB_EVENTS, tr("chronicle_tab_events"))
	tab_container.set_tab_title(TAB_CHIEFS, tr("chronicle_tab_chiefs"))
	tab_container.set_tab_title(TAB_TRADITIONS, tr("chronicle_tab_traditions"))
	close_button.text = tr("close_menu")
	_build_filters()
	close_button.pressed.connect(hide)
	var transparent := ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RGBA8))
	add_theme_icon_override("close", transparent)
	add_theme_icon_override("close_pressed", transparent)


func open_dialog(game_data: GameData) -> void:
	_game_data = game_data
	_refresh_events()
	_refresh_chiefs()
	_refresh_traditions()
	exclusive = true
	popup_centered()


func _refresh_events() -> void:
	_clear(events_list)
	var entries: Array = _game_data.chronicle if _game_data != null else []
	if entries.is_empty():
		events_list.add_child(_empty_label(tr("chronicle_events_empty")))
		return
	var current_year := -1
	var shown := 0
	for i in range(entries.size() - 1, -1, -1):
		var entry: Dictionary = entries[i]
		if _hidden_sizes.has(String(entry.get("size", ""))) or _hidden_categories.has(String(entry.get("category", ""))):
			continue
		shown += 1
		var year := int(entry.get("year", 0))
		if year != current_year:
			current_year = year
			var header := Label.new()
			header.text = tr("chronicle_year").format({"year": year})
			header.add_theme_font_size_override("font_size", YEAR_FONT_SIZE)
			events_list.add_child(header)
		events_list.add_child(_event_row(entry))
	if shown == 0:
		events_list.add_child(_empty_label(tr("chronicle_events_filtered_empty")))


# Pulsanti dei filtri, accesi = mostrati: una riga per l'importanza (★ Importanti, • Minori), una per le categorie.
func _build_filters() -> void:
	size_filter_bar.add_child(_filter_button("%s %s" % [MACRO_MARK, tr("chronicle_filter_macro")],
		tr("chronicle_filter_macro_tooltip"), _hidden_sizes, ChronicleService.SIZE_MACRO))
	size_filter_bar.add_child(_filter_button("%s %s" % [MICRO_MARK, tr("chronicle_filter_micro")],
		tr("chronicle_filter_micro_tooltip"), _hidden_sizes, ChronicleService.SIZE_MICRO))
	_all_categories_button = Button.new()
	_all_categories_button.tooltip_text = tr("chronicle_filter_all_none_tooltip")
	_all_categories_button.add_theme_font_size_override("font_size", 12)
	_all_categories_button.pressed.connect(_on_all_categories_pressed)
	category_filter_bar.add_child(_all_categories_button)
	_category_buttons.clear()
	for filter in CATEGORY_FILTERS:
		var button := _filter_button("%s %s" % [filter[1], tr(filter[2])], "", _hidden_categories, filter[0])
		_category_buttons[filter[0]] = button
		category_filter_bar.add_child(button)
	_update_all_categories_button()


## "Tutte" se almeno una categoria è spenta (le accende tutte), altrimenti "Nessuna" (le spegne tutte).
func _on_all_categories_pressed() -> void:
	var show_all := not _hidden_categories.is_empty()
	for key in _category_buttons:
		(_category_buttons[key] as Button).set_pressed_no_signal(show_all)
		if show_all:
			_hidden_categories.erase(key)
		else:
			_hidden_categories[key] = true
	_update_all_categories_button()
	_refresh_events()


func _update_all_categories_button() -> void:
	if _all_categories_button == null:
		return
	_all_categories_button.text = tr("chronicle_filter_all") if not _hidden_categories.is_empty() else tr("chronicle_filter_none")


func _filter_button(text: String, tooltip: String, hidden: Dictionary, key: String) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = tooltip
	button.toggle_mode = true
	button.button_pressed = not hidden.has(key)
	button.add_theme_font_size_override("font_size", 12)
	button.toggled.connect(func(on: bool) -> void:
		if on:
			hidden.erase(key)
		else:
			hidden[key] = true
		_update_all_categories_button()
		_refresh_events())
	return button


func _category_icon(category: String) -> String:
	for filter in CATEGORY_FILTERS:
		if filter[0] == category:
			return filter[1]
	return ""


func _event_row(entry: Dictionary) -> Control:
	var is_macro := String(entry.get("size", "")) == ChronicleService.SIZE_MACRO
	var row := Label.new()
	row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.text = "%s %s   %s %s" % [MACRO_MARK if is_macro else MICRO_MARK,
		tr("chronicle_day").format({"day": int(entry.get("day", 0)) + 1}), _category_icon(String(entry.get("category", ""))),
		ChronicleService.entry_text(entry)]
	row.add_theme_font_size_override("font_size", MACRO_FONT_SIZE if is_macro else MICRO_FONT_SIZE)
	if is_macro:
		row.add_theme_color_override("font_color", MACRO_COLOR)
	else:
		row.modulate = Color(1, 1, 1, MICRO_ALPHA)
	return row


# Capi villaggio (2026-12-12, GameData.chief_terms — ChronicleService.start/end_chief_term): per ogni villaggio i mandati
# dal più recente, nome e date; chi è in carica in cima. Un capo eletto prima del registro (salvataggi vecchi) compare come
# "in carica" senza data. Nome del villaggio come intestazione solo se ce n'è più di uno.
func _refresh_chiefs() -> void:
	_clear(chiefs_list)
	var folk := GameSettings.active_human_folk
	var villages: Array = folk.villages if folk != null else []
	var any := false
	for village in villages:
		var terms := ChronicleService.list_chief_terms(_game_data, (village as Village).id)
		var untracked := _untracked_current_chief(village as Village, terms)
		if terms.is_empty() and untracked == "":
			continue
		if villages.size() > 1:
			var header := Label.new()
			header.text = (village as Village).get_display_name()
			header.add_theme_font_size_override("font_size", 15)
			chiefs_list.add_child(header)
		if untracked != "":
			chiefs_list.add_child(_chief_row(untracked, tr("chronicle_chief_current_untracked"), "", true,
				_judgments_of((village as Village).id, (village as Village).chief_individual_id)))
		for term in terms:
			chiefs_list.add_child(_chief_term_row(term))
		any = true
	if not any:
		chiefs_list.add_child(_empty_label(tr("chronicle_chiefs_empty")))


# Nome del capo in carica se non ha un mandato nel registro (eletto prima del 2026-12-12), "" altrimenti.
func _untracked_current_chief(village: Village, terms: Array) -> String:
	if not village.has_chief():
		return ""
	for term in terms:
		if int(term.get("chief_id", -1)) == village.chief_individual_id and int(term.get("end_year", -1)) < 0:
			return ""
	for individual in GameSettings.active_human_individuals:
		if individual != null and individual.id == village.chief_individual_id:
			return individual.name
	return ""


func _chief_term_row(term: Dictionary) -> VBoxContainer:
	var start := {"year": int(term.get("start_year", 0)), "day": int(term.get("start_day", 0)) + 1}
	var current := int(term.get("end_year", -1)) < 0
	var judgments := _judgments_of(int(term.get("village_id", -1)), int(term.get("chief_id", -1)))
	if current:
		return _chief_row(String(term.get("name", "")), tr("chronicle_chief_current").format(start), "", true, judgments)
	var dates := tr("chronicle_chief_term").format({"start_year": start["year"], "start_day": start["day"],
		"end_year": int(term.get("end_year", 0)), "end_day": int(term.get("end_day", 0)) + 1})
	var cause := int(term.get("end_cause", -1))
	var end_text := ""
	if cause == DeathTypes.DeathCause.KIDNAPPED:
		end_text = tr("chronicle_chief_end_kidnapped")
	elif cause == ChronicleService.TERM_END_NO_HUT:
		end_text = tr("chronicle_chief_end_no_hut")
	elif cause >= 0 and cause < DeathTypes.DeathCause.size():
		end_text = tr("chronicle_chief_end_death").format({"cause": tr("death_cause_" + String(DeathTypes.DeathCause.keys()[cause]).to_lower())})
	return _chief_row(String(term.get("name", "")), dates, end_text, false, judgments)


# Giudizi del Gran consiglio sul capo (GameData.chief_judgments, ChiefJudgmentService.judge), dal più vecchio.
func _judgments_of(village_id: int, chief_id: int) -> Array:
	var result: Array = []
	if _game_data == null or chief_id < 0:
		return result
	for judgment in _game_data.chief_judgments:
		if int(judgment.get("village_id", -1)) == village_id and int(judgment.get("chief_id", -1)) == chief_id:
			result.append(judgment)
	return result


# Una riga per giudizio: anno, voto (parola e numero), "resoconto"/"saltato", fiducia prima → dopo. In fondo la media del
# mandato, solo sui giudizi veri (i resoconti dei primi 6 mesi non contano, come per la fiducia).
func _add_judgment_rows(row: VBoxContainer, judgments: Array) -> void:
	if judgments.is_empty():
		return
	var sum := 0.0
	var counted := 0
	for judgment in judgments:
		var report_only := bool(judgment.get("report_only", false))
		var vote := float(judgment.get("vote", ChiefJudgmentService.NEUTRAL_VOTE))
		var notes := ""
		if report_only:
			notes += " · " + tr("chronicle_judgment_report")
		if String(judgment.get("outcome", "")) == "skipped":
			notes += " · " + tr("chronicle_judgment_skipped")
		var text := tr("chronicle_judgment_line").format({"year": int(judgment.get("year", 0)),
			"vote": ChiefJudgmentService.vote_text(vote), "notes": notes,
			"before": roundi(float(judgment.get("trust_before", 0.0)) * 100.0),
			"after": roundi(float(judgment.get("trust_after", 0.0)) * 100.0)})
		row.add_child(_small_label(text))
		if not report_only:
			sum += vote
			counted += 1
	if counted > 0:
		var average := Label.new()
		average.text = tr("chronicle_judgment_average").format({"vote": ChiefJudgmentService.vote_text(sum / float(counted)),
			"count": counted})
		average.add_theme_font_size_override("font_size", 12)
		row.add_child(average)


func _chief_row(chief_name: String, dates: String, end_text: String, current: bool, judgments: Array = []) -> VBoxContainer:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	var name_label := Label.new()
	name_label.text = chief_name
	name_label.add_theme_font_size_override("font_size", 17 if current else 14)
	row.add_child(name_label)
	row.add_child(_small_label(dates))
	if end_text != "":
		row.add_child(_small_label(end_text))
	_add_judgment_rows(row, judgments)
	row.add_child(HSeparator.new())
	return row


# Tradizioni (2026-12-10, TraditionService): per ogni villaggio del giocatore le tradizioni fissate, una riga ciascuna
# ("Tradizione: scelta"), sotto più piccole la data della scelta e la descrizione. Con più villaggi, il nome sopra.
func _refresh_traditions() -> void:
	_clear(traditions_list)
	var folk := GameSettings.active_human_folk
	var villages: Array = folk.villages if folk != null else []
	var any := false
	for village in villages:
		var chosen := TraditionService.list_chosen(village)
		if chosen.is_empty():
			continue
		if villages.size() > 1:
			var header := Label.new()
			header.text = (village as Village).get_display_name()
			header.add_theme_font_size_override("font_size", 15)
			traditions_list.add_child(header)
		for entry in chosen:
			traditions_list.add_child(_tradition_row(entry))
		any = true
	if not any:
		traditions_list.add_child(_empty_label(tr("chronicle_traditions_empty")))


func _tradition_row(entry: Dictionary) -> VBoxContainer:
	var rules: TraditionRules = entry["rules"]
	var option := String(entry["option"])
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	var title_label := Label.new()
	title_label.text = "%s: %s" % [tr(rules.display_name), tr(rules.get_option_name(option))]
	row.add_child(title_label)
	# Prima scelta e, se è cambiata dopo, ultima modifica.
	var day := int(entry["day"])
	if day >= 0:
		row.add_child(_small_label(tr("chronicle_tradition_since").format(_date(day))))
	var changed_day := int(entry.get("changed_day", day))
	if changed_day >= 0 and changed_day != day:
		row.add_child(_small_label(tr("chronicle_tradition_changed").format(_date(changed_day))))
	var option_description := rules.get_option_description(option)
	if option_description != "":
		row.add_child(_small_label(tr(option_description)))
	row.add_child(HSeparator.new())
	return row


func _date(absolute_day: int) -> Dictionary:
	return {"year": absolute_day / GameData.DAYS_PER_YEAR, "day": absolute_day % GameData.DAYS_PER_YEAR + 1}


func _small_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 11)
	label.modulate = Color(1, 1, 1, 0.65)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _clear(box: VBoxContainer) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _empty_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.modulate = Color(1, 1, 1, 0.6)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
