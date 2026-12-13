class_name DomesticationPanel
extends CanvasLayer

# Pannello delle Addomesticazioni (addomesticazione passo 3b, 2026-10-26, richiesta utente): overlay a tutto schermo
# come TechTreePanel, con due schede (Animali, Piante). Nessuno stato proprio: ad ogni refresh_content() rilegge
# GameData (punti, specie addomesticate e incontrate) e Folk (idee). Le addomesticazioni avanzano con le azioni, non con
# i pensieri: qui si guarda soltanto, salvo la spunta "Tieni i semi per l'orto" sulle carte delle piante (2026-12-10).
#
# Pausa della simulazione: come TechTreePanel, GameScene collega visibility_changed a
# _on_blocking_dialog_visibility_changed. Root/Background fermano i click verso la mappa, _input assorbe la tastiera.

# "+1" di debug su una specie con animali veri (cane passo 1): GameScene crea l'animale e aggiorna la scheda 🦌.
signal debug_add_animal_requested(species: String)

enum CardState { DOMESTICATED, IN_PROGRESS, HIDDEN }

const ANIMALS_TAB := 0
const PLANTS_TAB := 1
# Idea «Addomesticazione degli animali» (solo da scoperta, al primo lupo addomesticato): sblocca il pannello intero.
# 2026-11-13 (richiesta utente): prima era l'idea generale «Addomesticazione», tolta; i due rami hanno ciascuno la sua.
const DOMESTICATION_IDEA_ID := "animal_domestication"
# Idea delle piante (2026-11-13, punto 2): regalata dal primo orzo; prima la scheda Piante mostra solo la carta dell'orzo.
const PLANT_DOMESTICATION_IDEA_ID := "plant_domestication"
const CARD_SIZE := Vector2(260, 150)
# Stessi colori degli stati di TechTreePanel (completata/disponibile/bloccata).
const STATE_BG_COLORS := {
	CardState.DOMESTICATED: Color(0.14, 0.32, 0.18),
	CardState.IN_PROGRESS: Color(0.14, 0.24, 0.38),
	CardState.HIDDEN: Color(0.16, 0.16, 0.18),
}
const STATE_BORDER_COLORS := {
	CardState.DOMESTICATED: Color(0.40, 0.80, 0.46),
	CardState.IN_PROGRESS: Color(0.45, 0.68, 0.95),
	CardState.HIDDEN: Color(0.35, 0.35, 0.38),
}

@onready var title_label: Label = $Root/MarginContainer/VBoxContainer/HeaderRow/TitleLabel
@onready var close_button: Button = $Root/MarginContainer/VBoxContainer/HeaderRow/CloseButton
@onready var tab_container: TabContainer = $Root/MarginContainer/VBoxContainer/TabContainer
@onready var animals_box: VBoxContainer = $Root/MarginContainer/VBoxContainer/TabContainer/AnimalsScroll/AnimalsBox
@onready var plants_box: VBoxContainer = $Root/MarginContainer/VBoxContainer/TabContainer/PlantsScroll/PlantsBox

var _human_folk: Folk
var _game_data: GameData


func _ready() -> void:
	title_label.text = tr("domestication_panel_title")
	close_button.text = tr("close_menu")
	close_button.pressed.connect(hide)
	tab_container.set_tab_title(ANIMALS_TAB, tr("domestication_tab_animals"))
	tab_container.set_tab_title(PLANTS_TAB, tr("domestication_tab_plants"))


func open_dialog(human_folk: Folk, game_data: GameData) -> void:
	_human_folk = human_folk
	_game_data = game_data
	refresh_content()
	show()


func refresh_content() -> void:
	if _human_folk == null or _game_data == null:
		return
	_clear(animals_box)
	_clear(plants_box)
	_fill_animals()
	_fill_plants()
	# Due rami indipendenti (2026-11-13): ogni scheda c'è quando il suo ramo è iniziato (vedi is_available).
	var animals_on := animals_available(_human_folk, _game_data)
	var plants_on := plants_available(_human_folk, _game_data)
	tab_container.set_tab_hidden(ANIMALS_TAB, not animals_on and plants_on)
	tab_container.set_tab_hidden(PLANTS_TAB, not plants_on)
	if tab_container.is_tab_hidden(tab_container.current_tab):
		tab_container.current_tab = PLANTS_TAB if plants_on and not animals_on else ANIMALS_TAB


