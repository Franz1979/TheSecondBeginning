class_name AgriculturePanel
extends VBoxContainer

# Corpo della scheda 🌾 di GameInfoTabs (2026-12-08, richiesta utente): l'agricoltura in un posto solo, come la scheda 🦌
# per gli animali. Le regole sono quelle di prima (GameData.stock_cultivation_auto, stock_field_care_remedy/threshold,
# stock_field_seeds): spostate qui, comportamento del gioco invariato. Il valore del singolo campo resta nel suo pannello.
# Sotto-schede (passo 1, 2026-12-08):
#   - "Tutte": le regole generali, Semina e mietitura automatiche e Cura dei campi; spente col motivo finché mancano un
#     terreno coltivato (la prima) o un campo con la Gestione scorte (la seconda). Più avanti il riassunto per specie.
#   - una per ogni specie con semi (niente perenni: il prato), anche selvatica, perché con l'Addomesticazione delle piante
#     diventano note tutte. Tre parti: Scelte (once del seme domestico nel capanno, "Semi nei campi"; spenta col motivo
#     finché la specie non è addomesticata o mancano campo e Gestione scorte), Coltivato domestico (campi) e Coltivato
#     selvatico (orto): resoconti ancora vuoti, il registro arriva al passo 2.
#   - "Prato da fieno" (2026-12-08, richiesta utente): solo resoconto, c'è se esiste un Prato da foraggio o il suo registro.
#     In corso (lotti per stadio, CultivationService.meadow_look) e tabella anno scorso / quest'anno del fieno falciato e
#     perso (CultivationRecordService.KIND_MEADOW). La sua regola, "Mietitura automatica dei prati", sta in "Tutte".
# Ricostruito da GameScene entrando nella scheda e qui al cambio di sotto-scheda.

signal cultivation_auto_changed(enabled: bool)

const FONT_SIZE := 12
const ICON_SIDE := 20.0
const TAB_ICON_SIDE := 18.0
const TAB_FONT_SIZE := 10
const TAB_SIDE_MARGIN := 8.0
const REASON_COLOR := Color(1.0, 1.0, 1.0, 0.5)
# Sotto-scheda aperta quando è quella del prato (_selected_species).
const MEADOW_TAB := "__meadow__"

var _game_data: GameData
var _world: World
var _folk: Folk
# Sotto-scheda aperta, ritrovata dopo ogni ricostruzione: "" = Tutte, altrimenti la specie.
var _selected_species: String = ""


func refresh(game_data: GameData, world: World, folk: Folk) -> void:
	_game_data = game_data
	_world = world
	_folk = folk
	_rebuild()


func _rebuild() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	if _game_data == null:
		return
	var has_cultivated := CultivationService.has_any_cultivated(_world)
	var fields_ready := _has_seed_store() and _folk != null and _folk.completed_ideas.has(WarehousePanel.REQUIRED_IDEA_ID)
	var species_list := _known_species()
	var tabs := TabContainer.new()
	_compact_tabs(tabs)
	add_child(tabs)
	var all_box := _make_page(tabs, tr("agriculture_tab_all"))
	if has_cultivated:
		all_box.add_child(_build_cultivation_auto_row())
	else:
		_add_disabled_row(all_box, tr("task_assignment_setting_cultivation"), tr("agriculture_reason_no_plot"))
	if _meadow_count() > 0:
		all_box.add_child(_build_meadow_auto_row())
	else:
		_add_disabled_row(all_box, tr("agriculture_meadow_auto"), tr("agriculture_reason_no_meadow"))
	if has_cultivated:
		_add_crop_workers_row(all_box)
	all_box.add_child(HSeparator.new())
	if fields_ready:
		_add_field_care_rows(all_box)
	else:
		_add_disabled_row(all_box, tr("warehouse_rule_field_care"), _fields_reason())
	_add_haystack_slot_rows(all_box)
	_add_summary(all_box, species_list)
	var selected_index := 0
	for species in species_list:
		var page := _make_page(tabs, _species_name(species))
		_fill_species_page(page, species, fields_ready)
		if species == _selected_species:
			selected_index = tabs.get_tab_count() - 1
	var meadow_species := _meadow_species()
	var meadow_index := -1
	if meadow_species != "" and (_meadow_count() > 0
			or not CultivationRecordService.years(_game_data, meadow_species, CultivationRecordService.KIND_MEADOW).is_empty()):
		_fill_meadow_page(_make_page(tabs, tr("agriculture_tab_meadow")), meadow_species)
		meadow_index = tabs.get_tab_count() - 1
		if _selected_species == MEADOW_TAB:
			selected_index = meadow_index
	tabs.current_tab = selected_index
	for i in range(species_list.size()):
		tabs.set_tab_tooltip(i + 1, _species_name(species_list[i]))
		_set_species_tab_icon(tabs, i + 1, species_list[i])
	if meadow_index >= 0:
		tabs.set_tab_tooltip(meadow_index, tr("agriculture_tab_meadow"))
		var hay := DomesticPlantCalculator.get_rules(meadow_species).domestic_resource_name
		tabs.set_tab_title(meadow_index, tr("agriculture_tab_meadow").left(1))
		if hay != "":
			_set_resource_tab_icon(tabs, meadow_index, hay)
	# Ricostruita al cambio di sotto-scheda: i valori si rileggono da GameData.
	tabs.tab_changed.connect(func(index: int) -> void:
		if index == 0:
			_selected_species = ""
		elif index == meadow_index:
			_selected_species = MEADOW_TAB
		else:
			_selected_species = species_list[index - 1]
		_rebuild.call_deferred()
	)


