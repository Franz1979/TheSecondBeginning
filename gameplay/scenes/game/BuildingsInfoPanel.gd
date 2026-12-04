class_name BuildingsInfoPanel
extends VBoxContainer

# Corpo del pannello edifici dentro GameInfoTabs.buildings_tab (2026-09-12, richiesta utente — "un
# info panel edifici, concettualmente simile a quella population, in cui elenchi tutti gli
# edifici, il tipo e magari lo stato, con il bottoncino di vai lì come per le persone") — stesso
# principio "muto"/stessa struttura di HumanPopulationInfoPanel: riceve solo dati già risolti
# (Array[Building], GameScene già ha macro_world.buildings a portata di mano), un bottone "🎯" per
# riga che emette solo un segnale (mai selezione/camera decise qui dentro), nessuno scroll/
# paginazione (stesso numero ridotto di edifici per cui la lista popolazione già non ne aveva
# bisogno).
#
# A differenza di HumanPopulationInfoPanel (popolato una volta sola dopo il seeding, mai
# aggiornato — gap noto, mai chiuso, non toccato qui): questo pannello VA aggiornato ogni volta
# che un edificio cambia stato (piazzato/completato) o al tick giornaliero, perché "in
# costruzione"/"completo" è per natura un dato che cambia nel tempo — vedi GameScene per i punti
# esatti da cui show_buildings viene richiamato.


# Stesso principio "muto" di HumanPopulationInfoPanel.individual_center_requested — questo
# pannello non decide MAI da sé selezione/camera, si limita a segnalare "l'utente ha chiesto
# questo edificio".
signal building_center_requested(building: Building)

const CENTER_BUTTON_TEXT := "🎯"

@onready var summary_label: Label = $SummaryRow/SummaryLabel
@onready var expand_button: Button = $SummaryRow/ExpandButton
@onready var list_container: VBoxContainer = $ListContainer

var _expanded: bool = false
# Categoria (int) -> true se il suo gruppo è aperto; manca = chiuso.
var _expanded_categories: Dictionary = {}
# id edificio -> abitanti (da GameScene, show_buildings).
var _residents_by_building: Dictionary = {}


func _ready() -> void:
	expand_button.text = "+"
	expand_button.pressed.connect(_on_expand_pressed)
	list_container.visible = false


# buildings già risolto dal chiamante (GameScene) come Array[Building] — stesso principio "dati
# già pronti" del resto della famiglia di pannelli. Ricostruita per intero ad ogni chiamata (stesso
# principio "rebuild da zero" già in uso ovunque nel progetto per contenuto derivato, es.
# HumanPopulationInfoPanel.show_population) — nessun aggiornamento incrementale riga-per-riga, il
# costo resta trascurabile per il numero di edifici in gioco oggi.
func show_buildings(buildings: Array[Building], residents_by_building: Dictionary = {}) -> void:
	_residents_by_building = residents_by_building
	var complete_count := 0
	for building in buildings:
		if building.is_complete:
			complete_count += 1
	summary_label.text = tr("buildings_panel_summary_label").format({
		"total": buildings.size(),
		"complete": complete_count,
		"under_construction": buildings.size() - complete_count,
	})

	for child in list_container.get_children():
		child.queue_free()
	# Gruppi per categoria (2026-12-03, richiesta utente): una riga di titolo per categoria con +/-, nell'ordine della
	# barra di costruzione (BuildBar.CATEGORY_ORDER), poi le categorie fuori da quell'elenco (macerie). Lo stato aperto/
	# chiuso di ogni gruppo resta fra un aggiornamento e l'altro (_expanded_categories); di base chiusi.
	var by_category: Dictionary = {}  # categoria (int) -> Array di Building, nell'ordine dell'elenco
	for building in buildings:
		var category: int = int(building.rules.category) if building.rules != null else -1
		if not by_category.has(category):
			by_category[category] = []
		(by_category[category] as Array).append(building)
	var ordered_categories: Array[int] = []
	for category in BuildBar.CATEGORY_ORDER:
		if by_category.has(category):
			ordered_categories.append(category)
	for category in by_category.keys():
		if not ordered_categories.has(int(category)):
			ordered_categories.append(int(category))
	for category in ordered_categories:
		var group_buildings: Array = by_category[category]
		# Ordine nel gruppo (2026-12-03, richiesta utente): per nome, poi per numero.
		group_buildings.sort_custom(_sorts_before)
		var group_list := VBoxContainer.new()
		group_list.visible = bool(_expanded_categories.get(category, false))
		list_container.add_child(_build_category_header(category, group_buildings.size(), group_list))
		_fill_group_rows(group_list, group_buildings)
		list_container.add_child(group_list)


func _display_name(building: Building) -> String:
	return tr(building.rules.building_name) if building.rules != null else building.building_type_name


