class_name AudioEventListener
extends Node

# Ponte eventi di gioco -> suoni (2026-09-26, richiesta utente). Figlio di GameScene (creato in
# GameScene._ready): ascolta i segnali già emessi dalla scena e chiama AudioManager.play_event con gli
# eventi di SoundEventMap. Nessuna logica di simulazione qui, solo reazioni.
#
# Click dei pulsanti: collegati in modo centralizzato, senza toccare i singoli pannelli. All'ingresso si
# percorre tutto il sottoalbero di GameScene (CanvasLayer e i dialoghi/finestre figli diretti della scena);
# poi SceneTree.node_added intercetta ogni nodo aggiunto in seguito (pannelli, righe e pulsanti creati da
# codice), filtrato sui discendenti di GameScene. Collegamento idempotente (is_connected), quindi un nodo
# rimosso e riaggiunto non suona due volte.

# Pulsanti esclusi dal click: controlli di opzione, non azioni (OptionsMenu e simili). CheckBox e
# CheckButton sono interruttori; OptionButton apre un menu a tendina. Gli slider non sono BaseButton.
const EXCLUDED_BUTTON_CLASSES: Array[String] = ["CheckBox", "CheckButton", "OptionButton"]


func _ready() -> void:
	var game_scene := get_parent()
	if game_scene.has_signal(&"idea_bulb_shown"):
		game_scene.idea_bulb_shown.connect(_on_idea_bulb_shown)
	if game_scene.has_signal(&"rite_effect_shown"):
		game_scene.rite_effect_shown.connect(_on_rite_effect_shown)
	if game_scene.has_signal(&"coordinator_called"):
		game_scene.coordinator_called.connect(_on_coordinator_called)
	if game_scene.has_signal(&"social_rite_effect_shown"):
		game_scene.social_rite_effect_shown.connect(_on_social_rite_effect_shown)
	if game_scene.has_signal(&"star_vigil_called"):
		game_scene.star_vigil_called.connect(_on_star_vigil_called)
	if game_scene.has_signal(&"pit_drive_shouted"):
		game_scene.pit_drive_shouted.connect(_on_pit_drive_shouted)
	if game_scene.has_signal(&"fire_alarm_shouted"):
		game_scene.fire_alarm_shouted.connect(_on_fire_alarm_shouted)
	if game_scene.has_signal(&"raid_panic_screamed"):
		game_scene.raid_panic_screamed.connect(_on_raid_panic_screamed)
	if game_scene.has_signal(&"hunt_called"):
		game_scene.hunt_called.connect(_on_hunt_called)
	if game_scene.has_signal(&"merchants_arrived"):
		game_scene.merchants_arrived.connect(_on_merchants_arrived)
	if game_scene.has_signal(&"band_arrived"):
		game_scene.band_arrived.connect(_on_band_arrived)
	if game_scene.has_signal(&"merchants_talked"):
		game_scene.merchants_talked.connect(_on_merchants_talked)
	if game_scene.has_signal(&"wild_animal_arrived"):
		game_scene.wild_animal_arrived.connect(_on_wild_animal_arrived)
	if game_scene.has_signal(&"wild_animal_charged"):
		game_scene.wild_animal_charged.connect(_on_wild_animal_charged)
	if game_scene.has_signal(&"wild_animal_driven_off"):
		game_scene.wild_animal_driven_off.connect(_on_wild_animal_driven_off)
	if game_scene.has_signal(&"domestic_animal_called"):
		game_scene.domestic_animal_called.connect(_on_domestic_animal_called)
	if game_scene.has_signal(&"kept_animals_called"):
		game_scene.kept_animals_called.connect(_on_kept_animals_called)
	if game_scene.has_signal(&"domestic_animal_slaughtered"):
		game_scene.domestic_animal_slaughtered.connect(_on_domestic_animal_slaughtered)
	if game_scene.has_signal(&"domestic_animal_alarmed"):
		game_scene.domestic_animal_alarmed.connect(_on_domestic_animal_alarmed)
	if game_scene.has_signal(&"talk_sound_requested"):
		game_scene.talk_sound_requested.connect(_on_talk_sound_requested)
	if game_scene.has_signal(&"world_object_selected"):
		game_scene.world_object_selected.connect(_on_world_object_selected)
	if game_scene.has_signal(&"pending_entry_added"):
		game_scene.pending_entry_added.connect(_on_pending_entry_added)
	_connect_buttons_in(game_scene)
	get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)


