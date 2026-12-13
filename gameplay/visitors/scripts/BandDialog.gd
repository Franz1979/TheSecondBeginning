class_name BandDialog
extends Window

# Finestra della banda (2026-12-02, richiesta utente — filone militare: banda cliccabile): si apre col clic su un membro
# visibile della banda (GameScene._try_open_band_dialog): titolo, le righe sulla banda a parole (2026-12-03: armamento,
# forza e fame, BandVisitService.describe), le scelte future già al loro posto ma spente (non ancora applicabili, tooltip
# che lo dice) e Chiudi. Le scelte verranno coi passi successivi: Porta doni, Mostrati in forze, Ignorali.
# Disegni (2026-12-03, richiesta utente): accanto alla forza un quadrante Villaggio/Banda con la spada (StrengthDial,
# tre posizioni fisse, nessun numero), accanto alla fame una ciotola piena/a metà/vuota (HungerBowl), accanto all'atteggiamento un volto (AttitudeFace), sopra l'indole a parole. L'altezza segue il contenuto (_fit_height).
# Quadranti (2026-12-03, richiesta utente): "Argomento: valore" in riquadri, due per riga (_fill_content, _cell).
#
# Stesso formato delle altre finestre di gioco (MarketDialog, EventDecisionDialog): costruita via codice, X nativa
# nascosta, bloccante (GameScene collega visibility_changed a _on_blocking_dialog_visibility_changed).

const DIALOG_WIDTH: int = 540
const DIALOG_MIN_HEIGHT: int = 200
const CONTENT_MARGIN: int = 12
const DIAL_SIZE := Vector2(130, 64)
const ICON_SIZE := Vector2(30, 24)
const ROW_SEPARATION: int = 8
# Larghezza delle righe di testo (2026-12-03, prova dell'utente: senza, all'apertura una riga a capo larga pochi pixel
# risultava altissima e la finestra usciva dallo schermo): tutta la riga, o quella accanto a un disegno.
const TEXT_WIDTH: float = DIALOG_WIDTH - 2 * CONTENT_MARGIN
# Quadranti (2026-12-03): due riquadri per riga, bordo sottile, sfondo appena più chiaro.
const CELL_SEPARATION: int = 8
const CELL_PADDING: float = 8.0
const CELL_WIDTH: float = (TEXT_WIDTH - CELL_SEPARATION) / 2.0
const CELL_BG_COLOR := Color(1, 1, 1, 0.04)
# Avviso in testa durante la razzia: lo stesso arancio del bordo degli avvisi di pericolo.
const ALARM_COLOR := Color(1.0, 0.55, 0.3)
const CELL_BORDER_COLOR := Color(1, 1, 1, 0.18)
# Altezza massima rispetto alla finestra di gioco.
const MAX_HEIGHT_RATIO: float = 0.9
# Scelte in sosta (2026-12-04, richiesta utente), ognuna col suggerimento "<chiave>_tooltip". Solo
# con Difesa del villaggio: al primo incontro la finestra ha il testo band_first_encounter ed Esci, nessun pulsante spento.
# Parlaci (2026-12-06, richiesta utente — Parlaci passo 1): Parlaci (manda il più socievole, talk_requested), Mostrati
# in forze (spento: serve il Capo villaggio, poi verrà) e Ignorali, tutti subito (Avvicinati tolto). Dopo che ci hanno parlato la finestra
# si apre sulla richiesta (info "demand"): Diamo (spento, passo 2), Offriamo di meno (spento: serve il Capo villaggio),
# Rifiutiamo (refuse_requested) e Chiudi. I pulsanti si rifanno a ogni vista (_set_buttons).
const BUTTON_HEIGHT: int = 32
# Contenuto che scorre (2026-12-12, prova dell'utente: con una richiesta lunga la finestra superava lo schermo e Chiudi
# restava fuori): righe e quadranti in uno ScrollContainer, pulsanti sempre sotto e visibili. Quando scorre la finestra si
# allarga della barra di scorrimento, così le righe non si tagliano.
const SCROLLBAR_WIDTH: int = 14

signal talk_requested(party_id: int)
signal refuse_requested(party_id: int)
signal accept_requested(party_id: int)
# Contrattiamo (2026-12-12, passo C2): GameScene apre BandOfferDialog.
signal bargain_requested(party_id: int)
# Mostrati in forze (2026-12-12, passo 1): GameScene chiama a raccolta (BandShowForceService.call_to_arms).
signal show_force_requested(party_id: int)

var _party_id: int = -1
var _info: Dictionary = {}
var _buttons: VBoxContainer
var _close_button: Button
var _close_separator: HSeparator
var _margin: MarginContainer
var _content: VBoxContainer
var _scroll: ScrollContainer


