class_name Piles3D
extends RefCounted

# Oggetto 3D: i mucchietti delle scorte di UNA cella (StoragePilesSnapshot3D), più le basi dei mucchi a terra. Oggi ogni risorsa è un "adesivo": la sua
# icona del 2D appoggiata a terra (PileStickers3D, 2026-11-21, richiesta utente: le 3 forme neutre di pile.py erano
# troppo generiche). Quando una risorsa avrà il suo modello vero, avrà qui il suo mucchio e le altre restano adesivo.
# Un MultiMesh per risorsa presente nella cella.

# Lato dell'icona del magazzino nel 2D, in microcelle (i mucchi a terra lo scalano con StoragePilesSnapshot3D.scales).
const ICON_SIDE := MicroCellRenderer.DEPOSIT_SITE_STORAGE_SQUARE_SIDE / float(MicroCellRenderer.CELL_SIZE)
# Appena sopra il terreno; ogni adesivo della cella un filo più su del precedente, così due adesivi sovrapposti (mucchi
# a terra) non sfarfallano.
const LIFT := 0.01
const LIFT_STEP := 0.002

# Risorse che hanno già il loro modello al posto dell'adesivo (2026-11-21, richiesta utente: si aggiungono man mano, una
# riga per risorsa; i mucchi a terra scalano tutto come gli adesivi). Due tipi:
# - "length": un oggetto solo, disteso in diagonale nella casella (punta nell'origine, lungo +X, lungo 1, colori sui
#   vertici: SOURCES_PER_GIOCO/blender/scripts/weapons_ground.py), lungo "length" microcelle (casella 0,22 di lato,
#   diagonale 0,31): le lance stanno nella diagonale, il coltello un po' più grande del vero (0,1) per leggerlo.
# - "scale": un mucchio unico del magazzino (SOURCES_PER_GIOCO/blender/scripts/storage_piles.py, in metri: scala 0,1),
#   centrato nella casella e girato a caso dal seme; largo circa 1,2-1,5 m in una casella di 2,2.
const MODEL_DIR := "res://render3d/assets/models/props/"
const MODELS := {
	"wooden_spear": {"models": ["weapon_ground_wooden_spear.gltf"], "length": 0.30},
	"stone_spear": {"models": ["weapon_ground_stone_spear.gltf"], "length": 0.30},
	"stone_knife": {"models": ["weapon_ground_stone_knife.gltf"], "length": 0.14},
	"acorn": {"models": ["storage_acorn.glb"], "scale": 0.1},
	"fruit": {"models": ["storage_fruit.glb"], "scale": 0.1},
	"berry": {"models": ["storage_berry.glb"], "scale": 0.1},
	# Materie prime (SOURCES_PER_GIOCO/blender/scripts/raw_material_piles.py, 2026-11-23): 60-520 triangoli l'una.
	"wood": {"models": ["storage_wood.glb"], "scale": 0.1},
	"stick": {"models": ["storage_stick.glb"], "scale": 0.1},
	"pebble": {"models": ["storage_pebble.glb"], "scale": 0.1},
	"stone": {"models": ["storage_stone.glb"], "scale": 0.1},
	"clay": {"models": ["storage_clay.glb"], "scale": 0.1},
	"bone": {"models": ["storage_bone.glb"], "scale": 0.1},
	"hide": {"models": ["storage_hide.glb"], "scale": 0.1},
	"meat": {"models": ["storage_meat.glb"], "scale": 0.1},
	"fish_meat": {"models": ["storage_fish_meat.glb"], "scale": 0.1},
	"sinew": {"models": ["storage_sinew.glb"], "scale": 0.1},
	"flax_fiber": {"models": ["storage_flax_fiber.glb"], "scale": 0.1},
	"plant_fiber": {"models": ["storage_plant_fiber.glb"], "scale": 0.1},
	"straw": {"models": ["storage_straw.glb"], "scale": 0.1},
	"hay": {"models": ["storage_hay.glb"], "scale": 0.1},
	"medicinal_herbs": {"models": ["storage_medicinal_herbs.glb"], "scale": 0.1},
	# Semilavorati (SOURCES_PER_GIOCO/blender/scripts/semi_finished_piles.py, 2026-11-23): 170-430 triangoli l'uno.
	"firewood": {"models": ["storage_firewood.glb"], "scale": 0.1},
	"fiber_rope": {"models": ["storage_fiber_rope.glb"], "scale": 0.1},
	"flax_rope": {"models": ["storage_flax_rope.glb"], "scale": 0.1},
	"flax_thread": {"models": ["storage_flax_thread.glb"], "scale": 0.1},
	"dried_hide": {"models": ["storage_dried_hide.glb"], "scale": 0.1},
	"smoked_hide": {"models": ["storage_smoked_hide.glb"], "scale": 0.1},
	# Cibo (SOURCES_PER_GIOCO/blender/scripts/food_piles.py, 2026-11-23): 100-470 triangoli l'uno.
	"cooked_meat": {"models": ["storage_cooked_meat.glb"], "scale": 0.1},
	"dried_meat": {"models": ["storage_dried_meat.glb"], "scale": 0.1},
	"smoked_meat": {"models": ["storage_smoked_meat.glb"], "scale": 0.1},
	"cooked_fish": {"models": ["storage_cooked_fish.glb"], "scale": 0.1},
	"dried_fish": {"models": ["storage_dried_fish.glb"], "scale": 0.1},
	"smoked_fish": {"models": ["storage_smoked_fish.glb"], "scale": 0.1},
	"barley_pita": {"models": ["storage_barley_pita.glb"], "scale": 0.1},
	"oat_cake": {"models": ["storage_oat_cake.glb"], "scale": 0.1},
	"rye_bread": {"models": ["storage_rye_bread.glb"], "scale": 0.1},
	"wheat_bread": {"models": ["storage_wheat_bread.glb"], "scale": 0.1},
	"mushroom": {"models": ["storage_mushroom.glb"], "scale": 0.1},
	"eggs": {"models": ["storage_eggs.glb"], "scale": 0.1},
	"wild_vegetables": {"models": ["storage_wild_vegetables.glb"], "scale": 0.1},
	# Medicinali e vestiario (SOURCES_PER_GIOCO/blender/scripts/apparel_medicinal_piles.py, 2026-11-23): 100-450 triangoli.
	"herbal_infusion": {"models": ["storage_herbal_infusion.glb"], "scale": 0.1},
	"herbal_ointment": {"models": ["storage_herbal_ointment.glb"], "scale": 0.1},
	"splint": {"models": ["storage_splint.glb"], "scale": 0.1},
	"fur_dress": {"models": ["storage_fur_dress.glb"], "scale": 0.1},
	"fur_cap": {"models": ["storage_fur_cap.glb"], "scale": 0.1},
	"worked_hide_dress": {"models": ["storage_worked_hide_dress.glb"], "scale": 0.1},
	"worked_hide_cap": {"models": ["storage_worked_hide_cap.glb"], "scale": 0.1},
	"hide_footwear": {"models": ["storage_hide_footwear.glb"], "scale": 0.1},
	# Attrezzi a mano (SOURCES_PER_GIOCO/blender/scripts/tool_piles.py, 2026-11-24): 100-450 triangoli.
	"bow": {"models": ["storage_bow.glb"], "scale": 0.1},
	"arrow_bundle": {"models": ["storage_arrow_bundle.glb"], "scale": 0.1},
	"stone_axe": {"models": ["storage_stone_axe.glb"], "scale": 0.1},
	"bone_pick": {"models": ["storage_bone_pick.glb"], "scale": 0.1},
	"hide_bag": {"models": ["storage_hide_bag.glb"], "scale": 0.1},
	"dried_hide_bag": {"models": ["storage_dried_hide_bag.glb"], "scale": 0.1},
	"smoked_hide_bag": {"models": ["storage_smoked_hide_bag.glb"], "scale": 0.1},
	"waterskin": {"models": ["storage_waterskin.glb"], "scale": 0.1},
	"digging_stick": {"models": ["storage_digging_stick.glb"], "scale": 0.1},
	"flint_sickle": {"models": ["storage_flint_sickle.glb"], "scale": 0.1},
	"bone_awl": {"models": ["storage_bone_awl.glb"], "scale": 0.1},
	# Ciotole, vasi, macine (SOURCES_PER_GIOCO/blender/scripts/tool_piles_2.py, 2026-11-24): 100-450 triangoli.
	"clay_bowl": {"models": ["storage_clay_bowl.glb"], "scale": 0.1},
	"stone_bowl": {"models": ["storage_stone_bowl.glb"], "scale": 0.1},
	"seed_jar": {"models": ["storage_seed_jar.glb"], "scale": 0.1},
	"clay_jar": {"models": ["storage_clay_jar.glb"], "scale": 0.1},
	"saddle_quern": {"models": ["storage_saddle_quern.glb"], "scale": 0.1},
	"grain_mortar": {"models": ["storage_grain_mortar.glb"], "scale": 0.1},
	# Travois riposto, trappole, reti, cavezza, lenza (SOURCES_PER_GIOCO/blender/scripts/tool_piles_3.py, 2026-11-24).
	"travois": {"models": ["storage_travois.glb"], "scale": 0.1},
	"stake_pit": {"models": ["storage_stake_pit.glb"], "scale": 0.1},
	"hunting_funnel": {"models": ["storage_hunting_funnel.glb"], "scale": 0.1},
	"snare": {"models": ["storage_snare.glb"], "scale": 0.1},
	"bird_net": {"models": ["storage_bird_net.glb"], "scale": 0.1},
	"fish_trap": {"models": ["storage_fish_trap.glb"], "scale": 0.1},
	"drop_basket": {"models": ["storage_drop_basket.glb"], "scale": 0.1},
	"halter": {"models": ["storage_halter.glb"], "scale": 0.1},
	"fishing_line": {"models": ["storage_fishing_line.glb"], "scale": 0.1},
	# Granaglie e letame (SOURCES_PER_GIOCO/blender/scripts/grain_piles.py, 2026-12-05): erano pallini; 50-360 triangoli.
	"wild_wheat": {"models": ["storage_wild_wheat.glb"], "scale": 0.1},
	"wild_rye": {"models": ["storage_wild_rye.glb"], "scale": 0.1},
	"wild_oats": {"models": ["storage_wild_oats.glb"], "scale": 0.1},
	"wild_seeds": {"models": ["storage_wild_seeds.glb"], "scale": 0.1},
	"wild_flax": {"models": ["storage_wild_flax.glb"], "scale": 0.1},
	"domestic_wheat": {"models": ["storage_domestic_wheat.glb"], "scale": 0.1},
	"domestic_rye": {"models": ["storage_domestic_rye.glb"], "scale": 0.1},
	"domestic_oats": {"models": ["storage_domestic_oats.glb"], "scale": 0.1},
	"domestic_barley": {"models": ["storage_domestic_barley.glb"], "scale": 0.1},
	"flax_seeds": {"models": ["storage_flax_seeds.glb"], "scale": 0.1},
	"barley_groats": {"models": ["storage_barley_groats.glb"], "scale": 0.1},
	"oat_flakes": {"models": ["storage_oat_flakes.glb"], "scale": 0.1},
	"wheat_flour": {"models": ["storage_wheat_flour.glb"], "scale": 0.1},
	"rye_flour": {"models": ["storage_rye_flour.glb"], "scale": 0.1},
	"manure": {"models": ["storage_manure.glb"], "scale": 0.1},
}
# Distesi in diagonale nella casella, tutti nello stesso verso: il magazzino resta ordinato.
const MODEL_YAW := PI * 0.25
# Attrezzi distesi: tre copie per casella, un mucchietto (2026-11-23, richiesta utente: uno solo si vedeva poco). Per
# copia: spostamento di fianco e lungo l'attrezzo (frazioni della sua lunghezza), rotazione in più, alzata (frazioni della
# lunghezza: la terza sta sopra le prime due, appena di traverso). Triangoli ×3 (lancia ~170, coltello ~85).
const LENGTH_COPIES := [
	[-0.07, 0.03, -0.06, 0.0],
	[0.07, -0.04, 0.05, 0.0],
	[0.0, 0.0, 0.2, 0.016],
]

