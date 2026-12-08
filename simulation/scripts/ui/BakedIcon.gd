class_name BakedIcon
extends TextureRect

# Icona disegnata a mano trasformata in immagine una volta sola (2026-12-07, cassetto dei lavori). Le icone disegnate
# (Control/Node2D con _draw) emettono decine di poligoni ciascuna: nel cassetto aperto ~50 icone valevano ~1.000 draw
# call e ~8.000 oggetti 2D a ogni fotogramma. Qui l'icona si disegna una volta in un SubViewport, si legge come immagine
# e da allora ogni riga che la mostra è un solo rettangolo con texture.
#
# Uso: BakedIcon.create(chiave, lato, fabbrica). `fabbrica` è una Callable statica che restituisce un'icona NUOVA (Control
# a tutto rettangolo); la chiave deve identificare il disegno (stessa chiave = stesso disegno), il lato fa parte della
# cache. La prima volta che una chiave compare l'immagine non è ancora pronta (Godot la rende disponibile dopo un
# fotogramma): l'icona mostra intanto il disegno vero come figlio, e lo sostituisce con l'immagine appena arriva.

# chiave|lato -> ImageTexture pronta
static var _textures: Dictionary = {}
# chiave|lato -> Array di WeakRef dei BakedIcon in attesa
static var _waiting: Dictionary = {}
# chiave|lato -> true mentre la cottura è in corso (una sola per chiave)
static var _baking: Dictionary = {}


static func create(key: String, side: float, factory: Callable) -> BakedIcon:
	var icon := BakedIcon.new()
	icon.custom_minimum_size = Vector2(side, side)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pixel_side := maxi(1, roundi(side))
	var cache_key := "%s|%d" % [key, pixel_side]
	if _textures.has(cache_key):
		icon.texture = _textures[cache_key]
		return icon
	# Intanto il disegno vero, sostituito quando l'immagine è pronta.
	var live: Control = factory.call()
	if live != null:
		live.set_anchors_preset(Control.PRESET_FULL_RECT)
		live.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.add_child(live)
		icon.set_meta("live_icon", live)
	if not _waiting.has(cache_key):
		_waiting[cache_key] = []
	(_waiting[cache_key] as Array).append(weakref(icon))
	if not _baking.has(cache_key):
		_baking[cache_key] = true
		_bake.call_deferred(cache_key, pixel_side, factory)
	return icon


static func _bake(cache_key: String, pixel_side: int, factory: Callable) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var drawn: Control = factory.call()
	if tree == null or drawn == null:
		_baking.erase(cache_key)
		_waiting.erase(cache_key)
		return
	var viewport := SubViewport.new()
	viewport.size = Vector2i(pixel_side, pixel_side)
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	drawn.position = Vector2.ZERO
	drawn.size = Vector2(pixel_side, pixel_side)
	viewport.add_child(drawn)
	tree.root.add_child(viewport)
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	viewport.queue_free()
	_baking.erase(cache_key)
	if image == null or image.is_empty():
		_waiting.erase(cache_key)
		return
	var texture := ImageTexture.create_from_image(image)
	_textures[cache_key] = texture
	for ref in _waiting.get(cache_key, []):
		var waiting_icon := (ref as WeakRef).get_ref() as BakedIcon
		if waiting_icon != null:
			waiting_icon._use_texture(texture)
	_waiting.erase(cache_key)


func _use_texture(baked: Texture2D) -> void:
	texture = baked
	if has_meta("live_icon"):
		var live = get_meta("live_icon")
		remove_meta("live_icon")
		if is_instance_valid(live):
			live.queue_free()