func _init() -> void:
	visible = false
	exclusive = true
	transient = true
	unresizable = true
	size = Vector2i(DIALOG_WIDTH, DIALOG_MIN_HEIGHT)


func _ready() -> void:
	var transparent := ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RGBA8))
	add_theme_icon_override("close", transparent)
	add_theme_icon_override("close_pressed", transparent)

	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		_margin.add_theme_constant_override(side, CONTENT_MARGIN)
	add_child(_margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", CONTENT_MARGIN)
	_margin.add_child(box)

	# Righe sulla banda, rifatte a ogni apertura (open_band).
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 6)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_scroll)
	_scroll.add_child(_content)

	# Scelte della vista corrente (_set_buttons).
	_buttons = VBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 6)
	box.add_child(_buttons)

	_close_separator = HSeparator.new()
	box.add_child(_close_separator)
	_close_button = Button.new()
	_close_button.custom_minimum_size = Vector2(0, BUTTON_HEIGHT)
	_close_button.pressed.connect(hide)
	box.add_child(_close_button)


# `info`: BandVisitService.describe.
func open_band(party_id: int, info: Dictionary = {}) -> void:
	_party_id = party_id
	_info = info
	# Nome della banda (2026-12-13): quando lo conosciamo, al posto di "Banda di stranieri".
	var name_text := String(info.get("name_text", ""))
	title = name_text if name_text != "" else tr("band_dialog_title")
	_fill_content(info)
	# Scelte solo in sosta e solo con Difesa del villaggio (2026-12-04): in sosta Ignorali fa da Chiudi; al primo incontro,
	# in razzia e mentre se ne vanno c'è Chiudi (Esci al primo incontro). Dopo che ci hanno parlato: la richiesta.
	var staying := String(info.get("view", "staying")) == "staying"
	var with_options := staying and bool(info.get("has_defense", false))
	if with_options and bool(info.get("talked", false)):
		_show_demand_buttons()
	# Qualcuno sta andando a parlare (2026-12-06, richiesta utente): niente scelte, solo Chiudi (la riga è nel testo).
	elif with_options and bool(info.get("talking", false)):
		_set_buttons([{"key": "market_close", "tooltip": tr("band_talk_going_close_tooltip"), "action": hide}])
	elif with_options:
		_show_main_buttons()
	else:
		_set_buttons([])
	_close_separator.visible = not with_options
	_close_button.visible = not with_options
	_close_button.text = tr("band_dialog_exit" if staying else "market_close")
	popup_centered(Vector2i(DIALOG_WIDTH, DIALOG_MIN_HEIGHT))
	_fit_height.call_deferred()


# Scelte in sosta (2026-12-06, richiesta utente: niente più Avvicinati in mezzo): Parlaci (spento se qualcuno ci sta già
# andando), Mostrati in forze (spento: Capo villaggio, poi verrà) e Ignorali (2026-12-03 — doppione di Chiudi: in sosta
# chiude la finestra).
func _show_main_buttons() -> void:
	var going := bool(_info.get("talking", false))
	# Dopo Mostrati in forze (2026-12-12) non si tratta più: o fuggono o attaccano.
	var shown := bool(_info.get("show_force_called", false))
	# Banda che non tratta (2026-12-13): Parlaci spento col perché.
	var no_talk := bool(_info.get("refuses_talk", false))
	var talk_tooltip := tr("band_option_talk_tooltip")
	if going:
		talk_tooltip = tr("band_option_talk_going")
	elif no_talk:
		talk_tooltip += "\n\n" + tr("band_option_talk_no_talk")
	elif shown:
		talk_tooltip += "\n\n" + tr("band_talk_after_show")
	_set_buttons([
		{"key": "band_option_talk", "disabled": going or shown or no_talk,
			"tooltip": talk_tooltip,
			"action": func() -> void: talk_requested.emit(_party_id)},
		# Mostrati in forze (2026-12-12, passo 1): al posto di Parlaci; spento col perché (idea, capo, già fatto, nessuno).
		{"key": "band_option_show_force", "disabled": going or String(_info.get("show_force_rejection", "")) != "",
			"tooltip": _show_force_tooltip(going),
			"action": func() -> void: show_force_requested.emit(_party_id)},
		{"key": "band_option_ignore", "action": hide},
	])


