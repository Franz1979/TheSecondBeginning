class_name ChroniclePanel
extends Window

# Storia della partita (2026-12-09, richiesta utente — vedi docs/progetto_storia_della_partita.md): si apre dal pulsante
# 📜 della barra in basso, accanto a 📊. Due schede: Cronologia (gli avvenimenti importanti) e Capi villaggio (i
# mandati). Per ora solo la struttura, vuota: i dati (GameData.chronicle, ChronicleService) arrivano coi passi dopo.
# Stessa impostazione di StatisticsPanel: finestra a misura fissa, ogni scheda nella sua ScrollContainer, si chiude solo
# dal pulsante Chiudi (X nascosta), schede col titolo via set_tab_title.

const TAB_EVENTS := 0
const TAB_CHIEFS := 1

@onready var tab_container: TabContainer = $MarginContainer/VBoxContainer/TabContainer
@onready var events_list: VBoxContainer = $MarginContainer/VBoxContainer/TabContainer/EventsTab/EventsList
@onready var chiefs_list: VBoxContainer = $MarginContainer/VBoxContainer/TabContainer/ChiefsTab/ChiefsList
@onready var close_button: Button = $MarginContainer/VBoxContainer/CloseButton

var _game_data: GameData = null


func _ready() -> void:
	title = tr("chronicle_tooltip")
	tab_container.set_tab_title(TAB_EVENTS, tr("chronicle_tab_events"))
	tab_container.set_tab_title(TAB_CHIEFS, tr("chronicle_tab_chiefs"))
	close_button.text = tr("close_menu")
	close_button.pressed.connect(hide)
	var transparent := ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RGBA8))
	add_theme_icon_override("close", transparent)
	add_theme_icon_override("close_pressed", transparent)


func open_dialog(game_data: GameData) -> void:
	_game_data = game_data
	_refresh_events()
	_refresh_chiefs()
	exclusive = true
	popup_centered()


func _refresh_events() -> void:
	_clear(events_list)
	events_list.add_child(_empty_label(tr("chronicle_events_empty")))


func _refresh_chiefs() -> void:
	_clear(chiefs_list)
	chiefs_list.add_child(_empty_label(tr("chronicle_chiefs_empty")))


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