# Sotto-scheda "Prato da fieno" (2026-12-08): solo resoconto. In corso: tutti i prati finiti in una riga, lotti per stadio
# (nomi e numeri dei prati nel tooltip); poi la tabella del fieno, anno scorso e quest'anno.
func _fill_meadow_page(page: VBoxContainer, species: String) -> void:
	var title := _make_label(tr("agriculture_tab_meadow"))
	title.add_theme_font_size_override("font_size", FONT_SIZE + 2)
	page.add_child(title)
	page.add_child(_section_label(tr("agriculture_in_progress")))
	var season := CultivationService.current_season(_game_data)
	var counts := [0, 0, 0, 0]
	var total := 0
	var names: Array[String] = []
	for building in _meadows():
		var lots := CultivationService.lots(building)
		total += lots.size()
		for lot in lots:
			counts[CultivationService.meadow_look(lot, season)] += 1
		var type_name := tr(building.rules.building_name) if building.rules != null else building.building_type_name
		names.append("%s #%d: %s" % [type_name, building.id, tr("building_meadow_lots").format({"total": lots.size()})])
	if names.is_empty():
		page.add_child(_reason_label(tr("agriculture_meadow_none")))
	else:
		var parts: Array[String] = [tr("agriculture_meadow_count").format({"count": names.size()}),
			tr("building_meadow_lots").format({"total": total})]
		for look in [CultivationService.MeadowLook.READY, CultivationService.MeadowLook.MOWN,
				CultivationService.MeadowLook.GROWING, CultivationService.MeadowLook.WINTER]:
			if int(counts[look]) > 0:
				parts.append(tr(BuildingInfoPanel.MEADOW_LOOK_KEYS[look]).format({"count": counts[look]}))
		var line := _reason_label(" · ".join(parts))
		(line.get_child(0) as Label).tooltip_text = TooltipText.wrap("\n".join(PackedStringArray(names)))
		(line.get_child(0) as Label).mouse_filter = Control.MOUSE_FILTER_PASS
		page.add_child(line)
	page.add_child(HSeparator.new())
	page.add_child(_section_label(tr("agriculture_section_hay")))
	var kind := CultivationRecordService.KIND_MEADOW
	if CultivationRecordService.years(_game_data, species, kind).is_empty():
		page.add_child(_reason_label(tr("agriculture_meadow_no_history")))
		return
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 0)
	var columns: Array[int] = [_game_data.year - 1, _game_data.year]
	grid.add_child(_make_label(""))
	grid.add_child(_cell(tr("agriculture_last_year"), true))
	grid.add_child(_cell(tr("agriculture_this_year"), true))
	for row in [["agriculture_row_hay_mown", "harvest"], ["agriculture_row_hay_lost", "lost"], ["agriculture_row_lots_mown", "lots"]]:
		grid.add_child(_table_row_name(tr(String(row[0]))))
		for year in columns:
			var year_counts := CultivationRecordService.get_counts(_game_data, species, year, kind)
			grid.add_child(_cell(_table_value(year_counts, String(row[1]), false), false))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_child(grid)
	page.add_child(margin)


# Specie del prato (la coltura perenne), "" se non ce n'è.
func _meadow_species() -> String:
	for species in DomesticPlantCalculator.list_species():
		if CultivationService.is_perennial(DomesticPlantCalculator.get_rules(species)):
			return species
	return ""


