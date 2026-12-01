class_name VegetationInfoPanel
extends VBoxContainer

# Corpo del pannello vegetazione dentro GameInfoPanel.body_container (click-detection su un
# singolo individuo, vedi VegetationSelectorController) — istanziato dinamicamente da GameScene
# (non pre-cablato nel .tscn di GameInfoPanel), stesso principio "muto" di CellGeographyInfo:
# questo componente non conosce MicroCellRenderer/GameScene/selezione, riceve solo dati già
# risolti — nemmeno il taglio vero e proprio (PlayerHarvestService): emette solo cut_requested,
# GameScene decide se/come agire. Label tr()-wrapped (richiesta utente 2026-09-06, insieme a
# HumanIndividualInfoPanel/DeadBodyInfoPanel): solo le chiavi, nessuna riga aggiunta ancora a
# strings.csv/strings.it.translation — pronte per quando le traduzioni arriveranno. Nascosto di
# default (nessuna selezione all'apertura della scena) — il bottone dentro eredita
# automaticamente la non-interagibilità di un nodo nascosto, nessuno stato enabled/disabled
# separato da gestire per "cliccabile solo se selezionato qualcosa".
#
# TypeLabel (Step 6, richiesta utente 2026-09-04): rimossa da qui, sollevata dentro GameInfoTabs.
# title_label — sulla STESSA riga del bottone "🎯" invece che come prima riga di questo pannello.
# GameScene la imposta (game_info_tabs.set_selection_title) subito insieme a show_vegetation/
# show_cut_marker, con la stessa identica stringa che sarebbe finita qui in entrambi i casi.
signal cut_requested

# Bottone "Taglia" sospeso (2026-10-02, richiesta utente): nascosto, ma segnale, GameScene._on_cut_requested e tutta la
# logica del taglio restano intatti. Rimettere true per riattivarlo.
const CUT_BUTTON_ENABLED := false

@onready var subtype_label: Label = $SubtypeLabel
@onready var age_label: Label = $AgeLabel
@onready var cut_button: Button = $CutButton
# "Taglia" (2026-11-30, richiesta utente): ordine al villaggio per questa pianta (ClearOrderService.KIND_PLANT), lo stesso
# pulsante a icona dello sgombero (ClearOrderControl). Niente a che vedere col vecchio cut_button sospeso sopra (taglio
# istantaneo di debug). GameScene lo riempie con _apply_plant_cut_action e ne ascolta clear_toggled.
var clear_control: ClearOrderControl


func _ready() -> void:
	cut_button.text = tr("vegetation_cut_button")
	cut_button.pressed.connect(func(): cut_requested.emit())
	clear_control = ClearOrderControl.new()
	add_child(clear_control)
	MicroCellInspectionPanel.add_double_click_hint(self)
	clear()


func show_vegetation(object_type: GameTypes.WorldObjectType, subtype_name: String, age_band: GameTypes.AgeBand, years_lived: int) -> void:
	visible = true
	subtype_label.text = tr("vegetation_subtype_label").format({"subtype": subtype_name})
	age_label.text = tr("vegetation_age_label").format({
		"age_band": GameTypes.AgeBand.keys()[age_band].capitalize(),
		"years": NumberFormatter.format_int(years_lived),
	})
	cut_button.visible = CUT_BUTTON_ENABLED


# Selezionato un ceppo/rovi/marker di morte invece di una pianta viva (vedi GameScene.
# _refresh_vegetation_panel, che decide quale dei due chiamare) — niente sottotipo/età da mostrare
# (dimenticati al momento del blocco, vedi PlayerHarvestService/NaturalMortalityVisualService).
# Bottone Cut nascosto: né un ceppo né una pianta morta sono ritagliabili. Il taglio mostra da
# quanti anni è bloccato (persistente, azione deliberata — vedi IndividualVegetationService.
# REENTRY_YEARS_BY_TYPE); la morte naturale NO: è solo un artificio grafico stagionale senza durata
# tracciata (vedi SeasonCalculator.is_within_natural_death_visibility_window), "quanti anni fa" non
# avrebbe alcun significato da mostrare.
func show_cut_marker(object_type: GameTypes.WorldObjectType, state: String, years_ago: int) -> void:
	visible = true
	if state == "cut":
		subtype_label.text = tr("vegetation_cut_years_ago").format({"years": NumberFormatter.format_int(years_ago)})
	else:
		subtype_label.text = tr("vegetation_dead_plant")
	age_label.text = ""
	cut_button.visible = false


func clear() -> void:
	visible = false