# Dopo la chiacchierata: Accettiamo (2026-12-06, passo 2: acceso se c'è tutto), Contrattiamo (Capo villaggio), Rifiutiamo
# (una volta), Prendi tempo. Dopo Accettiamo solo Chiudi.
func _show_demand_buttons() -> void:
	var refused := bool(_info.get("refused", false))
	# Accettato (2026-12-06): niente più scelte, solo chiudere; il tempo per consegnare è nel testo sopra.
	if bool(_info.get("accepted", false)):
		_set_buttons([{"key": "market_close", "tooltip": tr("band_demand_close_accepted_tooltip"), "action": hide}])
		return
	# Accettiamo: acceso se nei magazzini c'è tutto; se no, il suggerimento dice cosa manca.
	var missing_text := String(_info.get("missing_text", ""))
	_set_buttons([
		{"key": "band_demand_give", "disabled": missing_text != "",
			"tooltip": tr("band_demand_give_tooltip") if missing_text == ""
				else tr("band_demand_give_missing").format({"missing": missing_text}),
			"action": func() -> void: accept_requested.emit(_party_id)},
		# Contrattiamo (2026-12-12, passi C1-C2): serve che a parlare sia stato il capo; una sola offerta per banda.
		{"key": "band_demand_offer_less", "disabled": not bool(_info.get("can_bargain", false)),
			"tooltip": _bargain_tooltip(),
			"action": func() -> void: bargain_requested.emit(_party_id)},
		{"key": "band_demand_refuse", "disabled": refused,
			"tooltip": tr("band_demand_refused_tooltip") if refused else tr("band_demand_refuse_tooltip"),
			"action": func() -> void: refuse_requested.emit(_party_id)},
		# Prendi tempo (2026-12-06, richiesta utente — era Chiudi): chiude, la richiesta resta; tra parentesi i giorni che
		# restano prima che attacchino.
		{"key": "band_demand_take_time", "text": tr("band_demand_take_time").format({"days": "%.1f" % float(_info.get("days_left", 0.0))}),
			"action": hide},
	])


func _show_force_tooltip(going: bool) -> String:
	var text := tr("band_option_show_force_tooltip")
	var reason := String(_info.get("show_force_rejection", ""))
	if going:
		reason = "band_option_talk_going"
	return text if reason == "" else text + "\n\n" + tr(reason)


# Suggerimento di Contrattiamo: cosa fa, poi perché è spento (manca l'idea, ha parlato un altro, già contrattato).
func _bargain_tooltip() -> String:
	var text := tr("band_demand_offer_less_tooltip")
	if not bool(_info.get("has_chief", false)):
		return text + "\n\n" + tr("band_option_needs_chief")
	if bool(_info.get("bargained", false)):
		return text + "\n\n" + tr("band_demand_offer_less_done")
	if not bool(_info.get("chief_talked", false)):
		return text + "\n\n" + tr("band_demand_offer_less_no_chief")
	return text


# Suggerimento di una scelta che chiede il Capo villaggio: cosa farà, poi l'idea che manca (o "in arrivo" se c'è già).
func _chief_tooltip(key: String) -> String:
	return tr(key) + "\n\n" + tr("band_option_soon" if bool(_info.get("has_chief", false)) else "band_option_needs_chief")


# Rifà i pulsanti delle scelte: ognuno {"key", "disabled", "tooltip" (default "<key>_tooltip"), "action"}.
func _set_buttons(specs: Array) -> void:
	for child in _buttons.get_children():
		_buttons.remove_child(child)
		child.queue_free()
	for spec in specs:
		var button := Button.new()
		button.custom_minimum_size = Vector2(0, BUTTON_HEIGHT)
		var key := String(spec["key"])
		button.text = String(spec.get("text", tr(key)))
		button.disabled = bool(spec.get("disabled", false))
		button.tooltip_text = TooltipText.wrap(String(spec.get("tooltip", tr(key + "_tooltip"))))
		var action: Variant = spec.get("action", null)
		if action is Callable:
			button.pressed.connect(action)
		_buttons.add_child(button)
	_buttons.visible = not specs.is_empty()