# Base dei mucchi a terra (SOURCES_PER_GIOCO/blender/scripts/ground_pile_base.py, 2026-11-29, richiesta utente): sacchi
# di pelle e fagotti appoggiati a terra dietro la risorsa (verso -Z, il nord), tre misure secondo la quantità
# (GameStateReader.ground_pile_tier). In metri come i mucchi del magazzino (scala 0,1).
const GROUND_BASE_MODELS := ["ground_pile_base_small.glb", "ground_pile_base_medium.glb", "ground_pile_base_large.glb"]
const GROUND_BASE_SCALE := 0.1
# Raggio di ogni misura in microcelle (raggio del modello in metri × 0,1): posizioni delle risorse e alone di selezione.
const GROUND_BASE_RADIUS := [0.08, 0.11, 0.145]
# Rotazione massima della base attorno alla verticale (radianti, ± dal seme del mucchio).
const GROUND_BASE_YAW_JITTER := 0.35
# Risorse sopra la base: la più abbondante al centro un po' avanti, la seconda davanti a destra (frazioni del raggio,
# x verso est, y verso sud) e la loro taglia rispetto al mucchietto del magazzino (come nell'anteprima di Blender).
const GROUND_TOP_OFFSETS := [Vector2(-0.08, 0.18), Vector2(0.55, 0.45)]
const GROUND_TOP_SCALES := [0.8, 0.5]
# Mucchi a terra senza base (2026-12-08, richiesta utente: attorno ai covoni del prato si vedevano sacchi e fagotti): se il
# mucchio ha solo queste risorse, niente base, il modello sta da solo al centro, più grande (scala qui al posto di
# GROUND_TOP_SCALES). Allargato il 2026-12-09 (richiesta utente: la base solo per le cose piccole) a tutte le risorse
# grosse che sono già un mucchio da sole: granaglie in spiga (selvatiche e domestiche, lino selvatico), paglia, legna, rami.
const GROUND_NO_BASE_SCALES := {
	"hay": 1.4, "straw": 1.4, "wood": 1.4, "stick": 1.4,
	"wild_wheat": 1.4, "wild_rye": 1.4, "wild_oats": 1.4, "wild_seeds": 1.4, "wild_flax": 1.4,
	"domestic_wheat": 1.4, "domestic_rye": 1.4, "domestic_oats": 1.4, "domestic_barley": 1.4,
}
# Senza base la quantità si vede dalla taglia (2026-12-09): stesse tre misure della base (GameStateReader.ground_pile_tier),
# la media è la taglia di prima.
const GROUND_NO_BASE_TIER_SIZES := [0.75, 1.0, 1.25]
# Due risorse senza base nello stesso mucchio: affiancate (frazioni del raggio della misura, GROUND_BASE_RADIUS), la
# seconda un po' più piccola.
const GROUND_NO_BASE_OFFSETS := [Vector2(-0.45, 0.0), Vector2(0.55, 0.15)]
const GROUND_NO_BASE_SECOND_SCALE := 0.75