# Pulsante 🐾 (2026-11-07, decisione utente, strada A): con l'idea «Addomesticazione» il pannello intero; prima, solo la
# carta della prima addomesticazione (specie senza idea richiesta, il cane), dalla prima visita del suo branco selvatico
# o dal primo punto: così il giocatore vede a che punto è. Letta da GameScene._refresh_domestication_button.
static func is_available(human_folk: Folk, game_data: GameData) -> bool:
	return animals_available(human_folk, game_data) or plants_available(human_folk, game_data)


# Ramo delle piante (2026-11-13, punto 2): dall'idea delle piante o dalla prima unità raccolta di una specie vegetale.
static func plants_available(human_folk: Folk, game_data: GameData) -> bool:
	if human_folk == null or game_data == null:
		return false
	if human_folk.completed_ideas.has(PLANT_DOMESTICATION_IDEA_ID):
		return true
	# Dalla prima oncia raccolta (2026-11-13, richiesta utente): conta anche il resto non ancora diventato punto.
	for species in DomesticPlantCalculator.list_species():
		if DomesticationPointsService.get_points(game_data, species) > 0 or game_data.domesticated_species.has(species) 				or int(game_data.domestication_harvest_units.get(species, 0)) > 0:
			return true
	return false


# Ramo degli animali: con l'idea il pannello intero; prima, solo la carta del cane.
static func animals_available(human_folk: Folk, game_data: GameData) -> bool:
	if human_folk == null or game_data == null:
		return false
	if human_folk.completed_ideas.has(DOMESTICATION_IDEA_ID):
		return true
	for species in DomesticAnimalCalculator.list_species_for_display():
		var rules := DomesticAnimalCalculator.get_rules(species)
		if rules == null or rules.required_idea_id != "":
			continue
		if DomesticationPointsService.get_points(game_data, species) > 0:
			return true
		var group := WildAnimalGroupService.find_group(game_data, rules.wild_species_name)
		if group != null and group.notified_first_visit:
			return true
	return false


func _has_full_access() -> bool:
	return _human_folk.completed_ideas.has(DOMESTICATION_IDEA_ID)


func _clear(box: Container) -> void:
	# remove_child + queue_free: i vecchi riquadri spariscono subito (stesso motivo di TechTreePanel.refresh_content).
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _fill_animals() -> void:
	var cards := HFlowContainer.new()
	cards.add_theme_constant_override("h_separation", 12)
	cards.add_theme_constant_override("v_separation", 12)
	animals_box.add_child(cards)
	for species in DomesticAnimalCalculator.list_species_for_display():
		var rules := DomesticAnimalCalculator.get_rules(species)
		if rules == null:
			continue
		# Il cane (nessuna idea richiesta) sempre; le altre solo con l'idea nota: prima non si rivelano (2026-11-03,
		# richiesta utente). Regola del primo incontro tolta il 2026-11-12.
		if rules.required_idea_id != "" and not _human_folk.completed_ideas.has(rules.required_idea_id):
			continue
		cards.add_child(_build_card(rules))


# Piante (2026-11-13, punto 2): una carta per specie vegetale (oggi solo l'orzo), prima dell'idea con l'avviso su come
# arriva.
func _fill_plants() -> void:
	if not _human_folk.completed_ideas.has(PLANT_DOMESTICATION_IDEA_ID):
		plants_box.add_child(_notice_label(tr("domestication_plants_locked_notice").format({
			"idea": _idea_name(PLANT_DOMESTICATION_IDEA_ID), "lore": _idea_name("plant_lore"),
		})))
	var cards := HFlowContainer.new()
	cards.add_theme_constant_override("h_separation", 12)
	cards.add_theme_constant_override("v_separation", 12)
	plants_box.add_child(cards)
	for species in DomesticPlantCalculator.list_species():
		var rules := DomesticPlantCalculator.get_rules(species)
		# Dal 2026-11-15 (grano): la carta c'è dalla prima oncia raccolta della specie, così una pianta non ancora trovata
		# non si vede (l'orzo, la prima, apre il pannello stesso).
		if rules != null and (DomesticationPointsService.get_points(_game_data, species) > 0 \
				or int(_game_data.domestication_harvest_units.get(species, 0)) > 0 or _game_data.domesticated_species.has(species)):
			cards.add_child(_build_plant_card(rules))