func _fill_content(info: Dictionary) -> void:
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	# Tre momenti (2026-12-03, richiesta utente): in sosta lo stato e le scelte; in razzia in alto l'avviso e sotto lo
	# stato; mentre se ne vanno il resoconto al posto dello stato (_fill_report).
	var view := String(info.get("view", "staying"))
	if view == "leaving":
		_fill_report(info.get("report", {}))
		return
	# Primo incontro (2026-12-04): non sappiamo chi siano né come avvicinarli.
	if view == "staying" and not bool(info.get("has_defense", false)):
		_content.add_child(_line(tr("band_first_encounter")))
	# Ritorno (2026-12-13, BandReturnService): li conosciamo, in testa, in rosso.
	if view == "staying" and int(info.get("rewarded", 0)) > 0:
		var known_line := _line(tr("band_known_line").format({"count": int(info.get("rewarded", 0))}))
		known_line.add_theme_color_override("font_color", ALARM_COLOR)
		_content.add_child(known_line)
	# Chi sta andando a parlare (2026-12-06, richiesta utente), in testa.
	if view == "staying" and bool(info.get("talking", false)) and not bool(info.get("talked", false)):
		_content.add_child(_line(tr("band_talk_going_line").format({"name": String(info.get("talker_name", ""))})))
		var dashes := DashedLine.new()
		dashes.custom_minimum_size = Vector2(0, 8)
		_content.add_child(dashes)
	# Richiesta della banda dopo Parlaci (2026-12-06): in testa, sopra lo stato.
	if view == "staying" and bool(info.get("talked", false)):
		_fill_demand(info.get("demand", {}), bool(info.get("refused", false)), info.get("stock", {}),
			info.get("delivered", {}) if bool(info.get("accepted", false)) else null, info.get("food_days", []))
		if bool(info.get("accepted", false)):
			_content.add_child(_line(tr("band_demand_accepted_line").format({"days": "%.1f" % float(info.get("days_left", 0.0))})))
	if view == "raiding":
		var alarm := _line(tr("band_raiding_now"))
		alarm.add_theme_color_override("font_color", ALARM_COLOR)
		alarm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_content.add_child(alarm)
	# Quadranti (2026-12-03, richiesta utente — schizzo): "Argomento: valore" senza verbi, due per riga, ognuno nel suo
	# riquadro col disegno a destra: Equipaggiamento (icona dell'arma più comune) e Forza (quadrante con la spada); Fame
	# (ciotola) e Indole (NatureIcon). Poi un tratteggio e, sotto, l'Atteggiamento col volto su tutta la larghezza.
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", CELL_SEPARATION)
	grid.add_theme_constant_override("v_separation", CELL_SEPARATION)
	_content.add_child(grid)
	var weapon_icon: Control = null
	var main_weapon := String(info.get("main_weapon", ""))
	if main_weapon != "":
		weapon_icon = IconRegistry.get_resource_icon_node(main_weapon)
		if weapon_icon != null:
			weapon_icon.custom_minimum_size = ICON_SIZE
	grid.add_child(_cell("band_label_armament", String(info.get("armament", "")), weapon_icon, CELL_WIDTH))
	var dial: StrengthDial = null
	if info.has("strength_tier"):
		dial = StrengthDial.new()
		dial.tier = int(info["strength_tier"])
		dial.left_text = tr("band_balance_us")
		dial.right_text = tr("band_balance_them")
		dial.custom_minimum_size = DIAL_SIZE
	grid.add_child(_cell("band_label_strength", String(info.get("strength", "")), dial, CELL_WIDTH))
	var hunger := int(info.get("hunger", -1))
	var bowl: HungerBowl = null
	if hunger >= 0:
		bowl = HungerBowl.new()
		bowl.hunger = hunger
		bowl.custom_minimum_size = ICON_SIZE
	grid.add_child(_cell("band_label_hunger", String(info.get("hunger_text", "")), bowl, CELL_WIDTH))
	var nature := int(info.get("nature", -1))
	var nature_icon: NatureIcon = null
	if nature >= 0:
		nature_icon = NatureIcon.new()
		nature_icon.nature = nature
		nature_icon.custom_minimum_size = ICON_SIZE
	grid.add_child(_cell("band_label_nature", String(info.get("nature_text", "")), nature_icon, CELL_WIDTH))
	var attitude := int(info.get("attitude", -1))
	if attitude >= 0:
		var dashes := DashedLine.new()
		dashes.custom_minimum_size = Vector2(0, 8)
		_content.add_child(dashes)
		var face := AttitudeFace.new()
		face.attitude = attitude
		face.custom_minimum_size = ICON_SIZE
		_content.add_child(_cell("band_label_attitude", String(info.get("attitude_text", "")), face, TEXT_WIDTH))
	# Banda che non tratta (2026-12-13): una riga in rosso, in sosta.
	if view == "staying" and bool(info.get("refuses_talk", false)):
		var no_talk_line := _line(tr("band_no_talk_line"))
		no_talk_line.add_theme_color_override("font_color", ALARM_COLOR)
		_content.add_child(no_talk_line)


