class_name StoneInfoPanel
extends VBoxContainer

# Corpo del pannello STONE dentro GameInfoTabs.selection_content (click-detection su una singola
# posizione stone, 2026-09-08, richiesta utente — vedi StoneSelectorController) — istanziato
# dinamicamente da GameScene (non pre-cablato nel .tscn di GameInfoPanel), stesso principio "muto"
# di VegetationInfoPanel/BuildingInfoPanel: questo componente non conosce MicroCellRenderer/
# MacroCellState/GameScene, riceve solo dati già risolti.
#
# Una riga (RIVISTO 2026-10-05, richiesta utente — Quarry): pietra estraibile, cioè rimasta, di questa roccia
# (RockStoneService); il tipo "Roccia" è nel titolo della scheda. Valore già risolto da GameScene._refresh_stone_panel.
# "Sgombera roccia" (2026-11-30, richiesta utente): lo stesso pulsante di sgombero della vista microcella
# (ClearOrderControl), perché la roccia è una sola per microcella. GameScene lo riempie con _apply_clear_action e ne ascolta clear_toggled.

@onready var rock_stone_label: Label = $RockStoneLabel
var clear_control: ClearOrderControl


func _ready() -> void:
	clear_control = ClearOrderControl.new()
	add_child(clear_control)
	MicroCellInspectionPanel.add_double_click_hint(self)
	clear()


func show_stone(rock_stone_quantity: int) -> void:
	visible = true
	rock_stone_label.text = tr("stone_rock_label").format({"quantity": NumberFormatter.format_int(rock_stone_quantity)})


func clear() -> void:
	visible = false
