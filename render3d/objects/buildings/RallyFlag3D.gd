class_name RallyFlag3D
extends Node3D

# Oggetto 3D: la bandierina del raduno degli abitanti armati (2026-12-13, RallyService; nel 2D l'etichetta 🚩 di
# GameScene._sync_rally_flag). Modello nostro (SOURCES_PER_GIOCO/blender/scripts/rally_flag.py, in metri: palo di 3 m
# piantato in un mucchietto di sassi, pelle d'ocra rossa), scalato come gli edifici (BuildingModels3D.MODEL_SCALE), base
# sul punto della bandierina. Una sola copia, nascosta quando non c'è raduno o la sua macrocella non è accesa.

const MODEL_PATH := "res://render3d/assets/models/buildings/rally_flag.glb"

var _instance: MeshInstance3D


func _init(material: Material) -> void:
	name = "RallyFlag"
	_instance = MeshInstance3D.new()
	_instance.mesh = ModelMesh3D.load_mesh(MODEL_PATH)
	_instance.material_override = material
	_instance.lod_bias = BuildingModels3D.NO_LOD_BIAS
	_instance.visible = false
	add_child(_instance)


# flag: {} = niente bandierina; altrimenti "position" (microcelle nella vista) e "ground" (microcelle assolute, per la
# quota del terreno), da GameStateReader.rally_flag.
func update(flag: Dictionary) -> void:
	if flag.is_empty() or _instance.mesh == null:
		_instance.visible = false
		return
	var place: Vector2 = flag["position"]
	var ground: Vector2 = flag["ground"]
	_instance.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * BuildingModels3D.MODEL_SCALE),
		Vector3(place.x, GroundHeight3D.land_height(ground.x, ground.y), place.y))
	_instance.visible = true