# Come avanza una pianta (2026-11-15, generico per specie): raccolta, zuppa, prodotto, tetto e orto, solo le voci usate.
func _plant_hint(rules: DomesticPlantRules) -> String:
	var lines: Array[String] = []
	if rules.harvested_units_per_point > 0:
		lines.append(tr("domestication_plant_hint_gather").format({
			"resource": IconRegistry.get_resource_display_name(rules.harvest_resource_name), "units": rules.harvested_units_per_point}))
	if rules.points_per_meal > 0:
		lines.append(tr("domestication_plant_hint_meal").format({"meal": rules.points_per_meal}))
	if rules.points_per_product > 0:
		lines.append(tr("domestication_plant_hint_product").format({
			"product": IconRegistry.get_resource_display_name(rules.product_resource_name), "points": rules.points_per_product}))
	if rules.wild_points_cap > 0:
		lines.append(tr("domestication_plant_hint_cap").format({"cap": rules.wild_points_cap}))
	return "\n".join(lines)


func _build_plant_card(rules: DomesticPlantRules) -> PanelContainer:
	var done := _game_data.domesticated_species.has(rules.species_name)
	var state := CardState.DOMESTICATED if done else CardState.IN_PROGRESS
	var style := StyleBoxFlat.new()
	style.bg_color = STATE_BG_COLORS[state]
	style.border_color = STATE_BORDER_COLORS[state]
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(8)
	var card := PanelContainer.new()
	card.custom_minimum_size = CARD_SIZE
	card.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	card.add_child(box)
	if done:
		box.add_child(_title_label(tr(rules.display_name)))
		var done_label := _plain_label(tr("domestication_plant_done").format({
			"species": tr(rules.wild_display_name), "year": int(_game_data.domestication_years.get(rules.species_name, 0))}))
		done_label.add_theme_color_override("font_color", STATE_BORDER_COLORS[CardState.DOMESTICATED])
		box.add_child(done_label)
	else:
		box.add_child(_title_label(tr(rules.wild_display_name)))
		var points := DomesticationPointsService.get_points(_game_data, rules.species_name)
		var progress_label := _plain_label(tr("domestication_state_in_progress"))
		progress_label.add_theme_color_override("font_color", STATE_BORDER_COLORS[CardState.IN_PROGRESS])
		box.add_child(progress_label)
		box.add_child(_bar(rules.domestication_points_required, points))
		box.add_child(_plain_label("%d / %d" % [points, rules.domestication_points_required]))
		box.add_child(_plain_label(tr("domestication_will_become").format({"species": tr(rules.display_name)})))
		var hint_label := _plain_label(_plant_hint(rules))
		hint_label.add_theme_color_override("font_color", Color(0.7, 0.72, 0.78))
		box.add_child(hint_label)
		# Zuppa e tetto (2026-12-10): fin dove la zuppa con il seme selvatico fa ancora avanzare la specie.
		if rules.points_per_meal > 0 and rules.wild_points_cap > 0:
			var seed_label := IconRegistry.get_resource_display_name(rules.harvest_resource_name).to_lower()
			var soup_state := _plain_label(
				tr("domestication_soup_points_left").format({"seed": seed_label, "points": mini(points, rules.wild_points_cap), "cap": rules.wild_points_cap})
				if points < rules.wild_points_cap else tr("domestication_soup_cap_reached").format({"seed": seed_label}))
			soup_state.add_theme_color_override("font_color", Color(0.7, 0.72, 0.78))
			box.add_child(soup_state)
	_add_kept_seeds_toggle(box, rules)
	return card