# Resoconto mentre se ne vanno: esito e bottino totale con le icone. (Morti e feriti verranno con la
# difesa.)
func _fill_report(report: Dictionary) -> void:
	var outcome := String(report.get("outcome_text", ""))
	if outcome != "":
		_content.add_child(_line(outcome))
	# Rapiti (2026-12-06).
	var kidnapped := String(report.get("kidnapped", ""))
	if kidnapped != "":
		var kidnapped_line := _line(tr("band_report_kidnapped").format({"people": kidnapped}))
		kidnapped_line.add_theme_color_override("font_color", ALARM_COLOR)
		_content.add_child(kidnapped_line)
	# Scontro (2026-12-07): uccisi, feriti, liberati, nemici caduti e scappati feriti.
	for line in report.get("combat", []):
		_content.add_child(_line(String(line)))
	# Edifici incendiati andandosene (2026-12-06).
	var burned := String(report.get("burned", ""))
	if burned != "":
		var burned_line := _line(tr("band_report_burned").format({"buildings": burned}))
		burned_line.add_theme_color_override("font_color", ALARM_COLOR)
		_content.add_child(burned_line)
	var loot: Dictionary = report.get("loot", {})
	if loot.is_empty():
		return
	_content.add_child(DashedLine.new())
	_content.get_child(_content.get_child_count() - 1).custom_minimum_size = Vector2(0, 8)
	_content.add_child(_line(tr(String(report.get("loot_label", "band_report_loot"))) + ":"))
	_content.add_child(_resource_flow(loot))
	# "Da dove" per edificio tolto (2026-12-04, richiesta utente: troppo da leggere; poi verranno morti e feriti). Il dato
	# resta in VisitorParty.band_loot_by_building / report()["by_building"].


# Richiesta dopo Parlaci (2026-12-06): cosa chiedono con le icone, o che non c'è nulla che vogliano; se rifiutata, lo dice.
# `stock`: quanto ne abbiamo (2026-12-06, richiesta utente), accanto a ogni voce. `delivered` (Dictionary solo dopo
# Accettiamo, 2026-12-12, richiesta utente): al posto di quanto ne abbiamo, quanti portati e quanti mancano.
# `food_days` (2026-12-13, passo 2, BandTalkService.food_days): [oggi, se accettiamo], riga in rosso se ne restano pochi.
func _fill_demand(demand: Dictionary, refused: bool, stock: Dictionary, delivered: Variant = null, food_days: Array = []) -> void:
	if demand.is_empty():
		_content.add_child(_line(tr("band_demand_nothing")))
	else:
		_content.add_child(_line(tr("band_demand_intro")))
		_content.add_child(_resource_flow(demand, stock, delivered))
	if food_days.size() == 2:
		var after := float(food_days[1])
		var food_line := _line(tr("band_demand_food_days").format({"after": "%.1f" % after, "now": "%.1f" % float(food_days[0])}))
		if after < BandTalkService.FOOD_DAYS_LOW_BELOW:
			food_line.add_theme_color_override("font_color", ALARM_COLOR)
		_content.add_child(food_line)
	if refused:
		var line := _line(tr("band_demand_refused_line"))
		line.add_theme_color_override("font_color", ALARM_COLOR)
		_content.add_child(line)
	var dashes := DashedLine.new()
	dashes.custom_minimum_size = Vector2(0, 8)
	_content.add_child(dashes)


# Risorse con icona e quantità, a capo quando serve.
# `stock` (facoltativo): "(ne abbiamo N)" dopo ogni voce. `delivered` (Dictionary, facoltativo): al suo posto "(portati N,
# mancano M)" o "(portati tutti)".
func _resource_flow(resources: Dictionary, stock: Dictionary = {}, delivered: Variant = null) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 14)
	flow.add_theme_constant_override("v_separation", 6)
	flow.custom_minimum_size = Vector2(TEXT_WIDTH, 0)
	for resource_name in resources:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 4)
		var icon := IconRegistry.get_resource_icon_node(String(resource_name))
		if icon != null:
			icon.custom_minimum_size = ICON_SIZE
			item.add_child(icon)
		var amount := Label.new()
		amount.text = "%d %s" % [int(resources[resource_name]), IconRegistry.get_resource_display_name(String(resource_name))]
		if delivered is Dictionary:
			var brought := int((delivered as Dictionary).get(resource_name, 0))
			var left := int(resources[resource_name]) - brought
			amount.text += " " + (tr("band_demand_delivered_all") if left <= 0
				else tr("band_demand_delivered").format({"brought": brought, "left": left}))
		elif not stock.is_empty():
			amount.text += " " + tr("band_demand_stock").format({"count": int(stock.get(resource_name, 0))})
		item.add_child(amount)
		flow.add_child(item)
	return flow


