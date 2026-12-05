class_name BuildingModelsSnapshot3D
extends RefCounted

# Gli edifici di UNA cella che in 3D hanno un modello Blender (render3d/assets/models/), finiti o in cantiere: dove
# sono, verso dove guarda la porta e in che fase sono (BuildingConstructionStage, decisa dal gioco). Posizioni in
# microcelle, coordinate locali della cella. Array paralleli.

var type_names := PackedStringArray()
# Id dell'edificio (contorno di selezione, Outline3D).
var ids := PackedInt32Array()
var centers := PackedVector2Array()
# Direzione della porta come nel 2D (TentShapes.direction_vector): x = est, y = sud.
var doors := PackedVector2Array()
# BuildingConstructionStage: COMPLETE (-1), 0 = cantiere non allestito, 1..N fasi del lavoro.
var stages := PackedInt32Array()
# Quanto è piena una fossa dei rifiuti finita (WasteDisposalService.get_pit_fill / waste_capacity, tra 0 e 1); -1 per
# tutti gli altri edifici.
var fills := PackedFloat32Array()
# Carichi appesi all'essiccatoio finito, uno per posto occupato nell'ordine dei posti (BuildingModels3D.RACK_ITEMS:
# "carne", "pesce", "pelle"; "" = posto con altro); per l'affumicatoio finito i carichi uno dopo l'altro, senza buchi
# (BuildingModels3D.SMOKEHOUSE_SLOTS); vuoto per tutti gli altri edifici.
var rack_loads: Array[PackedStringArray] = []
# Pezzi a parte, già al loro posto nel modello, secondo quello che c'è davvero: la catasta dell'affumicatoio finito per il
# combustibile che ha (BuildingModels3D.SMOKEHOUSE_FUEL_PILES), gli attrezzi pronti dell'attrezzeria finita
# (BuildingModels3D.TOOLMAKER_TOOL_BY_RESOURCE); vuoto per tutti gli altri edifici.
var fuel_piles: Array[PackedStringArray] = []
# Vicini di un edificio lineare (il vallo), come li calcola il 2D ("linear_neighbors": bit 1 << lato, N E S O); 0 per gli
# altri edifici.
var linear_masks := PackedInt32Array()
# Cantiere con i detriti dei ceppi ancora da portare via ("site_debris" del 2D): sopra ci vanno le macerie
# (BuildingModels3D.RUBBLE_TYPE), come nel 2D; false per tutti gli altri.
var site_debris: Array[bool] = []
# Casa riscaldata oggi ("heated" del 2D, finita): fumo dal tetto (BuildingModels3D.HEATED_SMOKE_TOP); false per gli altri.
var heated: Array[bool] = []
# Travois appoggiati al porta travois finito ("travois_count" del 2D, 0-8): uno per posto
# (BuildingModels3D._add_rack_travois); 0 per gli altri edifici.
var travois_counts := PackedInt32Array()
# Cancello aperto ("gate_open" del 2D, vero per tutti gli altri): chiuso = BuildingModels3D.GATE_CLOSED.
var gate_open: Array[bool] = []
# Tettoia dell'acqua finita: l'acqua di ogni giara sotto il tetto ("jar_waters" del 2D, > 0 = piena); [] per gli altri.
var jar_waters: Array = []
# Tettoia delle gabbie finita (2026-11-27): la specie selvatica d'origine di ogni animale tenuto dentro (rabbit, ...), uno
# per animale vero (GameData.domestic_animals con questo building_id); [] per gli altri.
var kept_animals: Array = []

# Campo (2026-11-28): le sue celle NON ruotate ("field_cells" del 2D, FieldShape.base_cells_of, appezzamenti compresi);
# [] per gli altri edifici.
var field_cells: Array = []
# Prato da foraggio (2026-12-02): stadio dell'erba di ogni lotto, cella NON ruotata -> 0 rasa, 1 in crescita, 2 piena
# (GameStateReader.meadow_stage); {} per gli altri edifici.
var meadow_stages: Array = []
# Annerito (2026-11-28, incendio passo 5): "scorch" del 2D, 0..1 (BuildingFireService.scorch_ratio); 0 per gli altri.
var scorch := PackedFloat32Array()
# Cartello del lavoro in attesa (2026-12-05): come il 2D (MicroCellRenderer._draw_job_markers), BuildingModels3D.JOB_SIGN_*:
# 0 nessuno, 1 in miglioramento ("upgrading"), 2 da demolire ("marked_for_demolition", vince sul miglioramento).
var job_signs := PackedInt32Array()
# Guado sul gradino diagonale (2026-11-28): "ford_span" del 2D, [inizio, fine] della fila sulle due microcelle
# (StreamMicrocellService.ford_span); PackedVector2Array vuoto per gli altri edifici e per il guado su un tratto solo.
var ford_spans: Array[PackedVector2Array] = []
# Raccordi tra sentiero e guado della cella (GameStateReader.ford_links): coppie [inizio, fine], ciottoli lungo la parte asciutta.
var ford_links := PackedVector2Array()


func size() -> int:
	return centers.size()