# Prati da foraggio finiti.
func _meadows() -> Array[Building]:
	var result: Array[Building] = []
	if _world == null:
		return result
	for building in _world.buildings:
		if building != null and not building.is_demolished and building.is_complete and CultivationService.is_cultivated(building) \
				and CultivationService.is_meadow(building):
			result.append(building)
	return result


func _meadow_count() -> int:
	return _meadows().size()


# Pagina della specie: nome, poi Scelte, Coltivato domestico (campi), Coltivato selvatico (orto).
func _fill_species_page(page: VBoxContainer, species: String, fields_ready: bool) -> void:
	var title := _make_label(_species_name(species))
	title.add_theme_font_size_override("font_size", FONT_SIZE + 2)
	page.add_child(title)
	page.add_child(_section_label(tr("agriculture_section_choices")))
	var reason := ""
	if not _game_data.domesticated_species.has(species):
		reason = tr("agriculture_reason_not_domesticated")
	elif not fields_ready:
		reason = _fields_reason()
	if reason == "":
		_add_seed_row(page, species, false)
	else:
		_add_disabled_row(page, tr("warehouse_rule_field_seeds"), reason)
	page.add_child(HSeparator.new())
	page.add_child(_section_label(tr("agriculture_section_seeds")))
	_add_seed_stock_rows(page, species)
	page.add_child(HSeparator.new())
	page.add_child(_section_label(tr("agriculture_section_domestic")))
	_add_crop_section(page, species, CultivationRecordService.KIND_FIELD)
	page.add_child(HSeparator.new())
	page.add_child(_section_label(tr("agriculture_section_wild")))
	_add_crop_section(page, species, CultivationRecordService.KIND_GARDEN)


# Parte "Coltivato" di un tipo di terreno: "In corso" (passo 2), una riga per terreno letta dai suoi lotti; nei campi la
# fertilità media; poi i resoconti del registro (passo 3): tabella anno scorso / quest'anno e resa media delle annate
# chiuse. Niente di tutto questo: "Nessuna semina ancora".
func _add_crop_section(page: VBoxContainer, species: String, kind: String) -> void:
	var rules := DomesticPlantCalculator.get_rules(species)
	var running := CultivationRecordService.in_progress(_world, species, kind)
	var recorded := CultivationRecordService.years(_game_data, species, kind)
	if running.is_empty() and recorded.is_empty():
		page.add_child(_reason_label(tr("agriculture_no_history")))
		return
	if not running.is_empty():
		page.add_child(_make_label(tr("agriculture_in_progress")))
		for group in _group_in_progress(running):
			var line := _reason_label(_in_progress_text(group, rules))
			(line.get_child(0) as Label).tooltip_text = TooltipText.wrap(", ".join(PackedStringArray(group["names"])))
			(line.get_child(0) as Label).mouse_filter = Control.MOUSE_FILTER_PASS
			page.add_child(line)
	if kind == CultivationRecordService.KIND_FIELD:
		var fertility := _average_fertility(species)
		if fertility >= 0.0:
			page.add_child(_reason_label(tr("agriculture_fertility").format({"percent": roundi(fertility * 100.0)})))
	if recorded.is_empty():
		return
	var open := CultivationRecordService.open_years(_world, _game_data, species, kind)
	page.add_child(_build_year_table(species, kind, open))
	var average := CultivationRecordService.average_yield(_game_data, species, kind, open)
	if average >= 0.0:
		page.add_child(_reason_label(tr("agriculture_average_yield").format({"yield": _format_yield(average)})))


# Tabella dell'annata scorsa e di quella in corso (annata = anno della semina). "—" dove non c'è niente; la resa solo per
# un'annata chiusa (nessun lotto ancora in campo). Punti di addomesticazione tolti (2026-12-09, richiesta
# utente): la loro riga, la più lunga, rendeva la tabella più larga del pannello e tagliava a destra tutta la pagina.
func _build_year_table(species: String, kind: String, open: Dictionary) -> Control:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 0)
	var this_year := _game_data.year
	var columns: Array[int] = [this_year - 1, this_year]
	grid.add_child(_make_label(""))
	grid.add_child(_cell(tr("agriculture_last_year"), true))
	grid.add_child(_cell(tr("agriculture_this_year"), true))
	var rows: Array = [["agriculture_row_sown", "sown"], ["agriculture_row_sprouts", "sprouts"], ["agriculture_row_mature", "mature"],
		["agriculture_row_reaped", "reaped"], ["agriculture_row_harvest", "harvest"], ["agriculture_row_yield", ""]]
	for row in rows:
		grid.add_child(_table_row_name(tr(String(row[0]))))
		for year in columns:
			var counts := CultivationRecordService.get_counts(_game_data, species, year, kind)
			grid.add_child(_cell(_table_value(counts, String(row[1]), open.has(year)), false))
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_child(grid)
	return margin


