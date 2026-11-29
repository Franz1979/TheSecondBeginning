class_name Materials3D
extends RefCounted

# I materiali condivisi della vista 3D, creati una volta e passati a tutte le celle: pochi materiali = pochi cambi di
# stato per la scheda video.

var vertex_color: StandardMaterial3D = FlatMeshBuilder.vertex_color_material()
# Per i modelli .glb esportati da Blender (colori dei vertici lineari): frutti a terra, mucchi delle scorte, trappole,
# rametti a terra (i ciuffi d'erba ne hanno uno loro, senza facce nascoste).
var vertex_color_linear: StandardMaterial3D = FlatMeshBuilder.vertex_color_linear_material()
var terrain: ShaderMaterial = TerrainMaterial3D.make()
var water: ShaderMaterial = WaterMesh3D.make_material(terrain)
var grid: StandardMaterial3D = GridLines3D.make_material()