func _sorts_before(a: Building, b: Building) -> bool:
	var name_a := _display_name(a).to_lower()
	var name_b := _display_name(b).to_lower()
	if name_a != name_b:
		return name_a < name_b
	return a.id < b.id


# Titolo di un gruppo: [+/-] icona Nome (n). Il bottone apre/chiude solo `group_list`.
func _build_category_header(category: int, count: int, group_list: VBoxContainer) -> Control:
	var header := HBoxContainer.new()
	var toggle := Button.new()
	toggle.text = "-" if group_list.visible else "+"
	toggle.add_theme_font_size_override("font_size", 10)
	toggle.custom_minimum_size = Vector2(20, 0)
	toggle.pressed.connect(_on_category_toggle_pressed.bind(category, toggle, group_list))
	header.add_child(toggle)
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 11)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var category_text := tr("building_category_other")
	if category >= 0 and category < BuildingTypes.Category.size():
		category_text = "%s %s" % [IconRegistry.get_building_category_icon(category),
				tr("building_category_" + String(BuildingTypes.Category.keys()[category]).to_lower())]
	label.text = "%s (%d)" % [category_text, count]
	header.add_child(label)
	return header


func _on_category_toggle_pressed(category: int, toggle: Button, group_list: VBoxContainer) -> void:
	group_list.visible = not group_list.visible
	_expanded_categories[category] = group_list.visible
	toggle.text = "-" if group_list.visible else "+"


# Righe degli edifici di un gruppo dentro `target` (rientrate rispetto al titolo).
func _fill_group_rows(target: VBoxContainer, buildings: Array) -> void:
	# Edifici a pezzi collegati (2026-10-07, richiesta utente — BuildingRules.is_linear: vallo, in futuro mura e strade):
	# una sola riga per tipo, al posto del primo pezzo nell'ordine dell'elenco (_build_linear_group_row). Il conteggio in
	# cima conta comunque ogni pezzo.
	var linear_groups: Dictionary = {}  # building_type_name -> Array di Building
	for building in buildings:
		if building.rules != null and building.rules.is_linear:
			if not linear_groups.has(building.building_type_name):
				linear_groups[building.building_type_name] = []
			(linear_groups[building.building_type_name] as Array).append(building)
	var shown_linear_types: Dictionary = {}
	for building: Building in buildings:
		if building.rules != null and building.rules.is_linear:
			if shown_linear_types.has(building.building_type_name):
				continue
			shown_linear_types[building.building_type_name] = true
			target.add_child(_indented(_build_linear_group_row(linear_groups[building.building_type_name])))
			continue
		var row := HBoxContainer.new()
		# Bottone "vai lì" per riga, a SINISTRA (2026-09-12, richiesta utente). Tornato il 2026-10-07: la riga cliccabile
		# si è rivelata poco intuitiva.
		row.add_child(_make_center_button(building))

		# Sempre una riga sola (2026-12-03, richiesta utente): il nome si accorcia coi puntini (intero nel tooltip), lo
		# stato a destra resta sempre visibile.
		var name_label := Label.new()
		name_label.add_theme_font_size_override("font_size", 10)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.clip_text = true
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var type_name: String = tr(building.rules.building_name) if building.rules != null else building.building_type_name
		name_label.text = "%s #%d" % [type_name, building.id]
		name_label.tooltip_text = TooltipText.wrap(name_label.text)
		name_label.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_child(name_label)
		_add_state_labels(row, building)

		target.add_child(_indented(row))


# Stato a destra della riga (2026-12-03, richiesta utente): completo -> Integrità N% (punti nel tooltip), e per le case
# 👤abitanti/posti; in costruzione -> fase e percentuale (come nel pannello di dettaglio); demolizione -> lo stato.
func _add_state_labels(row: HBoxContainer, building: Building) -> void:
	if building.is_marked_for_demolition:
		row.add_child(_make_state_label(tr(_status_key(building)), ""))
		return
	if not building.is_complete:
		var phase_data := BuildingInfoPanel.get_construction_phase_percent(building)
		var phase_key: String = BuildingInfoPanel.CONSTRUCTION_PHASE_NAME_KEYS.get(String(phase_data["phase"]),
			"building_status_under_construction")
		row.add_child(_make_state_label("%s %d%%" % [tr(phase_key), int(round(float(phase_data["percent"])))], ""))
		return
	var max_durability: int = building.rules.max_durability if building.rules != null else 0
	if max_durability > 0:
		var percent: int = floori(clampf(building.current_durability / float(max_durability), 0.0, 1.0) * 100.0 + 0.000001)
		row.add_child(_make_state_label(tr("buildings_panel_integrity_short").format({"percent": percent}),
			tr("buildings_panel_integrity_tooltip").format({"points": roundi(building.current_durability), "max": max_durability})))
	elif building.rules == null or building.rules.waste_capacity <= 0:
		row.add_child(_make_state_label(tr("building_status_complete"), ""))
	# Fossa dei rifiuti (2026-12-03, richiesta utente — "Completo" sembrava "piena"): riempimento in %, quantità nel tooltip.
	if building.rules != null and building.rules.waste_capacity > 0:
		var capacity: int = building.rules.waste_capacity
		var stored: int = WasteDisposalService.get_pit_fill(building)
		var fill_percent: int = floori(clampf(float(stored) / float(capacity), 0.0, 1.0) * 100.0 + 0.000001)
		row.add_child(_make_state_label(tr("buildings_panel_waste_fill_short").format({"percent": fill_percent}),
			tr("building_info_waste_fill").format({"stored": stored, "capacity": capacity})))
	if building.rules != null and building.rules.max_residents > 0:
		var count: int = int(_residents_by_building.get(building.id, 0))
		var max_residents: int = AssignHouseService.get_max_residents(building)
		row.add_child(_make_state_label(tr("buildings_panel_residents_short").format({"count": count, "max": max_residents}),
			tr("buildings_panel_residents_tooltip").format({"count": count, "max": max_residents})))