func _table_value(counts: Dictionary, count_name: String, is_open: bool) -> String:
	if counts.is_empty():
		return "—"
	match count_name:
		"":
			var value := CultivationRecordService.yield_of(counts)
			return "—" if is_open or value < 0.0 else _format_yield(value)
		"reaped":
			if not counts.has("reaped"):
				return "—"
			return "%s / %s" % [NumberFormatter.format_int(int(counts.get("reaped", 0))), NumberFormatter.format_int(int(counts.get("rotten", 0)))]
	if not counts.has(count_name):
		return "—"
	return NumberFormatter.format_int(int(counts[count_name]))


# Nome della riga di una tabella (2026-12-08, richiesta utente): senza a capo e largo quanto il testo. A capo, nella
# GridContainer la colonna si stringeva a zero e il nome usciva una lettera per riga.
func _table_row_name(text: String) -> Label:
	var label := _make_label(text)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _cell(text: String, header: bool) -> Label:
	var label := _make_label(text)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if header:
		label.add_theme_color_override("font_color", REASON_COLOR)
	return label


# Resa con una cifra decimale e la virgola ("0,5").
func _format_yield(value: float) -> String:
	return ("%.1f" % value).replace(".", ",")


# Fertilità media dei campi finiti che coltivano `species` (0-1), -1 se nessuno.
func _average_fertility(species: String) -> float:
	if _world == null:
		return -1.0
	var total := 0.0
	var count := 0
	for building in _world.buildings:
		if building == null or building.is_demolished or not building.is_complete or building.crop_species != species \
				or CultivationRecordService.kind_of(building) != CultivationRecordService.KIND_FIELD:
			continue
		total += FieldFertilityService.fertility(building)
		count += 1
	return total / float(count) if count > 0 else -1.0


# Riga Semi (passo 3): per ogni seme che i terreni di `species` usano (selvatico nell'orto, domestico nei campi; senza
# terreni il seme della specie), once nei magazzini (scorte del villaggio) e nei capanni dei campi, once che servono per
# seminare tutti i lotti e stagione della semina.
func _add_seed_stock_rows(page: VBoxContainer, species: String) -> void:
	var rules := DomesticPlantCalculator.get_rules(species)
	if rules == null or _world == null:
		return
	var needs: Dictionary = {}
	for building in _world.buildings:
		if building == null or building.is_demolished or not building.is_complete or building.crop_species != species \
				or not CultivationService.is_cultivated(building):
			continue
		var seed_name := CultivationService.seed_resource(building)
		if seed_name != "":
			needs[seed_name] = int(needs.get(seed_name, 0)) + CultivationService.lots(building).size() * CultivationService.units_per_lot(building)
	if needs.is_empty():
		needs[_seed_resource(species)] = 0
	var stock := VillageStockService.get_village_stock(_world)
	for seed_name in needs.keys():
		var in_sheds := 0
		for building in _world.buildings:
			if building != null and not building.is_demolished and building.is_complete and FieldSeedStoreService.is_seed_store(building) \
					and building.stored_resources.has(seed_name):
				in_sheds += int((building.stored_resources[seed_name] as Dictionary).get("quantity", 0))
		var need := int(needs[seed_name])
		var text := tr("agriculture_seeds_line").format({
			"seed": IconRegistry.get_resource_display_name(String(seed_name)),
			"stock": NumberFormatter.format_int(int(stock.get(seed_name, 0))),
		})
		# Capanni dei campi (2026-12-08): tengono solo il seme domestico, quindi la parte compare solo per quello.
		if String(seed_name) == rules.domestic_resource_name and _has_seed_store():
			text += ", " + tr("agriculture_seeds_sheds").format({"sheds": NumberFormatter.format_int(in_sheds)})
		if need > 0:
			text += " · " + tr("agriculture_seeds_need").format({"need": NumberFormatter.format_int(need),
				"season": _season_name(rules.sowing_season)})
		page.add_child(_reason_label(text))