# Spunta "Tieni i semi per l'orto" (2026-12-10, richiesta utente): la zuppa non usa il seme selvatico della specie
# (GameData.soup_kept_seeds, letto da HomeSoupService.soup_seed_names). Sempre presente, anche dopo l'addomesticazione,
# per ogni specie il cui seme selvatico va nella zuppa.
func _add_kept_seeds_toggle(box: VBoxContainer, rules: DomesticPlantRules) -> void:
	var seed_name := rules.harvest_resource_name
	if seed_name == "" or not HomeSoupService.grain_names().has(seed_name):
		return
	var toggle := CheckBox.new()
	toggle.text = tr("domestication_keep_seeds")
	toggle.button_pressed = _game_data.soup_kept_seeds.has(seed_name)
	# Tooltip a righe (2026-12-10, richiesta utente: cosa fa, quando conviene, cosa perdi), generico: niente nome del seme
	# né numeri, la carta dice già di quale specie si parla. Casi: specie già domestica; seme che nella zuppa fa avanzare
	# l'addomesticazione; seme che nella zuppa è solo cibo (lino).
	var line_keys: Array[String] = []
	if _game_data.domesticated_species.has(rules.species_name):
		line_keys = ["domestication_keep_seeds_tip_what_done", "domestication_keep_seeds_tip_done", "domestication_keep_seeds_tip_cost"]
	elif rules.points_per_meal <= 0:
		line_keys = ["domestication_keep_seeds_tip_what", "domestication_keep_seeds_tip_no_points"]
	else:
		line_keys = ["domestication_keep_seeds_tip_what", "domestication_keep_seeds_tip_when", "domestication_keep_seeds_tip_cost"]
	var tip_lines: PackedStringArray = []
	for key in line_keys:
		tip_lines.append(tr(key))
	toggle.tooltip_text = "\n".join(tip_lines)
	# In fondo alla carta, allineata tra carte addomesticate e in corso (2026-12-10, richiesta utente).
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(spacer)
	toggle.toggled.connect(func(pressed: bool) -> void:
		if pressed:
			_game_data.soup_kept_seeds[seed_name] = true
		else:
			_game_data.soup_kept_seeds.erase(seed_name))
	box.add_child(toggle)


func _state_of(rules: DomesticAnimalRules) -> CardState:
	if _game_data.domesticated_species.has(rules.species_name):
		return CardState.DOMESTICATED
	# Passo C (2026-11-12): specie non ancora scoperta = scheda "?" al suo posto (ordine fisso).
	if not DomesticationPointsService.is_discovered(_game_data, rules.species_name):
		return CardState.HIDDEN
	return CardState.IN_PROGRESS


func _build_card(rules: DomesticAnimalRules) -> PanelContainer:
	var state := _state_of(rules)
	var style := StyleBoxFlat.new()
	style.bg_color = STATE_BG_COLORS[state]
	style.border_color = STATE_BORDER_COLORS[state]
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(8)

	var card := PanelContainer.new()
	card.custom_minimum_size = CARD_SIZE
	card.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	card.add_child(box)

	# Carta in due tempi (2026-11-07, richiesta utente, uguale per tutte le specie): finché è in corso racconta la specie
	# selvatica (branco, aggressività, punti, cosa ne deriverà); addomesticata, solo la specie domestica e l'anno.
	if state == CardState.DOMESTICATED:
		_add_domesticated_rows(box, rules)
	elif state == CardState.HIDDEN:
		box.add_child(_title_label("?"))
		var hidden_label := _plain_label(tr("domestication_species_unknown"))
		hidden_label.add_theme_color_override("font_color", Color(0.7, 0.72, 0.78))
		box.add_child(hidden_label)
	else:
		_add_in_progress_rows(box, rules)

	# Debug: solo il "+1" animale (il "+100" punti tolto il 2026-12-10, richiesta utente). Mai visibile in una build pulita.
	if DebugLogging.ENABLED:
		if rules.individuals_enabled:
			var add_animal_button := Button.new()
			add_animal_button.text = "+1 %s" % tr(rules.display_name)
			add_animal_button.size_flags_horizontal = Control.SIZE_SHRINK_END
			add_animal_button.pressed.connect(func() -> void: debug_add_animal_requested.emit(rules.species_name))
			box.add_child(add_animal_button)
	return card


func _add_domesticated_rows(box: VBoxContainer, rules: DomesticAnimalRules) -> void:
	box.add_child(_title_label(tr(rules.display_name)))
	var wild_name := tr("animal_species_" + rules.wild_species_name)
	var done_label := Label.new()
	if _game_data.domestication_years.has(rules.species_name):
		done_label.text = _species_text("domestication_done", rules).format({
			"species": wild_name, "year": int(_game_data.domestication_years[rules.species_name])})
	else:
		done_label.text = _species_text("domestication_done_no_year", rules).format({"species": wild_name})
	done_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	done_label.add_theme_color_override("font_color", STATE_BORDER_COLORS[CardState.DOMESTICATED])
	box.add_child(done_label)