# Lampadina del daydreaming comparsa sopra l'individuo: suono posizionale nel suo punto.
func _on_idea_bulb_shown(global_pos: Vector2) -> void:
	AudioManager.play_event(&"idea_completed", global_pos)


# Richiamo del coordinatore (2026-10-09): "hey" posizionale alla sua posizione.
func _on_coordinator_called(global_pos: Vector2) -> void:
	AudioManager.play_event(&"coordinator_call", global_pos)


# Inizio di un rito sociale (2026-10-14): suono della ricetta (SocialRiteRules.start_sound_id), evento
# "social_rite_started:<id>" di SoundEventMap.
func _on_social_rite_effect_shown(global_pos: Vector2, sound_id: StringName) -> void:
	AudioManager.play_event(StringName("social_rite_started:" + String(sound_id)), global_pos)


# Chiamata della Veglia delle stelle (2026-10-29): richiamo posizionale della guida.
func _on_star_vigil_called(global_pos: Vector2) -> void:
	AudioManager.play_event(&"star_vigil_call", global_pos)


# Spinta verso le fosse (2026-11-14): grido di chi spaventa la mandria.
func _on_pit_drive_shouted(global_pos: Vector2) -> void:
	AudioManager.play_event(&"pit_drive_shout", global_pos)


func _on_fire_alarm_shouted(global_pos: Vector2) -> void:
	AudioManager.play_event(&"fire_alarm", global_pos)


# Chi scappa dai razziatori urla (2026-12-04, razzia senza reazione del villaggio).
func _on_raid_panic_screamed(global_pos: Vector2) -> void:
	AudioManager.play_event(&"raid_panic", global_pos)


# Richiamo di caccia (2026-11-11): fischio con le dita di chi chiama aiuto su una preda grossa ferita.
func _on_hunt_called(global_pos: Vector2) -> void:
	AudioManager.play_event(&"hunt_call", global_pos)


# Arrivo di un gruppo di animali selvatici in visita (2026-10-28, lupi L1): suono della specie, evento
# Carovana dei mercanti ferma allo Spiazzo (2026-11-29): richiamo non posizionale, si sente ovunque.
func _on_merchants_arrived(global_pos: Vector2) -> void:
	AudioManager.play_event(&"merchants_arrived", global_pos)


# Banda ferma vicino al villaggio (2026-12-01): grido per attirare l'attenzione, non posizionale (si sente ovunque).
func _on_band_arrived(global_pos: Vector2) -> void:
	AudioManager.play_event(&"band_arrived", global_pos)


# Trattativa coi mercanti (2026-11-29): voce posizionale dove si tratta.
func _on_merchants_talked(global_pos: Vector2) -> void:
	AudioManager.play_event(&"merchants_talk", global_pos)


# "wild_animal_arrived:<specie>" di SoundEventMap (il lupo ulula).
func _on_wild_animal_arrived(global_pos: Vector2, species: String) -> void:
	AudioManager.play_event(StringName("wild_animal_arrived:" + species), global_pos)


# Inizio della carica (2026-10-30, lupi L4): suono della specie, evento "wild_animal_charged:<specie>" (il lupo ringhia).
func _on_wild_animal_charged(global_pos: Vector2, species: String) -> void:
	AudioManager.play_event(StringName("wild_animal_charged:" + species), global_pos)