# Riassunto in "Tutte" (passo 3): una riga per specie con l'ultima annata chiusa, campi e orto separati; le specie senza
# storico non compaiono.
func _add_summary(box: VBoxContainer, species_list: Array[String]) -> void:
	var lines: Array[String] = []
	for species in species_list:
		for kind in [CultivationRecordService.KIND_FIELD, CultivationRecordService.KIND_GARDEN]:
			var open := CultivationRecordService.open_years(_world, _game_data, species, kind)
			var year := CultivationRecordService.last_closed_year(_game_data, species, kind, open)
			if year < 0:
				continue
			var counts := CultivationRecordService.get_counts(_game_data, species, year, kind)
			lines.append(tr("agriculture_summary_line").format({
				"species": _sown_name(species, kind == CultivationRecordService.KIND_FIELD),
				"sown": NumberFormatter.format_int(int(counts.get("sown", 0))),
				"harvest": NumberFormatter.format_int(int(counts.get("harvest", 0))),
				"yield": _format_yield(CultivationRecordService.yield_of(counts)),
			}))
	# Fieno (2026-12-09, richiesta utente): l'ultimo anno chiuso dei prati (quello in corso escluso), falciato e perso.
	var meadow_species := _meadow_species()
	if meadow_species != "":
		var hay_year := -1
		for year in CultivationRecordService.years(_game_data, meadow_species, CultivationRecordService.KIND_MEADOW):
			if year < _game_data.year:
				hay_year = maxi(hay_year, year)
		if hay_year >= 0:
			var hay := CultivationRecordService.get_counts(_game_data, meadow_species, hay_year,
				CultivationRecordService.KIND_MEADOW)
			lines.append(tr("agriculture_summary_hay_line").format({
				"mown": NumberFormatter.format_int(int(hay.get("harvest", 0))),
				"lost": NumberFormatter.format_int(int(hay.get("lost", 0))),
			}))
	if lines.is_empty():
		return
	box.add_child(HSeparator.new())
	box.add_child(_section_label(tr("agriculture_summary_title")))
	for line in lines:
		box.add_child(_reason_label(line))


# "In corso" riassunto per fase (2026-12-08, richiesta utente): i terreni dello stesso tipo nella stessa fase (la semina in
# corso conta come fase a sé) diventano una riga con le once e le piante sommate; i loro nomi e numeri vanno nel tooltip.
func _group_in_progress(running: Array[Dictionary]) -> Array[Dictionary]:
	var groups: Dictionary = {}
	var order: Array[String] = []
	for entry in running:
		var building: Building = entry["building"]
		var type_name := tr(building.rules.building_name) if building.rules != null else building.building_type_name
		var phase := int(entry["phase"])
		if phase == CultivationService.Phase.EMPTY and int(entry["seeds"]) > 0:
			phase = -1
		var key := "%s|%d" % [type_name, phase]
		if not groups.has(key):
			groups[key] = {"type_name": type_name, "phase": phase, "count": 0, "names": [] as Array[String],
				"seeds": 0, "sown": 0, "sprouts": 0, "mature": 0}
			order.append(key)
		var group: Dictionary = groups[key]
		group["count"] = int(group["count"]) + 1
		(group["names"] as Array[String]).append("%s #%d" % [type_name, building.id])
		for count_name in ["seeds", "sown", "sprouts", "mature"]:
			group[count_name] = int(group[count_name]) + int(entry[count_name])
	var result: Array[Dictionary] = []
	for key in order:
		result.append(groups[key])
	return result


# "<tipo di terreno> ×N: <stato>" con gli stessi testi del pannello del terreno.
func _in_progress_text(entry: Dictionary, rules: DomesticPlantRules) -> String:
	var count := int(entry["count"])
	var plot_name := String(entry["type_name"]) + (" ×%d" % count if count > 1 else "")
	var state := tr("crop_phase_empty")
	match int(entry["phase"]):
		CultivationService.Phase.SOWN:
			state = tr("building_crop_sown_line").format({"sown": int(entry["sown"]),
				"season": _season_name((rules.sowing_season + 1) % 4)})
		CultivationService.Phase.SPROUTED:
			state = tr("building_crop_sprouted_line").format({"sown": int(entry["sown"]), "sprouts": int(entry["sprouts"])})
		CultivationService.Phase.READY:
			state = tr("building_crop_ready_line").format({"mature": int(entry["mature"]),
				"season": _season_name(rules.harvest_season)})
		-1:
			state = tr("agriculture_sowing_seeds").format({"seeds": int(entry["seeds"])})
	return "%s: %s" % [plot_name, state]


func _season_name(season: int) -> String:
	return tr(BuildingInfoPanel.STAR_VIGIL_SEASON_KEYS[posmod(season, 4)]).to_lower()