# Carcasse (SOURCES_PER_GIOCO/blender/scripts/carcass.py): lunghe 1, pelo chiaro tinto dal colore della specie.
const CARCASS_DIR := "res://render3d/assets/models/animals/carcass/"
const CARCASS_MODELS := ["carcass_quadruped", "carcass_bird"]

static var _carcass_meshes: Array = []
static var _model_meshes: Dictionary = {}
static var _ground_base_meshes: Array = []


# base_global: angolo della cella in microcelle assolute (altezza del terreno). null se non ci sono mucchietti.
static func build(snapshot: StoragePilesSnapshot3D, base_global: Vector2, material: Material) -> Node3D:
	if snapshot.is_empty():
		return null
	var root := Node3D.new()
	root.name = "Piles"
	if snapshot.size() > 0:
		root.add_child(_build_piles(snapshot, base_global, material))
	if not snapshot.carcass_positions.is_empty():
		root.add_child(_build_carcasses(snapshot, base_global))
	return root


# Adesivi (materiale proprio di ogni risorsa) e modelli (colore dei vertici: `material`) in due gruppi di MultiMesh.
static func _build_piles(snapshot: StoragePilesSnapshot3D, base_global: Vector2, material: Material) -> Node3D:
	var stickers := _Group.new()
	var models := _Group.new()
	var ratio := PileStickers3D.slot_to_icon_ratio()
	for i in range(snapshot.size()):
		var name := snapshot.resource_names[i]
		var position := snapshot.positions[i]
		var y := GroundHeight3D.land_height(base_global.x + position.x, base_global.y + position.y) + LIFT + LIFT_STEP * float(i % 8)
		var center := Vector3(position.x, y, position.y)
		if MODELS.has(name):
			var entry: Dictionary = MODELS[name]
			var variants := _model_meshes_for(name)
			if entry.has("length") and variants[0] != null:
				var length: float = float(entry["length"]) * snapshot.scales[i]
				for copy in LENGTH_COPIES:
					var basis := Basis(Vector3.UP, MODEL_YAW + float(copy[2])).scaled(Vector3.ONE * length)
					var along := basis.x.normalized()
					var side := Vector3(-along.z, 0.0, along.x)
					var offset := (side * float(copy[0]) + along * float(copy[1]) + Vector3.UP * float(copy[3])) * length
					# Punta nell'origine: si sposta indietro di mezza lunghezza perché l'oggetto stia centrato nella casella.
					models.add(name, variants[0], Transform3D(basis, center + offset - basis.x * 0.5))
				continue
			if entry.has("scale") and variants[0] != null:
				var yaw := float(posmod(snapshot.seeds[i], 3600)) / 3600.0 * TAU
				var pile_basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * float(entry["scale"]) * snapshot.scales[i])
				models.add(name, variants[0], Transform3D(pile_basis, Vector3(position.x, center.y - LIFT, position.y)))
				continue
		var mesh := PileStickers3D.mesh_for(name)
		if mesh == null:
			continue
		# Dritto come nel 2D del magazzino (alto dell'icona verso -Z, il nord): si legge con la camera di partenza.
		var sticker_basis := Basis.IDENTITY.scaled(Vector3.ONE * ICON_SIDE * snapshot.scales[i] * ratio)
		stickers.add(name, mesh, Transform3D(sticker_basis, center))
	_add_ground_bases(snapshot, base_global, models)
	var root := Node3D.new()
	root.name = "Stockpiles"
	if not stickers.meshes.is_empty():
		root.add_child(MultiMeshGroup3D.build("Stickers", stickers.meshes, stickers.transforms, null, [], false))
	if not models.meshes.is_empty():
		root.add_child(MultiMeshGroup3D.build("Models", models.meshes, models.transforms, material, [], false))
	return root