# Riquadro "Argomento: valore" largo `width`, col disegno `art` (se c'è) a destra.
func _cell(label_key: String, value: String, art: Control, width: float) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = CELL_BG_COLOR
	style.border_color = CELL_BORDER_COLOR
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(CELL_PADDING)
	panel.add_theme_stylebox_override("panel", style)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", ROW_SEPARATION)
	panel.add_child(row)
	var art_width := art.custom_minimum_size.x + ROW_SEPARATION if art != null else 0.0
	var text := _line("%s: %s" % [tr(label_key), value], width - 2.0 * CELL_PADDING - 2.0 - art_width)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	if art != null:
		art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(art)
	return panel


func _line(text: String, width: float = TEXT_WIDTH) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.custom_minimum_size = Vector2(width, 0.0)
	return label


# Dopo il primo giro di impaginazione (le righe a capo sanno la loro altezza solo con la larghezza vera): altezza della
# finestra = quella del contenuto, poi di nuovo al centro.
func _fit_height() -> void:
	# Un fotogramma: i contenitori hanno dato a ogni riga la sua larghezza e le righe a capo sanno la loro altezza.
	await get_tree().process_frame
	if not visible:
		return
	var max_height := int(float(get_parent().get_viewport().get_visible_rect().size.y) * MAX_HEIGHT_RATIO)
	var content_height := ceilf(_content.get_combined_minimum_size().y)
	# Tutto il resto (margini, pulsanti): l'altezza minima della finestra senza il contenuto.
	_scroll.custom_minimum_size = Vector2.ZERO
	var others := ceilf(_margin.get_combined_minimum_size().y)
	var scroll_height := minf(content_height, maxf(0.0, float(max_height) - others))
	var scrolling := scroll_height < content_height
	_scroll.custom_minimum_size = Vector2(0, scroll_height)
	_scroll.scroll_vertical = 0
	var wanted := clampi(int(others + scroll_height), DIALOG_MIN_HEIGHT, maxi(DIALOG_MIN_HEIGHT, max_height))
	var width := DIALOG_WIDTH + (SCROLLBAR_WIDTH if scrolling else 0)
	if wanted != size.y or width != size.x:
		size = Vector2i(width, wanted)
		move_to_center()


# Quadrante delle forze (2026-12-03, richiesta utente — schizzo: "la spada imperniata sotto"): un arco a mezzaluna tra due
# tondi, Villaggio a sinistra e Banda a destra, tacche grigie lungo tutto l'arco come un tachimetro; una spada col perno in basso
# al centro punta verso il lato più forte: a sinistra (banda più debole), dritta (pari), a destra (banda più forte).
class StrengthDial extends Control:
	const ARC_COLOR := Color(0.6, 0.6, 0.6)
	const TICK_COLOR := Color(0.6, 0.6, 0.6, 0.8)
	const TEXT_COLOR := Color(0.85, 0.85, 0.85)
	const BLADE_COLOR := Color(0.85, 0.87, 0.9)
	const HILT_COLOR := Color(0.62, 0.46, 0.22)
	const FONT_SIZE: int = 10
	const LABEL_HEIGHT: float = 14.0
	const END_RADIUS: float = 5.0
	# Tacche: TICKS lungo l'arco (estremi compresi), una ogni MAJOR_EVERY più lunga.
	const TICKS: int = 13
	const MAJOR_EVERY: int = 3
	# Inclinazione della spada rispetto alla verticale, per tier -1/0/1.
	const SWORD_ANGLES := {-1: -0.75, 0: 0.0, 1: 0.75}

	var tier: int = 0
	var left_text: String = ""
	var right_text: String = ""

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var font := get_theme_default_font()
		var label_slot := size.x * 0.36
		var pivot := Vector2(size.x * 0.5, size.y - LABEL_HEIGHT - END_RADIUS - 2.0)
		var radius := minf(size.x * 0.5 - label_slot * 0.5, pivot.y - 3.0)
		# Arco e tacche lungo tutto l'arco, verso l'interno.
		draw_arc(pivot, radius, PI, TAU, 32, ARC_COLOR, 2.0, true)
		for i in range(1, TICKS - 1):
			var angle := PI + PI * float(i) / float(TICKS - 1)
			var dir := Vector2(cos(angle), sin(angle))
			var length := 6.0 if i % MAJOR_EVERY == 0 else 3.5
			draw_line(pivot + dir * (radius - length), pivot + dir * radius, TICK_COLOR, 1.5, true)
		# Tondi alle estremità e scritte sotto.
		for side in [-1.0, 1.0]:
			var end := pivot + Vector2(side * radius, 0.0)
			draw_arc(end, END_RADIUS, 0.0, TAU, 16, ARC_COLOR, 2.0, true)
			var text := left_text if side < 0.0 else right_text
			draw_string(font, Vector2(end.x - label_slot * 0.5, size.y - 2.0), text, HORIZONTAL_ALIGNMENT_CENTER,
				label_slot, FONT_SIZE, TEXT_COLOR)
		# Spada: perno in basso, lama verso l'arco.
		var tilt: float = SWORD_ANGLES.get(tier, 0.0)
		var d := Vector2(sin(tilt), -cos(tilt))
		var n := Vector2(-d.y, d.x)
		var guard_at := pivot + d * 9.0
		var tip := pivot + d * (radius - 6.0)
		draw_circle(pivot, 3.0, HILT_COLOR)
		draw_line(pivot, guard_at, HILT_COLOR, 3.0, true)
		draw_line(guard_at - n * 6.0, guard_at + n * 6.0, HILT_COLOR, 3.0, true)
		var blade_base := guard_at + d * 1.5
		draw_colored_polygon(PackedVector2Array([blade_base - n * 2.5, blade_base + n * 2.5,
			tip - d * 6.0 + n * 2.0, tip, tip - d * 6.0 - n * 2.0]), BLADE_COLOR)