# Specie con semi da seminare (TrialGardenService.can_sow: il prato, perenne e senza semina, resta fuori), selvatiche
# comprese, in ordine del nome mostrato.
func _known_species() -> Array[String]:
	var result: Array[String] = []
	for species in DomesticPlantCalculator.list_species():
		var rules := DomesticPlantCalculator.get_rules(species)
		if rules == null or not TrialGardenService.can_sow(rules):
			continue
		result.append(species)
	result.sort_custom(func(a: String, b: String) -> bool: return _species_name(a).naturalnocasecmp_to(_species_name(b)) < 0)
	return result


# Motivo per cui le regole dei campi sono spente: prima il campo, poi la Gestione scorte (che porta i semi nei capanni).
func _fields_reason() -> String:
	if not _has_seed_store():
		return tr("agriculture_reason_no_field")
	return tr("agriculture_reason_no_warehouse")


# Stessa condizione di prima per le regole dei campi nella Gestione scorte (WarehousePanel.available_rules_for).
func _has_seed_store() -> bool:
	if _world == null:
		return false
	for building in _world.buildings:
		if building != null and not building.is_demolished and building.is_complete and FieldSeedStoreService.is_seed_store(building):
			return true
	return false


# Nome della specie: il domestico da addomesticata, il selvatico prima.
func _species_name(species: String) -> String:
	var rules := DomesticPlantCalculator.get_rules(species)
	if rules == null:
		return species
	var key := rules.display_name if _game_data != null and _game_data.domesticated_species.has(species) else rules.wild_display_name
	if key == "":
		key = rules.display_name
	return tr(key) if key != "" else species


# Nome di ciò che si semina (2026-12-08, richiesta utente): nei campi il domestico, nell'orto il selvatico (lì si semina
# il seme selvatico, come CultivationService.species_display_name), qualunque sia lo stato della specie.
func _sown_name(species: String, is_field: bool) -> String:
	var rules := DomesticPlantCalculator.get_rules(species)
	if rules == null:
		return species
	var key := rules.display_name if is_field or rules.wild_display_name == "" else rules.wild_display_name
	return tr(key) if key != "" else species


# Linguetta della specie (2026-12-08, richiesta utente): l'icona del suo seme, selvatico finché non è addomesticata, il
# nome nel tooltip. Le icone disegnate diventano immagini con BakedIcon (la prima volta pronte dopo un fotogramma: intanto
# l'iniziale); senza icona, l'emoji del seme o l'iniziale.
func _set_species_tab_icon(tabs: TabContainer, index: int, species: String) -> void:
	tabs.set_tab_title(index, _species_name(species).left(1))
	var seed := _seed_resource(species)
	if seed == "":
		return
	_set_resource_tab_icon(tabs, index, seed)


# Icona della risorsa `seed` sulla linguetta (anche il fieno per il prato), come sopra.
func _set_resource_tab_icon(tabs: TabContainer, index: int, seed: String) -> void:
	var texture := IconRegistry.get_icon_texture(seed)
	if texture == null and IconRegistry.has_drawn_resource_icon(seed):
		var baked := BakedIcon.create("resource:" + seed, TAB_ICON_SIDE, IconRegistry.get_resource_icon_node.bind(seed))
		texture = baked.texture
		if texture == null:
			_apply_baked_tab_icon(tabs, index, baked)
			return
		baked.free()
	if texture != null:
		_apply_tab_icon(tabs, index, texture)
	elif IconRegistry.get_resource_icon(seed) != "":
		tabs.set_tab_title(index, IconRegistry.get_resource_icon(seed))


func _apply_baked_tab_icon(tabs: TabContainer, index: int, baked: BakedIcon) -> void:
	for _i in range(2):
		await RenderingServer.frame_post_draw
	if is_instance_valid(baked):
		if baked.texture != null and is_instance_valid(tabs) and index < tabs.get_tab_count():
			_apply_tab_icon(tabs, index, baked.texture)
		baked.free()


func _apply_tab_icon(tabs: TabContainer, index: int, texture: Texture2D) -> void:
	tabs.set_tab_title(index, "")
	tabs.set_tab_icon(index, texture)
	tabs.get_tab_bar().set_tab_icon_max_width(index, int(TAB_ICON_SIDE))


func _seed_resource(species: String) -> String:
	var rules := DomesticPlantCalculator.get_rules(species)
	if rules == null:
		return ""
	if _game_data != null and _game_data.domesticated_species.has(species) and rules.domestic_resource_name != "":
		return rules.domestic_resource_name
	return rules.harvest_resource_name