# Basi dei mucchi a terra nel gruppo dei modelli (stesso materiale a colori dei vertici), poggiate sul terreno.
static func _add_ground_bases(snapshot: StoragePilesSnapshot3D, base_global: Vector2, models: _Group) -> void:
	if snapshot.base_positions.is_empty():
		return
	if _ground_base_meshes.is_empty():
		for model_name in GROUND_BASE_MODELS:
			_ground_base_meshes.append(ModelMesh3D.load_mesh(MODEL_DIR + String(model_name)))
	for i in range(snapshot.base_positions.size()):
		var tier := int(snapshot.base_tiers[i])
		var mesh: Mesh = _ground_base_meshes[tier]
		if mesh == null:
			continue
		var position := snapshot.base_positions[i]
		var y := GroundHeight3D.land_height(base_global.x + position.x, base_global.y + position.y)
		var basis := Basis(Vector3.UP, snapshot.base_yaws[i]).scaled(Vector3.ONE * GROUND_BASE_SCALE)
		models.add(GROUND_BASE_MODELS[tier], mesh, Transform3D(basis, Vector3(position.x, y, position.y)))


# Modelli della risorsa (MODELS), uno per variante, caricati una volta; null al posto di un file che manca.
static func _model_meshes_for(resource_name: String) -> Array:
	if not _model_meshes.has(resource_name):
		var meshes: Array = []
		for model_name in (MODELS[resource_name] as Dictionary)["models"]:
			meshes.append(ModelMesh3D.load_mesh(MODEL_DIR + String(model_name)))
		_model_meshes[resource_name] = meshes
	return _model_meshes[resource_name]