# Ciotola della fame: la ciotola di terracotta (ClayBowlIcon) con dentro il cibo, piena (sazi), a metà (affamati) o vuota
# (disperati).
class HungerBowl extends Control:
	const FOOD_COLOR := Color(0.72, 0.55, 0.30)
	const FOOD_SHADE := Color(0.58, 0.42, 0.22)
	# Raggio del cibo rispetto all'orlo, per VisitorTypes.BandHunger (FED, HUNGRY, DESPERATE).
	const FOOD_FILL := [0.74, 0.42, 0.0]

	var hunger: int = 0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		ClayBowlIcon.draw_into(self, Vector2.ZERO, size)
		var fill: float = FOOD_FILL[hunger] if hunger >= 0 and hunger < FOOD_FILL.size() else 0.0
		if fill <= 0.0:
			return
		var center := Vector2(ClayBowlIcon.RIM_CENTER.x * size.x, ClayBowlIcon.RIM_CENTER.y * size.y)
		var radius := Vector2(ClayBowlIcon.RIM_RADIUS.x * size.x, ClayBowlIcon.RIM_RADIUS.y * size.y) * fill
		# Meno cibo = più in basso nella vasca.
		center.y += (0.74 - fill) * ClayBowlIcon.RIM_RADIUS.y * size.y
		_ellipse(center + Vector2(0.0, radius.y * 0.15), radius, FOOD_SHADE)
		# Pieno: il cibo fa la cupola sopra l'orlo.
		var dome := radius * Vector2(0.9, 1.0) if hunger == VisitorTypes.BandHunger.FED else radius * 0.85
		_ellipse(center - Vector2(0.0, radius.y * (0.35 if hunger == VisitorTypes.BandHunger.FED else 0.0)), dome, FOOD_COLOR)

	func _ellipse(center: Vector2, radius: Vector2, color: Color) -> void:
		var points := PackedVector2Array()
		for i in range(ClayBowlIcon.SEGMENTS):
			var angle := TAU * float(i) / float(ClayBowlIcon.SEGMENTS)
			points.append(center + Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
		draw_colored_polygon(points, color)


# Volto dell'atteggiamento (2026-12-03, richiesta utente): tondo color pelle; curiosi = occhi tondi, sopracciglia alzate, sorriso;
# diffidenti = occhi socchiusi, un sopracciglio storto, bocca dritta di sbieco; ostili = sopracciglia a V, bocca all'ingiù.
class AttitudeFace extends Control:
	const SKIN_COLOR := Color(0.80, 0.62, 0.45)
	const SKIN_SHADE := Color(0.62, 0.45, 0.30)
	const LINE_COLOR := Color(0.22, 0.14, 0.10)
	const ANGRY_COLOR := Color(0.78, 0.32, 0.26)

	var attitude: int = 0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := minf(size.x, size.y) * 0.5 - 1.0
		var c := size * 0.5
		draw_circle(c, r, SKIN_SHADE)
		draw_circle(c - Vector2(0.0, 0.8), r - 1.2, SKIN_COLOR)
		var eye_l := c + Vector2(-r * 0.38, -r * 0.12)
		var eye_r := c + Vector2(r * 0.38, -r * 0.12)
		var brow_y := -r * 0.45
		var w := r * 0.26
		match attitude:
			VisitorTypes.BandAttitude.CURIOUS:
				for eye in [eye_l, eye_r]:
					draw_circle(eye, r * 0.13, LINE_COLOR)
					draw_line(eye + Vector2(-w, brow_y + r * 0.02), eye + Vector2(w, brow_y - r * 0.08), LINE_COLOR, 1.5, true)
				draw_arc(c + Vector2(0.0, r * 0.18), r * 0.38, 0.35, PI - 0.35, 10, LINE_COLOR, 1.5, true)
			VisitorTypes.BandAttitude.WARY:
				for eye in [eye_l, eye_r]:
					draw_line(eye + Vector2(-r * 0.14, 0.0), eye + Vector2(r * 0.14, 0.0), LINE_COLOR, 2.0, true)
				draw_line(eye_l + Vector2(-w, brow_y + r * 0.12), eye_l + Vector2(w, brow_y + r * 0.2), LINE_COLOR, 1.5, true)
				draw_line(eye_r + Vector2(-w, brow_y - r * 0.05), eye_r + Vector2(w, brow_y - r * 0.12), LINE_COLOR, 1.5, true)
				draw_line(c + Vector2(-r * 0.32, r * 0.48), c + Vector2(r * 0.3, r * 0.4), LINE_COLOR, 1.5, true)
			_:
				for side in [-1.0, 1.0]:
					var eye: Vector2 = eye_r if side > 0.0 else eye_l
					draw_circle(eye + Vector2(0.0, r * 0.05), r * 0.11, LINE_COLOR)
					# A V: l'estremo verso il naso più basso.
					draw_line(eye + Vector2(side * w, brow_y), eye + Vector2(-side * w * 0.6, brow_y + r * 0.28), ANGRY_COLOR, 2.0, true)
				draw_arc(c + Vector2(0.0, r * 0.75), r * 0.34, PI + 0.45, TAU - 0.45, 10, LINE_COLOR, 1.5, true)


# Icona dell'indole (2026-12-03, richiesta utente): pacifici = una foglia verde; né pacifici né bellicosi = una lancia
# sola, dritta; bellicosi = due lance incrociate con la punta rossa di sangue.
class NatureIcon extends Control:
	const LEAF_COLOR := Color(0.45, 0.68, 0.32)
	const LEAF_VEIN := Color(0.28, 0.45, 0.18)
	const SHAFT_COLOR := Color(0.62, 0.46, 0.22)
	const TIP_COLOR := Color(0.72, 0.72, 0.75)
	const BLOOD_COLOR := Color(0.75, 0.2, 0.16)

	var nature: int = 0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var h := minf(size.x, size.y) * 0.5 - 1.0
		match nature:
			VisitorTypes.BandNature.PEACEFUL:
				var d := Vector2(0.7, -0.7)
				var n := Vector2(-d.y, d.x)
				var points := PackedVector2Array()
				for i in range(17):
					var t := float(i) / 16.0
					var along := lerpf(-h, h, t)
					var width := sin(t * PI) * h * 0.45
					points.append(c + d * along + n * width)
				for i in range(15, 0, -1):
					var t := float(i) / 16.0
					points.append(c + d * lerpf(-h, h, t) - n * sin(t * PI) * h * 0.45)
				draw_colored_polygon(points, LEAF_COLOR)
				draw_line(c - d * (h + 2.0), c + d * h * 0.8, LEAF_VEIN, 1.5, true)
			VisitorTypes.BandNature.NEUTRAL:
				_spear(c + Vector2(0, h), c - Vector2(0, h), TIP_COLOR)
			_:
				_spear(c + Vector2(-h, h), c + Vector2(h, -h), BLOOD_COLOR)
				_spear(c + Vector2(h, h), c + Vector2(-h, -h), BLOOD_COLOR)

	func _spear(butt: Vector2, tip: Vector2, tip_color: Color) -> void:
		var d := (tip - butt).normalized()
		var n := Vector2(-d.y, d.x)
		var head_base := tip - d * 6.0
		draw_line(butt, head_base, SHAFT_COLOR, 2.0, true)
		draw_colored_polygon(PackedVector2Array([head_base + n * 2.5, tip, head_base - n * 2.5]), tip_color)


# Tratteggio tra i quadranti e l'atteggiamento (2026-12-03, richiesta utente).
class DashedLine extends Control:
	const COLOR := Color(1, 1, 1, 0.3)
	const DASH: float = 6.0
	const GAP: float = 5.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var x := 0.0
		var y := size.y * 0.5
		while x < size.x:
			draw_line(Vector2(x, y), Vector2(minf(x + DASH, size.x), y), COLOR, 1.0)
			x += DASH + GAP