# Scelta non ancora disponibile: il nome e, sotto, il motivo in grigio.
func _add_disabled_row(box: VBoxContainer, text: String, reason: String) -> void:
	box.add_child(_make_label(text))
	box.add_child(_reason_label(reason))


func _section_label(text: String) -> Label:
	var label := _make_label(text)
	label.add_theme_color_override("font_color", Color(0.85, 0.8, 0.55))
	return label


func _reason_label(text: String) -> Control:
	var label := _make_label(text)
	label.add_theme_color_override("font_color", REASON_COLOR)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_child(label)
	return margin


# Linguette strette (2026-12-08, richiesta utente): tutte le colture in vista, senza le frecce di scorrimento. Testo più
# piccolo (lo usa solo "Tutte": le altre sono icone) e margini laterali ridotti.
func _compact_tabs(tabs: TabContainer) -> void:
	tabs.add_theme_font_size_override("font_size", TAB_FONT_SIZE)
	tabs.add_theme_constant_override("side_margin", 0)
	for style_name in ["tab_selected", "tab_unselected", "tab_hovered", "tab_disabled", "tab_focus"]:
		var style := tabs.get_theme_stylebox(style_name)
		if style == null:
			continue
		style = style.duplicate()
		style.content_margin_left = TAB_SIDE_MARGIN
		style.content_margin_right = TAB_SIDE_MARGIN
		tabs.add_theme_stylebox_override(style_name, style)


func _make_page(tabs: TabContainer, title: String) -> VBoxContainer:
	var page := VBoxContainer.new()
	page.name = title.validate_node_name()
	page.add_theme_constant_override("separation", 4)
	tabs.add_child(page)
	tabs.set_tab_title(tabs.get_tab_count() - 1, title)
	return page


# "Mietitura automatica dei prati" (2026-12-08): come la casella dei terreni, ma per i Prati da foraggio.
func _build_meadow_auto_row() -> Control:
	var check := CheckBox.new()
	check.text = tr("agriculture_meadow_auto")
	check.tooltip_text = TooltipText.wrap(tr("agriculture_meadow_auto_tooltip"))
	check.focus_mode = Control.FOCUS_NONE
	check.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	check.add_theme_font_size_override("font_size", FONT_SIZE)
	check.button_pressed = _game_data.stock_meadow_auto
	var game_data := _game_data
	check.toggled.connect(func(pressed: bool) -> void:
		if game_data.stock_meadow_auto == pressed:
			return
		game_data.stock_meadow_auto = pressed
		cultivation_auto_changed.emit(pressed)
	)
	return check


func _build_cultivation_auto_row() -> Control:
	var check := CheckBox.new()
	check.text = tr("task_assignment_setting_cultivation")
	check.tooltip_text = TooltipText.wrap(tr("task_assignment_setting_cultivation_tooltip"))
	check.focus_mode = Control.FOCUS_NONE
	check.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	check.add_theme_font_size_override("font_size", FONT_SIZE)
	check.button_pressed = _game_data.stock_cultivation_auto
	var game_data := _game_data
	check.toggled.connect(func(pressed: bool) -> void:
		if game_data.stock_cultivation_auto == pressed:
			return
		game_data.stock_cultivation_auto = pressed
		cultivation_auto_changed.emit(pressed)
	)
	return check


# Al lavoro insieme in un terreno (2026-12-08, CropWorkerLimitService): regola generale, ogni terreno può avere il suo.
func _add_crop_workers_row(box: VBoxContainer) -> void:
	var game_data := _game_data
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.tooltip_text = TooltipText.wrap(tr("agriculture_crop_workers_tooltip"))
	row.add_child(_row_label(tr("agriculture_crop_workers"), row.tooltip_text))
	row.add_child(WarehousePanel.build_level_field(game_data.stock_crop_workers, func(value: int) -> void:
		game_data.stock_crop_workers = value
	, "agriculture_crop_workers_tooltip", 1, CropWorkerLimitService.MIN_LIMIT, true, WarehousePanel.LEVEL_NONE_TEXT,
		CropWorkerLimitService.MAX_LIMIT))
	box.add_child(row)