func _make_state_label(text: String, tooltip: String) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 10)
	label.text = text
	if tooltip != "":
		label.tooltip_text = TooltipText.wrap(tooltip)
		label.mouse_filter = Control.MOUSE_FILTER_PASS
	return label


# Rientro a sinistra delle righe dentro un gruppo.
func _indented(row: Control) -> Control:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_child(row)
	return margin


# Stato di un edificio (chiave tr()): completo / in costruzione; "da demolire" o "in demolizione" (2026-09-27), come nel
# pannello di dettaglio.
func _status_key(building: Building) -> String:
	if building.is_marked_for_demolition:
		var demolition_started: bool = float(building.construction_progress.get(DemolishAction.LABOR_KEY, 0.0)) > 0.0
		return "building_status_demolition_in_progress" if demolition_started else "building_status_marked_for_demolition"
	return "building_status_complete" if building.is_complete else "building_status_under_construction"


# Stato -> chiave tr() del conteggio nel riassunto di una riga a pezzi collegati ("12 completi"), nell'ordine mostrato.
const LINEAR_GROUP_COUNT_KEYS := {
	"building_status_complete": "buildings_panel_group_complete",
	"building_status_under_construction": "buildings_panel_group_under_construction",
	"building_status_marked_for_demolition": "buildings_panel_group_marked_for_demolition",
	"building_status_demolition_in_progress": "buildings_panel_group_demolition_in_progress",
}


# Riga unica di un tipo a pezzi collegati, non espandibile: "Vallo di terra (13) — 12 completi, 1 in costruzione", o con
# un solo stato "Vallo di terra (13) — Completo". Su una riga, troncata con i puntini (testo intero nel tooltip). 🎯:
# seleziona e centra il primo pezzo in costruzione, altrimenti il primo pezzo.
func _build_linear_group_row(pieces: Array) -> Control:
	var first: Building = pieces[0]
	var target: Building = null
	var count_by_status: Dictionary = {}
	for piece in pieces:
		var status_key := _status_key(piece)
		count_by_status[status_key] = int(count_by_status.get(status_key, 0)) + 1
		if target == null and not piece.is_complete and not piece.is_marked_for_demolition:
			target = piece
	if target == null:
		target = first
	var status_text := ""
	if count_by_status.size() == 1:
		status_text = tr(String(count_by_status.keys()[0]))
	else:
		var parts: Array[String] = []
		for status_key in LINEAR_GROUP_COUNT_KEYS.keys():
			if count_by_status.has(status_key):
				parts.append(tr(LINEAR_GROUP_COUNT_KEYS[status_key]).format({"count": count_by_status[status_key]}))
		status_text = ", ".join(parts)
	var type_name: String = tr(first.rules.building_name) if first.rules != null else first.building_type_name
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 10)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.text = "%s (%d) — %s" % [type_name, pieces.size(), status_text]
	label.tooltip_text = TooltipText.wrap(label.text)
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	var row := HBoxContainer.new()
	row.add_child(_make_center_button(target))
	row.add_child(label)
	return row


# 🎯 a sinistra della riga: seleziona e centra `building` (building_center_requested).
func _make_center_button(building: Building) -> Button:
	var center_button := Button.new()
	center_button.text = CENTER_BUTTON_TEXT
	center_button.tooltip_text = TooltipText.wrap(tr("buildings_panel_center_button_tooltip"))
	center_button.flat = true
	center_button.add_theme_font_size_override("font_size", 10)
	center_button.custom_minimum_size = Vector2(20, 0)
	center_button.pressed.connect(_on_center_button_pressed.bind(building))
	return center_button


func _on_center_button_pressed(building: Building) -> void:
	building_center_requested.emit(building)


func _on_expand_pressed() -> void:
	_expanded = not _expanded
	list_container.visible = _expanded
	expand_button.text = "-" if _expanded else "+"