# Forme di un gruppo di MultiMesh e le copie di ciascuna, per nome di risorsa.
class _Group:
	var meshes: Array = []
	var transforms: Array = []
	var _index_by_name: Dictionary = {}

	func add(resource_name: String, mesh: Mesh, transform: Transform3D) -> void:
		if not _index_by_name.has(resource_name):
			_index_by_name[resource_name] = meshes.size()
			meshes.append(mesh)
			transforms.append([])
		(transforms[_index_by_name[resource_name]] as Array).append(transform)


# Carcasse: modello lungo 1 (testa verso +X) scalato alla lunghezza del 2D e girato come il 2D attorno alla verticale.
static func _build_carcasses(snapshot: StoragePilesSnapshot3D, base_global: Vector2) -> Node3D:
	var transforms: Array = [[], []]
	var colors: Array = [[], []]
	for i in range(snapshot.carcass_positions.size()):
		var position := snapshot.carcass_positions[i]
		var kind := int(snapshot.carcass_bird[i])
		var y := GroundHeight3D.land_height(base_global.x + position.x, base_global.y + position.y)
		var basis := Basis(Vector3.UP, -snapshot.carcass_rotations[i]).scaled(Vector3.ONE * snapshot.carcass_lengths[i])
		transforms[kind].append(Transform3D(basis, Vector3(position.x, y, position.y)))
		colors[kind].append(snapshot.carcass_colors[i])
	return MultiMeshGroup3D.build("Carcasses", _get_carcass_meshes(), transforms, null, colors)


# Forme delle carcasse con i materiali del pelo che prendono il colore dell'istanza (vertex_color_use_as_albedo); sangue,
# zoccoli e becco restano del loro colore.
static func _get_carcass_meshes() -> Array:
	if _carcass_meshes.is_empty():
		for model_name in CARCASS_MODELS:
			var mesh := ModelMesh3D.load_mesh(CARCASS_DIR + model_name + ".gltf")
			if mesh != null:
				mesh = mesh.duplicate() as Mesh
				for s in range(mesh.get_surface_count()):
					var surface_material := mesh.surface_get_material(s) as BaseMaterial3D
					if surface_material != null and (surface_material.resource_name.contains("Fur") or surface_material.resource_name.contains("Belly")):
						surface_material = surface_material.duplicate() as BaseMaterial3D
						surface_material.vertex_color_use_as_albedo = true
						mesh.surface_set_material(s, surface_material)
			_carcass_meshes.append(mesh)
	return _carcass_meshes