# Posti dei pagliai (2026-12-09, richiesta utente — HaystackSlotService): le quattro tendine della regola generale, spente
# col motivo finché non c'è un pagliaio finito.
func _add_haystack_slot_rows(box: VBoxContainer) -> void:
	box.add_child(HSeparator.new())
	var has_haystack := false
	if _world != null:
		for building in _world.buildings:
			if building != null and not building.is_demolished and building.is_complete and HaystackSlotService.applies(building):
				has_haystack = true
				break
	if not has_haystack:
		_add_disabled_row(box, tr("agriculture_haystack_slots"), tr("agriculture_reason_no_haystack"))
		return
	box.add_child(_row_label(tr("agriculture_haystack_slots"), TooltipText.wrap(tr("haystack_slots_rule_tooltip"))))
	var game_data := _game_data
	var slots := HaystackSlotPicker.build(game_data, func(index: int, choice: String) -> void:
		HaystackSlotService.set_general(game_data, index, choice)
		_rebuild.call_deferred()
	)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_child(slots)
	box.add_child(margin)


# Cura dei campi: rimedio a tendina e, sotto, la soglia di fertilità (a passi di 5) — come prima nella Gestione scorte.
func _add_field_care_rows(box: VBoxContainer) -> void:
	var game_data := _game_data
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.tooltip_text = TooltipText.wrap(tr("field_care_tooltip"))
	var label := _row_label(tr("warehouse_rule_field_care"), row.tooltip_text)
	row.add_child(label)
	var picker := OptionButton.new()
	picker.focus_mode = Control.FOCUS_NONE
	picker.add_theme_font_size_override("font_size", FONT_SIZE)
	picker.tooltip_text = row.tooltip_text
	for remedy in FieldFertilityService.SELECTABLE_REMEDIES:
		picker.add_item(tr(FieldFertilityService.remedy_key(remedy)), remedy)
	picker.select(maxi(picker.get_item_index(game_data.stock_field_care_remedy), 0))
	picker.item_selected.connect(func(index: int) -> void:
		game_data.stock_field_care_remedy = picker.get_item_id(index)
		FieldFertilityService.reevaluate_all(game_data, _world)
	)
	row.add_child(picker)
	box.add_child(row)
	var threshold_row := HBoxContainer.new()
	threshold_row.add_theme_constant_override("separation", 6)
	threshold_row.tooltip_text = TooltipText.wrap(tr("field_care_threshold_tooltip"))
	threshold_row.add_child(_row_label(tr("warehouse_rule_field_care_threshold"), threshold_row.tooltip_text))
	threshold_row.add_child(WarehousePanel.build_level_field(game_data.stock_field_care_threshold, func(threshold: int) -> void:
		game_data.stock_field_care_threshold = threshold
		FieldFertilityService.reevaluate_all(game_data, _world)
	, "field_care_threshold_tooltip", 5, 0, true, WarehousePanel.LEVEL_NONE_TEXT, 100))
	box.add_child(threshold_row)


# Once del seme domestico di `species` da tenere nel capanno di ogni campo (regola generale "Semi nei campi"), a passi di 10
# fino ai vasi del capanno — come prima nel popup della Gestione scorte. `with_icon`: icona e nome (riga di "Tutte").
func _add_seed_row(box: VBoxContainer, species: String, with_icon: bool) -> void:
	var rules := DomesticPlantCalculator.get_rules(species)
	if rules == null:
		return
	var seed_name := rules.domestic_resource_name
	var game_data := _game_data
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.tooltip_text = TooltipText.wrap(tr("warehouse_rule_field_seeds_tooltip"))
	if with_icon:
		var icon_box := Control.new()
		icon_box.custom_minimum_size = Vector2(ICON_SIDE, ICON_SIDE)
		icon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var icon_node := IconRegistry.get_resource_icon_node(seed_name)
		if icon_node != null:
			icon_node.set_anchors_preset(Control.PRESET_FULL_RECT)
			icon_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon_box.add_child(icon_node)
		row.add_child(icon_box)
	var text := IconRegistry.get_resource_display_name(seed_name) if with_icon else tr("warehouse_rule_field_seeds")
	row.add_child(_row_label(text, row.tooltip_text))
	var max_level := maxi(FieldSeedStoreService.max_type_capacity(), 1)
	row.add_child(WarehousePanel.build_level_field(mini(FieldSeedStoreService.general_level(game_data, seed_name), max_level),
		func(level: int) -> void: FieldSeedStockService.set_level(game_data, seed_name, level)
	, "warehouse_rule_field_seeds_tooltip", 10, 0, true, WarehousePanel.LEVEL_NONE_TEXT, max_level))
	box.add_child(row)


func _row_label(text: String, tooltip: String) -> Label:
	var label := _make_label(text)
	label.tooltip_text = tooltip
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func _make_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	return label