# Branco scacciato in gruppo (2026-10-30, lupi L6.1): grido di guerra posizionale dove era il branco.
func _on_wild_animal_driven_off(global_pos: Vector2) -> void:
	AudioManager.play_event(&"wild_animal_driven_off", global_pos)


# Animale domestico cliccato o inquadrato (2026-11-03, cane passo 3): verso della specie (il cane abbaia).
func _on_domestic_animal_called(global_pos: Vector2, species: String) -> void:
	AudioManager.play_event(StringName("domestic_animal_call:" + species), global_pos)


# Edificio con animali tenuti cliccato (2026-11-12, tettoia delle gabbie): il verso della specie, se ne ha uno.
func _on_kept_animals_called(global_pos: Vector2, species: String) -> void:
	var cry := StringName("kept_animals_call:" + species)
	if SoundEventMap.get_sound_id(cry) != &"":
		AudioManager.play_event(cry, global_pos)


# Uccisione ordinata con Macella (2026-11-04): il verso della specie, se ne ha uno in SoundEventMap.
func _on_domestic_animal_slaughtered(global_pos: Vector2, species: String) -> void:
	var cry := StringName("domestic_animal_slaughtered:" + species)
	if SoundEventMap.get_sound_id(cry) != &"":
		AudioManager.play_event(cry, global_pos)


# Abbaio d'allarme di un animale di guardia (2026-11-06, cane passo 8.1), se la specie ne ha uno in SoundEventMap.
func _on_domestic_animal_alarmed(global_pos: Vector2, species: String) -> void:
	var cry := StringName("domestic_animal_alarm:" + species)
	if SoundEventMap.get_sound_id(cry) != &"":
		AudioManager.play_event(cry, global_pos)


# Talk (2026-10-13): chiamata, risposta e inizio della conversazione, posizionali sul pipottino.
func _on_talk_sound_requested(global_pos: Vector2, event: StringName) -> void:
	AudioManager.play_event(event, global_pos)


# Rito concluso, icona comparsa sull'edificio (2026-10-03): suono posizionale nel punto dell'edificio. Dal 2026-10-04 il
# suono lo sceglie la ricetta (RiteRules.completion_sound_id): evento "rite_completed:<id>" di SoundEventMap; vuoto =
# l'evento predefinito "rite_completed" (rite_paleolithic).
func _on_rite_effect_shown(global_pos: Vector2, sound_id: StringName) -> void:
	var event := &"rite_completed" if sound_id == &"" else StringName("rite_completed:" + String(sound_id))
	AudioManager.play_event(event, global_pos)


# Riga nuova nella campanella "In sospeso" (2026-10-08): suono "bell" sul canale UI, non posizionale.
func _on_pending_entry_added() -> void:
	# Opzione "Suono degli avvisi (campanella)" (2026-10-08): spenta, nessun suono.
	if not UserOptions.pending_bell_sound:
		return
	AudioManager.play_event(&"pending_entry_added")


# Oggetto del mondo selezionato con un click: suono di selezione nel punto del click.
func _on_world_object_selected(global_pos: Vector2) -> void:
	AudioManager.play_event(&"ui_selection", global_pos)


# --- Click dei pulsanti ---

func _connect_buttons_in(root: Node) -> void:
	_try_connect_button(root)
	# include_internal: anche i pulsanti interni dei dialoghi (OK/Annulla di AcceptDialog/FileDialog).
	for child in root.get_children(true):
		_connect_buttons_in(child)


func _on_node_added(node: Node) -> void:
	var game_scene := get_parent()
	if game_scene != null and game_scene.is_ancestor_of(node):
		_try_connect_button(node)


func _try_connect_button(node: Node) -> void:
	var button := node as BaseButton
	if button == null or EXCLUDED_BUTTON_CLASSES.has(button.get_class()):
		return
	if not button.pressed.is_connected(_on_button_pressed):
		button.pressed.connect(_on_button_pressed)


func _on_button_pressed() -> void:
	AudioManager.play_event(&"ui_click")