# In corso: titolo del branco selvatico, quanti animali e aggressività media come barra senza numero (stessa regola del
# pannello del singolo animale; branco assente o vuoto: una riga sola), punti verso la soglia, cosa ne deriverà e una
# riga che spiega cosa fa salire e scendere l'aggressività.
func _add_in_progress_rows(box: VBoxContainer, rules: DomesticAnimalRules) -> void:
	# Titolo: il branco quando la specie ha la sua riga (il cane, dai lupi), se no il nome unico del selvatico.
	var group_key := "domestication_wild_group_%s" % rules.species_name
	var title := tr(group_key)
	if title == group_key:
		title = KeptAnimalService.species_display_name(rules.species_name, true)
	box.add_child(_title_label(title))
	# Branco e aggressività: solo per le specie che avanzano con le visite (il cane, dal lupo). Le altre (2026-11-12) con
	# le catture vive (DomesticAnimalRules.capture_points_*) o, per ora, con nessun modo.
	var by_visits := rules.required_idea_id == ""
	var group := WildAnimalGroupService.find_group(_game_data, rules.wild_species_name) if by_visits else null
	if not by_visits:
		pass
	elif group == null or group.animals.is_empty():
		box.add_child(_plain_label(tr("domestication_pack_none")))
	else:
		var total := 0.0
		for animal in group.animals:
			total += animal.aggression
		box.add_child(_plain_label(tr("domestication_pack_count").format({"count": group.animals.size()})))
		box.add_child(_plain_label(tr("domestication_pack_aggression")))
		box.add_child(_bar(100, total / float(group.animals.size())))

	var points := DomesticationPointsService.get_points(_game_data, rules.species_name)
	var progress_label := _plain_label(tr("domestication_state_in_progress"))
	progress_label.add_theme_color_override("font_color", STATE_BORDER_COLORS[CardState.IN_PROGRESS])
	box.add_child(progress_label)
	box.add_child(_bar(rules.domestication_points_required, points))
	box.add_child(_plain_label("%d / %d" % [points, rules.domestication_points_required]))
	box.add_child(_plain_label(tr("domestication_will_become").format({"species": tr(rules.display_name)})))
	if not by_visits and _uses_capture_points(rules):
		_add_captivity_stats(box, rules)

	var hint_key := "domestication_pack_hint"
	if not by_visits:
		hint_key = "domestication_capture_hint" if _uses_capture_points(rules) else "domestication_no_method_hint"
	var hint_label := _plain_label(tr(hint_key))
	hint_label.add_theme_color_override("font_color", Color(0.7, 0.72, 0.78))
	box.add_child(hint_label)


# Statistiche della cattività (2026-11-12): catturati, morti, nati, in tettoia adesso e vita di un animale catturato oggi.
func _add_captivity_stats(box: VBoxContainer, rules: DomesticAnimalRules) -> void:
	var species := rules.species_name
	var kept_now := KeptAnimalService.kept_count(_game_data, species)
	box.add_child(_plain_label(tr("domestication_stats_line").format({
		"captured": KeptAnimalService.get_stat(_game_data, species, "captured"),
		"died": KeptAnimalService.get_stat(_game_data, species, "died"),
		"born": KeptAnimalService.get_stat(_game_data, species, "born"),
		"kept": kept_now,
	})))
	box.add_child(_plain_label(tr("domestication_stats_life").format({
		"days": DomesticAnimalLifeService.captivity_life_days(_game_data, rules)})))


static func _uses_capture_points(rules: DomesticAnimalRules) -> bool:
	return KeptAnimalService.can_be_kept(rules)


# Testo per specie se c'è (es. domestication_done_dog, per il genere e il plurale giusti), altrimenti quello generico.
func _species_text(key: String, rules: DomesticAnimalRules) -> String:
	var specific_key := "%s_%s" % [key, rules.species_name]
	var specific := tr(specific_key)
	return specific if specific != specific_key else tr(key)


func _title_label(text: String) -> Label:
	var label := _plain_label(text)
	label.add_theme_font_size_override("font_size", 18)
	return label


func _plain_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _bar(max_value: float, value: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.max_value = maxf(max_value, 1.0)
	bar.value = clampf(value, 0.0, bar.max_value)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 10)
	return bar


func _notice_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", Color(0.95, 0.78, 0.25))
	return label


func _idea_name(idea_id: String) -> String:
	var idea := IdeaCalculator.get_idea(idea_id)
	return tr(idea.display_name) if idea != null else idea_id


func _input(event: InputEvent) -> void:
	var key_event := event as InputEventKey
	if not visible or key_event == null:
		return
	if key_event.pressed and not key_event.echo and key_event.keycode == KEY_ESCAPE:
		hide()
	get_viewport().set_input_as_handled()
